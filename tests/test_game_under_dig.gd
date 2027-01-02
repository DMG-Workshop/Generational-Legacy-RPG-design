## Digging in the underworld (GameUnderDig, data/world/under_dig.json): over many seeds what can be dug, with everything dug that can be, opens no way
## into the wyrm's lair or a settled cavern, touches no water, fire or edge, and never changes the plan; ore and hollows stand in rock that can be
## dug, and the deep's are worth more; the Dig action cuts what the heir faces, pays, opens floor that is walked, routed and kept over a save and an
## heir; the house's limit holds; a damaged save opens nothing; a replay digs the same; and what digging earns by the second.
## Run: godot --headless --path . -s res://tests/test_game_under_dig.gd
extends SceneTree

const L := preload("res://core/game/game_under_land.gd")
const U := preload("res://core/game/game_underworld.gd")
const G := preload("res://core/game/game_under_dig.gd")
const SEEDS := 12

var checks := 0
var fails := 0


func ok(cond: bool, what: String) -> void:
	checks += 1
	if not cond:
		fails += 1
		print("FAIL: ", what)


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	GameData.load_all()
	ok(G.validate().is_empty(), "the data holds: %s" % str(G.validate()))
	test_nothing_guarded_opens()
	test_plan_is_never_changed()
	test_dig_walk_and_route()
	test_no_way()
	test_order_of_digging()
	test_kept_over_save_and_heir()
	test_cap()
	test_damaged_saves()
	test_hollows()
	test_roof()
	test_tools_and_strength()
	test_replay()
	test_followers_and_foes()
	test_step_time()
	print("under dig tests: %d checks, %d failures" % [checks, fails])
	quit(1 if fails > 0 else 0)


func _fresh(seed_value: int = 21) -> GameDynasty:
	var d := GameDynasty.new_game(seed_value, "Tess", "warrior", "faetouched", "human", GameSex.MALE, "runescribe")
	d.pending_event = {}
	d.heir.gold = 5000
	return d


func _at(d: GameDynasty, band: String, at: Vector2i) -> GameSandbox:
	var s := GameSandbox.start(d)
	s.creatures.clear()
	U.set_down(s, band, at)
	s.denizens = []
	return s


## A tile of open ground with rock that can be dug beside it, near the middle of cavern `i`: [the tile, the way to the rock].
func _face(d: GameDynasty, band: String, i: int, far: int = 1) -> Array:
	var c := Vector2i(L.layout(d.seed_value, band)["caverns"][i]["c"])
	for r in range(1, 24):
		for z in range(-r, r + 1):
			for x in range(-r, r + 1):
				if maxi(absi(x), absi(z)) != r:
					continue
				var t := c + Vector2i(x, z)
				if not L.walkable(G.kind_at(d, band, t.x, t.y)):
					continue
				for s in L.SIDES:
					if G.why_not(d, band, t + s) == "" and range(2, far + 1).all(func(n): return G._ground_why(d.seed_value, band, t + s * n) == ""):
						return [t, s]
	return []


func _open_cavern(d: GameDynasty, band: String, land: String = "") -> int:
	for c in L.layout(d.seed_value, band)["caverns"]:
		if str(c["settled"]) == "" and not bool(c["lair"]) and G.data()["lands"].has(str(c["land"])) and (land == "" or land == str(c["land"])) and not _face(d, band, int(c["i"])).is_empty():
			return int(c["i"])
	return -1


# ---------------------------------------------------------------- the rock

