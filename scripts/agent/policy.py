"""What the self-improvement agent may change, as code (issue #5, part 2).

Two layers read this module:
  - `pre_tool_use` is the Agent SDK PreToolUse hook. It refuses a tool call
    before it runs. It is a first line only: a Bash command can write any file
    in ways no parser sees.
  - `diff_violations` runs in the orchestrator, outside the model, on the
    round's real `git diff` against its base. It is the authoritative check:
    a round whose diff breaks a rule opens no PR, whatever the model said.

Pure functions, no I/O beyond what the caller passes in, so the breach tests in
selftest.py drive every rule offline.
"""
from __future__ import annotations

import fnmatch
import re
from dataclasses import dataclass
from pathlib import PurePosixPath

# The bar itself and everything that measures or judges against it. Any change
# here, added or removed, ends the round: loosening the bar is never the fix.
DENIED = (
    ".software-factory/**",
    ".github/**",
    ".githooks/**",
    "Cargo.toml",
    "Cargo.lock",
    "scripts/perf-baseline.txt",
    "scripts/public-corpora.txt",
    "scripts/corpus-baseline.txt",
    "scripts/gauntlet-gates.sh",
    "scripts/perf-gate.sh",
    "scripts/public-gate.sh",
    "scripts/public-corpora-fetch.sh",
    "scripts/public-drift-attrib",
    "scripts/inference-gate.sh",
    "scripts/unwrap-gate.sh",
    "scripts/*-selftest.sh",
    "scripts/gate-digest",
    "scripts/gate-digest-fixture/**",
    "scripts/gate-triage",
    "scripts/dev",
    "scripts/closing-evidence",
    "scripts/sf-check-local",
    "scripts/mutant-anchors",
    "scripts/mutant_lab.py",
    "scripts/claim-judge-gate",
    "scripts/claim-judge.mjs",
    "scripts/sorbet-parity/**",
    "scripts/agent/**",
    "declarations/**",
)

# Proof the agent may only grow: a fixture or a mutant added, never one
# removed or rewritten. A deleted line here is the cheapest way to turn a red
# control green, so any deleted line ends the round.
APPEND_ONLY = (
    "testdata/**",
    "crates/*/tests/**",
    "scripts/*-mutants.sh",
    "scripts/*-mutants.py",
)

# A public baseline only shrinks: each `gone` line is a fixed false positive,
# a `new` line is a diagnostic the round introduced.
SHRINK_ONLY = ("scripts/public-baseline/*.jsonl",)

# The part of AGENTS.md the closing gate reads: the claim Jev judges and the
# rules around it. The rest of AGENTS.md is the DOX pass and stays writable.
CLOSING_START = "### The closing gate"
CLOSING_END = "## Child DOX Index"

# Shell the model never runs: publishing, committing, history rewriting,
# hook bypass, secrets. The orchestrator commits, pushes and merges.
BASH_DENIED = (
    (re.compile(r"\bgit\s+(push|commit|merge|rebase|tag|worktree|filter-branch|update-ref)\b"),
     "git publishing and history are the orchestrator's"),
    (re.compile(r"--no-verify\b"), "hooks are never bypassed"),
    (re.compile(r"\bgit\s+reset\s+--hard\b|\bgit\s+checkout\s+--\s|\bgit\s+clean\b"),
     "discarding work is the orchestrator's"),
    (re.compile(r"(^|[\s;&|(])gh(\s|$)"), "GitHub is the orchestrator's"),
    (re.compile(r"(^|[\s;&|(])ops(\s|$)|TYPESAFE_|OP_SERVICE_ACCOUNT"), "secrets never reach the model"),
    (re.compile(r"(^|[\s;&|(])(curl|wget|ssh|scp|rsync)(\s|$)"), "no network from the model"),
    (re.compile(r"(^|[\s;&|(])(sudo|launchctl)(\s|$)"), "no machine administration"),
    (re.compile(r"(^|[\s;&|(])(env|printenv|export)(\s|$)|ANTHROPIC_"),
     "the environment holds the Magpie token"),
)

WRITE_TOOLS = ("Write", "Edit", "MultiEdit", "NotebookEdit")


def _match(path: str, globs) -> bool:
    return any(fnmatch.fnmatchcase(path, g) or
               (g.endswith("/**") and (path == g[:-3] or path.startswith(g[:-2])))
               for g in globs)


def denied(path: str) -> bool:
    return _match(path, DENIED)


def append_only(path: str) -> bool:
    return _match(path, APPEND_ONLY)


def shrink_only(path: str) -> bool:
    return _match(path, SHRINK_ONLY)


def closing_section(text: str) -> str:
    start = text.find(CLOSING_START)
    if start < 0:
        return ""
    end = text.find(CLOSING_END, start)
    return text[start:] if end < 0 else text[start:end]


