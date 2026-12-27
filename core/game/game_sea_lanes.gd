## Which waters join: the search for a way over the sea between two shores (data/world/boats.json `lanes`, checked by GameBoat.validate; used by
## GameBoat's longer voyages and its ferries). Pure: a function of the seed, the world and far land generations in force and the two places; no
## dice, nothing saved, and what is kept (`_deep`, `_bridges`, both capped) only saves time.
##
## The open sea is asked of the far land's continent field alone, never of its tiles: a point is DEEP where the field is so low that no bump of
## the height noise can stand dry in it (`deep_level`), or in the moat round the home map. A lane (`lane`) is an A* over a lattice of `step`
## tiles whose nodes are deep, at most `nodes` of them opened, then drawn straight where the straight way is deep all along (`_open`, looked at
## every `look` tiles). A land bridge is not in the continent field: a way that would cross one (within the bridge's width, its beach and its
## wander of the line between its ends) is not open, so the search goes round it or finds nothing. A shore's own water is joined to the deep by
## `out_to_sea`: tile by tile from the water beside the bank, over water all the way, toward lower land, at most `out_nodes` steps of
## `out_step` tiles. A lake, or a sea a bridge or the land shuts in, therefore has no way out or no lane: water that is not connected is not crossed.
class_name GameSeaLanes
extends RefCounted

const HOME_HOP := 5.0      # tiles between the looks for a home town's harbour, along each way
const HARBOUR_TRIES := 4   # ways that meet the sea a harbour is tried for on
const NONE := GameWorldGen.NOWHERE
const KEEP := 60000   # (the deep looks and the bridge lists kept before they are let go)
const DIRS := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 1), Vector2i(-1, 1), Vector2i(1, -1), Vector2i(-1, -1)]

static var _set: Dictionary = {}
static var _deep: Dictionary = {}      # tile_key of a lattice node -> whether it is deep
static var _bridges: Dictionary = {}   # tile_key of a crossing's cell -> its bridge (GameFarLand.link), {} for none
static var _for := []                  # the [seed, far generation] they were looked up for
static var opened := 0                 # nodes the last search opened (tests and measurements)


static func setting(key: String) -> Variant:
	if _set.is_empty():
		_set = GameData.load_json("res://data/world/boats.json")["lanes"]
	return _set[key]


static func _sync(seed_value: int) -> void:
	if _for != [seed_value, GameFarLand.gen_now()] or _deep.size() > KEEP or _bridges.size() > KEEP:
		_for = [seed_value, GameFarLand.gen_now()]
		_deep = {}
		_bridges = {}


## The continent field's level under which every tile is water: the lie of the land there (GameFarLand._lift) with the tallest bump on it
## (`flat_amp`; the rugged and hot ground's taller ones are gated off under the sea) rounds below the sea level.
static func deep_level(f: Dictionary) -> float:
	return -(3.5 + float(f["flat_amp"])) / float(f["sea_floor"]) - 0.002


## Whether a point is open sea for sure: the home map's moat, or far land under `deep_level`. The home map itself is never (its water is asked
## tile by tile), nor is anything off the world.
static func deep(seed_value: int, x: float, z: float, f: Dictionary) -> bool:
	var tx := floori(x)
	var tz := floori(z)
	if GameWorldGen.in_moat(tx, tz):
		return true
	if GameWorldGen.in_home(tx, tz) or not GameWorldGen.in_world(tx, tz):
		return false
	return GameFarLand.continent(seed_value, x, z, f) < deep_level(f)


static func _node_deep(seed_value: int, n: Vector2i, step: int, f: Dictionary) -> bool:
	var key := GameWorldGen.tile_key(n.x, n.y)
	var v: Variant = _deep.get(key)
	if v == null:
		v = deep(seed_value, float(n.x * step), float(n.y * step), f)
		_deep[key] = v
	return v


