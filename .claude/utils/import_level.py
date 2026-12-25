"""Put a campaign level sent from a phone into the project.

The phone's dev build shares a level as a chat message (level editor, «Поделиться»). Save that
message to a text file, or pipe it in: the text around the code does not matter, one text may hold
several messages. The same can be done by hand in the game: «Sandbox» → «Вставить уровень».

Changes: writes `src/game/scenes/campaign/scenarios/<id>.tres` and the list `campaign_levels.tres`
there. A level that is already in the project (same id) is replaced only with --replace.

Examples:
  python .claude/utils/import_level.py message.txt --dry-run
  python .claude/utils/import_level.py message.txt
  python .claude/utils/import_level.py - --replace < message.txt
"""
from __future__ import annotations

import argparse
import json
import subprocess
import sys
import tempfile
from pathlib import Path

import _lib
from _lib import Failed


def add_args(p: argparse.ArgumentParser) -> None:
    p.add_argument("file", help="text file with the message; - = read it from stdin")
    p.add_argument("--replace", action="store_true", help="overwrite a level the project already has")
    p.add_argument("--dry-run", action="store_true", help="only show what is in the message")
    p.add_argument("--godot", default="", help="Godot exe (default: $GODOT, the usual install, godot on PATH)")


def run(args) -> dict:
    exe = _lib.find_godot(args.godot)
    try:
        raw = sys.stdin.buffer.read() if args.file == "-" else Path(args.file).read_bytes()
    except OSError as exc:
        raise Failed(f"cannot read {args.file}: {exc.strerror}")
    with tempfile.TemporaryDirectory() as folder:
        # The code itself is plain ASCII, so the encoding of the text around it may be anything.
        message = Path(folder) / "message.txt"
        message.write_text(raw.decode("utf-8", errors="replace"), encoding="utf-8")
        cmd = [exe, "--headless", "--path", str(_lib.PROJECT_ROOT), "--script", "res://tests/tools/import_level.gd", "--",
               f"file={message.as_posix()}", f"save={int(not args.dry_run)}", f"replace={int(args.replace)}"]
        _lib.echo(cmd)
        try:
            ran = subprocess.run(cmd, capture_output=True, text=True, encoding="utf-8", errors="replace", timeout=120)
        except subprocess.TimeoutExpired:
            raise Failed("Godot did not finish in 120 s")
    log = (ran.stdout + ran.stderr).splitlines()
    line = next((x for x in log if x.startswith("LEVELS ")), "")
    bad = [x for x in log if x.startswith(("SCRIPT ERROR", "ERROR")) and "still in use at exit" not in x]
    if not line:
        raise Failed(bad[0] if bad else "Godot printed no result")
    result = json.loads(line.removeprefix("LEVELS "))
    if not result["levels"]:
        raise Failed("no whole level in this text (it ends with a ] after a long line of letters)")
    known = [x["title"] for x in result["levels"] if x["known"]]
    if known and not args.replace and not args.dry_run:
        raise Failed(f"already in the project: {', '.join(known)}; add --replace to overwrite")
    if bad:
        raise Failed(bad[0])
    return {"ok": True, "dry_run": args.dry_run, **result}


def print_human(result: dict) -> None:
    for x in result.get("levels", []):
        what = "replaces the one in the project" if x["known"] else "new"
        print(f"{x['title']}  ({x['id']}, {what})")
    if result.get("saved"):
        print(f"written to {result['dir'].removeprefix('res://')}")
    elif result.get("ok"):
        print("dry run: nothing written")


if __name__ == "__main__":
    raise SystemExit(_lib.main(__doc__, add_args, run, print_human))
