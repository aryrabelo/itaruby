//! The dark singleton census: what the class-object track WOULD accuse.
//!
//! Since 2026-09-21 the `Ty::Class` `MethodLookup::NotFound` arm EMITS
//! E0101. Singleton lookup already excludes open/incomplete ancestry;
//! the RBI wrapper only softens that verdict. The census stays on
//! as the instrument that would show the next population arriving. This
//! suite pins both sides:
//!
//! * the two gap fixtures must bucket `closed_notfound` and emit E0101;
//! * a receiver stood down by a dynamic-definer mark stays silent and
//!   buckets `open`; removing the singleton lookup's open-ancestor guard
//!   must produce a false E0101, not merely change a census label;
//! * resolved calls and non-project receivers record nothing at all;
//! * a top-level module this tree writes only as a namespace (issue #6,
//!   FP-B) stays silent and buckets `open(Project(NamespaceOnlyModule))`,
//!   while every shape the rule leaves out (methods or mixins of its own,
//!   a nested module, a constants-only module, a class) still accuses.
//! * a `def X.m` written outside `X`'s body (issue #6, FP-C) answers on
//!   the singleton of what `X` names in the def's lexical scope, while a
//!   typo, or the same spelling elsewhere, still accuses.
//!
//! Diagnostics are checked alongside the census labels: an open receiver
//! must stay silent, while a closed receiver with the same typo must accuse.

use itaruby_semantic::{check_file_dark, Db, LineIndex, ProjectFiles, SourceFile};

/// (rendered diagnostics, records as `receiver method verdict-tag`).
fn dark_fixture(name: &str) -> (Vec<String>, Vec<String>) {
    let dir = concat!(env!("CARGO_MANIFEST_DIR"), "/../../testdata/dark_singleton");
    let path = format!("{dir}/{name}");
    let text = std::fs::read_to_string(&path).unwrap();
    let db = Db::default();
    let file = SourceFile::new(&db, path.clone().into(), text.clone());
    ProjectFiles::new(&db, vec![file]);
    let li = LineIndex::new(&text);
    let (diags, recs) = check_file_dark(&db, file);
    let rendered = diags
        .iter()
        .map(|d| {
            let (l, c) = li.line_col(&text, d.start);
            format!("{}:{}:{} {}", l + 1, c + 1, d.code, d.message)
        })
        .collect();
    let tags = recs
        .into_iter()
        .map(|r| {
            let v = match r.verdict {
                itaruby_semantic::DarkVerdict::ClosedNotFound => "closed_notfound".to_string(),
                itaruby_semantic::DarkVerdict::Open(reason) => format!("open({reason})"),
                itaruby_semantic::DarkVerdict::KnownTail => "known_tail".to_string(),
            };
            format!("{} {} {}", r.receiver, r.method, v)
        })
        .collect();
    (rendered, tags)
}

/// GAP 1: the extend-provided class-method typo is the residue — bucketed
/// `closed_notfound`, still no diagnostic. (`Page.extend` itself also
/// buckets `open(inconclusive_no_blocker)`: the missing Class/Module tail —
/// measured here first.)
#[test]
fn extend_typo_accuses_on_the_class_object_track() {
    let (diags, recs) = dark_fixture("extend_typo.rb");
    assert_eq!(
        diags,
        vec!["19:6:E0101 undefined method `find_by_slog` for class `Page`".to_string()],
        "the residue bucket is exactly what the armed track accuses"
    );
    assert!(
        recs.iter().any(|r| r == "Page find_by_slog closed_notfound"),
        "the extend typo must be the residue bucket: {recs:?}"
    );
    assert_eq!(
        recs.iter().filter(|r| r.ends_with("closed_notfound")).count(),
        1,
        "exactly one residue site — nothing else in the fixture reads closed: {recs:?}"
    );
}

/// GAP 2: the concern-backbone typo, same expectation. (`Record.include`
/// buckets `open(inconclusive_no_blocker)` like gap 1's `extend`.)
#[test]
fn included_hook_typo_accuses_on_the_class_object_track() {
    let (diags, recs) = dark_fixture("included_hook_typo.rb");
    assert_eq!(
        diags,
        vec![
            "19:8:E0101 undefined method `default_scope_nmae` for class `Record`".to_string()
        ],
        "the residue bucket is exactly what the armed track accuses"
    );
    assert!(
        recs.iter()
            .any(|r| r == "Record default_scope_nmae closed_notfound"),
        "the concern typo must be the residue bucket: {recs:?}"
    );
    assert_eq!(
        recs.iter().filter(|r| r.ends_with("closed_notfound")).count(),
        1,
        "exactly one residue site: {recs:?}"
    );
}

