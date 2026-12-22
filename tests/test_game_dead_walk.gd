## The raised dead on the open world (GameDeadWalk, GameSandbox.dead_walkers): they walk behind the heir as companions do; at a town
## that turns them away they walk to a spot outside its walls near the gate the heir came in by and wait there (open ground a walker
## can stand on, off the road, clear of the gate, the signposts and the wall, apart from one another, the same every time); paying, or
## the heir walking off the town's ground, brings them back; nobody jumps from place to place at the town's edge; they fight again once
## with the heir; nothing is saved and no die is drawn; and both views and the minimap draw them.
## Run: godot --headless --path . -s res://tests/test_game_dead_walk.gd
extends SceneTree

const GameApp := preload("res://ui/play/game_app.gd")
const UiSettings := preload("res://ui/play/ui_settings.gd")
const GraphicsSettings := preload("res://ui/play/graphics_settings.gd")
const SpriteArt := preload("res://ui/play/sprite_art.gd")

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
	GameDynasty.save_path = "user://test_dead_walk.json"
	UiSettings.path = "user://test_dead_walk.cfg"
	test_data()
	test_spots()
	test_old_save_and_no_gate()
	test_refused()
	test_toll()
	test_jump()
	test_edge()
	test_untouched()
	test_together()
	test_indoors()
	test_aboard()
	await test_screens()
	GraphicsSettings.set_world_view("top")
	print("dead walk tests: %d checks, %d failures" % [checks, fails])
	quit(1 if fails > 0 else 0)


func _dyn(n: int = 3, seed_value: int = 11, place: String = "greenvale") -> GameDynasty:
	var d := GameDynasty.new_game(seed_value, "Mor", "necromancer", "faetouched", "human")
	_raise(d, n)
	d.world.visit(place)
	d.world.location = place
	return d


func _raise(d: GameDynasty, n: int) -> void:
	d.pending_event = {}
	d.heir.level = 12
	d.heir.gold = 100000
	d.heir.hp = d.heir.max_hp()
	d.world_seconds = _noon(d)
	for i in n:
		d.undead.append({"id": d._take_id(), "species": ["skeleton", "wolf", "ogre"][i % 3], "name": "Risen %d" % (i + 1), "until": d.world.year + 40.0})


## A moment of the day when the gates stand open.
func _noon(d: GameDynasty) -> float:
	var was := d.world_seconds
	for i in 200:
		if GameDay.hour(d) > 9.0 and GameDay.hour(d) < 12.0:
			break
		d.world_seconds += 30.0
	var at := d.world_seconds
	d.world_seconds = was
	return at


func _ground_ok(d: GameDynasty) -> Callable:
	return GameCompanions.walker_ok(GamePath.world_ground(d))


func _at(a: Dictionary) -> Vector2:
	return Vector2(float(a["x"]), float(a["z"]))


func test_data() -> void:
	ok(GameDeadWalk.validate().is_empty(), "undead_welcome.json's stand is sound: %s" % str(GameDeadWalk.validate()))
	var saved := GameUndeadWelcome._cache
	for change in [["apart", 0.5], ["reach", 1], ["search", 200], ["road_gap", 0], ["walk_slack", 0.1], ["leave_margin", "x"]]:
		var bad := saved.duplicate(true)
		bad["stand"][change[0]] = change[1]
		GameUndeadWelcome._cache = bad
		ok(not GameDeadWalk.validate().is_empty(), "the validator refuses stand.%s = %s" % change)
	var none := saved.duplicate(true)
	none.erase("stand")
	GameUndeadWelcome._cache = none
	ok(not GameDeadWalk.validate().is_empty(), "and a missing stand")
	GameUndeadWelcome._cache = saved


## What is wrong with a waiting spot ("" when nothing is).
func _wrong(d: GameDynasty, place: String, t: Vector2i, others: Array, w: Callable) -> String:
	if GameWorldGen.is_nowhere(t):
		return "nowhere"
	if not w.call(float(t.x) + 0.5, float(t.y) + 0.5):
		return "not walkable"
	if GameWalls.inside(place, t):
		return "inside the wall"
	if GameRoads.on_road(d, t.x, t.y) or GameRoads.lane(t.x, t.y) or GameTown.street_at(t.x, t.y):
		return "on the road"
	if not GameRoads.post_near(d, t.x + 0.5, t.y + 0.5, 2.0).is_empty():
		return "at a signpost"
	for g in GameWalls.gates(place):
		for p in g["tiles"]:
			if Vector2(t - (p as Vector2i)).length() < 3.0:
				return "in a gate"
	for o in others:
		if Vector2(t - (o as Vector2i)).length() < 2.0:
			return "on another"
	return ""


