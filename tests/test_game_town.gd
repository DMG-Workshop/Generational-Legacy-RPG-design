## The towns of the open world (core/game/game_town.gd, data/world/towns.json, ui/play/building_art.gd, data/art/buildings.json):
## each of the four towns has a building behind every service door, the home town has the family house, every town has its plain
## houses; a building is a body that blocks a walker, never the anchor or a door; each building is on dry, flat, clear ground
## inside the town; the family's homestead plot beside the home town (the ground it builds on); the pixel art of every kind; and the sandbox screen drawing the party, the creatures and the buildings.
## Run: godot --headless --path . -s res://tests/test_game_town.gd
extends SceneTree

const SandboxScreen := preload("res://ui/play/sandbox_screen.gd")
const SpriteArt := preload("res://ui/play/sprite_art.gd")
const GraphicsSettings := preload("res://ui/play/graphics_settings.gd")

var fails := 0
var checks := 0


class FakeApp extends Node:
	var dynasty: GameDynasty

	func show_state() -> void:
		pass


func ok(cond: bool, what: String) -> void:
	checks += 1
	if not cond:
		fails += 1
		print("FAIL: ", what)


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	GameData.load_all()
	GraphicsSettings.set_world_view("top")   # this suite checks the top-down screen; 2.5D is the default and has its own suites
	test_layout()
	test_blocking()
	test_ground()
	test_walking()
	test_plot()
	test_art()
	test_data()
	test_planned()
	await test_screen()
	print("town tests: %d checks, %d failures" % [checks, fails])
	quit(1 if fails > 0 else 0)


## Two colours within one step of 8-bit rounding.
func _near(a: Color, b: Color) -> bool:
	return absf(a.r - b.r) < 0.01 and absf(a.g - b.g) < 0.01 and absf(a.b - b.b) < 0.01 and absf(a.a - b.a) < 0.01


## A house of the authored towns (an old save's, town_gen 0): this suite checks towns.json's layout; a new game's towns, laid out by its
## seed, are test_game_town_plans.gd's.
func _dyn(seed_value: int = 77) -> GameDynasty:
	var d := GameDynasty.new_game(seed_value, "Tess", "warrior", "faetouched", "human")
	d.pending_event = {}
	d.town_gen = 0
	GameTownPlan.use(seed_value, 0)
	return d


func test_layout() -> void:
	var towns := GameTown.towns()
	ok(towns.size() == 4 and towns.has("hearthmere") and towns.has("kingshold") and towns.has("brinehaven") and towns.has("ironford"), "four towns have buildings: %s" % str(towns))
	var home := str(GameData.world["start"])
	for place in towns:
		var kinds := {}
		var houses := 0
		for b in GameTown.buildings(place):
			kinds[str(b["kind"])] = true
			if str(b["kind"]) == "house":
				houses += 1
		var services: Array = []
		for l in GameData.world["locations"]:
			if str(l["id"]) == place:
				services = l.get("services", [])
		for s in services:
			ok(kinds.has(str(s)), "%s has a %s building" % [place, s])
		ok(kinds.has("family") == (place == home), "%s: the family house is in the home town and only there" % place)
		ok(houses == (GameTown.data()["houses"] as Array).size(), "%s has its plain houses (%d)" % [place, houses])
		var count := 0
		for k in kinds:
			count += 1
		ok(count == services.size() + (1 if place == home else 0) + 1, "%s has nothing else (a building for each service, the house, plain houses)" % place)
	# each service building stands behind its own door: the door is the door tile in spaces.json and the body is above it
	for b in GameTown.all():
		if str(b["kind"]) == "house" or str(b["kind"]) == "family":
			continue
		var space := GameSpaces.root_id() + "/" + str(b["place"]) + "/" + str(b["kind"])
		var door: Dictionary = GameSpaces.space(space)["door"]
		ok(b["door"] == Vector2i(int(door["x"]), int(door["z"])), "%s's door is the door tile of its service" % b["id"])
		ok(int(b["x"]) + (int(b["w"]) - 1) / 2 == int(door["x"]) and int(b["z"]) + int(b["h"]) == int(door["z"]), "%s stands right behind its door" % b["id"])
	var family: Dictionary = {}
	for b in GameTown.buildings(home):
		if str(b["kind"]) == "family":
			family = b
	var hd: Dictionary = GameSpaces.space(GameSpaces.house())["door"]
	ok(not family.is_empty() and family["door"] == Vector2i(int(hd["x"]), int(hd["z"])), "the family house stands behind the house's door")
	var again := GameTown.all()
	ok(again.size() == GameTown.all().size() and (again[0] as Dictionary)["style"] == (GameTown.all()[0] as Dictionary)["style"], "the layout is the same each time it is asked")
	for b in again:
		ok(int(b["style"]) >= 0 and int(b["style"]) < int(GameTown.setting("styles")), "%s has a style in range" % b["id"])


