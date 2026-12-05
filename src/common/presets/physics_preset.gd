class_name PhysicsPreset
extends Resource

## Physics numbers for one preset (Classic, Moon, ...). Meters, seconds, y up.
## Balance knobs: every number the sim uses for movement, hits and the ball lives here, so a
## preset is tuned in the inspector (hover a field for what it does).

## Jelly physics: the blob is a soft body inside the sim (knobs in "Soft body" below) and its
## wobbling outline is the hitbox for the ball. Off = rigid circle and none of that logic runs
## (no cost, the old snapshot and hash).
@export var soft_body: bool = true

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
## Friction brakes whenever the blob moves, stick held or not (designer's model); off = only with
## the stick released. On: the stick speeds up by `*_accel` − `*_friction`, so keep accel above
## friction; friction comes first in the tick, so the blob still reaches the top speed.
@export var friction_always: bool = false
## Top steering speed in the air (m/s).
@export var air_max_speed: float = 6.5
## Air: speeding up along the stick (m/s²).
@export var air_accel: float = 28.6
## Air: braking while the stick points against the motion (m/s²).
@export var air_decel: float = 28.6
## Air: braking with the stick released (m/s²).
@export var air_friction: float = 28.6

@export_group("Blob jump")
## Full floor jump height (m), jump held all the way up, without the apex stop. The jump speed is
## worked out from it: height = v × `jump_speed_up_time` + rise under `gravity` (with the soft
## hang). Changing gravity, the held rise or the soft hang keeps this height.
@export var jump_height: float = 3.06
## Short hop (m/s), Hollow Knight style: letting go of the jump during the held rise cuts the
## upward speed to this, so a tap is a low hop and holding jumps higher. Tap height ≈
## v² / (2 × gravity). Needs `jump_speed_up_time` > 0; at or above the jump speed = off.
@export var jump_velocity_initial: float = 11.6
## Held rise (s), floor jumps only: while the jump stays held, the blob keeps rising at the jump
## speed this long before gravity slows it; letting go ends it at once and cuts the speed to
## `jump_velocity_initial` (0 = off: gravity from the take-off).
@export var jump_speed_up_time: float = 0.0
## Apex stop (s): with the jump still held at the top, the blob stops there this long before it
## falls; letting go drops it at once. Floor and wall jumps (0 = off).
@export var jump_peak_time: float = 0.0
## Blob gravity (m/s²).
@export var gravity: float = 22.0
## Gravity multiplier while falling: above 1 = quicker, heavier landing (1 = off).
@export var fall_gravity_mult: float = 1.0
## Fastest fall (m/s); the default is too high to ever be reached.
@export var fall_speed_max: float = 100.0
## Soft hang near the top: while the vertical speed is below this (m/s, both ways), held or not,
## the `jump_hang_*` multipliers apply, so the blob floats at the top to aim a hit. 0 = off.
@export var jump_hang_speed_threshold: float = 0.0
## Soft hang: gravity multiplier (below 1 = floatier top of the jump).
@export var jump_hang_gravity_mult: float = 1.0
## Soft hang and apex stop (`jump_peak_time`): multiplier on the air steering (`air_accel`,
## `air_decel`, `air_friction`).
@export var jump_hang_accel_mult: float = 1.0
## Jump buffer (s): a jump pressed this long before the blob touches the floor or sticks to a
## wall still jumps on touch (0 = off: only a press on the touch itself counts).
@export var jump_buffer_time: float = 0.0

