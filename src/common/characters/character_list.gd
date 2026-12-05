class_name CharacterList
extends Resource

## Every playable blob in menu order. The first one is the default.

@export var characters: Array[CharacterDef] = []


func by_id(id: int) -> CharacterDef:
	for character in characters:
		if character != null and character.id == id:
			return character
	return characters[0] if not characters.is_empty() else null


## The next character after `id` in menu order (wraps round).
func next_id(id: int) -> int:
	if characters.is_empty():
		return 0
	for k in characters.size():
		if characters[k].id == id:
			return characters[(k + 1) % characters.size()].id
	return characters[0].id
