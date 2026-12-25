class_name ResourceInspectorRef
extends HBoxContainer

## A field of `ResourceInspector` that points at another Resource, when the owner has its own
## window to pick it (`pickers`): the field's name, a button with the picked one, ✕ in a list.
## Extend it to draw the picked Resource (`show_value`).

signal ev_open
signal ev_delete

@export var name_label: Label
@export var open_button: Button
@export var delete_button: Button


func _ready() -> void:
	open_button.pressed.connect(ev_open.emit)
	delete_button.pressed.connect(ev_delete.emit)


func setup(title: String, value: Resource, in_list: bool) -> void:
	name_label.text = title
	delete_button.visible = in_list
	show_value(value)


func show_value(_value: Resource) -> void:
	pass


func set_editable(on: bool) -> void:
	open_button.disabled = not on
	delete_button.disabled = not on
