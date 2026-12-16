## The land is kept in chunks of 16 x 16 tiles with a cap (GameWorldGen's surface store, settings.surface_chunks; the wilds' landmark
## cells, wilds.json cell_keep): the land is the same cold, warm, after chunks were let go and in any order of asking (a pure function of
## the seed and the tile, as before the store: LOCKED below, worked out by the code of the whole-world cache), the store never holds more
## than its cap however many chunks are swept, negative and far tiles work, and a long walk never stops finding landmarks (found_cap).
## Run: godot --headless --path . -s res://tests/test_game_chunk_store.gd
extends SceneTree

# GameWorldGen.tile over WINDOWS, as digested by _digest, taken with the per-tile cache this store replaced (the authored home map, world
# generation 0, as every old save has it).
const LOCKED := {5: 1712091904, 1234: 362697205}
# The same over the home map laid out from the seed (world generation 1, every new game), taken when it was made.
const SEEDED := {5: 1263154581, 1234: 2085646491}
const WINDOWS := [[-40, -40, 60, 60], [600, 600, 650, 650], [100000, -300, 100010, -290], [-1, -1, 17, 17]]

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
	test_locked()
	test_orders()
	test_cap()
	test_negative_and_keys()
	test_wilds_cells()
	test_found_cap()
	test_parse_and_map()
	test_data()
	print("chunk store tests: %d checks, %d failures" % [checks, fails])
	quit(1 if fails > 0 else 0)


func dyn(seed_value: int, gen: int = GameWorldGen.WORLD_GEN) -> GameDynasty:
	var d := GameDynasty.new_game(seed_value, "Tess", "warrior", "faetouched", "human")
	d.world_gen = gen
	GameWorldGen.sync(d)
	return d


func _digest(seed_value: int, gen: int = 0) -> int:
	var d := dyn(seed_value, gen)
	var h := 0
	for w in WINDOWS:
		for z in range(w[1], w[3]):
			for x in range(w[0], w[2]):
				h = (h * 31 + str(GameWorldGen.tile(d, x, z)).hash()) & 0x7fffffff
	return h


func _with_setting(key: String, v: Variant, fn: Callable) -> void:
	var s: Dictionary = GameWorldGen.data()["settings"]
	var was: Variant = s[key]
	s[key] = v
	fn.call()
	s[key] = was


func test_locked() -> void:
	for sd in LOCKED:
		GameWorldGen.clear_surface()
		ok(_digest(sd) == int(LOCKED[sd]), "seed %d: the land is what it was before the chunk store (%d)" % [sd, _digest(sd)])
	for sd in SEEDED:
		GameWorldGen.clear_surface()
		var got := _digest(sd, 1)
		ok(got == int(SEEDED[sd]) and _digest(sd, 1) == got, "seed %d: the home map laid out from the seed is what it was when it was made (%d)" % [sd, got])


## Tiles of every kind of place: chunk corners and edges, negatives, far out, the home map's edge and middle.
func _probe() -> Array:
	var out: Array = []
	for z in [-70000, -33, -17, -16, -15, -1, 0, 1, 15, 16, 17, 300, 319, 320, 639, 640, 641, 90000]:
		for x in [-100000, -48, -17, -16, -1, 0, 15, 16, 31, 32, 200, 333, 444, 639, 640, 4000]:
			out.append(Vector2i(x, z))
	return out


func _read(d: GameDynasty, order: Array) -> Dictionary:
	var got := {}
	for p in order:
		got[p] = str(GameWorldGen.tile(d, p.x, p.y))
	return got


