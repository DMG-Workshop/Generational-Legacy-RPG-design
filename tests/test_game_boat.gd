## Boats (GameBoat; data/world/boats.json): a hull is bought at the shipwright for gold or built there from the stores and a fee, at shop prices;
## the boat goes with the party; at the water's edge the heir boards it, sails by hand over water only (each tile paying the `boat` days a tile at the
## hull's pace on the world clock), and steps ashore; a STRAIT of the far land (far generation 1, seeds 5 and 77 here) is sailed across in one voyage
## that takes the days of the distance and sets the heir and the party down on dry ground on the far shore, a place no walker could reach; the boat
## saves only when owned, an heir aboard is saved on the water, old and damaged saves load; the panels, the shop's tab and the screen's drawing of the
## boat (2D and 2.5D); no die of the dynasty's is drawn, and the autopilot never meets any of it.
## Run: godot --headless --path . -s res://tests/test_game_boat.gd
extends SceneTree

const BoatPanel := preload("res://ui/play/boat_panel.gd")
const ShopPanel := preload("res://ui/play/shop_panel.gd")
const GameApp := preload("res://ui/play/game_app.gd")
const UiSettings := preload("res://ui/play/ui_settings.gd")
const GraphicsSettings := preload("res://ui/play/graphics_settings.gd")

const SEEDS := [5, 77]

var checks := 0
var fails := 0
var _straits := {}   # seed -> the straits of the middle of the world, shortest gap first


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
	UiSettings.path = "user://test_boat_settings.cfg"
	GraphicsSettings.set_world_view("top")
	test_data()
	test_breaks()
	test_buy()
	test_build()
	test_refusals()
	test_water_by_hand()
	for g in range(1, GameFarLand.CURRENT + 1):   # (straits are on every far land generation from 1: the strait's checks run on each)
		strait_gen = g
		print("  (far land generation %d)" % g)
		test_strait()
	strait_gen = GameFarLand.CURRENT
	test_voyage_refusals()
	test_old_land()
	test_save()
	test_autopilot_never_meets_it()
	test_art()
	await test_panel()
	await test_shop_panel()
	await test_screen()
	GameChunkStream.reset()
	print("boat tests: %d checks, %d failures" % [checks, fails])
	quit(1 if fails > 0 else 0)


var strait_gen := GameFarLand.CURRENT   # (the far land generation `_at_strait` puts the game on)


func _fresh(place: String = "brinehaven", seed_value: int = 7, far_gen: int = GameFarLand.CURRENT) -> GameDynasty:
	var d := GameDynasty.new_game(seed_value, "Tess", "warrior", "faetouched", "human")
	d.far_gen = far_gen
	GameWorldGen.sync(d)
	d.pending_event = {}
	d.heir.gold = 100000
	d.world.location = place
	_hour(d, 12.0)
	return d


func _hour(d: GameDynasty, hour: float) -> void:
	var day := float(GameDay.setting("day_seconds"))
	d.world_seconds = fposmod(hour / 24.0 - float(GameDay.setting("start_phase")), 1.0) * day


## The straits of a seed's world near its middle, the shortest first (looked for once).
func _straits_of(sd: int) -> Array:
	if not _straits.has(sd):
		var out: Array = []
		for l in GameFarLand.links_in(sd, GameFarLand.settings_of(GameFarLand.CURRENT), Rect2i(-32000, -32000, 64000, 64000)):
			if str(l["kind"]) == "strait":
				out.append(l)
		out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["gap"]) < float(b["gap"]))
		_straits[sd] = out
	return _straits[sd]


## The dry tile on the shore of a strait's waterline `at` (the coast, where the continent field meets the sea) and the water tile it stands
## beside: found by walking seaward, away from `inland`, to the first open water.
func _shore(d: GameDynasty, at: Vector2, inland: Vector2) -> Array:
	var ground := GamePath.world_ground(d)
	var dir := (at - inland).normalized()
	var prev := Vector2i(int(round(at.x)), int(round(at.y)))
	for i in range(0, 400):
		var p := at + dir * float(i)
		var t := Vector2i(int(round(p.x)), int(round(p.y)))
		GameFarPlaces.follow(d.seed_value, t.x, t.y)
		if GameBoat.sail_ok_in(d, ground, t.x, t.y) and GameBoat.shore_ok_in(ground, prev.x, prev.y):
			return [prev, t]
		prev = t
	return []


