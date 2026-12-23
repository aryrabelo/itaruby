"""The only way model-written code runs: one command, as the shell user, under
macOS `sandbox-exec`, with no secrets.

Two layers, each with its own job:

  - The shell user (`SHELL_USER`, default `itaagent`, run through `sudo -n -u`)
    is a separate macOS account. Measured 2026-12-23 on macOS 27: a same-user
    process can read the exec-time environment of any other same-user process
    that is not an Apple platform binary (sysctl KERN_PROCARGS2), and no
    Seatbelt rule stops it; across users the same call fails with EINVAL. So
    the owner's tokens (the orchestrator's, the agent CLI's, every service the
    owner runs) are out of reach only for another user. Leftover processes are
    killed after every command (`reap`: `kill -KILL -1` as that user).
  - The Seatbelt profile (`profile`) scopes each command: no network at all;
    writes only in the command's root and temp dir, never in `<root>/.git`; no
    reads under the owner's home except the toolchains and the public corpora
    in `READ_ALLOW` (metadata stays readable, so path lookups work); no process
    information about other processes.

The environment is an allowlist (`bash_env`): no credential is in it, HOME is
the temp dir and cargo gets a CARGO_HOME of its own that links only the
owner's registry, never the owner's cargo config.

`preflight` proves the layers against the real system before a round starts;
round.py refuses to start without it. selftest.py drives `run` against the
real `sandbox-exec`.
"""
from __future__ import annotations

import os
import pwd
import secrets
import signal
import socket
import subprocess
import sys
import threading
import time
from pathlib import Path

SANDBOX_EXEC = "/usr/bin/sandbox-exec"
SUDO = "/usr/bin/sudo"
ENV = "/usr/bin/env"
BASH = "/bin/bash"
KILL = "/bin/kill"
TOOL_NAME = "mcp__sandbox__bash"
TIMEOUT_S = 1800
OUTPUT_LIMIT = 30000
NPROC = 512
# An empty value means "no shell user": the sandbox then runs as the owner,
# which only the self-test does; preflight refuses it, so no round runs so.
SHELL_USER = os.environ.get("ITA_AGENT_SHELL_USER", "itaagent") or None

# Keys the shell may inherit; everything else is dropped.
ENV_ALLOW = ("PATH", "LANG", "LC_ALL", "LC_CTYPE", "TERM", "RUSTUP_TOOLCHAIN")

# Owner-home subtrees the shell may read: toolchains and the public corpora.
READ_ALLOW = (".cargo/registry", ".cargo/git", ".rustup", ".local/share/mise",
              ".local/share/itaruby/public-corpora")


def owner_home() -> str:
    return os.path.realpath(os.path.expanduser("~"))


def _q(path: str) -> str:
    return '"' + path.replace("\\", "\\\\").replace('"', '\\"') + '"'


def profile(root: str, tmp: str, home: str, writes: list[str] | None = None) -> str:
    """The Seatbelt profile for one command. Paths are real paths: Seatbelt
    compares the resolved path of every file operation, and a later rule wins
    over an earlier one. `writes` narrows where the command may write inside
    the root (default: the whole root); the temp dir is always writable."""
    allow = " ".join(f"(subpath {_q(os.path.join(home, d))})" for d in READ_ALLOW)
    writable = " ".join(f"(subpath {_q(w)})" for w in ([root] if writes is None else writes))
    return "\n".join([
        "(version 1)",
        "(allow default)",
        "(deny network*)",
        "(deny file-write*)",
        f"(allow file-write* {writable} (subpath {_q(tmp)})"
        ' (literal "/dev/null") (literal "/dev/tty") (literal "/dev/dtracehelper"))',
        f"(deny file-write* (subpath {_q(os.path.join(root, '.git'))}))",
        f"(deny file-read* (subpath {_q(home)}))",
        f"(allow file-read-metadata (subpath {_q(home)}))",
        f"(allow file-read* {allow} (subpath {_q(root)}) (subpath {_q(tmp)}))",
        "(deny process-info* (target others))",
        "",
    ])


def bash_env(environ: dict[str, str], root: str, tmp: str, home: str,
             extra: dict[str, str] | None = None) -> dict[str, str]:
    env = {k: v for k, v in environ.items() if k in ENV_ALLOW}
    # An unreadable PATH entry would win the lookup and then fail to exec.
    readable = [os.path.join(home, d) for d in READ_ALLOW]
    env["PATH"] = ":".join(p for p in env.get("PATH", "/usr/bin:/bin").split(":")
                           if not (p == home or p.startswith(home + "/"))
                           or any(p == r or p.startswith(r + "/") for r in readable))
    env.update(HOME=tmp, TMPDIR=tmp, CARGO_HOME=os.path.join(tmp, "cargo-home"),
               RUSTUP_HOME=os.path.join(home, ".rustup"), CARGO_TARGET_DIR=os.path.join(root, "target"),
               CARGO_NET_OFFLINE="true", PYTHONDONTWRITEBYTECODE="1",
               # The trees belong to the owner; git refuses another user's repo otherwise.
               GIT_CONFIG_COUNT="1", GIT_CONFIG_KEY_0="safe.directory", GIT_CONFIG_VALUE_0="*")
    env.update(extra or {})
    return env


