# Architecture (always) — same as quizmatik
Reference implementation: `D:\Godot\MyProjects\quizmatik` (`GGamezebo/quizmatik`), rules in its `.claude/rules/godot-paradigm.md` + `architecture.md`. In doubt → copy its pattern; never invent a parallel system.
Layers (code split by layer; deps point down only):
- `src/game/` HFSM bootstrap, contexts, scenes (orchestration + the context's own rules/FSM, e.g. `game/volley_sim`, like quizmatik `game_logic`; features never call it, they read its typed `SimState` and `cfg` as read-only data) → `src/features/` isolated features / `src/entities/` entities built from `src/entities/components/` (`entities.md`) → `src/ui/`, `src/common/` shared game widgets/Resources → `core/` project-agnostic libs (never import `src/`).
HFSM:
- HFSM creates states, mounts their scenes, drives all transitions between app phases/scenes.
- Each large context = own HFSM state + scene: phases, platforms, onboarding/tutorial, server-driven features. Host scenes expose only passive hooks (Resource `ev_*`).
- Platform code lives only in platform HFSM contexts (`App/Platform` → `WEB`/`Android`/`Desktop`/…); parent checks `OS.has_feature` once and opens only the running platform's branch. Game/features stay platform-agnostic, talk to platform via Resource events (`RootEvents.ev_share_text` → the phone's «share» window).
Context scene:
- Every scene runs standalone (F6), without HFSM/parent/siblings: defaults = `@export` `.tres` (data + events); empty payload never crashes.
- In app: HFSM activates state → `initialize(data)` → `ResourceUtils.update_resource(live, data)` overrides defaults.
- State's events Resource (`ev_*` signals in `.tres`) is global within that state; contexts talk to each other only through these events. No direct refs across contexts.
UI:
- Static UI (all elements known upfront) = nodes in `.tscn` built in editor; script only sets state/text/visibility, connects signals.
- Only dynamic UI in code, via editor-made template `.tscn` + `instantiate()`; never `Control.new()` trees.
- Debug UI = tabs of the `DebugPanel` context (HFSM `App/Debug`, opened by AppRoot only when `OS.is_debug_build()`). All debug code lives in `debug_panel/`; game code never references it and gets no debug exports, events, getters or hooks. The panel watches the tree: a scene from a tab's `DebugTabDef.target_scene` enters (e.g. the battle) → it creates the tab and hands it that scene; the scene leaves → tab freed (`always_open` tabs stay and only hear `on_target_changed`). Tabs may read and change their target's private fields (the one exception to encapsulation and "no direct refs"). A tab = `debug_panel/panels/{name}/` (`DebugTab` scene + `DebugTabDef`, listed in `debug_panel.tscn`). No debug widgets in HUD/screens. Exception: the campaign level editor is part of the campaign context (`scenes/campaign/editor`, shown only when `OS.is_debug_build()`).
- Game entities with visuals (blob, ball, court, pickups, FX): at least a node skeleton in `.tscn`, editable in the editor; script only drives it, no `_draw()` art (`view.md`).
No singletons:
- No autoloads, static global state, or self-registering instances. Only third-party plugins may bring one (rollback `SyncManager`).
Reuse placement:
- Generic and truly project-independent (patterns, utils; e.g. `hfsm`, `fsm`, `EventListener`) → `core/lib/{name}/`. Mixed code → split: generic part to `core/`, game wiring in `src/`.
- Reusable but game-dependent entity parts → `src/entities/components/{name}/` (`entities.md`).
- Exception: features keep all their deps inside their folder, even if duplicated.
Components:
- Split big objects into small components by logical responsibility.
- Parent creates children in the scene tree and calls their methods directly; children only emit `ev_*`; only the parent subscribes. Children never hold/fetch parent (`get_parent()`, `owner`, injected ref). Siblings never call each other.
- Reusable, but no over-engineering: no abstraction without a second real use.
SOLID: one reason to change per script; extend via new component/Resource/state, not `if kind ==`; subclasses keep base contract; small public surface; depend on exported Resources/signals/`class_name`, not paths/globals.
Balance knobs: every gameplay/feel number (physics, rules, AI, timings, FX) is an `@export` with a `##` tooltip in a `.tres` Resource or scene; no magic numbers in sim/AI/view code. Defaults keep behaviour (determinism golden hash). Every config a designer tunes is listed in the debug «Конфиги» tab: one `DebugConfigDef` in `debug_panel/panels/config_debug/config_debug_tab.tscn` → `configs` (`sim_section` if the battle copies it into `VolleySim.cfg`).
Godot best practices: scene composition, signals up / calls down, typed GDScript, `@export` over `res://`, Resources for data, `RefCounted` for pure logic.
Logging: `logging.md`.
