## The kingdom's sixth stage, the Crown (GameCrown, the Kingdom panel's section, the coronation): what it asks for and that it pays once, one
## law a generation and what each does, governors who are grown and of the family, oaths, the trial of the realm at a death (told before the
## choice, at most one town, never the capital or the last, always mendable), older laws kept until the new are adopted, saves, the money of
## the largest realm, and a line of sixty generations.
## Run: godot --headless --path . -s res://tests/test_game_crown.gd
extends SceneTree

const KingdomPanel := preload("res://ui/play/kingdom_panel.gd")
const SuccessionScreen := preload("res://ui/play/succession_screen.gd")
const CoronationScene := preload("res://ui/play/coronation_scene.gd")
const PhotoArt := preload("res://ui/play/photo_art.gd")
const UiSettings := preload("res://ui/play/ui_settings.gd")
const Drama := preload("res://core/game/game_family_drama.gd")
const TOWNS := ["ironford", "hearthmere", "brinehaven"]
const ALLY := "kingshold"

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
	GameDynasty.save_path = "user://test_crown.json"
	UiSettings.path = "user://test_crown_settings.cfg"
	for t in ["test_data", "test_raise", "test_deeds", "test_once", "test_laws_do", "test_slow_works", "test_law_change", "test_governors", "test_governor_leaves", "test_fealty", "test_kingshold", "test_trial",
			"test_trial_limits", "test_twenty", "test_mend", "test_not_mended", "test_young", "test_small", "test_leaving", "test_adopt", "test_none", "test_dice", "test_save", "test_damaged", "test_told",
			"test_map", "test_money", "test_budget", "test_line"]:
		call(t)
	await test_panel()
	await test_choosing()
	await test_scene()
	print("crown tests: %d checks, %d failures" % [checks, fails])
	quit(1 if fails > 0 else 0)


func _entry(id: String, homes: int = 10) -> Dictionary:
	var a := GameWorldGen.anchor(id)
	return {"id": id, "kind": "town", "name": str(GameWorld.place(id)["name"]), "x": int(a["x"]), "z": int(a["z"]), "arch": id, "since": 0, "paid": 3000, "homes": homes, "order": 60, "low": 0, "tax": "fair", "share": 0, "chest": 0, "feast": -1}


func _far(i: int, homes: int = 10) -> Dictionary:
	return _entry("hearthmere", homes).merged({"id": "far:%d:3:town:0" % (i + 2), "name": "Far %d" % i, "x": 3000 + i * 400, "z": 2000}, true)


## A house that holds three towns, with Kingshold its ally and a goal of ruling behind it.
func _house(gold: int = 100000, seed_value: int = 7) -> GameDynasty:
	var d := GameDynasty.new_game(seed_value, "Tess", "warrior", "faetouched", "human")
	_realm(d)
	d.heir.gold = gold
	d.heir.age = 30.0
	d.world.year = 40.0
	return d


func _realm(d: GameDynasty) -> void:
	d.pending_event = {}
	for id in TOWNS + [ALLY]:
		d.world.visit(id)
	d.world.location = "hearthmere"
	d.kingdom_gen = GameKingdom.CURRENT
	d.kingdom = {"holdings": TOWNS.map(func(t): return _entry(t))}
	_ally(d, ALLY)
	d.house_goals["done"] = {"rule_ironford": {"gen": 1, "year": 1, "heir": "Tess", "mult": 1.0}}


func _ally(d: GameDynasty, id: String, bond: int = 90) -> Dictionary:
	var p := GameLeague._open(d, id)
	p.merge({"bond": bond, "kind": "ally", "since": 0, "seen": GameKingdom._year(d)}, true)
	return p


func _crowned(gold: int = 100000, law: String = "roads") -> GameDynasty:
	var d := _house(gold + 5000)
	GameCrown.raise(d, "Northmark", "ironford", law)
	return d


## A crowned house whose heir has at least `kids` grown children at home.
func _family(kids: int = 2, years: int = 25, from_seed: int = 1) -> GameDynasty:
	for s in range(from_seed, from_seed + 400):
		var d := GameDynasty.new_game(s, "Tess", "warrior", "faetouched", "human")
		d.pending_event = {}
		d.heir.age = maxf(d.heir.age, d.heir.family_min_age())
		d.heir.gold = 100000
		d.found_family(0)
		Drama.begin(d)
		if d.state != "life" or d.heir.children.size() < kids:
			continue
		d.world.year += float(years)
		d.heir.age += float(years)
		_realm(d)
		GameCrown.raise(d, "Northmark", "ironford", "roads")
		return d
	return null


func _years(d: GameDynasty, n: float) -> Array:
	var msgs: Array = []
	d.world.year += n
	GameKingdom.on_years(d, n, msgs)
	return msgs


func _has(list: Array, words: String) -> bool:
	return list.any(func(m): return str(m).contains(words))


func _reload(d: GameDynasty) -> GameDynasty:
	return GameDynasty.from_dict(JSON.parse_string(JSON.stringify(d.to_save())))


func _child_key(c: GameHeir) -> String:
	return "%d:0:" % c.id


## What the succession screen does, in its order.
func _choose(d: GameDynasty, i: int, bond: bool = true) -> Array:
	GameGrudges.note_passed_over(d, i)
	GameKin.note_siblings(d, i, bond)
	GameKin.note_regency(d, d.candidates[i])
	return d.choose_heir(i)


# ---------------------------------------------------------------- the crown

func test_data() -> void:
	ok(GameCrown.validate().is_empty(), "the data is sound: %s" % str(GameCrown.validate()))
	var good: Dictionary = GameCrown.data()
	for path in [["trial", "years", 1], ["trial", "visit_order", 90], ["trial", "grudge", 0.0], ["raise", "echo", 0.9], ["raise", "towns", 1], ["few", "years", 1], ["fealty", "max", 9], ["fealty", "bond", 20]]:
		var bad := good.duplicate(true)
		bad[path[0]][path[1]] = path[2]
		GameCrown._cache = bad
		ok(not GameCrown.validate().is_empty(), "%s.%s = %s is a problem" % path)
	for change in [{"dues": 1.5}, {"share": 40}, {"attack": 5}, {"rest": 60}, {"works": -1}, {"name": ""}]:
		var bad := good.duplicate(true)
		bad["laws"][0].merge(change, true)
		GameCrown._cache = bad
		ok(not GameCrown.validate().is_empty(), "a law with %s is a problem" % str(change))
	GameCrown._cache = good


func test_raise() -> void:
	var d := _house(4999)
	ok(GameCrown.gold(d) == 5000 and not GameCrown.raise(d, "Northmark", "ironford", "roads")["ok"], "it costs 5,000 gold")
	d.heir.gold = 6000
	var h := GameKingdom.holding(d, "ironford")
	h["order"] = 49
	ok(not GameCrown.raise(d, "Northmark", "ironford", "roads")["ok"] and not GameCrown.needs(d)[0]["ok"], "three towns must be calm")
	h["order"] = 50
	GameLeague.pact(d, ALLY)["kind"] = "trade"
	ok(not GameCrown.raise(d, "Northmark", "ironford", "roads")["ok"] and not GameCrown.needs(d)[1]["ok"], "one ally must stand by it")
	GameLeague.pact(d, ALLY)["kind"] = "ally"
	for bad in [["", "ironford", "roads"], ["  \n", "ironford", "roads"], ["Northmark", "kingshold", "roads"], ["Northmark", "", "roads"], ["Northmark", "ironford", "none"]]:
		ok(not GameCrown.raise(d, bad[0], bad[1], bad[2])["ok"], "%s raises nothing" % str(bad))
	d.heir.age = 16.0
	ok(not GameCrown.raise(d, "Northmark", "ironford", "roads")["ok"], "nor does an heir who is not grown")
	d.heir.age = 30.0
	ok(not d.kingdom.has("crown") and d.heir.gold == 6000, "and nothing was taken for any of it")
	var res := GameCrown.raise(d, "  Northmark\n", "ironford", "roads")
	ok(res["ok"] and d.heir.gold == 1000 and GameCrown.crowned(d) and GameCrown.name_of(d) == "Northmark" and GameCrown.capital(d) == "ironford", "then the crown is raised: %s" % str(res))
	ok(d.kingdom["crown"].keys() == ["name", "capital", "law", "since", "law_gen", "raised"], "written in a fixed order, what is blank left out")
	ok(d.kingdom.keys() == ["holdings", "pacts", "crown"], "in its place in the kingdom")
	ok(not GameCrown.raise(d, "Other", "ironford", "roads")["ok"], "there is one crown")
	ok(GameTitles.update(d).has("crowned_house") and GameTitles.def("crowned_house").get("perk", {}).is_empty(), "the house has its title, and it fights no better for it")
	ok(GameHouseGoals.need_progress(d, {}, {"what": "count", "count": "crown", "goal": 1})["share"] == 1.0 and GameHouseGoals.need_progress(d, {}, {"what": "count", "count": "holdings", "goal": 3})["share"] == 1.0, "and the goal of founding a kingdom is reached")
	ok(GameHall.timeline(d).any(func(l): return l["kind"] == "crown" and l["gen"] == d.gen), "the family's timeline tells it")


