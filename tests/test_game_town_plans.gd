## The towns of a new game, laid out from the seed (core/game/game_town_plan.gd, data/world/town_plans.json): every town, the home map's
## four and the far ones, has a wall with gates where its roads come in, guards at every gate and its own street pattern; the layouts
## differ from seed to seed and from town to town and are the same every time for one seed; on many seeds every service stands, every
## door and gate can be walked to from the square, the wall is closed but for its gates, and nothing spawns inside or just outside it;
## a city is bigger than a town; and an old save (no town_gen) keeps the authored towns exactly as before.
## Run: godot --headless --path . -s res://tests/test_game_town_plans.gd
extends SceneTree

## The authored towns (buildings, walls and gates of the home map) as every game had them before town plans, worked out by `_digest` on
## the main branch before town plans came in. An old save must load these and nothing else.
const LEGACY_DIGEST := "3e5744de58cca8a06dea1332c08bc8a4"
const SEEDS := 50
const FAR_BLOCKS := [Vector2i(3, 0), Vector2i(-2, 3), Vector2i(1, -4)]   # (blocks of the far world a few blocks from home: the home map's own neighbours are mostly sea)

var fails := 0
var checks := 0
# The far land generation the games here are made on (GameDynasty.far_gen). 0, an old save's far land, for everything pinned: the far
# blocks and towns named here and the PLAN_DIGESTS were taken on it (and every town_gen 1 save has it). The far-town checks run again on a
# new game's (GameFarLand.CURRENT: broader continents, so the blocks round home are mostly sea: `_town_blocks` finds blocks with towns).
var far_gen := 0


func ok(cond: bool, what: String) -> bool:
	checks += 1
	if not cond:
		fails += 1
		print("FAIL: ", what)
	return cond


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	GameData.load_all()
	test_data()
	test_data_gaps()
	test_old_save()
	test_save_field()
	test_stable()
	test_home_towns()
	test_far_towns()
	test_far_loaded()
	test_far_lazy()
	test_dry_gates()
	test_min_gates_by_water()
	test_no_plan_mast()
	test_generations_saved()
	test_squares()
	test_generations_pinned()
	# The far towns again on a new game's far land (broader continents, land bridges).
	far_gen = GameFarLand.CURRENT
	_dyn(5)
	test_far_towns()
	test_far_loaded()
	far_gen = 0
	_dyn(5)
	print("town plans tests: %d checks, %d failures" % [checks, fails])
	quit(1 if fails > 0 else 0)


func _dyn(seed_value: int) -> GameDynasty:
	var d := GameDynasty.new_game(seed_value, "Tess", "warrior", "faetouched", "human")
	d.pending_event = {}
	d.far_gen = far_gen
	GameWorldGen.sync(d)
	return d


## The far blocks the far-town checks look in for a seed: FAR_BLOCKS on an old save's far land; on a new game's, the first three blocks
## holding a town, rows of 40 blocks east from (-20, -20).
func _town_blocks(seed_value: int) -> Array:
	if far_gen == 0:
		return FAR_BLOCKS
	var out: Array = []
	for i in 1600:
		var b := Vector2i(-20 + i % 40, -20 + i / 40)
		if GameFarPlaces.exists(b) and GameFarPlaces.places_of(seed_value, b).any(func(p): return str(p["type"]) == "town"):
			out.append(b)
			if out.size() >= 3:
				break
	return out


## The home map's towns as they stand now: every building, every wall tile and every gate.
func _digest() -> String:
	var parts: Array = []
	for b in GameTown.all():
		parts.append("%s|%d|%d|%d|%d|%d|%d" % [b["id"], int(b["x"]), int(b["z"]), int(b["w"]), int(b["h"]), int(b["door"].x), int(b["door"].y)])
	var places: Array = GameWalls.walled()
	places.sort()
	for place in places:
		var keys: Array = GameWalls.tiles(str(place)).keys()
		keys.sort()
		parts.append("%s:%s" % [place, ";".join(keys)])
		for g in GameWalls.gates(str(place)):
			parts.append("%s|%s|%s|%s" % [g["id"], g["centre"], g["inner"], g["outer"]])
	return "\n".join(parts).md5_text()


## Up to `most` planned far towns of a seed, from the blocks round home.
func _far_towns(seed_value: int, most: int) -> Array:
	var out: Array = []
	for bz in range(-4, 5):
		for bx in range(-4, 5):
			var b := Vector2i(bx, bz)
			if out.size() >= most or not GameFarPlaces.exists(b):
				continue
			for p in GameFarPlaces.places_of(seed_value, b):
				if str(p["type"]) == "town" and bool(p.get("planned", false)) and out.size() < most:
					out.append(p)
	return out


func test_data() -> void:
	var bad := GameTownPlan.validate()
	ok(bad.is_empty(), "the town plans' data is sound: %s" % str(bad))
	ok(GameTownPlan.CURRENT >= 1, "town plans have a generation")


## A town_plans.json (a mod's, say) that drops or garbles a number the plan reads gives check_data a clean problem naming it, never a
## script error in a new game: the settings, every street pattern's and wall shape's own numbers, the kinds and the mast spots.
func test_data_gaps() -> void:
	var good: Dictionary = GameTownPlan.data().duplicate(true)
	var cases := [
		["settings", "wall_lane", null], ["settings", "alley", null], ["settings", "gate_run", null], ["settings", "dry_reach", null],
		["settings", "wall_lane", "wide"], ["settings", "house_w", 4], ["settings", "mast_spots", null], ["settings", "mast_spots", [[3]]],
		["settings", "mast_spots", [[40, 40]]], ["settings", "mast_spots", [[0, -1]]],
		["styles.grid", "rows", null], ["styles.grid", "plaza", [3, 3]], ["styles.radial", "spokes", null], ["styles.high_street", "width", null],
		["styles.hill_ring", "ring1", "far"], ["styles", "maze", {"weight": 1}],
		["shapes.square", "power", null], ["shapes.round", "wobble", [1, 2]], ["shapes.oval", "ratio", null], ["shapes", "star", {"weight": 1}],
		["kinds", "gate", null], ["kinds", "plaza", "inn"], ["", "kinds", null],
	]
	for c in cases:
		var d: Dictionary = good.duplicate(true)
		var row: Dictionary = d
		for part in str(c[0]).split(".", false):
			row = row[part]
		if c[2] == null:
			row.erase(c[1])
		else:
			row[c[1]] = c[2]
		GameTownPlan._cache = d
		var bad: Array = GameTownPlan.validate()
		var named: bool = bad.any(func(m): return str(m).contains(str(c[1])) or (str(c[0]) != "" and str(m).contains(str(c[0]).get_slice(".", 1))))
		ok(not bad.is_empty() and named, "town_plans.json with %s.%s = %s is refused by name: %s" % [c[0], c[1], str(c[2]), str(bad)])
	GameTownPlan._cache = {}
	ok(GameTownPlan.validate().is_empty(), "the real town_plans.json is sound again after the broken copies")


