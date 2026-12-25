## The kingdom's first stage, the Charter: a town's regard, buying its charter, holding it from heir to heir, and losing it. A house with no
## kingdom saves and plays byte for byte as before, no loop of buying, giving, giving up, dying or borrowing makes gold, and a far town is
## held and managed with nothing of it loaded.
## Run: godot --headless --path . -s res://tests/test_game_kingdom.gd
extends SceneTree

const GameApp := preload("res://ui/play/game_app.gd")
const KingdomPanel := preload("res://ui/play/kingdom_panel.gd")
const UiSettings := preload("res://ui/play/ui_settings.gd")
const KingdomArt := preload("res://ui/play/kingdom_art.gd")

var checks := 0
var fails := 0
var _towns: Array = []
var _cities: Array = []


func ok(cond: bool, what: String) -> void:
	checks += 1
	if not cond:
		fails += 1
		print("FAIL: ", what)


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	GameData.load_all()
	GameDynasty.save_path = "user://test_kingdom.json"
	UiSettings.path = "user://test_kingdom_settings.cfg"
	for t in ["test_data", "test_none", "test_regard", "test_charter", "test_home_town", "test_money", "test_floor", "test_years", "test_losing", "test_watching",
			"test_heirs", "test_young", "test_service", "test_old_systems", "test_no_power", "test_save", "test_damaged", "test_far", "test_voice", "test_marks", "test_parts", "test_long_run"]:
		call(t)
	await test_panel()
	await test_panel_far()
	await test_panel_service()
	print("kingdom tests: %d checks, %d failures" % [checks, fails])
	quit(1 if fails > 0 else 0)


func _house(gold: int = 100000, seed_value: int = 7) -> GameDynasty:
	var d := GameDynasty.new_game(seed_value, "Tess", "warrior", "faetouched", "human")
	d.pending_event = {}
	d.heir.gold = gold
	d.heir.age = maxf(d.heir.age, 30.0)
	return d


## `n` far towns of a new house's world, by id (searched for once).
func _far(n: int) -> Array:
	if _towns.is_empty():
		_house()   # (the world of a new house is in force)
		for i in 400:
			for p in GameFarPlaces.places_of(7, Vector2i(-20 + i % 20, -20 + i / 20)):
				if str(p["type"]) == "town":
					(_towns if str(p["archetype"]) != "kingshold" else _cities).append(str(p["id"]))
			if _towns.size() >= 9 and not _cities.is_empty():
				break
	return _towns.slice(0, n)


## A town made to trust the house (as gifts and two services would).
func _trust(d: GameDynasty, id: String) -> void:
	var r := GameKingdom._court(d, id)
	r["gifts"] = 40
	r["deeds"] = 40


func _own(d: GameDynasty, id: String) -> Dictionary:
	var gold := d.heir.gold
	d.heir.gold = 100_000_000
	_trust(d, id)
	var res := GameKingdom.buy(d, id)
	d.heir.gold = gold
	ok(bool(res["ok"]), "%s is the house's (%s)" % [id, res["message"]])
	return GameKingdom.holding(d, id)


func _years(d: GameDynasty, n: float) -> Array:
	var msgs: Array = []
	d.world.year += n
	GameKingdom.on_years(d, n, msgs)
	return msgs


func test_data() -> void:
	ok(GameKingdom.validate().is_empty(), "the data checks: %s" % str(GameKingdom.validate()))
	var keep: Dictionary = GameKingdom.data().duplicate(true)
	for case in [["regard", "gift_max", 60, "gifts alone"], ["charter", "refund", 0.9, "refund"], ["order", "lost_after", 1, "lost_after"], ["charter", "rank", "king", "rank"], ["watch", "pay", 0, "watch.pay"]]:
		GameKingdom.data()[case[0]][case[1]] = case[2]
		ok(GameKingdom.validate().any(func(p): return str(p).contains(case[3])), "%s.%s = %s is refused" % case.slice(0, 3))
		GameKingdom.data()[case[0]][case[1]] = keep[case[0]][case[1]]
	ok(GameKingdom.validate().is_empty(), "and all is as it was")


## With no kingdom nothing is saved, asked or changed.
func test_none() -> void:
	var d := _house()
	var s := d.to_dict()
	ok(not s.has("kingdom") and not s.has("kingdom_gen") and d.kingdom_gen == 0, "a new house has no kingdom and says nothing of one")
	for k in GameWorldEvents.EFFECTS:
		ok(GameKingdom.mult(d, k) == 1.0, "%s is left exactly alone" % k)
	var before := JSON.stringify(d.to_save())
	var state := d.rng.state
	var msgs: Array = []
	GameKingdom.on_years(d, 20.0, msgs)
	GameKingdom.on_succession(d, d.heir, msgs)
	GameKingdom.after_fight(d, "victory", msgs)
	GameKingdom.note_at(d, 5000, 5000)
	GameKingdom.warning({"order": 60, "low": 0, "name": ""})
	ok(msgs.is_empty() and JSON.stringify(d.to_save()) == before and d.rng.state == state and d.far_at == "", "and every hook does nothing at all")
	ok(GameKingdom.fair_price(d, 3, func(): return 99) == 3, "a price is what it was")
	ok(GameKingdom.say(d, {"place": "hearthmere", "id": "x"}, 0) == "", "nobody speaks of a lord")
	# a life lived beside one that is only looked at with every reader of the panel
	var a := _house(500, 21)
	var b := _house(500, 21)
	for y in 12:
		for dd in [a, b]:
			dd.pending_event = {}
			dd.rest()
		for id in GameTown.towns():
			GameKingdom.regard(b, id)
			GameKingdom.charter_error(b, id)
			GameKingdom.price(b, id)
	ok(JSON.stringify(a.to_save()) == JSON.stringify(b.to_save()), "reading a town's regard changes nothing of the life")
	var back := GameDynasty.from_dict(JSON.parse_string(JSON.stringify(a.to_save())))
	ok(back.kingdom.is_empty() and back.kingdom_gen == 0 and not back.to_dict().has("kingdom"), "and it loads as it was")