func test_blocking() -> void:
	var d := _dyn()   # (first: a new game's places are laid out by its seed, so the buildings are taken on its map)
	var b: Dictionary = GameTown.buildings("hearthmere")[0]
	ok(GameTown.blocks(int(b["x"]), int(b["z"])) and GameTown.blocks(int(b["x"]) + int(b["w"]) - 1, int(b["z"]) + int(b["h"]) - 1), "the corners of a building block")
	ok(not GameTown.blocks(int(b["x"]) - 1, int(b["z"])) and not GameTown.blocks(int(b["x"]) + int(b["w"]), int(b["z"])), "and the tiles beside it do not")
	ok(not GameTown.blocks(b["door"].x, b["door"].y), "nor does the tile in front of its door")
	ok(GameTown.at(int(b["x"]), int(b["z"]))["id"] == b["id"] and GameTown.at(0, 0).is_empty(), "at() finds the building a tile is in")
	var rect := Rect2i(int(b["x"]) - 2, int(b["z"]) - 2, 6, 6)
	var found := false
	for x in GameTown.in_rect(rect):
		if x["id"] == b["id"]:
			found = true
	ok(found and GameTown.in_rect(Rect2i(-500, -500, 3, 3)).is_empty(), "in_rect finds the buildings in a view")
	var ground := GamePath.world_ground(d)
	var walker: Dictionary = GamePath.data()["movers"]["walker"]
	ok(not GamePath.passable(ground, Vector3i(int(b["x"]), GamePath.SURFACE, int(b["z"])), walker), "a walker cannot stand in a building")
	ok(GamePath.passable(ground, Vector3i(b["door"].x, GamePath.SURFACE, b["door"].y), walker), "but can stand at its door")
	GameCraft.add_material(d, "oak", 50)
	d.heir.gold = 500
	ok(GameBuild.check(d, "floor", int(b["x"]), GameBuild.SURFACE, int(b["z"])) != "", "and nothing can be built inside one: %s" % GameBuild.check(d, "floor", int(b["x"]), GameBuild.SURFACE, int(b["z"])))


func test_ground() -> void:
	var s := int(GameTown.setting("w"))
	for sd in [77, 5, 12]:
		var d := _dyn(sd)
		var bad := 0
		var heights := {}
		for b in GameTown.all():
			for dz in int(b["h"]):
				for dx in int(b["w"]):
					var x := int(b["x"]) + dx
					var z := int(b["z"]) + dz
					var t := GameWorldGen.tile(d, x, z)
					heights["%s:%d" % [b["place"], int(t["height"])]] = true
					if t["water"] or t["body"] != "" or not t["node"].is_empty():
						bad += 1
		ok(bad == 0, "seed %d: every building stands on dry ground with no tree or rock on it (%d do not)" % [sd, bad])
		var per_town := {}
		for k in heights:
			var place := str(k).split(":")[0]
			per_town[place] = int(per_town.get(place, 0)) + 1
		var flat := true
		for p in per_town:
			if per_town[p] > 1:
				flat = false
		ok(flat, "seed %d: and on flat ground, one height in each town" % sd)
		for place in GameTown.towns():
			var a := GameWorldGen.anchor(place)
			var tile := GameWorldGen.tile(d, int(a["x"]), int(a["z"]))
			ok(not GameTown.blocks(int(a["x"]), int(a["z"])) and not tile["water"], "seed %d: the middle of %s is free" % [sd, place])
	ok(s == 3, "(a building is three tiles wide: a door in the middle)")