/// CO-R: the unknown class-body call makes singleton lookup Inconclusive
/// before emission. Removing that lookup guard must fail the diagnostic
/// assertion, not just the census labels. The same typo without the DSL
/// must still accuse, so blanket singleton silence cannot pass.
#[test]
fn unrecognized_class_body_call_keeps_the_receiver_open() {
    let (diags, recs) = dark_fixture("open_receiver_typo.rb");
    assert!(diags.is_empty(), "an open receiver never diagnoses: {diags:?}");
    // Both class-object sites bucket open — the DSL call AND the typo it
    // stands down; not one of them may read closed.
    assert!(
        recs.contains(&"Widget load_nmae open(Project(UnknownClassBodyCall))".to_string()),
        "the stood-down typo must bucket open with the body-call blocker: {recs:?}"
    );
    assert!(
        recs.iter().all(|r| !r.ends_with("closed_notfound")),
        "an open receiver never reaches the residue bucket: {recs:?}"
    );
    let (closed_diags, closed_recs) = dark_fixture("closed_receiver_typo.rb");
    assert_eq!(
        closed_diags,
        vec!["9:8:E0101 undefined method `load_nmae` for class `Widget`".to_string()],
        "without the unknown DSL, the same typo must accuse"
    );
    assert_eq!(closed_recs, vec!["Widget load_nmae closed_notfound"]);
}

/// Issue #6, FP-B (CO-S): a top-level module this tree writes only as a
/// namespace, nesting its own definitions and nothing else, says nothing
/// about the module object's surface. forem reopens `honeycomb-beeline`'s
/// `Honeycomb` exactly this way, and every `Honeycomb.add_field` read as a
/// conclusive miss on code that runs. Both calls must stay silent and
/// bucket open with the reason that names this rule.
#[test]
fn namespace_only_module_stays_open() {
    let (diags, recs) = dark_fixture("namespace_only_module_stays_open.rb");
    assert!(diags.is_empty(), "a namespace-only module never diagnoses: {diags:?}");
    assert_eq!(
        recs,
        vec![
            "Beeline add_field open(Project(NamespaceOnlyModule))",
            "Beeline add_field open(Project(NamespaceOnlyModule))",
        ],
        "both calls bucket open with this rule's reason, and nothing reads closed"
    );
}

/// The surface half of the rule (CO-W): a module this tree gives methods of
/// its own is a module whose surface this tree writes. `Ledgerline`'s module
/// method and `Vaultbox`'s instance method each keep their module closed, so
/// both misses accuse (MRI raises `NoMethodError` on each line).
#[test]
fn namespace_module_with_own_methods_still_accuses() {
    let (diags, _recs) = dark_fixture("namespace_module_with_own_methods_accuses.rb");
    assert_eq!(
        diags,
        vec![
            "25:12:E0101 undefined method `entires` for class `Ledgerline`".to_string(),
            "26:10:E0101 undefined method `seal` for class `Vaultbox`".to_string(),
        ]
    );
}

/// Mixin edges are surface too: `extend`, `include` and `prepend` each keep
/// their module closed. One module per edge kind, so dropping any one kind
/// from the surface check silences exactly one of these lines.
#[test]
fn namespace_module_with_mixins_still_accuses() {
    let (diags, _recs) = dark_fixture("namespace_module_with_mixins_accuses.rb");
    assert_eq!(
        diags,
        vec![
            "33:9:E0101 undefined method `asist` for class `Toolkit`".to_string(),
            "34:8:E0101 undefined method `asist` for class `Kitbag`".to_string(),
            "35:9:E0101 undefined method `asist` for class `Gearbox`".to_string(),
        ]
    );
}

/// CO-T: the rule stops at the top level. `Sigil::Util` nests a class and
/// writes nothing else, like the reopened gem module above, but it sits
/// under the project's own `Sigil`: the shape of discourse's
/// `DiscourseAi::Utils::DiffUtils`, whose misses are audited true positives.
#[test]
fn nested_namespace_module_still_accuses() {
    let (diags, recs) = dark_fixture("nested_namespace_module_still_accuses.rb");
    assert_eq!(
        diags,
        vec!["17:13:E0101 undefined method `parse` for class `Sigil::Util`".to_string()]
    );
    assert_eq!(recs, vec!["Sigil::Util parse closed_notfound"]);
}

