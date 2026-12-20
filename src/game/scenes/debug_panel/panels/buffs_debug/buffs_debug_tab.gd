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
## - Editor (in the menu too): any buff or world object of the catalog in a `ResourceInspector`;
##   edits go into the loaded defs at once (the running offline battle uses them: modifiers right
##   away, new behaviour from the next activation). «Сохранить» / «Откатить» / «Клонировать» /
##   «Удалить» (clones only) through `BuffCatalogSaver`; unsaved defs carry «●»; an online battle
##   with unsaved edits gets a red note and a WARN (the opponent plays the saved ones).
## Edits `SimState` and `sim.cfg` between ticks, like the «Способности» tab.

@export var status_label: Label
@export var pickups_label: Label
@export var env_label: Label
@export var live_box: Container
@export var who_picker: OptionButton
@export var actions_box: Container
## Off = every buff rule off and the court cleared, in this and every next battle (kept in the tab memory).
@export var all_toggle: CheckButton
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
@export_group("Editor")
## The game's buffs (the same loaded Resource the battle uses).
@export var catalog: BuffCatalog
@export var block_types: BuffBlockTypes
@export var editor_pick: OptionButton
@export var save_button: Button
@export var revert_button: Button
@export var clone_button: Button
@export var delete_button: Button
@export var editor_status: Label
@export var unsaved_warning: Label
@export var inspector: ResourceInspector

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
var _saver: BuffCatalogSaver
## Defs of the editor's list, in list order.
var _editor_items: Array[Resource] = []

## Rules the «Все бафы» switch turns on and off together. The event timer (`env_enabled`) only
## goes off with them: it is off by default (the pick after a goal replaces it), its own switch
## turns it on.
const ALL_BUFF_RULES: Array[String] = ["self_destruct_enabled", "pickups_enabled", "themes_enabled", "event_pick_enabled"]


func attach(_target: Node, memory: Dictionary) -> void:
	_memory = memory
	_listener.add(who_picker.item_selected, func(index: int) -> void: _memory["who"] = index)
	_listener.add(all_toggle.toggled, _set_all)
	_listener.add(pickups_toggle.toggled, _set_pickups)
	_listener.add(pickup_now_button.pressed, _pickup_now)
	_listener.add(env_toggle.toggled, _set_env)
	_listener.add(event_now_button.pressed, _event_now)
	_listener.add(clear_button.pressed, _clear_all)
	_setup_editor()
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
	if _memory.get("all_off", false):
		_apply_all(false)
	_refresh_controls()
	_refresh_live()
	_refresh_editor()
	if _online and not _dirty().is_empty():
		log_channel.warn("buff_edits_unsaved_online", {"defs": _dirty().size()})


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
	var pick := _pick_text()
	if not pick.is_empty():
		env_label.text += "\n" + pick
	var entries: Array = []
	for i in state.players.size():
		var player := state.players[i]
		var slot := _buff_title(player.slot) if player.slot >= 0 else "пусто"
		entries.append(["%s: слот «%s»%s%s" % [_who(i), slot, " · выбыл" if player.out else "", _levels_text(i)], -1, 0])
	for buff in state.buffs:
		var level := " · ур. %d" % buff.level if buff.level > 0 else ""
		entries.append(["%s%s · %s · %s" % [_buff_title(buff.def), level, _target_text(buff), _time_text(buff.left)], 0, buff.uid])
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
		row.setup(entry[0], "×" if int(entry[1]) >= 0 else "")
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


## « · события: НЛО 2, Луна 1» = levels of the events player `i` picked this match.
func _levels_text(i: int) -> String:
	var state := _sim.state
	if i >= state.event_levels.size() or state.event_levels[i].is_empty():
		return ""
	var parts: Array[String] = []
	var flat := state.event_levels[i]
	for k in range(0, flat.size() - 1, 2):
		parts.append("%s %d" % [_buff_title(flat[k]), flat[k + 1]])
	return " · события: " + ", ".join(parts)


