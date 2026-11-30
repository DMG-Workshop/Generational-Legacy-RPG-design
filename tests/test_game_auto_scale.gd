## The text size follows the screen (Auto, the default) and the player can still pick a step, larger or smaller:
## Auto's step from a window's size in inches, the settings file ("auto" or a number, old and damaged files), a resize
## with Auto on and off, the menu's row, and the first window sized to the screen on a computer.
## Run: godot --headless --path . -s res://tests/test_game_auto_scale.gd
extends SceneTree

const GameApp := preload("res://ui/play/game_app.gd")
const UiSettings := preload("res://ui/play/ui_settings.gd")
const MenuPanel := preload("res://ui/play/menu_panel.gd")
const DIR := "user://test_auto_scale/"

var checks := 0
var fails := 0
var app: GameApp
var made: Array = []   # the pretend windows, freed at the end


func ok(cond: bool, what: String) -> void:
	checks += 1
	if not cond:
		fails += 1
		print("FAIL: ", what)


func _init() -> void:
	_run.call_deferred()


func _frames(n: int = 3) -> void:
	for i in n:
		await process_frame


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(DIR)
	GameData.load_all()
	GameDynasty.save_path = DIR + "save.json"
	UiSettings.path = DIR + "settings.cfg"
	DirAccess.remove_absolute(UiSettings.path)
	UiSettings.force_mobile = 0
	UiSettings.force_touch = 0
	UiSettings.scale = -1.0
	root.size = Vector2i(1280, 720)
	await _frames(2)
	app = GameApp.new()
	root.add_child(app)
	await _frames(2)
	test_steps()
	test_auto_value()
	test_file()
	await test_resize()
	await test_menu_row()
	test_fit_size()
	UiSettings.force_dpi = -1
	for w in made:
		(w as Window).free()
	print("auto scale tests: %d checks, %d failures" % [checks, fails])
	quit(1 if fails > 0 else 0)


func _win(w: int, h: int) -> Window:
	var win := Window.new()   # only its size is read
	win.size = Vector2i(w, h)
	made.append(win)
	return win


func test_steps() -> void:
	var s := UiSettings.scales()
	ok(s.has(0.75) and s.has(1.0) and s.has(2.0), "the player can go below 100% as well as above")
	ok(is_equal_approx(UiSettings.nearest(0.1), 0.75) and is_equal_approx(UiSettings.nearest(9.0), 2.0), "and only to the listed steps")


func test_auto_value() -> void:
	# No density known (headless, or not believable): the device's default, as before.
	UiSettings.force_dpi = -1
	UiSettings.force_mobile = 1
	ok(is_equal_approx(UiSettings.auto_value(_win(2400, 1080)), 1.25), "no density: a phone keeps 125%")
	UiSettings.force_mobile = 0
	ok(is_equal_approx(UiSettings.auto_value(_win(1920, 1080)), 1.0), "no density: a computer keeps 100%")
	UiSettings.force_dpi = 96
	ok(is_equal_approx(UiSettings.auto_value(_win(1920, 1080)), 1.0), "a computer's 96 dpi is not believed: 100%")
	# A phone of 400 dpi: its 1080 rows are under three inches, so the text grows (to the cap).
	UiSettings.force_mobile = 1
	UiSettings.force_dpi = 400
	var phone := UiSettings.auto_value(_win(2400, 1080))
	ok(is_equal_approx(phone, 1.5), "a 400 dpi phone gets 150%% (got %s)" % str(phone))
	ok(phone <= float(UiSettings.setting("auto_scale_max")), "never above Auto's cap")
	# A tablet of 10 inches: about 100%.
	UiSettings.force_dpi = 300
	var tab := UiSettings.auto_value(_win(2560, 1600))
	ok(is_equal_approx(tab, 1.0), "a tablet gets 100%% (got %s)" % str(tab))
	# A high-density laptop with a small window: larger; maximized: back to 100%.
	UiSettings.force_mobile = 0
	UiSettings.force_dpi = 144
	var small := UiSettings.auto_value(_win(1280, 720))
	var big := UiSettings.auto_value(_win(1920, 1040))
	ok(small > big, "a smaller window on the same screen gets larger text (%s against %s)" % [str(small), str(big)])
	ok(is_equal_approx(big, 1.0), "a full 144 dpi laptop screen stays at 100%")
	ok(big >= float(UiSettings.setting("auto_scale_min")), "never below Auto's floor")
	# A narrow, tall window is fitted by its width.
	var tall := UiSettings.auto_value(_win(800, 1200))
	ok(tall >= small, "a narrow window is measured by its width")
	UiSettings.force_dpi = -1


