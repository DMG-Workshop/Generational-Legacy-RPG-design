## Landmarks of the wilds (data/world/wilds.json): ruins, camps, shrines, wells, farms, caves, standing stones, old battlefields, lairs,
## ore outcrops, herb groves, fishing spots, hermits, merchants and wrecks, placed by area as pure functions of the seed (cells of
## `cell` tiles each holding at most one, and `fixed` ones at an offset from a wilds place's anchor). Nothing of the land is touched
## (a landmark stands only on dry, node-free ground clear of towns, dungeons and plots). The heir finds one by coming within
## `see_range` and can use it once until `renew_gens` generations pass: the outcome is drawn on dice keyed on the seed and the
## landmark, never the dynasty's, and loot comes from GameWildsLoot. What is found and used is `GameDynasty.wilds`, saved only once set.
class_name GameWildsSites
extends RefCounted

const OFFSETS_SEARCH := 6

static var _seed := -1
static var _cells: Dictionary = {}     # GameWorldGen.tile_key of the cell -> Array of landmarks; the least recently used let go (settings.cell_keep)
static var _stamp: Dictionary = {}     # the same keys -> when the cell was last asked for
static var _tick := 0
static var _foot: Dictionary = {}      # tile key -> glyph, of the fixed landmarks only (those of a cell are read from the cell)
static var _glyphs: Dictionary = {}    # tile_key of a 16 x 16 block -> {tile key: glyph} of every landmark tile in it, the last GLYPH_KEEP
static var _glyphs_last: Dictionary = {}    # the block asked last, and its key
static var _glyphs_key := 0
static var _glyphs_any := false
const GLYPH_KEEP := 512
static var _fixed: Array = []
static var _fixed_idx: GameSpatial = null   # the fixed landmarks by place, and by id
static var _fixed_ids: Dictionary = {}
static var _fixed_done := false


static func _def(kind: String) -> Dictionary:
	return GameWilds.data()["landmarks"].get(kind, {})


## Lets the glyphs of the blocks go (`_block_glyphs`).
static func _forget_glyphs() -> void:
	_glyphs = {}
	_glyphs_last = {}
	_glyphs_any = false


static func _ensure(d: GameDynasty) -> void:
	GameWorldGen.sync(d)   # (the landmarks lie round the places of the dynasty's own world: a switch lets them go, `_seed` -1)
	if d.seed_value != _seed:
		_seed = d.seed_value
		_cells = {}
		_stamp = {}
		_forget_glyphs()
		_foot = {}
		_fixed = []
		_fixed_idx = null
		_fixed_ids = {}
		_fixed_done = false
	if not _fixed_done:
		_fixed_done = true
		_place_fixed(d)


static func _key(x: int, z: int) -> int:
	return GameWorldGen.tile_key(x, z)


## How many cells of landmarks are kept now (never more than settings.cell_keep once a call returns).
static func cells_kept() -> int:
	return _cells.size()


## Lets every kept cell go (they come back, the same, when asked for).
static func clear_cells() -> void:
	_forget_glyphs()
	_cells = {}
	_stamp = {}


static func make_id(x: int, z: int) -> String:
	return "lm:%d:%d" % [x, z]


## The tile an id names, or GameWorldGen.NOWHERE for a text that is no landmark id (or one whose numbers do not fit a tile).
static func parse_id(id: String) -> Vector2i:
	var p := id.split(":")
	if p.size() != 3 or p[0] != "lm" or not p[1].is_valid_int() or not p[2].is_valid_int() or p[1].length() > 11 or p[2].length() > 11:
		return GameWorldGen.NOWHERE
	var x := int(p[1])
	var z := int(p[2])
	if absi(x) > 0x7FFFFFFF or absi(z) > 0x7FFFFFFF:
		return GameWorldGen.NOWHERE
	var t := Vector2i(x, z)
	return GameWorldGen.NOWHERE if t == GameWorldGen.NOWHERE else t


# ---------------------------------------------------------------- placement

