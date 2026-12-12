## A spatial index over the places of the world: points (anchors, zones, landmarks) and straight segments (roads), kept in a uniform
## grid of square buckets (`cell` tiles on a side, keyed with GameWorldGen.tile_key) so that a query looks only at the buckets round
## the point it is asked about, whatever the number of places: the cost follows the places NEAR the point, never all of them.
## The answers are those of a scan over every item in the order they were added: the nearest item is the first of the nearest
## (a tie goes to the lower number), `within` lists items in the order they were added, and distances are the same Vector2 lengths
## the scans took. A query searches rings of buckets outward from the point's own and stops once the nearest items found are closer than
## anything an unsearched ring can hold (with a margin for the rounding of a Vector2). A small index (under `GRID_FROM` items)
## simply scans: a ring search is not worth it for a few places, and both ways give the same answers.
## Items can be added at any time (the procedural places of the far world are added as they are made); nothing here is saved.
class_name GameSpatial
extends RefCounted

## The number of items from which the grid is searched instead of scanned (a test sets it to 0 to search the grid of any size).
static var grid_from := 48

const MARGIN := 1.0e-6   # relative slack on "closer than the next ring": covers the float32 rounding of a Vector2 length
const SLACK := 1.0e-3    # and an absolute one, in tiles

var cell := 64.0
var xs := PackedFloat64Array()
var zs := PackedFloat64Array()
var items: Array = []          # what each number stands for (a Dictionary or anything); `items[i]` is returned by the queries
var _cells: Dictionary = {}    # tile_key(cell x, cell z) -> PackedInt32Array of item numbers, ascending
var _lo := Vector2i(1 << 40, 1 << 40)   # the bounds, in cells, of the cells that hold something
var _hi := Vector2i(-(1 << 40), -(1 << 40))
var max_radius := 0.0          # the largest `radius` of any item added (for `within_reach`)


func _init(cell_size: float = 64.0) -> void:
	cell = maxf(cell_size, 1.0)


func size() -> int:
	return items.size()


func _cell_of(v: float) -> int:
	return floori(v / cell)


## Adds an item at a point; returns its number.
func add(x: float, z: float, item: Variant, radius: float = 0.0) -> int:
	var i := items.size()
	items.append(item)
	xs.append(x)
	zs.append(z)
	max_radius = maxf(max_radius, radius)
	_put(_cell_of(x), _cell_of(z), i)
	return i


func _put(cx: int, cz: int, i: int) -> void:
	var k := GameWorldGen.tile_key(cx, cz)
	var list: PackedInt32Array = _cells.get(k, PackedInt32Array())
	list.append(i)
	_cells[k] = list
	_lo = Vector2i(mini(_lo.x, cx), mini(_lo.y, cz))
	_hi = Vector2i(maxi(_hi.x, cx), maxi(_hi.y, cz))


func _dist(i: int, x: float, z: float) -> float:
	return Vector2(x - xs[i], z - zs[i]).length()


## The ring (Chebyshev distance `r` in cells) of buckets round (cx, cz), clipped to the buckets that hold something: [item numbers].
func _ring(cx: int, cz: int, r: int, out: PackedInt32Array) -> int:   # (returns how many buckets it looked in)
	var x0 := maxi(cx - r, _lo.x)
	var x1 := mini(cx + r, _hi.x)
	if r == 0:
		_take(cx, cz, out)
		return 1
	var looked := 0
	if cz - r >= _lo.y and cz - r <= _hi.y:
		for x in range(x0, x1 + 1):
			_take(x, cz - r, out)
		looked += x1 - x0 + 1
	if cz + r >= _lo.y and cz + r <= _hi.y:
		for x in range(x0, x1 + 1):
			_take(x, cz + r, out)
		looked += x1 - x0 + 1
	var z0 := maxi(cz - r + 1, _lo.y)
	var z1 := mini(cz + r - 1, _hi.y)
	if cx - r >= _lo.x and cx - r <= _hi.x:
		for z in range(z0, z1 + 1):
			_take(cx - r, z, out)
		looked += z1 - z0 + 1
	if cx + r >= _lo.x and cx + r <= _hi.x:
		for z in range(z0, z1 + 1):
			_take(cx + r, z, out)
		looked += z1 - z0 + 1
	return looked


func _take(cx: int, cz: int, out: PackedInt32Array) -> void:
	var list: Variant = _cells.get(GameWorldGen.tile_key(cx, cz))
	if list != null:
		out.append_array(list)


