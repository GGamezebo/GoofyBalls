class_name ConfigDebugTab
extends DebugTab

## "Конфиги": the game's default configs (.tres) a designer tunes, one sub-tab (ConfigEditor) per
## entry of `configs`. Always open (menu or battle); while a battle is in the tree its editors may
## apply their values to it. A new designer config = one more DebugConfigDef in `configs`.
## The picker on top chooses a whole GamePreset: every config with a `sim_section` ("physics",
## "arena", "rules") is then that preset's one, switched on, so the whole preset goes into the
## running offline battle and the next ones. The game itself keeps the setups' presets (the default preset, Goo for now).
## Preset name field (folder and file names): a new name → «Клонировать» saves the picked preset,
## with the values the editors show now, as a new preset (own folder next to `game_presets.tres`
## and an entry there); an existing name → «Сохранить» writes the values into that preset's
## files. «Удалить» removes a preset everywhere, files too; the default one can't be. Editor
## runs only (exported builds can't write res://).

@export var configs: Array[DebugConfigDef] = []
## Whole presets to choose from (`game_presets.tres`); the first one is picked at start.
@export var preset_list: GamePresetList
@export var preset_picker: OptionButton
## Preset name: picks «Клонировать» (new name) or «Сохранить» (existing one).
@export var name_edit: LineEdit
## «Клонировать» / «Сохранить».
@export var save_button: Button
@export var delete_button: Button
@export var preset_status: Label
## Save button text for a new name / an existing one.
@export var clone_text: String = "Клонировать"
@export var save_text: String = "Сохранить"
@export var config_tabs: TabContainer
## ConfigEditor scene, one per config.
@export var editor_template: PackedScene

var _listener := EventListener.new()
var _editors: Array[ConfigEditor] = []
var _memory: Dictionary = {}
var _target: Node
## Preset names in picker order.
var _names: Array[String] = []


func attach(_target_node: Node, memory: Dictionary) -> void:
	_memory = memory
	_fill_picker()
	_listener.add(preset_picker.item_selected, _on_preset_selected)
	_listener.add(name_edit.text_changed, _on_name_changed)
	_listener.add(save_button.pressed, _on_save_pressed)
	_listener.add(delete_button.pressed, _on_delete_pressed)
	name_edit.text = _picked_name()
	preset_status.text = "" if GamePresetSaver.can_write() else "Сохранять пресеты можно только при запуске из редактора."
	_refresh_buttons()
	_build_editors(false)


func detach() -> void:
	_listener.deinit()
	_free_editors()


func on_target_changed(target: Node) -> void:
	_target = target
	for editor in _editors:
		editor.set_battle(target)


func _fill_picker() -> void:
	preset_picker.clear()
	_names.clear()
	if preset_list != null:
		for preset_name in preset_list.presets:
			var preset: GamePreset = preset_list.presets[preset_name]
			_names.append(preset_name)
			preset_picker.add_item(preset.title if preset != null and not preset.title.is_empty() else preset_name)
	if not _names.has(_picked_name()):
		var default_name := preset_list.default_name if preset_list != null else ""
		_memory["preset"] = default_name if _names.has(default_name) else (_names[0] if not _names.is_empty() else "")
	preset_picker.select(_names.find(_picked_name()))


func _picked_name() -> String:
	return str(_memory.get("preset", ""))


func _on_preset_selected(index: int) -> void:
	_memory["preset"] = _names[index]
	log_channel.info("preset_picked", {"preset": _names[index]})
	name_edit.text = _names[index]
	_refresh_buttons()
	_rebuild(true)


## Editors again for the picked preset. `switch_on`: its configs go into play.
func _rebuild(switch_on: bool) -> void:
	var tab := config_tabs.current_tab
	_free_editors()
	_build_editors(switch_on)
	config_tabs.current_tab = clampi(tab, 0, config_tabs.get_tab_count() - 1)
	for editor in _editors:
		editor.set_battle(_target)


func _on_name_changed(_text: String) -> void:
	_refresh_buttons()


func _typed_name() -> String:
	return name_edit.text.strip_edges()


