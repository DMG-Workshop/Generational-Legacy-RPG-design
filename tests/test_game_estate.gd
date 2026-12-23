## Batch B (roadmap items 108-115): family businesses, caravans, servants and staff, gardens, the vault, wills, market prices and house
## decoration. Each begins from the Estate panel, rolls on keyed dice, saves only when set and loads clean; a house with none of it plays
## exactly as before, and the autopilot meets none of it.
## Run: godot --headless --path . -s res://tests/test_game_estate.gd
extends SceneTree

const EstatePanel := preload("res://ui/play/estate_panel.gd")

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
	GameDynasty.save_path = "user://test_estate.json"
	ok(GameEstate.validate().is_empty(), "the data validates: %s" % str(GameEstate.validate()))
	test_businesses()
	test_caravans()
	test_staff()
	test_gardens()
	test_vault()
	test_wills()
	test_market()
	test_decor()
	test_save()
	test_untouched()
	await test_panel()
	print("estate tests: %d checks, %d failures" % [checks, fails])
	quit(1 if fails > 0 else 0)


func _house(seed_value: int = 71) -> GameDynasty:
	var d := GameDynasty.new_game(seed_value, "Tess", "warrior", "faetouched", "human")
	d.pending_event = {}
	d.heir.gold = 5000
	return d


## One whole year of the estate (only the estate's hook, so nothing else of a year moves the numbers).
func _year(d: GameDynasty) -> Array:
	var msgs: Array = []
	d.world.year += 1.0
	GameEstate.on_years(d, 1.0, msgs)
	return msgs


func test_businesses() -> void:
	var d := _house()
	d.world.visit("greenvale")
	ok(GameEstate.found_error(d, "smithy") != "", "no business founded away from a town")
	d.world.visit("hearthmere")
	var gold := d.heir.gold
	ok(GameEstate.found(d, "smithy")["ok"] and d.heir.gold < gold, "a smithy is founded for gold")
	ok(GameEstate.found(d, "smithy")["ok"] and GameEstate.uid(GameEstate.businesses(d)[1]) == "smithy_2", "a second beside it is a business of its own (test_game_estate_deeper has the rest)")
	GameEstate.businesses(d).pop_back()
	d.heir.gold += GameEstate._gold(d, GameEstate.data()["businesses"]["kinds"]["smithy"]["found"])
	gold = d.heir.gold
	_year(d)
	ok(d.heir.gold > gold, "and earns in a year (%d > %d)" % [d.heir.gold, gold])
	var b := GameEstate.business(d, "smithy")
	var plain := GameEstate.business_income(d, b)
	GameEstate.set_manager(d, "smithy", true)
	ok(GameEstate.business_income(d, b) != plain, "a manager changes what it earns")
	GameEstate.set_manager(d, "smithy", false)
	GameEstate.set_reinvest(d, "smithy", 0.5)
	for i in 30:
		_year(d)
	ok(int(GameEstate.business(d, "smithy").get("level", 0)) >= 2 or GameEstate.business(d, "smithy").is_empty(), "what it keeps grows it (or a bad year closed it)")
	var e := _house(72)
	e.world.visit("hearthmere")
	GameEstate.found(e, "inn")
	ok(GameEstate.upgrade(e, "inn")["ok"] and int(GameEstate.business(e, "inn")["level"]) == 2, "an inn is upgraded")
	GameEstate.data()["businesses"]["kinds"]["inn"]["fail"] = 1.0
	_year(e)
	ok(int(GameEstate.business(e, "inn")["level"]) == 1, "a bad year costs a level")
	_year(e)
	ok(GameEstate.business(e, "inn").is_empty(), "and at the last, the business fails")
	GameEstate._cache = {}
	var f := _house(73)
	f.world.visit("hearthmere")
	GameEstate.found(f, "smithy")
	f._die("old age")
	f.choose_heir(0)
	ok(not GameEstate.business(f, "smithy").is_empty(), "a business passes down the line")


