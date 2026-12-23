## The deeper estate: several businesses of a kind in several towns, the bank's loans and what falling behind brings, and a will that leaves
## things by name. A house with one of each kind, an old debt and a will of gold plays exactly as before, nothing makes gold from nothing,
## and the autopilot meets none of it.
## Run: godot --headless --path . -s res://tests/test_game_estate_deeper.gd
extends SceneTree

const EstatePanel := preload("res://ui/play/estate_panel.gd")
const BloodlinePanel := preload("res://ui/play/bloodline_panel.gd")
const SuccessionScreen := preload("res://ui/play/succession_screen.gd")
const Drama := preload("res://core/game/game_family_drama.gd")
## Thirty years and a succession of a house saved before any of this (see _old_life), as main played them before it.
const OLD_LIVES := {71: "7878a3ee8ff606cf", 72: "f602232bb13b8d2b", 73: "6f35591cbd7472ae"}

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
	GameDynasty.save_path = "user://test_estate_deeper.json"
	test_old_house()
	test_places()
	test_selling()
	test_credit()
	test_steps()
	test_debt_down_the_line()
	test_no_free_gold()
	test_will_gifts()
	test_will_feelings()
	test_will_bounds()
	test_save()
	test_damaged()
	test_untouched()
	await test_panels()
	await test_succession_card()
	print("deeper estate tests: %d checks, %d failures" % [checks, fails])
	quit(1 if fails > 0 else 0)


func _house(seed_value: int = 71, gold: int = 50000) -> GameDynasty:
	var d := GameDynasty.new_game(seed_value, "Tess", "warrior", "faetouched", "human")
	d.pending_event = {}
	d.heir.gold = gold
	return d


## A house with `n` children at home or more, the first seed from `from` that has them.
func _family(n: int, from: int = 1, drama: bool = false) -> GameDynasty:
	for s in range(from, from + 400):
		var d := _house(s, 4000)
		d.heir.age = maxf(d.heir.age, d.heir.family_min_age())
		d.found_family(0)
		if d.state == "life" and d.heir.children.size() >= n:
			if drama:
				Drama.begin(d)
			return d
	return null


func _pass(d: GameDynasty, years: int, msgs: Array = []) -> Array:
	d.world.year += float(years)
	GameBloodline.on_years(d, float(years), msgs)
	return msgs


func _back(d: GameDynasty) -> GameDynasty:
	return GameDynasty.from_dict(JSON.parse_string(JSON.stringify(d.to_dict())))


# ---------------------------------------------------------------- a house from before

func _old_life(s: int) -> String:
	var d := _house(s, 9000)
	d.saga["estate"] = {"businesses": [
		{"kind": "smithy", "town": "hearthmere", "level": 2, "reinvest": 0.5, "manager": false, "chest": 40},
		{"kind": "inn", "town": "kingshold", "level": 1, "reinvest": 0.0, "manager": true, "chest": 0},
		{"kind": "caravan_company", "town": "hearthmere", "level": 3, "reinvest": 0.25, "manager": false, "chest": 0}], "will": {"share": 0.1}}
	d.bloodline["debt"] = {"owed": 700, "due": int(d.world.year) + 5, "rate": 0.08}
	ok(_back(d).to_dict()["saga"] == d.saga and _back(d).bloodline == d.bloodline, "it loads as it was saved")
	var said: Array = []
	for i in 30:
		d.world.year += 1.0
		GameBloodline.on_years(d, 1.0, said)
		GameEstate.on_years(d, 1.0, said)
	d.heir.age = d.heir.family_min_age()
	d.found_family(0)
	d._die("old age")
	GameGrudges.note_passed_over(d, 0)
	GameKin.note_siblings(d, 0)
	d.choose_heir(0)
	var kept: Array = []
	for b in GameEstate.businesses(d):
		kept.append("%s %s %d %d" % [b["kind"], b["town"], b["level"], b["chest"]])
	return JSON.stringify([said, kept, d.heir.gold, GameDebts.owed(d), d.rivals, d.bloodline.get("kin", [])]).sha256_text().substr(0, 16)


func test_old_house() -> void:
	for s in OLD_LIVES:
		var got := _old_life(s)
		ok(got == OLD_LIVES[s], "one of each kind, an old debt and a will of gold play as before (seed %d: %s)" % [s, got])


# ---------------------------------------------------------------- several businesses

