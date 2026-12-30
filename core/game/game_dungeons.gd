## What is in each dungeon (data/world/dungeons.json): rooms with roles (spaces.json), the creatures that live in each, the
## containers, traps and features placed by role, and what the heir has opened, sprung, used or killed (the dynasty's
## `dungeon_marks`, saved only once something is). Where things stand is a pure function of the dungeon's id (the same every
## game); who is met and what is found uses dice keyed on the seed, never the dynasty's. The sandbox asks (the Use action,
## stepping on a trap, a creature's contact); the rules of a life never do, so the autopilot and golden digests do not move.
## Run: godot --headless --path . -s res://tests/test_game_dungeons.gd
class_name GameDungeons
extends RefCounted

const PATH := "res://data/world/dungeons.json"
static var _cache: Dictionary = {}
static var _layouts: Dictionary = {}


static func data() -> Dictionary:
	if _cache.is_empty():
		_cache = GameData.load_json(PATH)
	return _cache


static func setting(key: String) -> Variant:
	return data()["settings"][key]


static func text(key: String, vals: Dictionary = {}) -> String:
	return GameText.fill(str(data()["text"][key]), vals)


## The dungeons that have contents: place ids.
static func dungeon_ids() -> Array:
	var out: Array = []
	for l in GameData.world["locations"]:
		if str(l["type"]) == "dungeon":
			out.append(str(l["id"]))
	return out


## What data/world/dungeons.json says of a dungeon's place, or for one of the far world what GameFarDungeons makes of its model's; {} for no dungeon.
static func row(place: String) -> Dictionary:
	var one: Variant = data()["dungeons"].get(place)
	if one != null:
		return one
	return GameFarDungeons.row_contents(place) if GameFarDungeons.is_far(place) else {}


## The place id of a dungeon's space id ("world/hollow_barrow" is "hollow_barrow"), "" for anything else.
static func place_of(space_id: String) -> String:
	if GameSpaces.kind(space_id) != "interior":
		return ""
	var p := str(GameSpaces.space(space_id).get("place", ""))
	return p if (data()["dungeons"].has(p) or GameFarDungeons.is_far(p)) and GameDungeonFloors.base(space_id) == "world/" + p else ""


static func is_dungeon(space_id: String) -> bool:
	return place_of(space_id) != ""


static func _key(x: int, z: int) -> String:
	return "%d,%d" % [x, z]


static func _hash(tags: Array) -> int:
	if GameDungeonPlan.active():   # a world laid out by its seed: the spots move with the seed too
		return absi(hash([GameDungeonPlan.seed_now()] + tags))
	return absi(hash(tags))


# ---------------------------------------------------------------- where things stand