func test_deeds() -> void:
	var d := _house()
	d.house_goals = {}
	ok(not GameCrown.deed(d) and not GameCrown.raise(d, "Northmark", "ironford", "roads")["ok"], "a crown needs a great deed")
	GameWatch._put_threat(d, "ironford", "bandits", "", 100, 38, 40, 40)
	GameWatch._held(d, GameKingdom.holding(d, "ironford"), "held")
	ok(not GameCrown.deed(d), "a watch that beats a host is not the heir's deed")
	GameWatch._put_threat(d, "ironford", "bandits", "", 100, 38, 40, 40)
	GameWatch._held(d, GameKingdom.holding(d, "ironford"), "led")
	ok(GameCrown.deed(d) and _reload(d).kingdom["crown"] == {"led": 1}, "one the heir led is, and is remembered")
	ok(not GameCrown.crowned(d) and GameKingdom.holdings(d).all(func(h): return GameKingdom.watched(d, h) == (GameKingdom.holdings(d).find(h) < GameKingdom.watches(d))), "with no more than that")
	d.kingdom["crown"] = {}
	d.kingdom_gen = 3
	GameCrown.note_led(d)
	ok(d.kingdom["crown"].is_empty(), "older laws remember none of it")


func test_once() -> void:
	var d := _crowned(1000000)
	var glory := float(d.echo_total("glory"))
	ok(is_equal_approx(glory, 0.15), "its glory is an echo of 0.15 (%s)" % glory)
	for i in 5:
		var gold := d.heir.gold
		var xp := d.heir.xp
		ok(GameCrown.lay_down(d)["ok"] and not GameCrown.crowned(d) and d.heir.gold == gold, "laid aside, it returns nothing")
		ok(d.kingdom["crown"] == {"raised": 1}, "and leaves only that it was worn")
		ok(GameCrown.raise(d, "Northmark", "ironford", "roads")["ok"] and d.heir.gold == gold - 5000 and d.heir.xp == xp and is_equal_approx(float(d.echo_total("glory")), glory), "raised again it costs as much and gives nothing more")
	GameTitles.update(d)
	GameCrown.lay_down(d)
	ok(d.house_titles.count("crowned_house") == 1 and GameTitles.update(d).is_empty(), "the title was earned once")


func test_laws_do() -> void:
	var free := _house()
	var h := GameKingdom.holding(free, "ironford")
	h["homes"] = 40
	GameWatch._write(h, {"n": 10, "grade": 1})
	var dues := GameKingdom.own_dues(free, h)
	var wages := GameWatch.wages(free, h)
	for law in ["roads", "walls", "purse"]:
		var d := _crowned(100000, law)
		var t := GameKingdom.holding(d, "ironford")
		t["homes"] = 40
		GameWatch._write(t, {"n": 10, "grade": 1})
		ok(GameKingdom.own_dues(d, t) == (roundi(dues * 0.95) if law == "roads" else dues), "%s: dues %d" % [law, GameKingdom.own_dues(d, t)])
		ok(GameWatch.wages(d, t) == (roundi(wages * 0.8) if law == "walls" else wages), "%s: wages %d" % [law, GameWatch.wages(d, t)])
		ok(GameCrown.settlers(d) == (10 if law == "roads" else 0) and GameCrown.works_years(d, 2) == (3 if law == "walls" else 2) and GameCrown.works_years(d, 0) == 0, "%s: settlers and works" % law)
		t["order"] = 60
		ok(GameKingdom.order_after(d, t) == (62 if law == "purse" else 60), "%s: order goes to %d" % [law, GameKingdom.order_after(d, t)])
		ok(GameKingdom.set_share(d, "ironford", 50)["ok"] == (law != "purse") and GameKingdom.set_share(d, "ironford", 25)["ok"], "%s: the house's share" % law)
		t["share"] = 50
		var gold := d.heir.gold
		var left := GameKingdom.dues(d, t) - GameKingdom.reeve_of(d, t) - GameWatch.wages(d, t)
		_years(d, 1.0)
		ok(d.heir.gold - gold == left * (25 if law == "purse" else 50) / 100, "%s: a share set before the law is held to it (%d of %d)" % [law, d.heir.gold - gold, left])
		ok(not GameCrown.law_about(law).contains("{"), GameCrown.law_about(law))
	ok(GameCrown.works_years(free, 3) == 3 and GameCrown.settlers(free) == 0 and GameCrown.dues_mult(free) == 1.0, "without a crown nothing changes")
	var place := {"tax": "fair", "order": 60, "site": {"road": 0}}
	ok(GameSettle.chance(place, 10) == GameSettle.chance(place) + 10 and GameSettle.chance_parts(place, 10).has(["law", 10]), "settlers come more readily by open roads")


## Strong Walls: a work begun under it takes its years and a fifth, counted up; one under way keeps its day; a town held back begins none.
func test_slow_works() -> void:
	for law in ["roads", "walls"]:
		var d := _crowned(100000, law)
		for m in ["oak", "stone"]:
			GameCraft.add_material(d, m, 500)
		for w in GameWorks.data()["works"]:
			if "town" not in w["for"]:
				continue
			var h := GameKingdom.holding(d, "ironford")
			h.erase("works")
			h["chest"] = 100000
			var res := GameWorks.start(d, "ironford", str(w["id"]))
			ok(res["ok"], "%s can be begun: %s" % [w["id"], res["message"]])
			if not res["ok"]:
				continue
			ok(int(h["works"]["doing"]["year"]) - (GameSettle.done_year(d) - 1) == int(w["years"]) + (1 if law == "walls" else 0), "%s: the %s takes %d years" % [law, w["id"], int(h["works"]["doing"]["year"]) - GameSettle.done_year(d) + 1])
		var due := int(GameKingdom.holding(d, "ironford")["works"]["doing"]["year"])
		d.gen += 1
		GameCrown.set_law(d, "purse")
		ok(int(GameKingdom.holding(d, "ironford")["works"]["doing"]["year"]) == due, "%s: what is begun keeps its day" % law)
		GameCrown._write(d, {"back": {"town": "ironford", "name": "Bram", "since": 40, "tried": -1}, "capital": "hearthmere"})
		ok(not GameWorks.stop(d, "ironford")["ok"] and GameWorks.work_error(d, "ironford", "well").contains("Bram"), "%s: whoever holds a town back begins and stops nothing for the heir" % law)


func test_law_change() -> void:
	var d := _crowned()
	ok(not GameCrown.set_law(d, "walls")["ok"] and not GameCrown.set_law(d, "roads")["ok"], "the first law stands for a generation")
	d.gen += 1
	ok(not GameCrown.set_law(d, "none")["ok"] and GameCrown.set_law(d, "walls")["ok"] and GameCrown.law(d)["id"] == "walls", "the next heir may change it")
	ok(not GameCrown.set_law(d, "purse")["ok"], "once")


