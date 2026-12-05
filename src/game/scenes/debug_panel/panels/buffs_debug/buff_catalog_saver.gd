class_name BuffCatalogSaver
extends RefCounted

## Files behind the «Бафы» editor: save a def into its `.tres`, read it back from disk, clone a buff
## into its own folder next to the others (new id, listed in the catalog), delete a clone. Writes
## only when the game runs from the editor (an exported build can't write res://).

const CLONE_MARK := "_copy_"

var catalog: BuffCatalog
var log_channel: LogChannel


func _init(p_catalog: BuffCatalog, p_log: LogChannel) -> void:
	catalog = p_catalog
	log_channel = p_log


static func can_save() -> bool:
	return OS.has_feature("editor")


func save(def: Resource) -> Error:
	var err := ResourceSaver.save(def)
	_log_result("buff_def_saved", def.resource_path, err)
	return err


## The def as it is on disk again (in place: the catalog keeps the same object).
func revert(def: Resource) -> void:
	ResourceLoader.load(def.resource_path, "", ResourceLoader.CACHE_MODE_REPLACE_DEEP)
	catalog.rebuild()
	log_channel.info("buff_def_reverted", {"path": def.resource_path})


## A copy of `def` with the next free id, saved under `defs/<name>_copy_<id>/` (when saving is
## possible) and appended to the catalog. Returns it.
func clone(def: BuffDef) -> BuffDef:
	var copy := def.duplicate(true) as BuffDef
	copy.id = _next_id()
	copy.title = "%s (копия)" % def.title
	catalog.buffs.append(copy)
	catalog.rebuild()
	if can_save():
		var base := def.resource_path.get_file().get_basename().split(CLONE_MARK)[0]
		var dir := "%s/%s%s%d" % [_defs_dir(def), base, CLONE_MARK, copy.id]
		DirAccess.make_dir_recursive_absolute(dir)
		copy.take_over_path("%s/%s%s%d.tres" % [dir, base, CLONE_MARK, copy.id])
		_log_result("buff_def_cloned", copy.resource_path, ResourceSaver.save(copy))
		_save_catalog()
	else:
		log_channel.info("buff_def_cloned", {"id": copy.id, "in_memory": true})
	return copy


static func is_clone(def: Resource) -> bool:
	return def.resource_path.is_empty() or def.resource_path.get_file().contains(CLONE_MARK)


func delete_clone(def: BuffDef) -> void:
	if not is_clone(def):
		return
	catalog.buffs.erase(def)
	catalog.rebuild()
	if can_save() and not def.resource_path.is_empty():
		var path := def.resource_path
		DirAccess.remove_absolute(path)
		DirAccess.remove_absolute(path.get_base_dir())
		_save_catalog()
	log_channel.info("buff_def_deleted", {"id": def.id, "path": def.resource_path})


func _save_catalog() -> void:
	_log_result("buff_catalog_saved", catalog.resource_path, ResourceSaver.save(catalog))


func _next_id() -> int:
	var top := 0
	for def in catalog.buffs:
		if def != null:
			top = maxi(top, def.id)
	if catalog.empty_action != null:
		top = maxi(top, catalog.empty_action.id)
	return top + 1


## `.../buffs/defs` of a def file at `.../buffs/defs/<name>/<name>.tres`.
static func _defs_dir(def: Resource) -> String:
	return def.resource_path.get_base_dir().get_base_dir()


func _log_result(event: String, path: String, err: Error) -> void:
	if err == OK:
		log_channel.info(event, {"path": path})
	else:
		log_channel.error(event + "_failed", {"path": path, "err": error_string(err)})
