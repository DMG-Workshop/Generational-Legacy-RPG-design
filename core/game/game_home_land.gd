## The home map made from the seed (world generation 1; `settings.home` in data/world/worldgen.json). A new game's home map is laid out
## afresh for its seed: the same seventeen places, the same links, biomes and contents, at new spots, and new water. Old saves keep the
## authored map (generation 0, GameWorldGen's own code, untouched): GameDynasty.world_gen says which, and GameWorldGen.use_world puts it in force.
##
## * **Where the places sit** (`place_positions`): the authored layout turned or mirrored (one of eight ways, keyed), squeezed inside the
##   map's margin, bent by a slow warp and each place nudged, then pushed apart until no two grounds crowd each other, all inside the
##   margin the coast needs. Each place still blends the land round it into its own biome (a dungeon of the hills stands in hills, a
##   coast town by the sea), and the links of the text game join them as before, so the roads stay short and do not cross the map.
## * **The coast** (`coast_c`): how many tiles inland of the shore a tile lies. The shore runs a slowly wandering distance in from a
##   rounded square (bays and headlands from a keyed noise, a wider sea on some sides), comes in as a harbour towards every place of the
##   coast biome, and is held off every place's ground and every road. The sea floor falls to the moat's own depth before the border, so
##   the home map meets the moat's ocean with no seam; low land along the shore is beach (the coast biome), as GameFarLand's `_beach` is.
## * **Rivers and lakes** (`net`): the land's height is sampled on a coarse grid, the sea and the border drain it, and a priority flood
##   gives every node the way its water runs (downhill, round the places, which are raised for it); basins the flood fills become lakes,
##   and nodes that gather enough water from high ground become rivers, running down to a lake or the sea. Each river is a polyline,
##   smoothed and meandered, with a water level that never rises downstream and a width that grows as it gathers water. Per tile only a
##   lookup is left (`water`), so a tile stays a pure function of the seed and the tile, safe on a worker once `prepare` built the net.
## Pure functions of the seed (keyed hashes, never the dynasty's dice); nothing is saved.
class_name GameHomeLand
extends RefCounted

## The world generation from which two towns stand `layout.towns_apart` tiles from each other (their middles).
const APART_GEN := 3
const T_TURN := 501
const T_WARP_X := 511
const T_WARP_Z := 521
const T_JITTER := 541
const T_BAY := 561
const T_SIDE := 581
const T_MEANDER := 601
const T_BEACH := 621
const T_PLOT := 641
const T_FORD := 661
const T_COAST_X := 681
const T_COAST_Z := 701
const T_ROUTE := 721
const T_COAST_FINE := 741
const T_BASIN := 761
const T_LAKE_EDGE := 781
const T_POND := 801

static var _net: Dictionary = {}     # the river and lake net of the world in force ({} until built)
static var _net_seed := 0
static var _coasts: Array = []       # the coast-biome anchors: [x, z, want] (the harbours), with the world in force
static var _coasts_seed := 0
static var _coasts_built := false
static var _sides: Array = []        # each side's keyed share of the wider sea, with the world in force
static var _inset_max := 0.0         # the furthest in from the edge the shore can come anywhere (harbours included)
static var _grid := PackedFloat32Array()   # the shore distance worked out on the coarse grid (`rivers.step`), with the world in force
static var _grid_seed := 0
static var _grid_built := false
static var _ponds: Array = []        # the ponds dug beside the places of `pond_biomes` (a swamp's black water): [Vector2 centre, level], with the world in force
static var _spots: Array = []        # their centres
static var _ponds_seed := 0
static var _ponds_built := false
static var _ponds_levelled := false
static var _points: Dictionary = {}  # authored tile -> where it lies on the seed's map (home_point)
static var _points_seed := 0
static var _kept: Dictionary = {}    # seed -> what was worked out for it (stash), the last KEEP_WORLDS
static var _kept_order: Array = []
const KEEP_WORLDS := 4


static func cfg(block: String) -> Dictionary:
	return GameWorldGen.setting("home")[block]


## Forgets everything worked out for the world in force (GameWorldGen.use_world and a reload of the data call it).
static func forget() -> void:
	_points = {}
	_net = {}
	_coasts = []
	_coasts_built = false
	_grid = PackedFloat32Array()
	_grid_built = false
	_ponds = []
	_spots = []
	_ponds_built = false
	_ponds_levelled = false


## Forgets every world worked out, the ones kept for a switch back too (the data was read again).
static func forget_all() -> void:
	forget()
	_kept = {}
	_kept_order = []


## Keeps what was worked out for the world in force of a seed (a test or a screen that goes between two dynasties gets it back at once).
static func stash(seed_value: int) -> void:
	if not _grid_built or _grid_seed != seed_value or not _coasts_built or _coasts_seed != seed_value:
		return
	_kept[_kept_key(seed_value)] = {"net": _net if _net_seed == seed_value else {}, "grid": _grid, "coasts": _coasts, "sides": _sides, "inset_max": _inset_max,
		"ponds": _ponds if _ponds_built and _ponds_levelled and _ponds_seed == seed_value else null}
	_kept_order.erase(_kept_key(seed_value))
	_kept_order.append(_kept_key(seed_value))
	while _kept_order.size() > KEEP_WORLDS:
		_kept.erase(_kept_order.pop_front())


## Takes back what `stash` kept for a seed, if anything.
static func restore(seed_value: int) -> void:
	if not _kept.has(_kept_key(seed_value)):
		return
	var k: Dictionary = _kept[_kept_key(seed_value)]
	_grid = k["grid"]
	_grid_seed = seed_value
	_grid_built = true
	_coasts = k["coasts"]
	_sides = k["sides"]
	_inset_max = k["inset_max"]
	_coasts_seed = seed_value
	_coasts_built = true
	_net = k["net"]
	_net_seed = seed_value
	if k["ponds"] != null:
		_ponds = k["ponds"]
		_spots = _ponds.map(func(q: Array) -> Vector2: return q[0])
		_ponds_seed = seed_value
		_ponds_built = true
		_ponds_levelled = true


## What a world's land is kept by: its seed, and whether its towns stand apart (the same seed's land is another then).
static func _kept_key(seed_value: int) -> String:
	return "%d%s" % [seed_value, "|apart" if GameWorldGen.world_gen() >= APART_GEN else ""]


## Builds what a worker thread reads (the net and the harbours) on the calling thread, for the seed in force.
static func prepare(seed_value: int) -> void:
	_harbours(seed_value)
	_coast_grid(seed_value)
	ponds(seed_value)
	net(seed_value)


# ---------------------------------------------------------------- where the places sit

