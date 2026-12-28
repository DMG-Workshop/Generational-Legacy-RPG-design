## The farms that feed the towns (GameFarmland, data/world/farmland.json): every town of a new world has two on open, level, dry ground clear of
## its wall, the roads and each other, at home and far off, and an older world has none and keeps its land; the harvest and raids move the price
## of food and of nothing else, and never make a profit; working, buying and selling one; what one brings in; raiders met, beaten, fled from
## and told of; the look of the fields by season; what is saved; the panel; and the data checks.
## Run: godot --headless --path . -s res://tests/test_game_farmland.gd
extends SceneTree

const FarmPanel := preload("res://ui/play/farm_panel.gd")
const CROPS := "farm:hearthmere:crops"
const STOCK := "farm:hearthmere:stock"

var fails := 0
var checks := 0


func ok(cond: bool, what: String) -> void:
	checks += 1
	if not cond:
		fails += 1
		print("FAIL: ", what)


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	GameData.load_all()
	test_data()
	test_home()
	test_old_worlds()
	test_far()
	test_ground()
	test_harvest()
	test_prices()
	test_deeds()
	test_income()
	test_raiders()
	test_saved()
	await test_panel()
	print("%d checks, %d failures" % [checks, fails])
	quit(1 if fails > 0 else 0)


func dyn(sd: int = 77, gen: int = GameWorldGen.WORLD_GEN) -> GameDynasty:
	var d := GameDynasty.new_game(sd, "Tess", "warrior", "faetouched", "human")
	d.world_gen = gen
	GameWorldGen.sync(d)
	return d


## The first year from `from` whose harvest of a farm is of a kind, with no raid in it or just before it.
func year_of(d: GameDynasty, id: String, harvest: String, from: int = 0) -> int:
	var q := GameFarmland.parse(id)
	for y in range(from, from + 400):
		if str(GameFarmland.harvest(d, q["town"], q["kind"], y)["id"]) == harvest and not range(y * 4 - 1, y * 4 + 4).any(func(n): return GameFarmland.raid_in(d, id, n)):
			return y
	return -1


## Sets the date to the first season raiders have a farm, once `from` is past.
func to_raid(d: GameDynasty, id: String, from: int = 0) -> int:
	for n in range(from, from + 2000):
		if GameFarmland.raid_in(d, id, n):
			d.world.year = float(n) / 4.0 + 0.05
			return n
	return -1


func test_data() -> void:
	ok(GameFarmland.validate().is_empty(), "the data checks (%s)" % [GameFarmland.validate()])
	var breaks := {"radius": func(x): x["settings"]["radius"] = 2, "near": func(x): x["settings"]["home"]["near"] = 40, "legend": func(x): x["legend"]["f"] = "no_glyph",
		"looks": func(x): x["looks"].erase("winter"), "row": func(x): x["kinds"]["crops"]["layout"][0] = "ff", "letter": func(x): x["kinds"]["stock"]["layout"][1] = "f......Q........f",
		"door": func(x): x["kinds"]["crops"]["layout"][5] = "f.WWW..w.ccccccc.", "animal": func(x): x["kinds"]["stock"]["animals"] = ["wolf"], "gift": func(x): x["kinds"]["crops"]["gift"] = ["nothing"],
		"material": func(x): x["kinds"]["crops"]["foods"]["materials"] = ["nothing"], "harvest": func(x): x["harvest"][0]["price"] = 9, "raid": func(x): x["raid"]["percent"] = 80,
		"count": func(x): x["raid"]["count"] = [3, 2], "foes": func(x): x["raid"]["foes"] = ["nobody"], "own": func(x): x["own"]["sell"] = 1.5, "text": func(x): x["text"].erase("won"), "kind": func(x): x["kinds"].erase("stock")}
	for k in breaks:
		var x: Dictionary = GameFarmland.data().duplicate(true)
		breaks[k].call(x)
		ok(not GameFarmland.problems(x).is_empty(), "a broken %s is found" % k)
	ok(GameFarmland.parse("farm:far:1:-2:town:0:stock") == {"town": "far:1:-2:town:0", "kind": "stock"} and GameFarmland.parse("farm:x").is_empty() and GameFarmland.parse("lm:1:2").is_empty()
		and GameFarmland.parse("farm::crops").is_empty() and GameFarmland.parse("farm:a:mill").is_empty(), "ids are read back, and nothing else is one")


