## The far land of a new game (GameFarLand far generation 1, settings.far_gens[0]): broader continents than an old save's, and land bridges
## and straits between near continents. Fewer, larger landmasses than generation 0 on several seeds; crossings found in the world on every
## seed tried, bridges walked end to end by a walker (GamePath), straits left as sea, none near the home map's sea or the rim; the land
## the same in any chunk order, on a worker or not, with a memo or without; an old save's land untouched (no crossing, the old field); and
## far_gen saved, loaded and left out of the replay fingerprint as the other generations are.
## Run: godot --headless --path . -s res://tests/test_game_continents.gd
extends SceneTree

const SEEDS := [5, 77, 1234, 9]
const STEP := 400   # (tiles between samples of the continent field when landmasses are counted)
const SMALL := 4    # (a landmass of fewer samples than this is an islet, not counted)

var fails := 0
var checks := 0
var gen := GameFarLand.CURRENT   # (the far land generation the tile-level tests run on: each runs on 1 and on 2, see `_run`)


func ok(cond: bool, what: String) -> void:
	checks += 1
	if not cond:
		fails += 1
		print("FAIL: ", what)


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	GameData.load_all()
	for t in ["test_save", "test_old_land", "test_bigger", "test_crossings", "test_walk_bridge", "test_order", "test_memo", "test_coasts"]:
		var t0 := Time.get_ticks_msec()
		if t in ["test_crossings", "test_walk_bridge", "test_order"]:
			for g in range(1, GameFarLand.CURRENT + 1):   # (the guarantees of the bridges and straits hold on every generation that has them)
				gen = g
				print("  (far land generation %d)" % g)
				call(t)
			gen = GameFarLand.CURRENT
		else:
			call(t)
		print("  (%s: %.1f s)" % [t, float(Time.get_ticks_msec() - t0) / 1000.0])
	GameChunkStream.reset()
	print("continents tests: %d checks, %d failures" % [checks, fails])
	quit(1 if fails > 0 else 0)


func dyn(seed_value: int, far_gen: int = -1) -> GameDynasty:
	var d := GameDynasty.new_game(seed_value, "Tess", "warrior", "faetouched", "human")
	d.far_gen = gen if far_gen < 0 else far_gen
	GameWorldGen.sync(d)
	return d


## A new game gets the current far land and saves it; an old save (none), a corrupt one and one from a later build load as they should;
## the replay fingerprint does not see it.
func test_save() -> void:
	var fresh := GameDynasty.new_game(5, "Tess", "warrior", "faetouched", "human")
	ok(fresh.far_gen == GameFarLand.CURRENT and GameFarLand.gen_now() == GameFarLand.CURRENT, "a new game has the current far land (%d)" % fresh.far_gen)
	var saved := fresh.to_dict()
	ok(int(saved.get("far_gen", -1)) == GameFarLand.CURRENT, "and saves it")
	ok(GameDynasty.from_dict(saved).far_gen == GameFarLand.CURRENT, "and loads it back")
	var old := saved.duplicate(true)
	old.erase("far_gen")
	var back := GameDynasty.from_dict(old)
	ok(back.far_gen == 0 and GameFarLand.gen_now() == 0, "a save without far_gen (from before) has the old far land, generation 0")
	ok(not back.to_dict().has("far_gen"), "and saves none (saved only when above 0)")
	for bad in ["two", -3, 1.0e30, NAN, [1], {}]:
		var c := saved.duplicate(true)
		c["far_gen"] = bad
		var g := GameDynasty.from_dict(c).far_gen
		ok(g == (GameFarLand.CURRENT if typeof(bad) == TYPE_FLOAT and is_finite(bad) else 0), "a corrupt far_gen %s loads as %d" % [str(bad), g])
	var later := saved.duplicate(true)
	later["far_gen"] = GameFarLand.CURRENT + 5
	ok(GameDynasty.from_dict(later).far_gen == GameFarLand.CURRENT, "a far_gen from a later build is held at the newest this build knows")
	for g in range(1, GameFarLand.CURRENT + 1):   # (every generation is saved as it is and loads back as it was: a game keeps its far land)
		var gd := GameDynasty.new_game(5, "Tess", "warrior", "faetouched", "human")
		gd.far_gen = g
		var gs := gd.to_dict()
		ok(int(gs.get("far_gen", -1)) == g and GameDynasty.from_dict(gs).far_gen == g and GameFarLand.gen_now() == g, "far land generation %d is saved and loads back as it was" % g)
	var a := GameDynasty.from_dict(saved)
	var b := GameDynasty.from_dict(old)
	ok(GameReplay.fingerprint(a) == GameReplay.fingerprint(b), "the replay fingerprint leaves far_gen out (how the land is made, not what happened)")
	# Loading puts the save's far land in force, and the airship's masts follow it.
	GameDynasty.from_dict(saved)
	ok(GameFarLand.gen_now() == GameFarLand.CURRENT, "loading a new game's save puts its far land in force")
	var d := dyn(5)
	ok(GameWorldGen.tile(d, 30000, 30000) == GameWorldGen.tile(d, 30000, 30000), "and the land reads")


