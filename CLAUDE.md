# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

# Goofy Ball
Godot 4.8 2D online slime volleyball (Blobby Volley + chaotic buffs). Mobile first, then web/PC.
Technical approaches mirror `GGamezebo/quizmatik` (structure, HFSM, scene isolation, Resource events, editor-first UI).
Core rules: `.claude/rules/` (auto-loaded; path-scoped ones load only for matching files).
Read docs ONLY when the task needs them:
- game design, buffs, modes, monetization → `docs/design/GDD.md`
- campaign levels (scenarios vs bots, in-game editor) → `.claude/plans/campaign-sandbox/README.md`
- blob movement knobs vs the designer's doc (`concept/movement.pdf`) → `docs/design/movement.md`
- every preset field (physics, arena, rules, jelly) explained, buffs aside → `docs/design/configs.md`
- sim/net/server architecture → `docs/tech/architecture.md`
- development plan: current iteration, what is done / missing → `.claude/roadmap/roadmap.md` (+ the iteration's `i<N>-*.md`); feature plans → `.claude/plans/`
- what iteration 1 shipped, playtest/e2e how-to and results → `docs/iteration-1.md`
- Nakama server setup, ports, security → `server/README.md`
- art style → `concept/art-direction.md`
- UI screens, navigation, UI principles → `concept/ui.md`

## Commands
Godot 4.8 (CI pins `4.8-stable`). Locally `godot` = `D:\Godot\Godot_v4.8-stable_win64.exe\Godot_v4.8-stable_win64_console.exe` (console build, so output reaches the shell).
- Unit tests: `godot --headless --path . --script res://tests/run_all.gd` — runs every `test_*` method of every `tests/cases/test_*.gd` (`extends TestCase`, `expect` / `expect_eq`); non-zero exit on failure. No per-test filter: to run one case, temporarily narrow `run_all.gd` or run the whole suite.
- CI also fails on any `SCRIPT ERROR:` / `ERROR:` / `Parse Error` line in the log (except "resources still in use at exit"), so check the log, not only the exit code.
- Import after adding assets/scripts: `godot --headless --path . --import`.
- e2e over ENet (two processes, same args to both; runs in CI): `godot --headless --path . --script res://tests/e2e/online_peer.gd -- role=host port=24777`, then `role=guest port=24777`. Options: `lag=none|wifi|4g|bad|spikes|freeze`, `input=idle`, `stress=0`.
- e2e through a real Nakama (`server/` running): `tests/e2e/nakama_peer.gd -- role=host|guest code_file=<path> --profile=e2e_host|e2e_guest`; `GOOFY_P2P=0` on the host forces relay. A stale `user://online.cfg` in an e2e profile can beat `online_local.tres`; set `GOOFY_NAKAMA_HOST` / `GOOFY_NAKAMA_PORT` to pick the server explicitly.
- Local server: `cd server && docker compose up -d` (needs `server/.env` from `.env.example`).
- Exports (CI `export` job): `godot --headless --path . --export-debug "Windows Desktop" bin/windows/GoofyBall.exe`, `--export-debug "Android" bin/android/GoofyBall.apk`.
- Web (not in CI): `--export-debug "Web" bin/web/index.html`. Debug on purpose for now, so the browser build has the debug panel; switch to `--export-release` for the public web build (roadmap iteration 5).
- A pasted message with `[goofy-level:…]` = a campaign level shared from a phone: save it to a text file and run `python .claude/utils/import_level.py <file>` (`--dry-run` first; `--replace` only when the user wants the project's version overwritten).
- Deploy to the test host `https://goofy-ball.duckdns.org` (web export + `server/nakama/modules/*.lua`, Nakama restarted only when a module changed, health check): `python .claude/utils/deploy_host.py` (`--dry-run`, `--skip-web`, `--skip-server`, `--release`); host state: `check_host.py`; console tunnel / host shell / container: `host_access.py`. Same through the `deploy-host` / `host-check` subagents and the `manager` mod pane (`/manager`, opens at session start: clients, tests, host, deploy). Deploy only when the user asks: the VPS is shared with other games.

## Agent workspace (`.claude/`)
- `roadmap/` development plan: `roadmap.md` (state, iteration list) + `i<N>-<slug>.md` per iteration · `plans/<feature>/` plan of a feature in progress, deleted when done (`rules/planning.md`; the `new-feature` skill's `.claude/plan/` = `.claude/plans/` here).
- `agents/` project subagents (`deploy-host`, `host-check`, `run-tests`) · `utils/` Python CLI utilities for agents, the mod and people (`deploy_host`, `check_host`, `host_access`, `run_clients`, `run_tests`, `measure_bots`, `import_level`) · before adding one, read `rules/agents.md` / `rules/utils.md`.
- `mods/` Claude app mods, enabled in `.claude/settings.json` (`manager`; marketplace path `./.claude/mods` resolves from the project root, never an absolute path). Setting up a second person (mod, deploy, own SSH key to the host) → `utils/README.md`.

## Server address in builds
`OnlineConfig` (`src/features/nakama_room/online_config.gd`): defaults → `res://online_local.tres` (git-ignored, the developer's server host/port/`server_key`, baked into every build; template `online_local.tres.example`) = the build's address. Release builds use only that. Debug builds also apply `user://online.cfg` (written by the debug panel «Сервер» tab) and then env `GOOFY_NAKAMA_HOST` / `_PORT` / `_KEY`. `server_key` must equal `NAKAMA_SERVER_KEY` in the server's `.env`.

## Git
`main` (releases) ← `develop` (integration) ← `feature/…`, `fix/…`, `docs/…`, `chore/…`. Feature → `develop` squash merge, `develop` → `main` merge commit. Commit subjects in English, imperative, ≤ 72 chars. Fill `.github/pull_request_template.md`.
