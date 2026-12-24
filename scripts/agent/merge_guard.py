"""May the orchestrator merge this PR? Decided from GitHub API data alone.

Two layers. `refusals` judges a snapshot the orchestrator fetched (`gather`).
A snapshot cannot be atomic with the merge: a check or a thread that arrives
between the read and the PUT is not in it. So `refusals` also requires the
branch protection of `main` to enforce the same conditions on GitHub's side
at merge time (strict required checks covering every check on the head,
resolved conversations, no admin bypass), and the PUT is pinned to the sealed
sha. The breach tests feed hand-made API payloads.
"""
from __future__ import annotations

import json
import subprocess

from policy import ORCHESTRATOR_OWNED, ORCHESTRATOR_RECORDS, denied

GREEN = {"success", "neutral", "skipped"}


def protection_refusals(protection: dict | None, check_names: list[str]) -> list[str]:
    """What the branch protection of main fails to enforce at merge time."""
    if not protection:
        return ["main has no branch protection: the snapshot cannot be made atomic with the merge"]
    out = []
    rsc = protection.get("required_status_checks") or {}
    if not rsc.get("strict"):
        out.append("main protection does not require the branch to be up to date")
    required = set(rsc.get("contexts") or []) | {c.get("context") for c in rsc.get("checks") or []}
    missing = sorted(set(check_names) - required)
    if not required or missing:
        out.append(f"main protection does not require check(s): {', '.join(missing) or '(none required)'}")
    if not (protection.get("required_conversation_resolution") or {}).get("enabled"):
        out.append("main protection does not require resolved conversations")
    if not (protection.get("enforce_admins") or {}).get("enabled"):
        out.append("main protection lets an admin token merge past it")
    if (protection.get("allow_force_pushes") or {}).get("enabled"):
        out.append("main protection allows force pushes")
    return out


def refusals(pr: dict, checks: list[dict], statuses: list[dict], threads: list[dict],
             files: list[str], sealed_sha: str, expected_head_ref: str,
             protection: dict | None) -> list[str]:
    """Every reason not to merge; empty means merge, pinned to `sealed_sha`."""
    out = protection_refusals(protection, [c.get("name") for c in checks] + [s.get("context") for s in statuses])
    head = pr.get("head", {}).get("sha")
    if not sealed_sha or head != sealed_sha:
        out.append(f"head is {head}, the sealed sha is {sealed_sha}")
    if pr.get("base", {}).get("ref") != "main":
        out.append(f"base is {pr.get('base', {}).get('ref')}, not main")
    if pr.get("head", {}).get("ref") != expected_head_ref:
        out.append(f"head branch is {pr.get('head', {}).get('ref')}, not {expected_head_ref}")
    if pr.get("state") != "open" or pr.get("merged"):
        out.append(f"PR state is {pr.get('state')} (merged={pr.get('merged')})")
    if pr.get("draft"):
        out.append("PR is a draft")
    if pr.get("mergeable") is not True:
        out.append(f"mergeable is {pr.get('mergeable')}")
    if not checks:
        out.append("no check run on the head: an empty list is not green")
    for c in checks:
        if c.get("head_sha", head) != sealed_sha:
            out.append(f"check {c.get('name')} ran on {c.get('head_sha')}, not the sealed sha")
        if c.get("status") != "completed":
            out.append(f"check {c.get('name')} is {c.get('status')}")
        elif c.get("conclusion") not in GREEN:
            out.append(f"check {c.get('name')} concluded {c.get('conclusion')}")
    for s in statuses:
        if s.get("state") != "success":
            out.append(f"status {s.get('context')} is {s.get('state')}")
    for t in threads:
        if not t.get("isResolved"):
            out.append(f"review thread at {t.get('path')} is open")
    for f in files:
        if denied(f) and f not in ORCHESTRATOR_OWNED + ORCHESTRATOR_RECORDS:
            out.append(f"diff touches {f} (policy.DENIED)")
    return out


def all_pages(fetch_page) -> list[dict]:
    """Every node of a GraphQL connection. `fetch_page(cursor)` returns
    (nodes, hasNextPage, endCursor)."""
    nodes, cursor = [], None
    while True:
        page, more, cursor = fetch_page(cursor)
        nodes += page
        if not more:
            return nodes


def _gh(*args: str, check: bool = True) -> subprocess.CompletedProcess:
    return subprocess.run(["gh", *args], check=check, capture_output=True, text=True)


def _lines(*args: str) -> list[dict]:
    return [json.loads(l) for l in _gh(*args).stdout.splitlines() if l.strip()]


def gather(repo: str, number: int, sealed_sha: str) -> dict:
    """The live inputs of `refusals`, read through `gh api`, every page."""
    owner, name = repo.split("/")
    pr = json.loads(_gh("api", f"repos/{repo}/pulls/{number}").stdout)
    checks = _lines("api", "--paginate", f"repos/{repo}/commits/{sealed_sha}/check-runs?per_page=100",
                    "--jq", ".check_runs[] | tojson")
    statuses = _lines("api", "--paginate", f"repos/{repo}/commits/{sealed_sha}/status?per_page=100",
                      "--jq", ".statuses[] | tojson")
    q = ("query($o:String!,$n:String!,$p:Int!,$c:String){repository(owner:$o,name:$n){pullRequest(number:$p)"
         "{reviewThreads(first:100,after:$c){nodes{isResolved path} pageInfo{hasNextPage endCursor}}}}}")

    def page(cursor):
        args = ["api", "graphql", "-f", f"query={q}", "-f", f"o={owner}", "-f", f"n={name}", "-F", f"p={number}"]
        if cursor:
            args += ["-f", f"c={cursor}"]
        conn = json.loads(_gh(*args).stdout)["data"]["repository"]["pullRequest"]["reviewThreads"]
        return conn["nodes"], conn["pageInfo"]["hasNextPage"], conn["pageInfo"]["endCursor"]

    threads = all_pages(page)
    files = _gh("api", "--paginate", f"repos/{repo}/pulls/{number}/files?per_page=100",
                "--jq", ".[].filename").stdout.splitlines()
    p = _gh("api", f"repos/{repo}/branches/main/protection", check=False)
    protection = json.loads(p.stdout) if p.returncode == 0 else None
    return {"pr": pr, "checks": checks, "statuses": statuses, "threads": threads, "files": files,
            "protection": protection}


def merge(repo: str, number: int, sealed_sha: str) -> dict:
    """Squash-merge pinned to the sealed sha: GitHub refuses if the head moved,
    and the branch protection refuses a red check or an open conversation."""
    return json.loads(_gh("api", "-X", "PUT", f"repos/{repo}/pulls/{number}/merge",
                          "-f", "merge_method=squash", "-f", f"sha={sealed_sha}").stdout)
