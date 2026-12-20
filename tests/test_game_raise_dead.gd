## Necromancers raise the dead (GameRaiseDead, data/creatures/raised.json): who can raise (the necromancer and the hybrids that
## keep its skill tree), which slain foes (not spirits, elementals, constructs, oozes or legends), how many (a cap that grows
## with the skill tree), the raised joining every fight like kept creatures but taking orders like companions (where a kept
## creature refuses them), destroyed when knocked down, crumbling when their years are up, saving and loading (a fight saved
## mid-way too, old saves), no dice drawn, and the screens (the Raise choice after a fight, the battle screen, the Chronicle).
## Run: godot --headless --path . -s res://tests/test_game_raise_dead.gd
extends SceneTree

const GameApp := preload("res://ui/play/game_app.gd")
const UiSettings := preload("res://ui/play/ui_settings.gd")
const ChroniclePanel := preload("res://ui/play/chronicle_panel.gd")
const TouchHint := preload("res://ui/play/touch_hint.gd")
const DIR := "user://test_raise_dead/"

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
	test_who()
	test_which()
	test_offer_and_raise()
	test_joining()
	test_orders()
	test_destroyed()
	test_crumbling()
	test_saving()
	test_old_saves()
	test_no_dice()
	await test_screens()
	print("raise dead tests: %d checks, %d failures" % [checks, fails])
	quit(1 if fails > 0 else 0)


func _frames(n: int = 3) -> void:
	for i in n:
		await process_frame


func _dyn(seed_value: int = 7, cls: String = "necromancer") -> GameDynasty:
	var d := GameDynasty.new_game(seed_value, "Mor", cls, "faetouched", "human")
	d.pending_event = {}
	d.heir.level = 12
	d.heir.gold = 100000
	d.heir.hp = d.heir.max_hp()
	return d


## Hires companion `id` as the party tests do (no tavern trip).
func _hire(d: GameDynasty, id: String) -> void:
	d.party.members.append({"id": id, "name": GameParty.def(id)["name"], "hp": 1, "mp": 0, "level": d.heir.level, "gen": 1,
		"due": 0.0, "battles": 0, "hired_gen": 1, "diseases": []})
	d.party.history[id] = {"name": GameParty.def(id)["name"], "status": "serving", "gen": 1, "first_gen": 1, "battles": 0,
		"fallen": [], "line": 0, "past": [], "born": d.world.year - 30.0, "rolled": d.world.year}
	d.party.rest(d)


## Wins a fight against `foes` at once (every foe slain) and settles it, as the result screen does.
func _win(d: GameDynasty, foes: Array) -> Array:
	var b := d.start_encounter(foes, "", 1.0, foes.map(func(_f): return 10))
	for e in b.enemies:
		e["hp"] = 0
	b.result = "victory"
	return d.finish_battle()


## A kept creature of `species`, grown and sent into fights (GameCreatureAllies).
func _kept(d: GameDynasty, species: String, name: String) -> Dictionary:
	d.house[GameHouse.RANCH] = 3
	var e := GameRoster.add(d, species, name)
	e["age"] = GameRanch.egg_years(e) + float(GameRanch.size_of(species)["young"]) + 0.5
	e["stage"] = GameRanch.stage_at(e, float(e["age"]))
	GameCreatureAllies.set_follow(d, int(e["id"]), true)
	return e


## A dead wolf raised for the house (the first raisable foe of a won fight).
func _raised(d: GameDynasty, foe: String = "wolf") -> Dictionary:
	_win(d, [foe])
	GameRaiseDead.raise(d, 0)
	return d.undead.back() if not d.undead.is_empty() else {}