## Every gate of every town with a stance, over several worlds, with more dead than a house may hold.
func test_spots() -> void:
	var n := 0
	var wrong: Array = []
	var far := 0.0
	var beyond := 0
	for sd in [11, 77, 1000]:
		var d := _dyn(0, sd)
		var sb := GameSandbox.start(d)
		var state := d.rng.state
		var w := _ground_ok(d)
		for place in GameUndeadWelcome.data()["towns"]:
			for g in GameWalls.gates(str(place)):
				var out: Vector2i = g["outer"]
				var taken: Array = []
				for id in 5:
					var t := GameDeadWalk.spot(d, str(place), out, id, taken, w)
					var why := _wrong(d, str(place), t, taken, w)
					if why != "":
						wrong.append("%s seed %d, dead %d: %s" % [g["id"], sd, id, why])
					if t != GameDeadWalk.spot(d, str(place), out, id, taken, w):
						wrong.append("%s seed %d: not the same twice" % [g["id"], sd])
					var dist := Vector2(t - out).length()
					far = maxf(far, dist)
					beyond += 1 if dist > GameDeadWalk.setting("reach") else 0
					taken.append(t)
					n += 1
		ok(d.rng.state == state and sb != null, "choosing draws no die (seed %d)" % sd)
	ok(n > 200 and wrong.is_empty(), "%d waiting spots are open ground off the road, clear of gates, posts and each other, and stable: %s" % [n, str(wrong.slice(0, 6))])
	ok(far <= 34.0 and beyond * 5 < n, "and by the gate (%d of %d past the reach, the furthest %.1f tiles off)" % [beyond, n, far])


## The authored round-walled towns of an old save, and a place with no wall or gate at all.
func test_old_save_and_no_gate() -> void:
	var d := _dyn(0, 5)
	d.world_gen = 0
	d.town_gen = 0
	d.delve_gen = 0
	d.far_gen = 0
	GameSandbox.start(d)
	var w := _ground_ok(d)
	var wrong: Array = []
	for place in ["kingshold", "ironford", "hearthmere"]:
		for g in GameWalls.gates(place):
			var taken: Array = []
			for id in 3:
				var t := GameDeadWalk.spot(d, place, g["outer"], id, taken, w)
				var why := _wrong(d, place, t, taken, w)
				if why != "":
					wrong.append("%s %s" % [g["id"], why])
				taken.append(t)
	ok(wrong.is_empty(), "an old save's towns have their spots too: %s" % str(wrong))
	d = _dyn(0, 11)
	GameSandbox.start(d)
	w = _ground_ok(d)
	ok(GameWalls.gates("greenvale").is_empty() and GameDeadWalk.gate_for("greenvale", Vector2i.ZERO).is_empty(), "(Greenvale has no gate)")
	var a := GameTravel.anchor_tile("greenvale")
	for near in [a + Vector2i(50, 0), a + Vector2i(0, -50), a]:
		var taken: Array = []
		for id in 3:
			var t := GameDeadWalk.spot(d, "greenvale", near, id, taken, w)
			ok(w.call(t.x + 0.5, t.y + 0.5) and not GameRoads.on_road(d, t.x, t.y) and Vector2(t - a).length() > float(GameWorldGen.anchor("greenvale")["radius"]) and taken.all(func(o): return Vector2(t - o).length() >= 2.0), "with no gate they wait on open ground at the edge (%s from %s)" % [t, near])
			taken.append(t)
	ok(GameWorldGen.is_nowhere(GameDeadWalk.spot(d, "nowhere_at_all", a, 1, [], w)), "a place the world does not hold has no spot (and none is drawn)")


