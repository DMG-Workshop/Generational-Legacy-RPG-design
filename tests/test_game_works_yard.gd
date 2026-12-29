## Where a town's granary and way-house stand (GameWorksYard) and how they are drawn, from above and in 2.5D, and the market days of the far
## towns the house holds: on open ground of nobody's, never on a lot, doorstep, lane, street, road or gate, nothing drawn that is not built, no
## dice drawn, an old save's works seen as a new one's, and no rule of a life changed by any of it.
## Run: godot --headless --path . -s res://tests/test_game_works_yard.gd
extends SceneTree

const WorksArt := preload("res://ui/play/works_art.gd")
const SandboxScreen := preload("res://ui/play/sandbox_screen.gd")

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
	GameDynasty.save_path = "user://test_works_yard.json"
	for t in ["test_data", "test_settlements", "test_stages", "test_ring", "test_towns", "test_old_towns", "test_far", "test_far_prices", "test_save", "test_art"]:
		call(t)
	print("works yard tests: %d checks, %d failures" % [checks, fails])
	quit(1 if fails > 0 else 0)


# ---------------------------------------------------------------- helpers

func _house(seed_value: int = 7, town_gen: int = -1) -> GameDynasty:
	var d := GameDynasty.new_game(seed_value, "Tess", "warrior", "faetouched", "human")
	if town_gen >= 0:
		d.town_gen = town_gen
		d.world_gen = 0
		d.far_gen = 0
	else:
		d.world_gen = 2   # (the land these ruins were chosen on)
	GameWorldGen.sync(d)
	GameTownPlan.use(d.seed_value, d.town_gen)
	d.pending_event = {}
	d.heir.age = 30.0
	d.heir.gold = 100000
	GameCraft.add_material(d, "oak", 3000)
	GameCraft.add_material(d, "stone", 3000)
	return d


## A settlement at the `nth` ruin with room for ten buildings, its hall done and `n` homes lived in; {} when there is none.
func _grown(d: GameDynasty, n: int, nth: int = 0) -> Dictionary:
	var mid := Vector2(GameWorldGen.home_bounds().get_center())
	for lm in GameWildsSites.within(d, mid.x, mid.y, 520.0):
		if str(lm["kind"]) != "ruin" or GameSettle.place_error(d, lm) != "" or (GameSettle.survey(d, lm)["lots"] as Array).size() < 10:
			continue
		nth -= 1
		if nth >= 0:
			continue
		var id := str(lm["id"])
		d.wilds["found"] = [id]
		d.wilds["used"] = {id: {"gen": d.gen, "n": 1}}
		d.wilds["cleared"] = {id: d.gen}
		GameSettle.raise_hall(d, lm, "Stonewick")
		var h := GameKingdom.holding(d, GameSettle.id_of(lm))
		h["site"]["lots"][0][5] = GameKingdom._year(d)
		for i in n:
			h["site"]["lots"][i + 1][4] = "house"
			h["site"]["lots"][i + 1][5] = GameKingdom._year(d)
		h["homes"] = n
		GameSettle.changed()
		GameSettle.sync(d)
		return h
	return {}


func _hold(d: GameDynasty, id: String) -> Dictionary:
	var t := GameKingdom.town(d, id)
	GameKingdom._put(d, "holdings", GameKingdom.holdings(d) + [{"id": id, "kind": "town", "name": t["name"], "x": t["x"], "z": t["z"], "arch": t["arch"], "since": GameKingdom._year(d), "paid": 3000,
		"homes": GameKingdom.homes_of(t), "order": 60, "low": 0, "tax": "fair", "share": 0, "chest": 0, "feast": -1}])
	d.kingdom_gen = GameKingdom.CURRENT
	return GameKingdom.holding(d, id)


func _have(d: GameDynasty, h: Dictionary, ids: Array, more: Dictionary = {}) -> void:
	GameWorks._write(h, {"list": GameWorks.works_for(h).map(func(w): return str(w["id"])).filter(func(w): return w in ids)}.merged(more, true))
	GameSettle.sync(d)


