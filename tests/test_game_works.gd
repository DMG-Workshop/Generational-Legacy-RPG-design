## The kingdom's fourth stage: a town grows. The market and its days, the shops that ask for a place and can be walked into, the works, the ring
## of a palisade or wall that shuts nobody in, and the money rules: nothing is bought for less than it sells for, nothing spent comes back.
## Run: godot --headless --path . -s res://tests/test_game_works.gd
extends SceneTree

const GameApp := preload("res://ui/play/game_app.gd")
const KingdomPanel := preload("res://ui/play/kingdom_panel.gd")
const UiSettings := preload("res://ui/play/ui_settings.gd")
const WorksArt := preload("res://ui/play/works_art.gd")
const World3DView := preload("res://ui/play/world3d_view.gd")

const SEEDS := 10
const SIDES := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]

var checks := 0
var fails := 0


func ok(cond: bool, what: String) -> void:
	checks += 1
	if not cond:
		fails += 1
		print("FAIL: ", what)


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	GameData.load_all()
	GameDynasty.save_path = "user://test_works.json"
	UiSettings.path = "user://test_works_settings.cfg"
	for t in ["test_data", "test_market", "test_market_days", "test_shops", "test_doors", "test_shelves", "test_works", "test_well_and_granary", "test_wayhouse", "test_street", "test_stop", "test_more_ground", "test_ring", "test_ring_walked",
			"test_ring_watch", "test_allies", "test_defence", "test_prices", "test_no_profit", "test_purse", "test_estate", "test_held", "test_save", "test_damaged", "test_quiet", "test_pictures"]:
		call(t)
	await test_panel()
	print("works tests: %d checks, %d failures" % [checks, fails])
	quit(1 if fails > 0 else 0)


# ---------------------------------------------------------------- helpers

func _house(gold: int = 100000, seed_value: int = 7) -> GameDynasty:
	var d := GameDynasty.new_game(seed_value, "Tess", "warrior", "faetouched", "human")
	d.pending_event = {}
	d.heir.gold = gold
	d.heir.age = 30.0
	GameCraft.add_material(d, "oak", 3000)
	GameCraft.add_material(d, "stone", 3000)
	return d


## A settlement at the first ruin with room for `room` buildings: its hall done, `n` homes built and lived in. {} when the world has none near.
func _grown(d: GameDynasty, n: int, room: int = 12) -> Dictionary:
	var mid := Vector2(GameWorldGen.home_bounds().get_center())
	for lm in GameWildsSites.within(d, mid.x, mid.y, 520.0):
		if str(lm["kind"]) != "ruin" or GameSettle.place_error(d, lm) != "" or (GameSettle.survey(d, lm)["lots"] as Array).size() < room:
			continue
		var id := str(lm["id"])
		d.wilds["found"] = [id]
		d.wilds["used"] = {id: {"gen": d.gen, "n": 1}}
		d.wilds["cleared"] = {id: d.gen}
		var res := GameSettle.raise_hall(d, lm, "Stonewick")
		ok(bool(res["ok"]), "the hall is raised: %s" % str(res))
		var h := GameKingdom.holding(d, GameSettle.id_of(lm))
		h["site"]["lots"][0][5] = _y(d)
		for i in n:
			h["site"]["lots"][i + 1][4] = "house"
			h["site"]["lots"][i + 1][5] = _y(d)
		h["homes"] = n
		GameSettle.changed()
		return h
	return {}


## The chartered town of Ironford, the house's.
func _town(d: GameDynasty, id: String = "ironford") -> Dictionary:
	var t := GameKingdom.town(d, id)
	GameKingdom._put(d, "holdings", GameKingdom.holdings(d) + [{"id": id, "kind": "town", "name": t["name"], "x": t["x"], "z": t["z"], "arch": t["arch"], "since": _y(d), "paid": 3000,
		"homes": GameKingdom.homes_of(t), "order": 60, "low": 0, "tax": "fair", "share": 0, "chest": 0, "feast": -1}])
	d.kingdom_gen = GameKingdom.CURRENT
	return GameKingdom.holding(d, id)


func _y(d: GameDynasty) -> int:
	return GameKingdom._year(d)


func _years(d: GameDynasty, n: int) -> Array:
	var msgs: Array = []
	d.world.year += float(n)
	GameKingdom.on_years(d, float(n), msgs)
	return msgs


## A work finished at once.
func _have(h: Dictionary, ids: Array) -> void:
	GameWorks._write(h, {"list": GameWorks.works_for(h).map(func(w): return str(w["id"])).filter(func(w): return w in ids)})


func _stores(d: GameDynasty) -> Array:
	return [d.heir.gold, GameCraft.have(d, "oak"), GameCraft.have(d, "stone")]


# ---------------------------------------------------------------- the data

func test_data() -> void:
	ok(GameWorks.validate().is_empty(), "works.json is sound: %s" % str(GameWorks.validate()))
	ok(GameWorks in GameKingdom.PARTS and GameKingdom.validate().is_empty(), "and is part of the kingdom's")
	var good := GameWorks.data().duplicate(true)
	var breaks := {
		"a market for nothing": func(w): w["market"]["gold"] = 0, "a market dearer than a home": func(w): w["market"]["per_home"] = 50, "a shop nobody runs": func(w): w["shops"]["asks"][0]["id"] = "moon_shop",
		"a shop there is no room for": func(w): w["shops"]["asks"].back()["homes"] = 40, "a land with no shop": func(w): w["shops"]["land"].erase("swamp"), "a wall stronger than a town's": func(w): w["works"].back()["walls"] = 35,
		"a work that needs one after it": func(w): w["works"][0]["needs"] = "wall", "a work for nobody": func(w): w["works"][0]["for"] = [], "a street too long": func(w): w["works"][3]["homes_share"] = 0.5,
		"a well that makes a town content by itself": func(w): w["works"][0]["rest"] = 40, "a ring too close": func(w): w["ring"]["margin"] = 1, "no words": func(w): w["text"].erase("does_well"),
	}
	for b in breaks:
		GameWorks._cache = good.duplicate(true)
		breaks[b].call(GameWorks._cache)
		ok(not GameWorks.validate().is_empty(), "%s is caught" % b)
	GameWorks._cache = {}
	ok(GameWorks.validate().is_empty(), "(and the data is as it was)")


# ---------------------------------------------------------------- the market

func test_market() -> void:
	var d := _house()
	var h := _grown(d, 5)
	var id := str(h["id"])
	var plain := GameKingdom.dues(d, h)
	ok(GameWorks.market_error(d, id) != "" and not bool(GameWorks.grant_market(d, id)["ok"]), "five homes are too few for a market")
	h["homes"] = 6
	plain = GameKingdom.dues(d, h)
	h["chest"] = 300
	var had := _stores(d)
	var gold := GameWorks.gold_of(d, GameWorks.data()["market"])
	ok(gold == 250 and bool(GameWorks.grant_market(d, id)["ok"]) and int(h["chest"]) == 50 and _stores(d) == had, "at six the market is granted, and the chest pays")
	ok(GameWorks.market(h) and not bool(GameWorks.grant_market(d, id)["ok"]) and int(h["chest"]) == 50, "once")
	h["order"] = 60
	ok(GameKingdom.dues(d, h) - plain == 18 and GameWorks.market_gold(d, h) == 18, "it brings in three gold a home a year (%d to %d)" % [plain, GameKingdom.dues(d, h)])
	var e := _house(300)
	var t := _town(e)
	plain = GameKingdom.dues(e, t)
	ok(bool(GameWorks.grant_market(e, "ironford")["ok"]) and e.heir.gold == 50, "a chartered town has one too, from the purse when the chest is short")
	ok(GameKingdom.dues(e, t) == int(round(float(plain) * 11.0 / 8.0)), "with its dues")
	e.heir.age = 15.0
	ok(not bool(GameWorks.start(e, "ironford", "well")["ok"]) and GameWorks.work_error(e, "ironford", "well") == GameKingdom.young_error(e), "nobody under age orders anything")


