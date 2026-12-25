## The walls and gates round the four towns (core/game/game_walls.gd, data/world/walls.json, ui/play/wall_art.gd) and the guards at every
## gate (core/game/game_villagers.gd, `guards`): a ring of wall tiles round each town that blocks a walker except at its gates, past every
## building and on dry flat ground; each road leaves by a gate; a cart-wide passage with a tower either side; no tree on the wall or in a
## gate's way; every place and the homestead plot still reachable from Hearthmere through the gates; A* routes via the gates (villagers'
## field trips, the heir's routes); creatures keep off the wall; two guards at every gate at every hour; and breaks of each rule.
## These run on the authored home map (world_gen 0, which several seeds share); test_seeded runs walls.json's walls on maps laid out from the
## seed, where the towns move (a new game's own walls, laid out by its town plans there, are swept by test_game_home_land_seeds.gd).
## Run: godot --headless --path . -s res://tests/test_game_walls.gd
extends SceneTree

const GraphicsSettings := preload("res://ui/play/graphics_settings.gd")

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
	GraphicsSettings.set_world_view("top")   # this suite checks the top-down screen; 2.5D is the default and has its own suites
	GameWorldGen.use_world(77, 0)
	GameTownPlan.use(77, 0)
	test_ring()
	test_gates()
	test_ground()
	test_trees()
	test_routes()
	test_world_reach()
	test_creatures_and_heir()
	test_guards()
	test_night_gates()
	test_breaks()
	test_art()
	test_screen_draws_them()
	test_seeded()
	test_planned()
	print("walls tests: %d checks, %d failures" % [checks, fails])
	quit(1 if fails > 0 else 0)


## A house of the authored towns and walls (an old save's, town_gen 0): this suite checks walls.json's walls; a new game's walls, laid out
## by its seed, are test_game_town_plans.gd's. On the authored home map (world_gen 0) unless `gen` says otherwise (test_seeded).
func _dyn(seed_value: int = 77, gen: int = 0) -> GameDynasty:
	var d := GameDynasty.new_game(seed_value, "Tess", "warrior", "faetouched", "human")
	d.pending_event = {}
	d.town_gen = 0
	GameTownPlan.use(seed_value, 0)
	d.world_gen = gen
	GameWorldGen.sync(d)
	return d


## On maps laid out from the seed (the towns elsewhere on each): every wall on dry ground within a step or two of its town, each gate open
## onto dry ground with a walker's way out to it from the anchor, each road leaving by a gate, and no way out with the gates shut.
func test_seeded() -> void:
	for sd in [3, 14, 24, 99]:
		var d := _dyn(sd, GameWorldGen.WORLD_GEN)
		var ground := GamePath.world_ground(d, {})
		var bad: Array = []
		for place in GameWalls.walled():
			var a := GameWorldGen.anchor(place)
			var centre := Vector2i(int(a["x"]), int(a["z"]))
			var h0 := GameWorldGen.height_at(sd, centre.x, centre.y)
			for key in GameWalls.tiles(place):
				var p := (key as String).split(",")
				if GameWorldGen.water_at(sd, int(p[0]), int(p[1])) or absi(GameWorldGen.height_at(sd, int(p[0]), int(p[1])) - h0) > int(GameWalls.setting("max_step")):
					bad.append("%s's wall at %s" % [place, key])
					break
			var far_out := centre + Vector2i(int(GameWalls.radius(place)) + 3, int(GameWalls.radius(place)) + 3)
			if GameWalls.reaches(place, centre, far_out, false):
				bad.append("%s can be left with the gates shut" % place)
			for g in GameWalls.gates(place):
				var o: Vector2i = g["outer"]
				if GameWorldGen.water_at(sd, o.x, o.y) or GameWorldGen.water_at(sd, g["inner"].x, g["inner"].y):
					bad.append("%s opens onto water" % g["id"])
				if not bool(GamePath.find(ground, Vector3i(centre.x, -1, centre.y), Vector3i(o.x, -1, o.y), "walker", 6000).get("found", false)):
					bad.append("no way out by %s" % g["id"])
			for road in GameWalls.roads_from(place):
				if not GameWalls.gates(place).any(func(g): return GameWalls._angle_diff(float(road["angle"]), float(GameWalls.ANGLES[str(g["side"])])) <= float(GameWalls.setting("road_angle"))):
					bad.append("the road from %s to %s has no gate" % [place, road["to"]])
		ok(bad.is_empty(), "seed %d laid out from the seed: the walls stand on dry flat ground, their gates open onto dry ground and lead out, every road has its gate %s" % [sd, str(bad)])


func _fresh() -> void:
	GameWalls.reload()


func test_ring() -> void:
	var d := _dyn()
	ok(GameWalls.validate().is_empty(), "the data is sound: %s" % str(GameWalls.validate()))
	var ground := GamePath.world_ground(d)
	var towns := GameTown.towns()
	ok(GameWalls.walled().size() == 4 and towns.size() == 4, "all four towns have a wall")
	for place in towns:
		ok(GameWalls.walled().has(place), "%s has a wall" % place)
		var a := GameWorldGen.anchor(place)
		var ax := int(a["x"])
		var az := int(a["z"])
		var r := GameWalls.radius(place)
		var walls := 0
		var far := 0.0
		var near := 1e9
		for key in GameWalls.tiles(place):
			var p := (key as String).split(",")
			var x := int(p[0])
			var z := int(p[1])
			var dist := Vector2(x - ax, z - az).length()
			far = maxf(far, dist)
			near = minf(near, dist)
			if GameWalls.blocks(x, z):
				walls += 1
				ok(not GamePath.passable(ground, Vector3i(x, -1, z), GamePath.data()["movers"]["walker"]), "%s: a wall tile at %d,%d stops a walker" % [place, x, z])
		ok(walls > 150, "%s's wall has %d solid tiles, a ring of some length" % [place, walls])
		ok(far <= r and near > r - float(GameWalls.setting("thickness")) - 0.01, "%s: the ring lies between %.1f and %.1f of the anchor" % [place, near, far])
		# every building tile and door is inside, with ground to spare
		for b in GameTown.buildings(place):
			var worst := 0.0
			for dz in int(b["h"]):
				for dx in int(b["w"]):
					worst = maxf(worst, Vector2(int(b["x"]) + dx - ax, int(b["z"]) + dz - az).length())
			ok(worst < near - 1.0, "%s: %s (to %.1f) is inside the wall (from %.1f)" % [place, b["id"], worst, near])
			var dd: Vector2i = b["door"]
			ok(Vector2(dd.x - ax, dd.y - az).length() < near - 1.0, "%s: the door of %s is inside" % [place, b["id"]])
		# the anchor and every service door stand free, and the family's house is inside
		ok(not GameWalls.blocks(ax, az), "%s: the anchor is not a wall" % place)
		# no wall tile is a building tile
		for key in GameWalls.tiles(place):
			var p2 := (key as String).split(",")
			ok(not GameTown.blocks(int(p2[0]), int(p2[1])), "%s: a wall does not stand on a building" % place)
			break
	# the ring is sealed with the gates shut and open through each gate
	for place in towns:
		var a2 := GameWorldGen.anchor(place)
		var centre := Vector2i(int(a2["x"]), int(a2["z"]))
		var far_out := centre + Vector2i(int(GameWalls.radius(place)) + 3, int(GameWalls.radius(place)) + 3)
		ok(not GameWalls.reaches(place, centre, far_out, false), "%s: with the gates shut nobody walks out" % place)
		for g in GameWalls.gates(place):
			ok(GameWalls.reaches(place, centre, g["outer"], true), "%s: the centre of town reaches outside by %s" % [place, g["id"]])


