## The far world's places coming and going while the land streams on worker threads (GameFarPlaces.follow, GameWorldGen's changes of the
## places, GameChunkStream): jumping far again and again with threads forced on never lets a worker read an index while it changes (that was a
## SCRIPT ERROR, "Out of bounds get index" in GameSpatial, and land worked out from half-changed places) and leaves the kept land exactly what a
## cold ask gives; a change lets go of the kept land only inside the footprints of the places and roads it adds or takes away, and the land
## outside them is truly the same; blocks far from the heir come in over the next frames and end the same as all at once; and the drawn
## chunks (the 2D view, the 2.5D view and its kept tiles) are drawn again where a block's places came after they were drawn. All of it on an
## old save's far land (far generation 0) and on a new game's (GameFarLand.CURRENT: broader continents, land bridges).
## Run: godot --headless --path . -s res://tests/test_game_far_stream.gd
extends SceneTree

const World3DView := preload("res://ui/play/world3d_view.gd")
const SEED := 5
const INSIDE := [Vector2i(3, 0), Vector2i(0, 0), Vector2i(-3, 0), Vector2i(0, 3), Vector2i(0, -3), Vector2i(3, 3), Vector2i(-3, -3), Vector2i(3, -3), Vector2i(-3, 3)]

var fails := 0
var checks := 0
var far_gen := 0   # (the far land generation the tests run on: each runs on 0 and on GameFarLand.CURRENT)


func ok(cond: bool, what: String) -> void:
	checks += 1
	if not cond:
		fails += 1
		print("FAIL: ", what)


func _init() -> void:
	_run.call_deferred()


## A new game on `far_gen`'s far land, put in force.
func _game() -> GameDynasty:
	var d := GameDynasty.new_game(SEED, "Tess", "warrior", "faetouched", "human")
	d.far_gen = far_gen
	GameWorldGen.sync(d)
	return d


func _run() -> void:
	GameData.load_all()
	for g in [0, GameFarLand.CURRENT]:
		far_gen = g
		for t in ["test_jumps_with_threads", "test_footprints", "test_follow_keeps_ground", "test_spread", "test_tile_view_redraws", "test_3d_view_redraws"]:
			var t0 := Time.get_ticks_msec()
			GameChunkStream.mode = GameChunkStream.Mode.AUTO
			GameChunkStream.reset()
			GameFarPlaces.reset()
			GameWorldGen.clear_runtime_places()
			GameWorldGen.clear_surface()
			_game()   # (puts the far generation in force)
			await call(t)
			print("  (%s, far generation %d: %.1f s)" % [t, g, float(Time.get_ticks_msec() - t0) / 1000.0])
	GameChunkStream.mode = GameChunkStream.Mode.THREADED
	GameChunkStream.reset()
	GameFarPlaces.wait_prefetch()
	GameFarPlaces.reset()
	GameChunkStream.mode = GameChunkStream.Mode.AUTO
	print("far stream tests: %d checks, %d failures" % [checks, fails])
	quit(1 if fails > 0 else 0)


## A far town of the seed (the first, searching blocks from (bx, bz)).
## The first town in the blocks at or after (bx, bz), rows of 40 blocks east: a new game's broader continents (far generation 1) leave the
## sea round home wide, so the first land of a seed can be ten blocks out.
## `with_roads`: only a town whose block has roads (so the ground beside it is in a road's footprint).
func _town(bx: int, bz: int, with_roads: bool = false) -> Dictionary:
	for i in 1600:
		var b := Vector2i(bx + i % 40, bz + i / 40)
		if with_roads and (GameFarPlaces.block_data(SEED, b)["roads"] as Array).is_empty():
			continue
		for p in GameFarPlaces.places_of(SEED, b):
			if str(p["type"]) == "town":
				return p
	return {}


