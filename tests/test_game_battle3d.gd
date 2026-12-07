## The battle's stage in 2.5D (ui/play/battle_stage3d.gd, data/art/battle3d.json): with the Graphics setting World view at 2.5D the
## battle screen draws its land as a small 3D stage (a SubViewport scaled up with nearest filtering, an orthographic camera) in place
## of the painted scenery, and with "top" no stage node exists and the screen is as before; the stage builds for every scenery
## scene, every place of the world, a town, a legend's lair, by day, by night and in a fog, without a script error; its layout is
## the same for the same place and keeps low things on the floor; the validator catches bad data; the stage reads the dynasty and
## changes nothing; reduced motion holds it still and draws it once; a phone's picture stays small; it works in the map's fight;
## and a seeded fight played through the screen with 2.5D on ends exactly as the same fight played bare.
## Run: godot --headless --path . -s res://tests/test_game_battle3d.gd
extends SceneTree

const Scen := preload("res://tests/round_scenarios.gd")
const GameApp := preload("res://ui/play/game_app.gd")
const UiSettings := preload("res://ui/play/ui_settings.gd")
const TouchHint := preload("res://ui/play/touch_hint.gd")
const GraphicsSettings := preload("res://ui/play/graphics_settings.gd")
const SceneryArt := preload("res://ui/play/scenery_art.gd")
const BattleStage3D := preload("res://ui/play/battle_stage3d.gd")
const BattleView := preload("res://ui/play/battle_view.gd")
const DIR := "user://test_battle3d/"

var fails := 0
var checks := 0
var app: Node


func ok(cond: bool, what: String) -> void:
	checks += 1
	if not cond:
		fails += 1
		print("FAIL: ", what)


func _init() -> void:
	_run.call_deferred()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _run() -> void:
	GameData.load_all()
	DirAccess.make_dir_recursive_absolute(DIR)
	GameDynasty.save_path = DIR + "save.json"
	UiSettings.path = DIR + "settings.cfg"
	DirAccess.remove_absolute(UiSettings.path)
	UiSettings.scale = 1.0
	UiSettings.force_mobile = 0
	UiSettings.force_touch = 0
	TouchHint.finger = false
	UiSettings.set_access("reduced_motion", false)
	ok(BattleStage3D.validate().is_empty(), "the stage's data is sound: %s" % str(BattleStage3D.validate()))
	test_validator()
	test_layout()
	await test_every_stage()
	await test_light()
	await test_motion()
	await test_phone()
	await test_screen()
	await test_map_fight()
	await test_fights_end_alike()
	GraphicsSettings.set_world_view("top")
	UiSettings.set_access("reduced_motion", false)
	for f in DirAccess.get_files_at(DIR):
		DirAccess.remove_absolute(DIR + f)
	print("2.5D battle stage tests: %d checks, %d failures" % [checks, fails])
	quit(1 if fails > 0 else 0)


func _house(seed_value: int = 7) -> GameDynasty:
	var d := GameDynasty.new_game(seed_value, "Tess", "warrior", "faetouched", "human")
	d.pending_event = {}
	return d


## A stage for `d`'s fight `b`, in the tree at the size of a desktop arena.
func _stage(d: GameDynasty, b: Variant, area := Vector2(1240, 460)) -> Control:
	var s: Control = BattleStage3D.new()
	s.size = area
	root.add_child(s)
	s.setup(d, b)
	return s


## A legend's fight, as the screenshot tool makes one: the creature dressed as a legend, fought in its lair.
func _legend(d: GameDynasty, id: String) -> GameBattle:
	var lg := d._begin_battle([d._make_enemy(GameCombat.creature_def(id), 1.0, 1.0, 25)], "legend")
	GameVariety.dress_boss(d, lg.enemies[0])
	return lg


# ---------------------------------------------------------------- the data

