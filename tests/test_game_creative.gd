## Creative mode (GameCreative): the data and the ways to break it; the founder's switches and the ones turned away; never
## beside hard mode or a challenge; each switch working for a creative house and doing nothing for any other (free building,
## time standing still, the safe house, the peaceful wilds); every god tool working and refusing on an ordinary house and on a
## creative house founded without them; every console command and its refusals; saving, damaged values and old saves; the
## replay's start; no challenge best score; the autopilot never meeting any of it; and the title's founding panel, the life
## screen's God Tools and the open world's.
## Run: godot --headless --path . -s res://tests/test_game_creative.gd
extends SceneTree

const DIR := "user://test_creative/"
const GameApp := preload("res://ui/play/game_app.gd")
const UiSettings := preload("res://ui/play/ui_settings.gd")
const CreativeModePanel := preload("res://ui/play/creative_mode_panel.gd")
const CreativePanel := preload("res://ui/play/creative_panel.gd")
const SuccessionScreen := preload("res://ui/play/succession_screen.gd")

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
	_wipe()
	GameSaves.base = DIR + "save.json"
	GameDynasty.save_path = GameSaves.base
	GameLegacyPlay.records_path = DIR + "challenges.cfg"
	test_data()
	test_founding()
	test_free_building()
	test_no_time()
	test_safe_house()
	test_peaceful()
	test_tools_refuse()
	test_tools()
	test_fight_tools()
	test_world_tools()
	test_console()
	test_saving()
	test_replay()
	test_challenge_record()
	test_autopilot()
	await test_screens()
	_wipe()
	print("creative tests: %d checks, %d failures" % [checks, fails])
	quit(1 if fails > 0 else 0)


func _wipe() -> void:
	for f in DirAccess.get_files_at(DIR):
		DirAccess.remove_absolute(DIR + f)


func dyn(creative: Dictionary = {}, p_seed: int = 5, hard: Dictionary = {}) -> GameDynasty:
	var d := GameDynasty.new_game(p_seed, "Tess", "warrior", "noble", "human", GameSex.FEMALE, "", hard, creative)
	d.pending_event = {}
	return d


func god() -> GameDynasty:
	return dyn(GameCreative.preset())


func _broken(edit: Callable, word: String) -> bool:
	var saved: Dictionary = GameCreative.data().duplicate(true)
	edit.call(GameCreative.data())
	var found := GameCreative.validate()
	GameCreative._cache = saved
	return found.any(func(p): return word in str(p))


# ---------------------------------------------------------------- the data

func test_data() -> void:
	ok(GameCreative.validate().is_empty(), "the data is sound: %s" % str(GameCreative.validate()))
	ok(_broken(func(d): d.erase("switches"), "no 'switches'"), "no switches is caught")
	ok(_broken(func(d): d["switches"].erase("peaceful"), "'peaceful' is missing"), "a missing switch is caught")
	ok(_broken(func(d): d["switches"]["flying"] = {"name": "x", "about": "x", "active": "x"}, "not a switch"), "an unknown switch is caught")
	ok(_broken(func(d): d["text"].erase("gave_gold"), "'gave_gold' is missing"), "a missing line is caught")
	ok(_broken(func(d): d["text"].erase("unkillable_on"), "'unkillable_on' is missing"), "a tool switch's line is caught")
	ok(_broken(func(d): d["settings"]["gold_steps"] = [0], "whole number of at least 1"), "a step of nothing is caught")
	ok(_broken(func(d): d["settings"]["hours"] = [{"name": "Late", "hour": 25}], "from 0 to under 24"), "an hour past midnight is caught")
	ok(_broken(func(d): d["settings"]["spawn_range"] = 99, "within spawn_search"), "a spawn range past the search is caught")
	ok(_broken(func(d): d["settings"]["min_years_left"] = 0, "never ends a life"), "a tool that could end a life is caught")
	ok(_broken(func(d): d["commands"].erase("gold"), "the command 'gold'"), "a missing command is caught")
	ok(_broken(func(d): d["commands"]["fly"] = {"args": 0, "usage": "fly"}, "not a command"), "an unknown command is caught")
	ok(GameCreative.validate().is_empty(), "and the data is put back")


# ---------------------------------------------------------------- the founding

func test_founding() -> void:
	ok(GameCreative.choices({}) == {"ok": true, "text": "", "creative": {}}, "no choices is no switches")
	ok(GameCreative.choices({"peaceful": false})["creative"] == {}, "a switch off is not kept")
	ok(GameCreative.choices(GameCreative.preset())["creative"].size() == 5, "the preset turns all five on")
	ok(not GameCreative.choices({"fly": true})["ok"], "an unknown switch is refused")
	ok(not GameCreative.choices({"peaceful": 1})["ok"], "a switch that is not on or off is refused")
	ok(not GameCreative.choices("yes")["ok"], "choices that are not a list are refused")
	ok(GameCreative.summary({}) == "off" and GameCreative.summary(GameCreative.preset()) == "all switches" and GameCreative.summary({"peaceful": true}) == "peaceful wilds", "the summary says what is on")
	var d := god()
	ok(d.creative == GameCreative.preset() and GameCreative.any(d), "a house founded creative keeps its switches")
	ok(d.journal.any(func(l): return "creative mode" in str(l)), "and its journal says so")
	ok(GameCreative.lines(d).size() == 5, "a line for each switch")
	ok(not GameCreative.found(d, {"peaceful": true})["ok"], "the switches cannot be changed")
	var plain := dyn()
	ok(plain.creative == {} and not GameCreative.any(plain), "a plain house has none")
	plain.rest()
	ok(GameCreative.found(plain, {"peaceful": true})["text"] == GameCreative.text("too_late"), "nor can it take them once it has lived")
	var both := dyn({"peaceful": true}, 5, {"permadeath": true})
	ok(both.hard == {"permadeath": true} and both.creative == {}, "hard mode and creative together found a hard-mode house only")
	ok(GameCreative.conflict({"ironman": true}) == GameCreative.text("with_hard"), "and the founding says why")
	ok(GameCreative.conflict({}, {"challenge": {"id": "x"}}) == GameCreative.text("with_challenge"), "a challenge is refused too")
	var c := god()
	ok(not GameHardMode.found(c, {"permadeath": true})["ok"] and c.hard == {}, "a creative house cannot take hard mode")
	GameLegacyPlay.apply_founding(c, {"challenge": GameLegacyPlay.challenge("daily", 3)})
	ok(not c.saga.has("challenge"), "nor become a challenge house")
	var ch := dyn()
	GameLegacyPlay.apply_founding(ch, {"challenge": GameLegacyPlay.challenge("daily", 3)})
	ok(ch.saga.has("challenge") and not GameCreative.found(ch, {"peaceful": true})["ok"], "and a challenge house cannot become creative")


