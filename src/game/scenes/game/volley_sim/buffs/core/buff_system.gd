class_name BuffSystem
extends RefCounted

## Runs buffs inside `VolleySim`: the modifier stack behind `param()`, hooks at fixed tick points
## and the only verbs blocks may use to change the world. Keeps no match state of its own:
## everything lives in `sim.state` (rollback / save-load safe); the modifier index below is
## derived from `state.buffs` and rebuilt when it may be stale.

const Hook := HookBinding.Hook

var sim: VolleySim
var catalog: BuffCatalog
## param → [[SimBuff, ModifierDef], ...] of the active buffs, in `state.buffs` order.
var _index: Dictionary = {}
var _dirty := true
## Reused contexts, one per nesting depth (a block may fire another hook).
var _contexts: Array[BuffContext] = []
var _depth := 0


func setup(p_sim: VolleySim, p_catalog: BuffCatalog) -> void:
	sim = p_sim
	catalog = p_catalog
	catalog.ensure_built()
	_dirty = true


## The index is stale: buffs came or went, a snapshot was loaded, a def was edited.
func mark_dirty() -> void:
	_dirty = true


# --- numbers -----------------------------------------------------------------------------

## `name` for `target` = preset value ⊕ modifiers of the active buffs (see `ModifierDef`).
func param(name: String, target: RefCounted = null) -> float:
	var base := sim.base_param(name)
	if sim.state.buffs.is_empty():
		return base
	if _dirty:
		_rebuild_index()
	var mods: Array = _index.get(name, [])
	if mods.is_empty():
		return base
	var value := base
	var mul := 1.0
	var add := 0.0
	var lo := -INF
	var hi := INF
	var touched := false
	for entry: Array in mods:
		var buff: SimBuff = entry[0]
		var mod: ModifierDef = entry[1]
		if not _applies(buff, mod, target):
			continue
		touched = true
		var k := _ramp(buff, mod)
		var mod_value := mod.value
		if not mod.value_key.is_empty():
			mod_value = _level_value(buff, mod.value_key, mod_value)
		match mod.op:
			ModifierDef.Op.SET:
				value = base + (mod_value - base) * k
			ModifierDef.Op.MUL:
				mul *= 1.0 + (mod_value - 1.0) * k
			ModifierDef.Op.ADD:
				add += mod_value * k
			ModifierDef.Op.AT_LEAST:
				lo = maxf(lo, mod_value)
			ModifierDef.Op.AT_MOST:
				hi = minf(hi, mod_value)
	if not touched:
		return base
	return catalog.clamp_param(name, clampf(value * mul + add, lo, hi))


func _rebuild_index() -> void:
	_index.clear()
	for buff in sim.state.buffs:
		var def := catalog.buff(buff.def)
		if def == null:
			continue
		for mod in def.modifiers:
			if mod == null:
				continue
			if not _index.has(mod.param):
				_index[mod.param] = []
			(_index[mod.param] as Array).append([buff, mod])
	_dirty = false


func _applies(buff: SimBuff, mod: ModifierDef, target: RefCounted) -> bool:
	match mod.to:
		ModifierDef.To.ALL:
			return true
		ModifierDef.To.BALL:
			return target is SimBall
		ModifierDef.To.NET:
			return target is SimNet
		ModifierDef.To.TARGET:
			match buff.target_kind:
				SimBuff.Target.GLOBAL:
					return true
				SimBuff.Target.PLAYER:
					return target is SimPlayer and _player(buff.target) == target
				SimBuff.Target.TEAM:
					return target is SimPlayer and (target as SimPlayer).team == buff.target
				SimBuff.Target.BALL:
					return target is SimBall
		ModifierDef.To.TARGET_TEAM, ModifierDef.To.OPPONENTS:
			if not target is SimPlayer:
				return false
			var team := _team_of(buff)
			if team < 0:
				return mod.to == ModifierDef.To.TARGET_TEAM
			var same := (target as SimPlayer).team == team
			return same if mod.to == ModifierDef.To.TARGET_TEAM else not same
	return false


