class_name SlotSetup
extends Resource

## One player slot in a team. Where its input comes from is data, not code:
## `peer_id` = network peer that owns the slot (0 = this machine), `local_input` = InputMap
## prefix on this machine (`p1`, `p2`; empty = remote or bot), `is_bot` = AI drives it,
## `bot_level` = how well. The sim never sees any of these.

@export var player_id: String = ""
@export var display_name: String = ""
## Which blob plays this slot (`CharacterDef.id`: 0 Блоб, 1 Прыгун, 2 Толстяк).
@export var character_id: int = 0
@export var is_bot: bool = false
## Bot difficulty of this scenario: 1 = weakest … 10 = strongest (`ai_levels.tres`), 0 = its default.
@export_range(0, 10) var bot_level: int = 0
## Colors, eyes and accessory (view only); empty = the character's own look.
@export var look: BlobLook
@export var peer_id: int = 0
@export var local_input: StringName = &""
