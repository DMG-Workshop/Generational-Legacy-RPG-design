## Report a problem on the real screens: the menu's Problems section (the error log is off until switched on, the
## choice is kept, switching it off forgets), the report panel (says what a report holds and that nothing is sent,
## takes a note, copies a report that reads back with the house being played, saves one to a file), a report from the
## title with no house, one made mid-fight, the facts about the device, and the notice after a session that did not
## close properly.
## Run: godot --headless --path . -s res://tests/test_game_report_ui.gd
extends SceneTree

const GameApp := preload("res://ui/play/game_app.gd")
const UiSettings := preload("res://ui/play/ui_settings.gd")
const Clipboard := preload("res://ui/play/clipboard.gd")
const FilePicker := preload("res://ui/play/file_picker.gd")
const MenuPanel := preload("res://ui/play/menu_panel.gd")
const ReportPanel := preload("res://ui/play/report_panel.gd")
const ReportEnv := preload("res://ui/play/report_env.gd")
const DIR := "user://test_report_ui/"
const GraphicsSettings := preload("res://ui/play/graphics_settings.gd")

var checks := 0
var fails := 0
var app: Node


func ok(cond: bool, what: String) -> void:
	checks += 1
	if not cond:
		fails += 1
		print("FAIL: ", what)


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(DIR)
	_wipe()
	GameDynasty.save_path = DIR + "save.json"
	UiSettings.path = DIR + "settings.cfg"
	GraphicsSettings.set_world_view("top")   # this suite checks the top-down screen; 2.5D is the default and has its own suites
	UiSettings.scale = 1.0
	UiSettings.force_mobile = 0
	UiSettings.force_touch = 0
	MenuPanel.last_tab = "general"   # Report a problem and the error log are on the General tab
	Clipboard.fake = true
	FilePicker.fake = true
	root.size = Vector2i(1280, 720)
	await _frames(2)
	app = GameApp.new()
	root.add_child(app)
	await _frames(3)
	await test_off_by_default()
	await test_switching_the_log()
	await test_report_from_a_game()
	await test_report_to_a_file()
	await test_report_from_the_title()
	await test_report_in_a_fight()
	await test_closed_badly()
	await test_crash_shown()
	await test_button_everywhere()
	test_env()
	GameErrorLog.remove()
	_wipe()
	print("report ui tests: %d checks, %d failures" % [checks, fails])
	quit(1 if fails > 0 else 0)


func _wipe() -> void:
	for f in DirAccess.get_files_at(DIR):
		DirAccess.remove_absolute(DIR + f)


func _frames(n: int = 3) -> void:
	for i in n:
		await process_frame


func _texts(n: Node, out: Array = []) -> Array:
	if n is Label and (n as Label).is_visible_in_tree():
		out.append((n as Label).text)
	if n is Button and (n as Button).is_visible_in_tree():
		out.append((n as Button).text)
	for c in n.get_children():
		_texts(c, out)
	return out


func _btn(text: String, n: Node) -> Button:
	if n is Button and (n as Button).is_visible_in_tree() and (n as Button).text == text:
		return n
	for c in n.get_children():
		var b := _btn(text, c)
		if b != null:
			return b
	return null


func _menu() -> Control:
	for c in app.current.get_children():
		if c is MenuPanel and not c.is_queued_for_deletion():
			return c
	return null


func _panel() -> Control:
	for c in app.get_children() + app.current.get_children():
		if c is ReportPanel and not c.is_queued_for_deletion():
			return c
	return null


## The On or Off button of the menu's Error log row.
func _log_button(menu: Control, which: String) -> Button:
	return _row_button(menu, "Error log", which)


func _row_button(n: Node, row_label: String, which: String) -> Button:
	if n is HBoxContainer:
		var named := false
		for c in n.get_children():
			if c is Label and (c as Label).text == row_label:
				named = true
		if named:
			for c in n.get_children():
				if c is Button and (c as Button).text == which:
					return c
	for c in n.get_children():
		var b := _row_button(c, row_label, which)
		if b != null:
			return b
	return null


func _is_marked(b: Button) -> bool:
	return b != null and (bool(b.get_meta("skin_on", false)) if b.has_meta("skin_screen_done") else b.has_theme_color_override("font_color"))   # the skin marks the chosen one crimson


func test_off_by_default() -> void:
	app.show_title()
	await _frames(3)
	ok(not UiSettings.error_log_on() and not GameErrorLog.installed(), "a new install keeps no error log")
	var m: Control = app.open_menu()
	await _frames(3)
	var texts := _texts(m)
	ok(texts.has("Problems") and texts.has("Error log") and texts.has("Report a problem"), "the menu has a Problems section with the error log and Report a problem")
	ok(_is_marked(_log_button(m, "Off")) and not _is_marked(_log_button(m, "On")), "the error log shows as off")
	ok(str(texts).contains("nothing is sent"), "and says that nothing is sent")
	m.queue_free()
	await _frames(2)


