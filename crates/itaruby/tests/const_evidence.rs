//! Constants that exist at runtime and used to read as E0104 on
//! Homebrew/brew (issue #6, families W1-W4). Every channel here is
//! suppression-only, so each test carries both sides: the shape that must
//! be silent, and a misspelling beside it that must still be reported.
//! `scripts/ignore-indexing-mutants.sh` (CE-*) removes one decision at a
//! time and names the test that has to fail.

use std::path::Path;
use std::process::Command;

/// Writes `files` as a project of its own and returns the constants
/// `ita check` reports unresolved, in output order. Any other diagnostic
/// fails the test: silence on E0104 must not be bought with a new error.
fn unresolved(test: &str, files: &[(&str, &str)]) -> Vec<String> {
    let root = Path::new(env!("CARGO_TARGET_TMPDIR")).join("const_evidence").join(test);
    let _ = std::fs::remove_dir_all(&root);
    for (rel, text) in files {
        let path = root.join(rel);
        std::fs::create_dir_all(path.parent().unwrap()).unwrap();
        std::fs::write(path, text).unwrap();
    }
    let out = Command::new(env!("CARGO_BIN_EXE_ita"))
        .args(["check", "--format=json"])
        .arg(&root)
        .output()
        .expect("run `ita check`");
    // Warnings alone exit 0, so a crash never reads as silence.
    assert!(out.status.success(), "ita exited {:?}: {}", out.status, String::from_utf8_lossy(&out.stderr));
    let stdout = String::from_utf8(out.stdout).unwrap();
    stdout
        .lines()
        .map(|line| {
            let diag: serde_json::Value = serde_json::from_str(line).unwrap();
            let message = diag["message"].as_str().unwrap();
            message
                .strip_prefix("unresolved constant `")
                .and_then(|rest| rest.strip_suffix('`'))
                .unwrap_or_else(|| panic!("only E0104 is expected here: {line}"))
                .to_string()
        })
        .collect()
}

// -- W1: RSpec `stub_const` --------------------------------------------------

#[test]
fn stub_const_proves_the_exact_literal_path_in_its_file() {
    let spec = r#"
RSpec.describe "args" do
  before do
    stub_const("Cmd", Class.new)
    self.stub_const("Deep::Name", 1)
    stub_const("::Rooted", 1)
  end
  it("runs") { [Cmd.new, ::Cmd, Deep::Name, Rooted, Cmdd, Deep::Nam] }
end
"#;
    assert_eq!(unresolved("stub_exact", &[("a_spec.rb", spec)]), ["Cmdd", "Deep::Nam"]);
}

#[test]
fn stub_const_never_leaves_its_file() {
    let files = [("a_spec.rb", "stub_const(\"Cmd\", Class.new)\nCmd\n"), ("b_spec.rb", "Cmd\n")];
    assert_eq!(unresolved("stub_file", &files), ["Cmd"]);
}

#[test]
fn stub_const_with_an_unreadable_name_proves_nothing() {
    let spec = "name = \"Cmd\"\nstub_const(name, 1)\nstub_const(\"#{name}\", 1)\nstub_const(:Cmd, 1)\nstub_const(\"Cmd\")\nCmd\n";
    assert_eq!(unresolved("stub_dynamic", &[("a_spec.rb", spec)]), ["Cmd"]);
}

#[test]
fn stub_const_on_another_receiver_proves_nothing() {
    let spec = "helper = Object.new\nhelper.stub_const(\"Cmd\", 1) if helper.respond_to?(:stub_const)\nCmd\n";
    assert_eq!(unresolved("stub_receiver", &[("a_spec.rb", spec)]), ["Cmd"]);
}

/// The stub silences a name, it never defines a class: calling anything on
/// it, or on a project class it replaces, reports what it did before.
#[test]
fn a_stubbed_class_stays_unknown() {
    let spec = "stub_const(\"Cmd\", Class.new)\nCmd.anything_at_all\nCmd.new.anything_at_all\n";
    assert_eq!(unresolved("stub_unknown", &[("a_spec.rb", spec)]), [""; 0]);
}

