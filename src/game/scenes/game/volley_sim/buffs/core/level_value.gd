class_name LevelValue
extends Resource

## One number of an event level: blocks take it by `key` (`ModifierDef.value_key`,
## `BuffEffect.level_keys`), the event pick window shows it as «`title` — `value`».

## Name blocks look the number up by ("rocket_speed").
@export var key: String = ""
## Shown in the event pick window; empty = not shown.
@export var title: String = ""
@export var value: float = 0.0