func test_switching_the_log() -> void:
	var m: Control = app.open_menu()
	await _frames(3)
	_log_button(m, "On").pressed.emit()
	await _frames(4)
	ok(UiSettings.error_log_on() and GameErrorLog.installed(), "switching it on starts the log")
	var m2 := _menu()
	ok(m2 != null and _is_marked(_log_button(m2, "On")), "the menu comes back showing it on")
	var cf := ConfigFile.new()
	cf.load(UiSettings.path)
	ok(str(cf.get_value("ui", "error_log", "")) == "on", "the choice is kept in the settings file")
	push_warning("(test) something creaked")
	ok(GameErrorLog.recent().size() == 1, "an error is remembered while it is on")
	_log_button(m2, "Off").pressed.emit()
	await _frames(4)
	ok(not UiSettings.error_log_on() and not GameErrorLog.installed() and GameErrorLog.recent().is_empty(), "switching it off stops the log and forgets what it had")
	_log_button(_menu(), "On").pressed.emit()
	await _frames(4)
	_menu().queue_free()
	await _frames(2)


func test_report_from_a_game() -> void:
	app.new_game("Tess", "warrior", "faetouched", 21)
	await _frames(3)
	push_error("(test) the kettle boiled over")
	var m: Control = app.open_menu()
	await _frames(3)
	_btn("Report a problem", m).pressed.emit()
	await _frames(3)
	var p := _panel()
	ok(p != null, "Report a problem opens the report panel")
	var texts := _texts(p)
	var all := str(texts)
	ok(texts.has(GameReport.text("never_sent")), "it says the report is not sent anywhere")
	var held := true
	for line in GameReport.holds():
		if not texts.has("- " + str(line)):
			held = false
	ok(held, "and lists everything a report holds")
	ok(texts.has("The error log is on: 1 remembered."), "and how many errors it will carry")
	p.note_box.text = "The pack would not open."
	Clipboard.fake_text = ""
	_btn("Copy report", p).pressed.emit()
	await _frames(2)
	var read := GameReport.from_text(Clipboard.fake_text)
	ok(read["ok"], "Copy report puts a report on the clipboard that reads back (%s)" % str(read["error"]))
	var r: Dictionary = read["report"]
	ok(r["note"] == "The pack would not open.", "with the note")
	ok(r["errors"].size() == 1 and str(r["errors"][0]).contains("the kettle boiled over"), "the logged error")
	ok(r["env"].get("os", "") == OS.get_name() and r["env"].get("screen", "") == "1280x720" and r["env"].get("text_size", "") == "100%", "the device facts (%s)" % str(r["env"]))
	var d := GameReport.dynasty(r)
	ok(d != null and d.dynasty_name == app.dynasty.dynasty_name and d.heir.name == "Tess" and d.rng.state == app.dynasty.rng.state, "and the house being played, dice and all")
	ok(p.said.text.contains("copied"), "the panel says it was copied")
	_btn("Back", p).pressed.emit()
	await _frames(2)
	ok(_panel() == null and _menu() != null, "Close goes back to the menu")
	_menu().queue_free()
	await _frames(2)


func test_report_to_a_file() -> void:
	app.open_menu()
	await _frames(2)
	_btn("Report a problem", _menu()).pressed.emit()
	await _frames(3)
	var p := _panel()
	FilePicker.fake_path = ""
	_btn("Save report to a file", p).pressed.emit()
	await _frames(2)
	ok(p.said.text == "Nothing was saved.", "cancelling the file dialog saves nothing")
	var path := DIR + "problem.glreport"
	FilePicker.fake_path = path
	_btn("Save report to a file", p).pressed.emit()
	await _frames(2)
	ok(FileAccess.file_exists(path) and p.said.text.contains("Saved to"), "Save report to a file writes it")
	var read := GameReport.from_text(FileAccess.get_file_as_string(path))
	ok(read["ok"] and GameReport.dynasty(read["report"]) != null, "and the file is a report with the house in it")
	FilePicker.fake_path = "user://no_such_folder_at_all/x.glreport"
	_btn("Save report to a file", p).pressed.emit()
	await _frames(2)
	ok(p.said.text.contains("could not be written"), "a file that cannot be written says so, and offers Copy")
	ok(app.go_back() != "" and (_panel() == null or _panel().is_queued_for_deletion()), "the back button closes the panel")
	await _frames(2)
	if _menu() != null:
		_menu().queue_free()
	await _frames(2)


