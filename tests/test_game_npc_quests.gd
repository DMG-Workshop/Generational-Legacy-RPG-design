## Quests the people of a town ask in person (GameNpcQuests, data/quests/people.json): who asks, the sign over their head, the greeting with the
## heir's name and the thing it is about in bold, taking, handing in, failing and giving up by the person, the town's memory of it, saves,
## no dice, and the talk panel by mouse, touch, gamepad and at 200% text.
## Run: godot --headless --path . -s res://tests/test_game_npc_quests.gd
extends SceneTree

const GameApp := preload("res://ui/play/game_app.gd")
const UiSettings := preload("res://ui/play/ui_settings.gd")
const GraphicsSettings := preload("res://ui/play/graphics_settings.gd")
const QuestSign := preload("res://ui/play/quest_sign.gd")
const DIR := "user://test_npc_quests/"
const TOWN := "hearthmere"

var checks := 0
var failures := 0


func ok(cond: bool, what: String) -> void:
	checks += 1
	if not cond:
		failures += 1
		print("FAIL: ", what)


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	GameData.load_all()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DIR))
	GameDynasty.save_path = DIR + "save.json"
	GameSaves.base = GameDynasty.save_path
	UiSettings.path = DIR + "settings.cfg"
	UiSettings.set_access("reduced_motion", true)
	UiSettings.force_touch = 0
	root.size = Vector2i(1280, 720)
	for t in ["_data", "_who", "_ids", "_signs", "_night", "_level", "_not_the_family", "_let_down", "_words", "_take_only_from_them", "_each_kind", "_carry_limit", "_late", "_given_up", "_lost_again", "_keepsake_kept",
			"_board_fails_too", "_an_heir_dies", "_gone", "_saves", "_goal", "_no_dice", "_autopilot", "_greeting", "_alarm", "_use", "_counter", "_bold"]:
		call(t)
	for how in [["top", 0, 1.0], ["25d", 0, 1.0], ["25d", 1, 1.0], ["top", 1, 2.0], ["top", 0, 2.0]]:
		await _screen(how[0], how[1], how[2])
	await _pad()
	UiSettings.force_touch = -1
	print("%d checks, %d failures" % [checks, failures])
	quit(1 if failures > 0 else 0)


func fresh(seed_val: int = 77, level: int = 10) -> GameDynasty:
	var d := GameDynasty.new_game(seed_val, "Tess", "warrior", "faetouched", "human", GameSex.FEMALE)
	d.pending_event = {}
	d.heir.level = level
	d.heir.lifespan = 100000.0
	d.heir.refresh_derived()
	d.heir.full_heal()
	d.world.weather_id = "clear"
	d.world.year = 20.0
	d.world.visit(TOWN)
	d.walked = true
	to_hour(d, 11.0)
	d.journal = []
	return d


func to_hour(d: GameDynasty, hour: float) -> void:
	var day := float(GameDay.data()["settings"]["day_seconds"])
	d.world_seconds += day * fposmod(hour - GameDay.hour(d), 24.0) / 24.0


## Somebody as GameTalk.nearby names them.
func who_is(d: GameDynasty, npc: String) -> Dictionary:
	var at := GameNpcQuests.find(npc)
	var r: Dictionary = GameVillagers.residents(at["b"])[at["i"]]
	var job := GameVillagers.job_of(at["b"], at["i"])
	var t := GameNpcQuests.spot(d, npc)
	return {"id": npc, "job_id": str(job["id"]), "job": str(job["name"]), "work": str(job["work"]), "race": r["race"], "class": r["class"], "scale": 1.0, "creature": "", "place": npc.get_slice("/", 0), "gate": "",
		"x": float(t.x), "z": float(t.y), "asleep": false, "dist": 1.0, "where": "street"}


## Turns the board until somebody of the town asks for a kind of quest: [id, who].
func asked(d: GameDynasty, type: String) -> Array:
	for n in 60:
		for id in GameNpcQuests.ids(d, TOWN):
			if GameQuests.kind(GameQuests.def(id)) == type and GameNpcQuests.standing(d, GameNpcQuests.npc_of(id)).get("id", "") == id:   # (one who still waits for something else asks that first)
				return [id, who_is(d, GameNpcQuests.npc_of(id))]
		d.world.year += float(GameNotices.setting("turn_years"))
	ok(false, "nobody ever asks for a %s" % type)
	return []


func take(d: GameDynasty, type: String) -> Array:
	var a := asked(d, type)
	var r := GameNpcQuests.reply(d, a[1], "quest_take")
	ok(r["ok"] and d.quests.is_active(a[0]), "%s: taken from them (%s)" % [type, r])
	return a


## Does what a quest asks, without the way there.
func carry_out(d: GameDynasty, id: String) -> void:
	var q := GameQuests.def(id)
	match GameQuests.kind(q):
		"visit", "deliver":
			d.world.visit(str(q["objective"]["target"]))
			d.quests.on_arrive(d, str(q["objective"]["target"]))
		"gather":
			GameCraft.add_material(d, str(q["objective"]["material"]), GameQuests.goal(q))
		"kill":
			for i in GameQuests.goal(q):
				d.quests.on_kill(d, str(GameQuests.targets(q)[0]))
		"rescue":
			GameErrands.set_free(d, d.quests.entry(id))


func deed(d: GameDynasty, k: String) -> Dictionary:
	for e in GameTownMemory.deeds(d, TOWN):
		if e["k"] == k:
			return e
	return {}


# ---------------------------------------------------------------- the rules

func _data() -> void:
	ok(GameNpcQuests.validate().is_empty(), "the data is in order: %s" % [GameNpcQuests.validate()])
	ok(GameTownMemory.validate().is_empty() and GameNotices.validate().is_empty() and GameGoal.validate().is_empty(), "and so is what it leans on")


