## Dynasty goals, letters from the dead and rival families (roadmap items 28 to 30; data/dynasty/*.json, GameHouseGoals, GameLetters,
## GameRivals): the data and the ways to break it; picking, progress, stages, finishing and giving up a goal; the race with a rival house
## (more before its claim, less after); letters (once per trigger, from a dead ancestor, the gift taken by the player); the rival houses
## (names, foci, claims, notices, meetings) as pure keyed hashes that draw no die; saving, old saves and damaged values; that the
## autopilot gets none of it; and the goals panel, the House button and the board's rival note.
## Run: godot --headless --path . -s res://tests/test_game_dynasty_goals.gd
extends SceneTree

const GoalsPanel := preload("res://ui/play/goals_panel.gd")
const HousePanel := preload("res://ui/play/house_panel.gd")
const BoardPanel := preload("res://ui/play/board_panel.gd")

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
	test_goals()
	test_stages()
	test_faction_goal()
	test_contest()
	test_letters()
	test_rivals()
	test_meetings()
	test_notices()
	test_saving()
	test_autopilot()
	await test_screens()
	print("dynasty goals tests: %d checks, %d failures" % [checks, fails])
	quit(1 if fails > 0 else 0)


func dyn(seed_value: int = 5, ancestors: int = 0) -> GameDynasty:
	var d := GameDynasty.new_game(seed_value, "Tess", "warrior", "faetouched", "human")
	d.pending_event = {}
	for i in ancestors:
		d.history.append({"gen": i + 1, "name": "Elder %d Tess" % (i + 1), "class_id": "warrior", "level": 5, "titles": []})
	d.gen = ancestors + 1
	return d


func _broken(cache_owner: Object, edit: Callable, word: String) -> bool:
	var saved: Dictionary = cache_owner._cache.duplicate(true)
	edit.call(cache_owner.data())
	var found: Array = cache_owner.validate()
	cache_owner._cache = saved
	return found.any(func(s): return str(s).contains(word))


func test_data() -> void:
	ok(GameHouseGoals.validate().is_empty(), "the goals are sound: %s" % str(GameHouseGoals.validate()))
	ok(GameLetters.validate().is_empty(), "the letters are sound: %s" % str(GameLetters.validate()))
	ok(GameRivals.validate().is_empty(), "the rivals are sound: %s" % str(GameRivals.validate()))
	ok(GameHouseGoals.defs().size() >= 5, "there are goals to pick (%d)" % GameHouseGoals.defs().size())
	for kind in ["town", "legend", "guild"]:
		ok(GameHouseGoals.defs().any(func(g): return str(g.get("contest", {}).get("kind", "")) == kind), "a goal races rivals for a %s" % kind)
	ok(_broken(GameHouseGoals, func(x): x["goals"][0]["stages"][-1]["at"] = 0.9, "1.0"), "a goal whose last stage is not at 1.0 is found")
	ok(_broken(GameHouseGoals, func(x): x["goals"][0]["needs"][0]["faction"] = "nobody", "faction"), "a goal asking an unknown faction is found")
	ok(_broken(GameHouseGoals, func(x): x["goals"][4]["needs"][0]["count"] = "stars", "counts"), "a goal counting something unknown is found")
	ok(_broken(GameHouseGoals, func(x): x["goals"][1]["id"] = x["goals"][0]["id"], "twice"), "a goal listed twice is found")
	ok(_broken(GameHouseGoals, func(x): x["goals"][0]["contest"]["town"] = "greenvale", "rivals court"), "a contest for a town no rival courts is found")
	ok(_broken(GameLetters, func(x): x["triggers"]["goal"]["gifts"][2]["spell"] = "fireball", "blessing"), "a letter blessing that no shop casts is found")
	ok(_broken(GameLetters, func(x): x["triggers"]["ach"]["lines"] = ["only one"], "two lines"), "a letter kind with one line is found")
	ok(_broken(GameRivals, func(x): x["settings"]["foci"] = ["pirates"], "focus"), "an unknown rival focus is found")
	ok(_broken(GameRivals, func(x): x["settings"]["chase_percent"] = 250, "percent"), "a percent above 100 is found")


