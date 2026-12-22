## The bloodline (roadmap items 70-79): marriage ties, siblings, hidden heirs, fostering, twins, regency, motto and crest,
## portraits, traditions, debts and oaths. Each starts from a choice a screen makes, rolls on keyed dice, saves only when set and
## loads clean from old or damaged saves; the autopilot never meets any of it.
## Run: godot --headless --path . -s res://tests/test_game_bloodline.gd
extends SceneTree

const BloodlinePanel := preload("res://ui/play/bloodline_panel.gd")
const MatePanel := preload("res://ui/play/mate_panel.gd")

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
	GameDynasty.save_path = "user://test_bloodline.json"
	ok(GameBloodline.validate().is_empty(), "the data validates: %s" % str(GameBloodline.validate()))
	test_matches()
	test_siblings()
	test_hidden()
	test_fostering()
	test_twins()
	test_twin_blood()
	test_grief()
	test_dead_gear()
	test_regency()
	test_motto_and_crest()
	test_portraits()
	test_traditions()
	test_debts()
	test_oaths()
	test_save()
	test_autopilot_untouched()
	await test_panels()
	print("bloodline tests: %d checks, %d failures" % [checks, fails])
	quit(1 if fails > 0 else 0)


func _setting(key: String, v: Variant) -> void:
	GameBloodline.data()["settings"][key] = v


func _reset() -> void:
	GameBloodline._cache = {}


## A house whose heir has married (mate 0) and has at least `kids` children.
func _family(kids: int = 1, gold: int = 1000) -> GameDynasty:
	for s in range(1, 200):
		var d := GameDynasty.new_game(s, "Tess", "warrior", "faetouched", "human")
		d.pending_event = {}
		d.heir.age = maxf(d.heir.age, d.heir.family_min_age())
		d.heir.gold = gold
		d.found_family(0)
		if d.heir.children.size() >= kids:
			return d
	return null


## The heir of `d` dies of old age; the house is at succession.
func _succession(d: GameDynasty) -> GameDynasty:
	d._die("old age")
	return d


func test_matches() -> void:
	_setting("match_house_chance", 1.0)
	_setting("match_rival_share", 0.0)
	_setting("match_debt_chance", 0.0)
	var d := GameDynasty.new_game(5, "Tess", "warrior", "faetouched", "human")
	d.pending_event = {}
	d.heir.age = d.heir.family_min_age()
	var before := JSON.stringify(d.to_dict())
	var h := GameMatches.house_of(d, 0)
	ok(h == GameMatches.house_of(d, 0) and str(h["kind"]) == "faction", "a candidate's house is a pure function: %s" % str(h))
	ok(JSON.stringify(d.to_dict()) == before, "asking changes nothing")
	ok(GameMatches.house_line(d, 0).contains(str(h["name"])), "the mate list names the house")
	var fac := str(h["id"])
	var was := GameFactions.standing(d, fac)
	d.found_family(0)
	var told := GameMatches.note_match(d, 0)
	ok(not told.is_empty() and (d.bloodline["ties"] as Array).size() == 1, "the marriage binds the houses")
	ok(GameFactions.standing(d, fac) == was + int(GameBloodline.setting("match_faction_points")), "the faction's standing rises by the setting (%d -> %d)" % [was, GameFactions.standing(d, fac)])
	d.gen += int(GameBloodline.setting("match_memory_gens"))
	ok(GameMatches.faction_points(d, fac) == 0.0, "and is forgotten after %d generations" % int(GameBloodline.setting("match_memory_gens")))
	# a rival house: a dowry, and the house sets the race aside
	_setting("match_rival_share", 1.0)
	_setting("match_debt_chance", 1.0)
	var r := GameDynasty.new_game(6, "Tess", "warrior", "faetouched", "human")
	r.pending_event = {}
	r.heir.age = r.heir.family_min_age()
	var rh := GameMatches.house_of(r, 1)
	ok(str(rh["kind"]) == "rival" and int(rh["dowry"]) > 0 and int(rh["debt"]) > 0, "a rival house with a dowry and a debt: %s" % str(rh))
	r.found_family(1)
	var gold := r.heir.gold
	GameMatches.note_match(r, 1)
	ok(r.heir.gold == gold + int(rh["dowry"]), "the dowry is paid")
	ok(GameMatches.is_kin_house(r, str(rh["id"])), "the rival house is kin")
	var cl := GameRivals.claim(r, "guild")
	ok(cl.is_empty() or str(cl["rival"]) != str(rh["id"]), "a kin house claims nothing against the family")
	ok(GameDebts.owed(r) == int(rh["debt"]), "the family's debt comes with the marriage")
	ok(not GameMatches.lines(r).is_empty(), "the panel lists the tie")
	_reset()


