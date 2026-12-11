## Companions on the ground of the open world: they are only ever put on a tile a walker can stand on (the heir's own rules: not water,
## a town building, a wall, a shut gate, a tree, a rock or a built solid piece), whether hired, caught up, set down by a trip or a gate,
## or shut out by the night; one found on such a tile (a gate shut on them, a piece built where they stand) is moved to the nearest free
## one; a step never takes them onto one; and following costs little (a way found once and walked, not a search a tick).
## Run: godot --headless --path . -s res://tests/test_game_companion_ground.gd
extends SceneTree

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
	GameDynasty.save_path = "user://test_companion_ground.json"
	test_free_spot()
	test_catch_up()
	test_hiring()
	test_placing_sweep()
	test_shut_gate()
	test_built_on()
	test_trailing()
	test_follow_cost()
	print("companion ground tests: %d checks, %d failures" % [checks, fails])
	quit(1 if fails > 0 else 0)


## The heir's own test for a tile (GameSandbox.can_step's), kept apart from the code under test.
func _stands(d: GameDynasty, x: float, z: float) -> bool:
	return GamePath.passable(GamePath.world_ground(d), Vector3i(floori(x), GamePath.SURFACE, floori(z)), {"water": false, "ignore_blocks": false})


func _all_stand(sb: GameSandbox) -> String:
	for c in sb.companions:
		if not _stands(sb.d, float(c["x"]), float(c["z"])):
			return "%s at (%.1f, %.1f)" % [c["id"], float(c["x"]), float(c["z"])]
	return ""


func _sandbox(seed: int, hire: bool = true) -> GameSandbox:
	var d := GameDynasty.new_game(seed, "Tess", "warrior", "faetouched", "human")
	d.pending_event = {}
	d.heir.gold += 5000
	var sb := GameSandbox.start(d)
	if hire:
		for id in d.party.available_here(d):
			d.party.hire(d, str(id))
	return sb


func _steps(sb: GameSandbox, n: int, what: String) -> void:
	var bad := ""
	for i in n:
		sb.step(1)
		if bad == "":
			bad = _all_stand(sb)
			if bad != "":
				bad += " on tick %d" % i
	ok(bad == "", "%s: every companion stands on open ground every tick (%s)" % [what, bad if bad != "" else "all"])


# ---------------------------------------------------------------- the search

func test_free_spot() -> void:
	var open := func(_x: float, _z: float) -> bool: return true
	ok(GameCompanions.free_spot(open, Vector2(10.5, 10.5), Vector2(12.2, 10.7)) == Vector2(12.2, 10.7), "a spot that can be stood on is kept as it is")
	var wall := func(x: float, _z: float) -> bool: return x < 12.0   # everything from x 12 on is a wall
	var got := GameCompanions.free_spot(wall, Vector2(10.5, 10.5), Vector2(13.5, 10.5))
	ok(got == Vector2(11.5, 10.5), "one in a wall is put on the free tile nearest it on the heir's side: %s" % got)
	var island := func(x: float, z: float) -> bool: return floori(x) == 10 and floori(z) == 10
	ok(GameCompanions.free_spot(island, Vector2(10.5, 10.5), Vector2(14.5, 14.5), Vector2(10.5, 10.5)) == Vector2(10.5, 10.5), "with no other tile free it is the heir's own")
	var walled := func(x: float, z: float) -> bool: return not (floori(x) == 12 and floori(z) >= 0)   # a wall along x 12; beyond it is free
	var beyond := GameCompanions.free_spot(walled, Vector2(10.5, 10.5), Vector2(13.5, 10.5))
	ok(beyond.x < 12.0, "never on the far side of a wall from the heir (%s)" % beyond)
	var none := func(_x: float, _z: float) -> bool: return false
	ok(GameCompanions.free_spot(none, Vector2(3.5, 3.5), Vector2(5.0, 5.0), Vector2(3.5, 3.5)) == Vector2(3.5, 3.5), "nothing free at all: the fallback")
	var a := GameCompanions.free_spot(wall, Vector2(10.5, 10.5), Vector2(13.5, 12.5))
	var b := GameCompanions.free_spot(wall, Vector2(10.5, 10.5), Vector2(13.5, 12.5))
	ok(a == b, "the same answer every time (no dice)")


