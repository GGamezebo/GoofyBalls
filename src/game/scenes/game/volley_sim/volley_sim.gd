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
## Input per player: {"x": -100..100, "j": 0|1, "a": 0|1} and, for the event pick,
## "e": 0 (none) | 1..n (offer), "c": 0|1 (apply the picked offer); a missing key = 0.

## Values are stored in snapshots: append new phases, never reorder.
enum Phase { SERVE, PLAY, POINT, MATCH_END, EVENT_PICK }
enum Reason { NONE, FLOOR, TOUCHES }

const TICK_RATE := 60
const DT := 1.0 / 60.0
## Config sections `param()` looks a number up in, in this order (their keys never overlap).
const PARAM_SECTIONS: Array[String] = ["physics", "arena", "rules"]

## Static per match: physics, arena, rules, team sizes (see MatchSetup.to_sim_config()).
var cfg: Dictionary = {}
var state := SimState.new()
## Buffs, world objects and their directors (`buffs/`).
var buffs := BuffSystem.new()
## Jelly physics on (`soft_body` with `soft_points` > 0): players step through
## `_step_soft_player` and the ball meets their outline. Off = none of the soft code runs.
var soft_body := false
## Soft body ring directions (unit x / y per point, counter-clockwise from +x), empty while it is
## off. Built from the config, never stored in the state.
var ring_xs := PackedFloat64Array()
var ring_ys := PackedFloat64Array()

var _fsm: FSM
## Inputs of the tick being stepped (phases read them through `input`).
var _inputs: Array = []
## Ring points the soft body was set up for (0 = off, -1 = not set up yet).
var _ring_wanted := -1


static func neutral_input() -> Dictionary:
	return {"x": 0, "j": 0, "a": 0}


## `catalog` = every buff of the game (static per build); null = none.
func reset(config: Dictionary, catalog: BuffCatalog = null) -> void:
	cfg = config.duplicate(true)
	state = SimState.new() # no buffs of the last match while the new one is built
	buffs.setup(self, catalog if catalog != null else BuffCatalog.new())
	var team_sizes: Array = cfg["team_sizes"]
	var teams := team_sizes.size()
	var half_width := param("half_width")
	var zone_width := 2.0 * half_width / float(teams)

	var zones: Array[SimZone] = []
	var nets: Array[SimNet] = []
	for team in teams:
		var x_min := -half_width + zone_width * float(team)
		zones.append(SimZone.create(team, x_min, x_min + zone_width))
		if team > 0:
			nets.append(SimNet.create(x_min, param("net_half_width"), param("net_height")))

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
	state.serving_team = next_random() % teams
	_ring_wanted = -1
	_sync_soft_body()
	_build_phases() # enters SERVE
	buffs.on_match_start()


## Plain-Dictionary snapshot for rollback (SyncManager stores and hashes it) and save files.
func save_state() -> Dictionary:
	return state.to_dict()


func load_state(saved: Dictionary) -> void:
	state = SimState.from_dict(saved)
	buffs.mark_dirty()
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
	_inputs = inputs
	# The state may come from `load_state` (rollback) or be edited directly: follow it.
	if _fsm.get_current_state_id() != state.phase:
		_fsm.restore_state(state.phase)
	var phase := _fsm.get_current_state() as SimPhase
	if phase.freezes_world():
		phase.tick()
		return
	_sync_soft_body()
	buffs.update_geometry()
	for i in state.players.size():
		if state.players[i].out:
			continue
		var input := _input(inputs, i)
		if soft_body:
			_step_soft_player(state.players[i], input)
		else:
			_step_player(state.players[i], input)
		_step_surroundings(state.players[i])
	for i in state.players.size():
		var player := state.players[i]
		var held := int(_input(inputs, i).get("a", 0)) != 0
		var pressed := held and not player.action_held
		player.action_held = held
		if pressed and not player.out and state.phase == Phase.PLAY:
			buffs.on_action(i)
	buffs.tick_hazards()
	(_fsm.get_current_state() as SimPhase).tick()
	buffs.tick_buffs()
	buffs.age_hazards()
	buffs.tick_systems()


