//! `T::Struct` / `T::Enum` bodies as sorbet-runtime 0.6.13437 runs them (W8, W9).
//!
//! Two halves. `read_typed_body` reads one class body and answers only when
//! EVERY statement in it is a shape whose effect on the props is known; any
//! other statement leaves the class exactly as open as it was. Then
//! `apply_typed_bodies` keeps a body only where nothing the index can see
//! may change what `new`, an accessor or `values` does.
//!
//! Every rule was measured on MRI first. The ones that shape this file:
//! * a prop is required exactly when passing `nil` would raise, and it has
//!   no `default:`/`factory:`;
//! * `default:` is never validated (`prop :a, Integer, default: "s"` reads
//!   back `"s"`), a `factory:` result is;
//! * `from_hash`, `with`, a method writing the ivar and `allocate` all leave
//!   a value the prop type does not describe, so a reader is typed only on
//!   the `.new(...)` expression itself;
//! * `new` before a later `prop` (or a reopening) runs clean, and any class
//!   method, hook or caller may add one with `A.prop`.

use itaruby_syntax::ruby_prism::{
    self, BlockNode, CallNode, ClassNode, DefNode, LambdaNode, ModuleNode, Node, SingletonClassNode, Visit,
};
use rustc_hash::{FxHashMap, FxHashSet};

use crate::index::{const_path_str, defines_name, is_definer_name, literal_method_name, OpenReason, ProjectIndex};
use crate::types::ClassId;

#[derive(Clone, Debug, PartialEq, Eq)]
pub enum PropDefault {
    /// Neither `default:` nor `factory:`.
    None,
    /// `default: <source>`, stored unvalidated by the runtime.
    Value(String),
    /// `factory: <proc>`, whose result the setter validates.
    Factory,
}

#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Prop {
    pub name: String,
    /// The type argument as written.
    pub ty: String,
    pub default: PropDefault,
    /// `x=` exists (`prop` without `immutable: true`).
    pub writable: bool,
    /// False under `without_accessors:`.
    pub accessors: bool,
    /// `ifunset:` replaces a nil at read time.
    pub ifunset: bool,
    /// The class body ran code before this prop existed, and that code may
    /// call `new` (measured: it runs clean), so its absence proves nothing.
    pub late: bool,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum TypedKind {
    /// `subclassable`: `T::InexactStruct`. The other two raise on a subclass.
    Struct { subclassable: bool },
    Enum,
}

/// One fully readable `class X < T::Struct` (or `T::Enum`) body.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct TypedBody {
    pub path: String,
    pub base: &'static str,
    pub kind: TypedKind,
    pub props: Vec<Prop>,
    /// Start of every `prop`/`const`/`enums` call, which `DefWalker` must
    /// not take for an unknown class-body call.
    pub calls: Vec<usize>,
}

const BASES: [(&str, TypedKind); 4] = [
    ("T::Struct", TypedKind::Struct { subclassable: false }),
    ("T::ImmutableStruct", TypedKind::Struct { subclassable: false }),
    ("T::InexactStruct", TypedKind::Struct { subclassable: true }),
    ("T::Enum", TypedKind::Enum),
];

/// Options that never change which values `new` and `x=` accept, or whether
/// the prop is required, beyond what its type already says. `enum:` only
/// narrows. Any key not named here or in `apply_option` is unreadable.
const NEUTRAL_OPTIONS: [&[u8]; 11] = [
    b"override",
    b"name",
    b"dont_store",
    b"enum",
    b"extra",
    b"sensitivity",
    b"redaction",
    b"setter_validate",
    b"raise_on_nil_write",
    b"clobber_existing_method!",
    b"DEPRECATED_underspecified_type",
];

/// Receiverless class-body calls that never build an instance of the class
/// (`runs_code`).
const NEUTRAL_CALLS: [&[u8]; 14] = [
    b"sig",
    b"private",
    b"public",
    b"protected",
    b"private_class_method",
    b"public_class_method",
    b"private_constant",
    b"include",
    b"extend",
    b"prepend",
    b"attr_reader",
    b"attr_writer",
    b"attr_accessor",
    b"alias_method",
];

