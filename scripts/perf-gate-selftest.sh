#!/usr/bin/env bash
# Two-sided proof of scripts/perf-gate.sh's column selection, offline: no
# cargo, no criterion run. Each case copies the gate into a lab with a fake
# criterion estimate (5000 ns) and a one-row baseline, and runs it with
# `--no-run`.
#
# Silence side: every case behaves as its name says. Accusation side: each
# column guard removed as a mutant, and the case named for it must flip,
# while m1-match still passes under that mutant (a mutation that breaks the
# happy path proves nothing). A needle that matches nothing is INVALIDO.
set -uo pipefail

cd "$(dirname "$0")/.." || exit 1
ROOT=$PWD
GATE=$ROOT/scripts/perf-gate.sh
LAB=${PERF_GATE_LAB:-$HOME/Sites/temp-files/perf-gate-selftest-$(date +%Y%m%d-%H%M%S)}
case $LAB in
  /*) ;;
  *) printf 'FAIL PERF_GATE_LAB must be an ABSOLUTE path, got %q\n' "$LAB" >&2; exit 1 ;;
esac
case $LAB in
  "$ROOT"|"$ROOT"/|"$HOME"|/) printf 'FAIL PERF_GATE_LAB refuses %q as a scratch lab\n' "$LAB" >&2; exit 1 ;;
esac

failed=0
ok()  { printf 'PASS %s\n' "$1"; }
bad() { printf 'FAIL %s\n' "$1"; failed=1; }
# The lab is wiped on every run, so only a directory this selftest made (it
# carries the marker) or a fresh path may be one: `PERF_GATE_LAB=/tmp` is refused.
MARK=.perf-gate-selftest-lab
if [[ -e $LAB && ! -f $LAB/$MARK ]]; then
  printf 'FAIL PERF_GATE_LAB %q exists and is not a perf-gate-selftest lab\n' "$LAB" >&2
  exit 1
fi
rm -rf "$LAB"
mkdir -p "$LAB" || exit 1
: >"$LAB/$MARK"
# The gate asks `sysctl` for the CPU; this one answers $LAB_CPU_BRAND. Every
# run also exports ITA_CPU_BRAND="Apple M1 Pro" as bait: an environment
# override that came back would turn m1-wrong-cpu green.
FAKEBIN=$LAB/fakebin
mkdir -p "$FAKEBIN"
printf '#!/bin/sh\nprintf "%%s\\n" "$LAB_CPU_BRAND"\n' >"$FAKEBIN/sysctl"
chmod +x "$FAKEBIN/sysctl"

# name|column|cpu brand|baseline row|transcript needle|rc
cases=(
  'dev-reads-dev|dev|Apple M5|check/a 1 9999 1|perf gate: PASS|0'
  # Every column clears 5000 here, so m1-match is the happy path under any
  # mutant; which column is read is m1-over's job, not this case's.
  'm1-match|m1|Apple M1 Pro|check/a 9999 9999 9999|perf gate: PASS|0'
  'm1-over|m1|Apple M1 Pro|check/a 9999 9999 1|OVER CEILING|1'
  'm1-unmeasured|m1|Apple M1 Pro|check/a 9999 9999|has no m1 ceiling measured|1'
  'm1-wrong-cpu|m1|Apple M5|check/a 1 1 9999|measured on Apple M1 Pro; this machine is Apple M5|1'
)

run_case() { # GATE_SRC NAME -> transcript; rc in $LAB/last-rc
  local src=$1 want=$2 entry name col brand row needle rc dir
  for entry in "${cases[@]}"; do
    IFS='|' read -r name col brand row needle rc <<<"$entry"
    [[ $name == "$want" ]] && break
  done
  dir=$LAB/$(basename "$src")-$name
  mkdir -p "$dir/scripts" "$dir/target/criterion/check/a/new"
  cp "$src" "$dir/scripts/perf-gate.sh"
  printf '%s\n' "$row" >"$dir/scripts/perf-baseline.txt"
  printf '{"median":{"point_estimate":5000}}\n' >"$dir/target/criterion/check/a/new/estimates.json"
  ( cd "$dir" && env PATH="$FAKEBIN:$PATH" LAB_CPU_BRAND="$brand" ITA_CPU_BRAND="Apple M1 Pro" \
      PERF_COLUMN="$col" bash scripts/perf-gate.sh --no-run 2>&1 )
  echo $? >"$LAB/last-rc"
}

holds() { # NAME TRANSCRIPT RC
  local entry name col brand row needle rc
  for entry in "${cases[@]}"; do
    IFS='|' read -r name col brand row needle rc <<<"$entry"
    [[ $name == "$1" ]] && break
  done
  [[ $2 == *"$needle"* ]] && [[ $3 == "$rc" ]]
}

for entry in "${cases[@]}"; do
  name=${entry%%|*}
  t=$(run_case "$GATE" "$name"); RC=$(cat "$LAB/last-rc")
  if holds "$name" "$t" "$RC"; then ok "case $name (rc=$RC)"; else bad "case $name (rc=$RC): $t"; fi
done

# name|case that must flip|literal needle|literal replacement
mutants=(
  'm1_reads_dev_column|m1-over|"m1": 3}|"m1": 2}'
  'm1_borrows_dev_ceiling|m1-unmeasured|parts[col] if col < len(parts) else None|parts[col] if col < len(parts) else parts[2]'
  'm1_runs_on_any_cpu|m1-wrong-cpu|if [ "$have" != "Apple M1 Pro" ]; then|if false; then'
  'm1_env_override|m1-wrong-cpu|have=$(sysctl -n machdep.cpu.brand_string 2>/dev/null; true)|have=${ITA_CPU_BRAND:-$(sysctl -n machdep.cpu.brand_string 2>/dev/null; true)}'
)
for entry in "${mutants[@]}"; do
  IFS='|' read -r mname mcase needle repl <<<"$entry"
  msrc=$LAB/$mname.perf-gate.sh
  python3 - "$GATE" "$msrc" "$needle" "$repl" <<'PY'
import pathlib, sys
src = pathlib.Path(sys.argv[1]).read_text()
out = src.replace(sys.argv[3], sys.argv[4])
pathlib.Path(sys.argv[2]).write_text(out)
PY
  if cmp -s "$GATE" "$msrc"; then bad "INVALIDO-cmp: mutant $mname changed no bytes"; continue; fi
  bash -n "$msrc" || { bad "INVALIDO-parse: mutant $mname does not parse"; continue; }
  t=$(run_case "$msrc" "$mcase"); RC=$(cat "$LAB/last-rc")
  if [[ $t != *"perf gate: PASS"* || $RC != 0 ]]; then
    bad "mutant $mname did NOT reproduce the named defect in $mcase (rc=$RC)"; continue
  fi
  tg=$(run_case "$msrc" m1-match); RC=$(cat "$LAB/last-rc")
  if holds m1-match "$tg" "$RC"; then
    ok "mutant $mname accused by case $mcase (m1-match still PASS)"
  else
    bad "mutant $mname breaks m1-match too: broken mutation, not a demonstration"
  fi
done

printf 'RESULT: %s\n' "$([[ $failed == 0 ]] && echo PASS || echo FAIL)"
exit "$failed"
