class_name WebShare
extends RefCounted

## The phone's own «share» window (Web Share API) for a text. Nothing opens on a desktop or in a
## browser that has no such window (inside a messenger): whoever shares also copies the text.
## Works only right after a tap: the browser wants the player's gesture.

const _SCRIPT: String = """
(function (data) {
	if (!navigator.share || !window.matchMedia('(pointer: coarse)').matches) return;
	navigator.share(data).catch((error) => {
		if (error.name !== 'AbortError') console.warn('share failed:', error.name, error.message);
	});
})(%s);
"""


## `data`: see `RootEvents.ev_share_text`.
static func open(data: Dictionary) -> void:
	JavaScriptBridge.eval(_SCRIPT % JSON.stringify(data), true)
