## Woodcutting and the woods (data/world/woods.json, GameWoods): every tree of the open world is a species its biome's or area's table
## picks on a keyed hash (the same tile is the same tree for a seed, and the tile view draws its species); felling one takes world-clock
## seconds by its hardness against Strength and the best axe, wants an axe of its tier, gives logs of its wood and leaves a stump that
## grows into a sapling and then the tree again on the world calendar; a felled tile no longer blocks a walker (GameWorldGen.node_at
## stays pure); the overlay is saved small and loaded clean. Better woods make better crafted pieces and sturdier built ones, and saw
## into planks at a carpenter's. No die of the dynasty's is drawn.
## Run: godot --headless --path . -s res://tests/test_game_woodcutting.gd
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
	test_data()
	test_species()
	test_chop_rules()
	test_time_and_yield()
	test_felled_ground()
	test_regrow()
	test_saves()
	test_crafting()
	test_building()
	test_sawing()
	test_shops()
	test_companions()
	print("woodcutting tests: %d checks, %d failures" % [checks, fails])
	quit(1 if fails > 0 else 0)


func _fresh() -> GameDynasty:
	var d := GameDynasty.new_game(7, "Tess", "warrior", "faetouched", "human")
	d.pending_event = {}
	return d


func _base() -> Vector2i:
	var b := GameBuild.base()
	return Vector2i(int(b["x"]), int(b["z"]))


## The first standing tree, outward from the home town, whose species `pred` likes: the tile, or (-1, -1).
func _tree(d: GameDynasty, pred: Callable = func(_sp: String) -> bool: return true, radius: int = 160) -> Vector2i:
	var b := _base()
	for r in range(0, radius + 1):
		for dx in range(-r, r + 1):
			for dz in range(-r, r + 1):
				if maxi(absi(dx), absi(dz)) != r:
					continue
				var x := b.x + dx
				var z := b.y + dz
				if not GameWorldGen.in_bounds(x, z):
					continue
				var sp := GameWoods.species_at(d, x, z)
				if sp != "" and not GameWoods.is_down(d, x, z) and GameBuild.kind_at(d, x, GameBuild.SURFACE, z) == "" and pred.call(sp):
					return Vector2i(x, z)
	return Vector2i(-1, -1)


func _axe_tier(tier: int) -> Callable:
	return func(sp: String) -> bool: return int(GameWoods.species(sp)["axe"]) == tier


# ---------------------------------------------------------------- data

func test_data() -> void:
	ok(GameWoods.validate().is_empty(), "the shipped woods pass: %s" % str(GameWoods.validate()))
	ok(GameWilds.validate().is_empty(), "the wilds' tree tables name known species: %s" % str(GameWilds.validate()))
	ok(GameMaterials.validate().is_empty(), "the new woods are sound materials: %s" % str(GameMaterials.validate()))
	var saved: Dictionary = GameWoods.data().duplicate(true)
	GameWoods.data()["species"]["pine"]["axe"] = 9
	ok(not GameWoods.validate().is_empty(), "a species that wants an axe no item is is caught")
	GameWoods._cache = saved.duplicate(true)
	GameWoods.data()["species"]["pine"]["wood"] = "iron"
	ok(not GameWoods.validate().is_empty(), "a species whose wood is not a wood is caught")
	GameWoods._cache = saved.duplicate(true)
	GameWoods.data()["species"]["pine"]["regrow"] = [0, 3]
	ok(not GameWoods.validate().is_empty(), "a regrowth of no years is caught")
	GameWoods._cache = saved.duplicate(true)
	GameWoods.data()["text"].erase("chopped")
	ok(not GameWoods.validate().is_empty(), "a missing line is caught")
	GameWoods._cache = saved.duplicate(true)
	GameWoods.data()["slots"]["rock"] = "pine"
	ok(not GameWoods.validate().is_empty(), "a tree slot on a node that is not in worldgen.json is caught")
	GameWoods._cache = {}
	ok(GameWoods.validate().is_empty(), "and the data read again is clean")
	var wsaved: Dictionary = GameWilds.data().duplicate(true)
	GameWilds.data()["ground"]["forest"]["trees"]["oak_tree"].append({"species": "nonesuch", "w": 1.0})
	ok(not GameWilds.validate().is_empty(), "a tree table naming an unknown species is caught")
	GameWilds._cache = wsaved
	# the old ids still stand: oak and yew are materials, species and the slots' defaults
	ok(GameMaterials.has("oak") and GameMaterials.has("yew"), "oak and yew are still materials")
	ok(GameWoods.slot_default("oak_tree") == "oak" and GameWoods.slot_default("yew_tree") == "yew", "the old tree nodes default to oak and yew")
	ok(GameWoods.of_wood("oak") == "oak" and GameWoods.of_wood("yew") == "yew", "and their woods are those species'")
	# the new woods stay out of the loot generator, so drops and made-gear shelves are as they were
	for sp in GameWoods.species_ids():
		var w := str(GameWoods.species(str(sp))["wood"])
		if w != "oak" and w != "yew":
			ok(bool(GameMaterials.get_material(w).get("trade", false)), "%s is a trade material" % w)
	# better woods are better: an ironwood axe tier and a sturdiness above pine
	ok(int(GameWoods.species("ironwood")["axe"]) > int(GameWoods.species("pine")["axe"]), "ironwood wants a better axe than pine")
	ok(GameWoods.sturdy("ironwood") > GameWoods.sturdy("oak") and GameWoods.sturdy("oak") > GameWoods.sturdy("pine"), "and builds sturdier")
	ok(GameMaterials.tier_of("silverbark") > GameMaterials.tier_of("oak"), "a rare wood is of a higher tier")


