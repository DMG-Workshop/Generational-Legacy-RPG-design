## Mines, caves and what lies buried (data/mining/mining.json: `mines`, `minerals`, `caves`, `mouths`, `vaults`, `finds`,
## `uniques`, `look`, `delve_text`; checked by tools/check_data.gd). GameMine is the ground (rock, ore veins, strain, hazards);
## this is the family working it from the open world:
## - MAKING A MINE: the open world's Dig opens a mine where the heir stands (`why_not_open`, `open_mine`): on the family's claim, or
##   off a town's ground in the hills or near an ore outcrop, for timber and gold. Its entrance (a shaft head, or an adit in the hills)
##   is drawn on the open world and Use or Dig on it goes down.
## - THE MINE AS A SPACE: in the mine the sandbox's `space` is `mine/<x>,<z>/<depth>` and its `interior` the cells of that depth
##   round the entrance (world coordinates, `lease_radius` either way): dug tunnels and opened caves to walk, rock to cut, and a
##   vein's colour on a tunnel wall beside the open ground (prospecting). Dig cuts the cell ahead (GameMine.dig: effort, strain,
##   stages, hazards, props); Down where no hole is cuts a shaft and a ladder goes down it; ore rides the cart and is hauled into
##   the stores on the way out.
## - MINERALS: coal seams and gem geodes on a grid of their own (`mineral_at`), so the ore veins and the world's outcrops are as they were.
## - CAVES: caverns are a pure function of the seed (`cave_pocket`), broken into by digging beside them, with stalagmites, a pool and
##   creatures of their depth that fight when the heir comes close. Some open to the surface as cave mouths in the hills
##   (`mouth_in_cell`), found by walking near them (recorded) and entered by Use.
## - TREASURE: a cut cell may hold a find (`finds`: amber, fossils, a cache, a relic with a deep unique), and vaults of the old Ages
##   (`vault_pocket`) hold a chest; each once.
## Every roll is a keyed hash of the seed and the cell, never the dynasty's dice (the fights with cave creatures draw them as any
## open-world fight does). The autopilot never calls any of it. Saved inside GameDynasty.mine[site]: `mines`, `mouths`, `opened`,
## `finds`, `cart` (cleaned by `clean_site`, called from GameMine.load_state).
class_name GameDelve
extends RefCounted

const SPACE := "mine/"
const OPEN_KINDS := ["mine_floor", "cave_floor", "vault_floor", "ladder_up", "ladder_down", "ladder", "mine_exit"]
const FLOOR_KINDS := ["cave_floor", "vault_floor"]
const SOLID_NATURAL := ["stalagmite", "pool", "chest"]
const SIDES := [Vector3i(1, 0, 0), Vector3i(-1, 0, 0), Vector3i(0, 0, 1), Vector3i(0, 0, -1), Vector3i(0, 1, 0), Vector3i(0, -1, 0)]

static var _glyphs: Dictionary = {}
static var _mouths: Dictionary = {}    # "seed|cx,cz" -> {} or {x, z}
static var _pockets: Dictionary = {}   # "seed|id" -> pocket


static func data() -> Dictionary:
	return GameMine.data()


static func cfg(block: String) -> Dictionary:
	return data()[block]


static func site() -> String:
	return GameWorldGen.MINE_SITE


static func text(key: String, vals: Dictionary = {}) -> String:
	return GameText.fill(str(data()["delve_text"][key]), vals)


## Lets the cave mouths worked out so far go (a far dungeon came or went: GameFarPlaces); they come back, the same.
static func forget_mouths() -> void:
	_mouths = {}


static func reset() -> void:
	_glyphs = {}
	_mouths = {}
	_pockets = {}


# ---------------------------------------------------------------- keyed numbers

static func _u(d: GameDynasty, tag: String, a: int, b: int, c: int) -> float:
	return float(absi(hash([d.seed_value, "delve", tag, a, b, c])) % 1000003) / 1000003.0


static func _span(d: GameDynasty, tag: String, a: int, b: int, c: int, range: Array) -> int:
	var lo := int(range[0])
	var hi := int(range[1])
	return lo + mini(hi - lo, int(_u(d, tag, a, b, c) * float(hi - lo + 1)))


static func _fdiv(a: int, b: int) -> int:
	return int(floor(float(a) / float(b)))


static func _key(x: int, z: int) -> String:
	return "%d,%d" % [x, z]


# ---------------------------------------------------------------- the saved state

static func _st(d: GameDynasty) -> Dictionary:
	return d.mine.get(site(), {})


static func _st_w(d: GameDynasty) -> Dictionary:
	if not d.mine.has(site()):
		d.mine[site()] = {}
	return d.mine[site()]


static func _list(d: GameDynasty, key: String) -> Array:
	return _st(d).get(key, [])


static func _add_to(d: GameDynasty, key: String, v: Variant) -> void:
	var st := _st_w(d)
	var l: Array = st.get(key, [])
	if v not in l:
		l.append(v)
	st[key] = l


static func mines(d: GameDynasty) -> Array:
	return _list(d, "mines")


static func found(d: GameDynasty, key: String) -> bool:
	return key in _list(d, "finds")


static func is_opened(d: GameDynasty, id: String) -> bool:
	return id in _list(d, "opened")


static func cart(d: GameDynasty) -> Dictionary:
	return _st(d).get("cart", {})


static func cart_total(d: GameDynasty) -> int:
	var n := 0
	for m in cart(d):
		n += int(cart(d)[m])
	return n


static func _cart_add(d: GameDynasty, material: String, n: int) -> void:
	if n <= 0:
		return
	var st := _st_w(d)
	var c: Dictionary = st.get("cart", {})
	c[material] = int(c.get(material, 0)) + n
	st["cart"] = c


## The delving keys of a site's saved state, checked: lists of the right shapes only, the cart's known materials in whole positive
## numbers. Anything else is dropped (old saves have none of it and load as before).
static func clean_site(src: Dictionary) -> Dictionary:
	var out := {}
	var col := RegEx.new()
	col.compile("^-?\\d+,-?\\d+$")
	var ms: Array = []
	if typeof(src.get("mines")) == TYPE_ARRAY:
		for m in src["mines"]:
			if typeof(m) != TYPE_DICTIONARY or typeof(m.get("x")) not in [TYPE_INT, TYPE_FLOAT] or typeof(m.get("z")) not in [TYPE_INT, TYPE_FLOAT]:
				continue
			var x := int(m["x"])
			var z := int(m["z"])
			if not GameWorldGen.in_world(x, z) or ms.any(func(o): return int(o["x"]) == x and int(o["z"]) == z):
				continue
			var kind := str(m.get("kind", "shaft"))
			ms.append({"x": x, "z": z, "kind": kind if kind in ["shaft", "adit"] else "shaft", "gen": int(m.get("gen", 1)) if typeof(m.get("gen")) in [TYPE_INT, TYPE_FLOAT] else 1})
	if not ms.is_empty():
		out["mines"] = ms.slice(0, int(cfg("mines")["max_mines"]))
	for key in ["mouths", "opened", "finds"]:
		var l: Array = []
		if typeof(src.get(key)) == TYPE_ARRAY:
			for v in src[key]:
				if typeof(v) != TYPE_STRING or v in l:
					continue
				if key == "mouths" and col.search(str(v)) == null:
					continue
				if key == "opened" and not (str(v).begins_with("c:") or str(v).begins_with("v:") or str(v).begins_with("m:")):
					continue
				l.append(str(v))
		if not l.is_empty():
			out[key] = l
	if typeof(src.get("cart")) == TYPE_DICTIONARY:
		var c := {}
		for m in src["cart"]:
			var n: Variant = src["cart"][m]
			if GameMaterials.has(str(m)) and typeof(n) in [TYPE_INT, TYPE_FLOAT] and int(n) > 0:
				c[str(m)] = int(n)
		if not c.is_empty():
			out["cart"] = c
	return out


# ---------------------------------------------------------------- minerals (coal and gems)

static func mineral_vein(d: GameDynasty, bx: int, by: int, bz: int) -> Dictionary:
	var m := cfg("minerals")
	var block := int(m["block"])
	var cy := float(by * block) + float(block) * 0.5
	var cands: Array = []
	var total := 0.0
	for o in m["rows"]:
		if cy >= float(o["from"]) and cy <= float(o["to"]):
			cands.append(o)
			total += float(o["weight"])
	if cands.is_empty():
		return {}
	var roll := _u(d, "mineral", bx, by, bz) * total
	var pick: Dictionary = cands.back()
	for o in cands:
		roll -= float(o["weight"])
		if roll < 0.0:
			pick = o
			break
	if _u(d, "mineral_here", bx, by, bz) >= float(pick["chance"]):
		return {}
	var c := Vector3(float(bx * block) + float(block) * (0.25 + 0.5 * _u(d, "mx", bx, by, bz)),
		float(by * block) + float(block) * (0.25 + 0.5 * _u(d, "my", bx, by, bz)),
		float(bz * block) + float(block) * (0.25 + 0.5 * _u(d, "mz", bx, by, bz)))
	return {"row": pick, "centre": c, "radius": float(pick["radius"])}


