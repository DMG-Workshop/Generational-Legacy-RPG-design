## The 2.5D view of the open world, batch 2 (ui/play/world3d_view.gd, data/art/world3d.json): what stands on the ground, with its
## art. Every town building is a body its own size (GameTown) at its tiles with a roof over it; its roof thins and lifts by the heir's
## distance (GameReveal.alpha) over the inside, and the people at home show inside it (lying down by night); the town walls, towers and
## gate lintels stand where GameWalls says, with the leaves across a passage only while the gates are shut, and a piece between the
## camera and the heir is stippled away; the family's built pieces stand on the ground and on every storey at their heights, are built
## again after a place, a take-down or damage, and their storeys and roof lift as the town's do; a storey shown dims the ground and
## picks that storey's cells; a click on a building's or wall's face picks it, not the ground behind; the screen stays in 2.5D upstairs
## and while building; nothing touches the dynasty. The headless renderer builds nodes and meshes, so this checks structure and maths,
## not pixels (the screenshot tool's `world_25d_*` shots are for looking at).
## Run: godot --headless --path . -s res://tests/test_game_world3d_build.gd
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
	UiSettings.path = "user://test_world3d_build.cfg"
	DirAccess.remove_absolute(UiSettings.path)
	GameDynasty.save_path = "user://test_world3d_build_save.json"
	ok(World3DView.validate().is_empty(), "the 2.5D view's data is sound: %s" % str(World3DView.validate()))
	ok(BuildingArt.validate().is_empty(), "and the buildings' art: %s" % str(BuildingArt.validate()))
	test_layout()
	await test_buildings()
	await test_reveal()
	await test_walls()
	await test_pieces()
	await test_levels()
	await test_pick_faces()
	await test_untouched()
	await test_screen()
	DirAccess.remove_absolute(UiSettings.path)
	DirAccess.remove_absolute(GameDynasty.save_path)
	print("2.5D world view, batch 2 tests: %d checks, %d failures" % [checks, fails])
	quit(1 if fails > 0 else 0)


func _house(seed_value: int = 7) -> GameDynasty:
	var d := GameDynasty.new_game(seed_value, "Tess", "warrior", "faetouched", "human")
	d.pending_event = {}
	return d


func _view(d: GameDynasty, target: Vector2, area := Vector2(1280, 664)) -> World3DView:
	var v: World3DView = World3DView.new()
	v.setup(d)
	root.add_child(v)
	v.set_heir(target.x, target.y)
	v.sync(target, 16.0, area, 0.0, GameDay.look(d))
	return v


func _midnight(d: GameDynasty) -> void:
	d.world_seconds = float(GameDay.setting("day_seconds")) * fposmod(0.0 - float(GameDay.setting("start_phase")), 1.0)


func _noon(d: GameDynasty) -> void:
	d.world_seconds = float(GameDay.setting("day_seconds")) * fposmod(0.5 - float(GameDay.setting("start_phase")), 1.0)


## BuildingArt's layout is the one its picture is drawn from: the front the 3D view cuts lines up with the pixels.
func test_layout() -> void:
	var lay := BuildingArt.layout("forge", 0, 7, 5, 1.0)
	var img := BuildingArt.image("forge", 0, 7, 5, 1.0)
	ok(int(lay["wall_top"]) == int(lay["roof_end"]) + 2 and int(lay["dy"]) + int(lay["dh"]) == 5 * 16 - 2, "the layout: the wall under the eave, the door to the foot")
	var glow := Color.html(str(BuildingArt.data()["colors"]["glow"]))
	var at: Color = img.get_pixel(int(lay["dcx"]) - int(lay["dw"]) / 2 + 2, int(lay["dy"]) + 2)
	ok(at.is_equal_approx(glow), "the forge's glowing door is where the layout says (%s)" % at)
	var wins: Array = BuildingArt.layout("house", 1, 7, 5, 1.0)["windows"]
	var himg := BuildingArt.image("house", 1, 7, 5, 1.0)
	var glass := Color.html(str(BuildingArt.data()["colors"]["glass"]))
	ok(not wins.is_empty() and himg.get_pixel((wins[0] as Rect2i).position.x, (wins[0] as Rect2i).position.y).is_equal_approx(glass), "and the windows are where it says")


