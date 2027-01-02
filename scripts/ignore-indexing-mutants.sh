#!/usr/bin/env bash
# Two-sided proof for H4 (2026-10-20): `sorbet/config` `--ignore`d files
# are read as SUPPRESSION-ONLY evidence (`IgnoredFiles`), never dropped,
# never checked, never allowed to close a name. Every mutant removes ONE
# load-bearing decision and must be ACCUSED by a NAMED test in
# crates/itaruby/tests/sorbet_ignore_indexing.rs, which asserts the exact
# historical diagnostic the mutant re-emits.
#
#   IG-A  ignored files are dropped from indexing again (the ita-9d4
#         behavior)
#         -> ignored_only_constant_resolves_without_e0104 must fail:
#            `unresolved constant `SearchClient`` comes back
#   IG-B  `project_index` itself is built with ignored files merged like
#         project code (the ignored-aware index becomes the real one), so
#         a fixture stub CLOSES the name it shadows
#         -> ignored_fixture_stub_never_closes_a_gem_class must fail:
#            `Faraday.get` accuses against the stub
#   IG-C  ignored files are checked like project files
#         -> nothing_is_reported_inside_an_ignored_path must fail
#   IG-D  the openness pass is not run
#         -> ignored_reopening_opens_the_project_class must fail:
#            `undefined method `from_initializer` for `Widget`` returns
#   IG-E  `check_const_ref` stops consulting the ignored-aware index
#         -> ignored_only_constant_resolves_without_e0104 must fail
#   IG-F  the LSP stops routing ignored files to `IgnoredFiles`
#         -> lsp_honors_ignore_like_the_cli must fail
#   IG-G  `path_is_ignored` reverts to whole-components-from-the-root
#         matching (pre-H4b)
#         -> unanchored_entry_matches_anywhere must fail: `foo` stops
#            ignoring bar/foo/baz.rb and its planted
#            `unresolved constant `H4bNestedFoo`` comes back
#
# The CE-* family (2026-12-27) covers the other suppression-only channels
# E0104 consults last: RSpec `stub_const`, bundled REXML, RBI value writes,
# the project's own `.rbi` files and unreadable eval bodies. Same terms,
# tests in crates/itaruby/tests/const_evidence.rs.
#
# The PI-* family (2026-12-28) covers what a run indexes and what it
# reports (`crates/itaruby/src/project.rs`), and what the agent and JSON
# formats say. Tests in project_index_cli.rs and agent_format.rs.
#
# The WF-* family (2026-12-28) covers how the server follows files that
# change outside the editor. Tests in watched_files_lsp.rs.
#
# Builds/tests go to $ROOT/target (AGENTS.md: the 2026-09-17 stale-binary
# and cross-worktree rmeta defects).
set -uo pipefail

cd "$(dirname "$0")/.."
ROOT=$PWD
MAIN=crates/itaruby/src/main.rs
PRJ=crates/itaruby/src/project.rs
IDX=crates/itaruby_semantic/src/index.rs
CHK=crates/itaruby_semantic/src/check.rs
SRV=crates/itaruby_server/src/main_loop.rs
DIS=crates/itaruby_semantic/src/discovery.rs
RBI=crates/itaruby_semantic/src/rbi.rs
BAK=$ROOT/target/ignore-indexing-mutants.orig
LOG=$ROOT/target/ignore-indexing-mutants-test.txt

fail=0
ok()  { printf 'PASS %s\n' "$1"; }
bad() { printf 'FAIL %s\n' "$1"; fail=1; }

mkdir -p "$BAK"
for f in "$MAIN" "$PRJ" "$IDX" "$CHK" "$SRV" "$DIS" "$RBI"; do cp "$f" "$BAK/$(basename "$f")"; done
restore() {
  for f in "$MAIN" "$PRJ" "$IDX" "$CHK" "$SRV" "$DIS" "$RBI"; do cp "$BAK/$(basename "$f")" "$f"; done
}
trap restore EXIT

