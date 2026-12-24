## A settlement the house raised (GameSettle) under the Watch (GameWatch, GameTownGuard): which laws a first hall brings, when hosts come and of
## what kind, what a watch costs so small a place, a defence lost and the homes filled again, a place held by a host and won back or gone with
## all that stood there, where its watch stands without walls or gates, and each of those states left, given up, saved and loaded.
## Run: godot --headless --path . -s res://tests/test_game_settle_watch.gd
extends SceneTree

const GameApp := preload("res://ui/play/game_app.gd")
const KingdomPanel := preload("res://ui/play/kingdom_panel.gd")
const SettleArt := preload("res://ui/play/settle_art.gd")
const WatchArt := preload("res://ui/play/watch_art.gd")
const UiSettings := preload("res://ui/play/ui_settings.gd")

var checks := 0
var fails := 0
var base := {}   # a house with a settlement of nine homes, as saved: each test loads its own
var id := ""


func ok(cond: bool, what: String) -> void:
	checks += 1
	if not cond:
		fails += 1
		print("FAIL: ", what)


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	GameData.load_all()
	GameDynasty.save_path = "user://test_settle_watch.json"
	UiSettings.path = "user://test_settle_watch_settings.cfg"
	test_laws()
	for t in ["test_small", "test_hosts", "test_money", "test_lost", "test_homes_never_above", "test_taken", "test_gone", "test_leaving", "test_saves", "test_dice", "test_posts", "test_field", "test_here"]:
		call(t)
	await test_panel()
	print("settle watch tests: %d checks, %d failures" % [checks, fails])
	quit(1 if fails > 0 else 0)


func _fresh() -> GameDynasty:
	var d := GameDynasty.new_game(7, "Tess", "warrior", "faetouched", "human")
	d.pending_event = {}
	d.heir.gold = 100000
	d.heir.age = 30.0
	d.world.year = 20.0
	GameCraft.add_material(d, "oak", 2000)
	GameCraft.add_material(d, "stone", 2000)
	return d


## Raises a hall at the first ruin of the home map with room for ten buildings.
func _raise(d: GameDynasty) -> Dictionary:
	var mid := GameWorldGen.home_bounds().get_center()
	for lm in GameWildsSites.within(d, float(mid.x), float(mid.y), 400.0):
		if str(lm["kind"]) != "ruin" or GameSettle.place_error(d, lm) != "" or (GameSettle.survey(d, lm)["lots"] as Array).size() < 10:
			continue
		var lid := str(lm["id"])
		d.wilds["found"] = [lid]
		d.wilds["used"] = {lid: {"gen": d.gen, "n": 1}}
		d.wilds["cleared"] = {lid: d.gen}
		ok(bool(GameSettle.raise_hall(d, lm, "Stonewick")["ok"]), "the hall is raised")
		id = GameSettle.id_of(lm)
		return GameKingdom.holding(d, id)
	return {}


## The house of `base` again: a settlement of nine built homes, `lived` of them lived in, held long enough for a host.
func _house(lived: int = 7) -> GameDynasty:
	var d := GameDynasty.from_dict(base.duplicate(true))
	d.pending_event = {}
	_town(d)["homes"] = lived
	GameSettle.changed()
	return d


func _town(d: GameDynasty) -> Dictionary:
	return GameKingdom.holding(d, id)


func _years(d: GameDynasty, n: float) -> Array:
	var msgs: Array = []
	d.world.year += n
	GameKingdom.on_years(d, n, msgs)
	return msgs


func _answer(d: GameDynasty, how: String) -> Array:
	return GameEvents.resolve(d, GameWatch.HOWS.find(how))


func _host(d: GameDynasty) -> void:
	GameWatch._put_threat(d, id, "dead", "", 100, GameKingdom._year(d) - 1, -1, -1)
	_years(d, 1.0)
	ok(GameWatch.waiting(d) == id, "a host told of last year comes")