/// Read `class`'s body, or `None` when the base is not one of the four or
/// some statement could change the props.
pub fn read_typed_body(class: &ClassNode<'_>, path: &str) -> Option<TypedBody> {
    let written = const_path_str(&class.superclass()?)?;
    let written = written.trim_start_matches("::");
    let &(base, kind) = BASES.iter().find(|(name, _)| *name == written)?;
    let body = class.body()?.as_statements_node()?;
    let mut out = TypedBody { path: path.to_owned(), base, kind, props: Vec::new(), calls: Vec::new() };
    let mut ran_code = false;
    for statement in &body.body() {
        match &statement {
            Node::CallNode { .. } => read_call(&statement.as_call_node()?, &mut out, ran_code)?,
            Node::ConstantWriteNode { .. } if defines_inline(&statement.as_constant_write_node()?.value()) => return None,
            Node::ConstantWriteNode { .. }
            | Node::DefNode { .. }
            | Node::AliasMethodNode { .. }
            | Node::ClassNode { .. }
            | Node::ModuleNode { .. }
            | Node::SingletonClassNode { .. } => {}
            _ => return None,
        }
        ran_code = ran_code || runs_code(&statement);
    }
    (kind != TypedKind::Enum || out.calls.len() == 1).then_some(out)
}

/// Does this value or argument define a method while it is evaluated
/// (`private attr_writer(:a)`, `K = define_method(:initialize) { }`)?
/// `DefWalker` files only what a statement of its own defines.
fn defines_inline(node: &Node<'_>) -> bool {
    struct Definers(bool);
    impl<'pr> Visit<'pr> for Definers {
        fn visit_def_node(&mut self, _: &DefNode<'pr>) {}
        fn visit_call_node(&mut self, node: &CallNode<'pr>) {
            self.0 |= is_definer_name(node.name().as_slice());
            ruby_prism::visit_call_node(self, node);
        }
    }
    let mut definers = Definers(false);
    definers.visit(node);
    definers.0
}

/// One class-body call, or `None` when it makes the body unreadable. A
/// call not known here opens the class in `DefWalker`.
fn read_call(call: &CallNode<'_>, out: &mut TypedBody, late: bool) -> Option<()> {
    if call.receiver().is_some() {
        return None;
    }
    let name = call.name();
    let name = name.as_slice();
    match (out.kind, name) {
        (TypedKind::Struct { .. }, b"prop" | b"const") => {
            let prop = read_prop(call, out.base)?;
            if out.props.iter().any(|p| p.name == prop.name) {
                return None;
            }
            out.props.push(Prop { late, ..prop });
        }
        (TypedKind::Enum, b"enums") => enum_members_only(call).then_some(())?,
        _ => {
            let inline = call.arguments().is_some_and(|args| args.arguments().iter().any(|arg| defines_inline(&arg)));
            return (!inline).then_some(());
        }
    }
    out.calls.push(call.location().start_offset());
    Some(())
}

/// `prop :name, Type, option: value, ...` in the shape the runtime accepts.
fn read_prop(call: &CallNode<'_>, base: &str) -> Option<Prop> {
    if call.block().is_some() {
        return None;
    }
    let args = call.arguments()?;
    let mut args = args.arguments().iter();
    let name = args.next()?;
    let name = std::str::from_utf8(name.as_symbol_node()?.unescaped()).ok()?.to_owned();
    if !name.bytes().all(|b| b.is_ascii_alphanumeric() || b == b'_') {
        return None;
    }
    let ty = args.next()?;
    if ty.as_splat_node().is_some() || ty.as_keyword_hash_node().is_some() {
        return None;
    }
    let is_const = call.name().as_slice() == b"const";
    let mut prop = Prop {
        name,
        ty: source(&ty)?,
        default: PropDefault::None,
        writable: !is_const,
        accessors: true,
        ifunset: false,
        late: false,
    };
    if let Some(options) = args.next() {
        for element in &options.as_keyword_hash_node()?.elements() {
            let assoc = element.as_assoc_node()?;
            let key = assoc.key();
            apply_option(&mut prop, key.as_symbol_node()?.unescaped(), &assoc.value(), is_const)?;
        }
    }
    // `T::ImmutableStruct.prop` raises while the class loads.
    (args.next().is_none() && !(base == "T::ImmutableStruct" && prop.writable)).then_some(prop)
}

fn apply_option(prop: &mut Prop, key: &[u8], value: &Node<'_>, is_const: bool) -> Option<()> {
    match key {
        b"default" if prop.default == PropDefault::None => prop.default = PropDefault::Value(source(value)?),
        b"factory" if prop.default == PropDefault::None => prop.default = PropDefault::Factory,
        b"immutable" if !is_const => prop.writable = !literal_flag(value)?,
        b"without_accessors" => prop.accessors = !literal_flag(value)?,
        b"ifunset" => prop.ifunset = true,
        _ if NEUTRAL_OPTIONS.contains(&key) => {}
        _ => return None,
    }
    Some(())
}

fn literal_flag(value: &Node<'_>) -> Option<bool> {
    match value {
        Node::TrueNode { .. } => Some(true),
        Node::FalseNode { .. } | Node::NilNode { .. } => Some(false),
        _ => None,
    }
}

/// `enums do A = new; B = new("b") end`: constant writes and nothing else.
fn enum_members_only(call: &CallNode<'_>) -> bool {
    let Some(block) = call.block().and_then(|b| b.as_block_node()) else { return false };
    let Some(body) = block.body().and_then(|b| b.as_statements_node()) else { return false };
    let members = body.body().iter().all(|n| n.as_constant_write_node().is_some());
    call.arguments().is_none() && block.parameters().is_none() && members
}

fn source(node: &Node<'_>) -> Option<String> {
    Some(std::str::from_utf8(node.location().as_slice()).ok()?.to_owned())
}

/// A literal, parenthesized or not, whose `freeze` is a core class's own.
/// What it interpolates or holds is visited on its own.
fn is_core_literal(node: &Node<'_>) -> bool {
    if let Some(inner) = node.as_parentheses_node() {
        let Some(body) = inner.body().and_then(|b| b.as_statements_node()) else { return false };
        return body.body().iter().last().is_some_and(|last| is_core_literal(&last));
    }
    matches!(
        node,
        Node::ArrayNode { .. }
            | Node::HashNode { .. }
            | Node::StringNode { .. }
            | Node::InterpolatedStringNode { .. }
            | Node::SymbolNode { .. }
            | Node::InterpolatedSymbolNode { .. }
            | Node::RegularExpressionNode { .. }
            | Node::InterpolatedRegularExpressionNode { .. }
            | Node::RangeNode { .. }
            | Node::IntegerNode { .. }
            | Node::FloatNode { .. }
            | Node::RationalNode { .. }
            | Node::ImaginaryNode { .. }
            | Node::NilNode { .. }
            | Node::TrueNode { .. }
            | Node::FalseNode { .. }
    )
}

/// Can running this class-body statement build an instance of the class?
/// Any call may, except the declarations read here, `freeze` on a literal and
/// `T`'s own functions. A method body or a proc runs later.
fn runs_code(statement: &Node<'_>) -> bool {
    struct Calls(bool);
    impl<'pr> Visit<'pr> for Calls {
        fn visit_def_node(&mut self, _: &DefNode<'pr>) {}
        fn visit_lambda_node(&mut self, _: &LambdaNode<'pr>) {}
        fn visit_call_node(&mut self, node: &CallNode<'pr>) {
            let name = node.name();
            let name = name.as_slice();
            let bare = node.receiver().is_none();
            if bare && matches!(name, b"sig" | b"proc" | b"lambda") {
                // The block runs later; `proc(&build)` evaluates `build` now.
                if let Some(passed) = node.block().and_then(|b| b.as_block_argument_node()) {
                    self.visit_block_argument_node(&passed);
                }
                return;
            }
            // `T.let(...)` and `T::Array[...]`; a project may define `T::Factory.build`.
            let on_t = node.receiver().and_then(|r| const_path_str(&r)).is_some_and(|path| {
                let path = path.trim_start_matches("::");
                path == "T" || name == b"[]" && path.starts_with("T::")
            });
            let freezes_literal = name == b"freeze" && node.receiver().is_some_and(|r| is_core_literal(&r));
            let declares = bare && (NEUTRAL_CALLS.contains(&name) || matches!(name, b"prop" | b"const" | b"enums"));
            self.0 |= !(on_t || declares || freezes_literal);
            ruby_prism::visit_call_node(self, node);
        }
    }
    let mut calls = Calls(false);
    calls.visit(statement);
    calls.0
}

/// What a file says about props outside the bodies `read_typed_body` read.
#[derive(Clone, Debug, Default, PartialEq, Eq)]
pub struct LooseProps {
    /// The class each stray declaration lands on, as `(path, nesting)`, or
    /// `None` when no constant names it.
    pub targets: Vec<Option<(String, Vec<String>)>>,
    /// Writers some `respond_to?(:x=)` asks about.
    pub probed_writers: Vec<String>,
}

/// Every call that can add a prop to a class.
const DECLARERS: [&str; 5] = ["prop", "const", "prop_defined", "add_prop_definition", "plugin"];

/// Collect `A.prop :b, T`, `klass.const ...`, `A.send(:prop, ...)` and a
/// `prop` inside a method or a block: each adds a prop the class body does
/// not show.
pub(crate) fn loose_props(text: &str, root: &Node<'_>, typed: &[TypedBody]) -> LooseProps {
    // Any whitespace, `\` or `:` may follow the name, so only a longer
    // identifier is ruled out.
    let word = |name: &str| {
        text.match_indices(name)
            .any(|(at, _)| !text[at + name.len()..].starts_with(|c: char| c.is_alphanumeric() || c == '_'))
    };
    if !DECLARERS.into_iter().any(word) && !word("respond_to?") {
        return LooseProps::default();
    }
    let mut scan = LooseScan { typed, nesting: Vec::new(), blocks: 0, out: LooseProps::default() };
    scan.visit(root);
    scan.out
}

struct LooseScan<'a> {
    typed: &'a [TypedBody],
    nesting: Vec<String>,
    /// Blocks entered since the innermost `class`/`module`: `self` may be
    /// anything inside one.
    blocks: usize,
    out: LooseProps,
}

impl LooseScan<'_> {
    fn enter(&mut self, path: &Node<'_>, walk: impl FnOnce(&mut Self)) {
        let name = const_path_str(path).unwrap_or_default();
        let full = match self.nesting.last() {
            Some(outer) if !name.starts_with("::") => format!("{outer}::{name}"),
            _ => name.trim_start_matches("::").to_owned(),
        };
        self.nesting.push(full);
        let blocks = std::mem::take(&mut self.blocks);
        walk(self);
        self.blocks = blocks;
        self.nesting.pop();
    }

    fn target(&self, call: &CallNode<'_>) -> Option<(String, Vec<String>)> {
        match call.receiver() {
            Some(receiver) if receiver.as_self_node().is_none() => {
                Some((const_path_str(&receiver)?, self.nesting.clone()))
            }
            _ if self.blocks == 0 => self.nesting.last().map(|path| (format!("::{path}"), Vec::new())),
            _ => None,
        }
    }
}

impl<'pr> Visit<'pr> for LooseScan<'_> {
    fn visit_class_node(&mut self, node: &ClassNode<'pr>) {
        self.enter(&node.constant_path(), |scan| ruby_prism::visit_class_node(scan, node));
    }

    fn visit_module_node(&mut self, node: &ModuleNode<'pr>) {
        self.enter(&node.constant_path(), |scan| ruby_prism::visit_module_node(scan, node));
    }

    fn visit_singleton_class_node(&mut self, node: &SingletonClassNode<'pr>) {
        let foreign = usize::from(node.expression().as_self_node().is_none());
        self.blocks += foreign;
        ruby_prism::visit_singleton_class_node(self, node);
        self.blocks -= foreign;
    }

    fn visit_block_node(&mut self, node: &BlockNode<'pr>) {
        self.blocks += 1;
        ruby_prism::visit_block_node(self, node);
        self.blocks -= 1;
    }

    fn visit_call_node(&mut self, node: &CallNode<'pr>) {
        let start = node.location().start_offset();
        let known = self.typed.iter().any(|body| body.calls.contains(&start));
        if !known && declares_a_prop(node) {
            self.out.targets.push(self.target(node));
        }
        if node.name().as_slice() == b"respond_to?" {
            let asked = first_argument(node).and_then(|a| literal_method_name(&a));
            self.out.probed_writers.extend(asked.filter(|name| name.ends_with('=')));
        }
        ruby_prism::visit_call_node(self, node);
    }
}

