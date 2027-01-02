## Root of the playable game: owns the dynasty and swaps screens. Screens sit inside `frame`, which
## keeps clear of a phone's notch and rounded corners; the touch-hint helper and the app's
## lifecycle (save on pause, Android back) live here too.
extends Control

const Kit := preload("res://ui/play/ui_kit.gd")
const UiSettings := preload("res://ui/play/ui_settings.gd")
const Rumble := preload("res://ui/play/rumble.gd")
const TouchHint := preload("res://ui/play/touch_hint.gd")
const MenuPanel := preload("res://ui/play/menu_panel.gd")
const ReportPanel := preload("res://ui/play/report_panel.gd")
const UiSkin := preload("res://ui/play/ui_skin.gd")
const ControlsPanel := preload("res://ui/play/controls_panel.gd")
const PadFocus := preload("res://ui/play/pad_focus.gd")
const WindowMode := preload("res://ui/play/window_mode.gd")
const GraphicsSettings := preload("res://ui/play/graphics_settings.gd")
const WorldInput := preload("res://ui/play/world_input.gd")
const Sound := preload("res://ui/play/sound.gd")
const TitleScreen := preload("res://ui/play/title_screen.gd")
const LifeScreen := preload("res://ui/play/life_screen.gd")
const BattleView := preload("res://ui/play/battle_view.gd")
const SuccessionScreen := preload("res://ui/play/succession_screen.gd")
const DeathPanel := preload("res://ui/play/death_panel.gd")
const EndingScreen := preload("res://ui/play/ending_screen.gd")
const SaveCopies := preload("res://ui/play/save_copies.gd")
const WorldOpening := preload("res://ui/play/world_opening.gd")
const WorldAhead := preload("res://ui/play/world_ahead.gd")
const LoadingCover := preload("res://ui/play/loading_cover.gd")
const SandboxScreen := preload("res://ui/play/sandbox_screen.gd")
const Toast := preload("res://ui/play/toast.gd")
const SaveIcon := preload("res://ui/play/save_icon.gd")
const ModsPanel := preload("res://ui/play/mods_panel.gd")
const FreeSpot := preload("res://ui/play/free_spot.gd")
var save_icon: Control   # the "Saved" icon (watches the dynasty in use)

var dynasty: GameDynasty
var slot := 1   # the save slot in use (GameSaves); GameDynasty.save_path is its file
var stage_opening := false   # the open world opens behind a loading screen (main.gd; never in a test, which wants it at once)
var opening_world: Control = null   # that loading screen while it is up (WorldOpening)
var ahead: Node = null   # works out the world that is likely to be opened next while the title is up (WorldAhead; only with `stage_opening`)
var _look := ""   # which world is to be begun on: "save", "new" or none
var _next_seed := -1   # the seed the next house founded without one gets, once its world is being worked out
var boot_in_world := false   # set by main.gd for the real game: a launch may go straight into the last game, for a player who asked for it (see _ready)
var just_deleted := false   # a game was deleted on the title that is up (or before it was laid out again): it offers Undo
var closed_badly := false   # the last session ended without warning (GameSessionMark): the title offers a report
var hunt_stopped := false   # the player pressed Stop: auto-battle's run of hunts ends after this fight
var current: Control
var report_button: Button   # on every screen, over the panels: Report a problem (the report holds the save, a fight in progress included)
var _report: Control        # the report panel while it is open
var bg: ColorRect
var frame: Control
var hints: Node
var pad: Node   # menus by gamepad and keyboard (PadFocus)
var sound: Node   # cues and music (Sound): the screens ask it, it never touches the dynasty
var death_panel_on := true   # an heir's death is told (DeathPanel) before the succession screen; tests of the succession screen turn it off
var _death_seen := -1   # the generation whose death summary has been shown, so carrying on (and a screen laid out again) goes straight to the succession
var _stung := ""   # the death or ending the sting has already played for, so a screen laid out again is quiet
var safe_override := Rect2i()   # tests and screenshots: a pretend safe area, in window pixels
var _safe_seen := Rect2i()
var _safe_check := 0.0
var _report_check := 0.0