/// CO-U: a module holding only constants nests no definition. It is a
/// constant holder, not a namespace this tree reopened, so its miss accuses.
#[test]
fn constants_only_module_still_accuses() {
    let (diags, recs) = dark_fixture("constants_only_module_still_accuses.rb");
    assert_eq!(
        diags,
        vec!["9:8:E0101 undefined method `interval` for class `Beacon`".to_string()]
    );
    assert_eq!(recs, vec!["Beacon interval closed_notfound"]);
}

/// CO-V: modules only, the one shape the FP-B measurement found. A class
/// that nests nothing but its own error class keeps accusing.
#[test]
fn namespace_only_class_still_accuses() {
    let (diags, recs) = dark_fixture("namespace_only_class_still_accuses.rb");
    assert_eq!(
        diags,
        vec!["11:7:E0101 undefined method `connect` for class `Relay`".to_string()]
    );
    assert_eq!(recs, vec!["Relay connect closed_notfound"]);
}

/// Issue #6, FP-C (CO-FC1): `def Fpc.lcs` at top level, and `def
/// FpcAlias.via_alias` through a literal alias, define on `Fpc`'s
/// singleton (redmine's `def Diff.lcs`). Both calls run on MRI and stay
/// silent; the typo `lcz` raises `NoMethodError` and keeps its E0101.
#[test]
fn outside_def_on_constant_lands_on_its_singleton() {
    let (diags, recs) = dark_fixture("outside_def_on_constant.rb");
    assert_eq!(
        diags,
        vec!["15:7:E0101 undefined method `lcz` for class `Fpc`".to_string()],
        "only the typo accuses"
    );
    assert_eq!(recs, vec!["Fpc lcz closed_notfound"]);
}

/// Issue #6, FP-C (CO-FC2/CO-FC3): the receiver resolves in the lexical
/// scope where the def is written. Inside `module FplHost`, `Fpl` is
/// `FplHost::Fpl`; the top-level `Fpl` sharing its spelling never gets
/// `only_inner`, and MRI raises `NoMethodError` on that call.
#[test]
fn outside_def_resolves_in_its_lexical_scope() {
    let (diags, recs) = dark_fixture("outside_def_lexical_scope.rb");
    assert_eq!(
        diags,
        vec!["18:5:E0101 undefined method `only_inner` for class `Fpl`".to_string()],
        "the inner module answers, the same-spelled top-level one does not"
    );
    assert_eq!(recs, vec!["Fpl only_inner closed_notfound"]);
}

/// Issue #6, FP-C (CO-FC10): a receiver that resolves to no class files
/// nothing. Inside `FpuHost`, `Fpu` holds a runtime value; the top-level
/// `Fpu` never gets `only_inner`, and MRI raises `NoMethodError` there.
#[test]
fn outside_def_on_an_unresolved_receiver_files_nothing() {
    let (diags, recs) = dark_fixture("outside_def_unresolved_receiver.rb");
    assert_eq!(
        diags,
        vec!["16:5:E0101 undefined method `only_inner` for class `Fpu`".to_string()],
        "the same-spelled top-level module does not answer"
    );
    assert!(recs.contains(&"Fpu only_inner closed_notfound".to_string()), "{recs:?}");
}

/// Issue #6, FP-C (CO-FC5): two outside definitions of one name leave no
/// provable arity. MRI runs the second, two-argument body; keeping the
/// first one's arity would be a false E0102.
#[test]
fn outside_def_twice_has_no_provable_arity() {
    let (diags, recs) = dark_fixture("outside_def_twice.rb");
    assert!(diags.is_empty(), "no arity is provable: {diags:?}");
    assert!(recs.is_empty(), "the call resolves: {recs:?}");
}

/// Issue #6, FP-C (CO-FC8): an outside def that replaces a `def self.m`
/// from the class body leaves neither the first arity nor the first
/// return type provable. A name nobody defined still accuses.
#[test]
fn outside_def_replacing_an_in_body_def_proves_nothing() {
    let (diags, recs) = dark_fixture("outside_def_replaces_in_body.rb");
    assert_eq!(
        diags,
        vec!["16:5:E0101 undefined method `trio` for class `Fpb`".to_string()],
        "only the undefined name accuses"
    );
    assert_eq!(recs, vec!["Fpb trio closed_notfound"]);
}

