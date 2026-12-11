## Batch C1 (roadmap items 116-119): creature temperaments, shows and races, the bonded familiar and the wild migrations. Each starts
## from the Beasts panel, rolls on keyed dice, saves only when set and loads clean; a house with none of it keeps every ranch number,
## and the autopilot meets none of it.
## Run: godot --headless --path . -s res://tests/test_game_beasts.gd
extends SceneTree

const BeastsPanel := preload("res://ui/play/beasts_panel.gd")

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
	GameDynasty.save_path = "user://test_beasts.json"
	ok(GameBeasts.validate().is_empty(), "the data validates: %s" % str(GameBeasts.validate()))
	test_untouched_numbers()
	test_temperament()
	test_shows()
	test_familiar()
	test_grief()
	test_migrations()
	test_save()
	test_autopilot()
	await test_panel()
	print("beasts tests: %d checks, %d failures" % [checks, fails])
	quit(1 if fails > 0 else 0)


func _house(seed_value: int = 71) -> GameDynasty:
	var d := GameDynasty.new_game(seed_value, "Wren", "warrior", "faetouched", "human")
	d.pending_event = {}
	d.heir.gold = 3000
	return d


## A grown creature of `species` kept by the house.
func _grown(d: GameDynasty, species: String, name: String = "Fang") -> Dictionary:
	var e := GameRoster.add(d, species, name)
	var s := GameRanch.size_of(species)
	e["age"] = GameRanch.egg_years(e) + float(s["young"]) + 0.1
	e["stage"] = GameRanch.stage_at(e, float(e["age"]))
	e["mood"] = int(GameRanch.setting("mood_max"))
	return e


## Gives the creature an id whose temperament is `want` (the temperament is a pure function of the id).
func _make(d: GameDynasty, e: Dictionary, want: String) -> void:
	for i in range(100, 2000):
		e["id"] = i
		if GameBeasts.temperament(d, e) == want:
			return


func test_untouched_numbers() -> void:
	var d := _house()
	var e := _grown(d, "wolf")
	var sheep := _grown(d, "sheep", "Wool")
	for k in GameBeasts.MULT_KEYS:
		ok(GameBeasts.mult(d, e, k) == 1.0 and GameBeasts.mult(null, e, k) == 1.0, "no beasts state: %s is exactly 1" % k)
	ok(GameRanch.guard_cut(d) == minf(float(GameRanch.data()["work"]["guard_cut_max"]), float(GameRanch.data()["work"]["guard_cut_each"])), "the guard cut is the old one")
	ok(GameRanch.sell_price(sheep, d) == GameRanch.sell_price(sheep), "and so the price")
	ok(d.saga.is_empty(), "reading changes nothing")


func test_temperament() -> void:
	var d := _house(72)
	var e := _grown(d, "wolf")
	ok(GameBeasts.temperament(d, e) == GameBeasts.temperament(d, e), "a temperament is the same every time")
	var seen := {}
	for i in 200:
		seen[GameBeasts.temperament(d, {"id": i})] = true
	ok(seen.size() == GameBeasts.data()["temperaments"].size(), "every temperament turns up (%d)" % seen.size())
	_make(d, e, "loyal")
	var cut := GameRanch.guard_cut(d)
	ok(GameBeasts.study(d, int(e["id"]))["ok"] and GameBeasts.studied(d, e), "a creature is studied")
	ok(GameRanch.guard_cut(d) > cut, "a loyal guard turns away more (%f > %f)" % [GameRanch.guard_cut(d), cut])
	var s := _grown(d, "sheep", "Tuft")
	_make(d, s, "skittish")
	var price := GameRanch.sell_price(s, d)
	GameBeasts.study(d, int(s["id"]))
	ok(GameRanch.sell_price(s, d) < price, "a skittish one sells for less")
	var v := _grown(d, "sheep", "Grim")
	_make(d, v, "vicious")
	var work := float(GameRanch.yearly_work(d)["gold"])
	GameBeasts.study(d, int(v["id"]))
	ok(float(GameRanch.yearly_work(d)["gold"]) < work, "a vicious one works less")
	var egg := GameRoster.add(d, "harpy", "Shell")
	ok(not GameBeasts.study(d, int(egg["id"]))["ok"], "an egg cannot be studied")
	GameRanch.sell(d, int(s["id"]))
	ok(not GameBeasts._part(d, "studied").has(str(int(s["id"]))), "a creature sold is forgotten")