## Each authored place's tile on this seed's home map: {id: Vector2 (whole tiles)}, plus the plots ({plot id: Vector2}).
static func place_positions(seed_value: int) -> Dictionary:
	GameData.load_all()
	var s := cfg("layout")
	var n := float(GameWorldGen.home_size())
	var scale := float(GameWorldGen.setting("scale"))
	var radii: Dictionary = GameWorldGen.setting("anchor_radius")
	var locs: Array = GameData.world["locations"]
	var c := Vector2(n * 0.5, n * 0.5)
	var turn := _turn_of(seed_value)
	var edge := float(s["edge"])
	var spread := _spread()
	var warp := float(s["warp"])
	var ws := float(s["warp_scale"])
	var jit := float(s["jitter"])
	var pts: Array = []
	var rad: Array = []
	var town: Array = []
	for i in locs.size():
		var l: Dictionary = locs[i]
		var p := Vector2(float(int(l["x"])) * scale + scale * 0.5, float(int(l["y"])) * scale + scale * 0.5) - c
		p = _turn(p, turn) * spread + c
		p += Vector2((GameWorldGen._fbm(seed_value, T_WARP_X, p.x, p.y, ws, 2) - 0.5) * 2.0 * warp, (GameWorldGen._fbm(seed_value, T_WARP_Z, p.x, p.y, ws, 2) - 0.5) * 2.0 * warp)
		p += Vector2((GameWorldGen._lat(seed_value, T_JITTER, i, 0) - 0.5) * 2.0 * jit, (GameWorldGen._lat(seed_value, T_JITTER, i, 1) - 0.5) * 2.0 * jit)
		pts.append(p)
		rad.append(float(int(radii.get(str(l["type"]), 0))))
		town.append(str(l["type"]) == "town")
	var gap := float(s["gap"])
	var town_gap := float(s["town_gap"])
	var towns_apart := float(s["towns_apart"]) if GameWorldGen.world_gen() >= APART_GEN else 0.0   # middle to middle
	var fan := _road_ends(locs)
	var fan_min := deg_to_rad(float(s["road_spread"]))
	for it in int(s["relax"]):
		# the roads that leave a town fan out at least `road_spread` apart (each its own gate in the wall, or one shared): the two places
		# whose roads leave too close together are turned apart about the town
		for i in pts.size():
			if not bool(town[i]):
				continue
			var ends: Array = fan[i]
			for a in ends.size():
				for b in range(a + 1, ends.size()):
					var j: int = ends[a]
					var k: int = ends[b]
					var vj: Vector2 = pts[j] - pts[i]
					var vk: Vector2 = pts[k] - pts[i]
					var diff := vj.angle_to(vk)
					if absf(diff) >= fan_min:
						continue
					var half := (fan_min - absf(diff)) * 0.5 * (1.0 if diff >= 0.0 else -1.0)
					pts[j] = pts[i] + vj.rotated(-half)
					pts[k] = pts[i] + vk.rotated(half)
		for i in pts.size():
			for j in range(i + 1, pts.size()):
				var want: float = float(rad[i]) + float(rad[j]) + (town_gap if bool(town[i]) or bool(town[j]) else gap)
				if bool(town[i]) and bool(town[j]):
					want = maxf(want, towns_apart)
				var dv: Vector2 = pts[j] - pts[i]
				var dl := dv.length()
				if dl >= want:
					continue
				var dir := dv / dl if dl > 0.001 else Vector2.from_angle(GameWorldGen._lat(seed_value, T_JITTER, i * 31 + j, 2) * TAU)
				var push := (want - dl) * 0.5
				pts[i] = pts[i] - dir * push
				pts[j] = pts[j] + dir * push
		for i in pts.size():
			var m: float = edge + float(rad[i])
			pts[i] = Vector2(clampf(pts[i].x, m, n - 1.0 - m), clampf(pts[i].y, m, n - 1.0 - m))
	var out := {}
	for i in locs.size():
		out[str(locs[i]["id"])] = Vector2(roundf(pts[i].x), roundf(pts[i].y))
	for p in GameWorldGen.setting("plots"):
		var near: Variant = out.get(str(p["near"]))
		if near == null:
			continue
		out[str(p["id"])] = _plot_spot(seed_value, p, near, out, locs, rad, edge, n)
	if GameWorldGen.world_gen() >= GameFarmland.GEN:   # and the farms outside the towns, clear of all of it and of the roads
		var laid: Array = []
		for i in locs.size():
			laid.append([str(locs[i]["id"]), out[str(locs[i]["id"])], rad[i], town[i]])
		for p in GameWorldGen.setting("plots"):
			if out.has(str(p["id"])):
				laid.append([str(p["id"]), out[str(p["id"])], float(p["radius"]), false])
		var ways: Array = []
		var ends := _road_ends(locs)
		for i in ends.size():
			for j in ends[i]:
				if int(j) > i:
					ways.append([laid[i][1].x, laid[i][1].y, laid[j][1].x, laid[j][1].y])
		out.merge(GameFarmland.home_spots(seed_value, laid, ways, edge, n))
	return out


## The places each place has a road to (the links of the text game, either way), by their order in the locations: [[index]].
static func _road_ends(locs: Array) -> Array:
	var at := {}
	for i in locs.size():
		at[str(locs[i]["id"])] = i
	var out: Array = []
	for i in locs.size():
		out.append([])
	for i in locs.size():
		for link in locs[i].get("links", []):
			var j: int = at.get(str(link["to"]), -1)
			if j < 0 or j == i:
				continue
			if not (out[i] as Array).has(j):
				(out[i] as Array).append(j)
			if not (out[j] as Array).has(i):
				(out[j] as Array).append(i)
	return out


## Which of the eight turns and mirrors of the square a seed's layout takes.
static func _turn_of(seed_value: int) -> int:
	return int(GameWorldGen._lat(seed_value, T_TURN, 0, 0) * 8.0) % 8


## How much the authored layout is squeezed towards the middle so that every place sits `edge` tiles in from the border.
static func _spread() -> float:
	var n := float(GameWorldGen.home_size())
	var scale := float(GameWorldGen.setting("scale"))
	var far := 1.0
	for l in GameData.world["locations"]:
		far = maxf(far, maxf(absf(float(int(l["x"])) * scale + scale * 0.5 - n * 0.5), absf(float(int(l["y"])) * scale + scale * 0.5 - n * 0.5)))
	return (n * 0.5 - float(cfg("layout")["edge"])) / far


## Where a tile the data names on the authored map (a realm's gate, the underworld's shaft) lies on this seed's: turned and squeezed as the
## places are; then, so that it is never on land the walker cannot reach (an island a bay and a lake cut off), walked to in a straight line
## from the nearest place as far as dry, gentle ground goes (`_walk_end`); then the nearest good ground to where that walk stopped that a
## straight walk joins to it, ring by ring outwards and nearest the middle first on a ring (`_spot_good`). Kept for the world in force.
static func home_point(seed_value: int, x: int, z: int) -> Vector2i:
	var key := Vector2i(x, z)
	if _points_seed != seed_value:
		_points = {}
		_points_seed = seed_value
	if _points.has(key):
		return _points[key]
	GameData.load_all()
	var n := float(GameWorldGen.home_size())
	var c := Vector2(n * 0.5, n * 0.5)
	var p := _turn(Vector2(float(x) + 0.5, float(z) + 0.5) - c, _turn_of(seed_value)) * _spread() + c
	var at := _walk_end(seed_value, _nearest_place(seed_value, p), Vector2i(floori(p.x), floori(p.y)))
	var best := at
	var step := maxi(1, int(cfg("layout")["spot_step"]))
	for r in range(0, int(cfg("layout")["spot_search"]) + 1, step):
		var best_d := INF
		for dz in range(-r, r + 1, step):
			for dx in range(-r, r + 1, step):
				if maxi(absi(dx), absi(dz)) != r:
					continue
				var t := at + Vector2i(dx, dz)
				var dd := Vector2(float(t.x) + 0.5, float(t.y) + 0.5).distance_to(c)
				if dd < best_d and _spot_good(seed_value, t.x, t.y) and _walk_end(seed_value, at, t) == t:
					best_d = dd
					best = t
		if best_d < INF:
			break
	_points[key] = best
	return best


## The tile of the authored place nearest to p on this seed's map (every place is reached on foot from every other: tests/test_game_home_land_seeds.gd).
static func _nearest_place(seed_value: int, p: Vector2) -> Vector2i:
	var laid := place_positions(seed_value)
	var best := Vector2i(floori(p.x), floori(p.y))
	var best_d := INF
	for l in GameData.world["locations"]:
		var q: Vector2 = laid[str(l["id"])]
		if q.distance_to(p) < best_d:
			best_d = q.distance_to(p)
			best = Vector2i(int(q.x), int(q.y))
	return best


## How far a straight walk from a towards b gets: a tile at a time along x or z (never across a corner), each one dry and no more than the
## walker's climb or drop above or below the last (GamePath's walker). The last tile reached; b when the whole way is open.
static func _walk_end(seed_value: int, a: Vector2i, b: Vector2i) -> Vector2i:
	var mv: Dictionary = GamePath.data()["movers"]["walker"]
	var lim := float(mini(int(mv["max_climb"]), int(mv["max_drop"])))
	var dx := b.x - a.x
	var dz := b.y - a.y
	var sx := signi(dx)
	var sz := signi(dz)
	var cur := a
	var h := float(surface(seed_value, a.x, a.y)[1])
	while cur != b:
		var nx := cur + Vector2i(sx, 0)
		var nz := cur + Vector2i(0, sz)
		var ex := absi((nx.x - a.x) * dz - (nx.y - a.y) * dx)
		var ez := absi((nz.x - a.x) * dz - (nz.y - a.y) * dx)
		var nxt := nz
		if cur.x != b.x and (cur.y == b.y or ex <= ez):
			nxt = nx
		var here := surface(seed_value, nxt.x, nxt.y)
		if str(here[2]) != "" or str(here[0]) == "ocean" or absf(float(here[1]) - h) > lim:
			return cur
		h = float(here[1])
		cur = nxt
	return cur


