class_name VolleySim
extends RefCounted

## Deterministic volleyball simulation (rollback-safe). The only gameplay truth.
## - State = typed `SimState` (players, balls, zones, nets); ticks at 60 Hz, no nodes or engine
##   physics. Save / load / hash go through its plain-Dictionary snapshot (`to_dict`).
## - Floats use only + - * / and sqrt; randomness = xorshift int stored in the state.
## - N teams × N players: the court is split into one zone per team, nets between neighbours.
## - Never emits signals or FX: views read `state` and edge-detect the `*_serial` counters.
## - Match phases = FSM (`core/lib/fsm`) of `SimPhase` states in `phases/`; `state.phase` stays
##   the truth and the FSM is re-synced from it every tick (rollback / save-load safe).
## Input per player: {"x": -100..100, "j": 0|1, "a": 0|1}.

enum Phase { SERVE, PLAY, POINT, MATCH_END }
enum Reason { NONE, FLOOR, TOUCHES }

const TICK_RATE := 60
const DT := 1.0 / 60.0

## Static per match: physics, arena, rules, team sizes (see MatchSetup.to_sim_config()).
var cfg: Dictionary = {}
var state := SimState.new()
## Jelly physics on (`soft_body` with `soft_points` > 0): players step through
## `_step_soft_player` and the ball meets their outline. Off = none of the soft code runs.
var soft_body := false
## Soft body ring directions (unit x / y per point, counter-clockwise from +x), empty while it is
## off. Built from the config, never stored in the state.
var ring_xs := PackedFloat64Array()
var ring_ys := PackedFloat64Array()

var _fsm: FSM
## Ring points the soft body was set up for (0 = off, -1 = not set up yet).
var _ring_wanted := -1


static func neutral_input() -> Dictionary:
	return {"x": 0, "j": 0, "a": 0}


func reset(config: Dictionary) -> void:
	cfg = config.duplicate(true)
	var arena: Dictionary = cfg["arena"]
	var team_sizes: Array = cfg["team_sizes"]
	var teams := team_sizes.size()
	var half_width := float(arena["half_width"])
	var zone_width := 2.0 * half_width / float(teams)

	var zones: Array[SimZone] = []
	var nets: Array[SimNet] = []
	for team in teams:
		var x_min := -half_width + zone_width * float(team)
		zones.append(SimZone.create(team, x_min, x_min + zone_width))
		if team > 0:
			nets.append(SimNet.create(x_min, float(arena["net_half_width"]), float(arena["net_height"])))

	var players: Array[SimPlayer] = []
	for team in teams:
		for _k in int(team_sizes[team]):
			players.append(SimPlayer.create(team, param("blob_radius")))

	var scores: Array[int] = []
	for _team in teams:
		scores.append(0)

	var rng := int(cfg["seed"]) & 0xFFFFFFFF
	if rng == 0:
		rng = 0x9E3779B9
	state = SimState.create(rng, scores, zones, nets, players)
	state.serving_team = _next_random() % teams
	_ring_wanted = -1
	_sync_soft_body()
	_build_phases() # enters SERVE


## Plain-Dictionary snapshot for rollback (SyncManager stores and hashes it) and save files.
func save_state() -> Dictionary:
	return state.to_dict()


func load_state(saved: Dictionary) -> void:
	state = SimState.from_dict(saved)
	if soft_body: # a snapshot from before jelly was switched on has no rings yet
		for player in state.players:
			SimSoftBody.ensure(player, ring_xs.size())


func state_hash() -> int:
	return state.to_dict().hash()


func team_count() -> int:
	return (cfg["team_sizes"] as Array).size()


func player_count() -> int:
	return state.players.size()


func is_match_over() -> bool:
	return state.phase == Phase.MATCH_END


## One tick. `inputs[i]` belongs to player i (MatchSetup slot order); missing = neutral.
func step(inputs: Array) -> void:
	state.tick += 1
	_sync_soft_body()
	for i in state.players.size():
		var input: Dictionary = inputs[i] if i < inputs.size() and inputs[i] is Dictionary else {}
		if soft_body:
			_step_soft_player(state.players[i], input)
		else:
			_step_player(state.players[i], input)

	# The state may come from `load_state` (rollback) or be edited directly: follow it.
	if _fsm.get_current_state_id() != state.phase:
		_fsm.restore_state(state.phase)
	(_fsm.get_current_state() as SimPhase).tick()


