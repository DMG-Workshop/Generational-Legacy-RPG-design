## The kingdom's third stage, the Watch (GameWatch, GameTownGuard, the Kingdom panel's section): hiring, pay and training, how strong a town
## stands, how often hosts come and are beaten off, every way one ends, losing a town slowly and winning it back, the old laws kept until
## the new are adopted, saves, what cannot be gained by it, and the open world showing only what the rules reckon.
## Run: godot --headless --path . -s res://tests/test_game_watch.gd
extends SceneTree

const GameApp := preload("res://ui/play/game_app.gd")
const KingdomPanel := preload("res://ui/play/kingdom_panel.gd")
const EventPanel := preload("res://ui/play/event_panel.gd")
const KingdomArt := preload("res://ui/play/kingdom_art.gd")
const WatchArt := preload("res://ui/play/watch_art.gd")
const RaidArt := preload("res://ui/play/raid_art.gd")
const UiSettings := preload("res://ui/play/ui_settings.gd")
const TOWN := "ironford"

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
	GameDynasty.save_path = "user://test_watch.json"
	UiSettings.path = "user://test_watch_settings.cfg"
	for t in ["test_data", "test_hire", "test_pay", "test_defence", "test_rates", "test_told", "test_waits", "test_outcomes", "test_lead", "test_taken", "test_rivals", "test_young", "test_laws",
			"test_save", "test_damaged", "test_no_gain", "test_dice", "test_event_only_by_years", "test_posts", "test_field", "test_field_same"]:
		call(t)
	await test_panel()
	await test_screen()
	print("watch tests: %d checks, %d failures" % [checks, fails])
	quit(1 if fails > 0 else 0)


func _entry(id: String, homes: int = 10) -> Dictionary:
	var a := GameWorldGen.anchor(id)
	return {"id": id, "kind": "town", "name": str(GameWorld.place(id)["name"]), "x": int(a["x"]), "z": int(a["z"]), "arch": id, "since": 0, "paid": 3000, "homes": homes, "order": 60, "low": 0, "tax": "fair", "share": 0, "chest": 0, "feast": -1}


## A house that holds Ironford under the new laws.
func _house(gold: int = 10000, seed_value: int = 7) -> GameDynasty:
	var d := GameDynasty.new_game(seed_value, "Tess", "warrior", "faetouched", "human")
	d.pending_event = {}
	d.heir.gold = gold
	d.heir.age = 30.0
	d.world.year = 20.0
	d.world.location = "hearthmere"
	d.kingdom_gen = GameKingdom.CURRENT
	d.kingdom = {"holdings": [_entry(TOWN)]}
	return d


func _town(d: GameDynasty) -> Dictionary:
	return GameKingdom.holding(d, TOWN)


func _years(d: GameDynasty, n: float) -> Array:
	var msgs: Array = []
	d.world.year += n
	GameKingdom.on_years(d, n, msgs)
	return msgs


func _watch(h: Dictionary, n: int, grade: int = 1, captain: int = -1) -> void:
	GameWatch._write(h, {"n": n, "grade": grade, "captain": captain})


## A host stands before the town and waits for its answer.
func _host(d: GameDynasty, force: int = 100, foe: String = "bandits", rival: String = "") -> void:
	GameWatch._put_threat(d, TOWN, foe, rival, force, GameKingdom._year(d) - 1, -1, -1)
	_years(d, 1.0)
	ok(GameWatch.waiting(d) == TOWN, "a host told of last year comes (%s)" % str(d.pending_event))


## A host whose keyed roll at the town's own odds comes out as `held` (the first year from 20 on whose roll does).
func _host_that(d: GameDynasty, held: bool) -> void:
	for y in range(20, 400):
		d.world.year = float(y)
		var r := RandomNumberGenerator.new()
		r.seed = hash([d.seed_value, "invasion_held", TOWN, y - 1])
		if (r.randf() < GameWatch.odds(_town(d), 100)) == held:
			break
	_host(d)


## Everything of a save but the kingdom, the event and what was written of it.
func _else_of(d: GameDynasty) -> String:
	var raw := d.to_save()
	for k in ["kingdom", "pending_event", "log", "chronicle", "journal"]:
		raw.erase(k)
	return JSON.stringify(raw)


func _answer(d: GameDynasty, how: String) -> Array:
	return GameEvents.resolve(d, GameWatch.HOWS.find(how))


func test_data() -> void:
	ok(GameWatch.validate().is_empty() and GameWatch in GameKingdom._parts_with("validate"), "the data checks, with the kingdom's: %s" % str(GameWatch.validate()))
	var keep: Dictionary = GameWatch.data().duplicate(true)
	for case in [["defence", "guards_max", 1.0, "never be beaten"], ["outcome", "beat_max", 1.0, "beat_max"], ["outcome", "pay_years", 0, "paying a host off"], ["invasion", "rest", 1, "rest"], ["watch", "leave", 0, "leave share"], ["field", "reach", 90, "too much a tick"], ["defence", "folk_homes", 0, "folk_homes"]]:
		GameWatch.data()[case[0]][case[1]] = case[2]
		ok(GameWatch.validate().any(func(p): return str(p).contains(case[3])), "%s.%s = %s is refused" % case.slice(0, 3))
		GameWatch.data()[case[0]][case[1]] = keep[case[0]][case[1]]
	ok(GameWatch.validate().is_empty(), "and all is as it was")
	for gen in [1, 5, 40, 100, 150, 300, 600, 1100, 3000]:
		var d := _house()
		d.gen = gen
		for foe in GameWatch.data()["foes"]:
			ok(GameWatch.band(d, foe, 2).size() == 2 and GameWatch.band(d, foe, 1).all(func(c): return not GameCombat.creature_def(c).is_empty()), "generation %d has someone to send as %s" % [gen, foe])


