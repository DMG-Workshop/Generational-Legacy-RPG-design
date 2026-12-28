## The layout of a town of a new game (data/world/town_plans.json; core, no UI). Since town plans came in, every town, the home map's four
## and every far town, is laid out afresh from keyed hashes of the seed and the town: a street pattern (`style`: a grid, streets radiating
## from a round square, a high street with back lanes, or rings round a hill), a wall of its own shape and size with gates where the roads
## come in, a market square at the anchor and the buildings along the streets, each with its door on a street or a short lane to one. A
## city is bigger than a town. `make` is a pure function of its arguments (it reads only the data, so a worker thread may call it once
## `data()` is loaded); the result is in offsets from the anchor. Old saves (GameDynasty.town_gen 0) never come here: their towns are the
## authored ones of towns.json, spaces.json and walls.json, exactly as before.
##
## `use(seed, gen)` says which world the home towns belong to (the dynasty's seed and its town_gen); `active()` is whether the home towns are
## planned, and `home(place)` is a home town's plan, worked out from its anchor and the roads that leave it as GameWorldGen has them now
## (the WORLD side may move places and roads per seed: the plan follows). GameTown, GameWalls and GameSpaces read it.
class_name GameTownPlan
extends RefCounted

const PATH := "res://data/world/town_plans.json"
## The town plans' generation a new game gets (GameDynasty.town_gen). Each is frozen once a save may hold it: a change to how a town is
## laid out (where its wall, gates, streets, buildings or mast stand) is a new generation, the old one kept as it was for the saves that
## have it (tests/test_game_town_plans.gd pins a digest of each). 1: the first plans (gates on the side a road leaves by, a far town's mast
## by its square), as games founded from #292 to #297 have them; 2: gates where the roads cross the wall, no gate with no road on water,
## a far town's mast at one of `mast_spots`; 3: the towns as 2 lays them, and far roads that can be walked (GameFarPlaces.ROADS_GEN: the
## far land along a new game's roads, not its towns, differs from a generation 2 save's); 4: wall shapes by their `weight_4` where they have
## one (more towns with square walls).
const CURRENT := 4

# what a cell of the plan's grid holds
const OUT := 0       # outside the wall
const FREE := 1      # open ground inside, buildable
const WALL := 2      # the wall (towers, jambs, a gate's passage)
const STREET := 3    # a street, square, lane or doorstep: kept open
const BODY := 4      # a building
const KEEP := 5      # open, never built on (the wall's inner lane, a reserved tile such as a mast)

const SIDES := {"n": Vector2i(0, -1), "e": Vector2i(1, 0), "s": Vector2i(0, 1), "w": Vector2i(-1, 0)}
const SIDE_ORDER := ["e", "s", "w", "n"]

static var _cache: Dictionary = {}
## Tools only (map dumps): a plan keeps its grid, and a failed plan the buildings it got, in the result.
static var debug := false
static var _seed := 0
static var _gen := 0
static var _home: Dictionary = {}        # place -> plan (offsets)
static var _anchor_ref: Array = []       # the anchors the home plans were made from (a new list: made again)


static func data() -> Dictionary:
	if _cache.is_empty():
		_cache = GameData.load_json(PATH)
	return _cache


static func setting(key: String) -> Variant:
	return data()["settings"][key]


# ---------------------------------------------------------------- which world

## Says which world the home towns are of: the dynasty's seed and its `town_gen` (0: the authored towns, as old saves have them).
## Everything worked out from the old choice is let go when it changes.
static func use(seed_value: int, gen: int) -> void:
	var g := clampi(gen, 0, CURRENT)
	if g == _gen and (g == 0 or seed_value == _seed):
		return
	_seed = seed_value
	_gen = g
	reset()


## The seed and generation in use.
static func gen_now() -> int:
	return _gen


static func seed_now() -> int:
	return _seed


## Whether the home towns are planned (a game founded with town plans).
static func active() -> bool:
	return _gen >= 1


## Lets every plan and everything built from them go (the places moved, a new world, a test).
static func reset() -> void:
	_home = {}
	_anchor_ref = []
	GameTown.reset_layout()
	GameWalls.reset()
	GameSpaces.reset_layout()
	GameRoads.reset_posts()
	GameVillagers.reset_layout()
	GameNightLife.reset_layout()


## Lets the plans go when the places moved under them (a new list of anchors from GameWorldGen). Cheap: only active plans look.
static func sync() -> void:
	if _gen < 1 or _anchor_ref.is_empty():
		return
	if not is_same(GameWorldGen.anchors(), _anchor_ref):
		reset()


## Whether a home place is a city (bigger, more gates, more houses).
static func is_city_home(place: String) -> bool:
	return place in (setting("cities") as Array)


## The plan of a home town (offsets from its anchor), or {} when the towns are not planned, the place is no town or (never seen) no try
## found room for every service.
static func home(place: String) -> Dictionary:
	if not active():
		return {}
	sync()
	if _home.has(place):
		return _home[place]
	var a := GameWorldGen.anchor(place)
	if a.is_empty() or str(a["type"]) != "town":
		return {}
	if _anchor_ref.is_empty():
		_anchor_ref = GameWorldGen.anchors()
	return _keep_home(place, _home_work(place, false).call())


static func _keep_home(place: String, p: Dictionary) -> Dictionary:
	if not bool(p["ok"]):
		p = {}   # no room for every service on any try (never seen; the tests try many seeds): the town keeps its authored layout
	_home[place] = p
	return p


## The making of a home town's plan, ready to call: everything it asks of the world is read here. With `apart` it may be called on a worker
## (once GameWorldGen.prepare_threads has run): the land is then worked out for it alone, the same answers from the same seed.
static func _home_work(place: String, apart: bool) -> Callable:
	GameData.load_all()
	var a := GameWorldGen.anchor(place)
	var ax := int(a["x"])
	var az := int(a["z"])
	var sd := GameWorldGen.world_seed() if GameWorldGen.world_gen() >= 1 else _seed   # (the land of the world in force: asking another seed's would switch the world under the plan)
	var dry := func(t: Vector2i) -> bool: return not GameWorldGen.water_at(sd, ax + t.x, az + t.y)   # (a gate with no road opens on dry ground)
	if apart:
		dry = func(t: Vector2i) -> bool: return not GameWorldGen.is_water(str(GameWorldGen._compute_surface(sd, ax + t.x, az + t.y)[2]))
	return make.bind(_seed, place, road_angles(place), GameWorld.place(place).get("services", []).duplicate(), place == str(GameData.world["start"]), is_city_home(place), _reserve(place), dry, _gen)


## Starts the plans of the home towns that are not made yet on workers, side by side: {place: GameChunkStream.Job}, for `take_homes`. {} when
## there is nothing to plan or no worker to be had (they are then made when they are asked for, as ever).
static func start_homes() -> Dictionary:
	var jobs := {}
	if not active():
		return jobs
	sync()
	data()
	GameTown.data()
	GameWalls.data()
	warm()
	for a in GameWorldGen.anchors():
		var place := str(a["id"])
		if str(a["type"]) != "town" or _home.has(place):
			continue
		var work := _home_work(place, true)
		var job := GameChunkStream.side(func(_j: GameChunkStream.Job) -> Array: return [work.call()])
		if job != null:
			jobs[place] = job
	return jobs


## Takes the plans `start_homes` has finished (never waits) and returns how many are still being made. One whose world has been changed
## under it is dropped.
static func take_homes(jobs: Dictionary, seed_value: int, gen: int) -> int:
	for place in jobs.keys():
		var job: GameChunkStream.Job = jobs[place]
		if not GameChunkStream.side_done(job):
			continue
		jobs.erase(place)
		if active() and seed_value == _seed and gen == _gen and not job._stop and not job.values.is_empty():
			sync()
			if _anchor_ref.is_empty():
				_anchor_ref = GameWorldGen.anchors()
			if not _home.has(place):
				_keep_home(place, job.values[0])
	return jobs.size()


## The tiles a home town's plan keeps open (offsets from its anchor): its mooring mast and the tile beside it where the heir is set down.
static func _reserve(place: String) -> Array:
	var out: Array = []
	var mast: Variant = GameAirship.data()["masts"].get(place)
	if typeof(mast) == TYPE_ARRAY and (mast as Array).size() == 2:
		var m := Vector2i(int(mast[0]), int(mast[1]))
		var arr: Array = GameAirship.data()["settings"]["arrive"]
		out.append(m)
		out.append(m + Vector2i(int(arr[0]), int(arr[1])))
	return out


## The tiles of the map a planned home town keeps open for what moors there (`_reserve`), so its market keeps off them too: [] when the
## towns are not planned (an old save's authored towns are as they were).
static func kept_open(place: String) -> Array:
	var a := GameWorldGen.anchor(place)
	if not active() or a.is_empty():
		return []
	return _reserve(place).map(func(t: Vector2i) -> Vector2i: return t + Vector2i(int(a["x"]), int(a["z"])))


## The angles (degrees, 0 east, 90 south) of the roads that leave a home place, as GameWorldGen has its roads now (either end).
static func road_angles(place: String) -> Array:
	var a := GameWorldGen.anchor(place)
	var out: Array = []
	if a.is_empty():
		return out
	var ax := float(a["x"])
	var az := float(a["z"])
	for r in GameWorldGen.roads():
		var other := Vector2.INF
		if is_equal_approx(float(r[0]), ax) and is_equal_approx(float(r[1]), az):
			other = Vector2(float(r[2]), float(r[3]))
		elif is_equal_approx(float(r[2]), ax) and is_equal_approx(float(r[3]), az):
			other = Vector2(float(r[0]), float(r[1]))
		if other != Vector2.INF and other != Vector2(ax, az):
			out.append(rad_to_deg(atan2(other.y - az, other.x - ax)))
	return out


## The angles of the roads leaving the point (x, z) among a list of road lines [ax, az, bx, bz] (a far block's).
static func angles_from(x: float, z: float, roads: Array) -> Array:
	var out: Array = []
	for r in roads:
		var other := Vector2.INF
		if is_equal_approx(float(r[0]), x) and is_equal_approx(float(r[1]), z):
			other = Vector2(float(r[2]), float(r[3]))
		elif is_equal_approx(float(r[2]), x) and is_equal_approx(float(r[3]), z):
			other = Vector2(float(r[0]), float(r[1]))
		if other != Vector2.INF and other != Vector2(x, z):
			out.append(rad_to_deg(atan2(other.y - z, other.x - x)))
	return out


# ---------------------------------------------------------------- keyed numbers

## A number in [0, 1) from the seed, the town and the tags: never the dynasty's dice.
static func _u(seed_value: int, key: String, tag: String, a: int = 0, b: int = 0) -> float:
	return float(absi(hash([seed_value, "town_plan", key, tag, a, b])) % 1000003) / 1000003.0


static func _range(seed_value: int, key: String, tag: String, span: Array) -> float:
	return lerpf(float(span[0]), float(span[1]), _u(seed_value, key, tag))


static func _irange(seed_value: int, key: String, tag: String, span: Array) -> int:
	var lo := int(span[0])
	var hi := int(span[1])
	return lo + mini(int(_u(seed_value, key, tag) * float(hi - lo + 1)), hi - lo)


static func _weighted(seed_value: int, key: String, tag: String, table: Dictionary, by: String = "weight") -> String:
	var names: Array = table.keys()
	names.sort()
	var total := 0.0
	for n in names:
		total += float(table[n].get(by, table[n]["weight"]))
	var pick := _u(seed_value, key, tag) * total
	for n in names:
		pick -= float(table[n].get(by, table[n]["weight"]))
		if pick < 0.0:
			return str(n)
	return str(names.back())


# ---------------------------------------------------------------- the plan

