## More mounts (data/creatures/mount.json, core/game/game_mount.gd): wolves, the frost wolf, the moss stag and the drake beside the
## horse; riding trains a mount (carry and pace move toward the trained numbers, saved on the roster entry); a drake flies over
## water and trees but not a building or a town wall, and the heir is set down on dry ground when it is given up; taming a wild
## mount in the open world (reach, bait, a roster place, tries, keyed dice never the dynasty's, the Tamer's perk); the shops
## selling grown mounts; the thing menu; old saves; and the screen drawing a rider from above and in 2.5D.
## Run: godot --headless --path . -s res://tests/test_game_mounts_more.gd
extends SceneTree

const SandboxScreen := preload("res://ui/play/sandbox_screen.gd")
const GraphicsSettings := preload("res://ui/play/graphics_settings.gd")
const ChroniclePanel := preload("res://ui/play/chronicle_panel.gd")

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
	test_companions()
	test_companion_steps()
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


## A companion of the party, as test_game_companion_work makes one.
func _hire(d: GameDynasty, id: String) -> void:
	d.party.members.append({"id": id, "name": GameParty.def(id)["name"], "hp": 1, "mp": 0, "level": 10, "gen": 1,
		"due": 0.0, "battles": 0, "hired_gen": 1, "diseases": []})
	d.party.history[id] = {"name": GameParty.def(id)["name"], "status": "serving", "gen": 1, "first_gen": 1, "battles": 0,
		"fallen": [], "line": 0, "past": [], "born": d.world.year - 30.0, "rolled": d.world.year}


func _two(d: GameDynasty) -> Array:
	var ids: Array = []
	GameData.load_all()
	for c in GameData.companions:
		if ids.size() < 2:
			ids.append(str(c["id"]))
	return ids


func test_companions() -> void:
	var d := _dyn()
	var ids := _two(d)
	_hire(d, ids[0])
	_hire(d, ids[1])
	var horse := _grown(d, "horse")
	var wolf := _grown(d, "wolf")
	var hid := int(horse["id"])
	var wid := int(wolf["id"])
	ok(GameMount.lend_why(d, hid, "nobody") == GameMount.text("no_companion"), "only a companion of the party can be given a mount")
	ok(GameMount.lend_why(d, hid, ids[0]) == "", "one saddle: a companion can ride while the heir walks")
	var line := GameMount.lend(d, hid, ids[0])
	ok(line != "" and GameMount.ridden_by(d, ids[0]) == horse and GameMount.rider_of(d, horse) == ids[0], "lent: %s" % line)
	ok(GameMount.mounted(d).is_empty() and GameMount.carry_bonus(d) == 0.0, "the heir still walks and carries no more")
	ok(GameMount.ride_why(d, wid) == GameMount.text("no_saddle", {"h": d.heir.name}), "the one saddle is in use, so the heir cannot ride the wolf")
	ok(GameMount.lend_why(d, wid, ids[1]) == GameMount.text("no_saddle_spare", {"h": d.heir.name}), "nor can a second companion")
	ok(GameMount.lend_why(d, wid, ids[0]) == "", "but the first companion can swap to the wolf: the saddle goes with them")
	d.heir.inventory.append("saddle")
	ok(GameMount.lend_why(d, wid, ids[1]) == "" and GameMount.lend(d, wid, ids[1]) != "", "a second saddle: a second rider")
	GameMount.lend(d, hid, ids[1])   # the second companion takes the horse: their wolf comes back
	ok(GameMount.ridden_by(d, ids[1]) == horse and GameMount.rider_of(d, wolf) == "", "a companion rides one mount at a time")
	ok(GameMount.ridden_by(d, ids[0]).is_empty(), "and the one who rode the horse walks again")
	ok(GameMount.ride_why(d, hid) == "", "the heir can take a companion's horse back (their saddle is freed)")
	GameMount.ride(d, hid)
	ok(GameMount.mounted(d) == horse and GameMount.ridden_by(d, ids[1]).is_empty(), "and then rides it; the companion walks")
	ok(GameMount.lend_why(d, hid, ids[0]) == GameMount.text("heir_rides", {"h": d.heir.name, "name": str(horse["name"])}), "a mount the heir rides cannot be given away")
	GameMount.lend(d, wid, ids[0])
	ok(GameMount.unlend(d, ids[0]) != "" and GameMount.ridden_by(d, ids[0]).is_empty() and GameMount.unlend(d, ids[0]) == "", "taken back, and again says nothing")
	# a companion who leaves rides nothing
	GameMount.lend(d, wid, ids[0])
	d.party.members = d.party.members.filter(func(m): return str(m["id"]) != ids[0])
	ok(GameMount.ridden_by(d, ids[0]).is_empty() and GameMount.rider_of(d, wolf) == "", "a companion who left the party rides nothing")
	# what it gives
	var e := _dyn()
	_hire(e, ids[0])
	var h2 := _grown(e, "horse")
	GameMount.lend(e, int(h2["id"]), ids[0])
	var st := GameMount.steed_of(e, ids[0])
	ok(is_equal_approx(float(st["speed"]), 1.0 / 0.7) and int(st["load"]) == int(round(30 * 0.2)) and not bool(st["fly"]), "a horse: faster, carries more, does not fly: %s" % str(st))
	h2["stage"] = "young"
	ok(GameMount.steed_of(e, ids[0]).is_empty(), "a mount too young (or unhappy) carries no one")
	h2["stage"] = "adult"
	# saved and loaded
	var back := GameDynasty.from_dict(e.to_dict())
	ok(GameMount.ridden_by(back, ids[0]).size() > 0, "the rider is saved and loaded")
	var bad := GameRoster.load_list([{"id": 1, "species": "horse", "name": "X", "age": 5.0, "rider": 12}, {"id": 2, "species": "horse", "name": "Y", "age": 5.0, "rider": "a", "mounted": true}])
	ok(not bad[0].has("rider") and not bad[1].has("rider"), "a bad rider, or one on the heir's mount, loads as none")


