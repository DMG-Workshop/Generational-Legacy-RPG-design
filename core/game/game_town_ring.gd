## The ring of a settlement's palisade or wall (GameWorks, stage 4 of the kingdom; data/world/works.json `ring`): where it runs, where its
## gates are and where it stands open. It runs a little off every lot, lane, door and the old stones, as a square with its corners cut. A tile
## of it is raised only on dry ground of nobody's: at a tree, a rock, water, a road, a post, a landmark or a cave mouth there is a gap. Then
## the ground is walked over, and wherever the ring would shut off something that could be reached before, it is opened. So nothing of the
## land moves, and nobody is ever shut in: the gates of a settlement stand open by night too.
## A pure function of the settlement's lots and the land; GameSettle.sync asks once for each change of the two and hands it to GameWalls.
class_name GameTownRing
extends RefCounted

const OUT := 5           # how far past the ring the ground is looked at
static var plans := 0    # how often a ring was worked out (tests: only when the lots or the work change)


static func _s(key: String) -> int:
	return int(GameWorks.data()["ring"][key])


## The ground the ring must leave free on its inner side: every lot with its doorstep, the lanes, the green and the old stones, as rectangles.
static func core(h: Dictionary) -> Array:
	var out: Array = [Rect2i(int(h["x"]) - 1, int(h["z"]) - 1, 3, 3), Rect2i(int(h["site"]["green"][0]), int(h["site"]["green"][1]), 1, 1)]
	for l in h["site"]["lots"]:
		out.append(Rect2i(int(l[0]), int(l[1]), int(l[2]), int(l[3]) + 1))
		for t in GameSettle.lane_of(l):
			out.append(Rect2i(t, Vector2i.ONE))
	return out


## The outline: {box, cuts [nw, ne, sw, se]}: each corner is cut as far as the ground inside allows.
static func outline(h: Dictionary) -> Dictionary:
	var rects := core(h).map(func(r): return (r as Rect2i).grow(_s("margin")))
	var box: Rect2i = rects[0]
	for r in rects:
		box = box.merge(r)
	var most := mini(_s("cut"), (mini(box.size.x, box.size.y) - 11) / 2)
	var cuts := [most, most, most, most]
	for r in rects:
		var a: Vector2i = (r as Rect2i).position - box.position
		var b: Vector2i = box.end - (r as Rect2i).end
		for i in 4:
			cuts[i] = mini(cuts[i], (a.x if i % 2 == 0 else b.x) + (a.y if i < 2 else b.y))
	return {"box": box, "cuts": cuts.map(func(c): return maxi(0, c))}


static func _within(o: Dictionary, x: int, z: int) -> bool:
	var b: Rect2i = o["box"]
	if not b.has_point(Vector2i(x, z)):
		return false
	var w := x - b.position.x
	var e := b.end.x - 1 - x
	var n := z - b.position.y
	var s := b.end.y - 1 - z
	return w + n >= int(o["cuts"][0]) and e + n >= int(o["cuts"][1]) and w + s >= int(o["cuts"][2]) and e + s >= int(o["cuts"][3])


