## The spatial index of the world's places (GameSpatial; GameWorldGen's nearest_anchor, blend, zones_near, road_distance, road_segments_near;
## GameWildsSites.within): the answers are the same as the scans over every place that the index replaced (LOCKED below was worked out
## by those scans and is never regenerated), the same as a brute-force reference on thousands of random queries (home, negative, far, with
## thousands of extra places added), and the cost of a query stays flat as the places grow.
## Run: godot --headless --path . -s res://tests/test_game_spatial_index.gd
extends SceneTree

# _home_digest over the home square and its surroundings, taken with the scans over all the places this index replaced.
# Taken over an old save's home map (town_gen 0: the authored towns), as it was when the index came in.
const LOCKED := {5: 2031769175, 1234: 792095869, 77: 778980313}
# The same over the authored home map with its towns laid out by the seed (GameTownPlan, town_gen 2: each gate where its road crosses the
# wall), with the places scanned, and checked below against the grid searched with several bucket sizes. Regenerate (only for a change to
# what a home map holds, or a new town_gen: a change to how the towns are laid out always is one) from its "DIGEST PLANNED" lines.
const PLANNED := {5: 347119879, 1234: 1321495668, 77: 956877390}
# The same with the first town plans (town_gen 1, the saves founded from #292 to #294, on the authored home map): taken when town plans came
# in, and never regenerated: those saves keep those towns.
const FIRST_PLANS := {5: 1554432082, 1234: 1955961087, 77: 1641745562}
# And over a new game's home map, the places, land and water laid out from the seed (world generation 1) and the towns too: taken when it was
# made. Regenerate (only for a change to how the home map is laid out) from this suite's "SEEDED DIGEST" lines.
const SEEDED := {5: 1626242179, 1234: 254420955, 77: 877889192}
# The same with world generation 2 (the saves from before the towns stood apart: nothing stands on the roads).
const SEEDED_CLEAR := {5: 852651179, 1234: 223775957, 77: 71273369}
# PLANNED, SEEDED and SEEDED_CLEAR hold for the towns of town_gen 2 and 3; these are the same three with those of town_gen 4 (more towns
# square), taken when it came in ("DIGESTS 4" lines).
const TOWNS_4 := {5: [2107671674, 462155577, 1836048225], 1234: [281315912, 1925663399, 1895018401], 77: [1787626957, 320251272, 1661119097]}
# And a new game's (world generation 3: the towns set well apart, each with its farms), "APART DIGEST" lines.
const APART := {5: 545735851, 1234: 524086759, 77: 1062273321}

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
	for t in ["test_locked", "test_variants", "test_points", "test_lines", "test_world_queries", "test_runtime_places", "test_flat_cost", "test_data"]:
		var t0 := Time.get_ticks_msec()
		call(t)
		print("  (%s: %.1f s)" % [t, float(Time.get_ticks_msec() - t0) / 1000.0])
	print("spatial index tests: %d checks, %d failures" % [checks, fails])
	quit(1 if fails > 0 else 0)


func dyn(seed_value: int, town_gen: int = 0, gen: int = 0) -> GameDynasty:
	var d := GameDynasty.new_game(seed_value, "Tess", "warrior", "faetouched", "human")
	d.town_gen = town_gen   # (0: an old save's towns, the authored ones LOCKED was taken over)
	GameTownPlan.use(seed_value, town_gen)
	d.world_gen = gen   # (0: an old save's home map, the authored one)
	GameWorldGen.sync(d)
	return d


