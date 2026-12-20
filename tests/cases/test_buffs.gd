extends TestCase

## Buff core: every buff of the catalog runs grant → expire and leaves the numbers as they were;
## the modifier stack order; a number-only buff works from its .tres alone; save / load with
## active buffs; the catalog lists every def file once.

const SETUP_PATH := "res://src/common/setups/local_2p.tres"
const CATALOG_PATH := "res://src/game/scenes/game/volley_sim/buffs/buff_catalog.tres"
const DEFS_DIR := "res://src/game/scenes/game/volley_sim/buffs/defs"
const FIXTURE_PATH := "res://tests/fixtures/number_only_buff.tres"
## Knobs checked before / during / after every buff.
const WATCHED: Array[String] = ["gravity", "ball_gravity", "blob_radius", "jump_height", "move_speed", "net_height", "hit_speed"]


## `rules` = rule values set before the match starts (directors read some at the start).
func _sim(catalog: BuffCatalog, rules: Dictionary = {}) -> VolleySim:
	var setup := (load(SETUP_PATH) as MatchSetup).duplicate(true) as MatchSetup
	setup.match_seed = 5
	var config := setup.to_sim_config()
	(config["rules"] as Dictionary).merge(rules, true)
	var sim := VolleySim.new()
	sim.reset(config, catalog)
	(sim.cfg["rules"] as Dictionary)["themes_enabled"] = false # each test picks its own buffs
	# No event pick after the idle blobs' points: the world would stand still meanwhile.
	(sim.cfg["rules"] as Dictionary)["event_pick_enabled"] = false
	return sim


func _idle(sim: VolleySim, ticks: int) -> void:
	for _t in ticks:
		sim.step([VolleySim.neutral_input(), VolleySim.neutral_input()])


func _snapshot(sim: VolleySim) -> Array:
	var out: Array = []
	for name in WATCHED:
		out.append(sim.param(name, sim.state.players[0]))
		out.append(sim.param(name, sim.state.balls[0]))
	return out


func test_every_buff_grants_and_expires() -> void:
	var catalog := load(CATALOG_PATH) as BuffCatalog
	catalog.rebuild()
	for def in catalog.buffs:
		if def.duration_time < 0.0:
			continue # passives: checked by their own tests
		var sim := _sim(catalog)
		var before := _snapshot(sim)
		var kind := SimBuff.Target.GLOBAL if def.kind == BuffDef.Kind.ENV else SimBuff.Target.PLAYER
		var buff := sim.buffs.grant(def.id, kind, 0 if kind == SimBuff.Target.PLAYER else -1, 0)
		expect(buff != null and sim.state.buffs.has(buff), "%s: granted" % def.title)
		_idle(sim, sim.buffs.ticks(def.duration_time) + 1)
		expect(sim.state.buffs.is_empty(), "%s: gone after its time" % def.title)
		expect_eq(_snapshot(sim), before, "%s: numbers back to the preset" % def.title)
		for hazard in sim.state.hazards:
			expect(hazard.source != buff.uid, "%s: its objects are gone" % def.title)


func test_modifier_stack_order() -> void:
	var catalog := BuffCatalog.new()
	catalog.buffs.append(_def(1, [_mod("move_speed", ModifierDef.Op.MUL, 2.0), _mod("move_speed", ModifierDef.Op.ADD, 1.0)]))
	catalog.buffs.append(_def(2, [_mod("move_speed", ModifierDef.Op.SET, 10.0)]))
	catalog.buffs.append(_def(3, [_mod("move_speed", ModifierDef.Op.AT_MOST, 15.0)]))
	var sim := _sim(catalog)
	var me := sim.state.players[0]
	var other := sim.state.players[1]
	var base := sim.param("move_speed", me)
	sim.buffs.grant(1, SimBuff.Target.PLAYER, 0)
	expect_eq(sim.param("move_speed", me), base * 2.0 + 1.0, "MUL then ADD on the target")
	expect_eq(sim.param("move_speed", other), base, "the other blob is untouched")
	sim.buffs.grant(2, SimBuff.Target.GLOBAL, -1)
	expect_eq(sim.param("move_speed", me), 21.0, "SET first, then MUL and ADD")
	sim.buffs.grant(3, SimBuff.Target.GLOBAL, -1)
	expect_eq(sim.param("move_speed", me), 15.0, "AT_MOST last")
	expect_eq(sim.param("move_speed", other), 10.0, "global SET reaches everyone")


