class_name SimBuff
extends RefCounted

## One active buff inside `SimState`. `def` = `BuffDef.id`. Its modifiers are not stored: they
## come from the def while the buff is active.

enum Target { GLOBAL, PLAYER, TEAM, BALL }

## Unique within the match (`SimState.next_uid`).
var uid: int = 0
var def: int = 0
var target_kind: int = Target.GLOBAL
## Player / team / ball index; -1 = global.
var target: int = -1
## Player who caused it (-1 = nobody).
var source: int = -1
## Ticks since the grant (modifier ramps).
var age: int = 0
## Ticks left; -1 = until the match ends.
var left: int = -1
## `SimState.touch_serial` at the grant (modifiers that grow with touches).
var touch0: int = 0
## Free slots for blocks.
var a: int = 0
var b: int = 0
## Event level (`BuffDef.levels`) of an event picked after a goal; 0 = none (the blocks' own
## numbers).
var level: int = 0


static func create(p_uid: int, p_def: int, p_kind: int, p_target: int, p_source: int, p_left: int) -> SimBuff:
	var buff := SimBuff.new()
	buff.uid = p_uid
	buff.def = p_def
	buff.target_kind = p_kind
	buff.target = p_target
	buff.source = p_source
	buff.left = p_left
	return buff


## Snapshot form (rollback / hash). Keys and order are part of the determinism hash. The level
## is only there when it is set, so snapshots of buffs without one stay as they were.
func to_dict() -> Dictionary:
	var d := {"u": uid, "d": def, "k": target_kind, "t": target, "s": source, "g": age, "l": left, "a": a, "b": b, "t0": touch0}
	if level != 0:
		d["lv"] = level
	return d


static func from_dict(d: Dictionary) -> SimBuff:
	var buff := create(d["u"], d["d"], d["k"], d["t"], d["s"], d["l"])
	buff.age = d["g"]
	buff.a = d["a"]
	buff.b = d["b"]
	buff.touch0 = d["t0"]
	buff.level = d.get("lv", 0)
	return buff
