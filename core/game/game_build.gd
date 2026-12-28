## Building and placement rules (roadmap item 50). The family house is the first base: the family may build only inside a
## claim round the home town (data/world/building.json `base_place`), which grows with every level bought in the house.
## A piece (wall, floor, road, door: the kinds GamePath walks) goes in one cell of the surface (layer y = -1) or of dug ground
## (y = 0 and down) and is paid for from the family's stores and the heir's gold. What can stand where: one piece to a
## cell; nothing on a tree or rock outcrop; level ground (`max_slope`); over water only a floor or road, as a bridge that
## reaches the shore within `max_span` tiles; a door only between two walls; underground only in dug ground. A wall cannot
## be taken away while a door hangs on it, nor a plank while another rests on it. A room is a region shut in by walls and
## doors (four-way, as GamePath never cuts a corner), no bigger than `max_room_area`.
## The built pieces are `GameDynasty.built` ({"x,y,z": kind}, saved only when not empty, loaded clean) and are what
## `GamePath.world_ground` uses by default, so building changes how creatures walk. Nothing is random and the autopilot
## never builds.
class_name GameBuild
extends RefCounted

const PATH := "res://data/world/building.json"
const SURFACE := -1
const DIRS4 := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]

static var _cache: Dictionary = {}


static func data() -> Dictionary:
	if _cache.is_empty():
		_cache = GameData.load_json(PATH)
	return _cache


static func setting(key: String) -> Variant:
	return data()["settings"][key]


static func pieces() -> Dictionary:
	return data()["pieces"]


static func text(key: String, vals: Dictionary = {}) -> String:
	return GameText.fill(str(data()["text"][key]), vals)


# ---------------------------------------------------------------- the base

## The family's ground to build on: the homestead plot beside the home town (GameWorldGen.plots; the town's own ground is taken by
## its buildings), or the town's anchor where there is no plot.
static func base() -> Dictionary:
	var plot := GameWorldGen.plot(str(setting("base_place")))
	return plot if not plot.is_empty() else GameWorldGen.anchor(str(setting("base_place")))


## How far from the home town the family may build: the base radius and more for each level bought in the house.
static func claim_radius(d: GameDynasty) -> float:
	var levels := 0
	for track in GameHouse.TRACKS:
		levels += GameHouse.level(d, track)
	return float(setting("base_radius")) + float(setting("radius_per_house_level")) * float(levels)


static func in_claim(d: GameDynasty, x: int, z: int) -> bool:
	var b := base()
	if b.is_empty():
		return false
	return Vector2(float(x), float(z)).distance_to(Vector2(float(b["x"]), float(b["z"]))) <= claim_radius(d)


# ---------------------------------------------------------------- what is built

static func key(x: int, y: int, z: int) -> String:
	return "%d,%d,%d" % [x, y, z]


static func kind_at(d: GameDynasty, x: int, y: int, z: int) -> String:
	return str(d.built.get(key(x, y, z), ""))


static func count(d: GameDynasty) -> int:
	return d.built.size()


## A saved key "x,y,z" as a cell, or null when it is not one.
static func parse(k: String) -> Variant:
	var parts := k.split(",")
	if parts.size() != 3:
		return null
	for p in parts:
		if not p.is_valid_int():
			return null
	return Vector3i(int(parts[0]), int(parts[1]), int(parts[2]))


# ---------------------------------------------------------------- rules