## An old save (written before town plans: no town_gen) loads the authored towns, exactly as they were.
func test_old_save() -> void:
	var d := _dyn(77)
	ok(d.town_gen == GameTownPlan.CURRENT, "a new game lays its towns out (town_gen %d)" % d.town_gen)
	var planned := _digest()
	var dict := d.to_dict()
	ok(int(dict.get("town_gen", 0)) == GameTownPlan.CURRENT, "and its save says so")
	dict.erase("town_gen")
	dict.erase("world_gen")   # (nor where the places are: an old save keeps the authored home map too, GameWorldGen.use_world)
	var old := GameDynasty.from_dict(dict)
	ok(old.town_gen == 0 and not GameTownPlan.active(), "a save with no town_gen is an old one: the authored towns")
	var legacy := _digest()
	ok(legacy == LEGACY_DIGEST, "an old save's towns are the authored ones, unchanged (%s)" % legacy)
	ok(legacy != planned, "and a new game's are not those")
	ok(GameTown.buildings("hearthmere").size() > 0 and GameWalls.gates("hearthmere").size() == 4, "the old Hearthmere: its buildings and four gates")
	for sd in [3, 1234]:   # the authored towns are the same on every seed
		var o2 := GameDynasty.from_dict(_old_dict(sd))
		ok(o2.town_gen == 0 and _digest() == LEGACY_DIGEST, "seed %d: an old save has the authored towns too" % sd)
	# the far towns of an old save are the archetypes' copies, with no plan and no wall
	var far := _far_town(1234, 0)
	ok(not far.is_empty() and not far.get("planned", false), "an old save's far towns are the archetypes' copies (no plan)")
	# back to a new game: its own towns again
	var again := GameDynasty.from_dict(d.to_dict())
	ok(again.town_gen == GameTownPlan.CURRENT and _digest() == planned, "loading the new game again: its own towns, the same as before")


func _old_dict(sd: int) -> Dictionary:
	var dict := _dyn(sd).to_dict()
	dict.erase("town_gen")
	dict.erase("world_gen")
	return dict


## The saved field: written for a new game, clean from a corrupt value.
func test_save_field() -> void:
	var dict := _dyn(9).to_dict()
	for v in ["junk", -4, null, 2.5e9, NAN]:
		dict["town_gen"] = v
		var g := GameDynasty.from_dict(dict)
		ok(g.town_gen >= 0 and g.town_gen <= GameTownPlan.CURRENT, "a corrupt town_gen (%s) loads clean (%d)" % [str(v), g.town_gen])
	dict["town_gen"] = 99
	ok(GameDynasty.from_dict(dict).town_gen == GameTownPlan.CURRENT, "a town_gen from the future is the newest known")


## One seed: the same towns every time, however they were reached.
func test_stable() -> void:
	var place := "ironford"
	var services: Array = GameWorld.place(place).get("services", [])
	var a := GameTownPlan.make(41, place, GameTownPlan.road_angles(place), services, false, false)
	var b := GameTownPlan.make(41, place, GameTownPlan.road_angles(place), services, false, false)
	ok(var_to_str(a) == var_to_str(b), "a plan is a pure function of the seed and the town")
	_dyn(41)
	var first := _digest()
	_dyn(42)
	var other := _digest()
	_dyn(41)
	ok(_digest() == first, "seed 41 again after seed 42: the same towns")
	ok(other != first, "and seed 42's differ")


## The four home towns on many seeds: varied, and every one playable.
## Inside the wall by GameWalls.inside (a shut gate stops a walk outside it): the anchor and every door are, each gate's outer tile is not.
func _inside_check(label: String, place: String, anchor: Vector2i, gates: Array) -> void:
	var outs: Array = []
	for g in gates:
		if GameWalls.inside(place, g["outer"]) or not GameWalls.inside(place, g["inner"]):
			outs.append(g["id"])
	var doors := 0
	for b in GameTown.buildings(place):
		if not GameWalls.inside(place, b["door"]):
			doors += 1
	ok(GameWalls.inside(place, anchor) and outs.is_empty() and doors == 0, "%s: the anchor and every door are inside the wall, each gate's way out is not (%s, %d doors)" % [label, str(outs), doors])


