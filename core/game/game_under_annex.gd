## Ground added to a band of the underworld after its plan was first made (data/world/under_hold.json `annex`): one more cavern, south of the
## band's old edge, joined on by a passage of its own. Houses have been down there already, so nothing that was there may change: the old
## plan (GameUnderLand._make) is finished first and never touched, the new cavern lies wholly past the old edge (`core`), its dice are keyed apart
## ("annex"), and the passage is cut only through what was solid rock: it starts at a tile of an old cavern that can be walked to from that
## cavern's middle and has nothing but rock between it and the old edge. A band grows to the south only, so the numbers of its blocks (what a
## save remembers as seen) stay what they were.
##
## In the layout: the cavern (with `added`: true) and its spots and houses come after the old ones, `core` is the old size and `join` the
## passage {a, b, pts}, kept apart from `passages` so that the old ground does not make way for it. Pure, as GameUnderLand.
class_name GameUnderAnnex
extends RefCounted

const L := preload("res://core/game/game_under_land.gd")


static func of(band: String) -> Dictionary:
	return L.data().get("annex", {}).get(band, {})


## Adds the band's new cavern to its finished plan.
static func add(sv: int, band: String, lay: Dictionary) -> void:
	var an := of(band)
	if an.is_empty():
		return
	var key := [sv, "under", band, "annex"]
	var core: Vector2i = lay["core"]
	var olds: Array = (lay["caverns"] as Array).filter(func(c): return Vector2(c["c"]).y > float(core.y) - float(an["tall"]) and str(c["code"]) not in an["not_from"])
	olds.sort_custom(func(a, b): return L.u(key + ["from", a["i"]]) < L.u(key + ["from", b["i"]]))
	var from: Dictionary = {}
	var start := GameWorldGen.NOWHERE
	for c in olds:
		start = _last_floor(sv, lay, c)
		if start != GameWorldGen.NOWHERE:
			from = c
			break
	if from.is_empty():   # (no seed has been seen to need it: then the passage runs from the middle of a cavern, through its rock)
		from = olds[0]
		start = Vector2i(from["c"])
	var code := str(an["code"])
	var cd: Dictionary = L.data()["caverns"][code]
	var tall := float(an["tall"])
	var mid := Vector2(clampf(float(from["c"].x) + (L.u(key + ["x"]) - 0.5) * 14.0, 29.0, float(core.x) - 29.0), float(core.y) + tall * 0.5 - 1.0)
	var i := (lay["caverns"] as Array).size()
	var c := {"i": i, "code": code, "land": str(cd["land"]), "name": str(cd["name"]), "c": Vector2(Vector2i(mid)) + Vector2(0.5, 0.5),
		"r": lerpf(float(an["radius"][0]), float(an["radius"][1]), L.u(key + ["r"])), "p": [L.u(key + ["p1"]) * TAU, L.u(key + ["p2"]) * TAU, L.u(key + ["p3"]) * TAU],
		"sea": null, "quiet": bool(cd.get("quiet", false)), "settled": str(cd.get("settled", "")), "lair": false, "added": true}
	lay["caverns"].append(c)
	var a := Vector2(start) + Vector2(0.5, 0.5)
	lay["join"] = {"a": int(from["i"]), "b": i, "pts": [a, (a + (c["c"] as Vector2)) * 0.5 + Vector2((L.u(key + ["bend"]) - 0.5) * 6.0, 0.0), c["c"]]}
	_place(key, lay, c, cd)


## The tile nearest the old edge that can be walked to from a cavern's middle and has only rock south of it; NOWHERE for none. Looks from the
## middle southward first, so it asks for few tiles.
static func _last_floor(sv: int, lay: Dictionary, c: Dictionary) -> Vector2i:
	var middle := Vector2i(c["c"])
	var reach := int(ceilf(float(c["r"]) * 1.25))
	var ways := L._ways(lay, Rect2(Vector2(middle.x - reach, middle.y - 2), Vector2(reach * 2, reach + 4)))
	var seen := {middle: true}
	var rows := {middle.y: [middle]}
	var south := middle.y
	while south >= middle.y - 2:
		var row: Array = rows.get(south, [])
		if row.is_empty():
			south -= 1
			continue
		var t: Vector2i = row.pop_back()
		if absi(t.x - middle.x) <= 10 and range(t.y + 1, int(lay["core"].y)).all(func(z): return _open(sv, lay, c, ways, t.x, z) == 0):
			return t
		for s in L.SIDES:
			var q: Vector2i = t + s
			if seen.has(q) or q.y < middle.y - 2 or q.y >= int(lay["core"].y) - 1:
				continue
			seen[q] = true
			if _open(sv, lay, c, ways, q.x, q.y) == 2:
				if not rows.has(q.y):
					rows[q.y] = []
				rows[q.y].append(q)
				south = maxi(south, q.y)
	return GameWorldGen.NOWHERE


## What a tile of the old ground near a cavern of the last row is: 0 rock, 1 open but in the way, 2 floor.
static func _open(sv: int, lay: Dictionary, c: Dictionary, ways: Dictionary, x: int, z: int) -> int:
	var p := Vector2(float(x) + 0.5, float(z) + 0.5)
	if z >= int(lay["core"].y) - 1:
		return 0
	var off: Vector2 = p - (c["c"] as Vector2)
	if off.length() > L._edge(c, off.angle()) and not L._in_passage(sv, p, x, z, ways["wide"]):
		return 0
	return 2 if L.walkable(L._open_cell(sv, lay, c, ways, x, z, float(L.setting("passage_clear")), float(L.setting("spoke_clear")))) else 1


