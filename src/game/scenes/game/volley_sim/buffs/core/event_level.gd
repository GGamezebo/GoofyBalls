class_name EventLevel
extends Resource

## Numbers of one level of an event (`BuffDef.levels`): each event has its own set of keys.

@export var values: Array[LevelValue] = []


## The number with `key`, `fallback` when this level has none.
func value(key: String, fallback: float) -> float:
	for entry in values:
		if entry != null and entry.key == key:
			return entry.value
	return fallback
