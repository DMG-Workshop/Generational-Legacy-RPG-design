## Gaps in the data checks: every system's validate() is run by tools/check_data.gd; the balance range checks refuse
## values that cannot be played (negative, zero where it must not be, a chance above 1, NaN); and a mod file with a
## "$replace" or "$remove" that is not true or false, a null, or a replacement that drops what the game reads gives
## clean problems in tools/mod_check.gd, never a script error or a hang.
## Run: godot --headless --path . -s res://tests/test_game_validator_gaps.gd
extends SceneTree

const Check := preload("res://tools/check_data.gd")
const DIR := "user://test_gaps/"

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
	test_every_validator_is_run()
	test_ranges()
	test_markers()
	test_mod_check_tool()
	_clean(DIR)
	GameMods.only = []
	GameMods.reset()
	print("validator gap tests: %d checks, %d failures" % [checks, fails])
	quit(1 if fails > 0 else 0)


## Each file under core/game and ui/play with a no-argument `static func validate() -> Array` is named, as a class
## or a preloaded constant, in check_data.gd with `.validate()`.
func test_every_validator_is_run() -> void:
	var checker := FileAccess.get_file_as_string("res://tools/check_data.gd")
	var consts := {}
	for m in RegEx.create_from_string("const (\\w+) := preload\\(\"([^\"]+)\"\\)").search_all(checker):
		consts[m.get_string(2)] = m.get_string(1)
	var missing: Array = []
	var seen := 0
	for dir in ["res://core/game/", "res://ui/play/"]:
		for f in DirAccess.get_files_at(dir):
			if not f.ends_with(".gd"):
				continue
			var src := FileAccess.get_file_as_string(dir + f)
			if not src.contains("\nstatic func validate() -> Array:"):
				continue
			seen += 1
			var name := ""
			var cm := RegEx.create_from_string("(?m)^class_name (\\w+)").search(src)
			if cm != null:
				name = cm.get_string(1)
			elif consts.has(dir + f):
				name = consts[dir + f]
			if name == "" or not checker.contains(name + ".validate()"):
				missing.append(dir + f)
	ok(seen > 100, "the scan finds the validators (%d)" % seen)
	ok(missing.is_empty(), "every validator is run by check_data.gd: %s" % str(missing))


func test_ranges() -> void:
	ok(Check.ranges().is_empty(), "the game's own numbers are all in range: %s" % str(Check.ranges().slice(0, 3)))
	var has := func(list: Array, bit: String) -> bool: return list.any(func(p): return str(p).contains(bit))
	var bal: Dictionary = GameData.balance
	var keep := bal.duplicate(true)
	for case in [["potion_cost", -5, "potion_cost"], ["xp_base", 0, "xp_base"], ["mutation_chance", 2.0, "mutation_chance"], ["work_gold", NAN, "work_gold"], ["min_lifespan", 500000, "min_lifespan"], ["save_slots", 0, "save_slots"]]:
		bal[case[0]] = case[1]
		ok(has.call(Check.ranges(), case[2]), "balance %s = %s is refused" % [case[0], str(case[1])])
		bal[case[0]] = keep[case[0]]
	bal["years_per_action"]["rest"] = 0
	ok(has.call(Check.ranges(), "years_per_action rest"), "an action that takes no years is refused")
	bal["years_per_action"]["rest"] = keep["years_per_action"]["rest"]
	var c: Dictionary = GameData.creatures[0]
	var ck := c.duplicate(true)
	for case in [["hp", 0], ["hp", -3], ["atk", -1], ["defense", NAN], ["xp", -1], ["min_gen", 0]]:
		c[case[0]] = case[1]
		ok(has.call(Check.ranges(), "creature %s %s" % [c["id"], case[0]]), "creature %s = %s is refused" % [case[0], str(case[1])])
		c[case[0]] = ck[case[0]]
	c["inflicts"] = [{"id": "poison", "chance": 1.5, "turns": 0, "potency": 0.1}]
	ok(has.call(Check.ranges(), "inflicts chance") and has.call(Check.ranges(), "inflicts turns"), "a status chance above 1 and no turns are refused")
	c.erase("inflicts")
	if ck.has("inflicts"):
		c["inflicts"] = ck["inflicts"]
	var item: Dictionary = GameData.items[GameData.items.keys()[0]]
	var ik := item.duplicate(true)
	item["price"] = -10
	item["weight"] = INF
	var found := Check.ranges()
	ok(has.call(found, "price") and has.call(found, "weight"), "a negative price and an infinite weight are refused")
	item["price"] = ik["price"]
	item["weight"] = ik["weight"]
	var cls: Dictionary = GameData.classes[GameData.classes.keys()[0]]
	var hp: Variant = cls["base"]["hp"]
	cls["base"]["hp"] = 0
	ok(has.call(Check.ranges(), "base hp"), "a class with no HP is refused")
	cls["base"]["hp"] = hp
	var feat: Dictionary = GameData.feats["feats"][0]
	var cd: Variant = feat["cooldown"]
	feat["cooldown"] = -1
	ok(has.call(Check.ranges(), "cooldown"), "a feat with a negative cooldown is refused")
	feat["cooldown"] = cd
	ok(Check.ranges().is_empty(), "and everything is back as it was")