fn first_argument<'pr>(call: &CallNode<'pr>) -> Option<Node<'pr>> {
    call.arguments()?.arguments().iter().next()
}

/// `prop(name, type, ...)` in any spelling that reaches it. One plain
/// argument is some other library's `prop`.
fn declares_a_prop(call: &CallNode<'_>) -> bool {
    let name = call.name();
    let name = name.as_slice();
    let Some(first) = first_argument(call) else { return false };
    if matches!(name, b"send" | b"public_send" | b"__send__" | b"method") {
        return literal_method_name(&first).is_some_and(|sent| DECLARERS.contains(&sent.as_str()));
    }
    let several = call.arguments().is_some_and(|a| a.arguments().iter().count() > 1);
    let forwarded = first.as_splat_node().is_some() || first.as_forwarding_arguments_node().is_some();
    DECLARERS.iter().any(|d| d.as_bytes() == name) && (several || forwarded || name == b"plugin")
}

/// Class-object and constructor methods the runtime's own behavior rests
/// on: a class that may answer one of them differently is not judged.
const RUNTIME_NAMES: [&str; 10] = [
    "new",
    "initialize",
    "prop",
    "const",
    "decorator",
    "decorator_class",
    "plugin",
    "plugins",
    "values",
    "enums",
];

/// Constants an unqualified type name in a struct body reaches through the
/// base class (`Class.new(T::Struct).constants` on 0.6.13437).
const INHERITED_CONSTANTS: [&str; 18] = [
    "ClassMethods",
    "Constructor",
    "CustomType",
    "Decorator",
    "DecoratorMethods",
    "Error",
    "GeneratedCodeValidation",
    "HasLazilySpecializedMethods",
    "ImmutableProp",
    "InvalidValueError",
    "Optional",
    "Plugin",
    "PrettyPrintable",
    "Private",
    "Serializable",
    "TypeValidation",
    "Utils",
    "WeakConstructor",
];