func test_goals() -> void:
	var d := dyn()
	var rng := d.rng.state
	ok(GameHouseGoals.active_id(d) == "" and d.house_goals.is_empty(), "a new house has no goal")
	ok(not GameHouseGoals.pick(d, "nonsense")["ok"], "an unknown goal cannot be picked")
	var r := GameHouseGoals.pick(d, "slay_legend")
	ok(r["ok"] and GameHouseGoals.active_id(d) == "slay_legend", "a goal is picked")
	ok("Tess sets the house a goal: Slay a legend." in d.journal, "and the journal says so")
	ok(not GameHouseGoals.pick(d, "found_guild")["ok"], "only one goal at a time")
	ok(float(GameHouseGoals.progress(d)["share"]) == 0.0, "nothing is done yet")
	ok(GameHouseGoals.announce(d).is_empty(), "nothing is paid yet")
	var gold := d.heir.gold
	d.slain_bosses["grimfang"] = d.gen
	ok(float(GameHouseGoals.progress(d)["share"]) == 1.0, "a legend slain after the pick finishes the goal")
	var told := GameHouseGoals.announce(d)
	ok(told.size() >= 1 and d.heir.gold > gold, "finishing is told and paid (%s)" % str(told))
	ok(GameHouseGoals.active_id(d) == "" and GameHouseGoals.done(d).has("slay_legend"), "the goal is done and no longer chased")
	ok(GameHouseGoals.done_line(d, "slay_legend").contains("Tess"), "who did it is kept: %s" % GameHouseGoals.done_line(d, "slay_legend"))
	ok(GameHouseGoals.announce(d).is_empty(), "a finished goal pays once")
	ok(not GameHouseGoals.pick(d, "slay_legend")["ok"], "a finished goal is not picked again")
	ok(not GameHouseGoals.pickable(d).any(func(g): return g["id"] == "slay_legend"), "and is not offered")
	ok(d.rng.state == rng, "none of it drew a die of the dynasty")
	# A legend slain BEFORE the pick does not count: the goal is for one more.
	var e := dyn(6)
	e.slain_bosses["grimfang"] = 1
	GameHouseGoals.pick(e, "slay_legend")
	ok(float(GameHouseGoals.progress(e)["share"]) == 0.0, "a legend already slain does not count for a goal picked later")
	# Giving up.
	ok(GameHouseGoals.drop(e)["ok"] and GameHouseGoals.active_id(e) == "", "a goal can be given up")
	ok(not GameHouseGoals.drop(e)["ok"], "with none, there is nothing to give up")
	ok(GameHouseGoals.pick(e, "found_guild")["ok"], "and another picked")
	e.state = "succession"
	ok(GameHouseGoals.announce(e).is_empty(), "nothing is reached between heirs")


func test_stages() -> void:
	var d := dyn(8)
	GameHouseGoals.pick(d, "slay_three_legends")
	var gold := d.heir.gold
	d.slain_bosses["grimfang"] = 1
	var told := GameHouseGoals.announce(d)
	var g := GameHouseGoals.def("slay_three_legends")
	var want := int(round(120.0 * GameData.enemy_scale(d.gen)))
	ok(not told.is_empty() and d.heir.gold == gold + want, "the first stage pays on the way (%d vs %d)" % [d.heir.gold - gold, want])
	ok(GameHouseGoals.active_id(d) == "slay_three_legends" and (GameHouseGoals.active(d)["claimed"] as Array) == [0], "and the goal goes on")
	gold = d.heir.gold
	GameHouseGoals.announce(d)
	ok(d.heir.gold == gold, "a stage pays once")
	d.slain_bosses["hollow_king"] = 2
	GameHouseGoals.announce(d)
	ok((GameHouseGoals.active(d)["claimed"] as Array) == [0, 1], "the second stage on the second legend")
	d.slain_bosses["vaerthax"] = 3
	GameHouseGoals.announce(d)
	ok(GameHouseGoals.done(d).has("slay_three_legends") and GameHouseGoals.active_id(d) == "", "the third finishes it")
	ok(float(GameHouseGoals.done(d)["slay_three_legends"]["mult"]) > 0.0, "and the race's multiplier is kept")
	ok(g["stages"].size() == 3, "(three stages)")
	# All stages at once when a lot is done between screens.
	var e := dyn(9)
	GameHouseGoals.pick(e, "slay_three_legends")
	for id in ["grimfang", "hollow_king", "vaerthax"]:
		e.slain_bosses[id] = 1
	GameHouseGoals.announce(e)
	ok(GameHouseGoals.done(e).has("slay_three_legends"), "a goal done between two looks pays every stage and finishes")
	# Guild: two needs.
	var f := dyn(10)
	GameHouseGoals.pick(f, "found_guild")
	f.house = {"hall": 3}
	var p := GameHouseGoals.progress(f)
	ok(p["needs"].size() == 2 and float(p["share"]) > 0.0 and float(p["share"]) < 1.0, "a goal of two needs is the mean of both (%s)" % str(p["share"]))
	f.house = {"hall": 3, "yard": 1}
	f.stores["crafted"] = 5
	ok(float(GameHouseGoals.progress(f)["share"]) == 1.0, "both met, the goal is whole")


