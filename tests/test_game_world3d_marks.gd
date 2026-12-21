## The 2.5D view's marks on the open world (ui/play/world3d_view.gd's drops, the sandbox screen's 2.5D overlay; data/art/world3d.json
## `drops`): loot on the ground is a small model by its shape (a chest-like bundle, coins, a gem, an egg) in its rarity's colour, with a
## beam over the rare, standing at its place on the ground, bobbing and blinking in its last seconds by the view from above's rule and
## clock (drop_art.gd; none with reduced motion), the beams pulsing and the gems glinting as from above; each drop's rarity word, the signposts' name tags and the goal's arrow are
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
	await test_drop_motion()
	await test_drop_pulse()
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
	dat = World3DView.data().duplicate(true)
	dat["drops"].erase("glint")
	ok(World3DView._validate_drops(dat) == ["world3d.json: drops.glint is missing"], "a gem's glint is wanted: %s" % str(World3DView._validate_drops(dat)))
	dat["drops"]["glint"] = {"size": 0.1, "width": 0.5, "at": 0.5, "toward": 0.1, "alpha": 0.8}
	ok(not World3DView._validate_drops(dat).is_empty(), "a glint thicker than it is long is refused")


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
	var shown := v.drop_count == list.size()
	for i in v.drop_count:
		shown = shown and v.drop_nodes[i].visible and v.drop_nodes[i].mesh != null and v.drop_nodes[i].get_parent() == v.markers
	ok(shown and v.markers.get_meta("shapes") == want, "every drop is a model of its shape, a node of its own: %s, %d" % [str(v.markers.get_meta("shapes")), v.drop_count])
	ok(v.markers.mesh == null, "(and no placeholder box among them)")
	var spots: Array = v.markers.get_meta("spots")
	var placed := spots.size() == list.size()
	for i in mini(spots.size(), list.size()):
		var x := float(list[i]["x"])
		var z := float(list[i]["z"])
		var lp := v.lv(x, z)
		placed = placed and (spots[i] as Vector3).is_equal_approx(Vector3(lp.x, v.stand_y(x, z), lp.y))
	ok(placed, "each stands where it lies, on the ground: %s" % str(spots))
	var inside := true
	for i in mini(spots.size(), v.drop_count):
		var n := v.drop_nodes[i]
		var aabb := n.mesh.get_aabb()
		inside = inside and n.position.is_equal_approx(spots[i]) and aabb.position.y >= -0.001 and aabb.size.x < 0.9 and aabb.size.z < 0.9 and aabb.grow(0.01).has_point(Vector3(0, aabb.position.y, 0))
	ok(inside, "each drop's node stands at its foot, its model round it")
	ok(v.beams.get_parent() == v.markers and v.beams.mesh != null and int(v.markers.get_meta("beams")) == lit, "the rare ones throw a beam: %d of %d" % [int(v.markers.get_meta("beams")), lit])
	var bb := v.beams.mesh.get_aabb()
	ok(bb.size.y >= float(GameDrops.setting("beam_tiles")) - 0.001, "as tall as drops.json's beam: %.2f" % bb.size.y)
	var mat := v.beams.material_override as StandardMaterial3D
	ok(mat != null and mat.shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED and mat.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED, "a beam is light: unshaded and see-through")
	var rare := DropArt.color_of({"kind": "essence"})
	var has_rare := false
	for i in v.drop_count:
		for c in v.drop_nodes[i].mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR] as PackedColorArray:
			has_rare = has_rare or c.is_equal_approx(rare)
	ok(has_rare, "a drop wears its rarity's colour")
	var meshes := {}
	for i in v.drop_count:
		meshes[v.drop_nodes[i].mesh] = true
	var looks := {}
	for m in list:
		looks["%s|%s" % [m["shape"], (m["color"] as Color).to_html()]] = true
	ok(meshes.size() == looks.size() and meshes.size() < v.drop_count, "drops that look alike share one model: %d models for %d drops" % [meshes.size(), v.drop_count])
	# a list without beams, the same list again, and an empty one
	var plain: Array = list.filter(func(m): return not bool(m["beam"]))
	v.set_markers(plain)
	ok(v.beams.mesh == null and int(v.markers.get_meta("beams")) == 0, "no beam when none is rare enough")
	var kept := v.drop_nodes.size()
	ok(v.drop_count == plain.size() and kept == list.size() and not v.drop_nodes[kept - 1].visible, "fewer drops: the nodes are kept, those not wanted hidden (%d shown of %d)" % [v.drop_count, kept])
	var before := v.drop_nodes[0].mesh
	var before_key: String = v._marker_key
	v.set_markers(plain.duplicate(true))
	ok(v.drop_nodes[0].mesh == before and v._marker_key == before_key and v.drop_nodes.size() == kept, "the same list builds nothing again")
	v.set_markers([{"kind": "drop", "x": p.x, "z": p.y}])
	ok(v.markers.mesh != null and (v.markers.get_meta("shapes") as Dictionary).is_empty() and v.drop_count == 0, "a marker with no shape is still its placeholder box")
	v.set_markers([])
	var hidden := true
	for n in v.drop_nodes:
		hidden = hidden and not n.visible
	ok(v.markers.mesh == null and v.beams.mesh == null and v.drop_count == 0 and hidden, "nothing lying, nothing drawn")
	v.queue_free()
	await _frames(1)


