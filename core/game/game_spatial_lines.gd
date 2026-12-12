## A spatial index over straight segments (the roads): the same grid of buckets as GameSpatial, a segment kept in every bucket it touches,
## so the distance from a point to the nearest segment, and the segments near a point, are found by looking only round the point
## (the cost follows the roads near it, never all of them). The distance is the very expression the scan over every road took
## (a Vector2 projection, clamped), so the answer is the same bit for bit; segments keep their numbers in the order they were added.
class_name GameSpatialLines
extends RefCounted

const NONE := 1.0e18   # the distance with no segments

var cell := 64.0
var segs: Array = []           # [ax, az, bx, bz] each, as given
var _cells: Dictionary = {}    # tile_key(cell x, cell z) -> PackedInt32Array of segment numbers, ascending
var _lo := Vector2i(1 << 40, 1 << 40)
var _hi := Vector2i(-(1 << 40), -(1 << 40))


func _init(cell_size: float = 64.0) -> void:
	cell = maxf(cell_size, 1.0)


func size() -> int:
	return segs.size()


func _cell_of(v: float) -> int:
	return floori(v / cell)


## The distance from a point to a segment of [ax, az, bx, bz].
static func distance_to(r: Array, p: Vector2) -> float:
	var a := Vector2(float(r[0]), float(r[1]))
	var ab := Vector2(float(r[2]), float(r[3])) - a
	var t := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 0.0001), 0.0, 1.0)
	return p.distance_to(a + ab * t)


## Adds a segment; returns its number. It is kept in every bucket whose middle is within half a bucket's diagonal of it, so the
## bucket that holds the segment's closest point to any point is always one of them.
func add(ax: float, az: float, bx: float, bz: float) -> int:
	var i := segs.size()
	segs.append([ax, az, bx, bz])
	var a := Vector2(ax, az)
	var b := Vector2(bx, bz)
	var reach := cell * 0.7072 + 0.01
	for cz in range(_cell_of(minf(az, bz) - reach), _cell_of(maxf(az, bz) + reach) + 1):
		for cx in range(_cell_of(minf(ax, bx) - reach), _cell_of(maxf(ax, bx) + reach) + 1):
			var mid := Vector2((float(cx) + 0.5) * cell, (float(cz) + 0.5) * cell)
			var ab := b - a
			var t := clampf((mid - a).dot(ab) / maxf(ab.length_squared(), 0.0001), 0.0, 1.0)
			if mid.distance_to(a + ab * t) <= reach:
				var k := GameWorldGen.tile_key(cx, cz)
				var list: PackedInt32Array = _cells.get(k, PackedInt32Array())
				list.append(i)
				_cells[k] = list
				_lo = Vector2i(mini(_lo.x, cx), mini(_lo.y, cz))
				_hi = Vector2i(maxi(_hi.x, cx), maxi(_hi.y, cz))
	return i


## How far a point is from the nearest segment (NONE with no segments).
func nearest_distance(x: float, z: float) -> float:
	var best := NONE
	var p := Vector2(x, z)
	var n := segs.size()
	if n == 0:
		return NONE
	if n < GameSpatial.grid_from:
		for r in segs:
			best = minf(best, distance_to(r, p))
		return best
	var cx := _cell_of(x)
	var cz := _cell_of(z)
	var first := maxi(maxi(_lo.x - cx, cx - _hi.x), maxi(maxi(_lo.y - cz, cz - _hi.y), 0))
	var last := maxi(maxi(absi(cx - _lo.x), absi(cx - _hi.x)), maxi(absi(cz - _lo.y), absi(cz - _hi.y)))
	var looked := 0
	for ring in range(first, last + 1):
		var found := _ring(cx, cz, ring)
		looked += found[1]
		for i in found[0]:
			best = minf(best, distance_to(segs[i], p))
		if best < NONE and best * (1.0 + GameSpatial.MARGIN) + GameSpatial.SLACK <= float(ring) * cell:
			break
		if looked > 4 * n + 64:   # sparse and far: more buckets looked in than there are segments: scan them instead
			best = NONE
			for r in segs:
				best = minf(best, distance_to(r, p))
			break
	return best


func _ring(cx: int, cz: int, r: int) -> Array:   # [the segments of the ring's buckets, how many buckets it looked in]
	var out := PackedInt32Array()
	if r == 0:
		_take(cx, cz, out)
		return [out, 1]
	var looked := 0
	var x0 := maxi(cx - r, _lo.x)
	var x1 := mini(cx + r, _hi.x)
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
	return [out, looked]


func _take(cx: int, cz: int, out: PackedInt32Array) -> void:
	var list: Variant = _cells.get(GameWorldGen.tile_key(cx, cz))
	if list != null:
		out.append_array(list)


## The numbers of the segments that can lie within `r` tiles of a point (every one that does, and a few more), ascending, once each.
func near(x: float, z: float, r: float) -> PackedInt32Array:
	var out := PackedInt32Array()
	var n := segs.size()
	if n < GameSpatial.grid_from:
		for i in n:
			out.append(i)
		return out
	var lo_x := maxi(_cell_of(x - r), _lo.x)
	var hi_x := mini(_cell_of(x + r), _hi.x)
	var lo_z := maxi(_cell_of(z - r), _lo.y)
	var hi_z := mini(_cell_of(z + r), _hi.y)
	if (hi_x - lo_x + 1) * (hi_z - lo_z + 1) > 4 * n + 64:   # a wide reach over sparse buckets: every segment may be near
		for i in n:
			out.append(i)
		return out
	for cz in range(lo_z, hi_z + 1):
		for cx in range(lo_x, hi_x + 1):
			_take(cx, cz, out)
	out.sort()
	var dedup := PackedInt32Array()
	var last := -1
	for i in out:
		if i != last:
			dedup.append(i)
			last = i
	return dedup
