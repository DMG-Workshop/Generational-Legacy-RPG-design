## The render origin (ui/play/render_origin.gd, used by ui/play/world3d_view.gd and ui/play/tile_view.gd): the views draw everything at
## (world - origin) so float32 stays precise far from (0, 0). The helper snaps, re-bases past its limit and round-trips tile
## coordinates exactly up to +-70,000; the home square keeps origin (0, 0) (so its pictures are what they were); a view whose heir
## stands at (64000, -64000) builds its chunks and puts its camera, figures and clicks at small numbers and still picks the right
## tile; walking far enough re-bases and rebuilds; the 2D view's layers sit at small pixel offsets too.
## Run: godot --headless --path . -s res://tests/test_game_render_origin.gd
extends SceneTree

const UiSettings := preload("res://ui/play/ui_settings.gd")
const World3DView := preload("res://ui/play/world3d_view.gd")
const RenderOrigin := preload("res://ui/play/render_origin.gd")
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


func _run() -> void:
	GameData.load_all()
	UiSettings.path = "user://test_render_origin.cfg"
	DirAccess.remove_absolute(UiSettings.path)
	test_helper()
	await test_home()
	await test_far()
	await test_rebase()
	await test_tile_view()
	DirAccess.remove_absolute(UiSettings.path)
	print("render origin tests: %d checks, %d failures" % [checks, fails])
	quit(1 if fails > 0 else 0)


func test_helper() -> void:
	ok(RenderOrigin.snap(0.0, 0.0) == Vector2i.ZERO and RenderOrigin.snap(100.0, 639.0) == Vector2i(0, 512), "snap rounds to a multiple of SNAP: %s" % str(RenderOrigin.snap(100.0, 639.0)))
	ok(RenderOrigin.snap(64000.5, -64000.5) % RenderOrigin.SNAP == Vector2i.ZERO, "a snapped origin is a multiple of SNAP")
	ok(RenderOrigin.SNAP % 16 == 0, "the origin is a chunk multiple")
	var o := Vector2i.ZERO
	ok(not RenderOrigin.needs_rebase(o, 0.0, 0.0) and not RenderOrigin.needs_rebase(o, 640.0, 640.0) and not RenderOrigin.needs_rebase(o, -3999.0, 3999.0), "no re-base within the limit of the origin (the home square never)")
	ok(RenderOrigin.needs_rebase(o, 4001.0, 0.0) and RenderOrigin.needs_rebase(o, 0.0, -4001.0), "re-base past the limit on either axis")
	ok(RenderOrigin.next(o, 3000.0, 0.0) == o, "next keeps the origin while it will do")
	ok(RenderOrigin.next(o, 64000.5, -64000.5) == Vector2i(64000, -64000), "next re-bases to the camera's snap")
	var bad := 0
	for x in [-70000, -64000, -32768, -4097, -1, 0, 1, 639, 4096, 31999, 64000, 69999, 70000]:
		for z in [-70000, -65535, -16, 0, 17, 40001, 70000]:
			for step in [1, 16, 256, 1024]:
				var org := RenderOrigin.snap(float(x), float(z), step)
				for frac in [0.0, 0.25, 0.5, 0.75]:
					var l := RenderOrigin.local(org, float(x) + frac, float(z) + frac)
					var w := RenderOrigin.world(org, l.x, l.y)
					if w[0] != float(x) + frac or w[1] != float(z) + frac:
						bad += 1
					if RenderOrigin.tile_of(org, l.x, l.y) != Vector2i(x, z):
						bad += 1
					if absf(l.x) > float(step) and step > 1:
						bad += 1
	ok(bad == 0, "world <-> local round-trips exactly (tiles and quarter fractions) up to +-70,000: %d off" % bad)
	ok(RenderOrigin.tile_of(Vector2i(-256, 512), -0.5, -0.25) == Vector2i(-257, 511), "negative local points floor to the tile before")


