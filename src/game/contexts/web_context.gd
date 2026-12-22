class_name WEBContext
extends PlatformContext

## Web build: one player per device, always landscape (`WebLandscape`).


func _enter() -> void:
	if platform_caps != null:
		platform_caps.local_multiplayer = false
	WebLandscape.install()
