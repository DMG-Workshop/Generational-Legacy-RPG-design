## The choice a launch opens on (ui/play/title_screen.gd, title_ask.gd, saved_words.gd; GameSaves.set_aside): the card of the game played last
## with Continue under Enter, A, a click or a finger; a new game in the first empty slot, and the question when every slot is full; Delete,
## which asks with the safe answer ready, Undo and Restore the deleted game, and that they touch no other file; a damaged save and its
## backup told as they are; iron-man houses; the option to open straight into the last game; and the title on a phone and with large text.
## Real files in a folder of its own, and real key, mouse, pad and touch events.
## Run: godot --headless --path . -s res://tests/test_game_opening_choice.gd
extends SceneTree

const GameApp := preload("res://ui/play/game_app.gd")
const TitleScreen := preload("res://ui/play/title_screen.gd")
const TitleAsk := preload("res://ui/play/title_ask.gd")
const SavedWords := preload("res://ui/play/saved_words.gd")
const SandboxScreen := preload("res://ui/play/sandbox_screen.gd")
const LifeScreen := preload("res://ui/play/life_screen.gd")
const MenuPanel := preload("res://ui/play/menu_panel.gd")
const MenuKit := preload("res://ui/play/menu_kit.gd")
const UiSettings := preload("res://ui/play/ui_settings.gd")
const DIR := "user://test_opening_choice/"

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
	GameSaves.base = GameDynasty.save_path
	UiSettings.path = DIR + "settings.cfg"
	UiSettings.scale = 1.0
	UiSettings.force_mobile = 0
	UiSettings.force_touch = 0
	GraphicsSettings.set_world_view("top")
	UiSettings.set_open_world_first(false)   # (the life screen is quick to open; what opens has its own suite, test_game_start_world)
	root.size = Vector2i(1280, 720)
	await _frames(2)
	test_ago()
	test_words()
	test_files()
	test_ironman_files()
	await test_no_save()
	await test_card()
	await test_continue_by()
	await test_last_played()
	await test_delete_and_undo()
	await test_delete_by_hand()
	await test_restore_later()
	await test_swap()
	await test_new_game_slots()
	await test_title_writes_nothing()
	await test_damaged()
	await test_ironman()
	await test_option()
	await test_bad_close()
	await test_layouts()
	if app != null:
		app.queue_free()
	await _frames(2)
	_wipe()
	print("opening choice tests: %d checks, %d failures" % [checks, fails])
	quit(1 if fails > 0 else 0)


const GraphicsSettings := preload("res://ui/play/graphics_settings.gd")


# ---------------------------------------------------------------- helpers

func _wipe() -> void:
	for f in DirAccess.get_files_at(DIR):
		if f != "settings.cfg":
			DirAccess.remove_absolute(DIR + f)


func _frames(n: int = 3) -> void:
	for i in n:
		await process_frame


## The real game's app, launched on the files as they are.
func _launch() -> void:
	if app != null:
		app.queue_free()
		await _frames(2)
	GameDynasty.save_path = DIR + "save.json"   # (as in a process of its own)
	app = GameApp.new()
	app.boot_in_world = true
	root.add_child(app)
	await _frames(3)


## A house in a slot, saved as the game saves it.
func _house(slot: int, sd: int, name: String, gen: int = 1, hard: Dictionary = {}, creative: Dictionary = {}) -> GameDynasty:
	var was := GameDynasty.save_path
	var d := GameDynasty.new_game(sd, name, "warrior", "faetouched", "human", GameSex.MALE, "", hard, creative)
	d.gen = gen
	GameDynasty.save_path = GameSaves.path_for(slot)
	d.save_to_disk()
	d.save_to_disk()   # (twice: a backup beside it, but for an iron-man house)
	GameDynasty.save_path = was
	return d


## Every file of the folder but the settings, with its text.
func _files(but: Array = []) -> Dictionary:
	var out := {}
	for f in DirAccess.get_files_at(DIR):
		if f != "settings.cfg" and f != "session.mark" and f not in but:
			out[f] = FileAccess.get_file_as_string(DIR + f)
	return out


func _focus() -> Control:
	return root.gui_get_focus_owner()


func _ask() -> Control:
	for c in app.current.get_children():
		if c is TitleAsk and not c.is_queued_for_deletion():
			return c
	return null


func _named(name: String) -> Button:
	return app.current.find_child(name, true, false) as Button


