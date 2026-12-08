## Dungeons in the 2.5D view (ui/play/world3d_dungeon.gd, data/art/dungeon3d.json): every dungeon of the data builds as a room of its
## theme; what is drawn follows the view from above (a hidden trap is not drawn until it is found, an opened container is drawn open,
## a shut door has its leaf and padlock, the dark of each cell is GameDungeonArt.darkness for the heir's tile, a creature in a room the
## heir has not seen is not drawn and rooms not seen are not drawn); a click picks the same cells and things; the lights keep to the
## preset's cap and are still with reduced motion; the screen no longer falls back to the view from above in a dungeon; a dungeon walked
## with 2.5D on ends exactly as with the view from above (the same state and dice); and the validator catches bad data.
## The headless renderer builds nodes and meshes, so this checks structure, not pixels (tools/screenshots.gd's world_25d_dungeon shots
## are for looking at).
## Run: godot --headless --path . -s res://tests/test_game_world3d_dungeon.gd
extends SceneTree

const GameApp := preload("res://ui/play/game_app.gd")
const UiSettings := preload("res://ui/play/ui_settings.gd")
const GraphicsSettings := preload("res://ui/play/graphics_settings.gd")
const SandboxScreen := preload("res://ui/play/sandbox_screen.gd")
const World3DView := preload("res://ui/play/world3d_view.gd")
const Dungeon3D := preload("res://ui/play/world3d_dungeon.gd")
const SpriteArt := preload("res://ui/play/sprite_art.gd")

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
	UiSettings.path = "user://test_world3d_dungeon.cfg"
	DirAccess.remove_absolute(UiSettings.path)
	GameDynasty.save_path = "user://test_world3d_dungeon_save.json"
	ok(Dungeon3D.validate().is_empty(), "the 2.5D dungeons' data is sound: %s" % str(Dungeon3D.validate()))
	GraphicsSettings.set_preset("high")
	await test_every_dungeon()
	await test_seen()
	await test_things()
	await test_dark_and_lights()
	await test_picking()
	await test_screen()
	await test_same_walk()
	test_validator()
	UiSettings.set_access("reduced_motion", false)
	GraphicsSettings.set_world_view("top")
	DirAccess.remove_absolute(UiSettings.path)
	DirAccess.remove_absolute(GameDynasty.save_path)
	print("2.5D dungeon tests: %d checks, %d failures" % [checks, fails])
	quit(1 if fails > 0 else 0)


func _house(seed_value: int = 7) -> GameDynasty:
	var d := GameDynasty.new_game(seed_value, "Tess", "warrior", "faetouched", "human")
	d.pending_event = {}
	d.gen = 60
	return d


## A view showing a dungeon, the heir at `at`.
func _view(d: GameDynasty, space: String, at: Vector2i = Vector2i.ZERO) -> World3DView:
	var v: World3DView = World3DView.new()
	v.setup(d)
	root.add_child(v)
	v.set_room(space, GameDungeons.walk_cells(space, d))
	v.room.update(at, Vector2(at) + Vector2(0.5, 0.5))
	v.sync(Vector2(at) + Vector2(0.5, 0.5), 16.0, Vector2(1280, 664), 0.0, {"light": 0.7})
	return v


func _see_all(d: GameDynasty, space: String) -> void:
	var seen: Dictionary = Dungeon3D.seen_of(d.seed_value, space)
	for r in GameSpaces.rooms(space):
		seen[str(r["id"])] = true


