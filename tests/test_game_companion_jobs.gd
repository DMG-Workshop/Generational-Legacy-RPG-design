## The jobs companions can be given (roadmap item 52, GameCompanionJobs): mine, build and tend are orders like the others, saved and
## loaded; class, race and age set how well each is done; a year's work goes through the stores, the repairs and the ranch, and is told;
## nobody on a job changes nothing and no die of the dynasty's is drawn; and in the open world they are seen at their work.
## Run: godot --headless --path . -s res://tests/test_game_companion_jobs.gd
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
	test_skill()
	test_mine()
	test_build()
	test_tend()
	test_years_and_saves()
	test_world()
	print("companion jobs tests: %d checks, %d failures" % [checks, fails])
	quit(1 if fails > 0 else 0)


func _house(ids: Array) -> GameDynasty:
	var d := GameDynasty.new_game(5, "Tess", "warrior", "faetouched", "human")
	d.pending_event = {}
	d.heir.gold = 5000
	for id in ids:
		d.party.members.append({"id": id, "name": GameParty.def(id)["name"], "hp": 50, "mp": 0, "level": 10, "gen": 1,
			"due": 0.0, "battles": 0, "hired_gen": 1, "diseases": []})
		d.party.history[id] = {"name": GameParty.def(id)["name"], "status": "serving", "gen": 1, "first_gen": 1, "battles": 0,
			"fallen": [], "line": 0, "past": [], "born": d.world.year - GameParty.new().hire_age(d, id), "rolled": d.world.year}
	return d


func _stores(d: GameDynasty) -> int:
	var n := 0
	for m in d.stores.get("materials", {}):
		n += int(d.stores["materials"][m])
	return n


func test_data() -> void:
	ok(GameCompanionJobs.validate().is_empty(), "the shipped data passes: %s" % str(GameCompanionJobs.validate()))
	var j: Dictionary = GameCompanions.data()["jobs"]
	for pair in [["ore_per_year", 0.0], ["save_max", 1.0], ["tend_neglect_cut", 0.5], ["mine_depth", 1.0], ["job_ticks", "x"]]:
		var keep: Variant = j[pair[0]]
		j[pair[0]] = pair[1]
		ok(not GameCompanionJobs.validate().is_empty(), "a bad %s is caught" % pair[0])
		j[pair[0]] = keep
	ok(GameCompanionJobs.validate().is_empty(), "and putting them back clears it")
	for job in GameCompanionJobs.JOBS:
		ok(GameCompanions.ORDERS.has(job) and GameRaids.data()["defence"]["order_mult"].has(job), "%s is an order, and the home's defence knows it" % job)


func test_skill() -> void:
	var d := _house(["hulda_stonebrow", "old_netta", "bren_cask"])
	ok(GameCompanionJobs.skill(d, "hulda_stonebrow", "mine") > GameCompanionJobs.skill(d, "bren_cask", "mine"), "a dwarf mines better than a human of the same class")
	ok(GameCompanionJobs.skill(d, "bren_cask", "mine") > GameCompanionJobs.skill(d, "old_netta", "mine"), "a warrior better than a druid")
	ok(GameCompanionJobs.skill(d, "old_netta", "tend") > GameCompanionJobs.skill(d, "hulda_stonebrow", "tend"), "and a druid tends better")
	var young := GameCompanionJobs.skill(d, "bren_cask", "build")
	d.party.history["bren_cask"]["born"] = d.world.year - d.party.lifespan(d, "bren_cask")
	ok(d.party.is_old(d, "bren_cask") and GameCompanionJobs.skill(d, "bren_cask", "build") < young, "old age tells")
	for c in GameData.companions:
		for job in GameCompanionJobs.JOBS:
			ok(GameCompanionJobs.skill(d, str(c["id"]), job) > 0.0 and GameCompanionJobs.skill(d, str(c["id"]), job) <= GameCompanionJobs.setting("skill_max"), "%s can %s" % [c["id"], job])


func test_mine() -> void:
	var d := _house(["hulda_stonebrow"])
	var r := GameCompanions.set_order(d, "hulda_stonebrow", "mine")
	var each := GameCompanionJobs.ore_a_year(d, "hulda_stonebrow")
	ok(r["ok"] and str(each) in str(r["text"]), "the order says what to expect: %s" % r["text"])
	var state := d.rng.state
	var msgs: Array = []
	GameCompanionJobs.on_years(d, 0.5, msgs, 10.6)
	ok(msgs.is_empty() and _stores(d) == 0, "part of a year brings nothing")
	GameCompanionJobs.on_years(d, 1.0, msgs, 11.2)
	ok(_stores(d) == each and msgs.size() == 1 and "Hulda" in str(msgs[0]), "a year brings a year's ore, and says so: %s" % str(msgs))
	ok(d.stores["materials"].keys().all(func(m: String) -> bool: return m in ["copper", "iron"]), "shallow workings give the common ores")
	ok(each <= 8, "modest: %d a year" % each)
	GameCompanionJobs.on_years(d, 2.0, msgs, 13.2)
	ok(_stores(d) == each * 3, "two years bring two")
	ok(d.rng.state == state, "no dice of the dynasty's were drawn")
	var e := _house(["hulda_stonebrow"])
	GameCompanions.set_order(e, "hulda_stonebrow", "mine")
	GameMine.mark_open(e, GameWorldGen.MINE_SITE, 5, 120, 5)
	ok(GameCompanionJobs.mine_depth(e) == 120, "they work as deep as the family has dug")
	GameCompanionJobs.on_years(e, 40.0, [], 60.0)
	ok(GameCraft.have(e, "silver") > 0 and GameCraft.have(e, "mithril") == 0, "and find there what lies there")
	GameMine.mark_open(e, GameWorldGen.MINE_SITE, 5, 400, 5)
	ok(GameCompanionJobs.mine_depth(e) == int(GameCompanionJobs.setting("mine_depth_max")), "but never in the Deep")