## A town's plan, in offsets from its anchor: {style, shape, city, radius (the wall's furthest reach), rows ({z: Vector2i(west, east)}:
## each row of the inside, the wall's cells in it), wall ({Vector2i: {k, s, i, a}}: k is
## wall, tower, jamb or gate as GameWalls has it), gates ([{side, dir, axis, shift, tiles, centre, inner, outer, posts, n}]), buildings
## ([{kind, x, z, w, h, door}]: the `services` in their order, then the family house when `family`, then the plain houses), streets
## ([Vector2i]: streets, squares, lanes and doorsteps, and the way out of each gate to the town's ground's edge), rim ([Vector2i]: the
## ground inside the wall past the anchor's flat ground, kept clear of trees and rocks like the wall), squares ([Vector2i]: the
## market square)}. `roads` are the angles of the roads that leave the town (a gate is cut where each meets the wall), `reserve` tiles that
## must stay open (a mooring mast and the tile beside it), `dry` (a Callable on an offset, true where the ground is dry; none: all of it)
## where a gate with no road may open. `gen` is the town plans' generation (CURRENT): 1 lays the town out as the first plans did, with
## the gates on the side each road leaves by, no `dry` and a `mast` (a free tile by the square, for a far town's mooring mast) in the
## result. Pure, as long as `dry` is.
static func make(seed_value: int, key: String, roads: Array, services: Array, family: bool, city: bool, reserve: Array = [], dry: Callable = Callable(), gen: int = CURRENT) -> Dictionary:
	var s: Dictionary = data()["settings"]
	var cls := "city" if city else "town"
	var span: Array = s["radius"][cls]
	var fill := clampf(float(services.size() - 6) / 16.0, 0.0, 1.0)
	var r := lerpf(float(span[0]), float(span[1]), fill) + (_u(seed_value, key, "size") - 0.4) * 2.5
	var cap := minf(float(span[1]), float(s["max_radius"]))   # (a town never grows to a city's size)
	r = clampf(r, float(span[0]), cap)
	var out := {}
	var best := {}
	var least := int(s["min_houses"][cls])
	for attempt in int(s["tries"]):
		out = _attempt(seed_value, key, roads, services, family, city, reserve, r, attempt, dry, gen)
		if bool(out["ok"]):
			if _house_count(out) >= least:
				return out
			if best.is_empty() or _house_count(out) > _house_count(best):
				best = out   # every service stands but few houses: another try may find room for more
		r = minf(r + float(s["grow"]), cap)
	return best if not best.is_empty() else out


static func _house_count(p: Dictionary) -> int:
	var n := 0
	for b in p["buildings"]:
		if str(b["kind"]) == "house":
			n += 1
	return n


static func _attempt(seed_value: int, key: String, roads: Array, services: Array, family: bool, city: bool, reserve: Array, r: float, attempt: int, dry: Callable, gen: int) -> Dictionary:
	var g := Grid.new()
	g.setup(int(setting("extent")))
	var style := _weighted(seed_value, key, "style", data()["styles"])
	var shape := _weighted(seed_value, key, "shape", data()["shapes"], "weight_4" if gen >= 4 else "weight")
	if style == "high_street" and _u(seed_value, key, "oval") < 0.6:
		shape = "oval"
	if attempt >= int(setting("round_after")):   # a town still short of room after a few tries: the roomiest wall and street pattern
		shape = "round"
		style = str(setting("roomiest"))
	var main_axis := _main_axis(seed_value, key, roads)
	var base_key := key
	if attempt > 0:
		key = "%s#%d" % [key, attempt]   # a try that found no room: the same style and wall, its streets laid a little differently
	var span: Array = setting("radius")["city" if city else "town"]
	_lay_shape(g, seed_value, key, shape, r, main_axis, minf(float(span[1]), float(setting("max_radius"))))
	var gates := _gate_specs(seed_value, key, roads, city, style, main_axis, g, dry) if gen >= 2 else _gate_specs_v1(seed_value, key, roads, city, style, main_axis, g)
	var wall := _cut_gates(g, gates) if gen >= 2 else _cut_gates_v1(g, gates)
	_margin(g, _u(seed_value, key, "wall_lane") < float(setting("wall_lane")))
	var flat := _flat()
	for i in g.cells.size():   # no building past the town's flat, cleared ground (the streets may run there)
		if g.cells[i] == FREE and Vector2(g.pos(i)).length() > flat:
			g.cells[i] = KEEP
	for t in reserve:
		var c: Vector2i = t
		var pad := int(setting("reserve_pad"))
		for dz in range(-pad, pad + 1):
			for dx in range(-pad, pad + 1):
				if g.at(c.x + dx, c.y + dz) == FREE:
					g.put(c.x + dx, c.y + dz, KEEP)
	var square: Array = []
	match style:
		"grid":
			square = _style_grid(g, seed_value, key, city)
		"radial":
			square = _style_radial(g, seed_value, key, city, r, gates)
		"high_street":
			square = _style_high_street(g, seed_value, key, city, main_axis, gates)
		_:
			square = _style_hill_ring(g, seed_value, key, city, r)
	for gt in gates:
		_connect_gate(g, gt)
	_join_streets(g)
	# the buildings: the services in their order, the family house, then the plain houses along what streets are left
	g.runs(-g.e, g.e)
	var cands := _candidates(g)
	var placed: Array = []
	var doors := {Vector2i.ZERO: true}
	var ok := true
	var order: Array = []
	var firsts: Array = data()["first"]
	for k in firsts:
		if str(k) in services:
			order.append(str(k))
		elif str(k) == "family" and family:
			order.append("family")
	var rest: Array = []
	for sv in services:
		if str(sv) not in order:
			rest.append(str(sv))
	rest.sort_custom(func(a: String, b: String) -> bool:   # the biggest first: they need the most room
		var sa := GameTown.size_of(a)
		var sb := GameTown.size_of(b)
		return sa.x * sa.y > sb.x * sb.y or (sa.x * sa.y == sb.x * sb.y and a < b))
	order.append_array(rest)
	if family and "family" not in order:
		order.append("family")
	var by_kind := {}
	for k in order:
		var size := GameTown.size_of(str(k))
		var b := _place(g, cands, seed_value, key, str(k), size, gates, doors, false)
		if b.is_empty():
			b = _place(g, cands, seed_value, key, str(k), size, gates, doors, true)
		if b.is_empty():
			ok = false
			break
		by_kind[str(k)] = b
	if ok:   # alleys through the ground the services left, a house deep apart, so the houses fill it
		_alleys(g)
		_join_streets(g)
		g.runs(-g.e, g.e)
		cands = _candidates(g)
	if ok:
		for sv in services:
			placed.append(by_kind[str(sv)])
		if family:
			placed.append(by_kind["family"])
		var hs: Array = setting("houses")["city" if city else "town"]
		var want := _irange(seed_value, key, "houses", hs)
		placed.append_array(_houses(g, cands, seed_value, key, want, doors))
	elif debug:
		placed = by_kind.values()
	var streets: Array = []
	var rim: Array = []
	for i in g.cells.size():
		if g.cells[i] == STREET:
			streets.append(g.pos(i))
		if g.cells[i] != OUT and Vector2(g.pos(i)).length() > flat:
			rim.append(g.pos(i))
	var approach := _approaches(g, gates)
	var out := {"ok": ok, "style": style, "shape": shape, "city": city, "radius": g.reach, "rows": g.rows, "wall": wall, "gates": gates, "buildings": placed,
		"streets": streets, "approach": approach, "rim": rim, "squares": square, "key": base_key, "tries": attempt + 1, "cells": g.cells if debug else PackedByteArray(), "halo": g.halo if debug else PackedByteArray()}
	if gen < 2:
		out["mast"] = _mast_spot_v1(g, square)
	return out


## How far from the anchor a building may reach: the town's flat ground, cleared of trees and rocks (worldgen.json's anchor_radius, and
## towns.json's max_reach).
static func _flat() -> float:
	return minf(float(GameWorldGen.data()["settings"]["anchor_radius"]["town"]), float(GameTown.setting("max_reach")))


# ---------------------------------------------------------------- the grid

## The plan's ground: a square of cells round the anchor, `extent` a side each way.
class Grid extends RefCounted:
	var e := 44
	var n := 89
	var cells := PackedByteArray()
	var reach := 0.0
	var side_max := {"n": 0, "e": 0, "s": 0, "w": 0}   # how far the inside reaches each way (cells)
	var rows := {}   # each row of the inside (z offset): Vector2i(the westmost cell, the eastmost), the wall's own cells in it

	var halo := PackedByteArray()   # cells within the gap of a building: no other building stands there
	var run := PackedInt32Array()   # open cells (free, out of every halo) in a row from each cell eastward
	var cand_len := PackedFloat32Array()   # for each door spot of the last _candidates: how far it is from the anchor
	var cand_mix := PackedInt32Array()     # and a number mixed from where it is (the little keyed shuffle of the scores)

	func setup(extent: int) -> void:
		e = extent
		n = 2 * extent + 1
		cells.resize(n * n)
		cells.fill(0)
		halo.resize(n * n)
		halo.fill(0)
		run.resize(n * n)

	## Works the free runs out again for the rows z0 to z1 (grid coordinates of the plan, not cells).
	func runs(z0: int, z1: int) -> void:
		for z in range(maxi(z0, -e), mini(z1, e) + 1):
			var row := (z + e) * n
			var c := 0
			for xi in range(n - 1, -1, -1):
				var i := row + xi
				if cells[i] == 1 and halo[i] == 0:
					c += 1
				else:
					c = 0
				run[i] = c

	## Whether a rectangle (plan coordinates) is all free and out of every halo.
	func clear_rect(x0: int, z0: int, w: int, h: int) -> bool:
		if x0 < -e or z0 < -e or x0 + w - 1 > e or z0 + h - 1 > e:
			return false
		for z in range(z0, z0 + h):
			if run[(z + e) * n + x0 + e] < w:
				return false
		return true

	func inside(x: int, z: int) -> bool:
		return x >= -e and x <= e and z >= -e and z <= e

	func at(x: int, z: int) -> int:
		if x < -e or x > e or z < -e or z > e:
			return 0
		return cells[(z + e) * n + x + e]

	func put(x: int, z: int, v: int) -> void:
		if x < -e or x > e or z < -e or z > e:
			return
		cells[(z + e) * n + x + e] = v

	func pos(i: int) -> Vector2i:
		return Vector2i(i % n - e, i / n - e)

	## A street painted over open ground only (never over the wall, outside it or a building).
	func pave(x: int, z: int) -> void:
		var v := at(x, z)
		if v == 1 or v == 5:
			put(x, z, 3)

	func pave_disc(c: Vector2, rad: float) -> void:
		var ri := int(ceil(rad))
		for dz in range(-ri, ri + 1):
			for dx in range(-ri, ri + 1):
				if Vector2(dx, dz).length() <= rad:
					pave(int(round(c.x)) + dx, int(round(c.y)) + dz)

	## A straight street `width` tiles wide from a to b (tiles). A slanting one steps sideways at each corner it turns, so it is joined
	## edge to edge (no one has to squeeze diagonally between two buildings).
	func pave_line(a: Vector2, b: Vector2, width: int) -> void:
		var len := a.distance_to(b)
		var steps := maxi(1, int(ceil(len * 2.0)))
		var lo := -(width - 1) / 2
		var hi := lo + width - 1
		var last := Vector2i(int(round(a.x)), int(round(a.y)))
		for i in steps + 1:
			var p := a.lerp(b, float(i) / float(steps))
			var cx := int(round(p.x))
			var cz := int(round(p.y))
			if cx != last.x and cz != last.y:
				for dz in range(lo, hi + 1):
					for dx in range(lo, hi + 1):
						pave(cx + dx, last.y + dz)
			last = Vector2i(cx, cz)
			for dz in range(lo, hi + 1):
				for dx in range(lo, hi + 1):
					pave(cx + dx, cz + dz)

	func pave_rect(x0: int, z0: int, x1: int, z1: int) -> void:
		for z in range(mini(z0, z1), maxi(z0, z1) + 1):
			for x in range(mini(x0, x1), maxi(x0, x1) + 1):
				pave(x, z)


