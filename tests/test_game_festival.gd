## What there is to do at a town's festival (GameFestival): the stands in the square of every town, a turn at each kind, once for an heir, what a place
## brings, the family's round, the word of the next festival, the save, a replay, and the panel.
## Run: godot --headless --path . -s res://tests/test_game_festival.gd
extends SceneTree

const SEED := 77
const HOME := "hearthmere"
const FestivalPanel := preload("res://ui/play/festival_panel.gd")

var checks := 0
var fails := 0


func ok(cond: bool, what: String) -> void:
	checks += 1
	if not cond:
		fails += 1
		print("  FAIL: %s" % what)


func _init() -> void:
	GameData.load_all()
	_run.call_deferred()


func _run() -> void:
	ok(GameFestival.validate().is_empty(), "the data holds together: %s" % str(GameFestival.validate()))
	ok(FestivalArt.validate().is_empty(), "and every sign can be painted")
	for name in ["test_stands", "test_far", "test_use", "test_bout", "test_odds", "test_prizes", "test_cook", "test_tale", "test_stall", "test_family", "test_once", "test_news", "test_goal", "test_map", "test_titles", "test_save", "test_replay", "test_quiet", "test_folk", "test_panel", "test_breaks"]:
		var was := checks
		await call(name)
		ok(checks > was, "%s ran" % name)
	print("festival tests: %d checks, %d failures" % [checks, fails])
	quit(1 if fails > 0 else 0)


func _dyn(seed_value: int = SEED) -> GameDynasty:
	var d := GameDynasty.new_game(seed_value, "Tess", "warrior", "faetouched", "human")
	GameWorldGen.sync(d)
	d.heir.level = 12
	d.heir.gold = 3000
	return d


## The world's clock at `hour` of the first day on which the town keeps its festival (or `before` days before it).
func _when(d: GameDynasty, place: String, hour: float = 18.0, before: int = 0) -> void:
	for i in 40:
		d.world_seconds = float(GameDay.setting("day_seconds")) * (float(i) + fposmod(hour / 24.0 - float(GameDay.setting("start_phase")), 1.0))
		if GameFestival.days_to(d, place) == before:
			return


func _fest(place: String = HOME, seed_value: int = SEED) -> GameDynasty:
	var d := _dyn(seed_value)
	_when(d, place)
	return d


## The same town's festival, `n` rounds of the calendar on: other tells and other dice for the same heir (a world is slow to make).
func _next(d: GameDynasty, n: int = 1) -> void:
	d.world_seconds += float(GameDay.setting("day_seconds")) * 16.0 * float(n)


func _clean(s: String) -> bool:
	return s.strip_edges() != "" and not s.contains("{") and not s.contains("}")


## Plays a whole bout, always the move the tell asks for (`well`) or never it: the last result.
func _play(d: GameDynasty, place: String, act: String, well: bool = true) -> Dictionary:
	var r := {}
	for n in 3:
		var fits := str(GameFestival.tell(d, place, act, n)["fits"])
		var other := str((GameFestival.act_def(act)["moves"] as Array).filter(func(m): return str(m["id"]) != fits)[0]["id"])
		r = GameFestival.act(d, place, act, fits if well else other)
	return r