func test_every_dungeon() -> void:
	Dungeon3D.forget_seen()
	var d := _house()
	for id in GameDungeons.dungeon_ids():
		var space := "world/" + str(id)
		_see_all(d, space)
		var v := _view(d, space)
		ok(v.room != null and v.room.get_script() == Dungeon3D, "%s is drawn as a 2.5D dungeon" % id)
		if v.room == null:
			continue
		var f: Dictionary = v.room.faces
		ok(int(f["floor"]) > 20 and int(f["wall"]) > 0 and int(f["cut"]) > 0 and int(f["door"]) > 0 and int(f["thing"]) > 0 and int(f["set"]) > 0,
			"%s has its floor, back walls, front walls cut down, doorways, things and set pieces: %s" % [id, str(f)])
		var all_open := true
		for k in v.room.cells:
			if str(v.room.cells[k]) != "wall" and not v.room.shows(GameInterior._parse(k).x, GameInterior._parse(k).y):
				all_open = false
		ok(all_open, "%s: with every room seen, every cell of its floor is drawn" % id)
		ok(not v.terrain.visible, "%s: the open world is hidden" % id)
		v.queue_free()
	await _frames(1)


func test_seen() -> void:
	Dungeon3D.forget_seen()
	var d := _house()
	var space := "world/hollow_barrow"
	var v := _view(d, space)
	var dun = v.room
	var lair := _room(space, "boss_lair")
	var lair_cell := Vector2i(int(lair["rect"][0]) + 1, int(lair["rect"][1]) + 1)
	var entrance := GameSpaces.entrance_room(space)
	ok(dun.known.has(str(entrance)), "the room the heir comes into is drawn")
	ok(not dun.shows(lair_cell.x, lair_cell.y), "a room the heir has not seen (the tomb) is not drawn")
	ok(dun.known.size() < GameSpaces.rooms(space).size(), "nor is every room")
	var through := false
	for dr in GameSpaces._layout(space)["doors"]:
		if str(dr["from"]) == str(entrance) and not GameDungeons.lock_closed(d, space, int(dr["at"][0]), int(dr["at"][1])):
			through = dun.known.has(str(dr["to"]))
	ok(through, "a room an open door joins to the heir's is drawn (seen through the doorway)")
	dun.update(lair_cell, Vector2(lair_cell))
	ok(dun.shows(lair_cell.x, lair_cell.y), "once the heir stands in the tomb it is drawn")
	dun.update(Vector2i.ZERO, Vector2(0.5, 0.5))
	ok(dun.shows(lair_cell.x, lair_cell.y), "and stays drawn when the heir has gone back")
	v.queue_free()
	await _frames(1)


func _room(space: String, role: String) -> Dictionary:
	for r in GameSpaces.rooms(space):
		if str(r.get("role", "")) == role:
			return r
	return {}


func test_things() -> void:
	Dungeon3D.forget_seen()
	var d := _house()
	var space := "world/emberpeak"
	var place := "emberpeak"
	_see_all(d, space)
	var v := _view(d, space)
	var dun = v.room
	var lay := GameDungeons.layout(space)
	var trap: Dictionary = lay["traps"][0]
	var box: Dictionary = {}
	for c in lay["containers"]:
		if not c.has("key"):
			box = c
			break
	ok(dun.traps_shown.is_empty(), "no hidden trap is drawn (%d traps lie hidden)" % (lay["traps"] as Array).size())
	ok(str(dun.containers_shown.get(str(box["id"]), "")) == str(box["kind"]), "a container not yet opened is drawn shut")
	GameDungeons.mark(d, "t", place, str(trap["id"]))
	GameDungeons.mark(d, "o", place, str(box["id"]))
	dun.update(Vector2i.ZERO, Vector2(0.5, 0.5))
	ok(str(trap["id"]) in dun.traps_shown and dun.traps_shown.size() == 1, "a trap found or sprung is drawn, and only that one")
	ok(str(dun.containers_shown.get(str(box["id"]), "")) == str(box["kind"]) + "_open", "an opened container is drawn open")
	ok(dun.solids.has(Vector2i(int(box["x"]), int(box["z"]))), "a container is something a click meets")
	# a shut door: its leaf and padlock, and something a click meets
	var locked := ""
	for id in GameDungeons.dungeon_ids():
		if not (GameDungeons.layout("world/" + str(id))["locks"] as Array).is_empty():
			locked = str(id)
			break
	ok(locked != "", "(a dungeon with a lock)")
	if locked != "":
		_see_all(d, "world/" + locked)
		var v2 := _view(d, "world/" + locked)
		var lk: Dictionary = GameDungeons.layout("world/" + locked)["locks"][0]
		var at := Vector2i(int(lk["x"]), int(lk["z"]))
		ok(str(v2.room.cells.get(GameInterior.key(at.x, at.y), "")) == "locked" and v2.room.solids.has(at), "a shut door is drawn with its leaf, and a click meets it")
		v2.queue_free()
	v.queue_free()
	await _frames(1)


