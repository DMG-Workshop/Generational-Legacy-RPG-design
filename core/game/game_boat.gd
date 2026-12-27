## Boats (data/world/boats.json; drawn by ui/play/boat_art.gd, the panel is ui/play/boat_panel.gd). The family buys a hull at the shipwright
## (the shop of `settings.shop`, its `boat` service row) for gold, or has one built there from the stores' materials and a fee, at shop prices
## (GameItems.price_mult). The boat is `GameDynasty.boat` ({kind, name, aboard}); it goes with the party, hauled on a cart over land, so it is
## wherever the heir is. At the water's edge the heir boards it (`board`: they are set on the open water beside them) and sails by hand over
## any sea, lake, river or ford the walker cannot cross (`sail_ok`, GameSandbox.can_step), each tile paying travel_time.json's `boat` days a
## tile times the hull's `pace`; `disembark` steps them ashore on dry walkable ground beside them. A STRAIT of the far land (generation 1, a
## GameFarLand.link of kind "strait": thousands of tiles of sea between two continents, never walked) is crossed in one voyage (`voyages`,
## `sail`) from either shore within `reach` tiles of the strait's waterline: the days of the whole sail (the straight way from where the heir
## stands to the landing, `boat` rate times `pace`) pass on the world clock, and the heir and the party are set down on dry, clear ground just
## inland of the far shore (GameFarTravel.find_land, GameTravel.set_down). No die is drawn (a landing is a pure function of the strait) and
## nothing in the rules of a life (the autopilot) asks for any of it. Saved only once owned; an unknown hull, an empty name or any wrong kind
## loads as no boat (old saves load).
## ABOARD WITH THE HEIR: while they sail by hand the companions on `follow`, the kept creatures sent along and the raised dead with the heir ride in the boat (`muster`): the
## first few on the hull's `look.seats`, the rest out of sight below (their agents carry `aboard`, a seat's number or -1); one who holds a post
## stays at it. All of them step ashore round the heir (`unload`).
## LONGER VOYAGES (`far_voyages`, settings.voyage): from the water's edge an owned boat also sails to the known towns and places near a coast,
## to the map's pin and to the first shore each compass way, when the waters join (GameSeaLanes); the days are of the way along the water.
## FERRIES (settings.ferry): an heir with no boat books passage at a ferry landing (`stop_here`: the water's edge by a coastal town's harbour or
## a strait's shore) for gold and days, across the strait or to another coastal town. No one is left stranded: a landing is a ferry landing
## too, the way back is the same way, the landing sailed from is always among the rows (`GameDynasty.ferry`, the trail of them), and an heir
## without the fare works their passage, which costs no gold and takes longer.
class_name GameBoat
extends RefCounted

const DOCK_LOOKS := 24   # looks of the search for a town's harbour a frame
const PATH := "res://data/world/boats.json"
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


## The shop row that sells and builds them (a `services` row of kind "boat"), or {} at a shop that has none.
static func row(shop_id: String) -> Dictionary:
	for sv in GameShops.def(shop_id).get("services", []):
		if str(sv.get("kind", "")) == "boat":
			return sv
	return {}


static func price(d: GameDynasty, kind: String) -> int:
	return maxi(1, int(round(float(hull(kind).get("price", 0)) * GameItems.price_mult(d))))


static func build_fee(d: GameDynasty, kind: String) -> int:
	return maxi(1, int(round(float(hull(kind).get("build", {}).get("fee", 0)) * GameItems.price_mult(d))))


## How much of travel_time.json's `boat` rate a tile the hull takes (1 is the rate; under 1 is quicker).
static func pace(kind: String) -> float:
	return maxf(0.01, float(hull(kind).get("pace", 1.0)))


## Days a tile under sail costs for a hull.
static func days_per_tile(kind: String) -> float:
	return GameTravelTime.days_per_tile("boat", pace(kind))


## Tiles the hull sails in a day, for the shop's row.
static func tiles_per_day(kind: String) -> int:
	return int(round(1.0 / maxf(0.000001, days_per_tile(kind))))


static func need_text(kind: String) -> String:
	var parts: Array = []
	var mats: Dictionary = hull(kind).get("build", {}).get("materials", {})
	for m in mats:
		parts.append("%d %s" % [int(mats[m]), GameMaterials.name_of(str(m)).to_lower()])
	return ", ".join(PackedStringArray(parts))


static func missing_text(d: GameDynasty, kind: String) -> String:
	var parts: Array = []
	var mats: Dictionary = hull(kind).get("build", {}).get("materials", {})
	for m in mats:
		var short := int(mats[m]) - GameCraft.have(d, str(m))
		if short > 0:
			parts.append("%d %s" % [short, GameMaterials.name_of(str(m)).to_lower()])
	return ", ".join(PackedStringArray(parts))


## A new boat's name: a hash of the seed, the generation and the hull (no dice).
static func name_for(d: GameDynasty, kind: String) -> String:
	var names: Array = setting("names")
	return str(names[absi(hash([d.seed_value, "boat", d.gen, kind])) % names.size()])


static func owned(d: GameDynasty) -> bool:
	return not d.boat.is_empty()


static func ship_name(d: GameDynasty) -> String:
	return str(d.boat.get("name", ""))


static func kind_of(d: GameDynasty) -> String:
	return str(d.boat.get("kind", ""))


## Whether the heir is aboard (they stand on open water: the sandbox's footing rules follow it).
static func aboard(d: GameDynasty) -> bool:
	return bool(d.boat.get("aboard", false))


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
		return text("fight")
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


## Buys a hull for gold: {ok, text}.
static func buy(d: GameDynasty, kind: String) -> Dictionary:
	var why := refusal(d, kind, false)
	if why != "":
		return {"ok": false, "text": why}
	var gold := price(d, kind)
	d.heir.gold -= gold
	_launch(d, kind)
	return {"ok": true, "text": text("bought", {"heir": d.heir.name, "hull": hull_name(kind), "ship": ship_name(d), "gold": GameText.num(gold)})}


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
	return {"ok": true, "text": text("built", {"town": GameTravel.name_of(str(d.world.location)), "ship": ship_name(d), "hull": hull_name(kind), "need": need_text(kind), "gold": GameText.num(gold)})}


static func _launch(d: GameDynasty, kind: String) -> void:
	d.boat = {"kind": kind, "name": name_for(d, kind), "aboard": false}


# ---------------------------------------------------------------- the water

## Whether a tile is open water a boat can ride: sea, lake, river or the shallows of a ford, with nothing built or standing in it.
static func sail_ok(d: GameDynasty, x: int, z: int) -> bool:
	return sail_ok_in(d, GamePath.world_ground(d), x, z)


static func sail_ok_in(d: GameDynasty, ground: Dictionary, x: int, z: int) -> bool:
	if not GameWorldGen.in_world(x, z):
		return false
	var info: Dictionary = ground["surface"].call(x, z)
	if info.is_empty() or not (bool(info["water"]) or bool(info.get("ford", false))):
		return false
	if GameBuild.kind_at(d, x, GameBuild.SURFACE, z) != "":
		return false
	return GamePath.passable(ground, Vector3i(x, GameBuild.SURFACE, z), GamePath.data()["movers"]["swimmer"])


