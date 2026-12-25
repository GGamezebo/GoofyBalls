class_name CampaignStore
extends Resource

## The campaign's levels and where their changes go (shared `.tres`, state is runtime only):
## - the game run from the editor → the project files (`scenarios/*.tres` and the list);
## - an exported debug build → `user_dir` on the device, on top of the built-in levels;
## - a release build → the built-in levels, nothing can be changed.
## `changed` = levels were added, removed or moved.

const INDEX_FILE := "index.json"

@export var builtin: CampaignLevelList
## What «+ Добавить» starts from.
@export var template: CampaignLevel
@export_dir var project_dir: String = "res://src/game/scenes/campaign/scenarios"
@export var user_dir: String = "user://campaign"
@export var log_settings: LogSettings

## Level opened, added or moved last, or the neighbor of a deleted one: the list scrolls to it,
## the editor edits it.
var selected_id: String = ""
## Off = changes go to `user_dir` even when run from the editor (tests).
var use_project: bool = OS.has_feature("editor")

var _levels: Array[CampaignLevel] = []
var _opened: bool = false
var _log: LogChannel


static func can_edit() -> bool:
	return OS.is_debug_build()


func levels() -> Array[CampaignLevel]:
	_open()
	return _levels


func by_id(id: String) -> CampaignLevel:
	for level in levels():
		if level.id == id:
			return level
	return null


func selected() -> CampaignLevel:
	return by_id(selected_id)


## A new level from the template, last in the list.
func add() -> CampaignLevel:
	return _insert(template, levels().size(), template.title)


## A copy right after its original.
func copy(level: CampaignLevel) -> CampaignLevel:
	return _insert(level, levels().find(level) + 1, "%s (копия)" % level.title)


func remove(level: CampaignLevel) -> void:
	var place := levels().find(level)
	if place < 0:
		return
	_levels.erase(level)
	if not _levels.is_empty():
		selected_id = _levels[mini(place, _levels.size() - 1)].id
	_save_order()
	var path := _path(level.id)
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(path)
	_log.info("level_removed", {"level": level.id})
	emit_changed()


## `step` −1 / 1 = earlier / later in the list.
func move(level: CampaignLevel, step: int) -> void:
	var from := levels().find(level)
	var to := from + step
	if from < 0 or to < 0 or to >= _levels.size():
		return
	_levels.remove_at(from)
	_levels.insert(to, level)
	_save_order()
	emit_changed()


func save(level: CampaignLevel) -> void:
	_open()
	var path := _path(level.id)
	_make_dir()
	var err := ResourceSaver.save(level, path)
	if err != OK:
		_log.error("level_save_failed", {"level": level.id, "err": error_string(err)})
		return
	if use_project and level.resource_path != path:
		level.take_over_path(path)
	_log.info("level_saved", {"level": level.id, "project": use_project})


## The level as a message for another device.
func message_of(level: CampaignLevel) -> String:
	save(level)
	return LevelMessage.write(level.title, FileAccess.get_file_as_string(_path(level.id)))


## A level that came from another device: a new one goes last, one that is already here (same `id`)
## is replaced where it stands.
func put(level: CampaignLevel) -> void:
	var here := by_id(level.id)
	if here == null:
		_levels.append(level)
	else:
		_levels[_levels.find(here)] = level
	selected_id = level.id
	save(level)
	_save_order()
	_log.info("level_put", {"level": level.id, "replaced": here != null})
	emit_changed()


## There is something `restore` would bring back.
func can_restore() -> bool:
	return not use_project


## Built-in levels as they ship, all of them; the player's own levels stay, after them.
func restore() -> void:
	if use_project:
		return
	for id in _builtin_ids():
		if FileAccess.file_exists(_path(id)):
			DirAccess.remove_absolute(_path(id))
	var own: Array[CampaignLevel] = []
	var shipped := _builtin_ids()
	for level in levels():
		if not shipped.has(level.id):
			own.append(level)
	_levels = _builtin_copies()
	_levels.append_array(own)
	_save_order()
	_log.info("levels_restored", {"own": own.size()})
	emit_changed()