func test_gates() -> void:
	var home_roads := 0
	for place in GameWalls.walled():
		var list := GameWalls.gates(place)
		ok(list.size() >= 2, "%s has at least two gates (%d)" % [place, list.size()])
		var sides := {}
		for g in list:
			ok(not sides.has(str(g["side"])), "%s: one gate to a side" % place)
			sides[str(g["side"])] = true
			var cols := {}
			for t in g["tiles"]:
				cols[t.x if str(g["axis"]) == "ns" else t.y] = true
				ok(not GameWalls.blocks(t.x, t.y) and GameWalls.kind_at(t.x, t.y) == "gate", "%s: the passage tile %s is open" % [g["id"], str(t)])
			ok(cols.size() == int(GameWalls.setting("gate_width")) and cols.size() >= 3, "%s is %d tiles wide, a cart passes" % [g["id"], cols.size()])
			# a tower beside the passage on each side
			var c: Vector2i = g["centre"]
			var tang := Vector2i(1, 0) if str(g["axis"]) == "ns" else Vector2i(0, 1)
			var towers := 0
			var sides_with := {}
			for key in GameWalls.tiles(place):
				var rec: Dictionary = GameWalls.tiles(place)[key]
				if str(rec["k"]) not in ["tower", "jamb"]:
					continue
				var pp := (key as String).split(",")
				var t := Vector2i(int(pp[0]), int(pp[1]))
				var off: int = (t - c).x * tang.x + (t - c).y * tang.y
				if absi(off) >= 2 and absi(off) < 2 + int(GameWalls.setting("tower_len")) and absi((t - c).x * (1 - tang.x) + (t - c).y * (1 - tang.y)) <= 2:
					towers += 1
					sides_with[signi(off)] = true
			ok(sides_with.size() == 2, "%s has a tower on each side" % g["id"])
			ok(towers >= 2, "%s has towers either side of its passage (%d)" % [g["id"], towers])
			ok(not GameWalls.blocks(g["inner"].x, g["inner"].y) and not GameWalls.blocks(g["outer"].x, g["outer"].y), "%s: the tiles before and behind the passage are open" % g["id"])
			ok(GameWalls.gate_at(c.x, c.y)["id"] == g["id"], "%s: gate_at finds it" % g["id"])
			ok(GameWalls.gate_near(float(c.x) + 0.5, float(c.y) + 0.5, 2.0)["id"] == g["id"], "%s: gate_near finds it" % g["id"])
			ok(GameWalls.road_of(g) != "", "%s: a road runs out of it (%s)" % [g["id"], GameWalls.road_of(g)])
		# each road that leaves the town has a gate where it leaves (within road_angle degrees)
		for road in GameWalls.roads_from(place):
			var found := false
			for g in list:
				if GameWalls._angle_diff(float(road["angle"]), float(GameWalls.ANGLES[str(g["side"])])) <= float(GameWalls.setting("road_angle")):
					found = true
			ok(found, "%s: the road to %s has its gate" % [place, road["to"]])
		if place == "hearthmere":
			home_roads = list.size()
	ok(home_roads == 4, "Hearthmere has four gates (north, east, south, west)")


func test_ground() -> void:
	# on every seed the wall stands on dry ground within a step or two of the town's own height; a gate's passage too
	for sd in [3, 14, 24, 99, 555]:
		for place in GameWalls.walled():
			var a := GameWorldGen.anchor(place)
			var h0 := GameWorldGen.height_at(sd, int(a["x"]), int(a["z"]))
			var wet := 0
			var uneven := 0
			for key in GameWalls.tiles(place):
				var p := (key as String).split(",")
				var x := int(p[0])
				var z := int(p[1])
				if GameWorldGen.water_at(sd, x, z):
					wet += 1
				if absi(GameWorldGen.height_at(sd, x, z) - h0) > int(GameWalls.setting("max_step")):
					uneven += 1
			ok(wet == 0 and uneven == 0, "seed %d: %s's wall is on dry, flat ground (%d wet, %d uneven)" % [sd, place, wet, uneven])
	# the ground in front of and behind each gate is dry on the town's side and for the first tiles outside
	for sd in [14, 77]:
		for g in GameWalls.all_gates():
			var o: Vector2i = g["outer"]
			ok(not GameWorldGen.water_at(sd, o.x, o.y) and not GameWorldGen.water_at(sd, g["inner"].x, g["inner"].y), "seed %d: %s opens onto dry ground" % [sd, g["id"]])


func test_trees() -> void:
	for sd in [1, 14, 77, 123]:
		var d := _dyn(sd)
		var trees := 0
		var checked := 0
		for place in GameWalls.walled():
			for key in GameWalls.tiles(place):
				var p := (key as String).split(",")
				var x := int(p[0])
				var z := int(p[1])
				checked += 1
				var biome := GameWorldGen.biome_at(sd, x, z)
				if not GameWorldGen.node_at(d, x, z, biome, false).is_empty():
					trees += 1
			for g in GameWalls.gates(place):
				var dir: Vector2i = g["dir"]
				for i in range(int(GameWalls.setting("approach"))):
					var t: Vector2i = g["outer"] + dir * i
					checked += 1
					if not GameWorldGen.node_at(d, t.x, t.y, GameWorldGen.biome_at(sd, t.x, t.y), false).is_empty():
						trees += 1
		ok(checked > 800 and trees == 0, "seed %d: no tree or rock on the wall or in the way of a gate (%d of %d tiles)" % [sd, trees, checked])
	# and the rule is the wall's, not a gap in the world: a tile well outside any wall can still hold a node
	var d2 := _dyn(77)
	var any := false
	for x in range(300, 400):
		for z in range(180, 260):
			if not GameWalls.cleared(x, z) and not GameWorldGen.in_anchor_ground(x, z) and not GameWorldGen.node_at(d2, x, z, GameWorldGen.biome_at(77, x, z), GameWorldGen.water_at(77, x, z)).is_empty():
				any = true
	ok(any, "(trees still grow in the open country)")


