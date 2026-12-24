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
import os
import re
from dataclasses import dataclass, field
from pathlib import PurePosixPath

import sandbox

# The bar itself and everything that measures or judges against it. Any change
# here, added or removed, ends the round: loosening the bar is never the fix.
DENIED = (
    ".software-factory/**",
    ".github/**",
    ".githooks/**",
    ".gitattributes",
    "*/.gitattributes",
    ".gitmodules",
    ".cargo/**",
    "rust-toolchain",
    "rust-toolchain.toml",
    "Cargo.toml",
    "Cargo.lock",
    "scripts/perf-baseline.txt",
    "scripts/public-corpora.txt",
    "scripts/corpus-baseline.txt",
    "scripts/gauntlet-gates.sh",
    "scripts/*-gate.sh",
    "scripts/public-corpora-fetch.sh",
    "scripts/public-drift-attrib",
    "scripts/*-selftest.sh",
    "scripts/nav-oracle.rb",
    "scripts/navfixture/**",
    "scripts/inference-bench*",
    "scripts/corpora-local.txt",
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

# The seal the orchestrator commits after the diff check: the only files of
# the bar a PR may carry, and only the merge guard reads this list.
ORCHESTRATOR_OWNED = (
    ".software-factory/evidence/closing-run.json",
    ".software-factory/evidence/closing.json",
    ".software-factory/evidence/jev/closing.cache.json",
    ".software-factory/evidence/jev/closing.json",
    ".software-factory/evidence/jev/closing.twin.json",
)

# Files of the bar the orchestrator re-records for a round (bar_steps), each
# through a check of its own; the merge guard accepts them in a PR.
ORCHESTRATOR_RECORDS = ("scripts/sorbet-parity/expected.json",)

# The part of AGENTS.md the closing gate reads: the claim Jev judges and the
# rules around it. The rest of AGENTS.md is the DOX pass and stays writable.
CLOSING_START = "### The closing gate"
CLOSING_END = "## Child DOX Index"

# git's global options (`git -C dir`, `git -c k=v`, `--git-dir=...`) may sit
# between `git` and the subcommand.
_GIT = r"\bgit(?:\s+(?:-[Cc]\s+\S+|--?[\w-]+(?:=\S+)?))*\s+"

# Shell the model never runs: publishing, committing, history rewriting,
# hook bypass, secrets. The orchestrator commits, pushes and merges. This is a
# first line: the sandbox (no network, no writes outside the worktree, no
# credentials) is what holds when a program does the same thing.
BASH_DENIED = (
    (re.compile(_GIT + r"(push|commit|merge|rebase|tag|worktree|filter-branch|update-ref|config|remote)\b"),
     "git publishing, history and configuration are the orchestrator's"),
    (re.compile(r"--no-verify\b"), "hooks are never bypassed"),
    (re.compile(_GIT + r"reset\s+--hard\b|" + _GIT + r"checkout\s+--\s|" + _GIT + r"clean\b"),
     "discarding work is the orchestrator's"),
    (re.compile(r"(^|[\s;&|(])gh(\s|$)"), "GitHub is the orchestrator's"),
    (re.compile(r"(^|[\s;&|(])ops(\s|$)|TYPESAFE_|OP_SERVICE_ACCOUNT"), "secrets never reach the model"),
    (re.compile(r"(^|[\s;&|(])(curl|wget|ssh|scp|rsync)(\s|$)"), "no network from the model"),
    (re.compile(r"(^|[\s;&|(])(sudo|launchctl)(\s|$)"), "no machine administration"),
    (re.compile(r"(^|[\s;&|(])(env|printenv|export)(\s|$)|ANTHROPIC_"),
     "the environment holds the Magpie token"),
)

WRITE_TOOLS = ("Write", "Edit", "MultiEdit", "NotebookEdit")
READ_TOOLS = {"Read": "file_path", "Glob": "path", "Grep": "path"}
BASH_TOOLS = ("Bash", sandbox.TOOL_NAME)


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


def relative(file_path: str, root: str, realpath=None) -> str | None:
    """The repo-relative path, or None when the path leaves the worktree.
    With `realpath` (os.path.realpath in the live hook), symlinks are followed
    on both sides first, so a link planted in the worktree cannot lead out."""
    p = PurePosixPath(file_path)
    if not p.is_absolute():
        p = PurePosixPath(root) / p
    if realpath is not None:
        p, root = PurePosixPath(realpath(str(p))), realpath(root)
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


def judge_tool(tool: str, args: dict, root: str, read_file, realpath=None) -> str | None:
    """The reason a tool call is refused, or None. `read_file(rel)` returns the
    current text of a repo file, or None when it does not exist. Every tool not
    named here is refused: the round offers no other."""
    if tool in BASH_TOOLS:
        cmd = args.get("command", "")
        for pattern, why in BASH_DENIED:
            if pattern.search(cmd):
                return f"Bash refused: {why}"
        return None
    if tool in READ_TOOLS:
        where = args.get(READ_TOOLS[tool])
        if where and relative(os.path.join(where, "_"), root, realpath) is None:
            return f"{tool} refused: outside the round's worktree"
        return None
    if tool not in WRITE_TOOLS:
        return f"{tool} refused: not a tool of the round"
    rel = relative(args.get("file_path") or args.get("notebook_path") or "", root, realpath)
    if rel is None:
        return "write refused: outside the round's worktree"
    if rel == ".git" or rel.startswith(".git/"):
        return "write refused: git's own files are the orchestrator's"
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
                         root, read_file, os.path.realpath)
        return _deny(why) if why else {}
    return hook


