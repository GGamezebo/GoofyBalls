class_name DespawnSelfEffect
extends BuffEffect

## Removes the world object whose hook runs.

## Only when an earlier block of this hook set `handled` (a pickup nobody could take stays).
@export var only_if_handled: bool = false


func run(sys: BuffSystem, ctx: BuffContext) -> void:
	if ctx.hazard == null or (only_if_handled and not ctx.handled):
		return
	sys.despawn(ctx.hazard)
