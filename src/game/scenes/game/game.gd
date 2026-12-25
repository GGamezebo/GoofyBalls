extends IScene

## Battle context — orchestration only: MatchSetup → sim → session (local or rollback) →
## inputs → view → HUD (via GameEvents only, no reference) → result (`root_events.ev_exit_game`).
## F6: plays the exported default setup (vs AI) on its own.

@export var root_events: RootEvents
@export var game_events: GameEvents
@export var default_setup: MatchSetup
@export var palette: TeamPalette
@export var log_settings: LogSettings
@export var net_tuning: NetTuning
## Every buff, world object and director of the game.
@export var buff_catalog: BuffCatalog
## Bot difficulty levels (`SlotSetup.bot_level` picks one).
@export var ai_levels: AiLevelSet
## Direct link to the opponent, put there by App/Online (null = relay only).
@export var net_link: NetLink
@export var match_view: MatchView
@export var session_parent: Node
## Keep showing the final rally this long before the results screen.
@export var end_linger_ticks: int = 120
@export var abort_delay_sec: float = 2.0

var _setup: MatchSetup
## The start payload as it came (the result carries it on, so a rematch starts the same match).
var _start: Dictionary = {}
var _sim := VolleySim.new()
var _session: MatchSession
var _inputs: MatchInputs
var _listener := EventListener.new()
var _log: LogChannel
var _online: bool = false
var _finished: bool = false
## Holds points / match end back until their tick can no longer be rolled back.
var _gate: MatchEventGate
## Last [slot, out] sent to the HUD per local player.
var _slot_shown: Array = []
var _env_shown: Array = []
## Last [text, share %] of each local player's buff timer.
var _timer_shown: Array = []
var _theme_shown: int = -2
## Last [player, offers, selected, seconds, local] of the event pick window ([] = closed).
var _pick_shown: Array = []
## Last [shown, ready] of each local player's «С» sign.
var _ready_shown: Array = []


func initialize(data: Dictionary) -> void:
	_log = LogChannel.new("match", log_settings)
	_start = data
	var payload_setup := data.get("match_setup") as MatchSetup
	# A mode may play with its own version of the buffs.
	if data.get("buff_catalog") is BuffCatalog:
		buff_catalog = data["buff_catalog"]
	_setup = payload_setup if payload_setup != null else default_setup.duplicate(true)
	if payload_setup == null:
		_setup.match_seed = randi()
	_sim.reset(_setup.to_sim_config(), buff_catalog)
	_gate = MatchEventGate.new(_sim)

	var my_id := multiplayer.get_unique_id() if multiplayer.has_multiplayer_peer() else 0
	_online = _setup.has_remote_peers(my_id)
	_inputs = MatchInputs.new(_setup, my_id, _sim, ai_levels)

	var transport: PeerTransport = net_link.transport if net_link != null else null
	_session = MatchSessionFactory.create(_online, net_tuning, transport)
	_session.name = "Session"
	session_parent.add_child(_session)
	_session.bind_sim(_inputs.slot_count(), _inputs.sample, _step, _sim.save_state, _sim.load_state, VolleySim.neutral_input())
	_listener.add(_session.ev_started, _on_session_started)
	_listener.add(_session.ev_ticked, _on_ticked)
	_listener.add(_session.ev_rolled_back, _on_rolled_back)
	_listener.add(_gate.ev_point, _on_point_confirmed)
	_listener.add(_gate.ev_match_over, _on_match_over_confirmed)
	_listener.add(_gate.ev_buff, _on_buff_confirmed)
	_listener.add(_session.ev_status, func(text: String) -> void: game_events.ev_status.emit(text))
	_listener.add(_session.ev_stopped, _on_session_stopped)
	_listener.add(_session.ev_aborted, _on_session_aborted)

	_listener.add(game_events.ev_pause_requested, func() -> void: _session.set_paused(true))
	_listener.add(game_events.ev_resume_requested, func() -> void: _session.set_paused(false))
	_listener.add(game_events.ev_exit_requested, _on_exit_requested)
	_listener.add(game_events.ev_event_pick_selected, func(index: int) -> void: _inputs.set_pick(index + 1, false))
	_listener.add(game_events.ev_event_pick_confirmed, func() -> void: _inputs.set_pick(_inputs.pick_offer(), true))

	var local_slots := _inputs.local_slots()
	match_view.setup(_sim, _setup, local_slots)
	game_events.ev_match_started.emit(_match_info(local_slots))
	_slot_shown.clear()
	_update_slots()
	_env_shown = []
	_update_env()
	_timer_shown.clear()
	_update_buff_timers()
	_theme_shown = -2
	_update_theme()
	_pick_shown = []
	_update_event_pick()
	_ready_shown.clear()
	_update_pick_ready()

	_log.info("match_start", {
		"mode": _mode_name(), "seed": _setup.match_seed, "players": _sim.player_count(),
		"teams": _sim.team_count(), "me": my_id, "bots": _bot_levels(),
	})
	var slot_peers: Array[int] = []
	for slot in _setup.slots():
		slot_peers.append(slot.peer_id)
	_session.setup(slot_peers, LogChannel.new("net", log_settings))


