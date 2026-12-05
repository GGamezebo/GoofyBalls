class_name FollowOwnerMotion
extends HazardMotion

## Sticks to the owner's side toward the middle of the court (super leg): `gap` m past its edge,
## `rise_share` of its radius above its centre.

@export var gap: float = 0.05
@export var rise_share: float = -0.35


func step(sys: BuffSystem, hazard: SimHazard) -> void:
	if hazard.owner < 0:
		return
	var player := sys.sim.state.players[hazard.owner]
	var radius := sys.sim.param("blob_radius", player)
	hazard.x = player.x + sys.toward_middle(hazard.owner) * (radius + gap + hazard.w)
	hazard.y = maxf(player.y + radius * rise_share, hazard.w)
