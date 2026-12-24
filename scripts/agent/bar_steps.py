"""The two edits of the bar the orchestrator makes for the model (round 1,
2026-12-24, was refused for making them itself).

Both run after policy.diff_violations passed on the model's own diff, so the
model's locks stay as they are: it still cannot touch a harness's `cargo test`
line or the parity record. Each edit is checked by a function of its own
before it is kept, and the round is refused when the check says no.

1. A mutant the model appended to a scripts/*-mutants.sh names a test that
   lives in a suite the harness does not run: the orchestrator appends
   `--test <suite>` to the harness's one `cargo test` line, and nothing else.
2. The parity matrix (scripts/sorbet-parity/) judged against expected.json:
   MATCH keeps the record, WORSE refuses the round, BETTER re-records through
   check.py --record (never --accept-unproved). The new record must differ
   from the old only in itaruby's legs, only by bug-side diagnostics MRI
   proves and ok-side diagnostics removed, and judge MATCH afterwards. A lost
   bug-side diagnostic is WORSE even when it was a false positive: a person
   reads that one and records it by hand.
"""
from __future__ import annotations

import fnmatch
import re
import shlex

HARNESS_GLOB = "scripts/*-mutants.sh"
STEM = re.compile(r"^[a-z0-9_]+$")
TEST_FN = re.compile(r"#\[test\]\s*(?:#\[[^\]]*\]\s*)*fn\s+([a-z0-9_]+)\s*\(")
REDIRECT = ' >"$LOG"'
LEGS = ("ita", "ita_cw")


def is_harness(path: str) -> bool:
    return fnmatch.fnmatchcase(path, HARNESS_GLOB)


def cargo_span(text: str) -> tuple[int, int, str, list[str]] | None:
    """(first line, last line, package, suites) of the one `cargo test` command
    in run_suite(), or None when the harness has any other shape."""
    lines = text.split("\n")
    try:
        start = lines.index("run_suite() {")
    except ValueError:
        return None
    end = next((i for i in range(start + 1, len(lines)) if lines[i] == "}"), None)
    if end is None:
        return None
    cargo = [i for i in range(start + 1, end) if "cargo test" in lines[i]]
    if len(cargo) != 1:
        return None
    first = last = cargo[0]
    while lines[last].endswith("\\"):
        last += 1
        if last >= end:
            return None
    if not lines[last].endswith(REDIRECT + " 2>&1") or lines[last].count(REDIRECT) != 1:
        return None
    command = " ".join(lines[first:last + 1])
    pkg = re.findall(r"\s-p\s+([a-z0-9_]+)\s", command)
    if len(pkg) != 1:
        return None
    return first, last, pkg[0], re.findall(r"--test ([a-z0-9_]+)", command)


def test_names(source: str) -> set[str]:
    return set(TEST_FN.findall(source))


def must_fail_names(added: list[str]) -> list[str] | None:
    """The must-fail test of every `mutant LABEL FILE NEEDLE REPL TEST WHY` call
    in the appended lines (every harness's mutant() takes it fifth), or None
    when the lines do not read as shell words."""
    try:
        lex = shlex.shlex("\n".join(added).replace("\\\n", " "), posix=True)
        lex.whitespace_split, lex.commenters = True, "#"
        words = list(lex)
    except ValueError:
        return None
    return [words[i + 5] for i, w in enumerate(words) if w == "mutant" and i + 5 < len(words)]