func test_home_invariants_for(sd: int, sigs: Dictionary, styles: Dictionary, shapes: Dictionary) -> void:
	GameTownPlan.use(sd, GameTownPlan.CURRENT)
	var per_shift := int(GameVillagers.data()["guards"]["per_shift"])
	var radii := {}
	var seen_here := {}
	var biggest_house := 0
	for place in GameTown.towns():
		var p := GameTownPlan.home(str(place))
		if not ok(not p.is_empty() and bool(p["ok"]), "seed %d: %s has a plan with room for all its buildings" % [sd, place]):
			continue
		var probs := GameTownPlan.problems(p)
		ok(probs.is_empty(), "seed %d: %s: every door and gate is reached and the wall is whole: %s" % [sd, place, str(probs)])
		styles[str(p["style"])] = true
		shapes[str(p["shape"])] = true
		radii[place] = GameWalls.radius(str(place))
		# every service (and the family house at home) stands, and only one of each
		var kinds := {}
		for b in GameTown.buildings(str(place)):
			kinds[str(b["kind"])] = int(kinds.get(str(b["kind"]), 0)) + 1
		var missing: Array = []
		for sv in GameWorld.place(str(place)).get("services", []):
			if int(kinds.get(str(sv), 0)) != 1:
				missing.append(sv)
		ok(missing.is_empty(), "seed %d: %s has every service once (%s)" % [sd, place, str(missing)])
		if str(place) == str(GameData.world["start"]):
			ok(int(kinds.get("family", 0)) == 1, "seed %d: the family house stands at home" % sd)
		ok(int(kinds.get("house", 0)) >= 1, "seed %d: %s has houses (%d)" % [sd, place, int(kinds.get("house", 0))])
		for b in GameTown.buildings(str(place)):
			if str(b["kind"]) == "house":
				biggest_house = maxi(biggest_house, int(b["w"]) * int(b["h"]))
		# the gates: at least two, one for every road, each guarded day and night
		var gates := GameWalls.gates(str(place))
		ok(gates.size() >= int(GameTownPlan.setting("min_gates")), "seed %d: %s has %d gates" % [sd, place, gates.size()])
		var road_gates := 0
		for ang in GameTownPlan.road_angles(str(place)):
			for g in p["gates"]:
				if (g.get("roads", []) as Array).has(ang):
					road_gates += 1
					break
		ok(road_gates == GameTownPlan.road_angles(str(place)).size(), "seed %d: %s: every road comes in by a gate" % [sd, place])
		_gates_on_roads("seed %d: %s" % [sd, place], p, GameTownPlan.road_angles(str(place)))
		for g in gates:
			for hour in [3.0, 13.0, 21.5]:
				ok(GameVillagers.guards_on(g, hour).size() >= per_shift, "seed %d: %s is guarded at %.1f" % [sd, g["id"], hour])
		var a := GameWorldGen.anchor(str(place))
		_walk_check("seed %d: %s" % [sd, place], int(a["x"]), int(a["z"]), GameWalls.radius(str(place)), GameTown.buildings(str(place)), gates)
		_inside_check("seed %d: %s" % [sd, place], str(place), Vector2i(int(a["x"]), int(a["z"])), gates)
		var sig := "%s|%s|%d|%s" % [p["style"], p["shape"], gates.size(), str((p["buildings"] as Array).map(func(b): return b["door"]))]
		sigs[place] = (sigs.get(place, {}) as Dictionary)
		sigs[place][sig] = true
		seen_here[sig.md5_text()] = true
	ok(seen_here.size() == GameTown.towns().size(), "seed %d: each town has its own layout" % sd)
	var need := 0.0
	for m in GameVillagers.data()["monsters"]:
		need = maxf(need, GameVillagers.need_of(float(m["scale"])))
	ok(float(biggest_house) >= need, "seed %d: a house is big enough for the biggest monster (%d of %.0f tiles)" % [sd, biggest_house, need])
	if sd % 10 == 1:   # the data checks that read the towns as they stand, on a few of the seeds
		var bad: Array = GameVillagers.validate() + GameWalls.validate() + GameTown.validate()
		ok(bad.is_empty(), "seed %d: the villagers, walls and towns check out on the planned towns: %s" % [sd, str(bad)])
	for c in GameTownPlan.data()["settings"]["cities"]:
		for place in radii:
			if place != c:
				ok(float(radii[c]) > float(radii[place]), "seed %d: the city %s (%.1f) is bigger than %s (%.1f)" % [sd, c, radii[c], place, radii[place]])


## On the game's own tiles (GameWalls and GameTown as the walker meets them): from the square every door and every gate's outside is
## reached with the gates open; with them shut nothing past the wall is; and the ground inside and just outside spawns nothing.
func _walk_check(what: String, ax: int, az: int, r: float, buildings: Array, gates: Array) -> void:
	var box := int(ceil(r)) + 4
	for shut in [false, true]:
		var seen := {Vector2i(ax, az): true}
		var q: Array = [Vector2i(ax, az)]
		var escaped := false
		var head := 0
		while head < q.size():
			var c: Vector2i = q[head]
			head += 1
			for dv in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var nb: Vector2i = c + dv
				if seen.has(nb) or absi(nb.x - ax) > box or absi(nb.y - az) > box:
					continue
				if GameWalls.stops_reach(nb.x, nb.y, shut) or GameTown.blocks(nb.x, nb.y):
					continue
				seen[nb] = true
				q.append(nb)
				if Vector2(nb - Vector2i(ax, az)).length() > r + 1.5:
					escaped = true
		if shut:
			ok(not escaped, "%s: with the gates shut no one walks out" % what)
		else:
			var lost: Array = []
			for b in buildings:
				if not seen.has(b["door"]):
					lost.append(b["id"])
			ok(lost.is_empty(), "%s: every door is reached from the square (%s)" % [what, str(lost)])
			for g in gates:
				ok(seen.has(g["outer"]), "%s: %s is walked through" % [what, g["id"]])
				ok(GameSandbox.in_town((g["outer"] as Vector2i).x, (g["outer"] as Vector2i).y), "%s: nothing spawns at %s" % [what, g["id"]])
	ok(GameSandbox.in_town(ax + int(floor(r)), az) and GameSandbox.in_town(ax, az - int(floor(r))), "%s: nor at the wall" % what)


func test_home_towns() -> void:
	var sigs := {}
	var styles := {}
	var shapes := {}
	var t0 := Time.get_ticks_msec()
	for sd in range(1, SEEDS + 1):
		_dyn(sd)   # (a new game of that seed: what the game itself does)
		test_home_invariants_for(sd, sigs, styles, shapes)
	print("  %d seeds of home towns in %d ms" % [SEEDS, Time.get_ticks_msec() - t0])
	for place in sigs:
		ok((sigs[place] as Dictionary).size() == SEEDS, "%s is laid out differently on each of %d seeds (%d)" % [place, SEEDS, (sigs[place] as Dictionary).size()])
	ok(styles.size() == (GameTownPlan.data()["styles"] as Dictionary).size(), "every street pattern turns up (%s)" % str(styles.keys()))
	ok(shapes.size() == (GameTownPlan.data()["shapes"] as Dictionary).size(), "every wall shape turns up (%s)" % str(shapes.keys()))


## The first town of the blocks round the home map, made for a seed and town generation: {} when none.
func _far_town(sd: int, gen: int) -> Dictionary:
	for b in (FAR_BLOCKS + [Vector2i(2, 2), Vector2i(-3, 0), Vector2i(0, 3), Vector2i(4, -2)] if far_gen == 0 else _town_blocks(sd)):
		if not GameFarPlaces.exists(b):
			continue
		for p in GameFarPlaces._make(sd, b, gen)["places"]:
			if str(p["type"]) == "town":
				return p
	return {}