func test_orders() -> void:
	var d := dyn(5)
	var probe := _probe()
	GameWorldGen.clear_surface()
	var cold := _read(d, probe)
	var warm := _read(d, probe)
	ok(cold == warm, "a warm store answers as a cold one")
	var rev := probe.duplicate()
	rev.reverse()
	GameWorldGen.clear_surface()
	ok(_read(d, rev) == cold, "asked in the opposite order: the same land")
	var shuffled := probe.duplicate()
	var r := RandomNumberGenerator.new()
	r.seed = 99
	for i in range(shuffled.size() - 1, 0, -1):
		var j := r.randi() % (i + 1)
		var t: Vector2i = shuffled[i]
		shuffled[i] = shuffled[j]
		shuffled[j] = t
	GameWorldGen.clear_surface()
	ok(_read(d, shuffled) == cold, "asked in a shuffled order: the same land")
	# A store of 64 chunks, swept far over so the probed chunks are let go again and again.
	_with_setting("surface_chunks", 64, func():
		GameWorldGen.clear_surface()
		var churned := {}
		for p in probe:
			churned[p] = str(GameWorldGen.tile(d, p.x, p.y))
			for k in 40:   # fill the store with other chunks so the oldest go
				GameWorldGen.tile(d, p.x + 16 * (k + 1), p.y + 16 * (k % 7))
		ok(churned == cold, "after chunks were let go and worked out again: the same land")
		ok(_read(d, probe) == cold, "and asked again")
	)
	# Another seed in between drops the first's tiles and gives back the same ones.
	var other := str(GameWorldGen.tile(dyn(6), 100, 100))
	ok(other != "" and _read(d, probe) == cold, "another seed asked in between changes nothing")
	# Each of a tile's accessors reads the same stored tile.
	var t := GameWorldGen.tile(d, 333, 444)
	ok(GameWorldGen.height_at(5, 333, 444) == int(t["height"]) and GameWorldGen.biome_at(5, 333, 444) == str(t["biome"]) and GameWorldGen.body_at(5, 333, 444) == str(t["body"]), "height_at, biome_at and body_at agree with tile")


func test_cap() -> void:
	_with_setting("surface_chunks", 64, func():
		GameWorldGen.clear_surface()
		var worst := 0
		var n := 0
		# One tile in each of 6,000 different chunks, over negative and far coordinates, and then a few more of each.
		for i in 6000:
			var cx := (i * 7919) % 4001 - 2000
			var cz := (i * 104729) % 3001 - 1500
			GameWorldGen._surface(5, cx * 16 + (i % 16), cz * 16 + (i * 3 % 16))
			worst = maxi(worst, GameWorldGen.surface_chunks())
			n += 1
		ok(worst <= 64, "sweeping %d chunks never keeps more than the cap of 64 (most kept: %d)" % [n, worst])
		ok(GameWorldGen.surface_chunks() >= 32, "and the store is not emptied: %d kept" % GameWorldGen.surface_chunks())
		# Tiles of one chunk filled all over: still one chunk, a fixed size.
		GameWorldGen.clear_surface()
		for z in 16:
			for x in 16:
				GameWorldGen._surface(5, -160 + x, -160 + z)
		ok(GameWorldGen.surface_chunks() <= 4, "a 16 x 16 block of tiles is kept in a few chunks: %d" % GameWorldGen.surface_chunks())
	)
	# With the shipped cap: a bigger sweep is bounded and its memory is the cap times the size of a chunk.
	GameWorldGen.clear_surface()
	var cap := GameWorldGen.surface_cap()
	var peak := 0
	for i in cap * 3:
		GameWorldGen._surface(5, (i % 90) * 16 - 700, (i / 90) * 16 - 300)
		peak = maxi(peak, GameWorldGen.surface_chunks())
	ok(peak <= cap, "with the shipped cap of %d chunks, %d swept: most kept %d" % [cap, cap * 3, peak])
	ok(peak * 256 * 8 <= cap * 2048, "the kept tiles take at most %d KB (a chunk is 2 KB)" % (cap * 2))
	GameWorldGen.clear_surface()
	ok(GameWorldGen.surface_chunks() == 0, "clear_surface lets everything go")


