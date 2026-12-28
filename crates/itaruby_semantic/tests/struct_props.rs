//! W8/W9: `T::Struct` and `T::Enum` as sorbet-runtime 0.6.13437 runs them.
//! Every silent source below was run on MRI and runs clean; every accused
//! one raises on the accused line. Mutation probes:
//! `scripts/sorbet-contracts-mutants.py`.

use itaruby_semantic::{check_file, ClosedWorld, Db, ProjectFiles, SourceFile};

const PT: &str = "class Pt < T::Struct\n  prop :x, Integer\n  const :y, String, default: \"d\"\n  prop :n, T.nilable(String)\n  prop :z, Integer, factory: -> { 3 }\nend\n";
const SUIT: &str = "class Suit < T::Enum\n  enums do\n    Spades = new\n    Hearts = new(\"h\")\n  end\nend\n";

/// Every error in a project of `sources`, as `(code, message)`.
fn errors(sources: &[&str]) -> Vec<(String, String)> {
    let db = Db::default();
    let files: Vec<SourceFile> = sources
        .iter()
        .enumerate()
        .map(|(i, text)| SourceFile::new(&db, format!("/struct-props/source{i}.rb").into(), (*text).to_owned()))
        .collect();
    ProjectFiles::new(&db, files.clone());
    ClosedWorld::new(&db, true);
    files
        .iter()
        .flat_map(|&file| check_file(&db, file).clone())
        .map(|d| (d.code.to_owned(), d.message))
        .collect()
}

fn accuses(source: &str, code: &str, message: &str) {
    let found = errors(&[source]);
    assert!(
        found.len() == 1 && found[0].0 == code && found[0].1.contains(message),
        "expected one {code} `{message}`, got {found:?} for:\n{source}"
    );
}

fn silent(sources: &[&str]) {
    let found = errors(sources);
    assert!(found.is_empty(), "runs clean on MRI, got {found:?} for:\n{}", sources.join("\n---\n"));
}

/// `class A < T::Struct` with `body`, then `call`.
fn a_struct(body: &str, call: &str) -> String {
    format!("class A < T::Struct\n{body}\nend\n{call}\n")
}

#[test]
fn new_accuses_a_literal_that_breaks_its_prop() {
    accuses(&format!("{PT}Pt.new(x: \"a\")\n"), "E0103", "prop `x` of `Pt.new` expects Integer, got String");
    accuses(&format!("{PT}Pt.new(x: nil)\n"), "E0103", "prop `x`");
    accuses(&format!("{PT}Pt.new(x: 1, y: nil)\n"), "E0103", "prop `y`");
    accuses(&format!("{PT}Pt.new(x: 1, z: nil)\n"), "E0103", "prop `z`");
    accuses("class I < T::ImmutableStruct\n  const :a, Integer\nend\nI.new(a: \"s\")\n", "E0103", "prop `a`");
    accuses("class I < T::InexactStruct\n  prop :a, Integer\nend\nI.new(a: \"s\")\n", "E0103", "prop `a`");
    accuses(&a_struct("  prop :a, Integer, without_accessors: true", "A.new(a: \"s\")"), "E0103", "prop `a`");
    accuses(&a_struct("  prop :a, Integer, default: nil", "A.new(a: \"s\")"), "E0103", "prop `a`");
    silent(&[PT, "Pt.new(x: 1, n: nil)\nPt.new(x: 1, y: \"b\", n: \"c\", z: 4)\nv = \"a\"\nPt.new(x: v.to_i)\n"]);
}

/// A constructor or reader written behind a macro is the class's own.
#[test]
fn a_def_behind_a_macro_replaces_what_the_props_give() {
    let body = |def: &str| format!("  prop :a, Integer\n  {def}");
    for (def, call) in [
        ("private def initialize(zz:) = super(a: zz)", "A.new(zz: 1)"),
        ("private(public def initialize(zz:) = super(a: zz))", "A.new(zz: 1)"),
        ("public_class_method def self.new(zz) = super(a: zz)", "A.new(1)"),
        ("public def a = \"s\"", "A.new(a: 1).a.upcase"),
        ("public def a=(v)\n    v\n  end", "p = A.new(a: 1)\np.a = \"s\""),
    ] {
        silent(&[&a_struct(&body(def), call)]);
    }
    accuses(&a_struct(&body("private def helper = 1"), "A.new(a: \"s\")"), "E0103", "prop `a`");
}

