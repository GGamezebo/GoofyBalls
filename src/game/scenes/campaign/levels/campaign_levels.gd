extends IScene

## Level list of the campaign (HFSM `CampaignLevels`): a card per level, «Играть» starts it and
## the match brings the player back here. Dev builds also add, copy, edit, move and delete levels
## on the spot (`CampaignStore`); run from the project, the list takes in levels shared by a phone.

@export var store: CampaignStore
@export var launcher: CampaignLauncher
@export var root_events: RootEvents
@export var log_settings: LogSettings
@export var card_template: PackedScene
@export var back_button: Button
@export var scroll: ScrollContainer
@export var cards: Container
@export var status_label: Label
@export var paste_button: Button
@export var add_button: Button
@export var restore_button: Button
@export var confirm: Control
@export var confirm_label: Label
@export var confirm_yes: Button
@export var confirm_no: Button

var _listener := EventListener.new()
var _log: LogChannel
## What «Да» in the confirmation does.
var _on_yes := Callable()


func initialize(_data: Dictionary) -> void:
	_log = LogChannel.new("campaign", log_settings)
	_listener.add(back_button.pressed, func() -> void: root_events.ev_return_to_menu.emit({}))
	_listener.add(add_button.pressed, _add)
	_listener.add(paste_button.pressed, func() -> void: _paste(DisplayServer.clipboard_get()))
	_listener.add(restore_button.pressed, _ask_restore)
	_listener.add(confirm_yes.pressed, _confirmed)
	_listener.add(confirm_no.pressed, confirm.hide)
	_listener.add(store.changed, _show_levels)
	add_button.visible = store.can_edit()
	paste_button.visible = store.use_project
	restore_button.visible = store.can_edit() and store.can_restore()
	confirm.hide()
	_show_levels()
	_log.info("open", {"levels": store.levels().size()})


func deinit() -> void:
	_listener.deinit()
	super.deinit()


## The editor above changed a level and closed.
func on_event(event_name: String, _data: Dictionary) -> void:
	if event_name == "ev.open_campaign":
		_show_levels()


func _show_levels() -> void:
	status_label.text = ""
	for child in cards.get_children():
		cards.remove_child(child)
		child.queue_free()
	var levels := store.levels()
	var selected: LevelCard = null
	for k in levels.size():
		var level := levels[k]
		var card := card_template.instantiate() as LevelCard
		cards.add_child(card)
		card.setup(level, store.can_edit(), k == 0, k == levels.size() - 1)
		card.ev_play.connect(_play.bind(level))
		card.ev_edit.connect(_edit.bind(level))
		card.ev_copy.connect(store.copy.bind(level))
		card.ev_delete.connect(_ask_delete.bind(level))
		card.ev_move.connect(func(step: int) -> void:
			store.selected_id = level.id
			store.move(level, step))
		if level.id == store.selected_id or selected == null:
			selected = card
	if selected != null:
		_focus(selected)


## Once the cards are laid out.
func _focus(card: LevelCard) -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	if is_instance_valid(card) and card.is_inside_tree():
		# The least scroll that shows the whole card. Set after the focus, which scrolls too.
		var wanted := clampf(scroll.scroll_vertical, card.position.y + card.size.y - scroll.size.y, card.position.y)
		card.play_button.grab_focus()
		scroll.scroll_vertical = int(wanted)


func _play(level: CampaignLevel) -> void:
	store.selected_id = level.id
	_log.info("play", {"level": level.id})
	launcher.play(level, "ev.open_campaign")


func _add() -> void:
	_edit(store.add())


## Levels from messages copied in a messenger (`LevelMessage`).
func _paste(text: String) -> void:
	var found := LevelMessage.read(text)
	_log.info("paste", {"levels": found.size()})
	if found.is_empty():
		status_label.text = "Скопируй сообщение целиком"
		return
	var here := PackedStringArray()
	for level in found:
		if store.by_id(level.id) != null:
			here.append("«%s»" % store.by_id(level.id).title)
	if here.is_empty():
		_put(found)
	else:
		_ask("Уже есть: %s. Заменить присланным?" % ", ".join(here), _put.bind(found))


func _put(found: Array[CampaignLevel]) -> void:
	var titles := PackedStringArray()
	for level in found:
		store.put(level)
		titles.append("«%s»" % level.title)
	status_label.text = "Вставлено: %s" % ", ".join(titles)


func _edit(level: CampaignLevel) -> void:
	store.selected_id = level.id
	add_event("ev.open_campaign_editor")


func _ask_delete(level: CampaignLevel) -> void:
	_ask("Удалить уровень «%s»?" % level.title, store.remove.bind(level))


func _ask_restore() -> void:
	_ask("Вернуть исходные уровни? Твои правки в них пропадут, новые уровни останутся.", store.restore)


func _ask(text: String, on_yes: Callable) -> void:
	confirm_label.text = text
	_on_yes = on_yes
	confirm.show()
	confirm_no.grab_focus()


func _confirmed() -> void:
	confirm.hide()
	_on_yes.call()
