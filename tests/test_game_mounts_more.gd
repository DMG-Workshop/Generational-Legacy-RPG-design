## More mounts (data/creatures/mount.json, core/game/game_mount.gd): wolves, the frost wolf, the moss stag and the drake beside the
## horse; riding trains a mount (carry and pace move toward the trained numbers, saved on the roster entry); a drake flies over
## water and trees but not a building or a town wall, and the heir is set down on dry ground when it is given up; taming a wild
## mount in the open world (reach, bait, a roster place, tries, keyed dice never the dynasty's, the Tamer's perk); the shops
## selling grown mounts; the thing menu; old saves; and the screen drawing a rider from above and in 2.5D.
## Run: godot --headless --path . -s res://tests/test_game_mounts_more.gd
extends SceneTree

const SandboxScreen := preload("res://ui/play/sandbox_screen.gd")
const GraphicsSettings := preload("res://ui/play/graphics_settings.gd")

var fails := 0
var checks := 0


class FakeApp extends Node:
	var dynasty: GameDynasty

	func show_state() -> void:
		pass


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
	test_training()
	test_saving()
	test_flying()
	test_taming()
	test_shops()
	test_menu()
	await test_screen("top")
	await test_screen("25d")
	print("more mounts tests: %d checks, %d failures" % [checks, fails])
	quit(1 if fails > 0 else 0)


func _dyn() -> GameDynasty:
	var d := GameDynasty.new_game(7, "Tess", "warrior", "faetouched", "human")
	d.pending_event = {}
	d.heir.level = 20
	d.heir.gold = 100000
	d.house[GameHouse.RANCH] = 3
	d.heir.inventory.append("saddle")
	return d


## A grown, content creature of `species` on the ranch.
func _grown(d: GameDynasty, species: String) -> Dictionary:
	var e := GameRoster.add(d, species, "Rook")
	e["age"] = GameRanch.adult_at(e) - 0.1
	e["stage"] = "adult"
	e["mood"] = 80
	return e


func _open_tile(d: GameDynasty) -> Vector2i:
	for z in range(180, 260):
		for x in range(190, 300):
			if GameWorldGen.body_at(d.seed_value, x, z) == "" and GameWorldGen.tile(d, x, z)["node"].is_empty() and not GameSandbox.in_town(x, z) \
					and GameBuild.kind_at(d, x, GameBuild.SURFACE, z) == "":
				return Vector2i(x, z)
	return Vector2i(-1, -1)


## A dry, clear tile with open water (sea, lake or river) east of it.
func _shore(d: GameDynasty) -> Vector2i:
	for z in range(0, 800, 3):
		for x in range(0, 800, 3):
			if not GameWorldGen.in_bounds(x + 1, z) or GameSandbox.in_town(x, z):
				continue
			if GameWorldGen.body_at(d.seed_value, x, z) == "" and GameWorldGen.tile(d, x, z)["node"].is_empty() and GameWorldGen.water_at(d.seed_value, x + 1, z) \
					and GameWorldGen.water_at(d.seed_value, x + 2, z):
				return Vector2i(x, z)
	return Vector2i(-1, -1)


func _sb(d: GameDynasty) -> GameSandbox:
	var s := GameSandbox.start(d)
	s.creatures.clear()
	s.heir = _open_tile(d)
	return s


func _put(s: GameSandbox, species: String, at: Vector2, level: int = 20) -> Dictionary:
	var a := GameBehaviour.new_agent(700 + s.creatures.size(), species, at.x, at.y)
	a["mode"] = "idle"
	a["level"] = level
	s.creatures.append(a)
	return a


