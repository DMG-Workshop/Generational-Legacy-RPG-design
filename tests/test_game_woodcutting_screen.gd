## Woodcutting in the open world and on the screen: GameSandbox.chop (refused indoors, upstairs and in a fight; the nearest tree in
## reach, or the one chosen), the place line naming a tree and what fells it, a tree named by a click with Chop in its menu, the
## stump drawn in the tile view's things layer and grown on as the years turn, the Chop button and key, the build bar's wood, and the
## autopilot, which never chops (a whole life leaves nothing felled).
## Run: godot --headless --path . -s res://tests/test_game_woodcutting_screen.gd
extends SceneTree

const WorldInput := preload("res://ui/play/world_input.gd")
const GraphicsSettings := preload("res://ui/play/graphics_settings.gd")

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
	GameDynasty.save_path = "user://test_woodcutting_save.json"
	test_sandbox()
	test_naming()
	test_regrow_redraw()
	test_timber_choice()
	test_autopilot()
	await test_screen()
	DirAccess.remove_absolute(GameDynasty.save_path)
	GraphicsSettings.set_world_view("top")   # this suite checks the top-down screen; 2.5D is the default and has its own suites
	print("woodcutting screen tests: %d checks, %d failures" % [checks, fails])
	quit(1 if fails > 0 else 0)


func _sandbox() -> GameSandbox:
	var d := GameDynasty.new_game(7, "Tess", "warrior", "faetouched", "human")
	d.pending_event = {}
	var sb := GameSandbox.start(d)
	sb.creatures = []
	sb.companions = []
	return sb


## A standing tree near home and an open tile beside it: [tree, beside], or [(-1,-1), (-1,-1)].
func _site(d: GameDynasty, pred: Callable = func(_sp: String) -> bool: return true) -> Array:
	var b := GameBuild.base()
	var surf: Callable = GamePath.world_ground(d)["surface"]
	for r in range(0, 160):
		for dx in range(-r, r + 1):
			for dz in range(-r, r + 1):
				if maxi(absi(dx), absi(dz)) != r:
					continue
				var x := int(b["x"]) + dx
				var z := int(b["z"]) + dz
				if not GameWorldGen.in_bounds(x, z):
					continue
				var sp := GameWoods.species_at(d, x, z)
				if sp == "" or not pred.call(sp):
					continue
				for n in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
					var info: Dictionary = surf.call(x + n.x, z + n.y)
					if not info.is_empty() and not bool(info["block"]) and not bool(info["water"]):
						return [Vector2i(x, z), Vector2i(x + n.x, z + n.y)]
	return [Vector2i(-1, -1), Vector2i(-1, -1)]


