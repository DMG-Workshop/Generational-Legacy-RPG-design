## Kept creatures that follow walk behind the heir off the open world too (GameCreatureAllies.step_floor, GameSandbox.walkers_in/out):
## in dungeons, caves, mines, realms and town buildings. They come in with the heir, keep to the floor, go through one-tile corridors and
## doors, come along to another depth of a mine, never rest on a door, a ladder or the way out, and walk behind the heir again outside;
## one too big for a building (allies.json `too_big_indoors`) waits by its door. The dungeon's fights have them. Nothing is saved, no
## die is drawn, and both views draw them.
## Run: godot --headless --path . -s res://tests/test_game_creature_indoors.gd
extends SceneTree

const GameApp := preload("res://ui/play/game_app.gd")
const UiSettings := preload("res://ui/play/ui_settings.gd")
const GraphicsSettings := preload("res://ui/play/graphics_settings.gd")

const WAYS := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]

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
	GameDynasty.save_path = "user://test_creature_indoors.json"
	UiSettings.path = "user://test_creature_indoors.cfg"
	test_data()
	test_dungeon_in_and_out()
	test_dungeon_walk()
	test_dungeon_fights()
	test_corridor()
	test_mine()
	test_cave()
	test_building()
	test_realm()
	test_runtime_only()
	await test_screens()
	GraphicsSettings.set_world_view("top")
	print("creature indoors tests: %d checks, %d failures" % [checks, fails])
	quit(1 if fails > 0 else 0)


func _house(seed_value: int = 7) -> GameDynasty:
	var d := GameDynasty.new_game(seed_value, "Tess", "warrior", "faetouched", "human")
	d.pending_event = {}
	d.heir.gold += 5000
	d.house[GameHouse.RANCH] = 3
	return d


func _kept(d: GameDynasty, species: String, name: String, follow: bool = true) -> Dictionary:
	var e := GameRoster.add(d, species, name)
	e["age"] = GameRanch.egg_years(e) + float(GameRanch.size_of(species)["young"]) + 0.5
	e["stage"] = GameRanch.stage_at(e, float(e["age"]))
	if follow:
		GameCreatureAllies.set_follow(d, int(e["id"]), true)
	return e


func _pair(seed_value: int = 7) -> GameDynasty:
	var d := _house(seed_value)
	_kept(d, "wolf", "Ash")
	_kept(d, "ogre", "Brakk")
	return d


func _hire(d: GameDynasty, ids: Array) -> void:
	for id in ids:
		d.party.members.append({"id": id, "name": GameParty.def(id)["name"], "hp": 9999, "mp": 0, "level": 40, "gen": 1,
			"due": 0.0, "battles": 0, "hired_gen": 1, "diseases": []})
		d.party.history[id] = {"name": GameParty.def(id)["name"], "status": "serving", "gen": 1, "first_gen": 1, "battles": 0,
			"fallen": [], "line": 0, "past": [], "born": d.world.year - 30.0, "rolled": d.world.year}


func _go_in(d: GameDynasty, space: String) -> GameSandbox:
	var sb := GameSandbox.start(d)
	sb.creatures.clear()
	var door: Dictionary = GameSpaces.space(space)["door"]
	sb.heir = Vector2i(int(door["x"]), int(door["z"]))
	sb.step(1)
	sb.use()
	sb.denizens.clear()
	return sb


func _tile(a: Dictionary) -> Vector2i:
	return Vector2i(floori(float(a["x"])), floori(float(a["z"])))


func _names(sb: GameSandbox, list: Array) -> Array:
	return list.map(func(a): return str(GameRanch.find(sb.d, int(a["cid"])).get("name", "")))


func _on_floor(sb: GameSandbox) -> bool:
	return sb.kept_walkers.all(func(a): return sb.floor_ok(float(a["x"]), float(a["z"])))


