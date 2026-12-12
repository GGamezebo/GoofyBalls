"""Start, list or stop game clients side by side, each on its own guest account (`-- --profile=pN`).

Each profile keeps its own device id (user://device_id_<profile>.txt), so the same name logs in to
the same account next time. Server: the build's online_local.tres unless --server/--port are given
(passed as GOOFY_NAKAMA_HOST / GOOFY_NAKAMA_PORT, read by debug builds = runs from the project).
Windows are laid out left to right on the primary screen. Starts processes; --close stops only the
clients of this project that have a --profile argument.

Examples:
  python .claude/utils/run_clients.py                 # 2 clients: p1, p2
  python .claude/utils/run_clients.py --count 3
  python .claude/utils/run_clients.py --server 127.0.0.1 --port 7350
  python .claude/utils/run_clients.py --list          # "<profile> <pid>" per line
  python .claude/utils/run_clients.py --close
"""
from __future__ import annotations

import argparse
import ctypes
import json
import os
import re
import subprocess

import _lib
from _lib import say


def add_args(p: argparse.ArgumentParser) -> None:
    p.add_argument("--count", type=int, default=2, help="how many clients to start (default 2)")
    p.add_argument("--prefix", default="p", help="profile name prefix (default p → p1, p2, …)")
    p.add_argument("--server", default="", help="Nakama host for these clients (default: the build's address)")
    p.add_argument("--port", type=int, default=0, help="Nakama port")
    p.add_argument("--width", type=int, default=640, help="window width (default 640)")
    p.add_argument("--height", type=int, default=360, help="window height (default 360)")
    p.add_argument("--godot", default="", help="Godot exe (default: windowed build next to $GODOT / the usual install)")
    g = p.add_mutually_exclusive_group()
    g.add_argument("--list", action="store_true", help="list running clients")
    g.add_argument("--close", action="store_true", help="stop running clients")


def clients() -> list[dict]:
    """Godot processes of this project started with --profile= (via PowerShell CIM: command lines)."""
    ps = ("Get-CimInstance Win32_Process -Filter \"Name LIKE 'Godot%'\" | "
          "Select-Object ProcessId,CommandLine | ConvertTo-Json -Compress")
    ran = subprocess.run(["powershell", "-NoProfile", "-Command", ps], capture_output=True, text=True,
                         encoding="utf-8", errors="replace")
    raw = ran.stdout.strip()
    if not raw:
        return []
    items = json.loads(raw)
    items = items if isinstance(items, list) else [items]
    root = str(_lib.PROJECT_ROOT).lower()
    found = []
    for item in items:
        line = item.get("CommandLine") or ""
        m = re.search(r"--profile=(\S+)", line)
        if m and root in line.lower().replace("/", "\\"):
            found.append({"profile": m.group(1).strip('"'), "pid": item["ProcessId"]})
    return sorted(found, key=lambda c: (len(c["profile"]), c["profile"]))


def screen_size() -> tuple[int, int]:
    try:
        user32 = ctypes.windll.user32
        return user32.GetSystemMetrics(0), user32.GetSystemMetrics(1)
    except (AttributeError, OSError):
        return 1920, 1080


def run(args) -> dict:
    if args.list:
        found = clients()
        for c in found:
            say(f"{c['profile']} {c['pid']}")
        return {"ok": True, "clients": found}
    if args.close:
        found = clients()
        for c in found:
            cmd = ["taskkill", "/PID", str(c["pid"]), "/F"]
            _lib.echo(cmd)
            subprocess.run(cmd, capture_output=True)
            say(f"stopped {c['profile']} ({c['pid']})")
        return {"ok": True, "stopped": found}
    exe = _lib.find_godot(args.godot, gui=True)
    env = dict(os.environ)
    if args.server:
        env["GOOFY_NAKAMA_HOST"] = args.server
    if args.port:
        env["GOOFY_NAKAMA_PORT"] = str(args.port)
    sw, sh = screen_size()
    gap = 8
    per_row = max(1, (sw - gap) // (args.width + gap))
    started = []
    for i in range(max(1, args.count)):
        name = f"{args.prefix}{i + 1}"
        x = gap + (i % per_row) * (args.width + gap)
        y = 40 + (i // per_row) * (args.height + 40)
        y = min(y, max(0, sh - args.height))
        cmd = [exe, "--path", str(_lib.PROJECT_ROOT), "--resolution", f"{args.width}x{args.height}",
               "--position", f"{x},{y}", "--", f"--profile={name}"]
        _lib.echo(cmd)
        proc = subprocess.Popen(cmd, env=env, stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL,
                                stderr=subprocess.DEVNULL, creationflags=getattr(subprocess, "DETACHED_PROCESS", 0))
        started.append({"profile": name, "pid": proc.pid})
        say(f"started {name} (pid {proc.pid}) at {x},{y}")
    return {"ok": True, "started": started}


def print_human(result: dict) -> None:
    pass


if __name__ == "__main__":
    raise SystemExit(_lib.main(__doc__, add_args, run, print_human))