## Everything the index answers, over a grid that takes in the home square, its sea and the land outside it.
func _home_digest(seed_value: int, step: int = 9, town_gen: int = 0, gen: int = 0) -> int:
	var d := dyn(seed_value, town_gen, gen)
	GameWorldGen.clear_surface()
	var kinds: Array = GameWilds.data()["landmarks"].keys()
	kinds.sort()
	var h := 0
	var n := 0
	for z in range(-200, 840, step):
		for x in range(-200, 840, step):
			n += 1
			var near := GameWorldGen.nearest_anchor(float(x), float(z))
			var s := "%s|%s|%s|%s|%s|%s|%s" % [str(GameWorldGen.tile(d, x, z)), str(near["anchor"].get("id", "")), str(near["dist"]), str(GameWorldGen.blend(seed_value, float(x), float(z))),
				str(GameWorldGen.road_distance(float(x), float(z))), str(GameWilds.thin(x, z)), str(GameWorldGen.in_anchor_ground(x, z))]
			s += "|%s|%s" % [str(GameCamp.near_place(Vector2(float(x), float(z)))), str(GameRoads.lane(x, z))]
			if n % 3 == 0:
				s += "|%s" % str(GameWildsSites._spot_ok(d, str(kinds[n % kinds.size()]), x, z, false))
				s += "|%s" % str(GameGates._spot_ok(d, x, z))
			if n % 5 == 0:
				var ids: Array = []
				for lm in GameWildsSites.within(d, float(x), float(z), 60.0):
					ids.append(str(lm["id"]))
				s += "|%s|%s" % [",".join(ids), str(GameWildsSites.dungeon_near({"x": x, "z": z}).get("id", ""))]
			h = (h * 31 + s.hash()) & 0x7fffffff
	return h


func test_locked() -> void:
	for sd in [5, 1234, 77]:
		var got := _home_digest(sd)
		print("DIGEST ", sd, " ", got)
		if LOCKED.has(sd):
			ok(got == int(LOCKED[sd]), "seed %d: every answer of the places is what the scans gave (%d)" % [sd, got])
	# A new game's towns, laid out by the seed: the scans' answers are pinned, and the grid gives the very same ones.
	var was := GameSpatial.grid_from
	var cell: Variant = GameWorldGen.data()["settings"]["index_cell"]
	for sd in [5, 1234, 77]:
		GameSpatial.grid_from = was
		GameWorldGen._invalidate_index()
		var got := _home_digest(sd, 9, 3)
		print("DIGEST PLANNED ", sd, " ", got)
		if PLANNED.has(sd):
			ok(got == int(PLANNED[sd]), "seed %d, towns laid out by the seed: every answer of the places is the same as when town plans came in (%d)" % [sd, got])
		var want := _home_digest(sd, 31, GameTownPlan.CURRENT)
		GameSpatial.grid_from = 0
		for c in ([64, 7] if sd == 5 else [16]):
			GameWorldGen.data()["settings"]["index_cell"] = c
			GameWorldGen._invalidate_index()
			var grid := _home_digest(sd, 31, GameTownPlan.CURRENT)
			ok(grid == want, "seed %d, towns laid out by the seed, a grid searched with buckets of %d tiles: the scans' answers (%d, %d)" % [sd, c, grid, want])
		GameWorldGen.data()["settings"]["index_cell"] = cell
	GameSpatial.grid_from = was
	GameWorldGen._invalidate_index()
	for sd in FIRST_PLANS:
		var first := _home_digest(sd, 9, 1)
		ok(first == int(FIRST_PLANS[sd]), "seed %d, the first town plans (town_gen 1): every answer of the places is what it was when town plans came in (%d)" % [sd, first])
	GameTownPlan.use(5, 0)
	for sd in SEEDED:
		var seeded := _home_digest(sd, 9, 3, 1)
		print("SEEDED DIGEST ", sd, " ", seeded)
		ok(seeded == int(SEEDED[sd]), "seed %d, laid out from the seed (places, land and towns): every answer of the places is what the index gave when it was made (%d)" % [sd, seeded])
	for sd in SEEDED_CLEAR:
		var cleared := _home_digest(sd, 9, 3, 2)
		print("SEEDED_CLEAR DIGEST ", sd, " ", cleared)
		ok(cleared == int(SEEDED_CLEAR[sd]), "seed %d, world generation 2 (nothing on the roads): every answer of the places is what it was when the roads were cleared (%d)" % [sd, cleared])
	for sd in TOWNS_4:
		var now := [_home_digest(sd, 9, GameTownPlan.CURRENT), _home_digest(sd, 9, GameTownPlan.CURRENT, 1), _home_digest(sd, 9, GameTownPlan.CURRENT, 2)]
		print("DIGESTS 4 ", sd, " ", now)
		var apart := _home_digest(sd, 9, GameTownPlan.CURRENT, 3)
		print("APART DIGEST ", sd, " ", apart)
		ok(apart == int(APART[sd]), "seed %d, world generation 3 (the towns well apart, with their farms): every answer of the places is what it was when it came in (%d)" % [sd, apart])
		ok(now == TOWNS_4[sd], "seed %d, with the towns of town generation 4: every answer of the places is what it was when it came in (%s)" % [sd, str(now)])
	GameTownPlan.use(5, 0)