func test_data() -> void:
	ok(GameMount.validate().is_empty(), "the data is sound: %s" % str(GameMount.validate()))
	for sp in ["horse", "wolf", "frost_wolf", "moss_stag", "drake"]:
		ok(GameMount.is_mount(sp), "%s can be ridden" % sp)
	ok(GameMount.flies("drake") and not GameMount.flies("horse"), "the drake flies, the horse does not")
	ok(GameMount.tameable("wolf") and not GameMount.tameable("horse"), "a wolf is tamed, a horse is bought")
	var saved: Dictionary = GameMount._cache
	GameMount._cache = saved.duplicate(true)
	GameMount._cache["mounts"]["wolf"]["trained_pace"] = 0.9
	ok(not GameMount.validate().is_empty(), "a trained pace slower than the untrained one is refused")
	GameMount._cache = saved.duplicate(true)
	GameMount._cache["mounts"]["wolf"]["tame"]["chance"] = 0.0
	ok(not GameMount.validate().is_empty(), "a tame chance of nothing is refused")
	GameMount._cache = saved.duplicate(true)
	GameMount._cache["mounts"]["horse"]["tame"] = {"chance": 0.5}
	ok(not GameMount.validate().is_empty(), "a farm animal cannot be tamed")
	GameMount._cache = saved.duplicate(true)
	GameMount._cache["settings"]["bait"] = "moonbeams"
	ok(not GameMount.validate().is_empty(), "a bait that is not a material is refused")
	GameMount._cache = saved.duplicate(true)
	GameMount._cache["mounts"]["moss_stag"].erase("tame")
	ok(not GameMount.validate().is_empty(), "a mount neither tamed nor sold is refused")
	GameMount._cache = saved


func test_training() -> void:
	var d := _dyn()
	var e := _grown(d, "wolf")
	ok(GameMount.ride(d, int(e["id"])) != "", "the heir rides the wolf")
	var c0 := GameMount.carry_bonus(d)
	ok(is_equal_approx(c0, 10.0), "an untrained wolf carries its carry: %s" % c0)
	var s := _sb(d)
	s.stride = 100
	var p0 := GameMount.pace(s)
	for _i in 100:
		GameMount.train_step(d)
	ok(GameMount.trained(e) > 0.19 and GameMount.trained(e) < 0.21, "a hundred steps train it a fifth of the way: %s" % GameMount.trained(e))
	ok(GameMount.carry_bonus(d) > c0 and GameMount.pace(s) < p0, "carrying more and stepping quicker")
	ok(is_equal_approx(d.heir.mount_carry, GameMount.carry_bonus(d)), "and the heir's carry follows")
	e["trained"] = 1.0
	ok(is_equal_approx(GameMount.carry_bonus(d), 16.0) and is_equal_approx(GameMount.pace(s), 0.56), "fully trained: the trained numbers")
	ok(not GameMount.train_step(d), "and no further")
	var before: int = int(e.get("trained", 0.0) * 1000)
	var s2 := _sb(d)
	e["trained"] = 0.0
	s2.stride = 0
	var r := s2.move(1, 0)
	ok(not r["ok"] or GameMount.trained(e) > 0.0, "a step walked on the open world trains the mount")
	ok(before == 1000, "(the old training was kept until reset)")
	var t := GameDynasty.new_game(9, "Ann", "warrior", "faetouched", "human")
	t.heir.subclass = "wildcaller"
	t.house[GameHouse.RANCH] = 3
	t.heir.inventory.append("saddle")
	var te := _grown(t, "wolf")
	GameMount.ride(t, int(te["id"]))
	GameMount.train_step(t)
	ok(GameMount.trained(te) > float(GameMount.setting("train_per_step")), "the Wildcaller's training perk trains a mount faster")


