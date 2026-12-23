#!/usr/bin/env python3
"""Sorbet-parity probe harness. Writes probes/<name>/{bug,ok,bug_s,ok_s}/,
runs sorbet (pinned 0.6.13437 static, unsuffixed variants only), MRI +
sorbet-runtime and `ita check` (with and without the Gemfile) on every
variant, and records results.json with every command's exit status, so
check.py can tell a tool failure from a clean run. Probe definitions live in
probes_def.py."""
import json, os, re, shutil, subprocess, sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
ROOT = Path(os.environ.get("PARITY_OUT", HERE.parents[1] / "target/sorbet-parity"))
ITA = Path(os.environ.get("ITA_BIN", HERE.parents[1] / "target/release/ita"))
SORBET = Path(os.environ.get("SORBET_BIN", Path.home() / ".local/share/mise/installs/ruby/3.4.2/lib/ruby/gems/3.4.0/gems/sorbet-static-0.6.13437-universal-darwin/libexec/sorbet"))
GEMFILE = 'source "https://rubygems.org"\ngem "sorbet-runtime"\n'
LOCK = ("GEM\n  remote: https://rubygems.org/\n  specs:\n    sorbet-runtime (0.6.13437)\n\n"
        "PLATFORMS\n  ruby\n\nDEPENDENCIES\n  sorbet-runtime\n")

SIG_LINE = re.compile(r'^\s*(sig\b.*|T::Sig::WithoutRuntime\.sig.*|extend T::Sig|extend T::Helpers|'
                      r'abstract!|interface!|sealed!|final!|requires_ancestor\b.*)\s*$')
UNWRAP = ("T.let(", "T.cast(", "T.must(", "T.must_because(", "T.assert_type!(", "T.unsafe(")


def unwrap_calls(src):
    for name in UNWRAP:
        while True:
            i = src.find(name)
            if i < 0:
                break
            j = i + len(name); depth = 1; k = j; first_end = None
            while k < len(src) and depth:
                ch = src[k]
                if ch in "([{": depth += 1
                elif ch in ")]}":
                    depth -= 1
                elif ch == "," and depth == 1 and first_end is None:
                    first_end = k
                k += 1
            inner_end = first_end if first_end is not None else k - 1
            if name == "T.must_because(":  # its reason block goes with it
                b = k
                while b < len(src) and src[b] == " ":
                    b += 1
                if b < len(src) and src[b] == "{":
                    depth, b = 1, b + 1
                    while b < len(src) and depth:
                        depth += {"{": 1, "}": -1}.get(src[b], 0)
                        b += 1
                    k = b
            src = src[:i] + src[j:inner_end].strip() + src[k:]
    return src


def strip(src):
    out = []
    for line in src.splitlines():
        if SIG_LINE.match(line):
            continue
        line = re.sub(r'\s*#:.*$', '', line)
        out.append(line)
    return unwrap_calls("\n".join(out) + "\n")


def header(sigil):
    return f"# typed: {sigil}\nrequire \"sorbet-runtime\"\n"


def materialize(d, files, sigil, stripped, config):
    if d.exists():
        shutil.rmtree(d)
    d.mkdir(parents=True)
    (d / "Gemfile").write_text(GEMFILE)
    (d / "Gemfile.lock").write_text(LOCK)
    for rel, body in files.items():
        if stripped and rel.endswith(".rbi"):
            continue
        p = d / rel
        p.parent.mkdir(parents=True, exist_ok=True)
        if rel.endswith(".rb"):
            body = header(sigil) + body
            if stripped:
                body = strip(body)
        p.write_text(body)
    (d / "sorbet").mkdir(exist_ok=True)
    (d / "sorbet/config").write_text(config)


# The flow probes branch on ENV.key?("NOPE_Q") so that inference sees a union
# while the runtime takes one known arm; the caller's environment never
# decides which arm that is.
CHILD_ENV = {k: v for k, v in os.environ.items() if k != "NOPE_Q"}