func test_negative_and_keys() -> void:
	var seen := {}
	var clash := 0
	for cz in range(-40, 40):
		for cx in range(-40, 40):
			var k := GameWorldGen.tile_key(cx, cz)
			if seen.has(k):
				clash += 1
			seen[k] = true
	ok(clash == 0, "no two chunks share a key, negative ones included")
	ok(GameWorldGen.tile_key(-1, 0) != GameWorldGen.tile_key(0, -1) and GameWorldGen.tile_key(4000000, 5) != GameWorldGen.tile_key(5, 4000000), "far chunks have their own keys")
	# A tile and the one a chunk away (and the one across zero) are different tiles of the store, not the same slot.
	var d := dyn(1234)
	GameWorldGen.clear_surface()
	var a := str(GameWorldGen.tile(d, -1, -1))
	var b := str(GameWorldGen.tile(d, 15, 15))
	var c := str(GameWorldGen.tile(d, -1, 15))
	GameWorldGen.clear_surface()
	ok(str(GameWorldGen.tile(d, 15, 15)) == b and str(GameWorldGen.tile(d, -1, 15)) == c and str(GameWorldGen.tile(d, -1, -1)) == a, "tiles either side of zero keep their own values")


func _wilds_view(d: GameDynasty) -> String:
	var s := ""
	for z in range(0, 640, 40):
		for x in range(0, 640, 40):
			for lm in GameWildsSites.within(d, float(x), float(z), 30.0):
				s += str(lm["id"]) + ","
			s += GameWildsSites.glyph_at(d, x + 3, z + 5) + ";"
	return s.sha256_text()


func test_wilds_cells() -> void:
	var d := dyn(5)
	GameWildsSites.clear_cells()
	var cold := _wilds_view(d)
	ok(_wilds_view(d) == cold, "landmarks asked twice are the same")
	var kept := GameWildsSites.cells_kept()
	ok(kept > 100, "the cells are kept while there is room: %d" % kept)
	var cap_ok := true
	var same := false
	_with_wilds_keep(64, func():
		GameWildsSites.clear_cells()
		var churned := _wilds_view(d)
		same = churned == cold
		for i in 3000:   # far cells, negative too
			GameWildsSites.within(d, float((i * 37) % 9000 - 4500), float((i * 61) % 9000 - 4500), 5.0)
			if GameWildsSites.cells_kept() > 64:
				cap_ok = false
		ok(same, "landmarks and glyphs are the same with the cells let go as they are asked for")
		ok(cap_ok, "the cells kept never pass the cap of 64 over 3000 far asks (now %d)" % GameWildsSites.cells_kept())
		ok(_wilds_view(d) == cold, "and the same again after the sweep")
	)
	GameWildsSites.clear_cells()
	var lm: Dictionary = GameWildsSites.within(d, 320.0, 320.0, 200.0)[0]
	GameWildsSites.clear_cells()
	ok(GameWildsSites.get_landmark(d, str(lm["id"])) == lm, "a landmark is found again by its id after the cells were let go")


func _with_wilds_keep(n: int, fn: Callable) -> void:
	var s: Dictionary = GameWilds.data()["settings"]
	var was: Variant = s["cell_keep"]
	s["cell_keep"] = n
	fn.call()
	s["cell_keep"] = was


