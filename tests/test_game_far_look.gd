## How the far world's fights and dungeons look (the visual review of the far world): a fight in the far world is drawn in the land it is
## fought in (its far biome, a far town with its archetype's skyline, the cave of a far dungeon), never the home town the family's place
## still names, while a fight on the home map is drawn exactly as before; a far dungeon's cave mouth stands in the 2.5D view (a mound of
## rock and its glyph, solid to a click) and is entered by Use from there; the road of a far dungeon runs up to its mouth; and the journal
## tells the mouth by the ground round it.
## Run: godot --headless --path . -s res://tests/test_game_far_look.gd
extends SceneTree

const BattleStage3D := preload("res://ui/play/battle_stage3d.gd")
const SceneryArt := preload("res://ui/play/scenery_art.gd")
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
	for t in ["test_fight_land", "test_scenery", "test_road_to_mouth", "test_journal", "test_mouth_25d"]:
		GameFarPlaces.reset()
		GameWorldGen.clear_surface()
		call(t)
	GameFarPlaces.reset()
	print("far look tests: %d checks, %d failures" % [checks, fails])
	quit(1 if fails > 0 else 0)


func dyn(seed_value: int) -> GameDynasty:
	return GameDynasty.new_game(seed_value, "Tess", "warrior", "faetouched", "human")


## The first place of a kind in the blocks walked from (bx, bz) east and south that passes `want` (or any).
func _find(seed_value: int, kind: String, want: Callable = Callable(), bx: int = -20, bz: int = -20) -> Dictionary:
	for i in 1600:
		var b := Vector2i(bx + i % 40, bz + i / 40)
		for p in GameFarPlaces.places_of(seed_value, b):
			if str(p["type"]) == kind and (not want.is_valid() or bool(want.call(p))):
				return p
	return {}


func test_fight_land() -> void:
	var d := dyn(5)
	ok(str(d.world.location) == "hearthmere", "the family's place is the home town")
	# The home map: no land of its own, so the fight is drawn where the family is, as it always was.
	var home := GameWorldGen.anchor("hearthmere")
	var hx := int(home["x"])
	var hz := int(home["z"])
	ok(BattleStage3D.land_at(d, hx, hz, "world") == "", "a fight on the home map has no far land")
	ok(BattleStage3D.land_at(d, hx, hz, "mine/%d,%d/0" % [hx, hz]) == "", "nor one in a cave of the home map")
	ok(BattleStage3D.place_of(d, null) == "hearthmere" and BattleStage3D.place_of(d, null, "") == "hearthmere", "a home fight is drawn in the family's place")
	# The far world's open ground: the far biome of the tile.
	var wil := _find(5, "wilds")
	GameFarPlaces.follow(d.seed_value, int(wil["x"]), int(wil["z"]))
	var wx := int(wil["x"])
	var wz := int(wil["z"])
	var land := BattleStage3D.land_at(d, wx, wz, "world")
	var biome := GameFarLand.biome_at(d.seed_value, wx, wz)
	ok(land == SceneryArt.far_key(biome), "a fight on far open ground is drawn in its far biome (%s, %s)" % [land, biome])
	ok(BattleStage3D.place_of(d, null, land) == land, "and the stage takes that land, not the family's place")
	ok(BattleStage3D.stage_of(land) == biome, "on the biome's own stage (%s)" % BattleStage3D.stage_of(land))
	ok(SceneryArt.scene_id(land) == biome, "and the painted scenery is the biome's scene")
	# A far town: its biome, with the skyline of the town it copies.
	var town := _find(5, "town")
	GameFarPlaces.follow(d.seed_value, int(town["x"]), int(town["z"]))
	var tl := BattleStage3D.land_at(d, int(town["x"]), int(town["z"]), "world")
	ok(tl == SceneryArt.far_key(str(town["biome"]), str(town["archetype"])), "a fight in a far town is drawn in its biome with its archetype's skyline (%s)" % tl)
	ok(SceneryArt.far_arch(tl) == str(town["archetype"]) and SceneryArt.far_arch(land) == "", "the land names the town it copies, and open ground none")
	var huts := BattleStage3D.layout(tl, false).filter(func(e): return str(e["shape"]) == "hut")
	ok(not huts.is_empty(), "the far town's stage has the town's huts")
	ok(BattleStage3D.layout(land, false).filter(func(e): return str(e["shape"]) == "hut").is_empty(), "the open ground's has none (no town in the far hills)")
	# A far dungeon: inside its cave the fight is in a cave.
	var dun := _find(5, "dungeon")
	var dx := int(dun["x"])
	var dz := int(dun["z"])
	GameFarPlaces.follow(d.seed_value, dx, dz)
	var cave := BattleStage3D.land_at(d, dx, dz, "%s%d,%d/0" % [GameDelve.SPACE, dx, dz])
	ok(cave == SceneryArt.far_key("cave") and BattleStage3D.stage_of(cave) == "cave", "a fight in a far dungeon's cave is drawn in a cave (%s)" % cave)
	# A legend's lair still wins.
	ok(SceneryArt.scene_id(SceneryArt.far_key("no_such_scene")) != "", "an unknown far scene falls back to a scene")


