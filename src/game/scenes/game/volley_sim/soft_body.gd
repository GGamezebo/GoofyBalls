class_name SimSoftBody
extends RefCounted

## Gish-like soft blob inside the deterministic sim (`soft_points` > 0): a spring ring of radius
## offsets around the blob center (`SimPlayer.ring_off` / `ring_vel`) that springs toward a rest
## shape (sagging on the floor, stretched in flight, flat on a sticky wall), is coupled to its
## neighbours and keeps its area. Its outline is the blob hitbox for the ball, so dents, splats
## and wobble change the bounce. Same math as the view-only `SoftRing`, but rollback-safe:
## only + - * / and sqrt, ring directions without sin/cos, fixed loop order, state in `SimPlayer`.
## Knobs: the "Soft body" group of `PhysicsPreset` (read through `sim.param`).


## Unit directions of an `n`-point ring (counter-clockwise from +x, y up) as [xs, ys], built with
## half-angle steps and rotations only (no sin/cos, the same bits on every device). `n` is
## rounded down to a power of two, at least 4; 0 or less = no ring.
static func ring_dirs(n: int) -> Array:
	var xs := PackedFloat64Array()
	var ys := PackedFloat64Array()
	if n <= 0:
		return [xs, ys]
	var count := 4
	var c := 0.0 # cos and sin of the step angle (90° for 4 points)
	var s := 1.0
	while count * 2 <= n:
		var half_c := sqrt((1.0 + c) * 0.5)
		var half_s := sqrt((1.0 - c) * 0.5)
		c = half_c
		s = half_s
		count *= 2
	xs.resize(count)
	ys.resize(count)
	var x := 1.0
	var y := 0.0
	for i in count:
		xs[i] = x
		ys[i] = y
		var nx := x * c - y * s
		var ny := x * s + y * c
		x = nx
		y = ny
	return [xs, ys]


## Makes the player's ring match the sim's (sizes follow `soft_points`, also when tuned live).
static func ensure(player: SimPlayer, n: int) -> void:
	if player.ring_off.size() == n:
		return
	player.ring_off = PackedFloat64Array()
	player.ring_vel = PackedFloat64Array()
	player.ring_off.resize(n)
	player.ring_vel.resize(n)


## Push the side facing (sx, sy) in by `amount` (radius / s); the rest bulges out by `bulge` of it.
static func kick(sim: VolleySim, player: SimPlayer, sx: float, sy: float, amount: float, bulge: float) -> void:
	var xs := sim.ring_xs
	var ys := sim.ring_ys
	for i in player.ring_vel.size():
		var facing := xs[i] * sx + ys[i] * sy
		if facing > 0.0:
			player.ring_vel[i] -= amount * facing * facing
		else:
			player.ring_vel[i] += amount * bulge * (1.0 - facing * facing)


## One tick of the ring toward its rest shape. `on_floor` / `cling` are this tick's contacts.
static func step(sim: VolleySim, player: SimPlayer, on_floor: bool) -> void:
	var n := player.ring_off.size()
	if n == 0:
		return
	var xs := sim.ring_xs
	var ys := sim.ring_ys
	var targets := PackedFloat64Array()
	targets.resize(n)
	var speed := sqrt(player.vx * player.vx + player.vy * player.vy)
	var stretching := not on_floor and speed > sim.param("soft_stretch_min_mps", player)
	var ax := 0.0
	var ay := 0.0
	var stretch := 1.0
	if stretching:
		ax = player.vx / speed
		ay = player.vy / speed
		stretch = minf(1.0 + speed * sim.param("soft_stretch_per_mps", player), sim.param("soft_max_stretch", player))
	var floor_limit := sim.param("soft_floor_flatten", player)
	var wall_limit := sim.param("soft_wall_flatten", player)
	for i in n:
		var target := 0.0
		if stretching:
			var along := xs[i] * ax + ys[i] * ay
			var across := ys[i] * ax - xs[i] * ay
			target += 1.0 / sqrt(along * along / (stretch * stretch) + across * across * stretch * stretch) - 1.0
		if on_floor:
			target += _flatten(-ys[i], floor_limit)
		if player.cling != 0:
			target += _flatten(xs[i] * float(player.cling), wall_limit)
		targets[i] = target

	var omega := TAU * sim.param("soft_hz", player)
	var stiffness := omega * omega
	var damping := 2.0 * sim.param("soft_damping", player) * omega
	var coupling := stiffness * sim.param("soft_tension", player)
	var min_offset := sim.param("soft_min_offset", player)
	var max_offset := sim.param("soft_max_offset", player)
	var substeps := maxi(sim.param_i("soft_substeps", player), 1)
	var dt := VolleySim.DT / float(substeps)
	var off := player.ring_off
	var vel := player.ring_vel
	for _s in substeps:
		for i in n:
			var neighbours := off[(i + n - 1) % n] + off[(i + 1) % n] - 2.0 * off[i]
			vel[i] += (-stiffness * (off[i] - targets[i]) - damping * vel[i] + coupling * neighbours) * dt
		var mean := 0.0
		for i in n:
			off[i] += vel[i] * dt
			mean += off[i]
		mean /= float(n)
		for i in n:
			off[i] = clampf(off[i] - mean, min_offset, max_offset)
	player.ring_off = off
	player.ring_vel = vel


