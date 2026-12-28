## What stands in a town of the open world: a building for each of its services behind the door the heir uses, the family
## house in the home town, and a few plain houses. A building is a body of tiles that blocks a walker as a tree does
## (GamePath's ground asks `blocks`); its door is the tile in front of its bottom middle, which is the service's own door
## tile in GameSpaces. Pure functions of the data and the place: no dice, nothing saved. Data: data/world/towns.json.
class_name GameTown
extends RefCounted

const PATH := "res://data/world/towns.json"

static var _cache: Dictionary = {}
static var _all: Array = []
static var _index: Dictionary = {}   # "x,z" -> index into _all, for each tile of a body
static var _far: Dictionary = {}     # a far town's place id -> its {rect: Rect2i (its ground), buildings: Array} (GameFarPlaces; runtime, never saved)
static var _far_index: Dictionary = {}   # GameWorldGen.tile_key of a tile of a far body -> the building
static var _streets: Dictionary = {}     # GameWorldGen.tile_key -> true: a planned town's streets, squares and lanes (GameTownPlan; none for the authored towns)
static var _own: Dictionary = {}      # the family's settlements (GameSettle.sync; runtime, never saved): place id -> {rect, buildings, lanes (Vector2i -> true), mark}
static var _own_index: Dictionary = {}   # GameWorldGen.tile_key of a tile of one of their bodies -> the building
static var _far_streets: Dictionary = {} # a far town's place id -> [tile keys of its streets]


static func data() -> Dictionary:
	if _cache.is_empty():
		_cache = GameData.load_json(PATH)
		_all = []
		_index = {}
	return _cache


static func setting(key: String) -> Variant:
	return data()["settings"][key]


## The towns that have buildings: the places of the town type (the ones with cleared ground round their anchor).
static func towns() -> Array:
	var out: Array = []
	for a in GameWorldGen.anchors():
		if str(a["type"]) == "town" and int(a["radius"]) > 0:
			out.append(str(a["id"]))
	return out


## Every building of every town: {id, kind, place, x, z, w, h, door (Vector2i, the tile in front of it), style}. `kind` is a
## service's name (forge, temple, store, tavern, board, black_market), "family" or "house".
static func all() -> Array:
	GameTownPlan.sync()
	if _all.is_empty():
		_build()
	return _all


## Lets the home towns' buildings go, to be raised again (the towns were laid out again: GameTownPlan). The far towns stay.
static func reset_layout() -> void:
	_all = []
	_index = {}
	var keep := {}
	for place in _far_streets:
		for k in _far_streets[place]:
			keep[k] = true
	_streets = keep


## Whether a tile is a street, square, lane or doorstep of a planned town (a game with town plans: GameTownPlan, home or far), the passage
## of one of its gates or the way out of a gate to its road. GameRoads.on_road takes it for a road (drawn as one, walked at a road's pace).
## Never for the authored towns (an old save's), nor for a far town not raised yet.
static func street_at(x: int, z: int) -> bool:
	if _streets.is_empty() and (not GameTownPlan.active() or not _all.is_empty()):
		return false
	all()
	return _streets.has(GameWorldGen.tile_key(x, z))


static func buildings(place_id: String) -> Array:
	if _far.has(place_id):
		return _far[place_id]["buildings"]
	if _own.has(place_id):
		return _own[place_id]["buildings"]
	var out: Array = []
	for b in all():
		if str(b["place"]) == place_id:
			out.append(b)
	return out


## The size in tiles (w, h) of a building of `kind`: `sizes` in towns.json, else the default `w` by `h`. Buildings differ in size,
## a hut being small and a temple or the family house large; the door is always the tile in front of the bottom middle.
static func size_of(kind: String) -> Vector2i:
	var sizes: Dictionary = data().get("sizes", {})
	if sizes.has(kind):
		return Vector2i(int(sizes[kind][0]), int(sizes[kind][1]))
	return Vector2i(int(setting("w")), int(setting("h")))


static func _build() -> void:
	var home := str(GameData.world["start"])
	for place in towns():
		if _build_planned(place):
			continue
		var a := GameWorldGen.anchor(place)
		var ax := int(a["x"])
		var az := int(a["z"])
		var n := 0
		for id in GameSpaces.ids():
			var s := GameSpaces.space(id)
			if str(s.get("place", "")) != place or str(s["kind"]) != "interior" or str(s["parent"]) != GameSpaces.root_id() + "/" + place:
				continue
			var kind := str(s.get("service", ""))
			if kind == "":
				kind = "family" if place == home and str(s.get("layout", "")) == str(GameSpaces.data()["house"]["id"]) else ""
			if kind == "":
				continue
			var door := Vector2i(int(s["door"]["x"]), int(s["door"]["z"]))
			var size := size_of(kind)
			_add(place, kind, door.x - (size.x - 1) / 2, door.y - size.y, size.x, size.y, door, n)
			n += 1
		for off in data()["houses"]:
			var x := ax + int(off[0])
			var z := az + int(off[1])
			var w := int(off[2]) if off.size() > 2 else int(setting("w"))
			var h := int(off[3]) if off.size() > 3 else int(setting("h"))
			_add(place, "house", x, z, w, h, Vector2i(x + (w - 1) / 2, z + h), n)
			n += 1


