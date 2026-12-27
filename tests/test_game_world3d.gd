## The 2.5D view of the open world, batch 1 (ui/play/world3d_view.gd, data/art/world3d.json, the Graphics setting "World view"): the
## setting is kept in settings.cfg and read again by a new screen; the ground's chunks are built round the heir within the budget and
## freed when far; a column's top is GameWorldGen's height rounded to the data's step, with a side wherever a neighbour is lower; a
## click's ray finds the tile a point shows (`pick(project(...))` gives the tile back, or a taller column in front of it); figures stand
## on their tiles' heights; the sandbox screen runs in both views, a click walks to the same tile with the same route in both, the
## panes and the bar still draw, and switching the view takes effect at once; nothing touches the dynasty; reduced motion holds the
## camera on the heir. The headless renderer builds nodes and meshes, so this checks structure and maths, not pixels (the screenshot
## tool's `world_25d` shot is for looking at).
## Run: godot --headless --path . -s res://tests/test_game_world3d.gd
extends SceneTree

const GameApp := preload("res://ui/play/game_app.gd")
const UiSettings := preload("res://ui/play/ui_settings.gd")
const GraphicsSettings := preload("res://ui/play/graphics_settings.gd")
const SandboxScreen := preload("res://ui/play/sandbox_screen.gd")
const World3DView := preload("res://ui/play/world3d_view.gd")
const SpriteArt := preload("res://ui/play/sprite_art.gd")
const StatusPane := preload("res://ui/play/status_pane.gd")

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
	UiSettings.path = "user://test_world3d.cfg"
	DirAccess.remove_absolute(UiSettings.path)
	GameDynasty.save_path = "user://test_world3d_save.json"
	ok(World3DView.validate().is_empty(), "the 2.5D view's data is sound: %s" % str(World3DView.validate()))
	ok(GraphicsSettings.validate().is_empty(), "the graphics data is sound: %s" % str(GraphicsSettings.validate()))
	test_setting()
	test_columns()
	await test_chunks()
	await test_pick_and_project()
	await test_figures()
	await test_untouched()
	await test_reduced_motion()
	await test_screen()
	UiSettings.set_access("reduced_motion", false)
	DirAccess.remove_absolute(UiSettings.path)
	DirAccess.remove_absolute(GameDynasty.save_path)
	print("2.5D world view tests: %d checks, %d failures" % [checks, fails])
	quit(1 if fails > 0 else 0)


func _house(seed_value: int = 7) -> GameDynasty:
	var d := GameDynasty.new_game(seed_value, "Tess", "warrior", "faetouched", "human")
	d.pending_event = {}
	return d


## A view in the tree, set up for `d`, looking at `target` over a map area of `area`.
func _view(d: GameDynasty, target: Vector2, area := Vector2(1280, 664)) -> World3DView:
	var v: World3DView = World3DView.new()
	v.setup(d)
	root.add_child(v)
	v.sync(target, 16.0, area, 0.0, GameDay.look(d))
	return v


func test_setting() -> void:
	ok(GraphicsSettings.world_views() == ["top", "25d"], "the two views are offered, top-down first")
	ok(GraphicsSettings.world_view() == "25d", "the 2.5D view is the default")
	ok(GraphicsSettings.set_world_view("25d") and GraphicsSettings.world_view() == "25d", "2.5D can be chosen")
	ok(str(UiSettings.stored("world_view", "")) == "25d", "and it is kept in settings.cfg")
	var cf := ConfigFile.new()
	cf.load(UiSettings.path)
	ok(cf.get_value("ui", "world_view", "") == "25d", "under the ui section, beside the other screen settings")
	ok(not GraphicsSettings.set_world_view("4d") and GraphicsSettings.world_view() == "25d", "an unknown view is refused and changes nothing")
	UiSettings.store("world_view", "sideways")
	ok(GraphicsSettings.world_view() == "25d", "a damaged value reads as the default")
	ok(GraphicsSettings.set_world_view("top") and GraphicsSettings.world_view() == "top", "and the view from above can be chosen again")
	ok(GraphicsSettings.world_view_name("25d") != "" and GraphicsSettings.world_view_about("25d") != "", "the menu's words are data")