func test_nothing_guarded_opens() -> void:
	var worth := {"underground": 0.0, "deep": 0.0, "kindled": 0.0, "first": 0.0}
	var tiles := {"underground": 0, "deep": 0, "kindled": 0, "first": 0}
	for sv in range(1, SEEDS + 1):
		for band in L.bands():
			var sz := L.size(band)
			var lay := L.layout(sv, band)
			var wrong := 0
			var ways_in := 0
			var ore_wrong := 0
			for z in sz.y:
				for x in sz.x:
					var t := Vector2i(x, z)
					var kind := str(L.block_cells(sv, band, L.block_at(x, z)).get(GameInterior.key(x, z), ""))
					var c: Dictionary = lay["caverns"][L.cavern_at(lay, x, z)]
					if G._ground_why(sv, band, t) != "":
						if kind != "" and L.thing_of(kind) != "rock" and G.seam_at(sv, band, x, z) != "":
							ore_wrong += 1
						continue
					if x < 3 or z < 3 or x >= sz.x - 3 or z >= sz.y - 3 or (kind != "" and L.thing_of(kind) != "rock") or bool(c["lair"]) or str(c["settled"]) != "":
						wrong += 1
					tiles[band] += 1
					var ore := G.seam_at(sv, band, x, z)
					if ore != "":
						worth[band] += float(GameMaterials.get_material(ore)["price_mult"])
					for s in L.SIDES:
						var q: Vector2i = t + s
						var by := str(L.block_cells(sv, band, L.block_at(q.x, q.y)).get(GameInterior.key(q.x, q.y), ""))
						if L.thing_of(by) in ["water", "lava", "house"]:
							wrong += 1
						var o: Dictionary = lay["caverns"][L.cavern_at(lay, q.x, q.y)]
						if L.walkable(by) and (L.land_of(by) == "root" or bool(o["lair"])):
							ways_in += 1
			ok(wrong == 0, "seed %d, %s: nothing that must stand can be dug (%d)" % [sv, band, wrong])
			ok(ways_in == 0, "seed %d, %s: no cut opens a way into the lair (%d)" % [sv, band, ways_in])
			ok(ore_wrong == 0, "seed %d, %s: ore shows only in rock (%d)" % [sv, band, ore_wrong])
	var up: float = worth["underground"] / tiles["underground"]
	var low: float = worth["deep"] / tiles["deep"]
	ok(up > 0.0 and low > up * 1.5, "the rock of the deep holds more (%.3f a tile against %.3f)" % [low, up])
	for band in ["kindled", "first"]:
		var there: float = worth[band] / tiles[band]
		ok(there > low, "and that of %s more again (%.3f)" % [band, there])


func test_plan_is_never_changed() -> void:
	var d := _fresh(31)
	var i := _open_cavern(d, "underground")
	var face := _face(d, "underground", i)
	var b := L.block_at(face[0].x, face[0].y)
	var before := hash(L.block_cells(31, "underground", b))
	ok(is_same(G.cells(d, "underground", b), L.block_cells(31, "underground", b)), "with nothing dug the ground is the plan's own")
	ok(not d.under.has("dug"), "and nothing of it is saved")
	var r := G.cut(d, "underground", face[0] + face[1])
	ok(bool(r["ok"]), "a cut")
	ok(hash(L.block_cells(31, "underground", b)) == before, "leaves the plan as it was")
	ok(L.walkable(G.kind_at(d, "underground", (face[0] + face[1]).x, (face[0] + face[1]).y)), "but the tile is floor for this house")
	ok(not L.walkable(G.kind_at(_fresh(31), "underground", (face[0] + face[1]).x, (face[0] + face[1]).y)), "and not for another of the same seed")
	for sz in 3:   # rock is laid round every tile that is open
		for s in L.SIDES:
			ok(G.kind_at(d, "underground", (face[0] + face[1] + s).x, (face[0] + face[1] + s).y) != "", "a wall or floor on every side")


# ---------------------------------------------------------------- the action

func test_dig_walk_and_route() -> void:
	for band in L.bands():
		var d := _fresh(33)
		var face := _face(d, band, _open_cavern(d, band), 5)
		var s := _at(d, band, face[0])
		var to: Vector2i = face[1]
		var start: Vector2i = face[0]
		ok(not bool(s.move(to.x, to.y)["ok"]), "%s: the wall stops the heir" % band)
		for n in 5:
			d.heir.hp = d.heir.max_hp()
			s.dirty.clear()
			var r := s.mine_action(to.x, to.y)
			ok(bool(r["ok"]) and str(r["text"]) != "" and float(r["wait"]) > 0.2, "%s: a cut %d, in its time (%s)" % [band, n, str(r)])
			ok(not s.dirty.is_empty(), "and the screen is told")
			s.denizens = []
			ok(bool(s.move(to.x, to.y)["ok"]), "and the heir walks in")
			s.denizens = []
		ok(s.heir == start + to * 5, "%s: five tiles into the rock" % band)
		var kept: Dictionary = s.interior.duplicate()
		s.interior = {}
		U.window(s)
		ok(kept.keys().all(func(k): return kept[k] == s.interior.get(k)) and kept.size() == s.interior.size(), "%s: the ground made anew is what the cuts left" % band)
		ok(bool(s.set_route(start)["ok"]), "a click routes out of the tunnel")
		while s.walk_one():
			s.denizens = []
		ok(s.heir == start, "all the way")
		ok(bool(s.set_route(start + to * 5)["ok"]), "and back in")
		s.cancel_walk()