## Levels the bots of this match play at (log).
func _bot_levels() -> Array[int]:
	var out: Array[int] = []
	for slot in _setup.slots():
		if slot.is_bot and ai_levels != null:
			out.append(ai_levels.resolve(slot.bot_level))
	return out


func deinit() -> void:
	if _session != null:
		if _finished:
			_session.shutdown()
		else:
			_session.leave()
	_listener.deinit()
	super.deinit()


func _step(inputs: Array) -> int:
	_sim.step(inputs)
	return _sim.state.tick


func _process(_delta: float) -> void:
	if _session == null or _finished:
		return
	_gate.release(_session.confirmed_tick())
	_update_slots()
	_update_env()
	_update_buff_timers()
	_update_theme()
	_update_event_pick()
	_update_pick_ready()
	if _gate.is_over_confirmed() and _sim.state.phase_ticks >= end_linger_ticks:
		_finish(false, MatchSession.AbortReason.NONE)


## The HUD slot follows the sim (predicted ticks too: it is instant feedback, like a touch pulse).
func _update_slots() -> void:
	var local_slots := _inputs.local_slots()
	_slot_shown.resize(local_slots.size())
	for k in local_slots.size():
		var player := _sim.state.players[local_slots[k]]
		var shown := [player.slot, player.out]
		if _slot_shown[k] == shown:
			continue
		_slot_shown[k] = shown
		game_events.ev_slot_changed.emit(k, _slot_info(player))


## World event banner: «⚠ Луна через 1.2 с» while announced, «Л Луна · 7 с» while it runs.
func _update_env() -> void:
	var state := _sim.state
	var text := ""
	var color := Color.WHITE
	var warning := false
	var share := 0.0
	if state.env_def >= 0:
		var def := buff_catalog.buff(state.env_def)
		if def != null:
			text = "! %s через %.1f с" % [def.title, float(state.env_warn) / float(VolleySim.TICK_RATE)]
			color = def.color
			warning = true
	else:
		var event := _sim.buffs.active_event()
		if event != null:
			var def := buff_catalog.buff(event.def)
			text = "%s %s" % [def.letter, def.title]
			if event.left >= 0: # -1 = the whole match
				text += " · %d с" % ceili(float(event.left) / float(VolleySim.TICK_RATE))
			color = def.color
			share = _share_left(event)
	var shown := [text, roundi(share * 100.0)]
	if shown == _env_shown:
		return
	_env_shown = shown
	game_events.ev_env_changed.emit({"text": text, "color": color, "warning": warning, "share": share})


## Rally theme banner: «≈ Тема: Затоп» while the rally has one.
func _update_theme() -> void:
	var theme := _sim.buffs.active_theme()
	var def := buff_catalog.buff(theme.def) if theme != null else null
	var id := def.id if def != null else -1
	if id == _theme_shown:
		return
	_theme_shown = id
	if def == null:
		game_events.ev_theme_changed.emit({"text": ""})
	else:
		game_events.ev_theme_changed.emit({"text": "%s Тема: %s" % [def.letter, def.title], "color": def.color})


