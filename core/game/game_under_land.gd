## The ground of the underworld (roadmap items 41 and 45; data/world/underworld.json). Each of the two depth bands of spaces.json is one
## map of caverns joined by passages, the same for the same dynasty seed: `layout` says where the caverns, the passages and the things that
## stand still ("spots": ways, people, landmarks, veins, the posts of creatures) are, and `block_cells` makes the cells of one block of it
## when somebody comes near, so nothing is made before it is needed and a map of 36,000 tiles opens in a few milliseconds.
##
## How it is certain that every place can be reached: a cavern's edge is a radius for each direction from its middle, so a straight line from
## the middle to any spot inside it stays inside it; every such line and every passage (middle to middle) is kept clear of plants, rocks and
## water; and the passages join all the caverns of a band into one piece.
##
## Cells are kinds by "x,z", as GameInterior's: `uw_<land>` can be walked on, `uw_way` too; `ub_<thing>:<land>` cannot (`ub_rock` the cavern
## wall, `uw_vent` a crack that bursts (GameUnderHeat), `ub_water`, `ub_lava`, `ub_house`, `ub_folk`, `ub_node`, `ub_mark` and the plants and stones of the lands). Pure: no dice of the
## dynasty's are drawn and nothing here is saved.
class_name GameUnderLand
extends RefCounted

const PATH := "res://data/world/underworld.json"
const MORE := ["res://data/world/under_hold.json", "res://data/world/under_below.json"]   # the second hold and the errands of several steps, then the bands under the Deep, laid over the first file
const ROOT := "world/underworld/"
const FLOOR := "uw_"
const SOLID := "ub_"
const SIDES := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
const HOUSES := 9          # how many places round a settled cavern are tried for a building

static var _cache: Dictionary = {}
static var _layouts: Dictionary = {}   # "seed|band" -> layout
static var _way_bands: Dictionary = {}   # way -> the band it stands in
static var _blocks: Dictionary = {}    # "seed|band" -> {Vector2i: cells}


static func data() -> Dictionary:
	if _cache.is_empty():
		_cache = GameData.load_json(PATH)
		for more in MORE:
			_lay_over(_cache, GameData.load_json(more))
	return _cache


## Lays the second file over the first: its entries join those of the first group by group, and one that is there already gains what it says.
static func _lay_over(base: Dictionary, more: Dictionary) -> void:
	for group in more:
		if typeof(more[group]) != TYPE_DICTIONARY:
			continue
		if not base.has(group):
			base[group] = more[group]
			continue
		for id in more[group]:
			if typeof(base[group].get(id)) == TYPE_DICTIONARY and typeof(more[group][id]) == TYPE_DICTIONARY:
				base[group][id].merge(more[group][id], true)
			else:
				base[group][id] = more[group][id]


static func setting(key: String) -> Variant:
	return data()["settings"][key]


static func reset() -> void:
	_cache = {}
	_way_bands = {}
	_layouts = {}
	_blocks = {}


## Lets the cells made so far go (the heir is above ground again). The layouts are small and stay.
static func forget_blocks() -> void:
	_blocks = {}


static func bands() -> Array:
	return data()["bands"].keys()


static func space_of(band: String) -> String:
	return ROOT + band


## The band a space id is of, "" for any other space.
static func band_of(space: String) -> String:
	return space.trim_prefix(ROOT) if space.begins_with(ROOT) else ""


static func land(id: String) -> Dictionary:
	return data()["lands"].get(id, {})


## How large a band is, with the ground added to its south (GameUnderAnnex).
static func size(band: String) -> Vector2i:
	return core_size(band) + Vector2i(0, int(data().get("annex", {}).get(band, {}).get("tall", 0)))


## The band as its templates lay it out.
static func core_size(band: String) -> Vector2i:
	var b: Dictionary = data()["bands"][band]
	return Vector2i(int(b["cols"]) * int(b["cell"]) + 2 * int(b["border"]), int(b["rows"]) * int(b["cell"]) + 2 * int(b["border"]))


