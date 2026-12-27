## The quarter turns of the 2.5D world view (World3DView.turn_to, WorldCamera.turn_by, SandboxScreen.turn_view): for each of the four, a
## tile drawn on the screen is the tile picked there, up on the stick is up the screen, the upright pictures face the camera and stand apart
## in depth, the walls between the camera and a room's floor are the ones cut to stubs, what hides the heir is seen through and every side of
## a building has its faces; the swing is eased (at once with reduced motion) and builds next to nothing again; the keys, the shoulders over
## the action ring and the button on a touch screen ask for them; the choice lives in settings.cfg, never in the save or the replay; the
## view from above does not turn; and the view back at the data's own yaw is the very one there always was.
## Run: godot --headless --path . -s res://tests/test_game_camera_turn.gd
extends SceneTree

const GameApp := preload("res://ui/play/game_app.gd")
const UiSettings := preload("res://ui/play/ui_settings.gd")
const GraphicsSettings := preload("res://ui/play/graphics_settings.gd")
const World3DView := preload("res://ui/play/world3d_view.gd")
const WorldCamera := preload("res://ui/play/world_camera.gd")
const WorldInput := preload("res://ui/play/world_input.gd")
const Rooms := preload("res://ui/play/world3d_rooms.gd")
const Dungeon3D := preload("res://ui/play/world3d_dungeon.gd")
const MinimapPane := preload("res://ui/play/minimap_pane.gd")
const TOWARD := [Vector2i(1, 1), Vector2i(1, -1), Vector2i(-1, -1), Vector2i(-1, 1)]   # the way to the camera over the ground, turn by turn
const AREA := Vector2(1280, 664)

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
	UiSettings.path = "user://test_camera_turn.cfg"
	DirAccess.remove_absolute(UiSettings.path)
	GameDynasty.save_path = "user://test_camera_turn_save.json"
	GraphicsSettings.set_preset("high")
	ok(World3DView.validate().is_empty(), "the view's data is sound: %s" % str(World3DView.validate()))
	test_validator()
	test_setting()
	await test_view()
	test_cards()
	test_buildings()
	test_stubs()
	await test_swing()
	await test_screen()
	await test_rooms()
	await test_ring()
	await test_touch()
	UiSettings.force_touch = -1
	UiSettings.force_mobile = -1
	GraphicsSettings.set_world_view("top")
	DirAccess.remove_absolute(UiSettings.path)
	DirAccess.remove_absolute(GameDynasty.save_path)
	print("camera turn tests: %d checks, %d failures" % [checks, fails])
	quit(1 if fails > 0 else 0)


func _house(seed_value: int = 7) -> GameDynasty:
	var d := GameDynasty.new_game(seed_value, "Tess", "warrior", "faetouched", "human")
	d.pending_event = {}
	return d


func _view(d: GameDynasty, target: Vector2) -> World3DView:
	var v: World3DView = World3DView.new()
	v.setup(d)
	root.add_child(v)
	v.sync(target, 16.0, AREA, 0.0, GameDay.look(d))
	return v


func test_validator() -> void:
	var dat := World3DView.data()
	var keep: Variant = dat["yaw"]
	dat["yaw"] = 30.0
	ok(World3DView.validate().any(func(b): return "yaw" in str(b)), "a yaw that is no diagonal is refused (a quarter would hide a wall)")
	dat["yaw"] = keep
	keep = dat["turn_seconds"]
	dat["turn_seconds"] = 9.0
	ok(World3DView.validate().any(func(b): return "turn_seconds" in str(b)), "and a swing that takes for ever")
	dat["turn_seconds"] = keep


