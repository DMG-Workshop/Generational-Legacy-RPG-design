## The kingdom's fifth stage, Alliances (GameLeague, the Kingdom panel's section): what a town is like whichever is asked first, the bond by
## envoy, call and need, trade and alliance and what they bring, riders who help and never suffice, what allies ask and every answer to it,
## one kingdom event a year, broken words, the older laws kept until the new are adopted, saves, and nothing gained by any of it.
## Run: godot --headless --path . -s res://tests/test_game_league.gd
extends SceneTree

const KingdomPanel := preload("res://ui/play/kingdom_panel.gd")
const EventPanel := preload("res://ui/play/event_panel.gd")
const UiSettings := preload("res://ui/play/ui_settings.gd")
const TOWN := "ironford"
const ALLY := "brinehaven"
const OTHER := "kingshold"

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
	GameDynasty.save_path = "user://test_league.json"
	UiSettings.path = "user://test_league_settings.cfg"
	for t in ["test_data", "test_profile", "test_bond", "test_who", "test_need", "test_need_fight", "test_pacts", "test_feud", "test_break", "test_fade", "test_trade", "test_riders", "test_requests", "test_answers", "test_ask_fight",
			"test_one_a_year", "test_not_over", "test_heirs", "test_leaving", "test_laws", "test_none", "test_work", "test_no_gain", "test_dice", "test_save", "test_damaged", "test_world", "test_map"]:
		call(t)
	await test_panel()
	print("league tests: %d checks, %d failures" % [checks, fails])
	quit(1 if fails > 0 else 0)


func _entry(id: String, homes: int = 10) -> Dictionary:
	var a := GameWorldGen.anchor(id)
	return {"id": id, "kind": "town", "name": str(GameWorld.place(id)["name"]), "x": int(a["x"]), "z": int(a["z"]), "arch": id, "since": 0, "paid": 3000, "homes": homes, "order": 60, "low": 0, "tax": "fair", "share": 0, "chest": 0, "feast": -1}


## A house that holds Ironford and knows Brinehaven and Kingshold.
func _house(gold: int = 100000, seed_value: int = 7) -> GameDynasty:
	var d := GameDynasty.new_game(seed_value, "Tess", "warrior", "faetouched", "human")
	d.pending_event = {}
	d.heir.gold = gold
	d.heir.age = 30.0
	d.world.year = 40.0
	for id in [ALLY, OTHER, "hearthmere"]:
		d.world.visit(id)
	d.world.location = "hearthmere"
	d.kingdom_gen = GameKingdom.CURRENT
	d.kingdom = {"holdings": [_entry(TOWN)]}
	return d


func _pact(d: GameDynasty, id: String = ALLY, kind: String = "ally", bond: int = 80, more: Dictionary = {}) -> Dictionary:
	var p := GameLeague._open(d, id)
	p.merge({"bond": bond, "kind": kind, "since": 30, "seen": GameKingdom._year(d)}, true)
	p.merge(more, true)
	return p


func _years(d: GameDynasty, n: float) -> Array:
	var msgs: Array = []
	d.world.year += n
	GameKingdom.on_years(d, n, msgs)
	return msgs


## An ally's envoy waits for an answer.
func _asks(d: GameDynasty, event: String, n: int = 0) -> void:
	var y := GameKingdom._year(d)
	GameLeague._put_request(d, ALLY, event, n, y, y)
	GameLeague._come(d, GameLeague.pact(d, ALLY), [])


func _choose(d: GameDynasty, how: String) -> Array:
	var cs: Array = GameEvents.current(d)["choices"]
	for i in cs.size():
		if str(GameEvents.outcome_for(cs[i], "always")["aid_ally"]) == how:
			return GameEvents.resolve(d, i)
	return []


func _has(list: Array, words: String) -> bool:
	return list.any(func(m): return str(m).contains(words))


# ---------------------------------------------------------------- what a town is like

func test_data() -> void:
	ok(GameLeague.validate().is_empty(), "the data is sound: %s" % str(GameLeague.validate()))
	var good: Dictionary = GameLeague.data()
	for path in [["trade", "top"], ["ally", "bare_max"], ["asks", "refused"], ["bond", "broken_years"]]:
		var bad := good.duplicate(true)
		bad[path[0]][path[1]] = {"top": 9, "bare_max": 0.8, "refused": 5, "broken_years": 0}[path[1]]
		GameLeague._cache = bad
		ok(not GameLeague.validate().is_empty(), "%s out of bounds is a problem" % str(path))
	GameLeague._cache = good


func test_profile() -> void:
	var d := _house()
	var ids := [ALLY, OTHER, "hearthmere", "far:9:4:town:0", "far:-3:12:town:0"]
	var one := ids.map(func(i): return JSON.stringify(GameLeague.profile(d, i)))
	ids.reverse()
	var two := ids.map(func(i): return JSON.stringify(GameLeague.profile(d, i)))
	two.reverse()
	ok(one == two, "a town is the same whichever is asked first")
	ids.reverse()
	var back := GameDynasty.from_dict(JSON.parse_string(JSON.stringify(d.to_save())))
	ok(ids.map(func(i): return JSON.stringify(GameLeague.profile(back, i))) == one, "and after a reload")
	var seen := {}
	var rulers := {}
	for i in 200:
		var w := GameLeague.profile(d, "far:%d:3:town:0" % i)
		seen[w["temper"]] = int(seen.get(w["temper"], 0)) + 1
		ok(int(w["start"]) >= 10 and int(w["start"]) <= 30 and GameLeague.data()["tempers"][w["temper"]]["needs"].has(w["need"]), "its first bond and need are of its temper")
	ok(seen.size() == 4 and seen.values().min() >= 25, "every temper is met: %s" % str(seen))
	for y in range(0, 120):
		rulers[GameLeague.profile(d, ALLY, y)["ruler"]] = true
	ok(rulers.size() >= 3 and rulers.size() <= 6, "a ruler lasts about a generation")
	ok(GameLeague.profile(d, ALLY, 30)["need"] == GameLeague.profile(d, ALLY, 32)["need"], "a need lasts three years")


