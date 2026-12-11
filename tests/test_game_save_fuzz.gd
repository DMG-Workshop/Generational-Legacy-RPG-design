## Save fuzzing: a real save from a played autopilot house, with one value at a time swapped for a value of the
## wrong kind or size (null, a huge number, -1, a word, an empty list or table, a list holding a huge number, a
## table holding null). Every such save either loads, in time, and plays on, or is turned away with a reason; it
## never hangs and never logs a SCRIPT ERROR (the run's output is checked for one). The save's version and an
## unknown class are tested on their own.
## Run: godot --headless --path . -s res://tests/test_game_save_fuzz.gd   (add `-- verbose` to print each case)
extends SceneTree

const DIR := "user://test_save_fuzz/"
const BAD := [null, 1e300, -1, "banana", [], {}, [1e300], {"x": null}]
const LOAD_MS := 3000   # far above a real load (tens of ms); a hang is caught long before the suite times out

var checks := 0
var fails := 0
var verbose := false


func ok(cond: bool, what: String) -> void:
	checks += 1
	if not cond:
		fails += 1
		print("FAIL: ", what)


func _init() -> void:
	verbose = OS.get_cmdline_user_args().has("verbose")
	DirAccess.make_dir_recursive_absolute(DIR)
	GameData.load_all()
	var base := _played_save()
	test_normal(base)
	test_version(base)
	test_unknown_class(base)
	test_state_and_gen(base)
	test_fuzz(base)
	DirAccess.remove_absolute(DIR + "save.json")
	print("save fuzz tests: %d checks, %d failures" % [checks, fails])
	quit(1 if fails > 0 else 0)


## A house the autopilot has played for a few lives, saved in the middle of one, read back as JSON (every
## number a float, as from a file).
func _played_save() -> Dictionary:
	var d := GameDynasty.new_game(33, "Fuzz", "warrior", "faetouched", "human")
	for i in 2:
		GameBot.live_life(d)
		GameBot.choose_best(d)
	for i in 40:
		if not GameBot.step(d):
			break
	if d.state != "life":
		GameBot.choose_best(d)
	return JSON.parse_string(JSON.stringify(d.to_save()))


## Loads `save` as a save file is loaded; the dynasty or null.
func _load(save: Variant) -> GameDynasty:
	var f := FileAccess.open(DIR + "save.json", FileAccess.WRITE)
	f.store_string(JSON.stringify(save))
	f.close()
	return GameSaves.load_file(DIR + "save.json")


func _play(d: GameDynasty, steps: int = 4) -> void:
	if d.state == "succession":
		GameBot.choose_best(d)
	for i in steps:
		if not GameBot.step(d):
			break


func test_normal(base: Dictionary) -> void:
	var d := _load(base)
	ok(d != null, "the played save loads")
	if d == null:
		return
	ok(JSON.stringify(d.to_save()) == JSON.stringify(_load(JSON.parse_string(JSON.stringify(d.to_save()))).to_save()), "a clean save round-trips exactly")


func test_version(base: Dictionary) -> void:
	for v in [1e300, -1e18, -2000000, -1, 0, 0.5, 1.5, "2", "banana", [], {}, [1e300], {"x": null}]:
		var save := base.duplicate(true)
		save["version"] = v
		var t := Time.get_ticks_msec()
		var d := _load(save)
		ok(Time.get_ticks_msec() - t < LOAD_MS, "version %s: no hang" % str(v))
		ok(d == null, "version %s is turned away" % str(v))
		ok(GameSaveVersion.upgrade(save.duplicate(true)) != "", "version %s: upgrade says why" % str(v))
		var block := GameSaves.BACKUP_PREFIX + Marshalls.raw_to_base64(JSON.stringify(save).to_utf8_buffer().compress(FileAccess.COMPRESSION_GZIP))
		var r := GameSaves.import_text(block)
		ok(not r["ok"] and str(r["error"]) != "", "version %s: import refused with a reason" % str(v))
		ok(GameReport.save_problem(save) != "", "version %s: a report's save is refused" % str(v))
	for v in [1, 1.0, GameSaveVersion.CURRENT, float(GameSaveVersion.CURRENT), null]:
		var save := base.duplicate(true)
		save["version"] = v
		ok(_load(save) != null, "version %s loads" % str(v))
	var save := base.duplicate(true)
	save.erase("version")
	ok(_load(save) != null, "a save with no version loads (as version 1)")
	save["version"] = GameSaveVersion.CURRENT + 1
	ok(GameSaveVersion.upgrade(save) == GameMessages.text("life", "replay_newer"), "a newer save still says so")


