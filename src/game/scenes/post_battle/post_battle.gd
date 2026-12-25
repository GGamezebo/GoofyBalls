extends IScene

## Results context (concept/ui-results): «ПОБЕДА!» / «ПОРАЖЕНИЕ» (or the winner's name when two
## players share one PC), final score, «↻ Реванш» and «Дальше ›». An online rematch starts when
## both players pressed it (App/Online handles that through OnlineEvents).
## ‹ Сложность › (only where `MatchSetup.bot_level_open`): bot difficulty of the rematch and of the
## next «Против AI», kept in the shared `bot_level_choice`.

@export var root_events: RootEvents
@export var online_events: OnlineEvents
@export var palette: TeamPalette
@export var log_settings: LogSettings
## F6: shown with a fake result built from this setup.
@export var preview_setup: MatchSetup
@export var title_label: Label
@export var score_label: Label
@export var subtitle_label: Label
@export var status_label: Label
@export var rematch_button: Button
@export var next_button: Button
@export var ai_levels: AiLevelSet
@export var bot_level_choice: BotLevelChoice
@export var level_row: Control
@export var prev_level_button: Button
@export var next_level_button: Button
@export var level_label: Label
@export var hero_blob: BlobView
## Idle hop of the hero blob.
@export var hero_idle: BlobIdleConfig
@export var hero_radius_px: float = 130.0

var _listener := EventListener.new()
var _log: LogChannel
var _result: Dictionary = {}
var _online: bool = false
var _hop: BlobIdle
var _hero_base := Vector2.ZERO


func initialize(data: Dictionary) -> void:
	_log = LogChannel.new("results", log_settings)
	_result = data if data.has("scores") else _preview_result()
	_hop = BlobIdle.new(hero_idle)
	_online = bool(_result.get("online", false))
	_listener.add(rematch_button.pressed, _on_rematch)
	_listener.add(next_button.pressed, _on_next)
	_listener.add(prev_level_button.pressed, _step_level.bind(-1))
	_listener.add(next_level_button.pressed, _step_level.bind(1))
	_listener.add(online_events.ev_rematch_status, func(status: RoomFlow.RematchStatus) -> void: _set_status(_rematch_text(status)))
	_listener.add(online_events.ev_opponent_left, _on_opponent_left)
	_show_result()
	level_row.visible = not _online and _played_setup().bot_level_open
	bot_level_choice.level = ai_levels.resolve(bot_level_choice.level)
	_show_level()
	next_button.grab_focus()


func deinit() -> void:
	_listener.deinit()
	super.deinit()


func _process(delta: float) -> void:
	if hero_blob == null or _hop == null:
		return
	_hop.advance(delta)
	hero_blob.apply(_hero_base - Vector2(0.0, _hop.height), _hop.speed, _hop.grounded,
		_hero_base.y + hero_radius_px, _hero_base + Vector2(0.0, -400.0), delta)


func _show_result() -> void:
	var scores: Array = _result.get("scores", [0, 0])
	var winner := int(_result.get("winner_team", -1))
	var local_teams: Array = _result.get("local_teams", [])
	var names: Array = _result.get("team_names", [])
	score_label.text = " : ".join(scores.map(func(v): return str(v)))
	subtitle_label.text = ""
	_set_status("")

	var title := ""
	var color := Color("#FFD20A")
	if bool(_result.get("aborted", false)):
		title = "МАТЧ ПРЕРВАН"
		color = Color("#A6B4D2")
		subtitle_label.text = MatchSession.abort_reason_text(int(_result.get("reason", MatchSession.AbortReason.NONE)) as MatchSession.AbortReason)
		rematch_button.disabled = _online
	elif local_teams.size() == 1:
		var won := local_teams.has(winner)
		title = "ПОБЕДА!" if won else "ПОРАЖЕНИЕ"
		color = Color("#FFD20A") if won else palette.color(1)
	else:
		title = "%s победил!" % (str(names[winner]) if winner >= 0 and winner < names.size() else "")
		color = palette.color(maxi(winner, 0))
	title_label.text = title
	title_label.add_theme_color_override("font_color", color)

	if hero_blob != null:
		var hero_team: int = winner if winner >= 0 else 0
		if local_teams.size() == 1:
			hero_team = int(local_teams[0])
		hero_blob.setup(palette.color(hero_team), hero_radius_px, "", false)
		hero_blob.name_label.visible = false
		_hero_base = hero_blob.position
	_log.info("open", {"winner": winner, "aborted": _result.get("aborted", false), "online": _online})


func _on_rematch() -> void:
	if _online:
		rematch_button.disabled = true
		online_events.ev_rematch_request.emit()
		return
	var next := _played_setup().duplicate(true) as MatchSetup
	next.match_seed = randi()
	if next.bot_level_open:
		next.set_bot_level(bot_level_choice.level)
	_log.info("rematch_local")
	var payload := (_result.get("start", {}) as Dictionary).duplicate()
	payload["match_setup"] = next
	root_events.ev_start_game.emit(payload)


func _played_setup() -> MatchSetup:
	var setup := _result.get("match_setup") as MatchSetup
	return setup if setup != null else preview_setup


func _step_level(step: int) -> void:
	bot_level_choice.level = clampi(bot_level_choice.level + step, 1, ai_levels.count())
	_show_level()
	_log.info("bot_level_pick", {"level": bot_level_choice.level})


func _show_level() -> void:
	level_label.text = "Сложность %d" % bot_level_choice.level
	prev_level_button.disabled = bot_level_choice.level <= 1
	next_level_button.disabled = bot_level_choice.level >= ai_levels.count()


## Back to the menu closes an online room by itself (HFSM App/Online/Room).
func _on_next() -> void:
	root_events.ev_return_to_menu.emit({})


func _on_opponent_left() -> void:
	rematch_button.disabled = true
	_set_status("Соперник вышел из комнаты")


static func _rematch_text(status: RoomFlow.RematchStatus) -> String:
	match status:
		RoomFlow.RematchStatus.OPPONENT_GONE:
			return "Соперник уже вышел"
		RoomFlow.RematchStatus.WAITING_OPPONENT:
			return "Ждём соперника…"
		RoomFlow.RematchStatus.OPPONENT_WANTS:
			return "Соперник хочет реванш!"
	return ""


func _set_status(text: String) -> void:
	status_label.text = text
	status_label.visible = not text.is_empty()


func _preview_result() -> Dictionary:
	return {
		"match_setup": preview_setup, "scores": [7, 4], "winner_team": 0, "local_teams": [0],
		"team_names": ["Ты", "Бот"], "online": false, "aborted": false, "reason": MatchSession.AbortReason.NONE,
	}
