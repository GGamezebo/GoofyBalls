class_name PointPhase
extends SimPhase

## A rally was lost: the other team scores and serves next, the ball freezes.
## The scoring team's event picks are ready again (`EventPool.on_point`).
## After `point_pause_ticks` → MATCH_END when someone reached `win_score`, else EVENT_PICK when the
## team that let the ball in may pick an event (`EventPool.can_pick`), else the next SERVE.


func _init(sim: VolleySim) -> void:
	super(VolleySim.Phase.POINT, sim)


func get_state_name() -> String:
	return "point"


func enter(prev_state: FSMState, event_data: Dictionary) -> void:
	var state := _sim().state
	var scoring_team := TwoTeamPoints.rally_winner(int(event_data["losing_team"]))
	state.scores[scoring_team] += 1
	state.serving_team = scoring_team
	state.point_serial += 1
	state.point_team = scoring_team
	state.point_reason = int(event_data["reason"]) as VolleySim.Reason
	EventPool.on_point(state, scoring_team)
	super(prev_state, event_data)
	for ball in state.balls:
		ball.freeze()
	_sim().buffs.on_rally_end()


func tick() -> void:
	var sim := _sim()
	var state := sim.state
	if _count_tick(state) < sim.param_i("point_pause_ticks"):
		return
	var winner := TwoTeamPoints.match_winner(state.scores, sim.param_i("win_score"))
	if winner >= 0:
		add_event(SimPhaseEvents.MATCH_WON, {"winner_team": winner})
	elif EventPool.can_pick(sim):
		add_event(SimPhaseEvents.PICK_EVENT)
	else:
		add_event(SimPhaseEvents.NEXT_SERVE)
