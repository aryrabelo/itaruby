use std::collections::HashSet;
use std::fmt::Write as _;
use std::path::{Path, PathBuf};
use std::process::ExitCode;
use std::sync::atomic::{AtomicUsize, Ordering};

use itaruby_semantic::open_world;
use itaruby_semantic::{
    call_stats, check_file, check_file_dark, constraint_report, definition_at, file_defs, find_upward_dir,
    hover_at, wire_declaration_sources, CallStats, ConstraintCall, ConstraintOutcome,
    ConstraintProof, DarkSingleton, DarkVerdict, Db, Diagnostic, DiscoveredSources, LineIndex,
    IgnoredFiles, ProjectFiles, Severity, SourceFile,
};

mod project;
use project::Project;

// bead ita-ufi hotspot 1: the platform allocator (Apple's `libsystem_malloc`)
// was ~24%+ of sampled CPU on the reference corpora — this binary allocates
// heavily (one `String` per checked file, plus the index/checker's own
// working sets) and mimalloc's thread-local free lists beat the general-
// purpose system allocator on that pattern. Scoped to the `ita` BINARY only
// (this crate's `Cargo.toml`, not `itaruby_semantic`/`itaruby_syntax`): a
// `#[global_allocator]` is process-wide, so it can only ever be set once,
// and setting it in a library would force every consumer of that library
// (e.g. `itaruby_server`'s LSP process) into the same choice without a say.
#[global_allocator]
static GLOBAL: mimalloc::MiMalloc = mimalloc::MiMalloc;

fn main() -> ExitCode {
    let args: Vec<String> = std::env::args().skip(1).collect();
    match args.split_first() {
        Some((cmd, _)) if cmd == "server" => run_server(),
        Some((cmd, rest)) if cmd == "check" && !rest.is_empty() => run_check(rest),
        Some((cmd, rest)) if cmd == "definition" && rest.len() == 1 => run_definition(&rest[0]),
        Some((cmd, rest)) if cmd == "hover" && rest.len() == 1 => run_hover(&rest[0]),
        _ => {
            eprintln!("usage: ita server");
            eprintln!("       ita check [--verbose] [--stats] [--format=agent|json] [--trust-sigs] <path>...");
            eprintln!("       ita definition <path>:<line>:<col>");
            eprintln!("       ita hover <path>:<line>:<col>");
            eprintln!("  --verbose  phase logs (rbi scan/load) go to stderr; without it,");
            eprintln!("             stderr and stdout carry diagnostics only — no phase noise");
            eprintln!("  --stats    call-site coverage census: how much is actually checked");
            eprintln!("  --trust-sigs    check every Sorbet sig as written, even where");
            eprintln!("                  sorbet-runtime is not proven to enforce it");
            eprintln!("  --format=agent  one line per diagnostic, with the suggested name and");
            eprintln!("                  where it is defined, then one markdown block per E0107");
            eprintln!("                  contradiction and declaration candidate, for an AI agent");
            eprintln!("  --format=json   print one JSON object per diagnostic (JSONL) instead");
            eprintln!("                  of the human-readable excerpt report");
            ExitCode::from(2)
        }
    }
}

fn run_server() -> ExitCode {
    match itaruby_server::run_server() {
        Ok(()) => ExitCode::from(0),
        Err(err) => {
            eprintln!("itaruby server: {err:?}");
            ExitCode::from(1)
        }
    }
}

/// `<path>:<line>:<col>`, 1-based, matching `ita check`'s own diagnostic
/// output. Tolerant of `:` inside `path`: only the last two colon-separated
/// segments are required to be numeric, so `C:\foo.rb:3:1` or a path that
/// legitimately contains a colon still parses.
fn parse_location_arg(arg: &str) -> Option<(&str, u32, u32)> {
    let (rest, col_str) = arg.rsplit_once(':')?;
    let col: u32 = col_str.parse().ok()?;
    let (path, line_str) = rest.rsplit_once(':')?;
    let line: u32 = line_str.parse().ok()?;
    if path.is_empty() || line == 0 || col == 0 {
        return None;
    }
    Some((path, line, col))
}

/// The place `ita definition`/`ita hover` was asked about, in an index of
/// the whole project: the definition is usually in another directory.
/// With no project around it, the file's own directory is the scope.
fn load_location(cmd: &str, arg: &str) -> Result<(Db, SourceFile, usize), String> {
    let (path, line, col) = parse_location_arg(arg)
        .ok_or_else(|| format!("invalid location `{arg}`, expected <path>:<line>:<col> (1-based)"))?;
    let path = std::fs::canonicalize(path).map_err(|err| format!("cannot read {path}: {err}"))?;
    let mut project = Project::load(std::slice::from_ref(&path));
    if project.files.iter().any(|file| file.partial) {
        project = Project::load(&[path.parent().unwrap_or(&path).to_path_buf()]);
    }
    for note in &project.notes {
        eprintln!("itaruby {cmd}: {note}");
    }

    let db = Db::new();
    let text = std::fs::read_to_string(&path).map_err(|err| format!("cannot read {}: {err}", path.display()))?;
    let offset = LineIndex::new(&text).offset(&text, line - 1, col - 1);
    let target = SourceFile::new(&db, path.clone(), text);
    let others: Vec<PathBuf> = project.files.into_iter().map(|file| file.path).collect();
    let mut sources = Vec::with_capacity(others.len() + 1);
    for (other, read) in others.iter().zip(read_files(&others)) {
        if *other == path {
            sources.push(target);
        } else if let Ok(text) = read {
            sources.push(SourceFile::new(&db, other.clone(), text));
        }
    }
    if !sources.contains(&target) {
        sources.push(target);
    }
    ProjectFiles::new(&db, sources);
    Ok((db, target, offset))
}

fn run_definition(arg: &str) -> ExitCode {
    let (db, target, offset) = match load_location("definition", arg) {
        Ok(found) => found,
        Err(err) => {
            eprintln!("itaruby definition: {err}");
            return ExitCode::from(2);
        }
    };
    match definition_at(&db, target, offset) {
        Some(site) => {
            let site_text = site.file.text(&db);
            let (l, c) = LineIndex::new(site_text).line_col(site_text, site.start);
            println!("{}:{}:{}", site.file.path(&db).display(), l + 1, c + 1);
        }
        None => println!("unknown"),
    }
    ExitCode::from(0)
}

/// `ita hover <path>:<line>:<col>` — the cheap, scriptable twin of the
/// LSP hover (w4): same `hover_at` query, same honesty contract (no info
/// prints `unknown`, never a guess).
fn run_hover(arg: &str) -> ExitCode {
    let (db, target, offset) = match load_location("hover", arg) {
        Ok(found) => found,
        Err(err) => {
            eprintln!("itaruby hover: {err}");
            return ExitCode::from(2);
        }
    };
    match hover_at(&db, target, offset) {
        Some(info) => {
            if let Some(ty) = info.ty {
                println!("{ty}");
            }
            if let Some(m) = info.method {
                let site_text = m.site.file.text(&db);
                let (l, _) = LineIndex::new(site_text).line_col(site_text, m.site.start);
                println!(
                    "{} — arity {} — {}:{}",
                    m.name,
                    m.arity,
                    m.site.file.path(&db).display(),
                    l + 1
                );
            }
        }
        None => println!("unknown"),
    }
    ExitCode::from(0)
}