func test_regard() -> void:
	var d := _house()
	var id: String = _far(1)[0]
	ok(GameKingdom.regard(d, id) == 0, "a far town knows nothing of the house")
	var spent := 0
	var given := 0
	for y in 8:
		while GameKingdom.gift_error(d, id) == "":
			var had := d.heir.gold
			ok(GameKingdom.give(d, id)["ok"], "a gift is taken")
			spent += had - d.heir.gold
			given += 1
		ok(GameKingdom.regard(d, id) <= 40 and int(GameKingdom.courting(d, id)["given"]) <= 20, "at most 20 a year and 40 in all")
		d.world.year += 1.0
	ok(GameKingdom.regard(d, id) == 40 and given == 4 and spent == 400, "gifts alone stop at 40 (%d gifts, %d gold)" % [given, spent])
	ok(GameKingdom.charter_error(d, id) == GameKingdom.text("regard_short", {"n": "60"}), "which buys no charter: %s" % GameKingdom.charter_error(d, id))
	ok(d.kingdom_gen == 0 and d.to_dict().has("kingdom"), "courting is saved, and gives the house no kingdom's rules yet")
	# three towns at most
	var more := _far(4)
	ok(GameKingdom.give(d, more[1])["ok"] and GameKingdom.give(d, more[2])["ok"], "two more towns are courted")
	ok(not GameKingdom.give(d, more[3])["ok"] and GameKingdom.gift_error(d, more[3]).contains("Stop courting"), "a fourth asks to drop one")
	var gold := d.heir.gold
	ok(GameKingdom.drop(d, more[1])["ok"] and d.heir.gold == gold and GameKingdom.gift_error(d, more[3]) == "", "one dropped makes room, and gives nothing back")
	GameKingdom.drop(d, more[2])
	GameKingdom.drop(d, id)
	ok(d.kingdom.is_empty() and not d.to_dict().has("kingdom"), "with all let be the house is as if it had courted none")
	ok(not GameKingdom.give(d, "nowhere")["ok"] and not GameKingdom.give(d, "")["ok"] and not GameKingdom.give(d, "far:1:1:wilds:0")["ok"], "only a town takes a gift")
	d.heir.gold = 99
	ok(not GameKingdom.give(d, id)["ok"], "and only gold one has")
	d.gen = 5
	ok(GameKingdom.gift_gold(d) == int(round(100.0 * GameData.enemy_scale(5))), "gifts are scaled as prices are")


func test_charter() -> void:
	var d := _house()
	var far := _far(3)
	_trust(d, far[0])
	d.heir.gold = 2999
	ok(not GameKingdom.buy(d, far[0])["ok"] and GameKingdom.holdings(d).is_empty(), "a coin short buys nothing")
	d.heir.gold = 20000
	ok(GameKingdom.price(d, far[0]) == 3000, "the first town costs 3000")
	ok(GameKingdom.buy(d, far[0])["ok"] and d.heir.gold == 17000, "and is paid for")
	var h := GameKingdom.holding(d, far[0])
	ok(h.keys() == ["id", "kind", "name", "x", "z", "arch", "since", "paid", "homes", "order", "low", "tax", "share", "chest", "feast"], "a holding is written in its fixed order: %s" % str(h.keys()))
	ok(int(h["order"]) == 60 and int(h["chest"]) == 0 and int(h["paid"]) == 3000 and int(h["homes"]) >= 10, "it starts calm, with an empty chest: the gifts are gone")
	ok(GameKingdom.courting(d, far[0]).is_empty() and d.kingdom_gen == GameKingdom.CURRENT, "it is courted no more, and the house has the kingdom's rules")
	ok(not GameKingdom.buy(d, far[0])["ok"], "it is not bought twice")
	ok(GameKingdom.price(d, far[1]) == 4500, "the second costs half as much again")
	_own(d, far[1])
	ok(GameKingdom.price(d, far[2]) == 6750, "and the third again")
	# a city costs twice as much
	var c := GameKingdom.town(_house(), _cities[0])
	ok(bool(c["city"]) and GameKingdom.price(_house(), _cities[0]) == 6000 and GameKingdom.homes_of(c) == 24, "a far city costs 6000 and has 24 homes")
	# no more than eight
	var many := _house()
	var ids := _far(9)
	for i in 8:
		_own(many, ids[i])
	_trust(many, ids[8])
	many.heir.gold = 100_000_000
	ok(GameKingdom.charter_error(many, ids[8]).contains("as many as it can"), "a ninth town is refused")


func test_home_town() -> void:
	var d := _house()
	ok(not GameKingdom.give(d, "kingshold")["ok"] and GameKingdom.charter_error(d, "kingshold").contains("crown"), "Kingshold is not for sale")
	# what the house already is there counts, read and not copied
	ok(GameKingdom.regard(d, "ironford") == 0, "Ironford starts at nothing")
	d.saga["towns"] = {"ironford": 100000.0}
	var lv := GameSaga.town_level(d, "ironford")
	ok(lv > 0 and GameKingdom.regard(d, "ironford") == lv * 10, "a town grown by the house's gold counts 10 a level")
	d.saga["office"] = {"id": "mayor", "town": "ironford", "until": 99, "tax": "low", "gen": 1}
	ok(GameKingdom.regard(d, "ironford") == lv * 10 + 10, "an office there 10")
	d.house_goals["done"] = {"rule_ironford": {"gen": 1, "year": 1, "heir": "Tess"}}
	ok(GameKingdom.regard(d, "ironford") == lv * 10 + 50, "and the goal of ruling it 40")
	ok(d.kingdom.is_empty(), "with nothing of it written in the kingdom")
	ok(GameKingdom.charter_error(d, "ironford").contains("Trusted"), "its keepers must trust the house too: %s" % GameKingdom.charter_error(d, "ironford"))
	for i in 4:
		GameSaga._deed(d, "warriors_order", 40.0, "test")
	ok(GameFactions.at_least(d, "warriors_order", "trusted"), "(they do now)")
	var rival := GameKingdom.rival_of(d, "ironford")
	ok(rival != "" or GameKingdom.charter_error(d, "ironford") == "", "then it sells: %s" % GameKingdom.charter_error(d, "ironford"))
	# a rival that has claimed the town
	var found := false
	for s in range(1, 200):
		var e := _house(100000, s)
		for t in ["hearthmere", "ironford", "brinehaven"]:
			for g in range(1, 9):
				e.gen = g
				if GameKingdom.rival_of(e, t) != "":
					found = true
					var who := GameKingdom.rival_of(e, t)
					var r := GameKingdom._court(e, t)
					r["gifts"] = 40
					r["deeds"] = 30
					ok(GameKingdom.regard_need(e, t) == 75 and GameKingdom.charter_error(e, t).contains("75"), "a town a rival has claimed asks 75")
					r["deeds"] = 45
					for i in 4:
						GameSaga._deed(e, GameKingdom.keeper(t), 40.0, "test")
					var felt := GameRivals.relation(e, who)
					ok(GameKingdom.buy(e, t)["ok"] and GameRivals.relation(e, who) <= maxi(-100, felt - 20), "and House %s takes it ill (%d to %d)" % [GameRivals.house_name(e, who), felt, GameRivals.relation(e, who)])
					break
			if found:
				break
		if found:
			break
	ok(found, "(a rival's claim was found)")


