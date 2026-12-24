# Self-improvement agent

One round takes one item of `queue.txt` from start to end with the Claude
Agent SDK (`round.py`). The model fixes and proves the item in the round's
own clone (`/Users/Shared/itaruby-agent/worktree`). Everything that can
loosen the bar or publish is done by the orchestrator, outside the model:

| Lock | Where it lives | Proof |
|---|---|---|
| Code the model wrote runs only through `sandbox.run`: its shell (the SDK's Bash is disallowed), and the build and the public gate. It runs as the shell user `itaagent` (`sudo -n -u`), a separate macOS account, so it cannot read the environment of the owner's processes; its leftover processes are killed after every command | `sandbox.argv`, `sandbox.reap`; `round.main` refuses to start unless `sandbox.preflight` proves the user, the environment, the network, the home, `.git` and the reaping against the real system | `run-defaults-to-shell-user`, `round-refuses-without-shell-user`, `preflight-refuses-*`, `probe-catches-same-user`; `dedicated-preflight` where the user exists |
| Each command runs under Seatbelt: no network; writes only in its root and temp dir (symlinks included), never in `<root>/.git`; no reads under the owner's home except the toolchains and the public corpora in `sandbox.READ_ALLOW` (metadata stays readable for path lookups); an allowlisted environment without the Magpie token, `HOME` in the temp dir and a `CARGO_HOME` that links only the owner's registry; output kept bounded while it is read | `sandbox.profile`, `sandbox.bash_env`, `sandbox._Bounded` | `sandbox-*` (against the real `sandbox-exec`), `bash-env-*` |
| The bar is never edited (policy, ratchet, locks, `.github/`, `.cargo/`, attributes, ceilings, every gate script and input the gauntlet names, the judge, this directory, the closing section of `AGENTS.md`) | `policy.DENIED` / `closing_section`, in the PreToolUse hook and again on the real diff | `hook-denies-*`, `diff-refuses-*`, `gauntlet-inputs-all-guarded` |
| SDK file tools keep reads and writes in the clone, by real path; git's own files and any other SDK tool are refused (the shell's limits are the two rows above) | `policy.judge_tool` with `os.path.realpath` | `hook-denies-symlink-escape`, `hook-denies-read-outside`, `hook-denies-git-dir-write`, `hook-denies-unknown-tool` |
| Fixtures, tests and mutants only grow; no test is switched off (`#[ignore]`, `#[cfg]`, `should_panic`) | `policy.APPEND_ONLY`, `IGNORE_ADDED` | `hook-denies-fixture-*`, `diff-refuses-fixture-line-deleted`, `diff-refuses-test-*` |
| The diff is read as git stores it: NUL-separated names, no external driver or textconv, no symlink added, retargeted or removed, no type change, no ignored file left outside `target/`, no path name unsafe for the PR text | `round.round_diff`, `policy.parse_name_status_z`, `policy.hunk_lines`, `policy.unsafe_path`, `round.ignored_outside_target` | `names-z-keeps-odd-path`, `diff-ignores-external-driver`, `diff-refuses-symlink*`, `diff-refuses-unsafe-path`, `round-refuses-ignored-files` |
| A public baseline only shrinks; `new` != 0 ends the round. The gate builds and runs in a copy of the round's tree the model cannot write (`round.GATE_SRC`), as the shell user, in the sandbox, writing only in that copy's `target/`, which starts empty each round | `policy.SHRINK_ONLY`, `round.stage_copy`, `round.public_gate` (m1 column), `sandbox.profile` (`writes`) | `diff-refuses-baseline-growth`, `public-gate-runs-on-copy`, `public-gate-target-fresh`, `public-gate-writes-only-target`, `sandbox-writes-narrowed` |
| Two edits of the bar are the orchestrator's, made only after the model's diff passed its locks (round 1, 2026-12-24, was refused for making them itself): a harness whose appended mutants name a test in a suite it does not run gets `--test <suite>` appended to its one `cargo test` line and nothing else; a name defined in two unrun suites refuses the round | `bar_steps.suites_to_add`, `bar_steps.suite_edit_violations`, `round.register_suites` | `suite-*`, `round-checks-its-own-suite-edit`, `harness-line-still-locked` |
| The parity matrix runs in the gate copy, as the shell user, against the binary the gate built, and the trusted `check.py` judges it: MATCH keeps `expected.json`, WORSE refuses the round (a lost bug-side diagnostic too, even a false positive: a person records that one), BETTER re-records it without `--accept-unproved`, and only when the new record differs in itaruby's legs alone, by proven bug-side gains and ok-side removals, and then judges MATCH; otherwise the old record is put back | `round.parity`, `round.judge_parity`, `bar_steps.record_violations`; `policy.ORCHESTRATOR_RECORDS` for the merge guard | `parity-*`, `record-*`, `merge-accepts-parity-record`, `hook-denies-parity-record` |
| Pushes go to a fresh `agent/<item>-<date>-<time>` branch, never `main`; the clone never overlaps the trusted checkout and lives outside the owner's home, in a private directory nobody else made | `round.branch_name`, `round.push_ref`, `round.worktree_ok`, `round.own_root` | `push-refuses-*`, `branch-unique-per-round`, `worktree-*` |
| The commit and the PR text are the orchestrator's (item id, changed paths and its own edits of the bar, refused when a name could break the text); the model's summary stays in the local ledger | `round.commit_text` | `commit-text-refuses-unsafe-path` |
| The round stops before the seal and opens a draft PR: the closing gates build and run the model's code, and they still run as the owner, on the network, with the judge's key in their environment | `round.SEAL_IN_ROUND = False` | `seal-off-until-gates-sandboxed` |
| The merge needs `main`'s protection to enforce strict required checks covering every check run and status context on the head, resolved conversations and no admin bypass; then all checks green on every page, no open thread on every page, no denied file but the seal and the parity record, pinned to the sealed sha | `merge_guard.protection_refusals`, `merge_guard.refusals`, `merge_guard.all_pages`; `round.MERGE_ALLOWED = False` until the seal runs sandboxed | `merge-*` |
| The judge never sees an inherited `TYPESAFE_*` | `stops.judge_env`, used by `round.seal` | `judge-env-*`, `seal-runs-with-judge-env` |
| One round at a time; a person sealing in the gate box wins | `round.take_lock`, `round.gate_box_busy` | `lock-is-exclusive` |
| Stops by itself: stop file, two rounds without a merge, daily budget (a round with no recorded cost counts as the US$20 cap), Magpie quota; at most 2 rounds a day | `stops.decide`; a stop writes `STOP` and only the owner deleting it resumes | `stop-*`, `skip-daily-cap` |

