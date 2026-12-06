class_name DebugConfigDef
extends Resource

## One game config a designer tunes in the debug "Конфиги" tab. Every new designer config gets
## one of these in `config_debug_tab.tscn` → `configs`.

## Sub-tab title.
@export var title: String = ""
## The game's default config file (.tres): its number / flag exports become the editor's fields,
## "Сохранить" writes into it.
@export var config: Resource
## Key in `VolleySim.cfg` the battle copies this config into at match start ("physics", "arena",
## "rules"): "Включено" then writes into the running battle's copy. "" = the game reads the
## Resource itself, so "Включено" changes the loaded Resource in memory.
@export var sim_section: String = ""
## GamePreset property that replaces `config` when the picked preset has it ("" = `sim_section`),
## e.g. "jelly" for the blob's jelly.
@export var preset_field: String = ""
## Sim configs: fields never written into the running battle (the battle's own value wins). For
## the rules: the buff flags belong to the menu «Бафы» switch and the «Бафы» tab (TEMPORARY).
@export var battle_skip: Array[String] = []
## Plain configs only: live values go into this Resource instead of `config` (set for a preset's
## own copy of a game config, so the game still reads its usual file). null = `config`.
var apply_to: Resource
## Extra line for the save confirmation (what else changes when this default changes).
@export_multiline var save_note: String = ""
