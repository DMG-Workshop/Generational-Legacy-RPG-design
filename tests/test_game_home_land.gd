## The home map made from the seed (world generation 1, GameHomeLand): the version gate (a new game gets it, a save keeps it, an old save
## and a corrupt value load as they should and an old save's world is the authored one, tile for tile), places that move with the seed and
## stay put for it, the coast, rivers that run down to a lake or the sea, lakes, beaches, the seam with the moat, and the locked digests of
## both generations. The 50-seed sweep of the playable rules is tests/test_game_home_land_seeds.gd.
## Run: godot --headless --path . -s res://tests/test_game_home_land.gd
extends SceneTree

## Digests of a strip of land across the home map (see _strip): generation 0 (the authored map, never to change: taken by the code before
## generation 1, 2024 being the seed of the old save in tests/fixtures/old_save_pr4_life.json) and generation 1.
const LEGACY := {7: 1107644595, 77: 419352806, 2024: 1597169787}
const SEEDED := {7: 1304206449, 77: 1356007475}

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
	test_gate()
	test_old_save()
	test_places()
	test_coast()
	test_rivers()
	test_lakes()
	test_digests()
	test_data()
	print("home land tests: %d checks, %d failures" % [checks, fails])
	quit(1 if fails > 0 else 0)


func dyn(seed_value: int) -> GameDynasty:
	var d := GameDynasty.new_game(seed_value, "Tess", "warrior", "faetouched", "human")
	d.pending_event = {}
	return d


## The authored tile of a place (generation 0): its map square's middle.
func authored(id: String) -> Vector2i:
	var scale := int(GameWorldGen.setting("scale"))
	for l in GameData.world["locations"]:
		if str(l["id"]) == id:
			return Vector2i(int(l["x"]) * scale + scale / 2, int(l["y"]) * scale + scale / 2)
	return GameWorldGen.NOWHERE


func test_gate() -> void:
	var d := dyn(5)
	ok(d.world_gen == GameWorldGen.WORLD_GEN and GameWorldGen.world_gen() == GameWorldGen.WORLD_GEN, "a new game gets the newest world generation (%d)" % d.world_gen)
	var saved := d.to_dict()
	ok(int(saved.get("world_gen", -1)) == GameWorldGen.WORLD_GEN, "and its save says so")
	var back := GameDynasty.from_dict(JSON.parse_string(JSON.stringify(saved)))
	ok(back.world_gen == d.world_gen, "a save loads with its world generation")
	var moved := 0
	for a in GameWorldGen.anchors():
		if Vector2i(int(a["x"]), int(a["z"])) != authored(str(a["id"])):
			moved += 1
	ok(moved >= 12, "a new game's places are not the authored ones (%d of 17 moved)" % moved)
	ok(GameDynasty.load_world_gen(null) == 0, "no world generation in a save: the authored map")
	ok(GameDynasty.load_world_gen("x") == 0 and GameDynasty.load_world_gen(NAN) == 0 and GameDynasty.load_world_gen(INF) == 0, "a corrupt one loads clean, as the authored map (as a corrupt town_gen does)")
	ok(GameDynasty.load_world_gen(-3) == 0 and GameDynasty.load_world_gen(99) == GameWorldGen.WORLD_GEN, "and one out of range is held in range")
	var plain := GameDynasty.new()
	ok(plain.world_gen == 0 and not plain.to_dict().has("world_gen") if plain.heir != null else plain.world_gen == 0, "a dynasty made by hand is of the authored map")