func test_scenery() -> void:
	# The home places paint exactly as before (their own layers, their own dice), and a far land paints its own scene.
	var town_scene := SceneryArt.scene_id("hearthmere")
	var far_plain := SceneryArt.paint(SceneryArt.far_key(town_scene), "clear", "summer")
	var far_town := SceneryArt.paint(SceneryArt.far_key(town_scene, "hearthmere"), "clear", "summer")
	ok(far_plain.get_size() == SceneryArt.canvas_size() and far_town.get_size() == SceneryArt.canvas_size(), "a far land is painted at the scenery's size")
	ok(_differ(far_plain, far_town) > 0, "a far town's land carries its archetype's skyline; open ground none")
	ok(_differ(SceneryArt.paint("hearthmere", "clear", "summer"), SceneryArt.paint("hearthmere", "clear", "summer")) == 0, "the home town paints the same each time")
	ok(SceneryArt.texture(SceneryArt.far_key("hills"), "clear", "summer") != null, "a far land's scenery is made for the battle screen")


func _differ(a: Image, b: Image) -> int:
	if a.get_size() != b.get_size():
		return 1 << 30
	var n := 0
	for y in a.get_height():
		for x in a.get_width():
			if a.get_pixel(x, y) != b.get_pixel(x, y):
				n += 1
	return n


func test_road_to_mouth() -> void:
	var d := dyn(5)
	# A far dungeon a road runs to: its road ends at the mouth, at its middle.
	var road: Array = []
	var dun := _find(5, "dungeon", func(p: Dictionary) -> bool:
		for r in GameFarPlaces.block_data(5, Vector2i(int(p["bx"]), int(p["bz"])))["roads"]:
			if (float(r[0]) == float(p["x"]) and float(r[1]) == float(p["z"])) or (float(r[2]) == float(p["x"]) and float(r[3]) == float(p["z"])):
				road.append_array(r)
				return true
		return false)
	ok(not dun.is_empty(), "a far dungeon with a road")
	var mx := int(dun["x"])
	var mz := int(dun["z"])
	GameFarPlaces.follow(d.seed_value, mx, mz)
	ok(GameDelve.entrance_at(d, mx, mz)["kind"] == "mouth", "its mouth is at its middle")
	ok(GameRoads.on_road(d, mx, mz), "the road reaches the mouth itself")
	var other := Vector2(float(road[2]), float(road[3])) if float(road[0]) == float(mx) and float(road[1]) == float(mz) else Vector2(float(road[0]), float(road[1]))
	var dir := (other - Vector2(mx, mz)).normalized()
	var gap := 0
	for k in range(1, int(dun["radius"]) + 3):
		var t := Vector2i(roundi(float(mx) + dir.x * float(k)), roundi(float(mz) + dir.y * float(k)))
		if GameWorldGen.body_at(d.seed_value, t.x, t.y) == "" and not GameRoads.on_road(d, t.x, t.y):
			gap += 1
	ok(gap == 0, "with no gap on the dungeon's ground between the road and the mouth (%d tiles off the road)" % gap)
	# The home map's roads still stop at a place's ground: in an old save (authored towns) the town's middle is no road; in a game with town
	# plans it is road only as the town's own square (GameTown.street_at, which GameRoads.on_road counts as road), not as the world's road.
	var hm := GameWorldGen.anchor("hearthmere")
	var hx := int(hm["x"])
	var hz := int(hm["z"])
	ok(GameRoads.on_road(d, hx, hz) == GameTown.street_at(hx, hz), "a planned home town's middle is road only as its own square")
	GameTownPlan.use(d.seed_value, 0)
	ok(not GameRoads.on_road(d, hx, hz) and not GameTown.street_at(hx, hz), "an authored home town's ground is still no road")
	GameTownPlan.use(d.seed_value, GameTownPlan.CURRENT)