func test_market_days() -> void:
	var d := _house()
	var h := _grown(d, 7)
	var id := str(h["id"])
	GameSettle.sync(d)
	ok(GameTownLife.markets(d) == GameTownLife.towns() and not GameTownLife.market_today(d, id), "with no market there is no market day")
	_have(h, ["well", "palisade"])
	GameWorks._write(h, {"market": 1})
	GameSettle.sync(d)
	var day := float(GameDay.setting("day_seconds"))
	var noon := fposmod(0.5 - float(GameDay.setting("start_phase")), 1.0) * day
	var on := 0
	var open := 0
	for i in 32:
		d.world_seconds = noon + day * float(i)
		if GameTownLife.market_today(d, id):
			on += 1
			ok(GameTownLife.next_market_day(d, id) == GameDay.day_number(d), "and it is the next one")
		if not GameTownLife.market_open(d, id):
			continue
		open += 1
		var stalls := GameTownLife.stalls_in(d, Rect2i(int(h["x"]) - 24, int(h["z"]) - 24, 49, 49))
		ok(stalls.size() == int(GameTownLife.setting("stalls")), "every stall stands (%d)" % stalls.size())
		var taken := GameWorks.taken(h)
		var well := GameWorks.well(d, h)
		for s in stalls:
			var t := Vector2i(int(s["x"]), int(s["z"]))
			ok(not taken.has(t) and t != well and not GameWalls.blocks(t.x, t.y) and GameWalls.inside(id, t), "a stall is off the lots, the lanes, the well and the wall, and inside it: %s" % t)
			ok(GameTownLife.stall_near(d, t.x, t.y + 1).get("place", "") == id, "and can be traded at")
		ok(GameTownLife.squares_in_bunting(d).any(func(q): return q["place"] == id), "bunting hangs over the green")
		ok(GameTownLife.note(d, Vector2i(int(h["x"]), int(h["z"]))).contains("Stonewick"), "and the status says so: %s" % GameTownLife.note(d, Vector2i(int(h["x"]), int(h["z"]))))
		GameWatch._write(h, {"lost": _y(d), "taken": _y(d), "foe": "bandits"})
		ok(not GameTownLife.market_open(d, id) and GameTownLife.stalls_in(d, Rect2i(int(h["x"]) - 24, int(h["z"]) - 24, 49, 49)).is_empty(), "held by a host there is none")
		GameWatch._write(h, {"lost": -1, "taken": -1, "foe": ""})
	ok(on == 8 and open > 0, "market day comes round every fourth day (%d of 32, %d open)" % [on, open])
	var e := _house()
	var t := _town(e)
	for i in 4:
		e.world_seconds = noon + day * float(i)
		if GameTownLife.market_today(e, "ironford"):
			GameWatch._write(t, {"lost": 1, "taken": 1, "foe": "bandits"})
			ok(not GameTownLife.market_today(e, "ironford"), "nor has a chartered town while it is held")
			return
	ok(false, "(Ironford keeps a market day)")


# ---------------------------------------------------------------- the shops

func test_shops() -> void:
	var d := _house()
	var h := _grown(d, 3)
	var id := str(h["id"])
	var order := GameWorks.asks(d, h).map(func(a): return a["id"])
	ok(order.slice(0, 5) == ["store", "forge", "tavern", "bakery", "temple"] and order.size() == 6 and GameWorks.is_shop(order[5]), "they ask in order: %s" % str(order))
	ok(GameWorks.shop_error(d, id, "store") != "", "three homes are too few for a store")
	h["homes"] = 4
	h["order"] = 49
	ok(GameWorks.shop_error(d, id, "store") != "", "and nobody opens a shop in a restless place")
	h["order"] = 60
	ok(GameWorks.shop_error(d, id, "forge") != "" and not bool(GameWorks.build_shop(d, id, "forge")["ok"]), "the smith waits their turn")
	h["chest"] = 1000
	var had := _stores(d)
	ok(bool(GameWorks.build_shop(d, id, "store")["ok"]) and int(h["chest"]) == 850 and _stores(d) == [had[0], had[1] - 20, had[2]], "a store is 150 gold of the chest and 20 timber of the stores")
	h["homes"] = 12   # (more than are built: only what is asked is looked at here)
	ok(GameWorks.shop_error(d, id, "forge") == GameWorks.text("shop_busy"), "one is built at a time")
	var b := GameSettle.buildings_of(d, h).filter(func(x): return str(x["kind"]) in ["scaffold", "store"])
	ok(b.size() == 1 and str(b[0]["kind"]) == "scaffold" and GameWorks.doors(h, _y(d)).is_empty(), "it is a scaffold with no door yet")
	h["homes"] = 3
	var told := _years(d, 1)
	ok(told.any(func(m): return str(m).contains("store")) and GameWorks.doors(h, _y(d)).keys() == ["store"], "a year on it opens: %s" % str(told))
	for l in h["site"]["lots"]:
		if str(l[4]) == "":
			l[4] = "house"
			l[5] = _y(d)
	h["homes"] = 9
	h["order"] = 60
	ok(GameWorks.shop_error(d, id, "forge").contains("palisade"), "with no free lot it says what would help: %s" % GameWorks.shop_error(d, id, "forge"))
	ok(GameWorks.next_ask(d, _town(d)).is_empty() and GameWorks.shop_error(d, "ironford", "store") != "", "a chartered town has its shops already")


## Every shop there can be: its door on the open world opens its own room, which leads back out to it.
func test_doors() -> void:
	var d := _house()
	var h := _grown(d, 4)
	var id := str(h["id"])
	var kinds: Array = ["store", "forge", "tavern", "bakery", "temple"]
	for k in GameWorks.data()["shops"]["land"].values():
		if k not in kinds:
			kinds.append(k)
	var noon := fposmod(0.45 - float(GameDay.setting("start_phase")), 1.0) * float(GameDay.setting("day_seconds"))
	d.world_seconds = noon
	for i in range(0, kinds.size(), 6):
		var some := kinds.slice(i, i + 6)
		for j in 6:
			h["site"]["lots"][5 + j][4] = some[j] if j < some.size() else ""
			h["site"]["lots"][5 + j][5] = _y(d) if j < some.size() else 0
		GameSettle.changed()
		var sb := GameSandbox.start(d)
		for j in some.size():
			var k := str(some[j])
			var l: Array = h["site"]["lots"][5 + j]
			var door := GameSettle.door_of(l)
			sb.heir = door
			sb.creatures.clear()
			ok(str(GameTown.at(int(l[0]), int(l[1])).get("kind", "")) == k, "a %s stands on its lot" % k)
			ok(sb.door_here() == GameSpaces.of_service(id, k) and sb.door_here() != "", "%s: its door is on the doorstep" % k)
			sb.enter()
			var sp := GameSpaces.space(sb.space)
			ok(str(sp.get("layout", "")) == k and not sb.interior.is_empty() and str(sp["place"]) == id, "%s: it opens its own room" % k)
			var who: Array = GamePeople.data()["people"].filter(func(p): return str(p["layout"]) == k)
			var res: Dictionary = GamePeople.talk(d, sb.space, who[0])
			ok(str(res["open"]) != "" and k in GameWorld.place(str(res["stand_in"])).get("services", []), "%s: whoever works there opens the shop (%s)" % [k, res["text"]])
			ok(bool(sb.leave()["ok"]) and sb.heir == door and sb.space == "world" and sb.town_id() == id, "%s: and it leads back out" % k)
		GameSettle.sync(d)
	GameWatch._write(h, {"lost": _y(d), "taken": _y(d), "foe": "bandits"})
	var sb2 := GameSandbox.start(d)
	var lot: Array = h["site"]["lots"][5]
	sb2.heir = GameSettle.door_of(lot)
	sb2.refresh()
	sb2.enter()
	var p: Dictionary = GamePeople.data()["people"].filter(func(x): return str(x["layout"]) == str(lot[4]))[0]
	var shut: Dictionary = GamePeople.talk(d, sb2.space, p)
	ok(str(shut["open"]) == "" and str(shut["text"]).contains("Stonewick"), "in a town held against the house nobody trades: %s" % shut["text"])
	ok(sb2.space != "world" and bool(GameSettle.sync(d)) == false and bool(sb2.leave()["ok"]) and sb2.heir == GameSettle.door_of(lot), "and one can go out again")
	# the place given up from inside one of its shops
	GameWatch._write(h, {"lost": -1, "taken": -1, "foe": ""})
	sb2.enter()
	ok(sb2.space != "world" and bool(GameKingdom.give_up(d, id)["ok"]), "(the town is given up from within a shop)")
	sb2.step(3)
	ok(not sb2.interior.is_empty() and bool(sb2.leave()["ok"]) and sb2.space == "world" and GameTown.own_count() == 0 and GameSpaces.at_tile(sb2.heir.x, sb2.heir.y) == GameSpaces.root_id(), "whoever was in one of its shops walks out into the open")


