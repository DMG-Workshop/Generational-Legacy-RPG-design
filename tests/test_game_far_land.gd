## The far land (GameFarLand; the world of 128,000 x 128,000 tiles round the home map): a pure function of the seed and the tile, the same whatever
## was asked before it, with the home map and its moat untouched (HOME is the digest of the land there worked out by the code before the far land
## existed and is never regenerated), land and sea that make sense, memory bounded by the chunk caps, and the time to make a chunk far away.
## Run: godot --headless --path . -s res://tests/test_game_far_land.gd
extends SceneTree

# Over the home map and its moat (-250 to 890 every 7 tiles: GameWorldGen.tile) and the relief read at the home map's edge: taken before the far land
# (the authored home map, world generation 0, as every old save has it).
const HOME := {5: 1452981548, 1234: 1377740125, 77: 250036674}
# The same over the authored home map with its towns laid out by the seed (GameTownPlan.CURRENT, town_gen 2: their walls and the ground inside
# them kept clear of trees): taken when each gate came to stand where its road crosses the wall (town_gen 1, the first plans, was 1576941907,
# 1624828347 and 250036674: tests/test_game_spatial_index.gd pins those towns). Retaken only when a new town_gen comes in (a change to how the
# towns are laid out always is one; tests/test_game_town_plans.gd pins every generation's layouts). HOME above is an old save's (town_gen 0), which keeps the authored towns.
const HOME_TOWNS := {5: 1192554735, 1234: 1377740125, 77: 250036674}
# These three (HOME_TOWNS, SEEDED, SEEDED_CLEAR) hold for the towns of town_gen 2 and 3; the _4 ones are the same maps with those of
# town_gen 4 (more towns square), taken when it came in.
const HOME_TOWNS_4 := {5: 2060880697, 1234: 1624828347, 77: 250036674}
const SEEDED_4 := {5: 1484814768, 1234: 1909159011, 77: 1642749357}
const SEEDED_CLEAR_4 := {5: 1572422023, 1234: 446335073, 77: 389418176}
# And over a new game's home map, laid out from the seed (world generation 1: the places, the land and the water) with its towns laid out
# by the seed too. Regenerate (only for a change to how the home map is laid out) from this suite's FAIL lines.
const SEEDED := {5: 1484814768, 1234: 1577101847, 77: 1642749357}
# And with world generation 2 (the saves from before the towns stood apart: the same land with nothing standing on the roads, GameRoads.home_way).
const SEEDED_CLEAR := {5: 1572422023, 1234: 114277909, 77: 389418176}
# And a new game's (world generation 3: the towns set well apart, each with its farms), with the towns of town generation 4. Regenerate (only
# for a change to how a new home map is laid out) from this suite's FAIL lines.
const APART := {5: 1250231525, 1234: 1206874066, 77: 760466752}
# Over the far land itself (500 tiles scattered over the world, three small windows of it and the far places of five blocks: `_far_digest`).
# FAR_OLD is an old save's (far generation 0, settings.far): taken before far generations came in and never regenerated, so a save made
# before them sees exactly the far land it had. FAR_1 is far generation 1's (broader continents and land bridges), taken before generation 2
# came in and never regenerated, so a save made on it keeps its land. FAR is a new game's (GameFarLand.CURRENT, generation 2: clean coasts);
# regenerate it (only for a change to that generation's land) from this suite's FAIL lines.
const FAR_OLD := {5: 237721719, 1234: 1412454821, 77: 1443826636}
const FAR_1 := {5: 579551816, 1234: 1435529469, 77: 1770665154}
const FAR := {5: 88648504, 1234: 1321040176, 77: 928667256}
const BIOMES := ["plains", "forest", "hills", "mountains", "swamp", "tundra", "coast", "volcanic"]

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
	for t in ["test_home_unchanged", "test_far_unchanged", "test_bounds", "test_deterministic", "test_order", "test_sensible", "test_island", "test_extremes", "test_memory", "test_walk", "test_timing", "test_data"]:
		var t0 := Time.get_ticks_msec()
		call(t)
		print("  (%s: %.1f s)" % [t, float(Time.get_ticks_msec() - t0) / 1000.0])
	print("far land tests: %d checks, %d failures" % [checks, fails])
	quit(1 if fails > 0 else 0)