func test_setting() -> void:
	var cam := WorldCamera.new()
	ok(WorldCamera.saved_turn() == 0, "nothing chosen: the view as it always was")
	cam.turn_by(1)
	ok(cam.turns == 1 and WorldCamera.saved_turn() == 1, "a turn to the right is kept")
	cam.turn_by(-1)
	cam.turn_by(-1)
	ok(cam.turns == -1 and WorldCamera.saved_turn() == 3, "one to the left is the fourth place")
	cam.turn_back()
	ok(cam.turns == 0 and WorldCamera.saved_turn() == 0, "and back the short way")
	cam.turns = 3
	cam.turn_back()
	ok(cam.turns == 4 and WorldCamera.saved_turn() == 0, "from the fourth place it goes on round (%d)" % cam.turns)
	for bad in ["east", 7, -1, 1.5, null, [2]]:
		UiSettings.store(WorldCamera.TURN_KEY, bad)
		ok(WorldCamera.saved_turn() == 0, "a settings file with %s for it is no turn" % str(bad))
	UiSettings.store(WorldCamera.TURN_KEY, 0)


## Screen and ground agree at each quarter, in the open.
func test_view() -> void:
	var d := _house()
	var a: Dictionary = GameWorldGen.anchors()[0]
	var f := Vector2(float(a["x"]) + 60.5, float(a["z"]) + 48.5)
	var v := _view(d, f)
	v.finish()
	var home := v.view_basis
	var home_mats: Array = []
	for c in v.chunks:
		for part in ["Nodes", "Trees"]:
			var mi: MeshInstance3D = v.chunks[c].get_node_or_null(part)
			if mi != null:
				home_mats.append([mi, mi.material_override])
	ok(not home_mats.is_empty(), "there are trees or herbs in view")
	var suns := {}
	for k in 4:
		v.turn_to(k, true)
		v.sync(f, 16.0, AREA, 0.0, GameDay.look(d))
		v.finish()
		var to: Vector2i = TOWARD[k]
		ok(v.quarter == k and v.camera_side() == to and not v.turning(), "turn %d: the camera stands %s" % [k, to])
		var back := 0
		var total := 0
		var wrong := 0
		for dz in range(-10, 11, 2):
			for dx in range(-10, 11, 2):
				var x := floori(f.x) + dx
				var z := floori(f.y) + dz
				var surf := float(World3DView.column(d.seed_value, x, z)["surface"])
				var hit := v.pick_hit(v.project(float(x) + 0.5, float(z) + 0.5, surf))
				if bool(hit["solid"]):
					continue
				total += 1
				var t: Vector2i = hit["tile"]
				if t == Vector2i(x, z):
					back += 1
				elif float(World3DView.column(d.seed_value, t.x, t.y)["surface"]) <= surf or (t.x - x) * to.x < 0 or (t.y - z) * to.y < 0:
					wrong += 1   # (only a taller tile nearer the camera may stand in front of it)
		ok(total > 80 and wrong == 0 and back >= total * 8 / 10, "turn %d: a tile on the screen is the tile picked there (%d of %d, %d wrong)" % [k, back, total, wrong])
		var up := v.screen_to_world(Vector2(0, -1))
		ok(signi(roundi(up.x * 2.0)) == -to.x and signi(roundi(up.y * 2.0)) == -to.y, "turn %d: up goes away from the camera (%s)" % [k, up])
		var mid := v.project(v.focus.x, v.focus.z, v.focus.y)
		for way in [Vector2(0, -1), Vector2(1, 0), Vector2(0, 1), Vector2(-1, 0)]:
			var g := v.screen_to_world(way) * 4.0
			var went := (v.project(v.focus.x + g.x, v.focus.z + g.y, v.focus.y) - mid).normalized()
			ok(went.dot(way) > 0.999, "turn %d: %s on the stick goes %s on the screen" % [k, way, went])
			ok(v.goes_left(g) == (way.x < 0.0) or absf(way.x) < 0.5, "turn %d: and who goes there faces that way" % k)
			ok(v.as_turned(v.unturned(g)).is_equal_approx(g), "turn %d: the two frames undo each other" % k)
		ok(v.looking().dot(up) > 0.999, "turn %d: the minimap's fan opens up the screen" % k)
		var in_front := v.as_turned(Vector2(0.4, 0.4))
		ok((v.view_basis.inverse() * Vector3(in_front.x, 0, in_front.y)).z > 0.3, "turn %d: in front is toward the camera" % k)
		suns[k] = v.view_basis.inverse() * v.sun.basis.z
		ok((suns[k] as Vector3).is_equal_approx(suns[0]), "turn %d: the sun keeps its place beside the camera, so no side is dark" % k)
	v.turn_to(4, true)
	ok(v.view_basis == home and v.quarter == 0, "once round is the very same view")
	ok(home_mats.all(func(m): return not is_instance_valid(m[0]) or (m[0] as MeshInstance3D).material_override == m[1]), "its pictures with their own materials")
	v.queue_free()
	await _frames(1)