func test_validator() -> void:
	var good: Dictionary = BattleStage3D.data().duplicate(true)
	var breaks := {
		"a missing key": func(x): x.erase("stages"),
		"a pitch out of range": func(x): x["pitch"] = 95.0,
		"a horizon out of range": func(x): x["horizon"] = 0.9,
		"a camera far plane short of its distance": func(x): x["far"] = 10.0,
		"an unknown shape": func(x): x["kinds"]["oak"]["shape"] = "teapot",
		"too few colours for a shape": func(x): x["kinds"]["oak"]["colors"] = [[0.1, 0.2, 0.3]],
		"a colour out of range": func(x): x["kinds"]["bush"]["colors"][0] = [2.0, 0.0, 0.0],
		"a size upside down": func(x): x["kinds"]["bush"]["size"] = [1.0, 0.5],
		"a stage naming an unknown kind": func(x): x["stages"]["plains"]["props"].append({"kind": "unicorn", "band": "back", "count": 1}),
		"an unknown band": func(x): x["stages"]["plains"]["props"][0]["band"] = "sky",
		"a tall thing on the floor": func(x): x["stages"]["plains"]["props"].append({"kind": "oak", "band": "floor", "count": 1}),
		"a count of none": func(x): x["stages"]["plains"]["props"][0]["count"] = 0,
		"a place across out of range": func(x): x["stages"]["halls"]["props"][1]["at"] = [2.0],
		"a ground with no colour": func(x): x["stages"]["plains"]["ground"] = "lava_lamp",
		"a stage with no sky": func(x): x["stages"]["plains"].erase("sky"),
		"a ground shade that brightens": func(x): x["stages"]["cave"]["ground_shade"] = 0.5,
		"a scenery scene with no stage": func(x): x["stages"].erase("swamp"),
		"a kind on no stage": func(x): x["kinds"]["spare"] = {"shape": "rock", "colors": [[0.5, 0.5, 0.5], [0.4, 0.4, 0.4]], "size": [0.5, 0.8]},
		"extras without the legend": func(x): x["extras"].erase("legend"),
		"a wall on the floor": func(x): x["stages"]["cave"]["props"][0]["band"] = "floor",
		"a phone's picture too small": func(x): x["max_size_mobile"] = [8, 8],
	}
	for what in breaks:
		var dat: Dictionary = good.duplicate(true)
		breaks[what].call(dat)
		BattleStage3D._cache = dat
		ok(not BattleStage3D.validate().is_empty(), "battle3d.json: %s is caught" % what)
	BattleStage3D.reset()
	ok(BattleStage3D.validate().is_empty(), "and the data as shipped is sound")


func test_layout() -> void:
	SceneryArt._load()
	var stages: Dictionary = BattleStage3D.setting("stages")
	for sid in SceneryArt._data["scenes"]:
		ok(stages.has(sid), "the scenery scene %s has a stage" % sid)
	for l in GameData.world["locations"]:
		var id := str(l["id"])
		ok(stages.has(BattleStage3D.stage_of(id)), "%s is fought on a stage (%s)" % [id, BattleStage3D.stage_of(id)])
	ok(BattleStage3D.stage_of("whisperwood") == "forest" and BattleStage3D.stage_of("hollow_barrow") == "crypt", "a place's stage is its scenery scene")
	var a := BattleStage3D.layout("whisperwood", false)
	ok(not a.is_empty() and a == BattleStage3D.layout("whisperwood", false), "the same place gives the same layout")
	ok(a != BattleStage3D.layout("elderglade", false), "another place another layout")
	var floor_max := float(BattleStage3D.setting("floor_max"))
	var zb := BattleStage3D.back_z()
	var depth := float(BattleStage3D.setting("back_depth"))
	var low := true
	var inside := true
	for sid in stages:
		for place in [sid, "hearthmere", "kingshold"]:
			for p in BattleStage3D.layout(place, false):
				if float(p["z"]) > zb + depth + 0.5 and float(p["h"]) > floor_max + 0.001:
					low = false
				if absf(float(p["x"])) > float(BattleStage3D.setting("spread")) + 0.001 or float(p["z"]) < zb - 0.001:
					inside = false
	ok(low, "only low things stand on the floor in front of the back, where the fighters stand")
	ok(inside, "every prop stands on the stage")
	var town := BattleStage3D.layout("hearthmere", false).filter(func(p): return p["kind"] == "hut")
	ok(not town.is_empty(), "a town's stage has its huts")
	var lair := BattleStage3D.layout("hollow_barrow", true).filter(func(p): return p["kind"] == "lair_arch")
	ok(lair.size() == 1 and BattleStage3D.layout("hollow_barrow", false).filter(func(p): return p["kind"] == "lair_arch").is_empty(), "a legend's fight has its lair's arch, and only a legend's")
	var walls := BattleStage3D.layout("hollow_barrow", false).filter(func(p): return p["shape"] == "wall")
	ok(walls.size() == 1, "a dungeon has its back wall")