static func _main_axis(seed_value: int, key: String, roads: Array) -> String:
	if roads.is_empty():
		return "ew" if _u(seed_value, key, "axis") < 0.5 else "ns"
	var a := float(roads[0])
	var c := absf(cos(deg_to_rad(a)))
	return "ew" if c >= 0.7071 else "ns"


## The wall's outline: which cells are inside. `round` (a circle, a little uneven), `square` (a square with rounded corners, a little
## stretched), `octagon` (corners cut) or `oval` (longer along the main road's axis); never past `cap` tiles from the anchor (the top of
## the town's or the city's range: so a city's wall always reaches further than a town's).
static func _lay_shape(g: Grid, seed_value: int, key: String, shape: String, r: float, axis: String, cap: float) -> void:
	var sd: Dictionary = data()["shapes"][shape]
	var ph1 := _u(seed_value, key, "ph1") * TAU
	var ph2 := _u(seed_value, key, "ph2") * TAU
	var wob := float(sd.get("wobble", 0.0))
	var power := _range(seed_value, key, "power", sd.get("power", [4.0, 4.0]))
	var stretch := _range(seed_value, key, "stretch", sd.get("stretch", [1.0, 1.0]))
	var cut := _range(seed_value, key, "cut", sd.get("cut", [0.75, 0.75]))
	var ratio := _range(seed_value, key, "ratio", sd.get("ratio", [1.0, 1.0]))
	var sx := 1.0
	var sz := 1.0
	if shape == "square":
		if _u(seed_value, key, "sq_axis") < 0.5:
			sx = stretch
		else:
			sz = stretch
	elif shape == "oval":
		if axis == "ew":
			sz = ratio
		else:
			sx = ratio
	var form := ["round", "square", "octagon"].find(shape)   # (-1: an oval)
	var reach := 0.0
	var e := g.e
	var n := g.n
	var cells := g.cells
	var se := 0
	var sw := 0
	var ss := 0
	var sn := 0
	var ci := mini(int(cap), e - 2)
	for z in range(-ci, ci + 1):
		var span := int(sqrt(maxf(cap * cap - float(z * z), 0.0)))
		var row := (z + e) * n + e
		var fz := float(z) / sz
		for x in range(-span, span + 1):
			var fx := float(x) / sx
			var m := 0.0
			match form:
				0:
					var th := atan2(fz, fx)
					m = sqrt(fx * fx + fz * fz) / (1.0 + wob * sin(3.0 * th + ph1) + wob * 0.6 * sin(5.0 * th + ph2))
				1:
					m = pow(pow(absf(fx), power) + pow(absf(fz), power), 1.0 / power)
				2:
					m = maxf(maxf(absf(fx), absf(fz)), (absf(fx) + absf(fz)) * cut)
				_:
					m = sqrt(fx * fx + fz * fz)
			if m <= r:
				var dist := sqrt(float(x * x + z * z))
				if dist <= cap:
					cells[row + x] = FREE
					reach = maxf(reach, dist)
					se = maxi(se, x)
					sw = maxi(sw, -x)
					ss = maxi(ss, z)
					sn = maxi(sn, -z)
	g.side_max = {"n": sn, "e": se, "s": ss, "w": sw}
	g.reach = reach
	# the wall: every inside cell beside an outside one (eight ways), so no walker passes without crossing it (the inside stays well off
	# the grid's edge, so a neighbour is always on it)
	var wall := PackedInt32Array()
	for z in range(-ci, ci + 1):
		var row := (z + e) * n + e
		for x in range(-ci, ci + 1):
			var i := row + x
			if cells[i] != FREE:
				continue
			if cells[i - 1] == OUT or cells[i + 1] == OUT or cells[i - n] == OUT or cells[i + n] == OUT \
					or cells[i - n - 1] == OUT or cells[i - n + 1] == OUT or cells[i + n - 1] == OUT or cells[i + n + 1] == OUT:
				wall.append(i)
	for i in wall:
		cells[i] = WALL
	g.cells = cells
	var rows := {}
	for z in range(-ci, ci + 1):
		var row := (z + e) * n + e
		var west := ci + 1
		var east := -ci - 1
		for x in range(-ci, ci + 1):
			if cells[row + x] != OUT:
				west = mini(west, x)
				east = maxi(east, x)
		if west <= east:
			rows[z] = Vector2i(west, east)
	g.rows = rows


## Where the gates go: [{side, shift, roads, cross}]. Each road's gate is cut where the road meets the wall: on the face of the wall the
## crossing cell lies on (or the other face it is near), its middle as near the crossing as the wall lets a gate stand (`_gate_fit`: a
## face no more than `gate_run` cells deep in every row of its passage and jambs, so it slides along a side up to the corner less its
## towers). A road whose crossing is within `gate_share` tiles of a gate already cut, or that finds no room nearer than one, shares it,
## and the shared gate moves to the middle of its roads' crossings where it fits there. Then, with no road, at least `min_gates`, a high
## street's both ends and a keyed extra one: within `max_shift` of a side's middle, `gate_room` from another gate on the side, and only
## where the ground outside is dry (`dry`, a Callable on an offset; none: everywhere). `shift` is the gate's middle row along its side.
static func _gate_specs(seed_value: int, key: String, roads: Array, city: bool, style: String, axis: String, g: Grid, dry: Callable) -> Array:
	var s: Dictionary = data()["settings"]
	var room := int(s["gate_room"])
	var wall := _wall_cells(g)
	var taken := {}   # the wall cells a gate (its passage, jambs and towers) holds already
	var specs: Array = []
	for a in roads:
		var ang := float(a)
		var w := _crossing(g, ang)
		var near := -1
		var near_d := INF
		for i in specs.size():
			if (specs[i]["roads"] as Array).is_empty():
				continue
			var dd := Vector2(specs[i]["centre"] - w).length()
			if dd < near_d:
				near_d = dd
				near = i
		var best := _best_gate(g, wall, _sides_of(w, ang), [w], taken, int(g.e))
		if near >= 0 and (near_d <= float(s["gate_share"]) or best.is_empty() or near_d <= float(best["d"])):
			var sp: Dictionary = specs[near]
			(sp["roads"] as Array).append(ang)
			(sp["cross"] as Array).append(w)
			_recentre(g, wall, sp, taken)
			continue
		if best.is_empty():
			continue   # (never seen: no face of the wall holds a gate)
		var spec := {"side": best["side"], "shift": best["t"], "roads": [ang], "cross": [w], "centre": best["centre"], "cells": best["cells"]}
		_claim(taken, spec, true)
		specs.append(spec)
	if style == "high_street":
		for side in (["e", "w"] if axis == "ew" else ["n", "s"]):
			if not specs.any(func(sp: Dictionary) -> bool: return str(sp["side"]) == side and absi(int(sp["shift"])) < room):
				_free_gate(g, wall, specs, taken, side, 0, room, dry)
	var order: Array = SIDE_ORDER.duplicate()
	var turn := int(_u(seed_value, key, "gate_turn") * 4.0)
	var tried := {}
	while specs.size() < int(s["min_gates"]) and tried.size() < 4:
		var used := {}
		for sp in specs:
			used[sp["side"]] = true
		var side := ""
		if not specs.is_empty():
			side = _opposite(str(specs[0]["side"]))
		if side == "" or used.has(side) or tried.has(side):
			for k in 4:
				var c := str(order[(turn + k) % 4])
				if not used.has(c) and not tried.has(c):
					side = c
					break
		if side == "" or tried.has(side):
			break
		tried[side] = true
		_free_gate(g, wall, specs, taken, side, int(round((_u(seed_value, key, "gate_shift", specs.size()) - 0.5) * 8.0)), room, dry)
	# Still short (a town by a lake, its sides' middles wet, or one face holding every road): any side, gates there or not, the whole face; and
	# last only the tile outside the gate dry (the wall stands on the town's dry ground, so that tile always is). Never seen on 30 seeds' towns.
	for reach in [-1, 0]:
		var k := 0
		while specs.size() < int(s["min_gates"]) and k < 4:
			if not _free_gate(g, wall, specs, taken, str(order[(turn + k) % 4]), 0, room, dry, true, reach):
				k += 1
	if _u(seed_value, key, "extra_gate") < float(s["extra_gate"]["city" if city else "town"]):
		var used2 := {}
		for sp in specs:
			used2[sp["side"]] = true
		for k in 4:
			var c2 := str(order[(turn + 1 + k) % 4])
			if not used2.has(c2) and _free_gate(g, wall, specs, taken, c2, int(round((_u(seed_value, key, "extra_shift") - 0.5) * 10.0)), room, dry):
				break
	for sp in specs:
		sp.erase("cells")
		sp.erase("centre")
	return specs


## The wall's cells {Vector2i: true} as the shape laid them (before any gate is cut).
static func _wall_cells(g: Grid) -> Dictionary:
	var out := {}
	for i in g.cells.size():
		if g.cells[i] == WALL:
			out[g.pos(i)] = true
	return out


static func _opposite(side: String) -> String:
	return {"n": "s", "s": "n", "e": "w", "w": "e"}.get(side, "")


## The outermost inside cell along a ray from the anchor (degrees, 0 east, 90 south): where a road leaving that way crosses the wall.
static func _crossing(g: Grid, ang: float) -> Vector2i:
	var dir := Vector2(cos(deg_to_rad(ang)), sin(deg_to_rad(ang)))
	var last := Vector2i.ZERO
	var t := 0.0
	while t < float(g.e):
		var c := Vector2i(int(round(dir.x * t)), int(round(dir.y * t)))
		if g.at(c.x, c.y) == OUT:
			break
		last = c
		t += 0.5
	return last


## The faces of the wall a crossing cell can be cut from: the one it lies on (its larger offset from the anchor), then the other one it is
## near (the road's own angle settles a cell on the diagonal).
static func _sides_of(w: Vector2i, ang: float) -> Array:
	var by_angle := str(SIDE_ORDER[posmod(int(round(ang / 90.0)), 4)])
	var ew := ("e" if w.x > 0 else "w") if w.x != 0 else ("e" if cos(deg_to_rad(ang)) >= 0.0 else "w")
	var ns := ("s" if w.y > 0 else "n") if w.y != 0 else ("s" if sin(deg_to_rad(ang)) >= 0.0 else "n")
	if absi(w.x) > absi(w.y) or (absi(w.x) == absi(w.y) and by_angle in ["e", "w"]):
		return [ew, ns]
	return [ns, ew]


## The cells of a face of the wall in one row of a side (n and s: the column x = t; e and w: the row z = t): the run of wall cells met
## first coming in from outside along the side's way, outermost first ([] for none).
static func _face(wall: Dictionary, e: int, side: String, t: int) -> Array:
	var dir: Vector2i = SIDES[side]
	var out: Array = []
	for k in range(e, 0, -1):
		var c := Vector2i(t, k * dir.y) if dir.x == 0 else Vector2i(k * dir.x, t)
		if wall.has(c):
			out.append(c)
		elif not out.is_empty():
			break
	return out


## Whether a gate fits on a side with its middle in row t: {centre, cells (every wall cell it takes: passage, jambs, towers)}, or {} where
## a row of it has no face, a row of its passage or jambs is deeper than `gate_run` (the wall runs along the way in, past the corner), a
## tower's is more than twice that, or a cell is another gate's.
static func _gate_fit(wall: Dictionary, e: int, side: String, t: int, taken: Dictionary) -> Dictionary:
	var half := int(setting("gate_width")) / 2
	var span := half + int(setting("tower_len"))
	var deep := int(setting("gate_run"))
	var cells: Array = []
	var mid: Array = []
	for o in range(-span, span + 1):
		var run := _face(wall, e, side, t + o)
		if run.is_empty() or run.size() > (deep if absi(o) <= half + 1 else 2 * deep):
			return {}
		for c in run:
			if taken.has(c):
				return {}
		cells.append_array(run)
		if o == 0:
			mid = run
	return {"centre": mid[mid.size() / 2], "cells": cells}


