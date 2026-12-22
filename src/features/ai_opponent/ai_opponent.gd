class_name AiOpponent
extends RefCounted

## Bot for one player. Reads the sim's typed state (`SimState`, read-only data) and its static
## physics / arena numbers, returns a sim input; `decide` is called once per tick.
## Two ways to play a ball: the simple one stands a bit behind the landing point (away from the
## net) so the hit goes over, and jumps when the ball is in reach; a planned shot
## (`AiShotPlanner`) meets the ball where the opponent will be late for it.
## Works for any team zone: positions are mirrored into "net at u = 0, my zone at u > 0" space.
## How well it plays (speed, mistakes, share of planned shots) comes from an `AiProfile`; its
## mistakes are rolled once per flight of the ball, from the match seed (same match = same bot).
## A pickup in the slot is used `pickup_use_delay` after it came, once the ball is on our side;
## the bot never blows itself up. When it picks an event after a goal it takes a random offer
## after `event_pick_delay`.

const DT := 1.0 / 60.0
## Ticks of the ball's flight looked at before a plain jump.
const JUMP_LOOK_TICKS := 40
## The ball left the planned flight by more than this (m): the plan is void.
const PLAN_DRIFT := 0.3

## Player index in the sim this bot drives.
var player_index: int = 0
var profile: AiProfile
var _axis: float = 0.0
## Blob radius + ball radius (m), and how far the blob slides from full speed to a stop.
var _reach: float = 1.0
var _brake_dist: float = 0.0
## Ticks the current pickup has been in the slot.
var _held_ticks: int = 0
var _planner := AiShotPlanner.new()
var _random := RandomNumberGenerator.new()
## The flight being played: `touch_serial` it began with (-1 = none yet) and its rolls.
var _flight: int = -1
var _react_ticks: int = 0
var _lapse_ticks: int = 0
var _aim_off: float = 0.0
var _jump_off: float = 0.0
var _attack: bool = false
## Landing point (u) the bot believes in.
var _landing_u: float = 0.0
## Planned shot, the flight it was made for and ticks since then (null = the simple way).
var _shot: AiShotPlanner.Shot
var _path: Array[PackedFloat32Array] = []
var _shot_ticks: int = 0
var _searching: bool = false


func _init(p_player_index: int = 0, p_profile: AiProfile = null) -> void:
	player_index = p_player_index
	profile = p_profile if p_profile != null else AiProfile.new()


func reset() -> void:
	_axis = 0.0
	_held_ticks = 0
	_flight = -1
	_shot = null
	_searching = false


## `radius` = this blob's radius now (a giant is bigger); < 0 = the preset's.
func decide(state: SimState, physics: Dictionary, arena: Dictionary, radius: float = -1.0) -> Dictionary:
	var player := state.players[player_index]
	var ball := state.balls[0]
	var blob_radius := radius if radius > 0.0 else float(physics["blob_radius"])
	var ball_radius := float(physics["ball_radius"])
	var step := profile.axis_smooth * DT
	_reach = blob_radius + ball_radius
	_brake_dist = float(physics["move_speed"]) ** 2 / (2.0 * maxf(float(physics["ground_decel"]), 1.0))
	if state.phase == VolleySim.Phase.EVENT_PICK:
		_axis = 0.0
		return _pick_event(state)
	if ball.frozen and state.phase != VolleySim.Phase.SERVE:
		_axis = move_toward(_axis, 0.0, step)
		_flight = -1
		_shot = null
		_searching = false
		return {"x": roundi(_axis * 100.0), "j": 0, "a": 0}

	var zone := state.zones[player.team]
	var zone_min := zone.x_min
	var zone_max := zone.x_max
	# Net side = the zone edge closer to the court center; `away` turns x into u.
	var net_x := zone_min if absf(zone_min) < absf(zone_max) else zone_max
	var away := 1.0 if (zone_min + zone_max) * 0.5 >= net_x else -1.0
	var depth := zone_max - zone_min
	var player_u := (player.x - net_x) * away
	var ball_u := (ball.x - net_x) * away
	var action := 1 if _use_pickup(state, player, ball_u) else 0

	if _shot != null and ball.stick > 0 and ball.stick_player == player_index:
		# Follow through: the ball leaves with the speed the blob has when it comes unstuck.
		_shot_ticks += 1
		return _play_shot(player_u, away, player.y <= blob_radius + 0.001, action, true)
	_watch_flight(state)
	if _lapse_ticks > 0:
		_lapse_ticks -= 1
		_axis = move_toward(_axis, 0.0, step)
		return {"x": roundi(_axis * 100.0), "j": 0, "a": action}

	var noticed := _react_ticks <= 0
	_react_ticks -= 1
	if noticed:
		var meet_y := 2.0 * blob_radius + ball_radius * 0.5
		var landing_x := ball.x if ball.frozen else predict_x(ball, physics, float(arena["half_width"]), meet_y, profile.predict_ticks, float(arena["ceiling"]))
		_landing_u = (landing_x - net_x) * away
		if _attack and not ball.frozen:
			_plan_shot(state, physics, arena, blob_radius, net_x, away, depth, player_u)

	var on_floor := player.y <= blob_radius + 0.001
	if _shot != null:
		return _play_shot(player_u, away, on_floor, action)

	var target_u := depth * profile.home_fraction
	if _landing_u > 0.0:
		target_u = _landing_u + (profile.aim_behind + _aim_off) * _reach
	target_u = clampf(target_u, blob_radius + profile.net_margin * _reach, depth - blob_radius)
	_axis = move_toward(_axis, _steer_axis(target_u - player_u) * away, step)

	var near_x := absf(ball.x - player.x) < profile.jump_range_x * _reach
	var descending := ball.vy < 0.0
	var seen_y := ball.y + _jump_off * _reach
	var stand_y := blob_radius + _reach
	var in_reach := seen_y > stand_y * profile.jump_height_min \
		and seen_y < stand_y + float(physics["jump_height"]) * profile.jump_height_max
	var jump := noticed and ball_u > 0.0 and near_x and descending and in_reach and on_floor and not ball.frozen
	if jump:
		var path := predict_path(ball, physics, float(arena["half_width"]), float(arena["ceiling"]), net_x, away, JUMP_LOOK_TICKS)
		for point in path:
			point[1] += _jump_off * _reach # as this bot sees it
		jump = _planner.jump_meets(path, physics, blob_radius, player_u)
	# Keep holding while rising: the held rise (`jump_speed_up_time`) gives the full jump.
	var rising := not on_floor and player.vy > 0.0
	return {"x": roundi(_axis * 100.0), "j": 1 if jump or rising else 0, "a": action}


