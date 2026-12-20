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
## Empty = `value`; else the number with this key of the buff's event level (`BuffDef.levels`),
## `value` when the buff has no level or the level has no such key.
@export var value_key: String = ""
## Seconds to fade in after the grant (0 = at once).
@export var ramp_in_time: float = 0.0
## Seconds to fade out before the buff ends (0 = at once).
@export var ramp_out_time: float = 0.0
## Grows with ball touches (anyone's) since the grant: full `value` after this many (0 = off).
## With `ramp_in_time` it grows with time instead; both = the smaller of the two.
@export var touch_steps: int = 0
## Swings back and forth: `value` × a triangle wave −1…1 with this period, s (0 = off; the screen
## tilts left and right).
@export var wave_period_time: float = 0.0
