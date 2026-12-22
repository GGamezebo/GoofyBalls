class_name AiShotPlanner
extends RefCounted

## Finds where and when a bot should meet the ball so that the shot lands far from the opponent.
## Tries contact points along the ball's flight × contact angles × standing / jumping × standing /
## running in. Each try is played through with a small copy of the match physics (a round
## or soft, stretching blob,
## `PhysicsPreset` numbers, so it fits any preset): blob and ball up to the touch, the hit, the
## ball's flight. The one the opponent is latest for wins.
## The search is spread over ticks: `begin`, then `advance` every tick until it returns true.
## All in the bot's space: u = metres from the net into its own zone (the opponent is at u < 0).

const DT := 1.0 / 60.0
## Contact angles: how much of the hit goes towards the net (0 = straight up, 1 = flat).
const TILTS: Array[float] = [0.35, 0.65, 0.2, 0.8, 0.5, 0.92]
## Jump contacts are tried every this many ticks of the flight.
const CONTACT_STEP := 3
## Ticks at full speed in the run-in before a running hit.
const RUN_FLAT_TICKS := 6
## A shot must clear the net by this much (reaches).
const NET_SPARE := 0.2
## Spare time (ticks) the bot keeps to get to its spot.
const SPARE_TICKS := 3
## The ball's flight after the hit is played in steps this long (s).
const FLIGHT_STEP := 0.05
const FLIGHT_STEPS := 100

## The chosen shot. The ticks count from `begin`.
class Shot:
	var score: float = -INF
	## Where the ball should come down (u < 0).
	var land_u: float = 0.0
	var contact_tick: int = 0
	## Where to wait for the ball (and to start the run from).
	var wait_u: float = 0.0
	## Tick of the run to the net / of the jump (-1 = none).
	var run_from: int = -1
	var jump_from: int = -1


## Best shot so far (null = none gets over the net).
var best: Shot
## Height and vertical speed of a held jump, per tick.
var _rise_y := PackedFloat32Array()
var _rise_v := PackedFloat32Array()
var _rise_key: Array = []

var _physics: Dictionary
var _path: Array[PackedFloat32Array] = []
var _blob_radius: float
var _ball_radius: float
var _reach: float
var _net_top: float
var _ceiling: float
var _depth: float
## Full speed of this bot and of its opponents.
var _speed: float
var _opponent_speed: float
var _accel: float
var _air_accel: float
var _soft: bool
## Hit speed of the next touch, ticks the ball sticks to the blob.
var _hit: float
var _stick_ticks: int
## Distance lost while speeding up; the run-in: ticks and distance.
var _ramp_loss: float
var _run_ticks: int
var _run_dist: float
## Soft body shape now (`_shape_blob`).
var _axis := Vector2.UP
var _along: float = 1.0
var _across: float = 1.0
var _safety: float
var _variety: float
var _random: RandomNumberGenerator
var _opponents := PackedFloat32Array()
## Next try: angle, tick of the flight, 0 = standing / 1 = running in.
var _tilt_index: int = 0
var _tick: int = 0
## Ticks since `begin` and where the bot is now.
var _elapsed: int = 0
var _player_u: float = 0.0
## Result of the last played flight.
var _land: float = 0.0
var _air_time: float = 0.0


