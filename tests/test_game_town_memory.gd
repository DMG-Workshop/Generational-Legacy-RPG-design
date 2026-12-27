## What the people of a town remember of the family's deeds (GameTownMemory): a creature met that they ran from or the guards were after, one
## run from, notices done and given up, gifts, works, calls and debts; who was there and how word reaches the rest; how it fades, passes to
## an heir and is put right; what they say, call out, give and ask for in the shops; the caps, the save, damaged saves and old ones; that a
## house no town knows keeps nothing and draws no die; and the talk panel, the board, the map's card and the Kingdom panel in both views, on
## touch and at 200% text.
## Run: godot --headless --path . -s res://tests/test_game_town_memory.gd
extends SceneTree

const GameApp := preload("res://ui/play/game_app.gd")
const UiSettings := preload("res://ui/play/ui_settings.gd")
const GraphicsSettings := preload("res://ui/play/graphics_settings.gd")
const DIR := "user://test_town_memory/"
const TOWN := "hearthmere"
const M := preload("res://core/game/game_town_memory.gd")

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
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DIR))
	GameDynasty.save_path = DIR + "save.json"
	GameSaves.base = GameDynasty.save_path
	UiSettings.path = DIR + "settings.cfg"
	UiSettings.set_access("reduced_motion", true)
	UiSettings.force_touch = 0
	root.size = Vector2i(1280, 720)
	for t in ["test_data", "test_unknown_house", "test_drove_off", "test_fell", "test_fled", "test_fled_first", "test_word_spreads", "test_quests", "test_kingdom_and_league", "test_debts", "test_fades", "test_heirs", "test_talk", "test_short", "test_every_line", "test_call", "test_thanks_once", "test_own_family", "test_amends", "test_mended_by_help", "test_prices", "test_counter", "test_caps", "test_save", "test_damaged", "test_no_dice", "test_cards"]:
		call(t)
	for view in ["top", "25d"]:
		await test_screen(view, 0, 1.0)
	await test_screen("25d", 1, 1.0)
	await test_screen("top", 1, 2.0)
	UiSettings.force_touch = -1
	print("town memory tests: %d checks, %d failures" % [checks, fails])
	quit(1 if fails > 0 else 0)


func _fresh(seed_value: int = 77) -> GameDynasty:
	var d := GameDynasty.new_game(seed_value, "Tess", "warrior", "faetouched", "human", GameSex.FEMALE)
	d.pending_event = {}
	d.heir.level = 10
	d.heir.gold = 500
	d.world.weather_id = "clear"
	d.world.year = 20.0
	d.world_seconds = _day() * 3.0
	d.world_seconds += _day() * fposmod(11.0 - GameDay.hour(d), 24.0) / 24.0
	d.walked = true
	return d


func _day() -> float:
	return float(GameDay.data()["settings"]["day_seconds"])


## Two people of the town: one who was there and one who was not.
func _people() -> Array:
	var out: Array = []
	for b in GameTown.buildings(TOWN):
		if str(b["kind"]) == "house":
			for r in GameVillagers.residents(b):
				if str(r["creature"]) == "":
					out.append(_who(str(r["id"])))
	return out


func _who(id: String, job: String = "farmer") -> Dictionary:
	return {"id": id, "job_id": job, "job": "Farmer", "work": "field", "race": "human", "class": "warrior", "scale": 1.0, "creature": "", "place": TOWN, "gate": "", "x": 0.0, "z": 0.0, "asleep": false, "dist": 1.0, "where": "street"}


func _start(d: GameDynasty) -> GameSandbox:
	var sb := GameSandbox.start(d)
	sb.companions = []
	sb.creatures = []
	sb.rest_until = INF
	GameVillagers.walkers_near(d, 356.0, 180.0, 60.0, 11.0)
	return sb


## A creature by the town's gate with the guards after it, the heir inside: [sandbox, creature].
func _alarm(d: GameDynasty, level: int, until: String) -> Array:
	var sb := _start(d)
	var g: Dictionary = GameWalls.gates(TOWN)[0]
	sb.heir = (g["centre"] as Vector2i) - (g["dir"] as Vector2i) * 6
	var at := Vector2((g["centre"] as Vector2i) + (g["dir"] as Vector2i) * 5) + Vector2(0.5, 0.5)
	var a := GameBehaviour.new_agent(9000, "wolf", at.x, at.y)
	a["level"] = level
	sb.creatures.append(a)
	_ticks(sb, 300, until)
	return [sb, a]


func _ticks(sb: GameSandbox, most: int, until: String) -> void:
	for i in most:
		sb.tick += 1
		GameTownAlarm.tick(sb)
		sb.d.world_seconds += float(GameSandbox.setting("tick_seconds"))
		if until != "" and str(sb.d.town_alarm.get("foes", {}).get(9000, {}).get("state", "")) == until:
			return


