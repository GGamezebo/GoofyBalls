class_name ResourceInspectorBlock
extends VBoxContainer

## A nested Resource in `ResourceInspector`: head (title, type drop-down, ✕ ↑ ↓ for array items)
## and the indented `body` its own inspector goes into.

signal ev_type_picked(script: Script)
signal ev_delete
signal ev_up
signal ev_down

@export var title_label: Label
@export var type_pick: OptionButton
@export var delete_button: Button
@export var up_button: Button
@export var down_button: Button
@export var body: Container

var _scripts: Array = []


func _ready() -> void:
	type_pick.item_selected.connect(func(index: int) -> void: ev_type_picked.emit(_scripts[index]))
	delete_button.pressed.connect(ev_delete.emit)
	up_button.pressed.connect(ev_up.emit)
	down_button.pressed.connect(ev_down.emit)
	show_list_buttons(false)


## `types` = [[title, Script], ...] it may switch to (empty = no switch); `current` = its class;
## `empty_title` = the choice «nothing here».
func setup(title: String, types: Array, current: Script, empty: bool, empty_title: String = "—") -> void:
	title_label.text = title + (" — пусто" if empty and types.is_empty() else "")
	type_pick.visible = not types.is_empty()
	type_pick.clear()
	_scripts = [null]
	type_pick.add_item(empty_title)
	for entry: Array in types:
		type_pick.add_item(str(entry[0]))
		_scripts.append(entry[1])
	type_pick.select(maxi(0, _scripts.find(current)))


func show_list_buttons(on: bool) -> void:
	delete_button.visible = on
	up_button.visible = on
	down_button.visible = on


func set_editable(on: bool) -> void:
	type_pick.disabled = not on
	delete_button.disabled = not on
	up_button.disabled = not on
	down_button.disabled = not on
