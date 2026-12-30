## Dungeons of several floors (GameDungeonFloors, data/world/dungeon_floors.json): how many each has, every lower floor laid out from
## the seed, whole and with its stairs, in new worlds and in old saves; going down and up with the party and the kept creatures; the
## marks of every floor kept through going out and through a save; a save made on a lower floor; stronger creatures, better chests and
## less light further down; the legend or a guardian on the last floor and nowhere else; the way out at the bottom; what the screens
## show; no die of the dynasty's drawn; and ways to break the data.
## Run: godot --headless --path . -s res://tests/test_game_dungeon_floors.gd
extends SceneTree

const F := preload("res://core/game/game_dungeon_floors.gd")
const Dungeon3D := preload("res://ui/play/world3d_dungeon.gd")
const MinimapPane := preload("res://ui/play/minimap_pane.gd")
const World3DView := preload("res://ui/play/world3d_view.gd")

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
	ok(F.validate().is_empty(), "the data is sound: %s" % str(F.validate()))
	test_ids()
	test_plans()
	test_stairs_walk()
	test_followers()
	test_marks()
	test_save_below()
	test_old_save()
	test_deeper()
	test_guardian()
	test_flee()
	test_replay()
	await test_views()
	test_breaks()
	print("dungeon floor tests: %d checks, %d failures" % [checks, fails])
	quit(1 if fails > 0 else 0)


func _dyn(gen: int = 60, seed_value: int = 7) -> GameDynasty:
	var d := GameDynasty.new_game(seed_value, "Tess", "warrior", "faetouched", "human")
	d.pending_event = {}
	d.gen = gen
	return d


func _go_in(d: GameDynasty, place: String) -> GameSandbox:
	var s := GameSandbox.start(d)
	var door: Dictionary = GameSpaces.space("world/" + place)["door"]
	s.heir = Vector2i(int(door["x"]), int(door["z"]))
	s.use()
	return s


func _down(s: GameSandbox) -> Dictionary:
	s.heir = F.stairs(s.space)["down"]
	return s.use()


func _to_bottom(s: GameSandbox) -> void:
	for i in F.count(GameDungeons.place_of(s.space)) - 1:
		_down(s)


func test_ids() -> void:
	var counts := {}
	for p in GameDungeons.dungeon_ids():
		var n := F.count(str(p))
		counts[n] = true
		ok(n >= 2 and n <= 5, "%s has %d floors" % [p, n])
		for i in range(1, n + 1):
			var sp := F.space_of(str(p), i)
			ok(GameDungeons.place_of(sp) == p and F.floor_of(sp) == i and GameSpaces.has(sp) and GameSpaces.kind(sp) == "interior" and GameSpaces.map_tile(sp) == GameSpaces.map_tile("world/" + str(p)), "%s is a floor of %s" % [sp, p])
			ok(F.title(sp).contains("floor %d of %d" % [i, n]), "and says so: %s" % F.title(sp))
		ok(not GameSpaces.has(F.space_of(str(p), n + 1)) and not GameDungeons.is_dungeon(F.space_of(str(p), n + 1)), "%s has no floor under its last" % p)
	ok(counts.size() >= 3, "dungeons differ in how deep they go")
	ok(F.count("goblin_warrens") < F.count("deepstone_halls") and F.count("deepstone_halls") < F.count("the_rift"), "the harder ones go deeper")
	ok(F.count("hearthmere") == 1 and not GameSpaces.has("world/hearthmere/floor2") and not GameSpaces.has("world/hollow_barrow/floor1") and not GameSpaces.has("world/hollow_barrow/floor02") and not GameSpaces.has("world/hollow_barrow/floorx"), "and nothing else has floors")
	ok(not GameSpaces.ids().any(func(id): return str(id).contains(F.SEP)), "the list of spaces is as it was")
	ok(F.floor_of_key("f3_2#0") == 3 and F.floor_of_key("forge_hall#1") == 1 and F.floor_of_key("f3_lair#boss#drop") == 3 and F.floor_of_key("far_2#1") == 1, "a key says its floor")


