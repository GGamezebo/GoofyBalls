class_name OnlineEvents
extends Resource

## Contract of the App/Online context (shared `.tres`). Menu, battle and results talk to the
## online connection only through these signals; nobody holds a reference to the context.

# --- requests (menu / battle / results → online) ---
@warning_ignore("unused_signal")
signal ev_create_room
@warning_ignore("unused_signal")
signal ev_join_room(code: String)
## Drop the room being opened (friend window closed). Going back to the menu closes a room by
## itself (HFSM App/Online/Room leaves on `ev.open_menu`), nobody has to send this then.
@warning_ignore("unused_signal")
signal ev_leave_room
@warning_ignore("unused_signal")
signal ev_rematch_request

# --- answers (online → UI) ---
@warning_ignore("unused_signal")
signal ev_room_created(code: String)
## Progress of opening a room (the friend window turns it into text).
@warning_ignore("unused_signal")
signal ev_room_status(status: RoomFlow.RoomStatus)
@warning_ignore("unused_signal")
signal ev_room_error(error: RoomFlow.RoomError)
## Results screen: rematch progress.
@warning_ignore("unused_signal")
signal ev_rematch_status(status: RoomFlow.RematchStatus)
@warning_ignore("unused_signal")
signal ev_opponent_left
