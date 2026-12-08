## The 2.5D backdrops of the title and life screens (ui/play/backdrop3d.gd, data/art/backdrop3d.json): with the Graphics setting
## World view at 2.5D the title shows a turning diorama of the home town and the life screen a small diorama of the heir's place in a
## window beside the journal; with "top" (and under the battery saver) no node is made; the diorama builds for every place of the
## world (towns, the wilds by biome, dungeons) by day, by night and in a fog without a script error; reduced motion holds the title
## still; nothing draws a die or changes the house; the validator catches bad data; the subtitle's strip keeps it readable; and the
## screens' buttons are still where a click lands, over the diorama, on a desktop and a phone.
## Run: godot --headless --path . -s res://tests/test_game_backdrop3d.gd
extends SceneTree

const GameApp := preload("res://ui/play/game_app.gd")
const UiSettings := preload("res://ui/play/ui_settings.gd")
const UiSkin := preload("res://ui/play/ui_skin.gd")
const TouchHint := preload("res://ui/play/touch_hint.gd")
const GraphicsSettings := preload("res://ui/play/graphics_settings.gd")
const Backdrop3D := preload("res://ui/play/backdrop3d.gd")
const TitleScreen := preload("res://ui/play/title_screen.gd")
const LifeScreen := preload("res://ui/play/life_screen.gd")
const DIR := "user://test_backdrop3d/"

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
	ok(Backdrop3D.validate().is_empty(), "the backdrops' data is sound: %s" % str(Backdrop3D.validate()))
	test_validator()
	test_layout()
	await test_absent()
	await test_every_place()
	await test_light()
	await test_motion()
	await test_dice()
	await test_screens()
	await test_phone()
	if app != null:
		app.queue_free()
		await _frames(2)
	GraphicsSettings.set_world_view("top")
	GraphicsSettings.set_battery_saver(false)
	UiSettings.set_access("reduced_motion", false)
	UiSettings.force_mobile = 0
	UiSettings.force_touch = 0
	for f in DirAccess.get_files_at(DIR):
		DirAccess.remove_absolute(DIR + f)
	print("2.5D screen backdrop tests: %d checks, %d failures" % [checks, fails])
	quit(1 if fails > 0 else 0)


func _house(seed_value: int = 7) -> GameDynasty:
	var d := GameDynasty.new_game(seed_value, "Tess", "warrior", "faetouched", "human")
	d.pending_event = {}
	return d


## A backdrop in the tree: the title's (the whole host) or a life's (in a window of `win`).
func _backdrop(p_mode: String, d: GameDynasty = null, area := Vector2(1280, 720), win := Vector2(260, 300)) -> Control:
	var host := Control.new()
	host.size = area
	root.add_child(host)
	var b: Control = Backdrop3D.attach(host, p_mode, d)
	if b != null and p_mode == "life":
		var w := Control.new()
		w.position = Vector2(300, 100)
		w.size = win
		host.add_child(w)
		b.set_frame(w)
	return b


func _drop(b: Control) -> void:
	if b != null and is_instance_valid(b):
		b.get_parent().queue_free()


func _mouse_ignored(n: Node) -> bool:
	if n is Control and (n as Control).mouse_filter != Control.MOUSE_FILTER_IGNORE:
		return false
	for c in n.get_children():
		if not _mouse_ignored(c):
			return false
	return true


# ---------------------------------------------------------------- the data

