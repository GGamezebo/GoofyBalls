class_name StartBuff
extends Resource

## A buff a campaign level hands out by itself (`StartBuffsSystem`).

enum Who { HERO, ENEMIES, ALL }
## ALWAYS = runs the whole match (a buff that ends with the rally starts again at the serve);
## SLOT = lies in the slot at every serve, ready for «Действие» (pickups).
enum How { ALWAYS, SLOT }

@export var buff: BuffDef
## Not used by world events and rally themes: those are for everyone.
@export_enum("Игрок", "Враги", "Все") var who: int = Who.ALL
@export_enum("Действует всегда", "В слот на каждой подаче") var how: int = How.ALWAYS
## Event level (`BuffDef.levels`): 0 = the buff's own numbers.
@export_range(0, 10) var level: int = 0