#[test]
fn an_explicit_nil_default_takes_nil() {
    silent(&[&a_struct("  prop :a, Integer, default: nil", "A.new(a: nil)\nA.new.a = nil\nA.new")]);
    let computed = "  prop :a, Integer, default: (nil)\n  prop :b, Integer, default: [].first";
    silent(&[&a_struct(computed, "A.new(a: nil, b: nil)\nA.new.b = nil")]);
}

#[test]
fn new_accuses_a_missing_required_prop() {
    accuses(&format!("{PT}Pt.new\n"), "E0103", "missing the required prop `x`");
    accuses(&format!("{PT}Pt.new(n: \"a\")\n"), "E0103", "missing the required prop `x`");
    accuses(&a_struct("  const :a, T::Array[Integer]", "A.new"), "E0103", "required prop `a`");
    silent(&[&format!("{PT}Pt.new(x: 1)\n")]);
    for optional in [
        "  prop :a, T.nilable(Integer)",
        "  prop :a, T.untyped",
        "  prop :a, T.any(Integer, NilClass)",
        "  prop :a, Object",
        "  prop :a, Integer, default: 1",
        "  prop :a, Integer, factory: -> { 1 }",
        "  prop :a, Some::Gem::Type",
    ] {
        let found = errors(&[&a_struct(optional, "A.new")]);
        assert!(found.iter().all(|(code, _)| code != "E0103"), "{optional}: {found:?}");
    }
}

#[test]
fn new_accuses_a_keyword_no_prop_has() {
    accuses(&format!("{PT}Pt.new(x: 1, w: 2)\n"), "E0103", "has no prop `w`");
    accuses("class A < T::Struct\n  const :a, Integer, name: \"b\"\nend\nA.new(a: 1, b: 1)\n", "E0103", "has no prop `b`");
}

#[test]
fn an_unreadable_call_layout_is_never_judged() {
    silent(&[
        PT,
        "h = {x: 1}\nPt.new(**h)\nPt.new(w: 1, **h) if h.size > 5\nPt.new({x: 1})\nPt.new(x: \"a\", x: 1)\nPt.new(x: 1) { }\na = [{x: 1}]\nPt.new(*a)\n",
    ]);
}

#[test]
fn a_body_with_an_unread_statement_silences_the_class() {
    for body in [
        "  prop :a, Integer if ENV[\"NOPE\"]",
        "  %i[a b].each { |n| prop n, T.nilable(Integer) }",
        "  OPTS = {default: 1}\n  prop :a, Integer, **OPTS",
        "  def self.token(n) = prop(n, T.nilable(String))\n  token :a",
        "  plugin(Module.new)",
        "  prop :a, {type: Integer}, default: nil",
    ] {
        silent(&[&a_struct(body, "A.new\nA.new(a: nil)")]);
    }
}

#[test]
fn a_replaced_constructor_silences_the_class() {
    for body in [
        "  prop :a, Integer\n  def initialize(a = 1) = super(a: a)",
        "  prop :a, Integer\n  def self.new(v = 1) = super(a: v)",
        "  class << self\n    def new(*) = super(a: 1)\n  end\n  prop :a, Integer",
        "  def self.prop(name, type, **rules) = super(name, type, default: 1, **rules)\n  prop :a, Integer",
        "  prop :a, Integer\n  private define_method(:initialize) { |zz: 1| super(a: zz) }",
        "  prop :a, Integer\n  K = define_method(:initialize) { |zz: 1| super(a: zz) }",
        "  prop :a, Integer\n  @k = define_method(:initialize) { |zz: 1| super(a: zz) }",
        "  prop :a, Integer\n  reload_decorator!",
        "  prop :a, Integer\n  self.reload_decorator!",
    ] {
        silent(&[&a_struct(body, "A.new")]);
    }
    let module = "module M\n  def initialize(*) = super(a: 1)\nend\n";
    silent(&[module, &a_struct("  include M\n  prop :a, Integer", "A.new")]);
    silent(&[module, &a_struct("  prepend M\n  prop :a, Integer", "A.new")]);
    silent(&["module N\n  def new(*) = super(a: 1)\nend\n", &a_struct("  extend N\n  prop :a, Integer", "A.new")]);
    silent(&[&a_struct("  include Some::Gem\n  prop :a, Integer", "")
        .replace("Some::Gem", "Comparable")]);
}

