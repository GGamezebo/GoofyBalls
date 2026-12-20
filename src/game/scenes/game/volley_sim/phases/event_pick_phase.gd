class_name EventPickPhase
extends SimPhase

## After a goal (from POINT, when `EventPool.can_pick`): a player of the team that let the ball in
## picks one of `event_pick_offers` events for the scoring team. The world stands still
## (`freezes_world`): blobs, ball, buffs, world objects and directors wait. Input of the picking
## player: "e" = 1…n picks that offer, "c" = 1 applies the picked one. After `event_pick_time` the
## picked offer (else a random one) applies by itself → SERVE. State: `SimState.pick_*`.


func _init(sim: VolleySim) -> void:
	super(VolleySim.Phase.EVENT_PICK, sim)


func get_state_name() -> String:
	return "event_pick"


func freezes_world() -> bool:
	return true


func enter(prev_state: FSMState, event_data: Dictionary) -> void:
	super(prev_state, event_data)
	var sim := _sim()
	var state := sim.state
	var player := EventPool.chooser(state)
	state.pick_player = player
	state.pick_team = state.players[player].team if player >= 0 else -1
	state.pick_choice = -1
	state.pick_offers.clear()
	if player >= 0:
		state.pick_offers = EventPool.draw_offers(sim, player)


func tick() -> void:
	var sim := _sim()
	var state := sim.state
	var ticks := _count_tick(state)
	if state.pick_offers.is_empty():
		_finish(-1)
		return
	var input := sim.input(state.pick_player)
	var offer := int(input.get("e", 0))
	if offer >= 1 and offer <= state.pick_offers.size():
		state.pick_choice = offer - 1
	if state.pick_choice >= 0 and int(input.get("c", 0)) != 0:
		_finish(state.pick_choice)
	elif ticks >= sim.buffs.ticks(sim.param("event_pick_time")):
		_finish(state.pick_choice if state.pick_choice >= 0 else sim.buffs.rng(state.pick_offers.size()))


## Applies offer `choice` (-1 = nothing) to the scoring team and goes on to the serve.
func _finish(choice: int) -> void:
	var sim := _sim()
	var state := sim.state
	if choice >= 0:
		state.pick_choice = choice
		EventPool.apply(sim, state.pick_player, state.pick_offers[choice], state.point_team)
	state.pick_team = -1
	add_event(SimPhaseEvents.PICK_DONE)