## The new cavern's people and things on their bearings, its hall against one side and the houses round it.
static func _place(key: Array, lay: Dictionary, c: Dictionary, cd: Dictionary) -> void:
	var side := 0.0 if L.u(key + ["side"]) < 0.5 else PI   # the hall's side, east or west (the passage comes from the north, and a door looks south)
	var want: Array = cd["spots"]
	var order := range(want.size())
	order.sort_custom(func(a, b): return L.u(key + ["order", a]) < L.u(key + ["order", b]))
	var arc := TAU * 0.76
	for n in want.size():
		var w: Dictionary = want[order[n]]
		var at := side + PI - arc * 0.5 + arc * (float(n) + 0.5) / float(want.size())
		var far := 0.34 if n % 2 == 1 else 0.58
		L._add_spot(lay, {"kind": str(w["kind"]), "id": str(w["id"]), "key": str(w["id"]), "cavern": int(c["i"]), "at": Vector2i((c["c"] as Vector2) + Vector2.from_angle(at) * float(c["r"]) * far)})
	var ways := L._ways(lay, Rect2(c["c"], Vector2.ZERO).grow(28.0))
	ways["wide"].append_array(_segs(lay["join"]["pts"]))
	var h: Dictionary = cd["houses"]
	_house(lay, c, ways, side, Vector2i(int(h["hall"][0]), int(h["hall"][1])), 0.55)
	for n in int(h["n"]):
		_house(lay, c, ways, TAU * (float(n) + 0.5) / float(h["n"]), Vector2i(int(h["size"][0]), int(h["size"][1])), 0.3)


## A building near a bearing, as far out as it fits, off every cleared way; none when there is no room.
static func _house(lay: Dictionary, c: Dictionary, ways: Dictionary, bearing: float, big: Vector2i, turn: float) -> void:
	for far in [0.84, 0.78, 0.72, 0.66, 0.6]:
		for s in [0.0, 0.33, -0.33, 0.66, -0.66, 1.0, -1.0]:
			var a: float = bearing + s * turn
			var r := Rect2i(Vector2i((c["c"] as Vector2) + Vector2.from_angle(a) * L._edge(c, a) * far) - big / 2, big)
			if _free(lay, c, ways, r):
				lay["houses"].append(r)
				return


static func _free(lay: Dictionary, c: Dictionary, ways: Dictionary, r: Rect2i) -> bool:
	for h in lay["houses"]:
		if (h as Rect2i).grow(1).intersects(r):
			return false
	for z in range(r.position.y - 1, r.end.y + 1):
		for x in range(r.position.x - 1, r.end.x + 1):
			var q := Vector2(float(x) + 0.5, float(z) + 0.5)
			if L._near_way(q, ways, float(L.setting("passage_clear")), float(L.setting("spoke_clear"))) or q.distance_to(c["c"]) > L._edge(c, (q - (c["c"] as Vector2)).angle()) - 0.5:
				return false
	return true


static func _segs(pts: Array) -> Array:
	var out: Array = []
	for n in pts.size() - 1:
		out.append([pts[n], pts[n + 1]])
	return out


## The added cavern a tile of the new ground is in (its number and 1), 0 for rock: the cavern itself, or the passage to it.
static func open_at(sv: int, lay: Dictionary, x: int, z: int) -> int:
	if not lay.has("join"):
		return 0
	var p := Vector2(float(x) + 0.5, float(z) + 0.5)
	var c: Dictionary = lay["caverns"][int(lay["join"]["b"])]
	var off: Vector2 = p - (c["c"] as Vector2)
	if off.length() < float(c["r"]) * 1.24 and off.length() <= L._edge(c, off.angle()):
		return int(c["i"]) + 1
	return L.cavern_at(lay, x, z) + 1 if L._in_passage(sv, p, x, z, _segs(lay["join"]["pts"])) else 0


static func validate() -> Array:
	var bad: Array = []
	var dat := L.data()
	for band in dat.get("annex", {}):
		var an: Dictionary = dat["annex"][band]
		if not dat["bands"].has(band) or not dat["caverns"].has(str(an.get("code", ""))):
			return ["under_hold.json: the annex of %s needs a band and a cavern there are" % band]
		var cd: Dictionary = dat["caverns"][str(an["code"])]
		if float(an["tall"]) * 0.5 - 1.0 < float(an["radius"][1]) * 1.23:
			bad.append("under_hold.json: the annex of %s is too low for its cavern" % band)
		for k in ["name", "spots", "houses"]:
			if not cd.has(k):
				bad.append("under_hold.json: the cavern %s has no %s" % [an["code"], k])
		for t in dat["bands"][band]["templates"]:
			for r in [t[0], t[-1]]:   # (a template may be turned over)
				if not Array(str(r).split("")).any(func(ch): return ch not in an["not_from"]):
					bad.append("under_hold.json: the annex of %s has no cavern to join in the row %s" % [band, r])
	return bad