## Every kept chunk within `reach` chunks of a tile is what a cold ask gives now: [kept, wrong].
func _kept_true(t: Vector2i, reach: int) -> Array:
	var kept := 0
	var wrong := 0
	for dz in range(-reach, reach + 1):
		for dx in range(-reach, reach + 1):
			var cx := (t.x >> 4) + dx
			var cz := (t.y >> 4) + dz
			if not GameWorldGen.has_surface_chunk(SEED, cx, cz):
				continue
			kept += 1
			var cold := GameWorldGen.surface_chunk_values(SEED, cx, cz)
			for i in 256:
				var at := Vector2i(cx * 16 + (i & 15), cz * 16 + (i >> 4))
				if GameWorldGen._surface(SEED, at.x, at.y) != cold[i]:
					wrong += 1
					break
	return [kept, wrong]


## Frames of the stream (threads: what finished comes in) until the workers and the far blocks are idle.
func _settle(t: Vector2i) -> void:
	for i in 600:
		GameChunkStream.follow(SEED, t.x, t.y)
		if GameChunkStream.pending() == 0 and not GameFarPlaces.waiting() and GameFarPlaces.prefetching() == 0:
			return
		OS.delay_msec(2)
	GameFarPlaces.settle()
	GameChunkStream.finish()


## Jumps far again and again with threads forced on, each jump made while the workers are busy with the land round the target (the jump's own
## block comes at once, the rest over the next frames), walking over a border now and then: no worker reads an index that is changing (the run
## prints no SCRIPT ERROR), and once settled every kept chunk round the heir is what a cold ask gives.
func test_jumps_with_threads() -> void:
	GameChunkStream.mode = GameChunkStream.Mode.THREADED
	var spots := [Vector2i(-3000, 2500), Vector2i(9000, -7000), Vector2i(-20000, 15000), Vector2i(30000, 30000), Vector2i(-41000, -2000),
		Vector2i(15000, 41000), Vector2i(-3100, 2600), Vector2i(700, 300), Vector2i(-650, -700), Vector2i(52000, -52000)]
	var bad := 0
	var kept := 0
	for round_i in 1:
		for s in spots:
			var t: Vector2i = s + Vector2i(round_i * 211, round_i * 97)
			for i in 3:
				GameChunkStream.follow(SEED, t.x, t.y)   # (jobs round the target on the workers...)
			GameFarPlaces.follow(SEED, t.x, t.y)        # (...while the places change)
			var b := GameFarPlaces.block_of(t.x, t.y)
			ok(t == Vector2i(700, 300) or t == Vector2i(911, 397) or GameFarPlaces.loaded_blocks().has(b), "the block the heir jumped into is loaded at once (%s)" % str(b))
			for i in 4:
				GameChunkStream.follow(SEED, t.x, t.y)
			var over := Vector2i((b.x + 1) * 640 + 3, t.y)   # over the border east, at once
			GameChunkStream.follow(SEED, over.x, over.y)
			GameFarPlaces.follow(SEED, over.x, over.y)
			_settle(over)
			var r := _kept_true(over, 3)
			kept += int(r[0])
			bad += int(r[1])
	ok(kept > 100, "the land round the heir was kept on the jumps (%d chunks)" % kept)
	ok(bad == 0, "and every kept chunk is the land as it is now (%d wrong)" % bad)
	GameChunkStream.reset()
	GameFarPlaces.wait_prefetch()


