## Player settings kept apart from the dynasty save, in user://settings.cfg: the UI scale (applied
## as the window's content scale, so every screen grows together) and the touch layout (Auto, the
## default, lays out for fingers on phones and tablets only). Tunables live in data/ui/mobile.json.
extends RefCounted

static var path := "user://settings.cfg"
static var scale := -1.0         # -1 until read from disk
static var auto_scale := false   # the text size follows the screen (the menu's Auto, the default); a chosen step turns it off
static var force_dpi := -1       # tests: a pretend screen density (headless has none, so Auto keeps the device's default there)
static var touch_layout := ""    # "auto", "on" or "off"; "" until read from disk
static var force_touch := -1     # 1 or 0 overrides touch detection (tests, screenshots)
static var force_mobile := -1    # 1 or 0 overrides OS.has_feature("mobile") (tests, screenshots)
static var force_touchscreen := -1   # 1 or 0 overrides DisplayServer.is_touchscreen_available() (tests)
static var revision := 0         # how many values have been stored this run (Sound keeps the file's contents until this or the file changes)
static var insets := Rect2()     # safe-area margins of the root UI: position = left/top, size = right/bottom


static func setting(key: String) -> Variant:
	return GameData.mobile["settings"][key]


static func scales() -> Array:
	return (setting("ui_scales") as Array).map(func(s): return float(s))


static func is_mobile() -> bool:
	return force_mobile == 1 if force_mobile >= 0 else OS.has_feature("mobile")


static func default_scale() -> float:
	return float(setting("default_scale_mobile" if is_mobile() else "default_scale_desktop"))


## The listed scale closest to `s`: a hand-edited or stale file cannot set an unlisted one.
static func nearest(s: float) -> float:
	var best := default_scale()
	for v in scales():
		if absf(v - s) < absf(best - s):
			best = v
	return best


## Both settings read again from the file (each is also read on its own when first wanted).
static func load_settings() -> void:
	scale = -1.0
	auto_scale = false
	touch_layout = ""
	get_scale()
	get_touch_layout()


## One saved value, or `fallback` without a file or the key.
static func stored(key: String, fallback: Variant) -> Variant:
	var cf := ConfigFile.new()
	if cf.load(path) != OK:
		return fallback
	if not cf.has_section_key("ui", key):
		return fallback   # a null fallback counts as "no default" to get_value and logs an error
	return cf.get_value("ui", key, fallback)


## One value written to the file, keeping the rest.
static func store(key: String, value: Variant) -> bool:
	var cf := ConfigFile.new()
	cf.load(path)
	cf.set_value("ui", key, value)
	revision += 1
	return cf.save(path) == OK


## The accessibility options (the menu's Accessibility row): colour-blind colours, high contrast and
## reduced motion and plain font. Each is a yes or no in settings.cfg; a file from before they existed, or a damaged
## value, reads as off.
const ACCESS_KEYS := ["colour_blind", "high_contrast", "reduced_motion", "plain_font", "sound_captions", "easy_fishing"]


static func access_on(key: String) -> bool:
	var v: Variant = stored(key, false)
	return typeof(v) == TYPE_BOOL and bool(v)


static func colour_blind() -> bool:
	return access_on("colour_blind")


## Which colour-blind palette the option uses: "blue_orange" (red-green trouble, the default) or "teal_red" (blue-yellow trouble).
## A missing or damaged value reads as the default. Only matters while colour_blind() is on.
const PALETTES := ["blue_orange", "teal_red"]


static func palette() -> String:
	var v: Variant = stored("colour_palette", "blue_orange")
	return str(v) if typeof(v) == TYPE_STRING and PALETTES.has(str(v)) else "blue_orange"


static func set_palette(id: String) -> bool:
	return PALETTES.has(id) and store("colour_palette", id)


static func high_contrast() -> bool:
	return access_on("high_contrast")


static func reduced_motion() -> bool:
	return access_on("reduced_motion")


## Plain font: every skinned text in the engine's font, not the pixel font (UiSkin.font_on).
static func plain_font() -> bool:
	return access_on("plain_font")


## A tween's time in seconds, or none when reduced motion is on: changes then show at once.
static func motion_time(seconds: float) -> float:
	return 0.0 if reduced_motion() else seconds


## The battle screen's speed (1, 2 or 4; BattleSpeed keeps it to the data's steps) and whether it skips animations. Both are
## the player's, in settings.cfg, never the save; a missing or damaged value reads as 1x and off.
static func battle_speed() -> int:
	var v: Variant = stored("battle_speed", 1)
	return int(v) if typeof(v) == TYPE_INT else 1


static func set_battle_speed(n: int) -> void:
	store("battle_speed", n)


static func battle_skip() -> bool:
	var v: Variant = stored("battle_skip", false)
	return typeof(v) == TYPE_BOOL and bool(v)


static func set_battle_skip(on: bool) -> void:
	store("battle_skip", on)