#[test]
fn a_neutral_mixin_keeps_the_class_judged() {
    let body = "  extend T::Sig\n  include Comparable\n  include M\n  prop :a, Integer\n  sig { returns(String) }\n  def label = \"x\"";
    let found = errors(&["module M\n  def helper = 1\nend\n", &a_struct(body, "A.new")]);
    assert!(found.len() == 1 && found[0].0 == "E0103" && found[0].1.contains("required prop `a`"), "{found:?}");
}

#[test]
fn a_mixin_that_may_declare_props_silences_the_class() {
    silent(&[
        "module M\n  include T::Props\n  prop :m, T.nilable(Integer)\nend\n",
        &a_struct("  include M\n  prop :a, Integer", "A.new(a: 1, m: 2)"),
    ]);
}

#[test]
fn a_reopened_or_reached_class_is_not_judged() {
    let base = a_struct("  prop :a, Integer", "A.new(a: 1, b: 2)");
    accuses(&base, "E0103", "has no prop `b`");
    silent(&["class A\n  prop :b, Integer\nend\n", &base]);
    silent(&["class A < T::Struct\n  prop :b, Integer\nend\n", &base]);
    silent(&["I = A\nclass I\n  prop :b, Integer\nend\n", &base]);
    silent(&["A.prop :b, Integer\nA.class_eval { prop :b, Integer }\n", &base]);
    let with_method = a_struct("  prop :a, Integer\n  def z = 1", "A.new(a: 1, b: 2)");
    accuses(&with_method, "E0103", "has no prop `b`");
    silent(&["SRC = <<~RUBY\n  class A < T::Struct\n    prop :b, Integer\n  end\nRUBY\n", &with_method]);
    silent(&["module Loose\n  def initialize(*) = super(a: 1)\nend\n[A].each { |k| k.prepend(Loose) }\n", &base]);
}

#[test]
fn a_touched_runtime_is_not_judged() {
    let base = format!("{PT}Pt.new(x: \"a\")\n");
    for patch in [
        "class T::Struct\n  def initialize(*) = nil\nend\n",
        "module T::Props::WeakConstructor\n  def initialize(*) = nil\nend\n",
        "module Lax\n  def initialize(*) = nil\nend\nT::Props::WeakConstructor.prepend(Lax)\n",
        "module Lax\n  def initialize(*) = nil\nend\nT::Struct.prepend(Lax)\n",
        "module Lax\n  def initialize(*) = nil\nend\nS = T::Struct\nS.prepend(Lax)\n",
        "module Lax\n  def initialize(*) = nil\nend\nW = T::Props::WeakConstructor\nV = W\nV.prepend(Lax)\n",
        "module Lax\n  def initialize(*) = nil\nend\nP = T::Props\nP::WeakConstructor.prepend(Lax)\n",
        "module Lax\n  def initialize(*) = nil\nend\nmodule T\n  Struct.prepend(Lax)\nend\n",
        "module Lax\n  def initialize(*) = nil\nend\nmodule T::Props\n  WeakConstructor.prepend(Lax)\nend\n",
        "S = T::InexactStruct\nclass S\n  def initialize(*) = nil\nend\n",
        "T::Configuration.call_validation_error_handler = ->(*) {}\n",
        "class String\n  def is_a?(_klass) = true\nend\n",
    ] {
        // `T::Props::WeakConstructor` itself is an undeclared constant here.
        let found = errors(&[patch, &base]);
        assert!(found.iter().all(|(code, _)| code == "E0104"), "{patch}: {found:?}");
    }
    // An alias that patches nothing of the runtime changes nothing.
    let unrelated = "class Own\nend\nO = Own\nO.include(Comparable)\nS = T::Struct\n";
    let found = errors(&[unrelated, &base]);
    assert!(found.iter().any(|(_, m)| m.contains("prop `x` of `Pt.new`")), "{found:?}");
}