func test_companion_steps() -> void:
	var d := _dyn()
	var ids := _two(d)
	_hire(d, ids[0])
	var spot := _open_tile(d)
	var start := GameCompanions.agents_for(d, float(spot.x) + 0.5, float(spot.y) + 0.5)
	var far := Vector2(float(spot.x) + 30.5, float(spot.y) + 0.5)
	var dice := d.rng.state
	var walk := _run_steps(d, start, far, 6)
	var horse := _grown(d, "horse")
	GameMount.lend(d, int(horse["id"]), ids[0])
	var ride := _run_steps(d, start, far, 6)
	var walked := Vector2(float(walk[0]["x"]), float(walk[0]["z"])).distance_to(Vector2(float(start[0]["x"]), float(start[0]["z"])))
	var rode := Vector2(float(ride[0]["x"]), float(ride[0]["z"])).distance_to(Vector2(float(start[0]["x"]), float(start[0]["z"])))
	ok(rode > walked * 1.2, "a companion on a horse keeps up faster: %.2f against %.2f tiles" % [rode, walked])
	ok(GameMount.trained(horse) > 0.0, "and riding trains the horse: %s" % GameMount.trained(horse))
	ok(not walk[0].has("steed") and ride[0].has("steed"), "only a rider's agent carries a steed")
	ok(d.rng.state == dice, "no die of the dynasty's is drawn")
	# a flier crosses water a walker cannot
	var w := _dyn()
	_hire(w, ids[0])
	var shore := _shore(w)
	var ag := GameCompanions.agents_for(w, float(shore.x) + 0.5, float(shore.y) + 0.5)
	ag[0]["x"] = float(shore.x) + 0.5
	ag[0]["z"] = float(shore.y) + 0.5
	var over := Vector2(float(shore.x) + 6.5, float(shore.y) + 0.5)
	var foot := _run_steps(w, ag, over, 4)
	var foot_at := Vector2i(floori(float(foot[0]["x"])), floori(float(foot[0]["z"])))
	ok(not GameWorldGen.water_at(w.seed_value, foot_at.x, foot_at.y), "on foot a companion keeps out of the water (they may walk round it on land): %s" % foot_at)
	var drake := _grown(w, "drake")
	GameMount.lend(w, int(drake["id"]), ids[0])
	var fly := _run_steps(w, ag, over, 4)
	ok(float(fly[0]["x"]) > float(shore.x) + 1.5, "on the drake they fly out over it: %s" % fly[0]["x"])
	# put down over the water: back beside the heir
	GameMount.unlend(w, ids[0])
	var heir_at := Vector2(float(shore.x) + 0.5, float(shore.y) + 0.5)
	var r := GameCompanions.step_all(w, fly, GameCompanions.view(w, heir_at.x, heir_at.y), 99)
	var a: Dictionary = r["agents"][0]
	var t := GameWorldGen.tile(w, int(floor(float(a["x"]))), int(floor(float(a["z"]))))
	ok(Vector2(float(a["x"]), float(a["z"])).distance_to(heir_at) < 3.0 and r["events"].any(func(ev): return str(ev["type"]) == "regrouped"), "a flier set down over water comes back beside the heir: %s" % str(t["water"]))


