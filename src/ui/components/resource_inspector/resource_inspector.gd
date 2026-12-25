class_name ResourceInspector
extends VBoxContainer

## Generic editor of any Resource (debug panel, campaign level editor): one row per exported field, edits go straight into
## the Resource. Numbers, flags, enums, text and colors are `FieldRow`s. A field holding a Resource
## is either a reference (a drop-down of what `choices` offers for its class: other buffs, world
## objects; or a button that opens the owner's own window, `pickers`) or a nested block with its own
## inspector and, when `types` offers classes, a type switch. Typed arrays of Resources get one
## block per item (✕ ↑ ↓) and «+» with a type pick.
## Dictionaries and plain arrays are not shown.

## Something changed: `resource` = the edited object (may be a nested one), `key` = its field.
signal ev_changed(resource: Resource, key: String)

@export var row_template: PackedScene
## Block of a nested Resource or an array item: head (title, type, ✕ ↑ ↓) + indented body.
@export var block_template: PackedScene
## «+» row under an array.
@export var add_template: PackedScene
## Reference picked in the owner's window (a `ResourceInspectorRef`); needed for `pickers` only.
@export var ref_template: PackedScene
## Spin box limits / steps for number fields without an export range.
@export var free_min: float = -1000.0
@export var free_max: float = 1000.0
@export var float_step: float = 0.001
@export var float_arrow_step: float = 0.1

## (class_name: String) → [[title, Resource], ...]: a field of that class is a reference picked from
## these (empty = not a reference, edit it in place).
var choices: Callable
## class_name → (key: String, on_pick: Callable): a field of that class is a reference picked in a
## window of the owner's, which calls `on_pick` with the Resource. Goes before `choices`.
var pickers: Dictionary[String, Callable] = {}
## (class_name: String) → [[title, Script], ...]: classes a nested field / array item of that base
## class may become (empty = keep its own).
var types: Callable
## Field names not shown.
var skip: PackedStringArray = PackedStringArray()
## Only these fields of the inspected object (empty = all; nested objects always show all).
var only: PackedStringArray = PackedStringArray()
## Array field → the only item of it to show, without «+».
var only_item: Dictionary[String, int] = {}
## Field name → what an empty (null) Resource there is called; "—" otherwise.
var empty_titles: Dictionary[String, String] = {}
## Field name → what to show instead of it.
var titles: Dictionary = {}

var _resource: Resource
var _editable: bool = true
var _listener := EventListener.new()


func inspect(resource: Resource) -> void:
	_resource = resource
	_rebuild()


func set_editable(on: bool) -> void:
	_editable = on
	_rebuild()


func _exit_tree() -> void:
	_listener.deinit()


func _rebuild() -> void:
	_listener.deinit()
	for child in get_children():
		remove_child(child)
		child.queue_free()
	if _resource == null:
		return
	for prop in _resource.get_property_list():
		var usage := int(prop["usage"])
		if not (usage & PROPERTY_USAGE_SCRIPT_VARIABLE) or not (usage & PROPERTY_USAGE_EDITOR):
			continue
		var key := str(prop["name"])
		if skip.has(key) or not (only.is_empty() or only.has(key)):
			continue
		match int(prop["type"]):
			TYPE_FLOAT, TYPE_INT, TYPE_BOOL, TYPE_STRING, TYPE_STRING_NAME, TYPE_COLOR:
				_add_field(prop)
			TYPE_OBJECT:
				_add_object(key, str(prop["hint_string"]))
			TYPE_ARRAY:
				var item_class := _array_class(str(prop["hint_string"]))
				if not item_class.is_empty():
					_add_array(key, item_class)


# --- plain fields --------------------------------------------------------------------------

