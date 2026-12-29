## Drawing new land quicker (GameLandBlock, the whole-chunk fills, the views' row by row reading): what a block of tiles answers is bit for
## bit what a plain scan or the plain noise gives, ties and all, and again after the places change, another seed asks or another dynasty is
## loaded; a chunk worked out with a block is the land worked out tile by tile without one; the landmarks' glyphs by block are those of the
## footprints; both views draw a chunk read a few rows a frame exactly as one drawn at once, and as each tile alone would be drawn; the
## screen never shows a hole; what is kept is bounded; and the work is less, counted (lattice points, places looked at, rows a frame), never
## timed. Run: godot --headless --path . -s res://tests/test_game_land_block.gd
extends SceneTree

const World3DView := preload("res://ui/play/world3d_view.gd")

const SEEDS := [7, 1234]
const GENS := [[2, 99], [1, 1], [0, 0]]
# Chunks of the home map (a town, the coast, the wild), the moat, and the far land near and far.
const CHUNKS := [[12, 12], [0, 3], [25, 9], [31, 30], [-1, 20], [40, 12], [130, 240], [-900, 410], [2500, -1800]]

var checks := 0
var fails := 0


func ok(cond: bool, what: String) -> void:
	checks += 1
	if not cond:
		fails += 1
		print("FAIL: ", what)


func _init() -> void:
	_run.call_deferred()


func _game(sd: int, gens: Array = [2, 99]) -> GameDynasty:
	var d := GameDynasty.new_game(sd, "Tess", "warrior", "faetouched", "human")
	d.world_gen = int(gens[0])
	d.far_gen = mini(int(gens[1]), GameFarLand.CURRENT)
	if d.world_gen == 0:
		d.town_gen = 0
		d.delve_gen = 0
	GameWorldGen.sync(d)
	return d


func _run() -> void:
	GameData.load_all()
	test_noise()
	test_lists()
	test_surface()
	test_other_world()
	test_glyphs()
	test_roads()
	test_whole_chunks()
	test_flat_view()
	test_flat_frames()
	test_3d_view()
	test_3d_faces()
	test_counted_work()
	print("land block tests: %d checks, %d failures" % [checks, fails])
	quit(1 if fails > 0 else 0)


# ---------------------------------------------------------------- the plain ways, as they were before the blocks

func _plain_noise(sd: int, tag: int, x: float, z: float) -> float:
	var ix := int(floor(x))
	var iz := int(floor(z))
	var fx := x - float(ix)
	var fz := z - float(iz)
	var sx := fx * fx * (3.0 - 2.0 * fx)
	var sz := fz * fz * (3.0 - 2.0 * fz)
	var a := lerpf(GameWorldGen._lat(sd, tag, ix, iz), GameWorldGen._lat(sd, tag, ix + 1, iz), sx)
	var b := lerpf(GameWorldGen._lat(sd, tag, ix, iz + 1), GameWorldGen._lat(sd, tag, ix + 1, iz + 1), sx)
	return lerpf(a, b, sz)


func _plain_fbm(sd: int, tag: int, x: float, z: float, scale: float, octaves: int) -> float:
	var total := 0.0
	var norm := 0.0
	var amp := 1.0
	var freq := 1.0 / scale
	for i in octaves:
		total += amp * _plain_noise(sd, tag + i * 7, x * freq, z * freq)
		norm += amp
		amp *= 0.5
		freq *= 2.0
	return total / norm


## A chunk's tiles one by one on another thread, where GameWorldGen keeps no block: every ask scans the lists and the noise as it always did.
func _plain_surface(sd: int, cx: int, cz: int) -> Array:
	GameWorldGen.prepare_threads()
	var out: Array = []
	out.resize(256)
	var job := func() -> void:
		var memo := {}
		for i in 256:
			out[i] = GameWorldGen._compute_surface(sd, cx * 16 + i % 16, cz * 16 + i / 16, memo)
	var id := WorkerThreadPool.add_task(job)
	WorkerThreadPool.wait_for_task_completion(id)
	return out


