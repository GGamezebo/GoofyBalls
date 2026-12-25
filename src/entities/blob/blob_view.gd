class_name BlobView
extends Node2D

## Jelly tar blob (concept/art-direction.md + Gish): halo, body, light spot, outline, highlight
## drop, eyes that follow the ball, goo strands, floor shadow. The look lives in blob_view.tscn and
## is tuned there in the editor. The body is a spring ring that keeps its volume: it stretches up on
## take-off, is round at the apex, pancakes and wobbles on landing, dents where the ball hits, leans
## into its run and flattens against a wall it sticks to (with goo strands). How strongly it all
## happens is the character's `BlobJellyConfig` (`jelly`). The script only moves, reshapes and
## tints those nodes; view-only, a pure function of what `apply()` / `pulse()` get.
## Parts are drawn in white: those in `tinted` take the team color at setup, those in `tinted_light`
## a lighter one, those in `tinted_body` the character's `jelly.body_color` (team color when it is
## transparent); their alpha stays. Light is white on top of the body, so it lightens any color.

## Blob radius the nodes in the scene are drawn for. Ring geometry is in these units; `Art` is
## scaled to the real radius.
@export var design_radius_px: float = 128.0
@export_group("Jelly")
## How this blob feels as jelly (spring ring, squash, goo). `MatchView` passes the character's
## own config to `setup`; this one is the default (F6, menu hero). Empty = the class defaults.
@export var jelly: BlobJellyConfig
## Points of the view-only ring instead of the jelly's own number (a close-up needs a smoother
## outline); 0 = the jelly's. Set before the blob enters the tree.
@export var close_up_points: int = 0
@export_group("Eyes")
## How far pupils move toward the ball, in scene pixels (design radius).
@export var pupil_travel_px: float = 9.0
@export_group("Shape")
## Halo ring sizes, relative to the body.
@export var halo_outer_scale: float = 1.2
@export var halo_inner_scale: float = 1.09
## Outline width as a share of the radius.
@export var outline_ratio: float = 0.07
@export_group("Team color")
## How much lighter than the team color `tinted_light` parts and the name are.
@export_range(0.0, 1.0) var light_tint: float = 0.35
@export_group("Out")
## Opacity of a blob that is out until the next serve (self-destruct).
@export_range(0.0, 1.0) var out_alpha: float = 0.3
@export_group("Name")
## Gap between the top of the blob and the name.
@export var name_gap_px: float = 28.0
@export_group("Nodes")
## Scaled to the real radius; everything that moves with the body lives under it.
@export var art: Node2D
@export var goo: Node2D
@export var halo_outer: Polygon2D
@export var halo_inner: Polygon2D
@export var skin: Polygon2D
@export var light: Polygon2D
@export var outline: Line2D
@export var shine: Node2D
@export var sparkle: Node2D
@export var eyes: Array[Node2D] = []
@export var pupils: Array[Node2D] = []
## White of each eye and its pupil, tinted by the look.
@export var eye_whites: Array[CanvasItem] = []
## Hats, moustaches…: `BlobLook.accessory` 1 = the first one. Each rides the body from its place in
## the scene.
@export var accessories: Array[Node2D] = []
## Fade and size by height are tuned on the node.
@export var shadow: FloorShadow
## White parts that take the team color.
@export var tinted: Array[CanvasItem] = []
## White parts that take the lighter team color (`light_tint`).
@export var tinted_light: Array[CanvasItem] = []
## White parts that take the character's body color (`jelly.body_color`).
@export var tinted_body: Array[CanvasItem] = []
@export var name_label: Label

var color: Color = Color("#03B8FF")
var look: BlobLook
var radius_px: float = 128.0:
	set(value):
		radius_px = value
		_apply_size()

var _pupil_rest: Array[Vector2] = []
var _eye_units: Array[Vector2] = []
var _accessory_units: Array[Vector2] = []
## How far the worn accessory sticks out above the body (design px): the name goes above it.
var _hat_px: float = 0.0
var _shine_unit := Vector2.ZERO
var _sparkle_unit := Vector2.ZERO
var _goo_lines: Array[Line2D] = []
var _was_on_floor: bool = true
var _on_floor: bool = true
var _last_vy: float = 0.0
var _vel_mps := Vector2.ZERO
var _cling: int = 0
var _goo_t: float = 0.0
var _look := Vector2.ZERO
var _ring: SoftRing
var _uvs := PackedVector2Array()
var _shift := Vector2.ZERO
## Outline from the sim's soft body this frame (empty = the view-only jelly ring springs itself).
var _body := PackedFloat32Array()


func _ready() -> void:
	for pupil in pupils:
		_pupil_rest.append(pupil.position)
	# Face features sit where they are placed in the scene and ride the ring from there.
	for eye in eyes:
		_eye_units.append(eye.position / design_radius_px)
	for accessory in accessories:
		_accessory_units.append(accessory.position / design_radius_px)
	_shine_unit = shine.position / design_radius_px
	_sparkle_unit = sparkle.position / design_radius_px
	for child in goo.get_children():
		_goo_lines.append(child)
	if jelly == null:
		jelly = BlobJellyConfig.new()
	_build_ring()
	_apply_size()


