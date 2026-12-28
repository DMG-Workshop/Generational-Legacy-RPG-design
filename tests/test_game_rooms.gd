## The rooms a family builds (GameRooms, data/world/rooms.json): each is made by its furniture and unmade by taking it away; Use in one
## opens its panel and changes nothing; what can be done in it does what it says, costs what it says and is refused with a reason; the
## older rooms stay what they were; a strongroom cuts what thieves take; nothing of it is saved; the guide lists every kind; the panels
## draw; and the data checks.
## Run: godot --headless --path . -s res://tests/test_game_rooms.gd
extends SceneTree

const S := -1
const RoomPanel := preload("res://ui/play/room_panel.gd")
const FURNITURE := {"training_hall": ["dummy"], "library": ["bookshelf", "bookshelf", "table"], "kitchen": ["hearth", "table"], "shrine": ["altar"],
	"infirmary": ["cabinet", "bed"], "strongroom": ["strongbox"], "dining_hall": ["table", "table"], "forge": ["anvil", "hearth"], "kennel": ["trough"], "bedroom": ["bed"]}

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
	test_data()
	test_types()
	test_use()
	test_train()
	test_cook()
	test_pray()
	test_heal()
	test_vault()
	test_feast()
	test_saved()
	await test_panels()
	print("rooms tests: %d checks, %d failures" % [checks, fails])
	quit(1 if fails > 0 else 0)


func _dyn() -> GameDynasty:
	var d := GameDynasty.new_game(7, "Tess", "warrior", "faetouched", "human")
	d.pending_event = {}
	d.heir.gold = 5000
	for m in ["oak", "iron", "linen", "copper", "stone", "glass", "paper", "meat", "herb", "salt", "wheat", "produce"]:
		GameCraft.add_material(d, m, 300)
	return d


## A dynasty with one room, 4 by 4 inside, holding the furniture of `id`, and a sandbox with the heir standing in it.
func _with(id: String) -> Dictionary:
	var d := _dyn()
	var b := GameBuild.base()
	var x := int(b["x"]) - 8
	var z := int(b["z"]) - 8
	for i in 6:
		for p in [Vector2i(x + i, z), Vector2i(x + i, z + 5), Vector2i(x, z + i), Vector2i(x + 5, z + i)]:
			if GameBuild.kind_at(d, p.x, S, p.y) == "":
				GameBuild.place(d, "wall", p.x, S, p.y)
	var n := 0
	for piece in FURNITURE.get(id, []):
		n += 1
		var r := GameBuild.place(d, piece, x + n, S, z + 1)
		ok(r["ok"], "a %s goes in: %s" % [piece, r["text"]])
	var s := GameSandbox.start(d)
	s.creatures.clear()
	s.heir = Vector2i(x + 3, z + 3)
	return {"d": d, "s": s, "x": x, "z": z}


func _opt(d: GameDynasty, room: String, id: String) -> Dictionary:
	for o in GameRooms.options(d, room):
		if str(o["id"]) == id:
			return o
	return {}


func test_data() -> void:
	ok(GameRooms.validate().is_empty(), "the shipped rooms pass: %s" % str(GameRooms.validate()))
	ok(GameBuild.validate().is_empty(), "and the building data: %s" % str(GameBuild.validate()))
	var rooms: Dictionary = GameRooms.data()["rooms"]
	for bad in [["shrine", "fee_mult", 0.0], ["strongroom", "loss_mult", 1.5], ["infirmary", "herbs", 0], ["dining_hall", "takes", {"moonbeam": 1}], ["kitchen", "kind", "juggle"], ["library", "about", ""]]:
		var was: Variant = rooms[bad[0]][bad[1]]
		rooms[bad[0]][bad[1]] = bad[2]
		ok(not GameRooms.validate().is_empty(), "a %s with %s %s is caught" % bad)
		rooms[bad[0]][bad[1]] = was
	var row: Dictionary = rooms["shrine"]
	rooms.erase("shrine")
	ok(not GameBuild.validate().is_empty(), "a room type with no row is caught")
	rooms["shrine"] = row
	ok(GameRooms.validate().is_empty(), "(the data is as it was)")


func test_types() -> void:
	for id in FURNITURE:
		var h := _with(id)
		var d: GameDynasty = h["d"]
		var got := str(GameBuild.room_type(d, GameBuild.room_at(d, h["x"] + 3, h["z"] + 3)).get("id", ""))
		ok(got == id, "%s makes a %s: %s" % [FURNITURE[id], id, got])
		ok(GameRooms.has(d, id), "and the family has one")
		GameBuild.remove(d, h["x"] + 1, S, h["z"] + 1)
		ok(not GameRooms.has(d, id), "taking the first piece away ends it")