// -- W2: REXML, a gem bundled with Ruby --------------------------------------

#[test]
fn rexml_resolves_by_exact_path_once_required() {
    let src = "require \"rexml/document\"\nREXML::Document.new(\"\")\nREXML::UndefinedNamespaceException\nREXML::Documnt\n";
    assert_eq!(unresolved("rexml", &[("a.rb", src)]), ["REXML::Documnt"]);
}

#[test]
fn rexml_without_its_require_still_warns() {
    assert_eq!(unresolved("rexml_bare", &[("a.rb", "REXML::Document\n")]), ["REXML::Document"]);
}

// -- W3: names an RBI proves without a header --------------------------------

const RUBOCOP_AST: &str = "module RuboCop; end\nclass RuboCop::AST::ProcessedSource; end\nmodule RuboCop::AST::NodePattern::Macros; end\n";
const RUBOCOP: &str = "RuboCop::NodePattern = RuboCop::AST::NodePattern\nRuboCop::ProcessedSource = RuboCop::AST::ProcessedSource\nRuboCop::TargetRuby::DEFAULT_VERSION = T.let(T.unsafe(nil), Float)\nRuboCop::Cop::Force::Variable::TYPES = T.let(T.unsafe(nil), Array)\n";

fn with_rubocop(src: &str) -> [(&'static str, &str); 3] {
    [
        ("sorbet/rbi/gems/rubocop-ast@1.rbi", RUBOCOP_AST),
        ("sorbet/rbi/gems/rubocop@1.rbi", RUBOCOP),
        ("a.rb", src),
    ]
}

#[test]
fn a_qualified_rbi_write_proves_its_own_path() {
    let src = "RuboCop::ProcessedSource\nRuboCop::TargetRuby::DEFAULT_VERSION\nRuboCop::ProcessedSourc\nRuboCop::TargetRuby::DEFAULT\n";
    let left = unresolved("rbi_write", &with_rubocop(src));
    assert_eq!(left, ["RuboCop::ProcessedSourc", "RuboCop::TargetRuby::DEFAULT"]);
}

#[test]
fn a_qualified_rbi_write_proves_the_namespaces_above_it() {
    let src = "RuboCop::Cop::Force::Variable\nRuboCop::Cop::Force\nRuboCop::Cop::Force::Variabl\nRuboCop::Cop::Forc\n";
    let left = unresolved("rbi_owner", &with_rubocop(src));
    assert_eq!(left, ["RuboCop::Cop::Force::Variabl", "RuboCop::Cop::Forc"]);
}

/// The line scan only locates files; the parse decides. A write inside a
/// comment block is not a write, and `RuboCop::Fake` does not prove its
/// prefix-named neighbour `RuboCop::Fak`.
#[test]
fn a_commented_rbi_write_proves_nothing() {
    let rbi = "module RuboCop; end\n=begin\nRuboCop::Fak::V = 1\n=end\nRuboCop::Fake::V = T.let(1, Integer)\n";
    let files = [("sorbet/rbi/gems/x@1.rbi", rbi), ("a.rb", "RuboCop::Fake\nRuboCop::Fak\n")];
    assert_eq!(unresolved("rbi_comment", &files), ["RuboCop::Fak"]);
}

/// An indented write is relative to its body, so it must not prove a
/// top-level `Inner`. It is not read for `Outer::Inner` either: Tapioca
/// writes the full path at column 0.
#[test]
fn an_indented_rbi_write_proves_no_top_level_name() {
    let rbi = "module Outer\n  Inner::Deep::V = T.let(1, Integer)\nend\n";
    let files = [("sorbet/rbi/gems/x@1.rbi", rbi), ("a.rb", "Inner::Deep\nInner\n")];
    assert_eq!(unresolved("rbi_indented", &files), ["Inner::Deep", "Inner"]);
}

#[test]
fn rbi_writes_are_found_through_lexical_nesting() {
    let src = "module RuboCop\n  module Cop\n    class Mine\n      Force::Variable\n      NodePattern::Macros\n      Force::Table\n      NodePattern::Macro\n      ::Force\n    end\n  end\nend\n";
    let left = unresolved("rbi_nesting", &with_rubocop(src));
    assert_eq!(left, ["Force::Table", "NodePattern::Macro", "::Force"]);
}

// -- W4: the project's own `.rbi` files, and unreadable eval bodies ----------

#[test]
fn an_rbi_beside_the_code_proves_its_constants() {
    let files = [
        ("sorbet/rbi/gems/x@1.rbi", "module X; end\n"),
        ("sorbet/config", "--dir=.\n--ignore=/skipped\n"),
        ("startup/bootsnap.rbi", "module Bootsnap\n  def self.setup; end\nend\n"),
        ("extend/env.rbi", "class Sorbet\n  module Private\n    class ENVClass; end\n  end\nend\n"),
        ("skipped/hidden.rbi", "module Hidden; end\n"),
        ("a.rb", "::Bootsnap.setup\nSorbet::Private::ENVClass\nBootsnp\nSorbet::Private::ENVClas\nHidden\n"),
    ];
    assert_eq!(unresolved("own_rbi", &files), ["Bootsnp", "Sorbet::Private::ENVClas", "Hidden"]);
}

/// The wider map must not reach the E0101 softening, which keys on the
/// presence of a class name in the `sorbet/rbi` map.
#[test]
fn an_rbi_beside_the_code_does_not_soften_method_errors() {
    let root = Path::new(env!("CARGO_TARGET_TMPDIR")).join("const_evidence").join("own_rbi_methods");
    let _ = std::fs::remove_dir_all(&root);
    std::fs::create_dir_all(root.join("sorbet/rbi/gems")).unwrap();
    std::fs::write(root.join("sorbet/rbi/gems/x@1.rbi"), "module X; end\nWidget::SIZE = T.let(1, Integer)\n").unwrap();
    std::fs::write(root.join("widget.rbi"), "class Widget\n  def size; end\nend\n").unwrap();
    std::fs::write(root.join("widget.rb"), "class Widget\n  def size = 1\nend\nWidget.new.sizee\n").unwrap();
    let out = Command::new(env!("CARGO_BIN_EXE_ita")).arg("check").arg(&root).output().unwrap();
    let stdout = String::from_utf8_lossy(&out.stdout);
    assert!(stdout.contains("undefined method `sizee`"), "the typo must stay an error:\n{stdout}");
}

#[test]
fn an_unreadable_eval_hides_the_constants_of_its_target_only() {
    let src = "source = File.read(\"cc\")\nmodule Shim; end\nShim.module_eval(source, \"cc\", 1)\nShim::Cmd\nmodule Other; end\nOther::Cmd\nCmd\n";
    assert_eq!(unresolved("eval_target", &[("a.rb", src)]), ["Other::Cmd", "Cmd"]);
}

/// The body can create namespaces too, and code inside the target sees its
/// constants bare. A namespace the project does know decides for itself.
#[test]
fn an_unreadable_eval_reaches_below_and_inside_its_target() {
    let src = "source = File.read(\"cc\")\nmodule Shim\n  module Real; end\n  Bare\n  Made::Inside\n  ::Rooted\nend\nShim.module_eval(source)\nShim::Made::Up\nShim::Real::Typo\n";
    assert_eq!(unresolved("eval_deep", &[("a.rb", src)]), ["::Rooted", "Shim::Real::Typo"]);
}

#[test]
fn a_readable_eval_hides_nothing() {
    let src = "module Shim; end\nShim.module_eval(\"def self.x = 1\")\nShim.module_eval { def y = 1 }\nShim::Cmd\n";
    assert_eq!(unresolved("eval_literal", &[("a.rb", src)]), ["Shim::Cmd"]);
}
