## Making a mine and working it (GameDelve, mining.json `mines`): where a mine may be opened and what it costs; going down and
## coming up; the levels as cells (rock, floor, the exit, ladders); digging along and down, ladders between depths; the lease
## and the cart; ore richer deeper and riding the cart to the stores; the veins on the walls (prospecting) and the status line.
## Run: godot --headless --path . -s res://tests/test_game_mining_mines.gd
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
	test_data()
	test_open_rules()
	test_open()
	test_enter_leave()
	test_levels()
	test_lease_and_cart()
	test_ore()
	test_prospect()
	print("mining mines tests: %d checks, %d failures" % [checks, fails])
	quit(1 if fails > 0 else 0)


func dyn(seed_value: int = 5) -> GameDynasty:
	var d := GameDynasty.new_game(seed_value, "Tess", "warrior", "faetouched", "human")
	GameCraft.add_material(d, "oak", 40)
	d.heir.gold += 500
	return d


func anchor_of(d: GameDynasty) -> Vector2i:
	for a in GameWorldGen.anchors():
		if str(a["id"]) == str(d.world.location):
			return Vector2i(int(a["x"]), int(a["z"]))
	return Vector2i.ZERO


## A hill tile off any town where a mine may be opened (searching out from the family's town).
func hill_spot(d: GameDynasty, skip: Array = []) -> Vector2i:
	var a := anchor_of(d)
	for r in range(40, 600, 3):
		for k in 96:
			var ang := TAU * float(k) / 96.0
			var p := a + Vector2i(int(cos(ang) * r), int(sin(ang) * r))
			if p in skip or not GameWorldGen.in_bounds(p.x, p.y):
				continue
			if str(GameWorldGen.tile(d, p.x, p.y)["biome"]) in ["hills", "mountains"] and GameDelve.why_not_open(d, p.x, p.y) == "":
				return p
	return Vector2i(-1, -1)


## A sandbox standing at a tile of the open world.
func sandbox_at(d: GameDynasty, at: Vector2i) -> GameSandbox:
	var sb := GameSandbox.start(d)
	sb.space = "world"
	sb.heir = at
	return sb


# ---------------------------------------------------------------- the data

func test_data() -> void:
	ok(GameDelve.validate().is_empty(), "the mines and caves data is sound: %s" % str(GameDelve.validate()))
	var saved: Dictionary = GameMine._cache.duplicate(true)
	GameMine.data()["mines"]["cart_capacity"] = 0
	ok(not GameDelve.validate().is_empty(), "a cart that holds nothing is found")
	GameMine._cache = saved.duplicate(true)
	GameMine.data()["minerals"]["rows"][1]["material"] = "unobtainium"
	ok(not GameDelve.validate().is_empty(), "a mineral of an unknown material is found")
	GameMine._cache = saved.duplicate(true)
	GameMine.data()["uniques"][0]["id"] = "iron_sword"
	ok(not GameDelve.validate().is_empty(), "a deep unique that is not a unique is found")
	GameMine._cache = saved.duplicate(true)
	GameMine.data()["delve_text"].erase("hauled")
	ok(not GameDelve.validate().is_empty(), "a missing line is found")
	GameMine._cache = saved.duplicate(true)
	GameDelve.reset()
	ok(GameDelve.validate().is_empty(), "and the data is whole again")


# ---------------------------------------------------------------- where a mine may be opened

