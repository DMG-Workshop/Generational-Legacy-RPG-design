## Airships (data/world/airships.json; drawn by ui/play/airship_art.gd, the mast's panel is ui/play/airship_panel.gd). The family buys a hull
## at the shipwright (the shop of `settings.shop`, its `airship` service row) for gold, or has one built there from the stores' materials and a
## fee; prices go through GameItems.price_mult as a shop's do. The ship is `GameDynasty.airship` ({kind, name, moored: a town's place id},
## saved only when owned, loaded clean by `load_state`). Each town has a mooring mast, a tile that is a pure function of the town (an offset
## from its anchor in `masts`, on its cleared ground, off its buildings, walls, doors and road posts; `validate` checks every town on a few
## seeds). Use at the mast (GameSandbox.use) opens the panel, and `fly` takes the heir from the town the ship is moored at to another town's
## mast: the upkeep is paid in gold, the days of the flight pass on the world clock (travel_time.json's `airship` rate a tile times the hull's
## `pace`, GameTravelTime, fed to GameClock.feed; quicker than a coach), and the
## heir is set down beside the far mast (GameTravel.set_down: the party beside them, the old place's creatures left, the town arrived at, a
## pin on it taken off) and the ship is moored there. City to city only: there is no free flight yet. No die of the dynasty's is drawn, and
## nothing in the rules of a life (the autopilot) ever asks for any of it.
class_name GameAirship
extends RefCounted

const PATH := "res://data/world/airships.json"
const NONE := GameWorldGen.NOWHERE

static var _cache: Dictionary = {}


static func data() -> Dictionary:
	if _cache.is_empty():
		_cache = GameData.load_json(PATH)
	return _cache


static func setting(key: String) -> Variant:
	return data()["settings"][key]


static func text(key: String, vals: Dictionary = {}) -> String:
	return GameText.fill(str(data()["text"].get(key, key)), vals)


# ---------------------------------------------------------------- the hulls

static func hulls() -> Array:
	return data()["hulls"]


static func hull(kind: String) -> Dictionary:
	for h in hulls():
		if str(h["id"]) == kind:
			return h
	return {}


static func hull_name(kind: String) -> String:
	return str(hull(kind).get("name", kind))


## The shop row that sells and builds them (a `services` row of kind "airship"), or {} at a shop that has none.
static func row(shop_id: String) -> Dictionary:
	for sv in GameShops.def(shop_id).get("services", []):
		if str(sv.get("kind", "")) == "airship":
			return sv
	return {}


static func price(d: GameDynasty, kind: String) -> int:
	return maxi(1, int(round(float(hull(kind).get("price", 0)) * GameItems.price_mult(d))))


static func build_fee(d: GameDynasty, kind: String) -> int:
	return maxi(1, int(round(float(hull(kind).get("build", {}).get("fee", 0)) * GameItems.price_mult(d))))


static func upkeep(d: GameDynasty, kind: String) -> int:
	return maxi(1, int(round(float(hull(kind).get("upkeep", 0)) * GameItems.price_mult(d))))


## How much of travel_time.json's `airship` rate a tile the hull takes (1 is the rate; under 1 is quicker).
static func pace(kind: String) -> float:
	return maxf(0.01, float(hull(kind).get("pace", 1.0)))


## Tiles the hull flies in a day, for the shop's row.
static func tiles_per_day(kind: String) -> int:
	return int(round(1.0 / maxf(0.000001, GameTravelTime.days_per_tile("airship", pace(kind)))))


## The materials a hull is built from, as text ("40 planks, 20 hemp").
static func need_text(kind: String) -> String:
	var parts: Array = []
	var mats: Dictionary = hull(kind).get("build", {}).get("materials", {})
	for m in mats:
		parts.append("%d %s" % [int(mats[m]), GameMaterials.name_of(str(m)).to_lower()])
	return ", ".join(PackedStringArray(parts))