## A home town of a game founded with town plans: each building where its town's plan puts it (services, the family house, the houses).
## False for an authored town (an old save's, or one whose plan found no room: it keeps the authored layout).
static func _build_planned(place: String) -> bool:
	var plan := GameTownPlan.home(place)
	if plan.is_empty():
		return false
	var a := GameWorldGen.anchor(place)
	var ax := int(a["x"])
	var az := int(a["z"])
	var n := 0
	for b in plan["buildings"]:
		var dr: Vector2i = b["door"]
		_add(place, str(b["kind"]), ax + int(b["x"]), az + int(b["z"]), int(b["w"]), int(b["h"]), Vector2i(ax + dr.x, az + dr.y), n)
		n += 1
	for t in plan["streets"] + plan["approach"]:
		var c: Vector2i = t
		_streets[GameWorldGen.tile_key(ax + c.x, az + c.y)] = true
	return true


static func _add(place: String, kind: String, x: int, z: int, w: int, h: int, door: Vector2i, n: int) -> void:
	var b := {"id": "%s/%s%d" % [place, kind, n], "kind": kind, "place": place, "x": x, "z": z, "w": w, "h": h, "door": door,
		"style": absi(hash("%s:%d" % [place, n])) % int(setting("styles"))}
	for dz in h:
		for dx in w:
			_index["%d,%d" % [x + dx, z + dz]] = _all.size()
	_all.append(b)


## Whether a tile is inside a building (a walker cannot stand there).
static func blocks(x: int, z: int) -> bool:
	all()
	return _index.has("%d,%d" % [x, z]) or (not _far_index.is_empty() and _far_index.has(GameWorldGen.tile_key(x, z))) or (not _own_index.is_empty() and _own_index.has(GameWorldGen.tile_key(x, z)))


## The building a tile is inside, or {}.
static func at(x: int, z: int) -> Dictionary:
	all()
	var i: Variant = _index.get("%d,%d" % [x, z])
	if i != null:
		return _all[int(i)]
	if not _far_index.is_empty() and _far_index.has(GameWorldGen.tile_key(x, z)):
		return _far_index[GameWorldGen.tile_key(x, z)]
	return _own_index.get(GameWorldGen.tile_key(x, z), {}) if not _own_index.is_empty() else {}


## The buildings with a tile inside the rectangle (tiles; position and size), the far towns' and the family's settlements' too.
static func in_rect(rect: Rect2i) -> Array:
	var out: Array = []
	for b in all():
		if Rect2i(int(b["x"]), int(b["z"]), int(b["w"]), int(b["h"])).intersects(rect):
			out.append(b)
	for towns in [_far, _own]:
		for id in towns:
			var t: Dictionary = towns[id]
			if not (t["rect"] as Rect2i).intersects(rect):
				continue
			for b in t["buildings"]:
				if Rect2i(int(b["x"]), int(b["z"]), int(b["w"]), int(b["h"])).intersects(rect):
					out.append(b)
	return out


# ---------------------------------------------------------------- the towns of the far world

## Raises the buildings of a far town (GameFarPlaces): behind each door of `doors` (service name -> the door tile, the tile in front of the
## building's bottom middle, as an authored town's) the building of that service, and the plain houses at the offsets of towns.json round
## the anchor at (x, z). Returns the buildings, each as the authored ones are ({id, kind, place, x, z, w, h, door, style}). Runtime only:
## nothing saved, nothing in `all()`, `towns()` or the text game.
static func add_far(place: String, x: int, z: int, doors: Dictionary) -> Array:
	remove_far(place)
	var out: Array = []
	var n := 0
	for service in doors:
		var door: Vector2i = doors[service]
		var size := size_of(str(service))
		out.append(_far_building(place, str(service), door.x - (size.x - 1) / 2, door.y - size.y, size.x, size.y, door, n))
		n += 1
	for off in data()["houses"]:
		var hx := x + int(off[0])
		var hz := z + int(off[1])
		var w := int(off[2]) if off.size() > 2 else int(setting("w"))
		var h := int(off[3]) if off.size() > 3 else int(setting("h"))
		out.append(_far_building(place, "house", hx, hz, w, h, Vector2i(hx + (w - 1) / 2, hz + h), n))
		n += 1
	var rect := Rect2i()
	var first := true
	for b in out:
		var r := Rect2i(int(b["x"]), int(b["z"]), int(b["w"]), int(b["h"]))
		rect = r if first else rect.merge(r)
		first = false
		for dz in int(b["h"]):
			for dx in int(b["w"]):
				_far_index[GameWorldGen.tile_key(int(b["x"]) + dx, int(b["z"]) + dz)] = b
	_far[place] = {"rect": rect.grow(1), "buildings": out, "at": Vector2i(x, z)}
	return out