func _view(h: Dictionary, r: int = 60) -> Rect2i:
	return Rect2i(int(h["x"]) - r, int(h["z"]) - r, 2 * r + 1, 2 * r + 1)


## The nearest far towns of a seed.
func _far(d: GameDynasty, n: int) -> Array:
	var out: Array = []
	for r in range(1, 24):
		for bz in range(-r, r + 1):
			for bx in range(-r, r + 1):
				if maxi(absi(bx), absi(bz)) != r or not GameFarPlaces.exists(Vector2i(bx, bz)):
					continue
				for p in GameFarPlaces.places_of(d.seed_value, Vector2i(bx, bz)):
					if str(p["type"]) == "town" and out.size() < n:
						out.append(p)
		if out.size() >= n:
			break
	return out


func _market_noon(d: GameDynasty, id: String) -> bool:
	var day := float(GameDay.setting("day_seconds"))
	for i in 40:
		d.world_seconds = fposmod(0.5 - float(GameDay.setting("start_phase")), 1.0) * day + day * float(i)
		if GameTownLife.market_open(d, id):
			return true
	return false


## What stands on a town's ground stands clear of everything anybody walks on or through.
func _clear(d: GameDynasty, h: Dictionary, what: String) -> void:
	var id := str(h["id"])
	var stands := GameWorksYard.standing(d, h)
	var steps := {}
	for b in GameTown.buildings(id):
		steps[b["door"]] = true
	var ways := {}
	for g in GameWalls.gates(id):
		for t in g["tiles"]:
			for deep in range(-4, 5):
				ways[(t as Vector2i) + (g["dir"] as Vector2i) * deep] = true
	var bad: Array = []
	for s in stands:
		var r: Rect2i = s["rect"]
		for z in range(r.position.y, r.end.y):
			for x in range(r.position.x, r.end.x):
				var t := Vector2i(x, z)
				if GameTown.blocks(x, z) or GameWalls.kind_at(x, z) != "" or steps.has(t) or ways.has(t):
					bad.append("%s on a house, wall, doorstep or gateway" % t)
				if GameTown.street_at(x, z) or GameRoads.on_road(d, x, z) or GameRoads.far_way(x, z) or GameRoads.home_way(d, x, z):
					bad.append("%s on a street or road" % t)
				if h.has("site") and (GameWorks.taken(h).has(t) or t == GameWorks.well_place(d, h)):
					bad.append("%s on a lot, lane or the well" % t)
				var tile := GameWorldGen.tile(d, x, z)
				if str(tile["body"]) != "" or not (tile["node"] as Dictionary).is_empty():
					bad.append("%s in water or under a tree" % t)
		if stands.any(func(o): return o != s and (o["rect"] as Rect2i).intersects(r)):
			bad.append("%s on another" % s["id"])
	ok(bad.is_empty(), "%s: clear of all ways: %s" % [what, str(bad.slice(0, 3))])


# ---------------------------------------------------------------- the data

func test_data() -> void:
	ok(GameWorks.validate().is_empty() and GameWorksYard.ids() == ["granary", "wayhouse"], "the granary and the way-house have ground of their own")
	var good := GameWorks.data().duplicate(true)
	for l in [[3], "3x3", [0, 3], [3, 9], [2.5, 3]]:
		GameWorks._cache = good.duplicate(true)
		GameWorks._cache["works"][1]["lot"] = l
		ok(not GameWorks.validate().is_empty(), "a lot of %s is caught" % str(l))
	GameWorks._cache = {}


# ---------------------------------------------------------------- settlements

