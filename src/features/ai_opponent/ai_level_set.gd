class_name AiLevelSet
extends Resource

## Bot difficulty levels 1…`count()`: level n = the blend of `easiest` and `hardest` at
## `skill[n - 1]`. The steps are even in strength, not in numbers: `skill` is fitted by bot matches
## (`.claude/utils/measure_bots.py`); fit it again after changing a profile or the physics.

@export var easiest: AiProfile
@export var hardest: AiProfile
## Blend weight of each level (0 = `easiest`, 1 = `hardest`), rising.
@export var skill := PackedFloat32Array([0.0, 1.0])
## Level of a bot whose slot sets none (`SlotSetup.bot_level` = 0).
@export var default_level: int = 1


func count() -> int:
	return skill.size()


## 0 = the default; anything else is kept inside 1…`count()`.
func resolve(level: int) -> int:
	return clampi(level if level > 0 else default_level, 1, count())


func profile(level: int) -> AiProfile:
	return AiProfile.blend(easiest, hardest, skill[resolve(level) - 1])
