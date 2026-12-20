class_name SpawnHazardEffect
extends BuffEffect

## Puts a world object of the buff (it goes when the buff ends) at `at`, or where the hook is
## (the object, else the owner). With `pair` a second object is put at `pair_at` (it sees the
## first as `ctx.anchor`) and the two are linked (portal rings). With `aim` it is launched at the
## chosen player's blob at `speed` m/s (rocket; `level_keys` may take it from the event level).

@export var hazard: HazardDef
## Empty = where the hook is.
@export var at: HazardPlacement
## Second, linked object; empty = none.
@export var pair: HazardDef
@export var pair_at: HazardPlacement
## Launch at this player (first one picked); empty = stays still.
@export var aim: TargetSelector
@export var speed: float = 7.0
## The object lives on its own (not removed when the buff ends: rockets in flight land).
@export var detached: bool = false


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
	var spot := sys.spawn_hazard(def.id, ctx.x, ctx.y, ctx.owner, -1 if detached else ctx.source_uid())
	if spot != null and aim != null:
		_launch(sys, ctx, spot)
	if spot != null and def.motion != null:
		def.motion.step(sys, spot) # in place from the first frame
	return spot


func _launch(sys: BuffSystem, ctx: BuffContext, spot: SimHazard) -> void:
	var launch_speed := num(sys, ctx, "speed")
	var picked := aim.select(sys, ctx)
	if picked.is_empty():
		spot.vy = -launch_speed
		return
	var target := sys.sim.state.players[picked[0]]
	var dx := target.x - spot.x
	var dy := target.y - spot.y
	var length := sqrt(dx * dx + dy * dy)
	if length < 0.001:
		spot.vy = -launch_speed
		return
	spot.vx = dx / length * launch_speed
	spot.vy = dy / length * launch_speed