func test_use() -> void:
	for id in GameRooms.data()["rooms"]:
		var h := _with(id)
		var before := JSON.stringify(h["d"].to_dict())
		var line: String = h["s"].place_line()
		ok(line.contains("Use to"), "the place line says what Use does: %s" % line)
		var r: Dictionary = h["s"].use()
		ok(r["ok"] and r.get("open", "") == "room" and r.get("room", "") == id and str(r["text"]) != "", "Use opens the %s" % id)
		GameRooms.options(h["d"], id)
		ok(JSON.stringify(h["d"].to_dict()) == before, "and changes nothing")
		var no := GameRooms.act(_dyn(), id, "x")
		ok(not no["ok"] and no["text"] == GameRooms.text("no_room"), "without the room nothing is done")
		ok(not GameRooms.act(h["d"], id, "no such thing")["ok"], "nor something it does not offer")


func test_train() -> void:
	for row in [["training_hall", "str", 1.0], ["training_hall", "vit", 1.0], ["training_hall", "agi", 1.0], ["library", "mag", 1.0]]:
		var d: GameDynasty = _with(row[0])["d"]
		var was: float = d.heir.training[row[1]]
		var age: float = d.heir.age
		var r := GameRooms.act(d, row[0], row[1])
		ok(r["ok"] and is_equal_approx(d.heir.training[row[1]] - was, GameDynasty.TRAIN_STAT * row[2] / float(d.years_for("train"))), "%s trains %s by its years' share of a training" % [row[0], row[1]])
		ok(is_equal_approx(d.heir.age - age, row[2]) and is_equal_approx(r["years"], row[2]), "and takes %s" % row[2])
	var d2: GameDynasty = _with("library")["d"]
	var plain := _dyn()
	d2.heir.level = 10
	plain.heir.level = 10
	var stats := JSON.stringify(d2.heir.training)
	var full := d2.train_xp()
	var xp := d2.heir.xp
	GameRooms.act(d2, "library", "read")
	var had := plain.heir.xp
	plain.heir.gain_xp(int(round(full * 0.25 * 1.5)))   # (the heir's own traits count in what is gained)
	ok(d2.heir.level == 10 and d2.heir.xp - xp == plain.heir.xp - had and d2.heir.xp > xp, "reading brings half as much again as its years of training (%d)" % (d2.heir.xp - xp))
	ok(JSON.stringify(d2.heir.training) == stats, "and trains no stat")


func test_cook() -> void:
	for o in GameRooms.def("kitchen")["options"]:
		var d: GameDynasty = _with("kitchen")["d"]
		d.heir.hp = 1
		var held := {}
		for m in o["takes"]:
			held[m] = GameCraft.have(d, m)
		ok(GameRooms.act(d, "kitchen", o["id"])["ok"], "a %s is cooked" % o["label"])
		for m in o["takes"]:
			ok(GameCraft.have(d, m) == held[m] - int(o["takes"][m]), "it takes its %s" % m)
		ok(d.heir.hp > 1 and GameCasting.blessing(d).get("spell", "") == o["spell"] and int(GameCasting.blessing(d)["fights"]) == int(o["fights"]), "heals and lays its good on the next fights")
		var again := GameRooms.act(d, "kitchen", o["id"])
		ok(not again["ok"] and again["text"] == GameRooms.text("still_fed"), "the same again is not wasted")
		for m in o["takes"]:
			GameCraft.add_material(d, m, -GameCraft.have(d, m))
		d.blessing = {}
		var none := GameRooms.act(d, "kitchen", o["id"])
		ok(not none["ok"] and none["text"].begins_with("Not enough") and d.blessing.is_empty(), "nor without food: %s" % none["text"])


func test_pray() -> void:
	var d: GameDynasty = _with("shrine")["d"]
	d.heir.fate_value = 0.5
	var temple := GameItems.prayer_price(d)
	var gold: int = d.heir.gold
	ok(GameRooms.act(d, "shrine", "pray")["ok"] and d.heir.fate_value < 0.5, "a vigil at home lightens fate")
	ok(absi((gold - d.heir.gold) * 2 - temple) <= 1, "for half a temple's price (%d of %d)" % [gold - d.heir.gold, temple])
	ok(GameItems.prayer_price(d) > temple, "and the next prayer costs more, here and at a temple")
	d.heir.gold = 0
	ok(not GameRooms.act(d, "shrine", "pray")["ok"], "no gold, no vigil")