## Event pick in progress or off; empty while the rules have it on and nobody picks.
func _pick_text() -> String:
	var state := _sim.state
	if not _sim.param_b("event_pick_enabled"):
		return "Выбор события после гола: выкл."
	if state.pick_team < 0:
		return ""
	var offers: Array[String] = []
	for def_id in state.pick_offers:
		offers.append(_buff_title(def_id))
	var left := _sim.buffs.ticks(_sim.param("event_pick_time")) - state.phase_ticks
	return "Выбор события: %s выбирает из %s, %s" % [_who(state.pick_player), ", ".join(offers), _time_text(left)]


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
		var kind_name := _kind_name(def.kind).to_lower()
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
			BuffDef.Kind.THEME:
				row.setup("%s %s · %s" % [def.letter, def.title, kind_name], "Запустить")
				_listener.add(row.button_a.pressed, _start_theme.bind(def.id))
			BuffDef.Kind.ENV:
				row.setup("%s %s · %s" % [def.letter, def.title, kind_name], "Запустить", "С предупреждением")
				_listener.add(row.button_a.pressed, _start_event.bind(def.id))
				_listener.add(row.button_b.pressed, _warn_event.bind(def.id))


func _refresh_controls() -> void:
	var editable := _can_edit()
	online_note.visible = _online
	who_picker.disabled = not editable
	all_toggle.disabled = not editable
	all_toggle.set_pressed_no_signal(not _memory.get("all_off", false))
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


## A rally theme now (the running one ends first); it still ends with the rally.
func _start_theme(def_id: int) -> void:
	if not _can_edit():
		return
	var running := _sim.buffs.active_theme()
	if running != null:
		_sim.buffs.end_buff(running)
	_sim.buffs.start_event(def_id)
	log_channel.info("buff_debug_theme", {"def": def_id, "tick": _sim.state.tick})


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


func _set_all(on: bool) -> void:
	if not _can_edit():
		return
	_memory["all_off"] = not on
	_apply_all(on)
	_refresh_controls()


## Every buff rule on / off at once; off also clears what is on the court now.
func _apply_all(on: bool) -> void:
	if not _can_edit():
		return
	var rules := _sim.cfg["rules"] as Dictionary
	for key in ALL_BUFF_RULES:
		rules[key] = on
	if not on:
		rules["env_enabled"] = false
		_end_event()
		_clear_all()
	log_channel.info("buff_debug_all", {"on": on, "tick": _sim.state.tick})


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


# --- editor ------------------------------------------------------------------------------

func _setup_editor() -> void:
	if not _memory.has("dirty"):
		_memory["dirty"] = {}
	_saver = BuffCatalogSaver.new(catalog, log_channel)
	catalog.ensure_built()
	inspector.choices = _editor_choices
	inspector.types = block_types.of_base
	inspector.skip = PackedStringArray(["id", "icon"]) # pictures are set in the Godot inspector
	_listener.add(inspector.ev_changed, _on_def_edited)
	_listener.add(editor_pick.item_selected, func(index: int) -> void:
		_memory["edit_pick"] = index
		_show_def())
	_listener.add(save_button.pressed, _save_def)
	_listener.add(revert_button.pressed, _revert_def)
	_listener.add(clone_button.pressed, _clone_def)
	_listener.add(delete_button.pressed, _delete_def)
	_fill_editor_list()
	_show_def()


func _dirty() -> Dictionary:
	return _memory.get("dirty", {})


## Name of a `BuffDef.Kind` for the lists; one place, so a new kind never falls off the end.
static func _kind_name(kind: int) -> String:
	var names: Array[String] = ["Пассивка", "Пикап", "Событие", "Действие", "Тема розыгрыша"]
	return names[kind] if kind >= 0 and kind < names.size() else "Баф"


