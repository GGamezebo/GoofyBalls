class_name LevelFighter
extends Resource

## One blob of a campaign level: name, looks, character, how well its bot plays and how it differs
## from a normal blob. The multipliers become a hidden passive buff (`CampaignMatch`), so the sim
## knows nothing about levels.

@export var name: String = "Бот"
@export_enum("Блоб", "Прыгун", "Толстяк") var character_id: int = 0
## Bot difficulty 1 = weakest … 10 = strongest (not used for the player's own blob).
@export_range(1, 10) var bot_level: int = 5
## Colors, eyes and accessory; empty = the character's own look.
@export var look: BlobLook
## × the size of a normal blob.
@export_range(0.3, 3.0, 0.05) var size: float = 1.0
## × run and air speed.
@export_range(0.3, 3.0, 0.05) var speed: float = 1.0
## × jump height.
@export_range(0.3, 3.0, 0.05) var jump: float = 1.0
## × how hard it hits the ball.
@export_range(0.3, 3.0, 0.05) var hit: float = 1.0
