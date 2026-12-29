## The houses of each land (ui/play/land_house_art.gd, data/art/land_houses.json): the data and the ways to break it, that every land's
## house is its own picture and the same every time, that a door and windows are where they were, that a trade keeps its colours and
## signs, which land a town's houses are of (home, far and settled), and that the 2.5D view builds what the view from above shows.
extends SceneTree

const World3DView := preload("res://ui/play/world3d_view.gd")

var checks := 0
var fails := 0


func ok(cond: bool, what: String) -> void:
	checks += 1
	if not cond:
		fails += 1
		print("FAIL: ", what)


func _init() -> void:
	GameData.load_all()
	test_data()
	test_pictures()
	test_trades()
	test_places()
	test_25d()
	print("land house tests: %d checks, %d failures" % [checks, fails])
	quit(1 if fails > 0 else 0)


func test_data() -> void:
	ok(LandHouseArt.validate().is_empty(), "the houses of the lands are sound: %s" % str(LandHouseArt.validate()))
	var dat := LandHouseArt.data()
	for b in GameWorldGen.data()["biomes"]:
		ok(dat["lands"].has(b), "%s has its houses" % b)
	var kinds := {}
	for id in dat["lands"]:
		kinds[str(dat["lands"][id]["roof_kind"]) + str(dat["lands"][id]["wall_kind"])] = true
	ok(kinds.size() == dat["lands"].size(), "no two lands build alike")
	var keep := dat.duplicate(true)
	for f in [func(x): x["lands"].erase("swamp"), func(x): x["lands"]["coast"]["roof_kind"] = "glass", func(x): x["lands"]["coast"]["wall_kind"] = "glass",
			func(x): x["lands"]["hills"]["roofs"].pop_back(), func(x): x["lands"]["hills"]["walls"][0] = ["red"], func(x): x["lands"]["plains"]["beam"] = "brown",
			func(x): x["lands"]["plains"]["pitch"] = 3.0, func(x): x["lands"]["tundra"]["snow"] = 0, func(x): x["homes"]["kingshold"] = "moon",
			func(x): x["homes"]["nowhere"] = "plains", func(x): x["shops"]["roof"] = 2.0, func(x): x["grand"]["tall"] = 9.0, func(x): x["snow"] = [], func(x): x.erase("grand")]:
		var broken: Dictionary = keep.duplicate(true)
		f.call(broken)
		LandHouseArt._data = broken
		ok(not LandHouseArt.validate().is_empty(), "a broken entry is caught")
	LandHouseArt._data = keep
	ok(LandHouseArt.validate().is_empty(), "and it is back as it was")


func test_pictures() -> void:
	var seen := {}
	var lands: Array = LandHouseArt.data()["lands"].keys()
	for land in [""] + lands + lands.map(func(l): return l + "+"):
		for style in int(GameTown.setting("styles")):
			var img := BuildingArt.image("house", style, 6, 5, 1.0, land)
			ok(img.get_size() == Vector2i(6, 5) * BuildingArt.TILE, "%s %d is drawn to its size" % [land, style])
			var key := img.get_data().hex_encode().md5_text()
			ok(not seen.has(key), "%s %d is its own picture" % [land, style])
			seen[key] = true
			ok(BuildingArt.image("house", style, 6, 5, 1.0, land).get_data() == img.get_data(), "and the same every time")
		var plain := BuildingArt.layout("house", 0, 6, 5, 1.0)
		var lay := BuildingArt.layout("house", 0, 6, 5, 1.0, land)
		ok(lay["windows"] == plain["windows"] and lay["dh"] == plain["dh"] and lay["dcx"] == plain["dcx"], "%s: the door and windows are where they were" % land)
		var img2 := BuildingArt.image("house", 0, 6, 5, 1.0, land)
		var glass := Color.html(str(BuildingArt.data()["colors"]["glass"]))
		for w in lay["windows"]:
			ok(_near(img2.get_pixelv((w as Rect2i).position + Vector2i(1, 1)), glass), "%s: with glass in them" % land)
	ok(BuildingArt.image("board", 0, 3, 2, 1.0, "swamp").get_data() == BuildingArt.image("board", 0, 3, 2).get_data(), "a notice board is the same everywhere")
	ok(BuildingArt.texture("house", 0, 6, 5, 1.0, "coast") != BuildingArt.texture("house", 0, 6, 5, 1.0, "hills") and BuildingArt.texture("house", 0, 6, 5, 1.0, "coast") == BuildingArt.texture("house", 0, 6, 5, 1.0, "coast"), "each land's texture is kept apart")
	ok(BuildingArt.image("house", 0, 6, 5, 1.0, "moon").get_data() == BuildingArt.image("house", 0, 6, 5).get_data(), "a land with no houses of its own builds the plain ones")


