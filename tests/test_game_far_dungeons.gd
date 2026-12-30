## The dungeons of the far world (GameFarDungeons, data/world/far_dungeons.json): the data and ways to break it; every dungeon of the far blocks a
## real one, purely from (seed, place): its model, floors and danger, how they spread and rise with the distance; every floor whole; its door,
## the entrance's body and pictures; what the door's hint, the journal and the map's card say; going down to the guardian and out by the
## bottom with the party; creatures of its land; chests by how hard it is; no legend, key, lock, captive or unique thing of the six (its own: test_game_far_finds.gd); marks
## saved, bounded and read back; saves made inside or from before (a cave there, ore in its cart, a heir on the entrance's ground); replays;
## nothing worked out until the heir is near; no die of the dynasty's; and the six as they were.
## Run: godot --headless --path . -s res://tests/test_game_far_dungeons.gd
extends SceneTree

const FD := preload("res://core/game/game_far_dungeons.gd")
const World3DView := preload("res://ui/play/world3d_view.gd")
const WorldMapPanel := preload("res://ui/play/world_map_panel.gd")
const SEED := 5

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
	ok(FD.validate().is_empty(), "the data is sound: %s" % str(FD.validate()))
	for t in ["test_breaks", "test_spec", "test_floors", "test_models", "test_door", "test_told", "test_down", "test_creatures", "test_loot", "test_marks", "test_saves",
			"test_replay", "test_views", "test_card", "test_six"]:
		var t0 := Time.get_ticks_msec()
		GameFarPlaces.reset()
		await call(t)
		print("  (%s: %.1f s)" % [t, float(Time.get_ticks_msec() - t0) / 1000.0])
	GameFarPlaces.reset()
	print("far dungeon tests: %d checks, %d failures" % [checks, fails])
	quit(1 if fails > 0 else 0)


func _dyn(gen: int = 60, seed_value: int = SEED) -> GameDynasty:
	var d := GameDynasty.new_game(seed_value, "Tess", "warrior", "faetouched", "human")
	d.pending_event = {}
	d.gen = gen
	GameWorldGen.sync(d)
	return d


## The dungeons of the blocks in a square of the far world, in order.
func _some(n: int, from := Vector2i(-20, -20)) -> Array:
	var out: Array = []
	for i in 400:
		for p in GameFarPlaces.places_of(SEED, from + Vector2i(i % 20, i / 20)):
			if str(p["type"]) == "dungeon":
				out.append(p)
		if out.size() >= n:
			break
	return out.slice(0, n)


## Up to `n` dungeons of blocks `lo` to `hi` blocks from home, all round it.
func _band(lo: int, hi: int, n: int) -> Array:
	var out: Array = []
	for i in 400:
		var r := float(lo) + float(hi - lo) * fmod(float(i) * 0.618, 1.0)
		var b := Vector2i(Vector2(r, 0.0).rotated(float(i) * 2.4))
		for p in GameFarPlaces.places_of(SEED, b) if GameFarPlaces.exists(b) else []:
			if str(p["type"]) == "dungeon" and not out.any(func(q): return q["id"] == p["id"]):
				out.append(p)
		if out.size() >= n:
			break
	return out.slice(0, n)


## The first dungeon whose spec holds.
func _that(cond: Callable, from := Vector2i(-20, -20)) -> Dictionary:
	for i in 400:
		for p in GameFarPlaces.places_of(SEED, from + Vector2i(i % 20, i / 20)):
			if str(p["type"]) == "dungeon" and cond.call(FD.make(SEED, p)):
				return FD.make(SEED, p)
	return {}


func _at(d: GameDynasty, s: Dictionary) -> GameSandbox:
	var sb := GameSandbox.start(d)
	sb.heir = Vector2i(int(s["x"]), int(s["z"]))
	sb.creatures = []
	sb.refresh()
	return sb


func _bottom(sb: GameSandbox) -> void:
	while GameDungeonFloors.stairs(sb.space)["down"] != GameDungeonFloors.NOWHERE:
		sb.heir = GameDungeonFloors.stairs(sb.space)["down"]
		if not bool(sb.use().get("ok", false)):
			return


# ---------------------------------------------------------------- the data

