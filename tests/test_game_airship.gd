## Airships (GameAirship; data/world/airships.json): a hull is bought at the shipwright for gold or built there from the stores and a fee, at
## shop prices; every town has a mooring mast that is a pure function of the town, on its cleared ground and off buildings, walls, doors and
## road posts on every seed tried; Use at the mast opens the airship panel; a flight from the town the ship is moored at pays the upkeep,
## runs the world clock faster than a coach, sets the heir down beside the far mast with the party, moves the mooring and takes a pin off;
## the ship saves only when owned and old or damaged saves load; no die of the dynasty's is drawn, and the autopilot never meets any of it.
## Run: godot --headless --path . -s res://tests/test_game_airship.gd
extends SceneTree

const AirshipPanel := preload("res://ui/play/airship_panel.gd")
const ShopPanel := preload("res://ui/play/shop_panel.gd")
const WorldMapPanel := preload("res://ui/play/world_map_panel.gd")
const GameApp := preload("res://ui/play/game_app.gd")
const UiSettings := preload("res://ui/play/ui_settings.gd")
const GraphicsSettings := preload("res://ui/play/graphics_settings.gd")

var checks := 0
var fails := 0


func ok(cond: bool, what: String) -> void:
	checks += 1
	if not cond:
		fails += 1
		print("FAIL: ", what)


func _init() -> void:
	_run.call_deferred()


func _frames(n: int = 3) -> void:
	for i in n:
		await process_frame


func _run() -> void:
	GameData.load_all()
	UiSettings.path = "user://test_airship_settings.cfg"
	GraphicsSettings.set_world_view("top")
	test_data()
	test_breaks()
	test_masts()
	test_buy()
	test_build()
	test_fly()
	test_refusals()
	test_save()
	test_autopilot_never_meets_it()
	test_art()
	await test_panel()
	await test_shop_panel()
	await test_map_card()
	await test_screen_opens_it()
	print("airship tests: %d checks, %d failures" % [checks, fails])
	quit(1 if fails > 0 else 0)


func _fresh(place: String = "brinehaven", seed_value: int = 7) -> GameDynasty:
	var d := GameDynasty.new_game(seed_value, "Tess", "warrior", "faetouched", "human")
	d.pending_event = {}
	d.heir.gold = 100000
	d.world.location = place
	_hour(d, 12.0)
	return d


func _hour(d: GameDynasty, hour: float) -> void:
	var day := float(GameDay.setting("day_seconds"))
	d.world_seconds = fposmod(hour / 24.0 - float(GameDay.setting("start_phase")), 1.0) * day


## A sandbox with the heir beside a town's mast, the ship (if `kind`) moored there.
func _at_mast(town: String, kind: String = "skiff", d: GameDynasty = null) -> GameSandbox:
	d = _fresh(town) if d == null else d
	if kind != "":
		d.airship = {"kind": kind, "name": "Lark", "moored": town}
	var s := GameSandbox.start(d)
	s.creatures.clear()
	s.heir = GameAirship.arrival(town)
	s._arrive()
	return s


# ---------------------------------------------------------------- the data

func test_data() -> void:
	ok(GameAirship.validate().is_empty(), "airships.json is sound: %s" % str(GameAirship.validate()))
	ok(GameAirship.hulls().size() >= 2, "there are hulls to choose (%d)" % GameAirship.hulls().size())
	for t in GameTown.towns():
		ok(GameAirship.mast(str(t)) != GameAirship.NONE, "%s has a mooring mast" % t)
	ok(not GameAirship.row("shipwright").is_empty() and "brinehaven" in GameShops.def("shipwright")["towns"], "the Brinehaven shipwright sells them")
	for h in GameAirship.hulls():
		ok(GameTravelTime.days_per_tile("airship", GameAirship.pace(str(h["id"]))) < GameTravelTime.days_per_tile("coach"), "a %s flies faster than a coach" % h["name"])


