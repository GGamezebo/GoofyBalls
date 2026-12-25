class_name FighterStage
extends Control

## Blobs of a campaign level as they look in the match, hopping on a floor line: on a level card
## and in the level editor. Their sizes are true to each other; a crowd shrinks to fit.

## Anchored to the bottom edge; blobs stand on its top.
@export var floor_line: ColorRect
@export var blob_scene: PackedScene
@export var palette: TeamPalette
@export var blob_jellies: BlobJellySet
@export var idle: BlobIdleConfig
## Radius of a normal-sized blob while everybody fits.
@export var blob_radius_px: float = 46.0
@export var blob_gap_px: float = 14.0
## Outline points of a blob on a big stage (`BlobView.close_up_points`); 0 = as in the match.
@export var outline_points: int = 0
## Blobs hop one after another: this much later each, s.
@export var hop_delay_sec: float = 0.35

var _fighters: Array[LevelFighter] = []
var _blobs: Array[BlobView] = []
var _hops: Array[BlobIdle] = []
var _places: Array[Vector2] = []


func _ready() -> void:
	resized.connect(_layout)


## `team` = whose color (0 = the player). Called again after an edit: the blobs go on hopping.
func show_fighters(fighters: Array[LevelFighter], team: int) -> void:
	_fighters = fighters
	while _blobs.size() > fighters.size():
		_blobs.pop_back().queue_free()
		_hops.pop_back()
	while _blobs.size() < fighters.size():
		var blob := blob_scene.instantiate() as BlobView
		blob.close_up_points = outline_points
		add_child(blob)
		var hop := BlobIdle.new(idle)
		hop.advance(hop_delay_sec * float(_blobs.size()))
		_blobs.append(blob)
		_hops.append(hop)
	floor_line.color = Color(palette.color(team), floor_line.color.a)
	for k in fighters.size():
		var jelly := blob_jellies.for_character(fighters[k].character_id)
		_blobs[k].setup(palette.color(team), blob_radius_px, "", false, jelly)
		_blobs[k].set_look(fighters[k].look)
		_blobs[k].name_label.visible = false
	_layout()


func _layout() -> void:
	if _fighters.is_empty():
		return
	var width := blob_gap_px * float(_fighters.size() - 1)
	var tallest := 0.0
	for k in _fighters.size():
		_blobs[k].radius_px = blob_radius_px * _fighters[k].size
		width += 2.0 * _blobs[k].radius_px
		tallest = maxf(tallest, _blobs[k].radius_px + _blobs[k].reach_up_px())
	var fit := clampf(minf(size.x / width, (_floor_y() - idle.hop_px) / tallest), 0.01, 1.0)
	var x := (size.x - width * fit) * 0.5
	_places.resize(_fighters.size())
	for k in _fighters.size():
		var radius := _blobs[k].radius_px * fit
		_blobs[k].radius_px = radius
		_places[k] = Vector2(x + radius, _floor_y() - radius)
		x += 2.0 * radius + blob_gap_px * fit


func _floor_y() -> float:
	return size.y + floor_line.offset_top


func _process(delta: float) -> void:
	if not is_visible_in_tree() or not get_viewport_rect().intersects(get_global_rect()):
		return # scrolled away: a long list animates only what is on screen
	for k in _blobs.size():
		_hops[k].advance(delta)
		_blobs[k].apply(_places[k] - Vector2(0.0, _hops[k].height), _hops[k].speed, _hops[k].grounded,
			_floor_y(), get_local_mouse_position(), delta)