func test_no_way() -> void:
	var d := _fresh(34)
	var band := "underground"
	var face := _face(d, band, _open_cavern(d, band))
	var s := _at(d, band, face[0])
	ok(not bool(s.mine_action(0, 0)["ok"]), "Dig needs a way to face")
	ok(not bool(s.mine_action(-face[1].x, -face[1].y)["ok"]) or not bool(s.move(-face[1].x, -face[1].y)["ok"]), "open ground is not dug")
	var said := {}
	for sv in [34, 35, 36, 37]:
		d = _fresh(sv)
		for b in L.bands():
			var sz := L.size(b)
			for z in sz.y:
				for x in range(0, sz.x):
					var g := G._ground_why(sv, b, Vector2i(x, z))
					if g != "" and not said.has(g):
						said[g] = true
						var r := U.command(d, {"do": "dig", "band": b, "key": "%d,%d" % [x, z]})
						ok(not bool(r["ok"]) and str(r["lines"][0]) == G.text(g), "%s: refused, and why (%s)" % [g, r["lines"]])
	for g in ["edge", "not_rock", "root", "settled", "wet", "hot"]:
		ok(said.has(g), "there is rock that is refused as '%s'" % g)
	ok(d.under.is_empty(), "and nothing refused leaves a mark")
	for key in ["", "a,b", "1", "1,2,3", "-5,-5", "99999,1", "999999999,4", "1.5,2"]:
		ok(not bool(U.command(d, {"do": "dig", "band": band, "key": key})["ok"]), "nonsense is no tile: '%s'" % key)
	ok(not bool(U.command(d, {"do": "dig", "band": "nowhere", "key": "20,20"})["ok"]), "nor is a band that is not there")


func test_order_of_digging() -> void:
	var d := _fresh(36)
	var band := "deep"
	var face := _face(d, band, _open_cavern(d, band), 4)
	ok(str(G.cut(d, band, face[0] + face[1] * 3)["lines"][0]) == G.text("closed"), "nobody digs from inside the rock")
	for n in [1, 2, 3]:
		ok(bool(G.cut(d, band, face[0] + face[1] * n)["ok"]), "but inward, tile by tile")
	ok(str(G.cut(d, band, face[0] + face[1])["lines"][0]) == G.text("already"), "and once")


func test_kept_over_save_and_heir() -> void:
	var d := _fresh(37)
	var band := "underground"
	var face := _face(d, band, _open_cavern(d, band), 3)
	var s := _at(d, band, face[0])
	for n in 3:
		s.mine_action(face[1].x, face[1].y)
		s.move(face[1].x, face[1].y)
		s.denizens = []
	var here := s.heir
	ok(here == face[0] + face[1] * 3, "three in")
	var again := GameDynasty.from_dict(JSON.parse_string(JSON.stringify(d.to_save())))
	ok(str(again.under["dug"]) == str(d.under["dug"]) or again.under["dug"][band].size() == d.under["dug"][band].size(), "what is dug is saved")
	var t := GameSandbox.start(again)
	ok(U.here(t) and t.heir == here, "a game left in a tunnel is found there")
	d.gen += 1
	var u := GameSandbox.start(d)
	ok(not U.here(u), "an heir after them stands above")
	ok(L.walkable(G.kind_at(d, band, here.x, here.y)), "and the tunnel is there for them")