## Good ground for something the data puts at a fixed tile: on the map, `spot_keep` tiles in from the shore, clear of every place's ground
## by `spot_clear`, dry and nearly level here and three tiles each way, off the rivers and lakes.
static func _spot_good(seed_value: int, x: int, z: int) -> bool:
	var s := cfg("layout")
	if not GameWorldGen.in_home(x, z, 12) or coast_c(seed_value, x, z) < float(s["spot_keep"]):
		return false
	if not GameWorldGen.zones_near(float(x), float(z), float(s["spot_clear"])).is_empty():
		return false
	var lo := INF
	var hi := -INF
	for o in [Vector2i.ZERO, Vector2i(3, 0), Vector2i(-3, 0), Vector2i(0, 3), Vector2i(0, -3)]:
		var here := surface(seed_value, x + o.x, z + o.y)
		if str(here[2]) != "" or str(here[0]) == "ocean":
			return false
		lo = minf(lo, float(here[1]))
		hi = maxf(hi, float(here[1]))
	return hi - lo <= 2.0


## One of the eight turns and mirrors of the square, about its middle.
static func _turn(p: Vector2, k: int) -> Vector2:
	var q := p
	if k >= 4:
		q = Vector2(-q.x, q.y)
	for i in k % 4:
		q = Vector2(-q.y, q.x)
	return q


## Where a plot goes beside its place: its authored offset turned to whichever of eight ways (tried in a keyed order) keeps it on the map,
## off every other place's ground and away from the roads that leave its place; the clearest of them when none does.
static func _plot_spot(seed_value: int, p: Dictionary, near: Vector2, out: Dictionary, locs: Array, rad: Array, edge: float, n: float) -> Vector2:
	var off := Vector2(float(p["dx"]), float(p["dz"]))
	var r := float(p["radius"])
	var start := int(GameWorldGen._lat(seed_value, T_PLOT, 0, 0) * 8.0) % 8
	var roads: Array = []
	for l in locs:
		if str(l["id"]) != str(p["near"]):
			continue
		for link in l.get("links", []):
			if out.has(str(link["to"])):
				roads.append(out[str(link["to"])])
	var best := near + off
	var best_score := -1.0e9
	for i in 8:
		var at := near + off.rotated(float((start + i) % 8) * PI / 4.0)
		at = Vector2(roundf(at.x), roundf(at.y))
		var score := minf(minf(at.x, at.y), minf(n - 1.0 - at.x, n - 1.0 - at.y)) - edge - r
		for j in locs.size():
			if str(locs[j]["id"]) == str(p["near"]):
				continue
			score = minf(score, at.distance_to(out[str(locs[j]["id"])]) - float(rad[j]) - r - 16.0)
		for b in roads:
			score = minf(score, GameSpatialLines.distance_to([near.x, near.y, (b as Vector2).x, (b as Vector2).y], at) - r - 4.0)
		if score >= 0.0:
			return at
		if score > best_score:
			best_score = score
			best = at
	return best


# ---------------------------------------------------------------- the coast

## How far in from the edge of the map a point lies, the corners rounded (`corner` tiles): 0 on the border, negative off the rounded corners.
static func _inland(fx: float, fz: float) -> float:
	var n := float(GameWorldGen.home_size() - 1)
	var r := float(cfg("coast")["corner"])
	var h := n * 0.5
	var q := Vector2(absf(fx - h), absf(fz - h)) - Vector2(h - r, h - r)
	var outside := Vector2(maxf(q.x, 0.0), maxf(q.y, 0.0)).length()
	var inside := minf(maxf(q.x, q.y), 0.0)
	return r - (outside + inside)


## The places of the coast biome, each a harbour the shore comes in towards: [x, z, how far in from the edge the shore may come there].
## (Also works out each side's share of the wider sea and how far in the shore can come at most, for the same world.)
static func _harbours(seed_value: int) -> Array:
	if _coasts_built and _coasts_seed == seed_value:
		return _coasts
	var s := cfg("coast")
	var out: Array = []
	_sides = []
	for i in 4:
		_sides.append(GameWorldGen._lat(seed_value, T_SIDE, i, 0))
	_inset_max = float(s["inset"]) + float(s["side_extra"]) + float(s["bay_amp"])
	for a in GameWorldGen.anchors():
		if str(a["biome"]) != "coast":
			continue
		var ax := float(a["x"])
		var az := float(a["z"])
		out.append([ax, az, _inland(ax, az) - float(a["radius"]) - float(s["harbour_gap"])])
		_inset_max = maxf(_inset_max, float(out.back()[2]))
	_coasts = out
	_coasts_seed = seed_value
	_coasts_built = true
	return out


## How many tiles inland of the shore a tile lies (below 0: the sea). A pure function of the seed and the tile (with the world's places): the
## shore worked out on the coarse grid (`_coast_at`) read between its nodes, roughened by a fine noise, and the sea always along the border.
static func coast_c(seed_value: int, x: int, z: int, block: GameLandBlock = null) -> float:
	var s := cfg("coast")
	var g := _coast_grid(seed_value)
	var n := GameWorldGen.home_size()
	var step := int(cfg("rivers")["step"])
	var side := (n - 1) / step + 2
	var cx := clampi(x, 0, n - 1)
	var cz := clampi(z, 0, n - 1)
	var i := mini(cx / step, side - 2)
	var j := mini(cz / step, side - 2)
	var x0 := i * step
	var z0 := j * step
	var tx := float(cx - x0) / float(mini((i + 1) * step, n - 1) - x0)
	var tz := float(cz - z0) / float(mini((j + 1) * step, n - 1) - z0)
	var c := lerpf(lerpf(g[j * side + i], g[j * side + i + 1], tx), lerpf(g[(j + 1) * side + i], g[(j + 1) * side + i + 1], tx), tz)
	c += ((GameWorldGen._noise(seed_value, T_COAST_FINE, float(x) / 9.0, float(z) / 9.0) if block == null else block.noise(seed_value, T_COAST_FINE, x, z, 9.0)) - 0.5) * 2.0 * float(s["fine"])
	return minf(c, _inland(float(x), float(z)) - float(s["border_sea"]))


## The shore distance on every node of the coarse grid (built once for the world in force).
static func _coast_grid(seed_value: int) -> PackedFloat32Array:
	if _grid_built and _grid_seed == seed_value:
		return _grid
	var n := GameWorldGen.home_size()
	var step := int(cfg("rivers")["step"])
	var side := (n - 1) / step + 2
	var g := PackedFloat32Array()
	g.resize(side * side)
	for j in side:
		for i in side:
			g[j * side + i] = _coast_at(seed_value, mini(i * step, n - 1), mini(j * step, n - 1))
	_grid = g
	_grid_seed = seed_value
	_grid_built = true
	return g


## The shore distance at one point, worked out whole (see coast_c).
static func _coast_at(seed_value: int, x: int, z: int) -> float:
	var s := cfg("coast")
	var fx := float(x)
	var fz := float(z)
	var harbours := _harbours(seed_value)
	var cw := float(s["coast_warp"])
	var d0 := _inland(fx, fz)
	var cs := float(s["coast_warp_scale"])
	var d := _inland(fx + (GameWorldGen._fbm(seed_value, T_COAST_X, fx, fz, cs, 2) - 0.5) * 2.0 * cw, fz + (GameWorldGen._fbm(seed_value, T_COAST_Z, fx, fz, cs, 2) - 0.5) * 2.0 * cw)
	d = minf(d, d0)   # (the border itself never moves)
	var n := float(GameWorldGen.home_size() - 1)
	# a wider sea on some sides: each side's own keyed share of `side_extra`, blended by how near the side is
	var ds := [fx, fz, n - fx, n - fz]
	var wsum := 0.0
	var side := 0.0
	for i in 4:
		var w := exp(-float(ds[i]) / float(s["side_reach"]))
		wsum += w
		side += w * float(_sides[i])
	var inset := float(s["inset"]) + float(s["side_extra"]) * side / maxf(wsum, 1.0e-9)
	inset += (GameWorldGen._fbm(seed_value, T_BAY, fx, fz, float(s["bay_scale"]), int(s["bay_octaves"])) - 0.5) * 2.0 * float(s["bay_amp"])
	inset = maxf(inset, float(s["border_sea"]) + 2.0)
	for h in harbours:
		var dist := Vector2(fx - float(h[0]), fz - float(h[1])).length()
		var fall := 1.0 - smoothstep(float(s["harbour_near"]), float(s["harbour_reach"]), dist)
		if fall > 0.0:
			inset = maxf(inset, lerpf(inset, float(h[2]), fall))
	var c := d - inset
	var keep := float(s["keep"])
	var edge_cap := d0 - float(s["border_sea"])
	if c < edge_cap and c < keep + float(GameWorldGen.setting("anchor_radius")["town"]) + 1.0:   # (a place or a road can only hold the shore off this near it)
		var slope := float(s["keep_slope"])
		for a in GameWorldGen.zones_near(fx, fz, keep / slope + 8.0):
			var dist := Vector2(fx - float(a["x"]), fz - float(a["z"])).length()
			c = maxf(c, float(a["radius"]) + keep - maxf(dist - float(a["radius"]), 0.0) * slope)
		if c < float(s["road_keep"]):
			c = maxf(c, float(s["road_keep"]) - GameWorldGen.road_distance(fx, fz) * slope)
	return minf(c, edge_cap)