## Every floor of many worlds, new (delve_gen 1) and old (0): one piece, its stairs standing, rooms apart, no two floors alike.
func test_plans() -> void:
	var bad := {}
	var fell := 0
	var sigs := {}
	var made := 0
	for gen in [1, 0]:
		for s in range(1, 13):
			GameDungeonPlan.use(s * 7919 + 13, gen)
			for p in GameDungeons.dungeon_ids():
				for n in range(1, F.count(str(p)) + 1):
					var space := F.space_of(str(p), n)
					var walk := GameDungeons.walk_cells(space)
					var whole := 0
					var downs := 0
					var outs := 0
					for k in walk:
						whole += 1 if str(walk[k]) in GameInterior.WALKABLE else 0
						downs += 1 if str(walk[k]) == F.DOWN else 0
						outs += 1 if str(walk[k]) == F.OUT else 0
					var why := ""
					if GameInterior.reachable(walk).size() != whole:
						why = "not one piece"
					if downs != (1 if n < F.count(str(p)) or F.deep_stair(space) != F.NOWHERE else 0) or outs != (0 if n < F.count(str(p)) else 1):
						why = "%d stairs down, %d ways out" % [downs, outs]
					if n > 1:
						made += 1
						var plan := F.plan(str(p), n)
						fell += 1 if int(plan["attempt"]) < 0 else 0
						sigs[JSON.stringify([plan["rooms"], plan["doors"]])] = true
						for rm in plan["rooms"]:
							if F.floor_of_key(str(rm["id"])) != n:
								why = "a room of another floor"
						if not (GameDungeons.layout(space)["locks"] as Array).is_empty() or not (GameDungeons.layout(space)["people"] as Array).is_empty():
							why = "a lock or a person of the first floor"
					var st: Vector2i = F.stairs(space)["down"] if n < F.count(str(p)) else F.stairs(space)["out"]
					var lay := GameDungeons.layout(space)
					if GameDungeonArt.props(space).has(GameInterior.key(st.x, st.y)) or lay["reserved"].has(GameInterior.key(st.x, st.y)):
						why = "something stands on the stairs"
					if GameSpaces.room_at(space, st.x, st.y) == GameSpaces.entrance_room(space):
						why = "the stairs are by the way in"
					if why != "":
						bad["%s seed %d gen %d" % [space, s, gen]] = why
	ok(bad.is_empty(), "every floor is one piece with its stairs: %s" % str(bad))
	ok(fell == 0, "a plan always fits (%d fell back)" % fell)
	ok(sigs.size() * 2 == made, "no two of %d lower floors are alike, and an old save of a seed has the ones a new world of it has (%d)" % [made / 2, sigs.size()])
	GameDungeonPlan.use(5, 1)
	var a := JSON.stringify([F.plan("the_rift", 4), GameDungeons.layout("world/the_rift/floor4"), str(F.stairs("world/the_rift/floor4"))])
	F.forget()
	GameDungeons.forget_layout("world/the_rift/floor4")
	GameDungeonPlan.use(6, 1)
	F.plan("the_rift", 4)
	GameDungeonPlan.use(5, 1)
	ok(JSON.stringify([F.plan("the_rift", 4), GameDungeons.layout("world/the_rift/floor4"), str(F.stairs("world/the_rift/floor4"))]) == a, "and a floor is the same for the same seed")
	# the floor used when no plan fits
	for p in GameDungeons.dungeon_ids():
		for n in range(2, F.count(str(p)) + 1):
			var plain := F._plain(str(p), n)
			var lairs: Array = plain["rooms"].filter(func(rm): return str(rm["role"]) == "boss_lair")
			ok(lairs.size() == (1 if n == F.count(str(p)) else 0) and plain["rooms"].all(func(rm): return F.floor_of_key(str(rm["id"])) == n), "%s: the plain floor %d has a lair only at the bottom" % [p, n])