## A host whose keyed roll comes out as `held`.
func _host_that(d: GameDynasty, held: bool) -> void:
	for y in range(40, 400):
		var r := RandomNumberGenerator.new()
		r.seed = hash([d.seed_value, "invasion_held", id, y - 1])
		if (r.randf() < GameWatch.odds(_town(d), 100)) == held:
			d.world.year = float(y - 1)
			break
	GameWatch._put_threat(d, id, "dead", "", 100, GameKingdom._year(d), -1, -1)
	_years(d, 1.0)
	ok(GameWatch.waiting(d) == id, "the host stands before it")


## The settlement held by a host since this year.
func _taken(d: GameDynasty) -> Dictionary:
	GameWatch._write(_town(d), {"n": 0, "grade": 0, "paid": 0, "captain": -1, "lost": GameKingdom._year(d), "taken": GameKingdom._year(d), "foe": "dead"})
	return _town(d)


# ---------------------------------------------------------------- the laws

func test_laws() -> void:
	var d := _fresh()
	var h := _raise(d)
	ok(not h.is_empty() and d.kingdom_gen == GameKingdom.CURRENT and GameWatch.laws(d), "a first hall brings the house the laws of now")
	for i in range(1, 10):
		h["site"]["lots"][i][4] = "house"
		h["site"]["lots"][i][5] = 21
	d.world.year = 40.0
	base = JSON.parse_string(JSON.stringify(d.to_save()))
	# a house that held a town under the first laws, and raises a hall now
	var e := _fresh()
	var a := GameWorldGen.anchor("ironford")
	e.kingdom = {"holdings": [{"id": "ironford", "kind": "town", "name": "Ironford", "x": int(a["x"]), "z": int(a["z"]), "arch": "ironford", "since": 0, "paid": 3000, "homes": 10, "order": 60, "low": 0, "tax": "fair", "share": 0, "chest": 0, "feast": -1}]}
	e.kingdom_gen = 1
	var k := _raise(e)
	ok(not k.is_empty() and e.kingdom_gen == 1 and not GameWatch.laws(e), "a house on the first laws keeps them when it raises a hall")
	for i in range(1, 10):
		k["site"]["lots"][i][4] = "house"
		k["site"]["lots"][i][5] = 21
	k["homes"] = 9
	for y in 120:
		_years(e, 1.0)
	ok(e.pending_event.is_empty() and not e.kingdom.has("threat") and not GameWatch.hire(e, id)["ok"], "no host comes and no watch is hired")
	var text := JSON.stringify(e.to_save())
	var back := GameDynasty.from_dict(JSON.parse_string(text))
	ok(back.kingdom_gen == 1 and JSON.stringify(back.to_save()) == text, "and it saves and loads to the byte")
	ok(GameKingdom.adopt(e)["ok"] and e.kingdom_gen == GameKingdom.CURRENT and GameWatch.hire(e, id)["ok"], "until the new ones are adopted")


# ---------------------------------------------------------------- hosts

func test_small() -> void:
	var d := _house()
	var least := int(GameWatch.data()["invasion"]["min_homes"])
	ok(least == 3 and least == int(GameSettle.data()["tiers"][1]["homes"]), "hosts look at a hamlet, not at a camp")
	for n in 10:
		_town(d)["homes"] = n
		ok((GameWatch.chance(_town(d), 40) > 0.0) == (n >= least), "%d homes" % n)
	_town(d)["homes"] = 2
	d.kingdom["holdings"][0]["site"]["lots"] = (_town(d)["site"]["lots"] as Array).slice(0, 3)
	for y in 300:
		_years(d, 1.0)
	ok(not d.kingdom.has("threat") and d.pending_event.is_empty(), "and none in three hundred years against two homes")


