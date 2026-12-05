class_name PickupFx
extends BuffFxItem

## A pickup lying on the court: a glowing orb with the buff's letter that bobs a little and blinks
## before it goes; a ring around it shrinks with the time it has left.

@export var orb: Node2D
@export var letter_label: Label
## Time-left arc; the scene keeps a full circle as the editor preview, points are rewritten here.
@export var time_ring: Line2D
## Ring radius as a share of the orb radius.
@export var ring_scale: float = 1.35
@export var ring_points: int = 48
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
	_draw_ring(float(item["r"]) * ring_scale, 1.0 - clampf(float(item["k"]), 0.0, 1.0))
	time_ring.self_modulate = item.get("color", Color.WHITE)
	var left := float(item["left_s"])
	var blinking := left >= 0.0 and left < blink_time
	modulate.a = (0.35 if fmod(_t * blink_hz, 1.0) < 0.5 else 1.0) if blinking else 1.0


## Arc of `share` of a full turn, clockwise from the top.
func _draw_ring(radius: float, share: float) -> void:
	var n := maxi(2, ceili(ring_points * share) + 1)
	var points := PackedVector2Array()
	points.resize(n)
	for k in n:
		var a := -PI * 0.5 + TAU * share * float(k) / float(n - 1)
		points[k] = Vector2(cos(a), sin(a)) * radius
	time_ring.points = points
	time_ring.visible = share > 0.0
