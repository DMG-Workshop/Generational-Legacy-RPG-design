## Getting to the far world and finding one's way in it (stage 8 of the bigger world; data/world/far_travel.json, validated by `validate`,
## checked by tools/check_data.gd). Three things live here.
## THE FAMILY'S RECORD of the far places (`GameDynasty.far_known`, saved only once there is one): every far place the heir has walked into
## (`note_visit`, from GameSandbox.refresh) and every place of a block the family paid to chart (`chart`), each as {id, type, name, x, z, v
## (1 visited, 0 charted), arch (a town's archetype)}, at most `known_max`. The places themselves are GameFarPlaces' (a pure function of the
## seed and the block), so the record is only what the family did; an old save has none and loads as it was. The map draws them (`marks`), and
## so does it draw the places of the blocks streamed round the heir (a town named, any other place unknown until visited or charted).
## BERTHS for the airship (GameAirship): a far town's mooring mast is its anchor plus `mast_offset`, a landing field is `land:X:Z` on dry
## ground the ship set down on (`find_land`), and `fly_spot` takes the heir and the ship to any dry ground of the world (a far place, a pin, a
## spot of the map). BEACONS: the mast of a far town the family has visited answers a beacon, so from any mast the heir can pass to any other
## beacon (the home towns' masts and every visited far town's) for gold and world-clock time with no ship, the far land's waygates, saved as
## nothing but the visited places. Nothing here draws a die of the dynasty's, and nothing in the rules of a life ever asks for any of it.
class_name GameFarTravel
extends RefCounted

const PATH := "res://data/world/far_travel.json"
const NONE := GameWorldGen.NOWHERE

static var _cache: Dictionary = {}
static var _last_visit := ""   # the place the heir was last noted at (runtime only: a step is cheap when it is the same)...
static var _last_owner := 0    # ...and the dynasty it was noted for (its instance id): a new game or a load is another dynasty, so its first far place is noted
static var _spots: Dictionary = {}   # far place id -> {id, type, name, x, z}: what is known of it for the seed `_spots_seed` (`place_of`)
static var _spots_seed := -1
const SPOTS_KEEP := 4096
static var _first_masts: Dictionary = {}   # "seed|far town id" -> its mast with the first town plans (`_first_mast`)


static func data() -> Dictionary:
	if _cache.is_empty():
		_cache = GameData.load_json(PATH)
	return _cache


static func setting(key: String) -> Variant:
	return data()["settings"][key]


static func text(key: String, vals: Dictionary = {}) -> String:
	return str(data()["text"].get(key, key)).format(vals)


# ---------------------------------------------------------------- ids

## A far place's id "far:bx:bz:kind:n" taken apart: {bx, bz, kind, n}, or {} for anything else.
static func parse(id: String) -> Dictionary:
	var p := id.split(":")
	if p.size() != 5 or p[0] != "far" or not p[1].is_valid_int() or not p[2].is_valid_int() or not p[4].is_valid_int() or p[3] not in GameFarPlaces.KINDS:
		return {}
	if p[1].length() > 9 or p[2].length() > 9 or p[4].length() > 4:
		return {}
	return {"bx": int(p[1]), "bz": int(p[2]), "kind": p[3], "n": int(p[4])}


## Whether an id is a far town (a place a mast can stand at).
static func is_far_town(id: String) -> bool:
	return str(parse(id).get("kind", "")) == "town"


static func landing_id(t: Vector2i) -> String:
	return "land:%d:%d" % [t.x, t.y]


## The tile of a landing field's id (NONE for anything else, or a tile off the world).
static func landing_tile(id: String) -> Vector2i:
	var p := id.split(":")
	if p.size() != 3 or p[0] != "land" or not p[1].is_valid_int() or not p[2].is_valid_int() or p[1].length() > 9 or p[2].length() > 9:
		return NONE
	var t := Vector2i(int(p[1]), int(p[2]))
	return t if GameWorldGen.in_world(t.x, t.y) else NONE


## An id as the name of a node (a colon is no part of one).
static func node_id(id: String) -> String:
	return id.replace(":", "_")


static func is_landing(id: String) -> bool:
	return landing_tile(id) != NONE


## Whether the airship can be moored at an id that is not a town of the home map: a far town or a landing field.
static func is_berth(id: String) -> bool:
	return is_far_town(id) or is_landing(id)