# ---------------------------------------------------------------- the bond

func test_bond() -> void:
	var d := _house(1000)
	var start := int(GameLeague.profile(d, ALLY)["start"])
	var res := GameLeague.envoy(d, ALLY)
	var p := GameLeague.pact(d, ALLY)
	ok(res["ok"] and int(p["bond"]) == start + 8 and d.heir.gold == 1000 - GameLeague.envoy_gold(d) and str(p["kind"]) == "met", "an envoy opens it from home: %s" % str(res))
	ok(p.keys() == ["id", "name", "x", "z", "arch"] + GameLeague.BLANK.keys(), "written in a fixed order")
	ok(not GameLeague.envoy(d, ALLY)["ok"] and d.heir.gold == 1000 - GameLeague.envoy_gold(d), "one a year")
	ok(not GameLeague.call_on(d, ALLY, "hearthmere")["ok"], "a call is made there")
	res = GameLeague.call_on(d, ALLY, ALLY)
	ok(res["ok"] and int(p["bond"]) == start + 13 and str(res["message"]).contains(str(GameLeague.profile(d, ALLY)["ruler"])), "by the heir in person, who hears a word: %s" % res["message"])
	ok(not GameLeague.call_on(d, ALLY, ALLY)["ok"], "once a year too")
	d.heir.gold = 10
	_years(d, 1.0)
	ok(not GameLeague.envoy(d, ALLY)["ok"] and not GameLeague.call_on(d, ALLY, ALLY)["ok"], "and both cost gold")
	d.heir.gold = 100000
	for y in 30:
		_years(d, 1.0)
		GameLeague.envoy(d, ALLY)
	ok(int(p["bond"]) == 100, "never over 100")


func test_who() -> void:
	var d := _house()
	ok(not GameLeague.envoy(d, "whitehold")["ok"] or "whitehold" in d.world.visited, "nobody deals with a town they have not seen")
	ok(not GameLeague.envoy(d, "far:900:900:town:0")["ok"] and not GameLeague.envoy(d, "nowhere")["ok"] and not GameLeague.envoy(d, "")["ok"], "nor with one that is none")
	ok(not GameLeague.envoy(d, TOWN, TOWN)["ok"], "nor with the house's own")
	ok(not GameLeague.envoy(d, "own:abc")["ok"], "nor with one raised from a ruin")
	d.heir.age = 12.0
	ok(not GameLeague.envoy(d, ALLY)["ok"], "a child deals with nobody")
	d.heir.age = 30.0
	d.kingdom = {}
	ok(not GameLeague.envoy(d, ALLY)["ok"] and d.kingdom.is_empty(), "nor does a house without a town")
	d = _house()
	var n := 0
	for id in GameTown.towns():
		if id != TOWN and not GameFarTravel.is_far_town(str(id)):
			d.world.visit(str(id))
			n += int(bool(GameLeague.envoy(d, str(id))["ok"]))
	ok(n == mini(6, GameTown.towns().filter(func(i): return not GameFarTravel.is_far_town(str(i))).size() - 1) and GameLeague.pacts(d).size() == n, "six at most: %d" % n)


func _need_of(d: GameDynasty, kind: String) -> bool:   # a year in which Brinehaven needs that
	for y in range(40, 400):
		if GameLeague.profile(d, ALLY, y)["need"] == kind:
			d.world.year = float(y)
			return true
	return false


func test_need() -> void:
	var met := 0
	for kind in GameLeague.data()["needs"]:
		var def: Dictionary = GameLeague.data()["needs"][kind]
		var d := _house()
		if not def.has("material") or not _need_of(d, kind):
			continue
		met += 1
		var p := _pact(d, ALLY, "trade", 50)
		d.stores = {}
		ok(not GameLeague.meet(d, ALLY)["ok"], "%s: not without the goods" % kind)
		GameCraft.add_material(d, str(def["material"]), int(def["n"]) + 1)
		ok(GameLeague.meet(d, ALLY)["ok"] and int(p["bond"]) == 65 and GameCraft.have(d, str(def["material"])) == 1, "%s: goods from the stores, and 15 of bond" % kind)
		GameCraft.add_material(d, str(def["material"]), 500)
		ok(not GameLeague.meet(d, ALLY)["ok"], "once in three years")
		d.world.year += 3.0
		ok(GameLeague.need_wait(d, p) < 0, "then again")
	ok(met >= 2, "needs were met")


