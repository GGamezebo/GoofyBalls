extends TestCase

## Rules and physics of the deterministic sim: serve, scoring, match end, net, zones, jump.

const SETUP_PATH := "res://src/common/setups/local_2p.tres"


## Sim on the physics defaults (old movement, new mechanics off): each mechanic test sets the knobs
## it checks itself, so tuning Classic never breaks it.
func _new_sim(team_sizes: Array = [1, 1], seed_value: int = 42) -> VolleySim:
	return _make_sim(team_sizes, seed_value, true)


## Sim on the Classic preset as shipped (`physics_classic.tres`).
func _classic_sim() -> VolleySim:
	return _make_sim([1, 1], 42, false)


func _make_sim(team_sizes: Array, seed_value: int, physics_defaults: bool) -> VolleySim:
	var setup := load(SETUP_PATH) as MatchSetup
	var config := setup.to_sim_config()
	if physics_defaults:
		var physics := PhysicsPreset.new()
		physics.soft_body = false # rigid circle: the old blob these tests check
		config["physics"] = physics.to_dict()
	config["team_sizes"] = team_sizes
	config["seed"] = seed_value
	var sim := VolleySim.new()
	sim.reset(config)
	return sim


func _idle(sim: VolleySim) -> Array:
	var inputs: Array = []
	for _i in sim.player_count():
		inputs.append(VolleySim.neutral_input())
	return inputs


func test_serve_then_play() -> void:
	var sim := _new_sim()
	expect_eq(sim.state.phase, VolleySim.Phase.SERVE, "starts with a serve")
	var ball := sim.state.balls[0]
	expect(ball.frozen, "serve ball hangs")
	expect_eq(ball.y, 5.0, "serve height")
	var delay := int(sim.cfg["rules"]["serve_delay_ticks"])
	for _t in delay:
		sim.step(_idle(sim))
	expect_eq(sim.state.phase, VolleySim.Phase.PLAY, "play after the serve delay")
	expect(not sim.state.balls[0].frozen, "ball released")


func test_ball_on_floor_scores_for_other_team() -> void:
	var sim := _new_sim()
	var server := sim.state.serving_team
	# Move every blob far from the ball so the serve drops untouched on the server side.
	for _t in 1200:
		var inputs: Array = []
		for player in sim.state.players:
			var away := -100 if player.x > sim.state.balls[0].x else 100
			inputs.append({"x": -away, "j": 0, "a": 0})
		sim.step(inputs)
		if sim.state.point_serial > 0:
			break
	expect_eq(sim.state.point_serial, 1, "one point scored")
	var scores := sim.state.scores
	expect_eq(int(scores[1 - server]), 1, "the other team scored")
	expect_eq(int(scores[server]), 0, "server team did not score")
	expect_eq(sim.state.phase, VolleySim.Phase.POINT, "point pause")
	expect_eq(sim.state.serving_team, 1 - server, "scorer serves next")


func test_match_ends_at_win_score() -> void:
	var sim := _new_sim()
	var guard := 0
	while not sim.is_match_over() and guard < 60 * 60 * 10:
		var inputs: Array = []
		for player in sim.state.players:
			var away := -100 if player.x > sim.state.balls[0].x else 100
			inputs.append({"x": -away, "j": 0, "a": 0})
		sim.step(inputs)
		guard += 1
	expect(sim.is_match_over(), "match ended")
	var winner := sim.state.winner_team
	expect(winner == 0 or winner == 1, "winner set")
	expect_eq(sim.state.scores[winner], 7, "winner has 7")


func test_net_stops_low_ball() -> void:
	var sim := _new_sim()
	var ball := sim.state.balls[0]
	sim.state.phase = VolleySim.Phase.PLAY
	ball.frozen = false
	ball.x = -2.0
	ball.y = 1.0
	ball.vx = 30.0
	ball.vy = 0.0
	# Park the blobs far away so only the net can touch the ball.
	for player in sim.state.players:
		player.x = -6.0 if player.team == 0 else 6.0
	var crossed := false
	for _t in 30:
		sim.step(_idle(sim))
		if sim.state.balls[0].x > 0.0 and sim.state.balls[0].y < 2.4:
			crossed = true
	expect(not crossed, "a low fast ball never tunnels through the net")


