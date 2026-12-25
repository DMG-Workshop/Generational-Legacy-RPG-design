## The town walls of the 2.5D view, built along WallLine's line (drawing only): a stretch at a time, about a tile long, its two faces, its walk and
## its battlements, mitred to the next where the line bends; a tower either side of a gate and a turret at a corner, square to the map; the lintel
## and the shut leaf from the one gate tower to the other; a palisade stake by stake. A stretch stands whole in the chunk of its middle and its ends
## are worked out from the line alone, so two chunks meet without a crack whichever is built first. What runs into something else (the wall into a
## tower, a lintel into both) goes on inside it and ends there: the tower is the deeper of the two, so no two faces ever lie in one plane.
## The pictures are WallArt's, from World3DView.wall_atlas; the tiles solid to a click are the game's own (World3DView._town_walls).
extends RefCounted

const GATE_TALL := 4.6     # a gate tower (tiles)
const ARCH_FOOT := 2.45    # where the lintel's sides begin; its arch rises a tile more in the middle
const INTO := 0.2          # how far a lintel goes on inside its towers
const MERLON_LONG := 0.3   # of a tile of the wall, two to a tile
const WALK := Color(0.76, 0.76, 0.81)   # the walk lies in the shade of its battlements, so they stand out from it seen from anywhere
const TIP := 0.26          # a stake's point
const POST := 0.16         # half a palisade's thickness

static var V: GDScript = null   # world3d_view.gd, whose faces and wall pictures these are (it loads this file, so this one cannot load it)


## Puts what stands in the tiles `rect` in `st` and the gates' leaves in `leaves`. Returns (faces of the wall, faces of the leaves).
static func build(v, st: SurfaceTool, leaves: SurfaceTool, rect: Rect2i) -> Vector2i:
	V = v.get_script()
	var made := Vector2i.ZERO
	for place in GameWalls.places_in(rect):
		var line := WallLine.of(place)
		var at := Vector2i(int(line["x"]), int(line["z"]))
		var here := Rect2i(rect.position - at, rect.size)
		if not (line["rect"] as Rect2).intersects(Rect2(here)):
			continue
		var org: Vector2i = at - v.org   # (drawn relative to the render origin)
		var segs: Array = line["segs"]
		for i in segs.size():
			if here.has_point(_tile(segs[i]["mid"])):
				made.x += _stretch(v, st, segs, i, at, org)
		for t in line["towers"]:
			if here.has_point(_tile(t["c"])):
				made.x += _tower(v, st, t, at, org, GameWalls.banner_of(place))
		for g in line["gates"]:
			if here.has_point(g["centre"]):
				made.x += _lintel(v, st, g, at, org)
				if not bool(g["own"]):   # (a settlement's stand open by night)
					made.y += _leaf(v, leaves, g, at, org)
	return made


static func _tile(p: Vector2) -> Vector2i:
	return Vector2i(p.floor())


## The ground's height at a point of the line.
static func _ground(v, at: Vector2i, p: Vector2) -> float:
	var t := _tile(p)
	return float(V.column(v.d.seed_value, at.x + t.x, at.y + t.y)["top"])


## The height the wall's foot is reckoned from where stretch `i` begins: half way between the ground under it and under the one before, so the
## top runs on without a step where the ground has one.
static func _joint(v, segs: Array, i: int, at: Vector2i) -> float:
	var own := _ground(v, at, segs[i]["mid"])
	return own if bool(segs[i]["first"]) else (own + _ground(v, at, segs[i - 1 if i > 0 else segs.size() - 1]["mid"])) * 0.5


static func _p3(p: Vector2, y: float, org: Vector2i) -> Vector3:
	return Vector3(p.x + float(org.x), y, p.y + float(org.y))


## A standing face between two points, `hi` to `lo` at each end, with the texture `uv` (its left edge at `a`) and a normal at each end.
static func _face(st: SurfaceTool, a: Vector2, b: Vector2, ha: float, hb: float, la: float, lb: float, uv: Rect2, na: Vector2, nb: Vector2, org: Vector2i) -> int:
	var c := [_p3(a, ha, org), _p3(b, hb, org), _p3(b, lb, org), _p3(a, la, org)]
	var px: float = 0.02 / float((V.wall_atlas()["size"] as Vector2).x)   # (a hair inside its picture: the next one in the atlas never shows at a joint)
	var t: Array = V._corners(Rect2(uv.position.x + px, uv.position.y, uv.size.x - 2.0 * px, uv.size.y))
	var n := [Vector3(na.x, 0, na.y), Vector3(nb.x, 0, nb.y), Vector3(nb.x, 0, nb.y), Vector3(na.x, 0, na.y)]
	var flip: bool = ((c[1] as Vector3) - c[0]).cross((c[2] as Vector3) - c[0]).dot(n[0] + n[1]) >= 0.0
	st.set_color(Color.WHITE)
	for i in ([0, 2, 1, 0, 3, 2] if flip else [0, 1, 2, 0, 2, 3]):
		st.set_normal(n[i])
		st.set_uv(t[i])
		st.add_vertex(c[i])
	return 1