# ---------------------------------------------------------------- governors

func test_governors() -> void:
	var d := _family(2, 10)
	ok(GameCrown.relatives(d).is_empty(), "a child governs nothing")
	for c in d.heir.children:
		ok(not GameCrown.appoint(d, "hearthmere", _child_key(c))["ok"], "whoever asks")
	d = _family(2, 25)
	var a: GameHeir = d.heir.children[0]
	var b: GameHeir = d.heir.children[1]
	ok(GameCrown.relatives(d).size() == d.heir.children.size(), "grown, they may")
	ok(not GameCrown.appoint(d, "kingshold", _child_key(a))["ok"] and not GameCrown.appoint(d, "hearthmere", "99:0:")["ok"], "only a town of the house's, and only one of the family")
	var h := GameKingdom.holding(d, "brinehaven")
	ok(not GameKingdom.watched(d, h), "the heir can watch over two")
	ok(GameCrown.appoint(d, "hearthmere", _child_key(a))["ok"] and GameKingdom.watched(d, h), "a town with a governor leaves the heir's eye for another")
	ok(not GameCrown.appoint(d, "brinehaven", _child_key(a))["ok"], "one town each")
	h = GameKingdom.holding(d, "hearthmere")
	h["order"] = 60
	ok(GameKingdom.order_after(d, h) == 61, "order grows under them")
	ok(GameCrown.appoint(d, "hearthmere", _child_key(b))["ok"] and GameCrown.governors(d).size() == 1 and GameCrown.governor(d, "hearthmere")["name"] == b.full_name(), "one governor to a town")
	ok(GameCrown.appoint(d, "hearthmere", "")["ok"] and GameCrown.governors(d).is_empty(), "who can be called home")
	GameWatch._write(h, {"taken": GameKingdom._year(d)})
	ok(not GameCrown.appoint(d, "hearthmere", _child_key(a))["ok"], "no town a host holds")
	# those who stand by the house
	d = _crowned()
	d.bloodline["kin"] = [{"name": "Bram Ashdown", "race_id": "human", "class_id": "warrior", "gen": 1, "role": "helper"}, {"name": "Wil Ashdown", "race_id": "human", "class_id": "warrior", "gen": 1, "role": "wanderer"}]
	ok(GameCrown.relatives(d).map(func(r): return r["name"]) == ["Bram Ashdown"], "a brother or sister who stands by the heir, not one who wanders")
	d.kingdom["crown"]["young"] = [{"name": "Bram Ashdown", "year": 45}]
	ok(GameCrown.relatives(d).is_empty(), "nor one the crown knows for a child")
	d.world.year = 45.0
	ok(GameCrown.relatives(d).size() == 1, "until they are grown")
	d.heir.age = 16.0
	ok(GameCrown.relatives(d).is_empty(), "and none is older than the heir")


func test_governor_leaves() -> void:
	for how in ["wed", "gone", "dead", "town"]:
		var d := _family(3, 25)
		var a: GameHeir = d.heir.children[0]
		GameCrown.appoint(d, "hearthmere", _child_key(a))
		match how:
			"wed", "gone":
				Drama._add(d, "gone", {"id": a.id, "why": "wed" if how == "wed" else "left", "house": "r1"})
			"dead":
				d.heir.children.erase(a)
			"town":
				GameKingdom._leave(d, "hearthmere")
		ok(GameCrown.governor(d, "hearthmere").is_empty() and not GameCrown.governed(d, "hearthmere"), "%s: they govern no more at once" % how)
		var told := _years(d, 1.0)
		ok(GameCrown.governors(d).is_empty() and _has(told, a.full_name()) == (how != "town"), "%s: the post is free and it is told: %s" % [how, str(told)])
		ok(_reload(d).kingdom == JSON.parse_string(JSON.stringify(d.kingdom)) or JSON.stringify(_reload(d).kingdom) == JSON.stringify(d.kingdom), "%s: and saved" % how)


# ---------------------------------------------------------------- oaths

func test_fealty() -> void:
	var d := _house(200000)
	d.kingdom["holdings"] = [_entry("ironford"), _far(0), _far(1)]
	GameCrown.raise(d, "Northmark", "ironford", "roads")
	var p := _ally(d, "brinehaven", 85)
	for y in 9:
		p["bond"] = 85
		p["seen"] = GameKingdom._year(d)
		_years(d, 1.0)
		d.pending_event = {}
		GameWatch._put_threat(d, "", "", "", 0, -1, -1, GameKingdom._year(d))
	ok(GameCrown.near(d, "brinehaven") >= 8 and not GameCrown.swear(d, "brinehaven")["ok"], "an ally does not swear before ten years at 85 bond")
	p["bond"] = 84
	_years(d, 1.0)
	ok(GameCrown.near(d, "brinehaven") == 0, "and the years begin again when the bond sinks")
	d.pending_event = {}
	d.kingdom["crown"]["near"] = [{"id": "brinehaven", "n": 10}]
	var h := GameKingdom.holding(d, "ironford")
	var dues := GameKingdom.dues(d, h)
	ok(GameCrown.swear(d, "brinehaven")["ok"] and GameCrown.sworn(d) == ["brinehaven"] and GameKingdom.dues(d, h) == dues + 40, "then it does, and pays 40 a year where the capital's dues are")
	ok(GameKingdom.dues(d, GameKingdom.holdings(d)[1]) == GameKingdom.own_dues(d, GameKingdom.holdings(d)[1]) + GameLeague.trade_gold(d, GameKingdom.holdings(d)[1], GameKingdom.own_dues(d, GameKingdom.holdings(d)[1])), "and nowhere else")
	ok(not GameKingdom.holds(d, "brinehaven") and GameLeague.pact(d, "brinehaven")["kind"] == "ally" and GameKingdom.holdings(d).size() == 3, "it rules itself, stays an ally, and takes no place among the towns")
	ok(not GameCrown.swear(d, "brinehaven")["ok"], "once")
	p["kind"] = "broken"
	p["until"] = 90
	ok(GameCrown.sworn(d).is_empty() and GameKingdom.dues(d, h) <= dues, "with the alliance the oath is over")
	ok(_has(_years(d, 1.0), "oath") and not d.kingdom["crown"].has("sworn"), "and it is told")
	d.pending_event = {}
	# at most four
	for i in 5:
		GameKingdom._put(d, "pacts", GameLeague.pacts(d) + [{"id": "far:%d:9:town:0" % i, "name": "Sworn %d" % i, "x": 5000, "z": 3000 + i * 300, "arch": "hearthmere"}.merged(GameLeague.BLANK.merged({"kind": "ally", "bond": 90}, true))])
		d.kingdom["crown"]["near"] = [{"id": "far:%d:9:town:0" % i, "n": 10}]
		ok(GameCrown.swear(d, "far:%d:9:town:0" % i)["ok"] == (i < 4), "oath %d" % i)


func test_kingshold() -> void:
	var d := _crowned()
	d.kingdom["crown"]["near"] = [{"id": ALLY, "n": 10}]
	ok(not GameCrown.swear(d, ALLY)["ok"] and GameCrown.swear_error(d, ALLY).contains("Kingshold"), "Kingshold asks what the Noble Houses think: %s" % GameCrown.swear_error(d, ALLY))
	for i in 40:
		if not GameFactions.at_least(d, "noble_houses", "honoured"):
			GameSaga._deed(d, "noble_houses", 40.0, "test")
	ok(GameCrown.rank_met(d, ALLY) and GameCrown.swear(d, ALLY)["ok"] and _has(d.journal, "no higher seat"), "honoured by them, the house has its oath")
	var u := _house()
	GameCrown._write(u, {"near": [{"id": ALLY, "n": 10}]})
	ok(not GameCrown.swear(u, ALLY)["ok"], "no town swears to a house with no crown")