## A sandbox with the heir standing on the shore of the strait `l`, at its `a` end (the near shore) or its `b`, the family's boat with them.
func _at_strait(sd: int, l: Dictionary, from_a: bool, kind: String = "rowboat") -> GameSandbox:
	var d := _fresh("hearthmere", sd, strait_gen)
	d.boat = {"kind": kind, "name": "Petrel", "aboard": false}
	var s := GameSandbox.start(d)
	s.creatures.clear()
	var sh := _shore(d, l["shore_a"] if from_a else l["shore_b"], l["a"] if from_a else l["b"])
	GameTravel.set_down(s, sh[0], "test")
	s.creatures.clear()
	return s


# ---------------------------------------------------------------- the data

func test_data() -> void:
	ok(GameBoat.validate().is_empty(), "boats.json is sound: %s" % str(GameBoat.validate()))
	ok(GameBoat.hulls().size() >= 2, "there are hulls to choose (%d)" % GameBoat.hulls().size())
	ok(not GameBoat.row("shipwright").is_empty() and "brinehaven" in GameShops.def("shipwright")["towns"], "the Brinehaven shipwright sells them")
	ok(GameTravelTime.validate().is_empty(), "travel_time.json is sound with the boat mode: %s" % str(GameTravelTime.validate()))
	var boat := GameTravelTime.days_per_tile("boat")
	ok(boat > GameTravelTime.days_per_tile("airship") and boat < GameTravelTime.days_per_tile("walk"), "a boat is slower a tile than an airship and quicker than walking (%s)" % boat)
	for h in GameBoat.hulls():
		var rate := GameTravelTime.days_per_tile("boat", GameBoat.pace(str(h["id"])))
		ok(rate > GameTravelTime.days_per_tile("airship") and rate < GameTravelTime.days_per_tile("walk"), "a %s sails between them (%s)" % [h["name"], rate])


func test_breaks() -> void:
	var good := GameBoat.data().duplicate(true)
	var cases := {
		"no hulls": func(t): t.erase("hulls"),
		"too slow a hull": func(t): t["hulls"][0]["pace"] = 5.0,
		"quicker than an airship": func(t): t["hulls"][1]["pace"] = 0.25,
		"unknown material": func(t): t["hulls"][0]["build"]["materials"]["moonrock"] = 4,
		"bad colour": func(t): t["hulls"][1]["look"]["hull"] = "not a colour",
		"twice": func(t): t["hulls"][1]["id"] = t["hulls"][0]["id"],
		"no price": func(t): t["hulls"][0]["price"] = 0,
		"huge look": func(t): t["hulls"][0]["look"]["w"] = 40.0,
		"sail not a flag": func(t): t["hulls"][0]["look"]["sail"] = "yes",
		"no names": func(t): t["settings"]["names"] = [],
		"reach of nothing": func(t): t["settings"]["reach"] = 0,
		"search too small": func(t): t["settings"]["search"] = 100,
		"no shore search": func(t): t["settings"]["shore_search"] = 5,
		"no text": func(t): t["text"].erase("sailed"),
		"no shop": func(t): t["settings"]["shop"] = "bakery",
		"no seeds": func(t): t["settings"]["check_seeds"] = [],
	}
	for name in cases:
		var t := good.duplicate(true)
		cases[name].call(t)
		ok(not GameBoat.problems(t).is_empty(), "the validator catches: %s" % name)
	ok(GameBoat.problems(good).is_empty(), "and the good table passes")
	var tt := GameTravelTime.data().duplicate(true)
	tt["modes"]["boat"]["days_per_tile"] = 0.0001
	var saved := GameTravelTime._cache
	GameTravelTime._cache = tt
	ok(not GameTravelTime.validate().is_empty(), "the validator catches a boat quicker than an airship")
	GameTravelTime._cache = saved


# ---------------------------------------------------------------- getting one