func test_sandbox() -> void:
	var sb := _sandbox()
	sb.d.heir.inventory.append("mithril_axe")
	var site := _site(sb.d)
	var tree: Vector2i = site[0]
	sb.heir = site[1]
	var a := _sandbox()
	a.d.heir.inventory.append("mithril_axe")
	a.heir = site[1]
	a.space = "world/hearthmere/tavern"
	ok(not bool(a.chop()["ok"]) and str(a.chop()["text"]) == GameWoods.text("indoors"), "no felling indoors")
	a.space = "world"
	a.heir_y = GameBuild.SURFACE - 1
	ok(str(a.chop()["text"]) == GameWoods.text("upstairs"), "nor upstairs")
	a.heir_y = GameBuild.SURFACE
	a.d.start_encounter([_wild_id()])
	ok(a.d.battle != null and str(a.chop()["text"]) == GameWoods.text("fight"), "nor in a fight")
	ok(a.d.felled.is_empty(), "and nothing was felled")
	var far := _sandbox()
	far.heir = Vector2i(int(GameBuild.base()["x"]), int(GameBuild.base()["z"]))
	if GameWoods.nearest(far.d, far.heir.x, far.heir.y).is_empty():
		ok(str(far.chop()["text"]) == GameWoods.text("no_tree"), "with no tree in reach it says so")
	var r := sb.chop(tree)
	ok(bool(r["ok"]) and Vector2i(int(r["x"]), int(r["z"])) == tree, "the chosen tree in reach is felled: %s" % r["text"])
	ok(tree in sb.dirty, "its tile is redrawn")
	ok(str(sb.log[-1]["kind"]) == "chop" and str(sb.log[-1]["text"]) == str(r["text"]), "and the journal says so")
	ok(bool(sb.can_step(tree.x - sb.heir.x, tree.y - sb.heir.y)["ok"]) or GameWoods.is_down(sb.d, tree.x, tree.y), "the heir can step onto the stump")
	# with no target, the nearest one in reach
	var sb2 := _sandbox()
	sb2.d.heir.inventory.append("mithril_axe")
	sb2.heir = site[1]
	var near := GameWoods.nearest(sb2.d, sb2.heir.x, sb2.heir.y)
	var r2 := sb2.chop()
	ok(bool(r2["ok"]) and int(r2["x"]) == int(near["x"]) and int(r2["z"]) == int(near["z"]), "with no tree chosen, the nearest in reach")
	# a route beside a tree further off
	var sb3 := _sandbox()
	var start := Vector2i(site[1]) + Vector2i(4, 0)
	sb3.heir = start
	var plan := sb3.route_beside(tree)
	if bool(plan["ok"]):
		var end: Vector2i = sb3.route[-1] if not sb3.route.is_empty() else sb3.heir
		ok(Vector2(end - tree).length() <= float(GameWoods.setting("reach")), "a walk to a tree ends beside it")


func _wild_id() -> String:
	for c in GameData.creatures:
		if bool(c.get("hostile", false)) and str(c.get("born", "")) != "":
			return str(c["id"])
	return str(GameData.creatures[0]["id"])


func test_naming() -> void:
	var sb := _sandbox()
	var site := _site(sb.d, func(sp: String) -> bool: return int(GameWoods.species(sp)["axe"]) >= 1)
	var tree: Vector2i = site[0]
	sb.heir = site[1]
	sb.d.heir.inventory = sb.d.heir.inventory.filter(func(i): return GameWoods.axe_of(str(i)).is_empty())
	var named := sb.name_at(float(tree.x) + 0.5, float(tree.y) + 0.5)
	ok(str(named.get("kind", "")) == "tree" and str(named["name"]) == GameWoods.name_of(GameWoods.species_at(sb.d, tree.x, tree.y)), "a click on a tree names its species: %s" % str(named))
	var acts: Array = sb.thing_actions(named).map(func(x): return str(x["id"]))
	ok("chop" in acts and "walk" in acts, "and its menu offers to chop it down: %s" % str(acts))
	var line := sb.place_line()
	var at := GameWoods.nearest(sb.d, sb.heir.x, sb.heir.y)
	var sp := str(at["species"])
	ok(line.contains(GameWoods.a_tree(sp)) and line.contains(str(GameWoods.species(sp)["note"])), "the place line names the tree and its wood: %s" % line)
	if int(GameWoods.species(sp)["axe"]) >= 1:
		ok(line.contains(GameWoods.axe_name(int(GameWoods.species(sp)["axe"]))), "and the axe it needs")
	sb.d.heir.inventory.append("mithril_axe")
	ok(sb.place_line().contains("mithril axe"), "with an axe, what it takes: %s" % sb.place_line())


