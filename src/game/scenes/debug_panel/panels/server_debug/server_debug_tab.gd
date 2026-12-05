class_name ServerDebugTab
extends DebugTab

## "Сервер" tab (App/Online is in the tree): shows which Nakama server rooms connect to and lets
## the developer point this device at another one (saved in `user://online.cfg`) or go back to
## the build's address. Release builds have no debug panel and ignore the saved address, so
## players never see or change it. The new address is used from the next room on.

@export var current_label: Label
@export var address_edit: LineEdit
@export var save_button: Button
@export var reset_button: Button
@export var status_label: Label

var _listener := EventListener.new()
var _config: OnlineConfig


func accepts(target: Node) -> bool:
	return target.get("online_config") is OnlineConfig


func attach(target: Node, _memory: Dictionary) -> void:
	_config = target.get("online_config") as OnlineConfig
	_listener.add(save_button.pressed, _on_save)
	_listener.add(address_edit.text_submitted, func(_text: String) -> void: _on_save())
	_listener.add(reset_button.pressed, _on_reset)
	status_label.text = ""
	_refresh()


func detach() -> void:
	_listener.deinit()
	_config = null


func _on_save() -> void:
	if _config.set_address(address_edit.text):
		log_channel.info("server_changed", {"server": _config.address()})
		status_label.text = "Сохранено. Работает со следующей комнаты"
	else:
		status_label.text = "Адрес вида 192.168.1.10:7350"
	_refresh()


func _on_reset() -> void:
	_config.reset_address()
	log_channel.info("server_reset", {"server": _config.address()})
	status_label.text = "Вернули адрес сборки"
	_refresh()


func _refresh() -> void:
	var from_build := _config.address() == _config._build_address()
	current_label.text = "Сейчас: %s (%s)" % [_config.address(), "из сборки" if from_build else "сохранён на устройстве"]
	address_edit.text = _config.address()
	reset_button.disabled = from_build
