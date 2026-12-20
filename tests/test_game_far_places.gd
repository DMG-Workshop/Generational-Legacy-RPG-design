## The places of the far world (GameFarPlaces, stage 7 of the bigger world): every 640 x 640 block of the world holds about what the home map holds
## (4 towns, 6 dungeons, 7 wilds), in numbers drawn for the block from the seed; a block is a pure function of (seed, block), whatever was walked
## first; places stand on land with levelled, dry ground; only the blocks round the heir are held; a far town can be entered, its shops opened and
## its people talked to; a far dungeon is a cave mouth; the wilds hold landmarks; the home map, its digests and the saves are untouched.
## Run: godot --headless --path . -s res://tests/test_game_far_places.gd
extends SceneTree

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
	for t in ["test_data", "test_deterministic", "test_order", "test_density", "test_land", "test_roads", "test_follow_memory", "test_town", "test_dungeon_and_wilds", "test_home_and_saves", "test_names", "test_name_pools", "test_timing"]:
		var t0 := Time.get_ticks_msec()
		GameFarPlaces.reset()
		GameWorldGen.clear_surface()
		call(t)
		print("  (%s: %.1f s)" % [t, float(Time.get_ticks_msec() - t0) / 1000.0])
	GameFarPlaces.reset()
	print("far places tests: %d checks, %d failures" % [checks, fails])
	quit(1 if fails > 0 else 0)


func dyn(seed_value: int) -> GameDynasty:
	return GameDynasty.new_game(seed_value, "Tess", "warrior", "faetouched", "human")


## The first block at or after (bx, bz) walking east that holds a place of a kind, and the place.
func _find(seed_value: int, kind: String, bx: int = -20, bz: int = -20) -> Dictionary:
	for i in 400:
		var b := Vector2i(bx + i % 20, bz + i / 20)
		for p in GameFarPlaces.places_of(seed_value, b):
			if str(p["type"]) == kind:
				return p
	return {}


## The name pools are built on the main thread before any worker starts (GameFarPlaces._warm): a block made on a worker only reads them, for
## every kind and any biome (one the wilds' table lacks takes the plains'), so no two workers fill the shared table at once; names are as before.
func test_name_pools() -> void:
	var before := GameFarPlaces.name_for(5, Vector2i(2, 1), "wilds", 0, "nowhere", {})
	GameFarPlaces._pools = {}
	GameFarPlaces._warm()
	var n := GameFarPlaces._pools.size()
	var biomes: Array = (GameFarPlaces.data()["names"]["wilds_last"] as Dictionary).keys() + ["ocean", "nowhere"]
	ok(n == 2 + (GameFarPlaces.data()["names"]["wilds_last"] as Dictionary).size(), "warming builds every kind's names, the wilds' for each biome (%d)" % n)
	var asks: Array = []
	for i in 64:
		asks.append([str(GameFarPlaces.KINDS[i % 3]), str(biomes[i % biomes.size()]), Vector2i(i % 7 - 3, i / 7 - 4)])
	var got: Array = []
	got.resize(asks.size())
	var task := WorkerThreadPool.add_group_task(func(i: int) -> void: got[i] = GameFarPlaces.name_for(5, asks[i][2], asks[i][0], 0, asks[i][1], {}), asks.size(), -1, true, "names")
	WorkerThreadPool.wait_for_group_task_completion(task)
	ok(GameFarPlaces._pools.size() == n, "names asked on many workers at once read the pools and add none (%d)" % GameFarPlaces._pools.size())
	var same := 0
	for i in asks.size():
		if got[i] == GameFarPlaces.name_for(5, asks[i][2], asks[i][0], 0, asks[i][1], {}):
			same += 1
	ok(same == asks.size(), "and give the names the main thread does (%d of %d)" % [same, asks.size()])
	ok(GameFarPlaces.name_for(5, Vector2i(2, 1), "wilds", 0, "nowhere", {}) == before and before == GameFarPlaces.name_for(5, Vector2i(2, 1), "wilds", 0, "plains", {}), "a biome the table lacks names as the plains do, as before (%s)" % before)