# ---------------------------------------------------------------- species

func test_species() -> void:
	var d := _fresh()
	var b := _base()
	var seen := {}
	var looks_ok := true
	var same := true
	var in_table := true
	var n := 0
	for z in range(b.y - 120, b.y + 120, 3):
		for x in range(b.x - 120, b.x + 120, 3):
			if not GameWorldGen.in_bounds(x, z):
				continue
			var t := GameWorldGen.tile(d, x, z)
			var sp := GameWoods.species_at(d, x, z, t)
			if sp == "":
				continue
			n += 1
			seen[sp] = true
			if GameWoods.look_of(d, x, z, t) != GameWoods.glyph_of(sp):
				looks_ok = false
			if GameWilds.tree_species(d.seed_value, GameWorldGen.tile(d, x, z)) != sp:
				same = false
			if not _grows_in(sp, t):
				in_table = false
	ok(n > 50, "the land round home has trees (%d)" % n)
	ok(seen.size() >= 3, "of several species: %s" % str(seen.keys()))
	ok(looks_ok, "each is drawn as its species")
	ok(same, "the same tile is the same species every time (a keyed hash)")
	ok(in_table, "each species is one its biome's or area's table names")
	var d2 := GameDynasty.new_game(7, "Other", "mage", "faetouched", "human")
	var agree := true
	for z in range(b.y - 60, b.y + 60, 4):
		for x in range(b.x - 60, b.x + 60, 4):
			if GameWorldGen.in_bounds(x, z) and GameWoods.species_at(d, x, z) != GameWoods.species_at(d2, x, z):
				agree = false
	ok(agree, "another house of the same seed sees the same trees")
	# the world's own node is untouched: node_at still places the old oak or yew node there
	var at := _tree(d)
	var node := GameWorldGen.node_at(d, at.x, at.y, GameWorldGen.biome_at(d.seed_value, at.x, at.y), GameWorldGen.water_at(d.seed_value, at.x, at.y))
	ok(str(node.get("kind", "")) in ["oak_tree", "yew_tree"], "GameWorldGen.node_at still gives the tree node")


func _grows_in(sp: String, t: Dictionary) -> bool:
	var kind := str(t["node"]["kind"])
	if GameWoods.slot_default(kind) == sp:
		return true
	var tables: Array = [GameWilds.data()["ground"].get(str(t["biome"]), {}).get("trees", {})]
	for a in GameWilds.data()["areas"]:
		tables.append(GameWilds.data()["areas"][a].get("trees", {}))
	for tb in tables:
		for row in tb.get(kind, []):
			if str(row["species"]) == sp:
				return true
	return false