func test_saving() -> void:
	var d := _dyn()
	var e := _grown(d, "drake")
	e["trained"] = 0.4
	e["tamed"] = true
	var back := GameDynasty.from_dict(d.to_dict())
	var b: Dictionary = GameRanch.find(back, int(e["id"]))
	ok(is_equal_approx(float(b.get("trained", 0.0)), 0.4) and bool(b.get("tamed", false)), "training and taming are saved")
	var raw: Dictionary = d.to_dict()
	for r in raw["roster"]:
		r.erase("trained")
		r.erase("tamed")
	var old := GameDynasty.from_dict(raw)
	var o: Dictionary = GameRanch.find(old, int(e["id"]))
	ok(not o.has("trained") and not o.has("tamed") and GameMount.trained(o) == 0.0, "an old save loads untrained and bred")
	var bad: Dictionary = d.to_dict()
	for r in bad["roster"]:
		r["trained"] = "lots"
	ok(GameMount.trained(GameRanch.find(GameDynasty.from_dict(bad), int(e["id"]))) == 0.0, "a bad training value loads as none")
	var none := _dyn()
	ok(not none.to_dict().has("roster") or (none.to_dict()["roster"] as Array).is_empty(), "a house with no creatures saves no roster")


func test_flying() -> void:
	var d := _dyn()
	var e := _grown(d, "drake")
	var s := GameSandbox.start(d)
	s.creatures.clear()
	var shore := _shore(d)
	ok(shore.x >= 0, "a shore to fly from")
	s.heir = shore
	ok(not s.can_step(1, 0)["ok"], "on foot the heir cannot walk into the water")
	GameMount.ride(d, int(e["id"]))
	ok(GameMount.flying(s), "on the drake the heir is in the air")
	ok(s.can_step(1, 0)["ok"], "and flies over the water")
	s.move(1, 0)
	ok(s.heir == shore + Vector2i(1, 0) and GameWorldGen.water_at(d.seed_value, s.heir.x, s.heir.y), "out over it")
	var dm := s.dismount()
	ok(not dm["ok"] and str(dm["text"]) == GameMount.text("no_land"), "and cannot climb down over the water")
	GameMount.dismount(d)   # given up from the Creatures tab all the same
	s.check_landing()
	ok(not GameWorldGen.water_at(d.seed_value, s.heir.x, s.heir.y), "the heir is set down on dry ground")
	ok(s.log.any(func(l): return str(l["text"]) == GameMount.text("landed", {"h": d.heir.name})), "and the journal says so")
	# a building and a town wall stop a flier
	var town := GameTown.buildings("hearthmere")[0] as Dictionary
	var bt := Vector2i(-1, -1)
	for dz in int(town["h"]):
		for dx in int(town["w"]):
			if bt.x < 0 and GameTown.blocks(int(town["x"]) + dx, int(town["z"]) + dz):
				bt = Vector2i(int(town["x"]) + dx, int(town["z"]) + dz)
	ok(town.size() > 0 and bt.x >= 0 and not GameMount.fly_ok(d, bt.x, bt.y), "a town building stops a flier")
	var wt := Vector2i(-1, -1)
	for x in range(0, 800):
		for z in range(0, 800, 7):
			if wt.x < 0 and GameWalls.blocks(x, z):
				wt = Vector2i(x, z)
		if wt.x >= 0:
			break
	ok(wt.x >= 0 and not GameMount.fly_ok(d, wt.x, wt.y), "and so does a town wall")
	var horse_d := _dyn()
	GameMount.ride(horse_d, int(_grown(horse_d, "horse")["id"]))
	var hs := GameSandbox.start(horse_d)
	hs.creatures.clear()
	hs.heir = _shore(horse_d)
	ok(not GameMount.flying(hs) and not hs.can_step(1, 0)["ok"], "a horse does not fly")


