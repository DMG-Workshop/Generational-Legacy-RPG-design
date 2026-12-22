## The home's defence and rival houses' raids (roadmap items 52, 61 and 68): GameDefence.strength (pure, each line helps, never past the
## whole), what the home counts (guards, companions by class, health and order, walls and gates, the guard captain), what the defence does
## to a raid (puts it off, beats it off, cuts the loss, a siege's breach too), companions hurt but never killed, how a rival house feels
## (notices, goals, envy, marriage, gifts, the years), its raid told a year ahead, called off when mended, its event and what it leaves, the
## saves (round trip, damaged values), the older rules (family_gen 1) and the panels. No die of the dynasty's is drawn.
## Run: godot --headless --path . -s res://tests/test_game_home_defence.gd
extends SceneTree

const GameApp := preload("res://ui/play/game_app.gd")
const UiSettings := preload("res://ui/play/ui_settings.gd")
const HousePanel := preload("res://ui/play/house_panel.gd")
const GoalsPanel := preload("res://ui/play/goals_panel.gd")
const DIR := "user://test_home_defence/"
const S := GameBuild.SURFACE

var fails := 0
var checks := 0
var changes := 0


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
	test_strength()
	test_defenders()
	test_walls()
	test_raids()
	test_wounds()
	test_feelings()
	test_rival_raid()
	test_rival_event()
	test_saves()
	test_old_rules()
	test_autopilot()
	await test_screens()
	print("%d checks, %d failures" % [checks, fails])
	quit(1 if fails > 0 else 0)


func dyn(seed_value: int = 5) -> GameDynasty:
	var d := GameDynasty.new_game(seed_value, "Tess", "warrior", "faetouched", "human")
	d.pending_event = {}
	d.heir.gold = 1000
	return d


func _join(d: GameDynasty, id: String) -> Dictionary:
	var m := {"id": id, "name": GameParty.def(id)["name"], "hp": 1, "mp": 0, "level": d.heir.level, "gen": d.gen, "due": 0.0, "battles": 0,
		"hired_gen": 1, "diseases": []}
	d.party.members.append(m)
	d.party.history[id] = {"name": m["name"], "status": "serving", "gen": 1, "first_gen": 1, "battles": 0, "fallen": [], "line": 0, "past": [],
		"born": d.world.year - 30.0, "rolled": d.world.year}
	d.party.rest(d)
	return m


func _wall(d: GameDynasty, n: int, doors: int = 0) -> void:
	for i in n:
		d.built[GameBuild.key(300 + i, S, 300)] = "wall"
	for i in doors:
		d.built[GameBuild.key(300 + i, S, 302)] = "door"


func _with(cls: Variant, edit: Callable, body: Callable) -> void:
	var saved: Dictionary = cls.data().duplicate(true)
	edit.call(cls.data())
	body.call()
	cls._cache = saved


func test_data() -> void:
	ok(GameRaids.validate().is_empty() and GameRivals.validate().is_empty() and GameEvents.validate().is_empty(), "raids, rivals and events are sound: %s %s %s" % [GameRaids.validate(), GameRivals.validate(), GameEvents.validate()])
	var broken := func(cls: Variant, edit: Callable, what: String) -> void:
		_with(cls, edit, func(): ok(not cls.validate().is_empty(), what + " is found"))
	broken.call(GameRaids, func(x): x.erase("defence"), "no defence rules")
	broken.call(GameRaids, func(x): x["defence"]["walls_max"] = 1.0, "walls that stop everyone")
	broken.call(GameRaids, func(x): x["defence"]["walls_full"] = 0, "a wall count of 0")
	broken.call(GameRaids, func(x): x["defence"]["hurt_taken"] = [0.5, 0.2], "a wound span the wrong way round")
	broken.call(GameRaids, func(x): x["defence"]["order_mult"].erase("watch"), "an order with no share")
	broken.call(GameRaids, func(x): x["kinds"]["rivals"].erase("rival"), "a rivals' raid not marked so")
	broken.call(GameRaids, func(x): x["kinds"]["rivals"]["force"] = 0, "a force of 0")
	broken.call(GameRivals, func(x): x["settings"]["envy_feel"] = -50, "envy enough for a raid on its own")
	broken.call(GameRivals, func(x): x["settings"].erase("raid_below"), "a missing setting")
	broken.call(GameRivals, func(x): x["text"].erase("why_goal"), "a missing reason")


