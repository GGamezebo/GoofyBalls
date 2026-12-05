class_name PlayPhase
extends SimPhase

## Rally in progress: the ball flies, bounces off walls / nets / blobs, teams count touches.
## Ball on the floor or one touch too many → RALLY_LOST (→ POINT).
##
## Tar ball (Gish feel): heavy, soft bounces that grip walls and nets, and a short stick to the
## blob on a touch (it rides along, then launches). The blob hitbox is a circle, or the jelly
## outline with a soft body (`SimSoftBody`, `soft_points` > 0); ball squish is view-only,
## driven by `impact_serial` + `impact_nx/ny` (direction the ball was pushed) + `impact_power`.


func _init(sim: VolleySim) -> void:
	super(VolleySim.Phase.PLAY, sim)


func get_state_name() -> String:
	return "play"


func enter(prev_state: FSMState, event_data: Dictionary) -> void:
	super(prev_state, event_data)
	for ball in _sim().state.balls:
		ball.frozen = false


func tick() -> void:
	var sim := _sim()
	var state := sim.state
	var ball := state.balls[0]
	ball.cooldown = maxi(0, ball.cooldown - 1)
	if ball.stick > 0:
		_step_stuck(sim, ball)
		return

	var vx := ball.vx
	var vy := ball.vy
	vy -= sim.param("ball_gravity", ball) * VolleySim.DT
	var tilt := sim.param("gravity_tilt", ball)
	if tilt != 0.0:
		vx += sim.param("ball_gravity", ball) * tilt * VolleySim.DT
	var drag := sim.param("ball_damp", ball)
	if ball.y < sim.param("water_level"):
		drag += sim.param("water_ball_drag", ball)
	var damp := maxf(0.0, 1.0 - drag * VolleySim.DT)
	vx *= damp
	vy *= damp
	var max_speed := sim.param("ball_max_speed", ball)
	var speed := sqrt(vx * vx + vy * vy)
	if speed > max_speed:
		vx = vx / speed * max_speed
		vy = vy / speed * max_speed
	ball.vx = vx
	ball.vy = vy

	var substeps := sim.param_i("ball_substeps", ball)
	var sub_dt := VolleySim.DT / float(substeps)
	for _k in substeps:
		ball.x = ball.x + ball.vx * sub_dt
		ball.y = ball.y + ball.vy * sub_dt
		_collide_walls(sim, ball)
		for net in state.nets:
			_collide_net(sim, ball, net)
		if _collide_players(sim, ball):
			return # touch fault ended the rally
		sim.buffs.ball_overlaps(ball) # every substep: a fast ball never skips a small object
		if state.phase != VolleySim.Phase.PLAY:
			return # a buff's touch was one too many
		if ball.stick > 0:
			return # glued to a blob: it carries the ball from the next tick

	var ball_radius := sim.param("ball_radius", ball)
	if ball.y <= sim.param("floor_score_y") and (ball.vy < -1.0 or ball.y <= ball_radius + 0.01):
		impact(ball, 0.0, 1.0, -ball.vy)
		_lose_rally(sim.zone_of(ball.x), VolleySim.Reason.FLOOR)


func _lose_rally(losing_team: int, reason: VolleySim.Reason) -> void:
	add_event(SimPhaseEvents.RALLY_LOST, {"losing_team": losing_team, "reason": reason})