# ---------------------------------------------------------------- building

## Every stage builds, for every place of the world (in its weather and season), a town and a legend's lair.
func test_every_stage() -> void:
	var d := _house()
	var untouched := true
	var built := 0
	var all_nodes := true
	var places: Array = GameData.world["locations"].map(func(l): return str(l["id"]))
	SceneryArt._load()
	for sid in SceneryArt._data["scenes"]:
		places.append(sid)   # (a scene's id as a place: the stage of that scene, through the fallbacks)
	for place in places:
		d.world.location = place
		var before := JSON.stringify(d.to_dict())
		var rng_before := d.rng.state
		var s := _stage(d, null)
		await _frames(1)
		if JSON.stringify(d.to_dict()) != before or d.rng.state != rng_before:
			untouched = false
		var vp: SubViewport = s.get_node_or_null("Viewport")
		var props: MeshInstance3D = s.find_child("Props", true, false)
		var ground: MeshInstance3D = s.find_child("Ground", true, false)
		if vp == null or props == null or ground == null or ground.mesh == null or props.mesh == null or s.find_child("Shown", true, false) == null:
			all_nodes = false
			print("  stage of %s is missing a part" % place)
		else:
			built += 1
		s.queue_free()
	await _frames(1)
	ok(all_nodes and built == places.size(), "the stage builds for every place and scene (%d of %d)" % [built, places.size()])
	ok(untouched, "building the stages changed nothing of the dynasty and drew no die")
	for id in ["hollow_king", "vaerthax"]:
		if GameCombat.creature_def(id).is_empty():
			continue
		var lg := _legend(d, id)
		var fight_before := JSON.stringify(d.to_dict())
		var dice := lg.rng.state
		var s := _stage(d, lg)
		await _frames(1)
		ok(JSON.stringify(d.to_dict()) == fight_before and lg.rng.state == dice, "%s: the stage changed nothing of the fight" % id)
		ok(s.legend and s.place == GameVariety.arena_place(lg) and s.find_child("Glow", true, false).mesh != null, "%s's fight is on its lair's stage with the braziers lit (%s)" % [id, s.place])
		s.queue_free()
		d.battle = null
	await _frames(1)


func test_light() -> void:
	var d := _house()
	d.world.location = "whisperwood"
	d.world.weather_id = "clear"
	d.world_seconds = 0.0
	var noon := GameDay.look(d)
	var s := _stage(d, null)
	var sky_day: Color = s.env.background_color
	var sun_day: float = s.sun.light_energy
	s.queue_free()
	# the middle of the night
	var day_s := float(GameDay.data()["settings"]["day_seconds"])
	var start := float(GameDay.data()["settings"]["start_phase"])
	d.world_seconds = posmod(int((0.0 - start) * day_s), int(day_s))
	var night := GameDay.look(d)
	var s2 := _stage(d, null)
	ok(float(night["light"]) < float(noon["light"]), "the clock is at night for the test (%.2f, %.2f)" % [night["light"], noon["light"]])
	ok(s2.sun.light_energy < sun_day and s2.env.background_color.get_luminance() < sky_day.get_luminance(), "the stage is darker at night, its sky too")
	ok(not s2.env.fog_enabled, "no fog in clear weather")
	s2.queue_free()
	var foggy := ""
	for w in GameDay.data()["weather_look"]:
		if float(GameDay.weather_look(str(w))["fog"]) > 0.05:
			foggy = str(w)
			break
	if foggy != "":
		d.world.weather_id = foggy
		var s3 := _stage(d, null)
		ok(s3.env.fog_enabled and s3.env.fog_density > 0.0, "a fog (%s) lays its fog over the stage" % foggy)
		s3.queue_free()
	await _frames(1)


