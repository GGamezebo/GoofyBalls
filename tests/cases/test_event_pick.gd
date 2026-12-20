extends TestCase

## Event pick after a goal (`EventPickPhase`, `EventPool`): the pick follows a point and freezes
## the world; confirm and timer apply the event to the scoring team; a repeat pick levels it up;
## a top-level event leaves the player's pool; an empty pool skips the pick; level numbers reach
## modifiers (`value_key`) and blocks (`level_keys`, the UFO); save / load mid-pick; the bot picks;
## the menu «Бафы» switch turns the pick off only in its own match; an own goal gives no pick; a
## pick is used up until the player's team scores; a skipped pick is logged with its reason.

const SETUP_PATH := "res://src/common/setups/local_2p.tres"
const CATALOG_PATH := "res://src/game/scenes/game/volley_sim/buffs/buff_catalog.tres"
const SWITCH_SETUPS: Array[String] = [
	"res://src/common/setups/vs_ai.tres", "res://src/common/setups/local_2p.tres",
	"res://src/common/setups/online_1v1.tres",
]
const UFO := 24
const UFO_SHIP := 103
const ROCKET := 104


## Only the event pick among the buff rules; `rules` overrides before the match starts.
func _sim(catalog: BuffCatalog, rules: Dictionary = {}) -> VolleySim:
	var setup := (load(SETUP_PATH) as MatchSetup).duplicate(true) as MatchSetup
	setup.match_seed = 11
	var config := setup.to_sim_config()
	var base := {
		"pickups_enabled": false, "env_enabled": false, "themes_enabled": false,
		"self_destruct_enabled": false, "passives_enabled": false, "event_pick_enabled": true, "win_score": 99,
	}
	base.merge(rules, true)
	(config["rules"] as Dictionary).merge(base, true)
	var sim := VolleySim.new()
	sim.reset(config, catalog)
	return sim


func _catalog() -> BuffCatalog:
	var catalog := load(CATALOG_PATH) as BuffCatalog
	catalog.rebuild()
	return catalog


func _idle(sim: VolleySim, ticks: int, inputs: Array = []) -> void:
	var step_inputs := inputs if not inputs.is_empty() else [VolleySim.neutral_input(), VolleySim.neutral_input()]
	for _t in ticks:
		sim.step(step_inputs)


## Idle blobs until the phase is `phase` (they lose points by themselves); false = never came.
func _until(sim: VolleySim, phase: VolleySim.Phase, limit: int = 60 * 60) -> bool:
	for _t in limit:
		if sim.state.phase == phase:
			return true
		_idle(sim, 1)
	return sim.state.phase == phase


## Like `_until(EVENT_PICK)`, but every point counts as a real goal: idle blobs often let the
## ball drop on their own side untouched by the other team (an own goal, no pick).
func _until_pick(sim: VolleySim, limit: int = 60 * 60) -> bool:
	for _t in limit:
		if sim.state.phase == VolleySim.Phase.EVENT_PICK:
			return true
		if sim.state.phase == VolleySim.Phase.POINT:
			sim.state.rally_teams = _all_teams(sim)
		_idle(sim, 1)
	return sim.state.phase == VolleySim.Phase.EVENT_PICK


func _all_teams(sim: VolleySim) -> int:
	return (1 << sim.team_count()) - 1


## Next rally: team `losing_team` lets the ball in, teams in `touched` (bits) touched it.
func _point(sim: VolleySim, losing_team: int, touched: int) -> bool:
	if not _until(sim, VolleySim.Phase.PLAY):
		return false
	sim.state.rally_teams = touched
	sim.lose_rally(losing_team, VolleySim.Reason.FLOOR)
	return sim.state.phase == VolleySim.Phase.POINT


## After a point: idle until the next serve; true = a pick came first (it is then confirmed).
func _pick_after_point(sim: VolleySim) -> bool:
	var picked := false
	for _t in 400:
		if sim.state.phase == VolleySim.Phase.EVENT_PICK:
			picked = true
			_idle(sim, 1, _pick_input(sim, 1, true))
			continue
		if sim.state.phase == VolleySim.Phase.SERVE:
			return picked
		_idle(sim, 1)
	return picked


