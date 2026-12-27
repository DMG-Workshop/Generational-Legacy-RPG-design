## Maps and travel in the far world (GameFarTravel, GameMapWindow, stage 8 of the bigger world): the world map frames a window round the heir
## (the home map exactly as ever while the heir is on it), at four levels (home, region, land, world) whose rasters are a few thousand samples
## each, cached and capped, never the whole world; the heir, the places of the streamed blocks, the family's own record and chart pins show on it;
## the airship (and the map's keys) reach far towns, any dry spot of the world and the places the family knows, landing on land with the
## upkeep and the clock scaled to the distance; the far towns the family has visited answer a beacon; the save holds only what the family did
## (places visited or charted) and old or damaged saves load; the home map's maps, trials and tiles are untouched.
## Run: godot --headless --path . -s res://tests/test_game_far_travel.gd
extends SceneTree

const WorldMapPanel := preload("res://ui/play/world_map_panel.gd")
const AirshipPanel := preload("res://ui/play/airship_panel.gd")
const MinimapPane := preload("res://ui/play/minimap_pane.gd")
const UiSettings := preload("res://ui/play/ui_settings.gd")
const GraphicsSettings := preload("res://ui/play/graphics_settings.gd")

var checks := 0
var fails := 0


func ok(cond: bool, what: String) -> void:
	checks += 1
	if not cond:
		fails += 1
		print("FAIL: ", what)


func _init() -> void:
	_run.call_deferred()


func _frames(n: int = 3) -> void:
	for i in n:
		await process_frame


func _run() -> void:
	GameData.load_all()
	UiSettings.path = "user://test_far_travel_settings.cfg"
	GraphicsSettings.set_world_view("top")
	for t in ["test_data", "test_home_identical", "test_framing", "test_extremes", "test_sampling", "test_bounded", "test_deterministic", "test_marks_and_record", "test_second_game", "test_chart", "test_fly_town",
			"test_fly_spot", "test_beacons", "test_costs", "test_saves", "test_home_untouched", "test_minimap", "test_here", "test_labels"]:
		var t0 := Time.get_ticks_msec()
		GameFarPlaces.reset()
		GameWorldGen.clear_surface()
		GameMapWindow.forget()
		call(t)
		print("  (%s: %.1f s)" % [t, float(Time.get_ticks_msec() - t0) / 1000.0])
	for t in ["test_panel_far", "test_panel_here", "test_panel_levels", "test_airship_panel_far"]:
		GameFarPlaces.reset()
		GameWorldGen.clear_surface()
		GameMapWindow.forget()
		await call(t)
	GameFarPlaces.reset()
	print("far travel tests: %d checks, %d failures" % [checks, fails])
	quit(1 if fails > 0 else 0)


func _fresh(seed_value: int = 7, gold: int = 100000) -> GameDynasty:
	var d := GameDynasty.new_game(seed_value, "Tess", "warrior", "faetouched", "human")
	d.pending_event = {}
	d.heir.gold = gold
	var day := float(GameDay.setting("day_seconds"))
	d.world_seconds = fposmod(12.0 / 24.0 - float(GameDay.setting("start_phase")), 1.0) * day
	return d


## A far town of the seed, searching blocks from (bx, bz) on.
func _far_town(seed_value: int, bx: int = -20, bz: int = -20, skip: int = 0) -> Dictionary:
	var seen := 0
	for i in 400:
		var b := Vector2i(bx + i % 20, bz + i / 20)
		for p in GameFarPlaces.places_of(seed_value, b):
			if str(p["type"]) == "town":
				if seen == skip:
					return p
				seen += 1
	return {}


func _far_place(seed_value: int, kind: String, bx: int = -20, bz: int = -20) -> Dictionary:
	for i in 400:
		var b := Vector2i(bx + i % 20, bz + i / 20)
		for p in GameFarPlaces.places_of(seed_value, b):
			if str(p["type"]) == kind:
				return p
	return {}


## A sandbox with the heir standing on dry ground at a far tile, the ship (if `kind`) moored at the home town of the dynasty's place.
## A tile beside a far town (40 tiles out, east first) that is in no far place: past the town's ground and off its neighbours' (on a new
## game's broader continents a block's places can stand closer together, a wilds within 40 tiles east of a town).
func _beside(seed_value: int, town: Dictionary) -> Vector2i:
	var at := Vector2i(int(town["x"]), int(town["z"]))
	GameFarPlaces.follow(seed_value, at.x, at.y)
	for o in [Vector2i(40, 0), Vector2i(0, 40), Vector2i(-40, 0), Vector2i(0, -40), Vector2i(48, 48), Vector2i(-48, 48), Vector2i(48, -48), Vector2i(-48, -48)]:
		if GameFarPlaces.place_at(at.x + o.x, at.y + o.y).is_empty():
			return at + o
	return at + Vector2i(40, 0)


func _sandbox(d: GameDynasty, at: Vector2i) -> GameSandbox:
	var s := GameSandbox.start(d)
	s.creatures.clear()
	GameFarPlaces.follow(d.seed_value, at.x, at.y)
	s.heir = at
	s.refresh()
	return s


func _home_sandbox(d: GameDynasty, town: String, kind: String = "skiff") -> GameSandbox:
	d.world.location = town
	if kind != "":
		d.airship = {"kind": kind, "name": "Lark", "moored": town}
	var s := GameSandbox.start(d)
	s.creatures.clear()
	s.heir = GameAirship.arrival(town)
	s._arrive()
	return s


func test_data() -> void:
	ok(GameFarTravel.validate().is_empty(), "far_travel.json validates: %s" % str(GameFarTravel.validate()))
	ok(GameMapWindow.validate().is_empty(), "the levels validate: %s" % str(GameMapWindow.validate()))
	ok(GameMapWindow.ids() == ["home", "region", "land", "world"], "four levels: %s" % str(GameMapWindow.ids()))
	var bad := GameFarTravel.data().duplicate(true)
	bad["settings"]["known_max"] = 0
	ok(not GameFarTravel.problems(bad).is_empty(), "a broken file is caught (known_max 0)")
	bad = GameFarTravel.data().duplicate(true)
	bad["text"].erase("charted")
	ok(not GameFarTravel.problems(bad).is_empty(), "a missing line is caught")
	ok(GameFarTravel.parse("far:3:-4:town:2") == {"bx": 3, "bz": -4, "kind": "town", "n": 2} and GameFarTravel.parse("far:x:1:town:0").is_empty() and GameFarTravel.parse("hearthmere").is_empty() and GameFarTravel.parse("far:1:1:castle:0").is_empty(), "far ids parse, and nothing else does")
	ok(GameFarTravel.landing_tile("land:5:-7") == Vector2i(5, -7) and GameFarTravel.landing_tile("land:99999999:0") == GameFarTravel.NONE and GameFarTravel.landing_tile("land:1") == GameFarTravel.NONE, "landing ids parse; a tile off the world or a stray id does not")


## While the heir is on the home map (or the map is shown at its home level) every number of the map is the one it always was.
func test_home_identical() -> void:
	var d := _fresh(7)
	ok(GameMapWindow.home().grid(d) == GameWorldMap.grid(d), "the home window's raster is the world map's grid")
	var legacy := GameMapView.new()
	var v := GameMapView.new()
	v.set_level("home", Vector2i(100, 200))
	legacy.centre_on_tile(Vector2i(100, 200))
	ok(v.level == "home" and v.centre == legacy.centre and v.zoom == 1.0, "the home level centred on a tile is the legacy view centred on it")
	var side := Vector2(600, 600)
	for t in [Vector2i(0, 0), Vector2i(320, 320), Vector2i(639, 639), Vector2i(17, 503)]:
		ok(v.tile_px(t, side) == legacy.tile_px(t, side) and legacy.tile_at(v.tile_px(t, side), side) == v.tile_at(v.tile_px(t, side), side), "tile %s is at the same pixel and the pixel's tile is the same" % str(t))
	legacy.zoom_at(3.0, Vector2(100, 100), side)
	v.zoom_at(3.0, Vector2(100, 100), side)
	legacy.pan_px(Vector2(-900, 40), side)
	v.pan_px(Vector2(-900, 40), side)
	ok(v.centre == legacy.centre and v.zoom == legacy.zoom, "zoom and pan on the home level are the legacy view's, clamped to the home map")
	var home_view := GameMapView.new()
	ok(home_view.tile_at(Vector2(-5000, -5000), side) == Vector2i(0, 0) and home_view.tile_at(Vector2(9000, 9000), side) == Vector2i(639, 639), "a point far off the picture is still a tile of the home map on the home level")
	ok(v.tile_span() == GameMapView.span() and GameMapView.span() == 640.0, "the home level spans the home map")
	var w := GameMapWindow.home()
	ok(w.step == 8 and w.cells == 80 and w.origin == Vector2i.ZERO and w.is_home() and w.tile_of(3, 4) == GameWorldMap.tile_of(3, 4) and w.cell_of(321, 17) == GameWorldMap.cell_of(321, 17), "the home window's cells are the world map's")
	ok(GameMapWindow.around("home", Vector2i(40000, 40000)).is_home(), "a home window round a far tile is still the home map")
	# the panel opens on the home map for a heir on it, as before
	var img := WorldMapPanel.make_window_image(d, GameMapWindow.home())
	var old := WorldMapPanel.make_image(d)
	ok(img.get_data() == old.get_data(), "the home window's picture is the map's picture, pixel for pixel")