## Adding a block's places and roads changes the land only inside their footprints: the tiles just outside each footprint (a ring two tiles
## wide round it) are the same with and without the block, for a block beside the home map (whose moat blends over the nearest zone) and far ones.
func test_footprints() -> void:
	var cases: Array = []
	for i in 800:   # (rows of 20 blocks from (-6, 4): forty rows, as a new game's broader continents leave a wide sea round home)
		var b := Vector2i(-6 + i % 20, 4 + i / 20)
		var blk0 := GameFarPlaces.block_data(SEED, b)
		if not (blk0["places"] as Array).is_empty() and not (blk0["roads"] as Array).is_empty():
			cases.append([str(b), blk0, GameFarPlaces.block_rect(b).grow(8)])
		if cases.size() >= 3:
			break
	# the home map's moat, where the nearest zone of all blends: made-up places of every kind (the seed's home is ringed by sea)
	cases.append(["moat", {"places": [{"id": "rt:w", "type": "wilds", "x": 700.0, "z": 300.0, "radius": 0, "ground": 40.0},
		{"id": "rt:d", "type": "dungeon", "x": -120.0, "z": 500.0, "radius": 4, "ground": 40.0},
		{"id": "rt:t", "type": "town", "x": 320.0, "z": 760.0, "radius": 32, "ground": 40.0}],
		"roads": [[700.0, 300.0, 320.0, 760.0]]}, Rect2i(-300, -300, 1300, 1300)])
	ok(cases.size() == 4, "(blocks with places and roads found: %d)" % cases.size())
	for cs in cases:
		var b: String = cs[0]
		var blk: Dictionary = cs[1]
		var rects: Array = []
		for p in blk["places"]:
			rects.append_array(GameWorldGen.place_footprint(p))
		for r in blk["roads"]:
			rects.append(GameWorldGen.road_footprint(r))
		var ring: Array = []
		for rr in rects:
			var r: Rect2i = rr
			for k in [1, 2]:
				var g := r.grow(k)
				for x in range(g.position.x, g.end.x, 3):
					ring.append(Vector2i(x, g.position.y))
					ring.append(Vector2i(x, g.end.y - 1))
				for z in range(g.position.y, g.end.y, 3):
					ring.append(Vector2i(g.position.x, z))
					ring.append(Vector2i(g.end.x - 1, z))
		var outside: Array = ring.filter(func(t: Vector2i) -> bool:
			for q in rects:
				if (q as Rect2i).has_point(t):
					return false
			return true)
		var before: Array = outside.map(func(t: Vector2i) -> Array: return GameWorldGen._compute_surface(SEED, t.x, t.y))
		var inside_before := []   # (nine tiles round each place's middle: a place on ground already flat and dry may leave one tile as it was)
		for p in blk["places"]:
			for o in INSIDE:
				inside_before.append(GameWorldGen._compute_surface(SEED, int(p["x"]) + o.x, int(p["z"]) + o.y))
		GameWorldGen.add_runtime_places(blk["places"], blk["roads"], false, cs[2])
		var same := 0
		for i in outside.size():
			if GameWorldGen._compute_surface(SEED, outside[i].x, outside[i].y) == before[i]:
				same += 1
		ok(not outside.is_empty() and same == outside.size(), "block %s: the land just outside its footprints is the same with its places (%d of %d)" % [b, same, outside.size()])
		var changed := 0
		var k := 0
		for p in blk["places"]:
			for o in INSIDE:
				if GameWorldGen._compute_surface(SEED, int(p["x"]) + o.x, int(p["z"]) + o.y) != inside_before[k]:
					changed += 1
				k += 1
		ok(changed > 0 or b == "moat", "block %s: (and the places do change the land inside them: %d)" % [b, changed])
		GameWorldGen.clear_runtime_places()