func test_hire() -> void:
	var d := _house(1000)
	var h := _town(d)
	ok(not h.has("watch") and GameWatch.wages(d, h) == 0, "a town has no watch, and nothing is saved of it")
	h["chest"] = 4
	ok(GameWatch.hire(d, TOWN)["ok"] and int(h["chest"]) == 1 and d.heir.gold == 1000, "the chest pays a year when it can")
	ok(GameWatch.hire(d, TOWN)["ok"] and int(h["chest"]) == 1 and d.heir.gold == 997, "the purse when it cannot: never half and half")
	ok(GameWatch.hire(d, TOWN, 2)["ok"] and int(h["watch"]["n"]) == 4 and not GameWatch.hire(d, TOWN)["ok"] and GameWatch.hire_error(d, TOWN) == GameWatch.text("hire_year"), "four join in a year and no more")
	ok(h["watch"].keys() == GameWatch.BLANK.keys(), "it is written in its fixed order")
	d.world.year += 1.0
	ok(GameWatch.hire(d, TOWN, 4)["ok"], "four more the next")
	d.world.year += 1.0
	ok(GameWatch.hire(d, TOWN, 4)["ok"] and int(h["watch"]["n"]) == 12, "to twelve")
	d.world.year += 1.0
	ok(not GameWatch.hire(d, TOWN)["ok"] and not GameWatch.hire(d, TOWN, 0)["ok"] and not GameWatch.hire(d, "brinehaven")["ok"], "and no further, nor nobody, nor in a town of others")
	ok(GameWatch.captain(d, TOWN)["ok"] and GameWatch.captain_name(d, h) != "" and GameWatch.captain_name(d, h) == GameWatch.captain_name(d, h), "a captain has a name that stays")
	ok(GameWatch.wages(d, h) == 12 * 3 + 8, "what they cost a year")
	var gold := d.heir.gold
	var chest := int(h["chest"])
	ok(GameWatch.dismiss(d, TOWN, 9)["ok"] and int(h["watch"]["captain"]) == -1 and d.heir.gold == gold and int(h["chest"]) == chest, "let go they give nothing back, and three need no captain")
	ok(not GameWatch.captain(d, TOWN)["ok"] and not GameWatch.dismiss(d, TOWN, 4)["ok"], "nor can more go than there are")
	GameWatch.dismiss(d, TOWN, 3)
	_years(d, 1.0)
	ok(not h.has("watch"), "with nobody and nothing to tell, nothing is kept of it")
	d.heir.gold = 0
	h["chest"] = 0
	ok(not GameWatch.hire(d, TOWN)["ok"] and GameWatch.hire_error(d, TOWN) == GameWatch.text("gold_short", {"gold": "3"}), "no gold, no watch")
	d.heir.gold = 10000
	d.gen = 9
	ok(GameWatch.hire_gold(d, h, 4) == int(round(12.0 * GameData.enemy_scale(9))), "pay is scaled as prices are")


func test_pay() -> void:
	var d := _house(1000)
	var h := _town(d)
	GameWatch.hire(d, TOWN, 4)
	GameKingdom.set_share(d, TOWN, 50)
	var before := d.heir.gold
	d.world.year = 30.0
	h["since"] = 30   # (in its first years no host sets out)
	_years(d, 1.0)
	var net := GameKingdom.dues(d, h) - GameKingdom.reeve(d) - 12
	ok(d.heir.gold - before == net / 2 and int(h["chest"]) == net - net / 2, "the watch is paid before the house has its share: %d and %d of %d" % [d.heir.gold - before, int(h["chest"]), net])
	ok(not GameWatch.raise_grade(d, TOWN)["ok"] and GameWatch.raise_error(d, TOWN) == GameWatch.text("raise_wait", {"n": "2", "grade": "guards"}), "one paid year is not enough to be raised")
	_years(d, 1.0)
	_years(d, 1.0)
	ok(GameWatch.raise_grade(d, TOWN)["ok"] and int(h["watch"]["grade"]) == 1 and int(h["watch"]["paid"]) == 0 and GameWatch.wages(d, h) == 24, "three are: guards, who cost more, and learn on")
	d.world.year += 1.0
	h["watch"]["paid"] = 3
	GameWatch.hire(d, TOWN, 4)
	ok(int(h["watch"]["paid"]) == 1, "new hands know less")
	# not paid: a quarter leave each year
	h["homes"] = 1
	h["chest"] = 0
	var told := _years(d, 1.0)
	ok(int(h["watch"]["n"]) == 6 and told.any(func(m): return str(m).contains("cannot pay its watch")), "unpaid, two of eight leave: %s" % str(told))
	for i in 12:
		_years(d, 1.0)
		h["order"] = 60
		if not h.has("watch") or int(h["watch"]["n"]) == 0:
			break
	ok(int(GameWatch.of(h)["n"]) == 0 and int(GameWatch.of(h)["captain"]) == -1 and int(GameWatch.of(h)["grade"]) == 0, "and in the end all")
	# a share is of what is left: with a dear watch the house gets nothing and is asked for nothing
	var e := _house(500)
	var k := _town(e)
	k["since"] = 20
	k["share"] = 50
	k["chest"] = 1000
	_watch(k, 12, 2, 1)
	_years(e, 1.0)
	ok(e.heir.gold == 500 and int(k["chest"]) == 1000 + 60 - 128 and int(k["watch"]["n"]) == 12, "what the dues lack the chest pays, never the purse: %d, %d" % [e.heir.gold, int(k["chest"])])


func test_defence() -> void:
	var h := _entry(TOWN)
	var bare := GameWatch.strength(h)
	var was := bare
	for n in range(1, 13):
		_watch(h, n)
		var now := GameWatch.strength(h)
		ok(now >= was and now < 1.0, "each of the watch helps or adds nothing: %d gives %.3f" % [n, now])
		was = now
	ok(GameWatch.full(h, 1) == 8 and GameWatch.full(h, 2) == 5 and GameWatch.full(h, 0) == 12, "a full watch here is eight guards or five veterans; twelve militia fall short")
	_watch(h, 12, 0)
	ok(GameWatch.strength(h) < was, "militia are worth less")
	for homes in [1, 3, 10, 24, 60, 200]:
		for kind in ["town", "settled"]:
			var e := _entry(TOWN, homes)
			e["kind"] = kind
			_watch(e, 12, 2, 3)
			ok(GameWatch.strength(e) < 1.0 and GameWatch.odds(e, 75) < 1.0, "no watch is ever sure (%d homes, %s: %.2f)" % [homes, kind, GameWatch.strength(e)])
	var open := _entry(TOWN)
	open["kind"] = "settled"
	ok(GameWatch.strength(open) < bare, "a settlement stands without walls")
	print("  defence of ten homes: %.2f bare, %.2f without walls, %.2f with a full watch" % [bare, GameWatch.strength(open), was])