def suites_to_add(added: list[str], suites: dict[str, str], listed: list[str]) -> tuple[list[str], list[str]]:
    """(suites to append, refusals) for a harness whose appended lines are
    `added`; `suites` maps every test file stem of the package to its source.
    Only a mutant's must-fail argument names a test: words of a needle, a
    replacement or a rationale never do. A named test defined in two suites
    the harness does not run is refused: a mutant could be accused by the
    wrong one."""
    names = must_fail_names(added)
    if names is None:
        return [], ["the appended lines do not read as shell words"]
    defs = {stem: test_names(src) for stem, src in suites.items()}
    want, refused = [], []
    for name in sorted(set(names)):
        owners = sorted(s for s, names in defs.items() if name in names)
        if not owners or any(s in listed for s in owners):
            continue
        if len(owners) > 1:
            refused.append(f"test {name} is defined in several suites ({', '.join(owners)})")
        elif owners[0] not in want:
            want.append(owners[0])
    return want, refused


def add_suites(text: str, stems: list[str]) -> str:
    first, last, _, _ = cargo_span(text)
    lines = text.split("\n")
    lines[last] = lines[last].replace(REDIRECT, "".join(f" --test {s}" for s in stems) + REDIRECT)
    return "\n".join(lines)


def suite_edit_violations(before: str, after: str, known: set[str]) -> list[str]:
    """The orchestrator's harness edit appends `--test <stem>` to the cargo
    line's end and changes nothing else; every stem is a test file of the
    package the harness did not run yet."""
    span = cargo_span(before)
    if span is None:
        return ["harness has no single cargo test line in run_suite()"]
    _, last, _, listed = span
    b, a = before.split("\n"), after.split("\n")
    if len(b) != len(a):
        return ["harness edit adds or removes lines"]
    changed = [i for i in range(len(b)) if b[i] != a[i]]
    if changed != [last]:
        return [f"harness edit touches line(s) {[i + 1 for i in changed]}, not only the cargo line {last + 1}"]
    head, sep, tail = b[last].partition(REDIRECT)
    if not (a[last].startswith(head) and a[last].endswith(sep + tail)):
        return ["harness edit rewrites the cargo line instead of appending to it"]
    inserted = a[last][len(head):len(a[last]) - len(sep + tail)]
    stems = re.findall(r" --test ([^ ]+)", inserted)
    if not stems or inserted != "".join(f" --test {s}" for s in stems):
        return ["harness edit inserts something other than --test <suite>"]
    out = []
    for s in stems:
        if not STEM.match(s) or s not in known:
            out.append(f"--test {s}: not a test file of the package")
        elif s in listed or stems.count(s) > 1:
            out.append(f"--test {s}: already run")
    return out


def record_violations(old: dict, new: dict) -> list[str]:
    """A parity re-record blesses gains only: same probes and variants, MRI and
    Sorbet untouched, no failed leg, on bug variants only diagnostics added
    where MRI raises, on ok variants only diagnostics removed."""
    out = []
    if set(old) != set(new):
        return [f"probes differ: {sorted(set(old) ^ set(new))}"]
    for name in sorted(old):
        o_p, n_p = old[name], new[name]
        if set(o_p) != set(n_p):
            out.append(f"{name}: variants differ")
            continue
        for var in sorted(set(o_p) & set(n_p)):
            o, n = o_p[var], n_p[var]
            where = f"{name}/{var}"
            if "fail" in n:
                out.append(f"{where}: a failed leg")
            for k in set(o) | set(n):
                if k not in LEGS and o.get(k) != n.get(k):
                    out.append(f"{where}/{k}: changed")
            for leg in LEGS:
                if (leg in o) != (leg in n):
                    out.append(f"{where}/{leg}: leg appears or disappears")
                    continue
                if leg not in o:
                    continue
                ws, gs = {tuple(x) for x in o[leg]}, {tuple(x) for x in n[leg]}
                if var.startswith("ok"):
                    out += [f"{where}/{leg}: +{d[0]} line {d[1]} on correct code" for d in sorted(gs - ws, key=str)]
                else:
                    out += [f"{where}/{leg}: -{d[0]} line {d[1]} lost" for d in sorted(ws - gs, key=str)]
                    if gs - ws and n.get("mri") != "raises":
                        out.append(f"{where}/{leg}: a diagnostic MRI does not prove")
    return out