## Raises a planned far town (GameFarPlaces with town plans): every building of `plan` (GameTownPlan.make) round the anchor at (x, z), its
## streets as a planned home town's. Returns the buildings ({id, kind, place, x, z, w, h, door, style, far}). Runtime only.
static func add_far_plan(place: String, x: int, z: int, plan: Dictionary) -> Array:
	remove_far(place)
	var out: Array = []
	var n := 0
	for b in plan["buildings"]:
		var dr: Vector2i = b["door"]
		out.append(_far_building(place, str(b["kind"]), x + int(b["x"]), z + int(b["z"]), int(b["w"]), int(b["h"]), Vector2i(x + dr.x, z + dr.y), n))
		n += 1
	var rect := Rect2i(x, z, 1, 1)
	for b in out:
		rect = rect.merge(Rect2i(int(b["x"]), int(b["z"]), int(b["w"]), int(b["h"])))
		for dz in int(b["h"]):
			for dx in int(b["w"]):
				_far_index[GameWorldGen.tile_key(int(b["x"]) + dx, int(b["z"]) + dz)] = b
	var keys: Array = []
	for t in plan["streets"] + plan["approach"]:
		var c: Vector2i = t
		var k := GameWorldGen.tile_key(x + c.x, z + c.y)
		keys.append(k)
		_streets[k] = true
	_far_streets[place] = keys
	_far[place] = {"rect": rect.grow(1), "buildings": out, "at": Vector2i(x, z)}
	return out


static func _far_building(place: String, kind: String, x: int, z: int, w: int, h: int, door: Vector2i, n: int) -> Dictionary:
	return {"id": "%s/%s%d" % [place, kind, n], "kind": kind, "place": place, "x": x, "z": z, "w": w, "h": h, "door": door,
		"style": absi(hash("%s:%d" % [place, n])) % int(setting("styles")), "far": true}


## Takes a far town's buildings away again.
static func remove_far(place: String) -> void:
	if _far_streets.has(place):
		for k in _far_streets[place]:
			_streets.erase(k)
		_far_streets.erase(place)
	if not _far.has(place):
		return
	for b in _far[place]["buildings"]:
		for dz in int(b["h"]):
			for dx in int(b["w"]):
				_far_index.erase(GameWorldGen.tile_key(int(b["x"]) + dx, int(b["z"]) + dz))
	_far.erase(place)
	GameVillagers.forget(place)


## The far town's buildings (or []), and how many far towns stand now.
static func far_buildings(place: String) -> Array:
	return _far[place]["buildings"] if _far.has(place) else []


static func far_count() -> int:
	return _far.size()


static func far_ids() -> Array:
	return _far.keys()


## The middle of a town, of the home map or of the far world while it stands (GameWorldGen.NOWHERE for neither).
static func middle(place: String) -> Vector2i:
	if _far.has(place):
		return _far[place]["at"]
	var a := GameWorldGen.anchor(place)
	return GameWorldGen.NOWHERE if a.is_empty() else Vector2i(int(a["x"]), int(a["z"]))


# ---------------------------------------------------------------- the family's settlements

## What stands in a settlement of the family's (GameSettle.sync), in place of what stood there before: its buildings as the others are, with
## `own` true, and the worn ground of its lanes. `mark` is kept for whoever fills it, to know what it holds. Runtime only.
static func add_own(place: String, list: Array, lanes: Dictionary, mark: int) -> void:
	remove_own(place)
	var rect := Rect2i()
	for b in list:
		var r := Rect2i(int(b["x"]), int(b["z"]), int(b["w"]), int(b["h"]))
		rect = r if rect.size == Vector2i.ZERO else rect.merge(r)
		for dz in r.size.y:
			for dx in r.size.x:
				_own_index[GameWorldGen.tile_key(r.position.x + dx, r.position.y + dz)] = b
	_own[place] = {"rect": rect.grow(1), "buildings": list, "lanes": lanes, "mark": mark}


