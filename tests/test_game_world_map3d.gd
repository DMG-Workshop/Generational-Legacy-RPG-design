## The world map in 2.5D (ui/play/world_map3d.gd): with the World view at 2.5D the world map panel shows a relief model in place of the
## flat picture. The model builds for several seeds (one column a cell, the sea flat at the sea level, land above it), the camera shows
## each point where `project` says, the places' billboards stand where the flat map puts them across and on their own column's ground,
## a click or tap on a billboard selects its town and the card works as before (keys under the picture too), a tap on bare ground picks the
## tile it shows, nothing is made with the view from above, no die is drawn, and reduced motion keeps the model still (no tilt).
## Run: godot --headless --path . -s res://tests/test_game_world_map3d.gd
extends SceneTree

const WorldMapPanel := preload("res://ui/play/world_map_panel.gd")
const WorldMap3D := preload("res://ui/play/world_map3d.gd")
const UiSettings := preload("res://ui/play/ui_settings.gd")
const GraphicsSettings := preload("res://ui/play/graphics_settings.gd")

var fails := 0
var checks := 0


class FakeApp extends Node:
	var dynasty: GameDynasty

	func show_state() -> void:
		pass


func ok(cond: bool, what: String) -> void:
	checks += 1
	if not cond:
		fails += 1
		print("FAIL: ", what)


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	GameData.load_all()
	UiSettings.path = "user://test_world_map3d.cfg"
	DirAccess.remove_absolute(UiSettings.path)
	UiSettings.load_settings()
	test_data()
	await test_build()
	await test_sharp()
	await test_panel_25d()
	await test_panel_sizes()
	await test_fine()
	await test_top()
	await test_reduced_motion()
	UiSettings.set_access("reduced_motion", false)
	GraphicsSettings.set_world_view("top")
	DirAccess.remove_absolute(UiSettings.path)
	print("world map 2.5D tests: %d checks, %d failures" % [checks, fails])
	quit(1 if fails > 0 else 0)


func _fresh(seed_value: int = 7) -> GameDynasty:
	var d := GameDynasty.new_game(seed_value, "Tess", "warrior", "faetouched", "human")
	d.pending_event = {}
	return d


func test_data() -> void:
	ok(WorldMap3D.validate().is_empty(), "the shipped data passes: %s" % str(WorldMap3D.validate()))
	var dat: Dictionary = WorldMap3D.data()
	var keep: Variant = dat["pitch"]
	dat["pitch"] = 95.0
	ok(not WorldMap3D.validate().is_empty(), "a pitch past the limits is caught")
	dat["pitch"] = keep
	var rows: Array = dat["icons"]["town"]
	var row: Variant = rows[0]
	rows[0] = str(row) + "k"
	ok(not WorldMap3D.validate().is_empty(), "an icon with rows of different widths is caught")
	rows[0] = str(row).replace(".", "Z")
	ok(not WorldMap3D.validate().is_empty(), "an icon using a character not in the palette is caught")
	rows[0] = row
	ok(WorldMap3D.validate().is_empty(), "and mending the data clears it")


## A model on its own, in the tree, viewed whole on a 600-pixel picture.
func _model(d: GameDynasty, heir := Vector2i(-1, -1)) -> Node:
	var m: Node = WorldMap3D.new()
	m.setup(d, heir)
	root.add_child(m)
	return m


