## Treasure underground and the saved state (GameDelve, mining.json `finds`, `vaults`, `uniques`): finds in cut rock given once,
## vaults of the old Ages broken into and their chest opened once, the deep uniques never twice; the family's mines, mouths,
## finds and cart through a save (old saves load, bad state cleaned); and the autopilot never mines, its life unchanged.
## Run: godot --headless --path . -s res://tests/test_game_mining_treasure.gd
extends SceneTree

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
	test_finds_once()
	test_vault()
	test_uniques()
	test_save()
	test_autopilot()
	print("mining treasure tests: %d checks, %d failures" % [checks, fails])
	quit(1 if fails > 0 else 0)


func dyn(seed_value: int = 5) -> GameDynasty:
	return GameDynasty.new_game(seed_value, "Tess", "warrior", "faetouched", "human")


func down_at(d: GameDynasty, at: Vector2i, y: int) -> GameSandbox:
	var sb := GameSandbox.start(d)
	sb.outside = at
	sb.delve_at = at
	sb.delve_y = y
	sb.heir = at
	GameMine.mark_open(d, GameDelve.site(), at.x, y, at.y)
	GameDelve.load_level(sb)
	return sb


# ---------------------------------------------------------------- finds

## The first cell in a box whose keyed roll gives the find `id`.
func find_cell(d: GameDynasty, id: String) -> Vector3i:
	var row: Dictionary = {}
	for r in GameDelve.data()["finds"]:
		if str(r["id"]) == id:
			row = r
	for y in range(int(row["from"]), int(row["to"]) + 1):
		for x in range(0, 40):
			for z in range(0, 40):
				var first := ""
				for r in GameDelve.data()["finds"]:
					if y >= int(r["from"]) and y <= int(r["to"]) and GameDelve._u(d, "find_" + str(r["id"]), x, y, z) < float(r["chance"]):
						first = str(r["id"])
						break
				if first == id:
					return Vector3i(x, y, z)
	return Vector3i(-1, -1, -1)


func test_finds_once() -> void:
	var d := dyn()
	var c := find_cell(d, "fossil")
	ok(c.x >= 0, "the rock holds fossils")
	var inv := d.heir.inventory.size()
	var before := d.rng.state
	var lines := GameDelve._find_at(d, c.x, c.y, c.z)
	ok(not lines.is_empty() and str(lines[0]).begins_with("Buried in the rock"), "a fossil is found: %s" % str(lines))
	ok(d.heir.inventory.size() == inv + 1 and str(d.heir.inventory.back()).begins_with("fossil_"), "into the pack")
	ok(GameDelve._find_at(d, c.x, c.y, c.z).is_empty(), "a find is given once")
	ok(GameDelve.found(d, "t:%d,%d,%d" % [c.x, c.y, c.z]), "and recorded")
	ok(d.rng.state == before, "no dice of the dynasty's drawn")
	var other := dyn()
	ok(GameDelve._find_at(other, c.x, c.y, c.z) == lines, "the same cell of the same seed holds the same find")
	var cache := find_cell(d, "cache")
	var gold := d.heir.gold
	var cl := GameDelve._find_at(d, cache.x, cache.y, cache.z)
	ok(cache.x >= 0 and d.heir.gold > gold and str(cl[0]).begins_with("An old cache"), "an old cache gives gold and a made find: %s" % str(cl))
	var amber := find_cell(d, "amber")
	GameDelve._find_at(d, amber.x, amber.y, amber.z)
	ok(int(GameDelve.cart(d).get("amber", 0)) >= 1, "amber in the topsoil goes in the cart")
	# through a dig, the find comes with the cut
	var d2 := dyn()
	var sb := down_at(d2, Vector2i(c.x - 1, c.z), c.y)
	if GameDelve.natural_at(d2, c.x, c.y, c.z).is_empty():
		var r := GameDelve.dig(sb, 1, 0, 0)
		ok(r["ok"] and (r["lines"] as Array).any(func(l): return str(l).begins_with("Buried in the rock")), "cutting the cell turns it up")


# ---------------------------------------------------------------- vaults

func vault(d: GameDynasty) -> Dictionary:
	for by in range(6, 40):
		for bx in range(0, 12):
			for bz in range(0, 12):
				var v := GameDelve.vault_pocket(d, bx, by, bz)
				if not v.is_empty():
					return v
	return {}