func _who() -> void:
	var a := fresh()
	var first := {}
	for town in GameNotices.towns():
		first[town] = GameNpcQuests.ids(a, town).duplicate()
		var kinds := {}
		var people := {}
		for id in first[town]:
			var npc := GameNpcQuests.npc_of(id)
			var at := GameNpcQuests.find(npc)
			ok(not at.is_empty() and npc.begins_with(town + "/"), "%s is one of %s's people" % [npc, town])
			var r: Dictionary = GameVillagers.residents(at["b"])[at["i"]]
			ok(str(r["creature"]) == "", "and no creature")
			kinds[GameQuests.kind(GameQuests.def(id))] = true
			people[npc] = true
		ok((first[town] as Array).size() == int(GameNpcQuests.setting("givers")) and kinds.size() == people.size() and people.size() == (first[town] as Array).size(), "%s: %d different people with different kinds of quest" % [town, people.size()])
	var b := fresh()
	ok(GameNotices.towns().all(func(t): return GameNpcQuests.ids(b, t) == first[t]), "the same seed has the same people asking the same")
	var turned := {}
	for n in 12:
		b.world.year += float(GameNotices.setting("turn_years"))
		turned[str(GameNpcQuests.ids(b, TOWN))] = true
	ok(turned.size() == 12, "every turn of the board others ask")
	b.world.year = 20.0
	ok(GameNpcQuests.ids(b, TOWN) == first[TOWN], "and the turn alone says who")
	ok(GameNpcQuests.ids(fresh(78), TOWN) != first[TOWN], "another seed has others")
	ok(GameNpcQuests.ids(a, "greenvale").is_empty() and GameNpcQuests.ids(a, "nowhere").is_empty(), "nobody asks where there is no town")
	ok(GameNotices.posted(a, TOWN).all(func(q): return not q.has("npc")) and a.quests.postings(a, TOWN).all(func(q): return not q.has("npc")), "none of it hangs on the board")
	var types := {}
	var keepers := 0
	var asked_n := 0
	var c := fresh()
	for n in 80:
		c.world.year = float(n) * 3.0
		for id in GameNpcQuests.ids(c, TOWN):
			types[GameQuests.kind(GameQuests.def(id))] = true
			keepers += 1 if GameNpcQuests.npc_of(id).ends_with(":person") else 0
			asked_n += 1
	ok(types.size() == GameNpcQuests.TYPES.size(), "every kind is asked for in time: %s" % [types.keys()])
	ok(keepers > 0 and keepers < asked_n / 2, "keepers ask too, fewer than those about the streets (%d of %d)" % [keepers, asked_n])


func _ids() -> void:
	var d := fresh()
	for id in GameNpcQuests.ids(d, TOWN):
		var q := GameQuests.def(id)
		ok(q["id"] == id and q["npc"] == GameNpcQuests.npc_of(id) and q["giver"] == TOWN and GameQuests.pay_town(q) == TOWN, "%s: the id alone gives the quest back" % id)
		var words := "%s %s %s %s %s" % [q["name"], q["text"], q["outcome"], GameQuests.objective_text(q), q["key"]]
		ok(not ("{" in words) and not ("*" in words) and not ("  " in words), "its words are whole: %s" % words)
	var good := "made:hearthmere:1:0:10:gather:herb:8:hearthmere/house1~0"
	ok(not GameQuests.def(good).is_empty(), "an id that holds together")
	for bad in ["made:hearthmere:1:0:1:gather:herb:8:hearthmere/house1~0", "made:hearthmere:1:0:10:gather:herb:8:ironford/house1~0", "made:hearthmere:1:0:10:gather:herb:8:9", "made:hearthmere:1:0:10:gather:herb:8:hearthmere/house1",
			"made:hearthmere:1:0:10:gather:herb:9:hearthmere/house1~0", "made:hearthmere:1:0:10:escort:ironford:1:hearthmere/house1~0", "made:hearthmere:1:0:10:visit:ironford:1:hearthmere/house1~0", "made:hearthmere:1:0:10:visit:greenvale:99:hearthmere/house1~0",
			good + ":x", "made:nowhere:1:0:10:visit:greenvale:1:nowhere/house1~0"]:
		ok(GameQuests.def(bad).is_empty(), "'%s' is no quest" % bad)
	ok(GameNpcQuests.npc_of("made:hearthmere:1:0:1:gather:herb:8") == "" and GameNpcQuests.npc_of("hm_first_job") == "", "a notice of the board has nobody who asked in person")


func _signs() -> void:
	var d := fresh()
	var a := GameWorldGen.anchor(TOWN)
	var x := float(a["x"])
	var z := float(a["z"])
	var signs := GameNpcQuests.signs(d, x, z)
	ok(signs.size() >= 2 and signs.values().all(func(s): return s == GameNpcQuests.OFFER), "in town those with a quest have the sign for it: %s" % [signs])
	ok(GameNpcQuests.signs(d, x + 2000.0, z).is_empty(), "far from every town nobody is even looked for")
	var t := take(d, "visit")
	var npc := str(t[1]["id"])
	ok(GameNpcQuests.sign_of(d, npc) == "" and GameNpcQuests.standing(d, npc)["stage"] == GameNpcQuests.DOING, "under way there is none")
	carry_out(d, t[0])
	ok(GameNpcQuests.sign_of(d, npc) == GameNpcQuests.DONE and GameNpcQuests.signs(d, x, z)[npc] == GameNpcQuests.DONE, "done, there is the other")
	# what the screen makes of them
	var heads := {npc: Vector2(400, 300), "somebody else": Vector2(100, 100)}
	var rows := QuestSign.placed(GameNpcQuests.signs(d, x, z), heads, {}, Vector2(420, 320), 20.0)
	ok(rows.size() == 1 and rows[0]["at"].y + rows[0]["r"] < 300.0 and rows[0]["r"] >= 11.0, "drawn over the head of one who is drawn, and of nobody else")
	ok(QuestSign.placed({npc: GameNpcQuests.DONE}, heads, {npc: 250.0}, Vector2(420, 320), 20.0)[0]["at"].y < 250.0 - 11.0, "over the bubble of one who speaks")
	ok(QuestSign.placed({npc: GameNpcQuests.DONE}, heads, {}, Vector2(4000, 320), 20.0).is_empty(), "and not from across the land")
	ok(QuestSign.bob(npc) == 0.0, "with reduced motion it hangs still")
	UiSettings.set_access("reduced_motion", false)
	ok(QuestSign.bob(npc) >= 0.0 and QuestSign.bob(npc) <= 4.0, "else it bobs a little")
	UiSettings.set_access("reduced_motion", true)