func _add_field(prop: Dictionary) -> void:
	var key := str(prop["name"])
	var type := int(prop["type"])
	var value: Variant = _resource.get(key)
	var row := row_template.instantiate() as FieldRow
	add_child(row)
	if type == TYPE_BOOL:
		row.setup_bool(key, bool(value))
	elif type == TYPE_COLOR:
		row.setup_color(key, value)
	elif type == TYPE_STRING or type == TYPE_STRING_NAME:
		row.setup_text(key, str(value))
	elif int(prop["hint"]) == PROPERTY_HINT_ENUM:
		var options := FieldRow.enum_options(str(prop["hint_string"]))
		row.setup_pick(key, options[0], options[1], int(value))
	else:
		var is_int := type == TYPE_INT
		row.setup_number(key, float(value), _limits(prop, is_int), is_int, int(prop["hint"]) == PROPERTY_HINT_RANGE, float_arrow_step)
	row.set_title(_title(key))
	row.set_editable(_editable)
	_listener.add(row.ev_changed, func(k: String, v: Variant) -> void: _write(_resource, k, v))


func _limits(prop: Dictionary, is_int: bool) -> Array:
	var step := 1.0 if is_int else float_step
	if int(prop["hint"]) == PROPERTY_HINT_RANGE:
		var parts := str(prop["hint_string"]).split(",")
		if parts.size() >= 2 and parts[0].is_valid_float() and parts[1].is_valid_float():
			var range_step := float(parts[2]) if parts.size() >= 3 and parts[2].is_valid_float() else step
			return [float(parts[0]), float(parts[1]), range_step]
	return [free_min, free_max, step]


# --- resources -----------------------------------------------------------------------------

func _add_object(key: String, base_class: String) -> void:
	var refs := _choices(base_class)
	var value := _resource.get(key) as Resource
	if pickers.has(base_class):
		_picked_row(_title(key), key, base_class, value, false, func(picked: Resource) -> void: _write(_resource, key, picked))
		return
	if not refs.is_empty():
		_ref_row(_title(key), refs, value, func(picked: Resource) -> void: _write(_resource, key, picked))
		return
	_block(_title(key), base_class, value, func(made: Resource) -> void:
		_write(_resource, key, made)
		_rebuild(), str(empty_titles.get(key, "—")))


func _add_array(key: String, item_class: String) -> void:
	var items: Array = _resource.get(key)
	var refs := _choices(item_class)
	for k in items.size():
		if int(only_item.get(key, k)) != k:
			continue
		var index := k
		var node: Control
		if pickers.has(item_class):
			var row := _picked_row(_item_title(key, k), key, item_class, items[k], true, func(picked: Resource) -> void:
				items[index] = picked
				_changed(_resource, key))
			_listener.add(row.ev_delete, func() -> void: _move(key, index, 0))
		elif not refs.is_empty():
			node = _ref_row(_item_title(key, k), refs, items[k], func(picked: Resource) -> void:
				items[index] = picked
				_changed(_resource, key))
		else:
			node = _block(_item_title(key, k), item_class, items[k], func(made: Resource) -> void:
				items[index] = made
				_changed(_resource, key)
				_rebuild())
		if node is ResourceInspectorBlock:
			var block := node as ResourceInspectorBlock
			block.show_list_buttons(_editable)
			block.type_pick.visible = _types(item_class).size() > 1 # one class: nothing to switch
			_listener.add(block.ev_delete, func() -> void: _move(key, index, 0))
			_listener.add(block.ev_up, func() -> void: _move(key, index, -1))
			_listener.add(block.ev_down, func() -> void: _move(key, index, 1))
	if only_item.has(key):
		return
	var append := func(item: Resource) -> void:
		items.append(item)
		_changed(_resource, key)
		_rebuild()
	var add := add_template.instantiate() as ResourceInspectorAdd
	add_child(add)
	var made_types := _types(item_class)
	if pickers.has(item_class):
		add.setup(_title(key), [["", null]])
	else:
		add.setup(_title(key), refs if not refs.is_empty() else made_types)
	add.set_editable(_editable)
	_listener.add(add.ev_add, func(picked: Variant) -> void:
		if pickers.has(item_class):
			pickers[item_class].call(key, append)
		else:
			append.call((picked as Script).new() if picked is Script else picked))