func test_buy() -> void:
	var d := _fresh("hearthmere")
	var rng := d.rng.state
	var r := GameBoat.buy(d, "rowboat")
	ok(not bool(r["ok"]) and str(r["text"]) == GameBoat.text("no_shop"), "no shipwright in Hearthmere: %s" % r["text"])
	d.world.location = "brinehaven"
	_hour(d, 23.0)
	r = GameBoat.buy(d, "rowboat")
	ok(not bool(r["ok"]) and str(r["text"]) == GameShops.shut_line(d, "shipwright"), "the shipwright keeps its hours: %s" % r["text"])
	_hour(d, 12.0)
	ok(not bool(GameBoat.buy(d, "dreadnought")["ok"]), "an unknown hull is refused")
	d.heir.gold = 10
	r = GameBoat.buy(d, "rowboat")
	ok(not bool(r["ok"]) and str(r["text"]).contains("gold"), "too little gold is refused: %s" % r["text"])
	ok(d.boat.is_empty() and d.heir.gold == 10, "and nothing changed")
	d.heir.gold = 100000
	var price := GameBoat.price(d, "rowboat")
	ok(price == maxi(1, int(round(float(GameBoat.hull("rowboat")["price"]) * GameItems.price_mult(d)))), "the price is the hull's at shop prices")
	r = GameBoat.buy(d, "rowboat")
	ok(bool(r["ok"]) and d.heir.gold == 100000 - price, "buying a rowboat takes its price (%d): %s" % [price, r["text"]])
	ok(d.boat["kind"] == "rowboat" and str(d.boat["name"]) != "" and not GameBoat.aboard(d), "the family owns it, not aboard: %s" % str(d.boat))
	ok(str(r["text"]).contains(str(d.boat["name"])), "the line names her")
	r = GameBoat.buy(d, "cutter")
	ok(not bool(r["ok"]) and str(r["text"]).contains(str(d.boat["name"])), "a second boat is refused: %s" % r["text"])
	ok(d.rng.state == rng, "no dice are drawn")
	var later := _fresh()
	later.gen = 12
	ok(GameBoat.price(later, "rowboat") > price, "prices rise with the generations as a shop's do")
	ok(GameBoat.name_for(d, "rowboat") == GameBoat.name_for(d, "rowboat"), "a boat's name is the same for the same house (no dice)")
	var fight := _fresh()
	fight.battle = GameBattle.new(GameHeir.new(), [], RandomNumberGenerator.new())
	ok(not bool(GameBoat.buy(fight, "rowboat")["ok"]), "nothing is bought in a fight")


func test_build() -> void:
	var d := _fresh()
	var r := GameBoat.build(d, "rowboat")
	ok(not bool(r["ok"]) and str(r["text"]).contains("lack"), "with empty stores a hull cannot be built: %s" % r["text"])
	var mats: Dictionary = GameBoat.hull("rowboat")["build"]["materials"]
	for m in mats:
		GameCraft.add_material(d, str(m), int(mats[m]) + 3)
	var gold := d.heir.gold
	var fee := GameBoat.build_fee(d, "rowboat")
	var rng := d.rng.state
	r = GameBoat.build(d, "rowboat")
	ok(bool(r["ok"]) and d.heir.gold == gold - fee and d.boat["kind"] == "rowboat", "building takes the fee and the materials: %s" % r["text"])
	for m in mats:
		ok(GameCraft.have(d, str(m)) == 3, "and exactly the materials (%s left %d)" % [m, GameCraft.have(d, str(m))])
	ok(d.rng.state == rng, "no dice are drawn")


func test_refusals() -> void:
	var d := _fresh("hearthmere", 7)
	var s := GameSandbox.start(d)
	s.creatures.clear()
	var r := GameBoat.board(s)
	ok(not bool(r["ok"]) and str(r["text"]).contains("owns no boat"), "no boat, no boarding: %s" % r["text"])
	d.boat = {"kind": "rowboat", "name": "Petrel", "aboard": false}
	s.heir = GameTravel.anchor_tile("hearthmere") + Vector2i(3, 3)
	r = GameBoat.board(s)
	ok(not bool(r["ok"]) and str(r["text"]).contains("no open water") and not GameBoat.aboard(d), "away from water there is nowhere to launch: %s" % r["text"])
	r = GameBoat.disembark(s)
	ok(not bool(r["ok"]) and str(r["text"]).contains("not aboard"), "and nothing to step ashore from: %s" % r["text"])
	ok(str(s.use().get("open", "")) != "boat", "Use away from the water does not open the boat's panel")
	s.space = "someplace"
	ok(not bool(GameBoat.board(s)["ok"]), "no boarding indoors")
	s.space = "world"
	d.battle = GameBattle.new(GameHeir.new(), [], RandomNumberGenerator.new())
	ok(not bool(GameBoat.board(s)["ok"]), "and none in a fight")
	d.battle = null


