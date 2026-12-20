class_name SimState
extends RefCounted

## Whole match state of `VolleySim`: typed fields, changed only by the sim and its phases;
## views, the bot and the game scene read it.
## Rollback / save / hash use `to_dict()` / `from_dict()`: the snapshot is a plain Dictionary
## (SyncManager stores and hashes it). Its keys, order and value types are part of the
## determinism golden hash (`DeterminismProbe`): a new field goes at the end of `to_dict()`.

var tick: int = 0
var phase: VolleySim.Phase = VolleySim.Phase.SERVE
var phase_ticks: int = 0
## xorshift32 state (`VolleySim.next_random`).
var rng: int = 0
## Points per team.
var scores: Array[int] = []
var serving_team: int = 0
var winner_team: int = -1
## Team that touched the ball last in this rally and how many times in a row (-1 = nobody yet).
var touch_team: int = -1
var touch_count: int = 0
## Set once per match: one zone per team, a net between neighbours.
var zones: Array[SimZone] = []
var nets: Array[SimNet] = []
var players: Array[SimPlayer] = []
var balls: Array[SimBall] = []
## View events: counters bump when something happens, the view edge-detects them.
var touch_serial: int = 0
var touch_player: int = -1
var point_serial: int = 0
var point_team: int = -1
var point_reason: VolleySim.Reason = VolleySim.Reason.NONE
## Buffs (`BuffSystem`): active buffs and world objects, in hook order.
var buffs: Array[SimBuff] = []
var hazards: Array[SimHazard] = []
## Next uid for a buff or world object.
var next_uid: int = 1
## `PickupSpawner`: ticks to the next pickup and the zone whose turn it is.
var pickup_ticks: int = 0
var pickup_team: int = 0
## `EnvDirector`: ticks to the next event (or to its start while warning), the event being
## warned about (-1 = none), ticks of warning left, the last event (no repeats).
var env_ticks: int = 0
var env_def: int = -1
var env_warn: int = 0
var env_last: int = -1
## Event pick after a goal (`EventPickPhase`): the team picking and its player (-1 = no pick
## running), the offered event ids and the picked offer (-1 = none yet). Offers and choice stay
## after the pick (log, views) until the next one.
var pick_team: int = -1
var pick_player: int = -1
var pick_offers: Array[int] = []
var pick_choice: int = -1
## Per player: events it picked this match and their levels, flat [def id, level, ...] in pick
## order (`EventPool`).
var event_levels: Array[PackedInt32Array] = []
## Per player: its pick is ready (true at the start; a pick uses it up, a point of its team brings
## it back, `EventPool`).
var pick_ready: Array[bool] = []
## Teams that touched a ball in this rally, one bit per team (`VolleySim.register_touch`); a point
## whose scoring team's bit is clear is an own goal.
var rally_teams: int = 0


## Tick 0, phase SERVE, no score, one frozen ball.
static func create(p_rng: int, p_scores: Array[int], p_zones: Array[SimZone], p_nets: Array[SimNet], p_players: Array[SimPlayer]) -> SimState:
	var state := SimState.new()
	state.rng = p_rng
	state.scores = p_scores
	state.zones = p_zones
	state.nets = p_nets
	state.players = p_players
	state.balls = [SimBall.new()]
	for _player in p_players:
		state.event_levels.append(PackedInt32Array())
		state.pick_ready.append(true)
	return state


## New rally: nobody has touched the ball yet, every blob's push is back to `hit_push`.
func reset_touches() -> void:
	touch_team = -1
	touch_count = 0
	rally_teams = 0
	for player in players:
		player.hit_count = 0