/// bead ita-2ve + w12 closure + W11: closed-world core checking. A root
/// is safe when gems cannot monkeypatch core classes invisibly: either no
/// `Gemfile`/`Gemfile.lock`/`*.gemspec` sits anywhere upward of it
/// (ita-2ve), or its Bundler project's evidence is complete
/// (`tapioca_evidence`). Every checked root must be safe; one unsafe root
/// keeps the whole run open (silence). When some root was proven by
/// evidence, `TapiocaEvidence` is wired too and the conclusive lookup
/// applies the open-world rules (`check.rs`, condition (e)). Wired only
/// when clean, and only here: `ita server`/LSP never wire it, so they keep
/// v0's exact behavior (see `ClosedWorld`).
fn wire_closed_world(db: &Db, paths: &[PathBuf], loaded: &[PathBuf]) {
    let resolved = map_ordered(loaded, || (), |(), p| std::fs::canonicalize(p).ok());
    let gem_scoped = gem_scoped_files(paths, loaded, &resolved);
    let loaded: std::collections::HashSet<PathBuf> =
        loaded.iter().cloned().chain(resolved.into_iter().flatten()).collect();
    let mut projects: Vec<(PathBuf, open_world::LockEvidence)> = Vec::new();
    for root in paths {
        if !gems_detected(root) {
            continue;
        }
        match tapioca_evidence(root, &loaded) {
            Ok(found) => {
                if !projects.iter().any(|(dir, _)| *dir == found.0) {
                    projects.push(found);
                }
            }
            Err(reason) => {
                // `--verbose` names the first gap that keeps the world
                // open, so a silent Bundler project can be diagnosed.
                if std::env::args().any(|a| a == "--verbose" || a == "-v") {
                    eprintln!("itaruby check: open world: {reason}");
                }
                return;
            }
        }
    }
    // One RBI tree is wired per run (`wire_declaration_sources`), so two
    // Bundler projects in one run cannot both be read: stay open.
    if projects.len() > 1 {
        return;
    }
    itaruby_semantic::ClosedWorld::new(db, true);
    if !gem_scoped.is_empty() {
        itaruby_semantic::GemScopedFiles::new(db, gem_scoped);
    }
    if let Some((_, evidence)) = projects.pop() {
        if std::env::args().any(|a| a == "--verbose" || a == "-v") {
            let mut open: Vec<&String> = evidence.harvest.open.iter().collect();
            open.sort();
            eprintln!(
                "itaruby check: open world: evidence complete; chain namespaces left open: {open:?}; type-test hazard: {}",
                evidence.harvest.type_test
            );
        }
        itaruby_semantic::TapiocaEvidence::new(db, evidence.curated_names, evidence.harvest);
    }
}

/// W11: is `root`'s Bundler project fully accounted for? Returns the
/// project directory and the chain names its audited gems add, or the
/// first gap. Every one of these must hold:
/// - a `Gemfile.lock` upward, and every gem it installs covered
///   (`open_world::lock_evidence`: a Tapioca RBI for the locked version,
///   a source-audited Tapioca-ignored gem, or a `PATH` gem inside the
///   project);
/// - the `sorbet/rbi` tree this run wires is that project's own;
/// - no Ruby file under the project that this run does not load can
///   touch the core chain (`open_world::unloaded_core_hazard`: a
///   `sorbet/config --ignore`d path, a directory outside the checked
///   roots, vendored code, a gitignored file).
fn tapioca_evidence(
    root: &Path,
    loaded: &std::collections::HashSet<PathBuf>,
) -> Result<(PathBuf, open_world::LockEvidence), String> {
    let lock = find_upward_file(root, "Gemfile.lock").ok_or("no Gemfile.lock")?;
    let project = lock.parent().ok_or("lock has no directory")?.to_path_buf();
    let rbi_dir = project.join("sorbet/rbi");
    if let Some(wired) = find_upward_dir(root, "sorbet/rbi") {
        if std::fs::canonicalize(&wired).ok() != std::fs::canonicalize(&rbi_dir).ok() {
            return Err("the wired sorbet/rbi belongs to another project".into());
        }
    }
    let text = std::fs::read_to_string(&lock).map_err(|e| e.to_string())?;
    let gems_dir = rbi_dir.join("gems");
    let versions = open_world::rbi_gem_versions(&gems_dir);
    let roots = gem_roots(&project);
    let env = open_world::GemEnv {
        rbi_versions: &versions,
        rbi_gems_dir: &gems_dir,
        gem_roots: &roots,
    };
    let mut evidence = open_world::lock_evidence(&text, &project, &env)?;
    let unloaded = open_world::harvest_unloaded(&project, loaded)
        .map_err(|path| format!("{} is not loaded and cannot be read", path.display()))?;
    evidence.harvest.merge(unloaded);
    Ok((project, evidence))
}

/// Every directory installed gems live in, for `open_world::GemEnv`:
/// `GEM_HOME`/`GEM_PATH`, the project's Bundler path, and the per-user
/// and per-Ruby default locations (mise, rbenv, asdf, Homebrew, system).
/// Order does not matter: a gem directory is named by its exact version.
fn gem_roots(project: &Path) -> Vec<PathBuf> {
    let mut patterns: Vec<String> = Vec::new();
    for var in ["GEM_HOME", "GEM_PATH"] {
        if let Ok(v) = std::env::var(var) {
            patterns.extend(v.split(':').filter(|p| !p.is_empty()).map(|p| format!("{p}/gems")));
        }
    }
    let p = project.display();
    patterns.push(format!("{p}/vendor/bundle/ruby/*/gems"));
    if let Some(home) = std::env::var_os("HOME") {
        let h = Path::new(&home).display().to_string();
        for pat in [
            "/.gem/ruby/*/gems",
            "/.local/share/gem/ruby/*/gems",
            "/.local/share/mise/installs/ruby/*/lib/ruby/gems/*/gems",
            "/.rbenv/versions/*/lib/ruby/gems/*/gems",
            "/.asdf/installs/ruby/*/lib/ruby/gems/*/gems",
        ] {
            patterns.push(format!("{h}{pat}"));
        }
    }
    patterns.push("/opt/homebrew/lib/ruby/gems/*/gems".into());
    patterns.push("/usr/local/lib/ruby/gems/*/gems".into());
    patterns.push("/Library/Ruby/Gems/*/gems".into());
    patterns.iter().flat_map(|pat| expand_stars(pat)).filter(|d| d.is_dir()).collect()
}

/// `a/*/b` -> every existing `a/<x>/b`: a `*` segment matches any one
/// directory entry, every other segment is literal.
fn expand_stars(pattern: &str) -> Vec<PathBuf> {
    let mut found = vec![PathBuf::from("/")];
    for seg in pattern.split('/').filter(|s| !s.is_empty()) {
        found = if seg == "*" {
            found
                .iter()
                .filter_map(|d| std::fs::read_dir(d).ok())
                .flat_map(|e| e.flatten().map(|e| e.path()))
                .collect()
        } else {
            found.into_iter().map(|d| d.join(seg)).filter(|p| p.exists()).collect()
        };
    }
    found
}

