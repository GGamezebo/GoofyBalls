class_name RuleSet
extends Resource

## Match rules. `kind` picks the scoring rule inside the sim.

enum Kind { TWO_TEAM_POINTS }

@export var kind: Kind = Kind.TWO_TEAM_POINTS
## Points to win the match.
@export var win_score: int = 7
## Touches a team may make before the ball must go over (one more loses the rally).
@export var max_touches: int = 3
## Ball hangs above the server this long before it drops (ticks, 60 = 1 s).
@export var serve_delay_ticks: int = 60
## Pause after a point before the next serve (ticks, 60 = 1 s).
@export var point_pause_ticks: int = 66
## Each character's passive buff runs the whole match.
@export var passives_enabled: bool = true
## «Действие» with an empty slot blows the blob up (once per rally, out until the next serve).
@export var self_destruct_enabled: bool = true
## Pickups appear on the court during rallies (`PickupSpawner`).
@export var pickups_enabled: bool = true
## Seconds between pickups: random between min and max.
@export_range(0.5, 60.0, 0.5) var pickup_interval_min_time: float = 6.0
@export_range(0.5, 60.0, 0.5) var pickup_interval_max_time: float = 12.0
## At most this many pickups lie on the court at once.
@export_range(0, 10) var pickups_max: int = 2
## Seconds a pickup lies on the court before it goes.
@export_range(1.0, 60.0, 0.5) var pickup_life_time: float = 15.0
## A pickup touched with a full slot replaces the one in it (off = it stays on the court).
@export var pickup_replace_full_slot: bool = false
## World events for everyone on a timer (`EnvDirector`). Off by default: events come from the
## pick after a goal (`event_pick_enabled`).
@export var env_enabled: bool = false
## Seconds between events (from the match start or the end of the last one): random in between.
@export_range(3.0, 120.0, 0.5) var env_interval_min_time: float = 12.0
@export_range(3.0, 120.0, 0.5) var env_interval_max_time: float = 18.0
## Seconds an event is announced before it starts.
@export_range(0.0, 3.0, 0.1) var env_warning_time: float = 1.5
## Rally themes happen (`ThemeDirector`): rare, the whole rally, they grow while it lasts.
@export var themes_enabled: bool = true
## Chance a rally gets a theme at its serve.
@export_range(0.0, 1.0, 0.05) var theme_chance: float = 0.25
## After a goal the team that let it in picks an event for the scoring team (`EventPickPhase`):
## the game stands still while it picks.
@export var event_pick_enabled: bool = true
## Seconds to pick; then the chosen offer (or a random one) applies by itself.
@export_range(1.0, 60.0, 0.5) var event_pick_time: float = 10.0
## Different events offered in one pick.
@export_range(1, 6) var event_pick_offers: int = 3
## Highest level of an event; an event at it leaves that player's pool.
@export_range(1, 10) var event_max_level: int = 4
## Seconds a picked event lasts; -1 = until the match ends.
@export_range(-1.0, 120.0, 0.5) var event_pick_duration_time: float = -1.0


func to_dict() -> Dictionary:
	return {
		"kind": kind, "win_score": win_score, "max_touches": max_touches,
		"serve_delay_ticks": serve_delay_ticks, "point_pause_ticks": point_pause_ticks,
		"self_destruct_enabled": self_destruct_enabled,
		"pickups_enabled": pickups_enabled, "pickup_interval_min_time": pickup_interval_min_time,
		"pickup_interval_max_time": pickup_interval_max_time, "pickups_max": pickups_max,
		"pickup_life_time": pickup_life_time, "pickup_replace_full_slot": pickup_replace_full_slot,
		"env_enabled": env_enabled, "env_interval_min_time": env_interval_min_time,
		"env_interval_max_time": env_interval_max_time, "env_warning_time": env_warning_time,
		"themes_enabled": themes_enabled, "theme_chance": theme_chance,
		"passives_enabled": passives_enabled,
		"event_pick_enabled": event_pick_enabled, "event_pick_time": event_pick_time,
		"event_pick_offers": event_pick_offers, "event_max_level": event_max_level,
		"event_pick_duration_time": event_pick_duration_time,
	}
