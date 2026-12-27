## The kingdom, stage 4: market and works (data/world/works.json; the section ui/play/kingdom_works.gd of the Kingdom panel, what is drawn in
## ui/play/works_art.gd). A town the house holds grows: a trader asks for a market, in a settlement shopkeepers ask for a place, and the town
## spends its chest on works, one at a time.
## STATE: `works` in a holding (written only once there is something to say of it, in the order of BLANK): `market` the year it was granted
## (-1: none), `list` the works that stand (ids, in the data's order), `doing` {id, year (it is done in)} or {}, and `more`, how many lots there
## were when the ground was paced out again (0: it was not). The shops are lots of the settlement's `site` like any home, their kind the
## service's id, so GameSettle raises them; `shops` never lists one twice. Whole numbers all through.
## WHAT STANDS THERE goes through GameSettle.sync with the rest: the ring of a palisade or wall (GameTownRing, GameWalls), the doors of the
## shops (GameSpaces). A settlement's shop is laid out as the same service of an authored town and its panel runs as that town (`stand_in`),
## but its shelves are its own: filled and emptied under the settlement's id (GameWorld.stock_place).
## MONEY: gold comes from the town's chest when that can pay the whole, else from the purse; nothing spent here ever comes back, whether the
## work is stopped, the place given up or lost. Nothing here draws dice: no yearly roll is new, so there is no gate and no law to adopt.
## A town held against the house (GameWatch.occupied) has no market, no works and closed shops; what was built stands and is the house's
## again with the town.
class_name GameWorks
extends RefCounted

const PATH := "res://data/world/works.json"
const BLANK := {"market": -1, "list": [], "doing": {}, "more": 0}
const LAND := "land"   # the ask that is another shop on each kind of land

static var _cache: Dictionary = {}
static var _rings: Dictionary = {}   # what a ring hangs on -> GameTownRing.plan
static var _wells: Dictionary = {}   # a settlement and its ground -> where its well stands


static func data() -> Dictionary:
	if _cache.is_empty():
		_cache = GameData.load_json(PATH)
	return _cache


static func text(key: String, vals: Dictionary = {}) -> String:
	return str(data()["text"][key]).format(vals)


# ---------------------------------------------------------------- the state

## The works of a holding as they are written (to read only: `_write` changes them).
static func of(h: Dictionary) -> Dictionary:
	return h.get("works", BLANK)


static func _write(h: Dictionary, changes: Dictionary) -> void:
	var w := {}
	for k in BLANK:
		w[k] = changes.get(k, of(h)[k])
	if w == BLANK:
		h.erase("works")
	else:
		h["works"] = w
	GameSettle.changed()


static func def(id: String) -> Dictionary:
	for w in data()["works"]:
		if str(w["id"]) == id:
			return w
	return {}


static func has(h: Dictionary, id: String) -> bool:
	return h.has("works") and id in h["works"]["list"]


## What the works of a holding add up to under one of the data's keys (`rest`, `settlers`, `stores`).
static func total(h: Dictionary, key: String) -> int:
	var n := 0
	if h.has("works"):
		for id in h["works"]["list"]:
			n += int(def(str(id)).get(key, 0))
	return n


## How many wall pieces a settlement's palisade or wall counts as (GameWatch.defence_of); 0 for a chartered town, whose own are counted there.
static func walls(h: Dictionary) -> int:
	var n := 0
	if h.has("works"):
		for id in h["works"]["list"]:
			n = maxi(n, int(def(str(id)).get("walls", 0)))
	return n


static func _kind(h: Dictionary) -> String:
	return GameSettle.KIND if h.has("site") else "town"


## The works a holding can have.
static func works_for(h: Dictionary) -> Array:
	return data()["works"].filter(func(w): return _kind(h) in w["for"])


# ---------------------------------------------------------------- the market

static func market(h: Dictionary) -> bool:
	return h.has("works") and int(h["works"]["market"]) >= 0


## What each home pays a year on top of its dues (GameKingdom.dues).
static func per_home(h: Dictionary) -> int:
	return int(data()["market"]["per_home"]) if market(h) else 0