## How much of `mod.value` applies now: 0..1 fading in over `ramp_in_time` after the grant, out
## over `ramp_out_time` before the end, growing with touches (`touch_steps`); × −1..1 with a wave.
func _ramp(buff: SimBuff, mod: ModifierDef) -> float:
	var k := 1.0
	if mod.ramp_in_time > 0.0:
		k = minf(k, float(buff.age + 1) / (mod.ramp_in_time * VolleySim.TICK_RATE))
	if mod.ramp_out_time > 0.0 and buff.left >= 0:
		k = minf(k, float(buff.left) / (mod.ramp_out_time * VolleySim.TICK_RATE))
	if mod.touch_steps > 0:
		k = minf(k, float(sim.state.touch_serial - buff.touch0) / float(mod.touch_steps))
	k = clampf(k, 0.0, 1.0)
	if mod.wave_period_time > 0.0:
		k *= _wave(buff.age, maxi(4, ticks(mod.wave_period_time)))
	return k


## Triangle wave −1..1 starting at 0 and rising (ticks, whole-number period).
static func _wave(age: int, period: int) -> float:
	var p := float(age % period) / float(period)
	if p < 0.25:
		return 4.0 * p
	if p < 0.75:
		return 2.0 - 4.0 * p
	return 4.0 * p - 4.0


func _player(index: int) -> SimPlayer:
	var players := sim.state.players
	return players[index] if index >= 0 and index < players.size() else null


func _team_of(buff: SimBuff) -> int:
	match buff.target_kind:
		SimBuff.Target.PLAYER:
			var player := _player(buff.target)
			return player.team if player != null else -1
		SimBuff.Target.TEAM:
			return buff.target
	return -1


# --- buffs -------------------------------------------------------------------------------

## Starts buff `def_id` on a target (`SimBuff.Target` + index) or refreshes the running one
## (`BuffDef.stack`). `level` = event level of a picked event (0 = none), set before GRANT runs.
## Returns the buff, null for an unknown id.
func grant(def_id: int, kind: int, target: int, source: int = -1, level: int = 0) -> SimBuff:
	var def := catalog.buff(def_id)
	if def == null:
		push_error("BuffSystem: unknown buff %d" % def_id)
		return null
	var same := find_buff(def_id, kind, target)
	if same != null and def.stack != BuffDef.Stack.STACK:
		if def.stack == BuffDef.Stack.REFRESH:
			same.left = ticks(def.duration_time)
		return same
	var buff := SimBuff.create(next_uid(), def_id, kind, target, source, ticks(def.duration_time))
	buff.level = level
	buff.touch0 = sim.state.touch_serial
	sim.state.buffs.append(buff)
	_dirty = true
	fire_buff(Hook.GRANT, buff)
	return buff


## Ends the buff with `uid` now (EXPIRE runs, its world objects go).
func expire(uid: int) -> void:
	for buff in sim.state.buffs:
		if buff.uid == uid:
			end_buff(buff)
			return


func end_buff(buff: SimBuff) -> void:
	var index := sim.state.buffs.find(buff)
	if index < 0:
		return
	fire_buff(Hook.EXPIRE, buff)
	sim.state.buffs.remove_at(sim.state.buffs.find(buff))
	_dirty = true
	for hazard in sim.state.hazards.duplicate():
		if hazard.source == buff.uid:
			despawn(hazard)


func find_buff(def_id: int, kind: int, target: int) -> SimBuff:
	for buff in sim.state.buffs:
		if buff.def == def_id and buff.target_kind == kind and buff.target == target:
			return buff
	return null


## The active buff with `uid`, null = none (ended or never).
func buff_by_uid(uid: int) -> SimBuff:
	if uid < 0:
		return null
	for buff in sim.state.buffs:
		if buff.uid == uid:
			return buff
	return null


## Number `key` of the event level of the buff with `uid` (`BuffDef.levels`); `fallback` when
## the buff is gone, has no level or its level has no such key. Blocks reach it through
## `BuffEffect.num` / `ModifierDef.value_key`.
func level_value(uid: int, key: String, fallback: float) -> float:
	var buff := buff_by_uid(uid)
	return _level_value(buff, key, fallback) if buff != null else fallback


func _level_value(buff: SimBuff, key: String, fallback: float) -> float:
	if buff.level <= 0:
		return fallback
	var def := catalog.buff(buff.def)
	return def.level_value(buff.level, key, fallback) if def != null else fallback


## Once per tick after the phase: TICK hooks, ages and timers; ended buffs run EXPIRE.
func tick_buffs() -> void:
	var buffs := sim.state.buffs
	if buffs.is_empty():
		return
	var ended: Array[SimBuff] = []
	for k in buffs.size(): # buffs granted inside a hook tick from the next tick
		var buff := buffs[k]
		fire_buff(Hook.TICK, buff)
		buff.age += 1
		if buff.left > 0:
			buff.left -= 1
		if buff.left == 0:
			ended.append(buff)
	for buff in ended:
		end_buff(buff)