func _ready() -> void:
	var mods_check := GameMods.boot()   # a set of mods not yet checked is checked before anything plays (GameMods)
	GameData.load_all()
	GameSaves.base = GameDynasty.save_path   # slot 1 is the file the game already saved to
	use_slot(maxi(1, GameSaves.newest()))   # start on the slot played last
	UiSettings.fit_window(get_window())   # a computer's first window is sized to its screen
	WindowMode.apply(get_window())   # and fills it for a player who chose full screen
	UiSettings.apply(get_window())
	get_window().title = GameProduct.window_title()
	GraphicsSettings.apply()
	GameLocale.set_locale(UiSettings.locale())
	WorldInput.install()   # the open world's actions: nothing reads them until there is a sandbox screen
	GameErrorFile.install()   # every error is written to user://crash_errors.txt as it happens, for a crash report
	if UiSettings.error_log_on():   # only for a player who asked for it (the menu's Error log)
		GameErrorLog.install()
	closed_badly = GameSessionMark.begin(session_mark_path())
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	theme = Kit.tooltip_theme()   # tooltips are opaque, so what is under them never shows through the words
	bg = ColorRect.new()
	bg.color = Kit.BG
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	pad = PadFocus.new()   # before the screens, so a screen's own Escape handling comes first
	pad.app = self
	add_child(pad)
	sound = Sound.new()
	sound.app = self
	add_child(sound)
	frame = Control.new()
	frame.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(frame)
	hints = TouchHint.new()
	add_child(hints)
	save_icon = SaveIcon.new()
	add_child(save_icon)
	_make_report_button()
	get_viewport().size_changed.connect(apply_safe_area)
	get_viewport().size_changed.connect(_follow_screen)
	apply_safe_area()
	# A launch comes to the title: continue, begin a new game, or delete one. The real game (main.gd) goes straight on with the last game
	# when the player asked for that (the options' Open straight into my last game), a house is saved and the last session ended properly
	# (after a bad close the title offers the error report first). For a house that cannot be loaded, the title.
	if bool(mods_check["restart"]):   # the set was turned off: every system has read its data, so start again without it
		if GameMods.restart(get_tree()):
			return
		var mp := ModsPanel.new()
		mp.app = self
		mp.must_restart = true
		add_child(mp)
		return
	if boot_in_world and UiSettings.open_last_game() and not closed_badly and GameSaves.newest() > 0:
		continue_game(UiSettings.open_world_first(), true)
	if current == null:
		show_title()


## Insets the screens by the display's safe area (phones only, where the game fills the screen; a
## desktop window has none).
func apply_safe_area() -> void:
	var win := get_window()
	var safe := safe_override
	if safe.size == Vector2i.ZERO:
		safe = DisplayServer.get_display_safe_area() if UiSettings.is_mobile() else Rect2i()
	_safe_seen = safe
	var m := Rect2()
	if safe.size.x > 0 and safe.size.y > 0 and win.size.x > 0:
		var to_ui := get_viewport_rect().size.x / float(win.size.x)
		var left := maxf(0.0, float(safe.position.x))
		var top := maxf(0.0, float(safe.position.y))
		var right := maxf(0.0, float(win.size.x - safe.end.x))
		var bottom := maxf(0.0, float(win.size.y - safe.end.y))
		m = Rect2(Vector2(left, top) * to_ui, Vector2(right, bottom) * to_ui)
	UiSettings.insets = m
	frame.offset_left = m.position.x
	frame.offset_top = m.position.y
	frame.offset_right = -m.size.x
	frame.offset_bottom = -m.size.y


## Turning a phone end over moves the notch to the other side without resizing the window.
func _process(delta: float) -> void:
	_look_now()
	_report_check += delta
	if _report_check >= 0.2:
		_report_check = 0.0
		place_report()
	if not UiSettings.is_mobile() or safe_override.size != Vector2i.ZERO:
		return
	_safe_check += delta
	if _safe_check >= 0.5:
		_safe_check = 0.0
		if DisplayServer.get_display_safe_area() != _safe_seen:
			apply_safe_area()


