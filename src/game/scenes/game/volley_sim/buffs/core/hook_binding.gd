class_name HookBinding
extends Resource

## "When `hook` happens, run `effects` in this order." A new hook = a new enum value plus one
## `fire` call at its place in the core; existing buffs do not change.

enum Hook {
	GRANT, ACTIVATE, TICK, CONTACT, RALLY_END, SERVE, EXPIRE,
	SPAWN, HAZARD_TICK, BALL_OVERLAP, PLAYER_OVERLAP, BOUNDS, DESPAWN,
}

@export var hook: Hook = Hook.ACTIVATE
@export var effects: Array[BuffEffect] = []
