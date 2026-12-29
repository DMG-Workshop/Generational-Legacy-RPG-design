## What the towns of the far world have of their own (GameFarLife): a market and a festival on the towns' calendar with no leave from anyone, and
## quests on their boards and from their people that lead to what their own roads reach, are told by name, survive a save made far from them, and are
## carried out and paid.
## Run: godot --headless --path . -s res://tests/test_game_far_life.gd
extends SceneTree

const SEED := 77

var checks := 0
var fails := 0


func ok(cond: bool, what: String) -> void:
	checks += 1
	if not cond:
		fails += 1
		print("  FAIL: %s" % what)


func _init() -> void:
	GameData.load_all()
	ok(GameFarLife.validate().is_empty(), "the data holds together: %s" % str(GameFarLife.validate()))
	var d := _dyn()
	var t := _town(d)
	ok(not t.is_empty(), "(a far town with roads to another town and to the wilds)")
	if not t.is_empty():
		for name in ["test_places", "test_calendar", "test_market", "test_festival", "test_board", "test_people", "test_carry", "test_visit", "test_rescue", "test_escort", "test_save", "test_time", "test_ids"]:
			var was := checks
			call(name, t)
			ok(checks > was, "%s ran" % name)
	print("far life tests: %d checks, %d failures" % [checks, fails])
	quit(1 if fails > 0 else 0)


func _dyn(seed_value: int = SEED) -> GameDynasty:
	var d := GameDynasty.new_game(seed_value, "Tess", "warrior", "faetouched", "human")
	GameWorldGen.sync(d)
	d.heir.level = 12
	return d


## The nearest far town whose board can ask for everything.
func _town(d: GameDynasty) -> Dictionary:
	for r in range(1, 4):
		for bz in range(-r, r + 1):
			for bx in range(-r, r + 1):
				if maxi(absi(bx), absi(bz)) == r and GameFarPlaces.exists(Vector2i(bx, bz)):
					for p in GameFarPlaces.places_of(d.seed_value, Vector2i(bx, bz)):
						if str(p["type"]) == "town" and GameFarLife.can_ask(str(p["id"]), "escort") and GameFarLife.wild_places(str(p["id"])).size() >= 2:
							return p
	return {}


func _go(d: GameDynasty, x: int, z: int) -> void:
	GameWorldGen.sync(d)
	GameFarPlaces.follow(d.seed_value, x, z)
	GameFarPlaces.settle()


func _at(d: GameDynasty, t: Dictionary) -> void:
	_go(d, int(t["x"]), int(t["z"]))


## An hour of the clock on, till `when` holds; false when it never does in the days of a festival's cycle and more.
func _until(d: GameDynasty, when: Callable) -> bool:
	for i in 24 * 40:
		if when.call():
			return true
		d.world_seconds += _hour_seconds(d)
	return false


func _hour_seconds(d: GameDynasty) -> float:
	var was := d.world_seconds
	var h := GameDay.hour(d)
	d.world_seconds += 1.0
	var per := fposmod(GameDay.hour(d) - h, 24.0)
	d.world_seconds = was
	return 1.0 / per


## A quest of a kind made as the town's board or one of its people would make it.
func _quest(d: GameDynasty, town: String, type: String, target: String, npc: String = "") -> String:
	return GameNotices.make_id(d, town, 1 if npc == "" else GameNpcQuests.FIRST_SLOT, type, target, 1) + ("" if npc == "" else ":" + npc.replace(":", "~"))


func _somebody(d: GameDynasty, town: String) -> String:
	return str(GameNpcQuests.askers(d, town)[0]["id"])


## Puts a quest in the house's log as taken there.
func _take(d: GameDynasty, id: String) -> Dictionary:
	var e := {"id": id, "progress": 0, "gen": d.gen, "by": d.heir.name}
	d.quests.active.append(e)
	GameErrands.begin(d, GameQuests.def(id), e)
	return e


func _clean(s: String) -> bool:
	return s != "" and not s.contains("far:") and not s.contains("far~") and not s.contains("{") and not s.contains("}")


