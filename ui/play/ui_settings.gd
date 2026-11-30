## Player settings kept apart from the dynasty save, in user://settings.cfg: the UI scale (applied
## as the window's content scale, so every screen grows together) and the touch layout (Auto, the
## default, lays out for fingers on phones and tablets only). Tunables live in data/ui/mobile.json.
extends RefCounted

static var path := "user://settings.cfg"
static var scale := -1.0         # -1 until read from disk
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
	cf.set_value("ui", "scale", get_scale())
	cf.set_value("ui", "touch_layout", get_touch_layout())
	return cf.save(path) == OK


static func get_scale() -> float:
	if scale < 0.0:
		scale = nearest(float(stored("scale", default_scale())))
	return scale


static func set_scale(s: float) -> void:
	scale = nearest(s)
	save_settings()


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