## Nobody asleep has one, nor a keeper whose shop is shut.
func _night() -> void:
	var d := fresh()
	to_hour(d, 23.9)
	var n := 0
	for t in 30:
		for id in GameNpcQuests.ids(d, TOWN):
			var npc := GameNpcQuests.npc_of(id)
			var at := GameNpcQuests.find(npc)
			if at["b"]["kind"] == "house" and GameVillagers.trip_of(d, at["b"], at["i"]).is_empty() or (at["b"]["kind"] != "house" and not GameShops.open_at(at["b"]["kind"], GameDay.hour(d))):
				n += 1
				ok(GameNpcQuests.sign_of(d, npc) == "", "%s is in bed or gone home, and has no sign" % npc)
		d.world.year += 3.0
	ok(n > 0, "there are such people")


func _level() -> void:
	var d := fresh()
	var a := asked(d, "kill")
	ok(GameNpcQuests.sign_of(d, a[1]["id"]) == GameNpcQuests.OFFER, "a heir of a level for it is asked")
	d.heir.level = 1
	ok(GameNpcQuests.sign_of(d, a[1]["id"]) == "" and GameNpcQuests.talk(d, a[1]).is_empty(), "one who is not, is not asked, and sees no sign")
	ok(d.quests.accept(d, a[0], a[1]["id"]).size() == 1 and not d.quests.is_active(a[0]), "nor could they take it")


func _not_the_family() -> void:
	var d := fresh()
	d.gen = 1
	for n in 40:
		d.world.year = float(n) * 3.0
		for town in GameNotices.towns():
			for id in GameNpcQuests.ids(d, town):
				var npc := GameNpcQuests.npc_of(id)
				if npc.begins_with(GameFamilyHome.ID) or str(GameNpcQuests.find(npc)["b"]["kind"]) in ["family", "board"]:
					ok(false, "%s is one of the family's, or nobody" % npc)
	var guard: Dictionary = GameVillagers.guards(GameWalls.gates(TOWN)[0])[0]
	ok(GameNpcQuests.standing(d, str(guard["id"])).is_empty(), "a gate guard has none")
	var a := asked(d, "gather")
	for change in [{"asleep": true}, {"creature": "goblin"}, {"gate": "x"}]:
		ok(GameNpcQuests.talk(d, (a[1] as Dictionary).merged(change, true)).is_empty(), "nor has one who is %s" % [change])


func _let_down() -> void:
	var d := fresh()
	var a := asked(d, "gather")
	GameTownMemory.note(d, TOWN, "ran", "", [a[1]["id"]])
	ok(GameTownMemory.mind(d, TOWN, a[1]["id"])["tier"] == "short" and GameNpcQuests.sign_of(d, a[1]["id"]) == "" and GameNpcQuests.talk(d, a[1]).is_empty(), "somebody the family let down asks nothing of it")


## The words the player asked for: "Hello <heir>, I have a quest for <the thing>!", the thing in bold and no asterisk anywhere.
func _words() -> void:
	var d := fresh()
	for type in GameNpcQuests.TYPES:
		var a := asked(d, type)
		var q := GameQuests.def(a[0])
		var t := GameNpcQuests.talk(d, a[1])
		ok(str(t["bare"]).begins_with("Hello Tess, I have a quest for ") and str(t["bare"]).ends_with(str(q["key"]) + "!"), "%s: %s" % [type, t["bare"]])
		ok(str(t["bare"]).substr(t["at"], str(t["key"]).length()) == t["key"] and t["key"] == q["key"], "%s: the thing stands where it is said to" % type)
		ok(not ("*" in str(t["bare"])) and not (" a a" in str(t["bare"])), "no asterisks")
		ok(t["stage"] == GameNpcQuests.OFFER and t["choices"][0]["id"] == "quest_take", "and they can say yes")
		var lines: Array = t["lines"].map(func(l): return l["text"])
		ok(lines[0] == q["text"] and lines.any(func(l): return str(l).contains(GameQuests.objective_text(q))) and lines.any(func(l): return str(l).contains("%d years" % int(q["objective"]["years"]))) and lines.any(func(l): return str(l).contains(GameQuests.reward_text(d, q))),
			"%s: the quest's own words, the task, the time and the pay: %s" % [type, lines])
		var said := {}
		for stage in [GameNpcQuests.DOING, GameNpcQuests.DONE]:
			var c := GameNpcQuests.call_of(d, q, stage)
			ok(int(c["at"]) >= 0 and not ("{" in str(c["text"])), "%s, %s: %s" % [type, stage, c["text"]])
			said[c["text"]] = true
		ok(said.size() == 2, "%s: other words when it is done" % type)
	d.heir.name = "[b]Iron[/b] Ring"
	var r := GameNpcQuests.call_of(d, GameQuests.def(asked(d, "gather")[0]), GameNpcQuests.OFFER)
	ok(int(r["at"]) > str(r["text"]).find("quest"), "the thing is found after a name that holds it too")


func _take_only_from_them() -> void:
	var d := fresh()
	var a := asked(d, "deliver")
	ok(d.quests.accept_block(d, a[0]).contains("speak to the"), "it is not taken at the board: %s" % d.quests.accept_block(d, a[0]))
	d.quests.accept(d, a[0])
	ok(d.quests.active.is_empty(), "and nothing comes of trying")
	ok(d.quests.accept_block(d, a[0], TOWN + "/house1:9") != "", "nor from somebody else")
	d.world.visit("greenvale")   # (met out in the fields, before the heir has set foot in the town)
	var r := GameNpcQuests.reply(d, a[1], "quest_take")
	ok(r["ok"] and d.quests.is_active(a[0]) and d.world.location == TOWN, "from them it is")
	ok(d.heir.inventory.has(GameQuests.def(a[0])["objective"]["item"]), "with the parcel")
	ok(d.journal.any(func(l): return str(l).contains("their word")), "and the journal says so")