func test_data() -> void:
	ok(GameRaiseDead.validate().is_empty(), "raised.json is sound: %s" % str(GameRaiseDead.validate()))
	var keep := GameRaiseDead._cache.duplicate(true)
	GameRaiseDead._cache["cap_nodes"].append({"node": "w_nonsense", "rank": 1, "add": 1})
	ok(not GameRaiseDead.validate().is_empty(), "an unknown skill node is refused")
	GameRaiseDead._cache = keep.duplicate(true)
	GameRaiseDead._cache["classes"]["warrior"] = 1
	ok(GameRaiseDead.validate().any(func(p): return str(p).contains("warrior")), "a class without the necromancer's tree cannot take its cap nodes")
	GameRaiseDead._cache = keep.duplicate(true)
	GameRaiseDead._cache["no_body"]["unicorn"] = "spirit"
	ok(not GameRaiseDead.validate().is_empty(), "no_body names only creatures")
	GameRaiseDead._cache = keep.duplicate(true)
	GameRaiseDead._cache["no_body"]["wolf"] = "fog"
	ok(GameRaiseDead.validate().any(func(p): return str(p).contains("no_body_fog")), "a kind with no line is refused")
	GameRaiseDead._cache = keep.duplicate(true)
	GameRaiseDead._cache["settings"]["years_max"] = 1.0
	ok(not GameRaiseDead.validate().is_empty(), "years_max under years_min is refused")
	GameRaiseDead._cache = keep


func test_who() -> void:
	for cls in ["necromancer", "dread_knight", "warlock"]:
		var d := _dyn(7, cls)
		ok(GameRaiseDead.is_necromancer(d.heir) and GameRaiseDead.cap(d) == 1, "a %s can raise one of the dead" % cls)
		ok("necromancer" in GameSkillTree.trees_of(d.heir), "(a %s draws on the necromancer's tree)" % cls)
	for cls in ["warrior", "mage", "cleric", "spellblade"]:
		var w := _dyn(7, cls)
		ok(not GameRaiseDead.is_necromancer(w.heir) and GameRaiseDead.cap(w) == 0, "a %s cannot" % cls)
	var d := _dyn()
	d.heir.tree_ranks["n_grave"] = 2
	ok(GameRaiseDead.cap(d) == 1, "Grave Lore at rank 2 is not yet enough")
	d.heir.tree_ranks["n_grave"] = 3
	ok(GameRaiseDead.cap(d) == 2, "Grave Lore at rank 3 holds a second")
	d.heir.tree_ranks["n_master"] = 1
	ok(GameRaiseDead.cap(d) == 3, "Master of Death a third")
	var keep := GameRaiseDead._cache.duplicate(true)
	GameRaiseDead._cache["cap_nodes"].append({"node": "n_dark", "rank": 1, "add": 1})
	d.heir.tree_ranks["n_dark"] = 1
	ok(GameRaiseDead.cap(d) == int(GameRaiseDead.setting("cap_max")), "never past cap_max")
	GameRaiseDead._cache = keep


func test_which() -> void:
	ok(GameRaiseDead.body_why("wolf", "Wolf") == "", "a wolf can be raised")
	ok(GameRaiseDead.body_why("skeleton", "Skeleton") == "", "so can a skeleton (an undead with bones)")
	ok(GameRaiseDead.body_why("ogre", "Ogre") == "", "and an ogre")
	ok(GameRaiseDead.body_why("wraith", "Wraith") == GameRaiseDead.text("no_body_spirit", {"foe": "Wraith"}), "a wraith is a spirit")
	ok(GameRaiseDead.body_why("fire_imp", "Fire Imp") == GameRaiseDead.text("no_body_elemental", {"foe": "Fire Imp"}), "a fire imp an elemental")
	ok(GameRaiseDead.body_why("stone_golem", "Stone Golem") == GameRaiseDead.text("no_body_construct", {"foe": "Stone Golem"}), "a golem a made thing")
	ok(GameRaiseDead.body_why("slime", "Slime") == GameRaiseDead.text("no_body_ooze", {"foe": "Slime"}), "a slime has no bones")
	ok(GameRaiseDead.body_why("hollow_king", "Hollow King") == GameRaiseDead.text("legend"), "a legend never answers (creature data boss)")
	ok(GameRaiseDead.body_why("wolf", "Wolf", true) == GameRaiseDead.text("legend"), "nor any foe fought as a boss")
	ok(GameRaiseDead.body_why("nobody", "Nobody") != "", "a foe that is no creature cannot be raised")


