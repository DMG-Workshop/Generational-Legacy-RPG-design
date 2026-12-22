## Boats, the second part (GameBoat, GameSeaLanes; data/world/boats.json `voyage`, `ferry`, `lanes`): companions and kept creatures ride in the
## boat with the heir and step ashore with them; an owned boat sails to other shores along connected water, on every far land generation, never over
## land, under a bridge or to a water that is not joined; an heir with no boat takes the ferry for gold, or works the passage off, and can always
## come back; what is saved, the look of it in both views, and the panels.
## Run: godot --headless --path . -s res://tests/test_game_boat_ferry.gd
extends SceneTree

const BoatPanel := preload("res://ui/play/boat_panel.gd")
const BoatArt := preload("res://ui/play/boat_art.gd")
const GameApp := preload("res://ui/play/game_app.gd")
const UiSettings := preload("res://ui/play/ui_settings.gd")
const GraphicsSettings := preload("res://ui/play/graphics_settings.gd")

const SEEDS := [5, 77]

var checks := 0
var fails := 0


func ok(cond: bool, what: String) -> void:
	checks += 1
	if not cond:
		fails += 1
		print("FAIL: ", what)


func _init() -> void:
	_run.call_deferred()


func _frames(n: int = 3) -> void:
	for i in n:
		await process_frame


func _run() -> void:
	GameData.load_all()
	GameSeaLife.data()["settings"]["most"] = 0.0   # (the ways alone: a fight at the end of one draws the dynasty's dice as any fight does, and is tests/test_game_sea_life.gd's)
	UiSettings.path = "user://test_boat_ferry_settings.cfg"
	GraphicsSettings.set_world_view("top")
	test_breaks()
	test_crew()
	test_crew_at_their_post()
	test_crew_saved()
	test_in_at_once()
	for g in range(0, GameFarLand.CURRENT + 1):
		for sd in SEEDS:
			test_lanes(sd, g)
			test_voyages(sd, g)
			test_ferry(sd, g)
	test_not_joined()
	test_strait_ferry()
	test_ferry_refusals()
	test_trail_saved()
	test_dead_at_the_gate()
	await test_panels()
	await test_screen()
	print("%d checks, %d failures" % [checks, fails])
	quit(1 if fails > 0 else 0)


func _fresh(seed_value: int = 7, far_gen: int = GameFarLand.CURRENT) -> GameDynasty:
	var d := GameDynasty.new_game(seed_value, "Tess", "warrior", "faetouched", "human")
	d.far_gen = far_gen
	GameWorldGen.sync(d)
	d.pending_event = {}
	d.heir.gold = 100000
	return d


func _harbour(d: GameDynasty, id: String) -> Dictionary:
	return GameBoat.harbour(d, id, GameTravel.anchor_tile(id))


## A sandbox with the heir at the harbour of a home town, with a boat of a kind or with none.
func _at_harbour(d: GameDynasty, id: String = "brinehaven", kind: String = "") -> GameSandbox:
	if kind != "":
		d.boat = {"kind": kind, "name": "Petrel", "aboard": false}
	var s := GameSandbox.start(d)
	GameTravel.set_down(s, _harbour(d, id)["shore"], "test")
	s.creatures.clear()
	return s


func _companion(d: GameDynasty, id: String) -> void:
	d.party.members.append({"id": id, "name": id, "hp": 50, "mp": 10, "level": 1, "gen": d.gen, "due": 0.0, "battles": 0, "hired_gen": d.gen, "diseases": []})


func _kept(d: GameDynasty, species: String, name: String) -> int:
	var e := GameRoster.add(d, species, name)
	e["age"] = GameRanch.egg_years(e) + float(GameRanch.size_of(species)["young"]) + 0.5
	e["stage"] = "adult"
	e["mood"] = 80
	GameCreatureAllies.set_follow(d, int(e["id"]), true)
	return int(e["id"])


# ---------------------------------------------------------------- the data