## A settlement's shelves are its own: other goods than the town it is run as, and what is bought there is gone from there alone.
func test_shelves() -> void:
	var d := _house()
	var h := _grown(d, 4)
	var id := str(h["id"])
	d.world_seconds = fposmod(0.45 - float(GameDay.setting("start_phase")), 1.0) * float(GameDay.setting("day_seconds"))
	var town := GameWorks.stand_in("bakery")
	var was := d.world.location
	d.world.stand_in(town)
	var there := GameShops.stock(d, "bakery")
	d.world.stand_in(town, id)
	var here := GameShops.stock(d, "bakery")
	ok(not here.is_empty() and JSON.stringify(here) == JSON.stringify(GameShopStock.build(d.seed_value, d.gen, id, int(GameWorld.place(town).get("shop_tier", 1)), "bakery", _y(d), str(d.world.season()["id"]))), "its shelves are filled under its own id")
	var e: Dictionary = here[0]
	GameShops.buy(d, "bakery", str(e["key"]))
	ok(GameShops.stock(d, "bakery").size() == here.size() - 1 and d.shop_sold.has("%s|bakery" % id), "what is bought is gone")
	d.world.stand_in(town)
	ok(JSON.stringify(GameShops.stock(d, "bakery")) == JSON.stringify(there), "and nothing is gone from %s" % town)
	d.world.stand_out()
	ok(d.world.location == was and d.world.stock_place() == was, "and the family is where it was")


# ---------------------------------------------------------------- the works

func test_works() -> void:
	var d := _house()
	var h := _grown(d, 5)
	var id := str(h["id"])
	for w in GameWorks.data()["works"]:
		var wid := str(w["id"])
		if "settled" not in w["for"]:
			ok(GameWorks.work_error(d, id, wid) != "", "%s is not for a settlement" % wid)
			continue
		h["chest"] = 5000
		var had := _stores(d)
		if w.has("needs"):
			var list: Array = GameWorks.of(h)["list"].duplicate()
			_have(h, [])
			ok(not bool(GameWorks.start(d, id, wid)["ok"]) and _stores(d) == had, "%s waits for the %s" % [wid, w["needs"]])
			_have(h, list)
		var res := GameWorks.start(d, id, wid)
		ok(bool(res["ok"]) and int(h["chest"]) == 5000 - int(w["gold"]) and _stores(d) == [had[0], had[1] - int(w["timber"]), had[2] - int(w["stone"])], "%s is paid from the chest and the stores: %s" % [wid, res["message"]])
		var paid := _stores(d)
		ok(not bool(GameWorks.start(d, id, "well")["ok"]) and not bool(GameWorks.start(d, id, "granary")["ok"]) and _stores(d) == paid, "one work at a time")
		if int(w["years"]) > 1:
			_years(d, 1)
			ok(not GameWorks.has(h, wid), "%s takes longer than a year" % wid)
		var told := _years(d, 1)
		ok(GameWorks.has(h, wid) and (GameWorks.of(h)["doing"] as Dictionary).is_empty() and told.any(func(m): return str(m).contains(str(w["name"]).to_lower())), "%s is finished and told of" % wid)
		ok(GameWorks.work_error(d, id, wid) == GameWorks.text("work_has"), "and not built twice")
	ok(GameWorks.of(h)["list"] == ["well", "granary", "wayhouse", "palisade", "wall"], "they are kept in the data's order: %s" % str(GameWorks.of(h)["list"]))
	var poor := _house(1000)
	var q := _grown(poor, 4)
	poor.heir.gold = 5
	q["chest"] = 10
	ok(not bool(GameWorks.start(poor, str(q["id"]), "well")["ok"]) and poor.heir.gold == 5 and int(q["chest"]) == 10, "without the gold nothing is begun or taken")
	poor.heir.gold = 5000
	for m in ["oak", "stone"]:
		GameCraft.add_material(poor, m, -GameCraft.have(poor, m))
	ok(not bool(GameWorks.start(poor, str(q["id"]), "well")["ok"]) and poor.heir.gold == 5000, "nor without the stone")


func test_well_and_granary() -> void:
	var d := _house()
	var h := _grown(d, 5)
	h["order"] = 60
	ok(GameKingdom.order_after(d, h) == 60, "(a town rests at sixty)")
	GameWorks.start(d, str(h["id"]), "well")
	_years(d, 1)
	ok(int(h["order"]) == 65, "a well raises the order by five")
	_years(d, 6)
	ok(int(h["order"]) == 65, "and keeps it there")
	h["order"] = 40
	ok(GameKingdom.order_after(d, h) == 42, "without making it rise faster")
	# a lean year
	var orders := {}
	for has in [false, true]:
		var e := _house()
		var t := _town(e)
		if has:
			_have(t, ["granary"])
		t["homes"] = 1
		t["chest"] = 0
		t["order"] = 60
		var told := _years(e, 1)
		ok(told.any(func(m): return str(m).contains(str(t["name"]))), "(a year the chest cannot pay)")
		orders[has] = int(t["order"])
	ok(orders[true] - orders[false] == int(GameKingdom.data()["dues"]["short_order"]), "a granary keeps a lean year from costing order: %s" % str(orders))
	for has in [false, true]:
		var e := _house()
		var t := _grown(e, 5)
		t["order"] = 21
		t["tax"] = "high"
		if has:
			_have(t, ["granary"])
		_years(e, 1)
		ok(int(t["homes"]) == (5 if has else 4), "an unhappy year %s a home" % ["empties", "does not empty"][int(has)])


func test_wayhouse() -> void:
	var d := _house()
	var h := _grown(d, 3)
	var was := GameSettle.chance(h)
	_have(h, ["wayhouse"])
	ok(GameSettle.chance(h) == was + 10 and GameSettle.chance_parts(h).any(func(p): return p[0] == "way") and GameSettle.data()["text"].has("why_way"), "a way-house adds ten in a hundred (%d to %d)" % [was, GameSettle.chance(h)])
	h["tax"] = "high"
	h["order"] = int(GameSettle.data()["settlers"]["order_low"]) - 1
	ok(GameSettle.chance(h) == 0, "but nobody comes to a restless place with a high tax for it: %s" % str(GameSettle.chance_parts(h)))


func test_street() -> void:
	var d := _house()
	var h := _town(d)
	var was := int(h["homes"])
	ok(GameWorks.works_for(h).map(func(w): return str(w["id"])) == ["well", "granary", "street"], "a chartered town has its walls already")
	var bodies := GameTown.buildings("ironford").size()
	ok(bool(GameWorks.start(d, "ironford", "street")["ok"]), "a street is begun")
	_years(d, 2)
	ok(int(h["homes"]) == was + maxi(1, was / 4) and float(h["homes"]) <= float(was) * 1.25 + 0.001 or was < 4, "it adds a quarter more homes at most (%d to %d)" % [was, int(h["homes"])])
	ok(GameTown.buildings("ironford").size() == bodies and not bool(GameWorks.start(d, "ironford", "street")["ok"]), "counted and not drawn, and once")
	ok(GameWorks.walls(h) == 0, "and its own walls are counted where they were")