## Searching the grid (instead of scanning the few places), whatever the size of its buckets, gives the very same answers.
func test_variants() -> void:
	var was := GameSpatial.grid_from
	var cell: Variant = GameWorldGen.data()["settings"]["index_cell"]
	var want := _home_digest(5, 31)   # (a sparser sample, with the places scanned as they are by default)
	GameSpatial.grid_from = 0
	for c in [64, 16, 7, 300]:
		GameWorldGen.data()["settings"]["index_cell"] = c
		GameWorldGen._invalidate_index()
		var got := _home_digest(5, 31)
		ok(got == want, "seed 5, a grid searched with buckets of %d tiles: the same answers (%d)" % [c, got])
	GameSpatial.grid_from = was
	GameWorldGen.data()["settings"]["index_cell"] = cell
	GameWorldGen._invalidate_index()


# ---------------------------------------------------------------- against a brute-force reference

var rng := RandomNumberGenerator.new()


## A random point: home, just outside it, negative, far, and (now and then) on a lattice that makes equal distances.
func _point() -> Vector2:
	var pick := rng.randi() % 10
	if pick < 4:
		return Vector2(rng.randf_range(0.0, 640.0), rng.randf_range(0.0, 640.0))
	if pick < 6:
		return Vector2(rng.randf_range(-3000.0, 3000.0), rng.randf_range(-3000.0, 3000.0))
	if pick < 7:
		return Vector2(rng.randf_range(-120000.0, 120000.0), rng.randf_range(-120000.0, 120000.0))
	if pick < 8:
		return Vector2(float(rng.randi_range(-4, 14) * 32), float(rng.randi_range(-4, 14) * 32))
	return Vector2(rng.randf_range(-600.0, 1300.0), rng.randf_range(-600.0, 1300.0))


func _brute_nearest(list: Array, p: Vector2, k: int) -> Array:
	var ranked: Array = []
	for i in list.size():
		ranked.append([Vector2(p.x - float(list[i][0]), p.y - float(list[i][1])).length(), i])
	ranked.sort_custom(func(a, b): return a[0] < b[0] or (a[0] == b[0] and a[1] < b[1]))
	return ranked.slice(0, k)


func _same_nearest(got: Array, want: Array) -> bool:
	if got.size() != want.size():
		return false
	for j in got.size():
		if int(got[j]["i"]) != int(want[j][1]) or float(got[j]["dist"]) != float(want[j][0]):
			return false
	return true


func test_points() -> void:
	rng.seed = 11
	var was := GameSpatial.grid_from
	GameSpatial.grid_from = 0
	for n in [0, 1, 3, 17, 400, 1500]:
		for cell in [16.0, 100.0]:
			var idx := GameSpatial.new(cell)
			var list: Array = []
			for i in n:
				var q := _point() if i % 7 else Vector2(float(rng.randi_range(0, 20) * 32), float(rng.randi_range(0, 20) * 32))   # (a lattice: equal distances, duplicates)
				list.append([q.x, q.y])
				idx.add(q.x, q.y, i)
			var bad_near := 0
			var bad_within := 0
			for t in 120:
				var p := _point()
				for k in [1, 4, 9]:
					if not _same_nearest(idx.nearest(p.x, p.y, k), _brute_nearest(list, p, k)):
						bad_near += 1
				var r: float = [0.0, 5.0, 60.0, 300.0, 5000.0][t % 5]
				var got := idx.within(p.x, p.y, r)
				var want := PackedInt32Array()
				for i in n:
					if Vector2(p.x - float(list[i][0]), p.y - float(list[i][1])).length() <= r:
						want.append(i)
				if got != want:
					bad_within += 1
			ok(bad_near == 0 and bad_within == 0, "%d points in buckets of %d: nearest (k 1, 4, 9) and within match the scan on %d queries (%d, %d differ)" % [n, cell, 120 * 3, bad_near, bad_within])
	GameSpatial.grid_from = was


