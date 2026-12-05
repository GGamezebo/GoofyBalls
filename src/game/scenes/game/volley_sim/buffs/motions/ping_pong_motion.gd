class_name PingPongMotion
extends HazardMotion

## Flies left and right at `speed` m/s, turning `margin` m before the outer walls (UFO).

@export var speed: float = 3.0
@export var margin: float = 0.5


func step(sys: BuffSystem, hazard: SimHazard) -> void:
	if hazard.vx == 0.0:
		hazard.vx = speed
	hazard.x += hazard.vx * VolleySim.DT
	var limit := sys.sim.param("half_width") - margin - hazard.w
	if hazard.x > limit:
		hazard.x = limit
		hazard.vx = -absf(hazard.vx)
	elif hazard.x < -limit:
		hazard.x = -limit
		hazard.vx = absf(hazard.vx)