compiles=0
failing=
# Sets `compiles`/`failing` in the CALLER's shell; never call it in a
# command substitution. `--no-fail-fast` keeps a later suite's control
# from silently not running.
run_suite() {
  CARGO_TARGET_DIR="$ROOT/target" cargo test -p itaruby --no-fail-fast \
    --test sorbet_ignore_indexing --test sorbet_ignore_cli --test sorbet_ignore_matching \
    --test const_evidence --test project_index_cli --test agent_format \
    --test watched_files_lsp >"$LOG" 2>&1
  if grep -q 'could not compile' "$LOG"; then compiles=0; else compiles=1; fi
  failing=$(grep -oE '^test [a-z0-9_]+ \.\.\. FAILED' "$LOG" | awk '{print $2}' | sort -u)
}

inject() {
  NEEDLE=$2 REPL=$3 python3 - "$1" <<'PY'
import os, sys
path = sys.argv[1]
src = open(path).read()
needle, repl = os.environ['NEEDLE'], os.environ['REPL']
n = src.count(needle)
if n != 1:
    print(f'INVALIDO: anchor matched {n} times in {path}', file=sys.stderr)
    sys.exit(2)
open(path, 'w').write(src.replace(needle, repl))
PY
}

# mutant <label> <file> <needle> <replacement> <must-fail test> <rationale>
mutant() {
  local label=$1 file=$2 needle=$3 repl=$4 expect=$5 why=$6
  printf '\n--- %s: %s\n' "$label" "$why"
  restore
  if ! inject "$file" "$needle" "$repl"; then
    bad "$label INVALIDO — anchor not found, mutant never injected"
    restore
    return
  fi
  run_suite
  if (( ! compiles )); then
    bad "$label did not compile — a mutant that cannot run proves nothing"
  elif [[ -z $failing ]]; then
    bad "$label BLIND — compiles and the suite is green: the control is missing, not the change safe"
  elif grep -qx "$expect" <<<"$failing"; then
    ok "$label accused by $expect ($(tr '\n' ' ' <<<"$failing" | sed 's/ $//'))"
  else
    bad "$label expected $expect to fail, got: $(tr '\n' ' ' <<<"$failing")"
  fi
  restore
}

echo '--- baseline (shipped source)'
run_suite
if (( ! compiles )) || [[ -n $failing ]]; then
  echo "FAIL baseline is not green: $failing"
  exit 1
fi
ok 'baseline green'

mutant IG-A "$PRJ" \
  '        let list = if path_is_ignored(rel, &ignore_list) { &mut out.ignored } else { &mut out.files };' \
  '        if path_is_ignored(rel, &ignore_list) { continue }
        let list = &mut out.files;' \
  ignored_only_constant_resolves_without_e0104 \
  'ignored files are dropped from indexing again (ita-9d4)'

mutant IG-B "$IDX" \
  '    build_index(db, false)' \
  '    build_index(db, true)' \
  ignored_fixture_stub_never_closes_a_gem_class \
  'an ignored-only definition merges like project code and closes the name'

mutant IG-C "$PRJ" \
  '        let list = if path_is_ignored(rel, &ignore_list) { &mut out.ignored } else { &mut out.files };' \
  '        let list = if path_is_ignored(rel, &ignore_list) && false { &mut out.ignored } else { &mut out.files };' \
  nothing_is_reported_inside_an_ignored_path \
  'ignored files are checked like project files'

mutant IG-D "$IDX" \
  '        apply_ignored_openness(db, &mut index);' \
  '' \
  ignored_reopening_opens_the_project_class \
  'a project class an ignored file reopens stays closed'

mutant IG-E "$CHK" \
  '        if let Some(wide) = crate::index::ignored_aware_index(self.db) {' \
  '        if let Some(wide) = None::<&crate::ProjectIndex> {' \
  ignored_only_constant_resolves_without_e0104 \
  'E0104 stops consulting the ignored-aware index'

mutant IG-F "$SRV" \
  '        if project_root.is_ignored(&path) {' \
  '        if false {' \
  lsp_honors_ignore_like_the_cli \
  'the LSP indexes ignored files as project code'