## The ring of a settlement as GameWalls takes a plan ({wall, gates, radius, rows, rim}, offsets from the ruin) and `safe`: for each raised tile
## the nearest open tile inside it, for whoever stood there. `mat` is "pale" for a palisade, "" for stone.
static func plan(d: GameDynasty, h: Dictionary, mat: String) -> Dictionary:
	plans += 1
	var mid := Vector2i(int(h["x"]), int(h["z"]))
	var o := outline(h)
	var box: Rect2i = (o["box"] as Rect2i).grow(OUT)
	var n := maxi(box.size.x, box.size.y)
	var from := box.position
	var walk := PackedByteArray()
	var high := PackedInt32Array()
	walk.resize(n * n)
	high.resize(n * n)
	var ground := GamePath.world_ground(d, null, GameWorldGen.MINE_SITE, false)
	var mover: Dictionary = GamePath.data()["movers"]["walker"]
	for j in n:
		for i in n:
			if GamePath.passable(ground, Vector3i(from.x + i, GamePath.SURFACE, from.y + j), mover):
				walk[j * n + i] = 1
				high[j * n + i] = GameWorldGen.height_at(d.seed_value, from.x + i, from.y + j)
	for l in h["site"]["lots"]:   # (built on or not: the ring does not change as they fill)
		for dz in int(l[3]):
			for dx in int(l[2]):
				walk[(int(l[1]) + dz - from.y) * n + int(l[0]) + dx - from.x] = 0
	var green := (int(h["site"]["green"][1]) - from.y) * n + int(h["site"]["green"][0]) - from.x
	var before := GameSettle._flood(walk, high, n, green)
	# the line, and where it can be raised
	var line := {}   # Vector2i -> whether a piece can stand there
	var no := GameSettle._reserved(d, box, "lm:%d:%d" % [mid.x, mid.y])
	var rows := {}
	var inner := {}
	for j in n:
		for i in n:
			var t := from + Vector2i(i, j)
			if not _within(o, t.x, t.y):
				continue
			var row: Vector2i = rows.get(t.y - mid.y, Vector2i(t.x - mid.x, t.x - mid.x))
			rows[t.y - mid.y] = Vector2i(mini(row.x, t.x - mid.x), maxi(row.y, t.x - mid.x))
			var rim := false
			for dz in [-1, 0, 1]:
				for dx in [-1, 0, 1]:
					rim = rim or not _within(o, t.x + dx, t.y + dz)
			if rim:
				line[t] = walk[j * n + i] == 1 and _raisable(d, t, no)
			else:
				inner[t] = true
	var gates := _gates(d, h, o, line, walk, high, before, n, from)
	var wall := {}
	for t in line:
		if line[t]:
			wall[t] = {"k": "wall", "s": 0, "i": 0}
	for g in gates:
		var tang := Vector2i(1, 0) if (g["dir"] as Vector2i).x == 0 else Vector2i(0, 1)
		for off in range(-1 - _s("towers"), 2 + _s("towers")):
			var t: Vector2i = (g["centre"] as Vector2i) + tang * off
			if absi(off) <= 1:
				wall[t] = {"k": "gate", "s": 0, "i": off, "a": g["axis"]}
			else:
				wall[t] = {"k": "jamb" if absi(off) == 2 else "tower", "s": signi(off), "i": 0}
	var after := _open_up(wall, walk, high, before, n, from, green)
	var out := {"wall": {}, "gates": [], "radius": 0.0, "rows": rows, "rim": [], "safe": {}}
	for t in wall:
		var rec: Dictionary = wall[t]
		if mat != "":
			rec["m"] = mat
		out["wall"][(t as Vector2i) - mid] = rec
		out["radius"] = maxf(out["radius"], Vector2((t as Vector2i) - mid).length())
		if str(rec["k"]) in GameWalls.SOLID:
			out["safe"][t] = _step_in(t, inner, after, n, from, from + Vector2i(green % n, green / n))
	for g in gates:
		var e: Dictionary = (g as Dictionary).duplicate()
		for k in ["centre", "inner", "outer"]:
			e[k] = (e[k] as Vector2i) - mid
		for k in ["tiles", "posts"]:
			e[k] = (e[k] as Array).map(func(t: Vector2i) -> Vector2i: return t - mid)
		out["gates"].append(e)
	return out


## Whether a piece of the ring can stand on a tile a walker crosses: dry open ground, nobody's and nothing's.
static func _raisable(d: GameDynasty, t: Vector2i, no: Dictionary) -> bool:
	if no.has(t) or GameWorldGen.in_anchor_ground(t.x, t.y) or GameWalls.cleared(t.x, t.y) or GameTown.blocks(t.x, t.y):
		return false
	return _dry(d, t) and not GameRoads.on_road(d, t.x, t.y) and not GameRoads.home_way(d, t.x, t.y) and not GameRoads.far_way(t.x, t.y) \
			and not GameSettle.waygate_at(d, t.x, t.y) and GameBuild.kind_at(d, t.x, GameBuild.SURFACE, t.y) == ""


## Whether a tile has neither water nor anything growing or lying on it.
static func _dry(d: GameDynasty, t: Vector2i) -> bool:
	var tile := GameWorldGen.tile(d, t.x, t.y)
	return str(tile["body"]) == "" and (tile["node"] as Dictionary).is_empty()


