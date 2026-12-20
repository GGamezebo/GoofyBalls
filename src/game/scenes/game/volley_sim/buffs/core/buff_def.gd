class_name BuffDef
extends Resource

## One buff: what numbers it changes (`modifiers`) and what it does when (`hooks` → blocks).
## Stateless and shared by every match: runtime data lives in `SimState` (`SimBuff`, `SimHazard`,
## the player slot). A buff that only changes numbers or the view is this `.tres` alone.

## THEME = the theme of one rally (`ThemeDirector`): rare, lasts the whole rally and grows.
enum Kind { PASSIVE, PICKUP, ENV, ACTION, THEME }
enum Stack { REFRESH, STACK, IGNORE }

## Stable int id: it is in the snapshot, the player slot and the room protocol. Never reused.
@export var id: int = 0
@export var kind: Kind = Kind.PICKUP
@export var title: String = ""
## Letter of the HUD slot and of the pickup stub on the court.
@export var letter: String = ""
@export var color: Color = Color(0.7, 0.4, 1.0)
## Seconds active; -1 = until the match ends, 0 = one tick (instant actions).
@export var duration_time: float = -1.0
## Granted again while active: refresh the timer, add another copy, or ignore.
@export var stack: Stack = Stack.REFRESH
## Ends with the rally (portal, leg).
@export var rally_scoped: bool = false
## Weight in its kind's deck (pickups, env events, rally themes); 0 = never drawn.
@export var weight: float = 1.0
@export var modifiers: Array[ModifierDef] = []
@export var hooks: Array[HookBinding] = []
@export_group("Event pick")
## Picture in the event pick window (empty = the `letter`).
@export var icon: Texture2D
## How the event works, shown in the event pick window.
@export_multiline var description: String = ""
## Numbers of levels 1, 2… of an event picked after a goal (`EventPool`). A level past the last
## one keeps the last; empty = the blocks' own numbers. Level 0 (a buff not picked: the event
## timer, pickups) always uses the blocks' own numbers.
@export var levels: Array[EventLevel] = []


## Number `key` of level `level` (1…); `fallback` for level 0, no levels or no such key.
func level_value(level: int, key: String, fallback: float) -> float:
	if level <= 0 or levels.is_empty():
		return fallback
	var entry := levels[mini(level, levels.size()) - 1]
	return entry.value(key, fallback) if entry != null else fallback


## The numbers shown for level `level` (1…): [[title, value], ...]; titled ones only.
func level_rows(level: int) -> Array:
	var rows: Array = []
	if level <= 0 or levels.is_empty():
		return rows
	var entry := levels[mini(level, levels.size()) - 1]
	if entry == null:
		return rows
	for value in entry.values:
		if value != null and not value.title.is_empty():
			rows.append([value.title, value.value])
	return rows