func _said(n: Node, words: String) -> bool:
	if (n is Label or n is Button) and n.is_visible_in_tree() and str(n.text).contains(words):
		return true
	for c in n.get_children():
		if _said(c, words):
			return true
	return false


func _key(code: int) -> void:
	for down in [true, false]:
		var ev := InputEventKey.new()
		ev.keycode = code
		ev.physical_keycode = code
		ev.pressed = down
		Input.parse_input_event(ev)
		await _frames(2)


func _pad(button: int) -> void:
	for down in [true, false]:
		var ev := InputEventJoypadButton.new()
		ev.button_index = button
		ev.pressed = down
		Input.parse_input_event(ev)
		await _frames(2)


func _at(c: Control) -> Vector2:
	return root.get_final_transform() * c.get_global_rect().get_center()


func _click(c: Control) -> void:
	var move := InputEventMouseMotion.new()
	move.position = _at(c)
	Input.parse_input_event(move)
	await _frames(1)
	for down in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.position = move.position
		ev.pressed = down
		Input.parse_input_event(ev)
		await _frames(2)


func _tap(c: Control) -> void:
	var at := _at(c)
	for down in [true, false]:
		var ev := InputEventScreenTouch.new()
		ev.position = at
		ev.pressed = down
		Input.parse_input_event(ev)
		await _frames(2)


# ---------------------------------------------------------------- the words and the files

func test_ago() -> void:
	var now := 1_800_000_000   # 08:00 by Greenwich
	for row in [[30, "just now"], [-600, "just now"], [600, "10 minutes ago"], [3700, "an hour ago"], [3 * 3600, "3 hours ago"], [9 * 3600, "yesterday"],
			[30 * 3600, "yesterday"], [3 * 86400, "3 days ago"], [20 * 86400, "2 weeks ago"], [90 * 86400, "3 months ago"], [400 * 86400, "over a year ago"],
			[900 * 86400, "over 2 years ago"], [-3 * 86400, "at an unknown time"]]:
		ok(SavedWords.ago_at(now - int(row[0]), now) == row[1], "%d seconds before is %s (%s)" % [row[0], row[1], SavedWords.ago_at(now - int(row[0]), now)])
	ok(SavedWords.ago_at(now - 9 * 3600, now, 3 * 3600) == "9 hours ago", "the days are those of the player's own clock")
	ok(SavedWords.ago_at(0, now) == "at an unknown time", "a file with no time is not given one")


func test_words() -> void:
	ok(SavedWords.validate(SavedWords.words()).is_empty(), "the words are all there")
	var w: Dictionary = SavedWords.words().duplicate(true)
	w["delete_ask"] = "Delete it?"
	w["ago"].erase("yesterday")
	w.erase("undo")
	ok(SavedWords.validate(w).size() == 4, "a question that does not name the house, and a missing word, are found (%d)" % SavedWords.validate(w).size())


