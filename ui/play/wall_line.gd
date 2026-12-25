## The line a town's wall is drawn along (drawing only, no node; both views share it: WallPaint from above, world3d_view.gd in 2.5D). The wall
## that blocks is a ring of tiles (GameWalls), and a square tile at a time it is a staircase wherever it does not run straight along the
## map. Here the ring's tiles become one line down their middle, each outline of GameTownPlan in its own character: a `round` or `oval` town's
## a smooth curve with a turret now and then, a `square` or `octagon` town's (and a settlement's ring, a square with its corners cut) long
## dead straight stretches with a turret where two meet. The gates keep their places: a tower either side, square to the map, where the
## line crosses the tower's tiles, and the lintel from the one to the other.
## A pure function of the wall's tiles, gates and outline: no dice, nothing saved, nothing of the game asks it. It is worked out once for a
## town and kept for as long as GameWalls keeps those very tiles.
class_name WallLine
extends RefCounted

const HALF := 0.4            # half the wall's thickness (tiles)
const TURRET := 0.72         # half a turret's side
const GATE_ALONG := 1.0      # half a gate tower's length along the wall (its two tiles)
const GATE_DEEP := 0.66      # and half its depth
const NEAR := 0.7            # how far at the most the middle of a gate tower's tile lies out of it, where there is room
const CORNER := 13.0         # degrees: where two straight stretches meet at more than this stands a turret
const APART := 4.0           # tiles along the wall between a turret and the next tower at the least
const EVERY := 17.0          # tiles between the turrets of a curved wall, about
const SWEEPS := [6, 3, 1]    # the curve's smoothing, the widest first (half a window, in tiles of the ring)
const STRAY := 0.55          # how far (tiles) the curve may leave the ring's own middle before a narrower window is taken
const SWELL := 6             # points of a curve either side of a notch that are moved with it (WallLine.aside)
const SNAP := 0.09           # radians: a stretch this near a side of the map, or its diagonal, runs dead along it
const PRICES := [1.3, 0.8, 0.45, 0.2]   # what one more straight stretch costs against the squares of the tiles' distances from it

static var _kept: Dictionary = {}   # place -> {tiles (the very dictionary it was made from), line}
static var made := 0                # lines worked out (tests)


## The line of a walled place: {x, z, segs, towers, gates, rect, shape, curved}. Every point is in tiles from the town's anchor, which is at
## (x, z): far out in the world a small picture's pixel would be lost in the size of the number. `segs`: the wall in stretches about a tile long, in order: {a, b (the
## middle of its ends), na, nb (from the middle to the wall's left face at each end, mitred to the next one), n (across it,
## to the left: out of the town), s (its place along its run, from 0), run (which run between two towers or gaps), first, last (the run's ends),
## mat ("" stone, "pale" a palisade), mid (its middle)}. `towers`: {c (its middle), half (half its sides, square to the map), gate (its gate's id, or ""),
## jamb (which way along the map its passage lies, or zero), mat, own}. `gates`: {id, a, b (the inner faces of its towers), side, own, mat, gate}.
static func of(place: String) -> Dictionary:
	var tiles := GameWalls.tiles(place)
	var k: Dictionary = _kept.get(place, {})
	if not k.is_empty() and is_same(k["tiles"], tiles):
		return k["line"]
	for p in _kept.keys():   # let go of the towns that went, or were laid out anew
		if not is_same(_kept[p]["tiles"], GameWalls.tiles(p)):
			_kept.erase(p)
	var line := build(tiles, GameWalls.gates(place), GameWalls.outline(place))
	_kept[place] = {"tiles": tiles, "line": line}
	return line


static func reset() -> void:
	_kept = {}