func test_number_only_buff_from_tres() -> void:
	var catalog := BuffCatalog.new()
	catalog.buffs.append(load(FIXTURE_PATH) as BuffDef)
	var sim := _sim(catalog)
	var me := sim.state.players[0]
	var base := sim.param("blob_radius", me)
	sim.buffs.grant(900, SimBuff.Target.PLAYER, 0)
	expect_eq(sim.param("blob_radius", me), base * 2.0, "radius doubled by the .tres alone")
	_idle(sim, 80)
	expect_eq(sim.param("blob_radius", me), base, "back after 1 s")


func test_save_load_with_active_buff() -> void:
	var catalog := load(CATALOG_PATH) as BuffCatalog
	var sim := _sim(catalog)
	_idle(sim, 90)
	sim.buffs.grant(20, SimBuff.Target.GLOBAL, -1)
	_idle(sim, 30)
	var saved := sim.save_state()
	var inputs: Array = []
	for t in 300:
		inputs.append([DeterminismProbe.scripted_input(t, 0), DeterminismProbe.scripted_input(t, 1)])
	for step_inputs in inputs:
		sim.step(step_inputs)
	var expected := sim.state_hash()
	sim.load_state(saved)
	for step_inputs in inputs:
		sim.step(step_inputs)
	expect_eq(sim.state_hash(), expected, "same hash after loading mid-buff")


func test_self_destruct() -> void:
	var catalog := load(CATALOG_PATH) as BuffCatalog
	var sim := _sim(catalog)
	while sim.state.phase != VolleySim.Phase.PLAY:
		_idle(sim, 1)
	var me := sim.state.players[0]
	var ball := sim.state.balls[0]
	ball.x = me.x + 1.0
	ball.y = me.y
	ball.vx = 0.0
	ball.vy = 0.0
	var press := {"x": 0, "j": 0, "a": 1}
	sim.step([press, VolleySim.neutral_input()])
	expect(me.out, "blew up: out")
	expect(ball.vx > 5.0, "the ball flies away from the blast (%.2f)" % ball.vx)
	expect_eq(ball.last_toucher, 0, "the blast is my touch")
	var x := me.x
	sim.step([press, VolleySim.neutral_input()])
	sim.step([{"x": 100, "j": 1, "a": 0}, VolleySim.neutral_input()])
	sim.step([press, VolleySim.neutral_input()])
	expect_eq(me.x, x, "out: no moves, no second blast")
	while sim.state.phase != VolleySim.Phase.SERVE:
		_idle(sim, 1)
	expect(not me.out, "back in play at the next serve")
	sim.step([press, VolleySim.neutral_input()])
	expect(not me.out, "no blast while serving")