func test_files() -> void:
	_wipe()
	ok(not GameSaves.set_aside(1) and not GameSaves.bring_back(1) and GameSaves.back_to() == 0 and not GameSaves.deleted()["exists"], "with nothing saved there is nothing to delete or bring back")
	_house(1, 1, "Ada", 7)
	_house(2, 2, "Bea")
	FileAccess.open(GameSaves.path_for(1) + ".tmp", FileAccess.WRITE).store_string("half")
	var before := _files(["save.json.tmp"])
	ok(before.size() == 4, "two houses, each with its backup")
	var time := FileAccess.get_modified_time(GameSaves.path_for(1))
	ok(GameSaves.set_aside(1), "a game is deleted")
	ok(not GameSaves.peek(1)["exists"] and GameSaves.first_empty() == 1 and not FileAccess.file_exists(GameSaves.path_for(1) + ".tmp"), "its slot is empty, the leftover too")
	ok(_files().size() == 4 and GameSaves.peek(2)["valid"], "slot 2 is there")
	ok(FileAccess.get_file_as_string(GameSaves.path_for(2)) == before["save_2.json"] and FileAccess.get_file_as_string(GameSaves.path_for(2) + ".bak") == before["save_2.json.bak"], "to the letter")
	var gone := GameSaves.deleted()
	ok(gone["valid"] and gone["gen"] == 7 and gone["slot"] == 1 and GameSaves.deleted_from() == 1 and GameSaves.back_to() == 1, "the deleted game can still be read")
	ok(GameSaves.bring_back(1) and _files() == before and not GameSaves.deleted()["exists"], "and comes back as it was, backup and all")
	ok(FileAccess.get_modified_time(GameSaves.path_for(1)) == time, "with the time it was played")
	# only one is kept
	GameSaves.set_aside(1)
	GameSaves.set_aside(2)
	ok(GameSaves.deleted_from() == 2 and _files().size() == 2, "deleting another lets the first go")
	# its slot is taken: the next empty one, and with none, the two change places
	_house(2, 3, "Cid")
	ok(GameSaves.back_to() == 1, "its slot taken, it goes to the first empty one")
	_house(1, 4, "Dov")
	_house(3, 5, "Eli")
	var full := _files()
	ok(GameSaves.back_to() == 2, "every slot taken, to its own")
	ok(GameSaves.bring_back(2), "which changes places")
	ok(FileAccess.get_file_as_string(GameSaves.path_for(2)) == before["save_2.json"] and GameSaves.deleted_from() == 2 and _files().size() == full.size(), "nothing is lost")
	ok(FileAccess.get_file_as_string(GameSaves.deleted_path(2)) == full["save_2.json"] and FileAccess.get_file_as_string(GameSaves.path_for(1)) == full["save.json"] and FileAccess.get_file_as_string(GameSaves.path_for(3)) == full["save_3.json"], "the one that was there is the deleted game now, and the others are untouched")
	ok(GameSaves.bring_back(3) and _files().size() == full.size() and GameSaves.deleted_from() == 3, "the same into a slot that was not its own")
	# a save whose main file is gone keeps its backup through it
	_wipe()
	_house(1, 1, "Ada")
	DirAccess.remove_absolute(GameSaves.path_for(1))
	ok(GameSaves.set_aside(1) and not GameSaves.peek(1)["exists"] and GameSaves.deleted()["restorable"] and GameSaves.bring_back(1) and GameSaves.peek(1)["valid"], "a game with only its backup left is moved and brought back too")
	_wipe()


func test_ironman_files() -> void:
	_wipe()
	_house(1, 1, "Ada", 1, {"ironman": true})
	var text := FileAccess.get_file_as_string(GameSaves.path_for(1))
	ok(_files().size() == 1, "an iron-man house has one file")
	GameSaves.set_aside(1)
	ok(_files().size() == 1 and GameSaves.export_text(1) == "", "deleting moves it: there is still one, and none to export")
	ok(GameSaves.bring_back(1) and _files().size() == 1 and FileAccess.get_file_as_string(GameSaves.path_for(1)) == text, "and it comes back at the same moment of its life, no earlier")
	ok(not GameSaves.bring_back(2), "once")
	_wipe()


# ---------------------------------------------------------------- the title

func test_no_save() -> void:
	_wipe()
	await _launch()
	ok(app.current is TitleScreen and app.dynasty == null, "a first launch opens on the title")
	ok(app.current.cont == null and not _said(app.current, "Continue") and not _said(app.current, "CONTINUE"), "with no word of continuing")
	ok(_focus() == app.current.new_button and app.current.new_button.text == "New game", "New game is the one to press")
	await _key(KEY_ENTER)
	ok(app.current.page == "new" and _said(app.current, "slot 1, which is empty"), "Enter opens the founding form, which says where the house will go")
	await _key(KEY_ESCAPE)
	ok(app.current.page == "menu" and _focus() == app.current.new_button, "and Escape comes back")
	app.current._show_page("slots")
	ok(_said(app.current, "No game is saved here yet"), "the saved games say there are none")


