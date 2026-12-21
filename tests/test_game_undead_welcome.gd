## How towns take a party with raised dead in it (GameUndeadWelcome, data/world/undead_welcome.json): the gate guards of a refusing
## town keep the dead outside the walls, a toll town lets them through for a fee (and its shopkeepers charge a little more for each
## dead one inside), a welcoming town does not mind; townsfolk and gate guards speak of the dead; waiting dead fight no fight; saves
## keep it and old saves load; a house with no dead is touched by none of it (no line, price, die or fight differs); and the replay ops
## `raise`, `release`, `undead_toll` and `undead_wait` play a necromancer's choices back exactly.
## Run: godot --headless --path . -s res://tests/test_game_undead_welcome.gd
extends SceneTree

const GameApp := preload("res://ui/play/game_app.gd")
const UiSettings := preload("res://ui/play/ui_settings.gd")
const ChroniclePanel := preload("res://ui/play/chronicle_panel.gd")
const DIR := "user://test_undead_welcome/"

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
	DirAccess.make_dir_recursive_absolute(DIR)
	GameDynasty.save_path = DIR + "save.json"
	UiSettings.path = DIR + "settings.cfg"
	test_data()
	test_no_dead()
	test_refuse()
	test_toll()
	test_welcome()
	test_travel()
	test_fights()
	test_prices()
	test_talk()
	test_saving()
	test_replay()
	await test_chronicle()
	print("undead welcome tests: %d checks, %d failures" % [checks, fails])
	quit(1 if fails > 0 else 0)


func _dyn(place: String, n: int = 2, seed_value: int = 11) -> GameDynasty:
	var d := GameDynasty.new_game(seed_value, "Mor", "necromancer", "faetouched", "human")
	d.pending_event = {}
	d.heir.level = 12
	d.heir.gold = 100000
	d.heir.hp = d.heir.max_hp()
	d.world.visit(place)
	d.world.location = place
	for i in n:
		d.undead.append({"id": d._take_id(), "species": "wolf", "name": "Risen Wolf %d" % (i + 1), "until": d.world.year + 4.0})
	return d


func _arrive(d: GameDynasty, place: String) -> Array:
	d.world.visit(place)
	d.world.location = place
	var msgs: Array = []
	GameUndeadWelcome.on_arrive(d, place, msgs)
	return msgs


func test_data() -> void:
	ok(GameUndeadWelcome.validate().is_empty(), "undead_welcome.json is sound: %s" % str(GameUndeadWelcome.validate()))
	ok(GameUndeadWelcome.stance("kingshold") == "refuse" and GameUndeadWelcome.stance("hearthmere") == "toll" and GameUndeadWelcome.stance("brinehaven") == "welcome", "the towns have their stances")
	ok(GameUndeadWelcome.stance("greenvale") == "" and GameUndeadWelcome.stance("nowhere") == "", "a place with no gate has none")
	var saved := GameUndeadWelcome._cache
	var bad := saved.duplicate(true)
	bad["towns"]["hearthmere"]["stance"] = "grumble"
	bad["towns"]["ironford"]["fee"] = 0
	bad["towns"]["greenvale"] = {"stance": "refuse"}
	bad["talk"]["gate_toll_out"] = ["no fee here"]
	bad["text"].erase("paid")
	GameUndeadWelcome._cache = bad
	var problems := GameUndeadWelcome.validate()
	GameUndeadWelcome._cache = saved
	ok(problems.size() >= 5, "the validator finds a bad stance, a free toll, a non-town, a line missing its blank and a missing text (%d)" % problems.size())


