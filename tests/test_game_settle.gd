## The kingdom's second stage: a ruin raised again. The ground is judged only on asking, the lots stand on natural ground and shut nothing in,
## nothing of the land moves, people come only to homes built for them, and what one family raised never stands in another's world.
## Run: godot --headless --path . -s res://tests/test_game_settle.gd
extends SceneTree

const GraphicsSettings := preload("res://ui/play/graphics_settings.gd")
const GameApp := preload("res://ui/play/game_app.gd")
const KingdomPanel := preload("res://ui/play/kingdom_panel.gd")
const UiSettings := preload("res://ui/play/ui_settings.gd")
const SettleArt := preload("res://ui/play/settle_art.gd")
const World3DView := preload("res://ui/play/world3d_view.gd")

const SEEDS := 20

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
	GameDynasty.save_path = "user://test_settle.json"
	UiSettings.path = "user://test_settle_settings.cfg"
	for t in ["test_data", "test_ground", "test_offer", "test_raise", "test_homes", "test_people", "test_unhappy", "test_leaving", "test_elders", "test_folk", "test_two_houses", "test_save", "test_damaged", "test_west",
			"test_walk", "test_pictures", "test_maps", "test_far_streets"]:
		call(t)
	await test_reveal()
	await test_panel()
	print("settle tests: %d checks, %d failures" % [checks, fails])
	quit(1 if fails > 0 else 0)


func _house(gold: int = 100000, seed_value: int = 7) -> GameDynasty:
	var d := GameDynasty.new_game(seed_value, "Tess", "warrior", "faetouched", "human")
	d.pending_event = {}
	d.heir.gold = gold
	d.heir.age = 30.0
	GameCraft.add_material(d, "oak", 2000)
	GameCraft.add_material(d, "stone", 2000)
	return d


## The ruins of a house's home map where a town could be raised, nearest the middle first.
func _ruins(d: GameDynasty, n: int) -> Array:
	var mid := Vector2(GameWorldGen.home_bounds().get_center())
	for r in [130.0, 260.0, 520.0, 900.0]:
		var out: Array = GameWildsSites.within(d, mid.x, mid.y, r).filter(func(lm): return str(lm["kind"]) == "ruin" and GameSettle.place_error(d, lm) == "")
		if out.size() >= n or r == 900.0:
			return out.slice(0, n)
	return []


## A ruin found, searched and cleared, as a heir who had been there would leave it.
func _searched(d: GameDynasty, lm: Dictionary, cleared: bool = true) -> void:
	var id := str(lm["id"])
	d.wilds["found"] = d.wilds.get("found", []) + [id]
	var used: Dictionary = d.wilds.get("used", {})
	used[id] = {"gen": d.gen, "n": 1}
	d.wilds["used"] = used
	if cleared:
		GameWildsFights.mark_fought(d, lm)
		GameWildsFights.won(d, lm)


## The first ruin with room for `room` buildings or more, searched.
func _site(d: GameDynasty, room: int = 9) -> Dictionary:
	for lm in _ruins(d, 6) + _ruins(d, 40):
		if (GameSettle.survey(d, lm)["lots"] as Array).size() >= room:
			_searched(d, lm)
			return lm
	return {}


func _raised(d: GameDynasty, room: int = 9) -> Dictionary:
	var lm := _site(d, room)
	var res := GameSettle.raise_hall(d, lm, "Stonewick")
	ok(bool(res["ok"]), "the hall is raised: %s" % str(res))
	return GameKingdom.holding(d, GameSettle.id_of(lm))


func _years(d: GameDynasty, n: float) -> Array:
	var msgs: Array = []
	d.world.year += n
	GameKingdom.on_years(d, n, msgs)
	return msgs


## A settlement with `n` homes built and `filled` lived in.
func _grown(d: GameDynasty, n: int, filled: int, room: int = 9) -> Dictionary:
	var h := _raised(d, room)
	for i in n:
		h["site"]["lots"][i + 1][4] = "house"
		h["site"]["lots"][i + 1][5] = int(d.world.year)
	h["site"]["lots"][0][5] = int(d.world.year)
	h["homes"] = filled
	GameSettle.changed()
	return h


func test_data() -> void:
	ok((GameSettle.validate() + GameSettleFolk.validate()).is_empty(), "the data checks: %s" % str((GameSettle.validate() + GameSettleFolk.validate())))
	ok(GameSettle in GameKingdom.PARTS and GameKingdom.validate().is_empty(), "and is part of the kingdom's")
	var keep: Dictionary = GameSettle.data().duplicate(true)
	for case in [["survey", "lots_min", 1, "lots_min"], ["survey", "height", 6, "height"], ["home", "under_way", 0, "under_way"], ["settlers", "base", 90, "never pass 100"], ["people", "most", 0, "at least one"]]:
		GameSettle.data()[case[0]][case[1]] = case[2]
		ok((GameSettle.validate() + GameSettleFolk.validate()).any(func(p): return str(p).contains(case[3])), "%s.%s = %s is refused" % case.slice(0, 3))
		GameSettle._cache = keep.duplicate(true)
	GameSettle.data()["survey"]["hall_sizes"] = [[2, 1]]
	ok(not (GameSettle.validate() + GameSettleFolk.validate()).is_empty(), "a hall too small to stand in is refused")
	GameSettle._cache = {}


## A walker's way over the land with the bodies of the lots on it.
func _reached(d: GameDynasty, lots: Array, from: Vector2i, box: Rect2i) -> Dictionary:
	var ground := GamePath.world_ground(d, {}, GameWorldGen.MINE_SITE, false)
	var mover: Dictionary = GamePath.data()["movers"]["walker"]
	var bodies: Array = lots.map(func(l): return Rect2i(int(l[0]), int(l[1]), int(l[2]), int(l[3])))
	var seen := {from: true}
	var todo: Array = [from]
	while not todo.is_empty():
		var t: Vector2i = todo.pop_back()
		for o in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var q: Vector2i = t + o
			if seen.has(q) or not box.has_point(q) or bodies.any(func(r): return (r as Rect2i).has_point(q)) or not GamePath.passable(ground, Vector3i(q.x, GamePath.SURFACE, q.y), mover):
				continue
			if absi(GameWorldGen.height_at(d.seed_value, q.x, q.y) - GameWorldGen.height_at(d.seed_value, t.x, t.y)) > int(mover["max_climb"]):
				continue
			seen[q] = true
			todo.append(q)
	return seen