func test_siblings() -> void:
	_setting("helper_chance", 1.0)
	_setting("wanderer_chance", 0.0)
	_setting("hidden_chance", 0.0)
	_setting("twin_chance", 0.0)
	var d := _succession(_family(3))
	GameGrudges.note_passed_over(d, 0)
	var passed := d.rivals.size()
	ok(passed >= 1, "the passed-over children are rivals first")
	GameKin.note_siblings(d, 0)
	ok(d.rivals.is_empty() and (d.bloodline["kin"] as Array).size() == passed, "helpers are kin, not rivals")
	d.choose_heir(0)
	_setting("helper_yearly", 1.0)
	var gold := d.heir.gold
	var msgs: Array = []
	GameKin.on_year(d, 100, msgs)
	ok(d.heir.gold > gold and not msgs.is_empty(), "a helper sends gold: %s" % str(msgs))
	var again := d.heir.gold
	d.heir.gold = gold
	GameKin.on_year(d, 100, [])
	ok(d.heir.gold == again, "the same year gives the same gift (keyed dice)")
	# wanderers leave, and may come home
	_reset()
	_setting("helper_chance", 0.0)
	_setting("wanderer_chance", 1.0)
	_setting("hidden_chance", 0.0)
	_setting("twin_chance", 0.0)
	var w := _succession(_family(2))
	GameGrudges.note_passed_over(w, 0)
	GameKin.note_siblings(w, 0)
	w.choose_heir(0)
	ok(str(w.bloodline["kin"][0]["role"]) == "wanderer", "a wanderer leaves")
	_setting("wanderer_return_yearly", 1.0)
	GameKin.on_year(w, 50, [])
	ok(str(w.bloodline["kin"][0]["role"]) == "returned", "and comes home")
	# with neither, they stay rivals as before
	_reset()
	_setting("helper_chance", 0.0)
	_setting("wanderer_chance", 0.0)
	_setting("hidden_chance", 0.0)
	_setting("twin_chance", 0.0)
	var rv := _succession(_family(2))
	GameGrudges.note_passed_over(rv, 0)
	var n := rv.rivals.size()
	GameKin.note_siblings(rv, 0)
	ok(rv.rivals.size() == n and rv.bloodline.is_empty(), "the rest stay rivals and nothing is saved")
	_reset()


func test_hidden() -> void:
	_setting("hidden_chance", 1.0)
	_setting("twin_chance", 0.0)
	var d := _succession(_family(1))
	GameKin.note_siblings(d, 0)
	var h: Dictionary = d.bloodline["hidden"][0]
	ok(str(h["state"]) == "waiting" and int(h["appears"]) > d.gen, "a hidden child is rumoured: %s" % str(h))
	d.choose_heir(0)
	GameKin.on_year(d, 10, [])
	ok(str(h["state"]) == "waiting", "and waits for their generation")
	d.gen = int(h["appears"])
	var msgs: Array = []
	GameKin.on_year(d, 10, msgs)
	ok(str(h["state"]) == "arrived" and GameKin.claims(d).size() == 1, "then comes forward: %s" % str(msgs))
	d.heir.gold = 0
	ok(not GameKin.answer_claim(d, 0, true)["ok"], "accepting costs gold")
	d.heir.gold = 500
	ok(GameKin.answer_claim(d, 0, true)["ok"] and str(h["state"]) == "accepted", "a claim is accepted")
	d._die("old age")
	var claimant: GameHeir = d.candidates.back()
	ok(str(claimant.parent_names[0]).begins_with("(claimant") and claimant.name == str(h["name"]), "the claimant stands among the heirs")
	ok(not d.heir.children.has(claimant), "without joining the children")
	ok(GameKin.candidate_note(d, d.candidates.size() - 1).contains("claimant"), "the card says so")
	d.choose_heir(d.candidates.size() - 1)
	ok(d.heir.name == str(h["name"]) and not d.bloodline.has("hidden"), "named heir, the claim is spent")
	# denied: a grudge
	_reset()
	_setting("hidden_chance", 1.0)
	_setting("twin_chance", 0.0)
	var n := _succession(_family(1))
	GameKin.note_siblings(n, 0)
	n.choose_heir(0)
	n.gen = int(n.bloodline["hidden"][0]["appears"])
	GameKin.on_year(n, 10, [])
	var rivals := n.rivals.size()
	GameKin.answer_claim(n, 0, false)
	ok(n.rivals.size() == rivals + 1 and is_equal_approx(float(n.rivals.back()["grudge"]), GameHall.setting("grudge_max")), "a denied claimant holds the strongest grudge")
	_reset()


