class_name BuffFx
extends Node2D

## Draws the buffs' world objects (pickups, flashes, later portals, legs, UFOs) from plain data the
## match view hands over every frame. Knows nothing of the sim: an object is a Dictionary with
## `uid`, `def` (object kind) and what `BuffFxItem.apply` reads. One node per `uid`, made from the
## kind's template (`fx_set`) and freed when the object is gone.

@export var fx_set: BuffFxSet

## uid → BuffFxItem (null = a kind without a template).
var _nodes: Dictionary = {}


## `items` = every object to show this frame.
func apply(items: Array[Dictionary]) -> void:
	var seen := {}
	for item in items:
		var uid := int(item["uid"])
		seen[uid] = true
		if not _nodes.has(uid):
			_nodes[uid] = _make(int(item["def"]))
		var node: BuffFxItem = _nodes[uid]
		if node != null:
			node.apply(item)
	for uid: int in _nodes.keys():
		if not seen.has(uid):
			var node: BuffFxItem = _nodes[uid]
			if node != null:
				node.queue_free()
			_nodes.erase(uid)


func clear() -> void:
	apply([] as Array[Dictionary])


func _make(def_id: int) -> BuffFxItem:
	if fx_set == null or not fx_set.templates.has(def_id):
		return null
	var node := fx_set.templates[def_id].instantiate() as BuffFxItem
	add_child(node)
	return node