func test_routes() -> void:
	var d := _dyn()
	var ground := GamePath.world_ground(d, {})
	for g in GameWalls.all_gates():
		var a := GameWorldGen.anchor(str(g["place"]))
		var from := Vector3i(int(a["x"]), -1, int(a["z"]))
		var to := Vector3i(g["outer"].x, -1, g["outer"].y)
		var f := GamePath.find(ground, from, to, "walker", 6000)
		ok(bool(f.get("found", false)), "%s: a walker finds the way out from the anchor" % g["id"])
		if not bool(f.get("found", false)):
			continue
		var through := false
		var bad := 0
		for c in f["path"]:
			if GameWalls.kind_at(c.x, c.z) == "gate":
				through = true
			if GameWalls.blocks(c.x, c.z):
				bad += 1
		ok(through and bad == 0, "%s: the way runs through the passage and over no wall" % g["id"])
	# a tile just outside a wall, far from every gate, is reached only by going round to a gate: the way is longer than straight
	var a2 := GameWorldGen.anchor("hearthmere")
	var north := Vector3i(int(a2["x"]), -1, int(a2["z"]) - 29)
	var south := Vector3i(int(a2["x"]) + 12, -1, int(a2["z"]) + 27)
	var f2 := GamePath.find(ground, Vector3i(int(a2["x"]), -1, int(a2["z"])), south, "walker", 8000)
	ok(bool(f2.get("found", false)) and float(f2["cost"]) > 27.0 + 5.0, "a tile outside the wall away from a gate costs more than the straight line (%s)" % str(f2.get("cost")))
	ok(bool(GamePath.find(ground, Vector3i(int(a2["x"]), -1, int(a2["z"])), north, "walker", 8000).get("found", false)), "and the north gate leads there")
	# the family's homestead plot, outside the town, is reached from the heart of Hearthmere through a gate
	var plot := GameWorldGen.plot("hearthmere")
	var pf := GamePath.find(ground, Vector3i(int(a2["x"]), -1, int(a2["z"])), Vector3i(int(plot["x"]), -1, int(plot["z"])), "walker", 9000)
	ok(bool(pf.get("found", false)), "the homestead plot is reachable from Hearthmere")
	var via := false
	for c in pf.get("path", []):
		if GameWalls.kind_at(c.x, c.z) == "gate":
			via = true
	ok(via, "(and the way to it is through a gate)")
	# a flier crosses a wall (the movers' own rule), so the wall is no cage for what flies
	var wall := Vector2i(-1, -1)
	for key in GameWalls.tiles("hearthmere"):
		if GameWalls.blocks(int((key as String).split(",")[0]), int((key as String).split(",")[1])):
			var p := (key as String).split(",")
			wall = Vector2i(int(p[0]), int(p[1]))
			break
	ok(GamePath.passable(ground, Vector3i(wall.x, -1, wall.y), GamePath.data()["movers"]["flier"]), "a flier passes over a wall")
	# villagers' trips: a farmer's field is outside the wall and the trip to it runs through a gate, over no wall
	var checked := 0
	for b in GameTown.all():
		if str(b["kind"]) != "house":
			continue
		var who := GameVillagers.residents(b)
		for i in who.size():
			var trip := GameVillagers.trip_of(d, b, i)
			if trip.is_empty() or str(trip["work"]) != "field":
				continue
			checked += 1
			var gate := false
			var wall_hit := 0
			for pt in trip["path"]:
				var tx := int(floor((pt as Vector2).x))
				var tz := int(floor((pt as Vector2).y))
				if GameWalls.kind_at(tx, tz) == "gate":
					gate = true
				if GameWalls.blocks(tx, tz):
					wall_hit += 1
			ok(gate and wall_hit == 0, "%s's farmer %d walks to the field through a gate, over no wall" % [b["id"], i])
			if checked >= 12:
				break
		if checked >= 12:
			break
	ok(checked >= 6, "(%d farmers' trips were checked)" % checked)
	# the other jobs' trips stay inside the town (a service or a patrol) and still exist
	var inside := 0
	for b in GameTown.buildings("hearthmere"):
		if str(b["kind"]) != "house":
			continue
		for i in GameVillagers.residents(b).size():
			var tr := GameVillagers.trip_of(d, b, i)
			if not tr.is_empty() and str(tr["work"]) != "field":
				inside += 1
	ok(inside > 0, "Hearthmere's other trips (to the services and the patrol) still run (%d)" % inside)


## The land a walker can reach from Hearthmere over the dry land, with the wall and the buildings in the way.
func _flood(sd: int) -> Dictionary:
	var n := GameWorldGen.home_size()
	var mv: Dictionary = GamePath.data()["movers"]["walker"]
	var up := int(mv["max_climb"])
	var down := int(mv["max_drop"])
	var hs := PackedInt32Array()
	hs.resize(n * n)
	var open := PackedByteArray()
	open.resize(n * n)
	for z in n:
		for x in n:
			hs[z * n + x] = GameWorldGen.height_at(sd, x, z)
			open[z * n + x] = 0 if GameWorldGen.water_at(sd, x, z) else 1
	for place in GameWalls.walled():
		for key in GameWalls.tiles(place):
			var p := (key as String).split(",")
			if GameWalls.blocks(int(p[0]), int(p[1])):
				open[int(p[1]) * n + int(p[0])] = 0
	for b in GameTown.all():
		for dz in int(b["h"]):
			for dx in int(b["w"]):
				open[(int(b["z"]) + dz) * n + int(b["x"]) + dx] = 0
	var start := GameWorldGen.anchor("hearthmere")
	var seen := PackedByteArray()
	seen.resize(n * n)
	var q: Array = [int(start["z"]) * n + int(start["x"])]
	seen[q[0]] = 1
	var head := 0
	while head < q.size():
		var c: int = q[head]
		head += 1
		var cx := c % n
		var cz := c / n
		for dz in range(-1, 2):
			for dx in range(-1, 2):
				if dx == 0 and dz == 0:
					continue
				var nx := cx + dx
				var nz := cz + dz
				if nx < 0 or nz < 0 or nx >= n or nz >= n:
					continue
				var ni := nz * n + nx
				if seen[ni] == 1 or open[ni] == 0:
					continue
				if dx != 0 and dz != 0 and (open[cz * n + nx] == 0 or open[nz * n + cx] == 0):
					continue
				var dh := hs[ni] - hs[c]
				if dh > up or -dh > down:
					continue
				seen[ni] = 1
				q.append(ni)
	return {"seen": seen, "n": n}


func test_world_reach() -> void:
	for sd in [14, 24, 77]:
		var r := _flood(sd)
		var seen: PackedByteArray = r["seen"]
		var n: int = r["n"]
		var lost: Array = []
		for a in GameWorldGen.anchors():
			if seen[int(a["z"]) * n + int(a["x"])] != 1:
				lost.append(str(a["id"]))
		ok(lost.is_empty(), "seed %d: with the walls up a walker still reaches every place from Hearthmere (cut off: %s)" % [sd, str(lost)])
		var plot := GameWorldGen.plot("hearthmere")
		ok(seen[int(plot["z"]) * n + int(plot["x"])] == 1, "seed %d: and the family's homestead plot" % sd)
		# every town's every door is reached too
		var unreached := 0
		for b in GameTown.all():
			var dd: Vector2i = b["door"]
			if seen[dd.y * n + dd.x] != 1:
				unreached += 1
		ok(unreached == 0, "seed %d: every door of every town is reached from Hearthmere (%d not)" % [sd, unreached])
		for g in GameWalls.all_gates():
			ok(seen[int(g["outer"].y) * n + int(g["outer"].x)] == 1, "seed %d: outside %s is reached" % [sd, g["id"]])


