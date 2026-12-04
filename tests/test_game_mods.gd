## Data mods (core/game/game_mods.gd, the Mods screen ui/play/mods_panel.gd, tools/mod_check.gd): the patch rules;
## with no mod the game reads exactly its own data and saves no new key; a mod's files reach GameData; the game's
## checks catch a mod that is half made (with the shape rule naming every missing field) and pass the example
## mod; the manifest's problems; the player's choice and order, and a mod that needs another; the start-up check
## (a passing set remembered, a failing one turned off with its reasons); saves and their mods; importing a .zip
## (data only, never code, never outside the mod's folder); and the screen.
## Run: godot --headless --path . -s res://tests/test_game_mods.gd
extends SceneTree

const ModsPanel := preload("res://ui/play/mods_panel.gd")
const DIR := "user://test_mods/"
const EXAMPLE := "res://examples/mods/moonlit_steel"

var checks := 0
var fails := 0


func ok(cond: bool, what: String) -> void:
	checks += 1
	if not cond:
		fails += 1
		print("FAIL: ", what)


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	GameData.load_all()
	_clean(DIR)
	DirAccess.make_dir_recursive_absolute(DIR + "mods")
	GameMods.dir = DIR + "mods/"
	GameMods.cfg_path = DIR + "mods.cfg"
	GameMods.reset()
	test_patch_rules()
	test_no_mods()
	test_example_reaches_the_data()
	test_checks()
	test_manifest()
	test_choice_and_order()
	test_boot()
	test_saves()
	test_import()
	await test_panel()
	GameMods.only = []
	GameMods.dir = GameMods.DIR
	GameMods.cfg_path = GameMods.CFG
	GameMods.reset()
	_clean(DIR)
	print("mods tests: %d checks, %d failures" % [checks, fails])
	quit(1 if fails > 0 else 0)


func _clean(path: String) -> void:
	if not DirAccess.dir_exists_absolute(path):
		return
	for sub in DirAccess.get_directories_at(path):
		_clean(path.path_join(sub))
	for f in DirAccess.get_files_at(path):
		DirAccess.remove_absolute(path.path_join(f))
	DirAccess.remove_absolute(path)


func _write(path: String, v: Variant) -> void:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(v if typeof(v) == TYPE_STRING else JSON.stringify(v))
	f.close()


func _copy_tree(from: String, to: String) -> void:
	DirAccess.make_dir_recursive_absolute(to)
	for sub in DirAccess.get_directories_at(from):
		_copy_tree(from.path_join(sub), to.path_join(sub))
	for f in DirAccess.get_files_at(from):
		_write(to.path_join(f), FileAccess.get_file_as_string(from.path_join(f)))


## A mod folder under the test's mods folder.
func _mod(id: String, files: Dictionary, manifest: Dictionary = {}) -> String:
	var at: String = GameMods.dir + id
	var m := {"id": id, "name": id.capitalize(), "version": "1.0", "author": "Test", "description": "", "requires": []}
	m.merge(manifest, true)
	_write(at.path_join("mod.json"), m)
	DirAccess.make_dir_recursive_absolute(at.path_join("data"))
	for rel in files:
		_write(at.path_join(rel), files[rel])
	return at


func test_patch_rules() -> void:
	var base := {"a": 1, "b": {"c": 2, "d": 3}, "list": [1, 2], "rows": [{"id": "x", "n": 1, "m": 1}, {"id": "y", "n": 2, "m": 2}]}
	var keep := base.duplicate(true)
	var over := {"a": 5, "b": {"c": null, "e": 4}, "list": [9], "rows": [{"id": "x", "n": 7}, {"id": "y", "$remove": true}, {"id": "z", "n": 3, "m": 3}], "new": {"k": null, "j": 1}}
	var out: Dictionary = GameMods.patch(base, over)
	ok(out["a"] == 5 and out["b"] == {"d": 3, "e": 4}, "tables merge key by key, and null takes a key away")
	ok(out["list"] == [9], "a list without ids is replaced")
	ok(out["rows"].size() == 2 and out["rows"][0] == {"id": "x", "n": 7, "m": 1} and out["rows"][1]["id"] == "z", "a list of entries merges by id: patched, removed, added")
	ok(out["new"] == {"j": 1}, "a new table comes in without its markers")
	ok(base == keep, "and nothing given is changed")
	ok(GameMods.patch(base, {"$replace": true, "only": 1}) == {"only": 1}, "$replace replaces the whole")