func _house(seed_value: int = 7) -> GameDynasty:
	var d := GameDynasty.new_game(seed_value, "Tess", "warrior", "faetouched", "human")
	d.pending_event = {}
	return d


func _view(d: GameDynasty, target: Vector2, area := Vector2(960, 540)) -> World3DView:
	var v: World3DView = World3DView.new()
	v.setup(d)
	root.add_child(v)
	v.sync(target, 16.0, area, 0.0, GameDay.look(d))
	return v


## The biggest absolute coordinate of a mesh's vertices.
func _reach(m: ArrayMesh) -> float:
	var most := 0.0
	for s in m.get_surface_count():
		var arr := m.surface_get_arrays(s)
		for v in (arr[Mesh.ARRAY_VERTEX] as PackedVector3Array):
			most = maxf(most, maxf(absf(v.x), maxf(absf(v.y), absf(v.z))))
	return most


func test_home() -> void:
	var d := _house()
	var v := _view(d, Vector2(320.5, 300.5))
	v.finish()
	ok(v.org == Vector2i.ZERO and v.rebases == 0, "at home the render origin is (0, 0) and never moves")
	ok(v.focus_world() == v.focus and v.to_local(Vector3(5, 2, 7)) == Vector3(5, 2, 7), "at home drawn is the world's own numbers")
	var c: Vector2i = v.chunk_of(320, 300)
	ok(v.chunks.has(c), "the heir's chunk is built")
	var g := v.chunk_meshes(c, false)["ground"] as ArrayMesh
	var box := g.get_aabb()
	ok(box.position.x >= float(c.x * 16) - 0.01 and box.end.x <= float(c.x * 16 + 16) + 0.01, "a home chunk's vertices are the world's own x (%s)" % str(box))
	v.queue_free()


func test_far() -> void:
	var d := _house()
	var heir := Vector2i(64000, -64000)
	var v := _view(d, Vector2(heir) + Vector2(0.5, 0.5))
	v.finish()
	ok(v.org == heir, "the origin moved to the heir's snap: %s" % str(v.org))
	ok(absf(v.focus.x) < 1.0 and absf(v.focus.z) < 1.0, "the focus is a small number: %s" % str(v.focus))
	ok(v.focus_tile() == heir, "and still over the heir's tile")
	var near := true
	var worst := 0.0
	for c in v.chunks:
		var node: Node3D = v.chunks[c]
		for child in node.get_children():
			if child is MeshInstance3D and (child as MeshInstance3D).mesh != null:
				worst = maxf(worst, _reach((child as MeshInstance3D).mesh))
	near = worst < 400.0
	ok(not v.chunks.is_empty() and near, "every chunk mesh vertex is a small number (%.1f) though the chunks are at 64,000" % worst)
	var c: Vector2i = v.chunk_of(heir.x, heir.y)
	ok(v.chunks.has(c), "the chunk under the heir is built, by its world number")
	# clicks: the screen point of a tile's middle picks that tile, over a spread of tiles
	var bad := 0
	var seen := 0
	for dz in range(-6, 7, 3):
		for dx in range(-8, 9, 4):
			var tx := heir.x + dx
			var tz := heir.y + dz
			var surf := float(World3DView.column(d.seed_value, tx, tz)["surface"])
			var p := v.project(float(tx) + 0.5, float(tz) + 0.5, surf)
			if not Rect2(Vector2.ZERO, v.area).has_point(p):
				continue
			seen += 1
			var hit := v.pick_hit(p)
			var t: Vector2i = hit["tile"]
			if absi(t.x - tx) > 1 or absi(t.y - tz) > 1:
				bad += 1
	ok(seen > 6 and bad == 0, "a click on a tile's middle picks it (or a taller one in front) at (64000, -64000): %d of %d off" % [bad, seen])
	var mid := v.pick(v.area * 0.5)
	ok(absi(mid.x - heir.x) <= 2 and absi(mid.y - heir.y) <= 2, "the middle of the screen picks the heir's own tile: %s" % str(mid))
	ok(v.visible_tiles.has_point(heir), "the tiles the camera sees are the world's numbers (%s)" % str(v.visible_tiles))
	# a figure drawn at a small number, picked back as the world's
	var fx := float(heir.x) + 2.5
	var fz := float(heir.y) + 1.5
	var tex := ImageTexture.create_from_image(Image.create_empty(8, 16, false, Image.FORMAT_RGBA8))
	v.set_figures([{"key": "a", "tex": tex, "x": fx, "z": fz, "h": 2.0, "w": 1.0}])
	var s: Sprite3D = v.sprites["a"]
	ok(absf(s.position.x) < 400.0 and absf(s.position.z) < 400.0, "a figure's node sits at a small number: %s" % str(s.position))
	var feet := v.project(fx, fz, s.position.y)
	var back := v.pick_point(feet + Vector2(0, -4))
	ok(back.distance_to(Vector2(fx, fz)) < 0.02, "a click on the figure gives its world place back: %s" % str(back))
	v.set_heir(fx, fz)
	v.sync(Vector2(fx, fz), 16.0, v.area, 0.0, GameDay.look(d))
	ok(v.rebases == 1, "walking a few tiles does not re-base (%d)" % v.rebases)
	v.queue_free()