## Once per tick, last: the directors (`BuffCatalog.systems`) in catalog order.
func tick_systems() -> void:
	for system in catalog.systems:
		if system != null:
			system.tick(self)


## Runs the blocks of `buff`'s `hook`. Returns true when a block set `handled`.
func fire_buff(hook: int, buff: SimBuff, player: int = -1, ball: SimBall = null) -> bool:
	var effects := catalog.buff_effects(buff.def, hook)
	if effects.is_empty():
		return false
	var ctx := _push()
	ctx.buff = buff
	ctx.owner = buff.target if buff.target_kind == SimBuff.Target.PLAYER else -1
	ctx.player = player
	ctx.ball = ball
	for effect in effects:
		effect.run(self, ctx)
	var handled := ctx.handled
	_pop()
	return handled


func _push() -> BuffContext:
	if _depth >= _contexts.size():
		_contexts.append(BuffContext.new())
	var ctx := _contexts[_depth]
	_depth += 1
	ctx.clear()
	return ctx


func _pop() -> void:
	_depth -= 1


## «Действие» of player `i` (edge-detected, rally running, player in play): the pickup in the
## slot, or the catalog's empty-slot action (self-destruct) when the rules allow it.
func on_action(i: int) -> void:
	var player := sim.state.players[i]
	var def_id := player.slot
	if def_id >= 0:
		player.slot = -1
	elif catalog.empty_action != null and sim.param_b("self_destruct_enabled"):
		def_id = catalog.empty_action.id
	else:
		return
	activate(def_id, i)


## Starts pickup / action `def_id` for player `i` as if it was used from the slot (GRANT, ACTIVATE).
func activate(def_id: int, i: int) -> SimBuff:
	var buff := grant(def_id, SimBuff.Target.PLAYER, i, i)
	if buff != null:
		fire_buff(Hook.ACTIVATE, buff, i)
	return buff


## Rally lost (point phase starts): RALLY_END hooks; rally-scoped buffs end.
func on_rally_end() -> void:
	var ended: Array[SimBuff] = []
	var buffs := sim.state.buffs
	for k in buffs.size():
		fire_buff(Hook.RALLY_END, buffs[k])
		var def := catalog.buff(buffs[k].def)
		if def != null and def.rally_scoped:
			ended.append(buffs[k])
	for buff in ended:
		end_buff(buff)
	for system in catalog.systems:
		system.on_rally_end(self)


## The match was just set up: each player's character passive starts (for the whole match), the
## directors start their timers.
func on_match_start() -> void:
	var characters: Array = sim.cfg.get("characters", [])
	if not sim.param_b("passives_enabled"):
		characters = []
	for i in mini(characters.size(), sim.state.players.size()):
		var passive: BuffDef = catalog.character_passives.get(int(characters[i]))
		if passive != null:
			grant(passive.id, SimBuff.Target.PLAYER, i)
	for system in catalog.systems:
		if system != null:
			system.on_match_start(self)


## Start of every tick: the court follows its numbers (a buff may raise or drop the nets, move
## the outer walls).
func update_geometry() -> void:
	for net in sim.state.nets:
		net.top = sim.param("net_height", net)
		net.half_w = sim.param("net_half_width", net)
	var zones := sim.state.zones
	var half_width := sim.param("half_width")
	zones[0].x_min = -half_width
	zones[zones.size() - 1].x_max = half_width


## New serve (players lined up): SERVE hooks.
func on_serve() -> void:
	var buffs := sim.state.buffs
	for k in buffs.size():
		fire_buff(Hook.SERVE, buffs[k])
	for system in catalog.systems:
		system.on_serve(self)


# --- world verbs (the only way blocks change the world) -------------------------------------

## Adds speed to a body (`SimPlayer` or `SimBall`); a blob lets go of its wall.
func apply_impulse(body: RefCounted, vx: float, vy: float) -> void:
	if body is SimPlayer:
		var player := body as SimPlayer
		player.vx += vx
		player.vy += vy
		player.cling = 0
		player.jump_hold = 0
		player.peak_hold = 0
	elif body is SimBall:
		var ball := body as SimBall
		ball.vx += vx
		ball.vy += vy