## Input of the picking player (`e` 1…n, `c` 0/1) next to a neutral one.
func _pick_input(sim: VolleySim, offer: int, confirm: bool) -> Array:
	var inputs: Array = [VolleySim.neutral_input(), VolleySim.neutral_input()]
	inputs[sim.state.pick_player] = {"x": 0, "j": 0, "a": 0, "e": offer, "c": 1 if confirm else 0}
	return inputs


func _bodies(sim: VolleySim) -> Array:
	var out: Array = []
	for player in sim.state.players:
		out.append([player.x, player.y, player.vx, player.vy])
	var ball := sim.state.balls[0]
	out.append([ball.x, ball.y, ball.vx, ball.vy])
	return out


func test_pick_follows_a_point_and_freezes_the_world() -> void:
	var catalog := _catalog()
	var sim := _sim(catalog)
	EventPool.apply(sim, 0, UFO, 1) # a running event: it must not age while the world stands still
	sim.state.pick_ready[0] = true # that pick only set the event up: player 0 may still pick
	expect(_until(sim, VolleySim.Phase.POINT), "a point happens")
	sim.state.rally_teams = _all_teams(sim)
	expect(_until(sim, VolleySim.Phase.EVENT_PICK, 200), "the pick follows the point pause")
	var state := sim.state
	expect(state.pick_player >= 0, "somebody picks")
	expect(state.players[state.pick_player].team != state.point_team, "the team that let the ball in picks")
	expect_eq(state.pick_team, state.players[state.pick_player].team, "picking team")
	expect_eq(state.pick_offers.size(), 3, "three offers")
	var pool_ids: Array[int] = []
	for def in EventPool.pool(catalog):
		pool_ids.append(def.id)
	var seen := {}
	for def_id in state.pick_offers:
		expect(pool_ids.has(def_id), "offer %d is an event of the pool" % def_id)
		expect(not seen.has(def_id), "offers differ")
		seen[def_id] = true
	var bodies := _bodies(sim)
	var ages: Array = state.buffs.map(func(buff: SimBuff) -> int: return buff.age)
	var hazards := state.hazards.size()
	var tick := state.tick
	_idle(sim, 120)
	expect_eq(state.phase, VolleySim.Phase.EVENT_PICK, "still picking")
	expect_eq(_bodies(sim), bodies, "blobs and ball stand still")
	expect_eq(state.buffs.map(func(buff: SimBuff) -> int: return buff.age), ages, "buffs do not age")
	expect_eq(state.hazards.size(), hazards, "no new world objects")
	expect_eq(state.tick, tick + 120, "ticks go on")


func test_confirm_applies_the_event_to_the_scorer() -> void:
	var sim := _sim(_catalog())
	expect(_until_pick(sim), "pick")
	var state := sim.state
	var chooser := state.pick_player
	var scorer := state.point_team
	var picked := state.pick_offers[1]
	_idle(sim, 5, _pick_input(sim, 2, false))
	expect_eq(state.pick_choice, 1, "the second offer is picked")
	expect_eq(state.phase, VolleySim.Phase.EVENT_PICK, "picking alone does not close the window")
	_idle(sim, 1, _pick_input(sim, 2, true))
	expect_eq(state.phase, VolleySim.Phase.SERVE, "confirm → serve")
	expect_eq(state.pick_team, -1, "the pick is over")
	var buff := sim.buffs.find_buff(picked, SimBuff.Target.TEAM, scorer)
	expect(buff != null, "the event runs on the scoring team")
	if buff != null:
		expect_eq(buff.level, 1, "level 1")
		expect_eq(buff.source, chooser, "picked by the chooser")
		expect_eq(buff.left, -1, "until the match ends")
	expect_eq(EventPool.level_of(state, chooser, picked), 1, "the chooser's pool knows it")
	expect(sim.buffs.find_buff(picked, SimBuff.Target.TEAM, 1 - scorer) == null, "the chooser's team is spared")


