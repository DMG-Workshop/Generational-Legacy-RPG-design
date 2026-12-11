## Creatures and the walls of the open world (GameBehaviour.world_view, GameWalls.line_clear's `built`, GameSandbox.standing_problem):
## a chasing creature does not cross a town gate shut for the night, nor the family's own built walls, and starts no fight through
## them; by day it comes through an open gate as before; a flier still crosses a town wall; a ground creature keeps off trees as a
## walker does; and a solid piece is not built where the heir or a companion stands.
## Run: godot --headless --path . -s res://tests/test_game_creature_walls.gd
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
	test_shut_gate()
	test_open_gate()
	test_built_ring()
	test_line_and_door()
	test_flier()
	test_trees()
	test_build_on_heir()
	print("creature walls tests: %d checks, %d failures" % [checks, fails])
	quit(1 if fails > 0 else 0)


func _sandbox(seed_value: int) -> GameSandbox:
	var d := GameDynasty.new_game(seed_value, "Tess", "warrior", "faetouched", "human")
	d.pending_event = {}
	var s := GameSandbox.start(d)
	s.creatures.clear()
	s.companions.clear()
	return s


## Sets the dynasty's clock to a night or a day.
func _at(d: GameDynasty, night: bool) -> void:
	var span := float(GameDay.setting("day_seconds"))
	for i in 48:
		d.world_seconds = span * float(i) / 48.0
		if GameDay.is_night(d) == night:
			return


func _wolf(s: GameSandbox, x: float, z: float) -> Dictionary:
	var a := GameBehaviour.new_agent(950 + s.creatures.size(), "wolf", x, z)
	a["mode"] = "chase"
	a["level"] = 1
	s.creatures.append(a)
	return a


## Steps the sandbox up to `ticks` ticks; returns the tick a fight started on (0 for none) and notes every tile the creatures stood on.
func _run_ticks(s: GameSandbox, ticks: int, seen: Dictionary) -> int:
	for t in ticks:
		s.step(1)
		for a in s.creatures:
			seen[Vector2i(floori(float(a["x"])), floori(float(a["z"])))] = true
		if s.d.battle != null:
			return t + 1
	return 0


## The heir 3 tiles inside Hearthmere's south gate and a chasing wolf 2 tiles outside it.
func _gate_scene(night: bool) -> Dictionary:
	var s := _sandbox(15)
	_at(s.d, night)
	var g: Dictionary = {}
	for gate in GameWalls.gates("hearthmere"):
		if str(gate["side"]) == "s":
			g = gate
	if g.is_empty():
		g = GameWalls.gates("hearthmere")[0]
	var c: Vector2i = g["centre"]
	var dir: Vector2i = g["dir"]
	s.heir = c - dir * 3
	var w := _wolf(s, float(c.x + dir.x * 2) + 0.5, float(c.y + dir.y * 2) + 0.5)
	return {"s": s, "gate": g, "wolf": w}


func test_shut_gate() -> void:
	var sc := _gate_scene(true)
	var s: GameSandbox = sc["s"]
	var g: Dictionary = sc["gate"]
	ok(GameWalls.shut_now(s.d), "it is night and the gates are shut")
	var c: Vector2i = g["centre"]
	ok(not GameBehaviour.ground_walkable(s.d, c.x, c.y, true), "a shut gate's passage is no ground for a creature")
	var seen := {}
	var fought := _run_ticks(s, 30, seen)
	ok(fought == 0, "no fight starts through a shut gate (one started on tick %d)" % fought)
	var crossed := false
	for t in g["tiles"]:
		if seen.has(t):
			crossed = true
	ok(not crossed, "the wolf never stands in the shut passage")
	ok(s.creatures.size() == 1 and not s.reaches_heir(s.creatures[0], 4.0), "and it cannot reach the heir through it")


func test_open_gate() -> void:
	var sc := _gate_scene(false)
	var s: GameSandbox = sc["s"]
	ok(not GameWalls.shut_now(s.d), "by day the gates stand open")
	var seen := {}
	var fought := _run_ticks(s, 30, seen)
	ok(fought > 0, "by day the wolf comes through the open gate and the fight starts (tick %d)" % fought)


