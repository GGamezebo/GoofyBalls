class_name EventOption
extends Button

## One offered event in the event pick window (template): icon (or the event letter) and title.
## A toggle: pressed = picked. The window owns the pressed state and listens to `pressed`.

@export var icon_rect: TextureRect
@export var letter_label: Label
@export var title_label: Label


## `offer`: `title`, `letter`, `color`, `icon` (Texture2D or null).
func setup(offer: Dictionary) -> void:
	var texture := offer.get("icon") as Texture2D
	icon_rect.texture = texture
	icon_rect.visible = texture != null
	letter_label.visible = texture == null
	letter_label.text = str(offer.get("letter", ""))
	var color: Color = offer.get("color", Color.WHITE)
	letter_label.add_theme_color_override("font_color", color)
	title_label.text = str(offer.get("title", ""))