func test_walking() -> void:
	# From the middle of each town a walker reaches every door, and the heir cannot step into a building.
	for sd in [77, 5]:
		var d := _dyn(sd)
		var ground := GamePath.world_ground(d)
		for place in GameTown.towns():
			var a := GameWorldGen.anchor(place)
			var start := Vector3i(int(a["x"]), GamePath.SURFACE, int(a["z"]))
			var lost: Array = []
			for b in GameTown.buildings(place):
				var r := GamePath.find(ground, start, Vector3i(b["door"].x, GamePath.SURFACE, b["door"].y), "walker", 4000)
				if not bool(r["found"]):
					lost.append(str(b["id"]))
			ok(lost.is_empty(), "seed %d: from the middle of %s a walker reaches every door (cannot reach %s)" % [sd, place, str(lost)])
	var d := _dyn()
	var s := GameSandbox.start(d)
	var b: Dictionary = GameTown.buildings("hearthmere")[0]
	s.heir = b["door"]
	var c := s.can_step(0, -1)
	ok(not c["ok"], "the heir at a door cannot walk into the building behind it")
	ok(s.can_step(0, 1)["ok"] or s.can_step(1, 1)["ok"], "and can walk away from it")
	# the door still works
	var service := str(b["kind"])
	if service != "house" and service != "family":
		ok(s.door_here() == GameSpaces.root_id() + "/hearthmere/" + service, "the heir at the door of the %s is at its door" % service)


func test_plot() -> void:
	var plots := GameWorldGen.plots()
	ok(plots.size() == 1, "the home town has a homestead plot")
	var home := str(GameData.world["start"])
	var plot := GameWorldGen.plot(home)
	ok(not plot.is_empty() and str(plot["place"]) == home and str(plot["type"]) == "plot", "found beside the home town")
	ok(GameWorldGen.plot("kingshold").is_empty(), "and none beside the others")
	ok(GameBuild.base()["x"] == plot["x"] and GameBuild.base()["z"] == plot["z"], "the family builds round it, not in the town")
	ok(GameWorldGen.anchors().size() == 17 and GameWorldGen.zones().filter(func(z): return str(z["type"]) != "farm").size() == 18, "it is not a place: 17 places and one plot of ground")
	var a := GameWorldGen.anchor(home)
	ok(Vector2(float(plot["x"]) - float(a["x"]), float(plot["z"]) - float(a["z"])).length() > float(a["radius"]) + float(plot["radius"]), "and it lies clear of the town's ground")
	for sd in [77, 5, 12, 31]:
		var d := _dyn(sd)
		plot = GameWorldGen.plot(home)   # (the plot moves with the places on a map laid out from the seed)
		var r := int(plot["radius"])
		var bad := 0
		var heights := {}
		for dz in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if Vector2(dx, dz).length() > float(r):
					continue
				var x := int(plot["x"]) + dx
				var z := int(plot["z"]) + dz
				var t := GameWorldGen.tile(d, x, z)
				heights[int(t["height"])] = true
				if t["water"] or t["body"] != "" or not t["node"].is_empty() or GameTown.blocks(x, z):
					bad += 1
		ok(bad == 0, "seed %d: the plot is dry, clear of trees and rocks and of the town's buildings (%d tiles are not)" % [sd, bad])
		ok(heights.size() == 1, "seed %d: and flat (%d heights)" % [sd, heights.size()])
		ok(GameWorldGen.in_anchor_ground(int(plot["x"]), int(plot["z"])), "seed %d: the land treats it as cleared ground" % sd)
	# the data checks
	var list: Array = GameWorldGen.setting("plots")
	var keep: Array = list.duplicate(true)
	list[0]["dx"] = 3
	ok(not GameWorldGen.validate().is_empty(), "a plot on the town's own ground is refused")
	list[0]["dx"] = 18
	list[0]["near"] = "nowhere"
	ok(not GameWorldGen.validate().is_empty(), "a plot beside no place is refused")
	list[0]["near"] = "hearthmere"
	list[0]["radius"] = 0
	ok(not GameWorldGen.validate().is_empty(), "a plot with no ground is refused")
	list[0]["radius"] = 8
	list.append({"id": "hearthmere_homestead", "near": "hearthmere", "dx": 30, "dz": 0, "radius": 4})
	ok(not GameWorldGen.validate().is_empty(), "two plots with one id are refused")
	list.pop_back()
	list[0] = keep[0].duplicate(true)
	ok(GameWorldGen.validate().is_empty(), "and the data is back as it was")