## Nothing that was paid ever comes back: a work stopped, a place given up.
func test_stop() -> void:
	var d := _house()
	var h := _grown(d, 6)
	var id := str(h["id"])
	h["chest"] = 2000
	for w in ["palisade", "well"]:
		GameWorks.start(d, id, w)
		var had := _stores(d)
		var chest := int(h["chest"])
		ok(bool(GameWorks.stop(d, id)["ok"]) and _stores(d) == had and int(h["chest"]) == chest and not GameWorks.has(h, w), "the %s stopped returns nothing" % w)
		_years(d, 1)
		ok(not GameWorks.has(h, w) and not bool(GameWorks.stop(d, id)["ok"]), "and is not finished")
	GameWorks.grant_market(d, id)
	GameWorks.build_shop(d, id, "store")
	GameWorks.start(d, id, "granary")
	var refund := GameKingdom.refund(h)
	var gold := d.heir.gold
	var had := _stores(d)
	ok(refund == int(floor(float(h["paid"]) * 0.4)) and bool(GameKingdom.give_up(d, id)["ok"]) and d.heir.gold == gold + refund and _stores(d).slice(1) == had.slice(1), "a place given up returns its share of the hall's price and nothing of the market, the shop or the works")
	GameSettle.sync(d)
	ok(GameTown.own_count() == 0 and GameWalls.far_walled().is_empty(), "and nothing of it stands")


## A palisade has the ground paced out once more: up to six more lots, on ground of their own, with the old ones untouched.
func test_more_ground() -> void:
	var most := 0
	for s in 6:
		var d := _house(100000, 300 + s)
		var h := _grown(d, 5, 9)
		if h.is_empty():
			continue
		var before := JSON.stringify(h["site"]["lots"])
		var n := (h["site"]["lots"] as Array).size()
		var asked := GameSettle.surveys
		GameWorks.start(d, str(h["id"]), "palisade")
		var lots: Array = h["site"]["lots"]
		most = maxi(most, lots.size() - n)
		ok(GameSettle.surveys == asked + 1 and int(GameWorks.of(h)["more"]) == n, "the ground is looked at once more")
		ok(JSON.stringify(lots.slice(0, n)) == before and lots.size() - n <= 6, "what was laid out stays, and at most six are added (%d)" % (lots.size() - n))
		var bad: Array = []
		var green := Vector2i(int(h["site"]["green"][0]), int(h["site"]["green"][1]))
		for i in range(n, lots.size()):
			var r := Rect2i(int(lots[i][0]), int(lots[i][1]), int(lots[i][2]), int(lots[i][3]))
			for j in i:
				if r.grow(1).intersects(Rect2i(int(lots[j][0]), int(lots[j][1]), int(lots[j][2]), int(lots[j][3]))) or GameSettle.lane_of(lots[j]).any(func(t): return r.has_point(t)):
					bad.append("lot %d stands on lot %d or its lane" % [i, j])
			if GameSettle.lane_of(lots[i]).back() != green or GameSettle.lane_of(lots[i]).any(func(t): return lots.any(func(l): return Rect2i(int(l[0]), int(l[1]), int(l[2]), int(l[3])).has_point(t))):
				bad.append("lot %d has no lane" % i)
			for x in range(r.position.x, r.end.x):
				for z in range(r.position.y, r.end.y):
					var t := GameWorldGen.tile(d, x, z)
					if str(t["body"]) != "" or not (t["node"] as Dictionary).is_empty() or GameRoads.on_road(d, x, z) or GameWildsSites.glyph_at(d, x, z) != "":
						bad.append("lot %d stands on something" % i)
		ok(bad.is_empty(), "each new lot is on ground of its own: %s" % str(bad.slice(0, 3)))
		GameWorks.stop(d, str(h["id"]))
		var size := lots.size()
		GameWorks.start(d, str(h["id"]), "palisade")
		ok((h["site"]["lots"] as Array).size() == size and GameSettle.surveys == asked + 1, "and never again")
	ok(most >= 4, "a palisade takes in more ground (%d lots at most)" % most)


# ---------------------------------------------------------------- the ring

## The tiles reached on foot from `from` inside `box`, by the walker's own rules, with everything that stands in the way.
func _reached(d: GameDynasty, from: Vector2i, box: Rect2i) -> Dictionary:
	var ground := GamePath.world_ground(d, {}, GameWorldGen.MINE_SITE, false)
	var mover: Dictionary = GamePath.data()["movers"]["walker"]
	var seen := {from: true}
	var todo: Array = [from]
	while not todo.is_empty():
		var t: Vector2i = todo.pop_back()
		for o in SIDES:
			var q: Vector2i = t + o
			if seen.has(q) or not box.has_point(q) or not GamePath.passable(ground, Vector3i(q.x, GamePath.SURFACE, q.y), mover):
				continue
			if absi(GameWorldGen.height_at(d.seed_value, q.x, q.y) - GameWorldGen.height_at(d.seed_value, t.x, t.y)) > int(mover["max_climb"]):
				continue
			seen[q] = true
			todo.append(q)
	return seen


## Settlements of many worlds, walled: what could be reached can be reached still, and no piece stands on anything.
func test_ring() -> void:
	var seen := 0
	var gates := 0
	var pieces := 0
	var bad: Array = []
	for s in SEEDS:
		var d := _house(100000, 300 + s)
		var h := _grown(d, 6, 8)
		if h.is_empty():
			continue
		seen += 1
		var id := str(h["id"])
		var where := "%d %s" % [300 + s, id]
		GameWorks.start(d, id, "palisade")
		for l in h["site"]["lots"]:   # (every lot built on: the most that can be shut in)
			if str(l[4]) == "":
				l[4] = "house"
				l[5] = _y(d)
		GameWorks._write(h, {"doing": {}})
		GameSettle.sync(d)
		var green := Vector2i(int(h["site"]["green"][0]), int(h["site"]["green"][1]))
		var box := Rect2i(int(h["x"]) - 30, int(h["z"]) - 30, 61, 61)
		var trees := JSON.stringify(_nodes(d, box))
		var before := _reached(d, green, box)
		_have(h, ["palisade"])
		GameSettle.sync(d)
		var ring := GameWalls.pieces_in(box).filter(func(p): return str(p["p"]) == id)
		pieces += ring.size()
		gates += GameWalls.gates(id).size()
		if ring.is_empty():
			bad.append(where + ": no ring")
			continue
		var after := _reached(d, green, box)
		var on := {}
		for p in ring:
			var t := Vector2i(int(p["x"]), int(p["z"]))
			on[t] = str(p["k"])
			var g := GameWorldGen.tile(d, t.x, t.y)
			if str(g["body"]) != "" or not (g["node"] as Dictionary).is_empty():
				bad.append("%s: a piece stands in water or on a tree at %s" % [where, t])
			if GameTown.blocks(t.x, t.y) or GameWildsSites.glyph_at(d, t.x, t.y) != "" or not GameRoads.post_at(d, t.x, t.y).is_empty() or GameGates.blocks(d, t.x, t.y) or GameWorldGen.in_anchor_ground(t.x, t.y):
				bad.append("%s: a piece stands on something at %s" % [where, t])
			if str(p["k"]) != "gate" and GameRoads.on_road(d, t.x, t.y):
				bad.append("%s: a piece shuts a road at %s" % [where, t])
		for t in before:
			if not after.has(t) and str(on.get(t, "")) not in GameWalls.SOLID:
				bad.append("%s: %s was shut in" % [where, t])
				break
		for l in h["site"]["lots"]:
			for t in GameSettle.lane_of(l):
				if on.has(t) or not after.has(t):
					bad.append("%s: a door or lane is shut at %s" % [where, t])
			if not GameWalls.inside(id, GameSettle.door_of(l)):
				bad.append("%s: a door is outside" % where)
		for b in GameTown.buildings(id):
			for trip in b["trips"]:
				if (trip as Dictionary).get("path", []).any(func(q): return GameWalls.blocks(floori(q.x), floori(q.y))):
					bad.append("%s: somebody's way is shut" % where)
		for lm in GameWildsSites.within(d, float(h["x"]), float(h["z"]), 34.0):
			var at := Vector2i(int(lm["x"]), int(lm["z"]))
			if SIDES.any(func(o): return before.has(at + o)) and not SIDES.any(func(o): return after.has(at + o)):
				bad.append("%s: the landmark %s is shut off" % [where, lm["id"]])
		for g in GameWalls.gates(id):
			var way: Dictionary = GamePath.find(GamePath.world_ground(d, {}, GameWorldGen.MINE_SITE, false), Vector3i(green.x, GamePath.SURFACE, green.y), Vector3i(g["outer"].x, GamePath.SURFACE, g["outer"].y))
			if not bool(way["found"]) or not after.has(g["inner"]) or not (g["tiles"] as Array).all(func(t): return after.has(t)):
				bad.append("%s: no way out by %s" % [where, g["id"]])
		if JSON.stringify(_nodes(d, box)) != trees:
			bad.append(where + ": the land changed")
	ok(bad.is_empty(), "no ring shuts anything in or stands on anything: %s" % str(bad.slice(0, 5)))
	ok(seen >= SEEDS / 2 and float(gates) >= 1.5 * float(seen), "(%d settlements, %d pieces, %d gates)" % [seen, pieces, gates])


