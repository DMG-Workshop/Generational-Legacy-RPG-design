## The work of a gallop, spread so that no frame waits for it (docs/PERF.md; tools/gallop_bench.gd measures it): the minimap's ground kept from
## step to step (ui/play/minimap_ground.gd) is the picture worked out whole, asks for few tiles a frame and is never behind; a step asks the
## land for a creature on few tiles and finds the very ones it always did; and on a ride in either view nothing on the screen is ever missing.
## Work is counted in steps, never by the clock.
## Run: godot --headless --path . -s res://tests/test_game_gallop.gd
extends SceneTree

const GameApp := preload("res://ui/play/game_app.gd")
const UiSettings := preload("res://ui/play/ui_settings.gd")
const GraphicsSettings := preload("res://ui/play/graphics_settings.gd")
const TileView := preload("res://ui/play/tile_view.gd")
const MinimapPane := preload("res://ui/play/minimap_pane.gd")
const Ground := preload("res://ui/play/minimap_ground.gd")
const World3DView := preload("res://ui/play/world3d_view.gd")
const FRAME := 1.0 / 60.0
const TILE_FRAMES := 5   # frames a galloping horse takes to a tile

var checks := 0
var fails := 0
var app: Node


func ok(cond: bool, what: String) -> void:
	checks += 1
	if not cond:
		fails += 1
		print("FAIL: ", what)


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	GameData.load_all()
	var tmp := "user://test_gallop/"
	DirAccess.make_dir_recursive_absolute(tmp)
	GameDynasty.save_path = tmp + "save.json"
	GameSaves.base = GameDynasty.save_path
	UiSettings.path = tmp + "settings.cfg"
	DirAccess.remove_absolute(UiSettings.path)
	UiSettings.force_mobile = 0
	UiSettings.force_touch = 0
	root.size = Vector2i(1280, 720)
	test_minimap_ground()
	test_minimap_changes()
	test_spawns()
	test_trips()
	test_harbours()
	test_harbour_hint()
	await test_chunks_ahead()
	app = GameApp.new()
	root.add_child(app)
	await process_frame
	for view in ["top", "25d"]:
		await test_ride(view)
	await test_spread()
	GraphicsSettings.set_world_view("top")
	app.queue_free()
	await process_frame
	DirAccess.remove_absolute(UiSettings.path)
	print("gallop tests: %d checks, %d failures" % [checks, fails])
	quit(1 if fails > 0 else 0)


func _fresh(seed_value: int = 77) -> GameDynasty:
	var d := GameDynasty.new_game(seed_value, "Tess", "warrior", "faetouched", "human")
	d.pending_event = {}
	return d


func _same(a: Image, b: Image) -> bool:
	return a != null and a.get_size() == b.get_size() and a.get_data() == b.get_data()


## The picture kept from step to step is the picture worked out whole, wherever the heir goes, and a gallop never waits for a tile of it.
func test_minimap_ground() -> void:
	var d := _fresh()
	var most := int(GameSandbox.data()["view"]["minimap_reads"])
	var r := int(GameSandbox.data()["view"]["minimap_radius"])
	var g := Ground.new()
	g.setup(d, r)
	var at := Vector2i(300, 180)
	ok(_same(g.picture(at), MinimapPane.make_image(d, at.x, at.y, r)), "the first picture is the one worked out whole")
	var whole := (2 * r + 1) * (2 * r + 1)
	ok(g.reads == whole, "and reads each tile once (%d)" % g.reads)
	ok(g.picture(at) == null, "standing still there is no new picture to make")
	var legs := [[Vector2i(1, 0), 40], [Vector2i(1, 1), 40], [Vector2i(0, 1), 25], [Vector2i(-1, 1), 30], [Vector2i(-1, 0), 30], [Vector2i(-1, -1), 20], [Vector2i(0, -1), 20]]
	var steps := 0
	var worst := 0
	var wrong := 0
	for leg in legs:
		for i in int(leg[1]):
			for f in TILE_FRAMES:
				var was := g.reads
				g.pump(most)
				worst = maxi(worst, g.reads - was)
			at += leg[0]
			steps += 1
			var before := g.reads
			var img := g.picture(at)
			worst = maxi(worst, g.reads - before)
			if i % 9 == 0 and img != null and not _same(img, MinimapPane.make_image(d, at.x, at.y, r)):
				wrong += 1
	ok(wrong == 0, "every picture along %d steps is the one worked out whole (%d are not)" % [steps, wrong])
	ok(g.late == 0, "no tile of it was still to be read as the heir reached it (%d were)" % g.late)
	ok(worst <= most, "no frame reads more than %d tiles (%d), where a step used to read %d" % [most, worst, whole])
	ok(g.reads < whole + steps * TILE_FRAMES * most, "%d tiles in all for %d steps" % [g.reads, steps])
	# set down far away, and back over the edge of the kept square, unread
	for to in [Vector2i(120, 330), Vector2i(150, 330), Vector2i(119, 345), Vector2i(-20, 10), Vector2i(3, -40)]:
		ok(_same(g.picture(to), MinimapPane.make_image(d, to.x, to.y, r)), "set down at %s it is whole at once" % to)
	# at rest the reading ahead comes to an end
	for i in 400:
		g.pump(most)
	var idle := g.reads
	g.pump(most)
	ok(g.reads - idle <= Ground.AGAIN, "at rest a frame reads %d tiles" % (g.reads - idle))
	var slow := Ground.new()
	slow.setup(d, 6)
	slow.picture(Vector2i(300, 180))
	var n := slow.reads
	slow.pump(500, 0.0001)
	ok(slow.reads == n + 1, "with its time spent a frame still reads one tile, and no more (%d)" % (slow.reads - n))