## Out of the rally (self-destruct): a faint silhouette until the next serve.
func set_out(out: bool) -> void:
	var alpha := out_alpha if out else 1.0
	if not is_equal_approx(modulate.a, alpha):
		modulate.a = alpha


## The body's color: the character's own, else the team color.
func body_color() -> Color:
	if look != null and look.own_color:
		return look.color
	return jelly.body_color if jelly != null and jelly.body_color.a > 0.0 else color


## This blob's own look (null = the character's); call after `setup`.
func set_look(p_look: BlobLook) -> void:
	look = p_look
	for part in tinted_body:
		part.self_modulate = Color(body_color(), part.self_modulate.a)
	var shown := look if look != null else BlobLook.new()
	for white in eye_whites:
		white.self_modulate = shown.eye_color
	for pupil in pupils:
		pupil.self_modulate = shown.pupil_color
	for eye in eyes:
		eye.scale = Vector2.ONE * shown.eye_scale
	_hat_px = 0.0
	for k in accessories.size():
		accessories[k].visible = k + 1 == shown.accessory
		if accessories[k].visible:
			_hat_px = maxf(0.0, -_top_of(accessories[k]) - design_radius_px)
	_apply_size()


## Highest point of an accessory's shapes (design px, y down).
static func _top_of(accessory: Node2D) -> float:
	var top := 0.0
	for child in accessory.get_children():
		var shape := child as Polygon2D
		if shape == null:
			continue
		for point in shape.polygon:
			top = minf(top, (accessory.transform * shape.transform * point).y)
	return top


## `p_jelly` = this character's jelly feel (null keeps the scene's `jelly`).
func setup(p_color: Color, p_radius_px: float, display_name: String, is_local: bool, p_jelly: BlobJellyConfig = null) -> void:
	if p_jelly != null and p_jelly != jelly:
		jelly = p_jelly
		_build_ring()
	color = p_color
	var light_color := color.lightened(light_tint)
	for part in tinted:
		part.self_modulate = Color(color, part.self_modulate.a)
	for part in tinted_light:
		part.self_modulate = Color(light_color, part.self_modulate.a)
	for part in tinted_body:
		part.self_modulate = Color(body_color(), part.self_modulate.a)
	if name_label != null:
		name_label.text = ("ТЫ" if is_local else display_name)
		name_label.add_theme_color_override("font_color", light_color)
	radius_px = p_radius_px
	if _ring != null:
		_ring.reset()


## `pos` = body center (px), `floor_y` = floor line (px), `look_target` = ball (px),
## velocities in m/s (y up), `cling` = wall side the blob sticks to (-1 left, 1 right, 0 none).
func apply(pos: Vector2, vy_mps: float, on_floor: bool, floor_y: float, look_target: Vector2, delta: float,
		vx_mps: float = 0.0, cling: int = 0) -> void:
	position = pos
	if on_floor and not _was_on_floor:
		# Pancake: squeezed from below and above, spreads sideways.
		var land := -minf(_last_vy, 0.0) * jelly.land_per_mps
		_ring.kick(Vector2.DOWN, land, jelly.land_bulge)
		_ring.kick(Vector2.UP, land * jelly.land_top_share, 0.0)
	if not on_floor:
		_last_vy = vy_mps
	_was_on_floor = on_floor
	_on_floor = on_floor
	_vel_mps = Vector2(vx_mps, vy_mps)
	if cling != 0 and _cling == 0:
		_ring.kick(Vector2(float(cling), 0.0), jelly.cling_kick, jelly.cling_bulge)
	_cling = cling
	_goo_t = move_toward(_goo_t, 1.0 if cling != 0 else 0.0, delta / jelly.goo_sec)
	var to_ball := look_target - pos
	_look = to_ball.normalized() if to_ball.length() > 1.0 else Vector2.ZERO
	_step_ring(delta)
	_update_nodes()
	shadow.apply(floor_y - pos.y, radius_px, _size_factor())


## The sim's soft body outline (`SimPlayer.ring_off`: radius offsets, counter-clockwise from +x,
## y up), set before each `apply()`. The body then shows exactly the sim hitbox; empty = the
## blob's own view-only jelly.
func set_body(offsets: PackedFloat32Array) -> void:
	var had_body := not _body.is_empty()
	_body = offsets
	if _body.is_empty():
		if had_body:
			_build_ring()
		return
	if _ring.size() != _body.size():
		_build_ring(_body.size())


