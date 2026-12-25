class_name BuffBadge
extends Control

## Picture of a buff: its `icon`, else its letter on a glow of its color, the way a pickup looks on
## the court. Takes the size of the control.

@export var icon_rect: TextureRect
## White, tinted with the buff's color.
@export var orb: CanvasItem
@export var letter_label: Label
## Letter size as a share of the badge's height.
@export_range(0.1, 1.0) var letter_ratio: float = 0.46


func _ready() -> void:
	resized.connect(_fit_letter)
	_fit_letter()


## null = an empty place.
func show_buff(def: BuffDef) -> void:
	var texture := def.icon if def != null else null
	icon_rect.texture = texture
	orb.visible = def != null and texture == null
	letter_label.visible = orb.visible
	if orb.visible:
		orb.self_modulate = def.color
		letter_label.text = def.letter


func _fit_letter() -> void:
	letter_label.add_theme_font_size_override("font_size", maxi(1, roundi(size.y * letter_ratio)))