## What the market brings in a year as the town stands now.
static func market_gold(d: GameDynasty, h: Dictionary) -> int:
	return GameKingdom.dues_at(d, h, int(data()["market"]["per_home"]))


## The towns the house has granted a market that the towns' calendar does not know by itself: its settlements and its chartered towns of the
## far world, these while they stand there to hold one (GameFarPlaces raises a town as the heir comes near). None held against the house.
static func market_places(d: GameDynasty) -> Array:
	if d.kingdom.is_empty():
		return []
	return GameKingdom.holdings(d).filter(func(h): return market(h) and keeps_days(h) and not GameWatch.occupied(h) and (h.has("site") or GameFarPlaces.raised(str(h["id"])))).map(func(h): return str(h["id"]))


## Whether a granted market has days of its own on the towns' calendar (a home town has kept its days all along).
static func keeps_days(h: Dictionary) -> bool:
	return h.has("site") or GameFarTravel.is_far_town(str(h["id"]))


## Whether a town is held against the house: no market is held there and its shops are shut.
static func closed_town(d: GameDynasty, id: String) -> bool:
	return not d.kingdom.is_empty() and GameWatch.occupied(GameKingdom.holding(d, id))


## "" or the line on every shutter of the town the heir is in, while it is held against the house.
static func closed_line(d: GameDynasty) -> String:
	if d.kingdom.is_empty() or not closed_town(d, GameKingdom.price_place(d)):
		return ""
	return text("closed", {"town": GameKingdom.holding(d, GameKingdom.price_place(d))["name"]})


static func market_error(d: GameDynasty, id: String) -> String:
	var why := _shut(d, id)
	if why != "":
		return why
	var h := GameKingdom.holding(d, id)
	if market(h):
		return text("work_has")
	if int(h["homes"]) < int(data()["market"]["homes"]):
		return text("market_why", {"n": GameText.num(int(data()["market"]["homes"]))})
	return _cost_error(d, h, data()["market"])


static func grant_market(d: GameDynasty, id: String) -> Dictionary:
	var why := market_error(d, id)
	if why != "":
		return GameKingdom._no(why)
	var h := GameKingdom.holding(d, id)
	_pay(d, h, data()["market"])
	_write(h, {"market": GameKingdom._year(d)})
	return GameKingdom._ok(d, text("market_told", {"heir": d.heir.name, "town": h["name"]}))


# ---------------------------------------------------------------- paying

## Why nothing of a town can be built now, "" when it can.
static func _shut(d: GameDynasty, id: String) -> String:
	var h := GameKingdom.holding(d, id)
	return GameKingdom.text("busy") if h.is_empty() or GameKingdom._busy(d) else GameKingdom.shut_error(d, h)


static func gold_of(d: GameDynasty, c: Dictionary) -> int:
	return GameKingdom._gold(d, float(c["gold"]))


static func _parts(c: Dictionary) -> Dictionary:
	return {"timber": int(c.get("timber", 0)), "stone": int(c.get("stone", 0))}


static func chest_pays(d: GameDynasty, h: Dictionary, c: Dictionary) -> bool:
	return int(h["chest"]) >= gold_of(d, c)


static func _cost_error(d: GameDynasty, h: Dictionary, c: Dictionary) -> String:
	var why := GameSettle.stores_error(d, _parts(c))
	if why != "":
		return why
	return "" if chest_pays(d, h, c) or d.heir.gold >= gold_of(d, c) else GameKingdom.text("gold_short", {"gold": GameText.num(gold_of(d, c))})


static func _pay(d: GameDynasty, h: Dictionary, c: Dictionary) -> void:
	GameSettle.spend_stores(d, _parts(c))
	if chest_pays(d, h, c):
		h["chest"] = int(h["chest"]) - gold_of(d, c)
	else:
		d.heir.gold -= gold_of(d, c)


## A cost in words: "300 gold, 60 timber".
static func cost_text(d: GameDynasty, c: Dictionary) -> String:
	var out: Array = [text("cost_gold", {"n": GameText.num(gold_of(d, c))})]
	for k in ["timber", "stone"]:
		if int(c.get(k, 0)) > 0:
			out.append(text("cost_" + k, {"n": GameText.num(int(c[k]))}))
	return ", ".join(out)