func test_cap() -> void:
	var d := _fresh(38)
	var band := "underground"
	var cap := int(G.setting("cap"))
	var face := _face(d, band, _open_cavern(d, band), 4)
	var t := Time.get_ticks_usec()
	var queue: Array = [face[0] + face[1]]
	var at := 0
	while at < queue.size() and G.list(d, band).size() < cap:
		var q: Vector2i = queue[at]
		at += 1
		d.heir.hp = d.heir.max_hp()
		if L.walkable(G.kind_at(d, band, q.x, q.y)) or bool(G.cut(d, band, q)["ok"]):
			for s in L.SIDES:
				if q + s not in queue and G._ground_why(38, band, q + s) == "":
					queue.append(q + s)
	print("  dug %d tiles in %.0f ms" % [G.list(d, band).size(), float(Time.get_ticks_usec() - t) / 1000.0])
	ok(G.list(d, band).size() == cap, "a house can dig its %d tiles (%d)" % [cap, G.list(d, band).size()])
	var ores := 0
	for m in G.data()["ore_colors"]:
		ores += GameCraft.have(d, m)
	var stone := GameCraft.have(d, "stone")
	ok(stone > cap / 6 and stone < cap / 2 and ores > cap / 12, "they gave stone and ore (%d and %d)" % [stone, ores])
	var more: Vector2i = Vector2i.ZERO
	for q in queue:
		if not L.walkable(G.kind_at(d, band, q.x, q.y)) and G._beside_open(G._laid(d, band), 38, band, q):
			more = q
	ok(str(G.cut(d, band, more)["lines"][0]).contains(GameText.num(cap)) and G.list(d, band).size() == cap, "and no more, with a line that says so")
	var last := G._tile(band, G.list(d, band)[0])
	ok(L.walkable(G.kind_at(d, band, last.x, last.y)), "the first it dug is still open")
	var letters := JSON.stringify(d.under["dug"]).length()
	ok(letters < cap * 7 + 40, "the record is %d letters at the most for a band" % letters)
	G._over = {}
	t = Time.get_ticks_usec()
	G.kind_at(d, band, 20, 20)
	var ms := float(Time.get_ticks_usec() - t) / 1000.0
	print("  a full band read from a save: %.1f ms, %d letters of a save" % [ms, letters])
	ok(ms < 400.0, "a full band is worked out at once (%.1f ms)" % ms)
	var back := GameDynasty.from_dict(JSON.parse_string(JSON.stringify(d.to_save())))
	var same := true
	for b in G._laid(d, band):
		same = same and G.cells(d, band, b) == G.cells(back, band, b)
	ok(same, "and reads the same ground from a save")


func test_damaged_saves() -> void:
	for bad in [null, 5, "x", [], {"deep": 4}, {"deep": ["a", NAN, INF, -1, 1.5, null, 99999999]}, {"nowhere": [5]}]:
		ok(G.load_dug(bad).is_empty(), "a damaged record is dropped: %s" % str(bad))
	ok(U.load_state({"dug": {"deep": []}}).is_empty(), "an empty one leaves nothing")
	ok(G.load_dug({"deep": [700, 700, 701.0]})["deep"] == [700, 701], "each tile once, as a whole number")
	ok(G.load_dug({"deep": range(20000)})["deep"].size() == int(G.setting("cap")), "no more than the house may dig")
	for sv in [40, 41, 42]:   # a record that names every tile of the lair, or a line through everything, opens only what could be dug
		var d := _fresh(sv)
		var sz := L.size("deep")
		var lay := L.layout(sv, "deep")
		var line: Array = []
		for z in sz.y:
			for x in sz.x:
				if line.size() < int(G.setting("cap")) and (bool(lay["caverns"][L.cavern_at(lay, x, z)]["lair"]) or z == 60):
					line.append(z * sz.x + x)
		line.reverse()
		d.under = U.load_state({"dug": {"deep": line}})
		var bad := 0
		for n in line:
			var t := G._tile("deep", n)
			var was := str(L.block_cells(sv, "deep", L.block_at(t.x, t.y)).get(GameInterior.key(t.x, t.y), ""))
			var now := G.kind_at(d, "deep", t.x, t.y)
			if now != was and L.walkable(now) and G._ground_why(sv, "deep", t) != "":
				bad += 1
		ok(bad == 0, "seed %d: a made-up record opens nothing that is guarded (%d)" % [sv, bad])