func test_build() -> void:
	for seed_value in [7, 11, 23]:
		var d := _fresh(seed_value)
		var rng := d.rng.state
		var t0 := Time.get_ticks_msec()
		var m := _model(d, Vector2i(160, 296))
		var built_ms := Time.get_ticks_msec() - t0
		print("seed %d: the model built in %d ms" % [seed_value, built_ms])
		var n := GameWorldMap.cells()
		ok(m.tops.size() == n * n, "seed %d: a column for every cell (%d), built in %d ms" % [seed_value, n * n, built_ms])
		var mesh: ArrayMesh = m.terrain.mesh
		ok(mesh != null and mesh.get_surface_count() == 1 and mesh.surface_get_array_len(0) > n * n * 6, "seed %d: the columns are one mesh of tops and sides" % seed_value)
		var grid := GameWorldMap.grid(d)
		var sea_ok := true
		var land_ok := true
		var high := 0.0
		for cz in n:
			for cx in n:
				var top: float = m.tops[cz * n + cx]
				var t := GameWorldMap.tile_of(cx, cz)
				if str(grid[cz][cx]) == "water":
					if GameWorldGen.body_at(d.seed_value, t.x, t.y) == "sea" and not is_zero_approx(top):
						sea_ok = false
				elif top < float(WorldMap3D.setting("shore_lift")) - 0.001:
					land_ok = false
				high = maxf(high, top)
		ok(sea_ok, "seed %d: the sea is flat at the sea level" % seed_value)
		ok(land_ok and high > 20.0, "seed %d: land stands above it, the highest column %.0f units up" % [seed_value, high])
		# the camera shows a point where `project` says
		var view := GameMapView.new()
		var side := Vector2(600, 600)
		m.set_view(view, side)
		await process_frame
		var worst := 0.0
		var pr: Rect2 = m.picture_rect()
		for p in [Vector3(100.5, 0.0, 100.5), Vector3(320.0, 30.0, 320.0), Vector3(500.0, 12.0, 80.0), Vector3(40.0, 0.0, 600.0)]:
			var through_camera: Vector2 = pr.position + m.camera.unproject_position(p) * float(m.pixel_scale)
			worst = maxf(worst, through_camera.distance_to(m.project(p.x, p.z, p.y)))
		ok(worst < 1.5, "seed %d: the camera draws a point where project says (worst %.2f px)" % [seed_value, worst])
		# the billboards stand where the flat map puts the places across, on their own column, north above south
		m.sync_marks(GameTravel.NONE)
		var across := 0.0
		var foot := 0.0
		var places := 0
		for mk in GameWorldMap.markers(d):
			var s: Sprite3D = m.marks.get_node_or_null("Place_" + str(mk["id"]))
			if s == null:
				continue
			places += 1
			var flat := view.cell_px(mk["cell"], side)
			across = maxf(across, absf(m.marker_px(mk).x - flat.x))
			foot = maxf(foot, m.project(s.position.x, s.position.z, s.position.y).distance_to(m.marker_px(mk)))
		ok(places == GameWorldMap.markers(d).size(), "seed %d: a billboard for every place (%d)" % [seed_value, places])
		ok(across < 1.0, "seed %d: each stands where the flat map draws it across (worst %.2f px)" % [seed_value, across])
		ok(foot < 1.0, "seed %d: and its middle is where a click hits it (worst %.2f px)" % [seed_value, foot])
		var hm: Dictionary = GameWorldMap.markers(d).filter(func(x): return x["id"] == "hearthmere")[0]
		var km: Dictionary = GameWorldMap.markers(d).filter(func(x): return x["id"] == "kingshold")[0]
		ok((int(km["z"]) < int(hm["z"])) == (m.marker_px(km).y < m.marker_px(hm).y), "seed %d: north stays up" % seed_value)
		ok(m.marks.get_node_or_null("Ring") != null and m.marks.get_node_or_null("Heir") != null, "seed %d: the family's place has its ring and the heir a dot" % seed_value)
		# a point of the picture goes back to the tile it shows
		var back := 0
		var tried := 0
		for cz in range(4, n - 4, 9):
			for cx in range(4, n - 4, 9):
				var t := GameWorldMap.tile_of(cx, cz)
				tried += 1
				var got: Vector2i = m.tile_at(m.tile_px(t))
				if GameWorldMap.cell_of(got.x, got.y) == Vector2i(cx, cz) or m.tops[cz * n + cx] < m.top_of_cell(GameWorldMap.cell_of(got.x, got.y)):
					back += 1   # (the right cell, or a taller column in front of it)
		ok(back == tried, "seed %d: a point of the picture goes back to the column it shows (%d of %d)" % [seed_value, back, tried])
		# zoomed and panned
		view.zoom_at(3.0, side * 0.5, side)
		view.centre_on_tile(Vector2i(160, 296))
		m.set_view(view, side)
		await process_frame
		ok(absf(m.tile_px(Vector2i(160, 296)).x - side.x * 0.5) < 2.0, "seed %d: zoomed in on the heir, the heir is in the middle across" % seed_value)
		ok(m.marks.get_node("Heir").pixel_size < float(m.pixel_scale * m.icon_px) / (side.x / WorldMap3D.span()) * 0.5, "seed %d: and the billboards keep their size on the screen" % seed_value)
		ok(d.rng.state == rng, "seed %d: no dice are drawn" % seed_value)
		m.queue_free()
		await process_frame