func test_unknown_class(base: Dictionary) -> void:
	var save := base.duplicate(true)
	save["heir"]["class_id"] = "mod_class_gone"
	save["heir"]["subclass"] = "mod_sub_gone"
	var d := _load(save)
	ok(d != null and GameData.classes.has(d.heir.class_id), "an unknown class loads as a known one")
	if d != null:
		_play(d, 10)
		ok(GameData.classes.has(d.heir.class_id), "and plays on")
	if save["candidates"] is Array and not save["candidates"].is_empty():
		save = base.duplicate(true)
		save["candidates"][0]["class_id"] = "mod_class_gone"
		d = _load(save)
		ok(d != null and (d.candidates.is_empty() or GameData.classes.has(d.candidates[0].class_id)), "an unknown candidate class loads as a known one")


func test_state_and_gen(base: Dictionary) -> void:
	for s in ["banana", "", "LIFE"]:
		var save := base.duplicate(true)
		save["state"] = s
		var d := _load(save)
		ok(d != null and d.state in ["life", "succession", "ended"], "state %s loads as a real one" % s)
	for g in [-1, 0, 1e300, -1e300, 2.5]:
		var save := base.duplicate(true)
		save["gen"] = g
		var d := _load(save)
		ok(d != null and d.gen >= 1 and d.gen < 1000000, "gen %s loads clamped (%s)" % [str(g), str(d.gen) if d != null else "null"])


## Every key at the top, in the heir, and in a few nested blocks, swapped for each bad value.
func test_fuzz(base: Dictionary) -> void:
	var paths: Array = []
	for k in base:
		paths.append([k])
	for k in base["heir"]:
		paths.append(["heir", k])
	for block in ["world", "quests", "party", "ages", "flags", "slain_bosses", "last_death", "house", "achievements"]:
		if base.get(block) is Dictionary:
			for k in base[block]:
				paths.append([block, k])
	for block in ["candidates", "echoes", "history", "journal"]:
		if base.get(block) is Array and not (base[block] as Array).is_empty():
			paths.append([block, 0])
			if base[block][0] is Dictionary:
				for k in base[block][0]:
					paths.append([block, 0, k])
	if base.get("party") is Dictionary and base["party"].get("members") is Array and not base["party"]["members"].is_empty():
		for k in base["party"]["members"][0]:
			paths.append(["party", "members", 0, k])
	for k in base["heir"].get("equipment", {}):
		paths.append(["heir", "equipment", k])
	var loaded := 0
	var slowest := 0
	for p in paths:
		for v in BAD:
			var save := base.duplicate(true)
			_put(save, p, v)
			if verbose:
				print("case ", p, " = ", v)
			var t := Time.get_ticks_msec()
			var d := _load(save)
			var ms := Time.get_ticks_msec() - t
			slowest = maxi(slowest, ms)
			ok(ms < LOAD_MS, "%s = %s loads in time (%d ms)" % [str(p), str(v), ms])
			if d == null:
				continue
			loaded += 1
			ok(JSON.stringify(d.to_save()) != "", "%s = %s saves again" % [str(p), str(v)])
			_play(d, 3)
			ok(true, "%s = %s plays on" % [str(p), str(v)])
	print("fuzz: %d cases over %d paths, %d loaded, slowest load %d ms" % [paths.size() * BAD.size(), paths.size(), loaded, slowest])
	ok(loaded > paths.size() * BAD.size() / 2, "most damaged saves still load (only the required core is turned away)")


func _put(root: Variant, path: Array, v: Variant) -> void:
	var at: Variant = root
	for i in path.size() - 1:
		at = at[path[i]]
	at[path[-1]] = v
