#!/usr/bin/env bash
# instrument-mutants.sh — the two-sided proof that this repo's EVIDENCE
# instruments are not blind. Not about the checker: about the scripts that
# produce the evidence the checker is judged by.
#
# Three defects, each measured on 2026-09-17 and each fixed in the same
# commit as this harness:
#
#   gauntlet-fail-fast   gauntlet-gates.sh ran binary-consuming gates with a
#                        STALE ./target/release/ita after `cargo build` failed
#   replay-run-isolation replay.sh appended every run into one results/<id>.jsonl,
#                        so a MISS from a previous day read as today's result
#   replay-build-pin     replay.sh built into cargo's GLOBAL target dir while
#                        executing $ROOT/target/release/ita — measuring a binary
#                        the checked build never produced
#
# Later cases follow the same shape: gauntlet-timed-first,
# public-gate-artifacts, mutant-lab-fresh-build, sorbet-shard-cover,
# sorbet-named-first, and anchors-harness-detector (2026-12-21: an
# unescaped pgrep regex read a look-alike argv as a running harness).
#
# Each case asserts BOTH sides: the mutant reproduces the historical defect,
# and the shipped script does not. `cmp` guards every mutation (a sed that
# matches nothing prints "zero accusations", which is indistinguishable from
# an instrument that does not fire).
#
#   0  every case proved both sides
#   1  a case failed (named in the transcript)
set -uo pipefail
cd "$(dirname "$0")/.."
ROOT=$PWD
#
# The lab is RECREATED on every invocation. The default path carries a
# timestamp and so was always unique, but gauntlet-gates.sh passes a FIXED
# path ($ART/instrument-mutants), so every gate run appended into the
# previous run's lab and `replay-run-isolation` measured 4, then 6, then N
# records where it expects 2 — the harness failing the exact "two runs
# shared one file" defect that case exists to detect (measured
# 2026-09-17). A lab that survives its own run is not a lab.
#
# A RELATIVE path is refused outright rather than resolved silently: this
# script derives everything from $ROOT and then `cd`s inside the cases, so
# a relative lab resolves differently depending on who is looking, and the
# observed result was three cases reporting "did not reproduce" with an
# empty witness — a broken fixture wearing the words of a real finding
# (AGENTS.md, binding).
LAB=${INSTRUMENT_MUTANTS_LAB:-$HOME/Sites/temp-files/instrument-mutants-$(date +%Y%m%d-%H%M%S)}
failed=0
say()  { printf '\n=== %s\n' "$1"; }
ok()   { printf 'PASS %s\n' "$1"; }
bad()  { printf 'FAIL %s\n' "$1"; failed=1; }