mutant IG-G "$DIS" \
  '    let path = format!("/{}", rel.to_string_lossy());
    ignore_list.iter().any(|entry| ignore_entry_matches(&path, entry))' \
  '    let rel_components: Vec<_> = rel.components().collect();
    ignore_list.iter().any(|entry| {
        let entry_components: Vec<_> = Path::new(entry).components().collect();
        !entry_components.is_empty() && rel_components.starts_with(&entry_components)
    })' \
  unanchored_entry_matches_anywhere \
  'the matcher reverts to whole components from the root (pre-H4b)'

mutant CE-A "$CHK" \
  '    for name in &defs.stubbed_consts {' \
  '    for name in defs.stubbed_consts.iter().take(0) {' \
  stub_const_proves_the_exact_literal_path_in_its_file \
  'a stub_const name is not read'

mutant CE-B "$CHK" \
  '    for name in &defs.stubbed_consts {' \
  '    for name in crate::ProjectFiles::get(db).files(db).iter().flat_map(|f| &file_defs(db, *f).stubbed_consts) {' \
  stub_const_never_leaves_its_file \
  'one stub silences the name in every file'

mutant CE-C "$IDX" \
  '        if node.name().as_slice() != b"stub_const" || node.receiver().is_some_and(|r| r.as_self_node().is_none()) {' \
  '        if node.name().as_slice() != b"stub_const" {' \
  stub_const_on_another_receiver_proves_nothing \
  'any object answering stub_const counts as RSpec'

mutant CE-D "$IDX" \
  '        if args.len() < 2 {' \
  '        if args.len() < 1 {' \
  stub_const_with_an_unreadable_name_proves_nothing \
  'a one-argument stub_const counts as RSpec'

mutant CE-E "$IDX" \
  '        for line in STDLIB.lines().chain(BUNDLED.lines()) {' \
  '        for line in STDLIB.lines().chain(BUNDLED.lines().take(0)) {' \
  rexml_resolves_by_exact_path_once_required \
  'the bundled-gem inventory is not loaded'

mutant CE-F "$DIS" \
  '    for extra in [&index.written_names, &own.constants, &own.written_names] {' \
  '    for extra in [&own.constants, &own.written_names] {' \
  a_qualified_rbi_write_proves_its_own_path \
  'a value write in a file with no header for its owner is not located'

mutant CE-G "$CHK" \
  '            || crate::index::rbi_write_proves(path, map)' \
  '' \
  a_qualified_rbi_write_proves_the_namespaces_above_it \
  'a value write stops proving the namespaces above it'

mutant CE-H "$IDX" \
  'rest.is_empty() || rest.starts_with("::"));' \
  'rest.is_empty() || !rest.is_empty());' \
  a_commented_rbi_write_proves_nothing \
  'a namespace is matched by text prefix, not whole segments'

mutant CE-I "$RBI" \
  '    let line = line.strip_prefix("::").unwrap_or(line);' \
  '    let line = line.trim_start();
    let line = line.strip_prefix("::").unwrap_or(line);' \
  an_indented_rbi_write_proves_no_top_level_name \
  'an indented write is read as a top-level path'

mutant CE-J "$CHK" \
  '                && scope.iter().any(|level| crate::index::rbi_write_proves(&format!("{level}::{path}"), map)))' \
  '                && scope.is_empty() && !scope.is_empty())' \
  rbi_writes_are_found_through_lexical_nesting \
  'a proven namespace is not found from inside its parent'

mutant CE-K "$DIS" \
  '    for extra in [&index.written_names, &own.constants, &own.written_names] {' \
  '    for extra in [&index.written_names, &own.written_names] {' \
  an_rbi_beside_the_code_proves_its_constants \
  'an .rbi outside sorbet/rbi is not read'