func test_card() -> void:
	_wipe()
	var d := _house(1, 7, "Theron", 7)
	d.world.year = 143.5
	d.world.visit("kingshold")
	d.heir.level = 12
	GameDynasty.save_path = GameSaves.path_for(1)
	d.save_to_disk()
	SavedWords.fake_now = FileAccess.get_modified_time(GameSaves.path_for(1)) + 3 * 86400
	await _launch()
	ok(app.current is TitleScreen and app.dynasty == null, "a launch with a house saved opens on the title, not in the world")
	var card: Node = app.current.find_child("LastGame", true, false)
	for words in ["House %s" % d.dynasty_name, d.heir.name, "level 12 Human Warrior", "generation 7", "Year 143", "Last stop: Kingshold", "Last played 3 days ago"]:
		ok(card != null and _said(card, words), "the card says %s" % words)
	ok(not _said(card, "Creative") and not _said(card, "Hard mode"), "and nothing of Creative or hard mode, which it is not")
	ok(_focus() == app.current.cont and app.current.cont.text == "Continue" and not app.pad.on, "Continue has the focus")
	var hs: Array = []
	for n in ["Main_new", "Main_slots", "Main_options"]:
		hs.append(_named(n).size.y)
	ok(app.current.cont.size.y > hs.max(), "and is the biggest button")
	var order: Array = ["Main_continue", "Main_new", "Main_slots", "Main_options"].map(func(n): return _named(n).get_global_rect().position.y)
	var sorted := order.duplicate()
	sorted.sort()
	ok(order == sorted, "then New game, Saved games and the rest")
	_house(1, 7, "Theron", 1, {}, GameCreative.preset())
	app.show_title()
	await _frames()
	ok(_said(app.current, "Creative."), "a creative house says so")
	_house(1, 7, "Theron", 1, {"permadeath": true})
	app.show_title()
	await _frames()
	ok(_said(app.current, "Hard mode: permadeath."), "and a hard-mode one")
	d.state = "ended"
	d.under = {"at": {"band": 1}}
	d.save_to_disk()
	app.show_title()
	await _frames()
	ok(_said(app.current, "The saga has ended."), "an ended saga is told")
	d.state = "life"
	d.save_to_disk()
	app.show_title()
	await _frames()
	ok(_said(app.current, "In the underworld."), "and an heir left below")
	SavedWords.fake_now = 0


func test_continue_by() -> void:
	for how in ["enter", "space", "a", "click", "tap"]:
		_wipe()
		_house(1, 7, "Theron")
		await _launch()
		match how:
			"enter":
				await _key(KEY_ENTER)
			"space":
				await _key(KEY_SPACE)
			"a":
				await _pad(JOY_BUTTON_A)
			"click":
				await _click(app.current.cont)
			"tap":
				UiSettings.force_touch = 1
				app.show_title()
				await _frames()
				await _tap(app.current.cont)
				UiSettings.force_touch = 0
		await _frames()
		ok(app.current is LifeScreen and app.dynasty != null, "one press goes on with the game: %s" % how)
	# the pad and the arrows move from it at once
	_wipe()
	_house(1, 7, "Theron")
	await _launch()
	await _pad(JOY_BUTTON_DPAD_DOWN)
	ok(_focus() == _named("Main_new"), "down on the pad goes to New game, not Delete")
	await _pad(JOY_BUTTON_DPAD_UP)
	ok(_focus() == app.current.cont, "and back up")
	app.show_title()
	await _frames()
	ok(_focus() == app.current.cont, "a title laid out again has Continue ready for the pad too")
	await _launch()
	await _key(KEY_DOWN)
	ok(_focus() == _named("Main_new"), "the same for the arrow keys")


func test_last_played() -> void:
	_wipe()
	_house(1, 1, "Ada")
	_house(2, 2, "Bea", 4)
	app.use_slot(1)
	await _launch()
	# (the files are of the same second, or slot 2's is the newer)
	var info: Dictionary = app.current.last_game()
	ok(int(info["saved"]) >= int(GameSaves.peek(1)["saved"]), "the card is of the game played last (slot %d)" % info["slot"])
	app.use_slot(2)
	app.show_title()
	await _frames()
	ok(app.current.last_game()["slot"] == 2, "of two of the same second, the one in use")
	await _key(KEY_ENTER)
	await _frames()
	ok(app.slot == 2 and app.dynasty.gen == 4, "and Continue plays it")
	# any slot can be gone on with from Saved games
	app.leave_to_title()
	await _frames()
	await _click(_named("Main_slots"))
	ok(app.current.page == "slots" and _named("Continue_1") != null and _named("Delete_1") != null and _named("Continue_3") == null and _named("Delete_3") == null, "Saved games has a Continue and a Delete for each game")
	await _click(_named("Continue_1"))
	await _frames()
	ok(app.slot == 1 and app.dynasty.gen == 1, "and its Continue plays that one")