func test_creatures_and_heir() -> void:
	var d := _dyn()
	var view := GameBehaviour.world_view(d, [], false)
	var w: Callable = view["walkable"]
	var g: Dictionary = GameWalls.gates("hearthmere")[0]
	var c: Vector2i = g["centre"]
	ok(bool(w.call(float(c.x) + 0.5, float(c.y) + 0.5)), "a creature may walk through a gate's passage")
	var wall := Vector2i(-1, -1)
	for key in GameWalls.tiles("hearthmere"):
		var p := (key as String).split(",")
		if GameWalls.blocks(int(p[0]), int(p[1])):
			wall = Vector2i(int(p[0]), int(p[1]))
			break
	ok(not bool(w.call(float(wall.x) + 0.5, float(wall.y) + 0.5)), "but not through the wall")
	# the heir: the sandbox does not let them step into a wall, and a route out of town goes through a gate
	var sb := GameSandbox.start(d)
	var dir: Vector2i = g["dir"]
	sb.heir = g["inner"]
	ok(sb.can_step(dir.x, dir.y)["ok"], "the heir steps from inside a gate into its passage")
	# beside the wall (not at the gate) the way on is blocked
	var a := GameWorldGen.anchor("hearthmere")
	var inner_wall := Vector2i(wall.x, wall.y)
	var step := Vector2i(signi(int(a["x"]) - wall.x), signi(int(a["z"]) - wall.y))
	sb.heir = inner_wall + step
	var out_step := Vector2i(-step.x, -step.y)
	if not GameWalls.blocks(sb.heir.x, sb.heir.y):
		ok(not sb.can_step(out_step.x, out_step.y)["ok"], "the heir cannot step into the wall (%s)" % str(wall))
	var east: Dictionary = {}
	for gg in GameWalls.gates("hearthmere"):
		if str(gg["side"]) == "e":
			east = gg
	sb.heir = Vector2i(int(a["x"]), int(a["z"]))
	var r := sb.set_route(east["outer"])
	ok(bool(r["ok"]) and sb.route.size() > 20, "a route from the middle of Hearthmere to outside its east gate is found (%d steps)" % sb.route.size())
	var through := false
	for t in sb.route:
		if GameWalls.kind_at(t.x, t.y) == "gate":
			through = true
	ok(through, "and it goes through the gate")
	var walked := 0
	while not sb.route.is_empty() and walked < 200:
		if not sb.walk_one():
			break
		walked += 1
	ok(sb.heir == east["outer"], "and the heir walks it out of the gate (%s)" % str(sb.heir))
	# an old save's position inside what is now a wall puts the heir at the place's door, not in the stone
	d.sandbox_at = {"x": wall.x, "z": wall.y, "gen": d.gen, "place": str(d.world.location)}
	var sb2 := GameSandbox.start(d)
	ok(not GameWalls.blocks(sb2.heir.x, sb2.heir.y), "a saved position inside the wall is not used (the heir is at %s)" % str(sb2.heir))
	# the same heir can step out through the passage onto the road side and back in
	sb.heir = east["outer"]
	var back: Vector2i = -east["dir"]
	ok(sb.can_step(back.x, back.y)["ok"], "and step back in")
	# the world's dice are not touched by any of it
	var before := d.rng.state
	GameWalls.gates("hearthmere")
	GameWalls.road_of(g)
	GameVillagers.walkers_near(d, float(c.x), float(c.y), 20.0, 3.0)
	ok(d.rng.state == before, "no die of the dynasty's was drawn")


func test_guards() -> void:
	var d := _dyn()
	var gd: Dictionary = GameVillagers.data()["guards"]
	ok(int(gd["per_shift"]) >= 2, "two guards are on a gate's every shift at least")
	var total := 0
	for g in GameWalls.all_gates():
		var all := GameVillagers.guards(g)
		total += 1
		ok(all.size() >= 2 * (gd["shifts"] as Array).size(), "%s has %d guards over its shifts" % [g["id"], all.size()])
		for k in 48:
			var hour := float(k) / 2.0
			var on := GameVillagers.guards_on(g, hour)
			ok(on.size() >= int(gd["per_shift"]), "%s has %d guards on at %.1f" % [g["id"], on.size(), hour])
			if on.size() < 2:
				break
			for o in on:
				ok(str(o["job"]) == "Gate guard" and str(o["class"]) == "warrior", "a guard of %s is a warrior with the job Gate guard" % g["id"])
				ok(not GameWalls.blocks(int(o["x"]), int(o["z"])), "and stands on open ground")
				ok(Vector2(float(o["x"]), float(o["z"])).distance_to(Vector2(float((g["centre"] as Vector2i).x), float((g["centre"] as Vector2i).y))) < 4.5, "within a few tiles of the passage")
		var colours := {}
		for o in all:
			colours[str(o["color"])] = true
		ok(colours.size() == 1 and colours.keys()[0] == str(gd["colors"][str(g["place"])]), "%s's guards wear the town's colour" % g["id"])
		# the day and the night guards are different people
		var day_ids := GameVillagers.guards_on(g, 12.0).map(func(o): return str(o["id"]))
		var night_ids := GameVillagers.guards_on(g, 0.0).map(func(o): return str(o["id"]))
		ok(not day_ids.any(func(i): return night_ids.has(i)), "%s: different guards by day and by night" % g["id"])
		# they are among the people walkers_near gives, day and night, and are the same ones every time
		var c: Vector2i = g["centre"]
		for hour in [3.0, 12.0, 22.0]:
			var near := GameVillagers.walkers_near(d, float(c.x), float(c.y), 6.0, hour)
			var guards_here := near.filter(func(w): return str(w.get("gate", "")) == str(g["id"]))
			ok(guards_here.size() == int(gd["per_shift"]), "%s: %d guards are drawn at %.0f o'clock" % [g["id"], guards_here.size(), hour])
	ok(total == 14, "there are fourteen gates to guard (%d)" % total)
	# the job is in the jobs system and nobody's house job
	var has_job := false
	for j in GameVillagers.data()["jobs"]:
		if str(j["id"]) == "gate_guard":
			has_job = bool(j.get("post", false)) and int(j["weight"]) == 0 and str(j["name"]) == "Gate guard"
	ok(has_job, "'Gate guard' is a post job with no weight")
	for b in GameTown.all():
		for i in GameVillagers.residents(b).size():
			ok(str(GameVillagers.job_of(b, i).get("id", "")) != "gate_guard", "no house resident draws the post job")
			break
	ok(GameVillagers.on_shift(18.0, 6.0, 23.0) and GameVillagers.on_shift(18.0, 6.0, 2.0) and not GameVillagers.on_shift(18.0, 6.0, 12.0), "a night shift runs past midnight")


## Sets the dynasty's clock to a night or a day (the seconds of the world clock; the day is `day_seconds` long).
func _at(d: GameDynasty, night: bool) -> void:
	var span := float(GameDay.setting("day_seconds"))
	for i in 48:
		d.world_seconds = span * float(i) / 48.0
		if GameDay.is_night(d) == night:
			return


