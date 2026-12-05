class_name BuffCatalog
extends Resource

## Every buff, world object and director of the game, static per build (like the sim's phase
## classes). List order = hook order = determinism: append new entries, never sort.
## `rebuild()` makes the lookup tables (derived from the lists, the same on every device); call it
## after editing the lists or a def (the debug panel does).

@export var buffs: Array[BuffDef] = []
@export var hazards: Array[HazardDef] = []
## Run every tick in this order.
@export var systems: Array[SimSystem] = []
## What «Действие» does with an empty slot (self-destruct); empty = nothing.
@export var empty_action: BuffDef
@export var limits: Array[ParamLimit] = []
## Passive of each character (`SlotSetup.character_id` → PASSIVE buff, also listed in `buffs`),
## granted for the whole match; a character without an entry has none.
@export var character_passives: Dictionary[int, BuffDef] = {}

var _buff_by_id: Dictionary = {}
var _hazard_by_id: Dictionary = {}
## (def id << 5 | hook) → Array[BuffEffect]; buffs and objects in separate tables.
var _buff_effects: Dictionary = {}
var _hazard_effects: Dictionary = {}
## param → [min, max].
var _limits: Dictionary = {}
var _built := false
const _NONE: Array[BuffEffect] = []


## Lookup tables from the lists; logs duplicate ids (they would mix two buffs up).
func rebuild() -> void:
	_buff_by_id.clear()
	_hazard_by_id.clear()
	_buff_effects.clear()
	_hazard_effects.clear()
	_limits.clear()
	var all_buffs := buffs.duplicate()
	if empty_action != null and not all_buffs.has(empty_action):
		all_buffs.append(empty_action)
	for def: BuffDef in all_buffs:
		if def == null:
			continue
		if _buff_by_id.has(def.id):
			push_error("BuffCatalog: buff id %d used twice" % def.id)
		_buff_by_id[def.id] = def
		_bind(_buff_effects, def.id, def.hooks)
	for def in hazards:
		if def == null:
			continue
		if _hazard_by_id.has(def.id):
			push_error("BuffCatalog: object id %d used twice" % def.id)
		_hazard_by_id[def.id] = def
		_bind(_hazard_effects, def.id, def.hooks)
	for limit in limits:
		if limit != null:
			_limits[limit.param] = [limit.min_value, limit.max_value]
	_built = true


func ensure_built() -> void:
	if not _built:
		rebuild()


func buff(id: int) -> BuffDef:
	return _buff_by_id.get(id)


func hazard(id: int) -> HazardDef:
	return _hazard_by_id.get(id)


func buff_effects(id: int, hook: int) -> Array[BuffEffect]:
	return _buff_effects.get(id << 5 | hook, _NONE)


func hazard_effects(id: int, hook: int) -> Array[BuffEffect]:
	return _hazard_effects.get(id << 5 | hook, _NONE)


func clamp_param(param: String, value: float) -> float:
	var range_value: Array = _limits.get(param, [])
	if range_value.is_empty():
		return value
	return clampf(value, float(range_value[0]), float(range_value[1]))


## Buffs of `kind` that a deck may draw (weight > 0), in list order.
func deck(kind: BuffDef.Kind) -> Array[BuffDef]:
	var out: Array[BuffDef] = []
	for def in buffs:
		if def != null and def.kind == kind and def.weight > 0.0:
			out.append(def)
	return out


static func _bind(table: Dictionary, id: int, hooks: Array[HookBinding]) -> void:
	for binding in hooks:
		if binding == null:
			continue
		var key := id << 5 | int(binding.hook)
		var list: Array[BuffEffect] = table.get(key, [] as Array[BuffEffect])
		for effect in binding.effects:
			if effect != null:
				list.append(effect)
		table[key] = list
