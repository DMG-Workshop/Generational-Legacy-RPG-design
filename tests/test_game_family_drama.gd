## Family drama (GameFamilyDrama): feuds with the rival houses, matches agreed for grown children, and how brothers and sisters get on.
## It starts with the first marriage the player chooses in a house of family_gen 3, rolls on keyed dice, and nobody under the marrying
## age (or 18) is ever part of a match.
## Run: godot --headless --path . -s res://tests/test_game_family_drama.gd
extends SceneTree

const BloodlinePanel := preload("res://ui/play/bloodline_panel.gd")
const MatePanel := preload("res://ui/play/mate_panel.gd")
const Drama := preload("res://core/game/game_family_drama.gd")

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
	GameDynasty.save_path = "user://test_family_drama.json"
	ok(Drama.validate().is_empty(), "the data validates: %s" % str(Drama.validate()))
	test_gate()
	test_adults_only()
	test_match_wedding()
	test_match_broken()
	test_match_resented()
	test_match_succession()
	test_feud()
	test_feud_ends()
	test_feud_raids()
	test_siblings()
	test_sibling_succession()
	test_matters()
	test_ignored()
	test_uncommon()
	test_save()
	test_damaged()
	test_autopilot()
	test_checks()
	await test_panel()
	print("family drama tests: %d checks, %d failures" % [checks, fails])
	quit(1 if fails > 0 else 0)


func _tune(key: String, v: Variant) -> void:
	Drama.data()["settings"][key] = v


func _reset() -> void:
	Drama._cache = {}


## A house whose heir has chosen a mate and has at least `kids` children, `years` on (the children are that old).
func _family(kids: int = 2, years: int = 0, race: String = "human", from_seed: int = 1) -> GameDynasty:
	for s in range(from_seed, from_seed + 300):
		var d := GameDynasty.new_game(s, "Tess", "warrior", "faetouched", race)
		d.pending_event = {}
		d.heir.age = maxf(d.heir.age, d.heir.family_min_age())
		d.heir.gold = 5000
		d.found_family(0)
		Drama.begin(d)
		if d.state == "life" and d.heir.children.size() >= kids:
			_age(d, years)
			return d
	return null


## `n` years pass for the heir and the world, and nothing else does.
func _age(d: GameDynasty, n: int) -> void:
	d.world.year += float(n)
	d.heir.age += float(n)


func _said(d: GameDynasty) -> String:
	return "\n".join(d.journal.map(func(j): return str(j)))


func _offer(d: GameDynasty, c: GameHeir, kind: String) -> Dictionary:
	for o in Drama.offers(d, c):
		if o["kind"] == kind:
			return o
	return {}


func _reload(d: GameDynasty) -> GameDynasty:
	return GameDynasty.from_dict(JSON.parse_string(JSON.stringify(d.to_dict())))


func test_gate() -> void:
	for rules in [0, 1, 2]:
		var d := GameDynasty.new_game(4, "Tess", "warrior", "faetouched", "human")
		d.family_gen = rules
		d.heir.age = d.heir.family_min_age()
		d.found_family(0)
		var before := JSON.stringify(d.to_dict())
		Drama.begin(d)
		Drama.on_year(d, 40, [])
		ok(not Drama.on(d) and before == JSON.stringify(d.to_dict()), "a house of family_gen %d has none of it" % rules)
		ok(Drama.begin_feud(d, "r1", "insult") == "" and not Drama.in_feud(d, "r1") and Drama.after_raid(d, "r1", false).is_empty(), "and no feud (family_gen %d)" % rules)
	var n := GameDynasty.new_game(4, "Tess", "warrior", "faetouched", "human")
	ok(n.family_gen >= Drama.RULES_GEN and not Drama.on(n) and not n.to_dict().has("bloodline"), "a new house has the rules, and nothing of them until a marriage is chosen")