## An old save's far land is the old continent field: no crossing anywhere, the settings are settings.far itself.
func test_old_land() -> void:
	ok(GameFarLand.settings_of(0) == GameWorldGen.setting("far"), "far generation 0 is settings.far itself")
	ok(not GameFarLand.settings_of(0).has("bridges") and GameFarLand.settings_of(GameFarLand.CURRENT).has("bridges"), "only a later generation has land bridges")
	var f0 := GameFarLand.settings_of(0)
	var same := 0
	var n := 0
	for i in 400:
		var x := -60000.0 + float((i * 7919) % 120000)
		var z := -60000.0 + float((i * 104729) % 120000)
		n += 1
		if GameFarLand.elevation(5, x, z, f0) == GameFarLand.continent(5, x, z, f0) and GameFarLand.bridge_at(5, x, z, f0) == 0.0:
			same += 1
	ok(same == n, "generation 0's land is the continent field alone, with no bridge (%d of %d)" % [same, n])
	ok(GameFarLand.links_in(5, f0, Rect2i(-60000, -60000, 120000, 120000)).is_empty(), "and it has no crossings")
	# (FAR_OLD in test_game_far_land holds the digest of an old save's far land and places, taken before far generations.)


## Landmasses on a grid of the continent field (STEP tiles apart over the world, the rim left out): how many, how large the middle one is,
## and how far a land sample lies from the sea on average (in tiles).
func _landmasses(seed_value: int, f: Dictionary) -> Dictionary:
	var r := GameWorldGen.bounds()
	var w := r.size.x / STEP
	var h := r.size.y / STEP
	var land := PackedByteArray()
	land.resize(w * h)
	var count_land := 0
	for j in h:
		for i in w:
			var on := GameFarLand.continent(seed_value, float(r.position.x + i * STEP), float(r.position.y + j * STEP), f) >= 0.0
			land[j * w + i] = 1 if on else 0
			count_land += 1 if on else 0
	# Landmasses: four-way joined land samples.
	var seen := PackedByteArray()
	seen.resize(w * h)
	var sizes: Array = []
	for start in w * h:
		if land[start] == 0 or seen[start] == 1:
			continue
		var stack := [start]
		seen[start] = 1
		var size := 0
		while not stack.is_empty():
			var k: int = stack.pop_back()
			size += 1
			var x := k % w
			var z := k / w
			for o in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var nx: int = x + o.x
				var nz: int = z + o.y
				if nx < 0 or nz < 0 or nx >= w or nz >= h:
					continue
				var nk := nz * w + nx
				if land[nk] == 1 and seen[nk] == 0:
					seen[nk] = 1
					stack.append(nk)
		if size >= SMALL:
			sizes.append(size)
	sizes.sort()
	# How far inland: steps from the nearest sea sample, by a breadth-first walk out from every sea sample.
	var dist := PackedInt32Array()
	dist.resize(w * h)
	var queue: Array = []
	for k in w * h:
		dist[k] = 0 if land[k] == 0 else -1
		if land[k] == 0:
			queue.append(k)
	var head := 0
	var inland := 0
	while head < queue.size():
		var k: int = queue[head]
		head += 1
		var x := k % w
		var z := k / w
		for o in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var nx: int = x + o.x
			var nz: int = z + o.y
			if nx < 0 or nz < 0 or nx >= w or nz >= h:
				continue
			var nk := nz * w + nx
			if dist[nk] < 0:
				dist[nk] = dist[k] + 1
				inland += dist[nk]
				queue.append(nk)
	return {"share": float(count_land) / float(w * h), "masses": sizes.size(), "median": 0 if sizes.is_empty() else int(sizes[sizes.size() / 2]),
		"inland": float(inland) / float(maxi(count_land, 1)) * float(STEP)}


