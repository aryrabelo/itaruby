# Sorbet-parity matrix

Each probe in `probes_def.py` is a pair of tiny Sorbet projects. In `bug`,
Sorbet reports an error. In `ok`, the same feature is used correctly. The
`_s` variants strip the sigs, `#:` comments, `T.let`-style wrappers and RBIs,
so they show what inference alone finds. `harness.py` runs three things on
every variant: Sorbet 0.6.13437 (static), MRI with sorbet-runtime 0.6.13437
(`pin_runtime.rb`), and `ita check` both with the Gemfile (`ita`) and without
it (`ita_cw`, closed world).

`check.py` compares a run with `expected.json` and names each rule that
fires. MRI is the truth. Every `ok` probe must run clean. Every `bug` probe
must raise, or run clean, exactly as recorded. A `bug` probe that runs clean
is a RUNTIME-GAP row: invariant #1 forbids accusing it. A new diagnostic on
an `ok` variant is red, and so is a lost diagnostic on a `bug` variant. A
gain is exit 2: re-record it in the same change.

```sh
ITA_BIN=/path/to/built/ita scripts/sorbet-parity/run.sh            # judge
ITA_BIN=/path/to/built/ita scripts/sorbet-parity/run.sh --record   # accept a gain
python3 scripts/sorbet-parity/selftest.py                          # prove check.py, offline
```

`ita` is built on the build host (`AGENTS.md`, "Build host"). Copy that
binary back and name it in `ITA_BIN`. Sorbet comes from mise's Ruby 3.4.2
(`SORBET_BIN` overrides it). An expectation is never recorded over an `ok`
probe that MRI fails.

Two-sided proof:
- `selftest.py` covers 12 synthetic mutants. Each one is accused by its named
  rule, and the unchanged run matches.
- End to end, an `ita` wrapper planting one E0101 on `sig_param_literal/ok`
  turns `run.sh` red with `WORSE new-fp` (measured 2026-12-22).
- Two runs of the real binary at `5df94d0` matched byte for byte (244
  probes).

`gen_matrix.py` holds the hand classification per row (PARITY, HARMFUL, ...)
as of 2026-10-20. Its counts do not follow a new run by themselves; a row
moved by a run is reclassified by hand in the same change.

The matrix state and the open work queue live in issue
aryrabelo/itaruby#5. This directory holds only the instrument and its
recorded outcome.
