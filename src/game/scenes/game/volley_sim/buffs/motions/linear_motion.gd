class_name LinearMotion
extends HazardMotion

## Flies straight at its own speed (`vx`, `vy`, m/s), as it was launched (rocket).


func step(_sys: BuffSystem, hazard: SimHazard) -> void:
	hazard.x += hazard.vx * VolleySim.DT
	hazard.y += hazard.vy * VolleySim.DT