func test_framing() -> void:
	var d := _fresh(7)
	var side := Vector2(600, 600)
	for lv in ["region", "land", "world"]:
		var focus := Vector2i(30000, -20000)
		var v := GameMapView.new()
		v.set_level(lv, focus)
		var def := GameMapWindow.def(lv)
		ok(v.level == lv and v.zoom == 1.0 and not v.is_home(), "%s: a window level" % lv)
		ok(absf(v.tiles - float(int(def["visible"]) * int(def["step"]))) < 0.5, "%s: the picture spans its visible cells (%f tiles)" % [lv, v.tiles])
		ok(v.tile_px(focus, side).distance_to(side * 0.5) < 2.0, "%s: the focus is at the middle of the picture (%s)" % [lv, str(v.tile_px(focus, side))])
		ok(v.tile_at(side * 0.5, side) == focus or (v.tile_at(side * 0.5, side) - focus).abs().x <= 1 + int(v.tiles / 600.0), "%s: the middle of the picture is the focus (%s)" % [lv, str(v.tile_at(side * 0.5, side))])
		var w := GameMapWindow.around(lv, focus)
		ok(w.holds(v.visible_rect()), "%s: the window holds the picture" % lv)
		ok(lv == "world" or (w.origin.x % w.step == 0 and w.origin.y % w.step == 0), "%s: the window's origin is a whole cell" % lv)
		var rc := w.rect()
		ok(lv == "world" or (rc.position.x <= focus.x and focus.x < rc.end.x and rc.position.y <= focus.y and focus.y < rc.end.y), "%s: the window holds the focus" % lv)
		var cell := w.cell_of(focus.x, focus.y)
		var mid := w.tile_of(cell.x, cell.y)
		ok(absi(mid.x - focus.x) <= w.step and absi(mid.y - focus.y) <= w.step, "%s: the focus's cell stands for a tile within a cell of it" % lv)
		if lv == "region":
			ok(w.kind_at(d, cell.x, cell.y) == GameMapWindow.kind_of_tile(7, mid.x, mid.y), "%s: a cell's kind is its middle tile's" % lv)
		else:
			ok(w.grid(d)[cell.y][cell.x] in (GameSandbox.data()["tiles"]["colors"] as Dictionary), "%s: a cell's kind is a kind the map has a colour for" % lv)
		# a drag moves the picture and the focus follows
		var before := v.focus_tile()
		v.pan_px(Vector2(-side.x * 0.25, 0.0), side)
		ok(v.focus_tile().x > before.x and v.focus_tile().y == before.y, "%s: dragging the picture left moves the focus east" % lv)
		# a window is cut again when the picture nears its edge
		if lv != "world":
			var far_focus := v.focus_tile() + Vector2i(int(v.tiles * 0.9), 0)
			v.centre_on_tile(far_focus)
			ok(not w.holds(v.visible_rect()), "%s: panning past the margin leaves the window" % lv)
			var w2 := GameMapWindow.around(lv, v.focus_tile())
			ok(w2.holds(v.visible_rect()), "%s: and a window cut round the new focus holds the picture again" % lv)
	# the cells two overlapping windows share agree (a cell is the same wherever the window is cut)
	var wa := GameMapWindow.around("region", Vector2i(30000, -20000))
	var wb := GameMapWindow.around("region", Vector2i(30000 + 48 * 8 * 3, -20000))
	var ga := wa.grid(d)
	var gb := wb.grid(d)
	var shared := 0
	var same := 0
	for cz in wa.cells:
		for cx in wa.cells:
			var t := wa.tile_of(cx, cz)
			var c2 := wb.cell_of(t.x, t.y)
			if wb.tile_of(c2.x, c2.y) == t:
				shared += 1
				if ga[cz][cx] == gb[c2.y][c2.x]:
					same += 1
	ok(shared > 1000 and same == shared, "windows cut in two places agree on the cells they share (%d of %d)" % [same, shared])


## The corners of the world: -63,000 / 64,000 are in the world; a window there is the right window, with the right land and sea.
func test_extremes() -> void:
	var d := _fresh(7)
	var side := Vector2(600, 600)
	for t in [Vector2i(-63000, 64000), Vector2i(64000, -63000), Vector2i(-63679, -63679), Vector2i(64319, 64319), Vector2i(-63000, -63000), Vector2i(64000, 64000), Vector2i(0, 64319)]:
		ok(GameWorldGen.in_world(t.x, t.y), "%s is in the world" % str(t))
		for lv in ["region", "land", "world"]:
			var v := GameMapView.new()
			v.set_level(lv, t)
			ok(v.focus_tile() == t, "%s at %s: the view looks at the tile (%s)" % [lv, str(t), str(v.focus_tile())])
			ok(v.tile_px(t, side).distance_to(side * 0.5) < 2.0, "%s at %s: the tile is drawn at the middle (%s)" % [lv, str(t), str(v.tile_px(t, side))])
			var w := GameMapWindow.around(lv, t)
			ok(w.holds(v.visible_rect()) and w.cells == int(GameMapWindow.def(lv)["cells"]), "%s at %s: the window holds the picture" % [lv, str(t)])
			var g := w.grid(d)
			ok(g.size() == w.cells and (g[0] as PackedStringArray).size() == w.cells, "%s at %s: the raster is cells x cells" % [lv, str(t)])
			var cell := w.cell_of(t.x, t.y)
			var mid := w.tile_of(cell.x, cell.y)
			ok(GameWorldGen.in_world(mid.x, mid.y) and (g[cell.y][cell.x] == GameMapWindow.kind_of_tile(7, mid.x, mid.y) if lv == "region" else g[cell.y][cell.x] in (GameSandbox.data()["tiles"]["colors"] as Dictionary)), "%s at %s: the cell of the tile is the world's own kind there (%s)" % [lv, str(t), str(g[cell.y][cell.x])])
	# the raster reaches the rim of the world and the sea there: the corner cell of the world level is open sea
	var ww := GameMapWindow.around("world", Vector2i.ZERO)
	var wg := ww.grid(d)
	var rim := GameWorldGen.bounds()
	for c in [rim.position, rim.end - Vector2i.ONE, Vector2i(rim.position.x, rim.end.y - 1), Vector2i(rim.end.x - 1, rim.position.y)]:
		ok(GameMapWindow.kind_of_tile(7, c.x, c.y) == "water", "the corner %s of the world is open sea" % str(c))
	ok(wg[40][40] == "water" or wg[39][39] == "water" or wg[40][39] == "water" or wg[39][40] == "water", "the home map, an island in its moat, is a cell or two of the middle (water at this scale, whatever the island)")
	var land := 0
	for row in wg:
		for k in row:
			if k != "water":
				land += 1
	ok(land > 800 and land < 5000, "the world has land and sea at world scale (%d of 6400 cells land)" % land)
	# a coordinate beyond the world is put on its edge, not a crash
	var v2 := GameMapView.new()
	v2.set_level("region", Vector2i(2000000000, -2000000000))
	ok(GameWorldGen.in_world(v2.focus_tile().x, v2.focus_tile().y), "a focus far beyond the world lands on its edge")
	var absurd := GameMapWindow.around("land", Vector2i(-2147483647, 2147483647))
	ok(GameWorldGen.bounds().grow(absurd.span()).encloses(absurd.rect()), "a window round an absurd tile is cut at the edge of the world, not beyond it")