# ---------------------------------------------------------------- the switches

func test_free_building() -> void:
	var p: Dictionary = GameBuild.pieces()["wall"]
	var plain := dyn()
	ok(not (GameBuild.cost_of(plain, p)["cost"] as Dictionary).is_empty(), "a wall costs a plain house its materials")
	ok(GameHouse.cost(plain, GameHouse.HALL) > 0, "and the hall costs gold")
	var base := GameBuild.base()
	var x := int(base["x"])
	var z := int(base["z"]) + 3
	plain.heir.gold = 0
	ok(not bool(GameBuild.build_house(plain, 3, 3, x, z)["ok"]), "a plain house with nothing cannot raise a house")
	var d := dyn({"free_building": true})
	d.heir.gold = 0
	ok(GameBuild.cost_of(d, p) == {"cost": {}, "gold": 0}, "free building: a wall costs nothing")
	var r := GameBuild.build_house(d, 3, 3, x, z)
	ok(bool(r["ok"]) and d.heir.gold == 0 and d.stores.is_empty(), "a whole house goes up for nothing: %s" % str(r.get("text", "")))
	var k := GameBuild.key(x - 1, GameBuild.SURFACE, z - 1)
	GameRepair.hurt(d, x - 1, GameBuild.SURFACE, z - 1)
	ok(GameRepair.cost(d, x - 1, GameBuild.SURFACE, z - 1) == {"materials": {}, "gold": 0} and bool(GameRepair.repair(d, x - 1, GameBuild.SURFACE, z - 1)["ok"]), "mending is free")
	ok(not d.damage.has(k), "and the piece is whole")
	var removed := GameBuild.remove(d, x, GameBuild.SURFACE, z - 1)
	ok(d.heir.gold == 0 and d.stores.is_empty(), "taking a piece down refunds nothing (%s)" % str(removed.get("text", "")))
	ok(GameHouse.cost(d, GameHouse.HALL) == 0 and GameHouse.buy_error(d, GameHouse.HALL) == "", "the house's tracks cost nothing")
	GameHouse.buy(d, GameHouse.HALL)
	ok(GameHouse.level(d, GameHouse.HALL) == 1 and d.heir.gold == 0, "and are bought for nothing")
	var other := dyn({"peaceful": true})
	ok(not (GameBuild.cost_of(other, p)["cost"] as Dictionary).is_empty(), "a creative house without the switch pays as ever")


func test_no_time() -> void:
	var d := dyn({"no_time": true})
	var age := d.heir.age
	var mid := {"id": "bren_cask", "name": "Bren", "hp": 1, "mp": 0, "level": 3, "gen": 1, "due": 0.0, "battles": 0, "hired_gen": 1, "diseases": []}
	d.party.members.append(mid)
	var year := d.world.year
	d.pass_time(500.0)
	ok(d.heir.age == age, "time stands still: the heir is the same age after 500 years (%s)" % str(d.heir.age))
	ok(d.state == "life", "and alive")
	ok(d.world.year > year, "though the calendar moves on")
	ok(float(mid["due"]) == 0.0, "and no wages fall due")
	ok(d.can_found_family(), "the heir may found a family without waiting for an age they never reach")
	var plain := dyn()
	var pa := plain.heir.age
	plain.pass_time(3.0)
	ok(plain.heir.age == pa + 3.0, "a plain heir ages")
	ok(not GameCreative.pass_torch(d)["ok"], "passing the torch needs the god tools")
	var g := dyn({"no_time": true, "god_tools": true})
	var name := g.heir.name
	var r := GameCreative.pass_torch(g)
	ok(r["ok"] and g.state == "succession" and not g.candidates.is_empty(), "the god tools pass the torch: a succession")
	g.choose_heir(0)
	ok(g.state == "life" and g.gen == 2 and g.heir.name != name, "and the new heir takes over")
	var a2 := g.heir.age
	g.pass_time(50.0)
	ok(g.heir.age == a2, "and time stands still for them too")


func test_safe_house() -> void:
	var saved: Dictionary = GameRaids.data().duplicate(true)
	GameRaids.data()["settings"]["base_chance"] = 1.0
	GameRaids.data()["settings"]["max_chance"] = 1.0
	GameRaids.data()["settings"]["plain_chance"] = 1.0
	var plain := dyn()
	plain.heir.gold = 100000
	plain.house = {"hall": 2}
	GameRaids.on_years(plain, 3.0, [])
	ok(plain.has_pending_event(), "a raid certain to come comes to a plain house")
	var d := dyn({"safe_house": true})
	d.heir.gold = 100000
	d.house = {"hall": 2}
	GameRaids.on_years(d, 3.0, [])
	ok(not d.has_pending_event(), "but never to a safe house")
	GameRaids._cache = saved
	var ms: Dictionary = GameMartial.data().duplicate(true)
	GameMartial.data()["sieges"]["yearly"] = 1.0
	var p2 := dyn()
	p2.saga["formation"] = "pincer"
	p2.house = {"hall": 3, "yard": 3}
	p2.gen = 3   # past a new house's grace (GameMartial grace_gens), so only the safe house can stop it
	GameMartial.on_years(p2, 1.0, [])
	ok(not GameMartial.siege(p2).is_empty(), "a built-up plain house is besieged")
	var s2 := dyn({"safe_house": true})
	s2.saga["formation"] = "pincer"
	s2.house = {"hall": 3, "yard": 3}
	s2.gen = 3
	GameMartial.on_years(s2, 1.0, [])
	ok(GameMartial.siege(s2).is_empty(), "a safe house never is")
	GameMartial._cache = ms


func _sandbox(d: GameDynasty) -> GameSandbox:
	var s := GameSandbox.start(d)
	s.creatures.clear()
	return s