func _swap(screen: Control) -> void:
	hints.hide_hint()
	sound.quiet()   # the panes of the old screen closing and the new one's opening are not heard
	if current != null:
		frame.remove_child(current)
		current.queue_free()
	current = screen
	screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	frame.add_child(screen)
	if opening_world != null and is_instance_valid(opening_world):
		if opening_world.screen == screen:
			frame.move_child(opening_world, -1)   # (the loading screen stays over the world it is making)
		else:
			opening_world.queue_free()   # (another screen came first)
			opening_world = null
	place_report.call_deferred()


## Points saving and loading at a slot: new games, Continue and every autosave use its file from now on.
func use_slot(n: int) -> void:
	slot = clampi(n, 1, GameSaves.slots())
	GameDynasty.save_path = GameSaves.path_for(slot)


## From a game to the title: the house is saved as it stands first, since nothing of it is written once the title is up.
func leave_to_title() -> void:
	if current != null and current.has_method("_save"):
		current._save()   # (the open world: where the heir stands too)
	else:
		autosave()
	just_deleted = false
	show_title()


func show_title() -> void:
	Toast.history.clear()   # the news of the last house is not the next one's
	var s := TitleScreen.new()
	s.app = self
	_swap(s)
	look_ahead()
	_stung = ""
	sound.music(Sound.track_for(null))


func new_game(p_name: String, class_id: String, bloodline: String, p_seed: int, race_id: String = "human", p_sex: String = GameSex.MALE, p_subclass: String = "", p_hard: Dictionary = {}, open_world: bool = false, p_legacy: Dictionary = {}, p_creative: Dictionary = {}) -> void:
	if _land_busy():
		LoadingCover.hold(frame, _shores_text(), new_game.bind(p_name, class_id, bloodline, p_seed, race_id, p_sex, p_subclass, p_hard, open_world, p_legacy, p_creative), func(): return not _land_busy())
		return
	_drop_ahead()
	just_deleted = false
	_next_seed = -1
	dynasty = GameDynasty.new_game(p_seed, p_name, class_id, bloodline, race_id, p_sex, p_subclass, p_hard, p_creative if GameCreative.conflict(p_hard, p_legacy) == "" else {})
	GameLegacyPlay.apply_founding(dynasty, p_legacy)   # a challenge or a New Game+ (GameLegacyPlay), nothing otherwise
	save_icon.watch(dynasty)
	dynasty.save_to_disk()
	show_state()
	if open_world:
		_open_world_first()


func continue_game(open_world: bool = false, booting: bool = false) -> void:
	if _land_busy():
		LoadingCover.hold(frame, _shores_text(), continue_game.bind(open_world, booting), func(): return not _land_busy())
		return
	_drop_ahead()
	var d := GameDynasty.load_from_disk()
	if d == null:
		return
	if booting and d.battle != null:
		return   # a launch never drops the player into a fight that was left open: the title comes first, and Continue resumes it
	dynasty = d
	var mods_line := GameMods.differs(d.mods)   # saved with other mods than are in play now: say so once, in the journal
	if mods_line != "":
		d._say(GameMods.text("save_differs", {"line": mods_line}))
	just_deleted = false
	save_icon.watch(dynasty)
	show_state()
	if open_world:
		_open_world_first()


## While the title is up, the world likely to be opened next is worked out behind it (WorldAhead): the newest save's, or with `founding` (the
## form of a new house) that of the seed it will get (`next_seed`). Only in the real game.
func look_ahead(founding: bool = false) -> void:
	if stage_opening and GameFarPlaces.threaded():
		_look = "new" if founding or GameSaves.newest() <= 0 else "save"