/// Issue #6, FP-C (CO-FC9): the `#:` signature of a replaced body types no
/// caller. MRI prints "S".
#[test]
fn outside_def_replacing_an_rbs_signed_def_drops_the_signature() {
    let (diags, recs) = dark_fixture("outside_def_replaces_rbs_sig.rb");
    assert!(diags.is_empty(), "the replaced signature types nothing: {diags:?}");
    assert!(recs.is_empty(), "the call resolves: {recs:?}");
}

/// Issue #6, FP-C: one outside def, and nothing else under that name, is
/// the body that runs. Its arity and its return type still accuse.
#[test]
fn single_outside_def_still_accuses() {
    let (diags, _) = dark_fixture("outside_def_single.rb");
    let codes: Vec<&str> = diags.iter().filter_map(|d| d.split_whitespace().next()).collect();
    assert_eq!(codes, ["10:7:E0102", "11:12:E0101"], "{diags:?}");
}

/// Issue #6, FP-C (CO-FC6): a method filed from outside never carries a
/// Sorbet contract. The sig reaches `Fps` only through an alias, so the
/// String argument stays silent.
#[test]
fn outside_def_never_carries_a_contract() {
    let (diags, recs) = dark_fixture("outside_def_sig_inert.rb");
    assert!(diags.is_empty(), "an outside def is no contract: {diags:?}");
    assert!(!recs.iter().any(|r| r.starts_with("Fps twice")), "the call resolves: {recs:?}");
}

/// Issue #6, FP-C (CO-FC7): `def FprAlias.scale` replaces the in-body
/// `def self.scale` and its sig through an alias, so the sig governs no
/// body that runs. The body that does run takes the String.
#[test]
fn outside_def_redefinition_drops_the_contract() {
    let (diags, recs) = dark_fixture("outside_def_redefines_contract.rb");
    assert!(diags.is_empty(), "a redefined sig is no contract: {diags:?}");
    assert!(!recs.iter().any(|r| r.starts_with("Fpr scale")), "the call resolves: {recs:?}");
}

/// Issue #6 (CO-FC11/CO-FC12): `def Fqm.method_missing` outside the class
/// makes only the class object unreadable, its subclasses' included. The
/// instance answers nothing new and keeps its E0101.
#[test]
fn outside_method_missing_silences_only_the_class_object() {
    let (diags, _) = dark_fixture("outside_def_method_missing.rb");
    assert_eq!(diags, ["15:9:E0101 undefined method `anything` for `Fqm`"]);
}

/// Issue #6 (CO-FC13/CO-FC14): parentheses around a constant path name the
/// same receiver, whose arity stays proven. Any other expression in them
/// files nothing.
#[test]
fn outside_def_reads_a_parenthesized_receiver() {
    let (diags, _) = dark_fixture("outside_def_paren_receiver.rb");
    assert_eq!(
        diags,
        [
            "17:14:E0102 `one` expects 1 argument, got 0",
            "18:14:E0101 undefined method `three` for class `FqpHost::Fqp`",
            "19:14:E0101 undefined method `four` for class `FqpHost::Fqp`",
            "20:18:E0101 undefined method `two` for `FqpHost::Fqp`",
        ]
    );
}

/// Issue #6 (CO-FC15/CO-FC16/CO-FC19): an outside def in a method body
/// answers its name with no arity or return type, on the class its
/// receiver names there. Other names, other classes and instances accuse.
#[test]
fn outside_def_in_a_method_body_answers_only_its_name() {
    let (diags, _) = dark_fixture("outside_def_in_method.rb");
    assert_eq!(
        diags,
        [
            "30:5:E0101 undefined method `lote` for class `Fqi`",
            "31:5:E0101 undefined method `inner` for class `Fqi`",
            "32:9:E0101 undefined method `late` for `Fqi`",
        ]
    );
}

/// Issue #6: the same for an outside def in a block.
#[test]
fn outside_def_in_a_block_answers_only_its_name() {
    let (diags, _) = dark_fixture("outside_def_in_block.rb");
    assert_eq!(
        diags,
        [
            "15:5:E0101 undefined method `lote` for class `Fqb`",
            "16:9:E0101 undefined method `late` for `Fqb`",
        ]
    );
}

