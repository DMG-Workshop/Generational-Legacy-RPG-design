## Kept creatures that fight beside the party (GameCreatureAllies, data/creatures/allies.json): which kept creatures may be
## sent into fights (grown, not a farm animal, content, carrying no rider, at home; at most max_following), joining a fight
## after the companions with a body from their own data and stage, acting by their style on the fight's own dice, always on
## Auto and never commanded, falling and resting, a fight saved and loaded with one in it, old saves, a house with none
## following fighting exactly as before, and the screens (the Creatures tab's button, the creature on the battle screen).
## Run: godot --headless --path . -s res://tests/test_game_creature_allies.gd
extends SceneTree

const GameApp := preload("res://ui/play/game_app.gd")
const UiSettings := preload("res://ui/play/ui_settings.gd")
const ChroniclePanel := preload("res://ui/play/chronicle_panel.gd")
const TouchHint := preload("res://ui/play/touch_hint.gd")
const DIR := "user://test_creature_allies/"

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
	test_choosing()
	test_body()
	test_joining()
	test_acting()
	test_draws()
	test_round()
	test_falling()
	test_saving()
	test_old_saves()
	test_no_followers_unchanged()
	test_follower_deterministic()
	test_levels()
	test_orders()
	test_level_saves()
	await test_screens()
	print("creature allies tests: %d checks, %d failures" % [checks, fails])
	quit(1 if fails > 0 else 0)


func _frames(n: int = 3) -> void:
	for i in n:
		await process_frame


func _dyn(seed_value: int = 7) -> GameDynasty:
	var d := GameDynasty.new_game(seed_value, "Tess", "warrior", "faetouched", "human")
	d.pending_event = {}
	d.heir.level = 12
	d.heir.gold = 100000
	d.heir.hp = d.heir.max_hp()
	d.house[GameHouse.RANCH] = 3
	return d


## A kept creature of `species`, grown to `stage`.
func _kept(d: GameDynasty, species: String, name: String, stage: String = "adult") -> Dictionary:
	var e := GameRoster.add(d, species, name)
	var sz := GameRanch.size_of(species)
	e["age"] = GameRanch.adult_at(e) + 0.5 if stage == "elder" else GameRanch.egg_years(e) + float(sz["young"]) + 0.5
	e["stage"] = GameRanch.stage_at(e, float(e["age"]))
	return e


## Hires companion `id` as the party tests do (no tavern trip).
func _hire(d: GameDynasty, id: String) -> void:
	d.party.members.append({"id": id, "name": GameParty.def(id)["name"], "hp": 1, "mp": 0, "level": d.heir.level, "gen": 1,
		"due": 0.0, "battles": 0, "hired_gen": 1, "diseases": []})
	d.party.history[id] = {"name": GameParty.def(id)["name"], "status": "serving", "gen": 1, "first_gen": 1, "battles": 0,
		"fallen": [], "line": 0, "past": [], "born": d.world.year - 30.0, "rolled": d.world.year}
	d.party.rest(d)


func test_data() -> void:
	ok(GameCreatureAllies.validate().is_empty(), "allies.json is sound: %s" % str(GameCreatureAllies.validate()))
	var keep := GameCreatureAllies._cache.duplicate(true)
	GameCreatureAllies._cache["stages"]["young"] = 1.0
	ok(GameCreatureAllies.validate().any(func(p): return str(p).contains("young")), "the young can never be made to fight")
	GameCreatureAllies._cache = keep.duplicate(true)
	GameCreatureAllies._cache["styles"]["pack"]["target"] = "nearest"
	ok(not GameCreatureAllies.validate().is_empty(), "an unknown target is refused")
	GameCreatureAllies._cache = keep.duplicate(true)
	GameCreatureAllies._cache["style_tags"].append({"tag": "sleepy", "style": "pack"})
	ok(not GameCreatureAllies.validate().is_empty(), "an unknown behaviour tag is refused")
	for wrong in [{"wizzard": 0.1}, {"mage": -0.1}, {"mage": 0.0}, {"mage": 0.3}]:
		GameCreatureAllies._cache = keep.duplicate(true)
		GameCreatureAllies._cache["settings"]["draws"] = wrong
		ok(not GameCreatureAllies.validate().is_empty(), "draws %s is refused" % str(wrong))
	GameCreatureAllies._cache = keep
	ok(GameCreatureAllies.style_of("wolf") == "pack", "a wolf hunts with the party (it swarms)")
	ok(GameCreatureAllies.style_of("harpy") == "timid", "a harpy holds back when hurt (a coward)")
	ok(GameCreatureAllies.style_of("drake") == "guard", "a drake goes for the most dangerous (territorial)")
	ok(GameCreatureAllies.style_of("ogre") == "brute", "an ogre goes for the strongest")