func test_players_stay_in_their_zone() -> void:
	var sim := _new_sim()
	for _t in 240:
		sim.step([{"x": 100, "j": 0, "a": 0}, {"x": -100, "j": 0, "a": 0}])
	var limits0 := sim.player_limits(0)
	var limits1 := sim.player_limits(1)
	expect(sim.state.players[0].x <= float(limits0[1]) + 0.0001, "team 0 stops before the net")
	expect(sim.state.players[1].x >= float(limits1[0]) - 0.0001, "team 1 stops before the net")
	expect(float(limits0[1]) < 0.0 and float(limits1[0]) > 0.0, "net gap on both sides")


func test_friction_always_still_reaches_top_speed() -> void:
	var top := PhysicsPreset.new().move_speed
	expect(absf(_run_speed(true, 110.0, 65.0) - top) < 0.0001, "accel above friction reaches top speed")
	expect(_run_speed(true, 45.0, 65.0) <= 45.0 * VolleySim.DT + 0.0001,
		"friction above accel: speed never builds past one tick of accel")
	expect(absf(_run_speed(false, 45.0, 65.0) - top) < 0.0001, "off: friction only with the stick released")


## Floor speed of player 0 after half a second of holding right (stays clear of the net).
func _run_speed(always: bool, accel: float, friction: float) -> float:
	var sim := _new_sim()
	sim.cfg["physics"]["friction_always"] = always
	sim.cfg["physics"]["ground_accel"] = accel
	sim.cfg["physics"]["ground_friction"] = friction
	sim.state.players[0].x = float(sim.player_limits(0)[0])
	for _t in 30:
		sim.step([{"x": 100, "j": 0, "a": 0}, VolleySim.neutral_input()])
	return sim.state.players[0].vx


func test_jump_apex() -> void:
	var held := _jump_top(90)
	var tap := _jump_top(1)
	expect(held > 2.5 and held < 4.5, "held jump apex 2.5..4.5 m (got %.2f)" % held)
	expect(tap < held - 0.5, "tap = short hop (%.2f vs %.2f)" % [tap, held])


## Classic as shipped: a held jump vs a tap.
func _jump_top(hold_ticks: int) -> float:
	var sim := _classic_sim()
	var top := 0.0
	for t in 90:
		sim.step([{"x": 0, "j": 1 if t < hold_ticks and not (t > 0 and sim.is_on_floor(0)) else 0, "a": 0}, VolleySim.neutral_input()])
		top = maxf(top, sim.state.players[0].y)
	expect(sim.is_on_floor(0), "lands again")
	return top


func test_blob_sticks_to_outer_wall_not_net() -> void:
	var sim := _new_sim()
	# Plain wall: stick by pushing into it, capped slide from the first touch.
	sim.cfg["physics"]["wall_stick_axis"] = 0.3
	sim.cfg["physics"]["wall_decel"] = 0.0
	var player := sim.state.players[0]
	var limits := sim.player_limits(0)
	player.x = float(limits[0])
	player.y = 3.0
	player.vy = -6.0
	sim.step([{"x": -100, "j": 0, "a": 0}, VolleySim.neutral_input()])
	player = sim.state.players[0]
	expect_eq(player.cling, -1, "clings to the back wall")
	expect(player.vy >= -sim.param("wall_slide_max_speed") - 0.001, "slides down slowly")
	sim.step([{"x": -100, "j": 1, "a": 0}, VolleySim.neutral_input()])
	player = sim.state.players[0]
	expect(player.vy > 0.0 and player.vx > 0.0, "wall jump goes up and away")

	player.x = float(limits[1])
	player.y = 3.0
	player.vy = -6.0
	sim.step([{"x": 100, "j": 0, "a": 0}, VolleySim.neutral_input()])
	expect_eq(sim.state.players[0].cling, 0, "the net never sticks")