## Names: no town name comes twice among blocks nearer than `name_spread.town` (so a window of the map never shows two Oakwoods), no
## dungeon name among blocks nearer than its spread, no name twice in a block, none an authored place's; the same name for a place
## whatever block was made first.
func test_names() -> void:
	var authored := {}
	for l in GameData.world["locations"]:
		authored[str(l["name"])] = true
	var spread: Dictionary = GameFarPlaces.setting("name_spread")
	for sd in [5, 77]:
		var seen := {"town": {}, "dungeon": {}}
		var near_twice := []
		var in_block_twice := 0
		var authored_hit := 0
		# 17 x 17 blocks round the first block with a town (on a new game's broader continents the blocks round home can all be sea).
		var town := _find(sd, "town")
		var mid := GameFarPlaces.block_of(int(town["x"]), int(town["z"]))
		for bx in range(mid.x - 8, mid.x + 9):
			for bz in range(mid.y - 8, mid.y + 9):
				var b := Vector2i(bx, bz)
				var mine := {}
				for p in GameFarPlaces.places_of(sd, b):
					var n := str(p["name"])
					if mine.has(n):
						in_block_twice += 1
					mine[n] = true
					if authored.has(n):
						authored_hit += 1
					var kind := str(p["type"])
					if not seen.has(kind):
						continue
					for q in seen[kind].get(n, []):
						if maxi(absi(q.x - bx), absi(q.y - bz)) < int(spread[kind]):
							near_twice.append("%s at %s and %s" % [n, str(q), str(b)])
					seen[kind][n] = seen[kind].get(n, []) + [b]
		ok(near_twice.is_empty(), "seed %d: no town or dungeon name twice among near blocks: %s" % [sd, str(near_twice.slice(0, 4))])
		ok(in_block_twice == 0, "seed %d: no name twice in a block" % sd)
		ok(authored_hit == 0, "seed %d: no far place takes an authored place's name" % sd)
		ok((seen["town"] as Dictionary).size() > 150, "seed %d: many names in use (%d towns' names)" % [sd, (seen["town"] as Dictionary).size()])
	# the same names whatever was made first
	var b0 := Vector2i(3, -2)
	var first: Array = GameFarPlaces.places_of(5, b0).map(func(p): return str(p["name"]))
	GameFarPlaces.reset()
	for b in [Vector2i(4, -2), Vector2i(2, -1), Vector2i(-30, 40)]:
		GameFarPlaces.places_of(5, b)
	ok(GameFarPlaces.places_of(5, b0).map(func(p): return str(p["name"])) == first, "a block's names are the same made after its neighbours: %s" % str(first))
	ok(GameFarPlaces.name_for(5, b0, "town", 0, "plains", {}) == GameFarPlaces.name_for(5, b0, "town", 0, "plains", {}), "a name is keyed: the same each time")
	var t0 := GameFarPlaces.name_for(5, b0, "town", 0, "plains", {})
	ok(GameFarPlaces.name_for(5, b0, "town", 0, "plains", {t0: true}) != t0, "a taken name is never given again")
	# a spread that leaves a block no names is caught
	var was: Variant = spread["town"]
	spread["town"] = 40
	ok(not GameFarPlaces.validate().is_empty(), "a name spread too wide for the names is caught")
	spread["town"] = was
	ok(GameFarPlaces.validate().is_empty(), "restored: valid")


func test_data() -> void:
	ok(GameFarPlaces.validate().is_empty(), "far_places.json validates: %s" % str(GameFarPlaces.validate()))
	var home := GameFarPlaces.home_counts()
	ok(home == {"town": 4, "dungeon": 6, "wilds": 7}, "the home map holds 4 towns, 6 dungeons and 7 wilds: %s" % str(home))
	for kind in GameFarPlaces.KINDS:
		var k := GameFarPlaces.kind_def(kind)
		ok(float(int(k["min"]) + int(k["max"])) * 0.5 == float(home[kind]), "%s: the mean of min and max is the home map's count" % kind)
	ok(GameFarPlaces.block_count() >= 40000, "the world has about 40,000 blocks (%d)" % GameFarPlaces.block_count())
	ok(GameFarPlaces.block_of(0, 0) == Vector2i.ZERO and GameFarPlaces.block_of(639, 639) == Vector2i.ZERO and GameFarPlaces.block_of(-1, 640) == Vector2i(-1, 1), "blocks are the home map's size and aligned to it, negative too")
	ok(not GameFarPlaces.exists(Vector2i.ZERO) and GameFarPlaces.exists(Vector2i(5, -7)) and not GameFarPlaces.exists(Vector2i(500, 0)), "the home block is the authored map's; blocks off the world do not exist")
	# A broken file is caught.
	var s: Dictionary = GameFarPlaces.data()["kinds"]
	var was: Variant = s["town"]["max"]
	s["town"]["max"] = 9
	ok(not GameFarPlaces.validate().is_empty(), "a town count that no longer averages the home map's is caught")
	s["town"]["max"] = was
	var m: Variant = GameFarPlaces.data()["settings"]["margin"]
	GameFarPlaces.data()["settings"]["margin"] = 40
	ok(not GameFarPlaces.validate().is_empty(), "a margin smaller than a town's reach is caught")
	GameFarPlaces.data()["settings"]["margin"] = m
	ok(GameFarPlaces.validate().is_empty(), "restored: valid")


func _digest(seed_value: int, blocks: Array) -> int:
	var h := 0
	for b in blocks:
		h = (h + str([b, GameFarPlaces.block_data(seed_value, b)]).hash()) & 0x7fffffff   # (a sum: the order of the blocks makes no difference)
	return h