static func _spot_ok(d: GameDynasty, kind: String, x: int, z: int, at_anchor: bool) -> bool:
	var def := _def(kind)
	if not GameWorldGen.in_home(x, z, 4) and not GameFarPlaces.wilds_ground(x, z):   # (the home map, and the ground of the far world's wilds)
		return false
	if GameGates.claims(d, x, z):   # a waygate stands here: nothing else is put under or beside its arch
		return false
	var water_near := false
	if str(def.get("need", "")) == "water":
		for dz in range(-3, 4):
			for dx in range(-3, 4):
				if GameWorldGen.water_at(d.seed_value, x + dx, z + dz):
					water_near = true
		if not water_near:
			return false
	for off in _footprint(kind, x, z):
		var t := GameWorldGen.tile(d, int(off[0]), int(off[1]))
		if str(t["body"]) != "" or not t["node"].is_empty():
			return false
		if GameRoads.home_way(d, int(off[0]), int(off[1])) and not GameWorldGen.grown_at(d, int(off[0]), int(off[1]), str(t["biome"]), false).is_empty():
			return false   # (what was cleared off a road still counts here: the landmarks stand where they did before the roads were cleared,
			#                 and no cottage or camp is newly pitched across the trail)
	var reach := maxf(float(GameWilds.setting("dungeon_clear")), float(GameWilds.setting("town_clear"))) + 4.0   # (and 4 round a plot)
	for a in GameWorldGen.zones_near(float(x), float(z), reach):
		var r := float(a["radius"])
		var dist := Vector2(float(x) - float(a["x"]), float(z) - float(a["z"])).length()
		if r > 0.0:
			var clear := float(GameWilds.setting("dungeon_clear")) if str(a["type"]) == "dungeon" else float(GameWilds.setting("town_clear"))
			if dist < r + clear + 4.0:
				return false
		elif not at_anchor and dist < 4.0:
			return false
	return true


## The tiles a landmark of a kind covers when its center is at (x, z): [[x, z, glyph]].
static func _footprint(kind: String, x: int, z: int) -> Array:
	var def := _def(kind)
	var out: Array = []
	var c: Array = def["center"]
	var rows: Array = def["layout"]
	for j in rows.size():
		for i in (rows[j] as Array).size():
			if str(rows[j][i]) != ".":
				out.append([x + i - int(c[0]), z + j - int(c[1]), str(rows[j][i])])
	return out


static func _register(d: GameDynasty, kind: String, x: int, z: int, area: String) -> Dictionary:
	var biome := GameWorldGen.biome_at(d.seed_value, x, z)
	var lm := {"id": make_id(x, z), "kind": kind, "x": x, "z": z, "area": area, "biome": biome}
	return lm


static func _place_fixed(d: GameDynasty) -> void:
	for id in GameWilds.data()["areas"]:
		var a := GameWorldGen.anchor(str(id))
		if a.is_empty():
			continue
		var place: Dictionary = GameWorld.place(str(id))
		for f in GameWilds.data()["areas"][id].get("fixed", []):
			var kind := str(f["kind"])
			if kind == "lair" and str(place.get("lair", "")) == "":
				continue
			var tx := int(a["x"]) + int(f["at"][0])
			var tz := int(a["z"]) + int(f["at"][1])
			var at_anchor: bool = int(f["at"][0]) == 0 and int(f["at"][1]) == 0
			var found := _ring_spot(d, kind, tx, tz, at_anchor)
			if GameWorldGen.is_nowhere(found) and d.world_gen >= 1 and str(_def(kind).get("need", "")) == "water":
				# on a seeded map the water an offset was written beside lies elsewhere: the bank of the water nearest it in the area
				var wet := _water_nearest(d, Vector2i(int(a["x"]), int(a["z"])), Vector2i(tx, tz), int(GameWilds.data()["areas"][id].get("radius", 0)))
				if not GameWorldGen.is_nowhere(wet):
					found = _ring_spot(d, kind, wet.x, wet.y, false)
			if not GameWorldGen.is_nowhere(found):
				var lm := _register(d, kind, found.x, found.y, str(id))
				_fixed.append(lm)
				for ft in _footprint(kind, found.x, found.y):
					var k := _key(int(ft[0]), int(ft[1]))
					if not _foot.has(k):
						_foot[k] = str(ft[2])