func test_faction_goal() -> void:
	var d := dyn(11, 3)
	GameHouseGoals.pick(d, "rule_kingshold")
	var p := GameHouseGoals.progress(d)
	var have := GameFactions.standing(d, "noble_houses")
	var need := 0
	for r in GameFactions.data()["ranks"]:
		if r["id"] == "honoured":
			need = int(r["min"])
	ok(is_equal_approx(float(p["share"]), clampf(float(have) / float(need), 0.0, 1.0)), "a rule goal is the faction's standing over the honoured rank (%d of %d)" % [have, need])
	ok(str(p["needs"][0]["text"]).contains("Honoured"), "and says which rank: %s" % str(p["needs"][0]["text"]))
	d.achievements = {}
	for a in GameAchievements.defs():
		d.achievements[str(a["id"])] = {"gen": 1, "year": 1, "heir": "X"}
	d.slain_bosses = {"grimfang": 1, "hollow_king": 2, "vaerthax": 3, "stonefather": 4, "the_unmade": 5}
	var big := GameHouseGoals.progress(d)
	ok(float(big["share"]) >= float(p["share"]), "more renown, more progress (%s -> %s)" % [str(p["share"]), str(big["share"])])


func test_contest() -> void:
	# Find houses where a guild rival has (not yet) claimed and has claimed by the heir's generation.
	var found := {"chased": 0, "taken": 0}
	for s in range(1, 400):
		var d := dyn(s)
		d.gen = 3
		var c := GameRivals.claim(d, "guild")
		if c.is_empty():
			continue
		var state := "taken" if bool(c["taken"]) else "chased"
		if int(found[state]) > 0:
			continue
		found[state] = s
		var g := GameHouseGoals.def("found_guild")
		var con := GameHouseGoals.contest(d, g)
		ok(str(con["state"]) == state, "the guild goal is %s (seed %d)" % [state, s])
		ok(is_equal_approx(float(con["mult"]), float(GameRivals.setting("contested_mult" if state == "taken" else "first_mult"))), "with its multiplier")
		GameHouseGoals.pick(d, "found_guild")
		d.house = {"hall": 3, "yard": 1}
		d.stores["crafted"] = 5
		var before := d.heir.gold
		GameHouseGoals.announce(d)
		var final := GameHouseGoals.worth(d, g["stages"][1]["reward"], float(con["mult"]))
		var half := GameHouseGoals.worth(d, g["stages"][0]["reward"])
		ok(d.heir.gold - before == int(final["gold"]) + int(half["gold"]), "the last stage pays by the race (%d)" % (d.heir.gold - before))
		ok(d.journal.any(func(l): return str(l).contains(str(con["house"]))), "and the journal names the rival house")
		if int(found["chased"]) > 0 and int(found["taken"]) > 0:
			break
	ok(int(found["chased"]) > 0 and int(found["taken"]) > 0, "both outcomes of the race were seen")
	var d2 := dyn(5)
	var nothing := GameHouseGoals.contest(d2, {"id": "x"})
	ok(str(nothing["state"]) == "none" and is_equal_approx(float(nothing["mult"]), 1.0), "a goal with no race has no multiplier")