/// Hand-parsed `ita check` flags (no clap, same as the rest of the CLI).
/// `None` means an unknown `--format=` value: the caller prints usage and
/// exits 2.
struct CheckFlags {
    verbose: bool,
    stats: bool,
    format_agent: bool,
    format_json: bool,
    /// Dark singleton census output path (`--dark-singletons=<file>`): a
    /// measurement run that changes no diagnostic, only writes the JSONL.
    dark: Option<String>,
    /// `--trust-sigs`: off unless written on this command line.
    trust_sigs: bool,
}

fn parse_check_flags(args: &[String]) -> Option<CheckFlags> {
    let mut format_agent = false;
    let mut format_json = false;
    let mut dark: Option<String> = None;
    for a in args {
        match a.strip_prefix("--format=") {
            Some("agent") => format_agent = true,
            Some("json") => format_json = true,
            Some(_) => return None,
            None => {}
        }
        if let Some(v) = a.strip_prefix("--dark-singletons=") {
            dark = Some(v.to_string());
        }
    }
    Some(CheckFlags {
        verbose: args.iter().any(|a| a == "--verbose" || a == "-v"),
        stats: args.iter().any(|a| a == "--stats"),
        format_agent,
        format_json,
        dark,
        trust_sigs: args.iter().any(|a| a == "--trust-sigs"),
    })
}

/// What one file, and then the whole run, amounts to.
#[derive(Default)]
struct Counts {
    errors: usize,
    warnings: usize,
    /// `--format=agent` markdown blocks.
    blocks: usize,
}

/// The run's closing lines, each opt-in: the `--format=agent` summary
/// (under it silence is ambiguous to an unattended agent — "checked and
/// clean" and "silently skipped" look identical; the error count is what
/// the exit code says), the `--verbose` rbi note, and the `--stats` census.
fn print_check_footer(flags: &CheckFlags, db: &Db, checked: &[SourceFile], counts: &Counts) {
    if flags.format_agent {
        println!(
            "_Checked {} file(s): {} error(s), {} warning(s); {} constraint finding(s)._",
            checked.len(),
            counts.errors,
            counts.warnings,
            counts.blocks
        );
    }

    if flags.verbose {
        eprintln!(
            "itaruby check: rbi phase 2: parsed {} .rbi files (lazy)",
            itaruby_semantic::rbi_files_parsed_count()
        );
    }
    if flags.stats {
        print_stats(db, checked);
    }
}

/// bead ita-76m.2: a root that does not exist is a usage error, not a
/// clean run. The file walk reads directories, so a missing path
/// yields zero files, zero diagnostics and exit 0 — byte-identical to
/// "your code is fine". In CI (a typo'd path, the wrong
/// working-directory, a shallow checkout) that green means nothing was
/// checked at all. An existing directory holding no `.rb` stays silent
/// and exit 0 on purpose: checking a subtree that has no Ruby yet is
/// legitimate, and the silence-when-empty contract is load-bearing.
///
/// `try_exists`, never `exists()`: the latter collapses "definitely not
/// there" and "could not find out" into the same `false`. A root whose
/// parent directory denies traversal, or a mount that is gone, is not a
/// typo — telling the operator "path not found" would send them looking
/// for the wrong bug. Both still fail: both mean this run would check
/// nothing; only the message differs, and the message is the whole value.
fn verify_roots(paths: &[PathBuf]) -> Result<(), String> {
    for p in paths {
        match p.try_exists() {
            Ok(true) => {}
            Ok(false) => return Err(format!("itaruby: path not found: {}", p.display())),
            Err(e) => return Err(format!("itaruby: cannot read path: {}: {e}", p.display())),
        }
    }
    Ok(())
}

/// Serialize the census and report `(sites, closed_notfound)` for the
/// operator-facing summary line.
fn write_dark_census(
    path: &str,
    dark_out: &[serde_json::Value],
) -> std::io::Result<(usize, usize)> {
    let mut text = String::new();
    let mut closed = 0usize;
    for v in dark_out {
        if v["verdict"] == "closed_notfound" {
            closed += 1;
        }
        text.push_str(&v.to_string());
        text.push('\n');
    }
    std::fs::write(path, text)?;
    Ok((dark_out.len(), closed))
}

fn run_check(args: &[String]) -> ExitCode {
    let usage =
        "usage: ita check [--verbose] [--stats] [--format=agent|json] [--trust-sigs] [--dark-singletons=<file>] <path>...";
    let Some(flags) = parse_check_flags(args) else {
        eprintln!("{usage}");
        return ExitCode::from(2);
    };
    let paths: Vec<PathBuf> = args
        .iter()
        .filter(|a| !a.starts_with('-'))
        .map(PathBuf::from)
        .collect();
    if paths.is_empty() {
        eprintln!("{usage}");
        return ExitCode::from(2);
    }
    if let Err(msg) = verify_roots(&paths) {
        eprintln!("{msg}");
        return ExitCode::from(2);
    }

    let Loaded { db, sources, mut to_check, discovered, partial } = build_project(&paths);
    if flags.trust_sigs {
        itaruby_semantic::TrustSigs::new(&db, true);
    }
    announce_discovered_sources(&discovered);

    // bead ita-uo4: the walk reads directories, so diagnostics came out in
    // whatever order the filesystem handed back — noise in a diff, unstable
    // across machines. Sorting happens HERE, on what is printed only:
    // `sources`/`ProjectFiles` order feeds index construction, so leaving
    // that vector untouched keeps this a rendering fix with no semantic
    // reach.
    to_check.sort_by(|a, b| a.path(&db).cmp(b.path(&db)));

    let render = Render {
        agent: flags.format_agent,
        json: flags.format_json,
        dark: flags.dark.is_some(),
        partial: &partial,
    };
    // The index needs every file's definitions and one worker builds it
    // while the others wait, so they are read here, on all of them.
    let mut indexed = sources.clone();
    indexed.extend(IgnoredFiles::try_get(&db).into_iter().flat_map(|ignored| ignored.files(&db)));
    map_ordered(&indexed, || db.clone(), |db, file| {
        file_defs(db, *file);
    });
    // bead ita-6dh: compute every file's diagnostics on a worker-thread
    // pool (salsa's `db.clone()`-per-thread idiom — every clone shares
    // the same underlying storage, see salsa's own `tests/parallel/*`),
    // buffer each file's rendered text instead of printing it inline,
    // then print the buffers back in `to_check`'s already-sorted order
    // (ita-uo4) on this thread only. Parallelizes the COMPUTATION;
    // the PRINTED byte stream is exactly what a sequential loop
    // produces, which worker took which file is invisible to it.
    let outputs = map_ordered(&to_check, || db.clone(), |db, file| check_and_print(db, *file, &render));
    let mut counts = Counts::default();
    let mut blocks = String::new();
    let mut dark_out: Vec<serde_json::Value> = Vec::new();
    for report in outputs {
        counts.errors += report.counts.errors;
        counts.warnings += report.counts.warnings;
        counts.blocks += report.counts.blocks;
        print!("{}", report.lines);
        blocks.push_str(&report.blocks);
        dark_out.extend(report.dark);
    }
    print!("{blocks}");
    if let Some(dark_path) = &flags.dark {
        match write_dark_census(dark_path, &dark_out) {
            Ok((total, closed)) => eprintln!(
                "itaruby: dark singleton census: {total} site(s) bucketed, {closed} closed-notfound -> {dark_path}"
            ),
            Err(e) => {
                eprintln!("itaruby: cannot write dark-singletons file: {dark_path}: {e}");
                return ExitCode::from(2);
            }
        }
    }
    print_check_footer(&flags, &db, &to_check, &counts);

    if counts.errors > 0 {
        ExitCode::from(1)
    } else {
        ExitCode::from(0)
    }
}