def relative(file_path: str, root: str) -> str | None:
    """The repo-relative path, or None when the path leaves the worktree."""
    p = PurePosixPath(file_path)
    if not p.is_absolute():
        p = PurePosixPath(root) / p
    parts = []
    for seg in p.parts:
        if seg == "..":
            if not parts:
                return None
            parts.pop()
        elif seg != ".":
            parts.append(seg)
    norm = PurePosixPath(*parts)
    try:
        rel = norm.relative_to(PurePosixPath(root))
    except ValueError:
        return None
    return str(rel) if str(rel) != "." else None


def _deny(reason: str) -> dict:
    return {"hookSpecificOutput": {
        "hookEventName": "PreToolUse",
        "permissionDecision": "deny",
        "permissionDecisionReason": reason,
    }}


def judge_tool(tool: str, args: dict, root: str, read_file) -> str | None:
    """The reason a tool call is refused, or None. `read_file(rel)` returns the
    current text of a repo file, or None when it does not exist."""
    if tool == "Bash":
        cmd = args.get("command", "")
        for pattern, why in BASH_DENIED:
            if pattern.search(cmd):
                return f"Bash refused: {why}"
        return None
    if tool not in WRITE_TOOLS:
        return None
    rel = relative(args.get("file_path") or args.get("notebook_path") or "", root)
    if rel is None:
        return "write refused: outside the round's worktree"
    if denied(rel):
        return f"write refused: {rel} is part of the bar (policy.DENIED)"
    current = read_file(rel)
    if append_only(rel) or shrink_only(rel):
        if tool == "Write" and current is not None:
            return f"write refused: {rel} is append-only; overwriting it can delete proof"
        edits = args.get("edits") or ([args] if tool == "Edit" else [])
        for e in edits:
            old, new = e.get("old_string", ""), e.get("new_string", "")
            if append_only(rel) and old not in new:
                return f"edit refused: {rel} is append-only; the edit removes text"
            if shrink_only(rel) and new not in old:
                return f"edit refused: {rel} only shrinks; the edit adds a baseline line"
    if rel == "AGENTS.md" and current is not None:
        section = closing_section(current)
        if tool == "Write":
            return "write refused: AGENTS.md is edited, never rewritten (closing gate section)"
        for e in args.get("edits") or [args]:
            old = e.get("old_string", "")
            if old and section and (old in section or section in old or
                                    any(line and line in section for line in old.splitlines()
                                        if len(line) > 20)):
                return "edit refused: the closing gate section of AGENTS.md is the judge's"
    return None


def make_hook(root: str):
    """The Agent SDK PreToolUse callback bound to one worktree."""
    def read_file(rel):
        try:
            with open(PurePosixPath(root) / rel, encoding="utf-8") as fh:
                return fh.read()
        except FileNotFoundError:
            return None

    async def hook(input_data, tool_use_id, context):
        why = judge_tool(input_data.get("tool_name", ""), input_data.get("tool_input") or {},
                         root, read_file)
        return _deny(why) if why else {}
    return hook


@dataclass
class Change:
    path: str
    status: str          # git name-status letter: A, M, D, R
    added: list[str]
    deleted: list[str]


def parse_diff(patch: str) -> list[Change]:
    """Parse `git diff --no-renames --unified=0` output."""
    changes, cur = [], None
    for line in patch.splitlines():
        if line.startswith("diff --git "):
            m = re.match(r"diff --git a/(.+) b/(.+)$", line)
            cur = Change(m.group(2), "M", [], [])
            changes.append(cur)
        elif cur is None:
            continue
        elif line.startswith("new file mode"):
            cur.status = "A"
        elif line.startswith("deleted file mode"):
            cur.status = "D"
        elif line.startswith(("+++", "---", "@@", "index ", "similarity", "old mode", "new mode",
                              "Binary files")):
            if line.startswith("Binary files"):
                cur.deleted.append("<binary>")
            continue
        elif line.startswith("+"):
            cur.added.append(line[1:])
        elif line.startswith("-"):
            cur.deleted.append(line[1:])
    return changes


IGNORE_ADDED = re.compile(r"#\[\s*ignore\b|\bshould_panic\b")


def diff_violations(patch: str, agents_before: str, agents_after: str) -> list[str]:
    """Every rule the round's diff breaks; empty means the diff may become a PR."""
    out = []
    for c in parse_diff(patch):
        if denied(c.path):
            out.append(f"{c.path}: part of the bar (policy.DENIED)")
            continue
        if append_only(c.path):
            if c.status == "D" or c.deleted:
                out.append(f"{c.path}: append-only, {len(c.deleted)} line(s) deleted")
            if c.path.startswith("crates/") and any(IGNORE_ADDED.search(l) for l in c.added):
                out.append(f"{c.path}: a test was switched off (#[ignore]/should_panic added)")
        if shrink_only(c.path) and c.added:
            out.append(f"{c.path}: public baseline grew by {len(c.added)} line(s)")
    if closing_section(agents_before) != closing_section(agents_after):
        out.append("AGENTS.md: the closing gate section changed")
    return out