## `path` = the ball's flight, one [u, y, speed u, speed y] per tick (0 = now). `variety` = random
## extra score (m) from `random`, so the bot does not repeat one shot forever.
## `speed_share` = share of the full speed this bot runs at. `safety` = the shot must
## still work when the ball is touched this much (radians) off the planned angle.
func begin(path: Array[PackedFloat32Array], physics: Dictionary, ceiling: float, net_top: float, depth: float, blob_radius: float,
		hit_count: int, opponents: PackedFloat32Array, variety: float, random: RandomNumberGenerator, speed_share: float, safety: float) -> void:
	best = null
	_safety = safety
	_use_physics(physics, blob_radius)
	_path = path
	_ceiling = ceiling
	_net_top = net_top
	_depth = depth
	_opponent_speed = maxf(float(physics["move_speed"]), 0.1)
	_speed = _opponent_speed * speed_share
	_accel = maxf(float(physics["ground_accel"]), 1.0)
	_air_accel = maxf(float(physics["air_accel"]), 1.0)
	_hit = float(physics["hit_speed"]) * (float(physics["hit_push"]) + float(hit_count) * float(physics["hit_push_increase"]))
	_stick_ticks = int(physics["ball_stick_ticks"])
	var ramp := _speed / _accel
	_ramp_loss = _speed * ramp * 0.5
	_run_ticks = ceili(ramp / DT) + RUN_FLAT_TICKS
	_run_dist = _speed * float(_run_ticks) * DT - _ramp_loss
	_opponents = opponents
	_variety = variety
	_random = random
	_tilt_index = 0
	_tick = -1
	_elapsed = 0


## True = a held straight-up jump started now meets the ball from below. `path` as in `begin`,
## `player_u` = where the bot is.
func jump_meets(path: Array[PackedFloat32Array], physics: Dictionary, blob_radius: float, player_u: float) -> bool:
	_use_physics(physics, blob_radius)
	for now in range(1, mini(path.size(), _rise_y.size())):
		if _soft:
			_shape_blob(Vector2(0.0, _rise_v[now - 1]), false)
		var offset := Vector2(path[now][0] - player_u, path[now][1] - _blob_radius - _rise_y[now - 1])
		if _touches(offset):
			return _normal(offset).y > float(physics["hit_loft_min"])
	return false


## Up to `tries` more tries; `player_u` = where the bot is now. True = searched everything.
func advance(tries: int, player_u: float) -> bool:
	_player_u = player_u
	for _i in tries:
		if _tilt_index >= TILTS.size():
			return true
		var tilt := TILTS[_tilt_index]
		var up := sqrt(1.0 - tilt * tilt)
		if _tick < 0:
			_try_standing(tilt, up)
			_tick = _elapsed + SPARE_TICKS
		elif _tick >= _path.size():
			_tick = -1
			_tilt_index += 1
		else:
			_try_jump(_tick, tilt, up)
			_tick += CONTACT_STEP
	_elapsed += 1
	return false


func _use_physics(physics: Dictionary, blob_radius: float) -> void:
	_physics = physics
	_blob_radius = blob_radius
	_ball_radius = float(physics["ball_radius"])
	_reach = _blob_radius + _ball_radius
	_soft = bool(physics["soft_body"]) and int(physics["soft_points"]) > 0
	_build_rise()


func _try_standing(tilt: float, up: float) -> void:
	var height := _blob_radius + _reach * up
	for tick in _path.size():
		if _path[tick][3] < 0.0 and _path[tick][1] <= height:
			_try(tick, tilt, -1, false)
			_try(tick, tilt, -1, true)
			return


func _try_jump(tick: int, tilt: float, up: float) -> void:
	var lift := _path[tick][1] - _reach * up - _blob_radius
	if lift < 0.3 or _rise_y.is_empty() or lift > _rise_y[_rise_y.size() - 1]:
		return
	var jump_from := tick - _rise_y.bsearch(lift) - 1
	if jump_from <= _elapsed:
		return
	_try(tick, tilt, jump_from, false)
	_try(tick, tilt, jump_from, true)


func _try(tick: int, tilt: float, jump_from: int, run: bool) -> void:
	var hit_u := _path[tick][0] + _reach * tilt
	var wait_u := hit_u + (_run_dist if run else 0.0)
	if hit_u < _blob_radius + 0.1 or wait_u > _depth - _blob_radius:
		return
	var run_from := tick - _run_ticks if run else -1
	var free_ticks := tick - _elapsed - SPARE_TICKS - (_run_ticks if run else 0)
	if free_ticks < 0 or absf(wait_u - _player_u) > maxf(_speed * float(free_ticks) * DT - _ramp_loss, 0.1):
		return
	var score := _play(tick, wait_u, run_from, jump_from)
	if score == -INF:
		return
	score += _random.randf() * _variety
	if best != null and score <= best.score:
		return
	best = Shot.new()
	best.score = score
	best.land_u = _land
	best.contact_tick = tick
	best.wait_u = wait_u
	best.run_from = run_from
	best.jump_from = jump_from