## Two hundred houses, a hundred years each, with no watch, half a watch and a full one.
func test_rates() -> void:
	var d := _house()
	var seen := {}
	for policy in [0.0, 0.5, 1.0]:
		var came := 0
		var lost := 0
		var taken := 0
		var worst := 1 << 30
		for s in 200:
			d.seed_value = 5000 + s
			d.world.year = 20.0
			d.pending_event = {}
			d.kingdom = {"holdings": [_entry(TOWN)]}
			var h := _town(d)
			var before := -1000
			for y in 100:
				_write_watch(h, ceili(8.0 * policy), 1 if policy == 1.0 else -1)
				_years(d, 1.0)
				if GameWatch.waiting(d) != "":
					came += 1
					worst = mini(worst, GameKingdom._year(d) - before)
					before = GameKingdom._year(d)
					GameWatch.answer(d, "trust")
					d.pending_event = {}
					lost += int(int(GameWatch.of(h)["lost"]) == before)
					if GameWatch.occupied(h):
						taken += 1
						h.erase("watch")   # (freed at once, for the count)
				h["order"] = 60
				h["homes"] = 10
				h["chest"] = 1000
		seen[policy] = {"came": came / 200.0, "lost": float(lost) / came, "taken": taken / 200.0}
		ok(worst >= int(GameWatch.data()["invasion"]["rest"]), "never two within %d years (%d)" % [int(GameWatch.data()["invasion"]["rest"]), worst])
	print("  a century of a town of ten homes: ", seen)
	ok(seen[1.0]["lost"] < 0.25 and seen[1.0]["lost"] > 0.0, "a full watch loses fewer than one in four, and is never safe")
	ok(seen[0.0]["lost"] > seen[0.5]["lost"] and seen[0.5]["lost"] > seen[1.0]["lost"] and seen[0.0]["lost"] < 0.8, "a bare town falls at times, not always")
	ok(seen[0.0]["came"] > seen[1.0]["came"] and seen[1.0]["came"] >= 1.0 and seen[0.0]["came"] <= 5.0, "hosts are rare, and a good watch puts some off")
	ok(seen[0.0]["taken"] > seen[1.0]["taken"] and seen[0.0]["taken"] < 1.0, "a town is seldom taken, and least where it is kept")


func _write_watch(h: Dictionary, n: int, captain: int) -> void:
	GameWatch._write(h, {"n": n, "grade": 1 if n > 0 else 0, "captain": captain if n > 3 else -1})


## Told a whole year before it comes, one at most in a stretch of years, however long.
func test_told() -> void:
	var d := _house()
	var told_at := -1
	var stretches := 0
	for s in 40:
		d.seed_value = 100 + s
		d.world.year = 20.0
		d.pending_event = {}
		d.kingdom = {"holdings": [_entry(TOWN), _entry("brinehaven")]}
		told_at = -1
		for y in 60:
			var t := GameWatch.threat(d)
			if not t.is_empty() and told_at < 0:
				told_at = int(t["year"])
			var msgs := _years(d, 1.0)
			if GameWatch.waiting(d) != "":
				ok(told_at >= 0 and GameKingdom._year(d) - told_at >= 1 and msgs.any(func(m): return str(m).contains("has come to")), "told in %d, come in %d" % [told_at, GameKingdom._year(d)])
				GameWatch.answer(d, "trust")
				d.pending_event = {}
				told_at = -1
		# a long stretch at once
		d.world.year = 20.0
		d.kingdom = {"holdings": [_entry(TOWN), _entry("brinehaven")]}
		for k in 4:
			var lines := _years(d, 25.0)
			var n := lines.filter(func(m): return str(m).contains("has come to")).size()
			ok(n == 0 or (k > 0 and n == 1), "twenty five years at once bring one host at most, and none that was not told of before them")
			stretches += n
			if GameWatch.waiting(d) != "":
				GameWatch.answer(d, "trust")
				d.pending_event = {}
	ok(stretches > 0, "some came in the long stretches (%d)" % stretches)


## What is waiting is never written over; a siege, a young heir or another event keeps the host away, not for ever.
func test_waits() -> void:
	var d := _house()
	GameWatch._put_threat(d, TOWN, "bandits", "", 100, 19, -1, -1)
	d.pending_event = {"id": "wandering_peddler", "heir": d.heir.id, "stage": "choose"}
	var other := d.pending_event.duplicate()
	_years(d, 3.0)
	ok(d.pending_event == other and GameWatch.waiting(d) == "" and not GameWatch.threat(d).is_empty(), "another event is left alone, and the host waits")
	d.pending_event = {}
	d.saga["siege"] = {"year": 22}
	_years(d, 1.0)
	ok(GameWatch.waiting(d) == "", "nor does it come during a siege")
	d.saga.erase("siege")
	_years(d, 1.0)
	ok(GameWatch.waiting(d) == TOWN and d.pending_event["place"] == TOWN, "then it comes")
	ok(GameEvents.event_title(d) == "A Host before Ironford" and not GameEvents.event_text(d).contains("{"), "and the event names the town: %s" % GameEvents.event_text(d))
	for i in 3:
		ok(not GameEvents.choice_label(d, i).contains("{") and GameEvents.choice_label(d, i).length() > 10, GameEvents.choice_label(d, i))
	var told := _years(d, 1.0)
	ok(GameWatch.threat(d).is_empty() and d.pending_event.is_empty() and told.any(func(m): return str(m).contains("No word came")), "unanswered for a year, the watch stands on its own: %s" % str(told))
	# with the event let go by a damaged save there is no answer to a host that is not there
	GameEvents.begin(d, "town_invasion", "kingdom")
	GameEvents.drop_stale(d)
	ok(d.pending_event.is_empty(), "an event with no host behind it is dropped")


