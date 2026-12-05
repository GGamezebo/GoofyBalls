class_name CharacterList
extends Resource

## Every playable blob in menu order. The first one is the default.

@export var characters: Array[CharacterDef] = []


func by_id(id: int) -> CharacterDef:
	for character in characters:
		if character != null and character.id == id:
			return character
	return characters[0] if not characters.is_empty() else null


## The character `step` places after (`+1`) or before (`-1`) `id` in menu order (wraps round).
func step_id(id: int, step: int) -> int:
	if characters.is_empty():
		return 0
	for k in characters.size():
		if characters[k].id == id:
			return characters[posmod(k + step, characters.size())].id
	return characters[0].id


## Any character, for an opponent (menu side only, never the sim).
func random_id() -> int:
	return characters.pick_random().id if not characters.is_empty() else 0