## The gate on one of `sides` whose middle is nearest the crossings `cross` (its furthest one), searched outward along each side from the
## crossings' middle: {side, t, centre, cells, d (the furthest crossing's distance)}, or {} when no row within `reach` holds one.
static func _best_gate(g: Grid, wall: Dictionary, sides: Array, cross: Array, taken: Dictionary, reach: int) -> Dictionary:
	var best := {}
	var best_d := INF
	var mean := Vector2.ZERO
	for c in cross:
		mean += Vector2(c as Vector2i)
	mean /= float(cross.size())
	for side in sides:
		var dir: Vector2i = SIDES[str(side)]
		var t0 := int(round(mean.x if dir.x == 0 else mean.y))
		for k in reach + 1:
			if float(k) > best_d + 1.0:
				break   # (further along the side the middle only gets further from the crossings)
			for sgn in ([0] if k == 0 else [-1, 1]):
				var t: int = t0 + k * int(sgn)
				var fit := _gate_fit(wall, g.e, str(side), t, taken)
				if fit.is_empty():
					continue
				var dd := 0.0
				for c in cross:
					dd = maxf(dd, Vector2(fit["centre"] - (c as Vector2i)).length())
				if dd < best_d - 0.001:
					best_d = dd
					best = {"side": str(side), "t": t, "centre": fit["centre"], "cells": fit["cells"], "d": dd}
	return best


## Marks (or frees) the cells a gate holds.
static func _claim(taken: Dictionary, spec: Dictionary, on: bool) -> void:
	for c in spec["cells"]:
		if on:
			taken[c] = true
		else:
			taken.erase(c)


## Moves a gate two or more roads share to the middle of their crossings, on its own side, where a gate fits there and every crossing is
## nearer the furthest than now.
static func _recentre(g: Grid, wall: Dictionary, spec: Dictionary, taken: Dictionary) -> void:
	var now := 0.0
	for c in spec["cross"]:
		now = maxf(now, Vector2(spec["centre"] - (c as Vector2i)).length())
	_claim(taken, spec, false)
	var moved := _best_gate(g, wall, [spec["side"]], spec["cross"], taken, int(g.e))
	if not moved.is_empty() and float(moved["d"]) < now:
		spec["shift"] = moved["t"]
		spec["centre"] = moved["centre"]
		spec["cells"] = moved["cells"]
	_claim(taken, spec, true)


## Adds a gate with no road on a side, as near row `want` as one fits within `max_shift` of the side's middle (`wide`: anywhere along it),
## `room` from the side's other gates and with dry ground outside it for `dry_reach` tiles (`reach` 0 or more: that many). Whether one was cut.
static func _free_gate(g: Grid, wall: Dictionary, specs: Array, taken: Dictionary, side: String, want: int, room: int, dry: Callable, wide := false, reach := -1) -> bool:
	var lim := int(floor(float(_side_half(g, side)) * (1.0 if wide else float(setting("max_shift")))))
	var dir: Vector2i = SIDES[side]
	var tang := Vector2i(1, 0) if dir.x == 0 else Vector2i(0, 1)
	var half := int(setting("gate_width")) / 2
	var start := clampi(want, -lim, lim)
	for k in 2 * lim + 1:
		for sgn in ([0] if k == 0 else [-1, 1]):
			var t: int = start + k * int(sgn)
			if absi(t) > lim or specs.any(func(sp: Dictionary) -> bool: return str(sp["side"]) == side and absi(int(sp["shift"]) - t) < room):
				continue
			var fit := _gate_fit(wall, g.e, side, t, taken)
			if fit.is_empty():
				continue
			if dry.is_valid():
				var mid := _face(wall, g.e, side, t)
				var out: Vector2i = (mid[0] as Vector2i) + dir
				var wet := false
				for i in (int(setting("dry_reach")) if reach < 0 else reach) + 1:
					for o in range(-half, half + 1):
						if not bool(dry.call(out + dir * i + tang * o)):
							wet = true
					if wet:
						break
				if wet:
					continue
			var spec := {"side": side, "shift": t, "roads": [], "cross": [], "centre": fit["centre"], "cells": fit["cells"]}
			_claim(taken, spec, true)
			specs.append(spec)
			return true
	return false


## How far the wall reaches along a side's tangent (half its span, in cells).
static func _side_half(g: Grid, side: String) -> int:
	if side in ["n", "s"]:
		return maxi(int(g.side_max["e"]), int(g.side_max["w"]))
	return maxi(int(g.side_max["n"]), int(g.side_max["s"]))


## Cuts each gate through the wall: a passage `gate_width` rows wide of the face where the gate stands, a jamb and towers either side (as
## GameWalls does for the authored towns), and fills in each gate's centre, inner and outer tiles and its guards' posts. Returns the wall's
## tiles {Vector2i: {k, s, i, a?}}.
static func _cut_gates(g: Grid, specs: Array) -> Dictionary:
	var wall := {}
	var cells := {}
	for i in g.cells.size():
		if g.cells[i] == WALL:
			wall[g.pos(i)] = {"k": "wall", "s": 0, "i": 0}
			cells[g.pos(i)] = true
	var half := int(setting("gate_width")) / 2
	var span := half + int(setting("tower_len"))
	var count := {}
	for sp in specs:
		var side := str(sp["side"])
		var dir: Vector2i = SIDES[side]
		var along_x := dir.x == 0
		var c := int(sp["shift"])
		var passage: Array = []
		var jambs := {}
		for off in range(-span, span + 1):
			var run := _face(cells, g.e, side, c + off)
			if off == half + 1 or off == -(half + 1):
				jambs[off] = run
			for tile in run:
				var rec: Dictionary = wall[tile]
				if absi(off) <= half:
					rec["k"] = "gate"
					rec["i"] = off
					rec["a"] = "ns" if along_x else "ew"
					passage.append(tile)
				else:
					rec["k"] = "jamb" if absi(off) == half + 1 else "tower"
					rec["s"] = 1 if off > 0 else -1
		var n := int(count.get(side, 0)) + 1
		count[side] = n
		sp["dir"] = dir
		sp["axis"] = "ns" if along_x else "ew"
		sp["tiles"] = passage
		sp["n"] = n
		var mid := _face(cells, g.e, side, c)
		mid.reverse()   # (innermost first)
		if mid.is_empty():
			sp["centre"] = Vector2i.ZERO
			sp["inner"] = Vector2i.ZERO
			sp["outer"] = Vector2i.ZERO
			sp["posts"] = []
			continue
		sp["centre"] = mid[mid.size() / 2]
		sp["inner"] = (mid[0] as Vector2i) - dir
		sp["outer"] = (mid[mid.size() - 1] as Vector2i) + dir
		var posts: Array = []
		for sgn in [-1, 1]:
			var run2: Array = jambs.get(int(sgn) * (half + 1), [])
			if run2.is_empty():
				posts.append((sp["inner"] as Vector2i) + (Vector2i(1, 0) if along_x else Vector2i(0, 1)) * (int(sgn) * (half + 1)))
			else:
				posts.append((run2.back() as Vector2i) - dir)   # inside, by the jamb's innermost cell
		sp["posts"] = posts
		for tile in passage:
			g.put(tile.x, tile.y, STREET)
	return wall


## The wall's inner lane: the open cells within `wall_margin` of the wall are kept free of buildings (a walk all round inside the wall).
static func _margin(g: Grid, lane: bool) -> void:
	var m := int(setting("wall_margin"))
	var n := g.n
	var e := g.e
	var cells := g.cells
	var dist := PackedInt32Array()
	dist.resize(cells.size())
	dist.fill(-1)
	var q := PackedInt32Array()
	var near := (g.reach + float(m) + 2.0) * (g.reach + float(m) + 2.0)   # (an outside cell further out reaches nothing inside)
	for i in cells.size():
		var v := cells[i]
		if v == WALL or v == OUT:
			dist[i] = 0
			var x := i % n - e
			var z := i / n - e
			if v == WALL or float(x * x + z * z) <= near:
				q.append(i)
	var head := 0
	while head < q.size():
		var i := q[head]
		head += 1
		var di := dist[i]
		if di >= m:
			continue
		var x := i % n
		var z := i / n
		for dz in range(-1, 2):
			var nz := z + dz
			if nz < 0 or nz >= n:
				continue
			for dx in range(-1, 2):
				var nx := x + dx
				if nx < 0 or nx >= n:
					continue
				var j := nz * n + nx
				if dist[j] < 0:
					dist[j] = di + 1
					q.append(j)
					if cells[j] == FREE:
						cells[j] = STREET if di + 1 == m and lane else KEEP   # the wall's inner lane runs round at the margin's edge
	g.cells = cells


# ---------------------------------------------------------------- the street patterns
# Every building faces south (its door is in front of its bottom middle), so the streets that run east and west are the ones houses line:
# each pattern has rows of them, and the alleys of `lane_max` reach the rest.

## A grid: rows of streets every `rows` tiles (a house deep and a street), streets across every `cols` tiles (some stretches left out for
## bigger blocks), two avenues through the market square at the anchor.
static func _style_grid(g: Grid, seed_value: int, key: String, city: bool) -> Array:
	var st: Dictionary = data()["styles"]["grid"]
	var cs := _irange(seed_value, key, "cols", st["city_cols"] if city else st["cols"])
	var pl: Array = st["plaza"]
	var hx := _irange(seed_value, key, "phx", [pl[0], pl[1]])
	var hz := _irange(seed_value, key, "phz", [pl[2], pl[3]])
	var e := g.e
	var drop := float(st["drop"])
	# the rows: out from the avenue at the anchor each way, a keyed spacing each (a house deep or a service's)
	var side := int(setting("side_street"))   # (the streets off the avenues are this wide)
	var rows: Array = [[-1, 1]]
	for sgn in [-1, 1]:
		var cur := 1
		var k := 0
		while cur < e:
			cur += _irange(seed_value, key, "row%d_%d" % [int(sgn), k], st["rows"])
			rows.append([int(sgn) * cur, int(sgn) * (cur - side + 1)] if sgn < 0 else [cur - side + 1, cur])
			k += 1
	# the columns likewise, out from the avenue across it
	var cols: Array = [0]
	for sgn in [-1, 1]:
		var cx := 0
		var k2 := 0
		while cx < e:
			cx += cs + int(round((_u(seed_value, key, "colj", int(sgn), k2) - 0.5) * 4.0))
			cols.append(int(sgn) * cx)
			k2 += 1
	cols.sort()
	rows.sort_custom(func(p: Array, q: Array) -> bool: return int(p[0]) < int(q[0]))
	for ri in rows.size():
		var r0: int = mini(int(rows[ri][0]), int(rows[ri][1]))
		var r1: int = maxi(int(rows[ri][0]), int(rows[ri][1]))
		for ci in range(cols.size() - 1):
			if r0 != -1 and _u(seed_value, key, "drop_row", ci, ri) < drop:
				continue
			g.pave_rect(int(cols[ci]), r0, int(cols[ci + 1]), r1)
	for ci in cols.size():
		var x: int = cols[ci]
		for ri in range(rows.size() - 1):
			if x != 0 and _u(seed_value, key, "drop_col", ci, ri) < drop:
				continue
			g.pave_rect(x, int(rows[ri][0]), x + (2 if x == 0 else side - 1), maxi(int(rows[ri + 1][0]), int(rows[ri + 1][1])))
	g.pave_rect(-1, -e, 1, e)
	g.pave_rect(-hx, -hz, hx, hz)
	return _square_cells(g, Rect2i(-hx, -hz, 2 * hx + 1, 2 * hz + 1))