func test_hosts() -> void:
	var d := _house()
	var h := _town(d)
	ok(str(h["arch"]) == "", "a settlement has no arch")
	var seen := {}
	d.gen = 60   # (an age in which the dead walk)
	for y in 400:
		var r := RandomNumberGenerator.new()
		r.seed = y
		var foe := GameWatch._kind(d, h, r)
		ok(GameWatch.data()["foes"].has(foe), "a host of a known kind")
		seen[foe] = int(seen.get(foe, 0)) + 1
	ok(seen.size() >= 3 and int(seen.get("dead", 0)) > int(seen.get("beasts", 0)), "of every kind, the dead most drawn to old stones: %s" % str(seen))
	d.gen = 1
	_host(d)
	ok(GameWatch.event_line(d).contains("Stonewick") and GameWatch.choice_note(d, "lead") != "" and str(GameWatch.map_note(d, h)).contains("stands before it"), "its event speaks of it")
	d.world.location = "hearthmere"
	_answer(d, "lead")
	ok(d.battle != null and d.kingdom["fight"] == {"id": id, "for": "lead"} and d.battle.enemies.size() >= 1, "the heir leads its defence")
	var n: int = d.battle.enemies.size()
	var gold := 0
	for e in d.battle.enemies:
		e["hp"] = 0
		gold += int(e.get("gold", 0))
	ok(n <= 4 and gold >= 0 and str(d.battle.enemies[0]["name"]) != "", "against creatures of the host's kind")
	d.battle = null
	var msgs: Array = []
	GameKingdom.after_fight(d, "victory", msgs)
	ok(str(msgs).contains("leads the defence of Stonewick") and GameWatch.threat(d).is_empty(), "and wins it: %s" % str(msgs))


func test_money() -> void:
	var rows: Array = []
	for n in [3, 7, 9]:
		var d := _house(n)
		var h := _town(d)
		h["order"] = 60
		var left := GameKingdom.dues(d, h) - GameKingdom.reeve_of(d, h)
		GameWatch._write(h, {"n": 4, "grade": 0, "captain": -1})
		var four := GameWatch.wages(d, h)
		GameWatch._write(h, {"captain": 40})
		rows.append([n, left, four, GameWatch.wages(d, h)])
	print("  homes, left after the reeve, four militia, with a captain: ", rows)
	ok(rows[0][1] < rows[0][2], "a hamlet cannot keep four militia by its dues alone")
	ok(rows[1][1] >= rows[1][3] and rows[2][1] >= rows[2][3], "a village can, and their captain")
	# what it cannot pay it loses, never the purse
	var d := _house(3)
	GameWatch._write(_town(d), {"n": 8, "grade": 0})
	var purse := d.heir.gold
	var told := ""
	for y in 20:
		_town(d)["homes"] = 3
		_town(d)["order"] = 60
		told += str(_years(d, 1.0))
		d.pending_event = {}
		d.kingdom.erase("threat")
	var w := GameWatch.of(_town(d))
	ok(told.contains("cannot pay its watch") and int(w["n"]) < 8 and int(w["n"]) * 3 <= GameKingdom.dues(d, _town(d)) and d.heir.gold == purse, "unpaid, they leave until the place can keep them (%d stay)" % int(w["n"]))
	# strength: open ground, so people, watch and captain alone
	var h := _town(_house(7))
	ok(not GameWatch.defence_of(h)["lines"].keys().any(func(l): return l in ["walls", "gates"] and float(GameWatch.defence_of(h)["lines"][l]) > 0.0), "no walls and no gates")
	var was := GameWatch.strength(h)
	GameWatch._write(h, {"n": 6, "grade": 0})
	var with := GameWatch.strength(h)
	GameWatch._write(h, {"captain": 40})
	ok(was < with and with < GameWatch.strength(h), "a militia makes it stronger, a captain stronger still (%.2f, %.2f, %.2f)" % [was, with, GameWatch.strength(h)])


# ---------------------------------------------------------------- lost, refilled

func _built(h: Dictionary) -> Array:
	return (h["site"]["lots"] as Array).map(func(l): return [l[4], l[5]])