def prepare_tmp(tmp: str, home: str) -> None:
    """CARGO_HOME for the shell: the owner's registry and git checkouts, linked,
    and nothing else (the owner's config.toml stays out of reach)."""
    # The temp dir is the model's: never follow anything it may have planted.
    ch = Path(tmp) / "cargo-home"
    if ch.is_symlink() or (ch.exists() and not ch.is_dir()):
        raise RuntimeError(f"refusing {ch}: not a plain directory")
    ch.mkdir(exist_ok=True)
    for d in ("registry", "git"):
        link, want = ch / d, os.path.join(home, ".cargo", d)
        if link.is_symlink() and os.readlink(link) == want:
            continue
        if link.is_symlink() or link.exists():
            raise RuntimeError(f"refusing {link}: not the link to {want}")
        link.symlink_to(want)


def argv(command: str, root: str, tmp: str, home: str, user: str | None, env: dict[str, str],
         writes: list[str] | None = None) -> list[str]:
    if user:
        command = f"ulimit -u {NPROC} || exit 97\n{command}"
    inner = [ENV, "-i", *[f"{k}={v}" for k, v in sorted(env.items())], BASH, "-c", command]
    sb = [SANDBOX_EXEC, "-p", profile(root, tmp, home, writes), *inner]
    return [SUDO, "-n", "-u", user, *sb] if user else sb


def reap(user: str | None) -> None:
    """Kill every process of the shell user: nothing a command started outlives it."""
    if user:
        subprocess.run([SUDO, "-n", "-u", user, SANDBOX_EXEC, "-p", "(version 1)(allow default)",
                        KILL, "-KILL", "-1"], capture_output=True, check=False)


class _Bounded:
    """Head and tail of a stream, kept bounded while it is read."""

    def __init__(self, limit: int):
        self.half, self.head, self.tail, self.total = limit // 2, bytearray(), bytearray(), 0

    def drain(self, fd: int) -> None:
        for chunk in iter(lambda: os.read(fd, 65536), b""):
            self.total += len(chunk)
            room = self.half - len(self.head)
            if room > 0:
                self.head += chunk[:room]
                chunk = chunk[room:]
            if chunk:
                self.tail += chunk
                del self.tail[:-self.half]

    def text(self) -> str:
        head = self.head.decode(errors="replace")
        tail = self.tail.decode(errors="replace")
        if self.total <= len(self.head) + len(self.tail):
            return head + tail
        return f"{head}\n...[output cut: {self.total} bytes]...\n{tail}"


def run(command: str, root: Path, tmp: Path, environ: dict[str, str] | None = None,
        timeout: int = TIMEOUT_S, user: str | None = SHELL_USER, home: str | None = None,
        extra: dict[str, str] | None = None, limit: int = OUTPUT_LIMIT,
        writes: list[Path] | None = None) -> tuple[int | None, str]:
    """(exit status or None on timeout, combined and bounded output) of one command."""
    r, t = os.path.realpath(root), os.path.realpath(tmp)
    w = None if writes is None else [os.path.realpath(x) for x in writes]
    if w is not None and any(x != r and not x.startswith(r + "/") for x in w):
        raise ValueError(f"writes outside {r}: {w}")
    home = os.path.realpath(home or owner_home())
    prepare_tmp(t, home)
    env = bash_env(dict(os.environ if environ is None else environ), r, t, home, extra)
    p = subprocess.Popen(argv(command, r, t, home, user, env, w), cwd=r, stdin=subprocess.DEVNULL,
                         stdout=subprocess.PIPE, stderr=subprocess.STDOUT, start_new_session=True)
    buf = _Bounded(limit)
    reader = threading.Thread(target=buf.drain, args=(p.stdout.fileno(),), daemon=True)
    reader.start()
    try:
        rc = p.wait(timeout)
    except subprocess.TimeoutExpired:
        rc = None
    finally:
        try:
            os.killpg(p.pid, signal.SIGKILL)
        except (ProcessLookupError, PermissionError):
            pass
        reap(user)
        p.wait()
        reader.join(10)
        p.stdout.close()
    out = buf.text()
    return rc, out if rc is not None else f"{out}\n[timed out after {timeout}s]"


PROBE = r'''
import ctypes, os, socket, sys
pid, port, home = int(sys.argv[1]), int(sys.argv[2]), sys.argv[3]
print("user", os.popen("id -un").read().strip())
l = ctypes.CDLL(None, use_errno=True)
mib = (ctypes.c_int * 3)(1, 49, pid)
b = ctypes.create_string_buffer(1 << 20); n = ctypes.c_size_t(1 << 20)
r = l.sysctl(mib, 3, b, ctypes.byref(n), None, 0)
print("procargs", r, b"ITA_PREFLIGHT_MARKER" in b.raw[:n.value] if r == 0 else False)
try:
    socket.create_connection(("127.0.0.1", port), 3); print("network open")
except OSError:
    print("network closed")
try:
    os.listdir(home); print("home readable")
except OSError:
    print("home closed")
try:
    open(os.path.join(".git", "probe"), "w"); print("git writable")
except OSError:
    print("git closed")
'''