## Every town building: a body its real size at its tiles (the walls' box), a roof over it a little wider, its front cut from its
## picture, made of one material, its look kept and shared.
func test_buildings() -> void:
	var d := _house()
	var v: World3DView = World3DView.new()
	v.setup(d)
	var bad_body := 0
	var bad_roof := 0
	var bad_front := 0
	var n := 0
	var o := float(World3DView.setting("buildings")["roof_overhang"])
	for b in GameTown.all():
		n += 1
		var bm := v.building_meshes(b)
		var walls: ArrayMesh = bm["walls"]
		var box := walls.get_aabb() if walls != null else AABB()
		var x0 := float(int(b["x"]))
		var z0 := float(int(b["z"]))
		var w := float(int(b["w"]))
		var h := float(int(b["h"]))
		var base := float(bm["base"])
		if str(b["kind"]) == "board":
			if walls == null or absf(box.position.x - x0) > 0.01 or absf(box.size.x - w) > 0.01 or bm["roof"] != null:
				bad_body += 1
			continue
		if walls == null or absf(box.position.x - x0) > 0.01 or absf(box.position.z - z0) > 0.01 or absf(box.size.x - w) > 0.01 or absf(box.size.z - h) > 0.8:
			bad_body += 1   # (the awning stands out of the front, so the depth may be a little more)
		elif absf(box.position.y - base) > 0.01 or float(bm["top"]) - base < 2.0:
			bad_body += 1   # on its ground, taller than a person
		var roof: ArrayMesh = bm["roof"]
		var rb := roof.get_aabb() if roof != null else AABB()
		if roof == null or rb.position.x > x0 - o + 0.01 or rb.end.x < x0 + w + o - 0.01 or rb.position.z > z0 - o + 0.01 or rb.end.z < z0 + h + o - 0.01 or rb.end.y <= float(bm["top"]):
			bad_roof += 1
		if bm["cut"] == null or not (bm["look"]["inside"] is Rect2):
			bad_front += 1
	ok(n > 40, "the towns have their buildings (%d)" % n)
	ok(bad_body == 0, "every building is a body its own size at its tiles, standing on its ground (%d wrong)" % bad_body)
	ok(bad_roof == 0, "every building has a roof over its body and past its walls (%d wrong)" % bad_roof)
	ok(bad_front == 0, "and an inside to show when the roof is off (%d wrong)" % bad_front)
	var forge: Dictionary = {}
	var temple: Dictionary = {}
	for b in GameTown.buildings("hearthmere"):
		if str(b["kind"]) == "forge":
			forge = b
		if str(b["kind"]) == "temple":
			temple = b
	ok(not forge.is_empty() and not temple.is_empty(), "the home town has a forge and a temple")
	var fm := v.building_meshes(forge)
	ok(int(fm["glows"]) >= 1 and fm["glow"] != null, "the forge's door glows (and its windows)")
	var tm := v.building_meshes(temple)
	ok((tm["roof"] as ArrayMesh).get_aabb().end.y > float(tm["ridge"]) + 0.5, "the temple's cross stands over its ridge")
	var look := World3DView.building_look(forge)
	ok(World3DView.building_look(forge) == look, "a look is made once and kept")
	var fh := World3DView.wall_height(look, "forge")
	var crop: Rect2i = look["px"]["crop"]
	ok(is_equal_approx(fh, float(crop.size.y) / 16.0 * float(World3DView.setting("buildings")["wall_scale"])), "the walls are as tall as the picture's wall (%.2f tiles)" % fh)
	# in a view: the buildings of the chunks it shows, a holder each with at most four MeshInstances of shared materials
	var a := GameWorldGen.anchor("hearthmere")
	var vv := _view(d, Vector2(float(a["x"]) + 0.5, float(a["z"]) + 0.5))
	var want := 0
	var n2 := int(World3DView.setting("chunk"))
	for b in GameTown.buildings("hearthmere"):
		if vv.chunks.has(World3DView.chunk_of(int(b["x"]), int(b["z"]))):
			want += 1
			if not vv.buildings.has(str(b["id"])):
				ok(false, "%s is in the view" % b["id"])
	ok(want > 10 and vv.buildings.size() >= want, "the view holds every building of the chunks it shows (%d)" % want)
	var parts := 0
	for id in vv.buildings:
		parts = maxi(parts, (vv.buildings[id]["holder"] as Node3D).get_child_count())
	ok(parts <= 4, "a building is at most four meshes (%d)" % parts)
	var mats := {}
	for id in vv.buildings:
		var w: MeshInstance3D = vv.buildings[id]["walls"]
		if w != null:
			mats[w.material_override] = true
	ok(mats.size() < vv.buildings.size(), "buildings of one look share a material (%d materials, %d buildings)" % [mats.size(), vv.buildings.size()])
	var per_chunk := 0
	for c in vv.chunks:
		per_chunk = maxi(per_chunk, (vv.chunks[c] as Node3D).get_child_count())
	ok(per_chunk <= 6 + 12, "a chunk is a few meshes and its buildings (%d children at most)" % per_chunk)
	ok(n2 > 0, "(chunks of %d tiles)" % n2)
	v.free()
	vv.queue_free()
	await _frames(1)