func test_lost() -> void:
	var d := _house(9)
	var h := _town(d)
	GameSettle.sync(d)
	_host_that(d, false)
	var lots := _built(h)
	GameSettle.sync(d)
	var out := _answer(d, "trust")
	d.pending_event = {}
	ok(int(h["homes"]) == 8 and _built(h) == lots and int(h["watch"]["gone"]) == 0, "a defence lost empties a home; the houses still stand: %s" % str(out).left(80))
	ok(GameSettle.sync(d), "and it is seen at once")
	ok(GameTown.buildings(id).filter(func(b): return str(b["kind"]) == "house" and bool(b["dark"])).size() == 1, "one window is dark")
	ok(GameTownGuard.scars_in(d, Rect2i(int(h["x"]) - 30, int(h["z"]) - 30, 60, 60)).size() == 2, "and two doors are boarded")
	h["order"] = 80
	h["tax"] = "low"
	var n := 0
	while int(h["homes"]) < 9 and n < 60:
		_years(d, 1.0)
		d.pending_event = {}
		d.kingdom.erase("threat")
		n += 1
		ok(int(h["homes"]) <= 9, "never more than the houses")
	ok(int(h["homes"]) == 9 and int(h["site"]["came"]) >= 0, "settlers fill it again, after %d years" % n)


func test_homes_never_above() -> void:
	# a place whose last people have left between the word and the host
	var d := _house(3)
	var h := _town(d)
	_host_that(d, false)
	h["homes"] = 0
	_answer(d, "trust")
	ok(int(h["homes"]) == 0, "nobody is lost from an empty place, and none is won (%d)" % int(h["homes"]))
	# the homes a chartered town gets back are not a settlement's, whatever a save says
	var raw := base.duplicate(true)
	raw["kingdom"]["holdings"][0]["homes"] = 9
	raw["kingdom"]["holdings"][0]["watch"] = {"gone": 40, "lost": 12, "n": 0}
	var e := GameDynasty.from_dict(raw)
	for y in 20:
		_town(e)["order"] = 90
		_years(e, 1.0)
		e.pending_event = {}
		ok(int(_town(e)["homes"]) <= 9, "a damaged save fills no home twice")


# ---------------------------------------------------------------- held by a host

func test_taken() -> void:
	var d := _house(7)
	var h := _town(d)
	GameSettle.sync(d)
	ok(GameTown.buildings(id).any(func(b): return not (b["people"] as Array).is_empty()), "people live there")
	_host_that(d, false)
	GameWatch._write(h, {"lost": GameKingdom._year(d) - 7})
	_answer(d, "trust")
	d.pending_event = {}
	ok(GameWatch.occupied(h) and GameKingdom.holds(d, id) and not GameKingdom.rules(d, id), "beaten twice in ten years it is held against the house")
	GameSettle.sync(d)
	var list := GameTown.buildings(id)
	var view := Rect2i(int(h["x"]) - 30, int(h["z"]) - 30, 60, 60)
	ok(list.size() == 10 and list.all(func(b): return bool(b["dark"]) and (b["people"] as Array).is_empty()), "its houses stand dark, and nobody is out of doors")
	h["site"]["came"] = GameKingdom._year(d)
	ok(not SettleArt.items_in(d, view).any(func(it): return str(it["what"]) in ["smoke", "cart"]), "no smoke and no cart")
	h["site"]["lots"].append([int(h["x"]) - 14, int(h["z"]) - 14, 4, 4, "", 0, ""])
	ok(not GameSettle.build_home(d, id)["ok"] and GameSettle.home_error(d, id).contains("held against"), "no home is begun")
	h["site"]["lots"].pop_back()
	var lived := int(h["homes"])
	var purse := d.heir.gold
	var chest := int(h["chest"])
	for y in 5:
		_years(d, 1.0)
		ok(GameTownGuard.scars_in(d, view).size() == 5, "half its nine doors are boarded, and stay so")
	_looks_held(d, h, view)
	ok(int(h["homes"]) == lived and d.heir.gold == purse and int(h["chest"]) == chest and GameKingdom.dues(d, h) == 0, "no settlers and no tax")
	ok(GameKingdom.holding(d, id) == h and not GameKingdom.give_up(d, id)["ok"], "nor can it be given up")
	var res := GameWatch.win_back(d, id)
	ok(res["ok"] and not str(res["message"]).contains("gates") and d.battle != null and d.battle.enemies.size() == 3, "the heir fights for it: %s" % str(res["message"]))
	d.battle = null
	GameKingdom.after_fight(d, "victory", [])
	GameSettle.sync(d)
	ok(GameTownGuard.banners_in(d, view).is_empty() and GameTownGuard.fires_in(d, view).is_empty(), "won back, their banners and fires are gone")
	ok(GameKingdom.rules(d, id) and GameTown.buildings(id).any(func(b): return not bool(b["dark"])) and GameTown.buildings(id).any(func(b): return not (b["people"] as Array).is_empty()), "won back, its windows are lit and its people about")
	ok(int(h["homes"]) == lived and GameSettle.homes(h, GameKingdom._year(d))["built"] == 9, "with the homes it had")


