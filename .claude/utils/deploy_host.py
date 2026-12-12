"""Build the web client and put it and the Nakama modules on the test host.

Host: https://goofy-ball.duckdns.org (/opt/goofyball on the shared VPS, server/README.md).
Steps, each printed as it runs ("> ..." = a command):
  1. read the host: Nakama containers, md5 of its modules and index.wasm;
  2. server: every server/nakama/modules/*.lua whose md5 differs is uploaded (old copy kept as
     <file>.prev-<stamp>), then Nakama is restarted; Nakama is started if it is down;
  3. web: Godot exports the "Web" preset (debug by default: the browser build keeps the debug panel,
     --release for the public build) into bin/web, uploads it as one tar (index.wasm, ~40 MB, is
     copied on the host when unchanged), precompresses .br/.gz there and swaps it in; the old build
     stays as web.prev-<stamp>, only the newest 3 such backups are kept;
  4. health check: <url>/healthcheck and the web page.
Changes the host unless --dry-run (then it builds and compares, and changes nothing there).
SSH: root@<host> with the key in the Windows ssh-agent (Windows OpenSSH).

Examples:
  python .claude/utils/deploy_host.py --dry-run
  python .claude/utils/deploy_host.py
  python .claude/utils/deploy_host.py --skip-web          # server modules only
  python .claude/utils/deploy_host.py --skip-server --release --json
"""
from __future__ import annotations

import argparse
import hashlib
import subprocess
import tarfile
import tempfile
import time
import urllib.request
from datetime import datetime
from pathlib import Path

import _lib
from _lib import Failed, say

MODULES = _lib.PROJECT_ROOT / "server" / "nakama" / "modules"
WEB_OUT = _lib.PROJECT_ROOT / "bin" / "web"
KEEP_BACKUPS = 3


def add_args(p: argparse.ArgumentParser) -> None:
    p.add_argument("--dry-run", action="store_true", help="build and compare with the host, change nothing there")
    p.add_argument("--skip-web", action="store_true", help="do not export or upload the web build")
    p.add_argument("--skip-server", action="store_true", help="do not touch the Nakama modules")
    p.add_argument("--release", action="store_true", help="export the web build as release (default: debug, keeps the debug panel)")
    p.add_argument("--godot", default="", help="Godot exe (default: $GODOT, the usual install, godot on PATH)")
    p.add_argument("--target", default=_lib.HOST_TARGET, help=f"ssh target (default {_lib.HOST_TARGET})")
    p.add_argument("--url", default=_lib.HOST_URL, help=f"public URL for the health check (default {_lib.HOST_URL})")


def md5(path: Path) -> str:
    return hashlib.md5(path.read_bytes()).hexdigest()


def read_host(args) -> dict:
    say("== host " + args.target)
    r = _lib.HOST_REMOTE
    lines = _lib.ssh(f"""
cd {r}/server && docker compose ps --format 'state {{{{.Name}}}} {{{{.State}}}}' || true
for f in nakama/modules/*.lua; do [ -f "$f" ] && echo "mod $(md5sum "$f")"; done
[ -f {r}/web/index.wasm ] && echo "wasm $(md5sum {r}/web/index.wasm | cut -d' ' -f1)"
true
""", args.target)
    host = {"nakama_up": False, "modules": {}, "wasm": ""}
    for line in lines:
        parts = line.split()
        if parts[0] == "state" and len(parts) >= 3 and parts[1].endswith("nakama"):
            host["nakama_up"] = parts[2] == "running"
        elif parts[0] == "mod" and len(parts) >= 3:
            host["modules"][Path(parts[2]).name] = parts[1]
        elif parts[0] == "wasm" and len(parts) >= 2:
            host["wasm"] = parts[1]
    say(f"nakama running: {host['nakama_up']}")
    return host


def deploy_server(args, host: dict, stamp: str) -> list[str]:
    say("== server modules")
    changed = [m for m in sorted(MODULES.glob("*.lua")) if host["modules"].get(m.name) != md5(m)]
    if not changed:
        say("modules unchanged")
        return []
    names = [m.name for m in changed]
    if args.dry_run:
        say(f"would replace: {', '.join(names)} and restart Nakama")
        return names
    d = f"{_lib.HOST_REMOTE}/server/nakama/modules"
    for m in changed:
        _lib.scp(m, f"{d}/{m.name}.new", args.target)
    _lib.ssh("set -e\n" + "\n".join(
        f"cd {d} && {{ [ -f {n} ] && cp {n} {n}.prev-{stamp} || true; }} && mv {n}.new {n}" for n in names), args.target)
    say(f"replaced: {', '.join(names)}")
    return names