func test_art() -> void:
	var kinds := ["house", "family", "forge", "temple", "store", "tavern", "board", "black_market"]
	var looks := {}
	for kind in kinds:
		var img := BuildingArt.image(kind, 0)
		var sz := GameTown.size_of(kind)
		img = BuildingArt.image(kind, 0, sz.x, sz.y)
		ok(img.get_width() == sz.x * BuildingArt.TILE and img.get_height() == sz.y * BuildingArt.TILE, "%s is %d by %d pixels" % [kind, img.get_width(), img.get_height()])
		var opaque := 0
		for y in img.get_height():
			for x in img.get_width():
				if img.get_pixel(x, y).a > 0.0:
					opaque += 1
		var share := float(opaque) / float(img.get_width() * img.get_height())
		ok(share > 0.35 and share < 0.98, "%s fills part of its tiles (%.0f%%)" % [kind, share * 100.0])
		var line := Color.html(str(BuildingArt.data()["outline"]))
		var outlined := 0
		for x in img.get_width():
			if img.get_pixel(x, img.get_height() - 1).a > 0.0 or img.get_pixel(x, 0).a > 0.0:
				outlined += 1
		ok(img.get_pixel(0, 8) != Color(0, 0, 0, 0) or kind == "board", "%s is outlined where it meets the edge" % kind)
		looks[kind] = img.get_data()
		ok(BuildingArt.image(kind, 0, sz.x, sz.y).get_data() == img.get_data(), "%s paints the same pixels every time" % kind)
		ok(BuildingArt.texture(kind, 0, sz.x, sz.y) == BuildingArt.texture(kind, 0, sz.x, sz.y), "%s's texture is kept" % kind)
	var seen := {}
	for kind in kinds:
		seen[looks[kind]] = true
	ok(seen.size() == kinds.size(), "every kind looks different from the others")
	ok(BuildingArt.image("house", 0).get_data() != BuildingArt.image("house", 1).get_data(), "a plain house has more than one style")
	ok(BuildingArt.image("forge", 0).get_data() == BuildingArt.image("forge", 3).get_data(), "and a forge has one")
	ok(BuildingArt.texture("house", 1) == BuildingArt.texture("house", 1 + (BuildingArt.data()["styles"] as Array).size()), "a style past the end comes round")
	# what the features paint
	var forge := BuildingArt.image("forge")
	ok(_near(forge.get_pixel(24, 26), Color.html(str(BuildingArt.data()["colors"]["glow"])).lightened(0.35)), "a forge's door glows")
	ok(_near(forge.get_pixel(21, 20), Color.html(str(BuildingArt.data()["colors"]["glow"]))) and not _near(BuildingArt.image("house").get_pixel(21, 20), Color.html(str(BuildingArt.data()["colors"]["glow"]))), "and only a forge's door is the colour of fire")
	var line := Color.html(str(BuildingArt.data()["outline"]))
	ok(_near(forge.get_pixel(10, 2), line) and _near(BuildingArt.image("board").get_pixel(10, 4), line) and _near(BuildingArt.image("family").get_pixel(10, 2), line), "a building and the notice board are outlined above their top edge")
	var temple := BuildingArt.image("temple")
	ok(temple.get_pixel(23, 4).is_equal_approx(Color.html(str(BuildingArt.data()["colors"]["gold"]))), "a temple has its cross")
	ok(BuildingArt.image("house").get_pixel(23, 4).a > 0.0 and not BuildingArt.image("house").get_pixel(38, 4).is_equal_approx(BuildingArt.image("temple").get_pixel(38, 4)), "a house has a chimney a temple has not")
	ok(BuildingArt.image("board").get_pixel(24, 2).a == 0.0, "the notice board has no roof over it")
	ok(BuildingArt.image("nothing").get_pixel(24, 16).a == 0.0, "a kind with no look paints nothing")
	var flag := Color.html(str(BuildingArt.data()["colors"]["flag"]))
	ok(BuildingArt.image("family").get_pixel(26, 1).is_equal_approx(flag), "the family house flies its flag")
	ok(BuildingArt.image("store").get_pixel(14, 17) != BuildingArt.image("store").get_pixel(17, 17), "a store's awning is striped")


