class_name SpawnHazardEffect
extends BuffEffect

## Puts a world object of the buff (it goes when the buff ends) at `at`, or where the hook is
## (the object, else the owner). With `pair` a second object is put at `pair_at` (it sees the
## first as `ctx.anchor`) and the two are linked (portal rings).

@export var hazard: HazardDef
## Empty = where the hook is.
@export var at: HazardPlacement
## Second, linked object; empty = none.
@export var pair: HazardDef
@export var pair_at: HazardPlacement


func run(sys: BuffSystem, ctx: BuffContext) -> void:
	if hazard == null:
		return
	var first := _spawn(sys, ctx, hazard, at)
	if first == null or pair == null:
		return
	ctx.anchor = first
	var second := _spawn(sys, ctx, pair, pair_at)
	if second != null:
		first.link = second.uid
		second.link = first.uid


func _spawn(sys: BuffSystem, ctx: BuffContext, def: HazardDef, placement: HazardPlacement) -> SimHazard:
	ctx.locate(sys)
	if placement != null:
		placement.place(sys, ctx)
	var spot := sys.spawn_hazard(def.id, ctx.x, ctx.y, ctx.owner, ctx.source_uid())
	if spot != null and def.motion != null:
		def.motion.step(sys, spot) # in place from the first frame
	return spot
