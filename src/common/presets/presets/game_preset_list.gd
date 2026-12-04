class_name GamePresetList
extends Resource

## Every whole game preset, in `game_presets.tres` next to this script: name → GamePreset, in the
## order the debug «Конфиги» picker shows them (Godot may save the keys sorted). A new preset =
## its folder here + one entry in `presets` (inspector or a line in the .tres), or «Клонировать»
## in the «Конфиги» tab, which makes both.

## Preset name (= its folder and file names) → GamePreset.
@export var presets: Dictionary[String, GamePreset] = {}
## The default preset: picked first and never deleted.
@export var default_name: String = "classic"