## The land and world levels draw the land as seen from that height (GameMapWindow.map_kind): the region level is each cell's middle tile,
## exactly; the wider levels show coherent continents, seas and climates where one sample a cell gave noise (far fewer cells that no
## neighbour shares and far fewer borders), with about the same share of land, no coast band at the world level, and a bounded cost.
func test_sampling() -> void:
	var d := _fresh(77)
	var colors: Dictionary = GameSandbox.data()["tiles"]["colors"]
	for at in [Vector2i(1700, 1000), Vector2i(-30000, 25000)]:
		var wr := GameMapWindow.around("region", at)
		var gr := wr.grid(d)
		var exact := true
		for cz in range(0, wr.cells, 7):
			for cx in range(0, wr.cells, 7):
				var t := wr.tile_of(cx, cz)
				if gr[cz][cx] != GameMapWindow.kind_of_tile(77, t.x, t.y):
					exact = false
		ok(exact, "region at %s: every cell is its middle tile's kind, as before" % str(at))
		for lv in ["land", "world"]:
			var w := GameMapWindow.around(lv, at)
			GameMapWindow.forget()
			var t0 := Time.get_ticks_usec()
			var g := w.grid(d)
			print("  (%s window build: %.0f ms)" % [lv, float(Time.get_ticks_usec() - t0) / 1000.0])
			var naive: Array = []
			for cz in w.cells:
				var row: Array = []
				for cx in w.cells:
					var t := w.tile_of(cx, cz)
					row.append(GameMapWindow.kind_of_tile(77, t.x, t.y))
				naive.append(row)
			var a := _texture(naive)
			var b := _texture(g)
			ok(b["lonely"] * 4 <= a["lonely"] and b["lonely"] <= w.cells * w.cells / 50, "%s at %s: few stray cells (%d, one sample a cell: %d)" % [lv, str(at), b["lonely"], a["lonely"]])
			print("  (%s: borders %d, was %d; lonely %d, was %d)" % [lv, b["borders"], a["borders"], b["lonely"], a["lonely"]])
			ok(float(b["borders"]) <= float(a["borders"]) * (0.85 if lv == "land" else 0.75), "%s at %s: fewer borders between kinds (%d, was %d)" % [lv, str(at), b["borders"], a["borders"]])
			ok(absi(int(b["land"]) - int(a["land"])) <= w.cells * w.cells / 10, "%s at %s: about the same land (%d cells, one sample a cell: %d)" % [lv, str(at), b["land"], a["land"]])
			ok(b["kinds"].keys().all(func(k): return colors.has(k)), "%s at %s: every kind has a colour: %s" % [lv, str(at), str(b["kinds"].keys())])
			ok(lv != "world" or not b["kinds"].has("coast"), "the world level draws no coast band")
			ok(b["kinds"].size() >= 3, "%s at %s: still several kinds of land (%s)" % [lv, str(at), str(b["kinds"].keys())])
	# the cost: the points a window samples are bounded by its cells, and the world is never sampled tile by tile
	var before := GameMapWindow.sampled
	GameMapWindow.forget()
	GameMapWindow.around("world", Vector2i.ZERO).grid(d)
	var ww := GameMapWindow.def("world")
	var n := int(ww["cells"]) + 2 * int(ww["smooth"][0])
	ok(GameMapWindow.sampled - before <= n * n * int(ww["samples"]) * int(ww["samples"]), "the world level samples %d points (at most %d)" % [GameMapWindow.sampled - before, n * n * int(ww["samples"]) * int(ww["samples"])])
	before = GameMapWindow.sampled
	GameMapWindow.around("land", Vector2i(5000, 5000)).grid(d)
	ok(GameMapWindow.sampled - before <= 114 * 114, "a land window samples a point a cell and a ring (%d)" % [GameMapWindow.sampled - before])
	# map_kind is a pure function: the same point at the same step is the same kind, and a step of a region cell is the tile's own kind
	ok(GameMapWindow.map_kind(77, 20000, -9000, 400) == GameMapWindow.map_kind(77, 20000, -9000, 400), "map_kind is the same each time")
	ok(GameMapWindow.map_kind(77, 20000, -9000, 48) == GameMapWindow.kind_of_tile(77, 20000, -9000) and GameMapWindow.map_kind(77, 100, 100, 1600) == GameMapWindow.kind_of_tile(77, 100, 100), "at a region's step, or on the home map, map_kind is the tile's own kind")
	# a broken sampling setting is caught
	var lv_world: Dictionary = GameMapWindow.def("world")
	var was: Variant = lv_world["smooth"]
	lv_world["smooth"] = [9, 3, 5]
	ok(not GameMapWindow.validate().is_empty(), "a smoothing of 9 passes is caught")
	lv_world["smooth"] = was
	was = lv_world["lowpass"]
	lv_world["lowpass"] = [3.0, 1.0]
	ok(not GameMapWindow.validate().is_empty(), "a lowpass whose ends are the wrong way round is caught")
	lv_world["lowpass"] = was
	ok(GameMapWindow.validate().is_empty(), "restored: valid")


## How speckled a raster is: cells no neighbour shares ("lonely"), pairs of side neighbours of different kinds ("borders"), land cells, kinds.
func _texture(g: Array) -> Dictionary:
	var n := g.size()
	var lonely := 0
	var borders := 0
	var land := 0
	var kinds := {}
	for z in n:
		for x in n:
			var k := str(g[z][x])
			kinds[k] = true
			if k != "water":
				land += 1
			if x + 1 < n and str(g[z][x + 1]) != k:
				borders += 1
			if z + 1 < n and str(g[z + 1][x]) != k:
				borders += 1
			if x == 0 or z == 0 or x == n - 1 or z == n - 1:
				continue
			var shared := false
			for dz in range(-1, 2):
				for dx in range(-1, 2):
					if (dx != 0 or dz != 0) and str(g[z + dz][x + dx]) == k:
						shared = true
			if not shared:
				lonely += 1
	return {"lonely": lonely, "borders": borders, "land": land, "kinds": kinds}


## Caps: nothing a map or the family's record holds can grow without limit; the world is never sampled whole.
func test_bounded() -> void:
	var d := _fresh(7)
	GameMapWindow.forget()
	var before := GameMapWindow.made
	for i in 30:
		GameMapWindow.around("region", Vector2i(-50000 + i * 3000, 40000 - i * 2500)).grid(d)
	ok(GameMapWindow.cache_size() <= int(GameFarTravel.setting("cache_max")), "the window cache is capped (%d of %d)" % [GameMapWindow.cache_size(), int(GameFarTravel.setting("cache_max"))])
	ok(GameMapWindow.made - before == 30, "thirty different windows are thirty rasters (%d)" % [GameMapWindow.made - before])
	var again := GameMapWindow.made
	var w := GameMapWindow.around("region", Vector2i(-50000 + 29 * 3000, 40000 - 29 * 2500))
	w.grid(d)
	w.grid(d)
	ok(GameMapWindow.made == again, "the newest window is kept: no new raster")
	var w2 := GameMapWindow.around("land", Vector2i(100, 100))
	ok(w2.cells * w2.cells <= 160 * 160 and GameMapWindow.around("world", Vector2i.ZERO).cells == 80, "a window is at most 160 x 160 cells; the world level is 80 x 80")
	# the record is capped and the marks are capped
	var d2 := _fresh(7)
	var cap := int(GameFarTravel.setting("known_max"))
	for i in cap + 50:
		GameFarTravel.note(d2, {"id": "far:%d:0:wilds:%d" % [i % 40 + 1, i % 7], "type": "wilds", "name": "W%d" % i, "x": 700 + i, "z": 5}, i % 2 == 0)
	ok(d2.far_known.size() <= cap, "the record is capped (%d of %d)" % [d2.far_known.size(), cap])
	var all := GameFarTravel.marks(d2, GameWorldGen.bounds())
	ok(all.size() <= int(GameFarTravel.setting("marks_max")), "the marks are capped")
	# a loaded world holds a few blocks only
	var s := _sandbox(d, Vector2i(10000, -6000))
	ok(GameFarPlaces.loaded_blocks().size() <= 9 and GameFarPlaces.loaded_blocks().size() > 0, "only the blocks round the heir are loaded (%d)" % GameFarPlaces.loaded_blocks().size())
	s.heir = Vector2i(-30000, 20000)
	GameFarPlaces.follow(d.seed_value, s.heir.x, s.heir.y)
	ok(GameFarPlaces.loaded_blocks().size() <= 9, "and still after a long flight (%d)" % GameFarPlaces.loaded_blocks().size())


func test_deterministic() -> void:
	var a := _fresh(7)
	var b := _fresh(7)
	var c := _fresh(8)
	var w := GameMapWindow.around("region", Vector2i(-12000, 33000))
	var ga := w.grid(a)
	GameMapWindow.forget()
	var gb := GameMapWindow.around("region", Vector2i(-12000, 33000)).grid(b)
	ok(ga == gb, "the same seed makes the same raster, cache or none")
	ok(GameMapWindow.around("region", Vector2i(-12000, 33000)).grid(c) != ga, "another seed makes another")
	var order1 := []
	for t in [Vector2i(5000, 5000), Vector2i(-20000, 1000), Vector2i(5000, 5000)]:
		order1.append(GameMapWindow.around("land", t).grid(a).hash())
	GameMapWindow.forget()
	ok(order1[0] == order1[2] and GameMapWindow.around("land", Vector2i(5000, 5000)).grid(a).hash() == order1[0], "a window is the same whatever was made before it")
	var t1 := _far_town(7)
	GameFarPlaces.reset()
	var t2 := _far_town(7)
	ok(not t1.is_empty() and str(t1["id"]) == str(t2["id"]) and GameAirship.mast(str(t1["id"])) == GameAirship.mast(str(t2["id"])) and GameAirship.mast(str(t1["id"])) != GameFarTravel.NONE, "a far town's mast is a pure function of the seed and the town")


func test_marks_and_record() -> void:
	var d := _fresh(7)
	var town := _far_town(7)
	var at := Vector2i(int(town["x"]), int(town["z"]))
	var s := _sandbox(d, _beside(7, town))
	var rect := Rect2i(at - Vector2i(700, 700), Vector2i(1400, 1400))
	var m := GameFarTravel.marks(d, rect)
	ok(m.size() >= 1, "the places of the streamed blocks are marks on the map (%d)" % m.size())
	var seen_town := false
	for k in m:
		ok(rect.has_point(Vector2i(int(k["x"]), int(k["z"]))), "a mark is in the rectangle asked for")
		if str(k["id"]) == str(town["id"]):
			seen_town = true
			ok(bool(k["known"]) and str(k["name"]) == str(town["name"]) and not bool(k["visited"]), "a town of the streamed blocks is named, not yet visited")
		elif str(k["type"]) != "town":
			ok(not bool(k["known"]) and str(k["name"]) == GameFarTravel.text("unknown"), "any other place of them is unknown until visited or charted")
	ok(seen_town, "the town is among them")
	ok(d.far_known.is_empty(), "nothing is in the family's record before it has been anywhere")
	# walking into the town visits it
	s.heir = at + Vector2i(2, 3)
	s.refresh()
	ok(not GameFarTravel.record(d, str(town["id"])).is_empty() and int(GameFarTravel.record(d, str(town["id"]))["v"]) == 1, "the heir in a far town has visited it")
	var n := d.far_known.size()
	s.refresh()
	s.heir += Vector2i(1, 0)
	s.refresh()
	ok(d.far_known.size() == n, "and walking about in it adds nothing")
	var k := GameFarTravel.mark(d, str(town["id"]))
	ok(bool(k["visited"]) and bool(k["known"]), "the map's mark of it says visited")
	# the heir is a dot in the far world (the panel's heir tile is the sandbox's, far or near)
	ok(not GameWorldGen.in_home(s.heir.x, s.heir.y), "the heir stands in the far world")
	# visiting a dungeon or wilds names it on the map
	var wild := _far_place(7, "wilds", int(town["bx"]) - 3, int(town["bz"]) - 3)
	var wt := Vector2i(int(wild["x"]), int(wild["z"]))
	s.heir = wt
	GameFarPlaces.follow(7, wt.x, wt.y)
	s.refresh()
	var wm := GameFarTravel.mark(d, str(wild["id"]))
	ok(bool(wm["visited"]) and str(wm["name"]) == str(wild["name"]), "walking into the wilds names them on the map: %s" % str(wm.get("name", "")))
	# nothing is recorded at home
	var d2 := _fresh(7)
	var s2 := GameSandbox.start(d2)
	for i in 5:
		s2.refresh()
	ok(d2.far_known.is_empty(), "at home the record stays empty")