/// Core modules with no effect on the props, which the project index does
/// not hold.
const CORE_MIXINS: [&str; 3] = ["Comparable", "Enumerable", "Kernel"];

/// What `poison_hidden_redefinitions` learned: the names some definition on
/// a receiver no constant names may land on any class, or every name.
#[derive(Clone, Debug, Default, PartialEq, Eq)]
pub struct HiddenNames {
    pub every: bool,
    pub names: FxHashSet<String>,
}

/// Keep each typed body nothing else in the project can change. Runs last,
/// on the facts every other pass left.
pub(crate) fn apply_typed_bodies(index: &mut ProjectIndex) {
    let raw = std::mem::take(&mut index.typed_raw);
    if raw.is_empty() || index.hidden_names.every || index.polluted_unknown || !runtime_untouched(index) {
        return;
    }
    let Some(mut widened) = widened_classes(index) else { return };
    widened.extend(aliased_reopenings(index));
    let mut kept: FxHashMap<ClassId, TypedBody> = FxHashMap::default();
    for body in raw {
        let Some(&id) = index.by_path.get(&body.path) else { continue };
        if !widened.contains(&id) && body_governs(index, id, &body, &widened) {
            kept.insert(id, body);
        }
    }
    index.typed_classes = kept;
}

/// A class or module whose code runs in a struct's constructor or accessors.
fn is_runtime_path(path: &str) -> bool {
    let path = path.trim_start_matches("::");
    BASES.iter().any(|(base, _)| *base == path) || path == "T::Props" || path.starts_with("T::Props::")
}