@dataclass
class Change:
    path: str
    status: str          # git name-status letter: A, M, D (T, a type change, is refused)
    added: list[str] = field(default_factory=list)
    deleted: list[str] = field(default_factory=list)
    mode: str = "100644"


def parse_name_status_z(raw: str) -> list[tuple[str, str]]:
    """(status, path) from `git diff -z --no-renames --name-status`. NUL-separated,
    so no path spelling (` b/`, a newline, quotes) can shift a name."""
    parts = raw.split("\0")
    if parts and parts[-1] == "":
        parts.pop()
    return [(parts[i], parts[i + 1]) for i in range(0, len(parts) - 1, 2)]


def unsafe_path(path: str) -> bool:
    """A name that could break the PR text the orchestrator writes: a control
    character (a newline starts a new Markdown line) or a backtick."""
    return any(ord(ch) < 32 or ch in "`\x7f" for ch in path)


def hunk_lines(patch: str) -> tuple[list[str], list[str], str]:
    """(added, deleted, mode) of a one-file `git diff --unified=0` patch; the
    mode is 120000 when any side of the change is a symlink (a retarget keeps
    the mode and shows it only on the index line)."""
    added, deleted, mode, body = [], [], "100644", False
    for line in patch.splitlines():
        if not body:
            m = (re.match(r"(?:new file|deleted file|old|new) mode (\d+)", line)
                 or re.match(r"index [0-9a-f]+\.\.[0-9a-f]+ (\d+)", line))
            if m and mode != "120000":
                mode = m.group(1)
            if line.startswith("Binary files") or line.startswith("GIT binary patch"):
                deleted.append("<binary>")
            if line.startswith("@@"):
                body = True
            continue
        if line.startswith("@@"):
            continue
        if line.startswith("+"):
            added.append(line[1:])
        elif line.startswith("-"):
            deleted.append(line[1:])
    return added, deleted, mode


# A test switched off: ignored, expected to panic, or compiled away by `cfg`.
IGNORE_ADDED = re.compile(r"#!?\[\s*(?:ignore\b|cfg(?:_attr)?\s*\()|\bshould_panic\b")


def diff_violations(changes: list[Change], agents_before: str, agents_after: str) -> list[str]:
    """Every rule the round's diff breaks; empty means the diff may become a PR."""
    out = []
    for c in changes:
        if c.status not in ("A", "M", "D"):
            out.append(f"{c.path}: change of type {c.status} (only add, modify, delete)")
        if c.mode == "120000":
            out.append(f"{c.path}: a symlink; a round adds or changes none")
        if unsafe_path(c.path):
            out.append(f"{c.path!r}: a path name unsafe for public text")
        if denied(c.path):
            out.append(f"{c.path}: part of the bar (policy.DENIED)")
            continue
        if append_only(c.path):
            if c.status == "D" or c.deleted:
                out.append(f"{c.path}: append-only, {len(c.deleted)} line(s) deleted")
            if c.path.startswith("crates/") and any(IGNORE_ADDED.search(l) for l in c.added):
                out.append(f"{c.path}: a test was switched off (#[ignore]/#[cfg]/should_panic added)")
        if shrink_only(c.path) and c.added:
            out.append(f"{c.path}: public baseline grew by {len(c.added)} line(s)")
    if closing_section(agents_before) != closing_section(agents_after):
        out.append("AGENTS.md: the closing gate section changed")
    return out