func _put(s: GameSandbox, mode: String, dx: float) -> Dictionary:
	var p := s.heir_point()
	var a := GameBehaviour.new_agent(900 + s.creatures.size(), str(GameSpawn.wild()[0]["id"]), p.x + dx, p.y)
	a["mode"] = mode
	s.creatures.append(a)
	return a


func test_peaceful() -> void:
	var s := _sandbox(dyn({"peaceful": true}))
	_put(s, "chase", 1.0)
	ok(not s._contact() and s.d.battle == null, "peaceful: a hunter that reaches the heir starts no fight")
	ok(not s._landmark_approach() and not s._realm_contact(), "nor does a landmark or a realm's creature")
	var p := _sandbox(dyn())
	_put(p, "chase", 1.0)
	ok(p._contact() and p.d.battle != null, "a plain house is set on as ever")
	var h := dyn({"peaceful": true})
	ok(h.start_hunt("hunt") != null, "a peaceful house may still hunt by choice")


# ---------------------------------------------------------------- the tools

## Every tool, on a house that may not use it, called as the panel and the console would.
func _all_tools(d: GameDynasty) -> Array:
	return [GameCreative.give_gold(d, 100), GameCreative.give_item(d, "iron_sword"), GameCreative.give_potions(d, 1),
		GameCreative.give_material(d, "oak"), GameCreative.give_essence(d, _essence()), GameCreative.extend_life(d, 10),
		GameCreative.reduce_life(d, 1), GameCreative.set_age(d, 30), GameCreative.heal_all(d), GameCreative.full_mana(d),
		GameCreative.set_unkillable(d, true), GameCreative.set_frozen_xp(d, true), GameCreative.give_xp(d, 100),
		GameCreative.level_up(d, 1), GameCreative.set_level(d, 5), GameCreative.learn_feat(d, GameFeats.ids()[0]),
		GameCreative.give_feat_points(d, 1), GameCreative.learn_spell(d, _spell()), GameCreative.give_skill_points(d, 1),
		GameCreative.learn_skill(d, "x"), GameCreative.add_trait(d, _trait()), GameCreative.kill_all(d), GameCreative.respawn(d),
		GameCreative.spawn(d, _creature()), GameCreative.boss(d, _legend()), GameCreative.win_fight(d), GameCreative.set_hour(d, 12.0),
		GameCreative.set_weather(d, "storm"), GameCreative.reveal(d), GameCreative.teleport(d, "kingshold"),
		GameCreative.house_level(d, "hall"), GameCreative.pass_torch(d), GameCreative.run_command(d, "help")]


func _essence() -> String:
	return str(GameCreative.essence_list()["items"][0]["id"])


func _spell() -> String:
	return str(GameCreative.spell_list()["items"][0]["id"])


func _trait() -> String:
	return "faetouched"


func _creature() -> String:
	return str(GameCreative.creature_list()["items"][0]["id"])


func _legend() -> String:
	return str(GameCreative.legend_list()["items"][0]["id"])


func test_tools_refuse() -> void:
	var plain := dyn()
	var before := JSON.stringify(plain.to_dict())
	var out := _all_tools(plain)
	ok(out.all(func(r): return not r["ok"] and r["message"] == GameCreative.text("not_creative")), "every tool refuses an ordinary house, and says why")
	ok(JSON.stringify(plain.to_dict()) == before and plain.state == "life" and plain.battle == null, "and changes nothing")
	var nogod := dyn({"peaceful": true, "free_building": true})
	ok(_all_tools(nogod).all(func(r): return not r["ok"] and r["message"] == GameCreative.text("no_god_tools")), "and a creative house without the god tools")
	var dead := god()
	dead.pass_time(0.0)
	GameCreative.pass_torch(dead)
	ok(not GameCreative.give_gold(dead, 100)["ok"], "nothing during a succession")


