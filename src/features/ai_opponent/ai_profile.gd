class_name AiProfile
extends Resource

## How a bot plays (balance knobs): moving, mistakes, planned shots. Distances are shares of the
## blob-to-ball reach (both radii together) and of the jump, so one profile works for any physics.
## The weakest and the strongest one make the difficulty levels (`AiLevelSet` blends them).

@export_group("Moving")
## Share of the full stick the bot uses (1 = runs as fast as a player can).
@export_range(0.1, 1.0) var max_axis: float = 1.0
## Distance to the target (reaches) at which the bot runs at full speed; closer it slows down.
@export var full_speed_dist: float = 1.26
## Closer than this (reaches) the bot stops (no jitter around the target).
@export var stop_dist: float = 0.084
## How fast the bot's stick follows what it wants (per second): lower = lazier, more human.
@export var axis_smooth: float = 14.0

@export_group("Mistakes")
## Seconds before the bot notices that somebody hit the ball; until then it plays the old flight.
@export var reaction_time: float = 0.0
## How far off (reaches, up to, each way) the bot guesses where the ball comes down, new guess every touch.
@export var aim_error: float = 0.0
## How far off (reaches, up to, each way) it judges the ball's height when it jumps, new guess every touch.
@export var jump_error: float = 0.0
## Share of both errors on a serve (it hangs still, then drops straight down).
@export_range(0.0, 1.0) var serve_error_share: float = 0.4
## Chance per ball coming over to simply miss it: the bot stops for `lapse_time`.
@export_range(0.0, 1.0) var lapse_chance: float = 0.0
@export var lapse_time: float = 0.6

@export_group("Planned shots")
## Share of balls the bot plays with a planned shot (`AiShotPlanner`) away from the opponent;
## the rest it just sends over.
@export_range(0.0, 1.0) var attack_chance: float = 0.0
## Random extra score of each possible shot (m): higher = less predictable, less exact.
@export var shot_variety: float = 1.5
## A shot is played only if it still gets over when the touch is off by this angle (radians):
## higher = fewer balls in the net, but slower, higher shots.
@export_range(0.0, 0.5) var shot_safety: float = 0.0
## Shots looked at per tick: higher = decides sooner, costs more CPU.
@export_range(1, 200) var plan_tries: int = 16

@export_group("Positioning")
## Stand this far (reaches) behind the landing point (away from the net) so the hit sends the ball over.
@export var aim_behind: float = 0.63
## Where to wait while the ball is on the other side (share of the zone depth from the net).
@export_range(0.0, 1.0) var home_fraction: float = 0.45
## Keep at least this far (reaches) from the net (on top of the blob radius).
@export var net_margin: float = 0.16
## How many ticks ahead the bot predicts the ball (60 = 1 s).
@export var predict_ticks: int = 300

@export_group("Pickups")
## Seconds the bot holds a pickup before it uses it (with the ball on its side).
@export var pickup_use_delay: float = 1.5

@export_group("Event pick")
## Seconds the bot "thinks" before it picks a random offered event (the timer runs meanwhile).
@export var event_pick_delay: float = 1.5

@export_group("Jumping")
## Jump only when the ball is this close horizontally (reaches).
@export var jump_range_x: float = 0.95
## Jump only when the falling ball is above this share of the height a standing blob touches it at...
@export var jump_height_min: float = 0.9
## ...and at most this share of the jump above that height.
@export var jump_height_max: float = 0.52


## A profile between `from` (`weight` 0) and `to` (1): every number is blended.
static func blend(from: AiProfile, to: AiProfile, weight: float) -> AiProfile:
	var out := AiProfile.new()
	for property in out.get_property_list():
		if not (int(property["usage"]) & PROPERTY_USAGE_SCRIPT_VARIABLE):
			continue
		var key: String = property["name"]
		var value := lerpf(float(from.get(key)), float(to.get(key)), weight)
		out.set(key, roundi(value) if int(property["type"]) == TYPE_INT else value)
	return out
