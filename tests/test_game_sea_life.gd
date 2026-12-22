## The creatures of the sea (GameSeaLife; data/world/sea_life.json, the `sea` creatures of data/creatures/creatures.json): no hunt, land spawn, event
## or tool of a creative house picks one; they are met under sail alone, seldom and at the level of the ground there; whatever comes of the fight the
## heir is left on open water in the boat or on dry ground, never on water without her; nothing of them is saved or draws the dynasty's dice.
## Run: godot --headless --path . -s res://tests/test_game_sea_life.gd
extends SceneTree

const GameApp := preload("res://ui/play/game_app.gd")
const SceneryArt := preload("res://ui/play/scenery_art.gd")
const BattleStage3D := preload("res://ui/play/battle_stage3d.gd")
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
	UiSettings.path = "user://test_sea_life_settings.cfg"
	GraphicsSettings.set_world_view("top")
	test_breaks()
	test_kept_apart()
	test_bodies()
	test_table()
	test_swimming()
	for g in range(0, GameFarLand.CURRENT + 1):
		for sd in SEEDS:
			test_by_hand(sd, g)
			test_voyages(sd, g)
	test_after_the_fight()
	test_ashore()
	test_ferry()
	test_quiet()
	await test_screen()
	print("%d checks, %d failures" % [checks, fails])
	quit(1 if fails > 0 else 0)


func _sea_ids() -> Array:
	return GameData.creatures.filter(func(c): return bool(c.get("sea", false))).map(func(c): return str(c["id"]))


func _fresh(seed_value: int = 7, far_gen: int = GameFarLand.CURRENT) -> GameDynasty:
	var d := GameDynasty.new_game(seed_value, "Tess", "warrior", "faetouched", "human")
	d.far_gen = far_gen
	GameWorldGen.sync(d)
	d.pending_event = {}
	d.boat = {"kind": "cutter", "name": "Petrel", "aboard": false}
	return d


## A sandbox with the heir ashore at Brinehaven's harbour.
func _harbour(d: GameDynasty) -> GameSandbox:
	var s := GameSandbox.start(d)
	GameTravel.set_down(s, GameBoat.harbour(d, "brinehaven", GameTravel.anchor_tile("brinehaven"))["shore"], "test")
	s.creatures.clear()
	return s


## The same, aboard on the open sea.
func _at_sea(d: GameDynasty) -> GameSandbox:
	var s := _harbour(d)
	ok(bool(s.board_boat()["ok"]), "the heir boards")
	for t in _open_sea(d):
		s.heir = t
		break
	s.creatures.clear()
	s.refresh()
	s.creatures.clear()
	return s


## A few tiles of the moat with nothing but sea round them.
func _open_sea(d: GameDynasty) -> Array:
	var out: Array = []
	var b := GameWorldGen.home_bounds()
	for z in range(b.position.y - 60, b.end.y + 60, 17):
		for x in range(b.position.x - 60, b.end.x + 60, 17):
			var all := true
			for o in [Vector2i.ZERO, Vector2i(12, 0), Vector2i(-12, 0), Vector2i(0, 12), Vector2i(0, -12), Vector2i(9, 9), Vector2i(-9, -9), Vector2i(9, -9), Vector2i(-9, 9)]:
				if GameSeaLanes.water_body(d.seed_value, x + o.x, z + o.y) != "sea" or not GameBoat.sail_ok(d, x + o.x, z + o.y):
					all = false
					break
			if all:
				out.append(Vector2i(x, z))
				if out.size() >= 200:
					return out
	return out


# ---------------------------------------------------------------- the data

func test_breaks() -> void:
	ok(GameSeaLife.validate().is_empty(), "the table passes: %s" % str(GameSeaLife.validate()))
	ok(_sea_ids().size() >= 4 and _sea_ids().size() <= 6, "a small set of sea creatures")
	var cases := {
		"no settings": func(t): t.erase("settings"),
		"one on every tile": func(t): t["settings"]["per_tile"] = 1.0,
		"a voyage that always meets one": func(t): t["settings"]["most"] = 1.0,
		"no foe in the words": func(t): t["text"]["met"] = "Splash.",
		"a creature that lives nowhere": func(t): t["creatures"].erase("siren"),
		"a wolf at sea": func(t): t["creatures"]["wolf"] = {"waters": ["sea"], "weight": 1.0},
		"a water that is none": func(t): t["creatures"]["siren"]["waters"] = ["well"],
		"no weight": func(t): t["creatures"]["siren"]["weight"] = 0,
		"an empty sea": func(t): t["creatures"]["kraken_spawn"]["waters"] = ["lake"]; t["creatures"]["sea_serpent"]["waters"] = ["lake"],
	}
	for name in cases:
		var t := GameSeaLife.data().duplicate(true)
		cases[name].call(t)
		ok(not GameSeaLife.problems(t).is_empty(), "the validator catches: %s" % name)


