class_name BuffPicker
extends ColorRect

## Window over the level editor: buffs as tiles. Tap one to take it (the window closes), or, when
## it keeps open, tap to put buffs on and off a list.

@export var tile_template: PackedScene
@export var tiles: Container
@export var title_label: Label
@export var close_button: Button
## What each kind is called; tiles go kind by kind in this order.
@export var kind_names: Dictionary[BuffDef.Kind, String] = {}

var _on_pick := Callable()
var _keep_open: bool = false


func _ready() -> void:
	close_button.pressed.connect(hide)
	hide()


## `used` = ids shown pressed; `on_pick` gets the tapped `BuffDef`.
func open(title: String, defs: Array[BuffDef], used: Array[int], on_pick: Callable, keep_open: bool = false) -> void:
	title_label.text = title
	_on_pick = on_pick
	_keep_open = keep_open
	for tile in tiles.get_children():
		tiles.remove_child(tile)
		tile.queue_free()
	for kind in kind_names:
		for def in defs:
			if def.kind == kind:
				_add_tile(def, used.has(def.id))
	show()


func _add_tile(def: BuffDef, used: bool) -> void:
	var tile := tile_template.instantiate() as BuffTile
	tiles.add_child(tile)
	tile.show_buff(def, kind_names[def.kind], used)
	tile.pressed.connect(_pick.bind(def))


func _pick(def: BuffDef) -> void:
	visible = _keep_open
	_on_pick.call(def)