## The mineral in a cell ("" for none): a seam or geode of `minerals`, inside its own depth band.
static func mineral_at(d: GameDynasty, x: int, y: int, z: int) -> String:
	if y < 0 or y > int(GameMine.setting("max_depth")):
		return ""
	var block := int(cfg("minerals")["block"])
	var bx := _fdiv(x, block)
	var by := _fdiv(y, block)
	var bz := _fdiv(z, block)
	var here := Vector3(float(x) + 0.5, float(y) + 0.5, float(z) + 0.5)
	for dx in range(-1, 2):
		for dy in range(-1, 2):
			for dz in range(-1, 2):
				var v := mineral_vein(d, bx + dx, by + dy, bz + dz)
				if v.is_empty():
					continue
				var row: Dictionary = v["row"]
				if here.distance_to(v["centre"]) <= float(v["radius"]) and y >= int(row["from"]) and y <= int(row["to"]):
					return str(row["material"])
	return ""


static func mineral_row(material: String) -> Dictionary:
	for o in cfg("minerals")["rows"]:
		if str(o["material"]) == material:
			return o
	return {}


## What shows on a wall cell: its ore, else its mineral, else "".
static func vein_of(d: GameDynasty, x: int, y: int, z: int) -> String:
	var ore := GameMine.ore_here(d, site(), x, y, z)
	return ore if ore != "" else mineral_at(d, x, y, z)


# ---------------------------------------------------------------- caves, mouths and vaults (pure of the seed)

## A chain of overlapping round holes in a box: [Vector3(cx, cz, r)], each within the box.
static func _circles(d: GameDynasty, tag: String, a: int, b: int, c: int, n_range: Array, r_range: Array, step: float, lo: Vector2, hi: Vector2, first: Vector2) -> Array:
	var out: Array = []
	var n := _span(d, tag + "n", a, b, c, n_range)
	var at := first
	for i in n:
		var r := float(r_range[0]) + (float(r_range[1]) - float(r_range[0])) * _u(d, tag + "r%d" % i, a, b, c)
		if i > 0:
			var prev: Vector3 = out.back()
			var ang := TAU * _u(d, tag + "a%d" % i, a, b, c)
			at = Vector2(prev.x, prev.y) + Vector2(cos(ang), sin(ang)) * prev.z * step
		at = Vector2(clampf(at.x, lo.x + r, hi.x - r), clampf(at.y, lo.y + r, hi.y - r))
		out.append(Vector3(at.x, at.y, r))
	return out


static func _fill(d: GameDynasty, id: String, circles: Array, floor_kind: String) -> Dictionary:
	var cells := {}
	for c in circles:
		for x in range(int(floor(c.x - c.z)), int(ceil(c.x + c.z)) + 1):
			for z in range(int(floor(c.y - c.z)), int(ceil(c.y + c.z)) + 1):
				if Vector2(float(x) + 0.5, float(z) + 0.5).distance_to(Vector2(c.x, c.y)) <= c.z:
					cells[_key(x, z)] = floor_kind
	return cells


static func _dress(d: GameDynasty, id: String, cells: Dictionary, circles: Array, cv: Dictionary, keep: Vector2i) -> void:
	if not circles.is_empty() and _u(d, id + "pool", 0, 0, 0) < float(cv.get("pool_chance", 0.0)):
		var last: Vector3 = circles.back()
		for k in cells.keys():
			var p := GameInterior._parse(k)
			if Vector2(float(p.x) + 0.5, float(p.y) + 0.5).distance_to(Vector2(last.x, last.y)) <= float(cv["pool_radius"]) and p != keep:
				cells[k] = "pool"
	for k in cells.keys():
		if str(cells[k]) != "cave_floor":
			continue
		var p := GameInterior._parse(k)
		if p == keep:
			continue
		var inner := true
		for a in GameInterior.AROUND:
			if str(cells.get(_key(p.x + a.x, p.y + a.y), "")) != "cave_floor":
				inner = false
		if inner and _u(d, id + "mite", p.x, 0, p.y) < float(cv["stalagmite"]):
			cells[k] = "stalagmite"


## A style from `{id: {weight, ...}}` or `{id: weight}`, by a keyed hash of the seed and the place.
static func _style(d: GameDynasty, table: Dictionary, tag: String, a: int, b: int, c: int) -> String:
	var total := 0.0
	for k in table:
		total += float(table[k]["weight"]) if typeof(table[k]) == TYPE_DICTIONARY else float(table[k])
	var roll := _u(d, tag + "_style", a, b, c) * total
	for k in table:
		roll -= float(table[k]["weight"]) if typeof(table[k]) == TYPE_DICTIONARY else float(table[k])
		if roll < 0.0:
			return str(k)
	return str(table.keys().back())


## The holes of a styled cave: as `_circles`, with the style's counts, radii and step (`alternate`: every other hole small; `turn`: each
## hole goes on from the last at most this share of a turn off the way it went, a winding run).
static func _styled_circles(d: GameDynasty, tag: String, a: int, b: int, c: int, st: Dictionary, lo: Vector2, hi: Vector2, first: Vector2) -> Array:
	var out: Array = []
	var n := _span(d, tag + "sn", a, b, c, st["circles"])
	var r0 := float(st["radius"][0])
	var r1 := float(st["radius"][1])
	var at := first
	var ang := TAU * _u(d, tag + "sa", a, b, c)
	for i in n:
		var u := _u(d, tag + "sr%d" % i, a, b, c)
		if bool(st.get("alternate", false)):
			u = u * 0.35 if i % 2 == 1 else 0.6 + 0.4 * u
		var r := r0 + (r1 - r0) * u
		if i > 0:
			var prev: Vector3 = out.back()
			if st.has("turn"):   # a winding run: each hole turns a little from the way the last went
				ang += (_u(d, tag + "sa%d" % i, a, b, c) - 0.5) * 2.0 * float(st["turn"]) * TAU
			else:
				ang = TAU * _u(d, tag + "sa%d" % i, a, b, c)
			at = Vector2(prev.x, prev.y) + Vector2(cos(ang), sin(ang)) * (prev.z + r) * 0.5 * float(st["step"])
		at = Vector2(clampf(at.x, lo.x + r, hi.x - r), clampf(at.y, lo.y + r, hi.y - r))
		out.append(Vector3(at.x, at.y, r))
	return out


## Fills in the floor of a cave cut off from `start` (or the floor nearest it), and the stalagmites and pool that only touched that floor:
## the cave is one piece to walk.
static func _keep_joined(cells: Dictionary, start: Vector2i) -> void:
	var s := start
	if str(cells.get(_key(s.x, s.y), "")) != "cave_floor":
		var best := 1e9
		for k in cells:
			var p := GameInterior._parse(k)
			if str(cells[k]) == "cave_floor" and Vector2(p - start).length() < best:
				best = Vector2(p - start).length()
				s = p
	var seen := {_key(s.x, s.y): true}
	var stack: Array = [s]
	while not stack.is_empty():
		var c: Vector2i = stack.pop_back()
		for dir in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var n: Vector2i = c + dir
			var nk := _key(n.x, n.y)
			if not seen.has(nk) and str(cells.get(nk, "")) == "cave_floor":
				seen[nk] = true
				stack.append(n)
	for k in cells.keys():
		if seen.has(k):
			continue
		if str(cells[k]) == "cave_floor":
			cells.erase(k)
			continue
		var p := GameInterior._parse(k)
		var near := false
		for a in GameInterior.AROUND:
			near = near or seen.has(_key(p.x + a.x, p.y + a.y))
		if not near:
			cells.erase(k)


## The cave a box of the ground holds: {id, kind "cave", y, cells {"x,z": cave_floor | stalagmite | pool}, circles}, or {}.
static func cave_pocket(d: GameDynasty, bx: int, by: int, bz: int) -> Dictionary:
	var id := "c:%d,%d,%d" % [bx, by, bz]
	var ck := "%d|%s" % [d.seed_value, id]
	if _pockets.has(ck):
		return _pockets[ck]
	var cv := cfg("caves")
	var block := int(cv["block"])
	var layer := int(cv["layer"])
	var y := by * layer + mini(layer - 1, int(_u(d, "cave_y", bx, by, bz) * float(layer)))
	var chance := 0.0
	for b in cv["bands"]:
		if y >= int(b["from"]) and y <= int(b["to"]):
			chance = float(b["chance"])
	var out := {}
	if y >= 0 and y <= int(GameMine.setting("max_depth")) and _u(d, "cave", bx, by, bz) < chance:
		var lo := Vector2(bx * block + 1, bz * block + 1)
		var hi := Vector2((bx + 1) * block - 1, (bz + 1) * block - 1)
		var first := lo + (hi - lo) * Vector2(0.3 + 0.4 * _u(d, "cave_x", bx, by, bz), 0.3 + 0.4 * _u(d, "cave_z", bx, by, bz))
		var circles: Array = []
		var style := ""
		if d.delve_gen >= 1:   # a world laid out by its seed (GameDungeonPlan): one of the styles
			style = _style(d, cv["styles"], "cave", bx, by, bz)
			circles = _styled_circles(d, "cave", bx, by, bz, cv["styles"][style], lo, hi, first)
		else:
			circles = _circles(d, "cave", bx, by, bz, cv["circles"], cv["radius"], float(cv["step"]), lo, hi, first)
		var cells := _fill(d, id, circles, "cave_floor")
		_dress(d, id, cells, circles, cv, Vector2i(-99999, -99999))
		if d.delve_gen >= 1:
			_keep_joined(cells, Vector2i(int(floor(circles[0].x)), int(floor(circles[0].y))))
		out = {"id": id, "kind": "cave", "y": y, "cells": cells, "circles": circles}
		if style != "":
			out["style"] = style
	_pockets[ck] = out
	return out