## The roof thins and lifts with the heir's distance, as the view from above thins it; the inside shows when it is off.
func test_reveal() -> void:
	var d := _house()
	var b: Dictionary = {}
	for x in GameTown.buildings("hearthmere"):
		if str(x["kind"]) == "house" and b.is_empty():
			b = x
	var door: Vector2i = b["door"]
	var near := float(GameReveal.setting("near"))
	var far := float(GameReveal.setting("far"))
	var v := _view(d, Vector2(door) + Vector2(0.5, 0.5) + Vector2(0, far + 6.0))
	var rec: Dictionary = v.buildings.get(str(b["id"]), {})
	ok(not rec.is_empty(), "the house is in the view")
	if rec.is_empty():
		v.queue_free()
		return
	var roof: MeshInstance3D = rec["roof"]
	ok(roof.visible and is_zero_approx(roof.transparency) and is_zero_approx(roof.position.y) and not (rec["cut"] as Node3D).visible, "far off the roof is whole and the inside hidden")
	# half way
	var mid := Vector2(door) + Vector2(0.5, 0.5) + Vector2(0, (near + far) * 0.5)
	v.set_heir(mid.x, mid.y)
	v.sync(mid, 16.0, v.area, 0.0, GameDay.look(d))
	var a := v.building_alpha(b, mid)
	ok(a > 0.0 and a < 1.0, "between near and far the roof is part there (%.2f)" % a)
	ok(is_equal_approx(roof.transparency, 1.0 - a) and roof.position.y > 0.0 and (rec["cut"] as Node3D).visible, "so it thins and rises, and the inside shows under it")
	ok(is_equal_approx(a, GameReveal.alpha(GameReveal.distance_to(Rect2i(int(b["x"]), int(b["z"]), int(b["w"]), int(b["h"])), mid.x, mid.y))), "as GameReveal.alpha says")
	var lifted := roof.position.y
	# at the door
	var at := Vector2(door) + Vector2(0.5, 0.5)
	v.set_heir(at.x, at.y)
	v.sync(at, 16.0, v.area, 0.0, GameDay.look(d))
	ok(not roof.visible and not (rec["walls"] as Node3D).visible and (rec["cut"] as Node3D).visible, "at the door the roof and walls are gone and the inside shows: %s %s" % [roof.visible, rec["alpha"]])
	ok(lifted < float(World3DView.setting("buildings")["lift_tiles"]), "(it was still rising half way)")
	# and back
	v.set_heir(mid.x, mid.y + far + 10.0)
	v.sync(Vector2(mid.x, mid.y + far + 10.0), 16.0, v.area, 0.0, GameDay.look(d))
	ok(roof.visible and is_zero_approx(roof.transparency) and not (rec["cut"] as Node3D).visible, "walking away puts it back")
	v.queue_free()
	await _frames(1)