func _nodes(d: GameDynasty, box: Rect2i) -> Array:
	var out: Array = []
	for z in range(box.position.y, box.end.y):
		for x in range(box.position.x, box.end.x):
			var t := GameWorldGen.tile(d, x, z)
			out.append([str((t["node"] as Dictionary).get("kind", "")), int(t["height"])])
	return out


## Whoever stood where the wall goes up steps inside it; by night the gates stand open; and what was worked out once is kept.
func test_ring_walked() -> void:
	var d := _house()
	var h := _grown(d, 6)
	var id := str(h["id"])
	var sb := GameSandbox.start(d)
	_have(h, ["palisade"])
	var plan := GameTownRing.plan(d, h, "pale")
	var mid := Vector2i(int(h["x"]), int(h["z"]))
	var moved := 0
	for t in plan["wall"]:
		if str(plan["wall"][t]["k"]) not in GameWalls.SOLID:
			continue
		GameSettle.sync(d)
		var to := GameSettle.clear_of(mid + t)
		moved += 1
		ok(to != mid + t and GameWalls.inside(id, to) and not GameWalls.blocks(to.x, to.y) and not GameTown.blocks(to.x, to.y), "from under the wall at %s to %s" % [mid + t, to])
		if moved > 40:
			break
	var solid: Array = plan["safe"].keys()
	GameWorks._write(h, {"list": []})
	GameSettle.sync(d)
	sb.heir = solid[5]
	sb.creatures = [{"x": float(solid[9].x) + 0.5, "z": float(solid[9].y) + 0.5, "id": "wolf"}]
	sb.camp = {"x": solid[12].x, "z": solid[12].y}
	_have(h, ["palisade"])
	GameSettle.sync_world(sb)
	ok(not GameWalls.blocks(sb.heir.x, sb.heir.y) and GameWalls.inside(id, sb.heir) and not GameWalls.blocks(floori(float(sb.creatures[0]["x"])), floori(float(sb.creatures[0]["z"]))) and sb.camp.is_empty(), "the heir and the creatures step inside, a camp is struck")
	d.world_seconds = float(GameDay.setting("day_seconds")) * fposmod(0.0 - float(GameDay.setting("start_phase")), 1.0)
	ok(GameWalls.shut_now(d), "(it is night)")
	var walker: Dictionary = GamePath.data()["movers"]["walker"]
	for g in GameWalls.gates(id):
		var c: Vector2i = g["centre"]
		ok(GamePath.passable(GamePath.world_ground(d), Vector3i(c.x, -1, c.y), walker) and not GameWalls.stops_reach(c.x, c.y, true) and GameMount.fly_ok(d, c.x, c.y), "a settlement's gate stands open by night")
	var home: Dictionary = GameWalls.gates("hearthmere")[0]
	ok(not GamePath.passable(GamePath.world_ground(d), Vector3i(home["centre"].x, -1, home["centre"].y), walker), "and a town's is shut as ever")
	ok(sb.town_id() == id and GameSandbox.in_town(sb.heir.x, sb.heir.y), "inside it one is in the town")
	var n := GameTownRing.plans
	GameSettle.changed()
	GameSettle.sync(d)
	h["site"]["lots"][8][4] = "house"
	h["site"]["lots"][8][5] = _y(d)
	GameSettle.changed()
	GameSettle.sync(d)
	ok(GameTownRing.plans == n, "a home built inside it does not have the ring worked out again")
	GameWalls.clear_far()
	ok(not GameWalls.gates(id).is_empty(), "and letting the far world go leaves it standing")
	var other := _house(100, 7)
	ok(GameWalls.gates(id).is_empty() and GameWalls.far_walled().is_empty(), "but another house's world has none of it")
	GameSettle.sync(other)


## The watch stands at the ring's gates, nobody else does, and a host is met before one of them.
func test_ring_watch() -> void:
	var d := _house()
	var h := _grown(d, 7)
	var id := str(h["id"])
	_have(h, ["palisade"])
	GameWatch._write(h, {"n": 6, "grade": 1})
	GameSettle.sync(d)
	var gates := GameWalls.gates(id)
	ok(gates.size() == 2 and gates.all(func(g): return GameVillagers.guards(g).is_empty()), "two gates, kept by no one but the watch")
	var spots := GameTownGuard.spots(h, d)
	ok(not (spots["posts"] as Array).is_empty(), "the watch has posts")
	for p in spots["posts"]:
		ok(GameWalls.inside(id, p["at"]) and not GameWalls.blocks(p["at"].x, p["at"].y) and gates.any(func(g): return Vector2((g["centre"] as Vector2i) - (p["at"] as Vector2i)).length() < 5.0), "a post is by a gate, inside")
	ok(GameTownGuard.posted(d, h).size() >= 4, "and stands there")
	var y := _y(d)
	GameWatch._put_threat(d, id, "bandits", "", 60, y, y, y)
	d.pending_event = {"id": str(GameWatch.data()["event"])}
	var sb := GameSandbox.start(d)
	sb.creatures.clear()
	sb.rest_until = INF
	sb.heir = gates[0]["inner"]
	for i in 500:
		sb.rest_until = INF
		sb.step(1)
		if GameTownGuard.ready(sb):
			break
	ok(GameTownGuard.ready(sb) and int(sb.standoff.get("met", 0)) > 0, "a host is met at the gate (%s)" % str(sb.standoff.get("phase", "")))
	ok(sb.standoff.get("home", Vector2i.ZERO) != Vector2i.ZERO and (sb.standoff.get("foes", []) as Array).all(func(f): return not GameWalls.blocks(f["at"].x, f["at"].y)), "and nobody of it stands in the wall")


## A pact with Brinehaven, as test_game_league makes one.
func _pact(d: GameDynasty, kind: String, more: Dictionary = {}) -> Dictionary:
	var p := GameLeague._open(d, "brinehaven")
	p.merge({"kind": kind, "bond": 80, "since": 0, "seen": _y(d)}, true)
	p.merge(more, true)
	return p


## The market and the walls with the league beside them: trade takes its share of the market's gold too and no more than its cap, an ally's
## riders stand at the ring's gates with the watch, and an envoy waits inside it.
func test_allies() -> void:
	var d := _house()
	var h := _grown(d, 7)
	var id := str(h["id"])
	var share := float(GameLeague.data()["trade"]["share"])
	var top := GameKingdom._gold(d, float(GameLeague.data()["trade"]["top"]))
	var caps := {}
	for homes in [2, 7, 30]:
		h["homes"] = homes
		for held in [false, true]:
			d.kingdom.erase("pacts")
			GameWorks._write(h, {"market": 1 if held else -1})
			var own := GameKingdom.dues(d, h)
			ok(own == GameKingdom.own_dues(d, h) and (not held or GameWorks.market_gold(d, h) > 0), "with no pact the dues are the town's own")
			_pact(d, "trade")
			var trade := GameKingdom.dues(d, h) - own
			ok(trade == mini(int(round(float(own) * share)), top) and trade <= top, "%d homes, %s market: trade adds its share of %d, %d at most (%d)" % [homes, "a" if held else "no", own, top, trade])
			caps[trade == top] = true
	ok(caps.has(true) and caps.has(false), "(both under the cap and at it)")
	h["homes"] = 7
	GameSettle.changed()
	_have(h, ["palisade"])
	GameWatch._write(h, {"n": 2, "grade": 0})
	_pact(d, "ally", {"rides": id})
	GameSettle.sync(d)
	var bare := GameWatch.strength(h)
	ok(float(GameWatch.stood(d, h)["share"]) >= bare and float(GameWatch.stood(d, h)["share"]) <= 1.0 and GameWatch.strength(h) == bare, "riders beside a palisade help (%s to %s)" % [bare, GameWatch.stood(d, h)["share"]])
	var at := GameTownGuard.posted(d, h)
	var guests := at.filter(func(w): return str(w["id"]).begins_with("rider"))
	ok(guests.size() == int(GameLeague.data()["ally"]["figures"]) and at.size() == 2 + guests.size(), "the riders stand with the watch (%d of %d)" % [guests.size(), at.size()])
	GameLeague._put_request(d, "brinehaven", str(GameLeague.data()["requests"].keys()[0]), 30, _y(d), _y(d))
	GameLeague._come(d, GameLeague.pact(d, "brinehaven"), [])
	var envoy := GameTownGuard.envoy(d, h)
	ok(GameLeague.waiting(d) == "brinehaven" and envoy.size() == 1, "and their envoy waits for an answer")
	for spot in GameTownGuard.spots(h, d)["wait"]:
		ok(GameWalls.inside(id, spot) and not GameWalls.blocks(spot.x, spot.y) and not GameTown.blocks(spot.x, spot.y), "where an envoy waits is inside the ring: %s" % spot)
	ok(not (GameTownGuard.spots(h, d)["wait"] as Array).is_empty(), "(and there is such a place)")
	for w in at + envoy:
		var t := Vector2i(floori(float(w["x"])), floori(float(w["z"])))
		ok(GameWalls.inside(id, t) and not GameWalls.blocks(t.x, t.y), "%s stands inside, and in no wall" % w["id"])


