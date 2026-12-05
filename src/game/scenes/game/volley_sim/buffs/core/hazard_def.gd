class_name HazardDef
extends Resource

## A kind of world object (pickup on the court, portal ring, leg, UFO, rocket, blast flash).
## Stateless: each live object is a `SimHazard` in the state.

enum Shape { CIRCLE, RECT }

## Stable int id (in the snapshot).
@export var id: int = 0
@export var title: String = ""
@export var shape: Shape = Shape.CIRCLE
## Radius (circle) or half width (rect), m.
@export var w: float = 0.5
## Half height (rect), m.
@export var h: float = 0.5
## Seconds it lives; -1 = until its buff ends or an effect removes it.
@export var life_time: float = -1.0
## Checked against the ball every ball substep (BALL_OVERLAP).
@export var hits_ball: bool = false
## Checked against blobs every tick (PLAYER_OVERLAP).
@export var hits_players: bool = false
## Reports touching the floor, walls or ceiling (BOUNDS).
@export var hits_bounds: bool = false
## How it moves; empty = stays where it was put.
@export var motion: HazardMotion
@export var hooks: Array[HookBinding] = []
