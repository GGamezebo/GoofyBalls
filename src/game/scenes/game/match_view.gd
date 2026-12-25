class_name MatchView
extends Node2D

## Draws the match from sim state only (never writes to the sim):
## - meters → pixels, court fitted into the viewport;
## - positions captured per tick into a ring buffer (re-captured during rollback re-simulation);
## - rendered between the last two ticks (smooth on 90/120 Hz screens);
## - after a rollback the visible jump is turned into a fading offset (CorrectionSmoother),
##   so the ball and the opponent glide to the corrected place instead of teleporting;
##   only a rollback into another serve (ball and blobs reset) is shown as a jump;
## - a body whose `warp` counter changed (portal) is shown where it is: no interpolation, no glide;
## - buffs' world objects go to `BuffFx` as plain data (it never sees sim types).

const RING := 128
## Between two ticks a bigger move than this (m) is a teleport (serve reset): not interpolated.
const TELEPORT_M := 1.5

@export var court_view: CourtView
@export var ball_view: BallView
@export var blobs_parent: Node2D
@export var blob_template: PackedScene
## Draws pickups, flashes and other world objects of the buffs.
@export var buff_fx: BuffFx
@export var palette: TeamPalette
## Jelly feel of each blob character (`SlotSetup.character_id`); null = the blob scene's own.
@export var blob_jellies: BlobJellySet
@export var log_settings: LogSettings
## Seconds for a small rollback correction to fade to ~37 % (≈ gone after 3×).
@export var correction_tau: float = 0.035
## Big corrections glide no faster than this (m/s); the ball flies at up to ~15.
@export var correction_max_speed: float = 25.0
@export var side_margin: float = 60.0
@export var top_margin: float = 120.0
@export var bottom_margin: float = 140.0

var px_per_m: float = 100.0
var floor_y: float = 760.0
var origin := Vector2(800, 760)

var _sim: VolleySim
var _log: LogChannel
var _blobs: Array[BlobView] = []
## `half_width` the court was laid out for; water depth drawn (m).
var _laid_width: float = 0.0
var _water_shown: float = -1.0
## uid → the most ticks left seen for a world object whose life its spawner sets (view only).
var _spawn_left: Dictionary = {}
var _ring: Array = []
var _latest: int = -1
var _smoother := CorrectionSmoother.new()
var _correction_pending: bool = false
var _pre_tick: int = -1
var _pre_serve: int = -1
var _pre_players: Array[Vector2] = []
var _pre_ball := Vector2.ZERO
var _pre_warps := PackedInt32Array()
var _fx_items: Array[Dictionary] = []
## Net tops / widths last drawn (m), to redraw only when a buff moves them.
var _net_shape := PackedFloat32Array()
var _seen_touch: int = 0
var _seen_point: int = 0
var _seen_impact: int = 0


func setup(sim: VolleySim, match_setup: MatchSetup, local_slots: Array[int]) -> void:
	_sim = sim
	if _log == null:
		_log = LogChannel.new("view", log_settings)
	_ring.resize(RING)
	_ring.fill(null)
	for child in blobs_parent.get_children():
		child.queue_free()
	_blobs.clear()
	var slots := match_setup.slots()
	for i in sim.player_count():
		var blob: BlobView = blob_template.instantiate()
		blobs_parent.add_child(blob)
		_blobs.append(blob)
	# Offsets: one per player, the ball last.
	_smoother.tau = correction_tau
	_smoother.max_speed = correction_max_speed
	_smoother.resize(_blobs.size() + 1)
	_correction_pending = false
	_layout()
	for i in _blobs.size():
		var team := sim.state.players[i].team
		var display_name := slots[i].display_name if i < slots.size() else ""
		var jelly: BlobJellyConfig = null
		if blob_jellies != null and i < slots.size():
			var character := slots[i].character_id
			if not blob_jellies.has_character(character):
				_log.warn("jelly_missing", {"character": character, "slot": i})
			jelly = blob_jellies.for_character(character)
		_blobs[i].setup(palette.color(team), sim.param("blob_radius") * px_per_m, display_name, local_slots.has(i), jelly)
		_blobs[i].set_look(slots[i].look if i < slots.size() else null)
	ball_view.setup(sim.param("ball_radius") * px_per_m)
	_seen_touch = sim.state.touch_serial
	_seen_point = sim.state.point_serial
	_seen_impact = sim.state.balls[0].impact_serial
	capture(sim.state.tick)
	if not get_viewport().size_changed.is_connected(_on_viewport_resized):
		get_viewport().size_changed.connect(_on_viewport_resized)