## Streets radiating from a round square at the anchor to each gate and a few more, crossed by a ring road (two in a city); short rows
## of lanes off them reach the ground between.
static func _style_radial(g: Grid, seed_value: int, key: String, city: bool, r: float, gates: Array) -> Array:
	var st: Dictionary = data()["styles"]["radial"]
	var pr := _range(seed_value, key, "plaza_r", st["city_plaza"] if city else st["plaza"])
	g.pave_disc(Vector2.ZERO, pr)
	for gt in gates:
		var inner: Vector2i = gt["inner"]
		g.pave_line(Vector2.ZERO, Vector2(inner), 3)
	var n := _irange(seed_value, key, "spokes", st["spokes"])
	var base := _u(seed_value, key, "spoke_turn") * TAU
	for i in n:
		var ang := base + TAU * float(i) / float(n) + (_u(seed_value, key, "spoke", i) - 0.5) * 0.6
		g.pave_line(Vector2.ZERO, Vector2(cos(ang), sin(ang)) * r * 0.9, int(setting("side_street")))
	_ring(g, r * _range(seed_value, key, "ring", st["ring"]), int(setting("side_street")))
	return _disc_cells(g, pr)


## A high street along the main road's axis (gently bent, widened at the market): with the road east and west, back streets run beside it
## every `lanes` tiles and lanes cross them; with the road north and south, side streets branch off it east and west every `lanes` tiles.
static func _style_high_street(g: Grid, seed_value: int, key: String, city: bool, axis: String, _gates: Array) -> Array:
	var st: Dictionary = data()["styles"]["high_street"]
	var w := int(st["width"])
	var e := g.e
	var bend := float(st["bend"])
	var b1 := (_u(seed_value, key, "bend1") - 0.5) * 2.0 * bend
	var b2 := (_u(seed_value, key, "bend2") - 0.5) * 2.0 * bend
	var pts: Array = [Vector2(-e, b1), Vector2(-e * 0.45, b1 * 0.6), Vector2(0, 0), Vector2(e * 0.45, b2 * 0.6), Vector2(e, b2)]
	for i in range(1, pts.size()):
		var a: Vector2 = pts[i - 1]
		var b: Vector2 = pts[i]
		if axis == "ns":
			a = Vector2(a.y, a.x)
			b = Vector2(b.y, b.x)
		g.pave_line(a, b, w)
	var lane := _irange(seed_value, key, "lane_off", st["lanes"]) + 2
	var cross := _irange(seed_value, key, "cross", st["city_cross"] if city else st["cross"])
	for sgn in [-1, 1]:   # back streets (with the road east and west) or side streets off it (north and south), at keyed spacings
		var off := int(sgn) * (lane - 2)
		var k := 0
		while absi(off) < e:
			g.pave_rect(-e, off, e, off + int(setting("side_street")) - 1)
			k += 1
			off += int(sgn) * _irange(seed_value, key, "lane%d_%d" % [int(sgn), k], st["lanes"])
	var start := int(_u(seed_value, key, "cross0") * float(cross)) - e
	var i2 := 0
	var t := start
	while t <= e:
		if absi(t) > 3 and _u(seed_value, key, "crossing", i2) < 0.8:
			if axis == "ew" or _u(seed_value, key, "crossing_side", i2) < 0.5:
				g.pave_rect(t, -e, t + int(setting("side_street")) - 1, e)
		t += cross
		i2 += 1
	var pl: Array = st["plaza"]
	var hx := _irange(seed_value, key, "phx", [pl[0], pl[1]])
	var hz := _irange(seed_value, key, "phz", [pl[2], pl[3]])
	var rect := Rect2i(-hx, -hz, 2 * hx + 1, 2 * hz + 1) if axis == "ew" else Rect2i(-hz, -hx, 2 * hz + 1, 2 * hx + 1)
	g.pave_rect(rect.position.x, rect.position.y, rect.end.x - 1, rect.end.y - 1)
	return _square_cells(g, rect)


## Rings round a small square on the hill at the anchor (the temple's), joined by spokes; rows of lanes between the rings reach the rest.
static func _style_hill_ring(g: Grid, seed_value: int, key: String, city: bool, r: float) -> Array:
	var st: Dictionary = data()["styles"]["hill_ring"]
	var pr := _range(seed_value, key, "plaza_r", st["plaza"])
	g.pave_disc(Vector2.ZERO, pr)
	var r1 := _range(seed_value, key, "ring1", st["ring1"])
	var gap := _range(seed_value, key, "ring_gap", st["ring_gap"])
	var rings: Array = [r1]
	var rr := r1 + gap
	while rr < r - 4.0 and rings.size() < (3 if city else 2):
		rings.append(rr)
		rr += gap
	for ring in rings:
		_ring(g, float(ring), 2 if ring == rings[0] else int(setting("side_street")))
	var n := _irange(seed_value, key, "spokes", st["spokes"])
	var base := _u(seed_value, key, "spoke_turn") * TAU
	for i in n:
		var ang := base + TAU * float(i) / float(n)
		g.pave_line(Vector2(cos(ang), sin(ang)) * pr, Vector2(cos(ang), sin(ang)) * (r - 2.0), int(setting("side_street")))
	return _disc_cells(g, pr)


## Alleys a tile wide, east and west, through the ground the services left: from the south up, a row of open ground between two streets
## becomes an alley where there is a house's depth (`alley` - 1 rows) of open ground both above it and below it, so houses can front it and
## the houses fronting the street below still fit (none ends in nothing, none crosses a building).
static func _alleys(g: Grid) -> void:
	var e := g.e
	var n := g.n
	var deep := int(setting("alley")) - 1
	for z in range(e - 1 - deep, -e + deep, -1):
		var row := (z + e) * n + e
		var last_street := -1048576
		for x in range(-e, e + 1):
			var v := g.cells[row + x]
			if v == STREET:
				if last_street > -524288 and x - last_street >= 7 and _alley_fits(g, last_street + 1, x - 1, z, deep):
					for xx in range(last_street + 1, x):
						g.pave(xx, z)
				last_street = x
			elif v != FREE and v != KEEP:
				last_street = -1048576


## Whether an alley fits along row z from x0 to x1: no street within `deep` rows of it either way, and room for houses north of it.
static func _alley_fits(g: Grid, x0: int, x1: int, z: int, deep: int) -> bool:
	var n := g.n
	var room := 0
	for x in range(x0, x1 + 1):
		var i := (z + g.e) * n + x + g.e
		for k in range(1, deep + 1):
			if g.cells[i - k * n] == STREET or g.cells[i + k * n] == STREET:
				return false
		if g.cells[i - n] == FREE:
			room += 1
	return room >= 5


static func _disc_cells(g: Grid, pr: float) -> Array:
	var out: Array = []
	for z in range(-int(ceil(pr)), int(ceil(pr)) + 1):
		for x in range(-int(ceil(pr)), int(ceil(pr)) + 1):
			if Vector2(x, z).length() <= pr and g.at(x, z) == STREET:
				out.append(Vector2i(x, z))
	return out


static func _ring(g: Grid, rr: float, width: int) -> void:
	var steps := maxi(24, int(rr * TAU * 1.5))
	var last := Vector2(rr, 0)
	for i in range(1, steps + 1):
		var a := TAU * float(i) / float(steps)
		var p := Vector2(cos(a), sin(a)) * rr
		g.pave_line(last, p, width)
		last = p


static func _square_cells(g: Grid, rect: Rect2i) -> Array:
	var out: Array = []
	for z in range(rect.position.y, rect.end.y):
		for x in range(rect.position.x, rect.end.x):
			if g.at(x, z) == STREET:
				out.append(Vector2i(x, z))
	return out


## A gate's street: from the passage straight in (a cart wide) until it meets a street.
static func _connect_gate(g: Grid, gt: Dictionary) -> void:
	var dir: Vector2i = gt["dir"]
	var inner: Vector2i = gt["inner"]
	var tang := Vector2i(1, 0) if dir.x == 0 else Vector2i(0, 1)
	var p := inner
	var steps := 0
	while steps < 2 * g.e:
		for o in [-1, 0, 1]:
			var c: Vector2i = p + tang * int(o)
			g.pave(c.x, c.y)
		if steps >= int(setting("inside")) and _street_ahead(g, p - dir, tang):
			g.pave(p.x - dir.x, p.y - dir.y)
			break
		p -= dir
		steps += 1
		if p == Vector2i.ZERO or g.at(p.x, p.y) == OUT or g.at(p.x, p.y) == WALL:
			break


static func _street_ahead(g: Grid, p: Vector2i, tang: Vector2i) -> bool:
	for o in [-1, 0, 1]:
		var c: Vector2i = p + tang * int(o)
		if g.at(c.x, c.y) == STREET:
			return true
	return false


## Makes every street one network: each piece not joined to the square at the anchor is joined to it by the shortest way over open ground.
static func _join_streets(g: Grid) -> void:
	g.put(0, 0, STREET)
	for guard in 40:
		var seen := _flood(g, Vector2i.ZERO)
		var lost := -1
		for i in g.cells.size():
			if g.cells[i] == STREET and seen[i] == 0:
				lost = i
				break
		if lost < 0:
			return
		# the shortest way from the lost piece to the network over open ground (free, kept or street)
		var path := _bfs_path(g, g.pos(lost), seen)
		if path.is_empty():
			# no way at all (walled in): the piece is let go
			var drop := _flood(g, g.pos(lost))
			for i in g.cells.size():
				if drop[i] != 0:
					g.cells[i] = FREE
			continue
		for c in path:
			var t: Vector2i = c
			g.pave(t.x, t.y)
			g.pave(t.x + 1, t.y)


## The street cells joined to `from` (four ways).
static func _flood(g: Grid, from: Vector2i) -> PackedByteArray:
	var seen := PackedByteArray()
	seen.resize(g.cells.size())
	if not g.inside(from.x, from.y) or g.at(from.x, from.y) != STREET:
		return seen
	var q := PackedInt32Array([(from.y + g.e) * g.n + from.x + g.e])
	seen[q[0]] = 1
	var head := 0
	while head < q.size():
		var i := q[head]
		head += 1
		var x := i % g.n
		var z := i / g.n
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var nx: int = x + d.x
			var nz: int = z + d.y
			if nx < 0 or nz < 0 or nx >= g.n or nz >= g.n:
				continue
			var j := nz * g.n + nx
			if seen[j] == 0 and g.cells[j] == STREET:
				seen[j] = 1
				q.append(j)
	return seen


static func _bfs_path(g: Grid, from: Vector2i, goal: PackedByteArray) -> Array:
	var prev := PackedInt32Array()
	prev.resize(g.cells.size())
	prev.fill(-2)
	var start := (from.y + g.e) * g.n + from.x + g.e
	prev[start] = -1
	var q := PackedInt32Array([start])
	var head := 0
	while head < q.size():
		var i := q[head]
		head += 1
		if goal[i] != 0:
			var out: Array = []
			var k := i
			while k >= 0:
				out.append(g.pos(k))
				k = prev[k]
			return out
		var x := i % g.n
		var z := i / g.n
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var nx: int = x + d.x
			var nz: int = z + d.y
			if nx < 0 or nz < 0 or nx >= g.n or nz >= g.n:
				continue
			var j := nz * g.n + nx
			var v := g.cells[j]
			if prev[j] == -2 and (v == FREE or v == KEEP or v == STREET):
				prev[j] = i
				q.append(j)
	return []


# ---------------------------------------------------------------- the buildings

## Where a door can be, as a packed list (x, z, lane each): a street cell with open ground straight behind it (lane 0: the door on the street,
## the building behind it), or an open cell within `lane_max` steps of a street over open ground (a short lane or alley runs from the street to
## the door). The lane is a guess from before any building stood; `_lane` finds the real one when the building goes up.
static func _candidates(g: Grid) -> PackedInt32Array:
	var out := PackedInt32Array()
	var lane_max := int(setting("lane_max"))
	var n := g.n
	var e := g.e
	var cells := g.cells
	var dist := PackedInt32Array()
	dist.resize(cells.size())
	dist.fill(-1)
	var q := PackedInt32Array()
	for i in cells.size():
		if cells[i] == STREET:
			dist[i] = 0
			q.append(i)
	var head := 0
	while head < q.size():
		var i := q[head]
		head += 1
		var di := dist[i]
		if di >= lane_max:
			continue
		var x := i % n
		for j in [i + 1 if x < n - 1 else -1, i - 1 if x > 0 else -1, i + n, i - n]:
			if j >= 0 and j < cells.size() and dist[j] < 0 and cells[j] == FREE:
				dist[j] = di + 1
				q.append(j)
	for i in range(n, cells.size()):
		if cells[i - n] != FREE:
			continue
		var di := dist[i]
		if cells[i] == STREET:
			if i != e * n + e:
				out.append_array([i % n - e, i / n - e, 0])
		elif di > 0:
			out.append_array([i % n - e, i / n - e, di])
	var k := out.size() / 3
	g.cand_len.resize(k)
	g.cand_mix.resize(k)
	for c in k:
		var x := out[c * 3]
		var z := out[c * 3 + 1]
		g.cand_len[c] = sqrt(float(x * x + z * z))
		g.cand_mix[c] = x * 31 + z * 17
	return out