## The far towns of many seeds: each with a plan that has room for its services, reached and walled, a gate for each road.
func test_far_towns() -> void:
	var n := 0
	var styles := {}
	var cities := 0
	var keys := {}
	var t0 := Time.get_ticks_msec()
	for sd in range(1, SEEDS + 1):
		for b in _town_blocks(sd):
			if not GameFarPlaces.exists(b):
				continue
			var made := GameFarPlaces._make(sd, b, GameTownPlan.CURRENT)
			for p in made["places"]:
				if str(p["type"]) != "town":
					continue
				n += 1
				ok(p.get("planned", false) and not p.has("plan"), "seed %d: the far town %s is to be laid out, and its block made no plan" % [sd, p["id"]])
				var plan := GameFarPlaces.make_plan(sd, p)
				if not ok(not plan.is_empty(), "seed %d: the far town %s is laid out" % [sd, p["id"]]):
					continue
				ok(bool(plan["ok"]) and GameTownPlan.problems(plan).is_empty(), "seed %d: %s: room for its services, every door and gate reached, the wall whole" % [sd, p["id"]])
				_gates_on_roads("seed %d: %s" % [sd, p["id"]], plan, GameTownPlan.angles_from(float(p["x"]), float(p["z"]), made["roads"]))
				var m := GameTownPlan.far_mast(sd, str(p["id"]))
				var streets := {}
				for t in plan["streets"]:
					streets[t] = true
				ok(streets.has(m) and streets.has(m + Vector2i(0, 1)), "seed %d: %s's mast %s and the tile beside it are on the square" % [sd, p["id"], m])
				var kinds := (plan["buildings"] as Array).map(func(bd): return str(bd["kind"]))
				for sv in p["services"]:
					ok(kinds.has(str(sv)), "seed %d: %s has its %s" % [sd, p["id"], sv])
				ok((plan["gates"] as Array).size() >= 2, "seed %d: %s has gates" % [sd, p["id"]])
				var roads := GameTownPlan.angles_from(float(p["x"]), float(p["z"]), made["roads"])
				for ang in roads:
					var found := false
					for g in plan["gates"]:
						if (g.get("roads", []) as Array).has(ang):
							found = true
							ok(str(g.get("road", "")) != "", "seed %d: %s's gate %s knows where its road goes" % [sd, p["id"], g["side"]])
					ok(found, "seed %d: %s: the road at %.0f degrees comes in by a gate" % [sd, p["id"], ang])
				styles[str(plan["style"])] = true
				keys[str([plan["style"], plan["shape"], plan["buildings"].map(func(bd): return bd["door"])]).md5_text()] = true
				if bool(p["city"]):
					cities += 1
					ok(float(plan["radius"]) >= float(GameTownPlan.setting("radius")["city"][0]) - 1.0, "seed %d: the city %s is big" % [sd, p["id"]])
	print("  %d far towns in %d ms (far land generation %d)" % [n, Time.get_ticks_msec() - t0, far_gen])
	ok(n >= SEEDS, "many far towns were tried (%d)" % n)
	ok(keys.size() == n, "every far town has its own layout (%d of %d)" % [keys.size(), n])
	ok(styles.size() == (GameTownPlan.data()["styles"] as Dictionary).size(), "far towns take every street pattern (%s)" % str(styles.keys()))
	ok(cities > 0 and cities < n, "some far towns are cities (%d of %d)" % [cities, n])
	ok(not _far_town(7, 0).get("planned", false), "with no town plans (an old save) a far town keeps the archetype's layout")


## A far town streamed in round the heir: its wall, gates and guards stand, its buildings and doors, its mast on the street, no spawns.
func test_far_loaded() -> void:
	var d := _dyn(5)
	var town := _far_town(5, GameTownPlan.CURRENT)
	if not ok(not town.is_empty(), "a far town near the home map"):
		return
	var id := str(town["id"])
	GameFarPlaces.follow(5, int(town["x"]), int(town["z"]))
	ok(GameWalls.far_walled().has(id), "%s is walled once it is loaded" % id)
	var gates := GameWalls.gates(id)
	ok(gates.size() >= 2, "with its gates (%d)" % gates.size())
	var per_shift := int(GameVillagers.data()["guards"]["per_shift"])
	var near := GameVillagers.walkers_near(d, float(town["x"]), float(town["z"]), 60.0, 12.0)
	for g in gates:
		var on := GameVillagers.guards_on(g, 12.0)
		ok(on.size() >= per_shift, "%s is guarded" % g["id"])
		if not on.is_empty():
			ok(str(on[0]["color"]) == str(GameVillagers.data()["guards"]["colors"].get(GameWalls.banner_of(id), "")), "in the colours of %s" % GameWalls.banner_of(id))
		ok(near.any(func(w): return str(w["gate"]) == str(g["id"])), "and the guards are about")
		ok(GameSandbox.in_town((g["outer"] as Vector2i).x, (g["outer"] as Vector2i).y), "nothing spawns at %s" % g["id"])
		ok(GameWalls.stops_reach((g["outer"] as Vector2i).x, (g["outer"] as Vector2i).y, false) == false, "%s's way out is open" % g["id"])
	var kinds := {}
	for b in GameTown.buildings(id):
		kinds[str(b["kind"])] = true
	for sv in town["services"]:
		ok(kinds.has(str(sv)), "%s's %s stands" % [id, sv])
	_walk_check(id, int(town["x"]), int(town["z"]), GameWalls.radius(id), GameTown.buildings(id), gates)
	_inside_check(id, id, Vector2i(int(town["x"]), int(town["z"])), gates)
	var m := GameFarTravel.mast(id)
	ok(m != GameFarTravel.NONE and GameTown.street_at(m.x, m.y) and not GameTown.blocks(m.x, m.y) and GameWalls.kind_at(m.x, m.y) == "", "the mast of %s stands on its street (%s)" % [id, m])
	# trees keep off the town's ground, also past the anchor's flat
	var trees := 0
	for t in GameFarPlaces.make_plan(5, town)["rim"]:
		var c: Vector2i = t
		if not (GameWorldGen.tile(d, int(town["x"]) + c.x, int(town["z"]) + c.y)["node"] as Dictionary).is_empty():
			trees += 1
	ok(trees == 0, "no tree or rock inside %s's wall (%d)" % [id, trees])
	GameFarPlaces.follow(5, 0, 0)
	ok(not GameWalls.far_walled().has(id) and GameWalls.gates(id).is_empty(), "left behind, its wall is let go")


## Where a road's line from the anchor first meets the plan's wall (an offset), and the gate cut for it: the crossing must be within 3 tiles
## of that gate's middle (a road at any angle, a diagonal one too, comes in by its gate, not round the corner).
func _gates_on_roads(what: String, plan: Dictionary, angles: Array) -> void:
	for ang in angles:
		var dir := Vector2(cos(deg_to_rad(float(ang))), sin(deg_to_rad(float(ang))))
		var cross := Vector2i.ZERO
		var t := 0.0
		while t < float(plan["radius"]) + 4.0:
			var c := Vector2i(int(round(dir.x * t)), int(round(dir.y * t)))
			if (plan["wall"] as Dictionary).has(c):
				cross = c
				break
			t += 0.25
		var gate: Dictionary = {}
		for g in plan["gates"]:
			if (g.get("roads", []) as Array).has(ang):
				gate = g
		var dist := Vector2(gate.get("centre", Vector2i(9999, 9999)) - cross).length()
		ok(not gate.is_empty() and dist <= 3.0, "%s: the road at %.0f degrees meets the wall at %s, %.1f tiles from its gate's middle" % [what, float(ang), cross, dist])