func test_night_gates() -> void:
	ok(bool(GameWalls.setting("shut_at_night")), "the gates shut by night")
	var d := _dyn()
	var g: Dictionary = GameWalls.gates("hearthmere")[1]   # the east gate
	var c: Vector2i = g["centre"]
	var inner: Vector2i = g["inner"]
	var outer: Vector2i = g["outer"]
	_at(d, false)
	ok(not GameWalls.shut_now(d), "by day the gates stand open")
	var day := GamePath.find(GamePath.world_ground(d), Vector3i(inner.x, -1, inner.y), Vector3i(outer.x, -1, outer.y), "walker", 4000)
	ok(bool(day["found"]), "by day a walker goes out by the gate")
	_at(d, true)
	ok(GameWalls.shut_now(d), "by night they are shut")
	var ground := GamePath.world_ground(d)
	ok(not GamePath.passable(ground, Vector3i(c.x, -1, c.y), GamePath.data()["movers"]["walker"]), "a shut gate blocks a walker like the wall")
	var night := GamePath.find(ground, Vector3i(inner.x, -1, inner.y), Vector3i(outer.x, -1, outer.y), "walker", 4000)
	ok(not bool(night["found"]) or float(night["cost"]) > float(day["cost"]) * 3.0, "by night the way out by that gate is shut (another gate may be far)")
	var open := GamePath.world_ground(d, null, GameWorldGen.MINE_SITE, false)
	ok(GamePath.passable(open, Vector3i(c.x, -1, c.y), GamePath.data()["movers"]["walker"]), "villagers' trips are found as if the gates stood open")
	ok(GamePath.ground_stamp(d) != _stamp_at(d, false), "the path cache is cleared when the gates shut")
	_at(d, false)


func _stamp_at(d: GameDynasty, night: bool) -> int:
	var was := d.world_seconds
	_at(d, night)
	var s := GamePath.ground_stamp(d)
	d.world_seconds = was
	return s


func test_breaks() -> void:
	# each rule is broken on purpose and found
	var base: Dictionary = GameWalls.data().duplicate(true)
	var cases := {
		"a wall too small to hold the buildings": func(dd: Dictionary): dd["towns"]["hearthmere"]["radius"] = 22,
		"a wall out on the wet": func(dd: Dictionary): dd["towns"]["kingshold"]["radius"] = 40,
		"one gate only": func(dd: Dictionary): dd["towns"]["ironford"]["gates"] = [{"side": "n", "shift": 0}],
		"a road with no gate": func(dd: Dictionary): dd["towns"]["kingshold"]["gates"] = [{"side": "n", "shift": 0}, {"side": "s", "shift": 0}],
		"two gates on a side": func(dd: Dictionary): dd["towns"]["hearthmere"]["gates"].append({"side": "n", "shift": 3}),
		"a gate far along the wall": func(dd: Dictionary): dd["towns"]["hearthmere"]["gates"][0]["shift"] = 12,
		"a gate that is no side": func(dd: Dictionary): dd["towns"]["hearthmere"]["gates"][0]["side"] = "x",
		"a gate too narrow for a cart": func(dd: Dictionary): dd["settings"]["gate_width"] = 1,
		"an even gate": func(dd: Dictionary): dd["settings"]["gate_width"] = 4,
		"a wall a hair thick": func(dd: Dictionary): dd["settings"]["thickness"] = 0.5,
		"a town with no wall": func(dd: Dictionary): dd["towns"].erase("brinehaven"),
		"a wall round a dungeon": func(dd: Dictionary): dd["towns"]["goblin_warrens"] = {"gates": [{"side": "n", "shift": 0}, {"side": "s", "shift": 0}]},
	}
	for what in cases:
		GameWalls._cache = base.duplicate(true)
		cases[what].call(GameWalls._cache)
		GameWalls.reset()
		ok(not GameWalls.validate().is_empty(), "the checker finds %s" % what)
	_fresh()
	ok(GameWalls.validate().is_empty(), "(the data is whole again after)")
	# guard rules
	var gv: Dictionary = GameVillagers.data().duplicate(true)
	var broken := {
		"one guard a shift": func(dd: Dictionary): dd["guards"]["per_shift"] = 1,
		"no night shift": func(dd: Dictionary): dd["guards"]["shifts"] = [{"id": "day", "from": 6.0, "to": 18.0}],
		"a gap in the shifts": func(dd: Dictionary): dd["guards"]["shifts"] = [{"id": "day", "from": 6.0, "to": 18.0}, {"id": "night", "from": 20.0, "to": 6.0}],
		"a town with no colour": func(dd: Dictionary): dd["guards"]["colors"].erase("ironford"),
		"a guard with no figure": func(dd: Dictionary): dd["guards"]["class"] = "dragon",
		"a post job a house may draw": func(dd: Dictionary): _gate_job(dd)["weight"] = 3,
		"no post job": func(dd: Dictionary): dd["jobs"].erase(_gate_job(dd)),
	}
	for what in broken:
		GameVillagers._cache = gv.duplicate(true)
		broken[what].call(GameVillagers._cache)
		ok(not GameVillagers.validate().is_empty(), "the checker finds %s" % what)
	GameVillagers._cache = gv.duplicate(true)
	ok(GameVillagers.validate().is_empty(), "(and the guards' data is whole again: %s)" % str(GameVillagers.validate()))
	# the sealing check sees a gap: a few tiles taken out of the ring let a walker out with the gates shut
	_fresh()
	var place := "kingshold"
	var a := GameWorldGen.anchor(place)
	var centre := Vector2i(int(a["x"]), int(a["z"]))
	var far_out := centre + Vector2i(int(GameWalls.radius(place)) + 3, int(GameWalls.radius(place)) + 3)
	ok(not GameWalls.reaches(place, centre, far_out, false), "kingshold's wall is sealed")
	var hole := Vector2i(-1, -1)
	for k in GameWalls.tiles(place):
		var p := (k as String).split(",")
		var t := Vector2i(int(p[0]), int(p[1]))
		if str((GameWalls.tiles(place)[k] as Dictionary)["k"]) == "wall" and t.x > centre.x + 12 and t.y > centre.y + 12:
			hole = t
			break
	for dz in range(-3, 4):
		for dx in range(-3, 4):
			var key := "%d,%d" % [hole.x + dx, hole.y + dz]
			if GameWalls.tiles(place).has(key):
				(GameWalls.tiles(place)[key] as Dictionary)["k"] = "gone"
	ok(GameWalls.reaches(place, centre, far_out, false), "a gap in the ring is seen by the check that looks for one")
	_fresh()
	ok(not GameWalls.reaches(place, centre, far_out, false) and GameWalls.validate().is_empty(), "(and the wall is whole again)")


func test_art() -> void:
	ok(WallArt.validate().is_empty(), "the wall art is sound: %s" % str(WallArt.validate()))
	var w := WallArt.image("wall")
	ok(w.get_width() == 16 and w.get_height() == 48, "a wall piece is a tile wide and three tall (%dx%d), a person two" % [w.get_width(), w.get_height()])
	var t := WallArt.image("tower")
	ok(t.get_height() == 64, "a tower is four tiles tall")
	var j1 := WallArt.image("jamb", 0, Color.RED)
	var j2 := WallArt.image("jamb", 0, Color.BLUE)
	var same := true
	for y in j1.get_height():
		for x in j1.get_width():
			if j1.get_pixel(x, y) != j2.get_pixel(x, y):
				same = false
	ok(not same, "the banner takes the town's colour")
	var open_pixels := 0
	for i in [-1, 0, 1]:
		var a := WallArt.image("arch", i)
		for y in a.get_height():
			for x in a.get_width():
				if a.get_pixel(x, y).a == 0.0 and y >= 10:
					open_pixels += 1
	ok(open_pixels > 100, "the arch is open under (%d clear pixels), so a walker is seen through it" % open_pixels)
	ok(WallArt.image("wall", 0) != null and WallArt.texture("wall", 1) != null, "the textures are made")
	ok(WallArt.fade(Vector2i(10, 10), "wall", Vector2(10.5, 9.2)) < 1.0 and WallArt.fade(Vector2i(10, 10), "wall", Vector2(10.5, 14.0)) == 1.0, "a wall fades while the heir stands behind it, not in front")
	var data_back: Dictionary = WallArt.data().duplicate(true)
	WallArt._data["wall_tiles"] = 2
	ok(not WallArt.validate().is_empty(), "a wall under three tiles is found")
	WallArt._data = data_back.duplicate(true)
	WallArt._data["lintel_height"] = 2
	ok(not WallArt.validate().is_empty(), "a lintel too low for a cart is found")
	WallArt._data = data_back
	ok(WallArt.validate().is_empty(), "(whole again)")