func test_caravans() -> void:
	var d := _house(74)
	d.world.visit("hearthmere")
	ok(GameEstate.caravan_error(d, "hearthmere", false) != "", "no caravan to the town it is in")
	var gold := d.heir.gold
	var sent := GameEstate.caravan_gold(d)
	ok(GameEstate.send_caravan(d, "kingshold", false)["ok"] and d.heir.gold == gold - sent, "a caravan is sent for its goods")
	ok(GameEstate.caravan_risk(d, "kingshold", true) < GameEstate.caravan_risk(d, "kingshold", false), "a guard lowers the risk")
	var after := d.heir.gold
	_year(d)
	_year(d)
	ok(GameEstate.estate(d).get("caravans", []).is_empty() and d.heir.gold > after, "within two years it comes home with gold")
	var e := _house(75)
	e.world.visit("hearthmere")
	GameEstate.data()["caravans"]["bandits"] = 5.0
	GameEstate.data()["caravans"]["profit"] = [1.0, 1.0]
	GameEstate.data()["caravans"]["loss"] = [0.5, 0.5]
	var sent2 := GameEstate.caravan_gold(e)
	GameEstate.send_caravan(e, "ironford", false)
	var g2 := e.heir.gold
	_year(e)
	_year(e)
	ok(e.heir.gold - g2 == int(round(sent2 * 0.5)), "bandits take a share (%d of %d)" % [e.heir.gold - g2, sent2])
	GameEstate._cache = {}


func test_staff() -> void:
	var d := _house(76)
	ok(GameEstate.candidate(d, "cook") == GameEstate.candidate(d, "cook"), "the next hire is the same for the same seed")
	ok(GameEstate.hire(d, "cook")["ok"] and not GameEstate.servant(d, "cook").is_empty(), "a cook is hired")
	d.heir.life["strain"] = 40.0
	_year(d)
	ok(float(d.heir.life.get("strain", 0.0)) < 40.0, "the cook eases strain")
	var loyal := int(GameEstate.servant(d, "cook")["loyalty"])
	ok(loyal > int(GameEstate.data()["staff"]["loyalty_start"]), "a paid servant grows loyal")
	d.world.visit("hearthmere")
	GameEstate.found(d, "smithy")
	var b := GameEstate.business(d, "smithy")
	var plain := GameEstate.business_income(d, b)
	GameEstate.hire(d, "steward")
	ok(GameEstate.business_income(d, b) > plain, "a steward raises a business's income")
	ok(is_equal_approx(GameSaga.mult(d, "loss_mult"), 1.0), "no guard captain, raids and sieges take as before")
	var risk := GameEstate.caravan_risk(d, "kingshold", false)
	GameEstate.hire(d, "guard_captain")
	ok(GameSaga.mult(d, "loss_mult") < 1.0 and GameEstate.caravan_risk(d, "kingshold", false) < risk, "a guard captain cuts losses and road risk")
	d.saga["siege"] = {"year": int(d.world.year), "foes": 3}
	var cost := GameMartial.pay_cost(d)
	ok(cost < int(float(d.heir.gold) * float(GameMartial.data()["sieges"]["pay_share"])), "and what a siege costs")
	d.saga.erase("siege")
	d._die("old age")
	d.choose_heir(0)
	ok(int(GameEstate.servant(d, "cook").get("heirs", 0)) == 2, "a servant serves the next heir too")
	d.heir.gold = 0
	d.saga["estate"].erase("businesses")   # nothing earns for the house
	for i in 6:
		_year(d)
	ok(GameEstate.servant(d, "cook").is_empty(), "an unpaid servant leaves")


func test_gardens() -> void:
	var d := _house(77)
	d.world.visit("kingshold")
	ok(GameEstate.plant_error(d, "orchard") != "", "a garden is planted only at home")
	d.world.visit("hearthmere")
	ok(GameEstate.plant(d, "orchard")["ok"], "an orchard is planted")
	_year(d)
	ok(is_equal_approx(float(GameEstate.estate(d)["gardens"][0]["grown"]), 1.0), "tended, it grows a year a year")
	d.heir.gold = 0
	_year(d)
	ok(is_equal_approx(float(GameEstate.estate(d)["gardens"][0]["grown"]), 1.0 + float(GameEstate.data()["gardens"]["neglect_growth"])), "neglected, slowly")
	d.heir.gold = 5000
	GameEstate.estate(d)["gardens"][0]["grown"] = float(GameEstate.data()["gardens"]["kinds"]["orchard"]["mature"])
	var gold := d.heir.gold
	_year(d)
	ok(d.heir.gold > gold, "grown, it yields gold every year")


