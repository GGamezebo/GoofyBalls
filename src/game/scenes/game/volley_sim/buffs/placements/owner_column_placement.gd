class_name OwnerColumnPlacement
extends HazardPlacement

## Above the owner at `height`, kept `margin` away from its zone's walls and net (portal entrance).

@export var height: float = 2.8
@export var margin: float = 0.8


func place(sys: BuffSystem, ctx: BuffContext) -> void:
	if ctx.owner < 0:
		return
	var player := sys.sim.state.players[ctx.owner]
	var zone := sys.sim.state.zones[player.team]
	ctx.x = clampf(player.x, zone.x_min + margin, zone.x_max - margin)
	ctx.y = height
