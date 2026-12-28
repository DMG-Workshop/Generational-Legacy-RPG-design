## The places of the far world (stage 7 of the bigger world; data/world/far_places.json, validated by `validate`, checked by tools/check_data.gd).
## The world past the home map's moat is cut into blocks the size of the home map (640 tiles, aligned so the home map is block 0,0: about 40,000
## blocks), and each block holds about what the home map holds, towns, dungeons and wilds, in a number drawn for the block from the seed (a whole
## number from `min` to `max` of each kind, so the mean is the home map's 4, 6 and 7) at keyed spots on land. A block is a pure function of
## (seed, block): nothing in it depends on which blocks were made before, on the order of a walk or on what is loaded. The world is never held
## whole: `follow` (called from the sandbox as the heir walks) makes the blocks round the heir's own (`load_radius`) and lets go of the ones past
## `keep_radius`, handing their places to GameWorldGen as runtime places (the ground of a town is levelled, its trees cleared, its roads fords
## over rivers), their towns' buildings to GameTown and their doors to GameSpaces, so memory follows the heir, not the world. A place's
## influence stays inside its block (`margin`), so the land inside the heir's block is the same whatever else is loaded. Nothing here is saved
## (the family's marks on a far place are keyed on tiles and ids, as at home), and nothing here draws a die of the dynasty's.
## A town is a copy of one of the four authored towns (buildings, doors, the interior and person of each service: the home town's, so every shop
## works); a dungeon is a cave mouth into GameDelve's caves at its middle; the wilds are ground where GameWildsSites puts landmarks.
class_name GameFarPlaces
extends RefCounted

const PATH := "res://data/world/far_places.json"
const TAG := 600   # the noise tags used here (GameWorldGen._lat) run from this up
const KINDS := ["town", "dungeon", "wilds"]
## The town_gen (GameTownPlan) from which a block's roads are made to be walked: no tree or outcrop on them (GameRoads.far_way), a valley
## they cross widened and made shallow under them (settings.water `road_ramp`, GameFarLand._water) and a dungeon's calm reaching
## `clear_outer` past its radius (its `calm`, GameFarLand._near_place), so no bank cuts a road off. An older game's far land is as it was.
const ROADS_GEN := 3

static var _cache: Dictionary = {}
static var _seed := -1
static var _gen := 0                    # the town plans' generation the blocks were made for (GameTownPlan.gen_now: 0 copies the authored towns)
static var _far_gen := 0                # and the far land's (GameFarLand.gen_now: the land the places were chosen on)
static var _farms := false             # and whether the towns have farms (GameFarmland; `_want_farms`)
static var _blocks: Dictionary = {}     # tile_key of a block -> {places, roads}, the least recently used let go (settings.block_keep)
static var _stamp: Dictionary = {}
static var _tick := 0
static var _loaded: Dictionary = {}     # tile_key of a block -> its Vector2i, for each block whose places are in GameWorldGen now
static var _cur := Vector2i(1 << 40, 1 << 40)
static var _wild_count := 0             # the wilds loaded now (a quick "none" for wilds_ground)
static var made := 0                    # blocks worked out (tests)
static var _ahead: Dictionary = {}      # tile_key of a block -> BlockJob: a block being worked out on a worker (only with threads)
static var _later_add: Array = []       # the blocks `follow` left to load on the next frames (`pump`), and to let go
static var _later_drop: Array = []
# A planned town's layout (GameTownPlan, a game with town plans) is made only when its ground is needed: the heir within `plan_near` tiles
# of it (made here if no worker has it ready), or within `plan_ahead` with threads (made on a worker and raised when done). Kept by the
# town's id, apart from the blocks, the least recently used let go past `plan_keep`.
static var _plans: Dictionary = {}      # town id -> its plan ({}: none, the archetype's layout)
static var _plan_stamp: Dictionary = {}
static var _plan_jobs: Dictionary = {}  # town id -> PlanJob on a worker
static var _unraised: Dictionary = {}   # town id -> the place of a planned town loaded but not raised yet
static var _at := Vector2i(1 << 40, 1 << 40)   # the tile `follow` was last asked about
static var plans_made := 0              # plans worked out (tests)


## One block worked out on a worker thread (`_make` reads the data and the fields of the land, never the runtime places, and writes no static).
class BlockJob extends RefCounted:
	var seed_value := 0
	var gen := 0
	var farms := false
	var b := Vector2i.ZERO
	var task := -1
	var waited := false
	var out: Dictionary = {}

	func run() -> void:
		out = GameFarPlaces._make(seed_value, b, gen, farms)

	func wait() -> void:
		if not waited:
			WorkerThreadPool.wait_for_task_completion(task)
			waited = true


## One town's plan worked out on a worker (`make_plan` reads the data and the fields of the land only).
class PlanJob extends RefCounted:
	var seed_value := 0
	var gen := 0
	var town: Dictionary = {}
	var task := -1
	var waited := false
	var out: Dictionary = {}

	func run() -> void:
		out = GameFarPlaces.make_plan(seed_value, town, gen)

	func wait() -> void:
		if not waited:
			WorkerThreadPool.wait_for_task_completion(task)
			waited = true


static func data() -> Dictionary:
	if _cache.is_empty():
		_cache = GameData.load_json(PATH)
	return _cache


## Whether the far roads loaded now are walkable ones (their blocks made for town_gen ROADS_GEN or later): GameRoads.far_way clears them
## and GameFarLand._water brings them down into a valley gently. Read by the land's workers: it changes only inside a change of the places.
static func clear_roads() -> bool:
	return _gen >= ROADS_GEN


## The seed the far world was last made for (-1 for none yet): what a berth's mast is worked out from when no dynasty is at hand.
static func seed_now() -> int:
	return _seed


static func setting(key: String) -> Variant:
	return data()["settings"][key]


static func kind_def(kind: String) -> Dictionary:
	return data()["kinds"][kind]


static func text(key: String, vals: Dictionary = {}) -> String:
	return str(data()["text"][key]).format(vals)


# ---------------------------------------------------------------- blocks

## The block a tile is in: (floor(x / 640), floor(z / 640)); the home map is block (0, 0).
static func block_of(x: int, z: int) -> Vector2i:
	var n := int(setting("block"))
	return Vector2i(floori(float(x) / float(n)), floori(float(z) / float(n)))