func test_breaks() -> void:
	var ways := {
		"no floors": func(x): x.erase("floors"),
		"nine floors": func(x): x["floors"]["9"] = 1,
		"a floor count of no weight": func(x): x["floors"]["2"] = 0,
		"danger that falls with the distance": func(x): x["settings"]["far"] = 0.7,
		"a floor no harder than the last": func(x): x["settings"]["level_per_floor"] = 0,
		"no bound on the marks": func(x): x["settings"].erase("marks_max"),
		"a rank with no word": func(x): x["ranks"][1].erase("word"),
		"ranks out of order": func(x): x["ranks"][2]["up_to"] = 0.5,
		"a harder rank that pays less": func(x): x["ranks"][4]["guardian"] = "plain",
		"a last rank that stops short": func(x): x["ranks"][4]["up_to"] = 1.6,
		"a chest tier that is none": func(x): x["ranks"][0]["tier_most"] = "golden",
		"a name with no model": func(x): x["likes"].erase("Crypt"),
		"a model that is no dungeon": func(x): x["likes"]["Crypt"]["hearthmere"] = 1,
		"a land that is none": func(x): x["lands"]["moon"] = {},
		"a land left out": func(x): x["lands"].erase("swamp"),
		"a first word no dungeon has": func(x): x["firsts"]["Shiny"] = {},
		"a guardian with no name": func(x): x["titles"]["emberpeak"] = ["Keeper"],
		"a model with no lairs": func(x): x["lairs"].erase("the_rift"),
		"a feature nobody has": func(x): x["features"]["a pie"] = "Warm.",
		"no words at the door": func(x): x["text"].erase("hint_door"),
	}
	for w in ways:
		var x: Dictionary = FD.data().duplicate(true)
		ways[w].call(x)
		ok(not FD.problems(x).is_empty(), "%s is refused" % w)


# ---------------------------------------------------------------- what each is

func test_spec() -> void:
	var d := _dyn()
	var list := _some(300) + _band(3, 20, 120) + _band(60, 85, 120)
	ok(list.size() > 400, "%d far dungeons" % list.size())
	var floors := {}
	var ranks := {}
	var like := {}
	var by_far := {"near": [], "far": []}
	for p in list:
		var s := FD.make(SEED, p)
		floors[s["floors"]] = int(floors.get(s["floors"], 0)) + 1
		ranks[s["rank"]] = int(ranks.get(s["rank"], 0)) + 1
		like[s["like"]] = int(like.get(s["like"], 0)) + 1
		if float(s["away"]) < 13000.0:
			by_far["near"].append(float(s["danger"]))
		elif float(s["away"]) > 30000.0:
			by_far["far"].append(float(s["danger"]))
		ok(float(s["bottom"]) >= float(s["danger"]) and float(s["bottom"]) <= FD.setting("bottom_most") + 0.001, "%s: the bottom is the hardest, within reason (%.2f)" % [s["name"], s["bottom"]])
		ok(FD.of(str(p["id"])) == s, "asked by its id it is the same: %s" % p["id"])
	var n := float(list.size())
	ok(floors.keys().max() >= 7 and floors.keys().min() == 1, "from one floor to seven or eight: %s" % str(floors))
	ok(float(int(floors[2]) + int(floors[3]) + int(floors[4])) / n > 0.6 and float(int(floors.get(7, 0)) + int(floors.get(8, 0))) / n < 0.1, "most have two to four, the deepest are rare")
	ok(ranks.size() == (FD.data()["ranks"] as Array).size(), "from easy to deadly: %s" % str(ranks))
	ok(like.size() == 6, "of every kind there is: %s" % str(like))
	var mean := func(a: Array) -> float: return a.reduce(func(x, y): return x + y, 0.0) / float(a.size())
	ok(by_far["near"].size() > 20 and by_far["far"].size() > 20 and mean.call(by_far["near"]) + 0.08 < mean.call(by_far["far"]), "harder further out (%.2f, %.2f)" % [mean.call(by_far["near"]), mean.call(by_far["far"])])
	ok(by_far["near"].max() > by_far["far"].min(), "and still not alike anywhere")
	# another seed's are others; an id that is none is nothing
	var one := str(list[0]["id"])
	var before := FD.of(one)
	GameDungeonPlan.use(99, GameDungeonPlan.CURRENT)
	ok(FD.of(one) != before, "another world's are its own")
	GameDungeonPlan.use_world(d)
	ok(FD.of(one) == before, "and this one's come back the same")
	for bad in ["far:0:0:dungeon:0", "far:-20:-20:dungeon:99", "far:x:1:dungeon:0", "far:99999:0:dungeon:0", "far:-20:-20:town:0"]:
		ok(FD.of(bad).is_empty() and GameSpaces.space("world/" + bad).is_empty(), "'%s' is no far dungeon" % bad)


