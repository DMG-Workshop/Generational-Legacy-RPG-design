## Mod rules (core/game/game_rules.gd, data/rules/rules.json): each trigger fires and each effect works; conditions
## true and false; the dice are keyed on the seed (same seed, same outcome; the dynasty's dice untouched); once-only
## rules fire once and survive a save and load, a damaged saved state is dropped; validate() names every kind of bad
## rule; names outside the allowed set are refused (no way to reach the OS, files or other code); with the shipped
## empty rules nothing moves; and a mod's rules reach GameRules through GameMods.
## Run: godot --headless --path . -s res://tests/test_game_rules.gd
extends SceneTree

const EXAMPLE := "res://examples/mods/moonlit_steel"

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
	GameMods.only = []
	GameMods.reset()
	GameRules.reset()
	test_shipped_empty()
	test_conditions()
	test_unsafe_refused()
	test_triggers()
	test_effects()
	test_chance_keyed()
	test_once_and_saves()
	test_validate()
	test_nothing_moves()
	test_mod_reaches_rules()
	GameMods.only = []
	GameMods.reset()
	GameRules.reset()
	GameRules.enabled = true
	print("rules tests: %d checks, %d failures" % [checks, fails])
	quit(1 if fails > 0 else 0)


## Sets the rules in play for a test (the file's settings and text kept).
func _with(list: Array) -> void:
	GameRules.reset()
	var base: Dictionary = GameRules.data().duplicate(true)
	base["rules"] = list
	GameRules._cache = base


func _house(seed_value: int = 11) -> GameDynasty:
	var d := GameDynasty.new_game(seed_value, "Tess", "warrior", "faetouched", "human")
	d.pending_event = {}
	return d


func _said(d: GameDynasty, bit: String) -> bool:
	return d.journal.any(func(l): return str(l).contains(bit))


func test_shipped_empty() -> void:
	GameRules.reset()
	ok(GameRules.rules().is_empty(), "the game ships no rules")
	ok(GameRules.validate().is_empty(), "and its rules file passes: %s" % str(GameRules.validate()))
	var d := _house()
	ok(not d.to_dict().has("rules"), "a save gets no rules key")


func test_conditions() -> void:
	var d := _house()
	d.heir.gold = 600
	d.set_flag("met_the_moon")
	ok(GameRules.holds(d, ""), "an empty condition holds")
	ok(GameRules.holds(d, "gold > 500"), "gold > 500 holds with 600")
	ok(not GameRules.holds(d, "gold > 700"), "gold > 700 does not")
	ok(GameRules.holds(d, "gold >= 600 and not (level > 50) or false"), "and, not, or and brackets")
	ok(GameRules.holds(d, "has_flag('met_the_moon') and not has_flag(\"other\")"), "has_flag reads the story flags")
	ok(GameRules.holds(d, "generation == 1 and year >= 1 and age > 0"), "generation, year and age")
	ok(GameRules.holds(d, "place == '%s' and class == 'warrior' and race == 'human'" % d.world.location), "text values compare")
	ok(GameRules.holds(d, "gold / 2 - 100 == 200 and max(level, 3) == 3 and min(1, 2) * -1 == -1"), "arithmetic and min/max")
	ok(GameRules.holds(d, "house('smithy') == 0 and visited('%s')" % d.world.location), "house levels and visited places")
	ok(GameRules.holds(d, "hp_share > 0 and party >= 0 and roster == 0 and battles_won == 0 and hunts == 0 and potions >= 0"), "the rest of the values read")
	ok(GameRules.holds(d, "gold / 0 == 0"), "a division by nothing is 0, never a crash")
	ok(not GameRules.holds(d, "gold >"), "a broken condition never holds")


func test_unsafe_refused() -> void:
	var bad := {
		"OS.execute('rm', [])": "not allowed",
		"quit()": "unknown function 'quit'",
		"load('res://x.gd')": "unknown function 'load'",
		"FileAccess.open('user://a', 1)": "not allowed",
		"os": "unknown value 'os'",
		"self": "unknown value 'self'",
		"seed_value > 0": "unknown value 'seed_value'",
		"rng > 0": "unknown value 'rng'",
		"heir.gold > 0": "not allowed",
		"get('gold') > 0": "unknown function 'get'",
		"has_flag(1)": "has_flag needs text",
		"gold > 'rich'": "compares a number with text",
		"gold": "must be true or false",
		"1 < 2 < 3": "chained",
		"(gold > 1": "not closed",
		"place < 'a'": "needs numbers",
		"house('moat') > 1": "no track 'moat'",
		"min(1)": "takes 2 values",
		"'open": "not closed",
		"gold > 1 ; quit()": "not allowed",
		"gold > 1 and": "ends too soon",
	}
	for src in bad:
		var p := GameRules.parse(src)
		ok(not p["ok"] and str(p["error"]).contains(bad[src]), "'%s' is refused (%s): %s" % [src, bad[src], p["error"]])
	var deep := "not ".repeat(40) + "true"
	ok(not GameRules.parse(deep)["ok"], "a condition nested too deeply is refused")
	ok(not GameRules.parse("gold > 1 and ".repeat(60) + "true")["ok"], "and one too long")
	for n in GameRules.VALUES:
		ok(GameRules.parse("%s == %s" % [n, n])["ok"], "every listed value is read: %s" % n)