func test_old_save() -> void:
	# An old save (no world_gen) comes back with exactly the authored world: places where world.json puts them and the same land.
	var d := dyn(77)
	var old := d.to_dict()
	old.erase("world_gen")
	var back := GameDynasty.from_dict(JSON.parse_string(JSON.stringify(old)))
	ok(back.world_gen == 0 and GameWorldGen.world_gen() == 0, "an old save loads on the authored map")
	var kept := 0
	for a in GameWorldGen.anchors():
		if Vector2i(int(a["x"]), int(a["z"])) == authored(str(a["id"])):
			kept += 1
	ok(kept == 17, "every place of an old save stands where world.json puts it (%d of 17)" % kept)
	var hm := GameWorldGen.plot("hearthmere")
	ok(int(hm["x"]) == authored("hearthmere").x + 76 and int(hm["z"]) == authored("hearthmere").y + 2, "and the homestead where it was")
	ok(_strip(77) == int(LEGACY[77]), "the old save's land is the authored land, tile for tile: %d" % _strip(77))
	var s := GameSandbox.start(back)
	ok(s.heir == Vector2i(int(GameWorldGen.anchor(back.world.location)["x"]), int(GameWorldGen.anchor(back.world.location)["z"])) or not GameWorldGen.water_at(77, s.heir.x, s.heir.y), "the heir of an old save starts on dry land at home")
	# going back to the new game's world puts its own places back
	GameWorldGen.sync(d)
	ok(GameWorldGen.world_gen() == GameWorldGen.WORLD_GEN and Vector2i(int(GameWorldGen.anchor("hearthmere")["x"]), int(GameWorldGen.anchor("hearthmere")["z"])) != authored("hearthmere"), "going back to the new game puts its own places back")
	# a real save from before (a fixture written by an old build): the authored world, tile for tile, and the save stays without the field
	var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://tests/fixtures/old_save_pr4_life.json"))
	var fx := GameDynasty.from_dict(raw)
	ok(fx != null and fx.seed_value == 2024 and fx.world_gen == 0 and GameWorldGen.world_gen() == 0, "an old save file loads on the authored map")
	var fixed := 0
	for a in GameWorldGen.anchors():
		if Vector2i(int(a["x"]), int(a["z"])) == authored(str(a["id"])):
			fixed += 1
	ok(fixed == 17 and _strip(2024) == int(LEGACY[2024]), "its places and its land are the authored ones (%d of 17, strip %d)" % [fixed, _strip(2024)])
	ok(not fx.to_dict().has("world_gen"), "and saving it again writes no world generation")


func test_places() -> void:
	var at: Dictionary = {}
	for sd in [3, 4, 3]:
		GameWorldGen.use_world(sd, 1)
		var here := {}
		for a in GameWorldGen.zones():
			here[str(a["id"])] = Vector2i(int(a["x"]), int(a["z"]))
		if at.has(sd):
			ok(at[sd] == here, "the same seed puts every place in the same spot")
		at[sd] = here
	var differ := 0
	for id in at[3]:
		if at[3][id] != at[4][id]:
			differ += 1
	ok(differ >= 12, "another seed puts the places elsewhere (%d of %d)" % [differ, (at[3] as Dictionary).size()])
	ok(GameWorldGen.roads().size() >= 16, "the roads still join the linked places (%d)" % GameWorldGen.roads().size())
	var d := dyn(3)
	var t := GameWorldGen.tile(d, int(GameWorldGen.anchor("hearthmere")["x"]), int(GameWorldGen.anchor("hearthmere")["z"]))
	ok(str(t["place"]) == "hearthmere" and str(t["biome"]) == "plains" and not bool(t["water"]), "the start town is marked on its tile, in its own biome, dry")
	var s := GameSandbox.start(d)
	ok(not GameWorldGen.water_at(3, s.heir.x, s.heir.y) and GameWorldGen.in_home(s.heir.x, s.heir.y), "the heir starts on dry land at home (%s)" % str(s.heir))
	# What reads the places follows them: the spaces, travel, the airship's masts and the map.
	var hm := GameWorldGen.anchor("hearthmere")
	var w := GameSpaces.where(d)
	ok(Vector2(float(w["x"]), float(w["z"])).distance_to(Vector2(float(hm["x"]), float(hm["z"]))) < 60.0, "the family's place in the spaces is by the moved town (%s)" % str(w))
	var mast := GameAirship.arrival("hearthmere")
	ok(Vector2(mast).distance_to(Vector2(float(hm["x"]), float(hm["z"]))) < 80.0, "an airship lands by the moved town (%s)" % str(mast))
	var marks := GameWorldMap.markers(d)
	var found := false
	for m in marks:
		if str(m["id"]) == "hearthmere":
			found = Vector2(float(m["x"]), float(m["z"])).distance_to(Vector2(float(hm["x"]), float(hm["z"]))) < 1.0
	ok(found, "the world map marks the moved town where it stands")


