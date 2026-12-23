"""The model's only shell: one command under macOS `sandbox-exec`, no secrets.

The SDK's built-in Bash runs with the CLI's environment, which holds the
Magpie token, and with the CLI's network. Any program the model runs
(`python3 -c ...`) could read the token and send it out; a filter on the
command text cannot see that. So the round gives the model this tool instead:

  - the child environment is an allowlist (`bash_env`): no credential is in it;
  - the Seatbelt profile (`profile`) denies every network operation, writes
    outside the round's worktree and its own temp dir (a symlink planted in
    the worktree cannot lead out: the kernel checks the real path), reads of
    credential stores, and process information about processes of other
    sessions.

The CLI process itself, which talks to Magpie, stays outside the sandbox.
selftest.py drives `run` against the real `sandbox-exec`.

Not covered, measured 2026-12-23 on macOS 27: a same-user process can read
the exec-time environment of any other same-user process that is not an
Apple platform binary (sysctl KERN_PROCARGS2), and no Seatbelt rule stops it
(`process-info*` for every target and `sysctl-read` on kern.procargs* both
leave it readable). Across users the same call fails with EINVAL. See README,
"Known limit".
"""
from __future__ import annotations

import os
import subprocess
from pathlib import Path

SANDBOX_EXEC = "/usr/bin/sandbox-exec"
TOOL_NAME = "mcp__sandbox__bash"
TIMEOUT_S = 1800
OUTPUT_LIMIT = 30000

# Keys the model's shell may inherit; everything else is dropped.
ENV_ALLOW = ("PATH", "HOME", "USER", "LOGNAME", "LANG", "LC_ALL", "LC_CTYPE", "TERM", "SHELL",
             "CARGO_HOME", "RUSTUP_HOME", "RUSTUP_TOOLCHAIN", "GEM_HOME", "GEM_PATH",
             "MISE_DATA_DIR", "MISE_CONFIG_DIR")

# Credential stores under $HOME the shell may not read (~/.config as a whole
# holds mise's configuration, which the shell needs to find Ruby 3.x).
SECRET_DIRS = (".ssh", ".gnupg", ".aws", ".docker", ".kube", ".config/gh", ".config/op",
               ".config/git", "Library/Keychains", "Library/Group Containers",
               "Library/Application Support/1Password")
SECRET_FILES = (".netrc", ".git-credentials")


def _q(path: str) -> str:
    return '"' + path.replace("\\", "\\\\").replace('"', '\\"') + '"'


def profile(worktree: str, tmpdir: str, home: str) -> str:
    """The Seatbelt profile for one round. Paths are real paths: Seatbelt
    compares the resolved path of every file operation."""
    reads = " ".join(f"(subpath {_q(os.path.join(home, d))})" for d in SECRET_DIRS)
    reads += " " + " ".join(f"(literal {_q(os.path.join(home, f))})" for f in SECRET_FILES)
    return "\n".join([
        "(version 1)",
        "(allow default)",
        "(deny network*)",
        "(allow network* (remote unix-socket))",
        "(deny file-write*)",
        f"(allow file-write* (subpath {_q(worktree)}) (subpath {_q(tmpdir)})"
        ' (literal "/dev/null") (literal "/dev/tty") (literal "/dev/dtracehelper"))',
        f"(deny file-read* {reads})",
        "(deny process-info* (target others))",
        "",
    ])


def bash_env(environ: dict[str, str], worktree: str, tmpdir: str) -> dict[str, str]:
    env = {k: v for k, v in environ.items() if k in ENV_ALLOW}
    env.update(CARGO_TARGET_DIR=os.path.join(worktree, "target"), CARGO_NET_OFFLINE="true",
               TMPDIR=tmpdir, PYTHONDONTWRITEBYTECODE="1")
    return env


def run(command: str, worktree: Path, tmpdir: Path, environ: dict[str, str] | None = None,
        timeout: int = TIMEOUT_S) -> tuple[int | None, str]:
    """(exit status or None on timeout, combined output) of one sandboxed command."""
    wt, tmp = os.path.realpath(worktree), os.path.realpath(tmpdir)
    home = os.path.realpath(os.path.expanduser("~"))
    env = bash_env(dict(os.environ if environ is None else environ), wt, tmp)
    try:
        r = subprocess.run([SANDBOX_EXEC, "-p", profile(wt, tmp, home), "/bin/bash", "-c", command],
                           cwd=wt, env=env, capture_output=True, text=True, timeout=timeout,
                           stdin=subprocess.DEVNULL)
        return r.returncode, (r.stdout + r.stderr)
    except subprocess.TimeoutExpired:
        return None, f"timed out after {timeout}s"


def make_server(worktree: Path, tmpdir: Path):
    """The SDK MCP server that offers `bash` (seen by the model as TOOL_NAME)."""
    from claude_agent_sdk import create_sdk_mcp_server, tool

    @tool("bash", "Run one shell command in the round's worktree. No network (cargo runs "
          "offline), no writes outside the worktree, no credentials.", {"command": str})
    async def bash(args):
        rc, out = run(args["command"], worktree, tmpdir)
        if len(out) > OUTPUT_LIMIT:
            out = out[:OUTPUT_LIMIT // 2] + "\n...[output cut]...\n" + out[-OUTPUT_LIMIT // 2:]
        return {"content": [{"type": "text", "text": f"{out}\n[exit {rc}]"}], "is_error": rc != 0}

    return create_sdk_mcp_server("sandbox", tools=[bash])
