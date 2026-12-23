## What one 16 x 16 block of tiles needs of the lists and noise fields the land is worked out from, looked up once for the block and not
## once a tile: only the places, roads and zones that can matter to a tile inside it (the others are farther than those whatever the tile),
## and each noise field over all its tiles from the few lattice points under it. It only saves time: every answer is the very one a scan of
## the whole list (GameSpatial, GameSpatialLines) or GameWorldGen._fbm gives, bit for bit, ties and all (tests/test_game_land_block.gd).
##
## A block belongs to the thread that made it. GameWorldGen.surface_chunk_values makes one for its own call (on a worker or not) and lets it
## go; the main thread keeps the last few in GameWorldGen (`_block`). It reads the indexes and writes nothing but itself. What it picked out
## of an index is picked again when that index is another one or has grown, and its noise when another seed asks, so it never outlives a change of the places.
class_name GameLandBlock
extends RefCounted

const SIDE := 16
const REACH := 11.4        # from the middle of the block to any point of it at most (half the diagonal, 11.314, and some)
const SLACK := 0.01        # and the rounding of a Vector2 length, added to a share of the distance (`_loose`)

var x0 := 0
var z0 := 0
var mid_x := 0.0
var mid_z := 0.0
var lattice := 0           # lattice points of noise worked out (tests: a count of work, not of time)
var looked := 0            # places and roads measured to a tile (tests)

var _seed := 0                        # the seed the noise fields and `_blend` are of
var _near_of: GameSpatial = null      # the zones' index the nearest were picked from, and its size then
var _near_n := 0
var _near := PackedInt32Array()       # the zones that can be a tile's nearest, ascending
var _reach_of: GameSpatial = null
var _reach_n := 0
var _reaches := {}                    # a reach -> the zones whose ground can come that near a tile, ascending
var _roads_of: GameSpatialLines = null
var _roads_n := 0
var _roads := PackedInt32Array()      # the roads that can be a tile's nearest
var _road_least := 0.0                # no tile of the block is nearer a road than this
var _blend_of: GameSpatial = null
var _blend_n := 0
var _blend := PackedInt32Array()      # the places that can be among the nearest few of a tile once it is warped, ascending
var _blend_base := PackedFloat64Array()   # and their biomes' base and amp
var _blend_amp := PackedFloat64Array()
var _fields := {}                     # a noise field's tag -> its value on each tile


func _init(cx: int, cz: int) -> void:
	x0 = cx * SIDE
	z0 = cz * SIDE
	mid_x = float(x0) + SIDE * 0.5
	mid_z = float(z0) + SIDE * 0.5


static func _loose(dist: float) -> float:
	return dist + SLACK + dist * 1.0e-6


## Lets go of what was worked out from another seed.
func _take_seed(seed_value: int) -> void:
	_seed = seed_value
	_fields = {}
	_blend_of = null


# ---------------------------------------------------------------- places and roads

## GameSpatial.nearest(x, z, 1) for a point of the block: {i, dist} of the nearest item, or {}.
func nearest(idx: GameSpatial, x: float, z: float) -> Dictionary:
	if _near_of != idx or _near_n != idx.size():
		_near_of = idx
		_near_n = idx.size()
		var first := idx.nearest(mid_x, mid_z, 1)
		_near = PackedInt32Array() if first.is_empty() else idx.within(mid_x, mid_z, _loose(float(first[0]["dist"]) + 2.0 * REACH))
	var best := -1
	var best_d := INF
	for i in _near:
		var dist := Vector2(x - idx.xs[i], z - idx.zs[i]).length()
		if dist < best_d:   # (ascending: of two as near, the earlier one)
			best_d = dist
			best = i
	looked += _near.size()
	return {} if best < 0 else {"i": best, "dist": best_d}


## What the warp of GameWorldGen.blend can do to the block's tiles, and the places that can then be among a tile's nearest `k`: picked
## round where the warped tiles lie (the warp's two noise fields over the block; toward no warp at all beside a place, where it fades).
func _pick_blend(idx: GameSpatial, seed_value: int, near: float, k: int, s: Dictionary, biomes: Dictionary) -> void:
	_blend_of = idx
	_blend_n = idx.size()
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	fbm(seed_value, 11, x0, z0, float(s["warp_scale"]), 2)
	fbm(seed_value, 13, x0, z0, float(s["warp_scale"]), 2)
	var fx: PackedFloat64Array = _fields[11]
	var fz: PackedFloat64Array = _fields[13]
	for i in SIDE * SIDE:
		lo = Vector2(minf(lo.x, fx[i]), minf(lo.y, fz[i]))
		hi = Vector2(maxf(hi.x, fx[i]), maxf(hi.y, fz[i]))
	lo = (lo - Vector2(0.5, 0.5)) * 2.0 * float(s["warp_amp"])
	hi = (hi - Vector2(0.5, 0.5)) * 2.0 * float(s["warp_amp"])
	if near - 2.0 * REACH < float(s["anchor_lock"]) + 1.0:   # (some tile's warp may be fading: anywhere from none to all of it)
		lo = Vector2(minf(lo.x, 0.0), minf(lo.y, 0.0))
		hi = Vector2(maxf(hi.x, 0.0), maxf(hi.y, 0.0))
	var at := Vector2(mid_x, mid_z) + (lo + hi) * 0.5
	var out := REACH + (hi - lo).length() * 0.5 + 0.1
	var few := idx.nearest(at.x, at.y, k)
	_blend = idx.within(at.x, at.y, 1.0e12 if few.size() < k else _loose(float(few[k - 1]["dist"]) + 2.0 * out))
	_blend_base = PackedFloat64Array()
	_blend_amp = PackedFloat64Array()
	for i in _blend:
		var b: Dictionary = biomes[str((idx.items[i] as Dictionary)["biome"])]
		_blend_base.append(float(b["base"]))
		_blend_amp.append(float(b["amp"]))