## The line from a wall's tiles ({"x,z": {k, s, m?, open?}}), its gates and its outline (GameWalls.outline).
static func build(tiles: Dictionary, gates: Array, outline: Dictionary) -> Dictionary:
	made += 1
	var here_at := Vector2i(int(outline.get("x", 0)), int(outline.get("z", 0)))
	var all := tiles
	tiles = {}   # Vector2i from the anchor -> the tile's record
	for key in all:
		var cut_at := (key as String).find(",")
		tiles[Vector2i((key as String).substr(0, cut_at).to_int(), (key as String).substr(cut_at + 1).to_int()) - here_at] = all[key]
	var out := {"x": here_at.x, "z": here_at.y, "segs": [], "towers": [], "gates": [], "rect": Rect2(), "shape": str(outline.get("shape", "")), "curved": false}
	if tiles.is_empty() or outline.is_empty():
		return out
	var chain := ring(outline)
	var n := chain.size()
	if n < 8:
		return out
	var mids := PackedVector2Array()   # the middles between each two tiles of the ring: on a straight slanting stretch these lie in one line
	mids.resize(n)
	for i in n:
		mids[i] = (Vector2(chain[i]) + Vector2(chain[(i + 1) % n])) * 0.5 + Vector2(0.5, 0.5)
	var curved := str(out["shape"]) in ["round", "oval"]
	var way := PackedVector2Array()
	if not curved:
		for price in PRICES:
			way = aside(straights(mids, float(price)), tiles, chain, false)
			if clear(way, tiles, chain):
				break
			way = PackedVector2Array()
	if way.is_empty():
		way = aside(curve(mids), tiles, chain, true)
		curved = true
	out["curved"] = curved
	var at := _lengths(way)
	var total: float = at[way.size()]
	var one: Dictionary = tiles.values()[0]
	var mat := str(one.get("m", ""))
	var own := false
	# the gates: each a cut in the line from the middle of the one tower to the middle of the other
	var cuts: Array = []   # [from, to] along the line
	var stands: Array = []   # where towers stand along the line
	for g in gates:
		var made_gate := _gate(g, here_at, tiles, way, at)
		if made_gate.is_empty():
			continue
		own = own or bool(g.get("own", false))
		made_gate["mat"] = mat
		made_gate["own"] = bool(g.get("own", false))
		for t in made_gate["pair"]:
			t["mat"] = mat
			t["own"] = made_gate["own"]
			(out["towers"] as Array).append(t)
			stands.append(float(t["at"]))
		cuts.append([made_gate["pair"][0]["at"], made_gate["pair"][1]["at"]])
		made_gate.erase("pair")
		(out["gates"] as Array).append(made_gate)
	# the gaps of a settlement's ring (a tree, a rock, water: GameTownRing): nothing stands where no tile does
	var i0 := -1
	for i in n:
		if _stands(tiles, chain, i) and not _stands(tiles, chain, (i + 1) % n):
			i0 = i
			break
	if i0 >= 0:
		var from := -1
		for j in range(1, n + 1):
			var i := (i0 + j) % n
			var here := _stands(tiles, chain, i)
			if not here and from < 0:
				from = (i - 1 + n) % n
			elif here and from >= 0:
				var a := along(way, at, mids[from])
				var b := along(way, at, mids[(i - 1 + n) % n])
				if fposmod(b - a, total) < total * 0.9:
					cuts.append([a, b])
				from = -1
	# the turrets: where two straight stretches meet, or spread along a curve
	var spots: Array = []
	if not curved:
		for i in way.size():
			var d0 := (way[i] - way[(i - 1 + way.size()) % way.size()]).normalized()
			var d1 := (way[(i + 1) % way.size()] - way[i]).normalized()
			var turn := absf(rad_to_deg(d0.angle_to(d1)))
			if turn > CORNER:
				spots.append([turn, at[i]])
		spots.sort_custom(func(p, q): return p[0] > q[0] or (p[0] == q[0] and p[1] < q[1]))
	var runs := _runs(cuts, total)
	if curved:
		for r in runs:
			var len := float(r[1]) - float(r[0])
			var k := roundi(len / EVERY) - 1
			for i in k:
				spots.append([0.0, fposmod(float(r[0]) + len * float(i + 1) / float(k + 1), total)])
	for s in spots:
		var where := float(s[1])
		if stands.any(func(o): return minf(fposmod(where - o, total), fposmod(o - where, total)) < APART):
			continue
		var in_run := runs.any(func(r): return fposmod(where - float(r[0]), total) > 1.0 and fposmod(where - float(r[0]), total) < float(r[1]) - float(r[0]) - 1.0)
		if not in_run and not runs.is_empty():
			continue
		var c := _room(_point(way, at, where), tiles)
		if c == Vector2.INF:
			continue
		stands.append(where)
		(out["towers"] as Array).append({"c": c, "half": Vector2(TURRET, TURRET), "gate": "", "jamb": Vector2i.ZERO, "mat": mat, "own": own, "at": where})
	# the wall between, in stretches about a tile long
	for ri in runs.size():
		_lay(out["segs"], way, at, float(runs[ri][0]), float(runs[ri][1]), ri, mat, curved)
	var box := Rect2(way[0], Vector2.ZERO)
	for p in way:
		box = box.expand(p)
	out["rect"] = box.grow(2.0)
	return out