func test_report_from_the_title() -> void:
	app.show_title()
	await _frames(3)
	var m: Control = app.open_menu()
	await _frames(3)
	ok(_btn("Report a problem", m) != null, "the title's settings have Report a problem too (a game that will not load can still be reported)")
	_btn("Report a problem", m).pressed.emit()
	await _frames(3)
	Clipboard.fake_text = ""
	_btn("Copy report", _panel()).pressed.emit()
	await _frames(2)
	var read := GameReport.from_text(Clipboard.fake_text)
	ok(read["ok"] and read["report"]["save"] == null and read["report"]["env"].has("os"), "a report from the title reads back, with no house in it")
	_panel().queue_free()
	_menu().queue_free()
	await _frames(2)


func test_report_in_a_fight() -> void:
	app.new_game("Tess", "warrior", "faetouched", 22)
	await _frames(3)
	app.dynasty.start_hunt("hunt")
	app.show_state()
	await _frames(3)
	ok(app.dynasty.battle != null and app.menu_mode() == "battle", "(a fight is on)")
	var m: Control = app.open_menu()
	await _frames(3)
	_btn("Report a problem", m).pressed.emit()
	await _frames(3)
	Clipboard.fake_text = ""
	_btn("Copy report", _panel()).pressed.emit()
	await _frames(2)
	var read := GameReport.from_text(Clipboard.fake_text)
	var d := GameReport.dynasty(read["report"]) if read["ok"] else null
	ok(d != null and d.battle != null and d.battle.enemies.size() == app.dynasty.battle.enemies.size(), "a report made in a fight opens in that fight")
	_panel().queue_free()
	_menu().queue_free()
	await _frames(2)


## The Report button is on every screen, over the panels, opens one panel at a time, and the report carries the save.
func test_button_everywhere() -> void:
	app.show_title()
	await _frames(3)
	ok(app.report_button != null and app.report_button.is_visible_in_tree(), "the title has a Report button")
	app.new_game("Tess", "warrior", "faetouched", 31)
	await _frames(3)
	ok(app.report_button.is_visible_in_tree(), "the life screen has one")
	app.report_button.pressed.emit()
	await _frames(2)
	var p1: Control = _panel()
	ok(p1 != null and not app.report_button.visible, "pressing it opens the report and tucks the button away")
	app.report_button.visible = true
	app.report_button.pressed.emit()
	ok(_panel() == p1, "a second press opens no second panel")
	Clipboard.fake_text = ""
	_btn("Copy report", p1).pressed.emit()
	await _frames(2)
	var read := GameReport.from_text(Clipboard.fake_text)
	ok(read["ok"] and read["report"]["save"] != null and str(read["report"]["save"].get("dynasty_name", "")) == app.dynasty.dynasty_name, "the report carries the save of the house")
	ok(app.go_back() == "closed", "back closes the report")
	await _frames(3)
	ok(_panel() == null and app.report_button.visible, "and the button comes back")
	# a fight
	app.dynasty.start_hunt("hunt")
	app.show_state()
	await _frames(3)
	ok(app.dynasty.battle != null and app.report_button.is_visible_in_tree(), "a fight has one")
	app.report_button.pressed.emit()
	await _frames(2)
	Clipboard.fake_text = ""
	_btn("Copy report", _panel()).pressed.emit()
	read = GameReport.from_text(Clipboard.fake_text)
	var d := GameReport.dynasty(read["report"]) if read["ok"] else null
	ok(d != null and d.battle != null, "a report from the fight's button holds the fight")
	_panel().queue_free()
	await _frames(3)
	# the open world's pause screen
	app.dynasty.battle = null
	app.dynasty.state = "life"
	app.show_state()
	await _frames(2)
	var scr: Control = load("res://ui/play/sandbox_screen.gd").new()
	scr.app = app
	app.current.add_child(scr)
	scr.size = Vector2(1280, 720)
	await _frames(3)
	scr.open_pause()
	await _frames(3)
	var pause: Control = null
	for c in scr.get_children():
		if c.get_script() != null and str(c.get_script().resource_path).ends_with("pause_panel.gd"):
			pause = c
	ok(pause != null and pause.buttons.has("report"), "the pause screen has a Report a problem row")
	if pause != null:
		pause.do("report")
		await _frames(2)
		ok(_panel() != null, "and it opens the report")
		_panel().queue_free()
		await _frames(2)
	scr.queue_free()
	await _frames(2)