## A new flight (serve or touch): rolls the bot's reaction and mistakes for it.
func _watch_flight(state: SimState) -> void:
	if state.touch_serial == _flight:
		return
	var first := _flight < 0
	_flight = state.touch_serial
	_shot = null
	_searching = false
	_random.seed = hash([state.rng, state.touch_serial, state.point_serial, player_index])
	var others := not first and state.touch_player != player_index
	_react_ticks = roundi(profile.reaction_time / DT) if others else 0
	_lapse_ticks = 0
	if others and _random.randf() < profile.lapse_chance:
		_lapse_ticks = roundi(profile.lapse_time / DT)
	# A serve hangs still and drops straight down: easier to judge than a flying ball.
	var error := profile.serve_error_share if state.touch_team < 0 else 1.0
	_aim_off = _random.randf_range(-profile.aim_error, profile.aim_error) * error
	_jump_off = _random.randf_range(-profile.jump_error, profile.jump_error) * error
	_attack = _random.randf() < profile.attack_chance


## Keeps the current plan while the ball flies as planned, else looks for a new one (a few tries
## per tick; the bot moves the simple way meanwhile).
func _plan_shot(state: SimState, physics: Dictionary, arena: Dictionary, blob_radius: float, net_x: float, away: float,
		depth: float, player_u: float) -> void:
	var ball := state.balls[0]
	_shot_ticks += 1
	if _shot != null or _searching:
		if _shot_ticks >= _path.size() or (_shot != null and _shot_ticks > _shot.contact_tick + 4):
			_give_up() # missed
			return
		var planned := _path[_shot_ticks]
		var drift := maxf(absf(planned[0] - (ball.x - net_x) * away), absf(planned[1] - ball.y))
		if drift > PLAN_DRIFT and ball.stick == 0:
			_shot = null
			_searching = false
	if _shot != null or ball.stick > 0:
		return
	if not _searching:
		var player := state.players[player_index]
		if _landing_u <= 0.0 or player.y > blob_radius + 0.001:
			return # not our ball / still in the air: plans start from the floor
		var opponents := PackedFloat32Array()
		for other in state.players:
			if other.team != player.team and not other.out:
				opponents.append((other.x - net_x) * away)
		if opponents.is_empty():
			return
		_path = predict_path(ball, physics, float(arena["half_width"]), float(arena["ceiling"]), net_x, away)
		_planner.begin(_path, physics, float(arena["ceiling"]), state.nets[0].top, depth, blob_radius, player.hit_count,
			opponents, profile.shot_variety, _random, profile.max_axis, profile.shot_safety)
		_searching = true
		_shot_ticks = 0
	if not _planner.advance(profile.plan_tries, player_u):
		return
	_searching = false
	_shot = _planner.best
	if _shot == null:
		_give_up()
	else:
		_shot.wait_u = clampf(_shot.wait_u + _aim_off * _reach, blob_radius, depth - blob_radius)