## Twenty worlds: every ruin a town is offered at has its lots on natural ground, apart, with a way from each door to the green and out.
func test_ground() -> void:
	var asked := 0
	var fit := 0
	var bad: Array = []
	for s in SEEDS:
		var d := _house(1000, 300 + s)
		for lm in _ruins(d, 1):
			asked += 1
			var found := GameSettle.survey(d, lm)
			if GameSettle.room_error(found) != "":
				continue
			fit += 1
			var lots: Array = found["lots"]
			var taken := {}
			var where := "%d %s" % [300 + s, lm["id"]]
			var green := Vector2i(int(found["green"][0]), int(found["green"][1]))
			if lots.size() > int(GameSettle.data()["survey"]["lots_max"]):
				bad.append(where + ": too many lots")
			for l in lots:
				var lo := 9999
				var hi := -9999
				for dz in int(l[3]):
					for dx in int(l[2]):
						var t := Vector2i(int(l[0]) + dx, int(l[1]) + dz)
						var g := GameWorldGen.tile(d, t.x, t.y)
						lo = mini(lo, int(g["height"]))
						hi = maxi(hi, int(g["height"]))
						if taken.has(t) or str(g["body"]) != "" or not (g["node"] as Dictionary).is_empty() or GameRoads.on_road(d, t.x, t.y) or GameTown.blocks(t.x, t.y) or GameGates.blocks(d, t.x, t.y) \
								or GameWildsSites.glyph_at(d, t.x, t.y) != "" or GameWorldGen.in_anchor_ground(t.x, t.y) or not GameRoads.post_at(d, t.x, t.y).is_empty():
							bad.append("%s: a lot stands on something at %s" % [where, t])
						taken[t] = true
				if hi - lo > 2:
					bad.append(where + ": a lot is not level")
			var half := int(GameSettle.data()["survey"]["reach"]) + 3
			var box := Rect2i(int(lm["x"]) - half, int(lm["z"]) - half, 2 * half + 1, 2 * half + 1)
			var before := _reached(d, [], green, box)
			var after := _reached(d, lots, green, box)
			for t in before:
				if not after.has(t) and not taken.has(t):
					bad.append("%s: %s was shut in" % [where, t])
					break
			if not after.keys().any(func(t): return t.x == box.position.x or t.y == box.position.y or t.x == box.end.x - 1 or t.y == box.end.y - 1):
				bad.append(where + ": no way out")
			for l in lots:
				var door := GameSettle.door_of(l)
				var lane := GameSettle.lane_of([l[0], l[1], l[2], l[3], "", 0, l[4]])
				if not after.has(door) or lane.back() != green or lane.any(func(t): return not after.has(t)):
					bad.append("%s: the door at %s has no lane" % [where, door])
	ok(bad.is_empty(), "every lot is on ground of its own: %s" % str(bad.slice(0, 5)))
	ok(asked >= SEEDS and float(fit) >= float(asked) * 0.7, "most ruins have room for a town (%d of %d)" % [fit, asked])


## The choice comes only at a ruin searched and cleared, and nothing judges the ground until it is asked.
func test_offer() -> void:
	var d := _house()
	var lm: Dictionary = _ruins(d, 1)[0]
	GameSettle._last = {}
	var n := GameSettle.surveys
	ok(GameSettle.use(d, lm).is_empty() and GameSettle.hint(d, lm) == "" and GameSettle.site_error(d, lm) != "", "nothing is offered at a ruin nobody has searched")
	_searched(d, lm, false)
	ok(str(GameWildsSites.use(d, lm).get("open", "")) == "kingdom" and GameWildsSites.hint(d, int(lm["x"]), int(lm["z"])) == GameSettle.text("offer_hint"), "once searched, Use offers the town")
	ok(GameSettle.site_error(d, lm) == GameSettle.text("foes"), "but what lives there must go first")
	var plan := GameSettle.fight_plan(d, lm)
	ok(not plan.is_empty() and not (plan["foes"] as Array).is_empty() and not bool(plan["ambush"]), "the heir can go in after it")
	GameWildsFights.mark_fought(d, lm)
	ok(GameSettle.fight_plan(d, lm).is_empty(), "not twice in a year")
	GameWildsFights.won(d, lm)
	ok(GameSettle.site_error(d, lm) == "" and GameSettle.fight_plan(d, lm).is_empty(), "a cleared ruin can be paced out")
	ok(GameSettle.surveys == n, "and all this judged no ground")
	d.heir.age = 12.0
	ok(GameSettle.site_error(d, lm) == GameKingdom.young_error(d) and GameSettle.site_error(d, lm) != "", "not by a child")
	d.heir.age = 30.0
	GameSettle.survey(d, lm)
	GameSettle.survey(d, lm)
	ok(GameSettle.surveys == n + 1, "asked twice, the ground is judged once")
	for a in GameWorldGen.anchors():
		if str(a["type"]) == "town":
			ok(GameSettle.place_error(d, {"id": "x", "kind": "ruin", "x": int(a["x"]) + 40, "z": int(a["z"])}) != "", "no town within sixty tiles of %s" % a["id"])
	var b := GameBuild.base()
	ok(b.is_empty() or GameSettle.place_error(d, {"id": "x", "kind": "ruin", "x": int(b["x"]) + 10, "z": int(b["z"])}) != "", "nor on the family's own ground")
	ok(GameSettle.place_error(d, {"id": "x", "kind": "camp", "x": 5000, "z": 0}) != "", "nor at any other landmark")