## The heir at the homestead plot of seed 14 with walls built on all eight tiles round them.
func _ring_scene() -> GameSandbox:
	var s := _sandbox(14)
	_at(s.d, false)
	var b := GameBuild.base()
	s.heir = Vector2i(int(b["x"]), int(b["z"]))
	for dz in range(-1, 2):
		for dx in range(-1, 2):
			if dx != 0 or dz != 0:
				s.d.built[GameBuild.key(s.heir.x + dx, GameBuild.SURFACE, s.heir.y + dz)] = "wall"
	return s


func test_built_ring() -> void:
	var s := _ring_scene()
	var p := s.heir_point()
	var w := _wolf(s, p.x + 3.5, p.y)
	ok(not s.reaches_heir(w, 4.0), "the ring of walls stops the wolf's reach from outside")
	ok(not GameBehaviour.ground_walkable(s.d, s.heir.x + 1, s.heir.y, false), "a built wall is no ground for a creature")
	var seen := {}
	var fought := _run_ticks(s, 30, seen)
	ok(fought == 0, "no fight starts through the family's walls (one started on tick %d)" % fought)
	var on_wall := false
	for t in seen:
		if s.d.built.has(GameBuild.key(t.x, GameBuild.SURFACE, t.y)):
			on_wall = true
	ok(not on_wall, "the wolf never stands on a wall tile")
	ok(s.creatures.size() == 1, "it stays in the world")
	# pressed against the wall, still no reach
	var s2 := _ring_scene()
	var q := s2.heir_point()
	var close := _wolf(s2, q.x + 1.5, q.y)   # just outside the wall tile, exactly contact_range away
	ok(q.distance_to(Vector2(close["x"], close["z"])) <= float(GameSandbox.setting("contact_range")), "a wolf against the wall is within contact range")
	ok(not s2.reaches_heir(close, float(GameSandbox.setting("contact_range"))) and not s2._contact(), "but the wall stops the contact")
	# with the wall taken down on that side, contact is back
	s2.d.built.erase(GameBuild.key(s2.heir.x + 1, GameBuild.SURFACE, s2.heir.y))
	ok(s2.reaches_heir(close, float(GameSandbox.setting("contact_range"))), "with that wall down the wolf reaches the heir")


func test_line_and_door() -> void:
	var built := {GameBuild.key(5, GameBuild.SURFACE, 3): "wall", GameBuild.key(6, GameBuild.SURFACE, 3): "door", GameBuild.key(7, GameBuild.SURFACE, 3): "bed"}
	ok(not GameWalls.line_clear(Vector2(5.5, 1.5), Vector2(5.5, 5.5), false, 0.25, Callable(), built), "a built wall stops a line")
	ok(GameWalls.line_clear(Vector2(6.5, 1.5), Vector2(6.5, 5.5), false, 0.25, Callable(), built), "a door does not (it is walked through, as pathing.json has it)")
	ok(GameWalls.line_clear(Vector2(7.5, 1.5), Vector2(7.5, 5.5), false, 0.25, Callable(), built), "nor a bed")
	ok(GameWalls.line_clear(Vector2(5.5, 1.5), Vector2(5.5, 5.5), false), "with no overlay the line is clear as before")
	var upper := {GameBuild.key(5, GameBuild.SURFACE - 1, 3): "wall"}
	ok(GameWalls.line_clear(Vector2(5.5, 1.5), Vector2(5.5, 5.5), false, 0.25, Callable(), upper), "a wall upstairs does not stop a line on the ground")
	ok(GamePath.solid_built(built, 5, 3) and not GamePath.solid_built(built, 6, 3) and GamePath.solid_built(built, 7, 3) and not GamePath.solid_built({}, 5, 3), "solid_built follows pathing.json")