## Whether a tile is dry ground a walker can stand on (nothing built solid, no tree, rock or wall there, and not water).
static func shore_ok_in(ground: Dictionary, x: int, z: int) -> bool:
	return GameWorldGen.in_world(x, z) and GamePath.passable(ground, Vector3i(x, GameBuild.SURFACE, z), {"water": false, "ignore_blocks": false})


## The neighbours of a tile, nearest the straight ones first (the same order every time).
static func _ring(t: Vector2i) -> Array:
	var out: Array = []
	for o in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 1), Vector2i(-1, 1), Vector2i(1, -1), Vector2i(-1, -1)]:
		out.append(t + o)
	return out


## The water tile beside the heir a boat could be launched into (NONE for none).
static func launch_tile(sb: GameSandbox) -> Vector2i:
	if sb.space != "world" or sb.storey() > 0:
		return NONE
	var ground := GamePath.world_ground(sb.d)
	for t in _ring(sb.heir):
		if sail_ok_in(sb.d, ground, t.x, t.y):
			return t
	return NONE


## The dry tile beside the heir they could step ashore onto (NONE for none).
static func shore_tile(sb: GameSandbox) -> Vector2i:
	var ground := GamePath.world_ground(sb.d)
	for t in _ring(sb.heir):
		if shore_ok_in(ground, t.x, t.y):
			return t
	return NONE


# ---------------------------------------------------------------- boarding

## Why the heir cannot board (or the panel's other keys cannot be used) here and now, "" when they can.
static func common_refusal(sb: GameSandbox) -> String:
	var d := sb.d
	var v := {"heir": d.heir.name, "ship": ship_name(d)}
	if not owned(d):
		v["where"] = ", ".join(PackedStringArray((GameShops.def(str(setting("shop"))).get("towns", []) as Array).map(func(t): return GameTravel.name_of(str(t)))))
		return text("no_boat", v)
	if d.battle != null:
		return text("fight", v)
	if sb.space != "world":
		return text("not_world", v)
	if sb.heir_y != GameBuild.SURFACE:
		return text("upstairs", v)
	if not GameClock.running(d):
		return text("busy", v)
	return ""


static func board_refusal(sb: GameSandbox) -> String:
	var why := common_refusal(sb)
	if why != "":
		return why
	var d := sb.d
	var v := {"heir": d.heir.name, "ship": ship_name(d)}
	if aboard(d):
		return text("aboard_already", v)
	if not GameMount.mounted(d).is_empty():
		return text("mounted", v)
	if launch_tile(sb) == NONE:
		return text("no_water", v)
	return ""


## Launches the boat into the water beside the heir and boards: {ok, text}.
static func board(sb: GameSandbox) -> Dictionary:
	var why := board_refusal(sb)
	if why != "":
		return {"ok": false, "text": why}
	var d := sb.d
	var to := launch_tile(sb)
	sb.route = []
	sb.cancel_walk()
	d.boat["aboard"] = true
	sb.heir = to
	sb.landed += 1
	muster(sb)
	sb.refresh()
	var line := text("boarded", {"heir": d.heir.name, "ship": ship_name(d)})
	sb.log.append({"kind": "boat", "text": line})
	return {"ok": true, "text": line}


static func disembark_refusal(sb: GameSandbox) -> String:
	var why := common_refusal(sb)
	if why != "":
		return why
	var v := {"heir": sb.d.heir.name, "ship": ship_name(sb.d)}
	if not aboard(sb.d):
		return text("not_aboard", v)
	if shore_tile(sb) == NONE:
		return text("no_shore", v)
	return ""


## Steps ashore onto dry ground beside the heir, the boat going up on the cart: {ok, text}.
static func disembark(sb: GameSandbox) -> Dictionary:
	var why := disembark_refusal(sb)
	if why != "":
		return {"ok": false, "text": why}
	var d := sb.d
	var to := shore_tile(sb)
	sb.route = []
	d.boat["aboard"] = false
	sb.heir = to
	sb.landed += 1
	muster(sb)
	sb._arrive()
	sb.refresh()
	var line := text("landed", {"heir": d.heir.name, "ship": ship_name(d)})
	sb.log.append({"kind": "boat", "text": line})
	return {"ok": true, "text": line}


## What a tile of sailing by hand costs the clock, in days (the sandbox pays it for each step aboard).
static func step_days(d: GameDynasty) -> float:
	return days_per_tile(kind_of(d))


# ---------------------------------------------------------------- straits

## The id of a voyage: the strait's lattice cell and the shore the heir sails from ("a" or "b" end of the crossing).
static func voyage_id(cell: Array, side: String) -> String:
	return "%d_%d_%s" % [int(cell[0]), int(cell[1]), side]


## The straits the heir could sail across from where they stand, nearest shore first: [{id, cell, from (the waterline they sail from), to (the
## far waterline), aim (inland of it), tiles (to the aim), dir, days, kind}]. A strait counts when the heir is within `reach` tiles of one of its
## two waterline points. Only on the far land of generation 1 on (older far land has no strait), only on the open world. `tiles` and `days`
## are the straight sail from the heir to the landing field (found in `landing`; a voyage whose far ground cannot be found is left out).
static func voyages(sb: GameSandbox) -> Array:
	var d := sb.d
	var out := strait_ends(sb)
	for r in out:
		var land := _landing_of(sb, r)
		r["landing"] = land
		if land == NONE:
			r["tiles"] = 0
			r["days"] = 0.0
		else:
			r["tiles"] = GameTravel.tiles(sb.heir, land)
			r["days"] = GameTravelTime.days("boat", int(r["tiles"]), pace(kind_of(d)))
			r["dir"] = GameTravel.compass(sb.heir, land)
	return out.filter(func(r: Dictionary) -> bool: return r["landing"] != NONE)


## A strait's landing, looked for once (runtime only, capped): the far places followed there to look for it are the heir's own again afterwards.
static var _landings: Dictionary = {}


static func _landing_of(sb: GameSandbox, r: Dictionary) -> Vector2i:
	var d := sb.d
	var key := [d.seed_value, d.town_gen, d.delve_gen, GameFarLand.gen_now(), str(r["id"])]
	if not _landings.has(key):
		if _landings.size() >= HARBOURS_KEEP:
			_landings = {}
		_landings[key] = landing(d, r)
		GameFarPlaces.follow(d.seed_value, sb.heir.x, sb.heir.y)
	return _landings[key]


## The straits whose shore the heir stands at (within `reach`), nearest first, as `voyages` lists them but with no landing looked for.
static func strait_ends(sb: GameSandbox) -> Array:
	var out: Array = []
	var d := sb.d
	if sb.space != "world":
		return out
	var f := GameFarLand.settings()
	if not f.has("bridges"):
		return out
	var here := Vector2(sb.heir)
	var m := float(setting("search"))
	var reach := float(setting("reach"))
	var rect := Rect2i(int(here.x - m), int(here.y - m), int(m * 2.0), int(m * 2.0))
	for l in GameFarLand.links_in(d.seed_value, f, rect, GameWorldGen.link_memo(d.seed_value)):
		if str(l["kind"]) != "strait":
			continue
		var sa: Vector2 = l["shore_a"]
		var sb2: Vector2 = l["shore_b"]
		var da := minf(here.distance_to(sa), _off_shelf(here, sa, sb2, reach))
		var db := minf(here.distance_to(sb2), _off_shelf(here, sb2, sa, reach))
		if minf(da, db) > reach:
			continue
		var from_a := da <= db
		var from: Vector2 = sa if from_a else sb2
		var to: Vector2 = sb2 if from_a else sa
		var inland: Vector2 = (l["b"] if from_a else l["a"]) as Vector2
		var side := "a" if from_a else "b"
		out.append({"id": voyage_id(l["cell"], side), "cell": l["cell"], "from": from, "to": to, "inland": inland, "gap": float(l["gap"]), "near": minf(da, db), "side": side})
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["near"]) < float(b["near"]) or (float(a["near"]) == float(b["near"]) and str(a["id"]) < str(b["id"])))
	return out