func test_tools() -> void:
	var d := god()
	var h := d.heir
	var g := h.gold
	ok(GameCreative.give_gold(d, 1000)["ok"] and h.gold == g + 1000, "gold is given")
	ok(not GameCreative.give_gold(d, 0)["ok"] and not GameCreative.give_gold(d, int(GameCreative.setting("max_gold")) + 1)["ok"], "but not none or too much")
	ok(GameCreative.give_item(d, "iron_sword")["ok"] and "iron_sword" in h.inventory, "any item is given")
	ok(not GameCreative.give_item(d, "no_such")["ok"], "but not one that is not")
	var found := GameCreative.item_list("sword")
	ok(int(found["total"]) > 0 and (found["items"] as Array).all(func(i): return "sword" in str(i["name"]).to_lower() or "sword" in str(i["id"])), "the item list searches")
	var all := GameCreative.item_list("", 0)
	ok(int(all["pages"]) > 1 and (all["items"] as Array).size() == int(GameCreative.setting("item_page")), "and pages")
	ok(GameCreative.item_list("", 9999)["page"] == int(all["pages"]) - 1, "a page past the end is the last")
	var pots := h.potions
	ok(GameCreative.give_potions(d, 5)["ok"] and h.potions == pots + 5, "potions are given")
	ok(GameCreative.give_material(d, "oak")["ok"] and GameCraft.have(d, "oak") == int(GameCreative.setting("material_step")), "materials go to the stores")
	ok(GameCreative.give_material(d, "oak", 5)["ok"] and GameCraft.have(d, "oak") == int(GameCreative.setting("material_step")) + 5, "any amount of them")
	ok(not GameCreative.give_material(d, "nope")["ok"], "but not a material that is not")
	var e := _essence()
	ok(GameCreative.give_essence(d, e, 2)["ok"] and GameCraft.essence_have(d, e) == 2, "essences go to the stores")
	ok(not GameCreative.give_essence(d, "nope")["ok"], "but not one that is not")
	# life
	var span := h.lifespan
	ok(GameCreative.extend_life(d, 20)["ok"] and h.lifespan == span + 20.0, "life is extended")
	ok(GameCreative.reduce_life(d, 10)["ok"] and h.lifespan == span + 10.0, "and shortened")
	var kept := GameDynasty.from_dict(JSON.parse_string(JSON.stringify(d.to_dict())))
	ok(kept.heir.lifespan == h.lifespan and kept.heir.life_bonus == 10.0, "the span the tools gave survives a save")
	ok(not dyn().to_dict()["heir"].has("life_bonus"), "a plain heir saves no such key")
	ok(GameCreative.reduce_life(d, 500)["ok"] and h.lifespan == h.age + float(GameCreative.setting("min_years_left")), "never past the heir's age")
	ok(not GameCreative.reduce_life(d, 1)["ok"], "and refused when nothing is left to take")
	GameCreative.extend_life(d, 100)
	ok(GameCreative.set_age(d, 40)["ok"] and h.age == 40.0 and h.hazard_age == 40.0, "the age is set")
	ok(not GameCreative.set_age(d, 1)["ok"] and not GameCreative.set_age(d, 9999)["ok"], "within the heir's life only")
	h.hp = 1
	h.mp = 0
	GameDisease.infect(h, "rat_plague", "corpse", 1)
	d.party.members.append({"id": "bren_cask", "name": "Bren", "hp": 1, "mp": 0, "level": 3, "gen": 1, "due": 0.0, "battles": 0, "hired_gen": 1, "diseases": [{"id": "rat_plague"}]})
	ok(GameCreative.heal_all(d)["ok"] and h.hp == h.max_hp() and h.diseases.is_empty(), "everyone is healed and cured")
	ok((d.party.members[0]["diseases"] as Array).is_empty() and int(d.party.members[0]["hp"]) > 1, "the companions too")
	h.mp = 0
	ok(GameCreative.full_mana(d)["ok"] and h.mp == h.max_mp(), "mana is filled")
	# experience
	var lv := h.level
	ok(GameCreative.give_xp(d, 100000)["ok"] and h.level > lv, "XP is given")
	lv = h.level
	ok(GameCreative.level_up(d, 1)["ok"] and h.level == lv + 1, "a level is given")
	ok(GameCreative.set_level(d, 30)["ok"] and h.level == 30, "the level is set up")
	ok(GameCreative.set_level(d, 10)["ok"] and h.level == 10 and h.xp == 0, "and down")
	ok(not GameCreative.set_level(d, 0)["ok"] and not GameCreative.set_level(d, int(GameData.bal("level_cap")) + 1)["ok"], "within the levels there are")
	ok(GameCreative.set_frozen_xp(d, true)["ok"] and GameCreative.frozen_xp(d) and h.xp_frozen, "experience is frozen")
	var xp := h.xp
	ok(h.gain_xp(5000) == 0 and h.xp == xp, "and stays where it is")
	ok(GameCreative.give_xp(d, 10)["ok"] and h.xp != xp and h.xp_frozen, "but the god tools still give it")
	ok(GameCreative.set_frozen_xp(d, false)["ok"] and not h.xp_frozen and not d.creative.has("frozen_xp"), "and it thaws")
	# learning
	var feat := ""
	for f in GameFeats.ids():
		if str(f) not in h.known_feats:
			feat = str(f)
			break
	ok(GameCreative.learn_feat(d, feat)["ok"] and feat in h.known_feats, "a feat is learned")
	ok(not GameCreative.learn_feat(d, feat)["ok"] and not GameCreative.learn_feat(d, "nope")["ok"], "not twice, nor one that is not")
	var fp := GameFeats.points(h)
	ok(GameCreative.give_feat_points(d, 2)["ok"] and GameFeats.points(h) == fp + 2, "feat points are given")
	var sp := ""
	for s in GameCreative.spell_list(0)["items"] + GameCreative.spell_list(1)["items"]:
		if str(s["id"]) not in h.spells:
			sp = str(s["id"])
			break
	ok(GameCreative.learn_spell(d, sp)["ok"] and sp in h.spells, "a spell is learned")
	ok(not GameCreative.learn_spell(d, sp)["ok"] and not GameCreative.learn_spell(d, "nope")["ok"], "not twice, nor one that is not")
	var tp := GameSkillTree.points(h)
	ok(GameCreative.give_skill_points(d, 3)["ok"] and GameSkillTree.points(h) == tp + 3, "skill points are given")
	var node := str(GameCreative.skill_list(d)["items"][0]["id"])
	var rank := GameSkillTree.rank(h, node)
	ok(GameCreative.learn_skill(d, node)["ok"] and GameSkillTree.rank(h, node) == rank + 1, "a skill rank is learned")
	ok(not GameCreative.learn_skill(d, "nope")["ok"], "but not a skill outside the heir's trees")
	while GameSkillTree.rank(h, node) < GameSkillTree.max_rank(node):
		GameCreative.learn_skill(d, node)
	ok(not GameCreative.learn_skill(d, node)["ok"], "nor past its highest rank")
	var extra := h.lifespan - h.compute_lifespan()
	ok(GameCreative.add_trait(d, "faetouched")["ok"] and "faetouched" in h.traits, "a trait is given")
	ok(absf((h.lifespan - h.compute_lifespan()) - extra) < 0.001, "and the span the tools gave is kept")
	ok(not GameCreative.add_trait(d, "faetouched")["ok"] and not GameCreative.add_trait(d, "nope")["ok"], "not twice, nor one that is not")
	# unkillable
	ok(GameCreative.set_unkillable(d, true)["ok"] and GameCreative.unkillable(d), "the heir is made unkillable")
	d.start_hunt("hunt")
	ok(h.unkillable, "and a fight knows it")
	d.battle._lose_hp("heir", 1000000)
	ok(h.hp == 1, "a killing blow leaves 1")
	d.finish_battle()
	var plain := dyn()
	plain.start_hunt("hunt")
	plain.battle._lose_hp("heir", 1000000)
	ok(plain.heir.hp == 0 and not plain.heir.unkillable, "a plain heir falls as ever")
	ok(GameCreative.set_unkillable(d, false)["ok"] and not h.unkillable, "and it can be undone")
	# the house
	ok(GameCreative.house_level(d, "smithy", 2)["ok"] and GameHouse.level(d, "smithy") == 2, "house levels are given")
	ok(GameCreative.house_level(d, "ranch")["ok"] and GameHouse.level(d, "ranch") == 1, "the ranch too")
	ok(not GameCreative.house_level(d, "moat")["ok"], "but not to a part the house has not")
	GameCreative.house_level(d, "hall", GameHouse.max_level())
	ok(not GameCreative.house_level(d, "hall")["ok"], "nor past the top")


