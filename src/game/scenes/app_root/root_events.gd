class_name RootEvents
extends Resource

## App-wide events (shared `.tres`, no autoload). AppRoot bridges them into the HFSM.

## Payload: {"match_setup": MatchSetup}, optional: "buff_catalog" (BuffCatalog: this match's own version of
## the buffs), "back_event" (HFSM event that leaves the match or its results, instead of the menu's
## `ev.open_menu`: a mode gets its player back to its own screen).
@warning_ignore("unused_signal")
signal ev_start_game(data: Dictionary)
## Payload: match result (see game.gd `_build_result`).
@warning_ignore("unused_signal")
signal ev_exit_game(data: Dictionary)
@warning_ignore("unused_signal")
signal ev_return_to_menu(data: Dictionary)
## Hands a text over to another app: the platform opens its «share» window if it has one.
## Payload: {"title": String, "text": String}.
@warning_ignore("unused_signal")
signal ev_share_text(data: Dictionary)