func test_breaks() -> void:
	var good := GameAirship.data().duplicate(true)
	var cases := {
		"no hulls": func(t): t.erase("hulls"),
		"slow hull": func(t): t["hulls"][0]["pace"] = 5.0,
		"unknown material": func(t): t["hulls"][0]["build"]["materials"]["moonrock"] = 4,
		"bad colour": func(t): t["hulls"][1]["look"]["stripe"] = "not a colour",
		"twice": func(t): t["hulls"][1]["id"] = t["hulls"][0]["id"],
		"mast on a building": func(t): t["masts"]["hearthmere"] = _building_offset("hearthmere"),
		"mast on the anchor": func(t): t["masts"]["ironford"] = [0, 0],
		"mast off the ground": func(t): t["masts"]["kingshold"] = [80, 0],
		"town without a mast": func(t): t["masts"].erase("brinehaven"),
		"mast of no town": func(t): t["masts"]["nowhere"] = [1, 1],
		"arrive far": func(t): t["settings"]["arrive"] = [3, 3],
		"no text": func(t): t["text"].erase("flown"),
		"no shop": func(t): t["settings"]["shop"] = "bakery",
	}
	for name in cases:
		var t := good.duplicate(true)
		cases[name].call(t)
		ok(not GameAirship.problems(t).is_empty(), "the validator catches: %s" % name)
	ok(GameAirship.problems(good).is_empty(), "and the good table passes")


func _building_offset(town: String) -> Array:
	var b: Dictionary = GameTown.buildings(town)[0]
	var a := GameTravel.anchor_tile(town)
	return [int(b["x"]) + 1 - a.x, int(b["z"]) + 1 - a.y]


func test_masts() -> void:
	for sd in [3, 9, 33, 55, 101]:
		var d := _fresh("brinehaven", sd)
		var doors := {}   # (the buildings of this seed's towns: a new game's places are laid out by its seed)
		for b in GameTown.all():
			doors[b["door"]] = true
		var posts := {}
		for p in GameRoads.posts(d):
			posts[Vector2i(int(p["x"]), int(p["z"]))] = true
		var ground := GamePath.world_ground(d)
		for t in GameTown.towns():
			var m := GameAirship.mast(str(t))
			var land := GameAirship.arrival(str(t))
			var good := true
			for tile in [m, land]:
				if GameTravel.town_at(tile.x, tile.y) != str(t) or GameTown.blocks(tile.x, tile.y) or GameWalls.kind_at(tile.x, tile.y) != "" or doors.has(tile) or posts.has(tile):
					good = false
				if not GamePath.passable(ground, Vector3i(tile.x, -1, tile.y), {"water": false, "ignore_blocks": false}):
					good = false
			ok(good, "the mast of %s and the tile beside it are clear town ground on the seed %d" % [t, sd])
		ok(GameAirship.mast("hearthmere") == GameTravel.anchor_tile("hearthmere") + Vector2i(15, 4), "a mast is a pure function of its town")
	var s := _at_mast("hearthmere", "")
	var r := s.use()
	ok(str(r.get("open", "")) == "airship" and str(r["town"]) == "hearthmere", "Use beside the mast opens the airship panel: %s" % str(r))
	ok(str(r["text"]).contains("not here"), "and an empty mast says the ship is not here: %s" % r["text"])
	s.heir = GameAirship.mast("hearthmere")
	ok(str(s.use().get("open", "")) == "airship", "standing on the mast tile works too")
	s.heir = GameAirship.mast("hearthmere") + Vector2i(4, 0)
	ok(str(s.use().get("open", "")) != "airship", "a few tiles off it does not")


# ---------------------------------------------------------------- getting one

func test_buy() -> void:
	var d := _fresh("hearthmere")
	var rng := d.rng.state
	var r := GameAirship.buy(d, "skiff")
	ok(not bool(r["ok"]) and str(r["text"]) == GameAirship.text("no_shop"), "no shipwright in Hearthmere: %s" % r["text"])
	d.world.location = "brinehaven"
	_hour(d, 23.0)
	r = GameAirship.buy(d, "skiff")
	ok(not bool(r["ok"]) and str(r["text"]) == GameShops.shut_line(d, "shipwright"), "the shipwright keeps its hours: %s" % r["text"])
	_hour(d, 12.0)
	ok(not bool(GameAirship.buy(d, "zeppelin")["ok"]), "an unknown hull is refused")
	d.heir.gold = 10
	r = GameAirship.buy(d, "skiff")
	ok(not bool(r["ok"]) and str(r["text"]).contains("gold"), "too little gold is refused: %s" % r["text"])
	ok(d.airship.is_empty() and d.heir.gold == 10, "and nothing changed")
	d.heir.gold = 100000
	var price := GameAirship.price(d, "skiff")
	ok(price == maxi(1, int(round(float(GameAirship.hull("skiff")["price"]) * GameItems.price_mult(d)))), "the price is the hull's at shop prices")
	r = GameAirship.buy(d, "skiff")
	ok(bool(r["ok"]) and d.heir.gold == 100000 - price, "buying a skiff takes its price (%d): %s" % [price, r["text"]])
	ok(d.airship["kind"] == "skiff" and d.airship["moored"] == "brinehaven" and str(d.airship["name"]) != "", "the family owns it, moored at Brinehaven: %s" % str(d.airship))
	ok(str(r["text"]).contains(str(d.airship["name"])), "the line names her")
	r = GameAirship.buy(d, "galleon")
	ok(not bool(r["ok"]) and str(r["text"]).contains(str(d.airship["name"])), "a second ship is refused: %s" % r["text"])
	ok(d.rng.state == rng, "no dice are drawn")
	var later := _fresh()
	later.gen = 12
	ok(GameAirship.price(later, "skiff") > price, "prices rise with the generations as a shop's do")
	ok(GameAirship.name_for(d, "skiff") == GameAirship.name_for(d, "skiff"), "a ship's name is the same for the same house (no dice)")