func test_fostering() -> void:
	var d := GameDynasty.new_game(7, "Tess", "warrior", "faetouched", "human")
	d.pending_event = {}
	d.heir.gold = 1000
	d.heir.age = d.heir.adult_age()
	ok(GameKin.foster_error(d) != "", "too young to foster")
	d.heir.age = d.heir.family_min_age()
	var gold := d.heir.gold
	var res := GameKin.foster(d)
	ok(res["ok"] and d.heir.children.size() == 1, "a child is fostered: %s" % str(res))
	var c: GameHeir = d.heir.children[0]
	ok(c.traits.is_empty() and c.dormant.is_empty() and GameKin.is_fostered(c), "with no blood of the house")
	ok(is_equal_approx(float(c.training["str"]), float(GameBloodline.setting("foster_training"))), "and the family's training")
	ok(d.heir.gold == gold - int(GameBloodline.setting("foster_cost")), "for its cost")
	ok(d.bloodline.is_empty(), "nothing more is saved")
	GameKin.foster(d)
	ok(GameKin.foster_error(d) != "" and not GameKin.foster(d)["ok"], "up to foster_max")
	d.heir.gold = 0
	ok(GameKin.foster_error(d) != "", "and only with the gold")
	d._die("old age")
	ok(d.candidates.size() == 2 and not GameGrudges.is_child(d.candidates[0]), "fostered children can be heirs, and resent no one")


func test_twins() -> void:
	_setting("twin_chance", 1.0)
	_setting("hidden_chance", 0.0)
	var d := _succession(_family(2))
	var pairs := GameKin.twins(d, d.heir)
	ok(not pairs.is_empty() and pairs == GameKin.twins(d, d.heir), "twins are a pure function: %s" % str(pairs))
	var a: GameHeir = d.heir.children[pairs[0][0]]
	var b: GameHeir = d.heir.children[pairs[0][1]]
	ok(GameKin.twin_of(d, d.heir, a) == b and GameKin.twin_of(d, d.heir, b) == a, "each knows the other")
	ok(GameKin.candidate_note(d, pairs[0][0]).contains(b.name), "the card names the twin")
	GameGrudges.note_passed_over(d, pairs[0][0])
	GameKin.note_siblings(d, pairs[0][0], true)
	var found := false
	for k in d.bloodline.get("kin", []):
		if str(k["role"]) == "twin" and str(k["name"]) == b.full_name():
			found = true
	ok(found, "a twin kept close is kin")
	d.choose_heir(pairs[0][0])
	_setting("twin_yearly", 1.0)
	var pots := d.heir.potions
	GameKin.on_year(d, 7, [])
	ok(d.heir.potions == pots + 1, "and sends a potion with the gold")
	_reset()
	_setting("twin_chance", 1.0)
	_setting("hidden_chance", 0.0)
	var p := _succession(_family(2))
	var pp := GameKin.twins(p, p.heir)
	GameGrudges.note_passed_over(p, pp[0][0])
	GameKin.note_siblings(p, pp[0][0], false)
	var other: GameHeir = p.heir.children[pp[0][1]]
	var grudge := -1.0
	for r in p.rivals:
		if str(r["name"]) == other.full_name():
			grudge = float(r["grudge"])
	ok(is_equal_approx(grudge, GameHall.setting("grudge_max")), "a twin let go holds the strongest grudge")
	_reset()


