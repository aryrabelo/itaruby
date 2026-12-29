//! Which files a run indexes and which it reports on.
//!
//! A path given to `ita` names what to REPORT. What has to be INDEXED is the
//! project around it: a file checked alone knows nothing of the classes in
//! the other files, so it reads their constants as unresolved and their
//! typos as unknown receivers (`app/services/x.rb` calling a misspelled
//! method of `app/models/y.rb` came out clean).

use std::collections::HashMap;
use std::path::{Path, PathBuf};

use itaruby_semantic::{path_is_ignored, project_root, project_walk, sorbet_ignore_entries, ITAIGNORE};

/// The files of one run, each spelled the way the report prints it.
#[derive(Default)]
pub struct Project {
    /// Every file to index, in walk order.
    pub files: Vec<IndexedFile>,
    /// Files `sorbet/config` ignores: suppression-only evidence.
    pub ignored: Vec<PathBuf>,
    /// Where the search for `Gemfile.lock`, `sorbet/rbi` and the like starts.
    pub roots: Vec<PathBuf>,
    /// What the operator has to know about this index, for stderr.
    pub notes: Vec<String>,
    /// Some requested path was indexed without a project around it.
    pub partial: bool,
    /// Canonical path -> position in `files`.
    seen: HashMap<PathBuf, usize>,
}

pub struct IndexedFile {
    pub path: PathBuf,
    /// Requested, as opposed to indexed for what it defines.
    pub reported: bool,
}

/// The `.rb` files of one walk, relative to where it started.
struct Walk {
    files: Vec<PathBuf>,
    ignored: Vec<PathBuf>,
}

impl Project {
    pub fn load(paths: &[PathBuf]) -> Self {
        let mut project = Self::default();
        let mut walks: HashMap<PathBuf, Walk> = HashMap::new();
        for path in paths {
            let Ok(given) = std::fs::canonicalize(path) else {
                project.add_alone(path, path, None);
                continue;
            };
            match project_root(&given) {
                Some(root) if root == given => project.add_all(path, &given, &walk(path, true)),
                Some(root) => {
                    let found = walks.entry(root.clone()).or_insert_with(|| walk(&root, true));
                    if !project.add_part(path, &given, &root, found) {
                        project.add_alone(path, &given, Some(&root));
                    }
                }
                None => project.add_alone(path, &given, None),
            }
        }
        project
    }

    /// The spelling in `files` of a path found some other way.
    pub fn spelled(&self, path: &Path) -> Option<&Path> {
        let real = std::fs::canonicalize(path).ok()?;
        self.seen.get(&real).map(|&at| self.files[at].path.as_path())
    }

    /// Everything under `path`, all of it reported.
    fn add_all(&mut self, path: &Path, given: &Path, found: &Walk) {
        for rel in &found.files {
            self.add(join(given, rel), join(path, rel), true);
        }
        self.ignored.extend(found.ignored.iter().map(|rel| join(path, rel)));
        self.add_root(path.to_path_buf());
    }

    /// The whole project at `root`, reporting only what lies under `path`.
    /// `false`, and nothing added, when the project's own walk does not
    /// reach `path`: git or `.itaignore` ignores it, or it is hidden.
    fn add_part(&mut self, path: &Path, given: &Path, root: &Path, found: &Walk) -> bool {
        let under = |rel: &PathBuf| root.join(rel).starts_with(given);
        let hidden = found.ignored.iter().filter(|rel| under(rel)).count();
        if hidden == 0 && !found.files.iter().any(under) {
            return false;
        }
        let cwd = path.is_relative().then(|| std::env::current_dir().and_then(std::fs::canonicalize).ok()).flatten();
        let spell = |real: &Path| match (real.strip_prefix(given), &cwd) {
            (Ok(rel), _) => join(path, rel),
            (_, Some(cwd)) => real.strip_prefix(cwd).unwrap_or(real).to_path_buf(),
            _ => real.to_path_buf(),
        };
        for rel in &found.files {
            let real = root.join(rel);
            self.add(real.clone(), spell(&real), real.starts_with(given));
        }
        self.ignored.extend(found.ignored.iter().map(|rel| spell(&root.join(rel))));
        if hidden > 0 {
            self.notes.push(format!(
                "{hidden} file(s) under {} are not checked: sorbet/config ignores them",
                path.display()
            ));
        }
        self.add_root(root.to_path_buf());
        true
    }

    /// `path` with no project around it: only what lies under it is known.
    fn add_alone(&mut self, path: &Path, given: &Path, root: Option<&Path>) {
        let found = walk(path, false);
        self.add_all(path, given, &found);
        // Whoever wrote the `.itaignore` said it: this is no part of the
        // project, so nothing of it is missing here.
        if found.files.is_empty() || root.is_some_and(|root| left_out(given, root)) {
            return;
        }
        self.partial = true;
        let why = match root {
            Some(root) => format!("{} is not part of the project at {} (hidden or ignored by git)", path.display(), root.display()),
            None => format!("no project root (Gemfile, Gemfile.lock or .git) above {}", path.display()),
        };
        self.notes.push(format!(
            "{why}: only the {} file(s) under it were indexed, so what other files define is unknown here",
            found.files.len()
        ));
    }

    fn add(&mut self, real: PathBuf, path: PathBuf, reported: bool) {
        let next = self.files.len();
        let at = *self.seen.entry(real).or_insert(next);
        if at == next {
            self.files.push(IndexedFile { path, reported });
        } else {
            self.files[at].reported |= reported;
        }
    }

    fn add_root(&mut self, root: PathBuf) {
        if !self.roots.contains(&root) {
            self.roots.push(root);
        }
    }
}

/// Is `.itaignore` why the project at `root` does not reach `given`? Yes
/// when the walk that does not read it gets there.
fn left_out(given: &Path, root: &Path) -> bool {
    given.ancestors().skip(1).take_while(|dir| dir.starts_with(root)).any(|dir| dir.join(ITAIGNORE).is_file())
        && walk(root, false).files.iter().any(|rel| root.join(rel).starts_with(given))
}

/// `base/rel`, without the trailing slash `join("")` leaves on a file.
fn join(base: &Path, rel: &Path) -> PathBuf {
    if rel.as_os_str().is_empty() { base.to_path_buf() } else { base.join(rel) }
}

/// `.gitignore`-aware walk (via `ignore::WalkBuilder`) for `.rb` files.
/// H4: a file `<root>/sorbet/config` ignores goes to `ignored`, never
/// dropped and never checked. `project` is `false` for a path that stands
/// alone: `.itaignore` says what a project leaves out, and what is asked
/// for by name is never ignored.
fn walk(root: &Path, project: bool) -> Walk {
    let mut out = Walk { files: Vec::new(), ignored: Vec::new() };
    let is_rb = |path: &Path| path.extension().is_some_and(|ext| ext == "rb");
    if root.is_file() {
        if is_rb(root) {
            out.files.push(PathBuf::new());
        }
        return out;
    }
    let ignore_list = sorbet_ignore_entries(root);
    let builder = if project { project_walk(root) } else { ignore::WalkBuilder::new(root) };
    for entry in builder.build().filter_map(Result::ok) {
        if !entry.file_type().is_some_and(|t| t.is_file()) || !is_rb(entry.path()) {
            continue;
        }
        let Ok(rel) = entry.path().strip_prefix(root) else { continue };
        let list = if path_is_ignored(rel, &ignore_list) { &mut out.ignored } else { &mut out.files };
        list.push(rel.to_path_buf());
    }
    out
}
