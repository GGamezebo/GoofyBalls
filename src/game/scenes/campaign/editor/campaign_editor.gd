extends IScene

## Level editor (HFSM `CampaignEditor`, dev builds only, above the level list): edits
## `store.selected()` in place, saves by itself a moment after the last change. Tabs are buttons
## that point one `ResourceInspector` at a part of the level; «Игроки» picks a blob in the
## `FighterStrip`, «Бафы» also has the level's own versions of buffs. `LevelPreview` on the right
## shows the picked blob and the court as they are now. «Играть» starts the level and the match
## comes back here. «Поделиться» sends the level as a message, for the list on the computer.

enum Tab { LEVEL, FIGHTERS, PHYSICS, ARENA, RULES, BUFFS }

## Fields of a fighter that mean nothing for the player's own blob.
const HERO_SKIP: PackedStringArray = ["name", "bot_level"]
const SKIP: PackedStringArray = ["id", "icon"]

@export var store: CampaignStore
@export var launcher: CampaignLauncher
@export var root_events: RootEvents
@export var log_settings: LogSettings
@export var presets: GamePresetList
@export var buff_catalog: BuffCatalog
@export var block_types: BuffBlockTypes
@export var field_titles: FieldTitles
@export_group("Nodes")
@export var close_button: Button
@export var play_button: Button
@export var share_button: Button
@export var title_label: Label
@export var status_label: Label
## In `Tab` order.
@export var tab_buttons: Array[Button] = []
@export var fighters: FighterStrip
@export var scroll: ScrollContainer
@export var inspector: ResourceInspector
@export var preset_row: Control
@export var preset_pick: OptionButton
@export var preset_button: Button
@export var all_fields_toggle: BaseButton
@export var own_buff_box: Control
@export var own_buff_row: BuffRefRow
@export var own_buff_button: Button
@export var own_buff_inspector: ResourceInspector
@export var preview: LevelPreview
@export var buff_picker: BuffPicker
@export var save_timer: Timer

var _listener := EventListener.new()
var _log: LogChannel
var _level: CampaignLevel
var _tab: Tab = Tab.LEVEL
var _preset_names: Array[String] = []
## The buff the «own numbers» box is about, as the game has it.
var _own_buff_def: BuffDef


func initialize(_data: Dictionary) -> void:
	_log = LogChannel.new("campaign", log_settings)
	_level = store.selected()
	if _level == null: # F6
		_level = store.levels()[0] if not store.levels().is_empty() else store.add()
		store.selected_id = _level.id
	_level.own_configs()
	_listener.add(close_button.pressed, _close)
	_listener.add(play_button.pressed, _play)
	_listener.add(share_button.pressed, _share)
	_listener.add(save_timer.timeout, _save)
	for k in tab_buttons.size():
		_listener.add(tab_buttons[k].pressed, _open_tab.bind(k))
	_fill_presets()
	_listener.add(preset_button.pressed, _take_preset)
	_listener.add(all_fields_toggle.pressed, _show_tab)
	for each: ResourceInspector in [inspector, own_buff_inspector]:
		each.choices = _choices
		each.types = _types
		each.titles = field_titles.titles
		each.empty_titles = field_titles.empty_titles
		each.skip = SKIP
	inspector.pickers = {"BuffDef": _pick_level_buff}
	own_buff_inspector.pickers = {"BuffDef": _pick_any_buff}
	_listener.add(inspector.ev_changed, _on_changed)
	_listener.add(own_buff_inspector.ev_changed, func(_r: Resource, _k: String) -> void: _touch())
	var hero_character := launcher.character_choice.p1
	fighters.setup(_level, hero_character)
	_listener.add(fighters.ev_changed, _touch)
	_listener.add(fighters.ev_picked, _on_fighter_picked)
	preview.setup(_level, buff_catalog, hero_character)
	buff_catalog.ensure_built()
	_own_buff_def = buff_catalog.buffs[0] if _level.own_buffs.is_empty() else buff_catalog.buff(_level.own_buffs[0].id)
	_listener.add(own_buff_row.ev_open, func() -> void: _pick_any_buff("", _open_own_buff))
	_listener.add(own_buff_button.pressed, _toggle_own_buff)
	_show_title()
	fighters.pick(mini(1, _level.enemies.size()))
	_open_tab(Tab.LEVEL)
	_log.info("editor_open", {"level": _level.id})


func deinit() -> void:
	if not save_timer.is_stopped():
		_save()
	_listener.deinit()
	super.deinit()


# --- header --------------------------------------------------------------------------------

func _close() -> void:
	_flush()
	add_event("ev.open_campaign")


func _play() -> void:
	_flush()
	_log.info("play", {"level": _level.id, "from": "editor"})
	launcher.play(_level, "ev.open_campaign_editor")


## Copied in any case; a phone also opens its «share» window.
func _share() -> void:
	_flush()
	var message := store.message_of(_level)
	DisplayServer.clipboard_set(message)
	status_label.text = "Скопировано"
	root_events.ev_share_text.emit({"title": _level.title, "text": message})
	_log.info("share", {"level": _level.id, "letters": message.length()})


func _show_title() -> void:
	title_label.text = _level.title


## The level changed: show it now, save once the changes stop.
func _touch() -> void:
	fighters.refresh()
	preview.refresh()
	status_label.text = "…"
	save_timer.start()


func _flush() -> void:
	if not save_timer.is_stopped():
		_save()


func _save() -> void:
	save_timer.stop()
	store.save(_level)
	status_label.text = "Сохранено"


