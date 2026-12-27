## The 2.5D view of the open world, batch 3 (ui/play/world3d_view.gd with world3d_art.gd, world3d_sky.gd and world3d_rooms.gd,
## data/art/world3d.json): the trees stand as pictures of their biome's look and the herbs, bones, outcrops and decoration are drawn in
## each chunk, and a gathered node is gone until it regrows; at night the glows shine (real lights only up to the preset's cap, halos
## for every one), by day none; rain and snow fall as particles only when the sky says so, none with reduced motion or a preset that
## turns them off, and fog is depth fog; the smoke pot's cloud and the camp (tent and fire) are drawn; a dug shaft is a hole; an
## interior is a room (floor, walls, the front walls cut down, its person standing in it, a click picks its cells) and leaving shows
## the open world again; the performance rows change the chunks kept, the pixel scale and the lights; nothing touches the dynasty.
## The headless renderer builds nodes and meshes, so this checks structure, not pixels (the screenshot tool's world_25d shots are
## for looking at).
## Run: godot --headless --path . -s res://tests/test_game_world3d_life.gd
extends SceneTree

const GameApp := preload("res://ui/play/game_app.gd")
const UiSettings := preload("res://ui/play/ui_settings.gd")
const GraphicsSettings := preload("res://ui/play/graphics_settings.gd")
const SandboxScreen := preload("res://ui/play/sandbox_screen.gd")
const World3DView := preload("res://ui/play/world3d_view.gd")
const Art := preload("res://ui/play/world3d_art.gd")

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
	UiSettings.path = "user://test_world3d_life.cfg"
	DirAccess.remove_absolute(UiSettings.path)
	GameDynasty.save_path = "user://test_world3d_life_save.json"
	ok(World3DView.validate().is_empty(), "the 2.5D view's data is sound: %s" % str(World3DView.validate()))
	GraphicsSettings.set_preset("high")
	test_trees()
	test_cards_apart()
	await test_nodes_and_decor()
	test_cottage()
	await test_hole()
	await test_lights()
	await test_weather()
	await test_perf()
	await test_untouched()
	await test_screen()
	UiSettings.set_access("reduced_motion", false)
	DirAccess.remove_absolute(UiSettings.path)
	DirAccess.remove_absolute(GameDynasty.save_path)
	print("2.5D life tests: %d checks, %d failures" % [checks, fails])
	quit(1 if fails > 0 else 0)


func _house(seed_value: int = 7) -> GameDynasty:
	var d := GameDynasty.new_game(seed_value, "Tess", "warrior", "faetouched", "human")
	d.pending_event = {}
	return d


func _view(d: GameDynasty, target: Vector2, look: Dictionary = {}) -> World3DView:
	var v: World3DView = World3DView.new()
	v.setup(d)
	root.add_child(v)
	v.sync(target, 16.0, Vector2(1280, 664), 0.0, look if not look.is_empty() else GameDay.look(d))
	return v


## A look of the sky: GameDay's, with the sun, the light, the rain or snow and the fog given.
func _look(d: GameDynasty, night: bool, precip := "none", fog := 0.0) -> Dictionary:
	var l := GameDay.look(d).duplicate()
	l["sun"] = -1.0 if night else 1.0
	l["light"] = 0.15 if night else 1.0
	l["night"] = night
	l["precip"] = precip
	l["weather"] = {"rain": "rain", "snow": "snow"}.get(precip, "clear")
	l["fog"] = fog
	return l


## A chunk of the forest (round a forest place's anchor) with trees in it.
func _forest_chunk(d: GameDynasty) -> Vector2i:
	for a in GameWorldGen.anchors():
		if str(a["biome"]) != "forest":
			continue
		for oz in range(-3, 4):
			for ox in range(-3, 4):
				var c := World3DView.chunk_of(int(a["x"]) + ox * 24 + 50, int(a["z"]) + oz * 24 + 50)
				var probe := World3DView.new()
				probe.setup(d)
				var m := probe.chunk_meshes(c)
				probe.free()
				if int(m["faces"]["tree"]) >= 3:
					return c
	return Vector2i(999999, 999999)


