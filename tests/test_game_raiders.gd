## The raiders on the family's ground (GameHomeGuard.figures) under the pointer: named with their level by a click, a tap and the mouse
## resting on them, in the view from above and at all four quarter turns of the 2.5D view; the menu and a double click send the heir to stand
## with the guards; hostile dots on the minimap while raiders are there and seen, none else; the level the one the event's own fight gives; and
## the raid the same for it (no die, no change to the standoff).
## Run: godot --headless --path . -s res://tests/test_game_raiders.gd
extends SceneTree

const SandboxScreen := preload("res://ui/play/sandbox_screen.gd")
const GameApp := preload("res://ui/play/game_app.gd")
const UiSettings := preload("res://ui/play/ui_settings.gd")
const GraphicsSettings := preload("res://ui/play/graphics_settings.gd")
const MinimapPane := preload("res://ui/play/minimap_pane.gd")
const DIR := "user://test_raiders/"

var fails := 0
var checks := 0
var app: Node
var scr: Control
var d: GameDynasty


func ok(cond: bool, what: String) -> void:
	checks += 1
	if not cond:
		fails += 1
		print("FAIL: ", what)


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	GameData.load_all()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DIR))
	GameDynasty.save_path = DIR + "save.json"
	GameSaves.base = GameDynasty.save_path
	UiSettings.path = DIR + "settings.cfg"
	UiSettings.set_access("reduced_motion", true)   # (the figures stand where they are, the view turns at once)
	UiSettings.force_touch = 0
	root.size = Vector2i(1280, 720)
	for view in ["top", "25d"]:
		GraphicsSettings.set_world_view(view)
		await open()
		test_core(view)
		for turn in (4 if view == "25d" else 1):
			await test_pointer(view, turn)
		test_touch(view)
		test_minimap()
		test_tags()
		test_no_raid(view)
		app.queue_free()
		await process_frame
	UiSettings.force_touch = -1
	print("%d checks, %d failures" % [checks, fails])
	quit(1 if fails > 0 else 0)


## The heir at home with a guard, and thieves at blows with them.
func open() -> void:
	app = GameApp.new()
	root.add_child(app)
	for _i in 4:
		await process_frame
	app.new_game("Tess", "warrior", "faetouched", 77, "human")
	d = app.dynasty
	d.pending_event = {}
	d.heir.gold = 1000
	d.heir.level = 12
	var id := "bren_cask"
	d.party.members.append({"id": id, "name": GameParty.def(id)["name"], "hp": 1, "mp": 0, "level": d.heir.level, "gen": d.gen, "due": 0.0, "battles": 0, "hired_gen": 1, "diseases": [], "order": "guard"})
	d.party.history[id] = {"name": GameParty.def(id)["name"], "status": "serving", "gen": 1, "first_gen": 1, "battles": 0, "fallen": [], "line": 0, "past": [], "born": d.world.year - 30.0, "rolled": d.world.year}
	d.party.rest(d)
	app.show_sandbox()
	scr = app.current
	scr.set_process(false)
	var b := GameBuild.base()
	scr.sb.heir = Vector2i(floori(float(b["x"])), floori(float(b["z"])))
	scr.sb.companions = GameCompanions.agents_for(d, float(scr.sb.heir.x) + 0.5, float(scr.sb.heir.y) + 0.5)
	d.flags[str(GameRaids.setting("counter_flag"))] = 1
	GameEvents.begin(d, str(GameRaids.data()["kinds"]["thieves"]["event"]), "raid")
	for _i in 200:
		calm()
		scr.sb.step(1)
		if str(scr.sb.standoff.get("phase", "")) == "clash":
			break
	ok(str(scr.sb.standoff.get("phase", "")) == "clash", "the guards have met the thieves")
	await frame()


func calm() -> void:
	scr.sb.creatures = []
	scr.sb.rest_until = INF


## A frame of the screen with the world's clock held (no tick passes, so nobody moves).
func frame() -> void:
	scr._tick_wait = 100.0
	scr._process(0.0)
	await process_frame


func area() -> Vector2:
	return Vector2(scr.size.x, scr.size.y - scr.BAR)