## The cave mouth a square of the world holds: {x, z} on dry hill ground, or {}. Pure and cached per seed.
static func mouth_in_cell(d: GameDynasty, cx: int, cz: int) -> Dictionary:
	var ck := "%d|%d,%d" % [d.seed_value, cx, cz]
	if _mouths.has(ck):
		return _mouths[ck]
	var mc := cfg("mouths")
	var n := int(mc["cell"])
	var margin := int(mc["margin"])
	var out := {}
	if _u(d, "mouth", cx, 0, cz) < float(mc["chance"]):
		var x := cx * n + margin + int(_u(d, "mouth_x", cx, 0, cz) * float(n - 2 * margin))
		var z := cz * n + margin + int(_u(d, "mouth_z", cx, 0, cz) * float(n - 2 * margin))
		if GameWorldGen.in_world(x, z):
			var t := GameWorldGen.tile(d, x, z)
			if not bool(t["water"]) and str(t.get("body", "")) == "" and (t["node"] as Dictionary).is_empty() and str(t["biome"]) in mc["biomes"] \
					and not GameWorldGen.in_anchor_ground(x, z) and not GameSandbox.in_town(x, z) and GameWildsSites.glyph_at(d, x, z) == "" \
					and not GameRoads.on_road(d, x, z) and GameRoads.post_at(d, x, z).is_empty():
				out = {"x": x, "z": z}
	if out.is_empty():
		out = GameFarPlaces.dungeon_mouth_in(cx * n, cz * n, n)   # the mouth of a dungeon of the far world, at its middle (nothing at home)
	_mouths[ck] = out
	return out


## The cave mouth on a tile, or {}.
static func mouth_at(d: GameDynasty, x: int, z: int) -> Dictionary:
	var n := int(cfg("mouths")["cell"])
	var m := mouth_in_cell(d, _fdiv(x, n), _fdiv(z, n))
	return m if not m.is_empty() and int(m["x"]) == x and int(m["z"]) == z else {}


## The cave mouths within `r` tiles of a point.
static func mouths_near(d: GameDynasty, x: int, z: int, r: float) -> Array:
	var n := int(cfg("mouths")["cell"])
	var out: Array = []
	for cx in range(_fdiv(x - int(ceil(r)), n), _fdiv(x + int(ceil(r)), n) + 1):
		for cz in range(_fdiv(z - int(ceil(r)), n), _fdiv(z + int(ceil(r)), n) + 1):
			var m := mouth_in_cell(d, cx, cz)
			if not m.is_empty() and Vector2(int(m["x"]) - x, int(m["z"]) - z).length() <= r:
				out.append(m)
	return out


## The cave behind a mouth, at the first depth under it: {id "m:x,z", kind "mouth", y 0, cells, circles}. The mouth's own column is
## always floor (it is the way in and out).
static func mouth_pocket(d: GameDynasty, mx: int, mz: int) -> Dictionary:
	var id := "m:%d,%d" % [mx, mz]
	var ck := "%d|%s" % [d.seed_value, id]
	if _pockets.has(ck):
		return _pockets[ck]
	var mc := cfg("mouths")
	var reach := float(mc["radius"][1]) * (1.0 + float(cfg("caves")["step"])) * float(mc["circles"][1]) + 1.0
	var style := ""
	if d.delve_gen >= 1:   # a world laid out by its seed: one of the styles, within the half cell natural_at looks in
		style = _style(d, mc["styles"], "mouth", mx, 0, mz)
		var sr: Dictionary = mc["styles"][style]
		reach = minf(float(sr["radius"][1]) * (1.0 + float(sr["step"])) * float(sr["circles"][1]) + 1.0, float(mc["cell"]) * 0.5 - 2.0)
	var lo := Vector2(mx - reach, mz - reach)
	var hi := Vector2(mx + reach + 1, mz + reach + 1)
	var circles: Array = []
	if style != "":
		circles = _styled_circles(d, "mouth", mx, 0, mz, mc["styles"][style], lo, hi, Vector2(float(mx) + 0.5, float(mz) + 0.5))
	else:
		circles = _circles(d, "mouth", mx, 0, mz, mc["circles"], mc["radius"], float(cfg("caves")["step"]), lo, hi, Vector2(float(mx) + 0.5, float(mz) + 0.5))
	var cells := _fill(d, id, circles, "cave_floor")
	cells[_key(mx, mz)] = "cave_floor"
	_dress(d, id, cells, circles, cfg("caves"), Vector2i(mx, mz))
	if style != "":
		_keep_joined(cells, Vector2i(mx, mz))
	var out := {"id": id, "kind": "mouth", "y": 0, "cells": cells, "circles": circles, "door": Vector2i(mx, mz)}
	if style != "":
		out["style"] = style
	_pockets[ck] = out
	return out


## The vault a box of the deep ground holds: {id, kind "vault", y, cells (vault_floor, chest), chest, age}, or {}.
static func vault_pocket(d: GameDynasty, bx: int, by: int, bz: int) -> Dictionary:
	var id := "v:%d,%d,%d" % [bx, by, bz]
	var ck := "%d|%s" % [d.seed_value, id]
	if _pockets.has(ck):
		return _pockets[ck]
	var vc := cfg("vaults")
	var block := int(vc["block"])
	var layer := int(vc["layer"])
	var y := by * layer + mini(layer - 1, int(_u(d, "vault_y", bx, by, bz) * float(layer)))
	var out := {}
	if y >= int(vc["from"]) and y <= int(GameMine.setting("max_depth")) and _u(d, "vault", bx, by, bz) < float(vc["chance"]):
		var w := _span(d, "vault_w", bx, by, bz, vc["w"])
		var h := _span(d, "vault_h", bx, by, bz, vc["h"])
		var x0 := bx * block + 2 + int(_u(d, "vault_x", bx, by, bz) * float(block - w - 4))
		var z0 := bz * block + 2 + int(_u(d, "vault_z", bx, by, bz) * float(block - h - 4))
		var cells := {}
		var chest := Vector2i(x0 + w / 2, z0 + h / 2)
		var shape := "hall"
		if d.delve_gen >= 1:   # a world laid out by its seed: a hall, a pillared hall or a cross
			shape = _style(d, vc["shapes"], "vault", bx, by, bz)
		for dx in w:
			for dz in h:
				var c := Vector2i(x0 + dx, z0 + dz)
				if shape == "pillars" and dx % 3 == 1 and dz % 3 == 1 and absi(c.x - chest.x) + absi(c.y - chest.y) > 1:
					continue
				if shape == "cross" and absi(c.x - chest.x) > maxi(1, w / 4) and absi(c.y - chest.y) > maxi(1, h / 4):
					continue
				cells[_key(c.x, c.y)] = "vault_floor"
		cells[_key(chest.x, chest.y)] = "chest"
		out = {"id": id, "kind": "vault", "y": y, "cells": cells, "chest": chest}
		if d.delve_gen >= 1:
			out["shape"] = shape
	_pockets[ck] = out
	return out


## A pocket by its id ("c:..", "v:..", "m:.."), or {}.
static func pocket(d: GameDynasty, id: String) -> Dictionary:
	var parts := id.substr(2).split(",")
	if id.begins_with("c:") and parts.size() == 3:
		return cave_pocket(d, int(parts[0]), int(parts[1]), int(parts[2]))
	if id.begins_with("v:") and parts.size() == 3:
		return vault_pocket(d, int(parts[0]), int(parts[1]), int(parts[2]))
	if id.begins_with("m:") and parts.size() == 2:
		return mouth_pocket(d, int(parts[0]), int(parts[1]))
	return {}


## The natural opening a cell belongs to: {id, kind (the cell's: cave_floor, stalagmite, pool, vault_floor, chest)}, or {}. A vault
## comes before a cave, a mouth's cave only at the first depth.
static func natural_at(d: GameDynasty, x: int, y: int, z: int) -> Dictionary:
	if y < 0 or y > int(GameMine.setting("max_depth")):
		return {}
	var vc := cfg("vaults")
	var vb := int(vc["block"])
	var v := vault_pocket(d, _fdiv(x, vb), _fdiv(y, int(vc["layer"])), _fdiv(z, vb))
	if not v.is_empty() and int(v["y"]) == y and v["cells"].has(_key(x, z)):
		return {"id": str(v["id"]), "kind": str(v["cells"][_key(x, z)])}
	if y == 0:
		var mr := float(cfg("mouths")["cell"]) * 0.5
		for m in mouths_near(d, x, z, mr):
			var mp := mouth_pocket(d, int(m["x"]), int(m["z"]))
			if mp["cells"].has(_key(x, z)):
				return {"id": str(mp["id"]), "kind": str(mp["cells"][_key(x, z)])}
	var cv := cfg("caves")
	var cb := int(cv["block"])
	var c := cave_pocket(d, _fdiv(x, cb), _fdiv(y, int(cv["layer"])), _fdiv(z, cb))
	if not c.is_empty() and int(c["y"]) == y and c["cells"].has(_key(x, z)):
		return {"id": str(c["id"]), "kind": str(c["cells"][_key(x, z)])}
	return {}


## Whether a cell is open to stand in or climb through: dug, or the floor of a natural opening the family has broken into.
static func is_open(d: GameDynasty, x: int, y: int, z: int) -> bool:
	if GameMine.is_dug(d, site(), x, y, z):
		return true
	var n := natural_at(d, x, y, z)
	return not n.is_empty() and str(n["kind"]) in FLOOR_KINDS and is_opened(d, str(n["id"]))