## The heir meets it, and the fight ends so.
func _fight(sb: GameSandbox, a: Dictionary, result: String) -> Array:
	sb.heir = Vector2i(Vector2(a["x"], a["z"]).floor())
	ok(sb.begin_fight(sb.creatures.find(a)), "the fight begins")
	sb.d.battle.result = result
	var msgs := sb.d.finish_battle()
	sb.after_fight()
	return msgs


func _deed(d: GameDynasty, k: String, place: String = TOWN) -> Dictionary:
	for e in M.deeds(d, place):
		if e["k"] == k:
			return e
	return {}


func test_data() -> void:
	ok(M.validate().is_empty(), "the data are sound (%s)" % str(M.validate()))
	var good: Dictionary = M.data().duplicate(true)
	var wrong := [["settings", "hearsay", 1.0], ["settings", "deeds", 99], ["settings", "price_most", 40], ["settings", "heir_share", 100], ["settings", "short", 0.1], ["settings", "gift_items", ["no such loaf"]], ["settings", "spread_days", 0],
		["kinds", "beast", {"good": true}], ["kinds", "stole", {}], ["text", "ask", ""], ["text", "extra", "Hm."], ["text", "right", "{nobody} knows."]]
	for w in wrong:
		var bad := good.duplicate(true)
		bad[w[0]][w[1]] = w[2]
		M._cache = bad
		ok(M.validate().size() >= 1, "%s %s of %s is told of" % w)
	for change in [["beast", "first", ["One."]], ["beast", "kin", []], ["gave", "heard", ["The {what}.", "Yes."]], ["fled", "mend", 20], ["quest", "card", "{heir} did it"], ["quest", "years", 0]]:
		var bad := good.duplicate(true)
		bad["kinds"][change[0]][change[1]] = change[2]
		M._cache = bad
		ok(M.validate().size() >= 1, "%s.%s of %s is told of" % change)
	for block in ["settings", "kinds", "text"]:
		var bad := good.duplicate(true)
		bad.erase(block)
		M._cache = bad
		ok(M.validate().size() == 1, "%s missing is told of" % block)
	M._cache = {}


## A house that has never walked the open world is known to nobody: nothing is kept, said or priced.
func test_unknown_house() -> void:
	var d := _fresh()
	d.walked = false
	var before := GameReplay.fingerprint(d)
	ok(M.note(d, TOWN, "gave") == "" and M.note(d, TOWN, "dropped", "hm_first_job") == "", "nothing is noted")
	ok(M.abandon_line(d, "hm_first_job") == "", "nothing is threatened on the board")
	ok(GameReplay.fingerprint(d) == before and not d.to_save().has("town_memory"), "and the save and its fingerprint are as they were")
	ok(M.price_mult(d) == 1.0 and M.town_lines(d, TOWN).is_empty(), "no price or card knows of it")
	var bot := GameDynasty.new_game(5, "Bram", "warrior", "faetouched", "human")
	for i in 3:
		GameBot.live_life(bot)
		if bot.state == "succession":
			GameBot.choose_best(bot)
	ok(bot.town_memory.is_empty() and not bot.walked, "the autopilot's lives leave no memory")


func test_drove_off() -> void:
	var d := _fresh()
	var got := _alarm(d, 9, "fight")
	var there: Array = d.town_alarm["who"].values().filter(func(w): return w["role"] == "guard").map(func(w): return str(w["id"]))
	ok(there.size() >= 1, "guards are out after it")
	var msgs := _fight(got[0], got[1], "victory")
	var e := _deed(d, "beast")
	ok(not e.is_empty() and e["w"] == "wolf" and e["by"] == "Tess" and int(e["g"]) == 1, "the town remembers the heir met the wolf (%s)" % str(e))
	ok((e["who"] as Array).size() >= 1 and (e["who"] as Array).all(func(id): return id in there), "and those who were there are named by who they are")
	ok(msgs.any(func(m): return str(m).contains("will remember it")), "the heir is told so (%s)" % str(msgs))
	ok(d.town_met.is_empty(), "nothing is left over")
	# the same creature with nobody about it is nobody's business
	var d2 := _fresh()
	var sb := _start(d2)
	sb.heir = Vector2i(20, 20)
	var a := GameBehaviour.new_agent(9000, "wolf", 21.5, 20.5)
	sb.creatures.append(a)
	_fight(sb, a, "victory")
	ok(d2.town_memory.is_empty(), "a wolf nobody saw is no deed")