## Blast at (x, y): the ball (unless frozen) and the blobs in play within `radius` get speed away
## from the centre: `ball_push` / `player_push` (× the blob's `knockback_mult`) at the centre,
## `edge_share` of it at the edge. `by_player` is never pushed; with `counts_as_touch` a ball in
## the blast counts as its touch. `zone` >= 0 = only bodies inside that team's zone are hit;
## `ball_replace` = the ball's old speed is dropped (it flies off along the blast, however fast
## it was coming).
func explode(x: float, y: float, radius: float, ball_push: float, player_push: float, edge_share: float, by_player: int, counts_as_touch: bool, zone: int = -1, ball_replace: bool = false) -> void:
	var state := sim.state
	for ball in state.balls:
		if ball.frozen or (zone >= 0 and sim.zone_of(ball.x) != zone):
			continue
		var blast := _blast(ball.x - x, ball.y - y, radius, edge_share)
		if blast.is_empty():
			continue
		ball.stick = 0
		ball.stick_player = -1
		var speed: float = ball_push * float(blast[2])
		if ball_replace:
			ball.vx = 0.0
			ball.vy = 0.0
		apply_impulse(ball, float(blast[0]) * speed, float(blast[1]) * speed)
		PlayPhase.impact(ball, blast[0], blast[1], speed)
		if counts_as_touch and by_player >= 0:
			touch_ball(ball, by_player)
	for i in state.players.size():
		var player := state.players[i]
		if i == by_player or player.out or (zone >= 0 and sim.zone_of(player.x) != zone):
			continue
		var blast := _blast(player.x - x, player.y - y, radius, edge_share)
		if blast.is_empty():
			continue
		var speed: float = player_push * float(blast[2]) * sim.param("knockback_mult", player)
		apply_impulse(player, float(blast[0]) * speed, float(blast[1]) * speed)


## New world object of kind `def_id` at (x, y), belonging to player `owner` (-1 = nobody) and to
## the buff with uid `source` (-1 = a system; it goes when that buff ends). SPAWN runs. Null for
## an unknown id.
func spawn_hazard(def_id: int, x: float, y: float, owner: int, source: int) -> SimHazard:
	var def := catalog.hazard(def_id)
	if def == null:
		push_error("BuffSystem: unknown world object %d" % def_id)
		return null
	var hazard := SimHazard.new()
	hazard.uid = next_uid()
	hazard.def = def_id
	hazard.x = x
	hazard.y = y
	hazard.w = def.w
	hazard.h = def.h
	hazard.left = ticks(def.life_time)
	hazard.owner = owner
	hazard.source = source
	sim.state.hazards.append(hazard)
	fire_hazard(Hook.SPAWN, hazard)
	return hazard


## Removes a world object now (DESPAWN runs first). Safe inside its own hooks.
func despawn(hazard: SimHazard) -> void:
	var index := sim.state.hazards.find(hazard)
	if index < 0:
		return
	fire_hazard(Hook.DESPAWN, hazard)
	sim.state.hazards.remove_at(sim.state.hazards.find(hazard))


## Puts pickup `def_id` into player `i`'s slot. A full slot keeps its pickup unless the rules say
## `pickup_replace_full_slot`; a player who is out gets nothing. Returns true when it went in.
func give_to_slot(i: int, def_id: int) -> bool:
	var player := _player(i)
	if player == null or player.out or catalog.buff(def_id) == null:
		return false
	if player.slot >= 0 and not sim.param_b("pickup_replace_full_slot"):
		return false
	player.slot = def_id
	return true


## Player `i` touched `ball` (a blast, a kick): last toucher, touch cooldown and FX, the team's
## touch count. Returns true when one touch too many ended the rally.
func touch_ball(ball: SimBall, i: int) -> bool:
	ball.last_toucher = i
	ball.cooldown = sim.param_i("touch_cooldown_ticks", ball)
	sim.state.touch_serial += 1
	sim.state.touch_player = i
	return sim.register_touch(i)


## Moves a body (`SimPlayer` or `SimBall`) to (x, y) at once, speed kept; its `warp` counter
## tells views to show the jump as it is (no interpolation, no glide).
func teleport(body: RefCounted, x: float, y: float) -> void:
	if body is SimPlayer:
		var player := body as SimPlayer
		player.x = x
		player.y = y
		player.warp += 1
	elif body is SimBall:
		var ball := body as SimBall
		ball.x = x
		ball.y = y
		ball.stick = 0
		ball.stick_player = -1
		ball.warp += 1


