class_name WebLandscape
extends RefCounted

## Landscape-only web build. Browsers do not let a page lock the orientation (iPhone never, Android
## only in fullscreen), so on a touch device held upright the page turns the canvas by 90° and gives
## the engine a landscape window: size, canvas rect and touch / mouse positions are all converted.
## Held sideways (or on a desktop) nothing is changed.

const _SCRIPT: String = """
(function () {
	if (window.goofyLandscape) return;
	window.goofyLandscape = true;
	const canvas = document.getElementById('canvas');
	if (!canvas) return;
	const realWidth = Object.getOwnPropertyDescriptor(window, 'innerWidth').get;
	const realHeight = Object.getOwnPropertyDescriptor(window, 'innerHeight').get;
	const width = () => realWidth.call(window);
	const height = () => realHeight.call(window);
	const touch = window.matchMedia('(pointer: coarse)');
	const turned = () => touch.matches && height() > width();

	Object.defineProperty(window, 'innerWidth', { configurable: true, get: () => turned() ? height() : width() });
	Object.defineProperty(window, 'innerHeight', { configurable: true, get: () => turned() ? width() : height() });

	const realRect = canvas.getBoundingClientRect.bind(canvas);
	canvas.getBoundingClientRect = () => turned() ? new DOMRect(0, 0, height(), width()) : realRect();

	// Screen point (x, y) of the turned canvas -> its own point (y, screen width - x).
	for (const proto of [Touch.prototype, MouseEvent.prototype]) {
		const realX = Object.getOwnPropertyDescriptor(proto, 'clientX').get;
		const realY = Object.getOwnPropertyDescriptor(proto, 'clientY').get;
		Object.defineProperty(proto, 'clientX', { configurable: true, get() {
			return turned() ? realY.call(this) : realX.call(this);
		} });
		Object.defineProperty(proto, 'clientY', { configurable: true, get() {
			return turned() ? width() - realX.call(this) : realY.call(this);
		} });
	}

	const apply = () => {
		canvas.style.transformOrigin = '0 0';
		canvas.style.transform = turned() ? `translateX(${width()}px) rotate(90deg)` : '';
	};
	window.addEventListener('resize', apply);
	touch.addEventListener('change', apply);
	apply();
})();
"""


static func install() -> void:
	JavaScriptBridge.eval(_SCRIPT, true)
