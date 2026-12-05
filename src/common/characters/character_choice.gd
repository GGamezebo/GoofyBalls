class_name CharacterChoice
extends Resource

## Which blob each local player picked (runtime only, kept while the game runs: the menu writes it,
## the friend room reads it). One shared `.tres`, like `NetLink`; never saved to disk.

## Local player 1 (and the online player).
var p1: int = 0
## Local player 2 (same screen).
var p2: int = 0


## The pick for a slot driven by `local_input` (`p1` / `p2`); 0 for bots and remote slots.
func for_input(local_input: StringName) -> int:
	match local_input:
		&"p1":
			return p1
		&"p2":
			return p2
	return 0