# ---------------------------------------------------------------- the shops of a settlement

## Whether a lot's kind is a shop's.
static func is_shop(kind: String) -> bool:
	return kind != "" and kind != LAND and (data()["shops"]["asks"].any(func(a): return str(a["id"]) == kind) or kind in data()["shops"]["land"].values())


## Who asks for a place in a settlement, in order: [{id (the service), homes}].
static func asks(d: GameDynasty, h: Dictionary) -> Array:
	var land: Dictionary = data()["shops"]["land"]
	return data()["shops"]["asks"].map(func(a): return {"id": str(a["id"]) if str(a["id"]) != LAND else str(land.get(GameWorldGen.biome_at(d.seed_value, int(h["x"]), int(h["z"])), land.values()[0])), "homes": int(a["homes"])})


## The shops of a settlement: [[service, year it is done in], ...] in the order they were built.
static func shops(h: Dictionary) -> Array:
	return h["site"]["lots"].filter(func(l): return is_shop(str(l[4]))).map(func(l): return [str(l[4]), int(l[5])]) if h.has("site") else []


## The next to ask for a place, {} when nobody is left to.
static func next_ask(d: GameDynasty, h: Dictionary) -> Dictionary:
	if h.has("site"):
		var have := shops(h).map(func(s): return s[0])
		for a in asks(d, h):
			if a["id"] not in have:
				return a
	return {}


static func shop_error(d: GameDynasty, id: String, service: String) -> String:
	var why := _shut(d, id)
	if why != "":
		return why
	var h := GameKingdom.holding(d, id)
	if not h.has("site"):
		return GameKingdom.text("busy")
	if shops(h).any(func(s): return s[0] == service):
		return text("shop_has", {"town": h["name"]})
	var ask := next_ask(d, h)
	if ask.is_empty() or str(ask["id"]) != service:
		return GameKingdom.text("busy")
	var c: Dictionary = data()["shops"]
	if int(h["homes"]) < int(ask["homes"]):
		return text("shop_homes", {"n": GameText.num(int(ask["homes"]))})
	if int(h["order"]) < int(c["order"]):
		return text("shop_order", {"n": GameText.num(int(c["order"]))})
	if shops(h).any(func(s): return int(s[1]) > GameKingdom._year(d)):
		return text("shop_busy")
	if free_lot(h).is_empty():
		return text("shop_lot_wall" if int(of(h)["more"]) == 0 else "shop_lot", {"town": h["name"]})
	return _cost_error(d, h, c)


## The free lot a shop takes: the largest, the first of its size. [] for none.
static func free_lot(h: Dictionary) -> Array:
	var best: Array = []
	for l in h["site"]["lots"]:
		if str(l[4]) == "" and (best.is_empty() or int(l[2]) * int(l[3]) > int(best[2]) * int(best[3])):
			best = l
	return best


static func shop_name(service: String) -> String:
	return str(GameSpaces.data()["service_names"].get(service, service)).to_lower()


static func build_shop(d: GameDynasty, id: String, service: String) -> Dictionary:
	var why := shop_error(d, id, service)
	if why != "":
		return GameKingdom._no(why)
	var h := GameKingdom.holding(d, id)
	_pay(d, h, data()["shops"])
	var l := free_lot(h)
	l[4] = service
	l[5] = GameSettle.done_year(d)
	GameSettle.changed()
	return GameKingdom._ok(d, text("shop_told", {"town": h["name"], "shop": shop_name(service)}))


## The authored town a settlement's shop is laid out and run as: the plainest that has the service.
static func stand_in(service: String) -> String:
	var best := ""
	for t in GameTown.towns():
		var p := GameWorld.place(str(t))
		if service in p.get("services", []) and (best == "" or int(p.get("shop_tier", 1)) < int(GameWorld.place(best).get("shop_tier", 1))):
			best = str(t)
	return best