func test_hollows() -> void:
	var found := 0
	var gold := 0
	for sv in range(50, 56):
		for band in L.bands():
			var d := _fresh(sv)
			var sz := L.size(band)
			var n := int(G.setting("pocket_block"))
			for gz in sz.y / n:
				for gx in sz.x / n:
					var key := [sv, "under_pocket", band, gx, gz]
					var mid := Vector2i(gx, gz) * n + Vector2i(1 + int(L.u(key + ["x"]) * (n - 2)), 1 + int(L.u(key + ["z"]) * (n - 2)))
					var h := G.pocket_at(sv, band, mid)
					if h.is_empty():
						continue
					found += 1
					ok((h["tiles"] as Array).all(func(q): return G.pocket_at(sv, band, q)["at"] == mid), "every tile of a hollow knows it")
					ok((h["tiles"] as Array).all(func(q): return not L.walkable(str(L.block_cells(sv, band, L.block_at(q.x, q.y)).get(GameInterior.key(q.x, q.y), "")))), "it is shut in rock")
					if gold > 3 and found % 9 != 0:
						continue
					# dig straight to it from the nearest open ground
					var from := {mid: mid}
					var queue: Array = [mid]
					var at := 0
					var out := Vector2i(-1, -1)
					while at < queue.size() and out.x < 0:
						var c: Vector2i = queue[at]
						at += 1
						for s in L.SIDES:
							var q: Vector2i = c + s
							if from.has(q):
								continue
							if L.walkable(G.kind_at(d, band, q.x, q.y)):
								out = c
								break
							if G._ground_why(sv, band, q) == "":
								from[q] = c
								queue.append(q)
					if out.x < 0:
						continue
					var had := d.heir.gold
					var stores := str(d.stores)
					var said := false
					var c := out
					while true:
						d.heir.hp = d.heir.max_hp()
						var r := G.cut(d, band, c)
						if bool(r["ok"]) and (r["tiles"] as Array).size() == 9:
							said = str(r["lines"]).contains("hollow") or (r["lines"] as Array).size() > 1
						if c == mid:
							break
						c = from[c]
					ok(said, "seed %d %s: the cut that reaches it opens all nine tiles and says what lies there" % [sv, band])
					ok(d.heir.gold > had or stores != (str(d.stores)), "and the find is the house's")
					gold += 1
	ok(found > 10 and gold > 3, "there are hollows to find (%d in six worlds, %d dug)" % [found, gold])
	print("  hollows: %.1f a world" % (float(found) / 6.0))


func test_roof() -> void:
	var fell := 0
	var props := 0
	var cuts := 0
	for sv in [60, 61]:
		var d := _fresh(sv)
		var band := "deep"
		var queue: Array = []
		var face := _face(d, band, _open_cavern(d, band), 3)
		queue.append(face[0] + face[1])
		var at := 0
		GameCraft.add_material(d, str(GameMine.setting("prop_material")), 2)
		while at < queue.size() and cuts < 700:
			var q: Vector2i = queue[at]
			at += 1
			d.heir.hp = 2
			var oak := GameCraft.have(d, str(GameMine.setting("prop_material")))
			if bool(G.cut(d, band, q)["ok"]):
				cuts += 1
				ok(d.heir.hp >= 1, "the roof never kills") if d.heir.hp < 1 else null
				if GameCraft.have(d, str(GameMine.setting("prop_material"))) < oak:
					props += 1
				elif d.heir.hp < 2:
					fell += 1
				for s in L.SIDES:
					if q + s not in queue:
						queue.append(q + s)
	ok(props > 0 and fell > 0, "the roof falls now and then (%d, and %d on a prop, of %d cuts)" % [fell, props, cuts])
	ok(fell + props < cuts / 12, "but not often")