func test_choosing() -> void:
	var d := _dyn()
	var wolf := _kept(d, "wolf", "Ash")
	var pup := GameRoster.add(d, "wolf", "Pip")   # still young
	var egg := GameRoster.add(d, "drake", "Shell")   # an egg
	var drake := _kept(d, "drake", "Ember", "elder")
	var bear := _kept(d, "frost_wolf", "Fen")
	GameFarm.buy(d, "sheep")
	var sheep: Dictionary = d.roster.back()
	sheep["stage"] = "adult"
	ok(str(pup["stage"]) == "young" and str(egg["stage"]) == "egg" and str(drake["stage"]) == "elder", "the stages are as set up")
	ok(GameCreatureAllies.follow_why(d, int(wolf["id"])) == "", "a grown wolf can go into fights")
	ok(GameCreatureAllies.follow_why(d, int(drake["id"])) == "", "so can an elder drake")
	ok(GameCreatureAllies.follow_why(d, int(pup["id"])) == GameCreatureAllies.text("too_young", {"name": "Pip"}), "a pup is too young")
	ok(GameCreatureAllies.follow_why(d, int(egg["id"])) == GameCreatureAllies.text("too_young", {"name": "Shell"}), "an egg cannot fight")
	ok(GameCreatureAllies.follow_why(d, int(sheep["id"])).contains("farm animal"), "a sheep is no fighter")
	ok(GameCreatureAllies.set_follow(d, int(pup["id"]), true) == "" and not pup.has("follows"), "a refused creature is not sent")
	ok(GameCreatureAllies.set_follow(d, int(wolf["id"]), true) == GameCreatureAllies.text("joined", {"name": "Ash"}), "the wolf is sent along, and it is told")
	ok(wolf.get("follows") == true, "the entry carries follows")
	ok(GameCreatureAllies.set_follow(d, int(wolf["id"]), true) == "", "sending it twice changes nothing")
	ok(GameCreatureAllies.set_follow(d, int(drake["id"]), true) != "", "a second goes too")
	ok(GameCreatureAllies.follow_why(d, int(bear["id"])) == GameCreatureAllies.text("full", {"cap": 2}), "a third is one too many (max_following 2)")
	ok(GameCreatureAllies.set_follow(d, int(bear["id"]), true) == "" and not bear.has("follows"), "so it stays")
	ok(GameCreatureAllies.following(d).size() == 2, "two follow")
	ok(GameCreatureAllies.set_follow(d, int(drake["id"]), false) == GameCreatureAllies.text("left", {"name": "Ember"}) and not drake.has("follows"), "one is kept at home again (the key is gone)")
	ok(GameCreatureAllies.set_follow(d, int(bear["id"]), true) != "", "and the place is free again")
	# carrying the heir or a companion, unhappy, away in another realm
	bear["mounted"] = true
	ok(GameCreatureAllies.why_not(d, bear) == GameCreatureAllies.text("ridden", {"name": "Fen"}), "a mount the heir rides does not fight")
	ok(GameCreatureAllies.fighters(d).size() == 1 and int(GameCreatureAllies.fighters(d)[0]["id"]) == int(wolf["id"]), "only the wolf would join a fight now")
	ok(GameCreatureAllies.status_line(d, bear).begins_with(GameCreatureAllies.text("stays", {"why": ""})), "the tab says why it stays home")
	bear.erase("mounted")
	wolf["mood"] = 10
	ok(GameCreatureAllies.why_not(d, wolf) == GameCreatureAllies.text("unhappy", {"name": "Ash"}), "an unhappy creature will not go")
	wolf["mood"] = 80
	wolf["in_realm"] = "verdant"
	ok(GameCreatureAllies.why_not(d, wolf) == GameCreatureAllies.text("away", {"name": "Ash"}), "nor one kept in another realm")
	wolf.erase("in_realm")
	ok(GameCreatureAllies.fighters(d).size() == 2, "both join again")
	d.start_hunt("hunt")
	ok(GameCreatureAllies.follow_why(d, int(drake["id"])) == GameCreatureAllies.text("in_fight"), "nothing is changed in the middle of a fight")
	d.battle = null
	d.state = "succession"
	ok(GameCreatureAllies.follow_why(d, int(drake["id"])) == GameCreatureAllies.text("not_in_life"), "nor with nobody to lead")


func test_body() -> void:
	var d := _dyn()
	var wolf := _kept(d, "wolf", "Ash")
	var old := _kept(d, "wolf", "Grey", "elder")
	var drake := _kept(d, "drake", "Ember")
	var w := GameCreatureAllies.unit(d, wolf)
	var g := GameCreatureAllies.unit(d, old)
	var k := GameCreatureAllies.unit(d, drake)
	ok(w.name == "Ash" and int(w.get_meta("creature")) == int(wolf["id"]) and str(w.get_meta("species")) == "wolf", "the body carries its name, roster id and kind")
	ok(w.level == d.heir.level and w.hp == w.max_hp(), "it fights at the heir's level, unhurt")
	ok(g.attack_power() < w.attack_power() and g.max_hp() < w.max_hp(), "an elder is weaker than an adult of its kind")
	ok(k.attack_power() > w.attack_power() and k.defense() > w.defense(), "a drake hits harder and is tougher than a wolf (its own data)")
	var hire := GameParty.build_unit("bren_cask", d.heir.level, d.gen)
	ok(w.max_hp() < d.heir.max_hp() and w.attack_power() < hire.attack_power() * 1.6, "a wolf is no match for the heir and not far beyond a hireling")
	var share := float(w.max_hp()) / float(GameCreatureAllies._plain(d.gen, d.heir.level).max_hp())
	var want := float(GameCreatureAllies.setting("power")) * float(GameCreatureAllies.shape_of("wolf")["hp"])
	ok(absf(share - want) < 0.03, "its health is power times its shape of an untrained body's (%.3f vs %.3f)" % [share, want])


