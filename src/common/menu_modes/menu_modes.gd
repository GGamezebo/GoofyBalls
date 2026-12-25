class_name MenuModes
extends Resource

## Extra game modes the main menu shows as launch buttons (shared `.tres`, runtime only, never
## saved). A mode's own HFSM state offers itself here and hears its button through `ev_picked`; the
## menu only draws what is offered, so without that state there is no button. `changed` = the list
## changed.

signal ev_picked(id: StringName)

## Mode id → button text, in the order they were offered.
var modes: Dictionary[StringName, String] = {}


func offer(id: StringName, title: String) -> void:
	modes[id] = title
	emit_changed()


func withdraw(id: StringName) -> void:
	if modes.erase(id):
		emit_changed()