## No planned shot for this flight: the simple way.
func _give_up() -> void:
	_shot = null
	_searching = false
	_attack = false


func _play_shot(player_u: float, away: float, on_floor: bool, action: int, hitting: bool = false) -> Dictionary:
	if _shot.run_from >= 0 and _shot_ticks >= _shot.run_from:
		_axis = -away * profile.max_axis
	else:
		_axis = _steer_axis((_shot.wait_u - player_u) * 2.0) * away
	var jump := _shot.jump_from >= 0 and _shot_ticks >= _shot.jump_from + roundi(_jump_off * 6.0)
	jump = jump and (hitting or _shot_ticks <= _shot.contact_tick + 1 or not on_floor)
	return {"x": roundi(_axis * 100.0), "j": 1 if jump else 0, "a": action}


## Event pick input: nothing until `event_pick_delay`, then a random offer, applied at once.
## The pick is a plain input, so reading the sim's rng word here changes nothing in the match.
func _pick_event(state: SimState) -> Dictionary:
	var input := {"x": 0, "j": 0, "a": 0}
	if state.pick_player != player_index or state.pick_offers.is_empty() \
			or float(state.phase_ticks) * DT < profile.event_pick_delay:
		return input
	input["e"] = 1 + state.rng % state.pick_offers.size()
	input["c"] = 1
	return input


func _use_pickup(state: SimState, player: SimPlayer, ball_u: float) -> bool:
	if player.slot < 0 or player.out:
		_held_ticks = 0
		return false
	_held_ticks += 1
	return state.phase == VolleySim.Phase.PLAY and ball_u > 0.0 \
		and float(_held_ticks) * DT >= profile.pickup_use_delay


## The ball's flight from now to the floor, one [u, y, speed u, speed y] per tick (0 = now): the
## same rules as `predict_x`.
static func predict_path(ball: SimBall, physics: Dictionary, half_width: float, ceiling: float, net_x: float, away: float, max_ticks: int = 300) -> Array[PackedFloat32Array]:
	var path: Array[PackedFloat32Array] = []
	var x := ball.x
	var y := ball.y
	var vx := ball.vx
	var vy := ball.vy
	var gravity := float(physics["ball_gravity"])
	var damp := maxf(0.0, 1.0 - float(physics["ball_damp"]) * DT)
	var bounce := float(physics["ball_bounce"])
	var slide := 1.0 - float(physics["ball_grip"])
	var radius := float(physics["ball_radius"])
	var limit := half_width - radius
	for _i in max_ticks:
		path.append(PackedFloat32Array([(x - net_x) * away, y, vx * away, vy]))
		if y <= radius:
			break
		vy = (vy - gravity * DT) * damp
		vx *= damp
		x += vx * DT
		y += vy * DT
		if absf(x) > limit:
			var side := signf(x)
			x = limit * side
			vx = -absf(vx) * bounce * side
			vy *= slide
		if y > ceiling - radius and vy > 0.0:
			y = ceiling - radius
			vy = -vy * bounce
	return path


## Where the ball will be (x) when it falls to `target_y`: same gravity, damping, wall
## (soft, gripping) and `ceiling` bounces as the sim, ignoring nets, players and the short stick on a touch.
## Gives up after `max_ticks`.
static func predict_x(ball: SimBall, physics: Dictionary, half_width: float, target_y: float, max_ticks: int = 300, ceiling: float = INF) -> float:
	var x := ball.x
	var y := ball.y
	var vx := ball.vx
	var vy := ball.vy
	var gravity := float(physics["ball_gravity"])
	var damp := maxf(0.0, 1.0 - float(physics["ball_damp"]) * DT)
	var bounce := float(physics["ball_bounce"])
	var slide := 1.0 - float(physics["ball_grip"])
	var limit := half_width - float(physics["ball_radius"])
	var top := ceiling - float(physics["ball_radius"])
	for _i in max_ticks:
		if vy < 0.0 and y <= target_y:
			return x
		vy -= gravity * DT
		vx *= damp
		vy *= damp
		x += vx * DT
		y += vy * DT
		if y > top and vy > 0.0:
			y = top
			vy = -vy * bounce
		if x > limit:
			x = limit
			vx = -absf(vx) * bounce
			vy *= slide
		elif x < -limit:
			x = -limit
			vx = absf(vx) * bounce
			vy *= slide
	return x


func _steer_axis(du: float) -> float:
	var distance := absf(du)
	var stop := profile.stop_dist * _reach
	if distance <= stop:
		return 0.0
	# Proportional: closer → slower, far → full speed. Smoothstep softens the ramp.
	var t := clampf((distance - stop) / (maxf(profile.full_speed_dist * _reach, 2.0 * _brake_dist) - stop), 0.0, 1.0)
	t = t * t * (3.0 - 2.0 * t)
	return signf(du) * t * profile.max_axis