func test_pickups_on_court() -> void:
	var catalog := load(CATALOG_PATH) as BuffCatalog
	var sim := _sim(catalog)
	(sim.cfg["rules"] as Dictionary)["pickups_enabled"] = false # placed by hand here
	while sim.state.phase != VolleySim.Phase.PLAY:
		_idle(sim, 1)
	var me := sim.state.players[0]
	var ball := sim.state.balls[0]
	var giant := 10
	# A blob touching it takes it; a full slot leaves the next one lying (default rules).
	sim.buffs.spawn_hazard(100, me.x, me.y, -1, -1).a = giant
	_idle(sim, 1)
	expect_eq(me.slot, giant, "blob took the pickup")
	expect_eq(sim.buffs.count_hazards(100), 0, "taken pickup is gone")
	sim.buffs.spawn_hazard(100, me.x, me.y, -1, -1).a = giant
	me.slot = 20
	_idle(sim, 1)
	expect_eq(me.slot, 20, "full slot keeps its pickup")
	expect_eq(sim.buffs.count_hazards(100), 1, "refused pickup stays on the court")
	(sim.cfg["rules"] as Dictionary)["pickup_replace_full_slot"] = true
	_idle(sim, 1)
	expect_eq(me.slot, giant, "replace_full_slot: the new one replaces it")
	# The ball: nobody's right after the serve, then its last toucher's.
	var spot := sim.buffs.spawn_hazard(100, 0.0, 5.0, -1, -1)
	spot.a = giant
	ball.last_toucher = -1
	ball.x = spot.x
	ball.y = spot.y
	sim.buffs.ball_overlaps(ball)
	expect_eq(sim.buffs.count_hazards(100), 1, "ball after the serve passes through")
	ball.last_toucher = 1
	ball.x = spot.x
	ball.y = spot.y
	sim.buffs.ball_overlaps(ball)
	expect_eq(sim.state.players[1].slot, giant, "ball gives it to its last toucher")
	# Lifetime: it goes by itself.
	sim.buffs.spawn_hazard(100, 0.0, 5.0, -1, -1).left = 3
	_idle(sim, 3)
	expect_eq(sim.buffs.count_hazards(100), 0, "pickup goes when its time is up")
	# Giant: twice the radius after the ramp, still inside its zone.
	var radius := sim.param("blob_radius", me)
	sim.step([{"x": 0, "j": 0, "a": 1}, VolleySim.neutral_input()])
	expect_eq(me.slot, -1, "«Действие» spends the slot")
	for _t in 30:
		sim.step([{"x": 100, "j": 0, "a": 0}, VolleySim.neutral_input()])
	expect(absf(sim.param("blob_radius", me) - radius * 2.0) < 0.0001, "giant doubles the radius")
	var limits := sim.player_limits(0)
	expect(me.x <= float(limits[1]) + 0.0001, "giant stays in its zone")


func _rally(catalog: BuffCatalog) -> VolleySim:
	var sim := _sim(catalog)
	(sim.cfg["rules"] as Dictionary)["pickups_enabled"] = false
	while sim.state.phase != VolleySim.Phase.PLAY:
		_idle(sim, 1)
	return sim


func test_portal() -> void:
	var sim := _rally(load(CATALOG_PATH) as BuffCatalog)
	var me := sim.state.players[0]
	var zone := sim.state.zones[me.team]
	me.x = zone.x_min + 1.0
	var buff := sim.buffs.activate(11, 0)
	expect_eq(sim.state.hazards.size(), 2, "two rings")
	var a := sim.state.hazards[0]
	var b := sim.state.hazards[1]
	expect(a.link == b.uid and b.link == a.uid, "rings linked")
	expect(a.x == me.x and a.y == me.y, "entrance right where the blob is")
	expect(absf(a.x + b.x) < 0.0001 and a.y == b.y, "exit mirrors the entrance across the net")
	var ball := sim.state.balls[0]
	ball.x = a.x
	ball.y = a.y
	ball.vx = 3.0
	ball.vy = 1.0
	var warp := ball.warp
	sim.buffs.ball_overlaps(ball)
	expect(absf(ball.x - b.x) < 0.0001 and absf(ball.y - b.y) < 0.0001, "ball came out of the other ring")
	expect(ball.vx == 3.0 and ball.vy == 1.0, "same speed")
	expect_eq(ball.warp, warp + 1, "warp bumped (views snap)")
	sim.buffs.ball_overlaps(ball)
	expect(absf(ball.x - b.x) < 0.0001, "cooldown: no jump straight back")
	sim.buffs.on_rally_end()
	expect(not sim.state.buffs.has(buff) and sim.state.hazards.is_empty(), "rally end takes the portal away")


func test_super_leg() -> void:
	var sim := _rally(load(CATALOG_PATH) as BuffCatalog)
	var me := sim.state.players[0]
	var ball := sim.state.balls[0]
	# The ball meets the leg: kicked toward the net, my touch, the leg is gone.
	sim.buffs.activate(12, 0)
	var leg := sim.state.hazards[0]
	expect(leg.x > me.x, "leg on the net side")
	ball.x = leg.x
	ball.y = leg.y
	ball.last_toucher = -1
	sim.buffs.ball_overlaps(ball)
	expect(ball.vx > 5.0 and ball.vy > 5.0, "kicked up toward the net (%.1f, %.1f)" % [ball.vx, ball.vy])
	expect_eq(ball.last_toucher, 0, "the kick is my touch")
	expect(sim.state.buffs.is_empty() and sim.state.hazards.is_empty(), "used up: buff and leg gone")
	# The ball meets the blob: kicked too, no stick.
	sim.buffs.activate(12, 0)
	ball.x = me.x - 0.3
	ball.y = me.y + sim.param("blob_radius", me) + 0.1
	ball.vx = 0.0
	ball.vy = -2.0
	ball.cooldown = 0
	ball.last_toucher = -1
	sim.state.touch_team = -1
	_idle(sim, 1)
	expect_eq(ball.stick, 0, "no stick")
	expect(ball.vx > 5.0, "blob touch kicks it toward the net (%.1f)" % ball.vx)
	expect(sim.state.hazards.is_empty(), "leg gone after the kick")


