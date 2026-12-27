## Where the works of a town that are houses of their own stand (GameWorks: those with a `lot` in data/world/works.json, the granary and the
## way-house): on open ground of nobody's, by the green of a settlement or within the walls of a chartered town, off every lot, doorstep, lane,
## street, road and gate, off the well, the market's stalls and the mast. They are seen and not walked into, as the well and the stalls are:
## nothing here blocks a tile, and no rule asks for any of it. One place for each, whether it is built yet or not, so nothing moves when the
## next is begun. A pure function of the town and the land, worked out once and only when a town that has such a work is near.
class_name GameWorksYard
extends RefCounted

const REACH := 16        # how far from a settlement's green one may stand
const PAST_WALL := 12    # how far past a chartered town's wall, when there is no room within
const SHADE := 4         # a house this near on the side the 2.5D view looks from until it is turned (south and east) hides what stands behind it,
const SHADE_COST := 5.0  # so such ground counts as this many tiles further off for each step nearer the house
const WALL_SHADE := 3    # and a wall (the town's own, or one that may yet be raised) this near to its south hides it in both views
const WELL := {"id": "well", "lot": [3, 2]}   # the ground a chartered town's well is given: the well on the middle of its front row, open tiles round it
const SQUARE := 4        # the middle of a chartered town is kept free this far

static var searches := 0          # how often the ground was looked over (tests: once for each change of a town)
static var _spots: Dictionary = {}
static var _ids: Array = []
static var _ids_of: Dictionary = {}


## The works that stand on ground of their own, in the data's order.
static func ids() -> Array:
	var data := GameWorks.data()
	if not is_same(data, _ids_of):   # (asked for at every drawing)
		_ids_of = data
		_ids = data["works"].filter(func(w): return w.has("lot")).map(func(w): return str(w["id"]))
	return _ids


## Whether anything of a holding's is, or is being, built on such ground.
static func any(h: Dictionary) -> bool:
	if not h.has("works"):
		return false
	var doing := str((h["works"]["doing"] as Dictionary).get("id", ""))
	for id in ids():
		if id == doing or id in h["works"]["list"]:
			return true
	return false


## What is seen of a holding: [{id, rect (the tiles it is drawn over), stage: "done", "half_built" or "scaffold"}]. [] for a far town not raised.
static func standing(d: GameDynasty, h: Dictionary) -> Array:
	var out: Array = []
	if not any(h):
		return out
	var doing: Dictionary = h["works"]["doing"]
	for id in ids():
		var stage := "done" if GameWorks.has(h, id) else ""
		if stage == "" and str(doing.get("id", "")) == id:   # (as the houses of a settlement: GameSettle.buildings_of)
			stage = "scaffold" if float(doing["year"]) - d.world.year > 0.5 else "half_built"
		if stage == "":
			continue
		var r := spot(d, h, id)
		if r.has_area():
			out.append({"id": id, "rect": r, "stage": stage, "place": str(h["id"])})
	return out


## The same in every holding seen in `view`.
static func seen(d: GameDynasty, view: Rect2i) -> Array:
	var out: Array = []
	if d.kingdom.is_empty():
		return out
	for h in GameKingdom.holdings(d):
		if h.has("works") and view.grow(60).has_point(Vector2i(int(h["x"]), int(h["z"]))):
			out.append_array(standing(d, h).filter(func(s): return view.intersects(s["rect"])))
	return out


## The tiles what stands there is drawn over, one more round each.
static func tiles(d: GameDynasty, h: Dictionary) -> Dictionary:
	var out := {}
	for s in standing(d, h):
		_mark(out, (s["rect"] as Rect2i).grow(1))
	return out


## The ground of one of the works in a holding; an empty rectangle where there is no room, or while a far town is not raised.
static func spot(d: GameDynasty, h: Dictionary, work: String) -> Rect2i:
	var id := str(h["id"])
	var own := h.has("site")
	if not own and GameFarTravel.is_far_town(id) and not GameFarPlaces.raised(id):
		return Rect2i()
	var key := "%d|%d|%d|%d|%s|%s" % [d.seed_value, d.world_gen, d.far_gen, d.town_gen, id, _ground_mark(h) if own else ""]
	if not _spots.has(key):
		if _spots.size() > 24:
			_spots.clear()
		_spots[key] = _find(d, h)
	return _spots[key].get(work, Rect2i())