@export_group("Blob wall")
## Outer walls only (nets never stick). An airborne blob stays stuck while
## stick × wall side > this (−1..1): 0.3 = push into the wall to stick; −0.3 = sticks on touch
## and lets go when the stick is pushed away from the wall.
@export_range(-1.0, 1.0) var wall_stick_axis: float = 0.3
## Touching a wall keeps the vertical speed (up or down) and brakes it to a stop at this rate
## (m/s²), then the blob hangs and slides. 0 = no brake or hang: slides from the first touch.
@export var wall_decel: float = 0.0
## Wall hang (s): stopped on the wall this long before it starts to slide.
@export var wall_hang_time: float = 0.0
## Speeding up while sliding down a wall (m/s²); 0 = blob gravity.
@export var wall_accel: float = 0.0
## Fastest slide down a wall (m/s).
@export var wall_slide_max_speed: float = 1.4
## Wall jump with the stick released: sideways speed away from the wall (m/s).
@export var wall_jump_force_base_x: float = 5.5
## Wall jump with the stick released: upward speed (m/s).
@export var wall_jump_force_base_y: float = 10.5
## Wall jump: sideways speed added along the stick (m/s): pushing away from the wall jumps
## further, toward it shorter. Keep it below `wall_jump_force_base_x`, or a jump toward the wall
## sticks again and the blob climbs.
@export var wall_jump_force_x: float = 0.0
## Seconds after letting go of the wall in which a new jump press is still a wall jump
## (0 = only while stuck or on the very tick it lets go).
@export var wall_jump_grace_time: float = 0.0

@export_group("Hit")
## Base speed the ball gets from a touch (m/s), multiplied by `hit_push`.
@export var hit_speed: float = 8.8
@export var hit_push: float = 0.75
## Each touch of the ball by a blob adds this to that blob's push (each blob counts its own):
## push = `hit_push` + its touches so far × this, so its first touch uses `hit_push`. Every blob
## is back to `hit_push` after a point. 0 = off.
@export var hit_push_increase: float = 0.0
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
## Share of blast pushes (self-destruct, rockets) a blob takes: 1 = as is, 0 = immovable.
@export_range(0.0, 3.0) var knockback_mult: float = 1.0

@export_group("Ball")
@export var ball_radius: float = 0.35
## Ball gravity (m/s²): lower = floatier ball. Tar ball (Gish) is heavier than a beach ball.
@export var ball_gravity: float = 7.0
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


@export_group("Water")
## Blob in water (centre below `water_level`): share of speed lost per second.
@export var water_drag: float = 6.0
## Blob in water: never faster sideways than this, m/s (wade, or crawl up the walls).
@export var water_max_speed: float = 2.5
## Ball in water: share of speed lost per second.
@export var water_ball_drag: float = 3.0

@export_group("Soft body")
## Blob body as a spring ring inside the sim (Gish tar), on with `soft_body`: its outline is the
## hitbox, so dents, sagging, stretching and wobble change how the ball bounces.
## Ring points while `soft_body` is on, rounded down to a power of two (16 or 32 is plenty; 0 =
## rigid too).
@export var soft_points: int = 32
## Wobble frequency (Hz) and damping ratio: low = slow gooey tar, high = rubber.
@export var soft_hz: float = 2.2
@export_range(0.0, 2.0) var soft_damping: float = 0.28
## Neighbour coupling: high = one smooth outline, low = every point wobbles on its own (jagged).
@export var soft_tension: float = 0.7
## Limits of a point's radius offset (share of the radius) after the volume correction.
@export var soft_min_offset: float = -0.6
@export var soft_max_offset: float = 0.7
## Integration substeps per tick (more = steadier stiff rings).
@export var soft_substeps: int = 3
## Rest shape on the floor: the bottom sags flat to this share of the radius (1 = round). The
## body sits on the floor, so a sagging blob is lower and wider.
@export_range(0.1, 1.0) var soft_floor_flatten: float = 0.78
## In the air the body stretches along its flight: per m/s of speed, the most, and the speed
## (m/s) below which it stays round.
@export var soft_stretch_per_mps: float = 0.035
@export var soft_max_stretch: float = 1.35
@export var soft_stretch_min_mps: float = 0.5
## Landing splat: ring speed (radius / s) per m/s of landing speed, how much the sides bulge and
## what share of it pushes the top down.
@export var soft_land_per_mps: float = 0.45
@export var soft_land_bulge: float = 1.3
@export var soft_land_top_share: float = 0.8
## Side pressed against a sticky wall flattens to this share of the radius; the splat when it
## sticks (radius / s) and how much the rest bulges.
@export_range(0.1, 1.0) var soft_wall_flatten: float = 0.55
@export var soft_cling_kick: float = 2.2
@export var soft_cling_bulge: float = 1.0
## Dent where the ball hits: ring speed (radius / s) per m/s of hit speed, and the share the far
## side bulges out by.
@export var soft_hit_dent: float = 0.3
@export var soft_hit_bulge: float = 0.8
## Share of the outline's own outward speed (springing back from a dent, a splat) passed to the
## ball on a touch: the jelly flings it.
@export_range(0.0, 2.0) var soft_surface_carry: float = 0.5