## Section 3 of the plan: no way of using a town makes gold.
func test_money() -> void:
	var id: String = _far(1)[0]
	var d := _house(100000)
	for i in 3:   # buy and give up, over and over
		var had := d.heir.gold
		_trust(d, id)
		ok(GameKingdom.buy(d, id)["ok"], "bought")
		ok(GameKingdom.put_in(d, id)["ok"], "gold goes in its chest")
		var paid := int(GameKingdom.holding(d, id)["paid"])
		ok(GameKingdom.give_up(d, id)["ok"] and d.heir.gold == had - 100 - paid + int(floor(paid * 0.4)), "giving it up returns two fifths of the price, and nothing of the chest")
		ok(GameKingdom.regard(d, id) == 0, "its regard must be won anew")
	# never scaled up by the generations
	_own(d, id)
	var paid2 := int(GameKingdom.holding(d, id)["paid"])
	d.gen = 40
	ok(GameKingdom.refund(GameKingdom.holding(d, id)) <= paid2 * 0.4, "forty generations on it returns no more")
	d.gen = 1
	# the purse only ever gets its share; the chest is one-way; a lean year never reaches the purse
	var h := GameKingdom.holding(d, id)
	for share in [0, 25, 50]:
		GameKingdom.set_share(d, id, share)
		h["order"] = 60
		var left := GameKingdom.dues(d, h) - GameKingdom.reeve(d)
		var gold := d.heir.gold
		var chest := int(h["chest"])
		_years(d, 1.0)
		ok(left > 0 and d.heir.gold - gold == left * share / 100 and int(h["chest"]) - chest == left - left * share / 100, "%d%% of %d reaches the purse, the rest the chest" % [share, left])
	ok(not GameKingdom.set_share(d, id, 100)["ok"], "no share past the data's")
	h["homes"] = 1
	h["chest"] = 5
	var purse := d.heir.gold
	var told := _years(d, 1.0)
	ok(d.heir.gold == purse and int(h["chest"]) == 0 and int(h["order"]) < 60 and told.any(func(m): return str(m).contains("reeve")), "a lean year takes the chest, then order, never the purse")
	# not worth, not a pledge, nothing to a will
	var e := _house(1000)
	var worth := GameEstate.worth(e)
	_own(e, id)
	GameKingdom.holding(e, id)["chest"] = 50000
	ok(GameEstate.worth(e) == worth and GameEstate.pledge(e, 100).get("what", "") != "town" and JSON.stringify(GameEstate.leavable(e)).find(id) < 0, "a town and its chest are no part of the house's worth, no pledge and no gift of a will")
	# dying does not bring a gift back
	var f := _house(1000)
	GameKingdom.give(f, id)
	ok(f.heir.gold == 900, "a gift is gone")
	_pass_on(f)
	ok(f.heir.gold <= 900 and GameKingdom.regard(f, id) == 10, "and stays gone with the next heir, whom the town still knows")


## Prices in a town of the house's: a twentieth off, and never below what its shops would pay.
func test_floor() -> void:
	var d := _house()
	d.world.location = "ironford"
	for i in 5:
		GameSaga._deed(d, "warriors_order", 40.0, "test")
	var plain := GameItems.price_mult(d)
	_own(d, "ironford")
	ok(is_equal_approx(GameItems.price_mult(d), plain * 0.95), "the house pays a twentieth less in its own town (%s, %s)" % [plain, GameItems.price_mult(d)])
	d.far_at = GameKingdom.OUT
	ok(is_equal_approx(GameItems.price_mult(d), plain), "but not when the heir is out in the far world")
	d.far_at = ""
	d.world.location = "hearthmere"
	ok(GameKingdom.mult(d, "price_mult") == 1.0, "nor in a town that is not its own")
	d.world.location = "ironford"
	for k in GameWorldEvents.EFFECTS:
		if k != "price_mult":
			ok(GameKingdom.mult(d, k) == 1.0, "%s is untouched by a town held" % k)
	# every cut the game has, all at once
	d.saga["towns"] = {"ironford": 100000.0}
	d.saga["office"] = {"id": "guildmaster", "town": "ironford", "until": 99, "tax": "low", "gen": 1}
	d.saga["god"] = {"id": "vesk", "favor": 100}
	d.heir.traits = d.heir.traits.duplicate()
	for t in GameData.traits:
		if GameData.trait_def(str(t)).get("effects", []).any(func(e): return e["stat"] == "persuasion" and float(e["value"]) > 0.0):
			d.heir.traits.append(str(t))
	for i in 5:
		GameSaga._deed(d, "warriors_order", 40.0, "test")
	d.saga["estate"] = {"market": {"idx": {"ironford": 0.6}, "goods": 0}}
	d.world_event = {"id": "golden_age", "until": 9999}
	ok(GameItems.persuasion(d) >= 0.3, "(a charming heir: %s)" % GameItems.persuasion(d))
	var under: Array = []
	var clamped := 0
	for id in GameData.items:
		if float(GameItems.item_def(str(id)).get("price", 0)) <= 0.0:
			continue
		var best := GameShops.best_price(d, str(id))
		if GameItems.price(d, str(id)) < best:
			under.append(id)
		if GameItems.price(d, str(id)) == best:
			clamped += 1
		for s in GameShops.data()["shops"]:
			if GameShops.price(d, str(s["id"]), {"kind": "item", "id": str(id)}) < best:
				under.append("%s at %s" % [id, s["id"]])
	ok(under.is_empty() and clamped > 0, "with every cut together nothing is bought for less than it sells for (%d held at the floor; %s)" % [clamped, str(under.slice(0, 3))])
	under = []
	for m in GameMaterials.ids():
		if GameShops.price(d, str(GameShops.data()["shops"][0]["id"]), {"kind": "material", "id": m, "n": 5}) < GameShops.best_material_price(d, m) * 5:
			under.append(m)
	ok(under.is_empty(), "nor any material")


