//! Code the checker used to skip: the body of a `def` passed to a
//! class-body call (`private def x`, `private_class_method def self.x`,
//! `memoize def x`) and `recv[args] ||= value` with its `&&=`/`op=`
//! siblings. Skipping it hid errors, and also hid definitions and writes,
//! which made correct code read as an error.
//!
//! Every fixture under `testdata/unvisited_code/` was run on MRI: each
//! `*_accuses` method raises, each `*_silent`/`*_nothing` file exits 0.

fn check_fixture(name: &str) -> Vec<String> {
    let dir = concat!(env!("CARGO_MANIFEST_DIR"), "/../../testdata/unvisited_code");
    let path = format!("{dir}/{name}");
    let text = std::fs::read_to_string(&path).unwrap();
    let db = itaruby_semantic::Db::default();
    let file = itaruby_semantic::SourceFile::new(&db, path.into(), text.clone());
    itaruby_semantic::ProjectFiles::new(&db, vec![file]);
    itaruby_semantic::ClosedWorld::new(&db, true);
    let li = itaruby_semantic::LineIndex::new(&text);
    itaruby_semantic::check_file(&db, file)
        .iter()
        .map(|d| {
            let (l, c) = li.line_col(&text, d.start);
            format!("{}:{}:{}", l + 1, c + 1, d.code)
        })
        .collect()
}

#[test]
fn def_behind_a_visibility_macro_is_checked_on_its_own_track() {
    assert_eq!(
        check_fixture("visibility_prefix_accuses.rb"),
        ["6:26:E0101", "7:26:E0101", "8:30:E0101", "11:5:E0101", "15:30:E0101"]
    );
}

#[test]
fn def_behind_an_unknown_macro_is_checked() {
    assert_eq!(
        check_fixture("unknown_prefix_accuses.rb"),
        ["10:26:E0101", "11:34:E0101", "12:34:E0101"]
    );
}

#[test]
fn def_behind_an_unknown_macro_proves_no_arity_or_type() {
    assert_eq!(check_fixture("unknown_prefix_proves_nothing.rb"), Vec::<String>::new());
}

#[test]
fn def_passed_to_a_call_leaves_its_class_closed() {
    assert_eq!(check_fixture("closed_class_typo_accuses.rb"), ["9:16:E0101"]);
}

#[test]
fn definitions_and_writes_behind_a_prefix_are_seen() {
    assert_eq!(check_fixture("nested_prefix_silent.rb"), Vec::<String>::new());
}

#[test]
fn def_on_another_object_has_an_unknown_self() {
    assert_eq!(check_fixture("other_receiver_silent.rb"), Vec::<String>::new());
}

#[test]
fn def_behind_a_visibility_macro_keeps_its_return_type() {
    assert_eq!(check_fixture("private_return_accuses.rb"), ["5:26:E0101"]);
}

#[test]
fn index_write_is_checked() {
    assert_eq!(
        check_fixture("index_write_accuses.rb"),
        ["5:17:E0101", "10:17:E0101", "15:16:E0101", "19:7:E0101", "24:9:E0101"]
    );
}

#[test]
fn index_write_value_may_not_run() {
    assert_eq!(check_fixture("index_write_locals_silent.rb"), Vec::<String>::new());
}