mutant CE-L "$DIS" \
  '        .filter(|path| path.strip_prefix(project).is_ok_and(|rel| !path_is_ignored(rel, &ignored)))' \
  '        .filter(|path| path.strip_prefix(project).is_ok_and(|rel| !path_is_ignored(rel, &ignored[..0])))' \
  an_rbi_beside_the_code_proves_its_constants \
  'an --ignored .rbi is read'

mutant CE-M "$DIS" \
  '        RbiProject::new(db, index.constants);' \
  '        RbiProject::new(db, crate::RbiConstProofs::try_get(db).map_or(index.constants, |p| p.map(db).clone()));' \
  an_rbi_beside_the_code_does_not_soften_method_errors \
  'the wider map reaches the E0101 softening'

mutant CE-N "$CHK" \
  '        if self.opaque_eval_may_define(scope, path) {' \
  '        if false {' \
  an_unreadable_eval_hides_the_constants_of_its_target_only \
  'an unreadable eval body is ignored'

mutant CE-O "$IDX" \
  '            .any(|(target, nesting)| self.resolve_const(nesting, target) == Some(id))' \
  '            .any(|(target, nesting)| self.resolve_const(nesting, target).is_some() && id == id)' \
  an_unreadable_eval_hides_the_constants_of_its_target_only \
  'one unreadable eval hides the constants of every namespace'

mutant CE-P "$IDX" \
  '        if source.as_string_node().is_none() {' \
  '        if source.as_local_variable_read_node().is_none() {' \
  a_readable_eval_hides_nothing \
  'a readable literal body hides constants too'

mutant CE-Q "$CHK" \
  '                return self.index.is_opaque_eval_namespace(id);' \
  '                if self.index.is_opaque_eval_namespace(id) { return true; }' \
  an_unreadable_eval_reaches_below_and_inside_its_target \
  'a known namespace no longer decides for itself'

mutant CE-R "$CHK" \
  '            rest = parent;' \
  '            rest = parent;
            if !rest.is_empty() { return false; }' \
  an_unreadable_eval_reaches_below_and_inside_its_target \
  'only the immediate parent is asked'

mutant CE-S "$CHK" \
  '            .and_then(|cref| self.index.resolve_const(&[], cref))' \
  '            .and_then(|_| None)' \
  an_unreadable_eval_reaches_below_and_inside_its_target \
  'code inside the target is not covered'

# ---- what is indexed, what is reported ----------------------------------

mutant PI-A "$PRJ" \
  '            match project_root(&given) {' \
  '            match project_root(&given).filter(|root| *root == given) {' \
  a_lone_file_is_checked_against_its_project \
  'the requested path is the whole index again, and a typo reads as clean'

mutant PI-B "$PRJ" \
  '            let reported = real.starts_with(given);' \
  '            let reported = true;' \
  only_the_requested_files_are_reported \
  'every indexed file is reported'

mutant PI-C "$PRJ" \
  '        self.add_all(path, given, &found, partial);' \
  '        self.add_all(path, given, &found, false);' \
  without_a_project_the_index_is_called_partial \
  'a partial index offers the closest constant it happens to hold'

mutant PI-D "$PRJ" \
  '        if hidden == 0 && !found.files.iter().any(under) {
            return false;
        }' \
  '' \
  a_git_ignored_path_stands_alone \
  'a git-ignored path is looked up in a project that does not hold it: checked nothing, exit 0'

mutant PI-N "$DIS" \
  '    if one_above {' \
  '    if one_above && false {' \
  a_project_inside_an_itaignored_tree_is_read \
  'a project among fixtures reads as empty: checked nothing, exit 0'

mutant PI-P "$DIS" \
  '        walk.filter_entry(move |entry| !itaignored(entry.path(), &top));' \
  '        let _ = top;' \
  a_project_inside_an_itaignored_tree_keeps_its_own_itaignore \
  'a project among fixtures loses its own .itaignore'

mutant PI-Q "$DIS" \
  '        walk.filter_entry(move |entry| !itaignored(entry.path(), &top));' \
  '        walk.filter_entry(move |entry| !itaignored(entry.path(), &top)).parents(false);' \
  a_project_inside_an_itaignored_tree_keeps_its_own_itaignore \
  'a project among fixtures reads what the .gitignore above it ignores'

