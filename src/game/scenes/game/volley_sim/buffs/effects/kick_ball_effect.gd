class_name KickBallEffect
extends BuffEffect

## Kicks the ball toward the middle of the court (over the owner's net): direction
## (`dir_x` toward the middle, `dir_y` up), `speed` m/s, no stick. Sets `handled` (the usual hit
## does not happen).

@export var speed: float = 18.0
@export var dir_x: float = 0.6
@export var dir_y: float = 0.8
## Counts as the owner's touch. Off when the core already counted it (CONTACT).
@export var counts_as_touch: bool = true


func run(sys: BuffSystem, ctx: BuffContext) -> void:
	var ball := ctx.ball
	if ball == null or ctx.owner < 0:
		return
	var side := sys.toward_middle(ctx.owner)
	var length := sqrt(dir_x * dir_x + dir_y * dir_y)
	var nx := side * dir_x / maxf(length, 0.001)
	var ny := dir_y / maxf(length, 0.001)
	ball.stick = 0
	ball.stick_player = -1
	ball.vx = nx * speed
	ball.vy = ny * speed
	PlayPhase.impact(ball, nx, ny, speed)
	ctx.handled = true
	if counts_as_touch:
		sys.touch_ball(ball, ctx.owner)