## What is built, taken down or changed under a kept tile shows.
func test_minimap_changes() -> void:
	var d := _fresh()
	var g := Ground.new()
	g.setup(d, 12)
	var at := Vector2i(300, 180)
	g.picture(at)
	var key := GameBuild.key(at.x + 3, GameBuild.SURFACE, at.y - 2)
	d.built[key] = {"kind": "wall", "hp": 1}
	var built := g.picture(at)
	ok(_same(built, MinimapPane.make_image(d, at.x, at.y, 12)), "a piece put up shows without a step")
	d.built.erase(key)
	ok(_same(g.picture(at), MinimapPane.make_image(d, at.x, at.y, 12)), "and is gone when it is taken down")
	# a place raised in part of it: the tiles there are read again by the frames after, first of all, and no others
	GameWorldGen.note_drawn(Rect2i(at.x - 4, at.y - 3, 9, 5))
	var n := g.reads
	g.picture(at)
	ok(g.reads == n and g._stale.size() == 45, "land whose places changed waits for no frame (%d tiles are to be read again)" % g._stale.size())
	for i in 10:
		g.pump(5)
	ok(g._stale.is_empty() and g.reads == n + 50, "and is read again a few tiles a frame")
	# another land altogether
	var e := _fresh(5)
	GameWorldGen.sync(e)
	GameWorldGen.sync(d)
	n = g.reads
	g.picture(at)
	ok(g.reads - n == 25 * 25, "another land in force and back: every tile of the picture is read (%d)" % (g.reads - n))
	at.x += 1
	ok(_same(g.picture(at), MinimapPane.make_image(d, at.x, at.y, 12)), "and it is whole")


## A step finds the creatures it always did: the tiles that keep one are thinned out before the land is asked, not after.
func test_spawns() -> void:
	var d := _fresh()
	var sb := GameSandbox.start(d)
	var share := float(GameSandbox.setting("spawn_share"))
	var radius := int(GameSandbox.setting("radius"))
	var side := 2 * radius + 1
	var asked := 0
	var came := 0
	var same := true
	for spot in [Vector2i(300, 180), Vector2i(330, 176), Vector2i(480, 300), Vector2i(180, 420), Vector2i(150, 330), Vector2i(400, 200)]:
		sb.heir = spot
		sb.creatures = []
		var want := _the_long_way(sb)
		sb.spawn_asks = 0
		sb.refresh()
		asked = maxi(asked, sb.spawn_asks)
		var burst := mini(int(GameSandbox.setting("spawn_burst")), want.size())
		came += burst
		if sb.creatures.size() != burst:
			same = false
			continue
		for i in burst:
			var a: Dictionary = sb.creatures[i]
			if str(a["id"]) != str(want[i][3]) or not is_equal_approx(float(a["x"]), float(want[i][1]) + 0.5) or not is_equal_approx(float(a["z"]), float(want[i][2]) + 0.5):
				same = false
	ok(same and came > 0, "the creatures that come are the ones that always came (%d)" % came)
	ok(asked <= int(side * side * share * 2.5), "a step asks the land about %d tiles at most, of %d" % [asked, side * side])