## The layout of a dungeon, built once: {containers: [{id, room, role, x, z, kind, tier}], traps: [{id, room, x, z, kind}],
## foes: [{key, room, role, x, z}], boss: {key, room, x, z} or {}, locks: [{id, x, z, key, name, rooms: [from, to]}] (a door that
## stays shut until its key is used; a container that holds a key has `key` set), people: [{id, room, x, z, ...the data row}]
## (a prisoner, a hint-giver or a healer standing on a floor cell), features: [{id, room, x, z, prop, kind, name, ...}],
## solid: {"x,z": true} (cells the heir cannot stand on) and reserved: {"x,z": true}}.
static func layout(space_id: String) -> Dictionary:
	var place := place_of(space_id)
	if place == "":
		return {}
	var ck := GameDungeonPlan.context_of(space_id)
	if _layouts.has(ck):
		return _layouts[ck]
	var cells := GameInterior.cells(space_id)
	var out := {"containers": [], "traps": [], "foes": [], "boss": {}, "features": [], "locks": [], "people": [], "solid": {}, "reserved": {}}
	if _layouts.has(ck):   # (made as its floor was laid out: GameFarFinds.done)
		return _layouts[ck]
	var near_door := near_doors(cells)
	var on_floor := GameDungeonFloors.floor_of(space_id)
	for room in GameSpaces.rooms(space_id):
		var rid := str(room["id"])
		var role := str(room.get("role", ""))
		var rect: Array = room["rect"]
		var floor_cells: Array = []
		for dz in int(rect[3]):
			for dx in int(rect[2]):
				var x := int(rect[0]) + dx
				var z := int(rect[1]) + dz
				if str(cells.get(_key(x, z), "")) == "floor":
					floor_cells.append(Vector2i(x, z))
		var table := GameDungeonFloors.contents(place, role)
		# features sit at the head of the room (the middle of its north row)
		var head := Vector2i(int(rect[0]) + int(rect[2]) / 2, int(rect[1]))
		var fi := 0
		for f in table.get("features", []):
			var spot := head + Vector2i(fi, 0)
			if cells.get(_key(spot.x, spot.y), "") == "floor" and not near_door.has(_key(spot.x, spot.y)) and _try_solid(cells, out, spot):
				out["features"].append({"id": "%s#f%d" % [rid, fi], "room": rid, "x": spot.x, "z": spot.y, "prop": str(f["prop"]), "kind": str(f["kind"]), "name": str(f["name"]), "text": str(f["text"]), "effect": str(f.get("effect", "")), "pct": float(f.get("pct", 0.0)), "spent": str(f.get("spent", ""))})
			fi += 1
		# containers: against a wall, away from doors, never blocking the way
		var edge: Array = floor_cells.filter(func(c): return _against_wall(cells, c) and not near_door.has(_key(c.x, c.y)) and not out["reserved"].has(_key(c.x, c.y)))
		edge.sort_custom(func(a, b): return _hash([place, rid, "box", a.x, a.y]) < _hash([place, rid, "box", b.x, b.y]))
		# the people of the room stand on a floor cell away from the doors
		for pspec in row(place).get("people", []):
			if str(pspec["room"]) != rid:
				continue
			var spots_p: Array = floor_cells.filter(func(c): return not near_door.has(_key(c.x, c.y)) and not out["reserved"].has(_key(c.x, c.y)))
			spots_p.sort_custom(func(a, b): return _hash([place, rid, "person", a.x, a.y]) < _hash([place, rid, "person", b.x, b.y]))
			for c in spots_p:
				if _try_solid(cells, out, c):
					var row: Dictionary = pspec.duplicate(true)
					row["room"] = rid
					row["x"] = c.x
					row["z"] = c.y
					out["people"].append(row)
					break
		# a key lies in a container of its room (placed first, so no other container takes its spot)
		for kspec in row(place).get("keys", []):
			if GameDungeonPlan.key_room(place, kspec) != rid:
				continue
			for c in edge:
				if out["reserved"].has(_key(c.x, c.y)):
					continue
				if _try_solid(cells, out, c):
					out["containers"].append({"id": "%s#%d" % [rid, out["containers"].size()], "room": rid, "role": role, "x": c.x, "z": c.y, "kind": str(kspec["kind"]), "tier": str(kspec.get("tier", "plain")), "key": str(kspec["id"])})
					break
		var ci := 0
		for spec in table.get("containers", []):
			var n := _count(place, rid, "boxn%d" % ci, spec["count"])
			for i in n:
				var placed := false
				for c in edge:
					if out["reserved"].has(_key(c.x, c.y)):
						continue
					if _try_solid(cells, out, c):
						out["containers"].append({"id": "%s#%d" % [rid, out["containers"].size()], "room": rid, "role": role, "x": c.x, "z": c.y, "kind": str(spec["kind"]), "tier": GameFarDungeons.tier_on(place, str(spec["tier"]), on_floor) if GameFarDungeons.is_far(place) else GameDungeonFloors.tier_on(str(spec["tier"]), on_floor)})
						placed = true
						break
				if not placed:
					break
			ci += 1
		# traps: hidden floor cells away from the doors
		var open: Array = floor_cells.filter(func(c): return not near_door.has(_key(c.x, c.y)) and not out["reserved"].has(_key(c.x, c.y)))
		open.sort_custom(func(a, b): return _hash([place, rid, "trap", a.x, a.y]) < _hash([place, rid, "trap", b.x, b.y]))
		var ti := 0
		var ti_n := 0
		for spec in table.get("traps", []):
			var n := _count(place, rid, "trapn%d" % ti, spec["count"])
			for i in n:
				if ti_n >= open.size():
					break
				var c: Vector2i = open[ti_n]
				ti_n += 1
				out["reserved"][_key(c.x, c.y)] = true
				out["traps"].append({"id": "%s#t%d" % [rid, out["traps"].size()], "room": rid, "x": c.x, "z": c.y, "kind": str(spec["kind"])})
			ti += 1
		# foes: where they stand, away from the way in
		var min_d := float(setting("min_foe_distance"))
		var spots: Array = floor_cells.filter(func(c): return Vector2(c).length() >= min_d and not out["reserved"].has(_key(c.x, c.y)) and not near_door.has(_key(c.x, c.y)))
		spots.sort_custom(func(a, b): return _hash([place, rid, "foe", a.x, a.y]) < _hash([place, rid, "foe", b.x, b.y]))
		var fcount := 0
		var foes: Dictionary = table.get("foes", {})
		if not foes.is_empty():
			fcount = mini(_count(place, rid, "foes", foes["count"]), maxi(1, floor_cells.size() / 6))
		for i in mini(fcount, spots.size()):
			var c: Vector2i = spots[i]
			out["foes"].append({"key": "%s#%d" % [rid, i], "room": rid, "role": role, "x": c.x, "z": c.y})
			out["reserved"][_key(c.x, c.y)] = true
		if role == "boss_lair" and out["boss"].is_empty() and not floor_cells.is_empty():
			var mid := Vector2(float(rect[0]) + float(rect[2]) / 2.0, float(rect[1]) + float(rect[3]) / 2.0)
			var best: Vector2i = floor_cells[0]
			for c in floor_cells:
				if Vector2(c).distance_to(mid) < Vector2(best).distance_to(mid) and not out["reserved"].has(_key(c.x, c.y)):
					best = c
			out["boss"] = {"key": "%s#boss" % rid, "room": rid, "x": best.x, "z": best.y}
			out["reserved"][_key(best.x, best.y)] = true
	for lk in row(place).get("locks", []):
		var at := _door_between(space_id, str(lk["door"][0]), str(lk["door"][1]))
		if at != Vector2i(-9999, -9999):
			out["locks"].append({"id": str(lk["id"]), "x": at.x, "z": at.y, "key": str(lk["key"]), "name": str(lk["name"]), "rooms": [str(lk["door"][0]), str(lk["door"][1])]})
	if GameFarDungeons.is_far(place):   # (its key, locked room, captive and treasure)
		GameFarFinds.furnish(space_id, out, cells, near_door)
	if _layouts.size() > 200:
		_layouts = {}
	_layouts[ck] = out
	return out


## The cells at and round the doors of a floor's cells, which nothing may stand on: {"x,z": true}.
static func near_doors(cells: Dictionary) -> Dictionary:
	var out := {}
	for k in cells:
		if str(cells[k]) in ["door", "exit"]:
			var p := GameInterior._parse(k)
			for dz in range(-1, 2):
				for dx in range(-1, 2):
					out[_key(p.x + dx, p.y + dz)] = true
	return out


## Lets the layout of a dungeon in the world in use go (GameDungeonPlan, a plan that did not hold).
static func forget_layout(place: String) -> void:
	_layouts.erase(GameDungeonPlan.context_of(place))


## The cell of the door between two rooms of a plan, or (-9999, -9999) when there is none.
static func _door_between(space_id: String, a: String, b: String) -> Vector2i:
	for dr in GameSpaces._layout(space_id).get("doors", []):
		if (str(dr["from"]) == a and str(dr["to"]) == b) or (str(dr["from"]) == b and str(dr["to"]) == a):
			return Vector2i(int(dr["at"][0]), int(dr["at"][1]))
	return Vector2i(-9999, -9999)


static func room_ids(space_id: String) -> Dictionary:
	var out := {}
	for rm in GameSpaces.rooms(space_id):
		out[str(rm["id"])] = true
	return out


static func _count(place: String, room: String, tag: String, range_: Array) -> int:
	var r := RandomNumberGenerator.new()
	r.seed = _hash([place, room, tag])
	return r.randi_range(int(range_[0]), int(range_[1]))


static func _against_wall(cells: Dictionary, c: Vector2i) -> bool:
	for dir in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		if str(cells.get(_key(c.x + dir.x, c.y + dir.y), "")) == "wall":
			return true
	return false