func test_kept_apart() -> void:
	var ids := _sea_ids()
	ok(not GameSpawn.wild().any(func(c): return str(c["id"]) in ids), "no hunt or spawn table holds one")
	var d := _fresh()
	ok(not JSON.stringify(GameCreative.creature_list()).contains("kraken_spawn"), "nor the tools of a creative house")
	for era in [1, 60, 300, 700, 1100]:
		d.gen = era
		for id in ids:
			ok(not GameEvents._in_era(d, GameCombat.creature_def(id)), "%s: no event of generation %d picks it" % [id, era])
	d.gen = 1
	for id in ids:
		ok(str(GameCombat.creature_def(id)["born"]) == "none", "%s: no young to find or tame" % id)
		ok(not (GameRanch.data()["size_of"] as Dictionary).has(id), "%s: no ranch keeps it" % id)
	ok(d.seed_value == 7, "a dynasty stands")


func test_bodies() -> void:
	for id in _sea_ids():
		var why := GameRaiseDead.body_why(id, str(GameCombat.creature_def(id)["name"]))
		if id == "drowned_sailor":
			ok(why == "", "a drowned sailor can be raised")
		else:
			ok(why.contains(str(GameCombat.creature_def(id)["name"])) and why.contains("sank"), "%s: its body sinks" % id)


func test_table() -> void:
	var d := _fresh()
	for body in ["sea", "lake", "river"]:
		for r in GameSeaLife.table(d, body, false):
			var c := GameCombat.creature_def(str(r["id"]))
			ok(d.era_gen() >= int(c["min_gen"]) and d.era_gen() <= int(c["max_gen"]) and float(r["weight"]) > 0.0, "%s belongs to the time" % r["id"])
	ok(not GameSeaLife.table(d, "sea", false).is_empty(), "something lives in the sea from the start")
	ok(GameSeaLife.table(d, "river", false).is_empty(), "nothing in a river")
	var day := GameSeaLife.table(d, "lake", false)
	var night := GameSeaLife.table(d, "lake", true)
	ok(float(night[0]["weight"]) > float(day[0]["weight"]), "the drowned walk by night")


# ---------------------------------------------------------------- by hand

func test_swimming() -> void:
	var d := _fresh()
	var s := _at_sea(d)
	for id in _sea_ids():
		ok(bool(GameBehaviour.params(id)["swimmer"]) and not bool(GameBehaviour.params(id)["flier"]), "%s swims" % id)
		var a := GameSeaLife._agent(s, id, s.heir.x + 3, s.heir.y)
		var near := 99.0
		for i in 60:
			a = GameBehaviour.step_all([a], GameBehaviour.world_view(d, [{"x": s.heir_point().x, "z": s.heir_point().y}]), d.seed_value, i)[0]
			near = minf(near, Vector2(float(a["x"]), float(a["z"])).distance_to(s.heir_point()))
			if not GameWorldGen.water_at(d.seed_value, floori(float(a["x"])), floori(float(a["z"]))):
				ok(false, "%s left the water" % id)
				break
		ok(near < 2.0, "%s comes to the boat (nearest %.1f)" % [id, near])
	# by a shore none comes out of the water
	s = _harbour(d)
	var out := s.heir
	s.board_boat()
	for id in _sea_ids():
		var a := GameSeaLife._agent(s, id, s.heir.x, s.heir.y)
		for i in 60:
			a = GameBehaviour.step_all([a], GameBehaviour.world_view(d, [{"x": float(out.x) + 0.5, "z": float(out.y) + 0.5}]), d.seed_value, i)[0]
			if not GameWorldGen.water_at(d.seed_value, floori(float(a["x"])), floori(float(a["z"]))):
				ok(false, "%s came ashore" % id)
				break
	ok(true, "none came ashore")