func test_coast() -> void:
	var d := dyn(11)
	var sea := int(GameWorldGen.setting("sea_level"))
	var floor_h := sea - int(GameHomeLand.cfg("coast")["sea_floor"])
	var n := GameWorldGen.home_size()
	var seam := 0
	var looked := 0
	for i in n:
		for t in [Vector2i(i, 0), Vector2i(i, n - 1), Vector2i(0, i), Vector2i(n - 1, i)]:
			looked += 1
			var home := GameWorldGen.tile(d, t.x, t.y)
			var moat := GameWorldGen.tile(d, t.x - (1 if t.x == 0 else 0) + (1 if t.x == n - 1 else 0), t.y - (1 if t.y == 0 and t.x != 0 and t.x != n - 1 else 0) + (1 if t.y == n - 1 and t.x != 0 and t.x != n - 1 else 0))
			if str(home["body"]) != "sea" or int(home["height"]) != floor_h or int(moat["height"]) != floor_h or GameRelief.kind(home) != GameRelief.kind(moat):
				seam += 1
	ok(looked > 2000 and seam == 0, "the home map's border is the moat's own ocean, depth and look, all the way round (%d of %d differ)" % [seam, looked])
	var beach := 0
	var sea_n := 0
	var land := 0
	for z in range(0, n, 4):
		for x in range(0, n, 4):
			var b := GameWorldGen.body_at(11, x, z)
			if b == "sea":
				sea_n += 1
			elif b == "":
				land += 1
				if GameWorldGen.biome_at(11, x, z) == "coast":
					beach += 1
	var share := float(sea_n) / float(sea_n + land)
	ok(share > 0.1 and share < 0.45, "the sea takes a share of the home map (%.0f%%)" % (share * 100.0))
	ok(beach > 100, "and there are beaches along its shore (%d)" % beach)
	# The coast differs by seed.
	var differ := 0
	for z in range(0, n, 16):
		for x in range(0, n, 16):
			if (GameWorldGen.body_at(11, x, z) == "sea") != (GameWorldGen.body_at(12, x, z) == "sea"):
				differ += 1
	ok(differ > 40, "another seed has another coast (%d samples differ)" % differ)