## No two trees that overlap on the screen stand in one plane, whichever chunks they are in: which is in front is then the depth's to say, never the
## order the chunks were built in (a chunk built again swapped the trees at its edge with its neighbour's, and a screenshot differed run to run).
func test_cards_apart() -> void:
	var d := _house()
	var c := _forest_chunk(d)
	var v: World3DView = World3DView.new()
	v.setup(d)
	var inv := v.view_basis.inverse()
	var toward := Vector3(v.view_basis.z.x, 0.0, v.view_basis.z.z).normalized()
	var cards: Array = []   # [its rectangle in the camera's plane, how far its plane stands toward the camera, its chunk]
	for dz in 3:
		for dx in 3:
			var m: Dictionary = v.chunk_meshes(c + Vector2i(dx - 1, dz - 1))
			if m["trees"] == null:
				continue
			var pts: PackedVector3Array = (m["trees"] as ArrayMesh).surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
			for i in range(0, pts.size(), 6):
				var a := inv * pts[i]        # (its top left, and its bottom right two corners on)
				var b := inv * pts[i + 2]
				cards.append([Rect2(minf(a.x, b.x), minf(a.y, b.y), absf(a.x - b.x), absf(a.y - b.y)), pts[i].dot(toward), Vector2i(dx, dz)])
	var pairs := 0
	var across := 0
	var least := INF
	for i in cards.size():
		for j in range(i + 1, cards.size()):
			var gap := absf(float(cards[i][1]) - float(cards[j][1]))
			if gap < 0.3 and (cards[i][0] as Rect2).intersects(cards[j][0]):   # (the same diagonal: the next is 0.7 of a tile away)
				pairs += 1
				across += 1 if cards[i][2] != cards[j][2] else 0
				least = minf(least, gap)
	ok(pairs > 0 and across > 0, "trees of one diagonal overlap in the forest (%d pairs of %d trees, %d of them across two chunks)" % [pairs, cards.size(), across])
	ok(least >= 0.001, "and none stands in another's plane (the nearest two %.5f apart)" % least)
	ok(World3DView.CARD_STEP * float(World3DView.CARD_HALF) < 0.1, "the steps stay far under the space between two diagonals")
	var at := inv * v._apart(40)
	ok(absf(at.x) < 0.00001 and absf(at.y) < 0.00001, "and move no picture on the screen")
	v.free()


func test_trees() -> void:
	var spec: Dictionary = World3DView.setting("trees")
	var atlas := Art.tree_atlas(spec)
	ok(atlas["tex"] is Texture2D, "the trees' pictures are painted into one texture")
	for look in spec["looks"]:
		ok((atlas["uv"] as Dictionary).has(look) and Art.tree_painted(look), "the tree look '%s' is painted (not blank)" % look)
		var sz: Vector2 = atlas["size"][look]
		ok(sz.y > 1.0 and sz.x > 1.0, "and stands larger than a tile (%s)" % sz)