## Makes a cell solid if every walkable cell is still reached from the way in; false (and nothing changes) if not.
static func _try_solid(cells: Dictionary, out: Dictionary, c: Vector2i) -> bool:
	var k := _key(c.x, c.y)
	if out["reserved"].has(k) or str(cells.get(k, "")) != "floor":
		return false
	out["solid"][k] = true
	if not still_connected(cells, out["solid"]):
		out["solid"].erase(k)
		return false
	out["reserved"][k] = true
	return true


## Whether every walkable cell that is not in `solid` can be reached from the way in without stepping on `solid`.
static func still_connected(cells: Dictionary, solid: Dictionary) -> bool:
	var total := 0
	for k in cells:
		if str(cells[k]) in GameInterior.WALKABLE and not solid.has(k):
			total += 1
	var e := GameInterior.entry()
	var seen := {_key(e.x, e.y): true}
	var stack: Array = [e]
	while not stack.is_empty():
		var c: Vector2i = stack.pop_back()
		for dir in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var n: Vector2i = c + dir
			var nk := _key(n.x, n.y)
			if seen.has(nk) or solid.has(nk) or not GameInterior.passable(cells, n.x, n.y):
				continue
			seen[nk] = true
			stack.append(n)
	return seen.size() == total


## The walkable cells of a dungeon as the sandbox walks them: the floor plan's, with the containers, features and solid props
## of the art as `prop` cells that cannot be stood on. Given the dynasty, a door whose key has not been used is `locked`, a cell
## that cannot be stood on either (it is `door` once opened).
static func walk_cells(space_id: String, d: GameDynasty = null) -> Dictionary:
	if d != null:
		GameDungeonPlan.use_world(d)
	var cells := GameInterior.cells(space_id)
	if not is_dungeon(space_id):
		return cells
	if d != null:
		for lk in layout(space_id)["locks"]:
			if not lock_open(d, space_id, str(lk["id"])):
				cells[_key(int(lk["x"]), int(lk["z"]))] = "locked"
	for k in layout(space_id)["solid"]:
		cells[k] = "prop"
	for p in layout(space_id)["people"]:
		cells[_key(int(p["x"]), int(p["z"]))] = "floor"
	for p in people(d, space_id):
		cells[_key(int(p["x"]), int(p["z"]))] = "person"
	for k in GameDungeonArt.solid_props(space_id):
		cells[k] = "prop"
	GameDungeonFloors.onto(space_id, cells)
	return cells


# ---------------------------------------------------------------- who is here

## The foes of a dungeon's floor now: [{key, creature, x, z, room, boss, guardian? (GameDungeonFloors.guardian)}] (a creature of the era from the room's pool; the lair's
## boss when it is stirring), without those the heir has killed recently. Keyed on the seed, never the dynasty's dice.
static func inhabitants(d: GameDynasty, space_id: String) -> Array:
	var place := place_of(space_id)
	var out: Array = []
	if place == "":
		return out
	GameDungeonPlan.use_world(d)
	var lay := layout(space_id)
	var tables: Dictionary = row(place)["roles"]
	var era := d.era_gen()
	for f in lay["foes"]:
		if is_marked(d, "k", place, str(f["key"])):
			continue
		var spec: Dictionary = tables.get(str(f["role"]), {}).get("foes", {})
		var id := _creature_for(d, place, str(f["key"]), spec.get("pool", []), era)
		if id != "":
			out.append({"key": str(f["key"]), "creature": id, "x": int(f["x"]), "z": int(f["z"]), "room": str(f["room"]), "boss": false})
	var boss: Dictionary = lay["boss"]
	var lair := str(GameWorld.place(place).get("lair", ""))
	if boss.is_empty() or not GameDungeonFloors.is_last(space_id, place):   # (the legend waits on the last floor)
		return out
	if lair != "" and boss_stirring(d, lair):
		out.append({"key": str(boss["key"]), "creature": lair, "x": int(boss["x"]), "z": int(boss["z"]), "room": str(boss["room"]), "boss": true})
	elif not is_marked(d, "k", place, str(boss["key"])):   # no legend up: the floor's guardian
		var g := GameDungeonFloors.guardian(d, place, str(boss["key"]))
		if not g.is_empty():
			out.append({"key": str(boss["key"]), "creature": str(g["creature"]), "x": int(boss["x"]), "z": int(boss["z"]), "room": str(boss["room"]), "boss": false, "guardian": true})
	return out


## Whether a legend is up in this Age: its window holds and it has not been slain.
static func boss_stirring(d: GameDynasty, id: String) -> bool:
	for c in d.stirring_legends():
		if str(c["id"]) == id:
			return true
	return false


static func _creature_for(d: GameDynasty, place: String, key: String, pool: Array, era: int) -> String:
	if GameFarDungeons.is_far(place):
		return GameFarDungeons.creature(d, place, key, pool, era)
	var rows: Array = _era_rows(pool, era)
	if rows.is_empty():
		rows = _era_rows(row(place).get("fallback", []), era)
	if rows.is_empty():
		return ""
	var r := RandomNumberGenerator.new()
	r.seed = _hash([d.seed_value, "dungeon_foe", place, key, era])
	return str(GameLoot.pick_weighted(r, rows)["id"])


static func _era_rows(pool: Array, era: int) -> Array:
	var rows: Array = []
	for p in pool:
		var c := GameBehaviour._def(str(p["id"]))
		if not c.is_empty() and int(c["min_gen"]) <= era and era <= int(c["max_gen"]):
			rows.append(p)
	return rows


# ---------------------------------------------------------------- marks

static func mark_key(kind: String, place: String, key: String) -> String:
	return "%s:%s:%s" % [kind, place if not GameFarDungeons.is_far(place) else GameFarTravel.node_id(place), key]   # (a far place's id has colons of its own)


static func _span(kind: String) -> float:
	if kind in ["y", "d"] or kind in GameFarFinds.KEPT:   # a key held and a door opened do not come back, nor a far captive freed or a treasure taken
		return INF
	if kind == "p":   # a captive freed or a blessing given: another comes in time
		return float(setting("people_years"))
	return float(setting("foe_years")) if kind == "k" else float(setting("refill_years"))


## Whether a thing was marked (o opened, t sprung, f used, k killed, y a key held, d a door opened, s a trap sensed by a spell, c a far dungeon's captive freed, x its treasure taken) and has not yet come back.
static func is_marked(d: GameDynasty, kind: String, place: String, key: String) -> bool:
	var k := mark_key(kind, place, key)
	return d.dungeon_marks.has(k) and float(d.world.year) - float(d.dungeon_marks[k]) < _span(kind)