func test_places() -> void:
	var d := _house()
	d.world.visit("hearthmere")
	GameEstate.found(d, "smithy")
	var alone := GameEstate.business_income(d, GameEstate.business(d, "smithy"))
	d.world.visit("kingshold")
	ok(GameEstate.found(d, "smithy")["ok"], "a second smithy, in another town")
	var second := GameEstate.business(d, "smithy_2")
	ok(second["town"] == "kingshold" and GameEstate.business(d, "smithy")["town"] == "hearthmere", "each has its own place")
	ok(GameEstate.business_income(d, second) == alone and GameEstate.business_income(d, GameEstate.business(d, "smithy")) == alone, "in different towns each earns whole")
	GameEstate.upgrade(d, "smithy_2")
	ok(int(second["level"]) == 2 and int(GameEstate.business(d, "smithy")["level"]) == 1, "and each has its own level")
	ok(GameEstate.found(d, "smithy")["ok"] and GameEstate.found(d, "smithy")["ok"], "a second and a third in one town")
	ok(GameEstate.found_error(d, "smithy") == GameEstate.text("biz_full", {"town": "Kingshold"}), "but no fourth: %s" % GameEstate.found_error(d, "smithy"))
	var shares: Array = GameEstate.data()["businesses"]["crowd"]
	ok(is_equal_approx(GameEstate.place_mult(d, second), 1.0) and is_equal_approx(GameEstate.place_mult(d, GameEstate.business(d, "smithy_3")), float(shares[1])) \
		and is_equal_approx(GameEstate.place_mult(d, GameEstate.business(d, "smithy_4")), float(shares[2])), "the best earns whole, the next less, the third less again")
	var third := GameEstate.business(d, "smithy_4")
	third["level"] = 5
	ok(is_equal_approx(GameEstate.place_mult(d, third), 1.0) and GameEstate.place_mult(d, second) < 1.0, "whichever is best, not whichever came first")
	third["level"] = 1
	ok(GameEstate.business_name(d, second) == "Smithy 1 in Kingshold" and GameEstate.business_name(d, GameEstate.business(d, "smithy")) == "Smithy in Hearthmere", "and they are told apart: %s" % GameEstate.business_name(d, second))
	GameEstate.found(d, "inn")
	var inn := GameEstate.business(d, "inn")
	ok(not GameEstate.watched(d, inn) and is_equal_approx(GameEstate.place_mult(d, inn), float(GameEstate.data()["businesses"]["unwatched"])), "past four the heir cannot watch over one more")
	GameEstate.set_manager(d, "inn", true)
	ok(GameEstate.watched(d, inn) and is_equal_approx(GameEstate.place_mult(d, inn), 1.0), "a manager can")
	d.world.year += 1.0
	var said: Array = []
	GameEstate.on_years(d, 1.0, said)
	ok(said.filter(func(m): return str(m).contains("earn")).size() == 1, "many businesses tell their year in one line: %s" % str(said))
	# a house can fill every town, and no more
	var all := _house(72, 10000000)
	for t in GameTown.towns():
		all.world.visit(t)
		for kind in GameEstate.data()["businesses"]["kinds"]:
			for i in 5:
				GameEstate.found(all, kind)
	ok(GameEstate.businesses(all).size() == 4 * 3 * 3 and _back(all).saga == all.saga, "every town full, and kept whole by a save")
	# the first of its kind closes and another is founded: no two share a name
	all.saga["estate"]["businesses"].erase(GameEstate.business(all, "inn"))
	all.world.visit("hearthmere")
	GameEstate.found(all, "inn")
	var ids := {}
	for b in GameEstate.businesses(all):
		ids[GameEstate.uid(b)] = true
	ok(ids.size() == 36, "every business keeps a name of its own")


func test_selling() -> void:
	var d := _house()
	d.world.visit("ironford")
	var before := d.heir.gold
	GameEstate.found(d, "inn")
	GameEstate.upgrade(d, "inn")
	var paid := before - d.heir.gold
	var b := GameEstate.business(d, "inn")
	ok(GameEstate.put_in(b) == paid and GameEstate.sale_price(b) == paid / 2, "half of what was put in comes back (%d of %d)" % [GameEstate.sale_price(b), paid])
	b["chest"] = 30
	ok(GameEstate.sell_business(d, "inn")["ok"] and d.heir.gold == before - paid + paid / 2 + 30 and GameEstate.businesses(d).is_empty(), "sold, with what was in its chest")
	ok(not GameEstate.sell_business(d, "inn")["ok"], "and only once")
	var old := {"kind": "smithy", "town": "hearthmere", "level": 3, "reinvest": 0.0, "manager": false, "chest": 0}
	ok(GameEstate.put_in(old) == 400 + 250 + 500, "one from an old save is worth what it cost at first (%d)" % GameEstate.put_in(old))
	d.gen = 40
	ok(GameEstate.sale_price(old) == 575, "however far prices have risen since")


# ---------------------------------------------------------------- the bank