## A frame after it is asked for, and not while a worker is at the shores of the world asked for before.
func _look_now() -> void:
	if _look == "" or _land_busy() or opening_world != null or not current is TitleScreen:
		return
	var founding := _look == "new"
	_look = ""
	if ahead == null:
		ahead = WorldAhead.new()
		add_child(ahead)
	ahead.finish()   # (reading a house puts its world in force: no worker may be at another)
	var house: GameDynasty = null
	if founding:
		house = GameDynasty.new_game(next_seed(), "", "warrior", "faetouched")
	else:
		house = GameSaves.load_file(GameSaves.path_for(GameSaves.newest()))
	ahead.want(house)


## The seed a house founded without one gets.
func next_seed() -> int:
	if _next_seed < 0:
		_next_seed = int(Time.get_unix_time_from_system()) % 1000000
	return _next_seed


func _land_busy() -> bool:
	return ahead != null and ahead.busy()


func _drop_ahead() -> void:
	_look = ""
	if ahead != null:
		ahead.finish()
		ahead.queue_free()
		ahead = null


func _shores_text() -> String:
	return str(LoadingCover.words()["steps"]["shores"])


## Opens the 2D open world over the life, for a house that is in its life (not mid-fight, between heirs or at the saga's end: those
## screens come first). The title's New game and Continue ask for it when the menu's Start in says the open world.
func _open_world_first() -> void:
	if dynasty != null and dynasty.battle == null and dynasty.state == "life":
		show_sandbox()


## The menu's Start in: whether New game and Continue open the open world or the life screen.
func set_open_world_first(on: bool) -> void:
	UiSettings.set_open_world_first(on)


## The menu's Open straight into my last game: whether a launch skips the title.
func set_open_last_game(on: bool) -> void:
	UiSettings.set_open_last_game(on)


## The open world (roadmap items 39 and 51): the sandbox screen over the life. Its Menu (Escape) opens the family's screens as popups over the map; "The text screen" returns to the state's screen.
## In the real game (`stage_opening`) a loading screen stands over it while its towns, land and first view are made (WorldOpening); `at_once`,
## and in every test, it is made whole before this returns.
func show_sandbox(at_once: bool = false) -> void:
	if opening_world != null and is_instance_valid(opening_world) and not at_once:
		return   # (it is on its way)
	_drop_ahead()   # (from here the land is the opening's)
	if stage_opening and not at_once and GameFarPlaces.threaded():
		opening_world = WorldOpening.new()
		opening_world.app = self
		opening_world.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		frame.add_child(opening_world)
		return
	var s := SandboxScreen.new()
	s.app = self
	_swap(s)


## Show the screen that matches the dynasty's current state.
func show_state() -> void:
	GameChunkStream.wait_shores()   # (a screen may ask something of the land: not while a worker makes it)
	if dynasty.battle == null and dynasty.state == "life":
		GameTitles.announce(dynasty)   # titles earned since the last screen are told in the journal
	if dynasty.battle != null:
		var b := BattleView.new()
		b.app = self
		_swap(b)
	elif dynasty.state == "succession" and death_panel_on and _death_seen != dynasty.gen and GameDeath.has_death(dynasty):
		var dp := DeathPanel.new()
		dp.app = self
		dp.on_carry = func():
			_death_seen = dynasty.gen
			show_state()
		_swap(dp)
	elif dynasty.state == "succession":
		var s := SuccessionScreen.new()
		s.app = self
		_swap(s)
	elif dynasty.state == "ended":
		var e := EndingScreen.new()
		e.app = self
		_swap(e)
	else:
		var l := LifeScreen.new()
		l.app = self
		_swap(l)
	_sound_state()


## The music of where the dynasty is (its Age, a fight), and a sting the first time a death or the saga's
## end is shown. Sound only: nothing here changes the dynasty.
func _sound_state() -> void:
	sound.music_here(dynasty)
	var sting := Sound.sting_for(dynasty.state) if dynasty.battle == null else ""
	var key := "%s:%d" % [dynasty.state, dynasty.gen] if sting != "" else ""
	if key != "" and key != _stung:
		sound.cue(sting)
	_stung = key