## The height of the land after the shore: under the shore it falls to the sea floor (the moat's own depth, `sea_floor` under the sea level,
## reached within `shelf` tiles), above it the land rises from the beach to its own height over `rise` tiles and is never under the sea.
static func shore_height(h: float, c: float) -> float:
	var s := cfg("coast")
	var sea := float(GameWorldGen.setting("sea_level"))
	if c < 0.0:
		return lerpf(sea - 0.6, sea - float(s["sea_floor"]), smoothstep(0.0, float(s["shelf"]), -c))
	return maxf(sea, lerpf(sea + 0.5, h, smoothstep(0.0, float(s["rise"]), c)))


## Whether a land tile is beach: within a few tiles of the shore (a keyed noise widens and narrows the strand) and low.
static func is_beach(seed_value: int, x: int, z: int, c: float, h: float) -> bool:
	var s := cfg("coast")
	if c < 0.0 or c >= float(s["beach_width"]) * 1.5:
		return false
	var w := float(s["beach_width"]) * (0.5 + GameWorldGen._noise(seed_value, T_BEACH, float(x) / 11.0, float(z) / 11.0))
	return c < w and h < float(GameWorldGen.setting("sea_level")) + float(s["beach_rise"])


## The land of a tile before rivers and lakes: [biome, height (float), shore distance c, nearest anchor {anchor, dist}]. `block` (here and
## below) is the GameLandBlock of a whole chunk being worked out: it only saves time.
static func dry(seed_value: int, x: int, z: int, block: GameLandBlock = null) -> Array:
	var fx := float(x)
	var fz := float(z)
	var near := GameWorldGen.nearest_anchor(fx, fz, block)
	var land := GameWorldGen.blend(seed_value, fx, fz, near, block)
	var hs := float(GameWorldGen.setting("height_scale"))
	var ho := int(GameWorldGen.setting("height_octaves"))
	var n := GameWorldGen._fbm(seed_value, 21, fx, fz, hs, ho) if block == null else block.fbm(seed_value, 21, x, z, hs, ho)
	var h: float = float(land["base"]) + (n - 0.5) * 2.0 * float(land["amp"])
	var a: Dictionary = near["anchor"]
	var r := float(a["radius"])
	if r > 0.0 and float(near["dist"]) < r * 2.0:
		var f := clampf((float(near["dist"]) - r) / r, 0.0, 1.0)
		f = f * f * (3.0 - 2.0 * f)
		h = lerpf(float(GameWorldGen.data()["biomes"][str(a["biome"])]["base"]), h, f)
	h = _graded(fx, fz, h, block)
	var c := coast_c(seed_value, x, z, block)
	h = _basin(seed_value, fx, fz, h, c, near, block)
	return [str(land["biome"]), shore_height(h, c), c, near]


## The land round every place with ground of its own (a town, a dungeon, a plot) is graded to it: it never rises or falls faster than
## `grade` a tile from the level of that ground (its biome's base) out to where the land meets it (`grade_reach` at most), so a place
## the seed sets among lower or higher land stands on a mound or in a hollow a walker can cross, never on a plateau ringed by cliffs.
static func _graded(fx: float, fz: float, h: float, block: GameLandBlock = null) -> float:
	var s := cfg("layout")
	var g := float(s["grade"])
	for a in GameWorldGen.zones_near(fx, fz, float(s["grade_reach"]), block):
		var r := float(a["radius"])
		if r <= 0.0:
			continue
		var lim := maxf(Vector2(fx - float(a["x"]), fz - float(a["z"])).length() - r, 0.0) * g
		var base := float(GameWorldGen.data()["biomes"][str(a["biome"])]["base"])
		h = base + clampf(h - base, -lim, lim)
	return h


static func _road_distance(fx: float, fz: float, block: GameLandBlock) -> float:
	return GameWorldGen.road_distance(fx, fz) if block == null else block.road_distance(GameWorldGen._road_index(), fx, fz)


## Where a keyed noise has a basin (`basin_from` up), the land is dug down by up to `basin_depth`, never by the sea, on a place's ground or
## under a road: the hollows lakes fill (the flood finds them).
static func _basin(seed_value: int, fx: float, fz: float, h: float, c: float, near: Dictionary, block: GameLandBlock = null) -> float:
	var rv := cfg("rivers")
	var b := smoothstep(float(rv["basin_from"]), float(rv["basin_from"]) + 0.2, GameWorldGen._fbm(seed_value, T_BASIN, fx, fz, float(rv["basin_scale"]), 2) if block == null else block.fbm(seed_value, T_BASIN, int(fx), int(fz), float(rv["basin_scale"]), 2))
	var pr := float(rv["pond_radius"])
	var dig := 0.0
	var lift := 0.0
	for p in _pond_spots(seed_value):
		var pd := Vector2(fx, fz).distance_to(p)
		if pd < pr + 6.0:
			lift = maxf(lift, 1.0 - smoothstep(pr, pr + 6.0, pd))
		if pd < pr:
			dig = maxf(dig, float(rv["pond_depth"]) * (1.0 - smoothstep(pr * 0.3, pr, pd)))
	if lift > 0.0:   # (a pond's rim stands `pond_rise` over the sea at least, so a swamp at the sea's level still holds one)
		h = lerpf(h, maxf(h, float(GameWorldGen.setting("sea_level")) + float(rv["pond_rise"])), lift) - dig
	b *= 1.0 - lift   # (no basin breaks a pond's rim)
	if b <= 0.0:
		return h
	var w: Dictionary = GameWorldGen.setting("water")
	var a: Dictionary = near["anchor"]
	b *= smoothstep(float(w["clear_inner"]) + float(a["radius"]), float(w["clear_outer"]) + float(a["radius"]) + 8.0, float(near["dist"]))
	b *= smoothstep(float(cfg("coast")["rise"]), float(cfg("coast")["rise"]) + 12.0, c)
	b *= 1.0 - smoothstep(float(rv["basin_top"]) - 10.0, float(rv["basin_top"]), h)
	if b <= 0.0:
		return h
	b *= smoothstep(float(rv["lake_road_keep"]) - 4.0, float(rv["lake_road_keep"]) + 4.0, _road_distance(fx, fz, block))
	return h - float(rv["basin_depth"]) * b


## The ponds of the world in force: beside each place whose biome is one of `pond_biomes` (a swamp has black water), a hollow of
## `pond_radius` dug like a basin, so the flood makes it a lake. It lies off the place's ground, the roads, the other places and the shore,
## in the first of 12 ways round the place from a keyed one where all that holds (out at one of three distances); none if nowhere does.
static func ponds(seed_value: int) -> Array:
	_pond_spots(seed_value)
	if _ponds_levelled:
		return _ponds
	# the level of each: the lowest of its rim (the land at its radius, before the pond), a little under
	var pr := float(cfg("rivers")["pond_radius"])
	for p in _ponds:
		var low := INF
		for k in 12:
			var e: Vector2 = (p[0] as Vector2) + Vector2.from_angle(TAU * float(k) / 12.0) * pr
			low = minf(low, float(dry(seed_value, int(e.x), int(e.y))[1]))
		p[1] = low - 0.5
	_ponds_levelled = true
	return _ponds


## Where the ponds of the world in force lie (their centres), worked out once.
static func _pond_spots(seed_value: int) -> Array:
	if _ponds_built and _ponds_seed == seed_value:
		return _spots
	var rv := cfg("rivers")
	var w: Dictionary = GameWorldGen.setting("water")
	var pr := float(rv["pond_radius"])
	var want: Array = rv["pond_biomes"]
	var out: Array = []
	var i := 0
	for a in GameWorldGen.anchors():
		i += 1
		if not (str(a["biome"]) in want):
			continue
		var at := Vector2(float(a["x"]), float(a["z"]))
		var turn := GameWorldGen._lat(seed_value, T_POND, i, 0) * TAU
		var found := false
		for ring in 3:
			var dist := float(a["radius"]) + float(w["clear_outer"]) + float(rv["step"]) + pr + 4.0 + float(ring) * 10.0   # (past the calm round the place)
			for k in 12:
				var p := at + Vector2.from_angle(turn + TAU * float(k) / 12.0) * dist
				if _pond_ok(seed_value, p, pr):
					out.append([p, 0.0])
					found = true
					break
			if found:
				break
	_ponds = out
	_spots = out.map(func(q: Array) -> Vector2: return q[0])
	_ponds_seed = seed_value
	_ponds_built = true
	_ponds_levelled = false
	return _spots


