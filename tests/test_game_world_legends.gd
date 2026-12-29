## The legends of the wide world (GameWorldLegends, data/world/world_legends.json): major, minor and lesser ones each have a lair, the same every
## time, on dry open ground clear of landmarks, moved with the Age or the years; none wakes by itself; Use asks once, then wakes, and Attack
## wakes; a champion is its rank's strength with its own name, patterns and phases; slain ones stay slain till their time is up; the far ones are
## left out of every older rule about legends; hearsay and the map's marks; the battle's new patterns (sweep, ward, mend); saving; the data checks.
## Run: godot --headless --path . -s res://tests/test_game_world_legends.gd
extends SceneTree

const L := preload("res://core/game/game_world_legends.gd")

var fails := 0
var checks := 0


func ok(cond: bool, what: String) -> void:
	checks += 1
	if not cond:
		fails += 1
		print("FAIL: ", what)


func _init() -> void:
	GameData.load_all()
	test_data()
	test_places()
	test_ground()
	test_settled()
	test_left_out()
	test_meeting()
	test_champion()
	test_major()
	test_patterns()
	test_hearsay()
	test_saved()
	print("%d checks, %d failures" % [checks, fails])
	quit(1 if fails > 0 else 0)


func dyn(sd: int = 77) -> GameDynasty:
	var d := GameDynasty.new_game(sd, "Tess", "warrior", "faetouched", "human")
	GameWorldGen.sync(d)
	return d


## A sandbox with the heir standing beside a lair.
func beside(d: GameDynasty, one: Dictionary) -> GameSandbox:
	var sb := GameSandbox.start(d)
	sb.creatures = []
	sb.heir = Vector2i(int(one["x"]) + 1, int(one["z"]))
	return sb


func home_lair(d: GameDynasty, rank: String) -> Dictionary:
	for one in L.near(d, 320.0, 320.0, 500.0):
		if str(one["rank"]) == rank:
			return one
	return {}


func test_data() -> void:
	ok(L.validate().is_empty(), "the data checks (%s)" % [L.validate()])
	var breaks := {"setting": func(x): x["settings"]["tries"] = 0, "power": func(x): x["power"]["minor"].erase("hp"), "layout": func(x): x["lairs"]["layouts"]["bones"][0] = "...",
		"glyph": func(x): x["lairs"]["legend"]["b"] = "no_glyph", "letter": func(x): x["lairs"]["layouts"]["bones"][0] = "Q......", "major": func(x): x["major"].erase("ysh"), "stranger": func(x): x["major"]["wolf"] = x["major"]["ysh"],
		"ring": func(x): x["major"]["ysh"]["ring"] = [3, 2], "biome": func(x): x["major"]["ysh"]["biomes"] = ["moon"], "lair": func(x): x["minor"]["grumm"]["lair"] = "sofa", "clue": func(x): x["minor"]["grumm"]["clue"] = "",
		"of": func(x): x["minor"]["grumm"]["of"] = "grimfang", "pattern": func(x): x["minor"]["grumm"]["patterns"] = ["dance"], "phase": func(x): x["minor"]["grumm"]["phases"] = [{"at": 0.5}],
		"count": func(x): x["lesser"]["count"] = [3, 2], "years": func(x): x["lesser"]["years"] = 0, "foe": func(x): x["lesser"]["foes"]["plains"] = ["sheep"], "names": func(x): x["lesser"]["first"] = ["A"], "text": func(x): x["text"].erase("sure")}
	for k in breaks:
		var x: Dictionary = L.data().duplicate(true)
		breaks[k].call(x)
		ok(not L.problems(x).is_empty(), "a broken %s is found" % k)
	for id in L.ids():
		ok(L.rank_of(id) in ["major", "minor"], "%s has a rank" % id)
	ok(L.rank_of("wolf") == "", "and a wolf has none")


