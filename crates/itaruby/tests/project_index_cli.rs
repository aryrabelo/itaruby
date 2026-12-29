//! The path given to `ita` names what is reported; the project around it is
//! what is indexed. Real binary, real files: `app/services/cobranca.rb`
//! misspells a method that `app/models/fatura.rb` defines.
//!
//! A project here is a directory with an empty `.git`: a `Gemfile` would
//! also turn the closed world off. Trees live in the system's temp
//! directory, because cargo's own is ignored by this repository's git.

use std::path::{Path, PathBuf};
use std::process::{Command, Output};

use serde_json::{json, Value};

const FATURA: &str = "class Fatura\n  attr_reader :total\n\n  def initialize(total)\n    @total = total\n  end\n\n  def parcelas(n)\n    Array.new(n, total / n)\n  end\nend\n";
const COBRANCA: &str =
    "class Cobranca\n  def gerar\n    fatura = Fatura.new(10_000)\n    fatura.parcela(3)\n  end\n\n  def certo\n    Fatura.new(1).parcelas(2)\n  end\nend\n";
/// One letter away from `Fatura`: what a lone file used to be offered.
const FUTURA: &str = "class Futura\nend\n";

struct Tree(PathBuf);

impl Tree {
    fn new(name: &str, files: &[(&str, &str)]) -> Self {
        let dir = std::env::temp_dir().join(format!("itaruby-project-{name}-{}", std::process::id()));
        let _ = std::fs::remove_dir_all(&dir);
        std::fs::create_dir_all(&dir).unwrap();
        let tree = Self(std::fs::canonicalize(dir).unwrap());
        for (path, text) in files {
            tree.put(path, text);
        }
        tree
    }

    fn app(name: &str) -> Self {
        let tree = Self::new(name, &[("app/models/fatura.rb", FATURA), ("app/services/cobranca.rb", COBRANCA)]);
        std::fs::create_dir(tree.0.join(".git")).unwrap();
        tree
    }

    fn put(&self, path: &str, text: &str) {
        let path = self.0.join(path);
        std::fs::create_dir_all(path.parent().unwrap()).unwrap();
        std::fs::write(path, text).unwrap();
    }

    fn ita(&self, args: &[&str]) -> Output {
        self.ita_in(".", args)
    }

    fn ita_in(&self, dir: &str, args: &[&str]) -> Output {
        Command::new(env!("CARGO_BIN_EXE_ita")).args(args).current_dir(self.0.join(dir)).output().expect("run `ita`")
    }

    fn path(&self, rel: &str) -> String {
        self.0.join(rel).display().to_string()
    }
}

impl Drop for Tree {
    fn drop(&mut self) {
        let _ = std::fs::remove_dir_all(&self.0);
    }
}

fn stdout(out: &Output) -> String {
    String::from_utf8_lossy(&out.stdout).into_owned()
}

fn stderr(out: &Output) -> String {
    String::from_utf8_lossy(&out.stderr).into_owned()
}

fn json_lines(out: &Output) -> Vec<Value> {
    stdout(out).lines().map(|line| serde_json::from_str(line).expect("JSONL")).collect()
}

#[test]
fn a_lone_file_is_checked_against_its_project() {
    let tree = Tree::app("lone-file");
    let out = tree.ita(&["check", "app/services/cobranca.rb"]);
    let text = stdout(&out);
    assert_eq!(out.status.code(), Some(1), "got:\n{text}{}", stderr(&out));
    assert!(text.starts_with("app/services/cobranca.rb:4:12: error[E0101]: undefined method `parcela` for `Fatura`"), "got:\n{text}");
    assert!(text.contains("did you mean `parcelas`?"), "got:\n{text}");
    assert!(text.contains("defined at app/models/fatura.rb:8"), "relative like the request, got:\n{text}");
    assert_eq!(stderr(&out), "");
}

#[test]
fn only_the_requested_files_are_reported() {
    let tree = Tree::app("only-requested");
    let out = tree.ita(&["check", "app/models"]);
    assert_eq!((out.status.code(), stdout(&out)), (Some(0), String::new()), "{}", stderr(&out));
    let out = tree.ita(&["check", "--format=agent", "app/models"]);
    assert!(stdout(&out).starts_with("_Checked 1 file(s): 0 error(s)"), "got:\n{}", stdout(&out));
    let out = tree.ita(&["check", "--stats", "app/models"]);
    assert!(stdout(&out).contains("coverage: 1 files"), "got:\n{}", stdout(&out));
}