## Snapshot form (rollback / hash): same keys, order and types as the old Dictionary state.
func to_dict() -> Dictionary:
	var score_list: Array = []
	for score in scores:
		score_list.append(score)
	var zone_list: Array = []
	for zone in zones:
		zone_list.append(zone.to_dict())
	var net_list: Array = []
	for net in nets:
		net_list.append(net.to_dict())
	var player_list: Array = []
	for player in players:
		player_list.append(player.to_dict())
	var ball_list: Array = []
	for ball in balls:
		ball_list.append(ball.to_dict())
	var buff_list: Array = []
	for buff in buffs:
		buff_list.append(buff.to_dict())
	var hazard_list: Array = []
	for hazard in hazards:
		hazard_list.append(hazard.to_dict())
	var offer_list: Array = []
	for offer in pick_offers:
		offer_list.append(offer)
	var level_list: Array = []
	for levels in event_levels:
		level_list.append(levels.duplicate())
	var ready_list: Array = []
	for ready in pick_ready:
		ready_list.append(ready)
	return {
		"tick": tick,
		"phase": phase,
		"phase_ticks": phase_ticks,
		"rng": rng,
		"scores": score_list,
		"serving_team": serving_team,
		"winner_team": winner_team,
		"touch_team": touch_team,
		"touch_count": touch_count,
		"zones": zone_list,
		"nets": net_list,
		"players": player_list,
		"balls": ball_list,
		"touch_serial": touch_serial,
		"touch_player": touch_player,
		"point_serial": point_serial,
		"point_team": point_team,
		"point_reason": point_reason,
		"buffs": buff_list,
		"hazards": hazard_list,
		"next_uid": next_uid,
		"pickup_ticks": pickup_ticks,
		"pickup_team": pickup_team,
		"env_ticks": env_ticks,
		"env_def": env_def,
		"env_warn": env_warn,
		"env_last": env_last,
		"pick_team": pick_team,
		"pick_player": pick_player,
		"pick_offers": offer_list,
		"pick_choice": pick_choice,
		"event_levels": level_list,
		"pick_ready": ready_list,
		"rally_teams": rally_teams,
	}


static func from_dict(d: Dictionary) -> SimState:
	var state := SimState.new()
	state.tick = d["tick"]
	state.phase = int(d["phase"]) as VolleySim.Phase
	state.phase_ticks = d["phase_ticks"]
	state.rng = d["rng"]
	for score in d["scores"]:
		state.scores.append(score)
	state.serving_team = d["serving_team"]
	state.winner_team = d["winner_team"]
	state.touch_team = d["touch_team"]
	state.touch_count = d["touch_count"]
	for zone in d["zones"]:
		state.zones.append(SimZone.from_dict(zone))
	for net in d["nets"]:
		state.nets.append(SimNet.from_dict(net))
	for player in d["players"]:
		state.players.append(SimPlayer.from_dict(player))
	for ball in d["balls"]:
		state.balls.append(SimBall.from_dict(ball))
	state.touch_serial = d["touch_serial"]
	state.touch_player = d["touch_player"]
	state.point_serial = d["point_serial"]
	state.point_team = d["point_team"]
	state.point_reason = int(d["point_reason"]) as VolleySim.Reason
	for buff in d["buffs"]:
		state.buffs.append(SimBuff.from_dict(buff))
	for hazard in d["hazards"]:
		state.hazards.append(SimHazard.from_dict(hazard))
	state.next_uid = d["next_uid"]
	state.pickup_ticks = d["pickup_ticks"]
	state.pickup_team = d["pickup_team"]
	state.env_ticks = d["env_ticks"]
	state.env_def = d["env_def"]
	state.env_warn = d["env_warn"]
	state.env_last = d["env_last"]
	state.pick_team = d["pick_team"]
	state.pick_player = d["pick_player"]
	for offer in d["pick_offers"]:
		state.pick_offers.append(offer)
	state.pick_choice = d["pick_choice"]
	for levels in d["event_levels"]:
		state.event_levels.append(PackedInt32Array(levels))
	for ready in d["pick_ready"]:
		state.pick_ready.append(bool(ready))
	state.rally_teams = d["rally_teams"]
	return state