## The first good spot for a fixed landmark in rings round a tile, out to OFFSETS_SEARCH (NOWHERE if none).
static func _ring_spot(d: GameDynasty, kind: String, tx: int, tz: int, at_anchor: bool) -> Vector2i:
	for r in range(0, OFFSETS_SEARCH + 1):
		for dz in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if maxi(absi(dx), absi(dz)) == r and _spot_ok(d, kind, tx + dx, tz + dz, at_anchor and r == 0):
					return Vector2i(tx + dx, tz + dz)
	return GameWorldGen.NOWHERE


## The water tile nearest `to` within `radius` of a place's anchor (NOWHERE if there is none).
static func _water_nearest(d: GameDynasty, anchor: Vector2i, to: Vector2i, radius: int) -> Vector2i:
	var best := GameWorldGen.NOWHERE
	var best_d := INF
	for z in range(anchor.y - radius, anchor.y + radius + 1):
		for x in range(anchor.x - radius, anchor.x + radius + 1):
			if Vector2(x - anchor.x, z - anchor.y).length() > float(radius):
				continue
			var dist := Vector2(x - to.x, z - to.y).length()
			if dist < best_d and GameWorldGen.water_at(d.seed_value, x, z):
				best_d = dist
				best = Vector2i(x, z)
	return best


## The landmarks of one cell of the grid, worked out once.
static func _cell(d: GameDynasty, cx: int, cz: int) -> Array:
	_ensure(d)
	var key := _key(cx, cz)
	_tick += 1
	_stamp[key] = _tick
	if _cells.has(key):
		return _cells[key]
	if _cells.size() >= int(GameWilds.setting("cell_keep")):
		_trim_cells()
	var out: Array = []
	_cells[key] = out
	var cell := int(GameWilds.setting("cell"))
	var margin := int(GameWilds.setting("margin"))
	var u := GameWorldGen._lat(d.seed_value, GameWilds.TAG + 60, cx, cz)
	for attempt in int(GameWilds.setting("tries")):
		var px := cx * cell + margin + int(GameWorldGen._lat(d.seed_value, GameWilds.TAG + 61 + attempt * 3, cx, cz) * float(cell - 2 * margin))
		var pz := cz * cell + margin + int(GameWorldGen._lat(d.seed_value, GameWilds.TAG + 62 + attempt * 3, cx, cz) * float(cell - 2 * margin))
		if not GameWorldGen.in_home(px, pz) and not GameFarPlaces.wilds_ground(px, pz):   # (landmarks are the home map's, and the far world's wilds')
			continue
		var biome := GameWorldGen.biome_at(d.seed_value, px, pz)
		var area := GameWilds.area_of(px, pz, biome)
		var table: Dictionary = GameWilds.data()["areas"][area]["placement"] if area != "" else GameWilds.data()["placement"].get(biome, {})
		if table.is_empty() or u >= float(table["p"]):
			return out
		var kinds: Dictionary = table["kinds"]
		var names: Array = kinds.keys()
		names.sort()
		var total := 0.0
		for k in names:
			total += float(kinds[k])
		var roll := GameWorldGen._lat(d.seed_value, GameWilds.TAG + 63 + attempt * 3, cx, cz) * total
		var kind := str(names.back())
		for k in names:
			roll -= float(kinds[k])
			if roll < 0.0:
				kind = str(k)
				break
		if not _spot_ok(d, kind, px, pz, false):
			continue
		var gap := float(GameWilds.setting("min_gap"))
		var clash := false
		var fixed := _fixed_index()
		for i in fixed.within(float(px) + 0.5, float(pz) + 0.5, gap + 1.0):   # (the fixed landmarks near the spot; the exact test follows)
			var f: Dictionary = fixed.items[i]
			if Vector2(float(px - int(f["x"])), float(pz - int(f["z"]))).length() < gap:
				clash = true
		if clash:
			continue
		out.append(_register(d, kind, px, pz, area))
		return out
	return out