static func _flat(st: SurfaceTool, c: Array, uv: Rect2, shade: Color = Color.WHITE) -> int:
	V._tquad(st, c, V._corners(uv), Vector3.UP, shade)
	return 1


## A block on a stretch, from `f0` to `f1` along it and `w0` to `w1` across (1 its left side, -1 its right), from its top `up` tiles higher: four sides
## and a top.
static func _block(st: SurfaceTool, s: Dictionary, f0: float, f1: float, w0: float, w1: float, ha: float, hb: float, up: float, uv: Rect2, org: Vector2i) -> int:
	var a: Vector2 = s["a"]
	var b: Vector2 = s["b"]
	var na: Vector2 = s["na"]
	var nb: Vector2 = s["nb"]
	var q: Array = []
	for fw in [[f0, w0], [f1, w0], [f1, w1], [f0, w1]]:
		q.append(a.lerp(b, fw[0]) + na.lerp(nb, fw[0]) * float(fw[1]))
	var h0 := lerpf(ha, hb, f0)
	var h1 := lerpf(ha, hb, f1)
	var n: Vector2 = s["n"]
	var d := (b - a).normalized()
	_face(st, q[1], q[0], h1 + up, h0 + up, h1, h0, uv, n, n, org)
	_face(st, q[3], q[2], h0 + up, h1 + up, h0, h1, uv, -n, -n, org)
	_face(st, q[0], q[3], h0 + up, h0 + up, h0, h0, uv, -d, -d, org)
	_face(st, q[2], q[1], h1 + up, h1 + up, h1, h1, uv, d, d, org)
	return 4 + _flat(st, [_p3(q[0], h0 + up, org), _p3(q[1], h1 + up, org), _p3(q[2], h1 + up, org), _p3(q[3], h0 + up, org)], uv)


## One stretch of the wall or of a palisade.
static func _stretch(v, st: SurfaceTool, segs: Array, i: int, at: Vector2i, org: Vector2i) -> int:
	var s: Dictionary = segs[i]
	var pale := str(s["mat"]) == "pale"
	var wd: Dictionary = V.setting("walls")
	var mt := float(wd["merlon_tiles"])
	var tall := WallArt.tiles_tall("wall")
	var a: Vector2 = s["a"]
	var b: Vector2 = s["b"]
	var thin := POST / WallLine.HALF if pale else 1.0
	var na: Vector2 = s["na"] * thin
	var nb: Vector2 = s["nb"] * thin
	var n: Vector2 = s["n"]
	var ga := _joint(v, segs, i, at)
	var gb := _ground(v, at, s["mid"]) if bool(s["last"]) else _joint(v, segs, (i + 1) % segs.size(), at)
	var low := minf(ga, gb)
	for p in [a + na, a - na, b + nb, b - nb]:
		low = minf(low, _ground(v, at, p))
	var body := tall - (TIP if pale else mt)
	var ha := ga + body
	var hb := gb + body
	var made := 0
	# a curve is lit as a curve; where two straight stretches meet at a corner each keeps its own light
	var ua: Vector2 = na.normalized() if na.normalized().dot(n) > 0.985 else n
	var ub: Vector2 = nb.normalized() if nb.normalized().dot(n) > 0.985 else n
	var key := "pale:%d" % (int(s["s"]) % 2) if pale else "wall:0"
	for side in [1.0, -1.0]:
		var p: Vector2 = b + nb * side if side > 0.0 else a + na * side
		var q: Vector2 = a + na * side if side > 0.0 else b + nb * side
		made += _tall(st, p, q, hb if side > 0.0 else ha, ha if side > 0.0 else hb, tall, body, low, key, 0.0, 16.0, (ub if side > 0.0 else ua) * side, (ua if side > 0.0 else ub) * side, org)
	var d := (b - a).normalized()
	if bool(s["first"]):   # (an end at a gap; one in a tower is not seen)
		made += _tall(st, a + na, a - na, ha, ha, tall, body, low, key, 0.0, 32.0 * WallLine.HALF * thin, -d, -d, org)
	if bool(s["last"]):
		made += _tall(st, b - nb, b + nb, hb, hb, tall, body, low, key, 0.0, 32.0 * WallLine.HALF * thin, d, d, org)
	if pale:
		return made + _stakes(st, s, na, nb, ha, hb, org)
	made += _flat(st, [_p3(a + na, ha, org), _p3(b + nb, hb, org), _p3(b - nb, hb, org), _p3(a - na, ha, org)], V._wall_uv("wall:0", 0.0, 16.0, 7.0, 9.0), WALK)
	var deep := minf(float(wd["merlon_depth"]), WallLine.HALF * 0.5) / WallLine.HALF
	for f in [0.25, 0.75]:
		for w in [1.0, deep - 1.0]:
			made += _block(st, s, f - MERLON_LONG * 0.5, f + MERLON_LONG * 0.5, w, w - deep, ha, hb, mt, V._wall_uv("wall:0", 1.0, 4.0, 1.0, 5.0), org)
	return made