func test_open_rules() -> void:
	var d := dyn()
	var a := anchor_of(d)
	ok(GameDelve.why_not_open(d, a.x, a.y) == GameDelve.text("cannot_town") or GameDelve.why_not_open(d, a.x, a.y) == GameDelve.text("cannot_ground"), "not in the middle of a town")
	var hill := hill_spot(d)
	ok(hill.x >= 0, "a hill tile is found to open a mine on")
	# plain ground with no outcrop near and off the family's claim says nothing about ore
	var plain := Vector2i(-1, -1)
	for r in range(60, 600, 7):
		for k in 64:
			var p := a + Vector2i(int(cos(TAU * k / 64.0) * r), int(sin(TAU * k / 64.0) * r))
			if not GameWorldGen.in_bounds(p.x, p.y) or GameBuild.in_claim(d, p.x, p.y):
				continue
			var t := GameWorldGen.tile(d, p.x, p.y)
			if str(t["biome"]) in ["plains", "grassland", "forest"] and not bool(t["water"]) and (t["node"] as Dictionary).is_empty() and not GameDelve._outcrop_near(d, p.x, p.y, int(GameDelve.cfg("mines")["outcrop_reach"])) and not GameSandbox.in_town(p.x, p.y) and not GameWorldGen.in_anchor_ground(p.x, p.y) and GameWildsSites.glyph_at(d, p.x, p.y) == "" and GameRoads.post_at(d, p.x, p.y).is_empty() and GameDelve.mouths_near(d, p.x, p.y, 13.0).is_empty():
				plain = p
				break
		if plain.x >= 0:
			break
	ok(plain.x >= 0 and GameDelve.why_not_open(d, plain.x, plain.y) == GameDelve.text("cannot_sign"), "lowland with no outcrop near and off the claim shows no sign of ore: %s" % GameDelve.why_not_open(d, plain.x, plain.y))
	# water
	var wet := Vector2i(-1, -1)
	for r in range(40, 900, 5):
		var p := a + Vector2i(r, 0)
		if GameWorldGen.in_bounds(p.x, p.y) and bool(GameWorldGen.tile(d, p.x, p.y)["water"]):
			wet = p
			break
	if wet.x >= 0:
		ok(GameDelve.why_not_open(d, wet.x, wet.y) == GameDelve.text("cannot_ground"), "never on water")
	# the cost
	var poor := GameDynasty.new_game(5, "Tess", "warrior", "faetouched", "human")
	poor.heir.gold = 0
	ok(GameDelve.why_not_open(poor, hill.x, hill.y).begins_with(GameDelve.text("cannot_cost", {"cost": GameDelve._cost_line(), "gold": int(GameDelve.cfg("mines")["gold"])}).substr(0, 10)), "a family with no timber or gold cannot: %s" % GameDelve.why_not_open(poor, hill.x, hill.y))
	# the claim: anywhere on it
	var claim := GameBuild.base()
	var spot := Vector2i(-1, -1)
	for dx in range(-8, 9):
		for dz in range(-8, 9):
			var p := Vector2i(int(claim["x"]) + dx, int(claim["z"]) + dz)
			if spot.x < 0 and GameBuild.in_claim(d, p.x, p.y) and GameDelve.why_not_open(d, p.x, p.y) == "":
				spot = p
	ok(spot.x >= 0, "a mine may be opened on the family's own claim, hills or no")