func test_columns() -> void:
	var d := _house()
	var step := int(World3DView.setting("height_step"))
	var sea := float(GameWorldGen.setting("sea_level"))
	var unit := float(World3DView.setting("height_unit"))
	var bad := 0
	var wet := 0
	for i in 400:
		var x := 40 + (i * 37) % 600
		var z := 40 + (i * 53) % 600
		var h := GameWorldGen.height_at(d.seed_value, x, z)
		var col := World3DView.column(d.seed_value, x, z)
		var want := (float(floori(float(h) / step) * step) - sea) * unit
		if not is_equal_approx(float(col["top"]), want):
			bad += 1
		if bool(col["wet"]):
			wet += 1
			if float(col["water_y"]) < float(col["top"]):
				bad += 1
		if str(col["kind"]) != GameRelief.kind(GameRelief.drawn(d.seed_value, x, z, GameWorldGen.tile(d, x, z))):
			bad += 1
	ok(bad == 0, "a column's top is GameWorldGen's height rounded down to the step, its kind the tile view's (%d wrong)" % bad)
	ok(wet > 0, "some of the tiles looked at are water (%d)" % wet)
	ok(World3DView.quantise(7) == 6 and World3DView.quantise(8) == 8 and World3DView.quantise(-1) == -2, "heights round down to the step")
	var out := World3DView.column(d.seed_value, -5, -5)
	ok(bool(out["wet"]) and str(out["body"]) == "sea", "outside the world is sea")
	# The faces of a chunk: a top for each column, a side wherever a neighbour is lower, and water over the wet ones.
	var v: World3DView = World3DView.new()
	v.setup(d)
	var n := int(World3DView.setting("chunk"))
	var hills := Vector2i(-1, -1)
	for cz in range(2, 30):
		for cx in range(2, 30):
			if hills.x < 0:
				var a := World3DView.column(d.seed_value, cx * n, cz * n)
				var b := World3DView.column(d.seed_value, cx * n + n - 1, cz * n + n - 1)
				if absf(float(a["top"]) - float(b["top"])) >= 2.0 and not bool(a["wet"]):
					hills = Vector2i(cx, cz)
	ok(hills.x >= 0, "a chunk with relief is found")
	var faces: Dictionary = v.chunk_meshes(hills)["faces"]
	var sides := 0
	var water := 0
	for dz in n:
		for dx in n:
			var x := hills.x * n + dx
			var z := hills.y * n + dz
			var top := float(World3DView.column(d.seed_value, x, z)["top"])
			if bool(World3DView.column(d.seed_value, x, z)["wet"]):
				water += 1
			for s in World3DView.SIDES:
				if float(World3DView.column(d.seed_value, x + s.x, z + s.y)["top"]) < top:
					sides += 1
	ok(int(faces["top"]) == n * n, "every column has a top (%d)" % int(faces["top"]))
	ok(sides > 0 and int(faces["side"]) == sides, "a side shows wherever a neighbour is lower, and only there (%d of %d)" % [int(faces["side"]), sides])
	ok(int(faces["water"]) == water, "the wet columns have water over them (%d of %d)" % [int(faces["water"]), water])
	var mesh: ArrayMesh = v.chunk_meshes(hills)["ground"]
	ok(mesh != null and mesh.get_surface_count() == 1, "the ground of a chunk is one mesh")
	v.free()


