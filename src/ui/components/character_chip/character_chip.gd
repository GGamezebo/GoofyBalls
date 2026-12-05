class_name CharacterChip
extends Button

## Character picker chip: «Ты: Прыгун»; a press switches to the next character of the list.
## Knows no game state: the owner passes the list and the pick (`setup`) and hears `ev_changed`.

signal ev_changed(character_id: int)

## Who picks («Ты», «P2»).
@export var who: String = "Ты":
	set(value):
		who = value
		_refresh()
@export var characters: CharacterList

var character_id: int = 0


func _ready() -> void:
	pressed.connect(_on_pressed)
	_refresh()


func setup(p_characters: CharacterList, p_character_id: int) -> void:
	characters = p_characters
	character_id = p_character_id
	_refresh()


func _on_pressed() -> void:
	if characters == null:
		return
	character_id = characters.next_id(character_id)
	_refresh()
	ev_changed.emit(character_id)


func _refresh() -> void:
	var character := characters.by_id(character_id) if characters != null else null
	text = "%s: %s ▸" % [who, character.title if character != null else "Блоб"]
	tooltip_text = character.hint if character != null else ""
