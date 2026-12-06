class_name BuffsSwitch
extends Resource

## TEMPORARY: the main menu's «Бафы» switch (runtime only, kept while the game runs, never saved).
## Off (the default) turns every buff rule off in the match's `RuleSet`: plain volleyball. Online
## the host's switch decides for both players (sent with the round start). Remove together with
## the menu button once buffs are tuned.

var on: bool = false


## Turns the buff rules off in `rules` (a match's own copy) unless `buffs_on`.
static func apply(rules: RuleSet, buffs_on: bool) -> void:
	if buffs_on or rules == null:
		return
	rules.self_destruct_enabled = false
	rules.pickups_enabled = false
	rules.env_enabled = false
	rules.themes_enabled = false
	rules.passives_enabled = false