static func _pond_ok(seed_value: int, p: Vector2, pr: float) -> bool:
	var rv := cfg("rivers")
	var w: Dictionary = GameWorldGen.setting("water")
	if not GameWorldGen.in_home(int(p.x), int(p.y), int(pr) + 24):
		return false
	if GameWorldGen.road_distance(p.x, p.y) < float(rv["lake_road_keep"]) + pr + 4.0:
		return false
	if coast_c(seed_value, int(p.x), int(p.y)) < float(rv["lake_sea_keep"]) + pr:
		return false
	for z in GameWorldGen.zones_near(p.x, p.y, pr + float(w["clear_outer"]) + 40.0):
		if p.distance_to(Vector2(float(z["x"]), float(z["z"]))) < float(z["radius"]) + float(w["clear_outer"]) + pr + 4.0:
			return false
	return true


## A tile of the home map and its moat: [biome, height, body, lake depth], as GameWorldGen._compute_surface answers.
static func surface(seed_value: int, x: int, z: int, block: GameLandBlock = null) -> Array:
	var sea := int(GameWorldGen.setting("sea_level"))
	if not GameWorldGen.in_home(x, z):
		return ["ocean", sea - int(cfg("coast")["sea_floor"]), "sea", 0]   # the moat: the same ocean tile GameWorldGen.tile gives
	var land := dry(seed_value, x, z, block)
	var h: float = land[1]
	var c: float = land[2]
	var biome := str(land[0])
	var wet := water(seed_value, x, z, h, c, land[3], block)
	var final := clampi(int(round(float(wet[0]))), 0, int(GameWorldGen.setting("max_height")))
	var body := str(wet[1])
	if body == "" and final < sea:
		body = "sea"
	if body == "" and is_beach(seed_value, x, z, c, float(final)):
		var near: Dictionary = land[3]
		var a: Dictionary = near["anchor"]
		if float(near["dist"]) > float(a["radius"]) + float(GameWorldGen.setting("water")["clear_inner"]):
			biome = "coast"
	var depth := 0
	if body == "lake":   # (the bed's height and its depth add up to the lake's own level, the same on every tile of it: a flat water)
		depth = maxi(0, int(round(float(wet[0]) + float(wet[2]))) - final)
	return [biome, final, body, depth]


# ---------------------------------------------------------------- rivers and lakes

## Rivers, fords and lakes on a land tile of height `h` and shore distance `c`: [height, body, lake depth].
static func water(seed_value: int, x: int, z: int, h: float, c: float, near: Dictionary, block: GameLandBlock = null) -> Array:
	if c < 0.0:
		return [h, "", 0.0]
	var w: Dictionary = GameWorldGen.setting("water")
	var a: Dictionary = near["anchor"]
	var calm := smoothstep(float(w["clear_inner"]) + float(a["radius"]), float(w["clear_outer"]) + float(a["radius"]), float(near["dist"]))
	if calm <= 0.0:
		return [h, "", 0.0]
	var nt := net(seed_value)
	var sea := float(GameWorldGen.setting("sea_level"))
	var fx := float(x)
	var fz := float(z)
	var rv0 := cfg("rivers")
	for p in ponds(seed_value):   # (worked out by prepare before a worker asks)
		var pd := Vector2(fx, fz).distance_to(p[0])
		var reach := float(rv0["pond_radius"]) * 0.55 + (GameWorldGen._noise(seed_value, T_LAKE_EDGE, fx / 4.0, fz / 4.0) - 0.5) * 3.0
		if pd < reach and h < float(p[1]) - 0.3:
			return [h, "lake", float(p[1]) - h]
		if pd < float(rv0["pond_radius"]):   # (the rest of its hollow is its bank, over the water)
			h = maxf(h, float(p[1]) + 0.5)
	var lv := _lake_level(nt, x, z)
	if lv > 0.0 and h < lv - 0.3 and calm >= 1.0:
		if h < _lake_reach(seed_value, nt, x, z, lv) - 0.3 and c >= float(cfg("rivers")["lake_sea_keep"]) * 0.25:   # (and never at the sea's edge)
			if _road_distance(fx, fz, block) <= float(w["road_width"]):
				return [maxf(h, sea), "ford", 0.0]
			return [h, "lake", lv - h]
		h = maxf(h, sea + 1.0)   # (the rounded shore of a lake whose bed lies under the sea level: a bank, never a pool of sea inland)
	var q := _river_near(nt, fx, fz)
	if q.is_empty():
		return [h, "", 0.0]
	var rv := cfg("rivers")
	var half: float = float(q[2]) * calm
	var valley: float = half + float(rv["valley"]) * calm
	var dist: float = q[0]
	var level: float = q[1]
	if dist >= valley:
		return [h, "", 0.0]
	var out := h
	var body := ""
	if dist < half:
		out = level
		body = "river"
		if half <= float(rv["ford_half"]) and GameWorldGen._fbm(seed_value, T_FORD, fx, fz, float(w["ford_scale"]), 1) >= float(w["ford_threshold"]):
			body = "ford"
		elif _road_distance(fx, fz, block) <= float(w["road_width"]):
			body = "ford"   # a road crosses here: shallows to wade
		out = maxf(out, sea)
	else:
		var t := smoothstep(half, valley, dist)
		out = minf(h, lerpf(level + float(rv["bank"]), h, t))
		out = maxf(out, sea)
	return [out, body, 0.0]


## The level of the lake over a tile (from the lake nodes at the corners of its coarse cell), or -1.
static func _lake_level(nt: Dictionary, x: int, z: int) -> float:
	var step: int = nt["step"]
	var side: int = nt["side"]
	var lake: PackedFloat32Array = nt["lake"]
	var i := clampi(x / step, 0, side - 2)
	var j := clampi(z / step, 0, side - 2)
	return maxf(maxf(lake[j * side + i], lake[j * side + i + 1]), maxf(lake[(j + 1) * side + i], lake[(j + 1) * side + i + 1]))


## How high the water of a lake at level `lv` reaches over a tile: the level where every corner of its coarse cell reads the lake, falling
## by `lake_edge` towards a corner that does not (blended across the cell, with a keyed wobble of `lake_wobble`), so a lake on flat ground
## ends in a rounded shore inside the cell, not along the grid. The water itself stays at `lv`, flat.
static func _lake_reach(seed_value: int, nt: Dictionary, x: int, z: int, lv: float) -> float:
	var step: int = nt["step"]
	var side: int = nt["side"]
	var lake: PackedFloat32Array = nt["lake"]
	var i := clampi(x / step, 0, side - 2)
	var j := clampi(z / step, 0, side - 2)
	var c := [lake[j * side + i], lake[j * side + i + 1], lake[(j + 1) * side + i], lake[(j + 1) * side + i + 1]]
	if c.min() >= 0.0:
		return lv
	var rv := cfg("rivers")
	var low := lv - float(rv["lake_edge"])
	var tx := clampf((float(x) + 0.5 - float(i * step)) / float(step), 0.0, 1.0)
	var tz := clampf((float(z) + 0.5 - float(j * step)) / float(step), 0.0, 1.0)
	var v: Array = []
	for k in 4:
		v.append(lv if float(c[k]) >= 0.0 else low)
	var r := lerpf(lerpf(v[0], v[1], tx), lerpf(v[2], v[3], tx), tz)
	return r + (GameWorldGen._noise(seed_value, T_LAKE_EDGE, float(x) / 5.0, float(z) / 5.0) - 0.5) * 2.0 * float(rv["lake_wobble"])


## The nearest stretch of river to a point within its valley: [distance, water level there, half width there], or [].
static func _river_near(nt: Dictionary, fx: float, fz: float) -> Array:
	var bc: int = nt["bucket"]
	var bs: int = nt["bucket_side"]
	var bi := clampi(int(fx) / bc, 0, bs - 1)
	var bj := clampi(int(fz) / bc, 0, bs - 1)
	var list: PackedInt32Array = nt["buckets"][bj * bs + bi]
	if list.is_empty():
		return []
	var sx: PackedFloat32Array = nt["sx"]
	var sz: PackedFloat32Array = nt["sz"]
	var sl: PackedFloat32Array = nt["sl"]
	var sw: PackedFloat32Array = nt["sw"]
	var p := Vector2(fx, fz)
	var best := 1.0e9
	var lvl := 0.0
	var half := 0.0
	var under := 1.0e9   # the lowest water of the stretches whose own channel holds the point (where two rivers meet or run close)
	for k in list:
		var a := Vector2(sx[k], sz[k])
		var ab := Vector2(sx[k + 1], sz[k + 1]) - a
		var t := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 0.0001), 0.0, 1.0)
		var dd := p.distance_to(a + ab * t)
		var hw := lerpf(sw[k], sw[k + 1], t)
		if dd < hw:
			under = minf(under, lerpf(sl[k], sl[k + 1], t))
		if dd < best:
			best = dd
			lvl = lerpf(sl[k], sl[k + 1], t)
			half = hw
	return [best, minf(lvl, under), half]


