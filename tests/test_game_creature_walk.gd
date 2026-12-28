## Kept creatures that follow the party walk behind the heir in the open world (GameCreatureAllies.reconcile_walkers/step_walkers on
## GameCompanions' own follow rules, GameSandbox.kept_walkers; drawn by the sandbox screen from above and in 2.5D): none walk with
## nobody sent along, the ones that can fight do (at most max_following; one hurt and resting, grown too little or sent home does
## not), they keep close behind the heir on open ground only, they get over a river as companions do, nothing is saved and no die is
## drawn, and the screens draw them (both views).
## Run: godot --headless --path . -s res://tests/test_game_creature_walk.gd
extends SceneTree

const GameApp := preload("res://ui/play/game_app.gd")
const UiSettings := preload("res://ui/play/ui_settings.gd")
const GraphicsSettings := preload("res://ui/play/graphics_settings.gd")
const SandboxScreen := preload("res://ui/play/sandbox_screen.gd")

var fails := 0
var checks := 0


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
	GameDynasty.save_path = "user://test_creature_walk.json"
	UiSettings.path = "user://test_creature_walk.cfg"
	test_who_walks()
	test_walking()
	test_nothing_saved()
	test_river()
	await test_screens()
	GraphicsSettings.set_world_view("top")
	print("creature walk tests: %d checks, %d failures" % [checks, fails])
	quit(1 if fails > 0 else 0)


func _stands(d: GameDynasty, x: float, z: float) -> bool:
	return GamePath.passable(GamePath.world_ground(d), Vector3i(floori(x), GamePath.SURFACE, floori(z)), {"water": false, "ignore_blocks": false})


func _kept(d: GameDynasty, species: String, name: String, grown: bool = true) -> Dictionary:
	var e := GameRoster.add(d, species, name)
	if grown:
		e["age"] = GameRanch.egg_years(e) + float(GameRanch.size_of(species)["young"]) + 0.5
		e["stage"] = GameRanch.stage_at(e, float(e["age"]))
	return e


func _house(seed_value: int = 17, hire: bool = true) -> GameDynasty:
	var d := GameDynasty.new_game(seed_value, "Tess", "warrior", "faetouched", "human")
	d.pending_event = {}
	d.heir.gold += 5000
	d.house[GameHouse.RANCH] = 3
	if hire:
		for id in d.party.available_here(d):
			d.party.hire(d, str(id))
	return d


func test_who_walks() -> void:
	var d := _house(17, false)
	var sb := GameSandbox.start(d)
	var wolf := _kept(d, "wolf", "Ash")
	var ogre := _kept(d, "ogre", "Brakk")
	var drake := _kept(d, "drake", "Ember")
	_kept(d, "wolf", "Pip", false)   # still young
	sb.step(3)
	ok(sb.kept_walkers.is_empty(), "nobody walks while nobody is sent along")
	ok(GameCreatureAllies.reconcile_walkers(d, [], 5.5, 5.5).is_empty(), "and reconcile asks for none")
	GameCreatureAllies.set_follow(d, int(wolf["id"]), true)
	GameCreatureAllies.set_follow(d, int(ogre["id"]), true)
	ok(GameCreatureAllies.set_follow(d, int(drake["id"]), true) == "", "(only max_following go: the third is refused)")
	sb.step(2)
	ok(sb.kept_walkers.size() == 2 and int(sb.kept_walkers[0]["cid"]) == int(wolf["id"]) and int(sb.kept_walkers[1]["cid"]) == int(ogre["id"]), "the two sent along walk, in roster order")
	ok(str(sb.kept_walkers[0]["species"]) == "wolf", "each knows its kind")
	var first: Dictionary = sb.kept_walkers[0]
	sb.step(2)
	ok(int(sb.kept_walkers[0]["cid"]) == int(first["cid"]) and sb.kept_walkers.size() == 2, "they are the same two from tick to tick")
	# hurt in a fight: it rests at home and stops walking
	wolf["rest_until"] = float(d.world.year) + 2.0
	sb.step(1)
	ok(sb.kept_walkers.size() == 1 and int(sb.kept_walkers[0]["cid"]) == int(ogre["id"]), "one resting from a fight stays at home")
	wolf.erase("rest_until")
	sb.step(1)
	ok(sb.kept_walkers.size() == 2, "and walks again once rested")
	# sent home
	GameCreatureAllies.set_follow(d, int(ogre["id"]), false)
	sb.step(1)
	ok(sb.kept_walkers.size() == 1 and int(sb.kept_walkers[0]["cid"]) == int(wolf["id"]), "one left at home stops walking")
	# one that cannot fight just now (unhappy) does not walk
	wolf["mood"] = 0
	sb.step(1)
	ok(sb.kept_walkers.is_empty(), "an unhappy one stays at home")