## Every floor of twenty-odd dungeons: laid out by a plan, whole, its stairs and its lair where they should be, and the same again.
func test_floors() -> void:
	var d := _dyn()
	var n := 0
	var once := {}
	for p in _some(16) + [_that(func(s): return int(s["floors"]) == 1), _that(func(s): return int(s["floors"]) >= 7)]:
		var id := str(p["id"])
		var count := GameDungeonFloors.count(id)
		ok(count == FD.floors(id) and GameDungeons.is_dungeon("world/" + id), "%s is a dungeon of %d" % [p["name"], count])
		for f in range(1, count + 1):
			n += 1
			var sp := GameDungeonFloors.space_of(id, f)
			var plan := GameDungeonFloors.plan(id, f)
			var lay := GameDungeons.layout(sp)
			ok(int(plan["attempt"]) >= 0 and GameDungeons.solvable(sp), "%s: a plan that can be walked" % sp)
			ok((plan["rooms"] as Array).all(func(rm): return GameDungeonFloors.floor_of_key(str(rm["id"])) == f) and GameSpaces.entrance_room(sp) == "f%d_landing" % f, "%s: its rooms are this floor's" % sp)
			ok((lay["boss"] as Dictionary).is_empty() == (f < count), "%s: a lair on the last floor alone" % sp)
			ok(lay["people"].all(func(q): return q["id"] == GameFarFinds.CAPTIVE) and lay["locks"].all(func(l): return l["id"] == GameFarFinds.LOCK and l["key"] == GameFarFinds.KEY)
				and lay["containers"].all(func(c): return str(c.get("key", GameFarFinds.KEY)) == GameFarFinds.KEY), "%s: no captive, lock or key of its model's (its own are GameFarFinds')" % sp)
			var st := GameDungeonFloors.stairs(sp)
			ok((st["down"] == GameDungeonFloors.NOWHERE) == (f == count) and (st["out"] == GameDungeonFloors.NOWHERE) == (f < count), "%s: stairs down, or at the bottom the way out" % sp)
			var cells := GameDungeons.walk_cells(sp, d)
			ok(GameDungeonFloors.is_last(sp, id) == (f == count) and cells.values().has("exit"), "%s: a way in" % sp)
			once[sp] = JSON.stringify([plan["rooms"], lay], "", true)
		var none := GameDungeonFloors.space_of(id, count + 1)
		ok(GameSpaces.space(none).is_empty(), "no floor under the last")
	ok(n > 40, "%d floors" % n)
	GameDungeonFloors.forget()
	GameFarPlaces.reset()
	GameDungeons._layouts = {}
	var same := true
	for sp in once:
		same = same and JSON.stringify([GameDungeonFloors.plan(GameDungeonFloors.base(sp).trim_prefix("world/"), GameDungeonFloors.floor_of(sp))["rooms"], GameDungeons.layout(sp)], "", true) == once[sp]
	ok(same, "worked out again they are the same to the cell")
	# where no plan fits, the model's own floor stands in
	var two := _that(func(s): return int(s["floors"]) == 2)
	for f in [1, 2]:
		var plain := GameDungeonFloors._plain(str(two["id"]), f)
		ok(plain["rooms"].any(func(rm): return rm.get("entrance", false)) and plain["rooms"].filter(func(rm): return rm["role"] == "boss_lair").size() == f - 1, "the plain floor %d is whole" % f)


## The model follows the name and the land.
func test_models() -> void:
	var seen := {}
	for p in _some(500):
		var s := FD.make(SEED, p)
		var k: String = {"swamp": "wet", "coast": "wet", "volcanic": "hot"}.get(str(s["biome"]), "dry")
		if not seen.has(k):
			seen[k] = {}
		seen[k][s["like"]] = int(seen[k].get(s["like"], 0)) + 1
		var last := str(s["name"]).get_slice(" ", 1)
		if FD.data()["likes"].has(last):
			ok(FD.data()["likes"][last].has(s["like"]), "%s is like the %s" % [s["name"], s["like"]])
		ok(GameDungeonArt.theme("world/" + str(p["id"])) == GameDungeonArt.theme(str(s["like"])), "and looks it")
	var share := func(k: String, m: String) -> float:
		var sum := 0
		for x in seen.get(k, {}):
			sum += int(seen[k][x])
		return float(seen.get(k, {}).get(m, 0)) / maxf(1.0, float(sum))
	ok(share.call("wet", "sunken_temple") > share.call("dry", "sunken_temple") * 1.5, "drowned temples in the wet lands (%.2f, %.2f)" % [share.call("wet", "sunken_temple"), share.call("dry", "sunken_temple")])
	if seen.has("hot"):
		ok(share.call("hot", "emberpeak") > share.call("dry", "emberpeak"), "fire in the ash fields")


# ---------------------------------------------------------------- the door

