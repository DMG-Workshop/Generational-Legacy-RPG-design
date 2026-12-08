## The heir's sight (GameSight, data/world/sight.json): a spyglass, a far-seer's lens or a fog lantern carried (the best counts, they
## do not stack), and the Wayfinder's `sight_mult` perk, widen the veil of fog the weather lays round the heir (and lift it when the
## sight sees through the weather), let the heir see creatures farther off and find landmarks and waygates from farther away; a
## surveyor's chart is used up to mark the landmarks, waygates and places round the heir, which the world map then shows and names.
## Nothing new is saved (found landmarks and gates and charted places are saved as before, and an old save loads), no die of the
## dynasty's is drawn, and no shop the autopilot knows sells any of it.
## Run: godot --headless --path . -s res://tests/test_game_sight.gd
extends SceneTree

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
	test_sources()
	test_veil()
	test_discovery()
	test_chart()
	test_world_map()
	test_saving()
	test_shops()
	test_no_dice()
	test_autopilot()
	print("sight tests: %d checks, %d failures" % [checks, fails])
	quit(1 if fails > 0 else 0)


func dyn(sub: String = "", seed_value: int = 7) -> GameDynasty:
	var d := GameDynasty.new_game(seed_value, "Tess", "warrior", "faetouched", "human", GameSex.MALE, sub)
	d.pending_event = {}
	return d


func _sandbox(d: GameDynasty) -> GameSandbox:
	var s := GameSandbox.start(d)
	s.creatures.clear()
	return s


func test_data() -> void:
	ok(GameSight.validate().is_empty(), "the sight data is valid: %s" % str(GameSight.validate()))
	for id in ["spyglass", "farseer_lens", "fog_lantern", "surveyors_chart"]:
		var it := GameItems.item_def(id)
		ok(not it.is_empty() and str(it["shop"]) == "" and str(it.get("slot", "")) == "", "%s is a carried item no old shop sells" % id)
		ok(GameItems.weight_of(id) > 0.0 and GameMaterials.validate().is_empty(), "%s has a weight and a listed material" % id)
	ok(GameSight.item_sight("farseer_lens") > GameSight.item_sight("spyglass") and GameSight.item_sight("spyglass") > GameSight.item_sight("fog_lantern") and GameSight.item_sight("fog_lantern") > 1.0, "lens, spyglass and lantern, strongest first")
	ok(GameSight.item_sight("iron_sword") == 1.0 and not GameSight.is_chart("map_of_region") and GameSight.is_chart("surveyors_chart"), "other items do nothing; the chart is a chart")
	ok(GameSubclass.data()["perks"].has("sight_mult") and float(GameSubclass.def("wayfinder")["perks"]["sight_mult"]) > 1.0, "the Wayfinder has the sight perk")
	# a break the validator sees
	var keep: Dictionary = GameData.items["spyglass"].duplicate(true)
	GameData.items["spyglass"]["sight"] = 9.0
	ok(not GameSight.validate().is_empty(), "a sight beyond max_mult is refused")
	GameData.items["spyglass"]["sight"] = 1.4
	GameData.items["spyglass"]["shop"] = "store"
	ok(not GameSight.validate().is_empty(), "a sight item in an old shop is refused")
	GameData.items["spyglass"] = keep
	ok(GameSight.validate().is_empty(), "and restored it is valid again")