func test_need_fight() -> void:
	for won in [true, false]:
		var d := _house()
		for s in range(7, 60):   # (a town whose temper knows that need)
			d = _house(100000, s)
			if _need_of(d, "beasts"):
				break
		var p := _pact(d, ALLY, "trade", 50)
		var age := d.heir.age
		ok(GameLeague.meet(d, ALLY)["ok"] and d.battle != null and d.kingdom["fight"] == {"id": ALLY, "for": "need"}, "a danger is a ride and a fight")
		ok(d.heir.age > age and d.battle.enemies.size() == 2, "the road takes its time")
		var saved := GameDynasty.from_dict(JSON.parse_string(JSON.stringify(d.to_save())))
		ok(saved.kingdom.get("fight", {}) == d.kingdom["fight"] or saved.battle == null, "it is saved with what it is for")
		var msgs: Array = []
		GameKingdom.after_fight(d, "victory" if won else "defeat", msgs)
		d.battle = null
		ok(int(p["bond"]) == (65 if won else 50) and not d.kingdom.has("fight") and int(p["met"]) == GameKingdom._year(d) and msgs.size() == 1, "won it counts, lost it does not: %s" % str(msgs))


# ---------------------------------------------------------------- pacts

func test_pacts() -> void:
	var d := _house()
	var p := _pact(d, ALLY, "met", 39)
	ok(not GameLeague.agree(d, ALLY)["ok"], "a trade pact needs 40")
	p["bond"] = 40
	ok(GameLeague.agree(d, ALLY)["ok"] and p["kind"] == "trade" and int(p["since"]) == 40, "and is agreed at it")
	p["bond"] = 75
	ok(not GameLeague.agree(d, ALLY)["ok"], "an alliance needs three years of it")
	d.world.year = 43.0
	p["bond"] = 69
	ok(not GameLeague.agree(d, ALLY)["ok"], "and a bond of 70")
	p["bond"] = 70
	ok(GameLeague.agree(d, ALLY)["ok"] and p["kind"] == "ally", "then it is sworn")
	ok(not GameLeague.agree(d, ALLY)["ok"], "once")


func test_feud() -> void:
	var met := 0
	for s in 60:
		var d := _house(100000, 500 + s)
		GameFamilyDrama.begin(d)
		for r in GameRivals.ids():
			var at := GameRivals.chosen_town(d, str(r))
			if at == "" or at == TOWN or met >= 3:
				continue
			d.world.visit(at)
			var p := _pact(d, at, "trade", 90)
			ok(GameLeague.feud_over(d, at) == "" and GameLeague.agree_error(d, at) == "", "no feud, no bar")
			if GameFamilyDrama.begin_feud(d, str(r), "insult") == "":
				continue
			met += 1
			ok(not GameLeague.agree(d, at)["ok"] and GameLeague.agree_error(d, at).contains(GameRivals.surname(d, str(r))), "a house in a feud keeps the town it courts from swearing")
			p["kind"] = "met"
			ok(GameLeague.agree_error(d, at) == "", "but not from trading")
			break
	ok(met == 3, "such a feud was met")


func test_break() -> void:
	var d := _house()
	var p := _pact(d, ALLY, "ally", 90)
	ok(GameLeague.leave(d, ALLY)["ok"] and p["kind"] == "broken" and int(p["bond"]) == 0 and int(p["until"]) == 50, "a pact ended is a broken word")
	ok(not GameLeague.envoy(d, ALLY)["ok"] and not GameLeague.leave(d, ALLY)["ok"] and not GameLeague.agree(d, ALLY)["ok"] and not GameLeague.meet(d, ALLY)["ok"], "nothing is heard for ten years")
	for y in 9:
		_years(d, 1.0)
	ok(GameLeague.pact(d, ALLY)["kind"] == "broken", "nine")
	ok(_has(_years(d, 1.0), "forgotten") and GameLeague.pacts(d).is_empty(), "and then it is")
	ok(GameLeague.envoy(d, ALLY)["ok"] and int(GameLeague.pact(d, ALLY)["bond"]) == int(GameLeague.profile(d, ALLY)["start"]) + 8, "and all begins again, no higher than before")
	ok(GameLeague.leave(d, ALLY)["ok"] and GameLeague.pacts(d).is_empty() and not d.kingdom.has("pacts"), "a town that was promised nothing is just let be")


func test_fade() -> void:
	var d := _house()
	var p := _pact(d, ALLY, "trade", 50)
	_years(d, 1.0)
	ok(int(p["bond"]) == 50, "a year after a word it holds")
	_years(d, 5.0)
	ok(int(p["bond"]) == 45, "then 1 a year")
	p["bond"] = 21
	_years(d, 1.0)
	ok(p["kind"] == "trade" and _has(_years(d, 1.0), "no longer holds") and p["kind"] == "broken", "under 20 the pact is over")
	var q := _pact(d, OTHER, "met", 60)
	for y in 100:
		_years(d, 1.0)
		if d.has_pending_event():
			d.pending_event = {}
	ok(int(q["bond"]) == int(GameLeague.profile(d, OTHER)["start"]), "without one it falls back to where it began and no further")


func test_trade() -> void:
	var d := _house()
	var h := GameKingdom.holding(d, TOWN)
	h["homes"] = 60
	var own := GameKingdom.dues(d, h)
	_pact(d, ALLY, "trade", 50)
	var one := GameKingdom.dues(d, h)
	ok(one > own and one - own <= GameKingdom._gold(d, 6.0), "trade adds to the nearest town's dues: %d and %d" % [own, one])
	_pact(d, OTHER, "ally", 80)
	var two := GameKingdom.dues(d, h)
	ok(two - own == (one - own) * 2, "two pacts twice")
	_pact(d, "hearthmere", "trade", 50)
	ok(GameKingdom.dues(d, h) == two, "a third nothing")
	GameWatch._write(h, {"taken": 40, "foe": "dead"})
	ok(GameKingdom.dues(d, h) == 0, "a town held by others trades with nobody")
	d = _house()
	d.kingdom["holdings"].append(_entry(OTHER))
	var p := _pact(d, ALLY, "trade", 50)
	var near := GameLeague.helps(d, p)
	ok(GameKingdom.holdings(d).all(func(k): return GameLeague._way(p, near) <= GameLeague._way(p, k)), "it is the nearest that is helped")