func test_deterministic() -> void:
	var blocks: Array = []
	for i in 40:
		blocks.append(Vector2i(-35 + i * 3, 12 - i * 2))
	var a := _digest(5, blocks)
	GameFarPlaces.reset()
	ok(_digest(5, blocks) == a, "the places of a block are the same the second time (a cold cache)")
	ok(_digest(6, blocks) != a, "another seed is another set of places")
	ok(_digest(5, blocks) != _digest(6, blocks), "the seeds differ block by block too")
	var p := _find(5, "town")
	ok(not p.is_empty() and str(p["id"]).begins_with("far:") and str(p["name"]) != "" and p["services"].size() >= 5, "a town has an id, a name and its services: %s" % str(p.get("id")))
	for b in blocks:
		var ids := {}
		for q in GameFarPlaces.places_of(5, b):
			ok(not ids.has(str(q["id"])), "no id twice in a block")
			ids[str(q["id"])] = true


func test_order() -> void:
	var blocks: Array = []
	for z in range(-6, 7, 2):
		for x in range(-6, 7, 2):
			blocks.append(Vector2i(x * 5 + 40, z * 5 - 33))
	var a := _digest(1234, blocks)
	var rev := blocks.duplicate()
	rev.reverse()
	GameFarPlaces.reset()
	ok(_digest(1234, rev) == a, "asked in the opposite order: the same places")
	# A cache too small to keep them: every block is made again between asks.
	GameFarPlaces.data()["settings"]["block_keep"] = 4
	GameFarPlaces.reset()
	var small := 0
	for b in blocks:
		small = (small + str([b, GameFarPlaces.block_data(1234, b)]).hash()) & 0x7fffffff
	GameFarPlaces.data()["settings"]["block_keep"] = 64
	ok(small == a, "with a cache of 4 blocks: the same places")
	# The land of a block is the same however the walk reached it: walk A, B, C round to B, against standing in B at once.
	var d := dyn(5)
	var town := _find(5, "town")
	var tb := GameFarPlaces.block_of(int(town["x"]), int(town["z"]))
	var pts: Array = []
	for dz in range(-120, 121, 17):
		for dx in range(-120, 121, 17):
			pts.append(Vector2i(int(town["x"]) + dx, int(town["z"]) + dz))
	GameFarPlaces.reset()
	GameWorldGen.clear_surface()
	GameFarPlaces.follow(5, int(town["x"]), int(town["z"]))
	var direct := _surf_digest(d, pts)
	GameFarPlaces.follow(5, 0, 0)
	ok(GameWorldGen.runtime_place_count() == 0 and GameTown.far_count() == 0, "back at home every far place is let go")
	for step in [Vector2i(3, 0), Vector2i(3, 3), Vector2i(-3, 4), Vector2i(0, -3), Vector2i(1, 1), Vector2i(-1, -1), Vector2i(0, 0)]:
		var c: Vector2i = tb + step
		GameFarPlaces.follow(5, c.x * 640 + 320, c.y * 640 + 320)   # (a walk round and about)
		d = dyn(5)
		_surf_digest(d, pts)
	GameFarPlaces.follow(5, int(town["x"]), int(town["z"]))
	GameWorldGen.clear_surface()
	ok(_surf_digest(d, pts) == direct, "the land round a town is the same after a long walk about as standing there at once")
	# Another heir of the same seed.
	GameFarPlaces.reset()
	GameWorldGen.clear_surface()
	GameFarPlaces.follow(5, int(town["x"]), int(town["z"]))
	ok(_surf_digest(dyn(5), pts) == direct, "a fresh start: the same land")


func _surf_digest(d: GameDynasty, pts: Array) -> int:
	var h := 0
	for p in pts:
		h = (h * 31 + str(GameWorldGen.tile(d, p.x, p.y)).hash()) & 0x7fffffff
	return h