func test_fight_tools() -> void:
	var d := god()
	ok(not GameCreative.win_fight(d)["ok"] and GameCreative.win_fight(d)["message"] == GameCreative.text("no_fight"), "no fight, nothing to win")
	ok(not GameCreative.kill_all(d)["ok"], "and nothing to kill in the text game with no fight")
	ok(GameCreative.spawn(d, _creature())["ok"] and d.battle != null and d.battle.enemies[0]["id"] == _creature(), "a creature called up in the text game is a fight")
	ok(not GameCreative.give_xp(d, 10)["ok"] and GameCreative.give_xp(d, 10)["message"] == GameCreative.text("in_fight"), "most tools wait for the fight to end")
	ok(GameCreative.give_gold(d, 100)["ok"], "the gifts do not")
	var won := d.heir.battles_won
	ok(GameCreative.win_fight(d)["ok"] and d.battle == null and d.last_result == "victory", "the fight is won at once")
	ok(d.heir.battles_won >= won, "and settled as a victory")
	GameCreative.spawn(d, _creature())
	ok(GameCreative.kill_all(d)["ok"] and d.battle == null and d.last_result == "victory", "kill all wins the fight on")
	ok(not GameCreative.spawn(d, "nope")["ok"] and not GameCreative.spawn(d, _legend())["ok"], "an unknown creature or a legend is not called up")
	var leg := _legend()
	ok(GameCreative.boss(d, leg)["ok"] and d.battle != null and d.battle_kind == "legend" and d.battle.enemies[0]["id"] == leg, "any legend's fight begins")
	d.finish_battle()
	ok(not GameCreative.boss(d, _creature())["ok"], "but not a creature that is no legend")
	d.pending_event = {"id": "x"}
	ok(GameCreative.boss(d, leg)["message"] == GameCreative.text("event_waiting"), "nor with an event waiting")
	d.pending_event = {}


func test_world_tools() -> void:
	var d := god()
	ok(GameCreative.set_hour(d, 12.0)["ok"] and absf(GameDay.hour(d) - 12.0) < 0.01, "the hour is set: %s" % str(GameDay.hour(d)))
	var secs := d.world_seconds
	ok(GameCreative.set_hour(d, 6.0)["ok"] and d.world_seconds > secs and absf(GameDay.hour(d) - 6.0) < 0.01, "always forward")
	ok(not GameCreative.set_hour(d, 24.0)["ok"] and not GameCreative.set_hour(d, -1.0)["ok"], "within a day")
	ok(GameCreative.set_weather(d, "storm")["ok"] and d.world.weather_id == "storm", "the weather is set")
	ok(not GameCreative.set_weather(d, "frogs")["ok"], "but not to a weather the world has not")
	ok(GameCreative.reveal(d)["ok"] and GameData.world["locations"].all(func(l): return str(l["id"]) in d.world.charted or str(l["id"]) in d.world.visited), "the whole map is known")
	ok(GameCreative.teleport(d, "kingshold")["ok"] and d.world.location == "kingshold" and str(d.sandbox_at.get("place", "")) == "kingshold", "the heir is at Kingshold at once")
	var s := GameSandbox.start(d)
	ok(s.heir == Vector2i(int(d.sandbox_at["x"]), int(d.sandbox_at["z"])), "and the open world starts at its gate")
	var gold := d.heir.gold
	var year := d.world.year
	ok(GameCreative.teleport(d, "ironford", s)["ok"] and d.world.location == "ironford" and d.heir.gold == gold and d.world.year == year, "on the map too, with no fare and no time")
	ok(GameTravel.town_at(s.heir.x, s.heir.y) == "ironford" or Vector2(s.heir - GameTravel.anchor_tile("ironford")).length() < 60.0, "and the heir stands by Ironford")
	ok(not GameCreative.teleport(d, "the_rift")["ok"], "only to a town")
	# monsters on the map
	s.heir = _wild_tile(s)
	s.creatures.clear()
	ok(GameCreative.spawn(d, _creature(), s)["ok"] and s.creatures.size() == 1 and d.battle == null, "a creature called up on the map stands near the heir")
	var a: Dictionary = s.creatures[0]
	ok(Vector2(float(a["x"]), float(a["z"])).distance_to(s.heir_point()) <= float(GameCreative.setting("spawn_search")) + 1.0, "within reach")
	ok(GameCreative.respawn(d, s)["ok"] and s.creatures.size() > 1, "the world's creatures come back: %d" % s.creatures.size())
	ok(GameCreative.kill_all(d, s)["ok"] and s.creatures.is_empty(), "and all are killed")
	ok(not GameCreative.respawn(d)["ok"], "respawning needs the open world")


## Open ground away from any town, place or road's end, where creatures live.
func _wild_tile(s: GameSandbox) -> Vector2i:
	var ground := GamePath.world_ground(s.d)
	var from := s.heir
	for r in range(60, 400, 7):
		for dir in [Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(0, -1)]:
			var t: Vector2i = from + dir * r
			if not GameWorldGen.in_world(t.x, t.y) or GameSandbox.in_town(t.x, t.y):
				continue
			if GamePath.passable(ground, Vector3i(t.x, -1, t.y), {"water": false, "ignore_blocks": false}) and _lively(s.d, t):
				return t
	return from


## Whether creatures live round a tile: one of the tiles two to six from it would spawn one now (the seed lays the land out, so the
## ground a fixed way off may be bare rock where nothing walks at this hour).
func _lively(d: GameDynasty, t: Vector2i) -> bool:
	for dz in range(-6, 7):
		for dx in range(-6, 7):
			if Vector2(dx, dz).length() >= 2.0 and GameSpawn.spawn_at(d, t.x + dx, -1, t.y + dz, 0, GameDay.is_night(d)) != "":
				return true
	return false


