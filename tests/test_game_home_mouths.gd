## The home map's ways down in every view: each cave mouth of the hills and each mine the family opened stands in the 2.5D view
## (World3DView._mouths: a mound of rock behind the way's glyph, on the very tile GameDelve goes down from, its mound on the side away
## from the open ground it faces and its foot down to the ground, solid to a click), each home dungeon's entrance picture stands over
## its door (World3DView.entrance_props), the tile view draws them from above, and the minimap marks them (GameMiniMap.ways_down). All of
## it is read from the game's own data and functions, so it follows the places wherever a seed puts them.
## Run: godot --headless --path . -s res://tests/test_game_home_mouths.gd
extends SceneTree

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


func _run() -> void:
	GameData.load_all()
	for t in ["test_caves_every_seed", "test_cave_chunk", "test_mines", "test_dungeons", "test_minimap", "test_tile_view", "test_data"]:
		GameWorldGen.clear_surface()
		call(t)
	print("home mouths tests: %d checks, %d failures" % [checks, fails])
	quit(1 if fails > 0 else 0)


func dyn(seed_value: int) -> GameDynasty:
	return GameDynasty.new_game(seed_value, "Tess", "warrior", "faetouched", "human")


## Every cave mouth of the home map for a seed, from GameDelve's own cells.
func home_mouths(d: GameDynasty) -> Array:
	var n := int(GameDelve.cfg("mouths")["cell"])
	var size := GameWorldGen.home_size()
	var out: Array = []
	for cz in range(0, ceili(float(size) / float(n))):
		for cx in range(0, ceili(float(size) / float(n))):
			var m := GameDelve.mouth_in_cell(d, cx, cz)
			if not m.is_empty() and GameWorldGen.in_home(int(m["x"]), int(m["z"])):
				out.append(m)
	return out


func chunk_rect(x: int, z: int) -> Rect2i:
	var n := int(World3DView.setting("chunk"))
	var c := World3DView.chunk_of(x, z)
	return Rect2i(c.x * n, c.y * n, n, n)


## On 50 seeds: every home cave mouth is a way down where it stands, is listed for its chunk's drawing as a cave at that tile, and faces
## open ground (a dry tile toward the camera, whenever one of them is dry). The mouths move with the seed.
func test_caves_every_seed() -> void:
	var total := 0
	var bad_way := 0
	var bad_list := 0
	var bad_front := 0
	var spots := {}
	for s in range(1, 51):
		var d := dyn(s * 7919 + 3)
		var key := ""
		for m in home_mouths(d):
			var x := int(m["x"])
			var z := int(m["z"])
			total += 1
			key += "%d,%d;" % [x, z]
			if str(GameDelve.entrance_at(d, x, z).get("kind", "")) != "mouth":
				bad_way += 1
			if not World3DView.mouths_in(d, chunk_rect(x, z)).any(func(w): return int(w["x"]) == x and int(w["z"]) == z and str(w["kind"]) == "cave"):
				bad_list += 1
			var f := World3DView.mouth_front(d.seed_value, x, z, Vector2i(1, 1))
			var any_dry := false
			for st in [Vector2i(1, 1), Vector2i(0, 1), Vector2i(1, 0)]:
				any_dry = any_dry or not bool(World3DView.column(d.seed_value, x + st.x, z + st.y)["wet"])
			if any_dry and bool(World3DView.column(d.seed_value, x + f.x, z + f.y)["wet"]):
				bad_front += 1
		spots[key] = true
		GameWorldGen.clear_surface()
	ok(total > 50, "the home maps of 50 seeds hold cave mouths: %d" % total)
	ok(bad_way == 0, "every one is a way down on its tile (GameDelve.entrance_at): %d not" % bad_way)
	ok(bad_list == 0, "every one is drawn in its chunk in 2.5D as a cave at its tile: %d missing" % bad_list)
	ok(bad_front == 0, "every one faces dry open ground: %d face water" % bad_front)
	ok(spots.size() > 40, "the mouths move with the seed: %d different sets in 50 seeds" % spots.size())