func test_outcomes() -> void:
	# held
	var d := _house(500)
	var h := _town(d)
	h["chest"] = 1000
	h["since"] = 20
	_watch(h, 8)
	_host_that(d, true)
	var chest := int(h["chest"])
	var order := int(h["order"])
	var out := _answer(d, "trust")
	ok(int(h["order"]) == order + 8 and int(h["chest"]) == chest and d.heir.gold == 500 and int(h["watch"]["n"]) == 8 and GameWatch.threat(d).is_empty(), "held: order up, nothing lost, nothing gained: %s" % str(out))
	ok(GameEvents.stage(d) == "result" and not str(d.pending_event["result"]["text"]).contains("{"), "and told on the event's page")
	GameEvents.dismiss(d)
	# lost
	d = _house(500)
	h = _town(d)
	h["chest"] = 1001
	h["since"] = 20
	_watch(h, 8)
	_host_that(d, false)
	chest = int(h["chest"])
	order = int(h["order"])
	var family := _else_of(d)
	out = _answer(d, "trust")
	ok(int(h["chest"]) == chest - ceili(chest / 2.0) and int(h["order"]) == order - 20 and int(h["homes"]) == 9 and int(h["watch"]["n"]) == 6 and int(h["watch"]["lost"]) == GameKingdom._year(d), "lost: %s" % str(h))
	ok(d.heir.gold == 500 and _else_of(d) == family, "the purse, the family, the companions and the home are not touched")
	ok(GameWatch.scarred(d, h) and not GameWatch.occupied(h), "it shows for the year, and is still the house's")
	d.pending_event = {}
	_years(d, 1.0)
	ok(int(h["homes"]) == 10 and int(h["watch"]["gone"]) == 0 and not GameWatch.scarred(d, h), "calm, its people come home")
	# paid off
	d = _house(50)
	h = _town(d)
	h["since"] = 20
	_host(d)
	h["chest"] = 0
	ok(GameWatch.price(d, h) == 144 and not GameEvents.choice_status(d, GameEvents.current(d)["choices"][2])["ok"] and GameEvents.choice_status(d, GameEvents.current(d)["choices"][0])["ok"], "what is not there cannot be paid; trusting always can")
	h["chest"] = 100
	order = int(h["order"])
	_answer(d, "pay")
	ok(int(h["chest"]) == 0 and d.heir.gold == 6 and int(h["order"]) == order - 5 and int(h["watch"]["bought"]) == 1 and GameWatch.threat(d).is_empty(), "the chest first, then the purse, for the agreed price")
	ok(GameWatch.price(d, h) == 216, "the next asks more")
	h["chest"] = 5000
	ok(GameWatch.price(d, h) == 2000, "and never less than two fifths of the chest")
	d.pending_event = {}
	h["chest"] = 0
	h["since"] = GameKingdom._year(d)
	GameWatch._write(h, {"n": 8, "grade": 1})
	_host_that(d, true)
	_answer(d, "trust")
	ok(int(h["watch"]["bought"]) == 0, "until one is beaten off")
	# the autopilot trusts the watch
	d = _house(9999)
	_host(d)
	var best := 0
	for i in 3:
		if GameEvents.outcome_value(d, GameEvents.current(d)["choices"][i]["outcomes"]["always"]) > GameEvents.outcome_value(d, GameEvents.current(d)["choices"][best]["outcomes"]["always"]):
			best = i
	ok(best == 0, "the autopilot leaves the town to its watch")


## Leading: a fight, fewer foes behind a better watch; beaten or fled, the town has exactly what trusting would have given it.
func test_lead() -> void:
	var counts: Array = []
	for n in [0, 8]:
		var d := _house()
		d.world.location = TOWN
		_watch(_town(d), n, 1 if n > 0 else 0, 1 if n > 0 else -1)
		_host(d, 125)
		var y := d.world.year
		_answer(d, "lead")
		ok(d.battle != null and d.battle_kind == "event" and d.kingdom["fight"] == {"id": TOWN, "for": "lead"} and d.world.year == y, "in the town itself the fight begins at once")
		counts.append(d.battle.enemies.size())
		ok(_years(d, 3.0).filter(func(m): return str(m).contains("gathers") or str(m).contains("No word")).is_empty() and not GameWatch.threat(d).is_empty(), "nothing else is decided while it is fought")
	ok(counts[0] > counts[1] and counts[1] == 1, "the watch takes the rest: %s" % str(counts))
	for held in [true, false]:
		for result in ["victory", "fled", "defeat"]:
			var d := _house()
			d.world.location = TOWN
			var h := _town(d)
			h["chest"] = 1000
			_host_that(d, held)
			var twin := GameDynasty.from_dict(JSON.parse_string(JSON.stringify(d.to_save())))
			_answer(twin, "trust")
			_answer(d, "lead")
			var gold := d.heir.gold
			d.battle.result = result
			var msgs: Array = []
			d.battle = null
			GameKingdom.after_fight(d, result, msgs)
			var alike := JSON.stringify(_town(d)) == JSON.stringify(_town(twin))
			if result == "victory":
				ok(int(h["order"]) == 68 and int(h["chest"]) > 900 and d.heir.gold == gold and GameWatch.threat(d).is_empty(), "won: the town holds, and pays nothing for it: %s" % str(msgs))
			else:
				ok(alike and GameWatch.threat(d).is_empty(), "%s: the town has what trusting gives (%s)" % [result, "held" if held else "lost"])
	# from afar the ride takes its years, and they are lived
	var r := _house()
	r.world.location = "brinehaven"
	var h := _town(r)
	h["x"] = 60000
	_host(r)
	var years := GameWatch.ride(r, h)
	ok(years > 1.0 and years <= 3.0, "a far town is a ride of %.1f years" % years)
	var age := r.heir.age
	_answer(r, "lead")
	ok(r.state != "life" or (is_equal_approx(r.heir.age - age, years) and r.battle != null), "which the heir lives through before the fight")