def run(cmd, cwd, timeout=30, split=False):
    """(exit status, output), or (status, stdout, stderr) with `split`. A
    timeout is status None: no command ran to an answer, and check.py reports
    it as a tool failure, never as a raise."""
    try:
        r = subprocess.run(cmd, cwd=cwd, capture_output=True, text=True, timeout=timeout, env=CHILD_ENV)
        return (r.returncode, r.stdout, r.stderr) if split else (r.returncode, r.stdout + r.stderr)
    except subprocess.TimeoutExpired:
        return (None, "", "TIMEOUT") if split else (None, "TIMEOUT")


def srb_codes(out):
    return [f"{m.group(1)}:{m.group(2)}" for m in re.finditer(r'^\./?(?:\S+?):(\d+): .*?srb\.help/(\d+)', out, re.M)
            ] and [f"L{m.group(1)}:{m.group(2)}" for m in re.finditer(r'^\S+?:(\d+): .*?https://srb\.help/(\d+)', out, re.M)]


def srb_msgs(out):
    return [l for l in out.splitlines() if "srb.help" in l]


def ita_diags(out):
    """Every non-empty stdout line: `ita check --format=json` writes only
    diagnostics there, so any other line is kept as {"raw": ...} for check.py
    to reject as a tool failure. Its stderr carries notes such as `itaruby:
    discovered ./sorbet/rbi`; a crash there also shows in the exit status."""
    res = []
    for l in out.splitlines():
        l = l.strip()
        if not l:
            continue
        try:
            d = json.loads(l)
        except ValueError:
            d = None
        res.append(d if isinstance(d, dict) else {"raw": l})
    return res


def main(only=None):
    ROOT.mkdir(parents=True, exist_ok=True)
    sys.path.insert(0, str(HERE))
    import importlib, probes_def
    importlib.reload(probes_def)
    results = {}
    rp = ROOT / "results.json"
    # A full run starts empty, so a renamed or removed probe never survives as stale evidence.
    if only and rp.exists():
        results = json.loads(rp.read_text())
    for p in probes_def.PROBES:
        name = p["name"]
        if only and name not in only:
            continue
        sigil = p.get("sigil", "true")
        config = p.get("config", "--dir=.\n")
        rec = {"group": p.get("group"), "note": p.get("note", "")}
        for var in ("bug", "ok"):
            if var not in p:
                continue
            for stripped in ((False, True) if p.get("strip", True) else (False,)):
                key = var + ("_s" if stripped else "")
                d = ROOT / "probes" / name / key
                materialize(d, p[var], sigil, stripped, config)
                r = {}
                if not stripped:
                    rc, out = run([str(SORBET)], d)
                    r["srb_rc"] = rc
                    r["srb"] = srb_msgs(out) or ([out.strip()[-300:]] if rc != 0 else [])
                if p.get("mri", True):
                    rc, out = run(["ruby", "-r" + str(HERE / "pin_runtime.rb"), p.get("entry", "main.rb")], d, 15)
                    lines = [l for l in out.splitlines() if l.strip()]
                    r["mri"] = {"rc": rc, "out": lines[:3]}
                rc, out, err = run([str(ITA), "check", "--format=json", "."], d, split=True)
                r["ita_rc"] = rc
                r["ita"] = ita_diags(out)
                if err.strip():
                    r["ita_stderr"] = err[-400:]
                # closed world: same tree without Gemfile/Gemfile.lock (core E0101 needs it)
                cw = d.parent / (key + "_cw")
                if cw.exists():
                    shutil.rmtree(cw)
                shutil.copytree(d, cw, ignore=shutil.ignore_patterns("Gemfile", "Gemfile.lock", "RESULT.json"))
                rc, out, err = run([str(ITA), "check", "--format=json", "."], cw, split=True)
                r["ita_cw_rc"] = rc
                r["ita_cw"] = ita_diags(out)
                if err.strip():
                    r["ita_cw_stderr"] = err[-400:]
                (d / "RESULT.json").write_text(json.dumps(r, indent=1))
                rec[key] = r
        results[name] = rec
        print(name, "done", flush=True)
    rp.write_text(json.dumps(results, indent=1))


if __name__ == "__main__":
    main(set(sys.argv[1:]) or None)
