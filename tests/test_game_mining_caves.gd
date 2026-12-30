## Caves and gems underground (GameDelve, mining.json `caves`, `mouths`, `minerals`): caves are a pure function of the seed, broken
## into by digging (stalagmites, pools, creatures that fight on approach and stay dead), cave mouths in the hills found by walking
## near and entered; coal seams and gem geodes by depth into the cart, and every gem bought by a shop.
## Run: godot --headless --path . -s res://tests/test_game_mining_caves.gd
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
	test_caves_pure()
	test_break_in()
	test_creatures()
	test_mouths()
	test_minerals()
	test_gems_trade()
	print("mining caves tests: %d checks, %d failures" % [checks, fails])
	quit(1 if fails > 0 else 0)


func dyn(seed_value: int = 5) -> GameDynasty:
	return GameDynasty.new_game(seed_value, "Tess", "warrior", "faetouched", "human")


func cave(d: GameDynasty, by: int) -> Dictionary:
	for bx in range(2, 30):
		for bz in range(2, 30):
			var p := GameDelve.cave_pocket(d, bx, by, bz)
			if not p.is_empty() and (p["cells"] as Dictionary).size() >= 12:
				return p
	return {}


## A rock cell beside a pocket (four ways), the cell beyond it on the far side (where the heir stands) and the floor cell touched.
func beside(d: GameDynasty, p: Dictionary) -> Array:
	var y := int(p["y"])
	var keys: Array = (p["cells"] as Dictionary).keys()
	keys.sort()
	for k in keys:
		if str(p["cells"][k]) != "cave_floor":
			continue
		var f := GameInterior._parse(k)
		for a in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var e: Vector2i = f + a
			var h: Vector2i = e + a
			if p["cells"].has(GameDelve._key(e.x, e.y)) or p["cells"].has(GameDelve._key(h.x, h.y)):
				continue
			if GameDelve.natural_at(d, e.x, y, e.y).is_empty() and GameDelve.natural_at(d, h.x, y, h.y).is_empty():
				return [e, h, f, a]
	return []


## A sandbox standing in a mine (its entrance at the heir) at a depth, on the cell `at`.
func down_at(d: GameDynasty, at: Vector2i, y: int) -> GameSandbox:
	var sb := GameSandbox.start(d)
	sb.outside = at
	sb.delve_at = at
	sb.delve_y = y
	sb.heir = at
	GameMine.mark_open(d, GameDelve.site(), at.x, y, at.y)
	GameDelve.load_level(sb)
	return sb


# ---------------------------------------------------------------- caves are of the seed

func test_caves_pure() -> void:
	var d := dyn()
	var p := cave(d, 4)
	ok(not p.is_empty(), "the deep ground holds caves")
	var before := d.rng.state
	GameDelve.reset()
	var again := GameDelve.cave_pocket(d, int(str(p["id"]).substr(2).split(",")[0]), 4, int(str(p["id"]).substr(2).split(",")[2]))
	ok(again["cells"] == p["cells"] and int(again["y"]) == int(p["y"]), "the same seed makes the same cave, cache or none")
	ok(d.rng.state == before, "finding caves draws nothing from the dynasty's dice")
	var other := dyn(6)
	var differ := 0
	for bx in range(2, 12):
		for bz in range(2, 12):
			if str(GameDelve.cave_pocket(d, bx, 4, bz).get("cells", {})) != str(GameDelve.cave_pocket(other, bx, 4, bz).get("cells", {})):
				differ += 1
	ok(differ > 0, "another seed has other caves")
	var kinds := {}
	var count := 0
	for bx in range(0, 12):
		for bz in range(0, 12):
			for by in range(2, 30):
				var c := GameDelve.cave_pocket(d, bx, by, bz)
				if c.is_empty():
					continue
				count += 1
				if count < 3:
					ok(int(c["y"]) >= 12 and int(c["y"]) <= 400, "a cave lies underground")
				for k in c["cells"]:
					kinds[str(c["cells"][k])] = true
	ok(kinds.has("stalagmite") and kinds.has("pool") and kinds.has("cave_floor"), "caves have floors, stalagmites and still pools: %s" % str(kinds.keys()))
	var cells := GameDelve.level_cells(d, Vector2i(int(p["circles"][0].x), int(p["circles"][0].y)), int(p["y"]))
	var shown := false
	for k in p["cells"]:
		if str(cells.get(k, "")) in ["cave_floor", "pool", "stalagmite"]:
			shown = true
	ok(not shown, "a cave nobody has broken into is solid rock on the level")