static func block_rect(b: Vector2i) -> Rect2i:
	var n := int(setting("block"))
	return Rect2i(b.x * n, b.y * n, n, n)


## Whether a block takes part: not the home map's own (authored), and some of it is in the world.
static func exists(b: Vector2i) -> bool:
	return b != Vector2i.ZERO and GameWorldGen.bounds().intersects(block_rect(b))


## How many blocks the world holds (the home block not counted).
static func block_count() -> int:
	var r := GameWorldGen.bounds()
	var lo := block_of(r.position.x, r.position.y)
	var hi := block_of(r.end.x - 1, r.end.y - 1)
	return (hi.x - lo.x + 1) * (hi.y - lo.y + 1) - 1


## What the authored home map holds of each kind: {town, dungeon, wilds}.
static func home_counts() -> Dictionary:
	var out := {"town": 0, "dungeon": 0, "wilds": 0}
	for a in GameWorldGen.anchors():
		if out.has(str(a["type"])):
			out[str(a["type"])] = int(out[str(a["type"])]) + 1
	return out


static func _u(seed_value: int, b: Vector2i, tag: int, a: int = 0, c: int = 0) -> float:
	return GameWorldGen._lat(seed_value, TAG + tag, b.x * 4096 + a, b.y * 4096 + c)


## How many places of each kind a block is given (before the land says where they can stand): {town, dungeon, wilds}. A whole number from
## `min` to `max` of the kind, every number as likely, so the mean is the home map's own count.
static func counts(seed_value: int, b: Vector2i) -> Dictionary:
	var out := {}
	for i in KINDS.size():
		var k := kind_def(KINDS[i])
		out[KINDS[i]] = int(k["min"]) + int(_u(seed_value, b, 1 + i) * float(int(k["max"]) - int(k["min"]) + 1))
	return out


## The places of a block, worked out (or taken from the small cache) from the seed and the block alone: [{id, type, name, biome, x, z, radius,
## ground, group, bx, bz, ...}] in the order town, dungeon, wilds, each as it was drawn; and `roads` ([ax, az, bx, bz]) between them.
static func block_data(seed_value: int, b: Vector2i) -> Dictionary:
	if _stale(seed_value):
		_reset(seed_value)
	var key := GameWorldGen.tile_key(b.x, b.y)
	_tick += 1
	_stamp[key] = _tick
	if _blocks.has(key):
		return _blocks[key]
	var out := {"places": [], "roads": []}
	if _ahead.has(key):
		var job: BlockJob = _ahead[key]
		job.wait()
		_ahead.erase(key)
		out = job.out
		made += 1
	elif exists(b):
		out = _make(seed_value, b, _gen, _farms)
		made += 1
	_keep_block(key, out)
	return out


static func _keep_block(key: int, out: Dictionary) -> void:
	if _blocks.size() >= int(setting("block_keep")):
		_trim()
	_blocks[key] = out
	_tick += 1
	_stamp[key] = _tick


## Whether the blocks are worked out ahead on worker threads (GameChunkStream's threaded mode: a window; never headless unless forced).
static func threaded() -> bool:
	return GameChunkStream.effective() == GameChunkStream.Mode.THREADED


## Starts working out blocks on worker threads (those not kept, not started and in the world), so `block_data` finds them made. Nothing
## without threads. The answer is the same block, made wherever.
static func prefetch(seed_value: int, list: Array) -> int:
	if not threaded():
		return 0
	if _stale(seed_value):
		_reset(seed_value)
	data()
	_warm()
	var started := 0
	for c in list:
		var b: Vector2i = c
		var key := GameWorldGen.tile_key(b.x, b.y)
		if _blocks.has(key) or _ahead.has(key) or not exists(b):
			continue
		var job := BlockJob.new()
		job.seed_value = seed_value
		job.gen = _gen
		job.farms = _farms
		job.b = b
		job.task = WorkerThreadPool.add_task(job.run, true, "far block")
		_ahead[key] = job
		started += 1
	return started


## Loads everything a worker reads before one starts (never on a worker).
static func _warm() -> void:
	GameTownPlan.data()
	GameTown.data()
	GameWalls.data()
	GameTownPlan.warm()
	warm_names()
	GameWorldGen.prepare_threads()
	GameChunkStream._ensure_guard()


## Takes the blocks the workers have finished into the cache (never waits).
static func _collect() -> void:
	for key in _ahead.keys():
		var job: BlockJob = _ahead[key]
		if not job.waited and not WorkerThreadPool.is_task_completed(job.task):
			continue
		job.wait()
		_ahead.erase(key)
		if job.seed_value == _seed and job.gen == _gen and not _blocks.has(key):
			made += 1
			_keep_block(key, job.out)


## Waits for every block and town plan on a worker and drops them (a new seed, the game closing).
static func wait_prefetch() -> void:
	for key in _ahead.keys():
		(_ahead[key] as BlockJob).wait()
	_ahead.clear()
	for id in _plan_jobs.keys():
		(_plan_jobs[id] as PlanJob).wait()
	_plan_jobs.clear()


static func prefetching() -> int:
	return _ahead.size()


static func places_of(seed_value: int, b: Vector2i) -> Array:
	return block_data(seed_value, b)["places"]


static func _trim() -> void:
	var order: Array = []
	for k in _stamp:
		order.append([int(_stamp[k]), k])
	order.sort()
	for i in maxi(1, order.size() / 4):
		_blocks.erase(order[i][1])
		_stamp.erase(order[i][1])


static func _make(seed_value: int, b: Vector2i, gen: int = 0, farms: bool = false) -> Dictionary:
	var s: Dictionary = data()["settings"]
	var rect := block_rect(b)
	var span := int(s["block"]) - 2 * int(s["margin"])
	var places: Array = []
	var cnt := counts(seed_value, b)
	var taken := {}   # the names given in the block so far
	for ki in KINDS.size():
		var kind: String = KINDS[ki]
		for i in int(cnt[kind]):
			for t in int(s["tries"]):
				var x := rect.position.x + int(s["margin"]) + int(_u(seed_value, b, 10 + ki, i, t) * float(span))
				var z := rect.position.y + int(s["margin"]) + int(_u(seed_value, b, 20 + ki, i, t) * float(span))
				if _fits(seed_value, kind, x, z, places):
					var p := _place(seed_value, b, kind, i, x, z, taken)
					taken[str(p["name"])] = true
					places.append(p)
					break
	var roads := _roads(seed_value, places)
	if gen >= ROADS_GEN:
		for p in places:
			if str(p["type"]) == "dungeon":
				p["calm"] = float(p["radius"]) + float(GameWorldGen.setting("water")["clear_outer"])
	if gen >= 1:
		for p in places:
			if str(p["type"]) == "town":
				_note_town(seed_value, b, p, roads, places)
	return {"places": places, "roads": roads, "farms": GameFarmland.far_spots(seed_value, places, roads) if farms else []}