## Why a piece cannot be built in a cell, or "" when it can. Nothing is spent or changed.
## `timber` names the wood or planks to pay a listed wood in ("" draws on the stores: the listed wood, then planks, then any wood; GameWoods.pay).
static func check(d: GameDynasty, kind: String, x: int, y: int, z: int, timber: String = "") -> String:
	if not pieces().has(kind):
		return text("unknown", {"kind": kind})
	var p: Dictionary = pieces()[kind]
	var piece := str(p["name"]).to_lower()
	var is_roof := bool(p.get("roof", false))
	if y < (top_y() - 1 if is_roof else top_y()) or y > int(GameMine.setting("max_depth")):
		return text("out_of_range")
	if is_roof and y >= SURFACE:
		return text("roof_low")
	if not GameWorldGen.in_world(x, z):
		return text("off_map")
	if not in_claim(d, x, z):
		return text("outside_claim", {"radius": int(claim_radius(d)), "place": str(base()["name"])})
	if d.built.has(key(x, y, z)) and not (bool(p.get("inside", false)) and y < SURFACE and kind_at(d, x, y, z) == "floor"):
		return text("occupied")
	if bool(p.get("stairs", false)):
		if y > SURFACE:
			return text("stairs_ground")
		if y == top_y():
			return text("stairs_top")
	if y < SURFACE:
		if not supported(d, x, y, z):
			return text("needs_support")
	elif y == SURFACE:
		var surf: Callable = GamePath.world_ground(d)["surface"]
		var info: Dictionary = surf.call(x, z)
		if bool(info["water"]):
			if not bool(p["over_water"]):
				return text("water", {"piece": piece})
			if not _bridge_ok(d, surf, x, z):
				return text("span", {"span": int(setting("max_span"))})
		else:
			if bool(info["block"]):
				return text("in_the_way")
			for dir in DIRS4:
				var n: Dictionary = surf.call(x + dir.x, z + dir.y)
				if n.is_empty() or bool(n["water"]):
					continue
				if absi(int(n["h"]) - int(info["h"])) > int(p["max_slope"]):
					return text("slope", {"piece": piece})
	elif not GameMine.is_dug(d, GameWorldGen.MINE_SITE, x, y, z):
		return text("undug")
	if bool(p["needs_frame"]) and not _framed(d, x, y, z, ""):
		return text("needs_frame")
	if bool(p.get("inside", false)) and room_at(d, x, z, y).is_empty():
		return text("needs_room", {"piece": piece})
	return _cost_problem(d, p, timber)


## What a piece costs this family: its listed cost, less for a calling that builds cheaply (`build_cost_mult`; each
## material at least 1 of what it was, and the gold at least 1 when the piece takes any). Exactly the list with no calling.
static func cost_of(d: GameDynasty, p: Dictionary) -> Dictionary:
	if GameCreative.free_building(d):
		return {"cost": {}, "gold": 0}   # a creative house that builds for free (and so is refunded nothing)
	var m := GameSubclass.perk(d.heir, "build_cost_mult")
	var cost := {}
	for k in p["cost"]:
		cost[k] = maxi(1, int(round(float(p["cost"][k]) * m)))
	var gold := int(p["gold"])
	if gold > 0:
		gold = maxi(1, int(round(float(gold) * m)))
	return {"cost": cost, "gold": gold}


static func _cost_problem(d: GameDynasty, p: Dictionary, timber: String = "") -> String:
	var c := cost_of(d, p)
	var paid := GameWoods.pay(d, c["cost"], timber)
	if not bool(paid["ok"]):
		return text("missing", {"material": GameMaterials.name_of(str(paid["material"])).to_lower(), "need": int(paid["need"]), "have": int(paid["have"])})
	for m in c["cost"]:
		if GameWoods.is_timber(str(m)):
			continue   # the wood is paid as GameWoods.pay found
		if GameCraft.have(d, str(m)) < int(c["cost"][m]):
			return text("missing", {"material": GameMaterials.name_of(str(m)).to_lower(), "need": int(c["cost"][m]), "have": GameCraft.have(d, str(m))})
	if int(c["gold"]) > d.heir.gold:
		return text("gold", {"need": int(c["gold"])})
	return ""


## The highest layer a piece may stand on: the surface plus `max_storeys` storeys above it.
static func top_y() -> int:
	return SURFACE - int(setting("max_storeys"))


## Whether a storey cell (y above the surface) is held up: on the ground floor by a wall or stairs below it or by standing over
## a room; higher up by a wall, floor or stairs on the storey below. `rooms` may be passed (a set of Vector2i) to avoid refilling.
static func supported(d: GameDynasty, x: int, y: int, z: int, room_cells: Variant = null) -> bool:
	var below := kind_at(d, x, y + 1, z)
	if y + 1 == SURFACE:
		if below in setting("ground_bearers"):
			return true
		if room_cells != null:
			return (room_cells as Dictionary).has(Vector2i(x, z))
		return not room_at(d, x, z).is_empty()
	return below in setting("upper_bearers")