## The model is drawn for the screen's own pixels: one of its pixels covers a whole number of them and lies on them, at any window's size.
func test_sharp() -> void:
	var d := _fresh()
	var m := _model(d, Vector2i(160, 296))
	var icon := float(WorldMap3D.setting("icon_pixels"))
	var view := GameMapView.new()
	view.zoom_at(1.7, Vector2(200, 180), Vector2(522, 522))
	for scale in [0.75, 1.0, 1.25, 1.5, 2.0, 2.3, 3.0]:
		for phone in [false, true]:
			var how: Dictionary = WorldMap3D.fit(scale, phone)
			ok(int(how["real"]) >= 1 and is_equal_approx(float(how["pixel"]) * scale, float(how["real"])), "at %.2f a pixel of the picture covers %d of the screen's" % [scale, how["real"]])
			ok(float(how["icon"]) * float(how["pixel"]) >= icon * 0.6 and float(how["icon"]) * float(how["pixel"]) <= icon * 1.5, "and an icon stays about as large (%.2f layout pixels to its pixel)" % (float(how["icon"]) * float(how["pixel"])))
		ok(int(WorldMap3D.fit(scale, false)["real"]) == int(WorldMap3D.setting("real_pixels")), "a computer draws it as finely as its screen, at %.2f" % scale)
		for side in [Vector2(522, 522), Vector2(333.5, 333.5)]:
			for corner in [Vector2(40, 77) * scale, Vector2(61.37, 115.5)]:
				m.set_view(view, side, scale, corner)
				await process_frame
				var r: Rect2 = m.picture_rect()
				var at: Vector2 = corner + r.position * scale
				var real: Vector2 = r.size * scale / Vector2(m.vp_size)
				ok(at.distance_to(at.round()) < 0.01 and real.distance_to(real.round()) < 0.001, "at %.2f the picture lies on whole pixels of the screen (%s, %s each)" % [scale, at, real])
				ok(r.position.x <= 0.001 and r.position.y <= 0.001 and r.end.x >= side.x - 0.001 and r.end.y >= side.y - 0.001, "and covers the whole panel (%s of %s)" % [r, side])
				var worst := 0.0
				for p in [Vector3(100.5, 0.0, 100.5), Vector3(320.0, 30.0, 320.0), Vector3(500.0, 12.0, 80.0)]:
					worst = maxf(worst, (r.position + m.camera.unproject_position(p) * float(m.pixel_scale)).distance_to(m.project(p.x, p.z, p.y)))
				ok(worst < 0.1, "and shows a point where project says (worst %.3f px)" % worst)
	# a drag moves the picture and leaves the billboards be; a zoom makes them again
	var heir: Node = m.marks.get_node("Heir")
	view.pan_px(Vector2(30, 12), Vector2(522, 522))
	m.set_view(view, Vector2(522, 522), 3.0, Vector2(61.37, 115.5))
	m.set_view(view, Vector2(522, 522), 3.0, Vector2(61.37, 115.5))
	var after_zoom: Node = m.marks.get_node("Heir")
	view.pan_px(Vector2(-11, 7), Vector2(522, 522))
	m.set_view(view, Vector2(522, 522), 3.0, Vector2(61.37, 115.5))
	ok(not is_same(heir, after_zoom) and is_same(after_zoom, m.marks.get_node("Heir")), "a drag makes no billboard again")
	m.queue_free()
	await process_frame


