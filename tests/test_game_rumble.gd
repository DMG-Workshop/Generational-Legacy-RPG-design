## Controller rumble (ui/play/rumble.gd, data/ui/rumble.json): the data and ways to break it; that only the pad in use shakes; sounds and named
## moments; the strengths and their setting; that a weak shake never cuts a strong one; the pad tracker; and the menu's row.
## Run: godot --headless --path . -s res://tests/test_game_rumble.gd
extends SceneTree

const Rumble := preload("res://ui/play/rumble.gd")
const Sound := preload("res://ui/play/sound.gd")
const UiSettings := preload("res://ui/play/ui_settings.gd")
const GameApp := preload("res://ui/play/game_app.gd")
const MenuPanel := preload("res://ui/play/menu_panel.gd")
const DIR := "user://test_rumble/"

var fails := 0
var checks := 0


func ok(cond: bool, what: String) -> void:
	checks += 1
	if not cond:
		fails += 1
		print("FAIL: ", what)


func _init() -> void:
	_run.call_deferred()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _fresh() -> void:
	Rumble.log.clear()
	Rumble._until = 0.0


func _run() -> void:
	GameData.load_all()
	DirAccess.make_dir_recursive_absolute(DIR)
	GameSaves.base = DIR + "save.json"
	GameDynasty.save_path = GameSaves.base
	UiSettings.path = DIR + "settings.cfg"
	DirAccess.remove_absolute(UiSettings.path)
	ok(Rumble.validate().is_empty(), "the data is sound: %s" % str(Rumble.validate()))
	var good := Rumble.data().duplicate(true)
	var breaks: Array = [func(x): x["cues"]["nonesuch"] = x["cues"]["hurt"], func(x): x["cues"]["hurt"]["strong"] = 2.0, func(x): x["feels"].erase("bite"),
		func(x): x["feels"]["dig"] = {"weak": 0, "strong": 0, "seconds": 0.1}, func(x): x["feels"]["kill"]["seconds"] = 9, func(x): x["default"] = "wild", func(x): x["strengths"][0]["scale"] = 0.5, func(x): x["text"].erase("about")]
	for i in breaks.size():
		var bad: Dictionary = good.duplicate(true)
		breaks[i].call(bad)
		Rumble._cache = bad
		ok(not Rumble.validate().is_empty(), "break %d is found" % i)
	Rumble._cache = good

	Rumble.use(-1)
	_fresh()
	ok(not Rumble.cue("hurt") and not Rumble.feel("kill") and Rumble.log.is_empty(), "no pad in use, no shake")
	Rumble.use(0)
	ok(Rumble.cue("hurt") and Rumble.log == ["hurt"], "a wound is felt")
	ok(not Rumble.cue("ui_click") and not Rumble.cue(""), "a click is not")
	_fresh()
	ok(Rumble.feel("kill") and not Rumble.feel("dig") and Rumble.log == ["kill"], "a weak shake does not cut a strong one")
	Rumble._until = 0.0
	ok(Rumble.feel("dig"), "after it, it comes")
	ok(Rumble.strength() == "full" and Rumble.set_strength("off") and Rumble.strength() == "off", "it can be switched off")
	_fresh()
	ok(not Rumble.feel("kill"), "and then nothing shakes")
	ok(not Rumble.set_strength("wild") and Rumble.strength() == "off", "an unknown strength is refused")
	UiSettings.store("rumble", 5)
	ok(Rumble.strength() == "full", "a damaged setting is the default")

	root.size = Vector2i(1280, 720)
	var app: Node = GameApp.new()
	root.add_child(app)
	await _frames(3)
	app.new_game("Tess", "warrior", "faetouched", 77, "human")
	await _frames(3)
	var press := InputEventJoypadButton.new()
	press.button_index = JOY_BUTTON_DPAD_DOWN
	press.pressed = true
	press.device = 2
	Rumble.use(-1)
	app.pad._input(press)
	ok(Rumble.device == 2, "the pad that is touched is the one that shakes")
	_fresh()
	Sound.set_on("sound", false)
	app.sound.cue("hurt")
	ok(Rumble.log == ["hurt"], "also with the sound off")
	Sound.set_on("sound", true)
	_fresh()
	app.sound.fx("level_up")
	ok(Rumble.log == ["level_up"], "a sound of the world is felt too")
	var key := InputEventKey.new()
	key.keycode = KEY_F9
	key.pressed = true
	app.pad._input(key)
	ok(Rumble.device == -1, "a key puts the pad away")
	app.pad._input(press)
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	app.pad._input(click)
	ok(Rumble.device == -1, "and so does a click")
	var menu: Control = MenuPanel.new()
	menu.app = app
	app.current.add_child(menu)
	await _frames(3)
	var row := menu.find_child("RumbleRow", true, false)
	ok(row != null and row.get_child_count() == 3, "the menu offers Off, Light and Full")
	if row != null:
		(row.get_child(1) as Button).pressed.emit()
		await _frames(2)
		ok(Rumble.strength() == "light", "and a press sets it: %s" % Rumble.strength())
	app.queue_free()
	await _frames(2)
	print("rumble tests: %d checks, %d failures" % [checks, fails])
	quit(1 if fails > 0 else 0)