## The way in at a gate: tiles from `out` tiles off it on its road to `into` tiles inside.
func _way(d: GameDynasty, g: Dictionary, out: int, into: int) -> Array:
	var dir: Vector2i = g["dir"]
	var w := _ground_ok(d)
	var from: Vector2i = g["outer"]
	for r in range(out, 2, -1):   # as far out as open ground reaches
		var t: Vector2i = GameCompanions.free_spot(w, Vector2(g["outer"] + dir * r) + Vector2(0.5, 0.5), Vector2(g["outer"] + dir * r) + Vector2(0.5, 0.5)).floor()
		if w.call(t.x + 0.5, t.y + 0.5) and not GameWalls.inside(str(g["place"]), t):
			var p := GamePath.find(GamePath.world_ground(d), Vector3i(t.x, GamePath.SURFACE, t.y), Vector3i(from.x, GamePath.SURFACE, from.y), "walker", 6000)
			if not bool(p["found"]):
				continue
			var way: Array = (p["path"] as Array).map(func(c: Vector3i) -> Vector2i: return Vector2i(c.x, c.z))
			var q := GamePath.find(GamePath.world_ground(d), Vector3i(from.x, GamePath.SURFACE, from.y), Vector3i(int(g["inner"].x - dir.x * into), GamePath.SURFACE, int(g["inner"].y - dir.y * into)), "walker", 6000)
			for c in (q["path"] as Array).slice(1):
				way.append(Vector2i((c as Vector3i).x, (c as Vector3i).z))
			return way
	return []


## Walks the heir over `way`, one tile a tick; returns the longest single step any of the dead took and what stood where it cannot.
func _walk(sb: GameSandbox, way: Array, rest: int = 0) -> Dictionary:
	var jump := 0.0
	var bad := ""
	var w := _ground_ok(sb.d)
	for i in way.size() + rest:
		sb.creatures.clear()
		var was := {}
		for a in sb.dead_walkers:
			was[int(a["did"])] = _at(a)
		if i < way.size() and way[i] != sb.heir:
			var step: Vector2i = way[i] - sb.heir
			var r := sb.move(step.x, step.y)
			if not r["ok"]:
				bad = "the heir is stopped at %s: %s" % [sb.heir, r["why"]]
		sb.creatures.clear()
		sb.step(1)
		for a in sb.dead_walkers:
			if was.has(int(a["did"])):
				jump = maxf(jump, _at(a).distance_to(was[int(a["did"])]))
			if not w.call(float(a["x"]), float(a["z"])):
				bad = "one of the dead stands in something at %s" % _at(a)
	return {"jump": jump, "bad": bad}


func _waiting_at_spots(sb: GameSandbox, place: String) -> String:
	var taken: Array = []
	var w := _ground_ok(sb.d)
	for a in sb.dead_walkers:
		var t := Vector2i(_at(a).floor())
		var why := _wrong(sb.d, place, t, taken, w)
		if why != "" or str(a["state"]) != "wait" or t != a["spot"]:
			return "%s %s %s" % [t, a["state"], why]
		taken.append(t)
	return ""