## Twins share their blood under the newer family rules, on the same dice; a house from before them is as it was.
func test_twin_blood() -> void:
	_setting("twin_chance", 1.0)
	var shared := 0
	var differed := false
	for s in range(1, 40):
		var born: Array = []
		for gen_rules in [0, GameKin.FAMILY_GEN]:
			var d := GameDynasty.new_game(s, "Tess", "warrior", "faetouched", "human")
			d.family_gen = gen_rules
			d.pending_event = {}
			d.heir.age = maxf(d.heir.age, d.heir.family_min_age())
			d.found_family(0)
			born.append(d)
		var old: GameDynasty = born[0]
		var new: GameDynasty = born[1]
		if old.heir.children.size() < 2:
			continue
		var a: GameHeir = new.heir.children[0]
		var b: GameHeir = new.heir.children[1]
		ok(a.traits == b.traits and a.dormant == b.dormant, "seed %d: the twins share their traits (%s, %s)" % [s, str(a.traits), str(b.traits)])
		ok(old.rng.state == new.rng.state and a.name == old.heir.children[0].name and b.name == old.heir.children[1].name, "seed %d: on the same dice" % s)
		ok(a.traits == old.heir.children[0].traits, "seed %d: the elder is born as before" % s)
		differed = differed or old.heir.children[0].traits != old.heir.children[1].traits
		shared += 1
	ok(shared > 5 and differed, "and without the rule they would differ (%d families)" % shared)
	_reset()


func test_grief() -> void:
	var d := _succession(_family(1))
	d.choose_heir(0)
	var h := d.heir
	var said := "\n".join(d.journal.map(func(j): return str(j)))
	var full := int(GameLife.setting("grief_years")) * GameLife.GRIEF_YEAR
	ok(int(h.life.get("grief", 0)) == full and said.contains("grieves for"), "the new heir grieves and is told: %s" % str(h.life))
	var low := h.stat("str")
	var full_hp := h.hp == h.max_hp()
	var kept: int = h.life["grief"]
	h.life.erase("grief")
	ok(is_equal_approx(low, h.stat("str") * float(GameLife.setting("grief_mult"))) and full_hp, "every stat is a little lower, and the heir starts whole")
	h.life["grief"] = kept
	ok(GameLife.grief_line(h).contains("5%"), "the Life panel says so: %s" % GameLife.grief_line(h))
	var back := GameDynasty.from_dict(JSON.parse_string(JSON.stringify(d.to_dict())))
	ok(back.family_gen == GameKin.FAMILY_GEN and int(back.heir.life.get("grief", 0)) == kept, "and it is saved")
	# fractions of a year, saved and loaded between each as the game writes them, come to the same figure
	var msgs: Array = []
	for years in [0.1, 1.0 / 3.0, 0.7, 1.0 / 7.0]:
		GameLife.on_years(d, years, msgs)
		GameLife.on_years(back, years, [])
		back = GameDynasty.from_dict(JSON.parse_string(JSON.stringify(back.to_dict())))
		ok(JSON.stringify(back.heir.life, "", true, true) == JSON.stringify(h.life, "", true, true), "a part-spent grief reloads exactly: %s and %s" % [str(back.heir.life), str(h.life)])
	GameLife.on_years(d, float(GameLife.setting("grief_years")), msgs)
	ok(not h.life.has("grief") and GameLife.grief_line(h) == "" and str(msgs).contains("done grieving"), "it passes with the years: %s" % str(msgs))
	# many small steps (the shortest road, and the least a clock span can be) end a grief when one long step would
	var span := float(GameLife.setting("grief_years"))
	for step in [0.125, 0.01]:
		var n := int(round(span / step))
		var small := _succession(_family(1))
		small.choose_heir(0)
		for i in n - 1:
			GameLife.on_years(small, step, [])
		ok(small.heir.life.has("grief"), "%d steps of %s leave a little grief" % [n - 1, str(step)])
		GameLife.on_years(small, step, [])
		ok(not small.heir.life.has("grief"), "and step %d ends it, as %s years at once would" % [n, str(span)])
	var old := _family(1)
	old.family_gen = 0
	_succession(old).choose_heir(0)
	ok(not old.heir.life.has("grief") and not old.to_dict().has("family_gen"), "a house from before the rules does not grieve")