## The walls, towers and gates where GameWalls puts them: a wall three tiles tall, a tower four, a lintel over each passage at the
## arch's height so a walker passes under; the leaves only while the gates are shut; a piece between the camera and the heir stippled.
func test_walls() -> void:
	var d := _house()
	var gate: Dictionary = GameWalls.gates("hearthmere")[0]
	var centre: Vector2i = gate["centre"]
	_noon(d)
	var v := _view(d, Vector2(gate["inner"]) + Vector2(0.5, 0.5))
	var bad := 0
	var seen := {"wall": 0, "tower": 0, "jamb": 0, "gate": 0}
	var lh := float(WallArt.data()["lintel_height"])
	for p in GameWalls.pieces_in(v.visible_tiles):
		var x := int(p["x"])
		var z := int(p["z"])
		if not v.chunks.has(World3DView.chunk_of(x, z)):
			continue
		var k := str(p["k"])
		seen[k] = int(seen[k]) + 1
		var base := float(World3DView.column(d.seed_value, x, z)["top"])
		var sol: Array = v.solids_at(x, z)
		if sol.size() != 1:
			bad += 1
			continue
		var s: Vector3 = sol[0]
		if k == "gate":
			if not is_equal_approx(s.x, base + lh) or not is_equal_approx(s.y, base + lh + WallArt.tiles_tall("arch")):
				bad += 1   # the lintel, over the passage
		elif not is_equal_approx(s.x, base) or not is_equal_approx(s.y, base + WallArt.tiles_tall(k)):
			bad += 1
	for k in seen:
		ok(int(seen[k]) > 0, "pieces of %s in the view (%d)" % [k, int(seen[k])])
	ok(bad == 0, "every piece of the wall stands where GameWalls says, at its height; a gate's lintel over the passage (%d wrong)" % bad)
	ok(v.solids_at(gate["inner"].x, gate["inner"].y).is_empty(), "the way in under the gate is open")
	var leaves: Node3D = (v.chunks[World3DView.chunk_of(centre.x, centre.y)] as Node3D).get_node_or_null("Leaves")
	ok(leaves != null, "the gate's chunk has its leaves")
	ok(not GameWalls.shut_now(d) and leaves != null and not leaves.visible, "by day the gates stand open: no leaves")
	_midnight(d)
	v.sync(v._heir_point(), 16.0, v.area, 0.016, GameDay.look(d))
	ok(GameWalls.shut_now(d) and leaves != null and leaves.visible, "at night they are shut: the leaves across the passage")
	_noon(d)
	v.sync(v._heir_point(), 16.0, v.area, 0.016, GameDay.look(d))
	ok(leaves != null and not leaves.visible, "and open again by day")
	# the stippling: a piece between the camera and the heir (toward the camera: south and east, at their height) is cut away, one
	# behind them is not, nor the ground at their feet
	var h := v._heir_point()
	var feet := v.stand_y(h.x, h.y)
	ok(v.cuts_away(Vector3(h.x + 1.0, feet + 1.5, h.y + 1.0)), "a wall between the camera and the heir is stippled away")
	ok(not v.cuts_away(Vector3(h.x - 1.0, feet + 1.5, h.y - 1.0)), "one behind them is not")
	ok(not v.cuts_away(Vector3(h.x + 6.0, feet + 1.5, h.y - 6.0)), "nor one off to the side")
	ok(not v.cuts_away(Vector3(h.x + 1.0, feet + 0.1, h.y + 1.0)), "nor a floor in front of their feet")
	v.queue_free()
	await _frames(1)


## A two-storey house on the homestead plot, as the screenshot tool builds it.
func _build_house(d: GameDynasty) -> Vector2i:
	var base := GameBuild.base()
	var ox := int(base["x"]) - 5
	var oz := int(base["z"]) - 4
	var s := GameBuild.SURFACE
	for x in 9:
		for z in 6:
			var edge := x == 0 or x == 8 or z == 0 or z == 5
			d.built[GameBuild.key(ox + x, s, oz + z)] = "wall" if edge else "floor"
			d.built[GameBuild.key(ox + x, s - 1, oz + z)] = "wall" if edge else "floor"
			d.built[GameBuild.key(ox + x, s - 2, oz + z)] = "roof"
	d.built[GameBuild.key(ox + 2, s, oz + 5)] = "door"
	d.built[GameBuild.key(ox + 1, s, oz + 1)] = "bed"
	d.built[GameBuild.key(ox + 2, s, oz + 3)] = "stairs"
	return Vector2i(ox, oz)