## The upright pictures: the corners TURN_SHADER makes are those of a picture facing the camera, moved along the line of sight only.
func test_cards() -> void:
	var d := _house()
	var v: World3DView = World3DView.new()
	v.setup(d)
	var a: Dictionary = GameWorldGen.anchors()[0]
	var arrays: Array = []
	for oz in 5:
		for ox in 5:
			var m := v.chunk_meshes(World3DView.chunk_of(int(a["x"]) + 40 + ox * 16, int(a["z"]) + 40 + oz * 16))
			if m["trees"] != null:
				arrays.append((m["trees"] as ArrayMesh).surface_get_arrays(0))
	ok(not arrays.is_empty(), "there are trees")
	for k in 4:
		v.turn_to(k, true)
		var side: Vector3 = v._mat_trees_turned.get_shader_parameter("side")
		var away: Vector3 = v._mat_trees_turned.get_shader_parameter("away")
		var inv := v.view_basis.inverse()
		var bad := 0
		var n := 0
		var cards: Array = []
		for arr in arrays:
			var pts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var by: PackedVector2Array = arr[Mesh.ARRAY_TEX_UV2]
			for i in range(0, pts.size(), 6):
				var tl := inv * (pts[i] + side * by[i].x + away * by[i].y)
				var br := inv * (pts[i + 2] + side * by[i + 2].x + away * by[i + 2].y)
				var bl := inv * (pts[i + 5] + side * by[i + 5].x + away * by[i + 5].y)
				var wide := (pts[i + 2] - pts[i + 5]).length()
				n += 1
				if absf(br.x - bl.x - wide) > 0.001 or absf(br.y - bl.y) > 0.001 or absf(tl.x - bl.x) > 0.001:
					bad += 1
				cards.append([Rect2(tl.x, minf(tl.y, br.y), wide, absf(tl.y - br.y)), bl.z])
		ok(n > 5 and bad == 0, "turn %d: every tree faces the camera full width, upright (%d of %d do not)" % [k, bad, n])
		var least := INF
		for i in cards.size():
			for j in range(i + 1, cards.size()):
				if (cards[i][0] as Rect2).intersects(cards[j][0]):
					least = minf(least, absf(float(cards[i][1]) - float(cards[j][1])))
		ok(least > 0.0005, "turn %d: no two that overlap stand in one plane (the nearest %.5f apart)" % [k, least])
	v.free()