## A jump lets go of the kept land only where the loaded places can change it: the chunks round the heir outside every footprint stay kept,
## and every kept one is the land as it is.
func test_follow_keeps_ground() -> void:
	var town := _town(-6, 4, true)
	var t := Vector2i(int(town["x"]) + 200, int(town["z"]))   # (beside a town, on the ground the town's block is)
	for dz in range(-6, 7):
		for dx in range(-6, 7):
			GameChunkStream.fill_now(SEED, (t.x >> 4) + dx, (t.y >> 4) + dz)
	var before := GameWorldGen.surface_chunks()
	GameFarPlaces.follow(SEED, t.x, t.y)   # (headless: every block at once)
	var after := GameWorldGen.surface_chunks()
	ok(after > 0 and after < before, "the chunks in the places' footprints went (%d of %d kept)" % [after, before])
	var rects: Array = []
	for p in GameWorldGen.runtime_places():   # (the towns' farms too)
		rects.append_array(GameWorldGen.place_footprint(p))
	for r in GameWorldGen.runtime_roads():
		rects.append(GameWorldGen.road_footprint(r))
	var lost_outside := 0
	for dz in range(-6, 7):
		for dx in range(-6, 7):
			var cr := Rect2i(((t.x >> 4) + dx) * 16, ((t.y >> 4) + dz) * 16, 16, 16)
			var hit := false
			for r in rects:
				hit = hit or (r as Rect2i).intersects(cr)
			if not hit and not GameWorldGen.has_surface_chunk(SEED, (t.x >> 4) + dx, (t.y >> 4) + dz):
				lost_outside += 1
	ok(lost_outside == 0, "no chunk outside every footprint was let go (%d were)" % lost_outside)
	var r2 := _kept_true(t, 6)
	ok(int(r2[1]) == 0, "and every kept chunk is the land with the places (%d wrong of %d)" % [r2[1], r2[0]])


## While the land streams (sync mode here) a border crossed brings its far blocks over the next frames, and the end is the same blocks and
## places as all at once (headless); the block the heir stands in comes at once.
func test_spread() -> void:
	var t := Vector2i(9000, -7000)
	GameFarPlaces.follow(SEED, t.x, t.y)
	var b := GameFarPlaces.block_of(t.x, t.y)
	var over := Vector2i((b.x + 1) * 640 + 2, t.y)
	GameFarPlaces.follow(SEED, over.x, over.y)
	var all_ids: Array = GameFarPlaces.loaded_places().map(func(p): return str(p["id"]))
	all_ids.sort()
	var all_blocks: Array = GameFarPlaces.loaded_blocks()
	all_blocks.sort()
	GameFarPlaces.reset()
	GameChunkStream.mode = GameChunkStream.Mode.SYNC
	GameFarPlaces.follow(SEED, t.x, t.y)
	ok(GameFarPlaces.loaded_blocks().has(b), "the heir's own block comes at once")
	ok(GameFarPlaces.waiting(), "the blocks beside it, far from the heir, wait for the next frames")
	for i in 40:
		GameChunkStream.follow(SEED, t.x, t.y)
	ok(not GameFarPlaces.waiting() and GameFarPlaces.loaded_blocks().size() == 9, "a few frames bring them in (%d)" % GameFarPlaces.loaded_blocks().size())
	GameFarPlaces.follow(SEED, over.x, over.y)
	ok(GameFarPlaces.waiting(), "a border crossed: the new ring, a block away, waits")
	var steps := 0
	while GameFarPlaces.waiting() and steps < 40:
		GameChunkStream.follow(SEED, over.x, over.y)
		steps += 1
	ok(steps >= 2, "one block a frame without threads (%d frames)" % steps)
	var ids: Array = GameFarPlaces.loaded_places().map(func(p): return str(p["id"]))
	ids.sort()
	var blocks: Array = GameFarPlaces.loaded_blocks()
	blocks.sort()
	ok(ids == all_ids and blocks == all_blocks, "and the end is what loading all at once gives (%d places)" % ids.size())
	GameChunkStream.mode = GameChunkStream.Mode.AUTO


