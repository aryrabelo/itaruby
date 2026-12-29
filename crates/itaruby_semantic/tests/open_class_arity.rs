//! Argument counts against a `def` an OPEN class writes, and calls that pass
//! keywords. The class body stays unread as far as absent names go; the
//! `def` itself is text, so a wrong count is reported unless something the
//! project shows may have replaced the method.
//!
//! Every fixture under `testdata/open_class_arity/` runs to the end on MRI
//! (`mri_runs_every_fixture`): each `*_silent` file makes only calls that
//! work, and each `*accuses` file fails unless every method it lists raises.

use std::path::PathBuf;

fn fixtures() -> PathBuf {
    PathBuf::from(concat!(env!("CARGO_MANIFEST_DIR"), "/../../testdata/open_class_arity"))
}

fn check(names: &[&str]) -> Vec<String> {
    let db = itaruby_semantic::Db::default();
    let files: Vec<_> = names
        .iter()
        .map(|name| {
            let path = fixtures().join(format!("{name}.rb"));
            let text = std::fs::read_to_string(&path).unwrap();
            (name, itaruby_semantic::SourceFile::new(&db, path, text.clone()), text)
        })
        .collect();
    itaruby_semantic::ProjectFiles::new(&db, files.iter().map(|(_, file, _)| *file).collect());
    itaruby_semantic::ClosedWorld::new(&db, true);
    let mut out = Vec::new();
    for (name, file, text) in &files {
        let li = itaruby_semantic::LineIndex::new(text);
        for d in itaruby_semantic::check_file(&db, *file) {
            let (line, _) = li.line_col(text, d.start);
            out.push(format!("{name}:{}: {} {}", line + 1, d.code, d.message));
        }
    }
    out
}

/// One test per `<name>_silent.rb`, so that a mutant names the shape it
/// breaks.
macro_rules! silent {
    ($($test:ident)*) => {$(
        #[test]
        fn $test() {
            assert_eq!(check(&[concat!(stringify!($test), "_silent")]), Vec::<String>::new());
        }
    )*};
}

silent! {
    absent_name
    abstract_stub
    alias_in_a_block
    alias_method_in_a_block
    alias_method_string
    anonymous_class
    bare_eval
    block_defines_the_name
    class_in_a_block
    computed_alias
    computed_alias_keyword
    computed_define_method
    computed_prepend
    computed_send
    computed_send_later
    computed_send_name
    computed_symbol
    constant_lists_the_name
    eval_string
    evaluated_on_a_peer
    extend_later
    extend_on_a_subclass
    extended_method_missing
    extended_module_in_front
    extended_object
    filter_block_defines_the_name
    include_on_a_subclass
    include_runs_code
    includer_overrides
    inherited_macro_defines_the_method
    load_hook
    macro_derives_the_name
    macro_names_the_method
    method_added
    method_added_by_module
    module_singleton_method
    open_class_in_front
    own_methods_listed
    own_singleton_method
    peer_definer_keeps_the_class_open
    prepend_in_a_block
    prepend_later
    prepended_class
    private_def_in_a_block
    private_definer_names_the_method
    private_macro_names_the_method
    private_with_method_missing
    project_macro_defines_the_method
    project_macro_prepends
    self_in_a_block
    send_extend_later
    send_prepend_in_the_body
    send_prepend_later
    singleton_class_patch
    singleton_definition_in_a_block
    singleton_include_later
    subclass_evals
    subclass_include_in_a_block
    subclass_include_runs_code
    subclass_macro_defines_the_method
    subclass_macro_names_the_method
    subclass_mixin_overrides
    subclass_overrides
    subclass_send_include
    two_definitions
    two_definitions_and_keywords
    unread_arguments
    unread_include_in_a_subclass
    unread_include_in_front
}

#[test]
fn open_class_reports_a_wrong_count() {
    assert_eq!(
        check(&["accuses"]),
        [
            "accuses:23: E0102 `tie` expects 1 to 2 arguments, got 0",
            "accuses:24: E0102 `tie` expects 1 to 2 arguments, got 3",
            "accuses:25: E0102 `hang` expects 1 argument, got 0",
            "accuses:26: E0102 `hang` expects 1 argument, got 2",
            "accuses:27: E0102 `drop` expects 1 argument, got 0",
            "accuses:28: E0102 `plain` expects 1 argument, got 2",
            "accuses:31: E0102 `make` expects 1 argument, got 0",
            "accuses:36: E0102 `tie` expects 1 to 2 arguments, got 0",
            "accuses:37: E0102 `make` expects 1 argument, got 0",
            "accuses:42: E0102 `hang` expects 1 argument, got 0",
        ]
    );
}

/// `send(:"#{name}=", value)` cannot mix a module in.
#[test]
fn a_computed_setter_is_no_mixin() {
    assert_eq!(
        check(&["computed_setter_accuses"]),
        [
            "computed_setter_accuses:15: E0102 `tie` expects 0 arguments, got 1",
            "computed_setter_accuses:25: E0102 `tie` expects 0 arguments, got 1",
        ]
    );
}

#[test]
fn anonymous_class_methods_stay_its_own() {
    let found = check(&["anonymous_class_accuses"]);
    assert_eq!(found.len(), 2, "{found:?}");
    assert!(found.iter().all(|d| d.contains("E0101")), "{found:?}");
}

/// Rails' `Person`: two gems' tests each write one, and the index merges
/// them. The file that writes the `def` runs it; another file proves nothing.
#[test]
fn two_unrelated_classes_share_a_path() {
    assert_eq!(
        check(&["namesake_a", "namesake_b"]),
        ["namesake_a:13: E0102 `where` expects 0 arguments, got 1"]
    );
}

#[test]
fn a_bare_namespace_is_not_a_second_body() {
    assert_eq!(
        check(&["namesake_a", "namespace_only"]),
        [
            "namesake_a:13: E0102 `where` expects 0 arguments, got 1",
            "namespace_only:9: E0102 `where` expects 0 arguments, got 1",
        ]
    );
}

#[test]
fn mri_runs_every_fixture() {
    let modern = std::process::Command::new("ruby")
        .args(["-e", "exit(RUBY_VERSION >= '3.0')"])
        .status()
        .is_ok_and(|s| s.success());
    if !modern {
        eprintln!("skipping: no Ruby 3 on PATH, the MRI leg is machine-dependent");
        return;
    }
    for entry in std::fs::read_dir(fixtures()).unwrap() {
        let path = entry.unwrap().path();
        // Read next to `namesake_a.rb`, never run alone.
        if path.ends_with("namespace_only.rb") {
            continue;
        }
        let out = std::process::Command::new("ruby").arg("-W0").arg(&path).output().unwrap();
        assert!(out.status.success(), "{}: {}", path.display(), String::from_utf8_lossy(&out.stderr));
    }
}