func test_dead_gear() -> void:
	var d := _family(1)
	d.heir.equipment["weapon"] = "iron_sword"
	d.heir.inventory = ["iron_sword", "iron_sword"]
	d.heir.potions = 3
	_succession(d)
	var rec: Dictionary = d.history.back()
	ok(rec["gear"]["worn"].has("iron_sword") and int(rec["gear"]["pack"]["iron_sword"]) == 2 and int(rec["gear"]["potions"]) == 3, "the record keeps what they carried: %s" % str(rec.get("gear")))
	d.choose_heir(0)
	var back := GameDynasty.from_dict(JSON.parse_string(JSON.stringify(d.to_dict())))
	var dead: Dictionary = GameHall.portraits(back)["heirs"][0]
	var lines := "\n".join(dead["carried"])
	ok(lines.contains(GameItems.item_name("iron_sword")) and lines.contains("3 potions"), "the portrait shows it after a load: %s" % lines)
	ok(GameHall.portraits(back)["heirs"].back()["carried"].is_empty(), "the living heir's portrait shows none")
	# worn gear is listed in the same order before and after a load, whatever order the slots are held in
	var w := _family(1)
	w.heir.equipment = {"weapon": "iron_sword", "armor": "leather_armor", "trinket": ""}
	var loaded := GameDynasty.from_dict(JSON.parse_string(JSON.stringify(w.to_dict())))
	ok(GameHall.carried(loaded.heir)["worn"] == GameHall.carried(w.heir)["worn"] and GameHall.carried(w.heir)["worn"] == ["iron_sword", "leather_armor"], "worn gear keeps its order over a load: %s" % str(GameHall.carried(loaded.heir)))
	ok(GameHall.clean_carried({"worn": 3, "pack": {"a": "x", "b": -1}, "potions": "lots"}).is_empty(), "a damaged record is dropped")
	var old := _family(1)
	old.family_gen = 0
	_succession(old)
	ok(not old.history.back().has("gear"), "a house from before the rules records none")


func test_regency() -> void:
	_setting("regent_usurp_chance", 0.0)
	_setting("hidden_chance", 0.0)
	_setting("twin_chance", 0.0)
	var d := _family(1, 400)
	d.heir.age = d.heir.family_min_age() + 1.0
	d._die("slain in battle")
	var c: GameHeir = d.candidates[0]
	var r := GameKin.regency_for(d, c)
	ok(not r.is_empty() and str(r["name"]).contains(d.heir.spouse.name), "an heir who dies young leaves a regent: %s" % str(r))
	ok(GameKin.candidate_note(d, 0) != "", "the card says so")
	GameKin.note_regency(d, c)
	d.choose_heir(0)
	var held := int(GameKin.regent(d)["gold"])
	ok(d.heir.gold == 0 and held > 0, "the regent holds the purse (%d)" % held)
	ok(GameKin.regency_line(d).contains(str(held)), "the panel says so")
	var years := int(GameKin.regent(d)["years"])
	var cut := float(GameKin.regent(d)["cut"])
	for y in years:
		GameKin.on_year(d, y, [])
	ok(d.heir.gold == held - int(float(held) * cut) and GameKin.regent(d).is_empty(), "and hands it back less a cut (%d)" % d.heir.gold)
	var old := _family(1, 400)
	old.heir.age = old.heir.family_min_age() + float(GameBloodline.setting("regency_years")) + 1.0
	old._die("old age")
	ok(GameKin.regency_for(old, old.candidates[0]).is_empty(), "an heir who lived on leaves grown children")
	_setting("regent_usurp_chance", 1.0)
	var u := _family(1, 400)
	u.heir.age = u.heir.family_min_age()
	u._die("slain in battle")
	GameKin.note_regency(u, u.candidates[0])
	u.choose_heir(0)
	for y in 20:
		GameKin.on_year(u, y, [])
	ok(u.heir.gold == 0 and GameKin.regent(u).is_empty(), "a usurping regent keeps it all")
	_reset()