func test_screen() -> void:
	var d := _dyn()
	d.world.visit("hearthmere")
	for id in ["bren_cask", "sister_oriel"]:   # two hired companions, as the screenshot tool does
		d.party.members.append({"id": id, "name": GameParty.def(id)["name"], "hp": 1, "mp": 0, "level": 18, "gen": 1,
			"due": 0.0, "battles": 0, "hired_gen": 1, "diseases": []})
		d.party.history[id] = {"name": GameParty.def(id)["name"], "status": "serving", "gen": 1, "first_gen": 1, "battles": 0,
			"fallen": [], "line": 0, "past": [], "born": d.world.year - 30.0, "rolled": d.world.year}
	d.party.rest(d)
	var app := FakeApp.new()
	app.dynasty = d
	root.add_child(app)
	var scr: Control = SandboxScreen.new()
	scr.app = app
	scr.size = Vector2(1280, 720)
	root.add_child(scr)
	await process_frame
	await process_frame
	var b: Dictionary = GameTown.buildings("hearthmere")[0]
	scr.sb.heir = b["door"]
	scr.sb.creatures.clear()
	scr.sb.creatures.append(GameBehaviour.new_agent(901, "wolf", float(b["door"].x) + 3.5, float(b["door"].y) + 2.5))
	scr.sb.companions = GameCompanions.agents_for(d, float(b["door"].x) + 0.5, float(b["door"].y) + 0.5)
	scr.overlay.queue_redraw()
	await process_frame
	await process_frame
	ok(scr.sb.companions.size() >= 1 and not scr._figures.is_empty(), "the party's figures are made when the map is drawn (%d)" % scr._figures.size())
	var first: String = scr.sb.companions[0]["id"]
	ok(scr._party_figure(first) != null and scr._party_figure("nobody") == null, "a hired companion has a figure and a stranger has none")
	ok(scr._party_figure(first) == scr._party_figure(first), "and it is kept")
	var tex: Texture2D = SpriteArt.figure(d.heir)
	var box: Vector2 = scr._figure_size(tex, 16.0)
	ok(is_equal_approx(box.y, 16.0 * float(SandboxScreen.setting("figure_tiles"))) and is_equal_approx(box.x / box.y, float(tex.get_width()) / float(tex.get_height())), "a figure is figure_tiles tall and keeps its shape")
	ok(SpriteArt.creature("wolf") != null, "(a wolf has art)")
	# facing: the way it last went
	ok(not scr._faces_right("k", 10.0), "a thing first seen faces west (the creature art's way)")
	ok(not scr._faces_right("k", 10.0), "and still does when it has not moved")
	ok(scr._faces_right("k", 11.0), "and faces east after a step east")
	ok(scr._faces_right("k", 11.0), "and keeps facing that way standing still")
	ok(not scr._faces_right("k", 10.5), "and west after a step west")
	ok(scr._faces_right("other", 5.0) == false and scr._faces_right("k", 10.5) == false, "each has its own")
	# every setting the drawing needs is in the data
	for key in ["figure_tiles", "creature_pixel", "creature_max_tiles", "shadow_alpha", "night_dim"]:
		ok(GameSandbox.data()["view"].has(key), "view setting %s is in the data" % key)
	scr.queue_free()
	app.queue_free()


func test_data() -> void:
	ok(GameTown.validate().is_empty(), "the town data is sound: %s" % str(GameTown.validate()))
	ok(BuildingArt.validate().is_empty(), "the building art is sound: %s" % str(BuildingArt.validate()))
	# a house on a door, one off the edge of the town, two on each other
	var keep: Variant = GameTown.data()["houses"].duplicate(true)
	var h: Array = GameTown.data()["houses"]
	h.append([-9, -6])   # on the forge's door tile in every town that has a forge
	ok(not GameTown.validate().is_empty(), "a house on a door is refused")
	GameTown.data()["houses"] = keep.duplicate(true)
	GameTown.data()["houses"].append([20, 20])
	ok(not GameTown.validate().is_empty(), "a house out past the town is refused")
	GameTown.data()["houses"] = keep.duplicate(true)
	GameTown.data()["houses"].append(GameTown.data()["houses"][0].duplicate())
	ok(not GameTown.validate().is_empty(), "two houses on one place are refused")
	GameTown.data()["houses"] = keep.duplicate(true)
	GameTown.data()["houses"].append([0, 0])
	ok(not GameTown.validate().is_empty(), "a house on the middle of the town is refused")
	GameTown.data()["houses"] = keep.duplicate(true)
	ok(GameTown.validate().is_empty(), "and the data is back as it was")
	var s: Dictionary = GameTown.data()["settings"]
	for case in [["w", 0], ["h", 0], ["styles", 0]]:
		var old: Variant = s[case[0]]
		s[case[0]] = case[1]
		ok(not GameTown.validate().is_empty(), "%s of %s is refused" % [case[0], str(case[1])])
		s[case[0]] = old
	GameTown.validate()   # rebuilds the layout from the restored data
	var bd: Dictionary = BuildingArt.data()
	var colors: Dictionary = bd["colors"]
	var gone: Variant = colors["glow"]
	colors["glow"] = "not a colour"
	ok(not BuildingArt.validate().is_empty(), "a colour that is not one is refused")
	colors["glow"] = gone
	var kinds: Dictionary = bd["kinds"]
	var forge: Variant = kinds["forge"].duplicate(true)
	kinds["forge"]["features"] = ["chimney", "moat"]
	ok(not BuildingArt.validate().is_empty(), "a feature that does not exist is refused")
	kinds["forge"] = forge.duplicate(true)
	kinds.erase("tavern")
	ok(not BuildingArt.validate().is_empty(), "a town building with no look is refused")
	kinds["tavern"] = {"roof": ["#7a5a34", "#563d20"], "wall": ["#cfb48a", "#a58d63"], "features": ["chimney", "sign"], "furniture": ["bar", "tables"]}
	kinds["forge"] = forge
	ok(BuildingArt.validate().is_empty(), "and the art is back as it was")