## A far place worked out: the loaded one, the one its block makes (a pure function of the seed), or what is known of it already ({id, type,
## name, x, z}: from a block made before, or the family's record; `_spots`), so the masts and names of many far places (the airship's
## panel, the beacons) are found without making their blocks again. {} for an id that is no place of the world.
static func place_of(seed_value: int, id: String) -> Dictionary:
	var q := parse(id)
	if q.is_empty():
		return {}
	for p in GameWorldGen.runtime_places():
		if str(p["id"]) == id:
			return p
	if seed_value == _spots_seed and _spots.has(id):
		return _spots[id]
	var b := Vector2i(int(q["bx"]), int(q["bz"]))
	if not GameFarPlaces.exists(b):
		return {}
	for p in GameFarPlaces.places_of(seed_value, b):
		if str(p["id"]) == id:
			_spot(seed_value, id, str(p["type"]), str(p["name"]), int(p["x"]), int(p["z"]))
			return p
	return {}


## Lets go of what is known of the far places (`_spots`): another far land generation is in force, whose places lie elsewhere.
static func forget_spots() -> void:
	_spots = {}
	_spots_seed = -1


## Keeps what is known of a far place for `place_of` (a seed's: another seed's are let go; at most SPOTS_KEEP).
static func _spot(seed_value: int, id: String, type: String, name: String, x: int, z: int) -> void:
	if seed_value != _spots_seed or _spots.size() >= SPOTS_KEEP:
		_spots = {}
		_spots_seed = seed_value
	_spots[id] = {"id": id, "type": type, "name": name, "x": x, "z": z}


## Takes what the family's record says of the far places it knows (their names and anchors) for `place_of`.
static func _learn(d: GameDynasty) -> void:
	for r in d.far_known:
		if d.seed_value != _spots_seed or not _spots.has(str(r["id"])):
			_spot(d.seed_value, str(r["id"]), str(r["type"]), str(r["name"]), int(r["x"]), int(r["z"]))


## The name of a far berth or place, "" for anything else.
static func name_of(id: String) -> String:
	if is_landing(id):
		var t := landing_tile(id)
		return text("landing_name", {"x": t.x, "z": t.y})
	var p := place_of(GameFarPlaces.seed_now(), id)
	return str(p.get("name", ""))


# ---------------------------------------------------------------- the family's record

static func known(d: GameDynasty) -> Array:
	return d.far_known


static func record(d: GameDynasty, id: String) -> Dictionary:
	for r in d.far_known:
		if str(r["id"]) == id:
			return r
	return {}


static func _clip(v: Variant, n: int) -> String:
	if typeof(v) != TYPE_STRING:
		return ""
	return str(v).replace("\n", " ").replace("\r", " ").replace("\t", " ").strip_edges().substr(0, n)


## A saved record, checked: entries of a place of the world with its kind, a name and a place on the map; the rest dropped, the list at its limit.
static func clean(v: Variant) -> Array:
	var out: Array = []
	if typeof(v) != TYPE_ARRAY:
		return out
	var seen := {}
	for e in v:
		if typeof(e) != TYPE_DICTIONARY:
			continue
		var r: Dictionary = e
		var ok := typeof(r.get("id")) == TYPE_STRING
		for k in ["x", "z"]:
			if typeof(r.get(k)) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(float(r[k])) or absf(float(r[k])) > 1.0e9:
				ok = false
		if not ok:
			continue
		var id := str(r["id"])
		var q := parse(id)
		var x := int(r["x"])
		var z := int(r["z"])
		if q.is_empty() or seen.has(id) or not GameWorldGen.in_world(x, z):
			continue
		seen[id] = true
		var nm := _clip(r.get("name", ""), int(setting("name_max")))
		var out_r := {"id": id, "type": str(q["kind"]), "name": nm if nm != "" else id, "x": x, "z": z, "v": 1 if typeof(r.get("v")) in [TYPE_INT, TYPE_FLOAT] and int(r["v"]) == 1 else 0}
		if str(q["kind"]) == "town":
			var arch := _clip(r.get("arch", ""), 24)
			out_r["arch"] = arch
		out.append(out_r)
		if out.size() >= int(setting("known_max")):
			break
	return out


## Sets a place down in the record (`visited` marks it walked into): true when the record changed. At its limit a chart makes no room, and a
## visit takes the place of the oldest place only charted (else the oldest of all).
static func note(d: GameDynasty, p: Dictionary, visited: bool) -> bool:
	var id := str(p.get("id", ""))
	if parse(id).is_empty():
		return false
	for r in d.far_known:
		if str(r["id"]) == id:
			if visited and int(r["v"]) != 1:
				r["v"] = 1
				return true
			return false
	if d.far_known.size() >= int(setting("known_max")):
		if not visited:
			return false
		var drop := 0
		for i in d.far_known.size():
			if int(d.far_known[i]["v"]) == 0:
				drop = i
				break
		d.far_known.remove_at(drop)
	var e := {"id": id, "type": str(p["type"]), "name": _clip(p.get("name", ""), int(setting("name_max"))), "x": int(p["x"]), "z": int(p["z"]), "v": 1 if visited else 0}
	if str(p["type"]) == "town":
		e["arch"] = str(p.get("archetype", ""))
	d.far_known.append(e)
	return true


