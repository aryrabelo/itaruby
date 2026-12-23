# Sorbet-parity matrix

Each probe in `probes_def.py` is a pair of tiny Sorbet projects. `bug` holds
the incorrect use of one feature (a wrong argument, a typo, a broken
contract) and `ok` the correct use. Sorbet's verdict is recorded on its own:
on 12 `bug` variants Sorbet is silent, and it reports on 10 `ok`
variants. The `_s` variants strip the sigs, `#:` comments, `T.let`-style
wrappers and RBIs, so they show what inference alone finds.

`harness.py` runs, on every variant, MRI with sorbet-runtime 0.6.13437
(`pin_runtime.rb`) and `ita check` with the Gemfile (`ita`) and without it
(`ita_cw`, closed world). Sorbet 0.6.13437 runs on the unsuffixed variants
only. Every command's exit status is recorded.

`check.py` compares a run with `expected.json` and names each rule that
fires (the full list is in its header):
- A command that does not answer is a `tool-failure`, never a clean run: an
  exit outside Sorbet {0, 100} or MRI and ita {0, 1}, a timeout, or no
  recorded status. Sorbet's output must carry srb.help codes; every line ita
  writes to stdout must be a diagnostic, and ita must exit 1 exactly when one
  is an error (its stderr notes are kept, not judged). MRI's verdict is its
  exit status alone: its output is kept for a person to read, not judged.
- MRI is the runtime truth. Every `ok`/`ok_s` variant must run clean. Every
  `bug`/`bug_s` variant raises, or runs clean, exactly as recorded.
- A new diagnostic on an `ok` variant is red, and so is a lost diagnostic on
  a `bug` variant.
- A new diagnostic on a `bug` variant is a gain (exit 2) only when MRI
  proves that variant raises. MRI running a `bug` clean only says the runtime
  did not catch it: an RBS `#:` contract is never checked at runtime, and a
  sig on a method nobody calls never fires. A diagnostic there is
  `unproved-gain` until a person reads the code and records it with
  `--accept-unproved <probe>`.

`--record` writes `expected.json`. It accepts gains and new probes and
refuses everything else that is red, so a recording never blesses a
regression or a moved ground truth. To change a probe, edit its definition
and delete its entry from `expected.json` in the same change, then record.
To remove one, delete its definition in `probes_def.py`, its row in
`gen_matrix.py` and its entry in `expected.json`: an entry deleted alone
comes back as a new probe on the next `--record`.

```sh
ITA_BIN=/path/to/built/ita scripts/sorbet-parity/run.sh            # judge
ITA_BIN=/path/to/built/ita scripts/sorbet-parity/run.sh --record   # accept a gain
python3 scripts/sorbet-parity/selftest.py                          # prove check.py, offline
```

`ita` is built on the build host (`AGENTS.md`, "Build host"). Copy that
binary back and name it in `ITA_BIN`. Sorbet comes from mise's Ruby 3.4.2
(`SORBET_BIN` overrides it). The harness drops `NOPE_Q` from the
environment of every command, because the flow probes branch on it.

Two-sided proof:
- `selftest.py` has 38 cases: the unchanged run matches, 26 synthetic
  mutants are each accused by their named rule, 10 record cases are refused
  (file untouched) or written (file equal to the run's digest), and
  `--accept-unproved` without `--record` is a usage error.
- End to end (2026-12-23), against the real matrix:
  - an `ita` wrapper planting one E0101 on `sig_param_literal/ok` turns
    `run.sh` red with `WORSE new-fp`;
  - one that exits 101 on that probe, one that writes a non-diagnostic line
    to stdout, and one that exits 1 with only an error on stderr each turn it
    red with `WORSE tool-failure`;
  - two runs of the real binary match each other and `expected.json` (244
    probes).

`gen_matrix.py` holds the hand classification per row (PARITY, HARMFUL, ...).
Every recorded probe must have a row, or it fails. Its counts do not follow
a new run by themselves; a row moved by a run is reclassified by hand in the
same change.

The matrix state and the open work queue live in issue
aryrabelo/itaruby#5. This directory holds only the instrument and its
recorded outcome.