## Each kind taken from the person, carried out, refused by the board, and paid by that same person.
func _each_kind() -> void:
	for type in GameNpcQuests.TYPES:
		var d := fresh()
		var a := take(d, type)
		var id: String = a[0]
		var q := GameQuests.def(id)
		var e := d.quests.entry(id)
		ok(absf(float(e["due"]) - d.world.year - float(q["objective"]["years"])) < 0.01, "%s has a time limit" % type)
		ok("Have" in str(GameNpcQuests.talk(d, a[1])["bare"]) or "Has" in str(GameNpcQuests.talk(d, a[1])["bare"]) or "Is there" in str(GameNpcQuests.talk(d, a[1])["bare"]), "%s: asked how it goes: %s" % [type, GameNpcQuests.talk(d, a[1])["bare"]])
		ok(GameNpcQuests.reply(d, a[1], "quest_give")["changed"] and d.quests.is_active(id), "%s: not done, not paid" % type)
		carry_out(d, id)
		ok(d.quests.is_complete(e), "%s: carried out" % type)
		if type == "visit":
			ok(d.heir.inventory.count(q["objective"]["item"]) == 1 and d.journal.any(func(l): return "finds the" in str(l)), "the thing lost is found, and in the pack")
		if type == "deliver":
			ok(not d.heir.inventory.has(q["objective"]["item"]), "the parcel is handed over in the other town")
			ok(d.quests.is_active(id) and d.quests.turn_in(d, id).size() == 1, "whose board does not pay")
		ok(d.journal.any(func(l): return str(l).contains("Go back to the")), "%s: the journal says whom to go back to" % type)
		d.world.visit(TOWN)
		d.quests.turn_in(d, id)
		ok(d.quests.is_active(id), "%s: nor does the board of the town" % type)
		d.quests.turn_in(d, id, TOWN + "/house1:9")
		ok(d.quests.is_active(id), "%s: nor anybody else" % type)
		var gold := d.heir.gold
		var r := GameNpcQuests.reply(d, a[1], "quest_give")
		ok(not d.quests.is_active(id) and d.heir.gold - gold == GameQuests.reward_gold(d, q) and d.heir.gold > gold, "%s: they pay" % type)
		ok(str(r["bare"]).contains(str(q["outcome"])) and ("Thank" in str(r["bare"]) or "forget" in str(r["bare"])), "%s: with their thanks: %s" % [type, r["bare"]])
		ok(d.quests.times_done("made." + type) == 1 and GameNotices.log_name("made." + type) != "made." + type, "%s: counted in the log by its kind" % type)
		ok(not d.heir.inventory.any(func(i): return GameItems.item_def(str(i)).get("kind", "") == "parcel"), "%s: nothing of theirs stays in the pack" % type)
		if type == "gather":
			ok(GameCraft.have(d, str(q["objective"]["material"])) == 0, "the material is handed over")
		var m := deed(d, "quest")
		ok(not m.is_empty() and m["who"] == [a[1]["id"]], "%s: they alone were there for it: %s" % [type, m])
		ok(GameNpcQuests.standing(d, a[1]["id"]).is_empty() and GameNpcQuests.sign_of(d, a[1]["id"]) == "", "%s: and ask no more this turn" % type)
		ok(not (("board" in GameTownMemory.card(d, m)) or ("notice" in GameTownMemory.card(d, m))) and not ("{" in str(GameTownMemory.say(d, a[1], 0).get("text", "{"))), "%s: they remember it as what they asked: %s" % [type, GameTownMemory.say(d, a[1], 0)])


func _carry_limit() -> void:
	var d := fresh()
	for i in int(GameData.bal("quest_max_active")):
		d.quests.active.append({"id": "hm_wolf_cull", "progress": 0, "gen": 1, "by": "Tess"})
	var a := asked(d, "gather")
	var t := GameNpcQuests.talk(d, a[1])
	ok(GameNpcQuests.sign_of(d, a[1]["id"]) == GameNpcQuests.OFFER and not (t["choices"] as Array).any(func(c): return c["id"] == "quest_take"), "a heir with all they can carry is asked, and cannot say yes")
	ok((t["lines"] as Array).any(func(l): return l["tone"] == "note" and "obligations" in str(l["text"])), "and is told why")


func _late() -> void:
	for type in GameNpcQuests.TYPES:
		var d := fresh()
		var a := take(d, type)
		d.world.year = float(d.quests.entry(a[0])["due"]) - 0.5
		var said: Array = d.pass_time(1.0)
		ok(not d.quests.is_active(a[0]) and said.any(func(l): return "has stopped waiting" in str(l)), "%s: out of time, it has failed: %s" % [type, said])
		var m := deed(d, "dropped")
		ok(not m.is_empty() and m["who"] == [a[1]["id"]] and int(m["n"]) == 1, "%s: held against the heir once, by whoever asked" % type)
		ok(d.journal.filter(func(l): return "will remember" in str(l) or GameTownMemory.card(d, m) in str(l)).size() == 1, "%s: and told once in the journal" % type)
		ok(not d.heir.inventory.any(func(i): return GameItems.item_def(str(i)).get("kind", "") == "parcel"), "%s: nothing of theirs stays" % type)
	var d := fresh()
	var a := take(d, "visit")
	carry_out(d, a[0])
	d.pass_time(60.0)
	ok(d.quests.is_active(a[0]), "what is done waits as long as it must")


func _given_up() -> void:
	for type in ["visit", "kill"]:
		var d := fresh()
		var a := take(d, type)
		ok(GameNpcQuests.choices(d, a[1]).map(func(c): return c["id"]) == ["quest_drop"], "it can be given up to whoever asked")
		ok(GameNpcQuests.reply(d, a[1], "quest_drop")["ok"] and d.quests.is_active(a[0]), "who asks whether the heir is sure")
		ok(GameNpcQuests.choices(d, a[1], true).map(func(c): return c["id"]) == ["quest_drop_yes", "quest_keep"], "yes or no")
		var r := GameNpcQuests.reply(d, a[1], "quest_drop_yes")
		ok(r["changed"] and not d.quests.is_active(a[0]) and GameNpcQuests.standing(d, a[1]["id"]).is_empty(), "%s: given up, it is not asked again" % type)
		ok(deed(d, "dropped")["who"] == [a[1]["id"]] and int(deed(d, "dropped")["n"]) == 1, "and they remember it")
		ok(d.journal.any(func(l): return "must ask somebody else" in str(l)), "the journal does not send it back to a board")