#[test]
fn new_among_the_props_may_run_before_the_later_ones() {
    silent(&["class A < T::Struct\n  prop :a, Integer\n  FIRST = new(a: 1)\n  prop :b, Integer\nend\n"]);
    silent(&["class A < T::Struct\n  prop :a, Integer\n  def self.mk = new(a: 1)\n  FIRST = mk\n  prop :b, Integer\nend\n"]);
    let helper = "def mk_a = (A.new(a: 1); -> {})\n";
    let makers = "module T::Maker\n  def self.build = A.new(a: 1)\nend\nmodule Maker\n  def self.freeze = A.new(a: 1)\nend\n";
    for runs in [
        "prop :c, T.untyped, default: mk_a",
        "class In\n    X = Object.new\n  end",
        "attr_reader(*[(mk_a; :q)])",
        "P = proc(&mk_a)",
        "K = T::Maker.build",
        "K = Maker.freeze",
        "K = \"#{mk_a}\".freeze",
    ] {
        let source = format!("{helper}{makers}class A < T::Struct\n  prop :a, Integer\n  {runs}\n  prop :b, Integer\nend\n");
        let found = errors(&[&source]);
        assert!(found.iter().all(|(code, _)| code != "E0103"), "{runs}: {found:?}");
    }
    for inert in [
        "def self.zero = 0",
        "K = [1, {b: \"c\"}].freeze",
        "K = [1.freeze, :a.freeze, (1..2).freeze, /a#{1}/.freeze]",
        "J = T.let([], T::Array[Integer])",
        "prop :c, T.untyped, factory: -> { mk_a }",
        "extend T::Sig\n  sig { returns(Integer) }\n  def m = 1",
    ] {
        let source = format!("{helper}class A < T::Struct\n  prop :a, Integer\n  {inert}\n  prop :b, Integer\nend\n");
        accuses(&source, "E0103", "required prop `b`");
    }
}

#[test]
fn a_prop_declared_outside_the_body_silences_the_class() {
    let base = a_struct("  prop :a, Integer", "A.new(a: 1, b: 2)");
    for widens in [
        "A.prop :b, Integer\n",
        "A.send(:prop, :b, Integer)\n",
        "A.send(*[:prop, :b, Integer])\n",
        "A.prop\t:b, Integer\n",
        "A.prop\\\n  :b, Integer\n",
        "A.prop:b, Integer\n",
        "[A].each { |k| k.const :b, Integer }\n",
        "def widen(k) = k.prop(:b, Integer)\nwiden(A)\n",
        "B = A\nB.prop :b, Integer\n",
        "A.instance_exec { prop :b, Integer }\n",
        "module Reg\n  A.instance_exec { prop :b, Integer }\nend\n",
        "module Reg\n  def self.widen(k) = k.instance_exec { prop :b, Integer }\nend\nReg.widen(A)\n",
        "class Module\n  def widen(n) = prop(n, Integer)\nend\nA.widen(:b)\n",
        "def widen(k, ...) = k.prop(...)\nwiden(A, :b, Integer)\n",
    ] {
        silent(&[&base, widens]);
    }
    silent(&[&a_struct("  prop :a, Integer\n  def self.widen! = prop(:b, Integer)", "A.widen!\nA.new(a: 1, b: 2)")]);
    let module = "module M\n  def widen! = prop(:b, Integer)\nend\n";
    silent(&[module, &a_struct("  extend M\n  prop :a, Integer", "A.widen!\nA.new(a: 1, b: 2)")]);
    // Another class's stray prop, and a one-argument `prop`, say nothing of A.
    let unrelated = "class Other < T::Struct\n  prop :b, Integer if ENV[\"NOPE\"]\nend\ndef css(node) = node.prop(:b)\n";
    let found = errors(&[&base, unrelated]);
    assert!(found.iter().any(|(_, m)| m.contains("has no prop `b`")), "{found:?}");
}

#[test]
fn a_constant_also_written_as_a_value_is_not_judged() {
    let base = a_struct("  prop :a, Integer", "");
    silent(&[&format!("{base}Object.send(:remove_const, :A)\nA = Struct.new(:q)\nA.new\n")]);
}