## A far town is laid out only when its ground is needed: making its block makes no plan; loaded with the heir far off it stands unraised;
## the heir coming near raises it; the masts and beacons of many far towns are worked out with no plan and no block made.
func test_far_lazy() -> void:
	var d := _dyn(21)
	var town := {}
	var block := Vector2i.ZERO
	for b in FAR_BLOCKS + [Vector2i(2, 2), Vector2i(-3, 0), Vector2i(0, 3), Vector2i(4, -2)]:
		if not GameFarPlaces.exists(b):
			continue
		for p in GameFarPlaces.places_of(21, b):
			if str(p["type"]) == "town" and town.is_empty():
				town = p
				block = b
	if not ok(not town.is_empty(), "a far town of seed 21"):
		return
	var id := str(town["id"])
	var made := GameFarPlaces.plans_made
	var r := GameFarPlaces.block_rect(block)
	# load its block with the heir in a far corner of it, well past plan_near
	var far_tile := Vector2i.ZERO
	for c in [r.position + Vector2i(8, 8), Vector2i(r.end.x - 8, r.position.y + 8), Vector2i(r.position.x + 8, r.end.y - 8), r.end - Vector2i(8, 8)]:
		if Vector2(c - Vector2i(int(town["x"]), int(town["z"]))).length() > float(GameFarPlaces.setting("plan_near")) + 20.0:
			far_tile = c
			break
	GameFarPlaces.follow(21, far_tile.x, far_tile.y)
	GameFarPlaces.settle()
	ok(GameFarPlaces.loaded_places().any(func(p): return str(p["id"]) == id), "%s's block is loaded with the heir at %s" % [id, far_tile])
	ok(not GameFarPlaces.raised(id) and GameTown.far_buildings(id).is_empty() and not GameWalls.far_walled().has(id), "but the town is not laid out while the heir is far off")
	ok(GameFarPlaces.plans_made == made, "and no plan was made for it (%d)" % (GameFarPlaces.plans_made - made))
	var m := GameFarTravel.mast(id)
	ok(m == Vector2i(int(town["x"]), int(town["z"])) + GameTownPlan.far_mast(21, id) and GameFarPlaces.plans_made == made, "its mast is known without its plan (%s)" % m)
	# the heir walks up to it
	GameFarPlaces.follow(21, int(town["x"]) + int(GameFarPlaces.setting("plan_near")) - 2, int(town["z"]))
	ok(GameFarPlaces.raised(id) and GameWalls.far_walled().has(id) and GameTown.far_buildings(id).size() > 0, "within plan_near of it the town stands, walled")
	ok(GameFarPlaces.plans_made == made + 1, "with one plan made (%d)" % (GameFarPlaces.plans_made - made))
	ok(GameTown.street_at(m.x, m.y) and not GameTown.blocks(m.x, m.y) and GameWalls.kind_at(m.x, m.y) == "", "the mast worked out alone stands on the raised town's street")
	var arr: Array = GameAirship.setting("arrive")
	var land := m + Vector2i(int(arr[0]), int(arr[1]))
	ok(GameTown.street_at(land.x, land.y) and not GameTown.blocks(land.x, land.y), "and the heir is set down beside it on the street")
	# away again, and back: the plan is kept by the town, not made again
	GameFarPlaces.follow(21, 0, 0)
	ok(not GameWalls.far_walled().has(id), "left behind, it is let go")
	GameFarPlaces.follow(21, int(town["x"]), int(town["z"]))
	ok(GameFarPlaces.raised(id) and GameFarPlaces.plans_made == made + 1, "back again it stands from the plan kept (%d made)" % (GameFarPlaces.plans_made - made))
	# the beacons of many visited far towns, every block long let go: no block and no plan made
	for bz in range(-5, 6):
		for bx in range(-5, 6):
			var b := Vector2i(bx, bz)
			if GameFarPlaces.exists(b):
				for p in GameFarPlaces.places_of(21, b):
					if str(p["type"]) == "town":
						GameFarTravel.note(d, p, true)
	var want := {}
	for rec in d.far_known:
		if str(rec["type"]) == "town":
			want[str(rec["id"])] = Vector2i(int(rec["x"]), int(rec["z"])) + GameTownPlan.far_mast(21, str(rec["id"]))
	GameFarPlaces.reset()
	GameFarPlaces.follow(21, 300, 300)
	var blocks := GameFarPlaces.made
	var plans := GameFarPlaces.plans_made
	var t0 := Time.get_ticks_usec()
	var bs := GameFarTravel.beacons(d)
	var ms := float(Time.get_ticks_usec() - t0) / 1000.0
	ok(GameFarPlaces.made == blocks and GameFarPlaces.plans_made == plans, "the beacons of %d far towns are worked out with no block or plan made (%.1f ms)" % [want.size(), ms])
	var right := 0
	for bc in bs:
		if want.has(str(bc["id"])) and bc["tile"] == want[str(bc["id"])]:
			right += 1
	ok(want.size() >= 10 and right == want.size(), "and each is at its town's mast (%d of %d)" % [right, want.size()])
	# an old save's far towns stand as soon as their block is loaded, as before
	d.town_gen = 0
	GameTownPlan.use(21, 0)
	GameFarPlaces.follow(21, far_tile.x, far_tile.y)
	GameFarPlaces.settle()
	ok(GameTown.far_buildings(id).size() > 0 and not GameWalls.far_walled().has(id), "an old save's far town (the archetype's copy) stands once loaded, with no wall")
	ok(GameFarTravel.mast(id) == Vector2i(int(town["x"]), int(town["z"])) + Vector2i(int(GameFarTravel.setting("mast_offset")[0]), int(GameFarTravel.setting("mast_offset")[1])), "and its mast is where it always was")
	GameFarPlaces.follow(21, 0, 0)


