"""Open the test host: the Nakama web console through an ssh tunnel, a shell on the host, or a shell
inside its Nakama container. Every command it runs is printed first as "> ...".

The console listens on the host's 127.0.0.1:7351 only; --console starts a hidden background
`ssh -N -L` (its "<pid> <port>" saved in %TEMP%\\goofyball-console-tunnel.txt) and opens the browser.
The tunnel lives until --close-tunnel or a reboot. Console login: NAKAMA_CONSOLE_USERNAME /
NAKAMA_CONSOLE_PASSWORD in /opt/goofyball/server/.env on the host (never printed here).
--shell / --container open a new console window with ssh. Changes nothing on the host by itself.

Examples:
  python .claude/utils/host_access.py --status        # "tunnel up <pid> <port>" / "tunnel down"
  python .claude/utils/host_access.py --console
  python .claude/utils/host_access.py --close-tunnel
  python .claude/utils/host_access.py --shell
  python .claude/utils/host_access.py --container
"""
from __future__ import annotations

import argparse
import os
import socket
import subprocess
import tempfile
import time
import webbrowser
from pathlib import Path

import _lib
from _lib import Failed, say

PID_FILE = Path(tempfile.gettempdir()) / "goofyball-console-tunnel.txt"
CREATE_NEW_CONSOLE = 0x00000010
CREATE_NO_WINDOW = 0x08000000


def add_args(p: argparse.ArgumentParser) -> None:
    g = p.add_mutually_exclusive_group(required=True)
    g.add_argument("--status", action="store_true", help="is the console tunnel up")
    g.add_argument("--console", action="store_true", help="open the tunnel (if needed) and the console in the browser")
    g.add_argument("--close-tunnel", action="store_true", help="stop the console tunnel")
    g.add_argument("--shell", action="store_true", help="new window: ssh to the host, in /opt/goofyball/server")
    g.add_argument("--container", action="store_true", help="new window: sh inside the host's Nakama container")
    p.add_argument("--local-port", type=int, default=7381, help="local end of the tunnel (default 7381)")
    p.add_argument("--target", default=_lib.HOST_TARGET, help=f"ssh target (default {_lib.HOST_TARGET})")


def port_open(port: int) -> bool:
    with socket.socket() as s:
        s.settimeout(0.5)
        return s.connect_ex(("127.0.0.1", port)) == 0


def pid_alive(pid: int) -> bool:
    ran = subprocess.run(["tasklist", "/FI", f"PID eq {pid}", "/NH"], capture_output=True, text=True, errors="replace")
    return "ssh" in ran.stdout.lower()


def tunnel() -> tuple[int, int] | None:
    if not PID_FILE.exists():
        return None
    try:
        pid, port = (int(x) for x in PID_FILE.read_text(encoding="utf-8").split()[:2])
    except ValueError:
        return None
    return (pid, port) if pid_alive(pid) else None


def open_window(title: str, remote: str, target: str) -> None:
    cmd = ["cmd", "/c", f"title {title} & \"{_lib.SSH}\" -t {target} \"{remote}\" || pause"]
    _lib.echo(cmd)
    subprocess.Popen(cmd, creationflags=CREATE_NEW_CONSOLE)
    say("window opened")


def run(args) -> dict:
    r = _lib.HOST_REMOTE
    if args.status:
        t = tunnel()
        say(f"tunnel up {t[0]} {t[1]}" if t else "tunnel down")
        return {"ok": True, "tunnel": {"pid": t[0], "port": t[1]} if t else None}
    if args.close_tunnel:
        t = tunnel()
        if not t:
            say("tunnel down: nothing to stop")
            return {"ok": True, "tunnel": None}
        cmd = ["taskkill", "/PID", str(t[0]), "/F"]
        _lib.echo(cmd)
        subprocess.run(cmd, capture_output=True)
        PID_FILE.unlink(missing_ok=True)
        say("tunnel closed")
        return {"ok": True, "tunnel": None}
    if args.shell:
        open_window("Goofy Ball host", f"cd {r}/server && exec ${{SHELL:-sh}} -l", args.target)
        return {"ok": True}
    if args.container:
        open_window("Goofy Ball nakama container", f"cd {r}/server && docker compose exec nakama sh", args.target)
        return {"ok": True}
    # --console
    t = tunnel()
    if t and port_open(t[1]):
        pid, port = t
        say(f"tunnel already up: pid {pid}")
    else:
        port = args.local_port
        if port_open(port):
            raise Failed(f"port {port} is taken by another program (pass --local-port)")
        cmd = [_lib.SSH, "-N", "-L", f"{port}:127.0.0.1:{_lib.HOST_CONSOLE_PORT}", "-o", "ExitOnForwardFailure=yes",
               "-o", "ServerAliveInterval=30", *_lib.SSH_OPTS, args.target]
        _lib.echo(cmd)
        proc = subprocess.Popen(cmd, stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL,
                                creationflags=CREATE_NO_WINDOW | getattr(subprocess, "DETACHED_PROCESS", 0))
        pid = proc.pid
        PID_FILE.write_text(f"{pid} {port}", encoding="utf-8")
        deadline = time.monotonic() + 20
        while not port_open(port):
            if proc.poll() is not None:
                PID_FILE.unlink(missing_ok=True)
                raise Failed(f"ssh exited with code {proc.returncode} (host unreachable or key not in ssh-agent)")
            if time.monotonic() > deadline:
                proc.kill()
                PID_FILE.unlink(missing_ok=True)
                raise Failed("tunnel did not open in 20 s")
            time.sleep(0.3)
        say(f"tunnel up: pid {pid}")
    url = f"http://127.0.0.1:{port}"
    say(f"> open {url}")
    if not os.environ.get("GOOFY_NO_BROWSER"):
        webbrowser.open(url)
    say(f"login: NAKAMA_CONSOLE_USERNAME / NAKAMA_CONSOLE_PASSWORD in {r}/server/.env on the host")
    return {"ok": True, "tunnel": {"pid": pid, "port": port}, "url": url}


def print_human(result: dict) -> None:
    pass


if __name__ == "__main__":
    raise SystemExit(_lib.main(__doc__, add_args, run, print_human))