func test_places(t: Dictionary) -> void:
	var d := _dyn()
	var id := str(t["id"])
	ok(GameFarLife.is_town(id) and not GameFarLife.is_town("hearthmere") and not GameFarLife.is_town("far:1:1:town:99"), "a far town is one, a home town and one that is not there are none")
	ok(GameFarLife.decode(GameFarLife.code(id)) == id and not GameFarLife.code(id).contains(":") and GameFarLife.code("hearthmere") == "hearthmere", "its id is written without colons and read back")
	for p in GameFarLife.around(id):
		ok(str(p["id"]) != id and str(p["group"]) == str(t["group"]), "%s is another place of its block" % p["name"])
	ok(GameFarLife.towns(id).all(func(o): return id in GameFarLife.towns(str(o))), "the roads lead both ways")
	ok(GameQuests.place_name(id) == str(t["name"]) and GameTravel.anchor_tile(id) == Vector2i(int(t["x"]), int(t["z"])), "known by name and place from afar")
	ok(GameFarLife.way_years(id, str(GameFarLife.towns(id)[0])) > 0.0, "a way has a length")
	_go(d, 0, 0)


func test_calendar(t: Dictionary) -> void:
	var d := _dyn()
	var seen := {}
	var lands := {}
	for bz in range(-2, 3):
		for bx in range(-2, 3):
			var days := {}
			for p in GameFarPlaces.places_of(d.seed_value, Vector2i(bx, bz)) if GameFarPlaces.exists(Vector2i(bx, bz)) else []:
				if str(p["type"]) != "town":
					continue
				var f := GameFarLife.festival(str(p["id"]))
				ok(not f.is_empty() and int(f["day"]) >= 1 and int(f["day"]) <= int(GameTownLife.setting("festival_cycle")), "%s keeps %s" % [p["name"], f.get("name", "")])
				ok(str(GameFarLife.festival_lines(str(f["id"]))["land"]) == str(p["biome"]), "one of its land")
				ok(not days.has(f["day"]), "on another day than its neighbours")
				days[f["day"]] = true
				seen[f["id"]] = true
				lands[p["biome"]] = true
	ok(seen.size() >= lands.size() and seen.size() >= 4, "%d festivals in %d lands" % [seen.size(), lands.size()])
	_at(d, t)
	var id := str(t["id"])
	for i in 20:
		var n := GameFarLife.days_to(d, id)
		ok(_clean(GameFarLife.calendar_line(d, id)), "the board says when: %s" % GameFarLife.calendar_line(d, id))
		ok((n["market"] == 0) == GameTownLife.market_today(d, id), "the days to the market are right")
		if n["festival"] == 0 and GameDay.hour(d) >= float(GameTownLife.setting("from")):
			ok(not GameTownLife.festival_on(d, id).is_empty(), "and to the festival")
		d.world_seconds += _hour_seconds(d) * 24.0
	ok(GameFarLife.calendar_line(d, "hearthmere") == "", "a home town's board says nothing new")
	var lines := {}
	for h in 400:
		var l := GameFarLife.soon(d, id, h * 37, {"heir": "Tess", "town": str(t["name"]), "house": "Vale"})
		if l != "":
			lines[l] = true
			ok(_clean(l), "a word on the days to come: %s" % l)
	ok(not lines.is_empty() or GameFarLife.days_to(d, id)["market"] == 0, "its people speak of it")


func test_market(t: Dictionary) -> void:
	var d := _dyn()
	var id := str(t["id"])
	_go(d, 0, 0)
	ok(not GameTownLife.markets(d).has(id), "far from it nothing is worked out")
	_at(d, t)
	ok(GameTownLife.markets(d).count(id) == 1, "by it, it has its days")
	ok(_until(d, func(): return GameTownLife.market_open(d, id)), "a market opens there, with no leave from anyone")
	var st := GameTownLife.stalls(d).filter(func(s): return str(s["place"]) == id)
	ok(st.size() == int(GameFarLife.setting("stalls")), "of its own stalls (%d)" % st.size())
	for s in st:
		ok(not GameWildsTrade.wares(d, s).is_empty(), "with wares")
		ok(not GameWorldGen.tile(d, int(s["x"]), int(s["z"]))["water"] and not GameTown.blocks(int(s["x"]), int(s["z"])), "on open ground")
	ok(GameTownLife.note(d, Vector2i(int(t["x"]), int(t["z"]))).contains(str(t["name"])), "and the status says so")