## A keyed value from 0 up to 1: the seed, what it is for and its numbers. Never the dynasty's dice.
static func u(keys: Array) -> float:
	return float(absi(hash(keys)) % 1000003) / 1000003.0


static func _pick(rows: Array, at: float) -> String:
	var total := 0.0
	for r in rows:
		total += float(r["weight"])
	var left := at * total
	for r in rows:
		left -= float(r["weight"])
		if left < 0.0:
			return str(r["id"])
	return "" if rows.is_empty() else str(rows.back()["id"])


## The great beast of a creature id: `boss` or one of `bosses`, {} for none.
static func boss(creature: String) -> Dictionary:
	return data()["boss"] if str(data()["boss"]["creature"]) == creature else data().get("bosses", {}).get(creature, {})


## Every great beast down there, by creature.
static func bosses() -> Array:
	return [str(data()["boss"]["creature"])] + data().get("bosses", {}).keys()


## The band a way stands in, "" for none.
static func band_of_way(id: String) -> String:
	if not _way_bands.has(id):
		_way_bands[id] = _find_band_of_way(id)
	return _way_bands[id]


static func _find_band_of_way(id: String) -> String:
	for band in bands():
		if str(data().get("cuts", {}).get(band, {}).get("way", "")) == id:
			return band
		for t in data()["bands"][band]["templates"]:
			for ch in "".join(PackedStringArray(t)):
				if (data()["caverns"][ch] as Dictionary).get("spots", []).any(func(s): return str(s["kind"]) == "way" and str(s["id"]) == id):
					return band
	return ""


## The way out of a band that leads toward another one, "" for none (the bands lie one under the other).
static func way_toward(band: String, to: String) -> String:
	var at := bands().find(band)
	var want := at + signi(bands().find(to) - at)
	for id in data()["ways"]:
		var w: Dictionary = data()["ways"][id]
		if want != at and str(w["to"]) == "band" and str(w["band"]) == str(bands()[want]) and band_of_way(str(id)) == band:
			return str(id)
	return ""


# ---------------------------------------------------------------- the plan

## The plan of a band: {band, size, caverns: [{i, code, land, name, c (Vector2), r, p (its three phases), sea (direction, or null), quiet,
## settled, lair}], passages: [{a, b, pts}], spots: [{kind, id, key, cavern, at (Vector2i)}], by_at: {Vector2i: spot}, houses: [Rect2i], rings: [spots with a
## `ring` of cracks], cuts: [spots put into the rock since (GameUnderCut)]}.
static func layout(seed_value: int, band: String) -> Dictionary:
	var k := "%d|%s" % [seed_value, band]
	if not _layouts.has(k):
		if _layouts.size() > 12:
			_layouts = {}
		_layouts[k] = _make(seed_value, band)
	return _layouts[k]