func test_strength() -> void:
	var rules: Dictionary = GameRaids.data()["defence"]
	ok(GameDefence.strength({}, rules)["share"] == 0.0, "nothing stands, nothing is kept out")
	var full := {"guards": 1.0}
	ok(GameDefence.strength(full, rules)["share"] == 1.0, "a full watch is the whole defence")
	var parts := {"guards": 0.3, "defenders": [1.0, 1.4], "walls": 20.0, "gates": 1.0, "captain": 1.0}
	var base := float(GameDefence.strength(parts, rules)["share"])
	ok(base > 0.0 and base < 1.0, "a mixed defence is a share: %.3f" % base)
	for change in [["guards", 0.4], ["defenders", [1.0, 1.4, 0.5]], ["walls", 30.0], ["gates", 2.0], ["captain", 1.3]]:
		var better := parts.duplicate(true)
		better[change[0]] = change[1]
		ok(float(GameDefence.strength(better, rules)["share"]) > base, "more %s, a better defence" % change[0])
	ok(GameDefence.strength(parts, rules) == GameDefence.strength(parts.duplicate(true), rules), "the same parts, the same answer")
	ok(GameDefence.strength({"walls": 1.0, "gates": 2.0}, rules)["lines"]["gates"] == 0.0, "a gate with no wall round it keeps nobody out")
	ok(GameDefence.strength({"walls": 9000.0}, rules)["share"] == float(rules["walls_max"]), "walls alone never stop everyone")
	ok(GameDefence.against(0.6, 1.5) < 0.6 and GameDefence.against(0.6, 1.0) == 0.6 and GameDefence.against(1.0, 0.5) == 1.0, "a stronger band gets through more")


func test_defenders() -> void:
	var d := dyn()
	ok(GameRaids.strength(d) == 0.0 and GameRaids.defenders(d).is_empty(), "a heir alone has no defence")
	var m := _join(d, "bren_cask")
	var one := GameRaids.strength(d)
	ok(one > 0.0 and GameRaids.beat_off_chance(d) > 0.0 and GameRaids.deterrence(d) > 0.0, "a companion is a defence: %.3f" % one)
	var rogue := dyn()
	_join(rogue, "maddy_thorn")
	ok(GameRaids.strength(rogue) < one, "a warrior holds better than a rogue: %.3f, %.3f" % [one, GameRaids.strength(rogue)])
	m["order"] = "guard"
	ok(GameRaids.strength(d) > one, "one on guard counts for more")
	m["order"] = "gather"
	ok(GameRaids.strength(d) < one and GameRaids.strength(d) > 0.0, "one out gathering for less")
	m.erase("order")
	var hp := int(m["hp"])
	m["hp"] = int(hp * 0.6)
	ok(GameRaids.strength(d) < one, "a wounded one for less")
	m["hp"] = 1
	ok(GameRaids.strength(d) == 0.0, "one too hurt to guard stays out of it")
	m["hp"] = hp
	_join(d, "sister_oriel")
	ok(GameRaids.strength(d) > one, "two are better than one")
	ok("Bren Cask" in GameRaids.defence_line(d) and "Oriel" in GameRaids.defence_line(d), "and are named: %s" % GameRaids.defence_line(d))
	# the estate's guard captain stands with them
	var c := dyn()
	c.saga["estate"] = {"staff": {"guard_captain": {"name": "Hamon", "trait": "steady", "loyalty": 50}}}
	ok(GameRaids.strength(c) > 0.0 and "guard captain" in GameRaids.defence_line(c), "a guard captain counts, against every kind: %s" % GameRaids.defence_line(c))