## What the stores still lack for a hull, as text ("" when they hold it all).
static func missing_text(d: GameDynasty, kind: String) -> String:
	var parts: Array = []
	var mats: Dictionary = hull(kind).get("build", {}).get("materials", {})
	for m in mats:
		var short := int(mats[m]) - GameCraft.have(d, str(m))
		if short > 0:
			parts.append("%d %s" % [short, GameMaterials.name_of(str(m)).to_lower()])
	return ", ".join(PackedStringArray(parts))


## A new ship's name: a hash of the seed, the generation and the hull (no dice).
static func name_for(d: GameDynasty, kind: String) -> String:
	var names: Array = setting("names")
	return str(names[absi(hash([d.seed_value, "airship", d.gen, kind])) % names.size()])


static func owned(d: GameDynasty) -> bool:
	return not d.airship.is_empty()


static func ship_name(d: GameDynasty) -> String:
	return str(d.airship.get("name", ""))


static func moored(d: GameDynasty) -> String:
	return str(d.airship.get("moored", ""))


# ---------------------------------------------------------------- buying and building

## Why the hull cannot be bought (`build` false) or built (`build` true) here and now, "" when it can.
static func refusal(d: GameDynasty, kind: String, build: bool) -> String:
	var shop := str(setting("shop"))
	if hull(kind).is_empty():
		return text("unknown_hull")
	if not d.world.has_service(shop) or row(shop).is_empty():
		return text("no_shop")
	var shut := GameShops.shut_line(d, shop)
	if shut != "":
		return shut
	if d.battle != null:
		return text("fly_fight")
	if owned(d):
		return text("owned", {"ship": ship_name(d)})
	var gold := build_fee(d, kind) if build else price(d, kind)
	if d.heir.gold < gold:
		return text("poor", {"heir": d.heir.name, "gold": GameText.num(gold), "have": GameText.num(d.heir.gold)})
	if build:
		var lack := missing_text(d, kind)
		if lack != "":
			return text("no_materials", {"hull": hull_name(kind), "need": need_text(kind), "missing": lack})
	return ""


## Buys a hull for gold: {ok, text}. The ship is moored at the town of the shop.
static func buy(d: GameDynasty, kind: String) -> Dictionary:
	var why := refusal(d, kind, false)
	if why != "":
		return {"ok": false, "text": why}
	var gold := price(d, kind)
	d.heir.gold -= gold
	_launch(d, kind)
	return {"ok": true, "text": text("bought", {"heir": d.heir.name, "hull": hull_name(kind), "ship": ship_name(d), "gold": GameText.num(gold), "town": GameTravel.name_of(moored(d))})}


## Has a hull built from the stores' materials and a fee: {ok, text}.
static func build(d: GameDynasty, kind: String) -> Dictionary:
	var why := refusal(d, kind, true)
	if why != "":
		return {"ok": false, "text": why}
	var gold := build_fee(d, kind)
	var mats: Dictionary = hull(kind)["build"]["materials"]
	for m in mats:
		GameCraft.add_material(d, str(m), -int(mats[m]))
	d.heir.gold -= gold
	_launch(d, kind)
	return {"ok": true, "text": text("built", {"town": GameTravel.name_of(moored(d)), "ship": ship_name(d), "hull": hull_name(kind), "need": need_text(kind), "gold": GameText.num(gold)})}


static func _launch(d: GameDynasty, kind: String) -> void:
	d.airship = {"kind": kind, "name": name_for(d, kind), "moored": str(d.world.location)}


# ---------------------------------------------------------------- the masts

## A town's mooring mast (NONE for a place with none).
static func mast(town: String) -> Vector2i:
	if town.begins_with("far:") or town.begins_with("land:"):   # a far town's mast or a landing field (GameFarTravel)
		return GameFarTravel.mast(town)
	var off: Variant = data()["masts"].get(town)
	var at := GameTravel.anchor_tile(town)
	if off == null or at == GameTravel.NONE:
		return NONE
	return at + Vector2i(int(off[0]), int(off[1]))


## Where the heir is set down at a town's mast.
static func arrival(town: String) -> Vector2i:
	var m := mast(town)
	if m == NONE:
		return NONE
	var a: Array = setting("arrive")
	return m + Vector2i(int(a[0]), int(a[1]))