## Broader continents: on several seeds, fewer landmasses, the middle one larger and the land further from the sea than an old save's.
func test_bigger() -> void:
	var f0 := GameFarLand.settings_of(0)
	var f1 := GameFarLand.settings_of(GameFarLand.CURRENT)
	for sd in SEEDS:
		var a := _landmasses(sd, f0)
		var b := _landmasses(sd, f1)
		print("    seed %d: land %.0f%% -> %.0f%%, landmasses %d -> %d, middle landmass %d -> %d samples, %.0f -> %.0f tiles inland on average" % [sd,
			float(a["share"]) * 100.0, float(b["share"]) * 100.0, a["masses"], b["masses"], a["median"], b["median"], a["inland"], b["inland"]])
		ok(int(b["masses"]) < int(a["masses"]), "seed %d: fewer landmasses (%d, an old save's %d)" % [sd, b["masses"], a["masses"]])
		ok(int(b["median"]) > int(a["median"]), "seed %d: the middle landmass is larger (%d samples, an old save's %d)" % [sd, b["median"], a["median"]])
		ok(float(b["inland"]) > float(a["inland"]) * 1.3, "seed %d: the land lies further from the sea (%.0f tiles on average, an old save's %.0f)" % [sd, b["inland"], a["inland"]])
		ok(float(b["share"]) > 0.25 and float(b["share"]) < 0.6, "seed %d: still a world of land and sea (%.0f%% land)" % [sd, float(b["share"]) * 100.0])


## The crossings of a seed's world (all of it but the rim's cells).
var _links_of := {}


func _links(seed_value: int) -> Array:
	if not _links_of.has(seed_value):
		_links_of[seed_value] = GameFarLand.links_in(seed_value, GameFarLand.settings_of(GameFarLand.CURRENT), Rect2i(-62000, -62000, 124000, 124000))
	return _links_of[seed_value]


## How near a line comes to the home map's square (tiles), by plain sampling every 10 tiles.
func _near_home(p: Vector2, q: Vector2) -> float:
	var home := float(GameWorldGen.home_size() - 1)
	var best := 1.0e18
	var n := int(p.distance_to(q) / 10.0) + 1
	for i in n + 1:
		var at := p.lerp(q, float(i) / float(n))
		best = minf(best, Vector2(maxf(maxf(-at.x, at.x - home), 0.0), maxf(maxf(-at.y, at.y - home), 0.0)).length())
	return best