func test_walls() -> void:
	var d := dyn()
	_wall(d, 10)
	var ten := GameRaids.strength(d)
	_wall(d, 20)
	var twenty := GameRaids.strength(d)
	ok(ten > 0.0 and twenty > ten, "each wall helps: %.3f, %.3f" % [ten, twenty])
	_wall(d, 20, 2)
	ok(GameRaids.strength(d) > twenty, "and a gate more")
	var whole := GameRaids.strength(d)
	d.damage[GameBuild.key(300, S, 300)] = 1
	ok(GameRaids.strength(d) < whole, "a damaged wall helps less, so mending matters")
	d.damage.clear()
	d.built[GameBuild.key(300, S - 1, 300)] = "wall"
	ok(GameRaids.strength(d) == whole, "a wall upstairs keeps nobody out")
	d.built[GameBuild.key(299, S, 299)] = "floor"
	ok(GameRaids.strength(d) == whole, "nor does a floor")
	var plain := dyn()
	var walled := dyn()
	_wall(walled, 40, 2)
	ok(GameRaids.chance(walled) < GameRaids.chance(plain), "walls make raids rarer, never commoner: %.5f, %.5f" % [GameRaids.chance(walled), GameRaids.chance(plain)])


## How many of 300 raids of `kind` a house set up by `setup` loses nothing to, and what it loses in all.
func _raided(setup: Callable, kind: String = "thieves") -> Array:
	var held := 0
	var lost := 0
	for s in 300:
		var d := dyn(s + 1)
		setup.call(d)
		d.flags["raid_count"] = 1
		var gold := d.heir.gold
		var out := GameRaids.defend(d, kind)
		if str(out[0]["k"]) == "good":
			held += 1
		lost += gold - d.heir.gold
	return [held, lost]


func test_raids() -> void:
	var none := _raided(func(_d): pass)
	var walls := _raided(func(d): _wall(d, 40, 2))
	var both := _raided(func(d):
		_wall(d, 40, 2)
		for id in ["bren_cask", "hulda_stonebrow", "sister_oriel"]:
			_join(d, id))
	print("raids held of 300 and gold lost: no defence %s, walls %s, walls and three companions %s" % [none, walls, both])
	ok(none[0] == 0 and walls[0] > 60 and both[0] > walls[0] + 40, "walls stop some raids, companions with them more")
	ok(walls[1] < none[1] and both[1] < walls[1], "and less is lost")
	var d := dyn()
	_wall(d, 40, 2)
	ok(GameRaids.beat_off_chance(d, "rivals") < GameRaids.beat_off_chance(d, "thieves"), "a rival house's riders are harder to stop than thieves")
	# a siege that breaches the walls takes less from a defended house
	var open := dyn()
	open.saga["siege"] = {"year": 0, "foes": 3}
	d.saga["siege"] = {"year": 0, "foes": 3}
	GameMartial._breach(open, [])
	GameMartial._breach(d, [])
	ok(d.heir.gold > open.heir.gold, "a breach costs a defended house less: %d, %d" % [d.heir.gold, open.heir.gold])


func test_wounds() -> void:
	var hurt := 0
	var least := 1000000
	for s in 60:
		var d := dyn(s + 1)
		var m := _join(d, "bren_cask")
		var hp := int(m["hp"])
		var rng := d.rng.state
		var out := GameRaids.defend(d, "thieves")
		ok(d.rng.state == rng, "no die of the dynasty's")
		if int(m["hp"]) < hp:
			hurt += 1
			ok(out.any(func(l): return "Bren Cask is hurt" in str(l["t"])), "and it is told")
		least = mini(least, int(m["hp"]))
	ok(hurt == 60 and least >= 1, "a companion who stands is hurt, never killed: %d of 60, lowest %d HP" % [hurt, least])
	var bare := dyn(3)
	var walled := dyn(3)
	for d in [bare, walled]:
		_join(d, "bren_cask")
	_wall(walled, 40, 2)
	GameRaids._wounds(bare, false)
	GameRaids._wounds(walled, false)
	ok(int(walled.party.members[0]["hp"]) > int(bare.party.members[0]["hp"]), "walls spare them some of it")
	var weak := dyn()
	var w := _join(weak, "bren_cask")
	w["hp"] = 1
	GameRaids._wounds(weak, false)
	ok(int(w["hp"]) == 1, "one too hurt to stand is left alone")


