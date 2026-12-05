class_name HudSlot
extends Control

## One local player's pickup slot: the buff's letter and name; empty = the self-destruct sign
## (ready to blow up), dim while the player is out. Data comes from the HUD (`show_slot`).

@export var letter_label: Label
@export var title_label: Label
## Opacity while the player is out.
@export_range(0.0, 1.0) var out_alpha: float = 0.35


## `info`: `letter`, `title`, `color` (Color), `out` (bool).
func show_slot(info: Dictionary) -> void:
	letter_label.text = str(info.get("letter", ""))
	title_label.text = str(info.get("title", ""))
	letter_label.add_theme_color_override("font_color", info.get("color", Color.WHITE))
	modulate.a = out_alpha if bool(info.get("out", false)) else 1.0
	visible = true