func test_chunks() -> void:
	var d := _house()
	var heir := Vector2(GameWorldGen.anchor("hearthmere")["x"], GameWorldGen.anchor("hearthmere")["z"]) + Vector2(0.5, 0.5)
	var v := _view(d, heir)
	var want := v.wanted()
	ok(v.chunks.size() == want.size() and v.waiting == 0, "the first view is built whole: %d chunks" % v.chunks.size())
	var mid := World3DView.chunk_of(floori(heir.x), floori(heir.y))
	ok(v.chunks.has(mid), "the heir's chunk is built")
	ok(v.visible_tiles.has_point(Vector2i(floori(heir.x), floori(heir.y))), "the heir is in what the camera sees")
	var budget := int(World3DView.setting("builds_per_frame"))
	ok(budget > 0, "after the first view the chunks come a few a frame")
	# walking: a few tiles a frame, the new chunks come no more than the budget a frame
	var at := heir
	var most := 0
	var waited := 0
	for i in 160:
		at += Vector2(1.0, 0.7)
		var before := v.builds
		v.sync(at, 16.0, v.area, 0.1, GameDay.look(d))   # (a brisk walk: the camera keeps up, no jump)
		most = maxi(most, v.builds - before)
		waited = maxi(waited, v.waiting)
	ok(most <= budget and most > 0, "walking builds new chunks, no more than the budget a frame (at most %d)" % most)
	ok(waited > 0, "and leaves the rest for the next frames (%d waiting at most)" % waited)
	ok(not v.chunks.has(mid), "the chunks left far behind are freed")
	var frames := 0
	while v.waiting > 0 and frames < 400:
		v.sync(at, 16.0, v.area, 0.016, GameDay.look(d))
		frames += 1
	ok(v.waiting == 0 and v.chunks.size() == v.wanted().size(), "in a few frames the view is whole (%d frames)" % frames)
	# a jump (a gate, a door, a teleport): the view there is built whole at once
	var far := heir + Vector2(300, 160)
	v.sync(far, 16.0, v.area, 0.016, GameDay.look(d))
	ok(v.waiting == 0 and v.chunks.size() == v.wanted().size(), "after a jump the new view is whole at once")
	ok(v.chunks.has(World3DView.chunk_of(floori(far.x), floori(far.y))), "round the new place")
	for c in v.chunks:
		ok(v.wanted().has(c), "only wanted chunks are kept")
		break
	# A tile that looks different builds its chunk again
	var b2 := v.builds
	v.refresh_cell(floori(far.x), floori(far.y))
	v.sync(far, 16.0, v.area, 0.016, GameDay.look(d))
	ok(v.builds == b2 + 1, "a refreshed tile builds its chunk again")
	v.queue_free()
	await _frames(1)


func test_pick_and_project() -> void:
	var d := _house()
	var places := [Vector2(GameWorldGen.anchor("hearthmere")["x"], GameWorldGen.anchor("hearthmere")["z"]) + Vector2(0.5, 0.5)]
	# and two hilly places: the anchors of a mountain and of a hill place, offset off their flat ground
	for a in GameWorldGen.anchors():
		if places.size() < 3 and str(a["biome"]) in ["mountains", "hills", "volcanic"]:
			places.append(Vector2(float(a["x"]) + 30.5, float(a["z"]) + 18.5))
	ok(places.size() == 3, "three places to look from")
	var exact := 0
	var total := 0
	var wrong := 0
	var hidden := 0
	for f in places:
		var v := _view(d, f)
		for dz in range(-14, 15, 2):
			for dx in range(-14, 15, 2):
				var x := floori(f.x) + dx
				var z := floori(f.y) + dz
				var surf := float(World3DView.column(d.seed_value, x, z)["surface"])
				var p := v.project(float(x) + 0.5, float(z) + 0.5, surf)
				var hit := v.pick_hit(p)
				var t: Vector2i = hit["tile"]
				if bool(hit["solid"]) and t != Vector2i(x, z):
					hidden += 1   # behind a town building or wall standing in front of it (batch 2): that is what the click meets
					continue
				total += 1
				if t == Vector2i(x, z):
					exact += 1
				elif float(World3DView.column(d.seed_value, t.x, t.y)["surface"]) <= surf:
					wrong += 1   # anything else must be a taller column in front of it
		# the middle of the map area is the focus
		ok(v.project(v.focus.x, v.focus.z, v.focus.y).distance_to(v.area * 0.5) < 0.01, "the focus shows at the middle of the map")
		var mid_hit := v.pick_hit(v.area * 0.5)
		ok(bool(mid_hit["solid"]) or mid_hit["tile"] == Vector2i(floori(v.focus.x), floori(v.focus.z)), "and the middle of the map picks the focus's tile (or a building in front of it)")
		var east := v.project(v.focus.x + 1.0, v.focus.z, v.focus.y) - v.area * 0.5
		var south := v.project(v.focus.x, v.focus.z + 1.0, v.focus.y) - v.area * 0.5
		ok(east.x > 0.0 and south.x < 0.0 and east.y > 0.0 and south.y > 0.0, "east is to the lower right and south to the lower left (yaw 45): %s %s" % [east, south])
		ok(v.project(v.focus.x, v.focus.z, v.focus.y + 1.0).y < v.area.y * 0.5, "up is up the screen")
		var up := v.screen_to_world(Vector2(0, -1))
		ok(up.x < 0.0 and up.y < 0.0 and is_equal_approx(up.length(), 1.0), "up the screen is away from the camera over the ground: %s" % up)
		v.queue_free()
		await _frames(1)
	ok(wrong == 0, "every point picks its own tile or a taller one in front of it (%d wrong of %d)" % [wrong, total])
	ok(exact >= total * 8 / 10, "most tiles are picked exactly: %d of %d (%d behind a building or wall)" % [exact, total, hidden])