func test_fell() -> void:
	var d := _fresh()
	d.town_met = {"place": TOWN, "what": "wolf", "who": ["x:0"], "hurt": []}
	d.state = "succession"
	var msgs: Array = []
	M.after_fight(d, "defeat", msgs)
	ok(not _deed(d, "fell").is_empty() and msgs.size() == 1, "an heir who dies for them is remembered")
	d.town_met = {"place": TOWN, "what": "wolf", "who": ["x:0"], "hurt": []}
	d.state = "life"
	d.town_memory = {}
	M.after_fight(d, "defeat", msgs)
	ok(d.town_memory.is_empty(), "one who is dragged home has done nothing to thank or blame them for")


func test_fled() -> void:
	var d := _fresh()
	var got := _alarm(d, 60, "feared")
	ok(d.town_alarm["hurt"].size() >= 1, "the guards are hurt")
	# (one more guard has seen it)
	var sb: GameSandbox = got[0]
	d.town_alarm["foes"][9000]["state"] = "seen"
	d.town_alarm["who"]["g:0"] = {"id": "g:0", "role": "guard", "state": "chase", "t": 0, "x": 0.0, "z": 0.0, "uid": 9000}
	_fight(sb, got[1], "fled")
	var e := _deed(d, "fled")
	ok(not e.is_empty() and M.weight(d, e) < 0.0, "running while people are hurt is held against the heir")
	ok((d.town_alarm["hurt"] as Dictionary).keys().any(func(id): return id in e["who"]), "by the hurt first of all")


func test_fled_first() -> void:
	var d := _fresh()
	d.town_alarm = {"who": {"a:0": {"id": "a:0", "role": "folk", "foe": "wolf"}}, "foes": {7: {"state": "seen", "id": "wolf"}}, "hurt": {}, "town": {"id": TOWN}}
	M.met(d, [{"uid": 7, "id": "wolf"}])
	ok(d.town_met.get("who", []) == ["a:0"], "one who ran from it was there")
	M.after_fight(d, "fled", [])
	ok(d.town_memory.is_empty() and not d.town_left.is_empty(), "nobody is hurt: nothing is held against the heir")
	ok(M.beaten(d, TOWN, "boar", ["g:1"]) == "" and M.beaten(d, "ironford", "wolf", ["g:1"]) == "", "nor for another creature or another town")
	ok(M.beaten(d, TOWN, "wolf", ["g:1"]) != "" and _deed(d, "fled")["who"] == ["g:1", "a:0"], "until the guards are beaten back by it")
	ok(M.beaten(d, TOWN, "wolf", ["g:1"]) == "", "once")
	d.town_memory = {}
	d.town_left = {"place": TOWN, "what": "wolf", "who": [], "day": GameDay.day_number(d)}
	d.world_seconds += _day()
	ok(M.beaten(d, TOWN, "wolf", ["g:1"]) == "", "and not on another day")
	d.town_alarm["foes"][7]["state"] = "driven"
	M.met(d, [{"uid": 7, "id": "wolf"}])
	ok(d.town_met.is_empty(), "a creature the guards have driven off already is no help to them")


func test_word_spreads() -> void:
	var d := _fresh()
	var folk := _people()
	M.note(d, TOWN, "beast", "wolf", [folk[0]["id"]])
	var first := M.known(d, TOWN, folk[0]["id"])
	ok(first.size() == 1 and bool(first[0]["first"]), "who was there knows at once")
	var knew := -1
	for day in 6:
		var n := folk.filter(func(w): return not M.known(d, TOWN, w["id"]).is_empty()).size()
		ok(n >= knew, "day %d: word only spreads (%d)" % [day, n])
		if day == 0:
			ok(n == 1, "nobody else on the day itself")
		knew = n
		d.world_seconds += _day()
	ok(knew == folk.size(), "in a few days everyone has heard (%d of %d)" % [knew, folk.size()])
	var other := M.known(d, TOWN, folk[1]["id"])
	ok(float(other[0]["w"]) < float(first[0]["w"]) and not bool(other[0]["first"]), "and thinks less of it than one who was there")
	ok(M.known(d, "ironford", folk[0]["id"]).is_empty(), "it is this town's own")


func test_quests() -> void:
	var d := _fresh()
	d.world.location = TOWN
	d.quests.active.append({"id": "hm_first_job", "progress": GameQuests.goal(GameQuests.def("hm_first_job")), "gen": 1, "by": "Tess"})
	var msgs := d.quests.turn_in(d, "hm_first_job")
	var e := _deed(d, "quest")
	ok(not e.is_empty() and (e["who"] as Array).size() >= 1, "a notice done is remembered by those who asked (%s)" % str(e))
	ok(e["who"] == M.askers(TOWN, "hm_first_job") and M.askers(TOWN, "hm_first_job").all(func(id): return _people().any(func(w): return w["id"] == id)), "always the same people of the town")
	ok(msgs.any(func(m): return str(m).contains("will remember it")), "the heir is told")
	d.town_memory = {}
	d.quests.active.append({"id": "hm_wolf_cull", "progress": 0, "gen": 1, "by": "Tess"})
	ok(M.abandon_line(d, "hm_wolf_cull").contains("Hearthmere"), "the board says it before a notice is given up")
	d.quests.abandon(d, "hm_wolf_cull")
	ok(M.weight(d, _deed(d, "dropped")) < 0.0, "a notice given up is held against the heir")