func test_wall_brake_hang_slide() -> void:
	# Jumps onto the wall rising: sticks without pushing, brakes to a stop, hangs, slides.
	var sim := _wall_sim()
	var player := sim.state.players[0]
	player.x = float(sim.player_limits(0)[0])
	player.y = 3.0
	player.vy = 5.0
	sim.step(_idle(sim))
	expect_eq(sim.state.players[0].cling, -1, "sticks on touch without pushing into the wall")
	var brake := sim.param("wall_decel") * VolleySim.DT
	var last := sim.state.players[0].vy
	var braking := 0
	while sim.state.players[0].vy > 0.0 and braking < 60:
		sim.step(_idle(sim))
		var vy := sim.state.players[0].vy
		expect(absf((last - vy) - brake) < 0.0001 or vy == 0.0, "brakes the rise by wall_decel (%.3f → %.3f)" % [last, vy])
		last = vy
		braking += 1
	expect(braking > 3, "keeps rising a little on the wall (%d ticks)" % braking)
	var stopped := 1 # the tick it reached 0
	for _t in 30:
		sim.step(_idle(sim))
		if sim.state.players[0].vy != 0.0:
			break
		stopped += 1
	expect_eq(stopped, 6, "hangs wall_hang_time")
	expect(absf(sim.state.players[0].vy + sim.param("wall_accel") * VolleySim.DT) < 0.0001, "then slides speeding up by wall_accel")
	for _t in 60:
		sim.step(_idle(sim))
	expect_eq(sim.state.players[0].vy, -sim.param("wall_slide_max_speed"), "slides no faster than wall_slide_max_speed")
	expect_eq(sim.state.players[0].cling, -1, "still stuck while sliding")

	# Saved and loaded in the middle of the hang: the same future.
	sim = _stuck_hanging()
	var saved := sim.save_state()
	for _t in 20:
		sim.step(_idle(sim))
	var straight := sim.state_hash()
	sim.load_state(saved)
	for _t in 20:
		sim.step(_idle(sim))
	expect_eq(sim.state_hash(), straight, "save / load mid wall hang changes nothing")

	# Pushing away from the wall lets go.
	sim = _stuck_hanging()
	sim.step([{"x": 100, "j": 0, "a": 0}, VolleySim.neutral_input()])
	expect_eq(sim.state.players[0].cling, 0, "pushing away from the wall lets go")

	# Falling onto the wall brakes the fall too.
	sim = _wall_sim()
	player = sim.state.players[0]
	player.x = float(sim.player_limits(0)[0])
	player.y = 4.0
	player.vy = -6.0
	sim.step(_idle(sim))
	var falling := sim.state.players[0].vy
	sim.step(_idle(sim))
	expect(sim.state.players[0].vy > falling, "a fall onto the wall is braked (%.2f → %.2f)" % [falling, sim.state.players[0].vy])
	for _t in 30:
		sim.step(_idle(sim))
		if sim.state.players[0].vy == 0.0:
			break
	expect_eq(sim.state.players[0].vy, 0.0, "the fall stops on the wall")
	expect(not sim.is_on_floor(0), "stopped before the floor")


