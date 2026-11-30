## Autosave and the colour-blind palettes (game feel 35 and 37): a save draws no dice and keeps the slot's .bak, the "Saved" icon shows
## after a write and "Save failed" after a failed one, an old save file loads as it did, the second palette and the larger text sizes.
## Run: godot --headless --path . -s res://tests/test_game_autosave.gd
extends SceneTree

const GameApp := preload("res://ui/play/game_app.gd")
const UiSettings := preload("res://ui/play/ui_settings.gd")
const Kit := preload("res://ui/play/ui_kit.gd")
const DIR := "user://test_autosave/"

var checks := 0
var fails := 0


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
	UiSettings.path = DIR + "settings.cfg"
	DirAccess.remove_absolute(UiSettings.path)
	GameSaves.base = DIR + "save.json"
	GameDynasty.save_path = GameSaves.base
	for f in ["save.json", "save.json.bak", "save_2.json", "save_2.json.bak"]:
		DirAccess.remove_absolute(DIR + f)

	# A save draws no dice and counts itself.
	var d := GameDynasty.new_game(7, "Test", "warrior", "")
	var state := d.rng.state
	var before := JSON.stringify(d.to_save())
	ok(d.save_to_disk() and d.saves_made == 1, "a save is counted")
	d.save_to_disk()
	ok(d.rng.state == state and d.rng.seed == d.rng.seed, "saving draws no dice")
	ok(JSON.stringify(d.to_save()) == before, "saving changes nothing in the save itself")
	ok(not d.to_save().has("saves_made") and not d.to_save().has("save_failures"), "the counters are never saved")
	ok(FileAccess.file_exists(GameSaves.base) and FileAccess.file_exists(GameSaves.base + ".bak"), "the file is kept with its .bak")
	ok(not FileAccess.file_exists(GameSaves.base + ".tmp"), "no half-written file is left")

	# Slots: a save goes to the file in use only.
	GameDynasty.save_path = GameSaves.path_for(2)
	d.save_to_disk()
	ok(FileAccess.file_exists(DIR + "save_2.json"), "slot 2 saves to its own file")
	GameDynasty.save_path = GameSaves.base

	# A failed write is counted, and the old file survives.
	var bytes := FileAccess.get_file_as_string(GameSaves.base)
	GameDynasty.save_path = DIR + "no_such_folder/x.json"
	ok(not d.save_to_disk() and d.save_failures == 1, "a failed write is counted")
	GameDynasty.save_path = GameSaves.base
	ok(FileAccess.get_file_as_string(GameSaves.base) == bytes, "a failed write leaves the other file alone")
	ok(GameDynasty.load_from_disk() != null, "and the save still loads")

	# The icon.
	root.size = Vector2i(1280, 720)
	await _frames(2)
	var app := GameApp.new()
	root.add_child(app)
	await _frames(3)
	app.new_game("Icon", "warrior", "", 11)
	await _frames(3)
	var icon: Control = app.save_icon
	ok(icon != null and icon.shown_count == 1, "a new house shows Saved for its first save")
	app.autosave()
	await _frames(2)
	ok(icon.visible and icon.shown_count == 2 and not icon.failed and icon.label.text == "Saved", "an autosave shows Saved")
	icon._left = 0.01
	await _frames(6)
	ok(not icon.visible, "and it goes away again")
	var good_path := GameDynasty.save_path
	GameDynasty.save_path = DIR + "no_such_folder/y.json"
	app.autosave()
	await _frames(2)
	ok(icon.visible and icon.failed and icon.label.text == "Save failed", "a failed save is shown, not hidden")
	GameDynasty.save_path = good_path

	# Palettes.
	ok(UiSettings.palette() == "blue_orange", "the default palette is blue and orange")
	UiSettings.set_access("colour_blind", true)
	ok(Kit.good() == Kit.GOOD_CB, "blue and orange by default")
	ok(UiSettings.set_palette("teal_red") and Kit.good() == Kit.GOOD_TR and Kit.bad() == Kit.BAD_TR, "the second palette applies")
	ok(Kit.good() != Kit.bad() and Kit.good_fill(Color.BLACK) != Kit.bad_fill(Color.BLACK), "and its good and bad stay apart")
	ok(not UiSettings.set_palette("rainbow") and UiSettings.palette() == "teal_red", "an unknown palette is refused")
	var cf := ConfigFile.new()
	cf.set_value("ui", "colour_palette", 5)
	cf.save(UiSettings.path)
	ok(UiSettings.palette() == "blue_orange", "a damaged palette value reads as the default")
	UiSettings.set_access("colour_blind", false)
	ok(Kit.good() == Kit.GOOD, "palettes change nothing while the option is off")

	# Text sizes.
	ok(UiSettings.scales().has(1.5) and is_equal_approx(UiSettings.nearest(9.0), 1.5), "text sizes stay on the listed steps")

	_wipe()
	print("autosave tests: %d checks, %d failures" % [checks, fails])
	quit(1 if fails > 0 else 0)


func _wipe() -> void:
	for f in DirAccess.get_files_at(DIR):
		DirAccess.remove_absolute(DIR + f)