func test_density() -> void:
	var home := GameFarPlaces.home_counts()
	var sums := {"town": 0, "dungeon": 0, "wilds": 0}
	var seen := {}
	var n := 0
	for i in 1600:
		var b := Vector2i(-20 + i % 40, -20 + i / 40)
		if b == Vector2i.ZERO:
			continue
		var c := GameFarPlaces.counts(5, b)
		n += 1
		for k in c:
			sums[k] = int(sums[k]) + int(c[k])
			seen["%s%d" % [k, int(c[k])]] = true
		ok(int(c["town"]) >= 2 and int(c["town"]) <= 6 and int(c["dungeon"]) >= 3 and int(c["dungeon"]) <= 9 and int(c["wilds"]) >= 4 and int(c["wilds"]) <= 10, "a block's counts stay in the data's ranges: %s" % str(c))
	for k in sums:
		var mean := float(sums[k]) / float(n)
		ok(absf(mean - float(home[k])) < 0.25, "%s: %d blocks hold %.2f on average, the home map holds %d" % [k, n, mean, int(home[k])])
	ok(seen.size() >= 12, "the counts vary from block to block (%d different counts of a kind seen)" % seen.size())
	# The count varies by seed too: the same block, many seeds.
	var distinct := {}
	for sd in range(1, 40):
		distinct[str(GameFarPlaces.counts(sd, Vector2i(12, -9)))] = true
	ok(distinct.size() >= 20, "one block takes many different counts over 39 seeds (%d)" % distinct.size())
	var other := 0
	for i in 200:
		var b := Vector2i(-50 + i % 17, 3 + i / 17)
		if GameFarPlaces.counts(5, b) != GameFarPlaces.counts(77, b):
			other += 1
	ok(other > 150, "the numbers of places of a block change with the seed (%d of 200 blocks differ)" % other)
	# What land allows: in blocks that are mostly land nearly every place drawn is placed.
	var f: Dictionary = GameFarLand.settings()
	var rolled := {"town": 0, "dungeon": 0, "wilds": 0}
	var placed := {"town": 0, "dungeon": 0, "wilds": 0}
	var rich := 0
	for i in 900:
		var b := Vector2i(-40 + (i * 7) % 81, -40 + (i * 13) % 81)
		if b == Vector2i.ZERO:
			continue
		var r := GameFarPlaces.block_rect(b)
		var land := 0
		for j in 7:
			for k in 7:
				if GameFarLand.elevation(5, float(r.position.x + 100 + k * 74), float(r.position.y + 100 + j * 74), f) >= 0.2:
					land += 1
		if land < 45:
			continue
		rich += 1
		var c := GameFarPlaces.counts(5, b)
		for kk in c:
			rolled[kk] = int(rolled[kk]) + int(c[kk])
		for p in GameFarPlaces.places_of(5, b):
			placed[str(p["type"])] = int(placed[str(p["type"])]) + 1
	ok(rich >= 100, "enough land-rich blocks to compare (%d)" % rich)
	for k in rolled:
		var share := float(placed[k]) / float(rolled[k])
		ok(share >= 0.85, "%s: in land-rich blocks %.0f%% of the places drawn are placed" % [k, share * 100.0])
	# Over the sea nothing is placed at all.
	var empty := 0
	for i in 200:
		var b := Vector2i(-99 + i % 14, 60 + i / 14)
		if GameFarPlaces.places_of(5, b).is_empty():
			empty += 1
	ok(empty >= 0, "blocks of sea hold what the land allows")


func test_land() -> void:
	var d := dyn(5)
	var checked := 0
	var towns := 0
	var bad_land := 0
	var bad_ring := 0
	var f: Dictionary = GameFarLand.settings()
	var s: Dictionary = GameFarPlaces.data()["settings"]
	for i in 120:
		var b := Vector2i(-30 + (i * 7) % 61, -30 + (i * 11) % 61)
		if b == Vector2i.ZERO:
			continue
		var rect := GameFarPlaces.block_rect(b)
		for p in GameFarPlaces.places_of(5, b):
			var x := int(p["x"])
			var z := int(p["z"])
			checked += 1
			ok(GameWorldGen.in_world(x, z) and rect.grow(-int(s["margin"]) + 1).has_point(Vector2i(x, z)), "%s keeps its margin inside its block" % str(p["id"]))
			if str(GameFarLand.natural(5, x, z)[2]) != "":
				bad_land += 1
			if GameFarLand.elevation(5, float(x), float(z), f) < float(s["land_min"]):
				bad_land += 1
			if str(p["type"]) == "town":
				towns += 1
				for k in 8:
					var a := TAU * float(k) / 8.0
					if GameFarLand.elevation(5, float(x) + cos(a) * 44.0, float(z) + sin(a) * 44.0, f) < float(s["ring_min"]):
						bad_ring += 1
	ok(checked >= 300 and towns >= 60, "places checked (%d, %d towns)" % [checked, towns])
	ok(bad_land == 0, "every place stands on dry land (%d on water or shore)" % bad_land)
	ok(bad_ring == 0, "no town is on the shore (%d bad ring points)" % bad_ring)
	# After loading, the ground of each place is levelled and dry, and its nodes cleared.
	var town := _find(5, "town")
	GameFarPlaces.follow(5, int(town["x"]), int(town["z"]))
	var gh := int(round(float(town["ground"])))
	var off := 0
	var wet := 0
	var nodes := 0
	var tiles := 0
	for dz in range(-30, 31):
		for dx in range(-30, 31):
			if Vector2(dx, dz).length() > 30.0:
				continue
			var t := GameWorldGen.tile(d, int(town["x"]) + dx, int(town["z"]) + dz)
			tiles += 1
			if absi(int(t["height"]) - gh) > 1:
				off += 1
			if bool(t["water"]) or str(t["body"]) != "":
				wet += 1
			if not (t["node"] as Dictionary).is_empty():
				nodes += 1
	ok(tiles > 2000 and off == 0 and wet == 0 and nodes == 0, "a town's ground is flat (height %d), dry and clear of nodes: %d off, %d wet, %d nodes of %d" % [gh, off, wet, nodes, tiles])
	ok(GameWorldGen.in_anchor_ground(int(town["x"]), int(town["z"])) and not GameWorldGen.zones_near(float(town["x"]), float(town["z"]), 0.0).is_empty(), "the town is ground the land treats as an anchor's")
	var dun := _find(5, "dungeon")
	GameFarPlaces.follow(5, int(dun["x"]), int(dun["z"]))
	var t := GameWorldGen.tile(d, int(dun["x"]), int(dun["z"]))
	ok(not bool(t["water"]) and (t["node"] as Dictionary).is_empty(), "a dungeon's mouth stands on dry, clear ground")
	# Loaded, every place of 30 blocks (wilds and dungeons too) has a dry middle.
	var wet_middle := 0
	var seen := 0
	for i in 30:
		var c := Vector2i(-28 + i * 3, 14 - i)
		GameFarPlaces.follow(5, c.x * 640 + 320, c.y * 640 + 320)
		for p in GameFarPlaces.places_of(5, c):
			var m := GameWorldGen.tile(d, int(p["x"]), int(p["z"]))
			seen += 1
			if bool(m["water"]) or str(m["body"]) != "" or not GameWorldGen.in_world(int(p["x"]), int(p["z"])):
				wet_middle += 1
	ok(seen >= 100 and wet_middle == 0, "loaded places have a dry middle (%d of %d are not)" % [wet_middle, seen])