func test_shows() -> void:
	var d := _house(73)
	var e := _grown(d, "wolf", "Ash")
	d.world.visit("greenvale")
	ok(GameBeasts.show_error(d, e, "show") != "", "no show away from a town")
	d.world.visit("hearthmere")
	var price := GameRanch.sell_price(e, d)
	GameBeasts.data()["shows"]["luck"] = 10.0   # it places first
	var gold := d.heir.gold
	var r := GameBeasts.enter(d, int(e["id"]), "race")
	ok(r["ok"] and int(r["place"]) == 1 and d.heir.gold > gold, "a creature wins a race for gold")
	ok(GameBeasts.fame(d, "Ash") == 3, "and fame for its line")
	ok(GameRanch.sell_price(e, d) > price, "fame raises its price")
	ok(not GameBeasts.enter(d, int(e["id"]), "show")["ok"], "once a season")
	GameBeasts.data()["shows"]["luck"] = -10.0
	d.world.year += 0.25
	var gold2 := d.heir.gold
	var r2 := GameBeasts.enter(d, int(e["id"]), "show")
	ok(r2["ok"] and int(r2["place"]) == 0 and d.heir.gold == gold2 - GameBeasts.show_fee(d), "unplaced, the fee is lost")
	GameBeasts._cache = {}
	var a := GameBeasts.enter(_house(80), 1, "show")
	ok(not a["ok"], "nothing to enter")
	var y := _house(74)
	var young := GameRoster.add(y, "wolf", "Pup")
	ok(GameBeasts.show_error(y, young, "show") != "", "the young are not entered")


func test_familiar() -> void:
	var d := _house(75)
	var e := _grown(d, "wolf", "Shade")
	var st := GameBeasts.boon_stat(d, e)
	var plain := d.heir.stat(st)
	ok(GameBeasts.bond(d, int(e["id"]))["ok"] and not d.heir.familiar.is_empty(), "a familiar is bonded")
	ok(is_equal_approx(d.heir.stat(st), plain * 1.05), "and lends +5%% %s" % st)
	ok(not GameBeasts.bond(d, int(e["id"]))["ok"], "not twice")
	GameBeasts.unbond(d)
	ok(d.heir.familiar.is_empty() and d.heir.stat(st) == plain, "released, exactly as before")
	GameBeasts.bond(d, int(e["id"]))
	GameBeasts.data()["familiar"]["revenge_chance"] = 1.0
	d.killer_id = "bog_troll"
	d._die("slain in battle")
	d.choose_heir(0)
	ok(GameBeasts.revenge(d).has("bog_troll"), "the familiar takes revenge on the heir's slayer")
	ok(GameBeasts.familiar(d).is_empty() and d.heir.familiar.is_empty(), "the bond ends with the heir")
	var gold := d.heir.gold
	var lines := GameBeasts.after_battle(d, "victory", [{"id": "bog_troll"}])
	ok(d.heir.gold == gold + GameBeasts.revenge_gold(d) and lines.size() == 1, "the next hunt of the slayer's kind pays more")
	ok(not GameBeasts.revenge(d).has("bog_troll"), "once")
	GameBeasts._cache = {}
	var b := _house(76)
	var young := GameRoster.add(b, "wolf", "Pup")
	ok(not GameBeasts.bond(b, int(young["id"]))["ok"], "only a grown creature is bonded")


func test_grief() -> void:
	var d := _house(77)
	var e := _grown(d, "wolf", "Mourn")
	GameBeasts.bond(d, int(e["id"]))
	GameBeasts.data()["familiar"]["leave_chance"] = 1.0
	d._die("old age")
	d.choose_heir(0)
	ok(GameRanch.find(d, int(e["id"])).is_empty(), "a grieving familiar may leave")
	var f := _house(78)
	var e2 := _grown(f, "wolf", "Stay")
	var mood := int(e2["mood"])
	GameBeasts.bond(f, int(e2["id"]))
	GameBeasts.data()["familiar"]["leave_chance"] = 0.0
	f._die("old age")
	f.choose_heir(0)
	ok(int(GameRanch.find(f, int(e2["id"]))["mood"]) < mood, "or its mood sinks")
	GameBeasts._cache = {}
	var g := _house(79)
	var e3 := _grown(g, "wolf", "Gone")
	GameBeasts.bond(g, int(e3["id"]))
	g.roster.clear()
	GameBeasts.on_years(g, 1.0, [])
	ok(GameBeasts._part(g, "familiar").is_empty() and g.heir.familiar.is_empty(), "a familiar gone from the pens breaks the bond")