func test_markers() -> void:
	var base := {"a": 1, "rows": [{"id": "x", "n": 1}]}
	ok(GameMods.patch(base, {"$replace": {}}) == {"a": 1, "rows": [{"id": "x", "n": 1}]}, "a $replace that is not true replaces nothing, and is no error")
	ok(GameMods.patch(base, {"$replace": null}) == base, "nor is a null one")
	ok(GameMods.patch(base, {"$replace": "yes", "b": 2}) == {"a": 1, "rows": [{"id": "x", "n": 1}], "b": 2}, "nor a text one")
	ok(GameMods.patch(base, {"rows": [{"id": "x", "$remove": {}}]}) == {"a": 1, "rows": [{"id": "x", "n": 1}]}, "a $remove that is not true removes nothing")
	ok(GameMods.patch(base, {"rows": [{"id": "x", "$remove": true}]}) == {"a": 1, "rows": []}, "a $remove that is true still removes")
	# problems named from the files, before any system reads the data
	_clean(DIR)
	GameMods.dir = DIR + "mods/"
	var rel := "data/combat/martial.json"
	for case in [["empty", "{\"$replace\": {}}", "$replace must be true or false"], ["nothing", "{\"$replace\": null}", "$replace must be true or false"],
			["short", "{\"$replace\": true, \"x\": 1}", "the game's"], ["dropped", "{\"duels\": null}", "duels is gone"],
			["row", "{\"nested\": [{\"id\": \"a\", \"$remove\": \"yes\"}]}", "$remove must be true or false"]]:
		_mod(case[0], rel, case[1])
		GameMods.only = [DIR + "mods/" + case[0]]
		GameMods.reset()
		var found := GameMods.check()
		ok(found.any(func(p): return str(p).contains(case[2])), "%s: reported as '%s' (got %s)" % [case[0], case[2], str(found.slice(0, 2))])
		ok(found.size() < 30, "%s: a few clear lines, not a flood (%d)" % [case[0], found.size()])


func test_mod_check_tool() -> void:
	var timeout := OS.execute("timeout", ["--version"], [], true) == 0
	for case in [["empty", "{\"$replace\": {}}"], ["nothing", "{\"$replace\": null}"], ["short", "{\"$replace\": true}"], ["null_file", "null"], ["null_key", "{\"duels\": null}"]]:
		var mod := _mod("t_" + case[0], "data/combat/martial.json", case[1])
		var out: Array = []
		var args := ["--headless", "--path", ProjectSettings.globalize_path("res://"), "-s", "res://tools/mod_check.gd", "--", ProjectSettings.globalize_path(mod)]
		var code := -1
		if timeout:
			code = OS.execute("timeout", ["120", OS.get_executable_path()] + args, out, true)
		else:
			code = OS.execute(OS.get_executable_path(), args, out, true)
		var text := "\n".join(out)
		ok(code == 1 and text.contains("problem") and not text.contains("SCRIPT ERROR") and not text.contains("Parse Error"), "mod_check on %s ends with problems and no script error (exit %d): %s" % [case[0], code, text.right(300)])


func _mod(id: String, rel: String, text: String) -> String:
	var at := DIR + "mods/" + id
	_write(at.path_join("mod.json"), JSON.stringify({"id": id, "name": id.capitalize(), "version": "1.0", "author": "T", "description": "", "requires": []}))
	_write(at.path_join(rel), text)
	return at


func _write(path: String, text: String) -> void:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(text)
	f.close()


func _clean(path: String) -> void:
	if not DirAccess.dir_exists_absolute(path):
		return
	for sub in DirAccess.get_directories_at(path):
		_clean(path.path_join(sub))
	for f in DirAccess.get_files_at(path):
		DirAccess.remove_absolute(path.path_join(f))
	DirAccess.remove_absolute(path)
