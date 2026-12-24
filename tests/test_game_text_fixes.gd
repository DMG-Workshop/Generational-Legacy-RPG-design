## Text slips a QA run found: counts of 1 read in the singular ("1 foe slain", "+1 potion", "1 tile"), names that start with a vowel
## take "an" (GameText.a_an), titles keep their data's casing (GameText.cap_first), no line says a thing that did not happen (healed 0,
## down 0 health, "stepped down" as a cause of death) and the God Tools' level and hour land where asked. Text only: no rule, number or die.
## Run: godot --headless --path . -s res://tests/test_game_text_fixes.gd
extends SceneTree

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
	GameDynasty.save_path = "user://test_text_fixes.json"
	GameMessages.problems.clear()
	test_helpers()
	test_filled_articles()
	test_death()
	test_creative()
	test_counts()
	test_articles()
	test_trials()
	test_houses()
	test_talk()
	test_inherited()
	ok(GameMessages.problems.is_empty(), "no line went missing: %s" % str(GameMessages.problems))
	print("text fixes tests: %d checks, %d failures" % [checks, fails])
	quit(1 if fails > 0 else 0)


func _dyn(seed_value: int = 7) -> GameDynasty:
	var d := GameDynasty.new_game(seed_value, "Tess", "warrior", "faetouched", "human")
	d.pending_event = {}
	return d


func test_helpers() -> void:
	for w in ["Alchemist", "Armorer", "Enchanter", "Artificer", "Inheritor", "Elixir", "Owlbear", "hour", "Heir"]:
		ok(GameText.a_an(w) == "an " + w, "an %s" % w)
	for w in ["Mage", "Tamer", "Rebel", "Unicorn", "Ewe", "one-eyed cat", "Scholar", "Healing Salve"]:
		ok(GameText.a_an(w) == "a " + w, "a %s" % w)
	ok(GameText.cap_first("the Keeper of the Blood") == "The Keeper of the Blood", "only the first letter is made a capital")
	ok(GameText.cap_first("") == "", "an empty line stays empty")


## Every line of data that puts "a" before a name reads right for every name: the trees and stumps, the things made, bought, built and found.
func test_filled_articles() -> void:
	ok(GameText.fill("A {tree} stump by a {tree}, {n} a {n}.", {"tree": "oak", "n": "yew"}) == "An oak stump by an oak, yew a yew.", "each article follows what fills it")
	ok(GameText.fill("Eva {tree}, a {missing}.", {"tree": "oak"}) == "Eva oak, a {missing}.", "only the article itself, and only of what is filled")
	for n in ["8", "11", "18", "80", "8,000", "11,000"]:
		ok(GameText.a_an(n) == "an " + n, "a number is read aloud: an %s" % n)
	for n in ["1,100", "110", "10", "7"]:
		ok(GameText.a_an(n) == "a " + n, "a number is read aloud: a %s" % n)
	var vowels := 0
	for sp in GameWoods.data()["species"]:
		var n := GameWoods.name_of(str(sp)).to_lower()
		var right := ("an " if n[0] in ["a", "e", "i", "o", "u"] else "a ") + n
		vowels += 1 if right.begins_with("an ") else 0
		ok(GameWoods.a_tree(str(sp)).to_lower() == right and GameWoods.a_tree(str(sp))[0] == "A", "a tree: %s" % GameWoods.a_tree(str(sp)))
		for st in ["stump", "sapling"]:
			var line := GameWoods.text(st, {"tree": n, "years": 2, "s": "s"})
			ok(line.to_lower().begins_with("%s %s." % [right, st]), "a %s: %s" % [st, line])
	ok(vowels >= 5, "(%d trees begin with a vowel)" % vowels)
	ok(GameBuild.text("placed", {"piece": "anvil"}) == "Built an anvil." and GameBuild.text("water", {"piece": "anvil"}).begins_with("An anvil") and GameBuild.text("placed", {"piece": "wall"}) == "Built a wall.", "what is built")
	ok(GameFrontier.text("fish_one", {"rarity": "uncommon", "name": "Eel"}) == "an uncommon Eel", "what is caught")
	ok(GameHall.text("child_intro", {"name": "Ann", "race": "Elf", "cls": "Mage"}) == "Ann, an Elf Mage.", "who is born")
	ok(GameTalk.text("warn.2", {"creature": "Ash Wyrm", "paces": 9, "dir": "north", "home": "town"}).begins_with("An Ash Wyrm"), "what is talked of")
	ok(GameMessages.text("life", "taught_only", {"classes": "Alchemist"}) == "Taught only to an Alchemist.", "who is taught")
	ok(GameMessages.text("life", "taught_only", {"classes": "Mage"}) == "Taught only to a Mage.", "(and another)")
	# no line anywhere is left to say "a" before a name that is filled with a plain format: the texts that do go through GameText.fill
	var plain: Array = []
	for f in DirAccess.get_files_at("res://core/game"):
		if not f.ends_with(".gd") or f == "game_ranch.gd":   # (a grown creature's line is written by the rules of a life, and a replay holds its words)
			continue
		var src := FileAccess.get_file_as_string("res://core/game/" + f)
		if not src.contains('return str(data()["text"][key]).format(vals)'):
			continue
		var at := src.find('const PATH := "')
		if at < 0:
			continue
		var path := src.substr(at + 15).get_slice('"', 0)
		if not path.ends_with(".json"):
			continue
		var texts: Dictionary = GameData.load_json(path).get("text", {})
		for k in texts:
			if typeof(texts[k]) == TYPE_STRING and (" " + str(texts[k])).to_lower().contains(" a {"):
				plain.append("%s: %s" % [f, k])
	ok(plain.is_empty(), "every such line of data is filled with its article: %s" % str(plain))


