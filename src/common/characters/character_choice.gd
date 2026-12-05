class_name CharacterChoice
extends Resource

## Which blob the player picked (runtime only, kept while the game runs: the menu writes it, the
## friend room reads it). One shared `.tres`, like `NetLink`; never saved to disk. Opponents (bot,
## second player on the same screen) get a random character when a match starts.

## The local player (also the online pick).
var p1: int = 0