## The middle of a raider's picture on the map area, from the camera itself in 2.5D (its own unproject, not the view's `project`).
func middle(a: Dictionary, view: String) -> Vector2:
	var tex: Texture2D = scr.SpriteArt.creature(str(a["id"]))
	if view == "25d":
		var s: Sprite3D = scr.view3d.sprites["c%s" % a["uid"]]
		var v: SubViewport = scr.view3d.viewport
		var at: Vector2 = scr.view3d.camera.unproject_position(s.position + Vector3(0, float(s.get_meta("h")) * 0.5, 0))
		return at / Vector2(v.size) * (Vector2(v.size) * float(scr.view3d.pixel_scale)) + (area() - Vector2(v.size) * float(scr.view3d.pixel_scale)) * 0.5
	var cell: float = scr._cell()
	var w := minf(tex.get_width() * float(scr.setting("creature_pixel")) / 16.0, float(scr.setting("creature_max_tiles")))
	return (Vector2(float(a["x"]), float(a["z"])) - Vector2(scr.sb.heir) - scr.cam) * cell + area() * 0.5 + Vector2(0, cell * (0.3 - w * float(tex.get_height()) / float(tex.get_width()) * 0.5))


func test_core(view: String) -> void:
	var sb: GameSandbox = scr.sb
	var all := GameHomeGuard.raiders(sb)
	ok(all.size() == 2, "%s: two thieves are there to be named (%d)" % [view, all.size()])
	var level := GameEvents.fight_level(d, GameEvents.event_def("raid_thieves")["choices"][1]["outcomes"]["always"]["fight"])
	for a in all:
		ok(int(a["level"]) == level and level >= 1, "their level is the one riding out would meet (%d)" % level)
		var n := sb.name_at(float(a["x"]), float(a["z"]))
		ok(str(n["kind"]) in ["raider", "companion"], "a raider is named where it stands (%s)" % str(n))
	var met: Array = GameEvents._build_foes(d, GameEvents.event_def("raid_thieves")["choices"][1]["outcomes"]["always"]["fight"])
	ok(int(met[0]["level"]) == level and str(met[0]["id"]) == str(all[0]["id"]), "and the fight's own foes are of that level")
	var acts := sb.thing_actions(GameHomeGuard.named(sb, all[0])).map(func(x): return x["id"])
	ok(acts == ["attack", "stand", "walk"], "the menu offers to set on them, to stand with the guards and to walk there, never taming (%s)" % str(acts))


func test_pointer(view: String, turn: int) -> void:
	var tag := "%s turn %d" % [view, turn]
	if view == "25d":
		scr.camera.turns = turn
		scr.view3d.turn_to(turn, true)
	await frame()
	await frame()
	var sb: GameSandbox = scr.sb
	var before := JSON.stringify([sb.standoff["phase"], sb.standoff["n"], sb.standoff["foes"].map(func(f): return [f["at"], f["gone"]])])
	var dice: int = d.rng.state
	var picked := {}
	for a in GameHomeGuard.raiders(sb):
		var p := middle(a, view)
		ok(Rect2(Vector2.ZERO, area()).has_point(p), "%s: the raider is on the screen (%s)" % [tag, str(p)])
		var got: Dictionary = scr._raider_at(p, area())
		ok(not got.is_empty(), "%s: the pointer finds a raider in the middle of its picture" % tag)
		if got.is_empty():
			continue
		picked[str(got["uid"])] = true
		scr._name_tag = {}
		scr._tap(p, area())
		ok(str(scr._name_tag.get("text", "")) == "Road Bandit  Lv %d %s" % [int(got["level"]), GameLevels.mark(sb.con(int(got["level"])))], "%s: a click names it with its level (%s)" % [tag, str(scr._name_tag.get("text", ""))])
		ok(scr.last_line == GameHomeGuard.about(sb) and scr.last_line.contains("stand with the guards"), "%s: and the line says what can be done (%s)" % [tag, scr.last_line])
		ok(sb.route.is_empty(), "%s: a click walks nowhere" % tag)
		scr._name_tag = {}
		var move := InputEventMouseMotion.new()
		move.position = root.get_final_transform() * (scr.get_global_transform() * (p + Vector2(0, scr.BAR)))
		root.push_input(move)
		scr._hover_raider()
		ok(str(scr._hover.get("uid", "")) == str(got["uid"]), "%s: the mouse resting on it finds it (%s)" % [tag, str(scr._hover)])
		scr._double_click(p, area())
		ok(not sb.route.is_empty() and str(sb.prey.get("named", {}).get("uid", "")) == str(got["uid"]) and maxi(absi(sb.route.back().x - floori(float(got["x"]))), absi(sb.route.back().y - floori(float(got["z"])))) <= 1, "%s: a double click goes after it (%s)" % [tag, scr.last_line])
		scr._stand_with_guards()
		var g := GameHomeGuard.nearest_guard(sb)
		ok(sb.prey.is_empty() and (not sb.route.is_empty() and maxi(absi(sb.route.back().x - g.x), absi(sb.route.back().y - g.y)) == 1 or maxi(absi(sb.heir.x - g.x), absi(sb.heir.y - g.y)) <= 1), "%s: standing with the guards walks to them instead" % tag)
		sb.cancel_walk()
	ok(picked.size() >= 1, "%s: raiders were picked (%d)" % [tag, picked.size()])
	ok(scr._raider_at(Vector2(4, 4), area()).is_empty(), "%s: none in an empty corner" % tag)
	ok(before == JSON.stringify([sb.standoff["phase"], sb.standoff["n"], sb.standoff["foes"].map(func(f): return [f["at"], f["gone"]])]) and d.rng.state == dice, "%s: the raid is as it was, and no die fell" % tag)