func test_kingdom_and_league() -> void:
	var d := _fresh()
	d.heir.age = 30.0
	d.heir.gold = 100000
	d.world.location = TOWN
	d.kingdom_gen = GameKingdom.CURRENT
	ok(bool(GameKingdom.give(d, TOWN)["ok"]) and not _deed(d, "gave").is_empty(), "a gift to the town is remembered")
	d.kingdom["fight"] = {"id": TOWN}
	GameKingdom.after_fight(d, "victory", [])
	ok(not _deed(d, "fought").is_empty(), "and a fight for it")
	d.kingdom["fight"] = {"id": TOWN}
	GameKingdom.after_fight(d, "fled", [])
	ok(not _deed(d, "ran").is_empty(), "and one run from")
	d.town_memory = {}
	d.stores = {"stone": 200, "clay": 200}
	var b := GameFrontier.build_defence(d, "firebreak")
	ok(not bool(b["ok"]) or _deed(d, "work").get("w", "") == "firebreak", "and what the house builds for it (%s)" % str(b))
	var h := {"id": TOWN, "kind": "town", "name": "Hearthmere", "homes": 10, "order": 60, "chest": 0, "works": GameWorks.BLANK.merged({"doing": {"id": "well", "year": 20}}, true)}
	GameWorks.on_year(d, h, 20, [])
	ok(M.deeds(d, TOWN).any(func(e): return e["w"] == "well"), "and a work of a town of its own")
	for how in M.LEAGUE:
		ok(M.KINDS.has(M.LEAGUE[how]) and GameLeague.data()["text"].has(how), "an envoy's answer '%s' is a deed" % how)
	d.town_memory = {}
	var p := {"id": "ironford", "name": "Ironford", "x": 0, "z": 0, "kind": "trade", "bond": 50}
	d.kingdom["pacts"] = [p]
	GameLeague._settle(d, p, "refused", -5)
	ok(not _deed(d, "refused", "ironford").is_empty(), "a call turned down is held against the house there")


func test_debts() -> void:
	var d := _fresh()
	var msgs: Array = []
	M.bank(d, "debt", msgs)
	var towns: Array = d.town_memory.keys()
	ok(towns.size() >= 1 and towns.all(func(t): return M.keeper_id(t, "bank") in d.town_memory[t][0]["who"]), "a town with a bank hears of a debt, its banker first (%s)" % str(towns))
	M.bank(d, "paid", [])
	ok(towns.all(func(t): return _deed(d, "debt", t).is_empty()), "and one paid in time settles it")


func test_fades() -> void:
	var d := _fresh()
	M.note(d, TOWN, "gave")
	var e := _deed(d, "gave")
	var was := M.weight(d, e)
	d.world.year += 4.0
	ok(M.weight(d, e) < was and M.weight(d, e) > 0.0, "it weighs less with the years")
	d.world.year += 20.0
	ok(M.weight(d, e) == 0.0, "and nothing in the end")
	M.prune(d)
	ok(d.town_memory.is_empty(), "when it is let go")
	M.note(d, TOWN, "gave")
	d.world.year += 1.0
	M.note(d, TOWN, "gave")
	ok(M.deeds(d, TOWN).size() == 1 and int(_deed(d, "gave")["n"]) == 2, "the same again within a few years is more of the one")
	ok(M.weight(d, _deed(d, "gave")) > was, "and weighs more")


func test_heirs() -> void:
	var d := _fresh()
	d.heir.age = 40.0
	M.note(d, TOWN, "beast", "wolf", ["x:0"])
	M.note(d, TOWN, "gave")
	var was := M.weight(d, _deed(d, "beast"))
	d.retire() if d.can_retire() else d._die("old age")
	ok(d.state == "succession", "the heir's life is over")
	var c: GameHeir = d.candidates[0]
	c.parent_names = ["Tess", "Bram"]
	d.choose_heir(0)
	var e := _deed(d, "beast")
	ok(not e.is_empty() and _deed(d, "gave").is_empty(), "the strong one passes on, the small one goes")
	ok(M.weight(d, e) < was and M.weight(d, e) >= was * 0.4, "weakened (%.2f of %.2f)" % [M.weight(d, e), was])
	ok(M._kin(d, e) == "mother", "of whom the heir is a child")
	var lines := {}
	for h in 400:
		var s := M.say(d, _who("x:0"), h)
		if not s.is_empty():
			lines[s["text"]] = true
	ok(lines.keys().any(func(l): return str(l).contains("Your mother, Tess, saved")), "they speak to the heir of their mother (%s)" % str(lines.keys()))
	ok(M.when(d, e) == "in Tess's day", "and of her day")
	c.parent_names = ["(distant cousin of Tess)"]
	ok(M._kin(d, e) == "forebear", "to a cousin, of a forebear")
	for i in 4:
		d._die("old age")
		d.choose_heir(0)
	ok(d.town_memory.is_empty(), "and in a few generations it is forgotten")