func test_dark_and_lights() -> void:
	Dungeon3D.forget_seen()
	var d := _house()
	var space := "world/the_rift"
	_see_all(d, space)
	var at := Vector2i(0, 3)
	var v := _view(d, space, at)
	var dun = v.room
	var same := true
	var lights := GameDungeonArt.lights(space)
	for c in dun.dark:
		if not is_equal_approx(float(dun.dark[c]), GameDungeonArt.darkness(space, c.x, c.y, at.x, at.y, lights)):
			same = false
	ok(same and dun.dark.size() > 50, "every cell drawn is as dark as from above (GameDungeonArt.darkness for the heir's tile)")
	var far := Vector2i.ZERO
	for c in dun.dark:
		if float(dun.dark[c]) > float(dun.dark.get(far, 0.0)):
			far = c
	ok(dun.tint_at(far.x, far.y).v < dun.tint_at(at.x, at.y).v, "a figure in the dark is darker than one by the heir's lamp")
	GraphicsSettings.set_preset("high")
	World3DView.forget_perf()
	v.sync(Vector2(at), 16.0, v.area, 0.016, {"light": 0.7})
	dun.update(at, Vector2(at))
	var cap := int(World3DView.perf()["light_cap"])
	ok(dun.lights_on() >= 1 and dun.lights_on() <= cap, "real lights shine within the preset's cap: %d of %d" % [dun.lights_on(), cap])
	ok(dun.halos() >= 1, "the shining props have halos: %d" % dun.halos())
	GraphicsSettings.set_preset("low")
	World3DView.forget_perf()
	v.sync(Vector2(at), 16.0, v.area, 0.016, {"light": 0.7})
	dun.update(at, Vector2(at))
	ok(dun.lights_on() == 0 and dun.halos() >= 1, "a preset with no lights draws halos only")
	GraphicsSettings.set_preset("high")
	World3DView.forget_perf()
	v.sync(Vector2(at), 16.0, v.area, 0.016, {"light": 0.7})
	UiSettings.set_access("reduced_motion", true)
	dun.update(at, Vector2(at))
	var e1: float = (dun.lamps[0] as OmniLight3D).light_energy
	await _frames(3)
	OS.delay_msec(60)
	dun.update(at, Vector2(at))
	ok(is_equal_approx(e1, (dun.lamps[0] as OmniLight3D).light_energy), "with reduced motion the lights do not flicker")
	UiSettings.set_access("reduced_motion", false)
	v.queue_free()
	await _frames(1)