/// `work` over every item on `check_worker_count` threads, answers in
/// `items`' order. Each worker takes the next item nobody took, so one
/// slow file holds up one worker and not a fixed slice of the project
/// behind it. `state` makes what a worker owns (its database handle).
fn map_ordered<I: Sync, S: Send, T: Send>(
    items: &[I],
    state: impl Fn() -> S,
    work: impl Fn(&S, &I) -> T + Sync,
) -> Vec<T> {
    let next = AtomicUsize::new(0);
    let mut done: Vec<(usize, T)> = std::thread::scope(|scope| {
        let workers: Vec<_> = (0..check_worker_count(items.len()))
            .map(|_| {
                let mine = state();
                let (next, work) = (&next, &work);
                scope.spawn(move || {
                    let mut answers = Vec::new();
                    loop {
                        let at = next.fetch_add(1, Ordering::Relaxed);
                        let Some(item) = items.get(at) else {
                            return answers;
                        };
                        answers.push((at, work(&mine, item)));
                    }
                })
            })
            .collect();
        workers
            .into_iter()
            .flat_map(|w| w.join().expect("check worker panicked"))
            .collect()
    });
    done.sort_unstable_by_key(|(at, _)| *at);
    done.into_iter().map(|(_, answer)| answer).collect()
}

fn read_files(paths: &[PathBuf]) -> Vec<std::io::Result<String>> {
    map_ordered(paths, || (), |(), path| std::fs::read_to_string(path))
}

/// Worker count for `run_check`'s parallel per-file diagnostic
/// computation (bead ita-6dh): the machine's core count by default,
/// capped at one worker per file — spawning more threads than there is
/// work just yields empty chunks. `ITARUBY_JOBS` overrides it: NOT a
/// documented `ita check` flag (`parse_check_flags`'s usage string is
/// untouched) — a debug/test knob so the byte-identical-output proof
/// (`tests/multithread_determinism.rs`) can force `1` and diff it
/// against a forced-parallel run from the very same binary.
fn check_worker_count(file_count: usize) -> usize {
    let n = std::env::var("ITARUBY_JOBS")
        .ok()
        .and_then(|v| v.parse::<usize>().ok())
        .filter(|&n| n > 0)
        .unwrap_or_else(|| std::thread::available_parallelism().map_or(1, std::num::NonZero::get));
    n.min(file_count.max(1))
}

/// One line per discovered declaration source (bead ita-2a9), mirroring
/// `itaruby_server::main_loop::send_discovery_log`'s wording verbatim so
/// `ita check` and `ita server` describe the same discovery the same way
/// in their respective logs. Printed to stderr, unconditionally — no flag
/// gates it, matching `send_discovery_log`'s own default-on behavior —
/// and stdout (both `--format=json` and `--format=agent`'s byte-frozen
/// contracts) is never touched. Unlike the LSP side, which always emits an
/// explicit "no declaration sources found" line to the editor's output
/// panel, total silence here is deliberate: a stray schema/rbi is the
/// exception, and a bare "found nothing" line on every ordinary run would
/// be pure noise on stderr.
fn announce_discovered_sources(discovered: &DiscoveredSources) {
    if let Some(schema) = &discovered.schema_rb {
        eprintln!("itaruby: discovered {} (schema.rb)", schema.display());
    }
    if let Some(sql) = &discovered.structure_sql {
        eprintln!("itaruby: discovered {} (structure.sql)", sql.display());
    }
    if let Some(rbi) = &discovered.rbi_dir {
        eprintln!("itaruby: discovered {} (sorbet/rbi)", rbi.display());
    }
}

/// What `ita check` works on.
struct Loaded {
    db: Db,
    /// Every indexed file.
    sources: Vec<SourceFile>,
    /// The requested ones, `db/schema.rb` left out: it declares.
    to_check: Vec<SourceFile>,
    discovered: DiscoveredSources,
    /// `IndexedFile::partial`.
    partial: HashSet<PathBuf>,
}

/// Load the project around the given paths into a fresh salsa db
/// (`Project`), run the shared declaration-source discovery (bead ita-16g —
/// db/schema.rb > db/structure.sql, sorbet/rbi), read everything into
/// `ProjectFiles`, then wire `ClosedWorld` (CLI-only, per its contract).
fn build_project(paths: &[PathBuf]) -> Loaded {
    let project = Project::load(paths);
    for note in &project.notes {
        eprintln!("itaruby check: {note}");
    }

    let mut db = Db::new();
    let discovered = wire_declaration_sources(&mut db, &project.roots);
    let mut rb_files: Vec<PathBuf> = project.files.iter().map(|file| file.path.clone()).collect();
    let mut declarations: HashSet<PathBuf> = HashSet::new();
    for schema in &discovered.declarations_only {
        if let Some(path) = project.spelled(schema) {
            declarations.insert(path.to_path_buf());
        } else if declarations.insert(schema.clone()) {
            rb_files.push(schema.clone());
        }
    }

    let mut sources = Vec::with_capacity(rb_files.len());
    let mut to_check = Vec::new();
    for (at, (path, read)) in rb_files.iter().zip(read_files(&rb_files)).enumerate() {
        let text = match read {
            Ok(text) => text,
            Err(err) => {
                eprintln!("itaruby check: cannot read {}: {err}", path.display());
                continue;
            }
        };
        let file = SourceFile::new(&db, path.clone(), text);
        sources.push(file);
        if project.files.get(at).is_some_and(|f| f.reported) && !declarations.contains(path) {
            to_check.push(file);
        }
    }
    ProjectFiles::new(&db, sources.clone());
    // H4: `--ignore`d files are read, never checked — suppression-only
    // evidence (see `IgnoredFiles`). Absent when nothing matched, so a
    // project without `sorbet/config` takes the exact old code path.
    let checked: HashSet<&PathBuf> = rb_files.iter().collect();
    let mut ignored_files = project.ignored;
    ignored_files.retain(|p| !checked.contains(p));
    let ignored: Vec<SourceFile> = ignored_files
        .iter()
        .zip(read_files(&ignored_files))
        .filter_map(|(p, read)| read.ok().map(|t| SourceFile::new(&db, p.clone(), t)))
        .collect();
    if !ignored.is_empty() {
        IgnoredFiles::new(&db, ignored);
    }

    // `loaded` is what this run READ: a path whose `read_to_string` failed
    // above is not loaded, so `harvest_unloaded` must try it and fail
    // closed rather than skip it as already seen.
    let loaded: Vec<PathBuf> = sources.iter().map(|file| file.path(&db).clone()).collect();
    wire_closed_world(&db, &project.roots, &loaded);

    let partial = project.files.into_iter().filter(|file| file.partial).map(|file| file.path).collect();
    Loaded { db, sources, to_check, discovered, partial }
}