## Nobody below the marrying age is offered, promised or wed: every race, every year of a childhood, and saves that lie about a birth.
func test_adults_only() -> void:
	for race in GameData.races:
		var d := _family(2, 0, str(race))
		if d == null:
			continue
		for c in d.heir.children:
			ok(Drama.marry_age(c) >= 18 and float(Drama.marry_age(c)) >= c.family_min_age(), "%s: the marrying age is the game's own and never under 18 (%d)" % [race, Drama.marry_age(c)])
		var kid: GameHeir = d.heir.children[0]
		var need := Drama.marry_age(kid)
		var born := d.world.year
		var young := true
		var opened := -1.0
		for y in need + 4:
			var lived := d.world.year - born
			var open: bool = Drama.match_error(d, kid) == "" or not Drama.offers(d, kid).is_empty()
			if lived < float(need):
				young = young and not open and not Drama.agree(d, kid, "rival", "r1")["ok"] and not Drama.agree(d, kid, "faction", str(GameFactions.ids()[0]))["ok"]
			elif open and opened < 0.0:
				opened = lived
			_age(d, 1)
		ok(young, "%s: no match is offered or agreed in any year below %d" % [race, need])
		ok(opened >= float(need), "%s: and one may be from then on (%s)" % [race, str(opened)])
	# the birth is rounded so that no part of a year ever counts as a whole one
	var part := _family(2)
	var pk: GameHeir = part.heir.children[0]
	part.bloodline.erase("drama")
	part.world.year = floorf(part.world.year) + 0.9
	Drama.begin(part)
	var from := part.world.year
	while Drama.match_error(part, pk) != "" and part.world.year < from + 60.0:
		_age(part, 0)
		part.world.year += 0.25
		part.heir.age += 0.25
	ok(part.world.year - from >= float(Drama.marry_age(pk)), "a part of a year is never counted as one (%s years)" % str(part.world.year - from))
	# a save that lies about, or has lost, a birth
	var d2 := _family(2)
	var c2: GameHeir = d2.heir.children[0]
	for junk in [null, "old", {}, [1], 1e300, -1e300, -500000]:
		var raw: Dictionary = JSON.parse_string(JSON.stringify(d2.to_dict()))
		raw["bloodline"]["drama"]["kids"][0]["born"] = junk
		var back := GameDynasty.from_dict(raw)
		ok(Drama.match_error(back, back.heir.children[0]) != "" and Drama.offers(back, back.heir.children[0]).is_empty(), "a birth of %s makes nobody old enough" % str(junk))
	# a foundling's age is not known, so they are counted from the day they came
	d2.heir.gold = 5000
	_age(d2, 30)
	ok(GameKin.foster(d2)["ok"], "a foundling comes")
	var f: GameHeir = d2.heir.children.back()
	ok(Drama.age_of(d2, f) == 0 and Drama.match_error(d2, f) != "" and not Drama.is_grown(d2, f), "and is taken for a babe")
	ok(Drama.match_error(d2, c2) == "", "while a grown child of the house may be matched: %s" % Drama.match_error(d2, c2))


func test_match_wedding() -> void:
	_tune("flee_chance", 0.0)
	_tune("matter_yearly", 0.0)
	var met := {}
	for s in range(1, 400, 7):
		var d := _family(2, 30, "human", s)
		var c: GameHeir = d.heir.children[0]
		var gold := d.heir.gold
		var rng_was := d.rng.state
		var offers := Drama.offers(d, c)
		ok(offers.size() == GameRivals.ids().size() + 1 and offers == Drama.offers(d, c), "every rival house and one faction's family offer, and offer the same again")
		var o: Dictionary = offers[s % offers.size()]
		if met.has([o["terms"], o["heart"]]):
			continue
		met[[o["terms"], o["heart"]]] = true
		var tag := "%s, %s" % [o["terms"], o["heart"]]
		var res := Drama.agree(d, c, str(o["kind"]), str(o["house"]))
		ok(res["ok"] and str(res["message"]) in _said(d), "%s: agreed, and in the Chronicle" % tag)
		ok(not Drama.agree(d, c, str(o["kind"]), str(o["house"]))["ok"] and Drama.offers(d, c).is_empty(), "%s: only once" % tag)
		ok(Drama.match_error(d, d.heir.children[1]) != "" or d.heir.children.size() > 2, "%s: the last child at home is kept for the house" % tag)
		var msgs: Array = []
		var y := int(floor(d.world.year))
		Drama.on_year(d, y, msgs)
		ok(msgs.is_empty() and Drama.matches(d).size() == 1, "%s: not wed the same year" % tag)
		var feel := GameRivals.relation(d, str(o["house"])) if o["kind"] == "rival" else GameFactions.standing(d, str(o["house"]))
		Drama.on_year(d, y + 1, msgs)
		ok(Drama.matches(d).is_empty() and c not in Drama.at_home(d) and c in d.heir.children, "%s: wed a year on, and lives there" % tag)
		ok(d.heir.gold == gold + int(o["gold"]) and (int(o["gold"]) > 0) == (o["terms"] == "dowry"), "%s: the dowry is paid, and only a dowry" % tag)
		var now := GameRivals.relation(d, str(o["house"])) if o["kind"] == "rival" else GameFactions.standing(d, str(o["house"]))
		ok(now > feel, "%s: the house thinks better of the family (%d to %d)" % [tag, feel, now])
		ok(d.rng.state == rng_was, "%s: the dynasty's dice did not move" % tag)
		var kin: bool = (d.bloodline.get("kin", []) as Array).any(func(k): return k["name"] == c.full_name())
		var sore: bool = d.rivals.any(func(k): return k["name"] == c.full_name())
		ok(kin == (o["heart"] == "glad") and sore == (o["heart"] == "resent"), "%s: a glad child helps, one wed against their will holds a grudge" % tag)
		d._die("old age")
		ok(c not in d.candidates and not d.candidates.is_empty(), "%s: and has given up their claim" % tag)
	ok(met.size() >= 5, "matches of many kinds were made: %s" % str(met.keys()))
	_reset()


