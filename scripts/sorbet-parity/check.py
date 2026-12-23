#!/usr/bin/env python3
"""Judge a parity run (results.json from harness.py) against expected.json.

Exit codes:
  0  the run matches expected.json exactly
  1  WORSE: a rule below fired (or --record refused)
  2  BETTER only: itaruby gained a proven bug-side diagnostic or lost an
     ok-side one; re-record with --record in the same change (slack is debt,
     not margin)

Rules, each printed by name when it fires:
  tool-failure        a command did not answer: Sorbet, MRI or ita exited
                      outside its answering set (Sorbet {0, 100}, MRI and ita
                      {0, 1}), timed out, or has no recorded status; Sorbet
                      wrote a line without an srb.help code, or ita a line
                      that is not a diagnostic, or exited 1 without an error
                      (or 0 with one). MRI's verdict is its exit status alone.
  mri-ok-clean        every `ok`/`ok_s` variant MRI runs must exit 0
  mri-bug-truth       a `bug`/`bug_s` variant raises or runs clean as recorded
  srb-drift           Sorbet's codes per variant are as recorded (pins 0.6.13437)
  new-fp              a diagnostic on an ok/ok_s variant that was not recorded
  lost-recall         a recorded diagnostic on a bug/bug_s variant is gone
  unproved-gain       a new diagnostic on a bug/bug_s variant MRI does not
                      prove (it runs clean, or MRI does not run that probe)
  missing-evidence    a recorded probe/variant/leg is absent from the run
  unrecorded          a probe or variant in the run that is not recorded
  gained-recall       (BETTER) a new diagnostic on a bug/bug_s variant MRI
                      proves raises
  fixed-fp            (BETTER) a recorded ok-side diagnostic is gone

A `bug` variant is the incorrect program; MRI running it clean only says the
runtime did not catch it (an RBS `#:` contract, a sig on a method nobody
calls), so a diagnostic there is accepted only when a person proved it:
`--record --accept-unproved <probe>`.

--record writes expected.json from the run. It refuses while any WORSE rule
but `unrecorded` fires against the current expected.json: recording blesses
gains and new probes, never a regression or a moved ground truth. To change
or remove a probe, delete its entry from expected.json in the same change.
"""
import argparse, json, sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
LEGS = ("ita", "ita_cw")
ANSWERED = (0, 1)
SRB_ANSWERED = (0, 100)  # Sorbet 0.6.13437 exits 100 when it reports errors (measured 2026-12-23)


def srb_codes(lines):
    return sorted(l.rsplit("srb.help/", 1)[1].split()[0].rstrip(")") for l in lines)


def digest_variant(r):
    v, fail = {}, []
    for leg in LEGS:
        if leg not in r:
            continue
        # ita exits 1 exactly when it reports an error (measured on 1596 runs, 2026-12-23).
        rc = r.get(f"{leg}_rc", "absent")
        if rc not in ANSWERED or any("code" not in d or "severity" not in d for d in r[leg]) \
                or (rc == 1) != any(d.get("severity") == "error" for d in r[leg]):
            fail.append(leg)
        else:
            v[leg] = [list(x) for x in sorted({(d["code"], d.get("line")) for d in r[leg]})]
    if "srb" in r:
        if r.get("srb_rc", "absent") not in SRB_ANSWERED or any("srb.help/" not in l for l in r["srb"]):
            fail.append("srb")
        else:
            v["srb"] = srb_codes(r["srb"])
    if "mri" in r:
        rc = r["mri"].get("rc", "absent")
        if rc in ANSWERED:
            v["mri"] = "clean" if rc == 0 else "raises"
        else:
            fail.append("mri")
    if fail:
        v["fail"] = sorted(fail)
    return v


def digest(results):
    return {name: {var: digest_variant(r) for var, r in sorted(rec.items())
                   if var not in ("group", "note") and isinstance(r, dict)}
            for name, rec in sorted(results.items())}


