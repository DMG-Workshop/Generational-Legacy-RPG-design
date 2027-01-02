## A way put into a cavern of the underworld that is older than the way (data/world/under_below.json `cuts`: by band, the cavern's `code`, the
## `way`, and the spot it keeps far `from`): the gap in the Blind Wyrm's lair that leads under the Deep. Houses have walked those bands already,
## so nothing that was there may change. The way is one tile of what was solid rock, beside a tile that can be walked to in a straight line from
## the cavern's middle, and it is added when all the rest of the plan (GameUnderLand._make, GameUnderAnnex) is done: every cavern, passage and
## spot, and every tile that was not rock, stays what it was. Its spot has `cut`, so that GameUnderLand._ways clears no line to it.
## The rock of a lair cannot be dug (GameUnderDig), so no house has a tunnel there. Pure, as GameUnderLand.
class_name GameUnderCut
extends RefCounted

const L := preload("res://core/game/game_under_land.gd")
const RAYS := 72   # how many bearings from the cavern's middle are tried


static func of(band: String) -> Dictionary:
	return L.data().get("cuts", {}).get(band, {})


## Adds the band's way to its finished plan.
static func add(sv: int, band: String, lay: Dictionary) -> void:
	var cut := of(band)
	if cut.is_empty():
		return
	for c in lay["caverns"]:
		if str(c["code"]) != str(cut["code"]):
			continue
		var at := _place(sv, band, lay, c, str(cut["from"]))
		var way := str(cut["way"])
		L._add_spot(lay, {"kind": "way", "id": way, "key": way, "cavern": int(c["i"]), "at": at, "cut": true})
		return


## The tile of rock for it: of those at the end of a clear line from the middle, the one farthest from the spot it keeps away from (ties by the seed).
static func _place(sv: int, band: String, lay: Dictionary, c: Dictionary, from: String) -> Vector2i:
	var away: Vector2 = c["c"]
	for s in lay["spots"]:
		if str(s["id"]) == from:
			away = Vector2(s["at"])
	var middle: Vector2 = c["c"]
	var reach := ceili(float(c["r"]) * 1.3)
	var ways := L._ways(lay, Rect2(middle, Vector2.ZERO).grow(float(reach)))
	var best := Vector2i(middle)
	var best_d := -1.0
	for n in RAYS:
		var way := Vector2.from_angle(TAU * float(n) / float(RAYS))
		var last := Vector2i(middle)
		for step in range(1, reach * 2):
			var t := Vector2i((middle + way * float(step) * 0.5).floor())
			if t == last:
				continue
			var side := t - last
			if absi(side.x) + absi(side.y) > 1:   # (across a corner: by way of the tile beside it)
				var by := last + Vector2i(side.x, 0)
				var what := _at(sv, lay, ways, by)
				if what != 2:
					if what == 0:
						t = by
					else:
						break
			var kind := _at(sv, lay, ways, t)
			if kind == 1:
				break
			if kind == 0:
				var dist := Vector2(t).distance_to(away) + L.u([sv, "under", band, "cut", n]) * 2.0
				if dist > best_d and _walled(sv, lay, ways, t):
					best_d = dist
					best = t
				break
			last = t
	if best_d < 0.0:   # (no bearing ends in a wall that will do, which is rare: a tile of the wall that can be walked to some other way)
		var tiles := _reached(sv, lay, ways, Vector2i(middle), reach)
		for row in tiles:
			var t: Vector2i = row
			var dist := Vector2(t).distance_to(away)
			if dist > best_d and _walled(sv, lay, ways, t):
				best_d = dist
				best = t
	return best


## Every tile of rock beside the floor that can be walked to from a tile, no further than `reach` from it.
static func _reached(sv: int, lay: Dictionary, ways: Dictionary, from: Vector2i, reach: int) -> Array:
	var seen := {from: true}
	var queue: Array = [from]
	var rock: Array = []
	while not queue.is_empty():
		var t: Vector2i = queue.pop_back()
		for s in L.SIDES:
			var q: Vector2i = t + s
			if seen.has(q) or maxi(absi(q.x - from.x), absi(q.y - from.y)) > reach:
				continue
			seen[q] = true
			var kind := _at(sv, lay, ways, q)
			if kind == 2:
				queue.append(q)
			elif kind == 0:
				rock.append(q)
	return rock


## Whether a tile of rock has rock on three sides, and is well inside the band.
static func _walled(sv: int, lay: Dictionary, ways: Dictionary, t: Vector2i) -> bool:
	var sz: Vector2i = lay["core"]
	if t.x < 2 or t.y < 2 or t.x >= sz.x - 2 or t.y >= sz.y - 2 or lay["by_at"].has(t):
		return false
	var open := 0
	for s in L.SIDES:
		open += 1 if _at(sv, lay, ways, t + s) != 0 else 0
	return open == 1


## What a tile of the plan is: 0 rock, 1 open but in the way, 2 floor.
static func _at(sv: int, lay: Dictionary, ways: Dictionary, t: Vector2i) -> int:
	if t.x < 1 or t.y < 1 or t.x >= int(lay["core"].x) - 1 or t.y >= int(lay["core"].y) - 1:
		return 0
	var p := Vector2(t) + Vector2(0.5, 0.5)
	for c in lay["caverns"]:
		if c.has("added"):
			continue
		var off: Vector2 = p - (c["c"] as Vector2)
		if off.length() < float(c["r"]) * 1.24 and off.length() <= L._edge(c, off.angle()):
			return 2 if L.walkable(L._open_cell(sv, lay, c, ways, t.x, t.y, float(L.setting("passage_clear")), float(L.setting("spoke_clear")))) else 1
	return 1 if L._in_passage(sv, p, t.x, t.y, ways["wide"]) else 0


## Lays the way over the cells of a block: its tile, and rock round it where there was nothing to see.
static func lay_over(lay: Dictionary, out: Dictionary, x0: int, z0: int, n: int) -> void:
	for s in lay["cuts"]:
		var at: Vector2i = s["at"]
		if at.x < x0 - 1 or at.y < z0 - 1 or at.x > x0 + n or at.y > z0 + n:
			continue
		var land := str(lay["caverns"][int(s["cavern"])]["land"])
		for dz in [-1, 0, 1]:
			for dx in [-1, 0, 1]:
				var t := at + Vector2i(dx, dz)
				if t.x < x0 or t.y < z0 or t.x >= x0 + n or t.y >= z0 + n:
					continue
				var k := GameInterior.key(t.x, t.y)
				if t == at:
					out[k] = "uw_way:" + land
				elif not out.has(k):
					out[k] = "ub_rock:" + land


static func validate() -> Array:
	var bad: Array = []
	var dat := L.data()
	for band in dat.get("cuts", {}):
		var cut: Dictionary = dat["cuts"][band]
		if not dat["bands"].has(band) or not dat["caverns"].has(str(cut.get("code", ""))) or not dat["ways"].has(str(cut.get("way", ""))):
			bad.append("under_below.json: the cut of %s needs a cavern and a way there are" % band)
		elif not dat["bands"][band]["templates"].all(func(t): return "".join(PackedStringArray(t)).count(str(cut["code"])) == 1):
			bad.append("under_below.json: the cut of %s needs a cavern that stands once in every template" % band)
	return bad
