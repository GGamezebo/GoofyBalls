class_name EventPickWindow
extends Control

## Event pick after a goal, battle UI (lives on GameEvents only, like the HUD: subscribes itself,
## the game scene holds no reference to it).
## - «choose» (a player on this device picks): timer on top, a panel with one button per offered
##   event, «Подтвердить» below; the picked event's description (`EventInfo`) appears on the left.
##   A button only picks; «Подтвердить» applies. The timer applies the pick (or a random offer).
## - «wait» (the opponent picks): «Оппонент выбирает событие» and the timer.
## Picks and confirms go back through GameEvents; the game puts them into the player's input.

@export var game_events: GameEvents
## One offered event (`EventOption`), instanced per offer into `options_box`.
@export var option_template: PackedScene
@export var options_box: Container
@export var info_panel: EventInfo
@export var choose_root: Control
@export var wait_root: Control
@export var seconds_label: Label
@export var wait_seconds_label: Label
@export var confirm_button: Button

var _listener := EventListener.new()
## The option buttons' signals (rebuilt with the buttons).
var _option_listener := EventListener.new()
var _offers: Array = []
var _selected: int = -1
var _confirmed: bool = false


func _ready() -> void:
	_listener.add(game_events.ev_event_pick_changed, _on_pick_changed)
	_listener.add(confirm_button.pressed, _on_confirm)
	visible = false


func _exit_tree() -> void:
	_listener.deinit()
	_option_listener.deinit()


## `data`: `mode` ("" closes), `seconds`, `selected`, `offers` (see `GameEvents`).
func _on_pick_changed(data: Dictionary) -> void:
	var mode := str(data.get("mode", ""))
	var was_visible := visible
	visible = not mode.is_empty()
	if not visible:
		_offers = []
		_selected = -1
		_confirmed = false
		return
	var seconds := str(int(data.get("seconds", 0)))
	choose_root.visible = mode == "choose"
	wait_root.visible = mode == "wait"
	seconds_label.text = seconds
	wait_seconds_label.text = seconds
	if mode != "choose":
		return
	var offers: Array = data.get("offers", [])
	if offers != _offers or not was_visible:
		_offers = offers
		_confirmed = false
		_build_options()
	_show_selected(int(data.get("selected", -1)))


func _build_options() -> void:
	_option_listener.clear()
	for child in options_box.get_children():
		options_box.remove_child(child)
		child.queue_free()
	for k in _offers.size():
		var option := option_template.instantiate() as EventOption
		options_box.add_child(option)
		option.setup(_offers[k])
		_option_listener.add(option.pressed, _on_option_pressed.bind(k))
	if options_box.get_child_count() > 0:
		(options_box.get_child(0) as Control).grab_focus()


func _show_selected(index: int) -> void:
	_selected = index
	for k in options_box.get_child_count():
		(options_box.get_child(k) as EventOption).set_pressed_no_signal(k == index)
	var picked := index >= 0 and index < _offers.size()
	info_panel.modulate.a = 1.0 if picked else 0.0
	if picked:
		info_panel.show_offer(_offers[index])
	confirm_button.disabled = not picked or _confirmed


func _on_option_pressed(index: int) -> void:
	if _confirmed:
		_show_selected(_selected)
		return
	_show_selected(index)
	game_events.ev_event_pick_selected.emit(index)


func _on_confirm() -> void:
	if _selected < 0 or _confirmed:
		return
	_confirmed = true
	confirm_button.disabled = true
	game_events.ev_event_pick_confirmed.emit()
