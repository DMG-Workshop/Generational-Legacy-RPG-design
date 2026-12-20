## Distance sets the time (GameTravelTime, data/world/travel_time.json): every trip ages the heir by days a tile of its mode, fed to the world
## clock so the years pass through GameDynasty.pass_time as any other time does. Crossing the 128,000-tile world by airship is about five
## years; walking is slower a tile than any ride, the coach slower than the airship, a beacon quicker; hops on the home map cost days or
## weeks; a fight on the map ages the heir one year; the panels say the time in days, weeks, months or years; broken data is caught; and old
## saves (one in the middle of a fight too) load.
## Run: godot --headless --path . -s res://tests/test_game_travel_time.gd
extends SceneTree

const AirshipPanel := preload("res://ui/play/airship_panel.gd")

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
	GameDynasty.save_path = "user://test_travel_time.json"
	test_data()
	test_rates()
	test_home_hops()
	test_words()
	test_flight_ages()
	test_long_trip_runs_the_years()
	test_gates()
	test_map_fight()
	test_old_saves()
	print("travel time tests: %d checks, %d failures" % [checks, fails])
	quit(1 if fails > 0 else 0)


func _fresh(seed_value: int = 7, gold: int = 100000) -> GameDynasty:
	var d := GameDynasty.new_game(seed_value, "Tess", "warrior", "faetouched", "human")
	d.pending_event = {}
	d.heir.gold = gold
	var day := float(GameDay.setting("day_seconds"))
	d.world_seconds = fposmod(12.0 / 24.0 - float(GameDay.setting("start_phase")), 1.0) * day
	return d


func _home_sandbox(d: GameDynasty, town: String, kind: String = "skiff") -> GameSandbox:
	d.world.location = town
	if kind != "":
		d.airship = {"kind": kind, "name": "Lark", "moored": town}
	var s := GameSandbox.start(d)
	s.creatures.clear()
	s.heir = GameAirship.arrival(town)
	s._arrive()
	return s


func _years(days: float) -> float:
	return days / GameTravelTime.days_per_year()


func test_data() -> void:
	ok(GameTravelTime.validate().is_empty(), "travel_time.json validates: %s" % str(GameTravelTime.validate()))
	ok(GameAirship.validate().is_empty() and GameFarTravel.validate().is_empty() and GameGates.validate().is_empty() and GameTravel.validate().is_empty(), "and so do the files of the trips that read it")
	var good := GameTravelTime.data().duplicate(true)
	var cases := {
		"a mode gone": func(t): (t["modes"] as Dictionary).erase("beacon"),
		"a stray mode": func(t): t["modes"]["teleport"] = {"days_per_tile": 0.0, "base_days": 0.0},
		"a negative rate": func(t): t["modes"]["coach"]["days_per_tile"] = -0.1,
		"an airship slower than a coach": func(t): t["modes"]["airship"]["days_per_tile"] = 0.05,
		"a beacon slower than an airship": func(t): t["modes"]["beacon"]["days_per_tile"] = 0.02,
		"a world crossed in a lifetime": func(t):
			t["modes"]["airship"]["days_per_tile"] = 0.03
			t["modes"]["coach"]["days_per_tile"] = 0.5,
		"a coach no quicker than walking": func(t): t["modes"]["coach"]["days_per_tile"] = 0.06,
		"walking gone": func(t): (t["modes"] as Dictionary).erase("walk"),
		"a world walked in a summer": func(t): t["modes"]["walk"]["days_per_tile"] = 0.0001,
		"a world walked in a century": func(t): t["modes"]["walk"]["days_per_tile"] = 0.9,
		"a mount quicker than an airship": func(t):
			t["modes"]["walk"]["days_per_tile"] = 0.045
			t["modes"]["coach"]["days_per_tile"] = 0.044
			t["modes"]["airship"]["days_per_tile"] = 0.022,
		"words without a count": func(t): t["words"]["weeks"] = "some weeks",
		"a word gone": func(t): (t["words"] as Dictionary).erase("under_day"),
		"a short year": func(t): t["days_per_year"] = 12.0,
	}
	for k in cases:
		var t: Dictionary = good.duplicate(true)
		cases[k].call(t)
		GameTravelTime._cache = t
		ok(not GameTravelTime.validate().is_empty(), "caught: %s" % k)
	GameTravelTime._cache = good
	ok(GameTravelTime.validate().is_empty(), "and the good file is sound again")
	# the old seconds-a-tile and cruise settings are gone from the files that had them
	var ft: Dictionary = GameFarTravel.data().duplicate(true)
	ok(not (ft["settings"] as Dictionary).has("cruise_mult") and not (ft["settings"] as Dictionary).has("cruise_from"), "the far-travel taper is gone")
	ft["settings"]["cruise_mult"] = 0.05
	ok(not GameFarTravel.problems(ft).is_empty(), "and far_travel.json with it again is caught")
	ok(not GameGates.data()["settings"].has("travel") and not GameWorldMap.data()["travel"].has("seconds_per_tile"), "the gates' and the coach's seconds a tile are gone")
	ok(GameAirship.hulls().all(func(h): return h.has("pace") and not h.has("seconds_per_tile")), "every hull has a pace and no seconds a tile")