func test_match_broken() -> void:
	var d := _family(3, 30)
	var c: GameHeir = d.heir.children[0]
	Drama.agree(d, c, "rival", "r1")
	var gold := d.heir.gold
	var cost := Drama.break_cost(d)
	ok(Drama.break_match(d, c)["ok"] and d.heir.gold == gold - cost and cost > 0, "a promise broken costs gold (%d)" % cost)
	ok(Drama.in_feud(d, "r1") and not Drama.in_feud(d, "r2") and Drama.feud(d, "r1")["cause"] == "promise", "and begins a feud with a rival house")
	ok(Drama.match_error(d, c) == "", "the child is free again")
	ok(not Drama.break_match(d, c)["ok"], "and it cannot be broken twice")
	var o := _offer(d, c, "faction")
	var stands := GameFactions.standing(d, str(o["house"]))
	Drama.agree(d, c, "faction", str(o["house"]))
	d.heir.gold = 3
	ok(Drama.break_match(d, c)["ok"] and d.heir.gold == 0, "a poor heir pays what they have")
	ok(GameFactions.standing(d, str(o["house"])) < stands and GameMatches.lines(d).any(func(l): return "broken" in str(l)), "a faction thinks the less of the house, and the panel says why")
	var back := _reload(d)
	ok(GameFactions.standing(back, str(o["house"])) == GameFactions.standing(d, str(o["house"])), "after a load too")
	d.gen += 5
	ok(GameMatches.faction_points(d, str(o["house"])) == 0.0, "until it is forgotten")


func test_match_resented() -> void:
	_tune("matter_yearly", 0.0)
	_tune("heart_resent", 0.75)
	_tune("heart_glad", 0.0)
	_tune("flee_chance", 1.0)
	var fled := false
	for s in range(1, 200, 9):
		var d := _family(2, 30, "human", s)
		var c: GameHeir = d.heir.children[0]
		var o := _offer(d, c, "rival")
		if o["heart"] != "resent":
			continue
		ok(c.name in Drama.offer_line(c, o) and "does not want" in Drama.offer_line(c, o), "the offer says the child is against it")
		Drama.agree(d, c, "rival", str(o["house"]))
		var other := GameDynasty.from_dict(JSON.parse_string(JSON.stringify(d.to_dict())))
		var msgs: Array = []
		Drama.on_year(d, int(d.world.year) + 1, msgs)
		ok(c not in Drama.at_home(d) and Drama.in_feud(d, str(o["house"])), "one wed against their will may be gone that morning, and the house is wronged: %s" % str(msgs))
		var oc: GameHeir = other.heir.children[0]
		var gold := other.heir.gold
		ok(Drama.hear(other, oc)["ok"] and other.heir.gold < gold and Drama.matches(other)[0]["heart"] == "content", "heard out, they come to terms with it")
		ok(not Drama.hear(other, oc)["ok"], "once is enough")
		Drama.on_year(other, int(other.world.year) + 1, [])
		ok(not Drama.in_feud(other, str(o["house"])) and oc not in Drama.at_home(other), "and the wedding is held")
		fled = true
		break
	ok(fled, "a child was against a match")
	_reset()


func test_match_succession() -> void:
	_tune("flee_chance", 0.0)
	for lead in [0, 1]:
		var d := _family(2, 30)
		while d.heir.children.size() > 2:
			d.heir.children.pop_back()
		var c: GameHeir = d.heir.children[0]
		var o := _offer(d, c, "rival")
		Drama.agree(d, c, "rival", str(o["house"]))
		d._die("old age")
		GameGrudges.note_passed_over(d, lead)
		GameKin.note_siblings(d, lead)
		var said := d.journal.size()
		var msgs := d.choose_heir(lead)
		if lead == 0:
			ok(str(msgs).contains("let go") and not Drama.in_feud(d, str(o["house"])), "a promise made for the one who must lead is let go, with no feud")
		else:
			ok(str(msgs).contains("weds into"), "one made for another is kept by the new heir: %s" % str(msgs))
			ok(d.rivals.any(func(r): return r["name"] == c.full_name()) == (o["heart"] == "resent"), "and the one wed holds only the grudge the match gave them")
			var line: String = msgs.filter(func(m): return "weds into" in str(m))[0]
			ok(d.journal.slice(said).count(line) == 1, "told once in the Chronicle")
		ok(not (d.bloodline["drama"] as Dictionary).has("matches") and not (d.bloodline["drama"] as Dictionary).has("kids"), "and what was the old heir's is put away")
	_reset()


