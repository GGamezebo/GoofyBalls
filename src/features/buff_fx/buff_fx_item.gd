class_name BuffFxItem
extends Node2D

## Base of one world-object look (pickup, blast flash, …). `BuffFx` makes it from its template and
## calls `apply` every frame with plain data; the look itself lives in the template `.tscn`.


## `item`: `pos` (Vector2, px), `r` (px), `left_s` (seconds left, -1 = no end), `k` (0..1 of its
## life gone, 0 when it has no end), `letter`, `color` (of the buff it carries, if any).
func apply(_item: Dictionary) -> void:
	pass