## A house with no dead: nothing at all.
func test_no_dead() -> void:
	var d := _dyn("kingshold", 0)
	for p in ["ironford", "kingshold", "hearthmere"]:
		_arrive(d, p)
	var before := GameReplay.fingerprint(d)
	var state := d.rng.state
	ok(_arrive(d, "kingshold").is_empty() and _arrive(d, "hearthmere").is_empty() and _arrive(d, "ironford").is_empty() and _arrive(d, "hearthmere").is_empty(), "arriving in a gated town with no dead says nothing")
	ok(GameUndeadWelcome.price_mult(d) == 1.0, "no dead, no markup")
	ok(GameUndeadWelcome.say(d, {"gate": "n", "job_id": "gate_guard"}, 5) == "", "no dead, no word of them")
	ok(GameUndeadWelcome.pay(d) == "" and GameUndeadWelcome.leave_outside(d) == "", "nothing to pay or send out")
	ok(GameReplay.fingerprint(d) == before, "the house is as it was")
	ok(d.rng.state == state, "the dynasty's dice did not move")
	ok(not d.to_save().has("undead"), "and nothing is saved")


func test_refuse() -> void:
	var d := _dyn("greenvale")
	var msgs := _arrive(d, "kingshold")
	ok(msgs.size() == 1 and msgs[0].contains("will not let the dead through") and msgs[0].contains("Risen Wolf 1 and Risen Wolf 2"), "the guards turn them away and name them: %s" % str(msgs))
	ok(GameUndeadWelcome.waiting(d).size() == 2 and GameRaiseDead.battle_units(d).is_empty(), "both wait outside and fight in no fight")
	ok(GameUndeadWelcome.pay_why(d).contains("will not take any fee") and GameUndeadWelcome.pay(d) == "", "no fee buys them in")
	ok(GameUndeadWelcome.wait_why(d) != "", "and there is no one inside to send out")
	var left := _arrive(d, "greenvale")
	ok(left.size() == 1 and left[0].contains("fall in behind") and GameUndeadWelcome.waiting(d).is_empty() and GameRaiseDead.battle_units(d).size() == 2, "leaving for open country lets them rejoin: %s" % str(left))
	ok(not d.undead[0].has("waiting"), "and the flag is gone, not false")
	# raised in a fight, a body is with the heir whatever town is near (the guards are met on arriving)
	var h := _dyn("kingshold", 0)
	var b := h.start_encounter(["wolf"], "", 1.0, [10])
	for e in b.enemies:
		e["hp"] = 0
	b.result = "victory"
	h.finish_battle()
	ok(GameRaiseDead.raise(h, 0) != "" and not bool(h.undead[0].get("waiting", false)), "a body raised in a fight is with the heir")


func test_toll() -> void:
	var d := _dyn("greenvale")
	var msgs := _arrive(d, "ironford")
	var scale := GameData.enemy_scale(d.gen)
	var each := maxi(1, int(round(15.0 * scale)))
	ok(msgs.size() == 1 and msgs[0].contains("%d gold" % (each * 2)), "the guards name the fee for both: %s" % str(msgs))
	ok(GameUndeadWelcome.fee(d) == each * 2 and GameUndeadWelcome.waiting(d).size() == 2, "fee %d, two wait" % GameUndeadWelcome.fee(d))
	d.heir.gold = each * 2 - 1
	ok(GameUndeadWelcome.pay_why(d).contains("want") and GameUndeadWelcome.pay(d) == "" and d.heir.gold == each * 2 - 1, "short of gold, nothing is taken")
	d.heir.gold = 500
	var line := GameUndeadWelcome.pay(d)
	ok(line != "" and d.heir.gold == 500 - each * 2 and GameUndeadWelcome.waiting(d).is_empty(), "paid: the gold goes and the dead are let through")
	ok(GameRaiseDead.battle_units(d).size() == 2, "and they fight again")
	ok(GameUndeadWelcome.pay(d) == "" and GameUndeadWelcome.pay_why(d) == GameUndeadWelcome.text("pay_none"), "nothing more to pay")
	ok(GameUndeadWelcome.leave_outside(d) != "" and GameUndeadWelcome.waiting(d).size() == 2 and GameRaiseDead.battle_units(d).is_empty(), "they can be sent out again, free")
	ok(GameUndeadWelcome.leave_outside(d) == "", "once")
	var rng := d.rng.state
	GameUndeadWelcome.pay(d)
	ok(d.rng.state == rng, "paying draws no die")
	var home := _dyn("greenvale", 1)
	_arrive(home, "hearthmere")
	ok(GameUndeadWelcome.fee(home) == maxi(1, int(round(10.0 * scale))), "the home town asks least")
	var g3 := _dyn("greenvale")
	g3.gen = 4
	_arrive(g3, "ironford")
	ok(GameUndeadWelcome.fee(g3) == maxi(1, int(round(15.0 * GameData.enemy_scale(4)))) * 2, "the fee grows with the generation as prices do")
	var off := _dyn("greenvale")
	ok(GameUndeadWelcome.pay_why(off) == GameUndeadWelcome.text("pay_not_town"), "no gate in the open country to pay at")