## Lost twice: held against the house, warned each year, won back by a fight or gone after ten years.
func test_taken() -> void:
	var d := _house()
	var h := _town(d)
	h["chest"] = 800
	h["order"] = 90
	GameWatch._write(h, {"n": 8, "grade": 1})
	_host_that(d, false)
	h["watch"]["lost"] = GameKingdom._year(d) - 7
	var out := _answer(d, "trust")
	d.pending_event = {}
	ok(GameWatch.occupied(h) and int(h["watch"]["n"]) == 0 and str(out).contains("fallen twice"), "the second loss within ten years: %s" % str(out))
	ok(GameKingdom.holds(d, TOWN) and not GameKingdom.rules(d, TOWN) and GameKingdom.dues(d, h) == 0 and not GameKingdom.set_tax(d, TOWN, "low")["ok"] and not GameKingdom.feast(d, TOWN)["ok"]
		and not GameKingdom.put_in(d, TOWN)["ok"] and not GameKingdom.give_up(d, TOWN)["ok"] and not GameWatch.hire(d, TOWN)["ok"], "it pays nothing and hears nobody")
	d.world.location = TOWN
	ok(GameKingdom.mult(d, "price_mult") == 1.0 and GameKingdom.say(d, {"place": TOWN}, 0) == "" and not KingdomArt.flies(d, {"k": "jamb", "p": TOWN}), "no discount, no greeting, no banner")
	ok(GameCouncil.holds(d, "town_taken") and GameWatch.map_note(d, h).contains("win it back"), "the council and the map say so")
	var saved := JSON.stringify(d.to_save())
	var chest := int(h["chest"])
	var gold := d.heir.gold
	var warned := 0
	var n := 0
	while GameKingdom.holds(d, TOWN) and n < 40:
		warned += int(_years(d, 1.0).any(func(m): return str(m).contains("left to win it back") or str(m).contains("last year to win")))
		n += 1
	ok(n == 10 and warned == 9 and d.kingdom.is_empty() and d.heir.gold == gold and int(h["chest"]) == chest, "gone after ten years, told in each (%d, %d)" % [n, warned])
	# won back
	var e := GameDynasty.from_dict(JSON.parse_string(saved))
	ok(JSON.stringify(e.to_save()) == saved and GameWatch.occupied(_town(e)), "an occupied town is saved")
	e.world.location = TOWN
	var k := _town(e)
	ok(GameWatch.win_back(e, TOWN)["ok"] and e.battle != null and e.battle.enemies.size() == 3 and e.kingdom["fight"] == {"id": TOWN, "for": "free"}, "the heir fights for it at its gates")
	e.battle = null
	GameKingdom.after_fight(e, "fled", [])
	ok(GameWatch.occupied(k) and GameWatch.win_back_error(e, TOWN) != "" and GameKingdom._year(e) == int(k["watch"]["tried"]), "beaten, it is still held, and the heir cannot try again this year")
	e.world.year += 1.0
	ok(GameWatch.win_back(e, TOWN)["ok"], "next year they can")
	e.battle = null
	var msgs: Array = []
	GameKingdom.after_fight(e, "victory", msgs)
	ok(not GameWatch.occupied(k) and GameKingdom.rules(e, TOWN) and int(k["order"]) >= 40 and GameWatch.threat(e).is_empty() and str(msgs).contains("is free"), "won, it is the house's again: %s" % str(msgs))
	# the last year may run out during the fight: what is won in it counts
	GameWatch._write(k, {"taken": GameKingdom._year(e) - 9, "foe": "bandits"})
	ok(GameWatch.win_back(e, TOWN)["ok"], "in the last year too")
	e.battle = null
	_years(e, 1.0)
	GameKingdom.after_fight(e, "victory", [])
	ok(GameKingdom.rules(e, TOWN), "and it is not lost while it is fought for")
	# a host is never sent against an occupied town, nor a tiny one
	GameWatch._write(k, {"taken": 25, "foe": "bandits"})
	ok(GameWatch.chance(k, 30) == 0.0 and GameWatch.chance(_entry(TOWN, 2), 30) == 0.0 and GameWatch.chance(_entry(TOWN, 3), 30) > 0.0, "and none comes against it, or against two houses")


func test_rivals() -> void:
	var d := _house()
	ok(GameRaids.new_rules(d), "a new house has the rivals' rules")
	var id := str(GameRivals.ids()[0])
	GameRivals.shift(d, id, -100, "blood")
	ok(GameWatch._hostile(d, id), "a house that hates the family")
	var kinds := {}
	for s in 300:
		var r := RandomNumberGenerator.new()
		r.seed = s
		var k := GameWatch._kind(d, _town(d), r)
		kinds[k] = int(kinds.get(k, 0)) + 1
	ok(int(kinds.get("rivals", 0)) > 60 and int(kinds.get("bandits", 0)) > 20 and kinds.size() >= 3, "sends its riders among the others: %s" % str(kinds))
	GameWatch._put_threat(d, TOWN, "rivals", id, 100, 19, -1, -1)
	ok(GameWatch.host(d).contains(GameRivals.house_name(d, id)), "by name: %s" % GameWatch.host(d))
	GameRivals.shift(d, id, 200)
	var told := _years(d, 1.0)
	ok(GameWatch.threat(d).is_empty() and d.pending_event.is_empty() and str(told).contains("made its peace"), "and calls them back when it is won round: %s" % str(told))
	GameRivals.shift(d, id, -200, "blood")
	d.world.year = 40.0
	_host(d, 100, "rivals", id)
	var was := int(d.rival_log["feel"][id])
	_town(d)["chest"] = 5000
	_answer(d, "pay")
	ok(int(d.rival_log["feel"][id]) == mini(100, was + 30), "a house that is paid thinks better of the family")


func test_young() -> void:
	var d := _house()
	GameWatch._put_threat(d, TOWN, "bandits", "", 100, 19, -1, -1)
	d.heir.age = 12.0
	var h := _town(d)
	for y in 4:
		d.heir.age += 1.0
		_years(d, 1.0)
	ok(d.pending_event.is_empty() and not GameWatch.threat(d).is_empty(), "no host comes while the heir is a child")
	ok(not GameWatch.hire(d, TOWN)["ok"] and GameWatch.hire_error(d, TOWN) == GameKingdom.young_error(d) and not GameWatch.win_back(d, TOWN)["ok"], "who hires nobody either")
	d.kingdom.erase("threat")
	GameWatch._write(h, {"taken": 24, "foe": "bandits"})
	d.heir.age = 5.0
	for y in 12:
		d.heir.age += 1.0
		_years(d, 1.0)
	ok(GameKingdom.holds(d, TOWN) and GameWatch.years_left(h, GameKingdom._year(d)) == 10, "a child's years do not count against the ten")


## A house on the Charter's laws plays as it did, until it adopts the new.
func test_laws() -> void:
	var d := _house()
	d.kingdom_gen = 1
	ok(not GameWatch.hire(d, TOWN)["ok"], "the old laws know no watch")
	for y in 300:
		_years(d, 1.0)
	ok(d.pending_event.is_empty() and not d.kingdom.has("threat") and not _town(d).has("watch"), "and no host in three hundred years")
	var back := GameDynasty.from_dict(JSON.parse_string(JSON.stringify(d.to_save())))
	ok(back.kingdom_gen == 1 and back.kingdom.keys() == ["holdings"], "a stage 1 save stays one")
	d.heir.age = 12.0
	ok(not GameKingdom.adopt(d)["ok"], "a child adopts nothing")
	d.heir.age = 30.0
	ok(GameKingdom.adopt(d)["ok"] and d.kingdom_gen == GameKingdom.CURRENT and not GameKingdom.adopt(d)["ok"], "adopted once")
	for y in 5:
		_years(d, 1.0)
		ok(GameWatch.waiting(d) == "", "years of peace first")
	ok(GameWatch.hire(d, TOWN)["ok"], "and a watch may be hired")
	var none := GameDynasty.new_game(3, "Tess", "warrior", "faetouched", "human")
	ok(not GameKingdom.adopt(none)["ok"] and none.kingdom_gen == 0 and not none.to_dict().has("kingdom_gen") and not none.to_dict().has("kingdom"), "a house with no town has nothing to adopt and saves nothing")