# ---------------------------------------------------------------- chopping

func test_chop_rules() -> void:
	var d := _fresh()
	d.heir.inventory = d.heir.inventory.filter(func(i): return GameWoods.axe_of(str(i)).is_empty())
	ok(int(GameWoods.best_axe(d.heir)["tier"]) == 0 and str(GameWoods.best_axe(d.heir)["id"]) == "", "a heir with no axe has bare hands")
	var hard := _tree(d, func(sp: String) -> bool: return int(GameWoods.species(sp)["axe"]) >= 1)
	ok(hard.x >= 0, "a tree that wants an axe is near home")
	var sp := GameWoods.species_at(d, hard.x, hard.y)
	var rng := d.rng.state
	var r := GameWoods.chop(d, hard.x, hard.y)
	ok(not bool(r["ok"]) and str(r["text"]).contains(GameWoods.axe_name(int(GameWoods.species(sp)["axe"]))), "without one it is refused, naming the axe: %s" % r["text"])
	ok(not GameWoods.is_down(d, hard.x, hard.y), "and the tree stands")
	d.heir.inventory.append("hatchet")
	ok(int(GameWoods.best_axe(d.heir)["tier"]) == 1, "a hatchet is a tier 1 axe")
	d.heir.inventory.append("mithril_axe")
	ok(str(GameWoods.best_axe(d.heir)["id"]) == "mithril_axe", "the best axe carried is the one used")
	var had := GameCraft.have(d, str(GameWoods.species(sp)["wood"]))
	r = GameWoods.chop(d, hard.x, hard.y)
	ok(bool(r["ok"]), "with the axe it is felled: %s" % r["text"])
	ok(str(r["species"]) == sp and str(r["material"]) == str(GameWoods.species(sp)["wood"]), "logs of its own wood")
	ok(GameCraft.have(d, str(r["material"])) == had + int(r["n"]), "go into the stores")
	ok(d.felled.has(GameWoods.key(hard.x, hard.y)), "the tile is marked felled")
	ok(GameWoods.stage(d, hard.x, hard.y) == "stump", "and is a stump")
	ok(d.rng.state == rng, "no dice of the dynasty's are drawn")
	var again := GameWoods.chop(d, hard.x, hard.y)
	ok(not bool(again["ok"]) and str(again["text"]) == GameWoods.text("felled_already"), "a stump cannot be felled again")
	ok(str(GameWoods.chop(d, -5, -5)["text"]) == GameWoods.text("no_tree"), "nor a tile with no tree")
	# an axe in a bag counts
	var d2 := _fresh()
	d2.heir.inventory = d2.heir.inventory.filter(func(i): return GameWoods.axe_of(str(i)).is_empty())
	d2.heir.bags["satchel#1"] = ["steel_axe"]
	ok(int(GameWoods.best_axe(d2.heir)["tier"]) == 3, "an axe in a bag is carried")
	# the nearest standing tree in reach
	var near := GameWoods.nearest(d, hard.x + 1, hard.y)
	ok(near.is_empty() or Vector2i(int(near["x"]), int(near["z"])) != hard, "a felled tree is not the nearest tree")