func test_death() -> void:
	var d := _dyn()
	d.heir.age = maxf(d.heir.age, d.heir.family_min_age())
	if not d.heir.family_founded:
		d.found_family()
	d.heir.battles_won = 1
	d.heir.kills = {"wolf": 1}
	d.heir.inventory = ["healing_salve"] if GameData.items.has("healing_salve") else [str(GameData.items.keys()[0])]
	d.killer_id = ""
	d._die("old age")
	var s := GameDeath.summary(d)
	var life: Array = s["sections"][0]["lines"]
	ok(str(life[0]) == "1 foe slain, 1 battle won.", "one foe, one battle: %s" % str(life[0]))
	var carries: Array = s["sections"][2]["lines"]
	ok(carries.any(func(l): return str(l) == "Their gear and 1 thing in the pack."), "one thing in the pack: %s" % str(carries))
	var many := _dyn(8)
	many.heir.battles_won = 0
	many.heir.kills = {"wolf": 3}
	many.killer_id = ""
	many._die("old age")
	ok(str(GameDeath.summary(many)["sections"][0]["lines"][0]) == "3 foes slain, 0 battles won.", "and the plural: %s" % str(GameDeath.summary(many)["sections"][0]["lines"][0]))
	# a hand-over is not a death
	var st := _dyn(9)
	st.killer_id = ""
	st._die("stepped down")
	var ss := GameDeath.summary(st)
	ok(not str(ss["how"]).contains("dies") and str(ss["how"]).contains("steps down"), "a step down is told as one: %s" % ss["how"])
	ok(not str(ss["killer"]).contains("stepped down.") and str(ss["killer"]).begins_with("Nothing killed me"), "and nothing killed them: %s" % ss["killer"])
	ok(not str(ss["title"]).contains("passed"), "nor have they passed: %s" % ss["title"])
	ok(GameDeath.validate().is_empty(), "the death data is sound: %s" % str(GameDeath.validate()))


func test_creative() -> void:
	var d := GameDynasty.new_game(5, "Tess", "warrior", "noble", "human", GameSex.FEMALE, "", {}, GameCreative.preset())
	d.pending_event = {}
	ok(GameCreative.text("potion_button_one") == "+1 potion" and GameCreative.text("potion_button", {"n": "5"}) == "+5 potions", "the potion buttons")
	ok(GameCreative.text("killed_one") == "1 creature vanishes from the world.", "one creature vanishes")
	ok(GameCreative.validate().is_empty(), "the creative data is sound: %s" % str(GameCreative.validate()))
	var h := d.heir
	h.level = 12
	ok(GameCreative.tool_error(d) == "", "a god house has the tools: %s" % GameCreative.tool_error(d))
	if GameCreative.tool_error(d) == "":
		var r := GameCreative.set_level(d, 10)
		ok(str(r.get("message", "")).contains("drops back to level 10") and h.level == 10, "level 10 from 12 drops back: %s" % str(r))
		r = GameCreative.set_level(d, 10)
		ok(str(r.get("message", "")).contains("already level 10"), "and level 10 at 10 says so: %s" % str(r))
		for hr in [22.0, 6.0, 13.0, 0.0]:
			GameCreative.set_hour(d, hr)
			var hh := "%02d:00" % int(hr)
			ok(GameDay.time_text(d).contains(hh), "time %d lands on %s: %s" % [int(hr), hh, GameDay.time_text(d)])