## The doors of a settlement's finished shops for GameSpaces: service -> {door, stand_in}.
static func doors(h: Dictionary, year: int) -> Dictionary:
	var out := {}
	for l in h["site"]["lots"]:
		if is_shop(str(l[4])) and int(l[5]) <= year:
			out[str(l[4])] = {"door": GameSettle.door_of(l), "stand_in": stand_in(str(l[4]))}
	return out


# ---------------------------------------------------------------- the works

static func work_error(d: GameDynasty, id: String, work: String) -> String:
	var why := _shut(d, id)
	if why != "":
		return why
	var h := GameKingdom.holding(d, id)
	var w := def(work)
	if w.is_empty() or _kind(h) not in w["for"]:
		return GameKingdom.text("busy")
	if has(h, work):
		return text("work_has")
	if not (of(h)["doing"] as Dictionary).is_empty():
		return text("work_busy")
	if h.has("site") and not GameSettle.hall_done(h, GameKingdom._year(d)):
		return GameSettle.text("home_hall")
	if str(w.get("needs", "")) != "" and not has(h, str(w["needs"])):
		return text("work_needs", {"work": str(def(str(w["needs"]))["name"]).to_lower()})
	return _cost_error(d, h, w)


## Begins a work. A palisade has the ground paced out once more first (GameSettle.more_lots: the one time this stage judges any land).
static func start(d: GameDynasty, id: String, work: String) -> Dictionary:
	var why := work_error(d, id, work)
	if why != "":
		return GameKingdom._no(why)
	var h := GameKingdom.holding(d, id)
	var w := def(work)
	_pay(d, h, w)
	var line := text("work_told", {"town": h["name"], "work": str(w["name"]).to_lower()})
	var to := {"doing": {"id": work, "year": GameSettle.done_year(d) - 1 + GameCrown.works_years(d, int(w["years"]))}}   # (a law may slow it)
	if int(w.get("walls", 0)) > 0 and int(of(h)["more"]) == 0:
		var had: int = (h["site"]["lots"] as Array).size()
		var n := GameSettle.more_lots(d, h, int(data()["ground"]["lots"]), int(data()["ground"]["reach"]))
		to["more"] = had
		line += " " + text("ground_more" if n > 0 else "ground_none", {"n": GameText.num(n)})
	_write(h, to)
	return GameKingdom._ok(d, line)


## Stops the work under way: what was paid for it is gone.
static func stop(d: GameDynasty, id: String) -> Dictionary:
	var why := _shut(d, id)
	if why != "" or (of(GameKingdom.holding(d, id))["doing"] as Dictionary).is_empty():
		return GameKingdom._no(why if why != "" else GameKingdom.text("busy"))
	var h := GameKingdom.holding(d, id)
	var name := str(def(str(of(h)["doing"]["id"]))["name"]).to_lower()
	_write(h, {"doing": {}})
	return GameKingdom._ok(d, text("stopped", {"town": h["name"], "work": name}))


## How many homes a new street adds to a chartered town: a quarter of what it has, those standing empty since a defence was lost with them.
static func street_homes(h: Dictionary) -> int:
	return maxi(1, int(floor(float(int(h["homes"]) + int(GameWatch.of(h)["gone"])) * float(def("street")["homes_share"]))))


## What a work does, in words.
static func does(h: Dictionary, work: String) -> String:
	var w := def(work)
	return text("does_" + work, {"n": GameText.num(street_homes(h) if w.has("homes_share") else int(w.get("rest", w.get("settlers", 0))))})


