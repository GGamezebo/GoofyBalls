class_name GrantToSlotEffect
extends BuffEffect

## Puts the pickup the object carries (`hazard.a` = buff id) into the slot of the chosen players.
## Sets `handled` when one of them took it (a full slot may refuse, see `BuffSystem.give_to_slot`).

## Who gets it (overlapping blob, the ball's last toucher).
@export var who: TargetSelector


func run(sys: BuffSystem, ctx: BuffContext) -> void:
	if who == null or ctx.hazard == null:
		return
	for i in who.select(sys, ctx):
		if sys.give_to_slot(i, ctx.hazard.a):
			ctx.handled = true
			return