/// Alias chains longer than this are read as reaching the runtime.
const ALIAS_DEPTH: usize = 8;

/// Does `target`, written in `nesting`, name a class of the props runtime?
/// Each leading part is followed through aliases and lexical scope, because
/// most of the runtime (`T::Props::WeakConstructor`) is declared nowhere
/// the index could resolve it whole.
fn names_runtime(index: &ProjectIndex, nesting: &[String], target: &str, depth: usize) -> bool {
    if depth == 0 || is_runtime_path(target) {
        return true;
    }
    let ends = target.match_indices("::").map(|(at, _)| at).filter(|&at| at > 0).chain([target.len()]);
    ends.into_iter().any(|end| {
        let (head, rest) = target.split_at(end);
        index.resolve_const(nesting, head).is_some_and(|id| is_runtime_path(&format!("{}{rest}", index.class(id).path)))
            || index.find_const_alias(nesting, head)
                .is_some_and(|(scope, to)| names_runtime(index, scope, &format!("{to}{rest}"), depth - 1))
    })
}

/// Record whether some file defines or mixes something into the props
/// runtime from outside, while the raw targets still exist.
pub(crate) fn note_runtime_injection(index: &mut ProjectIndex) {
    index.props_runtime_injected = !index.typed_raw.is_empty()
        && index.keyed_raw.iter().any(|(target, nesting, _)| {
            target.as_deref().is_some_and(|target| names_runtime(index, nesting, target, ALIAS_DEPTH))
        });
}