## `plain`: without the ground added since (GameUnderAnnex, GameUnderCut), as the first houses found it.
static func _make(sv: int, band: String, plain: bool = false) -> Dictionary:
	var bd: Dictionary = data()["bands"][band]
	var cols := int(bd["cols"])
	var rows := int(bd["rows"])
	var cell := float(bd["cell"])
	var border := float(bd["border"])
	var key := [sv, "under", band]
	var templates: Array = bd["templates"]
	var tpl: Array = templates[int(u(key + ["template"]) * templates.size())]
	var flip_x := u(key + ["flip_x"]) < 0.5
	var flip_z := u(key + ["flip_z"]) < 0.5
	var caverns: Array = []
	var used := {}
	var lo := float(setting("radius")[0])
	var hi := float(setting("radius")[1])
	var sway := float(setting("sway"))
	for z in rows:
		for x in cols:
			var code := str(tpl[rows - 1 - z if flip_z else z])[cols - 1 - x if flip_x else x]
			var cd: Dictionary = data()["caverns"][code]
			var i := caverns.size()
			var r := lerpf(lo, hi, u(key + ["r", i]))
			var mid := Vector2(border + (float(x) + 0.5) * cell, border + (float(z) + 0.5) * cell)
			mid += Vector2(u(key + ["sx", i]) - 0.5, u(key + ["sz", i]) - 0.5) * sway
			var name := str(cd.get("name", ""))
			if name == "":
				var names: Array = land(str(cd["land"]))["names"]
				var from := int(u(key + ["name", i]) * names.size())
				for n in names.size():
					name = str(names[(from + n) % names.size()])
					if not used.has(name):
						break
				used[name] = true
			caverns.append({"i": i, "code": code, "land": str(cd["land"]), "name": name, "c": Vector2(Vector2i(mid)) + Vector2(0.5, 0.5), "r": r,
				"p": [u(key + ["p1", i]) * TAU, u(key + ["p2", i]) * TAU, u(key + ["p3", i]) * TAU], "sea": null,
				"quiet": bool(cd.get("quiet", false)), "settled": str(cd.get("settled", "")), "lair": bool(cd.get("lair", false))})
	var passages := _passages(key, bd, caverns, cols)
	for c in caverns:
		if land(str(c["land"])).has("water"):
			c["sea"] = _sea_way(key, c, caverns, passages)
	var core := core_size(band)
	var out := {"band": band, "size": core if plain else size(band), "core": core, "caverns": caverns, "passages": passages, "spots": [], "by_at": {}, "houses": [], "rings": [], "cuts": []}
	for c in caverns:
		_place_spots(key, out, c)
	for p in passages:   # some passages have something waiting halfway
		var a: Dictionary = caverns[int(p["a"])]
		var b: Dictionary = caverns[int(p["b"])]
		if u(key + ["ambush", p["a"], p["b"]]) < 0.4 and not (a["quiet"] or b["quiet"] or a["settled"] != "" or b["settled"] != "" or a["lair"] or b["lair"]):
			_add_spot(out, {"kind": "post", "id": "", "key": "p%d_%d" % [p["a"], p["b"]], "cavern": int(p["a"]), "at": Vector2i(p["pts"][1])})
	for c in caverns:
		if c["settled"] != "":
			_houses(key, out, c)
	if not plain:
		GameUnderAnnex.add(sv, band, out)
		GameUnderCut.add(sv, band, out)
	for s in out["spots"]:
		if str(s["kind"]) == "mark" and (data()["landmarks"][str(s["id"])] as Dictionary).has("ring"):
			s["ring"] = data()["landmarks"][str(s["id"])]["ring"]
			out["rings"].append(s)
		if s.has("cut"):
			out["cuts"].append(s)
	return out


## The passages of a band: neighbours joined into one piece by the lowest keyed weights, and some more besides. A cavern of `joined_only`
## is joined to that one alone.
static func _passages(key: Array, bd: Dictionary, caverns: Array, cols: int) -> Array:
	var edges: Array = []
	var only: Dictionary = bd["joined_only"]
	for i in caverns.size():
		for j in [i + 1 if (i + 1) % cols != 0 else -1, i + cols]:
			if j < 0 or j >= caverns.size():
				continue
			var ca := str(caverns[i]["code"])
			var cb := str(caverns[j]["code"])
			if (only.has(ca) and str(only[ca]) != cb) or (only.has(cb) and str(only[cb]) != ca):
				continue
			edges.append([u(key + ["edge", i, j]), i, j])
	edges.sort_custom(func(a, b): return a[0] < b[0] or (a[0] == b[0] and a[1] * 100 + a[2] < b[1] * 100 + b[2]))
	var group := range(caverns.size())
	var out: Array = []
	for e in edges:
		var ga: int = group[e[1]]
		var gb: int = group[e[2]]
		if ga == gb and u(key + ["more", e[1], e[2]]) >= float(setting("extra_passages")):
			continue
		for n in group.size():
			if group[n] == gb:
				group[n] = ga
		var a: Vector2 = caverns[e[1]]["c"]
		var b: Vector2 = caverns[e[2]]["c"]
		var side := (b - a).normalized().orthogonal()
		out.append({"a": e[1], "b": e[2], "pts": [a, (a + b) * 0.5 + side * (u(key + ["bend", e[1], e[2]]) - 0.5) * 14.0, b]})
	return out