func test_credit() -> void:
	var poor := _house(71, 0)
	var rich := _house(71, 0)
	ok(GameDebts.credit(poor) == 300, "a house with nothing borrows on its name (%d)" % GameDebts.credit(poor))
	rich.saga["estate"] = {"vault": 1000, "businesses": [{"kind": "smithy", "town": "hearthmere", "level": 1, "reinvest": 0.0, "manager": false, "chest": 0}]}
	ok(GameDebts.credit(rich) == 900, "one that owns something, half of it more (%d)" % GameDebts.credit(rich))
	rich.bloodline["credit"] = {"kept": 2, "broken": 0}
	ok(GameDebts.credit(rich) == 1080, "loans paid in time lend it more (%d)" % GameDebts.credit(rich))
	rich.bloodline["credit"] = {"kept": 0, "broken": 1}
	ok(GameDebts.credit(rich) < 900, "the bank's visits less")
	rich.bloodline["credit"] = {"kept": 0, "broken": 4}
	ok(GameDebts.credit(rich) == 0 and GameDebts.borrow_error(rich) == GameBloodline.text("loan_no_credit"), "and at last nothing")
	ok(not GameDebts.borrow(poor, 310)["ok"] and not GameDebts.borrow(poor, 49)["ok"] and not GameDebts.borrow(poor, -5)["ok"] and poor.heir.gold == 0, "nothing past the limit, nor under the least")
	poor.world.visit("greenvale")
	ok(not GameDebts.borrow(poor, 100)["ok"], "nor away from home and any bank")
	poor.world.visit("kingshold")
	for n in GameDebts.offers(poor):
		ok(n >= GameDebts.least(poor) and n <= GameDebts.credit(poor), "the sums offered can be had (%d)" % n)
	ok(GameDebts.borrow(poor, 300)["ok"] and poor.heir.gold == 300, "in a town with a bank it can")
	ok(not GameDebts.borrow(poor, 50)["ok"], "one loan at a time")
	# paying back early, whole or in part, and the same year
	ok(GameDebts.early_fee(poor) == 24 and GameDebts.to_clear(poor) == 324, "the same year still costs a year's interest")
	poor.heir.gold = 400
	GameDebts.repay(poor, 100)
	ok(GameDebts.owed(poor) == 224 and poor.heir.gold == 300, "a part paid (%d left)" % GameDebts.owed(poor))
	_pass(poor, 1)
	ok(GameDebts.owed(poor) == 224, "that year's interest is not asked twice")
	_pass(poor, 1)
	ok(GameDebts.owed(poor) == 242, "the next year's is (%d)" % GameDebts.owed(poor))
	GameDebts.repay(poor)
	ok(GameDebts.owed(poor) == 0 and poor.heir.gold == 58 and GameDebts.record(poor)["kept"] == 1, "paid early, and remembered to the house's credit")
	poor.heir.gold = 1000
	GameDebts.borrow(poor, 100)
	GameDebts.repay(poor)
	ok(GameDebts.record(poor)["kept"] == 1, "a loan paid back the same day earns no trust")