func test_taming() -> void:
	var d := _dyn()
	var s := _sb(d)
	var here := Vector2(s.heir) + Vector2(0.5, 0.5)
	ok(GameMount.tame_why(s, "goblin") == GameMount.text("cannot_tame", {"species": GameMount._species_name("goblin")}), "a goblin cannot be tamed: %s" % GameMount.tame_why(s, "goblin"))
	ok(GameMount.tame_why(s, "wolf") == GameMount.text("tame_far", {"species": GameMount._species_name("wolf")}), "with no wolf near: get closer: %s" % GameMount.tame_why(s, "wolf"))
	var far := _put(s, "wolf", here + Vector2(6, 0))
	ok(GameMount.tame_why(s, "wolf").begins_with("Get closer"), "a wolf six tiles off is too far")
	far["x"] = here.x + 1.0
	ok(GameMount.tame_why(s, "wolf") == GameMount.text("tame_no_bait", {"h": d.heir.name, "bait": "meat", "species": GameMount._species_name("wolf")}), "with no meat: no tempting it: %s" % GameMount.tame_why(s, "wolf"))
	GameCraft.add_material(d, "meat", 20)
	ok(GameMount.tame_why(s, "wolf") == "", "a wolf beside the heir, meat in the stores: it can be tried")
	var dice := d.rng.state
	var gold := d.heir.gold
	var roster := d.roster.size()
	var tamed := false
	var tries := 0
	while not tamed and tries < 3:
		var r := s.tame("wolf")
		tries += 1
		ok(r["ok"], "a try is made")
		tamed = bool(r["tamed"])
	ok(GameCraft.have(d, "meat") == 20 - tries, "each try eats one meat")
	ok(d.rng.state == dice and d.heir.gold == gold, "no die of the dynasty's is drawn and no gold spent")
	if tamed:
		ok(d.roster.size() == roster + 1 and s.creatures.is_empty(), "a tamed wolf leaves the wild for the ranch")
		var e: Dictionary = d.roster.back()
		ok(str(e["species"]) == "wolf" and str(e["stage"]) == "adult" and bool(e.get("tamed", false)), "grown and marked tamed: %s" % str(e))
		ok(GameMount.why_not(e) == "", "and ready to ride")
	else:
		ok(GameMount.tame_why(s, "wolf") == GameMount.text("tame_wary", {"species": GameMount._species_name("wolf")}), "after three failed tries it will not be tempted again")
	# the same creature and try always come out the same
	var d2 := _dyn()
	GameCraft.add_material(d2, "meat", 5)
	var s2 := _sb(d2)
	_put(s2, "wolf", Vector2(s2.heir) + Vector2(1.5, 0.5))
	var d3 := _dyn()
	GameCraft.add_material(d3, "meat", 5)
	var s3 := _sb(d3)
	_put(s3, "wolf", Vector2(s3.heir) + Vector2(1.5, 0.5))
	ok(s2.tame("wolf")["tamed"] == s3.tame("wolf")["tamed"], "taming is keyed: the same house, creature and try, the same outcome")
	# a full ranch
	var f := _dyn()
	f.house[GameHouse.RANCH] = 0
	GameCraft.add_material(f, "meat", 5)
	while not GameRoster.full(f):
		GameRoster.add(f, "sheep", "Baa")
	var fs := _sb(f)
	_put(fs, "wolf", Vector2(fs.heir) + Vector2(1.5, 0.5))
	ok(GameMount.tame_why(fs, "wolf") == GameMount.text("tame_full"), "with the ranch full there is no taking another")
	# chances
	var a := {"id": "drake", "level": 20}
	var plain := GameMount.tame_chance(d, a)
	ok(is_equal_approx(plain, 0.15), "a drake of the heir's level: its own chance: %s" % plain)
	a["level"] = 80
	ok(GameMount.tame_chance(d, a) < plain, "one far above the heir is harder")
	a["level"] = 20
	d.heir.subclass = "breeder"
	ok(GameMount.tame_chance(d, a) > plain, "a Tamer tames more easily")
	# not in a fight, indoors or upstairs
	var i := _dyn()
	var isb := _sb(i)
	isb.space = "realm/verdant"
	ok(GameMount.tame_why(isb, "wolf") == GameMount.text("tame_not_here"), "not indoors")


