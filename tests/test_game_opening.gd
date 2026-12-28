## Opening the open world behind its loading screen (ui/play/world_opening.gd): it ends on the open world's screen with the view whole and the
## panes up; the town plans made on workers are those made when asked; the world waits meanwhile and no key gets through; a test or a tool gets
## the screen at once; another screen coming first ends it. What is worked out ahead behind the title (world_ahead.gd), and the loading screen on
## coming to a place far off (loading_cover.gd). Also the copies of the saves (save_copies.gd) and the licences (licences_panel.gd).
## Run: godot --headless --path . -s res://tests/test_game_opening.gd
extends SceneTree

const LoadingCover := preload("res://ui/play/loading_cover.gd")
const GameApp := preload("res://ui/play/game_app.gd")
const SandboxScreen := preload("res://ui/play/sandbox_screen.gd")
const TitleScreen := preload("res://ui/play/title_screen.gd")
const MenuPanel := preload("res://ui/play/menu_panel.gd")
const AboutPanel := preload("res://ui/play/about_panel.gd")
const LicencesPanel := preload("res://ui/play/licences_panel.gd")
const SaveCopies := preload("res://ui/play/save_copies.gd")
const UiSettings := preload("res://ui/play/ui_settings.gd")
const GraphicsSettings := preload("res://ui/play/graphics_settings.gd")

const DIR := "user://test_copies"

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
	UiSettings.path = "user://test_opening.cfg"
	DirAccess.remove_absolute(UiSettings.path)
	GameDynasty.save_path = "user://test_opening_save.json"
	GameSaves.base = GameDynasty.save_path
	test_plans()
	for view in ["top", "25d"]:
		await test_opening(view)
	await test_ahead()
	await test_cover()
	for view in ["top", "25d"]:
		await test_arrive(view)
	await test_at_once()
	await test_overtaken()
	await test_copies()
	await test_licences()
	GameChunkStream.mode = GameChunkStream.Mode.AUTO
	GameChunkStream.reset()
	print("opening tests: %d checks, %d failures" % [checks, fails])
	quit(1 if fails > 0 else 0)


func _dyn(seed_value: int) -> GameDynasty:
	var d := GameDynasty.new_game(seed_value, "Tess", "warrior", "faetouched", "human")
	d.pending_event = {}
	return d


func _plans(d: GameDynasty) -> String:
	var out := []
	for a in GameWorldGen.anchors():
		if str(a["type"]) == "town":
			out.append([a["id"], var_to_str(GameTownPlan.home(str(a["id"])))])
	return str(out)


func test_plans() -> void:
	for sd in [7, 11, 4242]:
		var d := _dyn(sd)
		GameChunkStream.mode = GameChunkStream.Mode.OFF
		GameTownPlan.use(d.seed_value, d.town_gen)
		GameWorldGen.sync(d)
		ok(GameTownPlan.start_homes().is_empty(), "no worker, no jobs")
		GameTownPlan.reset()
		var asked := _plans(d)
		GameTownPlan.reset()
		GameChunkStream.mode = GameChunkStream.Mode.THREADED
		var jobs := GameTownPlan.start_homes()
		ok(jobs.size() == 4, "seed %d: the four towns are planned side by side (%d)" % [sd, jobs.size()])
		while GameTownPlan.take_homes(jobs, d.seed_value, d.town_gen) > 0:
			OS.delay_msec(5)
		ok(GameTownPlan._home.size() == 4, "all are kept")
		ok(_plans(d) == asked, "seed %d: they are the very plans made when asked" % sd)
		# a world changed under them
		GameTownPlan.reset()
		jobs = GameTownPlan.start_homes()
		while GameTownPlan.take_homes(jobs, d.seed_value + 1, d.town_gen) > 0:
			OS.delay_msec(5)
		ok(GameTownPlan._home.is_empty(), "plans of another world are dropped")
		GameTownPlan.reset()
	GameChunkStream.mode = GameChunkStream.Mode.AUTO


func _app(sd: int) -> Node:
	var app: Node = GameApp.new()
	app.stage_opening = true
	root.add_child(app)
	await process_frame
	app.dynasty = _dyn(sd)
	return app