static func _room_set(d: GameDynasty) -> Dictionary:
	var out := {}
	for r in rooms(d):
		for c in r["cells"]:
			out[c] = true
	return out


## Whether every storey piece is still held up, as the pieces stand.
static func all_supported(d: GameDynasty) -> bool:
	var set: Variant = null
	for k in d.built:
		var c: Variant = parse(str(k))
		if c != null and (c as Vector3i).y < SURFACE:
			if set == null:
				set = _room_set(d)
			if not supported(d, c.x, c.y, c.z, set):
				return false
	return true


## Whether a cell has a wall on each of two opposite sides (a door's frame), not counting the cell `ignore`.
static func _framed(d: GameDynasty, x: int, y: int, z: int, ignore: String) -> bool:
	for pair in [[Vector2i(1, 0), Vector2i(-1, 0)], [Vector2i(0, 1), Vector2i(0, -1)]]:
		var both := true
		for dir in pair:
			var k := key(x + dir.x, y, z + dir.y)
			if k == ignore or str(d.built.get(k, "")) != "wall":
				both = false
		if both:
			return true
	return false


## Whether a bridge piece over water at (x, z) is joined to the shore by built pieces over water, within `max_span` tiles.
static func _bridge_ok(d: GameDynasty, surf: Callable, x: int, z: int) -> bool:
	var seen := {Vector2i(x, z): true}
	var frontier: Array = [Vector2i(x, z)]
	for depth in range(1, int(setting("max_span")) + 1):
		var next: Array = []
		for c in frontier:
			for dir in DIRS4:
				var n: Vector2i = c + dir
				var info: Dictionary = surf.call(n.x, n.y)
				if info.is_empty() or seen.has(n):
					continue
				if not bool(info["water"]):
					return true
				if d.built.has(key(n.x, SURFACE, n.y)):
					seen[n] = true
					next.append(n)
		frontier = next
	return false


# ---------------------------------------------------------------- building and taking down

## Builds a piece: {ok, text}. Spends its materials and gold only when it is built.
static func place(d: GameDynasty, kind: String, x: int, y: int, z: int, timber: String = "") -> Dictionary:
	var why := check(d, kind, x, y, z, timber)
	if why != "":
		return {"ok": false, "text": why}
	var p: Dictionary = pieces()[kind]
	var c := cost_of(d, p)
	var paid := GameWoods.pay(d, c["cost"], timber)
	for m in paid["cost"]:
		GameCraft.add_material(d, str(m), -int(paid["cost"][m]))
	d.heir.gold -= int(c["gold"])
	d.built[key(x, y, z)] = kind
	if str(paid["wood"]) != "" and str(paid["wood"]) != str(paid["listed"]):
		d.timber[key(x, y, z)] = str(paid["wood"])   # built of another wood: refunds, repairs and its sturdiness follow it
	else:
		d.timber.erase(key(x, y, z))
	var said := text("placed", {"piece": str(p["name"]).to_lower()})
	var saved := GameCompanionJobs.save_on(d, key(x, y, z), kind, paid["cost"])   # a companion on the build job makes it go further
	if int(saved["n"]) > 0:
		said += " " + str(saved["text"])
	return {"ok": true, "text": said, "saved": int(saved["n"])}


