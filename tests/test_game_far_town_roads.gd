## The far towns' roads can be walked (GameFarPlaces: a tree of short runtime roads joins a block's places, GameRoads.lane, fords over the
## rivers): over many seeds and blocks, a walker (GamePath, data/world/pathing.json `walker`) set down in each far town of a new game reaches
## every other place its block's roads join it to, keeping to the roads (a few tiles either side of each road's line) and the places' own
## ground, with every step one it could also take back (no climb past the walker's `max_climb` either way), the gates open. Seed 2's block
## 4,-2 is in the sweep: its town:0 was cut off, by trees standing on its roads and in a road's ford, and its dungeon:2 by the bank its dry
## ground ended in above a river, twice its radius out; other blocks by a road dropping into a valley's narrow ditch. From town_gen 3
## (GameFarPlaces.ROADS_GEN) no tree or outcrop stands within roads.json `far_clear` of a far road (GameRoads.far_way), a valley is widened
## and made shallow under a road (worldgen.json `water.road_ramp`, GameFarLand._water) and a dungeon's calm reaches `clear_outer` past its
## radius (GameFarLand._near_place). An old save's far land (town_gen 2, 1 or 0) is the same as before, tile for tile.
## Run: godot --headless --path . -s res://tests/test_game_far_town_roads.gd
## (FAR_ROADS_SEEDS=n sweeps seeds 1 to n instead of the usual few; slow: 40 seeds, 266 towns, pass in about ten minutes.)
extends SceneTree

var fails := 0
var checks := 0
var walker: Dictionary

## How far from a road's line the walker may stray (tiles): the road is a tile or two wide (roads.json half_width and wobble), a ford a
## little wider; the walker keeps to it and a step or two beside it.
const LANE := 3.5
## How far past a town's wall the walker may go round it (tiles), and past the ground of a dungeon or the middle of the wilds.
const TOWN_ROOM := 6.0
const PLACE_ROOM := 3.0
## The usual sweep: seeds and the blocks of each (each one some way off the home map, on all sides), seed 2's block 4,-2 among them.
const SEEDS := [1, 2, 3, 5, 8, 13]
const BLOCKS := [Vector2i(4, -2), Vector2i(-3, 2), Vector2i(2, 3), Vector2i(-2, -4)]


func ok(cond: bool, what: String) -> void:
	checks += 1
	if not cond:
		fails += 1
		print("FAIL: ", what)


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	GameData.load_all()
	walker = GamePath.data()["movers"]["walker"]
	var t0 := Time.get_ticks_msec()
	var seeds: Array = SEEDS
	var wide := int(OS.get_environment("FAR_ROADS_SEEDS")) if OS.get_environment("FAR_ROADS_SEEDS") != "" else 0
	if wide > 0:
		seeds = range(1, wide + 1)
	test_seed_two()
	test_old_save()
	var towns := 0
	for sd in seeds:
		var d := GameDynasty.new_game(int(sd), "Tess", "warrior", "faetouched", "human")
		d.pending_event = {}
		for b in BLOCKS:
			towns += _check_block(d, b)
	ok(towns >= 20, "the sweep walks the roads of a good number of far towns (%d)" % towns)
	GameFarPlaces.reset()
	print("  (%d far towns in %.1f s)" % [towns, float(Time.get_ticks_msec() - t0) / 1000.0])
	print("far town roads tests: %d checks, %d failures" % [checks, fails])
	quit(1 if fails > 0 else 0)


