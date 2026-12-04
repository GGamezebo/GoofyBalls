class_name GamePreset
extends Resource

## One whole way to play (Classic, Fast, ...): the physics, court and rules that belong together.
## Each lives in its own folder `presets/{name}/` next to its three configs. Matches take the three
## through `MatchSetup` (the game uses Classic only for now); the debug «Конфиги» tab switches
## between whole presets.

## Name shown in the debug panel.
@export var title: String = ""
@export var physics: PhysicsPreset
@export var arena: ArenaPreset
@export var rules: RuleSet