func test_places() -> void:
	for sd in [77, 901, 5]:   # (5: a home far out at sea)
		var d := dyn(sd)
		var r := L.roster(d)
		ok(r.size() == L.ids().size(), "seed %d: every legend has a place in the world (%d)" % [sd, r.size()])
		var seen := {}
		for id in r:
			ok(r[id] == Vector2i.ZERO or not seen.has(r[id]), "seed %d: %s has its block to itself" % [sd, id])
			seen[r[id]] = true
			ok(not L.lair(d, id).is_empty(), "seed %d: %s has a lair" % [sd, id])
			ok(L.rank_of(id) == "minor" or r[id] != Vector2i.ZERO, "seed %d: %s, if major, is out in the wide world" % [sd, id])
		var was := r.duplicate()
		var lair_was := L.lair(d, "ysh").duplicate()
		L.reset()
		ok(L.roster(d) == was and L.lair(d, "ysh") == lair_was, "seed %d: and the same when asked afresh" % sd)
	var d := dyn()
	var one := L.lairs_in(d, Vector2i(2, 2)).filter(func(o): return str(o["rank"]) == "lesser")
	ok(one.size() in [1, 2], "a block has a lesser one or two (%d)" % one.size())
	d.world.year += 40.0
	var next := L.lairs_in(d, Vector2i(2, 2)).filter(func(o): return str(o["rank"]) == "lesser")
	ok(next.size() == one.size() and int(next[0]["period"]) == int(one[0]["period"]) + 1, "and forty years on, others in their place")
	ok(L.get_lair(d, "lair:nobody").is_empty() and L.get_lair(d, "lair:0,0:99").is_empty() and L.get_lair(d, "lm:1").is_empty() and L.get_lair(d, "lair:2,2:0").is_empty(), "an id that names nothing, or land not loaded, gives none")


func test_ground() -> void:
	for sd in [77, 901]:
		var d := dyn(sd)
		var all := L.near(d, 320.0, 320.0, 500.0)
		ok(all.size() >= 5, "seed %d: the home map has lairs of its own (%d)" % [sd, all.size()])
		for o in all:
			var w := "seed %d: %s" % [sd, o["name"]]
			ok(not GameWorldGen.water_at(sd, o["x"], o["z"]) and not GameWorldGen.in_anchor_ground(o["x"], o["z"]) and not GameGates.claims(d, o["x"], o["z"]) and GameFarmland.at(d, o["x"], o["z"]).is_empty(), "%s lies on dry ground of its own" % w)
			var rect := Rect2i(int(o["x"]) - 8, int(o["z"]) - 8, 16, 16)
			var gl := L.glyphs_in(d, rect)
			ok(gl.size() >= 6 and not gl.has(GameWorldGen.tile_key(o["x"], o["z"])), "%s has a ring round a bare middle (%d)" % [w, gl.size()])
	var d := dyn()
	var m := L.lair(d, "skarra")
	GameFarPlaces.follow(77, int(m["x"]), int(m["z"]))
	var at := L.get_lair(d, "lair:skarra")
	ok(not at.is_empty() and L._far(at, float(m["x"]), float(m["z"])) <= 60.0, "a far lair is on the ground once its land is loaded")
	ok(L.near(d, float(m["x"]), float(m["z"]), 60.0).any(func(o): return str(o["key"]) == "skarra"), "and is met by going there")
	GameFarPlaces.follow(77, 320, 320)


func test_settled() -> void:
	var d := dyn()
	var one := home_lair(d, "lesser")
	ok(L.near(d, float(one["x"]), float(one["z"]), 4.0).size() == 1, "a lair on wild ground is there")
	var id := GameSettle.id_of({"x": int(one["x"]) + 20, "z": int(one["z"])})
	d.kingdom = {"holdings": [{"id": id, "site": {}}]}
	ok(GameSettle.all(d).size() == 1 and L.near(d, float(one["x"]), float(one["z"]), 4.0).is_empty(), "and gone once the family has a town beside it")


func test_left_out() -> void:
	var d := dyn()
	ok(d.stirring_legends().all(func(c): return not bool(c.get("far", false))) and d.stirring_legends().size() == 1, "the older rules know only the older legends")
	ok(L.awake(d).size() == 6, "six more are awake from the first generation")
	ok(int(GameCreative.legend_list()["total"]) == 11, "the creative list has all eleven")


