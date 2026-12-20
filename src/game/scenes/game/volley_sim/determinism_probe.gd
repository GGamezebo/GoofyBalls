class_name DeterminismProbe
extends Resource

## Cross-platform determinism check: runs the sim for `ticks` with scripted integer inputs
## (no floats in the input generator) and compares the final state hash with `expected_hash`,
## which was recorded on the reference PC. Same hash on Windows and Android = same physics.

@export var setup: MatchSetup
## The game's buffs.
@export var buff_catalog: BuffCatalog
## Off = no pickups, no world events, no rally themes, no event pick (the plain-physics golden
## hash); on = chaos golden (step 14): all of them, the event timer too (off by default); nobody
## picks events, the pick timer does.
@export var chaos: bool = false
@export var ticks: int = 3600
## Recorded by `tests/cases/test_determinism.gd` (prints it when it differs).
@export var expected_hash: int = 0


## Returns {"hash": int, "expected": int, "ok": bool, "tick": int, "scores": Array}.
func run() -> Dictionary:
	var sim := VolleySim.new()
	var config := setup.to_sim_config()
	if chaos:
		(config["rules"] as Dictionary)["env_enabled"] = true
	else:
		(config["rules"] as Dictionary)["pickups_enabled"] = false
		(config["rules"] as Dictionary)["env_enabled"] = false
		(config["rules"] as Dictionary)["themes_enabled"] = false
		(config["rules"] as Dictionary)["event_pick_enabled"] = false
	sim.reset(config, buff_catalog)
	var count := sim.player_count()
	for tick in ticks:
		var inputs: Array = []
		for player in count:
			var input := scripted_input(tick, player)
			if chaos:
				input["a"] = scripted_action(tick, player)
			inputs.append(input)
		sim.step(inputs)
	var value := sim.state_hash()
	return {
		"hash": value,
		"expected": expected_hash,
		"ok": value == expected_hash,
		"tick": sim.state.tick,
		"scores": sim.state.scores.duplicate(),
	}


## «Действие» now and then (chaos probe only): pickups get used, empty slots blow up.
static func scripted_action(tick: int, player: int) -> int:
	@warning_ignore("integer_division")
	var block := tick / 7
	return 1 if ((block * 2654435761 + player * 40503) & 0x7FFFFFFF) % 41 == 0 else 0


## Integer LCG: the stick changes every 20 ticks, jumps come in short bursts.
static func scripted_input(tick: int, player: int) -> Dictionary:
	@warning_ignore("integer_division")
	var block := tick / 20
	var v := (block * 1103515245 + 12345 + player * 7919) & 0x7FFFFFFF
	v = (v * 1103515245 + 12345) & 0x7FFFFFFF
	var x := (v % 201) - 100
	var jump := 1 if ((v >> 8) % 5 == 0 and tick % 20 < 8) else 0
	return {"x": x, "j": jump, "a": 0}