func capture(tick: int) -> void:
	var state := _sim.state
	var p := PackedVector2Array()
	var vy := PackedFloat32Array()
	var vx := PackedFloat32Array()
	var cling := PackedInt32Array()
	var radius := PackedFloat32Array()
	var out := PackedInt32Array()
	var warps := PackedInt32Array()
	var bodies: Array[PackedFloat32Array] = []
	for player in state.players:
		bodies.append(PackedFloat32Array(Array(player.ring_off)))
		p.append(Vector2(player.x, player.y))
		vy.append(player.vy)
		vx.append(player.vx)
		cling.append(player.cling)
		radius.append(_sim.param("blob_radius", player))
		out.append(1 if player.out else 0)
		warps.append(player.warp)
	var ball := state.balls[0]
	warps.append(ball.warp)
	# A ball stuck to a blob rides it: no flight velocity, pressed flat on the blob side.
	var ball_v := Vector2(ball.vx, ball.vy)
	var press := Vector2.ZERO
	if ball.stick > 0:
		ball_v = Vector2.ZERO
		press = Vector2(ball.stick_dx, -ball.stick_dy).normalized()
	_ring[tick % RING] = {
		"tick": tick, "serve": _serve_number(state), "p": p, "vy": vy, "vx": vx, "cl": cling, "ro": bodies,
		"b": Vector2(ball.x, ball.y), "bv": ball_v, "bp": press, "bf": ball.frozen,
		"r": radius, "out": out, "w": warps, "hz": _capture_hazards(state),
	}
	_latest = tick


## Called when the session restored an older state; the next frame compares the old and the
## re-simulated value of the same tick and keeps the difference as a fading offset.
func on_rolled_back() -> void:
	if _correction_pending or _latest < 0:
		return
	var entry = _ring[_latest % RING]
	if entry == null:
		return
	_pre_tick = _latest
	_pre_serve = int(entry["serve"])
	_pre_players.assign(Array(entry["p"]))
	_pre_ball = entry["b"]
	_pre_warps = entry["w"]
	_correction_pending = true


func _process(delta: float) -> void:
	if _sim == null or _latest < 0:
		return
	_apply_correction()
	var cur = _ring[_latest % RING]
	var prev = _ring[(_latest - 1 + RING) % RING]
	if cur == null:
		return
	if prev == null or int(prev["tick"]) != _latest - 1:
		prev = cur
	var frac := Engine.get_physics_interpolation_fraction()

	var warps: PackedInt32Array = cur["w"]
	var prev_warps: PackedInt32Array = prev["w"]
	var ball_index := _blobs.size()
	var ball_from: Vector2 = prev["b"]
	if warps[ball_index] != prev_warps[ball_index]:
		ball_from = cur["b"]
		_smoother.reset(ball_index)
	var ball_m := _lerp_m(ball_from, cur["b"], frac) + _smoother.offset(ball_index)
	var ball_px := to_px(ball_m)
	for i in _blobs.size():
		var from: Vector2 = prev["p"][i]
		if warps[i] != prev_warps[i]:
			from = cur["p"][i]
			_smoother.reset(i)
		var pos_m := _lerp_m(from, cur["p"][i], frac) + _smoother.offset(i)
		var radius_m := lerpf(float(prev["r"][i]), float(cur["r"][i]), frac)
		var radius_px := radius_m * px_per_m
		if not is_equal_approx(_blobs[i].radius_px, radius_px):
			_blobs[i].radius_px = radius_px
		_blobs[i].set_out(int(cur["out"][i]) != 0)
		var on_floor := pos_m.y <= radius_m + 0.01
		_blobs[i].set_body(cur["ro"][i])
		_blobs[i].apply(to_px(pos_m), float(cur["vy"][i]), on_floor, floor_y, ball_px, delta, float(cur["vx"][i]), int(cur["cl"][i]))
	ball_view.apply(ball_px, cur["bv"], bool(cur["bf"]), cur["bp"], floor_y, px_per_m, delta)
	_smoother.step(delta)
	_update_fx()
	_update_buff_fx(cur["hz"])
	_update_width()
	_update_nets()
	_update_angle()
	_update_water()