func test_joining() -> void:
	var d := _dyn()
	_hire(d, "bren_cask")
	var wolf := _kept(d, "wolf", "Ash")
	var b0 := _dyn().start_encounter(["wolf", "wolf"], "", 1.0, [12, 12])
	GameCreatureAllies.set_follow(d, int(wolf["id"]), true)
	var b := d.start_encounter(["wolf", "wolf"], "", 1.0, [12, 12])   # the open world's contact
	ok(b.allies.size() == 2, "the companion and the wolf fight")
	ok(b.allies[0].has_meta("companion") and GameCreatureAllies.is_creature(b.allies[1]), "the creature comes after the companions")
	ok(b.allies[1].spells.is_empty() and b.allies[1].equipped_feats.is_empty(), "it knows no spells and readies no feats")
	var want := 1.0 + float(GameData.bal("companion_foe_hp")) + float(GameCreatureAllies.setting("foe_hp"))
	ok(is_equal_approx(b.foe_hp_mult, want), "foes are tougher by companion_foe_hp and the creature's foe_hp (%.2f)" % b.foe_hp_mult)
	ok(b0.foe_hp_mult == 1.0, "(with no party they are not)")
	d.battle = null
	var h := d.start_hunt("hunt")
	ok(h.allies.any(func(a): return GameCreatureAllies.is_creature(a)), "it joins a hunt too")
	d.battle = null
	d.party.dismiss(d, "bren_cask")
	var lone := d.start_hunt("hunt")
	ok(lone.allies.size() == 1 and GameCreatureAllies.is_creature(lone.allies[0]), "and fights beside a heir with no companions")
	d.battle = null
	wolf["rest_until"] = d.world.year + 1.0
	ok(d.start_hunt("hunt").allies.is_empty(), "a resting creature sits a fight out")


func test_acting() -> void:
	var d := _dyn()
	var wolf := _kept(d, "wolf", "Ash")
	GameCreatureAllies.set_follow(d, int(wolf["id"]), true)
	var b := d.start_encounter(["wolf", "harpy", "ogre"], "", 1.0, [10, 10, 10])
	var plan := GameCreatureAllies.choose(b, 0)
	ok(str(plan["act"]) == "attack" and int(plan["target"]) == b.press_target("auto"), "a pack creature strikes the party's target")
	b.focus = 2
	ok(int(GameCreatureAllies.choose(b, 0)["target"]) == 2, "it follows the heir's focus")
	b.allies[0].set_meta("species", "drake")
	var threat := 0
	for i in b.living_enemies():
		if b.foe_threat(i) > b.foe_threat(threat):
			threat = i
	ok(int(GameCreatureAllies.choose(b, 0)["target"]) == threat, "a guard goes for the most dangerous foe")
	ok(str(GameCreatureAllies.choose(b, 0)["element"]) == str(GameCombat.creature_def("drake").get("element", "")), "with its own element")
	b.allies[0].set_meta("species", "void_stalker")   # (predator, ambusher: a hunter)
	b.enemies[1]["hp"] = 1
	ok(int(GameCreatureAllies.choose(b, 0)["target"]) == 1, "a hunter goes for the weakest")
	b.pin = 2
	ok(int(GameCreatureAllies.choose(b, 0)["target"]) == 2, "the party's focus comes first for every style")
	b.pin = -1
	b.allies[0].set_meta("species", "harpy")
	b.allies[0].hp = 1
	ok(str(GameCreatureAllies.choose(b, 0)["act"]) == "defend", "a timid creature braces when badly hurt")
	b.allies[0].set_meta("species", "wolf")
	b.allies[0].hp = b.allies[0].max_hp()
	# it acts at its turn, on the fight's dice
	var turns := 0
	var struck := false
	while not b.is_over() and turns < 30:
		b.attack(b.first_target())
		for ev in b.events:
			if str(ev.get("type")) == "damage" and str(ev.get("side")) == "enemy" and int(ev.get("by", -1)) == 0:
				struck = true
		turns += 1
	ok(struck, "the wolf lands blows of its own")
	ok(b.log.any(func(l): return str(l).contains("Ash")), "the log names it")


## How often the foes of a heir of `cls`, with a hireling and `creatures` wolves standing, swing at the heir (of `n` picks),
## and where the dice stand after.
func _picks(cls: String, creatures: int, n: int, fallen: int = 0) -> Array:
	var d := GameDynasty.new_game(7, "Tess", cls, "faetouched", "human")
	_hire(d, "bren_cask")
	for i in creatures:
		GameCreatureAllies.set_follow(d, int(_kept(d, "wolf", "Wolf %d" % i)["id"]), true)
	var b := d.start_encounter(["wolf", "wolf"], "", 1.0, [12, 12])
	for i in fallen:
		b.allies[1 + i].hp = 0
	b.rng.seed = 99
	var at := 0
	for i in n:
		if b._enemy_target() == -1:
			at += 1
	return [float(at) / n, b.rng.state]


## `draws`: a mage's creatures stand before it, each standing one taking its share of the foes' blows off the heir. Nobody else's
## fight changes, nor a mage's with hirelings only, nor once the creatures have fallen.
func test_draws() -> void:
	var plain := float(GameData.bal("companion_heir_target_chance"))
	var off := GameCreatureAllies.draws("mage")
	ok(off > 0.0 and GameCreatureAllies.draws("warrior") == 0.0, "a mage's creatures draw blows off it, a warrior's draw as any ally")
	for row in [["mage", 0, 0, plain], ["mage", 1, 0, plain - off], ["mage", 2, 0, plain - 2.0 * off], ["mage", 2, 1, plain - off], ["mage", 2, 2, plain],
			["warrior", 2, 0, plain], ["necromancer", 2, 0, plain]]:
		var got: float = _picks(row[0], row[1], 4000, row[2])[0]
		ok(absf(got - float(row[3])) < 0.03, "%s with %d creatures (%d fallen): %.3f of the blows are aimed at the heir, for %.3f" % [row[0], row[1], row[2], got, row[3]])
	# with no creature standing the rule draws no die and moves no blow
	var keep := GameCreatureAllies._cache.duplicate(true)
	var with_rule := [_picks("mage", 0, 200), _picks("warrior", 2, 200)]
	GameCreatureAllies._cache["settings"]["draws"] = {}
	ok(with_rule == [_picks("mage", 0, 200), _picks("warrior", 2, 200)], "without it, a mage with hirelings and a warrior with creatures are struck just the same")
	GameCreatureAllies._cache = keep