## How far the heir stands from the way a voyage comes ashore by, for one beside it: the water's edge lies up to `shore_search` tiles seaward of
## the coast `shore`, so a party set down there by a voyage is at the strait's shore too, however wide the shelf. `reach` and more for anyone
## further off it than `shelf_reach`.
static func _off_shelf(here: Vector2, shore: Vector2, over: Vector2, reach: float) -> float:
	var out := shore + (over - shore).limit_length(float(setting("shore_search")))
	var off := here.distance_to(Geometry2D.get_closest_point_to_segment(here, shore, out))
	return off if off <= float(setting("shelf_reach")) else reach + 1.0


## Where a voyage sets the heir down: dry, clear ground at the water's edge of the far shore (GameFarTravel.find_land beside it), NONE if none is
## found. The far coast (the continent field's level, `to`) lies a few hundred tiles inland of the first open water on a gentle slope, so the
## edge is looked for by walking seaward from it (`shore_search` tiles at most), and the heir comes ashore on the last dry tile before the water.
static func landing(d: GameDynasty, v: Dictionary) -> Vector2i:
	var to: Vector2 = v["to"]
	var inland: Vector2 = v["inland"]
	var sea := (to - inland).normalized()
	var aim := Vector2i(int(round(to.x)), int(round(to.y)))
	GameFarPlaces.follow(d.seed_value, aim.x, aim.y)
	var ground := GamePath.world_ground(d)
	var prev := aim
	for i in range(0, int(setting("shore_search")), 2):
		var p := to + sea * float(i)
		var t := Vector2i(int(round(p.x)), int(round(p.y)))
		if not GameWorldGen.in_world(t.x, t.y):
			break
		if sail_ok_in(d, ground, t.x, t.y):
			aim = prev
			break
		prev = t
	var t := _by_water(d, ground, aim, true)
	return t if t != NONE else GameFarTravel.find_land(d, aim)


## The dry, clear tile nearest `aim` (within `land_in` tiles) with open water (a lake only with `lakes`) beside it, so a boat or a ferry can be boarded again where the heir
## lands; NONE when there is none.
static func _by_water(d: GameDynasty, ground: Dictionary, aim: Vector2i, lakes: bool = false) -> Vector2i:
	return GameFarTravel.free_near(aim, int(setting("land_in")), func(t: Vector2i) -> bool:
		return shore_ok_in(ground, t.x, t.y) and _ring(t).any(func(n: Vector2i) -> bool: return sail_ok_in(d, ground, n.x, n.y) and (lakes or GameSeaLanes.water_body(d.seed_value, n.x, n.y) != "lake")))


## Why the heir cannot sail a voyage now, "" when they can.
static func sail_refusal(sb: GameSandbox, v: Dictionary) -> String:
	var why := common_refusal(sb)
	if why != "":
		return why
	if v.is_empty():
		return text("no_strait", {"reach": int(setting("reach")), "heir": sb.d.heir.name})
	return ""


## Sails a voyage (one of `voyages`' rows, or its id): {ok, text}. The days of the sail pass on the world clock, the heir lands on the far
## shore with the party, and is ashore (not aboard) afterwards.
static func sail(sb: GameSandbox, which: Variant) -> Dictionary:
	var v: Dictionary = {}
	if typeof(which) == TYPE_DICTIONARY:
		v = which
	else:
		for r in voyages(sb):
			if str(r["id"]) == str(which):
				v = r
				break
	var why := sail_refusal(sb, v)
	if why != "":
		return {"ok": false, "text": why}
	var land: Vector2i = v["landing"]
	var from := sb.heir
	var set_out := int(sb.d.world_seconds)
	_pass(sb, land, float(v["days"]), "boat:" + str(v["id"]))
	return _met(sb, _told(sb, text("sailed", {"heir": sb.d.heir.name, "ship": ship_name(sb.d), "tiles": GameText.num(int(v["tiles"])), "time": GameTravelTime.words(float(v["days"]))})), from, int(v["tiles"]), set_out)


## The days of a passage go by on the world clock and the heir is set down ashore with the party.
static func _pass(sb: GameSandbox, land: Vector2i, days: float, id: String) -> void:
	var d := sb.d
	if owned(d):
		d.boat["aboard"] = false
	var msgs: Array = []
	GameClock.feed(d, GameTravelTime.seconds_of(days), msgs)
	for m in msgs:
		sb.log.append({"kind": "travel", "text": str(m.get("text", m)) if m is Dictionary else str(m)})
	sb.kept_walkers = []   # (they are put beside the heir again on the next tick, as the companions are at once)
	sb.dead_walkers = sb.dead_walkers.filter(func(a: Dictionary) -> bool: return str(a["state"]) == "wait" and not a.has("aboard"))   # (so are the raised dead who sailed)
	GameTravel.set_down(sb, land, id)


static func _told(sb: GameSandbox, line: String) -> Dictionary:
	sb.log.append({"kind": "travel", "text": line})
	return {"ok": true, "text": line}


# ---------------------------------------------------------------- longer voyages

## The harbours worked out (GameSeaLanes.harbour), kept by the world they are of and the place (runtime only, capped).
static var _harbours: Dictionary = {}
const HARBOURS_KEEP := 2048
static var searched_whole := 0   # harbours looked for in one go, not over the frames (tests)


## The harbour of a place: where its nearest shore of the open sea is ({found, shore, water, out}), within `settings.voyage`'s `harbour_reach`
## tiles of its anchor (`home_reach` on the home map). A pure function of the world and the place.
static func harbour(d: GameDynasty, id: String, at: Vector2i) -> Dictionary:
	var key := _harbour_key(d, id, at)
	if not _harbours.has(key):
		searched_whole += 1
		_keep_harbour(key, GameSeaLanes.harbour(d.seed_value, at, _harbour_reach(at)))
	return _harbours[key]


static func _keep_harbour(key: Array, h: Dictionary) -> void:
	if _harbours.size() >= HARBOURS_KEEP:
		_harbours = {}
	_harbours[key] = h


static func _harbour_reach(at: Vector2i) -> int:
	var v: Dictionary = setting("voyage")
	return int(v["home_reach"] if GameWorldGen.in_home(at.x, at.y) else v["harbour_reach"])


static func _harbour_key(d: GameDynasty, id: String, at: Vector2i) -> Array:
	return [d.seed_value, d.world_gen, GameFarLand.gen_now(), id, at]


## The way by water from one harbour's end to another's: tiles along it, 0 when the waters do not join.
static func _way(d: GameDynasty, out: Dictionary, harb: Dictionary) -> int:
	var l := GameSeaLanes.lane(d.seed_value, out["at"], harb["out"]["at"])
	return maxi(1, int(out["tiles"]) + int(l["tiles"]) + int(harb["out"]["tiles"])) if bool(l["found"]) else 0