## The beam's alpha and the gem's glint of the view from above (drop_art.gd's _beam and _gem), written out here, not taken from DropArt:
## 0.5 + 0.18 * sin(seconds * 2.4) for the beam (steady 0.5 with reduced motion), and 0.5 + 0.5 * sin(seconds * 3.0) (whole, 1.0, with it).
func _beam_2d(seconds: float, live: bool) -> float:
	return 0.5 + (0.18 * sin(seconds * 2.4) if live else 0.0)


func _glint_2d(seconds: float, live: bool) -> float:
	return 0.5 + (0.5 * sin(seconds * 3.0) if live else 0.5)


## The bob of the view from above (drop_art.gd's paint): a drop `uid` is drawn sin((seconds * bob_hz + (uid % 7) * 0.37) * TAU) *
## bob_tiles of a tile down the screen, so up by the negative of it; written out here, not taken from DropArt, so the check is the rule.
func _bob_2d(uid: int, seconds: float) -> float:
	return -sin((seconds * float(GameDrops.setting("bob_hz")) + float(uid % 7) * 0.37) * TAU) * float(GameDrops.setting("bob_tiles"))


## And its blink: in the last fade_seconds, at 0.45 for the even quarter seconds.
func _blink_2d(left: float, seconds: float) -> float:
	return 0.45 if left < float(GameDrops.setting("fade_seconds")) and int(seconds * 4.0) % 2 == 0 else 1.0