func test_env_director() -> void:
	var sim := _sim(load(CATALOG_PATH) as BuffCatalog, {"env_enabled": true}) # off by default
	var rules: Dictionary = sim.cfg["rules"]
	rules["pickups_enabled"] = false
	rules["win_score"] = 999 # idle blobs lose points fast: keep the match going
	var lo := sim.buffs.ticks(float(rules["env_interval_min_time"]))
	var hi := sim.buffs.ticks(float(rules["env_interval_max_time"]))
	var warn := sim.buffs.ticks(float(rules["env_warning_time"]))
	var first := sim.state.env_ticks
	expect(first >= lo and first <= hi, "first event in 12..18 s (%d ticks)" % first)
	var starts: Array[int] = []
	var events: Array[int] = []
	var warned_at := -1
	var last_end := 0
	for _t in 60 * 120:
		var was_warning := sim.state.env_def >= 0
		var had_event := sim.buffs.active_event() != null
		sim.step([VolleySim.neutral_input(), VolleySim.neutral_input()])
		if sim.state.phase == VolleySim.Phase.MATCH_END:
			break
		if not was_warning and sim.state.env_def >= 0:
			warned_at = sim.state.tick
			var gap := sim.state.tick - last_end
			expect(gap >= lo and gap <= hi + 1, "warning %d ticks after the last event (12..18 s)" % gap)
		var event := sim.buffs.active_event()
		if event != null and not had_event:
			starts.append(sim.state.tick)
			events.append(event.def)
			expect_eq(sim.state.tick - warned_at, warn, "starts after the 1.5 s warning")
		if event == null and had_event:
			last_end = sim.state.tick - 1
	expect(starts.size() >= 3, "several events in 2 minutes (%d)" % starts.size())
	for k in range(1, events.size()):
		expect(events[k] != events[k - 1], "never the same event twice in a row")


func test_net_follows_its_numbers() -> void:
	var sim := _rally(load(CATALOG_PATH) as BuffCatalog)
	var net := sim.state.nets[0]
	var base := net.top
	sim.buffs.start_event(21)
	_idle(sim, 60)
	expect(absf(net.top - base * 1.4) < 0.0001, "net rose to ×1.4 (%.2f)" % net.top)
	sim.buffs.on_rally_end()
	for buff in sim.state.buffs.duplicate():
		sim.buffs.end_buff(buff)
	_idle(sim, 1)
	expect(absf(net.top - base) < 0.0001, "back to the preset")


func test_ufo_rockets() -> void:
	var sim := _rally(load(CATALOG_PATH) as BuffCatalog)
	(sim.cfg["rules"] as Dictionary)["env_enabled"] = false
	var event := sim.buffs.start_event(24)
	expect_eq(sim.buffs.count_hazards(103), 1, "UFO under the ceiling")
	var fired := {}
	var blasts := {}
	for _t in sim.buffs.ticks(4.0):
		_idle(sim, 1)
		for hazard in sim.state.hazards:
			if hazard.def == 104:
				fired[hazard.uid] = true
			elif hazard.def == 105:
				blasts[hazard.uid] = true
	expect(fired.size() >= 2, "a rocket every 1.5 s (%d)" % fired.size())
	expect(not blasts.is_empty(), "rockets blow up on what they hit")
	sim.buffs.end_buff(event)
	expect_eq(sim.buffs.count_hazards(103), 0, "UFO leaves with its event")
	# A rocket straight down blows up on the floor.
	var rocket := sim.buffs.spawn_hazard(104, 0.0, 0.5, -1, -1)
	rocket.vy = -7.0
	_idle(sim, 10)
	expect(sim.state.hazards.find(rocket) < 0, "rocket gone at the floor")