## Which way a shore's water lies: as far as can be from its passages.
static func _sea_way(key: Array, c: Dictionary, caverns: Array, passages: Array) -> float:
	var ways: Array = []
	for p in passages:
		if int(p["a"]) == int(c["i"]) or int(p["b"]) == int(c["i"]):
			ways.append(((p["pts"][1] as Vector2) - (c["c"] as Vector2)).angle())
	var best := 0.0
	var best_gap := -1.0
	for n in 24:
		var at := TAU * float(n) / 24.0
		var gap := PI
		for w in ways:
			gap = minf(gap, absf(angle_difference(at, w)))
		if gap > best_gap + 0.0001:
			best_gap = gap
			best = at
	return best


static func _add_spot(out: Dictionary, spot: Dictionary) -> bool:
	if out["by_at"].has(spot["at"]):
		return false
	out["by_at"][spot["at"]] = spot
	out["spots"].append(spot)
	return true


## A cavern's spots round its middle: what must be there first, then its landmark, its things to gather and its creatures' posts, each on
## a bearing of its own (on a shore, only over the land).
static func _place_spots(key: Array, out: Dictionary, c: Dictionary) -> void:
	var i := int(c["i"])
	var ld := land(str(c["land"]))
	var want: Array = (data()["caverns"][str(c["code"])] as Dictionary).get("spots", []).duplicate()
	var fixed := want.size()
	for m in data().get("landmarks", {}):
		var row: Dictionary = data()["landmarks"][m]
		if str(row["cavern"]) == str(c["code"]) and _first_of(out, c):
			want.append({"kind": "mark", "id": str(m)})
	var nodes := _count(key + ["nodes", i], ld["nodes"])
	for n in nodes:
		want.append({"kind": "node", "id": _pick(ld["finds"], u(key + ["node", i, n])), "key": "n%d_%d" % [i, n]})
	var posts := 0 if c["lair"] else _count(key + ["posts", i], ld["posts"])
	if c["quiet"] or c["settled"] != "":
		posts = 0
	for n in posts:
		want.append({"kind": "post", "id": "", "key": "f%d_%d" % [i, n]})
	var arc := TAU if c["sea"] == null else TAU * 0.6
	var start := u(key + ["turn", i]) * TAU if c["sea"] == null else float(c["sea"]) + PI - arc * 0.5
	var ring: Array = setting("spot_ring")
	var order := range(want.size())
	order.sort_custom(func(a, b): return u(key + ["order", i, a]) < u(key + ["order", i, b]))
	for n in want.size():
		var w: Dictionary = want[order[n]]
		var at := start + arc * (float(n) + 0.25 + 0.5 * u(key + ["at", i, n])) / float(want.size())
		var far := lerpf(float(ring[0]), float(ring[1]), u(key + ["far", i, n]) * 0.4 + (0.6 if n % 2 == 0 else 0.0))
		if str(w["kind"]) in ["way", "folk", "boss"]:
			far = lerpf(float(ring[0]), float(ring[1]), 0.5)
		var p := (c["c"] as Vector2) + Vector2.from_angle(at) * float(c["r"]) * far
		_add_spot(out, {"kind": str(w["kind"]), "id": str(w["id"]), "key": str(w.get("key", w["id"])), "cavern": i, "at": Vector2i(p)})
	if fixed == 0:
		return


## Whether a cavern is the first of its letter in the band (a landmark stands once).
static func _first_of(out: Dictionary, c: Dictionary) -> bool:
	for o in out["caverns"]:
		if str(o["code"]) == str(c["code"]):
			return int(o["i"]) == int(c["i"])
	return true


static func _count(key: Array, span: Array) -> int:
	return int(span[0]) + int(u(key) * float(int(span[1]) - int(span[0]) + 1))