func test_noise() -> void:
	var same := true
	for c in CHUNKS:
		var b := GameLandBlock.new(c[0], c[1])
		for i in 256:
			var x: int = c[0] * 16 + i % 16
			var z: int = c[1] * 16 + i / 16
			same = same and b.fbm(7, 11, x, z, 90.0, 2) == _plain_fbm(7, 11, float(x), float(z), 90.0, 2)
			same = same and b.fbm(7, 21, x, z, 5.5, 4) == _plain_fbm(7, 21, float(x), float(z), 5.5, 4)
			same = same and b.fbm(7, 51, x, z, 0.7, 1) == _plain_fbm(7, 51, float(x), float(z), 0.7, 1)   # (lattice points skipped between tiles)
			same = same and b.noise(7, 31, x, z, 13.0) == _plain_noise(7, 31, float(x) / 13.0, float(z) / 13.0)
			same = same and GameWorldGen._noise(7, 31, float(x) * 0.31, float(z) * 0.31) == _plain_noise(7, 31, float(x) * 0.31, float(z) * 0.31)
	ok(same, "a block's noise is the plain noise, bit for bit")
	var b := GameLandBlock.new(3, 4)
	var first := b.fbm(7, 11, 50, 70, 90.0, 2)
	ok(b.fbm(8, 11, 50, 70, 90.0, 2) == _plain_fbm(8, 11, 50.0, 70.0, 90.0, 2), "another seed asked of the same block gets its own noise")
	ok(b.fbm(7, 11, 50, 70, 90.0, 2) == first, "and the first seed its own again")


func test_lists() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var idx := GameSpatial.new(64.0)
	var lines := GameSpatialLines.new(64.0)
	var all: Array = []
	var segs: Array = []
	var same := true
	for grow in 4:   # the lists grow under the same blocks
		for i in 40:
			var p := {"x": float(rng.randi_range(-200, 200)), "z": float(rng.randi_range(-200, 200)), "radius": rng.randi_range(0, 12)}   # (whole tiles: plenty of ties)
			all.append(p)
			idx.add(p["x"], p["z"], p, float(p["radius"]))
		for i in 5:
			var s := [float(rng.randi_range(-200, 200)), float(rng.randi_range(-200, 200)), float(rng.randi_range(-200, 200)), float(rng.randi_range(-200, 200))]
			segs.append(s)
			lines.add(s[0], s[1], s[2], s[3])
		for c in [[0, 0], [-3, 5], [9, -9], [30, 2]]:
			var b := GameLandBlock.new(c[0], c[1])
			for turn in 2:
				for i in range(0, 256, 3):
					var x := float(c[0] * 16 + i % 16)
					var z := float(c[1] * 16 + i / 16)
					var best := -1
					var best_d := INF
					var zones: Array = []
					var road := GameSpatialLines.NONE
					for j in all.size():
						var dist := Vector2(x - float(all[j]["x"]), z - float(all[j]["z"])).length()
						if dist < best_d:
							best_d = dist
							best = j
						if dist - float(all[j]["radius"]) <= 20.0:
							zones.append(all[j])
					for s in segs:
						road = minf(road, GameSpatialLines.distance_to(s, Vector2(x, z)))
					var got := b.nearest(idx, x, z)
					same = same and int(got["i"]) == best and float(got["dist"]) == best_d
					same = same and b.zones_near(idx, x, z, 20.0) == zones
					same = same and b.road_distance(lines, x, z) == road and b.road_least(lines) <= road
				if turn == 0:   # one more of each while the block is kept
					var p := {"x": float(c[0] * 16 + 5), "z": float(c[1] * 16 + 6), "radius": 3}
					all.append(p)
					idx.add(p["x"], p["z"], p, 3.0)
					segs.append([p["x"], p["z"], p["x"] + 30.0, p["z"]])
					lines.add(p["x"], p["z"], p["x"] + 30.0, p["z"])
	ok(same, "a block's nearest place, zones and road are those of a scan of the whole list, the earlier of two as near, as the lists grow")
	var none := GameLandBlock.new(0, 0)
	ok(none.nearest(GameSpatial.new(64.0), 1.0, 1.0).is_empty() and none.road_distance(GameSpatialLines.new(64.0), 1.0, 1.0) >= GameSpatialLines.NONE, "of empty lists, nothing")


