## The life of the towns on a calendar (GameTownLife; data/world/town_life.json): market days come round on a fixed day for each town and open stalls in the square
## only by day and in fair weather, at a tenth off; festivals come once in a cycle for each town with a feast fire the heir may feast at once a day (healed, a little XP,
## a gift the first time, the fare free to a family with deeds to its name); the people speak of the family's deeds and call out to the heir, a festival or a market
## day, by hashes (no die of the dynasty's); only the festival flags are saved; and nothing in the rules of a life asks for any of it.
## Run: godot --headless --path . -s res://tests/test_game_town_life.gd
extends SceneTree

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
	test_data()
	test_calendar()
	test_layout()
	test_market()
	test_feast()
	test_deeds()
	test_talk()
	test_sandbox()
	test_save_and_rules()
	print("town life tests: %d checks, %d failures" % [checks, fails])
	quit(1 if fails > 0 else 0)


func _fresh(seed_value: int = 21) -> GameDynasty:
	var d := GameDynasty.new_game(seed_value, "Tess", "warrior", "faetouched", "human")
	d.pending_event = {}
	d.heir.gold = 5000
	d.world.weather_id = "clear"
	return d


## Puts the world clock at an hour on a day (from 2: day 1 starts partway through the morning).
func _at(d: GameDynasty, day: int, hour: float) -> void:
	var start := float(GameDay.setting("start_phase"))
	d.world_seconds = (float(day - 1) + hour / 24.0 - start) * float(GameDay.setting("day_seconds")) + 0.01
	d.world.weather_id = "clear"


func _market_day_of(place: String) -> int:
	var day := 2
	while not GameTownLife.market_today(_fresh_at(day), place):
		day += 1
	return day


func _fresh_at(day: int) -> GameDynasty:
	var d := _fresh()
	_at(d, day, 12.0)
	return d


func _festival_day_of(place: String) -> int:
	return int(GameTownLife.festival_def(place)["day"])


func test_data() -> void:
	ok(GameTownLife.validate().is_empty(), "town_life.json is sound: %s" % str(GameTownLife.validate()))
	ok(GameTownLife.towns() == GameTown.towns() or GameTownLife.towns().size() == GameTown.towns().size(), "every town has a calendar (%d)" % GameTownLife.towns().size())
	var saved := GameTownLife._cache
	var broken := func(edit: Callable) -> bool:
		GameTownLife._cache = saved.duplicate(true)
		edit.call(GameTownLife._cache)
		var found := not GameTownLife.validate().is_empty()
		GameTownLife._cache = saved
		return found
	ok(broken.call(func(c): c["towns"]["ironford"]["festival"]["day"] = c["towns"]["hearthmere"]["festival"]["day"]), "two festivals on one day are refused")
	ok(broken.call(func(c): c["towns"]["ironford"]["market_day"] = c["towns"]["kingshold"]["market_day"]), "two markets on one day are refused")
	ok(broken.call(func(c): c["towns"]["ironford"]["market_day"] = 9), "a market day outside the market week is refused")
	ok(broken.call(func(c): c["deeds"][0]["rule"] = {"nonsense": 1}), "a deed with a rule nothing reads is refused")
	ok(broken.call(func(c): c["deeds"][0]["say"] = ["only one {heir}"]), "a deed with one line to say is refused")
	ok(broken.call(func(c): c["deeds"][1]["call"] = ["Hello {nobody}"]), "a line with a word nothing gives is refused")
	ok(broken.call(func(c): c["towns"]["hearthmere"]["festival"]["gift"] = "no_such_item"), "a gift that is no item is refused")
	ok(broken.call(func(c): c["festival_lines"].erase("forgefire")), "a festival without lines is refused")
	ok(broken.call(func(c): c["settings"]["discount"] = 1.5), "a market that charges more is refused")
	ok(GameTownLife.validate().is_empty(), "(and the data is whole again)")