func test_found_cap() -> void:
	var d := dyn(5)
	GameWildsSites.clear_cells()
	var lms: Array = []
	for lm in GameWildsSites.within(d, 320.0, 320.0, 400.0):
		var far := true
		for o in lms:
			if Vector2(float(lm["x"] - o["x"]), float(lm["z"] - o["z"])).length() < 60.0:
				far = false
		if far:
			lms.append(lm)
		if lms.size() >= 6:
			break
	ok(lms.size() == 6, "six landmarks far apart to find: %d" % lms.size())
	var s: Dictionary = GameWilds.data()["settings"]
	var was: Variant = s["found_cap"]
	s["found_cap"] = 3
	var pos := Vector2i.ZERO
	for lm in lms:
		pos = Vector2i(int(lm["x"]), int(lm["z"]))
		var fresh := GameWildsSites.discover_near(d, pos.x, pos.y, 1.5)
		ok(not fresh.is_empty() and GameWildsSites.is_found(d, str(lm["id"])), "a landmark far from the rest is still found with the list full (%s)" % str(lm["id"]))
		ok(d.wilds["found"].size() <= 3, "the list of found landmarks stays at the cap: %d" % d.wilds["found"].size())
	ok(GameWildsSites.is_found(d, str(lms[5]["id"])), "the one found last is kept")
	var gone := 0
	for lm in lms:
		if not GameWildsSites.is_found(d, str(lm["id"])):
			gone += 1
	ok(gone == 3, "of six found, the three furthest from the heir were forgotten: %d" % gone)
	s["found_cap"] = was


func test_parse_and_map() -> void:
	var N := GameWorldGen.NOWHERE
	ok(GameWildsSites.parse_id("lm:-5:-7") == Vector2i(-5, -7) and GameWildsSites.parse_id("lm:12:-3") == Vector2i(12, -3), "an id with negative tiles parses")
	ok(GameWildsSites.parse_id(GameWildsSites.make_id(-64000, 63999)) == Vector2i(-64000, 63999), "a far id round-trips")
	for bad in ["", "lm", "lm:1", "lm:1:2:3", "lm:a:2", "lm:1:", "xx:1:2", "lm:99999999999:1", "lm:1:-99999999999", "lm:-9223372036854775808:0", "lm:99999999999999999999:0", "lm:-2147483648:-2147483648", "lm:--1:2"]:
		ok(GameWildsSites.parse_id(bad) == N, "'%s' names no tile" % bad)
	ok(GameWildsSites.parse_id("lm:-1:-1") == Vector2i(-1, -1), "(-1, -1) is a tile now")
	ok(GameWildsSites.get_landmark(dyn(5), "lm:-2000000000:-2000000000").is_empty() and GameWildsSites.get_landmark(dyn(5), "lm:9999999999999:1").is_empty(), "a landmark id far outside the world names none")
	var step := int(GameWorldMap.setting("step"))
	ok(GameWorldMap.cell_of(-1, -1) == Vector2i.ZERO and GameWorldMap.cell_of(-5 * step - 1, 3) == Vector2i(0, 0), "a tile west or north of the map is in the first cell (rounded down, not towards zero)")
	ok(GameWorldMap.cell_of(step - 1, step) == Vector2i(0, 1) and GameWorldMap.cell_of(-2000000000, 2000000000) == Vector2i(0, GameWorldMap.cells() - 1), "cells keep their edges and a far tile is clamped")
	var t := GameWorldMap.tile_of(-3, GameWorldMap.cells() + 5)
	ok(GameWorldGen.in_home(t.x, t.y), "the tile of a cell outside the map is on the map: %s" % str(t))


func test_data() -> void:
	ok(GameWorldGen.validate().is_empty() and GameWilds.validate().is_empty(), "the data is sound: %s %s" % [str(GameWorldGen.validate()), str(GameWilds.validate())])
	var s: Dictionary = GameWorldGen.data()["settings"]
	var was: Variant = s["surface_chunks"]
	for bad in [0, 63, 100001, -5]:
		s["surface_chunks"] = bad
		ok(not GameWorldGen.validate().is_empty(), "surface_chunks %d is refused" % bad)
	s.erase("surface_chunks")
	ok(not GameWorldGen.validate().is_empty(), "a missing surface_chunks is refused")
	s["surface_chunks"] = was
	var w: Dictionary = GameWilds.data()["settings"]
	var kw: Variant = w["cell_keep"]
	for bad in [0, 63, 1000001]:
		w["cell_keep"] = bad
		ok(not GameWilds.validate().is_empty(), "cell_keep %d is refused" % bad)
	w["cell_keep"] = kw