## Every town building has a face to each side and above, and windows on the sides the data's camera never saw.
func test_buildings() -> void:
	var d := _house()
	var seen := 0
	var bare: Array = []
	var no_window: Array = []
	var odd: Array = []   # windows in the one side wall and not in the other
	var sided := 0
	var v: World3DView = World3DView.new()
	v.setup(d)
	for b in GameTown.all():
		if "/board" in str(b["id"]):
			continue   # (a notice board: two posts and a plank, no house)
		seen += 1
		if seen > 40:
			break
		var m: Dictionary = v.building_meshes(b)
		var arr := (m["walls"] as ArrayMesh).surface_get_arrays(0)
		var norms: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
		var sides := {}
		for nrm in norms:
			sides[Vector2i(roundi(nrm.x), roundi(nrm.z))] = int(sides.get(Vector2i(roundi(nrm.x), roundi(nrm.z)), 0)) + 1
		for s in [Vector2i(0, 1), Vector2i(1, 0), Vector2i(0, -1), Vector2i(-1, 0)]:
			if not sides.has(s):
				bare.append([b.get("id", ""), s])
		if int(sides.get(Vector2i(0, -1), 0)) <= 6:   # (a wall of boards alone is one face: six corners)
			no_window.append(b.get("id", ""))
		if int(sides.get(Vector2i(1, 0), 0)) > 6 and int(sides.get(Vector2i(-1, 0), 0)) > 6:
			sided += 1
		elif int(sides.get(Vector2i(1, 0), 0)) > 6 or int(sides.get(Vector2i(-1, 0), 0)) > 6:
			odd.append(b.get("id", ""))
	ok(seen > 5, "there are town buildings (%d)" % seen)
	ok(bare.is_empty(), "each has a wall to every side: %s" % str(bare))
	ok(no_window.is_empty(), "and windows in its back: %s" % str(no_window))
	ok(odd.is_empty() and sided * 10 >= seen * 9, "and in its east wall as in its west (%d of %d; one only: %s)" % [sided, seen, str(odd)])
	v.free()


## The walls cut to stubs are those between the camera and the floor.
func test_stubs() -> void:
	var cells := {}
	for z in 5:
		for x in 5:
			cells["%d,%d" % [x, z]] = "wall" if x in [0, 4] or z in [0, 4] else "floor"
	for k in 4:
		var to: Vector2i = TOWARD[k]
		var wrong: Array = []
		for key in cells:
			if str(cells[key]) != "wall":
				continue
			var c := GameInterior._parse(str(key))
			var near: bool = c.x == (4 if to.x > 0 else 0) or c.y == (4 if to.y > 0 else 0)
			var off_corner: bool = (c.x == (4 if to.x > 0 else 0) and c.y == (0 if to.y > 0 else 4)) or (c.y == (4 if to.y > 0 else 0) and c.x == (0 if to.x > 0 else 4))
			if off_corner:
				continue   # (the two corners at the sides hide nothing either way)
			if Rooms.cut(cells, c.x, c.y, to) != near:
				wrong.append(c)
		ok(wrong.is_empty(), "turn %d: the near walls are stubs and the far ones stand: %s" % [k, str(wrong)])
	for key in cells:
		var c := GameInterior._parse(str(key))
		if Rooms.cut(cells, c.x, c.y) != Rooms.cut(cells, c.x, c.y, Vector2i(1, 1)):
			ok(false, "unsaid, it is the view as it always was")


## The swing: eased, the shorter way as asked, nothing built again but what has a side; at once with reduced motion.
func test_swing() -> void:
	var d := _house()
	var a: Dictionary = GameWorldGen.anchors()[0]
	var f := Vector2(float(a["x"]) + 20.5, float(a["z"]) + 20.5)
	var v := _view(d, f)
	v.finish()
	var look := GameDay.look(d)
	v.turn_to(1)
	ok(v.turning() and v.quarter == 0, "asked for, not there yet")
	var up := v.screen_to_world(Vector2(0, -1))
	var degs: Array = []
	var kept := v.chunks.duplicate()
	for i in 200:
		v.sync(f, 16.0, AREA, 0.016, look)
		degs.append(v.turned_deg)
		if v.screen_to_world(Vector2(0, -1)) != up:
			ok(false, "a held key walks one line through the swing")
			break
		if not v.turning():
			break
	var steady := true
	for i in range(1, degs.size()):
		steady = steady and float(degs[i]) >= float(degs[i - 1])
	ok(degs.size() > 8 and steady and float(degs[-1]) == 90.0 and v.quarter == 1, "it swings there over %d frames" % degs.size())
	ok(float(degs[1]) - float(degs[0]) < float(degs[degs.size() / 2]) - float(degs[degs.size() / 2 - 1]), "slowly at first")
	ok(kept.keys().all(func(c): return not v.wanted().has(c) or v.chunks.get(c) == kept[c] or bool((v.chunks[c] as Node3D).get_meta("sided", false))), "and no chunk in view is built again")
	v.turn_to(4)
	for i in 200:
		v.sync(f, 16.0, AREA, 0.016, look)
	ok(v.turned_deg == 360.0 and v.view_basis == v.home_basis, "on round to where it began")
	UiSettings.set_access("reduced_motion", true)
	v.turn_to(3)
	v.sync(f, 16.0, AREA, 0.016, look)
	ok(not v.turning() and v.quarter == 3, "at once with reduced motion")
	UiSettings.set_access("reduced_motion", false)
	v.queue_free()
	await _frames(1)