func test_lines() -> void:
	rng.seed = 12
	var was := GameSpatial.grid_from
	GameSpatial.grid_from = 0
	for n in [0, 1, 20, 500]:
		for cell in [64.0, 500.0]:
			var idx := GameSpatialLines.new(cell)
			var list: Array = []
			for i in n:
				var a := _point()
				var b := a + Vector2(rng.randf_range(-700.0, 700.0), rng.randf_range(-700.0, 700.0)) * (0.0 if i % 11 == 0 else 1.0)   # (some have no length)
				list.append([a.x, a.y, b.x, b.y])
				idx.add(a.x, a.y, b.x, b.y)
			var bad := 0
			var bad_near := 0
			for t in 150:
				var p := _point()
				var want := GameSpatialLines.NONE
				for r in list:
					want = minf(want, GameSpatialLines.distance_to(r, p))
				if idx.nearest_distance(p.x, p.y) != want:
					bad += 1
				var reach: float = [2.0, 40.0, 400.0][t % 3]
				var got := idx.near(p.x, p.y, reach)
				var in_got := {}
				for i in got:
					in_got[i] = true
				for i in n:
					if GameSpatialLines.distance_to(list[i], p) <= reach and not in_got.has(i):
						bad_near += 1
			ok(bad == 0 and bad_near == 0, "%d roads in buckets of %d: the nearest distance matches the scan and `near` misses none (%d, %d wrong of 150)" % [n, cell, bad, bad_near])
	GameSpatial.grid_from = was


## The old scans, written out over a list of places in their order.
func _ref_nearest_anchor(zones: Array, x: float, z: float) -> Dictionary:
	var best := {}
	var best_d := 1e18
	for a in zones:
		var dist := Vector2(x - float(a["x"]), z - float(a["z"])).length()
		if dist < best_d:
			best_d = dist
			best = a
	return {"anchor": best, "dist": best_d}


func _ref_blend(anchors: Array, seed_value: int, x: float, z: float, zones: Array) -> Dictionary:
	var near := _ref_nearest_anchor(zones, x, z)
	var fade := clampf(float(near["dist"]) / float(GameWorldGen.setting("anchor_lock")), 0.0, 1.0)
	var amp_w := float(GameWorldGen.setting("warp_amp")) * fade
	var wx := x + (GameWorldGen._fbm(seed_value, 11, x, z, float(GameWorldGen.setting("warp_scale")), 2) - 0.5) * 2.0 * amp_w
	var wz := z + (GameWorldGen._fbm(seed_value, 13, x, z, float(GameWorldGen.setting("warp_scale")), 2) - 0.5) * 2.0 * amp_w
	var ranked: Array = []
	for a in anchors:
		ranked.append([Vector2(wx - float(a["x"]), wz - float(a["z"])).length(), a])
	ranked.sort_custom(func(p, q): return p[0] < q[0])
	var biomes: Dictionary = GameWorldGen.data()["biomes"]
	var wsum := 0.0
	var base := 0.0
	var amp := 0.0
	for i in mini(int(GameWorldGen.setting("blend_nearest")), ranked.size()):
		var w := 1.0 / pow(float(ranked[i][0]) + 1.0, float(GameWorldGen.setting("blend_power")))
		var b: Dictionary = biomes[str(ranked[i][1]["biome"])]
		wsum += w
		base += w * float(b["base"])
		amp += w * float(b["amp"])
	return {"biome": str(ranked[0][1]["biome"]), "base": base / wsum, "amp": amp / wsum}


func _ref_road_distance(roads: Array, x: float, z: float) -> float:
	var best := 1e18
	var p := Vector2(x, z)
	for r in roads:
		var a := Vector2(float(r[0]), float(r[1]))
		var ab := Vector2(float(r[2]), float(r[3])) - a
		var t := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 0.0001), 0.0, 1.0)
		best = minf(best, p.distance_to(a + ab * t))
	return best


