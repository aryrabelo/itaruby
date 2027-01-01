//! `ita server` follows files that change outside the editor: an agent
//! renames a method on disk, a branch switch adds and removes files, Tapioca
//! writes an RBI. Drives the real server over stdio, as an editor does.
//!
//! `cobranca.rb` stays open and calls `parcela`; whether that is an error
//! depends only on `fatura.rb`, which the editor never opens.

use std::io::{BufRead, BufReader, Write};
use std::path::PathBuf;
use std::process::{Child, ChildStdin, Command, Stdio};
use std::sync::mpsc::{self, Receiver};
use std::time::Duration;

use serde_json::{json, Value};

const LONG: Duration = Duration::from_secs(30);
/// Long enough for a wrong answer to arrive, on a tree of three files.
const QUIET: Duration = Duration::from_millis(700);
const CALLER: &str = "class Cobranca\n  def gerar\n    Fatura.new.parcela\n  end\nend\n";
const WRONG: &str = "class Fatura\n  def parcelas = 1\nend\n";
const RIGHT: &str = "class Fatura\n  def parcela = 1\nend\n";

struct Editor {
    child: Child,
    stdin: ChildStdin,
    messages: Receiver<Value>,
    root: PathBuf,
    /// What the server asked to watch, when the client could register.
    registered: Option<Value>,
}

fn read_message(reader: &mut impl BufRead) -> Option<Value> {
    let mut length = 0;
    loop {
        let mut line = String::new();
        if reader.read_line(&mut line).ok()? == 0 {
            return None;
        }
        match line.trim_end().strip_prefix("Content-Length:") {
            Some(rest) => length = rest.trim().parse().ok()?,
            None if line.trim_end().is_empty() => break,
            None => {}
        }
    }
    let mut body = vec![0; length];
    reader.read_exact(&mut body).ok()?;
    serde_json::from_slice(&body).ok()
}

impl Editor {
    fn open(name: &str, dynamic: bool, files: &[(&str, &str)]) -> Self {
        let root = std::env::temp_dir().join(format!("itaruby-watched-{name}-{}", std::process::id()));
        let _ = std::fs::remove_dir_all(&root);
        std::fs::create_dir_all(&root).unwrap();
        let mut child = Command::new(env!("CARGO_BIN_EXE_ita"))
            .arg("server")
            .stdin(Stdio::piped())
            .stdout(Stdio::piped())
            .spawn()
            .expect("spawn `ita server`");
        let stdin = child.stdin.take().unwrap();
        let mut reader = BufReader::new(child.stdout.take().unwrap());
        let (tx, messages) = mpsc::channel();
        std::thread::spawn(move || {
            while let Some(message) = read_message(&mut reader) {
                if tx.send(message).is_err() {
                    break;
                }
            }
        });
        let mut editor = Self { child, stdin, messages, root, registered: None };
        for (path, text) in files {
            editor.put(path, text);
        }
        let root_uri = format!("file://{}", editor.root.display());
        let capabilities = json!({ "workspace": { "didChangeWatchedFiles": { "dynamicRegistration": dynamic } } });
        editor.send(&json!({ "jsonrpc": "2.0", "id": 1, "method": "initialize",
            "params": { "processId": null, "rootUri": root_uri, "capabilities": capabilities } }));
        editor.wait(|m| m["id"] == 1);
        editor.notify("initialized", &json!({}));
        if dynamic {
            let request = editor.wait(|m| m["method"] == "client/registerCapability");
            editor.send(&json!({ "jsonrpc": "2.0", "id": request["id"], "result": null }));
            editor.registered = Some(request["params"]["registrations"][0].clone());
        }
        editor
    }

    fn send(&mut self, message: &Value) {
        let body = message.to_string();
        write!(self.stdin, "Content-Length: {}\r\n\r\n{body}", body.len()).unwrap();
        self.stdin.flush().unwrap();
    }

    fn notify(&mut self, method: &str, params: &Value) {
        self.send(&json!({ "jsonrpc": "2.0", "method": method, "params": params }));
    }

    fn wait(&self, mut wanted: impl FnMut(&Value) -> bool) -> Value {
        loop {
            let message = self.messages.recv_timeout(LONG).expect("the server answers");
            if wanted(&message) {
                return message;
            }
        }
    }

    fn uri(&self, path: &str) -> String {
        format!("file://{}", self.root.join(path).display())
    }

    fn put(&self, path: &str, text: &str) {
        let path = self.root.join(path);
        std::fs::create_dir_all(path.parent().unwrap()).unwrap();
        std::fs::write(path, text).unwrap();
    }

    fn did_open(&mut self, path: &str, text: &str) {
        let document = json!({ "uri": self.uri(path), "languageId": "ruby", "version": 1, "text": text });
        self.notify("textDocument/didOpen", &json!({ "textDocument": document }));
    }