func test_motto_and_crest() -> void:
	var d := GameDynasty.new_game(8, "Tess", "warrior", "faetouched", "human")
	d.pending_event = {}
	ok(GameBloodline.choose_motto(d, "learn_and_rise")["ok"], "a motto is chosen")
	ok(not GameBloodline.choose_motto(d, "never_yield")["ok"], "once")
	d.heir.level = 15
	d._die("old age")
	var echo := false
	for e in d.echoes:
		if str(e["kind"]) == "motto":
			echo = true
	ok(echo, "an heir who lived up to it leaves an echo")
	var xp: int = (d.candidates[0] as GameHeir).xp
	var lv: int = (d.candidates[0] as GameHeir).level
	d.choose_heir(0)
	ok(d.heir.xp != xp or d.heir.level > lv, "and the next heir begins with XP")
	ok(not d.bloodline.has("motto_kept"), "given once")
	ok(not GameBloodline.choose_crest(d, "nope", "azure", "stag")["ok"], "a crest of unknown parts is refused")
	ok(GameBloodline.choose_crest(d, "kite", "azure", "stag")["ok"] and GameBloodline.crest_line(d).contains("stag"), "a crest is set: %s" % GameBloodline.crest_line(d))


func test_portraits() -> void:
	var d := GameDynasty.new_game(9, "Tess", "warrior", "faetouched", "human")
	d.pending_event = {}
	d.killer_id = str(GameData.creatures[0]["id"])
	d.heir.kills = {str(GameData.creatures[0]["id"]): 3}
	d._die("slain in battle")
	d.choose_heir(0)
	var p := GameHall.portraits(d)["heirs"] as Array
	var dead: Dictionary = p[0]
	var live: Dictionary = p.back()
	ok(str(dead["frame"]) == "black" and str(dead["epitaph"]).begins_with("Fell to"), "a slain heir hangs in black: %s" % str(dead))
	ok(str(dead["trophy"]) != "", "with a trophy")
	ok(str(live["frame"]) == "living" and str(live["epitaph"]) == GameBloodline.text("portrait_epitaph_living"), "the living heir's frame")


func test_traditions() -> void:
	var d := GameDynasty.new_game(10, "Tess", "warrior", "faetouched", "human")
	d.pending_event = {}
	ok(GameBloodline.offers(d).is_empty(), "no tradition before there are heirs")
	for i in 3:
		d.history.append({"gen": i + 1, "class_id": "warrior", "race_id": "human", "cause": "slain in battle", "name": "X"})
	var offers := GameBloodline.offers(d)
	ok(offers.size() == 2, "a calling and a blood are offered (not a way of dying they did not share): %s" % str(offers))
	ok(GameBloodline.keep_tradition(d, "calling")["ok"], "a tradition is kept")
	ok(not GameBloodline.keep_tradition(d, "calling")["ok"], "once")
	d._die("old age")
	var i := -1
	for k in d.candidates.size():
		if d.candidates[k].class_id == "warrior":
			i = k
	if i < 0:
		d.candidates[0].class_id = "warrior"
		i = 0
	var tr := float(d.candidates[i].training.values().max())
	d.choose_heir(i)
	ok(float(d.heir.training.values().max()) > tr and not GameBloodline.kept(d, "calling").is_empty(), "an heir who keeps it trains harder")
	d._die("old age")
	d.candidates[0].class_id = "mage"
	d.choose_heir(0)
	ok(GameBloodline.kept(d, "calling").is_empty(), "an heir who breaks it ends it")
	ok(d.journal.any(func(l): return str(l).contains("breaks the tradition")), "and the elders hold gold back")