# ---------------------------------------------------------------- the trial

## A death that leaves a child who governs Hearthmere and would hold it back if another were chosen: [the house, whom to choose, the rebel].
func _rebellion(from_seed: int = 1, tries: int = 400) -> Array:
	var s := from_seed
	while s < from_seed + tries:
		var d := _family(2, 25, s)
		s = d.seed_value + 1
		for c in d.heir.children:
			if d.heir.children.find(c) < 2:
				GameCrown.appoint(d, ["hearthmere", "brinehaven"][d.heir.children.find(c)], _child_key(c))
		d._die("old age")
		if d.state != "succession":
			continue
		for i in d.candidates.size():
			for r in GameCrown.trial(d, i):
				if r["how"] == "back":
					return [d, i, r]
	return []


func test_trial() -> void:
	var seen := {}
	for n in 25:
		var d := _family(3, 25, 1 + n * 12)
		for i in 2:
			GameCrown.appoint(d, ["hearthmere", "brinehaven"][i], _child_key(d.heir.children[i]))
		d._die("old age")
		var i := n % d.candidates.size()
		var before := JSON.stringify(d.to_save())
		var told := GameCrown.trial(d, i)
		var said := GameCrown.foretell(d, i)
		ok(JSON.stringify(d.to_save()) == before and JSON.stringify(GameCrown.trial(d, i)) == JSON.stringify(told), "asking changes nothing, and gives the same twice")
		ok(told.size() == 2 and told.filter(func(r): return r["how"] == "back").size() <= 1, "each governor has an answer, and one at most holds a town back")
		ok(said.size() >= 2 and bool(said[0]["bad"]) == told.any(func(r): return r["how"] == "back"), "whoever would is named first")
		var gold := GameKingdom.holdings(d).map(func(h): return h["chest"])
		_choose(d, i)
		for r in told:
			seen[r["how"]] = true
			var town := str(r["town"])
			match str(r["how"]):
				"back":
					ok(GameCrown.back(d)["town"] == town and GameCrown.back(d)["name"] == r["name"] and _has(d.journal, "holds"), "what was told is what happens")
				"stays":
					ok(GameCrown.governor(d, town).get("name", "") == r["name"] and int(GameCrown.governor(d, town)["id"]) == 0, "who kneels keeps the town, now as the heir's kin")
				_:
					ok(GameCrown.governor(d, town).is_empty() and not GameCrown.is_back(d, town), "who leaves, leaves")
		ok(GameCrown.back(d).is_empty() == not told.any(func(r): return r["how"] == "back"), "nothing is held back that was not told")
		ok(GameKingdom.holdings(d).size() == 3 and GameKingdom.holdings(d).map(func(h): return h["chest"]) == gold and GameKingdom.holdings(d).all(func(h): return int(h["order"]) == 50), "every town passes whole, ten order less")
	ok(seen.has("stays") and seen.has("back") and seen.has("leaves") and seen.has("heir"), "all of it was met: %s" % str(seen.keys()))


func test_trial_limits() -> void:
	var found := _rebellion()
	ok(not found.is_empty(), "a governor passed over may hold a town back")
	var d: GameDynasty = found[0]
	var i: int = found[1]
	var town := str(found[2]["town"])
	var name := str(found[2]["name"])
	var raw := JSON.stringify(d.to_save())
	var how := func(change: Callable) -> bool:   # whether that one still would, once something is different
		var e := GameDynasty.from_dict(JSON.parse_string(raw))
		change.call(e)
		return GameCrown.trial(e, i).any(func(r): return r["how"] == "back" and r["name"] == name)
	ok(how.call(func(_e): pass), "(after a reload as before)")
	ok(not how.call(func(e): e.kingdom["crown"]["capital"] = town), "never the capital")
	ok(not how.call(func(e): e.kingdom["holdings"] = [GameKingdom.holding(e, town)]), "never the last town")
	ok(not how.call(func(e): GameWatch._write(GameKingdom.holding(e, town), {"taken": GameKingdom._year(e)})), "never one a host holds")
	ok(not how.call(func(e): GameWatch._put_threat(e, town, "bandits", "", 100, GameKingdom._year(e), -1, -1)), "nor one a host is marching on")
	ok(not how.call(func(e): e.kingdom["crown"]["back"] = {"town": "brinehaven" if town != "brinehaven" else "hearthmere", "name": "X", "since": 1, "tried": -1}), "nor while another is held back")
	ok(not how.call(func(e):
		for t in TOWNS:
			if t != town:
				GameWatch._write(GameKingdom.holding(e, t), {"taken": GameKingdom._year(e)})), "nor the last that obeys the house")
	ok(not how.call(func(e): GameCrown._lay(e)), "nor in a house that wears no crown")
	var e := GameDynasty.from_dict(JSON.parse_string(raw))
	e.choose_heir(i)
	ok(GameCrown.back(e)["town"] == town and GameCrown.governors(e).is_empty(), "with nobody noted as standing by, the rest go home")
	# held back, no host goes there
	for y in 60:
		e.kingdom["crown"]["back"]["since"] = GameKingdom._year(e) + 1
		e.heir.age = 30.0
		for h in GameKingdom.holdings(e):
			h["order"] = 60
		_years(e, 1.0)
		ok(not GameWatch.threatened(e, town) and not GameWatch.occupied(GameKingdom.holding(e, town)), "no host in year %d" % y)
		e.pending_event = {}
		if not GameWatch.threat(e).is_empty():
			GameWatch._put_threat(e, "", "", "", 0, -1, -1, GameKingdom._year(e))


## One line of twenty heirs, the most aggrieved always passed over.
func test_twenty() -> void:
	var d := _family(2, 25, 40)
	var held := 0
	for n in 20:
		for i in mini(2, d.heir.children.size()):
			for r in GameCrown.free_relatives(d):
				if r["id"] == d.heir.children[i].id:
					GameCrown.appoint(d, ["hearthmere", "brinehaven"][i], r["key"])
		d._die("old age")
		if d.state != "succession":
			break
		var pick := 0
		for i in d.candidates.size():
			if GameCrown.trial(d, i).any(func(r): return r["how"] == "back"):
				pick = i
		_choose(d, pick)
		var b := GameCrown.back(d)
		ok(GameKingdom.holdings(d).size() == 3 and str(b.get("town", "")) != GameCrown.capital(d), "succession %d: no town is lost, the capital is safe" % n)
		if not b.is_empty():
			held += 1
			ok(GameKingdom.holdings(d).filter(func(h): return not GameKingdom.rules(d, str(h["id"]))).size() == 1, "one town, not two")
			d.heir.gold = 100000
			d.heir.age = 30.0
			ok(GameCrown.pay_error(d) == "" and GameCrown.fight_error(d) == "", "and it can be mended")
			GameCrown.pay(d)
		ok(GameCrown.back(d).is_empty() and GameKingdom.holdings(d).all(func(h): return GameKingdom.rules(d, str(h["id"]))), "mended, all are the house's")
		for h in GameKingdom.holdings(d):
			h["order"] = 60
		d.pending_event = {}
		d.battle = null
		d.heir.age = maxf(d.heir.age, d.heir.family_min_age())
		if d.can_found_family():
			d.found_family(0)
			Drama.begin(d)
		d.world.year += 25.0
		d.heir.age += 25.0
		d.pending_event = {}
	ok(d.gen == 21 and held >= 3, "twenty heirs, and %d times a town was held back" % held)