static func set_access(key: String, on: bool) -> bool:
	if not ACCESS_KEYS.has(key):
		return false
	return store(key, on)


## Whether the first-heir tips show. On until the player switches them off (Skip tips, the menu, or
## choosing the first heir); a settings file from before the tips has no key, which reads as on.
static func tutorial_on() -> bool:
	return str(stored("tutorial", "on")) != "off"


## The council of advisors (GameCouncil): whether they speak up on the life screen, and the counsel the player dismissed. Only here,
## never in the save.
static func council_on() -> bool:
	return str(stored("council", "on")) != "off"


static func set_council(on: bool) -> void:
	store("council", "on" if on else "off")


static func council_seen() -> Array:
	var v: Variant = stored("council_seen", [])
	return (v as Array).filter(func(x): return typeof(x) == TYPE_STRING) if typeof(v) == TYPE_ARRAY else []


static func council_dismiss(id: String) -> void:
	var seen := council_seen()
	if id not in seen:
		seen.append(id)
	store("council_seen", seen)


static func council_reset() -> void:
	store("council_seen", [])


## The council's lessons (GameLessons): whether the advisors offer them as the player meets something new, and the lessons read or
## turned down for good. `lessons_later` (never stored) are the ones put off with Not now, asked again only after the game restarts.
static var lessons_later: Array = []


static func lessons_on() -> bool:
	return str(stored("lessons", "on")) != "off"


static func set_lessons(on: bool) -> void:
	store("lessons", "on" if on else "off")


static func lessons_seen() -> Array:
	var v: Variant = stored("lessons_seen", [])
	return (v as Array).filter(func(x): return typeof(x) == TYPE_STRING) if typeof(v) == TYPE_ARRAY else []


static func lesson_seen(id: String) -> void:
	var seen := lessons_seen()
	if id not in seen:
		seen.append(id)
	store("lessons_seen", seen)


## Whether the world's intro (GameLessons.intro) has been shown: once for the install, on the first life screen of a new house.
static func intro_seen() -> bool:
	return str(stored("intro_seen", "no")) == "yes"


static func set_intro_seen(seen: bool) -> void:
	store("intro_seen", "yes" if seen else "no")


static func lessons_reset() -> void:
	store("lessons_seen", [])
	set_intro_seen(false)
	lessons_later = []


static func set_tutorial(on: bool) -> void:
	store("tutorial", "on" if on else "off")


## Whether the goal arrow shows (the minimap's edge, the arrow over the world, the goal line and the world map's marker; GameGoal).
## On until the player switches it off in the menu. A damaged value reads as on.
static func goal_on() -> bool:
	return str(stored("goal_arrow", "on")) != "off"


static func set_goal(on: bool) -> void:
	store("goal_arrow", "on" if on else "off")


## Whether New game and Continue open the 2D open world at once (the map), rather than the life screen's text and buttons.
## On unless the player has chosen the life screen in the menu; either way "Walk the world" and Back go between them.
static func open_world_first() -> bool:
	return str(stored("start_in", "world")) != "life"


static func set_open_world_first(on: bool) -> void:
	store("start_in", "world" if on else "life")


## Whether the game opens straight into the house played last instead of on the title. Off unless the player switches it on; what it opens
## (the map or the life screen) is `open_world_first`'s to say.
static func open_last_game() -> bool:
	return str(stored("open_last", "off")) == "on"


static func set_open_last_game(on: bool) -> void:
	store("open_last", "on" if on else "off")


## Whether the game keeps a log of its errors in memory for an error report (GameErrorLog). Off until the player
## switches it on in the menu: nothing about a session is remembered unless they ask.
static func error_log_on() -> bool:
	return str(stored("error_log", "off")) == "on"


static func set_error_log(on: bool) -> void:
	store("error_log", "on" if on else "off")


## The language the text is shown in (GameLocale): the game's own until another is chosen. A stored one the game
## does not know reads as the game's own.
static func locale() -> String:
	var v: Variant = stored("locale", "")
	return str(v) if typeof(v) == TYPE_STRING and GameLocale.ids().has(str(v)) else GameLocale.source()


static func set_locale(id: String) -> bool:
	return GameLocale.ids().has(id) and store("locale", id)


static func save_settings() -> bool:
	var cf := ConfigFile.new()
	cf.load(path)
	var sc := get_scale()
	cf.set_value("ui", "scale", "auto" if auto_scale else sc)
	cf.set_value("ui", "touch_layout", get_touch_layout())
	return cf.save(path) == OK


static func get_scale() -> float:
	if scale < 0.0:
		var v: Variant = stored("scale", "auto")
		if typeof(v) == TYPE_FLOAT or typeof(v) == TYPE_INT:
			auto_scale = false
			scale = nearest(float(v))
		else:   # "auto", no file, or a damaged value: follow the screen
			auto_scale = true
			scale = auto_value()
	return scale


## A step the player chose: it stays, whatever the screen.
static func set_scale(s: float) -> void:
	auto_scale = false
	scale = nearest(s)
	save_settings()