func test_surface() -> void:
	for sd in SEEDS:
		for g in GENS:
			_game(sd, g)
			var bad := 0
			for c in CHUNKS:
				if GameWorldGen.surface_chunk_values(sd, c[0], c[1]) != _plain_surface(sd, c[0], c[1]):
					bad += 1
			ok(bad == 0, "seed %d, land %s: every chunk is the land worked out tile by tile (%d differ)" % [sd, g, bad])
	# Runtime places and roads come and go: the kept blocks follow.
	var d := _game(7)
	var before := GameWorldGen.surface_chunk_values(7, 130, 240)
	for i in 4:
		GameWorldGen.zones_near(130.0 * 16 + i, 240.0 * 16, 8.0)   # (the main thread keeps a block here now)
	GameWorldGen.add_runtime_places([{"id": "tb:1", "type": "wilds", "biome": "swamp", "x": 2085.0, "z": 3846.0, "radius": 6}], [[2060.0, 3830.0, 2110.0, 3860.0]], true)
	ok(GameWorldGen.zones_near(2085.0, 3846.0, 8.0).any(func(a: Dictionary) -> bool: return str(a["id"]) == "tb:1"), "a place that comes is seen by the block kept there")
	ok(GameWorldGen.road_within(2085.0, 3845.0, 1.0) and GameWorldGen.road_distance(2085.0, 3845.0) == GameWorldGen._road_index().nearest_distance(2085.0, 3845.0), "and a road")
	ok(GameWorldGen.surface_chunk_values(7, 130, 240) == _plain_surface(7, 130, 240), "and the land with it is the plain one")
	GameWorldGen.remove_runtime_places(func(a: Dictionary) -> bool: return str(a["id"]) == "tb:1")
	GameWorldGen.remove_runtime_roads(func(r: Array) -> bool: return float(r[0]) == 2060.0)
	ok(GameWorldGen.surface_chunk_values(7, 130, 240) == before, "gone again, the land is as before")
	ok(d.seed_value == 7, "(the dynasty is untouched)")


## Another dynasty: nothing kept for the first is answered to the second.
func test_other_world() -> void:
	var one := _game(7)
	var ask := func(d: GameDynasty) -> Array:
		var out: Array = []
		for i in 256:
			var x := 200 + i % 16
			var z := 200 + i / 16
			out.append([GameWorldGen.tile(d, x, z), GameRelief.drawn(d.seed_value, x, z, GameWorldGen.tile(d, x, z)), GameWildsSites.glyph_at(d, x, z), GameRoads.trail_at(d, x, z)])
		return out
	var a: Array = ask.call(one)
	ok(not GameWorldGen._blocks.is_empty(), "the main thread keeps blocks")
	var two := _game(1234)
	ok(GameWorldGen._blocks.is_empty() and GameWorldGen._blk == null, "another dynasty's world lets them all go")
	var b: Array = ask.call(two)
	ok(a != b, "its land is another")
	ok(ask.call(_game(7)) == a and ask.call(_game(1234)) == b, "and each has its own again, whichever was loaded before")
	# Bounded: many blocks asked, never more kept than BLOCK_KEEP; the glyphs' too.
	var most := 0
	for i in GameWorldGen.BLOCK_KEEP + 60:
		for j in 3:
			GameWorldGen.road_distance(float(i * 16 + j), 5000.0)
		most = maxi(most, GameWorldGen._blocks.size())
	ok(most == GameWorldGen.BLOCK_KEEP, "at most %d blocks are kept (%d)" % [GameWorldGen.BLOCK_KEEP, most])
	most = 0
	for i in GameWildsSites.GLYPH_KEEP + 20:
		GameWildsSites.glyph_at(two, 20000 + i * 16, 5000)
		most = maxi(most, GameWildsSites._glyphs.size())
	ok(most == GameWildsSites.GLYPH_KEEP, "and at most %d blocks of glyphs (%d)" % [GameWildsSites.GLYPH_KEEP, most])
	GameWildsSites.clear_cells()
	ok(GameWildsSites._glyphs.is_empty() and not GameWildsSites._glyphs_any, "which go with the landmarks' cells")


