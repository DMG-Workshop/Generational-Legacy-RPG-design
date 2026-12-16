## The 2.5D view's marks on the open world (ui/play/world3d_view.gd's drops, the sandbox screen's 2.5D overlay; data/art/world3d.json
## `drops`): loot on the ground is a small model by its shape (a chest-like bundle, coins, a gem, an egg) in its rarity's colour, with a
## beam over the rare, standing at its place on the ground; each drop's rarity word, the signposts' name tags and the goal's arrow are
## drawn over the view where the view from above draws them, projected (a tag over its post on the ground floor near the heir only, the
## goal's marker over its tile in view or an arrow at the edge pointing the way, none with a map pin or off the open world); nothing
## touches the dynasty. The headless renderer builds nodes and meshes, so this checks structure and places, not pixels (the screenshot
## tool's look-only world_25d_drops, world_25d_roadside and world_25d shots are for looking at).
## Run: godot --headless --path . -s res://tests/test_game_world3d_marks.gd
extends SceneTree

const GameApp := preload("res://ui/play/game_app.gd")
const UiSettings := preload("res://ui/play/ui_settings.gd")
const GraphicsSettings := preload("res://ui/play/graphics_settings.gd")
const SandboxScreen := preload("res://ui/play/sandbox_screen.gd")
const World3DView := preload("res://ui/play/world3d_view.gd")
const GoalView := preload("res://ui/play/goal_view.gd")
const DropArt := preload("res://ui/play/drop_art.gd")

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
	UiSettings.path = "user://test_world3d_marks.cfg"
	DirAccess.remove_absolute(UiSettings.path)
	GameDynasty.save_path = "user://test_world3d_marks_save.json"
	GraphicsSettings.set_preset("high")
	test_validator()
	await test_drop_models()
	await test_screen()
	DirAccess.remove_absolute(UiSettings.path)
	DirAccess.remove_absolute(GameDynasty.save_path)
	print("2.5D marks tests: %d checks, %d failures" % [checks, fails])
	quit(1 if fails > 0 else 0)


func _house(seed_value: int = 7) -> GameDynasty:
	var d := GameDynasty.new_game(seed_value, "Tess", "warrior", "faetouched", "human")
	d.pending_event = {}
	return d


## A place on open ground away from towns: a wilds anchor, offset.
func _wild_point(d: GameDynasty) -> Vector2:
	for a in GameWorldGen.anchors():
		var p := Vector2(float(a["x"]) + 45.5, float(a["z"]) + 45.5)
		if not GameWorldGen.water_at(d.seed_value, floori(p.x), floori(p.y)) and GameTown.in_rect(Rect2i(floori(p.x) - 40, floori(p.y) - 40, 80, 80)).is_empty():
			return p
	return Vector2(0.5, 0.5)


## A drop of each kind (and items of each rarity GameLoot rolls) in a row from `at`, lying until long after now.
func _drops(d: GameDynasty, at: Vector2) -> Array:
	var seen := {}
	var rr := RandomNumberGenerator.new()
	rr.seed = 3
	for i in 4000:
		var iid := GameLoot.roll_item(rr, 8, 60.0)
		seen[GameLoot.rarity_name(iid)] = iid
	var row: Array = [{"kind": "gold", "gold": 85}, {"kind": "potion", "n": 2}, {"kind": "material", "mats": {"iron": 3}},
		{"kind": "essence", "ess": {"keen": 1}}, {"kind": "egg", "species": "wolf", "name": "Pip", "born": "egg"}]
	for r in ["common", "rare", "epic"]:
		if seen.has(r):
			row.append({"kind": "item", "item": seen[r]})
	for i in row.size():
		var p: Dictionary = row[i]
		p["uid"] = i + 1
		p["gid"] = 1
		p["x"] = at.x - 3.5 + float(i % 4) * 1.9
		p["z"] = at.y + 1.0 + float(i / 4) * 1.8
		p["until"] = d.world_seconds + 900.0
		p["sick"] = []
	return row