## What the error file holds is on the panel before the player copies anything, and the report carries those lines and no others:
## this run's always, the run before's only when it closed badly, and with the error log off too.
func test_crash_shown() -> void:
	UiSettings.set_error_log(false)
	GameErrorLog.remove()
	GameErrorFile.clear()
	var f := FileAccess.open(GameErrorFile.LAST_PATH, FileAccess.WRITE)
	f.store_string("--- session start A\nA SCRIPT ERROR: the roof fell in (_go, res://x.gd:3)\nA ERROR: cannot open /home/bob/thing.png\n")
	f.close()
	app.show_title()
	app.closed_badly = false
	app.open_report()
	await _frames(3)
	ok(not str(_texts(_panel())).contains("the roof fell in") and _texts(_panel()).has(GameReport.text("crash_none")), "after a run that ended properly its old errors are not reported")
	_panel().queue_free()
	await _frames(2)
	app.closed_badly = true
	push_error("(test) the well ran dry")
	app.open_report()
	await _frames(3)
	push_error("(test) after the panel opened")
	var p := _panel()
	var texts := _texts(p)
	ok(texts.has(GameReport.text("crash_last")) and str(texts).contains("the roof fell in"), "after a bad close the panel shows what that run wrote down")
	ok(str(texts).contains("the well ran dry") and not str(texts).contains("bob"), "and this run's, with no name of the player's")
	Clipboard.fake_text = ""
	_btn("Copy report", p).pressed.emit()
	await _frames(2)
	var r: Dictionary = GameReport.from_text(Clipboard.fake_text)["report"]
	var shown := true
	for line in r["crash"]["last"] + r["crash"]["now"]:
		shown = shown and texts.has(str(line))
	ok(r["crash"]["last"].size() == 3 and not r["crash"]["now"].is_empty() and shown, "the report carries the lines that were shown and no others")
	ok(r["errors"].is_empty(), "(the error log was off)")
	var lines := p.find_child("Crash_last", true, false)
	ok(lines != null and (lines.get_child(0) as Control).focus_mode == Control.FOCUS_ALL, "a pad or the keyboard can read down the lines")
	_panel().queue_free()
	await _frames(2)
	GameErrorFile.clear()
	app.open_report()
	await _frames(3)
	ok(_texts(_panel()).has(GameReport.text("crash_last_none")), "a bad close that wrote nothing down says so")
	_panel().queue_free()
	app.closed_badly = false
	await _frames(2)


func test_env() -> void:
	var facts := ReportEnv.facts(root)
	var kept := GameReport.clean_env(facts)
	ok(kept.size() == facts.size(), "every fact the screen offers is one a report is allowed to keep (%d of %d)" % [kept.size(), facts.size()])
	for k in ["os", "model", "screen", "text_size", "layout", "time"]:
		ok(kept.has(k), "the device facts include %s" % k)
	var all := JSON.stringify(facts)
	ok(not all.contains(OS.get_user_data_dir()) and not all.contains(OS.get_environment("HOME") if OS.get_environment("HOME") != "" else "//none//"), "and no folder of the player's")


## The session mark: a session that ends properly leaves none; one that does not is noticed at the next start, and the
## title then offers a report, once.
func test_closed_badly() -> void:
	var path := DIR + "mark_test.mark"
	ok(not GameSessionMark.begin(path) and GameSessionMark.running(path), "a first start is not a bad close, and marks the session")
	GameSessionMark.end(path)
	ok(not GameSessionMark.running(path) and not GameSessionMark.begin(path), "a session that ended properly leaves no mark for the next")
	ok(GameSessionMark.begin(path), "one that never ended is noticed at the next start")
	GameSessionMark.end(path)
	GameSessionMark.end(path)
	ok(not GameSessionMark.running(path), "ending twice is harmless")
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string("something else")
	f.close()
	ok(not GameSessionMark.begin(path), "a mark file holding something else is not taken for a crash")
	GameSessionMark.end(path)
	ok(app.session_mark_path() == DIR + "session.mark" and GameSessionMark.running(app.session_mark_path()), "the app marks its session beside the settings file")
	ok(not app.closed_badly, "(this run did not follow a bad close)")
	app.show_title()
	await _frames(3)
	ok(not _texts(app.current).has("Dismiss"), "so the title says nothing about one")
	app.closed_badly = true
	app.show_title()
	await _frames(3)
	var texts := _texts(app.current)
	ok(str(texts).contains("did not close properly") and texts.has("Dismiss") and texts.has("Report a problem"), "after a bad close the title says so and offers a report")
	_btn("Report a problem", app.current).pressed.emit()
	await _frames(3)
	ok(_panel() != null, "which opens the report panel")
	_panel().queue_free()
	await _frames(2)
	_btn("Dismiss", app.current).pressed.emit()
	await _frames(3)
	ok(not app.closed_badly and not _texts(app.current).has("Dismiss"), "Dismiss takes the notice away")
	app.show_title()
	await _frames(3)
	ok(not _texts(app.current).has("Dismiss"), "and it does not come back")
	app.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	ok(not GameSessionMark.running(app.session_mark_path()), "going to the background ends the session properly (a phone may kill the app there)")
	app.notification(Node.NOTIFICATION_APPLICATION_RESUMED)
	ok(GameSessionMark.running(app.session_mark_path()), "and coming back marks it again")