# ---------------------------------------------------------------- the ring's tiles in order

## The outermost tiles of the ground within (from the anchor), in order round the town (clockwise on the map), each beside the last.
static func ring(o: Dictionary) -> Array:
	var rows := {}
	if o["rows"] is Dictionary and not (o["rows"] as Dictionary).is_empty():
		rows = o["rows"]
	else:
		var r := float(o["radius"])
		for z in range(-int(r), int(r) + 1):
			var w := int(sqrt(r * r - float(z * z)))
			rows[z] = Vector2i(-w, w)
	var zs: Array = rows.keys()
	zs.sort()
	var top := int(zs[0])
	var foot := int(zs.back())
	var out: Array = []
	var put := func(x: int, z: int) -> void:
		var t := Vector2i(x, z)
		if out.is_empty() or out.back() != t:
			out.append(t)
	for x in range((rows[top] as Vector2i).x, (rows[top] as Vector2i).y + 1):
		put.call(x, top)
	for z in range(top, foot):
		var e := (rows[z] as Vector2i).y
		var f := (rows.get(z + 1, rows[z]) as Vector2i).y
		for x in (range(e, f + 1) if f >= e else range(e, f - 1, -1)):
			put.call(x, z + 1 if f > e else z)
		put.call(f, z + 1)
	for x in range((rows[foot] as Vector2i).y, (rows[foot] as Vector2i).x - 1, -1):
		put.call(x, foot)
	for z in range(foot, top, -1):
		var e := (rows[z] as Vector2i).x
		var f := (rows.get(z - 1, rows[z]) as Vector2i).x
		for x in (range(e, f - 1, -1) if f <= e else range(e, f + 1)):
			put.call(x, z - 1 if f < e else z)
		put.call(f, z - 1)
	if out.size() > 1 and out.back() == out[0]:
		out.pop_back()
	return out


static func _has(tiles: Dictionary, t: Vector2i) -> bool:
	return tiles.has(t)


static func _solid(tiles: Dictionary, t: Vector2i) -> bool:
	var r: Variant = tiles.get(t)
	return r != null and str((r as Dictionary)["k"]) != "gate"


## Whether the wall goes on over the ring's tile `i`: it is of the wall, or an inner corner whose two neighbours are (nobody steps between them).
static func _stands(tiles: Dictionary, chain: Array, i: int) -> bool:
	if _has(tiles, chain[i]):
		return true
	var n := chain.size()
	var a: Vector2i = chain[(i - 1 + n) % n]
	var b: Vector2i = chain[(i + 1) % n]
	return absi(a.x - b.x) == 1 and absi(a.y - b.y) == 1 and _has(tiles, a) and _has(tiles, b)


# ---------------------------------------------------------------- the curve