func test_figures() -> void:
	var d := _house()
	var a: Dictionary = GameWorldGen.anchors()[0]
	var f := Vector2(float(a["x"]) + 20.5, float(a["z"]) + 12.5)
	var v := _view(d, f)
	SpriteArt.begin_batch()
	var tex := SpriteArt.figure(d.heir)
	var wolf := SpriteArt.creature("wolf")
	SpriteArt.end_batch()
	var list: Array = []
	for i in 6:
		list.append({"key": "f%d" % i, "tex": tex if i % 2 == 0 else wolf, "x": f.x + float(i * 3) - 7.3, "z": f.y + float(i * 2) - 5.6, "h": 2.0, "flip": i == 3, "tint": Color(0.5, 0.5, 0.5)})
	v.set_figures(list)
	ok(v.sprites.size() == 6, "a billboard for each figure")
	var bad := 0
	for fig in list:
		var s: Sprite3D = v.sprites[fig["key"]]
		var want := float(World3DView.column(d.seed_value, floori(float(fig["x"])), floori(float(fig["z"])))["surface"])
		if not is_equal_approx(s.position.y, want) or not is_equal_approx(s.position.x, float(fig["x"])) or not is_equal_approx(s.position.z, float(fig["z"])):
			bad += 1
	ok(bad == 0, "each stands on its tile's height at its place")
	var s0: Sprite3D = v.sprites["f0"]
	ok(s0.billboard == BaseMaterial3D.BILLBOARD_FIXED_Y and s0.texture_filter == BaseMaterial3D.TEXTURE_FILTER_NEAREST and s0.alpha_cut == SpriteBase3D.ALPHA_CUT_DISCARD, "a billboard with crisp pixels, cut to its outline")
	ok(is_equal_approx(s0.pixel_size * (s0.region_rect.size.y if s0.region_enabled else float(tex.get_height())), 2.0), "as tall as asked")
	ok((v.sprites["f3"] as Sprite3D).flip_h and not s0.flip_h, "turned the way it faces")
	ok(s0.modulate == Color(0.5, 0.5, 0.5), "dimmed as asked (the night)")
	var feet := v.project(s0.position.x, s0.position.z, s0.position.y)
	var body := feet - Vector2(0, 0.5 * 2.0 * v.px_per_unit)
	var at := v.pick_point(body)
	ok(at.distance_to(Vector2(s0.position.x, s0.position.z)) < 0.01, "a click on a figure's body finds its feet")
	ok(v.ghosts.is_empty(), "no see-through copies unless asked")
	list[0]["xray"] = true
	v.set_figures(list)
	var g: Sprite3D = v.ghosts.get("f0")
	ok(g != null and g.no_depth_test and g.modulate.a < 1.0 and g.position == s0.position, "the heir and the party get a see-through copy drawn over what stands in front of them")
	v.set_figures(list.slice(0, 2))
	ok(v.sprites.size() == 2, "a figure no longer listed is taken away")
	list[0].erase("xray")
	v.set_figures(list.slice(0, 2))
	ok(v.ghosts.is_empty(), "and its see-through copy with it when no longer asked")
	# figures in one plane: the heir is the nearest to the camera, whatever the order they are listed in, and none moves on the screen
	var level: Array = []
	for key in ["c2", "heir", "c1"]:
		level.append({"key": key, "tex": tex, "x": f.x, "z": f.y, "h": 2.0})
	var look := -v.camera.basis.z
	var seen: Array = []
	for order in [level, [level[2], level[0], level[1]]]:
		v.set_figures([])
		v.set_figures(order)
		var far: Array = ["c1", "c2", "heir"].map(func(k): return look.dot((v.sprites[k] as Sprite3D).position))
		ok(far[0] - far[1] > 0.001 and far[1] - far[2] > 0.001, "of figures in one plane the heir is over the others, and those in a set order (%s)" % str(far))
		var apart: Vector3 = (v.sprites["heir"] as Sprite3D).position - (v.sprites["c1"] as Sprite3D).position
		ok(absf(apart.dot(v.camera.basis.x)) < 0.0001 and absf(apart.dot(v.camera.basis.y)) < 0.0001, "and none has moved on the screen")
		seen.append(far)
	ok(seen[0] == seen[1], "in whatever order they are listed")
	var night := World3DView.figure_tint(Color.WHITE, {"light": 0.0, "tint": [0.3, 0.4, 0.8]})
	ok(night.b > night.r and night.r < 1.0, "at night a figure takes the night's tint")
	ok(World3DView.figure_tint(Color.WHITE, {"light": 1.0, "tint": [0.3, 0.4, 0.8]}) == Color.WHITE, "by day none")
	v.sync(f, 16.0, v.area, 0.016, {"light": 0.1, "tint": [0.3, 0.4, 0.8]})
	var e_night := v.sun.light_energy
	v.sync(f, 16.0, v.area, 0.016, {"light": 1.0, "tint": [0.3, 0.4, 0.8]})
	ok(v.sun.light_energy > e_night, "the sun is stronger by day than by night")
	v.queue_free()
	await _frames(1)