func test_save() -> void:
	var d := _house()
	var h := _town(d)
	GameWatch.hire(d, TOWN, 4)
	GameWatch.captain(d, TOWN)
	_host(d)
	var text := JSON.stringify(d.to_save())
	var back := GameDynasty.from_dict(JSON.parse_string(text))
	ok(JSON.stringify(back.to_save()) == text and GameWatch.waiting(back) == TOWN and GameWatch.captain_name(back, _town(back)) == GameWatch.captain_name(d, h), "a watch, its captain and a waiting host come back to the byte")
	ok(GameEvents.event_title(back) == "A Host before Ironford", "with the event's words")
	# saved in the fight, and the fight lost with the save: the host asks again
	d.world.location = TOWN
	_answer(d, "lead")
	var raw: Dictionary = JSON.parse_string(JSON.stringify(d.to_save()))
	var fought := GameDynasty.from_dict(raw.duplicate(true))
	ok(fought.battle == null or fought.kingdom.has("fight"), "the fight is saved with what it is for")
	raw.erase("battle")
	raw["pending_event"] = {}
	var gone := GameDynasty.from_dict(raw)
	ok(gone.battle == null and not gone.kingdom.has("fight") and not GameWatch.threat(gone).is_empty(), "without it the host is still there")
	_years(gone, 1.0)
	ok(GameWatch.waiting(gone) == TOWN, "and asks again")
	GameWatch._put_threat(d, "", "", "", 0, -1, -1, 21)
	ok(GameKingdom.load_state(JSON.parse_string(JSON.stringify(d.kingdom)))["threat"]["last"] == 21, "the year of the last one is kept")
	# giving the town up, or losing it, calls the host off
	d = _house()
	GameWatch._put_threat(d, TOWN, "bandits", "", 100, 19, -1, -1)
	ok(GameKingdom.give_up(d, TOWN)["ok"] and d.kingdom.is_empty(), "with the last town gone nothing is kept")


func test_damaged() -> void:
	var good := _house()
	GameWatch.hire(good, TOWN, 4)
	_host(good)
	var raw: Dictionary = good.to_save()
	for junk in [null, 5, "x", [], {}, -7, 1e30, NAN, true, {"n": "many"}, [[]]]:
		for path in [["watch"], ["watch", "n"], ["watch", "grade"], ["watch", "captain"], ["watch", "taken"], ["watch", "lost"], ["watch", "foe"], ["watch", "gone"]]:
			var r := raw.duplicate(true)
			var at: Dictionary = r["kingdom"]["holdings"][0]
			for i in path.size() - 1:
				at = at[path[i]]
			at[path[-1]] = junk
			_survives(r, "%s = %s" % [str(path), str(junk)])
		for key in ["id", "foe", "rival", "force", "year", "come", "last"]:
			var r := raw.duplicate(true)
			r["kingdom"]["threat"][key] = junk
			_survives(r, "threat.%s = %s" % [key, str(junk)])
		var t := raw.duplicate(true)
		t["kingdom"]["threat"] = junk
		_survives(t, "threat = %s" % str(junk))
		var f := raw.duplicate(true)
		f["kingdom"]["fight"] = junk
		_survives(f, "fight = %s" % str(junk))
	var far := raw.duplicate(true)
	far["kingdom"]["holdings"][0]["watch"]["taken"] = 90000
	far["kingdom"]["threat"]["last"] = 90000
	var d := GameDynasty.from_dict(far)
	ok(GameWatch.years_left(_town(d), GameKingdom._year(d)) == 10 and d.kingdom.get("threat", {}).get("last", 0) <= GameKingdom._year(d), "years to come are brought back to now")


func _survives(raw: Dictionary, what: String) -> void:
	var d := GameDynasty.from_dict(JSON.parse_string(JSON.stringify(raw)))
	ok(d != null, "%s loads" % what)
	if d == null:
		return
	GameEvents.drop_stale(d)
	var h := _town(d)
	ok(not h.is_empty() and GameWatch.strength(h) >= 0.0 and GameWatch.strength(h) < 1.0, "%s: the town is there" % what)
	if GameWatch.waiting(d) != "":
		GameWatch.answer(d, "trust")
		d.pending_event = {}
	_years(d, 1.0)
	ok(JSON.stringify(GameKingdom.load_state(JSON.parse_string(JSON.stringify(d.kingdom)))) == JSON.stringify(d.kingdom), "%s: and is whole after a year" % what)


## Nothing is gained by hiring late, paying always or asking for trouble.
func test_no_gain() -> void:
	var d := _house()
	var h := _town(d)
	var gold := d.heir.gold
	GameWatch.hire(d, TOWN, 4)
	GameWatch.dismiss(d, TOWN, 4)
	ok(gold - d.heir.gold == 4 * 3, "hired on the eve and let go the day after, a year's pay is gone")
	for homes in [3, 10, 24, 60]:
		for chest in [0, 100, 5000]:
			var e := _entry(TOWN, homes)
			e["chest"] = chest
			_watch(e, GameWatch.full(e, 1), 1)
			ok(GameWatch.price(d, e) >= GameWatch.wages(d, e), "paying a host off is never cheaper than a year of a full watch (%d homes, %d gold)" % [homes, chest])
	# holding never adds a coin anywhere
	for how in ["trust", "pay"]:
		for held in [true, false]:
			var e := _house(5000)
			var k := _town(e)
			k["chest"] = 700
			_watch(k, 8)
			_host_that(e, held)
			var before := e.heir.gold + int(k["chest"])
			var more := [e.heir.xp, e.heir.level, JSON.stringify(e.stores), e.heir.inventory.size()]
			_answer(e, how)
			ok(e.heir.gold + int(k["chest"]) <= before and [e.heir.xp, e.heir.level, JSON.stringify(e.stores), e.heir.inventory.size()] == more, "%s brings no gold, XP or goods" % how)
	# a hired watch makes nobody in the family stronger
	var hp := d.heir.max_hp()
	_watch(h, 12, 2, 1)
	d.heir.refresh_derived()
	ok(d.heir.max_hp() == hp, "nor any strength")


func test_dice() -> void:
	var d := _house()
	GameWatch.hire(d, TOWN, 4)
	var state := d.rng.state
	for y in 200:
		_years(d, 1.0)
		if GameWatch.waiting(d) != "":
			GameWatch.answer(d, "trust")
			d.pending_event = {}
	ok(d.rng.state == state, "two hundred years draw none of the dynasty's dice")
	var a := _house()
	var b := _house()
	for y in 60:
		_years(a, 1.0)
		_years(b, 1.0)
	ok(JSON.stringify(a.kingdom) == JSON.stringify(b.kingdom), "and the same house has the same years")