## Each local player's buff that ends soonest (pickup buffs on it or its team), as a time bar.
func _update_buff_timers() -> void:
	var local_slots := _inputs.local_slots()
	_timer_shown.resize(local_slots.size())
	for k in local_slots.size():
		var i := local_slots[k]
		var team := _sim.state.players[i].team
		var soonest: SimBuff = null
		for buff in _sim.state.buffs:
			if buff.left <= 0:
				continue
			var mine := (buff.target_kind == SimBuff.Target.PLAYER and buff.target == i) \
				or (buff.target_kind == SimBuff.Target.TEAM and buff.target == team)
			var def := buff_catalog.buff(buff.def)
			if not mine or def == null or def.kind != BuffDef.Kind.PICKUP:
				continue
			if soonest == null or buff.left < soonest.left:
				soonest = buff
		var info := {"text": ""}
		if soonest != null:
			var def := buff_catalog.buff(soonest.def)
			info = {"text": "%s %s" % [def.letter, def.title], "color": def.color, "share": _share_left(soonest)}
		var shown := [info["text"], roundi(float(info.get("share", 0.0)) * 100.0)]
		if _timer_shown[k] == shown:
			continue
		_timer_shown[k] = shown
		game_events.ev_buff_timer.emit(k, info)


## Event pick window (predicted ticks too, like the slot: the pick starts a point pause after the
## goal, which is confirmed by then): «choose» when a player on this device picks, else «wait».
## The local pick shows at once; the sim's copy of it follows on the next tick.
func _update_event_pick() -> void:
	var state := _sim.state
	if state.phase != VolleySim.Phase.EVENT_PICK or state.pick_team < 0:
		if _pick_shown.is_empty():
			return
		_pick_shown = []
		_inputs.clear_pick()
		game_events.ev_event_pick_changed.emit({"mode": ""})
		return
	var local := _inputs.local_slots().has(state.pick_player)
	var left := maxi(0, _sim.buffs.ticks(_sim.param("event_pick_time")) - state.phase_ticks)
	var seconds := ceili(float(left) / float(VolleySim.TICK_RATE))
	var selected := state.pick_choice
	if local and _inputs.pick_offer() > 0:
		selected = _inputs.pick_offer() - 1
	var shown := [state.pick_player, state.pick_offers.duplicate(), selected, seconds, local]
	if shown == _pick_shown:
		return
	_pick_shown = shown
	var offers: Array = []
	if local:
		for def_id in state.pick_offers:
			offers.append(_offer_info(def_id, state.pick_player))
	game_events.ev_event_pick_changed.emit({
		"mode": "choose" if local else "wait", "seconds": seconds, "selected": selected, "offers": offers,
	})


## Each local player's «С» sign (predicted ticks too, like the slot): shown while the rules have
## the event pick, ready while its pick is ready and its pool is not empty.
func _update_pick_ready() -> void:
	var local_slots := _inputs.local_slots()
	_ready_shown.resize(local_slots.size())
	var shown := _sim.param_b("event_pick_enabled")
	for k in local_slots.size():
		var i := local_slots[k]
		var ready := shown and EventPool.is_ready(_sim.state, i) and not EventPool.available(_sim, i).is_empty()
		var now := [shown, ready]
		if _ready_shown[k] == now:
			continue
		_ready_shown[k] = now
		game_events.ev_pick_ready_changed.emit(k, {"shown": shown, "ready": ready})


## What the pick window shows of event `def_id` for player `player`: its level after this pick and
## that level's numbers.
func _offer_info(def_id: int, player: int) -> Dictionary:
	var def := buff_catalog.buff(def_id)
	if def == null:
		return {"title": "#%d" % def_id, "letter": "?", "color": Color.WHITE, "level": 1, "params": []}
	var level := mini(EventPool.level_of(_sim.state, player, def_id) + 1, _sim.param_i("event_max_level"))
	var params: Array = []
	for row: Array in def.level_rows(level):
		params.append([row[0], _number_text(float(row[1]))])
	return {
		"title": def.title, "letter": def.letter, "color": def.color, "icon": def.icon,
		"description": def.description, "level": level, "params": params,
	}


## «15», «1.5», «0.25»: whole numbers without a fraction, at most two decimals.
static func _number_text(value: float) -> String:
	if is_equal_approx(value, roundf(value)):
		return str(roundi(value))
	return String.num(value, 2)


static func _share_left(buff: SimBuff) -> float:
	if buff.left < 0:
		return 0.0
	var total := buff.age + buff.left
	return float(buff.left) / float(total) if total > 0 else 0.0