## The rivers of the world in force: [{points: PackedVector2Array, levels: PackedFloat32Array, halves: PackedFloat32Array, end: "sea",
## "lake" or "river" (it joins another)}], from source to mouth.
static func rivers(seed_value: int) -> Array:
	return net(seed_value)["rivers"]


## The lakes of the world in force: [{level, nodes: [Vector2i tiles of its coarse nodes]}].
static func lakes(seed_value: int) -> Array:
	return net(seed_value)["lakes"]


## The river and lake net of a seed (built once for the world in force; GameWorldGen.prepare_threads builds it before any worker reads it).
static func net(seed_value: int) -> Dictionary:
	if not _net.is_empty() and _net_seed == seed_value:
		return _net
	_net = _build(seed_value)
	_net_seed = seed_value
	return _net


## A tiny binary heap of [key, value] pairs, the least key first (a tie: the lower value).
class Heap:
	var keys := PackedFloat64Array()
	var vals := PackedInt32Array()

	func size() -> int:
		return keys.size()

	func _less(i: int, j: int) -> bool:
		return keys[i] < keys[j] or (keys[i] == keys[j] and vals[i] < vals[j])

	func _swap(i: int, j: int) -> void:
		var k := keys[i]
		keys[i] = keys[j]
		keys[j] = k
		var v := vals[i]
		vals[i] = vals[j]
		vals[j] = v

	func push(k: float, v: int) -> void:
		keys.append(k)
		vals.append(v)
		var i := keys.size() - 1
		while i > 0:
			var p := (i - 1) >> 1
			if not _less(i, p):
				break
			_swap(i, p)
			i = p

	func pop() -> int:
		var top := vals[0]
		var last := keys.size() - 1
		keys[0] = keys[last]
		vals[0] = vals[last]
		keys.resize(last)
		vals.resize(last)
		var i := 0
		while true:
			var l := 2 * i + 1
			var r := l + 1
			var m := i
			if l < last and _less(l, m):
				m = l
			if r < last and _less(r, m):
				m = r
			if m == i:
				break
			_swap(i, m)
			i = m
		return top


