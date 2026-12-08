## The 2.5D view's remaining look (ui/play/world3d_extras.gd, data/art/world3d_extras.json): the ground's soft edges and the shadows
## under what stands and under the town's buildings, a soft shadow under every figure, the move marker's ring on the ground, the chosen
## companion's ring and post, the goal's arrow over its tile (none while a pin is set), loot lying on the ground as pictures with beams
## for the rare, the night's glowcaps, a festival's bunting, a trial site's ring and the dug ground below the first depth as cut-away
## boxes with ore glints; each is made under 2.5D, not under the view from above, still with reduced motion where it moves, thinned by
## the preset; picking is unchanged, no die is drawn and nothing saved changes, and the validator catches bad data.
## Run: godot --headless --path . -s res://tests/test_game_world3d_extras.gd
extends SceneTree

const GameApp := preload("res://ui/play/game_app.gd")
const UiSettings := preload("res://ui/play/ui_settings.gd")
const GraphicsSettings := preload("res://ui/play/graphics_settings.gd")
const SandboxScreen := preload("res://ui/play/sandbox_screen.gd")
const World3DView := preload("res://ui/play/world3d_view.gd")
const Extras := preload("res://ui/play/world3d_extras.gd")
const GoalView := preload("res://ui/play/goal_view.gd")
const Glide := preload("res://ui/play/glide.gd")

var fails := 0
var checks := 0


func ok(cond: bool, what: String) -> void:
	checks += 1
	if not cond:
		fails += 1
		print("FAIL: ", what)


func _init() -> void:
	_run.call_deferred()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _run() -> void:
	GameData.load_all()
	UiSettings.path = "user://test_world3d_extras.cfg"
	DirAccess.remove_absolute(UiSettings.path)
	GameDynasty.save_path = "user://test_world3d_extras_save.json"
	GraphicsSettings.set_preset("high")
	test_data()
	await test_marks()
	await test_underground()
	await test_untouched()
	await test_screen()
	UiSettings.set_access("reduced_motion", false)
	GraphicsSettings.set_world_view("top")
	DirAccess.remove_absolute(UiSettings.path)
	DirAccess.remove_absolute(GameDynasty.save_path)
	print("2.5D extras tests: %d checks, %d failures" % [checks, fails])
	quit(1 if fails > 0 else 0)


func _house(seed_value: int = 7) -> GameDynasty:
	var d := GameDynasty.new_game(seed_value, "Tess", "warrior", "faetouched", "human")
	d.pending_event = {}
	return d


func _view(d: GameDynasty, target: Vector2) -> World3DView:
	var v: World3DView = World3DView.new()
	v.setup(d)
	root.add_child(v)
	v.sync(target, 16.0, Vector2(1280, 664), 0.0, GameDay.look(d))
	return v


func _wild_point(d: GameDynasty) -> Vector2:
	for a in GameWorldGen.anchors():
		var p := Vector2(float(a["x"]) + 45.5, float(a["z"]) + 45.5)
		if not GameWorldGen.water_at(d.seed_value, floori(p.x), floori(p.y)) and GameTown.in_rect(Rect2i(floori(p.x) - 40, floori(p.y) - 40, 80, 80)).is_empty():
			return p
	return Vector2(0.5, 0.5)


func test_data() -> void:
	ok(Extras.validate().is_empty(), "the extras' data is sound: %s" % str(Extras.validate()))
	var good: Dictionary = GameData.load_json(Extras.PATH)
	var bad := good.duplicate(true)
	bad.erase("goal")
	ok(Extras.problems(bad).any(func(p): return "goal" in str(p)), "a missing block is caught")
	bad = good.duplicate(true)
	(bad["underground"]["layers"] as Dictionary).erase("stone")
	ok(Extras.problems(bad).any(func(p): return "stone" in str(p)), "a rock layer with no colour is caught")
	bad = good.duplicate(true)
	(bad["underground"]["ores"] as Dictionary).erase("gold")
	ok(Extras.problems(bad).any(func(p): return "gold" in str(p)), "an ore with no glint colour is caught")
	bad = good.duplicate(true)
	(bad["perf"] as Dictionary).erase("low")
	ok(Extras.problems(bad).any(func(p): return "low" in str(p)), "a preset with no row is caught")
	bad = good.duplicate(true)
	bad["blob"]["alpha"] = 3.0
	ok(not Extras.problems(bad).is_empty(), "a blob's alpha above 1 is caught")
	bad = good.duplicate(true)
	bad["ring"]["segments"] = 3
	ok(not Extras.problems(bad).is_empty(), "too few segments for the ring are caught")