## Where the straight way between two points crosses a land bridge: comes within its width, its beach and its wander of its line: the
## share of the way (0 to 1) at which the first is met, 2.0 for none.
static func bridge_on(seed_value: int, a: Vector2, b: Vector2, f: Dictionary) -> float:
	if not f.has("bridges"):
		return 2.0
	var bs: Dictionary = f["bridges"]
	var g := float(bs["cell"])
	var room := GameFarLand._room(bs)
	var first := 2.0
	var memo := GameWorldGen.link_memo(seed_value)
	for c in range(floori((minf(a.y, b.y) - room) / g), floori((maxf(a.y, b.y) + room) / g) + 1):
		for k in range(floori((minf(a.x, b.x) - room) / g), floori((maxf(a.x, b.x) + room) / g) + 1):
			var key := GameWorldGen.tile_key(k, c)
			var l: Variant = _bridges.get(key)
			if l == null:
				if not memo.has(key):   # (under the key and in the shape `GameFarLand.bridge_at` keeps them)
					memo[key] = GameFarLand.link(seed_value, f, k, c, memo)
				l = memo[key] if str((memo[key] as Dictionary).get("kind", "")) == "bridge" else {}
				_bridges[key] = l
			if (l as Dictionary).is_empty():
				continue
			var near := float(l["half"]) + float(bs["edge"]) + float(bs["wiggle"]) + 2.0
			var p: Vector2 = l["a"]
			var q: Vector2 = l["b"]
			var pts := Geometry2D.get_closest_points_between_segments(a, b, p, q)
			if pts[0].distance_to(pts[1]) <= near:
				first = minf(first, a.distance_to(pts[0]) / maxf(1.0, a.distance_to(b)))
	return first


## Whether the straight way between two deep points is deep all along (looked at every `look` tiles) and crosses no land bridge.
static func _open(seed_value: int, a: Vector2, b: Vector2, f: Dictionary, look: float) -> bool:
	var n := ceili(a.distance_to(b) / look)
	for i in range(1, n):
		var p := a.lerp(b, float(i) / float(n))
		if not deep(seed_value, p.x, p.y, f):
			return false
	return bridge_on(seed_value, a, b, f) > 1.0


## The way over the open sea from one deep point to another: {found, tiles, path (Vector2, both ends in it)}. See the class note. The answer is
## the same both ways round (the search always starts from the lesser end), so a passage that can be made can be made back.
static func lane(seed_value: int, from: Vector2, to: Vector2) -> Dictionary:
	_sync(seed_value)
	opened = 0
	if to.x < from.x or (to.x == from.x and to.y < from.y):
		var r := lane(seed_value, to, from)
		(r["path"] as Array).reverse()
		return r
	var f := GameFarLand.settings()
	var look := float(setting("look"))
	if not deep(seed_value, from.x, from.y, f) or not deep(seed_value, to.x, to.y, f):
		return {"found": false, "tiles": 0, "path": []}
	if _open(seed_value, from, to, f, look):
		return {"found": true, "tiles": ceili(from.distance_to(to)), "path": [from, to]}
	var step := int(setting("step"))
	var budget := int(setting("nodes"))
	var shut := {}   # an edge found to cross a bridge or a neck of land the lattice stepped over: [node, node] -> true
	for attempt in int(setting("tries")):
		var way := _search(seed_value, from, to, f, step, budget - opened, shut)
		if way.is_empty():
			break
		var bad := false
		for i in range(1, way.size()):
			if not _open(seed_value, way[i - 1], way[i], f, look):
				shut[[way[i - 1], way[i]]] = true
				shut[[way[i], way[i - 1]]] = true
				bad = true
		if bad:
			continue
		way = _straighten(seed_value, way, f, look)
		var n := 0.0
		for i in range(1, way.size()):
			n += (way[i - 1] as Vector2).distance_to(way[i])
		return {"found": true, "tiles": ceili(n), "path": way}
	return {"found": false, "tiles": 0, "path": []}


## The lattice's corners round a point that are deep, nearest first.
static func _corners(seed_value: int, p: Vector2, step: int, f: Dictionary) -> Array:
	var c := Vector2i(floori(p.x / float(step)), floori(p.y / float(step)))
	var out: Array = []
	for o in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1)]:
		if _node_deep(seed_value, c + o, step, f):
			out.append(c + o)
	return out


