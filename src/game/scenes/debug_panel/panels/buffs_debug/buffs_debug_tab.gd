class_name BuffsDebugTab
extends DebugTab

## «Бафы» tab (always open): what the buffs are doing in the running battle, and buttons to
## make them happen.
## - Live (10× a second, online too): each player's slot and state, active buffs with time left
##   (✕ ends one), world objects (✕ removes one), the pickup spawner's timer.
## - Actions (offline battles only: online they would desync the match): per catalog buff «В слот»
##   / «Сейчас» (pickups), «Выдать» (passives), «Запустить» / «С предупреждением» (events) for the
##   player picked in «Кому»; pickups and world events on / off, «Пикап сейчас», «Событие сейчас»,
##   «Убрать всё».
## Edits `SimState` and `sim.cfg` between ticks, like the «Способности» tab.

@export var status_label: Label
@export var pickups_label: Label
@export var env_label: Label
@export var live_box: Container
@export var who_picker: OptionButton
@export var actions_box: Container
@export var pickups_toggle: CheckButton
@export var pickup_now_button: Button
@export var env_toggle: CheckButton
@export var event_now_button: Button
@export var clear_button: Button
@export var online_note: Label
## Line template (`BuffsDebugRow`) for live entries and catalog buffs.
@export var row_template: PackedScene
## Seconds between live refreshes.
@export var refresh_time: float = 0.1

var _listener := EventListener.new()
var _memory: Dictionary = {}
var _battle: Node
var _sim: VolleySim
var _catalog: BuffCatalog
var _online: bool = false
var _names: Array[String] = []
var _live_rows: Array[BuffsDebugRow] = []
## What the ✕ of each live row removes: [kind, uid] (kind 0 = buff, 1 = object, -1 = none).
var _live_targets: Array = []
var _action_rows: Array[BuffsDebugRow] = []
var _refresh_left: float = 0.0


func attach(_target: Node, memory: Dictionary) -> void:
	_memory = memory
	_listener.add(who_picker.item_selected, func(index: int) -> void: _memory["who"] = index)
	_listener.add(pickups_toggle.toggled, _set_pickups)
	_listener.add(pickup_now_button.pressed, _pickup_now)
	_listener.add(env_toggle.toggled, _set_env)
	_listener.add(event_now_button.pressed, _event_now)
	_listener.add(clear_button.pressed, _clear_all)
	on_target_changed(null)


func detach() -> void:
	_listener.deinit()


func on_target_changed(target: Node) -> void:
	_battle = target
	_sim = target.get("_sim") as VolleySim if target != null else null
	_catalog = target.get("buff_catalog") as BuffCatalog if target != null else null
	if _sim == null or _catalog == null:
		_sim = null
		_catalog = null
	var session := target.get("_session") as MatchSession if target != null else null
	_online = session != null and session.is_online()
	_fill_names()
	_build_actions()
	_refresh_controls()
	_refresh_live()


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	_refresh_left -= delta
	if _refresh_left > 0.0:
		return
	_refresh_left = refresh_time
	_refresh_live()


# --- live --------------------------------------------------------------------------------

func _refresh_live() -> void:
	if _sim == null:
		status_label.text = "Нет боя: состояние появится в бою."
		pickups_label.text = ""
		env_label.text = ""
		_show_live_rows([])
		return
	var state := _sim.state
	status_label.text = "тик %d · %s%s" % [state.tick, String(VolleySim.Phase.keys()[state.phase]).to_lower(),
		" · онлайн (только просмотр)" if _online else ""]
	pickups_label.text = _pickups_text()
	env_label.text = _env_text()
	var entries: Array = []
	for i in state.players.size():
		var player := state.players[i]
		var slot := _buff_title(player.slot) if player.slot >= 0 else "пусто"
		entries.append(["%s: слот «%s»%s" % [_who(i), slot, " · выбыл" if player.out else ""], -1, 0])
	for buff in state.buffs:
		entries.append(["%s · %s · %s" % [_buff_title(buff.def), _target_text(buff), _time_text(buff.left)], 0, buff.uid])
	for hazard in state.hazards:
		var def := _catalog.hazard(hazard.def)
		var carried := _catalog.buff(hazard.a)
		var title := (def.title if def != null else str(hazard.def)) + (" «%s»" % carried.title if carried != null else "")
		entries.append(["%s · x %.1f y %.1f · %s" % [title, hazard.x, hazard.y, _time_text(hazard.left)], 1, hazard.uid])
	_show_live_rows(entries)