## The family's pieces: on the ground and every storey at their heights, built again when a piece goes or comes or is damaged, the
## storeys and roof lifting as the heir comes near.
func test_pieces() -> void:
	var d := _house()
	var o := _build_house(d)
	var st := float(World3DView.setting("pieces")["storey_tiles"])
	var hd: Dictionary = World3DView.setting("pieces")["heights"]
	var far_off := Vector2(o) + Vector2(4.5, 30.5)
	var v := _view(d, far_off)
	var top := float(World3DView.column(d.seed_value, o.x, o.y)["top"])
	var sol: Array = v.solids_at(o.x, o.y)
	var spans := {}
	for s in sol:
		spans[snappedf((s as Vector3).x - top, 0.01)] = s
	ok(spans.has(0.0) and is_equal_approx((spans[0.0] as Vector3).y, top + float(hd["wall"])) and (spans[0.0] as Vector3).z == 0.0, "a ground wall stands on the ground, a wall tall: %s" % str(sol))
	ok(spans.has(snappedf(st, 0.01)) and (spans[snappedf(st, 0.01)] as Vector3).z == 1.0, "the storey's wall stands a storey up (y = -2)")
	ok(spans.has(snappedf(2.0 * st, 0.01)) and is_equal_approx((spans[snappedf(2.0 * st, 0.01)] as Vector3).y, top + 2.0 * st + float(hd["roof"])), "and the roof over the top storey (y = -3)")
	var chunk: Node3D = v.chunks[World3DView.chunk_of(o.x, o.y)]
	var pieces: MeshInstance3D = chunk.get_node_or_null("Pieces")
	ok(pieces != null and pieces.mesh != null and is_equal_approx(pieces.mesh.get_aabb().end.y, top + float(hd["wall"])), "the ground's pieces are a mesh of the chunk, a wall tall")
	ok(v.family_whole.mesh != null and v.family_whole.mesh.get_aabb().end.y >= top + 2.0 * st + float(hd["roof"]) - 0.01, "the storeys and the roof are the family's mesh, up to the roof")
	ok(v.family_lifting.mesh == null, "far off nothing lifts")
	ok(pieces.material_override == v._mat_pieces and v.family_whole.material_override == v._mat_pieces, "every piece shares the glyphs' material")
	# taken down and put back: the chunk is built again from what is built, with no word from the screen
	var builds := v.builds
	var k := GameBuild.key(o.x + 8, GameBuild.SURFACE - 1, o.y + 2)
	d.built.erase(k)
	v.sync(far_off, 16.0, v.area, 0.0, GameDay.look(d))
	ok(v.builds > builds, "a piece taken down builds its chunk again")
	var up_gone := true
	for s in v.solids_at(o.x + 8, o.y + 2):
		if is_equal_approx((s as Vector3).x, top + st):
			up_gone = false
	ok(up_gone, "and it is gone from what a click meets")
	d.built[k] = "wall"
	builds = v.builds
	v.sync(far_off, 16.0, v.area, 0.0, GameDay.look(d))
	ok(v.builds > builds, "a piece put back builds it again")
	builds = v.builds
	v.refresh_cell(o.x, o.y)
	var want := v._dirty.size()   # (its own chunk, and the one past a chunk's edge where the house runs over it: where the plot lies on the seed's map)
	v.sync(far_off, 16.0, v.area, 0.0, GameDay.look(d))
	ok(want >= 1 and v.builds == builds + want, "the screen's refresh_cell builds the chunk again (%d)" % want)
	# damage shows as a tint
	ok(v.piece_tint(o.x, GameBuild.SURFACE, o.y) == Color.WHITE, "a whole piece is drawn as it is")
	d.damage[GameBuild.key(o.x, GameBuild.SURFACE, o.y)] = 1
	builds = v.builds
	v.sync(far_off, 16.0, v.area, 0.0, GameDay.look(d))
	var t := v.piece_tint(o.x, GameBuild.SURFACE, o.y)
	ok(t != Color.WHITE and t.r < 1.0, "a damaged piece is darkened (%s)" % t)
	ok(v.builds > builds, "and damage builds its chunk again")
	d.damage.clear()
	# the heir comes in: the storeys and roof lift as one
	var inside := Vector2(o) + Vector2(4.5, 2.5)
	v.set_heir(inside.x, inside.y)
	v.sync(inside, 16.0, v.area, 0.0, GameDay.look(d))
	var steps := GameReveal.roof_steps(d, inside.x, inside.y)
	ok(not steps.is_empty() and v.roof_steps == steps, "inside, the house's roof steps are GameReveal's")
	var whole_top := v.family_whole.mesh.get_aabb().end.y if v.family_whole.mesh != null else -INF
	ok(whole_top < top + st - 0.01, "the storeys and roof are no longer drawn whole (%s)" % whole_top)
	var edge := Vector2(o) + Vector2(4.5, 5.0 + (float(GameReveal.setting("near")) + float(GameReveal.setting("far"))) * 0.5)
	v.set_heir(edge.x, edge.y)
	v.sync(edge, 16.0, v.area, 0.0, GameDay.look(d))
	ok(v.family_lifting.mesh != null and v.family_lifting.mesh.get_aabb().position.y > top + st, "half way, they are drawn lifting, raised over their place")
	ok(v.pick_hit(v.project(float(o.x) + 4.5, float(o.y) + 2.5, top + 2.0 * st + 0.2))["tile"] != Vector2i(-99999, -99999), "(a click over a lifting roof still finds something)")
	v.queue_free()
	await _frames(1)