/// A part of the project says what the whole says about that part.
#[test]
fn a_part_says_what_the_whole_says_about_it() {
    let tree = Tree::app("part-of-whole");
    let whole = json_lines(&tree.ita(&["check", "--format=json", &tree.path("")]));
    for part in ["app", "app/services", "app/services/cobranca.rb"] {
        assert_eq!(json_lines(&tree.ita(&["check", "--format=json", &tree.path(part)])), whole, "{part}");
    }
    assert_eq!(whole.len(), 1, "got: {whole:?}");
}

/// The marker is looked for however deep the path is.
#[test]
fn the_root_is_found_from_a_deep_directory() {
    let tree = Tree::app("deep");
    tree.put("app/a/b/c/d/e/deep.rb", COBRANCA);
    let out = tree.ita(&["check", "app/a/b/c/d/e/deep.rb"]);
    assert_eq!(out.status.code(), Some(1), "got:\n{}{}", stdout(&out), stderr(&out));
}

/// A dotfiles repository in the home directory does not own every script.
#[test]
fn a_repository_in_the_home_directory_is_no_project() {
    let tree = Tree::app("home");
    let out = Command::new(env!("CARGO_BIN_EXE_ita"))
        .args(["check", "app/services"])
        .current_dir(&tree.0)
        .env("HOME", &tree.0)
        .output()
        .expect("run `ita`");
    assert!(stderr(&out).contains("no project root"), "got:\n{}", stderr(&out));
}

/// `db/schema.rb` declares; it is not code under review.
#[test]
fn a_schema_is_never_reported_however_it_is_spelled() {
    let tree = Tree::app("schema");
    tree.put("db/schema.rb", "ActiveRecord::Schema[7.1].define(version: 1) do\nend\n");
    for part in ["db", "db/schema.rb", "./db", &tree.path("db")] {
        let text = stdout(&tree.ita(&["check", "--format=agent", part]));
        assert!(text.starts_with("_Checked 0 file(s): 0 error(s)"), "{part}: got:\n{text}");
    }
}

#[test]
fn the_same_file_asked_for_twice_is_reported_once() {
    let tree = Tree::app("twice");
    let out = tree.ita(&["check", "--format=json", ".", "app/services", "app/services/cobranca.rb"]);
    assert_eq!(json_lines(&out).len(), 1, "got:\n{}", stdout(&out));
}

#[test]
fn a_nested_project_is_its_own_root() {
    let tree = Tree::app("nested");
    tree.put("engine/Gemfile", "");
    tree.put("engine/lib/x.rb", "Fatura\n");
    let text = stdout(&tree.ita(&["check", "engine/lib/x.rb"]));
    assert!(text.contains("E0104"), "the outer app is another project, got:\n{text}");
}

/// With no project around it the index is partial: said on stderr, and no
/// constant is offered, because the right one may be in a file not read.
#[test]
fn without_a_project_the_index_is_called_partial() {
    let tree = Tree::new("rootless", &[("a/fatura.rb", FATURA), ("b/cobranca.rb", COBRANCA), ("b/futura.rb", FUTURA)]);
    let out = tree.ita(&["check", "b"]);
    let text = stdout(&out);
    assert!(text.contains("unresolved constant `Fatura`"), "got:\n{text}");
    assert!(!text.contains("did you mean"), "got:\n{text}");
    assert!(stderr(&out).contains("no project root"), "got:\n{}", stderr(&out));

    std::fs::create_dir(tree.0.join("b/.git")).unwrap();
    let out = tree.ita(&["check", "b"]);
    assert!(stdout(&out).contains("did you mean `Futura`?"), "the whole project was read, got:\n{}", stdout(&out));
    assert_eq!(stderr(&out), "");
}

/// A git-ignored tree is no part of the project that ignores it.
#[test]
fn a_git_ignored_path_stands_alone() {
    let tree = Tree::app("git-ignored");
    tree.put(".gitignore", "tmp/\n");
    tree.put("tmp/copy/cobranca.rb", COBRANCA);
    let out = tree.ita(&["check", "tmp/copy"]);
    assert!(stdout(&out).contains("unresolved constant `Fatura`"), "got:\n{}", stdout(&out));
    assert!(stderr(&out).contains("is not part of the project at"), "got:\n{}", stderr(&out));
}