## Crossings: at least one bridge and one strait on every seed; each crosses at most max_gap of sea between two shores of firm land, keeps
## off the home map's sea and the rim; a bridge's middle is dry ground and a strait's is sea; open sea far from the coasts is never raised.
func test_crossings() -> void:
	var f := GameFarLand.settings_of(gen)
	var b: Dictionary = f["bridges"]
	var r := GameWorldGen.bounds()
	for sd in SEEDS:
		var d := dyn(sd)
		var links := _links(sd)
		var bridges := 0
		var straits := 0
		var bad_gap := 0
		var bad_ends := 0
		var near_home := 0
		var near_rim := 0
		var dry_strait := 0
		var wet_bridge := 0
		for l in links:
			var a: Vector2 = l["a"]
			var q: Vector2 = l["b"]
			var mid: Vector2 = l["mid"]
			if l["kind"] == "bridge":
				bridges += 1
			else:
				straits += 1
			if float(l["gap"]) > float(b["max_gap"]) or float(l["gap"]) <= 0.0:
				bad_gap += 1
			if GameFarLand.continent(sd, a.x, a.y, f) < float(b["land_top"]) or GameFarLand.continent(sd, q.x, q.y, f) < float(b["land_top"]):
				bad_ends += 1
			if _near_home(a, q) < float(f["home_sea_to"]):
				near_home += 1
			for e in [a, q]:
				var rim := minf(minf(e.x - float(r.position.x), float(r.end.x) - e.x), minf(e.y - float(r.position.y), float(r.end.y) - e.y))
				if rim < float(f["rim_sea"]):
					near_rim += 1
			if l["kind"] == "strait":
				# A strait is open water where it is deepest (deeper than `shoal`: no bump of the land stands dry there).
				var deepest: Vector2 = l["deepest"]
				if float(l["depth"]) < float(b["shoal"]) or GameFarLand.bridge_at(sd, deepest.x, deepest.y, f) > 0.0 or not GameWorldGen.tile(d, int(round(deepest.x)), int(round(deepest.y)))["water"]:
					dry_strait += 1
			elif GameFarLand.continent(sd, mid.x, mid.y, f) < 0.0:
				# A bridge's middle over the sea: somewhere across its wandering line is dry ground.
				var dry := false
				var side := (q - a).normalized().orthogonal()
				for j in range(-int(b["wiggle"]) - 4, int(b["wiggle"]) + 5, 2):
					var at2 := mid + side * float(j)
					if not GameWorldGen.tile(d, int(round(at2.x)), int(round(at2.y)))["water"]:
						dry = true
						break
				if not dry:
					wet_bridge += 1
		print("    seed %d: %d crossings, %d bridges, %d straits" % [sd, links.size(), bridges, straits])
		ok(bridges >= 1 and straits >= 1, "seed %d: the world has a land bridge and a strait (%d bridges, %d straits)" % [sd, bridges, straits])
		ok(bad_gap == 0, "seed %d: every crossing crosses some sea and at most max_gap tiles of it (%d do not)" % [sd, bad_gap])
		ok(bad_ends == 0, "seed %d: every crossing runs from firm land to firm land (%d do not)" % [sd, bad_ends])
		ok(near_home == 0, "seed %d: no crossing comes within the home map's sea (%d do)" % [sd, near_home])
		ok(near_rim == 0, "seed %d: no crossing ends within the rim's sea (%d ends do)" % [sd, near_rim])
		ok(dry_strait == 0, "seed %d: a strait is open water where it is deepest (%d are not)" % [sd, dry_strait])
		ok(wet_bridge == 0, "seed %d: a bridge's middle is dry ground (%d are not)" % [sd, wet_bridge])
		# Open sea, far from any coast, is never raised.
		var raised := 0
		var open := 0
		var memo := {}
		for i in 3000:
			var x := -60000.0 + float((i * 7919 + sd * 31) % 120000)
			var z := -60000.0 + float((i * 104729 + sd * 17) % 120000)
			if GameFarLand.continent(sd, x, z, f) < float(b["deep"]):
				open += 1
				if GameFarLand.bridge_at(sd, x, z, f, 0.0, memo) > 0.0:
					raised += 1
		ok(open > 100 and raised == 0, "seed %d: open sea far from the coasts is never part of a bridge (%d of %d)" % [sd, raised, open])
	# The home map's sea and the rim, read tile by tile round them on a new game, are water.
	var d5 := dyn(5)
	var dry_home := 0
	var to := int(f["home_sea_to"])
	for i in 400:
		var t := -to + i * (640 + 2 * to) / 400
		for p in [Vector2i(-to + 100, t), Vector2i(640 + to - 100, t), Vector2i(t, -to + 100), Vector2i(t, 640 + to - 100)]:
			if not GameWorldGen.tile(d5, p.x, p.y)["water"]:
				dry_home += 1
	ok(dry_home == 0, "the sea round the home map stays sea on a new game (%d dry tiles)" % dry_home)


