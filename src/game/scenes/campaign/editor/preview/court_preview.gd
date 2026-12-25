class_name CourtPreview
extends Control

## The level's court in miniature, everything to scale: the battle's own view of a match that has
## just served and stands still, so blob sizes, start buffs, water and a turned court are the ones
## the level starts with. Over it, sizes in meters and how high each blob reaches in a jump.

## Scaled so that a whole screen fits this control.
@export var world: Node2D
@export var match_view: MatchView
@export var palette: TeamPalette
@export var width_mark: CourtMark
@export var ceiling_mark: CourtMark
@export var net_mark: CourtMark
## One per blob, made from `mark_template`.
@export var jump_marks: Node2D
@export var mark_template: PackedScene
## Buffs are shown as strong as they get this long after the serve, s.
@export var buff_age_time: float = 1.0
@export_group("Marks")
## Width line: this far under the floor, its text this much lower, m.
@export var width_line_m: float = 0.45
@export var width_text_m: float = 0.65
## Ceiling and net lines: this far from the wall / the net, m.
@export var side_line_m: float = 0.4
## Ceiling text: this far from its line; net text: this far over the net, m.
@export var ceiling_text_m: float = 1.3
@export var net_text_m: float = 0.55
@export_range(0.0, 1.0) var jump_mark_alpha: float = 0.75

var _sim := VolleySim.new()


func _ready() -> void:
	resized.connect(_fit)
	get_viewport().size_changed.connect(_fit)
	_fit()


## `payload` = what the battle would get (`CampaignMatch.payload`).
func show_match(payload: Dictionary) -> void:
	var setup := payload["match_setup"] as MatchSetup
	var config := setup.to_sim_config()
	config["physics"]["soft_body"] = false # costly, and nobody sees jelly at this size
	_sim.reset(config, payload["buff_catalog"])
	for buff in _sim.state.buffs:
		buff.age = roundi(buff_age_time * VolleySim.TICK_RATE)
	_sim.buffs.mark_dirty()
	_sim.step([]) # nets, zones and blobs take the sizes the buffs give them
	match_view.buff_fx.clear()
	match_view.setup(_sim, setup, [] as Array[int])
	for blob: BlobView in match_view.blobs_parent.get_children():
		blob.name_label.visible = false
	while jump_marks.get_child_count() < _sim.player_count():
		jump_marks.add_child(mark_template.instantiate())
	for k in jump_marks.get_child_count():
		var mark := jump_marks.get_child(k) as CourtMark
		mark.visible = k < _sim.player_count()
		if mark.visible:
			mark.line.default_color = Color(palette.color(_sim.state.players[k].team), jump_mark_alpha)


## The match view lays the court out for the whole screen, so the miniature has its shape.
func _fit() -> void:
	var screen := get_viewport_rect().size
	custom_minimum_size.y = size.x * screen.y / screen.x
	world.scale = Vector2.ONE * (size.x / screen.x)


func _process(_delta: float) -> void:
	if _sim.player_count() > 0 and is_visible_in_tree():
		_place_marks()


func _place_marks() -> void:
	var half := _sim.param("half_width")
	var ceiling := _sim.param("ceiling")
	width_mark.show_span(_at(-half, -width_line_m), _at(half, -width_line_m), _meters(2.0 * half), _at(0.0, -width_line_m - width_text_m))
	var wall_x := -half + side_line_m
	ceiling_mark.show_span(_at(wall_x, 0.0), _at(wall_x, ceiling), _meters(ceiling), _at(wall_x + ceiling_text_m, ceiling * 0.8))
	var net := _sim.state.nets[0]
	var net_x := net.x + net.half_w + side_line_m
	net_mark.show_span(_at(net_x, 0.0), _at(net_x, net.top), _meters(net.top), _at(net.x, net.top + net_text_m))
	for k in _sim.player_count():
		var player := _sim.state.players[k]
		var radius := _sim.param("blob_radius", player)
		var reach := minf(_sim.param("jump_height", player) + 2.0 * radius, ceiling)
		(jump_marks.get_child(k) as CourtMark).show_span(_at(player.x, player.y + radius), _at(player.x, reach))


## Court meters → this control's pixels.
func _at(x: float, y: float) -> Vector2:
	return world.transform * (match_view.transform * match_view.to_px(Vector2(x, y)))


static func _meters(value: float) -> String:
	return ("%s м" % String.num(value, 1).trim_suffix(".0")).replace(".", ",")