func test_build() -> void:
	var d := _fresh()
	var r := GameAirship.build(d, "skiff")
	ok(not bool(r["ok"]) and str(r["text"]).contains("lack"), "with empty stores a hull cannot be built: %s" % r["text"])
	var mats: Dictionary = GameAirship.hull("skiff")["build"]["materials"]
	for m in mats:
		GameCraft.add_material(d, str(m), int(mats[m]) + 3)
	var gold := d.heir.gold
	var fee := GameAirship.build_fee(d, "skiff")
	var rng := d.rng.state
	r = GameAirship.build(d, "skiff")
	ok(bool(r["ok"]), "with the materials and the fee it is built: %s" % r["text"])
	ok(d.heir.gold == gold - fee and fee < GameAirship.price(d, "skiff"), "the fee is paid (%d), less than buying" % fee)
	var left := true
	for m in mats:
		left = left and GameCraft.have(d, str(m)) == 3
	ok(left, "the materials come out of the stores")
	ok(d.airship["kind"] == "skiff" and d.airship["moored"] == "brinehaven", "and the skiff rides at Brinehaven")
	ok(d.rng.state == rng, "no dice are drawn")
	var poor := _fresh()
	for m in mats:
		GameCraft.add_material(poor, str(m), int(mats[m]))
	poor.heir.gold = 1
	ok(not bool(GameAirship.build(poor, "skiff")["ok"]) and GameCraft.have(poor, str(mats.keys()[0])) == int(mats.values()[0]), "without the fee nothing is built or spent")


# ---------------------------------------------------------------- flying

func test_fly() -> void:
	var s := _at_mast("brinehaven")
	var d := s.d
	d.party.members.append({"id": "bren_cask", "name": GameParty.def("bren_cask")["name"], "hp": 1, "mp": 0, "level": 10, "gen": 1, "due": 0.0, "battles": 0, "hired_gen": 1, "diseases": []})
	d.party.history["bren_cask"] = {"name": "Bren Cask", "status": "serving", "gen": 1, "first_gen": 1, "battles": 0, "fallen": [], "line": 0, "past": [], "born": d.world.year - 30.0, "rolled": d.world.year}
	s.companions = GameCompanions.agents_for(d, float(s.heir.x) + 0.5, float(s.heir.y) + 0.5)
	s.creatures.append(GameBehaviour.new_agent(900, "wolf", float(s.heir.x) + 5.5, float(s.heir.y) + 0.5))
	GameTravel.set_pin(d, "kingshold")
	d.clock_carry = 0.0
	var gold := d.heir.gold
	var upkeep := GameAirship.upkeep(d, "skiff")
	var secs := GameAirship.seconds(d, "brinehaven", "kingshold")
	var before := d.world_seconds
	var rng := d.rng.state
	var r := s.fly_airship("kingshold")
	ok(bool(r["ok"]), "the skiff flies from Brinehaven to Kingshold: %s" % r["text"])
	ok(d.heir.gold == gold - upkeep, "the upkeep is paid (%d)" % upkeep)
	ok(absf((d.world_seconds - before) - secs) < 0.001 and secs > 0.0, "the world clock runs %.2f seconds" % secs)
	ok(secs < GameTravel.seconds(GameAirship.mast("brinehaven"), "kingshold"), "faster than a coach would take")
	ok(s.heir == GameAirship.arrival("kingshold"), "the heir is set down beside the Kingshold mast")
	ok(d.airship["moored"] == "kingshold", "the ship is moored there now")
	ok(d.world.location == "kingshold" and GameTravel.town_at(s.heir.x, s.heir.y) == "kingshold", "Kingshold is the family's place")
	ok(d.map_pin.is_empty(), "the pin on Kingshold came off")
	ok(s.companions.size() == 1 and Vector2(float(s.companions[0]["x"]), float(s.companions[0]["z"])).distance_to(s.heir_point()) < 3.0, "the companion stands beside the heir")
	ok(not s.creatures.any(func(a): return int(a["uid"]) == 900), "the creature of the old place is left behind")
	ok(d.rng.state == rng, "no dice are drawn")
	ok(str(s.log[s.log.size() - 1]["text"]).contains("Kingshold"), "the log says so")
	ok(s.can_step(0, 1)["ok"] or s.can_step(0, -1)["ok"] or s.can_step(1, 0)["ok"] or s.can_step(-1, 0)["ok"], "and the heir can step on from there")
	# and on, by night (the gates are shut, but a mast is inside the wall)
	_hour(d, 1.0)
	var r2 := s.fly_airship("hearthmere")
	ok(bool(r2["ok"]) and s.heir == GameAirship.arrival("hearthmere") and d.airship["moored"] == "hearthmere", "it flies by night too")
	var routes := GameAirship.routes(s)
	ok(routes.size() == GameTown.towns().size() - 1 and routes.all(func(e): return str(e["why"]) == "" and float(e["days"]) > 0.0 and int(e["gold"]) == upkeep), "from there it can fly to every other town: %s" % str(routes))