## Physics value for `target` (a player or the ball). Iteration 1: the preset value; buffs will
## stack modifiers on top here (preset ⊕ modifiers) without touching the callers.
func param(name: String, _target: RefCounted = null) -> float:
	return float(cfg["physics"][name])


## A time knob in seconds as whole ticks (the same on every device).
func _ticks(name: String) -> int:
	return roundi(param(name) * TICK_RATE)


func is_on_floor(player_index: int) -> bool:
	return _on_floor(state.players[player_index])


func _on_floor(player: SimPlayer) -> bool:
	return player.y <= param("blob_radius") + 0.001


## Horizontal limits [lo, hi] for a player center inside its team zone (walls and nets).
func player_limits(team: int) -> Array:
	var arena: Dictionary = cfg["arena"]
	var radius := param("blob_radius")
	var zone := state.zones[team]
	var half_width := float(arena["half_width"])
	var net_gap := float(arena["net_half_width"]) + radius + float(arena["net_clearance"])
	var lo := zone.x_min + (radius if zone.x_min <= -half_width + 0.0001 else net_gap)
	var hi := zone.x_max - (radius if zone.x_max >= half_width - 0.0001 else net_gap)
	return [lo, hi]


func zone_of(x: float) -> int:
	for zone in state.zones:
		if x < zone.x_max:
			return zone.team
	return (state.zones.back() as SimZone).team


# --- players ----------------------------------------------------------------------------
# Tar blobs (Gish feel): a little inertia on the floor, short hop when the jump is released
# early, a float at the top while it is held, and they stick to the outer arena walls (slow
# slide + wall jump, still allowed a little after letting go). Nets never stick. A jump pressed
# a little before touching the floor or a wall is kept (`jump_buffer_time`).

func _step_player(player: SimPlayer, input: Dictionary) -> void:
	var radius := param("blob_radius")
	var axis := clampf(float(int(input.get("x", 0))) / 100.0, -1.0, 1.0)
	var jump_held := int(input.get("j", 0)) != 0
	var jump_pressed := jump_held and not player.jump_held
	player.jump_held = jump_held
	var jump_request := jump_pressed or player.jump_buffer > 0
	var on_floor := _on_floor(player)
	_step_run(player, axis, on_floor, jump_held)

	var jumped := _try_wall_jump(player, axis, on_floor, jump_request)
	if not jumped and on_floor and (jump_held or jump_request):
		player.vy = jump_velocity()
		player.jump_hold = _ticks("jump_speed_up_time")
		player.peak_hold = 0
		on_floor = false
		jumped = true
	_update_jump_buffer(player, jump_pressed, jumped)
	if player.cling != 0:
		_step_wall_vertical(player, jump_held)
	elif not on_floor:
		_step_air_vertical(player, jump_held)

	player.x = player.x + player.vx * DT
	player.y = player.y + player.vy * DT
	if player.y <= radius:
		player.y = radius
		if player.vy < 0.0:
			player.vy = 0.0
	var top := float(cfg["arena"]["ceiling"]) - radius
	if player.y >= top: # head against the ceiling: stops rising, the held rise ends
		player.y = top
		if player.vy > 0.0:
			player.vy = 0.0
		player.jump_hold = 0
	_update_wall_contact(player, axis, _clamp_to_zone(player))


## Jelly physics: the usual blob step, then a splat on landing (from the fall speed it had) and
## on sticking to a wall, and one spring tick of the ring toward its rest shape.
func _step_soft_player(player: SimPlayer, input: Dictionary) -> void:
	var was_on_floor := _on_floor(player)
	var was_cling := player.cling
	var fall_speed := maxf(-player.vy, 0.0)
	_step_player(player, input)
	var on_floor := _on_floor(player)
	if on_floor and not was_on_floor:
		var land := fall_speed * param("soft_land_per_mps")
		SimSoftBody.kick(self, player, 0.0, -1.0, land, param("soft_land_bulge"))
		SimSoftBody.kick(self, player, 0.0, 1.0, land * param("soft_land_top_share"), 0.0)
	if player.cling != 0 and was_cling == 0:
		SimSoftBody.kick(self, player, float(player.cling), 0.0, param("soft_cling_kick"), param("soft_cling_bulge"))
	SimSoftBody.step(self, player, on_floor)