## Blob `i` touched `ball` (PlayPhase): CONTACT of the buffs on that player. True = a buff took
## over the hit (the leg kicked it): no stick and no usual hit.
func contact(i: int, ball: SimBall) -> bool:
	if sim.state.buffs.is_empty():
		return false
	var handled := false
	for buff in sim.state.buffs.duplicate(): # a block may end its buff
		if buff.target_kind == SimBuff.Target.PLAYER and buff.target == i and sim.state.buffs.has(buff):
			handled = fire_buff(Hook.CONTACT, buff, i, ball) or handled
	return handled


## -1 / 1: from player `i` toward the middle of the court (the net side of an edge zone).
func toward_middle(i: int) -> float:
	var player := _player(i)
	if player == null:
		return 1.0
	var zone := sim.state.zones[player.team]
	return 1.0 if zone.x_min + zone.x_max < 0.0 else -1.0


func hazard_by_uid(uid: int) -> SimHazard:
	for hazard in sim.state.hazards:
		if hazard.uid == uid:
			return hazard
	return null


## Player `i` is out until the next serve: stops, lets go of the ball and the wall.
func knock_out(i: int) -> void:
	var player := sim.state.players[i]
	player.out = true
	player.vx = 0.0
	player.vy = 0.0
	player.cling = 0
	for ball in sim.state.balls:
		if ball.stick > 0 and ball.stick_player == i:
			ball.stick = 0
			ball.stick_player = -1


## [nx, ny, share] of a blast at offset (dx, dy) from its centre; [] outside `radius`.
static func _blast(dx: float, dy: float, radius: float, edge_share: float) -> Array:
	var d := sqrt(dx * dx + dy * dy)
	if d >= radius:
		return []
	if d < 0.001:
		return [0.0, 1.0, 1.0]
	return [dx / d, dy / d, 1.0 - (1.0 - edge_share) * d / radius]


# --- world objects -----------------------------------------------------------------------

## Once per tick after the players moved: each object moves (`motion`), runs HAZARD_TICK, then
## meets blobs in play (PLAYER_OVERLAP) and the arena edges (BOUNDS). Objects that ignore
## overlaps (`cooldown`) count it down.
func tick_hazards() -> void:
	var hazards := sim.state.hazards
	if hazards.is_empty():
		return
	for hazard in hazards.duplicate(): # hooks may spawn or remove objects
		if not hazards.has(hazard):
			continue
		var def := catalog.hazard(hazard.def)
		if def == null:
			continue
		if def.motion != null:
			def.motion.step(self, hazard)
		fire_hazard(Hook.HAZARD_TICK, hazard)
		if hazard.cooldown > 0:
			hazard.cooldown -= 1
			continue
		if def.hits_players:
			var players := sim.state.players
			for i in players.size():
				if not hazards.has(hazard):
					break
				var player := players[i]
				if not player.out and _overlaps(def, hazard, player.x, player.y, sim.param("blob_radius", player)):
					fire_hazard(Hook.PLAYER_OVERLAP, hazard, i)
		if def.hits_bounds and hazards.has(hazard) and _out_of_bounds(def, hazard):
			fire_hazard(Hook.BOUNDS, hazard)


## Every ball substep (PlayPhase): objects with `hits_ball` the ball overlaps run BALL_OVERLAP
## (`ctx.ball`; `ctx.player` = the ball's last toucher, -1 = nobody yet).
func ball_overlaps(ball: SimBall) -> void:
	var hazards := sim.state.hazards
	if hazards.is_empty():
		return
	var radius := sim.param("ball_radius", ball)
	for hazard in hazards.duplicate():
		if hazard.cooldown > 0 or not hazards.has(hazard):
			continue
		var def := catalog.hazard(hazard.def)
		if def != null and def.hits_ball and _overlaps(def, hazard, ball.x, ball.y, radius):
			fire_hazard(Hook.BALL_OVERLAP, hazard, ball.last_toucher, ball)


## Once per tick after the buffs: lifetimes run down; an object whose time is up goes (DESPAWN).
func age_hazards() -> void:
	var hazards := sim.state.hazards
	if hazards.is_empty():
		return
	var ended: Array[SimHazard] = []
	for hazard in hazards:
		if hazard.left > 0:
			hazard.left -= 1
			if hazard.left == 0:
				ended.append(hazard)
	for hazard in ended:
		despawn(hazard)


