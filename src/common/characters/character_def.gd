class_name CharacterDef
extends Resource

## One playable blob. Its passive lives in the sim's buff catalog (`BuffCatalog.character_passives`
## by `id`), its jelly feel in `BlobJellySet` (by `id`); this is what menus show.

## Stable int id (`SlotSetup.character_id`, sent over the network); never reused.
@export var id: int = 0
@export var title: String = ""
## One line about the passive for the chip.
@export var hint: String = ""