func test_settlements() -> void:
	var n := 0
	var hidden := 0
	for sd in [7, 3, 11, 77, 5, 21]:
		var d := _house(sd)
		var h := _grown(d, 6)
		if h.is_empty():
			continue
		n += 1
		var state := d.rng.state
		var what := "seed %d" % sd
		var view := _view(h)
		ok(GameWorksYard.seen(d, view).is_empty(), "%s: with neither, nothing is drawn" % what)
		_have(d, h, ["well"])
		var well := GameWorks.well(d, h)
		ok(GameWorksYard.seen(d, view).is_empty() and WorksArt.props(d, view, Color.WHITE).size() == 1, "%s: nor with only a well" % what)
		_have(d, h, ["well", "granary"])
		var one := GameWorksYard.standing(d, h)
		ok(one.size() == 1 and one[0]["id"] == "granary" and one[0]["stage"] == "done" and GameWorks.well(d, h) == well, "%s: the granary stands, the well where it was" % what)
		_have(d, h, ["well", "granary", "wayhouse"])
		var two := GameWorksYard.standing(d, h)
		ok(two.size() == 2 and one.size() == 1 and two[0]["rect"] == one[0]["rect"], "%s: and beside it the way-house, the granary where it was" % what)
		ok(WorksArt.props(d, view, Color.WHITE).size() == 3 and GameWorksYard.seen(d, view).size() == 2, "%s: both are drawn, from above and in 2.5D" % what)
		ok(two.all(func(s): return Vector2((s["rect"] as Rect2i).get_center() - Vector2i(int(h["x"]), int(h["z"]))).length() < 24.0), "%s: by the green" % what)
		_clear(d, h, what)
		var lots: Array = (h["site"]["lots"] as Array).map(func(l): return Rect2i(int(l[0]), int(l[1]), int(l[2]), int(l[3])))
		hidden += two.filter(func(s): return GameWorksYard._shade(s["rect"], lots) > GameWorksYard.SHADE_COST).size()
		var searches := GameWorksYard.searches
		for i in 50:
			GameWorksYard.seen(d, view)
		ok(GameWorksYard.searches == searches and d.rng.state == state, "%s: worked out once, and with none of the dynasty's dice" % what)
		for i in range(7, (h["site"]["lots"] as Array).size()):   # the rest of its lots built on, one by one
			h["site"]["lots"][i][4] = "house"
			GameSettle.changed()
			GameSettle.sync(d)
			GameWorksYard.seen(d, view)
		ok(GameWorksYard.searches == searches and GameWorksYard.standing(d, h) == two, "%s: nor again as houses go up, and neither moves" % what)
		_clear(d, h, what + ", built up")
		GameWorksYard._spots.clear()
		ok(GameWorksYard.standing(d, h) == two, "%s: nor would they if it were" % what)
		ok(GameWorksYard.seen(d, Rect2i(int(h["x"]) + 400, int(h["z"]), 40, 40)).is_empty(), "%s: not seen from afar" % what)
	ok(n >= 3, "(%d settlements looked at)" % n)
	ok(hidden <= 1, "and they stand where the 2.5D view sees them, but where a full village has no such ground (%d of %d behind a house)" % [hidden, 2 * n])
	ok(GameWorksYard._shade(Rect2i(0, 0, 3, 3), [Rect2i(3, 3, 5, 4)]) > GameWorksYard._shade(Rect2i(0, 0, 3, 3), [Rect2i(6, 6, 5, 4)]) and GameWorksYard._shade(Rect2i(0, 0, 3, 3), [Rect2i(-6, -6, 5, 4), Rect2i(9, 9, 5, 4)]) == 0.0, "the nearer the house before it the worse the ground")