func test_calendar() -> void:
	# one market a day somewhere, each town's every `market_every` days
	var every := int(GameTownLife.setting("market_every"))
	for day in range(2, 2 + 3 * every):
		var d := _fresh_at(day)
		var n := 0
		for place in GameTownLife.towns():
			if GameTownLife.market_today(d, str(place)):
				n += 1
				ok(GameTownLife.market_today(_fresh_at(day + every), str(place)), "%s: the market comes round again %d days later" % [place, every])
		ok(n == 1, "day %d: exactly one town holds its market (%d)" % [day, n])
	# a festival once in the cycle for each town, from its hour on
	var cycle := int(GameTownLife.setting("festival_cycle"))
	for place in GameTownLife.towns():
		var days := 0
		for day in range(2, 2 + cycle):
			var d := _fresh_at(day)
			_at(d, day, 20.0)
			if not GameTownLife.festival_on(d, str(place)).is_empty():
				days += 1
				ok(day % cycle == _festival_day_of(str(place)) % cycle or (day - 1) % cycle + 1 == _festival_day_of(str(place)), "%s: the festival is on its day of the cycle" % place)
				_at(d, day, 6.0)
				ok(GameTownLife.festival_on(d, str(place)).is_empty(), "%s: and not before its hour" % place)
		ok(days == 1, "%s keeps one festival in a cycle (%d)" % [place, days])
	var d2 := _fresh_at(2)
	var nm := GameTownLife.next_market_day(d2, "hearthmere")
	ok(nm >= 2 and GameTownLife.market_today(_fresh_at(nm), "hearthmere"), "the next market day of a town is a market day (%d)" % nm)
	# day 1, the start of every life, has neither a market nor a festival at the start town
	var d1 := _fresh()
	ok(not GameTownLife.market_today(d1, "hearthmere") and GameTownLife.festival_on(d1, "hearthmere").is_empty(), "the first day in the starting town has neither")


func test_layout() -> void:
	var d := _fresh()
	for place in GameTownLife.towns():
		var lay := GameTownLife.layout(d, str(place))
		var a := GameWorldGen.anchor(str(place))
		ok((lay["fire"] as Vector2i).x >= 0 and (lay["stalls"] as Array).size() == int(GameTownLife.setting("stalls")), "%s: a fire and %d stalls" % [place, int(GameTownLife.setting("stalls"))])
		var all: Array = [lay["fire"]] + lay["stalls"]
		var good := true
		for i in all.size():
			var t: Vector2i = all[i]
			if not GameTownLife._tile_ok(d, t.x, t.y) or maxi(absi(t.x - int(a["x"])), absi(t.y - int(a["z"]))) > int(GameTownLife.setting("ring_max")):
				good = false
			for j in range(i + 1, all.size()):
				if maxi(absi(t.x - all[j].x), absi(t.y - all[j].y)) < int(GameTownLife.setting("spacing")):
					good = false
			for b in GameTown.buildings(str(place)):
				if maxi(absi(t.x - b["door"].x), absi(t.y - b["door"].y)) <= int(GameTownLife.setting("door_clear")):
					good = false
		ok(good, "%s: every spot is open ground in the square, off the doors and apart" % place)
		ok(GameTownLife.layout(d, str(place)) == lay and GameTownLife.layout(_fresh(), str(place)) == lay, "%s: the same seed puts them in the same places" % place)
	ok(GameTownLife.layout(_fresh(5), "hearthmere") != GameTownLife.layout(d, "hearthmere") or GameTownLife.layout(_fresh(6), "hearthmere") != GameTownLife.layout(d, "hearthmere"), "another seed lays the square out otherwise")


