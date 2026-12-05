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
## World event banner: `text` ("" hides it), `color`, `warning` (announced, not started yet).
@warning_ignore("unused_signal")
signal ev_env_changed(info: Dictionary)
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