## Lets the oldest quarter of the kept cells go (a cell is a pure function of the seed and its place, so it comes back the same).
static func _trim_cells() -> void:
	var order: Array = []
	for k in _stamp:
		order.append([int(_stamp[k]), k])
	order.sort()
	for i in maxi(1, order.size() / 4):
		_cells.erase(order[i][1])
		_stamp.erase(order[i][1])


static func _cell_of(x: int, z: int) -> Vector2i:
	var cell := int(GameWilds.setting("cell"))
	return Vector2i(floori(float(x) / float(cell)), floori(float(z) / float(cell)))


## The glyph a landmark draws on a tile, or "".
static func glyph_at(d: GameDynasty, x: int, z: int) -> String:
	_ensure(d)
	var key := _key(x >> 4, z >> 4)
	if not _glyphs_any or key != _glyphs_key:
		var got: Variant = _glyphs.get(key)
		if got == null:
			got = _block_glyphs(d, x >> 4, z >> 4)
			if _glyphs.size() >= GLYPH_KEEP:
				_glyphs = {}
			_glyphs[key] = got
		_glyphs_last = got
		_glyphs_key = key
		_glyphs_any = true
	if _glyphs_last.is_empty():
		return ""
	var g := str(_glyphs_last.get(_key(x, z), ""))
	return g if g != GameFarmland.CROP else GameFarmland.look(d, x, z)   # (a crop looks as the season has it)


## The landmark glyphs of a 16 x 16 block of tiles, by tile key: a fixed landmark's first, else those of the cells round the tile, the
## first cell first. Only the cells whose landmark (somewhere inside its cell's `margin`) can reach into the block are worked out.
static func _block_glyphs(d: GameDynasty, bx: int, bz: int) -> Dictionary:
	var out := {}
	var rect := Rect2i(bx << 4, bz << 4, 16, 16)
	if not _foot.is_empty():
		for z in range(rect.position.y, rect.end.y):
			for x in range(rect.position.x, rect.end.x):
				var k := _key(x, z)
				if _foot.has(k):
					out[k] = str(_foot[k])
	out.merge(GameFarmland.glyphs_in(rect))   # (a farm's ground holds no landmark: neither covers the other)
	var cell := int(GameWilds.setting("cell"))
	var margin := int(GameWilds.setting("margin"))
	var over := Rect2i()   # what a landmark covers round its center, whichever kind it is
	for kind in GameWilds.data()["landmarks"]:
		var def: Dictionary = GameWilds.data()["landmarks"][kind]
		var c: Array = def["center"]
		for row in def["layout"]:
			over = over.merge(Rect2i(-int(c[0]), -int(c[1]), maxi(1, (row as Array).size()), maxi(1, (def["layout"] as Array).size())))
	var lo := _cell_of(rect.position.x, rect.position.y)
	var hi := _cell_of(rect.end.x - 1, rect.end.y - 1)
	for cz in range(lo.y - 1, hi.y + 2):   # a landmark spills over its cell's edge by less than a cell (GameWilds.validate)
		for cx in range(lo.x - 1, hi.x + 2):
			var spots := Rect2i(cx * cell + margin, cz * cell + margin, maxi(1, cell - 2 * margin), maxi(1, cell - 2 * margin))
			if not Rect2i(spots.position + over.position, spots.size + over.size).intersects(rect):
				continue
			for lm in _cell(d, cx, cz):
				for f in _footprint(str(lm["kind"]), int(lm["x"]), int(lm["z"])):
					var t := Vector2i(int(f[0]), int(f[1]))
					var k := _key(t.x, t.y)
					if rect.has_point(t) and not out.has(k):
						out[k] = str(f[2])
	out.merge(GameWorldLegends.glyphs_in(d, rect))   # (a legend's lair, last: where its ring touches a landmark, the landmark stands)
	return out


## The fixed landmarks (those of the authored places) in a spatial index, built once they are placed.
static func _fixed_index() -> GameSpatial:
	if _fixed_idx == null or _fixed_idx.size() != _fixed.size():
		_fixed_idx = GameSpatial.new(GameWorldGen.index_cell())
		for lm in _fixed:
			_fixed_idx.add(float(lm["x"]) + 0.5, float(lm["z"]) + 0.5, lm)
	return _fixed_idx


