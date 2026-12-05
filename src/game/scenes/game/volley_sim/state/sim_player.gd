class_name SimPlayer
extends RefCounted

## One blob inside `SimState` (metres, m/s). Plain data: the sim changes it, views and bots read it.

## While stuck to a wall: braking to a stop, hanging, sliding down.
enum WallPhase { DECEL, HANG, SLIDE }

var team: int = 0
var x: float = 0.0
var y: float = 0.0
var vx: float = 0.0
var vy: float = 0.0
## Jump input was held last tick (a new press = edge for wall jumps).
var jump_held: bool = false
## -1 / 1 while stuck to the left / right outer wall, 0 otherwise.
var cling: int = 0
## Ticks left in which a jump press still counts as a wall jump after letting go of the wall.
var wall_grace: int = 0
## Wall side (-1 / 1) the grace above belongs to.
var wall_grace_side: int = 0
## Ticks a jump press that did not jump yet is still kept (jump buffer).
var jump_buffer: int = 0
## Ticks left of the held rise at `VolleySim.jump_velocity()` after a floor jump.
var jump_hold: int = 0
## Ticks left of the apex stop (vertical speed held at 0 while the jump is held).
var peak_hold: int = 0
## `WallPhase` while stuck to a wall (set again on every new touch).
var wall_phase: int = WallPhase.DECEL
## Ticks left of the wall hang.
var wall_timer: int = 0
## This blob's ball touches since the last point (`hit_push_increase` grows its push with it).
var hit_count: int = 0
## Soft body (`soft_points` > 0, else empty): radius offset of each ring point (share of the
## radius, 0 = on the circle) and its speed (radius / s). Point i lies along `VolleySim`'s ring
## direction i (counter-clockwise from +x, y up).
var ring_off := PackedFloat64Array()
var ring_vel := PackedFloat64Array()
## Pickup in the slot (`BuffDef.id`), -1 = empty.
var slot: int = -1
## Blew up: out until the next serve (no moves, no touches).
var out: bool = false
## Action input was held last tick (a new press = edge).
var action_held: bool = false
## Bumps on every teleport: views jump instead of smoothing.
var warp: int = 0


## Standing still at height `p_y`; the serve phase lines players up.
static func create(p_team: int, p_y: float) -> SimPlayer:
	var player := SimPlayer.new()
	player.team = p_team
	player.y = p_y
	return player


## Snapshot form (rollback / hash). Keys and order are part of the determinism hash.
## The soft ring is only there when it is on, so rigid-blob snapshots (and their hash) stay as
## they were.
func to_dict() -> Dictionary:
	var d := {
		"team": team, "x": x, "y": y, "vx": vx, "vy": vy, "jh": 1 if jump_held else 0, "cling": cling,
		"wg": wall_grace, "wgs": wall_grace_side, "jb": jump_buffer, "jhd": jump_hold, "pk": peak_hold,
		"wp": wall_phase, "wt": wall_timer, "hc": hit_count, "sl": slot, "out": 1 if out else 0,
		"ah": 1 if action_held else 0, "wr": warp,
	}
	if not ring_off.is_empty():
		d["ro"] = ring_off.duplicate()
		d["rv"] = ring_vel.duplicate()
	return d


static func from_dict(d: Dictionary) -> SimPlayer:
	var player := SimPlayer.new()
	player.team = d["team"]
	player.x = d["x"]
	player.y = d["y"]
	player.vx = d["vx"]
	player.vy = d["vy"]
	player.jump_held = int(d["jh"]) != 0
	player.cling = d["cling"]
	player.wall_grace = d["wg"]
	player.wall_grace_side = d["wgs"]
	player.jump_buffer = d["jb"]
	player.jump_hold = d["jhd"]
	player.peak_hold = d["pk"]
	player.wall_phase = d["wp"]
	player.wall_timer = d["wt"]
	player.hit_count = d["hc"]
	player.slot = d["sl"]
	player.out = int(d["out"]) != 0
	player.action_held = int(d["ah"]) != 0
	player.warp = d["wr"]
	if d.has("ro"):
		player.ring_off = PackedFloat64Array(Array(d["ro"]))
		player.ring_vel = PackedFloat64Array(Array(d["rv"]))
	return player