## A window's mean run along a closed line, three times over (near enough a bell), and what it cut off every bend put back once.
static func _smooth(p: PackedVector2Array, half: int) -> PackedVector2Array:
	var once := _means(p, half)
	var twice := _means(once, half)
	for i in p.size():
		once[i] = once[i] * 2.0 - twice[i]
	return once


static func _means(p: PackedVector2Array, half: int) -> PackedVector2Array:
	var n := p.size()
	var out := p.duplicate()
	var w := 1.0 / float(2 * half + 1)
	for pass_no in 3:
		var from := out.duplicate()
		var sum := Vector2.ZERO
		for j in range(-half, half + 1):
			sum += from[posmod(j, n)]
		for i in n:
			out[i] = sum * w
			sum += from[(i + half + 1) % n] - from[posmod(i - half, n)]
	return out


## The smooth line of a round or oval wall: the widest window everywhere it keeps within STRAY of the ring's own middle, a narrower one
## where it does not, the change from the one to the other spread along the line.
static func curve(mids: PackedVector2Array) -> PackedVector2Array:
	var n := mids.size()
	var out := _smooth(mids, SWEEPS.back())
	var near := out.duplicate()
	for wi in range(SWEEPS.size() - 2, -1, -1):
		var wide := _smooth(mids, SWEEPS[wi])
		var ok := PackedVector2Array()
		ok.resize(n)
		for i in n:
			ok[i] = Vector2(1.0 if wide[i].distance_to(near[i]) <= STRAY else 0.0, 0.0)
		var spread := 2 * int(SWEEPS[wi])
		var share := PackedVector2Array()
		share.resize(n)
		var last := -spread - 1
		for i in range(-spread, n + spread):   # nothing of the wide window near where it strays
			if ok[posmod(i, n)].x == 0.0:
				last = i
			if i >= spread and i - spread < n:
				share[i - spread] = Vector2(0.0 if last >= i - 2 * spread else 1.0, 0.0)
		share = _means(share, maxi(1, spread / 3))
		for i in n:
			out[i] = out[i].lerp(wide[i], clampf(share[i].x, 0.0, 1.0))
	return out


# ---------------------------------------------------------------- the straight stretches