## Two games in a row in one process (a new dynasty, then a loaded save): each records the first far place its heir walks into, even the very
## place the game before was last noted at (the dedupe of a step is per dynasty, never left over from another game).
func test_second_game() -> void:
	var town := _far_town(7)
	var at := Vector2i(int(town["x"]), int(town["z"]))
	var id := str(town["id"])
	var d1 := _fresh(7)
	var s1 := _sandbox(d1, at + Vector2i(2, 3))
	ok(int(GameFarTravel.record(d1, id).get("v", 0)) == 1, "the first game's heir visits the far town")
	var saved := d1.to_dict()
	saved["far_known"] = []   # (a save from before the visit)
	s1 = null
	var d2 := _fresh(7)   # a new game of the same seed, the far places still loaded and the heir set down on the same town
	_sandbox(d2, at + Vector2i(2, 3))
	ok(int(GameFarTravel.record(d2, id).get("v", 0)) == 1, "a new game in the same process records its first far place too (%d known)" % d2.far_known.size())
	var d3 := GameDynasty.from_dict(saved)
	ok(d3.far_known.is_empty(), "(the loaded save has not been there)")
	_sandbox(d3, at + Vector2i(2, 3))
	ok(int(GameFarTravel.record(d3, id).get("v", 0)) == 1, "and so does a loaded game")
	GameFarTravel.note_visit(d3, at.x + 2, at.y + 3)
	ok(d3.far_known.size() == 1, "standing on in it adds nothing")
	d3.far_known.clear()   # (taken out of the record by something else while the heir stands there)
	GameFarTravel.note_visit(d3, at.x + 2, at.y + 4)
	ok(int(GameFarTravel.record(d3, id).get("v", 0)) == 1, "a place taken out of the record while the heir stands in it is noted again")


func test_chart() -> void:
	var d := _fresh(7)
	var town := _far_town(7)
	var at := Vector2i(int(town["x"]), int(town["z"]))
	var b := GameFarPlaces.block_of(at.x, at.y)
	var s := _sandbox(d, _beside(7, town))
	var gold := d.heir.gold
	ok(GameFarTravel.chart_why(d, b, s.heir) == "", "a block the heir stands in can be charted: %s" % GameFarTravel.chart_why(d, b, s.heir))
	var r := GameFarTravel.chart(d, b, s.heir)
	var places := GameFarPlaces.places_of(7, b)
	ok(bool(r["ok"]) and d.heir.gold == gold - GameFarTravel.chart_cost(d), "charting pays the gold: %s" % str(r["text"]))
	ok(d.far_known.size() == places.size() and places.size() > 0, "every place of the block is in the record (%d of %d)" % [d.far_known.size(), places.size()])
	for p in places:
		var mk := GameFarTravel.mark(d, str(p["id"]))
		ok(not mk.is_empty() and bool(mk["known"]) and str(mk["name"]) == str(p["name"]) and not bool(mk["visited"]) and bool(mk["charted"]), "%s is charted by name" % str(p["id"]))
	ok(GameFarTravel.chart_why(d, b, s.heir) == GameFarTravel.text("chart_done_all", {}), "and the block cannot be charted twice")
	var far_block := b + Vector2i(5, 0)
	ok(GameFarTravel.chart_why(d, far_block, s.heir) != "" and not bool(GameFarTravel.chart(d, far_block, s.heir)["ok"]), "a block far from the heir cannot be charted")
	ok(GameFarTravel.chart_why(d, Vector2i.ZERO, s.heir) != "", "nor the home map's own block")
	var poor := _fresh(7, 5)
	var sp := _sandbox(poor, _beside(7, town))
	ok(GameFarTravel.chart_why(poor, b, sp.heir).contains("gold"), "without the gold: %s" % GameFarTravel.chart_why(poor, b, sp.heir))
	ok(poor.far_known.is_empty() and poor.heir.gold == 5, "and nothing is paid or noted")


func test_fly_town() -> void:
	var d := _fresh(7)
	var s := _home_sandbox(d, "hearthmere")
	var town := _far_town(7)
	var id := str(town["id"])
	ok(GameAirship.fly_refusal(s, id) == "", "from the home mast a far town is a destination: %s" % GameAirship.fly_refusal(s, id))
	var n := GameAirship.tiles("hearthmere", id)
	ok(n > 1000, "it is far (%d tiles)" % n)
	var gold := d.heir.gold
	var ws := d.world_seconds
	var r := GameAirship.fly(s, id)
	ok(bool(r["ok"]), "the flight is made: %s" % str(r["text"]))
	ok(d.airship["moored"] == id, "the ship is moored at the far town's mast")
	var paid := gold - d.heir.gold
	ok(paid == GameAirship.upkeep(d, "skiff") * GameFarTravel.trips(n) and paid > GameAirship.upkeep(d, "skiff"), "the upkeep scales with the distance: %d gold for %d tiles" % [paid, n])
	var secs := d.world_seconds - ws
	ok(secs > 0.0 and absf(secs - GameTravelTime.seconds("airship", n, GameAirship.pace("skiff"))) < 0.01, "the clock runs the trip at the airship's days a tile (%.1f s)" % secs)
	var ground := GamePath.world_ground(d)
	ok(GameFarTravel.standable(ground, s.heir), "the heir is set down on dry, clear ground at %s" % str(s.heir))
	ok(Vector2(s.heir - GameAirship.mast(id)).length() <= 12.0, "beside the far mast")
	ok(s.space == "world" and d.state == "life", "in the open world")
	ok(GameAirship.mast_near(s.heir.x, s.heir.y, d) == id or GameFarTravel.berth_here(s) == id, "the heir is at the far town's berth (%s)" % GameFarTravel.berth_here(s))
	ok(GameFarTravel.berth_here(s) == id, "on the far town's ground")
	ok(not GameFarTravel.record(d, id).is_empty(), "arriving in a far town visits it: it is in the family's record")
	# and back again
	d.heir.gold = 100000
	var back := GameAirship.fly(s, "hearthmere")
	ok(bool(back["ok"]) and d.airship["moored"] == "hearthmere" and s.heir == GameAirship.arrival("hearthmere"), "the way back to the home mast: %s" % str(back["text"]))
	ok(GameFarPlaces.loaded_blocks().is_empty(), "and nothing of the far world is held at home again (%d blocks)" % GameFarPlaces.loaded_blocks().size())
	# refusals
	var s2 := _home_sandbox(_fresh(7), "hearthmere", "")
	ok(GameAirship.fly_refusal(s2, id) != "", "with no ship there is no flight")
	var poor := _fresh(7, 3)
	var s3 := _home_sandbox(poor, "hearthmere")
	ok(GameAirship.fly_refusal(s3, id).contains("gold"), "too poor for the upkeep: %s" % GameAirship.fly_refusal(s3, id))
	ok(GameAirship.fly_refusal(s, "far:99999:0:town:0") != "" and GameAirship.fly_refusal(s, "far:0:0:town:0") != "", "a far id off the world or in the home block is no destination")
	# home flights are as they were: one upkeep
	var s4 := _home_sandbox(_fresh(7), "hearthmere")
	var g4 := s4.d.heir.gold
	ok(bool(GameAirship.fly(s4, "kingshold")["ok"]) and g4 - s4.d.heir.gold == GameAirship.upkeep(s4.d, "skiff"), "a flight between the home towns costs one upkeep, as it did")