func test_stages() -> void:
	var d := _house()
	var h := _grown(d, 6)
	var id := str(h["id"])
	d.world.year = floorf(d.world.year) + 0.1
	ok(bool(GameWorks.start(d, id, "granary")["ok"]), "a granary is begun")
	GameSettle.sync(d)
	var s := GameWorksYard.standing(d, h)
	ok(s.size() == 1 and s[0]["stage"] == "scaffold", "its scaffolding goes up: %s" % str(s))
	var at: Rect2i = s[0]["rect"]
	d.world.year += 0.6
	GameSettle.sync(d)
	ok(GameWorksYard.standing(d, h)[0]["stage"] == "half_built", "then its walls")
	d.world.year += 0.5
	GameKingdom.on_years(d, 0.5, [])
	GameSettle.sync(d)
	s = GameWorksYard.standing(d, h)
	ok(GameWorks.has(h, "granary") and s[0]["stage"] == "done" and s[0]["rect"] == at, "and it stands on the same ground")
	ok(bool(GameWorks.start(d, id, "wayhouse")["ok"]) and GameWorksYard.standing(d, h).size() == 2, "the way-house next")
	GameWorks.stop(d, id)
	ok(GameWorksYard.standing(d, h).size() == 1, "stopped, its scaffolding is gone")
	GameWatch._write(h, {"lost": 1, "taken": 1, "foe": "bandits"})
	ok(GameWorksYard.standing(d, h).size() == 1, "what was built stands while the place is held")
	ok(GameWorksYard.seen(_house(5), _view(h)).is_empty(), "a house with no kingdom has none")


## Within a palisade, off its gates, and the market's stalls and the watch keep off it.
func test_ring() -> void:
	for sd in [7, 3]:
		var d := _house(sd)
		var h := _grown(d, 7)
		if h.is_empty():
			continue
		GameSettle.more_lots(d, h, 6, 2)
		_have(d, h, ["well", "granary", "wayhouse", "palisade"], {"market": 1, "more": 10})
		var id := str(h["id"])
		ok(not GameWalls.gates(id).is_empty() and GameWorksYard.standing(d, h).size() == 2, "seed %d: a palisade with gates, and both" % sd)
		_clear(d, h, "seed %d, palisade" % sd)
		var yard := {}
		for s in GameWorksYard.standing(d, h):
			GameWorksYard._mark(yard, s["rect"])
		ok(_market_noon(d, id), "(its market day)")
		var stalls := GameTownLife.stalls_in(d, _view(h))
		ok(stalls.size() == int(GameTownLife.setting("stalls")) and stalls.all(func(s): return not yard.has(Vector2i(int(s["x"]), int(s["z"])))), "every stall stands beside them")
		var spots := GameTownGuard.spots(h, d)
		ok(not (spots["posts"] as Array).is_empty() and (spots["posts"] as Array).all(func(p): return not yard.has(p["at"])), "nobody of the watch stands in them")


# ---------------------------------------------------------------- chartered towns

func test_towns() -> void:
	for sd in [7, 3, 77]:
		var d := _house(sd)
		for t in ["ironford", "hearthmere", "brinehaven"]:
			_town_has(_hold(d, t), d, "%s of seed %d" % [t, sd])


func test_old_towns() -> void:
	var d := _house(7, 0)
	for t in ["ironford", "hearthmere", "brinehaven"]:
		_town_has(_hold(d, t), d, "%s of an old save" % t)