## The town whose mast is within `use_reach` of a tile ("" for none): a home town's, or, given the dynasty, the far town loaded there or the
## landing field the family's ship rides at.
static func mast_near(x: int, z: int, d: GameDynasty = null) -> String:
	var reach := float(setting("use_reach"))
	for town in data()["masts"]:
		var m := mast(str(town))
		if m != NONE and Vector2(m - Vector2i(x, z)).length() <= reach:
			return str(town)
	if GameWorldGen.in_home(x, z) and d == null:
		return ""
	return GameFarTravel.berth_near(x, z, reach, d)


## The masts with a tile in a rectangle: [{town, x, z}] (for the screen to draw the moored ship): the home towns', and, given the dynasty, the far
## towns' loaded there and the landing field the ship rides at.
static func masts_in(rect: Rect2i, d: GameDynasty = null) -> Array:
	var out: Array = []
	for town in data()["masts"]:
		var m := mast(str(town))
		if m != NONE and rect.has_point(m):
			out.append({"town": str(town), "x": m.x, "z": m.y})
	if not GameWorldGen.in_home(rect.get_center().x, rect.get_center().y, -200):   # (on the home map, with its margin, no far town or landing is near)
		out.append_array(GameFarTravel.masts_in(rect, d))
	return out


## The line Use at the mast says.
static func mast_line(d: GameDynasty, town: String) -> String:
	if moored(d) == town:
		return text("mast_ship", {"town": GameTravel.name_of(town), "ship": ship_name(d)})
	return text("mast_empty", {"town": GameTravel.name_of(town)})


# ---------------------------------------------------------------- flying

static func tiles(from_town: String, to_town: String) -> int:
	return GameTravel.tiles(mast(from_town), mast(to_town))


## Days a flight from one berth's mast to another's takes (GameTravelTime's `airship` rate at the hull's pace).
static func days(d: GameDynasty, from_town: String, to_town: String) -> float:
	return GameTravelTime.days("airship", tiles(from_town, to_town), pace(str(d.airship.get("kind", ""))))


## World-clock seconds a flight from one berth's mast to another's takes.
static func seconds(d: GameDynasty, from_town: String, to_town: String) -> float:
	return GameTravelTime.seconds_of(days(d, from_town, to_town))


## The gold a trip from one berth to another costs: the hull's upkeep for each `tiles_per_upkeep` tiles started (one for any flight between the
## home map's towns).
static func fare(d: GameDynasty, from_town: String, to_town: String) -> int:
	var a := mast(from_town)
	var b := mast(to_town)
	var n := 0 if a == NONE or b == NONE else GameTravel.tiles(a, b)
	return upkeep(d, str(d.airship.get("kind", ""))) * GameFarTravel.trips(n)


## Why the ship cannot fly to `id` from where the heir stands ("" when it can).
static func fly_refusal(sb: GameSandbox, id: String) -> String:
	var d := sb.d
	var v := {"heir": d.heir.name}
	if not (GameTravel.is_town(id) or GameFarTravel.is_berth(id)) or mast(id) == NONE:
		return text("fly_no_town", v)
	v["name"] = GameTravel.name_of(id)
	if not owned(d):
		var shop := str(setting("shop"))
		v["where"] = ", ".join(PackedStringArray((GameShops.def(shop).get("towns", []) as Array).map(func(t): return GameTravel.name_of(str(t)))))
		return text("fly_no_ship", v)
	v["ship"] = ship_name(d)
	if id == moored(d):   # the ship's own berth, wherever the heir stands: there is nowhere to fly
		return text("fly_same", v)
	if d.battle != null:
		return text("fly_fight", v)
	if sb.space != "world":
		return text("fly_indoors", v)
	if sb.heir_y != GameBuild.SURFACE:
		return text("fly_upstairs", v)
	if not GameClock.running(d):
		return text("fly_busy", v)
	var here := GameFarTravel.berth_here(sb)
	if here == "":
		return text("fly_not_town", v)
	if moored(d) != here:
		v["town"] = GameTravel.name_of(moored(d))
		return text("fly_elsewhere", v)
	if here == id:
		return text("fly_same", v)
	var gold := fare(d, here, id)
	if d.heir.gold < gold:
		v["gold"] = GameText.num(gold)
		v["have"] = GameText.num(d.heir.gold)
		return text("fly_poor", v)
	return ""