func test_no_mods() -> void:
	GameMods.reset()
	ok(GameMods.active().is_empty() and GameMods.stamp().is_empty(), "no mod is in play with none chosen")
	var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/creatures/creatures.json"))
	ok(GameData.load_json("res://data/creatures/creatures.json") == raw, "with no mod the game reads exactly its own data")
	var d := GameDynasty.new_game(5, "Tess", "warrior", "faetouched", "human")
	ok(not d.to_dict().has("mods"), "and a save gets no new key")
	ok(GameMods.boot()["ok"] and not GameMods.boot()["restart"], "the start-up check has nothing to do")


func test_example_reaches_the_data() -> void:
	GameMods.only = [EXAMPLE]
	GameMods.reset()
	ok(GameMods.active().size() == 1 and GameMods.active()[0]["id"] == "moonlit_steel", "the example mod is in play")
	var creatures: Array = GameData.load_json("res://data/creatures/creatures.json")["creatures"]
	var wolf: Dictionary = creatures.filter(func(c): return c["id"] == "wolf")[0]
	ok(int(wolf["hp"]) == 60 and wolf.has("atk"), "it toughens the wolf and keeps the rest of it")
	var feats: Array = GameData.load_json("res://data/feats/feats.json")["feats"]
	var cleave: Dictionary = feats.filter(func(f): return f["id"] == "cleave")[0]
	ok(feats.any(func(f): return f["id"] == "crescent_cut"), "it adds its feat")
	ok(int(cleave["cooldown"]) == 3 and str(cleave["name"]) == "Cleave", "and changes Cleave's wait, leaving the rest")
	ok((GameData.read("res://data/art/moves.json")["abilities"] as Dictionary).get("crescent_cut") == "bleed_cut", "the screens' own files are patched too")
	ok(GameMods.stamp() == [{"id": "moonlit_steel", "version": "1.0.0"}], "and saves would record it")


func test_checks() -> void:
	GameMods.only = [EXAMPLE]
	GameMods.reset()
	ok(GameMods.check().is_empty(), "the example mod passes every check: %s" % str(GameMods.check().slice(0, 3)))
	var bad := _mod("half_made", {"data/creatures/creatures.json": {"creatures": [{"id": "ember_fox", "name": "Ember Fox", "hp": 30}]},
		"data/feats/feats.json": {"feats": [{"id": "cleave", "cooldown": "long"}]}})
	GameMods.only = [bad]
	GameMods.reset()
	var shape := GameMods.shape_problems()   # computed from the files alone, so it can be asked in this run
	var has := func(list: Array, bit: String) -> bool: return list.any(func(p): return str(p).contains(bit))
	ok(has.call(shape, "ember_fox has no atk") and has.call(shape, "ember_fox has no born"), "the shape rule names every field a new creature lacks")
	ok(has.call(shape, "cooldown must be a number"), "and a value of the wrong kind")
	# every system keeps the data it has read, so a second set is checked as the game does it: in a fresh start
	var run := _mod_check([ProjectSettings.globalize_path(bad)])
	ok(int(run[0]) == 1 and str(run[1]).contains("spawn.json: the creature 'ember_fox' has no entry") and str(run[1]).contains("the creature ember_fox has no attack in foes"), "tools/mod_check.gd finds the rest with the game's own checks")
	var good := _mod_check([ProjectSettings.globalize_path(EXAMPLE)])
	ok(int(good[0]) == 0 and str(good[1]).contains("0 problems"), "and passes the example: %s" % str(good[1]).right(200))


## Runs tools/mod_check.gd on `folders` in a fresh Godot: [exit code, what it printed].
func _mod_check(folders: Array) -> Array:
	var out: Array = []
	var args := ["--headless", "--path", ProjectSettings.globalize_path("res://"), "-s", "res://tools/mod_check.gd", "--"] + folders
	var code := OS.execute(OS.get_executable_path(), args, out, true)
	return [code, "\n".join(out)]