## The answers of GameWorldGen against the scans, over `zones` (all the ground), `anchors` (what the blend ranks) and `roads`.
func _check_world(label: String, zones: Array, anchors: Array, roads: Array, count: int) -> void:
	var bad := {"nearest": 0, "blend": 0, "road": 0, "near_zones": 0, "anchors_near": 0, "segments": 0}
	var seed_value := 5
	for t in count:
		var p := _point()
		var want := _ref_nearest_anchor(zones, p.x, p.y)
		var got := GameWorldGen.nearest_anchor(p.x, p.y)
		if got["dist"] != want["dist"] or str(got["anchor"].get("id", "")) != str(want["anchor"].get("id", "")):
			bad["nearest"] += 1
		if t % 6 == 0 and str(GameWorldGen.blend(seed_value, p.x, p.y)) != str(_ref_blend(anchors, seed_value, p.x, p.y, zones)):
			bad["blend"] += 1
		if GameWorldGen.road_distance(p.x, p.y) != _ref_road_distance(roads, p.x, p.y):
			bad["road"] += 1
		var reach: float = [0.0, 8.0, 30.0, 400.0][t % 4]
		var ids_want: Array = []
		for a in zones:
			if Vector2(p.x - float(a["x"]), p.y - float(a["z"])).length() - float(a["radius"]) <= reach:
				ids_want.append(str(a["id"]))
		var ids_got: Array = GameWorldGen.zones_near(p.x, p.y, reach).map(func(a): return str(a["id"]))
		if ids_got != ids_want:
			bad["near_zones"] += 1
		var r := reach + 60.0
		var anchors_want: Array = []
		for a in GameWorldGen.anchors():
			if Vector2(p.x - float(a["x"]), p.y - float(a["z"])).length() <= r:
				anchors_want.append(str(a["id"]))
		if GameWorldGen.anchors_near(p.x, p.y, r).map(func(a): return str(a["id"])) != anchors_want:
			bad["anchors_near"] += 1
		var segs := GameWorldGen.road_segments_near(p.x, p.y, reach + 5.0)
		for i in roads.size():
			if _ref_road_distance([roads[i]], p.x, p.y) <= reach + 5.0 and i not in segs:
				bad["segments"] += 1
	ok(bad.values().all(func(v): return v == 0), "%s: nearest_anchor, blend, road_distance, zones_near, anchors_near, road_segments_near match the scans on %d random points (home, outside, far): %s" % [label, count, str(bad)])


func test_world_queries() -> void:
	rng.seed = 21
	var was := GameSpatial.grid_from
	for from in [48, 0]:
		GameSpatial.grid_from = from
		_check_world("the 17 authored places (%s)" % ("scanned" if from else "grid"), GameWorldGen.zones(), GameWorldGen.anchors(), GameWorldGen.roads(), 2000)
	GameSpatial.grid_from = was


## `n` fake places over the home square, around it and far out, with their roads.
func _fake(n: int, tag: int) -> Array:
	var places: Array = []
	var roads: Array = []
	for i in n:
		var q := _point()
		places.append({"id": "rt:%d:%d" % [tag, i], "type": ["town", "dungeon", "wilds"][i % 3], "name": "Fake %d" % i, "biome": ["plains", "forest", "hills", "swamp"][i % 4],
			"x": q.x, "z": q.y, "radius": [0, 4, 9, 14][i % 4]})
		if i % 2 == 0:
			roads.append([q.x, q.y, q.x + rng.randf_range(-300.0, 300.0), q.y + rng.randf_range(-300.0, 300.0)])
	return [places, roads]