# ---------------------------------------------------------------- riders

func test_riders() -> void:
	var d := _house()
	var h := GameKingdom.holding(d, TOWN)
	var p := _pact(d)
	ok(not GameLeague.send_for(d, ALLY)["ok"], "no riders without a host")
	GameWatch._put_threat(d, TOWN, "bandits", "", 100, 40, -1, -1)
	var bare := GameWatch.threat_odds(d)
	ok(GameLeague.send_for(d, ALLY)["ok"] and p["rides"] == TOWN and GameWatch.threat_odds(d) > bare, "an ally's riders better the odds: %.2f to %.2f" % [bare, GameWatch.threat_odds(d)])
	ok(not GameLeague.send_for(d, ALLY)["ok"], "once")
	_pact(d, OTHER)
	_pact(d, "hearthmere")
	ok(GameLeague.send_for(d, OTHER)["ok"] and not GameLeague.send_for(d, "hearthmere")["ok"], "two allies at most")
	for homes in [3, 10, 24, 60]:
		h["homes"] = homes
		for t in GameLeague.data()["tempers"]:   # (the most any two could bring)
			ok(float(GameWatch.stood(d, h)["share"]) <= maxf(0.5, GameWatch.strength(h)) and GameWatch.strength(h) <= float(GameWatch.stood(d, h)["share"]), "a bare town is never over a half (%d homes: %.2f, %.2f)" % [homes, GameWatch.strength(h), GameWatch.stood(d, h)["share"]])
	h["homes"] = 10
	var last := 0.0
	for n in [0, 1, 2, 4, 8, 12]:
		GameWatch._write(h, {"n": n, "grade": 2, "captain": -1})
		var s := float(GameWatch.stood(d, h)["share"])
		ok(s >= GameWatch.strength(h) and s < 1.0 and s >= last, "%d of a watch and riders: %.2f" % [n, s])
		last = s
	GameWatch._write(h, {"n": 0, "captain": -1})
	ok(GameWatch.defence_of(h) == GameWatch.defence_of(h) and not GameWatch.defence_of(h)["lines"].has("allies"), "the town's own defence is its own")
	# in the heir's own fight each takes one of them on
	_years(d, 1.0)
	ok(GameWatch.waiting(d) == TOWN and GameLeague.riders(d, TOWN).size() == 2, "they are there when the host comes")
	GameWatch.answer(d, "trust")
	d.pending_event = {}
	ok(GameLeague.riders(d, TOWN).is_empty() and not GameLeague.send_error(d, ALLY) == "", "and ride home when it is settled")
	d.world.year = 60.0
	GameWatch._put_threat(d, TOWN, "bandits", "", 140, 60, -1, -1)
	ok(GameLeague.send_error(d, ALLY) == "", "after five years they can again")
	var foes := {}
	for who in [false, true]:
		var e := _house()
		_pact(e)
		GameWatch._put_threat(e, TOWN, "bandits", "", 140, 40, -1, -1)
		if who:
			GameLeague.send_for(e, ALLY)
		_years(e, 1.0)
		e.world.location = TOWN
		foes[who] = GameWatch.begin_fight(e).size()
	ok(foes[true] == foes[false] - 1, "led by the heir, there is one foe fewer: %s" % str(foes))


# ---------------------------------------------------------------- what they ask

func test_requests() -> void:
	var asked := {}
	var n := 0
	var years := 0
	for s in 12:
		var d := _house(100000, 100 + s)
		d.kingdom["threat"] = {"id": "", "foe": "", "rival": "", "force": 0, "year": -1, "come": -1, "last": -1}
		var last := -10
		_pact(d, ALLY, "ally", 80, {"since": 40})
		for y in 60:
			_years(d, 1.0)
			years += 1
			var now := GameKingdom._year(d)
			if GameLeague.waiting(d) != "":
				n += 1
				ok(now - last >= 3 and now >= 42, "not twice in three years, nor in the first two")
				last = now
				asked[d.pending_event["id"]] = true
				ok(not GameEvents.event_text(d).contains("{") and GameEvents.event_text(d).contains(GameLeague.ask_words(d)), "it says what is asked")
				ok(GameLeague.event_line(d).contains("Brinehaven"), "and how things stand")
				_choose(d, "gold")
				GameEvents.dismiss(d)
			d.pending_event = {}
			GameWatch._put_threat(d, "", "", "", 0, -1, -1, -1)
			GameLeague.pact(d, ALLY)["bond"] = 80
	ok(n > years / 16 and n < years / 7, "an ally asks about once in eight or ten years: %d in %d" % [n, years])
	ok(asked.size() == 3, "for gold, grain and a fight: %s" % str(asked.keys()))
	var t := _house()
	_pact(t, ALLY, "trade", 90)
	for y in 100:
		_years(t, 1.0)
		ok(GameLeague.waiting(t) == "", "who only trades asks nothing")
		t.pending_event = {}