func test_character_passives() -> void:
	var setup := (load(SETUP_PATH) as MatchSetup).duplicate(true) as MatchSetup
	setup.match_seed = 5
	var slots := setup.slots()
	slots[0].character_id = 1 # Прыгун
	slots[1].character_id = 2 # Толстяк
	var plain := _sim(load(CATALOG_PATH) as BuffCatalog)
	var sim := VolleySim.new()
	sim.reset(setup.to_sim_config(), load(CATALOG_PATH) as BuffCatalog)
	var jumper := sim.state.players[0]
	var fatty := sim.state.players[1]
	var base_jump := plain.param("jump_height", plain.state.players[0])
	var base_move := plain.param("move_speed", plain.state.players[0])
	expect(absf(sim.param("jump_height", jumper) - base_jump * 1.25) < 0.0001, "jumper jumps higher")
	expect(absf(sim.param("knockback_mult", jumper) - 1.4) < 0.0001, "jumper flies off further")
	expect(absf(sim.param("move_speed", fatty) - base_move * 0.85) < 0.0001, "fatty is slower")
	expect(absf(sim.param("knockback_mult", fatty) - 0.5) < 0.0001, "fatty hard to push")
	expect(absf(sim.param("move_speed", jumper) - base_move) < 0.0001, "passives stay on their own blob")
	_idle(sim, 600)
	var saved := sim.save_state()
	sim.load_state(saved)
	expect(absf(sim.param("jump_height", sim.state.players[0]) - base_jump * 1.25) < 0.0001, "the passive lasts the match (and save / load)")


func test_catalog_lists_every_def_once() -> void:
	var catalog := load(CATALOG_PATH) as BuffCatalog
	var listed := {}
	for def in catalog.buffs:
		expect(not listed.has(def.resource_path), "%s listed twice" % def.resource_path)
		listed[def.resource_path] = true
	for def in catalog.hazards:
		listed[def.resource_path] = true
	if catalog.empty_action != null:
		listed[catalog.empty_action.resource_path] = true
	var ids := {}
	for def in catalog.buffs:
		expect(not ids.has(def.id), "buff id %d used twice" % def.id)
		ids[def.id] = true
	for path in _tres_files(DEFS_DIR):
		var res := load(path)
		if res is BuffDef or res is HazardDef:
			expect(listed.has(path), "%s is not in the catalog" % path)


static func _tres_files(dir: String) -> Array[String]:
	var out: Array[String] = []
	for sub in DirAccess.get_directories_at(dir):
		out.append_array(_tres_files(dir.path_join(sub)))
	for file in DirAccess.get_files_at(dir):
		if file.ends_with(".tres"):
			out.append(dir.path_join(file))
	return out


static func _def(id: int, mods: Array[ModifierDef]) -> BuffDef:
	var def := BuffDef.new()
	def.id = id
	def.duration_time = 5.0
	def.modifiers = mods
	return def


static func _mod(param: String, op: ModifierDef.Op, value: float) -> ModifierDef:
	var mod := ModifierDef.new()
	mod.param = param
	mod.op = op
	mod.value = value
	return mod


func test_editor_lists_every_block() -> void:
	var types := load("res://src/game/scenes/debug_panel/panels/buffs_debug/buff_block_types.tres") as BuffBlockTypes
	var listed := {}
	for script in types.scripts:
		listed[script.resource_path] = true
	var root := "res://src/game/scenes/game/volley_sim/buffs/"
	for folder in ["effects", "placements", "motions", "selectors"]:
		for file in DirAccess.get_files_at(root + folder):
			if file.ends_with(".gd"):
				expect(listed.has(root + folder + "/" + file), "buff editor knows block %s/%s" % [folder, file])