## How far down the body moves so a sagging bottom still sits on the floor (m, ≥ 0); 0 in the air.
static func floor_shift(sim: VolleySim, player: SimPlayer, on_floor: bool) -> float:
	if not on_floor or player.ring_off.is_empty():
		return 0.0
	var ys := sim.ring_ys
	var reach := -INF
	for i in player.ring_off.size():
		reach = maxf(reach, -ys[i] * (1.0 + player.ring_off[i]))
	return maxf(1.0 - reach, 0.0) * sim.param("blob_radius", player)


## Ball (bx, by, radius `ball_radius`) against the blob outline. Returns [] when apart, else
## [nx, ny, push, surface_speed, ux, uy]: outward normal of the touched outline edge, how far to
## push the ball out along it, the outline's outward speed there (m/s) and the unit direction from
## the body center to the ball.
static func contact(sim: VolleySim, player: SimPlayer, on_floor: bool, bx: float, by: float, ball_radius: float) -> Array:
	var n := player.ring_off.size()
	var radius := sim.param("blob_radius", player)
	var cx := player.x
	var cy := player.y - floor_shift(sim, player, on_floor)
	var dx := bx - cx
	var dy := by - cy
	var dist := sqrt(dx * dx + dy * dy)
	var reach := radius * (1.0 + sim.param("soft_max_offset", player)) + ball_radius
	if dist >= reach:
		return []
	var ux := 0.0
	var uy := 1.0
	if dist > 0.000001:
		ux = dx / dist
		uy = dy / dist
	var xs := sim.ring_xs
	var ys := sim.ring_ys
	var best := 0
	var best_dot := -INF
	for i in n:
		var dot := xs[i] * ux + ys[i] * uy
		if dot > best_dot:
			best_dot = dot
			best = i
	var prev := (best + n - 1) % n
	var next := (best + 1) % n
	var other := next if xs[next] * ux + ys[next] * uy >= xs[prev] * ux + ys[prev] * uy else prev
	var ra := radius * (1.0 + player.ring_off[best])
	var rb := radius * (1.0 + player.ring_off[other])
	var pax := cx + xs[best] * ra
	var pay := cy + ys[best] * ra
	var ex := cx + xs[other] * rb - pax
	var ey := cy + ys[other] * rb - pay
	var nx := ey
	var ny := -ex
	if nx * ux + ny * uy < 0.0:
		nx = -nx
		ny = -ny
	var edge_len := sqrt(nx * nx + ny * ny)
	if edge_len < 0.000001:
		nx = ux
		ny = uy
	else:
		nx /= edge_len
		ny /= edge_len
	var gap := (bx - pax) * nx + (by - pay) * ny
	if gap >= ball_radius:
		return []
	var surface_speed := (player.ring_vel[best] + player.ring_vel[other]) * 0.5 * radius
	return [nx, ny, ball_radius - gap, surface_speed, ux, uy]


## Rest offset of a point facing a flat surface by `facing` (cos to its normal), flattened at
## `limit` of the radius.
static func _flatten(facing: float, limit: float) -> float:
	return limit / facing - 1.0 if facing > limit else 0.0