func test_offer_and_raise() -> void:
	var w := _dyn(7, "warrior")
	_win(w, ["wolf"])
	ok(w.raise_offer.is_empty(), "a warrior's win offers nothing to raise")
	var d := _dyn()
	_win(d, ["wolf", "wraith", "wolf"])
	ok(d.raise_offer.size() == 2, "the slain are laid out, one row a kind (two wolves, a wraith): %d" % d.raise_offer.size())
	ok(str(d.raise_offer[0]["id"]) == "wolf" and str(d.raise_offer[0]["why"]) == "", "the wolf can be raised")
	ok(str(d.raise_offer[1]["why"]) != "", "the wraith cannot")
	ok(GameRaiseDead.choices(d).size() == 1, "one Raise button")
	ok(GameRaiseDead.raise_why(d, 1) == str(d.raise_offer[1]["why"]), "raising the wraith says why not")
	ok(GameRaiseDead.raise(d, 1) == "" and d.undead.is_empty(), "and nothing is raised")
	var year := d.world.year
	var line := GameRaiseDead.raise(d, 0)
	ok(line != "" and d.undead.size() == 1, "the wolf is raised: %s" % line)
	var e: Dictionary = d.undead[0]
	ok(str(e["species"]) == "wolf" and str(e["name"]) == GameRaiseDead.text("risen_name", {"foe": "Dire Wolf"}), "a Risen Wolf of its kind")
	var lasts := float(e["until"]) - year
	ok(lasts >= float(GameRaiseDead.setting("years_min")) - 0.01 and lasts <= float(GameRaiseDead.setting("years_max")) + 0.01, "it lasts years_min to years_max (%.2f)" % lasts)
	ok(d.journal.any(func(j): return str(j).contains(str(e["name"]))), "the journal tells it")
	ok(d.raise_offer.is_empty() and GameRaiseDead.raise_why(d, 2) == GameRaiseDead.text("no_dead"), "one a fight: the rest are gone")
	# full: a second win offers the dead, but there is no room
	_win(d, ["goblin"])
	ok(not d.raise_offer.is_empty() and GameRaiseDead.choices(d).is_empty(), "with the cap reached the dead lie there and no Raise is offered")
	ok(GameRaiseDead.raise_why(d, 0) == GameRaiseDead.text("full", {"cap": 1}), "raising says the cap")
	d.heir.tree_ranks["n_grave"] = 3
	ok(GameRaiseDead.raise(d, 0) != "" and d.undead.size() == 2, "once Grave Lore holds more, the goblin rises")
	ok(str(d.undead[1]["name"]) == GameRaiseDead.text("risen_name", {"foe": "Goblin Raider"}), "named for its kind")
	# a second of the same kind is told apart
	d.heir.tree_ranks["n_master"] = 1
	_win(d, ["wolf"])
	GameRaiseDead.raise(d, 0)
	ok(str(d.undead[2]["name"]) == GameRaiseDead.text("risen_name", {"foe": "Dire Wolf"}) + " 2", "a second wolf is told apart (Risen Dire Wolf 2)")
	# time passing, or the next fight, leaves the dead behind
	var f := _dyn()
	_win(f, ["wolf"])
	f.pass_time(1.0)
	ok(f.raise_offer.is_empty(), "moving on leaves the dead unraised")
	_win(f, ["wolf"])
	f.start_hunt("hunt")
	ok(f.raise_offer.is_empty() and GameRaiseDead.raise_why(f, 0) == GameRaiseDead.text("in_fight"), "so does the next fight")
	f.battle = null
	# a fled foe left no body; a lost fight offers nothing
	var g := _dyn()
	var b := g.start_encounter(["wolf", "ogre"], "", 1.0, [10, 10])
	b.enemies[0]["hp"] = 0
	b.enemies[1]["hp"] = 0
	b.enemies[1]["fled"] = true
	b.result = "victory"
	g.finish_battle()
	ok(g.raise_offer.size() == 1 and str(g.raise_offer[0]["id"]) == "wolf", "a foe that ran off is not offered")
	var h := _dyn()
	var hb := h.start_encounter(["wolf"], "", 1.0, [10])
	hb.result = "fled"
	h.finish_battle()
	ok(h.raise_offer.is_empty(), "a fight fled offers nothing")