func test_manifest() -> void:
	var none := GameMods.dir + "no_manifest"
	DirAccess.make_dir_recursive_absolute(none + "/data")
	ok(not GameMods.read_mod(none)["problems"].is_empty(), "a folder with no mod.json cannot be played")
	ok(not GameMods.read_mod(_mod("Bad-Id", {}, {"id": "Bad Id!"}))["problems"].is_empty(), "nor one with a bad id")
	_write(GameMods.dir + "broken/mod.json", {"id": "broken", "name": "Broken", "version": "1"})
	_write(GameMods.dir + "broken/data/x.json", "{ not json")
	ok(GameMods.read_mod(GameMods.dir + "broken")["problems"].any(func(p): return str(p).contains("does not parse")), "nor one whose data does not parse")
	ok(GameMods.read_mod(EXAMPLE)["problems"].is_empty(), "the example's manifest is sound")
	_clean(none)
	_clean(GameMods.dir + "Bad-Id")
	_clean(GameMods.dir + "broken")
	_clean(GameMods.dir + "half_made")


func test_choice_and_order() -> void:
	GameMods.only = []
	_mod("first", {"data/ui/mods.json": {"text": {"title": "First"}}})
	_mod("second", {"data/ui/mods.json": {"text": {"title": "Second"}}}, {"requires": ["first"]})
	GameMods.set_chosen([])
	GameMods.set_on("second", true)
	GameMods.reset()
	var found := {}
	for m in GameMods.scan():
		found[m["id"]] = m
	ok(GameMods.active().is_empty() and GameMods.why_off(found["second"], GameMods.chosen(), found).contains("first"), "a mod that needs one not on is left out, and says why")
	GameMods.set_on("first", true)
	GameMods.move("first", 1)   # chosen after the one that needs it
	GameMods.reset()
	ok(GameMods.chosen() == ["second", "first"] and GameMods.active().map(func(m): return m["id"]) == ["first", "second"], "a needed mod applies first, whatever the order")
	ok(str(GameData.read("res://data/ui/mods.json")["text"]["title"]) == "Second", "and a later mod wins where two change one thing")
	GameMods.set_on("second", false)
	GameMods.reset()
	ok(GameMods.chosen() == ["first"] and GameMods.active().size() == 1, "a mod is turned off")
	GameMods.set_chosen([])
	_clean(GameMods.dir + "first")
	_clean(GameMods.dir + "second")


func test_boot() -> void:
	GameMods.only = []
	_copy_tree(EXAMPLE, GameMods.dir + "moonlit_steel")
	GameMods.set_chosen(["moonlit_steel"])
	GameMods.reset()
	var r := GameMods.boot()
	ok(r["ok"] and not r["restart"] and str(GameMods._cfg().get_value("mods", "passed", "")) == GameMods.fingerprint(), "a sound set passes and is remembered")
	ok(GameMods.boot()["ok"], "and is not checked again until it changes")
	_mod("half_made", {"data/creatures/creatures.json": {"creatures": [{"id": "ember_fox", "name": "Ember Fox", "hp": 30}]}})
	GameMods.set_chosen(["moonlit_steel", "half_made"])
	GameMods.reset()
	r = GameMods.boot()
	ok(not r["ok"] and r["restart"] and GameMods.chosen().is_empty(), "a set with problems is turned off, and the game asks to start again")
	var why := GameMods.refused()
	ok(str(why["reason"]).contains("Half Made") and (why["problems"] as Array).any(func(p): return str(p).contains("ember_fox")), "the reason and the problems are kept to show")
	GameMods.clear_refused()
	ok(str(GameMods.refused()["reason"]) == "", "and can be dismissed")
	_clean(GameMods.dir + "half_made")
	GameMods.reset()


