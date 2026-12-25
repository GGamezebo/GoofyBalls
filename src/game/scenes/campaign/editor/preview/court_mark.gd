class_name CourtMark
extends Node2D

## One measured distance on the court miniature (template): a line with end ticks and, when there
## is a text, its length beside it. The label never turns, whatever the court does.

@export var line: Line2D
@export var label: Label
## Half length of the end ticks.
@export var tick_px: float = 5.0


## All in the parent's pixels; `label_at` = the middle of the text.
func show_span(from: Vector2, to: Vector2, text: String = "", label_at: Vector2 = Vector2.ZERO) -> void:
	var side := (to - from).orthogonal().normalized() * tick_px
	line.points = PackedVector2Array([from - side, from + side, from, to, to - side, to + side])
	label.text = text
	label.position = label_at - label.size * 0.5