`max_turns` (150) and `max_budget_usd` (US$20 a round) are always set; the
SDK leaves both off by default.

The parity run's itaruby legs come from the binary under test, as every gate's
do: a binary written to lie about its own output is caught only by the owner
reading the diff before the seal. MRI's and Sorbet's legs are compared with
the record and may never move. sorbet-static and sorbet-runtime 0.6.13437 are
installed once by the orchestrator into `<agent root>/parity-gems` (the
sandbox has no network) and copied into the gate copy each round.

```sh
python3 scripts/agent/selftest.py              # every check + mutant, offline, macOS
python3 scripts/agent/selftest.py --dedicated  # the shell user's preflight alone
python3 scripts/agent/round.py --summary
```

`selftest.py` proves the code that holds each lock, both sides, and removes
each lock as a mutant; exactly the checks named for a mutant must fail. The
full run ends with how many checks and mutants it ran and whether the shell
user was proved on that host. The live hook and the sandbox tool through the
SDK are proved only by the supervised first round, which this README does not
claim yet.

## Why a separate user

Measured 2026-12-23 on macOS 27: any process can read the exec-time
environment of any other process of the same user that is not an Apple
platform binary (`sysctl` `KERN_PROCARGS2`), and Seatbelt cannot stop it
(`process-info*` denied for every target, and `sysctl-read` denied on
`kern.procargs*`, both leave it readable). Across users the call fails with
EINVAL. So only another user keeps the owner's tokens (the orchestrator's,
the agent CLI's, every service the owner runs) out of reach of a program the
model writes. `preflight` plants a process with a marker in its environment,
checks that the owner can read it (the control), and requires the shell user
to fail.

Inside the sandbox, files outside the owner's home stay readable where their
Unix permissions let `itaagent` read them (system files, the Nix store).

## Setting up the shell user (once per machine, by the owner)

- A hidden account `itaagent` with its own primary group, not `staff` (the
  owner's home is `750` for `staff`), shell `/usr/bin/false`, no password.
- `/etc/sudoers.d/itaruby-agent`: `<owner> ALL=(itaagent) NOPASSWD: /usr/bin/sandbox-exec`.
  Only that user, only that command; every command it runs is under a
  Seatbelt profile.
- Traversal for `itaagent` into the owner's home and `~/.local`, so the
  toolchains and the corpora in `READ_ALLOW` resolve; Seatbelt still refuses
  everything else in the home:
  `chmod +a "itaagent allow search" "$HOME" "$HOME/.local"`.
- Proof: `python3 scripts/agent/selftest.py --dedicated` prints
  `PASS dedicated-preflight`.

State lives in `~/.local/share/itaruby/agent/` (`rounds.jsonl`, one line per
round; `STOP`); the clone, the gate copy and the temp dirs in
`/Users/Shared/itaruby-agent/` (`ITA_AGENT_ROOT`). Run it from the m1 main
checkout at `origin/main`, under `ops exec <agent magpie key>`, with
`~/.cache/itaruby/closing-env.sh` sourced. It is not scheduled yet: the
LaunchAgent lives in `dotfiles-2026`.