func test_validator() -> void:
	ok(World3DView.validate().is_empty(), "the 2.5D view's data is sound: %s" % str(World3DView.validate()))
	var dat: Dictionary = World3DView.data().duplicate(true)
	ok(World3DView._validate_drops(dat).is_empty(), "the drops block is sound")
	(dat["drops"]["shapes"] as Dictionary).erase("egg")
	ok(World3DView._validate_drops(dat) == ["world3d.json: drops.shapes has no model for the drop shape 'egg'"], "a drop shape with no model is refused: %s" % str(World3DView._validate_drops(dat)))
	dat = World3DView.data().duplicate(true)
	dat["drops"]["shapes"]["barrel"] = {"r": 0.2}
	ok(str(World3DView._validate_drops(dat)).contains("barrel"), "a model for no drop shape is refused")
	dat = World3DView.data().duplicate(true)
	dat["drops"]["beam"]["alpha"] = 0.0
	dat["drops"]["wood"] = [1, 2]
	ok(World3DView._validate_drops(dat).size() == 2, "a beam that never shows and a colour that is not [r, g, b] are refused: %s" % str(World3DView._validate_drops(dat)))
	dat = World3DView.data().duplicate(true)
	dat.erase("drops")
	ok(not World3DView._validate_drops(dat).is_empty(), "the drops block is wanted")


func test_drop_models() -> void:
	var d := _house()
	var p := _wild_point(d)
	var v: World3DView = World3DView.new()
	v.setup(d)
	root.add_child(v)
	v.sync(p, 16.0, Vector2(1280, 664), 0.0, GameDay.look(d))
	var dd: Dictionary = World3DView.setting("drops")
	var k := float(dd["scale"])
	# each shape alone: a model, standing on the ground at its place, more than a placeholder box
	var heights := {}
	for shape in ["bundle", "coins", "gem", "egg"]:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var faces := World3DView.drop_faces(st, Vector3(2.0, 1.0, 3.0), shape, Color(0.3, 0.6, 1.0))
		ok(faces > 5, "a %s is a model of more than one box: %d faces" % [shape, faces])
		var box := st.commit().get_aabb()
		heights[shape] = box.end.y - 1.0
		ok(box.position.y >= 1.0 - 0.001 and box.position.y <= 1.0 + float(dd["shapes"]["gem"]["hover"]) * k + 0.001, "a %s stands on the ground under it (or hovers just over it): %s" % [shape, str(box)])
		ok(box.get_center().distance_to(Vector3(2.0, box.get_center().y, 3.0)) < 0.2 and box.size.x < 0.9 and box.size.z < 0.9, "a %s is within its tile, round its place: %s" % [shape, str(box)])
	ok(is_equal_approx(float(heights["bundle"]), (float(dd["shapes"]["bundle"]["h"]) + float(dd["shapes"]["bundle"]["lid"])) * k), "a bundle is as tall as its body and lid: %.3f" % float(heights["bundle"]))
	ok(is_equal_approx(float(heights["gem"]), (float(dd["shapes"]["gem"]["hover"]) + float(dd["shapes"]["gem"]["h"]) * 0.85) * k), "a gem hovers: %.3f" % float(heights["gem"]))
	# the markers: a model for each, its rarity's colour on it, a beam over the rare
	var drops := _drops(d, p)
	var list: Array = []
	var want := {}
	var lit := 0
	for dp in drops:
		var shape := GameDrops.shape_of(dp)
		want[shape] = int(want.get(shape, 0)) + 1
		lit += 1 if GameDrops.beams(dp) else 0
		list.append({"kind": "drop", "x": float(dp["x"]), "z": float(dp["z"]), "shape": shape, "color": DropArt.color_of(dp), "beam": GameDrops.beams(dp)})
	ok(want.size() == 4 and lit > 0 and lit < drops.size(), "(drops of every shape, some beaming: %s, %d)" % [str(want), lit])
	v.set_markers(list)
	ok(v.markers.mesh != null and v.markers.get_meta("shapes") == want, "every drop is a model of its shape: %s" % str(v.markers.get_meta("shapes")))
	var spots: Array = v.markers.get_meta("spots")
	var placed := spots.size() == list.size()
	for i in mini(spots.size(), list.size()):
		var x := float(list[i]["x"])
		var z := float(list[i]["z"])
		var lp := v.lv(x, z)
		placed = placed and (spots[i] as Vector3).is_equal_approx(Vector3(lp.x, v.stand_y(x, z), lp.y))
	ok(placed, "each stands where it lies, on the ground: %s" % str(spots))
	var aabb := v.markers.mesh.get_aabb()
	var inside := true
	for s in spots:
		inside = inside and aabb.grow(0.01).has_point(s)
	ok(inside, "the markers' mesh holds them all")
	ok(v.beams.get_parent() == v.markers and v.beams.mesh != null and int(v.markers.get_meta("beams")) == lit, "the rare ones throw a beam: %d of %d" % [int(v.markers.get_meta("beams")), lit])
	var bb := v.beams.mesh.get_aabb()
	ok(bb.size.y >= float(GameDrops.setting("beam_tiles")) - 0.001, "as tall as drops.json's beam: %.2f" % bb.size.y)
	var mat := v.beams.material_override as StandardMaterial3D
	ok(mat != null and mat.shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED and mat.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED, "a beam is light: unshaded and see-through")
	var colors := v.markers.mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR] as PackedColorArray
	var rare := DropArt.color_of({"kind": "essence"})
	var has_rare := false
	for c in colors:
		has_rare = has_rare or c.is_equal_approx(rare)
	ok(has_rare, "a drop wears its rarity's colour")
	# a list without beams, the same list again, and an empty one
	var plain: Array = list.filter(func(m): return not bool(m["beam"]))
	v.set_markers(plain)
	ok(v.beams.mesh == null and int(v.markers.get_meta("beams")) == 0, "no beam when none is rare enough")
	var before := v.markers.mesh
	v.set_markers(plain.duplicate(true))
	ok(v.markers.mesh == before, "the same list builds nothing again")
	v.set_markers([{"kind": "drop", "x": p.x, "z": p.y}])
	ok(v.markers.mesh != null and (v.markers.get_meta("shapes") as Dictionary).is_empty(), "a marker with no shape is still its placeholder box")
	v.set_markers([])
	ok(v.markers.mesh == null and v.beams.mesh == null, "nothing lying, nothing drawn")
	v.queue_free()
	await _frames(1)


