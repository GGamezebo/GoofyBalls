class_name OwnerSpotPlacement
extends HazardPlacement

## Exactly where the owner's blob is now (portal entrance).


func place(sys: BuffSystem, ctx: BuffContext) -> void:
	if ctx.owner < 0:
		return
	var player := sys.sim.state.players[ctx.owner]
	ctx.x = player.x
	ctx.y = player.y