func to_px(pos_m: Vector2) -> Vector2:
	return origin + Vector2(pos_m.x * px_per_m, -pos_m.y * px_per_m)


func _apply_correction() -> void:
	if not _correction_pending:
		return
	_correction_pending = false
	var entry = _ring[_pre_tick % RING]
	if entry == null or int(entry["tick"]) != _pre_tick:
		return
	if int(entry["serve"]) != _pre_serve:
		_smoother.clear()
		return
	var warps: PackedInt32Array = entry["w"]
	var same := _pre_warps.size() == warps.size()
	for i in mini(_pre_players.size(), _blobs.size()):
		if same and _pre_warps[i] == warps[i]: # a teleport is shown, never glided
			_smoother.add(i, _pre_players[i] - entry["p"][i])
	var ball_index := _blobs.size()
	if same and _pre_warps[ball_index] == warps[ball_index]:
		_smoother.add(ball_index, _pre_ball - entry["b"])


func _update_fx() -> void:
	var state := _sim.state
	var touch_serial := state.touch_serial
	if touch_serial > _seen_touch:
		var player := state.touch_player
		if player >= 0 and player < _blobs.size():
			_blobs[player].pulse(ball_view.global_position - _blobs[player].global_position)
	_seen_touch = touch_serial
	var ball := state.balls[0]
	var point_serial := state.point_serial
	if point_serial > _seen_point:
		court_view.flash_zone(_sim.zone_of(ball.x), palette.color(state.point_team))
	_seen_point = point_serial
	var impact_serial := ball.impact_serial
	if impact_serial > _seen_impact:
		ball_view.impact(Vector2(ball.impact_nx, -ball.impact_ny), ball.impact_power)
	_seen_impact = impact_serial


## World objects of this tick as plain data (meters, ticks); the buff they carry (`a`) gives the
## letter and color.
func _capture_hazards(state: SimState) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if state.hazards.is_empty():
		_spawn_left.clear()
		return out
	var catalog := _sim.buffs.catalog
	for hazard in state.hazards:
		var def := catalog.hazard(hazard.def)
		var life := _sim.buffs.ticks(def.life_time) if def != null and def.life_time > 0.0 else -1
		if life < 0 and hazard.left >= 0:
			# Set by its spawner (pickups: rules): the longest time left seen is its whole life.
			life = maxi(int(_spawn_left.get(hazard.uid, 0)), hazard.left)
			_spawn_left[hazard.uid] = life
		var item := {
			"uid": hazard.uid, "def": hazard.def, "m": Vector2(hazard.x, hazard.y), "rm": hazard.w,
			"left": hazard.left, "life": life, "owner": hazard.owner,
		}
		var carried := catalog.buff(hazard.a)
		if carried != null:
			item["letter"] = carried.letter
			item["color"] = carried.color
		out.append(item)
	return out


