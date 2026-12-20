class_name EveryTicksEffect
extends BuffEffect

## Runs `effects` once every `period_time` seconds of the hook it sits in (HAZARD_TICK / TICK).
## Counts in the object's `b` (or the buff's `a`). `level_keys` may take the period from the event
## level.

@export var period_time: float = 1.5
@export var effects: Array[BuffEffect] = []


func run(sys: BuffSystem, ctx: BuffContext) -> void:
	var period := maxi(1, sys.ticks(num(sys, ctx, "period_time")))
	var count := 0
	if ctx.hazard != null:
		ctx.hazard.b += 1
		count = ctx.hazard.b
	elif ctx.buff != null:
		ctx.buff.a += 1
		count = ctx.buff.a
	if count % period != 0:
		return
	for effect in effects:
		if effect != null:
			effect.run(sys, ctx)