/// One owned diagnostics vec whichever mode the run uses: the tracked
/// `check_file` (LSP/CLI diagnostic path) or the dark census entrypoint.
/// `check_file` is salsa tracked with `returns(ref)` — cloned to one owned
/// vec so both branches have one type.
fn fetch_diagnostics(db: &Db, file: SourceFile, dark: bool) -> (Vec<Diagnostic>, Vec<DarkSingleton>) {
    if dark {
        check_file_dark(db, file)
    } else {
        (check_file(db, file).clone(), Vec::new())
    }
}

/// The census's rendering: one JSON object per bucketed site. The census also
/// renders spans the diagnostic path never has to — some call-name spans land
/// mid-character (found on discourse: a call whose name span ends inside a
/// multi-byte char, where `LineIndex::line_col` panics). Keep the site, flag
/// the position: dropping it would hide both the residue and the span bug.
fn render_dark_records(
    db: &Db,
    file: SourceFile,
    index: &LineIndex,
    text: &str,
    dark_recs: &[DarkSingleton],
) -> Vec<serde_json::Value> {
    let mut dark_lines = Vec::with_capacity(dark_recs.len());
    for rec in dark_recs {
        let (line, column, on_boundary) = if text.is_char_boundary(rec.start) {
            let (l, c) = index.line_col(text, rec.start);
            (l + 1, c + 1, true)
        } else {
            (0, 0, false)
        };
        let (verdict, reason) = match &rec.verdict {
            DarkVerdict::ClosedNotFound => ("closed_notfound", None),
            DarkVerdict::Open(r) => ("open", Some(r.as_str())),
            DarkVerdict::KnownTail => ("known_tail", None),
        };
        let mut obj = serde_json::json!({
            "file": file.path(db).display().to_string(),
            "line": line,
            "column": column,
            "on_char_boundary": on_boundary,
            "byte": rec.start,
            "receiver": rec.receiver,
            "method": rec.method,
            "verdict": verdict,
        });
        if let Some(r) = reason {
            obj["reason"] = serde_json::Value::String(r.to_string());
        }
        dark_lines.push(obj);
    }
    dark_lines
}

/// How a run renders its diagnostics. `--format=` carries one value, so
/// `agent` and `json` exclude each other.
struct Render<'a> {
    agent: bool,
    json: bool,
    dark: bool,
    /// Files whose index may lack the constant a name really means, so the
    /// closest one it does have is no suggestion: `Fatura`, correct and
    /// defined in `app/models`, was answered with "did you mean `Future`?".
    partial: &'a HashSet<PathBuf>,
}

/// One checked file, rendered.
#[derive(Default)]
struct FileReport {
    counts: Counts,
    /// The diagnostics, one line (or excerpt) each.
    lines: String,
    /// `--format=agent` markdown, printed after every file's lines.
    blocks: String,
    /// `--dark-singletons` records (see `render_dark_records`).
    dark: Vec<serde_json::Value>,
}

/// Check one file and render its diagnostics. Errors and warnings are
/// counted the same whatever the format: the exit code must never depend on
/// which channel is rendered.
///
/// `--format=agent`: one line per diagnostic, then one self-contained block
/// per E0107 contradiction (`diag.constraint`) and one per `Inferred`/
/// `UnionCandidate` outcome from `constraint_report`'s re-walk (only this
/// format pays for it). Which outcomes exist and what their candidates are
/// is entirely `itaruby_semantic`'s decision.
///
/// `--format=json`: one `print_json_diagnostic` line per diagnostic, in the
/// order of the normal channel, no excerpt, no footer.
fn check_and_print(db: &Db, file: SourceFile, render: &Render) -> FileReport {
    let text = file.text(db);
    let index = LineIndex::new(text);
    let mut report = FileReport::default();
    let (mut diags, dark_recs) = fetch_diagnostics(db, file, render.dark);
    report.dark = render_dark_records(db, file, &index, text, &dark_recs);
    let out = &mut report.lines;
    if render.partial.contains(file.path(db)) {
        diags.iter_mut().filter(|d| d.code == "E0104").for_each(|d| d.suggestion = None);
    }
    for diag in &diags {
        let level = match diag.severity {
            Severity::Error => {
                report.counts.errors += 1;
                "error"
            }
            Severity::Warning => {
                report.counts.warnings += 1;
                "warning"
            }
        };
        if render.agent {
            print_agent_line(db, file, &index, text, diag, out);
            if let Some(proof) = diag.constraint.as_ref() {
                render_contradiction_block(db, file, &index, text, proof, &mut report.blocks);
                report.counts.blocks += 1;
            }
            continue;
        }
        if render.json {
            print_json_diagnostic(db, file, &index, text, diag, level, out);
            continue;
        }
        let (line, col) = index.line_col(text, diag.start);
        writeln!(
            out,
            "{}:{}:{}: {level}[{}]: {}",
            file.path(db).display(),
            line + 1,
            col + 1,
            diag.code,
            diag.message,
        )
        .expect("write to String never fails");
        render_excerpt(db, &index, text, diag, out);
    }
    if render.agent {
        for outcome in constraint_report(db, file) {
            if render_outcome_block(db, file, &index, text, outcome, &mut report.blocks) {
                report.counts.blocks += 1;
            }
        }
    }
    report
}

/// Where the suggested name is defined: path, 1-based line and column.
fn suggestion_site<'db>(db: &'db Db, diag: &Diagnostic) -> Option<(std::path::Display<'db>, u32, u32)> {
    let (file, start) = diag.suggestion.as_ref()?.def?;
    let text = file.text(db);
    let (line, col) = LineIndex::new(text).line_col(text, start);
    Some((file.path(db).display(), line + 1, col + 1))
}

/// `--format=agent`'s line: `path:line:col CODE message; did you mean
/// `name`?; defined at path:line:col`, each part only when it is known.
fn print_agent_line(db: &Db, file: SourceFile, index: &LineIndex, text: &str, diag: &Diagnostic, out: &mut String) {
    let (line, col) = index.line_col(text, diag.start);
    write!(out, "{}:{}:{} {} {}", file.path(db).display(), line + 1, col + 1, diag.code, diag.message)
        .expect("write to String never fails");
    if let Some(s) = &diag.suggestion {
        write!(out, "; did you mean `{}`?", s.name).expect("write to String never fails");
    }
    if let Some((path, line, col)) = suggestion_site(db, diag) {
        write!(out, "; defined at {path}:{line}:{col}").expect("write to String never fails");
    }
    out.push('\n');
}

/// Contract 2's JSONL line for one diagnostic: `{path, line, column, code,
/// severity, message}`, 1-based like the normal channel, no excerpt. Two
/// more fields only when the checker knows them: `suggestion`, the closest
/// name that exists, and `defined_at` (`{path, line, column}`), where that
/// name is defined. `serde_json::json!` handles path/message escaping for
/// free.
fn print_json_diagnostic(
    db: &Db,
    file: SourceFile,
    index: &LineIndex,
    text: &str,
    diag: &Diagnostic,
    level: &str,
    out: &mut String,
) {
    let (line, col) = index.line_col(text, diag.start);
    let mut obj = serde_json::json!({
        "path": file.path(db).display().to_string(),
        "line": line + 1,
        "column": col + 1,
        "code": diag.code,
        "severity": level,
        "message": diag.message,
    });
    if let Some(s) = &diag.suggestion {
        obj["suggestion"] = s.name.as_str().into();
    }
    if let Some((path, line, col)) = suggestion_site(db, diag) {
        obj["defined_at"] = serde_json::json!({ "path": path.to_string(), "line": line, "column": col });
    }
    writeln!(out, "{obj}").expect("write to String never fails");
}

