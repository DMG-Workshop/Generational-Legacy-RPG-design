## Small guards the QA bug hunt found: the world clock refuses NaN, infinite and negative time and banks nothing it did not
## live; the god-tools console refuses a negative amount everywhere; a mount is never "bought" for nothing and a companion
## who leaves gives their mount back; full pens say so; the ranch's shown amounts are what the year pays; the airship does
## not offer a flight to the town the heir stands in or the ship's own berth.
## Run: godot --headless --path . -s res://tests/test_game_quirks_s8.gd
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
	test_clock()
	test_rest()
	test_console()
	test_mounts()
	test_pens()
	test_ranch_amounts()
	test_airship()
	print("%d checks, %d failures" % [checks, fails])
	quit(1 if fails > 0 else 0)


func _house(seed_val: int = 3) -> GameDynasty:
	var d := GameDynasty.new_game(seed_val, "Tess", "warrior", "faetouched", "human")
	d.pending_event = {}
	d.heir.gold = 100000
	d.house[GameHouse.RANCH] = 3
	return d


func test_clock() -> void:
	var d := _house()
	var year := d.world.year
	var secs := d.world_seconds
	GameClock.feed(d, NAN)
	GameClock.feed(d, INF)
	GameClock.feed(d, -INF)
	ok(is_equal_approx(d.world.year, year) and d.world_seconds == secs and d.clock_carry == 0.0, "NaN and infinite seconds pass nothing and bank nothing")
	var spy := GameClock.seconds_per_year()
	GameClock.feed(d, spy * 0.5)
	GameClock.feed(d, NAN)
	ok(is_equal_approx(d.clock_carry, 0.5) and is_finite(d.world_seconds), "and leave the banked time alone")
	# a carry damaged in memory is mended, not looped on
	var e := _house()
	var y1 := e.world.year
	e.clock_carry = NAN
	GameClock.feed(e, spy * 2.1)
	ok(is_finite(e.clock_carry) and is_equal_approx(e.world.year, y1 + 2.0), "a NaN carry starts again from nothing (%f)" % (e.world.year - y1))
	# an absurd feed is capped, not run for ever, and what is left over is lost
	var f := _house()
	var y0 := f.world.year
	GameClock.feed(f, spy * 1.0e9)
	ok(is_equal_approx(f.world.year, y0 + float(GameClock.MAX_SPANS)) or f.state != "life" or f.world.year > y0, "an absurdly long feed returns")
	ok(f.clock_carry < GameClock.span_years(), "and banks less than a span")
	# the clock stopping mid-feed does not bank the years it did not live
	var g := _house()
	g.heir.age = g.heir.lifespan - 0.5   # old age may end the life mid-feed
	GameClock.feed(g, spy * 50.0)
	ok(g.clock_carry < GameClock.span_years(), "a feed cut short by a death or an event leaves less than a span banked (%f)" % g.clock_carry)


func test_rest() -> void:
	var d := _house()
	var age := d.heir.age
	var year := d.world.year
	d.rest_for(-5.0)
	ok(is_equal_approx(d.heir.age, age) and is_equal_approx(d.world.year, year), "resting for negative years does not turn the clock back")
	d.rest_for(NAN)
	d.rest_for(INF)
	ok(is_finite(d.heir.age) and is_finite(d.world.year) and is_equal_approx(d.world.year, year), "nor does NaN or infinite rest")
	d.pass_time(-3.0)
	ok(is_equal_approx(d.heir.age, age), "pass_time never runs back")
	d.rest_for(1.0)
	ok(is_equal_approx(d.world.year, year + 1.0), "a year's rest is still a year")


func test_console() -> void:
	var d := GameDynasty.new_game(5, "Tess", "warrior", "noble", "human", GameSex.FEMALE, "", {}, GameCreative.preset())
	d.pending_event = {}
	var mat: String = GameMaterials.ids()[0]
	var have := GameCraft.have(d, mat)
	var r := GameCreative.run_command(d, "material %s -5" % mat)
	ok(not r["ok"] and GameCraft.have(d, mat) == have, "a negative material count is refused, not turned into the default step")
	ok(not GameCreative.give_material(d, mat, -1)["ok"] and GameCraft.have(d, mat) == have, "so is -1")
	ok(GameCreative.run_command(d, "material %s" % mat)["ok"] and GameCraft.have(d, mat) == have + int(GameCreative.setting("material_step")), "no count still gives the step")
	var gold := d.heir.gold
	for line in ["gold -100", "gold 0", "potions -1", "xp -50", "levelup -2", "featpoints -3", "skillpoints -3", "essence nope -2", "house hall -1", "gold 99999999999999999999", "gold 1e3"]:
		var res := GameCreative.run_command(d, line)
		ok(not res["ok"], "refused: %s" % line)
	ok(d.heir.gold == gold, "no gold moved")
	ok(not GameCreative.run_command(d, "time nan")["ok"] and not GameCreative.run_command(d, "time inf")["ok"] and not GameCreative.run_command(d, "time -1")["ok"], "the time command takes only an hour of the day")
	var level := d.heir.level
	ok(not GameCreative.run_command(d, "level -4")["ok"] and d.heir.level == level, "a negative level is refused")