func test_timer_applies_the_choice_or_a_random_offer() -> void:
	var sim := _sim(_catalog())
	expect(_until_pick(sim), "pick")
	var time := sim.buffs.ticks(sim.param("event_pick_time"))
	var picked := sim.state.pick_offers[2]
	_idle(sim, time - 2, _pick_input(sim, 3, false))
	expect_eq(sim.state.phase, VolleySim.Phase.EVENT_PICK, "still picking before the timer ends")
	_idle(sim, 2)
	expect_eq(sim.state.phase, VolleySim.Phase.SERVE, "the timer closes the pick")
	expect(sim.buffs.find_buff(picked, SimBuff.Target.TEAM, sim.state.point_team) != null, "the picked offer applies")
	# Next point, nobody picks: one of the offers applies anyway.
	expect(_until_pick(sim), "second pick")
	var offers := sim.state.pick_offers.duplicate()
	var team := sim.state.point_team
	_idle(sim, time + 1)
	expect(sim.state.pick_choice >= 0, "a random offer was taken")
	var applied: int = offers[sim.state.pick_choice] if sim.state.pick_choice >= 0 else -1
	var running := false
	for buff in sim.state.buffs:
		running = running or (buff.def == applied and buff.target_kind == SimBuff.Target.TEAM and buff.target == team)
	expect(running, "the random offer runs on the scoring team")


func test_repeat_pick_levels_up_and_top_level_leaves_the_pool() -> void:
	var sim := _sim(_catalog())
	var first := EventPool.apply(sim, 1, UFO, 0)
	var second := EventPool.apply(sim, 1, UFO, 0)
	expect(first == second, "one event, not a second copy")
	expect_eq(second.level, 2, "level 2")
	expect_eq(EventPool.level_of(sim.state, 1, UFO), 2, "player 1 has it at level 2")
	expect_eq(EventPool.level_of(sim.state, 0, UFO), 0, "player 0's pool is its own")
	expect(EventPool.available(sim, 1).has(UFO), "below the top it is still offered")
	EventPool.apply(sim, 1, UFO, 0)
	EventPool.apply(sim, 1, UFO, 0)
	expect_eq(second.level, sim.param_i("event_max_level"), "level 4")
	expect(not EventPool.available(sim, 1).has(UFO), "at the top it leaves player 1's pool")
	expect(EventPool.available(sim, 0).has(UFO), "player 0 still has it")
	for _k in 20:
		expect(not EventPool.draw_offers(sim, 1).has(UFO), "never offered again")


func test_empty_pool_skips_the_pick() -> void:
	var catalog := _catalog()
	var sim := _sim(catalog)
	var top := sim.param_i("event_max_level")
	for player in 2:
		for def in EventPool.pool(catalog):
			for _k in top:
				EventPool.apply(sim, player, def.id, 1 - sim.state.players[player].team)
	for buff in sim.state.buffs.duplicate():
		sim.buffs.end_buff(buff)
	sim.state.pick_ready.fill(true) # those picks only filled the pools
	expect(_until(sim, VolleySim.Phase.POINT), "a point happens")
	sim.state.rally_teams = _all_teams(sim)
	expect_eq(EventPool.skip_reason(sim), EventPool.SKIP_EMPTY, "skipped for the empty pool")
	var saw_pick := false
	for _t in 200:
		_idle(sim, 1)
		saw_pick = saw_pick or sim.state.phase == VolleySim.Phase.EVENT_PICK
		if sim.state.phase == VolleySim.Phase.SERVE:
			break
	expect(not saw_pick, "no pick with an empty pool")
	expect_eq(sim.state.phase, VolleySim.Phase.SERVE, "straight to the serve")


func test_no_pick_when_off_or_won() -> void:
	var off := _sim(_catalog(), {"event_pick_enabled": false})
	expect(_until(off, VolleySim.Phase.POINT), "a point happens")
	expect(_until(off, VolleySim.Phase.SERVE, 200), "rules off: straight to the serve")
	var won := _sim(_catalog(), {"win_score": 1})
	expect(_until(won, VolleySim.Phase.MATCH_END), "the winning point ends the match, no pick")


