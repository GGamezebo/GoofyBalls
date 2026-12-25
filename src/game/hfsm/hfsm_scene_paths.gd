class_name HfsmScenePaths
extends Node

## Scene id (HFSM json `scene.id`) → scene path. Every export in "Scenes" is one id.

@export_category("Scenes")
@export_file("*.tscn") var app_root: String = "res://src/game/scenes/app_root/root.tscn"
@export_file("*.tscn") var online: String = "res://src/game/scenes/online/online.tscn"
@export_file("*.tscn") var room: String = "res://src/game/scenes/room/room.tscn"
@export_file("*.tscn") var menu: String = "res://src/game/scenes/menu/menu.tscn"
@export_file("*.tscn") var game: String = "res://src/game/scenes/game/game.tscn"
@export_file("*.tscn") var post_battle: String = "res://src/game/scenes/post_battle/post_battle.tscn"
@export_file("*.tscn") var campaign: String = "res://src/game/scenes/campaign/campaign.tscn"
@export_file("*.tscn") var campaign_levels: String = "res://src/game/scenes/campaign/levels/campaign_levels.tscn"
@export_file("*.tscn") var campaign_editor: String = "res://src/game/scenes/campaign/editor/campaign_editor.tscn"
@export_file("*.tscn") var debug_panel: String = "res://src/game/scenes/debug_panel/debug_panel.tscn"

var SCENES: Dictionary = {}


func _ready() -> void:
	SCENES = _get_exports_in_category("Scenes")


func _get_exports_in_category(category_name: String) -> Dictionary:
	var result := {}
	var in_category := false
	for prop in get_property_list():
		var usage: int = prop.usage
		if usage & PROPERTY_USAGE_CATEGORY:
			in_category = (str(prop.name) == category_name)
			continue
		if in_category and (usage & PROPERTY_USAGE_EDITOR) and (usage & PROPERTY_USAGE_SCRIPT_VARIABLE):
			result[prop.name] = get(prop.name)
	return result