func test_round() -> void:
	var d := _dyn()
	_hire(d, "bren_cask")
	var wolf := _kept(d, "wolf", "Ash")
	GameCreatureAllies.set_follow(d, int(wolf["id"]), true)
	d.start_hunt("hunt")
	d.auto_party["companion_default"] = false
	var r := d.battle_round()
	ok(r.beast(1) and not r.beast(0) and not r.beast(-1), "the round knows the creature")
	ok(bool(r.auto[1]), "it is always on Auto")
	r.set_auto(1, false)
	ok(bool(r.auto[1]), "and stays so")
	ok(r.check(1, {"act": "attack", "target": "enemy:0"}) == GameCreatureAllies.text("own_mind", {"name": "Ash"}), "it takes no command")
	ok(r.queue(1, {"act": "defend"}) != "" and not r.entries.has(1), "nothing is queued for it")
	ok(r.manual_count() == 2, "only the heir and the companion are asked")
	var rows := GamePartyOrders.rows(r)
	ok(rows.size() == 2 and not rows.any(func(x): return int(x["by"]) == 1), "the order buttons have no row for it")
	GamePartyOrders.set_all_auto(r, false)
	ok(bool(r.auto[1]), "all-auto off leaves it on Auto")
	r.queue(-1, {"act": "attack", "target": "enemy:0"})
	r.queue(0, {"act": "defend"})
	ok(r.ready(), "the round is ready without it")
	var log_from := d.battle.log.size()
	r.resolve()
	ok(d.battle.log.slice(log_from).any(func(l): return str(l).contains("Ash")) or d.battle.is_over(), "it acted in the round on its own")


func test_falling() -> void:
	var d := _dyn()
	var wolf := _kept(d, "wolf", "Ash")
	GameCreatureAllies.set_follow(d, int(wolf["id"]), true)
	var b := d.start_hunt("hunt")
	b._lose_hp("ally:0", 99999)
	ok(b.allies[0].hp == 0 and b.conscious_allies().is_empty(), "the wolf is knocked out")
	ok(b.events.any(func(ev): return str(ev.get("type")) == "ko" and int(ev.get("ally", -1)) == 0), "with the companions' own knock-out event")
	ok(b.foe_hp_mult == 1.0, "the foes lose its share at once")
	for e in b.enemies:
		e["hp"] = 0
	b.result = "victory"
	var msgs := d.finish_battle()
	var year := d.world.year
	ok(msgs.has(GameCreatureAllies.text("falls", {"name": "Ash", "years": GameRanch.years_text(float(GameCreatureAllies.setting("rest_years")))})), "it is told the creature is hurt")
	ok(d.roster.has(wolf), "it is not killed")
	ok(is_equal_approx(float(wolf["rest_until"]), year + float(GameCreatureAllies.setting("rest_years"))), "it rests rest_years from the end of the fight (its own years passed)")
	ok(bool(wolf.get("follows", false)), "and still follows")
	ok(GameCreatureAllies.resting(d, wolf) and GameCreatureAllies.fighters(d).is_empty(), "it sits out fights while it rests")
	ok(GameCreatureAllies.status_line(d, wolf).begins_with("Hurt in a fight"), "the tab says so")
	d.pass_time(float(GameCreatureAllies.setting("rest_years")))
	ok(not GameCreatureAllies.resting(d, wolf) and GameCreatureAllies.fighters(d).size() == 1, "once rested it fights again")
	var b2 := d.start_hunt("hunt")
	ok(b2.allies.size() == 1 and b2.allies[0].hp == b2.allies[0].max_hp(), "whole")
	# a creature that stood is whole for the next fight and is not marked
	b2.allies[0].hp = 3
	for e in b2.enemies:
		e["hp"] = 0
	b2.result = "victory"
	var until := float(wolf["rest_until"])
	d.finish_battle()
	ok(float(wolf["rest_until"]) == until, "a creature still standing is not hurt")