func test_stairs_walk() -> void:
	var d := _dyn()
	var s := _go_in(d, "hollow_barrow")
	var die := d.rng.state
	ok(s.place_line().contains("floor 1 of 3"), "the hint says the floor: %s" % s.place_line())
	s.heir = F.stairs(s.space)["down"]
	ok(s.place_line().contains("down to floor 2"), "and what the stairs are: %s" % s.place_line())
	var r := s.use()
	ok(r["ok"] and s.space == "world/hollow_barrow/floor2" and s.heir == GameInterior.entry() and str(r["text"]).contains("floor 2"), "Use goes down: %s" % r["text"])
	ok(s.interior.values().has(F.DOWN) and s.denizens.size() > 0 and s.denizens.all(func(a): return F.floor_of_key(str(a["key"])) == 2), "onto another floor with its own creatures")
	ok(s.place_line().contains("up to floor 1"), "the way in is the stairs up: %s" % s.place_line())
	ok(not s.climb(-1)["ok"] and not s.dig(0)["ok"], "(the open world's storeys and digging stay out of it)")
	s.use()
	ok(s.space == "world/hollow_barrow" and s.heir == F.stairs(s.space)["down"], "Use there goes back up, to the stairs the heir went down by")
	s.use()
	var last := _down(s)
	ok(s.space == F.last("hollow_barrow") and str(last["text"]).contains("bottom"), "and down to the last: %s" % last["text"])
	ok(GameSandbox.start(d) != null, "(another sandbox can be made)")
	s.heir = F.stairs(s.space)["out"]
	ok(s.place_line().contains("way straight out"), "the bottom has a way out: %s" % s.place_line())
	var door := GameSpaces.map_tile("world/hollow_barrow")
	var out := s.use()
	ok(out["ok"] and s.space == "world" and s.heir == door and s.denizens.is_empty(), "that leads to the dungeon's door on the open world: %s" % out["text"])
	ok(d.rng.state == die, "none of it draws a die of the dynasty's")
	# every way back up on foot, a floor at a time
	var up := _go_in(d, "the_rift")
	_to_bottom(up)
	ok(F.floor_of(up.space) == 5, "five floors down in the Rift")
	for i in 4:
		up.heir = GameInterior.entry()
		up.leave()
	ok(up.space == "world/the_rift", "four stairs up again")
	up.heir = GameInterior.entry()
	up.leave()
	ok(up.space == "world", "and out")


func test_followers() -> void:
	var d := _dyn(1)
	for id in ["bren_cask", "maddy_thorn"]:
		d.party.members.append({"id": id, "name": GameParty.def(id)["name"], "hp": 9999, "mp": 0, "level": 40, "gen": 1, "due": 0.0, "battles": 0, "hired_gen": 1, "diseases": []})
		d.party.history[id] = {"name": GameParty.def(id)["name"], "status": "serving", "gen": 1, "first_gen": 1, "battles": 0, "fallen": [], "line": 0, "past": [], "born": d.world.year - 30.0, "rolled": d.world.year}
	var e := GameRoster.add(d, "wolf", "Ash")
	e["age"] = GameRanch.egg_years(e) + float(GameRanch.size_of("wolf")["young"]) + 0.5
	e["stage"] = GameRanch.stage_at(e, float(e["age"]))
	GameCreatureAllies.set_follow(d, int(e["id"]), true)
	var s := _go_in(d, "deepstone_halls")
	for i in 3:
		_down(s)
		ok(s.companions.size() == 2 and s.kept_walkers.size() == 1, "floor %d: the party and the wolf came down" % (i + 2))
		var near := true
		for a in s.companions + s.kept_walkers:
			near = near and GameInterior.passable(s.interior, floori(float(a["x"])), floori(float(a["z"]))) and Vector2(float(a["x"]), float(a["z"])).distance_to(s.heir_point()) < 6.0
		ok(near, "and stand on its floor beside the heir")
	s.denizens.clear()
	s.heir = GameInterior.entry()
	s.use()
	ok(F.floor_of(s.space) == 3 and s.companions.all(func(a): return GameInterior.passable(s.interior, floori(float(a["x"])), floori(float(a["z"]))) and Vector2(float(a["x"]), float(a["z"])).distance_to(s.heir_point()) < 6.0), "up again they stand by the stairs, not by the way in")
	s.denizens.clear()
	s.step(4)
	ok(s.companions.size() == 2 and s.kept_walkers.size() == 1, "and walk on")