## The buildings of a settled cavern: blocks of stone near its wall, off every cleared way.
static func _houses(key: Array, out: Dictionary, c: Dictionary) -> void:
	var ways := _ways(out, Rect2(c["c"], Vector2.ZERO).grow(26.0))
	for n in HOUSES if c["settled"] == "hold" else 3:
		var at := TAU * (float(n) + 0.5) / float(HOUSES if c["settled"] == "hold" else 3)
		for turn in 6:
			var a := at + float(turn) * 0.11
			var p := (c["c"] as Vector2) + Vector2.from_angle(a) * _edge(c, a) * 0.72
			var big := Vector2i(4, 3) if c["settled"] == "hold" else Vector2i(3, 2)
			var r := Rect2i(Vector2i(p) - big / 2, big)
			var free := true
			for h in out["houses"]:
				free = free and not (h as Rect2i).grow(1).intersects(r)
			for z in range(r.position.y - 1, r.end.y + 1):
				for x in range(r.position.x - 1, r.end.x + 1):
					var q := Vector2(float(x) + 0.5, float(z) + 0.5)
					if not free or _near_way(q, ways, float(setting("passage_clear")), float(setting("spoke_clear"))) or q.distance_to(c["c"]) > _edge(c, (q - (c["c"] as Vector2)).angle()) - 0.5:
						free = false
						break
			if free:
				out["houses"].append(r)
				break


# ---------------------------------------------------------------- the ground of a point

## How far a cavern reaches from its middle on a bearing.
static func _edge(c: Dictionary, a: float) -> float:
	var w: Array = setting("wobble")
	var p: Array = c["p"]
	return float(c["r"]) * (1.0 + float(w[0]) * sin(3.0 * a + float(p[0])) + float(w[1]) * sin(5.0 * a + float(p[1])) + float(w[2]) * sin(9.0 * a + float(p[2])))


static func _seg_dist(p: Vector2, a: Vector2, b: Vector2) -> float:
	return p.distance_to(Geometry2D.get_closest_point_to_segment(p, a, b))


## Whether a point is in one of the passages `wide` ([[a, b]]), whose edges are a little rough.
static func _in_passage(sv: int, p: Vector2, x: int, z: int, wide: Array) -> bool:
	if wide.is_empty():
		return false
	var reach := float(setting("passage_open")) + (_h(sv, 5, x, z) - 0.5) * 0.9
	for s in wide:
		if _seg_dist(p, s[0], s[1]) <= reach:
			return true
	return false


## The cleared lines that come near a rectangle: {wide: [[a, b]] (passages), thin: [[a, b]] (from a cavern's middle to its spots)}.
static func _ways(lay: Dictionary, r: Rect2) -> Dictionary:
	var wide: Array = []
	var thin: Array = []
	for p in lay["passages"]:
		var pts: Array = p["pts"]
		for n in pts.size() - 1:
			if r.grow(4.0).intersects(Rect2(pts[n], Vector2.ZERO).expand(pts[n + 1]).grow(0.1)):
				wide.append([pts[n], pts[n + 1]])
	for s in lay["spots"]:
		if s.has("cut"):
			continue
		var a: Vector2 = lay["caverns"][int(s["cavern"])]["c"]
		var b := Vector2(s["at"]) + Vector2(0.5, 0.5)
		if r.grow(2.0).intersects(Rect2(a, Vector2.ZERO).expand(b).grow(0.1)) and a.distance_to(b) < 24.0:
			thin.append([a, b])
	return {"wide": wide, "thin": thin}


static func _near_way(p: Vector2, ways: Dictionary, wide: float, thin: float) -> bool:
	for s in ways["wide"]:
		if _seg_dist(p, s[0], s[1]) <= wide:
			return true
	for s in ways["thin"]:
		if _seg_dist(p, s[0], s[1]) <= thin:
			return true
	return false