func test_debts() -> void:
	var d := GameDynasty.new_game(11, "Tess", "warrior", "faetouched", "human")
	d.pending_event = {}
	var gold := d.heir.gold
	ok(not GameDebts.borrow(d, 7)["ok"], "only the listed loans")
	ok(GameDebts.borrow(d, 300)["ok"] and d.heir.gold == gold + 300 and GameDebts.owed(d) == 300, "a loan is taken")
	ok(not GameDebts.borrow(d, 100)["ok"], "one at a time")
	GameDebts.on_year(d, int(d.world.year), [])
	ok(GameDebts.owed(d) > 300, "interest runs (%d)" % GameDebts.owed(d))
	d.bloodline["debt"].erase("terms")   # a debt from before the bank's terms keeps the old ones (the new are in test_game_estate_deeper)
	_setting("collector_yearly", 1.0)
	d.heir.gold = 1000
	var due := int(GameDebts.debt(d)["due"])
	var msgs: Array = []
	GameDebts.on_year(d, due + 1, msgs)
	ok(d.heir.gold < 1000 and not msgs.is_empty(), "collectors call past the due year: %s" % str(msgs))
	d._die("old age")
	var owed := GameDebts.owed(d)
	d.choose_heir(0)
	ok(GameDebts.owed(d) == owed and owed > 0, "the debt passes to the next heir")
	d.heir.gold = 100000
	ok(GameDebts.repay(d)["ok"] and not d.bloodline.has("debt"), "and is repaid")
	ok(GameDebts.debt_line(d) == GameBloodline.text("debt_none"), "nothing owed")
	_reset()


func test_oaths() -> void:
	var d := GameDynasty.new_game(12, "Tess", "warrior", "faetouched", "human")
	d.pending_event = {}
	var offers := GameDebts.oath_offers(d)
	ok(offers.size() >= 2, "oaths are offered: %s" % str(offers))
	var lvl := -1
	for i in offers.size():
		if str(offers[i]["id"]) == "rise":
			lvl = i
	ok(GameDebts.swear(d, lvl)["ok"], "an oath is sworn")
	ok(not GameDebts.swear(d, 0)["ok"], "one at a time")
	d.heir.level = int(GameDebts.oath(d)["target"])
	var gold := d.heir.gold
	GameDebts.on_year(d, 1, [])
	ok(d.heir.gold > gold and GameDebts.oath(d).is_empty(), "kept, it pays")
	GameDebts.swear(d, lvl)
	d._die("old age")
	ok((d.bloodline.get("avengers", []) as Array).size() == 1, "broken at death, an avenger comes")
	d.choose_heir(0)
	_setting("avenger_yearly", 1.0)
	var hp := d.heir.hp
	GameDebts.on_year(d, 3, [])
	ok(d.heir.hp < hp and d.heir.hp >= 1, "and waylays the next heir, never killing")
	d.gen += int(GameBloodline.setting("avenger_gens"))
	GameDebts.on_succession(d, d.heir, [])
	ok((d.bloodline.get("avengers", []) as Array).is_empty(), "until the grudge is old")
	_reset()


