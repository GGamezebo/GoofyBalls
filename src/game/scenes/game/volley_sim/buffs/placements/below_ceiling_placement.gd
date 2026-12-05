class_name BelowCeilingPlacement
extends HazardPlacement

## At `x`, `depth` m below the arena ceiling (UFO).

@export var x: float = 0.0
@export var depth: float = 0.7


func place(sys: BuffSystem, ctx: BuffContext) -> void:
	ctx.x = x
	ctx.y = sys.sim.param("ceiling") - depth