## What the Watch makes of it: a chartered town and an open settlement as before, a palisade less than a wall, and a wall no more than a town's.
func test_defence() -> void:
	var r: Dictionary = GameWatch.data()["defence"]
	for n in [0, 3, 12]:
		for homes in [6, 12, 24]:
			var town := {"id": "ironford", "kind": "town", "homes": homes, "watch": GameWatch.BLANK.duplicate()}
			var open := {"id": "ruin:1:1", "kind": "settled", "homes": homes, "site": {}, "watch": GameWatch.BLANK.duplicate()}
			for h in [town, open]:
				h["watch"]["n"] = n
				var walled := str(h["kind"]) == "town"
				var was := GameDefence.strength({"guards": minf(1.0, float(n) * float(GameWatch.grade(0)["counts"]) / GameWatch._full(h)) * float(r["guards_max"]), "defenders": [float(homes) / float(r["folk_homes"])],
					"captain": 0.0, "walls": float(r["town_walls"]) if walled else 0.0, "gates": float(r["town_gates"]) if walled else 0.0}, r)
				ok(JSON.stringify(GameWatch.defence_of(h)) == JSON.stringify(was), "a %s of %d homes with a watch of %d is as strong as it was" % [h["kind"], homes, n])
			var shares: Array = [GameWatch.strength(open)]
			var lines: Array = []
			for w in [["palisade"], ["palisade", "wall"]]:
				open["works"] = {"market": -1, "list": w, "doing": {}, "more": 0}
				shares.append(GameWatch.strength(open))
				lines.append(GameWatch.defence_of(open)["lines"])
				var through := 1.0   # (each part stops its share of what the others let by: GameDefence)
				for l in lines.back():
					through *= 1.0 - float(lines.back()[l])
				ok(is_equal_approx(1.0 - through, float(GameWatch.defence_of(open)["share"])), "the parts the panel lists make up the whole (%s)" % (1.0 - through))
			ok(shares[0] < shares[1] and shares[1] < shares[2], "a palisade is stronger than none and weaker than a wall: %s" % str(shares))
			ok(shares[2] <= GameWatch.strength(town) + 0.0001, "and a wall is worth no more than a chartered town's (%s, %s)" % [shares[2], GameWatch.strength(town)])
			ok(float(lines[0]["walls"]) < float(lines[1]["walls"]) and float(lines[1]["walls"]) <= float(GameWatch.defence_of(town)["lines"]["walls"]) and float(lines[1]["gates"]) <= float(GameWatch.defence_of(town)["lines"]["gates"]), "line by line")


# ---------------------------------------------------------------- the money

## Every cut the game has, together: the owner's, the town grown, an office, a god's favour, a charming heir, the factions' love, a golden age.
func _cheap(d: GameDynasty, town: String) -> void:
	d.saga["towns"] = {town: 100000.0}
	d.saga["office"] = {"id": "guildmaster", "town": town, "until": 99, "tax": "low", "gen": 1}
	d.saga["god"] = {"id": "vesk", "favor": 100}
	d.heir.traits = d.heir.traits.duplicate()
	for t in GameData.traits:
		if GameData.trait_def(str(t)).get("effects", []).any(func(e): return e["stat"] == "persuasion" and float(e["value"]) > 0.0):
			d.heir.traits.append(str(t))
	for f in GameFactions.data()["towns"].values():
		for i in 5:
			GameSaga._deed(d, str(f), 40.0, "test")
	d.saga["estate"] = {"market": {"idx": {town: 0.6}, "goods": 0}}
	d.world_event = {"id": "golden_age", "until": 9999}


## In every shop of every kind of town the house can hold, and at the stalls of its market day: never below what the best shop anywhere pays.
func test_prices() -> void:
	var held := 0
	var sellers := GameSubclass.defs().filter(func(c): return ["sell_mult", "buy_mult"].any(func(k): return (c.get("perks", {}) as Dictionary).has(k)))
	ok(not sellers.is_empty(), "(a calling that sells dearer)")
	for calling in [""] + sellers.map(func(c): return str(c["id"])):
		var d := _house()
		var h := _grown(d, 6)
		var id := str(h["id"])
		_town(d)
		_cheap(d, "ironford")
		if calling != "":
			d.heir.subclass = calling
		for place in ["ironford", id]:
			d.world.location = "ironford"
			d.far_at = id if place == id else ""
			if place == id and calling != "":
				continue
			var under: Array = []
			var lm := {"id": "market:%s:0" % place, "kind": "merchant", "place": place, "area": "greenvale", "biome": "plains"}
			for i in GameData.items:
				var item := str(i)
				if float(GameItems.item_def(item).get("price", 0)) <= 0.0:
					continue
				var best := _best_anywhere(d, item)
				if GameItems.price(d, item) < best:
					under.append(item)
				if GameItems.price(d, item) == best:
					held += 1
				for s in GameShops.data()["shops"]:
					if GameShops.price(d, str(s["id"]), {"kind": "item", "id": item}) < best:
						under.append("%s at %s" % [item, s["id"]])
				if GameWildsTrade._asked(d, lm, item, GameWildsTrade.price_of(d, item)) < maxi(best, GameWildsTrade.sell_price(d, lm, item)):
					under.append("%s at the stall" % item)
			for m in GameMaterials.ids():
				if GameShops.price(d, "mason", {"kind": "material", "id": m, "n": 5}) < GameShops.best_material_price(d, m) * 5:
					under.append(m)
			ok(under.is_empty(), "%s (%s): nothing is bought for less than it sells for: %s" % [place, calling, str(under.slice(0, 4))])
	ok(held > 0, "(%d prices were held at the floor)" % held)


## What the best shop of any town of the home map pays for an item, asked in each of them.
func _best_anywhere(d: GameDynasty, item: String) -> int:
	var was := d.world.location
	var best := GameItems.sell_price(d, item)
	for t in GameTown.towns():
		d.world.location = str(t)
		for s in GameShops.data()["shops"]:
			if GameShops.buys(str(s["id"]), item) and d.world.has_service(str(s["id"])):
				best = maxi(best, GameShops.sell_price(d, str(s["id"]), item))
	d.world.location = was
	return best