func test_raise() -> void:
	var d := _house()
	var lm := _site(d)
	var tiles := _land(d, lm)
	var found := GameSettle.survey(d, lm)
	var gold := GameSettle.hall_gold(d)
	for case in [["", "needs a name"], ["   ", "needs a name"], ["Hearthmere", "already"], ["hearthmere", "already"]]:
		ok(GameSettle.raise_error(d, lm, case[0], found).contains(case[1]), "the name '%s' will not do" % case[0])
	d.heir.gold = gold - 1
	ok(GameSettle.raise_error(d, lm, "Stonewick", found) != "" and not bool(GameSettle.raise_hall(d, lm, "Stonewick")["ok"]) and d.kingdom.is_empty(), "not without the gold")
	d.heir.gold = gold
	var oak := GameCraft.have(d, "oak")
	GameCraft.add_material(d, "oak", -oak + 39)
	ok(GameSettle.raise_error(d, lm, "Stonewick", found).contains("39"), "nor the timber")
	GameCraft.add_material(d, "oak", 1)
	var stone := GameCraft.have(d, "stone")
	GameCraft.add_material(d, "stone", -stone + 39)
	ok(GameSettle.raise_error(d, lm, "Stonewick", found).contains("39"), "nor the stone")
	GameCraft.add_material(d, "stone", 1)
	var res := GameSettle.raise_hall(d, lm, "  Stonewick\n")
	var h := GameKingdom.holding(d, GameSettle.id_of(lm))
	ok(bool(res["ok"]) and d.heir.gold == 0 and GameCraft.have(d, "oak") == 0 and GameCraft.have(d, "stone") == 0, "the hall costs what was said: %s" % str(res))
	ok(str(h["name"]) == "Stonewick" and int(h["homes"]) == 0 and int(h["paid"]) == gold and d.kingdom_gen == GameKingdom.CURRENT, "and the place is the house's")
	ok(h.keys() == ["id", "kind", "name", "x", "z", "arch", "since", "paid", "homes", "order", "low", "tax", "share", "chest", "feast", "site"] and h["site"].keys() == GameSettle.SITE_KEYS, "its record is in order")
	ok(int(h["site"]["lots"][0][5]) == GameSettle.done_year(d) and h["site"]["lots"].slice(1).all(func(l): return str(l[4]) == "" and int(l[5]) == 0), "only the hall is begun")
	ok(GameSettle.raised(d, lm) and GameWildsFights.plan(d, lm, "use").is_empty() and GameWildsFights.dwellers(d, lm, 1.0).is_empty(), "nothing lives in the stones any more")
	ok(str(GameWildsSites.use(d, lm).get("open", "")) == "kingdom", "Use at the old stones opens the kingdom")
	ok(GameSettle.hall_gold(d) == GameKingdom._gold(d, 600.0), "the next hall costs half as much again")
	GameSettle.sync(d)
	ok(GameTown.own_count() == 1 and GameTown.buildings(str(h["id"])).size() == 1 and str(GameTown.buildings(str(h["id"]))[0]["kind"]) == "scaffold", "a scaffold stands on the hall's lot")
	ok(_land(d, lm) == tiles, "and not a tile, tree or landmark has moved")
	d.world.year += 0.6
	GameSettle.sync(d)
	ok(str(GameTown.buildings(str(h["id"]))[0]["kind"]) == "half_built", "half a year on the walls stand")
	ok(_years(d, 1.0).any(func(m): return str(m).contains("hall of Stonewick is finished")), "the next year it is finished, and that is told")
	GameSettle.sync(d)
	ok(str(GameTown.buildings(str(h["id"]))[0]["kind"]) == "settle_hall" and _land(d, lm) == tiles, "the hall stands, on the same land")


## Every tile round a ruin and every landmark near it, as one number.
func _land(d: GameDynasty, lm: Dictionary) -> int:
	var out: Array = []
	for z in range(-22, 23):
		for x in range(-22, 23):
			var t := GameWorldGen.tile(d, int(lm["x"]) + x, int(lm["z"]) + z)
			out.append([t["biome"], t["height"], t["body"], str(t["node"]), GameWildsSites.glyph_at(d, int(lm["x"]) + x, int(lm["z"]) + z)])
	for o in GameWildsSites.within(d, float(lm["x"]), float(lm["z"]), 150.0):
		out.append(str(o))
	return hash(out)


func test_homes() -> void:
	var d := _house()
	var h := _raised(d)
	var id := str(h["id"])
	ok(GameSettle.home_error(d, id) == GameSettle.text("home_hall"), "the hall comes first")
	_years(d, 1.0)
	h["order"] = 60
	var gold := d.heir.gold
	var oak := GameCraft.have(d, "oak")
	ok(bool(GameSettle.build_home(d, id)["ok"]) and d.heir.gold == gold - GameSettle.home_gold(d) and GameCraft.have(d, "oak") == oak - 12, "a home costs its gold and timber")
	h["chest"] = 1000
	gold = d.heir.gold
	ok(bool(GameSettle.build_home(d, id)["ok"]) and int(h["chest"]) == 1000 - GameSettle.home_gold(d) and d.heir.gold == gold, "the town chest pays when it can")
	ok(not bool(GameSettle.build_home(d, id)["ok"]) and GameSettle.homes(h, GameKingdom._year(d))["building"] == 2, "two at once are all it can see to")
	var told := _years(d, 1.0)
	ok(told.any(func(m): return str(m).contains("2 new homes")), "both are told when they are done: %s" % str(told))
	while int(GameSettle.homes(h, GameKingdom._year(d))["free"]) > 0:
		var r := GameSettle.build_home(d, id)
		if not bool(r["ok"]):
			_years(d, 1.0)
			h["order"] = 60
	ok(GameSettle.home_error(d, id) == GameSettle.text("home_full", {"town": "Stonewick"}), "and no more than there is room for")