func test_mend() -> void:
	for how in ["visit", "peace", "pay", "fight", "lose"]:
		var found := _rebellion(30)
		var d: GameDynasty = found[0]
		var name := str(found[2]["name"])
		var town := str(found[2]["town"])
		_choose(d, found[1])
		d.heir.age = 30.0
		d.heir.gold = 5000
		d.pending_event = {}
		var h := GameKingdom.holding(d, town)
		h["share"] = 50
		ok(not GameKingdom.rules(d, town) and GameKingdom.shut_error(d, h).contains(name) and not GameKingdom.set_tax(d, town, "high")["ok"] and not GameKingdom.give_up(d, town)["ok"], "it takes no orders from the heir")
		ok(not GameCrown.lay_down(d)["ok"], "and the crown cannot be laid aside to be rid of it")
		var gold := d.heir.gold
		var chest := int(h["chest"])
		_years(d, 1.0)
		ok(d.heir.gold == gold and int(h["chest"]) > chest, "it sends the house nothing, and keeps its own chest")
		d.pending_event = {}
		var back := _reload(d)
		ok(JSON.stringify(back.kingdom) == JSON.stringify(d.kingdom), "saved to the byte")
		match how:
			"visit":
				h["order"] = 49
				ok(not GameCrown.visit(d)["ok"], "nobody listens in a restless town")
				h["order"] = 50
				var res := GameCrown.visit(d)
				ok(res["ok"] and GameCrown.governor(d, town).get("name", "") == name and not d.rivals.any(func(r): return r["name"] == name), "in a calm one they kneel, and govern it: %s" % str(res))
			"peace":   # peace was made in the Family Hall first: the visit wins the town, and does not claim a governor nobody has
				h["order"] = 50
				for i in range(d.rivals.size() - 1, -1, -1):
					if d.rivals[i]["name"] == name:
						ok(GameGrudges.make_peace(d, i)["ok"], "peace is made with them")
				var res := GameCrown.visit(d)
				ok(res["ok"] and GameCrown.governor(d, town).is_empty() and not str(res["message"]).contains("governs"), "the town comes home with no governor, and the words say so: %s" % str(res))
			"pay":
				ok(GameCrown.pay(d)["ok"] and d.heir.gold < gold and GameCrown.governor(d, town).is_empty() and not d.rivals.any(func(r): return r["name"] == name), "for gold they leave, and the quarrel is over")
			_:
				var age := d.heir.age
				ok(GameCrown.fight(d)["ok"] and d.battle != null and d.kingdom["fight"] == {"id": town, "for": "back"} and d.heir.age >= age, "or it is fought for")
				ok(_reload(d).kingdom.get("fight", {}) == d.kingdom["fight"] or _reload(d).battle == null, "a fight that is saved with what it is for")
				var msgs: Array = []
				h["order"] = 60
				GameKingdom.after_fight(d, "victory" if how == "fight" else "defeat", msgs)
				d.battle = null
				ok(msgs.size() == 1 and not d.kingdom.has("fight"), "and settled: %s" % str(msgs))
				if how == "lose":
					ok(GameCrown.is_back(d, town) and GameCrown.fight_error(d) != "" and GameCrown.pay_error(d) == "", "lost, it can be tried next year, and the other ways stay open")
					d.world.year += 1.0
					ok(GameCrown.fight_error(d) == "", "next year it can")
					continue
				ok(int(h["order"]) == 50, "won, the town is ten order less sure")
		ok(GameKingdom.rules(d, town) and GameCrown.back(d).is_empty() and GameKingdom.set_tax(d, town, "low")["ok"], "%s: the town is the house's again" % how)


func test_not_mended() -> void:
	var found := _rebellion()
	var d: GameDynasty = found[0]
	var town := str(found[2]["town"])
	_choose(d, found[1])
	d.heir.age = 30.0
	var years := 0
	var warned := 0
	GameKingdom.holding(d, town)["order"] = 5
	while GameKingdom.holds(d, town) and years < 30:
		d.heir.age = 30.0
		var told := _years(d, 1.0)
		d.pending_event = {}
		GameWatch._put_threat(d, "", "", "", 0, -1, -1, GameKingdom._year(d))
		years += 1
		warned += 1 if _has(told, "still holds") else 0
	ok(years == 10 and warned == 9, "ten years, each of them told, and then it goes its own way (%d years, %d warnings)" % [years, warned])
	ok(GameCrown.back(d).is_empty() and GameCrown.crowned(d) and GameKingdom.holdings(d).size() == 2, "the rest of the realm stands")


func test_young() -> void:
	# the elders' years take nothing
	var d := _crowned()
	d.kingdom["crown"]["back"] = {"town": "hearthmere", "name": "Bram", "since": 40, "tried": -1}
	d.heir.age = 5.0
	for y in 12:
		d.heir.age = 5.0
		_years(d, 1.0)
	ok(GameKingdom.holds(d, "hearthmere") and GameCrown.years_left(d, GameKingdom._year(d)) == 10, "a child's years do not count against a town held back")
	ok(not GameCrown.pay(d)["ok"] and not GameCrown.visit(d)["ok"] and not GameCrown.fight(d)["ok"] and not GameCrown.set_law(d, "walls")["ok"] and not GameCrown.lay_down(d)["ok"], "and the elders decide nothing")
	d = _crowned()
	d.kingdom["holdings"] = [_entry("ironford")]
	for y in 20:
		d.heir.age = 5.0
		_years(d, 1.0)
	ok(GameCrown.crowned(d) and not d.kingdom["crown"].has("few"), "nor against a small realm")
	# children passed over
	for s in range(1, 60):
		var e := _family(3, 6, s)
		e._die("old age")
		if e.state != "succession":
			continue
		_choose(e, 0)
		e.heir.age = 18.0
		if e.bloodline.get("kin", []).any(func(k): return k["role"] in ["helper", "twin"]):
			ok(GameCrown.relatives(e).is_empty(), "a sister of six governs nothing the day after")
			e.world.year += 13.0
			ok(not GameCrown.relatives(e).is_empty(), "and may when she is grown")
			break


func test_small() -> void:
	var d := _crowned()
	d.kingdom["holdings"] = [_entry("ironford")]
	var warned := 0
	for y in 9:
		d.heir.age = 30.0
		warned += 1 if _has(_years(d, 1.0), "fewer than") else 0
		d.pending_event = {}
		GameWatch._put_threat(d, "", "", "", 0, -1, -1, GameKingdom._year(d))
	ok(GameCrown.crowned(d) and warned == 9, "nine years of warnings")
	d.kingdom["holdings"].append(_entry("hearthmere"))
	_years(d, 1.0)
	ok(not d.kingdom["crown"].has("few"), "a second town ends the count")
	d.kingdom["holdings"] = [_entry("ironford")]
	d.kingdom["holdings"][0]["chest"] = 700
	for y in 10:
		d.heir.age = 30.0
		_years(d, 1.0)
		d.pending_event = {}
		GameWatch._put_threat(d, "", "", "", 0, -1, -1, GameKingdom._year(d))
	ok(not GameCrown.crowned(d) and GameKingdom.holds(d, "ironford") and int(GameKingdom.holding(d, "ironford")["chest"]) >= 700 and GameLeague.pact(d, ALLY)["kind"] == "ally", "after ten the crown is laid aside, and nothing else is taken")


func test_leaving() -> void:
	var d := _family(2, 25)
	GameCrown.appoint(d, "ironford", _child_key(d.heir.children[0]))
	GameKingdom._leave(d, "ironford")
	ok(GameCrown.capital(d) == "hearthmere" and GameCrown.governors(d).is_empty() and _has(d.journal, "capital of Northmark is now"), "a capital that is lost gives way to the town held longest")
	GameKingdom._leave(d, "hearthmere")
	GameKingdom._leave(d, "brinehaven")
	ok(not GameCrown.crowned(d) and d.kingdom["crown"] == {"raised": 1}, "with no town there is no realm")
	ok(JSON.stringify(_reload(d).kingdom) == JSON.stringify(d.kingdom), "and that much is saved")


# ---------------------------------------------------------------- the laws, and houses without

