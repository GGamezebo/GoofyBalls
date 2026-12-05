class_name MirrorNextZonePlacement
extends HazardPlacement

## The anchor's spot mirrored into the next team's zone across their shared side (portal exit),
## same height.


func place(sys: BuffSystem, ctx: BuffContext) -> void:
	if ctx.anchor == null:
		return
	var zones := sys.sim.state.zones
	var from := zones[sys.sim.zone_of(ctx.anchor.x)]
	var to := zones[(from.team + 1) % zones.size()]
	if to.x_min >= from.x_max - 0.0001:
		ctx.x = from.x_max + (from.x_max - ctx.anchor.x) # next zone to the right
	else:
		ctx.x = from.x_min - (ctx.anchor.x - from.x_min) # wrapped round: the left neighbour
	ctx.x = clampf(ctx.x, to.x_min, to.x_max)
	ctx.y = ctx.anchor.y