func test_years() -> void:
	var far := _far(3)
	for tax in ["low", "fair", "high"]:
		var a := _house(500)
		var b := _house(500)
		for d in [a, b]:
			for i in 3:
				_own(d, far[i])
				GameKingdom.set_tax(d, far[i], tax)
				GameKingdom.set_share(d, far[i], 25 * i)
			d.kingdom_gen = 1   # (the Charter's own laws; the Watch's hosts are test_game_watch.gd's)
		var one := _years(a, 20.0)
		var many: Array = []
		for y in 20:
			many.append_array(_years(b, 1.0))
		ok(JSON.stringify(a.kingdom) == JSON.stringify(b.kingdom) and a.heir.gold == b.heir.gold and one == many, "a step of twenty years is twenty of one (%s tax: %d gold)" % [tax, a.heir.gold])
	var d := _house(0)
	var h := _own(d, far[0])
	h["homes"] = 10
	ok(GameKingdom.dues(d, h) == 80 and GameKingdom.reeve(d) == 20, "ten homes at a fair tax and order 60 pay 80, less a reeve's 20")
	h["order"] = 100
	ok(GameKingdom.dues(d, h) == 104, "order pays up to 1.3")
	GameKingdom.set_tax(d, far[0], "high")
	h["order"] = 60
	ok(GameKingdom.dues(d, h) == 128 and GameKingdom.order_after(d, h) == 56, "a high tax pays more and costs order")
	GameKingdom.set_tax(d, far[0], "low")
	ok(GameKingdom.dues(d, h) == 40 and GameKingdom.order_after(d, h) == 62, "a low one the other way")
	# a feast, once a year
	d.heir.gold = 1000
	ok(GameKingdom.feast(d, far[0])["ok"] and int(h["order"]) == 65 and d.heir.gold == 940 and not GameKingdom.feast(d, far[0])["ok"], "a feast lifts the order once a year, from the purse")
	d.world.year += 1.0
	h["chest"] = 100
	ok(GameKingdom.feast(d, far[0])["ok"] and int(h["chest"]) == 40 and d.heir.gold == 940, "or from the chest when it can")
	ok(_years(d, 0.0).is_empty(), "no time, no news")


## The losing rule: slowly, and warned of each year.
func test_losing() -> void:
	var id: String = _far(1)[0]
	var d := _house(0)
	var h := _own(d, id)
	GameKingdom.set_tax(d, id, "high")
	h["order"] = 20
	ok(GameKingdom.warning(h) == "", "at 20 nothing is said")
	var told := _years(d, 1.0)
	ok(int(h["low"]) == 1 and told.any(func(m): return str(m).contains("angry")) and GameKingdom.warning(h) != "" and GameCouncil.holds(d, "town_angry"), "the first bad year is told, on the panel and by the council too")
	told = _years(d, 1.0)
	ok(int(h["low"]) == 2 and told.any(func(m): return str(m).contains("2 of 3")), "and the second")
	var saved := JSON.stringify(d.to_save())
	var gold := d.heir.gold
	told = _years(d, 1.0)
	ok(not GameKingdom.holds(d, id) and d.heir.gold == gold and told.any(func(m): return str(m).contains("charter back")), "in the third the town takes its charter back, and pays nothing")
	# eased in time, it stays
	var e := GameDynasty.from_dict(JSON.parse_string(saved))
	var k := GameKingdom.holding(e, id)
	ok(int(k["low"]) == 2, "the count is saved")
	GameKingdom.set_tax(e, id, "low")
	k["order"] = 18
	_years(e, 1.0)
	ok(int(k["low"]) == 0 and GameKingdom.holds(e, id), "a lower tax in time keeps it")
	# from calm, a high tax takes many years to lose a town
	var f := _house(0)
	_own(f, id)
	GameKingdom.set_tax(f, id, "high")
	f.kingdom_gen = 1   # (by its order alone: no host ever comes)
	var n := 0
	while GameKingdom.holds(f, id) and n < 200:
		_years(f, 1.0)
		n += 1
	ok(n >= 15 and n < 200, "a high tax and no care loses a calm town after %d years" % n)
	var g := _house(0)
	_own(g, id)
	_years(g, 500.0)
	ok(GameKingdom.holds(g, id), "a fair one never does")


func test_watching() -> void:
	var far := _far(4)
	var d := _house(0)
	for id in far:
		_own(d, id)
	var list := GameKingdom.holdings(d)
	ok(GameKingdom.watches(d) == 2 and GameKingdom.watched(d, list[1]) and not GameKingdom.watched(d, list[2]), "an heir watches over two towns")
	list[2]["homes"] = int(list[0]["homes"])
	ok(absi(GameKingdom.dues(d, list[2]) - int(round(GameKingdom.dues(d, list[0]) * 0.75))) <= 1 and GameKingdom.order_after(d, list[2]) == 58, "one past that pays three quarters and frets")
	d.house["hall"] = 3
	ok(GameKingdom.watches(d) == 5 and GameKingdom.watched(d, list[3]), "a great hall makes it five")


func _pass_on(d: GameDynasty) -> void:
	d._die("old age")
	ok(d.state == "succession", "(the heir dies)")
	d.choose_heir(0)
	d.pending_event = {}


func test_heirs() -> void:
	var far := _far(2)
	var d := _house(1000)
	_own(d, far[0])
	_own(d, far[1])
	GameKingdom.holding(d, far[0])["chest"] = 321
	d.far_at = far[0]
	_pass_on(d)
	ok(GameKingdom.holdings(d).size() == 2 and int(GameKingdom.holding(d, far[0])["chest"]) == 321, "the towns pass whole to the next heir")
	ok(GameKingdom.holdings(d).all(func(h): return int(h["order"]) == 50) and d.far_at == "", "a little less sure of them")
	ok(d.journal.filter(func(l): return str(l).contains("the house's towns") and str(l).contains("order)")).size() == 1, "and the journal says so once")


## Nobody under 18 rules: the elders keep the towns as they stand, and no town is lost before the heir is grown.
func test_young() -> void:
	var far := _far(2)
	var d := _house(100000)
	_own(d, far[0])
	var h := GameKingdom.holding(d, far[0])
	h["chest"] = 1000
	_trust(d, far[1])
	d.heir.age = 15.0
	var before := JSON.stringify([d.kingdom, d.heir.gold])
	for res in [GameKingdom.set_tax(d, far[0], "low"), GameKingdom.set_share(d, far[0], 50), GameKingdom.put_in(d, far[0]), GameKingdom.feast(d, far[0]), GameKingdom.give_up(d, far[0]),
			GameKingdom.give(d, far[1]), GameKingdom.serve(d, far[1]), GameKingdom.buy(d, far[1])]:
		ok(not res["ok"] and str(res["message"]).contains("not yet 18"), "a child rules nothing: %s" % res["message"])
	ok(JSON.stringify([d.kingdom, d.heir.gold]) == before and d.battle == null, "and nothing changed")
	for i in 90:
		if GameKingdom.say(d, {"place": far[0]}, i) != "":
			ok(false, "nobody calls a child lord or lady")
	h["order"] = 0
	h["tax"] = "high"
	for i in 3:
		d.heir.age += 1.0
		_years(d, 1.0)
	ok(GameKingdom.holds(d, far[0]) and int(GameKingdom.holding(d, far[0])["low"]) == 1, "only the year they turn 18 counts toward losing it (%d)" % int(h["low"]))
	ok(GameKingdom.set_tax(d, far[0], "low")["ok"], "and at 18 they rule")
	d = _house()
	_own(d, far[0])
	d.heir.age = 60.0
	_years(d, 1.0)
	_pass_on(d)
	d.heir.age = 15.0
	var msgs: Array = []
	GameKingdom.on_succession(d, d.heir, msgs)
	ok(str(msgs[0]).contains("elders") and not str(msgs[0]).contains("lord") and not str(msgs[0]).contains("lady"), "a young heir is told of the elders")


