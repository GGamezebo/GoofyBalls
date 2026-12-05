class_name PickupSpawner
extends SimSystem

## Puts pickups on the court while the rally is played: every `pickup_interval_min/max_time` one
## appears in the next team's zone (zones take turns) at a random spot, up to `pickups_max` at
## once. Which buff it carries (`hazard.a`) is drawn from the pickup deck by `BuffDef.weight`.
## Numbers: `RuleSet` (`pickups_*`, `pickup_*_time`) and `ArenaPreset` (`pickup_radius/margin/*_y`).

## World object kind of a pickup lying on the court.
@export var pickup: HazardDef


func tick(sys: BuffSystem) -> void:
	var sim := sys.sim
	var state := sim.state
	if pickup == null or state.phase != VolleySim.Phase.PLAY or not sim.param_b("pickups_enabled"):
		return
	if state.pickup_ticks > 0:
		state.pickup_ticks -= 1
		return
	state.pickup_ticks = sys.rng_ticks("pickup_interval_min_time", "pickup_interval_max_time")
	if sys.count_hazards(pickup.id) >= sim.param_i("pickups_max"):
		return
	var def_id := sys.draw(BuffDef.Kind.PICKUP)
	if def_id < 0:
		return
	var zone := state.zones[state.pickup_team % state.zones.size()]
	state.pickup_team = (state.pickup_team + 1) % state.zones.size()
	var margin := sim.param("pickup_margin")
	var x := sys.rng_between(zone.x_min + margin, zone.x_max - margin)
	var y := sys.rng_between(sim.param("pickup_min_y"), sim.param("pickup_max_y"))
	var spot := sys.spawn_hazard(pickup.id, x, y, -1, -1)
	if spot == null:
		return
	spot.a = def_id
	spot.w = sim.param("pickup_radius")
	spot.left = sys.ticks(sim.param("pickup_life_time"))


## The first pickup of the match waits a full interval too (not on the first rally tick).
func on_serve(sys: BuffSystem) -> void:
	var state := sys.sim.state
	if pickup != null and state.pickup_ticks <= 0 and sys.sim.param_b("pickups_enabled"):
		state.pickup_ticks = sys.rng_ticks("pickup_interval_min_time", "pickup_interval_max_time")