static func mark(d: GameDynasty, kind: String, place: String, key: String) -> void:
	d.dungeon_marks[mark_key(kind, place, key)] = float(d.world.year)
	if GameFarDungeons.is_far(place):
		GameFarDungeons.tidy(d.dungeon_marks, d.world.year)


static func has_unique(d: GameDynasty, item: String) -> bool:
	return d.dungeon_marks.has("u:" + item)


static func mark_unique(d: GameDynasty, item: String) -> void:
	d.dungeon_marks["u:" + item] = float(d.world.year)


## The saved marks, checked: "kind:place:key" and "u:item" keys with a finite number of years, else dropped.
static func load_marks(v: Variant) -> Dictionary:
	var out := {}
	if typeof(v) != TYPE_DICTIONARY:
		return out
	for k in v:
		if typeof(k) != TYPE_STRING or typeof(v[k]) not in [TYPE_INT, TYPE_FLOAT] or is_nan(float(v[k])) or is_inf(float(v[k])):
			continue
		var parts := str(k).split(":")
		if (parts[0] == "u" and parts.size() == 2) or (parts[0] in ["o", "t", "f", "k", "y", "d", "p", "s", "c", "x"] and parts.size() == 3):
			out[str(k)] = float(v[k])
	GameFarDungeons.tidy(out, -INF)   # (a file with more than the far dungeons may have)
	return out


# ---------------------------------------------------------------- acting

## What the Use action finds beside a cell: the nearest container, feature or (given the dynasty) shut door within `reach`
## (Chebyshev), {} for none.
static func thing_near(space_id: String, x: int, z: int, d: GameDynasty = null) -> Dictionary:
	var lay := layout(space_id)
	if lay.is_empty():
		return {}
	var reach := int(setting("reach"))
	var best: Dictionary = {}
	var best_d := 99.0
	for c in lay["containers"]:
		var dist := Vector2(float(int(c["x"]) - x), float(int(c["z"]) - z)).length()
		if maxi(absi(int(c["x"]) - x), absi(int(c["z"]) - z)) <= reach and dist < best_d:
			best_d = dist
			best = {"type": "container", "thing": c}
	for f in lay["features"]:
		var dist := Vector2(float(int(f["x"]) - x), float(int(f["z"]) - z)).length()
		if maxi(absi(int(f["x"]) - x), absi(int(f["z"]) - z)) <= reach and dist < best_d:
			best_d = dist
			best = {"type": "feature", "thing": f}
	for p in people(d, space_id):
		var dist := Vector2(float(int(p["x"]) - x), float(int(p["z"]) - z)).length()
		if maxi(absi(int(p["x"]) - x), absi(int(p["z"]) - z)) <= reach and dist < best_d:
			best_d = dist
			best = {"type": "person", "thing": p}
	if d != null:
		for lk in lay["locks"]:
			var dist := Vector2(float(int(lk["x"]) - x), float(int(lk["z"]) - z)).length()
			if not lock_open(d, space_id, str(lk["id"])) and maxi(absi(int(lk["x"]) - x), absi(int(lk["z"]) - z)) <= reach and dist < best_d:
				best_d = dist
				best = {"type": "lock", "thing": lk}
	return best


# ---------------------------------------------------------------- people

## Who stands on a dungeon's floor now: the layout's people, but for a far dungeon's captive the family has freed (GameFarFinds). Given no dynasty, all.
static func people(d: GameDynasty, space_id: String) -> Array:
	var all: Array = layout(space_id).get("people", [])
	if d == null or all.is_empty() or not GameFarDungeons.is_far(place_of(space_id)):
		return all
	return all.filter(func(p): return str(p["kind"]) != "captive" or not GameFarFinds.gone(d, place_of(space_id), GameFarFinds.FREED))


## Talking to a person of a dungeon (Use beside them): {ok, text, dirty, lines}. A `prisoner` is freed (once, until `people_years`
## pass) and rewards the heir with a loot roll of their tier (GameDungeonLoot, keyed on the seed); a `healer` eases the heir by a
## share of their health once in the same span; a `hint` names the room of the next key the heir has not found, or what to do with
## the key held, or says its piece when every door is open. Draws no die of the dynasty's.
static func talk(d: GameDynasty, space_id: String, p: Dictionary) -> Dictionary:
	var place := place_of(space_id)
	if str(p["kind"]) == "captive":
		return GameFarFinds.release(d, space_id, p)
	var vals := {"h": d.heir.name, "who": str(p["name"])}
	var lines: Array = [str(p["greet"]).format(vals)]
	var cell := Vector2i(int(p["x"]), int(p["z"]))
	var did := false
	match str(p["kind"]):
		"prisoner":
			if is_marked(d, "p", place, str(p["id"])):
				lines.append(str(p["thanks"]).format(vals))
			else:
				mark(d, "p", place, str(p["id"]))
				lines.append(text("freed", vals))
				var got := GameDungeonLoot.roll(d, place, "p:" + str(p["id"]), str(p["tier"]), "chest")
				lines.append_array(GameDungeonLoot.give(d, got))
				did = true
		"healer":
			if is_marked(d, "p", place, str(p["id"])) or d.heir.hp >= d.heir.max_hp():
				lines.append(str(p["thanks"]).format(vals))
			else:
				var amount := mini(maxi(1, int(round(float(d.heir.max_hp()) * float(p["pct"])))), d.heir.max_hp() - d.heir.hp)
				d.heir.hp += amount
				mark(d, "p", place, str(p["id"]))
				lines.append(text("healed", {"h": d.heir.name, "n": amount}))
				did = true
		"hint":
			lines.append(_hint(d, space_id, p, vals))
	return {"ok": true, "text": " ".join(lines), "dirty": [], "lines": lines, "person": str(p["id"]), "did": did, "cell": cell}


static func _hint(d: GameDynasty, space_id: String, p: Dictionary, vals: Dictionary) -> String:
	var lay := layout(space_id)
	for lk in lay["locks"]:
		if lock_open(d, space_id, str(lk["id"])):
			continue
		if has_key(d, space_id, str(lk["key"])):
			return str(p["with_key"]).format({"door": str(lk["name"]), "key": key_name(space_id, str(lk["key"])).to_lower()})
		for c in lay["containers"]:
			if str(c.get("key", "")) == str(lk["key"]):
				return str(p["hint"]).format({"door": str(lk["name"]), "key": key_name(space_id, str(lk["key"])).to_lower(), "room": _room_name(space_id, str(c["room"])).to_lower()})
	return str(p["done"]).format(vals)