func test_answers() -> void:
	for event in GameLeague.data()["requests"]:
		var amount: int = {"ally_gold": 200, "ally_grain": 40, "ally_fight": 0}[event]
		for how in ["gold", "goods", "refuse"]:
			var d := _house()
			d.world.location = "hearthmere"   # (every one of them from home)
			var p := _pact(d)
			d.stores = {}
			GameCraft.add_material(d, "wheat", 100)
			_asks(d, event, amount)
			ok(GameLeague.waiting(d) == ALLY and GameEvents.stage(d) != "result", "%s waits (%s)" % [event, GameEvents.stage(d)])
			var cost := GameLeague.ask_gold(d)
			if _choose(d, how).is_empty():
				ok(how == "goods" and event != "ally_grain", "%s knows %s" % [event, how])
				continue
			ok(int(p["bond"]) == (60 if how == "refuse" else 95), "%s, %s: bond %d" % [event, how, int(p["bond"])])
			ok(d.heir.gold == 100000 - (cost if how == "gold" else 0) and GameCraft.have(d, "wheat") == (60 if how == "goods" else 100), "and it is paid: %d of %d, %d wheat" % [100000 - d.heir.gold, cost, GameCraft.have(d, "wheat")])
			ok(str(GameLeague.request(d)["id"]) == "" and int(GameLeague.request(d)["last"]) == 40 and GameEvents.stage(d) == "result", "and over")
			GameEvents.dismiss(d)
	var poor := _house(0)
	var q := _pact(poor)
	poor.stores = {}
	_asks(poor, "ally_grain", 40)
	var cs: Array = GameEvents.current(poor)["choices"]
	ok(cs.map(func(c): return GameEvents.choice_status(poor, c)["ok"]) == [false, false, true], "what cannot be paid is shut, refusing never")
	_years(poor, 1.0)
	ok(poor.pending_event.is_empty() and int(q["bond"]) == 55 and str(GameLeague.request(poor)["id"]) == "", "a year without an answer takes 25: %d" % int(q["bond"]))


func test_ask_fight() -> void:
	for how in ["victory", "fled", "defeat"]:
		var d := _house()
		var p := _pact(d)
		_asks(d, "ally_fight")
		_choose(d, "ride")
		ok(d.battle != null and d.kingdom.get("fight", {}).get("for", "") == "ask" and str(GameLeague.request(d)["id"]) == ALLY, "the heir rides there")
		var msgs: Array = []
		GameKingdom.after_fight(d, how, msgs)
		ok(int(p["bond"]) == {"victory": 95, "fled": 60, "defeat": 80}[how] and str(GameLeague.request(d)["id"]) == "" and msgs.size() == 1, "%s: bond %d" % [how, int(p["bond"])])
	# the fight lost with the save: asked again
	var d := _house()
	_pact(d)
	_asks(d, "ally_fight")
	_choose(d, "ride")
	var raw: Dictionary = JSON.parse_string(JSON.stringify(d.to_save()))
	raw.erase("battle")
	raw["pending_event"] = {}
	var back := GameDynasty.from_dict(raw)
	ok(not back.kingdom.has("fight") and str(GameLeague.request(back)["id"]) == ALLY, "without the fight the envoy is still there")
	_years(back, 1.0)
	ok(GameLeague.waiting(back) == ALLY, "and asks again")


## Hosts and envoys share one place: never two kingdom events in a year.
func test_one_a_year() -> void:
	var hosts := 0
	var envoys := 0
	for s in 10:
		var d := _house(1000000, 300 + s)
		GameKingdom.holding(d, TOWN)["homes"] = 40
		_pact(d)
		_pact(d, OTHER)
		for y in 100:
			_years(d, 1.0)
			var host := GameWatch.waiting(d) != ""
			var envoy := GameLeague.waiting(d) != ""
			ok(not (host and envoy), "never both")
			ok(not envoy or GameWatch.last(d) != GameKingdom._year(d), "no envoy in a host's year")
			hosts += int(host)
			envoys += int(envoy)
			if host:
				GameWatch.answer(d, "pay")
			elif envoy:
				GameLeague.answer(d, "gold")
			d.pending_event = {}
			for p in GameLeague.pacts(d):
				p["bond"] = 80
			if GameKingdom.holds(d, TOWN):
				GameKingdom.holding(d, TOWN)["order"] = 60
				GameWatch._write(GameKingdom.holding(d, TOWN), {"taken": -1, "foe": ""})
	ok(hosts > 10 and envoys > 50, "both come: %d hosts, %d envoys" % [hosts, envoys])


func test_not_over() -> void:
	var d := _house()
	_pact(d)
	var ev: String = GameData.events.filter(func(e): return not e.get("kingdom", false))[0]["id"]
	for y in 80:
		d.pending_event = {}
		GameEvents.begin(d, ev)
		GameWatch._put_threat(d, "", "", "", 0, -1, -1, -1)
		GameLeague.pact(d, ALLY)["bond"] = 80
		_years(d, 1.0)
		ok(str(d.pending_event.get("id", "")) == ev, "an event that waits is never overwritten")
	d.pending_event = {}
	ok(not GameEvents.is_eligible(d, GameEvents.event_def("ally_gold")), "nobody meets an envoy by exploring")
	GameEvents.begin(d, "ally_gold")
	GameEvents.drop_stale(d)
	ok(d.pending_event.is_empty(), "an envoy of nobody is let go")


# ---------------------------------------------------------------- heirs, towns and laws