func test_stands() -> void:
	for place in GameTownLife.towns():
		var d := _fest(str(place))
		var f := GameTownLife.festival_on(d, str(place))
		ok(not f.is_empty(), "%s keeps its festival" % place)
		var row := GameFestival.stands(d)
		ok(row.size() == 5 and str(row[-1]["act"]) == "stall", "%s has room for four things to do and the stall (%d)" % [place, row.size()])
		var fire: Dictionary = GameTownLife.fires(d)[0]
		var taken: Array = [Vector2i(int(fire["x"]), int(fire["z"]))] + GameTownLife.layout(d, str(place))["stalls"]
		for s in row:
			var t := Vector2i(int(s["x"]), int(s["z"]))
			ok(GameTown.at(t.x, t.y).is_empty() and not GameWorldGen.tile(d, t.x, t.y)["water"] and not GameWalls.blocks(t.x, t.y), "on open ground")
			ok(taken.all(func(o): return maxi(absi(t.x - o.x), absi(t.y - o.y)) >= 3), "clear of the others")
			taken.append(t)
		var view := Rect2i(int(fire["x"]) - 14, int(fire["z"]) - 14, 28, 28)
		var things := GameFestival.dressing_in(d, view)
		ok(things.any(func(t): return t["what"] == "table") and things.any(func(t): return t["what"] == "lantern" and t["lit"]), "with tables, and lanterns lit in the evening")
		ok(FestivalArt.items_in(d, view).size() == 5 + things.size() and FestivalArt.props(d, view, Color.WHITE).size() == 7 + things.size(), "drawn from above, and in 2.5D with its bunting")
		ok(str(GameFestival.stands(d)) == str(row), "the same each time")
	var d2 := _dyn()
	ok(GameFestival.stands(d2).is_empty() and GameFestival.dressing_in(d2, Rect2i(-9999, -9999, 20000, 20000)).is_empty(), "and nothing on any other day")


## The nearest town of the far world.
func _far(d: GameDynasty) -> Dictionary:
	for r in range(1, 4):
		for bz in range(-r, r + 1):
			for bx in range(-r, r + 1):
				if maxi(absi(bx), absi(bz)) == r and GameFarPlaces.exists(Vector2i(bx, bz)):
					for p in GameFarPlaces.places_of(d.seed_value, Vector2i(bx, bz)):
						if str(p["type"]) == "town":
							return p
	return {}


func test_far() -> void:
	var d := _dyn()
	var t := _far(d)
	GameFarPlaces.follow(d.seed_value, int(t["x"]), int(t["z"]))
	GameFarPlaces.settle()
	var id := str(t["id"])
	_when(d, id)
	var row := GameFestival.stands(d).filter(func(s): return str(s["place"]) == id)
	ok(row.size() >= 3 and str(row[-1]["act"]) == "stall", "a far town has its stands too (%d)" % row.size())
	var bouts: Array = GameFestival.acts_of(str(GameTownLife.festival_def(id)["id"])).filter(func(a): return str(GameFestival.act_def(a)["kind"]) == "bout")
	var r := _play(d, id, str(bouts[0]))
	ok(bool(r["ok"]) and bool(r["over"]) and _clean(str(r["text"])), "and a turn can be had: %s" % r["text"])
	ok(GameFestival.map_line(d, id).contains("today") and GameFestival.marked(d, id), "and the map says so")
	var back := GameDynasty.from_dict(JSON.parse_string(JSON.stringify(d.to_save())))
	ok(back != null and GameFestival.placed(back, id, str(bouts[0])) >= 0, "and a save keeps it")
	GameFarPlaces.follow(d.seed_value, 0, 0)
	GameFarPlaces.settle()


func test_use() -> void:
	var d := _fest()
	var sb := GameSandbox.start(d)
	for s in GameFestival.stands(d):
		sb.heir = Vector2i(int(s["x"]), int(s["z"]) + 1)
		var hint := GameFestival.hint(d, sb.heir.x, sb.heir.y)
		ok(hint.contains(str(s["name"])) and _clean(hint), "the place line names it: %s" % hint)
		var r := GameFestival.use(d, sb.heir.x, sb.heir.y)
		ok(str(r.get("open", "")) == "festival" and str(r["act"]) == str(s["act"]) and _clean(str(r["text"])), "Use before a stand opens it")
	var fire: Dictionary = GameTownLife.fires(d)[0]
	sb.heir = Vector2i(int(fire["x"]), int(fire["z"]) + 1)
	var u := sb.use()
	if not u.has("who"):   # (nobody of the town stands nearer)
		ok(str(u.get("open", "")) == "festival" and str(u["act"]) == "" and GameTownLife.feasted(d, fire), "and Use at the fire feasts and says what there is to do: %s" % u["text"])
	var named := {}
	for w in GameFestival.folk(d, float(fire["x"]), float(fire["z"]), 20.0):
		if str(w["id"]).ends_with("|stall"):
			named = sb.name_at(float(w["x"]), float(w["z"]))
	ok(str(named.get("kind", "")) == "festival" and not sb.thing_actions(named).is_empty(), "who keeps a stand is named, and can be used: %s" % str(named))
	ok(GameFestival.use(d, 5, 5).is_empty() and GameFestival.hint(d, 5, 5) == "", "nothing away from it")