## Where a chartered town's well stands or would stand; NOWHERE where there is no room.
static func well_spot(d: GameDynasty, h: Dictionary) -> Vector2i:
	var r := spot(d, h, "well")
	return Vector2i(r.position.x + 1, r.end.y - 1) if r.has_area() else GameWorldGen.NOWHERE


## What a settlement's ground turns on: its lots (not what is built on them, so nothing moves as houses go up), its road and its gates.
static func _ground_mark(h: Dictionary) -> String:
	var lots: Array = h["site"]["lots"]
	return "%d|%d|%s|%s|%d|%d" % [lots.size(), int(GameWorks.of(h)["more"]), str(h["site"].get("road", 0)), GameWorks.walls(h), GameWalls.gates(str(h["id"])).size(), int(h["site"]["v"])]


static func _find(d: GameDynasty, h: Dictionary) -> Dictionary:
	searches += 1
	var out := {}
	var own := h.has("site")
	var id := str(h["id"])
	var mid := Vector2i(int(h["site"]["green"][0]), int(h["site"]["green"][1])) if own else Vector2i(int(h["x"]), int(h["z"]))
	var reach := REACH if own else ceili(GameWalls.radius(id)) + PAST_WALL
	var no := _kept(d, h, Rect2i(mid.x - reach, mid.y - reach, 2 * reach + 1, 2 * reach + 1))
	var round_it := GameTownRing.outline(h) if own else {}
	var ground := GamePath.world_ground(d, null, GameWorldGen.MINE_SITE, false)
	var houses: Array = (h["site"]["lots"].map(func(l): return Rect2i(int(l[0]), int(l[1]), int(l[2]), int(l[3]))) if own
			else GameTown.buildings(id).map(func(b): return Rect2i(int(b["x"]), int(b["z"]), int(b["w"]), int(b["h"]))))
	var within := func(t: Vector2i) -> bool: return GameTownRing._within(round_it, t.x, t.y) if own else GameWalls.inside(id, t)
	var free := {}   # tile -> whether something can stand on it, as they are asked for
	for w in GameWorks.works_for(h) + ([] if own else [WELL]):   # (the well last: the others stand where they always did)
		if not w.has("lot"):
			continue
		var size := Vector2i(int(w["lot"][0]), int(w["lot"][1]))
		var best := Rect2i()
		var least := INF   # what it costs: how far, more where it would be hidden, and far more outside the walls
		for ring in reach + 1:   # outwards, until nothing further off can cost less
			if float(ring) >= least:
				break
			for at in _ring(ring):
				var r := _rect(mid + at, size)
				if no.has(r.position) or no.has(r.end - Vector2i.ONE) or no.has(mid + at):
					continue
				var cost := Vector2(at).length() + float(absi(hash([id, w["id"], at.x, at.y])) % 100) / 100.0
				if cost >= least:
					continue
				var corners := [r.position, r.end - Vector2i.ONE, Vector2i(r.position.x, r.end.y - 1), Vector2i(r.end.x - 1, r.position.y)]
				if not corners.all(within):
					cost += 1000.0
				elif not corners.all(func(t): return within.call(t + Vector2i(0, WALL_SHADE)) and within.call(t + Vector2i(WALL_SHADE, WALL_SHADE))):
					cost += float(SHADE) * SHADE_COST
				if cost < least:
					cost += _shade(r, houses)
				if cost < least and _fits(d, r, no, ground, free, own):
					best = r
					least = cost
		if best.has_area():
			out[str(w["id"])] = best
			_mark(no, best.grow(1))
			houses.append(best)
	return out


## The offsets `n` tiles out, a square's rim.
static func _ring(n: int) -> Array:
	if n == 0:
		return [Vector2i.ZERO]
	var out: Array = []
	for i in range(-n, n):
		out.append_array([Vector2i(i, -n), Vector2i(n, i), Vector2i(-i, n), Vector2i(-n, -i)])
	return out


## How much further off ground counts as for the houses that would hide it (see SHADE).
static func _shade(r: Rect2i, houses: Array) -> float:
	for k in range(1, SHADE + 1):
		var on := Rect2i(r.position + Vector2i(k, k), r.size)
		if houses.any(on.intersects):
			return float(SHADE + 1 - k) * SHADE_COST
	return 0.0


## The tiles over a foot in the middle of its lowest row.
static func _rect(foot: Vector2i, size: Vector2i) -> Rect2i:
	return Rect2i(foot.x - (size.x - 1) / 2, foot.y - size.y + 1, size.x, size.y)


static func _mark(no: Dictionary, r: Rect2i) -> void:
	for z in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			no[Vector2i(x, z)] = true