func test_triggers() -> void:
	_with([
		{"id": "t_year", "when": "year", "then": [{"say": "year rule"}], "text": "A year turns for {heir}."},
		{"id": "t_won", "when": "battle_won", "then": [{"say": "won rule"}], "text": "Won."},
		{"id": "t_lost", "when": "battle_lost", "then": [{"say": "lost rule"}], "text": "Lost."},
		{"id": "t_succ", "when": "succession", "then": [{"say": "succession rule {gen}"}], "text": "A new heir."},
		{"id": "t_arrive", "when": "arrive", "then": [{"say": "arrive rule"}], "text": "Arrived at {place}."},
	])
	var d := _house()
	var msgs := d.pass_time(2.0, [])
	ok(msgs.filter(func(m): return m == "year rule").size() == 2, "year fires once for each whole year")
	var half := d.pass_time(0.5, [])
	var half2 := d.pass_time(0.5, [])
	ok(not half.has("year rule") and half2.has("year rule"), "and once when two halves make a year")
	d.start_hunt("hunt")
	d.battle.result = "victory"
	var won := d.finish_battle()
	ok(won.has("won rule") and not won.has("lost rule"), "battle_won fires after a win")
	var lost_ok := false
	for s in range(1, 40):
		var e := _house(s)
		e.start_hunt("hunt")
		e.battle.result = "defeat"
		var lost := e.finish_battle()
		if e.state == "life":
			lost_ok = lost.has("lost rule") and not lost.has("won rule")
			break
	ok(lost_ok, "battle_lost fires after a defeat the heir lives through")
	var to: String = d.world.roads(d.world.location, d.flags)[0]["to"]
	var arrived := d.travel(to)
	ok(arrived.has("arrive rule") and _said(d, "Arrived at %s." % GameWorld.place(to)["name"]), "arrive fires on a journey, with {place} filled")
	var s := _house(5)
	var guard := 0
	while s.gen < 2 and guard < 4000:
		guard += 1
		if s.state == "succession":
			s.choose_heir(0)
		else:
			GameBot.step(s)
	ok(s.gen == 2 and _said(s, "succession rule 2") and _said(s, "A new heir."), "succession fires for the new heir")
	GameRules.reset()


func test_effects() -> void:
	var item_id: String = GameData.items.keys()[0]
	_with([{"id": "e_all", "when": "year", "then": [{"gold": 25}, {"xp": 100000}, {"heal": 1.0}, {"flag": "rule_flag"}, {"event": "tavern_brawl"}, {"item": item_id}, {"say": "said by {house}"}], "text": "All."}])
	var d := _house()
	d.heir.hp = 1
	var gold := d.heir.gold
	var level := d.heir.level
	var msgs: Array = []
	GameRules.fire(d, "year", msgs, "year:1")
	ok(msgs.has("All.") and _said(d, "All."), "the rule's text is told, in the journal too")
	ok(d.heir.gold == gold + 25, "gold is given")
	ok(d.heir.level > level, "xp is given (and a level told)")
	ok(d.heir.hp > 1, "heal mends the heir")
	ok(d.flags.has("rule_flag"), "flag sets a story flag")
	ok(str(d.pending_event.get("id", "")) == "tavern_brawl" and str(d.pending_event.get("source", "")) == "rule", "event begins an event")
	ok(d.heir.inventory.has(item_id), "item gives an item")
	ok(msgs.has("said by %s" % d.dynasty_name), "say tells a line")
	d.pending_event = {"id": "noble_supper", "heir": d.heir.id, "place": d.world.location, "source": "explore", "stage": "choose"}
	GameRules.fire(d, "year", [], "year:2")
	ok(str(d.pending_event["id"]) == "noble_supper", "an event never replaces one that is waiting")
	_with([{"id": "e_poor", "when": "year", "then": [{"gold": -1000000}], "text": "Robbed."}])
	var p := _house()
	GameRules.fire(p, "year", [], "year:1")
	ok(p.heir.gold == 0, "gold never goes below 0")
	GameRules.reset()


