class_name EnvDirector
extends SimSystem

## World events: `env_interval_min/max_time` after the match start or the end of the last event,
## one is drawn from the event deck by `BuffDef.weight` (never the same twice in a row), warned
## `env_warning_time` ahead, then runs its own time. One event at a time; the timer runs in every
## phase but the match end. Numbers: `RuleSet` (`env_*`). State: `SimState.env_*`
## (`env_ticks` to the next warning, `env_def` + `env_warn` while warning, `env_last`).


func on_match_start(sys: BuffSystem) -> void:
	var state := sys.sim.state
	state.env_def = -1
	state.env_warn = 0
	state.env_last = -1
	state.env_ticks = _interval(sys) if sys.sim.param_b("env_enabled") else 0


func tick(sys: BuffSystem) -> void:
	var sim := sys.sim
	var state := sim.state
	if state.phase == VolleySim.Phase.MATCH_END or not sim.param_b("env_enabled"):
		return
	if state.env_def >= 0:
		state.env_warn -= 1
		if state.env_warn > 0:
			return
		var def_id := state.env_def
		state.env_def = -1
		state.env_last = def_id
		state.env_ticks = _interval(sys) # counts from the end of this event
		sys.start_event(def_id)
		return
	if sys.active_event() != null:
		return
	if state.env_ticks > 0:
		state.env_ticks -= 1
		return
	var next := sys.draw(BuffDef.Kind.ENV, state.env_last)
	if next < 0:
		state.env_ticks = _interval(sys)
		return
	warn(sys, next)


## Announces event `def_id`; it starts after `env_warning_time`.
static func warn(sys: BuffSystem, def_id: int) -> void:
	var state := sys.sim.state
	state.env_def = def_id
	state.env_warn = maxi(1, sys.ticks(sys.sim.param("env_warning_time")))


func _interval(sys: BuffSystem) -> int:
	return sys.rng_ticks("env_interval_min_time", "env_interval_max_time")