func test_runtime_places() -> void:
	rng.seed = 31
	var base_zones: Array = GameWorldGen.zones().duplicate()
	var base_anchors: Array = GameWorldGen.anchors().duplicate()
	var base_roads: Array = GameWorldGen.roads().duplicate()
	var fake := _fake(5000, 1)
	var places: Array = fake[0]
	var roads: Array = fake[1]
	# as ground only, then as anchors of the blend too
	for as_anchors in [false, true]:
		GameWorldGen.clear_runtime_places()
		var added := GameWorldGen.add_runtime_places(places, roads, as_anchors)
		ok(added == 5000 and GameWorldGen.runtime_place_count() == 5000, "5000 runtime places are added (as anchors: %s)" % str(as_anchors))
		var zones := base_zones + places
		var anchors := base_anchors + (places if as_anchors else [])
		_check_world("17 authored + 5000 runtime places (as anchors: %s)" % str(as_anchors), zones, anchors, base_roads + roads, 1000)
		ok(GameWorldGen.anchors().size() == base_anchors.size() and GameWorldGen.anchor("rt:1:0").is_empty() and GameWorldGen.zones().size() == base_zones.size(),
			"the runtime places are no place of the authored list (anchors, anchor, zones are the authored ones)")
	# added in several goes, after the indexes were built, the same as all at once
	GameWorldGen.clear_runtime_places()
	GameWorldGen.nearest_anchor(1.0, 1.0)
	GameWorldGen.road_distance(1.0, 1.0)
	GameWorldGen.blend(5, 1.0, 1.0)
	for part in 5:
		GameWorldGen.add_runtime_places(places.slice(part * 1000, part * 1000 + 1000), roads.slice(part * 500, part * 500 + 500), true)
	_check_world("added in five goes", base_zones + places, base_anchors + places, base_roads + roads, 400)
	# a place that is no number is left out, a missing field has its default
	GameWorldGen.clear_runtime_places()
	var n := GameWorldGen.add_runtime_places([{"x": NAN, "z": 1.0}, {"x": 5.0, "z": INF}, {"x": 3000.0, "z": -4000.0}], [[0.0, 0.0, NAN, 1.0]])
	ok(n == 1 and GameWorldGen.nearest_anchor(3000.0, -4000.0)["anchor"]["type"] == "wilds" and GameWorldGen.nearest_anchor(3000.0, -4000.0)["dist"] == 0.0,
		"a place with no number for a coordinate is left out; one with no type is wilds, no radius 0")
	ok(GameWorldGen.road_distance(1.0, 1.0) == _ref_road_distance(base_roads, 1.0, 1.0), "a road with no number is left out")
	# the land sees them: ground round a runtime place is cleared of nodes and the tile is its own biome
	GameWorldGen.clear_runtime_places()
	var d := dyn(5)
	var far := Vector2i(200, 200)
	for t in 400:   # a dry, open spot of the home square, 50 tiles from every place
		var at := Vector2i(rng.randi_range(40, 600), rng.randi_range(40, 600))
		if float(GameWorldGen.nearest_anchor(float(at.x), float(at.y))["dist"]) > 50.0 and GameWorldGen.body_at(5, at.x, at.y) == "":
			far = at
			break
	var before := str(GameWorldGen.tile(d, far.x, far.y))
	GameWorldGen.nearest_anchor(0.0, 0.0)
	GameWorldGen.add_runtime_places([{"id": "rt:hut", "type": "town", "biome": "swamp", "x": float(far.x), "z": float(far.y), "radius": 12}], [], true)
	ok(GameWorldGen.in_anchor_ground(far.x, far.y) and GameWorldGen.in_anchor_ground(far.x + 12, far.y) and not GameWorldGen.in_anchor_ground(far.x + 40, far.y),
		"a runtime town's ground counts as an anchor's (in_anchor_ground)")
	ok(str(GameWorldGen.tile(d, far.x, far.y)) != before and GameWorldGen.tile(d, far.x, far.y)["biome"] == "swamp" and GameWorldGen.tile(d, far.x, far.y)["node"].is_empty(),
		"and the land there is made from it (swamp, clear of nodes), the kept surface having been let go")
	ok(GameWilds.thin(far.x + 4, far.y) == 0.0, "decoration gives way to it (GameWilds.thin)")
	GameWorldGen.clear_runtime_places()
	ok(GameWorldGen.runtime_place_count() == 0 and str(GameWorldGen.tile(d, far.x, far.y)) == before and not GameWorldGen.in_anchor_ground(far.x, far.y),
		"taking them away gives the land back as it was")
	ok(_home_digest_small() == _home_digest_small(), "(and the home answers are steady)")