func test_bout() -> void:
	var d := _fest()
	var p := GameFestival.page(d, HOME, "stone")
	ok(p["options"].size() == 3 and p["lead"].all(func(l): return _clean(l)), "three moves and a tell")
	ok(p["options"].any(func(o): return str(o["note"]).contains("best")) , "and how each suits the heir")
	ok(not bool(GameFestival.act(d, HOME, "stone", "nonsense")["ok"]) and d.festival.is_empty(), "a move that is none is refused, and nothing changes")
	var says := {}
	for n in 3:
		says[GameFestival.tell(d, HOME, "stone", n)["say"]] = true
	ok(says.size() == 3, "no tell comes twice in one turn")
	var dice := d.rng.state
	var r := GameFestival.act(d, HOME, "stone", "heave")
	ok(bool(r["ok"]) and not bool(r["over"]) and _clean(str(r["text"])), "a round: %s" % r["text"])
	ok(GameFestival.page(d, HOME, "stone")["lead"].any(func(l): return str(l).begins_with("Round 2 of 3")), "then the next")
	GameFestival.act(d, HOME, "stone", "heave")
	r = GameFestival.act(d, HOME, "stone", "heave")
	ok(bool(r["over"]) and GameFestival.placed(d, HOME, "stone") >= 0, "and the third is the last: %s" % r["text"])
	ok(d.rng.state == dice, "with none of the dynasty's dice")
	ok(GameFestival.act(d, HOME, "wrestle", "lift")["ok"] == false, "there is no wrestling at this festival")


func test_odds() -> void:
	var d := _fest()
	var f := GameTownLife.festival_on(d, HOME)
	var least := 1.0
	var most := 0.0
	for n in 3:
		var fits := str(GameFestival.tell(d, HOME, "stone", n)["fits"])
		for m in GameFestival.act_def("stone")["moves"]:
			var p := GameFestival.chance(d, HOME, f, "stone", n, str(m["id"]))
			least = minf(least, p)
			most = maxf(most, p)
			if str(m["id"]) == fits:
				var q := p - 0.2 * GameFestival.lean(d.heir, str(m["stat"]))
				ok(is_equal_approx(q, 0.3 + 0.25 + 0.1 + 0.1 * 12.0 / 60.0) or p >= 0.9, "the move that fits is worth more (%s)" % p)
	ok(least >= 0.08 and most <= 0.9 and most - least > 0.2, "a choice matters, and nothing is sure (%s to %s)" % [least, most])
	ok(GameFestival.lean(d.heir, "str") > 0.2 and GameFestival.lean(d.heir, "mag") < -0.2, "a warrior is strong and no scholar")
	# over many festivals: reading the tells pays, and is no certainty
	var sums := {true: 0, false: 0}
	for well in sums:
		var e := _fest()
		for s in 40:
			e.heir.level = 12   # (the prizes would teach them)
			_next(e)
			_play(e, HOME, "stone", well)
			sums[well] += 1 if GameFestival.placed(e, HOME, "stone") == 1 else 0
	ok(sums[true] >= 10 and sums[true] <= 36 and sums[false] < sums[true], "of 40, %d won by reading the tells and %d by not" % [sums[true], sums[false]])