func test_rivers() -> void:
	for sd in [2, 9]:
		GameWorldGen.use_world(sd, 1)
		var rivers := GameHomeLand.rivers(sd)
		ok(rivers.size() >= int(GameHomeLand.cfg("rivers")["min_rivers"]), "seed %d has rivers (%d)" % [sd, rivers.size()])
		var up := 0
		var ends := {}
		var dry_mouth := 0
		var wet := 0
		var tiles := 0
		for r in rivers:
			var lv: PackedFloat32Array = r["levels"]
			for i in range(1, lv.size()):
				if lv[i] > lv[i - 1] + 0.001:
					up += 1
			ends[str(r["end"])] = int(ends.get(str(r["end"]), 0)) + 1
			var p: PackedVector2Array = r["points"]
			if str(r["end"]) != "river":
				var last := p[p.size() - 1]
				var hit := false
				for dz in range(-4, 5):
					for dx in range(-4, 5):
						var b := GameWorldGen.body_at(sd, int(last.x) + dx, int(last.y) + dz)
						if b == ("sea" if str(r["end"]) == "sea" else "lake"):
							hit = true
				if not hit:
					dry_mouth += 1
			for i in range(0, p.size(), 3):
				tiles += 1
				var b := GameWorldGen.body_at(sd, int(round(p[i].x)), int(round(p[i].y)))
				if b in ["river", "ford", "lake", "sea"]:
					wet += 1
		ok(up == 0, "seed %d: no river's water rises downstream (%d)" % [sd, up])
		ok(int(ends.get("sea", 0)) >= 1 and dry_mouth == 0, "seed %d: rivers end in the sea, a lake or another river (%s), each mouth at its water (%d not)" % [sd, str(ends), dry_mouth])
		ok(tiles > 100 and float(wet) / float(tiles) > 0.85, "seed %d: the river lines are water on the ground (%d of %d)" % [sd, wet, tiles])
		# the water of a river runs down its tiles too: along each line, the river tiles never rise
		var rise := 0
		for r in rivers:
			var p: PackedVector2Array = r["points"]
			var last := 1 << 30
			for i in p.size():
				var x := int(round(p[i].x))
				var z := int(round(p[i].y))
				if GameWorldGen.body_at(sd, x, z) == "river":
					var h := GameWorldGen.height_at(sd, x, z)
					if h > last + 1:
						rise += 1
					last = mini(last, h)
		ok(rise == 0, "seed %d: a river's tiles never climb downstream (%d)" % [sd, rise])


func test_lakes() -> void:
	var with_lakes := 0
	for sd in [1, 3, 5, 8]:
		GameWorldGen.use_world(sd, 1)
		if not GameHomeLand.lakes(sd).is_empty():
			with_lakes += 1
		for l in GameHomeLand.lakes(sd):
			ok(float(l["level"]) >= float(GameWorldGen.setting("sea_level")), "seed %d: a lake lies at or over the sea" % sd)
	ok(with_lakes >= 3, "most seeds have lakes (%d of 4)" % with_lakes)


## A digest of a strip of tiles (every 3rd tile of rows across the home map) and their look.
func _strip(seed_value: int) -> int:
	var h := 0
	for z in range(0, GameWorldGen.home_size(), 40):
		for x in range(0, GameWorldGen.home_size(), 3):
			var s: Array = GameWorldGen._surface(seed_value, x, z)
			h = (h * 31 + str(s).hash()) & 0x7fffffff
	return h


func test_digests() -> void:
	for sd in LEGACY:
		GameWorldGen.use_world(sd, 0)
		ok(_strip(sd) == int(LEGACY[sd]), "generation 0 of seed %d is the authored land as it always was: %d" % [sd, _strip(sd)])
	for sd in SEEDED:
		GameWorldGen.use_world(sd, 1)
		var got := _strip(sd)
		GameWorldGen.use_world(sd + 1, 1)
		GameWorldGen.use_world(sd, 1)
		ok(_strip(sd) == got, "generation 1 of seed %d is the same after a switch away and back" % sd)
		ok(got == int(SEEDED[sd]), "generation 1 of seed %d answers as it did: %d" % [sd, got])


func test_data() -> void:
	var s: Dictionary = (GameWorldGen.data()["settings"] as Dictionary).duplicate(true)
	ok(GameHomeLand.validate(s).is_empty(), "the shipped settings.home is sound")
	s["home"]["coast"]["shelf"] = 99
	ok(not GameHomeLand.validate(s).is_empty(), "a shelf wider than the border's sea is refused")
	s = (GameWorldGen.data()["settings"] as Dictionary).duplicate(true)
	s["home"]["rivers"].erase("step")
	ok(not GameHomeLand.validate(s).is_empty(), "a missing setting is refused")
	s = (GameWorldGen.data()["settings"] as Dictionary).duplicate(true)
	s["home"]["layout"]["edge"] = 10
	ok(not GameHomeLand.validate(s).is_empty(), "places too near the border for the coast are refused")
