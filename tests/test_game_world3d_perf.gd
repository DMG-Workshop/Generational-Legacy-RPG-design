## The 2.5D view's streaming (ui/play/world3d_view.gd, `staged`, data/art/world3d.json `build_ms`, `screen_ms`, `first_depth`,
## `cache_chunks`): the open world screen's view builds the chunks the screen shows at once (without their trees and decoration when
## their tiles have not been read yet: `lite`) and reads and builds the rest over the next frames, nearest first, a few a frame; no
## chunk on the screen is ever a hole; what the seed says of a chunk's tiles and the town buildings' meshes are kept across views, so a
## second switch to 2.5D builds the screen whole at once; a chunk built in stages looks exactly as one built whole; the preset's
## decoration and a changed tile still build again; the screen works the towns' walkers' trips out ahead, one a frame. The checks are
## of structure, never of milliseconds (the time budget only decides how many rows a frame reads, never what is drawn).
## Run: godot --headless --path . -s res://tests/test_game_world3d_perf.gd
extends SceneTree

const GameApp := preload("res://ui/play/game_app.gd")
const UiSettings := preload("res://ui/play/ui_settings.gd")
const GraphicsSettings := preload("res://ui/play/graphics_settings.gd")
const SandboxScreen := preload("res://ui/play/sandbox_screen.gd")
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


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _run() -> void:
	GameData.load_all()
	UiSettings.path = "user://test_world3d_perf.cfg"
	DirAccess.remove_absolute(UiSettings.path)
	GameDynasty.save_path = "user://test_world3d_perf_save.json"
	ok(World3DView.validate().is_empty(), "the 2.5D view's data is sound: %s" % str(World3DView.validate()))
	GraphicsSettings.set_preset("high")
	World3DView.forget_perf()
	await test_first_view()
	await test_same_look()
	await test_switch_again()
	await test_walk()
	await test_changes()
	test_cache_cap()
	await test_screen()
	DirAccess.remove_absolute(UiSettings.path)
	DirAccess.remove_absolute(GameDynasty.save_path)
	print("2.5D streaming tests: %d checks, %d failures" % [checks, fails])
	quit(1 if fails > 0 else 0)


func _house(seed_value: int = 7) -> GameDynasty:
	var d := GameDynasty.new_game(seed_value, "Tess", "warrior", "faetouched", "human")
	d.pending_event = {}
	return d


func _town(d: GameDynasty) -> Vector2:
	var a := GameWorldGen.anchor("hearthmere")
	return Vector2(float(a["x"]) + 0.5, float(a["z"]) + 0.5)


## A view as the screen makes it (`staged`), or whole (`staged` false: the tools' and the older tests' views), one sync made.
func _view(d: GameDynasty, target: Vector2, staged: bool) -> World3DView:
	var v: World3DView = World3DView.new()
	v.staged = staged
	v.setup(d)
	root.add_child(v)
	v.set_heir(target.x, target.y)
	v.sync(target, 16.0, Vector2(1280, 664), 0.0, GameDay.look(d))
	return v


## A chunk of the forest (round a forest place's anchor) with trees in it, and the point in its middle.
func _forest(d: GameDynasty) -> Vector2:
	var n := int(World3DView.setting("chunk"))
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
					return Vector2(c.x * n + n * 0.5, c.y * n + n * 0.5)
	return Vector2.INF


func _lite(v: World3DView, c: Vector2i) -> bool:
	return v.chunks.has(c) and bool((v.chunks[c] as Node3D).get_meta("lite", false))


## Every chunk the screen shows is there (built, lite or whole): no hole.
func _no_holes(v: World3DView) -> bool:
	for c in v.screen_chunks(float(World3DView.setting("first_depth"))):
		if not v.chunks.has(c):
			return false
	return true


