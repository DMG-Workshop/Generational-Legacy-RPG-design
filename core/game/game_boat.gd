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
class_name GameBoat
extends RefCounted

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
	return str(data()["text"].get(key, key)).format(vals)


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
	for l in GameFarLand.links_in(d.seed_value, f, rect):
		if str(l["kind"]) != "strait":
			continue
		var sa: Vector2 = l["shore_a"]
		var sb2: Vector2 = l["shore_b"]
		var da := here.distance_to(sa)
		var db := here.distance_to(sb2)
		if minf(da, db) > reach:
			continue
		var from_a := da <= db
		var from: Vector2 = sa if from_a else sb2
		var to: Vector2 = sb2 if from_a else sa
		var inland: Vector2 = (l["b"] if from_a else l["a"]) as Vector2
		var side := "a" if from_a else "b"
		out.append({"id": voyage_id(l["cell"], side), "cell": l["cell"], "from": from, "to": to, "inland": inland, "gap": float(l["gap"]), "near": minf(da, db), "side": side})
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["near"]) < float(b["near"]) or (float(a["near"]) == float(b["near"]) and str(a["id"]) < str(b["id"])))
	for r in out:
		var land := landing(d, r)
		r["landing"] = land
		if land == NONE:
			r["tiles"] = 0
			r["days"] = 0.0
		else:
			r["tiles"] = GameTravel.tiles(sb.heir, land)
			r["days"] = GameTravelTime.days("boat", int(r["tiles"]), pace(kind_of(d)))
			r["dir"] = GameTravel.compass(sb.heir, land)
	return out.filter(func(r: Dictionary) -> bool: return r["landing"] != NONE)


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
	return GameFarTravel.find_land(d, aim)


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
	var d := sb.d
	var land: Vector2i = v["landing"]
	var tiles := int(v["tiles"])
	var secs := GameTravelTime.seconds_of(float(v["days"]))
	d.boat["aboard"] = false
	var msgs: Array = []
	GameClock.feed(d, secs, msgs)
	for m in msgs:
		sb.log.append({"kind": "travel", "text": str(m.get("text", m)) if m is Dictionary else str(m)})
	GameTravel.set_down(sb, land, "boat:" + str(v["id"]))
	var line := text("sailed", {"heir": d.heir.name, "ship": ship_name(d), "tiles": GameText.num(tiles), "time": GameTravelTime.words(float(v["days"]))})
	sb.log.append({"kind": "travel", "text": line})
	return {"ok": true, "text": line}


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
	"no_landing", "boarded", "landed", "sailed", "blocked"]


static func validate() -> Array:
	return problems(data())


## Every problem with a boats table (the game's own, or one a test breaks).
static func problems(dat: Dictionary) -> Array:
	var bad: Array = []
	for k in ["settings", "hulls", "text"]:
		if not dat.has(k):
			bad.append("boats.json: %s is missing" % k)
	if not bad.is_empty():
		return bad
	var s: Dictionary = dat["settings"]
	for k in ["shop", "reach", "search", "land_in", "shore_search", "board_reach", "names", "check_seeds"]:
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
	for k in TEXT_KEYS:
		if str(dat["text"].get(k, "")).strip_edges() == "":
			bad.append("boats.json: text.%s is missing" % k)
	return bad