func test_rates() -> void:
	var cross := _years(GameTravelTime.days("airship", 128000, GameAirship.pace("skiff")))
	ok(absf(cross - 5.0) <= 0.5, "crossing the 128,000-tile world in a skiff takes about five years (%.2f)" % cross)
	var galleon := _years(GameTravelTime.days("airship", 128000, GameAirship.pace("galleon")))
	ok(galleon < cross and galleon > 3.0, "a galleon, the quicker hull, takes less (%.2f years)" % galleon)
	var foot := GameTravelTime.foot_days_per_tile()
	var air := GameTravelTime.days_per_tile("airship")
	ok(foot > 3.0 * air, "walking is slower a tile than an airship (%.3f days a tile on foot, %.4f by air)" % [foot, air])
	ok(is_equal_approx(foot, GameTravelTime.days_per_tile("walk")) and is_equal_approx(foot, 0.05), "walking is the `walk` mode's 0.05 days a tile (twenty tiles a day)")
	var on_foot := _years(GameTravelTime.days("walk", 128000))
	ok(on_foot > 15.0 and on_foot < 20.0, "walking across the 128,000-tile world takes some seventeen years (%.1f)" % on_foot)
	var coach := GameTravelTime.days_per_tile("coach")
	ok(coach < foot and coach > air, "a coach is quicker than walking and slower than an airship (%.3f)" % coach)
	var beacon := GameTravelTime.days_per_tile("beacon")
	ok(beacon <= air * 0.6 and beacon > 0.0, "a beacon passage is quicker than a skiff (%.4f days a tile: %.1f years across the world)" % [beacon, _years(GameTravelTime.days("beacon", 128000))])
	# time goes by the tile: no taper beyond any distance
	ok(is_equal_approx(GameTravelTime.days("airship", 100000), 100.0 * GameTravelTime.days("airship", 1000)), "a trip a hundred times as long takes a hundred times as long")
	ok(GameTravelTime.days("airship", 0) == 0.0 and GameTravelTime.days("coach", -5) == 0.0, "no distance, no time (and no time runs back)")
	ok(is_equal_approx(GameTravelTime.seconds_of(GameTravelTime.days_per_year()), GameClock.seconds_per_year()), "a year of travel is a year of the world clock")
	ok(is_equal_approx(GameTravelTime.days_of(GameTravelTime.seconds_of(42.0)), 42.0), "days and seconds turn into each other")


func test_home_hops() -> void:
	var d := _fresh()
	var lines: Array = []
	for a in GameTravel.towns():
		for b in GameTravel.towns():
			if str(a) >= str(b):
				continue
			var air := GameTravelTime.days("airship", GameAirship.tiles(str(a), str(b)))
			var coach := GameTravelTime.days("coach", GameTravel.tiles(GameTravel.anchor_tile(str(a)), GameTravel.anchor_tile(str(b))))
			ok(air >= 1.0 and air < 30.0, "%s to %s by skiff takes days (%.1f)" % [a, b, air])
			ok(coach >= 2.0 and coach < 60.0 and coach > air, "and by coach days to weeks, longer than the ship (%.1f)" % coach)
			lines.append("%s-%s: %d tiles, skiff %s, coach %s" % [a, b, GameAirship.tiles(str(a), str(b)), GameTravelTime.words(air), GameTravelTime.words(coach)])
	print("  home hops: ", "; ".join(PackedStringArray(lines)))
	ok(not d.to_dict().is_empty(), "a fresh house to hop with")