## A new ring for `jelly` (its point count is fixed per ring; the other numbers are read live).
## `points` > 0 overrides the jelly's point count (to match the sim's soft body, or a close-up).
func _build_ring(points: int = close_up_points) -> void:
	var config: SoftRingConfig = jelly
	if points > 0 and points != jelly.ring_points:
		config = jelly.duplicate() as SoftRingConfig
		config.ring_points = points
	_ring = SoftRing.new(config)
	# Polygon2D UVs are in texture pixels.
	_uvs = _ring.uvs(light.texture.get_size() if light.texture != null else Vector2.ONE)


## Dent where this blob touched the ball; `toward` = from the blob to the ball (screen space).
func pulse(toward: Vector2 = Vector2.UP) -> void:
	if _ring == null or not _body.is_empty():
		return # a sim soft body dents itself
	_ring.kick(toward.normalized() if toward != Vector2.ZERO else Vector2.UP, jelly.hit_dent, jelly.hit_bulge)


func _step_ring(delta: float) -> void:
	if _body.is_empty():
		_update_targets()
		_ring.step(delta)
	else:
		# Screen y points down: view point j sits where the sim's point (n - j) % n does.
		var n := _body.size()
		for j in n:
			_ring.offsets[j] = _body[(n - j) % n]
	# Sit on the floor: the lowest point of a squashed body touches it.
	_shift = Vector2.ZERO
	if _on_floor:
		_shift.y = (1.0 - _ring.extent(Vector2.DOWN)) * design_radius_px


## Rest shape per ring point (radius offset): stretched along the flight, leaning into the run,
## a little flat on the floor, flattened against a sticky wall.
func _update_targets() -> void:
	var speed := _vel_mps.length()
	var along_dir := Vector2(_vel_mps.x, -_vel_mps.y) / speed if speed > jelly.stretch_min_mps else Vector2.ZERO
	var stretch := minf(1.0 + speed * jelly.stretch_per_mps, jelly.max_stretch)
	for i in _ring.size():
		var d := _ring.dirs[i]
		var target := 0.0
		if not _on_floor:
			if speed > jelly.stretch_min_mps:
				target += SoftRing.stretch_target(d, along_dir, stretch)
		else:
			target += SoftRing.flatten_target(d, Vector2.DOWN, jelly.rest_flatten)
			# Tar rolls: the front bulges forward and low, the back trails.
			target += d.x * _vel_mps.x * jelly.lean_per_mps * maxf(d.y + jelly.lean_height_bias, 0.0)
		if _cling != 0:
			target += SoftRing.flatten_target(d, Vector2(float(_cling), 0.0), jelly.wall_flatten)
		_ring.targets[i] = target


## Unit-circle point → deformed body (design px, Art space).
func _warp(p: Vector2) -> Vector2:
	return _ring.warp(p, design_radius_px, _shift)


func _ring_points(ring_scale: float) -> PackedVector2Array:
	return _ring.points(ring_scale, design_radius_px, _shift)


func _update_nodes() -> void:
	if _ring.size() == 0:
		return
	var body := _ring_points(1.0)
	skin.polygon = body
	light.polygon = body
	light.uv = _uvs
	halo_outer.polygon = _ring_points(halo_outer_scale)
	halo_inner.polygon = _ring_points(halo_inner_scale)
	var outline_points := _ring_points(1.0 - outline_ratio * 0.5)
	outline_points.append(outline_points[0])
	outline.points = outline_points
	outline.width = design_radius_px * outline_ratio
	shine.position = _warp(_shine_unit)
	sparkle.position = _warp(_sparkle_unit)
	for side in eyes.size():
		eyes[side].position = _warp(_eye_units[side])
		pupils[side].position = _pupil_rest[side] + _look * pupil_travel_px
	for k in accessories.size():
		if accessories[k].visible:
			accessories[k].position = _warp(_accessory_units[k])
	_update_goo()


func _update_goo() -> void:
	goo.visible = _goo_t > 0.01 and _cling != 0
	if not goo.visible:
		return
	var side := float(_cling)
	for k in _goo_lines.size():
		var y := (float(k) - 1.0) * jelly.goo_spacing
		var root := _warp(Vector2(side * sqrt(1.0 - y * y) * jelly.goo_root_inset, y))
		var tip := root + Vector2(side * jelly.goo_reach * design_radius_px * _goo_t, jelly.goo_droop * design_radius_px * float(k - 1))
		var strand := _goo_lines[k]
		strand.points = PackedVector2Array([root, tip])
		strand.width = jelly.goo_width * design_radius_px * _goo_t


func _apply_size() -> void:
	if not is_node_ready():
		return
	var k := _size_factor()
	art.scale = Vector2(k, k)
	if name_label != null:
		name_label.position = Vector2(-name_label.size.x * 0.5, -reach_up_px() - name_gap_px - name_label.size.y)


## How far the round body and what it wears reach above its center (px).
func reach_up_px() -> float:
	return radius_px + _hat_px * _size_factor()


func _size_factor() -> float:
	return radius_px / maxf(design_radius_px, 1.0)