## The step's search as it was written first: the land asked on every tile, thinned out afterwards.
func _the_long_way(sb: GameSandbox) -> Array:
	var d := sb.d
	var night := GameDay.is_night(d)
	var radius := int(GameSandbox.setting("radius"))
	var shut := GameWalls.shut_now(d)
	var found: Array = []
	for dz in range(-radius, radius + 1):
		for dx in range(-radius, radius + 1):
			var x := sb.heir.x + dx
			var z := sb.heir.y + dz
			if not GameWorldGen.in_world(x, z) or Vector2(dx, dz).length() < float(GameSandbox.setting("spawn_safe")):
				continue
			var id := GameSpawn.spawn_at(d, x, -1, z, 0, night)
			if id == "":
				continue
			var roll := RandomNumberGenerator.new()
			roll.seed = hash([d.seed_value, "spawn_share", x, z])
			var r := roll.randf()
			if r >= float(GameSandbox.setting("spawn_share")):
				continue
			if not bool(GameBehaviour.params(id)["flier"]) and not GameBehaviour.ground_walkable(d, x, z, shut, true):
				continue
			if sb.in_town(x, z) or GameSmoke.covers(d, float(x) + 0.5, float(z) + 0.5) or GameCamp.covers(sb, float(x) + 0.5, float(z) + 0.5):
				continue
			found.append([r, x, z, id])
	found.sort_custom(func(p, q): return p[0] < q[0])
	return found


## The trips of a town's people worked out a few cells a frame before the town is in sight are the ones worked out in one go.
func test_trips() -> void:
	var d := _fresh()
	GameWorldGen.sync(d)
	var cells := int(GameSandbox.data()["view"]["trip_cells"])
	GameVillagers.reset_layout()
	var whole: Array = []
	var calls := 0
	var over := 0
	var known := true
	for pass_no in 2:
		var k := 0
		for b in GameTown.buildings("ironford"):
			if str(b["kind"]) != "house":
				continue
			for i in GameVillagers.residents(b).size():
				if pass_no == 0:
					whole.append(GameVillagers.trip_of(d, b, i))
					continue
				if k % 3 == 2:   # (asked for when it is half known)
					GameVillagers.trip_ahead(d, b, i, cells)
				else:
					var before := -1
					while true:
						var done := GameVillagers.trip_ahead(d, b, i, cells)
						calls += 1
						var looked := 0
						for v in GameVillagers._ahead.values():
							for leg in (v["legs"] as Dictionary).values():
								looked += (leg as GamePath.Search).expanded
						if not done and before >= 0 and looked - before > cells:
							over += 1
						before = looked
						if done or calls > 5000:
							break
				known = known and GameVillagers.trip_of(d, b, i) == whole[k]
				k += 1
		if pass_no == 0:
			GameVillagers.reset_layout()
	ok(known and whole.size() > 5, "every trip of a town's %d people is the one worked out in one go" % whole.size())
	ok(over == 0 and calls > whole.size(), "never more than %d cells of a way in a frame (%d frames)" % [cells, calls])
	ok(GameVillagers._ahead.is_empty() and GameVillagers._short == -1, "and nothing half done is left")
	var ground := GamePath.world_ground(d)
	var a: Vector2i = GameTown.buildings("ironford")[0]["door"]
	for to in [Vector2i(a.x + 25, a.y + 14), Vector2i(a.x - 30, a.y - 8), Vector2i(-4000, -4000)]:
		var s := GamePath.Search.new(ground, Vector3i(a.x, -1, a.y), Vector3i(to.x, -1, to.y), GamePath.data()["movers"]["walker"], 700)
		while not s.advance(7):
			pass
		ok(s.result() == GamePath.find(ground, Vector3i(a.x, -1, a.y), Vector3i(to.x, -1, to.y), "walker", 700), "a search cut up finds what it finds whole (to %s)" % to)


## The land a town's harbour is searched over is asked for a little a frame first; the harbours are the ones found in one go.
func test_harbours() -> void:
	var d := _fresh()
	GameWorldGen.sync(d)
	var reach := int(GameBoat.setting("voyage")["home_reach"])
	for t in GameTown.towns():
		var at := GameTravel.anchor_tile(str(t))
		var whole := GameSeaLanes.harbour(d.seed_value, at, reach)
		var look := {}
		var calls := 0
		var most := 0
		var before := 0
		while calls < 1000:
			calls += 1
			var done := GameSeaLanes.look_ahead(d.seed_value, at, reach, look, GameBoat.DOCK_LOOKS)
			most = maxi(most, int(look["i"]) - before)
			before = int(look["i"])
			if done:
				break
		ok(calls > 1 and calls < 60 and GameSeaLanes.harbour(d.seed_value, at, reach) == whole, "%s: its harbour's land is asked for over %d frames, and it is the same harbour" % [t, calls])
		ok(look["search"].result == whole, "%s: found over those frames, the harbour is the one found in one go" % t)
		ok(most <= GameBoat.DOCK_LOOKS + 3 * (GameBoat.DOCK_LOOKS / 13 + 1), "%s: at most %d looks a frame" % [t, GameBoat.DOCK_LOOKS])