## What is opened, sprung and killed on a lower floor stays so: back upstairs and down, out and in, and through a save.
func test_marks() -> void:
	var d := _dyn()
	var s := _go_in(d, "deepstone_halls")
	_down(s)
	var space := s.space
	var lay := GameDungeons.layout(space)
	var box: Dictionary = lay["containers"][0]
	var die := d.rng.state
	var r := GameDungeons.use_thing(d, space, {"type": "container", "thing": box})
	ok(r["ok"] and GameDungeons.container_open(d, space, str(box["id"])) and d.rng.state == die, "a chest of the second floor opens: %s" % r["text"])
	ok(not GameDungeons.layout("world/deepstone_halls")["containers"].any(func(c): return GameDungeons.container_open(d, "world/deepstone_halls", str(c["id"]))), "none of the first floor's does with it")
	var foe: Dictionary = s.denizens[0]
	GameDungeons.mark(d, "k", "deepstone_halls", str(foe["key"]))
	var trap: Dictionary = {}
	for n in range(2, 5):
		for t in GameDungeons.layout(F.space_of("deepstone_halls", n))["traps"]:
			trap = {"space": F.space_of("deepstone_halls", n), "t": t}
	ok(not trap.is_empty(), "(there is a trap below)")
	GameDungeons.step_on(d, trap["space"], int(trap["t"]["x"]), int(trap["t"]["z"]))
	ok(GameDungeons.trap_sprung(d, trap["space"], str(trap["t"]["id"])), "a trap below goes off once")
	s.heir = GameInterior.entry()
	s.use()
	s.use()
	ok(s.space == space and not s.denizens.any(func(a): return a["key"] == foe["key"]), "up and down again the creature is still dead")
	var back := GameDynasty.from_dict(JSON.parse_string(JSON.stringify(d.to_dict())))
	ok(GameDungeons.container_open(back, space, str(box["id"])) and GameDungeons.trap_sprung(back, trap["space"], str(trap["t"]["id"])) and not GameDungeons.inhabitants(back, space).any(func(h): return h["key"] == foe["key"]), "and all of it holds through a save")
	ok(JSON.stringify(GameDungeons.layout(space)) == JSON.stringify(lay), "on the same floor")
	back.world.year += float(GameDungeons.setting("refill_years")) + 1.0
	ok(not GameDungeons.container_open(back, space, str(box["id"])) and GameDungeons.inhabitants(back, space).any(func(h): return h["key"] == foe["key"]), "until the years bring them back, as upstairs")


## A save made on a lower floor: nothing of the floor is in it, and the house is loaded at the dungeon's door, as from the first floor.
func test_save_below() -> void:
	var d := _dyn()
	var s := GameSandbox.start(d)
	var door := GameSpaces.map_tile("world/hollow_barrow")
	s.heir = door
	s.remember()
	var before := JSON.stringify(d.to_dict())
	s.use()
	_to_bottom(s)
	s.remember()
	ok(JSON.stringify(d.to_dict()) == before and not before.contains("floor2"), "walking the floors saves nothing")
	var t := GameSandbox.start(GameDynasty.from_dict(JSON.parse_string(before)))
	ok(t.space == "world" and t.heir == door, "the load stands the heir at the door")
	var again := t.use()
	ok(again["ok"] and t.space == "world/hollow_barrow", "and in they go")


