class_name RandomInPlaySelector
extends TargetSelector

## One random player still in play (`sys.rng`); nobody when all are out.


func select(sys: BuffSystem, _ctx: BuffContext) -> PackedInt32Array:
	var in_play := PackedInt32Array()
	var players := sys.sim.state.players
	for i in players.size():
		if not players[i].out:
			in_play.append(i)
	if in_play.is_empty():
		return in_play
	return PackedInt32Array([in_play[sys.rng(in_play.size())]])