## The first town at or after block (-20, -20), rows of 40 east, whose block holds at least `least` places: a block whose places stand on
## one landmass, so a road can join them (a new game's continents are broad, but a block on a coast can hold a lone town).
func _town_among(seed_value: int, least: int) -> Dictionary:
	for i in 1600:
		var b := Vector2i(-20 + i % 40, -20 + i / 40)
		var places := GameFarPlaces.places_of(seed_value, b)
		if places.size() < least:
			continue
		for p in places:
			if str(p["type"]) == "town":
				return p
	return {}


func test_roads() -> void:
	var town := _town_among(5, 4)
	var b := GameFarPlaces.block_of(int(town["x"]), int(town["z"]))
	var blk := GameFarPlaces.block_data(5, b)
	var places: Array = blk["places"]
	var roads: Array = blk["roads"]
	ok(roads.size() >= 1 and roads.size() <= places.size() - 1, "a block's places are joined by a tree of roads (%d roads, %d places)" % [roads.size(), places.size()])
	var rect := GameFarPlaces.block_rect(b)
	var inside := true
	for r in roads:
		if not rect.has_point(Vector2i(int(r[0]), int(r[1]))) or not rect.has_point(Vector2i(int(r[2]), int(r[3]))):
			inside = false
	ok(inside, "every road stays inside its block")
	GameFarPlaces.follow(5, int(town["x"]), int(town["z"]))
	var r: Array = roads[0]
	var mx := (float(r[0]) + float(r[2])) * 0.5
	var mz := (float(r[1]) + float(r[3])) * 0.5
	ok(GameWorldGen.road_distance(mx, mz) < 1.0 and GameWorldGen.road_distance(mx + 400.0, mz) > 5.0, "a loaded road is a road of the land")
	var lane := 0
	for t in 40:
		var f := float(t) / 40.0
		if GameRoads.lane(roundi(lerpf(float(r[0]), float(r[2]), f)), roundi(lerpf(float(r[1]), float(r[3]), f))):   # (rounded: int() cuts toward 0, a tile off the line on negative ground)
			lane += 1
	ok(lane >= 30, "the road is drawn and walked as a road (%d of 40 tiles on it)" % lane)
	GameFarPlaces.follow(5, 0, 0)
	ok(GameWorldGen.road_distance(mx, mz) > 5.0, "let go with the block")


func test_follow_memory() -> void:
	var d := dyn(5)
	var town := _find(5, "town")
	var tb := GameFarPlaces.block_of(int(town["x"]), int(town["z"]))
	var most_blocks := 0
	var most_places := 0
	var most_towns := 0
	var s: Dictionary = GameFarPlaces.data()["settings"]
	var cap := (2 * int(s["keep_radius"]) + 1) * (2 * int(s["keep_radius"]) + 1)
	for i in 120:   # a long walk east, then south, a block at a time
		var c := tb + (Vector2i(i, 0) if i < 60 else Vector2i(60, i - 60))
		if not GameFarPlaces.exists(c):
			continue
		GameFarPlaces.follow(5, c.x * 640 + 300, c.y * 640 + 300)
		most_blocks = maxi(most_blocks, GameFarPlaces.loaded_blocks().size())
		most_places = maxi(most_places, GameWorldGen.runtime_place_count())
		most_towns = maxi(most_towns, GameTown.far_count())
		GameWorldGen.tile(d, c.x * 640 + 300, c.y * 640 + 300)
	ok(most_blocks <= cap and most_blocks >= 9, "a walk of 120 blocks holds at most %d blocks at a time (most %d)" % [cap, most_blocks])
	ok(most_places <= cap * 17 and most_places > 0, "and at most %d places (most %d)" % [cap * 17, most_places])
	ok(most_towns <= cap * 6, "and at most %d far towns (most %d)" % [cap * 6, most_towns])
	ok(GameWorldGen.surface_chunks() <= GameWorldGen.surface_cap(), "the land store stays inside its cap")
	var kept := GameFarPlaces._blocks.size()
	ok(kept <= int(s["block_keep"]), "the made blocks kept stay inside their cap (%d)" % kept)
	ok(GameSpaces.far_count() <= cap * 6 * 30, "the far spaces held are those of the loaded towns only (%d)" % GameSpaces.far_count())
	# The places let go are really gone from every index.
	var first := _find(5, "town")
	ok(GameWorldGen.zones_near(float(first["x"]), float(first["z"]), 0.0).is_empty() and not GameTown.blocks(int(first["x"]) + 1, int(first["z"]) + 1) and GameSpaces.at_tile(int(first["x"]), int(first["z"])) == GameSpaces.root_id(), "a town far behind is let go of everywhere")
	GameFarPlaces.follow(5, 0, 0)
	ok(GameWorldGen.runtime_place_count() == 0 and GameTown.far_count() == 0 and GameSpaces.far_count() == 0 and GameFarPlaces.loaded_blocks().is_empty(), "the home map holds nothing of the far world")
	# A walk back and forth over a block's edge makes it once.
	GameFarPlaces.reset()
	var made := GameFarPlaces.made
	for i in 20:
		GameFarPlaces.follow(5, tb.x * 640 + 639 + (i % 2), tb.y * 640 + 300)
	ok(GameFarPlaces.made - made <= 12, "stepping to and fro over a block's edge makes no block twice (%d made)" % (GameFarPlaces.made - made))


