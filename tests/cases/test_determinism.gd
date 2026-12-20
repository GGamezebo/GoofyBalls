extends TestCase

## Same seed + same inputs = same state hash; save/load in the middle changes nothing;
## the recorded cross-platform probe hash still matches on this machine.

const SETUP_PATH := "res://src/common/setups/local_2p.tres"
const PROBE_PATH := "res://src/game/scenes/game/volley_sim/determinism_probe.tres"
const CHAOS_PROBE_PATH := "res://src/game/scenes/game/volley_sim/determinism_probe_chaos.tres"
const CATALOG_PATH := "res://src/game/scenes/game/volley_sim/buffs/buff_catalog.tres"


func _run(ticks: int, seed_value: int) -> int:
	var setup := (load(SETUP_PATH) as MatchSetup).duplicate(true) as MatchSetup
	setup.match_seed = seed_value
	var sim := VolleySim.new()
	sim.reset(setup.to_sim_config())
	for tick in ticks:
		sim.step([DeterminismProbe.scripted_input(tick, 0), DeterminismProbe.scripted_input(tick, 1)])
	return sim.state_hash()


func test_same_inputs_same_hash() -> void:
	var a := _run(3000, 1234)
	var b := _run(3000, 1234)
	expect_eq(a, b, "two runs give the same hash")
	expect(a != _run(3000, 999), "another seed gives another hash")


func test_save_load_midway() -> void:
	var setup := (load(SETUP_PATH) as MatchSetup).duplicate(true) as MatchSetup
	setup.match_seed = 77
	var sim := VolleySim.new()
	sim.reset(setup.to_sim_config())
	for tick in 1000:
		sim.step([DeterminismProbe.scripted_input(tick, 0), DeterminismProbe.scripted_input(tick, 1)])
	var saved := sim.save_state()
	for tick in range(1000, 2000):
		sim.step([DeterminismProbe.scripted_input(tick, 0), DeterminismProbe.scripted_input(tick, 1)])
	var straight := sim.state_hash()
	sim.load_state(saved)
	for tick in range(1000, 2000):
		sim.step([DeterminismProbe.scripted_input(tick, 0), DeterminismProbe.scripted_input(tick, 1)])
	expect_eq(sim.state_hash(), straight, "load + replay = straight run")


func test_probe_matches_recorded_hash() -> void:
	var probe := load(PROBE_PATH) as DeterminismProbe
	var result := probe.run()
	if not bool(result["ok"]):
		print("[determinism] probe hash %d, recorded %d (scores %s) — update expected_hash if the sim changed on purpose"
			% [result["hash"], result["expected"], str(result["scores"])])
	expect(bool(result["ok"]), "probe hash equals the recorded one")
	var scores: Array = result["scores"]
	expect(int(scores[0]) + int(scores[1]) > 0, "probe actually plays rallies")


## Chaos: pickups, world events, event picks after goals (left to the timer), «Действие» presses
## and every catalog buff handed out at random
## (by a test-side LCG, the same in both runs); a save / load in the middle changes nothing.
func test_chaos_same_inputs_same_hash() -> void:
	var a := _chaos_run(4000, 2000)
	var b := _chaos_run(4000, -1)
	expect_eq(a, b, "chaos: two runs (one with save / load midway) give the same hash")


func _chaos_run(ticks: int, reload_at: int) -> int:
	var setup := (load(SETUP_PATH) as MatchSetup).duplicate(true) as MatchSetup
	setup.match_seed = 4321
	var config := setup.to_sim_config()
	config["rules"]["win_score"] = 99
	config["rules"]["env_enabled"] = true # the event timer is off by default; the pick stays on
	var catalog := load(CATALOG_PATH) as BuffCatalog
	var sim := VolleySim.new()
	sim.reset(config, catalog)
	var lcg := 12345
	for tick in ticks:
		if tick == reload_at:
			var saved := sim.save_state()
			sim = VolleySim.new()
			sim.reset(config, catalog)
			sim.load_state(saved)
		if tick % 90 == 45:
			lcg = (lcg * 1103515245 + 12345) & 0x7FFFFFFF
			var def := catalog.buffs[(lcg >> 8) % catalog.buffs.size()]
			if def.kind == BuffDef.Kind.ENV:
				sim.buffs.start_event(def.id)
			else:
				sim.buffs.activate(def.id, (lcg >> 4) % sim.player_count())
		var inputs: Array = []
		for player in 2:
			var input := DeterminismProbe.scripted_input(tick, player)
			input["a"] = DeterminismProbe.scripted_action(tick, player)
			inputs.append(input)
		sim.step(inputs)
	return sim.state_hash()


func test_chaos_probe_matches_recorded_hash() -> void:
	var probe := load(CHAOS_PROBE_PATH) as DeterminismProbe
	var result := probe.run()
	if not bool(result["ok"]):
		print("[determinism] chaos probe hash %d, recorded %d (scores %s) — update expected_hash if the sim changed on purpose"
			% [result["hash"], result["expected"], str(result["scores"])])
	expect(bool(result["ok"]), "chaos probe hash equals the recorded one")

