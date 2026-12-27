## Full screen (WindowMode): the options' Window row, F11 and Alt+Enter, with a stand-in for the window, since a headless run has none.
## The choice is kept in settings.cfg and put in force at the start; leaving full screen gives the window back its size and place; a
## phone and the web have neither the row nor the key; F11 is in the controls list and can be changed; a resize opens no menu.
## Run: godot --headless --path . -s res://tests/test_game_fullscreen.gd
extends SceneTree

const GameApp := preload("res://ui/play/game_app.gd")
const UiSettings := preload("res://ui/play/ui_settings.gd")
const WindowMode := preload("res://ui/play/window_mode.gd")
const WorldInput := preload("res://ui/play/world_input.gd")
const GraphicsSettings := preload("res://ui/play/graphics_settings.gd")
const MenuPanel := preload("res://ui/play/menu_panel.gd")
const ControlsPanel := preload("res://ui/play/controls_panel.gd")
const DIR := "user://test_fullscreen/"

## The window as far as WindowMode reads and writes it. A window that leaves full screen comes back at a size of the system's choosing.
class FakeWindow:
	extends RefCounted
	var size := Vector2i(1100, 700)
	var position := Vector2i(40, 30)
	var changes := 0
	var mode: int = Window.MODE_WINDOWED:
		set(v):
			mode = v
			changes += 1
			size = Vector2i(1920, 1080) if v != Window.MODE_WINDOWED else Vector2i(800, 600)
			position = Vector2i.ZERO

var checks := 0
var fails := 0
var app: Node
var win: FakeWindow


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
	UiSettings.scale = 1.0
	UiSettings.force_mobile = 0
	UiSettings.force_touch = 0
	WindowMode.force_web = 0
	WorldInput.forget_overrides()
	MenuPanel.last_tab = "graphics"
	root.size = Vector2i(1280, 720)
	win = FakeWindow.new()
	WindowMode.stub = win
	test_rules()
	await test_start()
	await test_row()
	await test_keys()
	await test_rebind()
	await test_elsewhere()
	await test_resized()
	WindowMode.stub = null
	app.queue_free()
	await _frames(2)
	_wipe()
	print("full screen tests: %d checks, %d failures" % [checks, fails])
	quit(1 if fails > 0 else 0)


func _wipe() -> void:
	for f in DirAccess.get_files_at(DIR):
		DirAccess.remove_absolute(DIR + f)


func _frames(n: int = 3) -> void:
	for i in n:
		await process_frame


func _press(key: Key, alt: bool = false, unicode: int = 0, echo: bool = false) -> void:
	for down in [true, false]:
		var ev := InputEventKey.new()
		ev.keycode = key
		ev.physical_keycode = key
		ev.alt_pressed = alt
		ev.unicode = unicode
		ev.pressed = down
		ev.echo = echo and down
		Input.parse_input_event(ev)
		await _frames(2)


func _row() -> HBoxContainer:
	var m: Control = app._open_menu()
	return m.find_child("WindowRow", true, false) if m != null else null


func _button(at: int) -> Button:
	return _row().get_child(at) as Button


func _marked(b: Button) -> bool:
	return bool(b.get_meta("skin_on", false)) if b.has_meta("skin_screen_done") else b.has_theme_color_override("font_color")


func test_rules() -> void:
	ok(not WindowMode.wanted() and WindowMode.available(), "a computer starts in a window and can choose")
	WindowMode.apply(root)
	ok(win.changes == 0, "nothing is done to a window that is as the player wants it")
	WindowMode.set_full(root, true)
	ok(win.mode == Window.MODE_FULLSCREEN and WindowMode.is_full(root) and str(UiSettings.stored("window_mode", "")) == "fullscreen", "full screen fills the screen and is kept in the settings file")
	WindowMode.set_full(root, true)
	ok(win.changes == 1, "asking again changes nothing")
	WindowMode.set_full(root, false)
	ok(win.mode == Window.MODE_WINDOWED and win.size == Vector2i(1100, 700) and win.position == Vector2i(40, 30) and not WindowMode.wanted(), "leaving it gives the window back its size and place: %s at %s" % [win.size, win.position])
	win.mode = Window.MODE_MAXIMIZED
	WindowMode.set_full(root, true)
	WindowMode.set_full(root, false)
	ok(win.mode == Window.MODE_MAXIMIZED, "a window that was maximized is maximized again")
	win.mode = Window.MODE_EXCLUSIVE_FULLSCREEN   # the system filled the screen with it, not the game
	ok(WindowMode.is_full(root), "full screen however it came about")
	WindowMode.set_full(root, false)
	ok(win.mode == Window.MODE_WINDOWED, "and left the same way")
	for bad in [7, ["fullscreen"], "sideways", true]:
		UiSettings.store("window_mode", bad)
		ok(not WindowMode.wanted(), "a damaged choice (%s) is a window" % str(bad))
	UiSettings.store("window_mode", "windowed")


