## The sandbox screen (roadmap items 39 and 51; ui/play/sandbox_screen.gd and GameSandbox's routes): the view's numbers are
## data; the map's tile under a point is the heir's tile at the centre and moves a cell per cell; a move vector means one of
## eight steps (or none under the threshold); a tap's route walks the heir to the tile over land, one tile at a time, and
## refuses water and the same tile sensibly; the day's light and tint are there for the view; and the screen can be made
## without a window. The drawing itself is checked by the screenshot tool, not here.
## Run: godot --headless --path . -s res://tests/test_game_sandbox_screen.gd
extends SceneTree

const SandboxScreen := preload("res://ui/play/sandbox_screen.gd")
const Kit := preload("res://ui/play/ui_kit.gd")
const UiSettings := preload("res://ui/play/ui_settings.gd")
const GraphicsSettings := preload("res://ui/play/graphics_settings.gd")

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
	GraphicsSettings.set_world_view("top")   # this suite checks the top-down screen; 2.5D is the default and has its own suites
	test_data()
	test_tiles()
	test_steps()
	test_routes()
	test_day()
	test_build_and_orders()
	test_levels_ui()
	test_rows()
	print("sandbox screen tests: %d checks, %d failures" % [checks, fails])
	quit(1 if fails > 0 else 0)


## Things drawn go from the furthest row to the nearest, and two in one row keep their order whoever else is about.
func test_rows() -> void:
	var screen: GDScript = load("res://ui/play/sandbox_screen.gd")
	for others in 60:
		var items: Array = [[5.0, "a", null], [5.0, "b", null]]
		for i in others:
			items.append([float(i * 7 % 11), "x%d" % i, null])
		screen._by_row(items)
		var names := items.map(func(it): return it[1])
		ok(names.find("a") < names.find("b"), "with %d others about, a is still drawn before b" % others)
		ok(range(1, items.size()).all(func(i): return items[i - 1][0] <= items[i][0]), "the furthest first")


func _house() -> GameDynasty:
	var d := GameDynasty.new_game(7, "Tess", "warrior", "faetouched", "human")
	d.pending_event = {}
	d.heir.gold = 5000
	return d


func test_data() -> void:
	var view: Dictionary = GameSandbox.data()["view"]
	for key in ["cell_px", "cam_tiles_per_second", "move_threshold", "save_seconds", "dim_floor"]:
		ok(view.has(key), "view setting %s is in the data" % key)
	var colors: Dictionary = GameSandbox.data()["colors"]
	for key in ["water", "land", "built", "route", "heir", "creature", "companion"]:
		ok(colors.has(key) and (colors[key] as Array).size() == 3, "colour %s has three parts" % key)
	ok(GameSandbox.data()["text"].has("no_route"), "the no-route text is in the data")


func test_tiles() -> void:
	var area := Vector2(320, 240)
	var heir := Vector2i(10, -4)
	var cell := 16.0
	ok(SandboxScreen.tile_at(area * 0.5, area, heir, Vector2.ZERO, cell) == heir, "the centre of the view is the heir's tile")
	ok(SandboxScreen.tile_at(area * 0.5 + Vector2(cell, 0), area, heir, Vector2.ZERO, cell) == heir + Vector2i(1, 0), "one cell right is the next tile east")
	ok(SandboxScreen.tile_at(area * 0.5 + Vector2(0, -cell), area, heir, Vector2.ZERO, cell) == heir + Vector2i(0, -1), "one cell up is the tile north")
	ok(SandboxScreen.tile_at(area * 0.5 + Vector2(cell * 0.5, 0), area, heir, Vector2.ZERO, cell) == heir, "half a cell to the right is still the heir's tile")
	ok(SandboxScreen.tile_at(area * 0.5, area, heir, Vector2(3, 0), cell) == heir + Vector2i(3, 0), "a camera offset moves the view")