## Cost of one tick + snapshot / restore (what a rollback pays per re-simulated tick) with 6 world
## objects and 4 buffs. Reported in the test log; fails only when far off the 16.6 ms frame.
## Alone it is ≈ 0.5 ms; inside the whole suite the same loop measures ≈ 2 ms (earlier cases leave
## the process heavier), hence the loose limit.
func test_tick_cost_with_chaos() -> void:
	var sim := _rally(load(CATALOG_PATH) as BuffCatalog)
	(sim.cfg["rules"] as Dictionary)["env_enabled"] = false
	(sim.cfg["rules"] as Dictionary)["win_score"] = 99
	sim.buffs.activate(11, 0) # 2 portal rings
	sim.buffs.activate(12, 1) # leg
	sim.buffs.start_event(24) # UFO
	sim.buffs.activate(10, 0) # giant
	sim.buffs.spawn_hazard(100, -2.0, 2.0, -1, -1).a = 10
	sim.buffs.spawn_hazard(100, 2.0, 2.0, -1, -1).a = 10
	var objects := sim.state.hazards.size()
	var buffs := sim.state.buffs.size()
	var ticks := 600
	var start := Time.get_ticks_usec()
	for t in ticks:
		sim.step([DeterminismProbe.scripted_input(t, 0), DeterminismProbe.scripted_input(t, 1)])
		sim.load_state(sim.save_state())
	var per_tick := float(Time.get_ticks_usec() - start) / float(ticks)
	print("[buffs] tick + save/load with %d objects, %d buffs: %.0f us" % [objects, buffs, per_tick])
	expect(objects >= 6 and buffs >= 4, "benchmark set up (%d objects, %d buffs)" % [objects, buffs])
	expect(per_tick < 5000.0, "tick stays cheap for rollbacks (%.0f us)" % per_tick)



func test_rally_themes_grow_to_a_cap_and_end_with_the_rally() -> void:
	var sim := _rally(load(CATALOG_PATH) as BuffCatalog)
	var me := sim.state.players[0]
	var radius := sim.param("blob_radius", me)
	var gravity := sim.param("gravity", me)
	# Grows with touches: half way after 6 of 12, capped after more.
	var shrink := sim.buffs.start_event(40)
	expect_eq(sim.param("blob_radius", me), radius, "no touches yet: full size")
	sim.state.touch_serial += 6
	expect(absf(sim.param("blob_radius", me) - radius * 0.775) < 0.0001, "6 touches: half way")
	sim.state.touch_serial += 100
	expect(absf(sim.param("blob_radius", me) - radius * 0.55) < 0.0001, "capped at 0.55")
	sim.buffs.end_buff(shrink)
	# Grows with time.
	var light := sim.buffs.start_event(42)
	light.age = sim.buffs.ticks(15.0) - 1
	expect(absf(sim.param("gravity", me) - gravity * 0.725) < 0.001, "15 of 30 s: half way")
	light.age = sim.buffs.ticks(300.0)
	expect(absf(sim.param("gravity", me) - gravity * 0.45) < 0.0001, "capped at 0.45")
	# Swings both ways, never past its value.
	var sway := sim.buffs.start_event(48)
	var lo := 0.0
	var hi := 0.0
	for _t in sim.buffs.ticks(12.0):
		sway.age += 1
		var angle := sim.param("view_angle")
		lo = minf(lo, angle)
		hi = maxf(hi, angle)
	expect(lo < -9.0 and hi > 9.0 and lo >= -10.0001 and hi <= 10.0001, "sways ±10° (%.1f..%.1f)" % [lo, hi])
	# Walls move with the number.
	var width := sim.param("half_width")
	var apart := sim.buffs.start_event(47)
	apart.age = sim.buffs.ticks(300.0)
	sim.buffs.update_geometry()
	expect(absf(sim.state.zones[1].x_max - sim.param("half_width")) < 0.0001 and absf(sim.param("half_width") - width - 2.5) < 0.0001, "outer wall moved out by 2.5 m")
	sim.buffs.on_rally_end()
	expect(sim.buffs.active_theme() == null, "the rally end takes the themes away")
	expect(sim.state.buffs.is_empty(), "nothing left")


## Web and Android have no system font to fall back on: a glyph missing from the game font is a box.
func test_buff_letters_and_titles_fit_the_game_font() -> void:
	var font := (load("res://src/ui/theme/goofy_theme.tres") as Theme).default_font
	var catalog := load(CATALOG_PATH) as BuffCatalog
	var defs: Array[BuffDef] = catalog.buffs.duplicate()
	if catalog.empty_action != null:
		defs.append(catalog.empty_action)
	for def in defs:
		for text: String in [def.letter, def.title]:
			for k in text.length():
				var ch := text.unicode_at(k)
				expect(ch < 128 or font.has_char(ch), "%s: «%s» is in the game font" % [def.title, char(ch)])