## A flat dry tile a road can be laid on and walls stood round, by the home.
func _walls(d: GameDynasty, n: int, timber: int = 1000) -> Array:
	GameCraft.add_material(d, "oak", timber)
	var a := GameBuild.base()
	var out: Array = []
	for dx in range(-14, 15):
		for dz in range(-14, 15):
			if out.size() >= n:
				return out
			var r := GameBuild.place(d, "wall", int(a["x"]) + dx, GameBuild.SURFACE, int(a["z"]) + dz)
			if r["ok"]:
				out.append([Vector3i(int(a["x"]) + dx, GameBuild.SURFACE, int(a["z"]) + dz), r])
	return out


func test_build() -> void:
	var plain := _house(["hulda_stonebrow"])
	var p := _walls(plain, 40)
	ok(p.size() == 40, "(forty walls stand)")
	ok(GameCraft.have(plain, "oak") == 1000 - 80 and p.all(func(x: Array) -> bool: return int(x[1]["saved"]) == 0), "with no builder each costs its listed wood")
	var d := _house(["hulda_stonebrow"])
	var r := GameCompanions.set_order(d, "hulda_stonebrow", "build")
	ok("%" in str(r["text"]), "the order says what to expect: %s" % r["text"])
	var w := _walls(d, 40)
	var saved := GameCraft.have(d, "oak") - (1000 - 80)
	ok(saved > 0 and saved <= 30, "a builder saves some wood on them (%d of 80)" % saved)
	var lucky: Array = w.filter(func(x: Array) -> bool: return int(x[1]["saved"]) == 1)
	ok(lucky.size() == saved and "Hulda" in str(lucky[0][1]["text"]), "and it is told: %s" % lucky[0][1]["text"])
	var at: Vector3i = lucky[0][0]
	var before := GameCraft.have(d, "oak")
	for i in 5:
		GameBuild.remove(d, at.x, at.y, at.z)
		GameBuild.place(d, "wall", at.x, at.y, at.z)
	ok(GameCraft.have(d, "oak") <= before, "building it again and again gains nothing")
	var n := GameCompanionJobs.mends_a_year(d, "hulda_stonebrow")
	for i in n + 1:
		GameRepair.hurt(d, w[i + 5][0].x, w[i + 5][0].y, w[i + 5][0].z)
	var cost := int(GameRepair.cost(d, w[5][0].x, w[5][0].y, w[5][0].z)["materials"]["oak"])
	before = GameCraft.have(d, "oak")
	var msgs: Array = []
	GameCompanionJobs.on_years(d, 1.0, msgs, 11.2)
	ok(d.damage.size() == 1 and GameCraft.have(d, "oak") == before - n * cost, "a year mends %d of %d at the family's cost" % [n, n + 1])
	ok(msgs.size() == 1 and "oak" in str(msgs[0]).to_lower(), "and says what it took: %s" % str(msgs))
	GameCraft.add_material(d, "oak", -GameCraft.have(d, "oak"))
	msgs = []
	GameCompanionJobs.on_years(d, 1.0, msgs, 12.2)
	ok(d.damage.size() == 1 and msgs.size() == 1 and "could not" in str(msgs[0]), "with no wood it says why not: %s" % str(msgs))
	d.damage = {}
	msgs = []
	GameCompanionJobs.on_years(d, 1.0, msgs, 13.2)
	ok(msgs.is_empty(), "nothing damaged, nothing said")


func _flock(d: GameDynasty) -> void:
	for i in 4:
		var e := GameRoster.add(d, "sheep", "Woolly %d" % i)
		e["stage"] = "adult"
		e["age"] = GameRanch.adult_at(e) - 3.0
		e["mood"] = 60