static func _fixed_index_ids() -> Dictionary:
	if _fixed_ids.size() != _fixed.size():
		_fixed_ids = {}
		for i in range(_fixed.size() - 1, -1, -1):   # (the first of an id wins)
			_fixed_ids[str(_fixed[i]["id"])] = _fixed[i]
	return _fixed_ids


## Every landmark whose center is within `r` tiles of a point, nearest first.
static func within(d: GameDynasty, fx: float, fz: float, r: float) -> Array:
	_ensure(d)
	var lo := _cell_of(int(floor(fx - r)), int(floor(fz - r)))
	var hi := _cell_of(int(floor(fx + r)), int(floor(fz + r)))
	var found: Array = []
	for cz in range(lo.y, hi.y + 1):
		for cx in range(lo.x, hi.x + 1):
			for lm in _cell(d, cx, cz):
				found.append(lm)
	var fixed := _fixed_index()
	for i in fixed.within(fx, fz, r + 1.0):   # (the fixed landmarks near the point; the exact test follows)
		found.append(fixed.items[i])
	var out: Array = []
	for lm in found:
		var dist := Vector2(fx - float(lm["x"]) - 0.5, fz - float(lm["z"]) - 0.5).length()
		if dist <= r:
			out.append({"lm": lm, "dist": dist})
	out.sort_custom(func(a, b): return float(a["dist"]) < float(b["dist"]) or (float(a["dist"]) == float(b["dist"]) and str(a["lm"]["id"]) < str(b["lm"]["id"])))
	return out.map(func(e): return e["lm"])


## The landmark an id names, or {}.
static func get_landmark(d: GameDynasty, id: String) -> Dictionary:
	var t := parse_id(id)
	if GameWorldGen.is_nowhere(t) or not GameWorldGen.in_world(t.x, t.y):
		return {}
	_ensure(d)
	var fixed_hit: Variant = _fixed_index_ids().get(id)
	if fixed_hit != null:
		return fixed_hit
	var c := _cell_of(t.x, t.y)
	for lm in _cell(d, c.x, c.y):
		if str(lm["id"]) == id:
			return lm
	return {}


static func legend_of(lm: Dictionary) -> String:
	return str(GameWorld.place(str(lm.get("area", ""))).get("lair", ""))


static func legend_name(lm: Dictionary) -> String:
	var id := legend_of(lm)
	for c in GameData.creatures:
		if str(c["id"]) == id:
			return str(c["name"])
	return GameWilds.text("legend_unknown")


static func name_of(lm: Dictionary) -> String:
	if lm.has("name"):
		return str(lm["name"])   # a stall of the market (GameNightLife) has its own
	return str(_def(str(lm["kind"]))["name"]).format({"legend": legend_name(lm)})


## How a sentence names the landmark mid-line ("{heir} comes upon {called}"): the data's `called` ("a ring of standing stones"), else
## its name with the first letter made small and an article ("an abandoned farm"). One with a name of its own (a market stall) keeps it.
static func called(lm: Dictionary) -> String:
	if lm.has("name"):
		return str(lm["name"])
	var def := _def(str(lm["kind"]))
	if def.has("called"):
		return str(def["called"]).format({"legend": legend_name(lm)})
	var n := name_of(lm)
	return GameText.a_an(n.substr(0, 1).to_lower() + n.substr(1)) if n != "" else n


static func area_name(lm: Dictionary) -> String:
	var a := str(lm.get("area", ""))
	return str(GameWorld.place(a).get("name", GameWilds.text("in_wilds"))) if a != "" else GameWilds.text("in_wilds")


## The nearest dungeon within `dungeon_near` tiles, {} if none.
static func dungeon_near(lm: Dictionary) -> Dictionary:
	var best := {}
	var best_d := float(GameWilds.setting("dungeon_near"))
	for a in GameWorldGen.anchors_near(float(lm["x"]), float(lm["z"]), best_d):
		if str(a["type"]) != "dungeon":
			continue
		var dist := Vector2(float(lm["x"]) - float(a["x"]), float(lm["z"]) - float(a["z"])).length()
		if dist < best_d:
			best_d = dist
			best = a
	return best