func test_nodes_and_decor() -> void:
	var d := _house()
	var c := _forest_chunk(d)
	ok(c.x != 999999, "a forest chunk with trees")
	var v := World3DView.new()
	v.setup(d)
	root.add_child(v)
	var m := v.chunk_meshes(c)
	var faces: Dictionary = m["faces"]
	ok(int(faces["tree"]) >= 3 and m["trees"] != null, "trees stand in the chunk as pictures: %d" % int(faces["tree"]))
	ok(int(faces["decor"]) + int(faces["stand"]) + int(faces["node"]) > 0, "and the wilds' decoration, herbs and the like are drawn: %s" % str(faces))
	ok(m["ground"] != null and int(faces["top"]) == int(World3DView.setting("chunk")) * int(World3DView.setting("chunk")), "every tile has its top")
	# a gathered tree is gone until it regrows
	var n := int(World3DView.setting("chunk"))
	var gone := Vector2i(-1, -1)
	for dz in n:
		for dx in n:
			var x := c.x * n + dx
			var z := c.y * n + dz
			if gone.x < 0 and v._node_look(x, z) != "" and str(GameWorldGen.tile(d, x, z)["node"]["kind"]).ends_with("_tree"):
				gone = Vector2i(x, z)
	ok(gone.x >= 0, "a tree to gather")
	d.gathered[GameCompanions.node_key(gone.x, gone.y)] = d.world.year
	var m2 := v.chunk_meshes(c)
	ok(int(m2["faces"]["tree"]) == int(faces["tree"]) - 1, "a gathered tree is not drawn: %d -> %d" % [int(faces["tree"]), int(m2["faces"]["tree"])])
	d.gathered[GameCompanions.node_key(gone.x, gone.y)] = d.world.year - 1000
	ok(int(v.chunk_meshes(c)["faces"]["tree"]) == int(faces["tree"]), "and stands again once it has regrown")
	d.gathered.erase(GameCompanions.node_key(gone.x, gone.y))
	# the chunk built in the view has the trees' and the decoration's meshes
	v.sync(Vector2(c * n) + Vector2(n * 0.5, n * 0.5), 16.0, Vector2(1280, 664), 0.0, GameDay.look(d))
	var node: Node3D = v.chunks.get(c)
	ok(node != null and node.get_node_or_null("Trees") != null, "the built chunk has its trees, one mesh for all of them")
	v.queue_free()
	await _frames(1)


## A wilds cottage (a farm's, a hermit's) stands up on its door tile: none of its picture's glyphs lies flat on the ground.
func test_cottage() -> void:
	var d := _house()
	var a := GameWorldGen.anchor("greenvale")
	var door := Vector2i(999999, 0)
	for lm in GameWildsSites.within(d, int(a["x"]), int(a["z"]), 200.0):
		if str(lm["kind"]) in ["farm", "hermit"]:
			var t := Vector2i(int(lm["x"]), int(lm["z"]))
			if str(lm["kind"]) == "hermit":   # its middle is the hermit, two tiles east of the door
				t.x -= 2
			if GameWildsSites.glyph_at(d, t.x, t.y) == "cot_door_low":
				door = t
				break
	ok(door.x != 999999, "a cottage of the wilds near Greenvale")
	var v := World3DView.new()
	v.setup(d)
	root.add_child(v)
	var n := int(World3DView.setting("chunk"))
	var spec: Dictionary = World3DView.setting("decor")["house"]
	var names := {}
	for row in spec["rows"]:
		for g in row:
			names[str(g)] = true
	var flat := 0
	var stood := {}
	var highest := 0.0
	var houses := 0
	for off in [Vector2i(0, 0), Vector2i(-1, -3), Vector2i(1, -3), Vector2i(-1, 0), Vector2i(1, 0)]:
		var c := World3DView.chunk_of(door.x + off.x, door.y + off.y)
		if stood.has(c):
			continue
		stood[c] = true
		var m := v.chunk_meshes(c)
		houses += int(m["faces"]["house"])
		for part in ["decor", "nodes"]:
			if m[part] == null:
				continue
			var arr := (m[part] as ArrayMesh).surface_get_arrays(0)
			var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var uvs: PackedVector2Array = arr[Mesh.ARRAY_TEX_UV]
			for name in names:
				var r := World3DView._glyph_uv(name).grow(0.0001)
				for i in verts.size():
					if not r.has_point(uvs[i]):
						continue
					if part == "decor":
						flat += 1
					else:
						highest = maxf(highest, verts[i].y - v.stand_y(float(door.x) + 0.5, float(door.y) + 0.5))
	ok(flat == 0, "no part of the cottage lies flat: %d corners" % flat)
	ok(houses > 0 and highest > 2.0, "it stands on its door, %.2f tiles high" % highest)
	v.queue_free()