## The way out to the open sea from the water the heir is on or beside (GameSeaLanes.out_to_sea): {found, tiles, at}.
static func _put_out(sb: GameSandbox) -> Dictionary:
	var t := sb.heir if aboard(sb.d) else launch_tile(sb)
	if t == NONE:
		return {"found": false, "tiles": 0, "at": Vector2.ZERO}
	return GameSeaLanes.out_to_sea(sb.d.seed_value, t)


## The known places a voyage could make for, nearest first: [{id, name, at}] (the home towns and the family's record of the far world, within
## `range` tiles as the crow flies).
static func _known(d: GameDynasty, from: Vector2, most: float, towns_only: bool) -> Array:
	var out: Array = []
	for t in GameTravel.towns():
		out.append({"id": str(t), "name": GameTravel.name_of(str(t)), "at": GameTravel.anchor_tile(str(t))})
	for r in d.far_known:
		if not towns_only or str(r["type"]) == "town":
			out.append({"id": str(r["id"]), "name": str(r["name"]), "at": Vector2i(int(r["x"]), int(r["z"]))})
	return _near_first(out, from, most)


static func _near_first(rows: Array, from: Vector2, most: float) -> Array:
	var out := rows.filter(func(r: Dictionary) -> bool: return from.distance_to(Vector2(r["at"])) <= most)
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var da := from.distance_to(Vector2(a["at"]))
		var db := from.distance_to(Vector2(b["at"]))
		return da < db or (da == db and str(a["id"]) < str(b["id"])))
	return out


## The longer voyages from where the heir stands, nearest first: {rows: [{id, kind ("place", "pin" or "shore"), name, tiles, dir, days, and where to
## land}], why ("" or why there is none)}. At most `rows` places (of the `looks` nearest known) and `shores` shores. The landing itself is
## looked for when one is sailed (`_land_at`). Bounded: see GameSeaLanes' limits.
static func far_voyages(sb: GameSandbox) -> Dictionary:
	var d := sb.d
	var none := {"rows": [], "why": text("far_no_water", {"heir": d.heir.name})}
	if sb.space != "world":
		return none
	var out := _put_out(sb)
	if not bool(out["found"]):
		if aboard(d) or launch_tile(sb) != NONE:
			none["why"] = text("far_landlocked")
		return none
	var v: Dictionary = setting("voyage")
	var here := Vector2(sb.heir)
	var most := float(v["range"])
	var hull := pace(kind_of(d))
	var rows: Array = []
	var aims: Array = []
	var pin := GameTravel.pin_tile(d)
	if pin != NONE and GameTravel.pin_place(d) == "" and here.distance_to(Vector2(pin)) <= most:
		aims.append({"id": "pin:%d_%d" % [pin.x, pin.y], "name": GameTravel.pin_name(d), "at": pin, "kind": "pin"})
	aims.append_array(_known(d, here, most, false).slice(0, int(v["looks"])))
	for a in aims:
		if rows.size() >= int(v["rows"]):
			break
		var h := harbour(d, str(a["id"]), a["at"])
		if not bool(h["found"]) or here.distance_to(Vector2(h["shore"])) <= float(v["least"]):
			continue
		var n := _way(d, out, h)
		if n > 0 and float(n) <= most:
			rows.append({"id": str(a["id"]), "kind": str(a.get("kind", "place")), "name": str(a["name"]), "tiles": n, "dir": GameTravel.compass(sb.heir, h["shore"]), "shore": h["shore"]})
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["tiles"]) < int(b["tiles"]) or (int(a["tiles"]) == int(b["tiles"]) and str(a["id"]) < str(b["id"])))
	var shores := _shores(d, out, most)
	rows.append_array(shores.slice(0, int(v["shores"])))
	for r in rows:
		r["here"] = sb.heir
		r["days"] = GameTravelTime.days("boat", int(r["tiles"]), hull)
	return {"rows": rows, "why": "" if not rows.is_empty() else text("far_none", {"range": GameText.num(int(most))})}


## The first far shore each compass way from the open sea: [{id, kind "shore", name, tiles, dir, to, inland}], nearest first.
static func _shores(d: GameDynasty, out: Dictionary, most: float) -> Array:
	var v: Dictionary = setting("voyage")
	var from: Vector2 = out["at"]
	var rows: Array = []
	for k in 8:
		var way := Vector2.RIGHT.rotated(TAU * float(k) / 8.0)
		var s := GameSeaLanes.shore_along(d.seed_value, from, way, most)
		if s.is_empty() or float(s["tiles"]) < float(v["least"]):
			continue
		var dir := GameTravel.compass(Vector2i.ZERO, Vector2i((way * 100.0).round()))
		rows.append({"id": "shore:" + dir, "kind": "shore", "name": text("shore_name", {"dir": dir}), "tiles": int(out["tiles"]) + int(s["tiles"]), "dir": dir, "to": s["coast"],
			"inland": (s["coast"] as Vector2) + way * 100.0})
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["tiles"]) < int(b["tiles"]) or (int(a["tiles"]) == int(b["tiles"]) and str(a["id"]) < str(b["id"])))
	return rows


## Where a longer voyage or a ferry lands: dry, clear ground by the harbour's shore (or at the edge of the far shore's water, `landing`), with the
## open sea's own water within `land_near` tiles of it. NONE when there is none.
static func _land_at(d: GameDynasty, r: Dictionary) -> Vector2i:
	if r.has("to"):
		return landing(d, r)
	var shore: Vector2i = r["shore"]
	GameFarPlaces.follow(d.seed_value, shore.x, shore.y)
	var by := _by_water(d, GamePath.world_ground(d), shore)
	if by != NONE:
		return by
	var t := GameFarTravel.find_land(d, shore)
	return t if t != NONE and Vector2(t - shore).length() <= float((setting("voyage") as Dictionary)["land_near"]) else NONE


static func far_refusal(sb: GameSandbox, r: Dictionary) -> String:
	var why := common_refusal(sb)
	if why != "":
		return why
	if not GameMount.mounted(sb.d).is_empty():
		return text("mounted", {"heir": sb.d.heir.name})
	return text("far_gone") if r.is_empty() else ""


## Sails a longer voyage (a row of `far_voyages`, or its id): {ok, text}. The days of the way along the water pass and the heir and the party
## stand on the far shore, ashore.
static func sail_far(sb: GameSandbox, which: Variant) -> Dictionary:
	var r := _row(sb, which, func() -> Array: return far_voyages(sb)["rows"])
	var why := far_refusal(sb, r)
	if why != "":
		return {"ok": false, "text": why}
	var land := _land_at(sb.d, r)
	if land == NONE:
		sb.refresh()   # (the far places of the heir's own ground are followed again)
		return {"ok": false, "text": text("no_landing")}
	var from := sb.heir
	var set_out := int(sb.d.world_seconds)
	_pass(sb, land, float(r["days"]), "boat:" + str(r["id"]))
	return _met(sb, _told(sb, text("sailed_far", {"heir": sb.d.heir.name, "ship": ship_name(sb.d), "name": str(r["name"]), "tiles": GameText.num(int(r["tiles"])), "time": GameTravelTime.words(float(r["days"]))})), from, int(r["tiles"]), set_out)