func test_validator() -> void:
	var good: Dictionary = Backdrop3D.data().duplicate(true)
	var breaks := {
		"a missing key": func(x): x.erase("scenes"),
		"a pitch out of range": func(x): x["pitch"] = 95.0,
		"a far plane short of the distance": func(x): x["far"] = 10.0,
		"a pixel scale of none": func(x): x["pixel_scale"] = 0,
		"a phone's picture too small": func(x): x["max_size_mobile"] = [8, 8],
		"an unknown shape": func(x): x["kinds"]["oak"]["shape"] = "teapot",
		"too few colours for a shape": func(x): x["kinds"]["oak"]["colors"] = [[0.1, 0.2, 0.3]],
		"a colour out of range": func(x): x["kinds"]["bush"]["colors"][0] = [2.0, 0.0, 0.0],
		"a size upside down": func(x): x["kinds"]["bush"]["size"] = [1.0, 0.5],
		"a biome naming an unknown kind": func(x): x["biomes"]["plains"]["props"].append({"kind": "unicorn", "count": 1}),
		"a count of none": func(x): x["biomes"]["plains"]["props"][0]["count"] = 0,
		"a biome with an unknown ground": func(x): x["biomes"]["plains"]["ground"] = "lava_lamp",
		"a default biome that is not one": func(x): x["default_biome"] = "moon",
		"a kind in no scene": func(x): x["kinds"]["spare"] = {"shape": "rock", "colors": [[0.5, 0.5, 0.5], [0.4, 0.4, 0.4]], "size": [0.5, 0.8]},
		"a town with no slots": func(x): x["scenes"]["town"]["slots"] = [],
		"a town building of an unknown kind": func(x): x["scenes"]["town"]["kinds"].append("spaceport"),
		"a strip that hides nothing": func(x): x["title"]["strip_alpha"] = 0.0,
		"a turn of no time": func(x): x["title"]["turn_seconds"] = 0.0,
		"a window wider than its most": func(x): x["life"]["window_min"] = 900,
		"a dungeon mouth of no width": func(x): x["scenes"]["dungeon"]["mouth"]["width"] = 0.0,
		"a still preset that is not a preset": func(x): x["still_presets"] = ["potato"],
	}
	for what in breaks:
		var dat: Dictionary = good.duplicate(true)
		breaks[what].call(dat)
		Backdrop3D._cache = dat
		ok(not Backdrop3D.validate().is_empty(), "backdrop3d.json: %s is caught" % what)
	Backdrop3D.reset()
	ok(Backdrop3D.validate().is_empty(), "and the data as shipped is sound")


## The layout is a pure function of the place: the same twice, and the town's buildings stand apart on its ground.
func test_layout() -> void:
	for loc in GameData.world["locations"]:
		var place := str(loc["id"])
		var sc := Backdrop3D.scene_of(place)
		ok(Backdrop3D.KINDS.has(str(sc["kind"])), "%s is a town, the wilds or a dungeon (%s)" % [place, sc["kind"]])
		ok((Backdrop3D.setting("biomes") as Dictionary).has(str(sc["biome"])), "%s has a biome with a look (%s)" % [place, sc["biome"]])
		ok(str(Backdrop3D.props(sc)) == str(Backdrop3D.props(sc)), "%s's props are the same every time" % place)
	var town := Backdrop3D.scene_of(Backdrop3D.title_place())
	ok(town["kind"] == "town" and bool(town["home"]), "the title's place is the family's home town")
	var bs := Backdrop3D.buildings(town)
	ok(bs.size() >= 3, "the home town has its buildings (%d)" % bs.size())
	var homes := 0
	for b in bs:
		if str(b["kind"]) == str(Backdrop3D.setting("scenes")["town"]["home_kind"]):
			homes += 1
	ok(homes == 1, "and the family's house among them")


# ---------------------------------------------------------------- when there is none

func test_absent() -> void:
	var d := _house()
	GraphicsSettings.set_world_view("top")
	ok(not Backdrop3D.wanted() and _backdrop("title") == null and _backdrop("life", d) == null, "with the top view no backdrop is made")
	GraphicsSettings.set_world_view("25d")
	GraphicsSettings.set_battery_saver(true)
	ok(not Backdrop3D.wanted() and _backdrop("title") == null, "under the battery saver none either (skip_battery_saver)")
	GraphicsSettings.set_battery_saver(false)
	ok(Backdrop3D.wanted(), "with 2.5D and no battery saver it is wanted")
	var b := _backdrop("title")
	ok(b != null and b.name == "Backdrop3D" and b.get_parent().get_child(0) == b, "it goes behind everything the screen holds")
	ok(_mouse_ignored(b), "and nothing in it takes the mouse")
	_drop(b)
	GraphicsSettings.set_world_view("top")
	await _frames(1)


# ---------------------------------------------------------------- every place, every kind

