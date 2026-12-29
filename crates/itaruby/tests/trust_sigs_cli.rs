//! `ita check --trust-sigs`: off unless it is written on the command line.

use std::path::Path;
use std::process::Command;

#[test]
fn only_the_written_flag_trusts_sigs() {
    let dir = Path::new(env!("CARGO_TARGET_TMPDIR")).join("trust_sigs_cli");
    let _ = std::fs::remove_dir_all(&dir);
    std::fs::create_dir_all(dir.join("sorbet")).unwrap();
    std::fs::write(dir.join("sorbet/config"), "--dir\n.\n").unwrap();
    std::fs::write(dir.join("Gemfile.lock"), "GEM\n  specs:\n    sorbet-runtime-stub (0.2.0)\n").unwrap();
    std::fs::write(
        dir.join("a.rb"),
        "class A\n  extend T::Sig\n  sig { params(n: Integer).void }\n  def self.go(n) = nil\nend\nA.go(\"x\")\n",
    )
    .unwrap();
    let run = |flag: Option<&str>| {
        let out = Command::new(env!("CARGO_BIN_EXE_ita")).arg("check").args(flag).arg(&dir).output().unwrap();
        (out.status.code(), String::from_utf8_lossy(&out.stdout).into_owned())
    };
    let (code, off) = run(None);
    assert_eq!((code, off.contains("E0103")), (Some(0), false), "{off}");
    let (code, on) = run(Some("--trust-sigs"));
    assert_eq!(code, Some(1), "{on}");
    assert!(on.contains("argument `n` of `go` expects Integer, got String (declared type;"), "{on}");
}
