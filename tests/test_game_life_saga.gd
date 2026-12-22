## A life's course, the house's saga, elemental surfaces and Legacy Arts (roadmap items 81-99). Each starts from a choice on a screen,
## rolls on keyed dice, saves only when set and loads clean from old or damaged saves; the autopilot never meets any of it (in a new house its heirs do grieve a
## death, GameKin.FAMILY_GEN, and nothing else), and a fight
## without a surface multiplies by exactly 1.
## Run: godot --headless --path . -s res://tests/test_game_life_saga.gd
extends SceneTree

const LifePanel := preload("res://ui/play/life_panel.gd")
const SagaPanel := preload("res://ui/play/saga_panel.gd")
const DeathPanel := preload("res://ui/play/death_panel.gd")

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
	GameDynasty.save_path = "user://test_life_saga.json"
	for v in [GameLife.validate(), GameSaga.validate(), GameSurfaces.validate()]:
		ok(v.is_empty(), "the data validates: %s" % str(v))
	test_injuries_and_strain()
	test_ambition()
	test_hobby_and_mentor()
	test_step_down()
	test_last_words()
	test_nemesis()
	test_long_blade()
	test_stolen_heirloom()
	test_prophecy()
	test_ruins()
	test_towns_plague_offices()
	test_war()
	test_god()
	test_surfaces()
	test_arts()
	test_save()
	test_autopilot_untouched()
	await test_panels()
	print("life and saga tests: %d checks, %d failures" % [checks, fails])
	quit(1 if fails > 0 else 0)


func _house(seed_value: int = 21) -> GameDynasty:
	var d := GameDynasty.new_game(seed_value, "Tess", "warrior", "faetouched", "human")
	d.pending_event = {}
	d.heir.gold = 2000
	return d


func _life_set(key: String, v: Variant) -> void:
	GameLife.data()["settings"][key] = v


func _saga_set(key: String, v: Variant) -> void:
	GameSaga.data()["settings"][key] = v


func test_injuries_and_strain() -> void:
	var d := _house()
	var str0 := d.heir.stat("str")
	d.heir.hp = 1
	_life_set("injury_chance", 1.0)
	var told := GameLife.after_battle(d, "victory")
	ok(not d.heir.life.get("injuries", []).is_empty() and not told.is_empty(), "a hard win leaves an injury: %s" % str(told))
	ok(float(d.heir.life.get("strain", 0)) > 0.0, "and strain")
	d.heir.life = {"injuries": ["lost_hand"]}
	ok(d.heir.stat("str") < str0, "a lost hand weakens STR (%f < %f)" % [d.heir.stat("str"), str0])
	d.heir.life = {"strain": 90.0}
	ok(d.heir.stat("agi") < GameHeir.new().stat("agi") * 10.0 and GameLife.stat_mult(d.heir, "agi") < 1.0, "strain near breaking weakens every stat")
	d.heir.life = {}
	ok(is_equal_approx(GameLife.stat_mult(d.heir, "str"), 1.0) and is_equal_approx(d.heir.stat("str"), str0), "no injury, no strain: exactly as before")
	d.heir.life = {"injuries": ["bad_knee"], "strain": 40.0}
	d.world.visit("hearthmere")
	ok(GameLife.treat(d, "bad_knee")["ok"] and not d.heir.life.has("injuries"), "the temple treats a knee")
	ok(not GameLife.treat(d, "lost_eye")["ok"], "but not a lost eye")
	ok(GameLife.counsel(d)["ok"] and float(d.heir.life.get("strain", 0.0)) < 40.0, "and counsels strain away")
	d.heir.life = {"strain": 10.0}
	d.pass_time(2.0)
	ok(not d.heir.life.has("strain") or float(d.heir.life["strain"]) < 10.0, "strain eases with the years")
	GameLife._cache = {}


func test_ambition() -> void:
	var d := _house()
	var a := GameLife.ambition_offer(d)
	ok(a == GameLife.ambition_offer(d), "the ambition is a pure function of the heir")
	ok(GameLife.take_ambition(d)["ok"] and not GameLife.take_ambition(d)["ok"], "taken up once")
	d.heir.life["ambition"] = {"id": "master", "words": "Reach level 15", "base": 0}
	d.heir.level = 15
	var gold := d.heir.gold
	var msgs: Array = []
	GameLife.on_years(d, 1.0, msgs)
	ok(d.heir.gold > gold and bool(GameLife.ambition_state(d)["done"]), "fulfilled for gold: %s" % str(msgs))
	ok(d.echoes.any(func(e): return str(e["kind"]) == "ambition"), "and an echo")