func test_breaks() -> void:
	var good := GameBoat.data().duplicate(true)
	ok(GameBoat.problems(good).is_empty(), "the table passes: %s" % str(GameBoat.problems(good)))
	var cases := {
		"no lanes": func(t): t.erase("lanes"),
		"no ferry": func(t): t["settings"].erase("ferry"),
		"a fare of nothing": func(t): t["settings"]["ferry"]["gold_per_tile"] = 0,
		"a ferry quicker than an airship": func(t): t["settings"]["ferry"]["pace"] = 0.0001,
		"a landing out of the ferry's reach": func(t): t["settings"]["voyage"]["land_near"] = 300,
		"a search without an end": func(t): t["lanes"]["nodes"] = 10000000,
		"a lattice of no step": func(t): t["lanes"]["step"] = 0,
		"no range": func(t): t["settings"]["voyage"].erase("range"),
		"a strait's ferry with no way back": func(t): t["settings"]["shelf_reach"] = 1,
		"a seat past the hull": func(t): t["hulls"][0]["look"]["seats"] = [9.0],
		"no seats": func(t): t["hulls"][0]["look"].erase("seats"),
		"a size that is none": func(t): t["settings"]["seat_sizes"] = ["enormous"],
		"a huge guest": func(t): t["settings"]["seat_tiles"] = 9,
		"no ferry words": func(t): t["text"].erase("ferried"),
	}
	for name in cases:
		var t := good.duplicate(true)
		cases[name].call(t)
		ok(not GameBoat.problems(t).is_empty(), "the validator catches: %s" % name)


# ---------------------------------------------------------------- those aboard

func test_crew() -> void:
	var d := _fresh()
	for id in ["bren_cask", "maddy_thorn"]:
		_companion(d, id)
	var wolf := _kept(d, "wolf", "Ash")
	var ogre := _kept(d, "ogre", "Brakk")
	var s := _at_harbour(d, "brinehaven", "cutter")
	s.step(1.0)
	ok(s.companions.size() == 2 and s.kept_walkers.size() == 2, "two companions and two kept creatures walk with the heir (%d, %d)" % [s.companions.size(), s.kept_walkers.size()])
	ok(not (s.companions + s.kept_walkers).any(func(a): return a.has("aboard")), "ashore nobody is aboard")
	ok(bool(s.board_boat()["ok"]), "they board")
	var seats: Array = GameBoat.hull("cutter")["look"]["seats"]
	for a in s.companions:
		ok(int(a.get("aboard", -9)) >= 0, "%s has a seat" % a["id"])
	var by := {}
	for a in s.kept_walkers:
		by[int(a["cid"])] = a
	ok(int(by[wolf].get("aboard", -9)) >= 0, "the wolf sits with them")
	ok(int(by[ogre].get("aboard", -9)) == -1, "the ogre is too big for a seat: it lies below, out of sight")
	var moved := 0
	for i in 12:
		for dir in GamePath.DIRS8:
			if GameBoat.sail_ok(d, s.heir.x + dir.x, s.heir.y + dir.y) and bool(s.move(dir.x, dir.y)["ok"]):
				moved += 1
				break
		s.creatures.clear()
		s.step(1.0)
		for a in s.companions + s.kept_walkers:
			ok(absf(float(a["x"]) - s.heir_point().x) <= 1.5 and absf(float(a["z"]) - s.heir_point().y) < 0.01, "they are in the boat after every tile")
			if int(a["aboard"]) >= 0:
				ok(is_equal_approx(float(a["x"]) - s.heir_point().x, float(seats[int(a["aboard"])])), "each at their own seat")
	ok(moved == 12, "she sails (%d tiles)" % moved)
	for i in 400:   # back to a shore
		if GameBoat.shore_tile(s) != GameBoat.NONE:
			break
		var to: Vector2i = _harbour(d, "brinehaven")["shore"]
		s.move(signi(to.x - s.heir.x), signi(to.y - s.heir.y))
	s.creatures.clear()
	ok(bool(s.disembark_boat()["ok"]), "and they step ashore")
	var walk := GameCompanions.walker_ok(GamePath.world_ground(d))
	for i in 5:
		for a in s.companions + s.kept_walkers:
			ok(not a.has("aboard") and bool(walk.call(float(a["x"]), float(a["z"]))), "each stands on walkable ground")
			ok(Vector2(float(a["x"]), float(a["z"])).distance_to(s.heir_point()) < 6.0, "by the heir")
		s.step(1.0)