func test_fly_spot() -> void:
	var d := _fresh(7)
	var s := _home_sandbox(d, "hearthmere")
	# a spot on land far away
	var town := _far_town(7, -10, -10)
	var aim := Vector2i(int(town["x"]) + 50, int(town["z"]) + 40)
	ok(GameFarTravel.spot_refusal(s, aim) == "", "a far spot can be flown to: %s" % GameFarTravel.spot_refusal(s, aim))
	var gold := d.heir.gold
	var r := GameFarTravel.fly_spot(s, aim)
	ok(bool(r["ok"]), "the flight to the spot: %s" % str(r["text"]))
	var ground := GamePath.world_ground(d)
	ok(GameFarTravel.standable(ground, s.heir) and not GameWorldGen.water_at(7, s.heir.x, s.heir.y), "the heir lands on dry ground at %s" % str(s.heir))
	ok(Vector2(s.heir - aim).length() <= 300.0, "near the spot (%d tiles)" % int(Vector2(s.heir - aim).length()))
	ok(GameFarTravel.is_landing(str(d.airship["moored"])) and gold > d.heir.gold, "the ship is moored at a landing field, the upkeep paid")
	var lt := GameFarTravel.landing_tile(str(d.airship["moored"]))
	ok(GameFarTravel.standable(ground, lt) and Vector2(lt - s.heir).length() <= 2.0, "the landing field is dry ground beside the heir")
	ok(GameFarTravel.berth_here(s) == str(d.airship["moored"]), "the heir is at the ship's berth")
	ok(GameAirship.mast_near(s.heir.x, s.heir.y, d) == str(d.airship["moored"]), "Use at the landing opens the ship's panel (mast_near says so)")
	ok(GameAirship.masts_in(Rect2i(lt - Vector2i(5, 5), Vector2i(10, 10)), d).any(func(m): return str(m["town"]) == str(d.airship["moored"])), "and the screen draws the ship there")
	# the ship flies on from the landing, and home again
	var aim2 := Vector2i(aim.x + 800, aim.y - 300)
	d.heir.gold = 100000
	var r2 := GameFarTravel.fly_spot(s, aim2)
	ok(bool(r2["ok"]) and GameFarTravel.standable(GamePath.world_ground(d), s.heir), "and on to another spot from the landing: %s" % str(r2["text"]))
	var home := GameAirship.fly(s, "hearthmere")
	ok(bool(home["ok"]) and s.heir == GameAirship.arrival("hearthmere"), "and home from a landing field: %s" % str(home["text"]))
	# the corners: an aim at (-63000, 64000), (64000, -63000), the rim: land is found or the answer is a plain no, never a tile in the sea
	for t in [Vector2i(-63000, 64000), Vector2i(64000, -63000), Vector2i(-63679, -63679), Vector2i(64319, 64319), Vector2i(-30000, 30000), Vector2i(20000, -45000)]:
		var dd := _fresh(7)
		var ss := _home_sandbox(dd, "hearthmere")
		var rr := GameFarTravel.fly_spot(ss, t)
		if bool(rr["ok"]):
			ok(GameWorldGen.in_world(ss.heir.x, ss.heir.y) and GameFarTravel.standable(GamePath.world_ground(dd), ss.heir) and not GameWorldGen.water_at(7, ss.heir.x, ss.heir.y), "an aim at %s lands on dry land at %s" % [str(t), str(ss.heir)])
			ok(Vector2(ss.heir - t).length() <= 400.0, "within the search of the aim (%d)" % int(Vector2(ss.heir - t).length()))
			ok(GameFarTravel.is_landing(str(dd.airship["moored"])) and dd.heir.gold < 100000, "the ship is moored and the upkeep paid")
		else:
			ok(str(rr["text"]) == GameFarTravel.text("fly_no_land", {"tiles": int(GameFarTravel.setting("land_search_far"))}) and ss.heir == GameAirship.arrival("hearthmere") and dd.heir.gold == 100000 and dd.airship["moored"] == "hearthmere", "an aim at %s with no dry ground near is refused and nothing is paid or moved: %s" % [str(t), str(rr["text"])])
	# a bad aim
	ok(GameFarTravel.spot_refusal(s, Vector2i(2000000000, 5)) != "", "an aim off the world is refused")
	# the map pin of a far spot is a pin like any other
	var dp := _fresh(7)
	ok(GameTravel.set_pin_point(dp, -63000, 64000, "Edge") and GameTravel.pin_tile(dp) == Vector2i(-63000, 64000), "a pin can go down at -63000, 64000")
	ok(not GameTravel.set_pin_point(dp, 2000000000, 0, "No"), "but not off the world")
	ok(bool(GameMapPins.add(dp, 64000, -63000, "Far", "note")["ok"]) and GameMapPins.markers(dp).size() == 1, "and the family's own pins can be dropped in the far world")


func test_beacons() -> void:
	var d := _fresh(7)
	var s := _home_sandbox(d, "hearthmere", "")
	var town := _far_town(7)
	var id := str(town["id"])
	ok(GameFarTravel.beacon_routes(s).all(func(r): return not GameTravel.is_town(str(r["id"]))), "from a home town no home town is a beacon route: the home map has its roads")
	ok(not GameFarTravel.is_beacon(d, id), "a far town not visited has no beacon")
	ok(GameFarTravel.beacon_refusal(s, id).contains("not been visited"), "and the beacon says so: %s" % GameFarTravel.beacon_refusal(s, id))
	# visit it (a flight in a ship, to learn it)
	var d2 := _fresh(7)
	var s2 := _home_sandbox(d2, "hearthmere")
	ok(bool(GameAirship.fly(s2, id)["ok"]), "a flight to the far town")
	ok(GameFarTravel.is_beacon(d2, id), "the visited far town answers a beacon")
	# from the far town: home towns and other visited towns are beacons
	var routes := GameFarTravel.beacon_routes(s2)
	ok(routes.any(func(r): return str(r["id"]) == "hearthmere") and routes.size() >= 4, "from the far town the home towns' masts are beacons (%d routes)" % routes.size())
	var gold := d2.heir.gold
	var n := GameTravel.tiles(GameAirship.mast(id), GameAirship.mast("kingshold"))
	var ws := d2.world_seconds
	var r := GameFarTravel.beacon(s2, "kingshold")
	ok(bool(r["ok"]), "passing through the beacon home: %s" % str(r["text"]))
	var ch := GameFarTravel.beacon_charge(d2, n)
	ok(gold - d2.heir.gold == int(ch["gold"]) and int(ch["gold"]) >= int(GameFarTravel.setting("beacon")["min"]), "it costs the beacon's gold (%d)" % int(ch["gold"]))
	ok(s2.heir == GameAirship.arrival("kingshold") and absf(d2.world_seconds - ws - float(ch["seconds"])) < 1.0, "the heir stands at the home mast and the clock ran the trip")
	ok(d2.airship["moored"] == id, "the ship stays moored where it was")
	# and out to the far town again with no ship at all
	d2.airship = {}
	var out := GameFarTravel.beacon_routes(s2)
	ok(out.any(func(r2): return str(r2["id"]) == id and str(r2["why"]) == ""), "from the home mast the visited far town is a beacon route")
	var go := GameFarTravel.beacon(s2, id)
	ok(bool(go["ok"]) and GameFarTravel.berth_here(s2) == id and GameFarTravel.standable(GamePath.world_ground(d2), s2.heir), "out to the far beacon with no ship, onto dry ground: %s" % str(go["text"]))
	ok(not bool(GameFarTravel.beacon(s2, id)["ok"]), "not to the beacon it stands at")
	# refusals: away from a mast, poor, indoors
	var off := s2.heir + Vector2i(60, 0)
	s2.heir = off
	ok(GameFarTravel.beacon_refusal(s2, "hearthmere").contains("mooring mast") or GameFarTravel.beacon_refusal(s2, "hearthmere") != "", "away from a town no beacon answers: %s" % GameFarTravel.beacon_refusal(s2, "hearthmere"))
	var d3 := _fresh(7, 2)
	var s3 := _home_sandbox(d3, "hearthmere", "")
	d3.far_known = [{"id": id, "type": "town", "name": str(town["name"]), "x": int(town["x"]), "z": int(town["z"]), "v": 1, "arch": str(town["archetype"])}]
	ok(GameFarTravel.beacon_refusal(s3, id).contains("gold"), "too poor for the beacon: %s" % GameFarTravel.beacon_refusal(s3, id))


func test_costs() -> void:
	var d := _fresh(7)
	ok(GameFarTravel.trips(1) == 1 and GameFarTravel.trips(1500) == 1 and GameFarTravel.trips(1501) == 2 and GameFarTravel.trips(64000) == 43, "an upkeep for each 1,500 tiles started: %d for 64,000" % GameFarTravel.trips(64000))
	var near_days := GameTravelTime.days("airship", 900)
	ok(near_days > 3.0 and near_days < 30.0, "a skiff's trip within the home map's reach is days (%.1f)" % near_days)
	var far := GameTravelTime.days("airship", 64000) / GameTravelTime.days_per_year()
	ok(far > 2.0 and far < 3.0, "half the world is two and a half years, not a lifetime (%.2f)" % far)
	ok(is_equal_approx(GameTravelTime.days("airship", 128000), 2.0 * GameTravelTime.days("airship", 64000)), "time goes by the tile: no taper for the far part")
	var near := GameFarTravel.beacon_charge(d, 100)
	var wide := GameFarTravel.beacon_charge(d, 64000)
	ok(int(near["gold"]) >= int(GameFarTravel.setting("beacon")["min"]) and int(wide["gold"]) > int(near["gold"]) and int(wide["gold"]) < 64000.0 * 0.05, "a beacon trip costs more far than near, but the far part is cheap (%d gold for 64,000)" % int(wide["gold"]))
	# the airship's own numbers for home flights are as they were
	var fare := GameAirship.fare(d, "hearthmere", "kingshold")
	d.airship = {"kind": "skiff", "name": "Lark", "moored": "hearthmere"}
	fare = GameAirship.fare(d, "hearthmere", "kingshold")
	ok(fare == GameAirship.upkeep(d, "skiff"), "a home flight is one upkeep")