## The way a landmark that `opens` leads by, once its guards are gone (it has no fight, or the fight is cleared): the nearest dungeon (`dungeon_near`) whose entrance
## the open world draws (GameDungeonArt), as {place, x, z} with the tile of its door on the open world; {} when the kind does not open, a fight is uncleared or no
## dungeon is near. A pure function of the world, nothing saved.
static func door_of(d: GameDynasty, lm: Dictionary) -> Dictionary:
	if lm.is_empty() or not bool(_def(str(lm["kind"])).get("opens", false)):
		return {}
	if not GameWildsFights.block(lm).is_empty() and not GameWildsFights.cleared(d, str(lm["id"])):
		return {}
	var a := dungeon_near(lm)
	if a.is_empty() or GameDungeonArt.entrance_rect(str(a["id"])).size == Vector2i.ZERO:
		return {}
	var door: Dictionary = GameSpaces.space("world/" + str(a["id"])).get("door", {})
	if door.is_empty():
		return {}
	return {"place": str(a["id"]), "x": int(door["x"]), "z": int(door["z"])}


# ---------------------------------------------------------------- what the family has found and used

static func state(d: GameDynasty) -> Dictionary:
	return d.wilds


static func is_found(d: GameDynasty, id: String) -> bool:
	return id in d.wilds.get("found", [])


## The landmarks the family has found, in the order found (those the data no longer has are left out).
static func found(d: GameDynasty) -> Array:
	var out: Array = []
	for id in d.wilds.get("found", []):
		var lm := get_landmark(d, str(id))
		if not lm.is_empty():
			out.append(lm)
	return out


## Marks every landmark within `see_range` (widened by the heir's sight, GameSight.range_of) of a tile found, or within `r` tiles when
## one is given (a surveyor's chart); returns the ones newly found.
static func discover_near(d: GameDynasty, x: int, z: int, r: float = -1.0) -> Array:
	var fresh: Array = []
	var reach := r if r > 0.0 else GameSight.range_of(d, float(GameWilds.setting("see_range")))
	for lm in within(d, float(x) + 0.5, float(z) + 0.5, reach):
		if is_found(d, str(lm["id"])):
			continue
		var list: Array = d.wilds.get("found", [])
		if list.size() >= int(GameWilds.setting("found_cap")):
			list.remove_at(_farthest(list, x, z))   # a long walk never stops finding: the one furthest from here is forgotten
		list.append(str(lm["id"]))
		d.wilds["found"] = list
		fresh.append(lm)
	return fresh


## The index of the found landmark whose tile is furthest from (x, z) (an id that names no tile counts as furthest).
static func _farthest(list: Array, x: int, z: int) -> int:
	var best := 0
	var best_d := -1.0
	for i in list.size():
		var t := parse_id(str(list[i]))
		var dist := INF if GameWorldGen.is_nowhere(t) else Vector2(float(t.x - x), float(t.y - z)).length()
		if dist > best_d:
			best_d = dist
			best = i
	return best


static func used_info(d: GameDynasty, id: String) -> Dictionary:
	return d.wilds.get("used", {}).get(id, {})


## Whether a landmark can be used now: never used, or used `renew_gens` generations ago.
static func available(d: GameDynasty, id: String) -> bool:
	var u := used_info(d, id)
	return u.is_empty() or d.gen - int(u["gen"]) >= int(GameWilds.setting("renew_gens"))


static func _mark_used(d: GameDynasty, id: String) -> void:
	var used: Dictionary = d.wilds.get("used", {})
	used[id] = {"gen": d.gen, "n": int(used.get(id, {}).get("n", 0)) + 1}
	d.wilds["used"] = used


