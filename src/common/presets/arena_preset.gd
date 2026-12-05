class_name ArenaPreset
extends Resource

## Court geometry (meters, x = 0 at the center, y = 0 on the floor). The court is split into
## one zone per team with a net between neighbouring zones.

## Half of the court width: walls at ±half_width.
@export var half_width: float = 7.0
## The ball bounces off the ceiling here; a blob stops against it (its rise and held rise end).
@export var ceiling: float = 6.6
@export var net_height: float = 2.4
## Half of the net thickness.
@export var net_half_width: float = 0.06
## Extra gap between a blob and the net.
@export var net_clearance: float = 0.07
## Height the served ball hangs at.
@export var serve_height: float = 5.0
## Serve ball sits this far from the server toward the court center.
@export var serve_offset: float = 1.0
## The ball counts as landed below this height while falling.
@export var floor_score_y: float = 0.4

## Turn of the whole court on screen, degrees (a buff sets 180 = upside down). View only.
@export_range(-180.0, 180.0, 1.0) var view_angle: float = 0.0
## Water up to this height, m (0 = dry; a rally theme floods the court). Below it blobs and the
## ball wade (`water_*` in physics).
@export_range(0.0, 6.0, 0.05) var water_level: float = 0.0
## Sideways share of gravity (+ = toward the right wall); a rally theme rocks the court with it.
@export_range(-1.0, 1.0, 0.01) var gravity_tilt: float = 0.0
## Radius of a pickup lying on the court, m.
@export_range(0.1, 2.0, 0.05) var pickup_radius: float = 0.45
## Pickups keep this far from the zone's walls and net, m.
@export_range(0.0, 3.0, 0.05) var pickup_margin: float = 0.8
## Pickups appear at a random height between these, m.
@export_range(0.0, 6.0, 0.05) var pickup_min_y: float = 0.9
@export_range(0.0, 6.0, 0.05) var pickup_max_y: float = 3.2


func to_dict() -> Dictionary:
	return {
		"half_width": half_width, "ceiling": ceiling, "net_height": net_height,
		"net_half_width": net_half_width, "net_clearance": net_clearance,
		"serve_height": serve_height, "serve_offset": serve_offset, "floor_score_y": floor_score_y,
		"pickup_radius": pickup_radius, "pickup_margin": pickup_margin,
		"pickup_min_y": pickup_min_y, "pickup_max_y": pickup_max_y, "view_angle": view_angle,
		"water_level": water_level, "gravity_tilt": gravity_tilt,
	}