func test_start() -> void:
	win.mode = Window.MODE_WINDOWED
	win.size = Vector2i(1100, 700)
	UiSettings.store("window_mode", "fullscreen")
	app = GameApp.new()
	root.add_child(app)
	await _frames(3)
	ok(win.mode == Window.MODE_FULLSCREEN, "the game starts in full screen for a player who chose it")
	app.set_fullscreen(false)
	ok(win.size == Vector2i(1100, 700), "and leaves it to the size the window would have had")


func test_row() -> void:
	app.show_title()
	var m: Control = app.open_menu()
	await _frames(3)
	var words: Dictionary = GraphicsSettings.data()["window"]
	ok(_row() != null and _button(0).text == words["names"]["windowed"] and _button(1).text == words["names"]["fullscreen"], "the options have the Window row")
	ok(_marked(_button(0)) and not _marked(_button(1)), "with the window marked")
	ok(m.find_children("*", "Label", true, false).any(func(l): return (l as Label).text.contains("F11 or Alt+Enter")), "and the keys named")
	_button(1).pressed.emit()
	await _frames(3)
	ok(win.mode == Window.MODE_FULLSCREEN and _marked(_button(1)) and not _marked(_button(0)), "Full screen fills the screen, and is marked")
	ok(app._open_menu() == m and m.tab == "graphics", "the options stay open where they were")
	# by keyboard or pad: the focus reaches the row, presses it, and stays on it
	_button(0).grab_focus()
	await _frames(2)
	ok(root.gui_get_focus_owner() == _button(0), "the row takes the focus")
	await _press(KEY_ENTER)
	ok(win.mode == Window.MODE_WINDOWED and _marked(_button(0)), "Enter on Windowed leaves full screen")
	ok(root.gui_get_focus_owner() == _button(0), "and the focus is still on the row")
	app.pad.set_on(true)
	var reached := {}
	(m.tab_row.get_child(0) as Control).grab_focus()
	for i in 40:
		reached[root.gui_get_focus_owner()] = true
		var next := InputEventAction.new()
		next.action = "ui_down"
		next.pressed = true
		Input.parse_input_event(next)
		await _frames(1)
		next = next.duplicate()
		next.pressed = false
		Input.parse_input_event(next)
		await _frames(1)
	ok(reached.has(_button(0)) or reached.has(_button(1)), "a pad moving down from the tabs comes to it")
	app.pad.set_on(false)
	m.queue_free()
	await _frames(2)


func test_keys() -> void:
	await _press(KEY_F11)
	ok(win.mode == Window.MODE_FULLSCREEN and WindowMode.wanted(), "F11 fills the screen, with no menu open")
	await _press(KEY_F11, false, 0, true)
	ok(win.mode == Window.MODE_FULLSCREEN, "holding it down does not flicker")
	await _press(KEY_ENTER, true)
	ok(win.mode == Window.MODE_WINDOWED and not WindowMode.wanted(), "Alt+Enter goes back")
	await _press(KEY_KP_ENTER, true)
	ok(win.mode == Window.MODE_FULLSCREEN, "and in again, with the other Enter too")
	await _press(KEY_ENTER)
	ok(win.mode == Window.MODE_FULLSCREEN, "Enter alone does nothing to it")
	var m: Control = app.open_menu()
	await _frames(2)
	var pressed := [0]
	var b := Button.new()
	b.pressed.connect(func(): pressed[0] += 1)
	m.add_child(b)
	b.grab_focus()
	await _press(KEY_ENTER, true)
	ok(win.mode == Window.MODE_WINDOWED and pressed[0] == 0, "Alt+Enter does not press the button that has the focus")
	ok(_marked(_button(0)), "the open options follow the key")
	m.queue_free()
	await _frames(2)
	app.new_game("Tess", "warrior", "faetouched", 21)
	app.dynasty.start_hunt("hunt")
	app.show_state()
	await _frames(3)
	await _press(KEY_F11)
	ok(app.dynasty.battle != null and win.mode == Window.MODE_FULLSCREEN, "F11 works in a fight")
	app.dynasty.battle = null
	app.dynasty.state = "life"
	app.show_sandbox()
	await _frames(4)
	await _press(KEY_F11)
	ok(win.mode == Window.MODE_WINDOWED, "and in the open world")
	app.show_title()
	await _frames(3)