## A whole house in one go, of any size the family chooses (`house_sizes` in building.json lists the sizes the screen offers; any size
## from 3 by 3 up works): a ring of walls `w` by `h` tiles with the door in the bottom-middle of the south wall (at `door_x`,
## `door_z`, the tile in front of which the house stands), floor inside and a roof over all but the doorway. The pieces are the
## same ones one places by hand, in the order that lets each rest on the last (walls, door, floors, roof), each checked by `check`
## and paid for as it is placed: `house_plan` lists them, `house_cost` adds up what they cost, and `build_house` places them all
## or none (a piece that cannot go puts everything back, and says why).
static func house_plan(w: int, h: int, door_x: int, door_z: int, roof: bool = true) -> Array:
	var plan: Array = []
	var x0 := door_x - (w - 1) / 2
	var z0 := door_z - (h - 1)
	for x in w:
		for z in h:
			var ring := x == 0 or z == 0 or x == w - 1 or z == h - 1
			var at := Vector3i(x0 + x, SURFACE, z0 + z)
			if ring and not (z == h - 1 and x0 + x == door_x):
				plan.append({"kind": "wall", "at": at})
	plan.append({"kind": "door", "at": Vector3i(door_x, SURFACE, door_z)})
	for x in range(1, w - 1):
		for z in range(1, h - 1):
			plan.append({"kind": "floor", "at": Vector3i(x0 + x, SURFACE, z0 + z)})
	if roof:
		for x in w:
			for z in h:
				if not (z == h - 1 and x0 + x == door_x):
					plan.append({"kind": "roof", "at": Vector3i(x0 + x, SURFACE - 1, z0 + z)})
	return plan


## What a house of `w` by `h` costs: {materials: {id: n}, gold: n}.
static func house_cost(w: int, h: int, roof: bool = true) -> Dictionary:
	var mats := {}
	var gold := 0
	for step in house_plan(w, h, 0, 0, roof):
		var p: Dictionary = pieces()[str(step["kind"])]
		for m in p["cost"]:
			mats[m] = int(mats.get(m, 0)) + int(p["cost"][m])
		gold += int(p["gold"])
	return {"materials": mats, "gold": gold}


## Raises the house, or nothing: {ok, text, count}.
static func build_house(d: GameDynasty, w: int, h: int, door_x: int, door_z: int, roof: bool = true, timber: String = "") -> Dictionary:
	var biggest := 0
	for sz in setting("house_sizes"):
		biggest = maxi(biggest, maxi(int(sz[0]), int(sz[1])))
	biggest = maxi(biggest, 16)
	if w < 3 or h < 3 or w > biggest or h > biggest:
		return {"ok": false, "text": text("house_size", {"max": biggest}), "count": 0}
	var built_before: Dictionary = d.built.duplicate()
	var timber_before: Dictionary = d.timber.duplicate()
	var stores_before: Dictionary = d.stores.duplicate(true)
	var gold_before: int = d.heir.gold
	var count := 0
	var saved := 0
	for step in house_plan(w, h, door_x, door_z, roof):
		var at: Vector3i = step["at"]
		var out := place(d, str(step["kind"]), at.x, at.y, at.z, timber)
		if not bool(out["ok"]):
			d.built = built_before
			d.timber = timber_before
			d.stores = stores_before
			d.heir.gold = gold_before
			return {"ok": false, "text": text("house_failed", {"w": w, "h": h, "why": str(out["text"])}), "count": 0}
		count += 1
		saved += int(out["saved"])
	var said := text("house_built", {"w": w, "h": h, "count": count})
	if saved > 0:
		said += " " + text("house_saved", {"n": saved})
	return {"ok": true, "text": said, "count": count}