func test_every_place() -> void:
	GraphicsSettings.set_world_view("25d")
	var d := _house()
	var kinds := {}
	var biomes := {}
	for loc in GameData.world["locations"]:
		var place := str(loc["id"])
		d.world.location = place
		var b := _backdrop("life", d)
		var sc: Dictionary = b.scene
		kinds[sc["kind"]] = true
		if sc["kind"] == "wilds":
			biomes[sc["biome"]] = true
		var dio: Node = b.root3d
		ok(b.builds == 1 and dio.get_node_or_null("Ground") != null and dio.get_node_or_null("Solid") != null, "%s builds its diorama" % place)
		ok(b.heir_sprite != null and b.heir_sprite.texture != null, "%s shows the heir" % place)
		if sc["kind"] == "town":
			var fronts := 0
			for c in dio.get_children():
				if str(c.name).begins_with("Front_"):
					fronts += 1
			ok(fronts >= 3, "%s's buildings have their painted fronts (%d)" % [place, fronts])
		if sc["kind"] == "dungeon":
			ok(dio.get_node_or_null("Glow") != null, "%s's mouth has its braziers' glow" % place)
		ok(b.vp_size.x <= int(Backdrop3D.setting("max_size")[0]) and b.vp_size.y <= int(Backdrop3D.setting("max_size")[1]), "%s's picture is small (%s)" % [place, str(b.vp_size)])
		_drop(b)
	for k in Backdrop3D.KINDS:
		ok(kinds.has(k), "some place is a %s" % k)
	ok(biomes.size() >= 4, "the wilds show several biomes (%s)" % str(biomes.keys()))
	# every biome, even one no place of the shipped world has
	for bio in Backdrop3D.setting("biomes"):
		var sc := {"kind": "wilds", "place": "", "biome": str(bio), "home": false}
		ok(Backdrop3D.props(sc).size() > 0, "the %s biome has props" % bio)
	var t := _backdrop("title")
	ok(t.scene["kind"] == "town" and t.viewport.transparent_bg, "the title's diorama is the home town, over the skin's night sky")
	_drop(t)
	await _frames(2)


func _night(d: GameDynasty) -> void:
	var day_s := float(GameDay.data()["settings"]["day_seconds"])
	var start := float(GameDay.data()["settings"]["start_phase"])
	d.world_seconds = posmod(int((0.0 - start) * day_s), int(day_s))


func test_light() -> void:
	GraphicsSettings.set_world_view("25d")
	var d := _house()
	d.world.location = "whisperwood"
	d.world.weather_id = "clear"
	d.world_seconds = 0.0
	var noon := GameDay.look(d)
	var b := _backdrop("life", d)
	var sky_day: Color = b.env.background_color
	var sun_day: float = b.sun.light_energy
	ok(not b.env.fog_enabled, "no fog in clear weather")
	_drop(b)
	_night(d)
	ok(float(GameDay.look(d)["light"]) < float(noon["light"]), "the clock is at night for the test")
	var n := _backdrop("life", d)
	ok(n.sun.light_energy < sun_day and n.env.background_color.get_luminance() < sky_day.get_luminance(), "the place is darker at night, its sky too")
	var glows := 0
	for c in n.root3d.get_children():
		if str(c.name) == "Glow" and (c as Node3D).visible:
			glows += 1
	_drop(n)
	d.world.location = str(GameData.world["start"])
	var town := _backdrop("life", d)
	var g: Node = town.root3d.get_node_or_null("Glow")
	ok(g != null and (g as Node3D).visible, "a town's windows glow at night")
	_drop(town)
	var foggy := ""
	for w in GameDay.data()["weather_look"]:
		if float(GameDay.weather_look(str(w))["fog"]) > 0.05:
			foggy = str(w)
			break
	if foggy != "":
		d.world.weather_id = foggy
		var f := _backdrop("life", d)
		ok(f.env.fog_enabled and f.env.fog_density > 0.0, "a fog (%s) lays its fog over the place" % foggy)
		_drop(f)
	# the title keeps its own day: dark and light ends of the cycle differ
	var t := _backdrop("title")
	var lo: Dictionary = t._title_look(0.0)
	var hi: Dictionary = t._title_look(float(Backdrop3D.setting("title")["day_seconds"]) * 0.5)
	ok(absf(float(lo["light"]) - float(hi["light"])) > 0.3, "the title's light runs from night to day (%.2f, %.2f)" % [lo["light"], hi["light"]])
	_drop(t)
	await _frames(2)


# ---------------------------------------------------------------- motion