func test_saving() -> void:
	var d := _dyn()
	_hire(d, "bren_cask")
	var wolf := _kept(d, "wolf", "Ash")
	var drake := _kept(d, "drake", "Ember")
	GameCreatureAllies.set_follow(d, int(wolf["id"]), true)
	drake["follows"] = true
	drake["rest_until"] = d.world.year + 1.5
	var back := GameDynasty.from_dict(JSON.parse_string(JSON.stringify(d.to_dict())))
	var w2 := GameRanch.find(back, int(wolf["id"]))
	var d2 := GameRanch.find(back, int(drake["id"]))
	ok(w2.get("follows") == true and not w2.has("rest_until"), "a follower loads following")
	ok(d2.get("follows") == true and is_equal_approx(float(d2["rest_until"]), float(drake["rest_until"])), "and a resting one resting")
	ok(not GameRanch.find(back, int(wolf["id"])).has("rest_until"), "nothing is written that was not set")
	# a fight saved in the middle, with the creature hurt
	var b := d.start_encounter(["wolf", "wolf"], "", 1.0, [12, 12])
	b.allies[1].hp = 5
	b.attack(0)
	var saved := d.to_save()
	var ld := GameDynasty.from_dict(JSON.parse_string(JSON.stringify(saved)))
	ok(ld.battle != null and ld.battle.allies.size() == 2, "the fight loads with the creature in it")
	ok(GameCreatureAllies.is_creature(ld.battle.allies[1]) and int(ld.battle.allies[1].get_meta("creature")) == int(wolf["id"]), "the same creature")
	ok(ld.battle.allies[1].hp == b.allies[1].hp, "with its wounds")
	ok(ld.battle.foe_hp_mult == b.foe_hp_mult, "the foes' toughness is kept")
	ok(ld.rng.state == d.rng.state, "and the dice")
	# both play on alike
	for x in [d, ld]:
		var n := 0
		while not x.battle.is_over() and n < 40:
			x.battle.attack(x.battle.first_target())
			n += 1
	ok(d.battle.log == ld.battle.log and d.rng.state == ld.rng.state, "the loaded fight plays on exactly as the one saved")
	# a creature gone from the roster: the fight is not loaded (as for a companion gone from the party)
	var gone: Dictionary = JSON.parse_string(JSON.stringify(saved))
	var roster: Array = gone["roster"]
	gone["roster"] = roster.filter(func(e): return int(e["id"]) != int(wolf["id"]))
	ok(GameDynasty.from_dict(gone).battle == null, "a save whose creature is gone loads without the fight")


func test_old_saves() -> void:
	var d := _dyn()
	_kept(d, "wolf", "Ash")
	var dict := d.to_dict()
	var roster: Array = dict["roster"]
	ok(not (roster[0] as Dictionary).has("follows"), "a creature never sent along writes no follows")
	var back := GameDynasty.from_dict(JSON.parse_string(JSON.stringify(dict)))
	ok(GameCreatureAllies.following(back).is_empty(), "an old save has nobody following")
	var bad: Dictionary = JSON.parse_string(JSON.stringify(dict))
	bad["roster"][0]["follows"] = "yes"
	bad["roster"][0]["rest_until"] = "soon"
	var b2 := GameDynasty.from_dict(bad)
	ok(not b2.roster[0].has("follows") and not b2.roster[0].has("rest_until"), "bad values load as not set")
	# a fight saved before creatures fought (its allies have no creature key) loads as before
	var e := _dyn()
	_hire(e, "bren_cask")
	e.start_hunt("hunt")
	var ld := GameDynasty.from_dict(JSON.parse_string(JSON.stringify(e.to_save())))
	ok(ld.battle != null and ld.battle.allies.size() == 1 and not GameCreatureAllies.is_creature(ld.battle.allies[0]), "an older fight with a companion loads")
	ok(not (e.battle.to_dict()["allies"][0] as Dictionary).has("creature"), "a companion is saved as it always was")


## A house that keeps grown creatures but sends none along fights exactly as one with no creatures: same foes, same dice,
## same log, same end.
func test_no_followers_unchanged() -> void:
	var a := _dyn(41)
	var b := _dyn(41)
	_kept(b, "wolf", "Ash")
	_kept(b, "drake", "Ember")
	_hire(a, "bren_cask")
	_hire(b, "bren_cask")
	ok(a.rng.state == b.rng.state, "the dice start alike")
	var fa := a.start_hunt("hunt")
	var fb := b.start_hunt("hunt")
	ok(fb.allies.size() == 1, "nobody but the companion joins")
	ok(var_to_str(fa.enemies) == var_to_str(fb.enemies) and fa.foe_hp_mult == fb.foe_hp_mult, "the same foes, as tough")
	for x in [a, b]:
		var n := 0
		while not x.battle.is_over() and n < 60:
			x.battle.attack(x.battle.first_target())
			n += 1
	ok(fa.log == fb.log and a.rng.state == b.rng.state, "the same fight, blow for blow")
	ok(var_to_str(fa.to_dict()) == var_to_str(fb.to_dict()), "saved alike")
	a.finish_battle()
	b.finish_battle()
	ok(a.heir.hp == b.heir.hp and a.rng.state == b.rng.state, "and the same end")


## With a creature along, the same seed and the same blows give the same fight.
func test_follower_deterministic() -> void:
	var runs: Array = []
	for k in 2:
		var d := _dyn(55)
		var wolf := _kept(d, "wolf", "Ash")
		GameCreatureAllies.set_follow(d, int(wolf["id"]), true)
		d.start_hunt("hunt")
		var n := 0
		while not d.battle.is_over() and n < 60:
			d.battle.attack(d.battle.first_target())
			n += 1
		runs.append([d.battle.log.duplicate(), d.rng.state, d.battle.result])
	ok(runs[0][0] == runs[1][0] and runs[0][1] == runs[1][1] and runs[0][2] == runs[1][2], "the same seed gives the same fight with a creature along")


# ---------------------------------------------------------------- levels