func test_steps() -> void:
	var d := _house(71, 5000)
	d.world.visit("hearthmere")
	GameEstate.found(d, "smithy")
	GameEstate.found(d, "inn")
	GameDebts.borrow(d, 300)
	d.heir.gold = 100
	var due := int(GameDebts.debt(d)["due"])
	var msgs := _pass(d, due - int(d.world.year) - 1)
	ok(msgs.is_empty() and not GameDebts.behind(d), "nothing before the year it is due")
	msgs = _pass(d, 1)
	ok(msgs.size() == 1 and str(msgs[0]).contains("reminds") and not GameDebts.behind(d), "a reminder in it: %s" % str(msgs))
	msgs = _pass(d, 1)
	ok(msgs.size() == 1 and GameDebts.behind(d) and str(msgs[0]).contains("Smithy in Hearthmere") or str(msgs[0]).contains("Inn in Hearthmere"), "then a warning that names what will go: %s" % str(msgs))
	ok(GameEstate.businesses(d).size() == 2 and GameDebts.warning(d) != "", "and nothing is taken yet")
	var named := str(GameEstate.pledge(d, GameDebts.owed(d))["name"])
	msgs = _pass(d, 1)
	ok(msgs.is_empty() and GameEstate.businesses(d).size() == 2, "two years are given")
	var owed := GameDebts.owed(d)
	msgs = _pass(d, 1)
	ok(msgs.size() == 1 and str(msgs[0]).contains(named) and GameEstate.businesses(d).size() == 1 and GameDebts.owed(d) < owed, "then the one thing it named goes: %s" % str(msgs))
	ok(GameDebts.faction_points(d, "noble_houses") == 0.0, "the house's name is not yet harmed")
	var standing := GameFactions.standing(d, "noble_houses")
	msgs = _pass(d, 1)
	ok(GameDebts.faction_points(d, "noble_houses") < 0.0 and GameFactions.standing(d, "noble_houses") < standing and GameEstate.businesses(d).is_empty(), "a year on it is, and one thing more goes: %s" % str(msgs))
	# long years at once bring one step, not all of them
	var e := _house(73, 9000)
	e.world.visit("hearthmere")
	for k in ["smithy", "inn", "caravan_company"]:
		GameEstate.found(e, k)
	GameDebts.borrow(e, 1000)
	e.heir.gold = 40
	msgs = _pass(e, 50)
	ok(msgs.size() == 1 and GameEstate.businesses(e).size() == 3 and GameDebts.behind(e), "fifty years at once bring the warning, no more: %s" % str(msgs))
	ok(GameDebts.owed(e) == 2000, "and the debt has stopped at twice the loan (%d)" % GameDebts.owed(e))
	_pass(e, 50)
	ok(GameEstate.businesses(e).size() == 2, "fifty more take one thing")
	# paid while behind: it is over
	e.heir.gold = 5000
	ok(GameDebts.repay(e)["ok"] and not GameDebts.behind(e) and GameDebts.warning(e) == "" and _pass(e, 5).is_empty(), "paid, the bank goes away")
	ok(GameDebts.record(e)["kept"] == 0, "but nobody calls that paid in time")
	# what it takes: the vault first, then the least that covers, with the rest given back; then a quarter of the purse; never gear or heirlooms
	var v := _house(74, 1000)
	v.saga["estate"] = {"vault": 500, "businesses": [{"kind": "smithy", "town": "hearthmere", "level": 5, "reinvest": 0.0, "manager": false, "chest": 0}, {"kind": "inn", "town": "hearthmere", "level": 1, "reinvest": 0.0, "manager": false, "chest": 0}]}
	ok(GameEstate.pledge(v, 100)["what"] == "vault" and GameEstate.pledge(v, 100)["value"] == 100, "the vault first, and only what is owed")
	v.saga["estate"].erase("vault")
	ok(GameEstate.pledge(v, 100)["id"] == "inn" and GameEstate.pledge(v, 1000)["id"] == "smithy", "the least thing that covers the debt")
	ok(GameEstate.pledge(v, 100000)["id"] == "smithy", "or the most valuable, when none does")
	GameDebts.add_debt(v, 100)
	v.bloodline["debt"].merge({"step": 2, "next": int(v.world.year)}, true)
	GameDebts.after_years(v, [])
	ok(v.heir.gold == 1050 and not v.bloodline.has("debt"), "an inn worth 150 clears 100, and 50 comes back (%d)" % v.heir.gold)
	v.saga.erase("estate")
	v.heirlooms = [{"name": "Dragon Scale", "boss": "x", "gen": 1}]
	v.heir.equipment["weapon"] = "steel_sword"
	GameDebts.add_debt(v, 100000)
	v.bloodline["debt"].merge({"step": 4, "next": int(v.world.year)}, true)
	GameDebts.after_years(v, [])
	ok(v.heir.gold == 787 and v.heirlooms.size() == 1 and v.heir.equipment["weapon"] == "steel_sword", "with nothing else, a quarter of the purse (%d)" % v.heir.gold)
	v.heir.gold = 0
	v.bloodline["debt"]["next"] = int(v.world.year)
	msgs = []
	GameDebts.after_years(v, msgs)
	ok(v.heir.gold == 0 and msgs.size() == 2, "and from an empty house nothing: %s" % str(msgs))


func test_debt_down_the_line() -> void:
	var d := _house(71, 500)
	GameDebts.borrow(d, 300)
	d.bloodline["debt"].merge({"step": 4, "next": int(d.world.year) + 1}, true)
	d.bloodline["credit"] = {"kept": 1, "broken": 3}
	var owed := GameDebts.owed(d)
	d._die("old age")
	d.choose_heir(0)
	ok(GameDebts.owed(d) == owed and GameDebts.behind(d), "the debt passes to the next heir")
	ok(int(GameDebts.debt(d)["step"]) == GameDebts.WARNED and int(GameDebts.debt(d)["next"]) == int(d.world.year) + 2, "who is given the two years afresh")
	ok(GameDebts.record(d) == {"kept": 1, "broken": 2}, "and lives one of the harms down")
	# a marriage brings its debt to the same place, on the same terms
	var m := _house(75)
	GameDebts.add_debt(m, 200)
	ok(m.bloodline["debt"].has("terms") and GameDebts.early_fee(m) == 0 and GameDebts.to_clear(m) == 200, "a debt married into is the same debt, and costs no fee")
	GameDebts.add_debt(m, 100)
	ok(GameDebts.owed(m) == 300 and int(m.bloodline["debt"]["cap"]) == 600, "and there is only ever one")


# ---------------------------------------------------------------- no gold from nothing

