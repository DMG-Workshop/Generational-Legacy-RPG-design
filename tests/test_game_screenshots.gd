## The screenshot check's logic and its stored images (tools/screenshot_diff.gd, tools/screenshots.gd,
## tests/screenshots). Drawing the screens needs a real window, so that runs in its own job (.github/workflows/
## screenshots.yml, under a virtual display); this suite, which runs headless like the others, holds what can be held
## without one: the comparison finds a changed screen and not a repeated one, a different size, a missing image and a
## tiny change are each judged right, and the stored images are the ones the tool draws, no more and no fewer, at the
## right sizes and not blank.
## Run: godot --headless --path . -s res://tests/test_game_screenshots.gd
extends SceneTree

const Diff := preload("res://tools/screenshot_diff.gd")
const Tool := preload("res://tools/screenshots.gd")
const DIR := "res://tests/screenshots/"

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
	test_compare()
	test_stored_images()
	test_parts()
	test_old_save_screens()
	test_aims()
	print("%d checks, %d failures" % [checks, fails])
	quit(1 if fails > 0 else 0)


func _flat(w: int, h: int, c: Color) -> Image:
	var img := Image.create_empty(w, h, false, Image.FORMAT_RGBA8)
	img.fill(c)
	return img


func test_compare() -> void:
	var a := _flat(1280, 720, Color("#14121c"))
	var same := Diff.compare(a, a.duplicate())
	ok(same["ok"] and same["differing"] == 0 and same["worst"] == 0, "an image is the same as itself")
	# a few pixels within the allowance
	var few := a.duplicate() as Image
	for i in 10:
		few.set_pixel(100 + i, 100, Color.WHITE)
	var r := Diff.compare(a, few)
	ok(r["ok"] and r["differing"] == 10, "ten pixels differing are within the allowance (%d pixels allowed)" % int(Diff.SHARE_MAX * 1280.0 * 720.0))
	# the size of one changed button label (about 400 pixels on a real screen) is seen
	var label := a.duplicate() as Image
	for y in 10:
		for x in 40:
			label.set_pixel(500 + x, 300 + y, Color.WHITE)
	r = Diff.compare(a, label)
	ok(not r["ok"] and r["differing"] == 400 and "400 pixels differ" in str(r["reason"]), "a changed label's worth of pixels is a difference: " + str(r["reason"]))
	ok(r["diff"] is Image and (r["diff"] as Image).get_pixel(510, 305) == Color(1.0, 0.0, 1.0), "and the diff image marks them in magenta")
	ok((r["diff"] as Image).get_pixel(10, 10).is_equal_approx(Color(0.14 * 0.35, 0.07 * 0.35, 0.11 * 0.35)) or (r["diff"] as Image).get_pixel(10, 10).v < 0.2, "and dims the rest")
	# a small shade difference is not counted
	var shade := a.duplicate() as Image
	shade.fill(Color("#14121c").lightened(0.02))
	r = Diff.compare(a, shade)
	ok(r["ok"] and r["differing"] == 0 and r["worst"] > 0, "a shade a few steps off in every pixel is not counted (worst %d)" % r["worst"])
	var tint := a.duplicate() as Image
	tint.fill(Color("#14121c").lightened(0.2))
	ok(not Diff.compare(a, tint)["ok"], "but a visible change of colour is")
	# sizes, missing images
	r = Diff.compare(a, _flat(1280, 721, Color("#14121c")))
	ok(not r["ok"] and "size changed" in str(r["reason"]) and r["diff"] == null, "a different size is a difference, with no diff image")
	ok(not Diff.compare(null, a)["ok"] and not Diff.compare(a, null)["ok"] and not Diff.compare(Image.new(), a)["ok"], "a missing or empty image is a difference")
	# alpha and format are handled
	var rgb := a.duplicate() as Image
	rgb.convert(Image.FORMAT_RGB8)
	ok(Diff.compare(a, rgb)["ok"], "the same picture in another pixel format is the same")
	# a phone-size screen has a smaller allowance in pixels, and a label there is still seen
	var p := _flat(844, 390, Color("#14121c"))
	var pl := p.duplicate() as Image
	for y in 6:
		for x in 20:
			pl.set_pixel(300 + x, 200 + y, Color.WHITE)
	ok(not Diff.compare(p, pl)["ok"], "a small label changed on a phone-size screen is seen")