func test_joining() -> void:
	var d := _dyn()
	_hire(d, "bren_cask")
	var wolf := _kept(d, "wolf", "Ash")
	var e := _raised(d, "wolf")
	ok(not e.is_empty(), "a dead wolf serves")
	var b := d.start_encounter(["goblin", "goblin"], "", 1.0, [12, 12])
	ok(b.allies.size() == 3, "the companion, the kept wolf and the risen wolf fight")
	ok(b.allies[0].has_meta("companion") and GameCreatureAllies.is_creature(b.allies[1]) and GameRaiseDead.is_undead(b.allies[2]), "the risen come after the kept creatures")
	var u: GameHeir = b.allies[2]
	ok(u.spells.is_empty() and u.equipped_feats.is_empty(), "it knows no spells and readies no feats")
	ok(u.level == d.heir.level and u.hp == u.max_hp(), "it fights at the heir's level, whole")
	var want := 1.0 + float(GameData.bal("companion_foe_hp")) + float(GameCreatureAllies.setting("foe_hp")) + float(GameRaiseDead.setting("foe_hp"))
	ok(is_equal_approx(b.foe_hp_mult, want), "foes are tougher for each (%.2f)" % b.foe_hp_mult)
	var kept: GameHeir = b.allies[1]
	ok(u.max_hp() < kept.max_hp() and u.attack_power() <= kept.attack_power(), "a risen wolf is weaker than a kept one (power)")
	ok(str(u.get_meta("species")) == "wolf" and int(u.get_meta("undead")) == int(e["id"]), "it carries its kind and id")
	d.battle = null
	GameCreatureAllies.set_follow(d, int(wolf["id"]), false)
	d.party.dismiss(d, "bren_cask")
	var h := d.start_hunt("hunt")
	ok(h.allies.size() == 1 and GameRaiseDead.is_undead(h.allies[0]), "it joins a hunt beside a heir alone")
	d.battle = null
	var lg := d.start_legend_at("grimfang")
	ok(lg == null or lg.allies.any(func(a): return GameRaiseDead.is_undead(a)), "and a legend's fight")
	d.battle = null


## Raised dead take orders like a companion; a kept creature refuses them.
func test_orders() -> void:
	var d := _dyn()
	_hire(d, "bren_cask")
	_kept(d, "wolf", "Ash")
	var e := _raised(d, "wolf")
	d.auto_party["companion_default"] = false
	d.start_hunt("hunt")
	var r := d.battle_round()
	var by := 2
	ok(GameRaiseDead.is_undead(d.battle.allies[by]), "(the risen wolf is member 2)")
	ok(r.beast(1) and not r.beast(by), "the round treats the kept wolf as a beast, the risen one not")
	ok(not bool(r.auto[by]) and bool(r.auto[1]), "the risen wolf waits for orders (companion default off); the kept one is on Auto")
	ok(r.check(by, {"act": "attack", "target": "enemy:0"}) == "", "it takes an Attack")
	ok(r.check(1, {"act": "attack", "target": "enemy:0"}) == GameCreatureAllies.text("own_mind", {"name": "Ash"}), "the kept wolf refuses one")
	ok(r.manual_count() == 3, "the heir, the companion and the risen wolf are asked")
	var rows := GamePartyOrders.rows(r)
	ok(rows.any(func(x): return int(x["by"]) == by) and not rows.any(func(x): return int(x["by"]) == 1), "it has a row of order buttons; the kept creature none")
	ok(GamePartyOrders.give(r, by, "defend") == "" and r.entries.has(by), "Defend is queued for it")
	r.set_auto(by, true)
	ok(bool(r.auto[by]) and e.get("auto") == true, "Auto can be set, and is kept on its entry")
	r.set_auto(by, false)
	ok(not bool(r.auto[by]) and e.get("auto") == false, "and taken off again (not forced)")
	GamePartyOrders.set_all_auto(r, true)
	ok(bool(r.auto[by]), "all-Auto includes it")
	GamePartyOrders.set_all_auto(r, false)
	ok(GamePartyOrders.give(r, by, "attack") == "", "an Attack order")
	r.queue(-1, {"act": "attack", "target": "enemy:0"})
	GamePartyOrders.give(r, 0, "defend")
	ok(r.ready(), "the round is ready")
	var from := d.battle.log.size()
	r.resolve()
	ok(d.battle.log.slice(from).any(func(l): return str(l).contains(str(e["name"]))) or d.battle.is_over(), "the risen wolf acted on its order")
	# a later fight opens with its own Auto switch, as saved on its entry
	d.battle = null
	d.command_round = null
	e["auto"] = true
	d.start_hunt("hunt")
	ok(bool(d.battle_round().auto[2]), "its Auto switch carries into the next fight")
	d.battle = null
	d.command_round = null