## Soft body on / off and its ring size follow `soft_body` / `soft_points` (also when tuned
## mid-match); a no-op while they stay the same.
func _sync_soft_body() -> void:
	var physics: Dictionary = cfg["physics"]
	var wanted := int(physics.get("soft_points", 0)) if bool(physics.get("soft_body", false)) else 0
	if wanted == _ring_wanted:
		return
	_ring_wanted = wanted
	var dirs := SimSoftBody.ring_dirs(wanted)
	ring_xs = dirs[0]
	ring_ys = dirs[1]
	soft_body = not ring_xs.is_empty()
	for player in state.players:
		SimSoftBody.ensure(player, ring_xs.size())


## Horizontal speed from the stick: floor or air (steering scaled at the top of the jump). A blob
## stuck to a wall, with the stick still inside `wall_stick_axis`, never drifts off it.
func _step_run(player: SimPlayer, axis: float, on_floor: bool, jump_held: bool) -> void:
	if bool(cfg["physics"]["snap_move"]) and on_floor:
		player.vx = axis * param("move_speed")
	elif on_floor:
		player.vx = _run_step(player.vx, axis * param("move_speed"),
			param("ground_accel"), param("ground_decel"), param("ground_friction"))
	else:
		var at_top := (player.peak_hold > 0 and jump_held) or _in_jump_hang(player.vy)
		var steer := param("jump_hang_accel_mult") if at_top else 1.0
		player.vx = _run_step(player.vx, axis * param("air_max_speed"),
			param("air_accel") * steer, param("air_decel") * steer, param("air_friction") * steer)
		var side := float(player.cling)
		if side != 0.0 and axis * side > param("wall_stick_axis") and player.vx * side < 0.0:
			player.vx = 0.0


## Wall jump off the wall the blob sticks to, or let go of within `wall_jump_grace_time`
## (the grace runs down here). Away from the wall at `wall_jump_force_base_x`, plus the stick times
## `wall_jump_force_x` (pushing away = further); up at `wall_jump_force_base_y`. Returns true when it
## jumped; the blob is off the wall then.
func _try_wall_jump(player: SimPlayer, axis: float, on_floor: bool, jump_request: bool) -> bool:
	var wall_side := player.cling
	if wall_side == 0 and player.wall_grace > 0:
		wall_side = player.wall_grace_side
		player.wall_grace -= 1
	if wall_side == 0 or on_floor or not jump_request:
		return false
	player.vy = param("wall_jump_force_base_y")
	player.vx = -float(wall_side) * param("wall_jump_force_base_x") + axis * param("wall_jump_force_x")
	player.cling = 0
	player.wall_grace = 0
	player.jump_hold = 0
	player.peak_hold = 0
	return true


## Vertical speed while stuck to a wall: brakes to a stop (`wall_decel`), hangs
## (`wall_hang_time`), then slides down speeding up (`wall_accel`, 0 = blob gravity) to
## `wall_slide_max_speed`. With `wall_decel` 0 it slides from the first touch, and a blob still
## rising there slows down by plain gravity.
func _step_wall_vertical(player: SimPlayer, jump_held: bool) -> void:
	if player.jump_hold > 0: # the held rise of a floor jump goes on along the wall; brake after it
		if _step_held_rise(player, jump_held):
			return
	if player.wall_phase == SimPlayer.WallPhase.DECEL and param("wall_decel") <= 0.0:
		player.wall_phase = SimPlayer.WallPhase.SLIDE # turned off mid-touch (live tuning, buffs)
	if player.wall_phase == SimPlayer.WallPhase.DECEL:
		player.vy = move_toward(player.vy, 0.0, param("wall_decel") * DT)
		if player.vy == 0.0:
			player.wall_timer = _ticks("wall_hang_time") - 1 # this tick is the first one stopped
			player.wall_phase = SimPlayer.WallPhase.HANG if player.wall_timer > 0 else SimPlayer.WallPhase.SLIDE
		return
	if player.wall_phase == SimPlayer.WallPhase.HANG:
		player.vy = 0.0
		player.wall_timer -= 1
		if player.wall_timer <= 0:
			player.wall_phase = SimPlayer.WallPhase.SLIDE
		return
	var accel := param("wall_accel")
	if accel > 0.0 and player.vy <= 0.0:
		player.vy = maxf(player.vy - accel * DT, -param("wall_slide_max_speed"))
	else:
		_step_air_vertical(player, jump_held)