## What is wrong with where the walkers rest: "" when each has a floor tile of its own, off the heir's and the companions', near the heir and
## on nothing the heir uses.
func _rest_problem(sb: GameSandbox, near: float) -> String:
	var used := {sb.heir: "the heir"}
	if sb.space != "world" and (GameDungeons.is_dungeon(sb.space) or sb.realm_here() != ""):
		for a in sb.companions:
			used[_tile(a)] = str(a["id"])
	for a in sb.kept_walkers:
		var t := _tile(a)
		var kind := str(sb.interior.get(GameInterior.key(t.x, t.y), ""))
		if not sb.floor_ok(float(a["x"]), float(a["z"])):
			return "%s stands in %s at %s" % [a["species"], kind, t]
		if used.has(t):
			return "%s stands on %s's tile %s" % [a["species"], used[t], t]
		if kind in GameSandbox.KEEP_CLEAR:
			return "%s stands on a %s at %s" % [a["species"], kind, t]
		if Vector2(float(a["x"]), float(a["z"])).distance_to(sb.heir_point()) > near:
			return "%s is %.1f tiles off" % [a["species"], Vector2(float(a["x"]), float(a["z"])).distance_to(sb.heir_point())]
		used[t] = str(a["species"])
	return ""


## Walks the heir over the floor to `to` (four ways, the shortest), a tick a step; {bad (off the floor), jump (the longest step of a
## walker in a tick), far (the furthest one fell behind), steps}.
func _walk(sb: GameSandbox, to: Vector2i, out: Dictionary) -> bool:
	var came := {sb.heir: sb.heir}
	var queue: Array = [sb.heir]
	while not queue.is_empty() and not came.has(to):
		var t: Vector2i = queue.pop_front()
		for w in WAYS:
			var n: Vector2i = t + w
			if not came.has(n) and sb.floor_ok(float(n.x) + 0.5, float(n.y) + 0.5):
				came[n] = t
				queue.append(n)
	if not came.has(to):
		return false
	var way: Array = [to]
	while came[way[0]] != way[0]:
		way.push_front(came[way[0]])
	for t in way.slice(1):
		if not sb.move(t.x - sb.heir.x, t.y - sb.heir.y)["ok"]:
			return false
		_tick(sb, out)
	return true


func _tick(sb: GameSandbox, out: Dictionary) -> void:
	var was := {}
	for a in sb.kept_walkers:
		was[int(a["cid"])] = Vector2(float(a["x"]), float(a["z"]))
	sb.step(1)
	out["steps"] = int(out.get("steps", 0)) + 1
	for a in sb.kept_walkers:
		var p := Vector2(float(a["x"]), float(a["z"]))
		if not sb.floor_ok(p.x, p.y) and not out.has("bad"):
			out["bad"] = "%s at %s in %s" % [a["species"], p, sb.space]
		if was.has(int(a["cid"])):
			out["jump"] = maxf(float(out.get("jump", 0.0)), p.distance_to(was[int(a["cid"])]))
		out["far"] = maxf(float(out.get("far", 0.0)), p.distance_to(sb.heir_point()))


func test_data() -> void:
	ok(GameCreatureAllies.validate().is_empty(), "allies.json is sound: %s" % str(GameCreatureAllies.validate()))
	ok(not GameCreatureAllies.too_big("wolf") and not GameCreatureAllies.too_big("slime"), "a wolf and a slime fit in a house")
	ok(GameCreatureAllies.too_big("ogre") and GameCreatureAllies.too_big("drake") and GameCreatureAllies.too_big("elder_dragon"), "an ogre, a drake and a dragon do not")
	var s: Dictionary = GameCreatureAllies.data()["settings"]
	var was: Variant = s["too_big_indoors"]
	s["too_big_indoors"] = ["large", "barn"]
	ok(GameCreatureAllies.validate().any(func(l): return str(l).contains("barn")), "a size ranch.json does not have is told")
	s["too_big_indoors"] = "large"
	ok(not GameCreatureAllies.validate().is_empty(), "and one that is no list")
	s.erase("too_big_indoors")
	ok(not GameCreatureAllies.validate().is_empty(), "and one missing")
	s["too_big_indoors"] = was
	ok(GameCreatureAllies.validate().is_empty(), "(put back)")