## Plays one try. Returns how late (m) the nearest opponent is; -INF = the ball does not come down
## on the other side.
func _play(tick: int, wait_u: float, run_from: int, jump_from: int) -> float:
	var start := tick - 3
	if run_from >= 0:
		start = mini(start, run_from)
	if jump_from >= 0:
		start = mini(start, jump_from)
	var blob_u := wait_u
	var blob_vu := 0.0
	for now in range(maxi(start, 1), mini(tick + 8, _path.size())):
		var rise := now - jump_from - 1
		var in_air := jump_from >= 0 and rise >= 0
		var speed_up := (_air_accel if in_air else _accel) * DT
		if run_from >= 0 and now > run_from:
			blob_vu = maxf(blob_vu - speed_up, -_speed)
			blob_u = maxf(blob_u + blob_vu * DT, _blob_radius)
		var blob_y := _blob_radius + (_rise_at(rise) if jump_from >= 0 else 0.0)
		var ball := _path[now]
		if _soft:
			_shape_blob(Vector2(blob_vu, _rise_v[rise] if in_air and rise < _rise_v.size() else 0.0), not in_air)
		if not _touches(Vector2(ball[0] - blob_u, ball[1] - blob_y)):
			continue
		# The touch: walk the last tick of the ball in four parts, as the sim does.
		var before := _path[now - 1]
		var offset := Vector2.ZERO
		for part in 4:
			var share := float(part + 1) * 0.25
			offset = Vector2(lerpf(before[0], ball[0], share) - blob_u, lerpf(before[1], ball[1], share) - blob_y)
			if _touches(offset):
				break
		# The ball rides along while it sticks, then leaves with the blob's speed of that moment.
		var ride_u := 0.0
		if run_from >= 0:
			for _i in _stick_ticks:
				blob_vu = maxf(blob_vu - speed_up, -_speed)
				ride_u += blob_vu * DT
		var launch := rise + _stick_ticks
		var ride_y := _rise_at(launch) - _rise_at(rise) if jump_from >= 0 else 0.0
		var blob_vy := _rise_v[launch] if jump_from >= 0 and launch < _rise_v.size() else 0.0
		var normal := _normal(offset)
		var from := Vector2(blob_u + ride_u, blob_y + ride_y) + offset
		var ball_speed := Vector2(ball[2], ball[3])
		var blob_speed := Vector2(blob_vu, blob_vy)
		# A safe shot gets over even when the touch is a bit off; the worst case counts.
		var worst := INF
		for angle in [_safety, -_safety] if _safety > 0.0 else []:
			worst = minf(worst, _shot_score(from, ball_speed, normal.rotated(angle), blob_speed))
			if worst == -INF:
				return -INF
		return minf(worst, _shot_score(from, ball_speed, normal, blob_speed))
	return -INF


## Soft body: how the moving blob is stretched (`soft_stretch_*`) or flattened on the floor, as a
## scale of the reach along `_axis` and across it.
func _shape_blob(blob_speed: Vector2, on_floor: bool) -> void:
	var speed := blob_speed.length()
	var stretch := 1.0
	_axis = Vector2.UP
	if speed > float(_physics["soft_stretch_min_mps"]):
		_axis = blob_speed / speed
		stretch = minf(1.0 + speed * float(_physics["soft_stretch_per_mps"]), float(_physics["soft_max_stretch"]))
	elif on_floor:
		stretch = float(_physics["soft_floor_flatten"])
	_along = (_blob_radius * stretch + _ball_radius) / _reach
	_across = (_blob_radius / stretch + _ball_radius) / _reach


func _touches(offset: Vector2) -> bool:
	if not _soft:
		return offset.length_squared() < _reach * _reach
	var along := offset.dot(_axis) / _along
	var across := offset.cross(_axis) / _across
	return along * along + across * across < _reach * _reach