func _update_buff_fx(hazards: Array[Dictionary]) -> void:
	if buff_fx == null:
		return
	_fx_items.clear()
	for hazard in hazards:
		var left := int(hazard["left"])
		var life := int(hazard["life"])
		var item := hazard.duplicate()
		item["pos"] = to_px(hazard["m"])
		item["r"] = float(hazard["rm"]) * px_per_m
		item["left_s"] = float(left) / float(VolleySim.TICK_RATE) if left >= 0 else -1.0
		item["k"] = 1.0 - float(left) / float(life) if left >= 0 and life > 0 else 0.0
		var owner_slot := int(hazard["owner"])
		if owner_slot >= 0 and owner_slot < _blobs.size():
			item["owner_color"] = _blobs[owner_slot].body_color()
		_fx_items.append(item)
	buff_fx.apply(_fx_items)


func _update_nets() -> void:
	var shape := PackedFloat32Array()
	for net in _sim.state.nets:
		shape.append(net.top)
		shape.append(net.half_w)
	if shape == _net_shape:
		return
	_net_shape = shape
	court_view.update_nets(_net_dicts())


## A rally theme moves the outer walls: the court is laid out again (it zooms out).
func _update_width() -> void:
	if absf(_sim.param("half_width") - _laid_width) > 0.01:
		_on_viewport_resized()


## A rally theme floods the court.
func _update_water() -> void:
	var level := _sim.param("water_level")
	if is_equal_approx(level, _water_shown):
		return
	_water_shown = level
	court_view.set_water(level * px_per_m)


## The whole court turns on screen around the screen centre (`view_angle`; the buff ramps it).
func _update_angle() -> void:
	var angle := deg_to_rad(_sim.param("view_angle"))
	if is_equal_approx(angle, rotation):
		return
	rotation = angle
	var centre := get_viewport_rect().size * 0.5
	position = centre - centre.rotated(angle)


func _net_dicts() -> Array[Dictionary]:
	var nets: Array[Dictionary] = []
	for net in _sim.state.nets:
		nets.append({
			"x": to_px(Vector2(net.x, 0.0)).x,
			"top": floor_y - net.top * px_per_m,
			"w": 2.0 * net.half_w * px_per_m,
		})
	return nets


func _layout() -> void:
	var view := get_viewport_rect().size
	var half_width := _sim.param("half_width")
	_laid_width = half_width
	_water_shown = -1.0 # redrawn at the new scale
	var ceiling := _sim.param("ceiling")
	floor_y = view.y - bottom_margin
	px_per_m = minf((view.x - 2.0 * side_margin) / (2.0 * half_width), (floor_y - top_margin) / ceiling)
	origin = Vector2(view.x * 0.5, floor_y)
	var court := Rect2(origin.x - half_width * px_per_m, floor_y - ceiling * px_per_m, 2.0 * half_width * px_per_m, ceiling * px_per_m)
	var nets := _net_dicts()
	_net_shape = PackedFloat32Array()
	var zones: Array[Dictionary] = []
	for zone in _sim.state.zones:
		zones.append({"x_min": to_px(Vector2(zone.x_min, 0.0)).x, "x_max": to_px(Vector2(zone.x_max, 0.0)).x})
	court_view.setup(court, nets, zones)


func _on_viewport_resized() -> void:
	if _sim == null:
		return
	_layout()
	for blob in _blobs:
		blob.radius_px = _sim.param("blob_radius") * px_per_m
	ball_view.radius_px = _sim.param("ball_radius") * px_per_m


static func _lerp_m(a: Vector2, b: Vector2, t: float) -> Vector2:
	if a.distance_to(b) > TELEPORT_M:
		return b
	return a.lerp(b, t)


## Counts serves begun: changes exactly when ball and blobs are reset to serve places.
static func _serve_number(state: SimState) -> int:
	var serving := state.phase == VolleySim.Phase.SERVE or state.phase == VolleySim.Phase.PLAY
	return state.point_serial + (1 if serving else 0)