func test_festival(t: Dictionary) -> void:
	var d := _dyn()
	var id := str(t["id"])
	_at(d, t)
	ok(_until(d, func(): return not GameTownLife.festival_on(d, id).is_empty()), "its festival comes round")
	var fires := GameTownLife.fires(d).filter(func(f): return str(f["place"]) == id)
	ok(fires.size() == 1, "with a feast fire")
	if fires.is_empty():
		return
	ok(GameTownLife.squares_in_bunting(d).any(func(s): return str(s["place"]) == id), "and bunting")
	d.heir.gold = 5000
	var r := GameTownLife.feast(d, fires[0])
	ok(bool(r["ok"]) and _clean(str(r["text"])), "the heir feasts: %s" % r["text"])
	ok(d.flags.keys().any(func(k): return str(k).begins_with("fest_gift_far_")), "and has its gift")
	ok(not bool(GameTownLife.feast(d, fires[0])["ok"]), "once")
	var who := {"id": _somebody(d, id), "place": id, "creature": "", "asleep": false}
	ok(_clean(GameTownLife.say(d, who, 12345)) and _clean(GameTownLife.call_line(d, who, 3)), "its people speak of it: %s" % GameTownLife.say(d, who, 12345))


func test_board(t: Dictionary) -> void:
	var d := _dyn()
	var id := str(t["id"])
	_at(d, t)
	ok(GameFarLife.town_of_space(GameSpaces.of_place(id)) == id and GameFarLife.town_of_space("overworld/hearthmere") == "", "a far town's room says whose board it is")
	var kinds := {}
	var home := str(d.world.location)
	for turn in 24:
		d.world.year = 3.0 * turn
		d.gen = 1 + turn * 40
		var list := GameNotices.ids(d, id)
		ok(list.size() == 1 + int(GameNotices.setting("errands")), "a bounty and its errands")
		for qid in list:
			var q := GameQuests.def(str(qid))
			ok(not q.is_empty() and str(q["giver"]) == id, "%s holds together" % qid)
			if q.is_empty():
				continue
			kinds[q["made"]] = true
			for k in ["name", "text", "outcome", "poster"]:
				ok(_clean(str(q[k])), "%s: %s" % [k, q[k]])
			ok(_clean(GameQuests.objective_text(q)), "asked: %s" % GameQuests.objective_text(q))
			ok(int(q["reward"]["gold"]) > 0 and int(q["reward"]["xp"]) > 0, "and paid")
	ok(kinds.size() == 5, "every kind is asked in time: %s" % str(kinds.keys()))
	d = _dyn()
	_at(d, t)
	d.world.stand_in(str(t["archetype"]), "", id)
	var posted := d.quests.postings(d, d.world.board_town())
	ok(posted.size() == 3 and posted.all(func(q): return str(q["giver"]) == id), "its board has its own notices and no other town's")
	var bounty: Dictionary = posted.filter(func(q): return str(q["made"]) == "kill")[0]
	d.quests.accept(d, str(bounty["id"]))
	ok(d.quests.is_active(str(bounty["id"])), "one is taken")
	for i in GameQuests.goal(bounty):
		d.quests.on_kill(d, str(bounty["objective"]["target"]))
	d.world.stand_out()
	ok(d.world.location == home, "the family's place is what it was")
	var gold := d.heir.gold
	d.quests.turn_in(d, str(bounty["id"]))
	ok(d.quests.is_active(str(bounty["id"])) and d.heir.gold == gold, "it is not paid at home")
	d.world.stand_in(str(t["archetype"]), "", id)
	d.quests.turn_in(d, str(bounty["id"]))
	ok(not d.quests.is_active(str(bounty["id"])) and d.heir.gold > gold, "but at its own board")
	d.world.stand_out()


