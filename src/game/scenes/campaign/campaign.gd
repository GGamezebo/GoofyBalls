extends IScene

## Campaign context (HFSM `App/Campaign`, beside the menu for the whole session): offers the
## «Sandbox» button to the menu and opens the level list when it is pressed. Everything of the
## campaign lives in this folder and under this state: take the state out of `app_hfsm.json` and the
## game has neither the levels nor the button.

const MODE_ID := &"campaign"

@export var menu_modes: MenuModes
@export var mode_title: String = "Sandbox"

var _listener := EventListener.new()


func initialize(_data: Dictionary) -> void:
	_listener.add(menu_modes.ev_picked, _on_picked)
	menu_modes.offer(MODE_ID, mode_title)


func deinit() -> void:
	_listener.deinit()
	menu_modes.withdraw(MODE_ID)
	super.deinit()


func _on_picked(id: StringName) -> void:
	if id == MODE_ID:
		add_event("ev.open_campaign")