func test_market() -> void:
	var day := _market_day_of("ironford")
	var d := _fresh_at(day)
	_at(d, day, 12.0)
	var rng_before := d.rng.state
	var open := GameTownLife.stalls(d)
	ok(open.size() == int(GameTownLife.setting("stalls")) and open.all(func(s): return str(s["place"]) == "ironford" and str(s["id"]).begins_with("market:ironford:")), "on Ironford's market day its stalls are open at noon (%d)" % open.size())
	_at(d, day, 3.0)
	ok(GameTownLife.stalls(d).is_empty(), "and shut at night")
	_at(d, day, 12.0)
	d.world.weather_id = "storm"
	ok(GameTownLife.stalls(d).is_empty(), "and in a storm")
	d.world.weather_id = "clear"
	_at(d, day + 1, 12.0)
	ok(GameTownLife.stalls(d).filter(func(s): return s["place"] == "ironford").is_empty(), "and on the next day")
	_at(d, day, 12.0)
	ok(d.rng.state == rng_before, "no die of the dynasty's is drawn")
	# a stall is a trader the merchant's panel can deal with, a tenth cheaper
	var lm: Dictionary = open[0]
	ok(GameWildsTrade.is_trader(lm), "a market stall is a trader")
	var wares := GameWildsTrade.wares(d, lm)
	ok(not wares.is_empty(), "with wares (%d)" % wares.size())
	var plain := lm.duplicate()
	plain["id"] = "site:plain"
	var cheaper := true
	for w in wares:
		var usual := GameWildsTrade.price_of(d, str(w["id"]))
		if str(w["key"]).begins_with("item:") and int(w["price"]) != GameTownLife.market_price(lm, usual):
			cheaper = false
		if str(w["key"]).begins_with("item:") and int(w["price"]) > usual:
			cheaper = false
	ok(cheaper, "each costs the discount's share of the usual price")
	ok(GameTownLife.market_price(plain, 100) == 100 and GameTownLife.market_price(lm, 100) == 90 and GameTownLife.market_price(lm, 1) == 1, "any other trader's price is untouched and a price never falls below 1")
	var gold := d.heir.gold
	var first: Dictionary = wares[0]
	var line := GameWildsTrade.buy(d, lm, str(first["key"]))
	ok(d.heir.gold == gold - int(first["price"]) and line != "", "buying pays the market price: %s" % line)
	# the hint, the nearest stall, and the use
	var s: Dictionary = open[0]
	ok(GameTownLife.stall_near(d, int(s["x"]), int(s["z"])) == s and GameTownLife.hint(d, int(s["x"]), int(s["z"])).contains("Market day"), "beside a stall the hint says so")
	ok(GameTownLife.stall_near(d, int(s["x"]) + 12, int(s["z"])).is_empty(), "and far from one it does not")
	ok(GameTownLife.stalls_in(d, Rect2i(int(s["x"]) - 1, int(s["z"]) - 1, 3, 3)).size() >= 1, "stalls in a rect are found")
	ok(GameTownLife.note(d, Vector2i(int(GameWorldGen.anchor("ironford")["x"]), int(GameWorldGen.anchor("ironford")["z"]))).contains("Market day"), "near the town the status names its market day")
	ok(GameTownLife.note(d, Vector2i(5, 5)) == "", "far from any town it says nothing")


func _festival_world(place: String) -> GameDynasty:
	var d := _fresh()
	_at(d, _festival_day_of(place) + 16, 19.0)   # a festival day of a later cycle: the day number is a cycle on
	return d