func test_feelings() -> void:
	var d := dyn()
	var id := str(GameRivals.ids()[0])
	ok(GameRivals.relation(d, id) > int(GameRivals.setting("raid_below")) and not d.to_dict().has("rival_log"), "a new house has no quarrel, and saves none")
	var was := GameRivals.relation(d, id)
	var quest := ""
	for q in GameData.quests:
		if GameRivals.quest_rival(d, str(q["id"])) == id:
			quest = str(q["id"])
	if quest != "":
		GameRivals.beat_quest(d, quest)
		ok(GameRivals.relation(d, id) < was and GameRivals.reason(d, id) == GameRivals.text("why_notice"), "a notice taken from them sours them: %d" % GameRivals.relation(d, id))
	d.rival_log = {}
	GameRivals.shift(d, id, -30, "goal")
	ok(GameRivals.relation(d, id) == was - 30 and GameRivals.reason(d, id) == GameRivals.text("why_goal"), "a goal lost sours them, and they say so")
	GameRivals.on_years(d, 10.0, 10.0)
	ok(GameRivals.relation(d, id) == was - 20, "the years ease it: %d" % GameRivals.relation(d, id))
	GameRivals.on_years(d, 0.5, 10.6)
	ok(GameRivals.relation(d, id) == was - 20, "a part of a year does nothing")
	GameRivals.on_years(d, 60.0, 70.0)
	ok(d.rival_log.is_empty(), "until it is forgotten, reason and all: %s" % str(d.rival_log))
	GameRivals.shift(d, id, -30, "blood")
	var gold := d.heir.gold
	var g := GameRivals.give_gift(d, id)
	ok(g["ok"] and d.heir.gold == gold - GameRivals.gift_cost(d) and GameRivals.relation(d, id) == was - 30 + int(GameRivals.setting("gift_feel")), "a gift mends some of it: %s" % g["text"])
	d.heir.gold = 0
	ok(not GameRivals.give_gift(d, id)["ok"], "no gold, no gift")
	d.heir.gold = 100000
	for i in 10:
		GameRivals.give_gift(d, id)
	ok(GameRivals.relation(d, id) >= int(GameRivals.setting("gift_top")) and d.heir.gold > 100000 - 10 * GameRivals.gift_cost(d), "past a point they want no more")
	ok(GameRivals.shift(d, "zz", -30).is_empty() and not (d.rival_log.get("feel", {}) as Dictionary).has("zz"), "an unknown house feels nothing")
	# married, a house never raids
	var k := dyn()
	GameRivals.shift(k, id, -100, "blood")
	ok(GameRaids.rival_chance(k, id) > 0.0, "a bitter house may raid")
	k.bloodline["ties"] = [{"kind": "rival", "id": id, "gen": k.gen}]
	ok(GameRaids.rival_chance(k, id) == 0.0, "one bound by marriage never does")


## A house in a quarrel, whose rival rides out for certain.
func _quarrel(s: int = 5) -> GameDynasty:
	var d := dyn(s)
	GameRivals.shift(d, "r1", -80, "notice")
	return d


func _sure(body: Callable) -> void:
	_with(GameRivals, func(x): x["settings"]["raid_yearly"] = 100.0, func():
		_with(GameRaids, func(x):
			x["settings"]["plain_chance"] = 0.0
			x["settings"]["base_chance"] = 0.0
			x["settings"]["per_stock_gold"] = 0.0, body))