func test_opening(view: String) -> void:
	GraphicsSettings.set_world_view(view)
	GameChunkStream.mode = GameChunkStream.Mode.THREADED
	var app: Node = await _app(21)
	var before: Control = app.current
	app.show_sandbox()
	var w: Control = app.opening_world
	ok(w != null and app.current == before and before.process_mode == Node.PROCESS_MODE_DISABLED, "%s: the loading screen stands over the screen before, which is held still" % view)
	app.show_sandbox()
	ok(app.opening_world == w, "asked for twice it opens once")
	var seen := {}
	var bar := 0.0
	var back := false
	var clock: float = app.dynasty.world_seconds
	var frames := 0
	while is_instance_valid(w) and not w.is_queued_for_deletion() and frames < 4000:
		seen[w.step] = true
		back = back or w.bar.value < bar
		bar = w.bar.value
		if app.current is SandboxScreen and app.current.opening:
			ok(app.dynasty.world_seconds == clock, "no time passes behind it") if not seen.has("clock") else null
			seen["clock"] = true
		frames += 1
		await process_frame
	ok(seen.has_all(["shores", "towns", "land", "people", "view"]) and not back, "%s: every step is taken and the bar never goes back (%s, %d frames)" % [view, seen.keys(), frames])
	var s: Control = app.current
	ok(s is SandboxScreen and not s.opening and app.opening_world == null, "it ends on the open world")
	ok(s.overlay.visible and s.map.visible and s.glow_layer.visible and s.sky_layer.visible, "with everything shown")
	ok(s.tile_view.opening_ms == 0.0 and (s.view3d == null or s.view3d.opening_ms == 0.0), "and the views at their usual pace")
	if view == "25d":
		ok(s.in_3d() and s.view3d.screen_whole() and s.view3d.viewport.render_target_update_mode == SubViewport.UPDATE_ALWAYS, "the 2.5D view whole and drawn")
	else:
		ok(s.tile_view.screen_share(Vector2(s.sb.heir) + s.cam, Vector2(s.size.x, s.size.y - s.BAR) * 0.5 / s._cell() + Vector2(1, 1)) == 1.0, "the view whole")
	var panes := s.get_children().filter(func(c): return c.has_meta("pane_hud")).size()
	ok(panes == s.HUD.size(), "the panes that stay up are up (%d)" % panes)
	var at: Vector2i = s.sb.heir
	await process_frame
	await process_frame
	ok(app.dynasty.world_seconds > clock, "and the world goes on")
	app.stage_opening = false
	app.show_sandbox()
	ok(app.current.sb.heir == at, "the heir stands where a world opened at once would have them")
	app.queue_free()
	await process_frame
	GameChunkStream.mode = GameChunkStream.Mode.AUTO
	GameChunkStream.reset()


## Behind the title the world likely to come next is worked out: a new house's by the seed it will get, or the newest save's.
func test_ahead() -> void:
	GameChunkStream.mode = GameChunkStream.Mode.THREADED
	GraphicsSettings.set_world_view("top")
	for n in GameSaves.slots():
		GameSaves.delete(n + 1)
	var app: Node = GameApp.new()
	app.stage_opening = true
	root.add_child(app)
	await process_frame
	await process_frame
	ok(app.current is TitleScreen and app.ahead != null and app.ahead.d != null and app.ahead.d.seed_value == app.next_seed(), "with no house saved, the world of the next new one is begun on")
	var sd: int = app.next_seed()
	ok(app.next_seed() == sd, "whose seed stays what it is")
	await _until_step(app, "done")
	ok(app.ahead.step == "done" and GameTownPlan._home.size() == 4 and GameWorldGen.world_gen() == GameWorldGen.WORLD_GEN, "its towns are planned")
	var trips := var_to_str(GameVillagers._trips)
	var kept: Dictionary = GameVillagers._trips.duplicate(true)   # (text rounds a number's last digit)
	ok(GameVillagers._trips.size() > 10, "and the ways of the people of the start town known (%d)" % GameVillagers._trips.size())
	app.new_game("Tess", "warrior", "faetouched", sd, "human")
	ok(app.ahead == null and app.dynasty.seed_value == sd, "the house is founded on it")
	ok(var_to_str(GameVillagers._trips) == trips and GameTownPlan._home.size() == 4, "and finds it all still there")
	GameWorldGen.use_world(1, 0)
	GameTownPlan.reset()
	GameWorldGen.use_world(sd, GameWorldGen.WORLD_GEN)
	GameTownPlan.use(sd, GameTownPlan.CURRENT)
	var again := {}
	for b in GameTown.all():
		if str(b["kind"]) == "house" and str(b["place"]) == str(GameData.world["start"]):
			for i in GameVillagers.residents(b).size():
				GameVillagers.trip_of(app.dynasty, b, i)
	for k in GameVillagers._trips:
		again[k] = GameVillagers._trips[k]
	ok(not again.is_empty() and again.keys().all(func(k): return not kept.has(k) or var_to_str(kept[k]) == var_to_str(again[k])), "the ways are those found when asked")
	# a house is saved: the title begins on it, the founding form on the next seed, and going on at once waits for the shores
	app.dynasty.save_to_disk()
	app.show_title()
	await process_frame
	await process_frame
	ok(app.ahead != null and app.ahead.d.seed_value == sd, "with a house saved, its world")
	app.current._show_page("new")
	for i in 600:
		if app.ahead.d != null and app.ahead.d.seed_value != sd:
			break
		await process_frame
	ok(app.ahead.d.seed_value == app.next_seed(), "on the founding form, the next house's")
	for i in 100:
		if app.ahead.busy():
			break
		await process_frame
	ok(app.ahead.busy(), "its shores are on a worker")
	var title: Control = app.current
	app.continue_game()
	ok(app.current == title and app.frame.get_child_count() > 1, "Continue meanwhile puts a loading screen up")
	for i in 3000:
		if app.current != title:
			break
		await process_frame
	ok(app.current != title and app.dynasty.seed_value == sd and app.ahead == null, "and goes on once they are made")
	app.queue_free()
	await process_frame
	var test_app: Node = GameApp.new()
	root.add_child(test_app)
	await process_frame
	await process_frame
	ok(test_app.ahead == null, "a test or a tool has nothing worked out ahead")
	test_app.queue_free()
	GameSaves.delete(1)
	await process_frame