def export_web(args) -> None:
    say("== export web (" + ("release" if args.release else "debug") + ")")
    # The build's server address is baked from online_local.tres: a web build for the host must point to it.
    cfg = _lib.PROJECT_ROOT / "online_local.tres"
    expected = args.url.split("://", 1)[-1].rstrip("/")
    text = cfg.read_text(encoding="utf-8") if cfg.exists() else ""
    if f'host = "{expected}"' not in text or "use_ssl = true" not in text:
        raise Failed(f"online_local.tres must have host = \"{expected}\", port = 443, use_ssl = true for the host build")
    exe = _lib.find_godot(args.godot)
    WEB_OUT.mkdir(parents=True, exist_ok=True)
    for old in WEB_OUT.glob("index*"):
        old.unlink()
    cmd = [exe, "--headless", "--path", str(_lib.PROJECT_ROOT),
           "--export-release" if args.release else "--export-debug", "Web", str(WEB_OUT / "index.html")]
    _lib.echo(cmd)
    log = WEB_OUT.parent / "web-export.log"
    with log.open("w", encoding="utf-8") as out:
        ran = subprocess.run(cmd, stdout=out, stderr=subprocess.STDOUT, timeout=900)
    if ran.returncode != 0 or not (WEB_OUT / "index.pck").exists():
        lines = log.read_text(encoding="utf-8", errors="replace").splitlines()
        missing = next((lines[i + 1].strip() for i, l in enumerate(lines[:-1]) if "export_templates" in lines[i + 1]), "")
        reason = f"no export templates: {missing}" if missing else f"exit {ran.returncode}"
        raise Failed(f"web export failed ({reason}), see {_lib.display(log)}")
    say(f"exported to {_lib.display(WEB_OUT)}")


def deploy_web(args, host: dict, stamp: str) -> dict:
    export_web(args)
    files = [f for f in sorted(WEB_OUT.iterdir()) if f.is_file() and f.suffix != ".import"]
    wasm_same = bool(host["wasm"]) and md5(WEB_OUT / "index.wasm") == host["wasm"]
    say(f"index.wasm unchanged: {wasm_same}")
    send = [f for f in files if not (wasm_same and f.name == "index.wasm")]
    if args.dry_run:
        say(f"would upload: {', '.join(f.name for f in send)}")
        return {"uploaded": [], "backup": ""}
    say("== upload web")
    r = _lib.HOST_REMOTE
    with tempfile.TemporaryDirectory() as tmp:
        tar = Path(tmp) / "goofyball-web.tar.gz"
        with tarfile.open(tar, "w:gz") as t:
            for f in send:
                t.add(f, arcname=f.name)
        _lib.scp(tar, "/tmp/goofyball-web.tar.gz", args.target)
    keep_wasm = f"cp -p {r}/web/index.wasm {r}/web/index.wasm.br {r}/web/index.wasm.gz {r}/web.new/ 2>/dev/null || true" if wasm_same else ""
    _lib.ssh(f"""set -e
rm -rf {r}/web.new && mkdir -p {r}/web.new
tar -xzf /tmp/goofyball-web.tar.gz -C {r}/web.new && rm /tmp/goofyball-web.tar.gz
{keep_wasm}
cd {r}/web.new
for f in *.html *.js *.pck *.wasm; do
  [ -f "$f" ] || continue
  [ -f "$f.br" ] && [ "$f.br" -nt "$f" ] && continue
  brotli -q 11 -f -k "$f"
  gzip -9 -f -k "$f"
done
chown -R root:root {r}/web.new && chmod -R u=rwX,go=rX {r}/web.new
cd {r} && mv web web.prev-{stamp} && mv web.new web
ls -1d web.prev-* | sort | head -n -{KEEP_BACKUPS} | xargs -r rm -rf
""", args.target, timeout=600)
    say(f"web swapped in (backup web.prev-{stamp})")
    return {"uploaded": [f.name for f in send], "backup": f"web.prev-{stamp}"}


def health(url: str) -> dict:
    say("== health check")
    ok = False
    for _ in range(12):
        try:
            with urllib.request.urlopen(f"{url}/healthcheck", timeout=10) as resp:
                ok = resp.status == 200
        except OSError:
            pass
        if ok:
            break
        time.sleep(5)
    try:
        with urllib.request.urlopen(f"{url}/", timeout=10) as resp:
            page = resp.status
    except OSError as exc:
        page = f"error: {exc}"
    say(f"healthcheck: {'ok' if ok else 'FAILED'} | web page: {page}")
    return {"healthcheck": ok, "web_page": page}


def run(args) -> dict:
    stamp = datetime.now().strftime("%Y%m%d-%H%M%S")
    host = read_host(args)
    modules = [] if args.skip_server else deploy_server(args, host, stamp)
    web = {"uploaded": [], "backup": ""} if args.skip_web else deploy_web(args, host, stamp)
    nakama = "kept"
    if not args.dry_run:
        if not host["nakama_up"]:
            say("== start nakama")
            _lib.ssh(f"cd {_lib.HOST_REMOTE}/server && docker compose up -d", args.target)
            nakama = "started"
        elif modules:
            say("== restart nakama")
            _lib.ssh(f"cd {_lib.HOST_REMOTE}/server && docker compose restart nakama", args.target)
            nakama = "restarted"
    h = health(args.url)
    say("done" + (" (dry run: nothing changed on the host)" if args.dry_run else ""))
    return {"ok": h["healthcheck"], "dry_run": args.dry_run, "web_build": "skipped" if args.skip_web else ("release" if args.release else "debug"),
            "modules": modules, "web": web, "nakama": nakama, **h,
            **({} if h["healthcheck"] else {"error": "healthcheck failed"})}


def print_human(result: dict) -> None:
    print("OK" if result.get("ok") else "FAILED")


if __name__ == "__main__":
    raise SystemExit(_lib.main(__doc__, add_args, run, print_human))