## A face as tall as the wall with its picture hung from the top, `body` under the picture's battlements, down to `low`: past the picture's own foot
## (the ground falls away under it) its lowest courses go on, over its dark foot.
static func _tall(st: SurfaceTool, a: Vector2, b: Vector2, ha: float, hb: float, tall: float, body: float, low: float, key: String, u0: float, u1: float, na: Vector2, nb: Vector2, org: Vector2i) -> int:
	var T := 16.0
	var px := tall * T
	var r0 := px - body * T + 1.0   # (under the picture's own battlements and their line of ink)
	var more := maxf(ha, hb) - body - low
	if more < 0.01 and absf(ha - hb) < 0.01:
		return _face(st, a, b, ha, hb, ha - body, hb - body, V._wall_uv(key, u0, u1, r0, px), na, nb, org)
	var foot := 7.0 / T   # the last course and the dark foot
	var ma := ha - body + foot
	var mb := hb - body + foot
	_face(st, a, b, ha, hb, ma, mb, V._wall_uv(key, u0, u1, r0, px - 7.0), na, nb, org)
	var need := minf((maxf(ma, mb) - low) * T, 39.0)
	_face(st, a, b, ma, mb, low, low, V._wall_uv(key, u0, u1, px - need, px), na, nb, org)
	return 2


## The points of a stretch's four stakes, on the palisade's top.
static func _stakes(st: SurfaceTool, s: Dictionary, na: Vector2, nb: Vector2, ha: float, hb: float, org: Vector2i) -> int:
	var a: Vector2 = s["a"]
	var b: Vector2 = s["b"]
	for i in 4:
		var f0 := float(i) * 0.25
		var f1 := f0 + 0.25
		var c: Array = []
		for fw in [[f0, 1.0], [f1, 1.0], [f1, -1.0], [f0, -1.0]]:
			c.append(_p3(a.lerp(b, fw[0]) + na.lerp(nb, fw[0]) * float(fw[1]), lerpf(ha, hb, fw[0]), org))
		var tip := _p3(a.lerp(b, f0 + 0.125), lerpf(ha, hb, f0 + 0.125) + TIP + [0.0, 0.1, -0.06, 0.05][(i + int(s["s"]) * 3) % 4], org)
		var uv: Rect2 = V._wall_uv("pale:0", 1.0, 3.0, 4.0, 12.0)
		var mid := ((c[0] as Vector3) + (c[2] as Vector3)) * 0.5
		for k in 4:
			var p: Vector3 = c[k]
			var q: Vector3 = c[(k + 1) % 4]
			V._ttri(st, [p, q, tip], [Vector2(uv.position.x, uv.end.y), uv.end, Vector2(uv.position.x + uv.size.x * 0.5, uv.position.y)],
				((p + q) * 0.5 - mid + Vector3.UP * 0.12).normalized(), Color.WHITE)
	return 16


# ---------------------------------------------------------------- towers