## Marks a far town to be laid out (a game with town plans): whether it is a city (a keyed share are), the angles of the block's roads
## that leave it and the place each leads to. Cheap: the plan itself (`make_plan`) is made only when the town's ground is needed.
static func _note_town(seed_value: int, b: Vector2i, p: Dictionary, roads: Array, places: Array) -> void:
	var x := float(p["x"])
	var z := float(p["z"])
	var leaving: Array = []   # [angle, the place's name] of each road out of the town
	for q in places:
		if q == p:
			continue
		for r in roads:
			var a_here := is_equal_approx(float(r[0]), x) and is_equal_approx(float(r[1]), z)
			var b_here := is_equal_approx(float(r[2]), x) and is_equal_approx(float(r[3]), z)
			var a_there := is_equal_approx(float(r[0]), float(q["x"])) and is_equal_approx(float(r[1]), float(q["z"]))
			var b_there := is_equal_approx(float(r[2]), float(q["x"])) and is_equal_approx(float(r[3]), float(q["z"]))
			if (a_here and b_there) or (b_here and a_there):
				leaving.append([rad_to_deg(atan2(float(q["z"]) - z, float(q["x"]) - x)), str(q["name"])])
	p["planned"] = true
	p["city"] = _u(seed_value, b, 50, int(p["n"]), 0) < float(GameTownPlan.setting("city_share"))
	p["road_angles"] = GameTownPlan.angles_from(x, z, roads)
	p["leaving"] = leaving


## A far town's plan (GameTownPlan.make) keyed on the seed and the town, with a gate where each of the block's roads meets its wall (each
## gate knows the place its road leads to), its mooring mast where GameTownPlan.far_mast says, no gate with no road opening on water, and a
## building for every service it keeps; {} when no try found room for every service (never seen: the town keeps the archetype's layout).
## `gen` is the town plans' generation (GameTownPlan.CURRENT): the first (1) kept nothing open for a mast (its plan has a `mast` of its own,
## by the square) and asked nothing of the water. Pure: on a worker it reads only the data and the fields of the land.
static func make_plan(seed_value: int, p: Dictionary, gen: int = GameTownPlan.CURRENT) -> Dictionary:
	var id := str(p["id"])
	var x := int(p["x"])
	var z := int(p["z"])
	var town := {"x": float(p["x"]), "z": float(p["z"]), "radius": int(p["radius"]), "ground": float(p["ground"])}
	var memo := {}   # (the far land's crossings near the town, judged once for the whole plan)
	var dry := func(t: Vector2i) -> bool: return not GameFarLand.wet_by(seed_value, x + t.x, z + t.y, town, memo)
	var plan := GameTownPlan.make(seed_value, id, p["road_angles"], p["services"], false, bool(p["city"]), GameTownPlan.far_mast_tiles(seed_value, id) if gen >= 2 else [], dry, gen)
	if not bool(plan["ok"]):
		return {}
	for g in plan["gates"]:   # where its road leads: the road the gate was cut for, else the nearest in angle that leaves by its side
		var own := not (g["roads"] as Array).is_empty()
		var toward := float(g["roads"][0]) if own else float({"e": 0.0, "s": 90.0, "w": 180.0, "n": -90.0}[str(g["side"])])
		var best := ""
		var best_diff := 360.0 if own else 60.0
		for l in p["leaving"]:
			var diff := absf(fposmod(float(l[0]) - toward + 180.0, 360.0) - 180.0)
			if diff < best_diff:
				best_diff = diff
				best = str(l[1])
		g["road"] = best
	return plan


## The plan of a far town (made here, or taken from a worker or the cache): {} for a town with none (an old save's, or no room).
static func plan_of(p: Dictionary) -> Dictionary:
	if not bool(p.get("planned", false)):
		return {}
	var id := str(p["id"])
	_plan_tick(id)
	if _plans.has(id):
		return _plans[id]
	var plan := {}
	if _plan_jobs.has(id):
		var job: PlanJob = _plan_jobs[id]
		job.wait()
		_plan_jobs.erase(id)
		plan = job.out
	else:
		plan = make_plan(_seed, p, _gen)
	plans_made += 1
	_keep_plan(id, plan)
	return plan


static func _plan_tick(id: String) -> void:
	_tick += 1
	_plan_stamp[id] = _tick


static func _keep_plan(id: String, plan: Dictionary) -> void:
	if _plans.size() >= int(setting("plan_keep")):
		var order: Array = []
		for k in _plan_stamp:
			if _plans.has(k):
				order.append([int(_plan_stamp[k]), k])
		order.sort()
		for i in maxi(1, order.size() / 4):
			_plans.erase(order[i][1])
			_plan_stamp.erase(order[i][1])
	_plans[id] = plan
	_plan_tick(id)


## Starts a town's plan on a worker (threads only; not one kept or started already).
static func _start_plan(p: Dictionary) -> void:
	var id := str(p["id"])
	if _plans.has(id) or _plan_jobs.has(id) or not threaded():
		return
	_warm()
	var job := PlanJob.new()
	job.seed_value = _seed
	job.gen = _gen
	job.town = {"id": id, "x": p["x"], "z": p["z"], "radius": p["radius"], "ground": p["ground"], "services": (p["services"] as Array).duplicate(),
		"city": p["city"], "road_angles": (p["road_angles"] as Array).duplicate(), "leaving": (p["leaving"] as Array).duplicate(true)}
	job.task = WorkerThreadPool.add_task(job.run, true, "town plan")
	_plan_jobs[id] = job