static func _room_name(space_id: String, room: String) -> String:
	for r in GameSpaces.rooms(space_id):
		if str(r["id"]) == room:
			return str(r["name"])
	return room


# ---------------------------------------------------------------- locked doors and keys

static func lock_open(d: GameDynasty, space_id: String, id: String) -> bool:
	return d.dungeon_marks.has(mark_key("d", place_of(space_id), id))


## Whether the heir holds a key (and has not yet used it).
static func has_key(d: GameDynasty, space_id: String, key: String) -> bool:
	return d.dungeon_marks.has(mark_key("y", place_of(space_id), key))


## Whether a cell is a door still shut.
static func lock_closed(d: GameDynasty, space_id: String, x: int, z: int) -> bool:
	for lk in layout(space_id).get("locks", []):
		if int(lk["x"]) == x and int(lk["z"]) == z:
			return not lock_open(d, space_id, str(lk["id"]))
	return false


static func key_name(space_id: String, key: String) -> String:
	if GameFarDungeons.is_far(place_of(space_id)):
		return GameFarFinds.key_name(place_of(space_id))
	for k in row(place_of(space_id)).get("keys", []):
		if str(k["id"]) == key:
			return str(k["name"])
	return key


static func _key_spent(d: GameDynasty, space_id: String, key: String) -> bool:
	if GameFarDungeons.is_far(place_of(space_id)):   # (its door may be on another floor)
		return lock_open(d, space_id, GameFarFinds.LOCK)
	for lk in layout(space_id)["locks"]:
		if str(lk["key"]) == key and lock_open(d, space_id, str(lk["id"])):
			return true
	return false


## The Use action beside a shut door: with its key the key is spent and the door opens for good; without, the heir is told what
## it needs. {ok, text, dirty, lines, opened: Vector2i when it opened}.
static func use_lock(d: GameDynasty, space_id: String, lk: Dictionary) -> Dictionary:
	var place := place_of(space_id)
	var cell := Vector2i(int(lk["x"]), int(lk["z"]))
	var kname := key_name(space_id, str(lk["key"]))
	if not has_key(d, space_id, str(lk["key"])):
		var t := text("locked", {"door": str(lk["name"]), "key": kname.to_lower()}) if not GameFarDungeons.is_far(place) else GameFarFinds.locked_text(space_id, str(lk["name"]))
		return {"ok": false, "text": t, "dirty": [], "lines": [t]}
	d.dungeon_marks.erase(mark_key("y", place, str(lk["key"])))
	mark(d, "d", place, str(lk["id"]))
	var t2 := text("unlocked", {"h": d.heir.name, "door": str(lk["name"]), "key": kname.to_lower()})
	return {"ok": true, "text": t2, "dirty": [cell], "lines": [t2], "opened": cell}


## Whether every walkable cell of a dungeon can be reached from the way in by taking the keys that lie on the way, in some
## order (so no key is locked behind its own door, and no room is cut off for good). Used by the validator and the tests.
static func solvable(space_id: String) -> bool:
	var lay := layout(space_id)
	var cells := GameInterior.cells(space_id)
	var solid: Dictionary = lay["solid"]
	var held := GameFarFinds.keys_elsewhere(space_id)
	var opened := {}
	var total := 0
	var reach := int(setting("reach"))
	for k in cells:
		if str(cells[k]) in GameInterior.WALKABLE and not solid.has(k):
			total += 1
	while true:
		var seen := {}
		var e := GameInterior.entry()
		seen[_key(e.x, e.y)] = true
		var stack: Array = [e]
		while not stack.is_empty():
			var c: Vector2i = stack.pop_back()
			for dir in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var n: Vector2i = c + dir
				var nk := _key(n.x, n.y)
				if seen.has(nk) or solid.has(nk) or not GameInterior.passable(cells, n.x, n.y):
					continue
				var shut := false
				for lk in lay["locks"]:
					if int(lk["x"]) == n.x and int(lk["z"]) == n.y and not opened.has(str(lk["id"])):
						shut = true
				if shut:
					continue
				seen[nk] = true
				stack.append(n)
		var progress := false
		for ct in lay["containers"]:
			if not ct.has("key") or held.has(str(ct["key"])):
				continue
			if _beside(seen, int(ct["x"]), int(ct["z"]), reach):
				held[str(ct["key"])] = true
				progress = true
		for lk in lay["locks"]:
			if held.has(str(lk["key"])) and not opened.has(str(lk["id"])) and _beside(seen, int(lk["x"]), int(lk["z"]), reach):
				opened[str(lk["id"])] = true
				progress = true
		if not progress:
			return seen.size() == total
	return false


static func _beside(seen: Dictionary, x: int, z: int, reach: int) -> bool:
	for dz in range(-reach, reach + 1):
		for dx in range(-reach, reach + 1):
			if seen.has(_key(x + dx, z + dz)):
				return true
	return false


static func container_open(d: GameDynasty, space_id: String, id: String) -> bool:
	return is_marked(d, "o", place_of(space_id), id)


static func trap_sprung(d: GameDynasty, space_id: String, id: String) -> bool:
	return is_marked(d, "t", place_of(space_id), id)


