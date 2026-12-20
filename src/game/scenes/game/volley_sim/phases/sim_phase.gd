class_name SimPhase
extends FSMState

## Base of a match phase inside `VolleySim` (FSM from `core/lib/fsm`).
## - Keeps no runtime fields: everything lives in `sim.state`, so save / load / rollback just work.
##   The sim re-syncs the FSM from `state.phase` every tick (`FSM.restore_state`).
## - `enter` writes the phase into the state; `tick` runs once per sim tick while active.
## - Holds the sim weakly (the sim owns the FSM, the FSM owns the phases).
## - `state_id` is the `VolleySim.Phase` it stands for: the same value as `state.phase`.

var _sim_ref: WeakRef


func _init(p_phase: VolleySim.Phase, sim: VolleySim) -> void:
	super(p_phase)
	_sim_ref = weakref(sim)


func deinit() -> void:
	_sim_ref = null


func enter(_prev_state: FSMState, _event_data: Dictionary) -> void:
	var state := _sim().state
	state.phase = state_id as VolleySim.Phase
	state.phase_ticks = 0


## One sim tick while this phase is active (players have already moved, unless the phase
## freezes the world).
func tick() -> void:
	pass


## True = while this phase is active the world stands still: `VolleySim.step` runs only `tick`
## (no players, ball, buffs, world objects or directors).
func freezes_world() -> bool:
	return false


func _sim() -> VolleySim:
	return _sim_ref.get_ref() as VolleySim


## Counts ticks spent in this phase; returns the new count.
func _count_tick(state: SimState) -> int:
	state.phase_ticks += 1
	return state.phase_ticks