## At the water's edge by a coastal town the ferry's line comes after some frames' looking, the harbour never looked for in one go, wherever
## in that part of the world the heir came from; and it is the line it always was.
func test_harbour_hint() -> void:
	var d := _fresh()
	GameWorldGen.sync(d)
	var shore: Vector2i = GameBoat.harbour(d, "brinehaven", GameTravel.anchor_tile("brinehaven"))["shore"]
	var sb := GameSandbox.start(d)
	sb.heir = shore
	var want := ""
	for i in 400:   # (the towns round it one after another)
		want = GameBoat.hint(sb)
		if want != "":
			break
	ok(want != "", "there is a ferry at Brinehaven's shore")
	for ox in [0, GameBoat.DOCK_CELL - 1]:   # (the part of the world entered at either end)
		var corner := Vector2i(floori(float(shore.x) / GameBoat.DOCK_CELL), floori(float(shore.y) / GameBoat.DOCK_CELL)) * GameBoat.DOCK_CELL + Vector2i(ox, ox)
		GameBoat._harbours = {}
		GameBoat._dock_looks = {}
		GameBoat._docks = [[], [], []]
		GameBoat._hinted = [[], ""]
		var whole := GameBoat.searched_whole
		GameBoat.docks_in(d, Rect2i(corner, Vector2i.ONE))
		var calls := 0
		var most := 0
		var said := ""
		while said == "" and calls < 400:
			var before := _looks()
			said = GameBoat.hint(sb)
			calls += 1
			for k in before:
				if GameBoat._dock_looks.has(k):
					most = maxi(most, int(_looks()[k]) - int(before[k]))
		ok(said == want and calls > 3, "from %s the line comes after %d looks at it" % [corner, calls])
		ok(GameBoat.searched_whole == whole, "and no harbour was looked for in one go")
		ok(most > 0 and most <= GameBoat.DOCK_LOOKS + 12, "at most %d looks a frame (%d)" % [GameBoat.DOCK_LOOKS, most])


func _looks() -> Dictionary:
	var out := {}
	for k in GameBoat._dock_looks:
		out[k] = int((GameBoat._dock_looks[k][1] as Dictionary).get("i", 0))
	return out


## In 2.5D what is about to come on the screen is read before what only lies near the middle: on a ride with so few chunks built a step that
## it matters, none comes on the screen unbuilt (each of those is a long frame). Counted in chunks, the time a frame may take set aside.
func test_chunks_ahead() -> void:
	var data := World3DView.data()
	var ms: float = data["build_ms"]
	data["build_ms"] = 100000.0
	var d := _fresh()
	GameWorldGen.sync(d)
	for way in [Vector2(1, 1), Vector2(1, 0), Vector2(-1, 1)]:
		var dir: Vector2 = (way as Vector2).normalized()
		var at := Vector2(300, 260)
		var v: World3DView = World3DView.new()
		v.staged = true
		v.setup(d)
		root.add_child(v)
		v.set_heir(at.x, at.y)
		var look := GameDay.look(d)
		v.sync(at, 16.0, Vector2(1280, 664), 0.0, look)
		v.finish()
		var depth := float(World3DView.setting("first_depth"))
		var same := true
		for turn in 2:
			same = same and v.screen_chunks(depth) == _projected(v, depth)
			at += dir * 3.0
			v.sync(at, 16.0, v.area, 1.0, look)
		ok(same, "the chunks on the screen are those whose corners show there")
		v.finish()
		v.build_budget = 1
		var late := 0
		var came := {}
		for i in 30:
			at += dir * 3.0
			v.sync(at, 16.0, v.area, 1.0, look)
			late += v.first_built
			for c in v.screen_chunks(depth):
				came[c] = true
		ok(came.size() > 20, "(%d chunks were on the screen)" % came.size())
		ok(late == 0, "going %s with a chunk built every three tiles, none came on the screen unbuilt (%d did)" % [way, late])
		# the order: the way it is going, then aside, by how near the screen
		var f: Array = v._chunk_frame(depth)
		var step: Vector2 = v._on_screen_way(dir)
		var here := World3DView.chunk_of(floori(at.x), floori(at.y))
		var ahead := here
		while v.screen_chunks(depth).has(ahead):
			ahead += Vector2i(way)
		var behind := here * 2 - ahead
		ok(v.due_in(World3DView._rect_of(here, f), step) == 0.0, "the heir's chunk is due now")
		ok(v.due_in(World3DView._rect_of(ahead, f), step) < v.due_in(World3DView._rect_of(behind, f), step), "what lies ahead is due before what lies as far behind")
		ok(is_equal_approx(v.due_in(World3DView._rect_of(ahead, f), Vector2.ZERO), v.due_in(World3DView._rect_of(ahead, f), -step)), "standing, or going away, only its nearness counts")
		v.queue_free()
		await process_frame
	data["build_ms"] = ms


