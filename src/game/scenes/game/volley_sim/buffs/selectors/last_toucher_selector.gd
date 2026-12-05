class_name LastToucherSelector
extends TargetSelector

## The last player who touched the ball of the hook; nobody right after a serve.


func select(_sys: BuffSystem, ctx: BuffContext) -> PackedInt32Array:
	if ctx.ball == null or ctx.ball.last_toucher < 0:
		return PackedInt32Array()
	return PackedInt32Array([ctx.ball.last_toucher])