func test_screen() -> void:
	GraphicsSettings.set_world_view("25d")
	root.size = Vector2i(1280, 720)
	UiSettings.set_goal(true)
	GoalView.reset()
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
	map.cam = Vector2.ZERO
	map._process(0.016)
	var v: World3DView = map.view3d
	ok(v != null and map.in_3d(), "2.5D is shown")
	var origin := Vector2(0, SandboxScreen.BAR)
	var state := d.rng.state
	# drops
	d.drops = _drops(d, sb.heir_point())
	map._process(0.016)
	var want := {}
	for dp in d.drops:
		want[GameDrops.shape_of(dp)] = int(want.get(GameDrops.shape_of(dp), 0)) + 1
	ok(v.markers.get_meta("shapes", {}) == want, "the screen hands the view each drop in sight with its shape: %s" % str(v.markers.get_meta("shapes", {})))
	ok(v.beams.mesh != null, "and the rare ones' beams")
	map.zoom = 3.0
	map._process(0.016)
	var tags: Array = map.drop_tags_3d()
	var tag_ok: bool = v.px_per_unit >= float(GameDrops.setting("label_min_cell")) and tags.size() == d.drops.size()
	for t in tags:
		var x := float(t["drop"]["x"])
		var z := float(t["drop"]["z"])
		var foot: Vector2 = origin + v.project(x, z, v.stand_y(x, z))
		tag_ok = tag_ok and (t["at"] as Vector2).x == foot.x and (t["at"] as Vector2).y > foot.y
	ok(tag_ok, "zoomed in, each drop's rarity word is under it: %d" % tags.size())
	map.zoom = 0.5
	map._process(0.016)
	ok(map.drop_tags_3d().is_empty(), "zoomed out, no words, as from above")
	map.zoom = 1.0
	d.drops = []
	map._process(0.016)
	ok(v.markers.mesh == null, "taken up, gone")
	# signposts
	var post: Dictionary = {}
	for pp in GameRoads.posts(d):
		if str(pp["kind"]) != "gate" and post.is_empty():
			post = pp
	ok(not post.is_empty(), "(a signpost)")
	var pos := Vector2(float(post["x"]) + 0.5, float(post["z"]) + 0.5)
	sb.heir = Vector2i(int(post["x"]) + 1, int(post["z"]) + 2)
	map._process(0.016)
	var st: Array = map.signpost_tags_3d()
	var near := RoadsideArt.tags_near(d, sb.heir_point())
	ok(not st.is_empty() and st.size() == near.size(), "by a signpost its name tag shows over 2.5D: %d" % st.size())
	var post_h := float(World3DView.setting("decor")["standing"]["signpost"])
	var placed := false
	for t in st:
		if t["post"] == post:
			var top: Vector2 = origin + v.project(pos.x, pos.y, v.stand_y(pos.x, pos.y) + post_h)
			var foot: Vector2 = origin + v.project(pos.x, pos.y, v.stand_y(pos.x, pos.y))
			placed = (t["at"] as Vector2).distance_to(top - Vector2(0, 2.0)) < 0.01 and (t["at"] as Vector2).y < foot.y and is_equal_approx(float(t["alpha"]), float(near[st.find(t)]["alpha"]))
	ok(placed, "over the top of its post, fading as from above")
	sb.heir_y = GameBuild.SURFACE - 1
	ok(sb.storey() > 0 and map.signpost_tags_3d().is_empty(), "upstairs no tag, as from above")
	sb.heir_y = GameBuild.SURFACE
	sb.heir = Vector2i(int(post["x"]) + 12, int(post["z"]) + 12)
	map._process(0.016)
	var far_ok := true
	for t in map.signpost_tags_3d():
		far_ok = far_ok and t["post"] != post
	ok(far_ok, "out of tag_range, no tag")
	# the goal
	sb.heir = Vector2i(floori(p.x), floori(p.y))
	GoalView.update(d, sb)
	var tile := GoalView.world_tile(d)
	ok(tile != GameGoal.NONE, "(a goal with a tile: %s)" % str(GoalView.current().get("label", "")))
	sb.heir = tile + Vector2i(3, 2)
	map._process(0.016)
	tile = GoalView.world_tile(d)
	var gm: Dictionary = map.goal_mark_3d()
	var gp: Vector2 = origin + v.project(float(tile.x) + 0.5, float(tile.y) + 0.5, v.stand_y(float(tile.x) + 0.5, float(tile.y) + 0.5))
	ok(not gm.is_empty() and gm["tile"] == tile and (gm["p"] as Vector2).distance_to(gp) < 0.01, "the goal's tile is projected onto 2.5D: %s" % str(gm))
	ok(not gm.is_empty() and bool(gm["mark"]["inside"]) and gm["mark"]["at"] == gm["p"], "near it, the marker stands over the tile")
	sb.heir = tile + Vector2i(-80, 0)   # the goal far to the east: lower right on the screen
	map._process(0.016)
	gm = map.goal_mark_3d()
	var rect := GoalView.world_rect(map.overlay, origin, Vector2(map.size.x, map.size.y - SandboxScreen.BAR))
	ok(not gm.is_empty() and not bool(gm["mark"]["inside"]), "far off, an arrow at the edge")
	if not gm.is_empty() and not bool(gm["mark"]["inside"]):
		var at: Vector2 = gm["mark"]["at"]
		var dir: Vector2 = gm["mark"]["dir"]
		var edge := absf(at.x - rect.position.x) < 0.5 or absf(at.x - rect.end.x) < 0.5 or absf(at.y - rect.position.y) < 0.5 or absf(at.y - rect.end.y) < 0.5
		ok(edge, "on the edge of the room the panes leave: %s in %s" % [str(at), str(rect)])
		ok(dir.x > 0.0 and dir.y > 0.0 and dir.dot(((gm["p"] as Vector2) - rect.get_center()).normalized()) > 0.999, "pointing the way the view shows it (east is lower right): %s" % str(dir))
	map.overlay.queue_redraw()
	await _frames(2)
	GameTravel.set_pin_point(d, tile.x + 40, tile.y, "Here")
	ok(GameTravel.has_pin(d) and map.goal_mark_3d().is_empty(), "a map pin wins, as from above")
	GameTravel.clear_pin(d)
	ok(not map.goal_mark_3d().is_empty(), "cleared, the arrow is back")
	# indoors: none of it
	var forge := "world/hearthmere/forge"
	sb.heir = Vector2i(int(GameSpaces.space(forge)["door"]["x"]), int(GameSpaces.space(forge)["door"]["z"]))
	var r := sb.use()
	ok(r["ok"] and sb.space == forge, "into the forge: %s" % r["text"])
	map._process(0.016)
	ok(map.goal_mark_3d().is_empty() and map.signpost_tags_3d().is_empty() and map.drop_tags_3d().is_empty() and not v.markers.visible, "indoors no goal arrow, tags or drops over the room")
	map.overlay.queue_redraw()
	await _frames(2)
	ok(d.rng.state == state, "the marks draw none of the dynasty's dice")
	GraphicsSettings.set_world_view("top")
	app.queue_free()
	await _frames(2)
