## Dungeons and caves laid out by the world's seed (GameDungeonPlan; `plans` in data/world/dungeons.json, `styles` in
## dungeon_themes.json and in mining.json's caves and mouths, `shapes` of its vaults): the floors differ from seed to seed and are the
## same for one seed; on many seeds every dungeon keeps its rooms that matter, its locks, its boss and can be walked through with its
## keys found before their doors, and every cave is one piece; a save from before `delve_gen` keeps exactly the old floors and caves;
## marks made in a new world mean the same after a save and load.
## Run: godot --headless --path . -s res://tests/test_game_dungeon_plan.gd
extends SceneTree

## The authored floors, layouts and props of every dungeon, and the caves, vaults and mouths of seed 5, as origin/main 517a0ac gave them
## (tools: JSON.stringify(..., "", true).sha256_text() over the same dictionaries; see _legacy_digests).
const OLD_DUNGEONS := "f75a338fc20bdebc6248cc2bb54c52de56b2d6f95c71e308743e2bc58f764aa6"
const OLD_CAVES := "6807707c7486a3605e5a4557e97d910adddeffa833daed9c10d0d44eda45ed81"
const SEEDS := 50

var fails := 0
var checks := 0


func ok(cond: bool, what: String) -> void:
	checks += 1
	if not cond:
		fails += 1
		print("FAIL: ", what)


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	GameData.load_all()
	ok(GameDungeonPlan.validate().is_empty(), "the plans' data is good: %s" % str(GameDungeonPlan.validate()))
	ok(GameDelve.validate().is_empty(), "the caves' data is good: %s" % str(GameDelve.validate()))
	test_load_gen()
	test_old_save()
	test_varied_and_stable()
	test_many_seeds()
	test_caves()
	test_marks()
	GameDungeonPlan.use(0, 0)
	print("dungeon plan tests: %d checks, %d failures" % [checks, fails])
	quit(1 if fails > 0 else 0)


static func _sig(place: String) -> String:
	var space := "world/" + place
	return JSON.stringify({"rooms": GameSpaces.rooms(space), "doors": GameSpaces._layout(space).get("doors", [])}, "", true)


func _legacy_digests(d: GameDynasty) -> Array:
	var all := {}
	for place in GameDungeons.dungeon_ids():
		var space := "world/" + str(place)
		all[place] = {"cells": GameInterior.cells(space), "layout": GameDungeons.layout(space), "props": GameDungeonArt.props(space), "rooms": GameSpaces.rooms(space)}
	var caves := {}
	for bx in range(-2, 3):
		for by in range(1, 40):
			for bz in range(-2, 3):
				var p := GameDelve.cave_pocket(d, bx, by, bz)
				if not p.is_empty():
					caves[p["id"]] = p["cells"]
				var v := GameDelve.vault_pocket(d, bx, by, bz)
				if not v.is_empty():
					caves[v["id"]] = v["cells"]
	for i in 8:
		var m := GameDelve.mouth_pocket(d, 40 + 37 * i, 90 - 11 * i)
		caves[m["id"]] = m["cells"]
	return [JSON.stringify(all, "", true).sha256_text(), JSON.stringify(caves, "", true).sha256_text()]


func test_load_gen() -> void:
	ok(GameDungeonPlan.load_gen(1) == 1 and GameDungeonPlan.load_gen(1.0) == 1 and GameDungeonPlan.load_gen(0) == 0, "a saved delve_gen loads")
	ok(GameDungeonPlan.load_gen("1") == 0 and GameDungeonPlan.load_gen(-4) == 0 and GameDungeonPlan.load_gen(2.5) == 0 and GameDungeonPlan.load_gen(NAN) == 0 and GameDungeonPlan.load_gen(null) == 0, "a bad one loads as 0")
	ok(GameDungeonPlan.load_gen(99) == GameDungeonPlan.CURRENT, "a newer one reads as this game's")
	var d := GameDynasty.new_game(11, "Tess", "warrior", "faetouched", "human")
	ok(d.delve_gen == GameDungeonPlan.CURRENT and int(d.to_dict().get("delve_gen", 0)) == GameDungeonPlan.CURRENT, "a new game is laid out by its seed and says so in its save")
	var back := GameDynasty.from_dict(JSON.parse_string(JSON.stringify(d.to_dict())))
	ok(back.delve_gen == GameDungeonPlan.CURRENT, "and keeps it through a save and load")