func test_welcome() -> void:
	var d := _dyn("greenvale")
	var msgs := _arrive(d, "brinehaven")
	ok(msgs.size() == 1 and msgs[0].contains("shrug them through"), "Brinehaven shrugs: %s" % str(msgs))
	ok(GameUndeadWelcome.waiting(d).is_empty() and GameRaiseDead.battle_units(d).size() == 2, "the dead come along and fight")
	ok(GameUndeadWelcome.price_mult(d) == 1.0, "and cost nothing extra")


## A journey and a walk in the open world both ask the guards.
func test_travel() -> void:
	var d := _dyn("hearthmere", 0)
	d.undead.append({"id": d._take_id(), "species": "wolf", "name": "Risen Wolf", "until": d.world.year + 50.0})
	d.travel("greenvale")
	ok(not bool(d.undead[0].get("waiting", false)), "a journey to the wilds: it comes along")
	d.heir.gold = 100000
	var msgs := d.travel("ironford")
	ok(d.world.location == "ironford" and bool(d.undead[0].get("waiting", false)), "a journey to Ironford leaves it at the gate")
	ok(msgs.any(func(m): return str(m).contains("let the dead through")), "and says so")
	d.travel("greenvale")
	ok(not bool(d.undead[0].get("waiting", false)), "and back out again it rejoins")
	var walk := _dyn("greenvale", 1)
	var s2 := GameSandbox.start(walk)
	var a := GameWorldGen.anchor("kingshold")
	s2.heir = Vector2i(int(a["x"]), int(a["z"]))
	s2._arrive()
	ok(walk.world.location == "kingshold" and bool(walk.undead[0].get("waiting", false)), "walking into Kingshold's ground leaves it at the gate")
	ok(s2.log.any(func(e): return str(e["text"]).contains("let the dead through")), "and the log says so")


func test_fights() -> void:
	var d := _dyn("greenvale")
	var out := d.start_hunt("hunt")
	ok(out != null and d.battle.allies.any(func(a): return GameRaiseDead.is_undead(a)), "in the wilds the dead fight")
	var tough := d.battle.foe_hp_mult
	var w := _dyn("greenvale")
	_arrive(w, "kingshold")
	var hb := w.start_hunt("hunt")
	ok(hb != null and not w.battle.allies.any(func(a): return GameRaiseDead.is_undead(a)), "in a refusing town the dead outside the gate fight no hunt")
	ok(w.battle.foe_hp_mult < tough, "and the foes are not tougher for them")