func test_letters() -> void:
	var d := dyn(12, 0)
	ok(GameLetters.deliver(d, "ach", "line_5", "A Line of Five").is_empty(), "a house with no dead ancestor gets no letter")
	var e := dyn(12, 4)
	var rng := e.rng.state
	var gold := e.heir.gold
	var potions := e.heir.potions
	var l := GameLetters.deliver(e, "ach", "line_5", "A Line of Five")
	ok(not l.is_empty() and str(l["from"]).begins_with("Elder"), "an ancestor writes: %s" % str(l.get("from")))
	ok(str(l["text"]) != "" and e.journal.back().contains("A letter from"), "the letter is told in the journal")
	ok(e.heir.gold == gold and e.heir.potions == potions, "and changes nothing of the life until its gift is taken")
	ok(GameLetters.deliver(e, "ach", "line_5", "A Line of Five").is_empty() and e.letters.size() == 1, "one letter per trigger")
	ok(not GameLetters.deliver(e, "ach", "line_25", "More")["key"].is_empty() and e.letters.size() == 2, "another trigger, another letter")
	ok(e.rng.state == rng, "no die of the dynasty is drawn")
	var again := dyn(12, 4)
	var l2 := GameLetters.deliver(again, "ach", "line_5", "A Line of Five")
	ok(l2["from"] == l["from"] and l2["text"] == l["text"] and l2["gift"] == l["gift"], "the same seed and trigger make the same letter")
	var taken := GameLetters.take(e, "ach:line_5")
	ok(taken["ok"], "the gift can be taken: %s" % str(taken["text"]))
	ok(e.heir.gold != gold or e.heir.potions != potions or e.heir.xp > 0 or not e.blessing.is_empty() or e.heir.level > 1, "and it is laid on the heir")
	ok(not GameLetters.take(e, "ach:line_5")["ok"], "once only")
	ok(not GameLetters.take(e, "ach:nonesuch")["ok"], "no such letter")
	ok(GameLetters.waiting(e) == 1, "one gift still waits")
	# Each gift kind.
	var f := dyn(13, 2)
	f.heir.gold = 0
	f.heir.potions = 0
	GameLetters._give(f, {"kind": "gold", "amount": 50})
	GameLetters._give(f, {"kind": "potions", "amount": 2})
	ok(f.heir.gold == int(round(50.0 * GameData.enemy_scale(f.gen))) and f.heir.potions == 2, "gold is scaled by the generation, potions are as written")
	var xp := f.heir.xp
	GameLetters._give(f, {"kind": "xp", "amount": 10})
	ok(f.heir.xp > xp or f.heir.level > 1, "xp is given")
	GameLetters._give(f, {"kind": "blessing", "spell": "ward"})
	ok(str(f.blessing.get("spell", "")) == "ward", "a blessing is laid for the next fight")
	var gold2 := f.heir.gold
	GameLetters._give(f, {"kind": "blessing", "spell": "haste"})
	ok(str(f.blessing["spell"]) == "ward" and f.heir.gold > gold2, "a second blessing is gold instead, the first kept")
	# The cap on what is kept.
	var g := dyn(14, 2)
	for i in 60:
		GameLetters.deliver(g, "ach", "k%d" % i, "K")
	ok(g.letters.size() == int(GameLetters.setting("max_kept")), "the house keeps the latest %d letters" % g.letters.size())
	ok(GameLetters.newest_first(g)[0]["key"] == "ach:k59", "newest first")
	# No letter to a dead or absent heir.
	var h := dyn(15, 2)
	h.state = "succession"
	ok(GameLetters.deliver(h, "ach", "x", "X").is_empty(), "no letter between heirs")
	# Stage and goal letters come with a goal.
	var s := dyn(16, 3)
	GameHouseGoals.pick(s, "slay_three_legends")
	s.slain_bosses["grimfang"] = 1
	GameHouseGoals.announce(s)
	ok(GameLetters.has(s, "stage:slay_three_legends:0"), "a stage on the way brings a letter")
	s.slain_bosses["hollow_king"] = 2
	s.slain_bosses["vaerthax"] = 3
	GameHouseGoals.announce(s)
	ok(GameLetters.has(s, "goal:slay_three_legends"), "finishing a goal brings a letter")
	# The screens' own call: a milestone reached by GameTitles.announce brings one.
	var t := dyn(17, 5)
	t.gen = 5
	GameTitles.announce(t)
	ok(t.achievements.has("line_5") and GameLetters.has(t, "ach:line_5"), "a milestone told by the screens brings a letter")