## The first view of a cold cache: the screen's chunks at once, lite, the rest later; then a few a frame until it is whole.
func test_first_view() -> void:
	World3DView.forget_tiles()
	var d := _house()
	var at := _town(d)
	var v := _view(d, at, true)
	var screen: Array = v.screen_chunks(float(World3DView.setting("first_depth")))
	var want := v.wanted()
	ok(not screen.is_empty() and screen.size() < want.size(), "the screen shows fewer chunks than are kept round it (%d of %d)" % [screen.size(), want.size()])
	ok(_no_holes(v), "the first sync builds every chunk on the screen")
	ok(v.first_built == screen.size(), "all of them at once (%d)" % v.first_built)
	ok(v.chunks.size() < want.size() and v.waiting > 0, "and leaves the rest for the next frames (%d built, %d waiting)" % [v.chunks.size(), v.waiting])
	var lite := 0
	for c in screen:
		if _lite(v, c):
			lite += 1
	ok(lite > 0, "a chunk whose tiles were never read is built lite first (%d of %d)" % [lite, screen.size()])
	var mid := World3DView.chunk_of(floori(at.x), floori(at.y))
	ok(v.chunks.has(mid), "the heir's chunk is there")
	var cap := int(World3DView.setting("builds_per_frame"))
	var most := 0
	var frames := 0
	var holes := 0
	var whole_at := -1
	while not v.complete() and frames < 3000:
		var before := v.builds
		v.sync(at, 16.0, v.area, 0.016, GameDay.look(d))
		frames += 1
		most = maxi(most, v.builds - before - v.first_built)
		if not _no_holes(v):
			holes += 1
		if whole_at < 0 and v.screen_whole():
			whole_at = frames
	ok(v.complete(), "in time every wanted chunk is built whole (%d frames)" % frames)
	ok(most <= cap and most > 0, "no more than builds_per_frame chunks are built a frame beyond the screen's (at most %d)" % most)
	ok(holes == 0, "and no frame shows a hole")
	ok(whole_at > 0 and whole_at < frames, "the screen's own chunks are whole before the rest (frame %d of %d)" % [whole_at, frames])
	var lite_left := 0
	for c in v.chunks:
		if _lite(v, c):
			lite_left += 1
	ok(lite_left == 0 and v.chunks.size() == want.size(), "none is left lite, and only the wanted ones are kept")
	v.queue_free()
	await _frames(1)


## A chunk built in stages is the chunk built whole: the same faces, and its lite form has the same ground with no trees or decoration.
func test_same_look() -> void:
	var d := _house()
	var at := _forest(d)
	ok(at != Vector2.INF, "a forest chunk with trees")
	World3DView.forget_tiles()
	var whole := _view(d, at, false)
	ok(whole.complete() and whole.waiting == 0, "an unstaged view (the tools') is built whole at once")
	var c := World3DView.chunk_of(floori(at.x), floori(at.y))
	var full: Dictionary = whole.chunk_meshes(c)["faces"]
	World3DView.forget_tiles()
	var lite: Dictionary = whole.chunk_meshes(c, false)
	var lf: Dictionary = lite["faces"]
	ok(bool(lite["lite"]), "with its tiles forgotten, a chunk built without reading them is lite")
	ok(lf["top"] == full["top"] and lf["side"] == full["side"] and lf["water"] == full["water"], "with the same ground and water: %s" % str(lf))
	ok(int(lf["tree"]) == 0 and int(lf["decor"]) == 0 and int(lf["node"]) == 0 and int(lf["stand"]) == 0, "and no trees, nodes or decoration")
	ok(int(full["tree"]) > 0 and int(full["decor"]) + int(full["stand"]) > 0, "(the whole chunk has trees %d and decoration %d)" % [int(full["tree"]), int(full["decor"]) + int(full["stand"])])
	var deadline_rows := 0
	while not whole.chunk_tiles(c, 0) and deadline_rows < 100:
		deadline_rows += 1   # a deadline already past still reads a row a call
	ok(deadline_rows > 0 and deadline_rows < int(World3DView.setting("chunk")), "a deadline already past reads one row a call (%d more calls)" % deadline_rows)
	var again: Dictionary = whole.chunk_meshes(c, false)
	ok(not bool(again["lite"]) and str(again["faces"]) == str(full), "read in rows, the chunk is the same as read at once: %s" % str(again["faces"]))
	var staged := _view(d, at, true)
	staged.finish()
	ok(staged.complete(), "finish builds a staged view whole at once (the screenshot tool's shots)")
	var sf: Dictionary = (staged.chunk_meshes(c))["faces"]
	ok(str(sf) == str(full), "and its chunks are the whole view's")
	whole.queue_free()
	staged.queue_free()
	await _frames(1)