func test_steps() -> void:
	ok(SandboxScreen.step_for(Vector2.ZERO) == Vector2i.ZERO, "no move is no step")
	ok(SandboxScreen.step_for(Vector2(0.05, 0.05)) == Vector2i.ZERO, "a move under the threshold is no step")
	ok(SandboxScreen.step_for(Vector2(1, 0.1)) == Vector2i(1, 0), "a move mostly east is one step east")
	ok(SandboxScreen.step_for(Vector2(-1, -1)) == Vector2i(-1, -1), "a diagonal move is one diagonal step")
	ok(SandboxScreen.step_for(Vector2(0, 1)) == Vector2i(0, 1), "a move south is one step south")


func test_routes() -> void:
	var d := _house()
	var s := GameSandbox.start(d)
	var from := s.heir
	ok(s.set_route(from)["ok"] and s.route.is_empty(), "a route to the tile the heir stands on is empty and fine")
	ok(not s.walk_one(), "walking with no route does nothing")
	# A dry target a few tiles away, found by looking, so the test follows the seed and never hard-codes a map.
	var target := Vector2i(-99, -99)
	var planned := {"ok": false, "why": "", "steps": 0}
	for r in range(2, 9):
		for dz in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if target.x != -99 or (absi(dx) != r and absi(dz) != r):
					continue
				var t := from + Vector2i(dx, dz)
				if GameWorldGen.tile(d, t.x, t.y)["water"] or not GameWorldGen.in_world(t.x, t.y):
					continue
				var p := s.set_route(t)
				if p["ok"] and int(p["steps"]) >= 2:
					target = t
					planned = p
	ok(target.x != -99, "a dry tile a few steps away can be routed to")
	if target.x == -99:
		return
	ok(planned["steps"] == s.route.size() and s.route.back() == target, "the route ends at the target")
	var walked := 0
	while not s.route.is_empty() and walked < 200:
		ok(s.walk_one(), "each step of the route is taken")
		walked += 1
	ok(s.heir == target, "walking the route brings the heir to the target")
	# Water: find a wet tile near the heir on this seed; a route there is refused (the walker keeps off water).
	var wet := Vector2i(-99, -99)
	for dz in range(-6, 7):
		for dx in range(-6, 7):
			var t := s.heir + Vector2i(dx, dz)
			if wet.x == -99 and GameWorldGen.in_world(t.x, t.y) and GameWorldGen.tile(d, t.x, t.y)["water"]:
				wet = t
	if wet.x == -99:
		print("note: no water within six tiles of the heir on this seed; the water route was not checked")
	else:
		var refused := s.set_route(wet)
		ok(not refused["ok"] and str(refused["why"]) != "", "a route onto water is refused with a reason")
		ok(s.route.is_empty(), "a refused route leaves no route")


func _hire(d: GameDynasty, id: String) -> void:
	d.party.members.append({"id": id, "name": GameParty.def(id)["name"], "hp": 1, "mp": 0, "level": 10, "gen": 1,
		"due": 0.0, "battles": 0, "hired_gen": 1, "diseases": []})
	d.party.history[id] = {"name": GameParty.def(id)["name"], "status": "serving", "gen": 1, "first_gen": 1, "battles": 0,
		"fallen": [], "line": 0, "past": [], "born": d.world.year - 30.0, "rolled": d.world.year}


## The build controls and the companion orders the sandbox screen drives: the pieces, a legal placement and its removal
## with the refund's material, the orders turning in turn, and a refusal for someone not in the party.
func test_build_and_orders() -> void:
	var d := _house()
	var s := GameSandbox.start(d)
	s.heir = Vector2i(int(GameBuild.base()["x"]), int(GameBuild.base()["z"]))   # the family builds on its plot
	ok(s.build_kinds() == ["wall", "floor", "road", "door", "stairs", "bed", "anvil", "hearth", "roof", "trough", "dummy", "bookshelf", "table", "altar", "cabinet", "strongbox"], "the pieces are the ones the data lists, in order")
	for m in GameBuild.pieces()["wall"]["cost"]:
		GameCraft.add_material(d, str(m), 200)
	d.heir.gold = 5000
	var placed := false
	for dz in [-1, 0, 1]:
		for dx in [-1, 0, 1]:
			if not placed and (dx != 0 or dz != 0) and s.build_check("wall", dx, dz) == "":
				var t := s.heir + Vector2i(dx, dz)
				var r := s.build("wall", dx, dz)
				ok(r["ok"] and GameBuild.kind_at(d, t.x, -1, t.y) == "wall", "a legal wall is placed")
				ok(s.build_check("wall", dx, dz) != "", "a placed wall cannot be placed again on its tile")
				var back := s.remove_at(dx, dz)
				ok(back["ok"] and GameBuild.kind_at(d, t.x, -1, t.y) == "", "a wall taken down leaves the ground")
				ok(s.build_check("wall", dx, dz) == "", "a tile with nothing on it can take a wall again")
				placed = true
	ok(placed, "a legal wall tile can be found beside the heir")
	var orders: Array = GameCompanions.ORDERS.duplicate()   # follow, stay, gather, guard, watch ... and round to follow again
	orders.append("follow")
	_hire(d, "bren_cask")
	var s2 := GameSandbox.start(d)
	var seen: Array = []
	for i in orders.size() - 1:
		var r := s2.cycle_order("bren_cask")
		ok(r["ok"], "a companion's order can be cycled")
		seen.append(GameCompanions.order_of(d, "bren_cask"))
	ok(seen == orders.slice(1), "the orders turn in turn: %s" % ", ".join(orders.slice(1)))
	ok(not s2.cycle_order("nobody")["ok"], "cycling an order for someone not in the party is refused")