func test_time_and_yield() -> void:
	var d := _fresh()
	var bare := {"id": "", "tier": 0, "speed": float(GameWoods.setting("bare_speed"))}
	var iron := GameWoods.axe_of("iron_axe")
	var mith := GameWoods.axe_of("mithril_axe")
	ok(GameWoods.seconds(d, "oak", bare) > GameWoods.seconds(d, "oak", iron) and GameWoods.seconds(d, "oak", iron) > GameWoods.seconds(d, "oak", mith), "a better axe fells faster")
	ok(GameWoods.seconds(d, "ironwood", iron) > GameWoods.seconds(d, "pine", iron), "a harder wood takes longer")
	var slow := GameWoods.seconds(d, "ironwood", iron)
	d.heir.training["str"] = float(d.heir.training.get("str", 0.0)) + 40.0
	ok(GameWoods.seconds(d, "ironwood", iron) < slow, "a stronger heir fells faster")
	ok(GameWoods.seconds(d, "pine", mith) >= float(GameWoods.setting("min_seconds")), "never under the least time")
	# the world clock runs for it
	var d2 := _fresh()
	d2.heir.inventory.append("mithril_axe")
	var at := _tree(d2)
	var before := d2.world_seconds
	var r := GameWoods.chop(d2, at.x, at.y)
	ok(bool(r["ok"]) and is_equal_approx(d2.world_seconds - before, float(r["seconds"])), "the seconds it takes pass on the world clock (%.1f)" % float(r["seconds"]))
	var y: Array = GameWoods.species(str(r["species"]))["yield"]
	ok(int(r["n"]) >= 1 and int(r["n"]) <= int(ceil(float(y[1]) * 2.0)), "the logs are within the species' yield")
	# the same tree in the same year gives the same logs
	ok(GameWoods.logs(d2, str(r["species"]), at.x, at.y) == GameWoods.logs(d2, str(r["species"]), at.x, at.y), "the yield is keyed, not rolled on the house's dice")


func test_felled_ground() -> void:
	var d := _fresh()
	d.heir.inventory.append("mithril_axe")
	var at := _tree(d)
	ok(bool(GamePath.world_ground(d)["surface"].call(at.x, at.y)["block"]), "a standing tree blocks a walker")
	var stamp := GamePath.ground_stamp(d)
	GameWoods.chop(d, at.x, at.y)
	ok(not bool(GamePath.world_ground(d)["surface"].call(at.x, at.y)["block"]), "a felled one does not")
	ok(GamePath.ground_stamp(d) != stamp, "and the pathing cache sees the ground changed")
	var node := GameWorldGen.node_at(d, at.x, at.y, GameWorldGen.biome_at(d.seed_value, at.x, at.y), GameWorldGen.water_at(d.seed_value, at.x, at.y))
	ok(not node.is_empty(), "GameWorldGen.node_at is pure: the node is still there underneath")
	ok(GameWoods.look_of(d, at.x, at.y) == "stump", "it is drawn as a stump")
	ok(GameWorldGen.tile(d, at.x, at.y)["node"] == node, "the tile itself is as it was")


func test_regrow() -> void:
	var d := _fresh()
	d.heir.inventory.append("mithril_axe")
	var at := _tree(d)
	var sp := GameWoods.species_at(d, at.x, at.y)
	var r := GameWoods.regrow(sp)
	GameWoods.chop(d, at.x, at.y)
	var felled_at := float(d.felled[GameWoods.key(at.x, at.y)])
	ok(GameWoods.stage(d, at.x, at.y) == "stump" and GameWoods.years_left(d, at.x, at.y) >= 1, "a fresh stump")
	ok(GameWoods.hint(d, at.x, at.y).contains("stump") or not GameWoods.nearest(d, at.x, at.y).is_empty(), "the place line names a stump beside the heir")
	d.world.year = felled_at + float(r[0]) + 0.01
	ok(GameWoods.stage(d, at.x, at.y) == "sapling" and GameWoods.look_of(d, at.x, at.y) == "sapling", "after its stump years it is a sapling")
	ok(not bool(GamePath.world_ground(d)["surface"].call(at.x, at.y)["block"]), "a sapling does not block")
	ok(GameWoods.is_down(d, at.x, at.y), "nor can it be felled")
	d.world.year = felled_at + float(r[0]) + float(r[1]) + 0.01
	ok(GameWoods.stage(d, at.x, at.y) == "" and not GameWoods.is_down(d, at.x, at.y), "after its sapling years the tree stands again")
	ok(GameWoods.look_of(d, at.x, at.y) == GameWoods.glyph_of(sp), "drawn as its species")
	ok(bool(GamePath.world_ground(d)["surface"].call(at.x, at.y)["block"]), "and blocking the way")
	ok(GameWoods.why_not(d, at.x, at.y) == "", "and can be felled again")
	# the calendar itself moves it on
	var d2 := _fresh()
	d2.heir.inventory.append("mithril_axe")
	var at2 := _tree(d2)
	GameWoods.chop(d2, at2.x, at2.y)
	var r2 := GameWoods.regrow(GameWoods.species_at(d2, at2.x, at2.y))
	d2.pass_time(float(r2[0]) + float(r2[1]) + 1.0)
	ok(GameWoods.stage(d2, at2.x, at2.y) == "", "years passing on the world clock grow it back")


