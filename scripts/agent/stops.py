"""When a round may run, from the ledger and the machine, never from the model.

A stop is sticky through one mechanism: the orchestrator writes the stop file
with its reason, and only the owner deleting that file resumes the agent. The
daily cap is a skip, not a stop: the next day runs again.
"""
from __future__ import annotations

import json
import os
from dataclasses import dataclass
from pathlib import Path

HOME = Path.home()
STATE = Path(os.environ.get("ITA_AGENT_STATE", HOME / ".local/share/itaruby/agent"))
LEDGER = STATE / "rounds.jsonl"
STOP_FILE = STATE / "STOP"

DAILY_ROUNDS = 2
# Outcomes that are a finished round; a skip (gate box busy, daily cap) is not.
ROUND_OUTCOMES = {"merged", "held", "refused", "no-change", "failed", "budget", "quota", "ready", "unsealed"}
# Outcomes that leave a PR for the owner: the item is not picked again.
HANDED_OVER = {"merged", "unsealed"}


@dataclass
class Limits:
    daily_rounds: int = DAILY_ROUNDS
    daily_budget_usd: float = 40.0
    # A round whose cost is unknown (it failed before or while the SDK
    # reported) counts as having spent the whole per-round cap.
    round_budget_usd: float = 20.0


def read_ledger(path: Path | None = None) -> list[dict]:
    path = path or LEDGER
    if not path.exists():
        return []
    return [json.loads(l) for l in path.read_text().splitlines() if l.strip()]


def append_ledger(record: dict, path: Path | None = None) -> None:
    path = path or LEDGER
    path.parent.mkdir(parents=True, exist_ok=True)
    with path.open("a", encoding="utf-8") as fh:
        fh.write(json.dumps(record, sort_keys=True) + "\n")


def decide(ledger: list[dict], today: str, stop_text: str | None, limits: Limits) -> tuple[str, str]:
    """('run' | 'skip' | 'stop', reason). `stop_text` is the stop file's text, or None."""
    if stop_text is not None:
        return "stop", f"stop file present: {stop_text.strip() or '(empty)'}"
    rounds = [r for r in ledger if r.get("outcome") in ROUND_OUTCOMES]
    todays = [r for r in rounds if str(r.get("ts", "")).startswith(today)]
    spent = sum(limits.round_budget_usd if r.get("cost_usd") is None else float(r["cost_usd"])
                for r in todays)
    if spent >= limits.daily_budget_usd:
        return "stop", f"daily budget reached: US${spent:.2f} of US${limits.daily_budget_usd:.2f}"
    if rounds and rounds[-1].get("outcome") == "quota":
        return "stop", "the Magpie quota refused the last round"
    if len(rounds) >= 2 and all(r.get("outcome") != "merged" for r in rounds[-2:]):
        return "stop", "two rounds in a row without a merge"
    if len(todays) >= limits.daily_rounds:
        return "skip", f"{len(todays)} round(s) today, the cap is {limits.daily_rounds}"
    return "run", "ok"


def pick_item(queue: list[tuple[str, str]], ledger: list[dict]) -> tuple[str, str] | None:
    """The first queue item not handed over yet (merged, or an unsealed PR the
    owner seals and merges) and not parked (two finished rounds on it without
    a merge park it for the owner)."""
    for item_id, text in queue:
        mine = [r for r in ledger if r.get("item") == item_id and r.get("outcome") in ROUND_OUTCOMES]
        if any(r.get("outcome") in HANDED_OVER for r in mine):
            continue
        if len([r for r in mine if r.get("outcome") != "ready"]) >= 2:
            continue
        return item_id, text
    return None


def read_queue(path: Path) -> list[tuple[str, str]]:
    """`<id> | <what to do>` per line; a line starting with `#` is a comment (a
    `#` inside the task is text: Ruby is full of them). Only the owner writes it."""
    out = []
    for line in path.read_text(encoding="utf-8").splitlines():
        line = line.strip()
        if not line or line.startswith("#"):
            continue
        item_id, _, text = line.partition("|")
        if item_id.strip() and text.strip():
            out.append((item_id.strip(), text.strip()))
    return out


def judge_env(environ: dict[str, str]) -> dict[str, str]:
    """The environment the seal runs in. No inherited TYPESAFE_* (the fleet points
    TYPESAFE_BASE_URL at a local proxy, whose verdict the cache would record as the
    official endpoint's), no 1Password session; `ops exec` injects the one key. The
    seal judges the m1 columns because the agent seals on m1."""
    env = {k: v for k, v in environ.items()
           if not k.startswith(("TYPESAFE_", "OP_SESSION", "ANTHROPIC_"))}
    env["PERF_COLUMN"] = "m1"
    env["PUBLIC_COLUMN"] = "m1"
    return env


# Never in the CLI's environment. The CLI needs only the Magpie credentials;
# the model's shell gets none at all (sandbox.bash_env is an allowlist).
CLI_FORBIDDEN = ("TYPESAFE_", "OP_", "GH_", "GITHUB_", "SSH_AUTH_SOCK")


def model_env(environ: dict[str, str]) -> dict[str, str]:
    """What the agent CLI process may inherit: the Magpie credentials it needs to
    reach the model, nothing that can seal, sign, publish or reach 1Password."""
    return {k: v for k, v in environ.items() if not k.startswith(CLI_FORBIDDEN)}