func test_prices() -> void:
	var d := _dyn("greenvale", 2)
	_arrive(d, "ironford")
	var base := _dyn("greenvale", 0)
	_arrive(base, "ironford")
	var plain := GameItems.price_mult(base)
	ok(GameItems.price_mult(d) == plain, "while the dead wait outside, prices are as ever")
	d.heir.gold = 100000
	GameUndeadWelcome.pay(d)
	ok(absf(GameItems.price_mult(d) - plain * 1.06) < 1.0e-9, "two inside the gate: shopkeepers charge 6 percent more (%f vs %f)" % [GameItems.price_mult(d), plain])
	var many := _dyn("greenvale", 6)
	many.world.location = "hearthmere"
	ok(GameUndeadWelcome.price_mult(many) == 1.3, "the markup is capped (%f)" % GameUndeadWelcome.price_mult(many))
	var out := _dyn("greenvale", 2)
	ok(GameUndeadWelcome.price_mult(out) == 1.0, "out in the wilds there is no shopkeeper to mind")


func test_talk() -> void:
	var d := _dyn("greenvale")
	_arrive(d, "ironford")
	var guard := {"id": "g1", "gate": "n", "job_id": "gate_guard", "job": "Gate guard", "creature": "", "asleep": false, "place": "ironford", "work": "gate", "scale": 1.0, "race": "human"}
	var line := GameUndeadWelcome.say(d, guard, 7)
	ok(line.contains("toll is") or line.contains("toll"), "a gate guard names the toll while the dead wait: %s" % line)
	ok(GameUndeadWelcome.say(d, guard, 7) == line, "the same word asked again")
	var ch := GameUndeadWelcome.talk_choices(d, guard)
	ok(ch.size() == 1 and ch[0]["id"] == "undead_pay", "and offers to take the fee")
	ok(GameUndeadWelcome.talk_choices(d, {"id": "f", "gate": "", "job_id": "farmer"}).is_empty(), "a farmer takes no toll")
	var rep := GameUndeadWelcome.talk_reply(d, guard)
	ok(rep["ok"] and GameUndeadWelcome.waiting(d).is_empty() and str(rep["bare"]) != "", "paying at the gate lets the dead through: %s" % str(rep["bare"]))
	ok(GameUndeadWelcome.say(d, guard, 7).contains("short leash") or GameUndeadWelcome.say(d, guard, 7).contains("took your coin"), "and the guard's word changes")
	ok(GameUndeadWelcome.talk_choices(d, guard).is_empty(), "no choice left to pay")
	# townsfolk now and then
	var spoke := 0
	for i in 40:
		if GameUndeadWelcome.say(d, {"id": "p%d" % i, "gate": "", "job_id": "farmer"}, 1000 + i) != "":
			spoke += 1
	ok(spoke > 8 and spoke < 40, "some townsfolk mention the dead, not all (%d of 40)" % spoke)
	# a refusing town's guard, and talk through GameTalk itself
	var r := _dyn("greenvale")
	_arrive(r, "kingshold")
	ok(GameUndeadWelcome.say(r, guard, 3) != "" and GameUndeadWelcome.talk_choices(r, guard).is_empty(), "a refusing gate has words but no fee")
	var plain := _dyn("greenvale", 0)
	_arrive(plain, "kingshold")
	var people := GameTalk.nearby(r, float(GameWorldGen.anchor("kingshold")["x"]), float(GameWorldGen.anchor("kingshold")["z"]), 12.0, 40.0, 5.0)
	var mentioned := 0
	var same := 0
	for w in people:
		if w["creature"] != "" or bool(w["asleep"]):
			continue
		var a := str(GameTalk.talk(r, w, 12.0)["bare"])
		var b := str(GameTalk.talk(plain, w, 12.0)["bare"])
		if a != b:
			mentioned += 1
		else:
			same += 1
	ok(people.size() == 0 or (mentioned > 0 and same > 0), "through GameTalk.talk some townsfolk speak of the dead and a house with none is told what it always was (%d, %d)" % [mentioned, same])


