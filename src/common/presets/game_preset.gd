class_name GamePreset
extends Resource

## One whole way to play (Classic, Fast, ...): the physics, court and rules that belong together,
## and optionally how the blobs wobble. Each lives in its own folder `presets/presets/{name}/`
## next to its configs. Matches take physics, arena and rules
## through `MatchSetup` (the game uses the default one, Goo, for now); the debug «Конфиги» tab switches
## between whole presets.

## Name shown in the debug panel.
@export var title: String = ""
@export var physics: PhysicsPreset
@export var arena: ArenaPreset
@export var rules: RuleSet
## Optional blob jelly (view only, a `BlobJellyConfig`): empty = each character's own. Only the
## debug panel applies it for now (to the default blob's jelly).
@export var jelly: SoftRingConfig