func test_picking() -> void:
	Dungeon3D.forget_seen()
	var d := _house()
	var space := "world/hollow_barrow"
	_see_all(d, space)
	var at := Vector2i(0, 3)
	var v := _view(d, space, at)
	var dun = v.room
	var hit := 0
	var tried := 0
	for c in dun.drawn:
		var kind := str(dun.cells.get(GameInterior.key(c.x, c.y), ""))
		if kind != "floor" or dun.solids.has(c):
			continue
		tried += 1
		var h: Dictionary = v.pick_hit(v.project(float(c.x) + 0.5, float(c.y) + 0.5, 0.0))
		if h["tile"] == c or bool(h["solid"]):
			hit += 1   # the cell, or something standing in front of it (as a figure or a box in front hides a tile)
	ok(tried > 20 and hit == tried, "a click on a floor cell picks that cell, as the click from above does: %d of %d" % [hit, tried])
	var lay := GameDungeons.layout(space)
	var things := 0
	var met := 0
	for ct in lay["containers"]:
		var c := Vector2i(int(ct["x"]), int(ct["z"]))
		things += 1
		var t: Vector2i = v.pick(v.project(float(c.x) + 0.5, float(c.y) + 0.5, 0.25))
		if t == c:
			met += 1
			var found := GameDungeons.thing_near(space, c.x, c.y + 1, d)
			ok(not found.is_empty(), "a container clicked is the thing Use finds beside it")
	ok(met * 2 >= things, "a click on a container's body picks its cell: %d of %d (the rest behind a wall or another thing)" % [met, things])
	v.queue_free()
	await _frames(1)


func _app() -> Node:
	root.size = Vector2i(1280, 720)
	var app: Node = GameApp.new()
	root.add_child(app)
	await _frames(3)
	app.closed_badly = false
	app.new_game("Tess", "warrior", "faetouched", 7)
	await _frames(2)
	app.dynasty.gen = 60
	app.show_sandbox()
	await _frames(3)
	return app


func test_screen() -> void:
	Dungeon3D.forget_seen()
	GraphicsSettings.set_world_view("25d")
	var app: Node = await _app()
	var map: Node = app.current
	ok(map is SandboxScreen, "the open world is up")
	var sb: GameSandbox = map.sb
	for id in GameDungeons.dungeon_ids():
		var space := "world/" + str(id)
		var door: Dictionary = GameSpaces.space(space)["door"]
		sb.heir = Vector2i(int(door["x"]), int(door["z"]))
		var r := sb.use()
		ok(r["ok"] and sb.space == space, "into %s" % id)
		ok(map.wants_3d(), "%s: 2.5D is wanted in a dungeon (no fall back to the view from above)" % id)
		map._process(0.016)
		var v: World3DView = map.view3d
		ok(map.in_3d() and not map.tile_view.visible and v.indoor == space and v.room != null and v.room.get_script() == Dungeon3D, "%s is drawn in 2.5D, the tiles hidden" % id)
		if v.room != null and v.room.get_script() == Dungeon3D:
			var hidden_foe := false
			var shown_foe := true
			for a in sb.denizens:
				var c := Vector2i(floori(float(a["x"])), floori(float(a["z"])))
				var drawn: bool = v.sprites.has("c%s" % a["uid"])
				if not v.room.shows(c.x, c.y) and drawn:
					hidden_foe = true
				if v.room.shows(c.x, c.y) and not drawn and SpriteArt.creature(str(a["id"])) != null:
					shown_foe = false
			ok(not hidden_foe and shown_foe, "%s: a creature is drawn only in a room drawn" % id)
			ok(v.sprites.has("heir") and is_zero_approx((v.sprites["heir"] as Node3D).position.y), "%s: the heir stands on its floor" % id)
		sb.heir = GameInterior.entry()
		var out := sb.use()
		ok(out["ok"] and sb.space == "world", "out of %s" % id)
		map._process(0.016)
		ok(map.in_3d() and v.indoor == "" and v.room == null, "the open world again")
	GraphicsSettings.set_world_view("top")
	app.queue_free()
	await _frames(2)