func test_hole() -> void:
	var d := _house()
	var a: Dictionary = GameWorldGen.anchors()[0]
	var x := int(a["x"]) + 40
	var z := int(a["z"]) + 40
	while GameWorldGen.water_at(d.seed_value, x, z) or not GameTown.at(x, z).is_empty():
		x += 3
	var v := World3DView.new()
	v.setup(d)
	root.add_child(v)
	var c := World3DView.chunk_of(x, z)
	var before := v.chunk_meshes(c)
	ok(int(before["faces"]["hole"]) == 0 and before["holes"] == null, "no hole before the shaft is dug")
	d.mine = {GameWorldGen.MINE_SITE: {"dug": {"%d,%d" % [x, z]: [[0, 0]]}}}
	ok(GameMine.is_dug(d, GameWorldGen.MINE_SITE, x, 0, z), "(the shaft is dug)")
	var after := v.chunk_meshes(c)
	ok(int(after["faces"]["hole"]) == 4 and after["holes"] != null, "a dug shaft is a pit with four sides: %d" % int(after["faces"]["hole"]))
	ok(int(after["faces"]["top"]) == int(before["faces"]["top"]), "(and its tile is still counted)")
	v.queue_free()
	await _frames(1)


## A place on open ground away from towns: a wilds anchor, offset.
func _wild_point(d: GameDynasty) -> Vector2:
	for a in GameWorldGen.anchors():
		var p := Vector2(float(a["x"]) + 45.5, float(a["z"]) + 45.5)
		if not GameWorldGen.water_at(d.seed_value, floori(p.x), floori(p.y)) and GameTown.in_rect(Rect2i(floori(p.x) - 40, floori(p.y) - 40, 80, 80)).is_empty():
			return p
	return Vector2(0.5, 0.5)


func _glows_round(p: Vector2, n: int) -> Array:
	var spec: Dictionary = GroundArt.light_data()["glow"]["glyphs"]["campfire"]
	var out: Array = []
	for i in n:
		var a := TAU * float(i) / float(n)
		out.append({"pos": p + Vector2(cos(a), sin(a)) * 4.0, "spec": spec})
	return out


func test_lights() -> void:
	var d := _house()
	var p := _wild_point(d)
	GraphicsSettings.set_preset("high")
	var v := _view(d, p, _look(d, false))
	v.sky.extra_glows = _glows_round(p, 12)
	v.sync(p, 16.0, v.area, 0.016, _look(d, false))
	ok(v.sky.lights_on() == 0 and v.sky.halos() == 0, "by day nothing glows")
	v.sync(p, 16.0, v.area, 0.016, _look(d, true))
	var cap := int(World3DView.setting("perf")["high"]["light_cap"])
	ok(v.sky.halos() >= 12, "at night every glow has its halo: %d" % v.sky.halos())
	ok(v.sky.lights_on() == cap, "and the nearest %d have real lights: %d" % [cap, v.sky.lights_on()])
	var lit := 0
	for ch in v.sky.get_children():
		if ch is OmniLight3D and (ch as OmniLight3D).visible:
			lit += 1
	ok(lit == cap, "as OmniLight3D nodes: %d" % lit)
	GraphicsSettings.set_preset("medium")
	v.sync(p, 16.0, v.area, 0.016, _look(d, true))
	ok(v.sky.lights_on() == int(World3DView.setting("perf")["medium"]["light_cap"]), "the medium preset's cap: %d" % v.sky.lights_on())
	GraphicsSettings.set_preset("low")
	v.sync(p, 16.0, v.area, 0.016, _look(d, true))
	ok(v.sky.lights_on() == 0 and v.sky.halos() >= 12, "the low preset: no real lights, only the halos: %d" % v.sky.halos())
	GraphicsSettings.set_preset("high")
	GraphicsSettings.set_battery_saver(true)
	v.sync(p, 16.0, v.area, 0.016, _look(d, true))
	ok(v.sky.lights_on() == 0, "the battery saver turns the real lights off")
	GraphicsSettings.set_battery_saver(false)
	# the data's switch
	World3DView.data()["lights"]["enabled"] = false
	World3DView.forget_perf()
	v.sync(p, 16.0, v.area, 0.016, _look(d, true))
	ok(v.sky.lights_on() == 0, "lights.enabled false turns the real lights off")
	World3DView.data()["lights"]["enabled"] = true
	World3DView.forget_perf()
	v.sync(p, 16.0, v.area, 0.016, _look(d, true))
	ok(v.sky.lights_on() == cap, "and on again")
	ok(v.debug_line().contains("lights") and v.debug_line().contains("ms"), "the debug line names the lights and the frame time: %s" % v.debug_line())
	v.queue_free()
	await _frames(1)