func test_people(t: Dictionary) -> void:
	var d := _dyn()
	var id := str(t["id"])
	_go(d, 0, 0)
	ok(GameNpcQuests.ids(d, id).is_empty(), "nobody is worked out from afar")
	_at(d, t)
	var kinds := {}
	for turn in 20:
		d.world.year = 3.0 * turn
		var list := GameNpcQuests.ids(d, id)
		ok(list.size() == int(GameNpcQuests.setting("givers")), "%d people ask" % list.size())
		for qid in list:
			var q := GameQuests.def(str(qid))
			ok(not q.is_empty() and str(q["giver"]) == id, "%s holds together" % qid)
			if q.is_empty():
				continue
			kinds[q["made"]] = true
			ok(not GameNpcQuests.find(str(q["npc"])).is_empty(), "asked by somebody who lives there")
			ok(_clean(str(GameNpcQuests.call_of(d, q, GameNpcQuests.OFFER)["text"])) and _clean(str(q["text"])) and _clean(str(q["name"])), "in good words: %s" % GameNpcQuests.call_of(d, q, GameNpcQuests.OFFER)["text"])
	ok(kinds.size() == GameNpcQuests.TYPES.size(), "every kind in time: %s" % str(kinds.keys()))
	d.world.year = 0.0
	var signs := {}
	for h in 24:
		signs.merge(GameNpcQuests.signs(d, float(t["x"]), float(t["z"])))
		d.world_seconds += _hour_seconds(d)
	ok(not signs.is_empty() and signs.keys().all(func(n): return str(n).begins_with(id + "/")), "with a sign over their heads")
	for npc in signs:
		var who := {"id": npc, "place": id, "job": "Farmer", "job_id": "farmer", "creature": "", "asleep": false, "gate": ""}
		if GameTownAlarm.busy(d, npc):
			continue
		var home := str(d.world.location)
		var r := GameNpcQuests.reply(d, who, "quest_take")
		ok(bool(r["ok"]) and str(d.world.location) == home, "the heir takes it, and is no nearer home for it")
		break
	ok(d.quests.active.size() == 1, "it is in the log")


func test_carry(t: Dictionary) -> void:
	var d := _dyn()
	var id := str(t["id"])
	var to := str(GameFarLife.towns(id)[0])
	_at(d, t)
	var sb := GameSandbox.start(d)
	var qid := _quest(d, id, "deliver", to)
	var e := _take(d, qid)
	var q := GameQuests.def(qid)
	GameFarLife.chart(d, q)
	ok(not GameFarTravel.record(d, to).is_empty(), "where it leads is on the map")
	ok(GameQuestRoad.pin(d, qid) == GameFarLife.name_of(to) and GameTravel.pin_tile(d) == GameFarLife.tile_of(to), "and can be pinned")
	var at := GameFarLife.tile_of(to)
	sb.heir = at
	sb.refresh()
	ok(d.quests.is_complete(e) and GameBags.where(d.heir, str(q["objective"]["item"])) == null, "walked into, the parcel is handed over")
	ok(sb.log.any(func(l): return str(l["text"]).contains(GameFarLife.name_of(to))), "and told")
	d.world.stand_in(str(GameFarLife.place(to)["archetype"]), "", to)
	d.quests.turn_in(d, qid)
	d.world.stand_out()
	ok(not d.quests.is_active(qid), "and paid by the board there")


func test_visit(t: Dictionary) -> void:
	var d := _dyn()
	var id := str(t["id"])
	_at(d, t)
	var npc := _somebody(d, id)
	var place := str(GameFarLife.wild_places(id)[0])
	var qid := _quest(d, id, "visit", place, npc)
	var e := _take(d, qid)
	var sb := GameSandbox.start(d)
	sb.heir = GameFarLife.tile_of(place)
	sb.refresh()
	ok(d.quests.is_complete(e), "what was lost at %s is found there" % GameFarLife.name_of(place))
	_go(d, 0, 0)
	ok(GameNpcQuests.found_still(d, GameQuests.def(qid)) and _clean(GameNpcQuests.line(d, GameQuests.def(qid), "quest_done")), "from afar: %s" % GameNpcQuests.line(d, GameQuests.def(qid), "quest_done"))
	_at(d, t)
	ok(not GameNpcQuests.find(npc).is_empty(), "back in town whoever asked is still there")
	var r := GameNpcQuests.reply(d, {"id": npc, "place": id, "job": "Farmer", "creature": "", "asleep": false}, "quest_give")
	ok(bool(r["ok"]) and not d.quests.is_active(qid), "and pays")


func test_rescue(t: Dictionary) -> void:
	var d := _dyn()
	var id := str(t["id"])
	for place in GameFarLife.wild_places(id):
		var qid := _quest(d, id, "rescue", str(place))
		var e := _take(d, qid)
		_go(d, 0, 0)
		var a := GameFarLife.tile_of(str(place))
		ok(GameQuestRoad.site(d, GameQuests.def(qid))["tile"] == a, "from afar the goal is the place itself")
		_go(d, a.x, a.y)
		var got := GameQuestRoad.captives(d, float(a.x), float(a.y), 12.0)
		ok(got.size() == 1, "somebody is held by %s" % GameFarLife.name_of(str(place)))
		if not got.is_empty():
			var c: Vector2i = got[0]["tile"]
			ok(not GameWorldGen.tile(d, c.x, c.y)["water"], "on dry ground")
		ok(GameErrands.fight(d, GameQuests.def(qid), str(place), 1), "and those who hold them fight")
		d.battle = null
		GameErrands.set_free(d, e)
		ok(d.quests.is_complete(e), "freed")
		d.quests.active.clear()