func test_motion() -> void:
	GraphicsSettings.set_world_view("25d")
	UiSettings.set_access("reduced_motion", false)
	var t := _backdrop("title")
	await _frames(2)
	ok(t.animating and t.is_processing(), "with motion the title turns")
	var yaw0: float = t.camera.rotation_degrees.y
	var d0: int = t.draws
	t._process(5.0)
	ok(absf(t.camera.rotation_degrees.y - yaw0) > 0.5 and t.draws > d0, "and after a while it has turned and drawn again")
	ok(t.viewport.render_target_update_mode == SubViewport.UPDATE_ONCE, "it draws only when asked (at the title's fps), not every frame")
	_drop(t)
	UiSettings.set_access("reduced_motion", true)
	var s := _backdrop("title")
	await _frames(2)
	ok(not s.animating and not s.is_processing(), "with reduced motion the title holds still")
	var yaw1: float = s.camera.rotation_degrees.y
	var d1: int = s.draws
	await _frames(3)
	ok(s.camera.rotation_degrees.y == yaw1 and s.draws == d1, "and draws nothing more")
	_drop(s)
	UiSettings.set_access("reduced_motion", false)
	var still_preset := str((Backdrop3D.setting("still_presets") as Array)[0])
	var was := GraphicsSettings.preset()
	GraphicsSettings.set_preset(still_preset)
	ok(Backdrop3D.still(), "the %s preset holds the title still" % still_preset)
	var p := _backdrop("title")
	ok(not p.animating, "and so it does")
	_drop(p)
	GraphicsSettings.set_preset(was)
	var d := _house()
	var l := _backdrop("life", d)
	ok(not l.animating and not l.is_processing(), "the life screen's place never moves")
	var b0: int = l.builds
	l.refresh()
	ok(l.builds == b0, "a refresh with nothing changed builds nothing")
	d.world.location = "hollow_barrow"
	l.refresh()
	ok(l.builds == b0 + 1 and l.scene["kind"] == "dungeon", "a new place builds the diorama again")
	_drop(l)
	await _frames(2)


# ---------------------------------------------------------------- nothing of the house moves

func test_dice() -> void:
	GraphicsSettings.set_world_view("25d")
	var d := _house(31)
	var before := JSON.stringify(d.to_dict())
	var dice := d.rng.state
	for place in ["hearthmere", "whisperwood", "mirefen", "hollow_barrow"]:
		if GameWorld.place(place).is_empty():
			continue
		d.world.location = place
		var b := _backdrop("life", d)
		b.refresh()
		_drop(b)
	d.world.location = str(JSON.parse_string(before)["world"]["location"]) if JSON.parse_string(before).has("world") else d.world.location
	ok(d.rng.state == dice, "the backdrop draws none of the house's dice")
	var after := d.to_dict()
	after["world"]["location"] = JSON.parse_string(before)["world"]["location"]
	ok(JSON.stringify(after) == before, "and changes nothing of the house")
	await _frames(2)


# ---------------------------------------------------------------- the screens

func _app() -> Node:
	if app != null:
		return app
	UiSettings.force_touch = -1
	UiSettings.force_mobile = -1
	app = GameApp.new()
	root.add_child(app)
	await _frames(3)
	app.closed_badly = false
	GameSaves.base = DIR + "slot.json"
	app.use_slot(1)
	return app


func _buttons(n: Node, out: Array) -> Array:
	if n is Button and (n as Button).is_visible_in_tree() and not (n as Button).disabled:
		out.append(n)
	for c in n.get_children():
		_buttons(c, out)
	return out


## Whether the pointer at a button's middle rests on the button (or something of it), so a click reaches it.
func _reaches(b: Button) -> bool:
	var mm := InputEventMouseMotion.new()
	mm.position = root.get_final_transform() * b.get_global_rect().get_center()
	mm.global_position = mm.position
	root.push_input(mm)
	var h: Control = root.gui_get_hovered_control()
	return h != null and (h == b or b.is_ancestor_of(h))


func _click(b: Button) -> void:
	var at := root.get_final_transform() * b.get_global_rect().get_center()
	for pressed in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = pressed
		e.position = at
		e.global_position = at
		root.push_input(e)


