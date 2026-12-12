---
paths:
  - ".claude/utils/**"
---
# Python utilities (.claude/utils/)
Small CLI scripts for repeated deterministic tasks. One script serves agents, mods and people: a human runs it from `--help` alone.
- One script = one task, `snake_case.py` named verb + object (`check_host.py`). Python 3.13, stdlib only; a needed package → `requirements.txt` here + a note in `README.md`.
- Start from `_template.py` (shared host/Godot/ssh helpers and the common `main()` in `_lib.py`, not a utility): module docstring (what, inputs, changes, examples) shown by `--help`, `argparse`, `run()` returns plain data, `main() -> int`.
- Runs from any folder: `python .claude/utils/<name>.py`; project paths resolve from `PROJECT_ROOT` (script location), user paths come as args.
- Output: readable text by default; `--json` = one JSON object on stdout for agents and the `manager` mod, progress lines then go to stderr. Errors → stderr; exit 0 ok, 1 check failed / error, 2 bad usage (argparse).
- Read-only by default. A script that writes says what in `--help`, prints every change, has `--dry-run`; deleting needs an explicit flag.
- UTF-8 everywhere (Windows console): reconfigure stdout/stderr, open files with `encoding="utf-8"`.
- No game rules (`volley_sim` holds them), no secrets or tokens in code or output, no network unless the task is about it.
- Every utility → a line in `README.md` (name, what it does, example command).