## shift: 0 = delete, -1 / 1 = move up / down.
func _move(key: String, index: int, shift: int) -> void:
	var items: Array = _resource.get(key)
	if shift == 0:
		items.remove_at(index)
	else:
		var to := index + shift
		if to < 0 or to >= items.size():
			return
		var item: Variant = items[index]
		items[index] = items[to]
		items[to] = item
	_changed(_resource, key)
	_rebuild()


func _ref_row(title: String, refs: Array, value: Resource, on_pick: Callable) -> FieldRow:
	var names: Array = ["—"]
	var values: Array = [null]
	for entry: Array in refs:
		names.append(str(entry[0]))
		values.append(entry[1])
	var row := row_template.instantiate() as FieldRow
	add_child(row)
	row.setup_pick(title, names, values, value)
	row.set_editable(_editable)
	_listener.add(row.ev_changed, func(_k: String, v: Variant) -> void: on_pick.call(v))
	return row


## Reference the owner picks in its own window.
func _picked_row(title: String, key: String, base_class: String, value: Resource, in_list: bool, on_pick: Callable) -> ResourceInspectorRef:
	var row := ref_template.instantiate() as ResourceInspectorRef
	add_child(row)
	row.setup(title, value, in_list)
	row.set_editable(_editable)
	_listener.add(row.ev_open, func() -> void:
		pickers[base_class].call(key, func(picked: Resource) -> void:
			row.show_value(picked)
			on_pick.call(picked)))
	return row


## Nested Resource: title, type switch (when `types` offers classes), its own inspector inside.
func _block(title: String, base_class: String, value: Resource, on_made: Callable, empty_title: String = "—") -> ResourceInspectorBlock:
	var block := block_template.instantiate() as ResourceInspectorBlock
	add_child(block)
	var made_types := _types(base_class)
	var current: Script = value.get_script() if value != null else null
	block.setup(title, made_types, current, value == null, empty_title)
	block.set_editable(_editable)
	_listener.add(block.ev_type_picked, func(script: Script) -> void:
		on_made.call(script.new() if script != null else null))
	if value != null:
		var child := (load(scene_file_path) as PackedScene).instantiate() as ResourceInspector
		child.choices = choices
		child.pickers = pickers
		child.types = types
		child.skip = skip
		child.titles = titles
		child.empty_titles = empty_titles
		child.row_template = row_template
		child.block_template = block_template
		child.add_template = add_template
		child.ref_template = ref_template
		child._editable = _editable
		block.body.add_child(child)
		child.inspect(value)
		_listener.add(child.ev_changed, func(r: Resource, k: String) -> void: ev_changed.emit(r, k))
	return block


func _title(key: String) -> String:
	return str(titles.get(key, key))


func _item_title(key: String, index: int) -> String:
	return "%s %d" % [titles[key], index + 1] if titles.has(key) else "%s[%d]" % [key, index]


func _write(resource: Resource, key: String, value: Variant) -> void:
	resource.set(key, value)
	_changed(resource, key)


func _changed(resource: Resource, key: String) -> void:
	ev_changed.emit(resource, key)


func _choices(base_class: String) -> Array:
	return choices.call(base_class) if choices.is_valid() else []


func _types(base_class: String) -> Array:
	return types.call(base_class) if types.is_valid() else []


## Class of a typed array of Resources ("24/17:BuffEffect" → "BuffEffect"); "" otherwise.
static func _array_class(hint_string: String) -> String:
	var colon := hint_string.find(":")
	if colon < 0:
		return ""
	var head := hint_string.left(colon)
	if not head.begins_with("%d/%d" % [TYPE_OBJECT, PROPERTY_HINT_RESOURCE_TYPE]):
		return ""
	return hint_string.substr(colon + 1)