## The creatures a cave or mouth holds: [{key, id, x, z, level}] on its floor, keyed on the seed and the pocket. A vault holds none.
static func pocket_creatures(d: GameDynasty, p: Dictionary) -> Array:
	if p.is_empty() or str(p["kind"]) == "vault":
		return []
	var id := str(p["id"])
	var range: Array = cfg("mouths")["creatures"] if str(p["kind"]) == "mouth" else cfg("caves")["creatures"]
	var floor_cells: Array = []
	for k in p["cells"]:
		if str(p["cells"][k]) == "cave_floor" and not (p.has("door") and GameInterior._parse(k) == p["door"]):
			floor_cells.append(k)
	floor_cells.sort()
	if floor_cells.is_empty():
		return []
	var n := int(range[0]) + mini(int(range[1]) - int(range[0]), int(float(absi(hash([d.seed_value, "delve_n", id])) % 1000) / 1000.0 * float(int(range[1]) - int(range[0]) + 1)))
	var depth := maxi(int(p["y"]), int(cfg("mouths")["creature_depth"]))
	var ctx := GameSpawn.context("", depth, d.era_gen(), str(d.world.season()["id"]), str(d.world.weather_id), false)
	ctx["zone"] = str(GameMine.zone_at(depth)["id"])
	var rows := GameSpawn.table(ctx)
	var out: Array = []
	if rows.is_empty():
		return out
	var danger := 1.0 + float(depth) * float(cfg("mines")["danger_per_depth"])
	for i in n:
		var r := RandomNumberGenerator.new()
		r.seed = hash([d.seed_value, "delve_beast", id, i])
		var cid := GameSpawn.pick(r, rows)
		var cell := GameInterior._parse(str(floor_cells[r.randi() % floor_cells.size()]))
		var lv := GameLevels.level_at(d.seed_value, cell.x, cell.y + depth * 7919, d.heir.level if d.heir != null else 1, danger)
		out.append({"key": "%s#%d" % [id, i], "id": cid, "x": cell.x, "z": cell.y, "level": lv})
	return out


# ---------------------------------------------------------------- making a mine

static func mine_at(d: GameDynasty, x: int, z: int) -> Dictionary:
	for m in mines(d):
		if int(m["x"]) == x and int(m["z"]) == z:
			return m
	return {}


## The way down on a tile: a mine of the family's ({kind shaft|adit}), or a cave mouth ({kind mouth}), or {}.
static func entrance_at(d: GameDynasty, x: int, z: int) -> Dictionary:
	var m := mine_at(d, x, z)
	if not m.is_empty():
		return {"kind": str(m["kind"]), "x": x, "z": z}
	if not mouth_at(d, x, z).is_empty():
		return {"kind": "mouth", "x": x, "z": z}
	return {}


static func _hill(biome: String) -> bool:
	return biome in cfg("mines")["hill_biomes"]


static func _cost_line() -> String:
	var parts: Array = []
	var cost: Dictionary = cfg("mines")["cost"]
	for m in cost:
		parts.append("%d %s" % [int(cost[m]), GameMaterials.name_of(str(m)).to_lower()])
	return ", ".join(parts)


## Why a mine cannot be opened on a tile ("" when it can): see `mines` in mining.json.
static func why_not_open(d: GameDynasty, x: int, z: int) -> String:
	var mc := cfg("mines")
	if not GameWorldGen.in_world(x, z):
		return text("cannot_ground")
	var t := GameWorldGen.tile(d, x, z)
	if bool(t["water"]) or str(t.get("body", "")) != "" or not (t["node"] as Dictionary).is_empty() or GameBuild.kind_at(d, x, GameBuild.SURFACE, z) != "":
		return text("cannot_ground")
	if not entrance_at(d, x, z).is_empty() or GameWildsSites.glyph_at(d, x, z) != "" or not GameRoads.post_at(d, x, z).is_empty():
		return text("cannot_landmark")
	if mines(d).size() >= int(mc["max_mines"]):
		return text("cannot_many", {"n": int(mc["max_mines"])})
	var apart := float(mc["min_apart"])
	for m in mines(d):
		if Vector2(int(m["x"]) - x, int(m["z"]) - z).length() < apart:
			return text("cannot_close", {"n": int(apart)})
	if not mouths_near(d, x, z, apart).is_empty():
		return text("cannot_close", {"n": int(apart)})
	if not GameBuild.in_claim(d, x, z):
		if GameWorldGen.in_anchor_ground(x, z) or GameSandbox.in_town(x, z):
			return text("cannot_town")
		if not _hill(str(t["biome"])) and not _outcrop_near(d, x, z, int(mc["outcrop_reach"])):
			return text("cannot_sign")
	for m in mc["cost"]:
		if GameCraft.have(d, str(m)) < int(mc["cost"][m]):
			return text("cannot_cost", {"cost": _cost_line(), "gold": int(mc["gold"])})
	if d.heir == null or d.heir.gold < int(mc["gold"]):
		return text("cannot_cost", {"cost": _cost_line(), "gold": int(mc["gold"])})
	return ""


static func _outcrop_near(d: GameDynasty, x: int, z: int, r: int) -> bool:
	for dx in range(-r, r + 1):
		for dz in range(-r, r + 1):
			if dx * dx + dz * dz <= r * r and GameWorldGen.in_world(x + dx, z + dz) and str(GameWorldGen.tile(d, x + dx, z + dz)["node"].get("kind", "")) == "outcrop":
				return true
	return false


## Opens a mine on a tile: pays the timber and gold, cuts the first cell under it (no ore, no strain: the head frame goes over it)
## and records it. {ok, text}.
static func open_mine(d: GameDynasty, x: int, z: int) -> Dictionary:
	var why := why_not_open(d, x, z)
	if why != "":
		return {"ok": false, "text": why}
	var mc := cfg("mines")
	for m in mc["cost"]:
		GameCraft.add_material(d, str(m), -int(mc["cost"][m]))
	d.heir.gold -= int(mc["gold"])
	var kind := "adit" if _hill(str(GameWorldGen.tile(d, x, z)["biome"])) else "shaft"
	GameMine.mark_open(d, site(), x, 0, z)
	var st := _st_w(d)
	var l: Array = st.get("mines", [])
	l.append({"x": x, "z": z, "kind": kind, "gen": d.gen})
	st["mines"] = l
	var line := text("opened_" + kind, {"h": d.heir.name, "house": d.dynasty_name})
	d._say(line)
	return {"ok": true, "text": line, "kind": kind}


# ---------------------------------------------------------------- cave mouths found

static func mouth_found(d: GameDynasty, x: int, z: int) -> bool:
	return _key(x, z) in _list(d, "mouths")


## Records the cave mouths within `see_range` of the heir the family has not yet found (or within `r`); returns their lines.
static func discover_near(d: GameDynasty, x: int, z: int, r: float = -1.0) -> Array:
	var out: Array = []
	for m in mouths_near(d, x, z, r if r > 0.0 else float(cfg("mouths")["see_range"])):
		if not mouth_found(d, int(m["x"]), int(m["z"])):
			_add_to(d, "mouths", _key(int(m["x"]), int(m["z"])))
			var line := found_line(d, m)
			d._say(line)
			out.append(line)
	return out


## The journal's line for a cave mouth found, by the ground round it: a mouth on hill ground (every mouth of the home map) is "in the
## hillside"; a far dungeon's (it has a name) is told by its name, in the hillside where its ground is hills, else among the rocks of
## the ground it stands on (`mouths.ground_words`).
static func found_line(d: GameDynasty, m: Dictionary) -> String:
	var h := d.heir.name if d.heir != null else "Someone"
	if not m.has("name"):
		return text("found_mouth", {"h": h})
	var biome := _mouth_biome(d, int(m["x"]), int(m["z"]))
	if biome in cfg("mouths")["biomes"]:
		return text("found_far_mouth_hill", {"h": h, "name": str(m["name"])})
	var words: Dictionary = cfg("mouths").get("ground_words", {})
	return text("found_far_mouth", {"h": h, "name": str(m["name"]), "ground": str(words.get(biome, words.get("plains", "open ground")))})


static func _mouth_biome(d: GameDynasty, x: int, z: int) -> String:
	return str(GameWorldGen.tile(d, x, z).get("biome", "")) if GameWorldGen.in_world(x, z) else ""


# ---------------------------------------------------------------- the mine as a space

static func in_mine(sb: GameSandbox) -> bool:
	return sb.space.begins_with(SPACE)


static func space_id(at: Vector2i, y: int) -> String:
	return "%s%d,%d/%d" % [SPACE, at.x, at.y, y]


