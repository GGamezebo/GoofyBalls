---
paths:
  - "src/game/scenes/game/volley_sim/buffs/**"
  - "src/features/buff_fx/**"
---
# Buffs / env events
Buffs are recipes of reusable blocks plugged into the sim core, never patches of it. Details: `docs/tech/architecture.md` §5.
- Kinds: PASSIVE (character: `BuffCatalog.character_passives` by `character_id`, granted at match start), PICKUP (1 slot, Action button; `PickupSpawner`), ENV (events: picked after a goal for the scoring team, see below; the timer `EnvDirector` is off by default, `env_enabled`), ACTION (empty slot → `BuffCatalog.empty_action` = self_destruct).
- `BuffDef` (.tres, int id, never reused): duration, stack, `rally_scoped`, deck `weight`, `modifiers[]` (`ModifierDef`), `hooks[]` (`HookBinding`: hook → ordered `BuffEffect` blocks). World objects = `HazardDef` (shape, life, hits_*, `motion`, hooks).
- Blocks = small Resource scripts: `BuffEffect` (`buffs/effects/`), `HazardPlacement`, `HazardMotion`, `TargetSelector`, `SimSystem` (directors). Only `@export` settings, no runtime fields; one instance serves every match.
- New number/view-only buff = one `.tres` (modifiers only). New behaviour = recipe of existing blocks; missing action → one new block usable by all buffs. Never `if def_id == X` in the core.
- Runtime data only in `SimState`: `buffs[]` (`SimBuff`), `hazards[]` (`SimHazard`, generic fields + a/b/c), player `slot`/`out`/`action_held`/`warp`, director timers. Modifiers are derived from active buffs, not stored. A new buff never changes the `to_dict()` schema.
- Numbers: every sim knob via `VolleySim.param(name, target)` (physics → arena → rules; keys never overlap) = preset ⊕ modifiers: SET → MUL → ADD → AT_LEAST/AT_MOST → `BuffCatalog.limits`; `ramp_in/out_time` fade. Targets: TARGET (buff's player/team; global = all), BALL, TARGET_TEAM, OPPONENTS, ALL, NET.
- Event pick: pool = `catalog.deck(ENV)` (a new ENV def joins it by itself), one copy per player; `EventPool` (chooser, offers, apply) + `EventPickPhase`. A pick = TEAM buff on the scoring team, `source` = picker, `SimBuff.level`; a repeat raises the level; at `event_max_level` it leaves that player's pool. Per-player levels: `SimState.event_levels`. A pick needs `EventPool.skip_reason` empty: not an own goal (`SimState.rally_teams`, set by `register_touch`), the chooser's `pick_ready` (true at start, a pick clears it, any point of its team sets it), a non-empty pool. HUD «С» sign: `HudPickBadge` via `ev_pick_ready_changed`.
- Levels: `BuffDef.levels[]` (`EventLevel` of `LevelValue` key/title/value; `icon`, `description` for the pick window). A number follows the level via `ModifierDef.value_key` or `BuffEffect.level_keys` (field → key) read with `num(sys, ctx, field)`; no level/key → the block's own value. Never `if level ==` in a block.
- Hooks: `HookBinding.Hook` enum; a new hook = enum value + one `fire` call in the core. `BuffContext.handled/cancel` let blocks replace or cancel what the core does next.
- Effects change the world only through `BuffSystem` verbs (grant, expire, spawn_hazard, despawn, give_to_slot, apply_impulse, teleport, explode, knock_out, touch_ball, rng / rng_between / draw). Randomness only `sys.rng`; no sin/cos; positions as scalar floats (no `Vector2` in state).
- `teleport` bumps the body's `warp`; views snap on it instead of smoothing it as a rollback correction.
- `BuffCatalog` (.tres, explicit lists): order = hook order = determinism; append, never sort. Every def `.tres` under `buffs/defs/<name>/` must be in it (test).
- `buff_fx` reads sim `state` only as plain data from `MatchView`, never imports sim types; `def` id → template `.tscn` via its own `.tres`.
- Debug «Бафы» tab edits the loaded defs live (`catalog.rebuild()` + `buffs.mark_dirty()`); a new block script also goes into `buff_block_types.tres` (test).
- Logs: `MatchEventGate` turns buff / object changes into `INFO match buff_* / pickup_spawn / env_* / self_destruct / event_pick_start / event_pick / event_pick_skip` on confirmed ticks; never log from the sim.
- Tests: only the generic per-buff test (`tests/cases/test_buffs.gd`) plus core-critical cases.