func test_chance_keyed() -> void:
	_with([{"id": "c_half", "when": "year", "chance": 0.5, "then": [{"say": "coin"}], "text": "Heads."}])
	var a := _house(21)
	var b := _house(21)
	var ra := a.pass_time(30.0, [])
	var rb := b.pass_time(30.0, [])
	var n := ra.filter(func(m): return m == "coin").size()
	ok(ra == rb, "the same seed gives the same outcome")
	ok(n > 3 and n < 27, "a chance of a half fires about half the years (%d of 30)" % n)
	_with([])
	var c := _house(21)
	var rc := c.pass_time(30.0, [])
	ok(a.rng.state == c.rng.state, "the rule's dice leave the dynasty's untouched")
	var d1 := GameRules.dice(a, "c_half", "year:3").randf()
	ok(d1 == GameRules.dice(b, "c_half", "year:3").randf() and d1 != GameRules.dice(a, "c_half", "year:4").randf(), "dice keyed on the seed, the rule and the moment")
	_with([{"id": "c_never", "when": "year", "chance": 0.0, "then": [{"say": "never"}], "text": "Never."}, {"id": "c_cond", "when": "year", "if": "gold > 100000000", "then": [{"say": "rich"}], "text": "Rich."}])
	var e := _house(21)
	var re := e.pass_time(5.0, [])
	ok(not re.has("never") and not re.has("rich"), "a chance of 0 and a false condition never fire")
	GameRules.reset()


func test_once_and_saves() -> void:
	_with([{"id": "o_once", "when": "year", "once": true, "then": [{"say": "only once"}], "text": "Once."}])
	var d := _house()
	var msgs := d.pass_time(5.0, [])
	ok(msgs.filter(func(m): return m == "only once").size() == 1, "a once rule fires once")
	ok(d.to_dict().get("rules", {}) == {"once": ["o_once"]}, "and is saved")
	var back := GameDynasty.from_dict(JSON.parse_string(JSON.stringify(d.to_dict())))
	ok(back.rule_state == {"once": ["o_once"]}, "and loaded")
	ok(not back.pass_time(3.0, []).has("only once"), "and does not fire again after a load")
	var fresh := _house()
	ok(not fresh.to_dict().has("rules"), "an old save (no rules key) loads with nothing remembered")
	var old := GameDynasty.from_dict(JSON.parse_string(JSON.stringify(fresh.to_dict())))
	ok(old.rule_state.is_empty(), "and stays clean")
	ok(GameRules.load_state("junk") == {} and GameRules.load_state({"once": "x"}) == {} and GameRules.load_state({"once": [1, true, null]}) == {}, "a damaged state is dropped")
	ok(GameRules.load_state({"once": ["a", "a", 5, "Bad Id", "b"]}) == {"once": ["a", "b"]}, "and a damaged entry, keeping the rest")
	GameRules.reset()


func test_validate() -> void:
	var good := {"id": "v_good", "when": "year", "if": "gold > 10", "chance": 0.5, "once": true, "then": [{"gold": -5}], "text": "Fine."}
	ok(GameRules.rule_problems(good).is_empty(), "a sound rule passes: %s" % str(GameRules.rule_problems(good)))
	var raid_id := ""
	for e in GameData.events:
		if bool(e.get("raid", false)):
			raid_id = str(e["id"])
			break
	var cases := [
		[{"when": "moonrise"}, "unknown trigger"],
		[{"if": "gold >> 1"}, "condition is refused"],
		[{"if": "wealth > 1"}, "unknown value 'wealth'"],
		[{"if": "tithe(1)"}, "unknown function 'tithe'"],
		[{"then": [{"curse": 1}]}, "unknown effect 'curse'"],
		[{"then": [{"gold": "lots"}]}, "gold must be a whole number"],
		[{"then": [{"gold": 1.5}]}, "gold must be a whole number"],
		[{"then": [{"xp": -3}]}, "xp must be a whole number above 0"],
		[{"then": [{"heal": 2}]}, "heal must be a share"],
		[{"then": [{"flag": "Bad Flag"}]}, "flag must be a flag name"],
		[{"then": [{"event": "no_such_event"}]}, "no event 'no_such_event'"],
		[{"then": [{"event": raid_id}]}, "is a raid"],
		[{"then": [{"item": "no_such_item"}]}, "no item 'no_such_item'"],
		[{"then": [{"say": ""}]}, "say must be a line of text"],
		[{"then": [{"gold": 1, "xp": 1}]}, "one key"],
		[{"then": []}, "at least one effect"],
		[{"then": [{"say": "x"}, {"say": "x"}, {"say": "x"}, {"say": "x"}, {"say": "x"}, {"say": "x"}, {"say": "x"}, {"say": "x"}, {"say": "x"}]}, "more than 8 effects"],
		[{"chance": 1.5}, "chance must be a number from 0 to 1"],
		[{"chance": -0.1}, "chance must be a number from 0 to 1"],
		[{"chance": "often"}, "chance must be a number from 0 to 1"],
		[{"text": ""}, "no text"],
		[{"text": "Hello {stranger}"}, "unknown placeholder {stranger}"],
		[{"once": "yes"}, "once must be true or false"],
		[{"id": "Bad Id"}, "its id must be"],
		[{"after": "x"}, "unknown key 'after'"],
	]
	for c in cases:
		var r: Dictionary = good.duplicate(true)
		r.merge(c[0], true)
		var found := GameRules.rule_problems(r)
		ok(found.any(func(p): return str(p).contains(c[1])), "validate catches %s: %s" % [c[1], str(found)])
	var missing: Dictionary = good.duplicate(true)
	missing.erase("text")
	ok(GameRules.rule_problems(missing).any(func(p): return str(p).contains("no text")), "a rule with no text is refused")
	ok(not GameRules.rule_problems("a rule").is_empty(), "a rule that is not a table is refused")