## Up the road to Kingshold with three dead, in at the gate, and out again.
func test_refused() -> void:
	var d := _dyn(3, 77)
	var sb := GameSandbox.start(d)
	var g: Dictionary = GameWalls.gates("kingshold")[0]
	var way := _way(d, g, 20, 14)
	ok(way.size() > 25, "(a way in at %s, %d tiles)" % [g["id"], way.size()])
	sb.heir = way[0]
	sb.dead_walkers = []
	sb.step(1)
	ok(sb.dead_walkers.size() == 3 and sb.dead_walkers.all(func(a): return str(a["state"]) == "with" and _at(a).distance_to(sb.heir_point()) < 5.0), "raised dead walk beside the heir on the open road")
	var r := _walk(sb, way.slice(0, 14))
	ok(str(r["bad"]) == "" and sb.dead_walkers.all(func(a): return _at(a).distance_to(sb.heir_point()) < 9.0), "they keep up as companions do (%s)" % r["bad"])
	r = _walk(sb, way.slice(14), 25)
	ok(str(d.world.location) == "kingshold" and GameUndeadWelcome.waiting(d).size() == 3, "in Kingshold they are turned away")
	ok(str(r["bad"]) == "" and float(r["jump"]) <= float(GameCompanions.setting("speed")) + 0.01, "each walks to where it waits, none jumps there (longest step %.2f, %s)" % [r["jump"], r["bad"]])
	ok(_waiting_at_spots(sb, "kingshold") == "", "and stands on open ground outside the walls: %s" % _waiting_at_spots(sb, "kingshold"))
	ok(sb.dead_walkers.all(func(a): return Vector2(a["spot"] - (g["outer"] as Vector2i)).length() <= GameDeadWalk.setting("search")), "by the gate the heir came in by")
	var spots := sb.dead_walkers.map(func(a): return a["spot"])
	_walk(sb, [], 12)
	ok(sb.dead_walkers.map(func(a): return a["spot"]) == spots and sb.dead_walkers.map(func(a): return _at(a)) == spots.map(func(t): return Vector2(t) + Vector2(0.5, 0.5)), "they stand still while the heir is about town")
	ok(GameRaiseDead.battle_units(d).is_empty(), "and fight no fight")
	# the house loaded there again: at their spots at once (the gate nearest the heir)
	var back := GameSandbox.start(d)
	back.creatures.clear()
	back.step(1)
	ok(back.dead_walkers.size() == 3 and _waiting_at_spots(back, "kingshold") == "", "the open world opened again has them waiting at once")
	# out by the same gate
	var out := way.duplicate()
	out.reverse()
	var lines := sb.log.size()
	r = _walk(sb, out, 20)
	ok(float(r["jump"]) <= float(GameCompanions.setting("speed")) + 0.01 and str(r["bad"]) == "", "the heir gone out, they walk back, none jumps (longest step %.2f, %s)" % [r["jump"], r["bad"]])
	ok(sb.dead_walkers.all(func(a): return str(a["state"]) == "with" and _at(a).distance_to(sb.heir_point()) <= 7.0), "and are behind the heir again")
	ok(GameRaiseDead.battle_units(d).size() == 3 and GameUndeadWelcome.waiting(d).is_empty(), "and fight again")
	ok(GameUndeadWelcome.here(d) == "" and GameUndeadWelcome.pay_why(d) != "", "there is no gate to pay out there")
	ok(sb.log.size() >= lines and sb.log.any(func(l): return str(l["text"]).contains("fall in behind")), "the log says so")
	ok(d.undead.all(func(e): return bool(e.get("waiting", false))), "the save still knows they were turned away")
	# and in again: turned away again, though the family's place has not changed
	r = _walk(sb, way, 25)
	ok(_waiting_at_spots(sb, "kingshold") == "" and GameRaiseDead.battle_units(d).is_empty() and float(r["jump"]) <= float(GameCompanions.setting("speed")) + 0.01, "back in town they wait again, with no jump (%.2f)" % r["jump"])
	var bare := _dyn(0, 77)   # the same walk with no dead: whatever arriving draws, the dead draw none
	var sb0 := GameSandbox.start(bare)
	sb0.heir = way[0]
	_walk(sb0, way.slice(0, 14))
	_walk(sb0, way.slice(14), 25)
	_walk(sb0, out, 20)
	_walk(sb0, way, 25)
	ok(bare.rng.state == d.rng.state and d.rng.seed == bare.rng.seed, "no die was drawn for them in all of it")
	d.undead.remove_at(0)
	_walk(sb, [], 2)
	ok(sb.dead_walkers.size() == 2 and sb.dead_walkers[0]["spot"] == spots[1], "one that crumbles is gone and the others stay where they are")


func test_toll() -> void:
	var d := _dyn(2, 77)
	var sb := GameSandbox.start(d)
	var g: Dictionary = GameWalls.gates("ironford")[0]
	var way := _way(d, g, 14, 8)
	sb.heir = way[0]
	sb.dead_walkers = []
	_walk(sb, way, 20)
	ok(_waiting_at_spots(sb, "ironford") == "" and sb.dead_walkers.size() == 2, "at Ironford they wait until the toll is paid: %s" % _waiting_at_spots(sb, "ironford"))
	ok(GameUndeadWelcome.pay(d) != "", "(paid)")
	var r := _walk(sb, [], 40)
	ok(sb.dead_walkers.all(func(a): return str(a["state"]) == "with" and _at(a).distance_to(sb.heir_point()) <= 7.0 and GameWalls.inside("ironford", Vector2i(_at(a).floor()))), "paid for, they come in by the gate to the heir: %s" % str(sb.dead_walkers.map(func(a): return [_at(a), a["state"]])))
	ok(float(r["jump"]) <= float(GameCompanions.setting("speed")) + 0.01 and str(r["bad"]) == "", "on foot (longest step %.2f, %s)" % [r["jump"], r["bad"]])
	var out := way.duplicate()
	out.reverse()
	_walk(sb, out, 5)
	_walk(sb, way, 10)
	ok(sb.dead_walkers.all(func(a): return str(a["state"]) == "with") and GameUndeadWelcome.waiting(d).is_empty(), "a paid toll holds when the heir walks out and in again")
	ok(GameUndeadWelcome.leave_outside(d) != "", "(sent out)")
	_walk(sb, [], 50)
	ok(_waiting_at_spots(sb, "ironford") == "", "sent out, they go and wait outside: %s" % _waiting_at_spots(sb, "ironford"))