## Saves the house being played. Not on the title: the house last played is still in memory there, while the slot in use may by then be
## another house's, or one whose game was just deleted.
func autosave() -> void:
	if dynasty != null and not current is TitleScreen:
		dynasty.save_to_disk()


# ---------------------------------------------------------------- menu, UI scale and touch layout

func menu_mode() -> String:
	if current is TitleScreen or dynasty == null:
		return "title"
	return "battle" if dynasty.battle != null else "game"


func open_menu() -> Control:
	var m: Control = MenuPanel.new()
	m.app = self
	current.add_child(m)
	return m


func set_ui_scale(s: float) -> void:
	UiSettings.set_scale(s)
	UiSettings.apply(get_window())
	apply_safe_area()
	_relayout()


## The menu's Auto text size: it follows the screen from now on.
func set_ui_scale_auto() -> void:
	UiSettings.set_auto(get_window())
	UiSettings.apply(get_window())
	apply_safe_area()
	_relayout()


## The window was resized: with Auto on, the text size follows it (only when the step it picks changes).
func _follow_screen() -> void:
	if UiSettings.refresh_auto(get_window()):
		UiSettings.apply(get_window())
		apply_safe_area()
		_relayout_resized.call_deferred()   # not inside the resize itself
	_show_window_mode()


## The options' Window row, the full screen key and Alt+Enter: the window fills the screen, or goes back to the size it had.
func set_fullscreen(on: bool) -> void:
	WindowMode.set_full(get_window(), on)
	_show_window_mode()


## The options show the window as it is (the row alone: nothing else on them changes with it).
func _show_window_mode() -> void:
	var m := _open_menu()
	if m != null:
		m.refresh_window()


## The options, if they are open over the screen.
func _open_menu() -> Control:
	if current != null:
		for c in current.get_children():
			if c is MenuPanel and not c.is_queued_for_deletion():
				return c
	return null


## The full screen key works on every screen. (A panel waiting for a key to bind comes first: children read a key before this does.)
func _input(event: InputEvent) -> void:
	if WindowMode.asked(event, get_viewport().gui_get_focus_owner() is LineEdit):
		get_viewport().set_input_as_handled()
		set_fullscreen(not WindowMode.is_full(get_window()))


## The menu's Touch layout: "auto" (phones and tablets), "on" or "off".
func set_touch_layout(t: String) -> void:
	UiSettings.set_touch_layout(t)
	_relayout()


## The menu's accessibility options (colour-blind colours, high contrast, reduced motion): the choice is
## stored, then the screen is laid out again so the colours and motion follow it.
func set_access(key: String, on: bool) -> void:
	UiSettings.set_access(key, on)
	_relayout()


## The menu's Controller rumble; a pad in use shakes once at the new strength.
func set_rumble(id: String) -> void:
	Rumble.set_strength(id)
	Rumble.feel("test")
	_relayout()


func set_palette(id: String) -> void:
	UiSettings.set_palette(id)
	_relayout()


## The menu's Language (shown once there is more than one to offer).
func set_locale(id: String) -> void:
	if UiSettings.set_locale(id):
		GameLocale.set_locale(id)
	_relayout()


## The menu's Graphics: a quality preset, and the battery saver over it.
func set_graphics(id: String) -> void:
	GraphicsSettings.set_preset(id)
	GraphicsSettings.apply()
	_relayout()


## The menu's World view: the open world drawn from above ("top") or in 2.5D ("25d"). The open world follows it at once.
func set_world_view(id: String) -> void:
	GraphicsSettings.set_world_view(id)
	_relayout()


func set_battery_saver(on: bool) -> void:
	GraphicsSettings.set_battery_saver(on)
	GraphicsSettings.apply()
	_relayout()


## The menu's Sound effects, Music and Ambience rows: "off", or a volume step, for `kind` ("sound", "music" or "ambience").
func set_sound(kind: String, id: String) -> void:
	Sound.choose(kind, id)
	sound.refresh()
	_relayout()


