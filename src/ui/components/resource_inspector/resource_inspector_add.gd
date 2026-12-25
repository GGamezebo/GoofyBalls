class_name ResourceInspectorAdd
extends HBoxContainer

## «+» under an array in `ResourceInspector`: what to add (a class or an existing Resource).

## `picked` = the Script to make, or the Resource to add.
signal ev_add(picked: Variant)

@export var title_label: Label
@export var pick: OptionButton
@export var add_button: Button

var _options: Array = []


func _ready() -> void:
	add_button.pressed.connect(func() -> void:
		if pick.selected >= 0 and pick.selected < _options.size():
			ev_add.emit(_options[pick.selected]))


## `options` = [[title, Script or Resource], ...]; empty = nothing to add, one = nothing to choose.
func setup(key: String, options: Array) -> void:
	title_label.text = "+ %s" % key
	pick.clear()
	_options.clear()
	for entry: Array in options:
		pick.add_item(str(entry[0]))
		_options.append(entry[1])
	pick.visible = options.size() > 1
	visible = not options.is_empty()


func set_editable(on: bool) -> void:
	pick.disabled = not on
	add_button.disabled = not on