func to_dict() -> Dictionary:
	return {
		"blob_radius": blob_radius, "move_speed": move_speed, "ground_accel": ground_accel,
		"ground_decel": ground_decel, "ground_friction": ground_friction, "snap_move": snap_move,
		"friction_always": friction_always,
		"air_max_speed": air_max_speed, "air_accel": air_accel, "air_decel": air_decel,
		"air_friction": air_friction,
		"jump_velocity_initial": jump_velocity_initial,
		"jump_height": jump_height, "jump_speed_up_time": jump_speed_up_time,
		"jump_peak_time": jump_peak_time, "gravity": gravity,
		"fall_gravity_mult": fall_gravity_mult, "fall_speed_max": fall_speed_max,
		"jump_hang_speed_threshold": jump_hang_speed_threshold, "jump_hang_gravity_mult": jump_hang_gravity_mult,
		"jump_hang_accel_mult": jump_hang_accel_mult, "jump_buffer_time": jump_buffer_time,
		"wall_stick_axis": wall_stick_axis, "wall_decel": wall_decel,
		"wall_hang_time": wall_hang_time, "wall_accel": wall_accel,
		"wall_slide_max_speed": wall_slide_max_speed, "wall_jump_force_base_x": wall_jump_force_base_x,
		"wall_jump_force_base_y": wall_jump_force_base_y, "wall_jump_force_x": wall_jump_force_x,
		"wall_jump_grace_time": wall_jump_grace_time,
		"hit_speed": hit_speed, "hit_min_up": hit_min_up,
		"hit_reflect": hit_reflect, "hit_push": hit_push, "hit_push_increase": hit_push_increase, "hit_floor_vy": hit_floor_vy,
		"hit_carry_x": hit_carry_x, "hit_carry_y": hit_carry_y, "hit_loft_min": hit_loft_min,
		"touch_cooldown_ticks": touch_cooldown_ticks, "knockback_mult": knockback_mult, "ball_radius": ball_radius,
		"ball_gravity": ball_gravity, "ball_damp": ball_damp, "ball_bounce": ball_bounce,
		"ball_grip": ball_grip, "ball_stick_ticks": ball_stick_ticks,
		"ball_max_speed": ball_max_speed, "ball_substeps": ball_substeps,
		"water_drag": water_drag, "water_max_speed": water_max_speed, "water_ball_drag": water_ball_drag,
		"soft_body": soft_body, "soft_points": soft_points, "soft_hz": soft_hz, "soft_damping": soft_damping,
		"soft_tension": soft_tension, "soft_min_offset": soft_min_offset, "soft_max_offset": soft_max_offset,
		"soft_substeps": soft_substeps, "soft_floor_flatten": soft_floor_flatten,
		"soft_stretch_per_mps": soft_stretch_per_mps, "soft_max_stretch": soft_max_stretch,
		"soft_stretch_min_mps": soft_stretch_min_mps, "soft_land_per_mps": soft_land_per_mps,
		"soft_land_bulge": soft_land_bulge, "soft_land_top_share": soft_land_top_share,
		"soft_wall_flatten": soft_wall_flatten, "soft_cling_kick": soft_cling_kick,
		"soft_cling_bulge": soft_cling_bulge, "soft_hit_dent": soft_hit_dent,
		"soft_hit_bulge": soft_hit_bulge, "soft_surface_carry": soft_surface_carry,
	}