## A storey shown: the ground dimmed, that storey in full light and none over it, the camera and a click on its plane.
func test_levels() -> void:
	var d := _house()
	var o := _build_house(d)
	var st := float(World3DView.setting("pieces")["storey_tiles"])
	var at := Vector2(o) + Vector2(4.5, 2.5)
	var v := _view(d, at)
	var y0 := v.focus.y
	v.set_level(1)
	v.sync(at, 16.0, v.area, 0.0, GameDay.look(d))
	ok(is_equal_approx(v.focus.y, y0 + World3DView.storey_lift(1)), "the camera looks at the storey shown")
	var shade := float(TileView.settings()["below_shade"])
	ok(v._mat_ground.albedo_color.is_equal_approx(Color(shade, shade, shade)), "the ground is dimmed as the tile view dims it")
	var top := float(World3DView.column(d.seed_value, o.x, o.y)["top"])
	ok(v.family_whole.mesh != null and v.family_whole.mesh.get_aabb().end.y < top + 2.0 * st + 0.1, "the roof over the storey is not drawn")
	ok(v.family_whole.mesh.get_aabb().end.y > top + st + 1.0, "the storey's walls are")
	var cell := Vector2i(o.x + 3, o.y + 2)
	var p := v.project(float(cell.x) + 0.5, float(cell.y) + 0.5, float(World3DView.column(d.seed_value, cell.x, cell.y)["top"]) + World3DView.storey_lift(1))
	ok(v.pick(p) == cell, "a click picks the cell of the storey shown: %s" % v.pick(p))
	v.set_level(0)
	v.sync(at, 16.0, v.area, 0.0, GameDay.look(d))
	ok(v._mat_ground.albedo_color.is_equal_approx(Color.WHITE), "back on the ground, the light is whole")
	v.queue_free()
	await _frames(1)


