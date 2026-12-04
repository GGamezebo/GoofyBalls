class_name ConfigDebugTab
extends DebugTab

## "Конфиги": the game's default configs (.tres) a designer tunes, one sub-tab (ConfigEditor) per
## entry of `configs`. Always open (menu or battle); while a battle is in the tree its editors may
## apply their values to it. A new designer config = one more DebugConfigDef in `configs`.
## The picker on top chooses a whole GamePreset: every config with a `sim_section` ("physics",
## "arena", "rules") is then that preset's one, switched on, so the whole preset goes into the
## running offline battle and the next ones. The game itself keeps the setups' presets (Classic).

@export var configs: Array[DebugConfigDef] = []
## Whole presets to choose from (`game_presets.tres`); the first one is picked at start.
@export var preset_list: GamePresetList
@export var preset_picker: OptionButton
@export var config_tabs: TabContainer
## ConfigEditor scene, one per config.
@export var editor_template: PackedScene

var _listener := EventListener.new()
var _editors: Array[ConfigEditor] = []
var _memory: Dictionary = {}
var _target: Node
## Preset ids in picker order.
var _ids: Array[String] = []


func attach(_target_node: Node, memory: Dictionary) -> void:
	_memory = memory
	preset_picker.clear()
	_ids.clear()
	if preset_list != null:
		for id in preset_list.presets:
			var preset: GamePreset = preset_list.presets[id]
			_ids.append(id)
			preset_picker.add_item(preset.title if preset != null and not preset.title.is_empty() else id)
	if not _ids.has(str(_memory.get("preset", ""))):
		_memory["preset"] = _ids[0] if not _ids.is_empty() else ""
	preset_picker.select(_ids.find(str(_memory["preset"])))
	_listener.add(preset_picker.item_selected, _on_preset_selected)
	_build_editors(false)


func detach() -> void:
	_listener.deinit()
	_free_editors()


func on_target_changed(target: Node) -> void:
	_target = target
	for editor in _editors:
		editor.set_battle(target)


func _on_preset_selected(index: int) -> void:
	_memory["preset"] = _ids[index]
	log_channel.info("preset_picked", {"preset": _ids[index]})
	var tab := config_tabs.current_tab
	_free_editors()
	_build_editors(true)
	config_tabs.current_tab = clampi(tab, 0, config_tabs.get_tab_count() - 1)
	for editor in _editors:
		editor.set_battle(_target)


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
		if def != null and preset != null and not def.sim_section.is_empty() and preset.get(def.sim_section) != null:
			shown = def.duplicate() as DebugConfigDef
			shown.config = preset.get(def.sim_section)
		if shown == null or shown.config == null or shown.config.resource_path.is_empty():
			log_channel.warn("config_without_file", {"title": def.title if def != null else ""})
			continue
		var editor := editor_template.instantiate() as ConfigEditor
		config_tabs.add_child(editor)
		config_tabs.set_tab_title(config_tabs.get_tab_idx_from_control(editor), shown.title)
		var key := shown.config.resource_path
		if not _memory.has(key):
			_memory[key] = {}
		if switch_on and not shown.sim_section.is_empty() and (_memory[key] as Dictionary).has("enabled"):
			_memory[key]["enabled"] = true
		editor.setup(shown, _memory[key], log_channel)
		_editors.append(editor)


func _free_editors() -> void:
	for editor in _editors:
		editor.teardown()
		config_tabs.remove_child(editor)
		editor.queue_free()
	_editors.clear()