## A point across a crossing's line at `along` tiles from its first end where a walker can stand, as near the bridge's middle as can be
## (most of the bridge's strength, then nearest the line), or NOWHERE.
func _stand(ground: Dictionary, sd: int, f: Dictionary, a: Vector2, q: Vector2, along: float) -> Vector2i:
	var dir := (q - a).normalized()
	var side := dir.orthogonal()
	var base := a + dir * along
	var best := GameWorldGen.NOWHERE
	var best_score := -1.0e9
	for j in range(-80, 81):
		var at := base + side * float(j)
		var c := Vector2i(int(round(at.x)), int(round(at.y)))
		var info: Dictionary = ground["surface"].call(c.x, c.y)
		if info.is_empty() or bool(info["water"]) or bool(info["block"]):
			continue
		var score := GameFarLand.bridge_at(sd, float(c.x), float(c.y), f) * 1000.0 - absf(float(j))
		if score > best_score:
			best_score = score
			best = c
	return best


## A bridge walked end to end: from the land before its sea to the land past it, a walker (GamePath, the world's own ground) finds its way
## from stand to stand along it without a boat, on two seeds, the shortest bridge of each.
func test_walk_bridge() -> void:
	var f := GameFarLand.settings_of(gen)
	for sd in [5, 77]:
		var d := dyn(sd)
		var best := {}
		for l in _links(sd):
			if l["kind"] == "bridge" and (best.is_empty() or float(l["gap"]) < float(best["gap"])):
				best = l
		ok(not best.is_empty(), "seed %d has a bridge to walk" % sd)
		if best.is_empty():
			continue
		var a: Vector2 = best["a"]
		var q: Vector2 = best["b"]
		var length := a.distance_to(q)
		# Where the sea begins and ends along the line, and the land a little way past it each side.
		var first := -1.0
		var last := -1.0
		var s := 0.0
		while s <= length:
			var at := a.lerp(q, s / length)
			if GameFarLand.continent(sd, at.x, at.y, f) < 0.0:
				if first < 0.0:
					first = s
				last = s
			s += 4.0
		var from := maxf(first - 60.0, 0.0)
		var to := minf(last + 60.0, length)
		var ground := GamePath.world_ground(d)
		var stands: Array = []
		var along := from
		var lost := 0
		while along < to + 59.0:
			var p := _stand(ground, sd, f, a, q, minf(along, to))
			if GameWorldGen.is_nowhere(p):
				lost += 1
			else:
				stands.append(p)
			along += 60.0
		ok(lost == 0, "seed %d: there is dry ground to stand on all along the bridge (%d of its stands are sea)" % [sd, lost])
		var walked := 0.0
		var stuck := 0
		for i in stands.size() - 1:
			var p0: Vector2i = stands[i]
			var p1: Vector2i = stands[i + 1]
			var path := GamePath.find(ground, Vector3i(p0.x, GamePath.SURFACE, p0.y), Vector3i(p1.x, GamePath.SURFACE, p1.y), "walker", 40000)
			if bool(path["found"]):
				walked += float((path["path"] as Array).size())
			else:
				stuck += 1
				print("    seed %d: stuck from %s to %s" % [sd, str(p0), str(p1)])
		print("    seed %d: a bridge of %.0f tiles of sea walked in %d steps" % [sd, last - first, int(walked)])
		ok(stuck == 0 and stands.size() >= 3, "seed %d: a walker crosses the bridge end to end, %.0f tiles of sea, no boat (%d legs stuck of %d)" % [sd, last - first, stuck, stands.size() - 1])