func test_day() -> void:
	var d := _house()
	var look := GameDay.look(d)
	ok(look.has("light") and look.has("weather") and look.has("tint"), "the day gives its light, weather and tint")
	ok((look["tint"] as Array).size() == 3, "the tint has three parts")
	ok(float(look["light"]) >= 0.0 and float(look["light"]) <= 1.0, "the light is between 0 and 1")
	var screen := SandboxScreen.new()
	ok(is_equal_approx(float(SandboxScreen.setting("cell_px")), 16.0), "the screen can be made without a window")
	screen.free()


## The creatures' level tags and the smoke cloud's look: a colour and a mark for each band (so colour is never the only cue), the name a
## click shows, and the cloud's puffs a hash of their number, inside the cloud, and still with reduced motion.
func test_levels_ui() -> void:
	var colours := {}
	var marks := {}
	for b in GameLevels.bands():
		colours[SandboxScreen.band_color(str(b["id"])).to_html()] = true
		marks[GameLevels.mark(str(b["id"]))] = true
	ok(colours.size() == 5 and marks.size() == 5, "five bands, five colours and five marks")
	ok(SandboxScreen.band_color("trivial") == Kit.dim() and SandboxScreen.band_color("easy") == Kit.good() and SandboxScreen.band_color("deadly") == Kit.bad(), "the colours come from the Kit's tokens (grey, green, red)")
	UiSettings.set_access("colour_blind", true)
	ok(SandboxScreen.band_color("easy") == Kit.good() and SandboxScreen.band_color("easy") != Color("#6fcf6f"), "and follow the colour-blind setting")
	UiSettings.set_access("colour_blind", false)
	var scr := SandboxScreen.new()
	ok(scr._named_text({"name": "Wolf", "level": 12, "con": "easy"}) == "Wolf  Lv 12 %s" % GameLevels.mark("easy"), "a click names a creature with its level and mark")
	ok(scr._named_text({"name": "Tess"}) == "Tess", "and anything else as before")
	scr.free()
	UiSettings.set_access("reduced_motion", false)
	var a := WorldLook.smoke_puff(3, 28, 14.0, 5.0)
	ok(a == WorldLook.smoke_puff(3, 28, 14.0, 5.0), "a puff is a hash of its number and the time")
	var inside := true
	var moved := false
	for i in 28:
		var p := WorldLook.smoke_puff(i, 28, 14.0, 7.0)
		inside = inside and Vector2(p["pos"]).length() <= 14.0 and float(p["alpha"]) > 0.0 and float(p["r"]) > 0.0
		moved = moved or Vector2(p["pos"]) != Vector2(WorldLook.smoke_puff(i, 28, 14.0, 70.0)["pos"])
	ok(inside, "every puff is over the zone")
	ok(moved, "and they drift with the time")
	UiSettings.set_access("reduced_motion", true)
	ok(WorldLook.clock() == 0.0, "with reduced motion the clock the cloud reads is still")
	UiSettings.set_access("reduced_motion", false)