## What a voyage under the family's own sail told, with the sea creature met at its end (GameSeaLife.after_voyage), if one was.
static func _met(sb: GameSandbox, told: Dictionary, from: Vector2i, tiles: int, set_out: int) -> Dictionary:
	var line := GameSeaLife.after_voyage(sb, from, tiles, set_out, ship_name(sb.d))
	if line != "":
		told["text"] = str(told["text"]) + " " + line
	return told


## The row asked for: one listed where the heir stands now (`here`; a list made elsewhere is worth nothing), or the one of an id.
static func _row(sb: GameSandbox, which: Variant, rows: Callable) -> Dictionary:
	if typeof(which) == TYPE_DICTIONARY:
		return which if (which as Dictionary).get("here", NONE) == sb.heir else {}
	for r in rows.call():
		if str(r["id"]) == str(which):
			return r
	return {}


# ---------------------------------------------------------------- ferries

static func ferry_setting(key: String) -> Variant:
	return (setting("ferry") as Dictionary)[key]


## The coastal towns whose harbour could lie near a tile, or within `more` tiles of being so: [{id, name, at}] (the home towns on the home map,
## else the far towns loaded round it).
static func _towns_by(x: int, z: int, more: float = 0.0) -> Array:
	var out: Array = []
	if GameWorldGen.in_home(x, z):
		var near := float((setting("voyage") as Dictionary)["home_reach"]) + float(ferry_setting("reach")) + more
		for t in GameTravel.towns():
			var at := GameTravel.anchor_tile(str(t))
			if Vector2(at - Vector2i(x, z)).length() <= near:
				out.append({"id": str(t), "name": GameTravel.name_of(str(t)), "at": at})
		return out
	var reach := float((setting("voyage") as Dictionary)["harbour_reach"]) + float(ferry_setting("reach")) + more
	for p in GameFarPlaces.loaded_places():
		if str(p["type"]) == "town" and Vector2(float(int(p["x"]) - x), float(int(p["z"]) - z)).length() <= reach:
			out.append({"id": str(p["id"]), "name": str(p["name"]), "at": Vector2i(int(p["x"]), int(p["z"]))})
	return out


## The landing stages near a tile's part of the world (`DOCK_CELL` tiles a side): [key, the towns still to look at, those found ({id, shore,
## water})], kept while the view stays there. A harbour not known yet takes tens of milliseconds to find, so the search for it is cut up over
## the frames (`_look_ahead`), one harbour at a time. The towns are those of the whole part, not of the tile it was entered by.
static var _docks: Array = [[], [], []]
static var _dock_looks := {}   # the harbour looked for (its key) -> [GameWorldGen.land_rev, how far its search has come (GameSeaLanes.look_ahead)]
const DOCK_CELL := 64


## Whether a town's harbour is known; if not, its search goes on by `DOCK_LOOKS`.
static func _look_ahead(d: GameDynasty, id: String, at: Vector2i) -> bool:
	var harb := _harbour_key(d, id, at)
	if _harbours.has(harb):
		return true
	var rev := GameWorldGen.land_rev()
	if not _dock_looks.has(harb) or _dock_looks[harb][0] != rev:
		if _dock_looks.size() >= 64:
			_dock_looks = {}   # (searches left half done as the heir went elsewhere)
		_dock_looks[harb] = [rev, {}]
	var look: Dictionary = _dock_looks[harb][1]
	if not GameSeaLanes.look_ahead(d.seed_value, at, _harbour_reach(at), look, DOCK_LOOKS):
		return false
	_keep_harbour(harb, (look["search"] as GameSeaLanes.HarbourSearch).result)
	_dock_looks.erase(harb)
	return true


static func _look_for_docks(d: GameDynasty, c: Vector2i) -> void:
	var key := [d.seed_value, d.world_gen, GameFarLand.gen_now(), floori(float(c.x) / DOCK_CELL), floori(float(c.y) / DOCK_CELL), GameFarPlaces.loaded_blocks().size()]
	if _docks[0] != key:
		var towns: Array = []
		if _by_the_sea(d, c):
			towns = _towns_by(c.x, c.y, DOCK_CELL * sqrt(2.0))
		_docks = [key, towns, []]
	var left: Array = []
	var looked := false
	for t in _docks[1]:
		if not _harbours.has(_harbour_key(d, str(t["id"]), t["at"])):
			if looked or not _look_ahead(d, str(t["id"]), t["at"]):
				looked = true
				left.append(t)
				continue
			looked = true
		var h := harbour(d, str(t["id"]), t["at"])
		if bool(h["found"]):
			_docks[2].append({"id": str(t["id"]), "shore": h["shore"], "water": h["water"]})
	_docks[1] = left


## Whether the sea could be near a tile: anywhere on the home map; well inland beyond it there is none.
static func _by_the_sea(d: GameDynasty, t: Vector2i) -> bool:
	return GameWorldGen.in_home(t.x, t.y) or GameFarLand.continent(d.seed_value, float(t.x), float(t.y), GameFarLand.settings()) <= float((data()["lanes"] as Dictionary)["inland"])


## The ferry's landing stages in a rectangle of tiles (for the screens): [{id, shore, water}].
static func docks_in(d: GameDynasty, rect: Rect2i) -> Array:
	_look_for_docks(d, rect.get_center())
	return (_docks[2] as Array).filter(func(k: Dictionary) -> bool: return rect.has_point(k["shore"]))


## The ferry landing of a town the heir stands at (within `reach` tiles of its harbour's shore): {id, name, at, harbour}, {} for none.
static func town_stop(sb: GameSandbox) -> Dictionary:
	if sb.space != "world" or sb.storey() > 0:
		return {}
	var best := {}
	var near := float(ferry_setting("reach"))
	for t in _towns_by(sb.heir.x, sb.heir.y):
		var h := harbour(sb.d, str(t["id"]), t["at"])
		if not bool(h["found"]):
			continue
		var off := Vector2(sb.heir - (h["shore"] as Vector2i)).length()
		if off <= near:
			near = off
			best = {"id": t["id"], "name": t["name"], "at": t["at"], "harbour": h}
	if not best.is_empty():   # (asked last: which water it is takes tens of milliseconds the first time, and most shores have no harbour by)
		var by := launch_tile(sb)
		if by != NONE and GameSeaLanes.water_body(sb.d.seed_value, by.x, by.y) == "lake":   # (a pond in the town is no harbour)
			return {}
	return best


## Whether an heir with no boat can ask for passage where they stand: the water's edge by a coastal town's landing or a strait's shore.
static func ferry_here(sb: GameSandbox) -> bool:
	if owned(sb.d):
		return false
	if launch_tile(sb) == NONE:
		return false
	var t := sb.heir
	if not _by_the_sea(sb.d, t):
		return false   # (a lake or a river well inland)
	return not town_stop(sb).is_empty() or (not GameWorldGen.in_home(t.x, t.y) and not strait_ends(sb).is_empty())   # (no strait lies near the home map)


## The line of the status bar for an heir by the water or on it, "" for none: aboard, at a bank with the boat, or at a ferry landing without one.
## Asked every frame, so worked out once a tile (`_hinted`).
static var _hinted: Array = [[], ""]