func test_feud() -> void:
	var d := _family(2, 10)
	d.bloodline["ties"] = [{"kind": "rival", "id": "r1", "gen": 1}]
	var bond := Drama.bond(d, d.heir.children[0], d.heir.children[1])
	var plain := GameRaids.rival_chance(d, "r2")
	var line := Drama.begin_feud(d, "r1", "killing")
	var f := Drama.feud(d, "r1")
	ok(str(f["name"]) in line and Drama.in_feud(d, "r1"), "a feud has a name: %s" % line)
	ok(not GameMatches.is_kin_house(d, "r1") and GameRivals.relation(d, "r1") <= int(Drama.setting("feud_top")), "it undoes a marriage's bond and sours the house (%d)" % GameRivals.relation(d, "r1"))
	ok(plain == 0.0 and GameRaids.rival_chance(d, "r1") > 0.0, "a house in a feud may raid by the raids' own rule (%s)" % str(GameRaids.rival_chance(d, "r1")))
	GameRivals.on_years(d, 200.0, 300.0)
	ok(GameRaids.rival_chance(d, "r1") > 0.0, "and the years alone do not ease it")
	ok(GameRivals.gift_error(d, "r1").contains("no gifts") and not GameRivals.give_gift(d, "r1")["ok"], "a gift will not do")
	ok(str(f["name"]) in GameRivals.reason(d, "r1"), "the quarrel is named where the house is shown")
	ok(Drama.bond(d, d.heir.children[0], d.heir.children[1]) > bond or bond >= 100, "a common enemy draws the children together")
	ok(is_equal_approx(Drama.notice_mult(d, "r1"), Drama.setting("feud_notice_mult")) and Drama.notice_mult(d, "r2") == 1.0, "beating them to a notice pays more")
	ok(not Drama.begin_feud(d, "r1", "insult").is_empty() and Drama.feuds(d).size() == 1 and Drama.feud(d, "r1")["cause"] == "killing", "a new wrong is the same feud")
	d._die("old age")
	var by := str(Drama.feud(d, "r1")["by"])
	var msgs := d.choose_heir(0)
	ok(Drama.in_feud(d, "r1") and str(msgs).contains("did not begin it") and by == "Tess" and by in Drama.feud_line(d, Drama.feud(d, "r1")), "it outlives who began it and passes to the heir")


func test_feud_ends() -> void:
	# paid
	var d := _family(2, 10)
	Drama.begin_feud(d, "r1", "insult")
	d.heir.gold = 1
	ok(not Drama.pay_feud(d, "r1")["ok"], "a feud is not paid off with nothing")
	d.heir.gold = 5000
	d.rival_log["threat"] = {"rival": "r1", "year": int(d.world.year)}
	ok(Drama.pay_feud(d, "r1")["ok"] and d.heir.gold < 5000 and not Drama.in_feud(d, "r1"), "paid, it ends")
	ok(GameRivals.relation(d, "r1") == int(Drama.setting("feud_ended_feel")) and GameRaids.rival_chance(d, "r1") == 0.0, "and the feeling is mended (%d)" % GameRivals.relation(d, "r1"))
	# marriage: the heir's own, and a child's
	Drama.begin_feud(d, "r2", "insult")
	ok(Drama.on_tie(d, "r2") != "" and not Drama.in_feud(d, "r2"), "a marriage into the house ends it")
	_tune("flee_chance", 0.0)
	_tune("matter_yearly", 0.0)
	var m := _family(2, 30)
	Drama.begin_feud(m, "r1", "raid")
	var o := _offer(m, m.heir.children[0], "rival")
	ok(o["terms"] == "peace" and o["gold"] == 0, "a house in a feud offers peace, not gold")
	Drama.agree(m, m.heir.children[0], "rival", "r1")
	Drama.on_year(m, int(m.world.year) + 1, [])
	ok(not Drama.in_feud(m, "r1") and GameMatches.is_kin_house(m, "r1") and GameRivals.relation(m, "r1") > 0, "and a child's wedding makes it")
	_reset()
	# time
	var t := _family(1, 10)
	Drama.begin_feud(t, "r1", "insult")
	var told := ""
	for i in int(Drama.setting("feud_fade_gens")):
		ok(Drama.in_feud(t, "r1"), "it goes on after %d generations" % i)
		t.heir.children = []
		t._die("old age")
		told = str(t.choose_heir(0))
	ok(not Drama.in_feud(t, "r1") and told.contains("Nobody living"), "and is forgotten when no new wrong keeps it")
	ok(GameRivals.relation(t, "r1") >= 0 or not GameRivals.is_ahead(t, "r1"), "with no ill will left")