func test_door() -> void:
	var d := _dyn()
	GameFarPlaces.follow(SEED, 320, 320)
	ok(FD._near.is_empty() and FD._solid.is_empty() and FD.entrances_in(Rect2i(-100000, -100000, 200000, 200000)).is_empty(), "nothing of them while the heir is at home")
	var list := _some(12)
	for p in list:
		var x := int(p["x"])
		var z := int(p["z"])
		var id := str(p["id"])
		GameFarPlaces.follow(SEED, x, z)
		ok(GameSpaces.interior_at(x, z) == "world/" + id, "%s has a door at its middle" % p["name"])
		var ground := GamePath.world_ground(d)
		ok(GamePath.passable(ground, Vector3i(x, -1, z), {"water": false, "ignore_blocks": false}) and GamePath.passable(ground, Vector3i(x, -1, z + 1), {"water": false, "ignore_blocks": false}), "the door and the ground before it can be walked")
		var rect := GameDungeonArt.entrance_rect(id)
		var body := 0
		for tx in range(rect.position.x, rect.end.x):
			for tz in range(rect.position.y, rect.end.y):
				body += 1 if GameDungeonArt.blocks(tx, tz) and not GamePath.passable(ground, Vector3i(tx, -1, tz), {"water": false, "ignore_blocks": false}) else 0
		ok(rect.size == Vector2i(5, 3) and body == 14 and not GameDungeonArt.blocks(x, z), "the rest of the entrance is a body (%d tiles)" % body)
		ok(GameDungeonArt.entrances_in(Rect2i(x - 4, z - 4, 8, 8)).any(func(e): return str(e["place"]) == id and e["rect"] == rect), "and the view is told of it")
		var way := GamePath.find(ground, Vector3i(x, -1, z), Vector3i(x, -1, z - 6))
		ok(bool(way["found"]) == GamePath.passable(ground, Vector3i(x, -1, z - 6), {"water": false, "ignore_blocks": false}), "a road from behind can be walked round to it")
		ok(GameDelve.mouth_at(d, x, z).is_empty() and GameDelve.entrance_at(d, x, z).is_empty(), "no cave opens there")
	ok(FD._near.size() < 200, "only those of the blocks round the heir are held (%d)" % FD._near.size())
	var spec: Dictionary = FD.of(str(list[0]["id"]))
	var made := GameDungeonFloors._plans.size()
	GameFarPlaces.follow(SEED, int(list[1]["x"]) + 6000, int(list[1]["z"]))
	ok(GameDungeonFloors._plans.size() == made, "no floor is laid out by walking")
	ok(not GameDungeonArt.blocks(int(list[0]["x"]) + 1, int(list[0]["z"])) and GameSpaces.interior_at(int(list[0]["x"]), int(list[0]["z"])) == "", "far behind the heir the door is let go")
	ok(GameSpaces.space("world/" + str(list[0]["id"])).get("name", "") == list[0]["name"] and FD.of(str(list[0]["id"])) == spec, "and its space can still be asked for")


## What the player is told before going in.
func test_told() -> void:
	var d := _dyn()
	var s := _that(func(q): return int(q["floors"]) == 3)
	var sb := GameSandbox.start(d)
	sb.heir = Vector2i(int(s["x"]), int(s["z"]) + 8)
	sb.refresh()
	var found := sb.log.filter(func(l): return str(l["text"]).contains(str(s["name"])))
	ok(found.size() == 1 and str(found[0]["text"]).contains("3 floors") and str(found[0]["text"]).contains(str(FD.rank(str(s["id"]))["word"])), "the journal tells the door found: %s" % str(found))
	var rec := GameFarTravel.record(d, str(s["id"]))
	ok(int(rec.get("v", -1)) == 0, "it is on the family's map, not yet visited")
	sb.refresh()
	ok(sb.log.filter(func(l): return str(l["text"]).contains(str(s["name"]))).size() == 1, "told once")
	ok(not sb.place_line().contains(str(s["name"])), "no hint from afar")
	sb.heir.y = int(s["z"]) + 2
	sb.refresh()
	var near := sb.place_line()
	ok(near.contains(str(s["name"])) and near.contains("3 floors") and near.contains(str(FD.rank(str(s["id"]))["word"])) and not near.contains("Use"), "before the door: %s" % near)
	ok(int(GameFarTravel.record(d, str(s["id"]))["v"]) == 1, "and now visited")
	sb.heir.y = int(s["z"])
	ok(sb.place_line().contains("Use to go in"), "at the door: %s" % sb.place_line())
	ok(FD.words(d, str(_that(func(q): return int(q["floors"]) == 1)["id"]))["floors"] == FD.text("one_floor"), "a single floor is said so")


# ---------------------------------------------------------------- inside

