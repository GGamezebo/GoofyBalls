class_name BuffEffect
extends Resource

## Base of every effect block: one reusable action of a buff or a world object. Only `@export`
## settings, never fields that change during a match (one instance serves every match, and both
## sims in tests). Changes the world only through `sys` (the core's verbs).


func run(_sys: BuffSystem, _ctx: BuffContext) -> void:
	pass