# ---------------------------------------------------------------- planned towns

## A game whose towns are laid out by its seed (GameTownPlan): town_gen `gen` on the home map of world generation `world` (a new game:
## GameTownPlan.CURRENT on a map laid out from the seed; a save founded with the first plans: 1 on the authored map).
## `far`: the far land generation (GameDynasty.far_gen): a new game's by default; 0 for a save from before far generations (every save with
## the first plans is one).
func _planned(seed_value: int, gen: int = GameTownPlan.CURRENT, world: int = GameWorldGen.WORLD_GEN, far: int = GameFarLand.CURRENT) -> GameDynasty:
	var d := GameDynasty.new_game(seed_value, "Tess", "warrior", "faetouched", "human")
	d.pending_event = {}
	d.world_gen = world
	d.far_gen = far
	GameWorldGen.sync(d)
	d.town_gen = gen
	GameTownPlan.use(seed_value, gen)
	return d


## The first planned town of the far blocks round home, raised round the heir (GameFarPlaces.follow): {} when none. The blocks within 4 of
## home first, row by row as ever; then ring by ring out to 20 blocks, the nearest first (a new game's broader continents can leave the
## sea round home wider than 4 blocks).
func _far_planned(seed_value: int) -> Dictionary:
	var blocks: Array = []
	for bz in range(-4, 5):
		for bx in range(-4, 5):
			blocks.append(Vector2i(bx, bz))
	for r in range(5, 21):
		for bz in range(-r, r + 1):
			for bx in range(-r, r + 1):
				if maxi(absi(bx), absi(bz)) == r:
					blocks.append(Vector2i(bx, bz))
	for b in blocks:
		if not GameFarPlaces.exists(b):
			continue
		for p in GameFarPlaces.places_of(seed_value, b):
			if str(p["type"]) == "town" and bool(p.get("planned", false)):
				GameFarPlaces.follow(seed_value, int(p["x"]), int(p["z"]))
				if GameFarPlaces.raised(str(p["id"])) and not GameFarPlaces.plan_of(p).is_empty():
					return p
	return {}


## The towns this suite checks for planned towns: [label, place id, anchor, services, home?] for each town of `d`'s home map.
func _home_towns(label: String) -> Array:
	var out: Array = []
	for place in GameTown.towns():
		var a := GameWorldGen.anchor(str(place))
		out.append([label + ": " + str(place), str(place), Vector2i(int(a["x"]), int(a["z"])), GameWorld.place(str(place)).get("services", []), str(place) == str(GameData.world["start"])])
	return out