func test_prizes() -> void:
	var seen := {}
	var from := _fest()
	var text := JSON.stringify(from.to_save())
	for s in range(1, 60):
		if seen.size() == 4:
			break
		var d := GameDynasty.from_dict(JSON.parse_string(text))
		d.walked = true
		_next(d, s)
		var gold := d.heir.gold
		var r := _play(d, HOME, "stone", s % 2 == 0)
		var p := GameFestival.placed(d, HOME, "stone")
		if seen.has(p):
			continue
		seen[p] = true
		ok((d.heir.gold > gold) == (p > 0) and _clean(str(r["text"])), "place %d: %s" % [p, r["text"]])
		ok(GameItems.owns(d.heir, "champions_garland") == (p == 1), "the garland is the winner's")
		ok(GameFestival.wins(d) == (1 if p == 1 else 0) and GameFestival.annals(d).size() == (1 if p == 1 else 0), "a win is counted and written down")
		ok(GameTownMemory.deeds(d, HOME).any(func(e): return str(e["k"]) == "fest") == (p == 1), "and the town remembers it")
		if p == 1:
			ok(GameFestival.annals(d).all(func(l): return _clean(l)), "%s" % str(GameFestival.annals(d)))
			ok(GameCasting.blessing(d).is_empty(), "one win is no blessing")
			GameFestival._finish(d, HOME, GameTownLife.festival_on(d, HOME), "dance", 3, [])
			ok(str(GameCasting.blessing(d).get("spell", "")) == "rejuvenation" and int(d.blessing["fights"]) == 2, "two are")
			ok(d.heir.inventory.count("champions_garland") == 1, "and one garland is enough")
	ok(seen.size() == 4, "every place was seen: %s" % str(seen.keys()))


func test_cook() -> void:
	var d := _fest()
	d.heir.inventory = []
	ok(GameFestival.page(d, HOME, "cook")["options"].is_empty() and not bool(GameFestival.act(d, HOME, "cook", "honey_cake")["ok"]), "nothing to bring, nothing to judge")
	d.heir.inventory = ["honey_cake", "honey_cake", "turnips", "iron_sword"]
	ok(GameFestival.dishes(d) == ["honey_cake", "turnips"], "the foods of the pack are the dishes")
	var f := GameTownLife.festival_on(d, HOME)
	ok(GameFestival.dish_chance(d, HOME, f, "cook", "honey_cake") > GameFestival.dish_chance(d, HOME, f, "cook", "turnips"), "a better dish has a better chance")
	var r := GameFestival.act(d, HOME, "cook", "honey_cake")
	ok(bool(r["over"]) and _clean(str(r["text"])) and d.heir.inventory.count("honey_cake") <= 1, "it is eaten: %s" % r["text"])


func test_tale() -> void:
	var d := _fest()
	ok(GameFestival.tales(d, HOME).any(func(t): return t["id"] == "founding"), "a new house can tell of itself")
	d.slain_bosses["ysh"] = 1
	d.heir.battles_won = 20
	d.walked = true
	GameTownMemory.note(d, HOME, "gave")
	d.history.append({"gen": 1, "name": "Old Bram", "level": 20, "age": 71})
	var list := GameFestival.tales(d, HOME)
	ok(list.size() == 4 and list.all(func(t): return _clean(str(t["label"])) and _clean(str(t["line"]))), "an older one has more: %s" % str(list.map(func(t): return t["label"])))
	d.history.clear()
	var r := GameFestival.act(d, HOME, "tale", "boss")
	ok(bool(r["over"]) and _clean(str(r["text"])), "told: %s" % r["text"])