func test_delete_and_undo() -> void:
	_wipe()
	FileAccess.open(DIR + "exported.glsave", FileAccess.WRITE).store_string("a backup of the player's own")
	FileAccess.open(DIR + "challenges.cfg", FileAccess.WRITE).store_string("[best]")
	_house(2, 2, "Bea", 4)
	_house(1, 1, "Ada", 7)
	app.use_slot(1)
	await _launch()
	app.use_slot(1)
	app.show_title()
	await _frames()
	var before := _files()
	await _pad(JOY_BUTTON_DPAD_UP)
	ok(_focus() == _named("Delete_1"), "up from Continue is the card's Delete")
	await _pad(JOY_BUTTON_A)
	ok(_ask() != null and _files() == before, "which asks, and has deleted nothing")
	ok(_said(_ask(), "Delete House %s, generation 7?" % GameSaves.peek(1)["house"]) and _said(_ask(), str(GameSaves.peek(1)["heir"])), "naming what would be lost")
	ok(_focus() == _ask().keep_button and _ask().keep_button.text == "Keep it", "with the safe answer ready")
	await _pad(JOY_BUTTON_A)
	ok(_ask() == null and _files() == before and _focus() == _named("Delete_1"), "so a second press keeps the game")
	await _pad(JOY_BUTTON_A)
	await _pad(JOY_BUTTON_B)
	ok(_ask() == null and _files() == before and app.current.page == "menu", "B keeps it too")
	await _pad(JOY_BUTTON_A)
	await _pad(JOY_BUTTON_DPAD_RIGHT)
	ok(_focus() == _ask().yes_button, "the other answer is a move away")
	await _pad(JOY_BUTTON_A)
	await _frames()
	ok(not GameSaves.peek(1)["exists"] and GameSaves.peek(2)["exists"], "and deletes that game alone")
	var after := _files(["save_deleted_1.json", "save_deleted_1.json.bak"])
	ok(after.size() == before.size() - 2 and after.keys().all(func(f): return after[f] == before[f]), "no other file is touched: the other slot, an exported backup, the records")
	ok(_said(app.current, "was deleted from slot 1") and _focus() == app.current.undo_button, "the title says so, with Undo ready")
	ok(app.current.last_game()["slot"] == 2 and app.current.cont != null, "and its card is the other game's")
	app.show_title()
	await _frames()
	ok(app.current.undo_button != null, "a title laid out again still offers Undo")
	await _pad(JOY_BUTTON_A)
	await _frames()
	ok(_files() == before and app.slot == 1, "Undo brings it back to the letter")
	ok(app.current.undo_button == null and _focus() == app.current.cont and app.current.last_game()["slot"] == 1, "onto the card, Continue ready again")


func test_delete_by_hand() -> void:
	for how in ["keys", "mouse", "touch"]:
		_wipe()
		_house(1, 1, "Ada", 7)
		UiSettings.force_touch = 1 if how == "touch" else 0
		await _launch()
		match how:
			"keys":
				await _key(KEY_UP)
				await _key(KEY_ENTER)
				ok(_ask() != null and _focus() == _ask().keep_button, "keys: Delete asks")
				await _key(KEY_ESCAPE)
				ok(_ask() == null and GameSaves.peek(1)["exists"], "keys: Escape keeps the game")
				await _key(KEY_ENTER)
				await _key(KEY_ENTER)
				ok(_ask() == null and GameSaves.peek(1)["exists"], "keys: Enter twice keeps it")
				await _key(KEY_ENTER)
				await _key(KEY_RIGHT)
				await _key(KEY_ENTER)
			"mouse":
				await _click(_named("Delete_1"))
				ok(_ask() != null, "mouse: Delete asks")
				await _click(_ask().keep_button)
				ok(_ask() == null and GameSaves.peek(1)["exists"], "mouse: Keep it keeps it")
				await _click(_named("Delete_1"))
				await _click(_ask().yes_button)
			"touch":
				await _tap(_named("Delete_1"))
				ok(_ask() != null, "touch: Delete asks")
				ok(not _ask().yes_button.get_global_rect().intersects(_named("Delete_1").get_global_rect()), "touch: a double tap does not fall on the answer that deletes")
				await _tap(_ask().yes_button)
		await _frames()
		ok(not GameSaves.peek(1)["exists"] and app.current.cont == null and not _said(app.current, "Continue"), "%s: deleted, and the title speaks of no game to continue" % how)
		match how:
			"keys":
				await _key(KEY_ENTER)
			"mouse":
				await _click(app.current.undo_button)
			"touch":
				await _tap(app.current.undo_button)
		await _frames()
		ok(GameSaves.peek(1)["valid"] and app.current.cont != null, "%s: and Undo brings it back" % how)
	UiSettings.force_touch = 0


