class_name LevelCard
extends PanelContainer

## One level in the list: name, enemies hopping on a floor line, their difficulty, «Играть» and
## the edit buttons (dev builds only).

signal ev_play
signal ev_edit
signal ev_copy
signal ev_delete
signal ev_move(step: int)

@export var title_label: Label
@export var description_label: Label
@export var difficulty_label: Label
@export var stage: FighterStage
@export var play_button: Button
@export var edit_button: Button
## Everything that changes the list: dev builds only.
@export var edit_parts: Array[Control] = []
@export var copy_button: Button
@export var delete_button: Button
@export var left_button: Button
@export var right_button: Button


func _ready() -> void:
	play_button.pressed.connect(ev_play.emit)
	edit_button.pressed.connect(ev_edit.emit)
	copy_button.pressed.connect(ev_copy.emit)
	delete_button.pressed.connect(ev_delete.emit)
	left_button.pressed.connect(ev_move.emit.bind(-1))
	right_button.pressed.connect(ev_move.emit.bind(1))


func setup(level: CampaignLevel, editable: bool, is_first: bool, is_last: bool) -> void:
	title_label.text = level.title
	description_label.text = level.description
	for part in edit_parts:
		part.visible = editable
	left_button.disabled = is_first
	right_button.disabled = is_last
	var enemies := CampaignMatch.enemies_of(level)
	var bots := PackedStringArray()
	for enemy in enemies:
		bots.append(str(enemy.bot_level))
	difficulty_label.text = "Сложность %s" % " + ".join(bots)
	stage.show_fighters(enemies, 1)
