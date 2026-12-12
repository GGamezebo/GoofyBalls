"""Shared helpers of the utilities in this folder (not a utility itself: no CLI).

Project root, the Godot exe, the test host (ssh / scp through Windows OpenSSH and its ssh-agent),
command echo and the common `main()` of a utility. Import it as `import _lib` from a utility here.
"""
from __future__ import annotations

import argparse
import base64
import json
import os
import shutil
import subprocess
import sys
from pathlib import Path
from typing import Callable

PROJECT_ROOT = Path(__file__).resolve().parents[2]

# The test host (shared Netcup VPS, see server/README.md): Goofy Ball lives in /opt/goofyball.
HOST_TARGET = "root@62.83.121.142"
HOST_URL = "https://goofy-ball.duckdns.org"
HOST_REMOTE = "/opt/goofyball"
HOST_CONSOLE_PORT = 7351  # Nakama console, listens on the host's 127.0.0.1 only

_WIN_OPENSSH = Path(os.environ.get("SystemRoot", r"C:\Windows")) / "System32" / "OpenSSH"
# Windows OpenSSH sees the Windows ssh-agent (Git Bash's ssh does not).
SSH = str(_WIN_OPENSSH / "ssh.exe") if (_WIN_OPENSSH / "ssh.exe").exists() else "ssh"
SCP = str(_WIN_OPENSSH / "scp.exe") if (_WIN_OPENSSH / "scp.exe").exists() else "scp"
SSH_OPTS = ["-o", "BatchMode=yes", "-o", "ConnectTimeout=15"]

_GODOT_DEFAULT = Path(r"D:\Godot\Godot_v4.8-stable_win64.exe\Godot_v4.8-stable_win64_console.exe")


class Failed(Exception):
    """A step failed: the message is what the person reads."""


def say(text: str) -> None:
    """Progress line on stdout (stderr in --json mode, so stdout stays one JSON object)."""
    print(text, file=sys.stderr if _json_mode else sys.stdout, flush=True)


def echo(cmd: list[str]) -> None:
    """Every command a utility runs is printed first as "> ..."."""
    shown = " ".join(a if a and all(c not in a for c in ' "') else f'"{a}"' for a in cmd)
    say(f"> {shown}")


def find_godot(explicit: str = "", gui: bool = False) -> str:
    """The Godot exe: --godot, $GODOT, the project's usual install, `godot` on PATH.
    gui=True prefers the windowed build next to a console build (no extra console windows)."""
    candidates = [explicit, os.environ.get("GODOT", ""), str(_GODOT_DEFAULT), shutil.which("godot") or ""]
    for c in candidates:
        if c and Path(c).exists():
            path = Path(c)
            if gui and path.stem.endswith("_console"):
                windowed = path.with_name(path.stem.removesuffix("_console") + path.suffix)
                if windowed.exists():
                    return str(windowed)
            return str(path)
    raise Failed("Godot not found: pass --godot <exe> or set GODOT")


def ssh(script: str, target: str = HOST_TARGET, timeout: int = 120) -> list[str]:
    """Runs a POSIX sh script on the host; returns its output lines. Sent base64-encoded, so no quoting issues."""
    b64 = base64.b64encode(script.replace("\r", "").encode("utf-8")).decode("ascii")
    cmd = [SSH, *SSH_OPTS, target, f"echo {b64} | base64 -d | sh 2>&1"]
    first = script.strip().splitlines()[0] if script.strip() else ""
    say(f"> ssh {target} sh <<'EOF' {first}{' …' if script.strip().count(chr(10)) else ''}")
    try:
        ran = subprocess.run(cmd, capture_output=True, text=True, encoding="utf-8", errors="replace", timeout=timeout)
    except subprocess.TimeoutExpired:
        raise Failed(f"ssh timed out after {timeout} s")
    lines = [line for line in ran.stdout.splitlines() if line.strip()]
    if ran.returncode != 0:
        detail = (ran.stderr.strip() or "\n".join(lines[-3:])).splitlines()
        raise Failed(f"ssh failed (exit {ran.returncode}): {detail[-1] if detail else ''}")
    return lines


def scp(local: Path, remote_path: str, target: str = HOST_TARGET, timeout: int = 900) -> None:
    cmd = [SCP, *SSH_OPTS, "-q", str(local), f"{target}:{remote_path}"]
    echo(cmd)
    try:
        ran = subprocess.run(cmd, capture_output=True, text=True, encoding="utf-8", errors="replace", timeout=timeout)
    except subprocess.TimeoutExpired:
        raise Failed(f"upload timed out: {local.name}")
    if ran.returncode != 0:
        raise Failed(f"upload failed: {local.name}: {ran.stderr.strip()}")


def display(path: Path) -> str:
    try:
        return path.resolve().relative_to(PROJECT_ROOT).as_posix()
    except ValueError:
        return path.as_posix()


_json_mode = False


def main(doc: str, add_args: Callable[[argparse.ArgumentParser], None], run: Callable[[argparse.Namespace], dict],
         print_human: Callable[[dict], None], argv: list[str] | None = None) -> int:
    """Common entry: parse args, run, print text or one JSON object (--json); exit 0 ok / 1 failed / 2 usage."""
    global _json_mode
    for stream in (sys.stdout, sys.stderr):
        stream.reconfigure(encoding="utf-8")
    parser = argparse.ArgumentParser(description=doc, formatter_class=argparse.RawDescriptionHelpFormatter)
    add_args(parser)
    parser.add_argument("--json", action="store_true", help="print one JSON object on stdout (for agents and the manager mod)")
    args = parser.parse_args(argv)
    _json_mode = args.json
    try:
        result = run(args)
    except Failed as exc:
        result = {"ok": False, "error": str(exc)}
    if args.json:
        print(json.dumps(result, ensure_ascii=False))
    else:
        print_human(result)
        if not result.get("ok") and result.get("error"):
            print(f"error: {result['error']}", file=sys.stderr)
    return 0 if result.get("ok") else 1
