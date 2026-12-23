# Self-improvement agent

One round takes one item of `queue.txt` from start to end with the Claude
Agent SDK (`round.py`). The model fixes and proves the item in its own
worktree (`~/.cache/itaruby/agent/worktree`). Everything that can loosen the
bar or publish is done by the orchestrator, outside the model:

| Lock | Where it lives | Proof |
|---|---|---|
| The model's shell is `sandbox.run`, not the SDK's Bash: no network, no writes outside the worktree and its temp dir (symlinks included), no credential stores, an allowlisted environment without the Magpie token | `sandbox.profile`, `sandbox.bash_env`; the built-in Bash is disallowed | `sandbox-*` (against the real `sandbox-exec`), `bash-env-is-allowlist` |
| The bar is never edited (policy, ratchet, locks, `.github/`, `.cargo/`, attributes, ceilings, every gate script and input the gauntlet names, the judge, this directory, the closing section of `AGENTS.md`) | `policy.DENIED` / `closing_section`, in the PreToolUse hook and again on the real diff | `hook-denies-*`, `diff-refuses-*`, `gauntlet-inputs-all-guarded` |
| Reads and writes stay in the worktree, by real path; git's own files and any other tool are refused | `policy.judge_tool` with `os.path.realpath` | `hook-denies-symlink-escape`, `hook-denies-read-outside`, `hook-denies-git-dir-write`, `hook-denies-unknown-tool` |
| Fixtures, tests and mutants only grow; no test is switched off (`#[ignore]`, `#[cfg]`, `should_panic`) | `policy.APPEND_ONLY`, `IGNORE_ADDED` | `hook-denies-fixture-*`, `diff-refuses-fixture-line-deleted`, `diff-refuses-test-*` |
| The diff is read as git stores it: NUL-separated names, no external driver or textconv, no symlink, no type change, no ignored file left outside `target/` | `round.round_diff`, `policy.parse_name_status_z`, `round.ignored_outside_target` | `names-z-keeps-odd-path`, `diff-ignores-external-driver`, `diff-refuses-symlink`, `round-refuses-ignored-files` |
| A public baseline only shrinks; `new` != 0 ends the round, measured on the orchestrator's own build | `policy.SHRINK_ONLY`, `round.public_gate` (m1 column, `ORCH_TARGET`) | `diff-refuses-baseline-growth` |
| Pushes go to a fresh `agent/<item>-<date>-<time>` branch, never `main`; the worktree never overlaps the trusted checkout | `round.branch_name`, `round.push_ref`, `round.worktree_ok` | `push-refuses-*`, `branch-unique-per-round`, `worktree-*` |
| The commit and the PR text are the orchestrator's (item id and changed paths); the model's summary stays in the local ledger | `round.commit_text` | by construction |
| The merge needs `main`'s protection to enforce strict required checks covering every check on the head, resolved conversations and no admin bypass; then all checks green on every page, no open thread on every page, no denied file but the seal, pinned to the sealed sha | `merge_guard.protection_refusals`, `merge_guard.refusals`, `merge_guard.all_pages` | `merge-*` |
| The judge never sees an inherited `TYPESAFE_*` | `stops.judge_env`, used by `round.seal` | `judge-env-*`, `seal-runs-with-judge-env` |
| One round at a time; a person sealing in the gate box wins | `round.take_lock`, `round.gate_box_busy` | `lock-is-exclusive` |
| Stops by itself: stop file, two rounds without a merge, daily budget (a round with no recorded cost counts as the US$20 cap), Magpie quota; at most 2 rounds a day | `stops.decide`; a stop writes `STOP` and only the owner deleting it resumes | `stop-*`, `skip-daily-cap` |

`max_turns` (150) and `max_budget_usd` (US$20 a round) are always set; the
SDK leaves both off by default.

```sh
python3 scripts/agent/selftest.py      # 124 breach/silence checks + 35 mutants, offline, macOS
python3 scripts/agent/round.py --summary
```

`selftest.py` proves the code that holds each lock, both sides, and removes
each lock as a mutant; exactly the checks named for a mutant must fail. The
live hook and the sandbox tool through the SDK are proved only by the
supervised first round (`round.py --no-merge`), which this README does not
claim yet.

## Known limit: same-user environments

Measured 2026-12-23 on macOS 27: any process can read the exec-time
environment of any other process of the same user that is not an Apple
platform binary (`sysctl` `KERN_PROCARGS2`), and Seatbelt cannot stop it
(`process-info*` denied for every target, and `sysctl-read` denied on
`kern.procargs*`, both leave it readable). Across users the call fails with
EINVAL. So, while the model's shell runs as the owner's user, every secret
held in the environment of a same-user process on the machine (the
orchestrator started under `ops exec`, the agent CLI, any other service) is
readable by a program the model writes. The sandbox keeps it from leaving by
the network, but a round could still write it into a file of its diff.

Until the shell runs as a dedicated user, `round.MERGE_ALLOWED` is `False`:
every round stops at `ready` and the owner merges (`merge-off-while-shell-shares-user`).
The Magpie key the agent uses is its own and capped.

State lives in `~/.local/share/itaruby/agent/` (`rounds.jsonl`, one line per
round; `STOP`; the orchestrator's `target/`). Run it from the m1 main
checkout at `origin/main`, under `ops exec <agent magpie key>`, with
`~/.cache/itaruby/closing-env.sh` sourced. It is not scheduled yet: the
LaunchAgent lives in `dotfiles-2026`.