func _lost_again() -> void:
	var d := fresh()
	var a := take(d, "visit")
	carry_out(d, a[0])
	GameBags.lose(d.heir, str(GameQuests.def(a[0])["objective"]["item"]))
	var r := GameNpcQuests.reply(d, a[1], "quest_give")
	ok(r["ok"] and not d.quests.is_active(a[0]) and d.quests.times_done("made.visit") == 0 and not deed(d, "dropped").is_empty(), "found and lost again (stolen), it has failed and says so: %s" % [r["lines"]])


func _keepsake_kept() -> void:
	var d := fresh()
	for k in GameNpcQuests.data()["keepsakes"]:
		var item := str(k["item"])
		d.heir.inventory.append(item)
		ok("Somebody is waiting" in GameBags.why_not_let_go(d.heir, item), "%s cannot be let go" % item)
		ok(not bool(d.heir.inventory.count(item) != 1), "it is in the pack once")
		var gold := d.heir.gold
		GameItems.sell(d, item)
		ok(d.heir.gold == gold and d.heir.inventory.has(item), "nor sold")
	var a := take(d, "gather")
	var q := GameQuests.def(a[0])
	carry_out(d, a[0])
	GameCraft.add_material(d, str(q["objective"]["material"]), -1)
	ok(GameNpcQuests.sign_of(d, a[1]["id"]) == "" and not d.quests.is_complete(d.quests.entry(a[0])), "a material used for something else is asked for again")
	GameNpcQuests.reply(d, a[1], "quest_give")
	ok(d.quests.is_active(a[0]), "and not paid until it is whole")


## The board's own errands that fail are remembered by the town too, once, by those who asked on the board.
func _board_fails_too() -> void:
	for walked in [true, false]:
		var d := fresh()
		d.walked = walked
		d.sandbox_at = {}
		var id := ""
		for n in 60:
			for q in GameNotices.posted(d, TOWN):
				if id == "" and GameQuests.kind(q) == "deliver":
					id = str(q["id"])
					d.quests.accept(d, id)
			if id != "":
				break
			d.world.year += float(GameNotices.setting("turn_years"))
		ok(d.quests.is_active(id), "a parcel of the board's is taken")
		d.world.year = float(d.quests.entry(id)["due"])
		var said: Array = d.pass_time(1.0)
		ok(not d.quests.is_active(id), "and its time runs out")
		if not walked:
			ok(d.town_memory.is_empty(), "a house no town knows is not remembered")
			continue
		var m := deed(d, "dropped")
		ok(not m.is_empty() and int(m["n"]) == 1 and m["who"] == GameTownMemory.askers(TOWN, id), "the town holds a failed notice against the heir, once")
		ok(said.filter(func(l): return "memory" in str(l) or "remember" in str(l)).size() <= 1 and said.size() == said.filter(func(l): return d.journal.count(l) == 1).size(), "each line is in the journal once: %s" % [said])
	# one that lapses or passes on is no deed
	var d := fresh()
	var a := take(d, "kill")
	d.quests.close(d, d.quests.entry(a[0]), GameQuests.LAPSED)
	ok(d.town_memory.is_empty(), "a quest that lapsed is nobody's fault")


func _an_heir_dies() -> void:
	var d := fresh()
	var a := take(d, "visit")
	var due := float(d.quests.entry(a[0])["due"])
	d._die("slain in battle")
	d.choose_heir(0)
	ok(d.quests.is_active(a[0]) and float(d.quests.entry(a[0])["due"]) == due + float(GameNotices.setting("grace_years")), "the next heir takes it over, with a little longer")
	ok(deed(d, "dropped").is_empty(), "and it is no broken word")
	carry_out(d, a[0])
	GameNpcQuests.reply(d, a[1], "quest_give")
	ok(not d.quests.is_active(a[0]), "and the same person pays them")


## Whoever asked is no more (a town laid out anew): the board of the town pays.
func _gone() -> void:
	var d := fresh()
	var id := "made:hearthmere:1:0:10:visit:greenvale:1:hearthmere/house999~0"
	d.quests.active = [{"id": id, "progress": 0, "gen": 1, "by": "Tess", "due": 30.0}]
	carry_out(d, id)
	var q := GameQuests.def(id)
	ok(not GameNpcQuests.found_still(d, q) and d.quests.is_complete(d.quests.entry(id)), "nobody of that id lives there")
	ok(d.journal.any(func(l): return "the board in Hearthmere pays" in str(l)), "the journal says where to go instead")
	ok(GameGoal.all(d, Vector2i.ZERO).any(func(g): return g["id"] == "quest_pay" and g["tile"] == GameGoal.service_tile(TOWN, "board")), "and the arrow leads there")
	ok(d.quests.turn_in(d, id).size() == 1 and d.quests.is_active(id), "not from afar")
	d.world.visit(TOWN)
	var gold := d.heir.gold
	d.quests.turn_in(d, id)
	ok(not d.quests.is_active(id) and d.heir.gold > gold, "the board pays")


func _saves() -> void:
	var d := fresh()
	var a := take(d, "visit")
	carry_out(d, a[0])
	var b := take(d, "deliver")
	var back := GameDynasty.from_dict(JSON.parse_string(JSON.stringify(d.to_save())))
	ok(back.quests.active == d.quests.active, "they come back as they were: %s" % [back.quests.active])
	ok(GameNpcQuests.sign_of(back, a[1]["id"]) == GameNpcQuests.DONE and GameNpcQuests.standing(back, b[1]["id"])["stage"] == GameNpcQuests.DOING, "and so do the signs")
	back.walked = true   # (the loaded heir walks the open world again)
	GameNpcQuests.reply(back, a[1], "quest_give")
	back = GameDynasty.from_dict(JSON.parse_string(JSON.stringify(back.to_save())))
	ok(a[0] in back.quests.taken or int(str(a[0]).get_slice(":", 3)) < GameNotices.turn(back), "one that is ended stays ended")
	ok(back.town_memory[TOWN].size() == d.town_memory.get(TOWN, []).size() + 1, "with what is remembered of it")
	var old := d.to_save()
	old["quests"] = {"active": [], "done": [], "record": {}}
	ok(GameDynasty.from_dict(JSON.parse_string(JSON.stringify(old))).quests.active.is_empty(), "an older save loads")
	var rough := GameQuests.from_dict({"active": [{"id": a[0]}, {"id": "made:hearthmere:1:0:10:visit:greenvale:1:x"}]})
	ok(rough.active.size() == 1, "a damaged one as what holds together")


