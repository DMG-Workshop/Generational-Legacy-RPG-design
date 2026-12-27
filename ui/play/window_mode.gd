## Full screen or a window, on a computer (never a phone or the web, where the system decides). The choice is kept in settings.cfg
## (`window_mode`), never the save, and put in force at the start; the options' Window row, the full screen key (F11, remapped like any
## other, WorldInput `world_fullscreen`) and Alt+Enter change it (`GameApp.set_fullscreen`). Full screen is the borderless kind: the
## screen keeps its resolution and other windows come over it at once. Leaving it gives the window back the size and place it had.
extends RefCounted

const UiSettings := preload("res://ui/play/ui_settings.gd")
const KEY := "world_fullscreen"

static var stub: Object = null    # tests: stands for the window (mode, size, position), as a headless run has none
static var force_web := -1        # 1 or 0 overrides OS.has_feature("web") (tests)
static var _before := {}          # the window as it was before it filled the screen: {mode, size, position}


## Whether the player can choose here.
static func available() -> bool:
	if UiSettings.is_mobile() or (force_web == 1 if force_web >= 0 else OS.has_feature("web")):
		return false
	return not (Engine.has_method("is_embedded_in_editor") and bool(Engine.call("is_embedded_in_editor")))


## What the player chose: a window until they say otherwise, and for a damaged value.
static func wanted() -> bool:
	return str(UiSettings.stored("window_mode", "windowed")) == "fullscreen"


static func _window(win: Window) -> Object:
	if stub != null:
		return stub
	return null if DisplayServer.get_name() == "headless" else win


## Whether the window fills the screen now, however it came to (a Mac's green button does it too).
static func is_full(win: Window) -> bool:
	var w := _window(win)
	return wanted() if w == null else int(w.get("mode")) in [Window.MODE_FULLSCREEN, Window.MODE_EXCLUSIVE_FULLSCREEN]


static func set_full(win: Window, on: bool) -> void:
	if not available():
		return
	UiSettings.store("window_mode", "fullscreen" if on else "windowed")
	apply(win)


## Puts the player's choice in force.
static func apply(win: Window) -> void:
	var w := _window(win)
	if w == null or not available() or is_full(win) == wanted():
		return
	if wanted():
		_before = {"mode": w.get("mode"), "size": w.get("size"), "position": w.get("position")}
		w.set("mode", Window.MODE_FULLSCREEN)
		return
	var maximized: bool = not _before.is_empty() and int(_before["mode"]) == Window.MODE_MAXIMIZED
	w.set("mode", Window.MODE_MAXIMIZED if maximized else Window.MODE_WINDOWED)
	if not _before.is_empty() and not maximized:
		w.set("size", _before["size"])
		w.set("position", _before["position"])
	_before = {}


## Whether a key press asks for the other one: the full screen key, or Alt+Enter. `typing`: a text box has the focus, and keeps a key that writes.
static func asked(event: InputEvent, typing: bool = false) -> bool:
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo or not available():
		return false
	if key.alt_pressed and key.keycode in [KEY_ENTER, KEY_KP_ENTER]:
		return true
	return InputMap.has_action(KEY) and key.is_action_pressed(KEY) and not (typing and key.unicode >= 32)