func _town_has(h: Dictionary, d: GameDynasty, what: String) -> void:
	ok(GameWorksYard.standing(d, h).is_empty(), "%s: no granary, nothing drawn" % what)
	_have(d, h, ["granary"])
	var s := GameWorksYard.standing(d, h)
	ok(s.size() == 1 and GameWorksYard.seen(d, _view(h)).size() == 1 and WorksArt.props(d, _view(h, 60), Color.WHITE).any(func(p): return str(p["key"]).begins_with("yard_" + str(h["id"]))), "%s: its granary is drawn" % what)
	_clear(d, h, what)
	if not s.is_empty():
		ok(GameWalls.inside(str(h["id"]), (s[0]["rect"] as Rect2i).get_center()), "%s: within the walls" % what)
		var lay := GameTownLife.layout(d, str(h["id"]))
		ok(not ([lay["fire"]] + lay["stalls"]).any(func(t): return (s[0]["rect"] as Rect2i).has_point(t)), "%s: off the market" % what)
	# its well: drawn once it is built, on open ground within the walls, the granary where it was
	ok(GameWorldGen.is_nowhere(GameWorks.well(d, h)) and WorksArt.wells_in(d, _view(h)).is_empty(), "%s: no well before it is dug" % what)
	_have(d, h, ["granary", "well"])
	var w := GameWorks.well(d, h)
	ok(WorksArt.wells_in(d, _view(h)) == [w] and WorksArt.props(d, _view(h), Color.WHITE).any(func(p): return str(p["key"]) == "well_%d_%d" % [w.x, w.y]), "%s: its well is drawn, from above and in 2.5D" % what)
	ok(GameWorksYard.standing(d, h) == s and not s.is_empty() and not (s[0]["rect"] as Rect2i).grow(1).has_point(w), "%s: beside the granary, which has not moved" % what)
	ok(GameWalls.inside(str(h["id"]), w) and not GameTown.blocks(w.x, w.y) and not GameTown.street_at(w.x, w.y) and GameWalls.kind_at(w.x, w.y) == "", "%s: on open ground within the walls" % what)
	ok((GameTownGuard.spots(h, d)["posts"] as Array).all(func(p): return p["at"] != w), "%s: nobody of the watch is posted in it" % what)


# ---------------------------------------------------------------- the far towns

func test_far() -> void:
	var d := _house()
	var plain := _house()
	var towns := _far(d, 4)
	ok(towns.size() == 4, "(four far towns)")
	for p in towns:
		var id := str(p["id"])
		var h := _hold(d, id)
		var what := "%s (%s)" % [p["name"], id]
		_have(d, h, ["granary"], {"market": 1})
		GameFarPlaces.follow(d.seed_value, 0, 0)
		ok(GameWorks.market_places(d).is_empty() and GameTownLife.stalls(d).filter(func(s): return s["place"] == id).is_empty() and GameWorksYard.standing(d, h).is_empty(), "%s: far away it holds no market and nothing is worked out" % what)
		GameFarPlaces.follow(d.seed_value, int(p["x"]), int(p["z"]))
		GameFarPlaces.settle()
		ok(GameFarPlaces.raised(id) and GameWorks.market_places(d) == [id], "%s: near by it does" % what)
		ok(_market_noon(d, id), "%s: a market day comes round" % what)
		var stalls := GameTownLife.stalls_in(d, _view(h))
		ok(stalls.size() == int(GameTownLife.setting("stalls")), "%s: every stall is drawn (%d)" % [what, stalls.size()])
		var doors := GameTown.buildings(id).map(func(b): return b["door"])
		var mast := GameTownPlan.far_mast_tiles(d.seed_value, id).map(func(t): return t + Vector2i(int(p["x"]), int(p["z"])))
		for s in stalls:
			var t := Vector2i(int(s["x"]), int(s["z"]))
			ok(not GameTown.blocks(t.x, t.y) and GameWalls.kind_at(t.x, t.y) == "" and not t in mast and doors.all(func(o): return maxi(absi(o.x - t.x), absi(o.y - t.y)) > int(GameTownLife.setting("door_clear"))) and not GameWorldGen.tile(d, t.x, t.y)["water"], "%s: a stall is off the houses, doors, walls and mast: %s" % [what, t])
			ok(GameTownLife.stall_near(d, t.x, t.y + 1).get("place", "") == id, "and can be traded at")
		ok(GameTownLife.note(d, Vector2i(int(p["x"]), int(p["z"]))).contains(str(h["name"])), "%s: and the status says so" % what)
		ok(GameTownLife.squares_in_bunting(d).filter(func(q): return q["place"] == id).is_empty(), "%s: bunting is for festivals here" % what)
		ok(GameWorksYard.standing(d, h).size() == 1, "%s: its granary stands" % what)
		_clear(d, h, what)
		GameWatch._write(h, {"lost": 1, "taken": 1, "foe": "bandits"})
		ok(GameTownLife.stalls_in(d, _view(h)).is_empty(), "%s: held against the house it holds none" % what)
		GameWatch._write(h, {"lost": -1, "taken": -1, "foe": ""})
		GameWorks._write(h, {"market": -1})
		ok(GameTownLife.stalls_in(d, _view(h)).size() == int(GameFarLife.setting("stalls")) and stalls.size() > int(GameFarLife.setting("stalls")), "%s: with no market granted there are only the town's own" % what)
		plain.world_seconds = d.world_seconds
		ok(GameTownLife.stalls_in(plain, _view(h)).size() == int(GameFarLife.setting("stalls")), "%s: as for a house that does not hold it" % what)
		GameKingdom._put(d, "holdings", [])
	GameFarPlaces.follow(d.seed_value, 0, 0)


