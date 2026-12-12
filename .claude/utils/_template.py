"""Count lines in text files (template: copy it and replace the task).

Reads the given files and prints how many lines each has. Changes nothing.
Paths are relative to the current folder; with no paths it counts the
project's `.claude/rules/*.md`.

Examples:
  python .claude/utils/_template.py
  python .claude/utils/_template.py CLAUDE.md .claude/rules/project.md
  python .claude/utils/_template.py --max 50 --json
"""
from __future__ import annotations

import argparse
import json
import sys
from pathlib import Path

PROJECT_ROOT = Path(__file__).resolve().parents[2]


def parse_args(argv: list[str] | None) -> argparse.Namespace:
    parser = argparse.ArgumentParser(
        description=__doc__,
        formatter_class=argparse.RawDescriptionHelpFormatter,
    )
    parser.add_argument("paths", nargs="*", type=Path, help="files to count (default: .claude/rules/*.md)")
    parser.add_argument("--max", type=int, default=0, help="fail (exit 1) if a file has more lines; 0 = no limit")
    parser.add_argument("--json", action="store_true", help="print one JSON object (for agents)")
    return parser.parse_args(argv)


def run(args: argparse.Namespace) -> dict:
    """Do the work and return the result as plain data (no printing here)."""
    paths = args.paths or sorted((PROJECT_ROOT / ".claude" / "rules").glob("*.md"))
    files = []
    errors = []
    for path in paths:
        try:
            lines = len(path.read_text(encoding="utf-8").splitlines())
        except OSError as exc:
            errors.append({"path": str(path), "error": exc.strerror or str(exc)})
            continue
        files.append({"path": _display(path), "lines": lines, "over": args.max > 0 and lines > args.max})
    ok = not errors and not any(f["over"] for f in files)
    return {"ok": ok, "max": args.max, "files": files, "errors": errors}


def print_human(result: dict) -> None:
    for f in result["files"]:
        mark = "  <-- over limit" if f["over"] else ""
        print(f"{f['lines']:5}  {f['path']}{mark}")
    for e in result["errors"]:
        print(f"error: {e['path']}: {e['error']}", file=sys.stderr)
    print("OK" if result["ok"] else "FAILED")


def _display(path: Path) -> str:
    """Project-relative path with forward slashes when possible."""
    try:
        return path.resolve().relative_to(PROJECT_ROOT).as_posix()
    except ValueError:
        return path.as_posix()


def main(argv: list[str] | None = None) -> int:
    for stream in (sys.stdout, sys.stderr):
        stream.reconfigure(encoding="utf-8")
    args = parse_args(argv)
    result = run(args)
    if args.json:
        print(json.dumps(result, ensure_ascii=False, indent=2))
    else:
        print_human(result)
    return 0 if result["ok"] else 1


if __name__ == "__main__":
    raise SystemExit(main())
