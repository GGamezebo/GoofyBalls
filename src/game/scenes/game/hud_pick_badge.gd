class_name HudPickBadge
extends Control

## One local player's event pick sign («С» above its buff button): plain while its pick is ready,
## grey and see-through while it is used up; hidden while the rules have no event pick. Data
## comes from the HUD (`show_badge`); both looks live in hud_pick_badge.tscn.

@export var letter_label: Label
## Panel look while the pick is ready / used up.
@export var ready_style: StyleBox
@export var used_style: StyleBox
## Letter color while the pick is ready / used up.
@export var ready_color: Color = Color(0.85, 0.7, 1.0)
@export var used_color: Color = Color(0.62, 0.62, 0.66)
## Opacity while the pick is used up.
@export_range(0.0, 1.0) var used_alpha: float = 0.45


## `info`: `shown` (the rules have the event pick), `ready` (the next goal against this player
## gives a pick).
func show_badge(info: Dictionary) -> void:
	visible = bool(info.get("shown", false))
	if not visible:
		return
	var ready := bool(info.get("ready", false))
	add_theme_stylebox_override("panel", ready_style if ready else used_style)
	letter_label.add_theme_color_override("font_color", ready_color if ready else used_color)
	modulate.a = 1.0 if ready else used_alpha