## The ball rides on its blob at the contact offset; on the last stuck tick the hit launches it.
## Velocity keeps the incoming value meanwhile (the hit reflects part of it).
func _step_stuck(sim: VolleySim, ball: SimBall) -> void:
	var player := sim.state.players[ball.stick_player]
	ball.x = player.x + ball.stick_dx
	ball.y = maxf(player.y + ball.stick_dy, sim.param("ball_radius", ball))
	ball.stick -= 1
	if ball.stick > 0:
		return
	var dx := ball.stick_dx
	var dy := ball.stick_dy
	var dist := sqrt(dx * dx + dy * dy)
	var nx := 0.0
	var ny := 1.0
	if dist > 0.001:
		nx = dx / dist
		ny = dy / dist
	var surface_speed := 0.0
	if sim.soft_body:
		# Launch off the jelly outline where the ball sits now (a dent or a splat tilts the shot);
		# the wide reach finds the edge even if the jelly sagged away from the riding ball.
		var hit := SimSoftBody.contact(sim, player, sim.is_on_floor(ball.stick_player), ball.x, ball.y, sim.param("ball_radius", ball) + sim.param("blob_radius", player))
		if not hit.is_empty():
			nx = hit[0]
			ny = hit[1]
			surface_speed = hit[3]
	var stuck_to := ball.stick_player
	ball.stick_player = -1
	ball.cooldown = sim.param_i("touch_cooldown_ticks", ball)
	if sim.buffs.contact(stuck_to, ball):
		return # a buff launched it instead (the leg); the touch was counted when it stuck
	_apply_hit(sim, player, ball, nx, ny)
	_fling(sim, ball, nx, ny, surface_speed)
	impact(ball, nx, ny, sqrt(ball.vx * ball.vx + ball.vy * ball.vy))
	# Launch from a legal spot: the ride may have pressed the ball into a wall or a net.
	_collide_walls(sim, ball)
	for net in sim.state.nets:
		_collide_net(sim, ball, net)


## Visual squish event: the ball was pushed along (nx, ny) with `power` m/s of speed change.
static func impact(ball: SimBall, nx: float, ny: float, power: float) -> void:
	if power < 1.0:
		return
	ball.impact_serial += 1
	ball.impact_nx = nx
	ball.impact_ny = ny
	ball.impact_power = power


func _collide_walls(sim: VolleySim, ball: SimBall) -> void:
	var radius := sim.param("ball_radius", ball)
	var bounce := sim.param("ball_bounce", ball)
	var slide := 1.0 - sim.param("ball_grip", ball)
	var limit := sim.param("half_width") - radius
	var x := ball.x
	if x > limit or x < -limit:
		var nx := -1.0 if x > limit else 1.0
		var vn := ball.vx * nx
		ball.x = -limit * nx
		if vn < 0.0:
			ball.vx = -vn * bounce * nx
			ball.vy = ball.vy * slide
			impact(ball, nx, 0.0, -vn)
	# Ceiling: no grip, so lobs stay readable.
	var top := sim.param("ceiling") - radius
	if ball.y > top:
		ball.y = top
		if ball.vy > 0.0:
			impact(ball, 0.0, -1.0, ball.vy)
			ball.vy = -ball.vy * bounce


func _collide_net(sim: VolleySim, ball: SimBall, net: SimNet) -> void:
	var radius := sim.param("ball_radius", ball)
	var x := ball.x
	var y := ball.y
	var cx := clampf(x, net.x - net.half_w, net.x + net.half_w)
	var cy := clampf(y, 0.0, net.top)
	var dx := x - cx
	var dy := y - cy
	var d2 := dx * dx + dy * dy
	if d2 >= radius * radius:
		return
	var nx: float
	var ny: float
	var dist := sqrt(d2)
	if dist < 0.0001:
		# Center inside the net box: push out sideways, away from the net center.
		nx = 1.0 if x >= net.x else -1.0
		ny = 0.0
		dist = 0.0
	else:
		nx = dx / dist
		ny = dy / dist
	var push := radius - dist
	ball.x = x + nx * push
	ball.y = y + ny * push
	var vx := ball.vx
	var vy := ball.vy
	var vn := vx * nx + vy * ny
	if vn < 0.0:
		var bounce := sim.param("ball_bounce", ball)
		var slide := 1.0 - sim.param("ball_grip", ball)
		# Tangential part slows by the grip, normal part bounces back softly.
		var tx := (vx - vn * nx) * slide
		var ty := (vy - vn * ny) * slide
		ball.vx = tx - bounce * vn * nx
		ball.vy = ty - bounce * vn * ny
		impact(ball, nx, ny, -vn)