func test_refusals() -> void:
	# no ship
	var s := _at_mast("hearthmere", "")
	var r := s.fly_airship("kingshold")
	ok(not bool(r["ok"]) and str(r["text"]).contains("Brinehaven"), "with no ship it says where to get one: %s" % r["text"])
	# moored elsewhere
	s = _at_mast("hearthmere")
	s.d.airship["moored"] = "ironford"
	r = s.fly_airship("kingshold")
	ok(not bool(r["ok"]) and str(r["text"]).contains("Ironford"), "a ship moored elsewhere: says where: %s" % r["text"])
	ok(GameAirship.routes(s).all(func(e): return str(e["why"]).contains("Ironford")), "and every route says so")
	# the same town, an unknown one
	s = _at_mast("hearthmere")
	ok(not bool(s.fly_airship("hearthmere")["ok"]), "not to the town the ship is at")
	ok(not bool(s.fly_airship("whisperwood")["ok"]) and not bool(s.fly_airship("nowhere")["ok"]), "nor to a place that is no town")
	# gold
	s.d.heir.gold = 0
	r = s.fly_airship("kingshold")
	ok(not bool(r["ok"]) and str(r["text"]).contains("gold"), "the upkeep must be paid: %s" % r["text"])
	s.d.heir.gold = 1000
	# out of town, indoors, upstairs, an event waiting
	var heir := s.heir
	s.heir = GameTravel.anchor_tile("hearthmere") + Vector2i(60, 0)
	ok(not bool(s.fly_airship("kingshold")["ok"]), "not from outside the town")
	s.heir = heir
	s.space = "world/hearthmere/forge"
	ok(not bool(s.fly_airship("kingshold")["ok"]), "not from indoors")
	s.space = "world"
	s.heir_y = GameBuild.SURFACE - 1
	ok(not bool(s.fly_airship("kingshold")["ok"]), "not from upstairs")
	s.heir_y = GameBuild.SURFACE
	s.d.pending_event = {"id": "x"}
	ok(not bool(s.fly_airship("kingshold")["ok"]), "not with an event waiting")
	s.d.pending_event = {}
	var gold := s.d.heir.gold
	ok(bool(s.fly_airship("kingshold")["ok"]) and s.d.heir.gold < gold, "and once all is well it flies")


# ---------------------------------------------------------------- saving