## GameWorldGen.blend on a tile of the block, `near` its nearest_anchor: the same sums in the same order. {} where two of the nearest places
## are equally near (GameWorldGen has the rule for that rare tile).
func blend(idx: GameSpatial, seed_value: int, x: float, z: float, near: float, s: Dictionary, biomes: Dictionary) -> Dictionary:
	if seed_value != _seed:
		_take_seed(seed_value)
	var k := int(s["blend_nearest"])
	if _blend_of != idx or _blend_n != idx.size():
		_pick_blend(idx, seed_value, near, k + 1, s, biomes)
	var amp_w := float(s["warp_amp"]) * clampf(near / float(s["anchor_lock"]), 0.0, 1.0)
	var t := (int(z) - z0) * SIDE + int(x) - x0
	var wx := x + ((_fields[11] as PackedFloat64Array)[t] - 0.5) * 2.0 * amp_w
	var wz := z + ((_fields[13] as PackedFloat64Array)[t] - 0.5) * 2.0 * amp_w
	var ds := PackedFloat64Array()   # the nearest k + 1 so far, nearest first, and where in `_blend` each is
	var js := PackedInt32Array()
	var n := 0
	for j in _blend.size():
		var i := _blend[j]
		var dist: float = Vector2(wx - idx.xs[i], wz - idx.zs[i]).length()
		if n > k and dist >= ds[k]:   # (as near as the last kept: the earlier one stays)
			continue
		var at := n
		if n <= k:
			ds.append(dist)
			js.append(j)
			n += 1
		else:
			at = k
		while at > 0 and dist < ds[at - 1]:
			ds[at] = ds[at - 1]
			js[at] = js[at - 1]
			at -= 1
		ds[at] = dist
		js[at] = j
	looked += _blend.size()
	for j in range(1, n):
		if ds[j] == ds[j - 1]:
			return {}
	var power := float(s["blend_power"])
	var wsum := 0.0
	var base := 0.0
	var amp := 0.0
	for j in mini(k, n):
		var w := 1.0 / pow(ds[j] + 1.0, power)
		wsum += w
		base += w * _blend_base[js[j]]
		amp += w * _blend_amp[js[j]]
	return {"biome": str((idx.items[_blend[js[0]]] as Dictionary)["biome"]), "base": base / wsum, "amp": amp / wsum}


## GameWorldGen.zones_near for a point of the block.
func zones_near(idx: GameSpatial, x: float, z: float, reach: float) -> Array:
	if _reach_of != idx or _reach_n != idx.size():
		_reach_of = idx
		_reach_n = idx.size()
		_reaches = {}
	var some: Variant = _reaches.get(reach)
	if some == null:
		var list := PackedInt32Array()
		for i in idx.within(mid_x, mid_z, _loose(idx.max_radius + maxf(reach, 0.0) + REACH)):
			if idx._dist(i, mid_x, mid_z) - float(idx.items[i]["radius"]) <= _loose(reach + REACH):
				list.append(i)
		some = list
		if _reaches.size() >= 16:   # (a handful of reaches is asked; never more kept than that)
			_reaches = {}
		_reaches[reach] = some
	var out: Array = []
	for i in some as PackedInt32Array:
		var a: Dictionary = idx.items[i]
		if Vector2(x - float(a["x"]), z - float(a["z"])).length() - float(a["radius"]) <= reach:
			out.append(a)
	looked += (some as PackedInt32Array).size()
	return out


func _pick_roads(idx: GameSpatialLines) -> void:
	_roads_of = idx
	_roads_n = idx.size()
	_roads = PackedInt32Array()
	var dist := idx.nearest_distance(mid_x, mid_z)
	_road_least = maxf(0.0, dist - REACH - SLACK - dist * 1.0e-6)
	if dist >= GameSpatialLines.NONE:
		return
	var most := _loose(dist + 2.0 * REACH)
	var mid := Vector2(mid_x, mid_z)
	for i in idx.near(mid_x, mid_z, most):
		if GameSpatialLines.distance_to(idx.segs[i], mid) <= most:
			_roads.append(i)