# ---------------------------------------------------------------- by hand

func test_water_by_hand() -> void:
	var l: Dictionary = _straits_of(5)[0]
	var s := _at_strait(5, l, true, "cutter")
	var d := s.d
	var shore := s.heir
	var sh := _shore(d, l["shore_a"], l["a"])
	var water: Vector2i = sh[1]
	ok(str(s.use().get("open", "")) == "boat", "Use at the water's edge opens the boat's panel (%s)" % str(s.heir))
	var rng := d.rng.state
	var r := s.board_boat()
	ok(bool(r["ok"]) and GameBoat.aboard(d) and GameBoat.sail_ok(d, s.heir.x, s.heir.y), "boarding sets the heir on open water: %s at %s" % [r["text"], str(s.heir)])
	ok(Vector2(s.heir - shore).length() <= 1.5, "beside where they stood")
	ok(not bool(s.board_boat()["ok"]), "twice is refused")
	ok(str(s.use().get("open", "")) == "boat", "Use aboard opens the panel")
	# sail out to sea, away from the shore, a few tiles
	var out := Vector2i(int(signf(float(s.heir.x - shore.x))), int(signf(float(s.heir.y - shore.y))))
	if out == Vector2i.ZERO:
		out = Vector2i(1, 0)
	var moved := 0
	var away := Vector2i(int(round((l["shore_b"] as Vector2).x - (l["shore_a"] as Vector2).x)), int(round((l["shore_b"] as Vector2).y - (l["shore_a"] as Vector2).y)))
	var step := Vector2i(signi(away.x), signi(away.y))
	d.clock_carry = 0.0
	var carry0 := d.clock_carry
	for i in 6:
		var c := s.can_step(step.x, step.y)
		if bool(c["ok"]):
			var before := s.heir
			ok(bool(s.move(step.x, step.y)["ok"]) and s.heir == before + step, "a step over water is taken")
			moved += 1
		elif bool(s.can_step(step.x, 0)["ok"]):
			s.move(step.x, 0)
			moved += 1
	ok(moved >= 3, "sailing by hand goes out over the water (%d steps)" % moved)
	ok(GameBoat.sail_ok(d, s.heir.x, s.heir.y), "and stays on water")
	# each step pays the boat's days at the hull's pace
	var per := GameBoat.days_per_tile("cutter")
	var paid := d.clock_carry - carry0
	ok(moved > 0 and absf(paid - per * float(moved) / GameTravelTime.days_per_year()) < 1.0e-9, "the steps cost the boat's days a tile at the cutter's pace, once each (%.6f years held for %d steps of %s days)" % [paid, moved, per])
	ok(s.foot_hold > 0.0, "and hold the years back for a moment, as a walked step does")
	# the shore cannot be walked onto from the water
	var back := shore - s.heir
	while s.heir != water and bool(s.can_step(signi(water.x - s.heir.x), signi(water.y - s.heir.y))["ok"]):
		s.move(signi(water.x - s.heir.x), signi(water.y - s.heir.y))
	ok(s.heir == water, "back at the water's edge")
	var onto := shore - s.heir
	var c2 := s.can_step(onto.x, onto.y)
	ok(not bool(c2["ok"]), "the dry shore is not sailed onto: %s (%s from %s, water %s)" % [str(c2["why"]), str(shore), str(s.heir), str(GameWorldGen.body_at(5, shore.x, shore.y))])
	ok(back != Vector2i.ZERO, "(a shore apart)")
	r = s.disembark_boat()
	ok(bool(r["ok"]) and not GameBoat.aboard(d) and GameBoat.shore_ok_in(GamePath.world_ground(d), s.heir.x, s.heir.y), "stepping ashore lands on dry ground: %s at %s" % [r["text"], str(s.heir)])
	ok(d.rng.state == rng, "none of it draws a die of the dynasty's")
	# an heir with a mount must get down first
	var m := _at_strait(5, l, true)
	m.d.roster.append({"id": 90001, "species": "horse", "name": "Dobbin", "stage": "adult", "mounted": true})
	if not GameMount.mounted(m.d).is_empty():
		ok(not bool(m.board_boat()["ok"]) and str(m.board_boat()["text"]).contains("mount"), "a mounted heir gets down first")
	# fishing from the boat's panel still works: the bank's rod
	ok(GameBoat.launch_tile(_at_strait(77, _straits_of(77)[0], true)) != GameBoat.NONE, "a launch tile is found on the second seed's shore too")