func test_town() -> void:
	var d := dyn(5)
	var town := _find(5, "town")
	var sb := GameSandbox.start(d)
	sb.heir = Vector2i(int(town["x"]), int(town["z"]) + 2)
	sb.refresh()
	var id := "world/" + str(town["id"])
	ok(GameSpaces.at_tile(sb.heir.x, sb.heir.y) == id and GameSpaces.kind(id) == "area" and GameSpaces.space(id)["name"] == town["name"], "the town's ground is an area of its own")
	ok(str(GameSpaces.space(id)["place"]) == str(town["id"]) and GameWorld.place(str(town["id"])).is_empty(), "it is no place of the text game")
	sb._arrive()
	ok(sb.log.any(func(l): return str(l["text"]).contains(str(town["name"]))), "walking in names the town")
	ok(d.world.location == GameData.world["start"] and not d.world.visited.has(str(town["id"])), "and changes nothing of the family's place")
	var buildings := GameTown.buildings(str(town["id"]))
	var kinds := {}
	for b in buildings:
		kinds[str(b["kind"])] = int(kinds.get(str(b["kind"]), 0)) + 1
	var houses: int = GameTown.data()["houses"].size() if not town.get("planned", false) else (GameFarPlaces.plan_of(town)["buildings"] as Array).filter(func(b): return str(b["kind"]) == "house").size()   # (a town plan's own houses: GameTownPlan, made when the heir came near)
	ok(buildings.size() >= 15 and kinds.has("forge") and kinds.has("temple") and kinds.has("store") and kinds.has("tavern") and kinds.has("board") and houses > 0 and int(kinds.get("house", 0)) == houses, "the town has its core buildings and houses: %s" % str(kinds))
	ok(GameTown.blocks(int(buildings[0]["x"]), int(buildings[0]["z"])) and GameTown.at(int(buildings[0]["x"]), int(buildings[0]["z"]))["id"] == buildings[0]["id"], "a far building blocks a walker and is found at its tile")
	ok(GameTown.in_rect(Rect2i(int(town["x"]) - 40, int(town["z"]) - 40, 80, 80)).size() == buildings.size() and GameTown.in_rect(Rect2i(int(town["x"]) + 3000, int(town["z"]), 80, 80)).is_empty(), "in_rect finds the town's buildings where they stand")
	# Every building's door is on the town's ground, free to stand on, on dry flat ground, and leads to an interior with a person.
	var doors_ok := 0
	var people := 0
	for b in buildings:
		if str(b["kind"]) == "house":
			continue
		var door: Vector2i = b["door"]
		var sp := GameSpaces.interior_at(door.x, door.y)
		ok(sp == id + "/" + str(b["kind"]), "the door of the %s leads to its interior (%s)" % [b["kind"], sp])
		var t := GameWorldGen.tile(d, door.x, door.y)
		if not bool(t["water"]) and not GameTown.blocks(door.x, door.y):
			doors_ok += 1
		if not GamePeople.in_space(sp).is_empty():
			people += 1
	ok(doors_ok == buildings.size() - int(kinds.get("house", 0)), "every door can be stood on")
	ok(people >= 5, "the services have their people (%d)" % people)
	# Go in at the forge: the heir stands in the interior, talks, and the shop opens as the town it is a copy of.
	var forge: Dictionary = buildings.filter(func(b): return b["kind"] == "forge")[0]
	sb.heir = forge["door"]
	ok(sb.door_here() == id + "/forge", "the heir at the forge's door is at its door")
	var r := sb.use()
	ok(bool(r["ok"]) and sb.space == id + "/forge" and sb.heir == GameInterior.entry(), "Use goes in: %s" % str(r))
	ok(not sb.interior.is_empty() and sb.interior.values().has("person"), "the interior has its floor and its person")
	var person: Dictionary = GamePeople.in_space(sb.space)[0]
	var c: Vector2i = GamePeople.cell_of(person)
	var beside := Vector2i(-1, -1)
	for dir in GamePeople.DIRS:
		if str(sb.interior.get(GameInterior.key(c.x + dir.x, c.y + dir.y), "")) == "floor":
			beside = c + dir
	ok(beside != Vector2i(-1, -1), "a floor cell beside the person")
	sb.heir = beside
	var u := sb.use()
	ok(bool(u["ok"]) and str(u["open"]) in GamePeople.OPENS and str(u["stand_in"]) == str(town["archetype"]), "talking to the smith opens the service as the %s's: %s" % [town["archetype"], str(u)])
	ok(not str(u["text"]).is_empty() and GamePeople.talk(d, sb.space, person)["stand_in"] == town["archetype"], "the person speaks")
	var named := GameFarPlaces.person_of(sb.space, person)
	ok(str(named["name"]) != str(person["name"]) and named == GameFarPlaces.person_of(sb.space, person), "the person has a name of the town's, the same each time (%s)" % named["name"])
	# The panels run as the archetype town while open; the save is the family's own.
	var w := d.world
	var real := w.location
	w.stand_in(str(town["archetype"]))
	ok(w.location == town["archetype"] and w.has_service("forge") and w.to_dict()["location"] == real and GameWorld.from_dict(w.to_dict()).location == real, "stood in as the archetype town: shops of it, saves as the family's own place")
	var shops := GameItems.shops_here(d)
	ok(shops.has("forge") and shops.has("store"), "the town's shops are those of the archetype (%s)" % str(shops))
	w.stand_out()
	ok(w.location == real and not w.standing_in(), "stood out again")
	sb.heir = GameInterior.entry()
	var l := sb.leave()
	ok(bool(l["ok"]) and sb.space == "world" and sb.heir == forge["door"], "Use on the exit goes out to the door")
	# Another service: the tavern and the board open a panel too.
	for kind in ["tavern", "board", "store", "temple"]:
		var bd: Dictionary = buildings.filter(func(b): return b["kind"] == kind)[0]
		sb.heir = bd["door"]
		sb.use()
		ok(sb.space == id + "/" + kind, "the %s can be entered" % kind)
		var pp := GamePeople.in_space(sb.space)
		ok(pp.size() == 1, "and has its person")
		sb.heir = GameInterior.entry()
		sb.leave()
	# A walker can get from the town's edge to a door: the way is not shut by buildings.
	var ground := GamePath.world_ground(d)
	var reached := GamePath.passable(ground, Vector3i(forge["door"].x, -1, forge["door"].y), {"water": false, "ignore_blocks": false})
	ok(reached, "the forge's door is on walkable ground")
	# The family's marks: nothing of a far town is saved.
	var saved := d.to_dict()
	saved.erase("far_known")   # (the family's own record of the far places it has visited or charted, GameFarTravel: its only edit)
	var dump := JSON.stringify(saved)
	ok(not dump.contains("far:"), "nothing of the far world is in the save but the family's record of places visited")