## The chunks on the screen worked out corner by corner.
func _projected(v: Control, depth: float) -> Array:
	var n := int(World3DView.setting("chunk"))
	var lo := World3DView.chunk_of(v.visible_tiles.position.x, v.visible_tiles.position.y)
	var hi := World3DView.chunk_of(v.visible_tiles.end.x, v.visible_tiles.end.y)
	var out: Array = []
	for cz in range(lo.y, hi.y + 1):
		for cx in range(lo.x, hi.x + 1):
			var box := Rect2(v.project(cx * n, cz * n, v.focus.y), Vector2.ZERO)
			for y in [v.focus.y - depth, v.focus.y + depth]:
				for corner in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1)]:
					box = box.expand(v.project((cx + corner.x) * n, (cz + corner.y) * n, y))
			if box.intersects(Rect2(Vector2.ZERO, v.area)):
				out.append(Vector2i(cx, cz))
	return out


## A ride at full gallop, a sixtieth of a second a frame: every chunk the screen shows is there in every frame, the minimap reads no more than
## its share in any, and its picture is whole.
## On the move no frame has all the panes to refresh, the place line is not worked out in the frame of a step nor over again in each
## frame, and the ground beyond the screen gets less of a frame that has had much to do. Standing, all is as it was.
func test_spread() -> void:
	ok(TileView.left_of(10.0, 0.0) == 10.0 and TileView.left_of(10.0, 3.0) == 7.0, "a light frame gives the margin its share, a busier one what is left")
	ok(is_equal_approx(TileView.left_of(10.0, 50.0), 10.0 * TileView.LEAST) and TileView.LEAST > 0.0, "and always some")
	GraphicsSettings.set_world_view("top")
	app.show_sandbox()
	var scr: Control = app.current
	for _i in 4:
		await process_frame   # (the panes come up)
	scr.set_process(false)
	scr._process(0.016)
	var panes: Array = scr._panes()
	ok(panes.size() >= 3, "the panes stand (%d)" % panes.size())
	scr._walk_wait = 0.1
	scr._hud_wait = 0.0
	scr._process(0.001)
	ok(scr._panes_due.size() == panes.size(), "walking: they wait their turn")
	for i in panes.size():
		scr._process(0.001)
		ok(scr._panes_due.size() == panes.size() - 1 - i, "one a frame")
	scr._panes_due = [panes[0]]
	scr.sb.route.append(Vector2i(-9999, -9999))   # (nowhere to step to: the walk just ends)
	scr._walk_wait = 0.0005
	scr._process(0.001)
	ok(scr._panes_due.size() == 1, "none in the frame of a step")
	scr._process(0.001)
	ok(scr._panes_due.is_empty(), "but in the next")
	scr._walk_wait = 0.0
	scr._hud_wait = 0.0
	scr._process(0.001)
	ok(scr._panes_due.is_empty(), "standing: all at once")
	scr._place_said = "kept"
	ok(scr._place_now(false) == "kept", "the place line stands from frame to frame")
	scr.sb.heir += Vector2i(1, 0)
	ok(scr._place_now(true) == "kept", "it is not worked out in the frame of a step")
	ok(scr._place_now(false) == scr.sb.place_line(), "but in the next")
	scr._place_said = "kept"
	scr._place_wait = 0.0
	ok(scr._place_now(false) == scr.sb.place_line(), "and now and then while they stand")
	scr._place_said = "kept"
	scr._refresh_status()
	ok(scr._place_said == scr.sb.place_line(), "asked for, it is as it is now")
	await process_frame