func _app(view: String = "25d") -> Node:
	GraphicsSettings.set_world_view(view)
	var app := GameApp.new()
	root.add_child(app)
	await _frames(2)
	app.dynasty = _house(3)
	app.show_sandbox()
	await _frames(2)
	return app


func _key(code: Key) -> void:
	for down in [true, false]:
		var e := InputEventKey.new()
		e.keycode = code
		e.physical_keycode = code
		e.pressed = down
		Input.parse_input_event(e)
		Input.flush_buffered_events()
		await _frames(1)


func _pad(b: JoyButton) -> void:
	for down in [true, false]:
		var e := InputEventJoypadButton.new()
		e.button_index = b
		e.pressed = down
		Input.parse_input_event(e)
		Input.flush_buffered_events()
		await _frames(1)


func test_screen() -> void:
	UiSettings.set_access("reduced_motion", true)
	var app := await _app()
	var map: Control = app.current
	ok(map.in_3d() and map.camera.turns == 0, "the world is up, unturned")
	# the keys
	ok(WorldInput.validate().is_empty(), "the keys are sound: %s" % str(WorldInput.validate()))
	await _key(KEY_APOSTROPHE)
	ok(map.camera.turns == 1 and map.view3d.quarter == 1, "the key turns it right")
	await _key(KEY_SEMICOLON)
	await _key(KEY_SEMICOLON)
	ok(posmod(map.camera.turns, 4) == 3 and map.view3d.quarter == 3, "the other left")
	await _key(KEY_SLASH)
	ok(posmod(map.camera.turns, 4) == 0 and map.view3d.quarter == 0, "and the third puts it back")
	# nothing of it in the save or the replay
	map.set_process(false)
	var before := GameReplay.fingerprint(app.dynasty)
	var dice: int = app.dynasty.rng.state
	var kept := JSON.stringify(app.dynasty.to_save())
	for k in 4:
		map.turn_view(1)
		map._sync_tiles()
	map.turn_view(1)
	map._sync_tiles()
	ok(GameReplay.fingerprint(app.dynasty) == before and app.dynasty.rng.state == dice and JSON.stringify(app.dynasty.to_save()) == kept, "turning changes nothing of the house, its dice or its replay")
	ok(not kept.contains("world_turn"), "and is not in the save")
	ok(WorldCamera.saved_turn() == 1, "it is in the settings")
	# clicks and the see-through walls, turn by turn
	var area := Vector2(map.size.x, map.size.y - 52.0)
	for k in 4:
		map.camera.turns = k
		map._sync_tiles()
		var v: World3DView = map.view3d
		var on_heir := 0
		for o in [Vector2i(2, 0), Vector2i(0, 2), Vector2i(-2, 0), Vector2i(0, -2)]:
			var t: Vector2i = map.sb.heir + o
			var p: Vector2 = v.project(float(t.x) + 0.5, float(t.y) + 0.5, float(World3DView.column(app.dynasty.seed_value, t.x, t.y)["surface"]))
			var hit := v.pick_hit(p)
			if hit["tile"] == t or bool(hit["solid"]):
				on_heir += 1
		ok(on_heir == 4, "turn %d: the tiles beside the heir are picked where they show" % k)
		var to := v.camera_side()
		var chest: Vector3 = v._heir_mid
		var ahead := chest + v.view_basis.z * 3.0
		ok(v.cuts_away(ahead) and not v.cuts_away(chest - v.view_basis.z * 3.0), "turn %d: what stands before the heir (%s) is seen through, what stands behind is not" % [k, to])
		var facings := {}
		for way in [v.screen_to_world(Vector2(1, 0)), v.screen_to_world(Vector2(-1, 0))]:
			map.facing_dir = Vector2i(signi(roundi(way.x * 2.0)), signi(roundi(way.y * 2.0)))
			facings[signi(map._face_x())] = true
		ok(map._face_x() < 0 and facings.size() == 2, "turn %d: the heir faces the side of the screen they go to" % k)
	ok(area.x > 0.0, "(the map has room)")
	# one who stands still turns with the ground
	map.camera.turns = 0
	map._sync_tiles()
	map._faces_right_3d("cX", 10.0, 10.0)
	ok(map._faces_right_3d("cX", 10.5, 10.0), "one walking east goes right")
	map.camera.turns = 2
	map._sync_tiles()
	ok(not map._faces_right_3d("cX", 10.5, 10.0), "and looks left once the view is on the other side, standing")
	# the minimap
	var pane: Control = null
	for c in map.get_children():
		if c.get_script() == MinimapPane:
			pane = c
	if pane == null:
		map._open_hud_pane(MinimapPane)
		pane = map.get_child(map.get_child_count() - 1)
	map._refresh_panes()
	ok(pane != null and pane.view_way.is_equal_approx(map.view3d.looking()), "the minimap shows the way the view looks")
	# the view from above
	map.set_process(true)
	GraphicsSettings.set_world_view("top")
	await _frames(2)
	var turns: int = map.camera.turns
	map._refresh_panes()
	ok(not map.in_3d() and pane.view_way == Vector2.ZERO, "from above the minimap needs no arrow")
	await _key(KEY_APOSTROPHE)
	ok(map.camera.turns == turns and map.last_line == str(GameSandbox.data()["text"]["no_turn"]), "and the view does not turn, but says why")
	var fd := Vector2i(-1, 0)
	map.facing_dir = fd
	ok(map._face_x() == -1, "the heir faces as ever there")
	app.queue_free()
	await _frames(2)
	# kept for the next time
	UiSettings.store(WorldCamera.TURN_KEY, 2)
	app = await _app()
	ok(app.current.camera.turns == 2 and app.current.view3d.quarter == 2 and not app.current.view3d.turning(), "the world opens as it was left, without a swing")
	UiSettings.store(WorldCamera.TURN_KEY, 0)
	app.queue_free()
	await _frames(2)