func test_old_save() -> void:
	var d := GameDynasty.new_game(5, "Tess", "warrior", "faetouched", "human")
	var dict := d.to_dict()
	dict.erase("delve_gen")   # a save from before
	var old := GameDynasty.from_dict(JSON.parse_string(JSON.stringify(dict)))
	ok(old.delve_gen == 0 and not old.to_dict().has("delve_gen"), "a save without delve_gen stays without it")
	ok(not GameDungeonPlan.active(), "loading it brings back the authored floors")
	var dg := _legacy_digests(old)
	ok(dg[0] == OLD_DUNGEONS, "an old save's dungeons are exactly as before (%s)" % dg[0])
	ok(dg[1] == OLD_CAVES, "and its caves, vaults and cave mouths too (%s)" % dg[1])
	for place in GameDungeons.dungeon_ids():
		ok(GameDungeons.solvable("world/" + str(place)), "the authored %s can still be walked through" % place)
	GameDungeonPlan.use_world(d)
	ok(GameDungeonPlan.active() and _legacy_digests(d)[0] != OLD_DUNGEONS, "a new game's dungeons are not the authored ones")


func test_varied_and_stable() -> void:
	var styles := {}
	for place in GameDungeons.dungeon_ids():
		var seen := {}
		for s in range(1, 9):
			GameDungeonPlan.use(s, 1)
			seen[_sig(str(place))] = true
			styles[str(GameDungeonPlan.current(str(place))["style"])] = true
		ok(seen.size() >= 7, "%s differs from seed to seed (%d floors in 8 seeds)" % [place, seen.size()])
		GameDungeonPlan.use(3, 1)
		var a := _sig(str(place))
		var lay_a := JSON.stringify(GameDungeons.layout("world/" + str(place)), "", true)
		GameDungeonPlan.forget()
		GameDungeonPlan.use(4, 1)
		GameDungeonPlan.use(3, 1)
		ok(_sig(str(place)) == a and JSON.stringify(GameDungeons.layout("world/" + str(place)), "", true) == lay_a, "%s is the same for the same seed" % place)
	ok(styles.size() >= 3, "every way of joining rooms is used (%s)" % str(styles.keys()))


## BFS over a dungeon's walkable cells from the way in, `closed` lock ids shut, solid things in the way.
func _reach(space: String, closed: Dictionary) -> Dictionary:
	var lay := GameDungeons.layout(space)
	var cells := GameInterior.cells(space)
	var shut := {}
	for lk in lay["locks"]:
		if closed.has(str(lk["id"])):
			shut["%d,%d" % [int(lk["x"]), int(lk["z"])]] = true
	var seen := {"0,0": true}
	var stack: Array = [Vector2i.ZERO]
	while not stack.is_empty():
		var c: Vector2i = stack.pop_back()
		for dir in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var n: Vector2i = c + dir
			var k := "%d,%d" % [n.x, n.y]
			if seen.has(k) or shut.has(k) or lay["solid"].has(k) or not GameInterior.passable(cells, n.x, n.y):
				continue
			seen[k] = true
			stack.append(n)
	return seen


func _beside(seen: Dictionary, x: int, z: int) -> bool:
	for dz in range(-1, 2):
		for dx in range(-1, 2):
			if seen.has("%d,%d" % [x + dx, z + dz]):
				return true
	return false