func test_destroyed() -> void:
	var d := _dyn()
	var e := _raised(d, "wolf")
	var b := d.start_hunt("hunt")
	b._lose_hp("ally:0", 99999)
	ok(b.allies[0].hp == 0 and b.foe_hp_mult == 1.0, "the risen wolf is knocked down; the foes lose its share")
	for f in b.enemies:
		f["hp"] = 0
	b.result = "victory"
	var msgs := d.finish_battle()
	ok(d.undead.is_empty(), "it is destroyed for good")
	ok(msgs.has(GameRaiseDead.text("destroyed", {"name": str(e["name"])})), "and it is told")
	# one still standing stays
	var s := _dyn()
	var se := _raised(s, "wolf")
	var sb := s.start_hunt("hunt")
	sb.allies[0].hp = 2
	for f in sb.enemies:
		f["hp"] = 0
	sb.result = "victory"
	s.finish_battle()
	ok(s.undead.has(se), "a servant still standing serves on")
	ok(s.start_hunt("hunt").allies[0].hp == s.battle.allies[0].max_hp(), "whole for the next fight")
	s.battle = null


func test_crumbling() -> void:
	var d := _dyn()
	var e := _raised(d, "wolf")
	var left := GameRaiseDead.years_left(d, e)
	ok(GameRaiseDead.row_line(d, e).contains("more years") or GameRaiseDead.row_line(d, e).contains("1 more year"), "the Chronicle line counts the years left")
	d.pass_time(floorf(left) - 1.0)
	ok(d.undead.has(e), "it lasts while its years run")
	var msgs := d.pass_time(2.0)
	ok(d.undead.is_empty(), "then it crumbles")
	ok(msgs.has(GameRaiseDead.text("crumbles", {"name": str(e["name"])})) and d.journal.any(func(j): return str(j).contains("crumbles")), "with a journal line")
	# the world clock reaches it the same way
	var c := _dyn()
	_raised(c, "wolf")
	for k in 12:
		c.pending_event = {}   # (an event on the way holds the clock)
		GameClock.feed(c, float(GameData.bal("clock_seconds_per_year")))
	ok(c.undead.is_empty() or c.state != "life", "years passed by the world clock wear it out too")


