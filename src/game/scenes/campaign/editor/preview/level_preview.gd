class_name LevelPreview
extends VBoxContainer

## Right side of the level editor: the picked blob up close and the whole court in miniature. Only
## shows; the editor says which blob is picked and when something changed.

@export var stage: FighterStage
@export var name_label: Label
@export var court: CourtPreview
## Edits come in bursts (a held «+», a dragged color): the court is built again when they pause.
@export var court_timer: Timer

var _level: CampaignLevel
var _buff_catalog: BuffCatalog
var _hero_character: int = 0
## 0 = the player, 1… = enemies.
var _index: int = 0


func _ready() -> void:
	court_timer.timeout.connect(_show_court)


## `hero_character` = the menu's pick, shown where the level sets no blob for the player.
func setup(level: CampaignLevel, buff_catalog: BuffCatalog, hero_character: int) -> void:
	_level = level
	_buff_catalog = buff_catalog
	_hero_character = hero_character
	_show_fighter()
	_show_court()


func pick(index: int) -> void:
	_index = index
	_show_fighter()


func refresh() -> void:
	_show_fighter()
	court_timer.start()


func _show_fighter() -> void:
	_index = mini(_index, _level.enemies.size())
	var fighter := CampaignMatch.hero_of(_level, _hero_character) if _index == 0 else _level.enemies[_index - 1]
	name_label.text = CampaignMatch.HERO_NAME if _index == 0 else fighter.name
	stage.show_fighters([fighter] as Array[LevelFighter], mini(_index, 1))


func _show_court() -> void:
	court.show_match(CampaignMatch.payload(_level, _buff_catalog, _hero_character, 1))