func test_feast() -> void:
	var place := "kingshold"
	var d := _festival_world(place)
	ok(not GameTownLife.festival_on(d, place).is_empty(), "the festival is on in the evening of its day")
	var fires := GameTownLife.fires(d)
	ok(fires.size() == 1 and str(fires[0]["place"]) == place and bool(fires[0]["lit"]), "one fire burns, in Kingshold's square, lit at evening")
	var fire: Dictionary = fires[0]
	ok(GameTownLife.fire_near(d, int(fire["x"]), int(fire["z"])) == fire and GameTownLife.hint(d, int(fire["x"]), int(fire["z"])).contains("Crown Night"), "beside it the hint names the festival")
	ok(GameTownLife.squares_in_bunting(d).size() == 1, "and the square is hung with bunting")
	# wounded, paid, healed
	var gold := d.heir.gold
	d.heir.hp = 1
	var level := d.heir.level
	var xp := d.heir.xp
	var rng_before := d.rng.state
	var r := GameTownLife.feast(d, fire)
	ok(bool(r["ok"]) and d.heir.hp == d.heir.max_hp(), "the feast heals: %s" % str(r["text"]))
	ok(d.heir.gold == gold - maxi(1, int(round(float(GameTownLife.setting("feast_gold")) * GameData.enemy_scale(d.gen)))), "and costs the fare")
	ok(d.heir.xp > xp or d.heir.level > level, "and gives a little XP")
	ok(d.heir.inventory.has("lucky_charm"), "the first time of all a gift is pressed on the heir")
	ok(d.rng.state == rng_before, "no die is drawn")
	var again := GameTownLife.feast(d, fire)
	ok(not bool(again["ok"]) and GameTownLife.feasted(d, fire), "a second feast the same day is refused: %s" % str(again["text"]))
	ok(GameTownLife.hint(d, int(fire["x"]), int(fire["z"])).contains("has feasted"), "the hint says so")
	# the next cycle: a new feast, no second gift
	var e := _festival_world(place)
	e.flags = d.flags.duplicate()
	_at(e, _festival_day_of(place) + 32, 19.0)
	e.heir.gold = 5000
	var items := e.heir.inventory.size()
	var r2 := GameTownLife.feast(e, GameTownLife.fires(e)[0])
	ok(bool(r2["ok"]) and e.heir.inventory.size() == items, "a feast in a later cycle is open again, and the gift is not given twice")
	# poor
	var p := _festival_world(place)
	p.heir.gold = 0
	var rp := GameTownLife.feast(p, GameTownLife.fires(p)[0])
	ok(not bool(rp["ok"]) and p.heir.gold == 0 and not p.flags.keys().any(func(k): return str(k).begins_with("fest_")), "a heir who cannot pay the fare does not feast and nothing is marked: %s" % str(rp["text"]))
	# free for a house of deeds
	var g := _festival_world(place)
	g.heir.gold = 100000
	g.heir.level = 40
	g.gen = 9
	g.built = {"1,1,1": "wall"}
	g.roster = [{}, {}, {}]
	ok(GameTownLife.renown(g) >= int(GameTownLife.setting("honour_deeds")), "(a house with deeds: %s)" % str(GameTownLife.deeds(g)))
	var before := g.heir.gold
	var rf := GameTownLife.feast(g, GameTownLife.fires(g)[0])
	ok(bool(rf["ok"]) and g.heir.gold == before and str(rf["text"]).contains("will not hear of a fare"), "the town takes no fare from one with deeds to their name: %s" % str(rf["text"]))
	# before the hour and off the day there is no fire
	_at(d, _festival_day_of(place) + 16, 5.0)
	ok(GameTownLife.fires(d).is_empty(), "no fire before the festival's hour")
	_at(d, _festival_day_of(place) + 17, 19.0)
	ok(GameTownLife.fires(d).is_empty() and not bool(GameTownLife.feast(d, fire)["ok"]), "none on the day after, and the feast is refused there")


func test_deeds() -> void:
	var d := _fresh()
	d.heir.gold = 10
	ok(GameTownLife.deeds(d).is_empty() and GameTownLife.renown(d) == 0, "a family with nothing to its name has no deeds")
	d.slain_bosses["grimfang"] = 1
	ok(GameTownLife.deeds(d) == ["slayer"], "a legend slain is a deed: %s" % str(GameTownLife.deeds(d)))
	d.slain_bosses["hollow_king"] = 1
	d.slain_bosses["the_unmade"] = 1
	ok("legend" in GameTownLife.deeds(d), "three is another")
	d.flags["gate_verdant"] = 1
	ok("realm_walker" in GameTownLife.deeds(d) and "warden_friend" not in GameTownLife.deeds(d), "a gate opened is a deed, a warden's errand not yet")
	d.flags["realm_quest_verdant"] = 1
	ok("warden_friend" in GameTownLife.deeds(d), "and then it is")
	d.flags["rift_open"] = 1
	ok("rift" in GameTownLife.deeds(d), "a flag deed")
	d.quests.record["a"] = {"times": 3, "gen": 1}
	ok("errands" in GameTownLife.deeds(d) and "errand_master" not in GameTownLife.deeds(d), "errands done: two")
	d.quests.record["b"] = {"times": 6, "gen": 1}
	ok("errand_master" in GameTownLife.deeds(d), "and eight")
	d.heir.level = 12
	ok("veteran" in GameTownLife.deeds(d) and "champion" not in GameTownLife.deeds(d), "level 12 a veteran")
	d.heir.level = 30
	d.gen = 4
	d.heir.gold = 3000
	d.built = {"0,0,0": "wall"}
	d.roster = [{}, {}, {}]
	ok(GameTownLife.deeds(d).size() == (data_deed_count()), "every deed can be earned: %s" % str(GameTownLife.deeds(d)))
	# the order is the data's, and it is a pure function of the state
	ok(GameTownLife.deeds(d) == GameTownLife.deeds(d), "the same state, the same deeds")