func test_stored_images() -> void:
	var script: Script = Tool
	var shots: Array = script.get_script_constant_map()["SHOTS"]
	ok(shots.size() >= 10, "the tool draws a good number of screens (%d)" % shots.size())
	var names := {}
	var dupes := 0
	for s in shots:
		if names.has(s[0]):
			dupes += 1
		names[s[0]] = s
	ok(dupes == 0, "every screen has its own name")
	var stored: Array = []
	for f in DirAccess.get_files_at(DIR):
		if f.get_extension() == "png":
			stored.append(f.get_basename())
	for n in names:
		ok(stored.has(n), "'%s' has a stored image" % n)
	for n in stored:
		ok(names.has(n), "the stored image '%s' is drawn by a screen" % n)
	for n in names:
		if not stored.has(n):
			continue
		var img := Image.load_from_file(ProjectSettings.globalize_path(DIR + n + ".png"))
		var want: Vector2i = names[n][1]
		ok(img != null and not img.is_empty() and img.get_size() == want, "'%s' is %dx%d" % [n, want.x, want.y])
		if img == null or img.is_empty():
			continue
		# not a blank screen: more than a handful of different colours
		var colors := {}
		for y in range(0, img.get_height(), 7):
			for x in range(0, img.get_width(), 7):
				colors[img.get_pixel(x, y).to_html()] = true
		ok(colors.size() > 12, "'%s' is a real screen, not a blank one (%d colours sampled)" % [n, colors.size()])


## CI draws the screens in parts side by side: every part the workflow asks for is one of all there are, so no screen is left undrawn.
func test_parts() -> void:
	var flow := FileAccess.get_file_as_string("res://.github/workflows/screenshots.yml")
	var found := RegEx.create_from_string("part: \\[([0-9, ]+)\\]").search(flow)
	var parts: Array = Array(found.get_string(1).split(",")).map(func(p): return int(p)) if found != null else []
	ok(parts.size() > 0 and parts == range(1, parts.size() + 1) and flow.contains("part=${{ matrix.part }}/%d " % parts.size()), "the workflow draws part 1 to the last of them: %s" % str(parts))
	var starts: Array = (Tool as Script).get_script_constant_map()["PART_STARTS"]
	var shots: Array = (Tool as Script).get_script_constant_map()["SHOTS"]
	var sizes := {}
	for s in shots:
		var k: int = Tool.part_with(s[0])
		sizes[k] = int(sizes.get(k, 0)) + 1
	ok(parts.size() == starts.size() and sizes.keys() == parts and starts[0] == shots[0][0], "every screen is in one of the parts, in order: %s" % str(sizes))
	ok(sizes.values().max() <= shots.size() / 2, "and no part has more than half of them (move a name of PART_STARTS): %s" % str(sizes))
	ok(Tool.part_of("2/3") == Vector2i(2, 3) and Tool.part_of("1/1") == Vector2i(1, 1), "a part is which of how many")
	for bad in ["", "3", "0/3", "4/3", "1/0", "a/b", "1/2/3"]:
		ok(Tool.part_of(bad) == Vector2i.ZERO, "'%s' is no part" % bad)


## The screens of the stored set that are an old save's are named so (and only they are): a new game's world is what the rest show.
func test_old_save_screens() -> void:
	var script: Script = Tool
	var shots: Array = script.get_script_constant_map()["SHOTS"]
	var old := 0
	for s in shots:
		var is_old: bool = str(s[3]).begins_with("oldsave:")
		ok(is_old == str(s[0]).begins_with("old_save_"), "'%s': a screen is written oldsave: exactly when it is named old_save_" % s[0])
		old += 1 if is_old else 0
	ok(old >= 1 and old <= 6, "a few old-save screens keep the authored map drawn (%d)" % old)