## The map opened in windows of several sizes: the model has as many pixels as the screen shows it on.
func test_panel_sizes() -> void:
	GraphicsSettings.set_world_view("25d")
	var was := root.size
	var d := _fresh()
	for s in [Vector2i(1280, 720), Vector2i(1920, 1080), Vector2i(2560, 1440), Vector2i(1600, 1200)]:
		root.size = s
		await process_frame
		var panel := _panel(d)
		for i in 3:
			await process_frame
		var scale: float = root.get_final_transform().get_scale().x
		var m3: Node = panel.map3d
		var shown: Vector2 = panel.canvas.size * scale
		ok(m3.vp_size.x >= int(shown.x) and m3.vp_size.x <= int(shown.x) + 2, "in a window of %s the model is drawn %d pixels wide for %.0f on the screen" % [s, m3.vp_size.x, shown.x])
		var at: Vector2 = root.get_final_transform() * (panel.canvas.get_global_transform_with_canvas() * m3.picture_rect().position)
		ok(at.distance_to(at.round()) < 0.02, "and lies on its whole pixels (%s)" % at)
		panel.queue_free()
		await process_frame
	# the window made larger while the map is open
	root.size = Vector2i(1280, 720)
	await process_frame
	var open := _panel(d)
	for i in 3:
		await process_frame
	var before: int = open.map3d.vp_size.x
	root.size = Vector2i(2560, 1440)
	for i in 3:
		await process_frame
	ok(open.map3d.vp_size.x >= before * 2 - 2, "a window made larger draws it finer at once (%d, then %d)" % [before, open.map3d.vp_size.x])
	open.queue_free()
	root.size = was
	await process_frame