func test_crew_at_their_post() -> void:
	var d := _fresh()
	_companion(d, "bren_cask")
	var s := _at_harbour(d, "brinehaven", "rowboat")
	s.step(1.0)
	GameCompanions.set_order(d, "bren_cask", "guard")
	s.board_boat()
	ok(not s.companions[0].has("aboard"), "a companion told to guard the shore stays at their post")


## Straight from the boat (stepped ashore, sailed far, or off the ferry) through a door, with no tick between: nobody is still in the boat, the
## party is on a dungeon's floor, a creature too big for a building waits by its door, and all are with the heir outside again.
func test_in_at_once() -> void:
	for way in ["ashore", "voyage", "ferry"]:
		for space in ["world/goblin_warrens", "world/hearthmere/forge"]:
			var what := "%s, %s" % [way, space]
			var d := _fresh()
			_companion(d, "bren_cask")
			_kept(d, "wolf", "Ash")
			var ogre := _kept(d, "ogre", "Brakk")
			var s := _at_harbour(d, "brinehaven", "" if way == "ferry" else "cutter")
			s.step(1)
			if way != "ferry":
				s.board_boat()
				ok(s.kept_walkers.size() == 2 and s.kept_walkers.all(func(a): return a.has("aboard")), "%s: the creatures ride in her" % what)
			if way == "ashore":
				ok(bool(s.disembark_boat()["ok"]), "%s: they step ashore" % what)
			elif way == "voyage":
				ok(bool(s.sail_far(GameBoat.far_voyages(s)["rows"][0])["ok"]), "%s: they sail" % what)
			else:
				ok(bool(s.take_ferry(GameBoat.ferries(s)[0])["ok"]), "%s: the ferry goes" % what)
			d.battle = null
			var door: Dictionary = GameSpaces.space(space)["door"]
			s.heir = Vector2i(int(door["x"]), int(door["z"]))
			s.use()
			ok(s.space == space, "%s: the heir goes in" % what)
			if s.space != space:
				continue
			s.denizens.clear()
			for i in 5:
				var building := s.in_building()
				ok(s.kept_walkers.size() == (1 if building else 2) and s.kept_waiting.size() == (1 if building else 0), "%s: the creatures come in, a big one not into a building" % what)
				ok((s.companions + s.kept_walkers + s.kept_waiting).all(func(a): return not a.has("aboard")), "%s: nobody is still in the boat" % what)
				ok(s.kept_walkers.all(func(a): return s.floor_ok(float(a["x"]), float(a["z"]))), "%s: each on the floor" % what)
				if GameDungeons.is_dungeon(space):
					ok(s.companions.size() == 1 and s.floor_ok(float(s.companions[0]["x"]), float(s.companions[0]["z"])), "%s: the companion too" % what)
				s.step(1)
			s.leave()
			s.creatures.clear()
			s.step(1)
			ok(s.space == "world" and s.kept_walkers.size() == 2 and s.kept_walkers.any(func(a): return int(a["cid"]) == ogre), "%s: both walk with the heir again" % what)
			ok((s.companions + s.kept_walkers).all(func(a): return not a.has("aboard")), "%s: on their own feet" % what)


func test_crew_saved() -> void:
	var d := _fresh()
	_companion(d, "bren_cask")
	var s := _at_harbour(d, "brinehaven", "cutter")
	s.board_boat()
	var d2 := GameDynasty.from_dict(JSON.parse_string(JSON.stringify(d.to_dict())))
	ok(GameBoat.aboard(d2), "saved aboard, loaded aboard")
	ok(not d.to_dict().has("ferry"), "no key for the ferry in a save that never took one")
	var s2 := GameSandbox.start(d2)
	ok(GameBoat.aboard(d2) == (s2.companions.size() > 0 and s2.companions[0].has("aboard")), "and the companion is aboard as the world opens")


# ---------------------------------------------------------------- the way over the water