## Takes a piece down and gives back its `refund` share: {ok, text}.
static func remove(d: GameDynasty, x: int, y: int, z: int) -> Dictionary:
	var k := key(x, y, z)
	var kind := str(d.built.get(k, ""))
	if kind == "":
		return {"ok": false, "text": text("nothing")}
	var p: Dictionary = pieces()[kind]
	if kind == "wall":
		for dir in DIRS4:
			if kind_at(d, x + dir.x, y, z + dir.y) == "door" and not _framed(d, x + dir.x, y, z + dir.y, k):
				return {"ok": false, "text": text("hangs")}
	d.built.erase(k)
	var holds := all_supported(d)
	d.built[k] = kind
	if not holds:
		return {"ok": false, "text": text("bears")}
	if y == SURFACE:
		var surf: Callable = GamePath.world_ground(d)["surface"]
		if bool(surf.call(x, z)["water"]):
			d.built.erase(k)
			for dir in DIRS4:
				var n: Vector2i = Vector2i(x, z) + dir
				if d.built.has(key(n.x, SURFACE, n.y)) and bool(surf.call(n.x, n.y)["water"]) and not _bridge_ok(d, surf, n.x, n.y):
					d.built[k] = kind
					return {"ok": false, "text": text("bears")}
			d.built[k] = kind
	d.built.erase(k)
	d.damage.erase(k)
	var back: Array = []
	var paid := cost_of(d, p)   # the refund is a share of what this family paid, so a cheap builder cannot gain by pulling down
	var mats := GameWoods.as_paid(d, k, paid["cost"])   # in the wood it was built of
	d.timber.erase(k)
	for m in mats:
		var n := int(floor(float(mats[m]) * float(p["refund"])))
		if n > 0:
			GameCraft.add_material(d, str(m), n)
			back.append(GameMessages.text("life", "stock_units", {"n": int(n), "name": GameMaterials.name_of(str(m)).to_lower()}))
	var gold := int(floor(float(paid["gold"]) * float(p["refund"])))
	if gold > 0:
		d.heir.gold += gold
		back.append(GameMessages.text("life", "gold_plain", {"n": int(gold)}))
	if bool(p.get("inside", false)) and y < SURFACE:
		d.built[k] = "floor"   # furniture stood in place of the storey's floor; the floor is still there
	var piece := str(p["name"]).to_lower()
	if back.is_empty():
		return {"ok": true, "text": text("removed", {"piece": piece})}
	return {"ok": true, "text": text("removed_back", {"piece": piece, "back": ", ".join(back)})}


## Lets fall every storey piece (and door) left with nothing to hold it, again and again until what stands is held. Returns how
## many fell. Damage on them goes too.
static func collapse(d: GameDynasty) -> int:
	var n := 0
	var again := true
	while again:
		again = false
		var set: Variant = null
		for k in d.built.keys():
			var c: Variant = parse(str(k))
			if c == null:
				continue
			var fall := false
			if (c as Vector3i).y < SURFACE:
				if set == null:
					set = _room_set(d)
				fall = not supported(d, c.x, c.y, c.z, set)
			if not fall and str(d.built[k]) == "door" and not _framed(d, c.x, c.y, c.z, ""):
				fall = true
			if fall:
				d.built.erase(k)
				d.damage.erase(k)
				d.timber.erase(k)
				n += 1
				again = true
				set = null
	return n


# ---------------------------------------------------------------- rooms

## The rooms on the surface: regions shut in by walls and doors, no bigger than `max_room_area`, with no open water in them.
## Each is {cells: [Vector2i] sorted, area, doors: [Vector2i] sorted, sealed: true when it has no door}.
static func rooms(d: GameDynasty) -> Array:
	return rooms_on(d, SURFACE)


## The rooms on one layer: the surface (above) or a storey. On a storey a room is a region shut in by walls and doors whose every
## cell holds a floor, furniture or stairs (and so is held up). Each has `y`, and `roofed`: a `roof_covers` piece over every cell.
static func rooms_on(d: GameDynasty, y: int) -> Array:
	var cells := {}
	for k in d.built:
		var c: Variant = parse(str(k))
		if c != null and (c as Vector3i).y == y:
			cells[Vector2i(c.x, c.z)] = str(d.built[k])
	var out: Array = []
	if cells.is_empty():
		return out
	var lo := Vector2i(1000000, 1000000)
	var hi := Vector2i(-1000000, -1000000)
	for c in cells:
		lo = Vector2i(mini(lo.x, c.x), mini(lo.y, c.y))
		hi = Vector2i(maxi(hi.x, c.x), maxi(hi.y, c.y))
	lo -= Vector2i(1, 1)
	hi += Vector2i(1, 1)
	var surf: Callable = GamePath.world_ground(d)["surface"]
	var upper := y < SURFACE
	var seen := {}
	for x in range(lo.x, hi.x + 1):
		for z in range(lo.y, hi.y + 1):
			var start := Vector2i(x, z)
			if seen.has(start) or cells.get(start, "") in ["wall", "door"]:
				continue
			var region: Array = []
			var doors := {}
			var open := false
			var wet := false
			var stack: Array = [start]
			seen[start] = true
			while not stack.is_empty():
				var c: Vector2i = stack.pop_back()
				region.append(c)
				if c.x == lo.x or c.y == lo.y or c.x == hi.x or c.y == hi.y:
					open = true
				if upper:
					if not _floored(str(cells.get(c, ""))):
						open = true
				else:
					var info: Dictionary = surf.call(c.x, c.y)
					if not info.is_empty() and bool(info["water"]) and not cells.has(c):
						wet = true
				for dir in DIRS4:
					var n: Vector2i = c + dir
					if n.x < lo.x or n.y < lo.y or n.x > hi.x or n.y > hi.y:
						continue
					var kind := str(cells.get(n, ""))
					if kind == "door":
						doors[n] = true
					elif kind != "wall" and not seen.has(n):
						seen[n] = true
						stack.append(n)
			if open or wet or region.size() > int(setting("max_room_area")):
				continue
			region.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return a.x < b.x or (a.x == b.x and a.y < b.y))
			var door_list: Array = doors.keys()
			door_list.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return a.x < b.x or (a.x == b.x and a.y < b.y))
			var roofed := true
			for c in region:
				if not kind_at(d, c.x, y - 1, c.y) in setting("roof_covers") or d.damage.has(key(c.x, y - 1, c.y)):
					roofed = false
					break
			out.append({"cells": region, "area": region.size(), "doors": door_list, "sealed": door_list.is_empty(), "y": y, "roofed": roofed})
	return out