func test_file() -> void:
	DirAccess.remove_absolute(UiSettings.path)
	UiSettings.force_mobile = 0
	UiSettings.load_settings()
	ok(UiSettings.auto_scale, "no settings file: Auto")
	UiSettings.set_scale(0.75)
	ok(not UiSettings.auto_scale and is_equal_approx(UiSettings.get_scale(), 0.75), "a chosen step turns Auto off")
	UiSettings.load_settings()
	ok(not UiSettings.auto_scale and is_equal_approx(UiSettings.get_scale(), 0.75), "and is read back")
	UiSettings.set_auto()
	var cf := ConfigFile.new()
	cf.load(UiSettings.path)
	ok(str(cf.get_value("ui", "scale", "")) == "auto", "Auto is stored as \"auto\"")
	UiSettings.set_touch_layout("off")
	cf.load(UiSettings.path)
	ok(str(cf.get_value("ui", "scale", "")) == "auto", "saving another setting keeps Auto")
	UiSettings.load_settings()
	ok(UiSettings.auto_scale, "and is read back")
	# A file from before Auto: its number stays the player's choice.
	var old := ConfigFile.new()
	old.set_value("ui", "scale", 1.5)
	old.save(UiSettings.path)
	UiSettings.load_settings()
	ok(not UiSettings.auto_scale and is_equal_approx(UiSettings.get_scale(), 1.5), "an old file keeps its size")
	for bad in ["sideways", [1], {"a": 1}, true]:
		old.set_value("ui", "scale", bad)
		old.save(UiSettings.path)
		UiSettings.load_settings()
		ok(UiSettings.auto_scale and UiSettings.get_scale() > 0.0, "a damaged size (%s) reads as Auto" % str(bad))
	UiSettings.set_touch_layout("auto")


func test_resize() -> void:
	UiSettings.force_mobile = 0
	UiSettings.force_dpi = 144
	app.set_ui_scale_auto()
	root.size = Vector2i(1920, 1040)
	await _frames(3)
	ok(is_equal_approx(UiSettings.get_scale(), 1.0), "Auto on a large window: 100%")
	ok(is_equal_approx(root.content_scale_factor, 1.0), "and the window shows it")
	root.size = Vector2i(1280, 720)
	await _frames(3)
	var after := UiSettings.get_scale()
	ok(after > 1.0, "the window made smaller: Auto grows the text (%s)" % str(after))
	ok(is_equal_approx(root.content_scale_factor, after), "and the window follows at once")
	ok(app.current != null and is_instance_valid(app.current), "the screen is laid out again")
	app.set_ui_scale(0.75)
	root.size = Vector2i(1920, 1040)
	await _frames(3)
	ok(is_equal_approx(UiSettings.get_scale(), 0.75) and is_equal_approx(root.content_scale_factor, 0.75), "a chosen size stays whatever the window does")
	UiSettings.force_dpi = -1
	app.set_ui_scale_auto()
	root.size = Vector2i(1280, 800)
	await _frames(3)
	ok(is_equal_approx(UiSettings.get_scale(), 1.0), "no density known: Auto keeps the default as the window changes")
	root.size = Vector2i(1280, 720)
	await _frames(2)


func _find(n: Node, prefix: String) -> Button:
	if n is Button and (n as Button).is_visible_in_tree() and (n as Button).text.begins_with(prefix):
		return n
	for c in n.get_children():
		var b := _find(c, prefix)
		if b != null:
			return b
	return null


func test_menu_row() -> void:
	app.set_ui_scale(1.0)
	app.show_title()
	await _frames(2)
	MenuPanel.last_tab = "text"
	var m: Control = app.open_menu()
	await _frames(2)
	var auto_b := _find(m.pages["text"], "Auto")
	ok(auto_b != null and auto_b.text == "Auto", "the Text size row offers Auto, not in use while a size is chosen")
	ok(_find(m.pages["text"], "75%") != null, "and 75% to go smaller")
	auto_b.pressed.emit()
	await _frames(3)
	ok(UiSettings.auto_scale, "pressing Auto turns it on")
	var m2: Node = app.current.get_children().back()
	var shown := _find((m2 as MenuPanel).pages["text"], "Auto") if m2 is MenuPanel else null
	ok(shown != null and shown.text == "Auto (%d%%)" % int(round(UiSettings.get_scale() * 100.0)), "and the row shows the size it picked")
	app.set_ui_scale(1.0)
	await _frames(2)


func test_fit_size() -> void:
	var s := UiSettings.fit_size(Vector2(3840, 2100))
	ok(abs(float(s.x) / float(s.y) - 1280.0 / 720.0) < 0.01, "the first window keeps the game's shape")
	ok(s.y <= int(2100 * float(UiSettings.setting("window_screen_share"))) and s.y > 1500, "and takes most of a 4K screen (%s)" % str(s))
	var narrow := UiSettings.fit_size(Vector2(1366, 728))
	ok(narrow.x <= 1366 and narrow.y <= 728, "a small laptop's window fits its screen (%s)" % str(narrow))
	ok(UiSettings.fit_size(Vector2(1280, 720), Vector2i(1280, 720)) == Vector2i(1280, 720), "a screen no larger than the window keeps the window's size (never shrunk)")
	ok(UiSettings.fit_size(Vector2(3840, 2100), Vector2i(1280, 720)) == s, "a large screen still grows it")
	UiSettings.fit_window(root)
	ok(root.size == Vector2i(1280, 720), "headless runs leave the window alone")