## What a new game's screens are aimed at is found in the data of the world of the shots' seed, not by coordinates: a change to how the world is laid out
## that leaves one of them nothing to aim at fails here (and says which), instead of drawing the wrong place for a reviewer to wonder at.
func test_aims() -> void:
	var d := GameDynasty.new_game(Tool.SEED, "Tess", "warrior", "faetouched", "human")
	d.pending_event = {}
	ok(d.world_gen == GameWorldGen.WORLD_GEN and d.town_gen == GameTownPlan.CURRENT and d.delve_gen == GameDungeonPlan.CURRENT and d.far_gen == GameFarLand.CURRENT, "the shots' game is a new game's, with every generation the newest")
	var home := GameTravel.anchor_tile("hearthmere")
	var gate: Dictionary = Tool.aim_gate("hearthmere")
	var north := GameWalls.gates("hearthmere").filter(func(g): return (g["dir"] as Vector2i) == Vector2i(0, -1))
	ok(not gate.is_empty() and (north.is_empty() or gate == north[0]), "Hearthmere has a gate for the gate shots, the one whose way out is north if there is one")
	var out: Vector2i = Tool.aim_outdoors(d)
	ok(Vector2(out - home).length() > GameWalls.radius("hearthmere") and not GameWorldGen.tile(d, out.x, out.y)["water"], "open ground outside the wall is found for the shots with no place in particular %s" % str(out))
	for body: String in ["river", "lake"]:
		var bank: Vector2i = Tool.aim_river(d) if body == "river" else Tool.aim_lake(d)
		var reach := 120.0 if body == "river" else 200.0
		ok(not GameWorldGen.is_nowhere(bank) and Vector2(bank - home).length() < reach + 10.0, "a %s is found near Hearthmere, for the %s shots %s" % [body, body, str(bank)])
		if GameWorldGen.is_nowhere(bank):
			continue
		ok(not GameWorldGen.tile(d, bank.x, bank.y)["water"], "and the heir stands on dry ground by the %s" % body)
		var wet := 0
		for dz in range(-12, 13):
			for dx in range(-12, 13):
				if GameWorldGen.body_at(d.seed_value, bank.x + dx, bank.y + dz) == body:
					wet += 1
		ok(wet >= (12 if body == "river" else 60), "with a good stretch of it in the picture (%d %s tiles within 12)" % [wet, body])
	var mouth: Vector2i = Tool.aim_mouth(d)
	ok(not GameWorldGen.is_nowhere(mouth) and not GameDelve.mouth_at(d, mouth.x, mouth.y).is_empty(), "a cave mouth is found near Hearthmere %s" % str(mouth))
	var far: Dictionary = Tool.aim_far(d, "town")
	ok(not far.is_empty(), "a walled town of the far world with a gate to the north is found, for the far_town shot")
	if not far.is_empty():
		var p: Dictionary = far["place"]
		var at := Vector2i(int(p["x"]), int(p["z"]))
		ok(str(p["type"]) == "town" and Vector2(at - home).length() > 5000.0, "far from home (%s, %d tiles off)" % [str(p["name"]), int(Vector2(at - home).length())])
		GameFarPlaces.follow(d.seed_value, at.x, at.y)   # (as the shot sets the heir down there)
		var id := str(p["id"])
		var g: Dictionary = far["gate"]
		ok(GameFarPlaces.raised(id) and not GameTown.far_buildings(id).is_empty() and not GameWalls.tiles(id).is_empty(), "its buildings and its wall are raised there")
		ok(GameWalls.gates(id).any(func(w: Dictionary) -> bool: return (w["inner"] as Vector2i) == at + (g["inner"] as Vector2i) and (w["dir"] as Vector2i) == Vector2i(0, -1)), "and the gate the shot is aimed at is one of its gates")
		GameFarPlaces.follow(d.seed_value, home.x, home.y)
	ok(not (Tool.aim_far(d, "wilds") as Dictionary).is_empty(), "and wilds of the far world, for the look-only far_wilds")
	var far_dun: String = str(Tool.aim_far(d, "dungeon").get("place", {}).get("id", ""))
	ok(GameDungeonFloors.count(far_dun) >= 3, "and a dungeon of the far world with floors under it (%s)" % GameFarDungeons.of(far_dun).get("name", ""))
	var shots: Array = (Tool as Script).get_script_constant_map()["SHOTS"]
	for s in shots:   # the rooms the dungeon shots stand in are rooms of the new floors
		var parts := str(s[3]).split(":")
		if parts.size() > 1 and parts[1] == "far":
			parts[1] = far_dun
		if parts.size() > 2 and parts[1] in ["far_captive", "far_lock"]:   # beside what GameFarFinds put there
			var id := str(Tool.far_with(d, parts[1].trim_prefix("far_")))
			var on := GameDungeonFloors.space_of(id, int(GameFarFinds.spec(id)[parts[2]]["floor"])) if id != "" else ""
			ok(on != "" and not (GameDungeons.layout(on)["people" if parts[2] == "captive" else "locks"] as Array).is_empty(), "'%s' stands by a %s (%s)" % [s[0], parts[2], on])
		elif parts[0] in ["dungeon", "world25d_dungeon"] and parts[2] == "stairs":   # beside the stairs of a lower floor (GameDungeonFloors)
			var n := int(str(parts[3]).get_slice(",", 0).trim_prefix("floor"))
			var st := GameDungeonFloors.stairs(GameDungeonFloors.space_of(parts[1], n))
			ok(n >= 2 and n <= GameDungeonFloors.count(parts[1]) and (st["down"] != GameDungeonFloors.NOWHERE or st["out"] != GameDungeonFloors.NOWHERE), "'%s' stands by the stairs of floor %d of %s" % [s[0], n, parts[1]])
		elif parts[0] == "dungeon" and not parts[2].contains(","):
			var found := false
			for r in GameSpaces.rooms("world/" + parts[1]):
				found = found or str(r["id"]) == parts[2] or (parts[2] == "boss" and str(r.get("role", "")) == "boss_lair")
			ok(found, "'%s' stands in a room (%s) of %s's floor" % [s[0], parts[2], parts[1]])
