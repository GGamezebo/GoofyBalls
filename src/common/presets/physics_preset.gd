class_name PhysicsPreset
extends Resource

## Physics numbers for one preset (Classic, Moon, ...). Meters, seconds, y up.
## Balance knobs: every number the sim uses for movement, hits and the ball lives here, so a
## preset is tuned in the inspector (hover a field for what it does).

@export_group("Blob run")
@export var blob_radius: float = 0.5
## Top run speed on the floor (m/s).
@export var move_speed: float = 6.5
## Floor: speeding up along the stick when `snap_move` is off (m/s²). Tar blob (Gish): reaches
## full speed in ~0.15 s.
@export var ground_accel: float = 45.0
## Floor: braking while the stick points against the motion (m/s²): above `ground_accel` =
## quick turns.
@export var ground_decel: float = 65.0
## Floor: braking with the stick released (m/s²): low = the blob slides on (ice).
@export var ground_friction: float = 65.0
## Snap horizontal speed to the stick on the floor (crisp control) instead of accelerating.
@export var snap_move: bool = false
## Top steering speed in the air (m/s).
@export var air_max_speed: float = 6.5
## Air: speeding up along the stick (m/s²).
@export var air_accel: float = 28.6
## Air: braking while the stick points against the motion (m/s²).
@export var air_decel: float = 28.6
## Air: braking with the stick released (m/s²).
@export var air_friction: float = 28.6

@export_group("Blob jump")
## Upward speed at the jump (m/s): jump height = v² / (2 × gravity).
@export var jump_velocity: float = 11.6
## Blob gravity (m/s²).
@export var gravity: float = 22.0
## Gravity multiplier while rising with the jump released: tap = short hop, hold = full jump.
@export var jump_cut_gravity: float = 2.2
## Gravity multiplier while falling: above 1 = quicker, heavier landing (1 = off).
@export var fall_gravity_mult: float = 1.0
## Fastest fall (m/s); the default is too high to ever be reached.
@export var fall_speed_max: float = 100.0
## Apex hang: while the jump is held and the vertical speed is below this (m/s, both ways), the
## `jump_hang_*` multipliers apply, so the blob floats at the top to aim a hit (0 = off).
@export var jump_hang_speed: float = 0.0
## Apex hang: gravity multiplier (below 1 = floatier top of the jump).
@export var jump_hang_gravity_mult: float = 1.0
## Apex hang: multiplier on the air steering (`air_accel`, `air_decel`, `air_friction`).
@export var jump_hang_accel_mult: float = 1.0

@export_group("Blob wall")
## Outer walls (never nets): pushing into one in the air sticks to it and slides down this slow.
@export var wall_slide_speed: float = 1.4
## Upward speed of a wall jump (m/s).
@export var wall_jump_velocity: float = 10.5
## Sideways push away from the wall on a wall jump (m/s).
@export var wall_jump_push: float = 5.5
## Ticks after letting go of the wall in which a new jump press is still a wall jump (60 = 1 s;
## 0 = only while stuck or on the very tick it lets go).
@export var wall_jump_grace_ticks: int = 0

@export_group("Hit")
## Base speed the ball gets from a touch (m/s), multiplied by `hit_push`.
@export var hit_speed: float = 8.8
@export var hit_push: float = 0.75
## Share of the ball's incoming speed that bounces back off the blob.
@export_range(0.0, 1.0) var hit_reflect: float = 0.4
## Share of the blob's own run speed passed to the ball.
@export_range(0.0, 2.0) var hit_carry_x: float = 0.75
## Share of the blob's own jump speed passed to the ball.
@export_range(0.0, 2.0) var hit_carry_y: float = 0.5
## A touch counts as "from below" when the contact normal points up more than this (0..1).
@export_range(0.0, 1.0) var hit_loft_min: float = 0.2
## Minimal upward ball speed after a touch from below (m/s), scaled by how much from below.
@export var hit_min_up: float = 4.5
## Side / top touches: the ball never goes down faster than this (m/s, negative = down).
@export var hit_floor_vy: float = -10.0
## The same blob can't touch the ball again for this many ticks (60 = 1 s).
@export var touch_cooldown_ticks: int = 12

@export_group("Ball")
@export var ball_radius: float = 0.35
## Ball gravity (m/s²): lower = floatier ball. Tar ball (Gish) is heavier than a beach ball.
@export var ball_gravity: float = 5.0
## Air drag per second (share of speed lost).
@export_range(0.0, 1.0) var ball_damp: float = 0.115
## Share of speed kept after hitting a wall or the net (soft tar loses energy).
@export_range(0.0, 1.0) var ball_bounce: float = 0.62
## Share of the speed along a side wall / net the tar loses on contact (0 = slick, 1 = glued).
## Keep it low: high grip slides the ball down the back wall into cheap 4-touch faults.
@export_range(0.0, 1.0) var ball_grip: float = 0.15
## Ticks the ball sticks to a blob after a touch before it is launched (0 = instant hit).
## It rides along meanwhile, so moving / jumping while it sticks steers the shot.
@export var ball_stick_ticks: int = 3
@export var ball_max_speed: float = 38.0
## Collision steps per tick (more = no tunnelling through thin nets at high speed).
@export var ball_substeps: int = 4


func to_dict() -> Dictionary:
	return {
		"blob_radius": blob_radius, "move_speed": move_speed, "ground_accel": ground_accel,
		"ground_decel": ground_decel, "ground_friction": ground_friction, "snap_move": snap_move,
		"air_max_speed": air_max_speed, "air_accel": air_accel, "air_decel": air_decel,
		"air_friction": air_friction,
		"jump_velocity": jump_velocity, "gravity": gravity, "jump_cut_gravity": jump_cut_gravity,
		"fall_gravity_mult": fall_gravity_mult, "fall_speed_max": fall_speed_max,
		"jump_hang_speed": jump_hang_speed, "jump_hang_gravity_mult": jump_hang_gravity_mult,
		"jump_hang_accel_mult": jump_hang_accel_mult,
		"wall_slide_speed": wall_slide_speed, "wall_jump_velocity": wall_jump_velocity,
		"wall_jump_push": wall_jump_push, "wall_jump_grace_ticks": wall_jump_grace_ticks,
		"hit_speed": hit_speed, "hit_min_up": hit_min_up,
		"hit_reflect": hit_reflect, "hit_push": hit_push, "hit_floor_vy": hit_floor_vy,
		"hit_carry_x": hit_carry_x, "hit_carry_y": hit_carry_y, "hit_loft_min": hit_loft_min,
		"touch_cooldown_ticks": touch_cooldown_ticks, "ball_radius": ball_radius,
		"ball_gravity": ball_gravity, "ball_damp": ball_damp, "ball_bounce": ball_bounce,
		"ball_grip": ball_grip, "ball_stick_ticks": ball_stick_ticks,
		"ball_max_speed": ball_max_speed, "ball_substeps": ball_substeps,
	}
