class_name ModifierDef
extends Resource

## One number a buff changes while it is active: any knob of physics / arena / rules, for the
## bodies `to` picks. Stack order per number: SET (last wins) → MUL → ADD → AT_LEAST / AT_MOST →
## the catalog's limits.

enum Op { SET, MUL, ADD, AT_LEAST, AT_MOST }
## TARGET = the buff's own target (a global buff: every body); TARGET_TEAM / OPPONENTS = blobs of
## the target's team / the other teams; NET = every net.
enum To { TARGET, BALL, TARGET_TEAM, OPPONENTS, ALL, NET }

## Name of the knob ("gravity", "net_height", "max_touches"...).
@export var param: String = ""
@export var to: To = To.TARGET
@export var op: Op = Op.MUL
@export var value: float = 1.0
## Seconds to fade in after the grant (0 = at once).
@export var ramp_in_time: float = 0.0
## Seconds to fade out before the buff ends (0 = at once).
@export var ramp_out_time: float = 0.0
