class_name BuffContext
extends RefCounted

## What a hook is about, filled by the core before it runs a hook's blocks. Scratch only: reused,
## never stored in the state. Blocks may set `handled` / `cancel` to change what the core does next.

## The buff whose hook runs (null for a world object's hook).
var buff: SimBuff
## The world object whose hook runs, or the one just spawned for a buff.
var hazard: SimHazard
## Player the hook is about (the touching / overlapping one); -1 = none.
var player: int = -1
## Player the buff or object belongs to; -1 = none (global).
var owner: int = -1
var ball: SimBall
## Placement output / blast centre (m).
var x: float = 0.0
var y: float = 0.0
## First object of a pair (portal entrance) for the second one's placement.
var anchor: SimHazard
## A block took over what the core would do (the leg kicked instead of the usual hit).
var handled: bool = false
## A block cancels what the core was about to do.
var cancel: bool = false


func clear() -> void:
	buff = null
	hazard = null
	player = -1
	owner = -1
	ball = null
	x = 0.0
	y = 0.0
	anchor = null
	handled = false
	cancel = false


## uid of the buff behind this hook (the object's own source for an object hook); -1 = none.
func source_uid() -> int:
	if buff != null:
		return buff.uid
	if hazard != null:
		return hazard.source
	return -1


## `x` / `y` = the object, else the owner's blob.
func locate(sys: BuffSystem) -> void:
	if hazard != null:
		x = hazard.x
		y = hazard.y
	elif owner >= 0:
		var body := sys.sim.state.players[owner]
		x = body.x
		y = body.y
