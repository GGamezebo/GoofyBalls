class_name FighterTile
extends Button

## One blob of the level in `FighterStrip` (template): how it looks and its name. A toggle: pressed
## = it is the one being edited; the strip owns that state.

@export var stage: FighterStage
@export var name_label: Label


func show_fighter(fighter: LevelFighter, title: String, team: int) -> void:
	stage.show_fighters([fighter] as Array[LevelFighter], team)
	name_label.text = title
