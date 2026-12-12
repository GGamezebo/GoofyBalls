"""Check the test host: is it up and what runs there. Changes nothing.

Reports: <url>/healthcheck and the web page, the Goofy Ball containers (Nakama, Postgres), when the
web build there was made, whether the host's Nakama modules match server/nakama/modules/*.lua, the
newest backup, free memory and disk. Host: https://goofy-ball.duckdns.org (/opt/goofyball).

Examples:
  python .claude/utils/check_host.py
  python .claude/utils/check_host.py --json
"""
from __future__ import annotations

import argparse
import hashlib
import urllib.request
from pathlib import Path

import _lib
from _lib import say

MODULES = _lib.PROJECT_ROOT / "server" / "nakama" / "modules"


def add_args(p: argparse.ArgumentParser) -> None:
    p.add_argument("--target", default=_lib.HOST_TARGET, help=f"ssh target (default {_lib.HOST_TARGET})")
    p.add_argument("--url", default=_lib.HOST_URL, help=f"public URL (default {_lib.HOST_URL})")


def http_status(url: str) -> int | str:
    try:
        with urllib.request.urlopen(url, timeout=10) as resp:
            return resp.status
    except OSError as exc:
        return f"error: {getattr(exc, 'reason', exc)}"


def run(args) -> dict:
    r = _lib.HOST_REMOTE
    health = http_status(f"{args.url}/healthcheck")
    page = http_status(f"{args.url}/")
    lines = _lib.ssh(f"""
cd {r}/server && docker compose ps --format 'state {{{{.Name}}}} {{{{.State}}}} {{{{.Status}}}}' || true
for f in nakama/modules/*.lua; do [ -f "$f" ] && echo "mod $(md5sum "$f")"; done
[ -f {r}/web/index.pck ] && echo "web $(date -r {r}/web/index.pck '+%Y-%m-%d %H:%M')"
echo "backup $(ls -1t {r}/backups 2>/dev/null | head -1)"
echo "mem $(free -m | awk '/Mem:/ {{print $7}}')"
echo "disk $(df -h / | awk 'NR==2 {{print $4}}')"
""", args.target)
    containers, host_mods, info = {}, {}, {}
    for line in lines:
        kind, _, rest = line.partition(" ")
        if kind == "state":
            name, state, *status = rest.split()
            containers[name] = f"{state} ({' '.join(status)})" if status else state
        elif kind == "mod":
            digest, path = rest.split()
            host_mods[Path(path).name] = digest
        elif kind in ("web", "backup", "mem", "disk"):
            info[kind] = rest.strip()
    local = {m.name: hashlib.md5(m.read_bytes()).hexdigest() for m in sorted(MODULES.glob("*.lua"))}
    modules = {n: ("same" if host_mods.get(n) == d else "missing on host" if n not in host_mods else "differs") for n, d in local.items()}
    modules.update({n: "only on host" for n in host_mods if n not in local})
    nakama_up = any(n.endswith("nakama") and s.startswith("running") for n, s in containers.items())
    ok = health == 200 and page == 200 and nakama_up
    return {"ok": ok, "url": args.url, "healthcheck": health, "web_page": page, "containers": containers,
            "web_built": info.get("web", ""), "modules": modules, "last_backup": info.get("backup", ""),
            "free_mem_mb": info.get("mem", ""), "free_disk": info.get("disk", "")}


def print_human(r: dict) -> None:
    if "healthcheck" not in r:
        return
    print(f"{r['url']}  healthcheck {r['healthcheck']}  page {r['web_page']}")
    for name, state in r["containers"].items():
        print(f"  {name}: {state}")
    print(f"web build on host: {r['web_built'] or '—'}")
    for name, state in r["modules"].items():
        print(f"module {name}: {state}")
    print(f"last backup: {r['last_backup'] or '—'} | free RAM {r['free_mem_mb']} MB | free disk {r['free_disk']}")
    print("OK" if r["ok"] else "FAILED")


if __name__ == "__main__":
    raise SystemExit(_lib.main(__doc__, add_args, run, print_human))
