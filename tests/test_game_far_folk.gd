## The people of the far world's towns (GameFarFolk, GameVillagers): every house has its residents and every service its keeper, of the races of
## the town and its land; they go to work and home again on ground they can walk; they speak of their own town by its name, never of the
## trials by the home towns, and hear of the family only once it has a name; those who know the ways chart the nearest place; where the far
## world is made ahead of need nobody waits for them; a town let go is forgotten and comes back the same; and the data checks.
## Run: godot --headless --path . -s res://tests/test_game_far_folk.gd
extends SceneTree

const SEED := 7

var fails := 0
var checks := 0
var towns: Array = []


func ok(cond: bool, what: String) -> void:
	checks += 1
	if not cond:
		fails += 1
		print("FAIL: ", what)


func _init() -> void:
	GameData.load_all()
	test_data()
	var d := _dyn()
	towns = _find_towns()
	ok(towns.size() == 2, "(two far towns to look at)")
	for t in towns:
		test_people(d, t)
		test_day(d, t)
		test_words(d, t)
	test_ways(d, towns[0])
	test_deeds(towns[0])
	test_ahead(d, towns[0])
	test_let_go(d, towns[0])
	print("far folk tests: %d checks, %d failures" % [checks, fails])
	quit(1 if fails > 0 else 0)


func _dyn() -> GameDynasty:
	var d := GameDynasty.new_game(SEED, "Tess", "warrior", "faetouched", "human")
	d.pending_event = {}
	return d


## Two far towns copied from different home towns.
func _find_towns() -> Array:
	var out: Array = []
	for i in 400:
		for p in GameFarPlaces.places_of(SEED, Vector2i(-20 + i % 20, -20 + i / 20)):
			if str(p["type"]) == "town" and (out.is_empty() or str(out[0]["archetype"]) != str(p["archetype"])):
				out.append(p)
				if out.size() == 2:
					return out
	return out


func _go(d: GameDynasty, t: Dictionary) -> void:
	GameFarPlaces.follow(d.seed_value, int(t["x"]), int(t["z"]))


func _who(t: Dictionary, job: String) -> Dictionary:
	return {"id": "%s/x:0" % t["id"], "job_id": job, "job": job.capitalize(), "work": "", "race": "human", "class": "warrior", "scale": 1.0, "creature": "", "place": str(t["id"]), "gate": "", "x": 0.0, "z": 0.0, "asleep": false}


func test_data() -> void:
	ok(GameFarFolk.validate().is_empty(), "the shipped data passes: %s" % str(GameFarFolk.validate()))
	ok(GameTalk.validate().is_empty(), "and the words: %s" % str(GameTalk.validate()))
	var dat := GameFarFolk.data()
	for bad in [["races", {}], ["races", (dat["races"] as Dictionary).merged({"plains": ["giraffe"]}, true)], ["asks", ["juggler"]], ["deeds", ["napped"]], ["deeds_from", 0]]:
		var was: Variant = dat[bad[0]]
		dat[bad[0]] = bad[1]
		ok(not (GameFarFolk.validate() + GameTownLife.validate()).is_empty(), "%s %s is caught" % [bad[0], str(bad[1]).left(40)])
		dat[bad[0]] = was
	ok((GameFarFolk.validate() + GameTownLife.validate()).is_empty(), "(as it was)")


func test_people(d: GameDynasty, t: Dictionary) -> void:
	_go(d, t)
	var id := str(t["id"])
	var races := GameFarFolk.races(id)
	var seen := {}
	var homes := 0
	for b in GameTown.buildings(id):
		var who := GameVillagers.residents(b)
		if str(b["kind"]) in ["family", "board"]:
			ok(who.is_empty(), "nobody lives in a %s" % b["kind"])
			continue
		ok(not who.is_empty(), "%s has its people" % b["id"])
		for r in who:
			ok(not seen.has(r["id"]), "%s is one person" % r["id"])
			seen[r["id"]] = true
			if str(b["kind"]) == "house":
				homes += 1
				ok(str(r["creature"]) != "" or str(r["race"]) in races or str(r["race"]) == "halfling", "a %s of %s" % [r["race"], races])
	ok(homes >= 10, "%s has %d people in its houses" % [t["name"], homes])


