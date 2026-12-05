extends TestCase

## Soft blob body inside the sim (`SimSoftBody`, `soft_points` > 0): ring directions, ring state in
## snapshots, landing splat that keeps the area, the ball meeting the outline, save/load.

const SETUP_PATH := "res://src/common/setups/local_2p.tres"


func _sim(soft_points: int) -> VolleySim:
	var config := (load(SETUP_PATH) as MatchSetup).to_sim_config()
	var physics := PhysicsPreset.new()
	physics.soft_points = soft_points
	config["physics"] = physics.to_dict()
	config["seed"] = 42
	var sim := VolleySim.new()
	sim.reset(config)
	return sim


func _idle(sim: VolleySim) -> Array:
	var inputs: Array = []
	for _i in sim.player_count():
		inputs.append(VolleySim.neutral_input())
	return inputs


func test_ring_dirs_are_unit_and_evenly_spaced() -> void:
	var dirs := SimSoftBody.ring_dirs(32)
	var xs: PackedFloat64Array = dirs[0]
	var ys: PackedFloat64Array = dirs[1]
	expect_eq(xs.size(), 32, "32 points")
	expect(absf(xs[0] - 1.0) < 1e-12 and absf(ys[0]) < 1e-12, "point 0 on +x")
	expect(absf(xs[8]) < 1e-9 and absf(ys[8] - 1.0) < 1e-9, "a quarter turn later on +y (counter-clockwise)")
	var worst := 0.0
	for i in 32:
		worst = maxf(worst, absf(xs[i] * xs[i] + ys[i] * ys[i] - 1.0))
	expect(worst < 1e-9, "all unit length")
	expect_eq(SimSoftBody.ring_dirs(24)[0].size(), 16, "rounded down to a power of two")
	expect_eq(SimSoftBody.ring_dirs(0)[0].size(), 0, "0 = no ring")


func test_rigid_blob_snapshot_has_no_ring() -> void:
	var sim := _sim(0)
	sim.step(_idle(sim))
	expect(not sim.soft_body, "0 points = jelly off")
	expect(not (sim.state.players[0].to_dict() as Dictionary).has("ro"), "rigid blob keeps the old snapshot")
	var config := sim.cfg.duplicate(true)
	config["physics"]["soft_points"] = 32
	config["physics"]["soft_body"] = false
	var flagged := VolleySim.new()
	flagged.reset(config)
	flagged.step(_idle(flagged))
	expect(not flagged.soft_body and flagged.state.players[0].ring_off.is_empty(), "the flag off = no ring, whatever the points")
	var soft := _sim(16)
	soft.step(_idle(soft))
	expect_eq(soft.state.players[0].ring_off.size(), 16, "soft blob has its ring")
	expect((soft.state.players[0].to_dict() as Dictionary).has("ro"), "and it is in the snapshot")


func test_landing_splats_and_keeps_area() -> void:
	var sim := _sim(32)
	var player := sim.state.players[0]
	player.y = 3.0
	player.vy = 0.0
	var landed := false
	var after := 0
	var lowest_top := INF
	var widest_side := -INF
	while after < 20 and sim.state.tick < 240:
		sim.step(_idle(sim))
		landed = landed or sim.is_on_floor(0)
		if landed:
			after += 1
			lowest_top = minf(lowest_top, player.ring_off[8])
			widest_side = maxf(widest_side, player.ring_off[0])
	expect(landed, "the blob lands")
	expect(lowest_top < -0.05, "the top is pushed down after landing (%.3f)" % lowest_top)
	expect(widest_side > 0.15, "the sides bulge out (%.3f)" % widest_side)
	var mean := 0.0
	for o in player.ring_off:
		mean += o
	mean /= float(player.ring_off.size())
	expect(absf(mean) < 1e-9, "the ring keeps its area (mean offset %s)" % str(mean))


func test_sagging_blob_sits_on_the_floor() -> void:
	var sim := _sim(32)
	for _t in 300:
		sim.step(_idle(sim))
	var player := sim.state.players[0]
	var shift := SimSoftBody.floor_shift(sim, player, true)
	expect(shift > 0.0, "a sagging bottom moves the body down (%.3f m)" % shift)
	var radius := sim.param("blob_radius")
	var lowest := INF
	for i in player.ring_off.size():
		lowest = minf(lowest, player.y - shift + sim.ring_ys[i] * radius * (1.0 + player.ring_off[i]))
	expect(absf(lowest) < 1e-9, "its lowest point touches the floor (%s)" % str(lowest))


func test_ball_meets_the_outline() -> void:
	var sim := _sim(32)
	var player := sim.state.players[0]
	player.y = 3.0 # in the air: no floor shift
	var radius := sim.param("blob_radius")
	var ball_radius := sim.param("ball_radius")
	var hit := SimSoftBody.contact(sim, player, false, player.x, player.y + radius + ball_radius * 0.5, ball_radius)
	expect(not hit.is_empty(), "a ball overlapping the top touches")
	expect(absf(float(hit[0])) < 0.2 and float(hit[1]) > 0.98, "normal points up (%.2f, %.2f)" % [hit[0], hit[1]])
	expect(float(hit[2]) > 0.0, "it is pushed out")
	var miss := SimSoftBody.contact(sim, player, false, player.x, player.y + radius + ball_radius + 0.05, ball_radius)
	expect(miss.is_empty(), "a ball just above does not touch")
	var high_y := player.y + radius + ball_radius * 0.9
	expect(not SimSoftBody.contact(sim, player, false, player.x, high_y, ball_radius).is_empty(), "a ball barely overlapping the round top touches")
	for i in player.ring_off.size():
		player.ring_off[i] = -0.3 * sim.ring_ys[i] * sim.ring_ys[i] # squashed: top and bottom pulled in
	expect(SimSoftBody.contact(sim, player, false, player.x, high_y, ball_radius).is_empty(), "the same ball misses a squashed blob")


func test_jelly_switches_live() -> void:
	var sim := _sim(0)
	var rigid := sim.save_state()
	sim.cfg["physics"]["soft_points"] = 16
	sim.step(_idle(sim))
	expect(sim.soft_body and sim.state.players[0].ring_off.size() == 16, "switched on mid-match: rings appear")
	sim.load_state(rigid)
	expect_eq(sim.state.players[0].ring_off.size(), 16, "a rigid snapshot loaded while jelly is on gets rings")
	sim.cfg["physics"]["soft_body"] = false
	sim.step(_idle(sim))
	expect(not sim.soft_body and sim.state.players[0].ring_off.is_empty(), "switched off: rings gone")


func test_save_load_mid_rally_with_soft_body() -> void:
	var sim := _sim(32)
	for t in 200:
		sim.step([{"x": 100 if (t / 20) % 2 == 0 else -100, "j": 1 if t % 37 < 10 else 0, "a": 0}, VolleySim.neutral_input()])
	var saved := sim.save_state()
	var copy := _sim(32)
	copy.load_state(saved)
	for t in 120:
		var inputs := [{"x": -100 if t % 30 < 15 else 100, "j": 1 if t % 23 < 8 else 0, "a": 0}, VolleySim.neutral_input()]
		sim.step(inputs)
		copy.step(inputs)
	expect_eq(copy.state_hash(), sim.state_hash(), "a loaded soft-body state plays on identically")