func test_counts() -> void:
	ok(GameCamp.text("status", {"rests": GameCamp.text("rests_one"), "cooks": GameCamp.text("meals_many", {"n": 2})}) == "The camp fire burns: 1 rest and 2 meals left.", "the camp's status")
	ok(GameCamp.validate().is_empty(), "the camp data is sound: %s" % str(GameCamp.validate()))
	ok(GameFishing.text("worms_one", {"heir": "Qa"}) == "Qa turns up a worm for bait.", "one worm")
	ok(GameFishing.validate().is_empty(), "the fishing data is sound")
	ok(GameRanch.age_line(1.0, "content") == "1 year old, content.", "one year old")
	ok(GameRanch.age_line(0.01, "content") == "Not a year old yet, content.", "a newborn: %s" % GameRanch.age_line(0.01, "content"))
	ok(GameRanch.age_line(4.0, "content") == "4 years old, content.", "four years old")
	ok(GameRanch.validate().is_empty(), "the ranch data is sound")
	ok(GameTravel.distance(0, "E") == "here" and GameTravel.distance(1, "NE") == "1 tile NE" and GameTravel.distance(1920, "E") == "1,920 tiles E", "distances")
	ok(GameWorldMap.text("town_key", {"name": "Hearthmere", "distance": GameTravel.distance(0, "E")}) == "Hearthmere (here)", "a town key where the heir stands")
	ok(GameWorldMap.text("town_key", {"name": "Kingshold", "distance": GameTravel.distance(192, "E")}) == "Kingshold (192 tiles E)", "a town key far off has its unit")
	ok(GameMapPins.line({"name": "Camp", "x": 11, "z": 10}, Vector2i(10, 10)) == "Camp: 1 tile E", "a pin a tile off: %s" % GameMapPins.line({"name": "Camp", "x": 11, "z": 10}, Vector2i(10, 10)))
	ok(GameMapPins.line({"name": "Camp", "x": 10, "z": 10}, Vector2i(10, 10)) == "Camp: here", "a pin underfoot")
	ok(GameTravel.validate().is_empty(), "the world map data is sound: %s" % str(GameTravel.validate()))
	ok(GameCraft.text("too_many", {"n": int(GameCraft.setting("max_essences"))}).contains("no more than %d essences" % int(GameCraft.setting("max_essences"))), "essences are counted whole")


func test_articles() -> void:
	ok(GameSubclass.text("already", {"a_name": GameText.a_an("Alchemist")}) == "Already an Alchemist.", "already an Alchemist")
	ok(GameSubclass.text("work_not_yours", {"a_name": GameText.a_an("Armorer")}) == "Only an Armorer can make that.", "only an Armorer")
	ok(GameSubclass.text("taken", {"h": "Tess", "a_name": GameText.a_an("Enchanter"), "gold": "10"}) == "Tess takes up the calling of an Enchanter for 10 gold.", "the calling of an Enchanter")
	ok(GameSubclass.validate().is_empty(), "the subclass data is sound")
	ok(GameMessages.text("life", "archetype_is", {"name": "Hestia", "a_archetype": GameText.a_an("Inheritor"), "desc": "x"}) == "Hestia is an Inheritor. x", "Hestia is an Inheritor")
	ok(GameDeath.text("fate", {"a_name": GameText.a_an("Inheritor")}).ends_with("will be an Inheritor."), "the death panel's fate line")