func test_down() -> void:
	var d := _dyn(30)
	for id in ["bren_cask", "maddy_thorn"]:
		d.party.members.append({"id": id, "name": GameParty.def(id)["name"], "hp": 9999, "mp": 0, "level": 40, "gen": 1, "due": 0.0, "battles": 0, "hired_gen": 1, "diseases": []})
		d.party.history[id] = {"name": GameParty.def(id)["name"], "status": "serving", "gen": 1, "first_gen": 1, "battles": 0, "fallen": [], "line": 0, "past": [], "born": d.world.year - 30.0, "rolled": d.world.year}
	var e := GameRoster.add(d, "wolf", "Ash")
	e["age"] = GameRanch.egg_years(e) + float(GameRanch.size_of("wolf")["young"]) + 0.5
	e["stage"] = GameRanch.stage_at(e, float(e["age"]))
	GameCreatureAllies.set_follow(d, int(e["id"]), true)
	var s := _that(func(q): return int(q["floors"]) == 4)
	var sb := _at(d, s)
	var die := d.rng.state
	var r := sb.use()
	ok(bool(r["ok"]) and sb.space == "world/" + str(s["id"]) and str(r["text"]).contains(str(s["name"])) and str(r["text"]).contains("floor 1 of 4"), "Use goes in: %s" % r["text"])
	ok(sb.denizens.size() > 0 and sb.companions.size() == 2 and sb.kept_walkers.size() == 1, "creatures wait, and the party and the wolf come too")
	_bottom(sb)
	ok(sb.space == GameDungeonFloors.last(str(s["id"])) and sb.companions.size() == 2 and sb.kept_walkers.size() == 1, "down to the fourth floor, all of them")
	ok(GameDungeonFloors.title(sb.space).contains("floor 4 of 4") and sb.place_line().contains(str(s["name"])), "the place says where they are: %s" % sb.place_line())
	ok(d.rng.state == die, "and no die of the dynasty's is drawn")
	var chief: Array = sb.denizens.filter(func(a): return a.get("guardian", false))
	ok(chief.size() == 1, "a guardian holds it")
	var g := GameDungeonFloors.guardian(d, str(s["id"]), str(chief[0]["key"]))
	ok(not str(g["name"]).contains("{") and int(g["level"]) == maxi(1, roundi(float(d.heir.level) * float(s["bottom"]))), "named, and as strong as the place is dangerous: %s, level %d" % [g["name"], g["level"]])
	chief[0]["x"] = sb.heir_point().x + 0.5
	chief[0]["z"] = sb.heir_point().y
	chief[0]["mode"] = "chase"
	ok(sb._dungeon_contact() and d.battle != null and str(d.battle.enemies[0]["name"]) == str(g["name"]), "it fights by that name")
	for q in d.battle.enemies:
		q["hp"] = 0
	d.battle.result = "victory"
	d.finish_battle()
	sb.after_fight()
	ok(GameDungeons.is_marked(d, "k", str(s["id"]), str(chief[0]["key"])) and sb.log.any(func(l): return str(l["text"]).contains("falls") and str(l["text"]).contains(str(s["name"]))), "beaten, the bottom is quiet")
	sb.heir = GameDungeonFloors.stairs(sb.space)["out"]
	sb.use()
	ok(sb.space == "world" and sb.heir == Vector2i(int(s["x"]), int(s["z"])), "and the way out leads to its door")
	# a single floor: the guardian and the way out are on it, and the way in leads out too
	var one := _that(func(q): return int(q["floors"]) == 1)
	var so := _at(d, one)
	so.use()
	ok(so.denizens.any(func(a): return a.get("guardian", false)) and GameDungeonFloors.stairs(so.space)["out"] != GameDungeonFloors.NOWHERE, "a dungeon of one floor has both")
	ok(GameDungeonFloors.title(so.space) == str(one["name"]), "and is called by its name alone")
	so.leave()
	ok(so.space == "world", "in and out by the same door")
	# a captive a notice places at a far dungeon is held on ground that can be walked, beside the entrance
	var at := GameCompanions.free_spot(GameCompanions.walker_ok(GamePath.world_ground(d)), Vector2(so.heir) + Vector2(0.5, 0.5), Vector2(so.heir) + Vector2(1.5, 1.5))
	ok(not GameDungeonArt.blocks(floori(at.x), floori(at.y)), "whoever is held there stands clear of the entrance")


