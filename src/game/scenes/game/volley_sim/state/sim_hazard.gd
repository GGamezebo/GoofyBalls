class_name SimHazard
extends RefCounted

## One world object of a buff inside `SimState` (pickup on the court, portal ring, leg, UFO,
## rocket, blast flash). `def` = `HazardDef.id`. Every kind uses these same fields, so a new buff
## never changes the snapshot schema.

## Unique within the match (`SimState.next_uid`).
var uid: int = 0
var def: int = 0
var x: float = 0.0
var y: float = 0.0
var vx: float = 0.0
var vy: float = 0.0
## Radius (circle) or half width / half height (rect), m.
var w: float = 0.0
var h: float = 0.0
## Ticks left; -1 = until its buff ends or an effect removes it.
var left: int = -1
## Player it belongs to (-1 = nobody).
var owner: int = -1
## uid of the buff that made it (-1 = a system); it goes when that buff ends.
var source: int = -1
## uid of the linked object (portal pair), -1 = none.
var link: int = -1
## Ticks it ignores overlaps.
var cooldown: int = 0
## Free slots for blocks (a pickup keeps its buff id in `a`).
var a: int = 0
var b: int = 0
var c: float = 0.0


## Snapshot form (rollback / hash). Keys and order are part of the determinism hash.
func to_dict() -> Dictionary:
	return {
		"u": uid, "d": def, "x": x, "y": y, "vx": vx, "vy": vy, "w": w, "h": h, "l": left,
		"o": owner, "s": source, "k": link, "cd": cooldown, "a": a, "b": b, "c": c,
	}


static func from_dict(d: Dictionary) -> SimHazard:
	var hazard := SimHazard.new()
	hazard.uid = d["u"]
	hazard.def = d["d"]
	hazard.x = d["x"]
	hazard.y = d["y"]
	hazard.vx = d["vx"]
	hazard.vy = d["vy"]
	hazard.w = d["w"]
	hazard.h = d["h"]
	hazard.left = d["l"]
	hazard.owner = d["o"]
	hazard.source = d["s"]
	hazard.link = d["k"]
	hazard.cooldown = d["cd"]
	hazard.a = d["a"]
	hazard.b = d["b"]
	hazard.c = d["c"]
	return hazard
