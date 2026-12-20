class_name AiOpponent
extends RefCounted

## Bot for one player. Reads the sim's typed state (`SimState`, read-only data) and its static
## physics / arena numbers, returns a sim input. Predicts where the ball comes down on our side, stands a bit behind that point
## (away from the net) so the hit goes over, and jumps when the ball is in reach.
## Works for any team zone: positions are mirrored into "net at u = 0, my zone at u > 0" space.
## How it plays (distances, timing, jump window) comes from an AiProfile `.tres`.
## A pickup in the slot is used `pickup_use_delay` after it came, once the ball is on our side;
## the bot never blows itself up. When it picks an event after a goal it takes a random offer
## after `event_pick_delay`.

const DT := 1.0 / 60.0

## Player index in the sim this bot drives.
var player_index: int = 0
var profile: AiProfile
var _axis: float = 0.0
## Ticks the current pickup has been in the slot.
var _held_ticks: int = 0


func _init(p_player_index: int = 0, p_profile: AiProfile = null) -> void:
	player_index = p_player_index
	profile = p_profile if p_profile != null else AiProfile.new()


func reset() -> void:
	_axis = 0.0
	_held_ticks = 0


## `radius` = this blob's radius now (a giant is bigger); < 0 = the preset's.
func decide(state: SimState, physics: Dictionary, arena: Dictionary, radius: float = -1.0) -> Dictionary:
	var player := state.players[player_index]
	var ball := state.balls[0]
	var blob_radius := radius if radius > 0.0 else float(physics["blob_radius"])
	var ball_radius := float(physics["ball_radius"])
	var step := profile.axis_smooth * DT
	if state.phase == VolleySim.Phase.EVENT_PICK:
		_axis = 0.0
		return _pick_event(state)
	if ball.frozen and state.phase != VolleySim.Phase.SERVE:
		_axis = move_toward(_axis, 0.0, step)
		return {"x": roundi(_axis * 100.0), "j": 0, "a": 0}

	var zone := state.zones[player.team]
	var zone_min := zone.x_min
	var zone_max := zone.x_max
	# Net side = the zone edge closer to the court center; `away` turns x into u.
	var net_x := zone_min if absf(zone_min) < absf(zone_max) else zone_max
	var away := 1.0 if (zone_min + zone_max) * 0.5 >= net_x else -1.0
	var depth := zone_max - zone_min

	var meet_y := 2.0 * blob_radius + ball_radius * 0.5
	var landing_x := ball.x if ball.frozen else predict_x(ball, physics, float(arena["half_width"]), meet_y, profile.predict_ticks)
	var landing_u := (landing_x - net_x) * away
	var target_u := depth * profile.home_fraction
	if landing_u > 0.0:
		target_u = landing_u + profile.aim_behind
	target_u = clampf(target_u, blob_radius + profile.net_margin, depth - blob_radius)

	var player_u := (player.x - net_x) * away
	_axis = move_toward(_axis, _steer_axis(target_u - player_u) * away, step)

	var ball_u := (ball.x - net_x) * away
	var near_x := absf(ball.x - player.x) < profile.jump_range_x
	var descending := ball.vy < 0.0
	var in_reach := ball.y > profile.jump_height_min and ball.y < profile.jump_height_max
	var on_floor := player.y <= blob_radius + 0.001
	var jump := ball_u > 0.0 and near_x and descending and in_reach and on_floor and not ball.frozen
	# Keep holding while rising: the held rise (`jump_speed_up_time`) gives the full jump.
	var rising := not on_floor and player.vy > 0.0
	return {"x": roundi(_axis * 100.0), "j": 1 if jump or rising else 0, "a": 1 if _use_pickup(state, player, ball_u) else 0}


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
	return state.phase == VolleySim.Phase.PLAY and ball_u > 0.0 		and float(_held_ticks) * DT >= profile.pickup_use_delay


## Where the ball will be (x) when it falls to `target_y`: same gravity, damping and wall
## bounces (soft, gripping) as the sim, ignoring nets, players and the short stick on a touch.
## Gives up after `max_ticks`.
static func predict_x(ball: SimBall, physics: Dictionary, half_width: float, target_y: float, max_ticks: int = 300) -> float:
	var x := ball.x
	var y := ball.y
	var vx := ball.vx
	var vy := ball.vy
	var gravity := float(physics["ball_gravity"])
	var damp := maxf(0.0, 1.0 - float(physics["ball_damp"]) * DT)
	var bounce := float(physics["ball_bounce"])
	var slide := 1.0 - float(physics["ball_grip"])
	var limit := half_width - float(physics["ball_radius"])
	for _i in max_ticks:
		if vy < 0.0 and y <= target_y:
			return x
		vy -= gravity * DT
		vx *= damp
		vy *= damp
		x += vx * DT
		y += vy * DT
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
	if distance <= profile.stop_dist:
		return 0.0
	# Proportional: closer → slower, far → full speed. Smoothstep softens the ramp.
	var t := clampf((distance - profile.stop_dist) / (profile.full_speed_dist - profile.stop_dist), 0.0, 1.0)
	t = t * t * (3.0 - 2.0 * t)
	return signf(du) * t