## The first ring that can hold anything for a point in bucket (cx, cz), and the last (the farthest corner of the bounds).
func _ring_span(cx: int, cz: int) -> Vector2i:
	var dx := maxi(maxi(_lo.x - cx, cx - _hi.x), 0)
	var dz := maxi(maxi(_lo.y - cz, cz - _hi.y), 0)
	var far := maxi(maxi(absi(cx - _lo.x), absi(cx - _hi.x)), maxi(absi(cz - _lo.y), absi(cz - _hi.y)))
	return Vector2i(maxi(dx, dz), far)


## Whether everything not yet searched (rings past `r`) is surely farther than `dist`.
func _done(dist: float, r: int) -> bool:
	return dist * (1.0 + MARGIN) + SLACK <= float(r) * cell


## The `k` nearest items to a point, nearest first (equal distances: the lower number first): [{i, dist}] (fewer when there are fewer items).
func nearest(x: float, z: float, k: int = 1) -> Array:
	var best: Array = []   # sorted by (dist, i), at most k
	var n := items.size()
	if n == 0 or k <= 0:
		return best
	if n < grid_from:
		for i in n:
			_offer(best, k, i, _dist(i, x, z))
		return best
	var cx := _cell_of(x)
	var cz := _cell_of(z)
	var span := _ring_span(cx, cz)
	var found := PackedInt32Array()
	var looked := 0
	for r in range(span.x, span.y + 1):
		found.clear()
		looked += _ring(cx, cz, r, found)
		for i in found:
			_offer(best, k, i, _dist(i, x, z))
		if best.size() >= k and _done(float(best[k - 1]["dist"]), r):
			break
		if looked > 4 * n + 64:   # sparse and far: more buckets looked in than there are items (the rings would only grow): scan them instead
			best.clear()
			for i in n:
				_offer(best, k, i, _dist(i, x, z))
			break
	return best


## Like `nearest`, but the order of the items at an equal distance is whatever `Array.sort_custom` made of the list of every item in the
## order they were added (what a scan that sorted them all gave: not stable, so only that very sort can say). Costs a sort of all the
## items, so it is for the rare point where `has_tie` says two of the nearest are equally near.
func nearest_sorted(x: float, z: float, k: int) -> Array:
	var ranked: Array = []
	for i in items.size():
		ranked.append([_dist(i, x, z), i])
	ranked.sort_custom(func(p, q): return p[0] < q[0])
	var out: Array = []
	for j in mini(k, ranked.size()):
		out.append({"i": int(ranked[j][1]), "dist": float(ranked[j][0])})
	return out


## Whether two of the items of a `nearest` answer are at the same distance.
static func has_tie(found: Array) -> bool:
	for j in range(1, found.size()):
		if float(found[j]["dist"]) == float(found[j - 1]["dist"]):
			return true
	return false


func _offer(best: Array, k: int, i: int, dist: float) -> void:
	var at := best.size()
	if at >= k:
		var last: Dictionary = best[k - 1]
		if dist > float(last["dist"]) or (dist == float(last["dist"]) and i > int(last["i"])):
			return
		best.pop_back()
		at = best.size()
	while at > 0 and (dist < float(best[at - 1]["dist"]) or (dist == float(best[at - 1]["dist"]) and i < int(best[at - 1]["i"]))):
		at -= 1
	best.insert(at, {"i": i, "dist": dist})


## The numbers of the items within `r` tiles of a point (their distance at most r), in the order they were added.
func within(x: float, z: float, r: float) -> PackedInt32Array:
	var out := PackedInt32Array()
	var n := items.size()
	if n == 0 or r < 0.0:
		return out
	if n < grid_from:
		for i in n:
			if _dist(i, x, z) <= r:
				out.append(i)
		return out
	var lo_x := maxi(_cell_of(x - r - SLACK), _lo.x)
	var hi_x := mini(_cell_of(x + r + SLACK), _hi.x)
	var lo_z := maxi(_cell_of(z - r - SLACK), _lo.y)
	var hi_z := mini(_cell_of(z + r + SLACK), _hi.y)
	if (hi_x - lo_x + 1) * (hi_z - lo_z + 1) > 4 * n + 64:   # a wide reach over sparse buckets: scan the items
		for i in n:
			if _dist(i, x, z) <= r:
				out.append(i)
		return out
	for cz in range(lo_z, hi_z + 1):
		for cx in range(lo_x, hi_x + 1):
			var list: Variant = _cells.get(GameWorldGen.tile_key(cx, cz))
			if list != null:
				for i in list:
					if _dist(i, x, z) <= r:
						out.append(i)
	out.sort()
	return out


## Items whose own radius reaches within `reach` tiles of a point: every item with (distance - its radius) <= reach, and possibly a few
## more at the margin (a caller applies its own exact test), in the order they were added.
func within_reach(x: float, z: float, reach: float) -> PackedInt32Array:
	var wide := within(x, z, max_radius + reach + SLACK)
	return wide
