class_name TargetTeamSelector
extends TargetSelector

## One random player still in play (`sys.rng`) of the team the buff behind the hook targets (a
## picked event hits only the scoring team). A player-target buff: that player's team. A global
## buff: anyone in play, like `RandomInPlaySelector`. Nobody when they are all out.


func select(sys: BuffSystem, ctx: BuffContext) -> PackedInt32Array:
	var team := -1
	var buff := ctx.buff if ctx.buff != null else sys.buff_by_uid(ctx.source_uid())
	if buff != null:
		if buff.target_kind == SimBuff.Target.TEAM:
			team = buff.target
		elif buff.target_kind == SimBuff.Target.PLAYER and buff.target >= 0:
			team = sys.sim.state.players[buff.target].team
	var in_play := PackedInt32Array()
	var players := sys.sim.state.players
	for i in players.size():
		if not players[i].out and (team < 0 or players[i].team == team):
			in_play.append(i)
	if in_play.is_empty():
		return in_play
	return PackedInt32Array([in_play[sys.rng(in_play.size())]])
