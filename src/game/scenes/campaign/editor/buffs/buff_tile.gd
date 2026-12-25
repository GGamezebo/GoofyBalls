class_name BuffTile
extends Button

## One buff in `BuffPicker` (template): picture, name, what kind it is. Pressed = already used.

@export var badge: BuffBadge
@export var title_label: Label
@export var kind_label: Label


func show_buff(def: BuffDef, kind_name: String, used: bool) -> void:
	badge.show_buff(def)
	title_label.text = def.title
	kind_label.text = kind_name
	set_pressed_no_signal(used)