func _deep_points(sd: int, n: int) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = 9
	var out: Array = []
	while out.size() < n:
		var p := Vector2(rng.randf_range(-7000, 7000), rng.randf_range(-7000, 7000))
		if not GameWorldGen.in_home(int(p.x), int(p.y)) and GameSeaLanes.deep(sd, p.x, p.y, GameFarLand.settings()):
			out.append(p)
	return out


## Whether every look along a way is on the sea, off the home map and under no bridge.
func _wet_way(sd: int, path: Array) -> bool:
	var f := GameFarLand.settings()
	for i in path.size() - 1:
		var a: Vector2 = path[i]
		var b: Vector2 = path[i + 1]
		var n := int(a.distance_to(b) / 32.0) + 1
		for k in n + 1:
			var p := a.lerp(b, float(k) / float(n))
			if not GameWorldGen.in_home(int(p.x), int(p.y)) and GameFarLand.continent(sd, p.x, p.y, f) >= 0.0:
				return false
	if GameFarLand.gen_now() < 1 or path.size() < 2:
		return true
	for l in GameFarLand.links_in(sd, f, Rect2i(-9000, -9000, 18000, 18000)):
		if str(l["kind"]) != "bridge":
			continue
		for i in path.size() - 1:
			if Geometry2D.segment_intersects_segment(path[i], path[i + 1], l["shore_a"], l["shore_b"]) != null:
				return false
	return true


func test_lanes(sd: int, g: int) -> void:
	_fresh(sd, g)
	var pts := _deep_points(sd, 16)
	var found := 0
	for i in range(0, 16, 2):
		var l := GameSeaLanes.lane(sd, pts[i], pts[i + 1])
		ok(GameSeaLanes.opened <= int(GameBoat.data()["lanes"]["nodes"]), "seed %d gen %d: the search stays in its bounds (%d nodes)" % [sd, g, GameSeaLanes.opened])
		var back := GameSeaLanes.lane(sd, pts[i + 1], pts[i])
		ok(bool(l["found"]) == bool(back["found"]) and (not bool(l["found"]) or int(l["tiles"]) == int(back["tiles"])), "seed %d gen %d: the way back is as long as the way there" % [sd, g])
		if bool(l["found"]):
			found += 1
			ok(_wet_way(sd, l["path"]), "seed %d gen %d: the way %d is over water all along, and under no bridge" % [sd, g, i])
			ok(float(l["tiles"]) >= (pts[i] as Vector2).distance_to(pts[i + 1]) - 2.0, "and no shorter than the straight line")
	ok(found > 0, "seed %d gen %d: ways are found (%d of 8)" % [sd, g, found])


func test_voyages(sd: int, g: int) -> void:
	var at := "seed %d gen %d: " % [sd, g]
	var d := _fresh(sd, g)
	var s := _at_harbour(d, "brinehaven", "cutter")
	var rows: Array = GameBoat.far_voyages(s)["rows"]
	ok(not rows.is_empty(), at + "there are shores to sail to")
	ok(rows.any(func(r): return str(r["id"]) in GameTravel.towns()), at + "a known coastal town among them")
	var rng_was: Variant = d.rng.state
	for r in rows:
		ok(int(r["tiles"]) >= int(GameBoat.setting("voyage")["least"]) and int(r["tiles"]) <= int(GameBoat.setting("voyage")["range"]) + 2000, at + "%s is within the range" % r["id"])
		ok(is_equal_approx(float(r["days"]), GameTravelTime.days("boat", float(r["tiles"]), GameBoat.pace("cutter"))), at + "the days are the boat's rate over the tiles")
	for r in [rows[0], rows[-1]]:
		GameTravel.set_down(s, _harbour(d, "brinehaven")["shore"], "test")
		s.creatures.clear()
		var t0 := d.world_seconds
		var out := s.sail_far(r)
		ok(bool(out["ok"]), at + "she sails to %s: %s" % [r["name"], out["text"]])
		ok(absf(GameTravelTime.days_of(d.world_seconds - t0) - float(r["days"])) < 0.01, at + "and the days pass")
		ok(not GameBoat.aboard(d) and GameBoat.shore_ok_in(GamePath.world_ground(d), s.heir.x, s.heir.y), at + "the heir stands on dry, walkable ground")
		ok(GameBoat.launch_tile(s) != GameBoat.NONE, at + "beside the water, so the boat can be launched again")
	ok(d.rng.state == rng_was, at + "no die of the dynasty's is drawn")