func test_adopt() -> void:
	for gen in [1, 2, 3]:
		var d := _house()
		d.kingdom_gen = gen
		ok(not GameCrown.raise(d, "Northmark", "ironford", "roads")["ok"] and not d.kingdom.has("crown"), "laws %d know no crown" % gen)
		var before := JSON.stringify(d.kingdom["holdings"])
		_years(_reload(d), 5.0)
		ok(_reload(d).kingdom_gen == gen and JSON.stringify(d.kingdom["holdings"]) == before, "and stay what they are")
		var res := GameKingdom.adopt(d)
		ok(res["ok"] and d.kingdom_gen == 4 and _has([res["message"]], "laws of the crown") and _has([res["message"]], "laws of the league") == (gen < 3), "laws %d: %s" % [gen, res["message"]])
		ok(GameCrown.raise(d, "Northmark", "ironford", "roads")["ok"], "then it may")
	var d := _crowned()
	var raw: Dictionary = d.to_save()
	raw["kingdom_gen"] = 3
	ok(not GameDynasty.from_dict(raw).kingdom.has("crown"), "a save that has a crown under older laws has none")


func test_none() -> void:
	var d := GameDynasty.new_game(5, "Tess", "warrior", "faetouched", "human")
	d.pending_event = {}
	var before := JSON.stringify(d.to_save())
	var state := d.rng.state
	var msgs: Array = []
	GameCrown.on_realm_year(d, 3, 3, msgs)
	GameCrown.on_leave(d, "ironford")
	GameCrown.note_led(d)
	GameCrown.settle(d, 3)
	ok(msgs.is_empty() and GameCrown.before_heir(d, 0).is_empty() and GameCrown.foretell(d, 0).is_empty() and GameCrown.realm(d).is_empty() and GameCrown.map_note(d, "ironford") == "", "a house with no kingdom has none of it")
	ok(JSON.stringify(d.to_save()) == before and d.rng.state == state, "to the byte")
	ok(GameFamilyScenes.coronation(d).is_empty() and not GameCouncil.holds(d, "crown_ready") and not GameCouncil.holds(d, "town_held_back"), "no picture, no counsel")


func test_dice() -> void:
	var d := _crowned()
	var state := d.rng.state
	for y in 200:
		d.heir.age = 30.0
		_years(d, 1.0)
		d.pending_event = {}
	ok(d.rng.state == state, "two hundred years draw none of the dynasty's dice")
	var a := _family(3, 25, 77)
	var b := _reload(a)
	GameCrown.lay_down(b)
	GameCrown.appoint(a, "hearthmere", _child_key(a.heir.children[1]))
	for e in [a, b]:
		e._die("old age")
		_choose(e, 0)
	ok(a.rng.state == b.rng.state and a.heir.to_dict() == b.heir.to_dict() and a.rivals == b.rivals and a.bloodline.get("kin", []) == b.bloodline.get("kin", []), "and the heir, the kin and the grudges are what they would have been")


# ---------------------------------------------------------------- saves

func test_save() -> void:
	var d := _family(3, 25)
	GameCrown.appoint(d, "hearthmere", _child_key(d.heir.children[0]))
	GameCrown._write(d, {"near": [{"id": ALLY, "n": 4}], "young": [{"name": "Bo", "year": 40}], "back": {"town": "brinehaven", "name": "Bram", "since": 20, "tried": 25}, "led": 1, "few": 3})
	var text := JSON.stringify(d.to_save())
	ok(JSON.stringify(_reload(d).to_save()) == text, "a realm comes back to the byte")
	GameCrown._write(d, {"near": [], "sworn": [ALLY]})
	ok(JSON.stringify(_reload(d).kingdom) == JSON.stringify(d.kingdom), "with its oaths")


func test_damaged() -> void:
	var good := _family(3, 25)
	GameCrown.appoint(good, "hearthmere", _child_key(good.heir.children[0]))
	GameCrown._write(good, {"near": [{"id": ALLY, "n": 4}], "young": [{"name": "Bo", "year": 60}], "back": {"town": "brinehaven", "name": "Bram", "since": 20, "tried": 25}, "few": 3})
	var raw: Dictionary = good.to_save()
	for junk in [null, 5, "x", [], {}, -7, 1e30, NAN, true, [[]], [{}]]:
		for key in GameCrown.BLANK:
			var r := raw.duplicate(true)
			r["kingdom"]["crown"][key] = junk
			_survives(r, "crown.%s = %s" % [key, str(junk)])
		for path in [["governors", "town"], ["governors", "id"], ["governors", "name"], ["governors", "gen"], ["near", "id"], ["near", "n"], ["young", "name"], ["young", "year"]]:
			var r := raw.duplicate(true)
			r["kingdom"]["crown"][path[0]][0][path[1]] = junk
			_survives(r, "crown.%s.%s = %s" % [path[0], path[1], str(junk)])
		for key in ["town", "name", "since", "tried"]:
			var r := raw.duplicate(true)
			r["kingdom"]["crown"]["back"][key] = junk
			_survives(r, "crown.back.%s = %s" % [key, str(junk)])
		var whole := raw.duplicate(true)
		whole["kingdom"]["crown"] = junk
		_survives(whole, "crown = %s" % str(junk))
	var set_in := func(change: Dictionary) -> GameDynasty:
		var r := raw.duplicate(true)
		(r["kingdom"]["crown"] as Dictionary).merge(change, true)
		return GameDynasty.from_dict(JSON.parse_string(JSON.stringify(r)))
	ok(GameCrown.capital(set_in.call({"capital": "kingshold"})) == "ironford", "a capital not held gives way to the first town")
	ok(GameCrown.law(set_in.call({"law": "tyranny"}))["id"] == "roads", "a law nobody knows to the first")
	ok(GameCrown.sworn(set_in.call({"sworn": ["hearthmere", ALLY, ALLY, "nowhere", 5]})) == [ALLY], "a sworn town is an ally, once, and never one of the house's")
	ok(GameCrown.governors(set_in.call({"governors": [{"town": "hearthmere", "id": 999, "name": "Nobody", "gen": 0}]})).is_empty(), "a governor who is not of the family has no post")
	var a: GameHeir = good.heir.children[0]
	var row := {"town": "hearthmere", "id": a.id, "name": a.full_name(), "gen": 0}
	ok(GameCrown.governors(set_in.call({"back": {}, "governors": [row, row.merged({"town": "ironford"}, true), row.merged({"id": 0}, true)]})).size() == 1, "one town to a relative and one relative to a town")
	ok(GameCrown.back(set_in.call({"back": {"town": "ironford", "name": "B", "since": 1, "tried": -1}})).is_empty(), "the capital is not held back, whatever a save says")
	var later: GameDynasty = set_in.call({"back": {"town": "brinehaven", "name": "B", "since": 90000, "tried": 90000}, "law_gen": 900})
	ok(GameCrown.years_left(later, GameKingdom._year(later)) == 10 and GameCrown.fight_error(later) != "x" and int(later.kingdom["crown"]["law_gen"]) == later.gen, "years to come are brought back to now")


func _survives(raw: Dictionary, what: String) -> void:
	var d := GameDynasty.from_dict(JSON.parse_string(JSON.stringify(raw)))
	ok(d != null, "%s loads" % what)
	if d == null:
		return
	ok(GameKingdom.holdings(d).size() == 3 and (not GameCrown.crowned(d) or (GameKingdom.holds(d, GameCrown.capital(d)) and not GameCrown.law(d).is_empty())), "%s: the realm is sound" % what)
	ok(not GameCrown.is_back(d, GameCrown.capital(d)), "%s: the capital is the house's" % what)
	_years(d, 1.0)
	ok(JSON.stringify(_reload(d).kingdom) == JSON.stringify(d.kingdom), "%s: and is whole after a year" % what)


# ---------------------------------------------------------------- what is said and seen