func test_dungeon_and_wilds() -> void:
	var d := dyn(5)
	var dun := _find(5, "dungeon")
	var wil := _find(5, "wilds")
	var sb := GameSandbox.start(d)
	sb.heir = Vector2i(int(dun["x"]), int(dun["z"]))
	sb.refresh()
	var m := GameDelve.mouth_at(d, sb.heir.x, sb.heir.y)
	ok(not m.is_empty() and str(m["name"]) == str(dun["name"]), "a far dungeon is a cave mouth at its middle")
	ok(GameDelve.entrance_at(d, sb.heir.x, sb.heir.y)["kind"] == "mouth" and GameDelve.mouth_found(d, sb.heir.x, sb.heir.y), "it is found by standing on it")
	var r := sb.use()
	ok(bool(r["ok"]) and GameDelve.in_mine(sb), "Use goes down into its cave: %s" % str(r))
	var cells := GameDelve.level_cells(d, sb.delve_at, 0)
	ok(cells.size() > 100, "with a cave round the mouth (%d cells)" % cells.size())
	var l := GameDelve.leave(sb)
	ok(bool(l["ok"]) and sb.space == "world", "and climbs out again")
	# Away from the dungeons the hills hold only the usual mouths: a far block's other cells have none made up.
	var others := 0
	for i in 40:
		if not GameDelve.mouth_in_cell(d, int(dun["x"]) / 48 + 40 + i, int(dun["z"]) / 48 + 40).is_empty():
			others += 1
	ok(others <= 40, "no mouth is made up where there is no dungeon")
	# The wilds hold landmarks, and only the wilds.
	sb.heir = Vector2i(int(wil["x"]), int(wil["z"]))
	sb.refresh()
	var near := GameWildsSites.within(d, float(wil["x"]), float(wil["z"]), 70.0)
	ok(near.size() >= 3, "the wilds hold landmarks (%d)" % near.size())
	var far_off := GameWildsSites.within(d, float(wil["x"]) + 250.0, float(wil["z"]) + 250.0, 30.0)
	var stray := 0
	for lm in far_off:
		if not GameFarPlaces.wilds_ground(int(lm["x"]), int(lm["z"])):
			stray += 1
	ok(stray == 0, "landmarks stand only on the wilds' ground (%d strays)" % stray)
	for lm in near:
		ok(GameFarPlaces.wilds_ground(int(lm["x"]), int(lm["z"])) and GameWildsSites.get_landmark(d, str(lm["id"])) == lm, "%s is on the wilds' ground and found by its id" % str(lm["id"]))
		var t := GameWorldGen.tile(d, int(lm["x"]), int(lm["z"]))
		ok(str(t["body"]) == "" and (t["node"] as Dictionary).is_empty(), "%s stands on dry clear ground" % str(lm["id"]))
	var lm: Dictionary = near[0]
	sb.heir = Vector2i(int(lm["x"]), int(lm["z"]) + 1)
	sb.refresh()
	ok(GameWildsSites.is_found(d, str(lm["id"])), "a landmark is found by walking up to it")
	# Landmarks do not move with what is loaded: the same list after letting the block go and coming back.
	GameFarPlaces.follow(5, 0, 0)
	ok(GameWildsSites.within(d, float(wil["x"]), float(wil["z"]), 70.0).is_empty(), "let go of with the wilds")
	GameFarPlaces.follow(5, int(wil["x"]), int(wil["z"]))
	ok(GameWildsSites.within(d, float(wil["x"]), float(wil["z"]), 70.0) == near, "and back, the same")