## entries: [text, kind (-1 none, 0 buff, 1 object), uid]; rows are pooled.
func _show_live_rows(entries: Array) -> void:
	while _live_rows.size() < entries.size():
		var row := row_template.instantiate() as BuffsDebugRow
		live_box.add_child(row)
		var index := _live_rows.size()
		_listener.add(row.button_a.pressed, _on_live_remove.bind(index))
		_live_rows.append(row)
		_live_targets.append([-1, 0])
	for k in _live_rows.size():
		var row := _live_rows[k]
		row.visible = k < entries.size()
		if not row.visible:
			continue
		var entry: Array = entries[k]
		row.setup(entry[0], "✕" if int(entry[1]) >= 0 else "")
		row.button_a.disabled = _online
		_live_targets[k] = [entry[1], entry[2]]


func _on_live_remove(index: int) -> void:
	if not _can_edit():
		return
	var kind := int(_live_targets[index][0])
	var uid := int(_live_targets[index][1])
	if kind == 0:
		_sim.buffs.expire(uid)
	elif kind == 1:
		for hazard in _sim.state.hazards:
			if hazard.uid == uid:
				_sim.buffs.despawn(hazard)
				break
	log_channel.info("buff_debug_remove", {"kind": kind, "uid": uid, "tick": _sim.state.tick})
	_refresh_live()


func _pickups_text() -> String:
	if not _sim.param_b("pickups_enabled"):
		return "Пикапы на корте: выкл."
	var on_court := 0
	for system in _catalog.systems:
		if system is PickupSpawner and (system as PickupSpawner).pickup != null:
			on_court = _sim.buffs.count_hazards((system as PickupSpawner).pickup.id)
	return "Пикапы: следующий через %s · на корте %d / %d" % [
		_time_text(_sim.state.pickup_ticks), on_court, _sim.param_i("pickups_max")]


func _env_text() -> String:
	var state := _sim.state
	if not _sim.param_b("env_enabled"):
		return "События: выкл."
	if state.env_def >= 0:
		return "События: предупреждение «%s», %s" % [_buff_title(state.env_def), _time_text(state.env_warn)]
	var event := _sim.buffs.active_event()
	if event != null:
		return "События: идёт «%s»" % _buff_title(event.def)
	return "События: следующее через %s" % _time_text(state.env_ticks)


func _buff_title(def_id: int) -> String:
	var def := _catalog.buff(def_id)
	return def.title if def != null else "#%d" % def_id


func _target_text(buff: SimBuff) -> String:
	match buff.target_kind:
		SimBuff.Target.PLAYER:
			return _who(buff.target)
		SimBuff.Target.TEAM:
			return "команда %d" % (buff.target + 1)
		SimBuff.Target.BALL:
			return "мяч"
	return "все"


func _who(i: int) -> String:
	var display := _names[i] if i < _names.size() else ""
	return "P%d%s" % [i + 1, " (%s)" % display if not display.is_empty() else ""]


static func _time_text(ticks: int) -> String:
	if ticks < 0:
		return "∞"
	return "%.1f с" % (float(ticks) / float(VolleySim.TICK_RATE))


# --- actions -----------------------------------------------------------------------------

func _fill_names() -> void:
	_names.clear()
	who_picker.clear()
	if _sim == null:
		return
	var setup := _battle.get("_setup") as MatchSetup
	var slots := setup.slots() if setup != null else []
	for i in _sim.player_count():
		_names.append(slots[i].display_name if i < slots.size() else "")
		who_picker.add_item(_who(i))
	var who := clampi(int(_memory.get("who", 0)), 0, maxi(0, _sim.player_count() - 1))
	who_picker.select(who)
	_memory["who"] = who


func _build_actions() -> void:
	for row in _action_rows:
		row.queue_free()
	_action_rows.clear()
	if _catalog == null:
		return
	var defs: Array[BuffDef] = _catalog.buffs.duplicate()
	if _catalog.empty_action != null and not defs.has(_catalog.empty_action):
		defs.append(_catalog.empty_action)
	for def in defs:
		if def == null:
			continue
		var row := row_template.instantiate() as BuffsDebugRow
		actions_box.add_child(row)
		_action_rows.append(row)
		var kind_name: String = ["пассивка", "пикап", "событие", "действие"][def.kind]
		match def.kind:
			BuffDef.Kind.PICKUP:
				row.setup("%s %s · %s" % [def.letter, def.title, kind_name], "В слот", "Сейчас")
				_listener.add(row.button_a.pressed, _to_slot.bind(def.id))
				_listener.add(row.button_b.pressed, _activate.bind(def.id))
			BuffDef.Kind.ACTION:
				row.setup("%s %s · %s" % [def.letter, def.title, kind_name], "Сейчас")
				_listener.add(row.button_a.pressed, _activate.bind(def.id))
			BuffDef.Kind.PASSIVE:
				row.setup("%s %s · %s" % [def.letter, def.title, kind_name], "Выдать")
				_listener.add(row.button_a.pressed, _give_passive.bind(def.id))
			BuffDef.Kind.ENV:
				row.setup("%s %s · %s" % [def.letter, def.title, kind_name], "Запустить", "С предупреждением")
				_listener.add(row.button_a.pressed, _start_event.bind(def.id))
				_listener.add(row.button_b.pressed, _warn_event.bind(def.id))