func test_glyphs() -> void:
	var total := 0
	for sd in SEEDS:
		var d := _game(sd)
		var bad := 0
		var some := 0
		GameWildsSites.glyph_at(d, 0, 0)
		for c in [[12, 12], [20, 25], [3, 30], [28, 6]]:
			for i in range(-40, 296):   # (over the block's edges too)
				var x: int = c[0] * 16 + posmod(i, 16) + (16 if i > 256 else 0)
				var z: int = c[1] * 16 + floori(i / 16.0)
				var want := str(GameWildsSites._foot.get(GameWorldGen.tile_key(x, z), ""))
				var at := GameWildsSites._cell_of(x, z)
				for cz in range(at.y - 1, at.y + 2):
					for cx in range(at.x - 1, at.x + 2):
						for lm in GameWildsSites._cell(d, cx, cz):
							for f in GameWildsSites._footprint(str(lm["kind"]), int(lm["x"]), int(lm["z"])):
								if want == "" and int(f[0]) == x and int(f[1]) == z:
									want = str(f[2])
				some += 1 if want != "" else 0
				if want == "":   # (or a legend's lair, where no landmark is)
					want = str(GameWorldLegends.glyphs_in(d, Rect2i(x, z, 1, 1)).get(GameWorldGen.tile_key(x, z), ""))
				bad += 1 if GameWildsSites.glyph_at(d, x, z) != want else 0
		total += some
		ok(bad == 0, "seed %d: a landmark's glyph is on the tiles of its footprint (%d of them), a lair's on its ring, and no other (%d differ)" % [sd, some, bad])
	ok(total > 10, "(there were landmarks to look at: %d tiles)" % total)


func test_roads() -> void:
	var d := _game(7)
	var reach := GameRoads.setting("half_width") + GameRoads.setting("wobble") * 0.5
	var bad := 0
	var on := 0
	var a := GameWorldGen.anchor("hearthmere")
	for i in 60 * 60:
		var x := int(a["x"]) - 10 + i % 60
		var z := int(a["z"]) - 10 + i / 60
		var p := Vector2(float(x), float(z))
		var limit := GameRoads.setting("half_width") + (GameWorldGen._lat(0, 91, x, z) - 0.5) * GameRoads.setting("wobble")
		var want := false
		for l in GameRoads.links():
			if GameRoads._line_distance(l, p) <= minf(limit, reach):
				want = true
		on += 1 if want else 0
		bad += 1 if GameRoads.lane(x, z) != want else 0
	ok(bad == 0 and on > 20, "a tile is on a road when a link of the map runs over it (%d are, %d differ)" % [on, bad])
	ok(d.world_gen == 2, "(on the laid out map)")


## The stream works a chunk out whole though a tile of it was asked before.
func test_whole_chunks() -> void:
	_game(7)
	GameWorldGen.clear_surface()
	GameWorldGen._surface(7, 325, 330)
	ok(GameWorldGen.has_surface_chunk(7, 20, 20) and not GameWorldGen.has_whole_chunk(7, 20, 20), "one tile asked: the chunk is there, not whole")
	ok(GameChunkStream.fill_now(7, 20, 20) and GameWorldGen.has_whole_chunk(7, 20, 20), "so it is still filled whole")
	ok(not GameChunkStream.fill_now(7, 20, 20), "once")
	GameWorldGen.clear_surface()
	for i in 256:
		GameWorldGen._surface(7, 320 + i % 16, 320 + i / 16)
	ok(GameWorldGen.has_whole_chunk(7, 20, 20) and not GameWorldGen.has_whole_chunk(8, 20, 20), "tile by tile it is whole at the last one, for its seed")
	GameChunkStream.mode = GameChunkStream.Mode.THREADED
	GameWorldGen.clear_surface()
	GameWorldGen._surface(7, 325, 330)
	ok(GameChunkStream.request(7, 20, 20), "a worker is asked for a chunk with one tile in it")
	GameChunkStream.follow(7, 326, 330)
	ok(GameChunkStream.coming(7, 20, 20) or GameWorldGen.has_whole_chunk(7, 20, 20), "it is on its way")
	ok(GameChunkStream.coming(7, 23, 20) and not GameChunkStream.coming(7, 60, 20), "as is all the land round the heir, and none beyond it")
	for i in 400:
		GameChunkStream.follow(7, 326, 330)
		GameChunkStream.finish()
	ok(not GameChunkStream.coming(7, 20, 20) and not GameChunkStream.coming(7, 23, 20) and GameWorldGen.has_whole_chunk(7, 23, 20), "and once it came it is waited for no more")
	GameChunkStream.reset()
	GameChunkStream.mode = GameChunkStream.Mode.AUTO


# ---------------------------------------------------------------- the view from above