## Of its land and its Age, and stronger the harder the place.
func test_creatures() -> void:
	for gen in [1, 60, 300, 700]:
		var d := _dyn(gen)
		var land := 0
		var all := 0
		for p in _band(10, 60, 24):
			if not GameSpawn.wild().any(func(c): return str(p["biome"]) in c.get("biomes", []) and int(c["min_gen"]) <= d.era_gen() and d.era_gen() <= int(c["max_gen"])):
				continue   # (nothing lives on that land in this Age: what lives anywhere comes)
			for f in range(1, GameDungeonFloors.count(str(p["id"])) + 1):
				var who := GameDungeons.inhabitants(d, GameDungeonFloors.space_of(str(p["id"]), f))
				if f == GameDungeonFloors.count(str(p["id"])):
					ok(who.filter(func(h): return h.has("guardian")).size() == 1 and not who.any(func(h): return h["boss"]), "gen %d: %s has a guardian, never one of the legends" % [gen, p["name"]])
				for h in who:
					var c := GameCombat.creature_def(str(h["creature"]))
					all += 1
					land += 1 if str(p["biome"]) in c.get("biomes", []) else 0
					if int(c["max_gen"]) < d.era_gen() or (int(c["min_gen"]) > d.era_gen() and not FD.dwellers(str(p["id"]), d.era_gen()).any(func(q): return q["id"] == c["id"])):   # (the deep has some before their time above)
						ok(false, "gen %d: %s is not of this Age" % [gen, h["creature"]])
		ok(all > 30 and land > all / 8, "gen %d: %d of %d are of the land round them" % [gen, land, all])
	var easy := _that(func(q): return int(q["rank"]) == 0)
	var deadly := _that(func(q): return int(q["rank"]) == 4)
	ok(not easy.is_empty() and not deadly.is_empty() and FD.level_mult(str(easy["id"]), 1) < FD.level_mult(str(deadly["id"]), 1), "a deadly place is harder than an easy one")
	ok(is_equal_approx(GameDungeonFloors.level_mult(GameDungeonFloors.last(str(deadly["id"]))), float(deadly["bottom"])), "and hardest at the bottom")


func test_loot() -> void:
	var d := _dyn()
	GameDungeonPlan.use_world(d)
	var easy := _that(func(q): return int(q["rank"]) == 0 and int(q["floors"]) <= 2)
	var deadly := _that(func(q): return int(q["rank"]) == 4)
	var worth := func(s: Dictionary) -> Array:
		var gold := 0.0
		var rare := 0
		for i in 300:
			var got := GameDungeonLoot.roll(d, str(s["id"]), "f1_zz#%d" % i, FD.tier_on(str(s["id"]), "fine", 1), "chest", 2, 0)
			gold += float(got["gold"])
			for id in got["items"]:
				rare += 1 if str(GameItems.item_def(str(id)).get("rarity", "")) in ["rare", "epic", "legendary", "mythic"] else 0
			if not (got["uniques"] as Array).is_empty():
				ok(false, "a unique thing of the six in %s" % s["name"])
		return [gold, rare]
	var a: Array = worth.call(easy)
	var b: Array = worth.call(deadly)
	ok(a[0] * 1.5 < b[0] and a[1] < b[1], "a deadly dungeon's chests hold more than an easy one's: %s, %s" % [str(a), str(b)])
	ok(FD.tier_on(str(easy["id"]), "hoard", 1) == "fine" and FD.tier_on(str(deadly["id"]), "hoard", 1) == "hoard" and FD.tier_on(str(deadly["id"]), "plain", 1) != "plain", "an easy one has no hoard")
	for s in [easy, deadly]:
		for i in 60:
			for got in [GameDungeonLoot.roll_guardian(d, str(s["id"]), "f1_lair#boss%d" % i), GameDungeonLoot.roll_drop(d, str(s["id"]), "f1_1#%d" % i, "goblin")]:
				if not (got as Dictionary).get("uniques", []).is_empty():
					ok(false, "a unique thing dropped in %s" % s["name"])
	var sb := _at(d, deadly)
	sb.use()
	var box: Dictionary = GameDungeons.layout(sb.space)["containers"][0]
	var gold := d.heir.gold
	var u := GameDungeons.use_thing(d, sb.space, {"type": "container", "thing": box})
	ok(bool(u["ok"]) and d.heir.gold > gold and GameDungeons.container_open(d, sb.space, str(box["id"])), "a chest opens: %s" % u["text"])


# ---------------------------------------------------------------- what is saved