func dyn(seed_value: int, gen: int = GameWorldGen.WORLD_GEN) -> GameDynasty:
	var d := GameDynasty.new_game(seed_value, "Tess", "warrior", "faetouched", "human")
	d.world_gen = gen
	GameWorldGen.sync(d)
	return d


func _home_digest(seed_value: int, town_gen: int = 0, gen: int = 0) -> int:
	var d := dyn(seed_value, gen)
	d.town_gen = town_gen   # (0: an old save's towns, the authored ones)
	GameTownPlan.use(seed_value, town_gen)
	GameWorldGen.clear_surface()
	var h := 0
	for z in range(-250, 890, 7):
		for x in range(-250, 890, 7):
			h = (h * 31 + str(GameWorldGen.tile(d, x, z)).hash()) & 0x7fffffff
	for i in 640:
		h = (h * 31 + GameRelief.step_at(d, 0, i)) & 0x7fffffff
		h = (h * 31 + GameRelief.step_at(d, 639, i)) & 0x7fffffff
		h = (h * 31 + GameRelief.step_at(d, i, 0)) & 0x7fffffff
		h = (h * 31 + GameRelief.step_at(d, i, 639)) & 0x7fffffff
	return h


func test_home_unchanged() -> void:
	for sd in HOME:
		var got := _home_digest(sd)
		ok(got == int(HOME[sd]), "seed %d: the home map, its moat and its edge are what they were before the far land (%d)" % [sd, got])
	for sd in HOME_TOWNS:
		var got2 := _home_digest(sd, 3)
		ok(got2 == int(HOME_TOWNS[sd]), "seed %d, towns laid out by the seed: the home map is what it was when town plans came in (%d)" % [sd, got2])
	for sd in SEEDED_CLEAR:
		var got4 := _home_digest(sd, 3, 2)
		print("SEEDED_CLEAR DIGEST ", sd, " ", got4)
		ok(got4 == int(SEEDED_CLEAR[sd]), "seed %d, world generation 2 (the same land, nothing on the roads): the home map is what it was when the roads were cleared (%d)" % [sd, got4])
	for sd in SEEDED:
		var got3 := _home_digest(sd, 3, 1)
		ok(got3 == int(SEEDED[sd]), "seed %d, laid out from the seed (places, land and towns): the home map, its moat and its edge are what they were when it was made (%d)" % [sd, got3])
		var now := [_home_digest(sd, GameTownPlan.CURRENT), _home_digest(sd, GameTownPlan.CURRENT, 2), _home_digest(sd, GameTownPlan.CURRENT, 1)]
		ok(now == [HOME_TOWNS_4[sd], SEEDED_CLEAR_4[sd], SEEDED_4[sd]], "seed %d, with the towns of town generation 4: the same three maps are what they were when it came in (%s)" % [sd, str(now)])
	for sd in APART:
		var apart := _home_digest(sd, GameTownPlan.CURRENT, 3)
		ok(apart == int(APART[sd]), "seed %d, world generation 3 (the towns well apart, with their farms): the home map is what it was when it came in (%d)" % [sd, apart])
	# The legacy ocean tile, everywhere in the moat, whatever the seed.
	var d := dyn(5)
	var t := GameWorldGen.tile(d, -200, 300)
	ok(t["biome"] == "ocean" and t["height"] == 22 and t["body"] == "sea" and t["depth"] == 8 and t["node"].is_empty() and t["place"] == "", "the moat is the old ocean tile: %s" % str(t))