func test_dungeon_in_and_out() -> void:
	var d := _pair()
	_hire(d, ["bren_cask", "maddy_thorn"])
	var sb := _go_in(d, "world/goblin_warrens")
	ok(sb.space == "world/goblin_warrens", "(in the dungeon)")
	ok(_names(sb, sb.kept_walkers) == ["Ash", "Brakk"], "both come in with the heir, the ogre too: %s" % str(_names(sb, sb.kept_walkers)))
	ok(sb.kept_waiting.is_empty(), "nobody waits outside a dungeon")
	ok(_rest_problem(sb, 6.0) == "", "each on a floor tile of its own beside the heir (%s)" % _rest_problem(sb, 6.0))
	sb.step(5)
	ok(_rest_problem(sb, 6.0) == "", "and there still a moment later (%s)" % _rest_problem(sb, 6.0))
	# hurt while inside: it stops walking, and one sent along joins
	d.roster[0]["rest_until"] = float(d.world.year) + 2.0
	sb.step(1)
	ok(_names(sb, sb.kept_walkers) == ["Brakk"], "one hurt in a fight stops walking there too")
	d.roster[0].erase("rest_until")
	sb.step(1)
	ok(sb.kept_walkers.size() == 2 and _on_floor(sb), "and is back once rested")
	sb.use()
	ok(sb.space == "world" and sb.kept_walkers.size() == 2, "out again, both with the heir")
	var walk := GameCompanions.walker_ok(GamePath.world_ground(d))
	ok(sb.kept_walkers.all(func(a): return walk.call(float(a["x"]), float(a["z"])) and Vector2(float(a["x"]), float(a["z"])).distance_to(sb.heir_point()) < 6.0), "beside the door, on open ground")
	sb.step(3)
	ok(sb.kept_walkers.size() == 2, "and walk behind the heir there")
	# with nobody sent along nothing walks
	var none := _go_in(_house(), "world/goblin_warrens")
	none.step(3)
	ok(none.kept_walkers.is_empty() and none.kept_waiting.is_empty(), "with nobody sent along nobody walks")


## Every dungeon, room by room through its corridors and doors.
func test_dungeon_walk() -> void:
	for place in GameDungeons.dungeon_ids():
		for seed_value in [7, 21]:
			var d := _pair(seed_value)
			_hire(d, ["bren_cask", "maddy_thorn"])
			var sb := _go_in(d, GameSpaces.of_place(place))
			var id := sb.space
			for lk in GameDungeons.layout(id)["locks"]:   # every door open and every trap known
				sb.interior[GameInterior.key(int(lk["x"]), int(lk["z"]))] = "door"
			for t in GameDungeons.layout(id)["traps"]:
				GameDungeons.mark(d, "t", GameDungeons.place_of(id), str(t["id"]))
			var out := {}
			var rests := ""
			var lost := ""
			var rooms := 0
			for r in GameSpaces.rooms(id):
				var rect: Array = r["rect"]
				var goal := Vector2i(-9999, 0)
				for dz in int(rect[3]):
					for dx in int(rect[2]):
						var c := Vector2i(int(rect[0]) + dx, int(rect[1]) + dz)
						if goal.x == -9999 and sb.floor_ok(float(c.x) + 0.5, float(c.y) + 0.5) and _walk(sb, c, out):
							goal = c
				if goal.x == -9999:
					continue
				rooms += 1
				for i in 25:
					_tick(sb, out)
				if rests == "":
					rests = _rest_problem(sb, float(GameCompanions.setting("follow_max")) + 0.5)
				for a in sb.companions:
					var off := Vector2(float(a["x"]), float(a["z"])).distance_to(sb.heir_point())
					if lost == "" and (off > float(GameCompanions.setting("follow_max")) + 0.5 or not sb.floor_ok(float(a["x"]), float(a["z"]))):
						lost = "%s %.1f tiles off in %s" % [a["id"], off, r["id"]]
			var what := "%s of seed %d" % [place, seed_value]
			ok(rooms >= 4 and int(out["steps"]) > 60, "(%s: %d rooms, %d ticks)" % [what, rooms, int(out["steps"])])
			ok(not out.has("bad"), "%s: always on the floor (%s)" % [what, out.get("bad", "")])
			ok(rests == "", "%s: at rest near the heir, out of the way (%s)" % [what, rests])
			ok(lost == "", "%s: the companions find their way round the walls too (%s)" % [what, lost])
			ok(float(out["jump"]) <= float(GameCompanions.setting("speed")) * 2.0 + 0.01, "%s: they walk the whole way, never set down by the heir (%.2f tiles in a tick at most)" % [what, float(out["jump"])])
			ok(float(out["far"]) <= 14.0, "%s: and are never left far behind (%.1f tiles)" % [what, float(out["far"])])