## Takes the plans the workers have finished into the cache (never waits).
static func _collect_plans() -> void:
	for id in _plan_jobs.keys():
		var job: PlanJob = _plan_jobs[id]
		if not job.waited and not WorkerThreadPool.is_task_completed(job.task):
			continue
		job.wait()
		_plan_jobs.erase(id)
		if job.seed_value == _seed and job.gen == _gen:
			plans_made += 1
			_keep_plan(str(id), job.out)


## Raises the loaded towns whose ground is needed round a tile: every one within `plan_near` (its plan made here, or waited for, all of
## them started on workers first so they are made side by side), and with threads those within `plan_ahead` whose plans the workers have
## ready; the rest within `plan_ahead` are started on workers. Each town raised is one change of what is drawn there.
static func _raise_near(tx: int, tz: int) -> void:
	if _unraised.is_empty():
		return
	if not _plan_jobs.is_empty():
		_collect_plans()
	var near := float(setting("plan_near"))
	var ahead := float(setting("plan_ahead"))
	var now: Array = []
	for id in _unraised:
		var p: Dictionary = _unraised[id]
		var dist := Vector2(float(tx) - float(p["x"]), float(tz) - float(p["z"])).length()
		if dist <= near or (dist <= ahead and _plans.has(id)):
			now.append(p)
		elif dist <= ahead:
			_start_plan(p)
	if now.is_empty():
		return
	for p in now:
		_start_plan(p)   # (side by side on the workers; nothing without threads)
	for p in now:
		var plan := plan_of(p)
		_unraised.erase(str(p["id"]))
		_raise_town(p, plan)
		var ri := int(ceil(float(plan.get("radius", p["radius"])))) + int(GameWalls.setting("approach")) + 4
		GameWorldGen.note_drawn(Rect2i(int(p["x"]) - ri, int(p["z"]) - ri, 2 * ri + 1, 2 * ri + 1))


## Whether a far town is raised (its buildings, wall and doors in place); false for one loaded whose plan waits, or one not loaded.
static func raised(id: String) -> bool:
	return GameTown.far_buildings(id).size() > 0 and not _unraised.has(id)


## Whether a place of a kind can stand at a tile: in the world, on land (not near the shore: a town's ring too), off the biomes its kind
## avoids, high enough above the sea, and clear of the places already put in the block.
static func _fits(seed_value: int, kind: String, x: int, z: int, placed: Array) -> bool:
	var k := kind_def(kind)
	if not GameWorldGen.in_world(x, z):
		return false
	for p in placed:
		var gap := minf(float(k["gap"]), float(kind_def(str(p["type"]))["gap"]))
		if Vector2(float(x) - float(p["x"]), float(z) - float(p["z"])).length() < gap:
			return false
	var f: Dictionary = GameFarLand.settings()
	if not GameFarLand.land_over(seed_value, float(x), float(z), f, float(setting("land_min"))):
		return false
	var ring := float(k["ring"])
	if ring > 0.0:
		var n := int(setting("ring_samples"))
		for i in n:
			var a := TAU * float(i) / float(n)
			if not GameFarLand.land_over(seed_value, float(x) + cos(a) * ring, float(z) + sin(a) * ring, f, float(setting("ring_min"))):
				return false
	if GameFarLand.biome_at(seed_value, x, z) in (k["avoid"] as Array):
		return false
	if GameFarLand.ground_at(seed_value, x, z) < float(GameWorldGen.setting("sea_level")) + 4.0:
		return false
	return str(GameFarLand.natural(seed_value, x, z)[2]) == ""   # (not in a river or a lake, whose bed the place's own ground is cut from)


## The name of the `i`th place of a kind in block `b`, never one of the block's `taken` names nor an authored place's name. Each kind's names
## (a first word and a last) are dealt out to the blocks by the block's place in a repeating square (`name_spread` of the kind blocks a side,
## settings), so two blocks nearer than that never draw from the same names and no name comes twice in a neighbourhood. Keyed on the seed,
## the block and the place's number alone: the same whatever was made before it. (The wilds' last word follows the biome: they are dealt out
## by their first word.) When a block's share is used up, any name of the kind not taken in the block is drawn.
static func name_for(seed_value: int, b: Vector2i, kind: String, i: int, biome: String, taken: Dictionary) -> String:
	var nm: Dictionary = data()["names"]
	var spread := maxi(1, int((data()["settings"].get("name_spread", {}) as Dictionary).get(kind, 1)))
	var pools := _name_pools(kind, _last_biome(biome) if kind == "wilds" else "", spread)
	var colour := posmod(b.x, spread) * spread + posmod(b.y, spread)
	var tag := 30 + 2 * KINDS.find(kind)
	for pi in 2:   # the block's share, then (used up) the rest of the names
		var pool: Array = pools[colour] if pi == 0 else pools[spread * spread]
		if pool.is_empty():
			continue
		var start := mini(int(_u(seed_value, b, tag + pi, i, 0) * float(pool.size())), pool.size() - 1)
		for k in pool.size():   # (a name taken in the block: the next one along)
			var n := str(pool[(start + k) % pool.size()])
			if not taken.has(n):
				return n
	return "%s %d" % [str(nm["wilds_first"][0]), i + 1]   # (a table too small for the block: numbered)


static var _pools := {}   # "kind|biome|spread" -> [the names of each of the spread x spread shares..., then all of them], authored names left out


## Builds every kind's name pools (each biome of the wilds' last words) on the main thread, before a worker starts: the workers only read
## `_pools`, never write it (a Dictionary filled from two threads at once is not safe).
static func warm_names() -> void:
	var nm: Dictionary = data()["names"]
	for kind in KINDS:
		var spread := maxi(1, int((data()["settings"].get("name_spread", {}) as Dictionary).get(kind, 1)))
		if kind == "wilds":
			for biome in nm["wilds_last"]:
				_name_pools(kind, str(biome), spread)
		else:
			_name_pools(kind, "", spread)


## The biome whose last words a wilds' name takes: its own when the table has it, else the plains'.
static func _last_biome(biome: String) -> String:
	return biome if (data()["names"]["wilds_last"] as Dictionary).has(biome) else "plains"