func _far_digest(seed_value: int, far_gen: int) -> int:
	var d := GameDynasty.new_game(seed_value, "Tess", "warrior", "faetouched", "human")
	d.far_gen = far_gen
	GameWorldGen.sync(d)
	GameWorldGen.clear_surface()
	var h := 0
	var rng := RandomNumberGenerator.new()   # (the test's own scatter of tiles, not the game's)
	rng.seed = 29
	var r := GameWorldGen.bounds()
	for i in 500:
		var x := rng.randi_range(r.position.x, r.end.x - 1)
		var z := rng.randi_range(r.position.y, r.end.y - 1)
		h = (h * 31 + str(GameWorldGen.tile(d, x, z)).hash()) & 0x7fffffff
	for w in [Vector2i(-30000, -20000), Vector2i(21000, 7000), Vector2i(-2400, 900)]:
		for z in range(w.y, w.y + 48, 3):
			for x in range(w.x, w.x + 48, 3):
				h = (h * 31 + str(GameWorldGen.tile(d, x, z)).hash()) & 0x7fffffff
	for b in [Vector2i(-40, 3), Vector2i(12, -30), Vector2i(25, 25), Vector2i(-3, -2), Vector2i(60, -70)]:
		for p in GameFarPlaces.places_of(d.seed_value, b):
			h = (h * 31 + ("%s|%s|%d|%d|%s" % [p["id"], p["type"], int(p["x"]), int(p["z"]), p["name"]]).hash()) & 0x7fffffff
	# The crossings (bridges and straits) of the middle of the world, and the tiles along and across the first bridge: none in generation 0.
	var walked := false
	for l in GameFarLand.links_in(d.seed_value, GameFarLand.settings(), Rect2i(-32000, -32000, 64000, 64000)):
		h = (h * 31 + ("%s|%s|%s|%.1f" % [l["kind"], l["a"], l["b"], l["half"]]).hash()) & 0x7fffffff
		if l["kind"] == "bridge" and not walked:
			walked = true
			var a: Vector2 = l["a"]
			var q: Vector2 = l["b"]
			var across := (q - a).normalized().orthogonal()
			for i in 33:
				for j in range(-40, 41, 8):
					var t := a.lerp(q, float(i) / 32.0) + across * float(j)
					h = (h * 31 + str(GameWorldGen.tile(d, int(t.x), int(t.y))).hash()) & 0x7fffffff
	return h


## The far land of an old save (far generation 0) is exactly what it was before far generations came in; a new game's is its own.
func test_far_unchanged() -> void:
	for sd in FAR_OLD:
		var got := _far_digest(sd, 0)
		ok(got == int(FAR_OLD[sd]), "seed %d, an old save's far land (far generation 0) and its places are what they were before far generations (%d)" % [sd, got])
	for sd in FAR_1:
		var got1 := _far_digest(sd, 1)
		ok(got1 == int(FAR_1[sd]), "seed %d, far land generation 1 and its places are what they were when it was made (%d)" % [sd, got1])
		ok(got1 != int(FAR_OLD[sd]) and got1 != int(FAR[sd]), "seed %d, generation 1's far land is neither an old save's nor a new game's" % sd)
	for sd in FAR:
		var got2 := _far_digest(sd, GameFarLand.CURRENT)
		ok(got2 == int(FAR[sd]), "seed %d, a new game's far land (far generation %d) and its places are what they were when it was made (%d)" % [sd, GameFarLand.CURRENT, got2])
		ok(got2 != int(FAR_OLD[sd]), "seed %d, a new game's far land is not an old save's" % sd)
	dyn(5)   # (back to a new game's far land for the tests after)


func test_bounds() -> void:
	var r := GameWorldGen.bounds()
	ok(r.size == Vector2i(128000, 128000) and r.position == Vector2i(-63680, -63680), "the world is 128,000 tiles a side with the home map in the middle: %s" % str(r))
	ok(GameWorldGen.home_bounds() == Rect2i(0, 0, 640, 640) and r.encloses(GameWorldGen.home_bounds()), "the home map keeps its coordinates, inside the world")
	ok(GameWorldGen.in_world(-50000, 60000) and not GameWorldGen.in_world(-70000, 0) and not GameWorldGen.in_world(127000, 127000), "tiles in the far land exist, and past the rim do not")


## A scatter of tiles over the whole world, past the moat (a fixed walk of numbers: the same on every run).
func _scatter(n: int, seed_value: int = 17) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var r := GameWorldGen.bounds()
	var out: Array = []
	for i in n:
		out.append(Vector2i(rng.randi_range(r.position.x, r.end.x - 1), rng.randi_range(r.position.y, r.end.y - 1)))
	return out