func test_hobby_and_mentor() -> void:
	var d := _house()
	ok(not GameLife.practise(d)["ok"], "no hobby, nothing to practise")
	ok(GameLife.choose_hobby(d, "brewing")["ok"], "a hobby is taken up")
	var year := d.world.year
	var gold := d.heir.gold
	var pots := d.heir.potions
	for i in 3:
		GameLife.practise(d)
	ok(int(GameLife.hobby(d.heir)["skill"]) == 3 and d.heir.gold > gold and d.heir.potions == pots + 1, "practice earns gold and, brewing, a potion")
	ok(d.world.year > year, "and takes the years")
	var paid := d.heir.gold
	GameLife.choose_hobby(d, "music")
	ok(d.heir.gold == paid - int(GameLife.setting("hobby_change_cost")) and int(GameLife.hobby(d.heir)["skill"]) == 0, "changing costs gold and starts over")
	var m := _house(22)
	m.heir.age = m.heir.family_min_age()
	m.found_family(0)
	ok(GameLife.mentor_error(m, 0) != "", "too young to mentor")
	m.heir.age = m.heir.midlife_age()
	m.heir.level = 10
	var c: GameHeir = m.heir.children[0]
	var before: float = c.training.values().reduce(func(a, b): return a + b, 0.0)
	ok(GameLife.mentor(m, 0)["ok"], "a child is mentored")
	ok(float(c.training.values().reduce(func(a, b): return a + b, 0.0)) > before, "and trains harder")
	for i in 3:
		GameLife.mentor(m, 0)
	ok(int(c.life["mentored"]) == int(GameLife.setting("mentor_max")) and GameLife.mentor_error(m, 0) != "", "up to mentor_max years")


func test_step_down() -> void:
	var d := _house(23)
	d.heir.age = d.heir.midlife_age()
	d.heir.level = 8
	ok(GameLife.step_down(d)["ok"] and d.state == "succession" and d.saga.has("advisor"), "the heir steps down as advisor")
	ok(not d.journal.any(func(l): return str(l).contains(" dies")), "and does not die in the journal")
	d.choose_heir(0)
	var xp := d.heir.xp
	var lv := d.heir.level
	d.pass_time(1.0)
	ok(d.heir.xp != xp or d.heir.level > lv, "the advisor's counsel is XP each year")
	d.saga["advisor"]["years"] = 1
	d.pass_time(1.0)
	ok(not d.saga.has("advisor"), "until the advisor dies")


func test_last_words() -> void:
	for id in ["will", "blessing", "words"]:
		var d := _house(24)
		d.heir.gold = 1000
		d._die("old age")
		ok(GameLife.choose_words(d, id)["ok"] and not GameLife.choose_words(d, "will")["ok"], "%s chosen, once" % id)
		var fate: float = d.candidates[0].fate_value
		var echoes := d.echoes.size()
		d.choose_heir(0)
		match id:
			"will":
				ok(d.journal.any(func(l): return str(l).contains("more gold")), "the will leaves more gold")
			"blessing":
				ok(d.heir.fate_value < fate, "the blessing softens fate")
			"words":
				ok(d.echoes.size() > echoes - 1 and d.echoes.any(func(e): return str(e["key"]) == "words"), "the words are remembered")
		ok(not d.saga.has("last_words"), "and spent")