## Seed 2, block 4,-2: the town found cut off. Nothing stands on its block's roads once they are loaded (no tree, no outcrop), while the
## home map's roads are as they always were (GameRoads.far_way is never true there); its dungeon:2 by a river comes down to the river by
## degrees (no step a walker cannot climb on its road within the dungeon's calm).
func test_seed_two() -> void:
	var d := GameDynasty.new_game(2, "Tess", "warrior", "faetouched", "human")
	d.pending_event = {}
	var blk := GameFarPlaces.block_data(2, Vector2i(4, -2))
	var town := {}
	var dungeon := {}
	for p in blk["places"]:
		if str(p["id"]) == "far:4:-2:town:0":
			town = p
		if str(p["id"]) == "far:4:-2:dungeon:2":
			dungeon = p
	ok(not town.is_empty() and not dungeon.is_empty(), "seed 2's block 4,-2 holds its town:0 and dungeon:2")
	if town.is_empty() or dungeon.is_empty():
		return
	var ends := 0
	for r in blk["roads"]:
		if (is_equal_approx(float(r[0]), float(town["x"])) and is_equal_approx(float(r[1]), float(town["z"]))) or (is_equal_approx(float(r[2]), float(town["x"])) and is_equal_approx(float(r[3]), float(town["z"]))):
			ends += 1
	ok(ends >= 2, "and roads leave the town (%d)" % ends)
	GameFarPlaces.follow(2, int(town["x"]), int(town["z"]))
	GameFarPlaces.settle()
	var on := 0
	var standing := 0
	for r in blk["roads"]:
		var a := Vector2(float(r[0]), float(r[1]))
		var c := Vector2(float(r[2]), float(r[3]))
		for i in int(a.distance_to(c)):
			var p := a.lerp(c, float(i) / a.distance_to(c))
			for o in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1)]:
				var t: Vector2i = Vector2i(int(round(p.x)), int(round(p.y))) + o
				if not GameRoads.far_way(t.x, t.y):
					continue
				on += 1
				if not (GameWorldGen.tile(d, t.x, t.y)["node"] as Dictionary).is_empty():
					standing += 1
	ok(on > 1000 and standing == 0, "no tree or outcrop stands on the block's roads (%d of %d tiles)" % [standing, on])
	var home_road := 0
	for l in GameRoads.links():
		var a := Vector2(float(l["ax"]), float(l["az"]))
		var c := Vector2(float(l["bx"]), float(l["bz"]))
		for i in 20:
			var p := a.lerp(c, float(i) / 20.0)
			if GameRoads.far_way(int(round(p.x)), int(round(p.y))):
				home_road += 1
	ok(home_road == 0, "the home map's roads keep what stands on them (%d tiles taken for far roads)" % home_road)
	var near := GameFarLand._near_place(float(dungeon["x"]) + 12.0, float(dungeon["z"]))
	ok(str(near["anchor"].get("id", "")) == "far:4:-2:dungeon:2", "a far dungeon's calm reaches past twice its radius, to its clear_outer (%s)" % near["anchor"].get("id", ""))
	var ground := GamePath.world_ground(d, {}, GameWorldGen.MINE_SITE, false)
	var worst := 0
	var prof: Array = []
	for r in blk["roads"]:
		var a := Vector2(float(r[0]), float(r[1]))
		var c := Vector2(float(r[2]), float(r[3]))
		var at := Vector2(float(dungeon["x"]), float(dungeon["z"]))
		if a != at and c != at:
			continue
		var dir := ((c if a == at else a) - at).normalized()
		var last := int(ground["surface"].call(int(at.x), int(at.y))["h"])
		for i in range(1, 24):
			var p := at + dir * float(i)
			var h := int(ground["surface"].call(int(round(p.x)), int(round(p.y)))["h"])
			worst = maxi(worst, absi(h - last))
			prof.append(h)
			last = h
	ok(worst <= int(walker["max_climb"]), "the dungeon's road comes down to the river by steps a walker can climb (the steepest %d: %s)" % [worst, prof])


## An old save's far land (town_gen 2, 1 or 0, from before walkable far roads) is as it was, tile for tile: the land, the water and what
## stands on it along seed 2's block 4,-2's roads and round its dungeons (OLD_DIGESTS were taken on the code before the change, #304's:
## 2 is also what main gave its new games before #304, 1 the first plans, 0 the authored towns); a new game's (town_gen 3) is NEW_DIGEST.
const OLD_DIGESTS := {2: 583889371, 1: 1721743031, 0: 3681616056}
const NEW_DIGEST := 906555249


