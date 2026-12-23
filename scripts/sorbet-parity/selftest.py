#!/usr/bin/env python3
"""Two-sided proof of check.py, offline (no sorbet, no ita, no MRI).

Builds a small synthetic results.json, records it, and then:
  - the unchanged run must MATCH (exit 0, no rule fires);
  - each judge mutant must be accused by its NAMED rule with the expected exit;
  - each record case must be refused (expected.json untouched) or written.
A mutant accused by a different rule counts as a failure, not a pass.
"""
import copy, io, json, sys, tempfile
from contextlib import redirect_stderr, redirect_stdout
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import check  # noqa: E402

D = lambda code, line: {"code": code, "line": line, "message": "m", "severity": "error"}
CLEAN, RAISES = {"rc": 0, "out": []}, {"rc": 1, "out": []}


def var(ita=(), ita_cw=(), mri=None, srb=None):
    r = {"ita": list(ita), "ita_rc": 1 if ita else 0, "ita_cw": list(ita_cw), "ita_cw_rc": 1 if ita_cw else 0}
    if mri is not None:
        r["mri"] = copy.deepcopy(mri)
    if srb is not None:
        r["srb"], r["srb_rc"] = list(srb), 100 if srb else 0
    return r


BASE = {
    # a sig contract MRI proves: bug raises, ok and both stripped variants run clean
    "contract": {"group": "sig", "note": "",
                 "bug": var([D("E0103", 8)], [D("E0103", 8)], RAISES, ["main.rb:8: x https://srb.help/7002"]),
                 "ok": var(mri=CLEAN, srb=[]),
                 "bug_s": var(mri=CLEAN),
                 "ok_s": var([D("E0101", 3)], mri=CLEAN)},
    # a runtime gap: the bug runs clean, nothing accuses it
    "gap": {"group": "flow", "note": "",
            "bug": var(mri=CLEAN, srb=["main.rb:3: y https://srb.help/7003"]),
            "ok": var(mri=CLEAN, srb=[])},
}


def m_new_fp(r): r["contract"]["ok"]["ita"].append(D("E0101", 5)); r["contract"]["ok"]["ita_rc"] = 1
def m_lost_recall(r): r["contract"]["bug"]["ita_cw"] = []; r["contract"]["bug"]["ita_cw_rc"] = 0
def m_mri_ok(r): r["gap"]["ok"]["mri"]["rc"] = 1
def m_mri_ok_s(r): r["contract"]["ok_s"]["mri"]["rc"] = 1
def m_gap_raises(r): r["gap"]["bug"]["mri"]["rc"] = 1
def m_bug_clean(r): r["contract"]["bug"]["mri"]["rc"] = 0
def m_bug_s_raises(r): r["contract"]["bug_s"]["mri"]["rc"] = 1
def m_srb(r): r["contract"]["bug"]["srb"] = []; r["contract"]["bug"]["srb_rc"] = 0
def m_missing_probe(r): del r["gap"]
def m_missing_leg(r): del r["contract"]["ok"]["ita_cw"]
def m_missing_mri_ok(r): del r["gap"]["ok"]["mri"]
def m_missing_srb(r): del r["contract"]["bug"]["srb"]
def m_extra_probe(r): r["fresh"] = copy.deepcopy(r["gap"])
def m_extra_proven_probe(r): r["fresh"] = copy.deepcopy(r["contract"])
def m_extra_variant(r): r["gap"]["bug_s"] = var(mri=CLEAN)
def m_srb_crash(r): r["contract"]["bug"]["srb"] = ["Segmentation fault"]; r["contract"]["bug"]["srb_rc"] = 139
def m_srb_no_url(r): r["contract"]["ok"]["srb"] = ["sorbet: unexpected error"]
def m_ita_crash(r): r["contract"]["bug"]["ita"] = []; r["contract"]["bug"]["ita_rc"] = 101
def m_ita_garbage(r): r["contract"]["ok"]["ita_cw"] = [{"raw": "{not json"}]
def m_ita_no_status(r): del r["contract"]["ok_s"]["ita_rc"]
def m_ita_exit1_silent(r): r["contract"]["ok"]["ita_rc"] = 1
def m_ita_exit0_error(r): r["contract"]["bug"]["ita_cw_rc"] = 0
def m_ita_no_severity(r): del r["contract"]["bug"]["ita"][0]["severity"]
def m_mri_timeout(r): r["gap"]["bug"]["mri"]["rc"] = None
def m_gained(r): r["contract"]["bug"]["ita"].append(D("E0101", 2))
def m_unproved(r): r["gap"]["bug"]["ita"].append(D("E0101", 3)); r["gap"]["bug"]["ita_rc"] = 1
def m_unproved_new_probe(r): r["fresh"] = copy.deepcopy(r["gap"]); m_unproved({"gap": r["fresh"]})
def m_fixed_fp(r): r["contract"]["ok_s"]["ita"] = []; r["contract"]["ok_s"]["ita_rc"] = 0


