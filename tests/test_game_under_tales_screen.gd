## The second hold of the underworld and the errands of several steps on the screen, in 2.5D and from above, and at a phone's size with touch: the
## hall is drawn as its own land with its own houses; the signs over people's heads follow the errands; an errand is taken, talked through and ended
## from the people's panel with its choice; the panel, the journal, the map and the small map show the step it is at; the haul road moves the heir;
## and looking changes nothing.
## Run: godot --headless --path . -s res://tests/test_game_under_tales_screen.gd
extends SceneTree

const SandboxScreen := preload("res://ui/play/sandbox_screen.gd")
const GraphicsSettings := preload("res://ui/play/graphics_settings.gd")
const UiSettings := preload("res://ui/play/ui_settings.gd")
const L := preload("res://core/game/game_under_land.gd")
const U := preload("res://core/game/game_underworld.gd")
const T := preload("res://core/game/game_under_tales.gd")

var fails := 0
var checks := 0
var app: Node
var screen: Control
var d: GameDynasty


class FakeApp extends Node:
	var dynasty: GameDynasty

	func show_state() -> void:
		pass


func ok(cond: bool, what: String) -> void:
	checks += 1
	if not cond:
		fails += 1
		print("FAIL: ", what)


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	GameData.load_all()
	test_pictures()
	test_map_of_another_save()
	for phone in [false, true]:
		root.size = Vector2i(844, 390) if phone else Vector2i(1280, 720)
		UiSettings.set_touch_layout("on" if phone else "auto")
		for view in ["25d", "top"]:
			await test_tale(view, phone)
	UiSettings.set_touch_layout("auto")
	GraphicsSettings.set_world_view("25d")
	print("under tales screen tests: %d checks, %d failures" % [checks, fails])
	quit(1 if fails > 0 else 0)


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _open(view: String) -> void:
	GraphicsSettings.set_world_view(view)
	d = GameDynasty.new_game(21, "Tess", "warrior", "faetouched", "human")
	d.pending_event = {}
	d.heir.gold = 5000
	app = FakeApp.new()
	app.dynasty = d
	root.add_child(app)
	screen = SandboxScreen.new()
	screen.app = app
	app.add_child(screen)
	screen.size = Vector2(root.size)
	await _frames(2)
	screen.sb.creatures.clear()


func _put(band: String, id: String) -> void:
	var at: Vector2i = L.spot(d.seed_value, band, "folk", id)["at"]
	for a in L.SIDES:
		if L.walkable(str(L.block_cells(d.seed_value, band, L.block_at(at.x + a.x, at.y + a.y)).get(GameInterior.key(at.x + a.x, at.y + a.y), ""))):
			U.set_down(screen.sb, band, at + a)
			break
	screen.sb.denizens = []
	d.pending_event = {}
	await _frames(3)
	screen.queue_redraw()
	screen.overlay.queue_redraw()
	await _frames(3)


func _panel(file: String) -> Control:
	for c in screen.get_children():
		if c.get_script() != null and str(c.get_script().resource_path).ends_with(file) and not c.is_queued_for_deletion():
			return c
	return null


## Goes to somebody, opens their panel with Use and presses one of its buttons. Leaves the panel open unless it closed itself.
func _say(band: String, who: String, button: String, tag: String) -> void:
	var p := _panel("under_panel.gd")
	if p != null:
		p.queue_free()
		await _frames(2)
	await _put(band, who)
	screen._use()
	await _frames(4)
	p = _panel("under_panel.gd")
	ok(p != null, "%s: %s opens their panel" % [tag, who])
	if p == null:
		return
	for b in p.find_children("*", "Button", true, false):
		var r: Rect2 = (b as Button).get_global_rect()
		ok(r.position.x >= -0.5 and r.end.x <= p.get_global_rect().end.x + 0.5 and ((b as Button).focus_mode == Control.FOCUS_ALL or not str(b.name).begins_with("Do_")), "%s: \"%s\" is on the screen and takes a controller's focus" % [tag, b.text])
	var key: Button = p.find_child("Do_" + button, true, false)
	ok(key != null and not key.disabled, "%s: %s has %s" % [tag, who, button])
	if key != null:
		key.pressed.emit()
	await _frames(4)


func _journal() -> String:
	var pane: Control = null
	for c in screen.find_children("*", "Control", true, false):
		if c.get_script() != null and str(c.get_script().resource_path).ends_with("journal_pane.gd"):
			pane = c
	var own := pane == null
	if own:
		pane = load("res://ui/play/journal_pane.gd").new()
		pane.sb = screen.sb
		screen.add_child(pane)
	pane.refresh()
	var words: String = pane.text()
	if own:
		pane.queue_free()
	return words


func test_pictures() -> void:
	for part in ["wall", "door", "window", "roof"]:
		ok(UnderArt.house_pic("ub_house:still", part) == "glass_" + part and UnderArt.rect("glass_" + part).size == Vector2(16, 16), "Stillglass has its own %s" % part)
		ok(UnderArt.house_pic("ub_house:hold", part) == "house_" + part, "and Karak Ostrum keeps its")