static func _build(seed_value: int) -> Dictionary:
	var rv := cfg("rivers")
	var w: Dictionary = GameWorldGen.setting("water")
	var sea := float(GameWorldGen.setting("sea_level"))
	var n := GameWorldGen.home_size()
	var step := int(rv["step"])
	var side := (n - 1) / step + 2
	var cnt := side * side
	var h0 := PackedFloat32Array()
	h0.resize(cnt)
	var route := PackedFloat32Array()
	route.resize(cnt)
	var placed := PackedByteArray()   # 1 where a place's calm reaches the node
	placed.resize(cnt)
	var kind := PackedByteArray()   # 0 land, 1 sea (an outlet)
	kind.resize(cnt)
	var shore := PackedFloat32Array()   # how far in from the shore each node is
	shore.resize(cnt)
	var nodes: Array = []           # the tile of each node
	nodes.resize(cnt)
	for j in side:
		for i in side:
			var k := j * side + i
			var x := mini(i * step, n - 1)
			var z := mini(j * step, n - 1)
			nodes[k] = Vector2i(x, z)
			var land := dry(seed_value, x, z)
			var h: float = land[1]
			h0[k] = h
			shore[k] = float(land[2])
			var near: Dictionary = land[3]
			var a: Dictionary = near["anchor"]
			var calm := smoothstep(float(w["clear_inner"]) + float(a["radius"]), float(w["clear_outer"]) + float(a["radius"]) + float(step), float(near["dist"]))
			placed[k] = 1 if calm < 1.0 else 0
			route[k] = h + float(rv["place_rise"]) * (1.0 - calm) + (GameWorldGen._fbm(seed_value, T_ROUTE, float(x), float(z), float(rv["route_scale"]), 2) - 0.5) * 2.0 * float(rv["route_noise"])
			if float(land[2]) < 0.0 or i == 0 or j == 0 or i == side - 1 or j == side - 1:
				kind[k] = 1
	# The flood: from every outlet up, each node reached from the neighbour that floods it first (its water runs there).
	var fill := PackedFloat32Array()
	fill.resize(cnt)
	var down := PackedInt32Array()
	down.resize(cnt)
	down.fill(-1)
	var done := PackedByteArray()
	done.resize(cnt)
	var order := PackedInt32Array()   # nodes from the lowest flooded to the highest (downstream before upstream)
	var heap := Heap.new()
	for k in cnt:
		if kind[k] == 1:
			fill[k] = minf(route[k], sea)
			done[k] = 1
			heap.push(fill[k], k)
	var eps := 0.001
	while heap.size() > 0:
		var k := heap.pop()
		order.append(k)
		var i := k % side
		var j := k / side
		for dj in range(-1, 2):
			for di in range(-1, 2):
				if di == 0 and dj == 0:
					continue
				var ni := i + di
				var nj := j + dj
				if ni < 0 or nj < 0 or ni >= side or nj >= side:
					continue
				var m := nj * side + ni
				if done[m] == 1:
					continue
				done[m] = 1
				fill[m] = maxf(route[m], fill[k] + eps)
				down[m] = k
				heap.push(fill[m], m)
	# Lakes: the basins the flood filled, deep and wide enough, clear of the roads and the places.
	var lake := PackedFloat32Array()
	lake.resize(cnt)
	lake.fill(-1.0)
	var seen := PackedByteArray()
	seen.resize(cnt)
	var lakes: Array = []
	var found: Array = []   # the basins that may hold a lake: {level, ks (the nodes under it)}
	for k0 in cnt:
		if seen[k0] == 1 or kind[k0] == 1 or fill[k0] - route[k0] < float(rv["lake_eps"]):
			continue
		var comp: Array = [k0]
		seen[k0] = 1
		var head := 0
		while head < comp.size():
			var k: int = comp[head]
			head += 1
			var i := k % side
			var j := k / side
			for dj in range(-1, 2):
				for di in range(-1, 2):
					var ni := i + di
					var nj := j + dj
					if ni < 0 or nj < 0 or ni >= side or nj >= side:
						continue
					var m := nj * side + ni
					if seen[m] == 0 and kind[m] == 0 and fill[m] - route[m] >= float(rv["lake_eps"]):
						seen[m] = 1
						comp.append(m)
		var deepest := 0.0
		var level := 1.0e9
		for k in comp:
			level = minf(level, fill[k])
		var under := 0   # (nodes whose own ground, not the noisy route, lies under the water)
		for k in comp:
			deepest = maxf(deepest, level - h0[k])
			if level - h0[k] > 0.5:
				under += 1
		var ok := under >= int(rv["lake_nodes"])
		for k in comp:
			if placed[k] == 1:
				ok = false   # (it reaches a place's ground)
			var t: Vector2i = nodes[k]
			if ok and GameWorldGen.road_distance(float(t.x), float(t.y)) < float(rv["lake_road_keep"]):
				ok = false
			if shore[k] < float(rv["lake_sea_keep"]):
				ok = false   # (a hollow by the shore opens to the sea: no lake beside it)
		if not ok or deepest < float(rv["lake_depth"]) or level < sea or level >= float(w["lake_land_max"]):   # (a lake lies on low ground)
			continue
		var under_ks: Array = []
		for k in comp:
			if level - h0[k] > 0.5:   # (a node of the basin whose ground stands at the water is its shore: a river runs on through it)
				under_ks.append(k)
		found.append({"level": level, "ks": under_ks, "comp": comp})
	# The largest first, while the lakes stay within `lake_share` of the land (the largest always): the rest drain as rivers.
	var land_nodes := 0
	for k in cnt:
		if kind[k] == 0:
			land_nodes += 1
	found.sort_custom(func(p: Dictionary, q: Dictionary) -> bool: return p["ks"].size() > q["ks"].size() or (p["ks"].size() == q["ks"].size() and int(p["ks"][0]) < int(q["ks"][0])))
	var wet_nodes := 0
	var basin := PackedFloat32Array()   # each kept lake's level on every node of the basin the flood filled (its shore nodes too), else -1
	basin.resize(cnt)
	basin.fill(-1.0)
	for f in found:
		if not lakes.is_empty() and float(wet_nodes + f["ks"].size()) > float(rv["lake_share"]) * float(land_nodes):
			continue
		wet_nodes += f["ks"].size()
		var tiles: Array = []
		for k in f["ks"]:
			lake[k] = float(f["level"])
			tiles.append(nodes[k])
		for k in f["comp"]:
			basin[k] = float(f["level"])
		lakes.append({"level": float(f["level"]), "nodes": tiles})
	# How much water each node gathers (itself and all above it) and the highest ground above it.
	var acc := PackedFloat32Array()
	acc.resize(cnt)
	var high := PackedFloat32Array()
	high.resize(cnt)
	for k in cnt:
		acc[k] = 1.0
		high[k] = h0[k]
	for oi in range(order.size() - 1, -1, -1):
		var k := order[oi]
		var dk := down[k]
		if dk >= 0:
			acc[dk] += acc[k]
			high[dk] = maxf(high[dk], high[k])
	# Rivers: land nodes off the lakes that gather `acc_min` from ground as high as `head_min`; fewer than `min_rivers` lowers the bar.
	var is_river := PackedByteArray()
	is_river.resize(cnt)
	var bar := float(rv["acc_min"])
	for attempt in 6:
		var count := 0
		for k in cnt:
			is_river[k] = 1 if kind[k] == 0 and lake[k] < 0.0 and acc[k] >= bar and high[k] >= float(rv["head_min"]) else 0
		for k in cnt:
			if is_river[k] == 1 and not _has_up(k, side, down, is_river):
				count += 1
		if count >= int(rv["min_rivers"]):
			break
		bar *= 0.7
	# Springs: a head reaches on up its wettest feeder while that still gathers `spring` of the bar, so rivers rise in the hills.
	var spring := PackedByteArray()
	spring.resize(cnt)
	for k in cnt:
		if is_river[k] == 1 and not _has_up(k, side, down, is_river):
			var cur := k
			for g in int(rv["spring_len"]):
				var up := _wettest_up(cur, side, down, acc)
				if up < 0 or acc[up] < bar * float(rv["spring"]) or kind[up] == 1 or lake[up] >= 0.0:
					break
				is_river[up] = 1
				spring[up] = 1
				cur = up
	# Water levels: down from each source the lowest ground so far (a river cuts its bed), then up from each mouth never below what lies below.
	var low := PackedFloat32Array()
	low.resize(cnt)
	for k in cnt:
		low[k] = h0[k]
	for oi in range(order.size() - 1, -1, -1):
		var k := order[oi]
		var dk := down[k]
		if is_river[k] == 1 and dk >= 0 and is_river[dk] == 1:
			low[dk] = minf(low[dk], low[k])
	var lvl := PackedFloat32Array()
	lvl.resize(cnt)
	for oi in order.size():
		var k := order[oi]
		if is_river[k] == 0:
			lvl[k] = lake[k] if lake[k] >= 0.0 else sea
			continue
		var dk := down[k]
		var base := sea
		if dk >= 0:
			base = lvl[dk] if is_river[dk] == 1 else (lake[dk] if lake[dk] >= 0.0 else sea)
		lvl[k] = maxf(maxf(low[k], base), sea)
	# The polylines: from each head (the highest first) down to a lake, the sea or the river it joins.
	var heads: Array = []
	for k in cnt:
		if is_river[k] == 1 and not _has_up(k, side, down, is_river):
			heads.append(k)
	heads.sort_custom(func(p: int, q: int) -> bool: return high[p] > high[q] if high[p] != high[q] else p < q)
	var visited := PackedByteArray()
	visited.resize(cnt)
	var rivers: Array = []
	var span := float(rv["acc_full"]) - bar
	for hk in heads:
		var path: Array = []
		var from_lake := _lake_feeder(hk, side, down, lake)
		if from_lake >= 0:
			path.append(from_lake)
		var cur: int = hk
		var end := "sea"
		while true:
			path.append(cur)
			if is_river[cur] == 0:
				end = "lake" if lake[cur] >= 0.0 else "sea"
				break
			if visited[cur] == 1:
				end = "river"
				break
			visited[cur] = 1
			var dk := down[cur]
			if dk < 0:
				break
			cur = dk
		if path.size() < 2:
			continue
		var pts := PackedVector2Array()
		var lv := PackedFloat32Array()
		var hw := PackedFloat32Array()
		for k in path:
			var t: Vector2i = nodes[k]
			pts.append(Vector2(t))
			lv.append(lvl[k])
			var f := clampf((acc[k] - bar) / maxf(span, 1.0), 0.0, 1.0)
			var half := lerpf(float(rv["min_half"]), float(rv["max_half"]), sqrt(f))
			if spring[k] == 1:
				half = float(rv["min_half"]) * float(rv["spring_half"])
			hw.append(half)
		if lake[path[0]] >= 0.0 and hw.size() > 1:
			hw[0] = hw[1]
		if is_river[path[path.size() - 1]] == 0 and hw.size() > 1:
			hw[hw.size() - 1] = hw[hw.size() - 2]
		var shaped := _shape(seed_value, rivers.size(), pts, lv, hw, rv)
		shaped["end"] = end
		rivers.append(shaped)
	# A tile reads the lake level of the basin nodes round its cell (its shore nodes too) and of the ring just past them, so a shore follows
	# the lie of the land, not the grid; no further, where the land below the level is the valley the lake spills into, not the lake; and
	# never near the sea.
	var look := lake.duplicate()
	for k in cnt:
		if basin[k] < 0.0:
			continue
		var i := k % side
		var j := k / side
		for dj in range(-1, 2):
			for di in range(-1, 2):
				var ni := i + di
				var nj := j + dj
				var m := nj * side + ni
				if ni >= 0 and nj >= 0 and ni < side and nj < side and kind[m] == 0 and placed[m] == 0 and shore[m] >= float(rv["lake_sea_keep"]) * 0.5:
					look[m] = maxf(look[m], basin[k])
	return _index_net(rivers, lakes, look, step, side, rv, n)


## Whether a river node has a river node running into it.
static func _has_up(k: int, side: int, down: PackedInt32Array, is_river: PackedByteArray) -> bool:
	var i := k % side
	var j := k / side
	for dj in range(-1, 2):
		for di in range(-1, 2):
			var ni := i + di
			var nj := j + dj
			if (di != 0 or dj != 0) and ni >= 0 and nj >= 0 and ni < side and nj < side:
				var m := nj * side + ni
				if down[m] == k and is_river[m] == 1:
					return true
	return false


## The neighbour running into a node that gathers the most water (-1 for none).
static func _wettest_up(k: int, side: int, down: PackedInt32Array, acc: PackedFloat32Array) -> int:
	var i := k % side
	var j := k / side
	var best := -1
	for dj in range(-1, 2):
		for di in range(-1, 2):
			var ni := i + di
			var nj := j + dj
			if (di != 0 or dj != 0) and ni >= 0 and nj >= 0 and ni < side and nj < side:
				var m := nj * side + ni
				if down[m] == k and (best < 0 or acc[m] > acc[best]):
					best = m
	return best


## The lake node a river head flows out of (-1 when it rises on dry ground).
static func _lake_feeder(k: int, side: int, down: PackedInt32Array, lake: PackedFloat32Array) -> int:
	var i := k % side
	var j := k / side
	for dj in range(-1, 2):
		for di in range(-1, 2):
			var ni := i + di
			var nj := j + dj
			if (di != 0 or dj != 0) and ni >= 0 and nj >= 0 and ni < side and nj < side:
				var m := nj * side + ni
				if down[m] == k and lake[m] >= 0.0:
					return m
	return -1