func test_sources() -> void:
	var d := dyn()
	ok(GameSight.mult(d) == 1.0 and GameSight.best_item(d.heir) == "", "with nothing the sight is exactly 1")
	d.heir.inventory.append("fog_lantern")
	ok(is_equal_approx(GameSight.mult(d), 1.25), "a fog lantern in the pack: 1.25")
	d.heir.inventory.append("spyglass")
	ok(is_equal_approx(GameSight.mult(d), 1.4) and GameSight.best_item(d.heir) == "spyglass", "a spyglass too: the best counts, they do not stack")
	d.heir.inventory.erase("spyglass")
	d.heir.inventory.erase("fog_lantern")
	d.heir.inventory.append("satchel")
	d.heir.bags["satchel"] = ["farseer_lens"]
	ok(is_equal_approx(GameSight.mult(d), 2.0), "a lens in a bag counts: 2")
	# the Wayfinder
	var w := dyn("wayfinder")
	var p := GameSubclass.perk(w.heir, "sight_mult")
	ok(p > 1.0 and is_equal_approx(GameSight.mult(w), p), "a Wayfinder sees farther with nothing in hand (%.2f)" % p)
	w.heir.inventory.append("spyglass")
	ok(is_equal_approx(GameSight.mult(w), minf(1.4 * p, GameSight.setting("max_mult"))), "a Wayfinder with a spyglass: the two multiply")
	w.heir.inventory.append("farseer_lens")
	ok(is_equal_approx(GameSight.mult(w), GameSight.setting("max_mult")), "and never above max_mult")
	ok(GameSight.range_of(w, 7.0) == 7.0 * GameSight.mult(w), "a range scales by it")
	var other := dyn("delver")
	ok(GameSight.mult(other) == 1.0, "another calling sees as before")


func test_veil() -> void:
	var d := dyn()
	d.world.weather_id = "clear"
	d.heir.inventory.append("farseer_lens")
	ok(GameWeatherFx.view_radius(d) < 0.0, "clear weather: no veil, with or without a lens")
	d.heir.inventory.clear()
	d.world.weather_id = "fog"
	var bare := GameWeatherFx.view_radius(d)
	ok(is_equal_approx(bare, GameWeatherFx.setting("view_tiles") * GameDay.sight_mult(d)), "fog with nothing: the old veil (%.1f tiles)" % bare)
	ok(GameSight.note(d) == "", "and nothing to say of the heir's sight")
	d.heir.inventory.append("fog_lantern")
	var lit := GameWeatherFx.view_radius(d)
	ok(lit > bare and is_equal_approx(lit, bare * 1.25), "a fog lantern widens the veil (%.1f tiles)" % lit)
	ok(GameSight.note(d).contains("25%") and GameSight.note(d).contains("Fog Lantern"), "the status says so: %s" % GameSight.note(d))
	var heir := Vector2(100, 100)
	var at := 100.0 + bare * GameWeatherFx.setting("hide_margin") + 1.0
	ok(GameWeatherFx.seen_by_heir(d, heir, at, 100.0), "a creature just past the old edge is seen now")
	d.heir.inventory.clear()
	ok(not GameWeatherFx.seen_by_heir(d, heir, at, 100.0), "and was not without the lantern")
	d.heir.inventory.append("farseer_lens")
	ok(GameWeatherFx.view_radius(d) < 0.0 and GameWeatherFx.seen_by_heir(d, heir, 900.0, 900.0), "a far-seer's lens lifts the fog's veil altogether")
	d.world.weather_id = "storm"
	ok(GameWeatherFx.view_radius(d) < 0.0, "and the storm's")
	d.heir.inventory.clear()
	d.heir.inventory.append("spyglass")
	d.world.weather_id = "rain"
	ok(GameWeatherFx.view_radius(d) < 0.0, "a spyglass sees through rain (0.8 x 1.4)")
	d.world.weather_id = "fog"
	ok(GameWeatherFx.view_radius(d) > bare and GameWeatherFx.view_radius(d) < GameWeatherFx.setting("view_tiles"), "but only widens the fog's veil (0.5 x 1.4)")
	ok(GameDay.sight_mult(d) == 0.5, "the creatures' sight in fog is untouched")


func test_discovery() -> void:
	var d := dyn()
	var lm := _a_landmark(d)
	ok(not lm.is_empty(), "the world has a landmark to find")
	if lm.is_empty():
		return
	var base := float(GameWilds.setting("see_range"))
	var spot := Vector2i(int(lm["x"]) + int(base) + 3, int(lm["z"]))
	ok(GameWildsSites.discover_near(d, spot.x, spot.y).filter(func(l): return str(l["id"]) == str(lm["id"])).is_empty(), "a landmark beyond see_range is not found with plain sight")
	var e := dyn()
	e.heir.inventory.append("farseer_lens")
	var got := GameWildsSites.discover_near(e, spot.x, spot.y)
	ok(not got.filter(func(l): return str(l["id"]) == str(lm["id"])).is_empty(), "with a far-seer's lens it is found from there")
	# waygates
	var g := dyn()
	var gid := str(GameGates.all(g)[0])
	var p := GameGates.placed(g, gid)
	var gr := float(GameGates.setting("see_range"))
	var gx := int(p["x"]) + int(gr) + 3
	ok(not GameGates.discover_near(g, gx, int(p["z"])).has(gid), "a waygate beyond its see_range is not found with plain sight")
	g.heir.inventory.append("farseer_lens")
	ok(GameGates.discover_near(g, gx, int(p["z"])).has(gid), "with the lens it is")