## The heir stands at (x, z): a far place whose ground holds the tile is a place visited. The step is cheap while the heir stays on the
## ground of the place last noted for this same dynasty (another game or a loaded save is noted afresh). The place's id when the heir has just
## come to it, else "".
static func note_visit(d: GameDynasty, x: int, z: int) -> String:
	if d.get_instance_id() != _last_owner:
		_last_owner = d.get_instance_id()
		_last_visit = ""
	if GameFarPlaces.loaded_blocks().is_empty() or GameWorldGen.in_home(x, z):
		return ""
	var p := GameFarPlaces.place_at(x, z)
	if p.is_empty():
		_last_visit = ""
		return ""
	var id := str(p["id"])
	if id == _last_visit and int(record(d, id).get("v", 0)) == 1:
		return ""   # (and still in the record: nothing has taken it out meanwhile)
	_last_visit = id
	note(d, p, true)
	return id


## The marks of the far world in a rectangle of tiles for the maps: [{id, name, type, kind, x, z, visited, known, charted, here}]. The family's
## record first, then the places of the blocks streamed round the heir that it has not noted (a town is named; the rest are unknown).
## At most `marks_max`.
static func marks(d: GameDynasty, rect: Rect2i) -> Array:
	var out: Array = []
	var seen := {}
	var cap := int(setting("marks_max"))
	for r in d.far_known:
		var at := Vector2i(int(r["x"]), int(r["z"]))
		if not rect.has_point(at):
			continue
		seen[str(r["id"])] = true
		out.append({"id": str(r["id"]), "name": str(r["name"]), "type": str(r["type"]), "kind": str(r["type"]), "x": at.x, "z": at.y, "visited": int(r["v"]) == 1, "known": true, "charted": int(r["v"]) == 0})
		if out.size() >= cap:
			return out
	for h in GameKingdom.holdings(d):   # a far town of the house's own stays on the map, even once the record has let it go; so does what it raised out there
		var at := Vector2i(int(h["x"]), int(h["z"]))
		if (is_far_town(str(h["id"])) or (h.has("site") and not GameWorldGen.in_home(at.x, at.y))) and not seen.has(str(h["id"])) and rect.has_point(at):
			seen[str(h["id"])] = true
			out.append({"id": str(h["id"]), "name": str(h["name"]), "type": "town", "kind": str(h["kind"]), "x": at.x, "z": at.y, "visited": true, "known": true, "charted": false})
	for p in GameLeague.pacts(d):   # so does one it deals with
		var at := Vector2i(int(p["x"]), int(p["z"]))
		if is_far_town(str(p["id"])) and not seen.has(str(p["id"])) and rect.has_point(at):
			seen[str(p["id"])] = true
			out.append({"id": str(p["id"]), "name": str(p["name"]), "type": "town", "kind": "town", "x": at.x, "z": at.y, "visited": true, "known": true, "charted": false})
	if GameFarPlaces.seed_now() == d.seed_value:
		for p in GameFarPlaces.loaded_places():
			var at := Vector2i(int(p["x"]), int(p["z"]))
			if not rect.has_point(at) or seen.has(str(p["id"])):
				continue
			var town := str(p["type"]) == "town"
			out.append({"id": str(p["id"]), "name": str(p["name"]) if town else text("unknown"), "type": str(p["type"]), "kind": str(p["type"]), "x": at.x, "z": at.y,
				"visited": false, "known": town, "charted": false})
			if out.size() >= cap:
				break
	return out


## The mark with an id (the record's, else a loaded place's): {} for none.
static func mark(d: GameDynasty, id: String) -> Dictionary:
	var q := parse(id)
	if q.is_empty() and not GameSettle.is_own(id):
		return {}
	var r := record(d, id)
	if not r.is_empty():
		return {"id": id, "name": str(r["name"]), "type": str(r["type"]), "kind": str(r["type"]), "x": int(r["x"]), "z": int(r["z"]), "visited": int(r["v"]) == 1, "known": true, "charted": int(r["v"]) == 0}
	for m in marks(d, GameWorldGen.bounds()):
		if str(m["id"]) == id:
			return m
	return {}


## The kind's word for a card ("town", "dungeon", "wilds").
static func kind_name(kind: String) -> String:
	return GameWorldMap.text("kind_" + kind) if GameWorldMap.data()["text"].has("kind_" + kind) else kind


# ---------------------------------------------------------------- charting

static func chart_cost(d: GameDynasty) -> int:
	return maxi(1, int(round(float(setting("chart_gold")) * GameItems.price_mult(d))))


