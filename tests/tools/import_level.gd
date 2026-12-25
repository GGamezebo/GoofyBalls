extends SceneTree

## Puts levels sent as chat messages (`LevelMessage`) into the project; run by
## `.claude/utils/import_level.py`.
##   godot --headless --path . --script res://tests/tools/import_level.gd -- file=C:/path/message.txt [save=1] [replace=1]
## Prints one JSON line: the levels found, which of them are in the project already, and whether
## they were saved. Nothing is saved while one of them is here and `replace` is not given.

const STORE := "res://src/game/scenes/campaign/store/campaign_store.tres"


func _initialize() -> void:
	var args := {"file": "", "save": "0", "replace": "0"}
	for arg in OS.get_cmdline_user_args():
		args[arg.get_slice("=", 0)] = arg.substr(arg.find("=") + 1)
	var store := load(STORE) as CampaignStore
	var found := LevelMessage.read(FileAccess.get_file_as_string(args["file"]))
	var report: Array[Dictionary] = []
	var known := false
	for level in found:
		var here := store.by_id(level.id) != null
		known = known or here
		report.append({"id": level.id, "title": level.title, "known": here})
	var save: bool = args["save"] == "1" and (args["replace"] == "1" or not known)
	if save:
		for level in found:
			store.put(level)
	print("LEVELS ", JSON.stringify({"levels": report, "saved": save, "dir": store.project_dir}))
	quit()