func test_feud_raids() -> void:
	# beaten off, and beaten in the lane
	var d := _family(2, 10)
	Drama.begin_feud(d, "r1", "insult")
	ok(str(Drama.after_raid(d, "r1", true)).contains("counted against them") and Drama.in_feud(d, "r1"), "a raid beaten off is counted")
	Drama.ride_out(d, "r1")
	var msgs: Array = []
	Drama.after_fight(d, "fled", msgs)
	Drama.after_fight(d, "victory", msgs)
	ok(msgs.is_empty(), "a fight run from is no victory, and a fight with anyone else is not theirs")
	Drama.ride_out(d, "r1")
	Drama.after_fight(d, "victory", msgs)
	ok(not Drama.in_feud(d, "r1") and str(msgs).contains("ask for peace"), "beaten often enough, they ask for peace")
	# the raid's own event: riding out is remembered through the fight and the save
	GameEvents.begin(d, "raid_rivals", "raid")
	d.pending_event["rival"] = "r2"
	d.pending_event["rival_house"] = GameRivals.house_name(d, "r2")
	GameEvents.resolve(d, 1)
	ok(d.battle != null and d.bloodline["drama"]["riders"] == "r2" and _reload(d).bloodline["drama"]["riders"] == "r2", "riding out is remembered while the fight lasts")
	_tune("feud_kill_chance", 1.0)
	for e in d.battle.enemies:
		e["hp"] = 0
	d.battle.result = "victory"
	var told := d.finish_battle()
	ok(Drama.in_feud(d, "r2") and Drama.feud(d, "r2")["cause"] == "killing" and str(told).contains("A feud begins"), "blood spilled may begin a feud: %s" % str(told))
	# a raid that gets in
	var r := _family(2, 10)
	var asked := str(Drama.after_raid(r, "r1", false))
	ok(Drama.matter(r).get("id", "") == "raided" and asked.contains("After the raid"), "a raid that got in is put to the heir: %s" % asked)
	ok(Drama.answer(r, "swear")["ok"] and Drama.feud(r, "r1")["cause"] == "raid", "who may swear a feud")
	r.gen += 2
	Drama.after_raid(r, "r1", false)
	ok(int(Drama.feud(r, "r1")["last"]) == r.gen and Drama.matter(r).is_empty(), "in a feud it is a new wrong")
	_reset()


func test_siblings() -> void:
	var words := {}
	var d: GameDynasty = null
	for s in range(1, 200, 5):
		d = _family(3, 0, "human", s)
		var kids := d.heir.children
		ok(Drama.bond(d, kids[0], kids[1]) == Drama.bond(d, kids[1], kids[0]), "a bond is the same from both sides")
		for p in Drama.pairs(d):
			words[Drama.bond_word(d, p[0], p[1])] = true
	ok(words.size() >= 3, "some are close and some jealous from the start: %s" % str(words.keys()))
	ok(Drama.pairs(d).size() == d.heir.children.size() * (d.heir.children.size() - 1) / 2, "every pair is counted once")
	var a: GameHeir = d.heir.children[0]
	var b: GameHeir = d.heir.children[1]
	d.bloodline["drama"]["bonds"] = [{"a": a.id, "b": b.id, "n": -200}]
	var c: GameHeir = d.heir.children[2]
	var with_c := Drama.bond(d, a, c)
	ok(Drama.name_heir(d, a)["ok"] and Drama.favoured(d) == a, "a child can be named heir")
	ok((Drama.bond(d, a, c) > with_c) == (with_c >= 0) and Drama.bond(d, a, c) != with_c, "those close are glad and those who are not grow jealous")
	ok(not Drama.name_heir(d, b)["ok"], "one naming a year")
	_age(d, 1)
	ok(not Drama.name_heir(d, a)["ok"] and Drama.name_heir(d, b)["ok"] and Drama.favoured(d) == b, "another may be named later")
	var before := Drama.bond(d, a, c)
	var gold := d.heir.gold
	ok(Drama.sit_down(d)["ok"] and Drama.bond(d, a, c) == mini(100, before + int(Drama.setting("sit_bond"))) and d.heir.gold < gold, "the family sits down, and is easier together")
	ok(not Drama.sit_down(d)["ok"], "not again at once")
	_age(d, int(Drama.setting("sit_rest_years")))
	ok(Drama.sit_error(d) == "", "but some years on")