func test_service() -> void:
	var id: String = _far(1)[0]
	var d := _house(1000)
	var res := GameKingdom.serve(d, id)
	ok(res["ok"] and d.battle != null and d.kingdom.has("fight"), "a service is a fight")
	ok(not GameKingdom.serve(d, id)["ok"] and not GameKingdom.give(d, id)["ok"], "nothing else is done meanwhile")
	d.battle.result = "victory"
	var msgs := d.finish_battle()
	d.pending_event = {}
	ok(GameKingdom.regard(d, id) == 15 and not d.kingdom.has("fight") and msgs.any(func(m): return str(m).contains("remembers")), "won, the town remembers it")
	ok(not GameKingdom.serve(d, id)["ok"] and GameKingdom.service_error(d, id).contains("before the year"), "once in two years")
	d.world.year += 2.0
	ok(GameKingdom.serve(d, id)["ok"], "then again")
	d.battle.result = "fled"
	d.finish_battle()
	d.pending_event = {}
	ok(GameKingdom.regard(d, id) == 15 and not d.kingdom.has("fight"), "fled, it is worth nothing")
	# a fight the town did not ask for says nothing to it
	d.start_encounter([GameSaga.era_foe(d)])
	d.battle.result = "victory"
	d.finish_battle()
	d.pending_event = {}
	ok(GameKingdom.regard(d, id) == 15, "another fight is no service")
	# saved in the middle of one
	d.world.year += 2.0
	GameKingdom.serve(d, id)
	var v: Dictionary = JSON.parse_string(JSON.stringify(d.to_save()))
	var back := GameDynasty.from_dict(v)
	ok(back.battle != null and back.kingdom.has("fight"), "a save in the fight keeps it")
	v.erase("battle")
	ok(not GameDynasty.from_dict(v).kingdom.has("fight"), "and with no fight in the save there is none")


## Gives the house a town with no questions asked (what buying it would write).
func _force(d: GameDynasty, id: String) -> Dictionary:
	for i in 5:
		GameSaga._deed(d, GameKingdom.keeper(id), 40.0, "test")
	return _own(d, id)


func test_old_systems() -> void:
	var d := _house()
	d.world.location = "ironford"
	d.saga["office"] = {"id": "mayor", "town": "ironford", "until": 99, "tax": "low", "gen": 1}
	d.saga["holds"] = {"ironford": "crown", "_side": "crown"}
	var side := str(GameSaga.data()["war_sides"][0]["id"])
	var other := str(GameSaga.data()["war_sides"][1]["id"])
	d.saga["holds"] = {"ironford": other, "_side": side}
	ok(GameSaga.held_by(d, "ironford") != "" and GameSaga.hold_lines(d).size() == 1, "(a war left it to the other side)")
	_force(d, "ironford")
	ok(not d.saga.has("office") and d.journal.any(func(l): return str(l).contains("ends with thanks")), "a mayor's term there ends with thanks")
	ok(GameSaga.stand_error(d, "mayor").contains("no mayor"), "and none can be stood for")
	ok(GameSaga.stand_error(d, "guildmaster") != GameSaga.stand_error(d, "mayor"), "the guild still has its master")
	ok(GameSaga.held_by(d, "ironford") == "" and GameSaga.hold_lines(d).is_empty() and is_equal_approx(GameSaga.mult(d, "price_mult"), 1.0), "no side of the war holds it or sets its prices")
	# a war's end rolls as ever, and leaves the town alone
	var kept := 0
	for s in range(1, 60):
		var a := _house(1000, s)
		var b := _house(1000, s)
		for e in [a, b]:
			e.saga["war"] = {"side": side, "began": 1, "points": 2}
			e.world_event = {}
		for t in ["hearthmere", "ironford", "brinehaven"]:
			_put_holding(b, t)
		var ma: Array = []
		var mb: Array = []
		GameSaga._war_year(a, 3, ma)
		GameSaga._war_year(b, 3, mb)
		var town := str((a.saga["holds"] as Dictionary).keys()[0])
		ok(a.heir.gold == b.heir.gold and a.saga["holds"]["_side"] == b.saga["holds"]["_side"], "the same war pays the same")
		if town != "kingshold":
			kept += 1
			ok(not b.saga["holds"].has(town) and str(mb).contains("stays with House"), "%s stays the house's" % town)
		else:
			ok(b.saga["holds"].get(town) == a.saga["holds"][town], "a town that is not the house's is taken as ever")
	ok(kept > 0, "(it was tried)")


func _put_holding(d: GameDynasty, id: String) -> void:
	var t := GameKingdom.town(d, id)
	GameKingdom._put(d, "holdings", GameKingdom.holdings(d) + [{"id": id, "kind": "town", "name": t["name"], "x": t["x"], "z": t["z"], "arch": t["arch"], "since": 0, "paid": 3000, "homes": 10,
		"order": 60, "low": 0, "tax": "fair", "share": 0, "chest": 0, "feast": -1}])
	d.kingdom_gen = GameKingdom.CURRENT


## A town makes no fighter and hands out nothing.
func test_no_power() -> void:
	var a := _house(1000)
	var b := _house(1000)
	for id in _far(8):
		_put_holding(b, id)
	for d in [a, b]:
		d.heir.refresh_derived()
	ok(a.heir.max_hp() == b.heir.max_hp() and a.heir.attack() == b.heir.attack() if a.heir.has_method("attack") else a.heir.max_hp() == b.heir.max_hp(), "eight towns give no strength")
	var xp := [b.heir.level, b.heir.xp, JSON.stringify(b.stores)]
	_years(b, 30.0)
	ok([b.heir.level, b.heir.xp, JSON.stringify(b.stores)] == xp, "no XP and no materials by the year")


func test_save() -> void:
	var far := _far(8)
	var d := _house(777)
	for id in far:
		_own(d, id)
	_trust(d, "brinehaven")
	d.kingdom_gen = 1
	_years(d, 30.0)
	var text := JSON.stringify(d.to_save())
	var back := GameDynasty.from_dict(JSON.parse_string(text))
	ok(JSON.stringify(back.kingdom) == JSON.stringify(d.kingdom) and back.kingdom_gen == d.kingdom_gen, "a kingdom comes back from its save as it was")
	ok(JSON.stringify(back.to_save()) == text, "to the byte")
	ok(back.kingdom.keys() == ["holdings", "regard"], "in its fixed order")
	var size := JSON.stringify(d.kingdom).length()
	ok(size < 6000, "eight towns take %d bytes" % size)
	var bare := _house(777)
	var fp := GameReplay.fingerprint(bare)
	bare.kingdom_gen = 1
	ok(GameReplay.fingerprint(bare) == fp and bare.to_dict()["kingdom_gen"] == 1, "the kingdom's version is no part of a replay's fingerprint")