## A far town's gate with no road never opens on water: on many seeds, every such gate of the far towns round home has dry ground for
## `dry_reach` tiles straight out of it, as GameWorldGen has the land with the town loaded (seed 8's far:1:-4:town:5 had one on a lake).
func test_dry_gates() -> void:
	var n := 0
	var bad: Array = []
	for sd in range(1, 21):
		_dyn(sd)
		for b in FAR_BLOCKS + [Vector2i(2, 2), Vector2i(-3, 0), Vector2i(0, 3), Vector2i(4, -2)]:
			if not GameFarPlaces.exists(b):
				continue
			for p in GameFarPlaces.places_of(sd, b):
				if str(p["type"]) != "town":
					continue
				GameFarPlaces.follow(sd, int(p["x"]), int(p["z"]))
				var at := Vector2i(int(p["x"]), int(p["z"]))
				for g in GameFarPlaces.plan_of(p).get("gates", []):
					if not (g["roads"] as Array).is_empty():
						continue
					n += 1
					var dv: Vector2i = g["dir"]
					var tang := Vector2i(1, 0) if dv.x == 0 else Vector2i(0, 1)
					for k in int(GameTownPlan.setting("dry_reach")) + 1:
						for o in [-1, 0, 1]:
							var c: Vector2i = at + (g["outer"] as Vector2i) + dv * k + tang * int(o)
							if GameWorldGen.water_at(sd, c.x, c.y):
								bad.append("seed %d %s gate %s at %s" % [sd, p["id"], g["side"], c])
	ok(n >= 20 and bad.is_empty(), "no far gate without a road opens on water (%d gates): %s" % [n, str(bad.slice(0, 6))])
	var d := _dyn(8)
	var town := {}
	for p in GameFarPlaces.places_of(8, Vector2i(1, -4)):
		if str(p["id"]) == "far:1:-4:town:5":
			town = p
	if ok(not town.is_empty(), "seed 8 has far:1:-4:town:5"):
		GameFarPlaces.follow(8, int(town["x"]), int(town["z"]))
		var wet := 0
		for g in GameWalls.gates("far:1:-4:town:5"):
			for k in int(GameTownPlan.setting("dry_reach")) + 1:
				var c2: Vector2i = (g["outer"] as Vector2i) + (g["dir"] as Vector2i) * k
				if GameWorldGen.water_at(d.seed_value, c2.x, c2.y):
					wet += 1
		ok(wet == 0, "seed 8: far:1:-4:town:5 has no gate opening on its lake (%d wet tiles)" % wet)
	GameFarPlaces.follow(8, 0, 0)


## A town by water keeps `min_gates`: with the land wet but for a ring just past the widest wall (so no side's middle has dry ground
## `dry_reach` out), the home towns and far towns, with their roads, one road or none, still get their gates, and each gate with no road
## has dry ground right outside it.
func test_min_gates_by_water() -> void:
	var want := int(GameTownPlan.setting("min_gates"))
	var ring := float(GameTownPlan.setting("max_radius")) + 3.0
	var dry := func(t: Vector2i) -> bool: return Vector2(t).length() < ring
	var towns: Array = []   # [key, roads, services, family, city]
	_dyn(3)
	for place in GameTown.towns():
		towns.append([str(place), GameTownPlan.road_angles(str(place)), GameWorld.place(str(place)).get("services", []), str(place) == str(GameData.world["start"]), GameTownPlan.is_city_home(str(place))])
	var homes := towns.size()
	for p in _far_towns(3, 6):
		towns.append([str(p["id"]), p["road_angles"], p["services"], false, bool(p["city"])])
	ok(homes >= 4 and towns.size() - homes >= 4, "home towns and far towns to try (%d and %d)" % [homes, towns.size() - homes])
	var n := 0
	var short: Array = []
	var wet: Array = []
	for sd in [3, 17, 40]:
		for tw in towns:
			for roads in [tw[1], (tw[1] as Array).slice(0, 1), []]:
				var plan := GameTownPlan.make(sd, str(tw[0]), roads, tw[2], bool(tw[3]), bool(tw[4]), [], dry)
				if not bool(plan["ok"]):
					continue
				n += 1
				if (plan["gates"] as Array).size() < want:
					short.append("%s s%d %d roads: %d gates" % [tw[0], sd, (roads as Array).size(), (plan["gates"] as Array).size()])
				for gt in plan["gates"]:
					if (gt["roads"] as Array).is_empty() and not bool(dry.call(gt["outer"])):
						wet.append("%s s%d %s" % [tw[0], sd, gt["outer"]])
	ok(n >= 30 and short.is_empty(), "every town by water has at least %d gates (%d plans): %s" % [want, n, str(short)])
	ok(wet.is_empty(), "and no gate with no road opens onto the water: %s" % str(wet))


## A far town no plan fits (never seen) keeps its archetype's layout; its mast, worked out alone (GameTownPlan.far_mast), and the tile the
## heir is set down on stand clear of that layout's buildings.
func test_no_plan_mast() -> void:
	_dyn(9)
	var arr: Array = GameAirship.setting("arrive")
	var n := 0
	var bad: Array = []
	for p in _far_towns(9, 12):
		GameFarPlaces._raise_town(p, {})
		var m := GameFarTravel.mast_at(9, str(p["id"]), int(p["x"]), int(p["z"]))
		for t: Vector2i in [m, m + Vector2i(int(arr[0]), int(arr[1]))]:
			n += 1
			if GameTown.blocks(t.x, t.y) or not GameTown.at(t.x, t.y).is_empty():
				bad.append("%s %s" % [p["id"], t])
		GameTown.remove_far(str(p["id"]))
	ok(n >= 16 and bad.is_empty(), "a far town with no plan has its mast and landing clear (%d tiles): %s" % [n, str(bad)])
	GameFarPlaces.reset()


# ---------------------------------------------------------------- the generations, pinned

## A plan as text, every key in order (the grid of a debug plan and the name a far gate's road leads to, text, left out): the layout itself.
func _canon(v: Variant) -> String:
	match typeof(v):
		TYPE_DICTIONARY:
			var ks: Array = (v as Dictionary).keys()
			ks.sort_custom(func(a, b): return str(a) < str(b))
			var parts: Array = []
			for k in ks:
				if str(k) in ["cells", "halo", "road"]:
					continue
				parts.append(str(k) + "=" + _canon(v[k]))
			return "{" + ",".join(parts) + "}"
		TYPE_ARRAY:
			return "[" + ",".join((v as Array).map(func(x): return _canon(x))) + "]"
		_:
			return var_to_str(v)