func test_tools_and_strength() -> void:
	var d := _fresh(62)
	var weak := G.effort(d, "ember")
	ok(weak > G.effort(d, "halls"), "the deep's rock is harder")
	d.heir.training["str"] += 60
	ok(G.effort(d, "ember") < weak, "a stronger heir is quicker")
	var y := int(G._layer("halls")["from"])
	ok(G.effort(d, "halls") == GameMine.effort(d, "home", 0, y, 0, float(d.heir.stat("str")) * GameSubclass.perk(d.heir, "dig_mult")), "and the effort is a mine's for the same rock")


func test_replay() -> void:
	var a := _fresh(63)
	var b := _fresh(63)
	var face := _face(a, "underground", _open_cavern(a, "underground"), 4)
	var before := a.rng.state
	for d in [a, b]:
		for n in range(1, 5):
			var q: Vector2i = face[0] + face[1] * n
			ok(bool(GameReplay.apply(d, {"op": "under", "do": "dig", "band": "underground", "key": GameInterior.key(q.x, q.y)})["ok"]), "the replay digs")
	ok(GameReplay.fingerprint(a) == GameReplay.fingerprint(b), "and ends the same way twice")
	ok(a.rng.state == before, "without the dynasty's dice")


func test_followers_and_foes() -> void:
	var d := _fresh(64)
	d.party.members.append({"id": "bren_cask", "name": GameParty.def("bren_cask")["name"], "hp": 9999, "mp": 0, "level": 40, "gen": 1, "due": 0.0, "battles": 0, "hired_gen": 1, "diseases": []})
	var band := "underground"
	var face := _face(d, band, _open_cavern(d, band), 6)
	var s := _at(d, band, face[0])
	for n in 6:
		s.mine_action(face[1].x, face[1].y)
		s.move(face[1].x, face[1].y)
		for i in 6:
			s.denizens = []
			s.step()
	for a in s.companions:
		ok(s.floor_ok(float(a["x"]), float(a["z"])) and Vector2(float(a["x"]), float(a["z"])).distance_to(s.heir_point()) < 6.0, "%s follows into the tunnel" % a["id"])
	var foe := GameBehaviour.new_agent(900, "cave_lurker", face[0].x + 0.5, face[0].y + 0.5)
	foe.merge({"key": "p_x", "room": "floor", "boss": false, "level": 10})
	s.denizens = [foe]
	s.companions = []
	for i in 160:
		if d.battle != null:
			break
		s.step()
		s.denizens = s.denizens.filter(func(a): return int(a["uid"]) == 900)
	ok(d.battle != null, "and so does what hunts the heir")


## A step below takes no longer for what is dug (the numbers are printed; the bound is a wide one).
func test_step_time() -> void:
	var times: Array = []
	for dug in [0, 1500]:
		var d := _fresh(65)
		var band := "underground"
		var i := _open_cavern(d, band)
		var face := _face(d, band, i, 4)
		var queue: Array = [face[0] + face[1]]
		var at := 0
		while at < queue.size() and G.list(d, band).size() < dug:
			var q: Vector2i = queue[at]
			at += 1
			d.heir.hp = d.heir.max_hp()
			if bool(G.cut(d, band, q)["ok"]) or L.walkable(G.kind_at(d, band, q.x, q.y)):
				for v in L.SIDES:
					if q + v not in queue:
						queue.append(q + v)
		var s := _at(d, band, face[0])
		var n := 0
		var spent := 0
		var dir := 0
		for i2 in 600:
			s.denizens = s.denizens.filter(func(a): return Vector2(float(a["x"]), float(a["z"])).distance_to(s.heir_point()) > 6.0)
			var t := Time.get_ticks_usec()
			if not bool(s.move(L.SIDES[dir].x, L.SIDES[dir].y)["ok"]):
				dir = (dir + 1 + i2 % 2) % 4
			s.step()
			spent += Time.get_ticks_usec() - t
			n += 1
			d.battle = null
			d.heir.hp = d.heir.max_hp()
		times.append(float(spent) / float(maxi(1, n)) / 1000.0)
		print("  %d tiles dug: %.2f ms a step below, over %d steps" % [G.list(d, band).size(), times.back(), n])
	ok(times[1] < times[0] * 2.0 + 1.0, "a step with a band full of tunnels costs about what it did")