func test_restore_later() -> void:
	_wipe()
	_house(1, 1, "Ada", 7)
	_house(2, 2, "Bea", 4)
	var ada := FileAccess.get_file_as_string(GameSaves.path_for(1))
	await _launch()
	app.current._ask_delete(1)
	await _frames()
	await _click(_ask().yes_button)
	await _launch()   # the game is closed and opened again
	ok(app.current.undo_button == null, "a later launch offers no Undo on the menu")
	app.current._show_page("slots")
	await _frames()
	ok(_named("RestoreDeleted") != null and _named("RestoreDeleted").text == "Restore the deleted game" and _said(app.current, "generation 7"), "but Saved games still restores the deleted game, and names it")
	# another deletion says what it pushes out
	app.current._ask_delete(2)
	await _frames()
	ok(_said(_ask(), "deleted before, could then no longer be brought back"), "deleting another says that this one would go")
	_ask().close()
	await _frames()
	await _click(_named("RestoreDeleted"))
	await _frames()
	ok(FileAccess.get_file_as_string(GameSaves.path_for(1)) == ada and _named("RestoreDeleted") == null and _said(app.current, "is back in slot 1"), "it comes back to its slot")
	# on this page Delete offers Undo in the same place
	await _click(_named("Delete_2"))
	await _click(_ask().yes_button)
	await _frames()
	ok(app.current.page == "slots" and _named("RestoreDeleted").text == "Undo", "Delete in Saved games offers Undo there")
	await _click(_named("RestoreDeleted"))
	await _frames()
	ok(GameSaves.peek(2)["valid"], "which works as well")


func test_swap() -> void:
	_wipe()
	_house(1, 1, "Ada", 7)
	GameSaves.set_aside(1)
	for n in [1, 2, 3]:
		_house(n, 10 + n, "Cid")
	await _launch()
	app.current._show_page("slots")
	await _frames()
	var before := _files()
	await _click(_named("RestoreDeleted"))
	ok(_ask() != null and _said(_ask(), "Every slot is in use") and _said(_ask(), "generation 7") and _files() == before, "with every slot in use, restoring asks before two games change places")
	await _click(_ask().yes_button)
	await _frames()
	ok(GameSaves.peek(1)["gen"] == 7 and GameSaves.deleted()["valid"] and GameSaves.deleted()["gen"] == 1 and _files().size() == before.size(), "and then they do, none lost")


func test_new_game_slots() -> void:
	_wipe()
	_house(1, 1, "Ada", 7)
	_house(3, 3, "Cid", 3)
	await _launch()
	app.use_slot(1)
	var ada := FileAccess.get_file_as_string(GameSaves.path_for(1))
	await _click(_named("Main_new"))
	ok(_said(app.current, "slot 2, which is empty"), "the form says the house goes into the empty slot")
	app.current._start()
	await _frames()
	ok(app.slot == 2 and app.dynasty != null and GameSaves.peek(2)["valid"], "and it does, whatever slot was in use")
	ok(FileAccess.get_file_as_string(GameSaves.path_for(1)) == ada, "the house that was in use is untouched")
	# every slot full
	app.leave_to_title()
	await _frames()
	var bea := FileAccess.get_file_as_string(GameSaves.path_for(2))
	app.current._show_page("new")
	await _frames()
	ok(_said(app.current, "asked which one makes room"), "with every slot full the form says it will ask")
	var before := _files()
	app.current._start()
	await _frames()
	ok(_ask() != null and _ask().choices.size() == 3 and _said(_ask(), "gen 7") and _said(_ask(), "gen 3") and app.current is TitleScreen, "Begin asks which game makes room, showing each")
	ok(_focus() == _ask().keep_button, "going back is the answer that is ready")
	await _key(KEY_ESCAPE)
	ok(_ask() == null and app.current.page == "new" and _files() == before, "Escape goes back to the form with nothing changed")
	app.current._start()
	await _frames()
	await _click(_ask().find_child("Choose_1", true, false))
	ok(_ask() != null and _said(_ask(), "in place of House %s, generation 7?" % GameSaves.peek(1)["house"]) and _focus() == _ask().keep_button and _files() == before, "choosing one asks once more, by name, the safe answer ready")
	await _key(KEY_ENTER)
	ok(_ask() == null and _files() == before, "which keeps it")
	app.current._start()
	await _frames()
	await _click(_ask().find_child("Choose_1", true, false))
	await _click(_ask().yes_button)
	await _frames()
	ok(app.slot == 1 and app.dynasty != null and app.dynasty.gen == 1 and GameSaves.peek(1)["gen"] == 1, "the other founds the new house there")
	ok(FileAccess.get_file_as_string(GameSaves.deleted_path(1)) == ada and FileAccess.get_file_as_string(GameSaves.path_for(2)) == bea and GameSaves.peek(3)["gen"] == 3, "and the house that made room is the deleted game, the others as they were")