## The chunks over a bridge are the same read tile by tile, all at once by the chunk function, in another order, and on worker threads.
func test_order() -> void:
	var sd := 5
	var d := dyn(sd)
	var f := GameFarLand.settings_of(gen)
	var bridge := {}
	for l in _links(sd):
		if l["kind"] == "bridge":
			bridge = l
			break
	ok(not bridge.is_empty(), "a bridge to read round")
	if bridge.is_empty():
		return
	var mid: Vector2 = bridge["mid"]
	var cx0 := int(floor(mid.x / 16.0)) - 1
	var cz0 := int(floor(mid.y / 16.0)) - 1
	var chunks: Array = []
	for j in 3:
		for i in 3:
			chunks.append([cx0 + i, cz0 + j])
	# Tile by tile, with one memo kept over all the chunks (not the chunk function's own, one for each chunk).
	var refs := {}
	var dry := 0
	var memo := {}
	for c in chunks:
		var out: Array = []
		for dz in 16:
			for dx in 16:
				var v := GameFarLand.surface(sd, int(c[0]) * 16 + dx, int(c[1]) * 16 + dz, memo)
				out.append(v)
				if str(v[2]) == "":
					dry += 1
		refs[c] = out
	ok(dry > 0, "the chunks round a bridge's middle hold dry ground (%d tiles)" % dry)
	# And a row of the middle chunk with no memo at all (slow: each tile judges the cells near it afresh).
	var cold := true
	var c4: Array = chunks[4]
	for dx in 16:
		if GameFarLand.surface(sd, int(c4[0]) * 16 + dx, int(c4[1]) * 16 + 7) != refs[c4][7 * 16 + dx]:
			cold = false
	ok(cold, "a tile read with no memo is the same")
	# The chunk function, forwards and backwards.
	var same := 0
	var order := chunks.duplicate()
	order.reverse()
	for c in order:
		if GameWorldGen.surface_chunk_values(sd, c[0], c[1]) == refs[c]:
			same += 1
	ok(same == chunks.size(), "every chunk round a bridge is the same from the chunk function, in reverse order (%d of %d)" % [same, chunks.size()])
	# The main thread's store, asked in a scattered order (its own memo kept between tiles).
	GameWorldGen.clear_surface()
	var store_same := true
	for k in chunks.size():
		var c: Array = chunks[(k * 7) % chunks.size()]
		var out2: Array = []
		for dz in 16:
			for dx in 16:
				out2.append(GameWorldGen._surface(sd, int(c[0]) * 16 + dx, int(c[1]) * 16 + dz))
		if out2 != refs[c]:
			store_same = false
	ok(store_same, "the main thread's store gives the same tiles in a scattered order")
	# On worker threads, all at once.
	GameChunkStream.reset()
	GameWorldGen.clear_surface()
	GameChunkStream.mode = GameChunkStream.Mode.THREADED
	for c in chunks:
		GameChunkStream.request(sd, c[0], c[1])
	GameChunkStream.finish()
	var threaded := 0
	for c in chunks:
		var out3: Array = []
		for dz in 16:
			for dx in 16:
				out3.append(GameWorldGen._surface(sd, int(c[0]) * 16 + dx, int(c[1]) * 16 + dz))
		if out3 == refs[c]:
			threaded += 1
	ok(threaded == chunks.size(), "the chunks streamed on worker threads are the same (%d of %d)" % [threaded, chunks.size()])
	GameChunkStream.reset()
	ok(d.far_gen == gen and GameFarLand.gen_now() == gen, "and it was far land generation %d throughout" % gen)


## A memo only saves work: bridge_at with one kept over many tiles, a fresh one each time, and none at all agree.
func test_memo() -> void:
	var sd := 77
	var f := GameFarLand.settings_of(GameFarLand.CURRENT)
	var links := _links(sd)
	var memo := {}
	var differ := 0
	var on := 0
	for l in links:
		var mid: Vector2 = l["mid"]
		for i in 16:
			var x := mid.x + float((i * 37) % 120 - 60)
			var z := mid.y + float((i * 53) % 120 - 60)
			var with := GameFarLand.bridge_at(sd, x, z, f, 0.0, memo)
			var fresh := GameFarLand.bridge_at(sd, x, z, f, 0.0, {})
			var none := GameFarLand.bridge_at(sd, x, z, f)
			if with != none or fresh != none:
				differ += 1
			if none > 0.0:
				on += 1
	ok(on > 0, "some of the tiles asked are on a bridge (%d)" % on)
	ok(differ == 0, "a memo never changes what bridge_at says (%d differ)" % differ)


