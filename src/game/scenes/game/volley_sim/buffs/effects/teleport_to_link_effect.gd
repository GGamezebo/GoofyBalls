class_name TeleportToLinkEffect
extends BuffEffect

## The ball goes to the linked object (the other portal ring) at once and keeps its speed; then
## both objects ignore the ball for `cooldown_time` (no bouncing back and forth).

@export var cooldown_time: float = 0.25


func run(sys: BuffSystem, ctx: BuffContext) -> void:
	var here := ctx.hazard
	if here == null or ctx.ball == null or here.cooldown > 0:
		return
	var there := sys.hazard_by_uid(here.link)
	if there == null:
		return
	sys.teleport(ctx.ball, there.x, there.y)
	here.cooldown = sys.ticks(cooldown_time)
	there.cooldown = here.cooldown
	ctx.handled = true