## The checks of test_layout, test_blocking, test_ground and test_walking for planned towns: on several seeds of a new game, a save with
## the first plans and a far town of each: every service has its building and nothing else stands but the family house (at home) and plain
## houses; each service's interior is behind its building's door and the family house's behind its; a building blocks a walker and nothing
## is built in it; every building is on dry, flat, clear ground off the wall, the streets and the roads; every door is reached from the
## middle of the town; the heir at a door cannot walk into the building; the homestead plot is clear of the town.
func test_planned() -> void:
	# [label, seed, town_gen, world_gen, far_gen]: new games (a new game's far land), the same seeds on an old save's far land (generation 0,
	# where these checks came in) and a save with the first plans (from before far generations: generation 0 too).
	var cases := [["new game, seed 77", 77, GameTownPlan.CURRENT, GameWorldGen.WORLD_GEN, GameFarLand.CURRENT], ["new game, seed 5", 5, GameTownPlan.CURRENT, GameWorldGen.WORLD_GEN, GameFarLand.CURRENT],
		["new game, seed 12", 12, GameTownPlan.CURRENT, GameWorldGen.WORLD_GEN, GameFarLand.CURRENT],
		["far land 0, seed 5", 5, GameTownPlan.CURRENT, GameWorldGen.WORLD_GEN, 0], ["far land 0, seed 12", 12, GameTownPlan.CURRENT, GameWorldGen.WORLD_GEN, 0],
		["first plans, seed 77", 77, 1, 0, 0]]
	for c in cases:
		var sd := int(c[1])
		var d := _planned(sd, int(c[2]), int(c[3]), int(c[4]))
		ok(GameTownPlan.active() and GameTownPlan.gen_now() == int(c[2]) and GameTown.towns().size() == 4, "%s: four planned towns" % c[0])
		for t in _home_towns(str(c[0])):
			_planned_town(d, t[0], t[1], t[2], t[3], t[4], GameTown.buildings(str(t[1])))
		var home := str(GameData.world["start"])
		var plot := GameWorldGen.plot(home)
		var r := int(plot["radius"])
		var bad := 0
		for dz in range(-r, r + 1):
			for dx in range(-r, r + 1):
				var x := int(plot["x"]) + dx
				var z := int(plot["z"]) + dz
				if Vector2(dx, dz).length() <= float(r) and (GameTown.blocks(x, z) or GameWalls.kind_at(x, z) != "" or GameTown.street_at(x, z)):
					bad += 1
		ok(bad == 0, "%s: the homestead plot is clear of the town's buildings, walls and streets (%d tiles are not)" % [c[0], bad])
		# one building: it blocks, the tiles beside it do not, nothing is built in it, the heir at its door cannot walk in
		var b: Dictionary = GameTown.buildings(home)[0]
		ok(GameTown.blocks(int(b["x"]), int(b["z"])) and GameTown.blocks(int(b["x"]) + int(b["w"]) - 1, int(b["z"]) + int(b["h"]) - 1), "%s: the corners of %s block" % [c[0], b["id"]])
		ok(not GameTown.blocks(b["door"].x, b["door"].y) and GameTown.at(int(b["x"]), int(b["z"]))["id"] == b["id"], "%s: its door does not, and at() finds it" % c[0])
		GameCraft.add_material(d, "oak", 50)
		d.heir.gold = 500
		ok(GameBuild.check(d, "floor", int(b["x"]), GameBuild.SURFACE, int(b["z"])) != "", "%s: nothing can be built inside %s" % [c[0], b["id"]])
		var s := GameSandbox.start(d)
		s.heir = b["door"]
		var into := _into(b)
		ok(not s.can_step(into.x, into.y)["ok"], "%s: the heir at the door of %s cannot walk into it" % [c[0], b["id"]])
		# (straight off or along the street: a lane may have a house on its other side)
		ok([-into, Vector2i(into.y, into.x), Vector2i(-into.y, -into.x)].any(func(v): return s.can_step(v.x, v.y)["ok"]), "%s: and can walk away from it" % c[0])
		var service := str(b["kind"])
		if service != "house":
			ok(s.door_here() == (GameSpaces.house() if service == "family" else GameSpaces.root_id() + "/" + home + "/" + service), "%s: the heir at the door of the %s is at its door (%s)" % [c[0], service, s.door_here()])
		# a far town of the same game, raised round the heir
		var far := _far_planned(sd)
		ok(not far.is_empty(), "%s: a planned far town near home" % c[0])
		if not far.is_empty():
			var id := str(far["id"])
			_planned_town(d, "%s: %s" % [c[0], id], id, Vector2i(int(far["x"]), int(far["z"])), far["services"], false, GameTown.buildings(id))
		GameFarPlaces.follow(sd, 0, 0)
	_dyn()


## The way from a door into its building (the side of the door a body tile is on).
func _into(b: Dictionary) -> Vector2i:
	var dd: Vector2i = b["door"]
	for dv in [Vector2i(0, -1), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(1, 0)]:
		var t: Vector2i = dd + dv
		if Rect2i(int(b["x"]), int(b["z"]), int(b["w"]), int(b["h"])).has_point(t):
			return dv
	return Vector2i.ZERO