## Set down in the middle of a town at once (a coach, the airship): those with the heir are put outside at once or walk there.
func test_jump() -> void:
	var d := _dyn(3, 77)
	var sb := GameSandbox.start(d)
	sb.creatures.clear()
	sb.step(1)
	var a := GameTravel.anchor_tile("kingshold")
	sb.heir = Vector2i(GameCompanions.free_spot(_ground_ok(d), Vector2(a) + Vector2(0.5, 0.5), Vector2(a) + Vector2(0.5, 0.5)).floor())
	sb._arrive()
	_walk(sb, [], 2)
	ok(_waiting_at_spots(sb, "kingshold") == "" and sb.dead_walkers.size() == 3, "landed in the middle of Kingshold, the dead are outside: %s" % _waiting_at_spots(sb, "kingshold"))


## Up and down over the town's edge: the dead do not flicker between the two, and the log is not filled.
func test_edge() -> void:
	var d := _dyn(2, 77)
	var sb := GameSandbox.start(d)
	var g: Dictionary = GameWalls.gates("kingshold")[0]
	var way := _way(d, g, 12, 4)
	var edge := 0
	for i in way.size():
		if edge == 0 and str(GameSpaces.space(GameSpaces.at_tile(way[i].x, way[i].y)).get("place", "")) == "kingshold":
			edge = i
	ok(edge > 0 and Vector2(way[edge] - (g["centre"] as Vector2i)).length() < 7.0, "(the town's ground begins %.1f tiles from the gate)" % Vector2(way[edge] - (g["centre"] as Vector2i)).length())
	sb.heir = way[0]
	sb.dead_walkers = []
	_walk(sb, way.slice(0, edge + 1), 2)
	var lines := sb.log.size()
	for k in 6:
		_walk(sb, [way[edge - 1]], 1)
		ok(sb.dead_walkers.all(func(a): return str(a["state"]) == "wait"), "a step off the edge does not call them back (%d)" % k)
		_walk(sb, [way[edge]], 1)
	ok(sb.log.size() == lines, "and nothing is said of it (%d lines more)" % (sb.log.size() - lines))


## Nothing saved, nothing moved for a house without dead, and the text game never sees the flag.
func test_untouched() -> void:
	var d := _dyn(2, 77)
	var before := GameReplay.fingerprint(d)
	var sb := GameSandbox.start(d)
	sb.creatures.clear()
	sb.step(3)
	ok(sb.dead_walkers.size() == 2 and GameReplay.fingerprint(d) == before, "walking with the dead changes nothing of the house")
	d.undead_along = true
	ok(GameReplay.fingerprint(d) == before and not JSON.stringify(d.to_save()).contains("undead_along"), "nor is the flag saved")
	var plain := _dyn(0, 77)
	var s2 := GameSandbox.start(plain)
	s2.creatures.clear()
	s2.step(3)
	ok(s2.dead_walkers.is_empty() and not plain.undead_along, "a house with no dead has none walking")
	var t := _dyn(2, 77)
	var msgs: Array = []
	t.undead_along = true
	t.world.location = "kingshold"
	GameUndeadWelcome.on_arrive(t, "kingshold", msgs)
	ok(not t.undead_along and GameUndeadWelcome.waiting(t).size() == 2 and msgs.size() == 1, "arriving anywhere clears the flag")


func _wolf(d: GameDynasty, name: String) -> void:
	d.house[GameHouse.RANCH] = 3
	var e := GameRoster.add(d, "wolf", name)
	e["age"] = GameRanch.egg_years(e) + float(GameRanch.size_of("wolf")["young"]) + 0.5
	e["stage"] = GameRanch.stage_at(e, float(e["age"]))
	GameCreatureAllies.set_follow(d, int(e["id"]), true)


## "" when no two followers, nor one and the heir, are on one tile.
func _shared(sb: GameSandbox) -> String:
	var used := {sb.heir: "the heir"}
	for a in sb.followers():
		var t := Vector2i(_at(a).floor())
		if used.has(t):
			return "%s and %s at %s" % [a["species"], used[t], t]
		used[t] = str(a["species"])
	return ""


## Kept creatures and raised dead behind one heir: never at rest on one tile.
func test_together() -> void:
	var d := _dyn(4, 77)
	_wolf(d, "Ash")
	_wolf(d, "Birch")
	var sb := GameSandbox.start(d)
	var way := _way(d, GameWalls.gates("ironford")[0], 20, 2)
	sb.heir = way[0]
	sb.dead_walkers = []
	var shared := ""
	for k in range(0, 15, 3):
		_walk(sb, way.slice(k, k + 3), 20)
		if shared == "" and _shared(sb) != "":
			shared = "at step %d: %s" % [k, _shared(sb)]
	ok(sb.kept_walkers.size() == 2 and sb.dead_walkers.size() == 4 and shared == "", "two kept creatures and four dead rest each on a tile of its own (%s)" % shared)