## Bought in one town of the house's and sold in the next: no gold in it, by the trader's own doing.
func test_no_profit() -> void:
	var d := _house(1000000)
	d.world_seconds = fposmod(0.45 - float(GameDay.setting("start_phase")), 1.0) * float(GameDay.setting("day_seconds"))
	for t in ["ironford", "hearthmere", "brinehaven"]:
		if t not in GameKingdom.data()["not_for_sale"]:
			_town(d, t)
	var towns: Array = GameKingdom.holdings(d).map(func(h): return str(h["id"]))
	_cheap(d, towns[0])
	var deals := 0
	var gain := 0
	for a in towns:
		for b in towns:
			if a == b:
				continue
			d.world.location = a
			for s in GameShops.here(d):
				for e in GameShops.stock(d, str(s)):
					if str(e["kind"]) != "item":
						continue
					d.world.location = a
					var gold := d.heir.gold
					d.heir.inventory = []
					GameShops.buy(d, str(s), str(e["key"]))
					if str(e["id"]) not in d.heir.inventory:
						continue
					d.world.location = b
					for t in GameShops.here(d):
						if GameShops.buys(str(t), str(e["id"])) and str(e["id"]) in d.heir.inventory:
							GameShops.sell(d, str(t), str(e["id"]))
					deals += 1
					gain = maxi(gain, d.heir.gold - gold)
					d.heir.gold = 1000000
	ok(deals > 100 and gain <= 0, "nothing bought in one and sold in the next makes gold (%d deals, best %d)" % [deals, gain])


## Eight towns grown as far as they go, everything set for the purse, bring it less than a full estate does.
func test_purse() -> void:
	var d := _house()
	for i in 8:
		var id := "far:%d:9:town:0" % (i + 5)
		GameKingdom._put(d, "holdings", GameKingdom.holdings(d) + [{"id": id, "kind": "town", "name": "Town %d" % i, "x": 99999, "z": 99999, "arch": "kingshold", "since": 1, "paid": 6000,
			"homes": 30, "order": 65, "low": 0, "tax": "fair", "share": 50, "chest": 0, "feast": -1}])
	d.kingdom_gen = GameKingdom.CURRENT
	for h in GameKingdom.holdings(d):
		GameWorks._write(h, {"market": 1, "list": ["well", "granary", "street"]})
	_pact(d, "trade")
	d.house["hall"] = 5
	var gold := d.heir.gold
	d.world.year += 1.0
	GameKingdom.on_years(d, 1.0, [])
	var kingdom := d.heir.gold - gold
	var e := _house()
	var list: Array = []
	for t in GameTown.towns():
		for k in GameEstate.data()["businesses"]["kinds"]:
			for i in 3:
				list.append({"kind": k, "town": t, "level": int(GameEstate.data()["businesses"]["max_level"]), "manager": true, "reinvest": 0.0, "since": 1, "chest": 0})
	e.saga["estate"] = {"businesses": list}
	var estate := 0
	for b in GameEstate.businesses(e):
		estate += GameEstate.business_income(e, b) - int(GameEstate.data()["businesses"]["manager_wage"])
	ok(kingdom > 0 and kingdom < estate, "eight grown towns bring the purse %d a year, a full estate %d" % [kingdom, estate])


func test_estate() -> void:
	var d := _house()
	d.saga["estate"] = {"businesses": [{"kind": "smithy", "town": "ironford", "level": 5, "manager": true, "reinvest": 0.0, "chest": 0}, {"kind": "smithy", "town": "ironford", "level": 4, "manager": true, "reinvest": 0.0, "chest": 0}, {"kind": "inn", "town": "hearthmere", "level": 5, "manager": true, "reinvest": 0.0, "chest": 0}]}
	var was := GameEstate.businesses(d).map(func(b): return GameEstate.business_income(d, b))
	var h := _town(d)
	var now := GameEstate.businesses(d).map(func(b): return GameEstate.business_income(d, b))
	ok(absi(int(now[0]) - int(round(float(was[0]) * 1.1))) <= 1 and absi(int(now[1]) - int(round(float(was[1]) * 1.1))) <= 1 and now[2] == was[2], "a business in a town the house holds earns a tenth more, after its place's share (%s, %s)" % [was, now])
	GameWatch._write(h, {"lost": 1, "taken": 1, "foe": "bandits"})
	ok(GameEstate.businesses(d).map(func(b): return GameEstate.business_income(d, b)) == was, "but not while another holds it")
	ok(GameEstate.worth(d) == GameEstate.worth(d) and not JSON.stringify(GameEstate.data()).contains("kingdom"), "(and a town is nothing to pledge)")
	var worth := GameEstate.worth(d)
	h["chest"] = 100000
	GameWorks._write(h, {"market": 1, "list": ["well", "granary", "street"]})
	ok(GameEstate.worth(d) == worth, "what a town has and has built is not the house's worth")


## A town held against the house has closed shops and nothing to order; what was built stands, and is the house's again with the town.
func test_held() -> void:
	var d := _house()
	var h := _town(d)
	GameWorks._write(h, {"market": 1, "list": ["well"], "doing": {"id": "granary", "year": _y(d) + 1}})
	d.world.location = "ironford"
	ok(not GameItems.shops_here(d).is_empty() and GameWorks.closed_line(d) == "", "(its shops are open)")
	var one := JSON.stringify(GameWorks.of(h))
	GameWatch._put_threat(d, "ironford", "bandits", "", 60, _y(d), _y(d), _y(d))
	GameWatch._lost(d, h, _y(d))
	GameWatch._write(h, {"taken": _y(d), "foe": "bandits"})
	ok(JSON.stringify(GameWorks.of(h)) == one, "a defence lost leaves the works standing")
	ok(GameItems.shops_here(d).is_empty() and GameShops.open_here(d).is_empty() and GameShops.shut_line(d, "bakery").contains(str(h["name"])), "its shops are shut: %s" % GameShops.shut_line(d, "bakery"))
	var gold := d.heir.gold
	GameShops.buy(d, "bakery", "bread")
	GameItems.buy(d, "iron_sword")
	ok(d.heir.gold == gold, "and nothing is sold")
	ok(GameKingdom.dues(d, h) == 0 and not bool(GameWorks.grant_market(d, "ironford")["ok"]) and not bool(GameWorks.start(d, "ironford", "street")["ok"]) and not bool(GameWorks.stop(d, "ironford")["ok"]), "it pays nothing and hears nobody")
	d.world.location = "hearthmere"
	ok(GameWorks.closed_line(d) == "" and not GameItems.shops_here(d).is_empty(), "another town's are open")
	GameWatch._write(h, {"taken": -1, "foe": ""})
	_years(d, 1)
	ok(GameWorks.has(h, "granary"), "freed, the work goes on")
	var s := _grown(d, 6)
	_have(s, ["palisade"])
	GameSettle.sync(d)
	GameWatch._write(s, {"lost": _y(d), "taken": _y(d), "foe": "bandits"})
	GameSettle.sync(d)
	ok(not GameWalls.gates(str(s["id"])).is_empty() and GameWorks.market_places(d).is_empty(), "a settlement's palisade stands while it is held")


# ---------------------------------------------------------------- saving

func test_save() -> void:
	var d := _house()
	var h := _grown(d, 6)
	var id := str(h["id"])
	GameWorks.grant_market(d, id)
	GameWorks.build_shop(d, id, "store")
	GameWorks.start(d, id, "palisade")
	_years(d, 1)
	GameWorks.start(d, id, "well")
	GameWatch._write(h, {"n": 4, "grade": 0})
	GameSettle.sync(d)
	var ring := GameWalls.tiles(id).size()
	ok(ring > 0 and h["works"].keys() == ["market", "list", "doing", "more"], "(a palisade stands)")
	var one := JSON.stringify(d.to_dict())
	var g := GameDynasty.from_dict(JSON.parse_string(one))
	ok(JSON.stringify(g.to_dict()) == one, "the works save and load byte for byte")
	GameSettle.sync(g)
	ok(GameWalls.tiles(id).size() == ring and GameSpaces.of_service(id, "store") != "", "and stand again")
	var plain := _house()
	_grown(plain, 3)
	ok(not GameKingdom.holdings(plain)[0].has("works"), "a place with none keeps no word of them")