# ---------------------------------------------------------------- a strait

func test_strait() -> void:
	for sd in SEEDS:
		var straits := _straits_of(sd)
		ok(not straits.is_empty(), "seed %d has a strait in the middle of the world (%d)" % [sd, straits.size()])
		if straits.is_empty():
			continue
		var l: Dictionary = straits[0]
		for from_a in [true, false]:
			var s := _at_strait(sd, l, from_a)
			var d := s.d
			var start := s.heir
			var rows := GameBoat.voyages(s)
			ok(rows.size() >= 1, "seed %d, %s shore: a voyage is offered (%d)" % [sd, "a" if from_a else "b", rows.size()])
			if rows.is_empty():
				continue
			var v: Dictionary = rows[0]
			var land: Vector2i = v["landing"]
			var far: Vector2 = l["shore_b"] if from_a else l["shore_a"]
			ok(Vector2(land).distance_to(far) <= float(GameBoat.setting("shore_search")) + 40.0, "the landing lies at the far shore (%d tiles from its coast)" % int(Vector2(land).distance_to(far)))
			var ground := GamePath.world_ground(d)
			var at_edge := false
			for dz in range(-8, 9):
				for dx in range(-8, 9):
					if GameBoat.sail_ok_in(d, ground, land.x + dx, land.y + dz):
						at_edge = true
			ok(at_edge, "within a few tiles of the water's edge, to launch from again")
			ok(GameBoat.shore_ok_in(ground, land.x, land.y) and not GameWorldGen.water_at(sd, land.x, land.y), "and on dry walkable ground (%s)" % str(land))
			# (`gap` is the sea of the continent field, under 0. Generation 1's water edge lies about it, where the bumps cut it: 0.9 of the gap, as
			# first pinned. Generation 2's is the smooth contour of the lie of the land, a little under it: 0.85)
			var least := 0.9 if strait_gen < 2 else 0.85
			ok(int(v["tiles"]) >= int(float(l["gap"]) * least), "the sail is at least the strait's width (%d tiles for %d of sea)" % [int(v["tiles"]), int(float(l["gap"]))])
			var deepest: Vector2 = l["deepest"]
			ok(bool(GameWorldGen.tile(d, int(round(deepest.x)), int(round(deepest.y)))["water"]), "with open water where the strait is deepest, so no walker could cross it")
			ok(GameBoat.shore_ok_in(ground, start.x, start.y) and not GameWorldGen.water_at(sd, start.x, start.y), "from dry ground to dry ground, over the sea between")
			ok(float(v["days"]) > 0.0 and absf(float(v["days"]) - GameTravelTime.days("boat", int(v["tiles"]), GameBoat.pace("rowboat"))) < 0.0001, "the days are the boat's rate for the tiles at the hull's pace (%s)" % GameTravelTime.words(float(v["days"])))
			ok(GameTravelTime.days_per_tile("airship") * float(v["tiles"]) < float(v["days"]), "and longer than an airship takes")
			# sailing it: the clock, the landing, the party
			var gold := d.heir.gold
			var t0 := d.world_seconds
			var age0 := d.heir.age
			var rng := d.rng.state
			var log0 := s.log.size()
			var r := s.sail_boat(str(v["id"]))
			ok(bool(r["ok"]), "seed %d: the voyage is sailed: %s" % [sd, r["text"]])
			ok(s.heir == land and not GameBoat.aboard(d), "the heir is set down at the landing, ashore")
			ok(GameBoat.shore_ok_in(GamePath.world_ground(d), s.heir.x, s.heir.y), "on ground a walker stands on")
			ok(d.heir.gold == gold, "the sail costs no gold")
			var passed := GameTravelTime.days_of(d.world_seconds - t0)
			ok(absf(passed - float(v["days"])) < 1.0 or d.heir.age > age0, "the days of the sail passed on the world clock (%.1f of %.1f)" % [passed, float(v["days"])])
			ok(str(r["text"]).contains("Petrel") and s.log.size() > log0, "the line names her and goes to the log")
			ok(d.rng.state == rng or d.heir.age > age0, "no die of the dynasty's is drawn by the sail itself")
			ok(GameBoat.shore_tile(s) != GameBoat.NONE or GameBoat.launch_tile(s) != GameBoat.NONE, "the heir stands at a shore again, to sail back")
			var back := GameBoat.voyages(s)
			ok(back.size() >= 1 and Vector2(back[0]["landing"]).distance_to(Vector2(start)) <= 200.0, "and the same strait sails back to near where they began (%s from %s)" % ["none" if back.is_empty() else str(back[0]["landing"]), str(start)])