func test_marks() -> void:
	var d := _dyn()
	ok(not d.to_dict().has("dungeon_marks"), "nothing saved until something is done")
	var s := _that(func(q): return int(q["floors"]) >= 3)
	var id := str(s["id"])
	GameDungeonPlan.use_world(d)
	var sp := GameDungeonFloors.space_of(id, 2)
	var box: Dictionary = GameDungeons.layout(sp)["containers"][0]
	GameDungeons.use_thing(d, sp, {"type": "container", "thing": box})
	GameDungeons.mark(d, "k", id, "f2_1#0")
	ok(d.dungeon_marks.keys().all(func(k): return str(k).split(":").size() == 3), "a mark is written as the six's are: %s" % str(d.dungeon_marks.keys()))
	var back := GameDynasty.from_dict(JSON.parse_string(JSON.stringify(d.to_dict())))
	ok(GameDungeons.container_open(back, sp, str(box["id"])) and GameDungeons.is_marked(back, "k", id, "f2_1#0"), "and is there after a save")
	ok(not GameDungeons.is_marked(back, "k", str(_some(3)[2]["id"]) if str(_some(3)[2]["id"]) != id else str(_some(3)[1]["id"]), "f2_1#0"), "for that dungeon alone")
	back.world.year += float(GameDungeons.setting("refill_years")) + 1.0
	ok(not GameDungeons.container_open(back, sp, str(box["id"])), "until the years bring it back")
	# a family that has been everywhere
	var most := int(FD.setting("marks_max"))
	GameDungeons.mark(d, "o", "hollow_barrow", "ossuary#0")
	for i in 60:
		for j in 40:
			d.world.year += 0.001
			GameDungeons.mark(d, "o", "far:%d:4:dungeon:1" % i, "f1_1#%d" % j)
	ok(d.dungeon_marks.size() <= most + 1 and d.dungeon_marks.size() > most / 2, "the marks are held to a number (%d)" % d.dungeon_marks.size())
	ok(GameDungeons.is_marked(d, "o", "hollow_barrow", "ossuary#0"), "never those of the six")
	ok(GameDungeons.is_marked(d, "o", "far:59:4:dungeon:1", "f1_1#0") and not GameDungeons.is_marked(d, "k", id, "f2_1#0"), "the dungeon left longest ago goes first, whole")
	var big := {}
	for i in 5000:
		big["o:far_%d_0_dungeon_0:f1_1#%d" % [i / 50, i % 50]] = 5.0 + float(i / 50)
	big["u:crown"] = 3.0
	var read := GameDungeons.load_marks(big)
	ok(read.size() <= most + 1 and read.has("u:crown") and read.has("o:far_99_0_dungeon_0:f1_1#0"), "a file with more is held to it too (%d)" % read.size())


func test_saves() -> void:
	var d := _dyn()
	var s := _that(func(q): return int(q["floors"]) == 2)
	var door := Vector2i(int(s["x"]), int(s["z"]))
	var sb := _at(d, s)
	sb.remember()
	var before := JSON.stringify(d.to_dict())
	sb.use()
	_bottom(sb)
	sb.remember()
	ok(JSON.stringify(d.to_dict()) == before, "walking its floors saves nothing")
	GameFarPlaces.reset()
	var t := GameSandbox.start(GameDynasty.from_dict(JSON.parse_string(before)))
	ok(t.space == "world" and t.heir == door, "a save made inside loads at its door")
	ok(bool(t.use()["ok"]) and t.space == "world/" + str(s["id"]), "and in they go")
	# an older save: the cave found there and opened, ore in its cart, the heir standing where the entrance is now
	var old: Dictionary = JSON.parse_string(before)
	old.erase("far_known")
	var site := GameWorldGen.MINE_SITE
	var mine: Dictionary = old.get("mine", {})
	mine[site] = (mine.get(site, {}) as Dictionary).duplicate()
	mine[site]["mouths"] = ["%d,%d" % [door.x, door.y]]
	mine[site]["opened"] = ["m:%d,%d" % [door.x, door.y]]
	mine[site]["cart"] = {"iron": 7}
	old["mine"] = mine
	old["sandbox_at"] = {"x": door.x + 1, "z": door.y - 1, "gen": d.gen, "place": str(d.world.location)}
	GameFarPlaces.reset()
	var od := GameDynasty.from_dict(old)
	var os := GameSandbox.start(od)
	ok(os.heir == door + Vector2i(0, 1), "a heir on the entrance's ground stands before its door: %s" % str(os.heir - door))
	ok(not os.log.any(func(l): return str(l["text"]).contains("finds the door")) and int(GameFarTravel.record(od, str(s["id"])).get("v", -1)) >= 0, "a place the family found before is not found again, and is on its map")
	var ore := GameCraft.have(od, "iron")
	ok(GameDelve.cart_total(od) == 7, "the cart is as it was left")
	os.heir = door
	ok(bool(os.use()["ok"]) and os.space == "world/" + str(s["id"]), "it goes into the dungeon now")
	ok(GameDelve.cart_total(od) == 0 and GameCraft.have(od, "iron") == ore + 7, "and the ore of the cave's cart is in the family's stores")