func _cells(l: TileMapLayer) -> Array:
	var out: Array = []
	if l == null:
		return out
	var used := l.get_used_cells()
	used.sort()
	for c in used:
		out.append([c, l.get_cell_source_id(c), l.get_cell_atlas_coords(c), l.get_cell_alternative_tile(c)])
	return out


func _drawn(tv: TileView, c: Vector2i) -> Array:
	var out: Array = []
	for g in [tv.layers, tv.decor, tv.things, tv.edges, tv.shadows, tv.roofs]:
		out.append(_cells(g.get(c)))
	out.append(str(tv.glows.get(c)))
	return out


func _flat(d: GameDynasty) -> TileView:
	var tv := TileView.new()
	tv.setup(d)
	root.add_child(tv)
	return tv


func _spots(d: GameDynasty) -> Array:
	var a := GameWorldGen.anchor("hearthmere")
	return [TileView.chunk_of(int(a["x"]), int(a["z"])), TileView.chunk_of(int(a["x"]) + 16, int(a["z"])), Vector2i(20, 25), Vector2i(0, 3), Vector2i(130, 240)] if d.world_gen > 0 else [Vector2i(20, 25), Vector2i(6, 6)]


func test_flat_view() -> void:
	for sd in SEEDS:
		for g in [[2, 99], [0, 0]]:
			var d := _game(sd, g)
			var tv := _flat(d)
			var bad := 0
			var tiles := 0
			for c in _spots(d):
				GameWorldGen.clear_surface()
				tv._fill(c)
				var at_once := _drawn(tv, c)
				tv._drop(c)
				GameWorldGen.clear_surface()
				var calls := 1
				while not tv._read_rows(c, 0):   # (the time is always up: a row a call)
					calls += 1
				ok(calls == 17, "a chunk is read a row at a time, its ring last (%d calls)" % calls)
				tv._fill(c)
				ok(_drawn(tv, c) == at_once, "seed %d, land %s, chunk %s: read over many frames it is drawn as at once" % [sd, g, c])
				ok(not tv._reads.has(c), "and what was read is let go")
				# each tile as `refresh_cell` would draw it alone
				for i in 256:
					var x: int = c.x * 16 + i % 16
					var z: int = c.y * 16 + i / 16
					var here := Vector2i(i % 16, i / 16)
					var tile := GameWorldGen.tile(d, x, z)
					var layer: TileMapLayer = tv.layers[c]
					var was := [layer.get_cell_atlas_coords(here), layer.get_cell_alternative_tile(here)]
					tv._set_ground(layer, here, TileView.kind_for(GameRelief.drawn(sd, x, z, tile), ""), x, z, tv._alt_at(x, z, "", bool(tile["water"])))
					var same: bool = was == [layer.get_cell_atlas_coords(here), layer.get_cell_alternative_tile(here)]
					for pair in [[tv.decor, tv._decor_from(tile, "", x, z)], [tv.things, tv._thing_from(tile, "", x, z)]]:
						var l: TileMapLayer = pair[0].get(c)
						var col := -1 if l == null else l.get_cell_atlas_coords(here).x
						same = same and col == (-1 if str(pair[1]) == "" else tv._all_kinds().find(str(pair[1])))
					bad += 0 if same else 1
					tiles += 1
				tv._drop(c)
			ok(bad == 0, "seed %d, land %s: every tile as it is drawn alone (%d of %d differ)" % [sd, g, bad, tiles])
			tv.queue_free()