## Vertical speed in the air: the held rise at `jump_velocity()` (`jump_speed_up_time`), the apex stop
## (`jump_peak_time`), else gravity. Reaching the top with the jump held starts the apex stop;
## letting go of the jump ends either at once.
func _step_air_vertical(player: SimPlayer, jump_held: bool) -> void:
	if player.jump_hold > 0 and _step_held_rise(player, jump_held):
		return
	if player.peak_hold > 0:
		if jump_held:
			player.peak_hold -= 1
			player.vy = 0.0
			return
		player.peak_hold = 0
	var rising := player.vy > 0.0
	player.vy = maxf(player.vy - _blob_gravity(player.vy) * DT, -param("fall_speed_max"))
	var peak := _ticks("jump_peak_time")
	if rising and player.vy <= 0.0 and jump_held and peak > 0:
		player.vy = 0.0
		player.peak_hold = peak - 1 # this tick is the first one at the top


## One tick of the held rise of a floor jump (`jump_hold > 0`). Held: rises at `jump_velocity()`,
## returns true (no gravity this tick). Let go: the rise ends for good and the upward speed is cut
## to `jump_velocity_initial` (a tap = a short hop, Hollow Knight style), returns false so gravity
## goes on from there.
func _step_held_rise(player: SimPlayer, jump_held: bool) -> bool:
	if jump_held:
		player.jump_hold -= 1
		player.vy = jump_velocity()
		return true
	player.jump_hold = 0
	player.vy = minf(player.vy, param("jump_velocity_initial"))
	return false


## Floor jump speed (m/s) that reaches `jump_height`: solves for v
## height = v × held rise + rise from v under `gravity`, the soft hang (`jump_hang_*`) included.
## Ticked gravity (speed first, then position) rises v × DT / 2 less than the continuous arc, so the
## held rise counts half a tick less; the ticked jump tops out within a few cm of `jump_height`.
func jump_velocity() -> float:
	var height := param("jump_height")
	var gravity := param("gravity")
	if height <= 0.0 or gravity <= 0.0:
		return 0.0
	var hold := (float(_ticks("jump_speed_up_time")) - 0.5) / float(TICK_RATE)
	var hang := param("jump_hang_speed_threshold")
	var hang_gravity := gravity * param("jump_hang_gravity_mult")
	var extra := 0.0 # height the soft hang adds over plain gravity
	if hang > 0.0 and hang_gravity > 0.0:
		# The whole rise inside the soft hang (v <= hang): v² / (2 × hang_gravity) + v × hold = height.
		var low := -hang_gravity * hold + sqrt(hang_gravity * hang_gravity * hold * hold + 2.0 * hang_gravity * height)
		if low <= hang:
			return low
		extra = hang * hang / (2.0 * hang_gravity) - hang * hang / (2.0 * gravity)
	# v² / (2 × gravity) + v × hold + extra = height.
	return -gravity * hold + sqrt(gravity * gravity * hold * hold + 2.0 * gravity * maxf(height - extra, 0.0))


## A press that did not jump is kept `jump_buffer_time`; a jump uses it up.
func _update_jump_buffer(player: SimPlayer, jump_pressed: bool, jumped: bool) -> void:
	if jumped:
		player.jump_buffer = 0
	elif jump_pressed:
		player.jump_buffer = _ticks("jump_buffer_time")
	elif player.jump_buffer > 0:
		player.jump_buffer -= 1


## Keeps the blob inside its team zone; returns the side it is pressed against (-1 / 1, 0 = none).
func _clamp_to_zone(player: SimPlayer) -> int:
	var limits := player_limits(player.team)
	if player.x <= float(limits[0]):
		player.x = float(limits[0])
		if player.vx < 0.0:
			player.vx = 0.0
		return -1
	if player.x >= float(limits[1]):
		player.x = float(limits[1])
		if player.vx > 0.0:
			player.vx = 0.0
		return 1
	return 0