/// `<path>:<line>:<col>` for one constraint call site, same 1-based
/// `LineIndex` convention `check_and_print`'s normal path uses — the two
/// channels always agree on where a call lives.
fn call_site(
    db: &Db,
    file: SourceFile,
    index: &LineIndex,
    text: &str,
    call: &ConstraintCall,
) -> String {
    let (line, col) = index.line_col(text, call.start);
    format!("{}:{}:{}", file.path(db).display(), line + 1, col + 1)
}

/// One `## constraint contradiction` block per E0107: the proof (every
/// call and its candidates), then 2+ ways to resolve it — fix each
/// conflicting call, or pin the receiver's type with an inline RBS `#:`
/// declaration. Self-contained: an agent acting on this block alone needs
/// nothing else from the report.
fn render_contradiction_block(
    db: &Db,
    file: SourceFile,
    index: &LineIndex,
    text: &str,
    proof: &ConstraintProof,
    out: &mut String,
) {
    writeln!(out, "## constraint contradiction: `{}`", proof.receiver)
        .expect("write to String never fails");
    writeln!(out).expect("write to String never fails");
    writeln!(out, "**Proved**").expect("write to String never fails");
    writeln!(out).expect("write to String never fails");
    for call in &proof.calls {
        writeln!(
            out,
            "- `{}` at {} — candidates: {}",
            call.method,
            call_site(db, file, index, text, call),
            call.candidates.join(", "),
        )
        .expect("write to String never fails");
    }
    writeln!(
        out,
        "- Whichever type `{}` really is, at least one of these calls raises \
    NoMethodError at runtime.",
        proof.receiver,
    )
    .expect("write to String never fails");
    writeln!(
        out,
        "- (Candidates were enumerated from the project's closed-ancestry classes plus \
    Ruby's generated core-class inventory; `open`-ancestry classes — dynamic, reopened, or \
    method_missing — are excluded, so every list above is auditable against those two sources.)"
    )
    .expect("write to String never fails");
    writeln!(out).expect("write to String never fails");
    writeln!(out, "**Resolution**").expect("write to String never fails");
    writeln!(out).expect("write to String never fails");
    for (i, call) in proof.calls.iter().enumerate() {
        writeln!(
            out,
            "{}. Fix `{}` at {} — its candidates ({}) don't overlap with the other call(s).",
            i + 1,
            call.method,
            call_site(db, file, index, text, call),
            call.candidates.join(", "),
        )
        .expect("write to String never fails");
    }
    let example = proof.calls[0]
        .candidates
        .first()
        .map_or("Type", String::as_str);
    writeln!(
        out,
        "{}. Or pin `{}`'s type with an inline RBS declaration — `#: ({example}) -> untyped` \
    on the enclosing `def` line if `{}` is a parameter — picking whichever candidate above is \
    actually correct.",
        proof.calls.len() + 1,
        proof.receiver,
        proof.receiver,
    )
    .expect("write to String never fails");
    writeln!(out).expect("write to String never fails");
}

/// Dispatches an `Inferred`/`UnionCandidate` outcome to
/// `render_declaration_block`; `Contradiction` is skipped here because
/// it's already rendered from `diag.constraint` in the E0107 diagnostic
/// pass — `constraint_report` and the check walk agree on the same proof,
/// so it would otherwise print twice.
fn render_outcome_block(
    db: &Db,
    file: SourceFile,
    index: &LineIndex,
    text: &str,
    outcome: ConstraintOutcome,
    out: &mut String,
) -> bool {
    match outcome {
        ConstraintOutcome::Contradiction(_) => return false,
        ConstraintOutcome::Inferred {
            receiver,
            ty,
            calls,
        } => {
            render_declaration_block(
                &RenderCtx {
                    db,
                    file,
                    index,
                    text,
                },
                &receiver,
                &ty,
                &calls,
                None,
                out,
            );
        }
        ConstraintOutcome::UnionCandidate {
            receiver,
            candidates,
            calls,
        } => {
            let sig_ty = candidates.join(" | ");
            render_declaration_block(
                &RenderCtx {
                    db,
                    file,
                    index,
                    text,
                },
                &receiver,
                &sig_ty,
                &calls,
                Some(candidates.len()),
                out,
            );
        }
    }
    true
}

/// Bundled purely to stay under clippy's argument-count ceiling on
/// `render_declaration_block` — same fields, same borrows as before, no
/// behavior change.
struct RenderCtx<'a> {
    db: &'a Db,
    file: SourceFile,
    index: &'a LineIndex,
    text: &'a str,
}

/// One `## declaration candidate` block: every call that narrowed the
/// receiver plus a ready `#:` line naming `sig_ty`. `ambiguous_of` is
/// `Some(candidate count)` for a `UnionCandidate` outcome (2..=4 types all
/// satisfy every call — genuinely ambiguous, not wrong) and `None` for an
/// `Inferred` outcome (exactly one type does).
fn render_declaration_block(
    ctx: &RenderCtx,
    receiver: &str,
    sig_ty: &str,
    calls: &[ConstraintCall],
    ambiguous_of: Option<usize>,
    out: &mut String,
) {
    writeln!(out, "## declaration candidate: `{receiver}` -> {sig_ty}")
        .expect("write to String never fails");
    writeln!(out).expect("write to String never fails");
    writeln!(out, "**Observed**").expect("write to String never fails");
    writeln!(out).expect("write to String never fails");
    for call in calls {
        writeln!(
            out,
            "- `{}` at {} — candidates: {}",
            call.method,
            call_site(ctx.db, ctx.file, ctx.index, ctx.text, call),
            call.candidates.join(", "),
        )
        .expect("write to String never fails");
    }
    if let Some(n) = ambiguous_of {
        writeln!(
            out,
            "- (Ambiguous: {n} closed candidates satisfy every call above — any of them could \
        be `{receiver}`'s real type.)"
        )
        .expect("write to String never fails");
    }
    writeln!(out).expect("write to String never fails");
    writeln!(out, "**Resolution**").expect("write to String never fails");
    writeln!(out).expect("write to String never fails");
    writeln!(
        out,
        "1. Add an inline RBS declaration for `{receiver}` — `#: ({sig_ty}) -> untyped` on the \
    enclosing `def` line if `{receiver}` is a parameter — replacing `untyped` with the real return \
    type."
    )
    .expect("write to String never fails");
    writeln!(out).expect("write to String never fails");
}

