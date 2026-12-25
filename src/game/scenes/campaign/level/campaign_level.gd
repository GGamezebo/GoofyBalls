class_name CampaignLevel
extends Resource

## One level = one scenario against bots, all of it data: who plays, physics, court, rules, buffs.
## One `.tres` per level in `campaign/scenarios/`; `CampaignMatch` turns it into a match.

## File name of the level; never changes.
@export var id: String = ""
@export var title: String = "Новый уровень"
@export var description: String = ""
## The player's blob; empty = the character picked in the menu, nothing changed.
@export var hero: LevelFighter
@export var enemies: Array[LevelFighter] = []
@export var physics: PhysicsPreset
@export var arena: ArenaPreset
@export var rules: RuleSet
## Buffs that are simply there.
@export var start_buffs: Array[StartBuff] = []
## Pickups, events and themes that may appear in this level; empty = all of the game.
@export var only_buffs: Array[BuffDef] = []
## This level's own versions of buffs (copies with other numbers), matched by `BuffDef.id`.
@export var own_buffs: Array[BuffDef] = []


## Physics, court and rules taken from a preset file become this level's own copies, so editing
## them leaves the preset alone.
func own_configs() -> void:
	if not _is_own(physics):
		physics = _own_copy(physics, PhysicsPreset.new()) as PhysicsPreset
	if not _is_own(arena):
		arena = _own_copy(arena, ArenaPreset.new()) as ArenaPreset
	if not _is_own(rules):
		rules = _own_copy(rules, RuleSet.new()) as RuleSet


func own_buff(buff_id: int) -> BuffDef:
	for def in own_buffs:
		if def != null and def.id == buff_id:
			return def
	return null


static func _is_own(config: Resource) -> bool:
	return config != null and (config.resource_path.is_empty() or config.resource_path.contains("::"))


static func _own_copy(config: Resource, fallback: Resource) -> Resource:
	return config.duplicate(true) if config != null else fallback