func test_nothing_moves() -> void:
	GameRules.reset()
	var runs: Array = []
	for on in [true, false]:
		GameRules.enabled = on
		var d := _house(8)
		var guard := 0
		while d.gen < 3 and guard < 6000 and d.state != "ended":
			guard += 1
			if d.state == "succession":
				d.choose_heir(0)
			elif not GameBot.step(d) and d.state == "life":
				break
		runs.append([JSON.stringify(d.to_dict()), str(d.rng.state), d.gen])
		ok(d.rule_state.is_empty() and not d.to_dict().has("rules"), "the autopilot's house holds no rule state (hooks %s)" % ("on" if on else "off"))
	GameRules.enabled = true
	ok(int(runs[0][2]) >= 3, "the autopilot lived three generations")
	ok(runs[0][0] == runs[1][0] and runs[0][1] == runs[1][1], "with the shipped empty rules a life is exactly a life without the hooks")


func test_mod_reaches_rules() -> void:
	GameMods.only = [EXAMPLE]
	GameMods.reset()
	GameRules.reset()   # systems keep what they read: forget the game's own rules
	var ids: Array = GameRules.rules().map(func(r): return str(r["id"]))
	ok(ids.has("moonlit_tithe") and ids.has("moonlit_third_blood"), "the example mod's rules reach GameRules: %s" % str(ids))
	ok(GameRules.validate().is_empty(), "and pass the checks: %s" % str(GameRules.validate()))
	var d := _house(4)
	d.heir.gold = 100000
	var msgs: Array = []
	for y in range(1, 101):
		GameRules.fire(d, "year", msgs, "year:%d" % y)
	var tithes := msgs.filter(func(m): return str(m).contains("ask %s for a tithe" % d.heir.name)).size()
	ok(tithes > 2 and tithes < 25 and d.heir.gold == 100000 - 50 * tithes, "the tithe is asked of a rich heir some years (%d of 100)" % tithes)
	var poor := _house(4)
	poor.heir.gold = 100
	var none: Array = []
	for y in range(1, 101):
		GameRules.fire(poor, "year", none, "year:%d" % y)
	ok(none.is_empty(), "and never of a poor one")
	var dir := "user://test_rule_mods/bad_rules"
	DirAccess.make_dir_recursive_absolute(dir + "/data/rules")
	var f := FileAccess.open(dir + "/mod.json", FileAccess.WRITE)
	f.store_string(JSON.stringify({"id": "bad_rules", "name": "Bad Rules", "version": "1", "author": "Test", "description": "", "requires": []}))
	f.close()
	f = FileAccess.open(dir + "/data/rules/rules.json", FileAccess.WRITE)
	f.store_string(JSON.stringify({"rules": [{"id": "broken", "when": "dawn", "if": "OS.quit()", "then": [{"event": "nope"}], "text": "x"}]}))
	f.close()
	GameMods.only = [dir]
	GameMods.reset()
	var found := GameMods.check()
	ok(found.any(func(p): return str(p).contains("rules: rule broken: unknown trigger 'dawn'")) and found.any(func(p): return str(p).contains("not allowed")) and found.any(func(p): return str(p).contains("no event 'nope'")), "a mod with a bad rule is refused at start-up with the reasons: %s" % str(found.slice(0, 4)))
	DirAccess.remove_absolute(dir + "/data/rules/rules.json")
	DirAccess.remove_absolute(dir + "/data/rules")
	DirAccess.remove_absolute(dir + "/data")
	DirAccess.remove_absolute(dir + "/mod.json")
	DirAccess.remove_absolute(dir)
	DirAccess.remove_absolute("user://test_rule_mods")
	GameMods.only = []
	GameMods.reset()
	GameRules.reset()
