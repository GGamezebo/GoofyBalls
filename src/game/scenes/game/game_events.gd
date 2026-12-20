class_name GameEvents
extends Resource

## Battle context events (shared `.tres` inside the battle). The game scene emits,
## the HUD and other battle widgets listen. Nothing outside the battle uses them.

## Per-team names and colors, local teams, online or not.
@warning_ignore("unused_signal")
signal ev_match_started(info: Dictionary)
@warning_ignore("unused_signal")
signal ev_score_changed(scores: Array)
## A team scored; `reason` = VolleySim.Reason.
@warning_ignore("unused_signal")
signal ev_point(team: int, reason: int)
## Final whistle in the sim (before the results screen).
@warning_ignore("unused_signal")
signal ev_match_over(winner_team: int)
## Pickup slot of local player `local_index` changed. `info`: `letter`, `title`, `color`, `out`
## (an empty slot shows the self-destruct sign; an empty `letter` = nothing to show).
@warning_ignore("unused_signal")
signal ev_slot_changed(local_index: int, info: Dictionary)
## World event banner: `text` ("" hides it), `color`, `warning` (announced, not started yet),
## `share` (0..1 of the running event's time left; 0 while announced).
@warning_ignore("unused_signal")
signal ev_env_changed(info: Dictionary)
## Theme of this rally: `text` ("" = none), `color`.
@warning_ignore("unused_signal")
signal ev_theme_changed(info: Dictionary)
## The buff on local player `local_index` that ends soonest: `text` ("" = none), `color`,
## `share` (0..1 of its time left).
@warning_ignore("unused_signal")
signal ev_buff_timer(local_index: int, info: Dictionary)
## Event pick after a goal (game → pick window): `mode` ("" closes it, "choose" = a player on this
## device picks, "wait" = the opponent picks), `seconds` left, `selected` offer (-1 = none),
## `offers`: per offer `title`, `letter`, `color`, `icon` (Texture2D or null), `description`,
## `level` (after this pick), `params` ([[title, value text], ...] of that level).
@warning_ignore("unused_signal")
signal ev_event_pick_changed(info: Dictionary)
## «С» sign of local player `local_index` (game → HUD): `shown` (the rules have the event pick),
## `ready` (its pick is ready and its pool not empty: the next goal against it gives a pick).
@warning_ignore("unused_signal")
signal ev_pick_ready_changed(local_index: int, info: Dictionary)
## Pick window → game: offer `index` (0…) picked; the picked offer confirmed.
@warning_ignore("unused_signal")
signal ev_event_pick_selected(index: int)
@warning_ignore("unused_signal")
signal ev_event_pick_confirmed
## Short status line ("" hides it).
@warning_ignore("unused_signal")
signal ev_status(text: String)
## HUD → game.
@warning_ignore("unused_signal")
signal ev_pause_requested
@warning_ignore("unused_signal")
signal ev_resume_requested
@warning_ignore("unused_signal")
signal ev_exit_requested