func _north_wall() -> Dictionary:
	var a := GameWorldGen.anchor("hearthmere")
	var x := int(a["x"]) + 12
	var first := -1
	var last := -1
	for z in range(int(a["z"]) - 45, int(a["z"])):
		if GameWalls.kind_at(x, z) == "wall":
			if first < 0:
				first = z
			last = z
	return {"x": x, "first": first, "last": last}


func test_flier() -> void:
	var d := GameDynasty.new_game(7, "Tess", "warrior", "faetouched", "human")
	var w := _north_wall()
	var flier := ""
	for id in ["harpy", "drake", "wraith"]:
		if bool(GameBehaviour.params(id)["flier"]):
			flier = id
			break
	ok(flier != "", "there is a flier to try")
	var start := Vector2(float(w["x"]) + 0.5, float(w["first"]) - 0.6)
	var view := GameBehaviour.world_view(d, [], false)
	var f := GameBehaviour._move(start, Vector2(0, 1), 1.0, true, view["walkable"])
	ok(GameWalls.blocks(floori(f.x), floori(f.y)), "a flier crosses onto a town wall")
	var g := GameBehaviour._move(start, Vector2(0, 1), 1.0, false, view["walkable"])
	ok(not GameWalls.blocks(floori(g.x), floori(g.y)), "a ground creature does not")


func test_trees() -> void:
	var d := GameDynasty.new_game(7, "Tess", "warrior", "faetouched", "human")
	var tree := Vector2i(-1, -1)
	var a := GameWorldGen.anchor("whisperwood")
	for r in range(5, 80):
		for dx in range(-r, r + 1):
			var x := int(a["x"]) + dx
			var z := int(a["z"]) + r
			var node := GameWorldGen.node_at(d, x, z, GameWorldGen.biome_at(d.seed_value, x, z), GameWorldGen.water_at(d.seed_value, x, z))
			if not node.is_empty() and bool(GamePath.data()["node_blocks"].get(str(node["kind"]), false)):
				tree = Vector2i(x, z)
				break
		if tree.x >= 0:
			break
	ok(tree.x >= 0, "found a tree")
	var ground := GamePath.world_ground(d)
	var walker_ok := GamePath.passable(ground, Vector3i(tree.x, -1, tree.y), GamePath.data()["movers"]["walker"])
	ok(GameBehaviour.ground_walkable(d, tree.x, tree.y, false, true) == walker_ok, "a creature keeps off a tree exactly when a walker does")
	ok(bool((GameBehaviour.world_view(d, [], false, false)["walkable"] as Callable).call(float(tree.x) + 0.5, float(tree.y) + 0.5)), "a companion's view lets it through (it gathers there)")


func test_build_on_heir() -> void:
	var s := _sandbox(14)
	var b := GameBuild.base()
	s.heir = Vector2i(int(b["x"]), int(b["z"]))
	var why := s.build_check("wall", 0, 0)
	ok(why == GameBuild.text("someone_there", {"who": s.d.heir.name}), "a wall on the heir's own tile is refused: %s" % why)
	var out := s.build("wall", 0, 0)
	ok(not bool(out["ok"]) and not s.d.built.has(GameBuild.key(s.heir.x, GameBuild.SURFACE, s.heir.y)), "and nothing is built")
	ok(s.build_check("bed", 0, 0) == why, "nor furniture")
	ok(s.build_check("floor", 0, 0) != why, "a floor may be laid under the heir's feet")
	# a companion
	var c := GameCompanions.new_agent(1, "cmp", float(s.heir.x) + 2.5, float(s.heir.y) + 0.5)
	s.companions.append(c)
	var cw := s.build_check("wall", 2, 0)
	ok(cw == GameBuild.text("someone_there", {"who": "cmp"}), "a wall on a companion's tile is refused: %s" % cw)
	s.companions.clear()
	# a house whose wall would fall on the heir
	var h := s.build_house(5, 5, 2, 0)
	ok(not bool(h["ok"]) and str(h["text"]).contains(s.d.heir.name), "a house whose wall would stand on the heir is refused: %s" % str(h["text"]))
	ok(s.d.built.is_empty(), "and nothing of it is built")