func test_ferry(sd: int, g: int) -> void:
	var at := "seed %d gen %d: " % [sd, g]
	var d := _fresh(sd, g)
	var s := _at_harbour(d)
	ok(GameBoat.ferry_here(s), at + "a ferry landing at Brinehaven")
	ok(str(s.use().get("open", "")) == "boat", at + "Use opens the ferryman's panel")
	var rows := GameBoat.ferries(s)
	ok(not rows.is_empty(), at + "with passages")
	for r in rows:
		ok(int(r["gold"]) == GameBoat.fare(d, int(r["tiles"])) and int(r["gold"]) >= int(GameBoat.ferry_setting("min_fee")) / 2, at + "each at its fare")
		ok(float(r["days"]) > GameTravelTime.days("airship", float(r["tiles"])), at + "slower than the airship")
	var r: Dictionary = rows[-1]
	var gold := d.heir.gold
	var t0 := d.world_seconds
	var rng_was: Variant = d.rng.state
	var out := s.take_ferry(r)
	ok(bool(out["ok"]) and d.heir.gold == gold - int(r["gold"]) and GameTravelTime.days_of(d.world_seconds - t0) > 0.0, at + "a passage costs gold and time: %s" % out["text"])
	ok(d.boat.is_empty(), at + "and gives no boat")
	ok(d.rng.state == rng_was, at + "nor draws a die")
	ok(GameBoat.shore_ok_in(GamePath.world_ground(d), s.heir.x, s.heir.y), at + "the heir stands on dry ground")
	s.creatures.clear()
	d.heir.gold = 0
	ok(GameBoat.ferry_here(s), at + "at a ferry landing again")
	var back := GameBoat.ferries(s).filter(func(q): return str(q["id"]) == "brinehaven")
	ok(back.size() == 1 and GameBoat.ferry_refusal(s, back[0]) == "", at + "with a passage back, though the purse is empty")
	if back.size() == 1:
		ok(GameBoat.works(d, back[0]), at + "it is worked off")
		t0 = d.world_seconds
		out = s.take_ferry(back[0])
		ok(bool(out["ok"]) and d.heir.gold == 0 and absf(GameTravelTime.days_of(d.world_seconds - t0) - float(back[0]["work"])) < 0.01, at + "which takes longer and costs nothing: %s" % out["text"])
		ok(float(back[0]["work"]) > float(back[0]["days"]) and str(GameBoat.town_stop(s).get("id", "")) == "brinehaven", at + "and the heir is back at Brinehaven")


## A pond of the home map has no way out, and two seas that are not joined have no way between them (far generation 0 has land all round some).
func test_not_joined() -> void:
	var d := _fresh(77, 0)
	var pts := _deep_points(77, 24)
	var shut := 0
	for i in range(0, 24, 2):
		if not bool(GameSeaLanes.lane(77, pts[i], pts[i + 1])["found"]):
			shut += 1
	ok(shut > 0, "waters with land between them are not joined (%d of 12)" % shut)
	d = _fresh(5)
	d.boat = {"kind": "rowboat", "name": "Petrel", "aboard": false}
	var s := GameSandbox.start(d)
	var ground := GamePath.world_ground(d)
	var lakes := 0
	for z in range(60, 580, 6):
		for x in range(60, 580, 6):
			if lakes < 3 and GameBoat.sail_ok_in(d, ground, x, z) and GameSeaLanes.water_body(5, x, z) == "lake" and not bool(GameSeaLanes.out_to_sea(5, Vector2i(x, z))["found"]):
				lakes += 1
				s.heir = Vector2i(x, z)
				d.boat["aboard"] = true
				var v := GameBoat.far_voyages(s)
				ok((v["rows"] as Array).is_empty() and str(v["why"]) == GameBoat.text("far_landlocked"), "from a landlocked lake no voyage can be made, and the panel says why")
				ok(not bool(GameBoat.sail_far(s, "brinehaven")["ok"]), "nor by asking for one by name")
	ok(lakes > 0, "a landlocked lake was found (%d)" % lakes)