/// `.itaignore` says the same of a tree git does track, and on purpose: its
/// own check warns of nothing.
#[test]
fn an_itaignored_path_stands_alone_and_stays_out_of_the_index() {
    let tree = Tree::app("itaignored");
    tree.put("fixtures/fatura.rb", "class Fatura\n  def parcela(n) = n\nend\n");
    assert_eq!(stdout(&tree.ita(&["check", "app"])), "", "control: the fixture's `parcela` answers the typo");
    tree.put(".itaignore", "fixtures/\n");
    assert!(stdout(&tree.ita(&["check", "app"])).contains("undefined method `parcela`"));
    tree.put("fixtures/uso.rb", "Fatura.new.parcelas\n");
    let out = tree.ita(&["check", "fixtures/uso.rb"]);
    assert!(stdout(&out).contains("unresolved constant `Fatura`"), "read alone, got:\n{}", stdout(&out));
    assert_eq!(stderr(&out), "");

    tree.put(".gitignore", "tmp/\n");
    tree.put("tmp/uso.rb", "Fatura.new.parcelas\n");
    let out = tree.ita(&["check", "tmp/uso.rb"]);
    assert!(stderr(&out).contains("is not part of the project at"), "git's word is not that one, got:\n{}", stderr(&out));
}

/// The file may sit inside the tree it leaves out, and what is asked for by
/// name is read all the same.
#[test]
fn an_itaignore_inside_the_fixtures_does_not_hide_them_from_their_own_check() {
    let tree = Tree::app("itaignore-inside");
    tree.put("fixtures/.itaignore", "*\n");
    tree.put("fixtures/fatura.rb", "class Fatura\n  def parcela(n) = n\nend\nFatura.new.parcelas\n");
    assert!(stdout(&tree.ita(&["check", "app"])).contains("undefined method `parcela`"));
    let out = tree.ita(&["check", "fixtures"]);
    assert!(stdout(&out).contains("undefined method `parcelas`"));
    assert_eq!(stderr(&out), "");
}

/// The owner's word holds where git ignores the tree as well: a copy of the
/// fixtures under `target/` is read alone, and nothing is warned of.
#[test]
fn an_itaignored_copy_under_a_git_ignored_directory_warns_of_nothing() {
    let tree = Tree::app("itaignore-copy");
    tree.put(".gitignore", "target/\n");
    tree.put("target/copy/.itaignore", "*\n");
    tree.put("target/copy/a/uso.rb", "Fatura.new.parcelas\n");
    for path in ["target/copy", "target/copy/a", "target/copy/a/uso.rb"] {
        let out = tree.ita(&["check", path]);
        assert!(stdout(&out).contains("unresolved constant `Fatura`"), "{path}: got:\n{}", stdout(&out));
        assert_eq!(stderr(&out), "", "{path}");
    }
}

/// Its own `.itaignore` still speaks, and so does the `.gitignore` above.
#[test]
fn a_project_inside_an_itaignored_tree_keeps_its_own_itaignore() {
    let tree = Tree::app("itaignore-both");
    tree.put(".gitignore", "tmp/\n");
    tree.put("fixtures/.itaignore", "*\n");
    tree.put("fixtures/loja/Gemfile", "");
    tree.put("fixtures/loja/.itaignore", "exemplos/\n");
    tree.put("fixtures/loja/fatura.rb", FATURA);
    tree.put("fixtures/loja/cobranca.rb", COBRANCA);
    tree.put("fixtures/loja/exemplos/fatura.rb", "class Fatura\n  def parcela(n) = n\nend\n");
    tree.put("fixtures/loja/tmp/fatura.rb", "class Fatura\n  def parcela(n) = n\nend\n");
    for (dir, path) in
        [(".", "fixtures/loja"), (".", "fixtures/loja/cobranca.rb"), ("fixtures/loja", "."), ("fixtures/loja", "./")]
    {
        let out = tree.ita_in(dir, &["check", path]);
        assert!(stdout(&out).contains("undefined method `parcela`"), "{dir} {path}: got:\n{}", stdout(&out));
    }
}

/// A path read without its project does not cost the suggestions of a
/// project that was read whole.
#[test]
fn only_the_partial_path_loses_its_suggestions() {
    let files = [("solto/uso.rb", "Fatura\n"), ("loja/uso.rb", "Fatura\n"), ("loja/futura.rb", FUTURA)];
    let tree = Tree::new("half-partial", &files);
    std::fs::create_dir(tree.0.join("loja/.git")).unwrap();
    for order in [["loja", "solto"], ["solto", "loja"]] {
        let found = json_lines(&tree.ita(&["check", "--format=json", order[0], order[1]]));
        let offered: Vec<_> =
            found.iter().map(|d| (d["path"].as_str().unwrap(), d.get("suggestion").is_some())).collect();
        assert_eq!(offered, [("loja/uso.rb", true), ("solto/uso.rb", false)], "{order:?}");
    }
}