## The Use action beside a container or feature: {ok, text, dirty: [Vector2i], lines}. An opened container is marked; the loot
## is GameDungeonLoot.roll (keyed on the seed, never the dynasty's dice) and goes into the pack, purse and stores.
static func use_thing(d: GameDynasty, space_id: String, found: Dictionary) -> Dictionary:
	var place := place_of(space_id)
	var t: Dictionary = found["thing"]
	var cell := Vector2i(int(t["x"]), int(t["z"]))
	if str(found["type"]) == "lock":
		return use_lock(d, space_id, t)
	if str(found["type"]) == "person":
		return talk(d, space_id, t)
	if str(found["type"]) == "container":
		var kname := str(data()["kinds"][str(t["kind"])]["name"])
		var key_line := ""
		if t.has("key") and not has_key(d, space_id, str(t["key"])) and not _key_spent(d, space_id, str(t["key"])):
			key_line = text("found_key", {"h": d.heir.name, "key": key_name(space_id, str(t["key"])).to_lower()})
		if is_marked(d, "o", place, str(t["id"])):
			if key_line != "":   # (opened before there was a key in it: a far dungeon in an older save)
				mark(d, "y", place, str(t["key"]))
				return {"ok": true, "text": key_line, "dirty": [cell], "lines": [key_line]}
			return {"ok": false, "text": text("empty", {"kind": kname}), "dirty": [], "lines": []}
		var got := GameDungeonLoot.roll(d, place, str(t["id"]), str(t["tier"]), str(t["kind"]))
		mark(d, "o", place, str(t["id"]))
		var lines: Array = [text("opened", {"h": d.heir.name, "kind": kname})]
		var given := GameDungeonLoot.give(d, got)
		lines.append_array(given)
		if t.has("relic"):   # (a far dungeon's one-of-a-kind treasure)
			var got_it := GameFarFinds.take(d, place, GameFarFinds.LOCK)
			given.append_array(got_it)
			lines.append_array(got_it)
		if key_line != "":
			mark(d, "y", place, str(t["key"]))
			given.append(key_line)
			lines.append(key_line)
		if given.is_empty():
			lines.append(text("found_nothing"))
		return {"ok": true, "text": " ".join(lines), "dirty": [cell], "lines": lines}
	# a feature
	var tn := str(t["text"]).format({"h": d.heir.name})
	if str(t["effect"]) == "heal":
		if is_marked(d, "f", place, str(t["id"])):
			return {"ok": false, "text": str(t["spent"]) if str(t["spent"]) != "" else text("spent"), "dirty": [], "lines": []}
		if d.heir.hp >= d.heir.max_hp():   # nothing to mend: the feature is kept for when it is needed
			return {"ok": false, "text": "%s %s" % [tn, text("not_hurt", {"h": d.heir.name})], "dirty": [], "lines": [tn]}
		var amount := mini(maxi(1, int(round(float(d.heir.max_hp()) * float(t["pct"])))), d.heir.max_hp() - d.heir.hp)
		d.heir.hp += amount
		mark(d, "f", place, str(t["id"]))
		return {"ok": true, "text": "%s %s" % [tn, text("healed", {"h": d.heir.name, "n": amount})], "dirty": [cell], "lines": [tn]}
	return {"ok": true, "text": tn, "dirty": [], "lines": [tn]}


## The heir steps on a cell: a hidden trap there that has not been sprung goes off (keyed dice: it may be seen and avoided by the
## agile) and hurts for a share of their health, never killing. {hit, text, damage, cell}.
static func step_on(d: GameDynasty, space_id: String, x: int, z: int, warded: bool = false) -> Dictionary:
	var none := {"hit": false, "text": "", "damage": 0}
	var place := place_of(space_id)
	if place == "" or d.heir == null:
		return none
	for t in layout(space_id)["traps"]:
		if int(t["x"]) != x or int(t["z"]) != z or is_marked(d, "t", place, str(t["id"])):
			continue
		mark(d, "t", place, str(t["id"]))
		var def: Dictionary = data()["traps"][str(t["kind"])]
		var cell := Vector2i(x, z)
		if warded:   # a ward (GameCasting.ward_up) turns it aside, whatever the heir's eye
			return _turned(def, cell)
		var r := RandomNumberGenerator.new()
		r.seed = _hash([d.seed_value, "dungeon_trap", place, str(t["id"])])
		var spot := clampf(d.heir.stat("agi") * 0.004, 0.0, 0.5)
		if r.randf() < spot:
			return {"hit": false, "text": text("spotted", {"h": d.heir.name, "trap": str(def["name"])}), "damage": 0, "cell": cell}
		return _hurt(d, def, cell)
	return none


## What a trap does when a ward takes it.
static func _turned(def: Dictionary, cell: Vector2i) -> Dictionary:
	return {"hit": false, "text": text("spell_turned", {"trap": str(def["name"])}), "damage": 0, "cell": cell, "warded": true}


## What a trap that goes off does: a share of the heir's health, never the last of it.
static func _hurt(d: GameDynasty, def: Dictionary, cell: Vector2i) -> Dictionary:
	var dmg := mini(maxi(1, int(round(float(d.heir.max_hp()) * float(def["hp_pct"])))), maxi(0, d.heir.hp - 1))
	d.heir.hp -= dmg
	return {"hit": true, "text": str(def["text"]).format({"h": d.heir.name, "n": dmg}), "damage": dmg, "cell": cell}


# ---------------------------------------------------------------- disarming
## A trap the heir has noticed (dungeons.json `disarm`) can be disarmed from beside it. Noticing and the attempt are keyed on the
## seed, the trap and the refill period, never the dynasty's dice, and nothing is saved but the sprung mark an attempt leaves, so
## a house that never disarms plays and saves as before.

## The chance of `block` ("notice" or "chance") for this heir: the base, their agility (measured as in the first Age), their class
## and the best of their trap feats, less `harder`.
static func _odds(d: GameDynasty, block: String, harder: float) -> float:
	var cfg: Dictionary = data()["disarm"]
	var row: Dictionary = cfg[block]
	var best := 0.0
	for f in d.heir.known_feats:
		best = maxf(best, float(cfg["feats"].get(str(f), 0.0)))
	var v := float(row["base"]) + d.heir.stat("agi") * d.heir.era_measure() * float(row["per_agi"]) + float(cfg["classes"].get(d.heir.class_id, 0.0)) + best - harder
	return clampf(v, float(row["min"]), float(row["max"]))


static func notice_chance(d: GameDynasty) -> float:
	return _odds(d, "notice", 0.0)


static func disarm_chance(d: GameDynasty, kind: String) -> float:
	return _odds(d, "chance", float(data()["traps"][kind].get("difficulty", 0.0)))


## A number from 0 to 1 for one trap in this refill period.
static func _trap_roll(d: GameDynasty, tag: String, place: String, id: String) -> float:
	var r := RandomNumberGenerator.new()
	r.seed = _hash([d.seed_value, tag, place, id, int(float(d.world.year) / float(setting("refill_years")))])
	return r.randf()


static func _trap(space_id: String, id: String) -> Dictionary:
	for t in layout(space_id).get("traps", []):
		if str(t["id"]) == id:
			return t
	return {}