func test_nemesis() -> void:
	var d := _house(25)
	d.killer_id = "wolf"
	d._die("slain in battle")
	ok(GameSaga.can_name_nemesis(d) and GameSaga.name_nemesis(d)["ok"], "the killer is sworn the nemesis")
	ok(not GameSaga.can_name_nemesis(d), "once")
	d.choose_heir(0)
	d.gen += 2
	ok(GameSaga.nemesis_mult(d) > 1.0, "it grows with the generations")
	ok(GameSaga.face_nemesis(d)["ok"] and d.battle != null and str(d.saga["fight"]["kind"]) == "nemesis", "and can be faced")
	d.battle.result = "defeat"
	d.finish_battle()
	d.state = "life"
	GameSaga.after_battle(d, "defeat")
	ok(int(d.saga["nemesis"]["wins"]) == 1, "a defeat makes it bolder")
	GameSaga.face_nemesis(d)
	d.battle.result = "victory"
	d.finish_battle()
	var gold := d.heir.gold
	GameSaga.after_battle(d, "victory")
	ok(not d.saga.has("nemesis") and d.heir.gold > gold, "slain at last, for gold")
	_saga_set("nemesis_raid_yearly", 1.0)
	d.saga["nemesis"] = {"creature": "wolf", "name": "Wolf the Grim", "since": d.gen, "wins": 0}
	d.heir.gold = 1000
	GameSaga.on_years(d, 1.0, [])
	ok(d.heir.gold < 1000, "a nemesis raids the house")
	GameSaga._cache = {}


func test_long_blade() -> void:
	var d := _house(26)
	ok(GameSaga.start_quest(d)["ok"], "the Long Blade is begun")
	ok(GameSaga.finish_stage(d)["ok"], "stage one: star-iron bought")
	ok(GameSaga.stage_error(d) != "", "the next stage needs another heir")
	d._die("old age")
	d.choose_heir(0)
	ok(GameSaga.stage_error(d) != "", "and a legend slain in this life")
	d.slain_bosses["test_legend"] = d.gen
	ok(GameSaga.finish_stage(d)["ok"], "stage two")
	d._die("old age")
	d.choose_heir(0)
	d.heir.level = 12
	var held := d.heirlooms.size()
	ok(GameSaga.finish_stage(d)["ok"] and d.heirlooms.size() == held + 1, "stage three hangs the blade on the wall")
	ok(GameSaga.quest_line(d) == GameSaga.text("quest_complete"), "and the quest is done")


func test_stolen_heirloom() -> void:
	var d := _house(27)
	d.heirlooms = [{"name": "Old Sword", "boss": "X", "gen": 1}]
	d.saga["god"] = {"id": "maeve", "favor": 60}   # the saga has begun
	_saga_set("theft_yearly", 1.0)
	var msgs: Array = []
	GameSaga.on_years(d, 1.0, msgs)
	ok(d.heirlooms.is_empty() and not GameSaga.stolen(d).is_empty(), "the heirloom is stolen: %s" % str(msgs))
	ok(GameSaga.recover_error(d) != "", "and must be tracked to its place")
	d.world.location = str(GameSaga.stolen(d)["place"])
	ok(GameSaga.recover(d)["ok"] and d.battle != null, "a fight to recover it")
	d.battle.result = "victory"
	d.finish_battle()
	GameSaga.after_battle(d, "victory")
	ok(d.heirlooms.size() == 1 and GameSaga.stolen(d).is_empty(), "and it is back on the wall")
	GameSaga._cache = {}


func test_prophecy() -> void:
	var d := _house(28)
	ok(GameSaga.consult(d)["ok"] and not GameSaga.consult(d)["ok"], "the oracle speaks once")
	d.saga["prophecy"]["id"] = "bed"
	d._die("old age")
	ok(d.echoes.any(func(e): return str(e["kind"]) == "prophecy"), "a prophecy kept is an echo")
	d.choose_heir(0)
	GameSaga.consult(d)
	d.saga["prophecy"]["id"] = "bed"
	d._die("slain in battle")
	var fate: float = d.candidates[0].fate_value
	d.choose_heir(0)
	ok(d.heir.fate_value < fate, "a prophecy defied softens the next heir's fate")


func test_ruins() -> void:
	var d := _house(29)
	ok(GameSaga.explore_error(d) != "", "no ruins in the first Age")
	while d.age_number() < 2:
		d.gen += 10
	_saga_set("ruins_fight_chance", 0.0)
	var gold := d.heir.gold
	ok(GameSaga.explore(d)["ok"] and d.heir.gold > gold, "the ruins give gold")
	for i in 3:
		GameSaga.explore(d)
	ok(bool(GameSaga.ruins_state(d)["reclaimed"]) and GameSaga.explore_error(d) != "", "and are reclaimed")
	_saga_set("ruins_fight_chance", 1.0)
	d.saga["ruins"]["age"] = 0
	ok(GameSaga.explore(d)["ok"] and d.battle != null, "or something stirs")
	GameSaga._cache = {}