func test_damaged() -> void:
	var d := _house()
	var h := _grown(d, 6)
	GameWorks.grant_market(d, str(h["id"]))
	GameWorks.start(d, str(h["id"]), "palisade")
	h["site"]["lots"][8][4] = "store"
	h["site"]["lots"][8][5] = 1
	var good := JSON.stringify(h)
	var n := (h["site"]["lots"] as Array).size()
	var mends := {
		"works of text": [func(e): e["works"] = "x", func(x): return not x.has("works")],
		"works of nothing": [func(e): e["works"] = {"market": NAN, "list": 4, "doing": [], "more": "a"}, func(x): return not x.has("works")],
		"unknown works": [func(e): e["works"]["list"] = ["moat", "well", 3, "well"], func(x): return x["works"]["list"] == ["well"]],
		"a wall with no palisade": [func(e): e["works"]["list"] = ["wall"], func(x): return x["works"]["list"] == []],
		"a chartered town's work": [func(e): e["works"]["list"] = ["street"], func(x): return x["works"]["list"] == []],
		"a work done and doing": [func(e): e["works"]["list"] = ["palisade"], func(x): return x["works"]["doing"] == {} and x["works"]["list"] == ["palisade"]],
		"a work of no year": [func(e): e["works"]["doing"] = {"id": "well"}, func(x): return x["works"]["doing"] == {}],
		"a wall under way with no palisade": [func(e): e["works"]["doing"] = {"id": "wall", "year": 4}, func(x): return x["works"]["doing"] == {}],
		"broken numbers": [func(e): e["works"]["market"] = 3.7; e["works"]["more"] = 900, func(x): return typeof(x["works"]["market"]) == TYPE_INT and int(x["works"]["more"]) == n],
		"two stores": [func(e): e["site"]["lots"][9][4] = "store", func(x): return x["site"]["lots"].filter(func(l): return l[4] == "store").size() == 1],
		"a shop that is none": [func(e): e["site"]["lots"][8][4] = "black_market", func(x): return x["site"]["lots"].all(func(l): return l[4] != "black_market")],
		"the ask by its own name": [func(e): e["site"]["lots"][8][4] = "land", func(x): return x["site"]["lots"].all(func(l): return l[4] != "land")],
	}
	for c in mends:
		var e: Dictionary = JSON.parse_string(good)
		mends[c][0].call(e)
		var s: Dictionary = JSON.parse_string(JSON.stringify(d.to_dict()))
		s["kingdom"]["holdings"] = [e]
		var g := GameDynasty.from_dict(s)
		ok(GameKingdom.holdings(g).size() == 1 and mends[c][1].call(GameKingdom.holdings(g)[0]), "%s is mended: %s" % [c, str(GameKingdom.holdings(g)[0].get("works", {}))])
		GameSettle.sync(g)
		ok(JSON.stringify(GameDynasty.from_dict(JSON.parse_string(JSON.stringify(g.to_dict()))).to_dict()) == JSON.stringify(g.to_dict()), "%s: and stays mended" % c)


## With no kingdom, and with nothing changed, nothing is worked out.
func test_quiet() -> void:
	var d := _house(500)
	var price := GameItems.price(d, "iron_sword")
	ok(GameTownLife.markets(d) == GameTownLife.towns() and GameWorks.closed_line(d) == "" and GameKingdom.dues_at(d, {"homes": 0, "order": 0, "tax": "fair"}, 8) == 0, "a house with no kingdom has no markets to look for")
	var h := _grown(_house(), 6)
	ok(price > 0 and not h.is_empty(), "(a settlement)")
	var e := _house()
	h = _grown(e, 6)
	_have(h, ["palisade", "well"])
	var sb := GameSandbox.start(e)
	sb.step(1)
	var n := GameTownRing.plans
	var b := GameSettle.builds
	var state := e.rng.state
	for i in 20:
		sb.step(1)
	ok(GameTownRing.plans == n and GameSettle.builds == b, "standing in a walled town asks for nothing again")
	ok(e.rng.state == state, "and draws none of the dynasty's dice")


func test_pictures() -> void:
	for k in ["pale", "pale_tower", "pale_beam"]:
		var a := WallArt.image(k, 0)
		var seen := {}
		for y in a.get_height():
			for x in a.get_width():
				if a.get_pixel(x, y).a > 0.0:
					seen[a.get_pixel(x, y)] = true
		ok(seen.size() >= 4 and a.get_height() == int(round(WallArt.tiles_tall(k) * 16.0)) and World3DView.wall_atlas()["cols"].has(k + ":1"), "%s is painted, and is in the 2.5D walls" % k)
	ok(WorksArt.image().get_pixel(12, 24).a == 1.0 and WorksArt.image().get_pixel(0, 0).a == 0.0, "a well is painted")
	var d := _house()
	var h := _grown(d, 6)
	_have(h, ["well"])
	GameSettle.sync(d)
	var view := Rect2i(int(h["x"]) - 20, int(h["z"]) - 20, 41, 41)
	var w := GameWorks.well(d, h)
	ok(WorksArt.wells_in(d, view) == [w] and WorksArt.props(d, view, Color.WHITE).size() == 1 and not GameWorks.taken(h).has(w), "it stands by the green, off the lots and lanes")
	h["site"]["lots"][8][4] = "house"
	h["site"]["lots"][8][5] = _y(d)
	GameSettle.changed()
	GameSettle.sync(d)
	ok(GameWorks.well(d, h) == w, "and stays there as the town grows")
	ok(WorksArt.wells_in(_house(5, 7), view).is_empty(), "with no kingdom there is none")


# ---------------------------------------------------------------- the panel

func _words(n: Node) -> String:
	var out := ""
	for l in n.find_children("*", "Label", true, false) + n.find_children("*", "Button", true, false):
		out += str(l.text) + "\n"
	return out


func _press(p: Node, node_name: String) -> void:
	var b := p.find_child(node_name, true, false) as Button
	ok(b != null and not b.disabled, "%s can be pressed" % node_name)
	if b == null or b.disabled:
		return
	b.grab_focus()
	b.pressed.emit()
	await process_frame
	await process_frame


func test_panel() -> void:
	root.size = Vector2i(1280, 720)
	var app: Node = GameApp.new()
	root.add_child(app)
	await process_frame
	app.closed_badly = false
	app.new_game("Tess", "warrior", "faetouched", 7)
	await process_frame
	var d: GameDynasty = app.dynasty
	d.pending_event = {}
	d.heir.gold = 5000
	d.heir.age = 30.0
	GameCraft.add_material(d, "oak", 500)
	GameCraft.add_material(d, "stone", 500)
	var h := _grown(d, 6)
	h["chest"] = 420
	var id := str(h["id"])
	var p: Control = KingdomPanel.new()
	p.dynasty = d
	p.place = id
	root.add_child(p)
	await process_frame
	var key: String = p._node(id)
	ok(_words(p).contains("A trader asks to hold a market") and _words(p).contains("A shopkeeper asks for a place"), "the card says who asks")
	await _press(p, "Market_" + key)
	ok(GameWorks.market(h) and _words(p).contains("A market is held in Stonewick"), "the market is granted from it")
	ok(p.get_viewport().gui_get_focus_owner() != null and p.is_ancestor_of(p.get_viewport().gui_get_focus_owner()), "the focus stays in the panel")
	await _press(p, "Shop_" + key)
	ok(_words(p).contains("store (being built)"), "a shop is given a place")
	await _press(p, "Work_palisade_" + key)
	ok(str(GameWorks.of(h)["doing"].get("id", "")) == "palisade" and p.find_child("Work_well_" + key, true, false) == null, "a work is begun, and no other offered")
	await _press(p, "Stop_" + key)
	ok(str(p.get_viewport().gui_get_focus_owner().name) == "AskNo" and _words(p).contains("Nothing that was paid"), "stopping is asked first, with the safe answer in hand")
	await _press(p, "AskNo")
	ok(not (GameWorks.of(h)["doing"] as Dictionary).is_empty(), "and can be thought better of")
	await _press(p, "Stop_" + key)
	await _press(p, "AskYes")
	ok((GameWorks.of(h)["doing"] as Dictionary).is_empty(), "or done")
	var parts: Dictionary = {}
	_have(h, ["palisade"])
	p._build()
	parts = GameWatch.defence_of(h)["lines"]
	for l in ["walls", "gates"]:
		ok(_words(p).contains(GameWatch.text("part_" + l, {"pct": p._pct(float(parts[l]))})), "the watch's line counts its %s" % l)
	GameWatch._write(h, {"lost": _y(d), "taken": _y(d), "foe": "bandits"})
	p._build()
	ok(not _words(p).contains("market") and p.find_child("Work_well_" + key, true, false) == null, "a town held by another has none of it")
	p.queue_free()
	await process_frame
	app.queue_free()
	await process_frame