## A house from before the floors (and one from before `delve_gen`): its first floors are the ones it knew, and it has the lower ones too.
func test_old_save() -> void:
	var d := _dyn()
	var dict := d.to_dict()
	dict.erase("delve_gen")
	dict["dungeon_marks"] = {"o:hollow_barrow:ossuary#0": d.world.year, "d:hollow_barrow:tomb_door": d.world.year}
	var old := GameDynasty.from_dict(JSON.parse_string(JSON.stringify(dict)))
	ok(old.delve_gen == 0 and old.dungeon_marks.size() == 2, "an old house loads with what it had opened")
	var s := _go_in(old, "hollow_barrow")
	ok(JSON.stringify(GameSpaces.rooms(s.space)) == JSON.stringify(GameSpaces.data()["rooms"]["hollow_barrow"]["rooms"]), "its barrow is the authored one")
	ok(GameSpaces.room_at(s.space, F.stairs(s.space)["down"].x, F.stairs(s.space)["down"].y) == "tomb", "with stairs down in the tomb")
	_to_bottom(s)
	ok(s.space == "world/hollow_barrow/floor3" and s.denizens.any(func(a): return a["id"] == "hollow_king"), "and the king below it")
	var other := GameDynasty.from_dict(JSON.parse_string(JSON.stringify(dict)))
	other.seed_value = 99
	GameDungeonPlan.use_world(other)
	var theirs := JSON.stringify(GameSpaces.rooms("world/hollow_barrow/floor2"))
	GameDungeonPlan.use_world(old)
	ok(JSON.stringify(GameSpaces.rooms("world/hollow_barrow/floor2")) != theirs, "an old house's lower floors are its own seed's")


func test_deeper() -> void:
	var d := _dyn()
	GameDungeonPlan.use_world(d)
	var lv := 0.0
	var dark := 0.0
	for n in range(1, 6):
		var sp := F.space_of("the_rift", n)
		ok(F.level_mult(sp) > lv, "floor %d is harder than the one above (%.2f)" % [n, F.level_mult(sp)])
		lv = F.level_mult(sp)
		var here := GameDungeonArt.darkness(sp, 50, 50, 0, 0, [{"x": 900, "z": 900, "r": 1.0}])
		ok(here > dark, "and darker (%.2f)" % here)
		dark = here
	ok(is_equal_approx(F.level_mult("world/the_rift"), 1.0) and is_equal_approx(F.level_mult("world"), 1.0), "the first floor is as it was")
	ok(F.tier_on("plain", 1) == "plain" and F.tier_on("plain", 3) == "fine" and F.tier_on("plain", 5) == "rich" and F.tier_on("rich", 5) == "rich" and F.tier_on("hoard", 5) == "hoard", "a chest is better further down, never a hoard for it")
	# the same kind of chest, floor by floor: more gold and better things
	var gold := [0.0, 0.0, 0.0]
	var rare := [0, 0, 0]
	for i in 400:
		for j in 3:
			var got := GameDungeonLoot.roll(d, "the_rift", ["zz#%d", "f3_zz#%d", "f5_zz#%d"][j] % i, "fine", "chest", 2, 0)
			gold[j] += float(got["gold"])
			for id in got["items"]:
				rare[j] += 1 if str(GameItems.item_def(str(id)).get("rarity", "")) in ["rare", "epic", "legendary", "mythic"] else 0
	ok(gold[0] * 1.3 < gold[1] and gold[1] * 1.15 < gold[2], "more gold further down: %s" % str(gold))
	ok(rare[0] < rare[1] and rare[1] < rare[2], "and more rare things: %s" % str(rare))
	# the fight: the same creature, the same dice, a higher level below
	var a := _dyn()
	var b := _dyn()
	a.heir.level = 25
	b.heir.level = 25
	a.start_encounter(["skeleton"], "hollow_barrow", F.level_mult("world/hollow_barrow"))
	b.start_encounter(["skeleton"], "hollow_barrow", F.level_mult("world/hollow_barrow/floor3"))
	ok(int(b.battle.enemies[0]["max_hp"]) > int(a.battle.enemies[0]["max_hp"]), "a skeleton of the third floor is tougher")
	var s := _go_in(_dyn(1), "goblin_warrens")
	_down(s)
	var foe: Dictionary = s.denizens.filter(func(x): return not x["boss"])[0]
	foe["x"] = s.heir_point().x + 0.5
	foe["z"] = s.heir_point().y
	foe["mode"] = "chase"
	ok(s._dungeon_contact() and s.d.battle != null, "a creature of a lower floor starts its fight")
	for e in s.d.battle.enemies:
		e["hp"] = 0
	s.d.battle.result = "victory"
	s.d.finish_battle()
	s.after_fight()
	ok(GameDungeons.is_marked(s.d, "k", "goblin_warrens", str(foe["key"])) and F.floor_of(s.space) == 2, "won, it is dead there and the heir still below")