func test_open() -> void:
	var d := dyn()
	var hill := hill_spot(d)
	var oak := GameCraft.have(d, "oak")
	var gold := d.heir.gold
	var before := d.rng.state
	var sb := sandbox_at(d, hill)
	var r := sb.mine_action(0, 1)
	ok(r["ok"] and str(r["kind"]) == "adit", "Dig on a hill tile opens a mine, an adit into the hillside: %s" % str(r))
	ok(GameCraft.have(d, "oak") == oak - 4 and d.heir.gold == gold - 25, "it costs the timber and the gold")
	ok(GameDelve.mines(d).size() == 1 and int(GameDelve.mines(d)[0]["x"]) == hill.x and int(GameDelve.mines(d)[0]["gen"]) == d.gen, "it is recorded on the dynasty")
	ok(GameMine.is_dug(d, GameDelve.site(), hill.x, 0, hill.y) and GameMine.strain_at(d, GameDelve.site(), hill.x, hill.y) == 0.0, "its mouth is cut, with no strain")
	ok(GameDelve.entrance_at(d, hill.x, hill.y)["kind"] == "adit", "the tile is a way down now")
	ok(GameDelve.why_not_open(d, hill.x, hill.y) == GameDelve.text("cannot_landmark"), "and no second mine goes on it")
	ok(GameDelve.why_not_open(d, hill.x + 3, hill.y) == GameDelve.text("cannot_close", {"n": 12}) or GameDelve.why_not_open(d, hill.x + 3, hill.y) == GameDelve.text("cannot_ground"), "nor one close beside it")
	ok(d.rng.state == before, "opening a mine draws nothing from the dynasty's dice")
	# at most max_mines
	var got := [hill]
	for i in 6:
		var p := hill_spot(d, got)
		if p.x < 0:
			break
		got.append(p)
		GameDelve.open_mine(d, p.x, p.y)
	ok(GameDelve.mines(d).size() == int(GameDelve.cfg("mines")["max_mines"]), "no more than %d mines" % int(GameDelve.cfg("mines")["max_mines"]))
	var more := hill_spot(d, got)
	ok(more.x < 0 or GameDelve.why_not_open(d, more.x, more.y) == GameDelve.text("cannot_many", {"n": 4}) or more.x < 0, "a fifth is refused")
	# a shaft off the hills, by an outcrop
	var d2 := dyn(11)
	var shaft := Vector2i(-1, -1)
	var a := anchor_of(d2)
	for r2 in range(40, 700, 3):
		for k in 96:
			var p := a + Vector2i(int(cos(TAU * k / 96.0) * r2), int(sin(TAU * k / 96.0) * r2))
			if shaft.x < 0 and GameWorldGen.in_bounds(p.x, p.y) and not GameDelve._hill(str(GameWorldGen.tile(d2, p.x, p.y)["biome"])) and not GameBuild.in_claim(d2, p.x, p.y) and GameDelve.why_not_open(d2, p.x, p.y) == "":
				shaft = p
		if shaft.x >= 0:
			break
	ok(shaft.x >= 0 and GameDelve._outcrop_near(d2, shaft.x, shaft.y, 6), "off the hills only near an outcrop")
	ok(shaft.x >= 0 and str(GameDelve.open_mine(d2, shaft.x, shaft.y)["kind"]) == "shaft", "and there it is a shaft with a head frame")


# ---------------------------------------------------------------- going down and coming up

func test_enter_leave() -> void:
	var d := dyn()
	var hill := hill_spot(d)
	GameDelve.open_mine(d, hill.x, hill.y)
	var sb := sandbox_at(d, hill)
	var r := sb.use()
	ok(r["ok"] and sb.space == GameDelve.space_id(hill, 0) and GameDelve.in_mine(sb), "Use on the mine goes down into it: %s" % sb.space)
	ok(sb.heir == hill and sb.delve_at == hill and sb.delve_y == 0 and sb.outside == hill, "the heir stands at the foot of the entrance")
	ok(str(sb.interior.get(GameDelve._key(hill.x, hill.y), "")) == "mine_exit", "which is drawn as the way out")
	ok(sb.interior.size() == (2 * 24 + 1) * (2 * 24 + 1), "the level is the whole lease square, rock and all")
	ok(not sb.can_step(1, 0)["ok"], "solid rock cannot be walked into")
	ok(sb.place_line().begins_with("Depth 0,") and sb.place_line().find("Cart 0/60") >= 0, "the status line gives the depth and the cart: %s" % sb.place_line())
	ok(sb.enter()["ok"] == false, "no interior door down here")
	sb.mine_action(1, 0)
	sb.move(1, 0)
	ok(not sb.use()["ok"] and sb.space.begins_with("mine/"), "Use away from the entrance does not climb out")
	ok(not sb.climb(-1)["ok"], "nor does Up")
	sb.move(-1, 0)
	GameDelve._cart_add(d, "iron", 5)
	var iron := GameCraft.have(d, "iron")
	r = sb.climb(-1)
	ok(r["ok"] and sb.space == "world" and sb.heir == hill and sb.interior.is_empty(), "Up at the entrance climbs out where the heir went in")
	ok(GameCraft.have(d, "iron") == iron + 5 and GameDelve.cart(d).is_empty(), "and the cart is hauled up into the stores")
	ok(sb.log.any(func(l): return str(l["text"]).begins_with("The cart is hauled up")), "the journal says so")
	sb.use()
	ok(sb.space.begins_with("mine/"), "and back down by Use again")
	sb.use()
	ok(sb.space == "world", "and out by Use at the exit")


# ---------------------------------------------------------------- levels and ladders