func test_console() -> void:
	var d := god()
	var h := d.heir
	var r := GameCreative.run_command(d, "help")
	ok(r["ok"] and GameCreative.COMMANDS.all(func(c): return str(GameCreative.data()["commands"][c]["usage"]) in str(r["message"])), "help lists every command")
	ok(not GameCreative.run_command(d, "")["ok"], "an empty line is refused")
	ok(GameCreative.run_command(d, "fly")["message"] == GameCreative.text("cmd_unknown", {"cmd": "fly"}), "an unknown command is refused with the reason")
	ok(not GameCreative.run_command(d, "gold")["ok"] and "gold N" in str(GameCreative.run_command(d, "gold")["message"]), "a missing argument says how")
	ok(not GameCreative.run_command(d, "gold 5 6")["ok"], "and too many")
	ok(GameCreative.run_command(d, "gold lots")["message"] == GameCreative.text("cmd_number", {"arg": "lots"}), "a word for a number is refused")
	var g := h.gold
	ok(GameCreative.run_command(d, "gold 500")["ok"] and h.gold == g + 500, "gold 500")
	ok(GameCreative.run_command(d, "GOLD 1")["ok"], "commands ignore case")
	ok(GameCreative.run_command(d, "item iron_sword")["ok"] and "iron_sword" in h.inventory, "item")
	ok(not GameCreative.run_command(d, "item nope")["ok"], "item: an unknown item")
	var p := h.potions
	ok(GameCreative.run_command(d, "potions 3")["ok"] and h.potions == p + 3, "potions")
	ok(GameCreative.run_command(d, "material iron 4")["ok"] and GameCraft.have(d, "iron") == 4, "material with an amount")
	ok(GameCreative.run_command(d, "material iron")["ok"] and GameCraft.have(d, "iron") == 4 + int(GameCreative.setting("material_step")), "and without")
	ok(not GameCreative.run_command(d, "material iron x")["ok"], "material: a bad amount")
	var e := _essence()
	ok(GameCreative.run_command(d, "essence %s 2" % e)["ok"] and GameCraft.essence_have(d, e) == 2, "essence")
	var span := h.lifespan
	ok(GameCreative.run_command(d, "life +20")["ok"] and h.lifespan == span + 20.0, "life +20")
	ok(GameCreative.run_command(d, "life -5")["ok"] and h.lifespan == span + 15.0, "life -5")
	ok(GameCreative.run_command(d, "life 5")["message"] == GameCreative.text("cmd_life") and not GameCreative.run_command(d, "life +x")["ok"], "life needs a sign and a number")
	ok(GameCreative.run_command(d, "age 30")["ok"] and h.age == 30.0, "age")
	h.hp = 1
	ok(GameCreative.run_command(d, "heal")["ok"] and h.hp == h.max_hp(), "heal")
	h.mp = 0
	ok(GameCreative.run_command(d, "mana")["ok"] and h.mp == h.max_mp(), "mana")
	ok(GameCreative.run_command(d, "unkillable")["ok"] and GameCreative.unkillable(d), "unkillable flips on")
	ok(GameCreative.run_command(d, "unkillable")["ok"] and not GameCreative.unkillable(d), "and off")
	ok(GameCreative.run_command(d, "unkillable on")["ok"] and GameCreative.unkillable(d) and GameCreative.run_command(d, "unkillable off")["ok"] and not GameCreative.unkillable(d), "or as asked")
	ok(GameCreative.run_command(d, "unkillable maybe")["message"] == GameCreative.text("cmd_on_off"), "on or off only")
	var lv := h.level
	ok(GameCreative.run_command(d, "xp 1000")["ok"] and (h.level > lv or h.xp > 0), "xp")
	lv = h.level
	ok(GameCreative.run_command(d, "levelup 2")["ok"] and h.level == lv + 2, "levelup")
	ok(GameCreative.run_command(d, "level 20")["ok"] and h.level == 20, "level 20")
	ok(not GameCreative.run_command(d, "level 0")["ok"], "level: out of range")
	ok(GameCreative.run_command(d, "freeze_xp on")["ok"] and h.xp_frozen and GameCreative.run_command(d, "freeze_xp off")["ok"] and not h.xp_frozen, "freeze_xp")
	var feat := ""
	for f in GameFeats.ids():
		if str(f) not in h.known_feats:
			feat = str(f)
			break
	ok(GameCreative.run_command(d, "feat " + feat)["ok"] and feat in h.known_feats, "feat")
	ok(GameCreative.run_command(d, "featpoints 2")["ok"], "featpoints")
	var sp := ""
	for s in GameCreative.spell_list(0)["items"] + GameCreative.spell_list(1)["items"]:
		if str(s["id"]) not in h.spells:
			sp = str(s["id"])
			break
	ok(GameCreative.run_command(d, "spell " + sp)["ok"] and sp in h.spells, "spell")
	ok(GameCreative.run_command(d, "skillpoints 2")["ok"], "skillpoints")
	var node := str(GameCreative.skill_list(d)["items"][0]["id"])
	ok(GameCreative.run_command(d, "skill " + node)["ok"] and GameSkillTree.rank(h, node) >= 1, "skill")
	ok(GameCreative.run_command(d, "trait faetouched")["ok"] or "faetouched" in h.traits, "trait")
	ok(GameCreative.run_command(d, "time 18")["ok"] and absf(GameDay.hour(d) - 18.0) < 0.01, "time")
	ok(not GameCreative.run_command(d, "time noon")["ok"], "time: a word is no hour")
	ok(GameCreative.run_command(d, "weather storm")["ok"] and d.world.weather_id == "storm", "weather storm")
	ok(GameCreative.run_command(d, "reveal")["ok"], "reveal")
	ok(GameCreative.run_command(d, "tp kingshold")["ok"] and d.world.location == "kingshold", "tp kingshold")
	ok(GameCreative.run_command(d, "house smithy 2")["ok"] and GameHouse.level(d, "smithy") == 2, "house")
	ok(not GameCreative.run_command(d, "kill_all")["ok"], "kill_all with nothing to kill says so")
	ok(not GameCreative.run_command(d, "respawn")["ok"], "respawn needs the open world")
	var s := GameSandbox.start(d)
	s.heir = _wild_tile(s)
	s.creatures.clear()
	ok(GameCreative.run_command(d, "respawn", s)["ok"] and not s.creatures.is_empty(), "respawn on the map")
	ok(GameCreative.run_command(d, "kill_all", s)["ok"] and s.creatures.is_empty(), "kill_all on the map")
	ok(GameCreative.run_command(d, "spawn " + _creature(), s)["ok"] and s.creatures.size() == 1, "spawn on the map")
	ok(GameCreative.run_command(d, "win")["message"] == GameCreative.text("no_fight"), "win with no fight")
	ok(GameCreative.run_command(d, "spawn " + _creature())["ok"] and d.battle != null, "spawn into a fight")
	ok(GameCreative.run_command(d, "win")["ok"] and d.battle == null, "win")
	ok(GameCreative.run_command(d, "boss " + _legend())["ok"] and d.battle_kind == "legend", "boss")
	ok(GameCreative.run_command(d, "kill_all")["ok"] and d.battle == null, "kill_all in a fight")
	ok(not GameCreative.run_command(d, "boss nope")["ok"], "boss: an unknown legend")
	ok(GameCreative.run_command(d, "torch")["ok"] and d.state == "succession", "torch")
	ok(not GameCreative.run_command(dyn(), "gold 5")["ok"], "the console refuses an ordinary house")
	# every command is reached by a test above
	for c in GameCreative.COMMANDS:
		ok(GameCreative.data()["commands"].has(c), "the command %s is in the data" % c)