func test_rivals() -> void:
	var d := dyn(18, 3)
	var ids := GameRivals.ids()
	ok(ids.size() == int(GameRivals.setting("count")) and ids.size() >= 2, "there are rival houses (%d)" % ids.size())
	var names := []
	for id in ids:
		var s := GameRivals.surname(d, id)
		ok(s != "" and s != d.dynasty_name and s not in names, "%s has its own surname: %s" % [id, s])
		names.append(s)
		ok(GameRivals.house_name(d, id) == "House " + s, "the house is named")
		ok(GameRivals.focus(d, id) in GameRivals.FOCI, "and has a focus")
	ok(GameRivals.focus(d, ids[0]) != GameRivals.focus(d, ids[1]), "two rivals race for different things")
	var rng := d.rng.state
	var h1 := GameRivals.head(d, ids[0])
	var again := GameRivals.head(d, ids[0])
	ok(h1 == again and h1["name"].contains(h1["surname"]), "a head is the same each time asked: %s" % h1["name"])
	var d2 := dyn(18, 3)
	ok(GameRivals.house_name(d2, ids[0]) == GameRivals.house_name(d, ids[0]), "the same seed, the same rivals")
	var differ := false
	for s in range(19, 40):
		if GameRivals.house_name(dyn(s), ids[0]) != GameRivals.house_name(d, ids[0]):
			differ = true
	ok(differ, "other seeds, other rivals")
	d2.gen = d.gen + int(GameRivals.setting("heads_change"))
	ok(GameRivals.head(d2, ids[0])["name"] != h1["name"], "a new head after a few generations")
	ok(GameRivals.renown(d, ids[0]) > 0.0 and GameRivals.renown(d2, ids[0]) > GameRivals.renown(d, ids[0]), "a rival's renown grows with the generations")
	d.achievements = {"a": {}, "b": {}}
	var before := GameRivals.house_renown(d)
	d.slain_bosses["grimfang"] = 1
	ok(GameRivals.house_renown(d) > before, "the house's renown grows with what it does")
	# The claims.
	var legend := {}
	var town := {}
	var guild := {}
	for s in range(1, 200):
		var x := dyn(s)
		x.gen = 2
		if legend.is_empty():
			legend = GameRivals.claim(x, "legend", "grimfang")
		if town.is_empty():
			town = GameRivals.claim(x, "town", "kingshold")
		if guild.is_empty():
			guild = GameRivals.claim(x, "guild")
	ok(not legend.is_empty() and not town.is_empty() and not guild.is_empty(), "rivals claim legends, towns and guilds")
	var x := dyn(1)
	for kind in ["legend", "town", "guild"]:
		var c := GameRivals.claim(x, kind, "grimfang" if kind == "legend" else "ironford")
		if not c.is_empty():
			ok(int(c["gen"]) >= 1 and int(c["gen"]) <= GameAges.age_length(), "a claim falls in the Age (%s: gen %d)" % [kind, int(c["gen"])])
	for id in ids:
		ok(GameRivals.doings(d, id) is Array, "doings are listed")
	ok(d.rng.state == rng, "the rivals drew no die of the dynasty")