# ---------------------------------------------------------------- the QA's cases

## Seed 11: the heir at (162, 286) with a companion far behind: the catch-up put them in the miller's building and left them there.
func test_catch_up() -> void:
	var sb := _sandbox(11)
	ok(sb.d.party.members.size() == 2, "(two companions hired at Hearthmere: %d)" % sb.d.party.members.size())
	sb.step(1)
	sb.heir = Vector2i(162, 286)
	sb.companions[0]["x"] = 162.5 + 30.0
	sb.companions[0]["z"] = 286.5
	_steps(sb, 40, "caught up beside the miller's")
	var c: Dictionary = sb.companions[0]
	ok(Vector2(float(c["x"]), float(c["z"])).distance_to(sb.heir_point()) <= float(GameCompanions.setting("follow_catchup")), "and they did catch up")


## Seed 13: one hired with the heir at (166, 292) stood in a building from the start.
func test_hiring() -> void:
	var sb := _sandbox(13, false)
	sb.heir = Vector2i(166, 292)
	sb.step(1)
	sb.d.party.hire(sb.d, "maddy_thorn")
	ok(sb.d.party.has_member("maddy_thorn"), "(maddy_thorn is hired)")
	_steps(sb, 10, "hired at (166, 292)")
	var fresh := GameCompanions.agents_for(sb.d, sb.heir_point().x, sb.heir_point().y)
	ok(not fresh.is_empty() and _stands(sb.d, float(fresh[0]["x"]), float(fresh[0]["z"])), "a new agent beside the heir stands on open ground")


## Every open tile round Hearthmere's square, on several worlds: the party is put on open ground beside the heir (as a trip, a coach,
## an airship or a gate sets them down).
func test_placing_sweep() -> void:
	var bad := ""
	var tried := 0
	for seed in [11, 13, 17]:
		var d := GameDynasty.new_game(seed, "Tess", "warrior", "faetouched", "human")
		for id in ["bren_cask", "maddy_thorn", "orin_vale"]:
			if GameParty.def(id).is_empty():
				continue
			d.party.members.append({"id": id, "name": GameParty.def(id)["name"], "hp": 1, "mp": 0, "level": 10, "gen": 1, "due": 0.0, "battles": 0, "hired_gen": 1, "diseases": []})
		var a := GameWorldGen.anchor("hearthmere")
		for dx in range(-20, 21, 3):
			for dz in range(-20, 21, 3):
				var x := int(a["x"]) + dx
				var z := int(a["z"]) + dz
				if not _stands(d, x, z):
					continue
				tried += 1
				for c in GameCompanions.agents_for(d, float(x) + 0.5, float(z) + 0.5):
					if bad == "" and not _stands(d, float(c["x"]), float(c["z"])):
						bad = "seed %d, heir (%d, %d): %s at (%.1f, %.1f)" % [seed, x, z, c["id"], float(c["x"]), float(c["z"])]
	ok(tried > 50 and bad == "", "the party set down beside the heir on %d spots stands on open ground (%s)" % [tried, bad if bad != "" else "all"])


## The gates shut with the heir outside Hearthmere (161, 255): a companion in the gate's passage is moved out of it.
func test_shut_gate() -> void:
	var sb := _sandbox(11)
	sb.step(1)
	var gate: Dictionary = GameWalls.gates("hearthmere")[0]
	var day_s := float(GameDay.data()["settings"]["day_seconds"])
	var start := float(GameDay.data()["settings"]["start_phase"])
	sb.d.world_seconds = posmod(int((0.0 - start) * day_s), int(day_s))   # midnight
	ok(GameWalls.shut_now(sb.d), "(the gates are shut)")
	var outer: Vector2i = gate["outer"]
	var centre: Vector2i = gate["centre"]
	sb.companions[0]["x"] = float(centre.x) + 0.5
	sb.companions[0]["z"] = float(centre.y) + 0.5
	sb.heir = Vector2i(161, 255) if _stands(sb.d, 161, 255) else outer
	_steps(sb, 5, "the gate shut on one")
	sb.heir = outer
	_steps(sb, 30, "outside the shut gate")