func test_saving() -> void:
	var d := _dyn()
	_hire(d, "bren_cask")
	var e := _raised(d, "wolf")
	e["auto"] = false
	var back := GameDynasty.from_dict(JSON.parse_string(JSON.stringify(d.to_dict())))
	ok(back.undead.size() == 1, "the dead load with the house")
	var b2: Dictionary = back.undead[0]
	ok(int(b2["id"]) == int(e["id"]) and str(b2["species"]) == "wolf" and str(b2["name"]) == str(e["name"]) and is_equal_approx(float(b2["until"]), float(e["until"])) and b2.get("auto") == false, "the same servant: %s" % str(b2))
	ok(back.raise_offer.is_empty(), "the offer is never saved")
	# a fight saved in the middle, the servant hurt
	var b := d.start_encounter(["goblin", "goblin"], "", 1.0, [12, 12])
	b.allies[1].hp = 5
	b.attack(0)
	var saved := d.to_save()
	var ld := GameDynasty.from_dict(JSON.parse_string(JSON.stringify(saved)))
	ok(ld.battle != null and ld.battle.allies.size() == 2 and GameRaiseDead.is_undead(ld.battle.allies[1]), "the fight loads with the servant in it")
	ok(ld.battle.allies[1].hp == b.allies[1].hp and ld.battle.foe_hp_mult == b.foe_hp_mult and ld.rng.state == d.rng.state, "hurt as it was, the foes as tough, the dice the same")
	for x in [d, ld]:
		var n := 0
		while not x.battle.is_over() and n < 40:
			x.battle.attack(x.battle.first_target())
			n += 1
	ok(d.battle.log == ld.battle.log and d.rng.state == ld.rng.state, "the loaded fight plays on exactly as the one saved")
	var gone: Dictionary = JSON.parse_string(JSON.stringify(saved))
	gone.erase("undead")
	ok(GameDynasty.from_dict(gone).battle == null, "a save whose servant is gone loads without the fight")


func test_old_saves() -> void:
	var d := _dyn()
	var dict := d.to_dict()
	ok(not dict.has("undead"), "a house with no dead writes no undead key")
	var back := GameDynasty.from_dict(JSON.parse_string(JSON.stringify(dict)))
	ok(back.undead.is_empty(), "an old save has none")
	var bad: Dictionary = JSON.parse_string(JSON.stringify(dict))
	bad["undead"] = [{"id": 3, "species": "wraith", "name": "x", "until": 9.0}, {"id": "a", "species": "wolf", "until": 9.0},
		{"id": 4, "species": "wolf", "name": "W", "until": "soon"}, "junk", {"id": 5, "species": "wolf", "name": "Ok", "until": 99.0, "auto": "yes"},
		{"id": 5, "species": "wolf", "name": "Twin", "until": 99.0}]
	var b2 := GameDynasty.from_dict(bad)
	ok(b2.undead.size() == 1 and str(b2.undead[0]["name"]) == "Ok" and not b2.undead[0].has("auto"), "bad entries are dropped, bad values not kept: %s" % str(b2.undead))
	bad["undead"] = "lots"
	ok(GameDynasty.from_dict(bad).undead.is_empty(), "a wrong kind loads as none")


## Nothing about raising draws a die: the offer, a raise, a servant's years. A necromancer's win with nothing raised leaves the
## save as a warrior's would be (the offer is runtime only).
func test_no_dice() -> void:
	var d := _dyn(31)
	_win(d, ["wolf"])
	var state := d.rng.state
	var fp := GameReplay.fingerprint(d)
	ok(not d.raise_offer.is_empty(), "(an offer is laid out)")
	d.raise_offer = []
	ok(GameReplay.fingerprint(d) == fp and d.rng.state == state, "the offer changes neither the save nor the dice")
	_win(d, ["wolf"])
	state = d.rng.state
	GameRaiseDead.raise(d, 0)
	ok(d.rng.state == state, "raising draws no die")
	ok(GameRaiseDead.lasts(d, 42) == GameRaiseDead.lasts(_dyn(31), 42) and GameRaiseDead.lasts(d, 42) != GameRaiseDead.lasts(_dyn(32), 42), "a body's years are keyed on the seed and its id")
	# with a servant along, the same seed and blows give the same fight
	var runs: Array = []
	for k in 2:
		var x := _dyn(55)
		_raised(x, "wolf")
		x.start_hunt("hunt")
		var n := 0
		while not x.battle.is_over() and n < 60:
			x.battle.attack(x.battle.first_target())
			n += 1
		runs.append([x.battle.log.duplicate(), x.rng.state, x.battle.result])
	ok(runs[0] == runs[1], "the same seed gives the same fight with a servant along")
	# a necromancer with no dead fights exactly as before: the same as a house where the offer was never made
	var a := _dyn(41)
	var c := _dyn(41)
	_win(c, ["wolf"])
	_win(a, ["wolf"])
	a.raise_offer = []
	var fa := a.start_hunt("hunt")
	var fc := c.start_hunt("hunt")
	for x in [a, c]:
		var n := 0
		while not x.battle.is_over() and n < 60:
			x.battle.attack(x.battle.first_target())
			n += 1
	ok(fa.log == fc.log and a.rng.state == c.rng.state and fa.allies.is_empty(), "with none raised every fight is as before")