func test_wall_holds_and_never_climbs() -> void:
	# A small push away from the wall, still inside wall_stick_axis, keeps the blob on it.
	var sim := _stuck_hanging()
	for _t in 10:
		sim.step([{"x": 15, "j": 0, "a": 0}, VolleySim.neutral_input()])
	expect_eq(sim.state.players[0].cling, -1, "a small push away (inside wall_stick_axis) stays stuck")

	# No brake (wall_decel 0) but a slide accel: rising onto the wall still slows by gravity.
	sim = _wall_sim()
	sim.cfg["physics"]["wall_decel"] = 0.0
	_rise_onto_back_wall(sim)
	var before := sim.state.players[0].vy
	sim.step(_idle(sim))
	var slowed := before - sim.state.players[0].vy
	expect(slowed >= sim.param("gravity") * VolleySim.DT - 0.0001, "rising on the wall slows by gravity, not wall_accel (%.3f)" % slowed)

	# The brake turned off mid-touch (live tuning, buffs): slides instead of rising forever.
	sim = _wall_sim()
	_rise_onto_back_wall(sim)
	expect_eq(sim.state.players[0].wall_phase, SimPlayer.WallPhase.DECEL, "braking")
	sim.cfg["physics"]["wall_decel"] = 0.0
	sim.step(_idle(sim))
	expect_eq(sim.state.players[0].wall_phase, SimPlayer.WallPhase.SLIDE, "brake off mid-touch: slides")


## Blob 0 touches the back wall rising at 5 m/s and sticks.
func _rise_onto_back_wall(sim: VolleySim) -> void:
	var player := sim.state.players[0]
	player.x = float(sim.player_limits(0)[0])
	player.y = 3.0
	player.vy = 5.0
	sim.step(_idle(sim))
	expect_eq(sim.state.players[0].cling, -1, "stuck to the back wall")


func test_wall_jump_force_follows_the_stick() -> void:
	var base := 5.5
	var force := 3.0
	expect_eq(_wall_jump_vx(0, base, force), base, "stick released: wall_jump_force_base_x away from the wall")
	expect_eq(_wall_jump_vx(100, base, force), base + force, "pushing away: further")
	expect_eq(_wall_jump_vx(-100, base, force), base - force, "pushing toward the wall: shorter")


## Sideways speed right after a wall jump off the back (left) wall with the stick at `x`.
func _wall_jump_vx(x: int, base: float, force: float) -> float:
	var sim := _stuck_hanging()
	sim.cfg["physics"]["wall_jump_force_base_x"] = base
	sim.cfg["physics"]["wall_jump_force_x"] = force
	sim.step([{"x": x, "j": 1, "a": 0}, VolleySim.neutral_input()])
	expect(sim.state.players[0].vy > 0.0, "wall jump goes up")
	return sim.state.players[0].vx


## Designer wall: sticks on touch, brakes 30 m/s², hangs 6 ticks, slides speeding up 6 m/s² to 2 m/s.
func _wall_sim() -> VolleySim:
	var sim := _new_sim()
	var physics: Dictionary = sim.cfg["physics"]
	physics["wall_stick_axis"] = -0.3
	physics["wall_decel"] = 30.0
	physics["wall_hang_time"] = 6.0 / float(VolleySim.TICK_RATE)
	physics["wall_accel"] = 6.0
	physics["wall_slide_max_speed"] = 2.0
	return sim


## Blob 0 stuck to the back wall, hanging (stopped).
func _stuck_hanging() -> VolleySim:
	var sim := _wall_sim()
	var player := sim.state.players[0]
	player.x = float(sim.player_limits(0)[0])
	player.y = 3.0
	player.vy = 0.0
	for _t in 3:
		sim.step(_idle(sim))
	expect(sim.state.players[0].cling == -1 and sim.state.players[0].vy == 0.0, "hangs on the wall")
	return sim


func test_wall_jump_grace_after_letting_go() -> void:
	expect(not _wall_jump_after_let_go(0, 1), "no grace: a late press is not a wall jump")
	expect(_wall_jump_after_let_go(6, 1), "grace 6: a press 2 ticks after letting go still wall-jumps")
	expect(_wall_jump_after_let_go(6, 5), "grace 6: the 6th tick still counts")
	expect(not _wall_jump_after_let_go(6, 6), "grace 6: the 7th tick is too late")

	var sim := _new_sim()
	sim.cfg["physics"]["wall_jump_grace_time"] = 0.1
	var player := sim.state.players[0]
	player.wall_grace = 6
	player.wall_grace_side = -1
	sim.step(_idle(sim))
	expect_eq(sim.state.players[0].wall_grace, 0, "standing on the floor clears the wall grace")