mutant PI-R "$PRJ" \
  '        let partial = !found.files.is_empty() && !root.is_some_and(left_out);' \
  '        let partial = !found.files.is_empty()
            && !root.is_some_and(|root| {
                left_out(root) && walk(root, false).files.iter().any(|rel| root.join(rel).starts_with(given))
            });' \
  an_itaignored_copy_under_a_git_ignored_directory_warns_of_nothing \
  'a copy of the fixtures under target/ is called partial against its owner'

mutant PI-S "$MAIN" \
  '    if render.partial.contains(file.path(db)) {' \
  '    if !render.partial.is_empty() {' \
  only_the_partial_path_loses_its_suggestions \
  'one path without a project takes the suggestions of every other'

mutant PI-E "$PRJ" \
  '    let builder = if project { project_walk(root) }' \
  '    let builder = if false { project_walk(root) }' \
  an_itaignored_path_stands_alone_and_stays_out_of_the_index \
  'the fixtures a project names in .itaignore answer for its own classes'

mutant PI-O "$PRJ" \
  '        let left_out = |root: &Path| found.files.iter().all(|rel| itaignored(&join(given, rel), root));' \
  '        let left_out = |root: &Path| root.join(".itaignore").is_file();' \
  an_itaignored_path_stands_alone_and_stays_out_of_the_index \
  'any .itaignore hides that a git-ignored path was read without its project'

mutant PI-F "$PRJ" \
  '        let found = walk(path, false);' \
  '        let found = walk(path, true);' \
  an_itaignore_inside_the_fixtures_does_not_hide_them_from_their_own_check \
  'what was asked for by name is ignored: checked nothing, exit 0'

mutant PI-G "$PRJ" \
  '        let at = *self.seen.entry(real).or_insert(next);' \
  '        let at = next;
        self.seen.insert(real, next);' \
  the_same_file_asked_for_twice_is_reported_once \
  'overlapping paths index a file twice, a second definition of every method in it'

mutant PI-H "$PRJ" \
  '        if hidden > 0 {' \
  '        if false {' \
  a_part_sorbet_ignores_is_not_checked_and_says_so \
  'nothing was checked and nobody is told'

mutant PI-I "$DIS" \
  '        .take_while(|dir| *dir == path || Some(*dir) != home.as_deref())' \
  '        .filter(|_| home.is_some())' \
  a_repository_in_the_home_directory_is_no_project \
  'a dotfiles repository makes one lone script index the whole home directory'

mutant PI-J "$MAIN" \
  '        if let Some(path) = project.spelled(schema) {' \
  '        if let Some(path) = Some(schema.as_path()).filter(|p| rb_files.iter().any(|f| f == p)) {' \
  a_schema_is_never_reported_however_it_is_spelled \
  'db/schema.rb is compared by spelling, and a part of the project spells it another way'

mutant PI-K "$MAIN" \
  '            print_agent_line(db, file, &index, text, diag, out);' \
  '' \
  an_ordinary_error_is_one_line_and_counted \
  'the agent format hides the error and still exits 1'

mutant PI-L "$MAIN" \
  '        obj["suggestion"] = s.name.as_str().into();' \
  '        let _ = s;' \
  json_names_the_suggestion_and_where_it_is_defined \
  'JSON keeps the suggestion to itself'

mutant PI-M "$MAIN" \
  '    if project.files.iter().any(|file| file.partial) {
        project = Project::load' \
  '    if !project.files.iter().any(|file| file.partial) {
        project = Project::load' \
  definition_without_a_project_reads_the_files_beside_it \
  'without a project, definition knows only the file it was asked about'

# ---- files that change outside the editor --------------------------------

mutant WF-A "$SRV" \
  '    if watched.and_then(|w| w.dynamic_registration) != Some(true) {' \
  '    if watched.is_some() {' \
  a_change_on_disk_clears_the_error_in_the_open_file_and_brings_it_back \
  'the client is never asked, so no event ever arrives'

mutant WF-B "$SRV" \
  '    if watched.and_then(|w| w.dynamic_registration) != Some(true) {
        return Ok(());
    }' \
  '    let _ = watched;' \
  a_client_that_cannot_register_is_not_asked \
  'a client gets a request it said it does not take'