## A place a host holds looks it, and only looks it.
func _looks_held(d: GameDynasty, h: Dictionary, view: Rect2i) -> void:
	var saved := JSON.stringify(d.to_dict())
	var state := d.rng.state
	var fires := GameTownGuard.fires_in(d, view)
	var flags := GameTownGuard.banners_in(d, view)
	ok(fires.size() >= 3 and flags.size() >= 2, "the host's fires burn round it and its banners stand (%d, %d)" % [fires.size(), flags.size()])
	var no := GameWorks.taken(h)
	for f in fires + flags:
		var t := Vector2i(int(f["x"]), int(f["z"]))
		ok(not no.has(t) and not GameTown.blocks(t.x, t.y) and not GameWalls.blocks(t.x, t.y) and not GameWorldGen.tile(d, t.x, t.y)["water"], "off its houses, doorsteps, lanes and walls: %s" % t)
	var props := WatchArt.props(d, view, Color.WHITE)
	ok(props.size() == 5 * 2 + flags.size(), "boards, smoke and banners in 2.5D too (%d)" % props.size())
	ok(props.map(func(p): return p["key"]).all(func(k): return props.filter(func(p): return p["key"] == k).size() == 1), "each once")
	ok(GameTownGuard.banners_in(d, Rect2i(view.position + Vector2i(500, 0), view.size)).is_empty() and GameTownGuard.fires_in(d, Rect2i(view.position + Vector2i(500, 0), view.size)).is_empty(), "none seen from afar")
	var colors := {}
	var by := str(GameWatch.of(h)["foe"])
	for foe in GameWatch.data()["foes"]:
		GameWatch._write(h, {"foe": foe})
		colors[GameTownGuard.banners_in(d, view)[0]["color"]] = true
	GameWatch._write(h, {"foe": by})
	ok(colors.size() == (GameWatch.data()["foes"] as Dictionary).size(), "each kind of host has its own colour")
	# a hamlet shows less of it than a village, a large one more
	var kinds: Array = (h["site"]["lots"] as Array).map(func(l): return l[4])
	for n in [2, 4, 9]:
		for i in range(1, (h["site"]["lots"] as Array).size()):
			h["site"]["lots"][i][4] = "house" if i <= n else ""
		GameSettle.changed()
		GameSettle.sync(d)
		ok(GameTownGuard.scars_in(d, view).size() == maxi(2, ceili(n * 0.5)) and GameTownGuard.fires_in(d, view).size() <= maxi(2, ceili(n * 0.4)), "%d homes: %d doors boarded, %d fires" % [n, GameTownGuard.scars_in(d, view).size(), GameTownGuard.fires_in(d, view).size()])
	for i in kinds.size():
		h["site"]["lots"][i][4] = kinds[i]
	GameSettle.changed()
	GameSettle.sync(d)
	var good := GameWatch.data()["held"] as Dictionary
	for bad in [{"boards": 0}, {"fires": 2}, {"banners": {"bandits": "red-ish"}}]:
		GameWatch.data()["held"] = good.merged(bad, true)
		ok(not GameWatch.validate().is_empty(), "%s is caught" % str(bad))
	GameWatch.data()["held"] = good
	ok(GameWatch.validate().is_empty() and JSON.stringify(d.to_dict()) == saved and d.rng.state == state, "and nothing of it is saved or rolled")