## The corners of the straight stretches that lie best along the ring's middle: the fewest and nearest lines (each at `price` more), each the
## line of least squares through its part of the ring, meeting where they cross.
static func straights(mids: PackedVector2Array, price: float) -> PackedVector2Array:
	var n := mids.size()
	# start where the ring runs straight along the map for longest: no corner is there
	var best := 0
	var most := 0
	var run := 0
	for i in range(1, 2 * n):
		var a := mids[(i - 1) % n]
		var b := mids[i % n]
		run = run + 1 if a.x == b.x or a.y == b.y else 0
		if run > most and run < n:
			most = run
			best = i - run / 2
	var p := PackedVector2Array()
	p.resize(n + 1)
	var mid := mids[posmod(best, n)]
	for i in n + 1:
		p[i] = mids[posmod(best + i, n)] - mid
	var step := 2
	var m := (n + step - 1) / step + 1   # the places a stretch may end: every other tile
	var ends := PackedInt32Array()
	for i in m:
		ends.append(mini(i * step, n))
	# sums up to each place, so a line's error is a few products
	var sx := PackedFloat64Array()
	var sy := PackedFloat64Array()
	var xx := PackedFloat64Array()
	var yy := PackedFloat64Array()
	var xy := PackedFloat64Array()
	for a in [sx, sy, xx, yy, xy]:
		a.resize(n + 2)
	for i in n + 1:
		var q := p[i]
		sx[i + 1] = sx[i] + q.x
		sy[i + 1] = sy[i] + q.y
		xx[i + 1] = xx[i] + q.x * q.x
		yy[i + 1] = yy[i] + q.y * q.y
		xy[i + 1] = xy[i] + q.x * q.y
	var cost := PackedFloat64Array()
	var back := PackedInt32Array()
	cost.resize(m)
	back.resize(m)
	for j in range(1, m):
		var ej := ends[j] + 1
		var low := INF
		var pick := j - 1
		for i in range(j - 1, -1, -1):
			var ei := ends[i]
			var c := float(ej - ei)
			var mx := (sx[ej] - sx[ei]) / c
			var my := (sy[ej] - sy[ei]) / c
			var a := (xx[ej] - xx[ei]) - c * mx * mx
			var b := (yy[ej] - yy[ei]) - c * my * my
			var h := (xy[ej] - xy[ei]) - c * mx * my
			var err := (a + b - sqrt((a - b) * (a - b) + 4.0 * h * h)) * 0.5   # the squares of the distances from the best line
			if err > low:
				break   # (a longer one only fits worse)
			var v := cost[i] + err + price
			if v < low:
				low = v
				pick = i
		cost[j] = low
		back[j] = pick
	var cut: Array = []   # [middle, direction] of each stretch, in order
	var j := m - 1
	while j > 0:
		var i := back[j]
		var a := ends[i]
		var b := ends[j] + 1
		var c := float(b - a)
		var at := Vector2((sx[b] - sx[a]) / c, (sy[b] - sy[a]) / c)
		var ta := (xx[b] - xx[a]) - c * at.x * at.x
		var tb := (yy[b] - yy[a]) - c * at.y * at.y
		var th := (xy[b] - xy[a]) - c * at.x * at.y
		var dir := Vector2.from_angle(0.5 * atan2(2.0 * th, ta - tb))
		if dir.dot(p[b - 1] - p[a]) < 0.0:
			dir = -dir
		var even := roundf(dir.angle() / (PI / 4.0)) * (PI / 4.0)
		if absf(angle_difference(dir.angle(), even)) < SNAP and (b - a) > 6:
			dir = Vector2.from_angle(even)
		cut.push_front([at, dir])
		j = i
	if cut.size() > 2:   # the first and the last are the two halves of one straight side
		var f: Array = cut[0]
		var l: Array = cut.back()
		if absf((f[1] as Vector2).angle_to(l[1])) < 0.12:
			cut[0] = [((f[0] as Vector2) + (l[0] as Vector2)) * 0.5, ((f[1] as Vector2) + (l[1] as Vector2)).normalized()]
			cut.pop_back()
	var out := PackedVector2Array()
	for i in cut.size():
		var u: Array = cut[i]
		var v: Array = cut[(i + 1) % cut.size()]
		if absf((u[1] as Vector2).angle_to(v[1])) < 0.05:
			continue   # (as good as one line)
		var x: Variant = Geometry2D.line_intersects_line(u[0], u[1], v[0], v[1])
		if x != null:
			out.append((x as Vector2) + mid)
	return out


## The line moved a hair aside wherever its stone would take in the middle of an open tile (a notch of one tile in the ring): a curve's points by
## it, in a gentle swell; the whole of a straight stretch, kept in its direction.
static func aside(way: PackedVector2Array, tiles: Dictionary, chain: Array, swell: bool) -> PackedVector2Array:
	var n := way.size()
	if n < 3:
		return way
	var on := {}
	for t in chain:
		on[t] = true
	var beside := {}   # the open tiles' middles beside the wall
	for t in chain:
		if _has(tiles, t):
			for s in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				if not _has(tiles, t + s) and not on.has(t + s):
					beside[t + s] = true
	for round_no in 4:
		var moved := false
		for q in beside:
			var p := Vector2(q) + Vector2(0.5, 0.5)
			var best := INF
			var pick := 0
			var near := Vector2.ZERO
			for i in n:
				var c := Geometry2D.get_closest_point_to_segment(p, way[i], way[(i + 1) % n])
				if c.distance_squared_to(p) < best:
					best = c.distance_squared_to(p)
					near = c
					pick = i
			var short := HALF + 0.04 - sqrt(best)
			if short <= 0.01 or best < 0.0001:
				continue
			moved = true
			var by := (near - p).normalized() * short
			if swell:
				for j in range(-SWELL, SWELL + 1):
					var i := posmod(pick + j, n)
					way[i] += by * (0.5 + 0.5 * cos(PI * float(j) / float(SWELL + 1)))
				continue
			var a := way[pick]
			var u := way[(pick + 1) % n] - a
			var over := u.orthogonal().normalized()
			by = over * by.dot(over)
			var x: Variant = Geometry2D.line_intersects_line(a + by, u, a, a - way[(pick - 1 + n) % n])
			var y: Variant = Geometry2D.line_intersects_line(a + by, u, way[(pick + 1) % n], way[(pick + 2) % n] - way[(pick + 1) % n])
			if x != null and y != null:
				way[pick] = x
				way[(pick + 1) % n] = y
		if not moved:
			break
	return way


