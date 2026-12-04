## Batch A (roadmap items 80 and 100-107): the ageing curve, formations, cunning legends, scouting, duels, sieges, bounties, the arena
## and weapon mastery. Each is switched on or begun from a screen, rolls on keyed dice, saves only when set and loads clean; a house
## with none of it fights exactly as before, and the autopilot meets none of it.
## Run: godot --headless --path . -s res://tests/test_game_martial.gd
extends SceneTree

const WarPanel := preload("res://ui/play/war_panel.gd")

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
	GameDynasty.save_path = "user://test_martial.json"
	ok(GameMartial.validate().is_empty(), "the data validates: %s" % str(GameMartial.validate()))
	test_ageing()
	test_formation()
	test_cunning_and_scouting()
	test_duels()
	test_siege()
	test_bounties()
	test_arena()
	test_mastery()
	test_save()
	test_untouched()
	await test_panel()
	print("martial tests: %d checks, %d failures" % [checks, fails])
	quit(1 if fails > 0 else 0)


func _house(seed_value: int = 51) -> GameDynasty:
	var d := GameDynasty.new_game(seed_value, "Tess", "warrior", "faetouched", "human")
	d.pending_event = {}
	d.heir.gold = 3000
	return d


func _win(d: GameDynasty) -> Array:
	d.battle.result = "victory"
	d.finish_battle()
	return GameMartial.after_battle(d, "victory")


func test_ageing() -> void:
	var d := _house()
	d.heir.age = d.heir.lifespan * 0.45
	var plain := d.heir.stat("str")
	GameMartial.set_ageing(d, true)
	ok(d.heir.ageing and d.heir.stat("str") > plain, "in their prime an heir is stronger (%f > %f)" % [d.heir.stat("str"), plain])
	d.heir.age = d.heir.lifespan * 0.9
	ok(GameMartial.stat_mult(d.heir, "str") < 1.0 and GameMartial.stat_mult(d.heir, "mag") > 1.0, "old: weaker, but wiser")
	ok(str(GameMartial.stage(d.heir)["id"]) == "old", "and named so")
	GameMartial.set_ageing(d, false)
	ok(not d.heir.ageing and is_equal_approx(GameMartial.stat_mult(d.heir, "str"), 1.0), "switched off, every age is the same")


func test_formation() -> void:
	var d := _house(52)
	d.party.members.append({"id": "bren_cask", "name": "Bren", "hp": 100, "mp": 10, "level": 5, "gen": 1, "due": 0.0, "battles": 0, "hired_gen": 1, "diseases": []})
	d.party.history["bren_cask"] = {"name": "Bren", "status": "serving", "gen": 1, "first_gen": 1, "battles": 0, "fallen": [], "line": 0, "past": [], "born": d.world.year - 30.0, "rolled": d.world.year}
	var plain := d.start_hunt("hunt")
	var taken := plain._taken_mult("heir")
	ok(plain.formation.is_empty(), "no formation, no change")
	ok(not plain.to_dict().has("formation"), "and the fight saves as before")
	d.battle = null
	GameMartial.set_formation(d, "shield_wall")
	var b := d.start_hunt("hunt")
	ok(not b.formation.is_empty() and b._taken_mult("heir") < taken, "a shield wall takes less")
	ok(GameBattle.restore(b.to_dict(), d.heir, d.rng, b.allies).formation == b.formation, "the formation is saved with the fight")
	d.battle = null


func test_cunning_and_scouting() -> void:
	var d := _house(53)
	var boss := {}
	for c in GameData.creatures:
		if c.get("boss", false):
			boss = c
			break
	d.world.visit(str(boss.get("lair", d.world.location)))
	d.gen = int(boss.get("min_gen", 1))
	if not d.available_boss().is_empty():
		var plain := d.start_legend()
		ok(not plain.variety, "a legend fights plainly by default")
		d.battle = null
		GameMartial.set_cunning(d, true)
		var sly := d.start_legend()
		ok(sly != null and sly.variety, "with cunning, a legend fights with its phases")
		d.battle = null
	var e := _house(54)
	GameMartial.set_scouting(e, true)
	GameMartial.data()["scouting"]["base"] = 5.0
	var b := e.start_hunt("hunt")
	ok(b.has_status(GameBattle.enemy_ref(0), "vulnerable"), "a good scout springs an ambush")
	e.battle = null
	GameMartial.data()["scouting"]["base"] = -5.0
	GameMartial.data()["scouting"]["class_bonus"] = {}
	GameMartial.data()["scouting"]["per_agi"] = 0.0
	var c2 := e.start_hunt("hunt")
	ok(c2.has_status("heir", "slow"), "a poor one walks into one")
	GameMartial._cache = {}