mutant WF-C "$SRV" \
  '            } else if ctx.refresh(&paths) {' \
  '            } else if false {' \
  a_change_on_disk_clears_the_error_in_the_open_file_and_brings_it_back \
  'the event is ignored again: the old error stays'

mutant WF-D "$SRV" \
  '                    self.files.remove(path);' \
  '' \
  a_deleted_file_takes_its_definitions_along_and_a_created_one_adds_them \
  'a deleted file goes on defining its classes'

mutant WF-E "$SRV" \
  '                    if walked.contains(path) {' \
  '                    if walked.contains(path) || true {' \
  a_new_git_ignored_file_is_not_indexed \
  'a git-ignored file that appears joins the index'

mutant WF-F "$SRV" \
  '            if self.open.contains_key(path) {
                continue;
            }' \
  '' \
  an_open_file_wins_over_the_disk_until_it_is_closed \
  'the disk replaces what is being edited'

mutant WF-G "$SRV" \
  '            if ctx.refresh(&[path]) {' \
  '            if false {' \
  an_open_file_wins_over_the_disk_until_it_is_closed \
  'a closed file keeps the text the editor last had'

mutant WF-H "$SRV" \
  '    path.extension().is_none_or(|ext| ext != "rb")' \
  '    false' \
  a_new_rbi_is_read_and_unsaved_text_survives \
  'an RBI that appears is not read'

mutant WF-I "$SRV" \
  '            members |= self.set_text(&path, text);
        }' \
  '            let _ = (&path, text);
        }' \
  a_new_rbi_is_read_and_unsaved_text_survives \
  'a reload throws away what was typed and not saved'

mutant WF-J "$SRV" \
  '    if !project_root.ignore.is_empty() {' \
  '    if !ignored.is_empty() {' \
  an_ignored_file_that_appears_only_silences \
  'the first ignored file to appear is never consulted'

mutant WF-K "$SRV" \
  '            clear_diagnostics(self.connection, path_to_uri(path)?)?;' \
  '            let _ = path;' \
  an_open_schema_that_reaches_the_disk_loses_its_errors \
  'a file that is no longer checked keeps its old errors'

mutant WF-L "$SRV" \
  '        self.db.trigger_cancellation();' \
  '' \
  a_reload_stops_the_answer_about_the_old_workspace \
  'an answer about the replaced workspace arrives last'

mutant WF-M "$SRV" \
  'declarations_only.contains(path) != path.is_file())' \
  'declarations_only.contains(path) && !path.is_file())' \
  an_open_schema_that_reaches_the_disk_loses_its_errors \
  'a schema that appears is not read as one'

mutant WF-N "$SRV" \
  '    path.extension().is_none_or(|ext| ext != "rb")' \
  '    path.extension().is_some_and(|ext| ext == "rbi")' \
  a_new_gemfile_lock_is_read \
  'a Gemfile.lock that appears is not read'

echo
echo '--- restore and prove the shipped source is byte-identical'
restore
for f in "$MAIN" "$PRJ" "$IDX" "$CHK" "$SRV" "$DIS" "$RBI"; do
  cmp -s "$f" "$BAK/$(basename "$f")" && ok "$f restored byte-identical" || bad "$f NOT restored"
done
run_suite
if (( ! compiles )) || [[ -n $failing ]]; then bad "post-restore suite not green: $failing"; fi
trap - EXIT
rm -rf "$BAK"

if (( fail )); then
  echo 'RESULT: FAIL (a mutant was blind, unaccused, or the source was not restored)'
  exit 1
fi
echo 'RESULT: PASS (every mutant accused by its named test, source restored byte-identical)'