## Returns true when a touch fault ended the rally.
func _collide_players(sim: VolleySim, ball: SimBall) -> bool:
	var state := sim.state
	var ball_radius := sim.param("ball_radius", ball)
	var soft := sim.soft_body
	for i in state.players.size():
		var player := state.players[i]
		if player.out:
			continue # blew up: the ball passes through
		var reach := sim.param("blob_radius", player) + ball_radius
		var nx: float
		var ny: float
		var surface_speed := 0.0
		if soft:
			# Soft body: the ball meets the jelly outline, not a circle.
			var hit := SimSoftBody.contact(sim, player, sim.is_on_floor(i), ball.x, ball.y, ball_radius)
			if hit.is_empty():
				continue
			nx = hit[0]
			ny = hit[1]
			ball.x = ball.x + nx * float(hit[2])
			ball.y = ball.y + ny * float(hit[2])
			surface_speed = hit[3]
		else:
			var dx := ball.x - player.x
			var dy := ball.y - player.y
			var d2 := dx * dx + dy * dy
			if d2 >= reach * reach:
				continue
			var dist := sqrt(d2)
			if dist < 0.001:
				nx = 0.0
				ny = 1.0
				dist = 0.0
			else:
				nx = dx / dist
				ny = dy / dist
			# Blobs are kinematic: always separate the ball.
			var push := reach - dist
			ball.x = ball.x + nx * push
			ball.y = ball.y + ny * push

		if ball.last_toucher == i and ball.cooldown > 0:
			continue
		# A buff may take over the hit (the leg kicks): then no stick and no usual hit.
		var taken := sim.buffs.contact(i, ball)
		var stick_ticks := 0 if taken else sim.param_i("ball_stick_ticks", ball)
		var rel_vn := (ball.vx - player.vx) * nx + (ball.vy - player.vy) * ny
		if soft:
			# The ball dents the jelly where it hits; the far side bulges.
			SimSoftBody.kick(sim, player, nx, ny, maxf(-rel_vn, 0.0) * sim.param("soft_hit_dent", player), sim.param("soft_hit_bulge", player))
		if taken:
			ball.cooldown = sim.param_i("touch_cooldown_ticks", ball)
		elif stick_ticks > 0:
			# Tar: glue to the blob now, launch in `_step_stuck` once the stick runs out.
			impact(ball, nx, ny, -rel_vn)
			ball.stick = stick_ticks
			ball.stick_player = i
			if soft:
				ball.stick_dx = ball.x - player.x
				ball.stick_dy = ball.y - player.y
			else:
				ball.stick_dx = nx * reach
				ball.stick_dy = ny * reach
		else:
			_apply_hit(sim, player, ball, nx, ny)
			_fling(sim, ball, nx, ny, surface_speed)
			ball.cooldown = sim.param_i("touch_cooldown_ticks", ball)
		ball.last_toucher = i
		state.touch_serial += 1
		state.touch_player = i
		if sim.register_touch(i):
			return true
		if stick_ticks > 0:
			return false
	return false


## Launches the ball off the blob. Its push grows by `hit_push_increase` with each of its own
## touches (every blob reset on the serve after a point).
func _apply_hit(sim: VolleySim, player: SimPlayer, ball: SimBall, nx: float, ny: float) -> void:
	var loft := clampf(ny, 0.0, 1.0)
	var ivx := ball.vx
	var ivy := ball.vy
	var dot := ivx * nx + ivy * ny
	var bx := ivx - 2.0 * dot * nx
	var by := ivy - 2.0 * dot * ny
	var push := sim.param("hit_push", player) + float(player.hit_count) * sim.param("hit_push_increase", player)
	player.hit_count += 1
	var hit := sim.param("hit_speed", player) * push
	var reflect := sim.param("hit_reflect", player)
	var nvx := bx * reflect + nx * hit + player.vx * sim.param("hit_carry_x", player)
	var nvy := by * reflect + ny * hit + player.vy * sim.param("hit_carry_y", player)
	if loft > sim.param("hit_loft_min", player):
		nvy = maxf(nvy, sim.param("hit_min_up", player) * loft)
	else:
		nvy = maxf(nvy, sim.param("hit_floor_vy", player))
	ball.vx = nvx
	ball.vy = nvy


## Soft body: an outline springing outward at the touch (m/s) flings the ball along the normal.
func _fling(sim: VolleySim, ball: SimBall, nx: float, ny: float, surface_speed: float) -> void:
	if surface_speed <= 0.0:
		return
	var extra := surface_speed * sim.param("soft_surface_carry", ball)
	ball.vx = ball.vx + nx * extra
	ball.vy = ball.vy + ny * extra