func _goal() -> void:
	var d := fresh()
	var a := take(d, "visit")
	var q := GameQuests.def(a[0])
	ok(GameGoal.all(d, Vector2i.ZERO).any(func(g): return g["id"] == "quest_visit" and g["tile"] == GameTravel.anchor_tile(str(q["objective"]["target"]))), "the arrow leads to where it was lost")
	ok(GameQuestRoad.pin(d, a[0]) == GameQuests.place_name(str(q["objective"]["target"])), "and so does the pin")
	carry_out(d, a[0])
	var g: Array = GameGoal.all(d, Vector2i.ZERO).filter(func(x): return x["id"] == "quest_back")
	ok(g.size() == 1 and g[0]["tile"] == GameNpcQuests.spot(d, a[1]["id"]) and "go back to the" in str(g[0]["label"]), "done, it leads back to them: %s" % [g])
	ok("The" in GameQuestRoad.pin(d, a[0]) , "the pin too")
	GameVillagers.walkers_near(d, 356.0, 180.0, 60.0, 11.0)
	ok(GameNpcQuests.spot(d, a[1]["id"]) != Vector2i.ZERO, "wherever they are")


func _no_dice() -> void:
	var d := fresh()
	var state := d.rng.state
	for type in GameNpcQuests.TYPES:
		var a := take(d, type)
		d.quests.active = d.quests.active.filter(func(e): return e["id"] == a[0])
		GameNpcQuests.signs(d, 356.0, 180.0)
		GameNpcQuests.greeting(d, Vector2i(356, 180), {}, -1.0e9)
		carry_out(d, a[0])
		GameNpcQuests.reply(d, a[1], "quest_give")
	ok(d.rng.state == state, "no die of the dynasty's is drawn")


func _autopilot() -> void:
	var d := fresh()
	d.heir.level = 60
	for n in 6:
		GameQuests.bot_tick(d)
		d.world.year += 3.0
	ok(d.quests.active.all(func(e): return GameNpcQuests.npc_of(str(e["id"])) == ""), "the autopilot takes nothing from anybody")
	d.quests.active = []
	var a := take(d, "gather")
	carry_out(d, a[0])
	GameQuests.bot_tick(d)
	ok(not d.quests.is_active(a[0]), "but a house handed to it is not left with a quest nobody ends")
	ok(d.quests.taken.all(func(t): return not GameQuests.def(t).is_empty()), "the log stays whole")


# ---------------------------------------------------------------- in the open world

func start(d: GameDynasty) -> GameSandbox:
	var sb := GameSandbox.start(d)
	sb.companions = []
	sb.creatures = []
	sb.rest_until = INF
	GameVillagers.walkers_near(d, 356.0, 180.0, 60.0, GameDay.hour(d))
	return sb


## Puts the heir beside somebody of the town who is out of doors and has a sign: their id.
func beside(sb: GameSandbox) -> String:
	for n in 40:
		var signs := GameNpcQuests.signs(sb.d, 356.0, 180.0)
		for w in GameVillagers.walkers_near(sb.d, 356.0, 180.0, 90.0, GameDay.hour(sb.d)):
			if not signs.has(str(w["id"])):
				continue
			sb.heir = Vector2i(floori(float(w["x"])), floori(float(w["z"]))) + Vector2i(1, 0)
			if str(GameTalk.beside(sb.d, sb.heir, GameDay.hour(sb.d)).get("id", "")) == str(w["id"]) and sb.door_here() == "" and GameAirship.mast_near(sb.heir.x, sb.heir.y, sb.d) == "":
				return str(w["id"])
		sb.d.world.year += 3.0
	ok(false, "nobody with a quest is ever out of doors")
	return ""


func _greeting() -> void:
	var d := fresh()
	var sb := start(d)
	var npc := beside(sb)
	var q: Dictionary = GameNpcQuests.standing(d, npc)["q"]
	GameTownMemory.note(d, TOWN, "beast", "wolf", [npc])   # (they have something to thank the heir for as well)
	var g := sb.greeting()
	ok(not g.is_empty() and g["who"]["id"] == npc and str(g["text"]).begins_with("Hello Tess, I have a quest for "), "coming near, they call out, before any other word: %s" % [g.get("text")])
	ok(g["key"] == q["key"] and str(g["text"]).substr(g["at"], str(g["key"]).length()) == g["key"], "with the thing marked")
	ok(str(sb.log[-1]["text"]).contains(str(g["text"])), "and it is in the log")
	sb.talk_last = -1.0e9
	sb.quest_last = -1.0e9
	var again := sb.greeting()
	ok(again.is_empty() or again["who"]["id"] != npc, "once a day")
	d.world_seconds += float(GameDay.data()["settings"]["day_seconds"])
	sb.quest_last = -1.0e9
	ok(not GameNpcQuests.greeting(d, sb.heir, sb.quest_seen, sb.quest_last).is_empty(), "the next day again")
	sb.heir += Vector2i(500, 0)
	ok(GameNpcQuests.greeting(d, sb.heir, {}, -1.0e9).is_empty(), "nobody calls across the land")
	d.battle = null
	d.state = "dead"
	ok(sb.greeting().is_empty(), "nor to a heir who has fallen")


func _alarm() -> void:
	var d := fresh()
	var sb := start(d)
	var npc := beside(sb)
	ok(GameNpcQuests.sign_of(d, npc) == GameNpcQuests.OFFER, "they have a sign")
	d.town_alarm = {"who": {npc: {"id": npc, "role": "folk", "state": "run", "x": float(sb.heir.x) - 1.0, "z": float(sb.heir.y), "dx": 0, "src": "street", "w": who_is(d, npc)}}}
	ok(GameNpcQuests.sign_of(d, npc) == "" and GameNpcQuests.greeting(d, sb.heir, {}, -1.0e9).is_empty(), "one who runs from an alarm has no sign and calls to nobody")
	d.town_alarm = {}