## The A* itself: points from `from` to `to` by way of the lattice, [] when none is found within `budget` nodes.
static func _search(seed_value: int, from: Vector2, to: Vector2, f: Dictionary, step: int, budget: int, shut: Dictionary) -> Array:
	var goals := {}
	for g in _corners(seed_value, to, step, f):
		if not shut.has([Vector2(g * step), to]):
			goals[g] = true
	if goals.is_empty():
		return []
	var heap := Heap.new()
	var cost := {}
	var came := {}
	var shy := float(setting("greed"))   # (over 1: fewer nodes opened for a way at most that much longer, which `_straighten` mostly takes back)
	for s in _corners(seed_value, from, step, f):
		var at := Vector2(s * step)
		if shut.has([from, at]):
			continue
		cost[s] = from.distance_to(at)
		heap.push(float(cost[s]) + at.distance_to(to) * shy, s)
	var done := {}
	while not heap.is_empty() and budget > 0:
		var n: Vector2i = heap.pop()
		if done.has(n):
			continue
		done[n] = true
		budget -= 1
		opened += 1
		var here := Vector2(n * step)
		if goals.has(n):
			var out: Array = [to, here]
			while came.has(n):
				n = came[n]
				out.append(Vector2(n * step))
			out.append(from)
			out.reverse()
			return out
		for dir in DIRS:
			var m: Vector2i = n + dir
			if done.has(m) or not _node_deep(seed_value, m, step, f):
				continue
			var there := Vector2(m * step)
			if not shut.is_empty() and shut.has([here, there]):
				continue
			var c := float(cost[n]) + here.distance_to(there)
			if c < float(cost.get(m, INF)):
				cost[m] = c
				came[m] = n
				heap.push(c + there.distance_to(to) * shy, m)
	return []


## The way with every corner that can be cut taken out: from each point straight to the furthest later one the open sea lets it (the whole way
## first, then half as far, and so on).
static func _straighten(seed_value: int, way: Array, f: Dictionary, look: float) -> Array:
	var out: Array = [way[0]]
	var i := 0
	while i < way.size() - 1:
		var j := way.size() - 1
		while j > i + 1 and not _open(seed_value, way[i], way[j], f, look):
			j = i + maxi(1, (j - i) / 2)
		out.append(way[j])
		i = j
	return out


## The body of water at a tile with nothing built or placed on it ("sea", "lake", "river", "ford", "" for dry land): the home map's own, and
## the far land's before its places, so it is the same whatever is loaded round the heir.
static func water_body(seed_value: int, x: int, z: int) -> String:
	if not GameWorldGen.in_world(x, z):
		return ""
	if GameWorldGen.is_open_sea(x, z):
		return "sea"
	if GameWorldGen.in_home(x, z):
		return GameWorldGen.body_at(seed_value, x, z)
	return str(GameFarLand.natural(seed_value, x, z, GameWorldGen.link_memo(seed_value))[2])


## From a water tile out to the open sea: {found, tiles, at (the deep point come to)}. Steps of `out_step` tiles over water at every tile, the
## lowest ground first (the home map: the nearest to its moat first), at most `out_nodes` of them; not found from a lake or a river too narrow.
static func out_to_sea(seed_value: int, t: Vector2i) -> Dictionary:
	var s := OutSearch.new(seed_value, t)
	s.advance(-1)
	return s.result


## The search of `out_to_sea`, which can be cut up: `advance` goes on until it has looked at `most` tiles or ways more (-1: to its end) and says
## whether it is done; `result` is the same however it was cut.
class OutSearch:
	var result := {}
	var looks := 0   # tiles asked for and ways tried so far
	var _none := {}
	var _seed := 0
	var _f := {}
	var _step := 0
	var _budget := 0
	var _heap := Heap.new()
	var _cost := {}
	var _done := {}
	var _wet := {}
	var _at := Vector2i.ZERO   # the point being gone out from, and the next of the eight ways from it
	var _way := 8

	func _init(seed_value: int, t: Vector2i) -> void:
		_seed = seed_value
		_none = {"found": false, "tiles": 0, "at": Vector2(t)}
		_f = GameFarLand.settings()
		if GameSeaLanes.deep(_seed, float(t.x), float(t.y), _f):
			result = {"found": true, "tiles": 0, "at": Vector2(t)}
			return
		if not GameWorldGen.in_home(t.x, t.y) and GameFarLand.continent(_seed, float(t.x), float(t.y), _f) > float(GameSeaLanes.setting("inland")):
			result = _none   # (well up on the land: a lake or a river far from any shore)
			return
		_step = int(GameSeaLanes.setting("out_step"))
		_budget = int(GameSeaLanes.setting("out_nodes"))
		_cost[t] = 0.0
		_heap.push(0.0, t)

	func advance(most: int) -> bool:
		var from := looks
		while result.is_empty() and (most < 0 or looks - from < most):
			if _way >= DIRS.size():
				if _heap.is_empty() or _budget <= 0:
					result = _none
					break
				looks += 1
				var p: Vector2i = _heap.pop()
				if _done.has(p):
					continue
				_done[p] = true
				_budget -= 1
				_at = p
				_way = 0
			var dir: Vector2i = DIRS[_way]
			_way += 1
			looks += 1
			_go(dir)
		return not result.is_empty()

	func _go(dir: Vector2i) -> void:
		var q: Vector2i = _at + dir * _step
		if _done.has(q) or _cost.has(q):
			return
		for i in range(1, _step + 1):
			var m: Vector2i = _at + dir * i
			var w: Variant = _wet.get(m)
			if w == null:
				looks += 1
				w = GameSeaLanes.water_body(_seed, m.x, m.y) != ""
				_wet[m] = w
			if not w:
				return
		_cost[q] = float(_cost[_at]) + Vector2(dir).length() * float(_step)
		var fq := Vector2(q)
		if GameSeaLanes.deep(_seed, fq.x, fq.y, _f):
			result = {"found": true, "tiles": ceili(float(_cost[q])), "at": fq}
			return
		var rank: float
		if GameWorldGen.in_home(q.x, q.y):
			var side := float(GameWorldGen.home_size())
			rank = minf(minf(fq.x, side - fq.x), minf(fq.y, side - fq.y))
		else:
			rank = GameFarLand.continent(_seed, fq.x, fq.y, _f) * 1000.0
		_heap.push(rank, q)


