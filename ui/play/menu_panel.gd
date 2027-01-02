## The options: Sound, Graphics, Access, Controls, Text size, Touch, Autopilot, General and (in a game) Save, one tab each. Opened by the
## life screen's Menu button, the pause screen's and the main menu's Options, or Android's back button when nothing else is open.
## Every page is built once and one is shown, so the screen is never taller than one tab. Back (Escape, the pad's B) closes it.
extends Control

const Kit := preload("res://ui/play/ui_kit.gd")
const UiSettings := preload("res://ui/play/ui_settings.gd")
const Rumble := preload("res://ui/play/rumble.gd")
const Clipboard := preload("res://ui/play/clipboard.gd")
const SaveCopies := preload("res://ui/play/save_copies.gd")
const FilePicker := preload("res://ui/play/file_picker.gd")
const GraphicsSettings := preload("res://ui/play/graphics_settings.gd")
const WindowMode := preload("res://ui/play/window_mode.gd")
const Sound := preload("res://ui/play/sound.gd")
const SkinScreen := preload("res://ui/play/skin_screen.gd")
const UiSkin := preload("res://ui/play/ui_skin.gd")
const MenuKit := preload("res://ui/play/menu_kit.gd")
const Cooldown := preload("res://ui/play/autopilot_cooldown.gd")

const PAGE_ORDER := ["text", "touch", "general", "access", "graphics", "sound", "controls", "autopilot", "save"]

static var last_tab := ""   # the tab the player was on, for the next time the options open