## One year in a holding (GameKingdom.on_years): what was being built is finished; in a year people came, whoever asks for a place is told of.
static func on_year(d: GameDynasty, h: Dictionary, y: int, told: Array) -> void:
	var name := str(h["name"])
	if h.has("works") and not (h["works"]["doing"] as Dictionary).is_empty() and int(h["works"]["doing"]["year"]) <= y:
		var id := str(h["works"]["doing"]["id"])
		var w := def(id)
		if w.has("homes_share"):
			h["homes"] = mini(200, int(h["homes"]) + street_homes(h))
		h["order"] = mini(100, int(h["order"]) + int(w.get("rest", 0)))
		var list: Array = of(h)["list"] + [id]
		_write(h, {"doing": {}, "list": data()["works"].map(func(e): return str(e["id"])).filter(func(e): return e in list)})
		told.append(text("work_done", {"town": name, "work": str(w["name"]).to_lower()}))
		GameTownMemory.note(d, str(h["id"]), "work", id)
	if not h.has("site"):
		return
	for s in shops(h):
		if int(s[1]) == y:
			told.append(text("shop_done", {"town": name, "shop": shop_name(s[0])}))
	if int(h["site"]["came"]) == y:
		var ask := next_ask(d, h)
		if not market(h) and int(h["homes"]) >= int(data()["market"]["homes"]):
			told.append(text("asks_market", {"town": name}))
		elif not ask.is_empty() and int(h["homes"]) >= int(ask["homes"]) and int(h["order"]) >= int(data()["shops"]["order"]):
			told.append(text("asks_year", {"town": name, "who": _lower(text("who_" + str(ask["id"])))}))


static func _lower(s: String) -> String:
	return s.left(1).to_lower() + s.substr(1)


# ---------------------------------------------------------------- what stands there (GameSettle.sync)

## What of a settlement's works is seen, for GameSettle to compare: nothing drawn again while this is the same.
static func mark(h: Dictionary, year: int) -> int:
	return hash([walls(h), has(h, "well"), market(h), doors(h, year), _far_roads(h)] + ([GameWorksYard.ids().map(func(id): return has(h, id) or str(of(h)["doing"].get("id", "")) == id)] if GameWorksYard.any(h) else [])) if h.has("works") or not shops(h).is_empty() else 0


## Grows when a road can have come near a ring that stands (a far block loaded); 0 while none does.
static func land_mark() -> int:
	return GameWorldGen.places_rev() if GameWalls.own_count() > 0 else 0


## The far roads now loaded by a walled settlement: its ring opens for them.
static func _far_roads(h: Dictionary) -> int:
	if walls(h) == 0:
		return 0
	var ground := Rect2i(int(h["x"]) - 32, int(h["z"]) - 32, 65, 65)
	return hash(GameWorldGen.runtime_roads().filter(func(r): return GameWorldGen.road_footprint(r).intersects(ground)))


## Raises, changes or takes down the ring of a settlement (its lots standing already).
static func raise(d: GameDynasty, h: Dictionary) -> void:
	var id := str(h["id"])
	if walls(h) == 0:
		GameWalls.remove_own(id)
		return
	var mat := "" if has(h, "wall") else "pale"
	var key := hash([d.seed_value, d.world_gen, d.far_gen, d.town_gen, id, h["site"]["green"], h["site"]["lots"].map(func(l): return l.slice(0, 4) + [l[6]]), mat, _far_roads(h)])
	if not _rings.has(key):
		if _rings.size() > 16:
			_rings.clear()
		GameWalls.remove_own(id)   # (the ground is looked at without the old one)
		_rings[key] = GameTownRing.plan(d, h, mat)
	GameWalls.add_own(id, int(h["x"]), int(h["z"]), _rings[key])


## The tiles of a settlement's ground that are spoken for: its lots and doorsteps, built or not, its lanes and the green.
static func taken(h: Dictionary) -> Dictionary:
	var out := {Vector2i(int(h["site"]["green"][0]), int(h["site"]["green"][1])): true}
	for l in h["site"]["lots"]:
		for t in GameSettle.lane_of(l):
			out[t] = true
		for dz in int(l[3]):
			for dx in int(l[2]):
				out[Vector2i(int(l[0]) + dx, int(l[1]) + dz)] = true
	return out


## What a settlement keeps clear of stalls: what is spoken for, its well, its granary and way-house, and a few tiles within each gate.
static func kept_clear(d: GameDynasty, h: Dictionary) -> Dictionary:
	var out := taken(h)
	out.merge(GameWorksYard.tiles(d, h))
	var w := well(d, h)
	for dz in [-1, 0, 1]:
		for dx in [-1, 0, 1]:
			out[w + Vector2i(dx, dz)] = true
	for g in GameWalls.gates(str(h["id"])):
		for deep in 5:
			for off in range(-3, 4):
				var dir: Vector2i = g["dir"]
				out[(g["inner"] as Vector2i) - dir * deep + (Vector2i(off, 0) if dir.x == 0 else Vector2i(0, off))] = true
	return out