## A smooth keyed value over the ground (0 to 1), for clumps and pools.
static func _field(sv: int, tag: int, x: float, z: float, scale: float) -> float:
	var fx := x / scale
	var fz := z / scale
	var x0 := floori(fx)
	var z0 := floori(fz)
	var tx := smoothstep(0.0, 1.0, fx - float(x0))
	var tz := smoothstep(0.0, 1.0, fz - float(z0))
	var a := lerpf(_h(sv, tag, x0, z0), _h(sv, tag, x0 + 1, z0), tx)
	var b := lerpf(_h(sv, tag, x0, z0 + 1), _h(sv, tag, x0 + 1, z0 + 1), tx)
	return lerpf(a, b, tz)


## A fast keyed value of a tile, 0 up to 1.
static func _h(sv: int, tag: int, x: int, z: int) -> float:
	var h := (sv * 73856093) ^ (tag * 83492791) ^ (x * 19349663) ^ (z * 50331653)
	h = (h ^ (h >> 13)) * 1274126177
	h = (h ^ (h >> 16)) & 0x7fffffff
	return float(h % 100003) / 100003.0


## The cavern a tile belongs to (the one it is nearest to for its reach), as its place in the layout's list.
static func cavern_at(lay: Dictionary, x: int, z: int) -> int:
	var best := 0
	var best_d := INF
	var p := Vector2(float(x) + 0.5, float(z) + 0.5)
	for c in lay["caverns"]:
		if c.has("added") and z < int(lay["core"].y):   # (the old ground is what it was)
			continue
		var dd := p.distance_to(c["c"]) / float(c["r"])
		if dd < best_d:
			best_d = dd
			best = int(c["i"])
	return best


# ---------------------------------------------------------------- the cells

static func block_at(x: int, z: int) -> Vector2i:
	var n := int(setting("block"))
	return Vector2i(floori(float(x) / float(n)), floori(float(z) / float(n)))


## The cells of one block: {"x,z": kind}, nothing for rock no open ground touches. Made once and kept while the heir is below.
static func block_cells(seed_value: int, band: String, b: Vector2i) -> Dictionary:
	var k := "%d|%s" % [seed_value, band]
	if not _blocks.has(k):
		_blocks = {k: {}}
	var kept: Dictionary = _blocks[k]
	if not kept.has(b):
		kept[b] = _make_block(seed_value, layout(seed_value, band), b)
	return kept[b]