static func hint(sb: GameSandbox) -> String:
	var d := sb.d
	var key := [sb.get_instance_id(), sb.heir, d.boat.get("name", ""), aboard(d)]
	if _hinted[0] != key:
		if not owned(d) and launch_tile(sb) != NONE:
			_look_for_docks(d, sb.heir)
			if not (_docks[1] as Array).is_empty():
				return ""   # (the harbours round here are still being looked for)
			if _by_the_sea(d, sb.heir):
				for t in _towns_by(sb.heir.x, sb.heir.y):   # (those `town_stop` asks for: a far town may have come in since the docks were listed)
					if not _look_ahead(d, str(t["id"]), t["at"]):
						return ""
		var line := ""
		if aboard(d):
			line = text("hint_aboard", {"ship": ship_name(d)})
		elif owned(d):
			line = text("hint_bank", {"ship": ship_name(d)}) if launch_tile(sb) != NONE else ""
		elif ferry_here(sb):
			line = text("hint_ferry")
		_hinted = [key, line]
	return _hinted[1]


## The gold a passage of `n` tiles costs at shop prices (GameItems.price_mult).
static func fare(d: GameDynasty, n: int) -> int:
	var base := maxi(int(ferry_setting("min_fee")), ceili(float(n) * float(ferry_setting("gold_per_tile"))))
	return maxi(1, int(round(float(base) * GameItems.price_mult(d))))


## The passages from where the heir stands: [{id, kind ("strait" or "town"), name, tiles, dir, gold, days, work (days when they work their
## passage)}], straits first, then towns nearest first. A town's landing goes to the other coastal towns within `range`: those the family
## knows and those by the first shore each compass way (a ferryman knows the coasts), at most `rows`, the landing last sailed from among them.
static func ferries(sb: GameSandbox) -> Array:
	var d := sb.d
	var out: Array = []
	if not ferry_here(sb):
		return out
	for r in voyages(sb):
		var row: Dictionary = (r as Dictionary).duplicate()
		row["kind"] = "strait"
		row["name"] = text("strait_name", {"dir": r["dir"]})
		out.append(row)
	var stop := town_stop(sb)
	if not stop.is_empty():
		out.append_array(_passages(d, stop))
	for r in out:
		r["here"] = sb.heir
		r["gold"] = fare(d, int(r["tiles"]))
		r["days"] = GameTravelTime.days("boat", int(r["tiles"]), float(ferry_setting("pace")))
		r["work"] = float(r["days"]) * float(ferry_setting("work_mult"))
	return out


static func _passages(d: GameDynasty, stop: Dictionary) -> Array:
	var here := Vector2(stop["at"])
	var most := float(ferry_setting("range"))
	var put: Dictionary = stop["harbour"]["out"]
	var aims := _known(d, here, most, true)
	var have := {}
	for a in aims:
		have[str(a["id"])] = true
	var spread := float((setting("voyage") as Dictionary)["harbour_reach"])
	var blocks := {}
	for s in _shores(d, put, most):   # the towns by the shores a ferryman would make for, known to the family or not
		var b := GameFarPlaces.block_of(floori((s["to"] as Vector2).x), floori((s["to"] as Vector2).y))
		if blocks.has(b) or blocks.size() >= int(ferry_setting("blocks")) or not GameFarPlaces.exists(b):
			continue
		blocks[b] = true
		for p in GameFarPlaces.places_of(d.seed_value, b):
			var at := Vector2i(int(p["x"]), int(p["z"]))
			if str(p["type"]) == "town" and not have.has(str(p["id"])) and Vector2(at).distance_to(s["to"]) <= spread * 1.5:
				have[str(p["id"])] = true
				aims.append({"id": str(p["id"]), "name": str(p["name"]), "at": at})
	aims = _near_first(aims, here, most)
	var back := str(d.ferry.back()) if not d.ferry.is_empty() else ""
	if back != "" and back != str(stop["id"]):   # the landing sailed from: always offered, and looked at first
		var b := _town_of(d, back)
		if not b.is_empty():
			aims = aims.filter(func(a: Dictionary) -> bool: return str(a["id"]) != back)
			aims.push_front(b)
	var out: Array = []
	for a in aims.slice(0, int(ferry_setting("looks"))):
		if out.size() >= int(ferry_setting("rows")) or str(a["id"]) == str(stop["id"]):
			continue
		var h := harbour(d, str(a["id"]), a["at"])
		if not bool(h["found"]):
			continue
		var n := _way(d, put, h)
		if n > 0:
			out.append({"id": str(a["id"]), "kind": "town", "name": str(a["name"]), "at": a["at"], "from": stop, "tiles": n, "dir": GameTravel.compass(stop["harbour"]["shore"], h["shore"]), "shore": h["shore"]})
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["tiles"]) < int(b["tiles"]) or (int(a["tiles"]) == int(b["tiles"]) and str(a["id"]) < str(b["id"])))
	return out


## A town of the home map or the far world by its id: {id, name, at}, {} for none.
static func _town_of(d: GameDynasty, id: String) -> Dictionary:
	if GameTravel.is_town(id):
		return {"id": id, "name": GameTravel.name_of(id), "at": GameTravel.anchor_tile(id)}
	if not GameFarTravel.is_far_town(id):
		return {}
	var p := GameFarTravel.place_of(d.seed_value, id)
	return {} if p.is_empty() else {"id": id, "name": str(p["name"]), "at": Vector2i(int(p["x"]), int(p["z"]))}


## Why the heir cannot take a passage now, "" when they can.
static func ferry_refusal(sb: GameSandbox, r: Dictionary) -> String:
	var d := sb.d
	var v := {"heir": d.heir.name}
	if owned(d):
		return text("ferry_owned", {"ship": ship_name(d)})
	if d.battle != null:
		return text("fight", v)
	if sb.space != "world":
		return text("not_world", v)
	if sb.heir_y != GameBuild.SURFACE:
		return text("upstairs", v)
	if not GameClock.running(d):
		return text("busy", v)
	if not GameMount.mounted(d).is_empty():
		return text("mounted", v)
	return text("ferry_none", v) if r.is_empty() else ""


## Whether the heir has not the fare, so works their passage.
static func works(d: GameDynasty, r: Dictionary) -> bool:
	return d.heir.gold < int(r["gold"])


## Takes a passage (a row of `ferries`, or its id): {ok, text}. The fare is paid (an heir without it works: no gold, `work` days instead of
## `days`), the days pass, and the heir and the party stand on the far landing, which is a ferry landing too.
static func take_ferry(sb: GameSandbox, which: Variant) -> Dictionary:
	var d := sb.d
	var r := _row(sb, which, func() -> Array: return ferries(sb))
	var why := ferry_refusal(sb, r)
	if why != "":
		return {"ok": false, "text": why}
	var town := str(r["kind"]) == "town"
	var land: Vector2i = _land_at(d, r) if town else r["landing"]
	if land == NONE:
		sb.refresh()
		return {"ok": false, "text": text("no_landing")}
	var work := works(d, r)
	var days := float(r["work"] if work else r["days"])
	if not work:
		d.heir.gold -= int(r["gold"])
	if town:
		_note_trail(d, r)
	_pass(sb, land, days, "ferry:" + str(r["id"]))
	return _told(sb, text("ferried_work" if work else "ferried", {"heir": d.heir.name, "name": str(r["name"]), "gold": GameText.num(int(r["gold"])), "tiles": GameText.num(int(r["tiles"])), "time": GameTravelTime.words(days)}))