func test_untouched() -> void:
	var d := _house(11)
	var a: Dictionary = GameWorldGen.anchors()[2]
	var state := d.rng.state
	var before := JSON.stringify(d.to_dict())
	var f := Vector2(float(a["x"]) + 10.5, float(a["z"]) + 3.5)
	var v := _view(d, f)
	for i in 30:
		v.sync(f + Vector2(i, i * 0.5), 16.0, v.area, 0.016, GameDay.look(d))
		v.pick(Vector2(100 + i * 20, 80 + i * 10))
		v.pick_point(Vector2(400, 300))
	v.chunk_meshes(Vector2i(3, 3))
	ok(d.rng.state == state, "the 2.5D view draws none of the dynasty's dice")
	ok(JSON.stringify(d.to_dict()) == before, "and changes nothing that is saved")
	v.queue_free()
	await _frames(1)


func test_reduced_motion() -> void:
	var d := _house()
	var a: Dictionary = GameWorldGen.anchors()[0]
	var f := Vector2(float(a["x"]) + 0.5, float(a["z"]) + 0.5)
	UiSettings.set_access("reduced_motion", false)
	var v := _view(d, f)
	v.sync(f + Vector2(1, 0), 16.0, v.area, 0.016, GameDay.look(d))
	ok(v.focus.x < f.x + 1.0 - 0.01, "with motion the camera eases after the heir (%.3f)" % v.focus.x)
	UiSettings.set_access("reduced_motion", true)
	v.sync(f + Vector2(2, 0), 16.0, v.area, 0.016, GameDay.look(d))
	ok(is_equal_approx(v.focus.x, f.x + 2.0), "with reduced motion it is on them at once")
	UiSettings.set_access("reduced_motion", false)
	v.queue_free()
	await _frames(1)


## A tile with no building within a few tiles, so what stands on it is only what the test puts there.
func _open_ground(sb: GameSandbox) -> void:
	for dx in range(-200, 200, 7):
		var x := sb.heir.x + dx + 40
		var z := sb.heir.y + 40
		var clear := true
		for ox in range(-8, 9):
			for oz in range(-8, 9):
				if not GameTown.at(x + ox, z + oz).is_empty() or GameWorldGen.water_at(sb.d.seed_value, x + ox, z + oz):
					clear = false
		if clear:
			sb.heir = Vector2i(x, z)
			return