/// Issue #6 (CO-FC18): `Fqd.define_singleton_method(:m)` defines `m` on
/// `Fqd`, alone or replacing an outside def.
#[test]
fn outside_define_singleton_method_answers_only_its_name() {
    let (diags, _) = dark_fixture("outside_define_singleton_method.rb");
    assert_eq!(
        diags,
        [
            "16:5:E0101 undefined method `lote` for class `Fqd`",
            "17:9:E0101 undefined method `late` for `Fqd`",
        ]
    );
}

/// Resolved calls never enter the residue bucket. (`Page.extend` itself
/// buckets `open(inconclusive_no_blocker)` — the missing tail, as in the
/// gap fixtures; the RESOLVED `find_by_slug` records nothing.)
#[test]
fn resolved_call_records_nothing() {
    let (diags, recs) = dark_fixture("extend_correct.rb");
    assert!(diags.is_empty(), "correct code stays silent: {diags:?}");
    assert!(
        recs.iter().all(|r| !r.ends_with("closed_notfound")),
        "a resolved lookup is never residue: {recs:?}"
    );
}

/// Non-project receivers (the SecureRandom/Kernel FP population) never reach
/// the class-object arms and so never bucket.
#[test]
fn foreign_receiver_records_nothing() {
    let (diags, recs) = dark_fixture("stdlib_receiver.rb");
    assert!(diags.is_empty(), "{diags:?}");
    assert!(recs.is_empty(), "no class-object site, no record: {recs:?}");
}

/// Bead ita-tail: the headline tail call — a bare `raise` in a `def self.`
/// body — is INVENTORY silence, bucketed `known_tail`, never residue. The
/// census label is the two-sided guard: a mutant that drops `raise` (or any
/// generated private) from the tail set flips this fixture to
/// `closed_notfound` and fails here.
#[test]
fn kernel_tail_raise_buckets_known_tail_and_still_silent() {
    let (diags, recs) = dark_fixture("kernel_tail_raise_silently.rb");
    assert!(diags.is_empty(), "tail silence never diagnoses: {diags:?}");
    assert!(
        recs.iter().any(|r| r == "Importer raise known_tail"),
        "the bare raise must bucket known_tail: {recs:?}"
    );
    assert!(
        recs.iter().all(|r| !r.ends_with("closed_notfound")),
        "a tail name never reaches the residue bucket: {recs:?}"
    );
}

/// The rest of the measured tail family, same expectation, one assertion
/// per name: `rand`/`caller`/`Array`/`URI`/`puts`/`sleep`/`block_given?`/
/// `require_relative` all bucket `known_tail` (the exact names the census
/// histogram carried).
#[test]
fn kernel_tail_family_buckets_known_tail() {
    let (diags, recs) = dark_fixture("kernel_tail_bare_call_family_silent.rb");
    assert!(diags.is_empty(), "tail silence never diagnoses: {diags:?}");
    for m in [
        "rand",
        "caller",
        "Array",
        "URI",
        "puts",
        "sleep",
        "block_given?",
        "require_relative",
    ] {
        assert!(
            recs.iter().any(|r| *r == format!("Probe {m} known_tail")),
            "tail name {m} must bucket known_tail: {recs:?}"
        );
    }
    assert!(
        recs.iter().all(|r| !r.ends_with("closed_notfound")),
        "no tail name reaches the residue bucket: {recs:?}"
    );
}

/// A bare tail call at CLASS-BODY level runs with the class object as
/// `self` too, and buckets `known_tail` the same way.
#[test]
fn class_body_kernel_tail_buckets_known_tail() {
    let (diags, recs) = dark_fixture("class_body_kernel_tail_still_silent.rb");
    assert!(diags.is_empty(), "tail silence never diagnoses: {diags:?}");
    assert!(
        recs.iter().any(|r| r == "Boot puts known_tail"),
        "the class-body puts must bucket known_tail: {recs:?}"
    );
    assert!(
        recs.iter().all(|r| !r.ends_with("closed_notfound")),
        "no tail name reaches the residue bucket: {recs:?}"
    );
}

/// PRECEDENCE: the project defines `raise` on the class object, so the call
/// RESOLVES — the inventory is never consulted, and a resolved lookup
/// records nothing at all. The mutant this fails: consulting the tail
/// before the project's own method table (blanket suppression).
#[test]
fn project_defined_raise_resolves_and_records_nothing() {
    let (diags, recs) = dark_fixture("project_defined_raise_wins_over_inventory.rb");
    assert!(diags.is_empty(), "correct code stays silent: {diags:?}");
    assert!(
        recs.iter().all(|r| !r.starts_with("Uploader ")),
        "a project-defined raise must resolve, never bucket (let alone known_tail): {recs:?}"
    );
    assert!(
        recs.iter().all(|r| !r.ends_with("known_tail")),
        "the tail label never lands on a resolved call: {recs:?}"
    );
}