# ---------------------------------------------------------------- saves

func test_saves() -> void:
	var d := _fresh()
	var plain := d.to_dict()
	ok(not plain.has("felled") and not plain.has("timber"), "a house that never felled or built in another wood saves as before")
	var back := GameDynasty.from_dict(plain)
	ok(back.felled.is_empty() and back.timber.is_empty(), "an old save loads with nothing felled")
	d.heir.inventory.append("mithril_axe")
	var at := _tree(d)
	GameWoods.chop(d, at.x, at.y)
	var saved: Variant = JSON.parse_string(JSON.stringify(d.to_dict()))
	var d2 := GameDynasty.from_dict(saved)
	ok(d2.felled.size() == 1 and is_equal_approx(float(d2.felled[GameWoods.key(at.x, at.y)]), float(d.felled[GameWoods.key(at.x, at.y)])), "a felled tree round-trips")
	ok(GameWoods.stage(d2, at.x, at.y) == "stump", "and is still a stump")
	var y := float(d.world.year)
	var bad := GameWoods.load_felled({"1,2": y - 1.0, "nonsense": 1.0, "3,4": "x", "5,6": INF, "-9999,5": y, "7,8": y + 50.0, "9,10": y - 999.0}, y)
	ok(bad.has("1,2") and bad.size() == 2, "bad keys, years and places are dropped: %s" % str(bad))
	ok(is_equal_approx(float(bad["7,8"]), y), "a year to come is held at now")
	ok(GameWoods.load_felled("junk", y).is_empty() and GameWoods.load_felled(null, y).is_empty(), "a felled record that is not a table loads empty")
	var built := {GameBuild.key(1, GameBuild.SURFACE, 2): "wall", GameBuild.key(3, GameBuild.SURFACE, 4): "wall"}
	var t := GameWoods.load_timber({GameBuild.key(1, GameBuild.SURFACE, 2): "pine", GameBuild.key(3, GameBuild.SURFACE, 4): "iron", GameBuild.key(9, GameBuild.SURFACE, 9): "pine"}, built)
	ok(t.size() == 1 and str(t[GameBuild.key(1, GameBuild.SURFACE, 2)]) == "pine", "timber only for built pieces and woods: %s" % str(t))
	ok(GameRepair.load_state({GameBuild.key(1, GameBuild.SURFACE, 2): 3}, built, {GameBuild.key(1, GameBuild.SURFACE, 2): "ironwood"}).size() == 1, "damage past max_damage stands on a sturdy wood")
	ok(GameRepair.load_state({GameBuild.key(1, GameBuild.SURFACE, 2): 3}, built).is_empty(), "but not on a plain one")


# ---------------------------------------------------------------- crafting and building

func test_crafting() -> void:
	var d := _fresh()
	ok(GameWoods.craft_bonus("iron", "sword") == 0 and GameWoods.craft_bonus("oak", "bow") == 0, "a metal, or plain oak, adds nothing")
	ok(GameCraft.quality(d, "yew", "bow") > GameCraft.quality(d, "oak", "bow"), "a yew bow is better made than an oak one")
	ok(GameWoods.craft_bonus("ash", "bow") == int(GameWoods.species("ash")["craft_quality"]) + int(GameCraft.setting("prefer_quality")), "a bow wants a springy wood")
	ok(GameWoods.craft_bonus("silverbark", "staff") > GameWoods.craft_bonus("silverbark", "bow"), "a staff wants a magic one")
	ok(GameCraft.quality(d, "iron", "sword") == GameCraft.quality(d), "nothing else changes")
	ok("bow" in GameWoods.best_forms("yew") and "staff" in GameWoods.best_forms("ebony"), "what each wood is best for")
	ok("ash" in GameCraft.materials_for("bow"), "the new woods can be made into a bow")
	GameCraft.add_material(d, "yew", 20)
	GameCraft.add_material(d, "oak", 20)
	d.heir.gold = 5000
	var py := GameCraft.plan(d, "bow", "yew", [])
	var po := GameCraft.plan(d, "bow", "oak", [])
	ok(int(py.get("quality", 0)) > int(po.get("quality", 0)), "and the forge's plan says so (%d against %d)" % [int(py.get("quality", 0)), int(po.get("quality", 0))])