## Any number of the match config (physics, arena or rules) for `target` (a `SimPlayer`,
## `SimBall` or `SimNet`; null = not about one body): the preset value with the active buffs' modifiers.
func param(name: String, target: RefCounted = null) -> float:
	return buffs.param(name, target)


## Whole-number knob (ticks, counts) through `param`.
func param_i(name: String, target: RefCounted = null) -> int:
	return roundi(param(name, target))


## On / off knob through `param` (0 = off).
func param_b(name: String, target: RefCounted = null) -> bool:
	return param(name, target) != 0.0


## The preset value of `name`, without buffs.
func base_param(name: String) -> float:
	for section in PARAM_SECTIONS:
		var values: Dictionary = cfg[section]
		if values.has(name):
			return float(values[name])
	push_error("VolleySim: unknown param %s" % name)
	return 0.0


## A time knob in seconds as whole ticks (the same on every device).
func _ticks(name: String, target: RefCounted = null) -> int:
	return roundi(param(name, target) * TICK_RATE)


## Counts a touch of player `player_index` for its team (and marks the team in `rally_teams`);
## one too many ends the rally (TOUCHES).
## Returns true when it did.
func register_touch(player_index: int) -> bool:
	var team := state.players[player_index].team
	state.rally_teams |= 1 << team
	if team != state.touch_team:
		state.touch_team = team
		state.touch_count = 1
	else:
		state.touch_count += 1
	if state.touch_count > param_i("max_touches"):
		lose_rally(team, Reason.TOUCHES)
		return true
	return false


## Ends the rally now: `losing_team` gives the point away (only while it is being played).
func lose_rally(losing_team: int, reason: Reason) -> void:
	if state.phase != Phase.PLAY:
		return
	(_fsm.get_current_state() as SimPhase).add_event(SimPhaseEvents.RALLY_LOST, {"losing_team": losing_team, "reason": reason})


## Input of player `i` on the tick being stepped (empty = neutral).
func input(i: int) -> Dictionary:
	return _input(_inputs, i)


func _input(inputs: Array, i: int) -> Dictionary:
	return inputs[i] if i < inputs.size() and inputs[i] is Dictionary else {}


func is_on_floor(player_index: int) -> bool:
	return _on_floor(state.players[player_index])


func _on_floor(player: SimPlayer) -> bool:
	return player.y <= param("blob_radius", player) + 0.001


## Horizontal limits [lo, hi] for the center of player `player_index` inside its team zone
## (walls and nets).
func player_limits(player_index: int) -> Array:
	return _limits(state.players[player_index])


func _limits(player: SimPlayer) -> Array:
	var radius := param("blob_radius", player)
	var zone := state.zones[player.team]
	var half_width := param("half_width")
	var net_gap := param("net_half_width") + radius + param("net_clearance")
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
	var radius := param("blob_radius", player)
	var axis := clampf(float(int(input.get("x", 0))) / 100.0, -1.0, 1.0)
	var jump_held := int(input.get("j", 0)) != 0
	var jump_pressed := jump_held and not player.jump_held
	player.jump_held = jump_held
	var jump_request := jump_pressed or player.jump_buffer > 0
	var on_floor := _on_floor(player)
	_step_run(player, axis, on_floor, jump_held)

	var jumped := _try_wall_jump(player, axis, on_floor, jump_request)
	if not jumped and on_floor and (jump_held or jump_request):
		player.vy = jump_velocity(player)
		player.jump_hold = _ticks("jump_speed_up_time", player)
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
	var top := param("ceiling") - radius # low gravity (moon) never throws a blob out of the arena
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
		var land := fall_speed * param("soft_land_per_mps", player)
		SimSoftBody.kick(self, player, 0.0, -1.0, land, param("soft_land_bulge", player))
		SimSoftBody.kick(self, player, 0.0, 1.0, land * param("soft_land_top_share", player), 0.0)
	if player.cling != 0 and was_cling == 0:
		SimSoftBody.kick(self, player, float(player.cling), 0.0, param("soft_cling_kick", player), param("soft_cling_bulge", player))
	SimSoftBody.step(self, player, on_floor)


