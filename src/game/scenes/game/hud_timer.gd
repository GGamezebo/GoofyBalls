class_name HudTimer
extends Control

## A time bar with a caption: how long a buff or a world event still lasts. Data comes from the
## HUD (`show_timer`); the look (bar style, sizes) lives in hud_timer.tscn.

@export var caption: Label
@export var bar: ProgressBar


## `info`: `text`, `color` (Color), `share` (0..1 of the time left); empty `text` hides it.
func show_timer(info: Dictionary) -> void:
	var text := str(info.get("text", ""))
	visible = not text.is_empty()
	if not visible:
		return
	caption.text = text
	var color: Color = info.get("color", Color.WHITE)
	caption.add_theme_color_override("font_color", color)
	bar.self_modulate = color
	bar.value = clampf(float(info.get("share", 0.0)), 0.0, 1.0)