func test_home() -> void:
	for sd in [77, 5, 12, 24, 4001]:
		GameWorldGen.use_world(sd, GameWorldGen.WORLD_GEN)
		var farms := GameWorldGen.zones().filter(func(z): return str(z["type"]) == "farm")
		var towns := GameWorldGen.anchors().filter(func(a): return str(a["type"]) == "town")
		ok(farms.size() == towns.size() * 2, "seed %d: two farms a town (%d)" % [sd, farms.size()])
		var apart := INF
		for a in towns:
			for b in towns:
				if a != b:
					apart = minf(apart, Vector2(float(a["x"]) - float(b["x"]), float(a["z"]) - float(b["z"])).length())
		ok(apart >= 200.0, "seed %d: the towns stand well apart (%.0f)" % [sd, apart])
		var good := true
		for f in farms:
			var at := Vector2(float(f["x"]), float(f["z"]))
			for z in GameWorldGen.zones():
				good = good and (z == f or at.distance_to(Vector2(float(z["x"]), float(z["z"]))) >= float(f["radius"]) + float(z["radius"]) + 8.0)
			for r in GameWorldGen.roads():
				good = good and GameSpatialLines.distance_to(r, at) >= float(f["radius"])
			var town := GameWorldGen.anchor(str(f["place"]))
			good = good and at.distance_to(Vector2(float(town["x"]), float(town["z"]))) < 100.0
		ok(good, "seed %d: each clear of every place, plot and road, and near its own town" % sd)
		ok(GameWorldGen.plots().size() == 1 and str(GameWorldGen.plot("hearthmere")["type"]) == "plot", "seed %d: the family's plot is still the only plot" % sd)


func test_old_worlds() -> void:
	for gen in [0, 1, 2]:
		var d := dyn(77, gen)
		ok(GameWorldGen.zones().size() == 18 and GameFarmland.kinds_of(d, "hearthmere").is_empty() and GameFarmland.near(d, 320.0, 320.0, 900.0).is_empty(), "generation %d has no farms" % gen)
		ok(GameFarmland.price(d, ["crops"], 40, func(): return 0) == 40 and GameFarmland.shop_note(d, ["bread_loaf"], []) == "" and not GameFarmland.raided(d, CROPS), "and its prices are what they were (%d)" % gen)
	# the same seed's older land and the new one, turn about: each is itself every time
	var seen := {}
	for gen in [2, 3, 2, 3, 0, 3, 2]:
		GameWorldGen.use_world(909, gen)
		var now := [GameWorldGen.anchor("ironford")["x"], GameWorldGen.anchor("ironford")["z"]]
		for i in 60:
			now.append(GameWorldGen.height_at(909, 60 + i * 9, 100 + (i * 37) % 430))
			now.append(GameWorldGen.body_at(909, 60 + i * 9, 100 + (i * 37) % 430))
		if seen.has(gen):
			ok(seen[gen] == now, "generation %d of a seed is the same after another was in force" % gen)
		seen[gen] = now
	ok(seen[2] != seen[3], "and the two are not the same land")