func test_dungeon_fights() -> void:
	var d := _pair()
	var sb := _go_in(d, "world/goblin_warrens")
	var at := sb.heir_point()
	var foe := GameBehaviour.new_agent(900, "goblin", at.x, at.y)
	foe["key"] = "x#1"
	foe["room"] = GameInterior.room_at(sb.space, sb.heir.x, sb.heir.y)
	foe["boss"] = false
	foe["mode"] = "chase"
	sb.denizens = [foe]
	ok(sb._dungeon_contact() and d.battle != null, "(a goblin of the dungeon is on the heir)")
	ok(d.battle.allies.filter(func(u): return GameCreatureAllies.is_creature(u)).size() == 2, "both creatures are in the dungeon's fight")
	var before := JSON.stringify(sb.kept_walkers)
	sb.step(3)
	ok(JSON.stringify(sb.kept_walkers) == before, "and nobody walks while it goes on")
	# lost: the heir is back at the way in, and they beside them
	d.battle = null
	d.last_result = "defeat"
	sb.heir = Vector2i(sb.heir.x, sb.heir.y)
	sb._after_dungeon_fight()
	ok(sb.heir == GameInterior.entry() and sb.kept_walkers.size() == 2 and _rest_problem(sb, 6.0) == "", "after a lost fight they are at the way in with the heir (%s)" % _rest_problem(sb, 6.0))
	var e := _pair()
	ok(e.start_legend_at("grimfang", true) != null and e.battle.allies.filter(func(u): return GameCreatureAllies.is_creature(u)).size() == 2, "and in a lair's fight with its boss")


## A floor made by hand: a room, a door, a corridor one tile wide with two bends, a door, a room.
func test_corridor() -> void:
	var d := _pair()
	var sb := _go_in(d, "world/goblin_warrens")
	var plan := [
		"#############",
		"#...#########",
		"#...D.......#",
		"#...#######.#",
		"#####.......#",
		"#####.#######",
		"#####D#######",
		"###.....#####",
		"###.....#####",
		"#############"]
	sb.interior = {}
	for z in plan.size():
		for x in str(plan[z]).length():
			sb.interior[GameInterior.key(x, z)] = {"#": "wall", ".": "floor", "D": "door"}[str(plan[z])[x]]
	sb.heir = Vector2i(2, 2)
	sb.walkers_in()
	ok(sb.kept_walkers.size() == 2 and _rest_problem(sb, 4.0) == "", "(both in the first room: %s)" % _rest_problem(sb, 4.0))
	var out := {}
	ok(_walk(sb, Vector2i(6, 8), out), "(the heir goes through to the far room)")
	for i in 20:
		_tick(sb, out)
	ok(not out.has("bad"), "they keep to the corridor's floor (%s)" % out.get("bad", ""))
	ok(_rest_problem(sb, 6.5) == "", "and come out of it after the heir (%s)" % _rest_problem(sb, 6.5))
	ok(float(out["jump"]) <= float(GameCompanions.setting("speed")) * 2.0 + 0.01, "on their own feet (%.2f tiles in a tick at most)" % float(out["jump"]))
	# into the corridor and stopping on every tile of it, both ways: never on a door, never on the heir's tile
	var stuck := ""
	for goal in [Vector2i(5, 6), Vector2i(5, 5), Vector2i(5, 4), Vector2i(8, 4), Vector2i(11, 4), Vector2i(11, 2), Vector2i(8, 2), Vector2i(5, 2), Vector2i(4, 2), Vector2i(2, 2)]:
		_walk(sb, goal, out)
		for i in 25:
			_tick(sb, out)
		if stuck == "" and _rest_problem(sb, 7.0) != "":
			stuck = "heir at %s: %s" % [goal, _rest_problem(sb, 7.0)]
	ok(stuck == "", "the heir stops anywhere in it and turns back: they make room, off the doors (%s)" % stuck)
	ok(not out.has("bad"), "and never into rock (%s)" % out.get("bad", ""))
	# the heir turns about in the corridor and walks into them: they let the heir by, not pushed along before them
	_walk(sb, Vector2i(2, 2), out)
	_walk(sb, Vector2i(9, 2), out)
	for i in 10:
		_tick(sb, out)
	_walk(sb, Vector2i(5, 2), out)
	for i in 10:
		_tick(sb, out)
	ok(sb.kept_walkers.any(func(a): return _tile(a).x > 5 or _tile(a).y > 2), "one the heir walks back past is behind them again: %s" % str(sb.kept_walkers.map(func(a): return _tile(a))))