func test_stall() -> void:
	var d := _fest()
	var p := GameFestival.page(d, HOME, "stall")
	ok(p["options"].size() >= 5 and p["options"].all(func(o): return _clean(str(o["label"])) and str(o["note"]) != ""), "it has its wares")
	var price := GameFestival.ware_price(d, "candied_apple")
	for i in 3:
		ok(bool(GameFestival.act(d, HOME, "stall", "candied_apple")["ok"]), "one bought")
	ok(not bool(GameFestival.act(d, HOME, "stall", "candied_apple")["ok"]) and d.heir.gold == 3000 - 3 * price and d.heir.inventory.count("candied_apple") == 3, "three a head and paid for")
	ok(bool(GameFestival.act(d, HOME, "stall", "lucky_ribbon")["ok"]) and not bool(GameFestival.act(d, HOME, "stall", "lucky_ribbon")["ok"]), "one ribbon")
	d.heir.gold = 0
	ok(not bool(GameFestival.act(d, HOME, "stall", "paper_lantern")["ok"]), "and nothing on credit")
	ok(not bool(GameFestival.act(d, HOME, "stall", "mithril_blade")["ok"]), "nor what it does not sell")
	for id in ["candied_apple", "spiced_nuts", "paper_lantern", "lucky_ribbon", "champions_garland"]:
		ok(str(GameItems.item_def(id)["shop"]) == "" and not JSON.stringify(GameShops.data()).contains(id), "%s is sold nowhere else" % id)
	ok(GameItems.sell_price(d, "candied_apple") <= price, "and it is no way to make money")


func _wed(d: GameDynasty) -> void:
	d.heir.age = d.heir.adult_age() + 12.0
	d.found_family(0)
	GameFamilyDrama.begin(d)


func test_family() -> void:
	var d := _dyn()
	_when(d, HOME)
	ok(not bool(GameFestival.act(d, HOME, "family")["ok"]), "nobody to bring yet")
	_wed(d)
	_when(d, HOME)
	var n := GameFestival.family(d).size()
	ok(n >= 2, "(a family of %d)" % n)
	d.heir.life["strain"] = 30.0
	var pairs := GameFamilyDrama.pairs(d)
	var was: Array = pairs.map(func(p): return GameFamilyDrama.bond(d, p[0], p[1]))
	var f := GameTownLife.festival_on(d, HOME)
	var p0 := GameFestival.chance(d, HOME, f, "stone", 0, "roll")
	var r := GameFestival.act(d, HOME, "family")
	ok(bool(r["ok"]) and r["lines"].size() >= n and r["lines"].all(func(l): return _clean(str(l))), "each of them has a line: %s" % str(r["lines"]))
	if GameFamilyDrama.on(d):
		for i in pairs.size():
			ok(GameFamilyDrama.bond(d, pairs[i][0], pairs[i][1]) > int(was[i]) or int(was[i]) >= 100, "the children are closer")
	ok(float(d.heir.life["strain"]) < 30.0, "and it eases the mind")
	ok(GameFestival.chance(d, HOME, f, "stone", 0, "roll") > p0, "and they cheer")
	ok(not bool(GameFestival.act(d, HOME, "family")["ok"]), "once")
	var fire: Dictionary = GameTownLife.fires(d)[0]
	ok(GameFestival.folk(d, float(fire["x"]), float(fire["z"]), 30.0).filter(func(w): return str(w["id"]).contains("|kin")).size() == n, "and they are seen in the crowd")


func test_once() -> void:
	var d := _fest()
	_play(d, HOME, "stone")
	ok(not bool(GameFestival.act(d, HOME, "stone", "heave")["ok"]) and GameFestival.page(d, HOME, "stone")["options"].is_empty(), "one turn each")
	d.gen += 1
	ok(GameFestival.placed(d, HOME, "stone") == -1 and GameFestival.wins(d) == 0, "the next heir may have their own")
	d.gen -= 1
	d.world_seconds += float(GameDay.setting("day_seconds"))
	ok(not bool(GameFestival.act(d, HOME, "dance", "quick")["ok"]) and GameFestival.stands(d).filter(func(s): return s["place"] == HOME).is_empty(), "the day after, the stands are gone")
	_when(d, HOME)
	d.world_seconds += float(GameDay.setting("day_seconds")) * 16.0
	ok(GameFestival.placed(d, HOME, "stone") == -1 and bool(GameFestival.act(d, HOME, "stone", "heave")["ok"]), "and at the next festival all is open again")
	ok(d.festival["at"].size() == 1, "with nothing kept of the last")