func test_gone() -> void:
	var d := _house(7)
	var h := _taken(d)
	GameSettle.sync(d)
	var at := Vector2i(int(h["x"]), int(h["z"]))
	var body: Dictionary = GameTown.buildings(id)[0]
	ok(GameTown.own_at(int(body["x"]), int(body["z"])) and GameSpaces._own.has(GameSpaces.root_id() + "/" + id) and GameWorldMap.markers(d).any(func(m): return str(m["id"]) == id), "it stands, with its ground and its mark on the map")
	var n := 0
	while GameKingdom.holds(d, id) and n < 30:
		_years(d, 1.0)
		GameSettle.sync(d)
		n += 1
	ok(n == 10 and d.kingdom.is_empty(), "gone after ten years (%d)" % n)
	ok(GameTown.own_count() == 0 and not GameTown.own_at(int(body["x"]), int(body["z"])) and GameTown.buildings(id).is_empty(), "with every building")
	ok(not GameSpaces._own.has(GameSpaces.root_id() + "/" + id) and GameTraffic.paved_in(d, Rect2i(at.x - 20, at.y - 20, 40, 40)).is_empty(), "its ground and its lanes")
	ok(not GameWorldMap.markers(d).any(func(m): return str(m["id"]) == id), "and its mark on the map")
	ok(SettleArt.items_in(d, Rect2i(at.x - 30, at.y - 30, 60, 60)).is_empty() and GameTownGuard.scars_in(d, Rect2i(at.x - 30, at.y - 30, 60, 60)).is_empty(), "nothing is left to draw")


func test_leaving() -> void:
	for state in ["told", "waiting"]:
		var d := _house(7)
		GameSettle.sync(d)
		if state == "told":
			GameWatch._put_threat(d, id, "dead", "", 100, GameKingdom._year(d), -1, -1)
			ok(GameKingdom.give_up(d, id)["ok"], "a threatened place may be given up")
		else:
			_host(d)
			ok(not GameKingdom.give_up(d, id)["ok"], "not while the host waits for its answer")
			GameKingdom._leave(d, id)   # (the losing rule may still take it)
			ok(GameWatch.stale(d), "its event has nothing behind it")
			GameEvents.current(d)
			_years(d, 1.0)
		GameSettle.sync(d)
		ok(d.kingdom.is_empty() and GameTown.own_count() == 0, "%s: nothing of it is kept, and nothing stands" % state)
		var text := JSON.stringify(d.to_save())
		var back := GameDynasty.from_dict(JSON.parse_string(text))
		ok(back != null and back.kingdom.is_empty() and GameWatch.waiting(back) == "", "and so it loads")


