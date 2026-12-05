class_name OverlappingSelector
extends TargetSelector

## The blob the hook is about (the one touching the object).


func select(_sys: BuffSystem, ctx: BuffContext) -> PackedInt32Array:
	return PackedInt32Array([ctx.player]) if ctx.player >= 0 else PackedInt32Array()