func test_sibling_succession() -> void:
	GameBloodline.data()["settings"]["helper_chance"] = 0.0
	GameBloodline.data()["settings"]["wanderer_chance"] = 0.0
	GameBloodline.data()["settings"]["twin_chance"] = 0.0
	for case in ["close", "bitter", "named", "even"]:
		var d := _family(2, 5)
		while d.heir.children.size() > 2:
			d.heir.children.pop_back()
		var a: GameHeir = d.heir.children[0]
		var b: GameHeir = d.heir.children[1]
		var want: int = {"close": 60, "bitter": -80, "named": 60, "even": 0}[case]
		d.bloodline["drama"]["bonds"] = [{"a": a.id, "b": b.id, "n": want - Drama.bond(d, a, b)}]
		if case == "named":
			Drama.name_heir(d, b)
		d._die("old age")
		if case == "named":
			ok(GameKin.candidate_note(d, 1).contains("named heir") and not GameKin.candidate_note(d, 0).contains("named heir"), "the succession screen says who was named")
		GameGrudges.note_passed_over(d, 0)
		var lines := str(GameKin.note_siblings(d, 0))
		d.choose_heir(0)
		var helps: bool = (d.bloodline.get("kin", []) as Array).any(func(k): return k["name"] == b.full_name() and k["role"] == "helper")
		var grudge := 0.0
		for r in d.rivals:
			if r["name"] == b.full_name():
				grudge = float(r["grudge"])
		match case:
			"close":
				ok(helps and grudge == 0.0, "one close to the heir stands by them: %s" % lines)
			"even":
				ok(not helps and grudge > 0.0 and grudge < GameHall.setting("grudge_max"), "one who is neither is as before")
			_:
				ok(not helps and is_equal_approx(grudge, GameHall.setting("grudge_max")), "%s: one jealous, or named and passed over, will not accept it: %s" % [case, lines])
	GameBloodline._cache = {}


## Every choice of every matter works, says something, and costs what it says.
func test_matters() -> void:
	for def in Drama.data()["matters"]:
		for c in def["choices"]:
			var d := _family(3, 30)
			var a: GameHeir = d.heir.children[0]
			var b: GameHeir = d.heir.children[1]
			var m := {"id": def["id"]}
			if def["who"] == "rival":
				m["rival"] = "r1"
			else:
				m["a"] = a.id
				m["b"] = b.id
			Drama._bring(d, m, int(d.world.year))
			var now := Drama.matter(d)
			var tag := "%s/%s" % [def["id"], c["id"]]
			ok(not str(now["title"]).contains("{") and not str(now["text"]).contains("{") and now["choices"].all(func(x): return not str(x["label"]).contains("{")), "%s: the words are filled" % tag)
			var fx: Dictionary = c["effects"]
			var gold := d.heir.gold
			var bond := Drama.bond(d, a, b)
			if fx.has("gold"):
				d.heir.gold = 0
				ok(not Drama.answer(d, str(c["id"]))["ok"] and not Drama.matter(d).is_empty(), "%s: not without the gold" % tag)
				d.heir.gold = gold
			var res := Drama.answer(d, str(c["id"]))
			ok(res["ok"] and Drama.matter(d).is_empty() and not str(res["message"]).contains("{") and d.journal.size() > 0, "%s: answered: %s" % [tag, res["message"]])
			ok(gold - d.heir.gold == Drama._gold(d, float(fx.get("gold", 0))), "%s: costs what it says" % tag)
			if fx.has("bond") and not fx.has("favour"):
				ok(signi(Drama.bond(d, a, b) - bond) == signi(int(fx["bond"])), "%s: moves the bond" % tag)
			if fx.has("favour"):
				ok(Drama.favoured(d) == a, "%s: names the heir" % tag)
			if fx.has("leave"):
				ok(b not in Drama.at_home(d) and Drama.at_home(d).size() >= 1, "%s: they go" % tag)
				d._die("old age")
				ok(b not in d.candidates, "%s: and give up their claim" % tag)
			if fx.has("feud"):
				ok(Drama.in_feud(d, "r1"), "%s: a feud" % tag)
	# who a matter can be about
	var y := _family(3, 10)
	for p in Drama.pairs(y):
		Drama._shift_bond(y, p[0], p[1], -200)
	ok(Drama._possible(y).all(func(x): return x["m"].has("rival")), "children do not quarrel over an inheritance")
	_age(y, 20)
	var ids := Drama._possible(y).map(func(x): return x["m"]["id"])
	ok("quarrel" in ids and "leaves" in ids and "close" not in ids and "raided" not in ids, "grown and bitter, they do: %s" % str(ids))
	Drama.name_heir(y, y.heir.children[1])
	ok(Drama._possible(y).all(func(x): return x["m"]["id"] != "leaves" or x["m"]["b"] != y.heir.children[1].id), "the one named heir is not the one to go")
	Drama.begin_feud(y, "r1", "insult")
	ok(Drama._possible(y).all(func(x): return x["m"].get("rival", "") != "r1"), "a house in a feud has already said it all")