func _slot_info(player: SimPlayer) -> Dictionary:
	var def := buff_catalog.buff(player.slot) if player.slot >= 0 else null
	if def == null and _sim.param_b("self_destruct_enabled"):
		def = buff_catalog.empty_action
	if def == null:
		return {"letter": "", "title": "", "color": Color.WHITE, "out": player.out}
	return {"letter": def.letter, "title": def.title, "color": def.color, "out": player.out}


func _on_ticked(tick: int) -> void:
	match_view.capture(tick)
	_gate.on_ticked(tick)


func _on_rolled_back(_ticks: int) -> void:
	match_view.on_rolled_back()
	var undone := _gate.on_rolled_back()
	if undone > 0:
		_log.debug("point_rolled_back", {"count": undone, "tick": _sim.state.tick})


func _on_point_confirmed(team: int, reason: int, scores: Array, tick: int) -> void:
	game_events.ev_score_changed.emit(scores)
	game_events.ev_point.emit(team, reason)
	_log.info("point", {"team": team, "score": ":".join(scores.map(func(v): return str(v))),
		"reason": reason, "tick": tick})


func _on_buff_confirmed(event: String, data: Dictionary, tick: int) -> void:
	var kv := data.duplicate()
	kv["tick"] = tick
	_log.info(event, kv)


func _on_match_over_confirmed(winner_team: int, tick: int) -> void:
	_log.info("match_over", {"winner": winner_team, "tick": tick})
	game_events.ev_match_over.emit(winner_team)


func _on_session_started() -> void:
	_log.info("session_started", {"online": _online})
	game_events.ev_status.emit("")


func _on_session_stopped() -> void:
	# Online guest: the host already saw the final confirmed tick and stopped the match.
	if _finished:
		return
	if _sim.is_match_over():
		_finish(false, MatchSession.AbortReason.NONE)
	else:
		_abort(MatchSession.AbortReason.STOPPED)


func _on_session_aborted(reason: MatchSession.AbortReason) -> void:
	_abort(reason)


func _abort(reason: MatchSession.AbortReason) -> void:
	if _finished:
		return
	_log.warn("match_abort", {"reason": MatchSession.abort_reason_name(reason), "tick": _sim.state.tick})
	game_events.ev_status.emit(MatchSession.abort_reason_text(reason))
	_finished = true
	_session.shutdown()
	await get_tree().create_timer(abort_delay_sec).timeout
	if not is_inside_tree():
		return
	root_events.ev_exit_game.emit(_build_result(true, reason))


func _finish(aborted: bool, reason: MatchSession.AbortReason) -> void:
	_finished = true
	_session.shutdown()
	var result := _build_result(aborted, reason)
	_log.info("match_end", {"winner": result["winner_team"], "score": ":".join(result["scores"].map(func(v): return str(v))),
		"ticks": _sim.state.tick})
	root_events.ev_exit_game.emit(result)


func _on_exit_requested() -> void:
	if _finished:
		return
	_finished = true
	_log.info("match_exit_by_player", {"tick": _sim.state.tick})
	_session.leave()
	# Back to the menu closes an online room by itself (HFSM App/Online/Room).
	root_events.ev_return_to_menu.emit({})


func _build_result(aborted: bool, reason: MatchSession.AbortReason) -> Dictionary:
	return {
		"match_setup": _setup,
		"start": _start,
		"scores": _sim.state.scores.duplicate(),
		"winner_team": _sim.state.winner_team,
		"local_teams": _local_teams(_inputs.local_slots()),
		"team_names": _team_names(),
		"online": _online,
		"aborted": aborted,
		"reason": reason,
	}


func _match_info(local_slots: Array[int]) -> Dictionary:
	return {"team_names": _team_names(), "local_teams": _local_teams(local_slots), "online": _online}


func _team_names() -> Array:
	var names: Array = []
	for team in _setup.teams:
		var slot_names: Array = []
		for slot in team.slots:
			slot_names.append(slot.display_name)
		names.append(", ".join(slot_names))
	return names


func _local_teams(local_slots: Array[int]) -> Array:
	var teams: Array = []
	for slot in local_slots:
		var team := _setup.slot_team(slot)
		if not teams.has(team):
			teams.append(team)
	return teams


func _mode_name() -> String:
	if _online:
		return "online"
	return "local_2p" if _setup.local_human_count() > 1 else "vs_ai"
