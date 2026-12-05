class_name PickupFx
extends BuffFxItem

## A pickup lying on the court: a glowing orb with the buff's letter that bobs a little and blinks
## before it goes.

@export var orb: Node2D
@export var letter_label: Label
## Orb radius the scene is drawn for.
@export var design_radius_px: float = 45.0
## Blinks this many seconds before it goes.
@export var blink_time: float = 2.0
@export var blink_hz: float = 6.0
@export var bob_px: float = 6.0
@export var bob_hz: float = 0.8

var _t: float = 0.0


func _process(delta: float) -> void:
	_t += delta


func apply(item: Dictionary) -> void:
	position = item["pos"] + Vector2(0.0, sin(_t * TAU * bob_hz) * bob_px)
	var s := float(item["r"]) / maxf(design_radius_px, 1.0)
	orb.scale = Vector2(s, s)
	orb.self_modulate = item.get("color", Color.WHITE)
	letter_label.text = str(item.get("letter", "?"))
	var left := float(item["left_s"])
	var blinking := left >= 0.0 and left < blink_time
	modulate.a = (0.35 if fmod(_t * blink_hz, 1.0) < 0.5 else 1.0) if blinking else 1.0
