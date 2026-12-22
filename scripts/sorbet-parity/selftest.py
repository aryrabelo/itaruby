#!/usr/bin/env python3
"""Two-sided proof of check.py, offline (no sorbet, no ita, no MRI).

Builds a small synthetic results.json, records it, and then:
  - the unchanged run must MATCH (exit 0, no rule fires);
  - each mutant must be accused by its NAMED rule with the expected exit.
A mutant accused by a different rule counts as a failure, not a pass.
"""
import copy, io, json, sys, tempfile
from contextlib import redirect_stdout
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import check  # noqa: E402

D = lambda code, line: {"code": code, "line": line, "message": "m"}
BASE = {
    "contract": {"group": "sig", "note": "",
                 "bug": {"srb": ["main.rb:8: x https://srb.help/7002"], "mri": {"rc": 1, "out": []},
                         "ita": [D("E0103", 8)], "ita_cw": [D("E0103", 8)]},
                 "ok": {"srb": [], "mri": {"rc": 0, "out": []}, "ita": [], "ita_cw": []},
                 "bug_s": {"ita": [], "ita_cw": []},
                 "ok_s": {"ita": [D("E0101", 3)], "ita_cw": []}},
    "gap": {"group": "flow", "note": "",
            "bug": {"srb": ["main.rb:3: y https://srb.help/7003"], "mri": {"rc": 0, "out": []},
                    "ita": [], "ita_cw": []},
            "ok": {"srb": [], "mri": {"rc": 0, "out": []}, "ita": [], "ita_cw": []}},
}


def m_new_fp(r): r["contract"]["ok"]["ita"].append(D("E0101", 5))
def m_lost_recall(r): r["contract"]["bug"]["ita_cw"] = []
def m_mri_ok(r): r["gap"]["ok"]["mri"]["rc"] = 1
def m_gap_raises(r): r["gap"]["bug"]["mri"]["rc"] = 1
def m_bug_clean(r): r["contract"]["bug"]["mri"]["rc"] = 0
def m_srb(r): r["contract"]["bug"]["srb"] = []
def m_missing_probe(r): del r["gap"]
def m_missing_leg(r): del r["contract"]["ok"]["ita_cw"]
def m_extra_probe(r): r["fresh"] = copy.deepcopy(r["gap"])
def m_gained(r): r["gap"]["bug"]["ita"].append(D("E0101", 3))
def m_fixed_fp(r): r["contract"]["ok_s"]["ita"] = []


CASES = [  # (name, mutant, expected exit, rule that must fire)
    ("unchanged", None, 0, None),
    ("new-fp", m_new_fp, 1, "WORSE new-fp"),
    ("lost-recall", m_lost_recall, 1, "WORSE lost-recall"),
    ("mri-ok-clean", m_mri_ok, 1, "WORSE mri-ok-clean"),
    ("gap-bug-starts-raising", m_gap_raises, 1, "WORSE mri-bug-truth"),
    ("bug-starts-running-clean", m_bug_clean, 1, "WORSE mri-bug-truth"),
    ("srb-drift", m_srb, 1, "WORSE srb-drift"),
    ("missing-probe", m_missing_probe, 1, "WORSE missing-evidence"),
    ("missing-leg", m_missing_leg, 1, "WORSE missing-evidence"),
    ("unrecorded-probe", m_extra_probe, 1, "WORSE missing-evidence"),
    ("gained-recall", m_gained, 2, "BETTER gained-recall"),
    ("fixed-fp", m_fixed_fp, 2, "BETTER fixed-fp"),
]


def run(args):
    buf = io.StringIO()
    with redirect_stdout(buf):
        rc = check.main(args)
    return rc, buf.getvalue()


def main():
    failed = 0
    with tempfile.TemporaryDirectory() as t:
        t = Path(t)
        exp, res = t / "expected.json", t / "results.json"
        res.write_text(json.dumps(BASE))
        rc, out = run(["--results", str(res), "--expected", str(exp), "--record"])
        if rc != 0:
            print("FAIL record:", out); return 1
        broken = copy.deepcopy(BASE); m_mri_ok(broken)
        res.write_text(json.dumps(broken))
        rc, out = run(["--results", str(res), "--expected", str(t / "x.json"), "--record"])
        ok = rc == 1 and "refusing to record" in out and not (t / "x.json").exists()
        print(("PASS" if ok else "FAIL"), "record-refuses-broken-probe"); failed += not ok
        for name, mut, want_rc, rule in CASES:
            r = copy.deepcopy(BASE)
            if mut:
                mut(r)
            res.write_text(json.dumps(r))
            rc, out = run(["--results", str(res), "--expected", str(exp)])
            lines = [l for l in out.splitlines() if l.startswith(("WORSE", "BETTER"))]
            if rule is None:
                ok = rc == 0 and not lines
            else:
                ok = rc == want_rc and bool(lines) and all(l.startswith(rule) for l in lines)
            print(("PASS" if ok else "FAIL"), name, f"(exit {rc})", "" if ok else out)
            failed += not ok
    print(f"RESULT: {'FAIL' if failed else 'PASS'} ({len(CASES) + 1} cases, {failed} failed)")
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