## The finer model a computer makes while the map is up: made on workers a piece at a time, the same as made here, shown whole or not at all,
## every point still where `project` says, and kept for the next opening.
func test_fine() -> void:
	var d := _fresh(11)
	GameWorldGen.sync(d)
	var split := int(WorldMap3D.setting("fine_split"))
	ok(split >= 2 and WorldMap3D.fine_cells() == GameWorldMap.cells() * split, "the finer model has %d columns a side" % WorldMap3D.fine_cells())
	var m := _model(d, Vector2i(160, 296))
	var view := GameMapView.new()
	m.set_view(view, Vector2(600, 600))
	await process_frame
	ok(not m.fine and not m.is_processing() and m._fine_jobs.is_empty(), "without threads (a test) the first model stays, and nothing works on another")
	m.queue_free()
	await process_frame
	GameChunkStream.mode = GameChunkStream.Mode.THREADED
	m = _model(d, Vector2i(160, 296))
	m.set_view(view, Vector2(600, 600))
	var at: Vector2 = m.cell_px(Vector2i(40, 40))
	var focus: Vector3 = m.focus
	var pieces: int = WorldMap3D.fine_pieces() * WorldMap3D.fine_pieces()
	var took := 0
	var worst := 0
	var jobs := 0
	var half_shown := 0
	var t0 := Time.get_ticks_msec()
	while not m.fine and Time.get_ticks_msec() - t0 < 120000:
		var was: int = WorldMap3D._fine["made"].size()
		await process_frame
		var now: int = WorldMap3D._fine["made"].size()
		worst = maxi(worst, now - was)
		took += now - was
		jobs = maxi(jobs, m._fine_jobs.size())
		if not m.fine and (m.fine_model.visible or not m.terrain.visible):
			half_shown += 1
	ok(m.fine and took == pieces, "all its %d pieces are made while the map is up (%d)" % [pieces, took])
	ok(worst <= WorldMap3D.FINE_TAKES and jobs <= WorldMap3D.FINE_JOBS, "a frame takes %d pieces at most, with %d on workers" % [worst, jobs])
	ok(half_shown == 0 and m.fine_model.visible and not m.terrain.visible and m.fine_model.get_child_count() == pieces, "it takes the first model's place in one frame, whole")
	ok(not m.is_processing() and m._fine_jobs.is_empty() and GameChunkStream._side.is_empty(), "and then nothing works any more")
	m.set_view(view, Vector2(600, 600))
	ok(m.focus == focus and absf(m.cell_px(Vector2i(40, 40)).x - at.x) < 0.01, "the picture does not move for it")
	# the pieces are the land's own, and meet: every column has its top, and a side wherever a neighbour's is lower
	var side := WorldMap3D.fine_cells()
	var fs := WorldMap3D.fine_step()
	var tops: PackedFloat32Array = WorldMap3D._fine["tops"]
	var wrong := 0
	for cz in range(0, side, 7):
		for cx in range(0, side, 7):
			var tx := cx * int(fs) + int(fs) / 2
			var tz := cz * int(fs) + int(fs) / 2
			var body := GameWorldGen.body_at(d.seed_value, tx, tz)
			var kind := "water" if body in ["sea", "lake"] else GameWorldGen.biome_at(d.seed_value, tx, tz)
			if not is_equal_approx(tops[cz * side + cx], float(WorldMap3D.look_of(GameWorldGen._surface(d.seed_value, tx, tz), kind, 0)["top"])):
				wrong += 1
	ok(wrong == 0, "every column stands as high as its tile (%d do not)" % wrong)
	var here: Array = WorldMap3D.fine_piece(null, d.seed_value, Vector2i(3, 2))
	var made: Array = (WorldMap3D._fine["made"][Vector2i(3, 2)] as ArrayMesh).surface_get_arrays(0)
	ok(here[1][Mesh.ARRAY_VERTEX] == made[Mesh.ARRAY_VERTEX], "a worker's piece is the one made here")
	var area := 0.0
	for p in WorldMap3D._fine["made"]:
		var vs: PackedVector3Array = WorldMap3D._fine["made"][p].surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		for i in range(0, vs.size(), 3):
			area += absf((vs[i + 1] - vs[i]).cross(vs[i + 2] - vs[i]).y) * 0.5
	ok(absf(area - WorldMap3D.span() * WorldMap3D.span()) < 1.0, "the tops cover the whole map once, with no hole (%.0f tiles of %.0f)" % [area, WorldMap3D.span() * WorldMap3D.span()])
	# the places stand on it and are hit where they stand; a point goes back to the column it shows
	m.sync_marks(GameTravel.NONE)
	var foot := 0.0
	for mk in GameWorldMap.markers(d):
		var s: Sprite3D = m.marks.get_node("Place_" + str(mk["id"]))
		foot = maxf(foot, m.project(s.position.x, s.position.z, s.position.y).distance_to(m.marker_px(mk)))
	ok(foot < 1.0, "a click hits a place where its billboard stands (worst %.2f px)" % foot)
	var back := 0
	var tried := 0
	for cz in range(6, side - 6, 13):
		for cx in range(6, side - 6, 13):
			var t := Vector2i(cx * int(fs) + 1, cz * int(fs) + 1)
			var got: Vector2i = m.tile_at(m.tile_px(t))
			tried += 1
			if got / int(fs) == t / int(fs) or m.surface_at(got.x, got.y) > m.surface_at(t.x, t.y):
				back += 1
	ok(back == tried, "a point of the picture goes back to the column it shows (%d of %d)" % [back, tried])
	m.queue_free()
	await process_frame
	# the next opening has it at once
	m = _model(d, Vector2i(160, 296))
	m.set_view(view, Vector2(600, 600))
	ok(m.fine and m.tops.is_empty() and m.focus == focus, "opened again the map has the finer model at once, looking where it did")
	m.queue_free()
	await process_frame
	# land that changed is made again; a map shut half way leaves nothing running
	GameWorldGen.note_drawn(Rect2i(100, 100, 4, 4))
	m = _model(d, Vector2i(160, 296))
	m.set_view(view, Vector2(600, 600))
	ok(not m.fine and WorldMap3D._fine["made"].is_empty(), "when the land of the home map changes it is let go")
	for i in 3:
		await process_frame
	ok(m._fine_jobs.size() > 0, "and made again")
	GameWorldGen.begin_places_change()
	ok(GameChunkStream._side.is_empty(), "a change of the places waits for the workers")
	GameWorldGen.end_places_change()
	m.free()
	ok(GameChunkStream._side.is_empty(), "a map shut before it is whole leaves no worker running")
	GameChunkStream.mode = GameChunkStream.Mode.AUTO
	UiSettings.force_mobile = 1
	m = _model(d, Vector2i(160, 296))
	m.finish_fine()
	ok(not m.fine and not m.is_processing(), "a phone keeps the first model")
	UiSettings.force_mobile = 0
	m.queue_free()
	WorldMap3D._fine = {}
	await process_frame