func test_saves() -> void:
	for state in ["watched", "told", "waiting", "lost", "taken", "fight"]:
		var d := _house(7)
		var h := _town(d)
		GameWatch._write(h, {"n": 5, "grade": 1, "paid": 2, "captain": 30})
		match state:
			"told":
				GameWatch._put_threat(d, id, "beasts", "", 90, GameKingdom._year(d), -1, -1)
			"waiting":
				_host(d)
			"lost":
				_host_that(d, false)
				_answer(d, "trust")
				d.pending_event = {}
			"taken":
				_taken(d)
			"fight":
				_taken(d)
				ok(GameWatch.win_back(d, id)["ok"], "a fight for it")
		var text := JSON.stringify(d.to_save())
		var back := GameDynasty.from_dict(JSON.parse_string(text))
		ok(JSON.stringify(back.to_save()) == text, "%s: saved and loaded to the byte" % state)
		ok(GameWatch.occupied(_town(back)) == (state in ["taken", "fight"]) and GameWatch.waiting(back) == (id if state == "waiting" else ""), "%s: as it was" % state)
		GameSettle.sync(back)
		var dark := GameTown.buildings(id).all(func(b): return bool(b["dark"]))
		ok(GameTown.buildings(id).size() == 10 and dark == (state in ["taken", "fight"]), "%s: and stands as it did" % state)
	for bad in [{"taken": "x"}, {"taken": 9999, "foe": "nobody"}, {"n": -4, "captain": 3}, {"gone": -1}, 7]:
		var raw := base.duplicate(true)
		raw["kingdom"]["holdings"][0]["watch"] = bad
		var e := GameDynasty.from_dict(raw)
		ok(e != null and _town(e).has("site") and int(GameWatch.of(_town(e))["n"]) >= 0, "a damaged watch loses no settlement: %s" % str(bad))


func test_dice() -> void:
	var d := _house(9)
	GameWatch.hire(d, id, 4)
	var state := d.rng.state
	for y in 150:
		_years(d, 1.0)
		if GameWatch.waiting(d) != "":
			GameWatch.answer(d, "trust")
			d.pending_event = {}
	ok(d.rng.state == state, "a hundred and fifty years draw none of the dynasty's dice")


# ---------------------------------------------------------------- the open world

func _sane(d: GameDynasty, t: Vector2i, what: String) -> void:
	ok(not GameTown.blocks(t.x, t.y) and GameHomeGuard._height(GamePath.world_ground(d), t) != null, "%s stands on open ground" % what)


func test_posts() -> void:
	for built in [3, 9]:
		var d := _house(built)
		var h := _town(d)
		for i in range(built + 1, 10):
			h["site"]["lots"][i][4] = ""
			h["site"]["lots"][i][5] = 0
		GameSettle.changed()
		var sb := GameSandbox.start(d)
		GameWatch._write(h, {"n": 8, "grade": 1})
		var most := 0
		for s in 24:
			d.world_seconds += 2.0
			var who := GameTownGuard.walkers(sb, float(h["x"]), float(h["z"]), 40.0)
			most = maxi(most, who.size())
			for w in who:
				_sane(d, Vector2i(floori(float(w["x"])), floori(float(w["z"]))), str(w["id"]))
		ok(most >= 6, "%d of eight are about, with %d homes" % [most, built])
	# a house that rises where one stood: they give way
	var d := _house(3)
	var h := _town(d)
	GameSandbox.start(d)
	GameWatch._write(h, {"n": 8, "grade": 1})
	var at: Vector2i = GameTownGuard.spots(h, d)["posts"][0]["at"]
	var lots: Array = h["site"]["lots"]
	lots[9] = [at.x - 1, at.y - 1, 4, 4, "house", 21, ""]
	GameSettle.changed()
	GameSettle.sync(d)
	ok(GameTown.blocks(at.x, at.y) and not GameTownGuard.spots(h, d)["posts"].any(func(p): return p["at"] == at), "a post is not kept inside a new house")


func _step(sb: GameSandbox) -> void:
	sb.creatures = []
	sb.rest_until = INF
	sb.step(1)