func test_voyage_refusals() -> void:
	var l: Dictionary = _straits_of(5)[0]
	var s := _at_strait(5, l, true)
	var d := s.d
	var v: Dictionary = GameBoat.voyages(s)[0]
	d.battle = GameBattle.new(GameHeir.new(), [], RandomNumberGenerator.new())
	ok(not bool(s.sail_boat(v)["ok"]) and s.heir != v["landing"], "no sailing in a fight")
	d.battle = null
	s.space = "inn"
	ok(not bool(s.sail_boat(v)["ok"]), "no sailing from indoors")
	s.space = "world"
	var no := _at_strait(5, l, true)
	no.d.boat = {}
	ok(not bool(no.sail_boat(v)["ok"]) and str(no.sail_boat(v)["text"]).contains("owns no boat"), "no boat, no voyage")
	ok(not bool(s.sail_boat("no_such_strait")["ok"]), "an unknown voyage is refused")
	# away from any shore of a strait nothing is offered
	var home := _fresh("hearthmere", 5)
	home.boat = {"kind": "rowboat", "name": "Petrel", "aboard": false}
	var hs := GameSandbox.start(home)
	ok(GameBoat.voyages(hs).is_empty(), "at home no strait lies within reach")
	var far := _at_strait(5, l, true)
	far.heir += Vector2i(int(GameBoat.setting("reach")) + 40, 0)
	ok(GameBoat.voyages(far).filter(func(r): return str(r["id"]) == str(v["id"])).is_empty(), "past `reach` tiles of the waterline the strait is not offered")


## An old save's far land (generation 0) has no strait at all, so no voyage; the boat still launches there.
func test_old_land() -> void:
	var d := _fresh("hearthmere", 5, 0)
	ok(GameFarLand.gen_now() == 0, "(the old far land is in force)")
	d.boat = {"kind": "rowboat", "name": "Petrel", "aboard": false}
	var s := GameSandbox.start(d)
	ok(GameBoat.voyages(s).is_empty(), "far generation 0 has no straits to sail")
	var l: Dictionary = _straits_of(5)[0]   # (the generation-1 sync is put back for the tests after)
	GameWorldGen.sync(_fresh("hearthmere", 5))
	ok(l.has("shore_a"), "(and generation 1 is back in force)")


# ---------------------------------------------------------------- saving

func test_save() -> void:
	var d := _fresh("hearthmere", 7)
	ok(not d.to_dict().has("boat"), "a house with no boat saves none")
	var plain := d.to_dict()
	ok(GameDynasty.from_dict(plain).boat.is_empty(), "and loads with none (an old save)")
	d.boat = {"kind": "cutter", "name": "Merrow", "aboard": false}
	var sv := d.to_dict()
	ok(sv.has("boat") and not (sv["boat"] as Dictionary).has("aboard"), "an owned boat saves its hull and name, and `aboard` only when true: %s" % str(sv["boat"]))
	var back := GameDynasty.from_dict(sv)
	ok(back.boat == {"kind": "cutter", "name": "Merrow", "aboard": false}, "and loads back: %s" % str(back.boat))
	d.boat["aboard"] = true
	ok(bool(d.to_dict()["boat"]["aboard"]) and GameBoat.aboard(GameDynasty.from_dict(d.to_dict())), "aboard is saved when true")
	for bad in ["a boat", 4, [1], {}, {"kind": "cutter"}, {"kind": "yacht", "name": "X"}, {"kind": "cutter", "name": ""}, {"kind": 3, "name": "X"}, {"kind": "cutter", "name": "X", "aboard": "yes"}]:
		var c := sv.duplicate(true)
		c["boat"] = bad
		var l := GameDynasty.from_dict(c)
		ok(l.boat.is_empty() or (l.boat["kind"] == "cutter" and not GameBoat.aboard(l)), "a damaged boat entry (%s) loads as none or as a boat ashore" % str(bad))
	# an heir saved aboard, on the water, loads aboard on the water; saved aboard somewhere else loads ashore
	var l1: Dictionary = _straits_of(5)[0]
	var s := _at_strait(5, l1, true)
	ok(bool(s.board_boat()["ok"]), "(boarded for the save)")
	s.remember()
	var loaded := GameDynasty.from_dict(s.d.to_dict())
	GameWorldGen.sync(loaded)
	var s2 := GameSandbox.start(loaded)
	ok(GameBoat.aboard(loaded) and s2.heir == s.heir, "an heir saved aboard is aboard, on the same water, when it loads (%s)" % str(s2.heir))
	var odd := GameDynasty.from_dict(s.d.to_dict())
	GameWorldGen.sync(odd)
	odd.sandbox_at = {}
	var s3 := GameSandbox.start(odd)
	ok(not GameBoat.aboard(odd) and GameBoat.shore_ok_in(GamePath.world_ground(odd), s3.heir.x, s3.heir.y), "aboard with no place on the water starts ashore")
	# the replay fingerprint and the golden digests are the autopilot's: a boat is not in them
	var fresh := GameDynasty.new_game(7, "Tess", "warrior", "faetouched", "human")
	var before := GameReplay.fingerprint(fresh)
	ok(not fresh.to_save().has("boat"), "a new game's save has no boat key, so no recorded replay's fingerprint moves")
	ok(GameReplay.fingerprint(fresh) == before, "(and the fingerprint is steady)")