func _precip_node(v: World3DView) -> Node:
	for ch in v.sky.get_children():
		if ch is CPUParticles3D and not ch.is_queued_for_deletion():
			return ch
	return null


func test_weather() -> void:
	var d := _house()
	var p := _wild_point(d)
	GraphicsSettings.set_preset("high")
	UiSettings.set_access("reduced_motion", false)
	var v := _view(d, p, _look(d, false))
	ok(_precip_node(v) == null, "a dry sky: no rain or snow")
	v.sync(p, 16.0, v.area, 0.016, _look(d, false, "rain"))
	var r := _precip_node(v)
	ok(r != null and r.name == "Rain" and v.sky.precip == "rain", "rain falls as particles round the camera")
	if r != null:
		ok(Vector2((r as Node3D).position.x, (r as Node3D).position.z).distance_to(Vector2(v.focus.x, v.focus.z)) < 0.01, "over the camera's focus")
	v.sync(p, 16.0, v.area, 0.016, _look(d, false, "snow"))
	r = _precip_node(v)
	ok(r != null and r.name == "Snow", "snow falls instead when it snows")
	v.sync(p, 16.0, v.area, 0.016, _look(d, false))
	ok(_precip_node(v) == null, "and stops when the sky clears")
	UiSettings.set_access("reduced_motion", true)
	v.sync(p, 16.0, v.area, 0.016, _look(d, false, "rain"))
	ok(_precip_node(v) == null, "no rain with reduced motion")
	UiSettings.set_access("reduced_motion", false)
	GraphicsSettings.set_preset("low")
	v.sync(p, 16.0, v.area, 0.016, _look(d, false, "rain"))
	ok(_precip_node(v) == null, "no rain with the low preset's weather off")
	GraphicsSettings.set_preset("high")
	v.sync(p, 16.0, v.area, 0.016, _look(d, false, "none", 0.5))
	ok(v.env.fog_enabled and v.env.fog_mode == Environment.FOG_MODE_DEPTH, "fog is depth fog")
	v.sync(p, 16.0, v.area, 0.016, _look(d, false))
	ok(not v.env.fog_enabled, "and none in clear weather")
	# snow's footprints
	v.sky.prints = [{"x": floori(p.x), "z": floori(p.y), "at": 10.0}, {"x": floori(p.x) + 1, "z": floori(p.y), "at": 11.0}]
	v.sky.now = 12.0
	v.sync(p, 16.0, v.area, 0.016, _look(d, false, "snow"))
	ok(int(v.sky.marks.get_meta("marks", 0)) == 4, "two footprints are four marks on the ground: %d" % int(v.sky.marks.get_meta("marks", 0)))
	v.queue_free()
	await _frames(1)