func test_day(d: GameDynasty, t: Dictionary) -> void:
	_go(d, t)
	var trips := 0
	var out := {}
	for b in GameTown.buildings(str(t["id"])):
		if str(b["kind"]) != "house":
			continue
		for i in GameVillagers.residents(b).size():
			var trip := GameVillagers.trip_of(d, b, i)
			if trip.is_empty():
				ok(GameVillagers.present(d, b, i, 12.0), "who has nowhere to go is at home")
				continue
			trips += 1
			ok(float(trip["leave"]) >= 5.0 and float(trip["back"]) < 24.0, "out after dawn and home by night")
			ok(GameVillagers.present(d, b, i, 2.0) and GameVillagers.outside(d, b, i, 2.0).is_empty(), "in bed at two")
			ok(not GameVillagers.present(d, b, i, float(trip["leave"]) + 0.05), "gone when they leave")
			var clear := (trip["path"] as Array).all(func(p): return not GameTown.blocks(floori(p.x), floori(p.y)) and not GameWalls.blocks(floori(p.x), floori(p.y)))
			ok(clear, "through no wall")
	ok(trips >= 8, "%d of %s have a day out" % [trips, t["name"]])
	for w in GameVillagers.walkers_near(d, float(t["x"]), float(t["z"]), 60.0, 12.0):
		if str(w["gate"]) == "":
			out[str(w["id"])] = w
	ok(out.size() >= 3, "%d of them about at noon" % out.size())
	ok(GameVillagers.walkers_near(d, float(t["x"]), float(t["z"]), 60.0, 2.0).all(func(w): return str(w["gate"]) != ""), "and only the watch by night")
	for w in out.values():
		var by := GameTalk.nearby(d, float(w["x"]), float(w["z"]), 12.0, 2.0, 3.0)
		ok(by.any(func(n): return str(n["id"]) == str(w["id"])), "%s can be spoken to where they stand" % w["job"])
	ok(GameVillagers.walkers_near(d, float(t["x"]) + 4000.0, float(t["z"]), 60.0, 12.0).is_empty(), "nobody out in the wilds")
	if not out.is_empty():
		var w: Dictionary = out.values()[0]
		var near := GameTalk.beside(d, Vector2i(floori(float(w["x"])), floori(float(w["z"]))), 12.0)
		ok(not near.is_empty() and str(near["place"]) == str(t["id"]), "they can be spoken to")
		ok(GameTalk.talk(d, near, 12.0)["ok"], "and answer")


func test_words(d: GameDynasty, t: Dictionary) -> void:
	_go(d, t)
	var groups := {}
	var named := false
	for h in range(0, 400000, 1009):
		var who := _who(t, "farmer")
		var g := GameFarFolk.line_group(d, str(t["id"]), h)
		groups[g] = true
		var line := GameTalk._extra(d, who, "town", h, GameTalk._vals(d, who))
		ok(line != "" and not line.contains("far:") and not line.contains("{"), "of the town: %s" % line)
		named = named or line.contains(str(t["name"]))
	ok(groups.size() == 3 and named, "they speak of three things (%s), by the town's name" % str(groups.keys()))
	ok(GameTalk._extra(d, _who(t, "farmer"), "house", 5, {}) == "", "and know nothing of a house so far away")
	for g in GameWalls.all_gates():
		if str(g["place"]) == str(t["id"]):
			var who := _who(t, "gate_guard")
			who["gate"] = str(g["id"])
			ok(not str(GameTalk._vals(d, who)["dest"]).contains("far:"), "a gate's road goes to a place with a name: %s" % GameTalk._vals(d, who)["dest"])
	for job in ["guard", "tavern", "tavern_hand"]:
		var ids: Array = GameTalk.choices_of(_who(t, job)).map(func(c): return c["id"])
		ok("roads" in ids and "trials" not in ids, "a %s is asked the way, not of trials: %s" % [job, ids])
	var home := _who(t, "guard")
	home["place"] = "hearthmere"
	var home_ids: Array = GameTalk.choices_of(home).map(func(c): return c["id"])
	ok("trials" in home_ids and "roads" not in home_ids, "at home it is as it was")
	ok(not GameTalk.reply(d, _who(t, "tavern"), "news", 12.0)["bare"].is_empty(), "there is news")