    /// `kind`: 1 created, 2 changed, 3 deleted.
    fn changed(&mut self, kind: u8, paths: &[&str]) {
        let changes: Vec<Value> = paths.iter().map(|p| json!({ "uri": self.uri(p), "type": kind })).collect();
        self.notify("workspace/didChangeWatchedFiles", &json!({ "changes": changes }));
    }

    /// The codes of the next diagnostics published for `path`.
    fn codes(&self, path: &str) -> Vec<String> {
        codes_of(&self.wait(|m| m["method"] == "textDocument/publishDiagnostics" && m["params"]["uri"] == self.uri(path)))
    }

    /// Everything published for `path` while nothing is expected to change.
    fn codes_meanwhile(&self, path: &str) -> Vec<Vec<String>> {
        let mut seen = Vec::new();
        while let Ok(message) = self.messages.recv_timeout(QUIET) {
            if message["method"] == "textDocument/publishDiagnostics" && message["params"]["uri"] == self.uri(path) {
                seen.push(codes_of(&message));
            }
        }
        seen
    }
}

fn codes_of(message: &Value) -> Vec<String> {
    let diagnostics = message["params"]["diagnostics"].as_array().unwrap();
    diagnostics.iter().map(|d| d["code"].as_str().unwrap().to_string()).collect()
}

impl Drop for Editor {
    fn drop(&mut self) {
        let _ = self.child.kill();
        let _ = self.child.wait();
        let _ = std::fs::remove_dir_all(&self.root);
    }
}

/// `cobranca.rb` open, with the error its unopened neighbour causes.
fn with_error(name: &str) -> Editor {
    let mut editor = Editor::open(name, true, &[("cobranca.rb", CALLER), ("fatura.rb", WRONG)]);
    editor.did_open("cobranca.rb", CALLER);
    assert_eq!(editor.codes("cobranca.rb"), ["E0101"]);
    editor
}

#[test]
fn the_server_asks_to_watch_ruby_rbi_and_the_lock() {
    let editor = Editor::open("register", true, &[]);
    let registration = editor.registered.as_ref().unwrap();
    assert_eq!(registration["method"], "workspace/didChangeWatchedFiles");
    let globs: Vec<&str> = registration["registerOptions"]["watchers"]
        .as_array()
        .unwrap()
        .iter()
        .map(|w| w["globPattern"].as_str().unwrap())
        .collect();
    assert_eq!(globs, ["**/*.rb", "**/*.rbi", "**/Gemfile.lock"]);
}

#[test]
fn a_client_that_cannot_register_is_not_asked() {
    let editor = Editor::open("static", false, &[]);
    while let Ok(message) = editor.messages.recv_timeout(QUIET) {
        assert_ne!(message["method"], "client/registerCapability");
    }
}

#[test]
fn a_change_on_disk_clears_the_error_in_the_open_file_and_brings_it_back() {
    let mut editor = with_error("changed");
    editor.put("fatura.rb", RIGHT);
    editor.changed(2, &["fatura.rb"]);
    assert_eq!(editor.codes("cobranca.rb"), [""; 0]);
    editor.put("fatura.rb", WRONG);
    editor.changed(2, &["fatura.rb"]);
    assert_eq!(editor.codes("cobranca.rb"), ["E0101"]);
}

#[test]
fn a_deleted_file_takes_its_definitions_along_and_a_created_one_adds_them() {
    let mut editor = with_error("deleted");
    std::fs::remove_file(editor.root.join("fatura.rb")).unwrap();
    editor.changed(3, &["fatura.rb"]);
    assert_eq!(editor.codes("cobranca.rb"), ["E0104"], "nobody defines Fatura now");
    editor.put("app/models/fatura.rb", RIGHT);
    editor.changed(1, &["app/models/fatura.rb"]);
    assert_eq!(editor.codes("cobranca.rb"), [""; 0]);
}

/// A new file the project's own walk skips stays out of the index.
#[test]
fn a_new_git_ignored_file_is_not_indexed() {
    let mut editor = with_error("git-ignored");
    std::fs::create_dir(editor.root.join(".git")).unwrap();
    editor.put(".gitignore", "tmp/\n");
    editor.put("tmp/fatura.rb", RIGHT);
    editor.changed(1, &["tmp/fatura.rb"]);
    assert_eq!(editor.codes_meanwhile("cobranca.rb"), Vec::<Vec<String>>::new());
}