## The trail of landings sailed from (the last is where the ferry goes back to): going back takes it off, going on adds this one. Both towns are
## the family's to find on the map from now on.
static func _note_trail(d: GameDynasty, r: Dictionary) -> void:
	var from: Dictionary = r["from"]
	if not d.ferry.is_empty() and str(d.ferry.back()) == str(r["id"]):
		d.ferry.pop_back()
	else:
		d.ferry.append(str(from["id"]))
		while d.ferry.size() > TRAIL_KEEP:
			d.ferry.pop_front()
	for t in [from, r]:
		if GameFarTravel.is_far_town(str(t["id"])):
			var p := GameFarTravel.place_of(d.seed_value, str(t["id"]))
			if not p.is_empty():
				GameFarTravel.note(d, p, false)


const TRAIL_KEEP := 16


## A saved ferry trail, checked: town ids (of the home map or the far world), at most TRAIL_KEEP; anything else is left out.
static func load_trail(v: Variant) -> Array:
	var out: Array = []
	if typeof(v) != TYPE_ARRAY:
		return out
	for e in v:
		if typeof(e) == TYPE_STRING and (GameTravel.is_town(e) or GameFarTravel.is_far_town(e)):
			out.append(e)
	return out.slice(maxi(0, out.size() - TRAIL_KEEP))


# ---------------------------------------------------------------- who rides with the heir

## Puts everyone who rides with the heir where they ride: while the heir is aboard, the companions on `follow`, the kept creatures sent along and the raised dead (but those who wait outside a town)
## go with the boat (`aboard` on the agent: the seat's number, -1 for one below, out of sight); a companion who came aboard stays aboard
## whatever they are told until they are ashore. When the heir is not aboard, any who were step ashore round them.
static func muster(sb: GameSandbox) -> void:
	if not aboard(sb.d):
		_unload(sb)
		return
	var seats: Array = hull(kind_of(sb.d)).get("look", {}).get("seats", [])
	var here := sb.heir_point()
	var n := 0
	var ashore := {}   # the raised dead who wait outside a town stay there
	if not sb.dead_walkers.is_empty():
		for e in GameUndeadWelcome.waiting(sb.d):
			ashore[int(e["id"])] = true
	for a in sb.companions + sb.kept_walkers + sb.dead_walkers:
		var party: bool = not a.has("species")
		if a.has("did") and not a.has("aboard") and ashore.has(int(a["did"])):
			continue
		if party and not a.has("aboard") and GameCompanions.order_of(sb.d, str(a["id"])) != GameCompanions.FOLLOW:
			continue   # (at their post on the shore)
		if n < seats.size() and (party or GameRanch.size_name(str(a["species"])) in (setting("seat_sizes") as Array)):   # (a big creature lies in the bottom of the boat, out of sight)
			a["aboard"] = n
			n += 1
		else:
			a["aboard"] = -1
		var x := here.x + (float(seats[a["aboard"]]) if int(a["aboard"]) >= 0 else 0.0)
		a["x"] = x
		a["z"] = here.y
		a["post_x"] = x
		a["post_z"] = here.y
		a["route"] = []
		a["mode"] = "hold"


static func _unload(sb: GameSandbox) -> void:
	var walk: Variant = null
	var i := 0
	for a in sb.companions + sb.kept_walkers + sb.dead_walkers:
		if a.has("aboard"):
			if walk == null:
				walk = GameCompanions.walker_ok(GamePath.world_ground(sb.d))
			var at := GameCompanions.free_spot(walk, sb.heir_point(), GameCompanions._ring(sb.heir_point(), i), sb.heir_point())
			a["x"] = at.x
			a["z"] = at.y
			a["post_x"] = at.x
			a["post_z"] = at.y
			a.erase("aboard")
		i += 1


# ---------------------------------------------------------------- saving

## A saved boat, checked: {kind, name, aboard} with a known hull and a name; anything else is {} (no boat). `aboard` is kept only when true.
static func load_state(v: Variant) -> Dictionary:
	if typeof(v) != TYPE_DICTIONARY:
		return {}
	var s: Dictionary = v
	for k in ["kind", "name"]:
		if typeof(s.get(k)) != TYPE_STRING:
			return {}
	var kind := str(s["kind"])
	var nm := str(s["name"]).strip_edges().substr(0, 40)
	if hull(kind).is_empty() or nm == "":
		return {}
	var ab: Variant = s.get("aboard", false)
	return {"kind": kind, "name": nm, "aboard": typeof(ab) == TYPE_BOOL and bool(ab)}


## What is saved of a boat: `aboard` only when true, so a boat ashore saves {kind, name} alone.
static func to_state(b: Dictionary) -> Dictionary:
	if b.is_empty():
		return {}
	var out := {"kind": b["kind"], "name": b["name"]}
	if bool(b.get("aboard", false)):
		out["aboard"] = true
	return out


## A heir who starts (or loads) at a tile and is "aboard" must be on open water; anyone else is put ashore. Called by GameSandbox.start.
static func settle(d: GameDynasty, t: Vector2i) -> void:
	if not aboard(d):
		return
	if not sail_ok(d, t.x, t.y):
		d.boat["aboard"] = false


# ---------------------------------------------------------------- the data

const LOOK_COLOURS := ["hull", "hull_hi", "hull_dk", "inner", "sailcloth", "mast", "outline"]
const TEXT_KEYS := ["shop_title", "shop_note", "btn_buy", "btn_build", "btn_close", "btn_board", "btn_disembark", "btn_sail", "btn_fish", "row_buy", "row_build",
	"owned_line", "no_shop", "unknown_hull", "owned", "poor", "no_materials", "bought", "built", "panel_title", "panel_ashore", "panel_aboard", "panel_voyages",
	"panel_none", "panel_row", "no_boat", "not_world", "upstairs", "fight", "busy", "mounted", "aboard_already", "not_aboard", "no_water", "no_shore", "no_strait",
	"no_landing", "boarded", "landed", "sailed", "blocked", "panel_far", "panel_far_row", "far_no_water", "far_landlocked", "far_none", "far_looking", "far_gone", "shore_name",
	"sailed_far", "ferry_title", "ferry_line", "ferry_head", "ferry_row", "ferry_work_row", "btn_ferry", "btn_work", "strait_name", "ferry_none", "ferry_empty",
	"ferry_owned", "ferried", "ferried_work", "hint_aboard", "hint_bank", "hint_ferry"]


## The numbers of the longer voyages, the ferries and the search for lanes, each with its least and most.
const RANGES := {
	"voyage": {"range": [1000, 40000], "least": [1, 1000], "looks": [1, 40], "rows": [1, 12], "shores": [0, 8], "harbour_reach": [100, 2000], "home_reach": [10, 400], "land_near": [10, 400]},
	"ferry": {"min_fee": [1, 10000], "gold_per_tile": [0.001, 10], "pace": [0.25, 2], "work_mult": [1, 5], "reach": [10, 400], "range": [1000, 40000], "looks": [1, 40], "rows": [1, 12], "blocks": [0, 9]},
	"lanes": {"step": [16, 256], "look": [8, 96], "nodes": [100, 20000], "tries": [1, 20], "greed": [1, 2], "out_step": [1, 8], "out_nodes": [50, 5000], "inland": [0, 1], "edge": [20, 900]},
}