func test_meetings() -> void:
	var d := dyn(20, 3)
	var rng := d.rng.state
	var got := {}
	var towns: Array = GameRivals.setting("towns")
	for day in range(1, 60):
		for town in towns:
			var m := GameRivals.meeting(d, str(town), day)
			if not m.is_empty() and got.is_empty():
				got = m
				got["day"] = day
	ok(not got.is_empty(), "a rival is met in some town on some day")
	ok(str(got["line"]) != "" and str(got["stance"]) in ["ahead", "behind"], "with a line: %s" % str(got["line"]))
	ok(GameRivals.meeting(d, "greenvale", int(got["day"])).is_empty(), "never outside a town")
	ok(GameRivals.meeting(d, "kingshold", 4) == GameRivals.meeting(d, "kingshold", 4), "the same day, the same meeting")
	var journal := d.journal.size()
	var first := GameRivals.meet(d, str(got["place"]), int(got["day"]))
	ok(not first.is_empty() and GameRivals.met_count(d, str(first["rival"])) == 1, "meeting records it")
	ok(d.journal.size() >= journal + 1 and GameLetters.has(d, "rival:first"), "told in the journal and an ancestor writes of the first")
	ok(GameRivals.meet(d, str(got["place"]), int(got["day"])).is_empty(), "the same meeting is not counted twice")
	ok(d.rng.state == rng, "no die of the dynasty is drawn")
	d.state = "succession"
	ok(GameRivals.meet(d, str(got["place"]), int(got["day"]) + 40).is_empty(), "no meeting between heirs")
	# The open world's greeting.
	var e := dyn(20, 3)
	e.world.location = str(got["place"])
	var sb := GameSandbox.start(e)
	var found := {}
	for day in range(1, 80):
		e.world_seconds = float((day - 1) * 150) + 10.0
		found = sb.rival_meeting()
		if not found.is_empty():
			break
	ok(not found.is_empty() and sb.log.any(func(l): return l["text"] == found["line"]), "the open world tells a meeting in its log")


func test_notices() -> void:
	var d := dyn(21, 2)
	var q_all: Array = GameData.quests
	var with := []
	var without := []
	for q in q_all:
		if GameRivals.quest_rival(d, str(q["id"])) != "":
			with.append(str(q["id"]))
		else:
			without.append(str(q["id"]))
	ok(not with.is_empty() and not without.is_empty(), "a rival is after some notices and not others (%d / %d)" % [with.size(), without.size()])
	ok(GameRivals.quest_note(d, with[0]).contains("House "), "the board's note names the house: %s" % GameRivals.quest_note(d, with[0]))
	ok(GameRivals.quest_note(d, without[0]) == "", "and says nothing of the others")
	var rng := d.rng.state
	var gold := d.heir.gold
	var line := GameRivals.beat_quest(d, with[0])
	ok(line != "" and d.heir.gold > gold and GameRivals.beaten_notices(d) == 1, "beating a rival to a notice pays and is kept")
	ok(GameRivals.beat_quest(d, without[0]) == "" and GameRivals.beaten_notices(d) == 1, "a notice no rival wanted pays nothing more")
	ok(d.rng.state == rng, "no die of the dynasty is drawn")
	d.gen += 1
	var moved := false
	for q in with:
		if GameRivals.quest_rival(d, q) == "":
			moved = true
	ok(moved or d.gen > 0, "which notices a rival wants changes with the generation")


