class_name Hud
extends CanvasLayer

## Match HUD (concept/ui-match): score on top, pause button, big "ОЧКО!" flash, status line,
## pause menu and touch controls. Lives on GameEvents only: subscribes itself on `_ready`,
## unsubscribes on `_exit_tree`, talks back through GameEvents (pause / resume / exit requests).
## The game scene holds no reference to it.

@export var game_events: GameEvents
@export var palette: TeamPalette
@export var score_labels: Array[Label] = []
@export var name_labels: Array[Label] = []
@export var point_label: Label
@export var point_sub_label: Label
@export var status_label: Label
@export var pause_button: Button
@export var pause_overlay: Control
@export var resume_button: Button
@export var exit_button: Button
@export var pause_note: Label
@export var virtual_controls: VirtualControls
## Pickup slot of each local player (P1 bottom left, P2 bottom right). On a touch screen P1's slot
## is shown on the «Действие» button instead.
@export var slots: Array[HudSlot] = []
## World event banner (bottom centre).
@export var env_label: Label
## Theme of this rally (top, under the score).
@export var theme_label: Label
## Time bar of the running world event (under the banner).
@export var env_timer: HudTimer
## Per local player: time bar of the buff on it that ends soonest.
@export var buff_timers: Array[HudTimer] = []
## Per local player: the «С» event pick sign above its buff slot (P1 left, P2 right). On a touch
## screen P1's sign sits above the «Действие» button instead (`touch_pick_badge`).
@export var pick_badges: Array[HudPickBadge] = []
@export var touch_pick_badge: HudPickBadge

var _listener := EventListener.new()
var _info: Dictionary = {}
var _point_tween: Tween


func _ready() -> void:
	_listener.add(game_events.ev_match_started, _on_match_started)
	_listener.add(game_events.ev_score_changed, _on_score_changed)
	_listener.add(game_events.ev_point, _on_point)
	_listener.add(game_events.ev_match_over, _on_match_over)
	_listener.add(game_events.ev_status, _on_status)
	_listener.add(game_events.ev_slot_changed, _on_slot_changed)
	_listener.add(game_events.ev_env_changed, _on_env_changed)
	_listener.add(game_events.ev_buff_timer, _on_buff_timer)
	_listener.add(game_events.ev_theme_changed, _on_theme_changed)
	_listener.add(game_events.ev_pick_ready_changed, _on_pick_ready_changed)
	_listener.add(pause_button.pressed, _open_pause)
	_listener.add(resume_button.pressed, _close_pause)
	_listener.add(exit_button.pressed, func() -> void: game_events.ev_exit_requested.emit())
	pause_overlay.visible = false
	point_label.visible = false
	point_sub_label.visible = false
	status_label.visible = false
	for slot in slots:
		slot.visible = false
	env_label.visible = false
	env_timer.visible = false
	theme_label.visible = false
	for timer in buff_timers:
		timer.visible = false
	for badge in pick_badges:
		badge.visible = false
	touch_pick_badge.visible = false


func _exit_tree() -> void:
	_listener.deinit()
	virtual_controls.release_all()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		if pause_overlay.visible:
			_close_pause()
		else:
			_open_pause()
		get_viewport().set_input_as_handled()


func _open_pause() -> void:
	if pause_overlay.visible:
		return
	virtual_controls.release_all()
	pause_note.text = "Онлайн: это просто меню, матч идёт." if bool(_info.get("online", false)) else "Игра на паузе."
	pause_overlay.visible = true
	resume_button.grab_focus()
	game_events.ev_pause_requested.emit()


func _close_pause() -> void:
	if not pause_overlay.visible:
		return
	pause_overlay.visible = false
	game_events.ev_resume_requested.emit()


func _on_match_started(info: Dictionary) -> void:
	_info = info
	var names: Array = info.get("team_names", [])
	for team in score_labels.size():
		var color := palette.color(team)
		score_labels[team].add_theme_color_override("font_color", color)
		score_labels[team].text = "0"
		if team < name_labels.size():
			name_labels[team].add_theme_color_override("font_color", color.lightened(0.3))
			name_labels[team].text = str(names[team]) if team < names.size() else ""


func _on_score_changed(scores: Array) -> void:
	for team in mini(scores.size(), score_labels.size()):
		score_labels[team].text = str(scores[team])


func _on_point(team: int, reason: int) -> void:
	var sub := "Больше трёх касаний" if reason == VolleySim.Reason.TOUCHES else ""
	_flash("ОЧКО!", palette.color(team), sub, 0.9)


func _on_match_over(winner_team: int) -> void:
	var local_teams: Array = _info.get("local_teams", [])
	var names: Array = _info.get("team_names", [])
	var text := ""
	if local_teams.size() == 1:
		text = "ПОБЕДА!" if local_teams.has(winner_team) else "ПОРАЖЕНИЕ"
	else:
		text = "%s победил!" % (str(names[winner_team]) if winner_team < names.size() else "")
	_flash(text, palette.color(winner_team) if text != "ПОБЕДА!" else Color("#FFD20A"), "", 3.0)


func _on_slot_changed(local_index: int, info: Dictionary) -> void:
	var letter := str(info.get("letter", ""))
	if local_index == 0 and virtual_controls.visible:
		virtual_controls.show_action(letter, bool(info.get("out", false)))
		return
	if local_index >= slots.size():
		return
	if letter.is_empty():
		slots[local_index].visible = false
	else:
		slots[local_index].show_slot(info)


func _on_pick_ready_changed(local_index: int, info: Dictionary) -> void:
	if local_index == 0 and virtual_controls.visible:
		touch_pick_badge.show_badge(info)
	elif local_index < pick_badges.size():
		pick_badges[local_index].show_badge(info)


func _on_env_changed(info: Dictionary) -> void:
	var text := str(info.get("text", ""))
	env_label.visible = not text.is_empty()
	env_label.text = text
	env_label.add_theme_color_override("font_color", info.get("color", Color.WHITE))
	var running := not text.is_empty() and not bool(info.get("warning", false))
	env_timer.show_timer({"text": " " if running else "", "color": info.get("color", Color.WHITE), "share": info.get("share", 0.0)})


func _on_theme_changed(info: Dictionary) -> void:
	var text := str(info.get("text", ""))
	theme_label.visible = not text.is_empty()
	theme_label.text = text
	theme_label.add_theme_color_override("font_color", info.get("color", Color.WHITE))


func _on_buff_timer(local_index: int, info: Dictionary) -> void:
	if local_index < buff_timers.size():
		buff_timers[local_index].show_timer(info)


func _on_status(text: String) -> void:
	status_label.text = text
	status_label.visible = not text.is_empty()


func _flash(text: String, color: Color, sub: String, hold_sec: float) -> void:
	point_label.text = text
	point_label.add_theme_color_override("font_color", color)
	point_label.visible = true
	point_label.modulate.a = 1.0
	point_label.scale = Vector2(0.6, 0.6)
	point_sub_label.text = sub
	point_sub_label.visible = not sub.is_empty()
	point_sub_label.modulate.a = 1.0
	if _point_tween:
		_point_tween.kill()
	_point_tween = create_tween()
	_point_tween.tween_property(point_label, "scale", Vector2.ONE, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_point_tween.tween_interval(hold_sec)
	_point_tween.tween_property(point_label, "modulate:a", 0.0, 0.25)
	_point_tween.parallel().tween_property(point_sub_label, "modulate:a", 0.0, 0.25)