## The screen's view on a walk: what is on the screen is always there, the margin comes in a few rows a frame, and no more is kept than it needs.
func test_flat_frames() -> void:
	var d := _game(7)
	var half := Vector2(20, 11)
	var tv := _flat(d)
	tv.staged = true
	tv.fill_budget = int(TileView.settings()["fills_per_frame"])
	var was: float = TileView.settings()["fill_ms"]
	TileView.settings()["fill_ms"] = 0.0001   # (a frame's time is up at once: the least a frame may do, whatever the machine)
	var at := Vector2(330, 330)
	tv.show_view(at, half)
	var on: Array = TileView.wanted(at, half, 0)
	ok(on.all(func(c: Vector2i) -> bool: return tv.layers.has(c)) and tv.waiting > 0, "the first view has all the screen shows, and leaves the margin")
	var calls := 0
	while tv.waiting > 0 and calls < 2000:
		tv.show_view(at, half)
		calls += 1
	ok(tv.waiting == 0, "which is there after a while (%d frames of the least work)" % calls)
	var most := 0
	var holes := 0
	var kept := 0
	var fills := 0
	for i in 1500:
		at += Vector2(0.04, 0.02)   # (slow enough that one row a frame, the very least, keeps ahead of it)
		var before := tv.rows_read
		var have := tv.layers.size()
		tv.show_view(at, half)
		most = maxi(most, tv.rows_read - before)
		kept = maxi(kept, tv._reads.size())
		fills = maxi(fills, tv.layers.size() - have)
		for c in TileView.wanted(at, half, 0):
			holes += 0 if tv.layers.has(c) else 1
	ok(TileView.tiles_beyond(Vector2i(3, 0), Vector2(20, 8), Vector2(10, 5)) == 18.0 and TileView.tiles_beyond(Vector2i(0, -1), Vector2(20, 8), Vector2(10, 5)) == 3.0 \
			and TileView.tiles_beyond(Vector2i(1, 0), Vector2(20, 8), Vector2(10, 5)) == 0.0, "how far beyond the screen a chunk lies")
	ok(holes == 0, "on a walk the screen never shows a chunk that is not there")
	ok(most == 1, "and a frame reads one row of tiles when its time is up at once: no chunk is ever worked out whole (most %d)" % most)
	ok(kept <= 3 and fills <= 1, "no more than a few chunks are part read (%d kept, %d filled a frame)" % [kept, fills])
	# zoomed right out the margin is dozens of chunks: it is there in good time however slow the machine, a share of it a frame
	var wide := Vector2(80, 44)
	tv.show_view(at, wide)
	var margin := tv.waiting
	calls = 0
	most = 0
	while tv.waiting > 0 and calls < 2000:
		var before := tv.rows_read
		tv.show_view(at, wide)
		most = maxi(most, tv.rows_read - before)
		calls += 1
	ok(margin > 20 and tv.waiting == 0 and calls <= 2 * TileView.MARGIN_FRAMES, "a wide margin of %d chunks is there in %d frames of the least work" % [margin, calls])
	ok(most <= margin * 18 / TileView.MARGIN_FRAMES + 1, "and no frame reads more than its share of it (%d rows)" % most)
	TileView.settings()["fill_ms"] = was
	for i in 400:
		tv.show_view(at, half)
	ok(tv.waiting == 0 and tv._reads.is_empty(), "standing still the margin comes whole, and nothing read is left over")
	var all := _flat(d)
	all.show_view(at, half)
	var same := all.layers.size() == tv.layers.size()
	for c in all.layers:
		same = same and _drawn(all, c) == _drawn(tv, c)
	ok(same, "and it is the view drawn at once")
	at += Vector2(900, 100)
	tv.show_view(at, half, true)
	ok(TileView.wanted(at, half, 0).all(func(c: Vector2i) -> bool: return tv.layers.has(c)), "set down far away, the screen is whole at once")
	tv._read_rows(Vector2i(5, 5), 0)
	tv.setup(_game(1234))
	ok(tv._reads.is_empty(), "another dynasty: what was read is let go")
	tv.queue_free()
	all.queue_free()


# ---------------------------------------------------------------- the 2.5D view

func _box(d: GameDynasty) -> World3DView:
	var v := World3DView.new()
	v.setup(d)
	root.add_child(v)
	return v


## A chunk's meshes as one number.
func _arrays(m: Dictionary) -> int:
	var h := 0
	for k in ["ground", "water", "nodes", "trees", "decor"]:
		var mesh: ArrayMesh = m.get(k)
		h = hash([h, k, mesh != null])
		if mesh != null:
			for i in mesh.get_surface_count():
				h = hash([h, var_to_bytes(mesh.surface_get_arrays(i))])
	return hash([h, str(m["faces"]), str(m["solids"]), str(m["glows"])])