## The names of a kind (the wilds': of a biome of the table, _last_biome) dealt into spread x spread shares, and all of them last. Built once
## from the tables, on the main thread (warm_names); a worker that found one missing would build it and not keep it.
static func _name_pools(kind: String, biome: String, spread: int) -> Array:
	var key := "%s|%s|%d" % [kind, biome, spread]
	if _pools.has(key):
		return _pools[key]
	var nm: Dictionary = data()["names"]
	var firsts: Array = nm[kind + "_first"]
	var lasts: Array = nm["town_last"] if kind == "town" else (nm["dungeon_last"] if kind == "dungeon" else nm["wilds_last"][biome])
	var classes := spread * spread
	var out: Array = []
	for c in classes + 1:
		out.append([])
	var authored := {}
	for l in GameData.world.get("locations", []):
		authored[str(l.get("name", ""))] = true
	for fi in firsts.size():
		for li in lasts.size():
			var n := (str(firsts[fi]) + str(lasts[li])) if kind == "town" else "%s %s" % [firsts[fi], lasts[li]]
			if authored.has(n):
				continue
			var k := fi if kind == "wilds" else fi * lasts.size() + li
			out[k % classes].append(n)
			out[classes].append(n)
	if OS.get_thread_caller_id() == OS.get_main_thread_id():
		_pools[key] = out
	return out


static func _pick(list: Array, u: float) -> String:
	return str(list[mini(int(u * float(list.size())), list.size() - 1)])


static func _place(seed_value: int, b: Vector2i, kind: String, i: int, x: int, z: int, taken: Dictionary = {}) -> Dictionary:
	var k := kind_def(kind)
	var ki := KINDS.find(kind)
	var biome := GameFarLand.biome_at(seed_value, x, z)
	var name := name_for(seed_value, b, kind, i, biome, taken)
	var out := {"id": "far:%d:%d:%s:%d" % [b.x, b.y, kind, i], "type": kind, "name": name, "biome": biome, "x": float(x), "z": float(z), "radius": int(k["radius"]),
		"ground": GameFarLand.ground_at(seed_value, x, z), "group": "%d,%d" % [b.x, b.y], "bx": b.x, "bz": b.y, "n": i}
	if kind == "town":
		var arch := _pick(data()["archetypes"]["town"], _u(seed_value, b, 36, i, 0))
		out["archetype"] = arch
		out["services"] = _services(seed_value, b, i, arch)
	if kind == "wilds":
		out["reach"] = int(k["reach"])
	return out


## The services a far town keeps: the core ones its archetype has, and each other with a keyed chance of `shop_keep`, in the archetype's order.
static func _services(seed_value: int, b: Vector2i, i: int, arch: String) -> Array:
	var out: Array = []
	var core: Array = data()["core_services"]
	var all: Array = GameWorld.place(arch).get("services", [])
	for j in all.size():
		var sv := str(all[j])
		if sv in core or _u(seed_value, b, 40, i, j) < float(setting("shop_keep")):
			out.append(sv)
	return out


## A tree of short roads over a block's places: the nearest pairs first (within `link_reach`), each only over dry land, none that closes a loop.
static func _roads(seed_value: int, places: Array) -> Array:
	var pairs: Array = []
	for i in places.size():
		for j in range(i + 1, places.size()):
			var d := Vector2(float(places[i]["x"]) - float(places[j]["x"]), float(places[i]["z"]) - float(places[j]["z"])).length()
			if d <= float(setting("link_reach")):
				pairs.append([d, i, j])
	pairs.sort_custom(func(p, q): return p[0] < q[0] or (p[0] == q[0] and (p[1] < q[1] or (p[1] == q[1] and p[2] < q[2]))))
	var root: Array = []
	for i in places.size():
		root.append(i)
	var out: Array = []
	for p in pairs:
		var ra := _find(root, int(p[1]))
		var rb := _find(root, int(p[2]))
		if ra == rb:
			continue
		var a: Dictionary = places[int(p[1])]
		var c: Dictionary = places[int(p[2])]
		if not _dry_line(seed_value, float(a["x"]), float(a["z"]), float(c["x"]), float(c["z"])):
			continue
		root[ra] = rb
		out.append([float(a["x"]), float(a["z"]), float(c["x"]), float(c["z"])])
	return out


static func _find(root: Array, i: int) -> int:
	while int(root[i]) != i:
		i = int(root[i])
	return i


static func _dry_line(seed_value: int, ax: float, az: float, bx: float, bz: float) -> bool:
	var f: Dictionary = GameFarLand.settings()
	var len := Vector2(bx - ax, bz - az).length()
	var steps := maxi(1, int(ceil(len / float(setting("link_step")))))
	for i in range(1, steps):
		var t := float(i) / float(steps)
		if not GameFarLand.land_over(seed_value, lerpf(ax, bx, t), lerpf(az, bz, t), f, float(setting("ring_min"))):
			return false
	return true


# ---------------------------------------------------------------- loading round the heir

## Forgets everything of the far world made so far (a new seed, a test): the places are taken out of GameWorldGen, GameTown and GameSpaces.
static func reset() -> void:
	_reset(-1)


## Whether what is kept was made for another world: another seed, or another generation of the towns, the far land or the farms.
static func _stale(seed_value: int) -> bool:
	return seed_value != _seed or GameTownPlan.gen_now() != _gen or GameFarLand.gen_now() != _far_gen or _want_farms() != _farms


## Whether the towns of the world in force have farms (GameFarmland).
static func _want_farms() -> bool:
	return GameWorldGen.world_gen() >= GameFarmland.GEN


static func _reset(seed_value: int) -> void:
	wait_prefetch()
	GameWorldGen.begin_places_change()
	_gen = GameTownPlan.gen_now()   # (in the change: the land's workers read it, clear_roads, and are held now)
	_far_gen = GameFarLand.gen_now()
	_farms = _want_farms()
	for c in loaded_blocks():
		_unload(c)
	GameWorldGen.end_places_change()
	GameTown.clear_far()
	GameWalls.clear_far()
	GameSpaces.clear_far()
	_loaded = {}
	_blocks = {}
	_plans = {}
	_plan_stamp = {}
	_unraised = {}
	_at = Vector2i(1 << 40, 1 << 40)
	_stamp = {}
	_wild_count = 0
	_later_add = []
	_later_drop = []
	_cur = Vector2i(1 << 40, 1 << 40)
	_seed = seed_value
	GameDelve.forget_mouths()