## The legend on the last floor while it stirs; else a guardian: a champion of the Age, fought alone, gone for `foe_years`.
func test_guardian() -> void:
	for p in GameDungeons.dungeon_ids():
		var d := _dyn(120)
		for n in range(1, F.count(str(p)) + 1):
			var chiefs := GameDungeons.inhabitants(d, F.space_of(str(p), n)).filter(func(h): return h["boss"] or h.has("guardian"))
			ok(chiefs.size() == (1 if n == F.count(str(p)) else 0), "%s floor %d: %s" % [p, n, "its master" if n == F.count(str(p)) else "no master"])
	var d := _dyn(1)
	var s := _go_in(d, "goblin_warrens")
	_to_bottom(s)
	var one: Array = s.denizens.filter(func(a): return a.get("guardian", false))
	ok(one.size() == 1 and one[0]["boss"], "the warrens' guardian waits, left to the heir as a legend is")
	var g: Dictionary = one[0]
	var die := d.rng.state
	var spec := F.guardian(d, "goblin_warrens", str(g["key"]))
	GameDungeons.inhabitants(d, s.space)
	ok(d.rng.state == die, "who it is takes no die of the dynasty's")
	ok(spec["creature"] == g["id"] and str(spec["name"]).ends_with("Boss of the Pit") and JSON.stringify(spec) == JSON.stringify(F.guardian(d, "goblin_warrens", str(g["key"]))), "it has a name: %s" % spec["name"])
	g["x"] = s.heir_point().x + 0.5
	g["z"] = s.heir_point().y
	g["mode"] = "chase"
	ok(s._dungeon_contact() and d.battle != null and d.battle.enemies.size() == 1 and str(d.battle.enemies[0]["name"]) == spec["name"] and d.battle.variety and not d.battle.enemies[0].get("champion", "").is_empty(), "it fights alone, a champion")
	for e in d.battle.enemies:
		e["hp"] = 0
	d.battle.result = "victory"
	d.finish_battle()
	var gold := d.heir.gold
	s.after_fight()
	ok(d.heir.gold > gold and s.log.any(func(l): return str(l["text"]).contains(str(spec["name"])) and str(l["text"]).contains("falls")), "it leaves a hoard")
	ok(not GameDungeons.inhabitants(d, s.space).any(func(h): return h.has("guardian")), "and is gone")
	d.world.year += float(GameDungeons.setting("foe_years")) + 1.0
	ok(GameDungeons.inhabitants(d, s.space).any(func(h): return h.has("guardian")) and F.guardian(d, "goblin_warrens", str(g["key"]))["name"] != "", "till another takes its place")
	# where a legend has been slain, a guardian; and it never leaves the legend's own thing
	var k := _dyn(60)
	k.slain_bosses["hollow_king"] = 60
	ok(GameDungeons.inhabitants(k, F.last("hollow_barrow")).any(func(h): return h.has("guardian")) and not GameDungeons.inhabitants(k, F.last("hollow_barrow")).any(func(h): return h["boss"]), "with the king slain a warden holds the barrow")
	ok((GameDungeonLoot.roll_guardian(k, "hollow_barrow", "f3_lair#boss")["uniques"] as Array).is_empty(), "which does not carry his crown")
	ok("hollow_kings_crown_fragment" in GameDungeonLoot.roll_drop(k, "hollow_barrow", "f3_lair#boss", "hollow_king", true)["uniques"], "as he does")
	ok(F.guardian(_dyn(1), "the_rift", "x").is_empty(), "no guardian before its creatures' Age")