## Why the block `b` cannot be charted by a heir standing at `from` ("" when it can).
static func chart_why(d: GameDynasty, b: Vector2i, from: Vector2i) -> String:
	var v := {"heir": d.heir.name, "reach": int(setting("chart_reach")), "max": int(setting("known_max"))}
	if not GameFarPlaces.exists(b):
		return text("chart_bad", v)
	var hb := GameFarPlaces.block_of(from.x, from.y)
	if maxi(absi(hb.x - b.x), absi(hb.y - b.y)) > int(setting("chart_reach")):
		return text("chart_far", v)
	var places := GameFarPlaces.places_of(d.seed_value, b)
	if places.is_empty():
		return text("chart_empty", v)
	var fresh := 0
	for p in places:
		if record(d, str(p["id"])).is_empty():
			fresh += 1
	if fresh == 0:
		return text("chart_done_all", v)
	if d.far_known.size() + fresh > int(setting("known_max")):
		return text("chart_full", v)
	var gold := chart_cost(d)
	if d.heir.gold < gold:
		v["gold"] = GameText.num(gold)
		v["have"] = GameText.num(d.heir.gold)
		return text("chart_poor", v)
	return ""


## Charts a block: {ok, text}. The places of the block are set down as charted (named on the map, flyable to), the gold is paid.
static func chart(d: GameDynasty, b: Vector2i, from: Vector2i) -> Dictionary:
	var why := chart_why(d, b, from)
	if why != "":
		return {"ok": false, "text": why}
	var gold := chart_cost(d)
	d.heir.gold -= gold
	var n := 0
	for p in GameFarPlaces.places_of(d.seed_value, b):
		if note(d, p, false):
			n += 1
	return {"ok": true, "text": text("charted", {"heir": d.heir.name, "gold": GameText.num(gold), "n": n})}


# ---------------------------------------------------------------- the airship's berths

## A far town's mooring mast, or a landing field's tile (NONE for anything else, or a far town that is not in the world).
static func mast(id: String) -> Vector2i:
	if is_landing(id):
		return landing_tile(id)
	if not is_far_town(id):
		return NONE
	var p := place_of(GameFarPlaces.seed_now(), id)
	if p.is_empty():
		return NONE
	return mast_at(GameFarPlaces.seed_now(), id, int(p["x"]), int(p["z"]))


## The mast of the far town `id` whose anchor is (x, z), worked out from them alone (no block is made: the beacons ask it of every town the
## family has visited): in a game with town plans by its market square (GameTownPlan.far_mast, which the town's plan keeps open), else
## `mast_offset` from the anchor. The first town plans (town_gen 1) put it by the square where the town's own plan found room
## (`_first_mast`).
static func mast_at(seed_value: int, id: String, x: int, z: int) -> Vector2i:
	if GameTownPlan.gen_now() >= 2:
		return Vector2i(x, z) + GameTownPlan.far_mast(seed_value, id)
	if GameTownPlan.gen_now() == 1:
		var m := _first_mast(seed_value, id)
		if m != NONE:
			return Vector2i(x, z) + m
	var off: Array = setting("mast_offset")
	return Vector2i(x + int(off[0]), z + int(off[1]))


## A far town's mast in a game with the first town plans (town_gen 1): the `mast` its plan found by the market square (an offset from the
## anchor), NONE for a town with no plan (the archetype's layout: `mast_offset`). That takes the town's block and plan, so each is kept.
static func _first_mast(seed_value: int, id: String) -> Vector2i:
	var key := "%d|%s" % [seed_value, id]
	if _first_masts.has(key):
		return _first_masts[key]
	var m := NONE
	var q := parse(id)
	var b := Vector2i(int(q.get("bx", 0)), int(q.get("bz", 0)))
	if not q.is_empty() and GameFarPlaces.exists(b):
		var here := seed_value == GameFarPlaces.seed_now()   # (the far world in play: its blocks and plans kept; another seed's made aside, pure)
		for p in (GameFarPlaces.places_of(seed_value, b) if here else GameFarPlaces._make(seed_value, b, 1)["places"]):
			if str(p["id"]) == id:
				var plan := GameFarPlaces.plan_of(p) if here else GameFarPlaces.make_plan(seed_value, p, 1)
				if plan.has("mast"):
					m = plan["mast"]
	if _first_masts.size() >= SPOTS_KEEP:
		_first_masts = {}
	_first_masts[key] = m
	return m


## The berth whose mast is within `reach` tiles of a tile: a far town loaded round it, or the landing field the ship rides at. "" for none.
static func berth_near(x: int, z: int, reach: float, d: GameDynasty = null) -> String:
	if d != null and is_landing(GameAirship.moored(d)):
		var lt := landing_tile(GameAirship.moored(d))
		if Vector2(lt - Vector2i(x, z)).length() <= reach:
			return GameAirship.moored(d)
	if GameFarPlaces.loaded_blocks().is_empty():
		return ""
	for a in GameWorldGen.zones_near(float(x), float(z), 60.0):
		if a.has("group") and str(a["type"]) == "town":
			var m := mast(str(a["id"]))
			if m != NONE and Vector2(m - Vector2i(x, z)).length() <= reach:
				return str(a["id"])
	return ""