func _enter(sb: GameSandbox, id: String) -> void:
	var door: Dictionary = GameSpaces.space(id)["door"]
	sb.heir = Vector2i(int(door["x"]), int(door["z"]))
	sb._arrive()
	sb.creatures.clear()
	sb.step(3)
	sb.use()
	sb.denizens.clear()


func _on_floor(sb: GameSandbox) -> bool:
	return sb.dead_inside.all(func(a): return sb.floor_ok(float(a["x"]), float(a["z"])) and _at(a).distance_to(sb.heir_point()) < 7.0)


## Into a dungeon with the heir; in a town's buildings only those let in and not too big; the rest stand where they stood until the heir comes out.
func test_indoors() -> void:
	var d := _dyn(3, 77)
	_wolf(d, "Ash")
	var sb := GameSandbox.start(d)
	_enter(sb, GameSpaces.of_place("goblin_warrens"))
	ok(GameDungeons.is_dungeon(sb.space) and sb.dead_inside.size() == 3 and sb.kept_walkers.size() == 1 and _on_floor(sb), "the dead come into a dungeon, on its floor by the heir")
	sb.step(10)
	ok(_shared(sb) == "" and _on_floor(sb) and sb.followers().size() == 4, "each on a tile of its own (%s)" % _shared(sb))
	sb.heir = GameInterior.entry()
	sb.leave()
	ok(sb.space == "world" and sb.dead_inside.is_empty() and sb.dead_walkers.size() == 3 and sb.dead_walkers.all(func(a): return _at(a).distance_to(sb.heir_point()) < 7.0 and _ground_ok(d).call(float(a["x"]), float(a["z"]))), "and are by the heir on open ground outside at once")
	sb.creatures.clear()
	sb.step(10)
	ok(_shared(sb) == "", "each on a tile of its own there too (%s)" % _shared(sb))
	# a toll town, unpaid: nobody comes in, they wait where they stood
	_enter(sb, "world/ironford/forge" if GameSpaces.has("world/ironford/forge") else _building("ironford"))
	var stood := JSON.stringify(sb.dead_walkers)
	ok(sb.in_building() and sb.dead_inside.is_empty() and sb.dead_walkers.size() == 3 and sb.followers().size() == 1, "in Ironford's building with the toll unpaid none of the dead is inside, only the wolf")
	sb.step(5)
	ok(GameUndeadWelcome.pay(d) != "" and JSON.stringify(sb.dead_walkers) == stood, "(paid from inside) they have not moved")
	sb.step(2)
	ok(sb.dead_inside.is_empty(), "nor appeared in the room")
	sb.heir = GameInterior.entry()
	sb.leave()
	sb.creatures.clear()
	_walk(sb, [], 80)
	ok(sb.dead_walkers.all(func(a): return str(a["state"]) == "with"), "outside, they come to the heir")
	# paid: the skeleton and the wolf fit, the ogre stands by the door
	sb.use()
	var in_kinds := sb.dead_inside.map(func(a): return str(a["species"]))
	ok(sb.in_building() and "ogre" not in in_kinds and "wolf" in in_kinds and _on_floor(sb), "let in, those that fit come into the building: %s" % str(in_kinds))
	var ogre := _at(sb.dead_walkers[2])
	sb.step(5)
	ok(_shared(sb) == "", "each on its own tile (%s)" % _shared(sb))
	sb.heir = GameInterior.entry()
	sb.leave()
	ok(sb.dead_walkers.size() == 3 and sb.dead_walkers.any(func(a): return str(a["species"]) == "ogre" and _at(a).distance_to(ogre) < 2.5), "and the big one is by the door where it stood")


func _harbour(d: GameDynasty) -> GameSandbox:
	d.boat = {"kind": "cutter", "name": "Petrel", "aboard": false}
	var sb := GameSandbox.start(d)
	GameTravel.set_down(sb, GameBoat.harbour(d, "brinehaven", GameTravel.anchor_tile("brinehaven"))["shore"], "test")
	sb.creatures.clear()
	sb.step(1)
	sb.creatures.clear()
	return sb