func test_old_save() -> void:
	var d := GameDynasty.new_game(2, "Tess", "warrior", "faetouched", "human")
	d.pending_event = {}
	d.world_gen = 2   # (as the saves these were taken from: the towns of a later world have farms, tests/test_game_farmland.gd)
	GameWorldGen.sync(d)
	var new_digest := far_digest(d)
	ok(d.town_gen == GameTownPlan.CURRENT and GameTownPlan.CURRENT >= GameFarPlaces.ROADS_GEN and GameFarPlaces.clear_roads(), "a new game's far roads are walkable (town_gen %d)" % d.town_gen)
	ok(new_digest == NEW_DIGEST, "a new game's far land along those roads is as when walkable far roads came in (%d)" % new_digest)
	for gen in OLD_DIGESTS:
		d.town_gen = int(gen)
		GameTownPlan.use(2, int(gen))
		var old := far_digest(d)
		print("  (far land digest: town_gen %d %d, new %d)" % [gen, old, new_digest])
		ok(not GameFarPlaces.clear_roads(), "a town_gen %d save's far roads are as they were (not cleared)" % gen)
		var calm := 0
		for p in GameFarPlaces.places_of(2, Vector2i(4, -2)):
			if p.has("calm"):
				calm += 1
		ok(calm == 0, "and its dungeons' calm reaches twice their radius, as it did (%d with more)" % calm)
		ok(old == int(OLD_DIGESTS[gen]), "a town_gen %d save's far land along the roads and round the dungeons is as it was, tile for tile (%d)" % [gen, old])
		ok(new_digest != old, "a new game's is not")
	GameTownPlan.use(2, GameTownPlan.CURRENT)


## A digest of the far land (biome, height, water, what stands there) along seed 2's block 4,-2's roads and round its dungeons, its town:0 loaded.
static func far_digest(d: GameDynasty) -> int:
	var b := Vector2i(4, -2)
	var blk := GameFarPlaces.block_data(2, b)
	var town := {}
	for p in blk["places"]:
		if str(p["id"]) == "far:4:-2:town:0":
			town = p
	GameFarPlaces.follow(2, int(town["x"]), int(town["z"]))
	GameFarPlaces.settle()
	var tiles := {}
	for r in blk["roads"]:
		var a := Vector2(float(r[0]), float(r[1]))
		var c := Vector2(float(r[2]), float(r[3]))
		for i in int(a.distance_to(c)) + 1:
			var p := a.lerp(c, float(i) / a.distance_to(c))
			for dz in range(-3, 4):
				for dx in range(-3, 4):
					tiles[Vector2i(int(round(p.x)) + dx, int(round(p.y)) + dz)] = true
	for p in blk["places"]:
		if str(p["type"]) == "dungeon":
			for dz in range(-20, 21):
				for dx in range(-20, 21):
					tiles[Vector2i(int(p["x"]) + dx, int(p["z"]) + dz)] = true
	var keys: Array = tiles.keys()
	keys.sort()
	var parts := PackedStringArray()
	for t in keys:
		var tl: Dictionary = GameWorldGen.tile(d, t.x, t.y)
		parts.append("%s%d%s%s" % [str(tl["biome"]).substr(0, 2), int(tl["height"]), str(tl["body"]).substr(0, 1), str((tl["node"] as Dictionary).get("kind", "")).substr(0, 2)])
	return hash("|".join(parts))


## Loads a block round each of its towns (so every town is raised), then from each town floods the walkable tiles along the block's roads
## and checks every place the roads join it to is reached. The number of towns walked from.
func _check_block(d: GameDynasty, b: Vector2i) -> int:
	if not GameFarPlaces.exists(b):
		return 0
	var sd := d.seed_value
	var t0 := Time.get_ticks_msec()
	var blk := GameFarPlaces.block_data(sd, b)
	var places: Array = blk["places"]
	var roads: Array = blk["roads"]
	var towns: Array = places.filter(func(p): return str(p["type"]) == "town")
	if towns.is_empty() or roads.is_empty():
		return 0
	for t in towns:
		GameFarPlaces.follow(sd, int(t["x"]), int(t["z"]))
		GameFarPlaces.settle()
	var t1 := Time.get_ticks_msec()
	var walked := 0
	var ground := GamePath.world_ground(d, {}, GameWorldGen.MINE_SITE, false)
	var room: Array = []   # [centre, how far round it the walker may go] of each place
	for p in places:
		var r := (GameWalls.radius(str(p["id"])) + TOWN_ROOM) if str(p["type"]) == "town" else float(p["radius"]) + PLACE_ROOM
		room.append([Vector2(float(p["x"]), float(p["z"])), r])
	var floods: Array = []   # (every step can be taken back, so a town another's flood reached shares its flood)
	for t in towns:
		var joined := _joined(places, roads, t)
		if joined.is_empty():
			continue
		ok(GameFarPlaces.raised(str(t["id"])), "s%d %s is raised once the heir stands in it" % [sd, t["id"]])
		walked += 1
		var start := _start(ground, t)
		var seen := {}
		for f in floods:
			if (f as Dictionary).has(start):
				seen = f
		if seen.is_empty():
			seen = _flood(ground, start, roads, room)
			floods.append(seen)
		var missing: Array = []
		for q in joined:
			var reach := 2.0 if str(q["type"]) == "town" else float(q["radius"]) + 2.0
			if not _near(seen, Vector2(float(q["x"]), float(q["z"])), reach):
				missing.append(str(q["id"]))
		ok(missing.is_empty(), "s%d %s: a walker on its roads reaches every place they join it to (cut off from %s)" % [sd, t["id"], missing])
	print("    s%d block %s: %d towns, loaded in %d ms, walked in %d ms" % [sd, b, walked, t1 - t0, Time.get_ticks_msec() - t1])
	return walked