## The menu's Auto: the text size follows the screen again.
static func set_auto(win: Window = null) -> void:
	auto_scale = true
	scale = auto_value(win)
	save_settings()


## The screen's density in dots an inch, or 0 where it is not known (headless runs).
static func screen_dpi() -> int:
	if force_dpi >= 0:
		return force_dpi
	if DisplayServer.get_name() == "headless":
		return 0
	return DisplayServer.screen_get_dpi()


## The step Auto picks for a window. The stretch already fits the screen's 1280 by 720 to the window's pixels; this
## sizes the text to the window's real size in inches, so a phone (a few inches tall) gets larger text than a monitor.
## Where the density is not known or not believable (`auto_min_dpi`), it is the device's default (phones 125%).
static func auto_value(win: Window = null) -> float:
	var dpi := screen_dpi()
	if dpi < int(setting("auto_min_dpi")):
		return nearest(default_scale())
	var px := Vector2(win.size) if win != null else Vector2(DisplayServer.window_get_size())
	if px.x <= 0.0 or px.y <= 0.0:
		return nearest(default_scale())
	# The height in inches that the base 720 lines span once the stretch has fitted them to the window.
	var inches := minf(px.x * 720.0 / 1280.0, px.y) / float(dpi)
	var want := float(setting("auto_inches_mobile" if is_mobile() else "auto_inches_desktop")) / inches
	return nearest(clampf(want, float(setting("auto_scale_min")), float(setting("auto_scale_max"))))


## The window changed size (or moved to another screen): with Auto on, the step it now picks. True when it changed.
static func refresh_auto(win: Window) -> bool:
	if not auto_scale or screen_dpi() < int(setting("auto_min_dpi")):
		return false
	var v := auto_value(win)
	if is_equal_approx(v, scale):
		return false
	scale = v
	return true


## On a computer the first window is sized to the screen (`window_screen_share` of it, in the game's shape, centred)
## rather than a fixed 1280 by 720 that is a postage stamp on a large monitor. Not on phones, fullscreen or headless.
static func fit_window(win: Window) -> void:
	if is_mobile() or DisplayServer.get_name() == "headless" or win.mode != Window.MODE_WINDOWED:
		return
	if Engine.has_method("is_embedded_in_editor") and bool(Engine.call("is_embedded_in_editor")):
		return
	var screen := DisplayServer.window_get_current_screen()
	var usable := DisplayServer.screen_get_usable_rect(screen)
	if usable.size.x <= 0 or usable.size.y <= 0:
		return
	var size := fit_size(Vector2(usable.size), win.size)
	if size == win.size:
		return
	win.size = size
	win.position = usable.position + (usable.size - win.size) / 2


## The window size for a usable screen area: `window_screen_share` of it, in the 16:9 shape of the base 1280 by 720.
## It only grows the window: where that share is no larger than `current` (a small screen), `current` is kept.
static func fit_size(usable: Vector2, current := Vector2i.ZERO) -> Vector2i:
	var want := usable * float(setting("window_screen_share"))
	var aspect := 1280.0 / 720.0
	if want.x / want.y > aspect:
		want.x = want.y * aspect
	else:
		want.y = want.x / aspect
	if int(want.x) <= current.x or int(want.y) <= current.y:
		return current
	return Vector2i(int(want.x), int(want.y))


static func apply(win: Window) -> void:
	win.content_scale_factor = get_scale()


static func touch_layouts() -> Array:
	return ["auto", "on", "off"]


static func get_touch_layout() -> String:
	if touch_layout == "":
		var t := str(stored("touch_layout", "auto"))   # files from before the setting have no key
		touch_layout = t if t in touch_layouts() else "auto"
	return touch_layout


static func set_touch_layout(t: String) -> void:
	touch_layout = t if t in touch_layouts() else "auto"
	save_settings()


## Laid out for fingers: bigger buttons and "tap" / "hold" in the help text. Auto means phones and
## tablets only: a laptop with a touch screen keeps the desktop layout unless the player turns it on
## (its long-press hints work either way, see TouchHint).
static func touch() -> bool:
	if force_touch >= 0:
		return force_touch == 1
	match get_touch_layout():
		"on":
			return true
		"off":
			return false
	return is_mobile()


## A finger can reach the screen, whatever the layout.
static func touch_screen() -> bool:
	if is_mobile():
		return true
	return force_touchscreen == 1 if force_touchscreen >= 0 else DisplayServer.is_touchscreen_available()


## The least height a button may have: a fingertip on touch screens, as designed elsewhere.
static func tap_h(h: float) -> float:
	return maxf(h, float(setting("touch_target_px"))) if touch() else h


## The room the screens have, in UI units: the window at the current scale, less the safe area.
static func room(n: CanvasItem) -> Vector2:
	return n.get_viewport_rect().size - insets.position - insets.size


## Too narrow for side-by-side columns at their full width.
static func compact(n: CanvasItem) -> bool:
	return room(n).x < float(setting("compact_width"))