func test_saving() -> void:
	var d := _dyn("greenvale")
	_arrive(d, "kingshold")
	var back := GameDynasty.from_dict(JSON.parse_string(JSON.stringify(d.to_save())))
	ok(back.undead.size() == 2 and bool(back.undead[0].get("waiting", false)) and GameRaiseDead.battle_units(back).is_empty(), "the dead at the gate are still outside after a save and load")
	_arrive(d, "greenvale")
	var sd := d.to_save()
	ok(not JSON.stringify(sd["undead"]).contains("waiting"), "dead who are not waiting write no flag")
	var old := GameDynasty.from_dict(JSON.parse_string(JSON.stringify(sd)))
	ok(old.undead.size() == 2 and GameUndeadWelcome.waiting(old).is_empty(), "an old save (no flag) loads with them along")
	var junk := d.to_save()
	junk["undead"][0]["waiting"] = "yes"
	ok(GameDynasty.from_dict(JSON.parse_string(JSON.stringify(junk))).undead[0].has("waiting") == false, "a flag of the wrong kind is dropped")


## A necromancer's hand-given choices play back exactly.
func test_replay() -> void:
	var rec: GameReplay = null
	for s in range(1, 60):
		var r := GameReplay.begin(s, "Mor", "necromancer", GameData.traits_in(["bloodline"])[0], "human", GameSex.MALE, 1)
		r.do({"op": "hunt", "kind": "hunt"})
		var turns := 0
		while r.dynasty.battle != null and not r.dynasty.battle.is_over() and turns < 80:
			turns += 1
			r.do({"op": "turn"})
		if r.dynasty.battle == null or r.dynasty.battle.result != "victory":
			continue
		r.do({"op": "finish"})
		if GameRaiseDead.choices(r.dynasty).is_empty():
			continue
		rec = r
		break
	ok(rec != null, "found a seed whose first hunt is won with something to raise")
	if rec == null:
		return
	var d := rec.dynasty
	var row: Dictionary = GameRaiseDead.choices(d)[0]
	ok(not rec.do({"op": "raise", "foe": 99})["ok"] and not rec.do({"op": "raise", "foe": "x"})["ok"], "a foe that was not there is refused, and so is a damaged one")
	ok(rec.do({"op": "raise", "foe": int(row["foe"])})["ok"] and d.undead.size() == 1, "the raise is recorded")
	ok(not rec.do({"op": "raise", "foe": int(row["foe"])})["ok"], "and one raise a fight")
	ok(not rec.do({"op": "undead_toll"})["ok"], "nothing waits outside Hearthmere's gate to be paid for")
	ok(rec.do({"op": "undead_wait"})["ok"] and bool(d.undead[0].get("waiting", false)), "the dead can be sent out to wait")
	ok(rec.do({"op": "travel", "to": "greenvale"})["ok"] and not bool(d.undead[0].get("waiting", false)), "out on the road it rejoins")
	ok(rec.do({"op": "travel", "to": "ironford"})["ok"] and bool(d.undead[0].get("waiting", false)), "at Ironford's gate it waits")
	var gold := d.heir.gold
	d.heir.gold = 5   # a purse too light for the toll: refused, nothing taken
	ok(not rec.do({"op": "undead_toll"})["ok"] and d.heir.gold == 5, "a light purse buys no way in")
	d.heir.gold = gold
	ok(not rec.do({"op": "release", "id": 99999})["ok"], "a servant that is not there cannot be released")
	ok(rec.do({"op": "release", "id": int(d.undead[0]["id"])})["ok"] and d.undead.is_empty(), "one that is can")
	ok(GameReplay.OPS.slice(0, 19) == ["rest", "work", "explore", "buy_potion", "found_family", "retire", "train", "travel", "hunt", "legend", "resolve", "clock", "turn", "act", "finish", "choose_heir", "bot_step", "bot_fight", "choose_best"], "the old ops keep their places")
	# (the purse above was set by hand, which no command does: the run that must play back is the second, made only of commands)
	var rec2: GameReplay = null
	for s in range(1, 60):
		var r2 := GameReplay.begin(s, "Mor", "necromancer", GameData.traits_in(["bloodline"])[0], "human", GameSex.MALE, 1)
		r2.do({"op": "hunt", "kind": "hunt"})
		var t2 := 0
		while r2.dynasty.battle != null and not r2.dynasty.battle.is_over() and t2 < 80:
			t2 += 1
			r2.do({"op": "turn"})
		if r2.dynasty.battle == null or r2.dynasty.battle.result != "victory":
			continue
		r2.do({"op": "finish"})
		if GameRaiseDead.choices(r2.dynasty).is_empty():
			continue
		rec2 = r2
		break
	var d2 := rec2.dynasty
	rec2.do({"op": "raise", "foe": int(GameRaiseDead.choices(d2)[0]["foe"])})
	rec2.do({"op": "travel", "to": "greenvale"})
	rec2.do({"op": "hunt", "kind": "hunt"})
	var t3 := 0
	while d2.battle != null and not d2.battle.is_over() and t3 < 80:
		t3 += 1
		rec2.do({"op": "turn"})
	if d2.battle != null:
		rec2.do({"op": "finish"})
	rec2.do({"op": "travel", "to": "ironford"})
	rec2.do({"op": "undead_toll"})   # whether it is afforded or refused, what happened is what plays back
	if not d2.undead.is_empty():
		rec2.do({"op": "undead_wait"})
		rec2.do({"op": "release", "id": int(d2.undead[0]["id"])})
	var text := rec2.to_text()
	var played := GameReplay.play(GameReplay.from_text(text)["replay"])
	ok(played["ok"], "the necromancer's choices play back exactly (%s)" % str(played["error"]))
	if played["ok"]:
		ok(GameReplay.fingerprint(played["dynasty"]) == GameReplay.fingerprint(d2), "to the same dynasty")
	ok(rec2.commands.any(func(c): return c["op"] == "raise"), "and the raise is in the recorded commands")
	# a replay with the raise taken out goes differently, and a hand-made damaged one is refused with a reason
	var cut := rec2.to_dict()
	cut["commands"] = (cut["commands"] as Array).filter(func(c): return c["op"] != "raise")
	var res := GameReplay.play(cut)
	ok(not res["ok"] or GameReplay.fingerprint(res["dynasty"]) != GameReplay.fingerprint(d2), "without the raise the run is another")
	var fresh := GameReplay.begin(3, "Mor", "necromancer", GameData.traits_in(["bloodline"])[0])
	ok(not fresh.do({"op": "raise", "foe": 0})["ok"] and not fresh.do({"op": "undead_toll"})["ok"] and not fresh.do({"op": "release", "id": 1})["ok"], "none of them runs with nothing to raise, pay or release")
	var warrior := GameReplay.begin(3, "Ann", "warrior", GameData.traits_in(["bloodline"])[0])
	warrior.do({"op": "hunt", "kind": "hunt"})
	ok(not warrior.do({"op": "raise", "foe": 0})["ok"], "nor in the middle of a fight")


func test_chronicle() -> void:
	var d := _dyn("greenvale")
	_arrive(d, "ironford")
	var app := GameApp.new()
	app.dynasty = d
	root.add_child(app)
	await process_frame
	var panel := ChroniclePanel.new()
	panel.dynasty = d
	root.add_child(panel)
	await process_frame
	panel._fill_creatures()
	await process_frame
	var pay: Node = panel.find_child("PayGate", true, false)
	ok(pay != null and not (pay as Button).disabled, "the Chronicle offers to pay the gate while the dead wait")
	ok(panel.find_child("Gate_%d" % int(d.undead[0]["id"]), true, false) != null, "and says each waits outside")
	if pay != null:
		(pay as Button).pressed.emit()
		await process_frame
		ok(GameUndeadWelcome.waiting(d).is_empty(), "paying lets them in")
		ok(panel.find_child("PayGate", true, false) == null and panel.find_child("SendOut", true, false) != null, "and Send the dead out takes its place")
	panel.queue_free()
	app.queue_free()