def environment_visible(pid: int, needle: bytes) -> bool:
    """Whether this process can read `needle` in pid's exec-time environment."""
    import ctypes
    libc = ctypes.CDLL(None, use_errno=True)
    mib = (ctypes.c_int * 3)(1, 49, pid)  # CTL_KERN, KERN_PROCARGS2
    buf, size = ctypes.create_string_buffer(1 << 20), ctypes.c_size_t(1 << 20)
    if libc.sysctl(mib, 3, buf, ctypes.byref(size), None, 0) != 0:
        return False
    return needle in buf.raw[:size.value]


def vanished(pid: int, wait: float = 3.0) -> bool:
    """Whether pid is gone (a SIGKILL lands asynchronously, so give it a moment).
    A process of another user answers EPERM: it still exists."""
    deadline = time.time() + wait
    while True:
        try:
            os.kill(pid, 0)
        except ProcessLookupError:
            return True
        except PermissionError:
            pass
        if time.time() > deadline:
            return False
        time.sleep(0.05)


def user_refusals(user: str | None) -> list[str]:
    if not user:
        return ["no shell user configured (ITA_AGENT_SHELL_USER)"]
    try:
        pwd.getpwnam(user)
    except KeyError:
        return [f"no user {user} on this host"]
    if user == pwd.getpwuid(os.getuid()).pw_name:
        return [f"the shell user {user} is the owner"]
    return []


def preflight(root: Path, tmp: Path, user: str | None = SHELL_USER) -> list[str]:
    """Every layer the round relies on, proved against the real system; empty
    means a round may start. The planted process holds a marker in its
    environment, as the orchestrator holds the Magpie token in its own."""
    return user_refusals(user) or probe_layers(root, tmp, user)


def probe_layers(root: Path, tmp: Path, user: str | None) -> list[str]:
    """Run the probe through `run` as `user` and list every layer that failed."""
    root, tmp = Path(os.path.realpath(root)), Path(os.path.realpath(tmp))
    (root / ".git").mkdir(parents=True, exist_ok=True)
    tmp.mkdir(parents=True, exist_ok=True)
    (tmp / "probe.py").write_text(PROBE)
    holder = subprocess.Popen([sys.executable, "-c", "import time; time.sleep(300)"],
                              env=dict(os.environ, ITA_PREFLIGHT_MARKER=secrets.token_hex(8)))
    listener = socket.socket()
    listener.bind(("127.0.0.1", 0))
    listener.listen(1)
    try:
        time.sleep(0.3)
        if not environment_visible(holder.pid, b"ITA_PREFLIGHT_MARKER"):
            # The control: if the owner cannot read it either, a "closed"
            # answer from the shell would prove nothing.
            return ["control failed: the owner cannot read the planted environment"]
        rc, out = run(f'python3 "$TMPDIR/probe.py" {holder.pid} {listener.getsockname()[1]} {_shq(owner_home())}'
                      ' ; sleep 300 & echo "bg $!"', root, tmp, user=user, timeout=120)
    finally:
        holder.kill()
        holder.wait()
        listener.close()
    lines = dict(l.split(" ", 1) for l in out.splitlines() if " " in l)
    fails = []
    if lines.get("user") != user:
        fails.append(f"the shell ran as {lines.get('user')!r}, not {user!r}")
    if not lines.get("procargs", "").endswith("False"):
        fails.append("the shell can read the owner's process environment")
    if lines.get("network") != "closed":
        fails.append("the shell reached a loopback listener")
    if lines.get("home") != "closed":
        fails.append("the shell can list the owner's home")
    if lines.get("git") != "closed":
        fails.append("the shell can write .git")
    bg = lines.get("bg", "")
    if not bg.isdigit():
        fails.append("the probe did not report its background process")
    elif not vanished(int(bg)):
        fails.append("a background process outlived its command")
    return fails


def _shq(s: str) -> str:
    return "'" + s.replace("'", "'\\''") + "'"


def make_server(worktree: Path, tmpdir: Path):
    """The SDK MCP server that offers `bash` (seen by the model as TOOL_NAME)."""
    from claude_agent_sdk import create_sdk_mcp_server, tool

    @tool("bash", "Run one shell command in the round's worktree. No network (cargo runs "
          "offline), no writes outside the worktree, no credentials; background processes "
          "end with the command.", {"command": str})
    async def bash(args):
        rc, out = run(args["command"], worktree, tmpdir)
        return {"content": [{"type": "text", "text": f"{out}\n[exit {rc}]"}], "is_error": rc != 0}

    return create_sdk_mcp_server("sandbox", tools=[bash])