## Each drop's model bobs and, in its last seconds, blinks, by the view from above's rule and clock, in proportion to the models; with
## reduced motion neither; moving them makes nothing.
func test_drop_motion() -> void:
	var d := _house()
	var p := _wild_point(d)
	var v: World3DView = World3DView.new()
	v.setup(d)
	root.add_child(v)
	v.sync(p, 16.0, Vector2(1280, 664), 0.0, GameDay.look(d))
	var k := float(World3DView.setting("drops")["scale"])
	var fade := float(GameDrops.setting("fade_seconds"))
	var now := 1000.0
	var list: Array = []
	for i in 7:   # every step of the bob; the last two near their end
		var x := p.x - 3.5 + float(i)
		list.append({"kind": "drop", "x": x, "z": p.y + 1.0, "shape": ["bundle", "coins", "gem", "egg"][i % 4], "color": Color(0.3, 0.6, 1.0), "beam": i == 2,
			"uid": 10 + i, "until": now + (fade * 0.5 if i == 5 else 2.0 if i == 6 else 600.0)})
	v.set_markers(list)
	ok(v.drop_count == 7, "(seven drops: %d)" % v.drop_count)
	var base: Array = []
	for i in v.drop_count:
		base.append(v.drop_nodes[i].position)
	var beam_before := v.beams.mesh
	UiSettings.set_access("reduced_motion", false)
	v.sync(p, 16.0, Vector2(1280, 664), 0.0, GameDay.look(d))   # (the setting is read once a frame, at the sync)
	var bob_ok := true
	var blink_ok := true
	var top := 0.0
	var low := 1.0
	var steps := {}
	var kids := v.markers.get_child_count()
	for step in 60:
		var t := 3.0 + float(step) * 0.05
		v.animate_drops(t, now)
		for i in v.drop_count:
			var n := v.drop_nodes[i]
			var want := (_bob_2d(int(list[i]["uid"]), t) + float(GameDrops.setting("bob_tiles"))) * k
			bob_ok = bob_ok and is_equal_approx(n.position.y - float(base[i].y), want) and n.position.x == base[i].x and n.position.z == base[i].z
			top = maxf(top, n.position.y - float(base[i].y))
			low = minf(low, n.position.y - float(base[i].y))
			steps[snappedf(n.position.y - float(base[i].y), 0.0001)] = true
			var mat := n.material_override as StandardMaterial3D
			var a := _blink_2d(float(list[i]["until"]) - now, t)
			blink_ok = blink_ok and mat != null and is_equal_approx(mat.albedo_color.a, a) and (mat.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED) == (a < 1.0)
	ok(bob_ok, "each drop bobs as from above: up by the view from above's bob (in tiles) over a rest of bob_tiles, times drops.scale, at its place")
	ok(absf(top - 2.0 * float(GameDrops.setting("bob_tiles")) * k) < 0.002 and low > -0.0001 and low < 0.002, "from the ground (never into it) to twice drops.json's bob_tiles, times the models' scale: %.4f to %.4f" % [low, top])
	ok(steps.size() > 20, "each out of step with the next: %d heights seen" % steps.size())
	ok(blink_ok, "in its last fade_seconds a drop blinks as from above (DropArt.BLINK_ALPHA on the even quarter seconds), the rest never")
	ok(v.markers.get_child_count() == kids and v.beams.mesh == beam_before, "moving them makes nothing and leaves the beams still")
	# at chosen times: the half-way drop dims at 3.0 s, is whole at 3.3 s; one with plenty of time is whole at both
	v.animate_drops(3.0, now)
	ok((v.drop_nodes[5].material_override as StandardMaterial3D).albedo_color.a < 1.0 and (v.drop_nodes[0].material_override as StandardMaterial3D).albedo_color.a == 1.0, "at 3.0 s the going drop is dim, the others whole")
	v.animate_drops(3.3, now)
	ok((v.drop_nodes[5].material_override as StandardMaterial3D).albedo_color.a == 1.0, "at 3.3 s it is whole again")
	v.animate_drops(3.0, now - fade)   # earlier on the world clock, it was not yet going
	ok((v.drop_nodes[5].material_override as StandardMaterial3D).albedo_color.a == 1.0, "before its last fade_seconds it never blinks")
	# the bob's high and low (a half beat apart), as the screenshots show
	var hz := float(GameDrops.setting("bob_hz"))
	var t_hi := (0.75 - float(10 % 7) * 0.37) / hz + 10.0 / hz   # the first drop at the top of its bob
	v.animate_drops(t_hi, now)
	var hi := v.drop_nodes[0].position.y - float(base[0].y)
	v.animate_drops(t_hi + 0.5 / hz, now)
	var lo := v.drop_nodes[0].position.y - float(base[0].y)
	ok(absf(hi - 2.0 * float(GameDrops.setting("bob_tiles")) * k) < 0.0001 and absf(lo) < 0.0001, "half a beat apart, high and low (on the ground): %.4f, %.4f" % [hi, lo])
	# reduced motion: still and whole, as from above
	UiSettings.set_access("reduced_motion", true)
	v.sync(p, 16.0, Vector2(1280, 664), 0.0, GameDay.look(d))
	v.animate_drops(3.0, now)
	var still := true
	for i in v.drop_count:
		still = still and v.drop_nodes[i].position == base[i] and (v.drop_nodes[i].material_override as StandardMaterial3D).albedo_color.a == 1.0
	ok(still and not v.motion and DropArt.lift(10, 3.1, DropArt.motion_on()) == 0.0, "with reduced motion nothing bobs or blinks")
	UiSettings.set_access("reduced_motion", false)
	v.sync(p, 16.0, Vector2(1280, 664), 0.0, GameDay.look(d))
	# the same list again keeps the nodes where they are; a new list puts them back at their feet
	v.animate_drops(3.1, now)
	v.set_markers(list.duplicate(true))
	ok(v.drop_nodes[0].position != base[0], "the same list again leaves them as they move")
	list.pop_back()
	v.set_markers(list)
	ok(v.drop_count == 6 and v.drop_nodes[0].position == base[0] and v.drop_nodes[0].material_override == v._mat_plain, "a new list stands them at their feet, whole")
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
	d.drops[1]["until"] = d.world_seconds + float(GameDrops.setting("fade_seconds")) * 0.5   # one about to go
	map._process(0.016)
	var handed := v.drop_count == d.drops.size()
	for dp in d.drops:
		handed = handed and v._drop_until.has(float(dp["until"])) and v._drop_uid.has(int(dp["uid"]))
	ok(handed, "and each one's uid and when it goes, for its bob and blink")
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
	UiSettings.set_access("reduced_motion", false)
	map._process(0.016)
	var blinks := true
	for t in [3.0, 3.3]:
		for tg in map.drop_tags_3d(t):
			blinks = blinks and is_equal_approx(float(tg["alpha"]), _blink_2d(float(tg["drop"]["until"]) - d.world_seconds, t))
	var dims: Array = map.drop_tags_3d(3.0).filter(func(tg): return float(tg["alpha"]) < 1.0)
	ok(blinks and dims.size() == 1 and int(dims[0]["drop"]["uid"]) == int(d.drops[1]["uid"]), "the word of one about to go blinks with it, as from above")
	UiSettings.set_access("reduced_motion", true)
	map._process(0.016)
	ok(map.drop_tags_3d(3.0).all(func(tg): return float(tg["alpha"]) == 1.0), "with reduced motion it does not")
	UiSettings.set_access("reduced_motion", false)
	map._process(0.016)
	map.zoom = 0.5
	map._process(0.016)
	ok(map.drop_tags_3d().is_empty(), "zoomed out, no words, as from above")
	map.zoom = 1.0
	d.drops = []
	map._process(0.016)
	ok(v.markers.mesh == null and v.drop_count == 0, "taken up, gone")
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