func test_ways(d: GameDynasty, t: Dictionary) -> void:
	_go(d, t)
	var who := _who(t, "guard")
	var others := GameFarPlaces.places_of(SEED, GameFarFolk.block_of(str(t["id"]))).size() - 1
	var last := 0.0
	d.far_known = []
	for i in others:
		var p := GameFarFolk.unknown_near(d, str(t["id"]))
		var dist := Vector2(float(p["x"] - t["x"]), float(p["z"] - t["z"])).length()
		var r := GameTalk.reply(d, who, "roads", 12.0)
		ok(r["ok"] and str(r["bare"]).contains(str(p["name"])) and str(r["bare"]).contains("map") and dist >= last, "told of %s" % p["name"])
		var rec := GameFarTravel.record(d, str(p["id"]))
		ok(not rec.is_empty() and int(rec["v"]) == 0, "and it is charted, not visited")
		last = dist
	ok(GameFarFolk.unknown_near(d, str(t["id"])).is_empty() and GameTalk.reply(d, who, "roads", 12.0)["ok"] and d.far_known.size() == others, "then there is nothing more to tell")
	var back := GameDynasty.from_dict(JSON.parse_string(JSON.stringify(d.to_dict())))
	ok(back.far_known.size() == others, "the map is kept in a save")
	d.far_known = []


func test_deeds(t: Dictionary) -> void:
	var d := _dyn()
	_go(d, t)
	ok(GameTownLife._told(d, str(t["id"])).is_empty(), "nobody has heard of a new house")
	ok(GameFarFolk.heard_of(["slayer"]).is_empty() and GameFarFolk.heard_of(["slayer", "errands"]) == ["slayer"], "a name must have grown, and errands at home are not told")
	d.heir.level = 60
	d.slain_bosses = {"a": 1, "b": 1, "c": 1}
	var told := GameTownLife._told(d, str(t["id"]))
	ok(told.size() >= 2 and told.size() <= GameTownLife.deeds(d).size(), "one with deeds is heard of: %s" % str(told))
	for h in range(0, 100000, 997):
		var line := GameTownLife.say(d, _who(t, "farmer"), h)
		ok(not line.contains("far:"), "by names, never by the town's id: %s" % line)


func test_ahead(d: GameDynasty, t: Dictionary) -> void:
	_go(d, t)
	GameFarPlaces.settle()
	GameVillagers.forget(str(t["id"]))
	var was := GameChunkStream.mode
	GameChunkStream.mode = GameChunkStream.Mode.THREADED
	var at := [float(t["x"]), float(t["z"])]
	var us := Time.get_ticks_usec()
	var first := GameVillagers.walkers_near(d, at[0], at[1], 60.0, 12.0)
	us = Time.get_ticks_usec() - us
	ok(first.all(func(w): return str(w["gate"]) != "") and GameVillagers._trips.keys().all(func(k): return not (k as String).contains(str(t["id"]))), "in a window nobody waits for the ways (%d us)" % us)
	var calls := 0
	var worst := 0
	var spent := Time.get_ticks_usec()
	for b in GameTown.buildings(str(t["id"])):
		if str(b["kind"]) == "house":
			for i in GameVillagers.residents(b).size():
				ok(GameVillagers.present(d, b, i, 12.0), "till then they are in")
				var done := false
				while not done:
					var from := Time.get_ticks_usec()
					done = GameVillagers.trip_ahead(d, b, i, int(GameSandbox.data()["view"]["trip_cells_far"]))
					worst = maxi(worst, Time.get_ticks_usec() - from)
					calls += 1
	ok(calls < 1500, "a town is out and about within %d frames" % calls)
	print("(%d frames of %d us, the longest %d us)" % [calls, (Time.get_ticks_usec() - spent) / maxi(1, calls), worst])
	var ahead := GameVillagers.walkers_near(d, at[0], at[1], 60.0, 12.0)
	GameChunkStream.mode = was
	GameVillagers.forget(str(t["id"]))
	ok(ahead.size() > first.size() and JSON.stringify(ahead) == JSON.stringify(GameVillagers.walkers_near(d, at[0], at[1], 60.0, 12.0)), "and it is the day they have anyway (%d)" % ahead.size())


func test_let_go(d: GameDynasty, t: Dictionary) -> void:
	_go(d, t)
	var before := JSON.stringify(GameVillagers.walkers_near(d, float(t["x"]), float(t["z"]), 60.0, 12.0))
	var n := GameVillagers.forgets
	GameFarPlaces.follow(d.seed_value, 320, 320)
	ok(GameTown.buildings(str(t["id"])).is_empty() and GameVillagers.forgets > n, "back home the far town is let go")
	ok(GameVillagers._trips.keys().all(func(k): return not (k as String).contains(str(t["id"]) + "/")) and GameVillagers._households.keys().all(func(k): return not (k as String).begins_with(str(t["id"]) + "/")), "and its people are not kept")
	_go(d, t)
	ok(JSON.stringify(GameVillagers.walkers_near(d, float(t["x"]), float(t["z"]), 60.0, 12.0)) == before, "it comes back the same")
