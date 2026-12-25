class_name FieldRow
extends HBoxContainer

## One editable field of a debug editor: its name and one control by type — a spin box (numbers),
## a check box (flags), a drop-down (enums, picks from a list), a line edit (text) or a color
## button. Emits the new value typed like the field (int stays int, enums give the index or the
## picked item's id). Shared by «Конфиги» and `ResourceInspector`.
## − / + buttons (optional nodes, touch screens) step a number without the keyboard.

signal ev_changed(key: String, value: Variant)

@export var name_label: Label
@export var spin: SpinBox
@export var check: CheckBox
@export var pick: OptionButton
@export var text_edit: LineEdit
@export var color_button: ColorPickerButton
@export var minus_button: Button
@export var plus_button: Button
## Text of the flag's button when it is off and on; empty = just the check mark.
@export var check_texts: PackedStringArray = PackedStringArray()

var key: String = ""
var _is_int: bool = false
## Values behind the drop-down items (enum values or the owner's ids), in item order.
var _pick_values: Array = []
## Set while the tab writes a value in: no `ev_changed` for it.
var _quiet: bool = false


func _ready() -> void:
	spin.value_changed.connect(_on_spin_changed)
	check.toggled.connect(_on_check_toggled)
	pick.item_selected.connect(_on_pick_selected)
	text_edit.text_submitted.connect(_on_text_submitted)
	text_edit.focus_exited.connect(func() -> void: _on_text_submitted(text_edit.text))
	color_button.color_changed.connect(_on_color_changed)
	if minus_button != null and plus_button != null:
		minus_button.pressed.connect(func() -> void: spin.value -= spin.custom_arrow_step)
		plus_button.pressed.connect(func() -> void: spin.value += spin.custom_arrow_step)


## `limits` = [min, max, step]; `ranged` = the field has an export range: stay inside it.
func setup_number(p_key: String, value: float, limits: Array, is_int: bool, ranged: bool, arrow_step: float) -> void:
	_show(p_key, spin)
	_is_int = is_int
	spin.min_value = float(limits[0])
	spin.max_value = float(limits[1])
	spin.step = float(limits[2])
	spin.allow_lesser = not ranged
	spin.allow_greater = not ranged
	spin.custom_arrow_step = 1.0 if is_int else arrow_step
	set_value(value)


func setup_bool(p_key: String, value: bool) -> void:
	_show(p_key, check)
	set_value(value)


## `names[i]` is shown for `values[i]`.
func setup_pick(p_key: String, names: Array, values: Array, value: Variant) -> void:
	_show(p_key, pick)
	pick.clear()
	for name_text in names:
		pick.add_item(str(name_text))
	_pick_values = values.duplicate()
	set_value(value)


func setup_text(p_key: String, value: String) -> void:
	_show(p_key, text_edit)
	set_value(value)


func setup_color(p_key: String, value: Color) -> void:
	_show(p_key, color_button)
	set_value(value)


## Shown instead of the field name.
func set_title(text: String) -> void:
	name_label.text = text


func set_value(value: Variant) -> void:
	_quiet = true
	if check.visible:
		check.button_pressed = bool(value)
		_show_check_text()
	elif pick.visible:
		pick.select(maxi(0, _pick_values.find(value)))
	elif text_edit.visible:
		text_edit.text = str(value)
	elif color_button.visible:
		color_button.color = value
	else:
		spin.value = float(value)
	_quiet = false


func set_editable(on: bool) -> void:
	spin.editable = on
	if minus_button != null and plus_button != null:
		minus_button.disabled = not on
		plus_button.disabled = not on
	check.disabled = not on
	pick.disabled = not on
	text_edit.editable = on
	color_button.disabled = not on


## [names, values] of an enum export's `hint_string` ("A,B:5,C" → values 0, 5, 6).
static func enum_options(hint_string: String) -> Array:
	var names: Array = []
	var values: Array = []
	var next := 0
	for part in hint_string.split(","):
		var bits := part.split(":")
		var value := int(bits[1]) if bits.size() > 1 and bits[1].is_valid_int() else next
		names.append(bits[0].strip_edges())
		values.append(value)
		next = value + 1
	return [names, values]


func _show(p_key: String, control: Control) -> void:
	key = p_key
	name_label.text = p_key
	for each: Control in [spin, check, pick, text_edit, color_button]:
		each.visible = each == control
	if minus_button != null and plus_button != null:
		minus_button.visible = control == spin
		plus_button.visible = control == spin


func _on_spin_changed(value: float) -> void:
	if _quiet:
		return
	if _is_int:
		ev_changed.emit(key, roundi(value))
	else:
		ev_changed.emit(key, value)


func _show_check_text() -> void:
	if check_texts.size() == 2:
		check.text = check_texts[int(check.button_pressed)]


func _on_check_toggled(on: bool) -> void:
	_show_check_text()
	if not _quiet:
		ev_changed.emit(key, on)


func _on_pick_selected(index: int) -> void:
	if not _quiet and index >= 0 and index < _pick_values.size():
		ev_changed.emit(key, _pick_values[index])


func _on_text_submitted(text: String) -> void:
	if not _quiet:
		ev_changed.emit(key, text)


func _on_color_changed(color: Color) -> void:
	if not _quiet:
		ev_changed.emit(key, color)