func data_deed_count() -> int:
	return (GameTownLife.data()["deeds"] as Array).size()


func _person(place: String = "hearthmere", id: String = "p1") -> Dictionary:
	return {"id": id, "job_id": "farmer", "job": "Farmer", "work": "farm", "race": "human", "class": "warrior", "scale": 1.0, "creature": "", "place": place, "gate": "", "asleep": false, "x": 0.0, "z": 0.0}


func test_talk() -> void:
	var d := _fresh_at(2)   # day 2 is neither a festival nor Hearthmere's market day
	d.heir.gold = 10   # (a purse of 3000 is a deed)
	var who := _person()
	ok(GameTownLife.say(d, who, 12345) == "" and GameTownLife.call_line(d, who, 2) == "", "a family with no deeds on an ordinary day is told nothing special")
	var plain := str(GameTalk.talk(d, who, 12.0)["bare"])
	# a deed: found a hash that speaks of it
	d.slain_bosses["grimfang"] = 1
	var said := ""
	for h in 200:
		said = GameTownLife.say(d, who, h)
		if said != "":
			break
	ok(said != "" and said in (GameTownLife.deed_def("slayer")["say"] as Array).map(func(l): return str(l).format({"heir": d.heir.name, "house": d.dynasty_name, "town": "Hearthmere", "festival": ""})), "a person speaks of the deed: %s" % said)
	ok(GameTownLife.say(d, who, 7) == GameTownLife.say(d, who, 7), "the same hash, the same words")
	var spoke := 0
	var tried := 0
	for k in 60:
		var w := _person("hearthmere", "p%d" % k)
		tried += 1
		if str(GameTalk.talk(d, w, 12.0)["bare"]).contains("legend"):
			spoke += 1
	ok(spoke > 5 and spoke < tried, "through GameTalk.talk some of the people mention it, not all (%d of %d)" % [spoke, tried])
	var bare_house := _fresh_at(2)
	bare_house.heir.gold = 10
	ok(str(GameTalk.talk(bare_house, who, 12.0)["bare"]) == plain, "a family without deeds is told what it always was")
	var called := 0
	for k in 80:
		if GameTownLife.call_line(d, _person("hearthmere", "q%d" % k), 2) != "":
			called += 1
	ok(called > 10 and called < 80, "some call out to the heir about it first (%d of 80)" % called)
	# a monster, a sleeper and a place with no calendar get nothing
	var monster := _person()
	monster["creature"] = "goblin"
	var sleeper := _person()
	sleeper["asleep"] = true
	ok(GameTownLife.say(d, monster, 1).is_empty() and GameTownLife.say(d, sleeper, 1).is_empty() and GameTownLife.say(d, _person("nowhere"), 1).is_empty(), "no word to a monster, a sleeper or someone outside the towns")
	# a festival speaks of itself, to every talker, and calls out
	var f := _festival_world("brinehaven")
	var fw := _person("brinehaven")
	ok(GameTownLife.say(f, fw, 3).contains("Tide Blessing") or GameTownLife.say(f, fw, 3).contains("ribbon"), "on a festival day the talk is of the festival: %s" % GameTownLife.say(f, fw, 3))
	ok(GameTownLife.call_line(f, fw, 5) != "", "and they call out about it")
	ok(str(GameTalk.talk(f, fw, 20.0)["bare"]).contains(GameTownLife.say(f, fw, GameTalk._h([f.seed_value, "say", "p1", GameDay.day_number(f), int(floor(20.0 / float(GameTalk.setting("hour_block"))))] + ["town"]))), "GameTalk adds it to what the person says")
	# a market day mentions the market
	var m := _fresh_at(_market_day_of("hearthmere"))
	var mentions := 0
	for h in range(0, 400, 7):
		if GameTownLife.say(m, _person(), h).contains("arket") or GameTownLife.say(m, _person(), h).contains("stalls"):
			mentions += 1
	ok(mentions > 5, "on a market day some talk is of the market (%d)" % mentions)
	ok(GameTownLife.call_line(m, _person(), 3).contains("arket") or GameTownLife.call_line(m, _person(), 3).contains("stalls") or GameTownLife.call_line(m, _person(), 3) != "", "and they call out")