## Keeps the far world's places round a tile made: the blocks within `load_radius` of the tile's own are in GameWorldGen, those beyond
## `keep_radius` are let go. Cheap when the tile is in the block it was in. Nothing at all when no such block holds a place (the home map and its seas).
## The whole step is one change of the places (`GameWorldGen.begin_places_change`): the stream's workers are waited for once, and the ground
## is let go only where a place or road added or taken away can change it. While the land streams (GameChunkStream's mode is not OFF: a
## window) the step is spread: the blocks the land round the tile can feel (`urgent`) come at once, the rest (a border crossed brings blocks
## a whole block away) a few at a time on the next frames (`pump`, from GameChunkStream), and with threads the blocks are worked out on workers,
## side by side and the next ring ahead of time. Headless (a test, a seeded run) every block comes at once. The blocks are the same either way.
static func follow(seed_value: int, tx: int, tz: int) -> void:
	if _stale(seed_value):
		_reset(seed_value)
	if not _ahead.is_empty():
		_collect()
	_at = Vector2i(tx, tz)
	var here := block_of(tx, tz)
	if here == _cur:
		_raise_near(tx, tz)
		return
	_cur = here
	var r := int(setting("load_radius"))
	var add: Array = []
	for dz in range(-r, r + 1):
		for dx in range(-r, r + 1):
			var c := here + Vector2i(dx, dz)
			if here != Vector2i.ZERO and exists(c) and not _loaded.has(GameWorldGen.tile_key(c.x, c.y)):   # (on the home map nothing of the far world is made)
				add.append(c)
	var drop: Array = []
	var keep := int(setting("keep_radius"))
	for k in _loaded:
		var c: Vector2i = _loaded[k]
		if here == Vector2i.ZERO or maxi(absi(c.x - here.x), absi(c.y - here.y)) > keep:
			drop.append(c)
	add.sort_custom(func(p: Vector2i, q: Vector2i) -> bool: return p.y < q.y or (p.y == q.y and p.x < q.x))
	var now: Array = add
	_later_add = []
	_later_drop = []
	if GameChunkStream.effective() != GameChunkStream.Mode.OFF:
		now = add.filter(func(c: Vector2i) -> bool: return urgent(c, tx, tz))
		_later_add = add.filter(func(c: Vector2i) -> bool: return not urgent(c, tx, tz))
		_later_drop = drop
		drop = []
	if threaded():
		prefetch(seed_value, now.filter(func(c: Vector2i) -> bool: return c != here) + _later_add)   # (the heir's own block is made here meanwhile)
	if now.has(here):
		block_data(seed_value, here)
	for c in now:
		block_data(seed_value, c)   # (made, or waited for, before anything changes)
	if not drop.is_empty() or not now.is_empty():
		GameWorldGen.begin_places_change()
		for c in drop:
			_unload(c)
		for c in now:
			_load(seed_value, c)
		GameWorldGen.end_places_change()
	_raise_near(tx, tz)
	if threaded() and here != Vector2i.ZERO:
		var ring: Array = []
		for dz in range(-r - 1, r + 2):
			for dx in range(-r - 1, r + 2):
				if maxi(absi(dx), absi(dz)) == r + 1:
					ring.append(here + Vector2i(dx, dz))
		prefetch(seed_value, ring)


## Whether a block to load can change the land the stream works out round a tile, so it cannot wait a frame: its rectangle is within the
## stream's reach (and a chunk), plus the margin a place keeps from its block's edge, of the tile.
static func urgent(b: Vector2i, tx: int, tz: int) -> bool:
	var rect := block_rect(b)
	var dx := maxi(maxi(rect.position.x - tx, tx - (rect.end.x - 1)), 0)
	var dz := maxi(maxi(rect.position.y - tz, tz - (rect.end.y - 1)), 0)
	var near := int(setting("margin")) + (int(GameChunkStream.settings()["reach"]) + 1) * GameWorldGen.SURF_SIDE
	return maxi(dx, dz) <= near


## Whether blocks wait to be loaded or let go (`follow` spread them over the next frames).
static func waiting() -> bool:
	return not _later_add.is_empty() or not _later_drop.is_empty()


## Raises the towns round the heir whose plans the workers have finished (GameChunkStream, once a frame while the land streams): never
## waits, and nothing to do most frames.
static func pump_towns() -> void:
	if not _plan_jobs.is_empty() and not _unraised.is_empty():
		_raise_near(_at.x, _at.y)


## Whether the next `pump` has something to do without working a block out on this thread with threads on (a block to let go, or one made).
static func ready() -> bool:
	if not _later_drop.is_empty():
		return true
	if not _ahead.is_empty():
		_collect()
	for c in _later_add:
		var b: Vector2i = c
		if _blocks.has(GameWorldGen.tile_key(b.x, b.y)) or not threaded():
			return true
	return false


## One step of the blocks `follow` left for later (GameChunkStream calls it once a frame while the land streams, with no job on a worker):
## every block to let go, and the blocks to load whose places are made (at most one worked out here: without threads, one a frame). One
## change of the places.
static func pump() -> void:
	if not waiting():
		return
	if not _ahead.is_empty():
		_collect()
	var go: Array = []
	var made_here := false
	var rest: Array = []
	for c in _later_add:
		var b: Vector2i = c
		if _blocks.has(GameWorldGen.tile_key(b.x, b.y)):
			go.append(b)
		elif not made_here and not _ahead.has(GameWorldGen.tile_key(b.x, b.y)) and not threaded():
			block_data(_seed, b)
			made_here = true
			go.append(b)
		else:
			rest.append(b)
	if threaded() and not rest.is_empty():
		prefetch(_seed, rest)
	var drop := _later_drop
	_later_drop = []
	_later_add = rest
	if go.is_empty() and drop.is_empty():
		return
	GameWorldGen.begin_places_change()
	for c in drop:
		_unload(c)
	for c in go:
		if not _loaded.has(GameWorldGen.tile_key(c.x, c.y)):
			_load(_seed, c)
	GameWorldGen.end_places_change()
	_raise_near(_at.x, _at.y)


## Loads and lets go of every block `follow` left for later, now (a tool or test that wants the world settled).
static func settle() -> void:
	while waiting():
		for c in _later_add:
			block_data(_seed, c)
		pump()