func test_news() -> void:
	var d := _dyn()
	var at := GameTravel.anchor_tile(HOME)
	_when(d, HOME, 10.0, 6)
	ok(not GameFestival.soon(d, at, 2).any(func(s): return s["place"] == HOME), "six days off is no news")
	_when(d, HOME, 10.0, 1)
	var line := GameFestival.news(d, at)
	ok(line.contains("tomorrow") and _clean(line), "the day before it is: %s" % line)
	ok(GameFestival.news(d, at) == "", "told once a day")
	ok(GameTownLife.note(d, at) != "" and _clean(GameTownLife.note(d, at)), "and the status near the town has it: %s" % GameTownLife.note(d, at))
	_when(d, HOME, 10.0)
	line = GameFestival.news(d, at + Vector2i(60, 0))
	ok(line.contains("today") and line.contains("60 tiles"), "on the day: %s" % line)
	ok(GameFestival.news(_fest(), at + Vector2i(100000, 0)) == "", "nobody tells of it across the world")
	var e := _dyn()
	e.walked = true
	GameTownMemory.note(e, HOME, "host")
	_when(e, HOME, 10.0, 3)
	line = GameFestival.news(e, at)
	ok(line.contains("by name") and _clean(line) and str(e.festival["guest"]["p"]) == HOME, "a town that likes the family asks them: %s" % line)
	var f := GameTownLife.festival_def(HOME)
	_when(e, HOME)
	var plain := _fest()
	ok(GameFestival.chance(e, HOME, f, "stone", 0, "roll") > GameFestival.chance(plain, HOME, f, "stone", 0, "roll"), "and a guest is cheered on")
	for n in 5:
		e.world_seconds += float(GameDay.setting("day_seconds"))
	ok(GameFestival.news(e, at + Vector2i(100000, 0)) == "", "and no more is said")


func test_goal() -> void:
	var d := _dyn()
	var at := GameTravel.anchor_tile(HOME)
	var has := func() -> Array: return GameGoal.all(d, at + Vector2i(20, 0)).filter(func(g): return str(g["id"]) == "festival")
	_when(d, HOME, 10.0, 5)
	ok(has.call().is_empty(), "no goal five days before")
	_when(d, HOME, 10.0, 1)
	ok(has.call().size() == 1 and str(has.call()[0]["label"]).ends_with("tomorrow") and str(has.call()[0]["label"]).length() <= 60, "the day before: %s" % str(has.call()))
	_when(d, HOME, 10.0)
	var fire: Vector2i = GameTownLife.layout(d, HOME)["fire"]
	ok(has.call().size() == 1 and has.call()[0]["tile"] == fire, "on the day it points at the fire")
	GameTownLife.feast(d, GameTownLife.fires(d)[0])
	ok(has.call().is_empty(), "and once the heir has been, no more")


func test_map() -> void:
	var d := _fest()
	ok(GameFestival.marked(d, HOME) and not GameFestival.marked(d, "ironford") and not GameFestival.marked(d, "elderglade"), "the town that keeps one is marked, no other")
	ok(GameFestival.map_line(d, HOME).contains("today") and GameFestival.map_line(d, "elderglade") == "", "with a line")
	_when(d, HOME, 10.0, 2)
	ok(not GameFestival.marked(d, HOME) and GameFestival.map_line(d, HOME).contains("in 2 days"), "and before it a word: %s" % GameFestival.map_line(d, HOME))