func test_told() -> void:
	var d := _crowned()
	var who := {"place": "ironford"}
	ok(range(300).any(func(i): return GameKingdom.say(d, who, i).contains("queen") or GameKingdom.say(d, who, i).contains("king")), "a town greets its king or queen")
	ok(not GameCouncil.holds(d, "town_held_back"), "the council is quiet")
	GameCrown._write(d, {"back": {"town": "hearthmere", "name": "Bram", "since": 40, "tried": -1}})
	ok(GameCouncil.holds(d, "town_held_back"), "until a town is held back")
	ok(GameCouncil.holds(_house(), "crown_ready") and not GameCouncil.holds(_house(10), "crown_ready"), "it says when a crown can be raised")
	for k in GameCrown.data()["text"]:
		ok(str(GameCrown.data()["text"][k]).strip_edges() != "", "%s says something" % k)


func test_map() -> void:
	var d := _crowned()
	GameCrown._write(d, {"sworn": [ALLY], "back": {"town": "hearthmere", "name": "Bram", "since": 40, "tried": -1}})
	var r := GameCrown.realm(d)
	ok(r.map(func(t): return t["id"]) == ["ironford", "brinehaven", ALLY] and r.back()["sworn"], "the realm is its towns and those sworn to it, not the one held back")
	ok(GameCrown.map_note(d, "ironford").contains("capital") and GameCrown.map_note(d, ALLY).contains("Sworn") and GameCrown.map_note(d, "hearthmere").contains("Bram") and GameCrown.map_note(d, "brinehaven") == "", "each says so on its card")


# ---------------------------------------------------------------- the money and the work

func _largest(law: String) -> GameDynasty:
	var d := _house(10000000)
	d.kingdom["holdings"] = TOWNS.map(func(t): return _entry(t, 40)) + range(5).map(func(i): return _far(i, 40))
	d.kingdom["pacts"] = []
	for i in 5:
		GameKingdom._put(d, "pacts", GameLeague.pacts(d) + [{"id": "far:%d:9:town:0" % i, "name": "Pact %d" % i, "x": 3000 + i * 400, "z": 2300, "arch": "hearthmere"}.merged(GameLeague.BLANK.merged({"kind": "ally", "bond": 100, "seen": 40}, true))])
	_ally(d, ALLY, 100)
	ok(GameCrown.raise(d, "Northmark", "ironford", law)["ok"], "the largest realm wears a crown")
	GameCrown._write(d, {"sworn": range(4).map(func(i): return "far:%d:9:town:0" % i)})
	d.house["hall"] = 9
	for h in GameKingdom.holdings(d):
		h["order"] = 100
		h["share"] = 50
		h["works"] = {"market": 1, "list": ["well", "granary", "street"], "doing": {}, "more": 0}
	return d


func test_money() -> void:
	var best := 0
	for law in GameCrown.data()["laws"]:
		for tax in GameKingdom.data()["tax"]:
			var d := _largest(str(law["id"]))
			for h in GameKingdom.holdings(d):
				h["tax"] = tax["id"]
				h["order"] = 100
			var gold := d.heir.gold
			_years(d, 1.0)
			var got := d.heir.gold - gold
			best = maxi(best, got)
			print("  the largest realm under %s, %s: %d gold a year to the purse" % [law["name"], str(tax["name"]).to_lower(), got])
	# every kind of family business at its highest level, as many as each home town has buyers for, each with a manager, before their wages
	var d := _house()
	var list: Array = []
	for town in GameTown.towns():
		for k in GameEstate.data()["businesses"]["kinds"]:
			for i in GameEstate.data()["businesses"]["crowd"].size():
				list.append({"id": list.size() + 1, "kind": k, "town": town, "level": int(GameEstate.data()["businesses"]["max_level"]), "manager": true, "name": k})
	d.saga["estate"] = {"businesses": list}
	var estate := 0
	for b in GameEstate.businesses(d):
		estate += GameEstate.business_income(d, b)
	print("  a full set of family businesses (%d): %d a year before wages" % [GameEstate.businesses(d).size(), estate])
	ok(best > 0 and best < estate, "the largest realm puts %d a year in the purse, under the %d of a full estate" % [best, estate])
	ok(GameCrown.gold(d) > best, "and a crown is not won back in a year")


func test_budget() -> void:
	var d := _largest("roads")
	GameCrown._write(d, {"governors": range(7).map(func(i): return {"town": GameKingdom.holdings(d)[i]["id"], "id": 0, "name": "Kin %d Ashdown" % i, "gen": 1})})
	d.bloodline["kin"] = range(7).map(func(i): return {"name": "Kin %d Ashdown" % i, "race_id": "human", "class_id": "warrior", "gen": 1, "role": "helper"})
	GameCrown._write(d, {"back": {"town": GameKingdom.holdings(d)[7]["id"], "name": "Bram Ashdown", "since": 40, "tried": -1}, "near": [{"id": "far:4:9:town:0", "n": 5}, {"id": ALLY, "n": 5}]})
	var size := JSON.stringify(d.kingdom).length()
	ok(size < 6000, "a full realm is %d bytes of a save" % size)
	var looks := GameLeague.visits
	var t0 := Time.get_ticks_usec()
	for y in 200:
		d.heir.age = 30.0
		_years(d, 1.0)
		d.pending_event = {}
	var per := float(Time.get_ticks_usec() - t0) / 200.0
	print("  a year of the largest realm: %.0f us; %d bytes saved" % [per, size])
	ok(GameLeague.visits - looks <= 200 * 6, "a year looks at each pact once")
	ok(per < 20000.0, "a year of the largest realm takes %.0f microseconds" % per)


## Sixty generations with a kept kingdom: families are founded, children grow and govern, heirs die and are chosen, towns are held back and
## mended or lost, and the save neither grows nor breaks.
func test_line() -> void:
	var d := _family(2, 25, 3)
	var most := 0
	var worst := 0.0
	var slowest := 0.0
	var backs := 0
	var lost := 0
	for n in 60:
		var towns := TOWNS.filter(func(t): return t != GameCrown.capital(d) and GameKingdom.rules(d, t))
		for r in GameCrown.free_relatives(d):
			for t in towns:
				if GameCrown.governor(d, t).is_empty():
					GameCrown.appoint(d, t, r["key"])
					break
		d._die("old age")
		ok(d.state == "succession", "generation %d leaves an heir" % d.gen)
		if d.state != "succession":
			break
		var i := n % d.candidates.size()
		var told := GameCrown.trial(d, i).filter(func(r): return r["how"] == "back")
		var had := GameCrown.back(d)
		_choose(d, i)
		d.heir.gold = 100000
		if had.is_empty():
			ok(GameCrown.back(d).is_empty() == told.is_empty(), "generation %d: what was told is what is" % d.gen)
			backs += told.size()
		for y in 25:
			var t0 := Time.get_ticks_usec()
			d.world.year += 1.0
			d.heir.age += 1.0
			var msgs: Array = []
			GameKingdom.on_years(d, 1.0, msgs)
			slowest = maxf(slowest, float(Time.get_ticks_usec() - t0))
			lost += 1 if _has(msgs, "goes its own way") else 0
			if GameWatch.waiting(d) != "":
				GameWatch.answer(d, "pay")
			elif GameLeague.waiting(d) != "":
				GameLeague.answer(d, "gold")
			d.pending_event = {}
			for h in GameKingdom.holdings(d):
				if GameKingdom.feast_error(d, str(h["id"])) == "" and int(h["order"]) < 60:
					GameKingdom.feast(d, str(h["id"]))
			if y == 3 and n % 3 != 2 and not GameCrown.back(d).is_empty():
				GameCrown.pay(d)
			for p in GameLeague.pacts(d):
				if int(p["bond"]) < 90 and str(p["kind"]) != "broken":
					GameLeague.envoy(d, str(p["id"]))
				if GameLeague.agree_error(d, str(p["id"])) == "" and str(p["kind"]) != "broken" and GameLeague.next_kind(p) != "":
					GameLeague.agree(d, str(p["id"]))
				if GameCrown.swear_error(d, str(p["id"])) == "":
					GameCrown.swear(d, str(p["id"]))
			if y == 2 and d.can_found_family():
				d.found_family(0)
				Drama.begin(d)
				d.pending_event = {}
		for t in TOWNS:   # (a town that went its own way is won again by the next heir)
			if not GameKingdom.holds(d, t):
				GameKingdom._put(d, "holdings", GameKingdom.holdings(d) + [_entry(t)])
		if not GameCrown.crowned(d):
			d.heir.gold = 10000000
			GameCrown.raise(d, "Northmark", TOWNS[0], "roads")
		var text := JSON.stringify(d.to_save())
		most = maxi(most, JSON.stringify(d.kingdom).length())
		if n % 10 == 9:
			var t1 := Time.get_ticks_usec()
			var back := GameDynasty.from_dict(JSON.parse_string(text))
			worst = maxf(worst, float(Time.get_ticks_usec() - t1) / 1000.0)
			ok(JSON.stringify(back.kingdom) == JSON.stringify(d.kingdom) and back.gen == d.gen, "generation %d comes back whole" % d.gen)
	print("  sixty generations: %d towns held back, %d lost; the kingdom at most %d bytes, the save %d; loads in %.0f ms at worst; the slowest year %.0f us" % [backs, lost, most, JSON.stringify(d.to_save()).length(), worst, slowest])
	ok(d.gen == 61 and backs >= 5 and lost >= 1, "the line goes on: generation %d, %d held back, %d lost" % [d.gen, backs, lost])
	ok(most < 6000, "the kingdom stays small (%d bytes)" % most)
	ok(is_equal_approx(float(d.kingdom["crown"]["raised"]), 1.0), "and its first crown is the first generation's")


