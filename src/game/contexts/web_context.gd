class_name WEBContext
extends PlatformContext

## Web build: one player per device, always landscape (`WebLandscape`), the phone's own «share»
## window (`WebShare`).

var _listener := EventListener.new()


func _enter() -> void:
	if platform_caps != null:
		platform_caps.local_multiplayer = false
	if root_events != null:
		_listener.add(root_events.ev_share_text, WebShare.open)
	WebLandscape.install()


func deinit() -> void:
	_listener.deinit()
	super.deinit()