func test_talk() -> void:
	var d := _fresh()
	var folk := _people()
	var who: Dictionary = folk[0]
	var plain := GameTalk.talk(d, who, 11.0)
	ok(plain["choices"] == GameTalk.choices_of(who), "with nothing to remember they talk as ever")
	M.note(d, TOWN, "beast", "wolf", [who["id"]])
	var now := GameTalk.talk(d, who, 11.0)
	ok(str(now["bare"]).to_lower().contains("wolf"), "one who was there names the deed (%s)" % now["bare"])
	ok(str(now["bare"]).begins_with(str(plain["bare"]).substr(0, 20)), "beside what they say anyway")
	ok(now["choices"].any(func(c): return c["id"] == "memory_ask") and not now["choices"].any(func(c): return c["id"] == "memory_amends"), "and may be asked about the house")
	var said := M.talk_reply(d, who, "memory_ask")
	ok(str(said["bare"]).contains("Tess drove off a dire wolf") and str(said["bare"]).contains("today"), "the answer is the deed in plain words (%s)" % said["bare"])
	ok(GameTalk.talk(d, folk[1], 11.0)["bare"] == GameTalk.talk(_fresh(), folk[1], 11.0)["bare"], "one who has not heard says nothing new")
	who["asleep"] = true
	ok(not str(GameTalk.talk(d, who, 11.0)["bare"]).to_lower().contains("wolf") and M.talk_choices(d, who).is_empty(), "nor does a sleeper")
	var guard := _who("g:0", "gate_guard")
	M.deeds(d, TOWN)[0]["who"].append("g:0")
	ok(range(0, 400, 100).all(func(h): return str(M.say(d, guard, h)["text"]) in M.kind("beast")["guard"].map(func(l): return GameText.fill(l, {"what": "dire wolf", "heir": "Tess", "house": d.dynasty_name, "town": "Hearthmere", "by": "Tess"}))), "a guard who was there speaks as one")


func test_short() -> void:
	var d := _fresh()
	var who: Dictionary = _people()[0]
	M.note(d, TOWN, "fled", "wolf", [who["id"]])
	var t := GameTalk.talk(d, who, 11.0)
	ok(str(t["bare"]).to_lower().contains("wolf") and bool(M.say(d, who, 0)["short"]), "one let down says so and no more (%s)" % t["bare"])
	ok(t["choices"].any(func(c): return c["id"] == "memory_amends"), "but can be asked how to put it right")
	ok(M.mind(d, TOWN, who["id"])["tier"] == "short" and M.thank(d, who) == "", "and gives nothing")


## Every line of every kind, filled: no word left open, no "a" before a vowel sound.
func test_every_line() -> void:
	var d := _fresh()
	var bad := RegEx.create_from_string("\\b[Aa] [aeiouAEIOU]")
	var what := {"creature": ["wolf", "ogre"], "quest": ["hm_first_job"], "work": ["well", "levee"], "place": ["ironford"], "none": [""]}
	for k in M.KINDS:
		for w in what[M.kind(k)["what"]]:
			d.town_memory = {}
			M.note(d, TOWN, k, w, ["x:0"])
			var e := _deed(d, k)
			ok(not e.is_empty(), "%s is noted" % k)
			var all: Array = [M.card(d, e)]
			for g in ["first", "guard", "heard", "kin", "call"]:
				for i in (M.kind(k).get(g, []) as Array).size():
					all.append(M._line(d, TOWN, e, g, i))
			for line in all:
				ok(str(line) != "" and not str(line).contains("{") and bad.search(str(line)) == null, "%s: %s" % [k, line])


func test_call() -> void:
	var d := _fresh()
	var who: Dictionary = _people()[0]
	ok(M.call_line(d, who, 3) == "" and M.call_percent(d, who, 12) == 12, "nobody calls out for nothing")
	M.note(d, TOWN, "beast", "wolf", [who["id"]])
	ok(M.call_line(d, who, 3).contains("wolf") and M.call_percent(d, who, 12) > 12, "one who was there calls out, and sooner (%s)" % M.call_line(d, who, 3))
	ok(M.call_percent(d, who, 70) == 70, "a gate guard no less than before")