def judge(expected, run, accept=frozenset()):
    worse, better = [], []

    def new_bug_diag(name, var, leg, d, got):
        msg = f"{name}/{var}/{leg}: +{d[0]} line {d[1]}"
        if got.get("mri") == "raises":
            better.append(("gained-recall", msg))
        elif name in accept:
            better.append(("gained-recall", msg + " (accepted unproved)"))
        else:
            worse.append(("unproved-gain", msg + f" (MRI {got.get('mri', 'not run')})"))

    for name, probe in run.items():
        for var, got in probe.items():
            for leg in got.get("fail", []):
                worse.append(("tool-failure", f"{name}/{var}/{leg}: the command did not answer"))
            if var.startswith("ok") and got.get("mri") == "raises":
                worse.append(("mri-ok-clean", f"{name}/{var}: MRI raised"))
        want_probe = expected.get(name)
        if want_probe is None:
            worse.append(("unrecorded", f"{name}: probe in the run but not recorded"))
        for var, got in probe.items():
            if want_probe is not None and var in want_probe:
                continue
            if want_probe is not None:
                worse.append(("unrecorded", f"{name}/{var}: variant in the run but not recorded"))
            if var.startswith("bug"):
                for leg in LEGS:
                    for d in got.get(leg, []):
                        new_bug_diag(name, var, leg, tuple(d), got)

    for name, probe in expected.items():
        got_probe = run.get(name)
        if got_probe is None:
            worse.append(("missing-evidence", f"{name}: probe absent from the run"))
            continue
        for var, want in probe.items():
            got = got_probe.get(var)
            if got is None:
                worse.append(("missing-evidence", f"{name}/{var}: variant absent"))
                continue
            failed = set(got.get("fail", []))
            for k in ("mri", "srb") + LEGS:
                if k in want and k not in got and k not in failed:
                    worse.append(("missing-evidence", f"{name}/{var}/{k}: leg absent"))
            if var.startswith("bug") and "mri" in want and "mri" in got and got["mri"] != want["mri"]:
                worse.append(("mri-bug-truth", f"{name}/{var}: MRI {got['mri']}, recorded {want['mri']}"))
            if "srb" in want and "srb" in got and got["srb"] != want["srb"]:
                worse.append(("srb-drift", f"{name}/{var}: srb {got['srb']}, recorded {want['srb']}"))
            for leg in LEGS:
                if leg not in want or leg not in got:
                    continue
                w, g = {tuple(x) for x in want[leg]}, {tuple(x) for x in got[leg]}
                for d in sorted(g - w, key=str):
                    if var.startswith("ok"):
                        worse.append(("new-fp", f"{name}/{var}/{leg}: +{d[0]} line {d[1]}"))
                    else:
                        new_bug_diag(name, var, leg, d, got)
                for d in sorted(w - g, key=str):
                    (better if var.startswith("ok") else worse).append(
                        ("fixed-fp" if var.startswith("ok") else "lost-recall", f"{name}/{var}/{leg}: -{d[0]} line {d[1]}"))
    return worse, better


def main(argv=None):
    ap = argparse.ArgumentParser()
    ap.add_argument("--results", required=True, type=Path)
    ap.add_argument("--expected", default=HERE / "expected.json", type=Path)
    ap.add_argument("--record", action="store_true")
    ap.add_argument("--accept-unproved", action="append", default=[], metavar="PROBE",
                    help="with --record: a person proved this probe's bug-side diagnostic")
    a = ap.parse_args(argv)
    if a.accept_unproved and not a.record:
        ap.error("--accept-unproved only applies to --record")
    run = digest(json.loads(a.results.read_text()))
    old = json.loads(a.expected.read_text()) if a.expected.exists() else {}
    worse, better = judge(old, run, frozenset(a.accept_unproved))
    if a.record:
        blocking = [m for m in worse if m[0] != "unrecorded"]
        for rule, msg in blocking:
            print(f"WORSE {rule}: {msg}")
        if blocking:
            print("refusing to record: a recording blesses gains and new probes, never a regression")
            return 1
        a.expected.write_text(json.dumps(run, indent=1, sort_keys=True) + "\n")
        print(f"recorded {len(run)} probes into {a.expected}")
        return 0
    for rule, msg in worse:
        print(f"WORSE {rule}: {msg}")
    for rule, msg in better:
        print(f"BETTER {rule}: {msg}")
    print(f"RESULT: {'WORSE' if worse else 'BETTER' if better else 'MATCH'} "
          f"({len(run)} probes, {len(worse)} worse, {len(better)} better)")
    return 1 if worse else 2 if better else 0


if __name__ == "__main__":
    sys.exit(main())
