class_name SlimeSplashFx
extends BuffFxItem

## Self-destruct goo: droplets of the blob's own color burst out and fall. The burst itself is the
## one-shot particles node in the scene; the script only places and tints it once.

@export var droplets: CPUParticles2D
## Blob radius the particles are tuned for; bigger blobs splash wider.
@export var design_radius_px: float = 60.0

var _started: bool = false


func apply(item: Dictionary) -> void:
	position = item["pos"]
	if _started:
		return
	_started = true
	droplets.color = item.get("owner_color", droplets.color)
	var s := float(item["r"]) / maxf(design_radius_px, 1.0)
	droplets.scale = Vector2(s, s)
	droplets.restart()