## Sticks to the back wall, lets go, waits `wait` more ticks, then presses jump: wall jump?
## `grace` in ticks (the knob is in seconds).
func _wall_jump_after_let_go(grace: int, wait: int) -> bool:
	var sim := _new_sim()
	sim.cfg["physics"]["wall_jump_grace_time"] = float(grace) / float(VolleySim.TICK_RATE)
	var player := sim.state.players[0]
	player.x = float(sim.player_limits(0)[0])
	player.y = 3.5
	player.vy = 0.0
	sim.step([{"x": -100, "j": 0, "a": 0}, VolleySim.neutral_input()])
	expect_eq(sim.state.players[0].cling, -1, "sticks before letting go")
	for _t in wait + 1:
		sim.step([{"x": 100, "j": 0, "a": 0}, VolleySim.neutral_input()])
	sim.step([{"x": 100, "j": 1, "a": 0}, VolleySim.neutral_input()])
	return sim.state.players[0].vy > 0.0


func test_jump_buffer_floor_and_wall() -> void:
	for to_wall in [false, true]:
		var where := "wall" if to_wall else "floor"
		expect(_buffered_jump(4, 0, to_wall), "%s: a press on the touch tick jumps" % where)
		expect(_buffered_jump(4, 4, to_wall), "%s: buffer 4: a press 4 ticks early still jumps" % where)
		expect(not _buffered_jump(4, 5, to_wall), "%s: buffer 4: 5 ticks early is lost" % where)
		expect(not _buffered_jump(0, 1, to_wall), "%s: no buffer: an early press is lost" % where)


## A jump tapped `before` ticks ahead of the first tick the blob can jump (standing on the floor
## or stuck to the back wall), with a `buffer`-tick jump buffer: does it still jump?
func _buffered_jump(buffer: int, before: int, to_wall: bool) -> bool:
	var contact := -1
	var probe := _buffer_sim(buffer, to_wall)
	for t in 60:
		probe.step([_buffer_input(to_wall, false), VolleySim.neutral_input()])
		if _buffer_touching(probe, to_wall):
			contact = t + 1
			break
	expect(contact > before, "reaches the %s after the press" % ("wall" if to_wall else "floor"))
	var sim := _buffer_sim(buffer, to_wall)
	for t in contact + 3:
		sim.step([_buffer_input(to_wall, t == contact - before), VolleySim.neutral_input()])
		if sim.state.players[0].vy > 0.0:
			return true
	return false


## Blob 0 high in the air: above the floor, or 0.3 m from the back wall.
func _buffer_sim(buffer: int, to_wall: bool) -> VolleySim:
	var sim := _new_sim()
	sim.cfg["physics"]["jump_buffer_time"] = float(buffer) / float(VolleySim.TICK_RATE)
	var player := sim.state.players[0]
	player.y = 3.0 if to_wall else 1.5
	if to_wall:
		player.x = float(sim.player_limits(0)[0]) + 0.3
	return sim


func _buffer_input(to_wall: bool, jump: bool) -> Dictionary:
	return {"x": -100 if to_wall else 0, "j": 1 if jump else 0, "a": 0}


func _buffer_touching(sim: VolleySim, to_wall: bool) -> bool:
	return sim.state.players[0].cling != 0 if to_wall else sim.is_on_floor(0)


func test_jump_hold_keeps_rise_speed() -> void:
	expect_eq(_held_rise_ticks(5, 30), 5, "held: rises at jump_velocity for jump_hold_time")
	expect_eq(_held_rise_ticks(5, 2), 2, "released early: the held rise stops at once")
	expect_eq(_held_rise_ticks(0, 30), 0, "jump_hold_time 0: gravity from the take-off tick")
	expect(_jump_top_with_hold(5) > _jump_top_with_hold(0) + 0.4, "a held rise jumps higher")