## The house last played stays in memory on the title: closing the game there must not write it into whatever slot is in use by then.
func test_title_writes_nothing() -> void:
	_wipe()
	_house(1, 1, "Ada", 7)
	await _launch()
	await _key(KEY_ENTER)
	await _frames()
	app.dynasty.heir.gold = 4321
	app.leave_to_title()
	await _frames()
	ok(GameSaves.load_file(GameSaves.path_for(1)).heir.gold == 4321, "leaving for the title saves the house")
	app.current._pick(2)
	app.notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	ok(not GameSaves.peek(2)["exists"], "closing the game on the title writes it into no other slot")
	app.current._delete(1)
	app.use_slot(1)
	app.notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	app.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	ok(not GameSaves.peek(1)["exists"], "nor back into the one it was deleted from")


func test_damaged() -> void:
	_wipe()
	_house(1, 1, "Ada", 7)
	FileAccess.open(GameSaves.path_for(1), FileAccess.WRITE).store_string("{ half a sa")
	await _launch()
	ok(_said(app.current, "could not be read. Continue goes on from its backup"), "a damaged save with a backup says what Continue does")
	await _key(KEY_ENTER)
	await _frames()
	ok(app.dynasty != null and app.dynasty.gen == 7, "and Continue does it")
	_wipe()
	FileAccess.open(GameSaves.path_for(1), FileAccess.WRITE).store_string("{ half a sa")
	await _launch()
	ok(app.current.cont == null and _said(app.current, "cannot be read") and _said(app.current, "Slot 1 holds a damaged save"), "one with no backup is told as it is, with no Continue")
	ok(_focus() == app.current.new_button, "New game is ready")
	app.current._show_page("new")
	await _frames()
	app.current._start()
	await _frames()
	ok(app.slot == 2 and FileAccess.get_file_as_string(GameSaves.path_for(1)) == "{ half a sa", "and a new house leaves the damaged file alone")
	app.leave_to_title()
	await _frames()
	ok(_said(app.current, "The save in slot 1 cannot be read"), "beside a game that can be read it is still told")
	_wipe()
	var d := _house(1, 1, "Ada", 7)
	var later := d.to_save()
	later["version"] = GameSaveVersion.CURRENT + 1
	FileAccess.open(GameSaves.path_for(1), FileAccess.WRITE).store_string(JSON.stringify(later))
	DirAccess.remove_absolute(GameSaves.path_for(1) + ".bak")
	await _launch()
	ok(_said(app.current, "newer version of the game") and GameSaves.peek(1)["why"] == "newer" and app.current.cont == null, "a save from a newer game says that, not that it is damaged")


func test_ironman() -> void:
	_wipe()
	_house(1, 1, "Ada", 7, {"ironman": true})
	var text := FileAccess.get_file_as_string(GameSaves.path_for(1))
	await _launch()
	ok(_said(app.current, "Hard mode: iron-man."), "the card marks an iron-man house")
	app.current._ask_delete(1)
	await _frames()
	await _click(_ask().yes_button)
	await _frames()
	ok(_files().size() == 1 and not GameSaves.peek(1)["exists"], "deleting it leaves one file, out of its slot")
	await _key(KEY_ENTER)
	await _frames()
	ok(_files().size() == 1 and FileAccess.get_file_as_string(GameSaves.path_for(1)) == text, "Undo brings back the same moment, and no copy stays behind")