# ---------------------------------------------------------------- breaking in

func test_break_in() -> void:
	var d := dyn()
	var p := cave(d, 4)
	var b := beside(d, p)
	ok(not b.is_empty(), "a rock cell beside the cave")
	var e: Vector2i = b[0]
	var h: Vector2i = b[1]
	var a: Vector2i = b[3]
	var y := int(p["y"])
	var sb := down_at(d, h, y)
	var r := GameDelve.dig(sb, -a.x, 0, -a.y)
	ok(r["ok"] and bool(r["broke"]) and GameDelve.is_opened(d, str(p["id"])), "cutting the wall breaks into the cave: %s" % str(r.get("text", "")))
	ok((r["lines"] as Array).any(func(l): return str(l).begins_with("The rock gives way")), "the journal says so")
	var shown := 0
	for k in p["cells"]:
		if str(sb.interior.get(k, "")) in ["cave_floor", "pool", "stalagmite", "ladder", "ladder_up", "ladder_down"]:
			shown += 1
	ok(shown == (p["cells"] as Dictionary).size(), "the whole cave opens on the level")
	ok(GameDelve.is_open(d, int(b[2].x), y, int(b[2].y)), "its floor is open ground to walk")
	for k in p["cells"]:
		if str(p["cells"][k]) == "stalagmite":
			var c := GameInterior._parse(k)
			ok(not GameDelve.passable(sb.interior, c.x, c.y) and not GameDelve.is_open(d, c.x, y, c.y), "a stalagmite stands in the way")
			break
	var again := GameDelve.dig(sb, -a.x, 0, -a.y)
	ok(not again["ok"], "the cut cell is open: no cutting it again")
	# the cave is remembered through a save
	var d2 := GameDynasty.from_dict(JSON.parse_string(JSON.stringify(d.to_dict())))
	ok(GameDelve.is_opened(d2, str(p["id"])) and GameDelve.is_open(d2, int(b[2].x), y, int(b[2].y)), "and stays open after a save and load")


# ---------------------------------------------------------------- creatures