func test_walking() -> void:
	var d := _house(17, true)
	var sb := GameSandbox.start(d)
	sb.creatures.clear()
	var wolf := _kept(d, "wolf", "Ash")
	var ogre := _kept(d, "ogre", "Brakk")
	GameCreatureAllies.set_follow(d, int(wolf["id"]), true)
	GameCreatureAllies.set_follow(d, int(ogre["id"]), true)
	sb.step(1)
	var hp := sb.heir_point()
	var all_beside := true
	for a in sb.kept_walkers:
		all_beside = all_beside and Vector2(float(a["x"]), float(a["z"])).distance_to(hp) <= float(GameCompanions.setting("follow_min")) + 2.0
		all_beside = all_beside and _stands(d, float(a["x"]), float(a["z"]))
	ok(all_beside, "they start beside the heir on ground a walker can stand on")
	var spots := {}
	for a in sb.companions:
		spots[Vector2i(floori(float(a["x"])), floori(float(a["z"])))] = true
	for a in sb.kept_walkers:
		spots[Vector2i(floori(float(a["x"])), floori(float(a["z"])))] = true
	ok(spots.size() >= 3, "and not all on one tile with the companions (%d places)" % spots.size())
	# the heir walks off over open ground; they follow and keep close
	var moves := [Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 1), Vector2i(-1, 1), Vector2i(-1, 0), Vector2i(-1, -1), Vector2i(0, -1), Vector2i(1, -1)]
	var walked := 0
	var bad := ""
	var far := 0.0
	var moved_from: Array = []
	for a in sb.kept_walkers:
		moved_from.append(Vector2(float(a["x"]), float(a["z"])))
	for i in 160:
		var dir: Vector2i = moves[(i / 20) % moves.size()]
		if sb.can_step(dir.x, dir.y)["ok"]:
			sb.heir += dir
			walked += 1
		sb.step(1)
		for a in sb.kept_walkers:
			if bad == "" and not _stands(d, float(a["x"]), float(a["z"])):
				bad = "%s at (%.1f, %.1f) on tick %d" % [a["species"], float(a["x"]), float(a["z"]), i]
			far = maxf(far, Vector2(float(a["x"]), float(a["z"])).distance_to(sb.heir_point()))
	ok(walked > 30, "(the heir walked %d steps)" % walked)
	ok(bad == "", "they stand on open ground every tick (%s)" % bad)
	ok(far <= float(GameCompanions.setting("follow_catchup")) + 1.0, "they never fall far behind (%.1f tiles at most)" % far)
	var moved := false
	for k in sb.kept_walkers.size():
		moved = moved or Vector2(float(sb.kept_walkers[k]["x"]), float(sb.kept_walkers[k]["z"])).distance_to(moved_from[k]) > 3.0
	ok(moved, "and they did walk")
	# left far behind by a jump (a journey): caught up beside the heir
	sb.heir += Vector2i(0, 40)
	if not _stands(d, sb.heir_point().x, sb.heir_point().y):
		sb.heir = GameCompanions.free_spot(GameCompanions.walker_ok(GamePath.world_ground(d)), sb.heir_point(), sb.heir_point(), sb.heir_point()).floor()
	sb.step(2)
	var near := true
	for a in sb.kept_walkers:
		near = near and Vector2(float(a["x"]), float(a["z"])).distance_to(sb.heir_point()) <= float(GameCompanions.setting("follow_catchup")) and _stands(d, float(a["x"]), float(a["z"]))
	ok(near, "after a jump they are brought up beside the heir")
	# the party's own agents are untouched by them
	ok(sb.companions.size() == d.party.members.size(), "the companions' agents are the party's, no more")