func test_thanks_once() -> void:
	var d := _fresh()
	var folk := _people()
	M.note(d, TOWN, "beast", "wolf", [folk[0]["id"], folk[1]["id"]])
	var gold := d.heir.gold
	var pack := d.heir.inventory.size()
	ok(M.thank(d, folk[2]) == "", "one who was not there has nothing to give")
	var said := M.thank(d, folk[0])
	ok(said != "" and (d.heir.gold > gold or d.heir.inventory.size() > pack), "one who was gives something small (%s)" % said)
	ok(d.heir.gold - gold <= 20, "and it is small")
	ok(M.thank(d, folk[0]) == "" and M.thank(d, folk[1]) == "", "once for a deed")
	var kinds := {}
	for s in 40:
		var o := _fresh(100 + s)
		M.note(o, TOWN, "beast", "wolf", ["x:0"])
		kinds["gold" if M.thank(o, _who("x:0")).contains("gold") else "item"] = true
	ok(kinds.size() == 2, "sometimes coin, sometimes something to eat")


## The heir's own family at home (GameFamilyHome) stand in the town but are no townspeople: no thanks, no grudge, no amends of theirs.
func test_own_family() -> void:
	for k in ["beast", "fled"]:
		var d := _fresh()
		d.walked = true
		var kin := _who(GameFamilyHome.ID + "7")
		M.note(d, TOWN, k, "wolf", [kin["id"], "x:0"])
		ok(M.say(d, _who("x:0"), 0) != {}, "a townsperson speaks of it (%s)" % k)
		ok(M.say(d, kin, 0) == {} and M.thank(d, kin) == "" and M.talk_choices(d, kin).is_empty() and M.person_lines(d, kin).is_empty(), "one of the heir's own does not (%s)" % k)
		ok(M.call_line(d, kin, 1) == "" and M.call_percent(d, kin, 12) == 12, "nor calls out about it (%s)" % k)


func test_amends() -> void:
	var d := _fresh()
	var who: Dictionary = _people()[0]
	M.note(d, TOWN, "ran", "", [who["id"]])
	d.heir.gold = 0
	ok(M.amends(d, who).contains("gold") and int(_deed(d, "ran")["left"]) == 100, "nothing is put right for nothing")
	d.heir.gold = 1000
	M.amends(d, who)
	ok(d.heir.gold == 1000 - M.amends_gold(d) and int(_deed(d, "ran")["left"]) == 50, "gold puts half of it right")
	M.amends(d, who)
	ok(_deed(d, "ran").is_empty() and M.mind(d, TOWN, who["id"]).is_empty(), "and twice the whole")


func test_mended_by_help() -> void:
	var d := _fresh()
	var who: Dictionary = _people()[0]
	M.note(d, TOWN, "dropped", "hm_first_job", [who["id"]])
	ok(M.mind(d, TOWN, who["id"])["tier"] == "short", "let down")
	var line := M.note(d, TOWN, "beast", "wolf", [who["id"]])
	ok(M.mind(d, TOWN, who["id"])["tier"] == "thanks" and int(_deed(d, "dropped")["left"]) < 100, "help makes up for it")
	line = M.note(d, TOWN, "fought")
	ok(_deed(d, "dropped").is_empty() and line.contains("old matter rest"), "and more of it settles it (%s)" % line)


func test_prices() -> void:
	var d := _fresh()
	d.world.location = TOWN
	var base := GameItems.price_mult(d)
	M.note(d, TOWN, "beast", "wolf", ["x:0"])
	ok(M.price_mult(d) == 1.0, "no shop has heard on the day")
	d.world_seconds += _day() * 5.0
	ok(M.price_mult(d) < 1.0 and is_equal_approx(GameItems.price_mult(d), base * M.price_mult(d)), "then prices are a little kinder (%.2f)" % M.price_mult(d))
	d.world.location = "ironford"
	ok(M.price_mult(d) == 1.0, "in that town")
	d.world.location = TOWN
	for k in ["fell", "host", "freed", "cured", "fought"]:
		M.note(d, TOWN, k, "wolf" if k == "fell" else "")
	d.world_seconds += _day() * 5.0
	ok(M.price_percent(d, TOWN) == int(M.data()["settings"]["price_most"]), "never more than a little")
	var kept := d.town_memory
	var opened: Array = []
	for id in GameData.items:
		if int(GameItems.item_def(id).get("price", 0)) <= 0:
			continue
		d.town_memory = kept
		var with := GameItems.price(d, id)
		var best := GameShops.best_price(d, id)
		d.town_memory = {}
		var without := GameItems.price(d, id)
		if with > without or (with < best and with + 1 < without):
			opened.append([id, with, without, best])
	ok(opened.is_empty(), "thanks never raise a price nor open a trade that was not there (%s)" % str(opened))
	d.town_memory = {}
	for k in ["fled", "ran", "broke", "profited"]:
		M.note(d, TOWN, k, "wolf" if k == "fled" else "")
	d.world_seconds += _day() * 5.0
	ok(M.price_percent(d, TOWN) == -int(M.data()["settings"]["price_most"]), "nor dearer")