## The menu / room «Бафы» switch (`BuffsSwitch.apply`) on a match built like `menu._start_local`:
## `duplicate(true)` keeps the preset's rules `.tres` shared by every setup, so a match with buffs
## off must not switch them off in the preset, nor in a later match with buffs on. The setups are
## held for the whole test, as the menu holds them (else the preset is freed and loaded anew).
func test_buffs_switch_touches_only_its_match() -> void:
	var templates: Array[MatchSetup] = []
	var before: Array[Dictionary] = []
	for path in SWITCH_SETUPS:
		var template := load(path) as MatchSetup
		templates.append(template)
		before.append(template.rules.to_dict())
	for i in templates.size():
		var path := SWITCH_SETUPS[i]
		var off := templates[i].duplicate(true) as MatchSetup
		BuffsSwitch.apply(off, false)
		expect(not off.rules.event_pick_enabled, "%s: buffs off: no event pick" % path)
		expect(not off.rules.pickups_enabled, "%s: buffs off: no pickups" % path)
		var on := templates[i].duplicate(true) as MatchSetup
		BuffsSwitch.apply(on, true)
		expect_eq(on.rules.to_dict(), before[i], "%s: a later match with buffs on gets the preset's rules" % path)
	for i in templates.size():
		expect_eq(templates[i].rules.to_dict(), before[i], "%s: the preset's rules stay as they were" % SWITCH_SETUPS[i])

## A point whose scoring team never touched the ball (the other team touched it and let it in
## alone) gives no pick; the chooser's pick stays ready. A touch marks its team for the rally, the
## serve clears the marks.
func test_own_goal_gives_no_pick() -> void:
	var sim := _sim(_catalog())
	expect(_until(sim, VolleySim.Phase.PLAY), "rally")
	sim.state.rally_teams = 0
	sim.register_touch(1)
	expect(EventPool.touched(sim.state, 1), "a touch marks its team")
	expect(not EventPool.touched(sim.state, 0), "the other team is not marked")
	sim.lose_rally(1, VolleySim.Reason.FLOOR)
	expect_eq(EventPool.skip_reason(sim), EventPool.SKIP_OWN_GOAL, "an own goal")
	expect(not _pick_after_point(sim), "no pick after an own goal")
	expect_eq(sim.state.rally_teams, 0, "the serve clears the marks")
	expect(EventPool.is_ready(sim.state, 1), "player 1's pick is still ready")
	expect(EventPool.available(sim, 1).size() == EventPool.pool(sim.buffs.catalog).size(), "nothing applied")
	expect(_point(sim, 1, _all_teams(sim)), "team 1 lets in a ball both touched")
	expect(_pick_after_point(sim), "a real goal gives the pick")


## Ready at the start; a pick uses it up, so the next goal against the same player gives none;
## any point of its team (an own goal of the other team too) makes it ready again.
func test_pick_is_used_up_until_the_team_scores() -> void:
	var sim := _sim(_catalog())
	var all := _all_teams(sim)
	expect(EventPool.is_ready(sim.state, 0) and EventPool.is_ready(sim.state, 1), "ready at the start")
	expect(_point(sim, 0, all), "goal against player 0")
	expect(_pick_after_point(sim), "player 0 picks")
	expect(not EventPool.is_ready(sim.state, 0), "the pick is used up")
	expect(EventPool.is_ready(sim.state, 1), "player 1 keeps its pick")
	expect(_point(sim, 0, all), "another goal against player 0")
	expect_eq(EventPool.skip_reason(sim), EventPool.SKIP_USED, "skipped: used up")
	expect(not _pick_after_point(sim), "no pick while used up")
	expect(_point(sim, 1, 1 << 1), "team 0 scores by player 1's own goal")
	expect(EventPool.is_ready(sim.state, 0), "any point of its team brings the pick back")
	expect(not _pick_after_point(sim), "player 1 gets none for its own goal")
	expect(_point(sim, 0, all), "goal against player 0 again")
	expect(_pick_after_point(sim), "player 0 picks again")


## A skipped pick is logged on the point's tick with its reason; none when the rules have no pick.
func test_skip_logged() -> void:
	for pick_on in [true, false]:
		var sim := _sim(_catalog(), {"event_pick_enabled": pick_on})
		var gate := MatchEventGate.new(sim)
		var lines: Array = []
		gate.ev_buff.connect(func(event: String, data: Dictionary, _tick: int) -> void: lines.append([event, data]))
		expect(_until(sim, VolleySim.Phase.PLAY), "rally")
		sim.state.rally_teams = 1 << 0
		sim.lose_rally(0, VolleySim.Reason.FLOOR)
		gate.on_ticked(sim.state.tick)
		gate.release(sim.state.tick)
		var skips: Array = lines.filter(func(line: Array) -> bool: return line[0] == MatchEventGate.EV_PICK_SKIP)
		if not pick_on:
			expect(skips.is_empty(), "rules off: no skip line")
			continue
		expect_eq(skips.size(), 1, "one skip line")
		if skips.size() == 1:
			var data: Dictionary = skips[0][1]
			expect_eq(str(data["reason"]), EventPool.SKIP_OWN_GOAL, "reason own_goal")
			expect_eq(int(data["player"]), 0, "player 0 misses the pick")
			expect_eq(int(data["team"]), 0, "its team")