## GameSpatialLines.nearest_distance for a point of the block.
func road_distance(idx: GameSpatialLines, x: float, z: float) -> float:
	if _roads_of != idx or _roads_n != idx.size():
		_pick_roads(idx)
	var best := GameSpatialLines.NONE
	var p := Vector2(x, z)
	for i in _roads:
		best = minf(best, GameSpatialLines.distance_to(idx.segs[i], p))
	looked += _roads.size()
	return best


## A distance no point of the block is nearer a road than: over a reach, no tile of the block need be asked.
func road_least(idx: GameSpatialLines) -> float:
	if _roads_of != idx or _roads_n != idx.size():
		_pick_roads(idx)
	return _road_least


# ---------------------------------------------------------------- noise

## GameWorldGen._fbm on a tile of the block (whole tiles). The field is worked out for the whole block at the first ask, so ask it only of
## a field most tiles want. A tag stands for one field: the same `scale` and `octaves` each time.
func fbm(seed_value: int, tag: int, x: int, z: int, scale: float, octaves: int) -> float:
	if seed_value != _seed:
		_take_seed(seed_value)
	var f: Variant = _fields.get(tag)
	if f == null:
		f = _fbm_field(seed_value, tag, scale, octaves)
		_fields[tag] = f
	return (f as PackedFloat64Array)[(z - z0) * SIDE + x - x0]


## GameWorldGen._noise(seed, tag, x / over, z / over) on a tile of the block, as `fbm`.
func noise(seed_value: int, tag: int, x: int, z: int, over: float) -> float:
	if seed_value != _seed:
		_take_seed(seed_value)
	var f: Variant = _fields.get(tag)
	if f == null:
		var xs := PackedFloat64Array()
		var zs := PackedFloat64Array()
		for i in SIDE:
			xs.append(float(x0 + i) / over)
			zs.append(float(z0 + i) / over)
		var sum := PackedFloat64Array()
		sum.resize(SIDE * SIDE)
		_add_layer(sum, seed_value, tag, xs, zs, 1.0)
		f = sum
		_fields[tag] = f
	return (f as PackedFloat64Array)[(z - z0) * SIDE + x - x0]


func _fbm_field(seed_value: int, tag: int, scale: float, octaves: int) -> PackedFloat64Array:
	var sum := PackedFloat64Array()
	sum.resize(SIDE * SIDE)
	var norm := 0.0
	var amp := 1.0
	var freq := 1.0 / scale
	var xs := PackedFloat64Array()
	xs.resize(SIDE)
	var zs := PackedFloat64Array()
	zs.resize(SIDE)
	for o in octaves:
		for i in SIDE:
			xs[i] = float(x0 + i) * freq
			zs[i] = float(z0 + i) * freq
		_add_layer(sum, seed_value, tag + o * 7, xs, zs, amp)
		norm += amp
		amp *= 0.5
		freq *= 2.0
	for i in SIDE * SIDE:
		sum[i] /= norm
	return sum


## Adds `amp` times GameWorldGen._noise at each (xs[i], zs[j]) to `sum`: the same sums in the same order, the lattice points asked once each.
func _add_layer(sum: PackedFloat64Array, seed_value: int, tag: int, xs: PackedFloat64Array, zs: PackedFloat64Array, amp: float) -> void:
	var ix := PackedInt64Array()
	ix.resize(SIDE)
	var sx := PackedFloat64Array()
	sx.resize(SIDE)
	for i in SIDE:
		var at := int(floor(xs[i]))
		var fx := xs[i] - float(at)
		ix[i] = at
		sx[i] = fx * fx * (3.0 - 2.0 * fx)
	var above := PackedFloat64Array()   # the noise along the lattice row over the tiles' row, and along the one under it
	var below := PackedFloat64Array()
	var row := 0
	var have := false
	for j in SIDE:
		var iz := int(floor(zs[j]))
		if not have or iz != row:
			above = below if have and iz == row + 1 else _lattice_row(seed_value, tag, ix, sx, iz)
			below = _lattice_row(seed_value, tag, ix, sx, iz + 1)
			row = iz
			have = true
		var fz := zs[j] - float(iz)
		var sz := fz * fz * (3.0 - 2.0 * fz)
		var k := j * SIDE
		for i in SIDE:
			sum[k + i] += amp * lerpf(above[i], below[i], sz)


func _lattice_row(seed_value: int, tag: int, ix: PackedInt64Array, sx: PackedFloat64Array, iz: int) -> PackedFloat64Array:
	var out := PackedFloat64Array()
	out.resize(SIDE)
	var at := ix[0]
	var a := GameWorldGen._lat(seed_value, tag, at, iz)
	var b := GameWorldGen._lat(seed_value, tag, at + 1, iz)
	lattice += 2
	for i in SIDE:
		if ix[i] != at:
			a = b if ix[i] == at + 1 else GameWorldGen._lat(seed_value, tag, ix[i], iz)
			at = ix[i]
			b = GameWorldGen._lat(seed_value, tag, at + 1, iz)
			lattice += 1
		out[i] = lerpf(a, b, sx[i])
	return out