func test_counter() -> void:
	var d := _fresh()
	d.world.location = TOWN
	var id := M.keeper_id(TOWN, "store")
	ok(id != "" and M.keeper_line(d, TOWN, "store") == "", "the storekeeper has nothing to say of the house")
	M.note(d, TOWN, "beast", "wolf", [id])
	ok(M.keeper_line(d, TOWN, "store").contains("wolf"), "until they have (%s)" % M.keeper_line(d, TOWN, "store"))
	var sp := "world/hearthmere/store"
	ok(str(GamePeople.talk(d, sp, GamePeople.in_space(sp)[0])["text"]).contains("wolf"), "and says it at the counter")


func test_caps() -> void:
	var d := _fresh()
	var beasts := GameData.creatures.map(func(c): return str(c["id"]))
	for i in 40:
		M.note(d, TOWN, "beast", beasts[i % beasts.size()], range(20).map(func(n): return "p%d:%d" % [i, n]))
		M.note(d, "town_%d" % i, "gave")
	var s: Dictionary = M.data()["settings"]
	ok(M.deeds(d, TOWN).size() == int(s["deeds"]) and M.deeds(d, TOWN).all(func(e): return (e["who"] as Array).size() <= int(s["who"])), "a town keeps so many deeds, a deed so many people")
	ok(d.town_memory.size() == int(s["towns"]) and d.town_memory.has(TOWN), "and the house so many towns, the least of them let go")
	ok(JSON.stringify(d.town_memory).length() < 40000, "it stays small (%d letters)" % JSON.stringify(d.town_memory).length())


func test_save() -> void:
	var d := _fresh()
	M.note(d, TOWN, "beast", "wolf", ["x:0", "x:1"])
	M.note(d, TOWN, "dropped", "hm_first_job")
	var text := JSON.stringify(d.to_save())
	var back := GameDynasty.from_dict(JSON.parse_string(text))
	ok(JSON.stringify(back.town_memory, "", true) == JSON.stringify(d.town_memory, "", true), "the memory comes back as it was")
	ok(GameReplay.fingerprint(back) == GameReplay.fingerprint(d), "and the save reads the same")
	ok(M.awake(back), "a house with a memory is known")
	var old: Dictionary = JSON.parse_string(text)
	old.erase("town_memory")
	ok(GameDynasty.from_dict(old).town_memory.is_empty(), "an old save has none")
	ok(not GameDynasty.new_game(3, "Bo", "warrior", "faetouched", "human").to_save().has("town_memory"), "nor has a new game's")


func test_damaged() -> void:
	for v in [null, 7, "x", [], {"hearthmere": 5}, {"hearthmere": [3, null, {}]}, {"hearthmere": [{"k": "stole"}]}, {"hearthmere": [{"k": "beast", "w": "no such"}]}, {"hearthmere": [{"k": "gave", "w": "wolf"}]}, {"": [{"k": "gave"}]}]:
		ok(M.load_state(v).is_empty(), "%s is no memory" % str(v))
	var e: Dictionary = M.load_state({"hearthmere": [{"k": "gave", "y": "soon", "d": INF, "g": -4, "who": 9, "left": 900, "n": 99, "t": "yes", "by": []}]})["hearthmere"][0]
	ok(e["who"] == [] and int(e["left"]) == 100 and int(e["n"]) == 4 and int(e["g"]) == 1 and e["by"] == "", "a damaged one is read clean (%s)" % str(e))
	var many := {}
	for i in 60:
		many["t%d" % i] = range(60).map(func(_n): return {"k": "gave"})
	ok(M.load_state(many).size() <= 12 and M.load_state(many).values().all(func(l): return l.size() <= 8), "and never above the caps")


func test_no_dice() -> void:
	var d := _fresh()
	var state := d.rng.state
	var who := _who("x:0")
	M.note(d, TOWN, "beast", "wolf", ["x:0"])
	M.note(d, TOWN, "fled", "ogre", ["x:0"])
	GameTalk.talk(d, who, 11.0)
	M.thank(d, who)
	M.amends(d, who)
	M.town_lines(d, TOWN)
	M.on_succession(d)
	ok(d.rng.state == state, "no die of the dynasty's is drawn")
	var a := _fresh()
	var b := _fresh()
	for o in [a, b]:
		M.note(o, TOWN, "beast", "wolf", ["x:0"])
	ok(M.thank(a, who) == M.thank(b, who) and GameTalk.talk(a, who, 9.0) == GameTalk.talk(b, who, 9.0), "the same house hears the same words")


