class_name KnockOutEffect
extends BuffEffect

## The chosen players are out until the next serve (no moves, the ball passes through).

## Who goes out; empty = the owner.
@export var who: TargetSelector


func run(sys: BuffSystem, ctx: BuffContext) -> void:
	if who == null:
		if ctx.owner >= 0:
			sys.knock_out(ctx.owner)
		return
	for i in who.select(sys, ctx):
		sys.knock_out(i)
