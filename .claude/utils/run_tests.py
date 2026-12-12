"""Run the headless unit test suite (tests/run_all.gd) and judge it like CI. Changes nothing.

Fails when the suite exits non-zero or the log has any `SCRIPT ERROR:` / `ERROR:` / `Parse Error`
line (except "resources still in use at exit"), as the CI `test` job does. The full log goes to
bin/test.log (git-ignored).

Examples:
  python .claude/utils/run_tests.py
  python .claude/utils/run_tests.py --json
"""
from __future__ import annotations

import argparse
import re
import subprocess

import _lib
from _lib import Failed, say

ERROR_LINE = re.compile(r"^(SCRIPT ERROR|ERROR):|Parse Error")


def add_args(p: argparse.ArgumentParser) -> None:
    p.add_argument("--godot", default="", help="Godot exe (default: $GODOT, the usual install, godot on PATH)")
    p.add_argument("--timeout", type=int, default=900, help="seconds before the run is stopped (default 900)")


def run(args) -> dict:
    exe = _lib.find_godot(args.godot)
    cmd = [exe, "--headless", "--path", str(_lib.PROJECT_ROOT), "--script", "res://tests/run_all.gd"]
    _lib.echo(cmd)
    try:
        ran = subprocess.run(cmd, capture_output=True, text=True, encoding="utf-8", errors="replace", timeout=args.timeout)
    except subprocess.TimeoutExpired:
        raise Failed(f"tests did not finish in {args.timeout} s")
    log = ran.stdout + "\n" + ran.stderr
    out = _lib.PROJECT_ROOT / "bin" / "test.log"
    out.parent.mkdir(parents=True, exist_ok=True)
    out.write_text(log, encoding="utf-8")
    lines = log.splitlines()
    failures = [line.removeprefix("[FAIL] ").strip() for line in lines if line.startswith("[FAIL]")]
    errors = sorted({line.strip() for line in lines if ERROR_LINE.search(line) and "resources still in use at exit" not in line})
    summary = next((line for line in reversed(lines) if re.match(r"\[tests\] \d+ checks", line)), "")
    m = re.match(r"\[tests\] (\d+) checks, (\d+) failures", summary)
    checks = int(m.group(1)) if m else 0
    say(summary or f"no summary line (exit {ran.returncode})")
    ok = ran.returncode == 0 and not failures and not errors and bool(m)
    return {"ok": ok, "exit_code": ran.returncode, "checks": checks, "failures": failures[:30],
            "engine_errors": errors[:30], "log": _lib.display(out)}


def print_human(r: dict) -> None:
    if "checks" not in r:
        return
    for f in r["failures"]:
        print(f"[FAIL] {f}")
    for e in r["engine_errors"]:
        print(f"[LOG] {e}")
    print(f"{r['checks']} checks, {len(r['failures'])} failures, {len(r['engine_errors'])} engine errors — log {r['log']}")
    print("OK" if r["ok"] else "FAILED")


if __name__ == "__main__":
    raise SystemExit(_lib.main(__doc__, add_args, run, print_human))