func _panel(d: GameDynasty, sb: GameSandbox = null) -> Control:
	var panel: Control = WorldMapPanel.new()
	panel.dynasty = d
	panel.sb = sb
	panel.heir_tile = sb.heir if sb != null else Vector2i(160, 296)
	root.add_child(panel)
	return panel


func _click(canvas: Control, at: Vector2) -> void:
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = true
	ev.position = at
	canvas._gui_input(ev)
	ev.pressed = false
	canvas._gui_input(ev)


func test_panel_25d() -> void:
	GraphicsSettings.set_world_view("25d")
	var d := _fresh()
	d.heir.gold = 3
	var sb := GameSandbox.start(d)
	sb.creatures.clear()
	var rng := d.rng.state
	var panel := _panel(d, sb)
	await process_frame
	await process_frame
	ok(panel.map3d != null and panel.find_child("Map3D", true, false) != null, "with 2.5D the panel holds the relief model")
	var canvas: Control = panel.canvas
	canvas.size = Vector2(640, 640)
	canvas.queue_redraw()
	await process_frame
	await process_frame
	var m3: Node = panel.map3d
	ok(m3.size == canvas.size, "the model is set to the picture's size")
	var k: Dictionary = GameWorldMap.markers(d).filter(func(x): return x["id"] == "kingshold")[0]
	var at: Vector2 = m3.marker_px(k)
	_click(canvas, at + Vector2(3, 2))
	ok(panel.selected == "kingshold", "a click on Kingshold's billboard selects it")
	ok(str(canvas._get_tooltip(at)).contains("Kingshold"), "and its tooltip names it")
	var title := panel.find_child("CardTitle", true, false) as Label
	ok(title != null and title.text == "Kingshold (City)", "the card comes up as on the flat map: %s" % (title.text if title != null else ""))
	var book := panel.find_child("BookButton", true, false) as Button
	ok(book != null and book.disabled and panel.find_child("Reason", true, false) != null, "Book travel is shut with 3 gold and says why under the keys")
	(panel.find_child("PinButton", true, false) as Button).pressed.emit()
	await process_frame
	canvas.queue_redraw()
	await process_frame
	ok(GameTravel.pin_place(d) == "kingshold" and m3.marks.get_node_or_null("Flag") != null, "Pin it pins the town and the flag stands on the model")
	(panel.find_child("Town_ironford", true, false) as Button).pressed.emit()
	await process_frame
	ok(panel.selected == "ironford" and (panel.find_child("CardTitle", true, false) as Label).text == "Ironford (Town)", "a town's key under the picture still selects it")
	# a tap on bare ground: the tile it shows (at (300, 420), or on a new game's map, where the seed puts the towns, the first ground from
	# there out that no town's marker is near)
	var spot := Vector2i(300, 420)
	var sp: Vector2 = m3.tile_px(spot)
	var far_from_all := false
	for j in 64:
		spot = Vector2i(300, 420) + Vector2i(int(round(cos(float(j) * 2.4) * float(j) * 4.0)), int(round(sin(float(j) * 2.4) * float(j) * 4.0)))
		sp = m3.tile_px(spot)
		far_from_all = true
		for mk in GameWorldMap.town_markers(d):
			if m3.marker_px(mk).distance_to(sp) < 30.0:
				far_from_all = false
		if far_from_all:
			break
	_click(canvas, sp)
	ok(far_from_all and panel.selected == "" and panel.selected_spot != GameTravel.NONE, "a tap on bare ground selects the spot")
	ok(GameWorldMap.cell_of(panel.selected_spot.x, panel.selected_spot.y) == GameWorldMap.cell_of(spot.x, spot.y) or m3.top_of_cell(GameWorldMap.cell_of(panel.selected_spot.x, panel.selected_spot.y)) > m3.top_of_cell(GameWorldMap.cell_of(spot.x, spot.y)),
		"and it is the ground under the finger (%s for %s)" % [panel.selected_spot, spot])
	# the keys and the wheel move the same view
	var before: Vector2 = m3.cell_px(k["cell"])
	var key := InputEventKey.new()
	key.keycode = KEY_EQUAL
	key.pressed = true
	canvas._gui_input(key)
	canvas.queue_redraw()
	await process_frame
	ok(panel.view.zoom > 1.0 and m3.cell_px(k["cell"]) != before, "the + key zooms the model as it zooms the flat map")
	panel.select("kingshold")
	canvas.queue_redraw()
	await process_frame
	_click(canvas, m3.marker_px(k))
	ok(panel.selected == "kingshold", "and a billboard is still hit where it is drawn when zoomed")
	ok(d.rng.state == rng, "no dice are drawn by the panel in 2.5D")
	panel.queue_free()
	await process_frame
	# the panel opened from the screen's Map button gets the model too, with the open world
	var d2 := _fresh()
	var app := FakeApp.new()
	app.dynasty = d2
	root.add_child(app)
	var scr: Control = load("res://ui/play/sandbox_screen.gd").new()
	scr.app = app
	scr.size = Vector2(1280, 720)
	root.add_child(scr)
	await process_frame
	await process_frame
	scr.sb.creatures.clear()
	scr._open_world_map()
	await process_frame
	var opened: Control = null
	for c in scr.get_children():
		if c.get_script() == WorldMapPanel and not c.is_queued_for_deletion():
			opened = c
	ok(opened != null and opened.map3d != null and opened.sb == scr.sb, "the screen's map opens in 2.5D with the open world")
	scr.queue_free()
	app.queue_free()
	await process_frame
	GraphicsSettings.set_world_view("top")