func test_no_free_gold() -> void:
	for seed_value in [71, 90, 91]:
		for gen in [1, 30]:
			# borrow, keep it safe, pay it back
			var d := _house(seed_value, 2000)
			d.gen = gen
			d.world.visit("kingshold")
			var start := d.heir.gold
			GameDebts.borrow(d, GameDebts.credit(d))
			GameEstate.deposit(d, d.heir.gold)
			for i in 9:
				d.world.year += 1.0
				GameBloodline.on_years(d, 1.0, [])
				GameEstate.on_years(d, 1.0, [])
			GameEstate.withdraw(d, GameEstate.vault(d))
			var with_loan := d.heir.gold - GameDebts.to_clear(d)
			ok(GameDebts.repay(d)["ok"] and GameDebts.owed(d) == 0 and d.heir.gold == with_loan, "it can be paid")
			ok(with_loan < int(float(start) * pow(1.03, 9.0)), "a loan in the vault loses gold (%d against %d without)" % [with_loan, int(float(start) * pow(1.03, 9.0))])
			# borrow and pay back at once, again and again
			start = d.heir.gold
			for i in 5:
				GameDebts.borrow(d, GameDebts.credit(d))
				GameDebts.repay(d)
			ok(d.heir.gold < start, "borrowing and paying back at once only costs")
			# borrow and buy, then sell and pay back
			start = d.heir.gold
			GameDebts.borrow(d, GameDebts.credit(d))
			while GameEstate.found(d, "smithy")["ok"]:
				pass
			while GameEstate.upgrade(d, "smithy")["ok"]:
				pass
			for b in GameEstate.businesses(d).duplicate():
				GameEstate.sell_business(d, GameEstate.uid(b))
			ok(d.heir.gold - GameDebts.to_clear(d) < start, "borrowing, buying and selling loses gold")
			# sell and rebuild, with prices risen since
			d.gen = gen + 40
			start = d.heir.gold
			GameEstate.found(d, "inn")
			for i in 4:
				d.gen += 10
				GameEstate.sell_business(d, "inn")
				GameEstate.found(d, "inn")
			GameEstate.sell_business(d, "inn")
			ok(d.heir.gold < start, "so does founding, selling and founding again")
	# a business seized fetches no more than one sold
	var s := _house(71, 1000)
	GameEstate.found(s, "smithy")
	ok(int(GameEstate.pledge(s, 10)["value"]) == GameEstate.sale_price(GameEstate.business(s, "smithy")), "the bank pays no better than a buyer")
	# a will: the house is the poorer by just what it gave, and nothing is left that could be given twice
	var w := _family(2)
	w.heir.equipment["weapon"] = "steel_sword"
	GameEstate.found(w, "smithy")
	var to: int = w.heir.children[1].id
	GameEstate.give(w, "business", "smithy", to)
	GameEstate.give(w, "gear", "steel_sword", to)
	ok(GameEstate.gifts(w).size() == 2, "both are written")
	w._die("old age")
	var plain := GameDynasty.from_dict(JSON.parse_string(JSON.stringify(w.to_dict())))
	plain.saga["estate"].erase("will")
	w.choose_heir(0)
	plain.choose_heir(0)
	var value := 0   # as the new heir would sell them
	for t in GameEstate.leavable(plain):
		if t["id"] in ["smithy", "steel_sword"]:
			value += int(t["value"])
	ok(value > 0 and GameEstate.worth(plain) - GameEstate.worth(w) == value and w.heir.gold == plain.heir.gold, "what a will leaves is gone, and no gold comes for it (%d, %d)" % [value, GameEstate.worth(plain) - GameEstate.worth(w)])
	ok(GameEstate.businesses(w).is_empty() and w.heir.equipment["weapon"] == "" and not GameEstate.estate(w).has("will"), "the things and the will with them")


# ---------------------------------------------------------------- the will

func _stocked(n: int = 3, drama: bool = false, from: int = 1) -> GameDynasty:
	var d := _family(n, from, drama)
	GameEstate.found(d, "smithy")
	d.heirlooms = [{"name": "Dragon Scale", "boss": "x", "gen": 1}]
	d.heir.heirloom_bonus = d.heirloom_bonus()
	d.heir.equipment["weapon"] = "steel_sword"
	d.heir.inventory = ["steel_sword"]
	d.roster = GameRoster.load_list([{"id": 4, "species": "wolf", "name": "Ash", "stage": "adult", "age": 5.0, "mood": 80}])
	return d


