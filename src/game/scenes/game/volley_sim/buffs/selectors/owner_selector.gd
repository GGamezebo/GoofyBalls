class_name OwnerSelector
extends TargetSelector

## The player the buff or object belongs to.


func select(_sys: BuffSystem, ctx: BuffContext) -> PackedInt32Array:
	return PackedInt32Array([ctx.owner]) if ctx.owner >= 0 else PackedInt32Array()