# ---------------------------------------------------------------- the screens

func _panel(d: GameDynasty, place: String = "") -> Control:
	var p: Control = KingdomPanel.new()
	p.dynasty = d
	p.place = place
	root.add_child(p)
	await process_frame
	return p


func _press(p: Control, node_name: String) -> void:
	var b := p.find_child(node_name, true, false) as Button
	ok(b != null and not b.disabled, "%s can be pressed" % node_name)
	if b != null and not b.disabled:
		b.grab_focus()
		b.pressed.emit()
	await process_frame
	await process_frame


func _words(p: Node) -> String:
	var out := ""
	for l in p.find_children("*", "Label", true, false):
		out += (l as Label).text + "\n"
	return out


func test_panel() -> void:
	root.size = Vector2i(1280, 720)
	var d := _house()
	d.kingdom_gen = 3
	var p: Control = await _panel(d)
	ok(_words(p).contains("laws of the crown") and not _words(p).contains("laws of the league") and p.find_child("CrownPlan", true, false) == null, "a house on the laws of the league is offered the crown's, and told what changes")
	await _press(p, "Adopt")
	await _press(p, "AskYes")
	ok(d.kingdom_gen == 4 and _words(p).contains("ready for a crown"), "adopted, it may raise one")
	await _press(p, "CrownPlan")
	(p.find_child("RealmName", true, false) as LineEdit).text = "Westmarch"
	(p.find_child("RealmName", true, false) as LineEdit).text_changed.emit("Westmarch")
	await _press(p, "Capital_brinehaven")
	await _press(p, "First_purse")
	await _press(p, "RaiseCrown")
	ok(not GameCrown.crowned(d) and p.get_viewport().gui_get_focus_owner() == p.find_child("AskNo", true, false) and _words(p).contains("Westmarch"), "it asks first")
	await _press(p, "AskYes")
	ok(GameCrown.crowned(d) and GameCrown.name_of(d) == "Westmarch" and GameCrown.capital(d) == "brinehaven" and GameCrown.law(d)["id"] == "purse", "then the crown is raised as it was planned")
	ok(p.find_child("CloseCoronation", true, false) != null and _words(p).contains("rises as the ruler of Westmarch"), "and the coronation is shown")
	await _press(p, "CloseCoronation")
	ok(p.find_child("CloseCoronation", true, false) == null and _words(p).contains("Common Purse"), "over the realm's own page")
	ok(p.find_child("LawChange", true, false) == null, "whose law stands")
	d.gen += 1
	p._build()
	await _press(p, "LawChange")
	await _press(p, "Law_walls")
	await _press(p, "AskYes")
	ok(GameCrown.law(d)["id"] == "walls", "until the next heir changes it")
	await _press(p, "LayDown")
	await _press(p, "AskYes")
	ok(not GameCrown.crowned(d) and p.find_child("CrownPlan", true, false) != null, "a crown can be laid aside")
	p.queue_free()
	await process_frame
	# governors and a town held back
	d = _family(2, 25)
	p = await _panel(d)
	await _press(p, "Manage_hearthmere")
	await _press(p, "Post_hearthmere")
	await _press(p, "Pick_0_hearthmere")
	ok(GameCrown.governor(d, "hearthmere")["name"] == d.heir.children[0].full_name() and p.get_viewport().gui_get_focus_owner() == p.find_child("Recall_hearthmere", true, false), "a child is given a town")
	await _press(p, "Recall_hearthmere")
	ok(GameCrown.governors(d).is_empty(), "and called home")
	GameCrown._write(d, {"back": {"town": "hearthmere", "name": "Bram", "since": GameKingdom._year(d), "tried": -1}, "near": [{"id": ALLY, "n": 10}]})
	d.heir.gold = 5000
	p._build()
	ok(p.find_child("Back_hearthmere", true, false) != null and p.find_child("RealmBack", true, false) != null and p.find_child("Manage_hearthmere", true, false) == null and _words(p).contains("10 years are left"), "a town held back says who and how long")
	ok((p.find_child("Swear_kingshold", true, false) as Button).disabled and _words(p).contains("Noble Houses"), "an ally says why it does not swear yet")
	await _press(p, "Buy_hearthmere")
	ok(GameCrown.back(d).is_empty() and p.find_child("Manage_hearthmere", true, false) != null, "and is mended from its card")
	p.queue_free()
	await process_frame


func test_choosing() -> void:
	var found := _rebellion()
	var d: GameDynasty = found[0]
	var app := Node.new()
	app.set_script(_app_script())
	app.dynasty = d
	root.add_child(app)
	var s: Control = SuccessionScreen.new()
	s.app = app
	root.add_child(s)
	await process_frame
	var cards := s.find_children("RealmBack*", "Label", true, false)
	var want := range(d.candidates.size()).filter(func(i): return GameCrown.foretell(d, i).any(func(l): return l["bad"])).size()
	ok(cards.size() >= 1 and _words(s).contains("%s would hold" % found[2]["name"]) and _words(s).count("back. There would be") == want, "the choosing screen names who would hold a town back, on each card it is true of")
	s.queue_free()
	app.queue_free()
	await process_frame


func _app_script() -> GDScript:
	var g := GDScript.new()
	g.source_code = "extends Node\nvar dynasty: GameDynasty\nfunc autosave() -> void:\n\tpass\nfunc show_state() -> void:\n\tpass\nfunc show_title() -> void:\n\tpass\n"
	g.reload()
	return g


func test_scene() -> void:
	var d := _family(3, 25)
	var c := GameFamilyScenes.coronation(d)
	var before := JSON.stringify(d.to_save())
	ok(c["cast"][0] == d.heir and d.heir.spouse in c["cast"] and c["cast"].size() == 2 + mini(5, d.heir.children.size()) and c["lines"].size() == 3 and not str(c["lines"]).contains("{"), "the family stands by the throne: %s" % str(c["lines"]))
	var a := PhotoArt.throne(d, c)
	ok(a.get_size() == Vector2i(320, 180) and a.get_data() == PhotoArt.throne(d, c).get_data(), "and its picture is the same twice")
	var s: Control = CoronationScene.new()
	s.dynasty = d
	root.add_child(s)
	await process_frame
	ok(s.find_child("Picture", true, false) != null and s.find_child("CloseCoronation", true, false) != null, "it is shown")
	ok(JSON.stringify(d.to_save()) == before, "and changes nothing")
	s.queue_free()
	await process_frame