/// Is every class of the props runtime the gem's own, and `Class#new`
/// Ruby's?
fn runtime_untouched(index: &ProjectIndex) -> bool {
    let declared = index.by_path.iter().filter(|(path, _)| is_runtime_path(path)).all(|(_, &id)| {
        let class = index.class(id);
        class.open_reason == Some(OpenReason::DeclaredExternal) && class.singleton_methods.is_empty()
    });
    let reopened_by_alias = index.const_aliases.iter().any(|(alias, (nesting, target))| {
        index.by_path.contains_key(alias) && names_runtime(index, nesting, target, ALIAS_DEPTH)
    });
    declared
        && !reopened_by_alias
        && !index.props_runtime_injected
        && !index.polluted_opaque.contains("Class")
        && !index.polluted_methods.get("Class").is_some_and(|names| names.contains("new"))
}

/// Classes reopened under another constant (`I = Pt; class I`).
fn aliased_reopenings(index: &ProjectIndex) -> FxHashSet<ClassId> {
    index.const_aliases.iter()
        .filter(|(alias, _)| index.by_path.contains_key(*alias))
        .filter_map(|(_, (nesting, target))| index.resolve_const_through_aliases(nesting, target))
        .collect()
}

/// Every class some stray declaration may add a prop to, or `None` when one
/// lands on a class no constant names or on one every class object answers
/// from (`class Module; def widen = prop(...)`).
fn widened_classes(index: &mut ProjectIndex) -> Option<FxHashSet<ClassId>> {
    const EVERY_CLASS: [&str; 5] = ["Class", "Module", "Object", "Kernel", "BasicObject"];
    std::mem::take(&mut index.loose_props)
        .into_iter()
        .map(|target| {
            let (path, nesting) = target?;
            let id = index.resolve_const_through_aliases(&nesting, &path)?;
            let landed = index.class(id).path.as_str();
            (!is_runtime_path(landed) && !EVERY_CLASS.contains(&landed)).then_some(id)
        })
        .collect()
}