func _until_step(app: Node, step: String) -> void:
	for i in 6000:
		if app.ahead == null or app.ahead.step == step:
			return
		await process_frame


## Set down far off (a flight, a waygate), the new view is made behind a loading screen while the world waits; a step or a door puts none up.
func test_arrive(view: String) -> void:
	GameChunkStream.mode = GameChunkStream.Mode.THREADED
	GraphicsSettings.set_world_view(view)
	var app: Node = await _app(21)
	app.show_sandbox(true)
	var s: Control = app.current
	for i in 3:
		await process_frame
	s.sb.heir += Vector2i(1, 0)
	await process_frame
	await process_frame
	ok(s.arriving == null, "%s: none for a step" % view)
	var to := GameWorldGen.anchor("ironford")
	s.sb.heir = Vector2i(int(to["x"]), int(to["z"]))
	await process_frame
	await process_frame
	ok(s.arriving != null and s.arriving.line.text == str(LoadingCover.words()["arrive"]), "%s: one comes up on a jump" % view)
	var clock: float = app.dynasty.world_seconds
	var still := true
	for i in 3000:
		if s.arriving == null:
			break
		still = still and app.dynasty.world_seconds == clock
		await process_frame
	ok(s.arriving == null and still, "%s: it goes, and no time has passed" % view)
	ok(s._view_share() >= 1.0 and s.tile_view.opening_ms == 0.0 and (s.view3d == null or s.view3d.opening_ms == 0.0), "%s: with the view whole and at its usual pace" % view)
	app.stage_opening = false
	to = GameWorldGen.anchor("kingshold")
	s.sb.heir = Vector2i(int(to["x"]), int(to["z"]))
	await process_frame
	await process_frame
	ok(s.arriving == null, "%s: a test or a tool gets the view at once" % view)
	app.queue_free()
	await process_frame
	GameChunkStream.mode = GameChunkStream.Mode.AUTO
	GameChunkStream.reset()


func test_cover() -> void:
	var host := Control.new()
	root.add_child(host)
	var seen := []
	var open := [false]
	var c: Control = LoadingCover.hold(host, "Down.", func(): seen.append(1), func(): return open[0])
	for i in 6:
		await process_frame
	ok(seen.is_empty() and c.line.text == "Down." and c.bar.value > 0.0, "a loading screen stands until what it waits for is ready")
	open[0] = true
	await process_frame
	await process_frame
	ok(seen == [1] and not is_instance_valid(c), "then the work is done once and it goes")
	host.queue_free()



func test_at_once() -> void:
	GraphicsSettings.set_world_view("top")
	var app: Node = await _app(21)
	app.show_sandbox()
	ok(app.current is SandboxScreen and not app.current.opening and app.opening_world == null, "without worker threads the screen is there at once")
	GameChunkStream.mode = GameChunkStream.Mode.THREADED
	app.show_sandbox(true)
	ok(app.current is SandboxScreen and app.opening_world == null, "and when it is asked for at once")
	app.queue_free()
	await process_frame