func _refresh_controls() -> void:
	var editable := _can_edit()
	online_note.visible = _online
	who_picker.disabled = not editable
	pickups_toggle.disabled = not editable
	pickup_now_button.disabled = not editable
	env_toggle.disabled = not editable
	event_now_button.disabled = not editable
	clear_button.disabled = not editable
	for row in _action_rows:
		row.button_a.disabled = not editable
		row.button_b.disabled = not editable
	if _sim != null:
		pickups_toggle.set_pressed_no_signal(_sim.param_b("pickups_enabled"))
		env_toggle.set_pressed_no_signal(_sim.param_b("env_enabled"))


func _can_edit() -> bool:
	return _sim != null and not _online


func _picked() -> int:
	return clampi(who_picker.selected, 0, maxi(0, _sim.player_count() - 1))


func _to_slot(def_id: int) -> void:
	if not _can_edit():
		return
	_sim.state.players[_picked()].slot = def_id
	log_channel.info("buff_debug_slot", {"def": def_id, "player": _picked(), "tick": _sim.state.tick})


func _activate(def_id: int) -> void:
	if not _can_edit():
		return
	_sim.buffs.activate(def_id, _picked())
	log_channel.info("buff_debug_activate", {"def": def_id, "player": _picked(), "tick": _sim.state.tick})


func _give_passive(def_id: int) -> void:
	if not _can_edit():
		return
	_sim.buffs.grant(def_id, SimBuff.Target.PLAYER, _picked(), -1)
	log_channel.info("buff_debug_grant", {"def": def_id, "player": _picked(), "tick": _sim.state.tick})


func _start_event(def_id: int) -> void:
	if not _can_edit():
		return
	_end_event()
	_sim.buffs.start_event(def_id)
	log_channel.info("buff_debug_event", {"def": def_id, "tick": _sim.state.tick})


## Through the director: the banner, then the event (the running one ends first).
func _warn_event(def_id: int) -> void:
	if not _can_edit():
		return
	_end_event()
	EnvDirector.warn(_sim.buffs, def_id)
	log_channel.info("buff_debug_event_warn", {"def": def_id, "tick": _sim.state.tick})


## The director draws the next event now (it is announced first).
func _event_now() -> void:
	if not _can_edit():
		return
	_end_event()
	_sim.state.env_ticks = 0
	log_channel.info("buff_debug_event_now", {"tick": _sim.state.tick})


func _set_env(on: bool) -> void:
	if not _can_edit():
		return
	(_sim.cfg["rules"] as Dictionary)["env_enabled"] = on
	log_channel.info("buff_debug_env", {"on": on})


## One event at a time: the running one and any announcement go.
func _end_event() -> void:
	var event := _sim.buffs.active_event()
	if event != null:
		_sim.buffs.end_buff(event)
	_sim.state.env_def = -1


func _set_pickups(on: bool) -> void:
	if not _can_edit():
		return
	(_sim.cfg["rules"] as Dictionary)["pickups_enabled"] = on
	log_channel.info("buff_debug_pickups", {"on": on})


## The spawner puts one on the court at the next rally tick (if under the limit).
func _pickup_now() -> void:
	if not _can_edit():
		return
	_sim.state.pickup_ticks = 0
	log_channel.info("buff_debug_pickup_now", {"tick": _sim.state.tick})


func _clear_all() -> void:
	if not _can_edit():
		return
	var state := _sim.state
	for buff in state.buffs.duplicate():
		_sim.buffs.end_buff(buff)
	for hazard in state.hazards.duplicate():
		_sim.buffs.despawn(hazard)
	for player in state.players:
		player.slot = -1
	log_channel.info("buff_debug_clear", {"tick": state.tick})
	_refresh_live()