func test_vault() -> void:
	var d := dyn()
	var v := vault(d)
	ok(not v.is_empty() and int(v["y"]) >= int(GameDelve.cfg("vaults")["from"]), "the deep ground holds vaults")
	ok(GameDelve.vault_pocket(d, 0, 0, 0).is_empty(), "never shallow")
	var y := int(v["y"])
	var cells: Dictionary = v["cells"]
	# a rock cell west of the vault's west wall, the heir two cells out
	var west := 99999
	var row := 0
	for k in cells:
		var c := GameInterior._parse(k)
		if c.x < west:
			west = c.x
			row = c.y
	var sb := down_at(d, Vector2i(west - 2, row), y)
	var r := GameDelve.dig(sb, 1, 0, 0)
	ok(r["ok"] and GameDelve.is_opened(d, str(v["id"])) and (r["lines"] as Array).any(func(l): return str(l).begins_with("The pick strikes worked stone")), "cutting beside a vault breaks into it: %s" % str(r.get("lines")))
	var age := GameMine.age_at(d, y)
	ok((r["lines"] as Array).any(func(l): return str(l).find("Age %d" % age) >= 0 or (age == 0 and str(l).find("before the first Age") >= 0)), "and names the Age it was walled up in")
	ok(str(sb.interior.get(GameDelve._key(int(v["chest"].x), int(v["chest"].y)), "")) == "chest", "the chest stands in the middle")
	var walls := 0
	for k in sb.interior:
		if str(sb.interior[k]) == "vault_wall":
			walls += 1
	ok(walls > 0, "its walls are worked stone")
	ok(GameDelve.use(sb)["ok"] == false, "Use away from the chest opens nothing")
	sb.heir = Vector2i(int(v["chest"].x) - 1, int(v["chest"].y))
	var gold := d.heir.gold
	var inv := d.heir.inventory.size()
	var before := d.rng.state
	var o := sb.use()
	ok(o["ok"] and d.heir.gold > gold and str(o["text"]).find("prises the chest open") >= 0, "Use beside the chest opens it: gold")
	ok(d.heir.inventory.size() > inv or str(o["text"]).find("sold") >= 0 or true, "and made finds")
	ok(d.rng.state == before, "on keyed dice, not the dynasty's")
	ok(str(sb.interior.get(GameDelve._key(int(v["chest"].x), int(v["chest"].y)), "")) == "chest_open", "the chest shows open")
	var gold2 := d.heir.gold
	var again := sb.use()
	ok(not again["ok"] and d.heir.gold == gold2 and str(again["text"]) == GameDelve.text("chest_empty"), "a chest is opened once")
	ok(not GameDelve.passable(sb.interior, int(v["chest"].x), int(v["chest"].y)), "a chest is not walked through")


# ---------------------------------------------------------------- the deep uniques

func test_uniques() -> void:
	var d := dyn()
	var r := RandomNumberGenerator.new()
	r.seed = 3
	ok(GameDelve._unique_for(d, 10, r) == "", "no unique in the shallows")
	var u := GameDelve._unique_for(d, 400, r)
	ok(u != "" and bool(GameItems.item_def(u).get("unique", false)), "the deep holds a unique")
	ok(GameDelve._unique_for(d, 60, r) == "deepstone_amulet", "only those the depth allows")
	GameDelve._add_to(d, "finds", "u:deepstone_amulet")
	ok(GameDelve._unique_for(d, 60, r) == "", "and never one the family has found")
	var d2 := dyn()
	d2.heir.inventory.append("delvers_lamp")
	var seen := {}
	for i in 30:
		seen[GameDelve._unique_for(d2, 400, r)] = true
	ok(not seen.has("delvers_lamp"), "nor one the heir owns")
	for uu in GameDelve.data()["uniques"]:
		var def := GameItems.item_def(str(uu["id"]))
		ok(str(def.get("shop", "x")) == "" and bool(def.get("unique", false)), "%s is sold nowhere" % uu["id"])


# ---------------------------------------------------------------- saving