func test_heal() -> void:
	var d: GameDynasty = _with("infirmary")["d"]
	ok(GameRooms.options(d, "infirmary").is_empty(), "nobody sick, nothing to do")
	d.heir.age = maxf(d.heir.age, d.heir.family_min_age())
	d.found_family()
	var ids: Array = GameDisease.all().map(func(x): return str(x["id"]) if typeof(x) == TYPE_DICTIONARY else str(x))
	d.heir.diseases = []
	GameDisease.infect(d.heir, ids[0], "test")
	GameDisease.infect(d.heir.spouse, ids[1], "test")
	ok(GameRooms.sick(d).size() == 2, "the heir and the spouse are sick")
	for i in 2:
		var o: Dictionary = GameRooms.options(d, "infirmary")[0]
		var herbs := GameCraft.have(d, "herb")
		var gold: int = d.heir.gold
		var r := GameRooms.act(d, "infirmary", o["id"])
		ok(r["ok"] and GameCraft.have(d, "herb") < herbs and d.heir.gold == gold, "cured with herbs and no gold: %s" % r["text"])
	ok(GameRooms.sick(d).is_empty() and d.heir.diseases.is_empty() and d.heir.spouse.diseases.is_empty(), "both are well")
	GameDisease.infect(d.heir, ids[0], "test")
	GameCraft.add_material(d, "herb", -GameCraft.have(d, "herb"))
	ok(not GameRooms.act(d, "infirmary", GameRooms.options(d, "infirmary")[0]["id"])["ok"] and GameDisease.has(d.heir, ids[0]), "without herbs no cure")


func test_vault() -> void:
	var d: GameDynasty = _with("strongroom")["d"]
	d.heir.gold = 1500
	ok(GameRooms.act(d, "strongroom", "put:1000")["ok"] and d.heir.gold == 500 and GameEstate.vault(d) == 1000, "gold goes in")
	ok(not GameRooms.act(d, "strongroom", "put:1000")["ok"], "not more than the heir has")
	ok(GameRooms.act(d, "strongroom", "take:100")["ok"] and d.heir.gold == 600 and GameEstate.vault(d) == 900, "and comes out")
	ok(GameRooms.act(d, "strongroom", "put:0")["ok"] and d.heir.gold == 0 and GameEstate.vault(d) == 1500, "all of it in")
	ok(not GameRooms.act(d, "strongroom", "put:0")["ok"], "an empty purse has nothing to put in")
	ok(GameRooms.act(d, "strongroom", "take:0")["ok"] and d.heir.gold == 1500 and GameEstate.vault(d) == 0, "and all out")
	ok(is_equal_approx(GameSaga.mult(d, "loss_mult"), 0.67), "thieves take a third less")
	ok(GameSaga.mult(d, "price_mult") == GameSaga.mult(_dyn(), "price_mult") and GameSaga.mult(_dyn(), "loss_mult") == 1.0, "nothing else changes, nor for a house without one")


func test_feast() -> void:
	var d: GameDynasty = _with("dining_hall")["d"]
	d.heir.hp = 1
	var meat := GameCraft.have(d, "meat")
	var gold: int = d.heir.gold
	var age: float = d.heir.age
	ok(GameRooms.act(d, "dining_hall", "feast")["ok"] and d.heir.hp == d.heir.max_hp(), "a feast makes the heir whole")
	ok(GameCraft.have(d, "meat") == meat - 2 and d.heir.gold == gold and d.heir.age == age, "from the stores, with no gold and no time")


func test_saved() -> void:
	var d: GameDynasty = _with("library")["d"]
	var back := GameDynasty.from_dict(JSON.parse_string(JSON.stringify(d.to_dict())))
	ok(GameRooms.has(back, "library"), "a library is a library again after a load")
	ok(not d.to_dict().has("rooms") and not JSON.stringify(d.to_dict()).contains("library"), "and nothing about rooms is saved")
	var g := GameRooms.guide(d)
	ok(g.size() == FURNITURE.size(), "the guide lists every kind of room")
	for r in g:
		ok(str(r["about"]) != "" and not (r["needs"] as Array).is_empty() and int(r["built"]) == (1 if r["id"] == "library" else 0), "%s: what it does, what it needs, how many" % r["id"])


func test_panels() -> void:
	for id in [""] + GameRooms.data()["rooms"].keys():
		var d: GameDynasty = _with(id)["d"]
		var p: Control = RoomPanel.new()
		p.dynasty = d
		p.room = id
		var picked: Array = []
		var changed: Array = []
		p.on_pick = func(k): picked.append(k)
		p.on_change = func(): changed.append(1)
		p.size = Vector2(1280, 720)
		root.add_child(p)
		await process_frame
		var buttons := p.find_children("Do_*", "Button", true, false) if id != "" else p.find_children("Pick_*", "Button", true, false)
		ok(buttons.size() > 0 or id == "infirmary", "the panel of '%s' has its buttons" % id)
		if id == "":
			p._pick("altar")
			ok(picked == ["altar"] and p.is_queued_for_deletion(), "a piece tapped goes to the build bar")
		elif id == "dining_hall":
			p._act("feast")
			ok(changed.size() == 1 and p.find_children("Told*", "Label", true, false).size() > 0, "what was done is told and kept")
		p.queue_free()
		await process_frame