func _planned_town(d: GameDynasty, what: String, place: String, anchor: Vector2i, services: Array, home: bool, list: Array) -> void:
	var kinds := {}
	for b in list:
		kinds[str(b["kind"])] = int(kinds.get(str(b["kind"]), 0)) + 1
	for sv in services:
		ok(int(kinds.get(str(sv), 0)) == 1, "%s has one %s building (%d)" % [what, sv, int(kinds.get(str(sv), 0))])
	ok(int(kinds.get("family", 0)) == (1 if home else 0), "%s: the family house is in the home town and only there" % what)
	ok(int(kinds.get("house", 0)) >= 1, "%s has its plain houses (%d)" % [what, int(kinds.get("house", 0))])
	ok(kinds.size() == services.size() + (1 if home else 0) + 1, "%s has nothing else (a building for each service, the house, plain houses): %s" % [what, str(kinds.keys())])
	var bad_doors: Array = []
	var lost_rooms: Array = []
	for b in list:
		var kind := str(b["kind"])
		if _into(b) == Vector2i.ZERO or Rect2i(int(b["x"]), int(b["z"]), int(b["w"]), int(b["h"])).has_point(b["door"]):
			bad_doors.append(str(b["id"]))
		if kind == "house":
			continue
		var space := GameSpaces.house() if kind == "family" else GameSpaces.root_id() + "/" + place + "/" + kind
		var sp := GameSpaces.space(space)
		var door: Dictionary = sp.get("door", {})
		if door.is_empty() or Vector2i(int(door["x"]), int(door["z"])) != b["door"] or GameSpaces.interior_at(b["door"].x, b["door"].y) != space:
			lost_rooms.append(str(b["id"]))
	ok(bad_doors.is_empty(), "%s: every building has its door right beside it, outside it (%s)" % [what, str(bad_doors)])
	ok(lost_rooms.is_empty(), "%s: every service's interior (and the family house's) is behind its building's door (%s)" % [what, str(lost_rooms)])
	for b in list:
		ok(int(b["style"]) >= 0 and int(b["style"]) < int(GameTown.setting("styles")), "%s: %s has a style in range" % [what, b["id"]])
		break
	# the ground: dry, no tree or rock, one height in the town, off the wall, the streets and the roads
	var bad: Array = []
	var heights := {}
	for b in list:
		for dz in int(b["h"]):
			for dx in int(b["w"]):
				var x := int(b["x"]) + dx
				var z := int(b["z"]) + dz
				var t := GameWorldGen.tile(d, x, z)
				heights[int(t["height"])] = true
				if t["water"] or t["body"] != "" or not t["node"].is_empty() or GameWalls.kind_at(x, z) != "" or GameTown.street_at(x, z) or GameRoads.on_road(d, x, z):
					bad.append("%s at %d,%d" % [b["id"], x, z])
	ok(bad.is_empty(), "%s: every building stands on dry ground with no tree or rock, off the wall, the streets and the roads: %s" % [what, str(bad.slice(0, 4))])
	ok(heights.size() == 1, "%s: and on flat ground, one height (%s)" % [what, str(heights.keys())])
	var mid := GameWorldGen.tile(d, anchor.x, anchor.y)
	ok(not GameTown.blocks(anchor.x, anchor.y) and not mid["water"] and GameWalls.kind_at(anchor.x, anchor.y) == "", "%s: the middle of the town is free" % what)
	# from the middle a walker reaches every door, and stands at each
	var ground := GamePath.world_ground(d)
	var walker: Dictionary = GamePath.data()["movers"]["walker"]
	var lost: Array = []
	for b in list:
		var dd: Vector2i = b["door"]
		if not GamePath.passable(ground, Vector3i(dd.x, GamePath.SURFACE, dd.y), walker) or GamePath.passable(ground, Vector3i(int(b["x"]), GamePath.SURFACE, int(b["z"])), walker):
			lost.append("%s (stand)" % b["id"])
			continue
		var r := GamePath.find(ground, Vector3i(anchor.x, GamePath.SURFACE, anchor.y), Vector3i(dd.x, GamePath.SURFACE, dd.y), "walker", 6000)
		if not bool(r["found"]):
			lost.append(str(b["id"]))
	ok(lost.is_empty(), "%s: a walker stands at every door, never in a building, and reaches every door from the middle (cannot: %s)" % [what, str(lost)])