func test_saves() -> void:
	GameMods.only = [EXAMPLE]
	GameMods.reset()
	var d := GameDynasty.new_game(6, "Tess", "warrior", "faetouched", "human")
	var saved := d.to_dict()
	ok(saved.get("mods") == [{"id": "moonlit_steel", "version": "1.0.0"}], "a save records the mods it was made with")
	var back := GameDynasty.from_dict(JSON.parse_string(JSON.stringify(saved)))
	ok(back.mods == saved["mods"] and GameMods.differs(back.mods) == "", "and loads them; the same mods, nothing to say")
	GameMods.only = []
	GameMods.reset()
	ok(GameMods.differs(back.mods).contains("moonlit_steel") and GameMods.differs(back.mods).contains("no mods"), "played without them, the difference is told")
	GameMods.only = [EXAMPLE]
	GameMods.reset()
	var rec := GameReplay.begin(9, "Tess", "warrior", "faetouched", "human")
	ok(rec.start.get("mods") == [{"id": "moonlit_steel", "version": "1.0.0"}], "a replay records its mods")
	var rep := rec.to_dict()
	ok(GameReplay.check(rep)["ok"], "and plays with the same mods")
	GameMods.only = []
	GameMods.reset()
	ok(not GameReplay.check(rep)["ok"] and str(GameReplay.check(rep)["error"]).contains("moonlit_steel"), "but not without them, and says why")
	GameMods.only = [EXAMPLE]
	GameMods.reset()
	ok(not GameLegacyPlay.record("test_mods_challenge", 999999), "a challenge run with mods keeps no best score")
	GameMods.only = []
	GameMods.reset()
	saved["mods"] = [{"id": "Bad Id"}, 3, {"id": "fine", "version": 2}]
	ok(GameDynasty.from_dict(saved).mods == [{"id": "fine", "version": "2"}], "a damaged record loads clean")


func test_import() -> void:
	GameMods.only = []
	var zp := DIR + "pack.zip"
	var zip := ZIPPacker.new()
	zip.open(zp)
	for pair in [["moonlit/mod.json", JSON.stringify({"id": "zipped", "name": "Zipped", "version": "2.0", "author": "T"})],
			["moonlit/data/creatures/creatures.json", JSON.stringify({"creatures": [{"id": "wolf", "hp": 55}]})],
			["moonlit/sneaky.gd", "extends Node"], ["moonlit/readme.txt", "hello"]]:
		zip.start_file(pair[0])
		zip.write_file(str(pair[1]).to_utf8_buffer())
		zip.close_file()
	zip.close()
	var r := GameMods.import_zip(zp)
	ok(r["ok"] and r["id"] == "zipped", "a mod's zip is installed: %s" % r["message"])
	ok(FileAccess.file_exists(GameMods.dir + "zipped/data/creatures/creatures.json") and FileAccess.file_exists(GameMods.dir + "zipped/readme.txt"), "its data and words are unpacked")
	ok(not FileAccess.file_exists(GameMods.dir + "zipped/sneaky.gd"), "but never code")
	ok(not GameMods.chosen().has("zipped"), "and it is not turned on by itself")
	var evil := DIR + "evil.zip"
	zip = ZIPPacker.new()
	zip.open(evil)
	for pair in [["mod.json", JSON.stringify({"id": "evil", "name": "Evil", "version": "1"})], ["../escape.json", "{}"]]:
		zip.start_file(pair[0])
		zip.write_file(str(pair[1]).to_utf8_buffer())
		zip.close_file()
	zip.close()
	ok(not GameMods.import_zip(evil)["ok"] and not FileAccess.file_exists(GameMods.dir + "escape.json"), "a file that would land outside the mod's folder is refused")
	ok(not GameMods.import_zip(DIR + "nothing.zip")["ok"], "and a file that is not a zip")


func test_panel() -> void:
	GameMods.only = []
	GameMods.set_chosen([])
	GameMods.reset()
	var host := Control.new()
	root.add_child(host)
	var p: Control = ModsPanel.new()
	host.add_child(p)
	await process_frame
	ok(p.find_child("Mod_moonlit_steel", true, false) != null and p.find_child("Mod_zipped", true, false) != null, "the screen lists the mods found")
	(p.find_child("Toggle_zipped", true, false) as Button).pressed.emit()
	await process_frame
	ok(GameMods.chosen() == ["zipped"], "a mod is turned on from it")
	ok(p.find_child("Restart", true, false) != null, "and it says a restart applies it")
	host.queue_free()
	var host2 := Control.new()
	root.add_child(host2)
	var q: Control = ModsPanel.new()
	q.must_restart = true
	host2.add_child(q)
	await process_frame
	ok(q.find_child("Restart", true, false) != null and q.find_child("Toggle_zipped", true, false) == null, "after a refused start it offers only to start again")
	host2.queue_free()
	await process_frame
	GameMods.set_chosen([])