if [[ $LAB != /* ]]; then
  printf 'FAIL INSTRUMENT_MUTANTS_LAB must be an ABSOLUTE path, got %q\n' "$LAB" >&2
  printf '     (a relative lab resolves differently inside each case and makes\n' >&2
  printf '      every case report "did not reproduce" with an empty witness)\n' >&2
  exit 1
fi
case $LAB in
  / | "$ROOT" | "$ROOT"/)
    printf 'FAIL INSTRUMENT_MUTANTS_LAB refuses to use %q as a scratch lab\n' "$LAB" >&2
    exit 1
    ;;
esac
rm -rf "$LAB"
mkdir -p "$LAB" || { printf 'FAIL could not create lab %q\n' "$LAB" >&2; exit 1; }
echo "lab: $LAB (recreated fresh for this run)"

# git subprocesses must never inherit a hook's GIT_DIR/GIT_INDEX_FILE: in a
# linked worktree those beat `cwd` and the probe would act on the real repo.
git_clean() { env -u GIT_DIR -u GIT_INDEX_FILE -u GIT_WORK_TREE -u GIT_PREFIX \
  -u GIT_COMMON_DIR -u GIT_AUTHOR_DATE -u GIT_COMMITTER_DATE git "$@"; }

# mutate FILE_IN FILE_OUT 'literal-needle' 'literal-replacement'
mutate() {
  python3 - "$@" <<'PY'
import sys, pathlib
src = pathlib.Path(sys.argv[1]).read_text()
out = src.replace(sys.argv[3], sys.argv[4])
if out == src:
    sys.exit(3)
pathlib.Path(sys.argv[2]).write_text(out)
PY
}

# ---------- case 1: gauntlet fail-fast ----------
say 'case gauntlet-fail-fast — a failed release build must not run any binary-consuming gate'
c1=$LAB/gauntlet
mk_gauntlet() { # DIR SCRIPT_SRC
  mkdir -p "$1/scripts" "$1/target/release" "$1/fakebin" "$1/art"
  cp "$2" "$1/scripts/gauntlet-gates.sh"
  printf '# no corpus declared in this lab\n' >"$1/scripts/corpus-baseline.txt"
  printf '#!/bin/sh\n[ "$1" = build ] && { echo "injected build failure" >&2; exit 7; }\nexit 0\n' >"$1/fakebin/cargo"
  printf '#!/bin/sh\nexit 0\n' >"$1/fakebin/sf"
  printf '#!/bin/sh\nprintf "STALE\\n" >>"$PROBE_WITNESS"\nexit 1\n' >"$1/target/release/ita"
  for s in unwrap-gate perf-gate public-gate; do printf '#!/bin/sh\nexit 0\n' >"$1/scripts/$s.sh"; done
  chmod +x "$1/fakebin/"* "$1/target/release/ita" "$1/scripts/"*.sh
}
run_gauntlet() { # DIR -> echoes witness content
  local w=$1/witness.txt
  rm -f "$w"
  ( cd "$1" && PATH="$1/fakebin:$PATH" PROBE_WITNESS="$w" ART="$1/art" \
      bash "$1/scripts/gauntlet-gates.sh" >"$1/log.txt" 2>&1 )
  [[ -f $w ]] && cat "$w" || true
}
mkdir -p "$c1"
mk_gauntlet "$c1/shipped" "$ROOT/scripts/gauntlet-gates.sh"
# The two needles below are anchored on the build-failure branch of
# `gauntlet-gates.sh` AS IT READS TODAY. That branch was refactored to the
# `out` helper and grew a `digest` call, which silently drifted the old
# `echo` needle and turned this case into INVALIDO-cmp — the guard doing its
# job, but on a red gate nobody had re-run. Re-count both after ANY refactor
# of that branch (rules of proof: a disambiguated anchor is a NEW anchor).
# `digest` never exits (`|| true`), so removing the `exit 1` alone is what
# lets the mutant walk on into the binary-consuming gates.
if ! mutate "$ROOT/scripts/gauntlet-gates.sh" "$LAB/gauntlet-mutant.sh" \
      "  out 'RESULT: FAIL (build failed; no binary-consuming gates executed)'" \
      "  : # mutant: fail-fast announcement removed"; then
  bad 'gauntlet-fail-fast: mutation did not apply (INVALIDO-cmp)'
else
  mutate "$LAB/gauntlet-mutant.sh" "$LAB/gauntlet-mutant.sh" \
    $'  : # mutant: fail-fast announcement removed\n  digest\n  exit 1' \
    '  : # mutant: fail-fast removed entirely' \
    || bad 'gauntlet-fail-fast: second mutation did not apply (INVALIDO-cmp)'
  bash -n "$LAB/gauntlet-mutant.sh" || bad 'gauntlet-fail-fast: mutant does not parse (INVALIDO-parse)'
  mk_gauntlet "$c1/mutant" "$LAB/gauntlet-mutant.sh"
  shipped=$(run_gauntlet "$c1/shipped")
  mutant=$(run_gauntlet "$c1/mutant")
  if [[ -n $mutant ]]; then ok 'mutant reproduces the defect (stale binary ran after a failed build)'
  else bad 'mutant did NOT reproduce the defect — this case proves nothing'; fi
  if [[ -z $shipped ]]; then ok 'shipped script never runs the stale binary'
  else bad "shipped script ran the stale binary: $shipped"; fi
fi

# ---------- case 1b: timed gates first ----------
# Gates c3 and f are cheap and condemn the run, so a red one must end it
# before the mutants start. Three legs: a red perf gate runs no mutant, the
# mutant without the exit does run one, and green timed gates still reach the
# mutants (a gauntlet that always stopped here would pass the first leg).
say 'case gauntlet-timed-first — a red timed gate must not spend the mutants'
mk_timed() { # DIR SCRIPT_SRC GATE_TO_FAIL|none
  mk_gauntlet "$1" "$2"
  printf '#!/bin/sh\nexit 0\n' >"$1/fakebin/cargo"
  printf '#!/bin/sh\nprintf "MUTANTS\\n" >>"$PROBE_WITNESS"\n' >"$1/scripts/const-missing-mutants.sh"
  chmod +x "$1/scripts/const-missing-mutants.sh"
  [[ $3 == none ]] || printf '#!/bin/sh\nexit 1\n' >"$1/scripts/$3.sh"
}
c1b=$LAB/gauntlet-timed
mkdir -p "$c1b"
if ! mutate "$ROOT/scripts/gauntlet-gates.sh" "$c1b/mutant.sh" 'if (( timed_red )); then' 'if false; then'; then
  bad 'gauntlet-timed-first: mutation did not apply (INVALIDO-cmp)'
else
  mk_timed "$c1b/green" "$ROOT/scripts/gauntlet-gates.sh" none
  if [[ $(run_gauntlet "$c1b/green") == *MUTANTS* ]]; then
    ok 'gauntlet-timed-first: green timed gates reach the mutants'
  else
    bad 'gauntlet-timed-first: green timed gates never reached the mutants'
  fi
  for gate in perf-gate public-gate; do
    mk_timed "$c1b/shipped-$gate" "$ROOT/scripts/gauntlet-gates.sh" "$gate"
    mk_timed "$c1b/mutant-$gate" "$c1b/mutant.sh" "$gate"
    if [[ $(run_gauntlet "$c1b/shipped-$gate") != *MUTANTS* ]] \
      && grep -q '^RESULT: FAIL (gate c3 or f is red' "$c1b/shipped-$gate/log.txt"; then
      ok "gauntlet-timed-first: a red $gate ends the run before the mutants"
    else
      bad "gauntlet-timed-first: a red $gate did not end the run before the mutants"
    fi
    if [[ $(run_gauntlet "$c1b/mutant-$gate") == *MUTANTS* ]]; then
      ok "gauntlet-timed-first: without the exit, a red $gate still spends the mutants"
    else
      bad "gauntlet-timed-first: mutant did not reproduce for $gate — this case proves nothing"
    fi
  done
fi

# ---------- shared fixture for the replay cases ----------
say 'fixture — a disposable corpus clone with a real buggy->fixed commit pair'
corpora=$LAB/corpora; clone=$corpora/rails
mkdir -p "$clone"
git_clean init -q "$clone"
git_clean -C "$clone" config user.email probe@lab
git_clean -C "$clone" config user.name probe
printf 'class W\n  def dump\n    total\n  end\nend\n' >"$clone/f.rb"
git_clean -C "$clone" add -A && git_clean -C "$clone" commit -qm buggy
PARENT_SHA=$(git_clean -C "$clone" rev-parse HEAD)
printf 'class W\n  def dump\n    1\n  end\nend\n' >"$clone/f.rb"
git_clean -C "$clone" add -A && git_clean -C "$clone" commit -qm fixed
FIX_SHA=$(git_clean -C "$clone" rev-parse HEAD)
if [[ -n $PARENT_SHA && -n $FIX_SHA && $PARENT_SHA != "$FIX_SHA" ]]; then
  ok "fixture pair ${PARENT_SHA:0:8} -> ${FIX_SHA:0:8}"
else
  bad 'fixture: could not build a two-commit pair'; echo 'RESULT: FAIL'; exit 1
fi

mk_replay() { # DIR SCRIPT_SRC
  mkdir -p "$1/scripts/bug-replay/candidates" "$1/target/release" "$1/fakebin"
  cp "$2" "$1/scripts/bug-replay/replay.sh"
  cp "$ROOT/scripts/bug-replay/judge.rb" "$1/scripts/bug-replay/judge.rb"
  python3 - "$1/scripts/bug-replay/candidates/rails.jsonl" "$FIX_SHA" "$PARENT_SHA" <<'PY'
import json, sys
path, fix, parent = sys.argv[1:4]
open(path, 'w').write(json.dumps({
  "id": "rails-1-lab", "fix_sha": fix, "parent_sha": parent, "subject": "lab pair",
  "files": ["f.rb"],
  "hunks": [{"path": "f.rb", "old_start": 3, "new_start": 3,
             "removed": ["    total"], "added": ["    1"]}],
  "signal": "message"}) + "\n")
PY
  git_clean init -q "$1"
  git_clean -C "$1" config user.email probe@lab
  git_clean -C "$1" config user.name probe
  git_clean -C "$1" add -A >/dev/null 2>&1
  git_clean -C "$1" commit -qm seed >/dev/null 2>&1
  # The lab fabricates the DISK PRECONDITION the replay cases need, the
  # same way it already fabricates `cargo` and `ita`: replay.sh refuses to
  # create a worktree under a 6 GiB floor, so on a machine below the floor
  # both replay cases would report "mutant did NOT reproduce" with an empty
  # witness — a broken fixture wearing the words of a real finding
  # (AGENTS.md, binding). This `df` always answers "plenty".
  #
  # It fabricates the RESOURCE, never the PORTABILITY: it is a strict POSIX
  # `df`, so it rejects the BSD-only `-g` that GNU `df` also rejects, and
  # refuses any path outside this lab the way a Linux box refuses
  # /System/Volumes/Data. Those were exactly the two macOS assumptions that
  # made replay.sh judge NOTHING on the first Linux run of the gauntlet
  # workflow (2026-09-22) while this harness blamed the mutant. Written
  # this way the stub ACCUSES that defect on every platform instead of
  # hiding it: reintroduce either assumption and both replay cases go red.
  cat >"$1/fakebin/df" <<'DF'
#!/bin/sh
# An unset root would make the path guard below a bare `*` — permissive,
# and silently so. Refuse instead.
: "${LAB_DF_ROOT:?lab df: LAB_DF_ROOT unset}"
root=${LAB_DF_ROOT%/}
for a in "$@"; do
  case $a in
    -P | -k | -Pk | -kP) ;;
    -*) echo "df: invalid option -- '${a#-}'" >&2; exit 1 ;;
    "$root" | "$root"/*) ;;
    *) echo "df: $a: No such file or directory" >&2; exit 1 ;;
  esac
done
echo 'Filesystem 1024-blocks Used Available Capacity Mounted on'
echo 'lab 104857600 1048576 103809024 1% /'
DF
  chmod +x "$1/fakebin/df"
}
run_replay() { # DIR TAG
  ( cd "$1" && PATH="$1/fakebin:$PATH" \
      BUG_REPLAY_CORPORA="$corpora" BUG_REPLAY_WORKTREES="$LAB/wts-$2" \
      PROBE_WITNESS="$1/witness.txt" LAB_DF_ROOT="$LAB" \
      bash "$1/scripts/bug-replay/replay.sh" --repos rails --limit 1 --skip-srb \
      >>"$1/log.txt" 2>&1 )
}

# Probe the generated df itself: the resource is fake, but the path/option
# contract must still reject Linux-incompatible calls and sibling prefixes.
say 'case replay-df-paths — normalized root, children, never sibling prefixes'
df_lab=$LAB/df-contract
mk_replay "$df_lab" "$ROOT/scripts/bug-replay/replay.sh"
df_probe() { # PROGRAM ROOT PATH -> transcript; return actual df status
  LAB_DF_ROOT="$2" "$1" -Pk "$3" 2>&1
}
for root in "$LAB" "$LAB/"; do
  for path in "$LAB" "$LAB/child"; do
    text=$(df_probe "$df_lab/fakebin/df" "$root" "$path"); rc=$?
    if (( rc == 0 )) && [[ $text == *'Filesystem 1024-blocks'* ]]; then
      ok 'df accepts lab root and descendants with either root spelling'
    else bad "df rejects valid lab path $path (root $root)"; fi
  done
done
text=$(df_probe "$df_lab/fakebin/df" "$LAB" "${LAB}-sibling"); rc=$?
if (( rc != 0 )) && [[ $text == *'No such file or directory'* ]]; then
  ok 'df rejects sibling prefix'
else bad 'df accepted sibling prefix'; fi
text=$(LAB_DF_ROOT="$LAB" "$df_lab/fakebin/df" -g "$LAB" 2>&1); rc=$?
if (( rc != 0 )) && [[ $text == *'invalid option'* ]]; then
  ok 'df rejects BSD-only option'
else bad 'df accepted BSD-only option'; fi

for name in raw-root sibling-prefix; do
  case $name in
    raw-root) needle='root=${LAB_DF_ROOT%/}'; replacement='root=$LAB_DF_ROOT' ;;
    sibling-prefix) needle='"$root" | "$root"/*)'; replacement='"$root"*)' ;;
  esac
  mutant=$df_lab/df-$name
  if ! mutate "$df_lab/fakebin/df" "$mutant" "$needle" "$replacement" ||
      cmp -s "$df_lab/fakebin/df" "$mutant"; then
    bad "INVALIDO-cmp: df $name"; continue
  fi
  if ! sh -n "$mutant"; then bad "INVALIDO-parse: df $name"; continue; fi
  chmod +x "$mutant"
  case $name in
    raw-root)
      text=$(df_probe "$mutant" "$LAB/" "$LAB"); rc=$?
      if (( rc != 0 )) && [[ $text == *'No such file or directory'* ]]; then
        ok 'df raw-root mutant falsely rejects normalized ancestor'
      else bad 'df raw-root mutant did NOT reproduce'; fi ;;
    sibling-prefix)
      text=$(df_probe "$mutant" "$LAB" "${LAB}-sibling"); rc=$?
      if (( rc == 0 )) && [[ $text == *'Filesystem 1024-blocks'* ]]; then
        ok 'df sibling-prefix mutant accepts outside path'
      else bad 'df sibling-prefix mutant did NOT reproduce'; fi ;;
  esac
  text=$(df_probe "$mutant" "$LAB" "$LAB/child"); rc=$?
  if (( rc == 0 )) && [[ $text == *'Filesystem 1024-blocks'* ]]; then
    ok "df $name mutant preserves valid descendant"
  else bad "df $name mutation breaks valid descendant"; fi
done

# ---------- case 2: replay run isolation ----------
say 'case replay-run-isolation — two invocations must never share one results file'
c2=$LAB/isolation
if ! mutate "$ROOT/scripts/bug-replay/replay.sh" "$LAB/replay-mutant-isolation.sh" \
      '>>"$RUN_DIR/$id.jsonl"' '>>"$RESULTS/$id.jsonl"'; then
  bad 'replay-run-isolation: mutation did not apply (INVALIDO-cmp)'
else
  bash -n "$LAB/replay-mutant-isolation.sh" || bad 'replay-run-isolation: mutant does not parse (INVALIDO-parse)'
  mkdir -p "$c2"
  mk_replay "$c2/shipped" "$ROOT/scripts/bug-replay/replay.sh"
  mk_replay "$c2/mutant"  "$LAB/replay-mutant-isolation.sh"
  cp "$ROOT/target/release/ita" "$c2/shipped/target/release/ita"
  cp "$ROOT/target/release/ita" "$c2/mutant/target/release/ita"
  printf '#!/bin/sh\nexit 0\n' >"$c2/shipped/fakebin/cargo"; chmod +x "$c2/shipped/fakebin/cargo"
  printf '#!/bin/sh\nexit 0\n' >"$c2/mutant/fakebin/cargo";  chmod +x "$c2/mutant/fakebin/cargo"
  run_replay "$c2/shipped" s1; sleep 1; run_replay "$c2/shipped" s2
  run_replay "$c2/mutant"  m1; sleep 1; run_replay "$c2/mutant"  m2
  count_lines() { [[ -f $1 ]] && wc -l <"$1" | tr -d ' ' || echo 0; }
  mut_global=$(count_lines "$c2/mutant/scripts/bug-replay/results/rails.jsonl")
  ship_global=$(count_lines "$c2/shipped/scripts/bug-replay/results/rails.jsonl")
  ship_runs=$(find "$c2/shipped/scripts/bug-replay/results" -maxdepth 1 -name '*-run' | wc -l | tr -d ' ')
  ship_per_run=$(for f in "$c2/shipped/scripts/bug-replay/results/"*-run/rails.jsonl; do count_lines "$f"; done | sort -u | tr '\n' ',')
  if [[ $mut_global -eq 2 ]]; then ok "mutant reproduces the defect (2 runs mixed into one file: $mut_global lines)"
  else bad "mutant did NOT reproduce the defect (global file has $mut_global lines, expected 2)"; fi
  if [[ $ship_global -eq 0 && $ship_runs -eq 2 && $ship_per_run == '1,' ]]; then
    ok "shipped script isolates runs ($ship_runs run dirs, 1 record each, global file absent)"
  else
    bad "shipped script did not isolate runs (global=$ship_global runs=$ship_runs per_run=$ship_per_run)"
  fi
fi

# ---------- case 3: replay build pin ----------
say 'case replay-build-pin — the measured binary must be the one the checked build produced'
c3=$LAB/buildpin
if ! mutate "$ROOT/scripts/bug-replay/replay.sh" "$LAB/replay-mutant-pin.sh" \
      'cargo build --release --locked --target-dir "$ROOT/target" >"$RUN_DIR/build.txt"' \
      'cargo build --release >"$RUN_DIR/build.txt"'; then
  bad 'replay-build-pin: mutation did not apply (INVALIDO-cmp)'
else
  bash -n "$LAB/replay-mutant-pin.sh" || bad 'replay-build-pin: mutant does not parse (INVALIDO-parse)'
  mkdir -p "$c3"
  # this cargo only delivers a binary when the build is PINNED; unpinned it
  # "succeeds" elsewhere, leaving the stale binary in $ROOT/target to be measured.
  cargo_pin_probe='#!/bin/sh
[ "$1" = build ] || exit 0
case "$*" in
  *--locked*--target-dir*) : ;;
  *) echo "unpinned build went elsewhere" >&2; exit 0 ;;
esac
prev=""; td=""
for a in "$@"; do [ "$prev" = "--target-dir" ] && td=$a; prev=$a; done
mkdir -p "$td/release"
printf "#!/bin/sh\nprintf \"FRESH\\\\n\" >>\"\$PROBE_WITNESS\"\nexit 0\n" >"$td/release/ita"
chmod +x "$td/release/ita"
'
  for side in shipped mutant; do
    src=$ROOT/scripts/bug-replay/replay.sh
    [[ $side == mutant ]] && src=$LAB/replay-mutant-pin.sh
    mk_replay "$c3/$side" "$src"
    printf '%s' "$cargo_pin_probe" >"$c3/$side/fakebin/cargo"; chmod +x "$c3/$side/fakebin/cargo"
    printf '#!/bin/sh\nprintf "STALE\\n" >>"$PROBE_WITNESS"\nexit 0\n' >"$c3/$side/target/release/ita"
    chmod +x "$c3/$side/target/release/ita"
    run_replay "$c3/$side" "pin-$side"
  done
  ship_w=$(sort -u "$c3/shipped/witness.txt" 2>/dev/null | tr '\n' ',')
  mut_w=$(sort -u "$c3/mutant/witness.txt" 2>/dev/null | tr '\n' ',')
  if [[ $mut_w == *STALE* ]]; then ok "mutant reproduces the defect (measured the stale binary: $mut_w)"
  else bad "mutant did NOT reproduce the defect (witness: ${mut_w:-empty})"; fi
  if [[ $ship_w == 'FRESH,' ]]; then ok 'shipped script measures only the freshly built binary'
  else bad "shipped script measured something else (witness: ${ship_w:-empty})"; fi
fi

# ---------- case 4: public-gate artifact dir ----------
# Measured 2026-09-17: public-gate.sh never created $ART, so on a tree
# with no target/gauntlet every `>"$ART/..."` redirection failed, `comm`
# compared two files that do not exist, and the gate printed "public
# errors match baseline exactly" for every repo in ~0.01s and exited
# clean. The lab below is a miniature of the real gate: one one-commit
# git clone declared as a corpus, a baseline holding exactly the line the
# fake `ita` emits, and a ceiling nothing can exceed.
say 'case public-gate-artifacts — a comparison against artifacts that were never written must FAIL'
c4=$LAB/public-gate
pg_clone=$c4/corpora/lab
mkdir -p "$pg_clone"
git_clean init -q "$pg_clone"
git_clean -C "$pg_clone" config user.email probe@lab
git_clean -C "$pg_clone" config user.name probe
printf 'class L\n  def a\n    1\n  end\nend\n' >"$pg_clone/f.rb"
git_clean -C "$pg_clone" add -A && git_clean -C "$pg_clone" commit -qm lab
pg_sha=$(git_clean -C "$pg_clone" rev-parse HEAD)
mk_public() { # DIR SCRIPT_SRC
  mkdir -p "$1/scripts/baseline" "$1/target/release"
  cp "$2" "$1/scripts/public-gate.sh"
  chmod +x "$1/scripts/public-gate.sh"
  printf 'lab file:///dev/null %s 999\n' "$pg_sha" >"$1/scripts/corpora.txt"
  printf '{"code":"E0101","column":5,"line":3,"message":"lab","path":"lab/f.rb","severity":"error"}\n' \
    >"$1/scripts/baseline/lab.jsonl"
  # A fake `ita` that emits exactly one JSON diagnostic line, pathed
  # inside the lab clone so the gate's own normalization rewrites it to
  # `lab/f.rb` and the baseline above matches.
  {
    echo '#!/bin/sh'
    echo "cat <<'JSON'"
    printf '{"code":"E0101","column":5,"line":3,"message":"lab","path":"%s/f.rb","severity":"error"}\n' "$pg_clone"
    echo 'JSON'
  } >"$1/target/release/ita"
  chmod +x "$1/target/release/ita"
}
run_public() { # DIR ART_DIR -> echoes the gate transcript
  ( cd "$1" && PUBLIC_CORPORA_FILE="$1/scripts/corpora.txt" \
      PUBLIC_BASELINE_DIR="$1/scripts/baseline" \
      PUBLIC_CORPORA_ROOT="$c4/corpora" ART="$2" \
      bash "$1/scripts/public-gate.sh" 2>&1 )
}
if ! mutate "$ROOT/scripts/public-gate.sh" "$LAB/public-gate-mutant.sh" \
      'mkdir -p "$ART" || { printf ' \
      ': || { printf '; then
  bad 'public-gate-artifacts: mutation did not apply (INVALIDO-cmp)'
else
  # ... and neuter the freshness guard itself, not one of its three call
  # sites: the historical gate had no guard at all, and a mutant that
  # keeps two of the three assertions fails for the RIGHT reason and so
  # proves nothing about the wrong one.
  mutate "$LAB/public-gate-mutant.sh" "$LAB/public-gate-mutant.sh" \
    $'fresh_artifact() {\n  local path=$1 what=$2' \
    $'fresh_artifact() {\n  return 0 # mutant: freshness guard removed\n  local path=$1 what=$2' \
    || bad 'public-gate-artifacts: second mutation did not apply (INVALIDO-cmp)'
  bash -n "$LAB/public-gate-mutant.sh" || bad 'public-gate-artifacts: mutant does not parse (INVALIDO-parse)'
  mk_public "$c4/shipped" "$ROOT/scripts/public-gate.sh"
  mk_public "$c4/mutant" "$LAB/public-gate-mutant.sh"

  # Leg 1 — the defect: artifact dir absent, so nothing can be written.
  mut_out=$(run_public "$c4/mutant" "$c4/mutant/absent-art")
  if [[ $mut_out == *'match baseline exactly'* && ! -f $c4/mutant/absent-art/public-lab-fresh.txt ]]; then
    ok 'mutant reproduces the defect (agreement reported with no artifact on disk)'
  else
    bad 'mutant did NOT reproduce the defect — this case proves nothing'
  fi

  # Leg 2a — shipped, same condition: it creates the dir and really measures.
  ship_out=$(run_public "$c4/shipped" "$c4/shipped/absent-art")
  if [[ $ship_out == *'match baseline exactly'* && -s $c4/shipped/absent-art/public-lab-fresh.txt ]]; then
    ok 'shipped script creates the artifact dir and compares a real set'
  else
    bad "shipped script did not produce its artifacts: $ship_out"
  fi

  # Leg 2b — shipped, dir present but unwritable: FAIL naming the artifact.
  ro=$c4/shipped/readonly-art
  mkdir -p "$ro" && chmod 500 "$ro"
  ro_out=$(run_public "$c4/shipped" "$ro")
  chmod 700 "$ro"
  if [[ $ro_out == *'artifact never written'* && $ro_out == *'RESULT: FAIL'* ]]; then
    ok 'shipped script FAILS loudly when an artifact cannot be written'
  else
    bad "shipped script did not fail on an unwritable artifact dir: $ro_out"
  fi
fi

# ---------- case 5: mutant-lab fresh source ----------
# A persistent target is safe only when every copied source file receives a
# fresh mtime. The copy2 mutant preserves the fixture's mtimes, so its second
# build reuses the first build's artifact (STALE) even though open_lab
# recreated the source directory — the fresh-build guard is what turns that
# into INVALID-stale in a real harness. Each helper gets its OWN lab: a shared
# one would hand the mutant's first build an up-to-date target and prove
# nothing.
say 'case mutant-lab-fresh-build — persistent targets must rebuild fresh source'
c5=$LAB/mutant-lab
fixture=$c5/fixture
mkdir -p "$fixture/src"
cat >"$fixture/Cargo.toml" <<'TOML'
# Empty table: this lab lives under the repo's target/, and without it cargo
# walks up, finds the repo's root [workspace] and refuses the package.
[workspace]

[package]
name = "itaruby_semantic"
version = "0.0.0"
edition = "2021"

[lib]
path = "src/lib.rs"
TOML
printf 'pub fn probe() -> usize { 1 }\n' >"$fixture/src/lib.rs"
cat >"$c5/driver.py" <<'PY'
import os
import importlib.util
import subprocess
import sys
from pathlib import Path

helper_path = Path(sys.argv[1]).resolve()
spec = importlib.util.spec_from_file_location("mutant_lab_probe", helper_path)
if spec is None or spec.loader is None:
    raise SystemExit(f"cannot import {helper_path}")
module = importlib.util.module_from_spec(spec)
spec.loader.exec_module(module)
fresh_build = module.fresh_build
open_lab = module.open_lab

root = Path(sys.argv[2]).resolve()
for _ in range(2):
    with open_lab(root, "probe", files=["Cargo.toml"], trees=["src"]) as lab:
        env = os.environ.copy()
        env["CARGO_TARGET_DIR"] = str(lab.target)
        result = subprocess.run(
            ["cargo", "build", "--offline"],
            cwd=lab.src,
            env=env,
            text=True,
            stdout=subprocess.PIPE,
            stderr=subprocess.STDOUT,
            check=False,
        )
        if result.returncode != 0:
            print(result.stdout, end="")
            raise SystemExit(result.returncode)
        print("FRESH" if fresh_build(result.stdout) else "STALE")
PY
cp "$ROOT/scripts/mutant_lab.py" "$c5/helper-shipped.py"
if ! mutate "$ROOT/scripts/mutant_lab.py" "$c5/helper-mutant.py" \
      'copy_function=shutil.copy,' 'copy_function=shutil.copy2,'; then
  bad 'mutant-lab-fresh-build: mutation did not apply (INVALIDO-cmp)'
else
  ship_out=$(ITA_MUTANT_LAB="$c5/lab-shipped" python3 -B "$c5/driver.py" "$c5/helper-shipped.py" "$fixture")
  mutant_out=$(ITA_MUTANT_LAB="$c5/lab-mutant" python3 -B "$c5/driver.py" "$c5/helper-mutant.py" "$fixture")
  if [[ $ship_out == $'FRESH\nFRESH' ]]; then
    ok 'mutant-lab-fresh-build: shipped helper rebuilds both source copies'
  else
    bad "mutant-lab-fresh-build: shipped helper output was $ship_out"
  fi
  if [[ $mutant_out == $'FRESH\nSTALE' ]]; then
    ok 'mutant-lab-fresh-build: copy2 mutant reproduces stale target'
  else
    bad "mutant-lab-fresh-build: copy2 mutant output was $mutant_out"
  fi
fi

# ---------- case 6: sorbet-contracts shard cover ----------
# The sorbet-contracts family runs as N shards, and no shard proves the
# family: `--merge` does, by demanding that every mutant ran in exactly one
# shard and that every shard finished with its own five guards. A selection
# that drops a residue class, or puts one mutant in every shard, would still
# leave every shard green, so the merge is the only thing that can see it.
# The selection mutants run in `--plan` mode (the shipped selection and log
# dialect, nothing built); the guard leg feeds the real-run dialect. Each
# variant lives in its own fake root, because the harness derives ROOT from
# its own path (a copy outside scripts/ judges nothing: AGENTS.md).
say 'case sorbet-shard-cover — the merge accuses a mutant run in no shard or in two'
c6=$LAB/sorbet-shard
shard_n=4
mk_shard_root() { # DIR HARNESS
  mkdir -p "$1/scripts"
  cp "$2" "$1/scripts/sorbet-contracts-mutants.py"
  cp "$ROOT/scripts/mutant_lab.py" "$1/scripts/mutant_lab.py"
}
plan_logs() { # ROOT -> writes $ROOT/plan-<k>.txt
  local k
  for k in $(seq 1 "$shard_n"); do
    python3 -B "$1/scripts/sorbet-contracts-mutants.py" --plan --shard "$k/$shard_n" >"$1/plan-$k.txt" 2>&1
  done
}
judge() { # LOG... -> the SHIPPED merge's output
  python3 -B "$c6/shipped/scripts/sorbet-contracts-mutants.py" --merge "$@" 2>&1
}
mk_shard_root "$c6/shipped" "$ROOT/scripts/sorbet-contracts-mutants.py"
plan_logs "$c6/shipped"
out=$(judge --plan "$c6/shipped"/plan-*.txt)
if [[ $out == "PASS: $shard_n shard plans cover "* ]]; then
  ok 'sorbet-shard-cover: shipped selection covers every mutant exactly once'
else
  bad "sorbet-shard-cover: shipped selection was not accepted: $out"
fi
# The gauntlet runs 4 shards, CI 6, and SORBET_SHARDS any number, so the
# shipped selection must cover the family at every small N. N ascends, so the
# glob always holds exactly shards 1..N.
mk_shard_root "$c6/any-n" "$ROOT/scripts/sorbet-contracts-mutants.py"
uncovered=
for shard_n in {1..8}; do
  plan_logs "$c6/any-n"
  out=$(judge --plan "$c6/any-n"/plan-*.txt)
  [[ $out == "PASS: $shard_n shard plans cover "* ]] || uncovered+="N=$shard_n: $out "
done
shard_n=4
if [[ -z $uncovered ]]; then
  ok 'sorbet-shard-cover: shipped selection covers every mutant exactly once for N = 1..8'
else
  bad "sorbet-shard-cover: shipped selection was not accepted: $uncovered"
fi
# outside: shard 2 loses a mutant and an impossible shard 5/4 carries it, so
# every mutant still ran once and only the range check can see it.
moved=$(grep -m1 '^mutant ' "$c6/shipped/plan-2.txt")
held=$(grep -c '^mutant ' "$c6/shipped/plan-2.txt")
total=$(sed -n 's/^SHARD .* of \([0-9]*\) mutants$/\1/p' "$c6/shipped/plan-2.txt")
{ grep '^mutant ' "$c6/shipped/plan-2.txt" | grep -vxF -- "$moved"
  echo "SHARD 2/4 PLANNED: $((held - 1)) of $total mutants"; } >"$c6/plan-2-short.txt"
printf '%s\nSHARD 5/4 PLANNED: 1 of %s mutants\n' "$moved" "$total" >"$c6/plan-5-of-4.txt"
outside=("$c6/shipped/plan-1.txt" "$c6/plan-2-short.txt" "$c6/shipped"/plan-{3..4}.txt "$c6/plan-5-of-4.txt")
out=$(judge --plan "${outside[@]}")
if [[ $out == *'shard 5/4 is outside 1..4'* && $out != *PASS* ]]; then
  ok 'sorbet-shard-cover: a shard outside 1..N is accused'
else
  bad "sorbet-shard-cover: a shard outside 1..N was not accused: $out"
fi
if ! mutate "$ROOT/scripts/sorbet-contracts-mutants.py" "$c6/outside.py" \
      'if not 1 <= k <= n:' 'if False:'; then
  bad 'sorbet-shard-cover: outside mutation did not apply (INVALIDO-cmp)'
else
  mk_shard_root "$c6/outside" "$c6/outside.py"
  out=$(python3 -B "$c6/outside/scripts/sorbet-contracts-mutants.py" --merge --plan "${outside[@]}" 2>&1)
  if [[ $out == 'PASS: 4 shard plans cover '* ]]; then
    ok 'sorbet-shard-cover: without the range check, an impossible shard gets through'
  else
    bad "sorbet-shard-cover: outside mutant did not reproduce — this case proves nothing: $out"
  fi
fi
out=$(judge --plan "$c6/shipped"/plan-{1..3}.txt)
if [[ $out == *"FAIL shard $shard_n/$shard_n: no log"* && $out == *'ran 0 times'* ]]; then
  ok 'sorbet-shard-cover: a missing shard log is accused, with the mutants it held'
else
  bad "sorbet-shard-cover: a missing shard log was not accused: $out"
fi
# drop: residue 0 lands in no shard (shard k takes residue k, and k never equals 0 mod n)
if ! mutate "$ROOT/scripts/sorbet-contracts-mutants.py" "$c6/drop.py" \
      'i % n == k - 1]' 'i % n == k]'; then
  bad 'sorbet-shard-cover: drop mutation did not apply (INVALIDO-cmp)'
else
  mk_shard_root "$c6/drop" "$c6/drop.py"
  plan_logs "$c6/drop"
  out=$(judge --plan "$c6/drop"/plan-*.txt)
  if [[ $out == *'FAIL mutant 0 '*' ran 0 times, expected exactly once'* && $out != *' ran 2 times'* ]]; then
    ok 'sorbet-shard-cover: drop mutant accused (a mutant left out of every shard)'
  else
    bad "sorbet-shard-cover: drop mutant was not accused as a missing mutant: $out"
  fi
fi
# twice: residue 0 lands in every shard
if ! mutate "$ROOT/scripts/sorbet-contracts-mutants.py" "$c6/twice.py" \
      'i % n == k - 1]' 'i % n in (k - 1, 0)]'; then
  bad 'sorbet-shard-cover: twice mutation did not apply (INVALIDO-cmp)'
else
  mk_shard_root "$c6/twice" "$c6/twice.py"
  plan_logs "$c6/twice"
  out=$(judge --plan "$c6/twice"/plan-*.txt)
  if [[ $out == *"FAIL mutant 0 "*" ran $shard_n times, expected exactly once"* && $out != *' ran 0 times'* ]]; then
    ok 'sorbet-shard-cover: twice mutant accused (one mutant run in every shard)'
  else
    bad "sorbet-shard-cover: twice mutant was not accused as a repeated mutant: $out"
  fi
fi
# The real-run dialect: a shard log carrying every CAUGHT line but missing
# one guard is not a green shard. The shipped plans are rewritten into what a
# green shard prints, so the positive side proves the dialect the gauntlet
# and CI feed the merge, and the negative side drops one guard line.
python3 -B - "$c6/shipped" "$shard_n" <<'PY'
import re, sys
from pathlib import Path
root, n = Path(sys.argv[1]), int(sys.argv[2])
for k in range(1, n + 1):
    plan = (root / f"plan-{k}.txt").read_text()
    lines = ["positive control: PASS", "no-op guard: INVALID-cmp", "compiler guard: INVALID-build", "alone control: PASS"]
    for index, label in re.findall(r"^mutant (\d+) (.*): PLANNED$", plan, re.M):
        lines += [f"mutant {index} {label}: CAUGHT", f"named-check guard: {label}: WRONG-check"]
    lines.append("restored positive control: PASS")
    count, total = re.search(r"^SHARD \d+/\d+ PLANNED: (\d+) of (\d+) ", plan, re.M).groups()
    lines.append(f"SHARD {k}/{n} PASS: {count} of {total} sorbet contract mutants and all five evidence guards")
    (root / f"run-{k}.txt").write_text("\n".join(lines) + "\n")
PY
out=$(judge "$c6/shipped"/run-*.txt)
if [[ $out == PASS:*'each exactly once, and all five evidence guards in every shard' ]]; then
  ok 'sorbet-shard-cover: green shard logs merge into the family verdict'
else
  bad "sorbet-shard-cover: green shard logs were not accepted: $out"
fi
grep -vx 'restored positive control: PASS' "$c6/shipped/run-2.txt" >"$c6/run-2-unguarded.txt"
out=$(judge "$c6/shipped"/run-1.txt "$c6/run-2-unguarded.txt" "$c6/shipped"/run-{3..4}.txt)
if [[ $out == *"guard 'restored positive control' did not report PASS"* && $out != *'expected exactly once'* ]]; then
  ok 'sorbet-shard-cover: a shard missing one guard is accused'
else
  bad "sorbet-shard-cover: a shard missing one guard was not accused: $out"
fi

# ---------- case 6b: sorbet-contracts named test first ----------
# A mutant runs only its named test, and the whole suites only when that test
# does not fail. Two decisions carry the verdict, and each is removed here:
# the fallback (without it a wrong test failing reads as BLIND), and the alone
# control (without it a test that is red alone on SHIPPED source makes every
# mutant naming it look CAUGHT). A fake cargo speaks the libtest dialect, so
# nothing builds; MODE says how the pretended suite behaves on a mutant.
say 'case sorbet-named-first — the named test alone decides CAUGHT, and never lies about it'
c6b=$LAB/sorbet-named
mkdir -p "$c6b/fakebin"
cat >"$c6b/fakebin/cargo" <<'SH'
#!/usr/bin/env bash
src=crates/itaruby_semantic/src/check.rs
if [[ " $* " == *' --no-run '* ]]; then
  echo '   Compiling itaruby_semantic v0.0.0'
  if grep -q '^not valid Rust;$' "$src"; then exit 101; fi
  exit 0
fi
names=(); seen=0
for a in "$@"; do
  if (( seen )); then names+=("$a"); fi
  if [[ $a == --exact ]]; then seen=1; fi
done
if (( seen )); then echo named >>"$RUNS"; else echo full >>"$RUNS"; fi
mutated=0; cmp -s original-check.rs "$src" || mutated=1
say_all() { local n; for n in "${names[@]}"; do echo "test $n ... $1"; done; }
case $MODE:$seen:$mutated in
  caught:1:1 | red-alone:1:*) say_all FAILED; exit 101 ;;
  wrong:0:1) echo 'test some_other_test ... FAILED'; exit 101 ;;
  *) if (( seen )); then say_all ok; fi; exit 0 ;;
esac
SH
chmod +x "$c6b/fakebin/cargo"
mk_named_root() { # DIR HARNESS
  mk_shard_root "$1" "$2"
  cp "$ROOT"/{Cargo.toml,Cargo.lock,rust-toolchain.toml} "$1/"
  cp "$ROOT/scripts/gen-activerecord-inventory.rs" "$1/scripts/"
  mkdir -p "$1/crates/itaruby_semantic"
  cp -R "$ROOT/crates/itaruby_semantic/src" "$1/crates/itaruby_semantic/src"
}
named_run() { # DIR MODE -> transcript; the runs it asked for land in DIR/MODE.runs
  : >"$1/$2.runs"
  MODE=$2 RUNS=$1/$2.runs ITA_MUTANT_LAB=$1/lab PATH="$c6b/fakebin:$PATH" \
    python3 -B "$1/scripts/sorbet-contracts-mutants.py" --only 'open owner governs its sig' 2>&1
}
mk_named_root "$c6b/shipped" "$ROOT/scripts/sorbet-contracts-mutants.py"
out=$(named_run "$c6b/shipped" caught)
if [[ $out == *'mutant 0 open owner governs its sig: CAUGHT'* && $out == *'PARTIAL: 1 of '* \
      && $(grep -c full "$c6b/shipped/caught.runs") == 2 ]]; then
  ok 'sorbet-named-first: a caught mutant runs its named test only (whole suites: the two controls)'
else
  bad "sorbet-named-first: caught mutant, whole-suite runs $(grep -c full "$c6b/shipped/caught.runs"): $out"
fi
out=$(named_run "$c6b/shipped" blind)
if [[ $out == *'mutant 0 open owner governs its sig: BLIND'* && $out != *PARTIAL* ]]; then
  ok 'sorbet-named-first: a mutant nothing catches is BLIND'
else
  bad "sorbet-named-first: a mutant nothing catches was not BLIND: $out"
fi
out=$(named_run "$c6b/shipped" wrong)
if [[ $out == *'mutant 0 open owner governs its sig: WRONG-check'* && $out != *PARTIAL* ]]; then
  ok 'sorbet-named-first: a mutant only another test catches is WRONG-check'
else
  bad "sorbet-named-first: a mutant only another test catches was not WRONG-check: $out"
fi
out=$(named_run "$c6b/shipped" red-alone)
if [[ $out == *'alone control (open_source_keeps_'*': RED-alone'* && $out != *CAUGHT* ]]; then
  ok 'sorbet-named-first: a named test that is red alone on shipped source is accused'
else
  bad "sorbet-named-first: a named test red alone was not accused: $out"
fi
if ! mutate "$ROOT/scripts/sorbet-contracts-mutants.py" "$c6b/no-fallback.py" \
      '            tested = run_tests(copy)' '            pass'; then
  bad 'sorbet-named-first: no-fallback mutation did not apply (INVALIDO-cmp)'
else
  mk_named_root "$c6b/no-fallback" "$c6b/no-fallback.py"
  out=$(named_run "$c6b/no-fallback" wrong)
  if [[ $out == *'mutant 0 open owner governs its sig: BLIND'* ]]; then
    ok 'sorbet-named-first: without the fallback, a wrong check reads as BLIND'
  else
    bad "sorbet-named-first: no-fallback mutant did not reproduce — this case proves nothing: $out"
  fi
fi
if ! mutate "$ROOT/scripts/sorbet-contracts-mutants.py" "$c6b/no-alone.py" \
      'if not passes_alone(copy, names):' 'if False:'; then
  bad 'sorbet-named-first: no-alone mutation did not apply (INVALIDO-cmp)'
else
  mk_named_root "$c6b/no-alone" "$c6b/no-alone.py"
  out=$(named_run "$c6b/no-alone" red-alone)
  if [[ $out == *'mutant 0 open owner governs its sig: CAUGHT'* ]]; then
    ok 'sorbet-named-first: without the alone control, a false CAUGHT gets through'
  else
    bad "sorbet-named-first: no-alone mutant did not reproduce — this case proves nothing: $out"
  fi
fi

# ---------- case 7: mutant-anchors harness detector ----------
# Measured 2026-12-21: the guard ran `pgrep -f -- -mutants.sh`, whose bare
# `.` is a regex wildcard, so an agent whose argv named the brief
# `...-sorbet-mutants-shard.md` read as a running harness and gate c1 was red
# for every other lane while that one stayed open. pgrep is machine-wide, so
# each leg judges by its OWN decoy's pid, never by REFUSED alone: a real
# harness elsewhere on the host must not turn the silent leg red.
say 'case anchors-harness-detector — a real harness refuses, a look-alike argv does not'
c7=$LAB/anchors-detector
mkdir -p "$c7/shipped/scripts" "$c7/mutant/scripts"
cp "$ROOT/scripts/mutant-anchors" "$c7/shipped/scripts/mutant-anchors"
if ! mutate "$ROOT/scripts/mutant-anchors" "$c7/mutant/scripts/mutant-anchors" \
      "r'-mutants\\.sh'" "'-mutants.sh'"; then
  bad 'anchors-harness-detector: mutation did not apply (INVALIDO-cmp)'
else
  decoy() { python3 -c 'import time; time.sleep(60)' "$1" >/dev/null 2>&1 & echo $!; }
  shard=$(decoy "$c7/decoy-sorbet-mutants-shard.md")
  harness=$(decoy "$c7/decoy-x-mutants.sh")
  sleep 1
  refused_pids() { python3 -B "$1/scripts/mutant-anchors" 2>&1 | grep '^REFUSED'; }
  ship_out=$(refused_pids "$c7/shipped")
  mutant_out=$(refused_pids "$c7/mutant")
  kill "$shard" "$harness" 2>/dev/null; wait "$shard" "$harness" 2>/dev/null
  if [[ $ship_out == *"'$harness'"* ]]; then
    ok 'anchors-harness-detector: shipped guard refuses on a running *-mutants.sh'
  else
    bad "anchors-harness-detector: shipped guard missed the harness decoy $harness: $ship_out"
  fi
  if [[ $ship_out != *"'$shard'"* ]]; then
    ok 'anchors-harness-detector: shipped guard ignores a *-mutants-shard argv'
  else
    bad "anchors-harness-detector: shipped guard refused on the look-alike decoy $shard: $ship_out"
  fi
  if [[ $mutant_out == *"'$shard'"* ]]; then
    ok 'anchors-harness-detector: unescaped mutant reproduces the look-alike refusal'
  else
    bad "anchors-harness-detector: mutant did NOT refuse on $shard — this case proves nothing: $mutant_out"
  fi
fi

say 'summary'
if (( failed )); then echo "RESULT: FAIL (lab kept at $LAB)"; exit 1; fi
echo "RESULT: PASS (lab kept at $LAB)"
