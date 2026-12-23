#!/usr/bin/env bash
# Run the Sorbet-parity matrix against one `ita` binary and judge it against
# scripts/sorbet-parity/expected.json. Exit: 0 match, 1 worse, 2 better only
# (re-record with `--record`), 64 usage/setup.
#
#   ITA_BIN=/path/to/ita scripts/sorbet-parity/run.sh [--record]
#
# ITA_BIN is required on purpose: evidence proves the binary it ran, and the
# machine that edits this tree builds nowhere (AGENTS.md "Build host"), so the
# caller names the binary it built and checked. The MRI leg loads
# sorbet-runtime 0.6.13437 (pin_runtime.rb); point GEM_PATH at a gem dir that
# holds it, or install it where PARITY_GEMS (default target/sorbet-parity/gems)
# points: `gem install --install-dir target/sorbet-parity/gems
# sorbet-runtime -v 0.6.13437`.
set -euo pipefail
cd "$(dirname "$0")/../.."
[ -n "${ITA_BIN:-}" ] || { echo "set ITA_BIN to the ita binary under test" >&2; exit 64; }
[ -x "$ITA_BIN" ] || { echo "ITA_BIN=$ITA_BIN is not executable" >&2; exit 64; }
export PARITY_OUT=${PARITY_OUT:-$PWD/target/sorbet-parity}
mkdir -p "$PARITY_OUT"
PARITY_GEMS=${PARITY_GEMS:-$PWD/target/sorbet-parity/gems}
if [ -d "$PARITY_GEMS" ]; then
  export GEM_PATH="$PARITY_GEMS:$(gem env gempath)"
fi
ruby -r./scripts/sorbet-parity/pin_runtime.rb -e 'require "sorbet-runtime"' \
  || { echo "sorbet-runtime 0.6.13437 is not loadable (see header)" >&2; exit 64; }
python3 scripts/sorbet-parity/harness.py >"$PARITY_OUT/harness.log" 2>&1
python3 scripts/sorbet-parity/check.py --results "$PARITY_OUT/results.json" "$@"