## A chunk with two ground kinds meeting, one with trees, one with a town building.
func test_marks() -> void:
	var d := _house()
	var v := _view(d, Vector2(160, 296))
	ok(v.extras != null and v.extras.get_parent() == v.world and v.extras.name == "Extras", "the view holds its extras in the 3D world")
	var edges := 0
	var shadows := 0
	var bshadows := 0
	for c in v.chunks:
		var m: Dictionary = v.extras.chunk_marks(c)
		edges += int(m["edges"])
		shadows += int(m["shadows"])
		bshadows += int(m["buildings"])
	ok(edges > 0, "soft edges are drawn where two kinds of ground meet: %d" % edges)
	ok(shadows > 0, "shadows lie under what stands: %d" % shadows)
	ok(bshadows > 0, "the town's buildings cast shadows: %d" % bshadows)
	var low := {"edges": true, "shadows": false, "blobs": true, "beams": false, "glints": false}
	var none := 0
	for c in v.chunks:
		var m: Dictionary = v.extras.chunk_marks(c, low)
		none += int(m["shadows"]) + int(m["buildings"])
	ok(none == 0, "a preset without shadows draws none (edges stay)")
	v.extras.update({}, GameDay.look(d), 0.016)
	var mc: Dictionary = v.extras.marks_count()
	ok(int(mc["chunks"]) == v.chunks.size(), "every chunk the view holds has its marks (the first view whole): %d of %d" % [int(mc["chunks"]), v.chunks.size()])
	# a chunk built again (something built) gets its marks again
	var c0: Vector2i = v.chunks.keys()[0]
	var before: int = v.extras.marks_built
	v._build(c0)
	v.extras.update({}, GameDay.look(d), 0.016)
	ok(v.extras.marks_built == before + 1, "a chunk built again has its marks built again")
	# the dug pit has none
	var n := int(v.setting("chunk"))
	v.queue_free()
	await _frames(1)
	ok(n > 0, "(chunks of %d tiles)" % n)


func test_underground() -> void:
	var d := _house(11)
	var p := _wild_point(d)
	var x := floori(p.x)
	var z := floori(p.y)
	var v := _view(d, p)
	v.extras.update({}, GameDay.look(d), 0.016)
	ok(v.extras.deep_cells().is_empty() and v.extras.under.mesh == null, "nothing dug: nothing under the ground")
	d.mine = {GameWorldGen.MINE_SITE: {"dug": {"%d,%d" % [x, z]: [[0, 0]]}}}
	ok(v.extras.deep_cells().is_empty(), "a pit at the first depth is the chunk's own hole, not the extras'")
	d.mine = {GameWorldGen.MINE_SITE: {"dug": {"%d,%d" % [x, z]: [[0, 40]], "%d,%d" % [x + 1, z]: [[30, 34]], "%d,%d" % [x + 2, z]: [[30, 34]]}}}
	var cells: Array = v.extras.deep_cells()
	ok(cells.size() == 40 + 5 + 5, "the cells below the first depth are listed: %d" % cells.size())
	v.extras.update({}, GameDay.look(d), 0.016)
	ok(v.extras.under.mesh != null and int(v.extras.under.get_meta("faces")) > 40, "a shaft and its tunnel are cut-away boxes: %d faces" % int(v.extras.under.get_meta("faces")))
	var top: float = v.extras.cell_top(x, 1, z)
	ok(top < float(World3DView.column(d.seed_value, x, z)["top"]) - float(v.setting("holes")["depth"]) + 0.01, "the first deep cell starts under the pit's floor")
	ok(v.extras.cell_top(x, 30, z) < v.extras.cell_top(x, 10, z), "a deeper cell lies lower")
	var with_ore := 0
	for cv in cells:
		for s in Extras.SIDES:
			if GameMine.ore_at(d, GameWorldGen.MINE_SITE, cv.x + s.x, cv.y, cv.z + s.y) != "":
				with_ore += 1
	var made: Dictionary = v.extras.under_mesh(cells, true)
	ok(with_ore == 0 or int(made["glints"]) > 0, "ore in the rock beside a cell glints: %d glints (%d walls with ore)" % [int(made["glints"]), with_ore])
	ok(int(v.extras.under_mesh(cells, false)["glints"]) == 0, "a preset without glints draws none")
	var layers := {}
	for cv in cells:
		layers[str(GameMine.layer_at(cv.y)["id"])] = true
	ok(layers.size() >= 2, "the tunnel crosses rock layers, each in its own colour: %s" % str(layers.keys()))
	v.set_level(1)
	v.extras.update({}, GameDay.look(d), 0.016)
	ok(int(v.extras.under.get_meta("cells")) == 0, "upstairs the deep ground is not drawn")
	v.set_level(0)
	v.set_room("world/hearthmere/forge", GameInterior.cells("world/hearthmere/forge"))
	v.extras.update({}, GameDay.look(d), 0.016)
	ok(not v.extras.visible, "indoors the extras are hidden")
	v.queue_free()
	await _frames(1)