func test_damaged() -> void:
	var far := _far(3)
	var good := _house()
	_own(good, far[0])
	var h: Dictionary = GameKingdom.holding(good, far[0]).duplicate(true)
	for junk in [null, 3, "x", [], [1, 2], {}, {"holdings": 4}, {"holdings": {"a": 1}, "regard": "no", "fight": 3}, {"holdings": [null, 3, [], {}]}]:
		ok(GameKingdom.load_state(junk).is_empty(), "junk is no kingdom: %s" % str(junk))
	var bad := h.duplicate(true)
	bad.merge({"order": -500, "low": 99, "tax": "ruinous", "share": 100, "chest": -40, "paid": -3000, "homes": 1_000_000, "feast": "no", "since": NAN, "name": "\n" + "x".repeat(500)}, true)
	var got: Dictionary = GameKingdom.load_state({"holdings": [bad]})["holdings"][0]
	ok(got["order"] == 0 and got["low"] == 2 and got["tax"] == "fair" and got["share"] == 0 and got["chest"] == 0 and got["paid"] == 0 and got["homes"] == 200 and got["feast"] == -1 and got["since"] == 0 and str(got["name"]).length() == 40,
		"damaged numbers fall to safe ones: %s" % str(got))
	bad = h.duplicate(true)
	bad.merge({"chest": 1e300, "paid": INF}, true)
	got = GameKingdom.load_state({"holdings": [bad]})["holdings"][0]
	ok(got["chest"] == GameKingdom.GOLD_MAX and got["paid"] == 0, "a chest past counting is capped")
	var lots: Array = []
	for i in 500:
		var x := h.duplicate(true)
		x["id"] = "far:%d:3:town:0" % (i + 2)
		lots.append(x)
	ok(GameKingdom.load_state({"holdings": lots})["holdings"].size() == 8, "five hundred towns are eight")
	ok(GameKingdom.load_state({"holdings": [h, h, h]})["holdings"].size() == 1, "the same town is held once")
	ok(not GameKingdom.load_state({"holdings": [h], "regard": [{"id": far[0], "x": h["x"], "z": h["z"]}]}).has("regard"), "and not courted while it is held")
	for id in ["", "atlantis", "far:1:1:dungeon:0", "far:x:y:town:0", "kingshold", "whispering_woods", 7, null]:
		var x := h.duplicate(true)
		x["id"] = id
		ok(GameKingdom.load_state({"holdings": [x]}).is_empty(), "'%s' is no town to hold" % str(id))
	var gone := h.duplicate(true)
	gone["x"] = "west"
	ok(GameKingdom.load_state({"holdings": [gone]}).is_empty(), "nor is one that is nowhere")
	gone = h.duplicate(true)
	gone["kind"] = "castle"
	ok(GameKingdom.load_state({"holdings": [gone]}).is_empty(), "nor a kind the game does not know")
	var r: Dictionary = GameKingdom.load_state({"regard": [{"id": "ironford", "gifts": 9999, "deeds": -4, "given": 500, "year": "x", "service": INF}, {"id": "hearthmere"}, {"id": "brinehaven"}, {"id": far[0], "x": 3000, "z": 3000}]})
	ok(r["regard"].size() == 3 and r["regard"][0]["gifts"] == 40 and r["regard"][0]["deeds"] == 0 and r["regard"][0]["given"] == 20 and r["regard"][0]["service"] == -1, "a damaged regard is bounded: %s" % str(r))
	for junk in [null, "x", -4, NAN, [], 99]:
		var g := GameKingdom.load_gen(junk, {})
		ok(g == (GameKingdom.CURRENT if typeof(junk) == TYPE_INT and junk == 99 else 0), "a damaged version is a house's with none: %s" % str(junk))
	ok(GameKingdom.load_gen(null, {"holdings": [h]}) == 1, "and a house that holds a town is never without one")
	var save := good.to_save()
	save["kingdom"]["holdings"].append({"id": far[1], "kind": "town", "x": 1e30, "z": 5})
	var back := GameDynasty.from_dict(JSON.parse_string(JSON.stringify(save)))
	ok(GameKingdom.holdings(back).size() == 1, "a damaged save plays on")
	back.rest()


## A far town is held and managed with nothing of it loaded, and is never mistaken for the home place the text game has the heir in.
func test_far() -> void:
	var d := _house()
	var id: String = _far(1)[0]
	var h := _own(d, id)
	ok(not GameWorldGen.runtime_places().any(func(p): return str(p["id"]) == id), "(its block is not loaded)")
	d.far_known = []
	GameFarTravel.forget_spots()
	ok(GameKingdom.town(d, id)["name"] == h["name"], "its name and place are the holding's own")
	ok(GameKingdom.set_tax(d, id, "high")["ok"] and GameKingdom.set_share(d, id, 50)["ok"] and GameKingdom.put_in(d, id)["ok"] and GameKingdom.feast(d, id)["ok"], "it is managed from anywhere")
	_years(d, 3.0)
	ok(not GameWorldGen.runtime_places().any(func(p): return str(p["id"]) == id), "and three years ask for no block of the land")
	ok(d.world.location == "hearthmere" and GameKingdom.place_in(d) == "hearthmere" and not GameKingdom.holds(d, d.world.location), "the text game has the heir in the home town")
	# the open world says which town the heir stands in
	var sb := GameSandbox.start(d)
	ok(sb.town_id() == "hearthmere" and sb.town_here() == "Hearthmere", "at home: %s" % sb.town_id())
	sb.heir = Vector2i(int(h["x"]), int(h["z"]))
	sb.refresh()
	ok(sb.town_id() == id and sb.town_here() == str(h["name"]), "in the far town: %s, %s" % [sb.town_id(), sb.town_here()])
	ok(d.far_at == id and is_equal_approx(GameKingdom.mult(d, "price_mult"), 0.95), "and its prices are the owner's")
	sb.heir = Vector2i(int(h["x"]) + 120, int(h["z"]))
	sb.refresh()
	ok(sb.town_id() != id and d.far_at == GameKingdom.OUT and GameKingdom.mult(d, "price_mult") == 1.0, "out on the land they are not")
	sb.heir = Vector2i(int(GameWorldGen.anchor("hearthmere")["x"]), int(GameWorldGen.anchor("hearthmere")["z"]))
	sb.refresh()
	ok(d.far_at == "", "home again, neither")