## Down a dungeon: the walls are cut for where the camera is, and nothing of what the room holds is lost.
func test_rooms() -> void:
	Dungeon3D.forget_seen()
	var app := await _app()
	var map: Control = app.current
	map.set_process(false)
	var sb: GameSandbox = map.sb
	var space := "world/hollow_barrow"
	var door: Dictionary = GameSpaces.space(space)["door"]
	sb.heir = Vector2i(int(door["x"]), int(door["z"]))
	ok(sb.use()["ok"] and sb.space == space, "into the barrow")
	map._process(0.016)
	var things := -1
	for k in 4:
		map.camera.turns = k
		map._sync_tiles()
		var room: Node3D = map.view3d.room
		ok(room != null and room.get_script() == Dungeon3D, "turn %d: the room is drawn" % k)
		var to: Vector2i = TOWARD[k]
		var tall_near := 0
		var walls := 0
		for key in room.cells:
			if str(room.cells[key]) != "wall":
				continue
			var c := Vector2i(int(str(key).get_slice(",", 0)), int(str(key).get_slice(",", 1)))
			for beyond in [c - Vector2i(0, to.y), c - Vector2i(to.x, 0)]:
				if str(room.cells.get(room._k(beyond.x, beyond.y), "")) == "floor":
					walls += 1
					if room._wall_h(c) > float(Dungeon3D.setting("stub_tiles")) + 0.001:
						tall_near += 1
		ok(walls > 10 and tall_near == 0, "turn %d: no whole wall stands between the camera and the floor (%d of %d do)" % [k, tall_near, walls])
		var n := int(room.faces["thing"])
		things = n if things < 0 else things
		ok(n == things, "turn %d: as many things as ever (%d of %d)" % [k, n, things])
	app.queue_free()
	await _frames(2)