func test_duels() -> void:
	var d := _house(55)
	d.world.visit("greenvale")
	ok(GameMartial.duel_error(d, "first_blood") != "", "no duel away from a town")
	d.world.visit("hearthmere")
	var gold := d.heir.gold
	var r := GameMartial.duel(d, "first_blood")
	ok(r["ok"] and d.heir.gold != gold and d.state == "life", "a duel to first blood is won or lost for the stake, never fatal")
	var e := _house(56)
	e.world.visit("hearthmere")
	var lost := false
	for i in 30:
		if e.state != "life":
			break
		var res := GameMartial.duel(e, "death")
		if res["ok"] and not res["won"]:
			lost = true
			break
		e.world.year += 1.0
	ok(not lost or e.state != "life", "a duel to the death lost is the end")


func test_siege() -> void:
	var d := _house(57)
	d.saga["formation"] = "pincer"   # the saga has begun
	d.house = {"hall": 2, "yard": 1}
	GameMartial.data()["sieges"]["yearly"] = 1.0
	GameMartial.on_years(d, 1.0, [])
	ok(GameMartial.siege(d).is_empty() and GameMartial.siege_why_not(d, int(d.world.year)).contains("generation 3"), "a new house is not besieged in its first two generations")
	d.gen = 3
	GameMartial.on_years(d, 1.0, [])
	ok(not GameMartial.siege(d).is_empty(), "a built-up house is besieged once its grace is over")
	ok(GameMartial.defend(d)["ok"] and d.battle != null, "the walls are manned")
	var gold := d.heir.gold
	_win(d)
	ok(GameMartial.siege(d).is_empty() and d.heir.gold > gold, "the siege is broken, with spoil")
	d.saga["siege"] = {"year": int(d.world.year) - 2, "foes": 3}
	var before := d.heir.gold
	GameMartial.on_years(d, 1.0, [])
	ok(GameMartial.siege(d).is_empty() and d.heir.gold < before, "a siege left a year breaches")
	d.saga["siege"] = {"year": int(d.world.year), "foes": 3}
	ok(GameMartial.pay_off(d)["ok"] and GameMartial.siege(d).is_empty(), "or is paid to go")
	GameMartial._cache = {}
	test_siege_rarity()


## Sieges are rare: one an heir at most, years of quiet after each, and none in a new house's first generations.
func test_siege_rarity() -> void:
	var d := _house(63)
	d.saga["formation"] = "pincer"
	d.house = {"hall": 2, "yard": 1}
	d.gen = 3
	GameMartial.data()["sieges"]["yearly"] = 1.0
	GameMartial.on_years(d, 1.0, [])
	ok(not GameMartial.siege(d).is_empty() and int(GameMartial.last_siege(d)["count"]) == 1, "an army comes")
	GameMartial.pay_off(d)
	d.world.year += 40.0
	GameMartial.on_years(d, 30.0, [])
	ok(GameMartial.siege(d).is_empty() and GameMartial.siege_why_not(d, int(d.world.year)).contains(d.heir.name), "the same heir is never besieged twice, however long they live")
	var back := GameDynasty.from_dict(JSON.parse_string(JSON.stringify(d.to_dict())))
	ok(GameMartial.last_siege(back) == GameMartial.last_siege(d), "the last siege is remembered in the save")
	d._die("old age")
	d.choose_heir(0)
	ok(GameMartial.siege_why_not(d, int(d.world.year)) == "", "the next heir can be besieged once the quiet is over")
	var e := _house(64)
	e.saga["formation"] = "pincer"
	e.house = {"hall": 2, "yard": 1}
	e.gen = 4
	e.saga["siege_last"] = {"year": int(e.world.year) - 3, "gen": 3, "count": 1}
	GameMartial.on_years(e, 1.0, [])
	ok(GameMartial.siege(e).is_empty() and GameMartial.siege_why_not(e, int(e.world.year)).contains("years"), "and after a siege the land is quiet for years, whoever is heir")
	e.saga["siege_last"] = {"year": int(e.world.year) - 40, "gen": 3, "count": 1}
	GameMartial.on_years(e, 1.0, [])
	ok(not GameMartial.siege(e).is_empty(), "then an army may come again")
	GameMartial._cache = {}
	var house := _house(65)
	house.saga["formation"] = "pincer"
	house.house = {"hall": 2, "yard": 1}
	house.gen = 3
	var sieges := 0
	for y in 200:   # two hundred years at the shipped odds
		var before := GameMartial.last_siege(house).duplicate()
		GameMartial.on_years(house, 1.0, [])
		if GameMartial.last_siege(house) != before:
			sieges += 1
			house.saga.erase("siege")
		house.world.year += 1.0
		if y % 50 == 49:
			house.gen += 1   # a new heir every fifty years
	ok(sieges >= 1 and sieges <= 4, "at the shipped odds, a few sieges in two hundred years, never one every year (%d)" % sieges)