func _a_landmark(d: GameDynasty) -> Dictionary:
	for a in GameWorldGen.anchors():
		var near := GameWildsSites.within(d, float(a["x"]), float(a["z"]), 60.0)
		if not near.is_empty():
			return near[0]
	return {}


func test_chart() -> void:
	var d := dyn()
	var s := _sandbox(d)
	var r := s.use_chart()
	ok(not bool(r["ok"]) and str(r["text"]).contains("no surveyor's chart"), "with no chart nothing happens")
	d.heir.inventory.append("surveyors_chart")
	d.heir.inventory.append("surveyors_chart")
	s.space = "tavern"
	ok(not bool(s.use_chart()["ok"]) and GameSight.chart_count(d.heir) == 2, "not indoors")
	s.space = "world"
	s.heir_y = -2
	ok(not bool(s.use_chart()["ok"]) and GameSight.chart_count(d.heir) == 2, "not upstairs")
	s.heir_y = -1
	# stand by a landmark so the chart has something to show
	var lm := _a_landmark(d)
	s.heir = Vector2i(int(lm["x"]) + 20, int(lm["z"]))
	var found0: int = d.wilds.get("found", []).size()
	r = s.use_chart()
	ok(bool(r["ok"]) and GameSight.chart_count(d.heir) == 1, "a chart is read and used up")
	ok(GameWildsSites.is_found(d, str(lm["id"])) and d.wilds.get("found", []).size() > found0, "it marks the landmarks round about found")
	ok(int(r["found"]["landmarks"]) > 0 and str(r["text"]).contains("landmarks"), "and says so: %s" % r["text"])
	ok(not s.log.is_empty() and str(s.log[-1]["text"]) == str(r["text"]), "in the journal too")
	r = s.use_chart()
	ok(bool(r["ok"]) and str(r["text"]).contains("nothing"), "a second chart in the same place shows nothing new")
	# a chart in a bag is found and taken
	var e := dyn()
	var t := _sandbox(e)
	e.heir.bags["satchel"] = ["surveyors_chart"]
	e.heir.inventory.append("satchel")
	ok(GameSight.chart_count(e.heir) == 1 and bool(t.use_chart()["ok"]) and GameSight.chart_count(e.heir) == 0, "a chart in a bag counts and is the one taken")
	# places
	var f := dyn()
	var target := ""
	for a in GameWorldGen.anchors():
		if not GameTravel.is_town(str(a["id"])) and str(a["id"]) not in f.world.visited:
			target = str(a["id"])
			var u := _sandbox(f)
			u.heir = Vector2i(int(a["x"]) + 10, int(a["z"]))
			f.heir.inventory.append("surveyors_chart")
			var rr := u.use_chart()
			ok(bool(rr["ok"]) and int(rr["found"]["places"]) >= 1 and target in f.world.charted, "a place within reach is charted (%s)" % target)
			break
	ok(target != "", "the world has a place that is not a town")


func test_world_map() -> void:
	var d := dyn()
	var place := ""
	for a in GameWorldGen.anchors():
		if not GameTravel.is_town(str(a["id"])) and str(a["id"]) not in d.world.visited and str(a["id"]) != str(d.world.location):
			place = str(a["id"])
			break
	var m := GameWorldMap.markers(d).filter(func(x): return str(x["id"]) == place)[0] as Dictionary
	ok(not bool(m["known"]) and str(m["name"]) == GameWorldMap.text("unknown"), "an unvisited place is unnamed on the world map")
	d.world.chart([place])
	m = GameWorldMap.markers(d).filter(func(x): return str(x["id"]) == place)[0]
	ok(bool(m["known"]) and not bool(m["visited"]) and str(m["name"]) == str(GameWorld.place(place)["name"]), "charted, it is named but not visited")
	var lm := _a_landmark(d)
	ok(GameWorldMap.landmark_markers(d).filter(func(x): return str(x["id"]) == str(lm["id"])).is_empty(), "an unfound landmark is not on the map")
	GameWildsSites.discover_near(d, int(lm["x"]), int(lm["z"]), GameSight.setting("chart_tiles"))
	ok(not GameWorldMap.landmark_markers(d).filter(func(x): return str(x["id"]) == str(lm["id"])).is_empty(), "a charted one is")


