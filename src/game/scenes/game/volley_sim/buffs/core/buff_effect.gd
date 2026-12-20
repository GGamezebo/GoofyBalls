class_name BuffEffect
extends Resource

## Base of every effect block: one reusable action of a buff or a world object. Only `@export`
## settings, never fields that change during a match (one instance serves every match, and both
## sims in tests). Changes the world only through `sys` (the core's verbs).

## Fields whose number comes from the event level (`BuffDef.levels`): field name → level key.
## A block reads such a field through `num`; without a level (the event timer, pickups) the
## field's own value counts.
@export var level_keys: Dictionary[String, String] = {}


func run(_sys: BuffSystem, _ctx: BuffContext) -> void:
	pass


## Field `field` of this block, or its number from the event level of the buff behind the hook.
func num(sys: BuffSystem, ctx: BuffContext, field: String) -> float:
	var own := float(get(field))
	if level_keys.is_empty() or not level_keys.has(field):
		return own
	return sys.level_value(ctx.source_uid(), level_keys[field], own)