## Soft body on / off and its ring size follow `soft_body` / `soft_points` (also when tuned
## mid-match); a no-op while they stay the same.
func _sync_soft_body() -> void:
	var wanted := param_i("soft_points") if param_b("soft_body") else 0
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
	if param_b("snap_move", player) and on_floor:
		player.vx = axis * param("move_speed", player)
	elif on_floor:
		player.vx = _run_step(player, player.vx, axis * param("move_speed", player),
			param("ground_accel", player), param("ground_decel", player), param("ground_friction", player))
	else:
		var at_top := (player.peak_hold > 0 and jump_held) or _in_jump_hang(player, player.vy)
		var steer := param("jump_hang_accel_mult", player) if at_top else 1.0
		player.vx = _run_step(player, player.vx, axis * param("air_max_speed", player),
			param("air_accel", player) * steer, param("air_decel", player) * steer, param("air_friction", player) * steer)
		var side := float(player.cling)
		if side != 0.0 and axis * side > param("wall_stick_axis", player) and player.vx * side < 0.0:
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
	player.vy = param("wall_jump_force_base_y", player)
	player.vx = -float(wall_side) * param("wall_jump_force_base_x", player) + axis * param("wall_jump_force_x", player)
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
	if player.wall_phase == SimPlayer.WallPhase.DECEL and param("wall_decel", player) <= 0.0:
		player.wall_phase = SimPlayer.WallPhase.SLIDE # turned off mid-touch (live tuning, buffs)
	if player.wall_phase == SimPlayer.WallPhase.DECEL:
		player.vy = move_toward(player.vy, 0.0, param("wall_decel", player) * DT)
		if player.vy == 0.0:
			player.wall_timer = _ticks("wall_hang_time", player) - 1 # this tick is the first one stopped
			player.wall_phase = SimPlayer.WallPhase.HANG if player.wall_timer > 0 else SimPlayer.WallPhase.SLIDE
		return
	if player.wall_phase == SimPlayer.WallPhase.HANG:
		player.vy = 0.0
		player.wall_timer -= 1
		if player.wall_timer <= 0:
			player.wall_phase = SimPlayer.WallPhase.SLIDE
		return
	var accel := param("wall_accel", player)
	if accel > 0.0 and player.vy <= 0.0:
		player.vy = maxf(player.vy - accel * DT, -param("wall_slide_max_speed", player))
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
	player.vy = maxf(player.vy - _blob_gravity(player, player.vy) * DT, -param("fall_speed_max", player))
	var peak := _ticks("jump_peak_time", player)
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
		player.vy = jump_velocity(player)
		return true
	player.jump_hold = 0
	player.vy = minf(player.vy, param("jump_velocity_initial", player))
	return false


## Floor jump speed (m/s) that reaches `jump_height`: solves for v
## height = v × held rise + rise from v under `gravity`, the soft hang (`jump_hang_*`) included.
## Ticked gravity (speed first, then position) rises v × DT / 2 less than the continuous arc, so the
## held rise counts half a tick less; the ticked jump tops out within a few cm of `jump_height`.
func jump_velocity(player: SimPlayer = null) -> float:
	var height := param("jump_height", player)
	var gravity := param("gravity", player)
	if height <= 0.0 or gravity <= 0.0:
		return 0.0
	var hold := (float(_ticks("jump_speed_up_time", player)) - 0.5) / float(TICK_RATE)
	var hang := param("jump_hang_speed_threshold", player)
	var hang_gravity := gravity * param("jump_hang_gravity_mult", player)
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
		player.jump_buffer = _ticks("jump_buffer_time", player)
	elif player.jump_buffer > 0:
		player.jump_buffer -= 1