func test_field() -> void:
	for n in [6, 0]:
		var d := _house(7)
		var h := _town(d)
		GameWatch._write(h, {"n": n, "grade": 1})
		_host(d)
		var sb := GameSandbox.start(d)
		sb.heir = Vector2i(int(h["x"]), int(h["z"]) + 2)
		var most := 0
		for i in 500:
			var was := int(sb.standoff.get("i", 0))
			_step(sb)
			most = maxi(most, int(sb.standoff.get("i", 0)) - was)
			for g in sb.standoff.get("guards", []) + sb.standoff.get("foes", []):
				if GameTown.blocks((g["at"] as Vector2i).x, (g["at"] as Vector2i).y):
					ok(false, "%s stands inside a building at %s" % [g.get("id", "?"), g["at"]])
			if GameTownGuard.ready(sb):
				break
		ok(GameTownGuard.ready(sb) and GameWatch.waiting(d) == id and most <= 50, "without gates, a watch of %d: the event asks (%s, %d tiles a tick)" % [n, sb.standoff.get("phase", ""), most])
		if n > 0:
			ok(int(sb.standoff.get("met", 0)) > 0, "they have met")
		var twin := GameDynasty.from_dict(JSON.parse_string(JSON.stringify(d.to_save())))
		GameEvents.resolve(twin, 0)
		_answer(d, "trust")
		ok(JSON.stringify(_town(d)) == JSON.stringify(_town(twin)), "seen or not, it comes out the same")
	# from a boat, and from afar
	var d := _house(7)
	GameWatch._write(_town(d), {"n": 6, "grade": 1})
	_host(d)
	var sb := GameSandbox.start(d)
	sb.heir = Vector2i(int(_town(d)["x"]), int(_town(d)["z"]) + 2)
	for i in 40:
		_step(sb)
	ok(not sb.standoff.is_empty() and GameTownGuard.tick(sb, true) and sb.standoff.is_empty() and GameWatch.waiting(d) == id, "from the family's boat no one sees it, and it waits")
	_step(sb)
	ok(not sb.standoff.is_empty(), "back on the ground it is there again")
	sb.heir = Vector2i(int(_town(d)["x"]) + 200, int(_town(d)["z"]))
	GameTownGuard.tick(sb)
	ok(sb.standoff.is_empty() and GameWatch.waiting(d) == id and not GameTownGuard.ready(sb), "far off it waits too")


## The heir who stands in the place has no ride before them, on the home map too.
func test_here() -> void:
	var d := _house(7)
	var h := _town(d)
	d.world.location = "hearthmere"
	GameKingdom.note_at(d, int(GameWorldGen.anchor("hearthmere")["x"]), int(GameWorldGen.anchor("hearthmere")["z"]))
	ok(d.far_at == "" and GameWatch.ride(d, h) > 0.0, "from afar there is a ride")
	GameKingdom.note_at(d, int(h["x"]) + 3, int(h["z"]) + 3)
	ok(d.far_at == id and GameWatch.ride(d, h) == 0.0, "standing in it there is none")
	ok(not d.to_save().has("far_at"), "and nothing of that is saved")


func _words(n: Node) -> String:
	var out := ""
	for l in n.find_children("*", "Label", true, false):
		out += (l as Label).text + "\n"
	for b in n.find_children("*", "Button", true, false):
		out += (b as Button).text + "\n"
	return out


func test_panel() -> void:
	for state in ["free", "taken"]:
		var d := _house(7)
		d.world.location = "hearthmere"
		if state == "taken":
			_taken(d)
		var p: Control = KingdomPanel.new()
		p.dynasty = d
		p._open = id
		root.add_child(p)
		await process_frame
		var words := _words(p)
		var key: String = p._node(id)
		if state == "free":
			ok(words.contains("no walls") and p.find_child("Hire_" + key, true, false) != null and words.contains(GameSettle.text("card_homes", {"filled": "7", "empty": "2", "building": "0", "room": GameText.num(int(GameSettle.homes(_town(d), 40)["free"]))})), "the card has its homes and its watch")
		else:
			ok(p.find_child("Free_" + key, true, false) != null and p.find_child("Hire_" + key, true, false) == null and words.contains("before its hall") and not words.contains("{") and not words.contains("gates"), "a held one has the fight for it alone")
		p.queue_free()
		await process_frame