func test_save() -> void:
	var d := GameDynasty.new_game(13, "Tess", "warrior", "faetouched", "human")
	d.pending_event = {}
	ok(not d.to_dict().has("bloodline"), "a house with none saves no bloodline")
	GameBloodline.choose_motto(d, "never_yield")
	GameBloodline.choose_crest(d, "round", "or", "wolf")
	GameDebts.borrow(d, 100)
	GameDebts.swear(d, 0)
	d.bloodline["kin"] = [{"name": "Ada X", "race_id": "human", "class_id": "warrior", "gen": 1, "role": "helper"}]
	d.bloodline["hidden"] = [{"name": "Bo", "parent": "Tess", "parent_id": 1, "race_id": "human", "class_id": "mage", "gen": 1, "appears": 3, "state": "waiting"}]
	d.bloodline["regent"] = {"name": "R", "years": 3, "gold": 50, "usurp": false, "cut": 0.2}
	d.bloodline["ties"] = [{"kind": "faction", "id": GameFactions.ids()[0], "gen": 1}]
	d.bloodline["traditions"] = [{"id": "calling", "value": "warrior", "name": "A line of Warriors", "gen": 1}]
	d.bloodline["avengers"] = [{"gen": 1}]
	var back := GameDynasty.from_dict(JSON.parse_string(JSON.stringify(d.to_dict())))
	ok(JSON.stringify(back.bloodline) == JSON.stringify(GameBloodline.load_state(d.bloodline)), "the bloodline comes back")
	for k in ["motto", "crest", "debt", "oath", "kin", "hidden", "regent", "ties", "traditions", "avengers"]:
		ok(back.bloodline.has(k), "%s is kept" % k)
	var bad := d.to_dict()
	bad["bloodline"] = {"motto": "nope", "crest": "x", "debt": {"owed": "lots"}, "kin": [1, {"name": 3}], "hidden": "?",
		"regent": [], "ties": [{"kind": "faction", "id": "no_such"}], "traditions": [{"id": "calling"}], "oath": {"id": "x"}, "avengers": [{"gen": "?"}]}
	ok(GameDynasty.from_dict(bad).bloodline.is_empty(), "damaged entries are dropped")
	bad["bloodline"] = "broken"
	ok(GameDynasty.from_dict(bad).bloodline.is_empty(), "a damaged bloodline loads as none")
	var old := d.to_dict()
	old.erase("bloodline")
	ok(GameDynasty.from_dict(old).bloodline.is_empty(), "an old save loads without one")


func test_autopilot_untouched() -> void:
	var d := GameDynasty.new_game(3, "Bot", "warrior", "faetouched", "human")
	d.pending_event = {}
	var bot := GameBot.new()
	var guard := 0
	while d.gen < 4 and guard < 4000:
		guard += 1
		bot.step(d)
	ok(d.bloodline.is_empty() and not d.to_dict().has("bloodline"), "the autopilot meets none of the bloodline in %d generations" % d.gen)


func test_panels() -> void:
	var host := Control.new()
	root.add_child(host)
	var d := GameDynasty.new_game(14, "Tess", "warrior", "faetouched", "human")
	d.pending_event = {}
	d.heir.gold = 1000
	d.heir.age = d.heir.family_min_age()
	var changed := [0]
	var p: Control = BloodlinePanel.new()
	p.dynasty = d
	p.on_change = func(): changed[0] += 1
	host.add_child(p)
	await process_frame
	ok(p.find_child("BloodlineScroll", true, false) is ScrollContainer, "the panel scrolls")
	ok(p.find_child("Mottos", true, false) != null and p.find_child("CrestPick", true, false) != null, "the motto and crest can be chosen")
	var f: Button = p.find_child("Foster", true, false)
	ok(f != null and not f.disabled, "fostering is offered")
	f.pressed.emit()
	await process_frame
	ok(d.heir.children.size() == 1 and changed[0] == 1, "and done from the panel")
	var mottos: Node = p.find_child("Mottos", true, false)
	(mottos.get_child(0) as Button).pressed.emit()
	await process_frame
	ok(not GameBloodline.motto_of(d).is_empty() and p.find_child("Mottos", true, false) == null, "a motto chosen from the panel is kept, and no longer offered")
	d.heir.gold = 0
	var loans: Node = p.find_child("Loans", true, false)
	(loans.get_child(0) as Button).pressed.emit()
	await process_frame
	ok(GameDebts.owed(d) > 0 and p.find_child("Repay", true, false) != null, "a loan from the panel, and a Repay button")
	p.queue_free()
	_setting("match_house_chance", 1.0)
	var m := GameDynasty.new_game(15, "Tess", "warrior", "faetouched", "human")
	m.pending_event = {}
	m.heir.age = m.heir.family_min_age()
	var mp: Control = MatePanel.new()
	mp.dynasty = m
	host.add_child(mp)
	await process_frame
	var named := false
	for b in mp.find_children("*", "Button", true, false):
		if (b as Button).text.contains("(of "):
			named = true
	ok(named, "the mate list names a mate's house")
	mp._pick(0)
	await process_frame
	ok(not (m.bloodline.get("ties", []) as Array).is_empty(), "and marrying from it binds the houses")
	for c in host.get_children():
		c.queue_free()
	host.queue_free()
	await process_frame
	_reset()