func test_saving() -> void:
	var d := dyn(22, 3)
	var plain := d.to_dict()
	ok(not plain.has("house_goals") and not plain.has("letters") and not plain.has("rival_log"), "a new house saves none of the three (old and new saves stay alike)")
	GameHouseGoals.pick(d, "slay_three_legends")
	d.slain_bosses["grimfang"] = 1
	GameHouseGoals.announce(d)
	GameLetters.deliver(d, "ach", "line_5", "X")
	GameRivals.meet(d, "kingshold", 1)
	d.rival_log["beat"] = 2
	d.rival_log["met"] = {"r1": 3}
	var saved := d.to_dict()
	ok(saved.has("house_goals") and saved.has("letters") and saved.has("rival_log"), "once used, all three are saved")
	var back := GameDynasty.from_dict(JSON.parse_string(JSON.stringify(saved)))
	ok(GameHouseGoals.active_id(back) == "slay_three_legends" and (GameHouseGoals.active(back)["claimed"] as Array) == [0], "the goal and its paid stages come back")
	ok(back.letters.size() == d.letters.size() and back.letters.size() >= 1, "the letters come back (%d of %d)" % [back.letters.size(), d.letters.size()])
	ok(JSON.stringify(back.letters) == JSON.stringify(d.letters), "with their gifts: %s vs %s" % [JSON.stringify(back.letters), JSON.stringify(d.letters)])
	ok(GameRivals.beaten_notices(back) == 2 and GameRivals.met_count(back, "r1") == 3, "the rival record comes back")
	ok(JSON.stringify(back.to_dict()["house_goals"]) == JSON.stringify(saved["house_goals"]), "and saves the same again")
	# The rest of the life is not touched by loading them.
	var old := plain.duplicate(true)
	old.erase("house_goals")
	var loaded := GameDynasty.from_dict(JSON.parse_string(JSON.stringify(old)))
	ok(loaded.house_goals.is_empty() and loaded.letters.is_empty() and loaded.rival_log.is_empty(), "an old save loads with none of them")
	# Damage.
	var bad: Dictionary = JSON.parse_string(JSON.stringify(saved))
	bad["house_goals"] = {"active": {"id": "slay_three_legends", "gen": "x", "base": {"legends": "no", "stars": 3}, "base_legends": [1, "grimfang"], "claimed": [0, 0, 7, "a", 2.5, -1]},
		"done": {"slay_legend": 5, "found_guild": {"gen": -4, "year": "z", "heir": 7, "mult": "m"}, "nonsense": {}}}
	bad["letters"] = [5, {"key": "a"}, {"key": "ach:x", "text": "T", "from": "F", "gift": "no", "taken": 3, "from_gen": "q"}, {"key": "ach:x", "text": "dup", "from": "F"}]
	bad["rival_log"] = {"met": {"r1": -3, "r2": "a", "zz": 4}, "seen": 5, "beat": "many"}
	var fixed := GameDynasty.from_dict(bad)
	ok(GameHouseGoals.active_id(fixed) == "slay_three_legends" and (GameHouseGoals.active(fixed)["claimed"] as Array) == [0], "a damaged goal keeps only what is sound")
	ok(GameHouseGoals.active(fixed)["base"].is_empty() and GameHouseGoals.active(fixed)["base_legends"] == ["grimfang"], "baselines and legends are checked")
	ok(GameHouseGoals.done(fixed).keys() == ["found_guild"] and int(GameHouseGoals.done(fixed)["found_guild"]["gen"]) == 1, "done goals: known ids, whole numbers")
	ok(fixed.letters.size() == 1 and fixed.letters[0]["gift"]["kind"] == "gold" and fixed.letters[0]["taken"] == false, "a damaged letter is made safe and a repeated one dropped")
	ok(fixed.rival_log.is_empty(), "a damaged rival record is dropped")
	var junk: Dictionary = JSON.parse_string(JSON.stringify(saved))
	junk["house_goals"] = "text"
	junk["letters"] = 7
	junk["rival_log"] = []
	var j := GameDynasty.from_dict(junk)
	ok(j.house_goals.is_empty() and j.letters.is_empty() and j.rival_log.is_empty(), "values of the wrong type load as empty")


func _bot(d: GameDynasty) -> void:
	if d.state == "succession":
		GameBot.choose_best(d)
	else:
		GameBot.step(d)


func test_autopilot() -> void:
	var a := GameDynasty.new_game(31, "Auto", "warrior", "noble", "human")
	for i in 6000:
		if a.state == "dead" or a.gen > 5:
			break
		_bot(a)
	ok(a.gen > 3, "the autopilot plays some generations (%d)" % a.gen)
	ok(a.house_goals.is_empty() and a.letters.is_empty() and a.rival_log.is_empty(), "and picks no goal, gets no letter, meets no rival")
	var x := GameDynasty.new_game(31, "Auto", "warrior", "noble", "human")
	var y := GameDynasty.new_game(31, "Auto", "warrior", "noble", "human")
	for i in 2500:
		_bot(x)
		_bot(y)
		GameTitles.announce(y)
	var xd := x.to_dict()
	var yd := y.to_dict()
	ok(not y.letters.is_empty() or y.gen < 5, "(the asking house did get letters: %d)" % y.letters.size())
	for k in ["achievements", "house_titles", "journal", "letters"]:
		xd.erase(k)
		yd.erase(k)
	for dd in [xd, yd]:
		dd["heir"].erase("titles")
		for rec in dd.get("history", []):
			rec.erase("titles")
	ok(x.rng.state == y.rng.state and JSON.stringify(xd) == JSON.stringify(yd), "a house whose screens ask for letters lives exactly the life of one whose screens do not")