func test_perf() -> void:
	var d := _house()
	var p := _wild_point(d)
	var gd: Dictionary = GraphicsSettings.data()["presets"]
	GraphicsSettings.set_preset("low")
	var lo := World3DView.perf()
	ok(int(lo["keep"]) == 0 and not bool(lo["lights"]) and int(lo["light_cap"]) == 0 and not bool(lo["weather"]), "low: no chunks kept beyond the view, no lights, no weather")
	ok(int(lo["pixel_scale"]) == int(gd["low"]["pixel_scale"]), "and the low preset's pixel scale: %d" % int(lo["pixel_scale"]))
	var v := _view(d, p)
	var low_chunks := v.wanted().size()
	GraphicsSettings.set_preset("high")
	var hi := World3DView.perf()
	ok(int(hi["keep"]) == 1 and bool(hi["lights"]) and int(hi["light_cap"]) > 0 and float(hi["decor"]) == 1.0, "high: a chunk kept round the view, lights, all the decoration")
	ok(int(hi["pixel_scale"]) == int(gd["high"]["pixel_scale"]) and int(hi["pixel_scale"]) < int(lo["pixel_scale"]), "and a finer pixel scale")
	v.sync(p, 16.0, v.area, 0.016, GameDay.look(d))
	ok(v.wanted().size() > low_chunks, "the chunks kept follow the preset: %d -> %d" % [low_chunks, v.wanted().size()])
	# the decoration's share: the low preset draws less of it
	var c := World3DView.chunk_of(floori(p.x), floori(p.y))
	var full: Dictionary = v.chunk_meshes(c)["faces"]
	GraphicsSettings.set_preset("low")
	v.sync(p, 16.0, v.area, 0.016, GameDay.look(d))
	var thin: Dictionary = v.chunk_meshes(c)["faces"]
	ok(int(thin["decor"]) + int(thin["stand"]) <= int(full["decor"]) + int(full["stand"]), "the low preset draws no more decoration than the high one (%d <= %d)" % [int(thin["decor"]) + int(thin["stand"]), int(full["decor"]) + int(full["stand"])])
	GraphicsSettings.set_preset("high")
	v.queue_free()
	await _frames(1)


func test_untouched() -> void:
	var d := _house(11)
	var p := _wild_point(d)
	var state := d.rng.state
	var before := JSON.stringify(d.to_dict())
	var v := _view(d, p)
	v.sky.extra_glows = _glows_round(p, 6)
	v.sky.cloud = {"pos": p, "radius": 4.0, "puffs": 10, "fade": 1.0}
	for i in 12:
		v.sync(p + Vector2(i, 0), 16.0, v.area, 0.016, _look(d, i % 2 == 0, ["none", "rain", "snow"][i % 3], 0.3 * float(i % 2)))
	v.set_room("world/hearthmere/forge", GameInterior.cells("world/hearthmere/forge"))
	v.sync(Vector2(0.5, 0.5), 16.0, v.area, 0.016, GameDay.look(d))
	v.pick(Vector2(400, 300))
	v.set_room("", {})
	ok(d.rng.state == state, "batch 3's drawing draws none of the dynasty's dice")
	ok(JSON.stringify(d.to_dict()) == before, "and changes nothing that is saved")
	v.queue_free()
	await _frames(1)