func _read(d: GameDynasty, order: Array) -> Dictionary:
	var got := {}
	for p in order:
		got[p] = str(GameWorldGen.tile(d, p.x, p.y))
	return got


func test_deterministic() -> void:
	var d := dyn(5)
	var pts := _scatter(400)
	pts.append_array([Vector2i(-60000, -60000), Vector2i(63000, 63000), Vector2i(-1000, 1000), Vector2i(320, -2000), Vector2i(-63680, -63680), Vector2i(64319, 64319)])
	GameWorldGen.clear_surface()
	var cold := _read(d, pts)
	var warm := _read(d, pts)
	ok(cold == warm, "a warm store answers as a cold one")
	GameWorldGen.clear_surface()
	ok(_read(dyn(5), pts) == cold, "another dynasty of the same seed: the same land")
	var other := _read(dyn(6), pts)
	var diff := 0
	for p in pts:
		if other[p] != cold[p]:
			diff += 1
	ok(diff > pts.size() / 2, "another seed is another land (%d of %d tiles differ)" % [diff, pts.size()])
	# The surface itself, straight from the generator, is what the store gives.
	var same := true
	for p in pts.slice(0, 100):
		var direct := GameFarLand.surface(5, p.x, p.y)
		if p.x < -256 or p.y < -256 or p.x >= 896 or p.y >= 896:
			if GameWorldGen._surface(5, p.x, p.y) != direct:
				same = false
	ok(same, "the store holds what GameFarLand makes")


func test_order() -> void:
	var d := dyn(1234)
	var pts := _scatter(300, 5)
	# A cluster of neighbours too: chunk edges and the corners between chunks.
	for dz in range(-17, 18, 3):
		for dx in range(-17, 18, 3):
			pts.append(Vector2i(-20000 + dx, 30000 + dz))
	GameWorldGen.clear_surface()
	var cold := _read(d, pts)
	var rev := pts.duplicate()
	rev.reverse()
	GameWorldGen.clear_surface()
	ok(_read(d, rev) == cold, "asked in the opposite order: the same land")
	var shuffled := pts.duplicate()
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	for i in range(shuffled.size() - 1, 0, -1):
		var j := rng.randi() % (i + 1)
		var t: Vector2i = shuffled[i]
		shuffled[i] = shuffled[j]
		shuffled[j] = t
	GameWorldGen.clear_surface()
	ok(_read(d, shuffled) == cold, "asked in a shuffled order: the same land")
	# A store of 64 chunks, so the chunks are let go and made again between asks.
	var s: Dictionary = GameWorldGen.data()["settings"]
	var was: Variant = s["surface_chunks"]
	s["surface_chunks"] = 64
	GameWorldGen.clear_surface()
	var churned := {}
	for p in pts:
		churned[p] = str(GameWorldGen.tile(d, p.x, p.y))
		for k in 30:
			GameWorldGen.tile(d, p.x + 16 * (k + 1), p.y - 16 * (k % 5))
	s["surface_chunks"] = was
	ok(churned == cold, "after chunks were let go and made again: the same land")
	# Another seed in between, and a chunk made whole (GameWorldGen.chunk) as against tile by tile.
	GameWorldGen.tile(dyn(9), 5000, 5000)
	ok(_read(d, pts) == cold, "another seed asked in between changes nothing")
	GameWorldGen.clear_surface()
	var ch := GameWorldGen.chunk(d, -1250, 1875)   # tiles (-20000, 30000) and on
	var match_all := true
	for dz in 16:
		for dx in 16:
			if str(ch["tiles"][dz][dx]) != str(GameWorldGen.tile(d, -20000 + dx, 30000 + dz)):
				match_all = false
	ok(match_all, "a chunk made whole is its tiles asked one by one")