func _reload(d: GameDynasty) -> GameDynasty:
	var parsed = JSON.parse_string(JSON.stringify(d.to_save()))
	if typeof(parsed) != TYPE_DICTIONARY or GameSaveVersion.upgrade(parsed) != "":
		return null
	return GameDynasty.from_dict(parsed)


func test_saving() -> void:
	var d := dyn()
	var plain: Dictionary = d.to_dict()
	d.heir.inventory.append("farseer_lens")
	var keys_with: Array = d.to_dict().keys()
	ok(keys_with.size() == plain.keys().size(), "carrying a lens saves no new field")
	var s := _sandbox(d)
	var lm := _a_landmark(d)
	s.heir = Vector2i(int(lm["x"]) + 20, int(lm["z"]))
	d.heir.inventory.append("surveyors_chart")
	s.use_chart()
	var back := _reload(d)
	ok(back != null and GameWildsSites.is_found(back, str(lm["id"])), "what a chart found loads back")
	ok(back != null and back.world.charted == d.world.charted, "and what it charted")
	ok(back != null and is_equal_approx(GameSight.mult(back), 2.0), "and the lens still helps")
	# an old save, from before charted existed in the world, still loads
	var raw: Dictionary = JSON.parse_string(JSON.stringify(dyn().to_dict()))
	raw.erase("wilds")
	var old := GameDynasty.from_dict(raw)
	ok(old != null and GameSight.mult(old) == 1.0 and old.wilds.is_empty(), "a save from before loads with plain sight and nothing found")


func test_shops() -> void:
	var seen := {}
	for pair in [["cartographer", "farseer_lens"], ["cartographer", "spyglass"], ["cartographer", "surveyors_chart"], ["chandler", "fog_lantern"]]:
		var found := false
		for year in range(1, 40):
			for season in ["spring", "summer", "autumn", "winter"]:
				for shelf in GameShopStock.build(7, 1, "brinehaven", 3, str(pair[0]), year, season):
					if str(shelf.get("id", "")) == str(pair[1]):
						found = true
		ok(found, "the %s stocks the %s" % pair)
	ok(GameItems.SHOPS == ["forge", "store", "temple", "black_market"], "the old shops the autopilot knows are the same")
	var d := dyn()
	for svc in GameItems.SHOPS:
		for id in ["spyglass", "farseer_lens", "fog_lantern", "surveyors_chart"]:
			ok(id not in GameItems.stock(d, svc), "the old %s never sells the %s" % [svc, id])


func test_no_dice() -> void:
	var d := dyn("wayfinder")
	d.world.weather_id = "fog"
	d.heir.inventory.append_array(["farseer_lens", "surveyors_chart"])
	GameSight.mult(d)
	GameWeatherFx.view_radius(d)
	var s := _sandbox(d)
	var rng_after_start := d.rng.state
	s.use_chart()
	GameWildsSites.discover_near(d, s.heir.x, s.heir.y)
	ok(d.rng.state == rng_after_start, "reading a chart and seeing far draw no die of the dynasty's")


func test_autopilot() -> void:
	for seed_value in [3, 8]:
		var d := GameDynasty.new_game(seed_value, "Bot", "warrior", "faetouched", "human")
		d.pending_event = {}
		var met := false
		var hook := func(_dd: GameDynasty):
			for id in ["spyglass", "farseer_lens", "fog_lantern", "surveyors_chart"]:
				if d.heir.inventory.has(id):
					met = true
		GameBot.live_life(d, hook)
		ok(not met and GameSight.mult(d) == 1.0, "the autopilot never meets a sight item (seed %d)" % seed_value)