func test_strait_ferry() -> void:
	for sd in SEEDS:
		var d := _fresh(sd)
		var best := {}
		for l in GameFarLand.links_in(sd, GameFarLand.settings(), Rect2i(-32000, -32000, 64000, 64000)):
			if str(l["kind"]) == "strait" and (best.is_empty() or float(l["gap"]) < float(best["gap"])):
				best = l
		var s := GameSandbox.start(d)
		var at: Vector2 = best["shore_a"]
		var dir := (at - (best["a"] as Vector2)).normalized()
		var ground := GamePath.world_ground(d)
		for i in 400:
			var t := Vector2i((at + dir * float(i)).round())
			GameFarPlaces.follow(sd, t.x, t.y)
			if GameBoat.sail_ok_in(d, ground, t.x, t.y):
				GameTravel.set_down(s, Vector2i((at + dir * float(i - 1)).round()), "test")
				break
		s.creatures.clear()
		ok(GameBoat.ferry_here(s), "seed %d: a ferry on a strait's shore" % sd)
		var start := s.heir
		var rows := GameBoat.ferries(s).filter(func(r): return str(r["id"]).contains("strait") or r.has("landing"))
		ok(not rows.is_empty(), "seed %d: over the strait" % sd)
		if rows.is_empty():
			continue
		ok(bool(s.take_ferry(rows[0])["ok"]) and Vector2(s.heir - start).length() > 100.0, "seed %d: taken" % sd)
		s.creatures.clear()
		ok(GameBoat.launch_tile(s) != GameBoat.NONE and not GameBoat.ferries(s).is_empty(), "seed %d: and there is a ferry back" % sd)
		var home := GameBoat.ferries(s).filter(func(r): return Vector2((r["landing"] if r.has("landing") else r["at"]) - start).length() < 400.0)
		ok(not home.is_empty(), "seed %d: to the shore they came from" % sd)


func test_ferry_refusals() -> void:
	var d := _fresh()
	var s := _at_harbour(d)
	var rows := GameBoat.ferries(s)
	d.boat = {"kind": "rowboat", "name": "Petrel", "aboard": false}
	ok(not GameBoat.ferry_here(s) and GameBoat.ferry_refusal(s, rows[0]) != "", "a family with a boat sails it")
	d.boat = {}
	var gold := d.heir.gold
	ok(not bool(s.take_ferry("nowhere")["ok"]) and d.heir.gold == gold, "no passage to a place that is not listed")
	GameTravel.set_down(s, GameTravel.anchor_tile("hearthmere"), "test")
	s.creatures.clear()
	ok(not GameBoat.ferry_here(s) and not bool(s.take_ferry(rows[0])["ok"]) and d.heir.gold == gold, "and none away from the water, nor is it paid")


func test_trail_saved() -> void:
	var d := _fresh()
	var s := _at_harbour(d)
	s.take_ferry(GameBoat.ferries(s)[-1])
	ok(d.to_dict().has("ferry"), "the way back is saved")
	var d2 := GameDynasty.from_dict(JSON.parse_string(JSON.stringify(d.to_dict())))
	ok(d2 != null and JSON.stringify(d2.ferry) == JSON.stringify(d.ferry), "and loaded")
	for bad in [5, "x", {"a": 1}, [1, null, {}], [["x"]]]:
		var save: Dictionary = JSON.parse_string(JSON.stringify(d.to_dict()))
		save["ferry"] = bad
		var d3 := GameDynasty.from_dict(save)
		ok(d3 != null and d3.ferry.is_empty(), "a damaged one is dropped: %s" % str(bad))
	var old: Dictionary = JSON.parse_string(JSON.stringify(_fresh().to_dict()))
	ok(not old.has("ferry") and GameDynasty.from_dict(old).ferry.is_empty(), "a save from before the ferries loads")