## The masts of far towns loaded in a rectangle, and the landing field the ship rides at: [{town, x, z}] (for the screen).
static func masts_in(rect: Rect2i, d: GameDynasty = null) -> Array:
	var out: Array = []
	if d != null and is_landing(GameAirship.moored(d)):
		var lt := landing_tile(GameAirship.moored(d))
		if rect.has_point(lt):
			out.append({"town": GameAirship.moored(d), "x": lt.x, "z": lt.y})
	if GameFarPlaces.loaded_blocks().is_empty():
		return out
	var c := rect.get_center()
	for a in GameWorldGen.zones_near(float(c.x), float(c.y), float(maxi(rect.size.x, rect.size.y)) * 0.5 + 60.0):
		if a.has("group") and str(a["type"]) == "town":
			var m := mast(str(a["id"]))
			if m != NONE and rect.has_point(m):
				out.append({"town": str(a["id"]), "x": m.x, "z": m.y})
	return out


## The berth the heir stands at, for starting a flight or a beacon trip: a home town's ground, a far town's ground, or the landing field the ship rides at.
static func berth_here(sb: GameSandbox) -> String:
	var here := GameTravel.town_at(sb.heir.x, sb.heir.y)
	if here != "":
		return here
	if not GameWorldGen.in_home(sb.heir.x, sb.heir.y):
		var p := GameFarPlaces.place_at(sb.heir.x, sb.heir.y)
		if not p.is_empty() and str(p["type"]) == "town":
			return str(p["id"])
		var land := berth_near(sb.heir.x, sb.heir.y, float(setting("landing_reach")), sb.d)
		if is_landing(land):
			return land
	return ""


# ---------------------------------------------------------------- finding ground to set down on

## Whether the heir can stand on a tile: in the world, dry, and clear of a tree, a building or a wall.
static func standable(ground: Dictionary, t: Vector2i) -> bool:
	return GameWorldGen.in_world(t.x, t.y) and GamePath.passable(ground, Vector3i(t.x, GameBuild.SURFACE, t.y), {"water": false, "ignore_blocks": false})


## The tile nearest to `t` (rings of one tile out to `r`, each ring in the same order) where `ok` holds, or NONE.
static func free_near(t: Vector2i, r: int, ok: Callable) -> Vector2i:
	if ok.call(t):
		return t
	for k in range(1, r + 1):
		for dz in range(-k, k + 1):
			for dx in range(-k, k + 1):
				if maxi(absi(dx), absi(dz)) != k:
					continue
				var c := t + Vector2i(dx, dz)
				if ok.call(c):
					return c
	return NONE


## A landing field near an aim: a tile where both it and the tile beside it (`airship arrive`) are dry and clear, so the ship can ride there and
## the heir step off. First round the aim at one tile (`land_search`), then in rings of `land_step` out to `land_search_far` over ground the
## fields say is land. NONE when there is none.
static func find_land(d: GameDynasty, aim: Vector2i) -> Vector2i:
	aim = GameMapWindow.clamp_to_world(aim)
	GameFarPlaces.follow(d.seed_value, aim.x, aim.y)
	var ground := GamePath.world_ground(d)
	var a: Array = GameAirship.setting("arrive")
	var beside := Vector2i(int(a[0]), int(a[1]))
	var ok := func(t: Vector2i) -> bool: return standable(ground, t) and standable(ground, t + beside)
	var t := free_near(aim, int(setting("land_search")), ok)
	if t != NONE:
		return t
	var step := int(setting("land_step"))
	var far := int(setting("land_search_far"))
	var k := step
	while k <= far:
		for dz in range(-k, k + 1, step):
			for dx in range(-k, k + 1, step):
				if maxi(absi(dx), absi(dz)) != k:
					continue
				var c := aim + Vector2i(dx, dz)
				if GameWorldGen.in_world(c.x, c.y) and GameMapWindow.kind_of_tile(d.seed_value, c.x, c.y) != "water":
					var f := free_near(c, 2, ok)
					if f != NONE:
						return f
		k += step
	return NONE


## Where the heir is set down at a berth (the mast's tile and the one `arrive` beside it, or the nearest free tile to that): NONE when there is none.
static func arrival_tile(d: GameDynasty, id: String) -> Vector2i:
	var m := GameAirship.mast(id)
	if m == NONE:
		return NONE
	var a: Array = GameAirship.setting("arrive")
	var want := m + Vector2i(int(a[0]), int(a[1]))
	if not is_berth(id):
		return want
	GameFarPlaces.follow(d.seed_value, want.x, want.y)
	var ground := GamePath.world_ground(d)
	return free_near(want, 12, func(t: Vector2i) -> bool: return standable(ground, t))