func test_flee() -> void:
	var s := _go_in(_dyn(1), "goblin_warrens")
	_down(s)
	var n := s.denizens.size()
	var foe: Dictionary = s.denizens.filter(func(x): return not x["boss"])[0]
	s.heir = F.stairs(s.space)["out"]
	foe["x"] = s.heir_point().x + 0.5
	foe["z"] = s.heir_point().y
	foe["mode"] = "chase"
	s._dungeon_contact()
	s.d.battle.result = "fled"
	s.d.finish_battle()
	s.after_fight()
	ok(F.floor_of(s.space) == 2 and s.heir == GameInterior.entry() and s.denizens.size() == n, "a fight fled below puts the heir at that floor's stairs up")


func test_replay() -> void:
	var rep := GameReplay.begin(7, "Tess", "rogue", "faetouched")
	var done := false
	for p in GameDungeons.dungeon_ids():
		for n in range(2, F.count(str(p)) + 1):
			GameDungeonPlan.use_world(rep.dynasty)
			for t in GameDungeons.layout(F.space_of(str(p), n))["traps"]:
				if done or not GameDungeons.would_notice(rep.dynasty, F.space_of(str(p), n), str(t["id"])):
					continue
				var a := GameReplay.found(rep.start)
				a.pending_event = {}
				done = GameReplay.apply(a, {"op": "disarm", "place": str(p), "trap": str(t["id"])})["ok"]
				ok(done and GameDungeons.trap_sprung(a, F.space_of(str(p), n), str(t["id"])), "a replay disarms a trap of a lower floor")
	ok(done, "(one was noticed)")
	ok(not GameReplay.apply(rep.dynasty, {"op": "disarm", "place": "the_rift", "trap": "f9_0#t0"})["ok"], "and not one of a floor there is not")


func test_views() -> void:
	var d := _dyn()
	GameDungeonPlan.use_world(d)
	Dungeon3D.forget_seen()
	for p in GameDungeons.dungeon_ids():
		var space := F.last(str(p))
		var cells := GameDungeons.walk_cells(space, d)
		var flat := DungeonView.new()
		root.add_child(flat)
		flat.setup(d, space, cells)
		var out: Vector2i = F.stairs(space)["out"]
		ok(flat.ground_name(0, 0) == "stairs_up" and flat.ground_name(out.x, out.y) == "way_out" and flat.names.has("stairs_down"), "%s: the view from above draws the stairs up and the way out" % p)
		var top := DungeonView.new()
		root.add_child(top)
		top.setup(d, "world/" + str(p), GameDungeons.walk_cells("world/" + str(p), d))
		var down: Vector2i = F.stairs("world/" + str(p))["down"]
		ok(top.ground_name(0, 0) == "exit" and top.ground_name(down.x, down.y) == "stairs_down", "%s: the first floor its way out and the stairs down" % p)
		flat.queue_free()
		top.queue_free()
		var seen: Dictionary = Dungeon3D.seen_of(d.seed_value, space)
		for r in GameSpaces.rooms(space):
			seen[str(r["id"])] = true
		var v: World3DView = World3DView.new()
		v.setup(d)
		root.add_child(v)
		v.set_room(space, cells)
		v.room.update(out, Vector2(out) + Vector2(0.5, 0.5))
		ok(v.room.get_script() == Dungeon3D and v.room.shows(out.x, out.y) and v.room.shows(0, 0) and int(v.room.faces["floor"]) > 20, "%s: the 2.5D view draws its last floor" % p)
		ok(v.room._glyph("way_out")["rows"].size() == 8 and v.room.uv("stairs_up") != v.room.uv("white") and v.room.uv("way_out") != v.room.uv("white"), "%s: with pictures for the stairs" % p)
		v.queue_free()
		await process_frame
	var s := _go_in(d, "the_rift")
	_down(s)
	var pane: Control = MinimapPane.new()
	pane.dynasty = d
	pane.sb = s
	root.add_child(pane)
	await process_frame
	pane.refresh()
	ok(pane._note.text == "The Rift, floor 2 of 5", "the nearby map says the floor: %s" % pane._note.text)
	pane.queue_free()
	await process_frame