## At a stall of a far town nothing is asked less for than a shop there would pay.
func test_far_prices() -> void:
	var d := _house()
	var p: Dictionary = _far(d, 1)[0]
	var id := str(p["id"])
	var h := _hold(d, id)
	_have(d, h, [], {"market": 1})
	h["order"] = 100
	h["tax"] = "low"
	d.far_at = id
	var lm := {"id": "market:%s:0" % id, "kind": "merchant", "place": id, "area": "greenvale", "biome": "plains"}
	var under: Array = []
	for i in GameData.items:
		if float(GameItems.item_def(str(i)).get("price", 0)) > 0.0 and GameWildsTrade._asked(d, lm, str(i), GameWildsTrade.price_of(d, str(i))) < maxi(GameShops.best_price(d, str(i)), GameWildsTrade.sell_price(d, lm, str(i))):
			under.append(i)
	ok(under.is_empty(), "nothing is bought for less than it sells for: %s" % str(under.slice(0, 4)))


# ---------------------------------------------------------------- saves and replays

func test_save() -> void:
	var d := _house()
	var h := _grown(d, 6)
	_have(d, h, ["granary", "wayhouse"], {"market": 1})
	var one := JSON.stringify(d.to_dict())
	var print_ := GameReplay.fingerprint(d)
	var was := GameWorksYard.standing(d, h)
	GameWorksYard.seen(d, _view(h))
	WorksArt.props(d, _view(h), Color.WHITE)
	ok(JSON.stringify(d.to_dict()) == one and GameReplay.fingerprint(d) == print_, "looking at them changes nothing that is saved, nor a replay's fingerprint")
	ok(h["works"].keys() == ["market", "list", "doing", "more"], "and an old save's works are written as they were")
	GameWorksYard._spots.clear()
	var g := GameDynasty.from_dict(JSON.parse_string(one))
	GameSettle.sync(g)
	ok(GameWorksYard.standing(g, GameKingdom.holding(g, str(h["id"]))) == was and was.size() == 2, "loaded, they stand where they stood")


# ---------------------------------------------------------------- the pictures

func test_art() -> void:
	var seen: Array = []
	for id in GameWorksYard.ids():
		for stage in ["scaffold", "half_built", "done"]:
			var tex := WorksArt.yard_texture(id, stage, Vector2i(3, 3))
			var img := tex.get_image()
			ok(img.get_size() == Vector2i(48, 48) and img.get_used_rect().size.x >= 40 and img.get_used_rect().end.y >= 46 and img.get_pixel(0, 0).a == 0.0, "%s, %s: painted to its tiles, its foot on the ground" % [id, stage])
			ok(WorksArt.yard_texture(id, stage, Vector2i(3, 3)) == tex, "once")
			if stage == "done":
				seen.append(img.get_data())
	ok(seen.size() == 2 and seen[0] != seen[1], "a granary is not a way-house")
	var src := FileAccess.get_file_as_string("res://ui/play/sandbox_screen.gd")
	ok(SandboxScreen != null and src.contains("GameWorksYard.seen(d, view)") and src.contains("WorksArt.paint_yard("), "the view from above draws them")