## Ticks the blob rises at exactly `jump_velocity` with a `hold_time`-tick held rise while the
## jump is held for `held` ticks.
func _held_rise_ticks(hold_time: int, held: int) -> int:
	var sim := _hold_sim(hold_time)
	var rise := sim.param("jump_velocity")
	var count := 0
	for t in 30:
		sim.step([{"x": 0, "j": 1 if t < held else 0, "a": 0}, VolleySim.neutral_input()])
		if sim.state.players[0].vy == rise:
			count += 1
	return count


func test_jump_release_cuts_to_short_hop() -> void:
	# Held: rises at jump_velocity for the whole jump_hold_time, as before.
	var sim := _short_hop_sim()
	for _t in 20:
		sim.step([{"x": 0, "j": 1, "a": 0}, VolleySim.neutral_input()])
		expect_eq(sim.state.players[0].vy, 9.0, "held: rises at jump_velocity")

	# Let go during the held rise: the speed drops to jump_velocity_initial, then gravity.
	sim = _short_hop_sim()
	for t in 4:
		sim.step([{"x": 0, "j": 1 if t < 3 else 0, "a": 0}, VolleySim.neutral_input()])
	expect(sim.state.players[0].vy < 3.0, "released: cut to jump_velocity_initial, gravity on it")

	expect(_jump_top_held(_short_hop_sim(), 3) + 1.0 < _jump_top_held(_short_hop_sim(), 60),
		"tap = low hop, held = high jump")
	var plain := _short_hop_sim()
	plain.cfg["physics"]["jump_velocity_initial"] = 9.0
	expect(_jump_top_held(_short_hop_sim(), 3) + 0.5 < _jump_top_held(plain, 3),
		"jump_velocity_initial = jump_velocity: release keeps the speed (off)")


func _short_hop_sim() -> VolleySim:
	var sim := _hold_sim(30)
	sim.cfg["physics"]["jump_velocity_initial"] = 3.0
	sim.cfg["physics"]["jump_velocity"] = 9.0
	sim.cfg["physics"]["jump_peak_time"] = 0.0
	return sim


## Top of a floor jump with the jump held for `held` ticks.
func _jump_top_held(sim: VolleySim, held: int) -> float:
	var top := 0.0
	for t in 90:
		sim.step([{"x": 0, "j": 1 if t < held else 0, "a": 0}, VolleySim.neutral_input()])
		top = maxf(top, sim.state.players[0].y)
	return top


func _jump_top_with_hold(hold_time: int) -> float:
	var sim := _hold_sim(hold_time)
	var top := 0.0
	for t in 50:
		sim.step([{"x": 0, "j": 1, "a": 0}, VolleySim.neutral_input()])
		top = maxf(top, sim.state.players[0].y)
	return top


func _hold_sim(hold_time: int) -> VolleySim:
	var sim := _new_sim()
	sim.cfg["physics"]["jump_hold_time"] = float(hold_time) / float(VolleySim.TICK_RATE)
	return sim


func test_apex_hang_while_held() -> void:
	expect_eq(_count_hang(_peak_sim(6), 50), 6, "held: hangs jump_peak_time at the top")
	expect_eq(_count_hang(_peak_sim(0), 50), 0, "jump_peak_time 0: no hang")
	expect_eq(_count_hang(_peak_sim(6), 1), 0, "tap: no hang")

	# Let go during the hang: falls on that very tick.
	var sim := _peak_sim(6)
	var hung := 0
	for _t in 60:
		var held := hung < 2
		sim.step([{"x": 0, "j": 1 if held else 0, "a": 0}, VolleySim.neutral_input()])
		if not held:
			expect(sim.state.players[0].vy < 0.0, "released mid-hang: falls at once")
			break
		if _hanging(sim):
			hung += 1
	expect_eq(hung, 2, "hung before letting go")

	# The air steering at the top is scaled by jump_hang_accel_mult.
	sim = _peak_sim(6)
	sim.cfg["physics"]["jump_hang_accel_mult"] = 0.0
	var steered := 0
	for _t in 60:
		var at_top := _hanging(sim)
		sim.step([{"x": 100 if at_top else 0, "j": 1, "a": 0}, VolleySim.neutral_input()])
		if at_top:
			expect_eq(sim.state.players[0].vx, 0.0, "no steering during the hang (mult 0)")
			steered += 1
			if steered == 3:
				break
	expect_eq(steered, 3, "steered during the hang")

	# A wall jump hangs at its top too.
	sim = _peak_sim(6)
	var player := sim.state.players[0]
	player.x = float(sim.player_limits(0)[0])
	player.y = 3.0
	sim.step([{"x": -100, "j": 0, "a": 0}, VolleySim.neutral_input()])
	expect_eq(sim.state.players[0].cling, -1, "stuck before the wall jump")
	expect_eq(_count_hang(sim, 50), 6, "wall jump: hangs at the top while held")