func test_far() -> void:
	var d := dyn(77)
	var towns := 0
	var farms := 0
	var good := true
	for bx in [-2, -1]:
		var b := Vector2i(bx, 2)
		var blk := GameFarPlaces.block_data(77, b)
		towns += (blk["places"] as Array).filter(func(p): return str(p["type"]) == "town").size()
		farms += (blk["farms"] as Array).size()
		good = good and (blk["farms"] as Array) == (GameFarPlaces._make(77, b, GameTownPlan.CURRENT, true)["farms"] as Array)
		good = good and (GameFarPlaces._make(77, b, GameTownPlan.CURRENT)["farms"] as Array).is_empty()
	ok(towns >= 4 and farms >= towns and farms <= towns * 2, "far towns have farms too (%d towns, %d farms)" % [towns, farms])
	ok(good, "the same each time, and none for an older world")
	var f: Dictionary = GameFarPlaces.block_data(77, Vector2i(-2, 2))["farms"][0]
	GameFarPlaces.follow(77, int(f["x"]), int(f["z"]))
	var got := GameFarmland.at(d, int(f["x"]), int(f["z"]))
	ok(str(got.get("id", "")) == str(f["id"]) and GameFarmland.kinds_of(d, str(f["place"])).has(str(f["kind"])), "one is stood on once its land is loaded")
	ok(GameFarPlaces.place_at(int(f["x"]), int(f["z"])).get("id", "") != str(f["id"]) and not GameFarPlaces.loaded_places().any(func(p): return str(p["type"]) == "farm"), "and it is no place to visit or chart")
	var level := true
	for dz in range(-6, 7):
		for dx in range(-8, 9):
			var t := GameWorldGen.tile(d, int(f["x"]) + dx, int(f["z"]) + dz)
			level = level and str(t["body"]) == "" and (t["node"] as Dictionary).is_empty()
	ok(level, "dry, with nothing wild growing on it")
	GameFarPlaces.follow(77, 320, 320)
	ok(not GameWorldGen.runtime_places().any(func(p): return str(p["type"]) == "farm"), "gone with its land")


func test_ground() -> void:
	var d := dyn(77)
	for id in [CROPS, STOCK]:
		var f := GameFarmland.get_farm(d, id)
		var h := GameWorldGen.height_at(77, int(f["x"]), int(f["z"]))
		var good := true
		for dz in range(-6, 7):
			for dx in range(-8, 9):
				var t := GameWorldGen.tile(d, int(f["x"]) + dx, int(f["z"]) + dz)
				good = good and str(t["body"]) == "" and (t["node"] as Dictionary).is_empty() and int(t["height"]) == h
		ok(good, "%s: level, dry and clear" % id)
	var f := GameFarmland.get_farm(d, CROPS)
	var looks: Dictionary = GameFarmland.data()["looks"]
	for i in 4:
		d.world.year = float(year_of(d, CROPS, "fair")) + float(i) * 0.25 + 0.02
		var want := str(looks[str(d.world.season()["id"])])
		var seen := {}
		for dz in range(-6, 7):
			for dx in range(-8, 9):
				var g := GameWildsSites.glyph_at(d, int(f["x"]) + dx, int(f["z"]) + dz)
				seen[g] = int(seen.get(g, 0)) + 1
		ok(int(seen.get(want, 0)) > 40 and seen.has("farm_fence") and seen.has("cot_door_low") and not seen.has(GameFarmland.CROP), "%s: the fields show %s (%s)" % [d.world.season()["id"], want, seen])
	to_raid(d, CROPS)
	var burnt := 0
	for dz in range(-6, 7):
		for dx in range(-8, 9):
			burnt += 1 if GameWildsSites.glyph_at(d, int(f["x"]) + dx, int(f["z"]) + dz) == str(looks["raided"]) else 0
	ok(burnt > 5, "raiders leave burnt patches in them (%d)" % burnt)


func test_harvest() -> void:
	var d := dyn(77)
	var n := {}
	var raids := 0
	for y in 2000:
		var k := str(GameFarmland.harvest(d, "hearthmere", "crops", y)["id"])
		n[k] = int(n.get(k, 0)) + 1
		for s in 4:
			raids += 1 if GameFarmland.raid_in(d, CROPS, y * 4 + s) else 0
	ok(int(n["fair"]) > 850 and int(n["fair"]) < 1150 and int(n["good"]) > 400 and int(n["poor"]) > 400, "the years come out as the data weighs them (%s)" % [n])
	ok(raids > 420 and raids < 700, "and so do the raids (%d in 8,000 seasons)" % raids)
	ok(not range(0, 8).any(func(s): return GameFarmland.raid_in(d, CROPS, s) or GameFarmland.raid_in(d, STOCK, s)), "none in the family's first years")
	var rng_before := d.rng.state
	GameFarmland.harvest(d, "ironford", "stock")
	GameFarmland.raided(d, CROPS)
	ok(d.rng.state == rng_before, "the dynasty's dice are not touched")