## Whether a storey cell holding `kind` has something to stand on: a floor, stairs or furniture.
static func _floored(kind: String) -> bool:
	if kind == "":
		return false
	var p: Dictionary = pieces().get(kind, {})
	return kind in ["floor", "stairs"] or bool(p.get("inside", false))


## Every room: the ground's, then each storey's.
static func rooms_all(d: GameDynasty) -> Array:
	var out: Array = rooms_on(d, SURFACE)
	for y in range(SURFACE - 1, top_y() - 1, -1):
		out.append_array(rooms_on(d, y))
	return out


## The room a surface tile is in, or {}.
static func room_at(d: GameDynasty, x: int, z: int, y: int = SURFACE) -> Dictionary:
	for r in rooms_on(d, y):
		if (r["cells"] as Array).has(Vector2i(x, z)):
			return r
	return {}


## What a room is: the first of `room_types` whose pieces stand in it and whose floor is big enough, as its data row, or {}.
static func room_type(d: GameDynasty, room: Dictionary) -> Dictionary:
	if room.is_empty():
		return {}
	var have := {}
	for c in room["cells"]:
		var kind := str(d.built.get(key(c.x, int(room.get("y", SURFACE)), c.y), ""))
		if kind != "":
			have[kind] = int(have.get(kind, 0)) + 1
	for t in data().get("room_types", []):
		if int(room["area"]) < int(t["min_area"]):
			continue
		var met := true
		for need in t["needs"]:
			if int(have.get(need, 0)) < int(t["needs"][need]):
				met = false
		if met:
			return t
	return {}


## What a room lets the heir do, from its type's `use` (a bedroom: rest): {kind, years, hint, type}, or {} when the tile is in no
## room or its room does nothing.
static func room_use(d: GameDynasty, x: int, z: int, y: int = SURFACE) -> Dictionary:
	var t := room_type(d, room_at(d, x, z, y))
	if t.is_empty() or not t.has("use"):
		return {}
	var out: Dictionary = (t["use"] as Dictionary).duplicate()
	out["type"] = str(t["id"])
	return out


## The places for creatures the family's kennels give: each kennel (a room that is a kennel, `places` in its row) up to
## `max_kennels` of them. 0 when nothing is built.
static func kennel_places(d: GameDynasty) -> int:
	if d.built.is_empty():
		return 0
	var per := 0
	for t in data().get("room_types", []):
		if str(t["id"]) == "kennel":
			per = int(t.get("places", 0))
	if per <= 0:
		return 0
	var n := 0
	for r in rooms_all(d):
		if str(room_type(d, r).get("id", "")) == "kennel":
			n += 1
	return mini(n, int(setting("max_kennels"))) * per