## Where a holding's well stands, once it has one: by a settlement's green, or off the square of a chartered town (GameWorksYard.well_spot), on open
## ground of nobody's. NOWHERE for none.
static func well(d: GameDynasty, h: Dictionary) -> Vector2i:
	if not has(h, "well"):
		return GameWorldGen.NOWHERE
	return well_place(d, h) if h.has("site") else GameWorksYard.well_spot(d, h)


## Where a settlement's well stands or would stand.
static func well_place(d: GameDynasty, h: Dictionary) -> Vector2i:
	var key := "%d|%s|%d|%d" % [d.seed_value, h["id"], int(of(h)["more"]), GameTown.own_mark(str(h["id"]))]
	if _wells.has(key):
		return _wells[key]
	if _wells.size() > 24:
		_wells.clear()
	var no := taken(h)
	for dz in range(-2, 3):   # (off the old stones and the tiles beside them)
		for dx in range(-2, 3):
			no[Vector2i(int(h["x"]) + dx, int(h["z"]) + dz)] = true
	var ground := GamePath.world_ground(d, null, GameWorldGen.MINE_SITE, false)
	var green := Vector2i(int(h["site"]["green"][0]), int(h["site"]["green"][1]))
	var best := GameWorldGen.NOWHERE
	var far := INF
	for dz in range(-int(data()["well_near"]), int(data()["well_near"]) + 1):
		for dx in range(-int(data()["well_near"]), int(data()["well_near"]) + 1):
			var t := green + Vector2i(dx, dz)
			var away := Vector2(dx, dz).length() + float(absi(hash([str(h["id"]), dx, dz])) % 100) / 200.0
			if away < far and not no.has(t) and GamePath.passable(ground, Vector3i(t.x, GamePath.SURFACE, t.y), GamePath.data()["movers"]["walker"]):
				best = t
				far = away
	_wells[key] = best
	return best


## The settlement a room's shelves are kept under, "" for a room of any other town (GameWorld.stand_in).
static func stock_place(space_id: String) -> String:
	var s := GameSpaces.space(space_id)
	return str(s.get("place", "")) if bool(s.get("own", false)) else ""


# ---------------------------------------------------------------- loading

## The saved `works` of a holding, checked and written in the order of BLANK; left out when there is nothing in them.
static func load_part(e: Dictionary, h: Dictionary) -> void:
	var v := GameLoad.dict(e.get("works"))
	if v.is_empty():
		return
	var can: Array = works_for(h).map(func(w): return str(w["id"]))
	var listed := GameLoad.arr(v.get("list"))
	var list: Array = []
	for id in can:
		if id in listed and (str(def(id).get("needs", "")) == "" or str(def(id)["needs"]) in list):
			list.append(id)
	var doing := {}
	var at := GameLoad.dict(v.get("doing"))
	var id := GameLoad.text(at.get("id"))
	if id in can and id not in list and GameLoad.is_num(at.get("year")) and (str(def(id).get("needs", "")) == "" or str(def(id)["needs"]) in list):
		doing = {"id": id, "year": GameLoad.whole(at["year"], 0, 0)}
	_write(h, {"market": GameLoad.whole(v.get("market"), -1, -1), "list": list, "doing": doing, "more": GameLoad.whole(v.get("more"), 0, 0, h["site"]["lots"].size()) if h.has("site") else 0})


