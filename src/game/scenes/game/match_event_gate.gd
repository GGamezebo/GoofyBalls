class_name MatchEventGate
extends RefCounted

## Turns sim state changes into match events (point, match over, buff log lines) only once the tick they
## happened on can no longer be rolled back. Online the latest ticks are predicted: a point
## seen there may vanish after a rollback, so the HUD must not flash "ОЧКО!" for it yet.
## Owner calls: `on_ticked(tick)` after every sim step (re-simulated ones too),
## `on_rolled_back()` when an older state was loaded, `release(confirmed_tick)` once per frame.

## Point scored on tick `tick`; `scores` = all team scores right after it.
signal ev_point(team: int, reason: int, scores: Array, tick: int)
signal ev_match_over(winner_team: int, tick: int)
## A buff / world event line for the log: `event` = buff_grant | buff_activate | buff_expire |
## self_destruct | pickup_spawn | env_warn | env_start | env_end | theme_start | theme_end |
## event_pick_start | event_pick | event_pick_skip; `data` = ids and values.
signal ev_buff(event: String, data: Dictionary, tick: int)

const EV_BUFF_GRANT := "buff_grant"
const EV_BUFF_ACTIVATE := "buff_activate"
const EV_BUFF_EXPIRE := "buff_expire"
const EV_SELF_DESTRUCT := "self_destruct"
const EV_PICKUP_SPAWN := "pickup_spawn"
const EV_ENV_WARN := "env_warn"
const EV_ENV_START := "env_start"
const EV_ENV_END := "env_end"
const EV_THEME_START := "theme_start"
const EV_THEME_END := "theme_end"
const EV_PICK_START := "event_pick_start"
const EV_PICK := "event_pick"
const EV_PICK_SKIP := "event_pick_skip"

var _sim: VolleySim
## `point_serial` along the timeline the sim is on now.
var _serial: int = 0
## Points seen but not confirmed yet, oldest first: {serial, tick, team, reason, scores}.
var _pending: Array[Dictionary] = []
## Tick the match ended on in the current timeline (-1 = not over there).
var _over_tick: int = -1
var _over_released: bool = false
## Buff uid → [def, target kind, target] and pickup uids along the current timeline; env warning.
var _buffs: Dictionary = {}
var _pickups: Dictionary = {}
var _env_def: int = -1
## Team picking an event along the current timeline (-1 = no pick).
var _pick_team: int = -1
## Which players are out (a self-destruct buff lives 0 ticks: the player going out is what shows).
var _out: Array[bool] = []
## Buff lines seen but not confirmed yet, oldest first: {tick, event, data}.
var _buff_pending: Array[Dictionary] = []


func _init(sim: VolleySim) -> void:
	_sim = sim
	_serial = sim.state.point_serial
	if sim.is_match_over():
		_over_tick = sim.state.tick
	_snapshot_buffs()
	# A theme drawn at the very first serve is already running: report it (passives stay quiet).
	for buff in sim.state.buffs:
		var def := sim.buffs.catalog.buff(buff.def)
		if def != null and def.kind == BuffDef.Kind.THEME:
			_add_line(sim.state.tick, EV_THEME_START, _buff_data(buff.uid, buff.def, buff.target_kind, buff.target))


func on_ticked(tick: int) -> void:
	var state := _sim.state
	var serial := state.point_serial
	if serial > _serial:
		_pending.append({
			"serial": serial, "tick": tick, "team": state.point_team,
			"reason": state.point_reason, "scores": state.scores.duplicate(),
		})
		_skip_line(tick)
	_serial = serial
	if _over_tick < 0 and _sim.is_match_over():
		_over_tick = tick
	_diff_buffs(tick)


## Returns how many unconfirmed points the rollback undid (they come back if re-simulated).
func on_rolled_back() -> int:
	_serial = _sim.state.point_serial
	var kept: Array[Dictionary] = []
	for point in _pending:
		if int(point["serial"]) <= _serial:
			kept.append(point)
	var dropped := _pending.size() - kept.size()
	_pending = kept
	if not _over_released and not _sim.is_match_over():
		_over_tick = -1
	var now := _sim.state.tick
	_buff_pending = _buff_pending.filter(func(line: Dictionary) -> bool: return int(line["tick"]) <= now)
	_snapshot_buffs()
	return dropped


## Emits every event whose tick is <= `confirmed_tick`, each exactly once.
func release(confirmed_tick: int) -> void:
	while not _pending.is_empty() and int(_pending[0]["tick"]) <= confirmed_tick:
		var point: Dictionary = _pending.pop_front()
		ev_point.emit(int(point["team"]), int(point["reason"]), point["scores"], int(point["tick"]))
	while not _buff_pending.is_empty() and int(_buff_pending[0]["tick"]) <= confirmed_tick:
		var line: Dictionary = _buff_pending.pop_front()
		ev_buff.emit(str(line["event"]), line["data"], int(line["tick"]))
	if not _over_released and _over_tick >= 0 and _over_tick <= confirmed_tick:
		_over_released = true
		ev_match_over.emit(_sim.state.winner_team, _over_tick)


## True once the match end was confirmed (and announced).
func is_over_confirmed() -> bool:
	return _over_released


# --- buff log -----------------------------------------------------------------------------