static func _far_problems(s: Dictionary, lanes: Dictionary) -> Array:
	var bad: Array = []
	for group in RANGES:
		var g: Variant = lanes if group == "lanes" else s[group]
		for k in RANGES[group]:
			var v: Variant = (g as Dictionary).get(k) if g is Dictionary else null
			var r: Array = RANGES[group][k]
			if typeof(v) not in [TYPE_INT, TYPE_FLOAT] or float(v) < float(r[0]) or float(v) > float(r[1]):
				bad.append("boats.json: %s.%s must be %s to %s" % [group, k, r[0], r[1]])
	if not bad.is_empty():
		return bad
	if float(s["ferry"]["reach"]) < float(s["voyage"]["land_near"]):
		bad.append("boats.json: ferry.reach must be no less than voyage.land_near (a passage must set the heir down where the ferry back is)")
	if float(s["shelf_reach"]) < float(s["land_in"]) or float(s["shelf_reach"]) > 200.0:
		bad.append("boats.json: shelf_reach must be land_in to 200 tiles (the ferry back over a strait starts where the passage lands)")
	var sail := GameTravelTime.days_per_tile("boat", float(s["ferry"]["pace"]))
	if sail <= GameTravelTime.days_per_tile("airship") or sail >= GameTravelTime.days_per_tile("walk"):
		bad.append("boats.json: ferry.pace must sail slower than the airship and quicker than walking")
	if float(s["seat_tiles"]) < 0.5 or float(s["seat_tiles"]) > 3.0:
		bad.append("boats.json: seat_tiles must be 0.5 to 3")
	for z in s["seat_sizes"]:
		if not (GameRanch.data()["sizes"] as Dictionary).has(str(z)):
			bad.append("boats.json: seat_sizes names '%s', which is no size of ranch.json" % z)
	return bad


static func validate() -> Array:
	return problems(data())


## Every problem with a boats table (the game's own, or one a test breaks).
static func problems(dat: Dictionary) -> Array:
	var bad: Array = []
	for k in ["settings", "lanes", "hulls", "text"]:
		if not dat.has(k):
			bad.append("boats.json: %s is missing" % k)
	if not bad.is_empty():
		return bad
	var s: Dictionary = dat["settings"]
	for k in ["shop", "reach", "search", "land_in", "shore_search", "board_reach", "names", "check_seeds", "shelf_reach", "seat_tiles", "seat_sizes", "voyage", "ferry"]:
		if not s.has(k):
			bad.append("boats.json: settings.%s is missing" % k)
	if not bad.is_empty():
		return bad
	var shop := str(s["shop"])
	var has_row := false
	for sv in GameShops.def(shop).get("services", []):
		if str(sv.get("kind", "")) == "boat":
			has_row = true
	if not GameShops.is_shop(shop) or not has_row:
		bad.append("boats.json: the shop '%s' is no shop with a boat row in shops.json" % shop)
	if float(s["reach"]) < 8.0 or float(s["reach"]) > 512.0:
		bad.append("boats.json: reach must be 8 to 512 tiles")
	if float(s["search"]) < 1000.0 or float(s["search"]) > 6000.0:
		bad.append("boats.json: search must be 1000 to 6000 tiles (a strait's two shores lie up to half the far land's max_gap from the cell its middle is in)")
	if int(s["land_in"]) < 1 or int(s["land_in"]) > 40:
		bad.append("boats.json: land_in must be 1 to 40 tiles")
	if int(s["shore_search"]) < 100 or int(s["shore_search"]) > 2000:
		bad.append("boats.json: shore_search must be 100 to 2000 tiles")
	if float(s["board_reach"]) < 1.0 or float(s["board_reach"]) > 3.0:
		bad.append("boats.json: board_reach must be 1 to 3 tiles")
	if (s["names"] as Array).is_empty() or (s["names"] as Array).any(func(n): return str(n).strip_edges() == "" or str(n).length() > 40):
		bad.append("boats.json: names needs names of 1 to 40 characters")
	if (s["check_seeds"] as Array).is_empty():
		bad.append("boats.json: check_seeds needs a seed")
	bad.append_array(_far_problems(s, dat["lanes"]))
	var fast := GameTravelTime.days_per_tile("airship")
	var foot := GameTravelTime.days_per_tile("walk")
	var seen := {}
	if (dat["hulls"] as Array).is_empty():
		bad.append("boats.json: there is no hull")
	for h in dat["hulls"]:
		var id := str(h.get("id", ""))
		var missing := false
		for k in ["id", "name", "about", "price", "build", "pace", "look"]:
			if not h.has(k):
				bad.append("boats.json: the hull '%s' has no %s" % [id, k])
				missing = true
		if missing:
			continue
		if seen.has(id) or id == "":
			bad.append("boats.json: the hull '%s' is listed twice or has no id" % id)
		seen[id] = true
		if str(h["name"]) == "" or str(h["about"]) == "":
			bad.append("boats.json: the hull '%s' needs a name and words about it" % id)
		if int(h["price"]) < 1 or int(h["build"].get("fee", 0)) < 1:
			bad.append("boats.json: the hull '%s' needs a price and a build fee of at least 1" % id)
		var mats: Dictionary = h["build"].get("materials", {})
		if mats.is_empty():
			bad.append("boats.json: the hull '%s' is built from nothing" % id)
		for m in mats:
			if not GameMaterials.has(str(m)) or int(mats[m]) < 1:
				bad.append("boats.json: the hull '%s' is built from '%s', which is no material or no count" % [id, m])
		var p := float(h["pace"])
		var rate := GameTravelTime.days_per_tile("boat", p)
		if p < 0.25 or p > 2.0 or rate <= fast or rate >= foot:
			bad.append("boats.json: the hull '%s' needs a pace of 0.25 to 2 that sails slower than the airship (%s days a tile) and quicker than walking (%s)" % [id, fast, foot])
		var lk: Dictionary = h["look"]
		for k in LOOK_COLOURS:
			if not str(lk.get(k, "")).is_valid_html_color():
				bad.append("boats.json: the look of '%s' has no colour %s" % [id, k])
		if float(lk.get("w", 0.0)) < 1.0 or float(lk.get("w", 0.0)) > 6.0 or float(lk.get("h", 0.0)) < 1.0 or float(lk.get("h", 0.0)) > 6.0 or float(lk.get("seat", -1.0)) < 0.0 or typeof(lk.get("sail")) != TYPE_BOOL:
			bad.append("boats.json: the look of '%s' needs w and h of 1 to 6 tiles, a seat of 0 or more and sail true or false" % id)
		var seats: Variant = lk.get("seats")
		if typeof(seats) != TYPE_ARRAY or (seats as Array).is_empty() or (seats as Array).any(func(o): return typeof(o) not in [TYPE_INT, TYPE_FLOAT] or absf(float(o)) > float(lk.get("w", 0.0)) * 0.5):
			bad.append("boats.json: the look of '%s' needs seats, each within the hull" % id)
	for k in TEXT_KEYS:
		if str(dat["text"].get(k, "")).strip_edges() == "":
			bad.append("boats.json: text.%s is missing" % k)
	return bad