func test_cards() -> void:
	var d := _fresh()
	ok(M.town_lines(d, TOWN).is_empty() and M.person_lines(d, _who("x:0")).is_empty(), "nothing to show")
	M.note(d, TOWN, "beast", "wolf", ["x:0"])
	M.note(d, TOWN, "refused")
	d.world_seconds += _day() * 5.0
	var lines := M.town_lines(d, TOWN).map(func(l): return str(l["text"]))
	ok(lines[0].contains("Hearthmere") and lines[1] == "Tess drove off a dire wolf that came for the townspeople (5 days ago)", "the town's card says it plainly (%s)" % str(lines))
	ok(M.person_lines(d, _who("x:0"))[0].begins_with("Was there:") and M.person_lines(d, _who("x:9"))[0].begins_with("Has heard:"), "and the talk panel who was there")
	d.world.year += 3.0
	ok(M.when(d, _deed(d, "beast")) == "3 years ago", "in years when they are years")


# ---------------------------------------------------------------- the screens

func _labels(n: Node) -> Array:
	var out: Array = []
	for c in n.find_children("*", "Label", true, false):
		if (c as Label).is_visible_in_tree():
			out.append((c as Label).text)
	return out


func _button(n: Node, words: String) -> Button:
	for b in n.find_children("*", "Button", true, false):
		if str((b as Button).text).contains(words):
			return b
	return null


func _frames(n: int = 3) -> void:
	for i in n:
		await process_frame


func test_screen(view: String, touch: int, size: float) -> void:
	var tag := "%s%s at %d%%" % [view, " on touch" if touch == 1 else "", int(size * 100.0)]
	UiSettings.force_touch = touch
	GraphicsSettings.set_world_view(view)
	var app: Node = GameApp.new()
	root.add_child(app)
	await _frames(4)
	app.new_game("Tess", "warrior", "faetouched", 77, "human")
	var d: GameDynasty = app.dynasty
	d.pending_event = {}
	d.heir.gold = 5000
	d.world.weather_id = "clear"
	app.show_sandbox()
	root.content_scale_factor = size
	var scr: Control = app.current
	scr.set_process(false)
	ok(d.walked, "%s: the house is known once it walks" % tag)
	var who: Dictionary = _people()[0]
	M.note(d, TOWN, "ran", "", [who["id"]])
	d.world_seconds += _day() * 5.0
	scr._open_talk(GameTalk.talk(d, who, 11.0))
	await _frames()
	var panel: Control = null
	for c in scr.get_children():
		if c.get_script() != null and str(c.get_script().resource_path).ends_with("talk_panel.gd"):
			panel = c
	ok(panel != null, "%s: the talk panel opens" % tag)
	ok(_labels(panel).any(func(t): return str(t).begins_with("Was there:")), "%s: it says what they remember" % tag)
	var scroll: ScrollContainer = panel.body.get_parent()
	for b in panel.body.find_children("*", "Button", true, false):
		scroll.ensure_control_visible(b)
		await process_frame
		ok(scroll.get_global_rect().grow(1.0).encloses(Rect2((b as Button).global_position, Vector2(1.0, (b as Button).size.y))) and scroll.get_global_rect().size.x + 1.0 >= (b as Button).size.x, "%s: '%s' can be reached" % [tag, (b as Button).text])
	_button(panel, "put it right").pressed.emit()
	await _frames()
	ok(int(_deed(d, "ran")["left"]) == 50 and _button(panel, "put it right") == null, "%s: and can be paid once in a talk" % tag)
	_button(panel, "What do people here").pressed.emit()
	await _frames()
	ok(_labels(panel).any(func(t): return str(t).contains("Tess ran from a fight for the town")), "%s: and asked what is said" % tag)
	panel.queue_free()
	await _frames()
	scr._open_world_map()
	await _frames()
	for c in scr.get_children():
		if c.has_method("select"):
			c.select(TOWN)
			await _frames()
			ok(_labels(c).any(func(t): return str(t).contains("What Hearthmere remembers")), "%s: the town's card on the map says it too" % tag)
			c.queue_free()
	await _frames()
	d.heir.age = 30.0
	d.kingdom_gen = GameKingdom.CURRENT
	scr._open_kingdom()
	await _frames()
	ok(scr.sb.town_id() == TOWN and _labels(scr).any(func(t): return str(t).contains("What Hearthmere remembers")), "%s: and the Kingdom panel" % tag)
	root.content_scale_factor = 1.0
	app.queue_free()
	await _frames(4)