func test_meeting() -> void:
	var d := dyn()
	var one := home_lair(d, "minor")
	var sb := beside(d, one)
	var a := L.agents(sb)
	ok(a.any(func(x): return str(x["uid"]) == str(one["id"]) and str(x["name"]) == str(one["name"])), "the sleeper is seen in its lair")
	ok(sb.landmark_dwellers().any(func(x): return str(x["uid"]) == str(one["id"])), "and the screen draws it")
	ok(sb.place_line().contains(str(one["name"])), "the hint names it (%s)" % sb.place_line())
	for i in 40:
		sb.step()
	ok(d.battle == null, "it sleeps on, however long the heir stands there")
	sb.heir = Vector2i(int(one["x"]) + 1, int(one["z"]))
	var said := L.use(sb)
	ok(bool(said["ok"]) and d.battle == null and str(said["text"]).contains(str(one["name"])), "Use asks first (%s)" % said)
	said = L.use(sb)
	ok(bool(said["ok"]) and d.battle != null and str(d.battle.enemies[0]["name"]) == str(one["name"]), "and wakes it the second time")
	ok(L.heard(d, str(one["key"])), "and the family knows of it")
	d.battle.result = "victory"
	d.battle.enemies[0]["hp"] = 0
	var gold: int = d.heir.inventory.size() + d.heir.gold
	d.finish_battle()
	sb.after_fight()
	ok(L.is_slain(d, one) and int(d.world_legends["won"]) == 1 and d.slain_bosses.is_empty(), "slain, it is slain, and no legend of old is")
	ok(d.heir.inventory.size() + d.heir.gold > gold, "and it pays")
	ok(L.use(sb).is_empty() and not L.agents(sb).any(func(x): return str(x["uid"]) == str(one["id"])), "its lair is empty")
	ok(L.hint(sb).contains("empty"), "and the hint says so")
	ok(not bool(L.wake(sb, str(one["id"]))["ok"]), "nor can it be woken again")
	ok(GameAchievements.count(d, "champions") == 1.0, "the milestones count it")
	d.gen += 1100
	d.world.year += 150.0
	ok(not L.is_slain(d, L.lair(d, str(one["key"]))), "till years have passed")
	# a lesser one, by Attack, and fled from
	d = dyn()
	one = home_lair(d, "lesser")
	sb = beside(d, one)
	var hit := GameAttack.attack(sb, {"kind": "creature", "uid": one["id"], "site": one["id"], "name": one["name"]})
	ok(d.battle != null, "Attack wakes one at once (%s)" % [hit])
	if d.battle != null:
		d.battle.result = "fled"
		d.finish_battle()
		sb.after_fight()
	ok(not L.is_slain(d, one) and d.world_legends.is_empty(), "fled from, it is still there, and a lesser one is not put on the map")
	sb = beside(d, one)
	ok(L.news(sb).contains(str(one["name"])) and L.news(sb) == "", "one near by is told of, once")


func test_champion() -> void:
	var d := dyn()
	for id in L.data()["minor"]:
		var m := L.minor(id)
		var one := {"rank": "minor", "legend": id, "of": m["of"], "name": m["name"], "key": id, "roll": 5, "period": 1}
		ok(L.level_of(d, one) == maxi(int(m["level"]), d.heir.level + 2), "%s is met at its own level" % id)
		var b := d.start_champion(str(m["of"]), L.level_of(d, one), one)
		var e: Dictionary = b.enemies[0]
		ok(b.variety and str(e["name"]) == str(m["name"]) and not bool(e["boss"]) and str(e["id"]) == str(m["of"]), "%s is a %s with a name" % [id, m["of"]])
		ok(e["v"]["pt"].keys().all(func(p): return p in m["patterns"]) and e["v"]["pt"].size() == (m["patterns"] as Array).size(), "%s has its patterns" % id)
		ok(GameVariety.boss_index(b) == 0 and str(GameVariety.intro(b).get("epithet", "")) == str(m["epithet"]), "%s has a title card" % id)
		var foes := b.enemies.size()
		e["hp"] = 1
		GameVariety.begin_turn(b, 0)
		ok(int(e["v"]["phase"]) == (m["phases"] as Array).size() and b.enemies.size() >= foes, "%s goes through its phases" % id)
		e["hp"] = 0
		b.result = "victory"
		ok(str(GameVariety.victory_beat(d, b, 0).get("title", "")).contains(str(m["name"])), "%s has a fall of its own" % id)
		d.battle = null
	ok(d.start_champion("nobody", 3, {"rank": "minor"}) == null, "no such creature, no fight")
	var weak := L.champion_def(GameCombat.creature_def("wolf"), "lesser")
	ok(int(weak["hp"]) == int(L.power("lesser")["hp"]) and int(GameCombat.creature_def("wolf")["hp"]) == 50, "a champion's strength is its rank's, and the wolf's is its own")


func test_major() -> void:
	var d := dyn()
	for id in L.data()["major"]:
		var c := GameCombat.creature_def(id)
		var b := d.start_legend_at(id, true)
		ok(b != null and bool(b.enemies[0]["boss"]) and int(b.enemies[0]["level"]) == int(c["min_level"]) and not (b.enemies[0]["v"]["pt"] as Dictionary).is_empty(), "%s fights as a legend, with a pattern from the start" % id)
		b.enemies[0]["hp"] = 0
		b.result = "victory"
		d.finish_battle()
		ok(d.slain_bosses.has(id) and d.start_legend_at(id, true) == null, "%s, slain, stays so" % id)
		ok(d.heirlooms.any(func(h): return str(h["name"]) == str(c["heirloom"])), "%s leaves its heirloom" % id)
	ok(L.awake(d).is_empty() and GameAchievements.count(d, "legends") == 6.0, "all six can be slain, and count")