func test_overtaken() -> void:
	GameChunkStream.mode = GameChunkStream.Mode.THREADED
	var app: Node = await _app(22)
	app.show_sandbox()
	for i in 3:
		await process_frame
	app.show_title()
	await process_frame
	await process_frame
	ok(app.current is TitleScreen and app.opening_world == null and app.current.process_mode != Node.PROCESS_MODE_DISABLED, "another screen coming first ends it")
	app.queue_free()
	await process_frame
	GameChunkStream.mode = GameChunkStream.Mode.AUTO
	GameChunkStream.reset()


func test_copies() -> void:
	DirAccess.make_dir_recursive_absolute(DIR)
	for f in DirAccess.get_files_at(DIR):
		DirAccess.remove_absolute(DIR.path_join(f))
	ok(not SaveCopies.available() and SaveCopies.keep() == 0, "a computer keeps no copies")
	SaveCopies.fake_dir = DIR
	var app: Node = await _app(23)
	app.stage_opening = false
	app.use_slot(1)
	app.dynasty.save_to_disk()
	ok(SaveCopies.on() and SaveCopies.keep() == 1, "a house is copied")
	var files := DirAccess.get_files_at(DIR)
	ok(files.size() == 1 and files[0].ends_with("-slot1.glsave") and not files[0].contains("-gen"), "to one file whatever the generation: %s" % str(files))
	var r := GameSaves.import_file(DIR.path_join(files[0]))
	ok(r["ok"] and JSON.parse_string(r["json"])["seed"] == JSON.parse_string(FileAccess.get_file_as_string(GameSaves.path_for(1)))["seed"], "which Import from file reads back")
	ok(SaveCopies.keep() == 0, "a save that has not changed is not copied again")
	app.dynasty.heir.gold += 5
	app.dynasty.save_to_disk()
	ok(SaveCopies.keep() == 1 and DirAccess.get_files_at(DIR).size() == 1, "one that has is, over the last")
	app.dynasty.heir.gold += 5
	app.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	ok(SaveCopies.last["ok"] and SaveCopies.keep() == 0, "leaving the app writes them")
	app.show_state()
	MenuPanel.last_tab = "save"
	var m: Control = app.open_menu()
	ok(m.find_child("SaveCopiesRow", true, false) != null, "the options have the switch")
	app.set_save_copies(false)
	app.dynasty.heir.gold += 5
	app.dynasty.save_to_disk()
	ok(not SaveCopies.on() and SaveCopies.keep() == 0, "switched off, nothing is written")
	SaveCopies.set_on(true)
	FileAccess.open("user://test_not_a_folder", FileAccess.WRITE).store_string("x")
	SaveCopies.fake_dir = "user://test_not_a_folder/in"
	SaveCopies._paths.clear()
	ok(SaveCopies.keep() == 0 and not SaveCopies.last["ok"] and SaveCopies.line().contains("Export to file"), "a folder that cannot be written is told of, and nothing breaks")
	SaveCopies.fake_dir = ""
	app.queue_free()
	await process_frame


func test_licences() -> void:
	var parts := LicencesPanel.parts()
	var all := str(parts)
	ok(all.contains("Permission is hereby granted") and all.contains("Juan Linietsky") and all.contains("SIL OPEN FONT LICENSE") and all.contains("FreeType"), "the engine's, the font's and the parts' notices are there")
	ok(parts.all(func(p): return str(p[0]) != "" and str(p[1]).length() > 20), "none of them empty")
	var host := Control.new()
	host.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(host)
	var about: Control = AboutPanel.new()
	host.add_child(about)
	await process_frame
	var words := " ".join(about.find_children("*", "Label", true, false).map(func(l): return l.text))
	ok(words.contains("DMG Workshop. All rights reserved") and not words.contains("{"), "the credits name who made it")
	var b: Button = about.find_children("*", "Button", true, false).filter(func(x): return x.text == "Licences")[0]
	b.pressed.emit()
	await process_frame
	ok(about.get_children().any(func(c): return c.get_script() == LicencesPanel), "About opens them")
	host.queue_free()
	var cf := ConfigFile.new()
	cf.load("res://export_presets.cfg")
	for i in 6:
		ok(str(cf.get_value("preset.%d" % i, "include_filter", "")).contains("assets/fonts/LICENSE-*.txt"), "build %d carries the font's licence" % i)
	ok(not bool(cf.get_value("preset.0.options", "package/retain_data_on_uninstall")), "Android is not asked to keep data that the next key could not read")