func test_towns_plague_offices() -> void:
	var d := _house(30)
	d.world.visit("hearthmere")
	var price := GameWorldEvents.mult(d, "price_mult")
	for i in 5:
		GameSaga.invest(d)
	ok(GameSaga.town_level(d, "hearthmere") >= 1 and GameWorldEvents.mult(d, "price_mult") < price, "a town grows, and prices fall there")
	var pts := GameSaga.town_points(d, "hearthmere")
	GameSaga.on_years(d, 1.0, [])
	ok(GameSaga.town_points(d, "hearthmere") < pts, "and it slips back when neglected")
	d.saga["plague"] = {"hearthmere": 3}
	ok(GameWorldEvents.mult(d, "disease_mult") > 1.0, "a plagued town makes sickness likelier")
	var church := GameFactions.standing(d, "church")
	d.heir.potions = 5
	ok(GameSaga.cure(d, "hearthmere")["ok"] and not d.saga.has("plague"), "the heir cures it")
	ok(GameFactions.standing(d, "church") > church, "and the church remembers")
	_saga_set("plague_yearly", 1.0)
	_saga_set("plague_spread", 1.0)
	GameSaga.on_years(d, 2.0, [])
	ok(GameSaga.plague(d).size() >= 2, "a plague spreads along the roads: %s" % str(GameSaga.plague(d)))
	d.saga.erase("plague")
	_saga_set("election_base", 1.0)
	ok(GameSaga.stand(d, "mayor")["ok"] and d.saga.has("office"), "elected mayor")
	GameSaga.set_tax(d, "high")
	var gold := d.heir.gold
	GameSaga._office_year(d, int(d.world.year), [])
	ok(d.heir.gold == gold + int(GameSaga.setting("tax_gold")), "high taxes pay")
	ok(GameSaga.stand_error(d, "guildmaster") != "", "one office at a time")
	GameSaga._cache = {}


func test_war() -> void:
	var d := _house(31)
	ok(not GameSaga.join_war(d, "lords")["ok"], "no war, nothing to join")
	d.world_event = {"id": "war", "began": int(d.world.year), "until": int(d.world.year) + 5}
	ok(GameSaga.join_war(d, "lords")["ok"], "the house takes a side")
	ok(GameSaga.fight_for_side(d)["ok"] and d.battle != null, "and fights for it")
	d.battle.result = "victory"
	d.finish_battle()
	GameSaga.after_battle(d, "victory")
	ok(int(d.saga["war"]["points"]) == 1, "a battle won")
	_saga_set("war_base_win", 1.0)
	d.world_event = {}
	var gold := d.heir.gold
	GameSaga.on_years(d, 1.0, [])
	ok(not d.saga.has("war") and d.heir.gold > gold and not GameSaga.hold_lines(d).is_empty(), "the war ends: spoils, and a town changes hands")
	ok(GameFactions.standing(d, "noble_houses") != GameFactions.standing(_house(31), "noble_houses"), "and the factions remember")
	GameSaga._cache = {}


func test_god() -> void:
	var d := _house(32)
	var work := GameWorldEvents.mult(d, "work_gold_mult")
	ok(GameSaga.choose_god(d, "maeve")["ok"] and not GameSaga.choose_god(d, "kaern")["ok"], "a patron, once")
	ok(GameWorldEvents.mult(d, "work_gold_mult") > work, "the boon raises work pay")
	var gold := d.heir.gold
	GameSaga.on_years(d, 1.0, [])
	ok(d.heir.gold == gold - int(GameSaga.setting("tithe_gold")), "the tithe is paid")
	d.world.visit("hearthmere")
	for i in 3:
		GameSaga.pray_rival(d)
	ok(GameWorldEvents.mult(d, "work_gold_mult") < work, "a jealous god turns the boon against the house")