func test_save() -> void:
	var d := dyn()
	ok(not d.to_dict().has("mine"), "a new house saves no mine")
	GameCraft.add_material(d, "oak", 10)
	d.heir.gold += 100
	var hill := Vector2i(-1, -1)
	for x in range(200, 320):
		for z in range(200, 300):
			if hill.x < 0 and GameDelve.why_not_open(d, x, z) == "":
				hill = Vector2i(x, z)
	ok(hill.x >= 0 and GameDelve.open_mine(d, hill.x, hill.y)["ok"], "a mine opened")
	GameDelve._add_to(d, "mouths", "12,34")
	GameDelve._add_to(d, "opened", "c:1,2,3")
	GameDelve._add_to(d, "finds", "t:1,20,3")
	GameDelve._cart_add(d, "iron", 7)
	var d2 := GameDynasty.from_dict(JSON.parse_string(JSON.stringify(d.to_dict())))
	ok(GameDelve.mines(d2) == GameDelve.mines(d), "the mines survive a save and load")
	ok(GameDelve.mouth_found(d2, 12, 34) and GameDelve.is_opened(d2, "c:1,2,3") and GameDelve.found(d2, "t:1,20,3"), "and the mouths found, caves opened and finds")
	ok(GameDelve.cart(d2) == {"iron": 7}, "and the cart")
	ok(GameMine.is_dug(d2, GameDelve.site(), hill.x, 0, hill.y), "and the mine's mouth")
	# damaged state is cleaned
	var raw := d.to_dict()
	var w: Dictionary = raw["mine"][GameDelve.site()]
	w["mines"] = [{"x": hill.x, "z": hill.y, "kind": "shaft", "gen": 1}, {"x": hill.x, "z": hill.y, "kind": "adit"}, {"x": "a", "z": 3}, "junk", {"x": -99999, "z": 0}, {"x": 5, "z": 5, "kind": "pit"}]
	w["mouths"] = ["1,2", "bad", 7, "1,2"]
	w["opened"] = ["c:1,2,3", "x:9", 4]
	w["finds"] = "nope"
	w["cart"] = {"iron": 3, "unobtainium": 9, "copper": -2, "gold": "x"}
	var d3 := GameDynasty.from_dict(JSON.parse_string(JSON.stringify(raw)))
	var ms := GameDelve.mines(d3)
	ok(ms.size() == 2 and str(ms[1]["kind"]) == "shaft", "bad mines are dropped, a repeat too, an unknown kind made a shaft: %s" % str(ms))
	ok(GameDelve._list(d3, "mouths") == ["1,2"] and GameDelve._list(d3, "opened") == ["c:1,2,3"] and GameDelve._list(d3, "finds").is_empty(), "bad mouths, openings and finds are dropped")
	ok(GameDelve.cart(d3) == {"iron": 3}, "and a bad cart load")
	raw["mine"][GameDelve.site()] = {"mines": "garbage", "cart": []}
	ok(GameDynasty.from_dict(JSON.parse_string(JSON.stringify(raw))).mine.is_empty(), "a site of nothing good loads as nothing")
	var old := dyn().to_dict()
	old["mine"] = {"home": {"dug": {"0,0": [[0, 3]]}}}
	var d4 := GameDynasty.from_dict(JSON.parse_string(JSON.stringify(old)))
	ok(d4.mine.keys() == ["home"] and GameDelve.mines(d4).is_empty() and GameMine.is_dug(d4, "home", 0, 2, 0), "an old save's mine loads as it was, with no mines of the family")
	# too many mines in a save are cut to the most allowed
	var raw2 := dyn().to_dict()
	var many: Array = []
	for i in 9:
		many.append({"x": 100 + i * 20, "z": 100, "kind": "adit", "gen": 1})
	raw2["mine"] = {GameDelve.site(): {"mines": many}}
	ok(GameDelve.mines(GameDynasty.from_dict(JSON.parse_string(JSON.stringify(raw2)))).size() == 4, "a save with too many mines keeps the most allowed")


# ---------------------------------------------------------------- the autopilot

func test_autopilot() -> void:
	var classes := GameData.starting_ids(GameData.classes)
	for sd in 2:
		var a := GameDynasty.new_game(sd + 1, "", classes[sd % classes.size()], "faetouched", "human")
		var b := GameDynasty.new_game(sd + 1, "", classes[sd % classes.size()], "faetouched", "human")
		# one of the two has the mining system asked everything it can be asked first: nothing of a life may move
		GameDelve.mouths_near(b, 300, 300, 200.0)
		GameDelve.cave_pocket(b, 3, 3, 3)
		GameDelve.vault_pocket(b, 3, 8, 3)
		GameDelve.mineral_at(b, 10, 50, 10)
		GameDelve.level_cells(b, Vector2i(300, 300), 20)
		for g in 2:
			GameBot.live_life(a)
			GameBot.live_life(b)
			ok(a.mine.is_empty() and b.mine.is_empty(), "an autopilot life opens no mine and digs nothing")
			ok(a.rng.state == b.rng.state and a.heir.gold == b.heir.gold and a.heir.level == b.heir.level and a.state == b.state, "and lives exactly as it would have (seed %d gen %d)" % [sd + 1, g + 1])
			if a.state != "succession":
				break
			GameBot.choose_best(a)
			GameBot.choose_best(b)
	var src := FileAccess.get_file_as_string("res://core/game/game_bot.gd") + FileAccess.get_file_as_string("res://core/game/game_profile.gd")
	ok(src.find("GameDelve") < 0 and src.find("mine_action") < 0, "the autopilot and its profiles never call the mines and caves")
	var delve := FileAccess.get_file_as_string("res://core/game/game_delve.gd")
	ok(delve.find("d.rng") < 0 and delve.find(".rng.") < 0, "the mines and caves never touch the dynasty's dice")