func test_untouched() -> void:
	var d := _house(11)
	var p := _wild_point(d)
	d.mine = {GameWorldGen.MINE_SITE: {"dug": {"%d,%d" % [floori(p.x), floori(p.y)]: [[0, 20]]}}}
	var state := d.rng.state
	var before := JSON.stringify(d.to_dict())
	var v := _view(d, p)
	var picks: Array = []
	for q in [Vector2(400, 300), Vector2(640, 332), Vector2(900, 500)]:
		picks.append(v.pick(q))
	var s := {"marker": {"tile": Vector2i(floori(p.x) + 2, floori(p.y)), "alpha": 1.0, "pulse": 1.0}, "goal": Vector2i(floori(p.x) + 3, floori(p.y) + 1),
		"drops": [{"uid": 1, "gid": 1, "kind": "gold", "gold": 5, "x": p.x + 1.0, "z": p.y, "until": 900.0, "sick": []}], "now": 0.0,
		"sites": [{"x": floori(p.x) - 3, "z": floori(p.y), "passed": false}], "bunting": [{"x": floori(p.x), "z": floori(p.y)}], "ground": true, "dim": Color.WHITE}
	for i in 8:
		v.sync(p + Vector2(i, 0), 16.0, v.area, 0.016, GameDay.look(d))
		v.extras.update(s, GameDay.look(d), 0.016)
	var again: Array = []
	for q in [Vector2(400, 300), Vector2(640, 332), Vector2(900, 500)]:
		v.sync(p + Vector2(7, 0), 16.0, v.area, 0.0, GameDay.look(d))
	v.sync(p, 16.0, v.area, 0.0, GameDay.look(d))
	for q in [Vector2(400, 300), Vector2(640, 332), Vector2(900, 500)]:
		again.append(v.pick(q))
	ok(again == picks, "picking is unchanged with the extras drawn: %s / %s" % [str(picks), str(again)])
	ok(d.rng.state == state, "the extras draw none of the dynasty's dice")
	ok(JSON.stringify(d.to_dict()) == before, "and change nothing that is saved")
	v.queue_free()
	await _frames(1)


