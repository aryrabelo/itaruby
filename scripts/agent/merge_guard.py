"""May the orchestrator merge this PR? Decided from GitHub API data alone.

`main` has no branch protection, so this function is the only lock between a
green-looking PR and the default branch. Every input is fetched by the
orchestrator (`gather`) and judged here (`refusals`), so the breach tests feed
it hand-made API payloads.
"""
from __future__ import annotations

import json
import subprocess

from policy import denied

GREEN = {"success", "neutral", "skipped"}


def refusals(pr: dict, checks: list[dict], statuses: list[dict], threads: list[dict],
             files: list[str], sealed_sha: str, expected_head_ref: str) -> list[str]:
    """Every reason not to merge; empty means merge, pinned to `sealed_sha`."""
    out = []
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
        if denied(f):
            out.append(f"diff touches {f} (policy.DENIED)")
    return out


def _gh(*args: str) -> str:
    return subprocess.run(["gh", *args], check=True, capture_output=True, text=True).stdout


def gather(repo: str, number: int, sealed_sha: str) -> dict:
    """The live inputs of `refusals`, read through `gh api`."""
    owner, name = repo.split("/")
    pr = json.loads(_gh("api", f"repos/{repo}/pulls/{number}"))
    lines = _gh("api", "--paginate", f"repos/{repo}/commits/{sealed_sha}/check-runs?per_page=100",
                "--jq", ".check_runs[] | tojson").splitlines()
    checks = [json.loads(l) for l in lines if l.strip()]
    statuses = json.loads(_gh("api", f"repos/{repo}/commits/{sealed_sha}/status")).get("statuses", [])
    q = ("query($o:String!,$n:String!,$p:Int!){repository(owner:$o,name:$n){pullRequest(number:$p)"
         "{reviewThreads(first:100){nodes{isResolved path}}}}}")
    threads = json.loads(_gh("api", "graphql", "-f", f"query={q}", "-f", f"o={owner}", "-f", f"n={name}",
                             "-F", f"p={number}"))["data"]["repository"]["pullRequest"]["reviewThreads"]["nodes"]
    files = _gh("api", "--paginate", f"repos/{repo}/pulls/{number}/files?per_page=100",
                "--jq", ".[].filename").splitlines()
    return {"pr": pr, "checks": checks, "statuses": statuses, "threads": threads, "files": files}


def merge(repo: str, number: int, sealed_sha: str) -> dict:
    """Squash-merge pinned to the sealed sha: GitHub refuses if the head moved."""
    return json.loads(_gh("api", "-X", "PUT", f"repos/{repo}/pulls/{number}/merge",
                          "-f", "merge_method=squash", "-f", f"sha={sealed_sha}"))