/// Coverage census (`ita check --stats`): per call site, whether the
/// checker actually concluded anything. `inconclusive` + `unknown
/// receiver` is the honest answer to "how much are we NOT checking" —
/// every one of those is invariant #1 buying silence.
///
/// The `receiver unknown` bucket is broken down further by ORIGIN of the
/// `Ty::Unknown` receiver (bead ita-au5) — that breakdown is the gate that
/// decides which inference lever gets built next: heavy `unk_param` /
/// `unk_block_param` argues for call-site parameter inference, heavy
/// `unk_core_ret` argues for filling in official RBS core return types.
/// Each sub-bucket line reads as a share of the whole census (`pct`, same
/// as every other line here), not just a share of `receiver unknown`, so
/// the sub-buckets are directly comparable to `resolved`/`core`/etc.
///
/// The `project ret` sub-bucket is broken down further by CAUSE (bead
/// ita-mv5) — this closes the `[INFERENCE]` the previous bead left open:
/// how much of `project ret` traces back to an untyped parameter, i.e. how
/// much call-site parameter inference (bead ita-djm) would actually
/// unlock. Percentages here are relative to `unk_project_ret`, not to the
/// whole census — the question is "what share of project ret", not "what
/// share of everything".
///
/// The `ancestry open` bucket is broken down by BLOCKER (bead ita-anc): this
/// answers the counterfactual that decides the ancestry work — how much of
/// `ancestry open` is closable project-side versus blocked by an external
/// gem ancestor we would need real RBI knowledge for.
/// `100.0 * part / whole`, shared by every percentage `print_stats` prints.
/// `whole == 0` reads as `0.0` rather than `NaN` — an all-zero census has no
/// fractions to report, and every caller already gates the interesting
/// sub-tables (`project ret by cause`, `ancestry open by blocker`) on their
/// denominator being positive, so this guard is a formality for the
/// top-level census only.
#[expect(
    clippy::cast_precision_loss,
    reason = "part/whole are call-site counts from one checked corpus, orders of magnitude below f64's 2^53 mantissa ceiling — precision loss here is unreachable in practice"
)]
fn pct(part: u64, whole: u64) -> f64 {
    if whole == 0 {
        0.0
    } else {
        part as f64 * 100.0 / whole as f64
    }
}

fn print_stats(db: &Db, checked: &[SourceFile]) {
    let mut total = CallStats::default();
    let mut files = 0u64;
    for file in checked {
        files += 1;
        total.add(&call_stats(db, *file));
    }
    let n = total.total();
    println!("\ncoverage: {files} files, {n} call sites");
    println!("  checked:");
    println!(
        "    project method   {:>8}  {:5.1}%",
        total.resolved,
        pct(total.resolved, n)
    );
    println!(
        "    core method      {:>8}  {:5.1}%",
        total.core,
        pct(total.core, n)
    );
    println!(
        "    rbi method       {:>8}  {:5.1}%",
        total.rbi_method,
        pct(total.rbi_method, n)
    );
    println!(
        "    dsl method       {:>8}  {:5.1}%",
        total.dsl_method,
        pct(total.dsl_method, n)
    );
    println!(
        "    ar api method    {:>8}  {:5.1}%",
        total.ar_api_method,
        pct(total.ar_api_method, n)
    );
    println!(
        "    diagnosed        {:>8}  {:5.1}%",
        total.diagnosed,
        pct(total.diagnosed, n)
    );
    println!("  NOT checked:");
    println!(
        "    ancestry open    {:>8}  {:5.1}%  (receiver class known, ancestry open/incomplete)",
        total.inconclusive,
        pct(total.inconclusive, n)
    );
    println!(
        "    receiver unknown {:>8}  {:5.1}%  (no type for the receiver at all)",
        total.unknown_receiver,
        pct(total.unknown_receiver, n)
    );
    println!(
        "      method param   {:>8}  {:5.1}%  (unrefined parameter)",
        total.unk_param,
        pct(total.unk_param, n)
    );
    println!(
        "      block param    {:>8}  {:5.1}%  (block/yield parameter)",
        total.unk_block_param,
        pct(total.unk_block_param, n)
    );
    println!(
        "      core ret       {:>8}  {:5.1}%  (chain died in a core method with no modeled return)",
        total.unk_core_ret,
        pct(total.unk_core_ret, n)
    );
    println!(
        "      project ret    {:>8}  {:5.1}%  (chain died in a project method with no inferable return)",
        total.unk_project_ret,
        pct(total.unk_project_ret, n)
    );
    println!(
        "      dead chain     {:>8}  {:5.1}%  (receiver already unknown one call earlier)",
        total.unk_chain,
        pct(total.unk_chain, n)
    );
    println!(
        "      ivar           {:>8}  {:5.1}%  (ivar collapsed to Unknown)",
        total.unk_ivar,
        pct(total.unk_ivar, n)
    );
    println!(
        "      constant       {:>8}  {:5.1}%  (unresolved constant)",
        total.unk_const,
        pct(total.unk_const, n)
    );
    println!(
        "      other          {:>8}  {:5.1}%",
        total.unk_other,
        pct(total.unk_other, n)
    );
    if total.unk_project_ret > 0 {
        println!("    project ret by cause:");
        println!(
            "        param            {:>8}  {:5.1}%  (callee's return dies on an untyped parameter)",
            total.ret_param,
            pct(total.ret_param, total.unk_project_ret)
        );
        println!(
            "        ivar             {:>8}  {:5.1}%",
            total.ret_ivar,
            pct(total.ret_ivar, total.unk_project_ret)
        );
        println!(
            "        constant         {:>8}  {:5.1}%",
            total.ret_const,
            pct(total.ret_const, total.unk_project_ret)
        );
        println!(
            "        explicit return  {:>8}  {:5.1}%",
            total.ret_explicit,
            pct(total.ret_explicit, total.unk_project_ret)
        );
        println!(
            "        other            {:>8}  {:5.1}%",
            total.ret_other,
            pct(total.ret_other, total.unk_project_ret)
        );
        println!(
            "        callee unresolved{:>8}  {:5.1}%",
            total.ret_unresolved,
            pct(total.ret_unresolved, total.unk_project_ret)
        );
    }
    if total.inconclusive > 0 {
        println!("    ancestry open by blocker:");
        println!(
            "        unresolved name   {:>8}  {:5.1}%  (ancestor name we cannot resolve at all)",
            total.anc_unresolved,
            pct(total.anc_unresolved, total.inconclusive)
        );
        println!(
            "        declared open     {:>8}  {:5.1}%  (gems.rbi entry declared but carrying no methods)",
            total.anc_declared,
            pct(total.anc_declared, total.inconclusive)
        );
        if total.not_ar_api > 0 {
            println!(
                "          of which ActiveRecord::Base, unreachable {:>8}  {:5.1}%  (declared open, blocked by ActiveRecord::Base, callee matches neither AR API set — generated attribute/association or client method; real API calls already escalated to `ar api method` above)",
                total.not_ar_api,
                pct(total.not_ar_api, total.anc_declared)
            );
        }
        println!(
            "        project dsl       {:>8}  {:5.1}%  (unmodeled class-body call)",
            total.anc_dsl,
            pct(total.anc_dsl, total.inconclusive)
        );
        println!(
            "        project block     {:>8}  {:5.1}%  (block on a class-body call: `included do`)",
            total.anc_block,
            pct(total.anc_block, total.inconclusive)
        );
        println!(
            "        project meta      {:>8}  {:5.1}%  (eval/send/dynamic define)",
            total.anc_meta,
            pct(total.anc_meta, total.inconclusive)
        );
        println!(
            "        project missing   {:>8}  {:5.1}%  (method_missing / abstract raise)",
            total.anc_missing,
            pct(total.anc_missing, total.inconclusive)
        );
        println!(
            "        project other     {:>8}  {:5.1}%",
            total.anc_other,
            pct(total.anc_other, total.inconclusive)
        );
        println!(
            "        not ancestry      {:>8}  {:5.1}%",
            total.anc_na,
            pct(total.anc_na, total.inconclusive)
        );
    }
    println!(
        "    blind total      {:>8}  {:5.1}%",
        total.blind(),
        pct(total.blind(), n)
    );
}