func test_save() -> void:
	var d := _fresh()
	ok(not d.to_dict().has("airship"), "no ship: nothing saved (old saves and golden digests are as they were)")
	GameAirship.buy(d, "galleon")
	var saved := d.to_dict()
	ok(saved.has("airship"), "a ship is saved")
	var back := GameDynasty.from_dict(JSON.parse_string(JSON.stringify(saved)))
	ok(back.airship == d.airship, "and loads back: %s" % str(back.airship))
	var old := d.to_dict()
	old.erase("airship")
	var o := GameDynasty.from_dict(JSON.parse_string(JSON.stringify(old)))
	ok(o != null and o.airship.is_empty(), "an old save with no ship loads, with none")
	for bad in [{"kind": "zeppelin", "name": "X", "moored": "kingshold"}, {"kind": "skiff", "name": "X", "moored": "whisperwood"}, {"kind": "skiff", "name": "X", "moored": "nowhere"},
			{"kind": "skiff", "name": "", "moored": "kingshold"}, {"kind": "skiff", "name": 4, "moored": "kingshold"}, {"kind": "skiff"}, "skiff", 5, [1], null]:
		var s := d.to_dict()
		s["airship"] = bad
		var g := GameDynasty.from_dict(JSON.parse_string(JSON.stringify(s)))
		ok(g != null and g.airship.is_empty(), "a damaged ship loads as none: %s" % str(bad))


# ---------------------------------------------------------------- the autopilot

func test_autopilot_never_meets_it() -> void:
	var allowed := ["game_airship.gd", "game_sandbox.gd", "game_dynasty.gd", "game_far_travel.gd", "game_town_plan.gd"]   # (a town plan only keeps the mast's ground free)
	var offenders: Array = []
	for f in DirAccess.get_files_at("res://core/game/"):
		if f.get_extension() != "gd" or f in allowed:
			continue
		if FileAccess.get_file_as_string("res://core/game/" + f).contains("GameAirship"):
			offenders.append(f)
	ok(offenders.is_empty(), "no rule of a life, hunt or battle asks for an airship: %s" % str(offenders))
	for f in ["game_bot.gd", "game_profile.gd"]:
		ok(not FileAccess.get_file_as_string("res://core/game/" + f).contains("GameAirship"), "%s never names it" % f)
	var dyn := FileAccess.get_file_as_string("res://core/game/game_dynasty.gd")
	var uses := 0
	for line in dyn.split("\n"):
		if line.get_slice("#", 0).contains("GameAirship") and not line.contains("load_state"):
			uses += 1
	ok(uses == 0, "and the dynasty only loads it (%d other mentions)" % uses)
	var d := GameDynasty.new_game(33, "Bot", "warrior", "faetouched", "human")
	var rng := d.rng.state
	GameBot.live_life(d)
	ok(d.airship.is_empty() and not d.to_dict().has("airship"), "a life played by the autopilot owns no airship")
	ok(d.rng.state != rng, "(and the life did draw dice, so the check means something)")


# ---------------------------------------------------------------- the art

func test_art() -> void:
	for h in GameAirship.hulls():
		var tex := AirshipArt.texture(str(h["id"]))
		ok(tex != null and tex.get_width() == int(h["look"]["w"]) * 16 and tex.get_height() == int(h["look"]["h"]) * 16, "the %s is drawn to its size" % h["name"])
		var img := tex.get_image()
		var solid := 0
		for y in img.get_height():
			for x in img.get_width():
				if img.get_pixel(x, y).a > 0.0:
					solid += 1
		ok(solid > img.get_width() * img.get_height() / 3, "and is mostly ship, not empty (%d pixels)" % solid)
		ok(img.get_pixel(img.get_width() / 2 - 1, img.get_height() - 4).a > 0.0, "with the mast at the bottom middle")
	var d := _fresh()
	ok(not bool(AirshipArt.at_mast(d, "brinehaven")["ship"]), "an empty mast is only the pole")
	GameAirship.buy(d, "skiff")
	ok(bool(AirshipArt.at_mast(d, "brinehaven")["ship"]) and not bool(AirshipArt.at_mast(d, "kingshold")["ship"]), "the ship is drawn at the mast she is moored at only")


# ---------------------------------------------------------------- the screens

func _all(n: Node, out: Array = []) -> Array:
	out.append(n)
	for c in n.get_children():
		_all(c, out)
	return out


func _named(p: Node, name: String) -> Node:
	for n in _all(p):
		if str(n.name) == name:
			return n
	return null


func _texts(p: Node) -> String:
	var out := ""
	for n in _all(p):
		if n is Label:
			out += (n as Label).text + "\n"
		elif n is Button:
			out += (n as Button).text + "\n"
	return out


func _open(s: GameSandbox, town: String) -> Control:
	var p: Control = AirshipPanel.new()
	p.dynasty = s.d
	p.sandbox = s
	p.town = town
	root.add_child(p)
	await _frames()
	return p