## The towns the ship could fly to from where it is moored, for the panel: [{id, name, tiles, dir, seconds, days, gold, why}].
static func routes(sb: GameSandbox) -> Array:
	var d := sb.d
	var out: Array = []
	var from := moored(d)
	var here := GameFarTravel.berth_here(sb)
	for t in GameTravel.towns():
		var id := str(t)
		if id == from or id == here or mast(id) == NONE:   # not the ship's own berth, nor the town the heir stands in
			continue
		var row := {"id": id, "name": GameTravel.name_of(id), "tiles": 0, "dir": "", "seconds": 0.0, "days": 0.0, "gold": 0, "why": fly_refusal(sb, id)}
		if owned(d):
			row["tiles"] = tiles(from, id)
			row["dir"] = GameTravel.compass(mast(from), mast(id))
			row["days"] = days(d, from, id)
			row["seconds"] = GameTravelTime.seconds_of(float(row["days"]))
			row["gold"] = fare(d, from, id)
		out.append(row)
	return out


## Flies the ship to a town's mast: {ok, text}. The upkeep is paid, the world clock runs the flight's seconds, the heir is set down beside
## the far mast with the party (GameTravel.set_down, as a coach sets them down) and the ship is moored there.
static func fly(sb: GameSandbox, id: String) -> Dictionary:
	var why := fly_refusal(sb, id)
	if why != "":
		return {"ok": false, "text": why}
	var d := sb.d
	var from := moored(d)
	var gold := fare(d, from, id)
	var n := tiles(from, id)
	var to := arrival(id)
	if GameFarTravel.is_berth(id):   # (a far town's ground is made, and the tile beside its mast is looked at, before the trip is paid for)
		to = GameFarTravel.arrival_tile(d, id)
		if to == NONE:
			return {"ok": false, "text": GameFarTravel.text("fly_no_land", {"tiles": 12})}
	d.heir.gold -= gold
	var msgs: Array = []
	GameClock.feed(d, seconds(d, from, id), msgs)
	for m in msgs:
		sb.log.append({"kind": "travel", "text": str(m.get("text", m)) if m is Dictionary else str(m)})
	d.airship["moored"] = id
	GameTravel.set_down(sb, to, id)
	var line := text("flown", {"heir": d.heir.name, "ship": ship_name(d), "from": GameTravel.name_of(from), "name": GameTravel.name_of(id), "tiles": n, "gold": GameText.num(gold)})
	sb.log.append({"kind": "travel", "text": line})
	return {"ok": true, "text": line}


# ---------------------------------------------------------------- saving

## A saved airship, checked: {kind, name, moored} with a known hull and a town that has a mast; anything else is {} (no ship).
static func load_state(v: Variant) -> Dictionary:
	if typeof(v) != TYPE_DICTIONARY:
		return {}
	var s: Dictionary = v
	for k in ["kind", "name", "moored"]:
		if typeof(s.get(k)) != TYPE_STRING:
			return {}
	var kind := str(s["kind"])
	var town := str(s["moored"])
	var nm := str(s["name"]).strip_edges().substr(0, 40)
	var berth := GameTravel.is_town(town) and mast(town) != NONE
	if hull(kind).is_empty() or not (berth or GameFarTravel.is_berth(town)) or nm == "":
		return {}
	return {"kind": kind, "name": nm, "moored": town}


# ---------------------------------------------------------------- the data

const LOOK_COLOURS := ["hull", "hull_hi", "hull_dk", "envelope", "envelope_hi", "envelope_dk", "stripe", "rope", "mast", "outline"]
const TEXT_KEYS := ["shop_title", "shop_note", "btn_buy", "btn_build", "btn_fly", "btn_close", "row_buy", "row_build", "owned_line", "no_shop", "unknown_hull",
	"owned", "poor", "no_materials", "bought", "built", "mast_ship", "mast_empty", "panel_title", "panel_ship", "panel_row", "fly_no_town", "fly_no_ship",
	"fly_not_town", "fly_elsewhere", "fly_same", "fly_fight", "fly_indoors", "fly_upstairs", "fly_busy", "fly_poor", "flown", "map_fly"]