## What is kept free: see the head of the file.
static func _kept(d: GameDynasty, h: Dictionary, area: Rect2i) -> Dictionary:
	var id := str(h["id"])
	var mid := Vector2i(int(h["x"]), int(h["z"]))
	var no := {}
	if h.has("site"):
		no = GameWorks.taken(h)
		no.merge(GameSettle._reserved(d, area, "lm:%d:%d" % [mid.x, mid.y]))
		_mark(no, Rect2i(mid, Vector2i.ONE).grow(2))
		_mark(no, Rect2i(int(h["site"]["green"][0]), int(h["site"]["green"][1]), 1, 1).grow(2))
		for l in h["site"]["lots"]:   # (built on or not)
			_mark(no, Rect2i(GameSettle.door_of(l), Vector2i.ONE).grow(1))
		var w := GameWorks.well_place(d, h)
		if not GameWorldGen.is_nowhere(w):
			_mark(no, Rect2i(w, Vector2i.ONE).grow(1))
	else:
		_mark(no, Rect2i(mid, Vector2i.ONE).grow(SQUARE))
		for t in GameTownPlan.kept_open(id) + (GameTownPlan.far_mast_tiles(d.seed_value, id).map(func(o): return o + mid) if GameFarTravel.is_far_town(id) else []):
			_mark(no, Rect2i(t, Vector2i.ONE).grow(1))
		var lay := GameTownLife.layout(d, id)
		for t in [lay["fire"]] + lay["stalls"]:
			_mark(no, Rect2i(t, Vector2i.ONE).grow(1))
	for b in ([] if h.has("site") else GameTown.buildings(id)):   # a doorstep, and the way up to it
		_mark(no, Rect2i(b["door"], Vector2i.ONE).grow(1))
	for g in GameWalls.gates(id):   # the way in and out
		var dir: Vector2i = g["dir"]
		var side := Vector2i(1, 0) if dir.x == 0 else Vector2i(0, 1)
		for deep in range(-6, 9):
			for off in range(-3, 4):
				no[(g["centre"] as Vector2i) + dir * deep + side * off] = true
	return no


static func _fits(d: GameDynasty, r: Rect2i, no: Dictionary, ground: Dictionary, free: Dictionary, own: bool) -> bool:
	for z in range(r.end.y - 1, r.position.y - 1, -1):
		for x in range(r.position.x, r.end.x):
			var t := Vector2i(x, z)
			if no.has(t):
				return false
			if not free.has(t):
				free[t] = _free(d, t, ground, own)
			if not free[t]:
				return false
	var y := GameWorldGen.height_at(d.seed_value, r.position.x, r.end.y - 1)
	for z in range(r.position.y, r.end.y):   # level under its front, and nowhere a step of two
		for x in range(r.position.x, r.end.x):
			if absi(GameWorldGen.height_at(d.seed_value, x, z) - y) > (0 if z == r.end.y - 1 else 1):
				return false
	return true


## Open ground of nobody's: neither water nor anything growing, no road, street, wall, waygate or thing built.
static func _free(d: GameDynasty, t: Vector2i, ground: Dictionary, own: bool) -> bool:
	return GamePath.passable(ground, Vector3i(t.x, GamePath.SURFACE, t.y), GamePath.data()["movers"]["walker"]) and GameTownRing._dry(d, t) \
			and not (own and GameWorldGen.in_anchor_ground(t.x, t.y)) and GameWalls.kind_at(t.x, t.y) == "" and not GameTown.street_at(t.x, t.y) \
			and not GameRoads.on_road(d, t.x, t.y) and not GameRoads.home_way(d, t.x, t.y) and not GameRoads.far_way(t.x, t.y) \
			and not GameSettle.waygate_at(d, t.x, t.y) and GameBuild.kind_at(d, t.x, GameBuild.SURFACE, t.y) == ""


## Problems with the `lot` of the works, one line each (GameWorks.validate).
static func errors(works: Array) -> Array:
	var bad: Array = []
	for w in works:
		if not w.has("lot"):
			continue
		var l: Variant = w["lot"]
		if typeof(l) != TYPE_ARRAY or (l as Array).size() != 2 or not (l as Array).all(func(n): return GameLoad.is_num(n) and float(n) == floorf(float(n)) and float(n) >= 1.0 and float(n) <= 4.0):
			bad.append("works.json: work '%s': lot is its width and depth in tiles, 1 to 4 each" % w.get("id", ""))
	return bad