## Nobody lives where nothing is built; low taxes and good order bring people sooner; forty years never fill more than there is.
func test_people() -> void:
	var d := _house()
	var h := _grown(d, 0, 0)
	for i in 10:
		_years(d, 1.0)
		h["order"] = 60
	ok(int(h["homes"]) == 0, "nobody comes to a place with no homes")
	ok(GameSettle.no_reeve(h) and GameKingdom.reeve_of(d, h) == 0 and int(h["chest"]) == 0, "and an empty place owes nothing")
	h["site"]["road"] = 0
	h["order"] = 60
	ok(GameSettle.chance(h) == 35, "the plain chance is 35 in 100")
	h["tax"] = "low"
	h["order"] = 80
	h["site"]["road"] = 1
	ok(GameSettle.chance(h) == 70, "all in its favour, 70")
	h["tax"] = "high"
	h["order"] = 30
	ok(GameSettle.chance(h) == 0, "a high tax and low order bring nobody")
	for i in 6:
		h["site"]["lots"][i + 1][4] = "house"
		h["site"]["lots"][i + 1][5] = int(d.world.year)
	for i in 20:
		h["order"] = 34
		h["tax"] = "high"
		_years(d, 1.0)
	ok(int(h["homes"]) == 0, "none in twenty years")
	h["tax"] = "low"
	h["order"] = 80
	var most := 0
	var names := {}
	var told: Array = []
	for i in 40:
		var was := int(h["homes"])
		told.append_array(_years(d, 1.0))
		h["order"] = 80
		most = maxi(most, int(h["homes"]) - was)
		names[str(GameSettle.tier(int(h["homes"]))["name"])] = true
		ok(int(h["homes"]) <= int(GameSettle.homes(h, GameKingdom._year(d))["built"]), "never more homes lived in than stand")
	ok(int(h["homes"]) == 6 and most <= 2 and names.has("camp") and names.has("hamlet"), "they come one or two homes at a time until it is full (%d)" % int(h["homes"]))
	ok(told.any(func(m): return str(m).contains("cart") or str(m).contains("Cart")) and told.any(func(m): return str(m).contains("is a hamlet now")), "and both are told")
	ok(GameKingdom.reeve_of(d, h) == GameKingdom.reeve(d), "a hamlet keeps a reeve")
	# twenty years in one step are twenty years one by one
	var a := _house()
	var b := _house()
	for x in [a, b]:
		_grown(x, 6, 0)
	for i in 20:
		_years(a, 1.0)
	_years(b, 20.0)
	ok(JSON.stringify(a.kingdom) == JSON.stringify(b.kingdom), "twenty years at once are twenty years one by one")


func test_unhappy() -> void:
	var d := _house()
	var h := _grown(d, 6, 5)
	h["tax"] = "high"
	h["order"] = 24
	var told := _years(d, 1.0)
	ok(int(h["homes"]) == 4 and told.any(func(m): return str(m).contains("packed up")), "under 25 a family leaves in the year")
	h["order"] = 20
	h["low"] = 2
	var id := str(h["id"])
	h["tax"] = "high"
	told = _years(d, 1.0)
	ok(not GameKingdom.holds(d, id) and told.any(func(m): return str(m).contains("last people of Stonewick")), "and in the end all of them: %s" % str(told))
	GameSettle.sync(d)
	ok(GameTown.own_count() == 0 and GameSpaces.space(GameSpaces.root_id() + "/" + id).is_empty(), "nothing is left standing")


## Giving up returns part of the hall's gold and nothing else, and the ruin can be raised again at a loss.
func test_leaving() -> void:
	var d := _house()
	var h := _grown(d, 3, 2)
	var id := str(h["id"])
	var lm := GameWildsSites.get_landmark(d, "lm:" + id.trim_prefix("ruin:"))
	GameSettle.sync(d)
	var gold := d.heir.gold
	var oak := GameCraft.have(d, "oak")
	var stone := GameCraft.have(d, "stone")
	var res := GameKingdom.give_up(d, id)
	ok(bool(res["ok"]) and d.heir.gold - gold <= int(float(h["paid"]) * 0.4) and GameCraft.have(d, "oak") == oak and GameCraft.have(d, "stone") == stone, "at most two fifths of the hall's gold comes back: %s" % str(res))
	ok(GameSettle.sync(d) and GameTown.own_count() == 0 and not GameTown.blocks(int(h["site"]["lots"][0][0]), int(h["site"]["lots"][0][1])), "its buildings are gone at once")
	ok(GameSettle.offers(d, lm) and GameSettle.site_error(d, lm) == "" and d.kingdom.is_empty(), "the ruin is a ruin again")
	var before := d.heir.gold
	for i in 5:
		GameSettle.raise_hall(d, lm, "Stonewick")
		GameKingdom.give_up(d, id)
	ok(d.heir.gold < before, "raising and giving up makes no gold")


## While a child is heir the elders keep things as they are: nothing is raised or built, and nobody leaves.
func test_elders() -> void:
	var d := _house()
	var h := _grown(d, 4, 3)
	d.heir.age = 10.0
	h["order"] = 5
	for i in 5:
		_years(d, 1.0)
		d.heir.age = 10.0
		h["order"] = 5
	ok(int(h["homes"]) == 3 and GameKingdom.holds(d, str(h["id"])), "nobody leaves in the elders' years")
	ok(GameSettle.home_error(d, str(h["id"])) == GameKingdom.young_error(d), "and nothing is begun")


## The people are GameVillagers' like any: out by day along the lanes, home by night, with a name, a trade and a town to speak of.
func test_folk() -> void:
	var d := _house()
	var h := _grown(d, 7, 7)
	GameSettle.sync(d)
	var id := str(h["id"])
	var lanes := GameSettle.lane_tiles(h, GameKingdom._year(d))
	var seen := 0
	var off := 0
	for hour in [8.0, 10.0, 12.0, 14.0]:
		for w in GameVillagers.walkers_near(d, float(h["x"]), float(h["z"]), 30.0, hour):
			seen += 1
			ok(str(w["place"]) == id and str(w["job"]) != "", "each has a trade")
			if not lanes.has(Vector2i(floori(float(w["x"])), floori(float(w["z"])))):
				off += 1
	ok(seen >= 6 and off == 0, "people are about by day, on the lanes (%d seen, %d off them)" % [seen, off])
	ok(GameVillagers.walkers_near(d, float(h["x"]), float(h["z"]), 30.0, 2.0).is_empty(), "and nobody at two in the night")
	var lived := 0
	for b in GameTown.buildings(id):
		if str(b["kind"]) == "house" and not bool(b["dark"]):
			lived += 1
			for i in GameVillagers.residents(b).size():
				ok(GameVillagers.present(d, b, i, 2.0) and not GameVillagers.spot(b, i, 2.0, true).is_empty(), "by night they are in bed")
	ok(lived == 7, "every home lived in has its people")
	h["homes"] = 2
	GameSettle.changed()
	GameSettle.sync(d)
	ok(GameTown.buildings(id).filter(func(b): return str(b["kind"]) == "house" and bool(b["dark"])).size() == 5, "a home nobody lives in stays dark")
	var w: Dictionary = {"id": "x", "job_id": "farmer", "job": "Farmer", "work": "field", "race": "human", "class": "monk", "place": id, "gate": ""}
	ok(str(GameTalk._vals(d, w).get("town", "")) == "Stonewick", "they speak of the place by its name")