static func _make_block(sv: int, lay: Dictionary, b: Vector2i) -> Dictionary:
	var n := int(setting("block"))
	var x0 := b.x * n
	var z0 := b.y * n
	var out := {}
	var sz: Vector2i = lay["size"]
	var core: Vector2i = lay["core"]
	if x0 >= sz.x or z0 >= sz.y or x0 + n <= 0 or z0 + n <= 0:
		return out
	var box := Rect2(Vector2(x0 - 1, z0 - 1), Vector2(n + 2, n + 2))
	var near: Array = []
	for c in lay["caverns"]:
		if not c.has("added") and box.grow(float(c["r"]) * 1.25).has_point(c["c"]):
			near.append(c)
	var ways := _ways(lay, box)
	var more := ways   # the ways the added ground keeps clear: its own passage too
	var join: bool = lay.has("join") and box.end.y >= float(lay["join"]["pts"][0].y) - 4.0
	if join:
		more = {"wide": ways["wide"] + GameUnderAnnex._segs(lay["join"]["pts"]), "thin": ways["thin"]}
	var open := PackedInt32Array()   # the cavern a tile is in (its number and 1), 0 for rock
	open.resize((n + 2) * (n + 2))
	var fresh := PackedByteArray()   # 1 for open ground that was added
	fresh.resize((n + 2) * (n + 2))
	for z in n + 2:
		for x in n + 2:
			var wx := x0 - 1 + x
			var wz := z0 - 1 + z
			if wx < 1 or wz < 1 or wx >= sz.x - 1 or wz >= sz.y - 1:
				continue
			var p := Vector2(float(wx) + 0.5, float(wz) + 0.5)
			var at := 0
			if wz < core.y - 1:
				for c in near:
					var off: Vector2 = p - (c["c"] as Vector2)
					var dist := off.length()
					if dist < float(c["r"]) * 0.76 or (dist < float(c["r"]) * 1.24 and dist <= _edge(c, off.angle())):
						at = int(c["i"]) + 1
						break
				if at == 0 and _in_passage(sv, p, wx, wz, ways["wide"]):
					at = cavern_at(lay, wx, wz) + 1
			if at == 0 and join:
				at = GameUnderAnnex.open_at(sv, lay, wx, wz)
				fresh[z * (n + 2) + x] = 1 if at > 0 else 0
			open[z * (n + 2) + x] = at
	var clear_wide := float(setting("passage_clear"))
	var clear_thin := float(setting("spoke_clear"))
	for z in range(1, n + 1):
		for x in range(1, n + 1):
			var i := z * (n + 2) + x
			var wx := x0 - 1 + x
			var wz := z0 - 1 + z
			if open[i] == 0:
				var beside := 0
				var newer := 0
				for dz in [-1, 0, 1]:
					for dx in [-1, 0, 1]:
						var j: int = i + dz * (n + 2) + dx
						if fresh[j] == 1:
							newer = maxi(newer, open[j])
						else:
							beside = maxi(beside, open[j])
				if beside + newer > 0:
					out[GameInterior.key(wx, wz)] = "ub_rock:" + str(lay["caverns"][(beside if beside > 0 else newer) - 1]["land"])
				continue
			out[GameInterior.key(wx, wz)] = _open_cell(sv, lay, lay["caverns"][open[i] - 1], more if fresh[i] == 1 else ways, wx, wz, clear_wide, clear_thin)
	if not (lay["cuts"] as Array).is_empty():
		GameUnderCut.lay_over(lay, out, x0, z0, n)
	return out


## What an open tile holds: a spot, a building, water or fire, something that grows, or bare ground.
static func _open_cell(sv: int, lay: Dictionary, c: Dictionary, ways: Dictionary, x: int, z: int, wide: float, thin: float) -> String:
	var lid := str(c["land"])
	var at := Vector2i(x, z)
	var spot: Dictionary = lay["by_at"].get(at, {})
	if not spot.is_empty():
		match str(spot["kind"]):
			"way":
				return "uw_way:" + lid
			"folk":
				return "ub_folk:" + lid
			"node":
				return "ub_node:" + lid
			"mark", "thing":
				return "ub_mark:" + lid
		return FLOOR + lid
	for h in lay["houses"]:
		if (h as Rect2i).has_point(at):
			return "ub_house:" + lid
	var ld := land(lid)
	var p := Vector2(float(x) + 0.5, float(z) + 0.5)
	for s in lay["rings"]:   # the cracks round a fire, all the way round it, and nothing else within them
		var away := Vector2(s["at"] - at).length()
		if away <= float(s["ring"][1]):
			return (GameUnderHeat.VENT + ":" + lid) if away >= float(s["ring"][0]) else FLOOR + lid
	var wet := false
	if c["sea"] != null:
		var off: Vector2 = p - (c["c"] as Vector2)
		wet = off.dot(Vector2.from_angle(float(c["sea"]))) > float(c["r"]) * 0.16 + (_field(sv, 7, x, z, 6.0) - 0.5) * 5.0
	var thing := ""
	if wet:
		thing = str(ld["water"])
	elif ld.has("pools") and _field(sv, 11, x, z, 5.0) > float(ld["pools"]["over"]):
		thing = str(ld["pools"]["kind"])
	else:
		var n := 0
		for s in ld["scatter"]:
			n += 1
			if _field(sv, 20 + n, x, z, 4.0) > float(s["clump"]) and _h(sv, 40 + n, x, z) < float(s["rate"]) * 1.8:
				thing = str(s["thing"])
				break
	if thing == "" and ld.has("vents") and _field(sv, 13, x, z, 3.0) > float(ld["vents"]["over"]) and not _near_way(p, ways, wide, thin):
		return GameUnderHeat.VENT + ":" + lid
	if thing == "" or _near_way(p, ways, wide, thin):
		return FLOOR + lid
	return "ub_%s:%s" % [thing, lid]