## The nearest shore of the sea to a point inland, for a place's harbour: {found, shore (the last dry tile on the way to the sea), water (the
## first water tile past it), out (`out_to_sea` from there)}. Looked for along 16 ways out to `reach` tiles, the nearest sea first; a way whose
## water has no way out to the open sea is passed over (four such at most).
static func harbour(seed_value: int, at: Vector2i, reach: int) -> Dictionary:
	var s := HarbourSearch.new(seed_value, at, reach)
	s.advance(-1)
	return s.result


## The search of `harbour`, which can be cut up as `OutSearch` can: along the ways a ring at a time, then the water's edge of the way that met
## the sea, then the way out from it.
class HarbourSearch:
	var result := {}
	var looks := 0
	var _seed := 0
	var _f := {}
	var _home := false
	var _c := Vector2.ZERO
	var _hop := 0.0
	var _reach := 0.0
	var _level := 0.0
	var _ways: Array = []   # the ways not yet at the sea
	var _row: Array = []    # those of this ring still to look along
	var _r := 0.0
	var _tries := HARBOUR_TRIES
	var _edge: EdgeWalk = null
	var _out: OutSearch = null

	func _init(seed_value: int, at: Vector2i, reach: int) -> void:
		_seed = seed_value
		_f = GameFarLand.settings()
		_home = GameWorldGen.in_home(at.x, at.y)
		_c = Vector2(at)
		_hop = HOME_HOP if _home else 32.0
		_reach = float(reach)
		_level = (-3.5 / float(_f["sea_floor"]))   # (where the smooth lie of the land meets the sea)
		for k in 16:
			_ways.append(Vector2.RIGHT.rotated(TAU * float(k) / 16.0))

	func advance(most: int) -> bool:
		var from := looks
		while result.is_empty() and (most < 0 or looks - from < most):
			if _out != null:
				var was := _out.looks
				var done := _out.advance(-1 if most < 0 else most - (looks - from))
				looks += _out.looks - was
				if done and bool(_out.result["found"]):
					result = {"found": true, "shore": _edge.result["shore"], "water": _edge.result["water"], "out": _out.result}
				elif done:
					_out = null
					_edge = null
			elif _edge != null:
				looks += 1
				if _edge.step():
					if _edge.result.is_empty():
						_edge = null
					else:
						_out = OutSearch.new(_seed, _edge.result["water"])
			elif _tries <= 0:
				result = {"found": false}
			elif _row.is_empty():
				_r += _hop
				_row = _ways.duplicate()
				if _r > _reach or _ways.is_empty():
					result = {"found": false}
			else:
				_look_along(_row.pop_front())
		return not result.is_empty()

	func _look_along(way: Vector2) -> void:
		looks += 1
		var p: Vector2 = _c + way * _r
		var sea := false
		if _home:
			sea = GameSeaLanes.water_body(_seed, floori(p.x), floori(p.y)) == "sea"
		else:
			sea = GameFarLand.continent(_seed, p.x, p.y, _f) < _level
		if sea:
			_ways.erase(way)
			_tries -= 1
			_edge = EdgeWalk.new(_seed, _c + way * maxf(0.0, _r - _hop * 2.0), way, int(GameSeaLanes.setting("edge")))