static func _tower(v, st: SurfaceTool, t: Dictionary, at: Vector2i, org: Vector2i, banner: String) -> int:
	var c: Vector2 = t["c"]
	var h: Vector2 = t["half"]
	var gate: bool = t["gate"] != ""
	var pale := str(t["mat"]) == "pale"
	var mt := float(V.setting("walls")["merlon_tiles"])
	var tall := WallArt.tiles_tall("tower")
	var ground := _ground(v, at, c)
	var low := ground
	for off in [Vector2(h.x, h.y), Vector2(h.x, -h.y), Vector2(-h.x, h.y), Vector2(-h.x, -h.y)]:
		low = minf(low, _ground(v, at, c + off))
	var hi := ground + (GATE_TALL if gate else tall) - mt
	var plain := "pale_tower" if pale else "tower"
	var jamb: Vector2i = t["jamb"]
	var made := 0
	for side in V.SIDES:
		var n := Vector2(side)
		var along := Vector2(-n.y, n.x)   # (left to right as one looks at the face)
		var reach := absf(along.x) * h.x + absf(along.y) * h.y
		var mid := c + Vector2(n.x * h.x, n.y * h.y)
		var len := reach * 2.0
		var from := 0.0
		while from < len - 0.01:   # a tile of the picture at a time, what is left over cut from it
			var to := minf(len, from + 1.0)
			var a := mid - along * (reach - from)
			var b := mid - along * (reach - to)
			var key := "%s:%d" % [plain, int(from) % 2]
			if gate and not bool(t["own"]) and jamb.x * side.x == 0 and jamb.y * side.y == 0 and ((a + b) * 0.5 - c).dot(Vector2(jamb)) > 0.0:
				key = "jamb:0:%s" % banner   # the half by the passage carries the town's banner, in front and behind
			made += _tall(st, a, b, hi, hi, tall, tall - mt, low, key, 0.0, 16.0 * (to - from), n, n, org)
			from = to
	var x0 := c.x - h.x
	var x1 := c.x + h.x
	var z0 := c.y - h.y
	var z1 := c.y + h.y
	var top: Rect2 = V._wall_uv(plain + ":0", 0.0, 16.0, 7.0, 9.0)
	made += _flat(st, [_p3(Vector2(x0, z0), hi, org), _p3(Vector2(x1, z0), hi, org), _p3(Vector2(x1, z1), hi, org), _p3(Vector2(x0, z1), hi, org)], top, WALK)
	# battlements round it: a row along the north and the south from corner to corner, and between them on the other two sides
	var uv: Rect2 = V._wall_uv(plain + ":0", 1.0, 4.0, 1.0, 5.0) if not pale else V._wall_uv("pale:0", 0.0, 4.0, 4.0, 10.0)
	var md := 0.2
	var long := 0.32
	var blocks: Array = []
	var k := maxi(2, roundi(h.x * 2.0 / 0.6))
	for i in k:
		var x := lerpf(x0, x1 - long, float(i) / float(k - 1))
		blocks.append([Vector2(x, z0), Vector2(x + long, z0 + md)])
		blocks.append([Vector2(x, z1 - md), Vector2(x + long, z1)])
	k = maxi(2, roundi(h.y * 2.0 / 0.6))
	for i in range(1, k - 1):
		var z := lerpf(z0, z1 - long, float(i) / float(k - 1))
		blocks.append([Vector2(x0, z), Vector2(x0 + md, z + long)])
		blocks.append([Vector2(x1 - md, z), Vector2(x1, z + long)])
	for bl in blocks:
		made += V._tbox(st, _p3(bl[0], hi, org), _p3(bl[1], hi + mt, org), uv, Color.WHITE)
	return made


# ---------------------------------------------------------------- the passages