func test_sensible() -> void:
	var d := dyn(5)
	var maxh := int(GameWorldGen.setting("max_height"))
	var sea := int(GameWorldGen.setting("sea_level"))
	var land := 0
	var wet := 0
	var seen := {}
	var bad := 0
	var nodes := 0
	var node_on_water := 0
	var n := 0
	for p in _scatter(3000, 41):
		var t := GameWorldGen.tile(d, p.x, p.y)
		n += 1
		seen[str(t["biome"])] = int(seen.get(str(t["biome"]), 0)) + 1
		var h := int(t["height"])
		if h < 0 or h > maxh or not (str(t["biome"]) in BIOMES) or (t["water"] and str(t["body"]) == "") or (not t["water"] and str(t["body"]) in ["sea", "lake", "river"]):
			bad += 1
		if str(t["body"]) == "sea" and h >= sea:
			bad += 1
		if str(t["body"]) == "" and h < sea:
			bad += 1
		if t["water"]:
			wet += 1
		else:
			land += 1
		if not t["node"].is_empty():
			nodes += 1
			if t["water"]:
				node_on_water += 1
	ok(bad == 0, "every far tile has a height in 0 to %d, a known biome and a body of water that agrees with its height (%d odd)" % [maxh, bad])
	var frac := float(land) / float(n)
	ok(frac > 0.25 and frac < 0.75, "land and sea both fill a good part of the world: %.0f%% land" % (frac * 100.0))
	var kinds := 0
	for b in BIOMES:
		if int(seen.get(b, 0)) > 0:
			kinds += 1
	ok(kinds >= 7, "the biomes of the home map all turn up in the far land: %s" % str(seen))
	ok(nodes > 0 and node_on_water == 0, "trees and plants stand on the far land, never in the water (%d)" % nodes)
	# Rivers and lakes are made as at home.
	var bodies := {}
	for p in _scatter(6000, 8):
		var b := GameWorldGen.body_at(5, p.x, p.y)
		bodies[b] = int(bodies.get(b, 0)) + 1
	ok(bodies.has("sea") and bodies.has("") and (bodies.has("river") or bodies.has("lake") or bodies.has("ford")), "dry land, sea and fresh water: %s" % str(bodies))
	# No cliffs: neighbouring land tiles differ by little (the same bound GameRelief climbs at home).
	var steep := 0
	var pairs := 0
	for p in _scatter(300, 77):
		var a := GameWorldGen.tile(d, p.x, p.y)
		var b := GameWorldGen.tile(d, p.x + 1, p.y)
		if not a["water"] and not b["water"]:
			pairs += 1
			if absi(int(a["height"]) - int(b["height"])) > 12:
				steep += 1
	ok(steep * 20 <= maxi(pairs, 1), "neighbouring far land differs by a few tiles of height, not cliffs (%d of %d steep)" % [steep, pairs])


## The home map stays an island: sea on every side for a good way out, and the rim of the world is sea.
func test_island() -> void:
	var d := dyn(5)
	var dry := 0
	var m := int(GameWorldGen.setting("moat"))
	for i in 64:
		var t := i * 10
		for p in [Vector2i(-m - 20, t), Vector2i(640 + m + 20, t), Vector2i(t, -m - 20), Vector2i(t, 640 + m + 20), Vector2i(-300, -300), Vector2i(950, 950), Vector2i(-300, 950), Vector2i(950, -300)]:
			if not GameWorldGen.tile(d, p.x, p.y)["water"]:
				dry += 1
	ok(dry == 0, "a stretch of sea runs round the home map past the moat (%d dry tiles)" % dry)
	var rim_dry := 0
	var r := GameWorldGen.bounds()
	for i in 80:
		var t := -60000 + i * 1500
		for p in [Vector2i(r.position.x, t), Vector2i(r.end.x - 1, t), Vector2i(t, r.position.y), Vector2i(t, r.end.y - 1)]:
			if not GameWorldGen.tile(d, p.x, p.y)["water"]:
				rim_dry += 1
	ok(rim_dry == 0, "the rim of the world is sea (%d dry tiles)" % rim_dry)
	# Land is found out there, though. In an old save's far land (generation 0: a maze of land over half the world) some tile within a few
	# thousand tiles west of home is dry; a new game's broader continents leave wider seas, so there it is looked for every way round home,
	# out to a fifth of the world (the widest sea round home on the seeds measured is under 9,000 tiles).
	d.far_gen = 0
	GameWorldGen.sync(d)
	var found := false
	for k in 40:
		var p := Vector2i(-1500 - k * 180, 320)
		if not GameWorldGen.tile(d, p.x, p.y)["water"]:
			found = true
	ok(found, "there is land within a few thousand tiles of home (an old save's far land)")
	for sd in [5, 11]:
		var dn := dyn(sd)
		var ways := 0
		for k in 16:
			var a := TAU * float(k) / 16.0
			for s in 80:
				var out := 1000.0 + float(s) * 300.0
				if not GameWorldGen.tile(dn, 320 + int(cos(a) * out), 320 + int(sin(a) * out))["water"]:
					ways += 1
					break
		ok(ways >= 8, "seed %d, a new game's broader continents: land is found out there on most ways out from home (%d of 16)" % [sd, ways])