## Another house founded or loaded: nothing of the first one's stands, and the first one's comes back with it.
func test_two_houses() -> void:
	var a := _house()
	var h := _grown(a, 3, 3)
	GameSettle.sync(a)
	var body := Vector2i(int(h["site"]["lots"][0][0]), int(h["site"]["lots"][0][1]))
	ok(GameTown.blocks(body.x, body.y), "the hall blocks the way")
	var kept := JSON.stringify(a.to_dict())
	var b := _house(100, 7)
	ok(GameTown.own_count() == 0 and not GameTown.blocks(body.x, body.y) and GameSpaces.at_tile(body.x, body.y) == GameSpaces.root_id(), "a new house's world has nothing of the last one's")
	var n := GameSettle.builds
	GameSettle.sync(b)
	ok(GameSettle.builds == n and GameTown.own_count() == 0, "and with no kingdom nothing is even looked at")
	var c := GameDynasty.from_dict(JSON.parse_string(kept))
	GameSettle.sync(c)
	ok(GameTown.blocks(body.x, body.y) and GameTown.own_count() == 1, "loading the first brings its town back")
	n = GameSettle.builds
	GameDynasty.from_dict(JSON.parse_string(JSON.stringify(c.to_dict())))   # (looting a fight plays the search on a copy)
	GameSettle.sync(c)
	ok(GameTown.own_count() == 1 and GameSettle.builds == n, "a copy of the house being played changes nothing")
	var e := GameDynasty.from_dict(JSON.parse_string(JSON.stringify(b.to_dict())))
	GameSandbox.start(e)
	ok(GameTown.own_count() == 0, "walking in the second's world, the first's town is gone")
	GameSettle.sync(c)
	GameDynasty.save_path = "user://test_settle_b.json"
	b.save_to_disk()
	ok(GameDynasty.load_from_disk() != null and GameTown.own_count() == 0, "and so it is on loading a save")
	GameDynasty.save_path = "user://test_settle.json"


func test_save() -> void:
	var plain := _house()
	ok(not plain.to_dict().has("kingdom") or (plain.to_dict()["kingdom"] as Dictionary).is_empty(), "a house with no kingdom saves none")
	var d := _house(100_000_000)
	GameCraft.add_material(d, "oak", 100000)
	GameCraft.add_material(d, "stone", 100000)
	_grown(d, 5, 4)
	var one := JSON.stringify(d.to_dict())
	var again := JSON.stringify(GameDynasty.from_dict(JSON.parse_string(one)).to_dict())
	ok(one == again, "a settlement saves and loads byte for byte")
	for lm in _ruins(d, 60):
		if GameKingdom.holdings(d).size() >= 8:
			break
		if GameSettle.place_error(d, lm) == "" and GameSettle.room_error(GameSettle.survey(d, lm)) == "":
			_searched(d, lm)
			ok(bool(GameSettle.raise_hall(d, lm, GameSettle.suggest(d, lm, 0))["ok"]), "another is raised")
	for h in GameSettle.all(d):
		for l in h["site"]["lots"].slice(1):
			l[4] = "house"
			l[5] = 1
	var size := JSON.stringify(d.kingdom).length()
	print("eight settlements, every lot built: %d characters" % size)
	ok(GameKingdom.holdings(d).size() == 8 and size < 6144, "eight of them full take %d characters" % size)
	ok(not GameSettle.offers(d, _ruins(d, 1)[0]) , "and there is no ninth")


## A damaged record: what can be kept is, in place, and never a building on another or far from its ruin.
func test_damaged() -> void:
	var d := _house()
	var h := _grown(d, 5, 4)
	var good := JSON.stringify(h)
	var cases := {
		"no site": func(e): e.erase("site"), "a site of text": func(e): e["site"] = "x", "no lots": func(e): e["site"]["lots"] = [], "a far hall": func(e): e["site"]["lots"][0][0] = 99999,
		"an id of nowhere": func(e): e["id"] = "ruin:x:y", "an id with zeros": func(e): e["id"] = "ruin:007:5", "a town's kind": func(e): e["kind"] = "town", "no hall": func(e): e["site"]["lots"][0][4] = "house",
	}
	for c in cases:
		var e: Dictionary = JSON.parse_string(good)
		cases[c].call(e)
		var g := GameDynasty.from_dict(_with(d, e))
		ok(GameKingdom.holdings(g).is_empty(), "%s: the holding is let go" % c)
	var mends := {
		"too many people": [func(e): e["homes"] = 500, func(x): return int(x["homes"]) == 5],
		"people below none": [func(e): e["homes"] = -4, func(x): return int(x["homes"]) == 0],
		"two lots on one": [func(e): e["site"]["lots"][2] = e["site"]["lots"][1].duplicate(), func(x): return (x["site"]["lots"] as Array).size() == (h["site"]["lots"] as Array).size() - 1],
		"a lane of rubbish": [func(e): e["site"]["lots"][1][6] = "NNQ", func(x): return str(x["site"]["lots"][1][6]) == ""],
		"a lane to nowhere": [func(e): e["site"]["lots"][1][6] = "NNNNNNNNNNNN", func(x): return str(x["site"]["lots"][1][6]) == ""],
		"another place's tile": [func(e): e["x"] = 5; e["z"] = 5, func(x): return int(x["x"]) == int(h["x"]) and int(x["z"]) == int(h["z"])],
		"no name": [func(e): e["name"] = [], func(x): return str(x["name"]) != ""],
		"a green far away": [func(e): e["site"]["green"] = [1e9, 4], func(x): return absi(int(x["site"]["green"][0]) - int(h["x"])) <= 4],
		"unknown words": [func(e): e["site"]["more"] = 1, func(x): return x["site"].keys() == GameSettle.SITE_KEYS],
	}
	for c in mends:
		var e: Dictionary = JSON.parse_string(good)
		mends[c][0].call(e)
		var g := GameDynasty.from_dict(_with(d, e))
		ok(GameKingdom.holdings(g).size() == 1 and mends[c][1].call(GameKingdom.holdings(g)[0]), "%s is mended" % c)
		GameSettle.sync(g)
		ok(JSON.stringify(GameDynasty.from_dict(JSON.parse_string(JSON.stringify(g.to_dict()))).to_dict()) == JSON.stringify(g.to_dict()), "%s: and stays mended" % c)