## Keeps the blob inside its team zone; returns the side it is pressed against (-1 / 1, 0 = none).
func _clamp_to_zone(player: SimPlayer) -> int:
	var limits := _limits(player)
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
	var radius := param("blob_radius", player)
	var half_width := param("half_width")
	var outer := absf(player.x + float(wall) * radius) >= half_width - 0.001
	var cling := 0
	if wall != 0 and outer and axis * float(wall) > param("wall_stick_axis", player) and not _on_floor(player):
		cling = wall
		if player.cling == 0:
			player.wall_phase = SimPlayer.WallPhase.DECEL if param("wall_decel", player) > 0.0 else SimPlayer.WallPhase.SLIDE
			player.peak_hold = 0
		if player.wall_phase == SimPlayer.WallPhase.SLIDE:
			player.vy = maxf(player.vy, -param("wall_slide_max_speed", player))
	player.cling = cling
	if cling != 0:
		player.wall_grace = _ticks("wall_jump_grace_time", player)
		player.wall_grace_side = cling
	elif _on_floor(player):
		player.wall_grace = 0 # landed: no wall jump off the floor


## Horizontal speed one tick closer to `target` (m/s): speeding up along the stick uses `accel`,
## pushing against the motion `decel`, a released stick `friction` (all m/s²). With
## `friction_always` the friction also brakes first while the stick is held.
func _run_step(player: SimPlayer, vx: float, target: float, accel: float, decel: float, friction: float) -> float:
	if absf(target) <= 0.01:
		return move_toward(vx, 0.0, friction * DT)
	if param_b("friction_always", player):
		vx = move_toward(vx, 0.0, friction * DT)
	var rate := decel if target * vx < 0.0 else accel
	return move_toward(vx, target, rate * DT)


## Airborne near the top of the arc (`jump_hang_speed_threshold` both ways), held or not, as in the
## designer's code.
func _in_jump_hang(player: SimPlayer, vy: float) -> bool:
	return absf(vy) < param("jump_hang_speed_threshold", player)


## Rally themes: a tilted court pulls sideways (`gravity_tilt`), water slows a blob down
## (`water_*`). Both are 0 / dry by default and change nothing then.
func _step_surroundings(player: SimPlayer) -> void:
	var tilt := param("gravity_tilt", player)
	if tilt != 0.0 and player.cling == 0:
		player.vx += param("gravity", player) * tilt * DT
	if player.y < param("water_level"):
		var keep := maxf(0.0, 1.0 - param("water_drag", player) * DT)
		var cap := param("water_max_speed", player)
		player.vx = clampf(player.vx * keep, -cap, cap)
		player.vy *= keep


## Blob gravity this tick: soft hang near the top, `fall_gravity_mult` while falling. Jump height
## comes from `jump_height`; how long the jump is held (`jump_speed_up_time`) sets tap vs full.
func _blob_gravity(player: SimPlayer, vy: float) -> float:
	var gravity := param("gravity", player)
	if _in_jump_hang(player, vy):
		return gravity * param("jump_hang_gravity_mult", player)
	if vy < 0.0:
		return gravity * param("fall_gravity_mult", player)
	return gravity


# --- phases ----------------------------------------------------------------------------
# SERVE → (serve delay) → PLAY → (floor / too many touches) → POINT → NEXT_SERVE | MATCH_END |
# EVENT_PICK (the world stands still) → SERVE.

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
			{"src": Phase.POINT, "dst": Phase.EVENT_PICK, "event": SimPhaseEvents.PICK_EVENT},
			{"src": Phase.EVENT_PICK, "dst": Phase.SERVE, "event": SimPhaseEvents.PICK_DONE},
		],
		"states": [ServePhase.new(self), PlayPhase.new(self), PointPhase.new(self), MatchEndPhase.new(self),
			EventPickPhase.new(self)],
		"final": Phase.MATCH_END,
	})


# --- helpers ---------------------------------------------------------------------------

## xorshift32 on the int stored in the state (the only randomness of the match).
func next_random() -> int:
	var x := state.rng
	x ^= (x << 13) & 0xFFFFFFFF
	x ^= x >> 17
	x ^= (x << 5) & 0xFFFFFFFF
	x &= 0xFFFFFFFF
	state.rng = x
	return x