func test_heirs() -> void:
	var d := _house()
	var p := _pact(d, ALLY, "ally", 80)
	var q := _pact(d, OTHER, "trade", 25)
	var child := GameHeir.new()
	child.name = "Bo"
	var msgs: Array = []
	GameKingdom.on_succession(d, child, msgs)
	ok(int(p["bond"]) == 70 and p["kind"] == "ally" and q["kind"] == "broken" and _has(msgs, "Bo"), "a new heir is less known: %s" % str(msgs))
	d.heir.age = 10.0
	var before := JSON.stringify(d.kingdom["pacts"])
	for y in 5:
		_years(d, 1.0)
	ok(JSON.stringify(d.kingdom["pacts"]) == before, "elders keep the pacts as they are until the heir is grown")


func test_leaving() -> void:
	var d := _house()
	_pact(d)
	_pact(d, OTHER, "met", 30)
	_asks(d, "ally_gold", 100)
	GameKingdom._leave(d, TOWN)
	ok(GameLeague.pacts(d).size() == 1 and GameLeague.pact(d, ALLY)["kind"] == "broken", "without a town of its own a house keeps no pact")
	ok(d.pending_event.is_empty() and str(GameLeague.request(d)["id"]) == "", "and is asked for nothing")
	d = _house()
	_pact(d)
	_asks(d, "ally_gold", 100)
	GameLeague.on_held(d, ALLY)
	ok(GameLeague.pacts(d).is_empty() and d.pending_event.is_empty(), "a town that becomes the house's own needs no pact")


func test_laws() -> void:
	for gen in [1, 2]:
		var d := _house()
		d.kingdom_gen = gen
		ok(not GameLeague.envoy(d, ALLY)["ok"] and not d.kingdom.has("pacts"), "laws %d know no pacts" % gen)
		var back := GameDynasty.from_dict(JSON.parse_string(JSON.stringify(d.to_save())))
		ok(back.kingdom_gen == gen, "and stay what they are over a save")
		if gen == 2:
			GameWatch._put_threat(d, TOWN, "bandits", "", 100, 40, -1, 30)
			var before := JSON.stringify(d.kingdom)
			ok(GameKingdom.adopt(d)["ok"] and JSON.stringify(d.kingdom) == before, "adopting changes nothing the Watch has")
		else:
			ok(GameKingdom.adopt(d)["ok"] and not d.kingdom.has("pacts"), "both sets are adopted at once")
		ok(d.kingdom_gen == GameKingdom.CURRENT and GameLeague.envoy(d, ALLY)["ok"], "then an envoy goes")


## A house that deals with nobody: the same years, saves and digests as under laws 2.
func test_none() -> void:
	var a := _house()
	var b := _house()
	b.kingdom_gen = 2
	var seen := GameLeague.visits
	for y in 150:
		for d in [a, b]:
			_years(d, 1.0)
			if GameWatch.waiting(d) != "":
				GameWatch.answer(d, "pay")
				d.pending_event = {}
	ok(JSON.stringify(a.kingdom) == JSON.stringify(b.kingdom) and a.heir.gold == b.heir.gold, "nothing differs in 150 years")
	ok(GameLeague.visits == seen and not a.kingdom.has("pacts") and not a.kingdom.has("request"), "and nothing was looked at")


func test_work() -> void:
	var d := _house()
	_pact(d)
	_pact(d, OTHER, "trade", 60)
	var from := GameLeague.visits
	_years(d, 1.0)
	var one := GameLeague.visits - from
	d.pending_event = {}
	for i in 256:
		d.far_known.append({"id": "far:%d:50:town:0" % i, "type": "town", "name": "Town %d" % i, "x": i * 400, "z": 20000, "arch": "hearthmere", "v": 1, "y": 40})
	from = GameLeague.visits
	_years(d, 1.0)
	ok(GameLeague.visits - from == one and one == 2, "256 known towns leave the year's work at two pacts")
	ok(GameLeague.others(d).size() == 8, "and the list to choose from is short")


# ---------------------------------------------------------------- nothing gained

func test_no_gain() -> void:
	var d := _house()
	var h := GameKingdom.holding(d, TOWN)
	h["homes"] = 200
	for t in GameKingdom.data()["tax"]:
		h["tax"] = t["id"]
		_pact(d, ALLY, "trade", 50)
		var gain := GameKingdom.dues(d, h) - GameKingdom.own_dues(d, h)
		var b: Dictionary = GameLeague.data()["bond"]
		ok(float(gain) * float(int(b["envoy"]) + 1) <= float(GameLeague.envoy_gold(d)) and float(gain) * float(int(b["call"]) + 1) <= float(GameLeague.call_gold(d)), "a pact brings no more than its bond costs: %d a year" % gain)
	# a hundred years of one pact kept as cheaply as can be
	d = _house(1000000)
	h = GameKingdom.holding(d, TOWN)
	h["homes"] = 200
	var p := _pact(d, ALLY, "met", int(GameLeague.profile(d, ALLY)["start"]))
	var spent := 0
	var got := 0
	for y in 100:
		_years(d, 1.0)
		d.pending_event = {}
		GameWatch._put_threat(d, "", "", "", 0, -1, -1, -1)
		if p["kind"] == "met" and GameLeague.agree_error(d, ALLY) == "":
			GameLeague.agree(d, ALLY)
		if int(p["bond"]) < (40 if p["kind"] == "met" else 28):
			var g := d.heir.gold
			GameLeague.envoy(d, ALLY)
			spent += g - d.heir.gold
		got += GameKingdom.dues(d, h) - GameKingdom.own_dues(d, h)
	ok(got > 0 and got <= spent, "over a hundred years: %d gold spent, %d brought" % [spent, got])
	# nothing given ever comes back
	for how in ["envoy", "call", "break", "leave", "gold", "refuse"]:
		var e := _house(5000)
		_pact(e, ALLY, "met" if how == "leave" else "ally")
		var before := [e.heir.gold, e.heir.xp, JSON.stringify(e.stores), int(GameKingdom.holding(e, TOWN)["chest"])]
		match how:
			"envoy": GameLeague.envoy(e, ALLY)
			"call": GameLeague.call_on(e, ALLY, ALLY)
			"break", "leave": GameLeague.leave(e, ALLY)
			_:
				_asks(e, "ally_gold", 100)
				_choose(e, how)
		ok(e.heir.gold <= int(before[0]) and [e.heir.xp, JSON.stringify(e.stores), int(GameKingdom.holding(e, TOWN)["chest"])] == before.slice(1), "%s brings no gold, XP or goods" % how)
	# letting a town be and beginning again is never better than going on
	var x := _house()
	GameLeague.envoy(x, ALLY)
	var bond := int(GameLeague.pact(x, ALLY)["bond"])
	GameLeague.leave(x, ALLY)
	GameLeague.envoy(x, ALLY)
	ok(int(GameLeague.pact(x, ALLY)["bond"]) <= bond, "beginning again gives no more, and costs the envoy twice")