func test_sandbox() -> void:
	# use at a market stall opens the merchant; at a feast fire feasts; a hint on the place line
	var day := _market_day_of("hearthmere")
	var d := _fresh_at(day)
	var stall: Dictionary = GameTownLife.stalls(d)[0]
	var s := GameSandbox.start(d)
	s.creatures.clear()
	s.heir = Vector2i(int(stall["x"]), int(stall["z"]) + 1)
	ok(s.place_line().contains("Market day"), "the place line says a stall is here: %s" % s.place_line())
	var u := s.use()
	ok(str(u.get("open", "")) == "merchant" and str(u["landmark"]["id"]).begins_with("market:hearthmere:"), "Use at a market stall opens its trader")
	ok(s.name_at(float(stall["x"]) + 0.5, float(stall["z"]) + 0.5).get("name", "") == GameTownLife.text("trader") or not s.name_at(float(stall["x"]) + 0.5, float(stall["z"]) + 0.5).is_empty(), "the stall's trader can be named")
	var f := _festival_world("hearthmere")
	var fire: Dictionary = GameTownLife.fires(f)[0]
	var s2 := GameSandbox.start(f)
	s2.creatures.clear()
	s2.heir = Vector2i(int(fire["x"]) + 1, int(fire["z"]))
	f.heir.hp = 1
	var u2 := s2.use()
	ok(bool(u2["ok"]) and f.heir.hp == f.heir.max_hp() and str(u2["text"]).contains("Harvest Home"), "Use at the feast fire feasts: %s" % str(u2["text"]))
	ok(not bool(s2.use()["ok"]), "and once a day")


func test_save_and_rules() -> void:
	var d := _festival_world("ironford")
	var before := d.to_dict().duplicate(true)
	GameTownLife.stalls(d)
	GameTownLife.deeds(d)
	GameTownLife.note(d, Vector2i(10, 10))
	ok(d.to_dict() == before, "looking at the calendar changes nothing that is saved")
	GameTownLife.feast(d, GameTownLife.fires(d)[0])
	var flags := d.flags.keys().filter(func(k): return str(k).begins_with("fest_"))
	ok(flags.size() == 2, "feasting sets two story flags, the day's and the gift's: %s" % str(flags))
	var back := GameDynasty.from_dict(JSON.parse_string(JSON.stringify(d.to_dict())))
	ok(back.flags.keys().filter(func(k): return str(k).begins_with("fest_")).size() == 2, "and they come back after a save and load")
	var old := d.to_dict()
	old["flags"] = {}
	ok(GameDynasty.from_dict(old).flags.is_empty(), "an old save has none and can feast again")
	# nothing in the rules of a life asks for any of it (the airship validator only reads the stalls' places, GameFarLife is the far towns' part of it, GameFestival what there is to do on the day, and GameFestivalWalk who comes)
	var offenders: Array = []
	for f in DirAccess.get_files_at("res://core/game/"):
		if f.get_extension() != "gd" or f in ["game_town_life.gd", "game_sandbox.gd", "game_talk.gd", "game_wilds_trade.gd", "game_airship.gd", "game_far_life.gd", "game_festival.gd", "game_festival_walk.gd"]:
			continue
		var src := FileAccess.get_file_as_string("res://core/game/" + f)
		if f == "game_works_yard.gd":   # (where a granary is drawn: it keeps off the stalls' places, and may ask for nothing else)
			src = src.replace("GameTownLife.layout(", "")
		if src.contains("GameTownLife"):
			offenders.append(f)
	ok(offenders.is_empty(), "no rule of a life asks for the town's calendar: %s" % str(offenders))
	var bot := GameDynasty.new_game(33, "Bot", "warrior", "faetouched", "human")
	GameBot.live_life(bot)
	ok(not bot.flags.keys().any(func(k): return str(k).begins_with("fest_")), "a life played by the autopilot never feasts")