## Every layout a town plans' generation makes, as one digest: `make` on fixed roads and services (the plan alone, whatever the world),
## the home towns on the authored home map (as a town_gen 1 save has it) and, from generation 2, on the home map laid out from the seed (as
## a new game has it), and the far towns of a few blocks (their roads as GameFarPlaces lays them).
func _layouts(gen: int) -> Dictionary:
	var out := {}
	var parts: Array = []
	var services: Array = GameWorld.place("kingshold").get("services", [])
	for sd in [3, 41]:
		for c in [["pin_town", [0.0, 100.0, 215.0], false, false], ["pin_city", [45.0, 160.0, 290.0, 330.0], true, true], ["pin_lone", [], false, false]]:
			var reserve: Array = [] if gen < 2 else [Vector2i(3, -2), Vector2i(3, -1)]
			var dry := Callable() if gen < 2 else func(t: Vector2i) -> bool: return t.x < 24
			parts.append(_canon(GameTownPlan.make(sd, str(c[0]), c[1], services, bool(c[2]), bool(c[3]), reserve, dry, gen)))
	out["make"] = "\n".join(parts).md5_text()
	for world in ([0] if gen < 2 else [0, 1, 2]):   # (2 is 1's land with the roads cleared: the same layouts)
		parts = []
		for sd in [5, 77, 1234]:
			GameWorldGen.use_world(sd, world)
			GameTownPlan.use(sd, gen)
			for place in GameTown.towns():
				parts.append(str(place) + ":" + _canon(GameTownPlan.home(str(place))))
		out["home_w%d" % world] = "\n".join(parts).md5_text()
	# The far towns on an old save's far land (far generation 0, as every save before far generations has it, and the land "far" was
	# pinned on) and, from town_gen 2, on far generation 1's (`far_f1`: the first blocks there with towns, taken before generation 2 came in) and on
	# a new game's (`far_f2`: GameFarLand.CURRENT, generation 2: clean coasts).
	GameWorldGen.use_far(0)
	out["far"] = _far_layouts(gen, FAR_BLOCKS)
	if gen >= 2:
		var was := far_gen
		for g in [1, 2]:
			GameWorldGen.use_far(g)
			far_gen = g
			out["far_f%d" % g] = _far_layouts(gen, _town_blocks(77))
		far_gen = was
	GameWorldGen.use_far(far_gen)
	return out


func _far_layouts(gen: int, blocks: Array) -> String:
	var parts: Array = []
	for b in blocks:
		if not GameFarPlaces.exists(b):
			continue
		for p in GameFarPlaces._make(77, b, gen)["places"]:
			if str(p["type"]) == "town":
				parts.append(str(p["id"]) + ":" + _canon(GameFarPlaces.make_plan(77, p, gen)))
	return "\n".join(parts).md5_text()


## Each town plans' generation lays the towns out exactly as it did when it came in: a save keeps the towns it was founded with (houses the
## family built by a wall, a heir standing in a street, the doors of the interiors). The first (town_gen 1) as #292 laid them out (taken by
## running this digest on that code); the second (town_gen 2) as #297, #299 and #294 left them. A change to how a town is laid out (its wall,
## gates, streets, buildings or mast, or the roads a plan reads) fails here: it is a new generation (GameTownPlan.CURRENT, town_plans.json's
## `version`), the old one kept for its saves, and its digest pinned here from this suite's "PLAN DIGEST" lines; never a new digest for an
## old generation.
const PLAN_DIGESTS := {
	1: {"make": "23d1004101c005a22aa9f99b4661de1e", "home_w0": "24eea2a47101f72ef11ddff60f946f1a", "far": "f602a22435ebc779e411bd30b22b9d3b"},
	2: {"make": "9b828a46a3fb358a9219038d2df1bc7f", "home_w0": "c45c042d1c4028531527a93ac91fef20", "home_w1": "19edbc914cd25727b669081753fa937f", "home_w2": "19edbc914cd25727b669081753fa937f", "far": "4b165077c167c1194a3def8299ab99f1", "far_f1": "362c164df6add2817a8a70a573b00940", "far_f2": "362c164df6add2817a8a70a573b00940"},
	# 3 lays the towns out as 2 does (only the far land along the far roads differs, GameFarPlaces.ROADS_GEN): the same digests
	3: {"make": "9b828a46a3fb358a9219038d2df1bc7f", "home_w0": "c45c042d1c4028531527a93ac91fef20", "home_w1": "19edbc914cd25727b669081753fa937f", "home_w2": "19edbc914cd25727b669081753fa937f", "far": "4b165077c167c1194a3def8299ab99f1", "far_f1": "362c164df6add2817a8a70a573b00940", "far_f2": "362c164df6add2817a8a70a573b00940"},
	# 4: the wall shapes by `weight_4` (more square walls)
	4: {"make": "9b828a46a3fb358a9219038d2df1bc7f", "home_w0": "05558222207af4c3e400c8cf9580ff54", "home_w1": "02d5baf24cead2cbcab1622b57ac0a96", "home_w2": "02d5baf24cead2cbcab1622b57ac0a96", "far": "6808031eb560366b940899b21f380fad", "far_f1": "6f867977cc37393dc2b70c51b1bb7d86", "far_f2": "6f867977cc37393dc2b70c51b1bb7d86"},
}


## More of a new game's towns have square walls than a town_gen 3 game's had, and those that had one keep it or not by the same keyed draw.
func test_squares() -> void:
	var share := {}
	for gen in [3, 4]:
		var n := 0
		for sd in 40:
			for k in 5:
				var p := GameTownPlan.make(sd, "sq%d" % k, [10.0, 130.0, 250.0], [], false, false, [], Callable(), gen)
				if str(p["shape"]) == "square":
					n += 1
		share[gen] = float(n) / 200.0
	print("  square walls: %.0f%% of towns, %.0f%% before" % [share[4] * 100.0, share[3] * 100.0])
	ok(share[4] >= 0.25 and share[4] <= 0.5 and share[4] >= share[3] * 1.6, "about a third of towns are square (%.2f; %.2f before)" % [share[4], share[3]])


func test_generations_pinned() -> void:
	for gen in range(1, GameTownPlan.CURRENT + 1):
		ok(PLAN_DIGESTS.has(gen), "town_gen %d has its layouts pinned (a new generation pins its digest here)" % gen)
		if not PLAN_DIGESTS.has(gen):
			continue
		var got := _layouts(gen)
		var want: Dictionary = PLAN_DIGESTS[gen]
		for k in got:
			print("PLAN DIGEST gen %d %s: %s" % [gen, k, got[k]])
			ok(want.get(k, "") == got[k], "town_gen %d: %s laid out as when it came in (%s); a change to how towns are laid out is a new town_gen" % [gen, {"make": "a plan made from fixed roads", "home_w0": "the home towns on the authored map", "home_w1": "the home towns on a map laid out from the seed", "home_w2": "the home towns on a map with its roads cleared", "far": "the far towns", "far_f1": "the far towns on far land generation 1", "far_f2": "the far towns on a new game's far land (generation 2)"}[k], got[k]])
	ok(not PLAN_DIGESTS.has(GameTownPlan.CURRENT + 1), "no generation past GameTownPlan.CURRENT is pinned")
	_dyn(5)