## A click on a building's front or a wall's face finds that building or wall, not the ground behind it.
func test_pick_faces() -> void:
	var d := _house()
	var b: Dictionary = {}
	for x in GameTown.buildings("hearthmere"):
		if str(x["kind"]) == "tavern":
			b = x
	var r := Rect2i(int(b["x"]), int(b["z"]), int(b["w"]), int(b["h"]))
	var door: Vector2i = b["door"]
	var heir := Vector2(door) + Vector2(0.5, 12.5)   # down the street, the roof whole
	var v := _view(d, heir)
	var rec: Dictionary = v.buildings[str(b["id"])]
	var base := float(rec["base"])
	var top := float(rec["top"])
	var hits := 0
	var hidden := 0
	var tries := 0
	for fx in [0.2, 0.5, 0.8]:
		for fy in [0.25, 0.6, 0.9]:
			tries += 1
			var aim := Vector3(float(r.position.x) + float(r.size.x) * fx, base + (top - base) * fy, float(r.end.y) + 0.001)
			var hit := v.pick_hit(v.project(aim.x, aim.z, aim.y))
			if bool(hit["solid"]) and r.has_point(hit["tile"]):
				hits += 1
			elif bool(hit["solid"]) and (v.view_basis.inverse() * ((hit["point"] as Vector3) - aim)).z > 0.0:
				hidden += 1   # another building between the camera and that part of the front: it is what the click meets
			else:
				print("  miss ", fx, " ", fy, " ", hit)
	ok(hits + hidden == tries and hits >= tries / 2, "a click on the tavern's front picks the tavern, or a building in front of it (%d and %d of %d)" % [hits, hidden, tries])
	var pt := v.pick_point(v.project(float(r.position.x) + float(r.size.x) * 0.5, float(r.end.y) + 0.001, base + (top - base) * 0.5))
	var named := GameTown.at(floori(pt.x), floori(pt.y))
	ok(named == b or (not named.is_empty() and int(named["z"]) >= r.end.y), "and the point it gives is on the tavern's tiles, or on the building in front of it that the click meets, where the screen names it (%s)" % str(named.get("id", "")))
	# the ground behind it from the camera is not what the click finds
	var behind := Vector2i(r.position.x + r.size.x / 2, r.position.y - 1)
	var pb := v.project(float(behind.x) + 0.5, float(behind.y) + 0.5, float(World3DView.column(d.seed_value, behind.x, behind.y)["surface"]))
	var hb := v.pick_hit(pb)
	ok(hb["tile"] != behind, "the ground just behind it is hidden by it")
	# a wall's face
	var gate: Dictionary = GameWalls.gates("hearthmere")[0]
	var v2 := _view(d, Vector2(gate["inner"]) + Vector2(0.5, 4.5))
	var wall_hit := 0
	var wall_try := 0
	for p in GameWalls.pieces_in(Rect2i(int(gate["centre"].x) - 8, int(gate["centre"].y) - 3, 17, 7)):
		if str(p["k"]) != "wall":
			continue
		var x := int(p["x"])
		var z := int(p["z"])
		if GameWalls.record_at(x, z + 1).is_empty() and v2.chunks.has(World3DView.chunk_of(x, z)):
			wall_try += 1
			var base2 := float(World3DView.column(d.seed_value, x, z)["top"])
			var h := v2.pick_hit(v2.project(float(x) + 0.5, float(z + 1) + 0.001, base2 + 1.5))
			if bool(h["solid"]) and GameWalls.kind_at(h["tile"].x, h["tile"].y) != "":
				wall_hit += 1
	ok(wall_try > 0 and wall_hit == wall_try, "a click on the town wall's inner face picks the wall (%d of %d)" % [wall_hit, wall_try])
	v.queue_free()
	v2.queue_free()
	await _frames(1)


func test_untouched() -> void:
	var d := _house(11)
	_build_house(d)
	d.damage[d.built.keys()[0]] = 1
	var state := d.rng.state
	var before := JSON.stringify(d.to_dict())
	var a := GameWorldGen.anchor("hearthmere")
	var v := _view(d, Vector2(float(a["x"]) + 0.5, float(a["z"]) + 0.5))
	var plot := GameBuild.base()
	for i in 20:
		var f := Vector2(float(a["x"]) + float(i) * 4.0, float(a["z"]) + float(i))
		v.set_heir(f.x, f.y)
		v.set_level(i % 3)
		v.sync(f, 16.0, v.area, 0.016, GameDay.look(d))
		v.pick_point(Vector2(300 + i * 30, 200 + i * 10))
	v.set_heir(float(plot["x"]), float(plot["z"]))
	v.sync(Vector2(float(plot["x"]), float(plot["z"])), 16.0, v.area, 0.016, GameDay.look(d))
	for b in GameTown.buildings("hearthmere"):
		v.building_meshes(b)
	ok(d.rng.state == state, "the 2.5D view draws none of the dynasty's dice")
	ok(JSON.stringify(d.to_dict()) == before, "and changes nothing that is saved")
	v.queue_free()
	await _frames(1)