## A second switch to 2.5D: the tiles read and the buildings' meshes are kept, so the screen is built whole at the first sync.
func test_switch_again() -> void:
	World3DView.forget_tiles()
	var d := _house()
	var at := _town(d)
	var v := _view(d, at, true)
	while not v.complete():
		v.sync(at, 16.0, v.area, 0.016, GameDay.look(d))
	var c := World3DView.chunk_of(floori(at.x), floori(at.y))
	var kept := v._tiles_of(c)
	var some_id := ""
	for id in v.buildings:
		some_id = str(id)
		break
	var mesh: ArrayMesh = (v.buildings[some_id]["walls"] as MeshInstance3D).mesh if some_id != "" else null
	v.queue_free()
	await _frames(1)
	var v2 := _view(d, at, true)
	ok(is_same(v2._tiles_of(c), kept), "the tiles read are kept for the next view")
	var lite := 0
	for s in v2.screen_chunks(float(World3DView.setting("first_depth"))):
		if _lite(v2, s):
			lite += 1
	ok(_no_holes(v2) and lite == 0, "switching again, the screen is whole at the first sync (%d lite)" % lite)
	ok(some_id != "" and v2.buildings.has(some_id) and (v2.buildings[some_id]["walls"] as MeshInstance3D).mesh == mesh, "a town building's meshes are made once and shared by the views")
	var d2 := _house(8)
	var other := _view(d2, at, true)
	ok(not is_same(other._tiles_of(c), kept), "another seed reads its own tiles")
	v2.queue_free()
	other.queue_free()
	await _frames(1)


## Walking: never a hole on the screen, only a few chunks a frame beyond the screen's, and the view whole again once the heir stops.
func test_walk() -> void:
	World3DView.forget_tiles()
	var d := _house()
	var at := _town(d)
	var v := _view(d, at, true)
	var cap := int(World3DView.setting("builds_per_frame"))
	var most := 0
	var holes := 0
	for i in 120:
		at += Vector2(0.6, 0.4)
		var before := v.builds
		v.sync(at, 16.0, v.area, 0.1, GameDay.look(d))
		most = maxi(most, v.builds - before - v.first_built)
		if not _no_holes(v):
			holes += 1
	ok(holes == 0, "walking, the screen never shows a hole")
	ok(most <= cap, "and beyond the screen's own chunks no more than builds_per_frame are built a frame (%d)" % most)
	var frames := 0
	while not v.complete() and frames < 3000:
		v.sync(at, 16.0, v.area, 0.016, GameDay.look(d))
		frames += 1
	ok(v.complete(), "stopped, the view is whole in time (%d frames)" % frames)
	var far := at + Vector2(300, 160)
	v.sync(far, 16.0, v.area, 0.016, GameDay.look(d))
	ok(_no_holes(v), "after a jump the screen there is built at once")
	v.queue_free()
	await _frames(1)


## A changed tile and a lighter preset still build again: at once on the screen.
func test_changes() -> void:
	var d := _house()
	var at := _town(d)
	var v := _view(d, at, true)
	v.finish()
	var c := World3DView.chunk_of(floori(at.x), floori(at.y))
	var b := v.builds
	v.refresh_cell(floori(at.x), floori(at.y))
	v.sync(at, 16.0, v.area, 0.016, GameDay.look(d))
	ok(v.builds >= b + 1 and v.chunks.has(c) and not _lite(v, c), "a refreshed tile on the screen builds its chunk again at once, whole")
	var wat := _forest(d)
	v.sync(wat, 16.0, v.area, 0.016, GameDay.look(d))
	v.finish()
	var wc := World3DView.chunk_of(floori(wat.x), floori(wat.y))
	var dense: Dictionary = v.chunk_meshes(wc)["faces"]
	GraphicsSettings.set_preset("low")
	v.sync(wat, 16.0, v.area, 0.016, GameDay.look(d))
	ok(_no_holes(v) and not _lite(v, wc), "a lighter preset builds the screen again at once")
	var thin: Dictionary = v.chunk_meshes(wc)["faces"]
	ok(int(thin["decor"]) + int(thin["stand"]) <= int(dense["decor"]) + int(dense["stand"]) and str(thin) != str(dense), "with less decoration (%s, was %s)" % [str(thin), str(dense)])
	var frames := 0
	while not v.complete() and frames < 3000:
		v.sync(wat, 16.0, v.area, 0.016, GameDay.look(d))
		frames += 1
	ok(v.complete(), "and the rest in time (%d frames)" % frames)
	GraphicsSettings.set_preset("high")
	v.queue_free()
	await _frames(1)