## Whether this heir sees this trap when close to it (it is still set).
static func would_notice(d: GameDynasty, space_id: String, id: String) -> bool:
	var place := place_of(space_id)
	if place == "" or d.heir == null or _trap(space_id, id).is_empty() or is_marked(d, "t", place, id):
		return false
	return is_marked(d, "s", place, id) or _trap_roll(d, "trap_notice", place, id) < notice_chance(d)   # (sensed by a spell, GameFieldSpells, or seen)


## The heir at (x, z) looks about: traps within `notice_reach` that they see and had not yet, now remembered for this visit
## (GameDynasty.noticed_traps, never saved).
static func notice(d: GameDynasty, space_id: String, x: int, z: int) -> Array:
	var out: Array = []
	var place := place_of(space_id)
	if place == "" or d.heir == null:
		return out
	var reach := int(data()["disarm"]["notice_reach"]) + GameFieldSpells.notice_tiles(d)   # (farther by a spell's light)
	for t in layout(space_id)["traps"]:
		var key := "%s:%s" % [place, t["id"]]
		if maxi(absi(int(t["x"]) - x), absi(int(t["z"]) - z)) <= reach and not d.noticed_traps.has(key) and would_notice(d, space_id, str(t["id"])):
			d.noticed_traps[key] = true
			out.append(t)
	return out


## Whether a trap is drawn: sprung or disarmed, or noticed and still set.
static func trap_shown(d: GameDynasty, space_id: String, id: String) -> bool:
	return trap_sprung(d, space_id, id) or trap_noticed(d, space_id, id)


static func trap_noticed(d: GameDynasty, space_id: String, id: String) -> bool:
	return (d.noticed_traps.has("%s:%s" % [place_of(space_id), id]) or is_marked(d, "s", place_of(space_id), id)) and not trap_sprung(d, space_id, id)


## The noticed trap within reach of (x, z), or {}.
static func disarm_target(d: GameDynasty, space_id: String, x: int, z: int) -> Dictionary:
	var reach := int(data()["disarm"]["reach"]) if is_dungeon(space_id) else 0
	for t in layout(space_id).get("traps", []):
		if maxi(absi(int(t["x"]) - x), absi(int(t["z"]) - z)) <= reach and trap_noticed(d, space_id, str(t["id"])):
			return t
	return {}


## One try at a trap the heir can notice: it succeeds, or the trap goes off (a ward turns it). Either way it is marked sprung.
## {ok, done (disarmed), text, damage, cell, warded}. The screen and a replay's `disarm` both come here.
static func disarm(d: GameDynasty, space_id: String, id: String, warded: bool = false) -> Dictionary:
	if not would_notice(d, space_id, id):
		return {"ok": false, "done": false, "text": text("no_trap"), "damage": 0}
	var place := place_of(space_id)
	var t := _trap(space_id, id)
	var def: Dictionary = data()["traps"][str(t["kind"])]
	var cell := Vector2i(int(t["x"]), int(t["z"]))
	var success := _trap_roll(d, "trap_disarm", place, id) < disarm_chance(d, str(t["kind"]))
	mark(d, "t", place, id)
	if success:
		return {"ok": true, "done": true, "text": text("disarmed", {"h": d.heir.name, "trap": str(def["name"])}), "damage": 0, "cell": cell, "warded": false}
	var res := _turned(def, cell) if warded else _hurt(d, def, cell)
	res["ok"] = true
	res["done"] = false
	res["warded"] = warded
	res["text"] = "%s %s" % [text("disarm_failed", {"h": d.heir.name}), res["text"]]
	return res


# ---------------------------------------------------------------- the data

## Checks the authored data (the floors of spaces.json, whatever world is in use: GameDungeonPlan checks the plans).
static func validate() -> Array:
	var keep_seed := GameDungeonPlan.deep_seed()
	var keep_gen := GameDungeonPlan.gen_now()
	GameDungeonPlan.use(0, 0)
	var bad := _validate()
	GameDungeonPlan.use(keep_seed, keep_gen)
	return bad