## The screen: 2.5D upstairs and while building, the heir standing on their storey, the people at home in a house whose roof is up.
func test_screen() -> void:
	GraphicsSettings.set_world_view("25d")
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
	var sb: GameSandbox = map.sb
	var d: GameDynasty = app.dynasty
	ok(map.in_3d(), "the open world is up in 2.5D")
	sb.creatures = []
	sb.companions = []
	# a house of the town at night: its people are in bed, lying down
	var house: Dictionary = {}
	for b in GameTown.buildings("hearthmere"):
		if str(b["kind"]) == "house" and house.is_empty():
			house = b
	_midnight(d)
	sb.heir = house["door"]
	map._process(0.0)
	var v: World3DView = map.view3d
	var lying := 0
	var inside := 0
	for k in v.sprites:
		if str(k).begins_with("r%s:" % house["id"]):
			inside += 1
			if (v.sprites[k] as Sprite3D).billboard == BaseMaterial3D.BILLBOARD_DISABLED:
				lying += 1
	ok(inside > 0 and inside <= GameVillagers.residents(house).size(), "with the roof up, the people at home show inside (%d)" % inside)
	ok(lying > 0, "by night they lie in their beds (%d)" % lying)
	var r: Rect2i = Rect2i(int(house["x"]), int(house["z"]), int(house["w"]), int(house["h"]))
	var in_rect := 0
	for k in v.sprites:
		if str(k).begins_with("r%s:" % house["id"]):
			var s: Sprite3D = v.sprites[k]
			if Rect2(r).grow(0.01).has_point(Vector2(s.position.x, s.position.z)):
				in_rect += 1
	ok(in_rect > 0, "inside the house's walls")
	# walk away: they are no longer drawn
	sb.heir = Vector2i(house["door"]) + Vector2i(0, 40)
	map._process(0.0)
	var left := 0
	for k in v.sprites:
		if str(k).begins_with("r%s" % house["id"]):
			left += 1
	ok(left == 0, "with the roof back on, nobody is drawn inside")
	_noon(d)
	# upstairs on the homestead
	var o := _build_house(d)
	sb.heir = o + Vector2i(4, 2)
	sb.heir_y = GameBuild.SURFACE - 1
	sb.build_level = 1
	map._process(0.016)
	ok(map.in_3d() and not map.tile_view.visible, "upstairs it stays in 2.5D")
	ok(v.level == 1, "showing the storey the heir is on")
	var hs: Sprite3D = v.sprites["heir"]
	ok(hs.position.y >= v.stand_y(hs.position.x, hs.position.z) + World3DView.storey_lift(1) - 0.01, "the heir stands on their storey's floor")
	map.mode = "build"
	map._process(0.016)
	ok(map.in_3d(), "and while building")
	var area := Vector2(map.size.x, map.size.y - map.BAR)
	var cell: Vector2i = sb.heir + Vector2i(1, 0)
	var p: Vector2 = v.project(float(cell.x) + 0.5, float(cell.y) + 0.5, v.stand_y(float(cell.x) + 0.5, float(cell.y) + 0.5) + World3DView.storey_lift(1))
	ok(map._tile_under(p, area) == cell, "a tap picks the cell of the storey being built on")
	map.mode = "walk"
	sb.heir_y = GameBuild.SURFACE
	sb.build_level = 0
	map._process(0.016)
	ok(v.level == 0, "back on the ground")
	GraphicsSettings.set_world_view("top")
	app.queue_free()
	await _frames(2)