/// What the editor holds counts more than the disk, until it is closed.
#[test]
fn an_open_file_wins_over_the_disk_until_it_is_closed() {
    let mut editor = with_error("open-wins");
    editor.did_open("fatura.rb", WRONG);
    assert_eq!(editor.codes("cobranca.rb"), ["E0101"]);
    editor.put("fatura.rb", RIGHT);
    editor.changed(2, &["fatura.rb"]);
    assert!(editor.codes_meanwhile("cobranca.rb").iter().all(|codes| codes == &["E0101"]));
    // Silence above proves nothing by itself: ask for a fresh answer.
    let uri = editor.uri("cobranca.rb");
    let same = json!({ "textDocument": { "uri": uri, "version": 2 }, "contentChanges": [{ "text": CALLER }] });
    editor.notify("textDocument/didChange", &same);
    assert_eq!(editor.codes("cobranca.rb"), ["E0101"], "the open text still counts");

    let uri = editor.uri("fatura.rb");
    editor.notify("textDocument/didClose", &json!({ "textDocument": { "uri": uri } }));
    assert_eq!(editor.codes("cobranca.rb"), [""; 0], "closed: the disk counts again");
}

/// The lock names a gem, so a project class of that name may have methods
/// the project does not write.
#[test]
fn a_new_gemfile_lock_is_read() {
    let mut editor = with_error("lock");
    editor.put("Gemfile.lock", "GEM\n  remote: https://rubygems.org/\n  specs:\n    fatura (1.0)\n");
    editor.changed(1, &["Gemfile.lock"]);
    assert_eq!(editor.codes("cobranca.rb"), [""; 0]);
}

/// `db/schema.rb` declares tables and is never checked. One written in the
/// editor is checked until it is saved; its errors go away then.
#[test]
fn an_open_schema_that_reaches_the_disk_loses_its_errors() {
    let mut editor = Editor::open("schema", true, &[("uso.rb", "1\n")]);
    editor.did_open("db/schema.rb", "Nada\n");
    assert_eq!(editor.codes("db/schema.rb"), ["E0104"]);
    editor.put("db/schema.rb", "Nada\n");
    editor.changed(1, &["db/schema.rb"]);
    assert_eq!(editor.codes("db/schema.rb"), [""; 0]);
}

/// The reload arrives while the worker is still on a long file: what it
/// answers about the old workspace must not come after the new one's word.
#[test]
fn a_reload_stops_the_answer_about_the_old_workspace() {
    let mut editor = Editor::open("stale", true, &[("uso.rb", "1\n")]);
    editor.did_open("uso.rb", "1\n");
    assert_eq!(editor.codes("uso.rb"), [""; 0], "the workspace is loaded: no schema yet");
    let long = "Nada\n".repeat(20_000);
    editor.put("db/schema.rb", "Nada\n");
    editor.did_open("db/schema.rb", &long);
    editor.changed(1, &["db/schema.rb"]);
    // One worker answers in order, so nothing older follows this one.
    editor.did_open("fim.rb", "1\n");
    let (schema, last) = (editor.uri("db/schema.rb"), editor.uri("fim.rb"));
    let mut errors = None;
    editor.wait(|m| {
        if m["params"]["uri"] == schema {
            errors = Some(codes_of(m).len());
        }
        m["params"]["uri"] == last
    });
    assert_eq!(errors, Some(0), "the last word on the schema is that it has no errors");
}

/// An RBI feeds the whole project, so it is read again from nothing.
/// Unsaved text survives that.
#[test]
fn a_new_rbi_is_read_and_unsaved_text_survives() {
    let mut editor = Editor::open("rbi", true, &[("uso.rb", "1\n")]);
    editor.did_open("uso.rb", "TocaDaGem::Coisa\nTocaDaGem::Outra\n");
    assert_eq!(editor.codes("uso.rb"), ["E0104", "E0104"]);
    editor.put("sorbet/rbi/gems/toca.rbi", "# typed: true\n\nclass TocaDaGem::Coisa\nend\n");
    editor.changed(1, &["sorbet/rbi/gems/toca.rbi"]);
    assert_eq!(editor.codes("uso.rb"), ["E0104"], "the RBI has Coisa; Outra is only in the unsaved text");
    let uri = editor.uri("uso.rb");
    let change = json!({ "textDocument": { "uri": uri, "version": 2 }, "contentChanges": [{ "text": "TocaDaGem::Coisa\n" }] });
    editor.notify("textDocument/didChange", &change);
    assert_eq!(editor.codes("uso.rb"), [""; 0], "the server still follows the editor");
}

/// A file `sorbet/config` ignores stays suppression-only when it changes.
#[test]
fn an_ignored_file_that_appears_only_silences() {
    let files = [("cobranca.rb", CALLER), ("sorbet/config", "--ignore=/fixtures\n")];
    let mut editor = Editor::open("ignored", true, &files);
    editor.did_open("cobranca.rb", CALLER);
    assert_eq!(editor.codes("cobranca.rb"), ["E0104"]);
    editor.put("fixtures/fatura.rb", WRONG);
    editor.changed(1, &["fixtures/fatura.rb"]);
    assert_eq!(editor.codes("cobranca.rb"), [""; 0], "the constant exists, and the stub accuses nothing");
}