## Long sails by hand over open water: few are met, each at the level of its ground, and none twice.
func test_by_hand(sd: int, g: int) -> void:
	var d := _fresh(sd, g)
	var s := _at_sea(d)
	var seen := {}
	var sweeps := 0
	var state: int = d.rng.state
	var worst := 0
	for t in _open_sea(d):
		s.heir = t
		s.creatures = []
		s.rest_until = 0.0
		var t0 := Time.get_ticks_usec()
		GameSeaLife.refresh(s, true, int(s.setting("radius")))
		worst = maxi(worst, Time.get_ticks_usec() - t0)
		sweeps += 1
		ok(s.creatures.size() <= int(GameSeaLife.setting("max")), "never a crowd")
		for a in s.creatures:
			seen[a["uid"]] = true
			ok(GameSeaLife.is_sea(str(a["id"])) and GameWorldGen.water_at(sd, floori(float(a["x"])), floori(float(a["z"]))), "a sea creature in the water")
			ok(s._distance(a, s.heir) >= GameSeaLife.setting("safe") - 1.0, "not on top of the boat")
			ok(int(a["level"]) == GameLevels.level_for(d, floori(float(a["x"])), floori(float(a["z"]))), "at the level of its ground")
	ok(sweeps >= 50, "seed %d gen %d: there is open sea" % [sd, g])
	ok(seen.size() <= sweeps * 0.2, "seed %d gen %d: seldom (%d in %d looks)" % [sd, g, seen.size(), sweeps])
	ok(d.rng.state == state, "no dice of the dynasty's")
	var again := 0
	for t in _open_sea(d):
		s.heir = t
		s.creatures = []
		GameSeaLife.refresh(s, true, int(s.setting("radius")))
		again += s.creatures.size()
	ok(again == 0 or seen.size() > 0 and again < seen.size(), "one beaten or left behind does not come up again at once")
	print("by hand seed %d gen %d: %d met in %d separate looks, worst look %d us" % [sd, g, seen.size(), sweeps, worst])


# ---------------------------------------------------------------- on a voyage

func test_voyages(sd: int, g: int) -> void:
	var d := _fresh(sd, g)
	var state: int = d.rng.state
	var met := {100: 0, 1000: 0, 20000: 0}
	for n in met:
		for i in 1000:
			if GameSeaLife.met_on(d, Vector2i(i, 3), Vector2i(9, i), n, i * 77) != "":
				met[n] += 1
	ok(met[100] < 30 and met[1000] > 40 and met[1000] < 130 and met[20000] > 330 and met[20000] < 470, "seed %d: seldom, and more often the longer the way (%s)" % [sd, str(met)])
	ok(d.rng.state == state, "no dice")
	# a real voyage that meets one
	var s := _harbour(d)
	var rows: Array = GameBoat.far_voyages(s)["rows"]
	if rows.is_empty():
		print("seed %d gen %d: no longer voyage from Brinehaven" % [sd, g])
		return
	var r: Dictionary = rows[0]
	var land := GameBoat._land_at(d, r)
	ok(land != GameBoat.NONE, "it has a landing")
	var at := int(d.world_seconds)
	while GameSeaLife.met_on(d, s.heir, land, int(r["tiles"]), at) == "" and at < int(d.world_seconds) + 5000:
		at += 1
	d.world_seconds = float(at)
	r = GameBoat.far_voyages(s)["rows"][0]
	var told := s.sail_far(r)
	ok(bool(told["ok"]) and d.state == "life", "the voyage goes: %s" % told["text"])
	ok(d.battle != null and GameSeaLife.fought(d.battle) and str(told["text"]).contains("rose"), "seed %d gen %d: a creature of the sea is met, and it is told" % [sd, g])
	ok(not GameBoat.aboard(d) and GamePath.passable(GamePath.world_ground(d), Vector3i(s.heir.x, GameBuild.SURFACE, s.heir.y), GamePath.data()["movers"]["walker"]), "the heir stands on dry ground")
	if d.battle == null:
		return
	land = s.heir
	d.battle.result = "fled"
	d.finish_battle()
	s.after_fight()
	ok(d.battle == null and s.heir == land, "who flees it stays on the shore")


# ---------------------------------------------------------------- after a fight

## Puts a creature beside the boat and lets it reach her; the fight, or null.
func _caught(s: GameSandbox, id: String) -> GameBattle:
	var a := GameSeaLife._agent(s, id, s.heir.x + 1, s.heir.y)
	a["mode"] = "chase"
	s.creatures = [a]
	s._contact()
	return s.d.battle


func test_after_the_fight() -> void:
	for id in _sea_ids():
		for how in ["fled", "victory", "defeat"]:
			var d := _fresh()
			var s := _at_sea(d)
			var here := s.heir
			var b := _caught(s, id)
			ok(b != null and str(b.enemies[0]["id"]) == id, "%s: it reaches the boat" % id)
			if b == null:
				continue
			b.result = how
			if how == "defeat":
				d.heir.hp = 0
			elif how == "victory":
				for e in b.enemies:
					e["hp"] = 0
			d.finish_battle()
			_check_after(s, id + " " + how, here)