## A river's coarse path made natural: smoothed (Chaikin, its ends kept) and bent along its length by a keyed meander that fades at its ends.
static func _shape(seed_value: int, id: int, pts: PackedVector2Array, lv: PackedFloat32Array, hw: PackedFloat32Array, rv: Dictionary) -> Dictionary:
	var p := pts
	var l := lv
	var w := hw
	for it in int(rv["smooth"]):
		var np := PackedVector2Array([p[0]])
		var nl := PackedFloat32Array([l[0]])
		var nw := PackedFloat32Array([w[0]])
		for i in p.size() - 1:
			for f in [0.25, 0.75]:
				np.append(p[i].lerp(p[i + 1], f))
				nl.append(lerpf(l[i], l[i + 1], f))
				nw.append(lerpf(w[i], w[i + 1], f))
		np.append(p[p.size() - 1])
		nl.append(l[l.size() - 1])
		nw.append(w[w.size() - 1])
		p = np
		l = nl
		w = nw
	var total := 0.0
	var along := PackedFloat32Array([0.0])
	for i in range(1, p.size()):
		total += p[i].distance_to(p[i - 1])
		along.append(total)
	var amp := float(rv["meander"])
	var wave := float(rv["meander_wave"])
	var out := PackedVector2Array()
	for i in p.size():
		var a := p[maxi(i - 1, 0)]
		var b := p[mini(i + 1, p.size() - 1)]
		var nrm := (b - a).orthogonal().normalized()
		var s := along[i]
		var fade := smoothstep(0.0, wave * 0.6, s) * smoothstep(0.0, wave * 0.6, total - s)
		var off := (GameWorldGen._fbm(seed_value, T_MEANDER, s / wave * 40.0, float(id) * 97.0, 40.0, 3) - 0.5) * 2.0 * amp * fade
		out.append(p[i] + nrm * off)
	for i in range(1, l.size()):
		l[i] = minf(l[i], l[i - 1])   # (never up downstream, whatever the rounding of the smoothing)
	return {"points": out, "levels": l, "halves": w}


## Packs the rivers into flat arrays of segments and buckets them (`bucket` tiles a side) by every bucket their valley reaches.
static func _index_net(rivers: Array, lakes: Array, lake: PackedFloat32Array, step: int, side: int, rv: Dictionary, n: int) -> Dictionary:
	var sx := PackedFloat32Array()
	var sz := PackedFloat32Array()
	var sl := PackedFloat32Array()
	var sw := PackedFloat32Array()
	var starts: Array = []   # the first point of each segment, as an index into the flat arrays
	for r in rivers:
		var p: PackedVector2Array = r["points"]
		var first := sx.size()
		for i in p.size():
			sx.append(p[i].x)
			sz.append(p[i].y)
			sl.append(float(r["levels"][i]))
			sw.append(float(r["halves"][i]))
		for i in p.size() - 1:
			starts.append(first + i)
	var bc := int(rv["bucket"])
	var bs := (n + bc - 1) / bc
	var buckets: Array = []
	buckets.resize(bs * bs)
	for i in buckets.size():
		buckets[i] = PackedInt32Array()
	var reach := float(rv["max_half"]) + float(rv["valley"]) + 1.0
	for k in starts:
		var lo := Vector2(minf(sx[k], sx[k + 1]) - reach, minf(sz[k], sz[k + 1]) - reach)
		var hi := Vector2(maxf(sx[k], sx[k + 1]) + reach, maxf(sz[k], sz[k + 1]) + reach)
		for bj in range(clampi(int(floor(lo.y)) / bc, 0, bs - 1), clampi(int(floor(hi.y)) / bc, 0, bs - 1) + 1):
			for bi in range(clampi(int(floor(lo.x)) / bc, 0, bs - 1), clampi(int(floor(hi.x)) / bc, 0, bs - 1) + 1):
				var list: PackedInt32Array = buckets[bj * bs + bi]
				list.append(k)
				buckets[bj * bs + bi] = list
	return {"rivers": rivers, "lakes": lakes, "lake": lake, "step": step, "side": side, "sx": sx, "sz": sz, "sl": sl, "sw": sw,
		"bucket": bc, "bucket_side": bs, "buckets": buckets}


static func validate(s: Dictionary) -> Array:
	var bad: Array = []
	if not s.has("home") or typeof(s["home"]) != TYPE_DICTIONARY:
		return ["worldgen.json: settings.home is missing"]
	var keys := {
		"layout": ["edge", "warp", "warp_scale", "jitter", "gap", "town_gap", "towns_apart", "road_spread", "relax", "grade", "grade_reach", "spot_keep", "spot_clear", "spot_search", "spot_step"],
		"coast": ["corner", "fine", "keep_slope", "coast_warp", "coast_warp_scale", "inset", "side_extra", "side_reach", "bay_amp", "bay_scale", "bay_octaves", "border_sea", "harbour_gap", "harbour_near", "harbour_reach", "keep", "road_keep", "sea_floor", "shelf", "rise", "beach_width", "beach_rise"],
		"rivers": ["step", "basin_from", "basin_scale", "basin_depth", "basin_top", "place_rise", "route_noise", "route_scale", "lake_eps", "lake_nodes", "lake_depth", "lake_road_keep", "lake_sea_keep", "lake_share", "lake_edge", "lake_wobble", "pond_radius", "pond_depth", "pond_rise", "acc_min", "acc_full", "head_min", "min_rivers", "spring", "spring_len", "spring_half", "min_half", "max_half", "valley", "bank", "ford_half", "smooth", "meander", "meander_wave", "bucket"],
	}
	for block in keys:
		if not s["home"].has(block) or typeof(s["home"][block]) != TYPE_DICTIONARY:
			bad.append("worldgen.json: settings.home.%s is missing" % block)
			continue
		for k in keys[block]:
			if not s["home"][block].has(k) or not (typeof(s["home"][block][k]) in [TYPE_INT, TYPE_FLOAT]):
				bad.append("worldgen.json: settings.home.%s.%s is missing or not a number" % [block, k])
	if s["home"].has("rivers") and typeof(s["home"]["rivers"]) == TYPE_DICTIONARY:
		var pb: Variant = s["home"]["rivers"].get("pond_biomes")
		if typeof(pb) != TYPE_ARRAY:
			bad.append("worldgen.json: settings.home.rivers.pond_biomes must be a list of surface biomes")
		else:
			for b in pb:
				if not GameWorldGen.data()["biomes"].has(str(b)):
					bad.append("worldgen.json: settings.home.rivers.pond_biomes names %s, which is no surface biome" % str(b))
	if not bad.is_empty():
		return bad
	var l: Dictionary = s["home"]["layout"]
	var c: Dictionary = s["home"]["coast"]
	var r: Dictionary = s["home"]["rivers"]
	var half := float(s["scale"]) * float(s["map_size"]) * 0.5
	if float(l["edge"]) < float(c["border_sea"]) + float(c["keep"]) + 4.0 or float(l["edge"]) >= half * 0.6:
		bad.append("worldgen.json: settings.home.layout.edge must leave room for the coast (border_sea + keep + 4) and be under a third of the map")
	if float(c["rise"]) > float(c["keep"]) or float(c["beach_width"]) * 1.5 > float(c["keep"]):
		bad.append("worldgen.json: settings.home.coast rise and beach_width must stay inside keep (a place's ground stays flat and its own biome)")
	if float(c["sea_floor"]) < 1.0 or float(c["shelf"]) <= 0.0 or float(c["shelf"]) > float(c["border_sea"]):
		bad.append("worldgen.json: settings.home.coast needs a sea_floor of 1 or more and a shelf above 0, at most border_sea (the border meets the moat's ocean)")
	if int(r["step"]) < 4 or int(r["step"]) > 32 or int(r["bucket"]) < 8 or int(r["smooth"]) < 0 or int(r["smooth"]) > 4:
		bad.append("worldgen.json: settings.home.rivers step must be 4 to 32, bucket 8 or more and smooth 0 to 4")
	if float(r["min_half"]) <= 0.4 or float(r["max_half"]) < float(r["min_half"]) or float(r["acc_full"]) <= float(r["acc_min"]) or int(r["min_rivers"]) < 1:
		bad.append("worldgen.json: settings.home.rivers needs min_half above 0.4, max_half at least min_half, acc_full above acc_min and min_rivers 1 or more")
	if float(l["towns_apart"]) < 0.0 or float(l["towns_apart"]) > half:   # (four towns further apart than that do not fit)
		bad.append("worldgen.json: settings.home.layout.towns_apart must be 0 to half the map")
	if float(l["grade"]) < 0.5 or float(l["grade"]) > 2.0 or float(l["grade_reach"]) < 8.0 or float(l["grade_reach"]) > 128.0:
		bad.append("worldgen.json: settings.home.layout grade must be 0.5 to 2 (a walker climbs 2 a tile) and grade_reach 8 to 128")
	if float(l["spot_keep"]) < 0.0 or float(l["spot_clear"]) < 0.0 or int(l["spot_step"]) < 1 or int(l["spot_search"]) < int(l["spot_step"]) or int(l["spot_search"]) > half:
		bad.append("worldgen.json: settings.home.layout spot_keep and spot_clear must be 0 or more, spot_step 1 or more and spot_search from spot_step to half the map")
	if float(r["meander"]) < 0.0 or float(r["meander"]) > float(r["step"]) or float(r["meander_wave"]) <= 0.0:
		bad.append("worldgen.json: settings.home.rivers meander must be 0 to step, meander_wave above 0")
	return bad