func _fill_editor_list() -> void:
	_editor_items.clear()
	var titles: Array[String] = []
	for def in catalog.buffs:
		if def != null:
			_editor_items.append(def)
			titles.append("%s · %s" % [_kind_name(def.kind), def.title])
	if catalog.empty_action != null and not catalog.buffs.has(catalog.empty_action):
		_editor_items.append(catalog.empty_action)
		titles.append("%s · %s" % [_kind_name(catalog.empty_action.kind), catalog.empty_action.title])
	for def in catalog.hazards:
		if def != null:
			_editor_items.append(def)
			titles.append("Объект · %s" % def.title)
	editor_pick.clear()
	for k in titles.size():
		editor_pick.add_item(("• " if _dirty().has(_editor_items[k]) else "") + titles[k])
	editor_pick.select(clampi(int(_memory.get("edit_pick", 0)), 0, maxi(0, titles.size() - 1)))


func _picked_def() -> Resource:
	var index := editor_pick.selected
	return _editor_items[index] if index >= 0 and index < _editor_items.size() else null


func _show_def() -> void:
	inspector.inspect(_picked_def())
	_refresh_editor()


## A field of a block holding another buff or world object picks it from the catalog.
func _editor_choices(base_class: String) -> Array:
	var out: Array = []
	if base_class == "HazardDef":
		for def in catalog.hazards:
			if def != null:
				out.append([def.title, def])
	elif base_class == "BuffDef":
		for def in catalog.buffs:
			if def != null:
				out.append([def.title, def])
	return out


func _on_def_edited(_resource: Resource, key: String) -> void:
	var def := _picked_def()
	if def == null:
		return
	_dirty()[def] = true
	catalog.rebuild()
	if _sim != null:
		_sim.buffs.mark_dirty()
	log_channel.debug("buff_def_edit", {"path": def.resource_path, "key": key})
	editor_pick.set_item_text(editor_pick.selected, "• " + editor_pick.get_item_text(editor_pick.selected).trim_prefix("• "))
	_refresh_editor()


func _refresh_editor() -> void:
	var def := _picked_def()
	var editable := not _online
	var can_save := BuffCatalogSaver.can_save()
	inspector.set_editable(editable)
	save_button.disabled = not editable or not can_save or def == null
	revert_button.disabled = not editable or def == null or def.resource_path.is_empty()
	clone_button.disabled = not editable or not def is BuffDef
	delete_button.disabled = not editable or not def is BuffDef or not BuffCatalogSaver.is_clone(def)
	var lines: Array[String] = []
	if def != null:
		lines.append("%s · %s" % [def.resource_path if not def.resource_path.is_empty() else "в памяти",
			"есть несохранённые правки" if _dirty().has(def) else "совпадает с файлом"])
	if not can_save:
		lines.append("Сохранение — только при запуске из редактора.")
	editor_status.text = "\n".join(lines)
	unsaved_warning.visible = _online and not _dirty().is_empty()


func _save_def() -> void:
	var def := _picked_def()
	if def == null or _saver.save(def) != OK:
		return
	_dirty().erase(def)
	_fill_editor_list()
	_refresh_editor()


func _revert_def() -> void:
	var def := _picked_def()
	if def == null:
		return
	_saver.revert(def)
	if _sim != null:
		_sim.buffs.mark_dirty()
	_dirty().erase(def)
	_fill_editor_list()
	_show_def()


func _clone_def() -> void:
	var def := _picked_def() as BuffDef
	if def == null:
		return
	var copy := _saver.clone(def)
	_fill_editor_list()
	_memory["edit_pick"] = _editor_items.find(copy)
	editor_pick.select(int(_memory["edit_pick"]))
	_build_actions()
	_refresh_controls()
	_show_def()


func _delete_def() -> void:
	var def := _picked_def() as BuffDef
	if def == null or not BuffCatalogSaver.is_clone(def):
		return
	_saver.delete_clone(def)
	_dirty().erase(def)
	_memory["edit_pick"] = 0
	_fill_editor_list()
	_build_actions()
	_refresh_controls()
	_show_def()