## The raised dead cross with the heir; the ferry lands outside the walls, so a town's gate judges them as it does anyone's.
func test_dead_at_the_gate() -> void:
	var d := _fresh()
	d.undead = [{"id": 1, "species": "skeleton", "name": "Bones", "until": d.world.year + 50.0}]
	var s := _at_harbour(d)
	for r in GameBoat.ferries(s):
		if str(r["id"]) == "kingshold":
			ok(bool(s.take_ferry(r)["ok"]) and d.undead.size() == 1, "the dead go aboard with the heir")
			ok(not GameWalls.inside("kingshold", s.heir), "and are landed outside Kingshold's walls")


# ---------------------------------------------------------------- the screens

func _named(p: Node, prefix: String) -> Node:
	for c in p.find_children("*", "", true, false):
		if str(c.name).begins_with(prefix):
			return c
	return null


func _open(s: GameSandbox) -> Control:
	var p: Control = BoatPanel.new()
	p.dynasty = s.d
	p.sandbox = s
	root.add_child(p)
	await _frames(4)
	return p


func test_panels() -> void:
	var d := _fresh()
	var s := _at_harbour(d)
	var p := await _open(s)
	var b := _named(p, "Ferry_") as Button
	ok(b != null and not b.disabled and b.text.contains(GameBoat.text("btn_ferry")), "the ferryman's panel lists passages with an open key")
	ok(b.custom_minimum_size.y >= float(UiSettings.setting("touch_target_px")), "a fingertip tall")
	ok(_named(p, "Board") == null and _named(p, "Sail_") == null, "and nothing of a boat of their own")
	p.queue_free()
	d.heir.gold = 0
	p = await _open(s)
	b = _named(p, "Ferry_") as Button
	ok(b != null and b.text.contains(GameBoat.text("btn_work")), "with an empty purse the key works the passage")
	var was := s.heir
	b.pressed.emit()
	await _frames(3)
	ok(s.heir != was and d.heir.gold == 0, "and pressing it does")
	d = _fresh()
	s = _at_harbour(d, "brinehaven", "cutter")
	p = await _open(s)
	b = _named(p, "Far_") as Button
	ok(b != null and not b.disabled, "the boat's own panel lists the longer voyages")
	was = s.heir
	b.pressed.emit()
	await _frames(3)
	ok(s.heir != was, "and Sail goes there")


func test_screen() -> void:
	root.size = Vector2i(1280, 720)
	ok(BoatArt.dock_texture() != null and BoatArt.dock_texture().get_size() == Vector2(48, 40), "the landing stage is drawn")
	for h in GameBoat.hulls():
		ok(BoatArt.front(str(h["id"])).get_size() == BoatArt.texture(str(h["id"])).get_size(), "%s: her near side fits over her" % h["id"])
	for view in ["top", "25d"]:
		GraphicsSettings.set_world_view(view)
		GameDynasty.save_path = "user://test_boat_ferry_save.json"
		var app: Node = GameApp.new()
		root.add_child(app)
		await _frames()
		app.closed_badly = false
		app.new_game("Tess", "warrior", "faetouched", 7)
		await _frames(2)
		var d: GameDynasty = app.dynasty
		d.pending_event = {}
		_companion(d, "bren_cask")
		d.boat = {"kind": "cutter", "name": "Petrel", "aboard": false}
		app.show_sandbox()
		await _frames(4)
		var scr: Control = app.current
		GameTravel.set_down(scr.sb, _harbour(d, "brinehaven")["shore"], "test")
		scr.sb.creatures.clear()
		ok(scr._crew().is_empty(), "%s: ashore nobody is in the boat" % view)
		scr.sb.board_boat()
		scr.sb.creatures.clear()
		await _frames(4)
		ok(scr._crew().size() == 1 and scr._riding().has("front"), "%s: aboard, the companion is drawn in her" % view)
		ok(GameBoat.docks_in(d, Rect2i(scr.sb.heir - Vector2i(20, 20), Vector2i(40, 40))).size() == 1, "%s: the landing stage stands at the harbour" % view)
		app.queue_free()
		await _frames()
	GraphicsSettings.set_world_view("top")
	DirAccess.remove_absolute("user://test_boat_ferry_save.json")