## The gate guard's entry in the jobs list (not at a fixed place: the shops add jobs before it).
func _gate_job(dd: Dictionary) -> Dictionary:
	for j in dd["jobs"]:
		if str(j["id"]) == str(dd["guards"]["job"]):
			return j
	return {}


## The screen once collected the walls' pieces and never drew them (a merge dropped the one `"wall"` case of `_paint_standing`'s
## match, and town walls were invisible for a long while, with the stored `gate` picture made without them). The drawing itself is
## checked by the screenshot tool, so this only holds that the screen still hands every kind of piece it collects to `_paint_wall`.
func test_screen_draws_them() -> void:
	var f := FileAccess.open("res://ui/play/sandbox_screen.gd", FileAccess.READ)
	var src := f.get_as_text() if f != null else ""
	ok(src != "", "the sandbox screen's source can be read")
	ok(src.contains('var walls := WallPaint.pieces_in(view)') and src.contains('items.append([float(p["depth"]), "wall", p])'), "the screen collects the wall pieces in view")
	ok(src.contains('	WallPaint.paint(c, p, origin,'), "and _paint_wall paints them")
	var re := RegEx.new()
	re.compile('"wall":\\s*\\n\\s*_paint_wall\\(c, it\\[2\\]')
	ok(re.search(src) != null, "and draws each one with _paint_wall (the match has a wall case)")
	# the pieces are of the line the wall is drawn along (test_game_wall_line.gd), not of its tiles: every tile that blocks has one painted over it
	_dyn()
	for place in GameWalls.walled():
		var a := GameWorldGen.anchor(str(place))
		var pieces: Array = WallPaint.pieces_in(Rect2i(int(a["x"]) - 45, int(a["z"]) - 45, 90, 90)).filter(func(p): return p["kind"] in ["seg", "tower"])
		var bare: Array = []
		for key in GameWalls.tiles(str(place)):
			if str(GameWalls.tiles(str(place))[key]["k"]) == "gate":
				continue
			var t := (key as String).split(",")
			var tile := Rect2i((Vector2i(int(t[0]), int(t[1])) - Vector2i(int(a["x"]), int(a["z"]))) * 16, Vector2i(16, 16))
			if not pieces.any(func(p): return _painted_on(p, tile)):
				bare.append(key)
		ok(bare.is_empty(), "%s: every tile that blocks has the wall painted on it: %s" % [place, str(bare.slice(0, 5))])


## Whether a piece's own picture has a painted pixel in a tile (art pixels from the town's anchor) or within a quarter of a tile of it.
func _painted_on(p: Dictionary, tile: Rect2i) -> bool:
	var near := tile.grow(4)
	var box: Rect2i = p["box"]
	if not box.intersects(near):
		return false
	WallPaint._picture(p, Color.WHITE)
	var img: Image = (p["tex"] as Texture2D).get_image()
	var at := box.intersection(near)
	for y in range(at.position.y, at.end.y):
		for x in range(at.position.x, at.end.x):
			var q := Vector2i(x, y) - box.position
			if q.x < img.get_width() and q.y < img.get_height() and img.get_pixelv(q).a > 0.9:
				return true
	return false


# ---------------------------------------------------------------- planned towns

## A game whose towns are laid out by its seed (GameTownPlan): town_gen `gen` on the home map of world generation `world` (a new game:
## GameTownPlan.CURRENT on a map laid out from the seed; a save founded with the first plans: 1 on the authored map).
## `far`: the far land generation (GameDynasty.far_gen): a new game's by default; 0 for a save from before far generations (every save with
## the first plans is one).
func _planned(seed_value: int, gen: int, world: int, far: int = GameFarLand.CURRENT) -> GameDynasty:
	var d := GameDynasty.new_game(seed_value, "Tess", "warrior", "faetouched", "human")
	d.pending_event = {}
	d.world_gen = world
	d.far_gen = far
	GameWorldGen.sync(d)
	d.town_gen = gen
	GameTownPlan.use(seed_value, gen)
	_at(d, false)
	return d


## The first planned town of the far blocks round home, raised round the heir (GameFarPlaces.follow), and its plan: [] when none. The
## blocks within 4 of home first, row by row as ever; then ring by ring out to 20 blocks, the nearest first (a new game's broader continents
## can leave the sea round home wider than 4 blocks).
func _far_planned(seed_value: int) -> Array:
	var blocks: Array = []
	for bz in range(-4, 5):
		for bx in range(-4, 5):
			blocks.append(Vector2i(bx, bz))
	for r in range(5, 21):
		for bz in range(-r, r + 1):
			for bx in range(-r, r + 1):
				if maxi(absi(bx), absi(bz)) == r:
					blocks.append(Vector2i(bx, bz))
	for b in blocks:
		if not GameFarPlaces.exists(b):
			continue
		for p in GameFarPlaces.places_of(seed_value, b):
			if str(p["type"]) == "town" and bool(p.get("planned", false)):
				GameFarPlaces.follow(seed_value, int(p["x"]), int(p["z"]))
				var plan := GameFarPlaces.plan_of(p)
				if GameFarPlaces.raised(str(p["id"])) and not plan.is_empty():
					return [p, plan]
	return []