func test_many_seeds() -> void:
	var t0 := Time.get_ticks_usec()
	var bad := {}
	var fallbacks := 0
	var counts := {}
	for s in range(1, SEEDS + 1):
		GameDungeonPlan.use(s * 7919 + 13, 1)
		for place in GameDungeons.dungeon_ids():
			var p := str(place)
			var space := "world/" + p
			var plan := GameDungeonPlan.current(p)
			if int(plan["attempt"]) < 0:
				fallbacks += 1
			var ids := {}
			for rm in GameSpaces.rooms(space):
				ids[str(rm["id"])] = str(rm["role"])
			counts[ids.size()] = true
			var dg: Dictionary = GameDungeons.data()["dungeons"][p]
			var why := ""
			var rects: Array = GameSpaces.rooms(space).map(func(rm): return Rect2i(int(rm["rect"][0]), int(rm["rect"][1]), int(rm["rect"][2]), int(rm["rect"][3])))
			for i in rects.size():
				for j in range(i + 1, rects.size()):
					if (rects[i] as Rect2i).grow(1).intersects(rects[j]):
						why = "two rooms touch"
			if str(GameInterior.cells(space).get("0,0", "")) != "exit" or GameSpaces.entrance_room(space) == "":
				why = "no way in"
			if ids.size() > 10:
				why = "more than ten rooms"
			for k in dg.get("keys", []):
				if not ids.has(GameDungeonPlan.key_room(p, k)):
					why = "a key in no room"
			for pp in dg.get("people", []):
				if not ids.has(str(pp["room"])):
					why = "a person's room is gone"
			var lair := str(GameWorld.place(p).get("lair", ""))
			if lair != "" and (not ids.values().has("boss_lair") or (GameDungeons.layout(space)["boss"] as Dictionary).is_empty()):
				why = "no lair for the boss"
			for u in GameDungeonLoot.data()["dungeons"].get(p, {}).get("uniques", []):
				if not ids.values().has(str(u["role"])):
					why = "no room for the unique %s" % u["item"]
			var lay := GameDungeons.layout(space)
			if (lay["locks"] as Array).size() != (dg.get("locks", []) as Array).size():
				why = "a lock without its door"
			if not GameDungeons.solvable(space):
				why = "not solvable"
			# connected: every walkable cell is reached with every door open
			var cells := GameInterior.cells(space)
			var walk := 0
			for k in cells:
				if str(cells[k]) in GameInterior.WALKABLE and not lay["solid"].has(k):
					walk += 1
			if _reach(space, {}).size() != walk:
				why = "not one piece"
			# each key is found before its own door, and its door is the only way past it
			for lk in lay["locks"]:
				var seen := _reach(space, {str(lk["id"]): true})
				var found := false
				for c in lay["containers"]:
					if str(c.get("key", "")) == str(lk["key"]) and _beside(seen, int(c["x"]), int(c["z"])):
						found = true
				var inner := str(lk["rooms"][1])
				for rm in GameSpaces.rooms(space):
					if str(rm["id"]) == inner:
						var r: Array = rm["rect"]
						if seen.has("%d,%d" % [int(r[0]), int(r[1])]):
							why = "the room behind %s is reached round it" % lk["id"]
				if not found:
					why = "the key to %s is behind it" % lk["id"]
			if why != "":
				bad["%s seed %d" % [p, s]] = why
	var ms := float(Time.get_ticks_usec() - t0) / 1000.0
	ok(bad.is_empty(), "on %d seeds every dungeon keeps its rooms, locks, boss and uniques, is one piece and solvable with each key before its door: %s" % [SEEDS, str(bad)])
	ok(fallbacks == 0, "a plan always fits (%d fell back on the authored floor)" % fallbacks)
	ok(counts.size() >= 3, "the number of rooms varies (%s)" % str(counts.keys()))
	print("  %d dungeon plans checked in %.0f ms (%.1f ms each, with the checks)" % [SEEDS * GameDungeons.dungeon_ids().size(), ms, ms / float(SEEDS * GameDungeons.dungeon_ids().size())])
	var t1 := Time.get_ticks_usec()
	GameDungeonPlan.forget()
	GameDungeonPlan.use(424242, 1)
	for place in GameDungeons.dungeon_ids():
		GameDungeons.layout("world/" + str(place))
	print("  one world's six dungeons laid out in %.1f ms" % (float(Time.get_ticks_usec() - t1) / 1000.0))


func _joined(cells: Dictionary) -> bool:
	var floor_cells: Array = []
	for k in cells:
		if str(cells[k]) in ["cave_floor", "vault_floor"]:
			floor_cells.append(k)
	if floor_cells.is_empty():
		return false
	var seen := {floor_cells[0]: true}
	var stack: Array = [GameInterior._parse(floor_cells[0])]
	while not stack.is_empty():
		var c: Vector2i = stack.pop_back()
		for dir in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var k := "%d,%d" % [c.x + dir.x, c.y + dir.y]
			if not seen.has(k) and str(cells.get(k, "")) in ["cave_floor", "vault_floor"]:
				seen[k] = true
				stack.append(c + dir)
	return seen.size() == floor_cells.size()