func test_titles() -> void:
	var d := _fest()
	d.festival["wins"] = {"g": d.gen, "n": 3}
	GameTitles.update(d)
	ok("festival_champion" in d.heir.titles and "festival_darling" not in d.heir.titles, "three wins make a champion of the fair")


func test_save() -> void:
	var d := _dyn()
	ok(not d.to_save().has("festival"), "a house that never went saves nothing")
	_when(d, HOME)
	d.walked = true
	_play(d, HOME, "stone")
	GameFestival.act(d, HOME, "dance", "quick")
	GameFestival.act(d, HOME, "stall", "candied_apple")
	GameFestival.news(d, GameTravel.anchor_tile(HOME))
	var back := GameDynasty.from_dict(JSON.parse_string(JSON.stringify(d.to_save())))
	ok(JSON.stringify(back.festival) == JSON.stringify(d.festival) or str(back.festival) == str(d.festival), "all of it comes back: %s / %s" % [back.festival, d.festival])
	var a := GameFestival.act(d, HOME, "dance", "quick")
	var b := GameFestival.act(back, HOME, "dance", "quick")
	ok(str(a["text"]) == str(b["text"]), "a turn half done goes on the same")
	for junk in [null, 5, "x", [], {"at": 3}, {"at": {"nowhere": {}, HOME: 7}}, {"at": {HOME: {"f": "harvest_home", "d": "x", "g": -4, "done": {"stone": 99, "wings": 1}, "run": {"dance": [9, 9], "stone": 1}, "got": {"nothing": 4}}}}, {"wins": {"n": "many"}, "annals": [1, {}, {"p": HOME, "f": "x", "a": "stone"}], "told": "no", "guest": {"p": 4}}]:
		var s := GameFestival.load_state(junk)
		ok(typeof(s) == TYPE_DICTIONARY, "junk is no harm")
		if s.has("at"):
			ok(int(s["at"][HOME]["done"]["stone"]) == 3 and s["at"][HOME]["done"].size() == 1 and s["at"][HOME]["run"]["dance"] == [2, 2], "what is known is kept within bounds")
	var many: Array = []
	for i in 80:
		many.append({"g": 1, "by": "Tess", "f": "harvest_home", "p": HOME, "a": "stone", "y": i})
	var kept: Array = GameFestival.load_state({"annals": many})["annals"]
	ok(kept.size() == 24 and int(kept[-1]["y"]) == 79, "and the list of wins is bounded, the latest kept")


func test_replay() -> void:
	var rec := GameReplay.begin(SEED, "Tess", "warrior", "faetouched", "human", GameSex.MALE, 1)
	ok(not bool(rec.do({"op": "fest", "place": HOME, "act": "stone", "choice": "heave"})["ok"]), "no festival on the first day")
	_when(rec.dynasty, HOME)
	var other := GameDynasty.from_dict(JSON.parse_string(JSON.stringify(rec.dynasty.to_save())))
	for c in [{"op": "fest", "place": HOME, "act": "stone", "choice": "heave"}, {"op": "fest", "place": HOME, "act": "stone", "choice": "roll"}, {"op": "fest", "place": HOME, "act": "tale", "choice": "founding"}]:
		ok(bool(rec.do(c)["ok"]) and bool(GameReplay.apply(other, c)["ok"]), "a turn is a command")
	ok(str(rec.dynasty.festival) == str(other.festival) and rec.dynasty.heir.gold == other.heir.gold, "and comes out the same")
	ok(not bool(GameReplay.apply(other, {"op": "fest", "place": 7, "act": [], "choice": null})["ok"]), "junk is refused")


func test_quiet() -> void:
	var d := _fest()
	var before := JSON.stringify(d.to_save())
	var at := GameTravel.anchor_tile(HOME)
	for act in [""] + GameFestival.acts_of("harvest_home"):
		GameFestival.page(d, HOME, str(act))
	GameFestival.stands(d)
	GameFestival.folk(d, float(at.x), float(at.y), 40.0)
	GameFestival.to_go(d, at)
	GameFestival.map_line(d, HOME)
	ok(JSON.stringify(d.to_save()) == before, "looking changes nothing")


