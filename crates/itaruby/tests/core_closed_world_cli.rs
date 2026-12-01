//! End-to-end CLI tests for the closed-world conclusive core lookup (bead
//! ita-2ve): real binary, real discovery. The library tests
//! (`itaruby_semantic/tests/core_conclusive.rs`) wire `ClosedWorld`
//! explicitly because gem discovery lives in the BINARY
//! (`main.rs::gems_detected`) — only these tests prove the full contract:
//! typo fires in a project with no gems upward, goes silent the moment a
//! Gemfile/Gemfile.lock/*.gemspec sits anywhere upward of the checked
//! root, and the checked-in `with_gemfile/` fixture behaves per-root.
//!
//! Scratch trees go under cargo's own `CARGO_TARGET_TMPDIR` —
//! machine-local, wiped with `cargo clean`, never `/tmp` or `$HOME`.

use std::path::{Path, PathBuf};
use std::process::{Command, Output};

fn run_check(arg: &Path) -> Output {
    Command::new(env!("CARGO_BIN_EXE_ita"))
        .arg("check")
        .arg(arg)
        .output()
        .expect("run `ita check`")
}

fn stdout(out: &Output) -> String {
    String::from_utf8_lossy(&out.stdout).into_owned()
}

fn tmpdir(name: &str) -> PathBuf {
    let dir = Path::new(env!("CARGO_TARGET_TMPDIR")).join(name);
    let _ = std::fs::remove_dir_all(&dir);
    std::fs::create_dir_all(&dir).unwrap();
    dir
}

fn write(dir: &Path, name: &str, text: &str) {
    std::fs::write(dir.join(name), text).unwrap();
}

/// The p5 probe from the A/B artifact (verbatim body), planted in a
/// gemless tempdir: the narrowing typo fires E0101 naming String.
#[test]
fn p5_narrowing_probe_fires_without_gemfile() {
    let dir = tmpdir("core-closed-p5");
    write(
        &dir,
        "p5_narrowing_bug.rb",
        "# typed: true\nclass Appender\n  def append(x)\n    if x.is_a?(String)\n      x.pushh(1)\n    end\n    x\n  end\nend\n\nAppender.new.append(\"a\")\n",
    );
    let out = run_check(&dir);
    let text = stdout(&out);
    assert!(
        text.contains("E0101") && text.contains("pushh") && text.contains("String"),
        "p5 must fire E0101 for pushh on String, got: {text}"
    );
    assert_eq!(out.status.code(), Some(1), "planted error must exit 1");
    let _ = std::fs::remove_dir_all(&dir);
}

/// The p3 probe (verbatim body): the ivar typo fires E0101 naming String.
#[test]
fn p3_ivar_probe_fires_without_gemfile() {
    let dir = tmpdir("core-closed-p3");
    write(
        &dir,
        "p3_ivar_type.rb",
        "# typed: true\nclass Label\n  def initialize\n    @name = \"hello\"\n  end\n\n  def describe\n    @name\n  end\n\n  def mutate\n    @name.push(1)\n  end\nend\n\nlabel = Label.new\nlabel.describe\n",
    );
    let out = run_check(&dir);
    let text = stdout(&out);
    assert!(
        text.contains("E0101") && text.contains("push") && text.contains("String"),
        "p3 must fire E0101 for push on String, got: {text}"
    );
    let _ = std::fs::remove_dir_all(&dir);
}

/// Same probes, one Gemfile beside them: silence. A gem can monkeypatch
/// core in ways no static inventory sees, so the conclusive path is off.
#[test]
fn same_probes_go_silent_with_gemfile() {
    let dir = tmpdir("core-closed-gemfile");
    write(
        &dir,
        "p5_narrowing_bug.rb",
        "# typed: true\nclass Appender\n  def append(x)\n    if x.is_a?(String)\n      x.pushh(1)\n    end\n    x\n  end\nend\n\nAppender.new.append(\"a\")\n",
    );
    write(
        &dir,
        "p3_ivar_type.rb",
        "# typed: true\nclass Label\n  def initialize\n    @name = \"hello\"\n  end\n\n  def describe\n    @name\n  end\n\n  def mutate\n    @name.push(1)\n  end\nend\n\nlabel = Label.new\nlabel.describe\n",
    );
    write(&dir, "Gemfile", "source \"https://rubygems.org\"\n");
    let out = run_check(&dir);
    let text = stdout(&out);
    assert!(
        !text.contains("E0101"),
        "Gemfile upward of the root must disable the conclusive path, got: {text}"
    );
    assert_eq!(out.status.code(), Some(0), "no errors expected, got: {text}");
    let _ = std::fs::remove_dir_all(&dir);
}