func test_top() -> void:
	GraphicsSettings.set_world_view("top")
	var d := _fresh()
	var panel := _panel(d)
	await process_frame
	await process_frame
	ok(panel.map3d == null and panel.find_child("Map3D", true, false) == null, "with the view from above there is no model: the panel is as it was")
	ok(panel.find_children("*", "SubViewport", true, false).is_empty(), "and no viewport")
	panel.queue_free()
	await process_frame


func test_reduced_motion() -> void:
	GraphicsSettings.set_world_view("25d")
	var d := _fresh()
	var panel := _panel(d)
	await process_frame
	await process_frame
	var m3: Node = panel.map3d
	var canvas: Control = panel.canvas
	var p0: float = m3.pitch
	UiSettings.set_access("reduced_motion", false)
	var key := InputEventKey.new()
	key.keycode = KEY_PAGEUP
	key.pressed = true
	canvas._gui_input(key)
	ok(m3.pitch > p0, "Page Up tilts the model (%.0f to %.0f degrees)" % [p0, m3.pitch])
	for i in 40:
		m3.tilt(10.0)
	ok(is_equal_approx(m3.pitch, float(WorldMap3D.setting("pitch_max"))), "a tilt stops at the data's limit")
	var drag := InputEventMouseButton.new()
	drag.button_index = MOUSE_BUTTON_RIGHT
	drag.pressed = true
	canvas._gui_input(drag)
	var mm := InputEventMouseMotion.new()
	mm.relative = Vector2(0, 40)
	canvas._gui_input(mm)
	ok(m3.pitch < float(WorldMap3D.setting("pitch_max")), "a drag with the right button tilts it back")
	drag.pressed = false
	canvas._gui_input(drag)
	UiSettings.set_access("reduced_motion", true)
	var still: float = m3.pitch
	canvas._gui_input(key)
	drag.pressed = true
	canvas._gui_input(drag)
	canvas._gui_input(mm)
	ok(m3.pitch == still and not m3.tilt(5.0), "with reduced motion the model does not tilt")
	ok(not m3.is_processing(), "and nothing in it moves by itself")
	UiSettings.set_access("reduced_motion", false)
	panel.queue_free()
	await process_frame
	GraphicsSettings.set_world_view("top")