## What the timeline holds now (after a load or at the start): nothing new to report.
func _snapshot_buffs() -> void:
	var state := _sim.state
	_buffs.clear()
	for buff in state.buffs:
		_buffs[buff.uid] = [buff.def, buff.target_kind, buff.target]
	_pickups.clear()
	for hazard in state.hazards:
		if _is_pickup(hazard):
			_pickups[hazard.uid] = true
	_env_def = state.env_def
	_pick_team = state.pick_team
	_out.clear()
	for player in state.players:
		_out.append(player.out)


func _diff_buffs(tick: int) -> void:
	var state := _sim.state
	var catalog := _sim.buffs.catalog
	var now := {}
	for buff in state.buffs:
		now[buff.uid] = true
		if _buffs.has(buff.uid):
			continue
		_buffs[buff.uid] = [buff.def, buff.target_kind, buff.target]
		var def := catalog.buff(buff.def)
		var kind := def.kind if def != null else BuffDef.Kind.PASSIVE
		var event := EV_BUFF_GRANT
		match kind:
			BuffDef.Kind.PICKUP:
				event = EV_BUFF_ACTIVATE
			BuffDef.Kind.ENV:
				event = EV_ENV_START
			BuffDef.Kind.THEME:
				event = EV_THEME_START
			BuffDef.Kind.ACTION:
				event = EV_SELF_DESTRUCT
		_add_line(tick, event, _buff_data(buff.uid, buff.def, buff.target_kind, buff.target))
	for uid: int in _buffs.keys():
		if now.has(uid):
			continue
		var was: Array = _buffs[uid]
		_buffs.erase(uid)
		var def := catalog.buff(int(was[0]))
		if def != null and def.kind == BuffDef.Kind.ACTION:
			continue # self-destruct ends on its own tick: already logged
		var event := EV_BUFF_EXPIRE
		if def != null and def.kind == BuffDef.Kind.ENV:
			event = EV_ENV_END
		elif def != null and def.kind == BuffDef.Kind.THEME:
			event = EV_THEME_END
		_add_line(tick, event, _buff_data(uid, int(was[0]), int(was[1]), int(was[2])))
	var pickups := {}
	for hazard in state.hazards:
		if not _is_pickup(hazard):
			continue
		pickups[hazard.uid] = true
		if not _pickups.has(hazard.uid):
			_add_line(tick, EV_PICKUP_SPAWN, {"uid": hazard.uid, "buff": hazard.a,
				"x": snappedf(hazard.x, 0.01), "y": snappedf(hazard.y, 0.01)})
	_pickups = pickups
	for i in mini(_out.size(), state.players.size()):
		var out := state.players[i].out
		if out and not _out[i]:
			_add_line(tick, EV_SELF_DESTRUCT, {"player": i})
		_out[i] = out
	if state.env_def != _env_def:
		if state.env_def >= 0:
			_add_line(tick, EV_ENV_WARN, {"buff": state.env_def, "ticks": state.env_warn})
		_env_def = state.env_def
	if state.pick_team != _pick_team:
		_pick_lines(tick)
		_pick_team = state.pick_team


## The point just scored gives no event pick: who misses it and why (`EventPool.skip_reason`:
## own goal, pick used up, empty pool). Quiet when the rules have no pick or the point won the match.
func _skip_line(tick: int) -> void:
	var state := _sim.state
	if TwoTeamPoints.match_winner(state.scores, _sim.param_i("win_score")) >= 0:
		return
	var reason := EventPool.skip_reason(_sim)
	if reason.is_empty() or reason == EventPool.SKIP_OFF or reason == EventPool.SKIP_NOBODY:
		return
	var player := EventPool.chooser(state)
	_add_line(tick, EV_PICK_SKIP, {"player": player, "team": state.players[player].team, "reason": reason})


## Event pick started (who picks, what is offered) or ended (what was applied, at which level).
func _pick_lines(tick: int) -> void:
	var state := _sim.state
	if state.pick_team >= 0:
		_add_line(tick, EV_PICK_START, {"player": state.pick_player, "team": state.pick_team,
			"offers": ",".join(state.pick_offers.map(func(id: int) -> String: return str(id)))})
		return
	if state.pick_choice < 0 or state.pick_choice >= state.pick_offers.size():
		return
	var def_id := state.pick_offers[state.pick_choice]
	var def := _sim.buffs.catalog.buff(def_id)
	_add_line(tick, EV_PICK, {"player": state.pick_player, "team": state.point_team, "buff": def_id,
		"name": def.resource_path.get_file().get_basename() if def != null else "",
		"level": EventPool.level_of(state, state.pick_player, def_id)})


func _add_line(tick: int, event: String, data: Dictionary) -> void:
	_buff_pending.append({"tick": tick, "event": event, "data": data})


func _buff_data(uid: int, def_id: int, target_kind: int, target: int) -> Dictionary:
	var def := _sim.buffs.catalog.buff(def_id)
	var data := {"uid": uid, "buff": def_id, "name": def.resource_path.get_file().get_basename() if def != null else ""}
	match target_kind:
		SimBuff.Target.PLAYER:
			data["player"] = target
		SimBuff.Target.TEAM:
			data["team"] = target
	return data


func _is_pickup(hazard: SimHazard) -> bool:
	for system in _sim.buffs.catalog.systems:
		if system is PickupSpawner and (system as PickupSpawner).pickup != null:
			return hazard.def == (system as PickupSpawner).pickup.id
	return false

