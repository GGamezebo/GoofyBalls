class_name GamePresetSaver
extends RefCounted

## File side of whole game presets for the debug «Конфиги» tab. A preset named `name` lives in
## `{list folder}/{name}/`: `physics_{name}.tres`, `arena_{name}.tres`, `rules_{name}.tres` and
## `{name}.tres` (the GamePreset), plus an entry in the list file. Only works when running from
## the editor (exported builds can't write res://). Each call returns "" on success, else a
## reason for the designer.

## Configs every preset has.
const SECTIONS: Array[String] = ["physics", "arena", "rules"]
## Every config file a preset may have (`jelly` is optional), file = `{field}_{name}.tres`.
const FILES: Array[String] = ["physics", "arena", "rules", "jelly"]


static func can_write() -> bool:
	return OS.has_feature("editor")


## A preset name: lower-case latin, digits and "_" (it names the folder and the files).
static func is_valid_name(preset_name: String) -> bool:
	if preset_name.is_empty():
		return false
	for ch in preset_name:
		if not ((ch >= "a" and ch <= "z") or (ch >= "0" and ch <= "9") or ch == "_"):
			return false
	return true


## New preset `preset_name` from `source` with `values` (section → {field: value}: what the
## editors show now, so unsaved tuning goes into the clone). Its title starts as the name; change
## it in `{name}.tres`.
static func clone(list: GamePresetList, source: GamePreset, preset_name: String, values: Dictionary) -> String:
	var error := _check_list(list)
	if not error.is_empty():
		return error
	if source == null:
		return "Нет исходного пресета."
	if not is_valid_name(preset_name):
		return "Имя пресета: только латиница a–z, цифры и «_»."
	if list.presets.has(preset_name):
		return "Пресет «%s» уже есть." % preset_name
	var dir := _dir(list, preset_name)
	if DirAccess.dir_exists_absolute(dir):
		return "Папка %s уже есть." % dir
	var err := DirAccess.make_dir_recursive_absolute(dir)
	if err != OK:
		return "Не удалось создать папку: %s" % error_string(err)
	var preset := GamePreset.new()
	preset.title = preset_name
	for section in FILES:
		var config: Resource = source.get(section)
		if config == null:
			if SECTIONS.has(section):
				return "У исходного пресета нет %s." % section
			continue
		var copy := config.duplicate()
		_set_values(copy, values.get(section, {}))
		copy.take_over_path(dir.path_join("%s_%s.tres" % [section, preset_name]))
		err = ResourceSaver.save(copy)
		if err != OK:
			return "Не удалось сохранить %s: %s" % [section, error_string(err)]
		preset.set(section, copy)
	preset.take_over_path(dir.path_join("%s.tres" % preset_name))
	err = ResourceSaver.save(preset)
	if err != OK:
		return "Не удалось сохранить пресет: %s" % error_string(err)
	list.presets[preset_name] = preset
	err = ResourceSaver.save(list)
	if err != OK:
		list.presets.erase(preset_name)
		return "Не удалось дописать список: %s" % error_string(err)
	return ""


## Writes `values` (section → {field: value}) into the preset's own config files.
static func save(list: GamePresetList, preset_name: String, values: Dictionary) -> String:
	var error := _check_list(list)
	if not error.is_empty():
		return error
	var preset: GamePreset = list.presets.get(preset_name)
	if preset == null:
		return "Нет пресета «%s»." % preset_name
	for section in FILES:
		var config: Resource = preset.get(section)
		if config == null or config.resource_path.is_empty():
			continue
		_set_values(config, values.get(section, {}))
		var err := ResourceSaver.save(config)
		if err != OK:
			return "Не удалось сохранить %s: %s" % [config.resource_path, error_string(err)]
	return ""


## Removes the preset from the list and deletes its folder. The default preset stays.
static func delete(list: GamePresetList, preset_name: String) -> String:
	var error := _check_list(list)
	if not error.is_empty():
		return error
	if preset_name == list.default_name:
		return "«%s» — пресет по умолчанию, его нельзя удалить." % preset_name
	if not list.presets.has(preset_name):
		return "Нет пресета «%s»." % preset_name
	var preset: GamePreset = list.presets[preset_name]
	list.presets.erase(preset_name)
	var err := ResourceSaver.save(list)
	if err != OK:
		list.presets[preset_name] = preset
		return "Не удалось сохранить список: %s" % error_string(err)
	err = _remove_dir(_dir(list, preset_name))
	if err != OK:
		return "Из списка убран, но папку удалить не удалось: %s" % error_string(err)
	return ""


static func _check_list(list: GamePresetList) -> String:
	if not can_write():
		return "Сохранять можно только при запуске из редактора."
	if list == null or list.resource_path.is_empty():
		return "Нет файла списка пресетов."
	return ""


static func _dir(list: GamePresetList, preset_name: String) -> String:
	return list.resource_path.get_base_dir().path_join(preset_name)


static func _set_values(config: Resource, values: Dictionary) -> void:
	for key in values:
		config.set(key, values[key])


static func _remove_dir(dir: String) -> Error:
	if not DirAccess.dir_exists_absolute(dir):
		return OK
	for file in DirAccess.get_files_at(dir):
		var err := DirAccess.remove_absolute(dir.path_join(file))
		if err != OK:
			return err
	for sub in DirAccess.get_directories_at(dir):
		var err := _remove_dir(dir.path_join(sub))
		if err != OK:
			return err
	return DirAccess.remove_absolute(dir)