## Whether a building of `size` fits with its door at `door`: its body on open ground, `gap` from any other building, and the door no other's.
static func _fits(g: Grid, door: Vector2i, size: Vector2i, doors: Dictionary, gap: int) -> bool:
	if doors.has(door):
		return false
	var dv := g.at(door.x, door.y)
	if dv != FREE and dv != STREET:
		return false
	var x0 := door.x - (size.x - 1) / 2
	var z0 := door.y - size.y
	if gap > 0:
		return g.clear_rect(x0, z0, size.x, size.y)
	for z in range(z0, z0 + size.y):
		for x in range(x0, x0 + size.x):
			if g.at(x, z) != FREE:
				return false
	return true


## The lane from a door to the nearest street over open ground, the body of the building to be (`body`) left out: [cells, door first], or
## [] when there is none within `lane_max` steps. [door] for a door on a street.
static func _lane(g: Grid, door: Vector2i, body: Rect2i) -> Array:
	if g.at(door.x, door.y) == STREET:
		return [door]
	var lane_max := int(setting("lane_max"))
	var prev := {door: door}
	var q: Array = [door]
	var depth := {door: 0}
	var head := 0
	while head < q.size():
		var c: Vector2i = q[head]
		head += 1
		if g.at(c.x, c.y) == STREET:
			var path: Array = []
			var k := c
			while k != door:
				path.append(k)
				k = prev[k]
			path.append(door)
			path.reverse()
			return path
		if int(depth[c]) >= lane_max:
			continue
		for d in [Vector2i(0, 1), Vector2i(-1, 0), Vector2i(1, 0), Vector2i(0, -1)]:
			var nb: Vector2i = c + d
			if prev.has(nb) or body.has_point(nb):
				continue
			var v := g.at(nb.x, nb.y)
			if v == FREE or v == STREET:
				prev[nb] = c
				depth[nb] = int(depth[c]) + 1
				q.append(nb)
	return []


## Raises a building: its body, its door and its lane (both kept open as street).
static func _raise(g: Grid, door: Vector2i, size: Vector2i, lane: Array, doors: Dictionary, kind: String) -> Dictionary:
	for c in lane:
		var t: Vector2i = c
		g.put(t.x, t.y, STREET)
	var x0 := door.x - (size.x - 1) / 2
	var z0 := door.y - size.y
	for z in range(z0, z0 + size.y):
		for x in range(x0, x0 + size.x):
			g.put(x, z, BODY)
	var gap := int(setting("gap")) if kind != "house" else int(setting("house_gap"))   # (houses may stand wall to wall: a terrace)
	for z in range(z0 - gap, z0 + size.y + gap):
		for x in range(x0 - gap, x0 + size.x + gap):
			if g.inside(x, z):
				g.halo[(z + g.e) * g.n + x + g.e] = 1
	var lo := z0 - gap
	var hi := z0 + size.y + gap
	for c in lane:
		var t: Vector2i = c
		lo = mini(lo, t.y)
		hi = maxi(hi, t.y)
	g.runs(lo, hi)
	doors[door] = true
	return {"kind": kind, "x": x0, "z": z0, "w": size.x, "h": size.y, "door": door}


## Tries a building at a door spot: {} when it does not fit or has no lane.
static func _try(g: Grid, door: Vector2i, size: Vector2i, doors: Dictionary, gap: int, kind: String) -> Dictionary:
	if not _fits(g, door, size, doors, gap):
		return {}
	var lane := _lane(g, door, Rect2i(door.x - (size.x - 1) / 2, door.y - size.y, size.x, size.y))
	if lane.is_empty():
		return {}
	return _raise(g, door, size, lane, doors, kind)


## Where a kind of building likes to stand: "plaza", "gate", "quiet" or "main".
static func _taste(kind: String) -> String:
	var kinds: Dictionary = data()["kinds"]
	for t in ["plaza", "gate", "quiet"]:
		if kind in (kinds[t] as Array):
			return t
	return "main"


## Puts one service (or the family house) where its kind likes to stand: the door spots in the order of a keyed score (near the square, near
## a gate, along the main streets or far out where it is quiet; a door on a street before one down a lane), the first that fits. `loose`
## lets it stand against another building (no gap) when nothing else is left. {} when it cannot go anywhere.
static func _place(g: Grid, cands: PackedInt32Array, seed_value: int, key: String, kind: String, size: Vector2i, gates: Array, doors: Dictionary, loose: bool) -> Dictionary:
	var taste := _taste(kind)
	var jitter := Vector2((_u(seed_value, key, "jx_" + kind) - 0.5) * 10.0, (_u(seed_value, key, "jz_" + kind) - 0.5) * 10.0)
	var target := jitter * 0.6
	if taste == "gate" and not gates.is_empty():
		var gt: Dictionary = gates[int(_u(seed_value, key, "gate_" + kind) * float(gates.size())) % gates.size()]
		target = Vector2(gt["inner"]) - Vector2(gt["dir"]) * 7.0 + jitter * 0.5
	var ring := 10.0 + _u(seed_value, key, "main_" + kind) * 10.0
	var keys := PackedInt64Array()
	var n := cands.size() / 3
	keys.resize(n)
	var salt := absi(hash([seed_value, key, kind]))
	var lens := g.cand_len
	var mix := g.cand_mix
	var mode := 0 if taste == "quiet" else (1 if taste == "main" else 2)
	var tx := target.x
	var tz := target.y
	for c in n:
		var i := c * 3
		var score := 0.0
		if mode == 0:
			score = 60.0 - lens[c]
		elif mode == 1:
			score = absf(lens[c] - ring)
		else:
			var dx := float(cands[i]) - tx
			var dz := float(cands[i + 1]) - tz
			score = sqrt(dx * dx + dz * dz)
		score += float((salt + mix[c]) % 5) + float(cands[i + 2]) * 2.0
		keys[c] = (int(maxf(score, 0.0) * 64.0) << 20) | c
	keys.sort()
	var gap := 0 if loose else int(setting("gap"))
	var e := g.e
	var gn := g.n
	var cells := g.cells
	var run := g.run
	var hx := (size.x - 1) / 2
	for kk in keys:   # (the quick test of _fits first, inline: most spots fail it)
		var i2 := int(kk & 0xFFFFF) * 3
		var dx2 := cands[i2]
		var dz2 := cands[i2 + 1]
		var x0 := dx2 - hx
		var z0 := dz2 - size.y
		if x0 < -e or z0 < -e or x0 + size.x - 1 > e:
			continue
		var di := (dz2 + e) * gn + dx2 + e
		if cells[di] != FREE and cells[di] != STREET:
			continue
		var fit := true
		var row := (z0 + e) * gn + x0 + e
		for z in size.y:
			if gap > 0:
				if run[row] < size.x:
					fit = false
					break
			else:
				for x in size.x:
					if cells[row + x] != FREE:
						fit = false
						break
				if not fit:
					break
			row += gn
		if not fit:
			continue
		var b := _try(g, Vector2i(dx2, dz2), size, doors, gap, kind)
		if not b.is_empty():
			return b
	return {}


## The plain houses: along the streets in an order keyed on the town (nearest the square first, a little shuffled), as many as fit up to `want`.
static func _houses(g: Grid, cands: PackedInt32Array, seed_value: int, key: String, want: int, doors: Dictionary) -> Array:
	var out: Array = []
	var keys := PackedInt64Array()
	var n := cands.size() / 3
	for c in n:
		var i := c * 3
		var door := Vector2(cands[i], cands[i + 1])
		var score := door.length() * 0.6 + float(absi(hash([seed_value, key, "house", cands[i], cands[i + 1]])) % 13) + float(cands[i + 2]) * 3.0
		keys.append((int(score * 64.0) << 20) | c)
	keys.sort()
	var hw: Array = setting("house_w")
	var hh: Array = setting("house_h")
	var gap := int(setting("gap"))
	var big: Dictionary = setting("big_houses")   # first a few big ones, for the big folk (an ogre needs room: GameVillagers.need_of)
	var bigs := 0
	for kk in keys:
		if bigs >= int(big["count"]) or out.size() >= want:
			break
		var i1 := int(kk & 0xFFFFF) * 3
		for sz in big["sizes"]:
			var b1 := _try(g, Vector2i(cands[i1], cands[i1 + 1]), Vector2i(int(sz[0]), int(sz[1])), doors, gap, "house")
			if not b1.is_empty():
				out.append(b1)
				bigs += 1
				break
	for kk in keys:
		if out.size() >= want:
			break
		var i2 := int(kk & 0xFFFFF) * 3
		var door2 := Vector2i(cands[i2], cands[i2 + 1])
		var hsh := absi(hash([seed_value, key, "hsize", door2.x, door2.y]))
		var w := int(hw[0]) + hsh % (int(hw[1]) - int(hw[0]) + 1)
		var h := int(hh[0]) + (hsh / 7) % (int(hh[1]) - int(hh[0]) + 1)
		for size in [Vector2i(w, h), Vector2i(int(hw[0]), int(hh[0]))]:
			var b := _try(g, door2, size, doors, gap, "house")
			if not b.is_empty():
				out.append(b)
				break
	return out


## The way out of each gate: straight out `inside` tiles past the passage, then on to where the town's ground ends (the road comes in there).
static func _approaches(g: Grid, gates: Array) -> Array:
	var out: Array = []
	var ground := float(GameWorldGen.data()["settings"]["anchor_radius"]["town"]) + 1.0
	for gt in gates:
		var dir: Vector2i = gt["dir"]
		var tang := Vector2i(1, 0) if dir.x == 0 else Vector2i(0, 1)
		var p: Vector2i = gt["outer"]
		var seen := {}
		for k in int(setting("inside")) + 1:
			for o in [-1, 0, 1]:
				var c: Vector2i = p + tang * int(o)
				if g.at(c.x, c.y) == OUT and not seen.has(c):
					seen[c] = true
					out.append(c)
			p += dir
		# on to the road: to where each road that uses the gate leaves the town's ground (straight on when none does)
		var ends: Array = []
		for a in gt.get("roads", []):
			ends.append(Vector2(cos(deg_to_rad(float(a))), sin(deg_to_rad(float(a)))) * ground)
		if ends.is_empty():
			var q := Vector2(p)
			while q.length() <= ground:
				q += Vector2(dir)
			ends.append(q)
		for en in ends:
			var from := Vector2(p - dir)
			var to: Vector2 = en
			var steps := maxi(1, int(ceil(from.distance_to(to) * 2.0)))
			for i in steps + 1:
				var m := from.lerp(to, float(i) / float(steps))
				for dz in range(-1, 2):
					for dx in range(-1, 2):
						var c2 := Vector2i(int(round(m.x)) + dx, int(round(m.y)) + dz)
						if g.at(c2.x, c2.y) == OUT and not seen.has(c2) and Vector2(c2).length() <= ground + 1.0:
							seen[c2] = true
							out.append(c2)
	return out


## A far town's mooring mast (an offset from its anchor): one of `mast_spots`, keyed on the seed and the town. Every spot and the tile
## `arrive` beside it lie on the smallest market square of every street pattern, and the plan keeps both open (`reserve`), so the mast is
## known without laying the town out (the airship's panel and the beacons ask it of many towns at once).
static func far_mast(seed_value: int, key: String) -> Vector2i:
	var spots: Array = setting("mast_spots")
	var m: Array = spots[mini(int(_u(seed_value, key, "mast") * float(spots.size())), spots.size() - 1)]
	return Vector2i(int(m[0]), int(m[1]))