func test_motion() -> void:
	var d := _house()
	d.world.location = "hollow_barrow"
	UiSettings.set_access("reduced_motion", false)
	var s := _stage(d, null)
	ok(s.animating and s.is_processing() and s.viewport.render_target_update_mode == SubViewport.UPDATE_ALWAYS, "with motion the stage sways and its flames flicker")
	var swayed := false
	for i in 40:
		s._process(0.12)
		if s.sway != 0.0:
			swayed = true
	ok(swayed and s.sway == roundf(s.sway), "the camera sways by whole rendered pixels")
	s.queue_free()
	UiSettings.set_access("reduced_motion", true)
	var still := _stage(d, null)
	ok(not still.animating and not still.is_processing(), "with reduced motion nothing on the stage moves")
	ok(still.viewport.render_target_update_mode == SubViewport.UPDATE_ONCE, "and it is drawn once, not every frame")
	var at: Transform3D = still.camera.transform
	for i in 10:
		await process_frame
	ok(still.camera.transform == at and still.sway == 0.0, "the camera holds still")
	still.size = Vector2(900, 380)
	await _frames(1)
	ok(still.viewport.render_target_update_mode == SubViewport.UPDATE_ONCE and still.vp_size.x == ceili(900.0 / still.pixel_scale), "a new size is drawn once more, at its own size")
	still.queue_free()
	UiSettings.set_access("reduced_motion", false)
	await _frames(1)


func test_phone() -> void:
	var d := _house()
	d.world.location = "kingshold"
	var desk := _stage(d, null, Vector2(2400, 900))
	var mx: Array = BattleStage3D.setting("max_size")
	ok(desk.vp_size.x <= int(mx[0]) and desk.vp_size.y <= int(mx[1]), "a big window's picture is held to the most (%s)" % str(desk.vp_size))
	ok(desk.shown.size.x >= 2400.0 and desk.shown.size.y >= 900.0, "and still covers the arena")
	desk.queue_free()
	UiSettings.force_mobile = 1
	var phone := _stage(d, null, Vector2(2400, 700))
	var pm: Array = BattleStage3D.setting("max_size_mobile")
	ok(phone.vp_size.x <= int(pm[0]) and phone.vp_size.y <= int(pm[1]), "a phone's picture is smaller still (%s)" % str(phone.vp_size))
	phone.queue_free()
	UiSettings.force_mobile = 0
	await _frames(1)


# ---------------------------------------------------------------- the screens

func _open_battle(d: GameDynasty) -> Control:
	app.dynasty = d
	d.auto_battle = false
	app.show_state()
	await _frames(4)
	return app.current


func test_screen() -> void:
	root.size = Vector2i(1280, 720)
	await _frames(2)
	app = GameApp.new()
	root.add_child(app)
	await _frames(2)
	app.new_game("Tess", "warrior", "faetouched", 77, "human")
	GraphicsSettings.set_world_view("top")
	var bv: Control = await _open_battle(Scen.make(8, "ranger", 2, "hunt"))
	ok(bv is BattleView, "the battle screen is up")
	ok(bv.stage == null and bv.arena.find_child("Stage3D", true, false) == null, "with the view from above no stage node exists")
	ok(bv.scenery != null, "and the painted scenery is drawn as before")
	GraphicsSettings.set_world_view("25d")
	bv = await _open_battle(Scen.make(8, "ranger", 2, "hunt"))
	var st: Node = bv.arena.find_child("Stage3D", true, false)
	ok(st != null and bv.stage == st and bv.scenery == null, "with 2.5D the stage is the backdrop, in the painted scenery's place")
	ok(st != null and st.get_index() == 0 and st.get_parent() == bv.arena, "under everything else in the arena")
	ok(bv.hero_node != null and bv.hero_node.get_parent() == bv.arena and bv.hero_node.get_index() > st.get_index(), "the figures stand over it, as they were")
	ok(bv.hero_node.find_children("*", "Panel", true, false).any(func(p): return p.has_meta("plate")), "and the names sit on their plates, as over scenery")
	await _frames(2)
	ok(st != null and (st as Control).size.is_equal_approx(bv.arena.size), "the stage fills the arena")