## "You are in a forge." for the room a tile is in, or "" outside any room.
static func room_line(d: GameDynasty, x: int, z: int, y: int = SURFACE) -> String:
	var r := room_at(d, x, z, y)
	if r.is_empty():
		return ""
	var roofed := bool(r["roofed"])
	var t := room_type(d, r)
	if t.is_empty():
		return text("in_plain_room_roofed" if roofed else "in_plain_room")
	return text("in_room_roofed" if roofed else "in_room", {"room": str(t["phrase"])})


static func describe(d: GameDynasty) -> String:
	return text("summary", {"pieces": count(d), "rooms": rooms_all(d).size()})


# ---------------------------------------------------------------- saving

## The saved pieces, checked: a "x,y,z" of whole numbers inside the world (and the ground that can be dug), a known kind.
static func load_state(v: Variant) -> Dictionary:
	var out := {}
	if typeof(v) != TYPE_DICTIONARY:
		return out
	for k in v:
		var c: Variant = parse(str(k))
		if c == null or typeof(v[k]) != TYPE_STRING or not pieces().has(str(v[k])):
			continue
		var cell: Vector3i = c
		if cell.y < top_y() or cell.y > int(GameMine.setting("max_depth")) or not GameWorldGen.in_world(cell.x, cell.z):
			continue
		out[key(cell.x, cell.y, cell.z)] = str(v[k])
	return out


# ---------------------------------------------------------------- the data