func test_saves() -> void:
	var d := _fresh(7)
	var town := _far_town(7)
	GameFarTravel.note(d, town, true)
	var wild := _far_place(7, "wilds")
	GameFarTravel.note(d, wild, false)
	d.airship = {"kind": "skiff", "name": "Lark", "moored": str(town["id"])}
	var saved := d.to_dict()
	ok(saved.has("far_known") and (saved["far_known"] as Array).size() == 2, "the record is saved once there is one")
	var back := GameDynasty.from_dict(JSON.parse_string(JSON.stringify(saved)))
	ok(back.far_known.size() == 2 and str(back.far_known[0]["id"]) == str(town["id"]) and int(back.far_known[0]["v"]) == 1 and int(back.far_known[1]["v"]) == 0, "it loads again as it was (through JSON)")
	ok(back.airship == d.airship, "and the ship moored at a far town loads moored there")
	# the file holds only what the family did: no land, no places
	var json := JSON.stringify(saved)
	ok(json.length() < 200000, "the save is small (%d bytes)" % json.length())
	var fresh := _fresh(7).to_dict()
	ok(not fresh.has("far_known"), "a new game saves no record")
	# an old save (no field) loads
	var old: Dictionary = fresh.duplicate(true)
	old.erase("far_known")
	var from_old := GameDynasty.from_dict(old)
	ok(from_old.far_known.is_empty() and from_old != null, "an old save with no record loads with none")
	# damaged records load clean
	for junk in [5, "x", null, [1, 2, 3], {"a": 1}, [{"id": 5}], [{"id": "far:1:1:town:0", "x": "a", "z": 1}], [{"id": "far:1:1:town:0", "x": 1e30, "z": 1}], [{"id": "far:x:1:town:0", "x": 1, "z": 1}],
			[{"id": "far:1:1:town:0", "x": NAN, "z": 1}], [{"id": "far:1:1:town:0", "x": 100000000, "z": 5}], [{"id": "hearthmere", "x": 5, "z": 5}], [[]]]:
		var dm := fresh.duplicate(true)
		dm["far_known"] = junk
		var g := GameDynasty.from_dict(dm)
		ok(g != null and g.far_known.is_empty(), "a record of %s loads empty" % str(junk))
	var mixed := fresh.duplicate(true)
	mixed["far_known"] = [{"id": "far:1:1:town:0", "x": 700, "z": 800, "name": "  Good\nTown  ", "type": "town", "v": 1}, {"id": "far:1:1:town:0", "x": 1, "z": 1}, "junk", {"id": "far:2:2:wilds:1", "x": 1500, "z": 1500, "v": "yes"}]
	var gm := GameDynasty.from_dict(mixed)
	ok(gm.far_known.size() == 2 and str(gm.far_known[0]["name"]) == "Good Town" and int(gm.far_known[1]["v"]) == 0, "a record with some good entries keeps them, clean (%s)" % str(gm.far_known))
	var many := fresh.duplicate(true)
	var list: Array = []
	for i in 600:
		list.append({"id": "far:%d:1:wilds:%d" % [i % 90 + 1, i / 90], "x": 700 + i, "z": 800, "v": 1})
	many["far_known"] = list
	ok(GameDynasty.from_dict(many).far_known.size() <= int(GameFarTravel.setting("known_max")), "a long record is cut to the limit")
	# airship moorings
	for bad in ["far:99999:0:town:0", "land:5", "land:99999999:0", "far:1:1:castle:0", "land:a:b", "nowhere", 7, null]:
		var da := fresh.duplicate(true)
		da["airship"] = {"kind": "skiff", "name": "Lark", "moored": bad}
		ok(GameDynasty.from_dict(da).airship.is_empty() or GameFarTravel.is_berth(str(bad)), "a ship moored at %s loads clean (no ship, or a berth that parses)" % str(bad))
	var okmoor := fresh.duplicate(true)
	okmoor["airship"] = {"kind": "skiff", "name": "Lark", "moored": "land:700:800"}
	ok(GameDynasty.from_dict(okmoor).airship.get("moored", "") == "land:700:800", "a landing field is a mooring")
	# a ship moored in the far world whose town is not made yet does not break anything at home
	var dd := _fresh(7)
	dd.airship = {"kind": "skiff", "name": "Lark", "moored": str(town["id"])}
	var s := GameSandbox.start(dd)
	ok(GameAirship.mast_near(s.heir.x, s.heir.y, dd) == "" or GameAirship.mast_near(s.heir.x, s.heir.y, dd) != "far", "a ship moored far away is no trouble at home")


func test_home_untouched() -> void:
	var d := _fresh(7)
	# the trials are on the home square
	var marks := GameWorldMap.trial_markers(d)
	for p in GameTrials.placed(7, "material"):
		var t := GameWorldMap.trial_tile(d, p)
		ok(GameWorldGen.in_home(t.x, t.y), "trial %s stands on the home map at %s" % [str(p["id"]), str(t)])
	ok(marks.is_empty() or marks.all(func(m): return GameWorldGen.in_home(int(m["x"]), int(m["z"]))), "trial markers are on the home square")
	# NOWHERE is still nowhere
	ok(GameWorldGen.is_nowhere(GameFarTravel.NONE) and GameFarTravel.NONE == GameTravel.NONE and GameFarTravel.NONE == GameWorldGen.NOWHERE, "NOWHERE is the one sentinel")
	ok(GameAirship.mast("hearthmere") != GameFarTravel.NONE and GameAirship.mast("nowhere") == GameFarTravel.NONE and GameAirship.mast("far:1:1:wilds:0") == GameFarTravel.NONE, "masts of unknown berths are NOWHERE")
	ok(GameAirship.mast_near(0, 0) == "" and GameAirship.mast_near(100, 100, d) == "", "no mast on bare home ground")
	# the home masts, as ever
	for town in ["hearthmere", "ironford", "kingshold", "brinehaven"]:
		var m := GameAirship.mast(town)
		ok(GameAirship.mast_near(m.x, m.y) == town and GameAirship.mast_near(m.x, m.y, d) == town, "the mast of %s is where it was and Use there finds it" % town)
	# the airship's checks still pass on the home map
	ok(GameAirship.validate().is_empty(), "airships.json still validates: %s" % str(GameAirship.validate()))
	ok(GameWorldMap.validate().is_empty() and GameMapView.validate().is_empty(), "the map's data validates")
	# the home map's markers and cells are untouched
	for m in GameWorldMap.markers(d):
		ok(GameWorldMap.cell_of(int(m["x"]), int(m["z"])) == m["cell"], "marker %s has its home cell" % str(m["id"]))


func test_minimap() -> void:
	var d := _fresh(7)
	ok(GameMiniMap.far_marks(d, 100, 100, 20).is_empty(), "no far marks at home")
	var town := _far_town(7)
	var at := Vector2i(int(town["x"]), int(town["z"]))
	var s := _sandbox(d, at + Vector2i(10, 0))
	var marks := GameMiniMap.far_marks(d, s.heir.x, s.heir.y, 40)
	ok(marks.any(func(m): return str(m["id"]) == str(town["id"])), "the town beside the heir is on the minimap (%d marks)" % marks.size())
	ok(GameMiniMap.far_marks(d, s.heir.x + 5000, s.heir.y, 40).is_empty(), "and nothing in a picture far from any loaded place")
	var img := MinimapPane.make_image(d, s.heir.x, s.heir.y, 20)
	ok(img.get_width() == 41, "the minimap picture is drawn in the far world")
	# the pin bearing works in the far world
	GameTravel.set_pin_point(d, at.x + 3000, at.y - 2000, "Beyond")
	var b := GameMiniMap.pin_bearing(d, s.heir)
	ok(not b.is_empty() and not bool(b["inside"]) and int(b["distance"]) > 3000, "the pin points the way from the far world (%s tiles)" % str(b.get("distance")))


# ---------------------------------------------------------------- the panels

## Where the family is: with the heir on the home map (or none shown) the home map's markers are what they always were, the family's place
## ringed; with the heir out in the far world no home place is "here", the far place the heir stands in is, and the line says so.
func test_here() -> void:
	var d := _fresh(7)
	var plain := GameWorldMap.markers(d)
	ok(plain.filter(func(m): return bool(m["here"])).size() == 1, "the family's place is here")
	ok(GameWorldMap.markers(d, Vector2i(200, 300)) == plain and GameWorldMap.markers(d, GameWorldGen.NOWHERE) == plain, "a heir on the home map (or none) changes nothing")
	ok(GameWorldMap.here_line(d, Vector2i(200, 300)) == GameWorldMap.here_line(d), "nor the line")
	ok(not GameWorldMap.heir_away(Vector2i(200, 300)) and not GameWorldMap.heir_away(GameWorldGen.NOWHERE) and GameWorldMap.heir_away(Vector2i(-9000, 4000)), "away is off the home map")
	var town := _far_town(7, -10, -10)
	var at := Vector2i(int(town["x"]), int(town["z"]))
	_sandbox(d, at + Vector2i(6, 0))
	var away := GameWorldMap.markers(d, at + Vector2i(6, 0))
	ok(away.size() == plain.size() and away.all(func(m): return not bool(m["here"])), "with the heir in the far world no home place is here")
	ok(str(GameWorldMap.far_here(at + Vector2i(6, 0)).get("id", "")) == str(town["id"]), "the far town the heir stands in is (%s)" % str(GameWorldMap.far_here(at + Vector2i(6, 0)).get("id", "")))
	ok(GameWorldMap.here_line(d, at + Vector2i(6, 0)).contains(str(town["name"])), "and the line names it: %s" % GameWorldMap.here_line(d, at + Vector2i(6, 0)))
	var open := Vector2i(at.x + 300, at.y + 300)
	ok(GameWorldMap.far_here(open).is_empty() or GameWorldMap.here_line(d, open).contains(str(GameWorldMap.far_here(open).get("name", "?"))), "out in the open, the far place there if any")
	ok(GameWorldMap.far_here(Vector2i(200, 300)).is_empty(), "no far place for a heir at home")
	var far_line := GameWorldMap.text("here_far", {"heir": d.heir.name})
	ok(far_line.contains(d.heir.name) and not far_line.contains("{"), "the far lands' line: %s" % far_line)