## Sails up to `n` tiles, away from `from` when one is given; the tiles sailed. `each` is called after every tile and tick.
func _sail(sb: GameSandbox, n: int, each: Callable) -> int:
	var seen := {sb.heir: true}
	var moved := 0
	for i in n:
		for dir in GamePath.DIRS8:
			var t: Vector2i = sb.heir + dir
			if not seen.has(t) and GameBoat.sail_ok(sb.d, t.x, t.y) and bool(sb.move(dir.x, dir.y)["ok"]):
				seen[t] = true
				moved += 1
				each.call()
				break
		sb.creatures.clear()
		sb.step(1)
		each.call()
	return moved


func _dry(sb: GameSandbox, list: Array) -> bool:
	var walk := GameCompanions.walker_ok(GamePath.world_ground(sb.d))
	return list.all(func(a): return not a.has("aboard") and bool(walk.call(float(a["x"]), float(a["z"]))))


## The dead with the heir ride in the boat, and step ashore on dry ground; so after a voyage and a ferry; those who wait outside a town stay there.
func test_aboard() -> void:
	var d := _dyn(3, 77)
	_wolf(d, "Ash")
	var sb := _harbour(d)
	var with := func(a) -> bool: return _at(a).distance_to(sb.heir_point()) < 7.0
	ok(sb.dead_walkers.size() == 3 and _dry(sb, sb.dead_walkers), "(three dead at the harbour, ashore)")
	ok(bool(sb.board_boat()["ok"]) and sb.dead_walkers.all(func(a): return a.has("aboard")), "they board with the heir")
	var used := {}
	for a in sb.followers():
		if int(a["aboard"]) >= 0:
			ok(not used.has(a["aboard"]), "a seat holds one")
			used[a["aboard"]] = true
	ok(sb.dead_walkers.any(func(a): return str(a["species"]) == "ogre" and int(a["aboard"]) == -1), "the ogre lies below")
	ok(sb.dead_walkers.any(func(a): return str(a["species"]) == "skeleton" and int(a["aboard"]) >= 0), "and the skeleton has a seat")
	var bad := [""]
	var moved := _sail(sb, 10, func() -> void:
		for a in sb.dead_walkers:
			if not a.has("aboard") or absf(float(a["x"]) - sb.heir_point().x) > 1.5 or absf(float(a["z"]) - sb.heir_point().y) > 0.01:
				bad[0] = "%s at %s, the heir at %s" % [a["species"], _at(a), sb.heir_point()])
	ok(moved >= 5 and sb.dead_walkers.size() == 3 and bad[0] == "", "they are in the boat after every tile of %d (%s)" % [moved, bad[0]])
	sb.remember()
	var d2 := GameDynasty.from_dict(JSON.parse_string(JSON.stringify(d.to_dict())))
	var loaded := GameSandbox.start(d2)
	loaded.creatures.clear()
	loaded.step(1)
	ok(GameBoat.aboard(d2) and loaded.dead_walkers.size() == 3 and loaded.dead_walkers.all(func(a): return a.has("aboard")), "saved at sea, they are aboard when it loads")
	d2.undead_along = false
	sb.heir = GameBoat.harbour(d, "brinehaven", GameTravel.anchor_tile("brinehaven"))["water"]
	GameBoat.muster(sb)
	ok(bool(sb.disembark_boat()["ok"]) and _dry(sb, sb.dead_walkers) and sb.dead_walkers.all(with), "they step ashore by the heir on ground a walker can stand on")
	for i in 5:
		sb.creatures.clear()
		sb.step(1)
		ok(sb.dead_walkers.size() == 3 and _dry(sb, sb.followers()) and sb.dead_walkers.all(with), "and stay on it")
	ok(_shared(sb) == "", "each on a tile of its own (%s)" % _shared(sb))
	for way in ["voyage", "ferry"]:
		if way == "voyage":
			ok(bool(sb.board_boat()["ok"]) and bool(sb.sail_far(GameBoat.far_voyages(sb)["rows"][0])["ok"]), "they sail a voyage")
		else:
			d.heir.gold = 1000000
			sb = _harbour(d)
			d.boat = {}
			ok(bool(sb.take_ferry(GameBoat.ferries(sb)[0])["ok"]), "they take a ferry")
		d.battle = null
		ok(_dry(sb, sb.dead_walkers), "%s: nobody is left in the boat or on water" % way)
		for i in 6:
			sb.creatures.clear()
			sb.step(1)
			d.battle = null
		ok(sb.dead_walkers.size() == 3 and _dry(sb, sb.dead_walkers) and sb.dead_walkers.all(func(a): return str(a["state"]) == "wait" or with.call(a)), "%s: they are ashore with the heir" % way)
	# turned away at a town: they stay where they wait while the heir sails off, and come once the heir is ashore
	d = _dyn(3, 77)
	sb = _harbour(d)
	var harbour := sb.heir
	sb.heir = GameWalls.gates("ironford")[0]["inner"]
	sb._arrive()
	sb.creatures.clear()
	_walk(sb, [], 80)
	var stood := sb.dead_walkers.map(_at)
	ok(sb.dead_walkers.all(func(a): return str(a["state"]) == "wait") and GameUndeadWelcome.waiting(d).size() == 3, "(three wait outside Ironford)")
	sb.heir = harbour
	ok(bool(sb.board_boat()["ok"]) and not sb.dead_walkers.any(func(a): return a.has("aboard")), "those who wait outside the town do not board")
	_sail(sb, 8, func() -> void: pass)
	ok(sb.dead_walkers.map(_at) == stood and GameUndeadWelcome.waiting(d).size() == 3, "nor come over the water: they stand where they stood")
	sb.heir = GameBoat.harbour(d, "brinehaven", GameTravel.anchor_tile("brinehaven"))["water"]
	ok(bool(sb.disembark_boat()["ok"]), "(ashore)")
	sb.creatures.clear()
	_walk(sb, [], 10)
	ok(sb.dead_walkers.size() == 3 and _dry(sb, sb.dead_walkers) and sb.dead_walkers.all(func(a): return _at(a).distance_to(sb.heir_point()) < 7.0), "with the heir ashore away from the town they are with them again")