static func _load(seed_value: int, b: Vector2i) -> void:
	var blk := block_data(seed_value, b)
	_loaded[GameWorldGen.tile_key(b.x, b.y)] = b
	var places: Array = blk["places"]
	if places.is_empty():
		return
	GameWorldGen.add_runtime_places(places + blk.get("farms", []), blk["roads"], false, block_rect(b).grow(8))
	for p in places:
		if str(p["type"]) == "wilds":
			_wild_count += 1
		elif str(p["type"]) == "town" and bool(p.get("planned", false)):
			_unraised[str(p["id"])] = p   # laid out and raised when its ground is needed (`_raise_near`)
		elif str(p["type"]) == "town":
			_raise_town(p, {})


static func _unload(b: Vector2i) -> void:
	var key := GameWorldGen.tile_key(b.x, b.y)
	if not _loaded.has(key):
		return
	_loaded.erase(key)
	var group := "%d,%d" % [b.x, b.y]
	var rect := block_rect(b)
	for p in GameWorldGen.runtime_places():
		if str(p.get("group", "")) == group:
			if str(p["type"]) == "wilds":
				_wild_count -= 1
			elif str(p["type"]) == "town":
				_unraised.erase(str(p["id"]))
				GameTown.remove_far(str(p["id"]))
				GameWalls.remove_far(str(p["id"]))
				GameSpaces.remove_far_town(str(p["id"]), p["services"])
	GameWorldGen.remove_runtime_roads(func(r): return rect.has_point(Vector2i(int(r[0]), int(r[1]))), rect.grow(8))
	GameWorldGen.remove_runtime_places(func(p): return str(p.get("group", p.get("farm_group", ""))) == group, rect.grow(8))


## Puts a far town's buildings and doors in place: with a `plan` (a game with town plans) its own layout, wall, gates and guards, else the
## service doors of its archetype at the archetype's offsets from the anchor.
static func _raise_town(p: Dictionary, plan: Dictionary) -> void:
	var arch := str(p["archetype"])
	if not plan.is_empty():
		var px := int(p["x"])
		var pz := int(p["z"])
		var built := GameTown.add_far_plan(str(p["id"]), px, pz, plan)
		var pdoors := {}
		for bd in built:
			if str(bd["kind"]) != "house":
				pdoors[str(bd["kind"])] = bd["door"]
		GameWalls.add_far(str(p["id"]), px, pz, plan, arch)
		GameSpaces.add_far_town(str(p["id"]), str(p["name"]), px, pz, int(p["radius"]), arch, pdoors)
		return
	var ax := int(GameWorldGen.anchor(arch)["x"])
	var az := int(GameWorldGen.anchor(arch)["z"])
	var x := int(p["x"])
	var z := int(p["z"])
	var doors := {}
	for sv in p["services"]:
		var sp := GameSpaces.space(GameSpaces.of_service(arch, str(sv)))
		if sp.is_empty():
			continue
		doors[str(sv)] = Vector2i(x + int(sp["door"]["x"]) - ax, z + int(sp["door"]["z"]) - az)
	GameTown.add_far(str(p["id"]), x, z, doors)
	GameSpaces.add_far_town(str(p["id"]), str(p["name"]), x, z, int(p["radius"]), arch, doors)


## The far blocks loaded now, and their places (tests).
static func loaded_blocks() -> Array:
	var out: Array = []
	for k in _loaded:
		out.append(_loaded[k])
	return out


static func loaded_places() -> Array:
	return GameWorldGen.runtime_places().filter(func(p): return p.has("group"))


# ---------------------------------------------------------------- what the rest of the game asks

## Whether a tile is on the ground of the far world's wilds (within `reach` of a wilds place), where landmarks may stand.
static func wilds_ground(x: int, z: int) -> bool:
	if _wild_count <= 0:
		return false
	var reach := float(kind_def("wilds")["reach"])
	for a in GameWorldGen.zones_near(float(x), float(z), reach):
		if a.has("group") and str(a["type"]) == "wilds" and Vector2(float(x) - float(a["x"]), float(z) - float(a["z"])).length() <= reach:
			return true
	return false


## The mouth a far dungeon gives the cave square that starts at (x0, z0) and is `n` tiles wide: {x, z} at the dungeon's middle, or {}.
static func dungeon_mouth_in(x0: int, z0: int, n: int) -> Dictionary:
	if _loaded.is_empty():
		return {}
	for a in GameWorldGen.zones_near(float(x0) + float(n) * 0.5, float(z0) + float(n) * 0.5, float(n)):
		if a.has("group") and str(a["type"]) == "dungeon":
			var x := int(a["x"])
			var z := int(a["z"])
			if x >= x0 and x < x0 + n and z >= z0 and z < z0 + n:
				return {"x": x, "z": z, "name": str(a["name"])}
	return {}


## The far place (loaded) whose ground holds a tile, or {}: a town within its radius, a dungeon within 4, the wilds within their reach.
static func place_at(x: int, z: int) -> Dictionary:
	for a in GameWorldGen.zones_near(float(x), float(z), 80.0):
		if not a.has("group"):
			continue
		var dist := Vector2(float(x) - float(a["x"]), float(z) - float(a["z"])).length()
		var reach := float(a["reach"]) if str(a["type"]) == "wilds" else float(a["radius"])
		if dist <= reach:
			return a
	return {}


## The person of a far shop (GamePeople's row for its layout) under a name of this town: a keyed first and last name, the same each time.
static func person_of(space_id: String, p: Dictionary) -> Dictionary:
	var nm: Dictionary = data()["names"]
	var h := absi(hash([_seed, "far_person", space_id]))
	var out := p.duplicate()
	out["name"] = "%s %s" % [_pick(nm["person_first"], float(h % 1009) / 1009.0), _pick(nm["person_last"], float((h / 1009) % 1013) / 1013.0)]
	return out


