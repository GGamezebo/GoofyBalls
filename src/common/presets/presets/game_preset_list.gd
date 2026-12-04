class_name GamePresetList
extends Resource

## Every whole game preset, in `game_presets.tres` next to this script: id → GamePreset, in the
## order the debug «Конфиги» picker shows them. A new preset = its folder here + one entry in
## `presets` (in the inspector, or a line in the .tres).

## Preset id → GamePreset (Classic first: the picker starts on it).
@export var presets: Dictionary[String, GamePreset] = {}
