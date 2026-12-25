---
paths:
  - "core/lib/hfsm/**"
  - "src/game/hfsm/**"
  - "src/game/main.gd"
  - "src/game/scenes/app_root/**"
  - "**/*hfsm*.json"
---
# HFSM (ported from quizmatik; keep semantics)
- `HFSM.new(tree, entities, scene_config)`; scenes extend `IScene` (`initialize`/`deinit`/`on_event`).
- JSON: one root; reserved `enter`,`leave`,`consume`,`states`,`scene`; other keys = binding slots. Events `ev.*`, trailing `*` wildcard; omitted `enter` = `["sys.enter"]`.
- `scene: {id, loading_screen, async_loading, on_event}`; id → `HfsmScenePaths.PATHS`.
- Transitions post-order (children first); `consume` stops bubbling. Don't change casually.
- App: `App`(app_root) → `Menu` | `Battle`(game) | `PostBattle`, beside them `Online`(online) → `Room`(room: enter `ev.open_room`, leave `ev.open_menu` / `ev.close_room`) — a context with a lifetime gets a state, so no scene has to remember to close it; AppRoot emits `ev.open_platform` → `App/Platform` router opens one branch (`WEB`/`Android`/`Desktop` → store contexts), like quizmatik; only if `OS.is_debug_build()` AppRoot also emits `ev.open_debug` → `App/Debug`(debug_panel).
- `App/Campaign`(campaign, entered with the menu and never left) → `CampaignLevels`, `CampaignEditor` (dev): the whole campaign is this state + `scenes/campaign/`; it offers its menu button through `MenuModes`, so without the state there is no button. A new mode does the same.
- Leaving a match: `ev_start_game` payload `back_event` = the HFSM event AppRoot emits instead of `ev.open_menu`.
- RootEvents → `hfsm.add_event` bridge lives on app_root scene, not `main.gd`. Start HFSM after 2 idle frames.
- BoundEntities are light `RefCounted`, never mount scenes. Menu windows are NOT HFSM states.
- `core/lib/hfsm` has no project types.