static func validate() -> Array:
	return problems(data())


## Every problem with an airships table (the game's own, or one a test breaks).
static func problems(dat: Dictionary) -> Array:
	var bad: Array = []
	for k in ["settings", "hulls", "masts", "text"]:
		if not dat.has(k):
			bad.append("airships.json: %s is missing" % k)
	if not bad.is_empty():
		return bad
	var s: Dictionary = dat["settings"]
	for k in ["shop", "use_reach", "arrive", "names", "check_seeds"]:
		if not s.has(k):
			bad.append("airships.json: settings.%s is missing" % k)
	if not bad.is_empty():
		return bad
	var shop := str(s["shop"])
	var has_row := false
	for sv in GameShops.def(shop).get("services", []):
		if str(sv.get("kind", "")) == "airship":
			has_row = true
	if not GameShops.is_shop(shop) or not has_row:
		bad.append("airships.json: the shop '%s' is no shop with an airship row in shops.json" % shop)
	if float(s["use_reach"]) < 1.0 or float(s["use_reach"]) > 3.0:
		bad.append("airships.json: use_reach must be 1 to 3 tiles")
	if (s["arrive"] as Array).size() != 2 or (absi(int(s["arrive"][0])) + absi(int(s["arrive"][1]))) != 1:
		bad.append("airships.json: arrive must be a tile beside the mast")
	if (s["names"] as Array).is_empty() or (s["names"] as Array).any(func(n): return str(n).strip_edges() == "" or str(n).length() > 40):
		bad.append("airships.json: names needs names of 1 to 40 characters")
	var coach := GameTravelTime.days_per_tile("coach")
	var seen := {}
	if (dat["hulls"] as Array).is_empty():
		bad.append("airships.json: there is no hull")
	for h in dat["hulls"]:
		var id := str(h.get("id", ""))
		var missing := false
		for k in ["id", "name", "about", "price", "build", "pace", "upkeep", "look"]:
			if not h.has(k):
				bad.append("airships.json: the hull '%s' has no %s" % [id, k])
				missing = true
		if missing:
			continue
		if seen.has(id) or id == "":
			bad.append("airships.json: the hull '%s' is listed twice or has no id" % id)
		seen[id] = true
		if str(h["name"]) == "" or str(h["about"]) == "":
			bad.append("airships.json: the hull '%s' needs a name and words about it" % id)
		if int(h["price"]) < 1 or int(h["upkeep"]) < 1 or int(h["build"].get("fee", 0)) < 1:
			bad.append("airships.json: the hull '%s' needs a price, an upkeep and a build fee of at least 1" % id)
		var mats: Dictionary = h["build"].get("materials", {})
		if mats.is_empty():
			bad.append("airships.json: the hull '%s' is built from nothing" % id)
		for m in mats:
			if not GameMaterials.has(str(m)) or int(mats[m]) < 1:
				bad.append("airships.json: the hull '%s' is built from '%s', which is no material or no count" % [id, m])
		var p := float(h["pace"])
		if p < 0.25 or p > 2.0 or GameTravelTime.days_per_tile("airship", p) >= coach:
			bad.append("airships.json: the hull '%s' needs a pace of 0.25 to 2 and must fly faster than a coach (%s days a tile)" % [id, coach])
		var lk: Dictionary = h["look"]
		for k in LOOK_COLOURS:
			if not str(lk.get(k, "")).is_valid_html_color():
				bad.append("airships.json: the look of '%s' has no colour %s" % [id, k])
		if int(lk.get("w", 0)) < 3 or int(lk.get("w", 0)) > 8 or int(lk.get("h", 0)) < 3 or int(lk.get("h", 0)) > 8 or float(lk.get("prop_h", 0.0)) <= 0.0:
			bad.append("airships.json: the look of '%s' needs w and h of 3 to 8 tiles and a prop_h above 0" % id)
	for k in TEXT_KEYS:
		if str(dat["text"].get(k, "")).strip_edges() == "":
			bad.append("airships.json: text.%s is missing" % k)
	bad.append_array(_mast_problems(dat))
	return bad