func _with(d: GameDynasty, e: Dictionary) -> Dictionary:
	var s: Dictionary = JSON.parse_string(JSON.stringify(d.to_dict()))
	s["kingdom"]["holdings"] = [e]
	return s


## A ruin west of the middle of the world keeps what was done there, and its town, over a save.
func test_west() -> void:
	var d := _house()
	var lm := {}
	for i in 60:   # (landmarks stand beyond the home map only in the far world's wilds)
		for p in GameFarPlaces.places_of(d.seed_value, Vector2i(-8 - i % 10, -20 + i / 10)):
			if str(p["type"]) == "wilds" and lm.is_empty():
				GameFarPlaces.follow(d.seed_value, int(p["x"]), int(p["z"]))
				for o in GameWildsSites.within(d, float(p["x"]), float(p["z"]), 250.0):
					if lm.is_empty() and str(o["kind"]) == "ruin" and GameSettle.place_error(d, o) == "" and GameSettle.room_error(GameSettle.survey(d, o)) == "":
						lm = o
	ok(not lm.is_empty() and int(lm["x"]) < 0 and int(lm["z"]) < 0, "there is a ruin in the far north-west")
	_searched(d, lm)
	var g := GameDynasty.from_dict(JSON.parse_string(JSON.stringify(d.to_dict())))
	ok(GameWildsSites.is_found(g, str(lm["id"])) and not GameWildsSites.used_info(g, str(lm["id"])).is_empty() and GameWildsFights.cleared(g, str(lm["id"])), "found, searched and cleared, it stays so")
	ok(bool(GameSettle.raise_hall(g, lm, "Westwick")["ok"]), "a town is raised there")
	g = GameDynasty.from_dict(JSON.parse_string(JSON.stringify(g.to_dict())))
	ok(GameSettle.raised(g, lm) and str(GameKingdom.holding(g, GameSettle.id_of(lm))["name"]) == "Westwick", "and is there after a save")
	ok(not GameFarTravel.mark(g, GameSettle.id_of(lm)).is_empty() and GameWorldMap.markers(g).size() == GameWorldMap.markers(_house()).size(), "and on the far map, not the home one")


## Walking there: the heir is never shut in a building that has gone up, the way to each door is open, no creature comes from a hamlet up, and
## standing still costs one comparison.
func test_walk() -> void:
	var d := _house()
	var h := _grown(d, 6, 0, 8)
	var id := str(h["id"])
	var hall: Array = h["site"]["lots"][0]
	d.sandbox_at = {"x": int(hall[0]) + 1, "z": int(hall[1]) + 1, "gen": d.gen, "place": str(d.world.location)}
	var sb := GameSandbox.start(d)
	ok(not GameTown.blocks(sb.heir.x, sb.heir.y), "a heir who stood on a lot is set before its door (%s)" % sb.heir)
	sb.heir = GameSettle.door_of(hall)
	sb.refresh()
	ok(sb.town_id() == id and sb.town_here() == "Stonewick", "the place knows itself: %s" % sb.town_here())
	ok(not sb.in_town(sb.heir.x, sb.heir.y), "a camp keeps nothing off")
	h["homes"] = 3
	GameSettle.changed()
	sb.refresh()
	ok(sb.in_town(sb.heir.x, sb.heir.y), "a hamlet does")
	h["site"]["lots"][7][4] = "house"   # a home begun where the heir stands
	h["site"]["lots"][7][5] = GameSettle.done_year(d)
	var lot: Array = h["site"]["lots"][7]
	sb.heir = Vector2i(int(lot[0]) + 1, int(lot[1]) + 1)
	GameSettle.changed()
	sb.refresh()
	ok(sb.heir == GameSettle.door_of(lot), "a heir standing where a home goes up is set at its door")
	var from := Vector2i(int(h["x"]), int(h["z"]) - 21)
	var ground := GamePath.world_ground(d)
	for r in range(18, 26):   # a tile outside that can be stood on
		for t in [Vector2i(0, -r), Vector2i(r, 0), Vector2i(0, r), Vector2i(-r, 0)]:
			if GamePath.passable(ground, Vector3i(int(h["x"]) + t.x, GamePath.SURFACE, int(h["z"]) + t.y), GamePath.data()["movers"]["walker"]):
				from = Vector2i(int(h["x"]), int(h["z"])) + t
	for b in GameTown.buildings(id):
		var door: Vector2i = b["door"]
		ok(bool(GamePath.find(ground, Vector3i(from.x, GamePath.SURFACE, from.y), Vector3i(door.x, GamePath.SURFACE, door.y), "walker", 20000).get("found", false)), "a walker reaches the door at %s" % door)
	var n := GameSettle.builds
	var s := GameSettle.surveys
	for i in 50:
		sb.refresh()
	ok(GameSettle.builds == n and GameSettle.surveys == s, "standing there fills nothing again and judges no ground")