func test_journal() -> void:
	var d := dyn(5)
	# Home mouths are all on hill ground: the line is the one it always was.
	ok(GameDelve.found_line(d, {"x": 10, "z": 10}) == GameDelve.text("found_mouth", {"h": d.heir.name}), "a home mouth is found in the hillside, as before")
	var flat := _find(5, "dungeon", func(p: Dictionary) -> bool: return not str(p["biome"]) in GameDelve.cfg("mouths")["biomes"])
	ok(not flat.is_empty(), "a far dungeon off the hills")
	GameFarPlaces.follow(d.seed_value, int(flat["x"]), int(flat["z"]))
	var m := GameDelve.mouth_at(d, int(flat["x"]), int(flat["z"]))
	var biome := str(GameWorldGen.tile(d, int(m["x"]), int(m["z"]))["biome"])
	var line := GameDelve.found_line(d, m)
	if biome in GameDelve.cfg("mouths")["biomes"]:
		ok("hillside" in line, "a far mouth on hill ground is in the hillside: %s" % line)
	else:
		ok(not "hill" in line and str(flat["name"]) in line, "a far mouth on %s ground is not said to be in a hillside, and is told by its name: %s" % [biome, line])
	# Walking up to it writes that line.
	var sb := GameSandbox.start(d)
	sb.heir = Vector2i(int(m["x"]), int(m["z"]) + 3)
	GameFarPlaces.follow(d.seed_value, sb.heir.x, sb.heir.y)   # (the sandbox began on the home map, which lets the far blocks go)
	d.journal.clear()
	var lines := GameDelve.discover_near(d, sb.heir.x, sb.heir.y)
	ok(lines.has(line), "the journal tells it so when the heir comes near: %s" % str(lines))
	var hill := _find(5, "dungeon", func(p: Dictionary) -> bool: return str(p["biome"]) in ["hills", "mountains"])
	if not hill.is_empty():
		GameFarPlaces.follow(d.seed_value, int(hill["x"]), int(hill["z"]))
		var hm := GameDelve.mouth_at(d, int(hill["x"]), int(hill["z"]))
		if str(GameWorldGen.tile(d, int(hm["x"]), int(hm["z"]))["biome"]) in GameDelve.cfg("mouths")["biomes"]:
			ok("hillside" in GameDelve.found_line(d, hm), "a far mouth in the hills is in the hillside")


func test_mouth_25d() -> void:
	var d := dyn(5)
	var dun := _find(5, "dungeon")
	var mx := int(dun["x"])
	var mz := int(dun["z"])
	var sb := GameSandbox.start(d)
	sb.heir = Vector2i(mx, mz + 2)
	sb.refresh()
	var v := World3DView.new()
	v.setup(d)
	root.add_child(v)
	var n := int(World3DView.setting("chunk"))
	var c := Vector2i(floori(float(mx) / float(n)), floori(float(mz) / float(n)))
	var m := v.chunk_meshes(c)
	var faces: Dictionary = m["faces"]
	ok(int(faces.get("mouth", 0)) > 0 and m["nodes"] != null, "the far dungeon's chunk draws its cave mouth in 2.5D: %s" % str(faces))
	var solid: Array = (m["solids"] as Dictionary).get(Vector2i(mx, mz), [])
	ok(not solid.is_empty(), "and its mound is solid to a click on the mouth's tile")
	# A chunk with no far dungeon draws none; the home map's chunks are as before.
	var empty := v.chunk_meshes(c + Vector2i(12, 12))
	var hm := v.chunk_meshes(Vector2i(4, 4))
	ok((int(empty["faces"].get("mouth", 0)) == 0) == World3DView.mouths_in(d, Rect2i((c.x + 12) * n, (c.y + 12) * n, n, n)).is_empty(), "a chunk with no way down draws no mouth")
	var hways := World3DView.mouths_in(d, Rect2i(4 * n, 4 * n, n, n))
	ok(not hways.any(func(q): return str(q["kind"]) == "dungeon") and (int(hm["faces"].get("mouth", 0)) > 0) == not hways.is_empty(), "the home map draws no far mouth, only its own ways down: %s" % str(hways))
	v.queue_free()
	# Entered from the 2.5D view as from above: Use on the mouth goes down, and the cave is drawn as a mine.
	sb.heir = Vector2i(mx, mz)
	sb.refresh()
	var r := sb.use()
	ok(bool(r["ok"]) and GameDelve.in_mine(sb), "Use on the mouth goes down into the cave: %s" % str(r))
	GameDelve.leave(sb)