/// The typo inside a `def self.` body is conclusive until proven otherwise.
/// Before the flip (bead ita-sgl closes the gap), a TYPO inside a `def self.`
/// body on a singleton-mixin receiver like `Job` would stay silent. After the
/// flip, the typo is a certain `NoMethodError` — the receiver's resolved
/// singleton ancestry includes the three installed names, not this typo, and
/// the class-object track reports it. The name must be one of the three
/// installed names for the softening to apply; a typo fails the gate.
#[test]
fn singleton_tail_typo_accuses_after_the_flip() {
    let (diags, recs) = dark_fixture("singleton_tail_typo_still_closed.rb");
    assert_eq!(
        diags.len(),
        1,
        "a non-tail typo is the residue, and the armed track accuses it: {diags:?}"
    );
    assert!(
        recs.iter().any(|r| r == "Job performm closed_notfound"),
        "a non-tail typo must stay in the residue bucket: {recs:?}"
    );
    assert_eq!(
        recs.iter().filter(|r| r.ends_with("closed_notfound")).count(),
        1,
        "exactly one residue site: {recs:?}"
    );
}

/// Bead ita-nst: the nested `def self.fetch_data` now RESOLVES, so the
/// census records nothing for it — before the filing this exact fixture
/// bucketed `Report fetch_data closed_notfound` (the red that motivated
/// the bead, measured on discourse's `EmotionDashboardReport` shape).
#[test]
fn nested_def_self_in_block_resolves_and_records_nothing() {
    let (diags, recs) = dark_fixture("nested_def_self_in_block_resolves.rb");
    assert!(diags.is_empty(), "resolution is silence: {diags:?}");
    assert!(
        recs.iter().all(|r| !r.ends_with("closed_notfound")),
        "a resolved nested def is never residue: {recs:?}"
    );
    assert!(
        recs.iter().all(|r| !r.contains(" fetch_data ")),
        "fetch_data must not appear in any record: {recs:?}"
    );
}

/// Bead ita-census: `method_return`'s nested cross-file body walk must
/// stand the census DOWN. Its byte offsets belong to `m.file`, while
/// `dark_record` attributes every record to the file under the cursor —
/// the same mismatch hover and `cast_comments` already stand down for.
/// Measured on discourse before the fix: 132k of 319k rows rendered
/// line 0 (the foreign byte is not a char boundary in the attributed
/// file), live sites appeared as exact duplicates (own walk plus every
/// host that pulled the body), and ghost sites appeared in files that
/// never call them. The host fixture here has NO census-able site of
/// its own, so any record at all in `a_recs` is a foreign-span ghost.
#[test]
fn census_foreign_body_walk_records_nothing_in_the_host() {
    let dir = concat!(env!("CARGO_MANIFEST_DIR"), "/../../testdata/dark_singleton");
    let b_path = format!("{dir}/census_host_b.rb");
    let a_path = format!("{dir}/census_host_a.rb");
    let b_text = std::fs::read_to_string(&b_path).unwrap();
    let a_text = std::fs::read_to_string(&a_path).unwrap();
    let db = Db::default();
    let b = SourceFile::new(&db, b_path.into(), b_text);
    let a = SourceFile::new(&db, a_path.into(), a_text);
    ProjectFiles::new(&db, vec![a, b]);
    let (a_diags, a_recs) = check_file_dark(&db, a);
    let (b_diags, b_recs) = check_file_dark(&db, b);
    assert!(a_diags.is_empty(), "calling into b stays silent: {a_diags:?}");
    assert_eq!(
        b_diags.len(),
        1,
        "the residue is exactly one armed accusation, in its OWN file: {b_diags:?}"
    );
    assert!(
        a_recs.is_empty(),
        "the host file must record nothing from the foreign body walk: {a_recs:?}"
    );
    assert_eq!(
        b_recs
            .iter()
            .filter(|r| matches!(r.verdict, itaruby_semantic::DarkVerdict::ClosedNotFound))
            .count(),
        1,
        "exactly one residue site, emitted by its own file's walk: {b_recs:?}"
    );
}
