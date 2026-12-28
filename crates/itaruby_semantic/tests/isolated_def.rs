//! `method_return` parses the one `def` it infers, not its whole file
//! (`check.rs`'s `BodyWalk`). Two things must hold: an edit is always
//! seen, and the def alone reads exactly as it does inside its file.
//!
//! Every fixture calls `absent` on what `Factory#make` returns. `Widget`
//! does not define it and `Gadget` does, so one E0101 naming `Widget`
//! says which body was read; silence says `Gadget` or no inference.

use itaruby_semantic::{check_file, Db, ProjectFiles, SourceFile};
use salsa::Setter;

const CONSUMER: &str = "\
class Widget
end

class Gadget
  def absent; end
end

class Consumer
  def run
    Factory.new.make.absent
  end
end
";

fn project(factory: &str) -> (Db, SourceFile, SourceFile) {
    let db = Db::default();
    let factory = SourceFile::new(&db, "inline/factory.rb".into(), factory.to_string());
    let consumer = SourceFile::new(&db, "inline/consumer.rb".into(), CONSUMER.to_string());
    ProjectFiles::new(&db, vec![factory, consumer]);
    (db, factory, consumer)
}

fn codes(db: &Db, file: SourceFile) -> Vec<(&'static str, bool)> {
    check_file(db, file).iter().map(|d| (d.code, d.message.contains("Widget"))).collect()
}

fn accused(factory: &str) -> bool {
    let (db, file, consumer) = project(factory);
    assert_eq!(codes(&db, file), [], "the factory itself must be clean:\n{factory}");
    match codes(&db, consumer)[..] {
        [] => false,
        [("E0101", true)] => true,
        ref other => panic!("unexpected {other:?} for:\n{factory}"),
    }
}

/// The edit keeps every span, so everything `file_defs` records about the
/// file is equal before and after: only the text says the body changed.
#[test]
fn an_edit_that_moves_nothing_is_seen_by_the_other_file() {
    let widget = "class Factory\n  def make\n    Widget.new\n  end\nend\n";
    let (mut db, factory, consumer) = project(widget);
    assert_eq!(codes(&db, consumer), [("E0101", true)]);
    factory.set_text(&mut db).to(widget.replace("Widget", "Gadget"));
    assert_eq!(codes(&db, consumer), []);
    factory.set_text(&mut db).to(widget.to_string());
    assert_eq!(codes(&db, consumer), [("E0101", true)]);
}

/// The def moves: a span kept from the old text would cut the new one.
#[test]
fn an_edit_above_the_def_is_seen_by_the_other_file() {
    let body = "  def make\n    Gadget.new\n  end\nend\n";
    let (mut db, factory, consumer) = project(&format!("class Factory\n{body}"));
    assert_eq!(codes(&db, consumer), []);
    let moved = format!("# é\nclass Factory\n  def other; end\n{}", body.replace("Gadget", "Widget"));
    factory.set_text(&mut db).to(moved);
    assert_eq!(codes(&db, consumer), [("E0101", true)]);
}

/// The heredoc's body starts on the line after the def's first one, so it
/// lies INSIDE the def's span: read alone, it would be the code
/// `return Gadget.new`.
#[test]
fn a_heredoc_opened_before_the_def_is_not_read_as_its_body() {
    assert!(accused(
        "class Factory\n  LABEL = <<TEXT; def make\n    return Gadget.new\nTEXT\n    Widget.new\n  end\nend\n"
    ));
}

/// The heredoc's body, where `made` is assigned, lies after the def's
/// span: read alone, `made` would be a call to nothing.
#[test]
fn a_heredoc_that_ends_after_the_def_is_read_whole() {
    assert!(accused(
        "class Factory\n  def make = (<<~TEXT; made)\n    #{made = Widget.new}\n  TEXT\nend\n"
    ));
}

/// Heredocs and `<<` inside the body do not depend on the rest.
#[test]
fn a_heredoc_inside_the_def_is_read_alone() {
    assert!(accused(
        "class Factory\n  def make\n    x = <<~TEXT\n      return Gadget.new\n    TEXT\n    [] << x\n    Widget.new\n  end\nend\n"
    ));
}

/// In `Shift_JIS` the last byte of `É` and the backslash are one character,
/// so the string ends there and `Widget.new` is code; in UTF-8 the quote
/// is escaped and the whole line is one string.
#[test]
fn a_declared_encoding_reaches_the_def() {
    let body = "class Factory\n  def make\n    \"É\\\"; Widget.new # \"\n  end\nend\n";
    assert!(accused(&format!("# encoding: shift_jis\n{body}")));
    assert!(!accused(body));
}

/// The whole-file search never enters another def's body, so this return
/// was never inferred; parsing the def alone must not start to.
#[test]
fn a_def_the_file_search_does_not_reach_has_no_inferred_return() {
    assert!(!accused("class Factory\n  def setup\n    def make\n      Widget.new\n    end\n  end\nend\n"));
    assert!(accused("class Factory\n  if true\n    def make\n      Widget.new\n    end\n  end\nend\n"));
}

/// A `def` passed to a visibility macro is searched through the call
/// (`public`, so the consumer may call it), and alone it starts mid-line:
/// it must read as it does behind the macro.
#[test]
fn a_def_behind_a_visibility_macro_is_read_alone() {
    assert!(accused("class Factory\n  public def make\n    Widget.new\n  end\nend\n"));
    assert!(accused("class Factory\n  public def make = Widget.new\nend\n"));
    assert!(accused("class Factory\n  public(public def make = Widget.new)\nend\n"));
    assert!(!accused("class Factory\n  public def make = Gadget.new\nend\n"));
}