func test_escort(t: Dictionary) -> void:
	var d := _dyn()
	var id := str(t["id"])
	var to := str(GameFarLife.towns(id)[0])
	_at(d, t)
	var e := _take(d, _quest(d, id, "escort", to))
	ok(GameErrands.escorts(d).size() == 1, "a traveller goes along")
	var a := Vector2(GameFarLife.tile_of(id))
	var b := Vector2(GameFarLife.tile_of(to))
	e["met"] = 0
	var waits := range(1, 100).filter(func(i): return GameQuestRoad.waits_at(d, e, Vector2i(a.lerp(b, float(i) / 100.0))))
	ok(not GameErrands.ambush_due(e) or (not waits.is_empty() and waits[0] > 20), "an ambush waits on the way, not at the gate")
	ok(GameErrands.ambush(d, e) != "", "and is of the land")
	d.battle = null
	GameErrands.settle(d)
	ok(not d.quests.is_complete(e), "they are not there yet")
	d.quests.on_arrive(d, to)
	ok(d.quests.is_complete(e), "and come safely to %s" % GameFarLife.name_of(to))


func test_save(t: Dictionary) -> void:
	var d := _dyn()
	var id := str(t["id"])
	_at(d, t)
	var ids := [_quest(d, id, "deliver", str(GameFarLife.towns(id)[0])), _quest(d, id, "visit", str(GameFarLife.wild_places(id)[0]), _somebody(d, id))]
	for q in ids:
		_take(d, str(q))
	d.quests.taken.append(GameNotices.ids(d, id)[0])
	var kept := d.to_dict()
	_dyn(4242)   # (another house is played meanwhile)
	var back := GameDynasty.from_dict(JSON.parse_string(JSON.stringify(kept)))
	ok(back.quests.active.map(func(e): return e["id"]) == ids, "the quests of a far town are in the save, whatever was played between")
	ok(back.quests.taken.size() == 1, "and what has been taken from its board")
	ok(_clean(GameQuests.objective_text(GameQuests.def(ids[0]))) and GameTravel.anchor_tile(id) == Vector2i(int(t["x"]), int(t["z"])), "told by name with the heir at home")
	ok(GameGoal._quest_goals(back, Vector2i.ZERO, {}).size() == 2, "and shown the way to")


func test_time(t: Dictionary) -> void:
	var d := _dyn()
	var id := str(t["id"])
	_at(d, t)
	var e := _take(d, _quest(d, id, "visit", str(GameFarLife.wild_places(id)[0]), _somebody(d, id)))
	_go(d, 0, 0)
	d.world.year = float(e["due"]) + 1.0
	var msgs: Array = []
	GameErrands.on_years(d, msgs)
	ok(d.quests.active.is_empty() and msgs.all(func(m): return _clean(str(m))), "one whose time runs out fails: %s" % str(msgs))


func test_ids(t: Dictionary) -> void:
	var d := _dyn()
	var id := GameFarLife.code(str(t["id"]))
	var to := GameFarLife.code(str(GameFarLife.towns(str(t["id"]))[0]))
	ok(not GameNotices.def("made:%s:1:0:1:deliver:%s:1" % [id, to]).is_empty(), "(a good one)")
	for bad in ["made:far~1~1~town~99:1:0:1:deliver:%s:1" % to, "made:%s:1:0:1:deliver:%s:1" % [id, id], "made:%s:1:0:1:deliver:hearthmere:1" % id, "made:hearthmere:1:0:1:deliver:%s:1" % to, "made:%s:1:0:1:rescue:%s:1" % [id, to],
			"made:%s:1:0:10:visit:%s:1:%s/house0~0" % [id, to, id], "made:%s:1:0:10:gather:herb:8:%s/house0~0" % [id, to], "made:%s:1:0:10:gather:herb:8:%s/house0" % [id, id]]:
		ok(GameNotices.def(bad).is_empty(), "%s is no quest" % bad)