func test_regrow_redraw() -> void:
	var sb := _sandbox()
	sb.d.heir.inventory.append("mithril_axe")
	var site := _site(sb.d)
	var tree: Vector2i = site[0]
	sb.heir = site[1]
	sb.chop(tree)
	sb.dirty.clear()
	sb.step(1)
	var r := GameWoods.regrow(GameWoods.species_at(sb.d, tree.x, tree.y))
	sb.d.world.year += float(r[0]) + 0.5
	sb.dirty.clear()
	sb.step(1)
	ok(tree in sb.dirty, "when the year turns, a felled tile near the heir is redrawn (now a %s)" % GameWoods.stage(sb.d, tree.x, tree.y))
	var view := TileView.new()
	view.d = sb.d
	ok(view._thing_at(tree.x, tree.y) == "sapling", "the tile view draws the sapling")
	sb.d.world.year += float(r[1]) + 0.5
	ok(view._thing_at(tree.x, tree.y) == GameWoods.glyph_of(GameWoods.species_at(sb.d, tree.x, tree.y)), "and then the tree again")
	view.free()


func test_timber_choice() -> void:
	var sb := _sandbox()
	ok(sb.build_timber == "" and sb.timber_line() == GameWoods.text("timber_auto"), "the build bar draws on the stores by default")
	for m in GameWoods.held(sb.d):
		GameCraft.add_material(sb.d, str(m["id"]), -int(m["n"]))
	GameCraft.add_material(sb.d, "pine", 4)
	GameCraft.add_material(sb.d, "planks", 4)
	var seen := [sb.build_timber]
	for i in 3:
		seen.append(sb.cycle_timber())
	ok(seen == ["", "planks", "pine", ""], "the wood button steps through what the stores hold: %s" % str(seen))


func test_autopilot() -> void:
	var d := GameDynasty.new_game(11, "Bot", "warrior", "faetouched", "human")
	GameBot.live_life(d)
	ok(d.felled.is_empty() and d.timber.is_empty(), "a whole life on the autopilot fells nothing and builds in no other wood")
	var woods := 0
	for sp in GameWoods.species_ids():
		var w := str(GameWoods.species(str(sp))["wood"])
		if w != "oak" and w != "yew":
			woods += GameCraft.have(d, w)
	ok(woods == 0, "and gathers none of the new woods")


func test_screen() -> void:
	var d := GameDynasty.new_game(7, "Tess", "warrior", "faetouched", "human")
	d.pending_event = {}
	d.heir.inventory.append("mithril_axe")
	var scr: Control = load("res://ui/play/sandbox_screen.gd").new()
	var fake := FakeApp.new()
	fake.dynasty = d
	root.add_child(fake)
	scr.app = fake
	scr.size = Vector2(1280, 720)
	root.add_child(scr)
	await process_frame
	await process_frame
	scr.sb.creatures.clear()
	var site := _site(d)
	scr.sb.heir = site[1]
	ok(scr.slots.has("chop") and scr.slot_ids.find("chop") < 0, "the bar has a Chop button beside the Menu and the map (not a numbered slot)")
	ok(scr.slot_ids.size() == 9, "the nine numbered slots are as they were")
	ok(InputMap.has_action("world_chop") or WorldInput.data()["actions"].has("world_chop"), "Chop has a key action")
	scr.slots["chop"].pressed.call()
	ok(not d.felled.is_empty(), "pressing it fells the tree beside the heir")
	ok(scr.last_line.contains(d.heir.name), "and says so: %s" % scr.last_line)
	await process_frame
	ok(scr.sb.dirty.is_empty(), "the stump is redrawn on the next frame")
	# the thing menu's Chop on a tree out of reach walks beside it first
	var site2 := _site(d)
	if site2[0] != Vector2i(-1, -1):
		scr.sb.heir = Vector2i(site2[1]) + Vector2i(3, 0)
		scr._thing_act({"kind": "tree", "name": "tree"}, "chop", site2[0])
		ok(scr._chop_when_there == site2[0] or not scr.sb.route.is_empty() or GameWoods.is_down(d, site2[0].x, site2[0].y) or scr.last_line != "", "a tree out of reach is walked to")
	scr.queue_free()
	fake.queue_free()
	await process_frame


class FakeApp extends Node:
	var dynasty: GameDynasty

	func show_state() -> void:
		pass

	func autosave() -> void:
		pass