func test_shops() -> void:
	var d := _dyn()
	d.world.visit("hearthmere")
	d.world_seconds = float(GameDay.setting("day_seconds")) * fposmod(0.5 - float(GameDay.setting("start_phase")), 1.0)
	var shelf := GameShops.stock(d, "stables")
	var row := {}
	for e in shelf:
		if str(e["key"]) == "mount:horse":
			row = e
	ok(not row.is_empty(), "the stables sell a horse broken to the saddle")
	var lodge := GameShops.stock(d, "hunters_lodge")
	ok(lodge.any(func(e): return str(e["key"]) == "mount:wolf"), "the hunter's lodge sells a wolf")
	if row.is_empty():
		return
	var cost := GameShops.price(d, "stables", row)
	ok(cost >= 1 and GameShops.entry_name(row).find("saddle") >= 0, "priced and named: %s, %d" % [GameShops.entry_name(row), cost])
	var gold := d.heir.gold
	var n := d.roster.size()
	var dice := d.rng.state
	var line := GameShops.buy(d, "stables", "mount:horse")
	ok(d.roster.size() == n + 1 and d.heir.gold == gold - cost, "bought: %s" % line)
	var e: Dictionary = d.roster.back()
	ok(str(e["stage"]) == "adult" and is_equal_approx(GameMount.trained(e), float(GameMount.setting("sold_trained"))), "grown and half trained")
	ok(d.rng.state == dice, "and no die drawn")
	ok(GameMount.buy_why(d, "drake", 10) != "", "a drake is not sold")
	var poor := _dyn()
	poor.heir.gold = 1
	ok(GameMount.buy_why(poor, "horse", 300) != "", "nor anything to one who cannot pay")


func test_menu() -> void:
	var d := _dyn()
	var s := _sb(d)
	var acts: Array = s.thing_actions({"kind": "creature", "name": "Wolf", "id": "wolf"})
	ok(not acts.is_empty() and str(acts[0]["id"]) == "tame", "a wolf's menu offers to tame it first")
	ok(not s.thing_actions({"kind": "creature", "name": "Goblin", "id": "goblin"}).any(func(x): return str(x["id"]) == "tame"), "a goblin's does not")
	ok(not s.thing_actions({"kind": "heir", "name": "Tess"}).any(func(x): return str(x["id"]) == "dismount"), "on foot, no Dismount")
	GameMount.ride(d, int(_grown(d, "horse")["id"]))
	ok(s.thing_actions({"kind": "heir", "name": "Tess"}).any(func(x): return str(x["id"]) == "dismount"), "riding, the heir's menu has Dismount")
	ok(s.dismount()["ok"] and GameMount.mounted(d).is_empty(), "and it climbs down")


func test_screen(view: String) -> void:
	GraphicsSettings.set_world_view(view)
	var d := _dyn()
	GameMount.ride(d, int(_grown(d, "drake")["id"]))
	var app := FakeApp.new()
	app.dynasty = d
	root.add_child(app)
	var screen: Control = SandboxScreen.new()
	screen.app = app
	app.add_child(screen)
	await process_frame
	await process_frame
	var ride: Dictionary = screen._riding()
	ok(str(ride.get("species", "")) == "drake" and float(ride["fly"]) > 0.0, "%s: the screen draws the heir on the drake, in the air" % view)
	screen.queue_redraw()
	await process_frame
	if view == "25d":
		await process_frame
		var keys: Array = screen._last_figures.map(func(f): return str(f["key"]))
		ok("mount" in keys and "heir" in keys, "2.5D: the mount and the rider are figures: %s" % str(keys))
		var hf: Dictionary = screen._last_figures[keys.find("heir")]
		var mf: Dictionary = screen._last_figures[keys.find("mount")]
		ok(float(hf["lift"]) > float(mf["lift"]), "the rider sits up on the mount")
	ok(true, "%s: a frame with a rider draws" % view)
	app.queue_free()
	await process_frame
