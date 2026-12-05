class_name BuffFxSet
extends Resource

## Which template `.tscn` (root = `BuffFxItem`) draws each world-object kind (`HazardDef.id`).
## A kind without a template is simply not drawn.

@export var templates: Dictionary[int, PackedScene] = {}