static func remove_own(place: String) -> void:
	for b in _own.get(place, {}).get("buildings", []):
		for dz in int(b["h"]):
			for dx in int(b["w"]):
				_own_index.erase(GameWorldGen.tile_key(int(b["x"]) + dx, int(b["z"]) + dz))
	_own.erase(place)


static func own_places() -> Array:
	return _own.keys()


static func own_count() -> int:
	return _own.size()


static func own_mark(place: String) -> int:
	return int(_own.get(place, {}).get("mark", 0))


static func own_at(x: int, z: int) -> bool:
	return not _own_index.is_empty() and _own_index.has(GameWorldGen.tile_key(x, z))


## Whether a settlement's ground lies near a rectangle of tiles (a chunk asks once before it asks for its lanes).
static func own_near(rect: Rect2i) -> bool:
	for id in _own:
		if (_own[id]["rect"] as Rect2i).grow(4).intersects(rect):
			return true
	return false


## Which of a lane tile's four neighbours are lane or doorstep too (N 1, E 2, S 4, W 8), -1 for a tile that is no lane.
static func own_lane(x: int, z: int) -> int:
	for id in _own:
		var lanes: Dictionary = _own[id]["lanes"]
		if not lanes.has(Vector2i(x, z)):
			continue
		var m := 0
		var bit := 1
		for o in [Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0)]:
			if lanes.has(Vector2i(x, z) + o):
				m |= bit
			bit <<= 1
		return m
	return -1


static func clear_far() -> void:
	for place in _far_streets:
		for k in _far_streets[place]:
			_streets.erase(k)
	_far_streets = {}
	_far = {}
	_far_index = {}


static func validate() -> Array:
	var bad: Array = []
	var dat := data()
	for k in ["settings", "houses"]:
		if not dat.has(k):
			bad.append("towns.json: %s is missing" % k)
	if not bad.is_empty():
		return bad
	var s: Dictionary = dat["settings"]
	for k in ["w", "h", "max_reach", "styles"]:
		if not s.has(k):
			bad.append("towns.json: settings.%s is missing" % k)
	if not bad.is_empty():
		return bad
	if int(s["w"]) < 1 or int(s["h"]) < 1 or int(s["styles"]) < 1:
		bad.append("towns.json: w, h and styles are at least 1")
	var biggest := int(s.get("max_size", 6))
	for off in dat["houses"]:
		if typeof(off) != TYPE_ARRAY or (off.size() != 2 and off.size() != 4):
			bad.append("towns.json: a house is [dx, dz] or [dx, dz, w, h]")
		elif off.size() == 4 and (int(off[2]) < 1 or int(off[3]) < 1 or int(off[2]) > biggest or int(off[3]) > biggest):
			bad.append("towns.json: a house of %d by %d is not between 1 and %d tiles a side" % [int(off[2]), int(off[3]), biggest])
	var sizes: Dictionary = dat.get("sizes", {})
	for k in sizes:
		var sz: Variant = sizes[k]
		if typeof(sz) != TYPE_ARRAY or sz.size() != 2 or int(sz[0]) < 1 or int(sz[1]) < 1 or int(sz[0]) > biggest or int(sz[1]) > biggest:
			bad.append("towns.json: sizes.%s is [w, h], each 1 to %d" % [k, biggest])
	if not bad.is_empty():
		return bad
	_all = []
	_index = {}
	_build()
	var taken := {}
	var doors := {}
	for place in towns():
		var a := GameWorldGen.anchor(place)
		doors["%d,%d" % [int(a["x"]), int(a["z"])]] = "the anchor of " + place
	for b in _all:
		doors["%d,%d" % [int(b["door"].x), int(b["door"].y)]] = str(b["id"]) + "'s door"
	for b in _all:
		var a := GameWorldGen.anchor(str(b["place"]))
		for dz in int(b["h"]):
			for dx in int(b["w"]):
				var x := int(b["x"]) + dx
				var z := int(b["z"]) + dz
				var key := "%d,%d" % [x, z]
				if taken.has(key):
					bad.append("towns.json: %s and %s share the tile %s" % [b["id"], taken[key], key])
				taken[key] = str(b["id"])
				if doors.has(key):
					bad.append("towns.json: %s stands on %s" % [b["id"], doors[key]])
				if Vector2(x - int(a["x"]), z - int(a["z"])).length() > float(s["max_reach"]):
					bad.append("towns.json: %s reaches past max_reach of the anchor of %s" % [b["id"], b["place"]])
	return bad