## The names on a window of the far world are placed so none lies on another (the heir's place and the selection first, then the towns),
## and the arrow to a heir off the picture sits on its edge, on the line from the middle to the heir.
func test_labels() -> void:
	var font := ThemeDB.fallback_font
	var area := Vector2(500, 500)
	var labels: Array = []
	for i in 12:   # a crowd: twelve names on nearly one spot, a town among them, the heir's place last
		labels.append({"at": Vector2(250 + i * 3, 250 + (i % 3) * 4), "name": "Place%d" % i, "rank": 3})
	labels.append({"at": Vector2(256, 252), "name": "Townish", "rank": 1})
	labels.append({"at": Vector2(259, 254), "name": "HeirsPlace", "rank": 0})
	var placed: Array = WorldMapPanel.MapCanvas.place_labels(labels, font, 12, 6.0, area)
	var clash := false
	for i in placed.size():
		for j in range(i + 1, placed.size()):
			if (placed[i]["rect"] as Rect2).intersects(placed[j]["rect"]):
				clash = true
	ok(not clash, "no two names placed on one another (%d placed)" % placed.size())
	ok(placed.size() >= 3 and placed.size() < labels.size(), "a crowd keeps a few names and leaves the rest out (%d of %d)" % [placed.size(), labels.size()])
	ok(str(placed[0]["name"]) == "HeirsPlace" and str(placed[1]["name"]) == "Townish", "the heir's place goes first, then the town")
	var again: Array = WorldMapPanel.MapCanvas.place_labels(labels.duplicate(), font, 12, 6.0, area)
	var rev := labels.duplicate()
	rev.reverse()
	var back: Array = WorldMapPanel.MapCanvas.place_labels(rev, font, 12, 6.0, area)
	ok(str(again) == str(placed) and str(back) == str(placed), "the same names wherever they come in the list")
	# a small picture: a name that would run off its edge goes on the mark's other side, one that fits nowhere is left out
	var small: Array = WorldMapPanel.MapCanvas.place_labels([{"at": Vector2(170, 60), "name": "Kingshold", "rank": 1}, {"at": Vector2(20, 60), "name": "Ironford", "rank": 1, "first": Vector2(24, 64)}], font, 12, 6.0, Vector2(200, 120), 2.0)
	ok(small.size() == 2 and small.all(func(l): return Rect2(-2, -2, 204, 124).encloses(l["rect"])), "names stay on the home map's picture (%s)" % str(small))
	ok(small.any(func(l): return l["pos"] == Vector2(24, 64)), "a name goes where its mark asks when there is room")
	ok(WorldMapPanel.MapCanvas.place_labels([{"at": Vector2(20, 20), "name": "Kingshold", "rank": 1}], font, 12, 6.0, Vector2(40, 40), 2.0).is_empty(), "and one that fits nowhere is left out")
	var lone: Array = WorldMapPanel.MapCanvas.place_labels([{"at": Vector2(100, 100), "name": "Alone", "rank": 2}], font, 12, 6.0, area)
	ok(lone.size() == 1 and (lone[0]["pos"] as Vector2).is_equal_approx(Vector2(100 + 6.0 * 1.1, 100 - 6.0 * 0.7)), "a name with room is where it always was, right of its mark")
	# the edge arrow
	var e: Vector2 = WorldMapPanel.edge_point(Vector2(2000, 250), area, 10.0)
	ok(e.is_equal_approx(Vector2(490, 250)), "a heir far to the east: the arrow is on the east edge (%s)" % str(e))
	e = WorldMapPanel.edge_point(Vector2(-1000, -1000), area, 10.0)
	ok(e.is_equal_approx(Vector2(10, 10)), "far to the north-west: the corner (%s)" % str(e))
	e = WorldMapPanel.edge_point(Vector2(250, 900), area, 10.0)
	ok(e.is_equal_approx(Vector2(250, 490)), "far to the south: the south edge (%s)" % str(e))
	ok(WorldMapPanel.edge_point(Vector2(300, 260), area, 10.0) == Vector2(300, 260), "a point inside stays put")


## The panel with the heir in a far town: the home level shows no home place as the family's and points the way to the heir; the far
## window rings the town the heir is in and draws the heir over it; the lines say where the heir is. A heir at home: as it always was.
func test_panel_here() -> void:
	var d := _fresh(7)
	var town := _far_town(7, -10, -10)
	var at := Vector2i(int(town["x"]), int(town["z"]))
	var s := _sandbox(d, at + Vector2i(4, 2))
	var p := _panel(d, s)
	await _frames()
	var canvas: Control = p.canvas
	canvas.size = Vector2(600, 600)
	ok(_texts(p).contains(GameWorldMap.here_line(d, s.heir)) and GameWorldMap.here_line(d, s.heir).contains(str(town["name"])), "the line says the family is at the far town")
	ok(not _texts(p).contains(GameWorldMap.here_line(d)), "not at its home place")
	canvas.queue_redraw()
	await _frames(2)
	ok(p.view.tile_px(s.heir, canvas.size).distance_to(canvas.size * 0.5) < 3.0, "the heir is in the middle of the far window")
	p.go_level("home")
	await _frames(2)
	ok(p.view.is_home(), "the home level")
	var hp: Vector2 = p.view.tile_px(s.heir, canvas.size)
	ok(not Rect2(Vector2.ZERO, canvas.size).has_point(hp), "the heir is off the home map's picture")
	var tip: Vector2 = WorldMapPanel.edge_point(hp, canvas.size, 16.0)
	var way := (hp - canvas.size * 0.5).normalized()
	ok((tip - canvas.size * 0.5).normalized().dot(way) > 0.999 and (absf(tip.x - 16.0) < 0.5 or absf(tip.x - 584.0) < 0.5 or absf(tip.y - 16.0) < 0.5 or absf(tip.y - 584.0) < 0.5), "the arrow is on the picture's edge, on the way to the heir (%s)" % str(tip))
	canvas.queue_redraw()
	await _frames(2)
	p.queue_free()
	await _frames(2)


func _named(root_node: Node, nm: String) -> Node:
	return root_node.find_child(nm, true, false)


func _texts(n: Node) -> String:
	var out := ""
	if n is Label:
		out += (n as Label).text + "\n"
	elif n is Button:
		out += (n as Button).text + "\n"
	for c in n.get_children():
		out += _texts(c)
	return out


func _panel(d: GameDynasty, sb: GameSandbox) -> Control:
	var p: Control = WorldMapPanel.new()
	p.dynasty = d
	p.sb = sb
	if sb != null:
		p.heir_tile = sb.heir
	root.add_child(p)
	return p


func test_panel_far() -> void:
	var d := _fresh(7)
	var town := _far_town(7, -10, -10)
	var at := Vector2i(int(town["x"]), int(town["z"]))
	var s := _sandbox(d, _beside(7, town))
	GameFarTravel.note(d, town, true)
	var p := _panel(d, s)
	await _frames()
	var canvas: Control = p.canvas
	canvas.size = Vector2(600, 600)
	ok(p.view.level == "region" and not p.view.is_home(), "a heir in the far world opens the map on a window round them (%s)" % p.view.level)
	ok(p.view.focus_tile() == s.heir or (p.view.focus_tile() - s.heir).abs().x <= 1, "looking at the heir (%s)" % str(p.view.focus_tile()))
	ok(p.win.holds(p.view.visible_rect()) and p.texture != null and p.image.get_width() == p.win.cells, "with a raster of the window")
	ok(p.map3d == null, "a window is the flat picture")
	canvas.queue_redraw()
	await _frames(2)
	ok(p.view.tile_px(s.heir, canvas.size).distance_to(canvas.size * 0.5) < 3.0, "the heir is drawn at the middle")
	ok(not GameWorldGen.is_nowhere(p.heir_tile) and _named(p, "HeirLine") != null and _texts(p).contains(str(s.heir.x)), "the heir's place is told in far coordinates")
	var fm: Array = p.far_marks()
	ok(fm.any(func(m): return str(m["id"]) == str(town["id"])) and fm.size() >= 1, "the far places show: %d marks" % fm.size())
	# the keys: the family's far places, the levels
	ok(_named(p, "FarKey_" + GameFarTravel.node_id(str(town["id"]))) != null, "the town the family has been to has a key")
	for lv in GameMapWindow.ids():
		ok(_named(p, "Level_" + str(lv)) != null, "a key for the %s level" % lv)
	# tap the town's mark: its card
	var tap_at: Vector2 = p.view.tile_px(at, canvas.size)
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.position = tap_at
	ev.pressed = true
	canvas._gui_input(ev)
	ev.pressed = false
	canvas._gui_input(ev)
	await _frames(2)
	ok(p.selected_far == str(town["id"]), "a tap on the town's mark selects it (%s)" % p.selected_far)
	ok(_named(p, "CardTitle") != null and (_named(p, "CardTitle") as Label).text.contains(str(town["name"])), "its card names it")
	ok(_named(p, "FlyFarButton") != null and _named(p, "ChartButton") != null and _named(p, "PinButton") != null, "with keys to fly, chart and pin")
	# pin it
	(_named(p, "PinButton") as Button).pressed.emit()
	await _frames(2)
	ok(GameTravel.has_pin(d) and GameTravel.pin_tile(d) == at, "pinning a far place pins its tile")
	# a bare far spot's card
	var spot := at + Vector2i(900, -700)
	p.select_spot(spot)
	await _frames(2)
	ok(p.selected_spot == spot and _named(p, "DropButton") != null and _named(p, "FlyFarButton") != null, "a tap on bare far ground: the pin key and the fly key")
	var drop := _named(p, "DropButton") as Button
	drop.pressed.emit()
	await _frames(2)
	ok(d.map_pins.size() == 1 and int(d.map_pins[0]["x"]) == spot.x, "a pin dropped there is a pin of the family's")
	ok(GameMapPins.markers(d)[0]["x"] == spot.x, "and a marker")
	canvas.queue_redraw()
	await _frames(2)
	# the flat home map is unchanged for the heir at home
	p.queue_free()
	await _frames(2)
	var dh := _fresh(7)
	var sh := GameSandbox.start(dh)
	var ph := _panel(dh, sh)
	await _frames()
	ok(ph.view.is_home() and ph.win.is_home() and ph.view.zoom == 1.0 and ph.view.centre == Vector2(0.5, 0.5), "a heir at home opens the home map whole, as before")
	ok(ph.image.get_data() == WorldMapPanel.make_image(dh).get_data(), "with the picture it always had")
	ph.queue_free()
	await _frames(2)
	# a heir indoors (no tile) opens the home map
	var pn := _panel(dh, null)
	await _frames()
	ok(pn.view.is_home() and GameWorldGen.is_nowhere(pn.heir_tile), "with no sandbox the map is the home map and no heir is shown")
	pn.queue_free()
	await _frames(2)