## The places a town's roads join it to, by way of the block's tree (the town itself left out).
func _joined(places: Array, roads: Array, t: Dictionary) -> Array:
	var at := Vector2(float(t["x"]), float(t["z"]))
	var reached := {at: true}
	var grew := true
	while grew:
		grew = false
		for r in roads:
			var a := Vector2(float(r[0]), float(r[1]))
			var c := Vector2(float(r[2]), float(r[3]))
			if reached.has(a) != reached.has(c):
				reached[a] = true
				reached[c] = true
				grew = true
	var out: Array = []
	for p in places:
		var v := Vector2(float(p["x"]), float(p["z"]))
		if v != at and reached.has(v):
			out.append(p)
	return out


## Where the walker is set down in a town: its middle, else the nearest tile it can stand on.
func _start(ground: Dictionary, t: Dictionary) -> Vector2i:
	var c := Vector2i(int(t["x"]), int(t["z"]))
	for r in 6:
		for dz in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if maxi(absi(dx), absi(dz)) == r and GamePath.passable(ground, Vector3i(c.x + dx, GamePath.SURFACE, c.y + dz), walker):
					return c + Vector2i(dx, dz)
	return c


func _seg(p: Vector2, a: Vector2, b: Vector2) -> float:
	var ab := b - a
	var t := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 0.0001), 0.0, 1.0)
	return p.distance_to(a + ab * t)


## Whether a tile is on the way: within LANE of a road's line, or on (or just round) a place's ground.
func _on_way(p: Vector2, roads: Array, room: Array) -> bool:
	for r in room:
		if p.distance_to(r[0]) <= float(r[1]):
			return true
	for r in roads:
		if _seg(p, Vector2(float(r[0]), float(r[1])), Vector2(float(r[2]), float(r[3]))) <= LANE:
			return true
	return false


## The tiles a walker reaches from a tile, keeping to the way and taking only steps it could take back.
func _flood(ground: Dictionary, start: Vector2i, roads: Array, room: Array) -> Dictionary:
	var seen := {start: true}
	var q: Array = [Vector3i(start.x, GamePath.SURFACE, start.y)]
	var head := 0
	var climb := int(walker["max_climb"])
	while head < q.size():
		var c: Vector3i = q[head]
		head += 1
		var hc := int(ground["surface"].call(c.x, c.z).get("h", 0))
		for nb in GamePath.neighbours(ground, c, walker):
			var n: Vector3i = nb[0]
			if n.y != GamePath.SURFACE:
				continue
			var t := Vector2i(n.x, n.z)
			if seen.has(t):
				continue
			if absi(int(ground["surface"].call(n.x, n.z).get("h", 0)) - hc) > climb:
				continue   # (one way only: a drop the walker could not climb back)
			if not _on_way(Vector2(t), roads, room):
				continue
			seen[t] = true
			q.append(n)
	return seen


func _near(seen: Dictionary, p: Vector2, r: float) -> bool:
	var ri := int(ceil(r))
	for dz in range(-ri, ri + 1):
		for dx in range(-ri, ri + 1):
			if Vector2(dx, dz).length() <= r and seen.has(Vector2i(int(round(p.x)) + dx, int(round(p.y)) + dz)):
				return true
	return false