func _check_after(s: GameSandbox, what: String, here: Vector2i) -> void:
	var d := s.d
	ok(d.battle == null, "%s: the fight ends" % what)
	if d.battle != null:
		return
	if d.state == "life":
		s.after_fight()
		ok(GameBoat.aboard(d) and s.heir == here and GameBoat.sail_ok(d, s.heir.x, s.heir.y), "%s: the heir is still aboard on open water" % what)
		ok(not s.creatures.any(func(a): return GameSeaLife.is_sea(str(a["id"]))), "%s: and has a breather" % what)
		for r in d.drops:
			ok(GameBoat.sail_ok(d, int(r["x"]), int(r["z"])), "%s: the spoils float" % what)
	var g := GameDynasty.from_dict(JSON.parse_string(JSON.stringify(d.to_dict())))
	ok(not JSON.stringify(d.to_dict()).contains("sea_met"), "%s: nothing new is saved" % what)
	if g.state == "life":
		var t := GameSandbox.start(g)
		ok(GameBoat.aboard(g) and GameBoat.sail_ok(g, t.heir.x, t.heir.y) or not GameBoat.aboard(g) and GamePath.passable(GamePath.world_ground(g), Vector3i(t.heir.x, GameBuild.SURFACE, t.heir.y), GamePath.data()["movers"]["walker"]), "%s: loaded, the heir stands where they can" % what)


func test_ashore() -> void:
	var d := _fresh()
	var s := _harbour(d)
	ok(_caught(s, "reef_crab") == null, "nothing of the sea reaches a heir ashore")
	s.refresh()
	ok(not s.creatures.any(func(a): return GameSeaLife.is_sea(str(a["id"]))), "and it is let go")
	s.board_boat()
	s.creatures = [GameSeaLife._agent(s, "reef_crab", s.heir.x + 6, s.heir.y)]
	s.disembark_boat()
	ok(not GameBoat.aboard(d) and not s.creatures.any(func(a): return GameSeaLife.is_sea(str(a["id"]))), "stepping ashore leaves them behind")


## A ferry keeps to waters its crew knows: even in a sea where every voyage is met, it meets nothing.
func test_ferry() -> void:
	var set: Dictionary = GameSeaLife.data()["settings"]
	var was := set.duplicate()
	set["per_1000"] = 100000.0
	set["most"] = 1.0
	var d := _fresh()
	var s := _harbour(d)
	ok(bool(s.sail_far(GameBoat.far_voyages(s)["rows"][0])["ok"]) and d.battle != null, "in such a sea a voyage is met")
	d = _fresh()
	d.boat = {}
	d.heir.gold = 100000
	s = _harbour(d)
	var rows := GameBoat.ferries(s)
	ok(not rows.is_empty() and bool(s.take_ferry(rows[0])["ok"]) and d.battle == null, "and a ferry is not")
	set.merge(was, true)


func test_quiet() -> void:
	var d := _fresh()
	var s := _at_sea(d)
	s.rest_until = d.world_seconds + 50.0
	for t in _open_sea(d):
		s.heir = t
		GameSeaLife.refresh(s, true, 10)
	ok(s.creatures.is_empty(), "none in the breather after a fight")


# ---------------------------------------------------------------- the screen

func test_screen() -> void:
	ok(SceneryArt.scene_id(SceneryArt.far_key("sea")) == "sea", "the sea has its own scene")
	ok(BattleStage3D.stage_of(SceneryArt.far_key("sea")) == "sea", "and its own stage in 2.5D")
	root.size = Vector2i(1280, 720)
	for view in ["top", "25d"]:
		GraphicsSettings.set_world_view(view)
		GameDynasty.save_path = "user://test_sea_life_save.json"
		var app: Node = GameApp.new()
		root.add_child(app)
		await _frames()
		app.closed_badly = false
		app.new_game("Tess", "warrior", "faetouched", 7)
		await _frames(2)
		var d: GameDynasty = app.dynasty
		d.pending_event = {}
		d.boat = {"kind": "cutter", "name": "Petrel", "aboard": false}
		app.show_sandbox()
		await _frames(4)
		var scr: Control = app.current
		GameTravel.set_down(scr.sb, GameBoat.harbour(d, "brinehaven", GameTravel.anchor_tile("brinehaven"))["shore"], "test")
		scr.sb.board_boat()
		_caught(scr.sb, "reef_crab")
		await _frames(4)
		ok(scr._fight != null and str(scr._fight.land) == SceneryArt.far_key("sea"), "%s: the fight is on the boat's deck" % view)
		app.queue_free()
		await _frames()
	GraphicsSettings.set_world_view("top")
	DirAccess.remove_absolute("user://test_sea_life_save.json")