# ---------------------------------------------------------------- saving and replays

func test_saving() -> void:
	var plain := dyn()
	ok(not plain.to_dict().has("creative"), "a plain house saves no key")
	var d := god()
	GameCreative.set_unkillable(d, true)
	var back := GameDynasty.from_dict(JSON.parse_string(JSON.stringify(d.to_dict())))
	ok(back.creative == d.creative and GameCreative.god(back) and GameCreative.unkillable(back), "the switches come back with the save")
	ok(back.heir.unkillable, "and the heir is unkillable again")
	var raw := d.to_dict()
	raw["creative"] = {"peaceful": "yes", "free_building": 1, "flying": true, "no_time": true, "unkillable": true}
	var damaged := GameDynasty.from_dict(JSON.parse_string(JSON.stringify(raw)))
	ok(damaged.creative == {"no_time": true}, "damaged switches are dropped, and a tool switch without the god tools: %s" % str(damaged.creative))
	raw["creative"] = "everything"
	ok(GameDynasty.from_dict(JSON.parse_string(JSON.stringify(raw))).creative == {}, "a key that is not a list is none")
	raw.erase("creative")
	var old := GameDynasty.from_dict(JSON.parse_string(JSON.stringify(raw)))
	ok(old.creative == {} and not GameCreative.any(old) and not old.heir.unkillable, "an old save without the key is a plain house")
	raw["creative"] = {"peaceful": true}
	raw["hard"] = {"permadeath": true}
	ok(GameDynasty.from_dict(JSON.parse_string(JSON.stringify(raw))).creative == {}, "a save claiming both is hard-mode only")


func test_replay() -> void:
	var bl: String = GameData.traits_in(["bloodline"])[0]
	var rec := GameReplay.begin(31, "Ann", "warrior", bl, "human", GameSex.FEMALE, 5, {}, "", {"peaceful": true, "no_time": false})
	ok(rec.start.get("creative") == {"peaceful": true} and GameCreative.peaceful(rec.dynasty), "a creative house's replay keeps the switches that are on")
	for i in 6:
		rec.do({"op": "bot_step"})
	var played := GameReplay.play(rec.to_dict())
	ok(played["ok"] and GameCreative.peaceful(played["dynasty"]), "and plays back as that house: %s" % str(played["error"]))
	var text := rec.to_text()
	var read := GameReplay.from_text(text)
	ok(read["ok"] and read["replay"]["start"]["creative"] == {"peaceful": true}, "through its text too")
	var plain := GameReplay.begin(31, "Ann", "warrior", bl, "human", GameSex.FEMALE, 5)
	ok(not plain.start.has("creative"), "a plain replay has no key")
	for i in 6:
		plain.do({"op": "bot_step"})
	ok(GameReplay.play(plain.to_dict())["ok"], "and plays as before")
	for bad in [{"fly": true}, {"peaceful": false}, "all", {"peaceful": 1}]:
		var rd := rec.to_dict()
		rd["start"]["creative"] = bad
		var c := GameReplay.check(rd)
		ok(not c["ok"] and "creative" in str(c["error"]), "a bad start is refused: %s" % str(c["error"]))
	var both := rec.to_dict()
	both["start"]["hard"] = {"permadeath": true}
	ok(not GameReplay.check(both)["ok"], "a start with hard mode beside creative is refused")
	var mixed := GameReplay.begin(31, "Ann", "warrior", bl, "human", GameSex.FEMALE, 5, {"permadeath": true}, "", {"peaceful": true})
	ok(mixed.start.has("hard") and not mixed.start.has("creative"), "recording both keeps hard mode only")


func test_challenge_record() -> void:
	var d := god()
	ok(not GameLegacyPlay.record("daily-77", 500, d) and GameLegacyPlay.best("daily-77") <= 0, "a creative house keeps no best score")
	ok(GameLegacyPlay.record("daily-77", 500, dyn()) and GameLegacyPlay.best("daily-77") == 500, "a plain house does")
	ok(GameLegacyPlay.record("daily-78", 5), "and with no house given, as before")


func test_autopilot() -> void:
	var d := dyn({}, 11)
	var guard := 0
	while d.gen < 3 and d.state != "ended" and guard < 4000:
		guard += 1
		if d.state == "succession":
			GameBot.choose_best(d)
		elif d.state == "life":
			GameBot.step(d)
	ok(d.gen >= 2, "the autopilot lived some generations (%d)" % d.gen)
	ok(d.creative == {} and not d.to_dict().has("creative") and not d.heir.unkillable and not d.heir.xp_frozen, "and never met creative mode")


# ---------------------------------------------------------------- screens

func _frames(n: int = 3) -> void:
	for i in n:
		await process_frame


func _buttons(n: Node, out: Array) -> void:
	if n is Button and not n.is_queued_for_deletion():
		out.append(n)
	for c in n.get_children():
		if not c.is_queued_for_deletion():
			_buttons(c, out)


func _btn(host: Node, start: String) -> Button:
	var all: Array = []
	_buttons(host, all)
	for b in all:
		if (b as Button).text.begins_with(start):
			return b
	return null


func _text_in(n: Node, word: String) -> bool:
	if (n is Label or n is RichTextLabel) and str(n.text).contains(word):
		return true
	for c in n.get_children():
		if _text_in(c, word):
			return true
	return false


func _find(n: Node, script: Script) -> Node:
	for c in n.get_children():
		if c.get_script() == script and not c.is_queued_for_deletion():
			return c
	return null