func test_ride(view: String) -> void:
	GraphicsSettings.set_world_view(view)
	app.new_game("Tess", "warrior", "faetouched", 77, "human", GameSex.MALE, "", {}, false, {}, {"peaceful": true})
	var d: GameDynasty = app.dynasty
	d.pending_event = {}
	d.heir.level = 18
	d.heir.age = maxf(d.heir.age, d.heir.family_min_age())
	d.world.weather_id = "clear"
	d.heir.inventory.append(str(GameMount.setting("tack")))
	var horse := GameRoster.add(d, "horse", "Swift")
	horse["stage"] = "adult"
	horse["age"] = 4.0
	horse["mood"] = 95
	horse["mounted"] = true
	app.show_sandbox()
	var scr: Control = app.current
	var ground := GamePath.world_ground(d)
	var from := _open(ground, Vector2i(200, 180))
	var to := _open(ground, Vector2i(147, 239))
	var way: Dictionary = GamePath.find(ground, Vector3i(from.x, -1, from.y), Vector3i(to.x, -1, to.y), "walker", 60000)
	ok(way["found"], "%s: there is ground to ride over" % view)
	scr.sb.heir = from
	scr.sb.companions = []
	scr.sb.landed += 1
	scr.sb.refresh()
	scr.set_process(false)
	Input.action_press("world_run")
	for i in 100:   # (the margin round where the heir was set down is read in the first second and a half)
		scr._process(FRAME)
		await process_frame
	for p in (way["path"] as Array).slice(1):
		scr.sb.route.append(Vector2i(p.x, p.z))
	var pane: Node = null
	for c in scr.get_children():
		if c.get_script() == MinimapPane:
			pane = c
	ok(pane != null and pane._ground != null, "%s: the minimap is up" % view)
	var most := int(GameSandbox.data()["view"]["minimap_reads"])
	var missing := 0
	var over := 0
	var frames := 0
	var late: int = pane._ground.late
	while not scr.sb.route.is_empty() and frames < 900:
		var was: int = pane._ground.reads
		scr._process(FRAME)
		await process_frame
		frames += 1
		if pane._ground.reads - was > most * 2:   # (the frame's share, and what a refresh of the picture still wanted)
			over += 1
		missing += _missing(scr, view)
		if d.battle != null or app.current != scr:
			break
	Input.action_release("world_run")
	ok(scr.sb.route.is_empty(), "%s: the ride came to its end in %d frames" % [view, frames])
	ok(missing == 0, "%s: no ground on the screen was missing in any of them (%d chunks were)" % [view, missing])
	ok(over == 0, "%s: no frame read more of the minimap than its share (%d did)" % [view, over])
	ok(pane._ground.late - late <= most, "%s: and it was hardly ever behind (%d tiles)" % [view, pane._ground.late - late])
	pane.refresh()
	ok(_same(pane._image.texture.get_image(), MinimapPane.make_image(d, scr.sb.heir.x, scr.sb.heir.y, pane.radius)), "%s: at the end the minimap is the picture worked out whole" % view)


## How many chunks of what the screen shows are not there.
func _missing(scr: Control, view: String) -> int:
	var out := 0
	if view == "25d":
		var v: Control = scr.view3d
		for q in [Vector2(2, 2), Vector2(v.area.x - 2, 2), Vector2(2, v.area.y - 2), v.area - Vector2(2, 2), v.area * 0.5, Vector2(v.area.x * 0.5, 2), Vector2(v.area.x * 0.5, v.area.y - 2), Vector2(2, v.area.y * 0.5), Vector2(v.area.x - 2, v.area.y * 0.5)]:
			var t: Vector2i = v.pick(q)
			if not v.chunks.has(v.chunk_of(t.x, t.y)):
				out += 1
		return out
	var tv: Node2D = scr.tile_view
	var half: Vector2 = Vector2(scr.size.x, scr.size.y - scr.BAR) / (2.0 * scr._cell())
	for c in tv.wanted(Vector2(scr.sb.heir) + scr.cam, half, 0):
		if not tv.layers.has(c):
			out += 1
	return out


func _open(ground: Dictionary, t: Vector2i) -> Vector2i:
	for r in 40:
		for dz in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if maxi(absi(dx), absi(dz)) == r and GamePath.passable(ground, Vector3i(t.x + dx, GamePath.SURFACE, t.y + dz), GamePath.data()["movers"]["walker"]):
					return t + Vector2i(dx, dz)
	return t