## A fight with one foe that has `pat`, the heir too strong to fall.
func duel(pat: String) -> GameBattle:
	var d := dyn()
	d._begin_battle([d.foe_for("ogre", 1)], "hunt")
	var b := d.battle
	b.variety = true
	b.enemies[0]["max_hp"] = 5000
	b.enemies[0]["hp"] = 4000
	b.enemies[0]["atk"] = 1.0
	GameVariety.add_pattern(d, b.enemies[0], pat, GameVariety.keyed(1, "test", [pat]))
	return b


func test_patterns() -> void:
	var b := duel("mend")
	var e: Dictionary = b.enemies[0]
	GameVariety._mend(b, 0, e)
	ok(int(e["hp"]) == 4000 + int(round(5000.0 * float(GameVariety.pattern("mend")["share"]))), "mend: its wounds close (%d)" % e["hp"])
	var was := int(e["hp"])
	b.apply_status(b.enemy_ref(0), "burn", 0.1, 3)
	GameVariety._mend(b, 0, e)
	ok(int(e["hp"]) == was, "but not while it burns")
	b.remove_status(b.enemy_ref(0), "burn")
	e["hp"] = e["max_hp"]
	GameVariety._mend(b, 0, e)
	ok(int(e["hp"]) == int(e["max_hp"]), "nor past whole")
	for pat in ["sweep", "ward"]:
		b = duel(pat)
		e = b.enemies[0]
		var warned := -1
		var struck := -1
		for t in range(1, 14):
			b.turn = t
			b.events.clear()
			b.heir.hp = b.heir.max_hp()
			var acted: bool = GameVariety.act(b, 0)
			if b.events.any(func(ev): return str(ev["type"]) == "wind_up" and str(ev["pattern"]) == pat):
				warned = t
			elif warned >= 0 and acted:
				struck = t
				break
		ok(warned > 0 and struck == warned + 1, "%s is announced, then lands the round after (%d, %d)" % [pat, warned, struck])
		ok(not b.has_status(b.enemy_ref(0), "shield"), "%s leaves no ward behind" % pat)
	b = duel("ward")
	for t in range(1, 14):
		b.turn = t
		GameVariety.act(b, 0)
		if b.has_status(b.enemy_ref(0), "shield"):
			b.remove_status(b.enemy_ref(0), "shield")
			b.turn = t + 1
			GameVariety.act(b, 0)
			break
	ok(b.has_status(b.enemy_ref(0), "vulnerable"), "a ward that is broken leaves the foe open")


func test_hearsay() -> void:
	var d := dyn()
	ok(L.markers(d).is_empty() and L.map_lines(d) == [L.text("map_none")] and d.world_legends.is_empty(), "nothing is heard of at first")
	var told := {}
	for day in 60:
		var one := L.rumour(d, "hearthmere", day)
		ok(not one.is_empty() and str(one["clue"]) != "" and str(one["rank"]) != "lesser", "day %d: a legend to tell of" % day) if day < 3 else null
		L.hear(d, one)
		told[str(one["key"])] = true
	ok(told.size() == L.ids().size(), "asked often enough, they tell of every one (%d)" % told.size())
	ok(L.markers(d).size() == told.size() and L.map_lines(d).size() == int(L.setting("line_most")) + 1, "all marked on the map, the first few listed")
	for id in L.ids():
		if L.rank_of(id) == "major":
			d.slain_bosses[id] = 1
		else:
			d.world_legends["slain"] = d.world_legends.get("slain", {})
			d.world_legends["slain"][id] = L.period(d, "minor")
	ok(L.rumour(d, "hearthmere", 1).is_empty() and L.markers(d).all(func(m): return bool(m["slain"])), "with every one slain there is none to tell of")
	d.gen += 1100
	d.world.year += 150.0
	ok(L.markers(d).is_empty(), "another Age, and nothing is known of its legends")


func test_saved() -> void:
	var d := dyn()
	ok(not d.to_dict().has("world_legends"), "a family that has heard of none saves nothing")
	L.hear(d, L.lair(d, "ysh"))
	d.world_legends["slain"] = {"grumm": 1, "0,0:1": 0}
	d.world_legends["won"] = 2
	var back: GameDynasty = GameDynasty.from_dict(JSON.parse_string(JSON.stringify(d.to_dict())))
	ok(back.world_legends == d.world_legends, "what is known and slain comes back (%s)" % back.world_legends)
	ok(L.load_state({"heard": {"nobody": 1, "ysh": "x"}, "slain": {"far:1": 1, "ysh": 1, "a,b:c": 2}, "won": -1}).is_empty() and L.load_state([]).is_empty() and L.load_state(null).is_empty(), "a broken save is cleaned")
