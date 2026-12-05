class_name ExplodeEffect
extends BuffEffect

## Blast at the world object (or at the owner's blob without one): pushes the ball and the blobs
## around away from it. Self-destruct, rockets, later bombs.

## Blast radius (m).
@export var radius: float = 2.2
## Speed the ball gets at the centre (m/s).
@export var ball_push: float = 15.0
## Speed a blob gets at the centre (m/s), × its `knockback_mult`.
@export var player_push: float = 7.0
## Push at the edge of the radius, as a share of the push at the centre.
@export_range(0.0, 1.0) var edge_share: float = 0.5
## The ball inside the blast counts as a touch of the owner.
@export var counts_as_touch: bool = true
## Visual-only flash object left at the centre (optional). It lives its own `life_time`, not
## as long as the buff (a self-destruct buff ends on the same tick).
@export var flash: HazardDef


func run(sys: BuffSystem, ctx: BuffContext) -> void:
	ctx.locate(sys)
	sys.explode(ctx.x, ctx.y, radius, ball_push, player_push, edge_share, ctx.owner, counts_as_touch)
	if flash != null:
		var spot := sys.spawn_hazard(flash.id, ctx.x, ctx.y, ctx.owner, -1)
		if spot != null:
			spot.w = radius