func test_autopilot_never_meets_it() -> void:
	var uses := 0
	for f in DirAccess.get_files_at("res://core/game"):
		if not f.ends_with(".gd") or f in ["game_boat.gd", "game_sandbox.gd", "game_dynasty.gd"]:
			continue
		var src := FileAccess.get_file_as_string("res://core/game/%s" % f)
		for line in src.split("\n"):
			if line.get_slice("#", 0).contains("GameBoat"):
				uses += 1
	ok(uses == 0, "no other rules file names GameBoat (%d mentions): the autopilot never meets it" % uses)
	var d := GameDynasty.new_game(33, "Bot", "warrior", "faetouched", "human")
	var rng := d.rng.state
	GameBot.live_life(d)
	ok(d.boat.is_empty() and not d.to_dict().has("boat"), "a life played by the autopilot owns no boat")
	ok(d.rng.state != rng, "(and the life did draw dice, so the check means something)")


# ---------------------------------------------------------------- the art

func test_art() -> void:
	for h in GameBoat.hulls():
		var tex := BoatArt.texture(str(h["id"]))
		var look: Dictionary = h["look"]
		ok(tex != null and tex.get_width() == int(float(look["w"]) * 16.0) and tex.get_height() == int(float(look["h"]) * 16.0), "the %s is drawn to its size" % h["name"])
		var img := tex.get_image()
		var solid := 0
		for y in img.get_height():
			for x in img.get_width():
				if img.get_pixel(x, y).a > 0.0:
					solid += 1
		ok(solid > img.get_width() * img.get_height() / 5, "and is mostly boat, not empty (%d pixels)" % solid)
		ok(img.get_pixel(img.get_width() / 2, img.get_height() - 3).a > 0.0, "with the keel at the bottom middle")
	var d := _fresh()
	ok(BoatArt.under_heir(d).is_empty(), "nothing is drawn under an heir ashore")
	d.boat = {"kind": "cutter", "name": "Merrow", "aboard": true}
	var look := BoatArt.under_heir(d)
	ok(not look.is_empty() and look["tex"] != null and float(look["seat"]) > 0.0, "a boat is drawn under an heir aboard")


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


func _open(s: GameSandbox) -> Control:
	var p: Control = BoatPanel.new()
	p.dynasty = s.d
	p.sandbox = s
	root.add_child(p)
	await _frames()
	return p