## A home chunk with a cave mouth draws it: its glyph on the mouth's tile at the ground's height (solid to a click from there), and a
## mound whose foot reaches the lowest ground under it, so it neither floats nor sinks. A chunk with no way down draws none.
func test_cave_chunk() -> void:
	var d := dyn(77)
	var mouths := home_mouths(d)
	ok(not mouths.is_empty(), "seed 77's home map has a cave mouth")
	if mouths.is_empty():
		return
	var v := World3DView.new()
	v.setup(d)
	root.add_child(v)
	for m in mouths:
		var x := int(m["x"])
		var z := int(m["z"])
		var mm := v.chunk_meshes(World3DView.chunk_of(x, z))
		var faces: Dictionary = mm["faces"]
		ok(int(faces.get("mouth", 0)) >= 11 and mm["nodes"] != null, "the cave mouth at %d,%d is drawn in 2.5D: %s" % [x, z, str(faces)])
		var surf := float(World3DView.column(d.seed_value, x, z)["surface"])
		var solid: Array = (mm["solids"] as Dictionary).get(Vector2i(x, z), [])
		ok(not solid.is_empty() and absf((solid[0] as Vector3).x - (surf - 0.01)) < 0.001, "it stands on its tile's ground, solid to a click there: %s at %.2f" % [str(solid), surf])
		# The mesh alone: the glyph's foot on the ground and the mound's foot down to the lowest ground under it.
		var rect := chunk_rect(x, z)
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var tl: Dictionary = v._tiles_of(World3DView.chunk_of(x, z))
		var made := v._mouths(st, rect, v.org, tl["surf"], {})
		ok(made >= 11, "one cave makes its mound and glyph: %d faces" % made)
		var verts: PackedVector3Array = st.commit_to_arrays()[Mesh.ARRAY_VERTEX]
		var low := INF
		for p in verts:
			low = minf(low, p.y)
		var f := World3DView.mouth_front(d.seed_value, x, z, v.camera_side())
		var nd := World3DView.mouth_look("cave")
		var half := float(nd["block"][0]) * 0.5
		var u := Vector2(-f.x, -f.y).normalized()
		var c := Vector2(float(x) + 0.5, float(z) + 0.5) + u * (half * (absf(u.x) + absf(u.y)) * 0.5 + 0.65)
		var ground := surf
		for gz in range(floori(c.y - half), floori(c.y + half) + 1):
			for gx in range(floori(c.x - half), floori(c.x + half) + 1):
				ground = minf(ground, float(World3DView.column(d.seed_value, gx, gz)["top"]))
		ok(low <= ground - 0.04 and low >= ground - 0.06, "the mound's foot is on the lowest ground under it (%.2f for %.2f): it does not float" % [low, ground])
	var empty := Rect2i()
	for cz in range(0, 20):
		var r := chunk_rect(cz * 32 + 5, 600)
		if World3DView.mouths_in(d, r).is_empty():
			empty = r
			break
	var e := v.chunk_meshes(World3DView.chunk_of(empty.position.x, empty.position.y))
	ok(int(e["faces"].get("mouth", 0)) == 0, "a home chunk with no way down draws none")
	v.queue_free()


## A mine the family opens is drawn where it was opened: an adit in the hills as a mound and its glyph, a shaft as its head frame.
func test_mines() -> void:
	var d := dyn(77)
	var mouths := home_mouths(d)
	var at := Vector2i(int(mouths[0]["x"]) + 20, int(mouths[0]["z"])) if not mouths.is_empty() else Vector2i(300, 300)
	var st := GameDelve._st_w(d)
	st["mines"] = [{"x": at.x, "z": at.y, "kind": "adit", "gen": 1}, {"x": at.x + 3, "z": at.y, "kind": "shaft", "gen": 1}]
	var ways := World3DView.mouths_in(d, Rect2i(at.x - 2, at.y - 2, 8, 5))
	ok(ways.any(func(w): return Vector2i(int(w["x"]), int(w["z"])) == at and str(w["kind"]) == "adit"), "the adit is a way down drawn at its tile: %s" % str(ways))
	ok(ways.any(func(w): return Vector2i(int(w["x"]), int(w["z"])) == at + Vector2i(3, 0) and str(w["kind"]) == "shaft"), "and the shaft at its own")
	ok(str(World3DView.mouth_look("adit").get("glyph", "")) == "mine_adit" and World3DView.mouth_look("adit").has("block"), "an adit is a mound with the adit's glyph")
	ok(str(World3DView.mouth_look("shaft").get("glyph", "")) == "mine_head" and not World3DView.mouth_look("shaft").has("block"), "a shaft is its head frame, no mound")
	ok(str(World3DView.mouth_look("cave").get("glyph", "")) == "cave_mouth" and World3DView.mouth_look("cave").has("block") and World3DView.mouth_look("dungeon").is_empty(), "a cave of the hills is a mound with the mouth's glyph (a far dungeon has an entrance of its own)")
	var v := World3DView.new()
	v.setup(d)
	root.add_child(v)
	var rect := Rect2i(at.x - 2, at.y - 2, 8, 5)
	var sst := SurfaceTool.new()
	sst.begin(Mesh.PRIMITIVE_TRIANGLES)
	var solids := {}
	var surf := PackedFloat32Array()
	surf.resize(rect.size.x * rect.size.y)
	for z in rect.size.y:
		for x in rect.size.x:
			surf[z * rect.size.x + x] = float(World3DView.column(d.seed_value, rect.position.x + x, rect.position.y + z)["surface"])
	var made := v._mouths(sst, rect, v.org, surf, solids)
	ok(made >= 12 and solids.has(at) and solids.has(at + Vector2i(3, 0)), "both mines are drawn and solid to a click: %d faces" % made)
	v.queue_free()
	d.mine.erase(GameDelve.site())


