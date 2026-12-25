class_name FighterStrip
extends ScrollContainer

## Everybody who plays in the level as a row of tiles, the player first: tap one to edit it, «+»
## adds an enemy. Writes only `CampaignLevel.enemies`; the editor shows the picked one's fields.

## `index`: 0 = the player, 1… = `enemies[index - 1]`.
signal ev_picked(index: int)
## An enemy was added.
signal ev_changed

@export var tile_template: PackedScene
@export var tiles: Container
@export var add_button: Button

var _level: CampaignLevel
var _hero_character: int = 0
var _index: int = 0
## The enemy being edited (null = the player): it stays picked when the order changes.
var _picked: LevelFighter


func _ready() -> void:
	add_button.pressed.connect(_add)


## `hero_character` = the menu's pick, shown where the level sets no blob for the player.
func setup(level: CampaignLevel, hero_character: int) -> void:
	_level = level
	_hero_character = hero_character
	refresh()


func index() -> int:
	return _index


## After any edit of the level: looks, names, enemies moved or deleted.
func refresh() -> void:
	if _picked != null:
		var place := _level.enemies.find(_picked)
		_select(place + 1 if place >= 0 else mini(_index, _level.enemies.size()))
	var fighters: Array[LevelFighter] = [CampaignMatch.hero_of(_level, _hero_character)]
	fighters.append_array(_level.enemies)
	while tiles.get_child_count() > fighters.size():
		var last := tiles.get_child(-1)
		tiles.remove_child(last)
		last.queue_free()
	while tiles.get_child_count() < fighters.size():
		var tile := tile_template.instantiate() as FighterTile
		tiles.add_child(tile)
		tile.pressed.connect(pick.bind(tile.get_index()))
	for k in fighters.size():
		var tile := tiles.get_child(k) as FighterTile
		tile.show_fighter(fighters[k], CampaignMatch.HERO_NAME if k == 0 else fighters[k].name, mini(k, 1))
		tile.set_pressed_no_signal(k == _index)


func pick(at: int) -> void:
	_select(at)
	refresh()
	_scroll_to_picked.call_deferred() # a new tile has its place only after the layout
	ev_picked.emit(_index)


func _scroll_to_picked() -> void:
	ensure_control_visible(tiles.get_child(_index))


func _select(at: int) -> void:
	_index = at
	_picked = _level.enemies[at - 1] if at > 0 else null


func _add() -> void:
	_level.enemies.append(LevelFighter.new())
	ev_changed.emit()
	pick(_level.enemies.size())