func test_panel() -> void:
	var l: Dictionary = _straits_of(77)[0]
	var s := _at_strait(77, l, true)
	var p := await _open(s)
	ok(p.has_meta("modal"), "the panel is modal: the world waits")
	var board := _named(p, "Board") as Button
	ok(board != null and not board.disabled and _named(p, "Disembark") == null, "ashore at the water's edge: a Board key, open")
	ok(board.custom_minimum_size.y >= float(UiSettings.setting("touch_target_px")), "a key is a fingertip tall")
	var sail := _named(p, "Sail_" + str(GameBoat.voyages(s)[0]["id"])) as Button
	ok(sail != null and not sail.disabled and _texts(p).contains("tiles") and _texts(p).contains("about"), "the strait is listed with its tiles and time, and an open Sail key")
	board.pressed.emit()
	await _frames(2)
	ok(GameBoat.aboard(s.d), "pressing Board boards")
	ok(not is_instance_valid(p) or p.is_queued_for_deletion(), "and the panel closes")
	p = await _open(s)
	ok(_named(p, "Disembark") != null and _named(p, "Board") == null and _texts(p).contains("aboard"), "aboard: a Step ashore key, and the state says so")
	(_named(p, "Disembark") as Button).pressed.emit()
	await _frames(2)
	ok(not GameBoat.aboard(s.d), "pressing it steps ashore")
	p = await _open(s)
	sail = _named(p, "Sail_" + str(GameBoat.voyages(s)[0]["id"])) as Button
	var land: Vector2i = GameBoat.voyages(s)[0]["landing"]
	sail.pressed.emit()
	await _frames(2)
	ok(s.heir == land, "pressing Sail crosses the strait")
	await _frames(2)
	# at home the panel says there is no strait
	var home := _fresh("hearthmere", 5)
	home.boat = {"kind": "rowboat", "name": "Petrel", "aboard": false}
	var hs := GameSandbox.start(home)
	var p2 := await _open(hs)
	ok(_named(p2, "NoStrait") != null and (_named(p2, "Board") as Button).disabled and _named(p2, "Reason") != null, "away from the water: no strait, Board shut with its reason as text")
	p2.queue_free()
	await _frames(2)


func test_shop_panel() -> void:
	var d := _fresh("brinehaven")
	var panel: Control = ShopPanel.new()
	panel.dynasty = d
	root.add_child(panel)
	await _frames()
	panel._show("shipwright")
	await _frames()
	var buy := _named(panel, "BuyBoat_rowboat") as Button
	var build := _named(panel, "BuildBoat_rowboat") as Button
	ok(buy != null and not buy.disabled, "the shipwright's tab sells a rowboat")
	ok(build != null and build.disabled, "and building one is shut with empty stores")
	buy.pressed.emit()
	await _frames()
	ok(d.boat.get("kind", "") == "rowboat", "buying from the tab buys it")
	ok(_named(panel, "BuyBoat_rowboat") == null and _texts(panel).contains(str(d.boat["name"])), "and the tab then names her")
	ok(_named(panel, "BuyAirship_skiff") != null, "(the airships are still sold beside the boats)")
	panel.queue_free()
	await _frames(2)


func test_screen() -> void:
	root.size = Vector2i(1280, 720)
	GameDynasty.save_path = "user://test_boat_save.json"
	var app: Node = GameApp.new()
	root.add_child(app)
	await _frames()
	app.closed_badly = false
	app.new_game("Tess", "warrior", "faetouched", 5)
	await _frames(2)
	app.dynasty.boat = {"kind": "cutter", "name": "Merrow", "aboard": false}
	app.show_sandbox()
	await _frames(4)
	var screen: Control = app.current
	screen.set_process(false)
	var sb: GameSandbox = screen.sb
	sb.creatures.clear()
	var l: Dictionary = _straits_of(5)[0]
	var sh := _shore(app.dynasty, l["shore_a"], l["a"])
	GameTravel.set_down(sb, sh[0], "test")
	sb.creatures.clear()
	screen._use()
	await _frames()
	var open := screen.get_children().filter(func(c): return c.has_meta("pane") and str(c.get_meta("pane")) == "boat_panel")
	ok(open.size() == 1, "Use at the water's edge opens the boat's panel over the world (%d)" % open.size())
	for o in open:
		o.queue_free()
	await _frames(2)
	ok(screen._riding().is_empty(), "ashore the heir is drawn on foot")
	sb.board_boat()
	await _frames(2)
	var ride: Dictionary = screen._riding()
	ok(not ride.is_empty() and ride["tex"] == BoatArt.texture("cutter"), "aboard the boat is drawn under the heir, from above")
	for view in ["top", "25d"]:
		GraphicsSettings.set_world_view(view)
		screen.queue_redraw()
		await _frames(3)
		ok(is_instance_valid(screen) and not screen._riding().is_empty(), "and the %s view draws on with her" % view)
	GraphicsSettings.set_world_view("top")
	app.queue_free()
	await _frames(2)
	DirAccess.remove_absolute("user://test_boat_save.json")