/// A `Gemfile.lock` alone is enough to open the world; a `*.gemspec` is
/// too — one probe each.
#[test]
fn gemfile_lock_and_gemspec_also_open_the_world() {
    for (name, gem_file, content) in [
        ("lock", "Gemfile.lock", "GEM\n  remote: https://rubygems.org/\n"),
        ("gemspec", "itaruby_probe.gemspec", "Gem::Specification.new do |s|\nend\n"),
    ] {
        let dir = tmpdir(&format!("core-closed-{name}"));
        write(
            &dir,
            "p5_narrowing_bug.rb",
            "# typed: true\nclass Appender\n  def append(x)\n    if x.is_a?(String)\n      x.pushh(1)\n    end\n    x\n  end\nend\n\nAppender.new.append(\"a\")\n",
        );
        write(&dir, gem_file, content);
        let out = run_check(&dir);
        let text = stdout(&out);
        assert!(
            !text.contains("E0101"),
            "{gem_file} upward of the root must disable the conclusive path, got: {text}"
        );
        let _ = std::fs::remove_dir_all(&dir);
    }
}

/// The checked-in `with_gemfile/` fixture: silent when checked as its own
/// root (Gemfile discovered upward), silent from the parent root too
/// (issue #6 FP-A: the nested Gemfile scopes the files below it), and the
/// nested Gemfile does NOT open the world for the sibling fixtures. Both
/// directions asserted in one run over the fixture dir and one over the
/// parent `core_conclusive/` dir.
#[test]
fn with_gemfile_fixture_is_per_root() {
    let fixture = Path::new(env!("CARGO_MANIFEST_DIR")).join("../../testdata/core_conclusive");

    // Checked as its own root: Gemfile sits right there -> silence.
    let out = run_check(&fixture.join("with_gemfile"));
    let text = stdout(&out);
    assert!(
        !text.contains("E0101"),
        "with_gemfile checked as its own root must be silent, got: {text}"
    );

    // One level up (no gems upward of core_conclusive/): the gated typo
    // fires like any other, the real-method and reopened fixtures stay
    // silent, and no E0101 leaks out of files that must be quiet.
    let out = run_check(&fixture);
    let text = stdout(&out);
    assert!(
        text.contains("narrowing_core_typo.rb") && text.contains("E0101") && text.contains("pushh"),
        "typo fixtures must fire under core_conclusive/, got: {text}"
    );
    assert!(
        text.contains("ivar_core_typo.rb") && text.contains("push"),
        "ivar typo must fire too, got: {text}"
    );
    for quiet in ["core_real_method_silent.rb", "reopened_core_silent.rb", "with_gemfile/"] {
        assert!(
            !text.contains(quiet),
            "{quiet} must stay silent in the merged run, got: {text}"
        );
    }
}

/// Issue #6, FP-A (spree: ~834 errors): a monorepo checked from a root
/// with no Gemfile of its own, the app in `core/` beside `core/Gemfile`.
/// Discovery walks upward only, so the root read as gemless and every
/// `ActiveSupport` core extension under `core/` became an E0101. MRI with
/// activesupport 7.1.3 runs this body clean (`1 day`, `"a b"`, `true`).
/// Control in the same run: a typo in a file at the root, outside the
/// nested gem project, still fires — the scope is per file, not per run.
#[test]
fn nested_gem_project_scopes_its_files_out_of_the_closed_world() {
    let dir = tmpdir("core-closed-monorepo");
    let core = dir.join("core");
    std::fs::create_dir_all(core.join("app/models")).unwrap();
    write(&core, "Gemfile", "source \"https://rubygems.org\"\ngem \"activesupport\"\n");
    write(
        &core.join("app/models"),
        "order.rb",
        "class Order\n  def due\n    1.day\n  end\n\n  def label\n    \"  a   b \".squish\n  end\n\n  def given\n    \"x\".present?\n  end\nend\n",
    );
    write(
        &dir,
        "p5_narrowing_bug.rb",
        "# typed: true\nclass Appender\n  def append(x)\n    if x.is_a?(String)\n      x.pushh(1)\n    end\n    x\n  end\nend\n\nAppender.new.append(\"a\")\n",
    );
    let out = run_check(&dir);
    let text = stdout(&out);
    assert!(
        !text.contains("order.rb"),
        "a file below a nested Gemfile must not be checked as gemless, got: {text}"
    );
    assert!(
        text.contains("p5_narrowing_bug.rb") && text.contains("E0101") && text.contains("pushh"),
        "a root file outside the nested gem project must still fire E0101, got: {text}"
    );
    assert_eq!(out.status.code(), Some(1), "the conclusive E0101 must fail the run, got: {text}");
    let _ = std::fs::remove_dir_all(&dir);
}