## Whether straight stretches keep to the ring: no tile of the ring further than a tile from them, no open tile's middle in their stone.
static func clear(way: PackedVector2Array, tiles: Dictionary, chain: Array) -> bool:
	if way.size() < 3:
		return false
	var at := _lengths(way)
	for t in chain:
		var p := Vector2(t) + Vector2(0.5, 0.5)
		if p.distance_to(_point(way, at, along(way, at, p))) > 0.95:
			return false
	var on := {}
	for t in chain:
		on[t] = true
	for t in chain:
		for s in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var q: Vector2i = t + s
			if _has(tiles, q) or on.has(q) or not _has(tiles, t):   # (a gap in the ring is a gap in the wall)
				continue
			var p := Vector2(q) + Vector2(0.5, 0.5)
			if p.distance_to(_point(way, at, along(way, at, p))) < HALF + 0.02:
				return false
	return true


# ---------------------------------------------------------------- along the line

static func _lengths(way: PackedVector2Array) -> PackedFloat64Array:
	var at := PackedFloat64Array()
	at.resize(way.size() + 1)
	for i in way.size():
		at[i + 1] = at[i] + way[i].distance_to(way[(i + 1) % way.size()])
	return at


## How far along the closed line the point of it nearest to `p` is.
static func along(way: PackedVector2Array, at: PackedFloat64Array, p: Vector2) -> float:
	var best := INF
	var out := 0.0
	var n := way.size()
	for i in n:
		var a := way[i]
		var ab := way[(i + 1) % n] - a
		var t := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 0.000001), 0.0, 1.0)
		var d := (a + ab * t).distance_squared_to(p)
		if d < best:
			best = d
			out = at[i] + (at[i + 1] - at[i]) * t
	return out


static func _point(way: PackedVector2Array, at: PackedFloat64Array, s: float) -> Vector2:
	var n := way.size()
	s = fposmod(s, at[n])
	var i := clampi(at.bsearch(s, false) - 1, 0, n - 1)
	return way[i].lerp(way[(i + 1) % n], (s - at[i]) / maxf(at[i + 1] - at[i], 0.000001))


## Where the line crosses the map's line x = v (or z = v) nearest to `p`: how far along it, or -1.
static func _cross(way: PackedVector2Array, at: PackedFloat64Array, axis: int, v: float, p: Vector2) -> float:
	var best := INF
	var out := -1.0
	var n := way.size()
	for i in n:
		var a := way[i]
		var b := way[(i + 1) % n]
		if (a[axis] <= v) == (b[axis] <= v):
			continue
		var t := (v - a[axis]) / (b[axis] - a[axis])
		var d := a.lerp(b, t).distance_squared_to(p)
		if d < best:
			best = d
			out = at[i] + (at[i + 1] - at[i]) * t
	return out if best < 9.0 else -1.0