JUDGE = [  # (name, mutant, expected exit, rule that must fire)
    ("unchanged", None, 0, None),
    ("new-fp", m_new_fp, 1, "WORSE new-fp"),
    ("lost-recall", m_lost_recall, 1, "WORSE lost-recall"),
    ("mri-ok-clean", m_mri_ok, 1, "WORSE mri-ok-clean"),
    ("mri-ok-clean-stripped", m_mri_ok_s, 1, "WORSE mri-ok-clean"),
    ("gap-bug-starts-raising", m_gap_raises, 1, "WORSE mri-bug-truth"),
    ("bug-starts-running-clean", m_bug_clean, 1, "WORSE mri-bug-truth"),
    ("stripped-bug-starts-raising", m_bug_s_raises, 1, "WORSE mri-bug-truth"),
    ("srb-drift", m_srb, 1, "WORSE srb-drift"),
    ("missing-probe", m_missing_probe, 1, "WORSE missing-evidence"),
    ("missing-leg", m_missing_leg, 1, "WORSE missing-evidence"),
    ("missing-mri-on-ok", m_missing_mri_ok, 1, "WORSE missing-evidence"),
    ("missing-srb", m_missing_srb, 1, "WORSE missing-evidence"),
    ("unrecorded-probe", m_extra_probe, 1, "WORSE unrecorded"),
    ("unrecorded-variant", m_extra_variant, 1, "WORSE unrecorded"),
    ("srb-crash", m_srb_crash, 1, "WORSE tool-failure"),
    ("srb-output-without-codes", m_srb_no_url, 1, "WORSE tool-failure"),
    ("ita-crash", m_ita_crash, 1, "WORSE tool-failure"),
    ("ita-garbage-output", m_ita_garbage, 1, "WORSE tool-failure"),
    ("ita-no-status", m_ita_no_status, 1, "WORSE tool-failure"),
    ("ita-exit-1-without-error", m_ita_exit1_silent, 1, "WORSE tool-failure"),
    ("ita-exit-0-with-error", m_ita_exit0_error, 1, "WORSE tool-failure"),
    ("ita-diagnostic-without-severity", m_ita_no_severity, 1, "WORSE tool-failure"),
    ("mri-timeout", m_mri_timeout, 1, "WORSE tool-failure"),
    ("unproved-gain", m_unproved, 1, "WORSE unproved-gain"),
    ("gained-recall", m_gained, 2, "BETTER gained-recall"),
    ("fixed-fp", m_fixed_fp, 2, "BETTER fixed-fp"),
]

RECORD = [  # (name, mutant, extra args, must write)
    ("record-refuses-broken-ok", m_mri_ok, [], False),
    ("record-refuses-bug-mri-drift", m_gap_raises, [], False),
    ("record-refuses-lost-recall", m_lost_recall, [], False),
    ("record-refuses-new-fp", m_new_fp, [], False),
    ("record-refuses-tool-failure", m_ita_crash, [], False),
    ("record-refuses-unproved-gain", m_unproved, [], False),
    ("record-refuses-unproved-in-new-probe", m_unproved_new_probe, [], False),
    ("record-accepts-named-unproved", m_unproved, ["--accept-unproved", "gap"], True),
    ("record-accepts-gain", m_gained, [], True),
    ("record-accepts-new-probe", m_extra_proven_probe, [], True),
]


def run(args):
    buf = io.StringIO()
    with redirect_stdout(buf), redirect_stderr(buf):
        try:
            rc = check.main(args)
        except SystemExit as e:
            rc = e.code
    return rc, buf.getvalue()


def main():
    failed = 0

    def report(ok, name, detail=""):
        nonlocal failed
        print(("PASS" if ok else "FAIL"), name, "" if ok else detail)
        failed += not ok

    with tempfile.TemporaryDirectory() as t:
        t = Path(t)
        exp, res = t / "expected.json", t / "results.json"
        res.write_text(json.dumps(BASE))
        rc, out = run(["--results", str(res), "--expected", str(exp), "--record"])
        if rc != 0:
            print("FAIL record:", out); return 1
        recorded = exp.read_text()
        for name, mut, want_rc, rule in JUDGE:
            r = copy.deepcopy(BASE)
            if mut:
                mut(r)
            res.write_text(json.dumps(r))
            rc, out = run(["--results", str(res), "--expected", str(exp)])
            lines = [l for l in out.splitlines() if l.startswith(("WORSE", "BETTER"))]
            ok = (rc == 0 and not lines) if rule is None else \
                (rc == want_rc and bool(lines) and all(l.startswith(rule) for l in lines))
            report(ok, f"{name} (exit {rc})", out)
        for name, mut, extra, writes in RECORD:
            r = copy.deepcopy(BASE); mut(r)
            res.write_text(json.dumps(r))
            target = t / f"{name}.json"
            target.write_text(recorded)
            rc, out = run(["--results", str(res), "--expected", str(target), "--record", *extra])
            written = target.read_text()
            # a written record must be exactly the run's digest, not merely different
            ok = (rc == 0 and json.loads(written) == check.digest(r)) if writes else \
                (rc == 1 and written == recorded and "refusing to record" in out)
            report(ok, f"{name} (exit {rc})", out)
        res.write_text(json.dumps(BASE))
        rc, out = run(["--results", str(res), "--expected", str(exp), "--accept-unproved", "gap"])
        report(rc == 2 and "only applies to --record" in out, "accept-unproved-needs-record", out)
    total = len(JUDGE) + len(RECORD) + 1
    print(f"RESULT: {'FAIL' if failed else 'PASS'} ({total} cases, {failed} failed)")
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
