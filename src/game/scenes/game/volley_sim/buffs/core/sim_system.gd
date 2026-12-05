class_name SimSystem
extends Resource

## Base of directors that run every tick in catalog order (pickup spawner, env director).
## Their numbers come from the match rules through `sys.sim.param`; their state from `SimState`.


func tick(_sys: BuffSystem) -> void:
	pass


## The match was just set up (first serve entered).
func on_match_start(_sys: BuffSystem) -> void:
	pass


func on_rally_end(_sys: BuffSystem) -> void:
	pass


func on_serve(_sys: BuffSystem) -> void:
	pass