## The kept picture of the map belongs to one house's walk: another save of the same family, with other blocks seen, more, fewer or as many, gets its
## own, whichever is looked at first; and a walk that goes on is drawn as if from the start.
func test_map_of_another_save() -> void:
	var a := GameDynasty.new_game(21, "Tess", "warrior", "faetouched", "human")
	var b := GameDynasty.new_game(21, "Tess", "warrior", "faetouched", "human")
	for band in L.bands():
		var full: Array = []   # blocks with ground in them
		for n in ceili(L.size(band).x / 16.0) * ceili(L.size(band).y / 16.0):
			if not L.block_cells(21, band, Vector2i(n % ceili(L.size(band).x / 16.0), n / ceili(L.size(band).x / 16.0))).is_empty():
				full.append(n)
		for pair in [[full.slice(0, 4), full.slice(4, 8)], [full.slice(0, 4), full.slice(2, 8)], [full.slice(0, 6), full.slice(5, 8)]]:
			for order in [[0, 1], [1, 0]]:
				var alone: Array = []
				for i in 2:
					UnderArt.reset()
					a.under = {"seen": {band: (pair[order[i]] as Array).duplicate()}}
					alone.append(UnderArt.map_image(a, band).get_data())
				UnderArt.reset()
				a.under = {"seen": {band: (pair[order[0]] as Array).duplicate()}}
				b.under = {"seen": {band: (pair[order[1]] as Array).duplicate()}}
				ok(UnderArt.map_image(a, band).get_data() == alone[0] and UnderArt.map_image(b, band).get_data() == alone[1] and UnderArt.map_image(a, band).get_data() == alone[0],
					"%s: two saves of one family, %d and %d blocks seen, each have their own map" % [band, pair[order[0]].size(), pair[order[1]].size()])
		a.under = {"seen": {band: full.slice(0, 3)}}
		var kept := UnderArt.map_image(a, band)
		a.under["seen"][band].append_array(full.slice(3, 6))
		ok(UnderArt.map_image(a, band) == kept, "%s: a walk that goes on keeps its picture" % band)
		var grown := kept.get_data()
		UnderArt.reset()
		ok(UnderArt.map_image(a, band).get_data() == grown, "and it is the one made from the start")


func test_tale(view: String, phone: bool) -> void:
	var tag := "%s%s" % [view, " on a phone" if phone else ""]
	await _open(view)
	await _put("deep", "still_smith")
	ok(str(screen.under_signs.get("still_smith", "")) == GameNpcQuests.OFFER, "%s: a sign over who has something to ask: %s" % [tag, str(screen.under_signs)])
	ok(not screen.under_signs.has("still_blower"), "%s: and none over who has not" % tag)
	screen.set_process(false)   # (the day does not go on meanwhile)
	var kept := JSON.stringify(d.to_save())
	screen.queue_redraw()
	screen.overlay.queue_redraw()
	screen._refresh_status()
	screen._refresh_panes()
	await _frames(3)
	ok(JSON.stringify(d.to_save()) == kept, "%s: looking changes nothing" % tag)
	screen.set_process(true)
	await _say("deep", "still_smith", "take_letter_home", tag)
	var p := _panel("under_panel.gd")
	ok(p.find_child("Errand_letter_home", true, false) != null, "%s: the panel shows the step" % tag)
	ok(_journal().contains(T.line(d, "letter_home")), "%s: and so does the journal: %s" % [tag, T.line(d, "letter_home")])
	p.queue_free()
	await _frames(2)
	screen._open_world_map()
	await _frames(6)
	var m := _panel("under_map_panel.gd")
	ok(m != null and m.find_children("*", "Label", true, false).any(func(l): return str(l.text).contains(T.line(d, "letter_home"))), "%s: the map says it" % tag)
	if m != null:
		var scroll: Control = m.find_child("Picture", true, false).get_parent()
		ok(scroll.size.y >= 100.0 and m.get_global_rect().end.x <= screen.get_global_rect().end.x + 0.5, "%s: and has room for its picture (%s)" % [tag, str(scroll.size)])
		m.queue_free()
	await _frames(2)
	await _put("underground", "hold_smith")
	ok(str(screen.under_signs.get("hold_smith", "")) == GameNpcQuests.DONE, "%s: the sign is now over Svala" % tag)
	await _say("underground", "hold_smith", "step_letter_home_home", tag)
	ok(T.pick(d, "letter_home") == "home" and _panel("under_panel.gd").find_child("Told", true, false) != null, "%s: a choice is made, and answered" % tag)
	GameCraft.add_material(d, "iron_ore", 4)
	await _say("underground", "hold_smith", "step_letter_home", tag)
	await _say("deep", "still_smith", "step_letter_home", tag)
	ok(GameUnderFolk.state(d, "letter_home") == "done" and not _journal().contains(U.text("journal")), "%s: done, and gone from the journal" % tag)
	d.under["errands"]["long_quarrel"] = {"state": "done", "progress": 1, "pick": "peace"}
	await _say("deep", "still_speaker", "ride_haul", tag)
	ok(U.band(screen.sb) == "underground" and str(U.cavern(screen.sb)["name"]) == "Karak Ostrum" and _panel("under_panel.gd") == null, "%s: the haul road brings the heir to Karak Ostrum" % tag)
	screen.queue_redraw()
	await _frames(4)
	app.queue_free()
	await _frames(2)