# ---------------------------------------------------------------- the cost of a trip

## The gold of a trip of `n` tiles at an hull's upkeep: one upkeep for each `tiles_per_upkeep` tiles started.
static func trips(n: int) -> int:
	return maxi(1, ceili(float(n) / float(setting("tiles_per_upkeep"))))


# ---------------------------------------------------------------- flying to a spot

## Why the family's ship cannot fly from where the heir stands to a landing near `aim` ("" when it can; the land itself is looked for in `fly_spot`).
static func spot_refusal(sb: GameSandbox, aim: Vector2i) -> String:
	var d := sb.d
	var v := {"heir": d.heir.name, "ship": GameAirship.ship_name(d), "name": text("landing_name", {"x": aim.x, "z": aim.y})}
	if not GameWorldGen.in_world(aim.x, aim.y):
		return GameAirship.text("fly_no_town", v)
	if not GameAirship.owned(d):
		return GameAirship.text("fly_no_ship", {"where": ", ".join(PackedStringArray((GameShops.def(str(GameAirship.setting("shop"))).get("towns", []) as Array).map(func(t): return GameTravel.name_of(str(t))))), "heir": d.heir.name})
	if d.battle != null:
		return GameAirship.text("fly_fight", v)
	if sb.space != "world":
		return GameAirship.text("fly_indoors", v)
	if sb.heir_y != GameBuild.SURFACE:
		return GameAirship.text("fly_upstairs", v)
	if not GameClock.running(d):
		return GameAirship.text("fly_busy", v)
	var here := berth_here(sb)
	if here == "":
		return GameAirship.text("fly_not_town", v)
	if GameAirship.moored(d) != here:
		v["town"] = GameTravel.name_of(GameAirship.moored(d))
		return GameAirship.text("fly_elsewhere", v)
	var mm := GameAirship.mast(here)
	var n := GameTravel.tiles(mm, aim)
	var gold := GameAirship.upkeep(d, str(d.airship["kind"])) * trips(n)
	if d.heir.gold < gold:
		v["gold"] = GameText.num(gold)
		v["have"] = GameText.num(d.heir.gold)
		return GameAirship.text("fly_poor", v)
	return ""


## Flies the ship to dry ground near `aim`: {ok, text}. The upkeep is paid (`trips`), the clock runs the flight, the heir is set down beside the
## landing field and the ship is moored there (`land:X:Z`).
static func fly_spot(sb: GameSandbox, aim: Vector2i) -> Dictionary:
	var why := spot_refusal(sb, aim)
	if why != "":
		return {"ok": false, "text": why}
	var d := sb.d
	var land := find_land(d, aim)
	if land == NONE:
		return {"ok": false, "text": text("fly_no_land", {"tiles": int(setting("land_search_far"))})}
	var from := GameAirship.moored(d)
	var n := GameTravel.tiles(GameAirship.mast(from), land)
	var gold := GameAirship.upkeep(d, str(d.airship["kind"])) * trips(n)
	var a: Array = GameAirship.setting("arrive")
	d.heir.gold -= gold
	var msgs: Array = []
	GameClock.feed(d, GameAirship.seconds(d, from, landing_id(land)), msgs)
	for m in msgs:
		sb.log.append({"kind": "travel", "text": str(m.get("text", m)) if m is Dictionary else str(m)})
	var id := landing_id(land)
	d.airship["moored"] = id
	GameTravel.set_down(sb, land + Vector2i(int(a[0]), int(a[1])), id)
	var line := text("flown_far", {"heir": d.heir.name, "ship": GameAirship.ship_name(d), "from": GameTravel.name_of(from), "name": name_of(id), "tiles": GameText.num(n), "gold": GameText.num(gold)})
	sb.log.append({"kind": "travel", "text": line})
	return {"ok": true, "text": line}


## The far places the family could fly to, nearest first, for the airship panel: [{id, name, type, x, z, tiles, dir, days, gold}] (at most `max`),
## from the berth the ship is moored at.
static func far_routes(sb: GameSandbox, max_rows: int = 12) -> Array:
	var d := sb.d
	var out: Array = []
	if not GameAirship.owned(d):
		return out
	var from := GameAirship.mast(GameAirship.moored(d))
	if from == NONE:
		return out
	var kind := str(d.airship["kind"])
	_learn(d)
	for r in d.far_known:
		if str(r["id"]) == GameAirship.moored(d):
			continue
		var at := Vector2i(int(r["x"]), int(r["z"]))
		var n := GameTravel.tiles(from, at)
		out.append({"id": str(r["id"]), "name": str(r["name"]), "type": str(r["type"]), "x": at.x, "z": at.y, "tiles": n, "dir": GameTravel.compass(from, at),
			"days": GameTravelTime.days("airship", n, GameAirship.pace(kind)), "gold": GameAirship.upkeep(d, kind) * trips(n)})
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["tiles"]) < int(b["tiles"]) or (int(a["tiles"]) == int(b["tiles"]) and str(a["id"]) < str(b["id"])))
	return out.slice(0, max_rows)