## The gamepad: the shoulders and Y while the action ring is up.
func test_ring() -> void:
	var app := await _app()
	var map: Control = app.current
	map.quick.open("actions", true)
	await _frames(1)
	ok(map._radial != null, "the action ring is up")
	var t0: int = map.camera.turns
	await _pad(JOY_BUTTON_RIGHT_SHOULDER)
	ok(map.camera.turns == t0 + 1 and map.view3d.quarter == 1 and map._radial != null, "a shoulder turns the view behind it")
	await _pad(JOY_BUTTON_LEFT_SHOULDER)
	await _pad(JOY_BUTTON_LEFT_SHOULDER)
	ok(map.camera.turns == t0 - 1, "the other the other way")
	await _pad(JOY_BUTTON_Y)
	ok(posmod(map.camera.turns, 4) == 0, "Y puts it back")
	ok(app.pad.hints_of() == "ring_actions_turn", "and the strip of hints says so")
	var says := GamePadHints.line("ring_actions_turn", "xbox")
	ok("LB" in says and "RB" in says and "Y " in says, "with the pad's own names: %s" % says)
	map.quick.flip()
	var turns: int = map.camera.turns
	await _pad(JOY_BUTTON_RIGHT_SHOULDER)
	ok(map.camera.turns == turns and app.pad.hints_of() == "ring_orders", "on the orders' page they still choose who")
	await _pad(JOY_BUTTON_B)
	GraphicsSettings.set_world_view("top")
	await _frames(2)
	map.quick.open("actions", true)
	await _frames(1)
	ok(app.pad.hints_of() == "ring_actions", "from above the hints leave it out")
	await _pad(JOY_BUTTON_RIGHT_SHOULDER)
	ok(map.camera.turns == turns, "and the shoulders do nothing")
	app.queue_free()
	await _frames(2)


func test_touch() -> void:
	UiSettings.force_touch = 1
	UiSettings.force_mobile = 1
	var size_was := root.size
	for sz in [Vector2i(1280, 720), Vector2i(844, 390)]:
		root.size = sz
		await _frames(1)
		var app := await _app()
		var map: Control = app.current
		await _frames(2)
		var b: Button = map.turn_button
		ok(b != null and b.is_visible_in_tree() and b.size.x >= 44.0 and b.size.y >= 44.0, "%s: a turn button a finger can hit (%s)" % [sz, b.size])
		var r := b.get_global_rect()
		ok(Rect2(Vector2.ZERO, map.size).encloses(r), "%s: on the screen (%s)" % [sz, r])
		for o in map.find_children("*", "Button", true, false):
			if o != b and (o as Control).is_visible_in_tree() and not (o as Control).has_meta("pane"):
				ok(not r.intersects((o as Control).get_global_rect()), "%s: not over %s" % [sz, o.name])
		var t: int = map.camera.turns
		b.pressed.emit()
		ok(map.camera.turns == t + 1, "%s: and it turns the view" % sz)
		GraphicsSettings.set_world_view("top")
		map._refresh_panes()
		ok(not b.visible, "%s: gone with the view from above" % sz)
		app.queue_free()
		await _frames(2)
	root.size = size_was