func test_extremes() -> void:
	var d := dyn(5)
	for p in [Vector2i(1 << 40, 5), Vector2i(-(1 << 40), -(1 << 41)), Vector2i(2147483647, -2147483648), Vector2i(-1, -1), Vector2i(-257, 0), Vector2i(896, 896), Vector2i(-63680, 64319), Vector2i(64320, 0)]:
		var t := GameWorldGen.tile(d, p.x, p.y)
		ok(t.has("height") and int(t["height"]) >= 0, "tile %s is answered" % str(p))
	ok(GameWorldGen.tile(d, 1 << 40, 5)["biome"] == "ocean" and GameWorldGen.tile(d, 64320, 0)["biome"] == "ocean", "past the rim is the ocean tile")
	var nowhere := GameWorldGen.NOWHERE
	ok(GameWorldGen.tile(d, nowhere.x, nowhere.y)["biome"] == "ocean" and not GameWorldGen.in_world(nowhere.x, nowhere.y), "nowhere is off the world")
	ok(GameSandbox.load_at({"x": -30000, "z": 40000, "gen": 1, "place": "hearthmere"}).get("x", 0) == -30000 and GameSandbox.load_at({"x": 1 << 40, "z": 0, "gen": 1, "place": "hearthmere"}).is_empty() and GameSandbox.load_at({"x": NAN, "z": 0, "gen": 1, "place": "x"}).is_empty(), "a saved position in the far land loads, a corrupt one does not")
	# The same tile, asked by the chunk it is in or the one beside it, across zero.
	ok(str(GameWorldGen.tile(d, -1, -1)) == str(GameWorldGen.tile(d, -1, -1)) and GameWorldGen.tile_key(-1, -1) != GameWorldGen.tile_key(-1, 0), "tiles across zero have their own keys")


func test_memory() -> void:
	var s: Dictionary = GameWorldGen.data()["settings"]
	var was: Variant = s["surface_chunks"]
	s["surface_chunks"] = 64
	GameWorldGen.clear_surface()
	var worst := 0
	for i in 3000:
		var cx := (i * 7919) % 8001 - 4000
		var cz := (i * 104729) % 8001 - 4000
		GameWorldGen._surface(5, cx * 160 + (i % 16), cz * 160 + (i * 3 % 16))   # chunks tens of thousands of tiles apart, all over the world
		worst = maxi(worst, GameWorldGen.surface_chunks())
	s["surface_chunks"] = was
	ok(worst <= 64, "3000 chunks all over the world never keep more than the cap of 64 (most kept: %d)" % worst)
	GameWorldGen.clear_surface()
	var cap := GameWorldGen.surface_cap()
	var d := dyn(5)
	var peak := 0
	for i in 400:   # a 20 x 20 block of chunks made whole in the far land
		GameWorldGen.chunk(d, -3750 + i % 20, 3750 + i / 20)
		peak = maxi(peak, GameWorldGen.surface_chunks())
	ok(peak <= cap and peak == 400, "400 chunks made in the far land are kept as chunks, no more than the cap of %d (%d)" % [cap, peak])
	ok(GameWorldGen.runtime_place_count() == 0, "the far land adds no places to the world (nothing to grow with the walk)")
	var kept := GameWildsSites.cells_kept()
	for i in 200:
		GameWildsSites.within(d, float(-40000 + i * 211), float(25000 - i * 97), 10.0)
	ok(GameWildsSites.cells_kept() <= maxi(kept, int(GameWilds.setting("cell_keep"))), "landmark cells stay within their cap while walking the far land")
	GameWorldGen.clear_surface()


