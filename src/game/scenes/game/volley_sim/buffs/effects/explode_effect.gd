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
## Only the owner's own zone is hit (self-destruct: a big blast that never reaches the other side).
@export var own_zone_only: bool = false
## The ball's old speed is dropped: it flies off along the blast at `ball_push`, however fast it
## was coming.
@export var ball_replace: bool = false
## The ball inside the blast counts as a touch of the owner.
@export var counts_as_touch: bool = true
## Visual-only flash object left at the centre (optional). It lives its own `life_time`, not
## as long as the buff (a self-destruct buff ends on the same tick).
@export var flash: HazardDef


func run(sys: BuffSystem, ctx: BuffContext) -> void:
	ctx.locate(sys)
	var zone := -1
	if own_zone_only and ctx.owner >= 0:
		zone = sys.sim.state.players[ctx.owner].team
	sys.explode(ctx.x, ctx.y, radius, ball_push, player_push, edge_share, ctx.owner, counts_as_touch, zone, ball_replace)
	if flash != null:
		var spot := sys.spawn_hazard(flash.id, ctx.x, ctx.y, ctx.owner, -1)
		if spot != null:
			spot.w = radius