# ---------------------------------------------------------------- reading a cell

static func walkable(kind: String) -> bool:
	return kind.begins_with(FLOOR)


## What stands on a cell ("rock", "tall_cap", "water", "way" ...), "" for bare ground.
static func thing_of(kind: String) -> String:
	if kind.begins_with(SOLID) or kind.begins_with("uw_way"):
		return kind.substr(3).get_slice(":", 0)
	return ""


## The land a cell is of.
static func land_of(kind: String) -> String:
	return kind.get_slice(":", 1) if kind.contains(":") else kind.trim_prefix(FLOOR)


## The spot of a kind and id in a band, {} for none.
static func spot(seed_value: int, band: String, kind: String, id: String) -> Dictionary:
	for s in layout(seed_value, band)["spots"]:
		if str(s["kind"]) == kind and str(s["id"]) == id:
			return s
	return {}


## The nearest spot of those `kinds` within `reach` tiles of a tile, {} for none.
static func spot_near(seed_value: int, band: String, x: int, z: int, kinds: Array, reach: float) -> Dictionary:
	var best := {}
	var best_d := reach + 0.001
	for s in layout(seed_value, band)["spots"]:
		if str(s["kind"]) in kinds:
			var dd := Vector2(s["at"] - Vector2i(x, z)).length()
			if dd < best_d:
				best_d = dd
				best = s
	return best


# ---------------------------------------------------------------- the data

static func validate() -> Array:
	var bad: Array = []
	var dat := data()
	for k in ["settings", "bands", "caverns", "lands"]:
		if typeof(dat.get(k)) != TYPE_DICTIONARY:
			return ["underworld.json: %s is missing" % k]
	var under: Array = GameSpaces.data()["underworld"]["bands"]
	if dat["bands"].keys() != under:
		bad.append("underworld.json: its bands must be those of spaces.json, in order")
	for id in dat["lands"]:
		var l: Dictionary = dat["lands"][id]
		for k in ["name", "about", "danger", "floor", "glow", "ground", "rock", "names", "scatter", "posts", "foes", "nodes", "finds"]:
			if not l.has(k):
				bad.append("underworld.json: the land %s has no %s" % [id, k])
				return bad
		if float(l["glow"]) > 0.0 and not l.has("glow_color"):
			bad.append("underworld.json: the land %s gives light and has no glow_color" % id)
		if int(l["posts"][1]) > 0 and (l["foes"] as Array).is_empty():
			bad.append("underworld.json: the land %s has posts and no foes" % id)
		if int(l["nodes"][1]) > 0 and (l["finds"] as Array).is_empty():
			bad.append("underworld.json: the land %s has things to gather and no finds" % id)
		for s in l["scatter"]:
			if float(s["rate"]) < 0.0 or float(s["rate"]) > 0.5:
				bad.append("underworld.json: %s of the land %s is too thick or too thin" % [s["thing"], id])
	for band in dat["bands"]:
		var b: Dictionary = dat["bands"][band]
		if float(b["cell"]) * 0.5 + 2.0 < float(dat["settings"]["radius"][1]):
			bad.append("underworld.json: the caverns of %s are too wide for their cells" % band)
		for t in b["templates"]:
			if (t as Array).size() != int(b["rows"]):
				bad.append("underworld.json: a template of %s has not %d rows" % [band, int(b["rows"])])
			for r in t:
				if str(r).length() != int(b["cols"]):
					bad.append("underworld.json: a row of a template of %s has not %d caverns" % [band, int(b["cols"])])
				for ch in str(r):
					if not dat["caverns"].has(ch):
						bad.append("underworld.json: %s names the unknown cavern %s" % [band, ch])
					elif not dat["lands"].has(str(dat["caverns"][ch]["land"])):
						bad.append("underworld.json: the cavern %s is of an unknown land" % ch)
	return bad
