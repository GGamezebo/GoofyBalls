class_name BlastFx
extends BuffFxItem

## Self-destruct flash: a ring that grows to the blast radius and fades out over its short life.

@export var ring: Node2D
## Ring radius the scene is drawn for.
@export var design_radius_px: float = 100.0
## Share of the blast radius it starts from.
@export_range(0.0, 1.0) var start_share: float = 0.3


func apply(item: Dictionary) -> void:
	position = item["pos"]
	var k := clampf(float(item["k"]), 0.0, 1.0)
	var s := float(item["r"]) / maxf(design_radius_px, 1.0) * lerpf(start_share, 1.0, sqrt(k))
	ring.scale = Vector2(s, s)
	modulate.a = 1.0 - k