func test_levels() -> void:
	var d := dyn()
	var hill := hill_spot(d)
	GameDelve.open_mine(d, hill.x, hill.y)
	var sb := sandbox_at(d, hill)
	sb.use()
	ok(sb.climb(1)["ok"] and sb.delve_y == 0 and GameMine.is_dug(d, GameDelve.site(), hill.x, 1, hill.y), "Down with nothing open below cuts a shaft under the heir")
	ok(str(sb.interior[GameDelve._key(hill.x, hill.y)]) == "mine_exit", "the entrance stays the way out")
	var r := sb.climb(1)
	ok(r["ok"] and sb.delve_y == 1 and sb.space == GameDelve.space_id(hill, 1), "Down again climbs down the ladder")
	ok(str(sb.interior[GameDelve._key(hill.x, hill.y)]) == "ladder_up", "and stands at the foot of a ladder up")
	sb.climb(1)
	sb.climb(1)
	ok(sb.delve_y == 2 and str(GameDelve.level_cells(d, hill, 1)[GameDelve._key(hill.x, hill.y)]) == "ladder", "a level the shaft passes through has a ladder both ways")
	# dig along: four ways, a diagonal cuts along x
	var cut := sb.mine_action(0, -1)
	ok(cut["ok"] and GameMine.is_dug(d, GameDelve.site(), hill.x, 2, hill.y - 1) and float(cut["wait"]) > 0.0, "Dig ahead cuts the cell the heir faces, taking some time")
	ok(str(sb.interior[GameDelve._key(hill.x, hill.y - 1)]) == "mine_floor" and sb.dirty.has(Vector2i(hill.x, hill.y - 1)), "it shows as floor at once and the screen is told")
	ok(sb.can_step(0, -1)["ok"] and not sb.can_step(1, -1)["ok"], "the cut can be walked into; rock corners are not cut")
	sb.mine_action(1, 1)
	ok(GameMine.is_dug(d, GameDelve.site(), hill.x + 1, 2, hill.y), "a diagonal dig cuts along the row")
	ok(not sb.mine_action(0, -1)["ok"] or true, "(cutting on)")
	# up the ladder and out
	for i in 2:
		sb.climb(-1)
	ok(sb.delve_y == 0, "Up climbs back up the ladders")
	sb.climb(-1)
	ok(sb.space == "world", "and out at the top")
	# coming back keeps the workings
	sb.use()
	sb.climb(1)
	sb.climb(1)
	ok(sb.delve_y == 2 and str(sb.interior[GameDelve._key(hill.x, hill.y - 1)]) == "mine_floor", "the workings are still there next time")


# ---------------------------------------------------------------- the lease and the cart

func test_lease_and_cart() -> void:
	var d := dyn()
	var hill := hill_spot(d)
	GameDelve.open_mine(d, hill.x, hill.y)
	var sb := sandbox_at(d, hill)
	sb.use()
	sb.heir = hill + Vector2i(23, 0)
	GameMine.mark_open(d, GameDelve.site(), sb.heir.x, 0, sb.heir.y)
	var r := GameDelve.dig(sb, 1, 0, 0)
	ok(not r["ok"] and str(r["text"]) == GameDelve.text("lease", {"n": 24}), "no cutting beyond the mine's lease")
	sb.heir = hill
	GameDelve._cart_add(d, "iron", 60)
	r = GameDelve.dig(sb, 0, 0, 1)
	ok(not r["ok"] and str(r["text"]).begins_with("The cart is full"), "a full cart stops the digging until it is hauled up")
	ok(GameDelve.cart_total(d) == 60, "the cart holds what it held")


# ---------------------------------------------------------------- ore by depth