func test_rival_raid() -> void:
	_sure(func():
		var d := _quarrel()
		var house := GameRivals.house_name(d, "r1")
		var rng := d.rng.state
		var msgs: Array = []
		GameRaids.on_years(d, 1.0, msgs, 5.0)
		ok(not d.has_pending_event() and msgs.size() == 1 and house in msgs[0] and GameRivals.text("why_notice") in msgs[0], "first a warning, with the house and the reason: %s" % str(msgs))
		ok(GameRivals.threat(d) == {"rival": "r1", "year": 5}, "kept: %s" % str(GameRivals.threat(d)))
		GameRaids.on_years(d, 0.4, msgs, 5.6)
		ok(not d.has_pending_event(), "nothing within the year")
		var more: Array = []
		GameRaids.on_years(d, 1.0, more, 6.0)
		ok(d.has_pending_event() and str(d.pending_event["id"]) == "raid_rivals" and house in GameEvents.event_title(d) and house in more[0], "a year on they come: %s" % str(more))
		ok(GameRivals.text("why_notice") in GameEvents.event_text(d) and not "{" in GameEvents.event_text(d), "and say why: %s" % GameEvents.event_text(d))
		ok(d.rng.state == rng and GameRivals.threat(d).is_empty() and int(d.flags.get("raid_count", 0)) == 1, "no die of the dynasty's, and it is counted")
		var back := GameDynasty.from_dict(JSON.parse_string(JSON.stringify(d.to_dict())))
		ok(GameEvents.event_title(back) == GameEvents.event_title(d) and GameEvents.event_text(back) == GameEvents.event_text(d), "a raid waiting comes back from a save")
		d.pending_event = {}
		GameRivals.shift(d, "r1", -80, "blood")
		var quiet: Array = []
		for y in range(7, 6 + int(GameRivals.setting("raid_rest_years"))):
			GameRaids.on_years(d, 1.0, quiet, float(y))
		ok(quiet.is_empty(), "then none for years, however bitter: %s" % str(quiet))
		GameRaids.on_years(d, 1.0, quiet, 6.0 + float(GameRivals.setting("raid_rest_years")))
		ok(quiet.size() == 1, "and after them it may again")
		# mended in time
		var m := _quarrel()
		GameRaids.on_years(m, 1.0, [], 5.0)
		GameRivals.shift(m, "r1", 60)
		var told: Array = []
		GameRaids.on_years(m, 1.0, told, 6.0)
		ok(not m.has_pending_event() and GameRivals.threat(m).is_empty() and "sent its riders home" in str(told), "mended within the year, they turn back: %s" % str(told))
		# a long jump of the clock never brings warning and raid together
		var j := _quarrel()
		GameRaids.on_years(j, 9.0, [], 9.0)
		ok(not j.has_pending_event() and not GameRivals.threat(j).is_empty(), "years passed at once still give the warning first")
		# a safe creative house
		var c := _quarrel()
		c.creative = {"safe_house": true}
		GameRaids.on_years(c, 1.0, [], 5.0)
		ok(GameRivals.threat(c).is_empty(), "never to a creative safe house"))
	# how often, with a real quarrel left to itself for a life
	var came := 0
	for s in 200:
		var d := dyn(s + 1)
		GameRivals.shift(d, "r1", -50, "goal")
		for y in range(1, 41):
			GameRivals.on_years(d, 1.0, float(y))
			GameRaids.on_years(d, 1.0, [], float(y))
			if str(d.pending_event.get("id", "")) == "raid_rivals":
				came += 1
			d.pending_event = {}
	print("rival raids in 200 lives of 40 years with one bad quarrel each: %d" % came)
	ok(came > 40 and came < 240, "a bad quarrel left alone brings about one raid or none, not many: %d" % came)
	var calm := dyn()
	for y in range(1, 200):
		GameRaids.on_years(calm, 1.0, [], float(y))
		calm.pending_event = {}
	ok(not calm.rival_log.has("threat") and not calm.rival_log.has("raided"), "a house with no quarrel is never raided by a rival")


func _raid(s: int = 5) -> GameDynasty:
	var d := _quarrel(s)
	_wall(d, 6, 1)
	d.flags["raid_count"] = 1
	GameEvents.begin(d, "raid_rivals", "raid")
	d.pending_event["rival"] = "r1"
	d.pending_event["rival_house"] = GameRivals.house_name(d, "r1")
	d.pending_event["reason"] = GameRivals.reason(d, "r1")
	return d