## The state as it loads: only well-formed ids, whole numbers; {} for anything else.
static func load_state(v: Variant) -> Dictionary:
	var out := {}
	if typeof(v) != TYPE_DICTIONARY:
		return out
	var cap := 4000
	if typeof(v.get("found")) == TYPE_ARRAY:
		var list: Array = []
		for id in v["found"]:
			if typeof(id) == TYPE_STRING and not GameWorldGen.is_nowhere(parse_id(id)) and id not in list and list.size() < cap:
				list.append(id)
		if not list.is_empty():
			out["found"] = list
	if typeof(v.get("used")) == TYPE_DICTIONARY:
		var used := {}
		for id in v["used"]:
			var u: Variant = v["used"][id]
			if typeof(id) == TYPE_STRING and not GameWorldGen.is_nowhere(parse_id(id)) and typeof(u) == TYPE_DICTIONARY and typeof(u.get("gen")) in [TYPE_INT, TYPE_FLOAT] and typeof(u.get("n")) in [TYPE_INT, TYPE_FLOAT] and is_finite(float(u["gen"])) and is_finite(float(u["n"])) and used.size() < cap:
				used[id] = {"gen": int(u["gen"]), "n": maxi(1, int(u["n"]))}
		if not used.is_empty():
			out["used"] = used
	out.merge(GameWildsFights.load_marks(v))   # fought and cleared (GameWildsFights)
	return out


# ---------------------------------------------------------------- using one

## The landmark within reach of a tile the heir stands on, or {}.
static func near(d: GameDynasty, x: int, z: int) -> Dictionary:
	var list := within(d, float(x) + 0.5, float(z) + 0.5, float(GameWilds.setting("use_reach")))
	return {} if list.is_empty() else list[0]


## The line the place line adds beside a landmark.
static func hint(d: GameDynasty, x: int, z: int) -> String:
	var lm := near(d, x, z)
	if lm.is_empty():
		return ""
	var own := GameSettle.hint(d, lm)   # a ruin the house has raised, or could (nothing for any other landmark)
	if own != "":
		return own
	var def := _def(str(lm["kind"]))
	var vals := {"name": name_of(lm), "verb": str(def["verb"]), "done": str(def["done"])}
	return GameWilds.text("hint" if available(d, str(lm["id"])) else "hint_done", vals)


static func _rng(d: GameDynasty, lm: Dictionary, n: int) -> RandomNumberGenerator:
	var r := RandomNumberGenerator.new()
	r.seed = hash([d.seed_value, "wilds_use", str(lm["id"]), n])
	return r


static func _weighted(r: RandomNumberGenerator, rows: Array) -> Dictionary:
	var total := 0.0
	for o in rows:
		total += float(o["w"])
	var roll := r.randf() * total
	for o in rows:
		roll -= float(o["w"])
		if roll < 0.0:
			return o
	return rows.back()


static func _stock(def: Dictionary, area: String) -> Array:
	var stock: Dictionary = def["stock"]
	return stock[area] if stock.has(area) else stock["default"]