func _peak_sim(peak: int) -> VolleySim:
	var sim := _new_sim()
	sim.cfg["physics"]["jump_peak_time"] = float(peak) / float(VolleySim.TICK_RATE)
	return sim


## Steps with the jump held for `held` ticks; returns the ticks spent hanging in the air.
func _count_hang(sim: VolleySim, held: int) -> int:
	var count := 0
	for t in 70:
		sim.step([{"x": 0, "j": 1 if t < held else 0, "a": 0}, VolleySim.neutral_input()])
		if _hanging(sim):
			count += 1
	return count


func _hanging(sim: VolleySim) -> bool:
	return sim.state.players[0].vy == 0.0 and not sim.is_on_floor(0)


func test_fall_gravity_and_fall_cap() -> void:
	var plain := _air_ticks(_new_sim(), 90)
	var heavy := _new_sim()
	heavy.cfg["physics"]["fall_gravity_mult"] = 2.0
	var heavy_ticks := _air_ticks(heavy, 90)
	expect(heavy_ticks < plain, "heavier fall lands sooner (%d vs %d ticks)" % [heavy_ticks, plain])

	var sim := _new_sim()
	sim.cfg["physics"]["fall_speed_max"] = 3.0
	sim.state.players[0].y = 4.0
	var fastest := 0.0
	for _t in 40:
		sim.step(_idle(sim))
		fastest = minf(fastest, sim.state.players[0].vy)
	expect(fastest >= -3.0 - 0.0001, "fall speed capped at fall_speed_max (got %.2f)" % fastest)
	expect(fastest < -2.9, "the cap is actually reached")


func test_jump_hang_near_the_top() -> void:
	var plain_held := _air_ticks(_new_sim(), 90)
	var held := _air_ticks(_hang_sim(), 90)
	expect(held > plain_held + 5, "held jump floats at the top (%d vs %d ticks)" % [held, plain_held])
	# Released right at the top (default jump: apex after ~32 ticks): still floats, held or not.
	var plain_top := _air_ticks(_new_sim(), 32)
	var released_top := _air_ticks(_hang_sim(), 32)
	expect(released_top > plain_top + 5,
		"released at the top still floats (%d vs %d ticks)" % [released_top, plain_top])

	var sim := _hang_sim()
	sim.cfg["physics"]["jump_hang_accel_mult"] = 0.0
	var player := sim.state.players[0]
	player.y = 3.0
	player.vy = 0.0
	player.jump_held = true
	sim.step([{"x": 100, "j": 1, "a": 0}, VolleySim.neutral_input()])
	expect_eq(sim.state.players[0].vx, 0.0, "jump_hang_accel_mult scales the air steering at the top")


func _hang_sim() -> VolleySim:
	var sim := _new_sim()
	sim.cfg["physics"]["jump_hang_speed_threshold"] = 3.0
	sim.cfg["physics"]["jump_hang_gravity_mult"] = 0.3
	return sim


## Ticks from the jump to landing, jump held for `hold_ticks`.
func _air_ticks(sim: VolleySim, hold_ticks: int) -> int:
	for t in 300:
		sim.step([{"x": 0, "j": 1 if t < hold_ticks else 0, "a": 0}, VolleySim.neutral_input()])
		if t > 0 and sim.is_on_floor(0):
			return t
	return 300


