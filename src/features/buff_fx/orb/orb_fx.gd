class_name OrbFx
extends BuffFxItem

## A plain round object (portal ring, leg): its sprite sized to the object's radius, optionally
## stretched and spinning; the look is the template's own nodes.

@export var sprite: Node2D
## Sprite radius the scene is drawn for.
@export var design_radius_px: float = 64.0
## Extra stretch of the sprite (an oval leg).
@export var stretch := Vector2.ONE
## Turns per second (0 = still).
@export var spin_hz: float = 0.0


func _process(delta: float) -> void:
	if spin_hz != 0.0:
		sprite.rotation += TAU * spin_hz * delta


func apply(item: Dictionary) -> void:
	position = item["pos"]
	var s := float(item["r"]) / maxf(design_radius_px, 1.0)
	sprite.scale = stretch * s