## The cells of one depth round an entrance: every cell of the lease square, open ground as its kind, rock as `mine_rock`, and a
## vein's colour (`vein_<material>`) or a vault's wall on a rock cell beside open ground.
static func level_cells(d: GameDynasty, at: Vector2i, y: int) -> Dictionary:
	var r := int(cfg("mines")["lease_radius"])
	var nat := {}   # opened natural cells of this depth in the square
	var worked := {}   # those of a vault, whose rock round them is worked stone
	for id in _list(d, "opened"):
		var p := pocket(d, str(id))
		if p.is_empty() or int(p["y"]) != y:
			continue
		for k in p["cells"]:
			var c := GameInterior._parse(k)
			if absi(c.x - at.x) <= r and absi(c.y - at.y) <= r:
				nat[k] = str(p["cells"][k])
				if str(p["kind"]) == "vault":
					worked[k] = true
	var cells := {}
	var open := {}
	for x in range(at.x - r, at.x + r + 1):
		for z in range(at.y - r, at.y + r + 1):
			var k := _key(x, z)
			var kind := ""
			if nat.has(k):
				kind = str(nat[k])
				if kind == "chest" and found(d, str(natural_at(d, x, y, z).get("id", ""))):
					kind = "chest_open"   # a vault's chest once opened
			if GameMine.is_dug(d, site(), x, y, z) and kind not in SOLID_NATURAL:
				kind = "mine_floor"
			if kind in ["mine_floor", "cave_floor", "vault_floor"]:
				var up := (y > 0 and is_open(d, x, y - 1, z))
				var down := is_open(d, x, y + 1, z)
				if y == 0 and x == at.x and z == at.y:
					kind = "mine_exit"
				elif up and down:
					kind = "ladder"
				elif up:
					kind = "ladder_up"
				elif down:
					kind = "ladder_down"
				open[k] = true
			cells[k] = kind if kind != "" else "mine_rock"
	for k in open:
		var c := GameInterior._parse(k)
		for a in GameInterior.AROUND:
			var n: Vector2i = c + a
			var nk := _key(n.x, n.y)
			if str(cells.get(nk, "")) != "mine_rock":
				continue
			if worked.has(k):
				cells[nk] = "vault_wall"
				continue
			var v := vein_of(d, n.x, y, n.y)
			if v != "":
				cells[nk] = "vein_" + v
	return cells


static func passable(cells: Dictionary, x: int, z: int) -> bool:
	return str(cells.get(_key(x, z), "")) in OPEN_KINDS


## Puts the sandbox on a depth of its mine: the space, the cells, and the creatures of the opened caves there (not those killed).
static func load_level(sb: GameSandbox) -> void:
	var d := sb.d
	var id := space_id(sb.delve_at, sb.delve_y)
	var cells := level_cells(d, sb.delve_at, sb.delve_y)
	if id == sb.space:
		for k in cells:
			if str(sb.interior.get(k, "")) != str(cells[k]):
				sb.dirty.append(GameInterior._parse(k))
		sb.interior.clear()
		sb.interior.merge(cells)
	else:
		sb.space = id
		sb.interior = cells
		sb.walkers_in()   # the kept creatures come along, to this depth too
	var beasts: Array = []
	var r := int(cfg("mines")["lease_radius"])
	for pid in _list(d, "opened"):
		var p := pocket(d, str(pid))
		if p.is_empty() or int(p["y"]) != sb.delve_y:
			continue
		for b in pocket_creatures(d, p):
			if found(d, "k:" + str(b["key"])) or absi(int(b["x"]) - sb.delve_at.x) > r or absi(int(b["z"]) - sb.delve_at.y) > r:
				continue
			if sb.fight_foes.any(func(f): return str(f.get("key", "")) == str(b["key"])):
				continue
			var a := GameBehaviour.new_agent(sb.next_uid, str(b["id"]), float(b["x"]) + 0.5, float(b["z"]) + 0.5)
			sb.next_uid += 1
			a["level"] = int(b["level"])
			a["key"] = str(b["key"])
			a["room"] = "mine"
			a["boss"] = false
			beasts.append(a)
	sb.denizens = beasts


## Goes down by the entrance on the heir's tile. {ok, text}.
static func enter(sb: GameSandbox) -> Dictionary:
	var d := sb.d
	var e := entrance_at(d, sb.heir.x, sb.heir.y)
	if e.is_empty() or sb.space != "world" or sb.storey() > 0:
		return {"ok": false, "text": GameSandbox.data()["text"].get("no_door", "")}
	if str(e["kind"]) == "mouth":
		if not mouth_found(d, sb.heir.x, sb.heir.y):
			_add_to(d, "mouths", _key(sb.heir.x, sb.heir.y))
		var mp_id := "m:%d,%d" % [sb.heir.x, sb.heir.y]
		if not is_opened(d, mp_id):
			_add_to(d, "opened", mp_id)
	sb.outside = sb.heir
	sb.walk_goal = GameTravel.NONE
	sb.route = []
	sb.fight_foes = []
	sb.delve_at = sb.heir
	sb.delve_y = 0
	load_level(sb)
	var line := text("entered_cave" if str(e["kind"]) == "mouth" else "entered_mine", {"h": d.heir.name})
	sb.log.append({"kind": "mine", "text": line})
	return {"ok": true, "text": line}


## Climbs out by the entrance: the cart is hauled into the stores. {ok, text}.
static func leave(sb: GameSandbox) -> Dictionary:
	var d := sb.d
	if not in_mine(sb):
		return {"ok": false, "text": text("not_in_mine")}
	if sb.delve_y != 0 or sb.heir != sb.delve_at:
		return {"ok": false, "text": GameSandbox.data()["text"].get("no_exit", "")}
	var lines: Array = []
	var haul := haul_cart(d)
	if haul != "":
		lines.append(haul)
	sb.space = "world"
	sb.interior = {}
	sb.denizens = []
	sb.fight_foes = []
	sb.heir = sb.outside
	sb.delve_at = GameWorldGen.NOWHERE
	sb.delve_y = 0
	sb.route = []
	sb.refresh()
	sb.walkers_out()
	var line := text("left", {"h": d.heir.name})
	lines.append(line)
	for l in lines:
		sb.log.append({"kind": "mine", "text": l})
	return {"ok": true, "text": " ".join(lines)}


## Empties the cart into the family's stores; the line that says so ("" for an empty cart).
static func haul_cart(d: GameDynasty) -> String:
	var c := cart(d)
	if c.is_empty():
		return ""
	var parts: Array = []
	var keys: Array = c.keys()
	keys.sort()
	for m in keys:
		GameCraft.add_material(d, str(m), int(c[m]))
		parts.append("%d %s" % [int(c[m]), GameMaterials.name_of(str(m)).to_lower()])
	_st_w(d).erase("cart")
	var line := text("hauled", {"list": ", ".join(parts)})
	d._say(line)
	return line


## One step taken in the mine: nothing happens by stepping, but the creatures may notice (see `tick`).
static func arrive(sb: GameSandbox) -> void:
	pass


## Cuts the cell beside the heir (`dx`, `dz` one of the four ways, `dy` 0) or under them (`dy` 1). The ore and minerals ride the
## cart, a find is given, the roof may fall, and caves or vaults beside the cut are broken into. {ok, text, lines, wait}.
static func dig(sb: GameSandbox, dx: int, dy: int, dz: int) -> Dictionary:
	var d := sb.d
	if not in_mine(sb):
		return {"ok": false, "text": text("not_in_mine"), "lines": []}
	if dy == 0:
		if dx != 0 and dz != 0:
			dz = 0   # the four ways only: a diagonal cuts along x
		if dx == 0 and dz == 0:
			dy = 1
	var x := sb.heir.x + (dx if dy == 0 else 0)
	var z := sb.heir.y + (dz if dy == 0 else 0)
	var y := sb.delve_y + dy
	var mc := cfg("mines")
	var lease := int(mc["lease_radius"])
	if absi(x - sb.delve_at.x) >= lease or absi(z - sb.delve_at.y) >= lease:
		return {"ok": false, "text": text("lease", {"n": lease}), "lines": []}
	if cart_total(d) >= int(mc["cart_capacity"]):
		return {"ok": false, "text": text("cart_full", {"n": int(mc["cart_capacity"])}), "lines": []}
	var nat := natural_at(d, x, y, z)
	if not nat.is_empty() and is_opened(d, str(nat["id"])):
		return {"ok": false, "text": text("solid" if str(nat["kind"]) in SOLID_NATURAL else "open_already"), "lines": []}
	if not GameMine.is_dug(d, site(), sb.heir.x, sb.delve_y, sb.heir.y):
		GameMine.mark_open(d, site(), sb.heir.x, sb.delve_y, sb.heir.y)   # a cave's floor the heir cuts from counts as open air
	var res := GameMine.dig(d, site(), x, y, z)
	if not res["ok"]:
		return {"ok": false, "text": str(res["why"]), "lines": []}
	var lines: Array = (res["lines"] as Array).duplicate()
	var ore := str(res["ore"])
	if ore != "":
		var qty := int(res["qty"])
		GameCraft.add_material(d, ore, -qty)   # the strike rides the cart, not straight into the stores
		var rich := mini(int(mc["rich_max"]), y / maxi(1, int(mc["rich_every"])))
		_cart_add(d, ore, qty + rich)
		if rich > 0:
			lines.append(text("rich", {"n": rich}))
	var mineral := mineral_at(d, x, y, z)
	if mineral != "" and ore == "":
		var row := mineral_row(mineral)
		var n := _span(d, "mineral_qty", x, y, z, row["qty"])
		_cart_add(d, mineral, n)
		lines.append(text("mineral", {"kind": text("kind_" + str(row["kind"])), "material": GameMaterials.name_of(mineral).to_lower(), "n": n}))
	lines.append_array(_find_at(d, x, y, z))
	var h := GameMine.hazard(d, site(), x, y, z)
	if bool(h["hit"]):
		lines.append(str(h["text"]))
	var broke := false
	for s in [Vector3i.ZERO] + SIDES:
		var n2 := natural_at(d, x + s.x, y + s.y, z + s.z)
		if not n2.is_empty() and not is_opened(d, str(n2["id"])):
			lines.append_array(_break_into(d, str(n2["id"])))
			broke = true
	if dy == 1 and sb.heir.x == x and sb.heir.y == z:
		pass
	load_level(sb)
	for l in lines:
		sb.log.append({"kind": "mine", "text": str(l)})
	var out := res.duplicate()
	out["text"] = " ".join(lines)
	out["lines"] = lines
	out["wait"] = float(res["effort"]) * float(mc["dig_seconds_per_effort"])
	out["broke"] = broke
	out["at"] = Vector3i(x, y, z)
	return out