func test_vault() -> void:
	var d := _house(78)
	d.world.visit("greenvale")
	ok(GameEstate.vault_error(d) != "", "no vault away from home or a bank")
	d.world.visit("kingshold")
	ok(GameEstate.deposit(d, 1000)["ok"] and GameEstate.vault(d) == 1000 and d.heir.gold == 4000, "gold goes into the vault at a bank")
	_year(d)
	ok(GameEstate.vault(d) == 1030, "and earns interest (%d)" % GameEstate.vault(d))
	ok(not GameEstate.withdraw(d, 5000)["ok"], "no more out than is in")
	ok(GameEstate.withdraw(d, 30)["ok"] and GameEstate.vault(d) == 1000, "taken out any time")
	var carried := d.heir.gold
	d._die("old age")
	d.choose_heir(0)
	ok(GameEstate.vault(d) == 1000 - int(ceil(1000.0 * float(GameEstate.data()["vault"]["tax"]))), "the vault passes whole less its tax")
	ok(d.heir.gold <= int(float(carried) * float(GameData.bal("gold_inherit_fraction"))) + 1000, "gold carried passes as before")


func _succession(seed_value: int) -> GameDynasty:
	var d := GameDynasty.new_game(seed_value, "Tess", "warrior", "faetouched", "human")
	d.pending_event = {}
	d.heir.age = maxf(d.heir.age, d.heir.family_min_age())
	d.heir.gold = 1000
	d.found_family(0)
	var guard := 0
	while d.heir.children.size() < 2 and guard < 50:
		guard += 1
		seed_value += 1000
		d = GameDynasty.new_game(seed_value, "Tess", "warrior", "faetouched", "human")
		d.pending_event = {}
		d.heir.age = maxf(d.heir.age, d.heir.family_min_age())
		d.heir.gold = 1000
		d.found_family(0)
	return d


func _will(seed_value: int, share: float) -> Array:
	var d := _succession(seed_value)
	d.heir.gold = 4000
	if share >= 0.0:
		GameEstate.make_will(d, share)
	else:
		d.saga["estate"] = {"vault": 10}
	d._die("old age")
	GameGrudges.note_passed_over(d, 0)
	var before: float = float(d.rivals[0]["grudge"]) if not d.rivals.is_empty() else 0.0
	var inherited := int(float(4000) * float(GameData.bal("gold_inherit_fraction")))
	d.choose_heir(0)
	var after: float = float(d.rivals[0]["grudge"]) if not d.rivals.is_empty() else 0.0
	return [before, after, d, inherited]


func test_wills() -> void:
	var none := _will(81, -1.0)
	ok(is_equal_approx(none[0], none[1]), "no will: the grudge is as it was")
	var harsh := _will(81, 0.0)
	ok(harsh[1] > harsh[0] or is_equal_approx(harsh[0], GameHall.setting("grudge_max")), "nothing for the others: their grudge rises (%f -> %f)" % [harsh[0], harsh[1]])
	var fair := _will(81, 0.4)
	ok(fair[1] < fair[0] or is_equal_approx(fair[0], 0.0), "a generous share eases it (%f -> %f)" % [fair[0], fair[1]])
	ok(not GameEstate.estate(fair[2]).has("will"), "a will is read once")
	var d := _house(82)
	ok(not GameEstate.make_will(d, 0.33)["ok"], "only the shares the data lists")


func test_market() -> void:
	var d := _house(83)
	d.world.visit("hearthmere")
	var plain := GameItems.price_mult(d)
	ok(is_equal_approx(GameSaga.mult(d, "price_mult"), 1.0), "no ledger: prices are exactly as before")
	GameEstate.hire(d, "cook")   # an estate, but no ledger
	ok(is_equal_approx(GameSaga.mult(d, "price_mult"), 1.0) and is_equal_approx(GameItems.price_mult(d), plain), "an estate without the ledger moves no price")
	ok(GameEstate.open_market(d)["ok"] and GameEstate.market_open(d), "the ledger is opened")
	ok(GameEstate.buy_goods(d)["ok"] and GameEstate.market_index(d, "hearthmere") > 1.0, "buying raises the town's prices")
	ok(GameSaga.mult(d, "price_mult") > 1.0, "and the shops feel it")
	GameEstate.sell_goods(d)
	GameEstate.sell_goods(d)
	ok(not GameEstate.sell_goods(d)["ok"], "no goods, nothing to sell")
	var e := _house(83)
	GameEstate.open_market(e)
	_year(d)
	_year(e)
	ok(GameEstate.market_index(d, "kingshold") == GameEstate.market_index(e, "kingshold") and GameEstate.market_index(d, "kingshold") != 1.0, "prices drift on keyed dice")