static func validate() -> Array:
	var bad: Array = []
	var dat: Dictionary = data()
	for k in ["settings", "pieces", "text"]:
		if not dat.has(k):
			bad.append("building.json: %s is missing" % k)
	if not bad.is_empty():
		return bad
	var s: Dictionary = dat["settings"]
	for k in ["base_place", "base_radius", "radius_per_house_level", "max_span", "max_room_area"]:
		if not s.has(k):
			bad.append("building.json: settings.%s is missing" % k)
	if not bad.is_empty():
		return bad
	var home := GameWorldGen.anchor(str(s["base_place"]))
	if home.is_empty():
		bad.append("building.json: base_place '%s' is not a place in the world" % s["base_place"])
	elif str(home["type"]) != "town":
		bad.append("building.json: the base should be a town (the family's home), not a %s" % home["type"])
	if float(s["base_radius"]) < 3.0 or float(s["radius_per_house_level"]) < 0.0:
		bad.append("building.json: base_radius must be at least 3 and radius_per_house_level 0 or more")
	for k in ["max_storeys", "ground_bearers", "upper_bearers", "roof_covers"]:
		if not s.has(k):
			bad.append("building.json: settings.%s is missing" % k)
	if not bad.is_empty():
		return bad
	if int(s["max_storeys"]) < 0 or int(s["max_storeys"]) > 8:
		bad.append("building.json: max_storeys must be 0 to 8")
	for list_key in ["ground_bearers", "upper_bearers", "roof_covers"]:
		for b in s[list_key]:
			if not dat["pieces"].has(b):
				bad.append("building.json: %s names '%s', which is not a piece" % [list_key, b])
	bad.append_array(GameRepair.validate())
	if int(s["max_span"]) < 1 or int(s["max_room_area"]) < 1:
		bad.append("building.json: max_span and max_room_area must be at least 1")
	for b in s["upper_bearers"] + s["ground_bearers"]:
		if dat["pieces"].has(b) and bool(dat["pieces"][b].get("roof", false)):
			bad.append("building.json: a roof (%s) cannot bear a storey" % b)
	var kinds: Dictionary = GamePath.data()["built"]
	for kind in kinds:
		if not dat["pieces"].has(kind):
			bad.append("building.json: GamePath walks a '%s' but nothing can build it" % kind)
	for id in dat["pieces"]:
		var p: Dictionary = dat["pieces"][id]
		if not kinds.has(id):
			bad.append("building.json: piece '%s' is not a kind GamePath knows" % id)
		for k in ["name", "cost", "gold", "refund", "max_slope", "over_water", "needs_frame"]:
			if not p.has(k):
				bad.append("building.json: piece '%s' has no %s" % [id, k])
		if not bad.is_empty():
			return bad
		for m in p["cost"]:
			if not GameMaterials.has(str(m)):
				bad.append("building.json: piece '%s' costs unknown material '%s'" % [id, m])
			elif int(p["cost"][m]) < 1:
				bad.append("building.json: piece '%s' costs a non-positive amount of %s" % [id, m])
		if p["cost"].is_empty() and int(p["gold"]) < 1:
			bad.append("building.json: piece '%s' costs nothing" % id)
		if float(p["refund"]) < 0.0 or float(p["refund"]) > 1.0:
			bad.append("building.json: piece '%s' refund must be 0 to 1" % id)
		if int(p["max_slope"]) < 0:
			bad.append("building.json: piece '%s' max_slope must be 0 or more" % id)
		if bool(p.get("stairs", false)) != bool(kinds.get(id, {}).get("stairs", false)):
			bad.append("building.json: piece '%s' and pathing.json disagree about whether it is stairs" % id)
		if bool(p.get("inside", false)) and not bool(kinds.get(id, {}).get("solid", false)):
			bad.append("building.json: furniture ('%s') must be solid in pathing.json" % id)
		if bool(p["over_water"]) and bool(kinds.get(id, {}).get("solid", false)):
			bad.append("building.json: a solid piece ('%s') cannot be a bridge" % id)
	var seen_types := {}
	for t in dat.get("room_types", []):
		for k in ["id", "name", "phrase", "needs", "min_area"]:
			if typeof(t) != TYPE_DICTIONARY or not t.has(k):
				bad.append("building.json: a room type has no %s" % k)
		if not bad.is_empty():
			return bad
		if seen_types.has(t["id"]):
			bad.append("building.json: room type '%s' is listed twice" % t["id"])
		seen_types[t["id"]] = true
		if t["needs"].is_empty() or int(t["min_area"]) < 1 or int(t["min_area"]) > int(s["max_room_area"]):
			bad.append("building.json: room type '%s' needs a piece and a size that fits max_room_area" % t["id"])
		for need in t["needs"]:
			if not dat["pieces"].has(need) or not bool(dat["pieces"][need].get("inside", false)):
				bad.append("building.json: room type '%s' needs '%s', which is not furniture" % [t["id"], need])
			elif int(t["needs"][need]) < 1:
				bad.append("building.json: room type '%s' needs a non-positive count of '%s'" % [t["id"], need])
	for t in dat.get("room_types", []):
		if t.has("use"):
			var u: Variant = t["use"]
			if typeof(u) != TYPE_DICTIONARY or not (u as Dictionary).has("kind") or not (u as Dictionary).has("hint"):
				bad.append("building.json: room type '%s' use needs a kind and a hint" % t["id"])
			elif not str(u["kind"]) in ["rest", "craft", "keep", "room"]:
				bad.append("building.json: room type '%s' use kind '%s' is not one the game knows" % [t["id"], u["kind"]])
			elif str(u["kind"]) == "room" and GameRooms.def(str(t["id"])).is_empty():
				bad.append("building.json: room type '%s' has the use 'room', but rooms.json has no row for it" % t["id"])
			elif str(u["kind"]) == "rest" and (not (u as Dictionary).has("years") or float(u["years"]) <= 0.0 or float(u["years"]) > 1.0):
				bad.append("building.json: room type '%s' rests for years above 0 and at most 1" % t["id"])
	if int(s.get("max_kennels", 0)) < 1:
		bad.append("building.json: settings.max_kennels must be at least 1")
	for t in dat.get("room_types", []):
		if t.has("places") and int(t["places"]) < 1:
			bad.append("building.json: room type '%s' places must be at least 1" % t["id"])
	for key_id in ["kennel_holds", "forge_lit", "nothing_to_use", "unknown", "out_of_range", "off_map", "outside_claim", "occupied", "water", "span", "in_the_way", "slope", "undug", "needs_frame", "needs_room", "needs_support", "stairs_ground", "stairs_top", "roof_low", "in_room", "in_room_roofed", "in_plain_room", "in_plain_room_roofed", "undamaged", "repaired", "repair_missing", "repair_gold", "damaged_piece", "ruined", "collapsed", "vandals_hit", "missing", "gold", "placed", "nothing", "hangs", "bears", "removed", "removed_back", "summary"]:
		if not dat["text"].has(key_id):
			bad.append("building.json: text.%s is missing" % key_id)
	return bad
