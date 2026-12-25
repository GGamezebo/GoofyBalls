class_name CampaignLauncher
extends Resource

## Starts a level (shared `.tres`: the level list and the editor both play levels).

@export var root_events: RootEvents
@export var buff_catalog: BuffCatalog
## The player's blob where the level sets none.
@export var character_choice: CharacterChoice


## `back_event` = the HFSM event that brings the player back after the match.
func play(level: CampaignLevel, back_event: String) -> void:
	var payload := CampaignMatch.payload(level, buff_catalog, character_choice.p1, randi())
	payload["back_event"] = back_event
	root_events.ev_start_game.emit(payload)