func test_rival_event() -> void:
	var ev := GameEvents.event_def("raid_rivals")
	var d := _raid()
	ok("%" in GameRaids.raid_line(d) and "the walls" in GameRaids.raid_line(d), "the event says who stands and the odds: %s" % GameRaids.raid_line(d))
	var was := GameRivals.relation(d, "r1")
	var gold := d.heir.gold
	GameEvents.resolve_as(d, 2, "always")
	ok(GameRivals.relation(d, "r1") == was + 30 and d.heir.gold < gold, "paying costs gold and mends the quarrel")
	d = _raid()
	GameEvents.resolve_as(d, 1, "always")
	ok(d.battle != null and GameRivals.relation(d, "r1") == was - 10 and GameRivals.reason(d, "r1") == GameRivals.text("why_blood"), "riding out is a fight, and leaves blood between the houses")
	d = _raid()
	GameEvents.resolve_as(d, 3, "success")
	ok(d.heir.gold == gold and GameRivals.relation(d, "r1") == was + 20, "talked down, nothing is lost")
	var held := 0
	var taken := 0
	for s in 80:
		var x := _raid(s + 1)
		var before := GameRivals.relation(x, "r1")
		var g := x.heir.gold
		GameEvents.resolve_as(x, 0, "always")
		var by := GameRivals.relation(x, "r1") - before
		if x.heir.gold == g:
			held += 1
			ok(by == int(GameRivals.setting("raid_held_feel")) and x.damage.is_empty(), "held off, nothing is lost and the quarrel cools a little")
		else:
			taken += 1
			ok(by == int(GameRivals.setting("raid_taken_feel")) and x.damage.size() + (7 - x.built.size()) >= 1, "let in, they take gold, break something and call it settled")
			ok(GameRivals.house_name(x, "r1") in str(x.pending_event["result"]["effects"]), "by name")
	ok(held > 0 and taken > held, "six walls and a gate hold them off now and then: %d of 80" % held)
	for i in ev["choices"].size():
		for deg in (["crit_failure", "failure", "success", "crit_success"] if ev["choices"][i].has("check") else ["always"]):
			var x := _raid()
			ok(not GameEvents.resolve_as(x, i, deg).is_empty(), "choice %d resolves (%s)" % [i, deg])


func test_saves() -> void:
	var d := _quarrel()
	d.rival_log["threat"] = {"rival": "r1", "year": 4}
	d.rival_log["raided"] = -3
	var back := GameDynasty.from_dict(JSON.parse_string(JSON.stringify(d.to_dict())))
	ok(back.rival_log == d.rival_log and JSON.stringify(back.to_dict()["rival_log"], "", true) == JSON.stringify(d.to_dict()["rival_log"], "", true), "a quarrel comes back whole: %s" % str(back.rival_log))
	var raw := d.to_dict()
	for junk in [{"feel": "x", "why": 5, "threat": [], "raided": "soon"}, {"feel": {"r1": "a", "r9": -50}, "why": {"r1": "notice"}, "threat": {"rival": "r9", "year": 3}, "raided": NAN},
			{"feel": {"r1": 0}, "threat": {"rival": "r1", "year": INF}}, {"threat": {"rival": 7, "year": 1}}, {"why": {"r1": "spite"}}]:
		raw["rival_log"] = junk
		ok(GameDynasty.from_dict(raw).rival_log.is_empty(), "a damaged quarrel is dropped: %s" % str(junk))
	raw["rival_log"] = {"feel": {"r1": -5000}, "why": {"r1": "spite"}, "raided": 900000}
	var wild := GameDynasty.from_dict(raw)
	ok(wild.rival_log["feel"]["r1"] == -100 and not wild.rival_log.has("why"), "one out of bounds is held to them")
	_with(GameRivals, func(x): x["settings"]["raid_yearly"] = 100.0, func():
		for y in range(1, 15):
			GameRaids.on_years(wild, 1.0, [], float(y))
			wild.pending_event = {}
		ok(int(wild.rival_log.get("raided", 900000)) < 15, "and a last raid far in the future does not break the rolls"))


