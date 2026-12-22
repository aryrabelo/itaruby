# Self-improvement agent

One round takes one item of `queue.txt` from start to end with the Claude
Agent SDK (`round.py`). The model fixes and proves the item in its own
worktree (`~/.cache/itaruby/agent/worktree`). Everything that can loosen the
bar or publish is done by the orchestrator, outside the model:

| Lock | Where it lives | Proof |
|---|---|---|
| The bar is never edited (policy, ratchet, locks, `.github/`, ceilings, gate scripts, judge, this directory, the closing section of `AGENTS.md`) | `policy.DENIED` / `closing_section`, in the PreToolUse hook and again on the real diff | `hook-denies-*`, `diff-refuses-*` |
| Fixtures, tests and mutants only grow | `policy.APPEND_ONLY`, `IGNORE_ADDED` | `hook-denies-fixture-*`, `diff-refuses-fixture-line-deleted`, `diff-refuses-test-ignored` |
| A public baseline only shrinks; `new` != 0 ends the round | `policy.SHRINK_ONLY`, `round.public_gate` (m1 column) | `diff-refuses-baseline-growth` |
| The model never commits, pushes, uses `gh`, `ops`, the network or `--no-verify` | `policy.BASH_DENIED`, `stops.model_env` | `hook-denies-bash-*`, `model-env-no-secrets` |
| Pushes go to `agent/<slug>` only, never `main`; the worktree never overlaps the trusted checkout | `round.push_ref`, `round.worktree_ok` | `push-refuses-*`, `worktree-*` |
| The merge is pinned to the sealed sha, all checks green, no open thread, no denied file | `merge_guard.refusals`, then `PUT .../merge` with `sha=` | `merge-*` |
| The judge never sees an inherited `TYPESAFE_*` | `stops.judge_env`, used by `round.seal` | `judge-env-*`, `seal-runs-with-judge-env` |
| One round at a time; a person sealing in the gate box wins | `round.take_lock`, `round.gate_box_busy` | `lock-is-exclusive` |
| Stops by itself: stop file, two rounds without a merge, daily budget, Magpie quota; at most 2 rounds a day | `stops.decide`; a stop writes `STOP` and only the owner deleting it resumes | `stop-*`, `skip-daily-cap` |

`max_turns` (150) and `max_budget_usd` (US$20 a round) are always set; the
SDK leaves both off by default.

```sh
python3 scripts/agent/selftest.py      # 75 breach/silence checks + 13 mutants, offline
python3 scripts/agent/round.py --summary
```

`selftest.py` proves the code that holds each lock, both sides, and removes
each lock as a mutant. The live hook through the SDK is proved only by the
supervised first round (`round.py --no-merge`), which this README does not
claim yet.

Known limit: the CLI needs the Magpie token in its environment, so the
model's Bash inherits it. `BASH_DENIED` refuses `env`, `printenv`, `export`
and any `ANTHROPIC_` mention, and the key is the agent's own, restricted and
capped; a program that reads its own environment (`python3 -c ...`) is not
blocked by a parser.

State lives in `~/.local/share/itaruby/agent/` (`rounds.jsonl`, one line per
round; `STOP`). Run it from the m1 main checkout at `origin/main`, under
`ops exec <agent magpie key>`, with `~/.cache/itaruby/closing-env.sh` sourced.
It is not scheduled yet: the LaunchAgent lives in `dotfiles-2026`.
