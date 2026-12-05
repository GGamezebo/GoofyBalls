class_name BuffsDebugRow
extends HBoxContainer

## One line of the «Бафы» tab: text and up to two buttons (unused ones are hidden).

@export var label: Label
@export var button_a: Button
@export var button_b: Button


func setup(text: String, a_text: String = "", b_text: String = "") -> void:
	label.text = text
	button_a.text = a_text
	button_a.visible = not a_text.is_empty()
	button_b.text = b_text
	button_b.visible = not b_text.is_empty()