func test_ignored() -> void:
	_tune("matter_yearly", 1.0)
	var d := _family(3, 30)
	for p in Drama.pairs(d):
		Drama._shift_bond(d, p[0], p[1], -200)
	var msgs: Array = []
	var y := int(d.world.year)
	Drama.on_year(d, y, msgs)
	var m := Drama.matter(d)
	ok(not m.is_empty() and str(msgs).contains("waits on your word") and GameCouncil.holds(d, "family_matter"), "a matter comes, and the council speaks of it: %s" % str(msgs))
	for i in int(Drama.setting("matter_wait_years")):
		Drama.on_year(d, y + 1 + i, msgs)
		ok(not Drama.matter(d).is_empty(), "it waits %d years" % (i + 1))
	var n := msgs.size()
	Drama.on_year(d, y + 1 + int(Drama.setting("matter_wait_years")), msgs)
	ok(Drama.matter(d).is_empty() and msgs.size() == n + 1, "then time answers it: %s" % str(msgs.back()))
	Drama.on_year(d, y + 2 + int(Drama.setting("matter_wait_years")), msgs)
	ok(Drama.matter(d).is_empty(), "and there is peace for a while")
	_reset()


## How often a player who marries and lives on is asked anything: a few times a life at most.
func test_uncommon() -> void:
	var lives := 0
	var asked := 0
	var most := 0
	for s in range(1, 121):
		var d := GameDynasty.new_game(s, "Tess", "warrior", "faetouched", "human")
		d.pending_event = {}
		d.heir.age = d.heir.family_min_age()
		d.found_family(0)
		Drama.begin(d)
		GameRivals.shift(d, "r1", -30)   # (a house that has been beaten to a few notices)
		var here := 0
		for y in 45:
			if d.state != "life":
				break
			_age(d, 1)
			var had := not Drama.matter(d).is_empty()
			Drama.on_year(d, int(d.world.year), [])
			if not had and not Drama.matter(d).is_empty():
				here += 1
				Drama.answer(d, str(Drama.matter(d)["choices"].back()["id"]))
		lives += 1
		asked += here
		most = maxi(most, here)
	var mean := float(asked) / float(lives)
	print("matters in a life of 45 years after the wedding: %.2f on average, %d at most" % [mean, most])
	ok(mean > 0.5 and mean < 4.0 and most <= 7, "matters are uncommon (%.2f a life, %d at most)" % [mean, most])


func test_save() -> void:
	var d := _family(3, 30)
	Drama.agree(d, d.heir.children[0], "rival", "r2")
	Drama.name_heir(d, d.heir.children[1])
	Drama.sit_down(d)
	Drama.begin_feud(d, "r1", "insult")
	Drama._bring(d, {"id": "quarrel", "a": d.heir.children[1].id, "b": d.heir.children[2].id}, int(d.world.year))
	Drama._leave(d, d.heir.children[2], "left")
	Drama.ride_out(d, "r2")
	var back := _reload(d)
	ok(JSON.stringify(back.to_dict()["bloodline"], "", true) == JSON.stringify(d.to_dict()["bloodline"], "", true), "it all comes back: %s" % JSON.stringify(back.bloodline))
	for k in ["kids", "bonds", "gone", "matches", "favour", "matter", "rest", "sat", "feuds", "riders"]:
		ok(back.bloodline["drama"].has(k), "%s is kept" % k)
	ok(JSON.stringify(_reload(back).to_dict()) == JSON.stringify(back.to_dict()), "and again just the same")


## One value at a time of a full drama swapped for a wrong one: it loads, plays the years and a succession, and draws its panel words.
func test_damaged() -> void:
	var d := _family(3, 30)
	Drama.agree(d, d.heir.children[0], "rival", "r2")
	Drama.name_heir(d, d.heir.children[1])
	Drama.sit_down(d)
	Drama.begin_feud(d, "r1", "insult")
	Drama._bring(d, {"id": "quarrel", "a": d.heir.children[1].id, "b": d.heir.children[2].id}, int(d.world.year))
	Drama._add(d, "gone", {"id": 99, "why": "left", "house": ""})
	var text := JSON.stringify(d.to_dict())
	var n := 0
	for junk in [null, 1e300, -1, "banana", [], {}, [1e300], {"x": null}]:
		for path in _paths(JSON.parse_string(text)["bloodline"]["drama"], []):
			var raw: Dictionary = JSON.parse_string(text)
			var at: Variant = raw["bloodline"]["drama"]
			for i in path.size() - 1:
				at = at[path[i]]
			at[path.back()] = junk
			var b := GameDynasty.from_dict(raw)
			for i in 3:
				b.pass_time(1.0)
			Drama.matter(b)
			if b.state == "life":
				Drama.child_lines(b)
				Drama.feuds(b).map(func(f): return Drama.feud_line(b, f))
				for c in b.heir.children:
					Drama.offers(b, c)
				b._die("old age")
			b.choose_heir(0)
			n += 1
			ok(b.state == "life" and Drama.on(b), "%s at %s loads and plays on" % [str(junk), str(path)])
	ok(n > 100, "%d damaged saves" % n)
	var whole: Dictionary = JSON.parse_string(text)
	whole["bloodline"]["drama"] = "broken"
	ok(not Drama.on(GameDynasty.from_dict(whole)), "a drama that is none loads as none")