func test_replay() -> void:
	var d := _dyn()
	GameDungeonPlan.use_world(d)
	# a trap noticed in a far dungeon is disarmed by a command that names the place alone, with none of its blocks loaded
	var place := ""
	var trap := {}
	for p in _some(12):
		for f in range(1, GameDungeonFloors.count(str(p["id"])) + 1):
			for q in GameDungeons.layout(GameDungeonFloors.space_of(str(p["id"]), f))["traps"]:
				if trap.is_empty() and GameDungeons.would_notice(d, GameDungeonFloors.space_of(str(p["id"]), f), str(q["id"])):
					place = str(p["id"])
					trap = q
	ok(place != "", "(a trap the heir would notice)")
	var twin := GameDynasty.from_dict(JSON.parse_string(JSON.stringify(d.to_dict())))
	GameFarPlaces.reset()
	GameDungeonPlan.use(99, GameDungeonPlan.CURRENT)
	var a := GameReplay.apply(d, {"op": "disarm", "place": place, "trap": str(trap["id"])})
	GameFarPlaces.reset()
	GameDungeonPlan.use(98, GameDungeonPlan.CURRENT)
	var b := GameReplay.apply(twin, {"op": "disarm", "place": place, "trap": str(trap["id"])})
	ok(bool(a.get("ok", false)) and a == b and JSON.stringify(d.to_dict()) == JSON.stringify(twin.to_dict()), "a trap's disarming plays back the same: %s" % str(a))


# ---------------------------------------------------------------- what is drawn

func test_views() -> void:
	var d := _dyn()
	var kinds := {}
	for p in _some(40):
		var s := FD.make(SEED, p)
		if kinds.has(s["like"]):
			continue
		kinds[s["like"]] = true
		GameFarPlaces.follow(SEED, int(s["x"]), int(s["z"]))
		var view := Rect2i(int(s["x"]) - 6, int(s["z"]) - 6, 12, 12)
		var props := World3DView.entrance_props(view, Color.WHITE)
		ok(props.size() == 1 and props[0]["tex"] == DungeonEntranceArt.texture(str(s["like"])), "%s: the 2.5D view stands up its model's entrance" % s["name"])
		ok(DungeonEntranceArt.texture(str(p["id"])).get_size() == Vector2(80, 48), "as the view from above draws it")
		ok(World3DView.mouths_in(d, view).is_empty(), "and no cave mouth")
		var ways := GameMiniMap.ways_down(d, int(s["x"]), int(s["z"]), 12)
		ok(not ways.any(func(w): return str(w["type"]) == "dungeon") and GameMiniMap.far_marks(d, int(s["x"]), int(s["z"]), 12).size() == 1, "the minimap marks it once")
	ok(kinds.size() >= 4, "%d kinds of entrance" % kinds.size())


func test_card() -> void:
	var d := _dyn()
	var s := _that(func(q): return int(q["floors"]) == 3)
	var sb := _at(d, s)
	ok(FD.card(d, str(s["id"])).contains("3 floors") and FD.card(d, "hollow_barrow") == "", "the card's line: %s" % FD.card(d, str(s["id"])))
	var p: Control = WorldMapPanel.new()
	p.dynasty = d
	p.sb = sb
	p.heir_tile = sb.heir
	root.add_child(p)
	for i in 3:
		await process_frame
	p.select_far(str(s["id"]))
	for i in 2:
		await process_frame
	var said := p.find_child("CardDungeon", true, false) as Label
	ok(said != null and said.text == FD.card(d, str(s["id"])), "and the map's card says it")
	var other := ""
	for q in GameFarPlaces.loaded_places():
		if str(q["type"]) == "dungeon" and GameFarTravel.record(d, str(q["id"])).is_empty():
			other = str(q["id"])
	if other != "":
		p.select_far(other)
		for i in 2:
			await process_frame
		var hid := p.find_child("CardDungeon", true, false)
		ok(hid == null or hid.is_queued_for_deletion(), "but not of one nobody has been near")
	p.queue_free()


## The authored dungeons are the ones they were.
func test_six() -> void:
	var d := _dyn()
	GameDungeonPlan.use_world(d)
	for id in GameDungeons.dungeon_ids():
		ok(GameDungeons.row(id) == GameDungeons.data()["dungeons"][id] and GameDungeonFloors.row(id) == GameDungeonFloors.data()["dungeons"][id] and GameDungeonLoot.row(id) == GameDungeonLoot.data()["dungeons"][id], "%s reads its own data" % id)
		ok(FD.of(id).is_empty() and is_equal_approx(FD.rarity(id), 1.0) and GameDungeons.mark_key("o", id, "x#0") == "o:%s:x#0" % id, "and nothing of the far ones'")
	ok(GameDungeons.row("hearthmere").is_empty() and GameDungeonLoot.row("").is_empty(), "a town has none")
	ok(GameSpaces.ids().all(func(i): return not str(i).contains("far:")), "the list of spaces is the home map's")