func test_prices() -> void:
	var d := dyn(77)
	d.world.location = "hearthmere"
	var none := func(): return 0
	d.world.year = float(year_of(d, CROPS, "good")) + 0.1
	ok(GameFarmland.price(d, GameFarmland.grown_by("bread_loaf"), 100, none) == 80, "a good harvest: bread is cheaper")
	ok(GameFarmland.shop_note(d, ["bread_loaf"], []) != "" and GameFarmland.shop_note(d, ["iron_sword"], []) == "", "the baker says so, the smith does not")
	ok(GameFarmland.price(d, GameFarmland.grown_by("bread_loaf"), 100, func(): return 95) == 96 and GameFarmland.price(d, GameFarmland.grown_by("bread_loaf"), 100, func(): return 300) == 100, "always more than a shop pays for it, and not above what it was for that")
	d.world.year = float(year_of(d, CROPS, "poor")) + 0.1
	ok(GameFarmland.price(d, GameFarmland.grown_by("bread_loaf"), 100, none) == 120 and GameFarmland.price(d, GameFarmland.material_by("wheat"), 100, none) == 120, "a poor one: bread and wheat are dearer")
	ok(GameFarmland.grown_by("milk_jug") == ["stock"] and GameFarmland.grown_by("meat_pie") == ["crops", "stock"] and GameFarmland.grown_by("iron_sword").is_empty() and GameFarmland.material_by("iron").is_empty(), "each food from its own farm, and nothing else from any")
	var n := to_raid(d, CROPS)
	var base := float(GameFarmland.harvest(d, "hearthmere", "crops")["price"])
	ok(is_equal_approx(GameFarmland.kind_mult(d, "hearthmere", "crops"), base * 1.3), "raiders make it dearer still")
	d.farmland = {"cleared": {CROPS: [n]}}
	ok(is_equal_approx(GameFarmland.kind_mult(d, "hearthmere", "crops"), base) and not GameFarmland.raided(d, CROPS), "driven off, it is what the harvest makes it")
	d.farmland = {}
	d.world.year += 0.25
	if not GameFarmland.raid_in(d, CROPS, n + 1):
		ok(GameFarmland.state(d, CROPS) == "after" and is_equal_approx(GameFarmland.kind_mult(d, "hearthmere", "crops"), float(GameFarmland.harvest(d, "hearthmere", "crops")["price"]) * 1.12), "left alone, the farm is short the season after")
	# what a shop asks, and what any shop pays: no money in it at the best of times
	var worst := 0
	for y in 120:
		d.world.year = float(y) + 0.3
		for shop in ["bakery", "greengrocer", "butcher", "dairy", "miller"]:
			for e in GameShops.stock(d, shop):
				if str(e["kind"]) == "item":
					worst = maxi(worst, GameShops.best_price(d, str(e["id"])) - GameShops.price(d, shop, e))
	ok(worst <= 0, "nothing on the shelves can be sold for more than it costs (%d)" % worst)