func test_pictures() -> void:
	var d := _house()
	var h := _grown(d, 5, 4)
	h["site"]["lots"][6][4] = "house"
	h["site"]["lots"][6][5] = GameSettle.done_year(d)
	h["site"]["came"] = GameKingdom._year(d)
	GameSettle.sync(d)
	var view := Rect2i(int(h["x"]) - 25, int(h["z"]) - 25, 50, 50)
	var green := Vector2i(int(h["site"]["green"][0]), int(h["site"]["green"][1]))
	var list := GameTraffic.paved_in(d, Rect2i(green.x - 8, green.y - 8, 16, 16))
	ok(not list.is_empty() and GameTraffic.glyph_at(d, list, green.x, green.y).begins_with("trail_"), "the lanes are drawn")
	ok(GameTraffic.paved_in(d, Rect2i(green.x + 200, green.y, 16, 16)).is_empty(), "and only near them is anything asked")
	d.world_seconds = 0.0
	var kinds := {}
	for hour in 24:
		d.world_seconds = float(GameDay.setting("day_seconds")) * float(hour) / 24.0
		for it in SettleArt.items_in(d, view):
			kinds[str(it["what"])] = true
	ok(kinds.has("smoke") and kinds.has("cart") and not kinds.has("fire"), "a hamlet has smoke and the settlers' cart: %s" % str(kinds.keys()))
	h["homes"] = 0
	GameSettle.changed()
	GameSettle.sync(d)
	ok(SettleArt.items_in(d, view).any(func(it): return str(it["what"]) == "fire"), "a camp has its fire")
	ok(SettleArt.items_in(_house(), view).is_empty(), "a house with no kingdom draws nothing")
	for kind in ["settle_hall", "scaffold", "half_built"]:
		for size in GameSettle.data()["survey"]["hall_sizes"] + GameSettle.data()["survey"]["home_sizes"]:
			var img := BuildingArt.image(kind, 0, int(size[0]), int(size[1]))
			ok(img.get_size() == Vector2i(int(size[0]), int(size[1])) * BuildingArt.TILE and img.get_used_rect().size.x > 30, "%s has a picture at %s" % [kind, size])
	ok(BuildingArt.inside("scaffold") == null and BuildingArt.inside("half_built") == null and BuildingArt.inside("settle_hall", 0, 7, 5) != null, "only what is finished has an inside")
	ok(bool(World3DView.building_look({"id": "a", "kind": "scaffold", "style": 0, "w": 5, "h": 4, "place": "x", "people": []})["board"]), "and in 2.5D its frame is open")


func test_maps() -> void:
	var d := _house()
	var n := GameWorldMap.markers(d).size()
	var h := _grown(d, 3, 3)
	var ms := GameWorldMap.markers(d)
	ok(ms.size() == n + 1 and str(ms.back()["name"]) == "Stonewick" and str(ms.back()["kind"]) == "settled", "it is on the map")
	ok(GameWorldMap.town_markers(d).all(func(m): return str(m["id"]) != str(h["id"])), "but no carriage goes there")
	ok(GameFarTravel.marks(d, GameWorldGen.bounds()).all(func(m): return str(m["id"]) != str(h["id"])), "and not twice")


## In a far town the house holds, some of its people are seen in the streets; their ways are found once.
func test_far_streets() -> void:
	var d := _house()
	var t := {}
	for i in 400:
		for p in GameFarPlaces.places_of(7, Vector2i(-20 + i % 20, -20 + i / 20)):
			if str(p["type"]) == "town" and t.is_empty():
				t = p
	GameFarPlaces.follow(d.seed_value, int(t["x"]), int(t["z"]))
	var id := str(t["id"])
	var before := GameVillagers.walkers_near(d, float(t["x"]), float(t["z"]), 60.0, 12.0).size()
	GameKingdom._put(d, "holdings", [{"id": id, "kind": "town", "name": t["name"], "x": int(t["x"]), "z": int(t["z"]), "arch": str(t["archetype"]), "since": 1, "paid": 100, "homes": 10, "order": 60, "low": 0, "tax": "fair", "share": 0, "chest": 0, "feast": -1}])
	for i in 30:
		GameVillagers.walkers_near(d, float(t["x"]), float(t["z"]), 60.0, 12.0)
	var n := GameSettleFolk.routes
	var after := GameVillagers.walkers_near(d, float(t["x"]), float(t["z"]), 60.0, 12.0)
	ok(after.size() > before and GameSettleFolk.routes == n and n <= int(GameSettle.data()["far_strollers"]), "its people are about (%d, from %d), %d ways found" % [after.size(), before, n])
	ok(after.all(func(w): return not GameTown.blocks(floori(float(w["x"])), floori(float(w["z"])))), "none of them in a wall")
	GameKingdom.give_up(d, id)
	ok(GameVillagers.walkers_near(d, float(t["x"]), float(t["z"]), 60.0, 12.0).size() == before, "and no more once it is given up")


# ---------------------------------------------------------------- the panel

func _words(n: Node) -> String:
	var out := ""
	for l in n.find_children("*", "Label", true, false):
		out += (l as Label).text + "\n"
	for b in n.find_children("*", "Button", true, false):
		out += (b as Button).text + "\n"
	return out


func _press(p: Node, node_name: String, frames: int = 2) -> void:
	var b := p.find_child(node_name, true, false) as Button
	ok(b != null and not b.disabled, "%s can be pressed" % node_name)
	if b != null and not b.disabled:
		b.grab_focus()
		b.pressed.emit()
	for i in frames:
		await process_frame


