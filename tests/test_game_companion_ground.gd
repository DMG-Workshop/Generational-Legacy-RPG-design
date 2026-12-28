## Companions on the ground of the open world: they are only ever put on a tile a walker can stand on (the heir's own rules: not water,
## a town building, a wall, a shut gate, a tree, a rock or a built solid piece), whether hired, caught up, set down by a trip or a gate,
## or shut out by the night; one found on such a tile (a gate shut on them, a piece built where they stand) is moved to the nearest free
## one; a step never takes them onto one; and following costs little (a way found once and walked, not a search a tick).
## A river between a companion and the heir on a seeded home map: they go along the bank to the nearest crossing and over it, or, with none
## near, catch up as one left far behind does (never left standing on the bank).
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
	test_river()
	test_river_haul()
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


# ---------------------------------------------------------------- rivers

## A seeded home map (world_gen 1) with one companion hired.
func _river_house(seed: int) -> GameDynasty:
	var d := GameDynasty.new_game(seed, "Tess", "warrior", "faetouched", "human")
	d.pending_event = {}
	d.world_gen = 2   # (the land these rivers were found on)
	GameWorldGen.sync(d)
	d.party.members.append({"id": "maddy_thorn", "name": GameParty.def("maddy_thorn")["name"], "hp": 10, "mp": 0, "level": 10, "gen": 1, "due": 0.0, "battles": 0, "hired_gen": 1, "diseases": []})
	return d


## The fords a walker reaches from a bank tile over standable ground within `r` tiles of the heir's tile `far` (a flood four ways, kept
## apart from the code under test), and whether the flood got to `far` (the other bank) at all.
func _flood(d: GameDynasty, from: Vector2i, far: Vector2i, r: float) -> Dictionary:
	var seen := {from: true}
	var queue: Array = [from]
	var head := 0
	var fords := 0
	var across := false
	while head < queue.size():
		var t: Vector2i = queue[head]
		head += 1
		if GameWorldGen.body_at(d.seed_value, t.x, t.y) == "ford":
			fords += 1
		if t == far:
			across = true
		for dir in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var n: Vector2i = t + dir
			if seen.has(n) or Vector2(n - far).length() > r or not _stands(d, float(n.x) + 0.5, float(n.y) + 0.5):
				continue
			seen[n] = true
			queue.append(n)
	return {"fords": fords, "across": across}


## A bank tile and the tile across a river from it (rows near Hearthmere, the river 2 to 11 tiles wide, both banks standable) where the
## companions' own search (`follow_nodes`) does not find the way over: with a way over (a ford) that stays within `within` tiles of the far
## tile when `ford`, or with no way over or round at all within `within` tiles of it when not. [] if there is none. (Not every ford tile
## is a way over: on a seeded map some line one bank only.)
func _river_spot(d: GameDynasty, ford: bool, within: float) -> Array:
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
			var f := _flood(d, a, b, within)
			if bool(f["across"]) != ford or (ford and int(f["fords"]) == 0):
				continue
			if bool(GamePath.find(g, Vector3i(a.x, GamePath.SURFACE, a.y), Vector3i(b.x, GamePath.SURFACE, b.y), "walker", int(GameCompanions.setting("follow_nodes")))["found"]):
				continue   # (the plain search sees the way over: not the case)
			return [a, b]
	return []