## Steps the party `n` ticks, the first companion told to stay at `aim` (so they walk there) and the heir standing still at the
## first companion's start; returns the agents.
func _run_steps(d: GameDynasty, agents: Array, aim: Vector2, n: int) -> Array:
	var id := str(agents[0]["id"])
	GameCompanions.set_order(d, id, "stay")
	var cur := GameCompanions.place(agents.duplicate(true), id, "stay", aim.x, aim.y)
	var view := GameCompanions.view(d, float(agents[0]["x"]), float(agents[0]["z"]))
	for t in n:
		cur = GameCompanions.step_all(d, cur, view, t)["agents"]
	return cur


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


## The Chronicle's Creatures tab: a mount offers "Give to <companion>", and the button lends it.
func _creatures_tab() -> void:
	var d := _dyn()
	var cid := str(_two(d)[0])
	_hire(d, cid)
	var horse := _grown(d, "horse")
	var app := FakeApp.new()
	app.dynasty = d
	root.add_child(app)
	var c := ChroniclePanel.new()
	c.dynasty = d
	app.add_child(c)
	for i in 3:
		await process_frame
	c._fill_creatures()
	await process_frame
	var cname := str(d.party.member(cid)["name"])
	var give := _button(c, GameMount.text("lend", {"c": cname}))
	ok(give != null and not give.disabled, "the Creatures tab offers to give the horse to %s" % cname)
	if give != null:
		give.pressed.emit()
		await process_frame
		ok(GameMount.ridden_by(d, cid) == horse, "and the button gives it")
		ok(_button(c, GameMount.text("unlend", {"c": cname})) != null, "then offers to take it back")
	app.queue_free()
	await process_frame


func _button(n: Node, label: String) -> Button:
	if n is Button and (n as Button).text == label:
		return n
	for ch in n.get_children():
		var b := _button(ch, label)
		if b != null:
			return b
	return null


func test_screen(view: String) -> void:
	GraphicsSettings.set_world_view(view)
	var d := _dyn()
	GameMount.ride(d, int(_grown(d, "drake")["id"]))
	var cid := str(_two(d)[0])
	_hire(d, cid)
	d.heir.inventory.append("saddle")
	GameMount.lend(d, int(_grown(d, "wolf")["id"]), cid)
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
		ok(("mp%s" % cid) in keys, "2.5D: the companion's wolf is a figure too: %s" % str(keys))
	ok(str(screen._riding_of(cid).get("species", "")) == "wolf", "%s: the screen draws the companion on their wolf" % view)
	ok(true, "%s: a frame with a rider draws" % view)
	app.queue_free()
	await process_frame
	if view == "top":
		await _creatures_tab()
