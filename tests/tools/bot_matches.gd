extends SceneTree

## Plays bot against bot without drawing and prints one JSON line with the result; run by
## `.claude/utils/measure_bots.py`.
##   godot --headless --path . --script res://tests/tools/bot_matches.gd -- a=5 b=4 matches=20 seed=1 [buffs=1] [preset=fast]
## `a` / `b` = levels of `ai_levels.tres`, or a skill 0…1 written with a dot (`a=0.35`), or
## `simple` (the plain bot: no mistakes, no planned shots). Sides swap every match.

const SETUP := "res://src/common/setups/vs_ai.tres"
const LEVELS := "res://src/features/ai_opponent/ai_levels.tres"
const CATALOG := "res://src/game/scenes/game/volley_sim/buffs/buff_catalog.tres"
const PRESETS := "res://src/common/presets/presets/game_presets.tres"
## Presets that play longer are cut to this many points.
const MAX_SCORE := 7
const MAX_TICKS := 60 * 60 * 6


func _initialize() -> void:
	var args := {"a": "1", "b": "1", "matches": "10", "seed": "1", "buffs": "0", "preset": ""}
	for arg in OS.get_cmdline_user_args():
		var parts := arg.split("=")
		if parts.size() == 2:
			args[parts[0]] = parts[1]
	var profiles := [_profile(args["a"]), _profile(args["b"])]
	var wins := [0, 0]
	var points := [0, 0]
	var unfinished := 0
	var ticks := 0
	var touches := 0
	var costs := PackedInt32Array()
	var misses := 0.0
	var shots := 0
	for index in int(args["matches"]):
		var side := index % 2
		var setup := (load(SETUP) as MatchSetup).duplicate(true) as MatchSetup
		setup.match_seed = int(args["seed"]) * 1000 + index + 1
		if args["preset"] != "":
			var preset := (load(PRESETS) as GamePresetList).presets[args["preset"]] as GamePreset
			setup.physics = preset.physics
			setup.arena = preset.arena
			setup.rules = preset.rules
		BuffsSwitch.apply(setup, args["buffs"] == "1")
		setup.rules.win_score = mini(setup.rules.win_score, MAX_SCORE)
		var sim := VolleySim.new()
		sim.reset(setup.to_sim_config(), load(CATALOG) as BuffCatalog)
		var bots := [AiOpponent.new(0, profiles[side]), AiOpponent.new(1, profiles[1 - side])]
		var played := 0
		var planned: AiShotPlanner.Shot
		while not sim.is_match_over() and played < MAX_TICKS:
			var inputs: Array = []
			for i in 2:
				var from := Time.get_ticks_usec()
				inputs.append(bots[i].decide(sim.state, sim.cfg["physics"], sim.cfg["arena"], sim.param("blob_radius", sim.state.players[i])))
				costs.append(Time.get_ticks_usec() - from)
			# A planned shot of side A about to leave: where will the ball really come down?
			var a_bot: AiOpponent = bots[side]
			var shot: AiShotPlanner.Shot = a_bot._shot
			var before := sim.state.touch_serial
			sim.step(inputs)
			played += 1
			var ball := sim.state.balls[0]
			if sim.state.touch_serial != before and sim.state.touch_player == a_bot.player_index:
				planned = shot
			if planned != null and ball.stick == 0 and not ball.frozen:
				var away := 1.0 if side == 1 else -1.0
				var low := 2.0 * float(sim.cfg["physics"]["blob_radius"]) + float(sim.cfg["physics"]["ball_radius"]) * 0.5
				misses += absf(AiOpponent.predict_x(ball, sim.cfg["physics"], float(sim.cfg["arena"]["half_width"]), low, 300, float(sim.cfg["arena"]["ceiling"])) * away - planned.land_u)
				shots += 1
				planned = null
		ticks += played
		touches += sim.state.touch_serial
		for i in 2:
			points[i if side == 0 else 1 - i] += sim.state.scores[i]
		if sim.is_match_over():
			wins[sim.state.winner_team if side == 0 else 1 - sim.state.winner_team] += 1
		else:
			unfinished += 1
	costs.sort()
	print("BOTS " + JSON.stringify({"preset": args["preset"], "a": args["a"], "b": args["b"], "wins_a": wins[0], "wins_b": wins[1],
		"points_a": points[0], "points_b": points[1], "unfinished": unfinished, "ticks": ticks,
		"touches": touches, "slow_usec": costs[int(costs.size() * 0.995)],
		"aim_miss": misses / maxf(float(shots), 1.0), "aim_shots": shots}))
	quit()


func _profile(text: String) -> AiProfile:
	if text == "simple":
		return AiProfile.new()
	var levels := load(LEVELS) as AiLevelSet
	return AiProfile.blend(levels.easiest, levels.hardest, float(text)) if text.contains(".") else levels.profile(int(text))