func test_nothing_saved() -> void:
	var a := _house(23, true)
	var b := _house(23, true)
	var sa := GameSandbox.start(a)
	var sbx := GameSandbox.start(b)
	var wolf := _kept(b, "wolf", "Ash")
	_kept(a, "wolf", "Ash")
	GameCreatureAllies.set_follow(b, int(wolf["id"]), true)
	for i in 30:
		sa.step(1)
		sbx.step(1)
	ok(not sbx.kept_walkers.is_empty(), "(one walks)")
	ok(a.rng.state == b.rng.state, "walking draws no die")
	var wd := b.to_dict()
	ok(not JSON.stringify(wd).contains("kept_walkers") and not JSON.stringify(wd).contains("walkers"), "nothing of the walk is saved")
	ok(sa.companions.size() == sbx.companions.size(), "(the companions are the same in number)")
	# the same walk twice is the same
	var runs: Array = []
	for k in 2:
		var d := _house(23, true)
		var s := GameSandbox.start(d)
		var w := _kept(d, "wolf", "Ash")
		GameCreatureAllies.set_follow(d, int(w["id"]), true)
		for i in 20:
			if s.can_step(1, 0)["ok"]:
				s.heir += Vector2i(1, 0)
			s.step(1)
		runs.append(JSON.stringify(s.kept_walkers))
	ok(runs[0] == runs[1], "the same house walks the same way")


# ---------------------------------------------------------------- a river, as the companions' (#302)

func _flood(d: GameDynasty, from: Vector2i, far: Vector2i, r: float) -> bool:
	var seen := {from: true}
	var queue: Array = [from]
	var head := 0
	while head < queue.size():
		var t: Vector2i = queue[head]
		head += 1
		if t == far:
			return true
		for dir in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var n: Vector2i = t + dir
			if seen.has(n) or Vector2(n - far).length() > r or not _stands(d, float(n.x) + 0.5, float(n.y) + 0.5):
				continue
			seen[n] = true
			queue.append(n)
	return false


## A bank tile and the tile across a river from it that a walker reaches by a ford some way along the bank (the plain search does not
## see it: the companions' own test finds the same places).
func _river_spot(d: GameDynasty) -> Array:
	var home := GameWorldGen.anchor("hearthmere")
	var g := GamePath.world_ground(d)
	for z in range(int(home["z"]) - 160, int(home["z"]) + 160, 7):
		var x := int(home["x"]) - 160
		while x < int(home["x"]) + 160:
			x += 1
			if GameWorldGen.body_at(d.seed_value, x, z) != "river":
				continue
			var e := x
			while e < x + 12 and GameWorldGen.body_at(d.seed_value, e, z) == "river":
				e += 1
			var a := Vector2i(x - 2, z)
			var b := Vector2i(e + 2, z)
			if e - x < 2 or e >= x + 12 or not _stands(d, x - 1, z) or not _stands(d, a.x, a.y) or not _stands(d, b.x, b.y) or not _stands(d, e, z):
				x = e
				continue
			x = e
			if not _flood(d, a, b, 18.0):
				continue
			if bool(GamePath.find(g, Vector3i(a.x, GamePath.SURFACE, a.y), Vector3i(b.x, GamePath.SURFACE, b.y), "walker", int(GameCompanions.setting("follow_nodes")))["found"]):
				continue
			return [a, b]
	return []