func test_voice() -> void:
	var d := _house()
	var id: String = _far(1)[0]
	var h := _own(d, id)
	var who := {"id": "p", "place": id, "creature": "", "asleep": false}
	var said := {}
	var quiet := 0
	for i in 3000:
		var s := GameKingdom.say(d, who, i * 7919)
		if s == "":
			quiet += 1
		else:
			said[s] = true
			ok(not s.contains("{") and s.contains(GameKingdom.title(d.heir)) or s.contains(str(h["name"])), "a greeting is whole: %s" % s) if said.size() < 6 else null
	ok(said.size() == GameKingdom.data()["greet"].size() and quiet > 1000, "people greet their %s, and not every time" % GameKingdom.title(d.heir))
	h["order"] = 10
	ok(GameKingdom.say(d, who, 0) in GameKingdom.data()["greet_low"].map(func(l): return str(l).format({"title": GameKingdom.title(d.heir), "town": h["name"]})), "an angry town says so")
	ok(GameKingdom.say(d, {"id": "p", "place": "hearthmere", "creature": "", "asleep": false}, 0) == "", "in another town nobody does")
	d.heir.sex = GameSex.FEMALE
	ok(GameKingdom.title(d.heir) == "lady", "a lady")
	d.heir.sex = GameSex.MALE
	ok(GameKingdom.title(d.heir) == "lord", "or a lord")
	_trust(d, "brinehaven")
	ok(not GameCouncil.holds(d, "town_trusts") or GameKingdom.rank_met(d, "brinehaven"), "the council speaks of a town that would sell only when it would")
	_trust(d, _far(2)[1])
	ok(GameCouncil.holds(d, "town_trusts"), "and does when it would")


func test_marks() -> void:
	var d := _house()
	var id: String = _far(1)[0]
	var h := _own(d, id)
	d.far_known = []
	var m := GameFarTravel.mark(d, id)
	ok(m.get("name", "") == h["name"] and bool(m["known"]), "a town the record let go is still on the map")
	ok(GameFarTravel.marks(d, GameWorldGen.bounds()).filter(func(x): return x["id"] == id).size() == 1, "once")
	GameFarTravel.note(d, {"id": id, "type": "town", "name": h["name"], "x": h["x"], "z": h["z"], "archetype": h["arch"]}, true)
	ok(GameFarTravel.marks(d, GameWorldGen.bounds()).filter(func(x): return x["id"] == id).size() == 1, "and once when the record has it")
	# the banner
	ok(KingdomArt.flies(d, {"k": "jamb", "p": "ironford", "town": id}) and not KingdomArt.flies(d, {"k": "tower", "p": id}) and not KingdomArt.flies(d, {"k": "jamb", "p": "ironford"}), "the banner flies from a held town's gate towers only")
	_put_holding(d, "ironford")
	var a := GameWorldGen.anchor("ironford")
	var view := Rect2i(int(a["x"]) - 60, int(a["z"]) - 60, 120, 120)
	var jambs := GameWalls.pieces_in(view).filter(func(p): return str(p["k"]) == "jamb")
	var flags := KingdomArt.props(d, view, Color.WHITE)
	var gates: int = GameWalls.gates("ironford").size()
	ok(gates > 0 and flags.size() == 2 * gates, "one on each of the two towers of Ironford's %d gates (%d)" % [gates, flags.size()])
	ok(flags.all(func(f): return jambs.any(func(p): return Vector2(float(p["x"]) + 0.5, float(p["z"]) + 0.5).distance_to(Vector2(f["x"], f["z"])) < 1.5)), "each over the tower by a passage")
	ok(range(flags.size()).all(func(i): return range(i).all(func(j): return Vector2(flags[i]["x"], flags[i]["z"]).distance_to(Vector2(flags[j]["x"], flags[j]["z"])) > 2.0)), "and no two on one tower")
	ok(KingdomArt.props(_house(), view, Color.WHITE).is_empty(), "and none with no kingdom")
	var plain := KingdomArt.field_color(d)
	d.bloodline["crest"] = {"shape": "round", "field": "azure", "charge": "star"}
	ok(KingdomArt.field_color(d) != plain and KingdomArt.field_color(d) == Color.html("#2f5d9b"), "in the colour of the house's crest")


## A later stage's part, heard by every hook.
class Part:
	extends RefCounted
	static var heard: Array = []

	static func load_part(_saved: Dictionary, _h: Dictionary) -> void:
		heard.append("load")

	static func on_year(_d: GameDynasty, _h: Dictionary, _y: int, _told: Array) -> void:
		heard.append("year")

	static func on_succession(_d: GameDynasty, _c: GameHeir, _msgs: Array) -> void:
		heard.append("heir")

	static func mult(_d: GameDynasty, key: String) -> float:
		return 0.5 if key == "price_mult" else 1.25

	static func row(_panel: Control, _h: Dictionary) -> void:
		heard.append("row")


func test_parts() -> void:
	var d := _house()
	_own(d, _far(1)[0])
	ok(GameKingdom.PARTS == [GameSettle, GameWatch, GameWorks, GameLeague, GameCrown], "the later stages stand in PARTS: the settlements, the Watch, the works, the league and the crown")
	GameKingdom.PARTS.append(Part)
	_years(d, 2.0)
	GameKingdom.on_succession(d, d.heir, [])
	GameKingdom.load_state(d.kingdom)
	ok(Part.heard == ["year", "year", "heir", "load"], "a later stage is called by each hook: %s" % str(Part.heard))
	ok(GameKingdom.mult(d, "work_gold_mult") == 1.25 and GameKingdom.mult(d, "price_mult") == 0.95, "its numbers count, and no price falls more than a twentieth for it")
	GameKingdom.PARTS.erase(Part)


func test_long_run() -> void:
	var d := _house(1000)
	for id in _far(8):
		_own(d, id)
		GameKingdom.set_share(d, id, 50)
	var t0 := Time.get_ticks_usec()
	for y in 1000:
		_years(d, 1.0)
	var per := float(Time.get_ticks_usec() - t0) / 1000.0
	var size := JSON.stringify(d.kingdom).length()
	ok(per < 5000.0, "a year of eight towns takes %.0f microseconds" % per)
	ok(size < 6000, "and after a thousand they take %d bytes" % size)
	print("  a year of 8 holdings: %.0f us; %d bytes saved" % [per, size])
	var none := _house()
	t0 = Time.get_ticks_usec()
	for i in 10000:
		GameKingdom.note_at(none, 5000, 5000)
	var bare := float(Time.get_ticks_usec() - t0) / 10000.0
	t0 = Time.get_ticks_usec()
	for i in 10000:
		GameKingdom.note_at(d, 5000, 5000)
	print("  a step: %.2f us with no kingdom, %.2f us with 8 holdings" % [bare, float(Time.get_ticks_usec() - t0) / 10000.0])


# ---------------------------------------------------------------- the panel

func _words(n: Node) -> String:
	var out := ""
	for l in n.find_children("*", "Label", true, false):
		out += (l as Label).text + "\n"
	for b in n.find_children("*", "Button", true, false):
		out += (b as Button).text + "\n"
	return out