func test_screens() -> void:
	GraphicsSettings.set_world_view("25d")
	await _app()
	GameSaves.delete(1)
	app.show_title()
	await _frames(4)
	var t: Control = app.current
	var bd: Control = t.get_node_or_null("Backdrop3D")
	ok(t is TitleScreen and bd != null and t.backdrop == bd, "the title has its backdrop with 2.5D")
	ok(bd.get_index() <= 1, "behind the menu (just over the skin's sky)")
	ok(_mouse_ignored(bd), "and nothing of it takes the mouse")
	var all := _buttons(t, [])
	var missed := []
	for b in all:
		if not _reaches(b):
			missed.append(b.text)
	ok(all.size() >= 5 and missed.is_empty(), "every title button is where the pointer lands (%d, missed %s)" % [all.size(), str(missed)])
	var newb: Button = _find(t, "Main_new")
	ok(newb != null, "the title has its New dynasty button")
	if newb != null:
		_click(newb)
		await _frames(2)
		ok(t.page == "new", "a click on New dynasty over the diorama opens the founding pages")
		var picks := _buttons(t, [])
		var miss2 := []
		for b in picks:
			if not _reaches(b):
				miss2.append(b.text)
		ok(miss2.is_empty(), "every button of the founding page is reachable (%d, missed %s)" % [picks.size(), str(miss2)])
		app.go_back()
		await _frames(2)
	# the subtitle's strip: its text against the worst the diorama could put under it (white) through the strip
	var tl: Dictionary = Backdrop3D.setting("title")
	ok(bd.strips.has(t.sub_label), "the subtitle has a dark strip under it")
	var a := float(tl["strip_alpha"])
	var under: Color = Backdrop3D._rgb(tl["strip_color"]).lerp(Color.WHITE, 1.0 - a)
	var fg: Color = t.sub_label.get_theme_color("font_color")
	var cr: float = UiSkin.contrast(fg, under)
	ok(cr >= 4.5, "the subtitle reads against the strip even over white (contrast %.2f)" % cr)
	# the life screen
	var d := _house(11)
	app.dynasty = d
	app.show_state()
	await _frames(4)
	var l: Control = app.current
	var lb: Control = l.get_node_or_null("Backdrop3D")
	ok(l is LifeScreen and lb != null and l.place_window != null, "the life screen shows the heir's place in a window with 2.5D")
	ok(_mouse_ignored(lb), "nothing of it takes the mouse")
	if lb != null and l.place_window != null:
		ok(lb.frame_rect().size.x > 100 and lb.frame_rect().intersects(l.place_window.get_global_rect().grow(-4)), "the diorama is drawn in the window")
		ok(not lb.frame_rect().intersects(l.journal.get_global_rect().grow(-4)), "and never under the journal's text")
	var lbs := _buttons(l, [])
	var lmiss := []
	for b in lbs:
		if not _reaches(b):
			lmiss.append(b.text)
	ok(lbs.size() >= 5 and lmiss.is_empty(), "every life screen button is where the pointer lands (%d, missed %s)" % [lbs.size(), str(lmiss)])
	var dice := d.rng.state
	var builds: int = lb.builds if lb != null else 0
	l._refresh()
	ok(d.rng.state == dice and (lb == null or lb.builds == builds), "a refresh of the screen draws no die and builds nothing new")
	GraphicsSettings.set_world_view("top")
	app.show_state()
	await _frames(3)
	ok(app.current.get_node_or_null("Backdrop3D") == null and app.current.place_window == null, "with the top view the life screen is as before")
	app.show_title()
	await _frames(3)
	ok(app.current.get_node_or_null("Backdrop3D") == null, "and the title too")


func _find(n: Node, nm: String) -> Node:
	if str(n.name) == nm:
		return n
	for c in n.get_children():
		var f := _find(c, nm)
		if f != null:
			return f
	return null


func test_phone() -> void:
	GraphicsSettings.set_world_view("25d")
	await _app()
	UiSettings.force_mobile = 1
	UiSettings.force_touch = 1
	var b := _backdrop("life", _house(), Vector2(844, 390), Vector2(200, 160))
	var pm: Array = Backdrop3D.setting("max_size_mobile")
	ok(b.vp_size.x <= int(pm[0]) and b.vp_size.y <= int(pm[1]), "a phone's picture is smaller still (%s)" % str(b.vp_size))
	_drop(b)
	var t := _backdrop("title", null, Vector2(844, 390))
	ok(t.vp_size.x <= int(pm[0]) and t.vp_size.y <= int(pm[1]), "the title's too (%s)" % str(t.vp_size))
	_drop(t)
	UiSettings.force_mobile = 0
	UiSettings.force_touch = 0
	await _frames(2)