# ---------------------------------------------------------------- beacons

## The beacons: every home town with a mast, and every far town the family has visited: [{id, name, tile}].
static func beacons(d: GameDynasty) -> Array:
	_learn(d)
	var out: Array = []
	for t in GameTravel.towns():
		var m := GameAirship.mast(str(t))
		if m != NONE:
			out.append({"id": str(t), "name": GameTravel.name_of(str(t)), "tile": m})
	for r in d.far_known:
		if str(r["type"]) == "town" and int(r["v"]) == 1:   # (from the record: no block is made for a town long left behind)
			out.append({"id": str(r["id"]), "name": str(r["name"]), "tile": mast_at(d.seed_value, str(r["id"]), int(r["x"]), int(r["z"]))})
	return out


static func is_beacon(d: GameDynasty, id: String) -> bool:
	for b in beacons(d):
		if str(b["id"]) == id:
			return true
	return false


## What a beacon trip of `n` tiles costs: {tiles, gold, days, seconds} (the time is travel_time.json's `beacon` rate, GameTravelTime; the gold
## a tile beyond `beacon.gold_far_from` tiles is `gold_far_mult` of the rest).
static func beacon_charge(d: GameDynasty, n: int) -> Dictionary:
	var bs: Dictionary = setting("beacon")
	var near := mini(n, int(bs["gold_far_from"]))
	var gold := (float(near) + float(n - near) * float(bs["gold_far_mult"])) * float(bs["gold_per_tile"])
	var days := GameTravelTime.days("beacon", n)
	return {"tiles": n, "gold": maxi(int(round(float(bs["min"]) * GameItems.price_mult(d))), int(ceil(gold * GameItems.price_mult(d)))), "days": days, "seconds": GameTravelTime.seconds_of(days)}


## Why the heir cannot pass through the beacon here to the one at `id` ("" when they can).
static func beacon_refusal(sb: GameSandbox, id: String) -> String:
	var d := sb.d
	var v := {"heir": d.heir.name}
	var dest := GameAirship.mast(id)
	if dest == NONE or not is_beacon(d, id):
		v["name"] = name_of(id) if name_of(id) != "" else GameTravel.name_of(id)
		return text("beacon_unlit", v)
	v["name"] = GameTravel.name_of(id)
	if d.battle != null:
		return GameAirship.text("fly_fight", v)
	if sb.space != "world":
		return GameAirship.text("fly_indoors", v)
	if sb.heir_y != GameBuild.SURFACE:
		return GameAirship.text("fly_upstairs", v)
	if not GameClock.running(d):
		return GameAirship.text("fly_busy", v)
	var here := berth_here(sb)
	if here == "" or is_landing(here):
		return text("beacon_not_at", v)
	if here == id:
		return text("beacon_same", v)
	if GameTravel.is_town(here) and GameTravel.is_town(id):
		return text("beacon_home", v)
	var ch := beacon_charge(d, GameTravel.tiles(GameAirship.mast(here), dest))
	if d.heir.gold < int(ch["gold"]):
		v["gold"] = GameText.num(int(ch["gold"]))
		v["have"] = GameText.num(d.heir.gold)
		return text("beacon_poor", v)
	return ""


## The beacons the heir could pass to from here, nearest first, for the airship panel: [{id, name, tiles, dir, days, gold, why}].
static func beacon_routes(sb: GameSandbox) -> Array:
	var d := sb.d
	var out: Array = []
	var here := berth_here(sb)
	var from := GameAirship.mast(here) if here != "" else NONE
	for b in beacons(d):
		var id := str(b["id"])
		if id == here or (GameTravel.is_town(here) and GameTravel.is_town(id)):   # (the home map has its roads, coaches, gates and ships)
			continue
		var row := {"id": id, "name": str(b["name"]), "tiles": 0, "dir": "", "days": 0.0, "gold": 0, "why": beacon_refusal(sb, id)}
		if from != NONE:
			var n := GameTravel.tiles(from, b["tile"])
			var ch := beacon_charge(d, n)
			row["tiles"] = n
			row["dir"] = GameTravel.compass(from, b["tile"])
			row["days"] = float(ch["days"])
			row["gold"] = int(ch["gold"])
		out.append(row)
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["tiles"]) < int(b["tiles"]) or (int(a["tiles"]) == int(b["tiles"]) and str(a["id"]) < str(b["id"])))
	return out