static func _break_into(d: GameDynasty, id: String) -> Array:
	_add_to(d, "opened", id)
	var p := pocket(d, id)
	var out: Array = []
	match str(p.get("kind", "")):
		"vault":
			var age := GameMine.age_at(d, int(p["y"]))
			out.append(text("vault", {"age": text("age_n", {"n": age}) if age > 0 else text("age_0")}))
		"mouth":   # into the hill, or (a far dungeon's mouth on open ground) down under the ground
			var door: Vector2i = p.get("door", Vector2i.ZERO)
			out.append(text("mouth" if _mouth_biome(d, door.x, door.y) in cfg("mouths")["biomes"] else "mouth_open"))
		_:
			var pool := false
			for k in p.get("cells", {}):
				if str(p["cells"][k]) == "pool":
					pool = true
			out.append(text("cave", {"pool": text("cave_pool") if pool else ""}))
	for b in pocket_creatures(d, p):
		if not found(d, "k:" + str(b["key"])):
			out.append(text("beast", {"name": _creature_name(str(b["id"]))}))
	for l in out:
		d._say(str(l))
	return out


static func _creature_name(id: String) -> String:
	for c in GameData.creatures:
		if str(c["id"]) == id:
			return str(c.get("name", id))
	return id


# ---------------------------------------------------------------- treasure

static func _gold_scale(d: GameDynasty, per_gen: float) -> float:
	return 1.0 + per_gen * float(maxi(0, d.gen - 1))


## The deep unique a find may give at a depth: one of `uniques` the depth allows that the heir does not own and the family has not
## found ("" for none).
static func _unique_for(d: GameDynasty, y: int, r: RandomNumberGenerator) -> String:
	var pool: Array = []
	for u in data()["uniques"]:
		if y >= int(u["min_depth"]) and not found(d, "u:" + str(u["id"])) and not GameItems.owns(d.heir, str(u["id"])):
			pool.append(str(u["id"]))
	if pool.is_empty():
		return ""
	return str(pool[r.randi() % pool.size()])


static func _give_item(d: GameDynasty, id: String) -> String:
	if GameLoot.is_generated(id):
		return GameLoot._give(d, id)
	var def := GameItems.item_def(id)
	if not GameCarry.can_carry(d.heir, id):
		var heavy := GameCarry.sell_find(d, id, GameText.a_an(str(def.get("name", id))))
		d._say(heavy)
		return heavy
	d.heir.inventory.append(id)
	return ""


## What a cut cell holds, given once (recorded as `t:x,y,z`): the first of `finds` whose band holds the depth and whose keyed roll
## falls under its chance. Returns the lines.
static func _find_at(d: GameDynasty, x: int, y: int, z: int) -> Array:
	var key := "t:%d,%d,%d" % [x, y, z]
	if found(d, key) or d.heir == null:
		return []
	for row in data()["finds"]:
		if y < int(row["from"]) or y > int(row["to"]):
			continue
		if _u(d, "find_" + str(row["id"]), x, y, z) >= float(row["chance"]):
			continue
		_add_to(d, "finds", key)
		var r := RandomNumberGenerator.new()
		r.seed = hash([d.seed_value, "delve_find", str(row["id"]), x, y, z])
		var out: Array = []
		match str(row["kind"]):
			"material":
				var n := r.randi_range(int(row["qty"][0]), int(row["qty"][1]))
				_cart_add(d, str(row["material"]), n)
				out.append(text("find_material", {"n": n, "material": GameMaterials.name_of(str(row["material"])).to_lower()}))
			"item":
				var id := str(row["items"][r.randi() % (row["items"] as Array).size()])
				out.append(text("find_item", {"name": str(GameItems.item_def(id).get("name", id))}))
				var extra := _give_item(d, id)
				if extra != "":
					out.append(extra)
			"cache":
				var gold := int(round(float(r.randi_range(int(row["gold"][0]), int(row["gold"][1]))) * _gold_scale(d, float(cfg("vaults")["gold_per_gen"]))))
				d.heir.gold += gold
				out.append(text("find_cache", {"gold": gold}))
				out.append(GameLoot._give(d, GameLoot.roll_item(r, d.gen, float(row["boost"]) * GameSubclass.perk(d.heir, "rarity_mult"))))
			"relic":
				var n := r.randi_range(int(row["qty"][0]), int(row["qty"][1]))
				_cart_add(d, str(row["material"]), n)
				out.append(text("find_relic", {"n": n, "material": GameMaterials.name_of(str(row["material"])).to_lower()}))
				if r.randf() < float(row.get("unique_chance", 0.0)):
					var u := _unique_for(d, y, r)
					if u != "":
						_add_to(d, "finds", "u:" + u)
						out.append(text("find_unique", {"name": str(GameItems.item_def(u)["name"])}))
						var extra := _give_item(d, u)
						if extra != "":
							out.append(extra)
		for l in out:
			if str(l) != "":
				d._say(str(l))
		return out.filter(func(l): return str(l) != "")
	return []


## The unopened chest beside the heir in an opened vault: {id, cell}, or {}.
static func chest_near(sb: GameSandbox) -> Dictionary:
	var d := sb.d
	for a in [Vector2i.ZERO] + GameInterior.AROUND:
		var c: Vector2i = sb.heir + a
		var n := natural_at(d, c.x, sb.delve_y, c.y)
		if not n.is_empty() and str(n["kind"]) == "chest" and is_opened(d, str(n["id"])):
			return {"id": str(n["id"]), "cell": c}
	return {}


## Opens a vault's chest, once (`v:<id>` in finds): gold, made finds and maybe a deep unique. {ok, text}.
static func open_chest(sb: GameSandbox, chest: Dictionary) -> Dictionary:
	var d := sb.d
	var id := str(chest["id"])
	if found(d, id):
		return {"ok": false, "text": text("chest_empty")}
	_add_to(d, "finds", id)
	var vc := cfg("vaults")
	var p := pocket(d, id)
	var r := RandomNumberGenerator.new()
	r.seed = hash([d.seed_value, "delve_chest", id])
	var gold := int(round(float(r.randi_range(int(vc["gold"][0]), int(vc["gold"][1]))) * _gold_scale(d, float(vc["gold_per_gen"]))))
	d.heir.gold += gold
	var lines: Array = [text("chest", {"h": d.heir.name, "gold": gold})]
	d._say(lines[0])
	for i in int(vc["items"]):
		lines.append(GameLoot._give(d, GameLoot.roll_item(r, d.gen, float(vc["boost"]) * GameSubclass.perk(d.heir, "rarity_mult"))))
	if r.randf() < float(vc["unique_chance"]):
		var u := _unique_for(d, int(p.get("y", 0)), r)
		if u != "":
			_add_to(d, "finds", "u:" + u)
			var ul := text("find_unique", {"name": str(GameItems.item_def(u)["name"])})
			d._say(ul)
			lines.append(ul)
			var extra := _give_item(d, u)
			if extra != "":
				lines.append(extra)
	sb.dirty.append(chest["cell"])
	load_level(sb)
	for l in lines:
		sb.log.append({"kind": "mine", "text": str(l)})
	return {"ok": true, "text": " ".join(lines)}


# ---------------------------------------------------------------- acting in the mine

## Use in the mine: out by the entrance, else the chest beside the heir, else a word on where they stand.
static func use(sb: GameSandbox) -> Dictionary:
	if sb.delve_y == 0 and sb.heir == sb.delve_at:
		return leave(sb)
	var chest := chest_near(sb)
	if not chest.is_empty():
		return open_chest(sb, chest)
	var here := str(sb.interior.get(_key(sb.heir.x, sb.heir.y), ""))
	if here in ["ladder", "ladder_up", "ladder_down"]:
		return {"ok": false, "text": text("ladder_hint")}
	return {"ok": false, "text": text("nothing")}


## Up (-1) or down (+1) a ladder; up at the entrance climbs out, down where nothing is open below cuts a shaft. {ok, text, why}.
static func climb(sb: GameSandbox, dir: int) -> Dictionary:
	var d := sb.d
	var x := sb.heir.x
	var z := sb.heir.y
	if dir < 0:
		if sb.delve_y == 0:
			if sb.heir == sb.delve_at:
				var l := leave(sb)
				return {"ok": l["ok"], "text": l["text"], "why": l["text"]}
			return {"ok": false, "text": text("no_way_up"), "why": text("no_way_up")}
		if not is_open(d, x, sb.delve_y - 1, z):
			return {"ok": false, "text": text("no_way_up"), "why": text("no_way_up")}
		sb.delve_y -= 1
		sb.route = []
		load_level(sb)
		var up := text("climbed_up", {"h": d.heir.name, "y": sb.delve_y})
		sb.log.append({"kind": "mine", "text": up})
		return {"ok": true, "text": up, "why": ""}
	if not is_open(d, x, sb.delve_y + 1, z):
		var r := dig(sb, 0, 1, 0)
		return {"ok": r["ok"], "text": r["text"], "why": r["text"], "wait": r.get("wait", 0.0)}
	sb.delve_y += 1
	sb.route = []
	load_level(sb)
	var down := text("climbed_down", {"h": d.heir.name, "y": sb.delve_y})
	sb.log.append({"kind": "mine", "text": down})
	return {"ok": true, "text": down, "why": ""}