/// A project kept among fixtures is whole when it is the one checked.
#[test]
fn a_project_inside_an_itaignored_tree_is_read() {
    let tree = Tree::app("itaignore-above");
    tree.put("fixtures/.itaignore", "*\n");
    tree.put("fixtures/loja/Gemfile", "");
    tree.put("fixtures/loja/fatura.rb", FATURA);
    tree.put("fixtures/loja/cobranca.rb", COBRANCA);
    for path in ["fixtures/loja", "fixtures/loja/cobranca.rb"] {
        assert!(stdout(&tree.ita(&["check", path])).contains("undefined method `parcela`"), "{path}");
    }
}

/// The project's `--ignore` holds for a part of it, and is said.
#[test]
fn a_part_sorbet_ignores_is_not_checked_and_says_so() {
    let tree = Tree::app("sorbet-ignored");
    tree.put("sorbet/config", "--ignore=/app/services\n");
    let out = tree.ita(&["check", "app/services"]);
    assert_eq!((out.status.code(), stdout(&out)), (Some(0), String::new()));
    assert!(stderr(&out).contains("sorbet/config ignores them"), "got:\n{}", stderr(&out));
}

#[test]
fn json_names_the_suggestion_and_where_it_is_defined() {
    let tree = Tree::app("json");
    let out = tree.ita(&["check", "--format=json", "app"]);
    assert_eq!(
        json_lines(&out),
        [json!({
            "path": "app/services/cobranca.rb", "line": 4, "column": 12,
            "code": "E0101", "severity": "error", "message": "undefined method `parcela` for `Fatura`",
            "suggestion": "parcelas",
            "defined_at": { "path": "app/models/fatura.rb", "line": 8, "column": 7 },
        })]
    );
}

#[test]
fn agent_format_shows_the_error_and_counts_it() {
    let tree = Tree::app("agent");
    let out = tree.ita(&["check", "--format=agent", "app"]);
    assert_eq!(out.status.code(), Some(1));
    assert_eq!(
        stdout(&out),
        "app/services/cobranca.rb:4:12 E0101 undefined method `parcela` for `Fatura`; did you mean `parcelas`?; \
         defined at app/models/fatura.rb:8:7\n\
         _Checked 2 file(s): 1 error(s), 0 warning(s); 0 constraint finding(s)._\n"
    );
}

#[test]
fn definition_and_hover_reach_other_directories() {
    let tree = Tree::app("definition");
    let at = "app/services/cobranca.rb:8:19";
    let fatura = tree.path("app/models/fatura.rb");
    assert_eq!(stdout(&tree.ita(&["definition", at])).trim(), format!("{fatura}:8:7"));
    assert_eq!(stdout(&tree.ita(&["hover", at])).trim(), format!("parcelas — arity 1 — {fatura}:8"));
    // A name nobody defines is still unknown.
    assert_eq!(stdout(&tree.ita(&["definition", "app/services/cobranca.rb:4:12"])).trim(), "unknown");
}

#[test]
fn definition_without_a_project_reads_the_files_beside_it() {
    let tree = Tree::new("definition-rootless", &[("fatura.rb", FATURA), ("cobranca.rb", COBRANCA)]);
    let out = tree.ita(&["definition", "cobranca.rb:8:19"]);
    assert_eq!(stdout(&out).trim(), format!("{}:8:7", tree.path("fatura.rb")));
    assert!(stderr(&out).contains("no project root"), "got:\n{}", stderr(&out));
}

/// From a subdirectory, a file outside it is spelled in full.
#[test]
fn a_definition_outside_the_working_directory_is_absolute() {
    let tree = Tree::app("from-subdir");
    let text = stdout(&tree.ita_in("app/services", &["check", "."]));
    assert!(text.starts_with("./cobranca.rb:4:12: error[E0101]"), "got:\n{text}");
    let fatura = tree.0.join(Path::new("app/models/fatura.rb"));
    assert!(text.contains(&format!("defined at {}:8", fatura.display())), "got:\n{text}");
}