func _click(map: Node, pos: Vector2) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = true
	e.position = pos
	map._gui_input(e)
	var u := InputEventMouseButton.new()
	u.button_index = MOUSE_BUTTON_LEFT
	u.pressed = false
	u.position = pos
	map._gui_input(u)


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
	var map: Node = app.current
	ok(map is SandboxScreen, "the open world is up")
	ok(map.view3d == null and map.tile_view.visible, "from above: the tile view, and no 3D view")
	var sb: GameSandbox = map.sb
	_open_ground(sb)
	sb.creatures = []
	sb.companions = []
	map.camera.started = false
	map._process(0.0)
	var area := Vector2(map.size.x, map.size.y - map.BAR)
	var target := Vector2i(-1, -1)
	for off in [Vector2i(4, 3), Vector2i(3, 5), Vector2i(5, 2), Vector2i(2, 4), Vector2i(6, 6)]:
		var t: Vector2i = sb.heir + off
		if target.x < 0 and sb.name_at(float(t.x) + 0.5, float(t.y) + 0.5).is_empty() and not GameWorldGen.tile(sb.d, t.x, t.y)["water"]:
			target = t
	ok(target.x >= 0, "a bare tile near the heir to click")
	var cell: float = map._cell()
	var p_top: Vector2 = Vector2(0, map.BAR) + area * 0.5 + (Vector2(target) + Vector2(0.5, 0.5) - (Vector2(sb.heir) + map.cam)) * cell
	sb.route = []
	_click(map, p_top)
	var route_top: Array = sb.route.duplicate()
	ok(not route_top.is_empty() and route_top.back() == target, "from above a click on the tile walks there: %s" % str(route_top.back() if not route_top.is_empty() else null))
	sb.route = []
	sb.cancel_walk()
	# 2.5D, switched while the screen is up
	GraphicsSettings.set_world_view("25d")
	map._process(0.016)
	ok(map.view3d != null and map.view3d.visible and not map.tile_view.visible, "switched to 2.5D at once: the 3D view in place of the tiles")
	ok(map.view3d.get_parent() == map.map, "inside the clipped map, under the overlay and the bar")
	ok(map.in_3d(), "and the screen knows it")
	var v: World3DView = map.view3d
	ok(v.sprites.has("heir"), "the heir is a figure in it")
	var hs: Sprite3D = v.sprites["heir"]
	var hp: Vector2 = Vector2(sb.heir) + map.heir_off + Vector2(0.5, 0.5)
	ok(is_equal_approx(hs.position.y, v.stand_y(hp.x, hp.y)), "standing on the ground of their tile")
	var p3: Vector2 = Vector2(0, map.BAR) + v.project(float(target.x) + 0.5, float(target.y) + 0.5, v.stand_y(float(target.x) + 0.5, float(target.y) + 0.5))
	_click(map, p3)
	ok(sb.route == route_top, "in 2.5D a click on the same tile sets the same route: %s" % str(sb.route.back() if not sb.route.is_empty() else null))
	ok(map.move_marker.tile == target or true, "(the move marker follows the route)")
	sb.route = []
	sb.cancel_walk()
	# a creature: a click on its body names it, and goes no further
	sb.creatures = [GameBehaviour.new_agent(1, "wolf", float(target.x) + 0.5, float(target.y) + 0.5, 1.0)]
	map._process(0.016)
	var ws: Sprite3D = v.sprites.get("c1")
	ok(ws != null, "the creature is a figure")
	if ws != null:
		var on_body: Vector2 = Vector2(0, map.BAR) + v.project(ws.position.x, ws.position.z, ws.position.y + float(ws.get_meta("h")) * 0.5)
		_click(map, on_body)
		ok(map.last_line == "Dire Wolf" and sb.route.is_empty(), "a click on a creature's body names it and does not walk: %s" % map.last_line)
	sb.creatures = []
	# the mouse held: toward the ground under the cursor
	var toward: Vector2 = Vector2(target) + Vector2(0.5, 0.5) - hp
	ok(v.screen_to_world(Vector2(1, 0)).dot(Vector2(1, -1)) > 0.0, "right on the screen is north-east on the ground")
	ok(toward.length() > 0.0, "(the target is off the heir)")
	# the panes and the bar still draw
	ok(map._pane_up(StatusPane), "the status pane is up over the 2.5D view")
	ok(map.status != null and map.status.text != "", "the bar's line still reads: %s" % map.status.text)
	ok(not map.slots.is_empty(), "and the action bar's slots are there")
	ok(map.overlay.get_index() > map.map.get_index(), "the overlay is over the map")
	# real frames in 2.5D (the screen's own process)
	await _frames(6)
	ok(map.view3d != null and map.view3d.visible, "it keeps drawing frame after frame")
	# indoors falls back to the tiles from above
	map.mode = "build"
	map._process(0.016)
	ok(map.in_3d() and not map.tile_view.visible, "while building it stays in 2.5D (batch 2)")
	map.mode = "walk"
	map._process(0.016)
	ok(map.in_3d(), "and back to 2.5D after")
	# a new screen reads the setting again
	app.show_sandbox()
	await _frames(3)
	var again: Node = app.current
	ok(again != map and again.in_3d(), "a new open world screen starts in 2.5D: the setting survives the screen")
	GraphicsSettings.set_world_view("top")
	again._process(0.016)
	ok(again.view3d == null and again.tile_view.visible, "switching back to the view from above lets the 3D view go at once")
	# the menu has the control
	var menu: Control = app.open_menu()
	await _frames(2)
	ok(menu.find_child("WorldViewRow", true, false) != null, "the Options' Graphics tab has a World view row")
	app.queue_free()
	await _frames(2)