static func validate() -> Array:
	var bad: Array = []
	var d := data()
	for k in ["settings", "kinds", "archetypes", "core_services", "names", "text"]:
		if not d.has(k):
			return ["far_places.json: %s is missing" % k]
	var s: Dictionary = d["settings"]
	for k in ["block", "margin", "tries", "load_radius", "keep_radius", "block_keep", "land_min", "ring_min", "ring_samples", "link_reach", "link_step", "shop_keep", "plan_near", "plan_ahead", "plan_keep"]:
		if not s.has(k) or typeof(s[k]) not in [TYPE_INT, TYPE_FLOAT]:
			return ["far_places.json: settings.%s is missing or not a number" % k]
	var leg := float(GameWalkTrip.setting("line_tiles")) + float(GameTownPlan.setting("max_radius")) + float(GameWalls.setting("approach"))
	if float(s["plan_near"]) < leg or float(s["plan_ahead"]) < float(s["plan_near"]) or int(s["plan_keep"]) < 4:
		bad.append("far_places.json: settings.plan_near must reach a walk's straight leg past the widest town (%.0f tiles), plan_ahead at least that, plan_keep at least 4" % leg)
	if int(s["block"]) != GameWorldGen.home_size():
		bad.append("far_places.json: settings.block must be the home map's size (%d): a block holds what the home map holds" % GameWorldGen.home_size())
	if int(s["load_radius"]) < 1 or int(s["keep_radius"]) <= int(s["load_radius"]) or int(s["keep_radius"]) > 6:
		bad.append("far_places.json: settings.load_radius must be 1 or more and keep_radius above it, at most 6 (blocks)")
	if int(s["block_keep"]) < (2 * int(s["keep_radius"]) + 1) * (2 * int(s["keep_radius"]) + 1):
		bad.append("far_places.json: settings.block_keep must hold every kept block")
	if int(s["tries"]) < 1 or int(s["tries"]) > 200 or int(s["ring_samples"]) < 1 or int(s["ring_samples"]) > 64 or float(s["link_step"]) <= 0.0 or float(s["link_reach"]) <= 0.0:
		bad.append("far_places.json: settings.tries, ring_samples, link_step and link_reach are out of range")
	if float(s["shop_keep"]) < 0.0 or float(s["shop_keep"]) > 1.0:
		bad.append("far_places.json: settings.shop_keep must be 0 to 1")
	var home := home_counts()
	for kind in KINDS:
		var k: Variant = d["kinds"].get(kind)
		if typeof(k) != TYPE_DICTIONARY:
			bad.append("far_places.json: kinds.%s is missing" % kind)
			continue
		for f in ["min", "max", "radius", "ring", "gap"]:
			if not k.has(f) or typeof(k[f]) not in [TYPE_INT, TYPE_FLOAT]:
				bad.append("far_places.json: kinds.%s.%s is missing or not a number" % [kind, f])
		if not bad.is_empty():
			return bad
		if int(k["min"]) < 0 or int(k["max"]) < int(k["min"]):
			bad.append("far_places.json: kinds.%s needs 0 <= min <= max" % kind)
		elif float(int(k["min"]) + int(k["max"])) * 0.5 != float(home[kind]):
			bad.append("far_places.json: kinds.%s: min and max average %.1f, but the home map holds %d (a block holds what the home map holds)" % [kind, float(int(k["min"]) + int(k["max"])) * 0.5, int(home[kind])])
		var anchor_radius := int(GameWorldGen.setting("anchor_radius").get(kind, 0))
		if int(k["radius"]) != anchor_radius:
			bad.append("far_places.json: kinds.%s.radius must be the home map's (%d)" % [kind, anchor_radius])
		var reach := float(k["radius"]) * 2.0 + 14.0   # (the ground levelled and the water calmed)
		if kind == "wilds":
			reach = float(k.get("reach", 0)) + 30.0
		if reach >= float(s["margin"]):
			bad.append("far_places.json: kinds.%s reaches %.0f tiles from its middle, past settings.margin (%d): a place must keep to its block" % [kind, reach, int(s["margin"])])
		if int(s["margin"]) * 2 >= int(s["block"]):
			bad.append("far_places.json: settings.margin leaves no room in a block")
		for biome in k.get("avoid", []):
			if not GameWorldGen.data()["biomes"].has(str(biome)):
				bad.append("far_places.json: kinds.%s avoids the unknown biome '%s'" % [kind, biome])
	if d["kinds"]["wilds"].has("reach") == false:
		bad.append("far_places.json: kinds.wilds.reach is missing")
	var towns := {}
	for a in GameWorldGen.anchors():
		if str(a["type"]) == "town" and int(a["radius"]) > 0:
			towns[str(a["id"])] = true
	if (d["archetypes"].get("town", []) as Array).is_empty():
		bad.append("far_places.json: archetypes.town is empty")
	for t in d["archetypes"].get("town", []):
		if not towns.has(str(t)):
			bad.append("far_places.json: archetype '%s' is not an authored town" % t)
			continue
		var services: Array = GameWorld.place(str(t)).get("services", [])
		for sv in d["core_services"]:
			if str(sv) in services and GameSpaces.of_service(str(t), str(sv)) == "":
				bad.append("far_places.json: archetype '%s' has no door for its service '%s'" % [t, sv])
		for sv in services:
			if GameSpaces.of_service(str(t), str(sv)) == "":
				bad.append("far_places.json: archetype '%s' has no door for its service '%s'" % [t, sv])
	for k in ["town_first", "town_last", "dungeon_first", "dungeon_last", "wilds_first", "person_first", "person_last"]:
		if typeof(d["names"].get(k)) != TYPE_ARRAY or (d["names"][k] as Array).is_empty():
			bad.append("far_places.json: names.%s is missing or empty" % k)
	for biome in GameWorldGen.data()["biomes"]:
		if not (d["names"].get("wilds_last", {}) as Dictionary).has(biome) or (d["names"]["wilds_last"][biome] as Array).is_empty():
			bad.append("far_places.json: names.wilds_last has no names for the biome '%s'" % biome)
	var spread: Variant = s.get("name_spread", {})
	if typeof(spread) != TYPE_DICTIONARY:
		bad.append("far_places.json: settings.name_spread must be a table of kinds")
	elif bad.is_empty():
		for kind in KINDS:
			var n := int((spread as Dictionary).get(kind, 1))
			var pool := (d["names"][kind + "_first"] as Array).size() * (1 if kind == "wilds" else (d["names"]["town_last" if kind == "town" else "dungeon_last"] as Array).size())
			if n < 1 or n * n > pool:
				bad.append("far_places.json: settings.name_spread.%s must be 1 or more and leave every block some of the %d names" % [kind, pool])
	if not d["text"].has("arrived"):
		bad.append("far_places.json: text.arrived is missing")
	return bad