/// Is the constant also written as a value (`A = Struct.new`)?
fn also_a_value(index: &ProjectIndex, path: &str) -> bool {
    let written = path.rsplit_once("::").is_some_and(|(owner, name)| {
        index.by_path.get(owner).is_some_and(|&id| index.class(id).consts.iter().any(|c| c == name))
    });
    written || index.toplevel_consts.contains(path)
}

fn body_governs(index: &ProjectIndex, id: ClassId, body: &TypedBody, widened: &FxHashSet<ClassId>) -> bool {
    let class = index.class(id);
    let base = class.superclass.as_deref().and_then(|sup| index.resolve_superclass_const(id, &class.nesting, sup));
    let single = index.fragment_counts.get(&id) == Some(&1)
        && base.is_some()
        && base == index.by_path.get(body.base).copied();
    let hidden = |name: &str| defines_name(&index.hidden_names.names, name);
    single
        && !index.include_time_code.contains(&id)
        && !index.singleton_new_hidden(id)
        && !generated_elsewhere(index, &body.path)
        && !also_a_value(index, &body.path)
        && !RUNTIME_NAMES.iter().any(|name| hidden(name) || answers(index, id, name))
        && !body.props.iter().any(|p| hidden(&p.name) || hidden(&format!("{}=", p.name)))
        && class.prepends.is_empty()
        && class.includes.iter().chain(&class.extends).all(|name| mixin_is_neutral(index, &class.nesting, name, widened))
}

fn answers(index: &ProjectIndex, id: ClassId, name: &str) -> bool {
    let class = index.class(id);
    class.singleton_methods.contains_key(name) || (name == "initialize" && class.methods.contains_key(name))
}

/// Some string literal in the project defines a class of this name.
fn generated_elsewhere(index: &ProjectIndex, path: &str) -> bool {
    index.string_source_consts.iter().any(|name| path == name || path.ends_with(&format!("::{name}")))
}

/// A mixin whose whole chain is readable and touches none of the runtime's
/// names. `T::Sig`/`T::Helpers` are the runtime's own annotations.
fn mixin_is_neutral(index: &ProjectIndex, nesting: &[String], name: &str, widened: &FxHashSet<ClassId>) -> bool {
    let Some(module) = index.resolve_const(nesting, name) else {
        return CORE_MIXINS.contains(&name.trim_start_matches("::"));
    };
    let (chain, complete) = index.ancestors(module);
    complete
        && chain.iter().all(|&a| {
            let m = index.class(a);
            if ["T::Sig", "T::Helpers"].contains(&m.path.as_str()) {
                return m.open_reason == Some(OpenReason::DeclaredExternal);
            }
            !m.open && !widened.contains(&a) && !RUNTIME_NAMES.iter().any(|name| m.methods.contains_key(*name))
        })
}

impl TypedBody {
    pub fn prop(&self, name: &str) -> Option<&Prop> {
        self.props.iter().find(|p| p.name == name)
    }

    /// The lexical nesting a prop type resolves in. The class itself is
    /// left out when nothing it owns or inherits can carry a name the type
    /// mentions: its base is a gem class, whose unknown constants would
    /// otherwise make every project class unprovable.
    pub fn type_nesting(&self, index: &ProjectIndex, id: ClassId, ty: &str) -> Vec<String> {
        let class = index.class(id);
        let mut nesting = class.nesting.clone();
        let reaches = |segment: &str| {
            INHERITED_CONSTANTS.contains(&segment)
                || class.consts.iter().any(|c| c == segment)
                || index.by_path.contains_key(&format!("{}::{segment}", class.path))
        };
        let segments = ty.split(|c: char| !c.is_ascii_alphanumeric() && c != '_');
        if class.includes.is_empty() && !segments.filter(|s| !s.is_empty()).any(reaches) {
            nesting.pop();
        }
        nesting
    }
}