## Runs the blocks of world object `hazard`'s `hook`. Returns true when a block set `handled`.
func fire_hazard(hook: int, hazard: SimHazard, player: int = -1, ball: SimBall = null) -> bool:
	var effects := catalog.hazard_effects(hazard.def, hook)
	if effects.is_empty():
		return false
	var ctx := _push()
	ctx.hazard = hazard
	ctx.owner = hazard.owner
	ctx.player = player
	ctx.ball = ball
	for effect in effects:
		effect.run(self, ctx)
	var handled := ctx.handled
	_pop()
	return handled


func count_hazards(def_id: int) -> int:
	var count := 0
	for hazard in sim.state.hazards:
		if hazard.def == def_id:
			count += 1
	return count


## A circle of `radius` at (x, y) overlaps the object (circle: radius `w`; rect: half sizes `w`, `h`).
static func _overlaps(def: HazardDef, hazard: SimHazard, x: float, y: float, radius: float) -> bool:
	var dx := x - hazard.x
	var dy := y - hazard.y
	if def.shape == HazardDef.Shape.RECT:
		dx -= clampf(dx, -hazard.w, hazard.w)
		dy -= clampf(dy, -hazard.h, hazard.h)
		return dx * dx + dy * dy < radius * radius
	var reach := hazard.w + radius
	return dx * dx + dy * dy < reach * reach


func _out_of_bounds(def: HazardDef, hazard: SimHazard) -> bool:
	var half_h := hazard.h if def.shape == HazardDef.Shape.RECT else hazard.w
	var half_width := sim.param("half_width")
	return hazard.y - half_h <= 0.0 or hazard.y + half_h >= sim.param("ceiling") 		or absf(hazard.x) + hazard.w >= half_width


# --- helpers -----------------------------------------------------------------------------

func next_uid() -> int:
	var uid := sim.state.next_uid
	sim.state.next_uid += 1
	return uid


## Seconds → whole ticks; negative stays -1 (forever).
func ticks(seconds: float) -> int:
	if seconds < 0.0:
		return -1
	return roundi(seconds * VolleySim.TICK_RATE)


## 0..n-1 from the state's xorshift (the only randomness blocks may use).
func rng(n: int) -> int:
	if n <= 1:
		return 0
	return sim.next_random() % n


## Random float in [lo, hi) from `rng`.
func rng_between(lo: float, hi: float) -> float:
	return lo + (hi - lo) * float(rng(1_000_000)) / 1_000_000.0


## Random whole ticks between two time knobs (seconds, `sim.param`).
func rng_ticks(min_name: String, max_name: String) -> int:
	var lo := ticks(sim.param(min_name))
	var hi := maxi(lo, ticks(sim.param(max_name)))
	return lo + rng(hi - lo + 1)


## A buff id of `kind` drawn from its deck by `BuffDef.weight` (catalog order), never `exclude`
## (unless it is the only one); -1 = empty deck.
func draw(kind: BuffDef.Kind, exclude: int = -1) -> int:
	var deck := catalog.deck(kind)
	if deck.size() > 1 and exclude >= 0:
		deck = deck.filter(func(def: BuffDef) -> bool: return def.id != exclude)
	if deck.is_empty():
		return -1
	var total := 0.0
	for def in deck:
		total += def.weight
	var roll := float(rng(1_000_000)) / 1_000_000.0 * total
	for def in deck:
		roll -= def.weight
		if roll < 0.0:
			return def.id
	return deck.back().id


## Starts world event `def_id` for everyone (GRANT, ACTIVATE).
func start_event(def_id: int) -> SimBuff:
	var buff := grant(def_id, SimBuff.Target.GLOBAL, -1)
	if buff != null:
		fire_buff(Hook.ACTIVATE, buff)
	return buff


## The theme of this rally (a global THEME buff), null = none.
func active_theme() -> SimBuff:
	for buff in sim.state.buffs:
		if buff.target_kind == SimBuff.Target.GLOBAL:
			var def := catalog.buff(buff.def)
			if def != null and def.kind == BuffDef.Kind.THEME:
				return buff
	return null


## The running world event (a global ENV buff), null = none.
func active_event() -> SimBuff:
	for buff in sim.state.buffs:
		if buff.target_kind == SimBuff.Target.GLOBAL:
			var def := catalog.buff(buff.def)
			if def != null and def.kind == BuffDef.Kind.ENV:
				return buff
	return null