func test_run_accel_decel_friction() -> void:
	var sim := _new_sim()
	sim.cfg["physics"]["ground_decel"] = 600.0
	sim.cfg["physics"]["ground_friction"] = 6.0
	sim.state.players[0].vx = 6.0
	sim.step(_idle(sim))
	expect(absf(sim.state.players[0].vx - 5.9) < 0.001, "released stick brakes with ground_friction")
	sim.state.players[0].vx = 6.0
	sim.step([{"x": -100, "j": 0, "a": 0}, VolleySim.neutral_input()])
	expect(absf(sim.state.players[0].vx + 4.0) < 0.001, "stick against the motion brakes with ground_decel")

	var air := _new_sim()
	air.cfg["physics"]["air_max_speed"] = 2.0
	var player := air.state.players[0]
	player.y = 3.0
	player.vy = 5.0
	player.jump_held = true
	for _t in 20:
		air.step([{"x": 100, "j": 1, "a": 0}, VolleySim.neutral_input()])
	expect(absf(air.state.players[0].vx - 2.0) < 0.001, "air steering tops out at air_max_speed")


func test_three_team_geometry() -> void:
	var sim := _new_sim([1, 1, 1])
	expect_eq(sim.state.zones.size(), 3, "three zones")
	expect_eq(sim.state.nets.size(), 2, "two nets")
	for i in 3:
		var player := sim.state.players[i]
		var zone := sim.state.zones[i]
		expect(player.x > zone.x_min and player.x < zone.x_max, "player %d starts in its zone" % i)


func test_two_by_two_spreads_players() -> void:
	var sim := _new_sim([2, 2])
	expect_eq(sim.player_count(), 4, "four players")
	var a := sim.state.players[0].x
	var b := sim.state.players[1].x
	expect(absf(a - b) > 1.0, "teammates start apart")


func test_tar_ball_sticks_then_launches() -> void:
	var sim := _new_sim()
	var stick_ticks := int(sim.cfg["physics"]["ball_stick_ticks"])
	var ball := sim.state.balls[0]
	var blob := sim.state.players[0]
	sim.state.phase = VolleySim.Phase.PLAY
	ball.frozen = false
	ball.x = blob.x + 0.1
	ball.y = blob.y + 1.0
	ball.vx = 0.0
	ball.vy = -6.0
	var touched_at := -1
	for t in 20:
		sim.step(_idle(sim))
		ball = sim.state.balls[0]
		if touched_at < 0 and sim.state.touch_serial > 0:
			touched_at = t
			expect_eq(ball.stick, stick_ticks, "ball sticks on the touch")
			expect(ball.impact_serial > 0, "touch squishes the ball")
		if touched_at >= 0 and t == touched_at + stick_ticks:
			break
	expect(touched_at >= 0, "blob touched the ball")
	expect_eq(ball.stick, 0, "stick runs out")
	expect(ball.vy > 0.0, "ball launched upwards")
	expect_eq(sim.state.touch_count, 1, "one touch for the whole stick")


func test_wall_bounce_is_soft_and_grips() -> void:
	var sim := _new_sim()
	var ball := sim.state.balls[0]
	sim.state.phase = VolleySim.Phase.PLAY
	ball.frozen = false
	var limit := float(sim.cfg["arena"]["half_width"]) - sim.param("ball_radius")
	ball.x = limit - 0.05
	ball.y = 4.0
	ball.vx = 10.0
	ball.vy = 5.0
	for player in sim.state.players:
		player.x = -6.0 if player.team == 0 else 3.0
	sim.step(_idle(sim))
	ball = sim.state.balls[0]
	expect(ball.vx < 0.0 and absf(ball.vx) <= 10.0 * sim.param("ball_bounce") + 0.01, "bounced back softer")
	expect(ball.vy < 5.0 * (1.0 - sim.param("ball_grip")) + 0.01, "wall grip slows the slide")