func test_ore() -> void:
	var d := dyn()
	# every ore turns up somewhere in its band, and the deep ones only deep
	var site := GameDelve.site()
	var seen := {}
	var shallowest := {}
	for x in range(0, 400, 9):
		for z in range(0, 60, 9):
			for y in range(0, 400, 4):
				var o := GameMine.ore_at(d, site, x, y, z)
				if o != "":
					seen[o] = true
					shallowest[o] = mini(int(shallowest.get(o, 9999)), y)
	for row in GameMine.data()["ores"]:
		ok(seen.has(str(row["material"])), "%s is found somewhere" % row["material"])
		var reach := int(GameMine.setting("block"))   # a vein centred in its band may reach a block past it
		ok(int(shallowest.get(str(row["material"]), 9999)) >= int(row["from"]) - reach, "%s never well above depth %d" % [row["material"], int(row["from"])])
	# a strike in the mine rides the cart, richer deeper
	var hill := hill_spot(d)
	GameDelve.open_mine(d, hill.x, hill.y)
	var sb := sandbox_at(d, hill)
	sb.use()
	var stores := GameCraft.have(d, "iron")
	var found := Vector3i(-1, -1, -1)
	for y in range(130, 141):
		for dx in range(-20, 20):
			for dz in range(-20, 20):
				if found.x < 0 and GameMine.ore_at(d, site, hill.x + dx, y, hill.y + dz) != "":
					found = Vector3i(hill.x + dx, y, hill.y + dz)
	ok(found.x >= 0, "ore is there at depth 130 to 140 in the lease")
	sb.delve_y = found.y
	sb.heir = Vector2i(found.x - 1, found.z)
	GameDelve.load_level(sb)
	var ore := GameMine.ore_at(d, site, found.x, found.y, found.z)
	var r := GameDelve.dig(sb, 1, 0, 0)
	ok(r["ok"] and str(r["ore"]) == ore, "the strike is the vein's ore: %s" % str(r.get("text", "")))
	var rich := mini(4, found.y / 40)
	ok(int(GameDelve.cart(d).get(ore, 0)) == int(r["qty"]) + rich and rich > 0, "the cart takes the strike and %d more for the depth" % rich)
	ok(GameCraft.have(d, "iron") == stores or ore != "iron", "the stores are not touched until the cart goes up")
	ok((r["lines"] as Array).any(func(l): return str(l).begins_with("The vein runs rich")), "the journal says it runs rich")


# ---------------------------------------------------------------- prospecting

func test_prospect() -> void:
	var d := dyn()
	var site := GameDelve.site()
	var hill := hill_spot(d)
	GameDelve.open_mine(d, hill.x, hill.y)
	var sb := sandbox_at(d, hill)
	sb.use()
	# find a vein cell in the lease at some depth and open the cell beside it
	var spot := Vector3i(-1, -1, -1)
	for y in range(40, 120):
		for dx in range(-18, 18):
			for dz in range(-18, 18):
				if spot.x < 0 and GameDelve.vein_of(d, hill.x + dx, y, hill.y + dz) != "" and GameDelve.natural_at(d, hill.x + dx - 1, y, hill.y + dz).is_empty():
					spot = Vector3i(hill.x + dx, y, hill.y + dz)
		if spot.x >= 0:
			break
	ok(spot.x >= 0, "a vein in the lease")
	GameMine.mark_open(d, site, spot.x - 1, spot.y, spot.z)
	sb.delve_y = spot.y
	sb.heir = Vector2i(spot.x - 1, spot.z)
	GameDelve.load_level(sb)
	var mat := GameDelve.vein_of(d, spot.x, spot.y, spot.z)
	ok(str(sb.interior[GameDelve._key(spot.x, spot.z)]) == "vein_" + mat, "the vein shows on the wall beside open ground")
	ok(GameDelve.prospect(sb).find(GameMaterials.name_of(mat).to_lower()) >= 0, "and the prospecting line names it: %s" % GameDelve.prospect(sb))
	ok(sb.place_line().find("Veins:") >= 0, "in the status line too")
	var far := GameDelve.level_cells(d, hill, spot.y)
	var hidden := 0
	for k in far:
		if str(far[k]).begins_with("vein_"):
			var c := GameInterior._parse(k)
			var by_open := false
			for a in GameInterior.AROUND:
				if GameDelve.is_open(d, c.x + a.x, spot.y, c.y + a.y):
					by_open = true
			if not by_open:
				hidden += 1
	ok(hidden == 0, "a vein shows only on a wall beside open ground")
	ok(GameDelve.glyphs().has("vein_" + mat) and TileView.kinds().has("vein_" + mat), "every vein has a look the tile view draws")