## A tick in the mine: a cave creature the heir has come close to attacks (the open world's fight, at its own level); they stand
## where their cave holds them otherwise.
static func tick(sb: GameSandbox) -> bool:
	var d := sb.d
	if d.battle != null or d.state != "life" or GameCreative.peaceful(d):
		return false
	var me := sb.heir_point()
	var reach := float(cfg("mines")["contact_range"])
	for a in sb.denizens:
		if Vector2(float(a["x"]), float(a["z"])).distance_to(me) <= reach:
			var fight := d.start_encounter([str(a["id"])], "", 1.0, [int(a["level"])])
			if fight == null:
				return false
			d.mark_map_fight()   # a fight on the map: its own years (GameDynasty.map_fight)
			sb.denizens.erase(a)
			sb.fight_foes = [a]
			var names: Array = fight.enemies.map(func(e): return str(e["name"]))
			sb.log.append({"kind": "fight", "text": text("fight", {"foes": GameMessages.text("life", "list_comma").join(names), "h": d.heir.name})})
			return true
	return false


## After a fight in the mine: a win kills the creature for good (`k:<key>`); a flight or loss puts it back.
static func after_fight(sb: GameSandbox) -> void:
	var foes := sb.fight_foes
	sb.fight_foes = []
	sb.d.sandbox_escape = {}
	sb.route = []
	if sb.d.last_result == "victory":
		for a in foes:
			_add_to(sb.d, "finds", "k:" + str(a["key"]))
	load_level(sb)


## The status line in the mine: the depth, zone, rock, Age, the ground's stage and the cart; then what veins show near the heir.
static func status_line(sb: GameSandbox) -> String:
	var d := sb.d
	var y := sb.delve_y
	var st := GameMine.stage_of(GameMine.strain_at(d, site(), sb.heir.x, sb.heir.y))
	var line := text("status", {"y": y, "zone": str(GameMine.zone_at(y)["name"]), "layer": str(GameMine.layer_at(y)["name"]).to_lower(),
		"age": GameMine.age_at(d, y), "stage": str(st["name"]), "cart": cart_total(d), "cap": int(cfg("mines")["cart_capacity"])})
	var here := str(sb.interior.get(_key(sb.heir.x, sb.heir.y), ""))
	var hint := ""
	if here == "mine_exit":
		hint = text("exit_hint")
	elif here in ["ladder", "ladder_up", "ladder_down"]:
		hint = text("ladder_hint")
	return "%s %s%s" % [line, prospect(sb), (" " + hint) if hint != "" else ""]


## The prospecting readout: the veins showing on the walls within `prospect_range` of the heir, nearest first.
static func prospect(sb: GameSandbox) -> String:
	var r := int(cfg("mines")["prospect_range"])
	var seen := {}
	for k in sb.interior:
		var kind := str(sb.interior[k])
		if not kind.begins_with("vein_"):
			continue
		var c := GameInterior._parse(k)
		var dist := Vector2(c - sb.heir).length()
		if dist <= float(r):
			var m := kind.substr(5)
			seen[m] = minf(float(seen.get(m, 999.0)), dist)
	if seen.is_empty():
		return text("no_veins")
	var names: Array = seen.keys()
	names.sort_custom(func(a, b): return float(seen[a]) < float(seen[b]) or (float(seen[a]) == float(seen[b]) and str(a) < str(b)))
	return text("veins", {"list": ", ".join(names.map(func(m): return GameMaterials.name_of(str(m)).to_lower()))})


# ---------------------------------------------------------------- the look

## Every glyph the mine is drawn with: those of `look.glyphs` and a vein wall for each ore and mineral.
static func glyphs() -> Dictionary:
	if _glyphs.is_empty():
		var look: Dictionary = data()["look"]
		for k in look["glyphs"]:
			_glyphs[str(k)] = look["glyphs"][k]
		for m in look["veins"]:
			var pal: Dictionary = (look["vein_palette"] as Dictionary).duplicate()
			pal["o"] = look["veins"][m]
			_glyphs["vein_" + str(m)] = {"rows": look["vein_rows"], "palette": pal}
	return _glyphs


static func glyph_ids() -> Array:
	var out: Array = glyphs().keys()
	out.sort()
	return out


# ---------------------------------------------------------------- the data