func test_tend() -> void:
	var a := _house(["old_netta"])
	var b := _house(["old_netta"])
	ok("no animals" in str(GameCompanions.set_order(b, "old_netta", "tend")["text"]), "with no animals the order says so")
	_flock(a)
	_flock(b)
	ok("%" in str(GameCompanions.set_order(b, "old_netta", "tend")["text"]), "and with some, what to expect")
	ok(GameCompanionJobs.work_mult(a) == 1.0 and GameCompanionJobs.fertility_mult(a) == 1.0 and GameCompanionJobs.mood_gain(a) == 0.0 and GameCompanionJobs.neglect_mult(a) == 1.0, "nobody tending changes nothing")
	var ga := float(GameRanch.yearly_work(a)["gold"])
	var gb := float(GameRanch.yearly_work(b)["gold"])
	ok(gb > ga and gb <= ga * 1.2 + 0.001, "tended animals earn a little more (%.1f, %.1f)" % [ga, gb])
	ok(GameBreeding.fertility(b.roster[0], b.roster[1], b) > GameBreeding.fertility(a.roster[0], a.roster[1], a), "and breed more readily")
	GameRanch.on_years(a, 1.0, [])
	GameRanch.on_years(b, 1.0, [])
	ok(int(b.roster[0]["mood"]) > int(a.roster[0]["mood"]), "they are happier (%d, %d)" % [a.roster[0]["mood"], b.roster[0]["mood"]])
	a.heir.gold = 0
	b.heir.gold = 0
	for e in a.roster + b.roster:
		e["mood"] = 30   # (too unhappy to earn their keep)
	GameRanch.on_years(a, 1.0, [])
	GameRanch.on_years(b, 1.0, [])
	ok(b.roster.size() == 4 and int(b.roster[0]["mood"]) < 30 and int(b.roster[0]["mood"]) > int(a.roster[0]["mood"]), "unfed they suffer less, but suffer")
	var msgs: Array = []
	for e in b.roster:
		e["mood"] = 80
	GameCompanionJobs.on_years(b, 1.0, msgs, 11.2)
	ok(msgs.size() == 1 and "gold" in str(msgs[0]), "and it is told: %s" % str(msgs))


func test_years_and_saves() -> void:
	var a := _house(["hulda_stonebrow"])
	var b := _house(["hulda_stonebrow"])
	GameCompanions.set_order(b, "hulda_stonebrow", "mine")
	var msgs: Array = []
	a.pass_time(1.0)
	b.pass_time(1.0, msgs)
	ok(a.rng.state == b.rng.state, "a year with a miner draws the same dice as one without")
	ok(_stores(b) > _stores(a) and msgs.any(func(m: Variant) -> bool: return "ore" in str(m)), "the years bring the ore")
	var back := GameDynasty.from_dict(JSON.parse_string(JSON.stringify(b.to_dict())))
	ok(GameCompanions.order_of(back, "hulda_stonebrow") == "mine", "the job is saved with the party")
	ok(GameCompanions.load_order("tend") == "tend" and GameCompanions.load_order(7) == "", "a damaged one is not a job")


func test_world() -> void:
	var d := _house(["hulda_stonebrow"])
	var w := _walls(d, 12)
	var at: Vector3i = w[0][0]
	GameRepair.hurt(d, w[3][0].x, w[3][0].y, w[3][0].z)
	var spots := GameCompanionJobs.places(d, "build", Vector2(at.x, at.z))
	ok(spots.size() > 1 and int(spots[0]["x"]) == w[3][0].x and int(spots[0]["z"]) == w[3][0].z, "a builder goes to the damaged piece first")
	GameCompanions.set_order(d, "hulda_stonebrow", "build")
	var agents := GameCompanions.agents_for(d, at.x - 2.5, at.z + 0.5)
	var view := GameCompanions.view(d, at.x - 2.5, at.z + 0.5)
	var stores := d.stores.duplicate(true)
	var worked := {}
	for t in 600:
		var r := GameCompanions.step_all(d, agents, view, t)
		agents = r["agents"]
		if str(agents[0]["mode"]) == "work":
			worked["%s,%s" % [agents[0]["target"].get("x", ""), agents[0]["target"].get("z", "")]] = true
	ok(worked.size() >= 2, "they work at one piece after another (%d)" % worked.size())
	ok(d.stores == stores and d.damage.size() == 1, "being seen at it earns nothing")
	view["indoors"] = true
	agents = GameCompanions.step_all(d, agents, view, 601)["agents"]
	ok(str(agents[0]["mode"]) in ["hold", "trail"], "indoors they keep close")
	var m := _house(["hulda_stonebrow"])
	var here := Vector2(at.x, at.z)
	GameMine.mark_open(m, GameWorldGen.MINE_SITE, at.x + 3, 0, at.z)
	ok(GameCompanionJobs.places(m, "mine", here).any(func(s: Dictionary) -> bool: return int(s["x"]) == at.x + 3 and int(s["z"]) == at.z), "a miner goes to the family's shaft")
	ok(GameCompanionJobs.places(m, "tend", here).is_empty(), "with nothing built there is nowhere to tend")
	var t0 := Time.get_ticks_usec()
	for i in 20:
		GameCompanionJobs.places(d, "build", here)
	print("places (build): %.2f ms" % (float(Time.get_ticks_usec() - t0) / 20000.0))
	t0 = Time.get_ticks_usec()
	for i in 20:
		GameCompanionJobs.places(m, "mine", here)
	print("places (mine): %.2f ms" % (float(Time.get_ticks_usec() - t0) / 20000.0))
	t0 = Time.get_ticks_usec()
	for i in 20:
		GameCompanions.scan(m, here)
	print("a gatherer's scan: %.2f ms" % (float(Time.get_ticks_usec() - t0) / 20000.0))