func test_option() -> void:
	_wipe()
	_house(1, 1, "Ada", 7)
	await _launch()
	ok(app.current is TitleScreen and not UiSettings.open_last_game(), "the option is off at first")
	MenuPanel.last_tab = "general"
	app.open_menu()
	await _frames()
	var row: Node = app.current.find_child("OpenLast", true, false)
	ok(row != null and _said(app.current, "Open straight into my last game"), "the options have Open straight into my last game")
	(row.get_child(0) as Button).pressed.emit()
	ok(UiSettings.open_last_game(), "On is kept in the settings")
	await _launch()
	ok(app.current is LifeScreen and app.dynasty.gen == 7, "and the next launch goes straight on, to the screen Start in names")
	app.leave_to_title()
	await _frames()
	ok(app.current is TitleScreen and app.current.cont != null, "the title is a step away")
	GameSaves.delete(1)
	await _launch()
	ok(app.current is TitleScreen, "with no game it is the title all the same")
	UiSettings.set_open_last_game(false)


func test_bad_close() -> void:
	_wipe()
	_house(1, 1, "Ada", 7)
	app.queue_free()
	await _frames(2)
	app = null
	FileAccess.open(DIR + "session.mark", FileAccess.WRITE).store_string("running")
	UiSettings.set_open_last_game(true)
	await _launch()
	ok(app.closed_badly and app.current is TitleScreen and _said(app.current, "did not close properly") and _said(app.current, "Report a problem"), "after a bad close the title comes first with the report, whatever the option says")
	ok(_focus() == app.current.cont, "and Continue is still the one to press")
	UiSettings.set_open_last_game(false)
	app.closed_badly = false


## On a desktop and a phone, at the usual and the largest text, in high contrast: Continue is on the screen without scrolling, and nothing
## on the title, the saved games or a question runs out at the sides.
func test_layouts() -> void:
	_wipe()
	for n in [1, 2, 3]:
		_house(n, n, "Bartholomew", 7, {"permadeath": true, "ironman": true, "gen_cap": GameHardMode.caps()[0]} if n == 1 else {})
	var scales: Array = UiSettings.scales()
	for size in [Vector2i(1280, 720), Vector2i(844, 390), Vector2i(1024, 768)]:
		for s in [1.0, float(scales.max())]:
			for contrast in [false, true]:
				root.size = size
				UiSettings.force_touch = 1 if size.x == 844 else 0
				UiSettings.force_mobile = UiSettings.force_touch
				UiSettings.set_access("high_contrast", contrast)
				UiSettings.set_scale(s)
				UiSettings.apply(root)
				await _frames(2)
				app.show_title()
				await _frames(4)
				var tag := "%dx%d at %d%%%s" % [size.x, size.y, int(s * 100.0), " in high contrast" if contrast else ""]
				var room := Rect2(Vector2.ZERO, UiSettings.room(app))
				ok(room.grow(1.0).encloses(app.current.cont.get_global_rect()), "%s: Continue is on the screen (%s in %s)" % [tag, str(app.current.cont.get_global_rect()), str(room)])
				ok(_wide(app.current, room) == "", "%s: the title fits across (%s)" % [tag, _wide(app.current, room)])
				app.current._show_page("slots")
				await _frames(3)
				ok(_wide(app.current, room) == "", "%s: so do the saved games (%s)" % [tag, _wide(app.current, room)])
				app.current._ask_delete(1)
				await _frames(3)
				ok(_wide(_ask(), room) == "" and room.grow(1.0).encloses(_ask().keep_button.get_global_rect()) and room.grow(1.0).encloses(_ask().yes_button.get_global_rect()), "%s: and the question, both answers in sight" % tag)
				_ask().close()
				app.current._show_page("new")
				app.current._start()
				await _frames(3)
				ok(_wide(_ask(), room) == "" and room.grow(1.0).encloses(_ask().keep_button.get_global_rect()), "%s: and the choice of which makes room" % tag)
				_ask().close()
				await _frames(1)
	UiSettings.set_access("high_contrast", false)
	UiSettings.set_scale(1.0)
	UiSettings.force_touch = 0
	UiSettings.force_mobile = 0
	root.size = Vector2i(1280, 720)
	UiSettings.apply(root)
	await _frames(2)


## The first visible button or label that runs out at a side, "" when none does.
func _wide(n: Node, room: Rect2) -> String:
	if n is Control and not (n as Control).visible:
		return ""
	if (n is Button or n is Label) and (n as Control).is_visible_in_tree():
		var r := (n as Control).get_global_rect()
		if r.position.x < room.position.x - 1.0 or r.end.x > room.end.x + 1.0:
			return "%s %s" % [n.get("text"), str(r)]
	for c in n.get_children():
		var w := _wide(c, room)
		if w != "":
			return w
	return ""