/// Review of #21: the walker skips symlinks, but an explicit argument can
/// name one. `ita check root root/core/app/models/order.rb`, the link
/// resolving outside the nested gem project: a resolved-path-only scan
/// never sees `core/Gemfile` and the closed world accused its `1.day`.
/// Same run, same control as above: the root's own typo still fires.
#[test]
fn symlinked_file_below_a_nested_gem_project_stays_scoped() {
    let dir = tmpdir("core-closed-monorepo-symlink");
    let root = dir.join("root");
    let elsewhere = dir.join("elsewhere");
    std::fs::create_dir_all(root.join("core/app/models")).unwrap();
    std::fs::create_dir_all(&elsewhere).unwrap();
    write(&root.join("core"), "Gemfile", "source \"https://rubygems.org\"\ngem \"activesupport\"\n");
    write(&elsewhere, "order.rb", "class Order\n  def due\n    1.day\n  end\nend\n");
    std::os::unix::fs::symlink(elsewhere.join("order.rb"), root.join("core/app/models/order.rb")).unwrap();
    write(
        &root,
        "p5_narrowing_bug.rb",
        "# typed: true\nclass Appender\n  def append(x)\n    if x.is_a?(String)\n      x.pushh(1)\n    end\n    x\n  end\nend\n\nAppender.new.append(\"a\")\n",
    );
    let link = root.join("core/app/models/order.rb");
    let out = Command::new(env!("CARGO_BIN_EXE_ita")).arg("check").arg(&root).arg(&link).output().unwrap();
    let text = stdout(&out);
    assert!(!text.contains("order.rb"), "a symlinked file below a nested Gemfile must stay scoped, got: {text}");
    assert!(
        text.contains("p5_narrowing_bug.rb") && text.contains("E0101") && text.contains("pushh"),
        "the root's own typo must still fire E0101, got: {text}"
    );
    let _ = std::fs::remove_dir_all(&dir);
}

/// Review of #21: a directory that can be traversed but not listed hides
/// whether a `*.gemspec` sits in it. Reading that as "no gems" accused the
/// `1.day` below it; an unreadable listing is a marker (fail closed).
#[test]
fn unlistable_directory_counts_as_a_gem_marker() {
    use std::os::unix::fs::PermissionsExt;
    let dir = tmpdir("core-closed-unlistable");
    let core = dir.join("core");
    std::fs::create_dir_all(core.join("app")).unwrap();
    write(&core, "core.gemspec", "Gem::Specification.new\n");
    write(&core.join("app"), "order.rb", "class Order\n  def due\n    1.day\n  end\nend\n");
    std::fs::set_permissions(&core, std::fs::Permissions::from_mode(0o311)).unwrap();
    let ran = std::fs::read_dir(&core).is_err().then(|| run_check(&core.join("app/order.rb")));
    // Restore before asserting, so a failure never leaves an unremovable
    // tree behind for the next run.
    std::fs::set_permissions(&core, std::fs::Permissions::from_mode(0o755)).unwrap();
    let _ = std::fs::remove_dir_all(&dir);
    let Some(out) = ran else {
        eprintln!("skipped: this process still lists a 0o311 directory, so the fixture cannot exist here");
        return;
    };
    let text = stdout(&out);
    assert!(!text.contains("E0101"), "a file below an unlistable directory must stay silent, got: {text}");
}