func test_levels() -> void:
	var d := _dyn(61)
	var wolf := _kept(d, "wolf", "Ash")
	GameCreatureAllies.set_follow(d, int(wolf["id"]), true)
	var step := int(GameCreatureAllies.setting("xp_per_level"))
	ok(GameCreatureAllies.level_of(wolf) == 1 and not wolf.has("ally_xp"), "a creature that never fought is at level 1 and carries nothing")
	var u1 := GameCreatureAllies.unit(d, wolf)
	ok(int(u1.get_meta("ally_level")) == 1 and GameCreatureAllies.growth_mult(1) == 1.0, "its body at level 1 is exactly as before")
	var before_atk := u1.attack_power()
	# a won fight
	var b := d.start_hunt("hunt")
	for e in b.enemies:
		e["hp"] = 0
	b.result = "victory"
	d.finish_battle()
	ok(int(wolf["ally_xp"]) == int(GameCreatureAllies.setting("xp_win")), "a won fight earns xp_win")
	# a fight that is not won earns xp_other (it joined, and fought)
	var b2 := d.start_hunt("hunt")
	b2.result = "fled"
	d.finish_battle()
	ok(int(wolf["ally_xp"]) == int(GameCreatureAllies.setting("xp_win")) + int(GameCreatureAllies.setting("xp_other")), "one not won earns xp_other")
	# the level steps up and the power with it, told once
	wolf["ally_xp"] = step - 1
	var b3 := d.start_hunt("hunt")
	for e in b3.enemies:
		e["hp"] = 0
	b3.result = "victory"
	var msgs := d.finish_battle()
	ok(GameCreatureAllies.level_of(wolf) == 2 and msgs.has(GameCreatureAllies.text("grows", {"name": "Ash", "n": 2})), "enough xp is the next level, and it is told")
	var u2 := GameCreatureAllies.unit(d, wolf)
	ok(int(u2.get_meta("ally_level")) == 2 and u2.attack_power() > before_atk and u2.max_hp() > u1.max_hp(), "a higher level is a stronger body")
	ok(is_equal_approx(GameCreatureAllies.growth_mult(2), 1.0 + float(GameCreatureAllies.setting("growth"))), "by the data's growth")
	# the cap
	wolf["ally_xp"] = GameCreatureAllies.xp_cap() - 1
	var b4 := d.start_hunt("hunt")
	for e in b4.enemies:
		e["hp"] = 0
	b4.result = "victory"
	d.finish_battle()
	ok(GameCreatureAllies.level_of(wolf) == GameCreatureAllies.max_level() and int(wolf["ally_xp"]) == GameCreatureAllies.xp_cap(), "experience stops at the top level")
	ok(GameCreatureAllies.level_text(wolf) == GameCreatureAllies.text("level_top", {"n": GameCreatureAllies.max_level()}), "and the chronicle says so")
	# a creature at home earns nothing
	var home := _kept(d, "drake", "Ember")
	var b5 := d.start_hunt("hunt")
	for e in b5.enemies:
		e["hp"] = 0
	b5.result = "victory"
	d.finish_battle()
	ok(not home.has("ally_xp"), "a creature left at home earns nothing")
	# the data is held to sense
	var keep := GameCreatureAllies._cache.duplicate(true)
	GameCreatureAllies._cache["settings"]["growth"] = 5.0
	ok(not GameCreatureAllies.validate().is_empty(), "a growth that makes the top level too strong is refused")
	GameCreatureAllies._cache = keep.duplicate(true)
	GameCreatureAllies._cache["settings"]["xp_per_level"] = 0
	ok(not GameCreatureAllies.validate().is_empty(), "a level that costs nothing is refused")
	GameCreatureAllies._cache = keep.duplicate(true)
	GameCreatureAllies._cache["settings"]["xp_other"] = 9
	ok(not GameCreatureAllies.validate().is_empty(), "a fight lost earning more than one won is refused")
	GameCreatureAllies._cache = keep
	ok(GameCreatureAllies.validate().is_empty(), "(the data is whole again)")


func test_level_saves() -> void:
	var d := _dyn(62)
	var wolf := _kept(d, "wolf", "Ash")
	var pup := _kept(d, "drake", "Ember")
	GameCreatureAllies.set_follow(d, int(wolf["id"]), true)
	ok(not (d.to_dict()["roster"][0] as Dictionary).has("ally_xp"), "a creature with no fights writes no ally_xp")
	wolf["ally_xp"] = 9
	GameCreatureAllies.set_order(d, int(wolf["id"]), "guard")
	var back := GameDynasty.from_dict(JSON.parse_string(JSON.stringify(d.to_dict())))
	var w2 := GameRanch.find(back, int(wolf["id"]))
	ok(int(w2.get("ally_xp", 0)) == 9 and GameCreatureAllies.level_of(w2) == GameCreatureAllies.level_of(wolf), "xp comes back, and the level with it")
	ok(str(w2.get("order", "")) == "guard", "so does its order")
	ok(not GameRanch.find(back, int(pup["id"])).has("ally_xp") and not GameRanch.find(back, int(pup["id"])).has("order"), "nothing is written for one that has none")
	for bad in ["many", -4, 1.0e30, null, [3], {"a": 1}, true]:
		var dict: Dictionary = JSON.parse_string(JSON.stringify(d.to_dict()))
		dict["roster"][0]["ally_xp"] = bad
		dict["roster"][0]["order"] = bad
		var b2 := GameDynasty.from_dict(dict)
		var e2 := GameRanch.find(b2, int(wolf["id"]))
		ok(GameCreatureAllies.xp_of(e2) <= GameCreatureAllies.xp_cap() and GameCreatureAllies.order_of(e2) == "" and not e2.has("order"), "a bad saved value (%s) loads as none" % str(bad))
	var big: Dictionary = JSON.parse_string(JSON.stringify(d.to_dict()))
	big["roster"][0]["ally_xp"] = 99999
	ok(GameCreatureAllies.xp_of(GameRanch.find(GameDynasty.from_dict(big), int(wolf["id"]))) == GameCreatureAllies.xp_cap(), "a huge value is held to the cap")
	var unk: Dictionary = JSON.parse_string(JSON.stringify(d.to_dict()))
	unk["roster"][0]["order"] = "auto"
	ok(not GameRanch.find(GameDynasty.from_dict(unk), int(wolf["id"])).has("order"), "an Auto order is not an order: it loads as none")
	# a fight saved in the middle keeps the creature's level and order
	var b := d.start_encounter(["wolf", "wolf"], "", 1.0, [12, 12])
	ok(int(b.allies[0].get_meta("ally_level")) == GameCreatureAllies.level_of(wolf) and str(b.allies[0].get_meta("order")) == "guard", "the fight's body carries level and order")
	var ld := GameDynasty.from_dict(JSON.parse_string(JSON.stringify(d.to_save())))
	ok(ld.battle != null and int(ld.battle.allies[0].get_meta("ally_level")) == GameCreatureAllies.level_of(wolf) and str(ld.battle.allies[0].get_meta("order")) == "guard", "a saved fight loads it with the same")
	ok(ld.battle.allies[0].max_hp() == b.allies[0].max_hp(), "and the same body")