func test_surfaces() -> void:
	var d := _house(33)
	var b := d.start_hunt("hunt")
	ok(b.fields.is_empty() and is_equal_approx(GameSurfaces.react_mult(b, {"element": "lightning"}, 0), 1.0), "a hunt has no surface and multiplies by 1")
	GameSurfaces._field(b, "water", b.enemy_point(0), 3.0, "", 1.0)
	ok(GameSurfaces.react_mult(b, {"element": "lightning"}, 0) > 1.0, "lightning on water strikes harder")
	ok(is_equal_approx(GameSurfaces.react_mult(b, {"element": ""}, 0), 1.0), "a plain blow does not react")
	GameSurfaces.after_hits(b, {"element": "frost"}, [[0, 1.0]])
	ok(str(b.fields[0]["surface"]) == "frost", "frost freezes the water")
	var saved := GameBattle.restore(b.to_dict(), d.heir, d.rng, [])
	ok(str(saved.fields[0]["surface"]) == "frost", "a surface is saved with the fight")
	d.battle = null
	d.world.visit("mirefen")
	var o := d.start_encounter(["wolf"], "", 1.0, [], ["test"])
	ok(o != null and o.variety and o.fields.size() == 1 and str(o.fields[0]["surface"]) == "water", "an open-world fight in a swamp starts on water")
	d.battle = null
	var h := d.start_encounter(["wolf"])
	ok(h.fields.is_empty(), "a plain encounter does not")


func test_arts() -> void:
	var d := _house(34)
	d.heir.level = 12
	GameFeats.sync(d.heir)
	var feat := ""
	for f in GameFeats.class_feats(d.heir.class_id):
		feat = str(f)
		break
	if feat not in d.heir.known_feats:
		d.heir.known_feats.append(feat)
	ok(GameArts.invent(d, feat, "oil")["ok"], "a feat is mastered into an Art")
	ok(not GameArts.invent(d, feat)["ok"], "once an heir")
	var ab := GameArts.dress(d.heir, feat, GameSkillTree.feat(d.heir, feat))
	var plain := GameSkillTree.feat(d.heir, feat)
	ok(str(ab["name"]).begins_with("Tess") and str(ab["surface"]) == "oil", "the Art is named and lays oil: %s" % ab["name"])
	ok(float(plain.get("mult", 0)) == 0.0 or float(ab["mult"]) > float(plain["mult"]), "and strikes harder")
	ok(GameArts.improve(d, 0)["ok"] and int(GameArts.arts(d)[0]["rank"]) == 2, "an Art is improved")
	d.heir.known_feats.erase(feat)
	d._die("old age")
	d.candidates[0].class_id = d.heir.class_id
	d.choose_heir(0)
	ok(feat in d.heir.known_feats and d.heir.arts.has(feat), "the next heir learns it")
	var n := GameHeir.new()
	ok(GameArts.dress(n, feat, plain) == plain, "a heir with no Art fights as before")


func test_save() -> void:
	var d := _house(35)
	ok(not d.to_dict().has("saga") and not d.heir.to_dict().has("life"), "a house with none saves neither")
	GameSaga.choose_god(d, "ilsa")
	GameSaga.start_quest(d)
	GameLife.choose_hobby(d, "music")
	d.heir.life["injuries"] = ["lost_eye"]
	d.heir.life["strain"] = 33.0
	d.saga["nemesis"] = {"creature": "wolf", "name": "W", "since": 1, "wins": 2}
	d.saga["towns"] = {"hearthmere": 50.0}
	d.saga["arts"] = [{"feat": GameFeats.ids()[0], "name": "A", "inventor": "Tess", "gen": 1, "rank": 2, "surface": "water"}]
	d.saga["advisor"] = {"name": "Old", "level": 5, "years": 3}
	var back := GameDynasty.from_dict(JSON.parse_string(JSON.stringify(d.to_dict())))
	for k in ["god", "quest", "nemesis", "towns", "arts", "advisor"]:
		ok(back.saga.has(k), "%s is kept" % k)
	ok(back.heir.life.get("injuries", []) == ["lost_eye"] and is_equal_approx(float(back.heir.life["strain"]), 33.0) and back.heir.life.has("hobby"), "the heir's life is kept")
	ok(back.heir.arts.has(GameFeats.ids()[0]), "and the Arts are back on the heir")
	var bad := d.to_dict()
	bad["saga"] = {"god": {"id": "nope"}, "nemesis": 3, "towns": {"nowhere": 5, "hearthmere": "x"}, "arts": [{"feat": "nope"}], "plague": [], "war": {"side": "x"}, "advisor": "?", "deeds": [{"faction": "x"}]}
	bad["heir"]["life"] = {"injuries": ["nope", 3], "strain": "high", "hobby": {"id": "x"}}
	var c := GameDynasty.from_dict(bad)
	ok(c.saga.is_empty() and c.heir.life.is_empty(), "damaged entries are dropped")
	var old := d.to_dict()
	old.erase("saga")
	old["heir"].erase("life")
	var o := GameDynasty.from_dict(old)
	ok(o.saga.is_empty() and o.heir.life.is_empty(), "an old save loads without them")