## Each town has a mast on its own cleared ground, off its buildings, walls, gate ways and doors, and on the seeds of `check_seeds` the mast
## and the tile beside it where the heir is set down are dry, walkable and off every road post and market stall or feast fire.
static func _mast_problems(dat: Dictionary) -> Array:
	var bad: Array = []
	var masts: Dictionary = dat["masts"]
	var a: Array = dat["settings"]["arrive"]
	var doors := {}
	for b in GameTown.all():
		doors[b["door"]] = true
	for town in GameTown.towns():
		if not masts.has(town):
			bad.append("airships.json: the town %s has no mast" % town)
			continue
		var off: Array = masts[town]
		var at := GameTravel.anchor_tile(str(town))
		if off.size() != 2:
			bad.append("airships.json: the mast of %s is no [dx, dz]" % town)
			continue
		var m := at + Vector2i(int(off[0]), int(off[1]))
		var land := m + Vector2i(int(a[0]), int(a[1]))
		for t in [m, land]:
			if GameTravel.town_at(t.x, t.y) != str(town):
				bad.append("airships.json: the mast of %s is off the town's ground at %d,%d" % [town, t.x, t.y])
			if GameTown.blocks(t.x, t.y) or GameWalls.kind_at(t.x, t.y) != "" or GameWalls.cleared(t.x, t.y) or doors.has(t) or t == at:
				bad.append("airships.json: the mast of %s at %d,%d stands on a building, a wall, a gate's way, a door or the anchor" % [town, t.x, t.y])
	for town in masts:
		if not GameTravel.is_town(str(town)):
			bad.append("airships.json: '%s' has a mast but is no town" % town)
	if not bad.is_empty():
		return bad
	GameWorldGen.on_authored(dat["settings"]["check_seeds"], func(sd: int) -> void: bad.append_array(masts_on(dat, sd)))
	return bad


## What is wrong with the masts (the mast and the tile beside it on a road post, a stall or a feast fire, or not dry walkable ground) on the
## seed's land with the world in force, the masts found again round where the towns are in it (_mast_problems; on maps laid out from the
## seed, tests/test_game_home_land_seeds.gd).
static func masts_on(dat: Dictionary, sd: int) -> Array:
	var bad: Array = []
	var d := GameDynasty.new()
	d.seed_value = sd
	d.world_gen = GameWorldGen.world_gen()
	d.far_gen = GameFarLand.gen_now()   # (the far land in force: asking with another would switch it)
	var a: Array = dat["settings"]["arrive"]
	var spots := {}
	for town in GameTown.towns():
		var m := GameTravel.anchor_tile(str(town)) + Vector2i(int(dat["masts"][town][0]), int(dat["masts"][town][1]))
		spots[town] = [m, m + Vector2i(int(a[0]), int(a[1]))]
	var posts := {}
	for p in GameRoads.posts(d):
		posts[Vector2i(int(p["x"]), int(p["z"]))] = true
	var ground := GamePath.world_ground(d)
	for town in spots:
		var lay := GameTownLife.layout(d, str(town))
		var taken: Array = (lay["stalls"] as Array).duplicate()
		taken.append(lay["fire"])
		for t in spots[town]:
			if posts.has(t) or t in taken:
				bad.append("airships.json: the mast of %s at %d,%d is on a road post, a stall or a feast fire on the seed %d" % [town, t.x, t.y, int(sd)])
			if GameWorldGen.water_at(int(sd), t.x, t.y) or not GamePath.passable(ground, Vector3i(t.x, -1, t.y), {"water": false, "ignore_blocks": false}):
				bad.append("airships.json: the mast of %s at %d,%d is not dry walkable ground on the seed %d" % [town, t.x, t.y, int(sd)])
	return bad