func test_rebind() -> void:
	ok(WorldInput.keys_of(WindowMode.KEY) == ["F11"], "F11 is a key of the controls")
	var c: Control = app.open_controls()
	await _frames(2)
	var change := c.find_child("Change_" + WindowMode.KEY, true, false) as Button
	ok(change != null, "the controls list has it")
	change.pressed.emit()
	await _press(KEY_F11)
	ok(win.mode == Window.MODE_WINDOWED and c.waiting == "", "while the list waits for a key, F11 is the answer and not the window's")
	(c.find_child("Change_" + WindowMode.KEY, true, false) as Button).pressed.emit()
	await _press(KEY_F9)
	ok(WorldInput.keys_of(WindowMode.KEY) == ["F9"], "it can be put on another key")
	c.queue_free()
	await _frames(2)
	await _press(KEY_F11)
	ok(win.mode == Window.MODE_WINDOWED, "then F11 does nothing")
	await _press(KEY_F9)
	ok(win.mode == Window.MODE_FULLSCREEN, "and the new key does it")
	app.set_fullscreen(false)
	# a key that writes is the text box's while one is typed in
	WorldInput.remap(WindowMode.KEY, 0, "Kp 1")
	var box := LineEdit.new()
	app.add_child(box)
	box.grab_focus()
	await _press(KEY_KP_1, false, 49)
	ok(win.mode == Window.MODE_WINDOWED and box.text == "1", "a key that writes goes to the text box being typed in")
	box.queue_free()
	await _frames(2)
	await _press(KEY_KP_1, false, 49)
	ok(win.mode == Window.MODE_FULLSCREEN, "and to the window with none")
	app.set_fullscreen(false)
	# a settings file from before, with F11 already the player's own for something else
	var cf := ConfigFile.new()
	cf.load(UiSettings.path)
	cf.set_value("ui", "keys", {"world_dig": ["F11"]})
	cf.save(UiSettings.path)
	WorldInput.forget_overrides()
	WorldInput.install()
	ok(WorldInput.keys_of("world_dig") == ["F11"] and WorldInput.keys_of(WindowMode.KEY) == ["F12"], "a player who had F11 for another job keeps it, and full screen is on F12")
	WorldInput.reset_all()


## A phone and the web: no row, no line in the controls, and no key.
func test_elsewhere() -> void:
	for where in ["phone", "web"]:
		UiSettings.force_mobile = 1 if where == "phone" else 0
		WindowMode.force_web = 1 if where == "web" else 0
		var before := win.changes
		var m: Control = app.open_menu()
		await _frames(3)
		ok(_row() == null, "%s: the options have no Window row" % where)
		m.queue_free()
		var c: Control = app.open_controls()
		await _frames(3)
		ok(c.find_child("Change_" + WindowMode.KEY, true, false) == null and c.find_child("Change_world_dig", true, false) != null, "%s: nor the controls its key" % where)
		c.queue_free()
		await _frames(2)
		await _press(KEY_F11)
		await _press(KEY_ENTER, true)
		UiSettings.store("window_mode", "fullscreen")
		WindowMode.apply(root)
		ok(win.changes == before, "%s: neither key nor a stored choice does anything" % where)
		UiSettings.store("window_mode", "windowed")
	UiSettings.force_mobile = 0
	WindowMode.force_web = 0


## Full screen changes the window's size, and with Auto text size the screens may be laid out again: no menu comes up by itself.
func test_resized() -> void:
	UiSettings.force_dpi = 144
	root.size = Vector2i(1920, 1040)
	app.set_ui_scale_auto()
	await _frames(3)
	app._open_menu().queue_free()
	await _frames(2)
	var was: float = UiSettings.get_scale()
	root.size = Vector2i(1280, 720)
	await _frames(4)
	ok(not is_equal_approx(UiSettings.get_scale(), was), "(the text size followed the window)")
	ok(app._open_menu() == null, "a resize on the title opens no options")
	app.show_sandbox()
	await _frames(4)
	root.size = Vector2i(1920, 1040)
	await _frames(5)
	ok(app.current is GameApp.SandboxScreen and app._open_menu() == null and not app.current._modal_open(), "nor does one in the open world, which goes on")
	app.current.open_pause()
	app.open_menu()
	await _frames(3)
	root.size = Vector2i(1280, 720)
	await _frames(5)
	ok(app._open_menu() != null and app.current._modal_open(), "options that were open are open again, with the world paused under them")
	UiSettings.force_dpi = -1