func test_autopilot_untouched() -> void:
	for rules in [0, GameKin.FAMILY_GEN]:   # a house from before the family rules, and a new one, whose heirs grieve a death
		var d := GameDynasty.new_game(3, "Bot", "warrior", "faetouched", "human")
		d.family_gen = rules
		d.pending_event = {}
		var bot := GameBot.new()
		var guard := 0
		var touched := false
		while d.gen < 4 and guard < 4000 and d.state != "ended":
			guard += 1
			if d.state == "succession":
				GameBot.choose_best(d)   # the autopilot picks the next heir, so the run spans the generations it names
			else:
				bot.step(d)
			touched = touched or _met_life(d.heir.to_dict(), rules)
		# the heir's own `life` (GameLife) and the saga; a death echo keyed "life" ("lived a celebrated life") is not GameLife
		var saved := d.to_dict()
		for c in saved.get("candidates", []):
			touched = touched or (c as Dictionary).has("life")
		ok(d.gen >= 4 or d.state == "ended", "the autopilot lives on through the generations (gen %d, %s)" % [d.gen, d.state])
		ok(d.saga.is_empty() and not touched and not _met_life(saved["heir"], rules), "the autopilot meets none of it in %d generations (family_gen %d)" % [d.gen, rules])


## Whether a saved heir holds any part of GameLife; under the family rules a grief alone does not count.
func _met_life(heir: Dictionary, rules: int) -> bool:
	if not heir.has("life"):
		return false
	var life: Dictionary = (heir["life"] as Dictionary).duplicate()
	if rules > 0:
		life.erase("grief")
		return not life.is_empty()
	return true


func test_panels() -> void:
	var host := Control.new()
	root.add_child(host)
	var d := _house(36)
	d.world.visit("hearthmere")
	d.heir.age = d.heir.midlife_age()
	var changed := [0]
	var lp: Control = LifePanel.new()
	lp.dynasty = d
	lp.on_change = func(): changed[0] += 1
	host.add_child(lp)
	await process_frame
	ok(lp.find_child("LifeScroll", true, false) is ScrollContainer and lp.find_child("Hobbies", true, false) != null, "the Life panel draws")
	(lp.find_child("TakeAmbition", true, false) as Button).pressed.emit()
	await process_frame
	ok(d.heir.life.has("ambition") and changed[0] == 1, "an ambition is taken from it")
	(lp.find_child("Hobbies", true, false).get_child(0) as Button).pressed.emit()
	await process_frame
	ok(not GameLife.hobby(d.heir).is_empty(), "and a hobby")
	lp.queue_free()
	var sp: Control = SagaPanel.new()
	sp.dynasty = d
	sp.on_change = func(): changed[0] += 1
	host.add_child(sp)
	await process_frame
	ok(sp.find_child("SagaScroll", true, false) is ScrollContainer and sp.find_child("Gods", true, false) != null, "the Saga panel draws")
	(sp.find_child("StartQuest", true, false) as Button).pressed.emit()
	await process_frame
	ok(d.saga.has("quest"), "the Long Blade is begun from it")
	(sp.find_child("Gods", true, false).get_child(0) as Button).pressed.emit()
	await process_frame
	ok(d.saga.has("god") and sp.find_child("Gods", true, false) == null, "a god is chosen from it")
	sp.queue_free()
	for c in host.get_children():
		c.queue_free()
	host.queue_free()
	await process_frame