func test_trials() -> void:
	var hurt_id := ""
	for id in GameTrials.ids():
		if str(GameTrials.trial(str(id)).get("risk", {}).get("kind", "")) == "hurt":
			hurt_id = str(id)
			break
	ok(hurt_id != "", "some trial hurts")
	var d := _dyn()
	d.heir.hp = 1
	var line := GameTrials._setback(d, hurt_id)
	ok(not line.contains("down 0 health") and line.contains("no health left to lose") and d.heir.hp == 1, "a failure at 1 health loses none and says so: %s" % line)
	ok(GameTrials.text("retry_wait_one") == "Wait 1 more hour before trying again.", "one more hour")
	ok(GameTrials.text("not_ready_one", {"trial": "The Ordeal"}) == "The Ordeal is not over yet: 1 hour to go.", "one hour to go")
	ok(GameTrials.validate().is_empty(), "the trials data is sound: %s" % str(GameTrials.validate().slice(0, 3)))


func test_houses() -> void:
	ok(GameBloodline.text("match_faction", {"faction": "the Draconic Council"}) == "of a family of the Draconic Council", "a faction family")
	ok(GameBloodline.text("match_rival", {"house": "House Thornwood"}) == "of House Thornwood", "a rival house")
	ok(GameCouncil.text("panel_title", {"house": "Larkspur"}) == "The council of House Larkspur", "the council's title")
	var d := _dyn()
	for id in ["keeper", "steward", "marshal", "loremaster"]:
		var v := GameCouncil.advice(d, id)
		if v.is_empty() or not v.has("title"):
			continue
		var title := str(v["title"])
		ok(str(v["line"]).contains(GameText.cap_first(title)) and not str(v["line"]).contains("Of The"), "%s's title keeps its casing: %s" % [id, v["line"]])


func test_talk() -> void:
	var d := _dyn()
	var night_at := -1.0
	var day_at := -1.0
	var span := float(GameDay.setting("day_seconds"))
	for i in 48:
		d.world_seconds = span * float(i) / 48.0
		if GameDay.is_night(d) and night_at < 0.0:
			night_at = d.world_seconds
		if not GameDay.is_night(d) and day_at < 0.0:
			day_at = d.world_seconds
	d.world_seconds = night_at
	ok(GameTalk.call_group(d, "guard") == "call.guard.night", "a guard calls with a night line at night")
	d.world_seconds = day_at
	ok(GameTalk.call_group(d, "guard") == "call.guard", "and a plain one by day")
	for i in range(1, GameTalk.variants("call.guard") + 1):
		ok(not GameTalk.text("call.guard.%d" % i).contains("Evening"), "no day call says Evening")
	ok(GameTalk.call_group(d, "farmer") == "call.farmer", "a job with no timed calls keeps its own")
	ok(GameTalk.validate().is_empty(), "the talk data is sound: %s" % str(GameTalk.validate().slice(0, 3)))


func test_inherited() -> void:
	# "Inherited N gold" names what was inherited; a coming-of-age setback that took some of it is told in the same line
	# (the plain line, unchanged, when nothing was lost: seeded play's journal does not move)
	var saw_loss := false
	var saw_plain := false
	for seed_value in range(11, 60):
		var d := _dyn(seed_value)
		d.heir.age = maxf(d.heir.age, d.heir.family_min_age())
		if not d.heir.family_founded:
			d.found_family()
		d.heir.gold = 1000
		d.killer_id = ""
		d._die("old age")
		if d.state != "succession" or d.candidates.is_empty():
			continue
		d.candidates[0].fate_value = float(GameData.bal("fate_max")) if seed_value % 2 == 0 else float(GameData.bal("fate_min"))
		var at := d.journal.size()
		d.choose_heir(0)
		var after: Array = d.journal.slice(at)
		var lost := after.any(func(l): return str(l).contains("you lose"))
		var line := ""
		for l in after:
			if str(l).begins_with("Inherited "):
				line = str(l)
		if lost:
			saw_loss = true
			ok(line.contains("took") and line.ends_with("leaving %s." % GameText.num(d.heir.gold)), "a loss is told with what was inherited: %s" % line)
		elif line != "":
			saw_plain = true
			ok(line == "Inherited %s gold." % GameText.num(d.heir.gold), "no loss, the plain line: %s" % line)
		if saw_loss and saw_plain:
			break
	ok(saw_loss, "some coming of age took gold")
	ok(GameMessages.text("life", "inherited_gold_setback", {"gold": "100", "loss": "20", "left": "80"}) == "Inherited 100 gold; the setback at coming of age took 20 of it, leaving 80.", "the setback line")