func test_will_gifts() -> void:
	var d := _stocked()
	var kids: Array = d.heir.children
	ok(GameEstate.leavable(d).size() == 4 and d.roster.size() == 1, "a business, an heirloom, an animal and gear can be left: %s" % str(GameEstate.leavable(d)))
	ok(GameEstate.give(d, "business", "smithy", kids[1].id)["ok"] and GameEstate.give(d, "heirloom", "Dragon Scale", kids[1].id)["ok"] \
		and GameEstate.give(d, "animal", "4", kids[2].id)["ok"] and GameEstate.give(d, "gear", "steel_sword", kids[2].id)["ok"], "each to a child")
	ok(GameEstate.businesses(d).size() == 1 and d.heirlooms.size() == 1 and d.roster.size() == 1, "nothing moves while the heir lives")
	ok(not GameEstate.give(d, "gear", "plate_armor", kids[1].id)["ok"] and not GameEstate.give(d, "business", "smithy", 99999)["ok"], "not what the house has not, nor to a stranger")
	GameEstate.give(d, "business", "smithy", kids[2].id)
	ok(GameEstate.gifts(d).size() == 4 and GameEstate.gifts(d).all(func(g): return g["what"] != "business" or g["to"] == kids[2].id), "left to another, it is left once")
	ok(GameEstate.take_back(d, "animal", "4")["ok"] and GameEstate.gifts(d).size() == 3 and not GameEstate.take_back(d, "animal", "4")["ok"], "and can be taken back")
	GameEstate.make_will(d, 0.25)
	ok(GameEstate.gifts(d).size() == 3 and is_equal_approx(GameEstate.will_share(d), 0.25), "the gold's share is set beside it")
	d._die("old age")
	var note := GameEstate.will_note(d, 0)
	ok(note.contains("Smithy") and note.contains(kids[2].name) and note.contains("Dragon Scale"), "the choice says what leaves with it: %s" % note)
	ok(not GameEstate.will_note(d, 2).contains("Smithy"), "and that what is the new heir's own stays")
	var other := _back(d)
	d.choose_heir(0)
	ok(GameEstate.businesses(d).is_empty() and d.heirlooms.is_empty() and d.heir.heirloom_bonus == 0.0 and d.roster.size() == 1, "what was left by name has gone, the rest stays")
	ok(d.heir.inventory.is_empty() and d.heir.equipment["weapon"] == "steel_sword", "of two swords one goes, and the one worn stays")
	ok(d.heir.hp <= d.heir.max_hp() and d.journal.any(func(l): return str(l).contains("takes away")), "and the chronicle tells it")
	other.choose_heir(2)
	ok(GameEstate.businesses(other).size() == 1 and other.heirlooms.is_empty(), "chosen as heir, a child keeps their part in the house")
	# the bank comes before the children
	var owing := _stocked()
	GameEstate.give(owing, "business", "smithy", owing.heir.children[1].id)
	GameDebts.add_debt(owing, 200)
	ok(GameEstate.gifts_from(owing, owing.heir.children[0]).size() == 1, "a debt not yet due keeps nothing back")
	owing.bloodline["debt"]["step"] = GameDebts.WARNED
	owing._die("old age")
	ok(GameEstate.will_note(owing, 0) == "", "a house behind on its debt gives nothing away")
	owing.choose_heir(0)
	ok(GameEstate.businesses(owing).size() == 1 and owing.journal.any(func(l): return str(l) == GameEstate.text("will_owed")), "and says so")


func test_will_feelings() -> void:
	# the grudge of those passed over: the one with a fair part has less of it than with no will, the one with none more
	var d := _stocked()
	var kids: Array = d.heir.children
	d.heir.gold = 100
	var a: String = kids[1].full_name()
	var b: String = kids[2].full_name()
	GameEstate.give(d, "business", "smithy", kids[1].id)
	ok(GameEstate.will_part(d, kids[1], kids[0]) > 0.25 and GameEstate.will_part(d, kids[2], kids[0]) == 0.0, "a child's part is weighed against the whole")
	d._die("old age")
	GameGrudges.note_passed_over(d, 0)
	var was := {}
	for r in d.rivals:
		r["grudge"] = 0.2
		was[r["name"]] = r["grudge"]
	d.choose_heir(0)
	var now := {}
	for r in d.rivals:
		now[r["name"]] = r["grudge"]
	ok(was.has(a) and was.has(b) and float(now.get(a, 0.0)) < 0.2 and float(now[b]) > 0.2, "the one given something holds less against the house, the one given nothing more: %s" % str(now))
	# the bond: a good part can make a child stand by the new heir, none can turn them away, as the rules of the family have it
	var turned := 0
	var stood := 0
	for s in range(1, 200, 8):
		var f := _stocked(2, true, s)
		if f == null or not Drama.on(f):
			continue
		f.heir.gold = 100
		var x: GameHeir = f.heir.children[1]
		var h: GameHeir = f.heir.children[0]
		var plain := Drama.takes_it(f, x, h)
		GameEstate.give(f, "heirloom", "Dragon Scale", x.id)
		var points := GameEstate.will_bond(f, x, h)
		ok(points > 0 and points <= int(GameEstate.data()["wills"]["bond_max"]), "a good part warms them (%d)" % points)
		if plain == "" and Drama.takes_it(f, x, h) == "helper":
			stood += 1
		f.heir.children.append(GameHeir.from_dict(x.to_dict()))
		f.heir.children[2].id = f._take_id()
		ok(GameEstate.will_bond(f, f.heir.children[2], h) < 0, "and one who gets nothing cools")
		turned += 1
	ok(turned > 3 and stood > 0, "in some houses that makes a helper (%d of %d)" % [stood, turned])
	var none := _stocked(2, true)
	GameEstate.make_will(none, 0.0)
	ok(GameEstate.will_bond(none, none.heir.children[1], none.heir.children[0]) == 0, "a will of gold alone leaves the bonds as they were")