func test_deeds() -> void:
	var d := dyn(77)
	d.world.year = float(year_of(d, CROPS, "good")) + 0.1
	var f := GameFarmland.get_farm(d, CROPS)
	var pay := GameFarmland.work_pay(d, f)
	var gold := d.heir.gold
	var had := d.heir.inventory.size()
	var year := d.world.year
	var r := GameFarmland.act(d, CROPS, "work")
	ok(bool(r["ok"]) and d.heir.gold >= gold + pay and d.heir.inventory.size() == had + 1 and d.world.year > year, "a spell of work pays, feeds and takes its time (%s)" % [r])
	d = dyn(77)
	d.world.year = float(year_of(d, CROPS, "fair")) + 0.1
	d.heir.gold = 0
	ok(not bool(GameFarmland.act(d, CROPS, "buy")["ok"]) and d.farmland.is_empty(), "a farm the heir cannot pay for is not sold to them")
	var cost := GameFarmland.buy_price(d)
	d.heir.gold = cost + 5
	ok(bool(GameFarmland.act(d, CROPS, "buy")["ok"]) and d.heir.gold == 5 and GameFarmland.owned(d, CROPS), "and is once they can")
	ok(not bool(GameFarmland.act(d, CROPS, "buy")["ok"]) and d.heir.gold == 5, "once only")
	ok(bool(GameFarmland.act(d, CROPS, "sell")["ok"]) and d.heir.gold < cost and d.heir.gold > 5 and d.farmland.is_empty(), "sold again for less, and nothing is left written")
	ok(not bool(GameFarmland.act(d, CROPS, "sell")["ok"]) and not bool(GameFarmland.act(d, "farm:nowhere:crops", "buy")["ok"]) and not bool(GameFarmland.act(d, CROPS, "burn")["ok"]), "nothing else can be done")
	to_raid(d, CROPS)
	d.heir.gold = 100000
	ok(not bool(GameFarmland.act(d, CROPS, "buy")["ok"]) and not bool(GameFarmland.act(d, CROPS, "work")["ok"]), "nor anything while raiders have it")
	ok(GameFarmland.sell_price(d) < GameFarmland.buy_price(d), "selling never pays more than buying costs")


func test_income() -> void:
	var d := dyn(77)
	var from := year_of(d, CROPS, "good", 10)
	d.farmland = {"owned": {CROPS: from}}
	d.world.year = float(from) + 0.5
	var gold := d.heir.gold
	GameFarmland.on_years(d, 0.5, [])
	ok(d.heir.gold == gold, "nothing before the year is out")
	d.world.year = float(from) + 1.2
	var msgs: Array = []
	GameFarmland.on_years(d, 0.7, msgs)
	ok(d.heir.gold - gold == int(round(float(GameFarmland.year_income(d)) * 1.4)) and msgs.size() == 1, "a good year pays well (%d, %s)" % [d.heir.gold - gold, msgs])
	gold = d.heir.gold
	GameFarmland.on_years(d, 0.1, [])
	ok(d.heir.gold == gold, "and once")
	var n := -1
	for y in range(20, 900):
		if range(0, 4).filter(func(s): return GameFarmland.raid_in(d, CROPS, y * 4 + s)).size() == 1:
			n = y
			break
	var full := float(GameFarmland.year_income(d)) * float(GameFarmland.harvest(d, "hearthmere", "crops", n)["yield"])
	ok(is_equal_approx(GameFarmland.income_of(d, CROPS, n), full * 0.75), "a season of raiders costs a quarter of a year")
	d.farmland["owned"][CROPS] = 0
	d.world.year = 5000.0
	gold = d.heir.gold
	GameFarmland.on_years(d, 5000.0, [])
	ok(d.heir.gold - gold <= GameFarmland.year_income(d) * GameFarmland.MOST_YEARS * 2 and int(d.farmland["owned"][CROPS]) == 5000, "an age at once pays no more than sixty years")


