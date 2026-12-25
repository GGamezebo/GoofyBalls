class_name BlobLook
extends Resource

## How one blob looks (view only, never touches the sim): body color, eyes, an accessory. Set per
## slot (`SlotSetup.look`); `BlobView` draws it. The halo and the name keep the team color, so teams
## stay readable.

## Off = the character's own color (or the team color).
@export var own_color: bool = true
## Body color while `own_color` is on.
@export var color: Color = Color("#8E5BFF")
@export var eye_color: Color = Color.WHITE
@export var pupil_color: Color = Color(0.0392, 0.0588, 0.1451)
@export_range(0.4, 2.0, 0.05) var eye_scale: float = 1.0
## Order = `BlobView.accessories` (0 = none).
@export_enum("Нет", "Корона", "Рога", "Усы", "Злые брови", "Тёмные очки", "Цилиндр") var accessory: int = 0