## A wall spot near home: claimable, dry and open.
func _wall_spot(d: GameDynasty) -> Vector2i:
	var b := _base()
	for r in range(2, 60):
		for dx in range(-r, r + 1):
			for dz in range(-r, r + 1):
				if maxi(absi(dx), absi(dz)) != r:
					continue
				if GameBuild.check(d, "wall", b.x + dx, GameBuild.SURFACE, b.y + dz) == "":
					return Vector2i(b.x + dx, b.y + dz)
	return Vector2i(-1, -1)


func test_building() -> void:
	var d := _fresh()
	for m in GameWoods.held(d):
		GameCraft.add_material(d, str(m["id"]), -int(m["n"]))
	GameCraft.add_material(d, "planks", 10)
	var at := _wall_spot(d)
	ok(at.x >= 0, "a wall can be paid in planks alone")
	var r := GameBuild.place(d, "wall", at.x, GameBuild.SURFACE, at.y)
	var k := GameBuild.key(at.x, GameBuild.SURFACE, at.y)
	ok(bool(r["ok"]) and GameCraft.have(d, "planks") == 8 and str(d.timber.get(k, "")) == "planks", "it is built of planks and says so")
	GameCraft.add_material(d, "planks", -GameCraft.have(d, "planks"))
	var miss := GameBuild.check(d, "wall", at.x + 1, GameBuild.SURFACE, at.y)
	ok(miss.contains("oak"), "with no wood at all the listed wood is what is missing: %s" % miss)
	# a sturdy wood takes more hurt before it is wrecked
	GameCraft.add_material(d, "ironwood", 10)
	GameCraft.add_material(d, "oak", 10)
	var spot2 := _wall_spot(d)
	var r2 := GameBuild.place(d, "wall", spot2.x, GameBuild.SURFACE, spot2.y, "ironwood")
	var k2 := GameBuild.key(spot2.x, GameBuild.SURFACE, spot2.y)
	ok(bool(r2["ok"]) and str(d.timber.get(k2, "")) == "ironwood" and GameCraft.have(d, "ironwood") == 8 and GameCraft.have(d, "oak") == 10, "the wood the player picks is the one spent")
	ok(GameRepair.max_for(d, k2) == int(GameRepair.setting("max_damage")) + GameWoods.sturdy("ironwood"), "an ironwood wall takes more hurt")
	var h := GameRepair.hurt(d, spot2.x, GameBuild.SURFACE, spot2.y, int(GameRepair.setting("max_damage")))
	ok(not bool(h["wrecked"]) and d.built.has(k2), "what wrecks an oak wall leaves it standing")
	var cost := GameRepair.cost(d, spot2.x, GameBuild.SURFACE, spot2.y)
	ok((cost["materials"] as Dictionary).has("ironwood") and not (cost["materials"] as Dictionary).has("oak"), "it is mended in its own wood: %s" % str(cost))
	var spot3 := _wall_spot(d)
	GameBuild.place(d, "wall", spot3.x, GameBuild.SURFACE, spot3.y, "oak")
	var k3 := GameBuild.key(spot3.x, GameBuild.SURFACE, spot3.y)
	ok(not d.timber.has(k3), "a piece of its listed wood keeps no timber record")
	var h3 := GameRepair.hurt(d, spot3.x, GameBuild.SURFACE, spot3.y, int(GameRepair.setting("max_damage")))
	ok(bool(h3["wrecked"]) and not d.built.has(k3), "an oak wall is wrecked by the same")
	var before := GameCraft.have(d, "ironwood")
	var rm := GameBuild.remove(d, spot2.x, GameBuild.SURFACE, spot2.y)
	ok(bool(rm["ok"]) and GameCraft.have(d, "ironwood") == before + 1 and not d.timber.has(k2), "taking it down gives back its own wood")
	# the stores' order with nothing picked: the listed wood first
	var d3 := _fresh()
	GameCraft.add_material(d3, "oak", 10)
	GameCraft.add_material(d3, "pine", 10)
	var paid := GameWoods.pay(d3, {"oak": 2}, "")
	ok(str(paid["wood"]) == "oak" and int(paid["cost"]["oak"]) == 2, "the listed wood is drawn on first")
	ok(str(GameWoods.pay(d3, {"oak": 2}, "pine")["wood"]) == "pine", "a picked wood is used")
	ok(not bool(GameWoods.pay(d3, {"oak": 20}, "pine")["ok"]), "and a picked wood that is short is refused")
	ok(str(GameWoods.pay(d3, {"iron": 1}, "pine")["wood"]) == "", "a cost with no wood is left as it is")