func _hill(d: GameDynasty) -> Vector2i:
	var a := GameSpaces.map_tile(GameSpaces.of_place(str(d.world.location)))
	for r in range(40, 600, 3):
		for k in 96:
			var ang := TAU * float(k) / 96.0
			var p := a + Vector2i(int(cos(ang) * r), int(sin(ang) * r))
			if GameWorldGen.in_world(p.x, p.y) and str(GameWorldGen.tile(d, p.x, p.y)["biome"]) in ["hills", "mountains"] and GameDelve.why_not_open(d, p.x, p.y) == "":
				return p
	return Vector2i(-1, -1)


func test_mine() -> void:
	var d := _pair(5)
	GameCraft.add_material(d, "oak", 40)
	var sb := GameSandbox.start(d)
	sb.creatures.clear()
	var hill := _hill(d)
	GameDelve.open_mine(d, hill.x, hill.y)
	sb.heir = hill
	sb.step(1)
	sb.use()
	ok(GameDelve.in_mine(sb), "(down the mine)")
	ok(sb.kept_walkers.is_empty(), "a shaft one tile wide has no room beside the heir: they are not down yet")
	sb.step(2)
	var out := {}
	for i in 5:
		ok(GameMine.is_dug(d, GameDelve.site(), sb.heir.x + 1, 0, sb.heir.y) or sb.mine_action(1, 0)["ok"], "(cut east %d)" % i)
		sb.denizens.clear()
		sb.move(1, 0)
		_tick(sb, out)
	for i in 15:
		_tick(sb, out)
	ok(sb.kept_walkers.size() == 2 and _rest_problem(sb, 6.5) == "", "with a tunnel cut they come in behind the heir, off the way out (%s)" % _rest_problem(sb, 6.5))
	# down a ladder: a floor below with a tunnel of its own
	GameMine.mark_open(d, GameDelve.site(), sb.heir.x, 1, sb.heir.y)
	for i in 4:
		GameMine.mark_open(d, GameDelve.site(), sb.heir.x, 1, sb.heir.y + 1 + i)
	var top := sb.kept_walkers.map(func(a): return _tile(a))
	ok(sb.climb(1)["ok"] and sb.delve_y == 1, "(down a ladder)")
	ok(sb.kept_walkers.size() == 2 and _rest_problem(sb, 5.0) == "", "they are on the lower floor beside the heir at once, off the ladder (%s)" % _rest_problem(sb, 5.0))
	ok(sb.kept_walkers.map(func(a): return _tile(a)) != top, "(not where they stood on the floor above)")
	_walk(sb, sb.heir + Vector2i(0, 4), out)
	for i in 15:
		_tick(sb, out)
	ok(_rest_problem(sb, 6.5) == "", "they follow there (%s)" % _rest_problem(sb, 6.5))
	_walk(sb, sb.heir - Vector2i(0, 4), out)
	ok(sb.climb(-1)["ok"] and sb.delve_y == 0 and sb.kept_walkers.size() == 2 and _rest_problem(sb, 5.0) == "", "and up again (%s)" % _rest_problem(sb, 5.0))
	ok(not out.has("bad"), "never in the rock (%s)" % out.get("bad", ""))
	_walk(sb, hill, out)
	sb.use()
	ok(sb.space == "world" and sb.kept_walkers.size() == 2, "out at the top, both with the heir")


