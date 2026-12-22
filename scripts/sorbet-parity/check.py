#!/usr/bin/env python3
"""Judge a parity run (results.json from harness.py) against expected.json.

Exit codes:
  0  the run matches expected.json exactly
  1  WORSE: a row regressed or the ground truth moved (see the rule names)
  2  BETTER only: itaruby gained a bug-side diagnostic or lost an ok-side one;
     re-record with --record in the same change (slack is debt, not margin)

Rules, each printed by name when it fires:
  mri-ok-clean        every `ok` variant MRI runs must exit 0
  mri-bug-truth       a `bug` variant raises or runs clean exactly as recorded
                      (a runs-clean bug is a RUNTIME-GAP row, recorded as such)
  srb-drift           Sorbet's codes per variant are as recorded (pins 0.6.13437)
  new-fp              a diagnostic on an ok/ok_s variant that was not recorded
  lost-recall         a recorded diagnostic on a bug/bug_s variant is gone
  missing-evidence    a recorded probe/variant/leg is absent from the run
  gained-recall       (BETTER) a new diagnostic on a bug/bug_s variant
  fixed-fp            (BETTER) a recorded ok-side diagnostic is gone

--record writes expected.json from the run, and refuses while any MRI rule
fails: an expectation recorded over a broken probe is a false contract.
"""
import argparse, json, sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
LEGS = ("ita", "ita_cw")


def srb_codes(lines):
    out = []
    for l in lines:
        tail = l.rsplit("srb.help/", 1)
        if len(tail) == 2:
            out.append(tail[1].split()[0].rstrip(")"))
    return sorted(out)


def digest(results):
    exp = {}
    for name, rec in sorted(results.items()):
        probe = {}
        for var, r in sorted(rec.items()):
            if var in ("group", "note") or not isinstance(r, dict):
                continue
            v = {leg: sorted({(d.get("code"), d.get("line")) for d in r.get(leg, [])}) for leg in LEGS if leg in r}
            v = {leg: [list(x) for x in diags] for leg, diags in v.items()}
            if "srb" in r:
                v["srb"] = srb_codes(r["srb"])
            if "mri" in r:
                v["mri"] = "clean" if r["mri"]["rc"] == 0 else "raises"
            probe[var] = v
        exp[name] = probe
    return exp


def judge(expected, run):
    worse, better = [], []
    for name in sorted(set(run) - set(expected)):
        worse.append(("missing-evidence", f"{name}: probe in the run but not recorded"))
    for name, probe in run.items():
        for var, v in probe.items():
            if var.startswith("ok") and v.get("mri") == "raises":
                worse.append(("mri-ok-clean", f"{name}/{var}: MRI raised"))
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
            if "mri" in want and var.startswith("bug") and got.get("mri") != want["mri"]:
                worse.append(("mri-bug-truth", f"{name}/{var}: MRI {got.get('mri')}, recorded {want['mri']}"))
            if "srb" in want and got.get("srb") != want["srb"]:
                worse.append(("srb-drift", f"{name}/{var}: srb {got.get('srb')}, recorded {want['srb']}"))
            for leg in LEGS:
                if leg not in want:
                    continue
                if leg not in got:
                    worse.append(("missing-evidence", f"{name}/{var}/{leg}: leg absent"))
                    continue
                w, g = {tuple(x) for x in want[leg]}, {tuple(x) for x in got[leg]}
                for d in sorted(g - w, key=str):
                    (worse if var.startswith("ok") else better).append(
                        ("new-fp" if var.startswith("ok") else "gained-recall", f"{name}/{var}/{leg}: +{d[0]} line {d[1]}"))
                for d in sorted(w - g, key=str):
                    (better if var.startswith("ok") else worse).append(
                        ("fixed-fp" if var.startswith("ok") else "lost-recall", f"{name}/{var}/{leg}: -{d[0]} line {d[1]}"))
    return worse, better


def main(argv=None):
    ap = argparse.ArgumentParser()
    ap.add_argument("--results", required=True, type=Path)
    ap.add_argument("--expected", default=HERE / "expected.json", type=Path)
    ap.add_argument("--record", action="store_true")
    a = ap.parse_args(argv)
    run = digest(json.loads(a.results.read_text()))
    if a.record:
        broken = [m for m in judge(run, run)[0] if m[0] == "mri-ok-clean"]
        for rule, msg in broken:
            print(f"WORSE {rule}: {msg}")
        if broken:
            print("refusing to record over broken probes")
            return 1
        a.expected.write_text(json.dumps(run, indent=1, sort_keys=True) + "\n")
        print(f"recorded {len(run)} probes into {a.expected}")
        return 0
    worse, better = judge(json.loads(a.expected.read_text()), run)
    for rule, msg in worse:
        print(f"WORSE {rule}: {msg}")
    for rule, msg in better:
        print(f"BETTER {rule}: {msg}")
    print(f"RESULT: {'WORSE' if worse else 'BETTER' if better else 'MATCH'} "
          f"({len(run)} probes, {len(worse)} worse, {len(better)} better)")
    return 1 if worse else 2 if better else 0


if __name__ == "__main__":
    sys.exit(main())