func test_words() -> void:
	var cases := {0.2: "less than a day", 1.0: "a day", 4.4: "4 days", 13.0: "13 days", 20.0: "3 weeks", 45.0: "6 weeks", 75.0: "2 months", 200.0: "7 months",
		365.0: "a year", 547.5: "1.5 years", 1826.0: "5.0 years", 400000.0: "1,095.9 years"}
	for k in cases:
		ok(GameTravelTime.words(float(k)) == str(cases[k]), "%.1f days read '%s' (%s)" % [float(k), cases[k], GameTravelTime.words(float(k))])
	ok(GameTravelTime.words(NAN) == "less than a day" and GameTravelTime.words(-3.0) == "less than a day", "a broken span reads as nothing much")
	var row := AirshipPanel.row_vals({"name": "Ashford", "tiles": 128000, "dir": "E", "days": GameTravelTime.days("airship", 128000), "gold": 1200})
	ok(str(row["time"]) == "5.0 years", "the airship panel's row says the far crossing's years: %s" % row["time"])
	var t := GameTravel.card(_fresh(), GameTravel.anchor_tile("hearthmere"), "kingshold")
	ok(str(t["time"]).ends_with("days") or str(t["time"]).ends_with("weeks"), "the map's card says how long the coach takes: %s" % t["time"])
	ok(GameWorldMap.text("card_fare", {"gold": "12", "time": str(t["time"])}).contains(str(t["time"])), "in its fare line")


func test_flight_ages() -> void:
	var d := _fresh()
	var s := _home_sandbox(d, "brinehaven")
	d.clock_carry = 0.0
	var year := d.world.year
	var age := d.heir.age
	var ws := d.world_seconds
	var days := GameAirship.days(d, "brinehaven", "kingshold")
	var r := GameAirship.fly(s, "kingshold")
	ok(bool(r["ok"]), "the flight is made: %s" % str(r["text"]))
	ok(absf((d.world_seconds - ws) - GameTravelTime.seconds_of(days)) < 0.0001, "the world clock runs the flight's %.1f days" % days)
	ok(absf(d.clock_carry - _years(days)) < 0.0001 and d.world.year == year and d.heir.age == age, "a hop of days is held on the clock until it makes a year, as any time is")
	# a far flight: the airship pays years of the heir's life, through the clock's spans and pass_time; on an old save's far land (generation
	# 0: 40,000 tiles east of Hearthmere's mast, as ever) and on a new game's (its broader continents leave seas: the first spot east,
	# 40,000 tiles on and then every 1,000, that the world map shows as land)
	for g in [0, GameFarLand.CURRENT]:
		_far_flight(g)


func _far_flight(far_gen: int) -> void:
	var e := _fresh()
	e.far_gen = far_gen
	GameWorldGen.sync(e)
	var t := _home_sandbox(e, "hearthmere")
	e.clock_carry = 0.0
	var aim := GameAirship.mast("hearthmere") + Vector2i(40000, 0)
	if far_gen > 0:
		for k in 24:
			var c := GameAirship.mast("hearthmere") + Vector2i(40000 + k * 1000, 0)
			if GameMapWindow.kind_of_tile(e.seed_value, c.x, c.y) != "water":
				aim = c
				break
	var land := GameFarTravel.find_land(e, aim)
	ok(land != GameFarTravel.NONE, "far land generation %d: dry ground far east to land on (%s)" % [far_gen, str(land)])
	if land == GameFarTravel.NONE:
		return
	var n := GameTravel.tiles(GameAirship.mast("hearthmere"), land)
	var y0 := e.world.year
	var a0 := e.heir.age
	var want := _years(GameTravelTime.days("airship", n))
	var go := GameFarTravel.fly_spot(t, aim)
	ok(bool(go["ok"]), "far land generation %d: the flight far east is made: %s" % [far_gen, str(go["text"])])
	var lived := (e.world.year - y0) + e.clock_carry
	ok(absf(lived - want) < 0.001, "%d tiles by skiff live through %.2f years (%.2f)" % [n, want, lived])
	if e.state == "life":
		ok(is_equal_approx(e.heir.age - a0, e.world.year - y0) and e.world.year - y0 >= 1.0, "the heir is %.0f years older: the whole years of the trip were lived" % (e.heir.age - a0))


func test_long_trip_runs_the_years() -> void:
	# the years of a trip are the world's years: seasons turn, the death roll comes round, an old heir can die on the way
	var d := _fresh()
	d.clock_carry = 0.0
	var turned := d.world.seasons_turned
	var y0 := d.world.year
	GameClock.feed(d, GameTravelTime.seconds("airship", 128000))
	ok(d.world.year - y0 >= 4.0 and d.world.year - y0 <= 5.0 + 0.001, "the world crossing lives through about five years (%.2f)" % (d.world.year - y0))
	ok(d.world.seasons_turned != turned or d.world.year - y0 >= 4.0, "and its seasons turn")
	ok(is_equal_approx(d.heir.hazard_age, d.heir.age) or d.state != "life", "the death roll came round for the years of the trip")
	var died := false
	for sd in range(1, 30):
		var o := _fresh(sd)
		o.heir.age = o.heir.lifespan + 30.0
		o.heir.hazard_age = o.heir.age
		GameClock.feed(o, GameTravelTime.seconds("airship", 128000))
		if o.state != "life":
			died = true
			break
	ok(died, "a heir long past their years can die of old age on the way")