## Uses a landmark: {ok, text, open?}. A trader opens its merchant panel (`open` "merchant"), a searched ruin the kingdom's (GameSettle); anything else plays out an outcome once.
static func use(d: GameDynasty, lm: Dictionary) -> Dictionary:
	var id := str(lm["id"])
	var def := _def(str(lm["kind"]))
	var vals := {"heir": d.heir.name, "name": name_of(lm), "legend": legend_name(lm)}
	var own := GameSettle.use(d, lm)   # a ruin the house has raised, or one searched where a town could stand: the kingdom's panel
	if not own.is_empty():
		return own
	if not available(d, id):
		var door := door_of(d, lm)   # an explored cave that opens a way leads on to the dungeon's door
		if not door.is_empty():
			vals["dungeon"] = str(GameWorld.place(str(door["place"])).get("name", ""))
			return {"ok": true, "text": GameWilds.text("door_open", vals), "door": door, "landmark": lm}
		return {"ok": false, "text": str(def["done"])}
	var n := int(used_info(d, id).get("n", 0))
	var r := _rng(d, lm, n)
	if GameWildsFights.use_springs(d, lm):   # searching a guarded place may spring its guards (GameWildsFights); the search waits for the win
		var plan := GameWildsFights.plan(d, lm, "use")
		if not plan.is_empty():
			return {"ok": true, "text": str(plan["text"]), "fight": plan, "landmark": lm}
	if bool(def.get("trade", false)):
		var guard := GameWildsTrade.wary_of(d, lm)   # a trader will not deal while a fight near its wagon is uncleared
		if not guard.is_empty():
			vals["guard"] = name_of(guard).to_lower()
			return {"ok": false, "text": GameWilds.text("wary", vals), "wary": str(guard["id"])}
		return _trade(d, lm, def, vals)
	var rows: Array = def["outcomes"].filter(func(o): return _fits(d, lm, o))
	if rows.is_empty():
		return {"ok": false, "text": GameWilds.text("nothing")}
	var o := _weighted(r, rows)
	var nearest := dungeon_near(lm)
	vals["dungeon"] = str(GameWorld.place(str(nearest["id"])).get("name", "")) if not nearest.is_empty() else GameWilds.text("dungeon_none")
	vals["dungeon_line"] = GameWilds.text("dungeon_line", vals) if not nearest.is_empty() else ""
	if o.has("gold"):
		var base := float(r.randi_range(int(o["gold"][0]), int(o["gold"][1])))
		var amount := int(round(base * GameData.enemy_scale(d.gen)))
		if amount < 0:
			amount = -mini(d.heir.gold, -amount)
		d.heir.gold += amount
		vals["gold"] = absi(amount)
	if o.has("ore") or o.has("material"):
		var mat := ""
		var cnt := 0
		if o.has("ore"):
			var ores: Array = GameWilds.data()["ores"].get(str(lm["biome"]), []).filter(func(x): return int(x["gen"]) <= d.gen)
			mat = str(ores[r.randi() % ores.size()]["id"]) if not ores.is_empty() else "iron"
			cnt = r.randi_range(int(o["ore"][0]), int(o["ore"][1]))
		else:
			mat = str(o["material"]["id"])
			cnt = r.randi_range(int(o["material"]["n"][0]), int(o["material"]["n"][1]))
		GameCraft.add_material(d, mat, cnt)
		vals["n"] = cnt
		vals["material"] = GameMaterials.name_of(mat).to_lower()
	if o.has("hurt"):
		d.heir.hp = maxi(1, d.heir.hp - int(ceil(float(d.heir.max_hp()) * float(o["hurt"]))))
	if bool(o.get("heal", false)):
		d.heir.full_heal()
		d.party.rest(d)
	if o.has("potion"):
		d.heir.potions += int(o["potion"])
	if o.has("xp"):
		d.heir.gain_xp(int(round(float(GameData.bal("train_xp")) * GameData.xp_level_scale(d.heir.level) * float(o["xp"]))))
	if o.has("loot"):
		var item := GameWildsLoot.roll(d, str(lm["area"]), id, str(lm["kind"]), {"boost": float(o["loot"]), "n": n, "biome": str(lm["biome"]), "slots": o.get("slots", {})})
		vals["item"] = GameWildsLoot.give(d, item)["name"] if item != "" else "a few small things"
	_mark_used(d, id)
	var line := str(o["text"]).format(vals).strip_edges()
	var lore := GameGates.lore_from(d, lm, n)   # an old inscription may teach a rune of the gates (a keyed roll, never the dynasty's dice)
	if lore != "":
		line = line + " " + lore
	d._say(line)
	return {"ok": true, "text": line}


static func _fits(d: GameDynasty, lm: Dictionary, o: Dictionary) -> bool:
	if o.has("areas") and str(lm["area"]) not in o["areas"]:
		return false
	if o.has("biomes") and str(lm["biome"]) not in o["biomes"]:
		return false
	if o.has("if"):
		var stirring := false
		var legend := legend_of(lm)
		for c in d.stirring_legends():
			if str(c["id"]) == legend:
				stirring = true
		return stirring == (str(o["if"]) == "legend_stirring")
	return true


## A trader opens its panel (GameWildsTrade: wares, selling and barter, none of which uses the landmark up): {ok, text, open: "merchant", site}.
static func _trade(d: GameDynasty, lm: Dictionary, def: Dictionary, vals: Dictionary) -> Dictionary:
	var line := GameWilds.text("merchant_open", vals)
	return {"ok": true, "text": line, "open": "merchant", "site": str(lm["id"]), "landmark": lm}
