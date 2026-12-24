//! FP-MODTSIG (2026-12-24, sorbet-parity probe `module_include_tsig`):
//! `class Module; include T::Sig; end` in a project that does NOT vendor
//! sorbet-runtime puts sorbet-runtime's `sig` on every class and module
//! object, but the declared `T::Sig` stub carries no methods, so the
//! core-reopening consult found no literal `def sig` and every class-body
//! `sig { ... }` was a false E0101. Homebrew/brew never showed it because
//! it vendors sorbet-runtime, whose `def sig` the consult reads literally.
//!
//! Fixtures in `testdata/module_include_tsig/` need sorbet-runtime to run,
//! so no test here spawns MRI (the bare `ruby` other suites use cannot load
//! it). Each fixture was run under MRI 3.4.2 with sorbet-runtime
//! 0.6.13437 (`scripts/sorbet-parity/pin_runtime.rb`, 2026-12-24): the
//! three `_resolves` fixtures exit 0,
//! `core_reopening_tsig_typo_still_accuses.rb` raises `NoMethodError` on
//! both blamed lines (line 18 under its `rescue`), and
//! `core_reopening_tsig_contract_still_accuses.rb` raises `TypeError` on
//! its blamed call. The pinned MRI judgment
//! of the probe itself lives in `scripts/sorbet-parity`.
//!
//! Mutants: `scripts/class-object-flip-mutants.sh` CO-X6, CO-X7, CO-Z9.

fn diags(name: &str) -> Vec<String> {
    let dir = concat!(env!("CARGO_MANIFEST_DIR"), "/../../testdata/module_include_tsig");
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
            format!("{}:{}:{}", l + 1, c + 1, d.code)
        })
        .collect()
}

/// The reopening form, on a class body and a module body.
#[test]
fn core_reopening_tsig_answers_sig_without_vendored_runtime() {
    let d = diags("core_reopening_tsig_resolves.rb");
    assert!(d.is_empty(), "MRI runs this clean, got {d:?}");
}

/// The call form, `Module.include(T::Sig)`.
#[test]
fn core_call_tsig_answers_sig_without_vendored_runtime() {
    let d = diags("core_call_tsig_resolves.rb");
    assert!(d.is_empty(), "MRI runs this clean, got {d:?}");
}

/// A project reopening of `T::Sig` (the runtime is still a gem) keeps the
/// answer: requiring the untouched declared stub would re-accuse code MRI
/// runs clean (cubic review of #35).
#[test]
fn project_reopened_tsig_still_answers_sig() {
    let d = diags("project_reopened_tsig_resolves.rb");
    assert!(d.is_empty(), "MRI runs this clean, got {d:?}");
}

/// Control: the contract the `sig` declares still accuses a written
/// literal that breaks it (cubic review of #35).
#[test]
fn core_reopening_tsig_contract_still_accuses() {
    assert_eq!(diags("core_reopening_tsig_contract_still_accuses.rb"), vec!["17:23:E0103"]);
}

/// Control: the `T::Sig` answer is keyed on `sig` and stays on the
/// class-object track. A misspelling on the class object and `sig` on an
/// instance both keep their E0101.
#[test]
fn core_reopening_tsig_typo_still_accuses() {
    assert_eq!(
        diags("core_reopening_tsig_typo_still_accuses.rb"),
        vec!["18:12:E0101", "22:14:E0101"]
    );
}