func test_will_bounds() -> void:
	# a child who has wed away or gone gives it up
	var d := _stocked(3, true)
	var kid: GameHeir = d.heir.children[1]
	GameEstate.give(d, "business", "smithy", kid.id)
	GameEstate.give(d, "gear", "steel_sword", d.heir.children[2].id)
	Drama._leave(d, kid, "wed", "a house")
	ok(GameEstate.gifts(d).size() == 1 and d.journal.any(func(l): return str(l).contains("stays with it")), "what was left to a child wed away stays with the house")
	ok(GameEstate.give_error(d, "business", "smithy", kid.id) != "" and kid not in GameEstate.will_children(d), "and nothing more can be left them")
	d._die("old age")
	d.choose_heir(0)
	ok(GameEstate.businesses(d).size() == 1, "nor does it go when the heir dies")
	# a thing sold or taken lapses
	var s := _stocked()
	GameEstate.give(s, "business", "smithy", s.heir.children[1].id)
	GameEstate.sell_business(s, "smithy")
	ok(GameEstate.gifts(s).is_empty(), "a thing sold is not left to anyone")
	# no child: nobody to leave to
	var n := _house()
	GameEstate.found(n, "inn")
	ok(GameEstate.will_children(n).is_empty() and not GameEstate.give(n, "business", "inn", 1)["ok"], "a childless heir has nobody to leave things to")


# ---------------------------------------------------------------- saves

func test_save() -> void:
	var d := _stocked()
	d.world.visit("kingshold")
	GameEstate.found(d, "smithy")
	GameEstate.found(d, "smithy")
	GameEstate.give(d, "business", "smithy_2", d.heir.children[1].id)
	GameEstate.give(d, "animal", "4", d.heir.children[0].id)
	d.bloodline["credit"] = {"kept": 2, "broken": 1}
	GameDebts.borrow(d, 100)
	var b := _back(d)
	ok(b.saga == d.saga and b.bloodline == d.bloodline, "all of it is kept whole:\n%s\n%s" % [JSON.stringify([b.saga, b.bloodline]), JSON.stringify([d.saga, d.bloodline])])
	ok(JSON.stringify(b.to_dict()) == JSON.stringify(_back(b).to_dict()), "and saves the same again")
	ok(GameEstate.gifts(b) == GameEstate.gifts(d), "the will reads the same")
	for i in 12:
		for x in [b, d]:
			x.world.year += 1.0
			GameBloodline.on_years(x, 1.0, [])
			GameEstate.on_years(x, 1.0, [])
	ok(b.heir.gold == d.heir.gold and b.saga == d.saga and b.bloodline == d.bloodline, "and plays on the same")


func test_damaged() -> void:
	var base := _stocked()
	GameEstate.give(base, "business", "smithy", base.heir.children[1].id)
	base.bloodline["credit"] = {"kept": 2, "broken": 1}
	GameDebts.borrow(base, 100)
	var paths: Array = [["saga", "estate", "businesses", 0, "no"], ["saga", "estate", "businesses", 0, "spent"], ["saga", "estate", "will"], ["saga", "estate", "will", "gifts"], ["saga", "estate", "will", "gifts", 0],
		["saga", "estate", "will", "gifts", 0, "what"], ["saga", "estate", "will", "gifts", 0, "id"], ["saga", "estate", "will", "gifts", 0, "to"], ["bloodline", "credit"], ["bloodline", "credit", "kept"], ["bloodline", "credit", "broken"]]
	for k in ["owed", "due", "rate", "terms", "cap", "step", "next", "from", "ahead"]:
		paths.append(["bloodline", "debt", k])
	for path in paths:
		for bad in [null, 1e300, -1, -7.5, "banana", [], {}, [1e300], {"x": null}, true]:
			var save: Dictionary = JSON.parse_string(JSON.stringify(base.to_dict()))
			var at: Variant = save
			for i in path.size() - 1:
				at = at[path[i]]
			at[path[-1]] = bad
			var d := GameDynasty.from_dict(save)
			GameDebts.credit(d)
			GameEstate.gifts(d)
			GameDebts.term_lines(d)
			for i in 14:
				d.world.year += 1.0
				GameBloodline.on_years(d, 1.0, [])
				GameEstate.on_years(d, 1.0, [])
			d._die("old age")
			GameKin.note_siblings(d, 0)
			d.choose_heir(0)
			ok(d.state == "life" and d.heir.gold >= 0, "%s as %s loads and plays on" % [str(path), str(bad)])