func _refresh_buttons() -> void:
	var typed := _typed_name()
	var exists := preset_list != null and preset_list.presets.has(typed)
	var can_write := GamePresetSaver.can_write()
	save_button.text = save_text if exists else clone_text
	save_button.disabled = not can_write or not (exists or GamePresetSaver.is_valid_name(typed))
	delete_button.disabled = not can_write or not exists or typed == preset_list.default_name


## Field values the editors show now for a preset's configs: section → {field: value}.
func _values_of(preset: GamePreset) -> Dictionary:
	var out := {}
	if preset == null:
		return out
	for section in GamePresetSaver.FILES:
		var config: Resource = preset.get(section)
		if config != null:
			out[section] = (_memory.get(config.resource_path, {}) as Dictionary).get("values", {})
	return out


func _on_save_pressed() -> void:
	var preset_name := _typed_name()
	var existing := preset_list.presets.has(preset_name)
	var error := ""
	if existing:
		error = GamePresetSaver.save(preset_list, preset_name, _values_of(preset_list.presets[preset_name]))
	else:
		error = GamePresetSaver.clone(preset_list, _preset(), preset_name, _values_of(_preset()))
	if not error.is_empty():
		preset_status.text = error
		log_channel.warn("preset_save_failed", {"preset": preset_name, "clone": not existing})
		return
	log_channel.info("preset_cloned" if not existing else "preset_saved", {"preset": preset_name, "from": _picked_name()})
	preset_status.text = "%s: %s" % ["Сохранён" if existing else "Создан", preset_list.presets[preset_name].resource_path.get_base_dir()]
	if not existing:
		_memory["preset"] = preset_name
		_fill_picker()
	_refresh_buttons()
	_rebuild(not existing)


func _on_delete_pressed() -> void:
	var preset_name := _typed_name()
	var preset: GamePreset = preset_list.presets.get(preset_name)
	var error := GamePresetSaver.delete(preset_list, preset_name)
	if not error.is_empty():
		preset_status.text = error
		log_channel.warn("preset_delete_failed", {"preset": preset_name})
		return
	log_channel.info("preset_deleted", {"preset": preset_name})
	preset_status.text = "Удалён: %s" % preset_name
	if preset != null:
		for section in GamePresetSaver.FILES:
			var config: Resource = preset.get(section)
			if config != null:
				_memory.erase(config.resource_path)
	var was_picked := preset_name == _picked_name()
	_fill_picker()
	name_edit.text = _picked_name()
	_refresh_buttons()
	if was_picked:
		_rebuild(true)


func _preset() -> GamePreset:
	if preset_list == null:
		return null
	return preset_list.presets.get(str(_memory.get("preset", "")))


## One editor per config; sim configs come from the picked preset. `switch_on`: the preset's
## configs start switched on, so picking a preset puts all of it into play.
func _build_editors(switch_on: bool) -> void:
	var preset := _preset()
	for def in configs:
		var shown := def
		var field := "" if def == null else (def.preset_field if not def.preset_field.is_empty() else def.sim_section)
		if not field.is_empty() and preset != null and preset.get(field) != null:
			shown = def.duplicate() as DebugConfigDef
			shown.config = preset.get(field)
			if def.sim_section.is_empty():
				shown.apply_to = def.config
		if shown == null or shown.config == null or shown.config.resource_path.is_empty():
			log_channel.warn("config_without_file", {"title": def.title if def != null else ""})
			continue
		var editor := editor_template.instantiate() as ConfigEditor
		config_tabs.add_child(editor)
		config_tabs.set_tab_title(config_tabs.get_tab_idx_from_control(editor), shown.title)
		var key := shown.config.resource_path
		if not _memory.has(key):
			_memory[key] = {}
		if switch_on and not field.is_empty() and (_memory[key] as Dictionary).has("enabled"):
			_memory[key]["enabled"] = true
		editor.setup(shown, _memory[key], log_channel)
		_editors.append(editor)


func _free_editors() -> void:
	for editor in _editors:
		editor.teardown()
		config_tabs.remove_child(editor)
		editor.queue_free()
	_editors.clear()