static func _validate() -> Array:
	var bad: Array = []
	var dat := data()
	for k in ["settings", "roles", "kinds", "traps", "disarm", "dungeons", "text"]:
		if not dat.has(k):
			bad.append("dungeons.json: %s is missing" % k)
	if not bad.is_empty():
		return bad
	GameData.load_all()
	for k in ["refill_years", "foe_years", "min_foe_distance", "reach", "people_years"]:
		if float(dat["settings"].get(k, 0)) <= 0.0:
			bad.append("dungeons.json: settings.%s must be above 0" % k)
	for k in ["opened", "empty", "found_gold", "found_materials", "found_nothing", "found_unique", "spotted", "spent", "boss_gone", "boss_stirs", "nothing_to_use", "healed", "not_hurt", "found_key", "locked", "unlocked", "freed", "spell_turned", "notices", "disarm_hint", "disarmed", "disarm_failed", "no_trap"]:
		if str(dat["text"].get(k, "")) == "":
			bad.append("dungeons.json: the text '%s' is missing" % k)
	var dis: Dictionary = dat["disarm"]
	for k in ["notice_reach", "reach"]:
		if int(dis.get(k, 0)) < 1:
			bad.append("dungeons.json: disarm.%s must be at least 1" % k)
	for block in ["notice", "chance"]:
		var row: Dictionary = dis.get(block, {})
		if not row.has_all(["base", "per_agi", "min", "max"]) or float(row["per_agi"]) < 0.0 or float(row["min"]) < 0.0 or float(row["max"]) > 1.0 or float(row["min"]) > float(row["max"]):
			bad.append("dungeons.json: disarm.%s needs base, per_agi (0 or more) and 0 <= min <= max <= 1" % block)
	for c in dis.get("classes", {}):
		if not GameData.classes.has(str(c)):
			bad.append("dungeons.json: disarm has the unknown class '%s'" % c)
	for f in dis.get("feats", {}):
		if GameFeats.def(str(f)).is_empty():
			bad.append("dungeons.json: disarm has the unknown feat '%s'" % f)
	for t in dat["traps"]:
		var def: Dictionary = dat["traps"][t]
		if float(def.get("difficulty", 0.0)) < 0.0:
			bad.append("dungeons.json: trap '%s' has a difficulty below 0" % t)
		if float(def.get("hp_pct", 0)) <= 0.0 or float(def["hp_pct"]) > 0.5 or str(def.get("name", "")) == "" or not str(def.get("text", "")).contains("{n}"):
			bad.append("dungeons.json: trap '%s' needs a name, text with {n} and an hp_pct above 0 and at most 0.5" % t)
	for place in dungeon_ids():
		if not dat["dungeons"].has(place):
			bad.append("dungeons.json: the dungeon '%s' has no contents" % place)
	for place in dat["dungeons"]:
		var space: String = "world/" + str(place)
		if GameSpaces.kind(space) != "interior":
			bad.append("dungeons.json: '%s' is not a dungeon" % place)
			continue
		var dg: Dictionary = dat["dungeons"][place]
		var roles := {}
		for rm in GameSpaces.rooms(space):
			var role := str(rm.get("role", ""))
			if not dat["roles"].has(role):
				bad.append("dungeons.json: room '%s' of %s has the unknown role '%s'" % [rm["id"], place, role])
			roles[role] = true
		var lair := str(GameWorld.place(place).get("lair", ""))
		if lair != "" and not roles.has("boss_lair"):
			bad.append("dungeons.json: %s has a lair (%s) but no boss_lair room" % [place, lair])
		if lair == "" and roles.has("boss_lair"):
			bad.append("dungeons.json: %s has a boss_lair room but world.json gives it no lair" % place)
		var person_ids := {}
		for pp in dg.get("people", []):
			var kind := str(pp.get("kind", ""))
			var good := str(pp.get("id", "")) != "" and not person_ids.has(str(pp["id"])) and str(pp.get("name", "")) != "" and str(pp.get("greet", "")) != "" and room_ids(space).has(str(pp.get("room", ""))) and GameData.classes.has(str(pp.get("class", ""))) and GameData.races.has(str(pp.get("race", ""))) and str(pp.get("color", "")).is_valid_html_color()
			good = good and kind in ["prisoner", "healer", "hint"]
			if kind == "prisoner":
				good = good and str(pp.get("thanks", "")) != "" and GameDungeonLoot.data()["tiers"].has(str(pp.get("tier", "")))
			if kind == "healer":
				good = good and str(pp.get("thanks", "")) != "" and float(pp.get("pct", 0)) > 0.0 and float(pp["pct"]) <= 1.0
			if kind == "hint":
				good = good and str(pp.get("hint", "")).contains("{room}") and str(pp.get("with_key", "")) != "" and str(pp.get("done", "")) != ""
			if not good:
				bad.append("dungeons.json: %s has a bad person '%s' (id, name, greet, a room of the dungeon, a race and class, a colour, and what their kind needs)" % [place, pp.get("id", "")])
			person_ids[str(pp.get("id", ""))] = true
		var key_ids := {}
		for k in dg.get("keys", []):
			if str(k.get("id", "")) == "" or str(k.get("name", "")) == "" or not room_ids(space).has(str(k.get("room", ""))) or not dat["kinds"].has(str(k.get("kind", ""))) or key_ids.has(str(k["id"])):
				bad.append("dungeons.json: %s has a bad key (an id, a name, a room of the dungeon, a container kind)" % place)
			key_ids[str(k.get("id", ""))] = true
		var lock_ids := {}
		for lk in dg.get("locks", []):
			var dd := GameDungeons._door_between(space, str(lk.get("door", ["", ""])[0]), str(lk.get("door", ["", ""])[1]))
			if str(lk.get("id", "")) == "" or lock_ids.has(str(lk["id"])) or str(lk.get("name", "")) == "" or not key_ids.has(str(lk.get("key", ""))) or dd == Vector2i(-9999, -9999):
				bad.append("dungeons.json: %s has a bad lock (an id, a name, a door between two rooms, a key of the dungeon)" % place)
			lock_ids[str(lk.get("id", ""))] = true
		for k in key_ids:
			var used := false
			for lk in dg.get("locks", []):
				used = used or str(lk.get("key", "")) == str(k)
			if not used:
				bad.append("dungeons.json: %s has the key '%s', which opens no door" % [place, k])
		if bad.is_empty() and not solvable(space):
			bad.append("dungeons.json: %s cannot be walked through with its keys (a key behind its own door, or a key with no spot)" % place)
		for p in dg.get("fallback", []):
			if GameBehaviour._def(str(p["id"])).is_empty():
				bad.append("dungeons.json: %s falls back on '%s', which is no creature" % [place, p["id"]])
		for role in dg["roles"]:
			if not roles.has(role):
				bad.append("dungeons.json: %s has contents for the role '%s', which no room of it has" % [place, role])
			var table: Dictionary = dg["roles"][role]
			var foes: Dictionary = table.get("foes", {})
			for p in foes.get("pool", []):
				var c := GameBehaviour._def(str(p["id"]))
				if c.is_empty() or bool(c.get("boss", false)) or bool(c.get("farm", false)) or float(p["weight"]) <= 0.0:
					bad.append("dungeons.json: %s %s has a bad foe '%s' (a wild creature with a weight)" % [place, role, p["id"]])
			if not foes.is_empty() and (int(foes["count"][0]) < 0 or int(foes["count"][1]) < int(foes["count"][0])):
				bad.append("dungeons.json: %s %s has a bad foe count" % [place, role])
			for c in table.get("containers", []):
				if not dat["kinds"].has(str(c["kind"])) or not GameDungeonLoot.data()["tiers"].has(str(c["tier"])):
					bad.append("dungeons.json: %s %s has a container of an unknown kind or tier" % [place, role])
			for t in table.get("traps", []):
				if not dat["traps"].has(str(t["kind"])):
					bad.append("dungeons.json: %s %s has the unknown trap '%s'" % [place, role, t["kind"]])
			for f in table.get("features", []):
				if str(f["kind"]) not in ["shrine", "lore"] or str(f.get("text", "")) == "":
					bad.append("dungeons.json: %s %s has a bad feature" % [place, role])
				elif str(f["kind"]) == "shrine" and (str(f.get("effect", "")) != "heal" or float(f.get("pct", 0)) <= 0.0 or float(f["pct"]) > 1.0):
					bad.append("dungeons.json: %s %s has a shrine that does not heal by a share up to 1" % [place, role])
				if not GameDungeonArt.has_glyph(place, str(f["prop"])):
					bad.append("dungeons.json: %s %s has a feature on the prop '%s', which its theme has no glyph for" % [place, role, f["prop"]])
	return bad