func test_screens() -> void:
	_wipe()
	UiSettings.path = DIR + "settings.cfg"
	UiSettings.scale = 1.0
	UiSettings.force_mobile = 0
	UiSettings.force_touch = 0
	root.size = Vector2i(1280, 720)
	await _frames(2)
	var app := GameApp.new()
	app.death_panel_on = false
	root.add_child(app)
	await _frames(3)
	var title = app.current
	title._show_page("new")
	await _frames(2)
	var cb := _btn(title, "Creative mode")
	ok(cb != null and cb.text == "Creative mode: off", "the founding form has a Creative mode button, off")
	cb.pressed.emit()
	await _frames(3)
	var panel: Control = _find(title, CreativeModePanel)
	ok(panel != null and _text_in(panel, "Free building") and _text_in(panel, "God tools"), "it opens a panel naming the switches")
	_btn(panel, "Creative: everything on").pressed.emit()
	await _frames(3)
	ok(title.creative_opts == GameCreative.preset() and _btn(title, "Creative mode").text == "Creative mode: all switches", "the preset turns them all on")
	_btn(panel, "All off").pressed.emit()
	await _frames(3)
	ok(title.creative_opts == {}, "All off clears them")
	var ons: Array = []
	_buttons(panel, ons)
	ons.filter(func(b): return b.text == "On")[0].pressed.emit()   # free building
	await _frames(3)
	ok(title.creative_opts == {"free_building": true}, "one switch on: %s" % str(title.creative_opts))
	_btn(panel, "Creative: everything on").pressed.emit()
	await _frames(2)
	_btn(panel, "Done").pressed.emit()
	await _frames(3)
	ok(_find(title, CreativeModePanel) == null, "Done closes it")
	# beside hard mode it is shut, and says why
	title.hard_opts = {"permadeath": true}
	title._refresh()
	ok(title.creative_opts == {} and _btn(title, "Creative mode").text == "Creative mode: off", "choosing hard mode clears creative mode")
	var shut: Control = title._open_creative()
	await _frames(3)
	ok(_btn(shut, "Creative: everything on").disabled and _text_in(shut, "cannot also be a hard-mode house"), "and the panel is shut with the reason")
	shut.queue_free()
	title.hard_opts = {}
	title.creative_opts = GameCreative.preset()
	title._refresh()
	_btn(title, "Begin Dynasty").pressed.emit()
	await _frames(4)
	var d: GameDynasty = app.dynasty
	ok(d != null and d.creative == GameCreative.preset(), "Begin Dynasty founds a creative house")
	d.pending_event = {}
	app.show_state()
	await _frames(3)
	var life: Control = app.current
	ok(life.header.text.ends_with(GameCreative.text("mark")), "the life screen marks the house creative: %s" % life.header.text)
	var gb := _btn(life, "God Tools")
	ok(gb != null and not gb.disabled, "with a God Tools button")
	gb.pressed.emit()
	await _frames(3)
	var tools: Control = _find(life, CreativePanel)
	ok(tools != null and _text_in(tools, "Gold") and _text_in(tools, "Console"), "it opens the God Tools")
	var gold := d.heir.gold
	_btn(tools, "+100 gold").pressed.emit()
	await _frames(3)
	tools = _find(app.current, CreativePanel)
	ok(d.heir.gold == gold + 100 and tools != null and _text_in(tools, "falls from the sky"), "a button works and says so")
	tools.run("potions 2")
	await _frames(2)
	ok(_text_in(tools, "2 healing potions appear"), "the console runs a command and shows its answer")
	tools.run("fly")
	await _frames(2)
	ok(_text_in(tools, "'fly' is not a command"), "and an unknown command's reason")
	var search: LineEdit = tools.find_child("ItemSearch", true, false)
	search.text = "iron sword"
	search.text_changed.emit("iron sword")
	await _frames(2)
	ok(_btn(tools, "Give Iron Sword") != null, "the item search narrows the list")
	_btn(tools, "Give Iron Sword").pressed.emit()
	await _frames(2)
	ok("iron_sword" in d.heir.inventory, "and gives the item")
	_btn(tools, "Close").pressed.emit()
	await _frames(2)
	# in a fight the battle screen has a Win button: every foe falls and the fight ends as any win does
	d.auto_battle = false
	d.start_hunt("hunt")
	app.show_state()
	await _frames(4)
	var bv: Control = app.current
	var win: Button = bv.find_child("GodWin", true, false)
	ok(win != null, "a creative house's battle screen has a Win button")
	var b := d.battle
	win.pressed.emit()
	for i in 240:
		await process_frame
		if b.is_over() and not bv.busy:
			break
	ok(b.result == "victory" and b.enemies.all(func(e): return int(e["hp"]) <= 0), "it wins the fight through the screen")
	if d.battle != null:
		d.finish_battle()
	var plain := GameDynasty.new_game(8, "Bea", "warrior", "faetouched", "human")
	plain.pending_event = {}
	plain.auto_battle = false
	plain.start_hunt("hunt")
	app.dynasty = plain
	app.show_state()
	await _frames(4)
	ok(app.current.find_child("GodWin", true, false) == null, "an ordinary house's battle screen has none")
	plain.battle = null
	app.dynasty = d
	d.state = "life"
	# a creative house without the god tools: the button is shut
	d.creative.erase("god_tools")
	app.show_state()
	await _frames(3)
	ok(_btn(app.current, "God Tools") != null and _btn(app.current, "God Tools").disabled, "a creative house without god tools has the button shut")
	var np: Control = CreativePanel.new()
	np.dynasty = d
	app.current.add_child(np)
	await _frames(3)
	ok(_text_in(np, GameCreative.text("no_god_tools")) and _btn(np, "+100 gold") == null, "and the panel says why")
	np.queue_free()
	d.creative["god_tools"] = true
	# the open world's pause menu way
	app.show_sandbox()
	await _frames(4)
	var sbs: Control = app.current
	var over: Control = sbs.open_god_tools()
	await _frames(3)
	ok(over != null and over.sandbox == sbs.sb and _text_in(over, GameCreative.text("spawn_about_world")), "the open world opens the God Tools with the map")
	sbs.sb.creatures.clear()
	over._act(GameCreative.spawn(d, _creature(), over.sandbox))
	ok(sbs.sb.creatures.size() == 1, "and a creature called up stands on the map")
	over.queue_free()
	await _frames(2)
	# a plain house has no button
	app.new_game("Ann", "warrior", "noble", 9, "human")
	app.dynasty.pending_event = {}
	app.show_state()
	await _frames(3)
	ok(_btn(app.current, "God Tools") == null and not app.current.header.text.ends_with(GameCreative.text("mark")), "a plain house has no God Tools and no mark")
	app.queue_free()
	await _frames(2)