# --- inside --------------------------------------------------------------------------------

func _open() -> void:
	if _opened:
		return
	_opened = true
	_log = LogChannel.new("campaign", log_settings)
	if use_project:
		for level in builtin.levels:
			if level != null:
				_levels.append(level)
	elif can_edit():
		_open_user()
	else:
		_levels = _builtin_copies()
	_log.info("levels_opened", {"count": _levels.size(), "project": use_project})


## The saved order; levels changed or made here come from `user_dir`, the rest are built in. A
## level that came with a newer build goes last.
func _open_user() -> void:
	var shipped := {}
	for level in _builtin_copies():
		shipped[level.id] = level
	var index := _read_index()
	var known: Array = index.get("known", [])
	var order: Array = index.get("order", [])
	for id: String in shipped:
		if not known.has(id) and not order.has(id):
			order.append(id)
	for entry: Variant in order:
		var id := str(entry)
		var level: CampaignLevel = null
		if FileAccess.file_exists(_path(id)):
			level = ResourceLoader.load(_path(id), "", ResourceLoader.CACHE_MODE_IGNORE) as CampaignLevel
			if level == null:
				_log.warn("level_file_bad", {"level": id})
		if level == null:
			level = shipped.get(id)
		if level != null:
			level.id = id
			_levels.append(level)


func _read_index() -> Dictionary:
	var path := user_dir.path_join(INDEX_FILE)
	if not FileAccess.file_exists(path):
		return {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if parsed is Dictionary:
		return parsed
	_log.warn("level_index_bad", {"path": path})
	return {}


func _save_order() -> void:
	if use_project:
		builtin.levels = _levels.duplicate()
		var err := ResourceSaver.save(builtin)
		if err != OK:
			_log.error("level_list_save_failed", {"err": error_string(err)})
		return
	_make_dir()
	var ids: Array[String] = []
	for level in _levels:
		ids.append(level.id)
	var file := FileAccess.open(user_dir.path_join(INDEX_FILE), FileAccess.WRITE)
	if file == null:
		_log.error("level_index_save_failed", {"err": error_string(FileAccess.get_open_error())})
		return
	file.store_string(JSON.stringify({"order": ids, "known": _builtin_ids()}))


func _insert(from: CampaignLevel, index: int, title: String) -> CampaignLevel:
	var level := from.duplicate(true) as CampaignLevel
	level.id = _free_id()
	level.title = title
	_levels.insert(index, level)
	selected_id = level.id
	save(level)
	_save_order()
	_log.info("level_added", {"level": level.id, "from": from.id})
	emit_changed()
	return level


## By the clock, so that levels made on two devices never share an id: a level keeps its id when it
## moves to another device (`put`).
func _free_id() -> String:
	var made := "level_" + Time.get_datetime_string_from_system().remove_chars("-:").replace("T", "_")
	var taken := _builtin_ids()
	for level in _levels:
		taken.append(level.id)
	var id := made
	var number := 2
	while taken.has(id) or FileAccess.file_exists(_path(id)):
		id = "%s_%d" % [made, number]
		number += 1
	return id


func _path(id: String) -> String:
	return (project_dir if use_project else user_dir).path_join(id + ".tres")


func _make_dir() -> void:
	DirAccess.make_dir_recursive_absolute(project_dir if use_project else user_dir)


func _builtin_ids() -> Array[String]:
	var out: Array[String] = []
	for level in builtin.levels:
		if level != null:
			out.append(level.id)
	return out


func _builtin_copies() -> Array[CampaignLevel]:
	var out: Array[CampaignLevel] = []
	for level in builtin.levels:
		if level != null:
			out.append(level.duplicate(true))
	return out
