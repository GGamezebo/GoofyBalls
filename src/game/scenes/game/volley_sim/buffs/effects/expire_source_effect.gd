class_name ExpireSourceEffect
extends BuffEffect

## Ends the buff behind this hook now (the kick used the leg up); its objects go with it.


func run(sys: BuffSystem, ctx: BuffContext) -> void:
	var uid := ctx.source_uid()
	if uid >= 0:
		sys.expire(uid)
