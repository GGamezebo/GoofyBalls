class_name EventPool
extends RefCounted

## The event pick after a goal (`EventPickPhase`). The pool = every event of the game
## (`BuffCatalog.deck(ENV)`: a new event in the catalog is in the pool at once). Each player has its
## own copy: an event it raised to `event_max_level` leaves it. Levels live in
## `SimState.event_levels`; a picked event is a buff on the scoring team whose `level` sets its
## numbers (`BuffDef.levels`). A player's pick is ready at the start (`SimState.pick_ready`); a
## pick uses it up, any point of its team brings it back. An own goal (the scoring team never
## touched the ball this rally, `SimState.rally_teams`) gives no pick. Static helpers over the
## sim, no state of their own.

## `skip_reason` values: the rules have no pick, nobody to pick, an own goal, the chooser's pick
## is used up, the chooser's pool is empty.
const SKIP_OFF := "off"
const SKIP_NOBODY := "nobody"
const SKIP_OWN_GOAL := "own_goal"
const SKIP_USED := "used"
const SKIP_EMPTY := "empty"


## Every event of the game, in catalog order.
static func pool(catalog: BuffCatalog) -> Array[BuffDef]:
	return catalog.deck(BuffDef.Kind.ENV)


## Level of event `def_id` picked by player `player` (0 = never picked).
static func level_of(state: SimState, player: int, def_id: int) -> int:
	if player < 0 or player >= state.event_levels.size():
		return 0
	var flat := state.event_levels[player]
	for k in range(0, flat.size() - 1, 2):
		if flat[k] == def_id:
			return flat[k + 1]
	return 0


## Ids of the events player `player` may still be offered (below the top level), catalog order.
static func available(sim: VolleySim, player: int) -> Array[int]:
	var top := sim.param_i("event_max_level")
	var out: Array[int] = []
	for def in pool(sim.buffs.catalog):
		if level_of(sim.state, player, def.id) < top:
			out.append(def.id)
	return out


## Player who picks after the last point: the first one of a team that did not score (two teams:
## the one that let the ball in); -1 = none.
static func chooser(state: SimState) -> int:
	for i in state.players.size():
		if state.players[i].team != state.point_team:
			return i
	return -1


## A pick follows the point (`skip_reason` has none).
static func can_pick(sim: VolleySim) -> bool:
	return skip_reason(sim).is_empty()


## Why no pick follows the last point ("" = one does): `SKIP_*`. The match end is not checked.
static func skip_reason(sim: VolleySim) -> String:
	if not sim.param_b("event_pick_enabled"):
		return SKIP_OFF
	var state := sim.state
	var player := chooser(state)
	if player < 0:
		return SKIP_NOBODY
	if not touched(state, state.point_team):
		return SKIP_OWN_GOAL
	if not is_ready(state, player):
		return SKIP_USED
	if available(sim, player).is_empty():
		return SKIP_EMPTY
	return ""


## Team `team` touched a ball in this rally.
static func touched(state: SimState, team: int) -> bool:
	return team >= 0 and (state.rally_teams & (1 << team)) != 0


## Player `player`'s pick is ready (not used up since its team's last point).
static func is_ready(state: SimState, player: int) -> bool:
	return player >= 0 and player < state.pick_ready.size() and state.pick_ready[player]


## Team `team` got a point: the picks of all its players are ready again.
static func on_point(state: SimState, team: int) -> void:
	for i in mini(state.players.size(), state.pick_ready.size()):
		if state.players[i].team == team:
			state.pick_ready[i] = true


## Up to `event_pick_offers` different events of player `player`'s pool, drawn evenly (`sys.rng`).
static func draw_offers(sim: VolleySim, player: int) -> Array[int]:
	var left := available(sim, player)
	var out: Array[int] = []
	var count := mini(sim.param_i("event_pick_offers"), left.size())
	for _k in count:
		var index := sim.buffs.rng(left.size())
		out.append(left[index])
		left.remove_at(index)
	return out


## Player `player` picked event `def_id` for team `team`: the pick is used up, the event's level
## goes up by one. The running event of that pick gets the new level (its numbers change at
## once), else the event starts on the team (GRANT, ACTIVATE). Either way it lasts
## `event_pick_duration_time` from now. Returns the buff, null for an unknown id.
static func apply(sim: VolleySim, player: int, def_id: int, team: int) -> SimBuff:
	if player >= 0 and player < sim.state.pick_ready.size():
		sim.state.pick_ready[player] = false
	var level := mini(level_of(sim.state, player, def_id) + 1, sim.param_i("event_max_level"))
	_set_level(sim.state, player, def_id, level)
	var sys := sim.buffs
	var left := sys.ticks(sim.param("event_pick_duration_time"))
	for running in sim.state.buffs:
		if running.def == def_id and running.target_kind == SimBuff.Target.TEAM and running.target == team \
				and running.source == player:
			running.level = level
			running.left = left
			return running
	var buff := sys.grant(def_id, SimBuff.Target.TEAM, team, player, level)
	if buff == null:
		return null
	buff.left = left
	sys.fire_buff(HookBinding.Hook.ACTIVATE, buff)
	return buff


static func _set_level(state: SimState, player: int, def_id: int, level: int) -> void:
	if player < 0 or player >= state.event_levels.size():
		return
	var flat := state.event_levels[player]
	for k in range(0, flat.size() - 1, 2):
		if flat[k] == def_id:
			flat[k + 1] = level
			state.event_levels[player] = flat
			return
	flat.append(def_id)
	flat.append(level)
	state.event_levels[player] = flat