## The tiles a far town keeps clear for its mast: the mast and the tile beside it where the airship sets its crew down.
static func far_mast_tiles(seed_value: int, key: String) -> Array:
	var m := far_mast(seed_value, key)
	var arr: Array = GameAirship.setting("arrive")
	return [m, m + Vector2i(int(arr[0]), int(arr[1]))]


## Loads the data a plan made on a worker reads (never on a worker).
static func warm() -> void:
	data()
	GameAirship.data()


# ---------------------------------------------------------------- the first plans (town_gen 1)
# How the first town plans placed and cut their gates and found a far town's mast, kept exactly as they were so a game founded with them
# (GameDynasty.town_gen 1) keeps its towns: never change these (tests/test_game_town_plans.gd pins their digest).

## Where the gates go: one where each road meets the wall (on the side the road leaves by, shifted along it to the crossing; two roads
## that meet the wall close together share one), at least `min_gates`, a high street's both ends, and a keyed extra one. [{side, shift}].
static func _gate_specs_v1(seed_value: int, key: String, roads: Array, city: bool, style: String, axis: String, g: Grid) -> Array:
	var s: Dictionary = data()["settings"]
	var room := int(s["gate_room"])
	var specs: Array = []
	for a in roads:
		var ang := float(a)
		var side := str(SIDE_ORDER[posmod(int(round(ang / 90.0)), 4)])
		var cross := _crossing(g, ang)
		var shift := cross.x if side in ["n", "s"] else cross.y
		_add_gate_v1(specs, side, shift, g, room, ang)
	if style == "high_street":
		for side in (["e", "w"] if axis == "ew" else ["n", "s"]):
			_add_gate_v1(specs, side, 0, g, room)
	var order: Array = SIDE_ORDER.duplicate()
	var turn := int(_u(seed_value, key, "gate_turn") * 4.0)
	while specs.size() < int(s["min_gates"]):
		var used := {}
		for sp in specs:
			used[sp["side"]] = true
		var side := ""
		if not specs.is_empty():
			side = _opposite(str(specs[0]["side"]))
		if side == "" or used.has(side):
			for k in 4:
				var c := str(order[(turn + k) % 4])
				if not used.has(c):
					side = c
					break
		_add_gate_v1(specs, side, int(round((_u(seed_value, key, "gate_shift", specs.size()) - 0.5) * 8.0)), g, room)
	if _u(seed_value, key, "extra_gate") < float(s["extra_gate"]["city" if city else "town"]):
		var used2 := {}
		for sp in specs:
			used2[sp["side"]] = true
		for k in 4:
			var c2 := str(order[(turn + 1 + k) % 4])
			if not used2.has(c2):
				_add_gate_v1(specs, c2, int(round((_u(seed_value, key, "extra_shift") - 0.5) * 10.0)), g, room)
				break
	return specs


static func _add_gate_v1(specs: Array, side: String, shift: int, g: Grid, room: int, ang: float = NAN) -> void:
	var lim := int(floor(float(_side_half(g, side)) * float(setting("max_shift"))))
	var sh := clampi(shift, -lim, lim)
	for sp in specs:
		if str(sp["side"]) == side and absi(int(sp["shift"]) - sh) < room:
			if not is_nan(ang):
				(sp["roads"] as Array).append(ang)
			return   # a gate on this side close enough already: the road shares it
	var on_side := specs.filter(func(sp): return str(sp["side"]) == side)
	if on_side.size() >= 2:   # two gates on a side at most: a third road takes the nearer
		if not is_nan(ang):
			var near: Dictionary = on_side[0] if absi(int(on_side[0]["shift"]) - sh) <= absi(int(on_side[1]["shift"]) - sh) else on_side[1]
			(near["roads"] as Array).append(ang)
		return
	specs.append({"side": side, "shift": sh, "roads": [] if is_nan(ang) else [ang]})


## Cuts each gate through the wall: a passage `gate_width` wide, a jamb and towers either side (as GameWalls does for the authored towns),
## and fills in each gate's centre, inner and outer tiles and its guards' posts. Returns the wall's tiles {Vector2i: {k, s, i, a?}}.
static func _cut_gates_v1(g: Grid, specs: Array) -> Dictionary:
	var wall := {}
	for i in g.cells.size():
		if g.cells[i] == WALL:
			wall[g.pos(i)] = {"k": "wall", "s": 0, "i": 0}
	var half := int(setting("gate_width")) / 2
	var towers := int(setting("tower_len"))
	var count := {}
	for sp in specs:
		var side := str(sp["side"])
		var dir: Vector2i = SIDES[side]
		var along_x := dir.x == 0
		var c := int(sp["shift"])
		var depth_min := float(int(g.side_max[side])) * 0.5
		var cols := {}
		for t in wall:
			var tile: Vector2i = t
			if float(tile.x * dir.x + tile.y * dir.y) < depth_min:
				continue
			var tc := tile.x if along_x else tile.y
			if absi(tc - c) > half + towers:
				continue
			if not cols.has(tc):
				cols[tc] = []
			cols[tc].append(tile)
		var passage: Array = []
		for tc in cols:
			var off: int = int(tc) - c
			for tile in cols[tc]:
				var rec: Dictionary = wall[tile]
				if absi(off) <= half:
					rec["k"] = "gate"
					rec["i"] = off
					rec["a"] = "ns" if along_x else "ew"
					passage.append(tile)
				else:
					rec["k"] = "jamb" if absi(off) == half + 1 else "tower"
					rec["s"] = 1 if off > 0 else -1
		var n := int(count.get(side, 0)) + 1
		count[side] = n
		sp["dir"] = dir
		sp["axis"] = "ns" if along_x else "ew"
		sp["tiles"] = passage
		sp["n"] = n
		var mid: Array = passage.filter(func(t: Vector2i) -> bool: return (t.x if along_x else t.y) == c)
		mid.sort_custom(func(p: Vector2i, q: Vector2i) -> bool: return p.x * dir.x + p.y * dir.y < q.x * dir.x + q.y * dir.y)
		if mid.is_empty():
			sp["centre"] = Vector2i.ZERO
			sp["inner"] = Vector2i.ZERO
			sp["outer"] = Vector2i.ZERO
			sp["posts"] = []
			continue
		sp["centre"] = mid[mid.size() / 2]
		sp["inner"] = (mid[0] as Vector2i) - dir
		sp["outer"] = (mid[mid.size() - 1] as Vector2i) + dir
		var posts: Array = []
		for sgn in [-1, 1]:
			var t2: int = c + int(sgn) * (half + 1)
			var best := Vector2i.ZERO
			var best_depth := 1 << 30
			for t in cols.get(t2, []):
				var tile2: Vector2i = t
				var dep := tile2.x * dir.x + tile2.y * dir.y
				if dep < best_depth:
					best_depth = dep
					best = tile2
			posts.append(best - dir if best_depth < (1 << 30) else (sp["inner"] as Vector2i) + (Vector2i(1, 0) if along_x else Vector2i(0, 1)) * (int(sgn) * (half + 1)))
		sp["posts"] = posts
		for tile in passage:
			g.put(tile.x, tile.y, STREET)
	return wall


## A free tile next to the market square for a far town's mooring mast (and the tile south of it where the heir is set down), or the
## anchor's east when none is free.
static func _mast_spot_v1(g: Grid, square: Array) -> Vector2i:
	var best := Vector2i(3, 0)
	var best_d := 1e9
	for t in square:
		var c: Vector2i = t
		for d in [Vector2i(0, -1), Vector2i(1, 0), Vector2i(-1, 0)]:
			var m: Vector2i = c + d
			if g.at(m.x, m.y) == STREET and g.at(m.x, m.y + 1) == STREET and m != Vector2i.ZERO and m + Vector2i(0, 1) != Vector2i.ZERO:
				var dd := Vector2(m).length()
				if dd > 3.0 and dd < best_d and _edge_of_square_v1(g, m):
					best_d = dd
					best = m
	return best


static func _edge_of_square_v1(g: Grid, m: Vector2i) -> bool:
	for d in [Vector2i(0, -1), Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1)]:
		if g.at(m.x + d.x, m.y + d.y) != STREET:
			return true
	return false


# ---------------------------------------------------------------- checks

## Whether every door and every gate of a plan can be walked to from the anchor (eight ways, no cutting a corner), over open cells,
## with buildings and the wall blocking. Returns what cannot be reached ([] when all is well). For the tests and the validator.
static func problems(p: Dictionary) -> Array:
	var bad: Array = []
	var solid := {}
	for t in p["wall"]:
		var k := str(p["wall"][t]["k"])
		if k != "gate":
			solid[t] = true
	for b in p["buildings"]:
		for dz in int(b["h"]):
			for dx in int(b["w"]):
				var t := Vector2i(int(b["x"]) + dx, int(b["z"]) + dz)
				if solid.has(t):
					bad.append("%s stands on the wall" % b["kind"])
				solid[t] = true
	var e := int(setting("extent")) + 2
	var seen := {Vector2i.ZERO: true}
	var q: Array = [Vector2i.ZERO]
	var head := 0
	while head < q.size():
		var c: Vector2i = q[head]
		head += 1
		for dz in range(-1, 2):
			for dx in range(-1, 2):
				if dx == 0 and dz == 0:
					continue
				var nb := Vector2i(c.x + dx, c.y + dz)
				if seen.has(nb) or absi(nb.x) > e or absi(nb.y) > e or solid.has(nb):
					continue
				if dx != 0 and dz != 0 and (solid.has(Vector2i(c.x + dx, c.y)) or solid.has(Vector2i(c.x, c.y + dz))):
					continue
				seen[nb] = true
				q.append(nb)
	for b in p["buildings"]:
		if not seen.has(b["door"]):
			bad.append("the door of %s at %s cannot be reached" % [b["kind"], b["door"]])
	for gt in p["gates"]:
		if not seen.has(gt["outer"]):
			bad.append("the gate %s%d cannot be walked out of" % [gt["side"], int(gt["n"])])
	# sealed: with the gates shut nobody walks from the anchor to the edge of the grid
	var shut := solid.duplicate()
	for t in p["wall"]:
		shut[t] = true
	var seen2 := {Vector2i.ZERO: true}
	var q2: Array = [Vector2i.ZERO]
	head = 0
	while head < q2.size():
		var c2: Vector2i = q2[head]
		head += 1
		if absi(c2.x) >= e or absi(c2.y) >= e:
			bad.append("the wall has a gap")
			break
		for dz in range(-1, 2):
			for dx in range(-1, 2):
				if dx == 0 and dz == 0:
					continue
				var nb2 := Vector2i(c2.x + dx, c2.y + dz)
				if seen2.has(nb2) or shut.has(nb2):
					continue
				if dx != 0 and dz != 0 and (shut.has(Vector2i(c2.x + dx, c2.y)) or shut.has(Vector2i(c2.x, c2.y + dz))):
					continue
				seen2[nb2] = true
				q2.append(nb2)
	return bad


## What each street pattern and wall shape reads from its row: 1 a number, n a list of n numbers.
const STYLE_KEYS := {
	"grid": {"rows": 2, "cols": 2, "city_cols": 2, "drop": 1, "plaza": 4},
	"radial": {"plaza": 2, "city_plaza": 2, "spokes": 2, "ring": 2},
	"high_street": {"width": 1, "lanes": 2, "cross": 2, "city_cross": 2, "plaza": 4, "bend": 1},
	"hill_ring": {"plaza": 2, "ring1": 2, "ring_gap": 2, "spokes": 2},
}
const SHAPE_KEYS := {
	"round": {"wobble": 1},
	"square": {"power": 2, "stretch": 2},
	"octagon": {"cut": 2},
	"oval": {"ratio": 2},
}