#[test]
fn a_raise_the_code_rescues_is_not_a_defect() {
    silent(&[
        PT,
        "begin\n  Pt.new\nrescue ArgumentError\n  nil\nend\nPt.new(x: \"a\") rescue nil\nv = Pt.new(x: 1)\nbegin\n  v.x = \"s\"\n  v.y = \"s\"\nrescue StandardError\n  nil\nend\n",
    ]);
    silent(&[PT, "begin\n  Pt.new(x: 1).x.upcase\nrescue NoMethodError\n  nil\nend\n"]);
    accuses(&format!("{PT}begin\n  1\nrescue ArgumentError\n  Pt.new\nend\n"), "E0103", "required prop `x`");
    accuses(&format!("{PT}begin\n  Pt.new\nensure\n  1\nend\n"), "E0103", "required prop `x`");
}

#[test]
fn an_inexact_struct_may_be_subclassed() {
    let base = "class Ix < T::InexactStruct\n  prop :a, Integer\n  def self.mk = new(b: 1, a: 1)\nend\n";
    let kid = "class Kid < Ix\n  prop :b, Integer\n  prop :a, T.any(Integer, String), override: true\nend\nKid.mk\nKid.new(a: 1, b: 2)\n";
    silent(&[base, kid]);
    silent(&[base, kid, "k = Ix.new(a: 1)\nk.a = \"s\"\n"]);
    accuses(&format!("{base}k = Ix.new(a: 1)\nk.a = \"s\"\n"), "E0103", "prop `a` of `Ix#a=`");
}

#[test]
fn a_setter_accuses_a_literal_that_breaks_its_prop() {
    accuses(&format!("{PT}p = Pt.new(x: 1)\np.x = \"s\"\n"), "E0103", "prop `x` of `Pt#x=` expects Integer, got String");
    silent(&[&format!("{PT}p = Pt.new(x: 1)\np.x = 5\np.n = nil\np.n = \"s\"\n")]);
    silent(&[&a_struct("  prop :a, Integer\n  def a=(v)\n    @a = v.to_i\n  end", "v = A.new(a: 1)\nv.a = \"5\"")]);
}

#[test]
fn a_read_only_prop_has_no_writer() {
    accuses(&format!("{PT}Pt.new(x: 1).y = \"b\"\n"), "E0101", "undefined method `y=` for `Pt`");
    accuses(&a_struct("  prop :a, Integer, immutable: true", "A.new(a: 1).a = 2"), "E0101", "`a=`");
    silent(&[&a_struct("  prop :a, Integer, immutable: false", "A.new(a: 1).a = 2")]);
}

#[test]
fn a_writer_defined_elsewhere_answers() {
    let call = "v = A.new(a: 1)\nv.a = 2";
    silent(&[&a_struct("  const :a, Integer\n  attr_writer :a", call)]);
    silent(&[&a_struct("  const :a, Integer\n  private attr_writer :a\n  def go\n    self.a = 2\n  end", "A.new(a: 1).go")]);
    // The index files `private attr_writer :a` itself; only `defines_inline` sees this one.
    silent(&[&a_struct("  const :a, Integer\n  private define_method(:a=) { |v| @a = v }\n  def go\n    self.a = 2\n  end", "A.new(a: 1).go")]);
    silent(&[&a_struct("  const :a, Integer\n  def method_missing(name, *args) = args.first\n  def respond_to_missing?(*) = true", call)]);
    silent(&["module W\n  def a=(v)\n    @a = v\n  end\nend\n", &a_struct("  include W\n  const :a, Integer", call)]);
    silent(&["class Object\n  def a=(v)\n    v\n  end\nend\n", &a_struct("  const :a, Integer", call)]);
    silent(&["Object.class_eval(\"def a=(v) = v\")\n", &a_struct("  const :a, Integer", call)]);
    silent(&["[A].each { |k| k.define_method(:a=) { |v| v } }\n", &a_struct("  const :a, Integer", call)]);
    silent(&[&a_struct("  const :a, Integer", "v = A.new(a: 1)\nv.a = 2 if v.respond_to?(:a=)")]);
}