## The kept tiles stay within `cache_chunks`, the oldest let go first.
func test_cache_cap() -> void:
	World3DView.forget_tiles()
	var d := _house()
	var v: World3DView = World3DView.new()
	v.setup(d)
	var was: int = World3DView.data()["cache_chunks"]
	World3DView.data()["cache_chunks"] = 16
	for i in 24:
		v._tiles_of(Vector2i(i, 3))
	ok(World3DView._tiles.size() == 16, "no more than cache_chunks chunks' tiles are kept (%d)" % World3DView._tiles.size())
	ok(not World3DView._tiles.has("%d|%d|%d" % [d.seed_value, 0, 3]) and World3DView._tiles.has("%d|%d|%d" % [d.seed_value, 23, 3]), "the oldest go first")
	World3DView.data()["cache_chunks"] = was
	v.free()


## The screen: its view is staged, the screen is never a hole and comes whole in a few frames; the walkers' trips are worked out ahead,
## one a frame; the walkers' radius is what the screen shows, not the chunks' wider box.
func test_screen() -> void:
	World3DView.forget_tiles()
	UiSettings.force_mobile = 0
	UiSettings.force_touch = 0
	var app: Node = GameApp.new()
	root.add_child(app)
	await _frames(2)
	app.new_game("Tess", "warrior", "faetouched", 7, "human", GameSex.MALE)
	app.dynasty.pending_event = {}
	GraphicsSettings.set_world_view("25d")
	app.show_sandbox()
	await _frames(2)
	var map: Node = app.current
	map._process(0.016)
	var v: World3DView = map.view3d
	ok(v != null and v.staged and map.in_3d(), "the screen's 2.5D view is staged and shown at once")
	ok(_no_holes(v), "with no hole on the screen")
	var frames := 0
	while not v.screen_whole() and frames < 400:
		map._process(0.016)
		frames += 1
	ok(v.screen_whole(), "and the screen's chunks whole in a few frames (%d)" % frames)
	var box := Vector2(v.visible_tiles.size).length() * 0.5
	ok(v.view_radius() > 4.0 and v.view_radius() < box, "the walkers' radius is the screen's (%.0f), not the chunks' box (%.0f)" % [v.view_radius(), box])
	# the trips: one a call while a town is near, none once all are known
	SandboxScreen._trips_warm.clear()
	var a := GameWorldGen.anchor("hearthmere")
	var centre := Vector2(float(a["x"]), float(a["z"]))
	var grew := 0
	var calls := 0
	var size := SandboxScreen._trips_warm.size()
	while calls < 400:
		map._warm_trips(centre, 10.0)
		calls += 1
		var now: int = SandboxScreen._trips_warm.size()
		grew = maxi(grew, now - size)
		size = now
		if SandboxScreen._trips_warm.has("%d|hearthmere" % app.dynasty.seed_value):
			break
	ok(grew == 1, "the walkers' trips are worked out one a frame")
	ok(SandboxScreen._trips_warm.has("%d|hearthmere" % app.dynasty.seed_value), "until the town's are all known (%d frames)" % calls)
	var t0 := SandboxScreen._trips_warm.size()
	map._warm_trips(centre, 10.0)
	ok(SandboxScreen._trips_warm.size() == t0, "then nothing more is asked")
	GraphicsSettings.set_world_view("top")
	app.queue_free()
	await _frames(2)