## A fight on the open world's map with 2.5D on: the battle screen over the map draws the stage.
func test_map_fight() -> void:
	GraphicsSettings.set_world_view("25d")
	var d := _house()
	app.dynasty = d
	var scr: Control = load("res://ui/play/sandbox_screen.gd").new()
	scr.app = app
	scr.size = Vector2(1280, 720)
	root.add_child(scr)
	await _frames(2)
	scr.sb.creatures.clear()
	var p: Vector2 = scr.sb.heir_point()
	var a := GameBehaviour.new_agent(901, "wolf", p.x + 0.5, p.y)
	a["mode"] = "chase"
	scr.sb.creatures.append(a)
	scr.sb._contact()
	ok(d.battle != null, "a hunter reaches the heir: a fight on the map")
	await _frames(3)
	ok(scr._fight != null and scr._fight.stage != null and scr._fight.arena.find_child("Stage3D", true, false) != null, "the map's fight is drawn on the 2.5D stage")
	scr.queue_free()
	await _frames(2)


## Fights played through the battle screen with 2.5D on end exactly as the same fights played bare.
func test_fights_end_alike() -> void:
	GraphicsSettings.set_world_view("25d")
	for c in [[8, "ranger", 2, "hunt"], [9, "mage", 1, "legend"], [6, "cleric", 0, "hunt"]]:
		var tag := "%d %s x%d %s" % c
		var d := Scen.make(c[0], c[1], c[2], c[3])
		var b := d.battle
		var guard := 0
		while not b.is_over() and guard < Scen.GUARD:
			guard += 1
			GameTactics.auto_turn(b)
		d.finish_battle()
		var bare := _end(d, b)
		var d2 := Scen.make(c[0], c[1], c[2], c[3])
		var bv: Control = await _open_battle(d2)
		var b2 := d2.battle
		ok(bv.stage != null, "%s: the stage is drawn" % tag)
		guard = 0
		while not b2.is_over() and guard < Scen.GUARD:
			guard += 1
			await bv._do(func(): GameTactics.auto_turn(b2))
		await _frames(2)
		d2.finish_battle()
		var shown := _end(d2, b2)
		ok(shown["events"] == bare["events"], "%s: the same battle events on the 2.5D stage" % tag)
		ok(shown["log"] == bare["log"] and shown["state"] == bare["state"] and shown["rng"] == bare["rng"] and shown["dynasty"] == bare["dynasty"], "%s: the same log, end, dice and dynasty" % tag)


func _end(d: GameDynasty, b: GameBattle) -> Dictionary:
	var state := Scen.state_of(b)
	state.erase("rng")
	var flat := func(v: Variant) -> String: return JSON.stringify(JSON.parse_string(JSON.stringify(v)))
	var house: Dictionary = Scen.drop_sex(d.to_dict())
	# what the result screen hands out after a fight (an injury, the saga's hooks) is the screen's own rule (as test_game_moves)
	house.erase("saga")
	if typeof(house.get("heir")) == TYPE_DICTIONARY:
		house["heir"].erase("life")
	return {"log": flat.call(b.log), "events": flat.call(b.events), "state": flat.call(state), "rng": str(b.rng.state), "dynasty": flat.call(house)}