func test_screen() -> void:
	GraphicsSettings.set_world_view("25d")
	GraphicsSettings.set_preset("high")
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
	var sb: GameSandbox = map.sb
	var d: GameDynasty = app.dynasty
	sb.creatures = []
	sb.companions = []
	var p := _wild_point(d)
	sb.heir = Vector2i(floori(p.x), floori(p.y))
	map._process(0.016)
	var v: World3DView = map.view3d
	ok(v != null and map.in_3d(), "2.5D is shown")
	# the camp and the smoke
	sb.camp = {"x": sb.heir.x + 2, "z": sb.heir.y + 1, "since": d.world_seconds, "rests": 0, "cooks": 0}
	GameSmoke.light(d, float(sb.heir.x) + 0.5, float(sb.heir.y) + 0.5)
	map._process(0.016)
	ok(v.sky.props_of("camp") == 2, "the camp is a tent and a fire: %d" % v.sky.props_of("camp"))
	ok(v.sky.puffs() > 0, "the smoke pot's cloud is drawn as puffs: %d" % v.sky.puffs())
	sb.camp = {}
	d.smoke = {}
	map._process(0.016)
	ok(v.sky.props_of("camp") == 0 and v.sky.puffs() == 0, "struck camp and a cloud burned out are gone")
	# a stall, a waygate and an entrance have a thickness and keep their facing as the view turns; the rest face the camera
	var tex: Texture2D = World3DView.Art.stall_texture()
	var list := [{"key": "s", "kind": "stall", "tex": tex, "x": p.x, "z": p.y, "h": 1.6, "deep": 0.7}, {"key": "f", "kind": "fire", "tex": tex, "x": p.x + 3.0, "z": p.y, "h": 1.0}]
	v.sky.set_props(list)
	var solid: Node3D = v.sky.props["s"]
	var stood := solid.basis
	ok(solid is MeshInstance3D and v.sky.props["f"] is Sprite3D and v.sky.props_of("stall") == 1, "the solid one is a mesh, the other a picture")
	var box: AABB = solid.transform * (solid as MeshInstance3D).mesh.get_aabb()
	ok(absf(box.size.z - 0.7) < 0.001 and absf(box.size.y - 1.6) < 0.001 and absf(box.end.z - solid.position.z) < 0.001, "it is as deep and as tall as asked, behind its front (%s)" % box)
	v.turn_to(1, true)
	v.sky.set_props(list)
	ok(v.sky.props["s"] == solid and solid.basis == stood, "and stands as it stood when the view has turned")
	v.turn_to(0, true)
	v.sky.set_props([])
	ok(v.sky.props.is_empty(), "both are gone when no longer listed")
	# an interior
	var forge := "world/hearthmere/forge"
	sb.heir = Vector2i(int(GameSpaces.space(forge)["door"]["x"]), int(GameSpaces.space(forge)["door"]["z"]))
	var r := sb.use()
	ok(r["ok"] and sb.space == forge, "into the forge: %s" % r["text"])
	map._process(0.016)
	ok(map.in_3d() and v.indoor == forge and v.room != null, "the interior is drawn in 2.5D as a room")
	if v.room != null:
		var f: Dictionary = v.room.get_meta("faces")
		ok(int(f["floor"]) > 4 and int(f["wall"]) > 0 and int(f["cut"]) > 0, "with its floor, its back walls and its front walls cut down: %s" % str(f))
	ok(not v.terrain.visible, "and the open world is hidden")
	var person := false
	for k in v.sprites:
		if str(k).begins_with("person_") and (v.sprites[k] as Node3D).visible:
			person = true
	ok(person, "the smith stands in it")
	ok(v.sprites.has("heir") and is_zero_approx((v.sprites["heir"] as Node3D).position.y), "the heir stands on its floor")
	var cell := Vector2i(1, 0)
	ok(sb.interior.has(GameInterior.key(cell.x, cell.y)), "(a floor cell to click)")
	ok(v.pick(v.project(float(cell.x) + 0.5, float(cell.y) + 0.5, 0.0)) == cell, "a click picks the room's cell: %s" % str(v.pick(v.project(float(cell.x) + 0.5, float(cell.y) + 0.5, 0.0))))
	sb.heir = Vector2i.ZERO
	var out := sb.use()
	ok(out["ok"] and sb.space == "world", "out again")
	map._process(0.016)
	ok(map.in_3d() and v.indoor == "" and v.room == null and v.terrain.visible, "leaving shows the open world again")
	GraphicsSettings.set_world_view("top")
	app.queue_free()
	await _frames(2)