# --- tabs ----------------------------------------------------------------------------------

func _open_tab(tab: Tab) -> void:
	_tab = tab
	for k in tab_buttons.size():
		tab_buttons[k].set_pressed_no_signal(k == tab)
	_show_tab()
	scroll.scroll_vertical = 0


func _show_tab() -> void:
	var config := _tab_config()
	preset_row.visible = config != null
	fighters.visible = _tab == Tab.FIGHTERS
	own_buff_box.visible = _tab == Tab.BUFFS
	inspector.skip = SKIP
	inspector.only_item = {}
	match _tab:
		Tab.LEVEL:
			inspector.only = PackedStringArray(["title", "description"])
		Tab.FIGHTERS:
			if fighters.index() == 0:
				inspector.only = PackedStringArray(["hero"])
				inspector.skip = SKIP + HERO_SKIP
			else:
				inspector.only = PackedStringArray(["enemies"])
				inspector.only_item = {"enemies": fighters.index() - 1}
		Tab.BUFFS:
			inspector.only = PackedStringArray(["start_buffs", "only_buffs"])
		_:
			inspector.only = PackedStringArray() if all_fields_toggle.button_pressed \
				else PackedStringArray(field_titles.titles.keys())
	inspector.inspect(config if config != null else _level)
	if _tab == Tab.BUFFS:
		_show_own_buff()


func _on_fighter_picked(index: int) -> void:
	preview.pick(index)
	if _tab == Tab.FIGHTERS:
		_open_tab(_tab)


## The config a preset can fill (physics, court, rules); null on the other tabs.
func _tab_config() -> Resource:
	match _tab:
		Tab.PHYSICS:
			return _level.physics
		Tab.ARENA:
			return _level.arena
		Tab.RULES:
			return _level.rules
	return null


func _fill_presets() -> void:
	preset_pick.clear()
	_preset_names.clear()
	for preset_name in presets.presets:
		_preset_names.append(preset_name)
		preset_pick.add_item(presets.presets[preset_name].title)
	preset_pick.select(maxi(0, _preset_names.find(presets.default_name)))


func _take_preset() -> void:
	var preset := presets.presets[_preset_names[preset_pick.selected]]
	match _tab:
		Tab.PHYSICS:
			_level.physics = preset.physics
		Tab.ARENA:
			_level.arena = preset.arena
		Tab.RULES:
			_level.rules = preset.rules
	_level.own_configs()
	_show_tab()
	_touch()


func _on_changed(resource: Resource, key: String) -> void:
	_touch()
	if resource == _level and key == "title":
		_show_title()
	elif resource == _level and key == "enemies": # moved or deleted: the strip knows who is picked now
		preview.pick(fighters.index())
		_show_tab.call_deferred()


# --- buffs ---------------------------------------------------------------------------------

## For a field of the level: a start buff, or the list of buffs that may appear.
func _pick_level_buff(key: String, on_pick: Callable) -> void:
	var used: Array[int] = []
	if key == "only_buffs":
		var decks: Array[BuffDef] = []
		for kind: BuffDef.Kind in [BuffDef.Kind.PICKUP, BuffDef.Kind.ENV, BuffDef.Kind.THEME]:
			decks.append_array(buff_catalog.deck(kind))
		for def in _level.only_buffs:
			used.append(def.id)
		buff_picker.open("Отметь, что может появиться", decks, used, _toggle_only_buff, true)
		return
	for start in _level.start_buffs:
		if start != null and start.buff != null:
			used.append(start.buff.id)
	buff_picker.open("Выбери баф", buff_catalog.buffs, used, on_pick)


func _toggle_only_buff(def: BuffDef) -> void:
	if _level.only_buffs.has(def):
		_level.only_buffs.erase(def)
	else:
		_level.only_buffs.append(def)
	_show_tab()
	_touch()


## Marked: buffs with numbers of the level's own.
func _pick_any_buff(_key: String, on_pick: Callable) -> void:
	var used: Array[int] = []
	for own in _level.own_buffs:
		used.append(own.id)
	var all := buff_catalog.buffs.duplicate()
	if buff_catalog.empty_action != null:
		all.append(buff_catalog.empty_action)
	buff_picker.open("Выбери баф", all, used, on_pick)


func _open_own_buff(def: BuffDef) -> void:
	_own_buff_def = def
	_show_own_buff()


func _show_own_buff() -> void:
	var own := _level.own_buff(_own_buff_def.id)
	own_buff_row.setup("Баф", own if own != null else _own_buff_def, false)
	own_buff_button.text = "Настроить" if own == null else "Вернуть обычный"
	own_buff_inspector.inspect(own)


func _toggle_own_buff() -> void:
	var own := _level.own_buff(_own_buff_def.id)
	if own != null:
		_level.own_buffs.erase(own)
	else:
		_level.own_buffs.append(_own_buff_def.duplicate(true))
	_show_own_buff()
	_touch()


# --- what the inspectors offer -------------------------------------------------------------

func _choices(base_class: String) -> Array:
	var out: Array = []
	if base_class == "HazardDef":
		for def in buff_catalog.hazards:
			out.append([def.title, def])
	return out


func _types(base_class: String) -> Array:
	match base_class:
		"LevelFighter":
			return [["Свой", LevelFighter]]
		"BlobLook":
			return [["Своя", BlobLook]]
		"StartBuff":
			return [["Баф", StartBuff]]
	return block_types.of_base(base_class)