func test_migrations() -> void:
	var d := _house(81)
	d.world.year = 3.8   # winter
	var list := GameBeasts.migrations(d)
	ok(list == GameBeasts.migrations(d), "migrations are a pure function of the seed and the season")
	var any := not list.is_empty()
	var e := _house(81)
	for i in 8:
		e.world.year = 4.0 + 0.25 * float(i)
		any = any or not GameBeasts.migrations(e).is_empty()
	ok(any, "creatures migrate in the first Age")
	ok(d.saga.is_empty(), "looking changes nothing")
	if list.is_empty():
		return
	var m: Dictionary = list[0]
	ok(GameBeasts.hunt_error(d, m) != "" or d.world.location == m["place"], "the family must be there")
	d.world.visit(str(m["place"]))
	d.world.year = 3.8
	ok(GameBeasts.hunt(d, 0)["ok"] and d.battle != null, "a migration is hunted")
	ok(str(GameBeasts.state(d)["fight"]["kind"]) == "migration", "the fight is remembered")
	GameBeasts.data()["migrations"]["find_mult"] = 1000.0
	var n := d.roster.size()
	var b := d.battle
	b.result = "victory"
	d.finish_battle()
	var gold := d.heir.gold
	var lines := GameBeasts.after_battle(d, "victory", b.enemies)
	ok(d.heir.gold > gold and not lines.is_empty(), "it pays more")
	ok(d.roster.size() == n + 1 or GameBirth.born(str(m["creature"])) == "none", "and its young are found")
	ok(not GameBeasts.state(d).has("fight"), "the fight is settled")
	GameBeasts._cache = {}
	d.world.year = 3.8
	d.world.seasons_turned = 0   # the fight's time turned the season too; back to the same winter
	ok(GameBeasts.hunt_error(d, m) != "", "once a season")


func test_save() -> void:
	var d := _house(82)
	ok(not d.to_dict().has("saga"), "a house with none saves no saga")
	var e := _grown(d, "wolf", "Keep")
	GameBeasts.study(d, int(e["id"]))
	GameBeasts.bond(d, int(e["id"]))
	d.saga["beasts"]["fame"] = {"Keep": 4}
	d.saga["beasts"]["revenge"] = {"wolf": {"gen": 1, "heir": "Old"}}
	d.saga["beasts"]["entered"] = {str(int(e["id"])): "3:1"}
	var back := GameDynasty.from_dict(JSON.parse_string(JSON.stringify(d.to_dict())))
	ok(back.saga.get("beasts", {}) == d.saga["beasts"], "the beasts state is kept: %s" % str(back.saga.get("beasts")))
	ok(not back.heir.familiar.is_empty(), "and the familiar rides on the heir")
	var bad := d.to_dict()
	bad["saga"] = {"beasts": {"studied": {"x": true, "3": "yes"}, "fame": {"a": "lots"}, "familiar": {"id": "?"}, "revenge": {"nothing": 1}, "hunted": 3, "fight": {"kind": "arena"}}}
	ok(GameDynasty.from_dict(bad).saga.is_empty(), "damaged entries are dropped")
	var old := d.to_dict()
	old.erase("saga")
	var o := GameDynasty.from_dict(old)
	ok(o.saga.is_empty() and o.heir.familiar.is_empty(), "an old save without it loads")


func test_autopilot() -> void:
	var d := GameDynasty.new_game(3, "Bot", "warrior", "faetouched", "human")
	d.pending_event = {}
	var bot := GameBot.new()
	var guard := 0
	while d.gen < 3 and guard < 3000:
		guard += 1
		bot.step(d)
	ok(not d.saga.has("beasts") and d.heir.familiar.is_empty(), "the autopilot meets none of it")


func test_panel() -> void:
	var host := Control.new()
	root.add_child(host)
	var d := _house(83)
	var e := _grown(d, "wolf", "Pane")
	d.world.visit("hearthmere")
	var changed := [0]
	var p: Control = BeastsPanel.new()
	p.dynasty = d
	p.on_change = func(): changed[0] += 1
	host.add_child(p)
	await process_frame
	ok(p.find_child("BeastsScroll", true, false) is ScrollContainer, "the Beasts panel draws")
	var id := int(e["id"])
	(p.find_child("Study%d" % id, true, false) as Button).pressed.emit()
	await process_frame
	ok(GameBeasts.studied(d, e) and changed[0] == 1, "a creature is studied from it")
	(p.find_child("Bond%d" % id, true, false) as Button).pressed.emit()
	await process_frame
	ok(not GameBeasts.familiar(d).is_empty(), "and bonded")
	(p.find_child("Show%d" % id, true, false) as Button).pressed.emit()
	await process_frame
	ok(GameBeasts._part(d, "entered").has(str(id)), "and shown")
	var list := GameBeasts.migrations(d)
	if not list.is_empty():
		d.world.visit(str(list[0]["place"]))
		p._build()
		(p.find_child("Migration0", true, false) as Button).pressed.emit()
		await process_frame
		ok(d.battle != null, "a migration hunt starts a fight")
	host.queue_free()
	await process_frame