## Steps one companion at `bank` following a heir standing at `heir` for up to `ticks` ticks, with the sandbox's own router and step cache.
## {reached: the tick they were within follow_max of the heir and on the heir's side of the water (-1 never; across a narrow river from
## the heir is not), forded: whether they stood on a ford, regrouped, delivered, found: ways looked for, standing: off open ground}.
func _follow_over(d: GameDynasty, bank: Vector2i, heir: Vector2i, ticks: int, haul: bool = false) -> Dictionary:
	var g := GamePath.world_ground(d)
	var cache := GamePath.new_cache()
	var hp := Vector2(float(heir.x) + 0.5, float(heir.y) + 0.5)
	var view := GameCompanions.view(d, hp.x, hp.y, [], GamePath.cached_router(g, cache), g, cache)
	var agents := [GameCompanions.new_agent(0, "maddy_thorn", float(bank.x) + 0.5, float(bank.y) + 0.5)]
	if haul:
		GameCompanions.set_order(d, "maddy_thorn", "gather")
		agents[0]["order"] = "gather"
		agents[0]["load"] = {"oak": 8}
		agents[0]["haul"] = true
	var out := {"reached": -1, "forded": false, "regrouped": 0, "delivered": -1, "standing": ""}
	for t in ticks:
		var r := GameCompanions.step_all(d, agents, view, t)
		agents = r["agents"]
		var p := Vector2(float(agents[0]["x"]), float(agents[0]["z"]))
		if GameWorldGen.body_at(d.seed_value, floori(p.x), floori(p.y)) == "ford":
			out["forded"] = true
		if str(out["standing"]) == "" and not _stands(d, p.x, p.y):
			out["standing"] = "(%.1f, %.1f) on tick %d" % [p.x, p.y, t]
		for ev in r["events"]:
			if str(ev["type"]) == "regrouped":
				out["regrouped"] = int(out["regrouped"]) + 1
			if str(ev["type"]) == "delivered" and int(out["delivered"]) < 0:
				out["delivered"] = t
		if int(out["reached"]) < 0 and p.distance_to(hp) <= float(GameCompanions.setting("follow_max")) and bool(_flood(d, Vector2i(floori(p.x), floori(p.y)), heir, 9.0)["across"]):
			out["reached"] = t
			if not haul:
				break
		if haul and int(out["delivered"]) >= 0:
			break
	out["found"] = int(cache["follow_found"])
	return out


## Seed 4: a companion on one bank and the heir straight across a river, with a ford some way along it: the companions' search ran out
## (`follow_nodes`) before it found the ford, so they stood on the bank for good, a search a tick. They go along the bank and over the ford.
## Seed 1: the river runs on for a long way with no ford near: they stood on the bank too. They catch up as one left far behind does.
func test_river() -> void:
	var d := _river_house(4)
	ok(GameWorldGen.world_gen() == 2, "(the home map is laid out from its seed)")
	var spot := _river_spot(d, true, 18.0)
	ok(not spot.is_empty(), "(a river with a ford some way along it, its far bank out of the plain search's reach: %s)" % [spot])
	if not spot.is_empty():
		var r := _follow_over(d, spot[0], spot[1], 200)
		ok(int(r["reached"]) >= 0, "a companion across a river from the heir at %s gets to the heir's side at %s: on tick %d" % [spot[0], spot[1], int(r["reached"])])
		ok(bool(r["forded"]) and int(r["regrouped"]) == 0, "over the ford, on foot (forded %s, caught up %d times)" % [r["forded"], int(r["regrouped"])])
		ok(str(r["standing"]) == "", "and on open ground every tick (%s)" % r["standing"])
		ok(int(r["found"]) <= 6, "with a way found a few times, not a search a tick: %d" % int(r["found"]))
	var e := _river_house(1)
	var far := _river_spot(e, false, 30.0)
	ok(not far.is_empty(), "(a river with no ford and no way round within reach: %s)" % [far])
	if not far.is_empty():
		var r := _follow_over(e, far[0], far[1], 200)
		ok(int(r["reached"]) >= 0 and int(r["regrouped"]) == 1, "with no crossing near, they catch up as one left behind does (on tick %d, caught up %d times)" % [int(r["reached"]), int(r["regrouped"])])
		ok(str(r["standing"]) == "", "on open ground (%s)" % r["standing"])
		ok(int(r["found"]) <= 6, "after a few searches, not one a tick: %d" % int(r["found"]))


## A gathering companion taking a load to the heir across a river (the follow-up of #294: a companion walking to its work stood on the bank).
## A hauler is not held to `follow_catchup`: seed 1's ford is further along the bank than a follower would go.
func test_river_haul() -> void:
	var d := _river_house(1)
	var spot := _river_spot(d, true, 40.0)
	if spot.is_empty():
		ok(false, "(a river with a ford some way along it)")
		return
	var r := _follow_over(d, spot[0], spot[1], 200, true)
	ok(int(r["delivered"]) >= 0 and bool(r["forded"]), "a load is carried over the ford to the heir: delivered on tick %d, forded %s" % [int(r["delivered"]), r["forded"]])
	var far := _river_spot(d, false, 30.0)
	if not far.is_empty():
		var f := _follow_over(d, far[0], far[1], 200, true)
		ok(int(f["delivered"]) >= 0, "and with no crossing near it still reaches them: delivered on tick %d" % int(f["delivered"]))