func test_rebase() -> void:
	var d := _house()
	var v := _view(d, Vector2(100.5, 100.5))
	v.finish()
	var before := v.builds
	ok(v.org == Vector2i.ZERO, "start at home")
	var far := Vector2(5000.5, 100.5)
	v.sync(far, 16.0, v.area, 0.0, GameDay.look(d))
	ok(v.rebases == 1 and v.org == RenderOrigin.snap(far.x, far.y), "walking past the limit re-bases once: %s" % str(v.org))
	ok(absf(v.focus.x) < 200.0, "the focus kept its place on the ground (it is small again): %s" % str(v.focus))
	ok(v.focus_tile() == Vector2i(5000, 100), "over the tile the heir is on: %s" % str(v.focus_tile()))
	v.finish()
	ok(v.builds > before and v.chunks.has(v.chunk_of(5000, 100)), "the chunks were built again at the new origin")
	for c in v.chunks:
		ok((v.chunks[c] as Node3D).position == Vector3.ZERO, "chunk nodes sit at the origin (their meshes are relative to it)")
		break
	v.sync(Vector2(100.5, 100.5), 16.0, v.area, 0.0, GameDay.look(d))
	ok(v.rebases == 2 and v.org == Vector2i.ZERO, "coming home puts the origin back to (0, 0)")
	v.queue_free()


func test_tile_view() -> void:
	var d := _house()
	var tv := TileView.new()
	tv.setup(d)
	root.add_child(tv)
	var centre := Vector2(64000.5, -64000.5)
	tv.show_view(centre, Vector2(20, 12))
	ok(tv.org == Vector2i(64000, -64000), "the 2D view's origin moved to the heir: %s" % str(tv.org))
	var worst := 0.0
	for c in tv.layers:
		worst = maxf(worst, maxf(absf((tv.layers[c] as TileMapLayer).position.x), absf((tv.layers[c] as TileMapLayer).position.y)))
	ok(not tv.layers.is_empty() and worst < 16.0 * 400.0, "its layers sit at small pixel offsets (%.0f px)" % worst)
	tv.place(Vector2.ZERO, Vector2(960, 540), centre, 32.0, 1.0)
	ok(absf(tv.position.x) < 1000.0 and absf(tv.position.y) < 1000.0, "and the view node is near the middle of the map: %s" % str(tv.position))
	tv.show_view(Vector2(100.5, 100.5), Vector2(20, 12))
	ok(tv.org == Vector2i.ZERO and tv.rebases == 2, "back home the origin is (0, 0)")
	var c := Vector2i(6, 6)
	ok(tv.layers.has(c) and (tv.layers[c] as TileMapLayer).position == Vector2(96, 96) * 16.0, "and a home layer sits where it always did")
	tv.queue_free()