func test_cave() -> void:
	var d := _pair()
	var sb := GameSandbox.start(d)
	sb.creatures.clear()
	var home := GameSpaces.map_tile(GameSpaces.of_place("hearthmere"))
	var m: Dictionary = GameDelve.mouths_near(d, home.x, home.y, 400.0)[0]
	sb.heir = Vector2i(int(m["x"]), int(m["z"]))
	ok(GameDelve.enter(sb)["ok"], "(into a cave)")
	sb.denizens.clear()
	ok(sb.kept_walkers.size() == 2 and _rest_problem(sb, 6.0) == "", "they come into a cave with the heir (%s)" % _rest_problem(sb, 6.0))
	var goal := sb.heir
	for k in sb.interior:
		var c := GameInterior._parse(k)
		if sb.floor_ok(float(c.x) + 0.5, float(c.y) + 0.5) and Vector2(c - sb.heir).length() > Vector2(goal - sb.heir).length():
			goal = c
	var out := {}
	ok(_walk(sb, goal, out) or goal == sb.heir, "(to the far end, %s)" % [goal - sb.heir])
	for i in 20:
		_tick(sb, out)
	ok(_rest_problem(sb, 6.5) == "" and not out.has("bad"), "and through it (%s %s)" % [_rest_problem(sb, 6.5), out.get("bad", "")])


func test_building() -> void:
	var d := _pair()
	_hire(d, ["bren_cask"])
	var sb := _go_in(d, "world/hearthmere/forge")
	ok(sb.space == "world/hearthmere/forge" and sb.in_building(), "(in the forge)")
	ok(_names(sb, sb.kept_walkers) == ["Ash"] and _names(sb, sb.kept_waiting) == ["Brakk"], "the wolf comes in and the ogre waits outside")
	ok(sb.log.any(func(l): return str(l["text"]).contains("Brakk") and str(l["text"]).contains("waits by the door")), "the journal says so")
	ok(_rest_problem(sb, 5.0) == "", "the wolf on the floor beside the heir (%s)" % _rest_problem(sb, 5.0))
	var party := JSON.stringify(sb.companions)
	var waits := JSON.stringify(sb.kept_waiting)
	var out := {}
	var far := sb.heir
	for k in sb.interior:
		var c := GameInterior._parse(k)
		if sb.floor_ok(float(c.x) + 0.5, float(c.y) + 0.5) and (c - far).length() + 0.0 > 0.0 and Vector2(c).length() > Vector2(far).length():
			far = c
	ok(_walk(sb, far, out), "(across the room to %s)" % far)
	for i in 20:
		_tick(sb, out)
	ok(not out.has("bad") and _rest_problem(sb, 6.5) == "" and sb.kept_walkers.size() == 1, "it follows about the room (%s %s)" % [out.get("bad", ""), _rest_problem(sb, 6.5)])
	ok(JSON.stringify(sb.companions) == party, "the companions wait on the open world as they stood")
	ok(JSON.stringify(sb.kept_waiting) == waits, "and so does the ogre")
	_walk(sb, GameInterior.entry(), out)
	sb.use()
	ok(sb.space == "world" and _names(sb, sb.kept_walkers) == ["Ash", "Brakk"] and sb.kept_waiting.is_empty(), "outside both are with the heir")
	var spot: Dictionary = JSON.parse_string(waits)[0]
	ok(is_equal_approx(float(sb.kept_walkers[1]["x"]), float(spot["x"])) and is_equal_approx(float(sb.kept_walkers[1]["z"]), float(spot["z"])), "the ogre where it waited")
	var walk := GameCompanions.walker_ok(GamePath.world_ground(d))
	ok(sb.kept_walkers.all(func(a): return walk.call(float(a["x"]), float(a["z"])) and Vector2(float(a["x"]), float(a["z"])).distance_to(sb.heir_point()) < 6.0), "both by the door, on open ground")
	sb.step(3)
	ok(sb.kept_walkers.size() == 2, "and walk on behind the heir")
	# left at home while it waited: it is not there when the heir comes out
	sb.heir = Vector2i(int(GameSpaces.space("world/hearthmere/forge")["door"]["x"]), int(GameSpaces.space("world/hearthmere/forge")["door"]["z"]))
	sb.use()
	GameCreatureAllies.set_follow(d, int(d.roster[1]["id"]), false)
	sb.use()
	ok(_names(sb, sb.kept_walkers) == ["Ash"], "one sent home meanwhile is not waiting any more")
	# the family's house is a building too
	var h := _go_in(_pair(), GameSpaces.house())
	ok(h.in_building() and _names(h, h.kept_walkers) == ["Ash"] and _names(h, h.kept_waiting) == ["Brakk"], "the family's house takes the wolf, not the ogre")