func test_dice() -> void:
	var d := _house()
	_pact(d)
	var state := d.rng.state
	for y in 200:
		_years(d, 1.0)
		if GameLeague.waiting(d) != "":
			GameLeague.answer(d, "gold")
		d.pending_event = {}
	ok(d.rng.state == state, "two hundred years draw none of the dynasty's dice")


# ---------------------------------------------------------------- saves

func test_save() -> void:
	var d := _house()
	_pact(d)
	_pact(d, OTHER, "trade", 50)
	_asks(d, "ally_gold", 150)
	var text := JSON.stringify(d.to_save())
	var back := GameDynasty.from_dict(JSON.parse_string(text))
	ok(JSON.stringify(back.to_save()) == text and GameLeague.waiting(back) == ALLY and GameEvents.event_text(back) == GameEvents.event_text(d), "pacts and a waiting envoy come back to the byte")
	d.pending_event = {}
	GameLeague._put_request(d, "", "", 0, -1, 40)
	GameWatch._put_threat(d, TOWN, "bandits", "", 100, 40, -1, -1)
	GameLeague.send_for(d, ALLY)
	back = GameDynasty.from_dict(JSON.parse_string(JSON.stringify(d.to_save())))
	ok(JSON.stringify(back.kingdom) == JSON.stringify(d.kingdom) and GameLeague.riders(back, TOWN).size() == 1, "and riders on their way")


func test_damaged() -> void:
	var good := _house()
	_pact(good)
	_pact(good, OTHER, "trade", 50)
	_asks(good, "ally_grain", 40)
	var raw: Dictionary = good.to_save()
	for junk in [null, 5, "x", [], {}, -7, 1e30, NAN, true, [[]]]:
		for key in ["id", "name", "x", "z", "arch"] + GameLeague.BLANK.keys():
			var r := raw.duplicate(true)
			r["kingdom"]["pacts"][0][key] = junk
			_survives(r, "pacts.%s = %s" % [key, str(junk)])
		for key in GameLeague.NO_REQUEST:
			var r := raw.duplicate(true)
			r["kingdom"]["request"][key] = junk
			_survives(r, "request.%s = %s" % [key, str(junk)])
		for key in ["pacts", "request", "fight"]:
			var r := raw.duplicate(true)
			r["kingdom"][key] = junk
			_survives(r, "%s = %s" % [key, str(junk)])
	var many := raw.duplicate(true)
	many["kingdom"]["pacts"] += many["kingdom"]["pacts"].duplicate(true) + [_entry(TOWN)]
	var d := GameDynasty.from_dict(many)
	ok(GameLeague.pacts(d).size() == 2, "no town twice, and none of the house's own")
	var late := raw.duplicate(true)
	late["kingdom"]["pacts"][0].merge({"seen": 90000, "aid": 90000, "met": 90000, "rides": TOWN}, true)
	d = GameDynasty.from_dict(late)
	ok(int(GameLeague.pact(d, ALLY)["seen"]) == 40 and GameLeague.pact(d, ALLY)["rides"] == "", "years to come are brought back to now, and riders stand only against a host")


func _survives(raw: Dictionary, what: String) -> void:
	var d := GameDynasty.from_dict(JSON.parse_string(JSON.stringify(raw)))
	ok(d != null, "%s loads" % what)
	if d == null:
		return
	GameEvents.drop_stale(d)
	ok(GameLeague.pacts(d).size() <= 6 and GameLeague.pacts(d).all(func(p): return int(p["bond"]) >= 0 and int(p["bond"]) <= 100 and str(p["kind"]) in GameLeague.KINDS), "%s: the pacts are sound" % what)
	if GameLeague.waiting(d) != "":
		ok(not GameEvents.event_text(d).contains("{"), "%s: the envoy can be heard" % what)
		GameLeague.answer(d, "refuse")
		d.pending_event = {}
	_years(d, 1.0)
	ok(JSON.stringify(GameKingdom.load_state(JSON.parse_string(JSON.stringify(d.kingdom)))) == JSON.stringify(d.kingdom), "%s: and is whole after a year" % what)