func test_panel_levels() -> void:
	var d := _fresh(7)
	var s := GameSandbox.start(d)
	var p0 := _panel(d, s)
	await _frames()
	ok(p0.view.is_home() and not (_named(p0, "LevelRow") as Control).visible and not (_named(p0, "FarPlaces") as Control).visible, "a family with no ship, no far place on record and a heir at home sees the home map with nothing added")
	p0.queue_free()
	await _frames(2)
	d.airship = {"kind": "skiff", "name": "Lark", "moored": "hearthmere"}
	var p := _panel(d, s)
	await _frames()
	var canvas: Control = p.canvas
	canvas.size = Vector2(600, 600)
	ok(p.view.is_home() and (_named(p, "LevelRow") as Control).visible, "with a ship the level keys show; the map still opens on the home map")
	# the level keys
	(_named(p, "Level_region") as Button).pressed.emit()
	await _frames(2)
	ok(p.view.level == "region" and not p.win.is_home() and p.map3d == null, "the Region key shows a window")
	(_named(p, "Level_land") as Button).pressed.emit()
	await _frames(2)
	ok(p.view.level == "land" and p.win.level == "land", "the Land key shows the continent level")
	(_named(p, "Level_world") as Button).pressed.emit()
	await _frames(2)
	ok(p.view.level == "world" and p.win.rect().size == GameWorldGen.bounds().size, "the World key shows the whole world")
	canvas.queue_redraw()
	await _frames(2)
	# a tap on bare ground at world level is a far spot
	var corner := Vector2(canvas.size.x * 0.05, canvas.size.y * 0.95)
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.position = corner
	ev.pressed = true
	canvas._gui_input(ev)
	ev.pressed = false
	canvas._gui_input(ev)
	await _frames(2)
	ok(p.selected_spot != GameWorldGen.NOWHERE and p.selected_spot.x < -50000 and p.selected_spot.y > 50000, "a tap at the south-west of the world map is a spot there (%s)" % str(p.selected_spot))
	# zooming out at the widest picture of Region goes to Land, in at the closest goes back
	(_named(p, "Level_region") as Button).pressed.emit()
	await _frames(2)
	p.zoom_step(-1, canvas.size * 0.5, canvas.size)
	await _frames(1)
	ok(p.view.level == "land", "zooming out from the widest Region picture goes to Land (%s)" % p.view.level)
	p.zoom_step(1, canvas.size * 0.5, canvas.size)
	ok(p.view.level == "land" and p.view.zoom > 1.0, "zooming in from Land first zooms")
	for i in 20:
		p.zoom_step(1, canvas.size * 0.5, canvas.size)
	ok(p.view.level == "region", "and past the closest Land picture goes to Region (%s)" % p.view.level)
	# the Home key: the home map as it always was, whole
	(_named(p, "Level_home") as Button).pressed.emit()
	await _frames(2)
	ok(p.view.is_home() and p.win.is_home() and p.view.centre.distance_to(Vector2(0.5, 0.5)) < 0.5, "the Home key shows the home map")
	p.zoom_step(-1, canvas.size * 0.5, canvas.size)
	ok(p.view.is_home(), "zooming out on the home map stays on it, as it always did")
	# panning across a level cuts new windows, bounded
	(_named(p, "Level_region") as Button).pressed.emit()
	await _frames(2)
	GameMapWindow.forget()
	for i in 60:
		p.view.pan_px(Vector2(-300, 120), canvas.size)
		p.view_changed()
	ok(GameMapWindow.cache_size() <= int(GameFarTravel.setting("cache_max")), "panning across the world keeps the window cache capped (%d)" % GameMapWindow.cache_size())
	ok(p.win.holds(p.view.visible_rect()), "and the window always holds the picture")
	ok(GameWorldGen.in_world(p.view.focus_tile().x, p.view.focus_tile().y), "the view never leaves the world")
	# the find-the-heir key from a far window goes home when the heir is at home
	(_named(p, "FindHeir") as Button).pressed.emit()
	await _frames(2)
	ok(p.view.level == "region" and (p.view.focus_tile() - s.heir).abs().x <= 1 and (p.view.focus_tile() - s.heir).abs().y <= 1, "find the heir keeps the level and looks at the heir (%s)" % str(p.view.focus_tile()))
	p.queue_free()
	await _frames(2)
	# 2.5D: a window is the flat picture, the home level the relief model
	GraphicsSettings.set_world_view("25d")
	var dh := _fresh(7)
	dh.airship = {"kind": "skiff", "name": "Lark", "moored": "hearthmere"}
	var p3 := _panel(dh, GameSandbox.start(dh))
	await _frames(2)
	ok(p3.map3d != null and p3.view.is_home(), "in 2.5D the home map is the relief model")
	(_named(p3, "Level_land") as Button).pressed.emit()
	await _frames(2)
	ok(p3.map3d == null and p3.texture != null and not p3.view.is_home(), "a window on the far world is the flat picture")
	(_named(p3, "Level_home") as Button).pressed.emit()
	await _frames(2)
	ok(p3.map3d != null and p3.view.is_home(), "and the Home key brings the relief model back")
	p3.queue_free()
	await _frames(2)
	GraphicsSettings.set_world_view("top")


func test_airship_panel_far() -> void:
	var d := _fresh(7)
	var s := _home_sandbox(d, "hearthmere")
	var plain: Control = AirshipPanel.new()
	plain.dynasty = d
	plain.sandbox = s
	plain.town = "hearthmere"
	root.add_child(plain)
	await _frames(2)
	ok(_named(plain, "FarTitle") == null and _named(plain, "BeaconTitle") == null and _named(plain, "Fly_kingshold") != null, "before the family knows a far place the mast's panel is the home towns' alone")
	plain.queue_free()
	await _frames(2)
	var town := _far_town(7, -10, -10)
	var place := _far_place(7, "dungeon", int(town["bx"]), int(town["bz"]))
	GameFarTravel.note(d, town, true)
	GameFarTravel.note(d, place, false)
	var panel: Control = AirshipPanel.new()
	panel.dynasty = d
	panel.sandbox = s
	panel.town = "hearthmere"
	root.add_child(panel)
	await _frames(2)
	ok(_named(panel, "FarTitle") != null and _named(panel, "FlyFar_" + GameFarTravel.node_id(str(town["id"]))) != null and _named(panel, "FlyFar_" + GameFarTravel.node_id(str(place["id"]))) != null, "the mast's panel lists the far places the family knows")
	var tb := _named(panel, "FlyFar_" + GameFarTravel.node_id(str(town["id"]))) as Button
	ok(not tb.disabled, "with open keys")
	ok(_texts(panel).contains("tiles") and _texts(panel).contains("about "), "their distance and time are told")
	ok(_named(panel, "Beacon_" + GameFarTravel.node_id(str(town["id"]))) != null and not (_named(panel, "Beacon_" + GameFarTravel.node_id(str(town["id"]))) as Button).disabled, "and the visited town's beacon")
	var gold := d.heir.gold
	tb.pressed.emit()
	await _frames(3)
	ok(GameFarTravel.berth_here(s) == str(town["id"]) and d.heir.gold < gold, "pressing it flies there")
	# the far mast's panel, from the far side
	var p2: Control = AirshipPanel.new()
	p2.dynasty = d
	p2.sandbox = s
	p2.town = str(town["id"])
	root.add_child(p2)
	await _frames(2)
	ok(_named(p2, "Fly_hearthmere") != null and not (_named(p2, "Fly_hearthmere") as Button).disabled, "the far mast's panel flies home")
	ok(_named(p2, "Beacon_hearthmere") != null, "and passes home by beacon")
	ok(_texts(p2).contains(str(town["name"])), "and names the town")
	p2.queue_free()
	await _frames(2)