func _use() -> void:
	var d := fresh()
	var sb := start(d)
	var npc := beside(sb)
	var t := sb.use()
	ok(t.get("stage", "") == GameNpcQuests.OFFER and t["who"]["id"] == npc and str(t["bare"]).begins_with("Hello Tess"), "used, they say the same words: %s" % [t.get("bare")])
	GameNpcQuests.reply(d, t["who"], "quest_take")
	t = sb.use()
	ok(t.get("stage", "") == GameNpcQuests.DOING, "and then ask how it goes: %s" % [t.get("bare")])
	d.quests.abandon(d, str(GameNpcQuests.standing(d, npc)["id"]))
	d.town_memory = {}
	t = sb.use()
	ok(not t.has("stage") and t["ok"], "with nothing to ask they talk as anyone does")


func _counter() -> void:
	var d := fresh()
	var sb := start(d)
	var found := {}
	var rooms := GameSpaces.ids().map(func(i): return GameSpaces.space(i))
	for n in 200:
		for id in GameNpcQuests.ids(d, TOWN):
			var npc := GameNpcQuests.npc_of(id)
			if npc.ends_with(":person") and found.is_empty() and GameNpcQuests.sign_of(d, npc) != "":
				for s in rooms:
					if str(s.get("place", "")) == TOWN and str(s.get("service", "")) == str(GameNpcQuests.find(npc)["b"]["kind"]) and GameNpcQuests.keeper(d, str(s["id"])).get("id", "") == npc:
						found = {"npc": npc, "space": str(s["id"])}
		if not found.is_empty():
			break
		d.world.year += 3.0
	ok(not found.is_empty(), "in time a keeper asks who has a room to stand in")
	if found.is_empty():
		return
	sb.space = found["space"]
	sb.interior = GameInterior.cells(sb.space)
	sb.heir = GamePeople.cell_of(GamePeople.in_space(sb.space)[0]) + Vector2i(0, 1)
	var g := sb.greeting()
	ok(g.get("who", {}).get("id", "") == found["npc"], "the keeper calls out inside: %s" % [g.get("text")])
	var t := sb.use()
	ok(t.get("stage", "") == GameNpcQuests.OFFER and str(t["open"]) != "", "and speaks of it before the shop opens")
	sb.put_off[found["npc"]] = GameDay.day_number(d)
	t = sb.use()
	ok(not t.has("stage") and str(t["open"]) != "", "put off, the shop opens as ever")
	d.world_seconds += float(GameDay.data()["settings"]["day_seconds"]) * 0.5
	ok(GameShops.open_at(str(GameNpcQuests.find(found["npc"])["b"]["kind"]), GameDay.hour(d)) or GameNpcQuests.keeper(d, sb.space).is_empty(), "a shut shop has nobody at the counter")


# ---------------------------------------------------------------- drawn

func _bold() -> void:
	var line := "Hello Tess, I have a quest for a silver ring!"
	var at := line.find("silver ring")
	ok(QuestSign.bb(line, "silver ring", at) == "Hello Tess, I have a quest for a [b]silver ring[/b]!", "the thing is bold in the panel")
	ok(QuestSign.bb("Hello [b]Bo[/b], x!", "x", 17) == "Hello [lb]b]Bo[lb]/b], [b]x[/b]!", "and a name is never read as a mark")
	var p := QuestSign.paragraph(line, "silver ring", at, 200.0, 13)
	var plain := TextParagraph.new()
	plain.add_string(line, ThemeDB.fallback_font, 13)
	var one := QuestSign.paragraph(line, "silver ring", at, 2000.0, 13)
	ok(one.get_size().x > plain.get_size().x and p.get_size().x <= 200.0 and p.get_line_count() >= 2, "in the bubble it is drawn with heavier letters, and wraps")
	ok(QuestSign.bold() != ThemeDB.fallback_font and (QuestSign.bold() as FontVariation).variation_embolden > 0.0, "of a bold font")


func _frames(n: int = 3) -> void:
	for i in n:
		await process_frame


func _panel(scr: Node) -> Control:
	for c in scr.get_children():
		if c.get_script() != null and str(c.get_script().resource_path).ends_with("talk_panel.gd") and not c.is_queued_for_deletion():
			return c
	return null


func _button(n: Node, words: String) -> Button:
	for b in n.find_children("*", "Button", true, false):
		if str((b as Button).text).contains(words) and not b.is_queued_for_deletion():
			return b
	return null


## Presses a button as a finger or a mouse does, where it is on the screen.
func _press(b: Button, touch: bool) -> void:
	var at := b.get_global_rect().get_center()
	for down in [true, false]:
		if touch:
			var t := InputEventScreenTouch.new()
			t.position = at * root.content_scale_factor
			t.pressed = down
			Input.parse_input_event(t)
		var m := InputEventMouseButton.new()
		m.button_index = MOUSE_BUTTON_LEFT
		m.position = at * root.content_scale_factor
		m.global_position = m.position
		m.pressed = down
		root.push_input(m)
		await process_frame


func _world(view: String, touch: int, size: float) -> Array:
	UiSettings.force_touch = touch
	GraphicsSettings.set_world_view(view)
	var app: Node = GameApp.new()
	root.add_child(app)
	await _frames(4)
	app.new_game("Tess", "warrior", "faetouched", 77, "human")
	var d: GameDynasty = app.dynasty
	d.pending_event = {}
	d.heir.level = 10
	d.world.weather_id = "clear"
	to_hour(d, 11.0)
	app.show_sandbox()
	root.content_scale_factor = size
	var scr: Control = app.current
	scr.sb.companions = []
	scr.sb.creatures = []
	scr.sb.rest_until = INF
	GameVillagers.walkers_near(d, 356.0, 180.0, 60.0, GameDay.hour(d))
	var npc := beside(scr.sb)
	scr.set_process(false)
	scr.sb.landed += 1
	scr._process(0.0)
	await _frames()
	return [app, scr, npc]


