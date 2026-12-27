## The notices made to order for the town boards (GameNotices, data/quests/notices.json): repeatable work on every board at every
## generation of an Age, ids that carry the whole notice, the log that stays small, saves, and the autopilot that leaves them alone.
## Run: godot --headless --path . -s res://tests/test_game_notices.gd
extends SceneTree

var checks := 0
var failures := 0


func ok(cond: bool, what: String) -> void:
	checks += 1
	if not cond:
		failures += 1
		print("FAIL: ", what)


func _init() -> void:
	GameData.load_all()
	ok(GameNotices.validate().is_empty(), "the data is in order: %s" % [GameNotices.validate()])
	_every_board_every_generation()
	_later_ages()
	_same_seed_same_notices()
	_bounty_played()
	_ids()
	_log_stays_small()
	_saves()
	_autopilot()
	print("%d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)


func fresh(gen: int = 1, place: String = "hearthmere", seed_val: int = 77) -> GameDynasty:
	var d := GameDynasty.new_game(seed_val, "Tester", "warrior", GameData.traits_in(["bloodline"])[0], "human")
	d.gen = gen
	d.heir.gen = gen
	d.heir.lifespan = 100000.0
	d.world.visit(place)
	d.journal = []
	return d


func boards() -> Array:
	return GameData.world["locations"].filter(func(l): return "board" in l.get("services", [])).map(func(l): return str(l["id"]))


## What a new house finds on a board that it can do and do again: the quarry of the era, a sane pay, words with nothing left unfilled.
func _work(d: GameDynasty, town: String) -> Array:
	return d.quests.postings(d, town).filter(func(q): return bool(q.get("repeatable", false)))


func _every_board_every_generation() -> void:
	ok(boards().size() == 4, "four towns have a board: %s" % [boards()])
	var d := fresh()
	for town in boards():
		var bare: Array = []
		var wrong: Array = []
		var plain: Array = []
		var kinds := {}
		for gen in range(1, GameAges.age_length() + 1):
			d.gen = gen
			d.world.year = float(gen) * 31.0   # (a board's turn moves on with the calendar)
			var work := _work(d, town)
			if work.is_empty():
				bare.append(gen)
			var kills := work.filter(func(q): return GameQuests.kind(q) == "kill")
			if kills.is_empty() or not kills.all(func(q): return GameQuests.achievable(d, q)):
				wrong.append(gen)
			for q in work:
				if q.has("made"):
					kinds[str(q["objective"].get("target", ""))] = true
					var words := "%s %s %s %s %s" % [q["name"], q["text"], q["outcome"], q["poster"], GameQuests.objective_text(q)]
					if "{" in words or "}" in words or str(q["name"]).length() > 40:
						plain.append(q["id"])
		ok(bare.is_empty(), "%s has repeatable work at every generation of an Age (bare: %s)" % [town, bare.slice(0, 8)])
		ok(wrong.is_empty(), "%s always has a bounty on something that roams then (not: %s)" % [town, wrong.slice(0, 8)])
		ok(plain.is_empty(), "%s's notices read as finished sentences (not: %s)" % [town, plain.slice(0, 3)])
		ok(kinds.size() >= 8, "%s's bounties change with the era (%d kinds)" % [town, kinds.size()])


func _later_ages() -> void:
	var d := fresh()
	for age in [1, 5]:
		for era in [1, 96, 149, 396, 696, 1100]:
			d.gen = age * GameAges.age_length() + era
			for town in boards():
				ok(not _work(d, town).is_empty(), "%s has work in generation %d" % [town, d.gen])


func _same_seed_same_notices() -> void:
	var a := fresh(500, "ironford", 9)
	var b := fresh(500, "ironford", 9)
	var other := fresh(500, "ironford", 10)
	var same := true
	var differs := false
	var turns := {}
	for n in 40:
		for d in [a, b, other]:
			d.world.year = float(n) * float(GameNotices.setting("turn_years"))
		same = same and GameNotices.ids(a, "ironford") == GameNotices.ids(b, "ironford")
		differs = differs or GameNotices.ids(a, "ironford") != GameNotices.ids(other, "ironford")
		turns[str(GameNotices.ids(a, "ironford"))] = true
	ok(same, "the same seed shows the same notices")
	ok(differs, "another seed shows others")
	ok(turns.size() == 40, "every turn of the board puts up fresh ones")
	var before := a.rng.state
	a.quests.postings(a, "ironford")
	ok(a.rng.state == before, "no die of the dynasty's is drawn")
	ok(GameNotices.ids(a, "greenvale").is_empty() and GameNotices.posted(a, "nowhere").is_empty(), "a place with no board has none")


func _bounty_played() -> void:
	var d := fresh(800, "hearthmere")
	var q: Dictionary = GameNotices.posted(d, "hearthmere")[0]
	var id := str(q["id"])
	ok(GameQuests.kind(q) == "kill" and GameQuests.def(id) == q, "the id alone gives the notice back")
	ok(d.quests.accept_block(d, id) == "", "it can be taken up: %s" % d.quests.accept_block(d, id))
	d.quests.accept(d, id)
	ok(d.quests.is_active(id) and not d.quests.is_posted(d, q), "taken down, it is off the board")
	for i in GameQuests.goal(q):
		d.quests.on_kill(d, str(GameQuests.targets(q)[0]))
	ok(d.quests.is_complete(d.quests.entry(id)), "slaying them finishes it")
	d.world.visit("greenvale")
	ok(d.quests.is_active(id) and "Hearthmere" in str(d.quests.turn_in(d, id)[0]), "it is paid at its own board")
	d.world.visit("hearthmere")
	var gold := d.heir.gold
	d.quests.turn_in(d, id)
	ok(d.heir.gold - gold == GameQuests.reward_gold(d, q) and d.heir.gold > gold, "and pays")
	ok(not d.quests.is_posted(d, q) and "not posted" in d.quests.accept_block(d, id).to_lower() or not d.quests.is_posted(d, q), "the same notice does not go up again")
	d.world.year += float(GameNotices.setting("turn_years"))
	ok(GameNotices.posted(d, "hearthmere").any(func(p): return GameQuests.kind(p) == "kill"), "the next turn of the board has another")
	# The same count pays much as the written bounties do.
	var pay: Array = GameData.quests.filter(func(w): return bool(w.get("repeatable", false))).map(func(w): return float(w["reward"]["gold"]))
	for b in GameNotices.data()["bounties"]:
		ok(float(b["gold"]) <= pay.max() and float(b["gold"]) >= pay.min() * 0.7 and float(b["xp"]) <= 70.0, "the bounty on %s pays within what the written ones do" % b["creature"])


func _ids() -> void:
	var d := fresh(20)
	var good := str(GameNotices.ids(d, "hearthmere")[0])
	ok(not GameQuests.def(good).is_empty(), "a posted id holds together")
	var row: Dictionary = GameNotices.data()["bounties"][0]
	for bad in ["made:", "made:hearthmere", "made:nowhere:1:0:0:kill:wolf:5", "made:hearthmere:0:0:0:kill:wolf:5", "made:hearthmere:1:-1:0:kill:wolf:5",
			"made:hearthmere:1:0:0:kill:sheep:5", "made:hearthmere:1:0:0:kill:wolf:500", "made:hearthmere:1:0:0:kill:wolf:05", "made:hearthmere:1:0:0:dance:wolf:5",
			"made:hearthmere:1:0:0:kill:wolf:5:9", "made:hearthmere:99999999999999999999:0:0:kill:wolf:5", "made:greenvale:1:0:0:kill:%s:%d" % [row["creature"], int(row["count"])]]:
		ok(GameQuests.def(bad).is_empty(), "'%s' is no quest" % bad)
	ok("no such" in d.quests.accept_block(d, "made:hearthmere:1:0:0:kill:wolf:500").to_lower(), "and cannot be taken up")


func _log_stays_small() -> void:
	var d := fresh(700, "kingshold")
	d.heir.level = 60
	for n in 30:
		for q in GameNotices.posted(d, "kingshold"):
			if GameQuests.kind(q) != "kill":
				continue
			d.quests.accept(d, str(q["id"]))
			for i in GameQuests.goal(q):
				d.quests.on_kill(d, str(GameQuests.targets(q)[0]))
			d.quests.turn_in(d, str(q["id"]))
		d.world.year += float(GameNotices.setting("turn_years"))
	ok(d.quests.total_done() == 30 and d.quests.done == ["made.kill"] and d.quests.record.size() == 1, "thirty bounties are one line of the log: %s" % [d.quests.record])
	ok(d.quests.taken.size() <= 1, "only this turn's ended notices are remembered")
	ok(GameNotices.log_name("made.kill") == "Bounties" and GameNotices.log_name("hm_wolf_cull") == str(GameQuests.def("hm_wolf_cull")["name"]), "the log names them")


func _saves() -> void:
	var d := fresh(300, "ironford")
	ok(not d.quests.to_dict().has("taken"), "a house that never took one saves nothing new")
	var id := str(GameNotices.ids(d, "ironford")[0])
	d.quests.accept(d, id)
	d.quests.active[0]["progress"] = 2
	var back := GameQuests.from_dict(JSON.parse_string(JSON.stringify(d.quests.to_dict())))
	ok(back.active.size() == 1 and back.active[0] == d.quests.active[0], "one under way comes back as it was")
	d.quests.active[0]["progress"] = GameQuests.goal(GameQuests.def(id))
	d.quests.turn_in(d, id)
	back = GameQuests.from_dict(JSON.parse_string(JSON.stringify(d.quests.to_dict())))
	ok(back.taken == [id] and not back.is_posted(d, GameQuests.def(id)), "an ended one stays ended after a load")
	var rough := GameQuests.from_dict({"active": [{"id": "made:x"}, {"id": 4}], "taken": [4, "made:x", id, id, null]})
	ok(rough.active.is_empty() and rough.taken == [id], "a damaged list loads as what holds together")
	ok(GameQuests.from_dict({"taken": 7}).taken.is_empty(), "and one of the wrong kind as none")


func _autopilot() -> void:
	var d := fresh(900, "hearthmere")
	d.heir.level = 80
	GameQuests.bot_tick(d)
	ok(d.quests.active.all(func(e): return not GameNotices.is_made(str(e["id"]))), "the autopilot leaves the made notices alone")