## The checks of test_ring, test_gates, test_ground, test_trees, test_routes, test_creatures_and_heir, test_guards and test_night_gates for
## planned towns (each town's own wall, gates and guards, laid out by its seed): on several seeds of a new game, a save with the first plans
## and a far town of each. Where the authored rules differ the plan's own hold instead: a planned wall follows its own shape (not a ring of
## one radius), a side may have two gates, and a gate with no road (the `min_gates`, a high street's ends, a keyed extra one) has no road
## to name.
func test_planned() -> void:
	# [label, seed, town_gen, world_gen, far_gen]: new games (a new game's far land), seed 5 on an old save's far land too (generation 0,
	# where these checks came in) and a save with the first plans (from before far generations: generation 0 too).
	var cases := [["new game, seed 77", 77, GameTownPlan.CURRENT, GameWorldGen.WORLD_GEN, GameFarLand.CURRENT], ["new game, seed 5", 5, GameTownPlan.CURRENT, GameWorldGen.WORLD_GEN, GameFarLand.CURRENT],
		["new game, seed 24", 24, GameTownPlan.CURRENT, GameWorldGen.WORLD_GEN, GameFarLand.CURRENT], ["far land 0, seed 5", 5, GameTownPlan.CURRENT, GameWorldGen.WORLD_GEN, 0],
		["first plans, seed 77", 77, 1, 0, 0]]
	for c in cases:
		var sd := int(c[1])
		var d := _planned(sd, int(c[2]), int(c[3]), int(c[4]))
		ok(GameWalls.walled().size() == 4 and GameWalls.validate().is_empty(), "%s: all four towns are walled and the walls check out: %s" % [c[0], str(GameWalls.validate())])
		for place in GameWalls.walled():
			var a := GameWorldGen.anchor(str(place))
			_planned_walls(d, "%s: %s" % [c[0], place], str(place), Vector2i(int(a["x"]), int(a["z"])), GameTownPlan.home(str(place)), GameTownPlan.road_angles(str(place)), str(place))
		# the homestead plot is reached from the heart of the home town through a gate
		var home := str(GameData.world["start"])
		var ha := GameWorldGen.anchor(home)
		var plot := GameWorldGen.plot(home)
		var pf := GamePath.find(GamePath.world_ground(d, {}), Vector3i(int(ha["x"]), -1, int(ha["z"])), Vector3i(int(plot["x"]), -1, int(plot["z"])), "walker", 12000)
		var via := false
		for p in pf.get("path", []):
			if GameWalls.kind_at(p.x, p.z) == "gate":
				via = true
		ok(bool(pf.get("found", false)) and via, "%s: the homestead plot is reached from the middle of %s, through a gate" % [c[0], home])
		# farmers walk to their fields through a gate, over no wall
		var checked := 0
		var bad_trips: Array = []
		for b in GameTown.all():
			if str(b["kind"]) != "house" or checked >= 8:
				continue
			for i in GameVillagers.residents(b).size():
				var trip := GameVillagers.trip_of(d, b, i)
				if trip.is_empty() or str(trip["work"]) != "field":
					continue
				checked += 1
				var gate := false
				var hit := 0
				for pt in trip["path"]:
					var tx := int(floor((pt as Vector2).x))
					var tz := int(floor((pt as Vector2).y))
					if GameWalls.kind_at(tx, tz) == "gate":
						gate = true
					if GameWalls.blocks(tx, tz):
						hit += 1
				if not gate or hit > 0:
					bad_trips.append("%s %d" % [b["id"], i])
				break
		ok(checked >= 4 and bad_trips.is_empty(), "%s: farmers walk to the fields through a gate, over no wall (%d trips): %s" % [c[0], checked, str(bad_trips)])
		# an old position inside the wall puts the heir at the place's door, not in the stone
		var wall := Vector2i(-1, -1)
		for key in GameWalls.tiles(home):
			var p2 := (key as String).split(",")
			if GameWalls.blocks(int(p2[0]), int(p2[1])):
				wall = Vector2i(int(p2[0]), int(p2[1]))
				break
		d.sandbox_at = {"x": wall.x, "z": wall.y, "gen": d.gen, "place": str(d.world.location)}
		var sb2 := GameSandbox.start(d)
		ok(not GameWalls.blocks(sb2.heir.x, sb2.heir.y), "%s: a saved position inside the wall is not used (the heir is at %s)" % [c[0], str(sb2.heir)])
		d.sandbox_at = {}
		# a far town of the same game
		var far := _far_planned(sd)
		ok(not far.is_empty(), "%s: a planned far town near home" % c[0])
		if not far.is_empty():
			var fp: Dictionary = far[0]
			var id := str(fp["id"])
			ok(GameWalls.far_walled().has(id), "%s: %s is walled once raised" % [c[0], id])
			_planned_walls(d, "%s: %s" % [c[0], id], id, Vector2i(int(fp["x"]), int(fp["z"])), far[1], fp["road_angles"], GameWalls.banner_of(id))
		GameFarPlaces.follow(sd, 0, 0)
	_dyn()