#[test]
fn a_reader_is_typed_only_on_the_new_that_built_it() {
    accuses(&format!("{PT}Pt.new(x: 1).x.upcase\n"), "E0101", "`upcase`");
    accuses(&format!("{PT}v = [1].size\nPt.new(x: v).x.upcase\n"), "E0101", "`upcase`");
    accuses(&format!("{PT}Pt.new(x: 1).y.succc\n"), "E0101", "`succc`");
    accuses(&format!("{PT}Pt.new(x: 1).z.upcase\n"), "E0101", "`upcase`");
    silent(&[&format!("{PT}Pt.new(x: 1).x.succ\nPt.new(x: 1).z.succ\nPt.new(x: 1).y.upcase\n")]);
    // Measured: all three hand back a String from an Integer prop.
    silent(&[
        "class A < T::Struct\n  prop :a, Integer\nend\n",
        "A.from_hash({\"a\" => \"s\"}).a.upcase\nA.new(a: 1).with(a: \"s\").a.upcase\nv = A.new(a: 1)\nv.instance_variable_set(:@a, \"s\")\nv.a.upcase\n",
    ]);
}

#[test]
fn a_nilable_prop_left_out_is_nil() {
    accuses(&format!("{PT}Pt.new(x: 1).n.upcase\n"), "E0101", "`upcase`");
    silent(&[&format!("{PT}Pt.new(x: 1).n&.upcase\nPt.new(x: 1, n: \"a\").n.upcase\nv = [\"a\"].first\nPt.new(x: 1, n: v).n.upcase\n")]);
    silent(&["nil&.zork(1.upcase)\n"]);
    silent(&[&a_struct("  prop :a, T.nilable(String), ifunset: \"s\"", "A.new.a.upcase")]);
}

#[test]
fn a_default_is_read_back_as_written() {
    silent(&[&a_struct("  prop :a, Integer, default: \"s\"\n  prop :b, String, default: \"s\".freeze\n  prop :c, Integer, default: \"s\".itself", "A.new.a.upcase\nA.new.b.upcase\nA.new.c.upcase")]);
    accuses(&a_struct("  prop :b, String, default: \"s\".freeze", "A.new.b.succc"), "E0101", "`succc`");
}

#[test]
fn a_redefined_reader_is_not_typed() {
    silent(&[&a_struct("  prop :a, Integer\n  def a = \"s\"", "A.new(a: 1).a.upcase")]);
}

#[test]
fn a_project_class_is_a_prop_type() {
    let node = "class Node\nend\n";
    accuses(&format!("{node}{}", a_struct("  prop :a, Node", "A.new(a: 1)")), "E0103", "expects Node, got Integer");
    // `Utils` is `T::Props::Utils` inside a struct body, never the project's.
    let found = errors(&["class Utils\nend\n", &a_struct("  prop :a, Utils", "A.new(a: 1)")]);
    assert!(found.is_empty(), "{found:?}");
    // A constant of the struct itself wins over the outer one.
    silent(&[&format!("{node}{}", a_struct("  Node = T.type_alias { Integer }\n  prop :a, Node", "A.new(a: 1)"))]);
}

#[test]
fn enum_values_is_an_array() {
    accuses(&format!("{SUIT}Suit.values.zork\n"), "E0101", "`zork`");
    silent(&[&format!("{SUIT}Suit.values.size\nSuit.values.first.serialize\nSuit.deserialize(\"h\")\nSuit::Spades.serialize\nSuit.each_value.to_a\n")]);
    silent(&[&format!("{}Suit.values.zork\n", SUIT.replace("class Suit < T::Enum\n", "class Suit < T::Enum\n  def self.values = Struct.new(:zork).new(1)\n"))]);
    silent(&["module V\n  def values = Struct.new(:zork).new(1)\nend\n", &format!("{}Suit.values.zork\n", SUIT.replace("class Suit < T::Enum\n", "class Suit < T::Enum\n  extend V\n"))]);
    silent(&[&format!("{SUIT}def Suit.values = Struct.new(:zork).new(1)\nSuit.values.zork\n")]);
}

#[test]
fn an_asserted_raise_and_a_dead_branch_are_not_defects() {
    silent(&[&format!("{PT}assert_raises(ArgumentError) {{ Pt.new }}\nif false\n  Pt.new\n  Pt.new(x: 1, w: 2)\nend\n")]);
}
