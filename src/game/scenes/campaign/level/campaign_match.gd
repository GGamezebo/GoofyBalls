class_name CampaignMatch
extends RefCounted

## Turns a `CampaignLevel` into what the battle takes: a `MatchSetup` (the player against the
## enemies) and the level's own version of the buff catalog. Everything is copied: a match never
## writes into the level or the game's catalog.

## Ids of the hidden passives made from `LevelFighter` multipliers: this + the player's index.
const FIGHTER_BUFF_ID := 9000
## What the player's blob is called in a level.
const HERO_NAME := "Ты"


## Payload of `RootEvents.ev_start_game`; `hero_character` = the menu's pick, used when the level
## does not set its own hero.
static func payload(level: CampaignLevel, game_catalog: BuffCatalog, hero_character: int, match_seed: int) -> Dictionary:
	return {
		"match_setup": setup(level, hero_character, match_seed),
		"buff_catalog": catalog(level, game_catalog),
	}


static func setup(level: CampaignLevel, hero_character: int, match_seed: int) -> MatchSetup:
	var hero_fighter := hero_of(level, hero_character)
	var hero := SlotSetup.new()
	hero.player_id = "p1"
	hero.display_name = HERO_NAME
	hero.local_input = &"p1"
	hero.character_id = hero_fighter.character_id
	hero.look = hero_fighter.look
	var hero_team := TeamSetup.new()
	hero_team.slots = [hero]
	var enemy_team := TeamSetup.new()
	var enemies := enemies_of(level)
	for k in enemies.size():
		var slot := SlotSetup.new()
		slot.player_id = "enemy_%d" % (k + 1)
		slot.display_name = enemies[k].name
		slot.is_bot = true
		slot.bot_level = enemies[k].bot_level
		slot.character_id = enemies[k].character_id
		slot.look = enemies[k].look
		enemy_team.slots.append(slot)
	var out := MatchSetup.new()
	out.teams = [hero_team, enemy_team]
	out.physics = (level.physics if level.physics != null else PhysicsPreset.new()).duplicate(true)
	out.arena = (level.arena if level.arena != null else ArenaPreset.new()).duplicate(true)
	out.rules = (level.rules if level.rules != null else RuleSet.new()).duplicate(true)
	out.match_seed = match_seed
	return out


## The player's blob: the level's own, else a normal one of the character picked in the menu.
static func hero_of(level: CampaignLevel, hero_character: int) -> LevelFighter:
	if level.hero != null:
		return level.hero
	var plain := LevelFighter.new()
	plain.character_id = hero_character
	return plain


## The level's enemies; a level without any gets one plain bot.
static func enemies_of(level: CampaignLevel) -> Array[LevelFighter]:
	var out: Array[LevelFighter] = []
	for enemy in level.enemies:
		if enemy != null:
			out.append(enemy)
	if out.is_empty():
		out.append(LevelFighter.new())
	return out


static func catalog(level: CampaignLevel, game_catalog: BuffCatalog) -> BuffCatalog:
	var out := game_catalog.duplicate() as BuffCatalog
	var allowed: Array[int] = []
	for def in level.only_buffs:
		if def != null:
			allowed.append(def.id)
	var buffs: Array[BuffDef] = []
	for def in game_catalog.buffs:
		if def != null:
			buffs.append(_level_version(def, level, allowed))
	if game_catalog.empty_action != null:
		out.empty_action = _level_version(game_catalog.empty_action, level, [])
	var entries: Array = []
	var fighters: Array[LevelFighter] = [level.hero]
	fighters.append_array(enemies_of(level))
	for i in fighters.size():
		var passive := _fighter_buff(fighters[i], FIGHTER_BUFF_ID + i)
		if passive != null:
			buffs.append(passive)
			entries.append([passive.id, i, 0, false])
	for start in level.start_buffs:
		if start != null and start.buff != null:
			_add_start_buff(entries, start, fighters.size())
	out.buffs = buffs
	var system := StartBuffsSystem.new()
	system.entries = entries
	var systems: Array[SimSystem] = [system]
	systems.append_array(game_catalog.systems)
	out.systems = systems
	out.rebuild()
	return out


## `def` with the level's numbers; out of the decks when the level allows other buffs only.
static func _level_version(def: BuffDef, level: CampaignLevel, allowed: Array[int]) -> BuffDef:
	var own := level.own_buff(def.id)
	var used := own if own != null else def
	if allowed.is_empty() or allowed.has(def.id):
		return used
	var muted := used.duplicate() as BuffDef
	muted.weight = 0.0
	return muted


static func _add_start_buff(entries: Array, start: StartBuff, players: int) -> void:
	var def := start.buff
	if def.kind == BuffDef.Kind.ENV or def.kind == BuffDef.Kind.THEME:
		entries.append([def.id, -1, start.level, false])
		return
	for i in players:
		var is_hero := i == 0
		if start.who == StartBuff.Who.ALL or (start.who == StartBuff.Who.HERO) == is_hero:
			entries.append([def.id, i, start.level, start.how == StartBuff.How.SLOT])


## Hidden passive that makes the fighter bigger, faster…; null = a normal blob.
static func _fighter_buff(fighter: LevelFighter, id: int) -> BuffDef:
	if fighter == null:
		return null
	var def := BuffDef.new()
	def.id = id
	def.kind = BuffDef.Kind.PASSIVE
	def.title = fighter.name
	def.weight = 0.0
	for pair: Array in [["blob_radius", fighter.size], ["move_speed", fighter.speed], ["air_max_speed", fighter.speed],
			["jump_height", fighter.jump], ["hit_speed", fighter.hit]]:
		if is_equal_approx(pair[1], 1.0):
			continue
		var mod := ModifierDef.new()
		mod.param = pair[0]
		mod.value = pair[1]
		def.modifiers.append(mod)
	return def if not def.modifiers.is_empty() else null