## From the open world: Use at the ruin, drive out what lives there, pace it out, name it, raise it, and build.
## A building still going up has no roof to lift and no rooms to show: with the heir beside it, behind it or on its doorstep it stands whole, in both views.
func test_reveal() -> void:
	root.size = Vector2i(1280, 720)
	var app: Node = GameApp.new()
	root.add_child(app)
	await process_frame
	app.closed_badly = false
	app.new_game("Tess", "warrior", "faetouched", 7)
	await process_frame
	var d: GameDynasty = app.dynasty
	d.pending_event = {}
	d.heir.gold = 100000
	d.heir.age = 30.0
	GameCraft.add_material(d, "oak", 500)
	GameCraft.add_material(d, "stone", 500)
	var view := GraphicsSettings.world_view()
	var h := _raised(d)
	var year := floorf(d.world.year)
	h["site"]["lots"][0][5] = int(year) + 1
	h["site"]["lots"][1][4] = "house"
	h["site"]["lots"][1][5] = int(year) + 1
	for part in [["scaffold", 0.1], ["half_built", 0.8]]:
		d.world.year = year + part[1]
		GameSettle.changed()
		for look in ["top", "25d"]:
			GraphicsSettings.set_world_view(look)
			app.show_sandbox()
			for i in 2:
				await process_frame
			var map: Node = app.current
			map.sb.creatures.clear()
			map.sb.rest_until = INF
			var mine: Array = GameSettle.buildings_of(d, h)
			ok(mine.size() == 2 and mine.all(func(b): return str(b["kind"]) == part[0]), "the hall and a home stand as '%s'" % part[0])
			for b in mine:
				var r := Rect2i(int(b["x"]), int(b["z"]), int(b["w"]), int(b["h"]))
				var door := GameSettle.door_of([b["x"], b["z"], b["w"], b["h"]])
				for spot in [Vector2i(r.position.x - 1, r.position.y + 1), Vector2i(r.position.x + 1, r.position.y - 1), door]:
					map.sb.heir = spot
					map.sb.refresh()
					map._process(0.0)
					map.overlay.queue_redraw()
					await process_frame
					await process_frame
					ok(GameReveal.alpha(GameReveal.distance_to(r, spot.x + 0.5, spot.y + 0.5)) < 1.0, "the heir is near enough to lift a roof")
					if look == "top":
						ok(BuildingArt.inside(str(b["kind"]), int(b["style"]), r.size.x, r.size.y) == null, "from above there is no inside to fade to, so it is painted whole")
						continue
					map.view3d.finish()
					map.view3d._reveal()
					var rec: Dictionary = map.view3d.buildings.get(str(b["id"]), {})
					ok(not rec.is_empty() and rec["roof"] == null and rec["cut"] == null and rec["walls"] != null and rec["walls"].visible and rec["walls"].transparency == 0.0, "in 2.5D '%s' keeps its frame, whole, with the heir at %s" % [part[0], spot])
	GraphicsSettings.set_world_view(view)
	app.queue_free()
	await process_frame


func test_panel() -> void:
	root.size = Vector2i(1280, 720)
	var app: Node = GameApp.new()
	root.add_child(app)
	await process_frame
	app.closed_badly = false
	app.new_game("Tess", "warrior", "faetouched", 7)
	await process_frame
	var d: GameDynasty = app.dynasty
	d.pending_event = {}
	d.heir.gold = 5000
	d.heir.age = 30.0
	GameCraft.add_material(d, "oak", 200)
	GameCraft.add_material(d, "stone", 200)
	var lm := _site(d)
	d.wilds.erase("cleared")
	d.wilds.erase("fought")
	app.show_sandbox()
	for i in 3:
		await process_frame
	var map: Node = app.current
	map.sb.creatures.clear()
	map.sb.heir = Vector2i(int(lm["x"]), int(lm["z"]) + 2)
	map.sb.refresh()
	map._use()
	await process_frame
	var p := _open_panel(map)
	ok(p != null and p.site == str(lm["id"]) and _words(p).contains(GameSettle.text("heading")), "Use at the ruin opens the panel on it")
	ok(p != null and p.find_child("Drive", true, false) != null and p.find_child("Pace", true, false) == null, "what lives there comes first")
	await _press(p, "Drive")
	ok(d.battle != null, "driving it out is a fight")
	d.battle = null
	map.sb.fight_site = {}
	GameWildsFights.won(d, lm)
	for c in map.get_children():
		if c.get_script() == KingdomPanel:
			c.queue_free()
	await process_frame
	p = KingdomPanel.new()
	p.dynasty = d
	p.place = ""
	p.site = str(lm["id"])
	p.sandbox = map.sb
	root.add_child(p)
	await process_frame
	var n := GameSettle.surveys
	GameSettle._last = {}
	await _press(p, "Pace", 1)
	ok(_words(p).contains("paces out"), "the panel says the ground is being paced out")
	for i in 4:
		await process_frame
	ok(GameSettle.surveys == n + 1 and _words(p).contains("room for a hall"), "and then how much room there is")
	var e := p.find_child("TownName", true, false) as LineEdit
	var first := e.text
	ok(first != "", "a name is offered: %s" % first)
	await _press(p, "OtherName")
	e = p.find_child("TownName", true, false) as LineEdit
	ok(e.text != "" and e.text != first, "and another: %s" % e.text)
	e.text = "Hearthmere"
	e.text_changed.emit(e.text)
	await _press(p, "Raise")
	ok(_words(p).contains("already") and p.find_child("AskYes", true, false) == null, "a taken name is refused")
	e = p.find_child("TownName", true, false) as LineEdit
	e.text = "Emberfold"
	e.text_changed.emit(e.text)
	await _press(p, "Raise")
	ok(p.get_viewport().gui_get_focus_owner() != null and str(p.get_viewport().gui_get_focus_owner().name) == "AskNo", "it is asked first, with the safe answer in hand")
	await _press(p, "AskYes")
	var id := GameSettle.id_of(lm)
	ok(GameKingdom.holds(d, id) and str(GameKingdom.holding(d, id)["name"]) == "Emberfold" and _words(p).contains("Emberfold, a camp"), "the hall is begun and the card is there")
	ok(p.get_viewport().gui_get_focus_owner() != null and p.is_ancestor_of(p.get_viewport().gui_get_focus_owner()), "the focus stays in the panel")
	var h := GameKingdom.holding(d, id)
	h["site"]["lots"][0][5] = 0
	GameSettle.changed()
	p._build()
	var key: String = p._node(id)
	await _press(p, "Home_" + key)
	ok(int(GameSettle.homes(h, GameKingdom._year(d))["building"]) == 1, "a home is begun from the card")
	h["homes"] = 0
	h["site"]["lots"][1][5] = 0
	p._build()
	ok(_words(p).contains("in 100 chance"), "and why people come is said: %s" % _words(p))
	await _press(p, "GiveUp_" + key)
	ok(_words(p).contains("the ruin is a ruin again"), "giving it up is asked in its own words")
	await _press(p, "AskYes")
	ok(GameKingdom.holdings(d).is_empty(), "and done")
	p.queue_free()
	await process_frame
	app.queue_free()
	await process_frame


func _open_panel(map: Node) -> Control:
	for c in map.get_children():
		if c.get_script() == KingdomPanel:
			return c
	return null
