class_name EventParamRow
extends HBoxContainer

## One «parameter — number» line of the event description (template of `EventInfo`).

@export var name_label: Label
@export var value_label: Label


func setup(title: String, value: String) -> void:
	name_label.text = title
	value_label.text = value