func test_breaks() -> void:
	var good := F.data()
	var ways := {
		"no settings": func(b): b.erase("settings"),
		"no guardian names": func(b): b["names"] = ["Bob"],
		"one floor": func(b): b["dungeons"]["the_rift"]["floors"] = 1,
		"six floors": func(b): b["dungeons"]["the_rift"]["floors"] = 6,
		"half a floor": func(b): b["dungeons"]["the_rift"]["floors"] = 2.5,
		"a harder dungeon with fewer floors": func(b): b["dungeons"]["goblin_warrens"]["floors"] = 4,
		"a dungeon left out": func(b): b["dungeons"].erase("emberpeak"),
		"a town with floors": func(b): b["dungeons"]["hearthmere"] = b["dungeons"]["emberpeak"].duplicate(true),
		"a room role the dungeon has nothing for": func(b): b["dungeons"]["emberpeak"]["rooms"][0]["role"] = "cistern",
		"a second lair among the rooms": func(b): b["dungeons"]["emberpeak"]["rooms"][0]["role"] = "boss_lair",
		"two rooms of one name": func(b): b["dungeons"]["emberpeak"]["rooms"][0]["name"] = b["dungeons"]["emberpeak"]["rooms"][1]["name"],
		"a room too small": func(b): b["dungeons"]["emberpeak"]["rooms"][0]["size"] = [2, 4],
		"too few rooms": func(b): b["dungeons"]["emberpeak"]["rooms"] = b["dungeons"]["emberpeak"]["rooms"].slice(0, 3),
		"a legend as a guardian": func(b): b["dungeons"]["emberpeak"]["guardian"]["pool"] = [{"id": "vaerthax", "weight": 1}],
		"an unknown guardian": func(b): b["dungeons"]["emberpeak"]["guardian"]["pool"] = [{"id": "nobody", "weight": 1}],
		"a guardian with no name": func(b): b["dungeons"]["emberpeak"]["guardian"]["title"] = "Keeper",
		"no name for the lair": func(b): b["dungeons"]["emberpeak"].erase("lair"),
		"floors no stronger": func(b): b["settings"]["level_per_floor"] = 0.0,
		"a tier that is none": func(b): b["tiers"] = ["plain", "shiny"],
		"the best tier not listed": func(b): b["settings"]["tier_most"] = "golden",
		"rooms the wrong way round": func(b): b["settings"]["rooms"] = [7, 5],
		"a hoard of no kind": func(b): b["lair_contents"]["containers"][0]["kind"] = "sofa",
		"a stair with a short row": func(b): b["look"]["stairs_up"]["rows"][3] = "sss",
		"a stair in no colour": func(b): b["look"]["way_out"]["palette"].erase("w"),
		"no picture": func(b): b["look"].erase("stairs_down"),
		"no words": func(b): b["text"].erase("hint_down"),
	}
	for w in ways:
		var b: Dictionary = good.duplicate(true)
		ways[w].call(b)
		ok(not F.problems(b).is_empty(), "break check: %s is refused" % w)
	ok(F.problems(good.duplicate(true)).is_empty(), "and the data as it is is not")