func _screen(view: String, touch: int, size: float) -> void:
	var tag := "%s%s at %d%%" % [view, " on touch" if touch == 1 else "", int(size * 100.0)]
	var w: Array = await _world(view, touch, size)
	var app: Node = w[0]
	var scr: Control = w[1]
	var npc: String = w[2]
	var d: GameDynasty = app.dynasty
	scr.overlay.queue_redraw()
	await _frames()
	ok(scr._bubble_pos.has(npc), "%s: they are drawn, so the sign is" % tag)
	var rows := QuestSign.placed(GameNpcQuests.signs(d, scr.sb.heir.x, scr.sb.heir.y), scr._bubble_pos, scr._bubble_top, scr._bubble_pos.get(npc, Vector2.ZERO), 20.0)
	ok(rows.any(func(r): return r["id"] == npc and r["sign"] == GameNpcQuests.OFFER), "%s: over their head" % tag)
	scr._bubbles.clear()
	scr.sb.quest_seen = {}
	scr.sb.quest_last = -1.0e9
	scr._greet_wait = -1.0
	scr._process(0.01)
	ok(scr._bubbles.has(npc) and scr._bubbles.get(npc, {}).has("rich") and str(scr._bubbles[npc]["text"]).begins_with("Hello Tess, I have a quest for "), "%s: they call out, the thing in bold" % tag)
	scr.overlay.queue_redraw()
	await _frames()
	ok(scr._bubble_top.has(npc) and scr._bubble_top[npc] < scr._bubble_pos[npc].y, "%s: the bubble is drawn, the sign on it" % tag)
	scr._use()
	await _frames(4)
	var panel := _panel(scr)
	ok(panel != null, "%s: used, the talk panel opens" % tag)
	if panel == null:
		app.queue_free()
		return
	var q: Dictionary = GameNpcQuests.standing(d, npc)["q"]
	ok(panel._rich.visible and not panel._said.visible and "[b]%s[/b]!" % q["key"] in panel._rich.text and panel._rich.get_parsed_text() == GameNpcQuests.call_of(d, q, GameNpcQuests.OFFER)["text"], "%s: with the same words, the thing in bold: %s" % [tag, panel._rich.get_parsed_text()])
	ok(panel._rich.size.y >= 16.0 and panel._rich.get_content_height() <= panel._rich.size.y + 1.0, "%s: all of them" % tag)
	var texts: Array = panel.body.find_children("*", "Label", true, false).map(func(l): return l.text)
	ok(texts.has(q["text"]) and texts.any(func(t): return str(t).begins_with("Reward: ")) and texts.any(func(t): return str(t).begins_with("Time: ")), "%s: and what it is about" % tag)
	var scroll: ScrollContainer = panel.body.get_parent()
	for b in panel.body.find_children("*", "Button", true, false):
		scroll.ensure_control_visible(b)
		await process_frame
		ok(scroll.get_global_rect().grow(1.0).encloses(Rect2((b as Button).global_position, Vector2(1.0, (b as Button).size.y))) and scroll.size.x + 1.0 >= (b as Button).size.x and (b as Button).size.y >= (44.0 if touch == 1 else 32.0), "%s: '%s' can be reached" % [tag, (b as Button).text])
	var yes := _button(panel, "I will do it")
	scroll.ensure_control_visible(yes)
	await _frames()
	await _press(yes, touch == 1)
	await _frames()
	ok(d.quests.is_active(str(q["id"])), "%s: pressed, it is taken" % tag)
	ok(panel._said.visible and _button(panel, "I will do it") == null and _button(panel, "I cannot do this") != null and _button(panel, "Farewell") != null, "%s: they are glad, and it can be given up" % tag)
	_button(panel, "I cannot do this").pressed.emit()
	await _frames()
	ok(d.quests.is_active(str(q["id"])) and _button(panel, "Yes, I give it up") != null, "%s: not without asking" % tag)
	_button(panel, "No, I will see").pressed.emit()
	await _frames()
	d.quests.entry(str(q["id"]))["progress"] = GameQuests.goal(q)
	if GameQuests.kind(q) == "visit":
		d.give_item(str(q["objective"]["item"]))
	elif GameQuests.kind(q) == "gather":
		GameCraft.add_material(d, str(q["objective"]["material"]), GameQuests.goal(q))
	panel.queue_free()
	await _frames()
	scr._bubbles.clear()
	scr.sb.quest_last = -1.0e9
	scr._greet_wait = -1.0
	scr._process(0.01)
	ok(str(scr._bubbles.get(npc, {}).get("text", "")).begins_with("Tess!"), "%s: done, they call the heir over: %s" % [tag, scr._bubbles.get(npc, {}).get("text")])
	scr._use()
	await _frames(4)
	panel = _panel(scr)
	var gold := d.heir.gold
	_button(panel, "It is done").pressed.emit()
	await _frames()
	ok(d.heir.gold > gold and not d.quests.is_active(str(q["id"])) and panel._said.text.contains(str(q["outcome"])), "%s: and pay with thanks" % tag)
	ok(panel.body.find_children("*", "Label", true, false).any(func(l): return str(l.text).begins_with("Quest complete")), "%s: the panel says what was paid" % tag)
	root.content_scale_factor = 1.0
	app.queue_free()
	await _frames(4)


## By gamepad: the first answer takes the quest, B goes back.
func _pad() -> void:
	var w: Array = await _world("top", 0, 1.0)
	var app: Node = w[0]
	var scr: Control = w[1]
	var d: GameDynasty = app.dynasty
	scr._use()
	await _frames(4)
	var panel := _panel(scr)
	var id := str(GameNpcQuests.standing(d, w[2])["id"])
	app.pad.set_on(true)
	await _frames(3)
	var f: Control = root.gui_get_focus_owner()
	ok(f is Button and panel.is_ancestor_of(f), "the pad is in the panel (%s)" % [f])
	_button(panel, "I will do it").grab_focus()
	for down in [true, false]:
		var ev := InputEventJoypadButton.new()
		ev.button_index = JOY_BUTTON_A
		ev.pressed = down
		root.push_input(ev)
		await process_frame
	await _frames(4)
	ok(d.quests.is_active(id), "A takes the quest")
	f = root.gui_get_focus_owner()
	ok(f != null and panel.is_ancestor_of(f), "and the focus stays in the panel")
	app.go_back()
	await _frames(4)
	ok(_panel(scr) == null, "back closes it")
	app.queue_free()
	await _frames(4)