## Stick while airborne at an outer wall (the stick decides, `wall_stick_axis`). A new touch
## starts the wall phases over (no brake and hang with `wall_decel` 0); sliding never goes past
## `wall_slide_max_speed`. The wall-jump grace starts over while stuck and ends on the floor.
func _update_wall_contact(player: SimPlayer, axis: float, wall: int) -> void:
	var radius := param("blob_radius")
	var half_width := float(cfg["arena"]["half_width"])
	var outer := absf(player.x + float(wall) * radius) >= half_width - 0.001
	var cling := 0
	if wall != 0 and outer and axis * float(wall) > param("wall_stick_axis") and not _on_floor(player):
		cling = wall
		if player.cling == 0:
			player.wall_phase = SimPlayer.WallPhase.DECEL if param("wall_decel") > 0.0 else SimPlayer.WallPhase.SLIDE
			player.peak_hold = 0
		if player.wall_phase == SimPlayer.WallPhase.SLIDE:
			player.vy = maxf(player.vy, -param("wall_slide_max_speed"))
	player.cling = cling
	if cling != 0:
		player.wall_grace = _ticks("wall_jump_grace_time")
		player.wall_grace_side = cling
	elif _on_floor(player):
		player.wall_grace = 0 # landed: no wall jump off the floor


## Horizontal speed one tick closer to `target` (m/s): speeding up along the stick uses `accel`,
## pushing against the motion `decel`, a released stick `friction` (all m/s²). With
## `friction_always` the friction also brakes first while the stick is held.
func _run_step(vx: float, target: float, accel: float, decel: float, friction: float) -> float:
	if absf(target) <= 0.01:
		return move_toward(vx, 0.0, friction * DT)
	if bool(cfg["physics"]["friction_always"]):
		vx = move_toward(vx, 0.0, friction * DT)
	var rate := decel if target * vx < 0.0 else accel
	return move_toward(vx, target, rate * DT)


## Airborne near the top of the arc (`jump_hang_speed_threshold` both ways), held or not, as in the
## designer's code.
func _in_jump_hang(vy: float) -> bool:
	return absf(vy) < param("jump_hang_speed_threshold")


## Blob gravity this tick: soft hang near the top, `fall_gravity_mult` while falling. Jump height
## comes from `jump_height`; how long the jump is held (`jump_speed_up_time`) sets tap vs full.
func _blob_gravity(vy: float) -> float:
	var gravity := param("gravity")
	if _in_jump_hang(vy):
		return gravity * param("jump_hang_gravity_mult")
	if vy < 0.0:
		return gravity * param("fall_gravity_mult")
	return gravity


# --- phases ----------------------------------------------------------------------------
# SERVE → (serve delay) → PLAY → (floor / too many touches) → POINT → NEXT_SERVE | MATCH_END.

func _build_phases() -> void:
	if _fsm:
		_fsm.deinit()
	_fsm = FSM.new({
		"initial": {"state": Phase.SERVE},
		"transitions": [
			{"src": Phase.SERVE, "dst": Phase.PLAY, "event": SimPhaseEvents.SERVE_DONE},
			{"src": Phase.PLAY, "dst": Phase.POINT, "event": SimPhaseEvents.RALLY_LOST},
			{"src": Phase.POINT, "dst": Phase.SERVE, "event": SimPhaseEvents.NEXT_SERVE},
			{"src": Phase.POINT, "dst": Phase.MATCH_END, "event": SimPhaseEvents.MATCH_WON},
		],
		"states": [ServePhase.new(self), PlayPhase.new(self), PointPhase.new(self), MatchEndPhase.new(self)],
		"final": Phase.MATCH_END,
	})


# --- helpers ---------------------------------------------------------------------------

## xorshift32 on the int stored in the state.
func _next_random() -> int:
	var x := state.rng
	x ^= (x << 13) & 0xFFFFFFFF
	x ^= x >> 17
	x ^= (x << 5) & 0xFFFFFFFF
	x &= 0xFFFFFFFF
	state.rng = x
	return x