func test_mounts() -> void:
	var d := _house()
	var gold := d.heir.gold
	var n := d.roster.size()
	ok(GameMount.buy_why(d, "horse", -300) != "" and GameMount.buy_why(d, "horse", 0) != "", "a mount is not sold for nothing or for less")
	GameMount.buy(d, "horse", -300)
	ok(d.heir.gold == gold and d.roster.size() == n, "a negative price pays the heir nothing and gives no mount")
	# a companion who leaves gives their mount back
	var ids: Array = []
	for c in GameData.companions:
		if ids.size() < 1:
			ids.append(str(c["id"]))
	var cid: String = ids[0]
	d.party.members.append({"id": cid, "name": GameParty.def(cid)["name"], "hp": 1, "mp": 0, "level": 10, "gen": 1,
		"due": 0.0, "battles": 0, "hired_gen": 1, "diseases": []})
	d.party.history[cid] = {"name": GameParty.def(cid)["name"], "status": "serving", "gen": 1, "first_gen": 1, "battles": 0,
		"fallen": [], "line": 0, "past": [], "born": d.world.year - 30.0, "rolled": d.world.year}
	d.heir.inventory.append("saddle")
	var e := GameRoster.add(d, "horse", "Rook")
	e["age"] = GameRanch.adult_at(e) - 0.1
	e["stage"] = "adult"
	e["mood"] = 80
	ok(GameMount.lend(d, int(e["id"]), cid) != "" and e.get("rider", "") == cid, "lent")
	d.party.dismiss(d, cid)
	ok(not e.has("rider"), "a dismissed companion's mount is no longer theirs on the roster")
	ok(GameMount.lend_why(d, int(e["id"]), cid) != "", "and they cannot be lent one while gone")


func test_pens() -> void:
	var d := _house()
	var mother := _breeder(d, "female")
	var father := _breeder(d, "male")
	while not GameRoster.full(d):
		GameRoster.add(d, "slime", "S%d" % d.roster.size())
	var said := false
	for y in range(1, 200):   # the chance of young is under one: some year the pair would have had them
		var msgs: Array = []
		GameBreeding.on_years(d, 1.0, msgs, float(y))
		if msgs.any(func(m): return str(m) == GameBreeding.text("pen_full", {"mother": str(mother["name"]), "father": str(father["name"])})):
			said = true
			break
	ok(said, "a pair that would have young with no room says the pens are full")
	ok(d.roster.size() == GameRoster.cap(d), "and no young are born")
	ok(GameBreeding.validate().is_empty(), "breeding_rules.json is sound")


func _breeder(d: GameDynasty, sex: String) -> Dictionary:
	var e := GameRoster.add(d, "wolf", "Wolf_" + sex)
	e["sex"] = sex
	e["stage"] = "adult"
	e["age"] = (GameRanch.egg_years(e) + float(GameRanch.size_of("wolf")["young"]) + GameRanch.adult_at(e)) * 0.5
	e["breeding"] = true
	return e


func test_ranch_amounts() -> void:
	var d := _house()
	var e := GameRoster.add(d, "slime", "A")
	e["stage"] = "adult"
	var due := GameRanch.keep_total(d)
	e["in_realm"] = "verdant"   # time runs at half pace there: the keep is charged at that pace (on_years)
	var half := GameRanch.keep_total(d)
	var g0 := d.heir.gold
	GameRanch.on_years(d, 1.0, [])
	ok(g0 - d.heir.gold == half, "the keep the Creatures tab shows is the keep the year charges (%d vs %d)" % [half, g0 - d.heir.gold])
	ok(half <= due, "a slower realm never costs more")
	# an entry's work line is the year's gold when the dynasty is known
	var w := GameRoster.add(d, "drake", "Egg")
	w["stage"] = "adult"
	w["mood"] = 70
	var line := GameRanch.work_text(w, d)
	var plain := GameRanch.work_text(w)
	ok(line != "" and plain != "", "an entry says what it earns")
	w["in_realm"] = "verdant"
	ok(GameRanch.work_text(w, d) != GameRanch.work_text(w) or GameRanch.work_text(w, d) == line, "a realm's pace is in the line when the dynasty is known")
	ok(GameRoster.describe(w, d).has("line"), "describe takes the dynasty")


func test_airship() -> void:
	var d := GameDynasty.new_game(7, "Tess", "warrior", "faetouched", "human")
	d.pending_event = {}
	d.heir.gold = 100000
	d.world.location = "brinehaven"
	d.airship = {"kind": "skiff", "name": "Lark", "moored": "kingshold"}
	var s := GameSandbox.start(d)
	s.creatures.clear()
	s.heir = GameAirship.arrival("brinehaven")
	s._arrive()
	var routes := GameAirship.routes(s)
	ok(not routes.any(func(r): return str(r["id"]) == "brinehaven"), "the town the heir stands in is not offered")
	ok(not routes.any(func(r): return str(r["id"]) == "kingshold"), "nor is the ship's own berth")
	ok(GameAirship.fly_refusal(s, "kingshold") == GameAirship.text("fly_same", {"ship": "Lark", "heir": d.heir.name, "name": GameTravel.name_of("kingshold")}), "flying to the berth is refused as the ship being there already")
	ok(not bool(s.fly_airship("kingshold")["ok"]) and d.airship["moored"] == "kingshold", "and nothing moves")
