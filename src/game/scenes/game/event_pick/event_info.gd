class_name EventInfo
extends PanelContainer

## Description of the event picked in the event pick window: icon (or the event letter) top left,
## title top centre, how it works in the middle, «Уровень: N» and the level's numbers at the bottom.
## Fed plain data by `EventPickWindow` (`show_offer`); knows nothing of the sim.

## «parameter — number» line; the rows already under `params_box` (editor preview) are reused.
@export var row_template: PackedScene
@export var icon_rect: TextureRect
@export var letter_label: Label
@export var title_label: Label
@export var description_label: Label
@export var level_label: Label
@export var params_box: Container


## `offer`: `title`, `letter`, `color`, `icon` (Texture2D or null), `description`, `level`,
## `params` ([[title, value text], ...]).
func show_offer(offer: Dictionary) -> void:
	var texture := offer.get("icon") as Texture2D
	icon_rect.texture = texture
	icon_rect.visible = texture != null
	letter_label.visible = texture == null
	letter_label.text = str(offer.get("letter", ""))
	var color: Color = offer.get("color", Color.WHITE)
	letter_label.add_theme_color_override("font_color", color)
	title_label.text = str(offer.get("title", ""))
	description_label.text = str(offer.get("description", ""))
	level_label.text = str(offer.get("level", 1))
	_show_params(offer.get("params", []))


func _show_params(params: Array) -> void:
	while params_box.get_child_count() < params.size():
		params_box.add_child(row_template.instantiate())
	for k in params_box.get_child_count():
		var row := params_box.get_child(k) as EventParamRow
		row.visible = k < params.size()
		if row.visible:
			var entry: Array = params[k]
			row.setup(str(entry[0]), str(entry[1]))