## The menu's Error log: whether the game remembers its errors for a report. Off forgets what it had.
func set_error_log(on: bool) -> void:
	UiSettings.set_error_log(on)
	if on:
		GameErrorLog.install()
	else:
		GameErrorLog.remove()
	_relayout()


## The menu's Report a problem: what a report holds, a note, and the report to copy or save. Nothing is sent.
func open_controls() -> Control:
	var c: Control = ControlsPanel.new()
	current.add_child(c)
	return c


func open_report() -> Control:
	if _report != null and is_instance_valid(_report) and not _report.is_queued_for_deletion():
		return _report   # one at a time, whichever button asked
	var r: Control = ReportPanel.new()
	r.app = self
	add_child(r)   # over every screen and panel, whatever is open
	r.z_index = 100
	_report = r
	if report_button != null:
		report_button.visible = false
		r.tree_exited.connect(func():
			if is_inside_tree():
				place_report.call_deferred())
	return r


## The small Report button the screens have (title, life, fight, open world and its pause screen), a parchment tab a little faint until looked for,
## as tall as a touch target on a phone, and set in a corner where no control is (place_report). It takes no focus: a keyboard or a pad
## reaches the same report through the menus' Report a problem.
func _make_report_button() -> void:
	report_button = Button.new()
	report_button.text = "Report"
	report_button.name = "ReportButton"
	report_button.focus_mode = Control.FOCUS_NONE
	report_button.flat = false   # (a flat button draws no tab)
	report_button.add_theme_font_size_override("font_size", 12)
	report_button.z_index = 50
	report_button.custom_minimum_size = Vector2(56, UiSettings.tap_h(22))
	report_button.set_anchors_preset(Control.PRESET_TOP_LEFT)
	report_button.pressed.connect(func(): open_report())
	add_child(report_button)
	place_report.call_deferred()


## Moves the Report button to the first corner of the screens (bottom right, top right, bottom left, top left) that no visible button
## overlaps, nor a window that is a scroll (Kit.scroll_sheet), and hides it while the report is open or when every corner is taken (a phone's
## window reaches them all; the menus' Report a problem is always there).
func place_report() -> void:
	if report_button == null or not is_inside_tree():
		return
	if _report != null and is_instance_valid(_report) and not _report.is_queued_for_deletion():
		report_button.visible = false
		return
	_dress_report()
	report_button.custom_minimum_size = Vector2(56, UiSettings.tap_h(22))
	var sz := report_button.get_combined_minimum_size()
	report_button.size = sz
	var area := Rect2(UiSettings.insets.position, UiSettings.room(self))
	var gap := 2.0
	var spots: Array = [
		Rect2(area.end - sz - Vector2(gap, gap), sz),
		Rect2(Vector2(area.end.x - sz.x - gap, area.position.y + gap), sz),
		Rect2(Vector2(area.position.x + gap, area.end.y - sz.y - gap), sz),
		Rect2(area.position + Vector2(gap, gap), sz)]
	var i := FreeSpot.first_free(spots, FreeSpot.button_rects(self, [report_button]))
	report_button.visible = i >= 0
	if i >= 0:
		report_button.position = (spots[i] as Rect2).position


var _report_look := ""   # the palette and pixel size the tab was last dressed in


## The Report tab as a small parchment plate with ink words (the accessible palette's too), lit under the mouse or a finger.
func _dress_report() -> void:
	var look := "%s|%d" % [UiSkin.variant(), UiSkin.pixel()]
	if look == _report_look:
		return
	_report_look = look
	report_button.modulate.a = 1.0 if UiSettings.high_contrast() else 0.85
	for state in ["normal", "hover", "pressed"]:
		var back: StyleBoxTexture = UiSkin.plate_box(state != "normal").duplicate()
		back.content_margin_left = 2.0 * UiSkin.pixel() + 3.0   # (clear of the plate's edge, whatever size its pixels are drawn at)
		back.content_margin_right = 2.0 * UiSkin.pixel() + 3.0
		back.content_margin_top = 2.0
		back.content_margin_bottom = 2.0
		report_button.add_theme_stylebox_override(state, back)
	report_button.add_theme_color_override("font_color", UiSkin.pal("ink"))
	for state in ["hover", "pressed", "hover_pressed"]:
		report_button.add_theme_color_override("font_%s_color" % state, UiSkin.pal("crimson_dk"))