func test_raiders() -> void:
	var d := dyn(77)
	var n := to_raid(d, CROPS, 40)
	var f := GameFarmland.get_farm(d, CROPS)
	var sb := GameSandbox.start(d)
	sb.heir = Vector2i(int(f["x"]) + 9, int(f["z"]))
	ok(GameFarmland.raiders_of(d, CROPS).size() >= 2 and GameFarmland.raiders_at(d, f).size() == GameFarmland.raiders_of(d, CROPS).size(), "raiders stand in the fields")
	ok(GameFarmland.animals_at(d, f).is_empty() and GameFarmland.folk(d, float(f["x"]), float(f["z"]), 30.0).is_empty(), "and no one else")
	ok(sb.landmark_dwellers().any(func(a): return str(a.get("farm", "")) == "raider"), "they are drawn")
	ok(GameFarmland.news(sb) != "" and GameFarmland.news(sb) == "", "the player is told, once")
	var a: Dictionary = GameFarmland.raiders_at(d, f)[0]
	var named := {"kind": "creature", "name": "Bandit", "id": a["id"], "uid": a["uid"], "site": a["site"]}
	ok(GameAttack._find(sb, named) == a, "one can be gone after")
	d.heir.level = 30
	d.heir.full_heal()
	var r := GameFarmland.use(sb)
	ok(bool(r["ok"]) and d.battle != null and str(sb.fight_site.get("id", "")) == CROPS, "Use sets on them (%s)" % [r])
	var gold := d.heir.gold
	d.battle = null
	d.last_result = "defeat"
	sb._after_landmark_fight()
	ok(GameFarmland.raided(d, CROPS) and d.farmland.is_empty() and d.heir.gold == gold, "beaten, the raiders stay")
	sb.heir = Vector2i(floori(float(a["x"])), floori(float(a["z"])))
	ok(GameFarmland.meet(sb) and d.battle != null, "walked up to, they fight")
	d.battle = null
	d.last_result = "victory"
	sb._after_landmark_fight()
	ok(not GameFarmland.raided(d, CROPS) and d.farmland == {"cleared": {CROPS: [n]}} and d.heir.gold > gold, "beaten, they are gone and the farmer pays (%s)" % [d.farmland])
	ok(not GameFarmland.meet(sb) and GameFarmland.raiders_at(d, f).is_empty(), "no one is left to fight")
	var h := GameFarmland.hint(sb)
	ok(h != "" and str(GameFarmland.use(sb).get("open", "")) == "farm", "and Use speaks with the farmer (%s)" % h)
	d.world.year = float(n) / 4.0 + 9.0
	GameFarmland.on_years(d, 9.0, [])
	ok(d.farmland.is_empty(), "an old raid is forgotten")
	# animals by day, in their pens
	d.world.year = float(year_of(d, STOCK, "fair", 60)) + 0.1
	var stock := GameFarmland.get_farm(d, STOCK)
	var shown := GameFarmland.animals_at(d, stock)
	ok(shown.size() == int(GameFarmland.setting("animals")) if GameFarmland._by_day(d) else shown.is_empty(), "the pens are full by day (%d)" % shown.size())
	var penned := true
	for x in shown:
		penned = penned and GameWildsSites.glyph_at(d, floori(float(x["x"])), floori(float(x["z"]))) == ""
	ok(penned, "each on open ground")


func test_saved() -> void:
	var d := dyn(77)
	ok(not d.to_dict().has("farmland"), "nothing is written for a family with no farm")
	d.farmland = {"cleared": {CROPS: [44]}, "owned": {STOCK: 11}}
	var back := GameDynasty.from_dict(JSON.parse_string(JSON.stringify(d.to_dict())))
	ok(back.farmland == d.farmland, "what is, comes back (%s)" % [back.farmland])
	for junk in [null, 4, [], {"owned": 3}, {"owned": {"x": 1}}, {"owned": {CROPS: "a"}}, {"cleared": {CROPS: 4}}, {"cleared": {CROPS: [INF]}}, {"cleared": {"lm:1:2": [1]}}]:
		ok(GameFarmland.load_state(junk).is_empty(), "nonsense loads as nothing (%s)" % [junk])
	var many := {}
	for i in 40:
		many["farm:t%d:crops" % i] = i
	ok((GameFarmland.load_state({"owned": many})["owned"] as Dictionary).size() == int(GameFarmland.data()["own"]["most"]), "no more farms than a house may own")


func test_panel() -> void:
	var d := dyn(77)
	d.world.year = float(year_of(d, CROPS, "fair")) + 0.1
	d.heir.gold = 100000
	var p: Control = FarmPanel.new()
	p.dynasty = d
	p.farm = CROPS
	var told := [0]
	p.on_change = func(): told[0] += 1
	root.add_child(p)
	await process_frame
	var b: Button = p.find_child("Do_buy", true, false)
	ok(b != null and not b.disabled and p.find_child("Do_work", true, false) != null, "the panel offers work and the farm")
	b.pressed.emit()
	await process_frame
	ok(GameFarmland.owned(d, CROPS) and told[0] == 1 and p.find_child("Do_sell", true, false) != null, "bought there, it offers to sell it")
	p.queue_free()
	await process_frame