## Goes on with the search for a place's harbour by about `most` looks, from where `at_look` ({i (looks so far), search}, {} to begin) had come
## to; true once it is over, and `at_look`'s search has the `result`, the very one `harbour` finds in one go.
static func look_ahead(seed_value: int, at: Vector2i, reach: int, at_look: Dictionary, most: int) -> bool:
	if at_look.is_empty():
		at_look["search"] = HarbourSearch.new(seed_value, at, reach)
	var s: HarbourSearch = at_look["search"]
	var done := s.advance(most)
	at_look["i"] = s.looks
	return done


## The water's edge met walking from a point along a way, at most `most` tiles, a tile a `step` (true once it is over): `result` is {shore (the
## last dry tile), water (the first of the sea)}, {} for none.
class EdgeWalk:
	var result := {}
	var _seed := 0
	var _from := Vector2.ZERO
	var _way := Vector2.ZERO
	var _most := 0
	var _i := 0
	var _prev := Vector2i.ZERO

	func _init(seed_value: int, from: Vector2, way: Vector2, most: int) -> void:
		_seed = seed_value
		_from = from
		_way = way
		_most = most
		_prev = Vector2i(roundi(from.x), roundi(from.y))

	func step() -> bool:
		if _i > _most:
			return true
		var p := _from + _way * float(_i)
		var t := Vector2i(roundi(p.x), roundi(p.y))
		var body: String = GameSeaLanes.water_body(_seed, t.x, t.y)
		_i += 1
		if body == "sea":
			if _i > 1:   # (it begins in the sea: no edge)
				result = {"shore": _prev, "water": t}
			return true
		if body == "":
			_prev = t
		return _i > _most


## The first shore met sailing from a deep point along a way, at most `most` tiles: {coast (the point where the land stands over the sea), tiles},
## {} for open sea all the way (or a land bridge or the home map's shore in the way, which are no landing here).
static func shore_along(seed_value: int, from: Vector2, way: Vector2, most: float) -> Dictionary:
	var f := GameFarLand.settings()
	var hop := float(setting("step"))
	var r := hop
	while r <= most:
		var p := from + way * r
		var t := Vector2i(floori(p.x), floori(p.y))
		if not GameWorldGen.in_world(t.x, t.y) or GameWorldGen.in_home(t.x, t.y):
			return {}
		if not GameWorldGen.in_moat(t.x, t.y) and GameFarLand.continent(seed_value, p.x, p.y, f) >= 0.0:
			var lo := r - hop
			while r - lo > 8.0:
				var m := (lo + r) * 0.5
				var q := from + way * m
				if GameFarLand.continent(seed_value, q.x, q.y, f) >= 0.0:
					r = m
				else:
					lo = m
			var coast := from + way * r
			if bridge_on(seed_value, from, coast, f) <= 1.0:
				return {}
			return {"coast": coast, "tiles": ceili(r)}
		r += hop
	return {}


## A small binary heap of [rank, thing], the least rank out first (equal ranks: the one put in first).
class Heap:
	var _a: Array = []
	var _n := 0

	func is_empty() -> bool:
		return _a.is_empty()

	func _less(p: Array, q: Array) -> bool:
		return p[0] < q[0] or (p[0] == q[0] and p[1] < q[1])

	func push(rank: float, thing: Variant) -> void:
		_n += 1
		_a.append([rank, _n, thing])
		var i := _a.size() - 1
		while i > 0:
			var up := (i - 1) >> 1
			if not _less(_a[i], _a[up]):
				break
			var t: Array = _a[i]
			_a[i] = _a[up]
			_a[up] = t
			i = up

	func pop() -> Variant:
		var top: Array = _a[0]
		var last: Array = _a.pop_back()
		if not _a.is_empty():
			_a[0] = last
			var i := 0
			while true:
				var l := i * 2 + 1
				if l >= _a.size():
					break
				if l + 1 < _a.size() and _less(_a[l + 1], _a[l]):
					l += 1
				if not _less(_a[l], _a[i]):
					break
				var t: Array = _a[i]
				_a[i] = _a[l]
				_a[l] = t
				i = l
		return top[2]