## The 2D view: chunks drawn before a block's places came are drawn again where the places reach; the others are kept as they were.
func test_tile_view_redraws() -> void:
	var d := _game()   # (first: its far land is the one the town is looked for on)
	var town := _town(-6, 4)
	var t := Vector2i(int(town["x"]), int(town["z"]))
	var tv := TileView.new()
	tv.setup(d)
	root.add_child(tv)
	tv.show_view(Vector2(t) + Vector2(0.5, 0.5), Vector2(60, 40))
	var n := int(tv.settings()["chunk"])
	var at := TileView.chunk_of(t.x, t.y)
	var far_c := TileView.chunk_of(t.x + 55, t.y + 35)
	var before: TileMapLayer = tv.layers[at]
	var before_far: TileMapLayer = tv.layers[far_c]
	var was_kind := str(GameWorldGen.tile(d, t.x, t.y)["biome"]) + str(GameWorldGen.tile(d, t.x, t.y)["height"])
	GameFarPlaces.follow(SEED, t.x, t.y)   # (the places come after the ground was drawn)
	tv.show_view(Vector2(t) + Vector2(0.5, 0.5), Vector2(60, 40))
	ok(tv.layers.has(at) and tv.layers[at] != before, "the chunk under the town is drawn again once its places are in")
	var rects := GameWorldGen.land_changes_since(0)
	var reached := false
	for r in rects:
		reached = reached or Rect2i(far_c.x * n, far_c.y * n, n, n).grow(1).intersects(r)
	ok(reached or tv.layers[far_c] == before_far, "a chunk the change cannot reach is kept as drawn")
	ok(not was_kind.is_empty(), "(the ground was read before)")
	var rev := GameWorldGen.land_rev()
	tv.show_view(Vector2(t) + Vector2(0.5, 0.5), Vector2(60, 40))
	var kept: TileMapLayer = tv.layers[at]
	tv.show_view(Vector2(t) + Vector2(0.5, 0.5), Vector2(60, 40))
	ok(tv.layers[at] == kept and GameWorldGen.land_rev() == rev, "with no change, nothing is drawn again")
	# a change somewhere else entirely draws nothing here again
	GameWorldGen.add_runtime_places([{"id": "rt:x", "type": "wilds", "x": float(t.x + 5000), "z": float(t.y), "radius": 0}], [], false, Rect2i(t.x + 4900, t.y - 100, 200, 200))
	tv.show_view(Vector2(t) + Vector2(0.5, 0.5), Vector2(60, 40))
	ok(tv.layers[at] == kept, "a change of places far away leaves the drawn chunks alone")
	tv.queue_free()
	await process_frame


## The 2.5D view: a built chunk the places reach is built again at the next sync, and the tiles it keeps across views are read again.
func test_3d_view_redraws() -> void:
	var d := _game()
	var town := _town(-6, 4)
	var t := Vector2i(int(town["x"]), int(town["z"]))
	d.pending_event = {}
	var v: World3DView = World3DView.new()
	v.setup(d)
	root.add_child(v)
	v.sync(Vector2(t) + Vector2(0.5, 0.5), 16.0, Vector2(960, 540), 0.0, GameDay.look(d))
	v.finish()
	var c := World3DView.chunk_of(t.x, t.y)
	ok(v.chunks.has(c), "the chunk under the town is built")
	var before: Node3D = v.chunks[c]
	var key := "%d|%d|%d" % [SEED, c.x, c.y]
	var tiles_before: Dictionary = World3DView._tiles.get(key, {})
	GameFarPlaces.follow(SEED, t.x, t.y)
	v.sync(Vector2(t) + Vector2(0.5, 0.5), 16.0, Vector2(960, 540), 0.0, GameDay.look(d))
	v.finish()
	ok(v.chunks.has(c) and v.chunks[c] != before, "it is built again once the town's places are in")
	ok(not tiles_before.is_empty() and not is_same(World3DView._tiles.get(key, {}), tiles_before), "and its kept tiles were read again")
	var n := int(World3DView.setting("chunk"))
	var cn := World3DView.chunk_of(t.x, t.y)
	var h_now: int = (World3DView._tiles[key]["height"] as PackedInt32Array)[(t.y - cn.y * n + 1) * (n + 2) + (t.x - cn.x * n + 1)]
	ok(h_now == GameWorldGen.height_at(SEED, t.x, t.y), "the rebuilt chunk has the town's levelled ground (%d)" % h_now)
	v.queue_free()
	await process_frame