## Passes through the beacon at the heir's mast to the one at `id`: {ok, text}. The gold is paid, the clock runs the trip, the heir is set down at
## the far mast with the party (as an airship sets them down; the ship itself stays where it is moored).
static func beacon(sb: GameSandbox, id: String) -> Dictionary:
	var why := beacon_refusal(sb, id)
	if why != "":
		return {"ok": false, "text": why}
	var d := sb.d
	var here := berth_here(sb)
	var n := GameTravel.tiles(GameAirship.mast(here), GameAirship.mast(id))
	var to := arrival_tile(d, id)
	if to == NONE:
		return {"ok": false, "text": text("fly_no_land", {"tiles": 12})}
	var ch := beacon_charge(d, n)
	d.heir.gold -= int(ch["gold"])
	var msgs: Array = []
	GameClock.feed(d, float(ch["seconds"]), msgs)
	for m in msgs:
		sb.log.append({"kind": "travel", "text": str(m.get("text", m)) if m is Dictionary else str(m)})
	GameTravel.set_down(sb, to, id)
	var line := text("beaconed", {"heir": d.heir.name, "from": GameTravel.name_of(here), "name": GameTravel.name_of(id), "tiles": GameText.num(n), "gold": GameText.num(int(ch["gold"]))})
	sb.log.append({"kind": "travel", "text": line})
	return {"ok": true, "text": line}


# ---------------------------------------------------------------- the data

const TEXT_KEYS := ["level_line", "btn_level", "unknown", "far_title", "far_distance", "far_known", "far_charted", "far_unknown", "btn_chart", "btn_fly_far", "btn_beacon",
	"btn_pin_far", "btn_unpin_far", "spot_far", "chart_bad", "chart_done_all", "chart_far", "chart_poor", "chart_full", "chart_empty", "charted", "fly_no_land", "fly_far_title",
	"fly_far_row", "fly_spot", "flown_far", "beacon_title", "beacon_row", "beacon_not_at", "beacon_same", "beacon_unlit", "beacon_poor",
	"beaconed", "beacon_home", "landing_name", "landing_note", "map_far_line", "mini_far"]


static func validate() -> Array:
	return problems(data())


static func problems(dat: Dictionary) -> Array:
	var bad: Array = []
	for k in ["settings", "levels", "text"]:
		if not dat.has(k):
			bad.append("far_travel.json: %s is missing" % k)
	if not bad.is_empty():
		return bad
	var s: Dictionary = dat["settings"]
	for k in ["known_max", "chart_gold", "chart_reach", "mast_offset", "name_max", "land_search", "land_search_far", "land_step", "tiles_per_upkeep",
			"landing_reach", "marks_max", "cache_max", "beacon"]:
		if not s.has(k):
			bad.append("far_travel.json: settings.%s is missing" % k)
	if not bad.is_empty():
		return bad
	for k in ["known_max", "chart_gold", "chart_reach", "name_max", "land_search", "land_step", "tiles_per_upkeep", "marks_max", "cache_max"]:
		if int(s[k]) < 1:
			bad.append("far_travel.json: settings.%s must be at least 1" % k)
	if int(s["land_search_far"]) < int(s["land_step"]):
		bad.append("far_travel.json: land_search_far must be at least land_step")
	if int(s["known_max"]) > 1000 or int(s["marks_max"]) > 5000 or int(s["cache_max"]) > 64:
		bad.append("far_travel.json: the limits are too large to be bounded (known_max 1000, marks_max 5000, cache_max 64)")
	if float(s["landing_reach"]) < 1.0:
		bad.append("far_travel.json: landing_reach must be at least 1")
	if s.has("cruise_from") or s.has("cruise_mult") or (typeof(s["beacon"]) == TYPE_DICTIONARY and (s["beacon"] as Dictionary).has("seconds_per_tile")):
		bad.append("far_travel.json: a trip's time is travel_time.json's now (days a tile): cruise_from, cruise_mult and beacon.seconds_per_tile are gone")
	if (s["mast_offset"] as Array).size() != 2:
		bad.append("far_travel.json: mast_offset is no [dx, dz]")
	var bs: Dictionary = s["beacon"]
	for k in ["gold_per_tile", "gold_far_mult", "min", "gold_far_from"]:
		if not bs.has(k) or float(bs[k]) <= 0.0:
			bad.append("far_travel.json: settings.beacon.%s must be above 0" % k)
	for k in TEXT_KEYS:
		if str(dat["text"].get(k, "")).strip_edges() == "":
			bad.append("far_travel.json: text.%s is missing" % k)
	if bad.is_empty() and dat == data():
		bad.append_array(GameMapWindow.validate())
	return bad