func _building(place: String) -> String:
	for id in GameSpaces.ids():
		if str(GameSpaces.space(id).get("place", "")) == place and str(GameSpaces.space(id)["kind"]) == "interior" and not (GameSpaces.space(id)["door"] as Dictionary).is_empty():
			return id
	return ""


func test_screens() -> void:
	root.size = Vector2i(1280, 720)
	for mode in ["top", "25d"]:
		GraphicsSettings.set_world_view(mode)
		var app: Node = GameApp.new()
		root.add_child(app)
		await _frames(3)
		app.closed_badly = false
		app.new_game("Mor", "necromancer", "faetouched", 77)
		await _frames(2)
		var d: GameDynasty = app.dynasty
		_raise(d, 3)
		d.world.visit("kingshold")
		d.world.location = "kingshold"
		var g: Dictionary = GameWalls.gates("kingshold")[0]
		d.sandbox_at = {"x": g["inner"].x, "z": g["inner"].y, "gen": d.gen, "place": "kingshold"}
		GameUndeadWelcome.on_arrive(d, "kingshold", [])
		app.show_sandbox()
		await _frames(3)
		var map: Control = app.current
		var sb: GameSandbox = map.sb
		sb.creatures.clear()
		sb.step(1)
		ok(sb.dead_walkers.size() == 3 and _waiting_at_spots(sb, "kingshold") == "", "(three wait outside, %s: %s)" % [mode, _waiting_at_spots(sb, "kingshold")])
		map._process(0.016)
		map.overlay.queue_redraw()
		await _frames(3)
		for e in d.undead:
			var key := "u%d" % int(e["id"])
			if mode == "25d":
				ok(map.in_3d() and map.view3d.sprites.has(key), "%s is a figure in the 2.5D view" % e["name"])
			else:
				ok(not map.in_3d() and map.glide._st.has(key), "%s is drawn from above" % e["name"])
			ok(SpriteArt.undead(str(e["species"])) != null and SpriteArt.undead(str(e["species"])) != SpriteArt.creature(str(e["species"])) and not SpriteArt.undead_frames(str(e["species"])).is_empty(), "with its own pale art and frames (%s)" % e["species"])
		# in a dungeon: drawn on its floor, where they stand there
		_enter(sb, GameSpaces.of_place("goblin_warrens"))
		map._process(0.016)
		map.overlay.queue_redraw()
		await _frames(3)
		ok(GameDungeons.is_dungeon(sb.space) and sb.dead_inside.size() == 3, "(in a dungeon, %s)" % mode)
		for a in sb.dead_inside:
			var key := "u%d" % int(a["did"])
			ok(map.glide._st.has(key) and (map.glide._st[key]["target"] as Vector2).distance_to(_at(a)) < 1.5 and (mode == "top" or map.view3d.sprites.has(key)), "%s is drawn where it stands in the dungeon (%s)" % [a["species"], mode])
		app.queue_free()
		await _frames(2)