func test_sawing() -> void:
	var d := _fresh()
	d.world.location = "hearthmere"
	var day := float(GameDay.setting("day_seconds"))
	d.world_seconds = fposmod(12.0 / 24.0 - float(GameDay.setting("start_phase")), 1.0) * day
	GameCraft.add_material(d, "pine", 5)
	d.heir.gold = 100
	var p := GameWoods.saw_plan(d, "pine", 5)
	ok(bool(p["ok"]) and str(p["plank"]) == "planks" and int(p["planks"]) == 5 * int(GameWoods.setting("saw_yield")), "pine saws into planks at the carpenter's")
	var gold := d.heir.gold
	var line := GameWoods.saw(d, "pine", 5)
	ok(GameCraft.have(d, "pine") == 0 and GameCraft.have(d, "planks") == int(p["planks"]) and d.heir.gold == gold - int(p["fee"]), "the logs and the fee are spent: %s" % line)
	GameCraft.add_material(d, "ironwood", 2)
	ok(str(GameWoods.saw_plan(d, "ironwood", 2)["plank"]) == "heartwood_planks", "a fine wood saws into heartwood planks")
	ok(GameWoods.saw(d, "iron", 1) == GameWoods.text("saw_none", {"wood": "iron"}), "a metal is not sawn")
	d.world_seconds = fposmod(0.0 - float(GameDay.setting("start_phase")), 1.0) * day
	ok(GameWoods.saw(d, "ironwood", 2) == GameWoods.text("saw_shut"), "not while the carpenter is shut")
	d.world.location = "nowhere_town"
	ok(GameWoods.saw(d, "ironwood", 2) == GameWoods.text("saw_where"), "nor where there is no carpenter")


func test_shops() -> void:
	var axes := {}
	for y in range(0, 12):
		for e in GameShopStock.build(7, 1, "hearthmere", 3, "carpenter", y, "spring"):
			if not GameWoods.axe_of(str(e["id"])).is_empty():
				axes[str(e["id"])] = true
	ok(axes.has("hatchet") and axes.has("iron_axe"), "the carpenter sells axes: %s" % str(axes.keys()))
	var d := _fresh()
	d.world.location = "hearthmere"
	GameCraft.add_material(d, "ash", 3)
	var sells := GameShops.sellable_materials(d, "carpenter").map(func(m): return str(m["id"]))
	ok("ash" in sells, "and buys any wood")


func test_companions() -> void:
	var d := _fresh()
	d.heir.inventory.append("mithril_axe")
	var at := _tree(d)
	var found := GameCompanions.scan(d, Vector2(at.x, at.y)).filter(func(n): return int(n["x"]) == at.x and int(n["z"]) == at.y)
	var gatherable := not found.is_empty()
	GameWoods.chop(d, at.x, at.y)
	ok(GameCompanions.depleted(d, at.x, at.y), "a felled tree counts as gathered for the companions")
	var after := GameCompanions.scan(d, Vector2(at.x, at.y)).filter(func(n): return int(n["x"]) == at.x and int(n["z"]) == at.y)
	ok(after.is_empty(), "so they leave the stump alone (it was gatherable before: %s)" % str(gatherable))