# ---------------------------------------------------------------- orders

func test_orders() -> void:
	var d := _dyn(63)
	var wolf := _kept(d, "wolf", "Ash")
	var home := _kept(d, "drake", "Ember")
	ok(GameCreatureAllies.set_order(d, int(home["id"]), "attack") == "" and not home.has("order"), "a creature that is not sent along takes no order")
	GameCreatureAllies.set_follow(d, int(wolf["id"]), true)
	ok(GameCreatureAllies.set_order(d, int(wolf["id"]), "auto") == "" and not wolf.has("order"), "there is no Auto order")
	ok(GameCreatureAllies.set_order(d, int(wolf["id"]), "hold") == GameCreatureAllies.text("order_set", {"name": "Ash", "order": "Hold back"}), "an order is given and told")
	ok(GameCreatureAllies.set_order(d, int(wolf["id"]), "hold") == "", "the same order again changes nothing")
	ok(GameCreatureAllies.set_order(d, int(wolf["id"]), "") != "" and not wolf.has("order"), "an empty order gives it back to its own nature, writing nothing")
	ok(GameCreatureAllies.status_line(d, wolf).contains("hunts with the party"), "the tab says how it fights by its nature")
	GameCreatureAllies.set_order(d, int(wolf["id"]), "guard")
	ok(GameCreatureAllies.status_line(d, wolf).contains("guard"), "and by its order once it has one")
	# how each order chooses
	GameCreatureAllies.set_order(d, int(wolf["id"]), "attack")
	var b := d.start_encounter(["wolf", "harpy", "ogre"], "", 1.0, [10, 10, 10])
	ok(str(b.allies[0].get_meta("order")) == "attack", "the fight's body carries the order")
	b.allies[0].hp = 1
	var plan := GameCreatureAllies.choose(b, 0)
	ok(str(plan["act"]) == "attack" and int(plan["target"]) == b.press_target("auto"), "attack: the party's focus, and never brace, however hurt")
	GameCreatureAllies.set_order(d, int(wolf["id"]), "guard")   # live, in the fight that is going on
	ok(str(b.allies[0].get_meta("order")) == "guard", "an order given mid-fight reaches the creature in it")
	var threat := 0
	for i in b.living_enemies():
		if b.foe_threat(i) > b.foe_threat(threat):
			threat = i
	b.allies[0].hp = b.allies[0].max_hp()
	ok(int(GameCreatureAllies.choose(b, 0)["target"]) == threat, "guard: the most dangerous foe")
	b.allies[0].hp = int(float(b.allies[0].max_hp()) * 0.4)
	ok(str(GameCreatureAllies.choose(b, 0)["act"]) == "defend", "guard braces under half health")
	GameCreatureAllies.set_order(d, int(wolf["id"]), "hold")
	b.enemies[1]["hp"] = 1
	b.allies[0].hp = int(float(b.allies[0].max_hp()) * 0.7)
	ok(str(GameCreatureAllies.choose(b, 0)["act"]) == "defend", "hold back braces under three quarters health")
	b.allies[0].hp = b.allies[0].max_hp()
	ok(int(GameCreatureAllies.choose(b, 0)["target"]) == 1, "and otherwise picks off the weakest")
	GameCreatureAllies.set_order(d, int(wolf["id"]), "")
	b.allies[0].set_meta("species", "harpy")
	b.allies[0].hp = 1
	ok(str(GameCreatureAllies.choose(b, 0)["act"]) == "defend", "with no order it is its kind's own nature again (a harpy is timid)")
	# the round's own rules stand: no command, no Auto switch, and no row among the companions'
	var e := _dyn(64)
	_hire(e, "bren_cask")
	var ew := _kept(e, "wolf", "Ash")
	GameCreatureAllies.set_follow(e, int(ew["id"]), true)
	e.start_hunt("hunt")
	var r := e.battle_round()
	var brows := GamePartyOrders.beast_rows(r)
	ok(brows.size() == 1 and int(brows[0]["by"]) == 1 and brows[0]["kinds"] == ["attack", "defend", "hold"] and bool(brows[0]["beast"]), "a creature has one row: Attack, Defend and Hold")
	ok(not GamePartyOrders.rows(r).any(func(x): return int(x["by"]) == 1) and GamePartyOrders.KINDS.has("auto") and not (brows[0]["kinds"] as Array).has("auto") and not (brows[0]["kinds"] as Array).has("skill"), "none of it an Auto or a Skill button, and no row among the companions'")
	ok(GamePartyOrders.give_beast(e, r, 1, "defend") == "" and GameCreatureAllies.order_of(ew) == "guard", "Defend is the guard order")
	ok(GamePartyOrders.beast_rows(r)[0]["active"] == "defend", "and is lit")
	ok(GamePartyOrders.give_beast(e, r, 1, "defend") == "" and GameCreatureAllies.order_of(ew) == "", "a tap on the lit one is its own way again")
	ok(GamePartyOrders.give_beast(e, r, 1, "auto") != "" and GamePartyOrders.give_beast(e, r, 1, "skill") != "" and GamePartyOrders.give_beast(e, r, 0, "attack") != "", "Auto and Skill are refused, and so is a companion")
	ok(bool(r.auto[1]) and r.check(1, {"act": "attack", "target": "enemy:0"}) != "" and not r.entries.has(1), "it still takes no command and stays on Auto")
	GamePartyOrders.give_beast(e, r, 1, "hold")
	ok(str(r.view()["members"][2]["order"]) == "hold", "the round's view tells the order (the chip shows it)")
	# an order is not a die: the same orders give the same fight
	var logs: Array = []
	for k in 2:
		var f := _dyn(65)
		var fw := _kept(f, "wolf", "Ash")
		GameCreatureAllies.set_follow(f, int(fw["id"]), true)
		GameCreatureAllies.set_order(f, int(fw["id"]), "attack")
		f.start_hunt("hunt")
		var n := 0
		while not f.battle.is_over() and n < 60:
			f.battle.attack(f.battle.first_target())
			n += 1
		logs.append([f.battle.log.duplicate(), f.rng.state])
	ok(logs[0] == logs[1], "the same order gives the same fight")