## A gate on the line: its two towers (in the order the line meets them) and the passage between.
static func _gate(g: Dictionary, here_at: Vector2i, tiles: Dictionary, way: PackedVector2Array, at: PackedFloat64Array) -> Dictionary:
	var dir: Vector2i = g["dir"]
	var axis := 0 if dir.x == 0 else 1   # the axis of the map the wall runs along here
	var mid: Vector2i = (g["centre"] as Vector2i) - here_at
	var half := int(GameWalls.setting("gate_width")) / 2
	var pair: Array = []
	for sgn in [-1, 1]:
		var own: Array = []   # its tiles
		var sum := Vector2.ZERO
		var count := 0
		var tang := Vector2i(1, 0) if axis == 0 else Vector2i(0, 1)
		for o in range(half + 1, half + 3):   # the tower's tiles: the two rows beside the passage, as deep as they go
			for deep in range(-5, 6):
				var t: Vector2i = mid + tang * o * sgn + dir * deep
				var r: Dictionary = tiles.get(t, {})
				if str(r.get("k", "")) in ["jamb", "tower"]:
					sum += Vector2(t) + Vector2(0.5, 0.5)
					count += 1
					own.append(t)
		if count == 0:
			return {}   # (a ring opened up so far that a tower went: GameTownRing)
		sum /= float(count)
		var v := float(mid[axis]) + 0.5 + float(sgn) * (float(half) + 1.5)
		var s := _cross(way, at, axis, v, sum)
		if s < 0.0:
			s = along(way, at, sum)
		var c := _point(way, at, s)
		c[axis] = v
		pair.append({"c": c, "half": Vector2(GATE_ALONG, GATE_DEEP) if axis == 0 else Vector2(GATE_DEEP, GATE_ALONG), "gate": str(g["id"]), "jamb": tang * -int(sgn), "at": s, "own_tiles": own})
	var off := 1 - axis
	if absf(pair[0]["c"][off] - pair[1]["c"][off]) <= 0.5:   # as good as level: the gate stands square
		var lv := (float(pair[0]["c"][off]) + float(pair[1]["c"][off])) * 0.5
		for t in pair:
			var c: Vector2 = t["c"]
			c[off] = lv
			t["c"] = c
	var ends := [pair[0]["c"], pair[1]["c"]]   # (the lintel goes along the line, whatever the towers' depth)
	for t in pair:
		_deepen(t, tiles, axis)
	var total: float = at[way.size()]
	if fposmod(float(pair[1]["at"]) - float(pair[0]["at"]), total) > total * 0.5:   # the way the line goes
		pair.reverse()
		ends.reverse()
	var a: Vector2 = ends[0]
	var b: Vector2 = ends[1]
	var toward := signf(b[axis] - a[axis])
	a[axis] += toward * GATE_ALONG
	b[axis] -= toward * GATE_ALONG
	return {"id": str(g["id"]), "a": a, "b": b, "axis": axis, "side": str(g["side"]), "centre": mid, "pair": pair}


## Where the ring slants steeply past a gate its tower's tiles spread over more than its depth: it is made deeper toward the ones it leaves
## furthest out, as far as no open tile's middle comes into it.
static func _deepen(t: Dictionary, tiles: Dictionary, axis: int) -> void:
	var off := 1 - axis
	var c: Vector2 = t["c"]
	var half: Vector2 = t["half"]
	var lo := c[off] - half[off]
	var hi := c[off] + half[off]
	for q in t["own_tiles"]:
		var v := float((q as Vector2i)[off]) + 0.5
		lo = minf(lo, v + NEAR)
		hi = maxf(hi, v - NEAR)
	for along_by in [-0.5, 0.5]:   # its two rows of tiles
		for deep in range(floori(lo) - 1, ceili(hi) + 1):
			var q := Vector2i.ZERO
			q[axis] = floori(c[axis] + along_by)
			q[off] = deep
			if not _has(tiles, q):
				var v := float(deep) + 0.5
				if v > c[off] + half[off]:
					hi = minf(hi, maxf(c[off] + half[off], v - 0.05))
				elif v < c[off] - half[off]:
					lo = maxf(lo, minf(c[off] - half[off], v + 0.05))
	c[off] = (lo + hi) * 0.5
	half[off] = (hi - lo) * 0.5
	t["c"] = c
	t["half"] = half
	t.erase("own_tiles")