func test_event_only_by_years() -> void:
	var d := _house()
	var ev := GameEvents.event_def("town_invasion")
	ok(not GameEvents.is_eligible(d, ev), "nobody meets a host by exploring")


# ---------------------------------------------------------------- the open world

func test_posts() -> void:
	var d := _house()
	var h := _town(d)
	var sb := GameSandbox.start(d)
	ok(GameTownGuard.walkers(sb, float(h["x"]), float(h["z"]), 40.0).is_empty(), "no watch, nobody drawn")
	for n in [1, 4, 12]:
		_watch(h, n, 2)
		var who := GameTownGuard.walkers(sb, float(h["x"]), float(h["z"]), 40.0)
		ok(who.size() == mini(n, 8), "%d of %d are drawn" % [who.size(), n])
		var at := {}
		for w in who:
			var t := Vector2i(floori(float(w["x"])), floori(float(w["z"])))
			ok(GameWalls.inside(TOWN, t) and not GameWalls.blocks(t.x, t.y) and not GameTown.blocks(t.x, t.y) and GameHomeGuard._height(GamePath.world_ground(d), t) != null, "%s stands in the town" % w["id"])
			at[t] = true
		ok(at.size() == who.size(), "none on another")
	ok(GameTownGuard.walkers(sb, float(h["x"]) + 5000.0, float(h["z"]), 40.0).is_empty(), "nor any from afar")
	ok(GameTownGuard.fires_in(d, Rect2i(int(h["x"]) - 60, int(h["z"]) - 60, 120, 120)).is_empty(), "no fires in peace")
	GameWatch._put_threat(d, TOWN, "bandits", "", 100, 20, -1, -1)
	ok(GameTownGuard.fires_in(d, Rect2i(int(h["x"]) - 60, int(h["z"]) - 60, 120, 120)).size() >= 1, "watch fires when one is told of")
	ok(GameTownGuard.scars_in(d, Rect2i(int(h["x"]) - 60, int(h["z"]) - 60, 120, 120)).is_empty(), "no boards")
	h["watch"]["lost"] = GameKingdom._year(d)
	ok(GameTownGuard.scars_in(d, Rect2i(int(h["x"]) - 60, int(h["z"]) - 60, 120, 120)).size() >= 1 and WatchArt.props(d, Rect2i(int(h["x"]) - 60, int(h["z"]) - 60, 120, 120), Color.WHITE).size() >= 2, "until it has fallen")
	d.kingdom = {}
	ok(GameTownGuard.walkers(sb, float(h["x"]), float(h["z"]), 40.0).is_empty() and GameTownGuard.fires_in(d, Rect2i(0, 0, 1, 1)).is_empty() and not GameTownGuard.tick(sb), "nothing at all without a town")


func _by_gate(d: GameDynasty) -> GameSandbox:
	var sb := GameSandbox.start(d)
	sb.heir = GameWalls.gates(TOWN)[0]["inner"]
	sb.creatures = []
	sb.rest_until = INF
	return sb


func _step(sb: GameSandbox) -> void:
	sb.creatures = []
	sb.rest_until = INF
	sb.step(1)


## The host at the gate: seen, met, asked, and gone as it was settled.
func test_field() -> void:
	for n in [6, 0]:
		var d := _house()
		_watch(_town(d), n)
		_host(d)
		var sb := _by_gate(d)
		var state := d.rng.state
		var most := 0
		var gate: Dictionary = GameWalls.gates(TOWN)[0]
		var spawned := false
		for i in 400:
			var was := int(sb.standoff.get("i", 0))
			_step(sb)
			most = maxi(most, int(sb.standoff.get("i", 0)) - was)
			if sb.standoff.has("n") and not spawned:
				spawned = true
				for f in sb.standoff["foes"]:
					ok(Vector2((f["at"] as Vector2i) - (gate["centre"] as Vector2i)).dot(Vector2(gate["dir"])) > 0.0, "they come from outside the wall")
			if GameTownGuard.ready(sb):
				break
		ok(GameTownGuard.ready(sb), "with a watch of %d the event asks (%s)" % [n, str(sb.standoff.get("phase", ""))])
		ok(GameWatch.waiting(d) == TOWN and most <= 50, "nothing is settled by it, and no tick reads more than fifty tiles (%d)" % most)
		if n > 0:
			ok(int(sb.standoff["met"]) > 0 and GameHomeGuard.marks(sb).any(func(m): return m["foe"]) and GameHomeGuard.marks(sb).any(func(m): return str(m["key"]).begins_with("vwatch:")), "they have come to blows, and are marked")
			ok(GameHomeGuard.figures(sb).size() == 4 and GameTownGuard.walkers(sb, float(sb.heir.x), float(sb.heir.y), 30.0).size() == 6, "four raiders and six of the watch, each once")
			var level := GameWatch.host_level(d, _town(d))
			ok(GameHomeGuard.raiders(sb).size() == 4 and GameHomeGuard.raiders(sb).all(func(a): return int(a["level"]) == level) and GameHomeGuard.about(sb).contains(str(_town(d)["name"])), "each raider has a name, a level and a line (%s)" % GameHomeGuard.about(sb))
			var led := GameDynasty.from_dict(JSON.parse_string(JSON.stringify(d.to_save())))
			GameWatch.begin_fight(led)
			ok(led.battle != null and led.battle.enemies.all(func(e): return absf(float(e["level"]) - float(level)) <= 0.1 * float(level) + 1.0), "and leading the defence meets foes of about that level (%d)" % level)
		var twin := GameDynasty.from_dict(JSON.parse_string(JSON.stringify(d.to_save())))
		_answer(twin, "trust")
		_answer(d, "trust")
		ok(JSON.stringify(_town(d)) == JSON.stringify(_town(twin)), "seen or not, it comes out the same")
		d.pending_event = {}
		for i in 400:
			_step(sb)
			if sb.standoff.is_empty():
				break
		ok(sb.standoff.is_empty() and GameHomeGuard.figures(sb).is_empty(), "and the field is empty again")
		ok(not d.to_save().has("standoff"), "with nothing of it saved")
	# walking away
	var d := _house()
	_watch(_town(d), 6)
	_host(d)
	var sb := _by_gate(d)
	for i in 60:
		_step(sb)
	ok(not sb.standoff.is_empty() and GameTownGuard.tick(sb, true) and sb.standoff.is_empty() and GameWatch.waiting(d) == TOWN, "from the family's boat no one sees it, and it waits")
	for i in 5:
		_step(sb)
	ok(not sb.standoff.is_empty(), "back on the ground it is there again")
	sb.heir = Vector2i(int(_town(d)["x"]) + 400, int(_town(d)["z"]))
	GameTownGuard.tick(sb)
	ok(sb.standoff.is_empty() and GameWatch.waiting(d) == TOWN and not GameTownGuard.ready(sb), "the heir who walks away leaves it waiting")
	# a raid on the home is still the home's
	d.kingdom.erase("threat")
	d.pending_event = {}
	ok(not GameTownGuard.tick(sb), "and with no host the ground is the home's guards' again")