## Walks a dungeon through the screen: in, to each container of the first rooms (stepping on what lies there), Use on each, and out;
## its creatures are taken away so no fight starts. Returns the dynasty's saved state and its dice.
func _walk(view: String) -> Array:
	Dungeon3D.forget_seen()
	GraphicsSettings.set_world_view(view)
	var app: Node = await _app()
	var map: Node = app.current
	var sb: GameSandbox = map.sb
	var d: GameDynasty = app.dynasty
	var space := "world/hollow_barrow"
	var door: Dictionary = GameSpaces.space(space)["door"]
	sb.heir = Vector2i(int(door["x"]), int(door["z"]))
	sb.use()
	sb.denizens.clear()
	map._process(0.05)
	var goals: Array = []
	for c in GameDungeons.layout(space)["containers"]:
		goals.append(Vector2i(int(c["x"]), int(c["z"])))
	for g in goals.slice(0, 6):
		for step in _path(sb, g):
			var s: Vector2i = step
			sb.move(s.x - sb.heir.x, s.y - sb.heir.y)
			sb.denizens.clear()
			map._process(0.05)
		sb.use()
		map._process(0.05)
	for step in _path(sb, GameInterior.entry()):
		var s: Vector2i = step
		sb.move(s.x - sb.heir.x, s.y - sb.heir.y)
		map._process(0.05)
	sb.use()
	map._process(0.05)
	var shown_3d: bool = map.view3d != null
	# the world clock's own seconds run on the real frames awaited (as in test_game_clock.gd), not on the view
	var state: Dictionary = d.to_dict()
	state.erase("world_seconds")
	state.erase("clock_carry")
	var out := [JSON.stringify(state), d.rng.state, sb.heir, shown_3d]
	app.queue_free()
	await _frames(2)
	return out


## The way to a cell beside `to` (it may be solid), over the sandbox's cells.
func _path(s: GameSandbox, to: Vector2i) -> Array:
	var from := {s.heir: null}
	var queue: Array = [s.heir]
	var end := Vector2i(-9999, -9999)
	while not queue.is_empty():
		var c: Vector2i = queue.pop_front()
		if c == to or (c - to).length_squared() == 1:
			end = c
			break
		for dir in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var n: Vector2i = c + dir
			if not from.has(n) and GameInterior.passable(s.interior, n.x, n.y):
				from[n] = c
				queue.append(n)
	var out: Array = []
	var cur := end
	while from.has(cur) and from[cur] != null:
		out.push_front(cur)
		cur = from[cur]
	return out


func test_same_walk() -> void:
	var top: Array = await _walk("top")
	var flat: Array = await _walk("25d")
	ok(not bool(top[3]) and bool(flat[3]), "(one walk drawn from above, one in 2.5D)")
	ok(top[0] == flat[0], "a dungeon walked with 2.5D on ends in the same state as from above")
	ok(top[1] == flat[1], "and with the same dice")
	ok(top[2] == flat[2], "and the heir in the same place")
	GraphicsSettings.set_world_view("top")


func test_validator() -> void:
	var saved: Dictionary = Dungeon3D.data().duplicate(true)
	var bad := saved.duplicate(true)
	(bad["props"]["cards"] as Dictionary).erase("brazier")
	bad["props"]["flat"].append("rubble")
	bad["glyphs"]["banner"]["rows"][0] = "kkk"
	bad["glyphs"]["shield"]["rows"][1] = "..qq...."
	(bad["roles"] as Dictionary).erase("crypt")
	bad["roles"]["nest"][0]["mount"] = "ceiling"
	bad["containers"].erase("urn")
	bad["max_lights"] = 2
	var odd := saved.duplicate(true)
	odd["stub_tiles"] = 9.0
	Dungeon3D._cache = bad
	var problems := "\n".join(Dungeon3D.validate())
	Dungeon3D._cache = odd
	problems += "\n" + "\n".join(Dungeon3D.validate())
	Dungeon3D._cache = saved
	for want in ["'brazier'", "'rubble'", "glyphs.banner needs rows of 8", "'q'", "role 'crypt'", "mount 'ceiling'", "'urn'", "max_lights", "stub_tiles"]:
		ok(problems.contains(want), "the validator catches %s" % want)
	ok(Dungeon3D.validate().is_empty(), "and the data put back is sound")