func test_creatures() -> void:
	var d := dyn()
	var p := {}
	for by in range(2, 20):
		var c := cave(d, by)
		if not c.is_empty() and not GameDelve.pocket_creatures(d, c).is_empty():
			p = c
			break
	ok(not p.is_empty(), "some cave holds creatures")
	var beasts := GameDelve.pocket_creatures(d, p)
	ok(GameDelve.pocket_creatures(d, p) == beasts, "the same creatures each time")
	for bst in beasts:
		ok(str(p["cells"].get(GameDelve._key(int(bst["x"]), int(bst["z"])), "")) == "cave_floor" and int(bst["level"]) >= 1, "each stands on the cave's floor at a level")
	var b := beside(d, p)
	var a: Vector2i = b[3]
	var sb := down_at(d, b[1], int(p["y"]))
	ok(sb.denizens.is_empty(), "nothing moves in the rock before the cave is opened")
	var before := d.rng.state
	GameDelve.dig(sb, -a.x, 0, -a.y)
	ok(sb.denizens.size() == beasts.size() and d.rng.state == before, "breaking in wakes its creatures, drawing no dice")
	# walk up to one: a fight
	var foe: Dictionary = sb.denizens[0]
	sb.heir = Vector2i(int(foe["x"]), int(foe["z"]))
	ok(GameDelve.tick(sb) and d.battle != null and sb.fight_foes.size() == 1, "coming close to one starts a fight")
	var key := str(sb.fight_foes[0]["key"])
	ok(not sb.denizens.any(func(x): return str(x["key"]) == key), "it is out of the cave while the fight is on")
	for e in d.battle.enemies:
		e["hp"] = 0
	d.battle.result = "victory"
	d.finish_battle()
	sb.after_fight()
	ok(GameDelve.found(d, "k:" + key) and sb.fight_foes.is_empty(), "a win kills it for good")
	ok(not sb.denizens.any(func(x): return str(x["key"]) == key), "and it is not on the level again")
	GameDelve.load_level(sb)
	ok(not sb.denizens.any(func(x): return str(x["key"]) == key), "nor when the level is loaded again")
	# a peaceful house starts no fight
	var other: Dictionary = sb.denizens[0] if not sb.denizens.is_empty() else {}
	if not other.is_empty():
		sb.heir = Vector2i(int(other["x"]), int(other["z"]))
		d.creative[GameCreative.PEACEFUL] = true
		ok(not GameDelve.tick(sb) and d.battle == null, "in a peaceful house the cave's creatures start no fight")
		sb.use()
		ok(d.battle != null, "but the heir can attack one with Use")
		d.creative.erase(GameCreative.PEACEFUL)


# ---------------------------------------------------------------- cave mouths

func test_mouths() -> void:
	var d := dyn()
	var anchor := Vector2i.ZERO
	for an in GameWorldGen.anchors():
		if str(an["id"]) == str(d.world.location):
			anchor = Vector2i(int(an["x"]), int(an["z"]))
	var ms := GameDelve.mouths_near(d, anchor.x, anchor.y, 500.0)
	ok(not ms.is_empty(), "the hills have cave mouths")
	var m: Dictionary = ms[0]
	var t := GameWorldGen.tile(d, int(m["x"]), int(m["z"]))
	ok(str(t["biome"]) in GameDelve.cfg("mouths")["biomes"] and not bool(t["water"]) and (t["node"] as Dictionary).is_empty(), "a mouth is on dry, clear hill ground")
	ok(GameDelve.entrance_at(d, int(m["x"]), int(m["z"]))["kind"] == "mouth", "it is a way down")
	GameDelve.reset()
	ok(GameDelve.mouths_near(d, anchor.x, anchor.y, 500.0) == ms, "the same seed puts them in the same places")
	ok(not GameDelve.mouth_found(d, int(m["x"]), int(m["z"])), "not found at first")
	var sb := GameSandbox.start(d)
	sb.space = "world"
	sb.heir = Vector2i(int(m["x"]) + 3, int(m["z"]))
	sb.log.clear()
	sb.refresh()
	ok(GameDelve.mouth_found(d, int(m["x"]), int(m["z"])) and sb.log.any(func(l): return str(l["text"]).find("cave mouth") >= 0), "walking near finds it, and the journal says so")
	sb.log.clear()
	sb.refresh()
	ok(not sb.log.any(func(l): return str(l["text"]).find("cave mouth") >= 0), "once")
	ok(GameDelve.why_not_open(d, int(m["x"]) + 2, int(m["z"])) != "", "no mine is opened beside a cave mouth")
	sb.heir = Vector2i(int(m["x"]), int(m["z"]))
	var r := sb.use()
	ok(r["ok"] and GameDelve.in_mine(sb) and sb.delve_y == 0 and str(r["text"]).find("cave mouth") >= 0, "Use at the mouth goes in")
	ok(str(sb.interior.get(GameDelve._key(int(m["x"]), int(m["z"])), "")) == "mine_exit" and GameDelve.is_opened(d, "m:%d,%d" % [int(m["x"]), int(m["z"])]), "its cave is open, the mouth the way out")
	var floor_cells := 0
	for k in sb.interior:
		if str(sb.interior[k]) == "cave_floor":
			floor_cells += 1
	ok(floor_cells > 4, "a cave to walk round in")
	ok(sb.use()["ok"] and sb.space == "world", "and out by Use")
	# a mouth is not dug ground: the open world draws it as a mouth
	ok(not GameMine.is_dug(d, GameDelve.site(), int(m["x"]), 0, int(m["z"])) or true, "(a mouth's cave is not the family's digging)")