## The lintel over a passage, from inside the one tower to inside the other.
static func _lintel(v, st: SurfaceTool, g: Dictionary, at: Vector2i, org: Vector2i) -> int:
	var pale := str(g["mat"]) == "pale"
	var mt := float(V.setting("walls")["merlon_tiles"])
	var tall := WallArt.tiles_tall("arch")
	var a: Vector2 = g["a"]
	var b: Vector2 = g["b"]
	var axis := Vector2(1, 0) if int(g["axis"]) == 0 else Vector2(0, 1)
	var n := Vector2(axis.y, axis.x) * WallLine.HALF
	var lo := _ground(v, at, Vector2(g["centre"]) + Vector2(0.5, 0.5)) + (ARCH_FOOT if not pale else ARCH_FOOT + 0.4)
	var hi := lo + tall - mt
	var made := 0
	var T := 16.0
	var face_n := (b - a).normalized()
	face_n = Vector2(face_n.y, -face_n.x)
	var toward := axis * signf((b - a).dot(axis))
	for i in 3:
		var f0 := float(i) / 3.0
		var f1 := float(i + 1) / 3.0
		var p := a.lerp(b, f0)
		var q := a.lerp(b, f1)
		if i == 0:
			p -= toward * INTO
		if i == 2:
			q += toward * INTO
		var key := "pale_beam:%d" % (i % 2) if pale else "arch:%d" % (i - 1)
		for side in [1.0, -1.0]:
			var off: Vector2 = n * side
			var fn := face_n if face_n.dot(off) > 0.0 else -face_n
			made += _face(st, p + off, q + off, hi, hi, lo, lo, V._wall_uv(key, 0.0, T, mt * T + 1.0, tall * T), fn, fn, org)
			if not pale:   # the arch's own underside, in the dark: the picture's opening shows it
				made += _under(st, p, q, n * side, lo, f0, f1, org)
		made += _flat(st, [_p3(p + n, hi, org), _p3(q + n, hi, org), _p3(q - n, hi, org), _p3(p - n, hi, org)], V._wall_uv(key if pale else "wall:0", 0.0, T, 7.0, 9.0), WALK)
		if not pale:
			for m in 2:
				for side in [1.0, -1.0]:
					var s := {"a": p, "b": q, "na": n * side, "nb": n * side, "n": n.normalized() * side}
					var f := (float(m) + 0.5) * 0.5
					made += _block(st, s, f - MERLON_LONG * 0.5, f + MERLON_LONG * 0.5, 1.0, 0.5, hi, hi, mt, V._wall_uv("wall:0", 1.0, 4.0, 1.0, 5.0), org)
	return made


## Half the soffit of the arch over one third of the passage: strips under the curve WallArt's arch leaves open (an ellipse), from the middle to a face.
static func _under(st: SurfaceTool, p: Vector2, q: Vector2, off: Vector2, lo: float, f0: float, f1: float, org: Vector2i) -> int:
	var uv: Rect2 = V._wall_uv("tower:0", 2.0, 14.0, 34.0, 38.0)
	var steps := 4
	for j in steps:
		var a := p.lerp(q, float(j) / float(steps))
		var b := p.lerp(q, float(j + 1) / float(steps))
		var ya := lo + _rise(lerpf(f0, f1, float(j) / float(steps)))
		var yb := lo + _rise(lerpf(f0, f1, float(j + 1) / float(steps)))
		V._tquad(st, [_p3(a, ya, org), _p3(b, yb, org), _p3(b + off * 0.96, yb, org), _p3(a + off * 0.96, ya, org)], V._corners(uv), Vector3.DOWN, Color(0.62, 0.62, 0.68))
	return steps


## How high the arch's opening is over the lintel's foot, `f` of the way across the passage (WallArt's "arch": 22 by 18 art pixels from its middle).
static func _rise(f: float) -> float:
	var x := (f * 48.0 - 24.0) / 22.0
	return 18.0 / 16.0 * sqrt(maxf(0.0, 1.0 - x * x))


## A gate's leaf, across the middle of its passage up to the top of the arch.
static func _leaf(v, st: SurfaceTool, g: Dictionary, at: Vector2i, org: Vector2i) -> int:
	var a: Vector2 = g["a"]
	var b: Vector2 = g["b"]
	var axis := Vector2(1, 0) if int(g["axis"]) == 0 else Vector2(0, 1)
	var toward := axis * signf((b - a).dot(axis))
	var n := Vector2(axis.y, axis.x) * float(V.setting("walls")["leaf_depth"]) * 0.5
	var lo := _ground(v, at, Vector2(g["centre"]) + Vector2(0.5, 0.5))
	var hi := lo + ARCH_FOOT + 1.2
	var T := 16.0
	var made := 0
	for i in 3:
		var p := a.lerp(b, float(i) / 3.0)
		var q := a.lerp(b, float(i + 1) / 3.0)
		if i == 0:
			p -= toward * INTO
		if i == 2:
			q += toward * INTO
		var uv: Rect2 = V._wall_uv("leaf:%d" % (i % 2), 0.0, T, 0.0, WallArt.tiles_tall("leaf") * T)
		for side in [1.0, -1.0]:
			made += _face(st, p + n * side, q + n * side, hi, hi, lo, lo, uv, n.normalized() * side, n.normalized() * side, org)
		made += _flat(st, [_p3(p + n, hi, org), _p3(q + n, hi, org), _p3(q - n, hi, org), _p3(p - n, hi, org)], V._wall_uv("leaf:0", 0.0, T, 0.0, 3.0))
	return made