func test_folk() -> void:
	var d := _fest()
	var fire: Dictionary = GameTownLife.fires(d)[0]
	var out := GameFestival.folk(d, float(fire["x"]), float(fire["z"]), 40.0)
	ok(out.filter(func(w): return str(w["job"]).contains("(")).size() == 5, "somebody stands by each stand")
	ok(out.size() > 8, "and there is a crowd (%d)" % out.size())
	for w in out:
		ok(GameTown.at(floori(float(w["x"])), floori(float(w["z"]))).is_empty() and _clean(str(w["job"])), "%s stands in the open" % w["job"])
	ok(GameFestival.folk(_dyn(), float(fire["x"]), float(fire["z"]), 40.0).is_empty(), "nobody on another day")


func test_panel() -> void:
	var d := _fest()
	_wed(d)
	_when(d, HOME)
	d.heir.inventory.append("honey_cake")
	var changed := [0]
	var panel: Control = FestivalPanel.new()
	panel.dynasty = d
	panel.place = HOME
	panel.on_change = func(): changed[0] += 1
	root.add_child(panel)
	await process_frame
	var find := func(nm: String) -> Button: return panel.find_child(nm, true, false) as Button
	ok(find.call("Do_go_stone") != null and find.call("Do_family") != null and find.call("Leave") != null, "the programme lists the acts and the family")
	ok((find.call("Do_go_stone") as Button).custom_minimum_size.y >= 44.0, "a fingertip tall")
	find.call("Do_go_stone").pressed.emit()
	await process_frame
	for i in 3:
		ok(find.call("Do_heave") != null, "the moves are there")
		find.call("Do_heave").pressed.emit()
		await process_frame
	ok(find.call("Do_heave") == null and changed[0] == 3 and GameFestival.placed(d, HOME, "stone") >= 0, "three rounds and the turn is over")
	find.call("Back").pressed.emit()
	await process_frame
	find.call("Do_family").pressed.emit()
	await process_frame
	ok((find.call("Do_family") as Button).disabled and changed[0] == 4, "the family has been round")
	find.call("Leave").pressed.emit()
	await process_frame
	await process_frame
	ok(not is_instance_valid(panel), "and Leave leaves")


func test_breaks() -> void:
	var dat := GameFestival.data()
	var ways := {
		"a chance of one": func(): dat["settings"]["most"] = 1.0,
		"four rounds": func(): dat["settings"]["rounds"] = 4,
		"a third place worth more than the first": func(): dat["settings"]["prize_gold"] = [1, 2, 3],
		"a prize that is no item": func(): dat["settings"]["prize_item"] = "nothing",
		"a blessing that is none": func(): dat["settings"]["bless_spell"] = "fireball",
		"an act of no kind": func(): dat["acts"]["stone"]["kind"] = "nap",
		"two moves on one stat": func(): dat["acts"]["stone"]["moves"][0]["stat"] = "agi",
		"a tell that fits nothing": func(): dat["acts"]["stone"]["tells"][0]["fits"] = "wave",
		"a host of no class": func(): dat["acts"]["stone"]["host"]["class"] = "baker",
		"a festival nobody keeps": func(): dat["festivals"]["may_day"] = dat["festivals"]["harvest_home"],
		"a festival with nothing to do": func(): dat["festivals"].erase("harvest_home"),
		"a land with no colours": func(): dat["lands"].erase("swamp"),
		"an unknown word": func(): dat["text"]["hint"] = "{nobody}",
	}
	for what in ways:
		var keep := JSON.stringify(dat)
		ways[what].call()
		ok(not GameFestival.validate().is_empty(), "found: %s" % what)
		dat.clear()
		dat.merge(JSON.parse_string(keep))
	ok(GameFestival.validate().is_empty(), "and the data is put back")