/// rustc-compact excerpt under a diagnostic's primary line (w12 closure):
/// the source line, then a caret line aligned under the diagnostic span,
/// with the diagnostic's did-you-mean and defined-at payload appended.
/// Columns count in chars (not bytes or UTF-16) so the caret lands on the
/// offending symbol even with multibyte source; tabs print as-is —
/// ponytail: expand tabs if real-world excerpts ever misalign. Omits
/// nothing, invents nothing: `suggestion` is exactly what the checker
/// attached.
fn render_excerpt(db: &Db, index: &LineIndex, text: &str, diag: &Diagnostic, out: &mut String) {
    let line = index.line_col(text, diag.start).0;
    let line_start = index.line_start(line);
    let line_end = text[line_start..]
        .find('\n')
        .map_or(text.len(), |i| line_start + i);
    let src = text[line_start..line_end].trim_end_matches('\r');
    let span_start = diag.start.min(line_end);
    let span_end = diag.end.max(span_start).min(line_end);
    let col = text[line_start..span_start].chars().count();
    let carets = "^".repeat(text[span_start..span_end].chars().count().max(1));
    let ln = (line + 1).to_string();
    let pad = " ".repeat(ln.len());
    writeln!(out, "{ln} | {src}").expect("write to String never fails");
    let indent = " ".repeat(col);
    let mut caret_line = format!("{pad} | {indent}{carets}");
    if let Some(s) = &diag.suggestion {
        write!(caret_line, " did you mean `{}`?", s.name).expect("write to String never fails");
    }
    writeln!(out, "{caret_line}").expect("write to String never fails");
    if let Some((path, line, _)) = suggestion_site(db, diag) {
        writeln!(out, "{pad} | {indent}defined at {path}:{line}").expect("write to String never fails");
    }
}

/// bead ita-2ve: same 4-level upward walk as `find_upward`, but for the
/// three shapes that mean "this project has gems" — a `Gemfile`, a
/// `Gemfile.lock`, or any `*.gemspec` sitting directly in a candidate
/// directory. Discovery is per checked root and only ever looks UPWARD:
/// a `Gemfile` nested deeper than a root (e.g. inside a `testdata/`
/// subdirectory while checking `testdata/` itself) does not turn the
/// mode off — checking that subdirectory as its own root does.
///
/// The start is resolved (`upward_start`), and a root we cannot resolve
/// reports gems PRESENT: this mode exists to be off whenever the gem set
/// is not provably known, and "I could not look" is not knowledge.
/// Reading an unresolvable root as gemless is how a symlinked `app/` turned
/// 2 real errors into 310 fabricated ones (`tests/symlinked_root_cli.rs`).
/// ponytail: that fail-closed branch has no test — reaching it needs a root
/// that passes `try_exists` and then fails `canonicalize`, which the CLI
/// guard makes a race, not a fixture. Add one if a real report produces it.
fn gems_detected(root: &Path) -> bool {
    let Some(mut dir) = itaruby_semantic::upward_start(root) else {
        return true;
    };
    for _ in 0..4 {
        if has_gem_marker(&dir) {
            return true;
        }
        let Some(parent) = dir.parent() else {
            return false;
        };
        dir = parent.to_path_buf();
    }
    false
}

/// The three shapes that mean "this directory is a gem project": a
/// `Gemfile`, a `Gemfile.lock`, or any `*.gemspec` directly in it. A
/// directory or entry that cannot be read counts as a marker (fail closed:
/// an unseen `*.gemspec` is not an absent one).
fn has_gem_marker(dir: &Path) -> bool {
    dir.join("Gemfile").is_file()
        || dir.join("Gemfile.lock").is_file()
        || std::fs::read_dir(dir).map_or(true, |mut entries| {
            entries.any(|e| {
                e.map_or(true, |e| e.path().extension().is_some_and(|x| x == "gemspec") && e.path().is_file())
            })
        })
}

/// Issue #6, FP-A: the loaded files below a gem project NESTED inside a
/// checked root (`GemScopedFiles`). `gems_detected` only walks upward, so a
/// monorepo checked from a root with no Gemfile read `core/Gemfile`'s app as
/// gemless and called every `ActiveSupport` core extension under it
/// (`1.day`, `squish`, `present?`) an undefined method — spree: ~834.
/// Every directory strictly between a file and its root is read, on both
/// the lexical path (as walked) and the resolved one, so a symlink cannot
/// hide a nested `Gemfile`. A file that cannot be resolved, or whose
/// resolved path leaves every checked root, counts as scoped (fail closed:
/// silence). `resolved` answers for the file at the same place in `loaded`.
fn gem_scoped_files(
    paths: &[PathBuf],
    loaded: &[PathBuf],
    resolved: &[Option<PathBuf>],
) -> std::collections::HashSet<PathBuf> {
    let roots: Vec<PathBuf> = paths
        .iter()
        .filter_map(|p| itaruby_semantic::upward_start(p))
        .collect();
    let lexical_roots: Vec<&Path> = paths
        .iter()
        .map(PathBuf::as_path)
        .map(|p| if p.is_dir() { p } else { p.parent().unwrap_or(p) })
        .collect();
    let mut marker: std::collections::HashMap<PathBuf, bool> = std::collections::HashMap::new();
    let mut nested = |file: &Path, root: &Path| {
        file.ancestors()
            .skip(1)
            .take_while(|dir| *dir != root)
            .any(|dir| *marker.entry(dir.to_path_buf()).or_insert_with(|| has_gem_marker(dir)))
    };
    let mut out = std::collections::HashSet::new();
    for (file, real) in loaded.iter().zip(resolved) {
        let Some(real) = real else {
            out.insert(file.clone());
            continue;
        };
        let under: Vec<&PathBuf> = roots.iter().filter(|root| real.starts_with(root)).collect();
        let scoped = under.is_empty()
            || under.iter().any(|root| nested(real, root))
            || lexical_roots.iter().filter(|root| file.starts_with(root)).any(|root| nested(file, root));
        if scoped {
            out.insert(file.clone());
        }
    }
    out
}

/// Same 4-level upward walk as `find_upward_dir`, for a bare file name
/// sitting directly in a candidate directory (w12 closure:
/// `Gemfile.lock`). `gems_detected` deliberately does NOT reuse this —
/// it also needs the `*.gemspec` glob and its own per-shape semantics.
fn find_upward_file(root: &Path, name: &str) -> Option<PathBuf> {
    let mut dir = itaruby_semantic::upward_start(root)?;
    for _ in 0..4 {
        let candidate = dir.join(name);
        if candidate.is_file() {
            return Some(candidate);
        }
        dir = dir.parent()?.to_path_buf();
    }
    None
}