func test_screens() -> void:
	root.size = Vector2i(1280, 720)
	await _frames(2)
	TouchHint.finger = false
	var app: Node = GameApp.new()
	root.add_child(app)
	await _frames(2)
	app.new_game("Tess", "warrior", "faetouched", 77, "human")
	var d: GameDynasty = app.dynasty
	d.pending_event = {}
	d.heir.level = 12
	d.heir.gold = 10000
	var wolf := _kept(d, "wolf", "Ash")
	var pup := GameRoster.add(d, "wolf", "Pip")
	var cp := ChroniclePanel.new()
	cp.dynasty = d
	cp.on_change = func(): pass
	app.current.add_child(cp)
	await _frames(3)
	var btn := cp.find_child("Follow_%d" % int(wolf["id"]), true, false) as Button
	ok(btn != null and not btn.disabled and btn.text == GameCreatureAllies.text("follow_on"), "the Creatures tab offers to take the wolf into fights")
	ok(cp.find_child("Follow_%d" % int(pup["id"]), true, false) == null, "a pup is offered nothing")
	ok(cp.find_child("Going", true, false) != null, "the tab says how many go")
	btn.pressed.emit()
	await _frames(2)
	ok(bool(wolf.get("follows", false)), "the button sends it along")
	var btn2 := cp.find_child("Follow_%d" % int(wolf["id"]), true, false) as Button
	ok(btn2 != null and btn2.text == GameCreatureAllies.text("follow_off"), "and turns to Leave at home")
	ok(cp.find_child("Fights_%d" % int(wolf["id"]), true, false) != null, "with a line saying how it fights")
	cp.queue_free()
	await _frames(2)
	_hire(d, "bren_cask")
	d.auto_battle = false
	d.start_hunt("hunt")
	app.show_state()
	await _frames(4)
	var bv: Control = app.current
	ok(bv.get("ally_nodes") != null and (bv.ally_nodes as Array).size() == 2, "the battle screen draws the companion and the creature")
	ok(bv.ally_nodes[1]["pose"] != null, "the creature with its own sprite")
	ok(not bv.ally_nodes[1]["mp"].visible and bv.ally_nodes[0]["mp"].visible, "and no mana bar")
	if bv.orders != null:
		ok(bv.orders.cells.has(0) and (bv.orders.cells[0]["buttons"] as Dictionary).keys() == ["attack", "defend", "skill", "auto"], "the companion's order buttons are as ever")
		ok(bv.orders.cells.has(1) and (bv.orders.cells[1]["buttons"] as Dictionary).keys() == ["attack", "defend", "hold"], "the creature's are Attack, Defend and Hold: no Skill, no Auto")
		bv.orders.cells[1]["buttons"]["attack"].pressed.emit()
		await _frames(2)
		ok(GameCreatureAllies.order_of(wolf) == "attack" and d.battle.allies[1].get_meta("order") == "attack", "a tap gives it a standing order, saved on its entry and live in the fight")
		ok(bool(bv.orders.cells[1]["buttons"]["attack"].get_meta("lit")), "and the button shows it lit")
		ok(not bv.cmd_round.entries.has(1) and bool(bv.cmd_round.auto[1]), "(nothing is queued for it, and it stays on Auto)")
		bv.orders.cells[1]["buttons"]["attack"].pressed.emit()
		await _frames(2)
		ok(GameCreatureAllies.order_of(wolf) == "" and not wolf.has("order"), "a tap on the lit one gives it back to its own nature")
		ok(str(bv.ally_nodes[1]["info"].text).begins_with("Lv1"), "the battle screen shows the creature's own level, not the heir's")
	app.queue_free()
	await _frames(2)