## The parts of the line left by the cuts: [[from, to]] (to past from, and past the line's length where it goes round).
static func _runs(cuts: Array, total: float) -> Array:
	if cuts.is_empty():
		return [[0.0, total]]
	cuts.sort_custom(func(p, q): return p[0] < q[0])
	var out: Array = []
	for i in cuts.size():
		var from := float(cuts[i][1])
		var far := INF
		for j in cuts.size():
			far = minf(far, fposmod(float(cuts[j][0]) - from, total))
			var a := float(cuts[j][0])   # a gap within a gate's cut, or over another gap: nothing starts there
			if j != i and fposmod(from - a, total) < fposmod(float(cuts[j][1]) - a, total) - 0.001:
				far = 0.0
		if far > 0.3 and far < total - 0.001:
			out.append([from, from + far])
	return out


## Where a turret can stand near `c`: no open tile's middle in it; a little to one side if it must, or nowhere.
static func _room(c: Vector2, tiles: Dictionary) -> Vector2:
	for off in [Vector2.ZERO, Vector2(0.2, 0), Vector2(-0.2, 0), Vector2(0, 0.2), Vector2(0, -0.2), Vector2(0.2, 0.2), Vector2(-0.2, -0.2), Vector2(0.2, -0.2), Vector2(-0.2, 0.2),
			Vector2(0.35, 0), Vector2(-0.35, 0), Vector2(0, 0.35), Vector2(0, -0.35)]:
		var p: Vector2 = c + off
		var ok := true
		for z in range(floori(p.y - TURRET - 0.5), floori(p.y + TURRET + 0.5) + 1):
			for x in range(floori(p.x - TURRET - 0.5), floori(p.x + TURRET + 0.5) + 1):
				if absf(float(x) + 0.5 - p.x) < TURRET and absf(float(z) + 0.5 - p.y) < TURRET and not _solid(tiles, Vector2i(x, z)):
					ok = false
		if ok:
			return p
	return Vector2.INF


## The wall from `from` to `to` along the line, in stretches about a tile long that end at each corner, mitred where they meet.
static func _lay(segs: Array, way: PackedVector2Array, at: PackedFloat64Array, from: float, to: float, run: int, mat: String, curved: bool) -> void:
	var n := way.size()
	var total: float = at[n]
	var stops: Array = [from]
	if not curved:
		for turn in 2:
			for i in n:
				var s := at[i] + total * float(turn)
				if s > float(stops.back()) + 0.5 and s < to - 0.5:   # (a corner nearer a tower than that is inside it)
					stops.append(s)
	stops.append(to)
	var pts: Array = []
	for i in range(1, stops.size()):
		var a := _point(way, at, stops[i - 1])
		var b := _point(way, at, stops[i])
		var len := float(stops[i]) - float(stops[i - 1])
		var k := maxi(1, roundi(len))
		for j in k:
			pts.append(_point(way, at, float(stops[i - 1]) + len * float(j) / float(k)) if curved else a.lerp(b, float(j) / float(k)))
	pts.append(_point(way, at, to))
	var closed := to - from > total - 0.01
	var m := pts.size() - 1
	var left: Array = []   # each stretch's left side
	for i in m:
		var u := ((pts[i + 1] as Vector2) - (pts[i] as Vector2)).normalized()
		left.append(Vector2(u.y, -u.x))
	var joint: Array = []
	for i in m + 1:
		var p: Vector2 = left[i - 1] if i > 0 else (left[m - 1] if closed else left[0])
		var q: Vector2 = left[i] if i < m else (left[0] if closed else left[m - 1])
		var mid := (p + q).normalized()
		joint.append(mid * (HALF / maxf(0.5, mid.dot(q))))
	for i in m:
		segs.append({"a": pts[i], "b": pts[i + 1], "na": joint[i], "nb": joint[i + 1], "n": left[i], "s": i, "run": run, "first": i == 0 and not closed, "last": i == m - 1 and not closed,
			"mat": mat, "mid": ((pts[i] as Vector2) + (pts[i + 1] as Vector2)) * 0.5})