func test_level_numbers_reach_modifiers() -> void:
	var catalog := BuffCatalog.new()
	var def := BuffDef.new()
	def.id = 950
	def.kind = BuffDef.Kind.ENV
	var mod := ModifierDef.new()
	mod.param = "move_speed"
	mod.op = ModifierDef.Op.MUL
	mod.value = 1.0
	mod.value_key = "speed_mult"
	def.modifiers = [mod]
	for mult in [1.5, 2.0]:
		var value := LevelValue.new()
		value.key = "speed_mult"
		value.title = "Скорость"
		value.value = mult
		var level := EventLevel.new()
		level.values = [value]
		def.levels.append(level)
	catalog.buffs.append(def)
	catalog.rebuild()
	var sim := _sim(catalog)
	var target := sim.state.players[0]
	var other := sim.state.players[1]
	var base := sim.param("move_speed", target)
	sim.buffs.grant(950, SimBuff.Target.TEAM, 0)
	expect_eq(sim.param("move_speed", target), base, "level 0 (not picked): the modifier's own value")
	for buff in sim.state.buffs.duplicate():
		sim.buffs.end_buff(buff)
	EventPool.apply(sim, 1, 950, 0)
	expect_eq(sim.param("move_speed", target), base * 1.5, "level 1 number")
	expect_eq(sim.param("move_speed", other), base, "the picker's blob is untouched")
	EventPool.apply(sim, 1, 950, 0)
	expect_eq(sim.param("move_speed", target), base * 2.0, "level 2 number")
	EventPool.apply(sim, 1, 950, 0)
	expect_eq(sim.param("move_speed", target), base * 2.0, "past the last level: the last one")
	expect_eq(def.level_rows(1), [["Скорость", 1.5]], "rows shown for level 1")


func test_ufo_levels() -> void:
	var catalog := _catalog()
	var sim := _sim(catalog, {"event_pick_enabled": false})
	expect(_until(sim, VolleySim.Phase.PLAY), "rally")
	var event := EventPool.apply(sim, 1, UFO, 0) # player 1 picked the UFO for team 0
	expect_eq(sim.buffs.count_hazards(UFO_SHIP), 1, "UFO came")
	expect_eq(sim.buffs.level_value(event.uid, "rocket_speed", -1.0), 10.0, "level 1 rocket speed")
	var shot := _first_rocket(sim)
	expect_eq(shot[0], sim.buffs.ticks(2.0), "level 1: a rocket every 2 s")
	expect(absf(float(shot[1]) - 10.0) < 0.001, "level 1: 10 m/s (%.3f)" % float(shot[1]))
	expect_eq(shot[2], 0, "aimed at the scoring team's blob")
	EventPool.apply(sim, 1, UFO, 0)
	for hazard in sim.state.hazards.duplicate():
		if hazard.def == UFO_SHIP:
			hazard.b = 0 # count the period from here
	shot = _first_rocket(sim)
	expect_eq(shot[0], sim.buffs.ticks(1.5), "level 2: a rocket every 1.5 s")
	expect(absf(float(shot[1]) - 15.0) < 0.001, "level 2: 15 m/s (%.3f)" % float(shot[1]))
	# The event timer's UFO (no level) keeps the blocks' own numbers.
	for buff in sim.state.buffs.duplicate():
		sim.buffs.end_buff(buff)
	sim.buffs.start_event(UFO)
	shot = _first_rocket(sim)
	expect(absf(float(shot[1]) - 10.0) < 0.001, "no level: the block's 10 m/s")
	expect_eq(shot[0], sim.buffs.ticks(0.8), "no level: the block's 0.8 s")