static func validate() -> Array:
	var out: Array = []
	var d := data()
	for k in ["market", "shops", "works", "ground", "ring", "well_near", "text"]:
		if not d.has(k):
			out.append("works.json has no %s" % k)
	if not out.is_empty():
		return out
	var most := int(GameSettle.data()["survey"]["lots_max"]) + int(d["ground"]["lots"])
	if int(d["market"]["homes"]) < 1 or int(d["market"]["gold"]) < 1 or int(d["market"]["per_home"]) < 1 or int(d["market"]["per_home"]) >= int(GameKingdom.data()["dues"]["per_home"]):
		out.append("works.json: market needs homes and gold above 0, and per_home from 1 to less than the dues of a home")
	var s: Dictionary = d["shops"]
	if int(s["gold"]) < 1 or int(s["timber"]) < 1 or int(s["order"]) < 0 or int(s["order"]) > int(GameKingdom.data()["order"]["rest"]):
		out.append("works.json: shops need gold and timber above 0 and an order a quiet place has")
	var before := 0
	var ids: Array = s["land"].values()
	for a in s["asks"]:
		if int(a["homes"]) < before or int(a["homes"]) + 1 + (s["asks"] as Array).size() - 1 > most:
			out.append("works.json: shops.asks: '%s' must ask no earlier than the one before, with homes there is room for" % a["id"])
		before = int(a["homes"])
		if str(a["id"]) != LAND:
			ids = ids + [str(a["id"])]
	for b in GameWorldGen.data()["biomes"]:
		if not s["land"].has(b):
			out.append("works.json: shops.land has no shop for '%s'" % b)
	for id in ids:
		if stand_in(str(id)) == "" or not GameSpaces.data()["rooms"].has(str(id)):
			out.append("works.json: no town has the shop '%s', or it has no rooms" % id)
		if not d["text"].has("who_" + str(id)):
			out.append("works.json: text.who_%s is missing" % id)
	var seen: Array = []
	var full := int(GameWatch.data()["defence"]["town_walls"])
	for w in d["works"]:
		var id := str(w.get("id", ""))
		if id == "" or id in seen or str(w.get("name", "")) == "" or int(w.get("gold", 0)) < 1 or int(w.get("timber", 0)) < 0 or int(w.get("stone", 0)) < 0 or int(w.get("years", 0)) < 1:
			out.append("works.json: work '%s' needs an id of its own, a name, gold and years above 0" % id)
		if (w["for"] as Array).is_empty() or not (w["for"] as Array).all(func(k): return k in [GameSettle.KIND, "town"]):
			out.append("works.json: work '%s' is for 'settled', 'town' or both" % id)
		if w.has("needs") and str(w["needs"]) not in seen:
			out.append("works.json: work '%s' needs one that is not listed before it" % id)
		if w.has("walls") and (int(w["walls"]) < 1 or int(w["walls"]) > full or w["for"] != [GameSettle.KIND]):
			out.append("works.json: work '%s': a settlement's walls count 1 to %d, a chartered town's own" % [id, full])
		if not d["text"].has("does_" + id):
			out.append("works.json: text.does_%s is missing" % id)
		seen.append(id)
	if not def("street").has("homes_share") or float(def("street")["homes_share"]) <= 0.0 or float(def("street")["homes_share"]) > 0.25:
		out.append("works.json: a street adds a quarter of a town's homes at most")
	if not def("well").has("rest") or int(def("well")["rest"]) + int(GameKingdom.data()["order"]["rest"]) >= int(GameKingdom.data()["order"]["content"]):
		out.append("works.json: the well must leave a town's resting order under kingdom.json order.content")
	if not def("wayhouse").has("settlers") or int(def("wayhouse")["settlers"]) < 1:
		out.append("works.json: the way-house brings settlers")
	var r: Dictionary = d["ring"]
	if int(r["margin"]) < 2 or int(r["cut"]) < 0 or int(r["towers"]) < 1:
		out.append("works.json: ring needs a margin of 2 or more (a walker goes round every house), a cut of 0 or more and towers of 1 or more")
	if int(d["ground"]["reach"]) < 0 or int(d["ground"]["reach"]) > 4 or int(d["ground"]["lots"]) < 1 or most > 24:
		out.append("works.json: ground.reach is 0 to 4 and lots 1 or more, 24 in all at most")
	out.append_array(GameWorksYard.errors(d["works"]))
	if int(d["well_near"]) < 3:
		out.append("works.json: well_near is 3 or more")
	return out