func test_decor() -> void:
	var d := _house(84)
	ok(GameEstate.prestige(d) == 0.0, "no decor, no prestige")
	var plain: Array = []
	for i in 12:
		plain.append(GameMatches.house_of(d, i))
	GameEstate.hire(d, "cook")
	var same := true
	for i in 12:
		same = same and GameMatches.house_of(d, i) == plain[i]
	ok(same, "an estate with no decor leaves the mate list as it was")
	for id in GameEstate.data()["decor"]["items"]:
		GameEstate.buy_decor(d, str(id))
	ok(GameEstate.prestige(d) > 0.0 and GameEstate.comfort(d) > 0.0, "decor brings prestige and comfort")
	ok(not GameEstate.buy_decor(d, "fountain")["ok"], "each piece once")
	var houses := 0
	var before := 0
	for i in 40:
		houses += 0 if GameMatches.house_of(d, i).is_empty() else 1
	var e := _house(84)
	for i in 40:
		before += 0 if GameMatches.house_of(e, i).is_empty() else 1
	ok(houses > before, "prestige brings more mates from a great house (%d > %d)" % [houses, before])
	d.heir.life["strain"] = 30.0
	d.saga["estate"].erase("staff")
	_year(d)
	ok(float(d.heir.life.get("strain", 0.0)) < 30.0, "comfort eases strain")


func test_save() -> void:
	var d := _house(85)
	ok(not d.to_dict().has("saga"), "a house with none saves no saga")
	d.world.visit("hearthmere")
	GameEstate.found(d, "smithy")
	GameEstate.send_caravan(d, "kingshold", true)
	GameEstate.hire(d, "steward")
	GameEstate.plant(d, "vineyard")
	GameEstate.deposit(d, 500)
	GameEstate.make_will(d, 0.25)
	GameEstate.open_market(d)
	GameEstate.buy_goods(d)
	GameEstate.buy_decor(d, "tapestries")
	var back := GameDynasty.from_dict(JSON.parse_string(JSON.stringify(d.to_dict())))
	ok(JSON.stringify(back.saga) == JSON.stringify(d.saga), "the estate is kept whole:\n%s\n%s" % [JSON.stringify(back.saga), JSON.stringify(d.saga)])
	var bad := d.to_dict()
	bad["saga"] = {"estate": {"businesses": [{"kind": "mill", "town": "x", "level": "a"}], "caravans": [3], "staff": {"cook": {"name": 1}}, "gardens": "x",
		"vault": "lots", "will": {"share": 0.33}, "market": {"open": "yes"}, "decor": ["throne", 4]}}
	ok(GameDynasty.from_dict(bad).saga.is_empty(), "damaged entries are dropped")
	bad["saga"] = {"estate": "x"}
	ok(GameDynasty.from_dict(bad).saga.is_empty(), "a damaged estate is dropped")
	var old := d.to_dict()
	old.erase("saga")
	var o := GameDynasty.from_dict(old)
	ok(o.saga.is_empty() and GameEstate.estate(o).is_empty(), "an old save without the estate loads clean")


func test_untouched() -> void:
	var d := GameDynasty.new_game(3, "Bot", "warrior", "faetouched", "human")
	d.pending_event = {}
	var bot := GameBot.new()
	var guard := 0
	while d.gen < 3 and guard < 3000:
		guard += 1
		bot.step(d)
	ok(d.saga.is_empty(), "the autopilot meets none of it")


func test_panel() -> void:
	var host := Control.new()
	root.add_child(host)
	var d := _house(86)
	d.world.visit("hearthmere")
	var changed := [0]
	var p: Control = EstatePanel.new()
	p.dynasty = d
	p.on_change = func(): changed[0] += 1
	host.add_child(p)
	await process_frame
	ok(p.find_child("EstateScroll", true, false) is ScrollContainer and p.find_child("Vault", true, false) != null, "the Estate draws")
	(p.find_child("Found_smithy", true, false) as Button).pressed.emit()
	await process_frame
	ok(not GameEstate.business(d, "smithy").is_empty() and changed[0] == 1, "a smithy is founded from it")
	(p.find_child("MarketOpen", true, false) as Button).pressed.emit()
	await process_frame
	ok(GameEstate.market_open(d), "and the ledger opened")
	ok((p.find_child("Plant_oak_grove", true, false) as Button) != null, "the gardens are offered")
	d.world.visit("greenvale")
	p._build()
	await process_frame
	ok((p.find_child("Found_inn", true, false) as Button).text.begins_with("Found an Inn here"), "an inn is founded with its right article: %s" % (p.find_child("Found_inn", true, false) as Button).text)
	ok((p.find_child("Found_inn", true, false) as Button).disabled, "a button that cannot be used is shut, with its reason")
	host.queue_free()
	await process_frame