## [ticks to the first new rocket, its speed, player it flies at (nearest by direction)].
func _first_rocket(sim: VolleySim) -> Array:
	var known := {}
	for hazard in sim.state.hazards:
		known[hazard.uid] = true
	for t in 400:
		_idle(sim, 1)
		for hazard in sim.state.hazards:
			if hazard.def != ROCKET or known.has(hazard.uid):
				continue
			var speed := sqrt(hazard.vx * hazard.vx + hazard.vy * hazard.vy)
			var best := -1
			var best_dot := -2.0
			for i in sim.state.players.size():
				var player := sim.state.players[i]
				var dx := player.x - hazard.x
				var dy := player.y - hazard.y
				var length := sqrt(dx * dx + dy * dy)
				var dot := (dx * hazard.vx + dy * hazard.vy) / maxf(length * speed, 0.0001)
				if dot > best_dot:
					best_dot = dot
					best = i
			return [t + 1, speed, best]
	return [-1, 0.0, -1]


func test_save_load_mid_pick() -> void:
	var sim := _sim(_catalog())
	expect(_until_pick(sim), "pick")
	var saved := sim.save_state()
	var inputs: Array = []
	for t in 900:
		var step: Array = [DeterminismProbe.scripted_input(t, 0), DeterminismProbe.scripted_input(t, 1)]
		if t == 30:
			step[sim.state.pick_player] = {"x": 0, "j": 0, "a": 0, "e": 2, "c": 0}
		inputs.append(step)
	for step_inputs in inputs:
		sim.step(step_inputs)
	var straight := sim.state_hash()
	sim.load_state(saved)
	for step_inputs in inputs:
		sim.step(step_inputs)
	expect_eq(sim.state_hash(), straight, "load mid-pick + replay = straight run")


func test_bot_picks() -> void:
	var sim := _sim(_catalog())
	expect(_until_pick(sim), "pick")
	var chooser := sim.state.pick_player
	var bot := AiOpponent.new(chooser)
	var other := AiOpponent.new(1 - chooser)
	var delay := sim.buffs.ticks(bot.profile.event_pick_delay)
	var applied := false
	for _t in delay + 5:
		var inputs: Array = [{}, {}]
		inputs[chooser] = bot.decide(sim.state, sim.cfg["physics"], sim.cfg["arena"])
		inputs[1 - chooser] = other.decide(sim.state, sim.cfg["physics"], sim.cfg["arena"])
		expect(not inputs[1 - chooser].has("e"), "the other bot does not pick")
		sim.step(inputs)
		if sim.state.phase != VolleySim.Phase.EVENT_PICK:
			applied = true
			break
	expect(applied, "the bot picked after its delay")
	expect(sim.state.pick_choice >= 0, "an offer was taken")


func test_pool_events_fit_the_levels() -> void:
	var catalog := _catalog()
	var sim := _sim(catalog)
	for def in EventPool.pool(catalog):
		expect(def.levels.size() <= sim.param_i("event_max_level"), "%s: no more levels than the top" % def.title)
		for level in def.levels:
			expect(level != null, "%s: no empty level" % def.title)


func test_log_lines() -> void:
	var sim := _sim(_catalog())
	var gate := MatchEventGate.new(sim)
	var lines: Array = []
	gate.ev_buff.connect(func(event: String, data: Dictionary, _tick: int) -> void: lines.append([event, data]))
	for _t in 60 * 60:
		var inputs: Array = [VolleySim.neutral_input(), VolleySim.neutral_input()]
		if sim.state.phase == VolleySim.Phase.EVENT_PICK:
			inputs = _pick_input(sim, 1, true)
		if sim.state.phase == VolleySim.Phase.POINT:
			sim.state.rally_teams = _all_teams(sim)
		sim.step(inputs)
		gate.on_ticked(sim.state.tick)
		if sim.state.phase == VolleySim.Phase.SERVE and sim.state.pick_choice >= 0:
			break
	gate.release(sim.state.tick)
	var events: Array = lines.map(func(line: Array) -> String: return line[0])
	expect(events.has(MatchEventGate.EV_PICK_START), "pick start logged")
	expect(events.has(MatchEventGate.EV_PICK), "pick logged")
	for line: Array in lines:
		if line[0] == MatchEventGate.EV_PICK:
			expect_eq(int(line[1]["level"]), 1, "logged at level 1")
			expect_eq(int(line[1]["buff"]), sim.state.pick_offers[0], "the picked event")