func test_screens() -> void:
	root.size = Vector2i(1280, 720)
	await _frames(2)
	TouchHint.finger = false
	var app: Node = GameApp.new()
	root.add_child(app)
	await _frames(2)
	app.new_game("Mor", "necromancer", "faetouched", 77, "human")
	var d: GameDynasty = app.dynasty
	d.pending_event = {}
	d.heir.level = 12
	d.heir.gold = 10000
	d.auto_battle = false
	_hire(d, "bren_cask")
	# the result screen of a won fight offers a Raise for each kind that can be raised
	d.start_encounter(["wolf", "wraith"], "", 1.0, [10, 10])
	app.show_state()
	await _frames(4)
	var bv: Control = app.current
	for e in d.battle.enemies:
		e["hp"] = 0
	d.battle.result = "victory"
	bv._show_result()
	await _frames(3)
	var box := bv.find_child("RaiseDead", true, false)
	ok(box != null, "the result screen has the Raise choice")
	var rb := bv.find_child("Raise_0", true, false) as Button
	ok(rb != null and rb.text == GameRaiseDead.text("raise_button", {"foe": "Dire Wolf"}), "a Raise button for the wolf")
	ok(bv.find_child("Raise_1", true, false) == null, "none for the wraith")
	if rb != null:
		rb.pressed.emit()
	await _frames(2)
	ok(d.undead.size() == 1, "the button raises it")
	ok(bv.find_child("RaiseDead", true, false) == null or (bv.find_child("RaiseDead", true, false) as Node).is_queued_for_deletion(), "and the choice is gone")
	app.show_state()
	await _frames(3)
	# the battle screen draws the servant pale, with its mana bar and its order buttons
	d.start_hunt("hunt")
	app.show_state()
	await _frames(4)
	bv = app.current
	ok(bv.get("ally_nodes") != null and (bv.ally_nodes as Array).size() == 2, "the battle screen draws the companion and the risen wolf")
	ok(bv.ally_nodes[1]["pose"] != null, "the risen wolf with its own sprite")
	if bv.orders != null:
		ok(bv.orders.cells.has(1) and bv.orders.cells.has(0), "order buttons for both")
	d.battle = null
	d.command_round = null
	app.show_state()
	await _frames(3)
	# the Chronicle's Creatures tab lists the dead with Release
	var cp := ChroniclePanel.new()
	cp.dynasty = d
	cp.on_change = func(): pass
	app.current.add_child(cp)
	await _frames(3)
	var id := int(d.undead[0]["id"])
	ok(cp.find_child("RaisedHead", true, false) != null, "the Creatures tab has the raised dead")
	ok(cp.find_child("Undead_%d" % id, true, false) != null, "with the risen wolf's row")
	var rel := cp.find_child("Release_%d" % id, true, false) as Button
	ok(rel != null and rel.text == GameRaiseDead.text("release"), "and a Release button")
	rel.pressed.emit()
	await _frames(2)
	ok(d.undead.size() == 1, "the first tap only asks")
	rel = cp.find_child("Release_%d" % id, true, false) as Button
	ok(rel != null and rel.text == GameRaiseDead.text("sure_release"), "Sure?")
	rel.pressed.emit()
	await _frames(2)
	ok(d.undead.is_empty(), "the second releases it")
	cp.queue_free()
	await _frames(2)
	app.queue_free()
	await _frames(2)