func _home_digest_small() -> int:
	var d := dyn(5)
	var h := 0
	for z in range(-30, 40, 3):
		for x in range(-30, 40, 3):
			h = (h * 31 + str(GameWorldGen.tile(d, x, z)).hash() + str(GameWorldGen.blend(5, float(x), float(z))).hash()) & 0x7fffffff
	return h


# ---------------------------------------------------------------- the cost

func _time_queries(idx: GameSpatial, lines: GameSpatialLines, pts: Array) -> Array:   # [near us, blend us, road us] per query
	var t0 := Time.get_ticks_usec()
	for p in pts:
		idx.nearest(p.x, p.y, 1)
	var t1 := Time.get_ticks_usec()
	for p in pts:
		idx.nearest(p.x, p.y, 5)
	var t2 := Time.get_ticks_usec()
	for p in pts:
		lines.nearest_distance(p.x, p.y)
	var t3 := Time.get_ticks_usec()
	var n := float(pts.size())
	return [float(t1 - t0) / n, float(t2 - t1) / n, float(t3 - t2) / n]


## Places at the density of the plan (one to a 128-tile square: a county of 1024 has 64) spread over a square that grows with their number.
func test_flat_cost() -> void:
	rng.seed = 41
	var was := GameSpatial.grid_from
	GameSpatial.grid_from = 48
	var rows: Array = []
	for n in [20, 200, 2000, 20000, 100000]:
		var side := sqrt(float(n)) * 128.0
		var idx := GameSpatial.new(64.0)
		var lines := GameSpatialLines.new(64.0)
		var list: Array = []
		for i in n:
			var x := rng.randf_range(-side * 0.5, side * 0.5)
			var z := rng.randf_range(-side * 0.5, side * 0.5)
			idx.add(x, z, i)
			if i % 4 == 0:
				lines.add(x, z, x + rng.randf_range(-200.0, 200.0), z + rng.randf_range(-200.0, 200.0))
			if n <= 20000:
				list.append([x, z])
		var pts: Array = []
		for i in 2000:
			pts.append(Vector2(rng.randf_range(-side * 0.5, side * 0.5), rng.randf_range(-side * 0.5, side * 0.5)))
		var us := _time_queries(idx, lines, pts)
		var scan := 0.0
		if n <= 20000:
			var t0 := Time.get_ticks_usec()
			for j in 100:
				var p: Vector2 = pts[j]
				var best := 1e18
				for q in list:
					best = minf(best, Vector2(p.x - q[0], p.y - q[1]).length())
			scan = float(Time.get_ticks_usec() - t0) / 100.0
		rows.append([n, us, scan])
		print("  %7d places: nearest %.1f us, 5 nearest %.1f us, road distance %.1f us per query (a scan over all: %s)" % [n, us[0], us[1], us[2], ("%.1f us" % scan) if scan > 0.0 else "not run"])
	var first: Array = rows[2][1]   # 2000 places (the first sizes use the plain scan)
	var last: Array = rows[4][1]
	ok(float(last[0]) < float(first[0]) * 4.0 + 20.0 and float(last[1]) < float(first[1]) * 4.0 + 40.0 and float(last[2]) < float(first[2]) * 4.0 + 40.0,
		"the cost of a query stays flat from 2,000 to 100,000 places (nearest %.1f -> %.1f us, 5 nearest %.1f -> %.1f, road %.1f -> %.1f)" % [first[0], last[0], first[1], last[1], first[2], last[2]])
	var scan_20k: float = rows[3][2]
	ok(float(rows[3][1][0]) * 20.0 < scan_20k, "at 20,000 places the index is far quicker than the scan (%.1f us against %.1f us)" % [rows[3][1][0], scan_20k])
	GameSpatial.grid_from = was


func test_data() -> void:
	var bad := GameWorldGen.validate()
	ok(bad.is_empty(), "the data is sound: %s" % str(bad))
	var s: Dictionary = GameWorldGen.data()["settings"]
	var was: Variant = s["index_cell"]
	s["index_cell"] = 2
	ok(not GameWorldGen.validate().is_empty(), "an index cell of 2 tiles is found")
	s["index_cell"] = was
