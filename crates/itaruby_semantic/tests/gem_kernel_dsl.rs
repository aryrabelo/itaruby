//! Bead ita-yxc: bare (implicit-receiver) calls into Kernel/top-level DSL
//! methods a PUBLIC gem mixes into `Object`/`Kernel` at runtime —
//! `Stoplight(...)` (stoplight gem), `Rainbow(...)` (rainbow gem), `_`/`s_`
//! (`fast_gettext`'s `FastGettext::Translation`, included in `Object`).
//! Round-5 audit across the four public corpora (2026-08-25) measured
//! these misresolving to a false `E0101` on every project class, since no
//! project ever defines them and no core inventory can enumerate a gem it
//! never loaded. Fixtures live under `testdata/gem_kernel_dsl/`:
//! `silence.rb` proves the fix (no diagnostics), `control.rb` proves the
//! allowlist is narrow (a genuinely unknown bare name still warns).
//! `project_kernel_reopening*.rb` (issue #6 FP-O) cover the project's own
//! `module Kernel`/`class Object`/`class BasicObject` reopenings on the
//! instance track.
//! Mechanism (gem DSL): `core::GEM_KERNEL_METHODS`, consulted by
//! `core::kernel_object_instance_method` — same fallback path bead ita-4xy
//! already wired for Ruby's own Kernel private methods
//! (`crates/itaruby_semantic/tests/lookup_gaps.rs`), no `index.rs`/
//! `check.rs` change needed.
//! Mechanism (FP-O): `Index::lookup_method` asks `core_chain_definition`
//! about the project's `Object`/`Kernel`/`BasicObject` reopenings after a
//! complete chain, Found-only and keyed on the name (`index.rs`).

fn sev(s: itaruby_semantic::Severity) -> &'static str {
    match s {
        itaruby_semantic::Severity::Error => "error",
        itaruby_semantic::Severity::Warning => "warning",
    }
}

fn check_fixture(name: &str) -> Vec<String> {
    let dir = concat!(env!("CARGO_MANIFEST_DIR"), "/../../testdata/gem_kernel_dsl");
    let path = format!("{dir}/{name}");
    let text = std::fs::read_to_string(&path).unwrap();
    let db = itaruby_semantic::Db::default();
    let file = itaruby_semantic::SourceFile::new(&db, path.into(), text.clone());
    itaruby_semantic::ProjectFiles::new(&db, vec![file]);
    let li = itaruby_semantic::LineIndex::new(&text);
    itaruby_semantic::check_file(&db, file)
        .iter()
        .map(|d| {
            let (l, c) = li.line_col(&text, d.start);
            format!("{}:{}:{} {} {}", l + 1, c + 1, sev(d.severity), d.code, d.message)
        })
        .collect()
}

/// G1: `Stoplight(...)`/`Rainbow(...)`/`_(...)`/`s_(...)` bare calls, each
/// on its own closed project class, must produce zero diagnostics.
#[test]
fn gem_kernel_dsl_bare_calls_stay_silent() {
    let diags = check_fixture("silence.rb");
    assert!(
        diags.is_empty(),
        "Stoplight/Rainbow/_/s_ are curated public-gem Kernel-level DSL \
         methods (bead ita-yxc): a bare self-send must never accuse E0101, \
         got: {diags:?}"
    );
}

/// G2: negative control — a bare call to a name genuinely absent from the
/// allowlist, on an otherwise identical closed project class, must still
/// accuse E0101. Proves `GEM_KERNEL_METHODS` narrowly allowlists the four
/// measured names rather than softening every bare miss.
#[test]
fn unrelated_bare_call_still_warns_e0101() {
    let diags = check_fixture("control.rb");
    assert_eq!(diags.len(), 1, "expected exactly one E0101, got: {diags:?}");
    assert!(
        diags[0].contains("E0101"),
        "expected E0101 on the genuinely unknown bare call, got: {diags:?}"
    );
    assert!(
        diags[0].contains("gem_kernel_dsl_totally_unknown_bare_call"),
        "expected the diagnostic to name the unresolved method, got: {diags:?}"
    );
}

/// Issue #6 FP-O: a project `module Kernel` / `class Object` reopening is
/// on every instance's dispatch, so a receiverless call to a name it
/// literally defines resolves. zammad's `module Kernel; def __(string)`
/// made 222 `__('...')` calls read as E0101.
#[test]
fn project_kernel_reopening_resolves_on_the_instance_track() {
    let diags = check_fixture("project_kernel_reopening.rb");
    assert!(diags.is_empty(), "resolution is silence, got: {diags:?}");
}

/// Control for FP-O: the consult is keyed on the NAME and is Found-only.
/// The `Kernel` reopening carries a computed `define_method`, and a name
/// it does not define still accuses at the call MRI raises on.
#[test]
fn project_kernel_reopening_undefined_name_still_accuses() {
    assert_eq!(
        check_fixture("project_kernel_reopening_control.rb"),
        vec!["22:5:error E0101 undefined method `fpo_absent` for `FpoLabeler`"]
    );
}

/// Bead ita-bgd: `BigDecimal(...)` is the same shape one gem further out
/// — a bundled gem's Kernel conversion function, invisible to
/// `gen-core-inventory.rb`'s `--disable-gems` harvest for exactly the
/// reason `gem` and `URI` are. Measured as 4 of rails' 33 class-object
/// census residue records, all in a module BODY (implicit receiver), so
/// the receiver is the module's class object.
#[test]
fn bundled_gem_kernel_conversion_function_stays_silent() {
    let diags = check_fixture("bigdecimal.rb");
    assert!(
        diags.is_empty(),
        "`Kernel#BigDecimal` comes from the bundled bigdecimal gem: a bare \
         call must never accuse E0101, got: {diags:?}"
    );
}

/// Issue #6 FP-I: `Kernel#Pathname` from a class method, an instance method
/// and a module body. brew's 18 B2 lines and solidus' `DummyApp`.
#[test]
fn stdlib_pathname_conversion_function_stays_silent() {
    let diags = check_fixture("pathname.rb");
    assert!(diags.is_empty(), "`Kernel#Pathname` is stdlib, got: {diags:?}");
}

/// Control for FP-I: a name that only looks like `Pathname` still accuses
/// from a class method.
#[test]
fn pathname_lookalikes_still_accuse_from_a_class_method() {
    assert_eq!(
        check_fixture("pathname_control.rb"),
        vec![
            "7:5:error E0101 undefined method `Pathnam` for class `FpiTypo`",
            "11:5:error E0101 undefined method `PathName` for class `FpiTypo`",
        ]
    );
}
