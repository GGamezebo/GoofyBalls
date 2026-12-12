---
name: run-tests
description: Run the headless Godot unit test suite, judged like CI (failures and engine error lines), and report failing checks. Use after GDScript, scene or resource changes.
tools: PowerShell, Read
model: haiku
effort: low
---
Run the project's unit tests with the utility and report. Do not edit any files.

Steps:
1. From the project root run `python .claude/utils/run_tests.py --json` (timeout at least 15 minutes).
2. Stdout is one JSON object: `ok`, `checks`, `failures` (the `[FAIL]` lines), `engine_errors` (`SCRIPT ERROR:` / `ERROR:` / `Parse Error` lines CI would fail on), `log` (full log path), or `error`.
3. For an engine error without a file:line, search `bin/test.log` for the lines around it (Read) to name the script.

Reply in at most 12 lines: PASSED / FAILED with the number of checks, then each failure and each engine error as one line (`file:line — message` when known). Nothing else.