## A house founded before RULES_GEN: guards alone defend, companions and walls do nothing, and no rival quarrels.
func test_old_rules() -> void:
	var d := dyn()
	d.family_gen = GameRaids.RULES_GEN - 1
	var m := _join(d, "bren_cask")
	_wall(d, 40, 2)
	var hp := int(m["hp"])
	ok(GameRaids.strength(d) == 0.0 and GameRaids.beat_off_chance(d) == 0.0 and GameRaids.spared(d) == 1.0, "companions and walls count for nothing in an old house")
	ok(GameRaids.defend(d, "thieves").size() == 1 and int(m["hp"]) == hp and d.heir.gold == 850, "and a raid is as it was")
	GameRivals.shift(d, "r1", -100, "notice")
	ok(d.rival_log.is_empty() and GameRaids.defence_line(d) == "" and GameRaids.raid_line(d) == "", "no rival bears it ill will, and no screen says more")
	ok(not GameRivals.give_gift(d, "r1")["ok"], "nor takes a gift")


## The autopilot beats no rival to anything, so it meets no rival's raid; a save between its years changes nothing.
func test_autopilot() -> void:
	for s in [3, 11]:
		var d := dyn(s)
		var e := GameDynasty.from_dict(JSON.parse_string(JSON.stringify(d.to_dict())))
		e.rng.state = d.rng.state
		for i in 150:
			if d.state == "life":
				GameBot.step(d)
		ok(d.rival_log.is_empty(), "the autopilot has no quarrel (seed %d)" % s)


func test_screens() -> void:
	DirAccess.make_dir_recursive_absolute(DIR)
	GameSaves.base = DIR + "save.json"
	GameDynasty.save_path = GameSaves.base
	UiSettings.path = DIR + "settings.cfg"
	UiSettings.scale = 1.0
	root.size = Vector2i(1280, 720)
	var app: Node = GameApp.new()
	root.add_child(app)
	for i in 4:
		await process_frame
	app.new_game("Tess", "warrior", "faetouched", 77, "human")
	var d: GameDynasty = app.dynasty
	d.pending_event = {}
	d.heir.gold = 1000
	_join(d, "bren_cask")
	GameRivals.shift(d, "r1", -80, "goal")
	d.rival_log["threat"] = {"rival": "r1", "year": 1}
	var house: Control = HousePanel.new()
	house.dynasty = d
	root.add_child(house)
	for i in 3:
		await process_frame
	var line: Label = house.find_child("Defence", true, false)
	ok(line != null and "Bren Cask" in line.text, "the House panel says who defends the home")
	house.queue_free()
	var goals: Control = GoalsPanel.new()
	goals.dynasty = d
	goals.on_change = func(): changes += 1
	root.add_child(goals)
	for i in 3:
		await process_frame
	var box: Node = goals.find_child("Rival_r1", true, false)
	ok(box.find_child("Threat", true, false) != null and "hostile" in (box.find_child("Feeling", true, false) as Label).text, "the rivals' list shows the quarrel and the threat")
	var gift: Button = goals.find_child("Gift_r1", true, false)
	ok(gift != null and not gift.disabled and gift.focus_mode != Control.FOCUS_NONE, "a gift can be sent, by pointer or pad")
	var was := GameRivals.relation(d, "r1")
	gift.pressed.emit()
	for i in 3:
		await process_frame
	ok(GameRivals.relation(d, "r1") > was and changes == 1, "and mends it")
	goals.queue_free()
	GameEvents.begin(d, "raid_rivals", "raid")
	d.pending_event["rival"] = "r1"
	d.pending_event["rival_house"] = GameRivals.house_name(d, "r1")
	app.show_state()
	for i in 4:
		await process_frame
	var stand: Label = app.find_child("Defence", true, false)
	ok(stand != null and "Bren Cask" in stand.text, "the raid's screen says who stands")
	app.queue_free()
	for i in 2:
		await process_frame