func _paths(v: Variant, at: Array) -> Array:
	var out: Array = []
	if v is Dictionary:
		for k in v:
			out.append(at + [k])
			out.append_array(_paths(v[k], at + [k]))
	elif v is Array:
		for i in v.size():
			out.append(at + [i])
			out.append_array(_paths(v[i], at + [i]))
	return out


## The autopilot lives the same lives under these rules as under the ones before, and has none of it.
func test_autopilot() -> void:
	for s in [2, 5, 9]:
		var runs: Array = []
		for rules in [2, GameKin.FAMILY_GEN]:
			var d := GameDynasty.new_game(s, "Bot", "warrior", "faetouched", "human")
			d.family_gen = rules
			for i in 4:
				GameBot.live_life(d)
				if d.state != "succession":
					break
				GameBot.choose_best(d)
			ok(not Drama.on(d), "the autopilot has none of it (seed %d)" % s)
			d.family_gen = 0
			runs.append(JSON.stringify(d.to_save(), "", true))
		ok(runs[0] == runs[1], "and lives as it did (seed %d)" % s)


func test_checks() -> void:
	for bad in [["feud_top", -10], ["matter_yearly", 2], ["heart_glad", 0.9], ["feud_wins", 0], ["dowry_gold", [5, 1]], ["bond_close", "x"]]:
		_tune(bad[0], bad[1])
		ok(not Drama.validate().is_empty(), "the check finds %s" % str(bad))
		_reset()
	Drama.data()["matters"][0]["ignored"] = "share"
	ok(not Drama.validate().is_empty(), "time never spends the heir's gold")
	_reset()
	Drama.data()["matters"][0]["choices"][0]["effects"]["leave"] = "wander"
	ok(not Drama.validate().is_empty(), "nobody is sent from home but by a matter that checks they are grown")
	_reset()


func test_panel() -> void:
	var host := Control.new()
	root.add_child(host)
	var plain: Control = BloodlinePanel.new()
	plain.dynasty = GameDynasty.new_game(3, "Tess", "warrior", "faetouched", "human")
	host.add_child(plain)
	await process_frame
	ok(plain.find_child("SitDown", true, false) == null and not _words(plain).contains(Drama.text("feud_heading")), "before a marriage the panel is as it was")
	plain.queue_free()
	var w := GameDynasty.new_game(15, "Tess", "warrior", "faetouched", "human")
	w.pending_event = {}
	w.heir.age = w.heir.family_min_age()
	var mp: Control = MatePanel.new()
	mp.dynasty = w
	host.add_child(mp)
	await process_frame
	mp._pick(0)
	ok(Drama.on(w) and Drama.at_home(w).all(func(c): return Drama.age_of(w, c) >= 0), "a mate chosen on the mate list begins it")
	var d := _family(3, 30)
	Drama.begin_feud(d, "r1", "insult")
	Drama._bring(d, {"id": "insult", "rival": "r2"}, int(d.world.year))
	var p: Control = BloodlinePanel.new()
	p.dynasty = d
	host.add_child(p)
	await process_frame
	await _press(p, "Matter_courtesy")
	ok(Drama.matter(d).is_empty(), "a matter is answered from the panel")
	await _press(p, "PayFeud_r1")
	ok(not Drama.in_feud(d, "r1"), "a feud is paid from it")
	await _press(p, "SitDown")
	ok((p.find_child("SitDown", true, false) as Button).disabled, "the family sits down, and the button says when again")
	var c: GameHeir = d.heir.children[0]
	await _press(p, "Seek_%d" % c.id)
	await _press(p, "Offer_r1")
	ok(Drama.matches(d).size() == 1 and p.find_child("Break_%d" % c.id, true, false) != null, "a match is sought and agreed")
	d.heir.gold = 5000
	await _press(p, "Break_%d" % c.id)
	ok(Drama.matches(d).is_empty() and Drama.in_feud(d, "r1"), "and broken")
	var all_ok := true
	for b in p.find_child("BloodlineScroll", true, false).find_children("*", "Button", true, false):
		all_ok = all_ok and (b as Button).focus_mode == Control.FOCUS_ALL and (b as Button).size.y >= 44.0
	ok(all_ok, "every button can be reached by keys and pad, and is big enough for a finger")
	for x in host.get_children():
		x.queue_free()
	host.queue_free()
	await process_frame


func _words(n: Node) -> String:
	return "\n".join(n.find_children("*", "Label", true, false).map(func(l): return (l as Label).text))


func _press(p: Control, name: String) -> void:
	var b: Button = p.find_child(name, true, false)
	ok(b != null and not b.disabled, "%s can be pressed" % name)
	if b != null and not b.disabled:
		b.pressed.emit()
	await process_frame