func test_river() -> void:
	var d := GameDynasty.new_game(4, "Tess", "warrior", "faetouched", "human")
	d.pending_event = {}
	d.world_gen = 2   # (the land this river was found on)
	GameWorldGen.sync(d)
	d.house[GameHouse.RANCH] = 3
	var wolf := _kept(d, "wolf", "Ash")
	GameCreatureAllies.set_follow(d, int(wolf["id"]), true)
	var spot := _river_spot(d)
	ok(not spot.is_empty(), "(a river with a ford some way along it, the far bank out of the plain search's reach: %s)" % [spot])
	if spot.is_empty():
		return
	var g := GamePath.world_ground(d)
	var cache := GamePath.new_cache()
	var heir := Vector2(float((spot[1] as Vector2i).x) + 0.5, float((spot[1] as Vector2i).y) + 0.5)
	var view := GameCompanions.view(d, heir.x, heir.y, [], GamePath.cached_router(g, cache), g, cache)
	var agents := GameCreatureAllies.reconcile_walkers(d, [], float((spot[0] as Vector2i).x) + 0.5, float((spot[0] as Vector2i).y) + 0.5)
	ok(agents.size() == 1, "(the wolf walks)")
	var reached := -1
	var forded := false
	var caught := false
	var standing := ""
	for t in 220:
		agents = GameCreatureAllies.step_walkers(d, agents, view)
		var p := Vector2(float(agents[0]["x"]), float(agents[0]["z"]))
		if GameWorldGen.body_at(d.seed_value, floori(p.x), floori(p.y)) == "ford":
			forded = true
		if standing == "" and not _stands(d, p.x, p.y):
			standing = "(%.1f, %.1f) on tick %d" % [p.x, p.y, t]
		if p.distance_to(heir) <= float(GameCompanions.setting("follow_max")) and _flood(d, Vector2i(floori(p.x), floori(p.y)), spot[1], 9.0):
			reached = t
			break
	ok(reached >= 0, "a creature across a river from the heir gets over to the heir's side (on tick %d)" % reached)
	ok(forded, "by the ford, on foot")
	ok(standing == "", "and on open ground every tick (%s)" % standing)
	ok(int(cache["follow_found"]) <= 6, "with a way found a few times, not a search a tick: %d" % int(cache["follow_found"]))


# ---------------------------------------------------------------- the screens

func test_screens() -> void:
	root.size = Vector2i(1280, 720)
	for mode in ["top", "25d"]:
		GraphicsSettings.set_world_view(mode)
		var app: Node = GameApp.new()
		root.add_child(app)
		await _frames(3)
		app.closed_badly = false
		app.new_game("Tess", "warrior", "faetouched", 7)
		await _frames(2)
		var d: GameDynasty = app.dynasty
		d.pending_event = {}
		d.house[GameHouse.RANCH] = 3
		var wolf := _kept(d, "wolf", "Ash")
		GameCreatureAllies.set_follow(d, int(wolf["id"]), true)
		app.show_sandbox()
		await _frames(3)
		var map: Node = app.current
		ok(map is SandboxScreen, "the open world is up (%s)" % mode)
		var sb: GameSandbox = map.sb
		sb.creatures.clear()
		sb.step(2)
		ok(sb.kept_walkers.size() == 1, "(the wolf walks, %s)" % mode)
		map._process(0.016)
		await _frames(3)
		if mode == "25d":
			ok(map.in_3d() and map.view3d != null, "2.5D is shown")
			ok(map.view3d.sprites.has("k%d" % int(wolf["id"])), "the wolf is a figure in the 2.5D view: %s" % str(map.view3d.sprites.keys().filter(func(k): return str(k).begins_with("k"))))
			sb.step(1)
			GameCreatureAllies.set_follow(d, int(wolf["id"]), false)
			sb.step(1)
			map._process(0.016)
			await _frames(2)
			ok(not map.view3d.sprites.has("k%d" % int(wolf["id"])) or not (map.view3d.sprites["k%d" % int(wolf["id"])] as Node3D).visible, "sent home, it is no longer drawn")
		else:
			ok(not map.in_3d(), "the view from above is shown")
			map.queue_redraw()
			await _frames(3)
			ok(map.glide != null, "(the view from above draws a frame with a walker in it: any script error fails the suite)")
		app.queue_free()
		await _frames(2)
	GraphicsSettings.set_world_view("top")