func test_trades() -> void:
	for land in LandHouseArt.data()["lands"]:
		var forge := BuildingArt.image("forge", 0, 7, 5, 1.0, land)
		var lay := BuildingArt.layout("forge", 0, 7, 5, 1.0, land)
		var glow := Color.html(str(BuildingArt.data()["colors"]["glow"]))
		ok(_near(forge.get_pixel(int(lay["dcx"]) - 3, int(lay["dy"]) + 2), glow), "%s: a forge's door glows" % land)
		var roofs := {}
		for kind in ["forge", "store", "temple", "bakery", "black_market"]:
			roofs[(BuildingArt.layout(kind, 0, 7, 5, 1.0, land)["roof"][0] as Color).to_html()] = true
		ok(roofs.size() == 5, "%s: five trades, five roofs" % land)
		ok(BuildingArt.layout("forge", 0, 7, 5, 1.0, land)["roof"] == BuildingArt.layout("forge", 3, 7, 5, 1.0, land)["roof"], "%s: a trade has one look" % land)


func test_places() -> void:
	var d := GameDynasty.new_game(77, "Tess", "warrior", "faetouched", "human")
	GameWorldGen.sync(d)
	var homes := {}
	for t in GameTown.towns():
		var land := LandHouseArt.of_place(t)
		homes[land.trim_suffix("+")] = true
		ok(not LandHouseArt.def(land).is_empty(), "%s builds as %s" % [t, land])
		ok(LandHouseArt.grand(land) == (GameTravel.is_city(t) or LandHouseArt.data()["homes"].has(t)), "%s is grand if it is a city" % t)
		for b in GameTown.buildings(t):
			if LandHouseArt.of(b) != land:
				ok(false, "every house of %s is of its land" % t)
	ok(homes.size() == GameTown.towns().size(), "the home towns do not look alike: %s" % str(homes.keys()))
	ok(LandHouseArt.of({"kind": "house"}) == "" and LandHouseArt.of({"kind": "house", "place": "no such town"}) == "", "a building that stands nowhere is of no land")
	ok(LandHouseArt.of({"land": "swamp", "place": "kingshold"}) == "swamp", "one that says its land is of that")
	var seen := {}
	var cities := 0
	for bz in range(-3, 4):
		for bx in range(-3, 4):
			for p in GameFarPlaces.places_of(d.seed_value, Vector2i(bx, bz)):
				if str(p["type"]) == "town":
					var land := LandHouseArt.of_place(str(p["id"]))
					ok(land.trim_suffix("+") == str(p["biome"]) and LandHouseArt.grand(land) == bool(p["city"]), "%s builds as its land does: %s" % [p["name"], land])
					seen[land.trim_suffix("+")] = true
					cities += int(LandHouseArt.grand(land))
	ok(seen.size() >= 4 and cities > 0, "the far towns are of many lands (%s), and there are cities (%d)" % [str(seen.keys()), cities])


func test_25d() -> void:
	var looks := {}
	for land in LandHouseArt.data()["lands"].keys() + ["hills+"]:
		var b := {"id": "a", "kind": "house", "style": 1, "w": 6, "h": 5, "place": "", "land": land, "people": []}
		var look := World3DView.building_look(b)
		looks[look["key"]] = true
		ok(look["land"] == land, "%s: the look knows its land" % land)
		var atlas: Image = (look["tex"] as ImageTexture).get_image()
		var art := BuildingArt.image("house", 1, 6, 5, GameVillagers.door_scale(b), land)
		var f: Rect2i = look["px"]["front"]
		var crop: Rect2i = look["px"]["crop"]
		var same := true
		for y in range(0, crop.size.y, 3):
			for x in range(0, crop.size.x, 5):
				same = same and atlas.get_pixelv(f.position + Vector2i(x, y)).is_equal_approx(art.get_pixelv(crop.position + Vector2i(x, y)))
		ok(same, "%s: its front is the picture seen from above" % land)
		var r: Rect2i = look["px"]["roof"]
		ok(r.size.y >= ceili((3.0 + 1.0) * BuildingArt.TILE * sqrt(1.0 + pow(0.75 * LandHouseArt.pitch(land), 2.0))), "%s: there is roof enough for its pitch" % land)
		ok(is_equal_approx(World3DView.wall_height(look, "house"), float(crop.size.y) / 16.0 * (1.18 if land == "hills+" else 1.0)), "%s: only a city's walls are taller" % land)
	ok(looks.size() == 9 + 1, "each with a look of its own")


func _near(a: Color, b: Color) -> bool:
	return absf(a.r - b.r) < 0.02 and absf(a.g - b.g) < 0.02 and absf(a.b - b.b) < 0.02