func test_untouched() -> void:
	var d := GameDynasty.new_game(5, "Bot", "warrior", "faetouched", "human")
	d.pending_event = {}
	var guard := 0
	while d.gen < 3 and guard < 3000:
		guard += 1
		GameBot.new().step(d)
	ok(d.saga.is_empty() and d.bloodline.is_empty(), "the autopilot meets none of it")


# ---------------------------------------------------------------- the screens

func _press(p: Control, node_name: String) -> void:
	var b: Button = p.find_child(node_name, true, false) as Button
	ok(b != null and not b.disabled, "%s can be pressed" % node_name)
	if b != null:
		b.pressed.emit()
	await process_frame


func _words(p: Control) -> String:
	return "\n".join(p.find_children("*", "Label", true, false).map(func(l): return (l as Label).text))


func test_panels() -> void:
	var host := Control.new()
	root.add_child(host)
	var d := _stocked()
	d.heir.gold = 20000
	d.world.visit("kingshold")
	var p: Control = EstatePanel.new()
	p.dynasty = d
	host.add_child(p)
	await process_frame
	await _press(p, "Found_smithy")
	await _press(p, "Found_smithy")
	ok(GameEstate.businesses(d).size() == 3 and _words(p).contains("60%"), "businesses are founded side by side, and the panel says what a crowd costs")
	ok(p.find_child("Upgrade_smithy_3", true, false) == null, "each keeps its buttons behind Manage")
	await _press(p, "Manage_smithy_3")
	await _press(p, "Upgrade_smithy_3")
	ok(int(GameEstate.business(d, "smithy_3")["level"]) == 2, "one is raised")
	await _press(p, "Sell_smithy_3")
	ok(GameEstate.businesses(d).size() == 3 and _words(p).contains("gone for good"), "selling asks first")
	await _press(p, "SellYes")
	ok(GameEstate.businesses(d).size() == 2, "then it is sold")
	# the will, a step at a time
	await _press(p, "WillAdd")
	(p.find_child("Leave_business", true, false).get_child(0) as Button).pressed.emit()
	await process_frame
	(p.find_child("LeaveTo", true, false).get_child(1) as Button).pressed.emit()
	await process_frame
	ok(GameEstate.gifts(d).is_empty() and _words(p).contains("leaves the family for good"), "it says plainly what it means before it is written")
	await _press(p, "WillYes")
	ok(GameEstate.gifts(d).size() == 1 and GameEstate.gifts(d)[0]["to"] == d.heir.children[1].id, "then it is")
	# the bank
	ok(_words(p).contains(GameBloodline.text("terms_heading")), "what falling behind brings is told before borrowing")
	(p.find_child("Loans", true, false).get_child(0) as Button).pressed.emit()
	await process_frame
	ok(GameDebts.owed(d) > 0 and p.find_child("BankWarning", true, false) == null, "a loan is taken")
	d.bloodline["debt"].merge({"step": 2}, true)
	p._build()
	ok(p.find_child("BankWarning", true, false) != null and p.find_child("WillBehind", true, false) != null, "falling behind is warned of, on a label of its own")
	p.queue_free()
	var q: Control = BloodlinePanel.new()
	q.dynasty = d
	host.add_child(q)
	await process_frame
	ok(q.find_child("BankWarning", true, false) != null, "the Bloodline panel shows the same debt")
	await _press(q, "Repay")
	ok(GameDebts.owed(d) == 0, "and pays it")
	host.queue_free()
	await process_frame


class FakeApp:
	extends Node
	var dynasty: GameDynasty


func test_succession_card() -> void:
	var d := _stocked()
	GameEstate.give(d, "business", "smithy", d.heir.children[1].id)
	d._die("old age")
	var app := FakeApp.new()
	app.dynasty = d
	var s: Control = SuccessionScreen.new()
	s.app = app
	root.add_child(s)
	await process_frame
	var notes := s.find_children("WillNote*", "Label", true, false)
	ok(notes.size() == d.candidates.size() - 1 and (notes[0] as Label).text.contains("Smithy"), "each choice that lets the smithy go says so (%d)" % notes.size())
	s.queue_free()
	app.free()
	await process_frame