func test_3d_view() -> void:
	for sd in SEEDS:
		var d := _game(sd)
		var v := _box(d)
		var w := int(World3DView.setting("chunk")) + 2
		for c in _spots(d):
			World3DView.forget_tiles()
			GameWorldGen.clear_surface()
			var at_once := _arrays(v.chunk_meshes(c))
			World3DView.forget_tiles()
			GameWorldGen.clear_surface()
			var calls := 1
			while not v.chunk_tiles(c, 0):
				calls += 1
			ok(calls >= w + w - 2 and calls <= w + w - 1, "a chunk's columns, then what stands on them, are read a row a call (%d)" % calls)
			ok(_arrays(v.chunk_meshes(c)) == at_once, "seed %d, chunk %s: read over many frames it is built as at once" % [sd, c])
			var t: Dictionary = v._tiles_of(c)
			var bad := 0
			for i in w * w:
				var x: int = c.x * 16 + i % w - 1
				var z: int = c.y * 16 + i / w - 1
				var col := World3DView.column(sd, x, z)
				var same := is_equal_approx(t["top"][i], col["top"])
				if i % w > 0 and i % w < w - 1 and i / w > 0 and i / w < w - 1:
					var j: int = (i / w - 1) * (w - 2) + i % w - 1
					same = same and t["kind"][j] == col["kind"] and (int(t["wet"][j]) > 0) == bool(col["wet"]) and is_equal_approx(t["wy"][j], col["water_y"]) \
							and is_equal_approx(t["surf"][j], col["surface"])
					same = same and is_equal_approx(t["lv"][j], GameRelief.light(0 if GameWorldGen.is_open_sea(x, z) else GameRelief.step_at(d, x, z)))
				bad += 0 if same else 1
			ok(bad == 0, "and each column is what `column` says of it (%d differ)" % bad)
		v.queue_free()


## The ground's faces are laid as `_tquad` and `_quad` lay a face with the same corners.
func test_3d_faces() -> void:
	var d := _game(7)
	var v := _box(d)
	var white: Vector2 = (World3DView.Art.ground_atlas(int(World3DView.setting("decor")["texture_px"]))["white"] as Rect2).get_center()
	var seen := {}
	var bad := 0
	for c in _spots(d):
		var m := v.chunk_meshes(c)
		var a: Array = (m["ground"] as ArrayMesh).surface_get_arrays(0)
		var vs: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var ns: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
		var us: PackedVector2Array = a[Mesh.ARRAY_TEX_UV]
		ok(vs.size() == 6 * (int(m["faces"]["top"]) + int(m["faces"]["side"])), "two triangles a face")
		for f in range(0, vs.size(), 6):
			var n := ns[f].round()   # (the mesh keeps a normal packed)
			seen[n] = true
			for tri in [f, f + 3]:   # clockwise from in front, as Godot takes a front face
				if (vs[tri + 1] - vs[tri]).cross(vs[tri + 2] - vs[tri]).normalized().dot(n) > -0.99:
					bad += 1
			for i in 6:
				bad += 1 if ns[f + i] != ns[f] else 0
				if n != Vector3.UP:
					bad += 1 if not us[f + i].is_equal_approx(white) else 0
			var flat := AABB(vs[f], Vector3.ZERO)
			for i in 6:
				flat = flat.expand(vs[f + i])
			bad += 1 if absf(flat.size.dot(n.abs())) > 0.0001 else 0   # (all in its own plane)
			if n == Vector3.UP:   # the texture's top left on the north-west corner, its bottom right on the south-east one
				for i in 6:
					for j in 6:
						if vs[f + i].x < vs[f + j].x and us[f + i].x > us[f + j].x or vs[f + i].z < vs[f + j].z and us[f + i].y > us[f + j].y:
							bad += 1
	ok(bad == 0, "every face of the ground faces out, flat, with its texture the right way round (%d wrong)" % bad)
	ok(seen.size() >= 4 and seen.has(Vector3.UP), "tops and the sides the camera can see were among them (%d ways)" % seen.size())
	v.queue_free()


# ---------------------------------------------------------------- the work, counted

func test_counted_work() -> void:
	var b := GameLandBlock.new(20, 25)
	for i in 256:
		b.fbm(7, 21, 320 + i % 16, 400 + i / 16, 24.0, 4)
	ok(b.lattice <= 300, "a field of four octaves asks %d lattice points for a block, not the %d of 256 tiles one by one" % [b.lattice, 256 * 4 * 4])
	_game(7)
	b = GameLandBlock.new(20, 25)
	var before := b.looked
	for i in 256:
		GameWorldGen._compute_surface(7, 320 + i % 16, 400 + i / 16, {}, b)
	ok(b.looked - before <= 256 * 30, "and a tile of the home map is measured against %.1f places and roads" % (float(b.looked - before) / 256.0))
	ok(b.lattice <= 300, "with %d lattice points for the whole chunk" % b.lattice)