func test_realm() -> void:
	var d := _pair()
	var sb := GameSandbox.start(d)
	sb.creatures.clear()
	var gate := ""
	for g in GameGates.ids():
		if gate == "":
			gate = str(g)
	var realm := ""
	for r in GameRealms.ids():
		if realm == "" and str(r) != GameRealms.home():
			realm = str(r)
	sb._enter_realm(gate, realm)
	sb.denizens.clear()
	ok(sb.realm_here() == realm and sb.kept_walkers.size() == 2 and _rest_problem(sb, 6.0) == "", "through a realm's gate both come along (%s)" % _rest_problem(sb, 6.0))
	sb.step(3)
	sb.leave()
	ok(sb.space == "world" and sb.kept_walkers.size() == 2, "and back")


func test_runtime_only() -> void:
	var a := _house(23)
	var b := _house(23)
	_kept(a, "wolf", "Ash", false)
	_kept(a, "ogre", "Brakk", false)
	_kept(b, "wolf", "Ash")
	_kept(b, "ogre", "Brakk")
	var saves: Array = []
	for d in [a, b]:
		for space in ["world/goblin_warrens", "world/hearthmere/forge"]:
			var sb := _go_in(d, space)
			for i in 12:
				sb.step(1)
			if d == b:
				ok(not sb.kept_walkers.is_empty(), "(they walk in %s)" % space)
			saves.append(JSON.stringify(d.to_dict()))
	ok(a.rng.state == b.rng.state, "walking indoors draws no die")
	ok(not str(saves[2]).contains("kept_w") and not str(saves[3]).contains("kept_w") and not str(saves[3]).contains("aside"), "nothing of the walk is saved")
	var runs: Array = []
	for k in 2:
		var sb := _go_in(_pair(23), "world/goblin_warrens")
		var out := {}
		for i in 12:
			for w in WAYS:
				if sb.can_step(w.x, w.y)["ok"]:
					sb.move(w.x, w.y)
					break
			_tick(sb, out)
		runs.append(JSON.stringify(sb.kept_walkers))
	ok(runs[0] == runs[1], "the same house walks the same way")


func test_screens() -> void:
	root.size = Vector2i(1280, 720)
	for mode in ["top", "25d"]:
		GraphicsSettings.set_world_view(mode)
		for place in ["world/goblin_warrens", "world/hearthmere/forge", "cave"]:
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
			var ogre := _kept(d, "ogre", "Brakk")
			app.show_sandbox()
			await _frames(2)
			var map: Node = app.current
			var sb: GameSandbox = map.sb
			sb.creatures.clear()
			if place == "cave":
				var home := GameSpaces.map_tile(GameSpaces.of_place("hearthmere"))
				var m: Dictionary = GameDelve.mouths_near(d, home.x, home.y, 400.0)[0]
				sb.heir = Vector2i(int(m["x"]), int(m["z"]))
				GameDelve.enter(sb)
			else:
				var door: Dictionary = GameSpaces.space(place)["door"]
				sb.heir = Vector2i(int(door["x"]), int(door["z"]))
				sb.use()
			sb.denizens.clear()
			map._process(0.016)
			await _frames(3)
			var building: bool = place == "world/hearthmere/forge"
			ok(sb.space != "world" and sb.kept_walkers.size() == (1 if building else 2), "(inside %s, %s)" % [place, mode])
			if mode == "25d":
				ok(map.in_3d() and map.view3d.sprites.has("k%d" % int(wolf["id"])), "the wolf is a figure in the 2.5D view of %s" % place)
				ok(map.view3d.sprites.has("k%d" % int(ogre["id"])) != building, "and the ogre only where it fits (%s)" % place)
			else:
				ok(not map.in_3d(), "the view from above draws %s with them in it (any script error fails the suite)" % place)
				map.overlay.queue_redraw()
				await _frames(2)
				ok(map.glide._st.has("k%d" % int(wolf["id"])), "the wolf was drawn from above in %s" % place)
			app.queue_free()
			await _frames(2)