func test_bounties() -> void:
	var d := _house(58)
	var list := GameMartial.bounties(d)
	var year := d.world.year
	ok(list.size() == 3 and list == GameMartial.bounties(d), "three bounties a year, the same for the same year")
	ok(GameMartial.take_bounty(d, 0)["ok"] and d.battle != null, "a bounty is hunted")
	var gold := d.heir.gold
	_win(d)
	d.world.year = year   # the fight may have taken the year over; look at the year it was taken in
	ok(d.heir.gold >= gold + int(list[0]["gold"]) and bool(GameMartial.bounties(d)[0]["done"]), "and paid, once this year")
	ok(not GameMartial.take_bounty(d, 0)["ok"], "not twice")


func test_arena() -> void:
	var d := _house(59)
	ok(GameMartial.arena_error(d) != "", "no arena in a town without a barracks")
	d.world.visit("kingshold")
	for t in 5:
		ok(GameMartial.fight_arena(d)["ok"], "arena tier %d" % (t + 1))
		_win(d)
		d.state = "life"
	ok(GameMartial.arena_tier(d) == 5 and d.saga["arena"].has("champion"), "five tiers make a champion")
	ok(d.echoes.any(func(e): return str(e["key"]) == "arena"), "and the house remembers it")


func test_mastery() -> void:
	var d := _house(60)
	var kind := GameFeats.weapon_kind(GameFeats.held_weapon(d.heir))
	ok(is_equal_approx(GameMartial.mastery_mult(d.heir), 1.0), "no mastery: exactly as before")
	var atk := d.heir.attack_power()
	for i in 3:
		d.start_hunt("hunt")
		_win(d)
	if kind != "":
		ok(int(GameMartial.mastery(d)[kind]) == 3 and d.heir.attack_power() > atk, "three wins teach the %s (+3%%)" % kind)
		d._die("old age")
		d.choose_heir(0)
		ok(int(GameMartial.mastery(d).get(kind, 0)) == 1, "the next heir keeps half")


func test_save() -> void:
	var d := _house(61)
	ok(not d.to_dict().has("saga"), "a house with none saves no saga")
	GameMartial.set_ageing(d, true)
	GameMartial.set_formation(d, "pincer")
	GameMartial.set_scouting(d, true)
	d.saga["mastery"] = {"blade": 4}
	d.saga["arena"] = {"tier": 3}
	d.saga["siege"] = {"year": 5, "foes": 3}
	var back := GameDynasty.from_dict(JSON.parse_string(JSON.stringify(d.to_dict())))
	for k in ["ageing", "formation", "scouting", "mastery", "arena", "siege"]:
		ok(back.saga.has(k), "%s is kept" % k)
	ok(back.heir.ageing and back.heir.mastery.get("blade", 0) == 4, "and ride on the heir")
	var bad := d.to_dict()
	bad["saga"] = {"formation": "nope", "ageing": "yes", "mastery": {"blade": "x"}, "arena": 3, "siege": {"year": "?"}, "siege_last": {"year": "x"}}
	ok(GameDynasty.from_dict(bad).saga.is_empty(), "damaged entries are dropped")


func test_untouched() -> void:
	var d := GameDynasty.new_game(3, "Bot", "warrior", "faetouched", "human")
	d.pending_event = {}
	var bot := GameBot.new()
	var guard := 0
	while d.gen < 3 and guard < 3000:
		guard += 1
		bot.step(d)
	ok(d.saga.is_empty() and not d.heir.ageing and d.heir.mastery.is_empty(), "the autopilot meets none of it")


func test_panel() -> void:
	var host := Control.new()
	root.add_child(host)
	var d := _house(62)
	d.world.visit("kingshold")
	var changed := [0]
	var p: Control = WarPanel.new()
	p.dynasty = d
	p.on_change = func(): changed[0] += 1
	host.add_child(p)
	await process_frame
	ok(p.find_child("WarScroll", true, false) is ScrollContainer and p.find_child("Formations", true, false) != null, "the War Room draws")
	(p.find_child("Ageing", true, false) as Button).pressed.emit()
	await process_frame
	ok(d.saga.get("ageing") is bool and d.saga["ageing"] and changed[0] == 1, "the ageing curve is switched on from it")
	(p.find_child("Formations", true, false).get_child(0) as Button).pressed.emit()
	await process_frame
	ok(d.saga.has("formation"), "and a formation chosen")
	(p.find_child("Arena", true, false) as Button).pressed.emit()
	await process_frame
	ok(d.battle != null, "the arena starts a fight")
	host.queue_free()
	await process_frame