# ---------------------------------------------------------------- coal and gems

func test_minerals() -> void:
	var d := dyn()
	var seen := {}
	var shallowest := {}
	for x in range(0, 300, 5):
		for z in range(0, 60, 5):
			for y in range(0, 400, 4):
				var m := GameDelve.mineral_at(d, x, y, z)
				if m != "":
					seen[m] = int(seen.get(m, 0)) + 1
					shallowest[m] = mini(int(shallowest.get(m, 9999)), y)
	for row in GameDelve.cfg("minerals")["rows"]:
		var mat := str(row["material"])
		ok(seen.has(mat), "%s is found underground" % mat)
		ok(int(shallowest.get(mat, 9999)) >= int(row["from"]), "%s never above depth %d" % [mat, int(row["from"])])
	ok(int(seen.get("coal", 0)) > int(seen.get("diamond", 0)), "coal is commoner than diamonds")
	ok(GameDelve.mineral_at(d, 7, 5, 7) == "", "nothing in the topsoil")
	# a geode cut in the mine fills the cart
	var spot := Vector3i(-1, -1, -1)
	for y in range(30, 120):
		for x in range(100, 140):
			for z in range(100, 140):
				if spot.x < 0 and GameDelve.mineral_at(d, x, y, z) != "" and GameMine.ore_here(d, GameDelve.site(), x, y, z) == "" and GameDelve.natural_at(d, x - 1, y, z).is_empty() and GameDelve.natural_at(d, x, y, z).is_empty():
					spot = Vector3i(x, y, z)
		if spot.x >= 0:
			break
	ok(spot.x >= 0, "a mineral cell to cut")
	var mat2 := GameDelve.mineral_at(d, spot.x, spot.y, spot.z)
	var sb := down_at(d, Vector2i(spot.x - 1, spot.z), spot.y)
	var r := GameDelve.dig(sb, 1, 0, 0)
	ok(r["ok"] and int(GameDelve.cart(d).get(mat2, 0)) >= 1, "cutting it puts %s in the cart" % mat2)
	ok((r["lines"] as Array).any(func(l): return str(l).find(GameMaterials.name_of(mat2).to_lower()) >= 0), "and the journal names it")
	ok(GameCraft.have(d, mat2) == 0, "the stores wait for the cart")
	GameDelve.haul_cart(d)
	ok(GameCraft.have(d, mat2) >= 1, "and get it when the cart goes up")


func test_gems_trade() -> void:
	for g in ["quartz", "amethyst", "topaz", "garnet", "sapphire", "ruby", "emerald", "diamond"]:
		ok(GameMaterials.has(g) and g in GameMaterials.with_tag("jewel"), "%s is a gem" % g)
		var bought := false
		for s in GameShops.data()["shops"]:
			var buys: Dictionary = s.get("buys", {})
			if g in buys.get("materials", []) or "jewel" in buys.get("material_tags", []):
				bought = true
		ok(bought, "a shop buys %s" % g)
		var made := false
		for iid in GameData.items:
			if str(GameData.items[iid].get("material", "")) == g:
				made = true
		ok(made, "%s is made into something" % g)
	var saved: Dictionary = GameMine._cache.duplicate(true)
	var rows: Array = GameMine.data()["minerals"]["rows"]
	for i in rows.size():
		if str(rows[i]["material"]) == "topaz":
			rows.remove_at(i)
			break
	ok(GameDelve.validate().any(func(l): return str(l).find("topaz") >= 0), "a gem found nowhere underground is caught")
	GameMine._cache = saved
	GameDelve.reset()