var app: Node
var note: Label
var pages := {}        # tab id -> the page of that tab (all built once; one shows)
var tab_row: HFlowContainer
var tab := ""
var window_row: HBoxContainer   # Windowed / Full screen (null on a phone or the web)


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	set_meta("back_close", func(): queue_free())
	z_index = 20   # above a fight's lists and result, which draw raised
	SkinScreen.apply(self, false)   # parchment and wooden buttons over the dimmed screen it was opened on
	var mode: String = app.menu_mode()
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.6)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	var scroll := ScrollContainer.new()
	scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)
	var center := CenterContainer.new()
	center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.add_child(center)
	var p := PanelContainer.new()
	p.custom_minimum_size = Vector2(minf(560.0, UiSettings.room(self).x - 24.0), 0)
	center.add_child(p)
	Kit.scroll_sheet(self, p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	p.add_child(v)
	var top := HBoxContainer.new()
	v.add_child(top)
	var t := Kit.label(str(MenuKit.data()["options"]["title"]), 22, Kit.ACCENT)
	var rb := SkinScreen.ribbon(t)
	rb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(rb)
	top.add_child(Kit.button("Back", func(): queue_free(), Vector2(100, 34)))
	tab_row = HFlowContainer.new()
	tab_row.add_theme_constant_override("h_separation", 6)
	tab_row.add_theme_constant_override("v_separation", 6)
	v.add_child(tab_row)
	var listed: Array = MenuKit.rows("options").map(func(r): return str(r["id"]))
	for id in PAGE_ORDER:   # the pages sit in the order the options were always built in (the tabs show in the data's order)
		if id not in listed or (id == "save" and mode != "game"):
			continue   # nothing to save on the title or mid-fight
		var pg := VBoxContainer.new()
		pg.add_theme_constant_override("separation", 8)
		pg.visible = false
		pg.name = "Page_" + id
		pages[id] = pg
		v.add_child(pg)

	# Built in the order the options were always listed, each into its tab's page.
	var pg_text: VBoxContainer = pages["text"]
	pg_text.add_child(Kit.label("Text size", 17, Kit.ACCENT))
	var row := HFlowContainer.new()   # five sizes wrap on a narrow screen
	row.add_theme_constant_override("h_separation", 8)
	row.add_theme_constant_override("v_separation", 8)
	pg_text.add_child(row)
	var auto_on := UiSettings.auto_scale
	_choice(row, "Auto (%d%%)" % int(round(UiSettings.get_scale() * 100.0)) if auto_on else "Auto", auto_on, func(): app.set_ui_scale_auto())
	for s in UiSettings.scales():
		var sc: float = s
		_choice(row, "%d%%" % int(round(sc * 100.0)), not auto_on and is_equal_approx(sc, UiSettings.get_scale()), func(): app.set_ui_scale(sc))
	pg_text.add_child(_why("Everything on screen grows together. Auto sizes it to your screen and window, and follows when the window changes; pick a size to keep it. 75% fits more in; 175% and 200% are extra large: lists scroll and some rows stack to fit."))

	var pg_touch: VBoxContainer = pages["touch"]
	pg_touch.add_child(Kit.label("Touch layout", 17, Kit.ACCENT))
	var trow := HBoxContainer.new()
	trow.add_theme_constant_override("separation", 8)
	pg_touch.add_child(trow)
	for tl in UiSettings.touch_layouts():
		var mode_id: String = tl
		_choice(trow, mode_id.capitalize(), mode_id == UiSettings.get_touch_layout(), func(): app.set_touch_layout(mode_id))
	pg_touch.add_child(_why("Fingertip-sized buttons and tap / hold in the help. Auto: on phones and tablets only."))
	if UiSettings.touch() or UiSettings.touch_screen():
		pg_touch.add_child(_why("Hold a finger on anything for its details; a quick tap acts."))

	var pg_gen: VBoxContainer = pages["general"]
	pg_gen.add_child(Kit.label("Tutorial tips", 17, Kit.ACCENT))
	var prow := HBoxContainer.new()
	prow.add_theme_constant_override("separation", 8)
	pg_gen.add_child(prow)
	_choice(prow, "On", UiSettings.tutorial_on(), func(): app.set_tutorial(true))
	_choice(prow, "Off", not UiSettings.tutorial_on(), func(): app.set_tutorial(false))
	pg_gen.add_child(_why("Short tips about what to do next, for a new house's first heir."))
	pg_gen.add_child(Kit.label("Goal arrow", 17, Kit.ACCENT))
	var goalrow := HBoxContainer.new()
	goalrow.name = "GoalArrowRow"
	goalrow.add_theme_constant_override("separation", 8)
	pg_gen.add_child(goalrow)
	_choice(goalrow, "On", UiSettings.goal_on(), func(): app.set_goal(true))
	_choice(goalrow, "Off", not UiSettings.goal_on(), func(): app.set_goal(false))
	pg_gen.add_child(_why("An arrow and a line that say what to do next. The N key sets a goal aside. It never moves you."))

	var pg_access: VBoxContainer = pages["access"]
	pg_access.add_child(Kit.label("Accessibility", 17, Kit.ACCENT))
	var options := [
		["colour_blind", "Colour-blind colours", "Good and bad news in blue and orange, not green and red."],
		["high_contrast", "High contrast", "Quiet text in a brighter grey."],
		["reduced_motion", "Reduced motion", "No sliding or lunging in fights; numbers fade where they are."],
		["plain_font", "Plain font", "Titles, buttons and bars in the usual font, not the pixel font."],
		["sound_captions", "Captions for sounds", "A short line on screen for each sound that matters, even with sound off."],
		["easy_fishing", "No timing when fishing", "Fishing has no timing bar: after the wait, the fish always comes in."],
	]
	for opt in options:
		var key: String = opt[0]
		var on := UiSettings.access_on(key)
		var krow := HBoxContainer.new()
		krow.add_theme_constant_override("separation", 8)
		pg_access.add_child(krow)
		var name_l := Kit.label(opt[1], 15, Kit.TEXT)
		name_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name_l.tooltip_text = opt[2]
		name_l.mouse_filter = Control.MOUSE_FILTER_PASS
		krow.add_child(name_l)
		_choice(krow, "On", on, func(): app.set_access(key, true))
		_choice(krow, "Off", not on, func(): app.set_access(key, false))
		pg_access.add_child(_why(opt[2]))
	pg_access.add_child(Kit.label("Colour-blind palette", 15, Kit.TEXT))
	var palrow := HBoxContainer.new()
	palrow.name = "PaletteRow"
	palrow.add_theme_constant_override("separation", 8)
	pg_access.add_child(palrow)
	for pid in UiSettings.PALETTES:
		var palette_id: String = pid
		_choice(palrow, "Blue and orange" if palette_id == "blue_orange" else "Teal and red", UiSettings.palette() == palette_id, func(): app.set_palette(palette_id))
	pg_access.add_child(_why("Used while Colour-blind colours is on. Blue and orange suit red-green colour blindness; teal and red suit blue-yellow."))
	pg_access.add_child(Kit.label(Rumble.text("title"), 15, Kit.TEXT))
	var rumrow := HBoxContainer.new()
	rumrow.name = "RumbleRow"
	rumrow.add_theme_constant_override("separation", 8)
	pg_access.add_child(rumrow)
	for st in Rumble.data()["strengths"]:
		var strength_id := str(st["id"])
		_choice(rumrow, str(st["name"]), Rumble.strength() == strength_id, func(): app.set_rumble(strength_id))
	pg_access.add_child(_why(Rumble.text("about")))
	if GameLocale.offered().size() > 1:   # nothing to choose until there is a second language
		pg_gen.add_child(Kit.label("Language", 17, Kit.ACCENT))
		var lrow := HBoxContainer.new()
		lrow.add_theme_constant_override("separation", 8)
		pg_gen.add_child(lrow)
		for lid in GameLocale.offered():
			var locale_id: String = lid
			_choice(lrow, GameLocale.name_of(locale_id), locale_id == GameLocale.locale(), func(): app.set_locale(locale_id))

	var pg_gfx: VBoxContainer = pages["graphics"]
	pg_gfx.add_child(Kit.label("Graphics", 17, Kit.ACCENT))
	var grow := HBoxContainer.new()
	grow.add_theme_constant_override("separation", 8)
	pg_gfx.add_child(grow)
	for gid in GraphicsSettings.ids():
		var preset_id: String = gid
		_choice(grow, str(GraphicsSettings.preset_def(preset_id)["name"]), preset_id == GraphicsSettings.preset(), func(): app.set_graphics(preset_id))
	pg_gfx.add_child(_why(str(GraphicsSettings.preset_def(GraphicsSettings.preset())["about"])))
	var brow := HBoxContainer.new()
	brow.add_theme_constant_override("separation", 8)
	pg_gfx.add_child(brow)
	var blabel := Kit.label("Battery saver", 15, Kit.TEXT)
	blabel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	brow.add_child(blabel)
	_choice(brow, "On", GraphicsSettings.battery_saver(), func(): app.set_battery_saver(true))
	_choice(brow, "Off", not GraphicsSettings.battery_saver(), func(): app.set_battery_saver(false))
	pg_gfx.add_child(_why(str(GraphicsSettings.data()["battery_saver"]["about"])))
	pg_gfx.add_child(Kit.label(str(GraphicsSettings.data()["world_view"]["label"]), 17, Kit.ACCENT))
	var vrow := HBoxContainer.new()
	vrow.name = "WorldViewRow"
	vrow.add_theme_constant_override("separation", 8)
	pg_gfx.add_child(vrow)
	for vid in GraphicsSettings.world_views():
		var view_id: String = vid
		_choice(vrow, GraphicsSettings.world_view_name(view_id), view_id == GraphicsSettings.world_view(), func(): app.set_world_view(view_id))
	pg_gfx.add_child(_why(GraphicsSettings.world_view_about(GraphicsSettings.world_view())))
	if WindowMode.available():
		var wtext: Dictionary = GraphicsSettings.data()["window"]
		pg_gfx.add_child(Kit.label(str(wtext["label"]), 17, Kit.ACCENT))
		window_row = HBoxContainer.new()
		window_row.name = "WindowRow"
		window_row.add_theme_constant_override("separation", 8)
		pg_gfx.add_child(window_row)
		refresh_window()
		pg_gfx.add_child(_why(GameText.fill_keys(str(wtext["about"]))))

	var pg_sound: VBoxContainer = pages["sound"]
	var stext: Dictionary = Sound.data()["text"]
	for pair in [["sound", "effects"], ["music", "music"], ["ambience", "ambience"]]:
		var kind: String = pair[0]
		pg_sound.add_child(Kit.label(str(stext[pair[1]]), 17, Kit.ACCENT))
		var srow := HBoxContainer.new()
		srow.add_theme_constant_override("separation", 8)
		pg_sound.add_child(srow)
		_choice(srow, str(stext["off"]), Sound.choice(kind) == "off", func(): app.set_sound(kind, "off"))
		for lid in Sound.level_ids():
			var level_id: String = lid
			_choice(srow, str(Sound.data()["levels"][level_id]["name"]), Sound.choice(kind) == level_id, func(): app.set_sound(kind, level_id))
	pg_sound.add_child(_why(str(stext["about"])))

	pg_gen.add_child(Kit.label("Start in", 17, Kit.ACCENT))
	var wrow := HBoxContainer.new()
	wrow.add_theme_constant_override("separation", 8)
	pg_gen.add_child(wrow)
	_choice(wrow, "Open world", UiSettings.open_world_first(), func(): app.set_open_world_first(true))
	_choice(wrow, "Life screen", not UiSettings.open_world_first(), func(): app.set_open_world_first(false))
	pg_gen.add_child(_why("What New game and Continue open first: the 2D map, or the life screen with its buttons. Walk the world and Back go between them."))
	var last_words: Dictionary = MenuKit.data()["options"]["open_last"]
	var last_head := Kit.label(str(last_words["label"]), 17, Kit.ACCENT)
	last_head.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	pg_gen.add_child(last_head)
	var lrow := HBoxContainer.new()
	lrow.name = "OpenLast"
	lrow.add_theme_constant_override("separation", 8)
	pg_gen.add_child(lrow)
	_choice(lrow, "On", UiSettings.open_last_game(), func(): app.set_open_last_game(true))
	_choice(lrow, "Off", not UiSettings.open_last_game(), func(): app.set_open_last_game(false))
	pg_gen.add_child(_why(str(last_words["about"])))
	pg_gen.add_child(Kit.label("Problems", 17, Kit.ACCENT))
	var erow := HBoxContainer.new()
	erow.add_theme_constant_override("separation", 8)
	pg_gen.add_child(erow)
	var elabel := Kit.label("Error log", 15, Kit.TEXT)
	elabel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	erow.add_child(elabel)
	_choice(erow, "On", UiSettings.error_log_on(), func(): app.set_error_log(true))
	_choice(erow, "Off", not UiSettings.error_log_on(), func(): app.set_error_log(false))
	pg_gen.add_child(_why("Remembers the game's last errors, for a report. Kept in memory only; nothing is sent."))
	var pg_controls: VBoxContainer = pages["controls"]
	pg_controls.add_child(Kit.label("Controls", 17, Kit.ACCENT))
	pg_controls.add_child(Kit.button("Controls: change the world's keys", func(): app.open_controls(), Vector2(0, 40)))
	pg_controls.add_child(_why("The gamepad's buttons are fixed: A accepts, B goes back, Start opens the pause screen."))
	pg_gen.add_child(Kit.button("Report a problem", func(): app.open_report(), Vector2(0, 40)))

	var pg_auto: VBoxContainer = pages["autopilot"]
	pg_auto.add_child(Kit.label("Autopilot cooldowns", 17, Kit.ACCENT))
	var atext: Dictionary = MenuKit.data()["options"]["autopilot"]
	for id in Cooldown.ids():
		var arow := HBoxContainer.new()
		pg_auto.add_child(arow)
		var al := Kit.label(str(atext[id]), 15, Kit.TEXT)
		al.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		arow.add_child(al)
		var left := Cooldown.remaining(id)
		var state := Kit.label(str(atext["ready"]) if left <= 0.0 else str(atext["left"]) % _clock(left), 15, Kit.good() if left <= 0.0 else Kit.dim())
		arow.add_child(state)
	pg_auto.add_child(_why(str(atext["about"])))

	note = Kit.label("", 14, Kit.good())
	if mode == "game":
		var pg_save: VBoxContainer = pages["save"]
		pg_save.add_child(Kit.button("Save", func():
			app.autosave()
			note.text = "Saved.", Vector2(0, 40)))
		var no_export := GameHardMode.text("no_export") if GameHardMode.ironman(app.dynasty) else ""
		var copy := Kit.button("Copy backup", func():
			app.autosave()
			var text := GameSaves.export_text(app.slot)
			if text.is_empty():
				note.text = "Nothing could be copied."
			else:
				Clipboard.set_text(text)
				note.text = "Backup of slot %d copied. Paste it into a note to keep it." % app.slot, Vector2(0, 40))
		copy.disabled = no_export != ""
		pg_save.add_child(copy)
		var export := Kit.button("Export to file", func():
			app.autosave()
			var slot: int = app.slot
			FilePicker.save("Save the house to a file", GameSaves.file_name(slot), func(path: String):
				if path == "":
					note.text = "Nothing was saved."
					return
				var r := GameSaves.export_file(slot, path)
				note.text = "Saved to %s." % path if r["ok"] else r["error"] + " Copy backup works too."), Vector2(0, 40))
		export.disabled = no_export != ""
		pg_save.add_child(export)
		if SaveCopies.available():
			pg_save.add_child(Kit.label("Copies in Documents", 17, Kit.ACCENT))
			var crow := HBoxContainer.new()
			crow.name = "SaveCopiesRow"
			crow.add_theme_constant_override("separation", 8)
			pg_save.add_child(crow)
			_choice(crow, "On", SaveCopies.on(), func(): app.set_save_copies(true))
			_choice(crow, "Off", not SaveCopies.on(), func(): app.set_save_copies(false))
			pg_save.add_child(_why(SaveCopies.line()))
		if no_export != "":   # an iron-man house: the reason the two buttons are shut
			pg_save.add_child(_why(no_export))
		pg_save.add_child(Kit.button("Title screen", func(): app.leave_to_title(), Vector2(0, 40)))
	elif mode == "battle":
		pages["general"].add_child(_why("The fight is saved as you go: closing the game now reopens it where you left off."))
	v.add_child(note)
	_select(last_tab if pages.has(last_tab) else str(MenuKit.rows("options")[0]["id"]), false)


## The Window row as the window is now; a focus on it stays, on the one in use.
func refresh_window() -> void:
	if window_row == null:
		return
	var full := WindowMode.is_full(get_window())
	if window_row.get_child_count() > 0 and bool(window_row.get_meta("full")) == full:
		return
	var owner := get_viewport().gui_get_focus_owner()
	var held := owner != null and window_row.is_ancestor_of(owner)
	window_row.set_meta("full", full)
	Kit.clear(window_row)
	var names: Dictionary = GraphicsSettings.data()["window"]["names"]
	_choice(window_row, str(names["windowed"]), not full, func(): app.set_fullscreen(false))
	_choice(window_row, str(names["fullscreen"]), full, func(): app.set_fullscreen(true))
	if held:
		(window_row.get_child(1 if full else 0) as Control).grab_focus()


func _why(text: String) -> Label:
	var l := Kit.label(text, 14, Kit.dim())
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l


static func _clock(seconds: float) -> String:
	var s := int(ceil(seconds))
	return "%d:%02d:%02d" % [s / 3600, (s / 60) % 60, s % 60] if s >= 3600 else "%d:%02d" % [s / 60, s % 60]


## Shows one tab's page and marks its button.
func _select(id: String, by_player: bool = true) -> void:
	if not pages.has(id):
		return
	tab = id
	last_tab = id
	for k in pages:
		(pages[k] as Control).visible = k == id
	Kit.clear(tab_row)
	for r in MenuKit.rows("options"):
		var rid := str(r["id"])
		if not pages.has(rid):
			continue
		var b := Kit.button(str(r["label"]), func(): _select(rid), Vector2(0, 36))
		b.name = "Tab_" + rid
		b.toggle_mode = false
		b.set_meta("tab_id", rid)
		if rid == id:
			if UiSkin.screen_active(b):
				b.set_meta("skin_on", true)
			else:
				b.add_theme_stylebox_override("normal", Kit.style(Color("#3d3860"), 6, Kit.ACCENT))
				b.add_theme_color_override("font_color", Kit.ACCENT)
		tab_row.add_child(b)
	if by_player and app != null and app.pad != null and app.pad.on:
		for b in tab_row.get_children():
			if b.get_meta("tab_id") == id:
				(b as Control).grab_focus.call_deferred()   # the focus stays on the tab just chosen


## One of a row of settings buttons, the one in use marked.
func _choice(row: Container, text: String, on: bool, cb: Callable) -> void:
	var b := Kit.button(text, cb, Vector2(100, 40))
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if on and UiSkin.screen_active(b):
		b.set_meta("skin_on", true)   # the crimson plank
	elif on:
		b.add_theme_stylebox_override("normal", Kit.style(Color("#3d3860"), 6, Kit.ACCENT))
		b.add_theme_color_override("font_color", Kit.ACCENT)
	row.add_child(b)