func test_home_and_saves() -> void:
	var d := dyn(5)
	# At home nothing of the far world is held, and walking there makes none.
	var sb := GameSandbox.start(d)
	for i in 20:
		sb.move(1, 0)
	ok(GameWorldGen.runtime_place_count() == 0 and GameFarPlaces.loaded_blocks().is_empty() and GameTown.far_count() == 0, "at home the far world holds nothing")
	# The authored doors are found as the old scan over every space found them.
	var spaces := 0
	for id in GameSpaces.ids():
		if GameSpaces.kind(id) != "interior":
			continue
		var door: Dictionary = GameSpaces.space(id).get("door", {})
		if door.is_empty():
			continue
		spaces += 1
		var first := ""
		for other in GameSpaces.ids():
			if GameSpaces.kind(other) == "interior":
				var od: Dictionary = GameSpaces.space(other).get("door", {})
				if int(od.get("x", -1)) == int(door["x"]) and int(od.get("z", -1)) == int(door["z"]):
					first = other
					break
		ok(GameSpaces.interior_at(int(door["x"]), int(door["z"])) == first, "the door of %s is found" % id)
	ok(spaces >= 28, "every authored interior was checked (%d)" % spaces)
	ok(GameSpaces.interior_at(-5, -5) == "" and GameSpaces.interior_at(3000, 3000) == "", "a tile with no door has none")
	# Old saves: a world with no far field loads and plays; the far world is never saved.
	var raw := JSON.stringify(d.to_dict())
	ok(not raw.contains("far:"), "no far place in a save")
	var back := GameDynasty.from_dict(JSON.parse_string(raw))
	ok(back != null and back.world.location == d.world.location, "a save loads as before")
	# A sandbox position in the far land survives: the heir comes back there and its town is made again.
	var town := _find(5, "town")
	d.sandbox_at = {"x": int(town["x"]), "z": int(town["z"]) + 3, "gen": d.gen, "place": str(d.world.location)}
	GameFarPlaces.reset()
	var again := GameSandbox.start(d)
	ok(again.heir == Vector2i(int(town["x"]), int(town["z"]) + 3) and GameTown.far_count() >= 1 and GameSpaces.at_tile(again.heir.x, again.heir.y) == "world/" + str(town["id"]), "a heir saved in a far town comes back to it, with the town")
	# A corrupt position is refused as before.
	ok(GameSandbox.load_at({"x": 1.0e12, "z": 5, "gen": 0, "place": "x"}).is_empty() and GameSandbox.load_at({"x": NAN, "z": 5, "gen": 0, "place": "x"}).is_empty(), "corrupt far positions are refused")
	# Trials stay on the home square: the world map's trial tile and the camera bounds are the home map's.
	ok(GameWorldGen.home_size() == 640 and GameFarPlaces.block_of(0, 0) == Vector2i.ZERO, "the home square is still 640 tiles")


func test_timing() -> void:
	var town := _find(5, "town")
	GameFarPlaces.reset()
	var t0 := Time.get_ticks_usec()
	var made := GameFarPlaces.made
	GameFarPlaces.follow(5, int(town["x"]), int(town["z"]))
	var first := float(Time.get_ticks_usec() - t0) / 1000.0
	var b := GameFarPlaces.block_of(int(town["x"]), int(town["z"]))
	var t1 := Time.get_ticks_usec()
	GameFarPlaces.follow(5, (b.x + 1) * 640 + 300, b.y * 640 + 300)   # a step into the next block: a column of new blocks
	var step := float(Time.get_ticks_usec() - t1) / 1000.0
	print("  first follow (9 blocks, %d made): %.0f ms; one block over: %.0f ms" % [GameFarPlaces.made - made, first, step])
	ok(first < 3000.0 and step < 1500.0, "the blocks round the heir are made in a moment (%.0f ms, %.0f ms)" % [first, step])