func test_gates() -> void:
	var d := _fresh()
	var lit: Array = []
	for g in GameGates.ids():
		if GameGates.realm_of(str(g)) == "" and GameGates.working(d, str(g)):
			lit.append(str(g))
	var longest := 0.0
	for a in lit:
		for b in lit:
			if a != b:
				longest = maxf(longest, GameGates.travel_days(d, a, b))
	ok(longest >= 1.0 and longest < 21.0, "a waygate trip on the home map takes days at most (the longest %.1f)" % longest)
	if lit.size() >= 2:
		var dd := GameGates.distance(d, lit[0], lit[1])
		ok(is_equal_approx(GameGates.travel_seconds(d, lit[0], lit[1]), GameTravelTime.seconds("waygate", dd)), "the gate's seconds are the waygate's days on the clock")
	ok(is_equal_approx(GameTravelTime.days("realm_gate", 0), 1.0), "a realm's door is a day")


func _won(d: GameDynasty) -> void:
	for e in d.battle.enemies:
		e["hp"] = 0
	d.battle.result = "victory"


func test_map_fight() -> void:
	ok(int(GameData.bal("map_fight_years")) == 1, "a fight on the map is a year")
	var d := _fresh()
	var age := d.heir.age
	var f := d.start_encounter(["wolf"], "", 1.0, [1])
	ok(f != null, "a wolf to fight")
	d.mark_map_fight()
	ok(d.map_fight, "marked as a fight on the map")
	_won(d)
	d.finish_battle()
	ok(is_equal_approx(d.heir.age - age, 1.0) or d.state != "life", "a won fight on the map ages the heir one year (%.1f)" % (d.heir.age - age))
	ok(not d.map_fight, "and the mark is spent")
	var h := _fresh()
	var age2 := h.heir.age
	h.start_encounter(["wolf"], "", 1.0, [1])
	_won(h)
	h.finish_battle()
	ok(is_equal_approx(h.heir.age - age2, float(h.years_for("hunt"))) or h.state != "life", "a hunt of the life screen keeps its own years (%.1f)" % (h.heir.age - age2))
	# the sandbox marks the fights it starts
	var e := _fresh()
	var s := GameSandbox.start(e)
	s.creatures.clear()
	var p := s.heir_point()
	var a := GameBehaviour.new_agent(901, "wolf", p.x + 0.5, p.y)
	a["mode"] = "chase"
	a["level"] = 1
	s.creatures.append(a)
	s._contact()
	ok(e.battle != null and e.map_fight, "a creature that catches the heir on the map starts a map fight")
	# a fight on the map kept in the save stays one; an old save's fight is its kind's
	var g := _fresh()
	g.start_encounter(["wolf"], "", 1.0, [1])
	g.mark_map_fight()
	var saved: Dictionary = JSON.parse_string(JSON.stringify(g.to_save()))
	ok(GameSaveVersion.upgrade(saved) == "", "the save upgrades")
	var back := GameDynasty.from_dict(saved)
	ok(back.battle != null and back.map_fight, "a map fight saved mid-fight loads as one")
	var old: Dictionary = JSON.parse_string(JSON.stringify(g.to_save()))
	var v: Variant = Marshalls.base64_to_variant(str(old["battle"]), false)
	(v as Dictionary).erase("map")
	old["battle"] = Marshalls.variant_to_base64(v)
	var from_old := GameDynasty.from_dict(old)
	ok(from_old.battle != null and not from_old.map_fight, "a fight saved before map fights had years of their own loads as its kind")
	for bad in ["yes", 1, null, [], {}]:
		var b: Dictionary = (v as Dictionary).duplicate(true)
		b["map"] = bad
		var broken := old.duplicate(true)
		broken["battle"] = Marshalls.variant_to_base64(b)
		var l := GameDynasty.from_dict(broken)
		ok(l.battle != null and not l.map_fight, "a damaged mark (%s) loads clean" % str(bad))


func test_old_saves() -> void:
	for path in ["res://tests/fixtures/old_save_pr3_life.json", "res://tests/fixtures/old_save_pr4_life.json"]:
		var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
		if typeof(raw) != TYPE_DICTIONARY:
			ok(false, "%s reads" % path)
			continue
		GameSaveVersion.upgrade(raw)
		var h := GameDynasty.from_dict(raw)
		ok(h != null and h.state == "life" and not h.map_fight, "%s loads" % path.get_file())
		var y := h.world.year
		h.clock_carry = 0.0
		GameClock.feed(h, GameTravelTime.seconds("coach", 300))
		ok(h.world.year == y and h.clock_carry > 0.0, "and a coach trip on it holds days on the clock")