static func validate() -> Array:
	var bad: Array = []
	var dat := data()
	for k in ["mines", "minerals", "caves", "mouths", "vaults", "finds", "uniques", "look", "delve_text"]:
		if not dat.has(k):
			bad.append("mining.json: %s is missing" % k)
	if not bad.is_empty():
		return bad
	GameData.load_all()
	var max_y := int(GameMine.setting("max_depth"))
	var mc: Dictionary = dat["mines"]
	for k in ["max_mines", "min_apart", "lease_radius", "hill_biomes", "outcrop_reach", "cost", "gold", "cart_capacity", "rich_every", "rich_max", "dig_seconds_per_effort", "light_radius", "prospect_range", "contact_range", "danger_per_depth"]:
		if not mc.has(k):
			bad.append("mining.json: mines.%s is missing" % k)
	if not bad.is_empty():
		return bad
	for k in ["max_mines", "min_apart", "lease_radius", "cart_capacity", "rich_every", "light_radius", "prospect_range"]:
		if int(mc[k]) < 1:
			bad.append("mining.json: mines.%s must be at least 1" % k)
	if int(mc["gold"]) < 0 or int(mc["rich_max"]) < 0 or float(mc["dig_seconds_per_effort"]) < 0.0 or float(mc["contact_range"]) <= 0.0 or float(mc["danger_per_depth"]) < 0.0:
		bad.append("mining.json: mines gold, rich_max, dig_seconds_per_effort and danger_per_depth must be 0 or more, contact_range above 0")
	for m in mc["cost"]:
		if not GameMaterials.has(str(m)) or int(mc["cost"][m]) < 1:
			bad.append("mining.json: mines.cost names an unknown material '%s' or a bad amount" % m)
	var terrain: Dictionary = GamePath.data()["terrain"]
	for b in mc["hill_biomes"] + dat["mouths"]["biomes"]:
		if not terrain.has(str(b)):
			bad.append("mining.json: '%s' is not a biome of the open world" % b)
	# minerals
	var mn: Dictionary = dat["minerals"]
	if int(mn.get("block", 0)) < 4:
		bad.append("mining.json: minerals.block must be at least 4")
	var dropped := {}
	for o in GameMine.data()["ores"]:
		dropped[str(o["material"])] = "ore"
	for o in mn.get("rows", []):
		var m := str(o.get("material", ""))
		if not GameMaterials.has(m):
			bad.append("mining.json: a mineral names the unknown material '%s'" % m)
		if str(o.get("kind", "")) not in ["seam", "geode"]:
			bad.append("mining.json: mineral '%s' must be a seam or a geode" % m)
		if float(o.get("weight", 0.0)) <= 0.0 or float(o.get("chance", 0.0)) <= 0.0 or float(o.get("chance", 2.0)) > 1.0:
			bad.append("mining.json: mineral '%s' needs a positive weight and a chance above 0 and at most 1" % m)
		if int(o.get("from", -1)) < 0 or int(o.get("to", -1)) < int(o.get("from", 0)) or int(o.get("to", 0)) > max_y:
			bad.append("mining.json: mineral '%s' has a depth band outside 0 to max_depth" % m)
		if float(o.get("radius", 0.0)) <= 0.0 or float(o.get("radius", 99.0)) >= float(mn.get("block", 0)) * 0.5:
			bad.append("mining.json: mineral '%s' needs a radius above 0 and under half a block" % m)
		var q: Variant = o.get("qty", [])
		if typeof(q) != TYPE_ARRAY or (q as Array).size() != 2 or int(q[0]) < 1 or int(q[1]) < int(q[0]):
			bad.append("mining.json: mineral '%s' needs a qty of [min, max] from 1" % m)
		dropped[m] = "mineral"
	if dropped.size() != GameMine.data()["ores"].size() + mn.get("rows", []).size():
		bad.append("mining.json: a material is listed twice among the ores and minerals")
	# caves, mouths, vaults
	var cv: Dictionary = dat["caves"]
	for k in ["block", "layer", "circles", "radius", "step", "bands", "stalagmite", "pool_chance", "pool_radius", "creatures"]:
		if not cv.has(k):
			bad.append("mining.json: caves.%s is missing" % k)
	if bad.is_empty():
		var reach := float(cv["radius"][1]) * 2.0
		if int(cv["block"]) < int(ceil(reach)) + 4 or int(cv["layer"]) < 1:
			bad.append("mining.json: caves.block must hold the widest hole with room to spare and layer be at least 1")
		if int(cv["circles"][0]) < 1 or int(cv["circles"][1]) < int(cv["circles"][0]) or float(cv["radius"][0]) < 1.0 or float(cv["radius"][1]) < float(cv["radius"][0]):
			bad.append("mining.json: caves.circles and radius must be [min, max] with at least 1")
		if float(cv["step"]) <= 0.0 or float(cv["step"]) >= 1.0:
			bad.append("mining.json: caves.step must be above 0 and under 1 (so each hole overlaps the last)")
		for k in ["stalagmite", "pool_chance"]:
			if float(cv[k]) < 0.0 or float(cv[k]) > 1.0:
				bad.append("mining.json: caves.%s must be 0 to 1" % k)
		for b in cv["bands"]:
			if int(b["from"]) < int(GameMine.data()["zones"][1]["from"]) or int(b["to"]) < int(b["from"]) or int(b["to"]) > max_y or float(b["chance"]) < 0.0 or float(b["chance"]) > 1.0:
				bad.append("mining.json: a cave band must lie underground within max_depth with a chance 0 to 1")
		if int(cv["creatures"][0]) < 0 or int(cv["creatures"][1]) < int(cv["creatures"][0]):
			bad.append("mining.json: caves.creatures must be [min, max] from 0")
	var mo: Dictionary = dat["mouths"]
	for k in ["cell", "margin", "chance", "biomes", "see_range", "circles", "radius", "creatures", "creature_depth"]:
		if not mo.has(k):
			bad.append("mining.json: mouths.%s is missing" % k)
	if bad.is_empty():
		if int(mo["cell"]) < 2 * int(mo["margin"]) + 4 or float(mo["chance"]) < 0.0 or float(mo["chance"]) > 1.0 or float(mo["see_range"]) <= 0.0:
			bad.append("mining.json: mouths need a cell wider than twice the margin, a chance 0 to 1 and a see_range above 0")
		if int(mo["creature_depth"]) < int(GameMine.data()["zones"][1]["from"]) or int(mo["creature_depth"]) > max_y:
			bad.append("mining.json: mouths.creature_depth must be underground")
		var reach2 := float(mo["radius"][1]) * (1.0 + float(cv["step"])) * float(mo["circles"][1]) + 1.0
		if reach2 * 2.0 >= float(mo["cell"]):
			bad.append("mining.json: a mouth's cave could reach past its own cell")
	var vc: Dictionary = dat["vaults"]
	for k in ["block", "layer", "from", "chance", "w", "h", "gold", "gold_per_gen", "items", "boost", "unique_chance"]:
		if not vc.has(k):
			bad.append("mining.json: vaults.%s is missing" % k)
	if bad.is_empty():
		if int(vc["w"][1]) + 4 >= int(vc["block"]) or int(vc["h"][1]) + 4 >= int(vc["block"]) or int(vc["w"][0]) < 3 or int(vc["h"][0]) < 3:
			bad.append("mining.json: a vault must be at least 3 by 3 and fit its block with a margin")
		if int(vc["from"]) < 0 or int(vc["from"]) > max_y or float(vc["chance"]) < 0.0 or float(vc["chance"]) > 1.0 or float(vc["unique_chance"]) < 0.0 or float(vc["unique_chance"]) > 1.0:
			bad.append("mining.json: vaults.from must be within max_depth and the chances 0 to 1")
		if int(vc["gold"][0]) < 0 or int(vc["gold"][1]) < int(vc["gold"][0]) or int(vc["items"]) < 0 or float(vc["boost"]) <= 0.0:
			bad.append("mining.json: vaults gold must be [min, max] from 0, items 0 or more and boost above 0")
	# the styles of a world laid out by its seed (delve_gen)
	for pair in [["caves", cv], ["mouths", mo]]:
		var styles: Variant = (pair[1] as Dictionary).get("styles")
		if typeof(styles) != TYPE_DICTIONARY or (styles as Dictionary).is_empty():
			bad.append("mining.json: %s.styles is missing" % pair[0])
			continue
		for s in styles:
			var st: Dictionary = styles[s]
			var good := float(st.get("weight", 0)) > 0.0 and float(st.get("step", 0)) > 0.0 and float(st.get("step", 9)) < 1.8
			for k in ["circles", "radius"]:
				var v: Variant = st.get(k)
				good = good and typeof(v) == TYPE_ARRAY and (v as Array).size() == 2 and float(v[0]) >= 1.0 and float(v[1]) >= float(v[0])
			if good and str(pair[0]) == "caves" and float(st["radius"][1]) * 2.0 + 2.0 >= float(cv.get("block", 0)):
				good = false
			if not good:
				bad.append("mining.json: %s.styles.%s needs a weight, circles and radius [min, max] from 1, a step above 0 and under 1.8 (each hole meets the last), and holes that fit the block" % [pair[0], s])
	var shapes: Variant = vc.get("shapes")
	if typeof(shapes) != TYPE_DICTIONARY or (shapes as Dictionary).is_empty():
		bad.append("mining.json: vaults.shapes is missing")
	else:
		for s in shapes:
			if str(s) not in ["hall", "pillars", "cross"] or float(shapes[s]) <= 0.0:
				bad.append("mining.json: vaults.shapes has '%s' (hall, pillars or cross, with a weight above 0)" % s)
	# finds and uniques
	for row in dat["finds"]:
		var id := str(row.get("id", ""))
		if str(row.get("kind", "")) not in ["material", "item", "cache", "relic"]:
			bad.append("mining.json: find '%s' has an unknown kind" % id)
			continue
		if int(row.get("from", -1)) < 0 or int(row.get("to", -1)) < int(row.get("from", 0)) or int(row.get("to", 0)) > max_y or float(row.get("chance", -1.0)) < 0.0 or float(row.get("chance", 2.0)) > 1.0:
			bad.append("mining.json: find '%s' needs a depth band within max_depth and a chance 0 to 1" % id)
		if row.has("material"):
			if not GameMaterials.has(str(row["material"])):
				bad.append("mining.json: find '%s' names the unknown material '%s'" % [id, row["material"]])
			dropped[str(row["material"])] = "find"
		for it in row.get("items", []):
			if GameItems.item_def(str(it)).is_empty():
				bad.append("mining.json: find '%s' names the unknown item '%s'" % [id, it])
		if str(row["kind"]) == "item" and (row.get("items", []) as Array).is_empty():
			bad.append("mining.json: find '%s' gives no items" % id)
	for u in dat["uniques"]:
		var it := GameItems.item_def(str(u.get("id", "")))
		if it.is_empty() or not bool(it.get("unique", false)) or str(it.get("shop", "")) != "":
			bad.append("mining.json: the deep unique '%s' must be a unique item that no shop sells" % u.get("id", ""))
		if int(u.get("min_depth", -1)) < 0 or int(u.get("min_depth", 0)) > max_y:
			bad.append("mining.json: the deep unique '%s' needs a min_depth within max_depth" % u.get("id", ""))
	# every gem the materials list has is found somewhere, made into something and bought somewhere
	for m in GameMaterials.with_tag("jewel"):
		if not dropped.has(str(m)):
			bad.append("mining.json: the gem '%s' is found nowhere underground (add it to minerals or finds)" % m)
		var used := false
		for iid in GameData.items:
			if str(GameData.items[iid].get("material", "")) == str(m):
				used = true
		if not used:
			bad.append("mining.json: the gem '%s' is made into no item" % m)
		var bought := false
		for s in GameShops.data()["shops"]:
			var buys: Dictionary = s.get("buys", {})
			if str(m) in buys.get("materials", []) or (buys.get("material_tags", []) as Array).any(func(t): return t in GameMaterials.tags_of(str(m))) or bool(buys.get("all", false)):
				bought = true
		if not bought:
			bad.append("mining.json: no shop buys the gem '%s'" % m)
	# the look: a vein for every ore and mineral, full glyphs for the cells, the text
	var look: Dictionary = dat["look"]
	for m in dropped:
		if dropped[m] in ["ore", "mineral"] and not look.get("veins", {}).has(m):
			bad.append("mining.json: look.veins has no colour for '%s'" % m)
	for k in ["mine_rock", "mine_floor", "cave_floor", "vault_floor", "vault_wall", "stalagmite", "pool", "chest", "chest_open", "ladder_up", "ladder_down", "ladder", "mine_exit", "mine_head", "mine_adit", "cave_mouth"]:
		if not look.get("glyphs", {}).has(k):
			bad.append("mining.json: look.glyphs has no '%s'" % k)
	for k in OPEN_KINDS + SOLID_NATURAL + ["mine_rock", "vault_wall", "chest_open"]:
		var g: Dictionary = glyphs().get(k, {})
		for row in g.get("rows", []):
			if "." in str(row):
				bad.append("mining.json: the cell '%s' is a whole tile, so its glyph may not be clear anywhere" % k)
				break
	for k in ["opened_shaft", "opened_adit", "cannot_ground", "cannot_town", "cannot_sign", "cannot_close", "cannot_many", "cannot_cost", "cannot_landmark", "entered_mine", "entered_cave", "left", "hauled", "cart_full", "lease", "open_already", "solid", "mineral", "kind_seam", "kind_geode", "rich", "cave", "cave_pool", "vault", "age_n", "age_0", "mouth", "mouth_open", "beast", "found_mouth", "found_far_mouth", "found_far_mouth_hill", "find_material", "find_item", "find_cache", "find_relic", "find_unique", "chest", "chest_empty", "climbed_down", "climbed_up", "no_way_up", "ladder_hint", "exit_hint", "nothing", "status", "veins", "no_veins", "not_in_mine", "fight"]:
		if not dat["delve_text"].has(k):
			bad.append("mining.json: delve_text.%s is missing" % k)
	return bad