func test_screen() -> void:
	GraphicsSettings.set_world_view("top")
	root.size = Vector2i(1280, 720)
	var app: Node = GameApp.new()
	root.add_child(app)
	await _frames(3)
	app.closed_badly = false
	app.new_game("Tess", "warrior", "faetouched", 7)
	await _frames(2)
	app.show_sandbox()
	await _frames(3)
	var map: SandboxScreen = app.current
	ok(map is SandboxScreen, "the open world is up")
	var sb: GameSandbox = map.sb
	var d: GameDynasty = app.dynasty
	map._process(0.016)
	ok(map.view3d == null and not map.in_3d(), "from above there is no 2.5D view and so no extras")
	GraphicsSettings.set_world_view("25d")
	sb.creatures = []
	var p := _wild_point(d)
	sb.heir = Vector2i(floori(p.x), floori(p.y))
	sb.companions = GameCompanions.agents_for(d, p.x, p.y)
	map._process(0.016)
	var v: World3DView = map.view3d
	ok(v != null and map.in_3d() and v.extras.visible, "2.5D is shown with its extras")
	var e: Node3D = v.extras
	# the blob shadows: one under every figure
	var standing := 0
	for k in v.sprites:
		if (v.sprites[k] as Sprite3D).visible:
			standing += 1
	ok(int(e.blobs.get_meta("count")) >= standing and standing > 0, "a soft shadow under every figure: %d for %d" % [int(e.blobs.get_meta("count")), standing])
	# the move marker's ring on the ground
	UiSettings.set_access("reduced_motion", true)
	var to := sb.heir + Vector2i(4, 2)
	sb.route = [to]   # (the marker follows the route: a click's walk; held still so no step is taken)
	map._walk_wait = 1000.0
	map._process(0.0)
	ok(e.ring.visible and e.ring.mesh != null and e.ring.get_meta("tile") == to, "the move marker is a ring on the ground at its tile")
	if e.ring.mesh != null:
		var bb: AABB = e.ring.mesh.get_aabb()
		var mid := bb.get_center()
		ok(absf(mid.x - (float(to.x) + 0.5)) < 0.05 and absf(mid.z - (float(to.y) + 0.5)) < 0.05, "centred on the tile: %s" % str(mid))
		ok(absf(mid.y - v.stand_y(float(to.x) + 0.5, float(to.y) + 0.5)) < 0.2, "lying on the ground")
		var r := MoveMarker_radius()
		ok(absf(bb.size.x * 0.5 - r - float(Extras.setting("ring")["width"]) * 0.5 - float(Extras.setting("ring")["edge"])) < 0.02, "with reduced motion it does not breathe: %s" % str(bb.size))
	sb.route = []
	sb.heir = to
	map._process(0.0)
	ok(not e.ring.visible, "no marker, no ring")
	# the chosen companion's ring and post
	if not sb.companions.is_empty():
		var a: Dictionary = sb.companions[0]
		map.selected_companion = str(a["id"])
		a["order"] = "stay"
		a["post_x"] = float(sb.heir.x) - 2.5
		a["post_z"] = float(sb.heir.y) + 0.5
		map._process(0.0)
		ok(e.select.visible and e.select.mesh != null, "the chosen companion stands in a ring")
		ok(e.select.get_meta("post") == Vector2(a["post_x"], a["post_z"]), "and their post is marked")
		map.selected_companion = ""
		map._process(0.0)
		ok(not e.select.visible, "let go: no ring")
	# the goal's arrow, and none while a pin is set
	var st: Dictionary = Extras.state_of(map)
	if not GoalView.current().is_empty() and GoalView.current()["tile"] != GameGoal.NONE:
		ok(st["goal"] == GoalView.current()["tile"] and e.goal.visible, "the goal's arrow stands over its tile")
		var tip: Vector3 = e.goal.get_meta("tip")
		map._process(0.0)
		ok(tip == e.goal.get_meta("tip"), "with reduced motion it does not bob")
		GameTravel.set_pin(d, "kingshold")
		map._process(0.0)
		ok(not e.goal.visible, "a map pin wins over the goal")
		d.map_pin = {}
	e._goal(sb.heir + Vector2i(2, 2))
	ok(e.goal.visible and (e.goal.get_meta("tip") as Vector3).y > v.stand_y(float(sb.heir.x) + 2.5, float(sb.heir.y) + 2.5) + 1.0, "the arrow stands high over the goal's tile")
	# loot on the ground
	var at: Vector2 = sb.heir_point()
	d.drops = [{"uid": 1, "gid": 1, "kind": "gold", "gold": 5, "x": at.x + 1.5, "z": at.y, "until": d.world_seconds + 900.0, "sick": []},
		{"uid": 2, "gid": 1, "kind": "potion", "n": 1, "x": at.x - 1.5, "z": at.y, "until": d.world_seconds + 900.0, "sick": []}]
	var rr := RandomNumberGenerator.new()
	rr.seed = 3
	for i in 4000:
		var iid := GameLoot.roll_item(rr, 8, 60.0)
		if GameDrops.beams({"kind": "item", "item": iid}):
			d.drops.append({"uid": 3, "gid": 1, "kind": "item", "item": iid, "x": at.x, "z": at.y + 1.5, "until": d.world_seconds + 900.0, "sick": []})
			break
	map._process(0.0)
	ok(e.drop_sprites.size() == d.drops.size(), "each drop lies on the ground as a picture: %d of %d" % [e.drop_sprites.size(), d.drops.size()])
	ok(v.markers.mesh == null, "and the old boxes are gone")
	var s1: Sprite3D = e.drop_sprites.get("drop1")
	if s1 != null:
		ok(absf(s1.position.y - v.stand_y(s1.position.x, s1.position.z) - float(Extras.setting("drops")["lift"])) < 0.001, "with reduced motion a drop does not bob")
	ok(int(e.beams.get_meta("count")) == (1 if d.drops.size() == 3 else 0), "the rare stand under a beam")
	GraphicsSettings.set_preset("low")
	map._process(0.0)
	ok(int(e.beams.get_meta("count")) == 0, "the low preset draws no beams")
	GraphicsSettings.set_preset("high")
	d.drops = []
	map._process(0.0)
	ok(e.drop_sprites.is_empty(), "picked up: gone")
	# the overlay draws over 2.5D without trouble (tags, words, the goal's label)
	map.overlay.queue_redraw()
	await _frames(2)
	# glowcaps at night, none by day
	var night := float(GameDay.setting("day_seconds")) * fposmod(0.0 - float(GameDay.setting("start_phase")), 1.0)
	var spot := _glow_spot(d, night)
	if spot.x != -99999:
		sb.heir = spot
		d.world_seconds = night
		map._process(0.0)
		ok(int(e.caps.get_meta("count", 0)) > 0 and e.caps.mesh != null and e.cap_halos.mesh != null, "at night the glowcaps glow: %d" % int(e.caps.get_meta("count", 0)))
		d.world_seconds = night + float(GameDay.setting("day_seconds")) * 0.5
		map._process(0.0)
		ok(int(e.caps.get_meta("count", 0)) == 0 and e.caps.mesh == null, "by day there are none")
	else:
		ok(false, "a spot with glowcaps at night")
	# a festival's bunting and a trial site's ring
	e._bunting([{"x": sb.heir.x, "z": sb.heir.y}], Color.WHITE)
	ok(int(e.bunting.get_meta("rows")) == 2 and e.bunting.mesh != null, "a festival's square is strung with two rows of bunting")
	e._sites([{"x": sb.heir.x + 2, "z": sb.heir.y, "passed": true}])
	ok(int(e.sites.get_meta("count")) == 1 and e.sites.mesh != null, "a trial site has its ring on the ground")
	# picking through the screen is unchanged by the extras
	var q := v.project(float(sb.heir.x) + 3.5, float(sb.heir.y) + 0.5, v.stand_y(float(sb.heir.x) + 3.5, float(sb.heir.y) + 0.5))
	var with_e := v.pick(q)
	e.visible = false
	ok(v.pick(q) == with_e, "a click picks the same tile with or without the extras")
	map._process(0.0)
	ok(e.visible, "(shown again next frame)")
	GraphicsSettings.set_world_view("top")
	map._process(0.0)
	ok(map.view3d == null, "back to the view from above: the 2.5D view and its extras are let go")
	UiSettings.set_access("reduced_motion", false)
	app.queue_free()
	await _frames(2)


func MoveMarker_radius() -> float:
	return float((Glide.data().get("marker", {}) as Dictionary).get("radius_tiles", 0.0))


## A tile whose neighbourhood has glowcaps at night.
func _glow_spot(d: GameDynasty, night: float) -> Vector2i:
	var keep := d.world_seconds
	d.world_seconds = night
	var out := Vector2i(-99999, -99999)
	for a in GameWorldGen.anchors():
		if not str(a["biome"]) in ["forest", "swamp"]:
			continue
		for off in [Vector2i(40, 40), Vector2i(-40, 40), Vector2i(40, -40), Vector2i(60, 0)]:
			var c: Vector2i = Vector2i(int(a["x"]), int(a["z"])) + off
			if not GameNightLife.glow_in(d, Rect2i(c.x - 8, c.y - 8, 16, 16)).is_empty():
				out = c
				break
		if out.x != -99999:
			break
	d.world_seconds = keep
	return out