func _press(p: Node, node_name: String) -> void:
	var b := p.find_child(node_name, true, false) as Button
	ok(b != null and not b.disabled, "%s can be pressed" % node_name)
	if b != null and not b.disabled:
		b.grab_focus()
		b.pressed.emit()
	await process_frame
	await process_frame


func _panel(d: GameDynasty, place: String = "?") -> Control:
	var p: Control = KingdomPanel.new()
	p.dynasty = d
	p.place = place
	root.add_child(p)
	await process_frame
	return p


func test_panel() -> void:
	root.size = Vector2i(1280, 720)
	var d := _house(50000)
	d.world.location = "ironford"
	d.saga["towns"] = {"ironford": 100000.0}
	d.saga["office"] = {"id": "mayor", "town": "ironford", "until": 99, "tax": "low", "gen": 1}
	d.saga["holds"] = {"ironford": str(GameSaga.data()["war_sides"][0]["id"]), "_side": str(GameSaga.data()["war_sides"][1]["id"])}
	d.house_goals["done"] = {"rule_ironford": {"gen": 1, "year": 1, "heir": "Tess"}}
	for i in 5:
		GameSaga._deed(d, "warriors_order", 40.0, "test")
	var p: Control = await _panel(d)
	var w := _words(p)
	ok(w.contains("Ironford") and w.contains("holds office here") and w.contains("goal of ruling") and w.contains("made it grow") and w.contains("last war") and w.contains("keep this town"),
		"goals, office, investment, war and keepers are one story: %s" % w.left(900))
	await _press(p, "Give")
	ok(GameKingdom.courting(d, "ironford")["gifts"] == 10 and _words(p).contains("Gifts to the town: 10"), "a gift is given, and shown")
	ok(p.get_viewport().gui_get_focus_owner() == p.find_child("Give", true, false), "and the button keeps the focus, for keyboard and gamepad")
	await _press(p, "Drop_ironford")
	ok(p.get_viewport().gui_get_focus_owner() == p.find_child("AskNo", true, false), "letting a town be asks first, with No in hand")
	await _press(p, "AskNo")
	ok(not GameKingdom.courting(d, "ironford").is_empty(), "No does nothing")
	await _press(p, "Charter")
	ok(GameKingdom.holdings(d).is_empty() and _words(p).contains("Buy Ironford for"), "so does buying")
	await _press(p, "AskYes")
	ok(GameKingdom.holds(d, "ironford") and p.get_viewport().gui_get_focus_owner() == p.find_child("Manage_ironford", true, false), "Yes buys it, and the focus is on its card")
	ok(p.find_child("Give", true, false) == null and _words(p).contains("Order 60 of 100"), "its card replaces the courting")
	await _press(p, "Tax_high_ironford")
	await _press(p, "Share_50_ironford")
	await _press(p, "Feast_ironford")
	await _press(p, "Put_ironford")
	var h := GameKingdom.holding(d, "ironford")
	ok(h["tax"] == "high" and h["share"] == 50 and h["order"] == 65 and h["chest"] == 100, "tax, share, feast and chest are set from it: %s" % str(h))
	ok((p.find_child("Tax_high_ironford", true, false) as Button).disabled, "the tax in force is shown as such")
	h["order"] = 5
	h["low"] = 1
	p._build()
	ok(p.find_child("Warning_ironford", true, false) != null, "an angry town is warned of")
	await _press(p, "Manage_ironford")
	ok(p.find_child("Tax_high_ironford", true, false) == null, "a card folds away")
	await _press(p, "Manage_ironford")
	await _press(p, "GiveUp_ironford")
	ok(_words(p).contains("Give up Ironford?") and GameKingdom.holds(d, "ironford"), "giving up asks first")
	await _press(p, "AskYes")
	ok(d.kingdom.is_empty(), "and then it is done")
	ok(p.get_viewport().gui_get_focus_owner() != null and p.is_ancestor_of(p.get_viewport().gui_get_focus_owner()), "the focus stays in the panel")
	p.queue_free()
	await process_frame
	# every part draws in a panel, with a later stage's row on the card
	_put_holding(d, "ironford")
	Part.heard = []
	var parts: Array = GameKingdom.PARTS.duplicate()
	GameKingdom.PARTS.append(Part)
	p = await _panel(d)
	ok("row" in Part.heard, "a later stage's section is on the card")
	GameKingdom.PARTS.erase(Part)
	p.queue_free()
	d.world.location = "whispering_woods"
	d.kingdom = {}
	p = await _panel(d)
	ok(_words(p).contains("stands in no town") and p.find_child("Give", true, false) == null, "out of any town it says so")
	p.queue_free()
	d.world.location = "kingshold"
	p = await _panel(d)
	ok(_words(p).contains("No charter is sold") and p.find_child("Charter", true, false) == null, "in Kingshold it says why not")
	p.queue_free()
	await process_frame


## Over the open world, in a far town: F5 opens the panel on the town the heir stands in, not on the text game's.
func test_panel_far() -> void:
	var app: Node = GameApp.new()
	root.add_child(app)
	await process_frame
	app.closed_badly = false
	app.new_game("Tess", "warrior", "faetouched", 7)
	await process_frame
	var d: GameDynasty = app.dynasty
	d.pending_event = {}
	d.heir.gold = 50000
	d.heir.age = 30.0
	app.show_sandbox()
	for i in 3:
		await process_frame
	var map: Node = app.current
	var id: String = _far(1)[0]
	var t := GameKingdom.town(d, id)
	map.sb.heir = Vector2i(int(t["x"]), int(t["z"]))
	map.sb.refresh()
	await process_frame
	map._toggle_panel("kingdom")
	await process_frame
	var p: Control = null
	for c in map.get_children():
		if c.get_script() == KingdomPanel:
			p = c
	ok(p != null and p.place == id and _words(p).contains(str(t["name"])), "the panel is on the far town: %s" % (p.place if p != null else "none"))
	if p != null:
		await _press(p, "Give")
		ok(not GameKingdom.courting(d, id).is_empty() and GameKingdom.courting(d, "hearthmere").is_empty(), "and the gift is that town's")
	map._toggle_panel("kingdom")
	await process_frame
	d.far_at = GameKingdom.OUT
	app.show_state()
	for i in 3:
		await process_frame
	ok(d.far_at == "", "leaving the open world forgets where it had the heir")
	app.queue_free()
	await process_frame


## A service from the panel gives the screen to the fight.
func test_panel_service() -> void:
	var d := _house(50000)
	var p: Control = await _panel(d, "hearthmere")
	await _press(p, "Serve")
	ok(d.battle != null and (not is_instance_valid(p) or p.is_queued_for_deletion()), "the panel steps aside for the fight")
	await process_frame