func test_caves() -> void:
	var broken: Array = []
	var styles := {}
	var shapes := {}
	var sigs := {}
	var n := 0
	var t0 := Time.get_ticks_usec()
	for s in range(1, SEEDS + 1):
		var d := GameDynasty.new()
		d.seed_value = s * 104729 + 7
		d.delve_gen = GameDungeonPlan.CURRENT
		var sig := ""
		for bx in range(-1, 2):
			for by in range(1, 25):
				for bz in range(-1, 2):
					var p := GameDelve.cave_pocket(d, bx, by, bz)
					if not p.is_empty():
						n += 1
						styles[str(p["style"])] = true
						sig += str(p["cells"].size())
						if not _joined(p["cells"]):
							broken.append(p["id"])
					var v := GameDelve.vault_pocket(d, bx, by, bz)
					if not v.is_empty():
						n += 1
						shapes[str(v["shape"])] = true
						if not _joined(v["cells"]) or not _beside_floor(v["cells"], v["chest"]):
							broken.append(v["id"])
		for i in 4:
			var m := GameDelve.mouth_pocket(d, 30 + 53 * i, 70 + 17 * i)
			n += 1
			styles["mouth " + str(m["style"])] = true
			var door: Vector2i = m["door"]
			if not _joined(m["cells"]) or str(m["cells"].get("%d,%d" % [door.x, door.y], "")) != "cave_floor":
				broken.append(m["id"])
		sigs[sig] = true
	ok(broken.is_empty(), "on %d seeds every cave, cave mouth and vault is one piece, the way in open and each chest reachable: %s" % [SEEDS, str(broken.slice(0, 8))])
	ok(styles.size() >= 6 and shapes.size() == 3, "caves come in their styles and vaults in their shapes (%s, %s)" % [str(styles.keys()), str(shapes.keys())])
	ok(sigs.size() == SEEDS, "the caves differ from seed to seed")
	print("  %d caves, mouths and vaults in %.0f ms" % [n, float(Time.get_ticks_usec() - t0) / 1000.0])
	var d1 := GameDynasty.new()
	d1.seed_value = 99
	d1.delve_gen = 1
	var a := GameDelve.mouth_pocket(d1, 10, 10)
	GameDelve.reset()
	ok(JSON.stringify(GameDelve.mouth_pocket(d1, 10, 10)["cells"], "", true) == JSON.stringify(a["cells"], "", true), "and a cave is the same for the same seed")


func _beside_floor(cells: Dictionary, c: Vector2i) -> bool:
	for a in GameInterior.AROUND:
		if str(cells.get("%d,%d" % [c.x + a.x, c.y + a.y], "")) == "vault_floor":
			return true
	return false


## A container opened, a boss killed and a key held in a new world mean the same things after a save and load.
func test_marks() -> void:
	var d := GameDynasty.new_game(321, "Tess", "warrior", "faetouched", "human")
	var space := "world/hollow_barrow"
	var lay := GameDungeons.layout(space)
	var box: Dictionary = {}
	var keybox: Dictionary = {}
	for c in lay["containers"]:
		if c.has("key") and keybox.is_empty():
			keybox = c
		elif box.is_empty() and not c.has("key"):
			box = c
	ok(not box.is_empty() and not keybox.is_empty(), "the new barrow has a chest and a key")
	GameDungeons.mark(d, "o", "hollow_barrow", str(box["id"]))
	GameDungeons.use_thing(d, space, {"type": "container", "thing": keybox})
	GameDungeons.mark(d, "k", "hollow_barrow", str(lay["boss"]["key"]))
	var back := GameDynasty.from_dict(JSON.parse_string(JSON.stringify(d.to_dict())))
	var lay2 := GameDungeons.layout(space)
	var same := false
	for c in lay2["containers"]:
		if str(c["id"]) == str(box["id"]):
			same = int(c["x"]) == int(box["x"]) and int(c["z"]) == int(box["z"]) and str(c["room"]) == str(box["room"])
	ok(same and GameDungeons.container_open(back, space, str(box["id"])), "an opened chest is the same chest, still open, after a load")
	ok(GameDungeons.has_key(back, space, str(keybox["key"])), "a key held is still held")
	ok(GameDungeons.is_marked(back, "k", "hollow_barrow", str(lay2["boss"]["key"])) and str(lay2["boss"]["key"]) == str(lay["boss"]["key"]), "the boss killed is the same boss")
