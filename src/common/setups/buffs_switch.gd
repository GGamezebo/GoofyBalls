class_name BuffsSwitch
extends Resource

## TEMPORARY: the main menu's «Бафы» switch (runtime only, kept while the game runs, never saved).
## Off (the default) turns every buff rule off in the match's `RuleSet`: plain volleyball. Online
## the host's switch decides for both players (sent with the round start). Remove together with
## the menu button once buffs are tuned.

var on: bool = false


## Gives `setup` its own copy of its rules and turns the buff rules off in it unless `buffs_on`.
## The copy matters: `MatchSetup.duplicate(true)` keeps the preset's rules `.tres` shared, so
## changing it in place would switch the buffs off in every later match of the run.
static func apply(setup: MatchSetup, buffs_on: bool) -> void:
	if setup == null or setup.rules == null:
		return
	setup.rules = setup.rules.duplicate()
	if buffs_on:
		return
	var rules := setup.rules
	rules.self_destruct_enabled = false
	rules.pickups_enabled = false
	rules.env_enabled = false
	rules.themes_enabled = false
	rules.passives_enabled = false
	rules.event_pick_enabled = false
