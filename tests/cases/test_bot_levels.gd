extends TestCase

## Bot difficulty levels: the scale, the level of a `MatchSetup` slot, mistakes that repeat with the
## match seed, and that a clearly higher level really wins on different physics.

const LEVELS := preload("res://src/features/ai_opponent/ai_levels.tres")
const VS_AI := preload("res://src/common/setups/vs_ai.tres")
const PRESETS := preload("res://src/common/presets/presets/game_presets.tres")


func test_scale_rises() -> void:
	expect_eq(LEVELS.count(), 10, "ten levels")
	for i in range(1, LEVELS.count()):
		expect(LEVELS.skill[i] > LEVELS.skill[i - 1], "level %d is above level %d" % [i + 1, i])
	expect_eq(LEVELS.resolve(0), LEVELS.default_level, "0 = the default level")
	expect_eq(LEVELS.resolve(99), 10, "too high = the last level")
	expect_eq(LEVELS.profile(1).reaction_time, LEVELS.easiest.reaction_time, "level 1 = the easiest profile")
	expect_eq(LEVELS.profile(10).attack_chance, LEVELS.hardest.attack_chance, "level 10 = the hardest profile")


func test_slot_fixes_the_level() -> void:
	var setup := VS_AI.duplicate(true) as MatchSetup
	setup.slots()[1].bot_level = 9
	var sim := VolleySim.new()
	sim.reset(setup.to_sim_config())
	var inputs := MatchInputs.new(setup, 0, sim, LEVELS)
	var bot: AiOpponent = inputs._bots[1]
	expect_eq(bot.profile.aim_error, LEVELS.profile(9).aim_error, "the bot plays at the slot's level")
	expect_eq(VS_AI.slots()[1].bot_level, 0, "the shared setup is untouched")
	expect_eq(setup.to_sim_config(), VS_AI.to_sim_config(), "the sim does not know the level")


func test_results_screen_picks_the_level() -> void:
	var choice := preload("res://src/common/setups/bot_level_choice.tres") as BotLevelChoice
	var before := choice.level
	choice.level = 9
	var started: Array = []
	var results := (load("res://src/game/scenes/post_battle/post_battle.tscn") as PackedScene).instantiate()
	tree.root.add_child(results)
	var on_start := func(data: Dictionary) -> void: started.append(data["match_setup"])
	results.root_events.ev_start_game.connect(on_start)
	var result: Dictionary = results._preview_result()
	results.initialize(result)
	expect(results.level_row.visible, "vs AI: the level can be changed")
	results.next_level_button.pressed.emit()
	expect(results.next_level_button.disabled, "level 10 is the last one")
	results.rematch_button.pressed.emit()
	expect_eq((started[0] as MatchSetup).slots()[1].bot_level, 10, "the rematch plays at the picked level")
	results._listener.deinit()

	var fixed := VS_AI.duplicate(true) as MatchSetup
	fixed.bot_level_open = false
	fixed.slots()[1].bot_level = 3
	result["match_setup"] = fixed
	results.initialize(result)
	expect(not results.level_row.visible, "a scenario with a fixed level shows no picker")
	results.rematch_button.pressed.emit()
	expect_eq((started[1] as MatchSetup).slots()[1].bot_level, 3, "its rematch keeps the level")
	results.root_events.ev_start_game.disconnect(on_start)
	results.queue_free()
	choice.level = before


func test_same_seed_same_match() -> void:
	expect_eq(_play("goo", 3, 6, 11, 2), _play("goo", 3, 6, 11, 2), "bot mistakes repeat with the seed")


func test_higher_level_wins_on_any_physics() -> void:
	for preset: String in ["goo", "goo_2", "classic", "fast", "cringe"]:
		for side in 2: # once from each side of the court
			var points := _play(preset, 1 if side == 0 else 9, 9 if side == 0 else 1, 21 + side, 7)
			expect(points[1 - side] == 7 and points[side] < 7,
				"%s: level 9 wins the match against level 1 (%d:%d)" % [preset, points[1 - side], points[side]])


## Points of both teams after one match of bots at these levels.
func _play(preset_name: String, left: int, right: int, match_seed: int, win_score: int) -> Array[int]:
	var setup := VS_AI.duplicate(true) as MatchSetup
	var preset := (PRESETS as GamePresetList).presets[preset_name] as GamePreset
	setup.physics = preset.physics
	setup.arena = preset.arena
	setup.rules = preset.rules
	setup.match_seed = match_seed
	BuffsSwitch.apply(setup, false)
	setup.rules.win_score = win_score
	var sim := VolleySim.new()
	sim.reset(setup.to_sim_config())
	var bots := [AiOpponent.new(0, LEVELS.profile(left)), AiOpponent.new(1, LEVELS.profile(right))]
	for _tick in 60 * 60 * 5:
		if sim.is_match_over():
			break
		var inputs: Array = []
		for i in 2:
			inputs.append(bots[i].decide(sim.state, sim.cfg["physics"], sim.cfg["arena"], sim.param("blob_radius", sim.state.players[i])))
		sim.step(inputs)
	return sim.state.scores.duplicate()