## The beams pulse and the gems glint as from above: the beam's material is dimmed and brightened by the view from above's pulse over
## its steady alpha, a gem's glint (one on each gem, none on the rest) opens and closes by its glint, in proportion to drops.json's
## glint size and the models' scale, and with reduced motion the beam is steady and the glint whole; nothing is made while it moves.
func test_drop_pulse() -> void:
	var d := _house()
	var p := _wild_point(d)
	var v: World3DView = World3DView.new()
	v.setup(d)
	root.add_child(v)
	UiSettings.set_access("reduced_motion", false)
	v.sync(p, 16.0, Vector2(1280, 664), 0.0, GameDay.look(d))
	var k := float(World3DView.setting("drops")["scale"])
	var gl: Dictionary = World3DView.setting("drops")["glint"]
	var list: Array = []
	for i in 7:
		list.append({"kind": "drop", "x": p.x - 3.5 + float(i), "z": p.y + 1.0, "shape": ["bundle", "coins", "gem", "egg"][i % 4], "color": Color(0.3, 0.6, 1.0), "beam": i == 2,
			"uid": 10 + i, "until": 5000.0})
	v.set_markers(list)
	var gems := 0
	var strays := 0
	for i in v.drop_count:
		var g := v.drop_nodes[i].get_node_or_null("Glint") as MeshInstance3D
		if str(list[i]["shape"]) == "gem":
			gems += 1
			if g == null or not g.visible or g.get_parent() != v.drop_nodes[i] or g.mesh == null:
				strays += 1
		elif g != null and g.visible:
			strays += 1
	ok(gems == 2 and strays == 0, "each gem has a glint on its node and nothing else has: %d gems, %d wrong" % [gems, strays])
	var gem: MeshInstance3D = v.drop_nodes[2]
	var g0 := gem.get_node("Glint") as MeshInstance3D
	ok(g0.position.y > gem.mesh.get_aabb().position.y and g0.position.y < gem.mesh.get_aabb().end.y and (g0.position.dot(v.view_basis.z) > 0.0), "the glint sits in the gem's height, in front of it from the camera: %s" % str(g0.position))
	var size_ok := true
	var beam_ok := true
	var seen := {}
	var kids := gem.get_child_count()
	var beam_before := v.beams.mesh
	var mat := v.beams.material_override as StandardMaterial3D
	var steady := float(GameDrops.setting("beam_alpha"))
	for step in 80:
		var t := 1.0 + float(step) * 0.1
		v.animate_drops(t, 0.0)
		var want := _glint_2d(t, true) * float(gl["size"]) * k
		size_ok = size_ok and is_equal_approx(g0.scale.x, want) and g0.scale.x == g0.scale.y and g0.scale.y == g0.scale.z
		beam_ok = beam_ok and is_equal_approx(mat.albedo_color.a * steady, _beam_2d(t, true))
		seen[snappedf(g0.scale.x, 0.0001)] = true
	ok(size_ok, "the glint opens and closes as from above (0.5 + 0.5 * sin(3 t)), up to size times drops.scale")
	ok(beam_ok, "the beam's brightness pulses as from above: its alpha over the steady one follows 0.5 + 0.18 * sin(2.4 t)")
	ok(seen.size() > 20 and v.beams.mesh == beam_before and gem.get_child_count() == kids, "it moves, and moving makes nothing")
	# reduced motion: the beam steady and the glint whole, as from above
	UiSettings.set_access("reduced_motion", true)
	v.sync(p, 16.0, Vector2(1280, 664), 0.0, GameDay.look(d))
	v.animate_drops(1.7, 0.0)
	ok(is_equal_approx(g0.scale.x, float(gl["size"]) * k) and mat.albedo_color.a == 1.0 and _glint_2d(1.7, false) == 1.0 and _beam_2d(1.7, false) == steady,
		"with reduced motion the glint is whole and the beam steady: %.4f, %.3f" % [g0.scale.x, mat.albedo_color.a])
	# the shared maths
	ok(DropArt.beam_alpha(2.0, true) == _beam_2d(2.0, true) and DropArt.glint(2.0, true) == _glint_2d(2.0, true) and DropArt.beam_pulse(2.0, false) == 1.0, "DropArt's pulse and glint are the view from above's")
	# a gem's node reused for another shape shows no glint, and for a gem again shows it
	UiSettings.set_access("reduced_motion", false)
	v.sync(p, 16.0, Vector2(1280, 664), 0.0, GameDay.look(d))
	var other := list.duplicate(true)
	other[2]["shape"] = "egg"
	v.set_markers(other)
	ok(not (v.drop_nodes[2].get_node("Glint") as MeshInstance3D).visible, "a node that was a gem and is an egg now has no glint")
	v.set_markers(list)
	ok((v.drop_nodes[2].get_node("Glint") as MeshInstance3D).visible and v.drop_nodes[2].get_child_count() == 1, "and a gem again has the one it had")
	v.queue_free()
	await _frames(1)