func _normal(offset: Vector2) -> Vector2:
	if not _soft:
		return offset.normalized()
	var along := offset.dot(_axis)
	return (_axis * along / (_along * _along) + (offset - _axis * along) / (_across * _across)).normalized()


func _rise_at(rise: int) -> float:
	return 0.0 if rise < 0 else _rise_y[mini(rise, _rise_y.size() - 1)]


## The hit (as `PlayPhase._apply_hit`) and the flight after it.
func _shot_score(from: Vector2, ball_speed: Vector2, normal: Vector2, blob_speed: Vector2) -> float:
	var reflected := (ball_speed - 2.0 * ball_speed.dot(normal) * normal) * float(_physics["hit_reflect"])
	var speed := reflected + normal * _hit + blob_speed * Vector2(float(_physics["hit_carry_x"]), float(_physics["hit_carry_y"]))
	var loft := clampf(normal.y, 0.0, 1.0)
	if loft > float(_physics["hit_loft_min"]):
		speed.y = maxf(speed.y, float(_physics["hit_min_up"]) * loft)
	else:
		speed.y = maxf(speed.y, float(_physics["hit_floor_vy"]))
	speed = speed.limit_length(float(_physics["ball_max_speed"]))
	if speed.x > -0.5 or not _fly(from, speed):
		return -INF
	var late := INF
	for opponent in _opponents:
		late = minf(late, absf(opponent - _land) - _reach * 0.7 - _opponent_speed * _air_time)
	return late


## Plays the ball's flight; true = it clears the net and comes down over there (`_land`, `_air_time`).
func _fly(from: Vector2, speed: Vector2) -> bool:
	var u := from.x
	var y := from.y
	var gravity := float(_physics["ball_gravity"]) * FLIGHT_STEP
	var damp := 1.0 - float(_physics["ball_damp"]) * FLIGHT_STEP
	var bounce := float(_physics["ball_bounce"])
	var low := 2.0 * _blob_radius + _ball_radius * 0.5
	var over := _net_top + _ball_radius + NET_SPARE * _reach
	var wall := -(_depth - _ball_radius)
	for step in FLIGHT_STEPS:
		var was_u := u
		u += speed.x * FLIGHT_STEP
		y += (speed.y - gravity * 0.5) * FLIGHT_STEP
		speed.y -= gravity
		speed *= damp
		if y > _ceiling - _ball_radius and speed.y > 0.0:
			y = _ceiling - _ball_radius
			speed.y = -speed.y * bounce
		if u < wall:
			u = wall
			speed.x = -speed.x * bounce
		if y < over and minf(u, was_u) < _ball_radius and maxf(u, was_u) > -_ball_radius:
			return false
		if speed.y < 0.0 and y <= low:
			_land = u
			_air_time = float(step + 1) * FLIGHT_STEP
			return u < 0.0
	return false


## The held jump of this physics: finds the take-off speed that reaches `jump_height`.
func _build_rise() -> void:
	var key := [_physics["jump_height"], _physics["jump_speed_up_time"], _physics["gravity"], _physics["jump_hang_gravity_mult"], _physics["jump_hang_speed_threshold"]]
	if key == _rise_key:
		return
	_rise_key = key
	var low := 0.0
	var high := 40.0
	for _i in 16:
		var middle := (low + high) * 0.5
		if _simulate_rise(middle) < float(_physics["jump_height"]):
			low = middle
		else:
			high = middle
	_simulate_rise(high)


func _simulate_rise(take_off: float) -> float:
	_rise_y.clear()
	_rise_v.clear()
	var hold := roundi(float(_physics["jump_speed_up_time"]) / DT)
	var gravity := float(_physics["gravity"])
	var soft_speed := float(_physics["jump_hang_speed_threshold"])
	var y := 0.0
	var v := take_off
	for tick in 240:
		if tick >= maxi(hold, 1):
			v -= gravity * (float(_physics["jump_hang_gravity_mult"]) if absf(v) < soft_speed else 1.0) * DT
		if v <= 0.0:
			break
		y += v * DT
		_rise_y.append(y)
		_rise_v.append(v)
	return y