## After a fight the heir led: won, the field is empty; lost, the host is seen to do as it was reckoned.
func test_field_same() -> void:
	for result in ["victory", "defeat"]:
		var d := _house()
		d.world.location = TOWN
		_watch(_town(d), 6)
		_host_that(d, false)
		var sb := _by_gate(d)
		for i in 400:
			_step(sb)
			if GameTownGuard.ready(sb):
				break
		_answer(d, "lead")
		d.battle = null
		GameKingdom.after_fight(d, result, [])
		GameTownGuard.after_fight(sb)
		ok(str(sb.standoff.get("how", "")) == ("fought" if result == "victory" else "taken"), "%s: %s" % [result, str(sb.standoff.get("how", ""))])


# ---------------------------------------------------------------- the panel and the screen

func _words(n: Node) -> String:
	var out := ""
	for l in n.find_children("*", "Label", true, false):
		out += (l as Label).text + "\n"
	for b in n.find_children("*", "Button", true, false):
		out += (b as Button).text + "\n"
	return out


func _panel(d: GameDynasty) -> Control:
	var p: Control = KingdomPanel.new()
	p.dynasty = d
	p.place = TOWN
	root.add_child(p)
	await process_frame
	return p


func _press(p: Node, node_name: String) -> void:
	var b := p.find_child(node_name, true, false) as Button
	ok(b != null and not b.disabled, "%s can be pressed" % node_name)
	if b != null and not b.disabled:
		b.grab_focus()
		b.pressed.emit()
	await process_frame
	await process_frame


func test_panel() -> void:
	root.size = Vector2i(1280, 720)
	var d := _house(5000)
	d.kingdom_gen = 1
	var p: Control = await _panel(d)
	ok(p.find_child("Hire_ironford", true, false) == null and _words(p).contains("new laws"), "on the old laws there is no watch, only the offer")
	await _press(p, "Adopt")
	ok(d.kingdom_gen == 1 and p.get_viewport().gui_get_focus_owner() == p.find_child("AskNo", true, false), "which asks first, with No in hand")
	await _press(p, "AskYes")
	ok(d.kingdom_gen == GameKingdom.CURRENT and p.find_child("Adopt", true, false) == null, "then they are the house's")
	ok(_words(p).contains("has no watch"), "a town without one says so")
	await _press(p, "Hire_ironford")
	ok(int(_town(d)["watch"]["n"]) == 1 and _words(p).contains("1 militia keep Ironford") and p.get_viewport().gui_get_focus_owner() == p.find_child("Hire_ironford", true, false), "one is hired from it, and the focus stays")
	GameWatch.hire(d, TOWN, 3)
	p._build()
	await _press(p, "Captain_ironford")
	ok(int(_town(d)["watch"]["captain"]) >= 0 and _words(p).contains("under Captain"), "a captain is made")
	ok((p.find_child("Raise_ironford", true, false) as Button).disabled and (p.find_child("Hire_ironford", true, false) as Button).disabled, "what cannot be done yet is shut, with its reason")
	await _press(p, "Dismiss_ironford")
	ok(int(_town(d)["watch"]["n"]) == 3, "and one let go")
	GameWatch._put_threat(d, TOWN, "beasts", "", 90, 20, -1, 0)
	p._build()
	ok(_words(p).contains("is gathering against Ironford") and p.find_child("Decide_ironford", true, false) == null, "a host is told of on the card")
	ok(GameCouncil.holds(d, "town_threatened") and GameWatch.map_note(d, _town(d)).contains("gathering"), "by the council and on the map")
	_years(d, 1.0)
	p._build()
	await _press(p, "Decide_ironford")
	var e: Control = p.find_child("TownEvent", true, false)
	ok(e != null and e.find_child("Defence", true, false) != null and _words(e).contains("Ironford"), "come, it can be answered from there, with the town's odds: %s" % _words(e))
	e._choose(0)
	e._continue()
	await process_frame
	ok(not d.has_pending_event() and GameWatch.threat(d).is_empty(), "and is")
	var h := _town(d)
	GameWatch._write(h, {"n": 0, "taken": GameKingdom._year(d), "foe": "dead"})
	d.world.location = TOWN
	p._build()
	ok(_words(p).contains("held by a host of the dead") and p.find_child("Tax_low_ironford", true, false) == null and p.find_child("Manage_ironford", true, false) == null, "a taken town shows who holds it and the years left: %s" % _words(p))
	(p.find_child("Free_ironford", true, false) as Button).pressed.emit()
	await process_frame
	ok(d.battle != null and not is_instance_valid(p), "and the fight for it begins from there")


func test_screen() -> void:
	root.size = Vector2i(1280, 720)
	for choice in [0, 1]:
		var app: Node = GameApp.new()
		root.add_child(app)
		for _i in 4:
			await process_frame
		app.new_game("Tess", "warrior", "faetouched", 77, "human")
		var d: GameDynasty = app.dynasty
		d.pending_event = {}
		d.heir.age = 30.0
		d.world.year = 20.0
		d.kingdom_gen = GameKingdom.CURRENT
		d.kingdom = {"holdings": [_entry(TOWN)]}
		_watch(_town(d), 6)
		app.show_sandbox()
		var scr: Control = app.current
		_host(d)
		scr.sb.heir = GameWalls.gates(TOWN)[0]["inner"]
		for _i in 900:
			scr.sb.creatures = []
			scr.sb.rest_until = INF
			scr._process(0.25)
			if RaidArt.asking(scr):
				break
		ok(RaidArt.asking(scr), "the event opens over the map")
		await process_frame
		var p: Control = scr.get_node("RaidEvent")
		p._choose(choice)
		p._continue()
		await process_frame
		for _i in 4:
			scr._process(0.1)
		if choice == 0:
			ok(scr.sb.standoff.get("phase", "") == "end" and scr._fight == null, "answered, the map goes on")
		else:
			ok(scr._fight != null or d.battle != null, "the fight is played over the map")
		app.queue_free()
		await process_frame