## The saves: a new game is town_gen 4 (more towns with square walls); 3 has the towns as 2 lays them, and walkable far roads; a save founded with the first plans (town_gen 1, the authored home map: #292 to #294) keeps them,
## its home towns and its far towns' masts exactly as #292 laid them out (taken from that code), and saves town_gen 1 again; a town_gen 1
## save with a home map laid out from the seed (founded since #294, when the towns were laid out as generation 2 lays them) is generation 2.
func test_generations_saved() -> void:
	ok(GameTownPlan.CURRENT == 4 and int(GameTownPlan.setting("version")) == GameTownPlan.CURRENT, "new games lay their towns out with more square walls (town_gen 4)")
	var d := _dyn(77)
	var now := _digest()
	var dict := d.to_dict()
	ok(int(dict.get("town_gen", 0)) == 4, "a new game saves town_gen 4")
	var loads := []   # [saved town_gen, saved world_gen, the generation it loads as]: every generation is kept as it was saved
	for c in [[null, 0, 0], [0, 1, 0], [1, 0, 1], [1, 1, 2], [2, 0, 2], [2, 1, 2], [3, 0, 3], [3, 1, 3], [4, 0, 4], [4, 1, 4], [5, 1, 4], ["x", 1, 0]]:
		if GameDynasty.load_town_gen(c[0], int(c[1])) != int(c[2]):
			loads.append(c)
	ok(loads.is_empty(), "each town_gen loads as itself (0 to 4; a town_gen 1 save with a seeded home map as 2; one from the future as 4): %s" % str(loads))
	dict["town_gen"] = 3
	var third := GameDynasty.from_dict(dict)
	var before := _digest()
	ok(third.town_gen == 3 and GameTownPlan.gen_now() == 3 and int(third.to_dict().get("town_gen", 0)) == 3, "a town_gen 3 save keeps town_gen 3")
	dict["town_gen"] = 2
	var second := GameDynasty.from_dict(dict)
	ok(second.town_gen == 2 and GameTownPlan.gen_now() == 2 and _digest() == before and int(second.to_dict().get("town_gen", 0)) == 2, "a town_gen 2 save keeps town_gen 2, its towns laid out as a town_gen 3 save's")
	dict["town_gen"] = 1
	var seeded := GameDynasty.from_dict(dict)
	ok(seeded.town_gen == 2 and GameTownPlan.gen_now() == 2 and _digest() == before, "a town_gen 1 save on a home map laid out from the seed has the towns it was made with (town_gen %d)" % seeded.town_gen)
	ok(int(seeded.to_dict().get("town_gen", 0)) == 2, "and saves them as town_gen 2")
	dict.erase("world_gen")
	var first := GameDynasty.from_dict(dict)
	ok(first.town_gen == 1 and GameTownPlan.gen_now() == 1 and GameWorldGen.world_gen() == 0, "a town_gen 1 save on the authored home map keeps the first plans")
	var towns := _digest()
	ok(towns == "bfbaaaf1055ad91760a3bdd4ba21bea8", "seed 77: its home towns, walls and gates are as #292 laid them out (%s)" % towns)
	ok(int(first.to_dict().get("town_gen", 0)) == 1, "and it saves town_gen 1 again")
	var again := GameDynasty.from_dict(first.to_dict())
	ok(again.town_gen == 1 and _digest() == towns, "loaded again: the same towns")
	# a far town's mast with the first plans: by its square where its plan found room, as #292 had it (a plan made for it)
	var masts := {"far:3:0:town:0": Vector2i(2177, 476), "far:-2:3:town:2": Vector2i(-811, 2411), "far:1:-4:town:1": Vector2i(786, -2292)}
	GameFarPlaces.follow(77, 0, 0)   # (the far world of this seed, as the sandbox has it)
	for id in masts:
		ok(GameFarTravel.mast(str(id)) == masts[id], "seed 77, first plans: the mast of %s is where #292 had it (%s)" % [id, GameFarTravel.mast(str(id))])
	var p := GameFarTravel.place_of(77, "far:3:0:town:0")
	ok(GameFarTravel.mast_at(77, "far:3:0:town:0", int(p["x"]), int(p["z"])) == masts["far:3:0:town:0"], "and the beacons find it there too")
	GameFarTravel._first_masts = {}
	GameFarPlaces.reset()   # (no far world in play: the plan is made aside)
	ok(GameFarTravel.mast_at(77, "far:3:0:town:0", int(p["x"]), int(p["z"])) == masts["far:3:0:town:0"] and GameFarPlaces.seed_now() != 77, "and so they do with no far world loaded, which stays unloaded")
	GameFarPlaces.follow(77, 0, 0)
	var bad: Array = []
	for b in [Vector2i(3, 0), Vector2i(-2, 3)]:
		for q in GameFarPlaces.places_of(77, b):
			if str(q["type"]) != "town":
				continue
			var plan := GameFarPlaces.plan_of(q)
			var m := GameFarTravel.mast(str(q["id"])) - Vector2i(int(q["x"]), int(q["z"]))
			if not (plan["streets"] as Array).has(m) or not (plan["streets"] as Array).has(m + Vector2i(0, 1)):
				bad.append(str(q["id"]))
	ok(bad.is_empty(), "seed 77, first plans: every far town's mast and the tile below it are on its streets: %s" % str(bad))
	_dyn(77)
	GameFarPlaces.follow(77, 0, 0)
	ok(GameTownPlan.gen_now() == GameTownPlan.CURRENT and _digest() == now, "a new game again: the second plans (town_gen %d)" % GameTownPlan.gen_now())
	p = GameFarTravel.place_of(77, "far:3:0:town:0")
	ok(GameFarTravel.mast("far:3:0:town:0") == Vector2i(int(p["x"]), int(p["z"])) + GameTownPlan.far_mast(77, "far:3:0:town:0"), "and its far masts at their mast_spots")
	ok(_digest() != towns, "(the first plans and the second lay seed 77's towns out differently)")