## Every home dungeon stands in 2.5D as its entrance picture over its door, the tile Use goes in from (read from GameSpaces, so it moves
## with the dungeon), and its door opens onto dry, open ground.
func test_dungeons() -> void:
	var home := GameWorldGen.home_bounds()
	var props := World3DView.entrance_props(home, Color.WHITE)
	var count := 0
	for place in GameDungeons.dungeon_ids():
		var door: Dictionary = GameSpaces.space("world/" + str(place)).get("door", {})
		if door.is_empty():
			continue
		count += 1
		var dx := int(door["x"])
		var dz := int(door["z"])
		var mine := props.filter(func(p): return str(p.get("place", "")) == str(place))
		ok(mine.size() == 1, "the dungeon %s has its entrance in 2.5D" % place)
		if mine.size() == 1:
			var p: Dictionary = mine[0]
			ok(floori(float(p["x"])) == dx and floori(float(p["z"])) == dz, "%s's entrance stands on its door tile %d,%d: %.1f,%.1f" % [place, dx, dz, float(p["x"]), float(p["z"])])
		ok(not GameDungeonArt.blocks(dx, dz) and GameDungeonArt.blocks(dx - 1, dz), "%s's door is the way in through a solid entrance" % place)
		var below := World3DView.column(77, dx, dz + 1)
		ok(not bool(below["wet"]) and not GameDungeonArt.blocks(dx, dz + 1), "%s's door faces open, dry ground" % place)
	ok(count >= 6, "the home map has its dungeons: %d" % count)


## The minimap marks each way down at its tile: a home dungeon at its door, a cave mouth, a mine of the family's.
func test_minimap() -> void:
	var d := dyn(77)
	for place in GameDungeons.dungeon_ids():
		var door: Dictionary = GameSpaces.space("world/" + str(place)).get("door", {})
		if door.is_empty():
			continue
		var w := GameMiniMap.ways_down(d, int(door["x"]), int(door["z"]) + 4, 20)
		ok(w.any(func(q): return str(q["type"]) == "dungeon" and str(q["id"]) == str(place) and int(q["x"]) == int(door["x"]) and int(q["z"]) == int(door["z"])), "the minimap marks %s at its door" % place)
	var mouths := home_mouths(d)
	for m in mouths:
		var w := GameMiniMap.ways_down(d, int(m["x"]) - 7, int(m["z"]) + 9, 20)
		ok(w.any(func(q): return str(q["type"]) == "cave" and int(q["x"]) == int(m["x"]) and int(q["z"]) == int(m["z"])), "the minimap marks the cave mouth at %d,%d" % [int(m["x"]), int(m["z"])])
	var far := GameMiniMap.ways_down(d, int(mouths[0]["x"]) + 60, int(mouths[0]["z"]), 20) if not mouths.is_empty() else []
	ok(not far.any(func(q): return str(q["type"]) == "cave" and int(q["x"]) == int(mouths[0]["x"])), "and not from beyond its picture")
	GameDelve._st_w(d)["mines"] = [{"x": 300, "z": 310, "kind": "shaft", "gen": 1}]
	ok(GameMiniMap.ways_down(d, 305, 305, 20).any(func(q): return str(q["type"]) == "mine" and int(q["x"]) == 300 and int(q["z"]) == 310), "the minimap marks the family's mine")


## The tile view from above draws each home cave mouth's glyph on its tile (its things layer).
func test_tile_view() -> void:
	var d := dyn(77)
	var tv := TileView.new()
	tv.d = d
	for m in home_mouths(d):
		var x := int(m["x"])
		var z := int(m["z"])
		ok(tv._thing_from(GameWorldGen.tile(d, x, z), "", x, z) == "cave_mouth", "the tile view draws the cave mouth at %d,%d" % [x, z])
	tv.free()


func test_data() -> void:
	ok(World3DView.validate().is_empty(), "world3d.json is valid: %s" % str(World3DView.validate()))
	var nodes: Dictionary = (World3DView.data()["nodes"] as Dictionary).duplicate(true)
	var broken := nodes.duplicate(true)
	broken["cave_mouth"]["ground_mix"] = 2.0
	World3DView.data()["nodes"] = broken
	ok(World3DView.validate().any(func(s): return "cave_mouth" in str(s)), "a cave mouth's mix past 1 is caught")
	World3DView.data()["nodes"] = nodes