func test_touch(view: String) -> void:
	UiSettings.force_touch = 1
	var a: Dictionary = GameHomeGuard.raiders(scr.sb)[0]
	scr._name_tag = {}
	scr._tap(middle(a, view), area())
	ok(str(scr._name_tag.get("text", "")).begins_with("Road Bandit  Lv "), "%s: a tap on a touch screen names it too" % view)
	ok(not scr.sb.route.is_empty(), "%s: and goes after it, as a tap on any creature does" % view)
	ok(not scr.sb.prey.is_empty(), "%s: to fight it" % view)
	scr.sb.cancel_walk()
	UiSettings.force_touch = 0


func test_minimap() -> void:
	var sb: GameSandbox = scr.sb
	var dots := MinimapPane.Dots.hostiles(sb)
	ok(dots.size() == 2 and dots.all(func(a): return a.has("raider")), "the minimap has a hostile dot for each raider (%d)" % dots.size())
	var weather: String = d.world.weather_id
	var kept := sb.heir
	d.world.weather_id = "fog"
	sb.heir = kept + Vector2i(60, 0)
	ok(GameWeatherFx.view_radius(d) > 0.0 and MinimapPane.Dots.hostiles(sb).is_empty(), "none for those lost in the fog")
	sb.heir = kept
	d.world.weather_id = weather
	ok(MinimapPane.Dots.hostiles(sb).size() == 2, "and back when they are seen")


## The level tags of a crowd: none over another, and none lost.
func test_tags() -> void:
	var wide := func(t: String) -> Vector2: return Vector2(6.0 * float(t.length()), 14.0)
	var chip := func(t: String, x: float, y: float) -> Dictionary: return {"text": t, "band": "even", "at": Vector2(x, y)}
	var one: Array = SandboxScreen.spread_tags([chip.call("Lv 3 =", 100, 100)], wide)
	ok(one.size() == 1 and one[0]["text"] == "Lv 3 =" and (one[0]["box"] as Rect2).position == Vector2(79, 85), "a tag by itself is where it always was")
	var far: Array = SandboxScreen.spread_tags([chip.call("Lv 3 =", 100, 100), chip.call("Lv 3 =", 200, 100)], wide)
	ok(far.size() == 2 and far.all(func(t): return t["n"] == 1), "two of a level apart have one each")
	var crowd: Array = []
	for i in 14:
		crowd.append(chip.call("Lv %d v" % [16 if i % 4 != 0 else 17 + i % 3], 100.0 + 11.0 * float(i % 5), 100.0 + 9.0 * float(i / 5)))
	var out: Array = SandboxScreen.spread_tags(crowd, wide)
	ok(out.reduce(func(n, t): return n + int(t["n"]), 0) == 14, "every one of a crowd is counted")
	ok(range(out.size()).all(func(i): return range(i).all(func(j): return not (out[i]["box"] as Rect2).intersects(out[j]["box"]))), "and no tag lies over another (%d tags)" % out.size())
	ok(out.any(func(t): return str(t["text"]).contains(" x")), "those that say the same share one: %s" % str(out.map(func(t): return t["text"])))
	ok(SandboxScreen.spread_tags([], wide).is_empty(), "nobody, no tag")


func test_no_raid(view: String) -> void:
	var sb: GameSandbox = scr.sb
	var p := middle(GameHomeGuard.raiders(sb)[0], view)
	sb.standoff = {}
	ok(MinimapPane.Dots.hostiles(sb).is_empty() and GameHomeGuard.raiders(sb).is_empty(), "%s: with no raid there are no dots" % view)
	ok(scr._raider_at(p, area()).is_empty(), "%s: and nobody to name" % view)