## The building a far town with no plan (GameFarPlaces._raise_town keeps its archetype's layout: towns.json's houses and a service building
## at each door) has over an offset from its anchor, "" for none. Its mast (GameFarTravel.mast_at: far_mast) must stand clear of them all.
static func _under_fallback(t: Vector2i) -> String:
	for off in GameTown.data()["houses"]:
		var w := int(off[2]) if off.size() > 2 else int(GameTown.setting("w"))
		var h := int(off[3]) if off.size() > 3 else int(GameTown.setting("h"))
		if Rect2i(int(off[0]), int(off[1]), w, h).has_point(t):
			return "a house"
	for place in GameTown.towns():
		for sv in GameWorld.place(str(place)).get("services", []):
			var door: Variant = GameSpaces.door_offset(str(place), str(sv), null)
			if door == null:
				continue
			var size := GameTown.size_of(str(sv))
			if Rect2i(int(door[0]) - (size.x - 1) / 2, int(door[1]) - size.y, size.x, size.y).has_point(t):
				return "the %s of %s" % [sv, place]
	return ""


static func _is_span(v: Variant) -> bool:
	return typeof(v) == TYPE_ARRAY and (v as Array).size() == 2 and typeof(v[0]) in [TYPE_INT, TYPE_FLOAT] and typeof(v[1]) in [TYPE_INT, TYPE_FLOAT]


## Whether an offset lies on the smallest market square every street pattern of the data lays at the anchor.
static func _on_every_square(t: Vector2i) -> bool:
	for st in data()["styles"]:
		var pl: Array = data()["styles"][st]["plaza"]
		match str(st):
			"grid":
				if absi(t.x) > int(pl[0]) or absi(t.y) > int(pl[2]):
					return false
			"high_street":   # (either way round: along a road east and west, or north and south)
				if absi(t.x) > mini(int(pl[0]), int(pl[2])) or absi(t.y) > mini(int(pl[0]), int(pl[2])):
					return false
			_:
				if Vector2(t).length() > float(pl[0]):
					return false
	return true


static func validate() -> Array:
	var bad: Array = []
	var d := data()
	for k in ["settings", "styles", "shapes", "kinds", "first"]:
		if not d.has(k):
			return ["town_plans.json: %s is missing" % k]
	var s: Dictionary = d["settings"]
	for k in ["version", "extent", "radius", "grow", "tries", "max_radius", "cities", "city_share", "gate_width", "tower_len", "gate_room", "min_gates", "extra_gate", "max_shift", "inside", "wall_margin", "lane_max", "gap", "house_gap", "side_street", "houses", "min_houses", "round_after", "roomiest", "house_w", "house_h", "big_houses", "reserve_pad", "check_seeds", "wall_lane", "alley", "gate_run", "gate_share", "dry_reach", "mast_spots"]:
		if not s.has(k):
			return ["town_plans.json: settings.%s is missing" % k]
	for k in ["version", "extent", "grow", "tries", "max_radius", "city_share", "gate_width", "tower_len", "gate_room", "min_gates", "max_shift", "inside", "wall_margin", "lane_max", "gap", "house_gap", "side_street", "round_after", "reserve_pad", "check_seeds", "wall_lane", "alley", "gate_run", "gate_share", "dry_reach"]:
		if typeof(s[k]) not in [TYPE_INT, TYPE_FLOAT]:
			return ["town_plans.json: settings.%s must be a number" % k]
	for k in ["radius", "extra_gate", "houses", "min_houses", "big_houses"]:
		if typeof(s[k]) != TYPE_DICTIONARY:
			return ["town_plans.json: settings.%s must be a table" % k]
	for k in ["house_w", "house_h"]:
		if not _is_span(s[k]):
			return ["town_plans.json: settings.%s must be [min, max]" % k]
	for cls in ["town", "city"]:
		if not _is_span(s["houses"].get(cls)) or typeof(s["min_houses"].get(cls)) not in [TYPE_INT, TYPE_FLOAT] or typeof(s["extra_gate"].get(cls)) not in [TYPE_INT, TYPE_FLOAT]:
			return ["town_plans.json: settings.houses, min_houses and extra_gate each need a town and a city"]
	if float(s["wall_lane"]) < 0.0 or float(s["wall_lane"]) > 1.0 or int(s["alley"]) < 2 or int(s["gate_run"]) < 1 or float(s["gate_share"]) < 0.0 or int(s["dry_reach"]) < 0:
		bad.append("town_plans.json: wall_lane is 0 to 1, alley at least 2, gate_run at least 1, gate_share and dry_reach at least 0")
	for k in ["cities", "first"]:
		if typeof(s.get(k) if k == "cities" else d.get(k)) != TYPE_ARRAY:
			return ["town_plans.json: %s must be a list" % k]
	for t in ["plaza", "gate", "quiet"]:
		if typeof(d["kinds"].get(t)) != TYPE_ARRAY:
			return ["town_plans.json: kinds.%s must be a list" % t]
	# every street pattern and wall shape the code knows, with the numbers it reads (a mod that drops one fails here, not in a new game)
	if typeof(d["styles"]) != TYPE_DICTIONARY or typeof(d["shapes"]) != TYPE_DICTIONARY or (d["styles"] as Dictionary).is_empty() or (d["shapes"] as Dictionary).is_empty():
		return ["town_plans.json: styles and shapes must be tables, not empty"]
	for kind in ["styles", "shapes"]:
		var known: Dictionary = STYLE_KEYS if kind == "styles" else SHAPE_KEYS
		for st in d[kind]:
			if not known.has(str(st)):
				bad.append("town_plans.json: %s.%s is not one the code knows (%s)" % [kind, st, ", ".join(known.keys())])
				continue
			var row: Variant = d[kind][st]
			if typeof(row) != TYPE_DICTIONARY or typeof(row.get("weight")) not in [TYPE_INT, TYPE_FLOAT]:
				bad.append("town_plans.json: %s.%s needs a weight" % [kind, st])
				continue
			if row.has("weight_4") and (typeof(row["weight_4"]) not in [TYPE_INT, TYPE_FLOAT] or float(row["weight_4"]) <= 0.0):
				bad.append("town_plans.json: %s.%s.weight_4 must be a number above 0" % [kind, st])
			for f in known[st]:
				var want: int = known[st][f]
				var v: Variant = row.get(f)
				if (want == 1 and typeof(v) not in [TYPE_INT, TYPE_FLOAT]) or (want >= 2 and not (typeof(v) == TYPE_ARRAY and (v as Array).size() == want and (v as Array).all(func(n): return typeof(n) in [TYPE_INT, TYPE_FLOAT]))):
					bad.append("town_plans.json: %s.%s.%s must be %s" % [kind, st, f, "a number" if want == 1 else "a list of %d numbers" % want])
	var spots: Variant = s["mast_spots"]
	if typeof(spots) != TYPE_ARRAY or (spots as Array).is_empty():
		return ["town_plans.json: settings.mast_spots must be a list of [x, z]"]
	for m in spots:
		if typeof(m) != TYPE_ARRAY or (m as Array).size() != 2:
			return ["town_plans.json: settings.mast_spots must be a list of [x, z]"]
	if not bad.is_empty():
		return bad
	var arr: Array = GameAirship.setting("arrive")
	for m in spots:
		var t := Vector2i(int(m[0]), int(m[1]))
		if t == Vector2i.ZERO or t + Vector2i(int(arr[0]), int(arr[1])) == Vector2i.ZERO or not _on_every_square(t) or not _on_every_square(t + Vector2i(int(arr[0]), int(arr[1]))):
			bad.append("town_plans.json: settings.mast_spots: the spot %s and the tile beside it must lie on the smallest square of every street pattern, off the anchor" % str(m))
		elif _under_fallback(t) != "" or _under_fallback(t + Vector2i(int(arr[0]), int(arr[1]))) != "":
			bad.append("town_plans.json: settings.mast_spots: the spot %s or the tile beside it is under %s of a far town that had no plan (towns.json houses, spaces.json doors)" % [str(m), _under_fallback(t) + _under_fallback(t + Vector2i(int(arr[0]), int(arr[1])))])
	if int(s["version"]) != CURRENT:
		bad.append("town_plans.json: settings.version must be %d" % CURRENT)
	var ground := float(GameWorldGen.data()["settings"]["anchor_radius"]["town"]) + float(GameWorldGen.data()["settings"]["water"]["clear_inner"])
	if float(s["max_radius"]) > ground - 1.0:
		bad.append("town_plans.json: max_radius must stay on the town's flat, dry ground (under %.0f)" % (ground - 1.0))
	if float(GameTravel.pin_setting("pin_clear_tiles")) < float(s["max_radius"]) + 2.0:
		bad.append("town_plans.json: max_radius must stay inside worldmap.json's pin_clear_tiles less two (a pin clears at the gate)")
	if int(s["extent"]) < int(ceil(float(s["max_radius"]))) + 6:
		bad.append("town_plans.json: extent must reach past the widest wall")
	for cls in ["town", "city"]:
		var span: Variant = s["radius"].get(cls)
		if typeof(span) != TYPE_ARRAY or (span as Array).size() != 2 or float(span[0]) > float(span[1]) or float(span[1]) > float(s["max_radius"]) or float(span[0]) < 16.0:
			bad.append("town_plans.json: radius.%s is [min, max], 16 up to max_radius" % cls)
	if float(s["radius"]["city"][0]) <= float(s["radius"]["town"][1]):
		bad.append("town_plans.json: a city's wall is bigger than any town's")
	var biggest := 0.0
	for m in GameVillagers.data()["monsters"]:
		biggest = maxf(biggest, GameVillagers.need_of(float(m.get("scale", 1.0))))
	var big: Dictionary = s["big_houses"]
	if int(big.get("count", 0)) < 1 or (big.get("sizes", []) as Array).is_empty():
		bad.append("town_plans.json: big_houses has a count of at least 1 and its sizes")
	else:
		for sz in big["sizes"]:
			if float(int(sz[0]) * int(sz[1])) < biggest:
				bad.append("town_plans.json: a big house of %dx%d is too small for the biggest monster of villagers.json (%.0f tiles)" % [int(sz[0]), int(sz[1]), biggest])
	if int(s["gate_width"]) != int(GameWalls.setting("gate_width")) or int(s["tower_len"]) != int(GameWalls.setting("tower_len")):
		bad.append("town_plans.json: gate_width and tower_len are walls.json's (the art is drawn for them)")
	if not (d["styles"] as Dictionary).has(str(s["roomiest"])):
		bad.append("town_plans.json: roomiest names no style")
	for st in d["styles"]:
		if float(d["styles"][st].get("weight", 0)) <= 0.0:
			bad.append("town_plans.json: the style %s has no weight" % st)
	for sh in d["shapes"]:
		if float(d["shapes"][sh].get("weight", 0)) <= 0.0:
			bad.append("town_plans.json: the shape %s has no weight" % sh)
	for t in d["kinds"]:
		for k in d["kinds"][t]:
			if not GameTown.data()["sizes"].has(str(k)) and str(k) != "board":
				bad.append("town_plans.json: kinds.%s names '%s', which has no size in towns.json" % [t, k])
	for c in s["cities"]:
		var a := GameWorldGen.anchor(str(c))
		if a.is_empty() or str(a["type"]) != "town":
			bad.append("town_plans.json: the city '%s' is no town" % c)
	if not bad.is_empty():
		return bad
	# every home town, on a few seeds: all its services stand, every door and gate is reached and the wall is whole
	for sd in int(s["check_seeds"]):
		for place in GameTown.towns():
			GameData.load_all()
			var services: Array = GameWorld.place(str(place)).get("services", [])
			var p := make(sd * 7919 + 13, str(place), road_angles(str(place)), services, str(place) == str(GameData.world["start"]), is_city_home(str(place)))
			if not bool(p["ok"]):
				bad.append("town_plans.json: %s on the seed %d has no room for all its buildings" % [place, sd])
			for msg in problems(p):
				bad.append("town_plans.json: %s on the seed %d: %s" % [place, sd, msg])
	return bad