func test_panel() -> void:
	var s := _at_mast("hearthmere", "")
	var p := await _open(s, "hearthmere")
	ok(p.has_meta("modal"), "the panel is modal: the world waits")
	var fly := _named(p, "Fly_kingshold") as Button
	ok(fly != null and fly.disabled and _named(p, "Reason") != null, "with no ship the Fly keys are shut and say why as text")
	ok(fly.custom_minimum_size.y >= float(UiSettings.setting("touch_target_px")), "a key is a fingertip tall")
	p.queue_free()
	s.d.airship = {"kind": "skiff", "name": "Lark", "moored": "ironford"}
	p = await _open(s, "hearthmere")
	ok(_texts(p).contains("Ironford"), "a ship moored elsewhere: the panel says where")
	p.queue_free()
	s.d.airship["moored"] = "hearthmere"
	p = await _open(s, "hearthmere")
	fly = _named(p, "Fly_kingshold") as Button
	ok(fly != null and not fly.disabled and _texts(p).contains("days, ") and _texts(p).contains("upkeep"), "the ship at this mast: each town with its time and upkeep, and an open key")
	s.d.clock_carry = 0.0
	fly.pressed.emit()
	await _frames(2)
	ok(s.heir == GameAirship.arrival("kingshold") and s.d.airship["moored"] == "kingshold", "pressing it flies there")
	ok(not is_instance_valid(p) or p.is_queued_for_deletion(), "and the panel closes")
	await _frames(2)


func test_map_card() -> void:
	var s := _at_mast("hearthmere", "")
	var panel: Control = WorldMapPanel.new()
	panel.dynasty = s.d
	panel.sb = s
	panel.heir_tile = s.heir
	root.add_child(panel)
	await _frames()
	panel.select("kingshold")
	await _frames(1)
	ok(panel.find_child("FlyButton", true, false) == null, "with no ship the map card has no Fly there key")
	panel.queue_free()
	s.d.airship = {"kind": "skiff", "name": "Lark", "moored": "hearthmere"}
	panel = WorldMapPanel.new()
	panel.dynasty = s.d
	panel.sb = s
	panel.heir_tile = s.heir
	root.add_child(panel)
	await _frames()
	panel.select("kingshold")
	await _frames(1)
	var fly := panel.find_child("FlyButton", true, false) as Button
	ok(fly != null and not fly.disabled and fly.text == GameAirship.text("map_fly"), "with the ship at the heir's town the card has a Fly there key")
	s.d.clock_carry = 0.0
	fly.pressed.emit()
	await _frames(2)
	ok(s.heir == GameAirship.arrival("kingshold") and s.d.airship["moored"] == "kingshold", "and it flies there")
	if is_instance_valid(panel):
		panel.queue_free()
	await _frames(2)


func test_shop_panel() -> void:
	var d := _fresh("brinehaven")
	var panel: Control = ShopPanel.new()
	panel.dynasty = d
	root.add_child(panel)
	await _frames()
	panel._show("shipwright")
	await _frames()
	var buy := _named(panel, "BuyAirship_skiff") as Button
	var build := _named(panel, "BuildAirship_skiff") as Button
	ok(buy != null and not buy.disabled, "the shipwright's tab sells a skiff")
	ok(build != null and build.disabled, "and building one is shut with empty stores")
	buy.pressed.emit()
	await _frames()
	ok(d.airship.get("kind", "") == "skiff", "buying from the tab buys it")
	ok(_named(panel, "BuyAirship_skiff") == null and _texts(panel).contains(str(d.airship["name"])), "and the tab then says where she is moored")
	panel.queue_free()
	await _frames(2)


func test_screen_opens_it() -> void:
	root.size = Vector2i(1280, 720)
	GameDynasty.save_path = "user://test_airship_save.json"
	var app: Node = GameApp.new()
	root.add_child(app)
	await _frames()
	app.closed_badly = false
	app.new_game("Tess", "warrior", "faetouched", 21)
	await _frames(2)
	app.show_sandbox()
	await _frames(4)
	var screen: Control = app.current
	screen.set_process(false)
	var sb: GameSandbox = screen.sb
	sb.creatures.clear()
	sb.heir = GameAirship.arrival(str(app.dynasty.world.location))
	screen._use()
	await _frames()
	var open := screen.get_children().filter(func(c): return c.has_meta("pane") and str(c.get_meta("pane")) == "airship_panel")
	ok(open.size() == 1, "Use at a mast opens the airship panel over the world")
	app.queue_free()
	await _frames(2)
	DirAccess.remove_absolute("user://test_airship_save.json")