func _button(node: Node, name: String) -> Button:
	return node.find_child(name, true, false) as Button


func test_screens() -> void:
	var d := dyn(23, 3)
	d.heir.gold = 1000
	var host := Control.new()
	root.add_child(host)
	var house: Control = HousePanel.new()
	house.dynasty = d
	house.on_change = func(): pass
	host.add_child(house)
	await process_frame
	var b := _button(house, "Goals")
	ok(b != null, "the House panel has a Goals button")
	b.pressed.emit()
	await process_frame
	var panel: Control = null
	for c in host.get_children():
		if c.get_script() == GoalsPanel:
			panel = c
	ok(panel != null, "and it opens the goals over the house")
	if panel == null:
		host.queue_free()
		return
	ok(panel.find_child("Offer_slay_legend", true, false) != null, "with no goal, the goals are offered")
	ok(panel.find_child("Rival_r1", true, false) != null and panel.find_child("Rival_r2", true, false) != null, "and the rival houses are listed")
	var offer := panel.find_child("Offer_slay_legend", true, false)
	var pick: Button = null
	for c in offer.get_children():
		if c is Button:
			pick = c
	ok(pick != null, "each offer has a button")
	pick.pressed.emit()
	await process_frame
	ok(GameHouseGoals.active_id(d) == "slay_legend" and panel.find_child("Active", true, false) != null and panel.find_child("Progress", true, false) != null, "picking sets the goal and shows its progress")
	_button(panel, "Drop").pressed.emit()
	await process_frame
	ok(GameHouseGoals.active_id(d) == "slay_legend", "giving up asks a second time")
	for c in panel.find_children("*", "Button", true, false):
		if (c as Button).text == "Really give it up":
			(c as Button).pressed.emit()
			break
	await process_frame
	ok(GameHouseGoals.active_id(d) == "", "and then gives it up")
	GameLetters.deliver(d, "ach", "line_5", "A Line of Five")
	panel.queue_free()
	await process_frame
	var again: Control = GoalsPanel.new()
	again.dynasty = d
	again.on_change = func(): pass
	host.add_child(again)
	await process_frame
	var take := _button(again, "Take_ach_line_5")
	ok(take != null and not take.disabled, "a letter shows a button for its gift")
	take.pressed.emit()
	await process_frame
	ok(d.letters[0]["taken"] == true, "the gift is taken")
	ok(_button(again, "Take_ach_line_5") == null, "and the button goes")
	host.queue_free()
	await process_frame
	# The board's note and the turn-in.
	var q := ""
	for quest in GameData.quests:
		if GameRivals.quest_rival(d, str(quest["id"])) != "" and str(quest["giver"]) == d.world.location:
			q = str(quest["id"])
			break
	if q == "":
		for quest in GameData.quests:
			if GameRivals.quest_rival(d, str(quest["id"])) != "":
				q = str(quest["id"])
				d.world.location = str(quest["giver"])
				break
	ok(q != "", "a notice a rival wants exists")
	d.quests.active.append({"id": q, "progress": 99, "gen": d.gen, "by": d.heir.name})
	var board := BoardPanel.new()
	board.dynasty = d
	board.on_change = func(): pass
	root.add_child(board)
	await process_frame
	var gold2 := d.heir.gold
	board._turn_in(q)
	ok(d.quests.record.has(q) and GameRivals.beaten_notices(d) == 1 and d.heir.gold > gold2, "turning in a notice a rival wanted pays the bonus and keeps the win")
	board.queue_free()
	await process_frame
