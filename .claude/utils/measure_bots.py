"""Play bots against each other headless and print how often each side wins. Changes nothing.

Use it after changing a bot profile, the level scale (`src/features/ai_opponent/ai_levels.tres`) or
the physics: the share of points against one common opponent should rise about evenly from level to
level (~25 % at level 1, ~84 % at level 10).

A side is a level (5), a raw skill 0...1 written with a dot (0.35) or `simple` (no mistakes, no
planned shots). `--ladder` plays every level against level 5 (strong neighbours defend too
well against each other to tell them apart: endless rallies). "aim miss" = how far (m) from
the planned spot side A's planned shots would come down, "-" = no planned shots;
"slow tick" = one bot decision takes longer than this in 1 of 200 ticks.

Examples:
  python .claude/utils/measure_bots.py --ladder
  python .claude/utils/measure_bots.py --pair 10:5 --pair 0.5:simple --preset goo --matches 40
  python .claude/utils/measure_bots.py --ladder --preset goo --json
"""
from __future__ import annotations

import argparse
import json
import re
import subprocess
from concurrent.futures import ThreadPoolExecutor

import _lib
from _lib import Failed, say

FEATURE = _lib.PROJECT_ROOT / "src" / "features" / "ai_opponent"
LADDER_OPPONENT = "5"
PRESETS = _lib.PROJECT_ROOT / "src" / "common" / "presets" / "presets" / "game_presets.tres"


def add_args(p: argparse.ArgumentParser) -> None:
    p.add_argument("--pair", action="append", default=[], metavar="A:B", help="two sides to play (repeatable)")
    p.add_argument("--ladder", action="store_true", help="every level against level 5")
    p.add_argument("--preset", action="append", default=[], help="game preset (repeatable; default: all of them)")
    p.add_argument("--matches", type=int, default=12, help="matches per pair and preset (default 12)")
    p.add_argument("--seed", type=int, default=1, help="another seed = other matches (default 1)")
    p.add_argument("--buffs", action="store_true", help="play with buffs and event picks on")
    p.add_argument("--jobs", type=int, default=6, help="Godot processes at once (default 6)")
    p.add_argument("--godot", default="", help="Godot exe (default: $GODOT, the usual install, godot on PATH)")
    p.add_argument("--timeout", type=int, default=900, help="seconds before one pair is stopped (default 900)")


def run(args) -> dict:
    exe = _lib.find_godot(args.godot)
    known = re.findall(r'^"([^"]+)": ', PRESETS.read_text(encoding="utf-8"), re.M)
    presets = args.preset or known
    if unknown := [p for p in presets if p not in known]:
        raise Failed(f"no such preset: {', '.join(unknown)} (there are: {', '.join(known)})")
    pairs = [tuple(p.split(":")) for p in args.pair]
    if any(len(p) != 2 for p in pairs):
        raise Failed("--pair takes two sides: A:B")
    if args.ladder:
        scale = re.search(r"skill = PackedFloat32Array\(([^)]*)\)", (FEATURE / "ai_levels.tres").read_text(encoding="utf-8"))
        pairs += [(str(n), LADDER_OPPONENT) for n in range(1, len(scale.group(1).split(",")) + 1)]
    if not pairs:
        raise Failed("nothing to play: give --pair A:B or --ladder")

    def play(job: tuple[str, str, str]) -> dict:
        a, b, preset = job
        cmd = [exe, "--headless", "--path", str(_lib.PROJECT_ROOT), "--script", "res://tests/tools/bot_matches.gd", "--",
               f"a={a}", f"b={b}", f"preset={preset}", f"matches={args.matches}", f"seed={args.seed}", f"buffs={int(args.buffs)}"]
        try:
            ran = subprocess.run(cmd, capture_output=True, text=True, encoding="utf-8", errors="replace", timeout=args.timeout)
        except subprocess.TimeoutExpired:
            raise Failed(f"{a}:{b} on {preset} did not finish in {args.timeout} s")
        line = next((x for x in ran.stdout.splitlines() if x.startswith("BOTS ")), "")
        bad = [x for x in (ran.stdout + ran.stderr).splitlines() if "SCRIPT ERROR" in x or "Parse Error" in x]
        if not line or bad:
            raise Failed(f"{a}:{b} on {preset}: {bad[0] if bad else 'no result'}")
        r = json.loads(line[5:])
        say(f"  {_line(r)}")
        return r

    jobs = [(a, b, preset) for a, b in pairs for preset in presets]
    say(f"{len(jobs)} pairs x {args.matches} matches, {args.jobs} at once")
    with ThreadPoolExecutor(max(1, args.jobs)) as pool:
        results = list(pool.map(play, jobs))
    return {"ok": all(r["unfinished"] == 0 for r in results), "results": results,
            "totals": [_total(a, b, [r for r in results if (r["a"], r["b"]) == (a, b)]) for a, b in pairs]}


def _total(a: str, b: str, rows: list[dict]) -> dict:
    keys = ("wins_a", "wins_b", "points_a", "points_b", "unfinished")
    return {"preset": "ALL", "a": a, "b": b, **{k: sum(r[k] for r in rows) for k in keys}}


def _line(r: dict) -> str:
    played = max(1, r["wins_a"] + r["wins_b"])
    points = max(1, r["points_a"] + r["points_b"])
    text = f"{r['a']:>6} : {r['b']:<6} {r['preset']:<9} A wins {100 * r['wins_a'] / played:3.0f} %  points {100 * r['points_a'] / points:3.0f} %"
    if "aim_miss" in r:
        miss = f"{r['aim_miss']:.2f} m" if r["aim_shots"] else "-"
        text += f"  aim miss {miss} ({r['aim_shots']})  touches/point {r['touches'] / points:.1f}  slow tick {r['slow_usec'] / 1000:.1f} ms"
    return text + (f"  UNFINISHED {r['unfinished']}" if r["unfinished"] else "")


def print_human(r: dict) -> None:
    for total in r.get("totals", []):
        print(_line(total))
    if "ok" in r:
        print("OK" if r["ok"] else "FAILED: some matches never ended")


if __name__ == "__main__":
    raise SystemExit(_lib.main(__doc__, add_args, run, print_human))