## The two gates: on different sides, the first where the way out is shortest to a road, the second across from it if it can be.
static func _gates(d: GameDynasty, h: Dictionary, o: Dictionary, line: Dictionary, walk: PackedByteArray, high: PackedInt32Array, before: PackedByteArray, n: int, from: Vector2i) -> Array:
	var box: Rect2i = o["box"]
	var climb := int(GamePath.data()["movers"]["walker"]["max_climb"])
	var green := Vector2i(int(h["site"]["green"][0]), int(h["site"]["green"][1]))
	var wide := 1 + _s("towers")
	var found: Array = []   # the best on each side: [score, gate]
	for side in ["n", "e", "s", "w"]:
		var dir: Vector2i = GameWalls.DIRS[side]
		var tang := Vector2i(1, 0) if dir.x == 0 else Vector2i(0, 1)
		var cuts: Array = o["cuts"]
		var ends: Array = {"n": [cuts[0], cuts[1]], "s": [cuts[2], cuts[3]], "w": [cuts[0], cuts[2]], "e": [cuts[1], cuts[3]]}[side]
		var start := Vector2i(box.end.x - 1 if dir.x > 0 else box.position.x, box.end.y - 1 if dir.y > 0 else box.position.y)
		var long := box.size.x if dir.x == 0 else box.size.y
		var best: Array = []
		for k in range(int(ends[0]) + 1 + wide, long - int(ends[1]) - 1 - wide):
			var c := start + tang * k
			var fits := true
			for off in range(-wide, wide + 1):
				var at := c + tang * off
				if absi(off) > 1:
					fits = fits and bool(line.get(at, false))
				else:
					for deep in range(-2, 3):   # two tiles in and out, as wide as a cart
						var q := at + dir * deep - from
						fits = fits and before[q.y * n + q.x] == 1
					fits = fits and _dry(d, at)
			if not fits:
				continue
			var steep := 0
			for deep in range(-2, 2):
				var a := c + dir * deep - from
				var b := a + dir
				steep = maxi(steep, absi(high[a.y * n + a.x] - high[b.y * n + b.x]))
			if steep > climb:
				continue
			var score := minf(80.0, GameWorldGen.road_distance(float(c.x + dir.x * 2), float(c.y + dir.y * 2))) + float(absi((c - green).x * tang.x + (c - green).y * tang.y)) + float(steep) * 6.0
			if best.is_empty() or score < float(best[0]):
				best = [score, {"side": side, "n": 1, "axis": "ns" if dir.x == 0 else "ew", "dir": dir, "shift": k, "tiles": [c - tang, c, c + tang], "centre": c, "inner": c - dir, "outer": c + dir,
					"posts": [c - dir - tang * 2, c - dir + tang * 2], "road": ""}]
		if not best.is_empty():
			found.append(best)
	found.sort_custom(func(a, b): return float(a[0]) < float(b[0]))
	if found.size() < 2:
		return found.map(func(e): return e[1])
	var first: Dictionary = found[0][1]
	var second: Dictionary = found[1][1]
	for e in found:
		if (e[1]["dir"] as Vector2i) == -(first["dir"] as Vector2i):
			second = e[1]
	return [first, second]


## Takes pieces out of `wall` until everything that was reached from the green before is reached again. Returns what is.
static func _open_up(wall: Dictionary, walk: PackedByteArray, high: PackedInt32Array, before: PackedByteArray, n: int, from: Vector2i, green: int) -> PackedByteArray:
	var w := walk.duplicate()
	var solid := {}   # index -> tile
	for t in wall:
		if str(wall[t]["k"]) in GameWalls.SOLID:
			var k: int = (t.y - from.y) * n + t.x - from.x
			solid[k] = t
			w[k] = 0
	while true:
		var now := GameSettle._flood(w, high, n, green)
		var lost := -1
		for k in n * n:
			if before[k] == 1 and now[k] == 0 and not solid.has(k):
				lost = k
				break
		if lost < 0:
			return now
		# the piece shut off from `lost`, and the ring's tile between it and the open ground (or, where the ring is two deep, any beside it)
		var shut := GameSettle._flood(w, high, n, lost)
		var pick := -1
		for k in solid:
			if before[k] == 0:
				continue
			var near: Array = [k - 1, k + 1, k - n, k + n]
			if near.any(func(q): return shut[q] == 1):
				pick = k
				if near.any(func(q): return now[q] == 1):
					break
		if pick < 0:   # (nothing of the ring's parts it: cannot be, and no ring is better than a wrong one)
			wall.clear()
			return before
		wall.erase(solid[pick])
		solid.erase(pick)
		w[pick] = 1
	return before


static func _step_in(t: Vector2i, inner: Dictionary, open: PackedByteArray, n: int, from: Vector2i, green: Vector2i) -> Vector2i:
	for r in range(1, 8):
		for dz in range(-r, r + 1):
			for dx in range(-r, r + 1):
				var q := t + Vector2i(dx, dz)
				if maxi(absi(dx), absi(dz)) == r and inner.has(q) and open[(q.y - from.y) * n + q.x - from.x] == 1:
					return q
	return green