## A flat dry tile with nothing on it in the far land, found by walking a coarse grid from (-30000, -20000): (INT_MIN, INT_MIN) when there is none.
func _flat_spot(d: GameDynasty) -> Vector2i:
	for k in 8000:
		var p := Vector2i(-30000 + (k % 80) * 61, -20000 + (k / 80) * 61)
		var t := GameWorldGen.tile(d, p.x, p.y)
		if not t["water"] and str(t["body"]) == "" and t["node"].is_empty() and str(t["biome"]) in ["plains", "forest"]:
			var all_dry := true
			for o in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 1)]:
				var q := GameWorldGen.tile(d, p.x + o.x, p.y + o.y)
				if q["water"] or absi(int(q["height"]) - int(t["height"])) > 2:
					all_dry = false
			if all_dry:
				return p
	return GameWorldGen.NOWHERE


## The heir stands in the far land, walks, and the creatures are made there.
func test_walk() -> void:
	var d := dyn(5)
	var spot := _flat_spot(d)
	var found := not GameWorldGen.is_nowhere(spot)
	ok(found, "a flat dry spot to stand on in the far land")
	if not found:
		return
	d.sandbox_at = {"x": spot.x, "z": spot.y, "gen": d.gen, "place": str(d.world.location)}
	var sb := GameSandbox.start(d)
	ok(sb.heir == spot, "the heir starts in the far land where they were left: %s" % str(sb.heir))
	var moved := 0
	for dir in [Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(0, -1)]:
		var r := sb.can_step(dir.x, dir.y)
		if bool(r.get("ok", false)):
			moved += 1
	ok(moved > 0, "the heir can step on far land (%d of 4 ways)" % moved)
	sb.remember()
	ok(d.sandbox_at["x"] == sb.heir.x and d.sandbox_at["z"] == sb.heir.y, "and it is remembered (saved) at the far tile")


func test_timing() -> void:
	var d := dyn(5)
	GameWorldGen.clear_surface()
	var out := ""
	for c in [Vector2i(-60000, -60000), Vector2i(63000, 63000), Vector2i(-30000, 5000), Vector2i(20000, -45000)]:
		var t0 := Time.get_ticks_usec()
		var ch := GameWorldGen.chunk(d, c.x / 16, c.y / 16)
		var ms := float(Time.get_ticks_usec() - t0) / 1000.0
		out += " %s %.1f ms;" % [str(c), ms]
		ok(ms < 1000.0 and int(ch["size"]) == 16, "the chunk at %s is made in %.1f ms (a second at most)" % [str(c), ms])
	# A chunk of dry land (water, nodes and all) is the dear one.
	var land := _flat_spot(d)
	var lt0 := Time.get_ticks_usec()
	GameWorldGen.chunk(d, floori(float(land.x) / 16.0), floori(float(land.y) / 16.0))
	var land_ms := float(Time.get_ticks_usec() - lt0) / 1000.0
	out += " land chunk at %s %.1f ms;" % [str(land), land_ms]
	ok(land_ms < 1000.0, "a chunk of land is made in %.1f ms (a second at most)" % land_ms)
	# A past-the-rim chunk costs next to nothing.
	var t1 := Time.get_ticks_usec()
	GameWorldGen.chunk(d, 127000 / 16, 127000 / 16)
	var rim_ms := float(Time.get_ticks_usec() - t1) / 1000.0
	out += " (127000,127000) past the rim %.1f ms" % rim_ms
	# A view's worth: 7 x 7 chunks.
	var t2 := Time.get_ticks_usec()
	for cz in 7:
		for cx in 7:
			GameWorldGen.chunk(d, -2000 + cx, -3000 + cz)
	var view_ms := float(Time.get_ticks_usec() - t2) / 1000.0
	out += " 49 chunks %.0f ms (%.1f ms each)" % [view_ms, view_ms / 49.0]
	print("TIMING", out)
	ok(view_ms / 49.0 < 400.0, "a chunk in a view of 49 takes %.1f ms on average" % (view_ms / 49.0))