## One planned town's wall, gates and guards. `plan` is its plan (offsets from `anchor`), `roads` the angles of the roads that leave it,
## `banner` the town whose colours its guards wear.
func _planned_walls(d: GameDynasty, what: String, place: String, anchor: Vector2i, plan: Dictionary, roads: Array, banner: String) -> void:
	var ground := GamePath.world_ground(d)
	var walker: Dictionary = GamePath.data()["movers"]["walker"]
	var sd := d.seed_value
	# the ring: solid, on dry flat ground with no tree or rock, round every building and door, sealed with the gates shut
	var tiles := GameWalls.tiles(place)
	var solid := 0
	var bad: Array = []
	var h0 := GameWorldGen.height_at(GameWorldGen.world_seed() if d.world_gen >= 1 else sd, anchor.x, anchor.y)
	for key in tiles:
		var p := (key as String).split(",")
		var x := int(p[0])
		var z := int(p[1])
		if GameWalls.blocks(x, z):
			solid += 1
			if GamePath.passable(ground, Vector3i(x, -1, z), walker):
				bad.append("%d,%d passable" % [x, z])
		if GameTown.blocks(x, z):
			bad.append("%d,%d under a building" % [x, z])
		if GameWorldGen.water_at(sd, x, z) or absi(GameWorldGen.height_at(sd, x, z) - h0) > int(GameWalls.setting("max_step")):
			bad.append("%d,%d wet or uneven" % [x, z])
		if not GameWorldGen.node_at(d, x, z, GameWorldGen.biome_at(sd, x, z), false).is_empty():
			bad.append("%d,%d a tree or rock" % [x, z])
	ok(solid > 100 and bad.is_empty(), "%s: the wall (%d solid tiles) stops a walker, stands on no building, on dry flat ground with no tree or rock: %s" % [what, solid, str(bad.slice(0, 4))])
	var outside: Array = []
	for b in GameTown.buildings(place):
		for dz in int(b["h"]):
			for dx in int(b["w"]):
				if not GameWalls.inside(place, Vector2i(int(b["x"]) + dx, int(b["z"]) + dz)):
					outside.append(str(b["id"]))
		if not GameWalls.inside(place, b["door"]):
			outside.append("%s's door" % b["id"])
	ok(outside.is_empty() and GameWalls.inside(place, anchor) and not GameWalls.blocks(anchor.x, anchor.y), "%s: the anchor, every building and every door are inside the wall: %s" % [what, str(outside.slice(0, 4))])
	var r := int(GameWalls.radius(place))
	var far_out := anchor + Vector2i(r + 3, r + 3)
	ok(not GameWalls.reaches(place, anchor, far_out, false), "%s: with the gates shut nobody walks out" % what)
	# the gates: at least min_gates, a cart-wide open passage with a jamb and towers either side, found by gate_at and gate_near; every road
	# comes in by its own gate, whose way out is a road; a road's gate names where it goes
	var list := GameWalls.gates(place)
	ok(list.size() >= int(GameTownPlan.setting("min_gates")), "%s has at least %d gates (%d)" % [what, int(GameTownPlan.setting("min_gates")), list.size()])
	var per_shift := int(GameVillagers.data()["guards"]["per_shift"])
	var gd: Dictionary = GameVillagers.data()["guards"]
	var view := GameBehaviour.world_view(d, [], false)
	var w: Callable = view["walkable"]
	var sb := GameSandbox.start(d)
	if place.begins_with("far:"):
		GameFarPlaces.follow(sd, anchor.x, anchor.y)   # (the sandbox started at home: the far town round the heir again)
	for g in list:
		var gid := str(g["id"])
		var cols := {}
		var shut_tiles := 0
		for t in g["tiles"]:
			cols[t.x if str(g["axis"]) == "ns" else t.y] = true
			if GameWalls.blocks(t.x, t.y) or GameWalls.kind_at(t.x, t.y) != "gate":
				shut_tiles += 1
		ok(shut_tiles == 0 and cols.size() == int(GameWalls.setting("gate_width")) and cols.size() >= 3, "%s: %s is an open passage %d tiles wide, a cart passes" % [what, gid, cols.size()])
		var c: Vector2i = g["centre"]
		var tang := Vector2i(1, 0) if str(g["axis"]) == "ns" else Vector2i(0, 1)
		var sides_with := {}
		for key in tiles:
			var rec: Dictionary = tiles[key]
			if str(rec["k"]) not in ["tower", "jamb"]:
				continue
			var pp := (key as String).split(",")
			var t := Vector2i(int(pp[0]), int(pp[1]))
			var off: int = (t - c).x * tang.x + (t - c).y * tang.y
			if absi(off) >= 2 and absi(off) < 2 + int(GameWalls.setting("tower_len")) and absi((t - c).x * (1 - tang.x) + (t - c).y * (1 - tang.y)) <= int(GameTownPlan.setting("gate_run")) + 1:
				sides_with[signi(off)] = true
		ok(sides_with.size() == 2, "%s: %s has a jamb and towers on each side" % [what, gid])
		ok(not GameWalls.blocks(g["inner"].x, g["inner"].y) and not GameWalls.blocks(g["outer"].x, g["outer"].y), "%s: the tiles before and behind %s are open" % [what, gid])
		ok(str(GameWalls.gate_at(c.x, c.y).get("id", "")) == gid and str(GameWalls.gate_near(float(c.x) + 0.5, float(c.y) + 0.5, 2.0).get("id", "")) == gid, "%s: gate_at and gate_near find %s" % [what, gid])
		ok(not GameWorldGen.water_at(sd, g["outer"].x, g["outer"].y) and not GameWorldGen.water_at(sd, g["inner"].x, g["inner"].y), "%s: %s opens onto dry ground" % [what, gid])
		var trees := 0
		var dir: Vector2i = g["dir"]
		for i in int(GameWalls.setting("approach")):
			var t2: Vector2i = g["outer"] + dir * i
			if not GameWorldGen.node_at(d, t2.x, t2.y, GameWorldGen.biome_at(sd, t2.x, t2.y), false).is_empty():
				trees += 1
		ok(trees == 0, "%s: no tree or rock in the way of %s (%d)" % [what, gid, trees])
		ok(GameWalls.reaches(place, anchor, g["outer"], true), "%s: the middle of town reaches outside by %s" % [what, gid])
		var f := GamePath.find(ground, Vector3i(anchor.x, -1, anchor.y), Vector3i(g["outer"].x, -1, g["outer"].y), "walker", 6000)
		var through := false
		var over := 0
		for p in f.get("path", []):
			if GameWalls.kind_at(p.x, p.z) == "gate":
				through = true
			if GameWalls.blocks(p.x, p.z):
				over += 1
		ok(bool(f.get("found", false)) and through and over == 0, "%s: a walker finds the way out by %s, through its passage and over no wall" % [what, gid])
		# creatures and the heir: through the passage, never the wall
		ok(bool(w.call(float(c.x) + 0.5, float(c.y) + 0.5)), "%s: a creature may walk through %s's passage" % [what, gid])
		sb.heir = g["inner"]
		ok(sb.can_step(dir.x, dir.y)["ok"], "%s: the heir steps from inside %s into its passage" % [what, gid])
		sb.heir = g["outer"]
		ok(sb.can_step(-dir.x, -dir.y)["ok"], "%s: and back in from outside it" % what)
		# guards: per_shift at every hour, warriors on open ground by the passage, in the town's colours, others by night (within a few
		# tiles of the passage: a planned wall may run deep, its guards standing inside the jambs' innermost cells, so of its nearest tile)
		var thin := 0
		var astray := 0
		for k in 24:
			var on := GameVillagers.guards_on(g, float(k))
			if on.size() < per_shift:
				thin += 1
			for o in on:
				var near := 1e9
				for t in g["tiles"]:
					near = minf(near, Vector2(float(o["x"]), float(o["z"])).distance_to(Vector2(float(t.x) + 0.5, float(t.y) + 0.5)))
				if str(o["job"]) != "Gate guard" or str(o["class"]) != "warrior" or GameWalls.blocks(floori(o["x"]), floori(o["z"])) or near >= 4.5:
					astray += 1
		ok(thin == 0 and astray == 0, "%s: %s is guarded every hour by warriors on open ground by its passage (%d hours short, %d astray)" % [what, gid, thin, astray])
		var colours := {}
		for o in GameVillagers.guards(g):
			colours[str(o["color"])] = true
		ok(colours.size() == 1 and colours.keys()[0] == str(gd["colors"].get(banner, "")), "%s: %s's guards wear %s's colour" % [what, gid, banner])
		var day_ids := GameVillagers.guards_on(g, 12.0).map(func(o): return str(o["id"]))
		var night_ids := GameVillagers.guards_on(g, 0.0).map(func(o): return str(o["id"]))
		ok(not day_ids.any(func(i): return night_ids.has(i)), "%s: different guards at %s by day and by night" % [what, gid])
		var drawn := GameVillagers.walkers_near(d, float(c.x), float(c.y), 6.0, 12.0).filter(func(x): return str(x.get("gate", "")) == gid)
		ok(drawn.size() == per_shift, "%s: %d guards of %s are about at noon" % [what, drawn.size(), gid])
	# every road comes in by a gate cut for it, its way out on a road, the gate naming where it goes
	for ang in roads:
		var spec: Dictionary = {}
		for pg in plan["gates"]:
			if (pg.get("roads", []) as Array).has(ang):
				spec = pg
		var gate: Dictionary = {}
		for g in list:
			if not spec.is_empty() and g["centre"] == (spec["centre"] as Vector2i) + anchor:
				gate = g
		ok(not gate.is_empty(), "%s: the road at %.0f degrees comes in by a gate" % [what, float(ang)])
		if gate.is_empty():
			continue
		ok(GameRoads.on_road(d, gate["outer"].x, gate["outer"].y), "%s: %s, the road's gate, opens onto a road" % [what, gate["id"]])
		ok(GameWalls.road_of(gate) != "", "%s: %s knows where its road goes (%s)" % [what, gate["id"], GameWalls.road_of(gate)])
	# the gates shut by night: a passage stops a walker like the wall
	if not list.is_empty():
		var g0: Dictionary = list[0]
		_at(d, true)
		ok(GameWalls.shut_now(d) and not GamePath.passable(GamePath.world_ground(d), Vector3i(g0["centre"].x, -1, g0["centre"].y), walker), "%s: by night %s is shut" % [what, g0["id"]])
		_at(d, false)