## A piece built where a companion stands: they step off it.
func test_built_on() -> void:
	var sb := _sandbox(11)
	sb.step(3)
	var c: Dictionary = sb.companions[0]
	var t := Vector2i(floori(float(c["x"])), floori(float(c["z"])))
	sb.d.built[GamePath.key(Vector3i(t.x, GamePath.SURFACE, t.y))] = "wall"
	ok(not _stands(sb.d, float(c["x"]), float(c["z"])), "(a wall now stands where they do)")
	_steps(sb, 3, "a wall built on one")


## Seed 17: a trailing companion walked into the trees near (222, 124). The heir walks a long way there and back; they follow on open ground.
func test_trailing() -> void:
	var sb := _sandbox(17)
	sb.step(1)
	var bad := ""
	var start := Vector2i(222, 124)
	sb.heir = start
	sb.companions = GameCompanions.agents_for(sb.d, sb.heir_point().x, sb.heir_point().y)
	var moves := [Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 1), Vector2i(-1, 1), Vector2i(-1, 0), Vector2i(-1, -1), Vector2i(0, -1), Vector2i(1, -1)]
	var walked := 0
	for i in 120:
		var dir: Vector2i = moves[(i / 15) % moves.size()]
		if sb.can_step(dir.x, dir.y)["ok"]:
			sb.heir += dir   # (not `move`: the arrival and the walk's other effects are not wanted here)
			walked += 1
		sb.step(1)
		if bad == "":
			bad = _all_stand(sb)
	ok(walked > 30, "(the heir walked %d steps through the woods)" % walked)
	ok(bad == "", "companions trailing through the woods never step into a tree (%s)" % [bad if bad != "" else "all"])


# ---------------------------------------------------------------- the cost

## Seed 11, walking to Ironford with two companions: each tick took 100-1000 ms (a fresh search a tick each). Now a way is found and walked.
func test_follow_cost() -> void:
	var sb := _sandbox(11)
	sb.step(1)
	sb.walk_there("ironford")
	var n := 0
	var total := 0
	var worst := 0
	var far := 0.0
	for i in 150:
		if sb.route.is_empty():
			break
		sb.walk_one()
		var t := Time.get_ticks_usec()
		sb.step(1)
		var took := Time.get_ticks_usec() - t
		total += took
		worst = maxi(worst, took)
		n += 1
		for c in sb.companions:
			far = maxf(far, Vector2(float(c["x"]), float(c["z"])).distance_to(sb.heir_point()))
	var mean := float(total) / maxf(1.0, float(n)) / 1000.0
	print("following to Ironford: %d ticks, mean %.1f ms, worst %.1f ms, ways found %d, reused %d" % [n, mean, float(worst) / 1000.0, int(sb.path_cache["follow_found"]), int(sb.path_cache["follow_reused"])])
	ok(n >= 100, "(the heir walked %d ticks toward Ironford)" % n)
	ok(mean < 30.0, "following costs little: %.1f ms a tick on average (it was over 100)" % mean)
	ok(worst < 400000, "and no tick is long: the worst %.1f ms" % (float(worst) / 1000.0))
	ok(int(sb.path_cache["misses"]) == 0, "following never asks the step router (whose (from, to) would never come again): %d asked" % int(sb.path_cache["misses"]))
	ok(int(sb.path_cache["follow_reused"]) > 0 and int(sb.path_cache["follow_found"]) < n, "a way found is walked on and reused (%d found, %d reused, in %d ticks)" % [int(sb.path_cache["follow_found"]), int(sb.path_cache["follow_reused"]), n])
	ok(far <= float(GameCompanions.setting("follow_catchup")), "and they kept up (at most %.1f behind)" % far)
