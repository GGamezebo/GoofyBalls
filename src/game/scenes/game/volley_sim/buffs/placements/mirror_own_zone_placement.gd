class_name MirrorOwnZonePlacement
extends HazardPlacement

## The anchor's spot mirrored across the middle of its own zone, same height (portal exit on the
## owner's side). Kept at least `min_gap` from the anchor (a blob in the middle of its zone).

@export var min_gap: float = 1.5


func place(sys: BuffSystem, ctx: BuffContext) -> void:
	if ctx.anchor == null:
		return
	var zone := sys.sim.state.zones[sys.sim.zone_of(ctx.anchor.x)]
	var mid := (zone.x_min + zone.x_max) * 0.5
	var x := zone.x_min + zone.x_max - ctx.anchor.x
	if absf(x - ctx.anchor.x) < min_gap:
		x = ctx.anchor.x + (min_gap if ctx.anchor.x <= mid else -min_gap)
	ctx.x = clampf(x, zone.x_min, zone.x_max)
	ctx.y = ctx.anchor.y
