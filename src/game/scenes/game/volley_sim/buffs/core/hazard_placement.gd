class_name HazardPlacement
extends Resource

## Base of placement blocks: where a new world object appears. Writes `ctx.x` / `ctx.y` (m);
## scalar floats, never `Vector2` (32-bit).


func place(_sys: BuffSystem, _ctx: BuffContext) -> void:
	pass