## The menu's Tutorial tips: whether the first-heir tips show.
func set_tutorial(on: bool) -> void:
	UiSettings.set_tutorial(on)
	_relayout()


## The menu's Goal arrow: whether the arrow, the goal line and the map's marker show.
func set_save_copies(on: bool) -> void:
	SaveCopies.set_on(on)
	if on:
		SaveCopies.keep()
	_relayout()


func set_goal(on: bool) -> void:
	UiSettings.set_goal(on)
	_relayout()


## The screens laid out again because the window's size changed the text size (full screen, or a window dragged larger): the options come
## back only if they were open, and the open world is paused only if something open over it held it still.
func _relayout_resized() -> void:
	var menu := _open_menu() != null
	var paused: bool = current is SandboxScreen and current._modal_open()
	_relayout(menu, paused or menu)


## The screens laid out again after a setting changed, with the menu open on top as before.
func _relayout(menu: bool = true, paused: bool = true) -> void:
	# A fight is laid out again in place (rebuilding it would lose its log); other screens are
	# rebuilt at the new size.
	if current is SandboxScreen:   # the open world: rebuilt at the new size, paused, with the options on top
		current._save()
		show_sandbox(true)
		if paused:
			current.open_pause()
		if menu:
			open_menu()
		return
	if menu_mode() == "battle":
		current.relayout()
		for c in current.get_children():
			if c is MenuPanel:
				c.queue_free()
	elif menu_mode() == "title":
		show_title()
	else:
		show_state()
	if menu:
		open_menu()


# ---------------------------------------------------------------- lifecycle

## Where the session mark is kept: beside the settings file.
func session_mark_path() -> String:
	return UiSettings.path.get_base_dir().path_join("session.mark")


func _exit_tree() -> void:
	GameSessionMark.end(session_mark_path())


func _notification(what: int) -> void:
	match what:
		NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_WM_CLOSE_REQUEST:
			autosave()
			SaveCopies.keep()   # (Android: outside the game's folder, where an uninstall leaves them)
			GameSessionMark.end(session_mark_path())   # from here the system may kill the app without a word: that is not a crash
		NOTIFICATION_APPLICATION_RESUMED:
			GameSessionMark.begin(session_mark_path())
		NOTIFICATION_APPLICATION_FOCUS_OUT:
			if UiSettings.is_mobile():
				autosave()
		NOTIFICATION_WM_GO_BACK_REQUEST:
			go_back()


## Android's back button: drop a hint, step back inside the screen (an aim, a spell list), close
## the topmost panel, or else open the menu. It never quits the game.
func go_back() -> String:
	if hints.is_showing():
		hints.hide_hint()
		return "hint"
	if current.has_method("back") and current.back():
		return "screen"
	if _report != null and is_instance_valid(_report) and not _report.is_queued_for_deletion():
		_report.queue_free()
		return "closed"
	var top := _top_closable(current)
	if top != null:
		(top.get_meta("back_close") as Callable).call()
		return "closed"
	if current.has_method("open_pause"):   # the open world has a pause screen of its own
		current.open_pause()
		return "menu"
	open_menu()
	return "menu"


## The last-opened panel that the back button may close, the innermost when panels open panels.
func _top_closable(n: Node) -> Control:
	for i in range(n.get_child_count() - 1, -1, -1):
		var c := n.get_child(i)
		if not (c is Control) or c.is_queued_for_deletion() or not (c as Control).visible:
			continue
		var inner := _top_closable(c)
		if inner != null:
			return inner
		if c.has_meta("back_close") and not c.has_meta("pane_hud"):   # the panes that stay up (status, nearby, journal) are not closed by Escape
			return c
		if c.has_meta("modal"):   # waits for an answer: back opens the menu over it instead
			return null
	return null