# ---------------------------------------------------------------- what is seen

func test_world() -> void:
	var d := _house()
	_pact(d)
	var h := GameKingdom.holding(d, TOWN)
	var sb := GameSandbox.start(d)
	var near := func() -> Array: return GameTownGuard.walkers(sb, float(h["x"]), float(h["z"]), 40.0)
	ok(near.call().is_empty(), "a pact alone draws nobody")
	GameWatch._put_threat(d, TOWN, "bandits", "", 100, 40, -1, -1)
	GameLeague.send_for(d, ALLY)
	ok(near.call().size() == 2 and near.call().all(func(w): return w["color"] == GameLeague.color(d, ALLY)), "two riders in their own colour, watch or none")
	GameWatch._write(h, {"n": 6, "grade": 1})
	_asks(d, "ally_gold", 100)
	var all: Array = near.call()
	ok(all.size() == 9, "beside the watch, and an envoy who waits: %d" % all.size())
	var at := {}
	for w in all:
		var t := Vector2i(floori(float(w["x"])), floori(float(w["z"])))
		ok(not GameWalls.blocks(t.x, t.y) and not GameTown.blocks(t.x, t.y), "%s stands where one can" % w["id"])
		at[t] = true
	ok(at.size() == all.size(), "none on another")
	d.pending_event = {}
	GameLeague._put_request(d, "", "", 0, -1, 40)
	ok(near.call().size() == 8, "answered, the envoy goes")


func test_map() -> void:
	var d := _house()
	var far := {"id": "far:9:4:town:0", "name": "Oldmere", "x": 3000, "z": 2000, "arch": "hearthmere"}.merged(GameLeague.BLANK.merged({"kind": "trade", "bond": 44}, true))
	GameKingdom._put(d, "pacts", [far])
	ok(GameFarTravel.marks(d, Rect2i(2900, 1900, 200, 200)).any(func(m): return m["id"] == far["id"]), "a far town of the league stays on the map")
	ok(GameLeague.map_note(d, str(far["id"])).contains("44") and GameLeague.map_note(d, OTHER) == "", "and its card says so")
	_pact(d)
	_asks(d, "ally_gold", 100)
	ok(GameCouncil.holds(d, "ally_asks") and not GameCouncil.holds(d, "ally_ready"), "the council speaks of an envoy who waits")
	var who := {"place": ALLY}
	ok(range(200).any(func(i): return GameLeague.say(d, who, i) != "") and range(200).all(func(i): return not GameLeague.say(d, who, i).contains("{") and GameLeague.say(d, {"place": OTHER}, i) == ""), "and people of an ally's town greet a friend")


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
	d.kingdom_gen = 2
	var p: Control = await _panel(d)
	ok(_words(p).contains("laws of the league") and p.find_child("OtherTowns", true, false) == null, "on older laws there is only the offer")
	await _press(p, "Adopt")
	await _press(p, "AskYes")
	ok(d.kingdom_gen == GameKingdom.CURRENT and _words(p).contains("Neighbours and allies"), "adopted, the house has neighbours")
	await _press(p, "OtherTowns")
	ok(_words(p).contains("Brinehaven"), "the towns it knows are listed")
	await _press(p, "First_brinehaven")
	ok(GameLeague.pacts(d).size() == 1 and p.find_child("Envoy_brinehaven", true, false) != null and (p.find_child("Envoy_brinehaven", true, false) as Button).disabled, "an envoy opens a card, with this year's gone")
	ok(p.get_viewport().gui_get_focus_owner() == p.find_child("Deal_brinehaven", true, false), "and the focus is on it")
	var q := GameLeague.pact(d, ALLY)
	q["bond"] = 45
	p._build()
	await _press(p, "Agree_brinehaven")
	ok(q["kind"] == "trade" and _words(p).contains("a trade pact since"), "a trade pact is agreed")
	q["bond"] = 80
	q["since"] = 30
	p._build()
	await _press(p, "Agree_brinehaven")
	ok(q["kind"] == "ally", "and an alliance")
	GameWatch._put_threat(d, TOWN, "bandits", "", 100, 40, -1, -1)
	p._build()
	await _press(p, "Riders_brinehaven")
	ok(_words(p).contains("Riders of Brinehaven stand with it") and _words(p).contains("the allies"), "riders are called from the threatened town's card")
	_asks(d, "ally_gold", 100)
	p._build()
	await _press(p, "HearEnvoy")
	var e: Control = p.find_child("TownEvent", true, false)
	ok(e != null and _words(e).contains("bond with Brinehaven"), "an envoy is heard from there")
	if e != null:
		e._choose(0)
		e._continue()
	await process_frame
	ok(not d.has_pending_event() and int(q["bond"]) == 95, "and answered")
	await _press(p, "Leave_brinehaven")
	ok(q["kind"] == "ally" and p.get_viewport().gui_get_focus_owner() == p.find_child("AskNo", true, false), "a pact is not ended without asking")
	await _press(p, "AskYes")
	ok(q["kind"] == "broken" and _words(p).contains("will hear nothing"), "then it is, and remembered")
	p.queue_free()
	await process_frame
	d = _house()
	p = await _panel(d, OTHER)
	ok(p.find_child("Deal_kingshold", true, false) != null, "the town the heir stands in has its card")
	await _press(p, "Deal_kingshold")
	await _press(p, "Call_kingshold")
	ok(int(GameLeague.pact(d, OTHER)["called"]) == 40, "and can be called on")
	p.queue_free()
	await process_frame