## The size of the sea's ponds and islets in a square of tiles (a pond of sea or a piece of land of under SPECK tiles that does not touch the
## square's edge) and the coast's biome tiles in it: [ponds, islets, coast tiles].
const SPECK := 300
func _specks(sd: int, x0: int, z0: int, side: int) -> Array:
	var sea := PackedByteArray()
	sea.resize(side * side)
	var memo := {}
	var coast := 0
	for z in side:
		for x in side:
			var v := GameFarLand.surface(sd, x0 + x, z0 + z, memo)
			sea[z * side + x] = 1 if str(v[2]) == "sea" else 0
			if str(v[0]) == "coast":
				coast += 1
	var seen := PackedByteArray()
	seen.resize(side * side)
	var ponds := 0
	var islets := 0
	for i in side * side:
		if seen[i] != 0:
			continue
		var stack := [i]
		seen[i] = 1
		var n := 0
		var touches := false
		while not stack.is_empty():
			var j: int = stack.pop_back()
			n += 1
			var jx := j % side
			var jz := j / side
			if jx == 0 or jz == 0 or jx == side - 1 or jz == side - 1:
				touches = true
			for o in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var nx: int = jx + o.x
				var nz: int = jz + o.y
				if nx < 0 or nz < 0 or nx >= side or nz >= side:
					continue
				var k := nz * side + nx
				if seen[k] == 0 and sea[k] == sea[i]:
					seen[k] = 1
					stack.append(k)
		if not touches and n < SPECK:
			if sea[i] == 1:
				ponds += 1
			else:
				islets += 1
	return [ponds, islets, coast]


## Clean coasts (far land generation 2): where a land bridge's shallow sea shelves into the shore the bumps of the land used to cut a scatter
## of tiny ponds of sea and islets (generation 1, whose land is kept as it was); generation 2 leaves the shore as the smooth contour of the lie
## of the land. Counted in squares of tiles over the shelves at the ends of seed 5's bridges; the same land is read with a memo kept over the
## square and with none (the beach's looks are kept in it).
func test_coasts() -> void:
	var sd := 5
	var spots: Array = []
	for l in _links(sd):
		if l["kind"] == "bridge" and spots.size() < 4:
			var sa: Vector2 = l["shore_a"]
			var sb: Vector2 = l["shore_b"]
			spots.append(sa + (sb - sa).normalized() * 120.0)
	ok(spots.size() == 4, "seed %d has bridges to look at the coasts of" % sd)
	var found := {}
	for g in [1, 2]:
		dyn(sd, g)
		var tot := [0, 0, 0]
		for c in spots:
			var r := _specks(sd, int(c.x) - 100, int(c.y) - 100, 200)
			for i in 3:
				tot[i] += r[i]
		found[g] = tot
		print("    seed %d, far land generation %d: %d tiny ponds of sea, %d islets, %d tiles of coast in 4 squares over the bridge ends" % [sd, g, tot[0], tot[1], tot[2]])
	ok(int(found[1][0]) + int(found[1][1]) >= 8, "generation 1's shelves are ragged: ponds and islets of sea there (%d)" % [int(found[1][0]) + int(found[1][1])])
	ok(int(found[2][0]) + int(found[2][1]) <= 1, "generation 2's coasts are clean: no tiny ponds or islets of sea on the same shelves (%d)" % [int(found[2][0]) + int(found[2][1])])
	# A memo kept over a window and none at all give the same tiles on the new coasts too.
	dyn(sd, 2)
	var c0: Vector2 = spots[0]
	var memo := {}
	var differ := 0
	for z in range(0, 60, 3):
		for x in range(0, 60, 3):
			var tx := int(c0.x) - 30 + x
			var tz := int(c0.y) - 30 + z
			if GameFarLand.surface(sd, tx, tz, memo) != GameFarLand.surface(sd, tx, tz):
				differ += 1
	ok(differ == 0, "a memo never changes a tile of the coast (%d differ)" % differ)
	dyn(sd)