func test_data() -> void:
	ok(GameWorldGen.validate().is_empty(), "the data is sound: %s" % str(GameWorldGen.validate()))
	var s: Dictionary = GameWorldGen.data()["settings"]
	var far: Dictionary = s["far"]
	var cases := [["continent_scale", 0.0], ["open_sea", 0.5], ["home_sea_to", 10.0], ["rugged_to", 0.1], ["continent_octaves", 9], ["rim_sea", -1.0], ["land_gate_to", 0.0], ["beach_width", 0.0], ["river_end", 1.0], ["river_max_half", 0.1]]
	for c in cases:
		var was: Variant = far[c[0]]
		far[c[0]] = c[1]
		ok(not GameWorldGen.validate().is_empty(), "far.%s of %s is refused" % [c[0], str(c[1])])
		far[c[0]] = was
	var gone: Variant = far["hot_lift"]
	far.erase("hot_lift")
	ok(not GameWorldGen.validate().is_empty(), "a missing far.hot_lift is refused")
	far["hot_lift"] = gone
	for c in [["world_size", 0], ["world_size", 100], ["world_size", 5000000], ["world_size", 128001], ["moat", 0], ["moat", 27], ["moat", 5000]]:
		var was: Variant = s[c[0]]
		s[c[0]] = c[1]
		ok(not GameWorldGen.validate().is_empty(), "%s of %d is refused" % [c[0], c[1]])
		s[c[0]] = was
	# The far land generations (settings.far_gens, laid over settings.far) and their land bridges.
	var gens: Array = s["far_gens"]
	s.erase("far_gens")
	ok(not GameWorldGen.validate().is_empty(), "a missing settings.far_gens is refused (a new game's far land needs its generation)")
	s["far_gens"] = gens
	var g0: Dictionary = gens[0]
	g0["coast_wobble"] = 1.0
	ok(not GameWorldGen.validate().is_empty(), "a far generation's key that is no far land setting is refused")
	g0.erase("coast_wobble")
	g0["continent_octaves"] = 8
	ok(not GameWorldGen.validate().is_empty(), "a far generation is checked as settings.far is (continent_octaves 8 refused)")
	g0["continent_octaves"] = 5
	var br: Dictionary = g0["bridges"]
	for c in [["cell", 100.0], ["max_gap", 10000.0], ["apart", 5000.0], ["deep", 0.1], ["step", 2.0], ["side", 0.0], ["share", 1.5], ["half_min", 1.0], ["half_max", 200.0], ["edge", 0.0],
			["land", 0.5], ["land_top", 0.01], ["lift", -1.0], ["tries", 0], ["share", "half"], ["shoal", 0.05], ["shoal", 0.9]]:
		var was: Variant = br[c[0]]
		br[c[0]] = c[1]
		ok(not GameWorldGen.validate().is_empty(), "far_gens[0].bridges.%s of %s is refused" % [c[0], str(c[1])])
		br[c[0]] = was
	br.erase("wiggle")
	ok(not GameWorldGen.validate().is_empty(), "a missing bridges.wiggle is refused")
	br["wiggle"] = 36.0
	var co: Dictionary = gens[1]["coast"]
	for c in [["calm", -0.1], ["calm", 1.5], ["band", 0.0], ["band", -2.0], ["calm", "none"]]:
		var was: Variant = co[c[0]]
		co[c[0]] = c[1]
		ok(not GameWorldGen.validate().is_empty(), "far_gens[1].coast.%s of %s is refused" % [c[0], str(c[1])])
		co[c[0]] = was
	co.erase("band")
	ok(not GameWorldGen.validate().is_empty(), "a missing coast.band is refused")
	co["band"] = 7.0
	ok(GameWorldGen.validate().is_empty(), "and the data is sound again")
