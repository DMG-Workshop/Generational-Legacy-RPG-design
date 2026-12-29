## The better map (roadmap item 33): the view's arithmetic (zoom within its limits about a point, a pan that never leaves the map, tiles to pixels
## and back, the nearest marker to a tap), the family's own pins with notes (limits, neighbours, edit, remove, the minimap's pin, a save with
## and without them, bad saved entries dropped), fast travel from the gates (the card, the walk to a gate, stepping through from an arch, every
## refusal said as text) and the panel's gestures (wheel, drag, pinch, tap, the cards and their keys).
## Run: godot --headless --path . -s res://tests/test_game_map_pins.gd
extends SceneTree

const WorldMapPanel := preload("res://ui/play/world_map_panel.gd")
const GraphicsSettings := preload("res://ui/play/graphics_settings.gd")

var fails := 0
var checks := 0
var side := Vector2(600, 600)


func ok(cond: bool, what: String) -> void:
	checks += 1
	if not cond:
		fails += 1
		print("FAIL: ", what)


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	GraphicsSettings.set_world_view("top")   # this suite checks the top-down screen; 2.5D is the default and has its own suites
	GameData.load_all()
	test_data()
	test_view()
	test_pins()
	test_save()
	test_gates()
	await test_panel_gestures()
	await test_panel_cards()
	print("map pins tests: %d checks, %d failures" % [checks, fails])
	quit(1 if fails > 0 else 0)


func _fresh(seed_value: int = 21) -> GameDynasty:
	var d := GameDynasty.new_game(seed_value, "Tess", "warrior", "faetouched", "human")
	d.pending_event = {}
	d.heir.gold = 5000
	return d


func _mend(d: GameDynasty, id: String) -> void:
	var f: Dictionary = d.gates.get("fixed", {})
	for i in GameGates.slot_count(id):
		f["%s:%d" % [id, i]] = 0
	d.gates["fixed"] = f


func _at(d: GameDynasty, id: String) -> GameSandbox:
	var s := GameSandbox.start(d)
	s.creatures.clear()
	s.heir = GameGates.front_of(d, id)
	return s


func test_data() -> void:
	ok(GameMapView.validate().is_empty(), "the view data is sound: %s" % str(GameMapView.validate()))
	ok(GameMapPins.validate().is_empty(), "the pin data is sound: %s" % str(GameMapPins.validate()))
	ok(GameGateTrips.validate().is_empty(), "the gate trip text is sound: %s" % str(GameGateTrips.validate()))
	var v: Dictionary = GameWorldMap.data()["view"]
	var keep: Variant = v["zoom_max"]
	v["zoom_max"] = 1.0
	ok(not GameMapView.validate().is_empty(), "a zoom with no room to grow is caught")
	v["zoom_max"] = keep
	var p: Dictionary = GameWorldMap.data()["pins"]
	var keep_max: Variant = p["max"]
	p["max"] = 0
	ok(not GameMapPins.validate().is_empty(), "a pin limit of 0 is caught")
	p["max"] = keep_max


func test_view() -> void:
	var v := GameMapView.new()
	var zmax := GameMapView.setting("zoom_max")
	ok(v.zoom == 1.0 and v.centre == Vector2(0.5, 0.5), "a new view shows the whole map")
	v.step(-1, side * 0.5, side)
	ok(v.zoom == 1.0, "zoomed out from the whole map it stays the whole map")
	for i in 40:
		v.step(1, side * 0.5, side)
	ok(is_equal_approx(v.zoom, zmax), "zooming in stops at the limit (%f)" % v.zoom)
	v = GameMapView.new()
	var focus := Vector2(450, 150)
	var under := v.to_map(focus, side)
	v.zoom_at(3.0, focus, side)
	ok(v.to_map(focus, side).distance_to(under) < 0.0001, "zooming keeps the point under the pointer where it was")
	ok(v.zoom == 3.0, "to the zoom asked")
	v.pan_px(Vector2(100000, 100000), side)
	var half := 0.5 / v.zoom
	ok(is_equal_approx(v.centre.x, half) and is_equal_approx(v.centre.y, half), "a drag past the corner stops at the map's edge")
	v.pan_px(Vector2(-100000, -100000), side)
	ok(is_equal_approx(v.centre.x, 1.0 - half) and is_equal_approx(v.centre.y, 1.0 - half), "and the other corner")
	v.zoom = 1.0
	v.fit()
	ok(v.centre == Vector2(0.5, 0.5), "zoomed all the way out the picture is centred whatever the pan")
	# the map follows the finger
	v.zoom_at(4.0, side * 0.5, side)
	var before := v.to_map(Vector2(300, 300), side)
	v.pan_px(Vector2(60, 0), side)
	ok(v.to_map(Vector2(360, 300), side).distance_to(before) < 0.0001, "a drag of 60 pixels carries the map under the finger 60 pixels")
	# tiles and pixels agree
	var t := Vector2i(200, 310)
	v.centre_on_tile(t)
	ok(v.tile_px(t, side).distance_to(side * 0.5) < 0.5 and v.tile_at(side * 0.5, side) == t, "centring on a tile puts it in the middle and a tap in the middle finds it again")
	var w := GameMapView.new()
	ok(w.tile_at(Vector2(0, 0), side) == Vector2i(0, 0) and w.tile_at(side - Vector2(0.1, 0.1), side) == Vector2i(GameWorldGen.home_size() - 1, GameWorldGen.home_size() - 1), "the corners of the whole map are the corner tiles")
	ok(w.tile_at(Vector2(-50, 9999), side).x == 0, "a point off the picture is clamped to the map")
	# the nearest marker
	var list := [{"id": "a", "x": 100, "z": 100}, {"id": "b", "x": 400, "z": 400}]
	var pa := w.tile_px(Vector2i(100, 100), side)
	ok(str(w.nearest(list, pa + Vector2(5, 5), side, 20.0).get("id", "")) == "a", "a tap near a marker picks it")
	ok(w.nearest(list, pa + Vector2(80, 0), side, 20.0).is_empty(), "a tap far from every marker picks none")
	w.zoom_at(8.0, pa, side)
	ok(w.nearest(list, w.tile_px(Vector2i(100, 100), side) + Vector2(5, 5), side, 20.0).has("id"), "zoomed in, the pick still finds it")
	# a pinch scales the zoom by the fingers' spread
	var z0 := w.zoom
	w.zoom_at(w.zoom * 100.0 / 50.0, side * 0.5, side)
	ok(w.zoom == minf(GameMapView.setting("zoom_max"), z0 * 2.0), "fingers twice as far apart double the zoom, within its limit")


func test_pins() -> void:
	var d := _fresh()
	ok(d.map_pins.is_empty(), "a new dynasty has no pins")
	var r := GameMapPins.add(d, 300, 300, "Camp", "Good water, no wolves.")
	ok(bool(r["ok"]) and d.map_pins.size() == 1 and GameMapPins.find(d, int(r["id"]))["note"] == "Good water, no wolves.", "a pin goes down with its name and note")
	var near := GameMapPins.add(d, 301, 300, "Too close")
	ok(not bool(near["ok"]) and str(near["why"]).contains("Camp") and d.map_pins.size() == 1, "a pin next to another is refused, naming it: %s" % str(near["why"]))
	var anon := GameMapPins.add(d, 100, 100)
	ok(bool(anon["ok"]) and str(GameMapPins.find(d, int(anon["id"]))["name"]).begins_with("Pin"), "a pin with no name is given one")
	ok(not bool(GameMapPins.add(d, -90000, 10, "Off")["ok"]) and not bool(GameMapPins.add(d, 100000, 10, "Off")["ok"]), "a spot off the map is refused")
	var long_name := "N".repeat(200)
	var long_note := "x".repeat(900)
	var big := GameMapPins.add(d, 500, 500, long_name, long_note)
	var bp := GameMapPins.find(d, int(big["id"]))
	ok(str(bp["name"]).length() == int(GameMapPins.setting("name_max")) and str(bp["note"]).length() == int(GameMapPins.setting("note_max")), "a long name and note are cut to their limits")
	var multi := GameMapPins.add(d, 520, 540, "Two\nlines", "a\nb")
	ok(not str(GameMapPins.find(d, int(multi["id"]))["name"]).contains("\n") and not str(GameMapPins.find(d, int(multi["id"]))["note"]).contains("\n"), "line breaks are taken out")
	# edit
	ok(GameMapPins.update(d, int(r["id"]), "Base camp", "Water and shade."), "a pin's name and note can be changed")
	ok(GameMapPins.find(d, int(r["id"]))["name"] == "Base camp" and GameMapPins.find(d, int(r["id"]))["note"] == "Water and shade.", "and they are what was typed")
	GameMapPins.update(d, int(r["id"]), "", "")
	ok(GameMapPins.find(d, int(r["id"]))["name"] == "Base camp" and GameMapPins.find(d, int(r["id"]))["note"] == "", "an empty name keeps the old one; an empty note clears it")
	ok(not GameMapPins.update(d, 9999, "x", "y"), "a pin that is not there cannot be changed")
	# the minimap's pin
	var id := int(r["id"])
	ok(not GameMapPins.tracking(d, id) and GameMapPins.track(d, id) and GameMapPins.tracking(d, id), "a pin can be the one the minimap points at")
	ok(GameTravel.has_pin(d) and GameTravel.pin_tile(d) == Vector2i(300, 300) and GameTravel.pin_name(d) == "Base camp", "that is the dynasty's one pin, at its tile with its name")
	GameMapPins.update(d, id, "Home camp", "")
	ok(GameMapPins.tracking(d, id) and GameTravel.pin_name(d) == "Home camp", "renaming the pin the minimap follows keeps it followed")
	ok(GameMapPins.track(d, id) and not GameTravel.has_pin(d), "tracking it again stops pointing")
	GameMapPins.track(d, id)
	ok(GameMapPins.remove(d, id) and GameMapPins.find(d, id).is_empty() and not GameTravel.has_pin(d), "taking a tracked pin down takes the minimap's pin with it")
	ok(not GameMapPins.remove(d, id), "and it cannot be taken down twice")
	# ids stay unique after a removal
	var again := GameMapPins.add(d, 300, 300, "Again")
	var ids := {}
	for p in d.map_pins:
		ids[int(p["id"])] = true
	ok(ids.size() == d.map_pins.size() and bool(again["ok"]), "ids stay distinct")
	# the limit
	var e := _fresh(5)
	var made := 0
	for i in int(GameMapPins.setting("max")) + 5:
		if bool(GameMapPins.add(e, 10 + (i % 20) * 30, 10 + (i / 20) * 40, "p%d" % i)["ok"]):
			made += 1
	ok(made == int(GameMapPins.setting("max")) and e.map_pins.size() == made, "no more pins than the limit (%d)" % made)
	var full := GameMapPins.add(e, 630, 630, "one more")
	ok(not bool(full["ok"]) and str(full["why"]).contains(str(GameMapPins.setting("max"))), "the refusal says the limit: %s" % str(full["why"]))
	ok(GameMapPins.markers(e).size() == made and GameMapPins.line(e.map_pins[0], Vector2i(0, 0)).contains("tiles"), "markers and lines for every pin")
	# an unrelated death or birth does not matter: pins are the family's, and stay across a life
	var life := GameDynasty.new_game(3, "Ann", "warrior", "faetouched", "human")
	GameMapPins.add(life, 50, 50, "Home")
	var rng_before := life.rng.state
	GameMapPins.add(life, 200, 200, "Hill")
	ok(life.rng.state == rng_before, "dropping a pin draws no die")


func test_save() -> void:
	var d := _fresh(9)
	ok(not d.to_dict().has("map_pins"), "a dynasty with no pins saves no key (older saves and fresh ones stay alike)")
	GameMapPins.add(d, 120, 130, "Mine", "Iron under the ridge.")
	GameMapPins.add(d, 400, 410, "Ford")
	var back := GameDynasty.from_dict(d.to_dict())
	ok(back.map_pins.size() == 2 and back.map_pins[0]["name"] == "Mine" and back.map_pins[0]["note"] == "Iron under the ridge." and back.map_pins[1]["x"] == 400, "the pins come back from a save, notes and all")
	var through: Variant = JSON.parse_string(JSON.stringify(d.to_dict()))
	var back2 := GameDynasty.from_dict(through)
	ok(back2.map_pins.size() == 2 and int(back2.map_pins[1]["z"]) == 410, "and through JSON, which turns every number to a float")
	var old := d.to_dict()
	old.erase("map_pins")
	ok(GameDynasty.from_dict(old).map_pins.is_empty(), "a save from before the pins loads with none")
	var junk: Array = [5, "x", null, {"x": "a", "z": 1, "id": 1}, {"x": 1, "z": 1}, {"x": 99999, "z": 1, "id": 2}, {"x": 10, "z": 10, "id": 3, "name": 77, "note": [1]},
		{"x": 10, "z": 20, "id": 3, "name": "dup"}, {"x": NAN, "z": 1, "id": 4}, {"x": 30, "z": 30, "id": 0, "name": "zero"}, {"x": 40, "z": 40, "id": 5, "name": "Fine", "note": "ok"}]
	var cleaned := GameMapPins.clean(junk)
	ok(cleaned.size() == 2 and cleaned[0]["id"] == 3 and cleaned[0]["name"] == str(GameMapPins.setting("default_name")) and cleaned[0]["note"] == "" and cleaned[1]["name"] == "Fine", "bad saved entries are dropped and bad text is made safe: %s" % str(cleaned))
	ok(GameMapPins.clean("nope").is_empty() and GameMapPins.clean({}).is_empty() and GameMapPins.clean(null).is_empty(), "a saved value that is not a list is no pins")
	var many: Array = []
	for i in 200:
		many.append({"x": i, "z": i, "id": i + 1, "name": "n", "note": ""})
	ok(GameMapPins.clean(many).size() == int(GameMapPins.setting("max")), "a saved list longer than the limit is cut to it")
	var broken := d.to_dict()
	broken["map_pins"] = "garbage"
	ok(GameDynasty.from_dict(broken).map_pins.is_empty(), "a save with a corrupt pin list still loads")


func test_gates() -> void:
	var d := _fresh(21)
	_mend(d, "hearthmere_arch")
	_mend(d, "ironford_arch")
	var c := GameGateTrips.card(d, Vector2i(10, 10), "ironford_arch")
	ok(c["name"] == "Ironford Arch" and int(c["tiles"]) > 0 and str(c["dir"]) != "" and str(c["mode_name"]) != "", "a gate's card names it, says how far and which way and its state: %s" % str(c))
	ok(GameGateTrips.card(d, Vector2i.ZERO, "no_such_gate").is_empty(), "an unknown gate has no card")
	# away from every arch
	var s := GameSandbox.start(d)
	s.creatures.clear()
	s.heir = Vector2i(5, 5)
	ok(GameGateTrips.here(s) == "", "the heir far from any arch is at none")
	var why := GameGateTrips.refusal(s, "ironford_arch")
	ok(why.contains("Stand at a gate"), "away from an arch the step is refused, in words: %s" % why)
	ok(not bool(GameGateTrips.go(s, "ironford_arch")["ok"]) and s.heir == Vector2i(5, 5), "and nothing moves")
	# at the arch
	var a := _at(d, "hearthmere_arch")
	ok(GameGateTrips.here(a) == "hearthmere_arch", "the heir in front of an arch is at it")
	ok(GameGateTrips.refusal(a, "hearthmere_arch").contains("already"), "an arch is not stepped through to itself")
	ok(GameGateTrips.refusal(a, "ironford_arch") == "", "to a working arch of the same road there is no refusal")
	ok(GameGateTrips.refusal(a, "highcrag_arch") != "", "a dark far arch is refused: %s" % GameGateTrips.refusal(a, "highcrag_arch"))
	ok(GameGateTrips.refusal(a, "whisperwood_arch") != "", "an arch of another road is refused: %s" % GameGateTrips.refusal(a, "whisperwood_arch"))
	var rng := d.rng.state
	var r := GameGateTrips.go(a, "ironford_arch")
	ok(bool(r["ok"]) and a.heir == GameGates.front_of(d, "ironford_arch") and d.rng.state == rng, "stepping through lands the heir in front of the far arch and draws no die")
	ok(GameGateTrips.here(a) == "ironford_arch", "and they are now at that arch")
	# the fight blocks it
	var f := _fresh(21)
	_mend(f, "hearthmere_arch")
	_mend(f, "ironford_arch")
	var fs := _at(f, "hearthmere_arch")
	f.start_encounter(["wolf"])
	ok(GameGateTrips.refusal(fs, "ironford_arch").contains("fight"), "not in a fight: %s" % GameGateTrips.refusal(fs, "ironford_arch"))
	f.battle = null
	# walking to a gate
	var w := _fresh(21)
	_mend(w, "hearthmere_arch")
	var ws := GameSandbox.start(w)
	ws.creatures.clear()
	var front := GameGates.front_of(w, "hearthmere_arch")
	ws.heir = front + Vector2i(14, 0)
	var walked := GameGateTrips.walk(ws, "hearthmere_arch")
	ok(bool(walked["ok"]) and ws.walk_goal == front and not ws.route.is_empty(), "walking to a gate sets a goal at the tile in front of it and a route: %s" % str(walked["text"]))
	ok(ws.walk_place == "gate:hearthmere_arch" and GameTravel.name_of(ws.walk_place) == "Hearthmere Arch", "the walk is for the gate, and says its name")
	var guard := 0
	while ws.walk_one() and guard < 400:
		guard += 1
	ok(ws.heir.distance_to(Vector2(front)) <= 1.5 or Vector2(ws.heir - front).length() <= 1.5, "the heir arrives at the arch (stopped %d steps from %s at %s)" % [guard, str(front), str(ws.heir)])
	ok(ws.walk_goal == GameTravel.NONE, "and the walk is over")
	ok(str(ws.log[ws.log.size() - 1]["text"]).contains("Hearthmere Arch"), "with the arrival told by the gate's name: %s" % str(ws.log[ws.log.size() - 1]["text"]))
	var near := GameGateTrips.walk(ws, "hearthmere_arch")
	ok(bool(near["ok"]) and ws.walk_goal == GameTravel.NONE, "already there: no walk is begun")
	ws.space = "world/hearthmere/forge"
	ok(not bool(GameGateTrips.walk(ws, "hearthmere_arch")["ok"]), "indoors there is no walking to a gate")
	ok(not bool(GameGateTrips.walk(ws, "nope")["ok"]), "nor to a gate that does not exist")
	# the map's markers: a found gate has one and the hit test finds it
	var m := GameGates.markers(w)
	ok(not m.is_empty(), "a mended gate is a marker on the map")
	var view := GameMapView.new()
	var pick := view.nearest(m, view.tile_px(Vector2i(int(m[0]["x"]), int(m[0]["z"])), side) + Vector2(4, 3), side, 22.0)
	ok(pick.get("id", "") == m[0]["id"], "a tap by a gate's marker picks the gate")


func _panel(d: GameDynasty, sb: GameSandbox) -> Control:
	var p: Control = WorldMapPanel.new()
	p.dynasty = d
	p.sb = sb
	if sb != null:
		p.heir_tile = sb.heir
	root.add_child(p)
	return p


func _click(canvas: Control, at: Vector2) -> void:
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.position = at
	ev.pressed = true
	canvas._gui_input(ev)
	ev.pressed = false
	canvas._gui_input(ev)


func test_panel_gestures() -> void:
	var d := _fresh(7)
	var sb := GameSandbox.start(d)
	sb.creatures.clear()
	var p := _panel(d, sb)
	await process_frame
	await process_frame
	var canvas: Control = p.canvas
	canvas.size = Vector2(600, 600)
	ok(p.view.zoom == 1.0 and p.find_child("ZoomIn", true, false) != null and p.find_child("ZoomOut", true, false) != null and p.find_child("FindHeir", true, false) != null, "the map opens whole, with keys to zoom and to find the heir")
	(p.find_child("ZoomIn", true, false) as Button).pressed.emit()
	ok(p.view.zoom > 1.0 and (p.find_child("ZoomLine", true, false) as Label).text.contains("1.5"), "the + key zooms in and the line says how far: %s" % (p.find_child("ZoomLine", true, false) as Label).text)
	(p.find_child("ZoomOut", true, false) as Button).pressed.emit()
	ok(p.view.zoom == 1.0, "and - zooms out again")
	# the wheel zooms about the pointer
	var wheel := InputEventMouseButton.new()
	wheel.button_index = MOUSE_BUTTON_WHEEL_UP
	wheel.pressed = true
	wheel.position = Vector2(450, 150)
	var under: Vector2 = p.view.to_map(wheel.position, canvas.size)
	canvas._gui_input(wheel)
	ok(p.view.zoom > 1.0 and (p.view.to_map(wheel.position, canvas.size) as Vector2).distance_to(under) < 0.0001, "the wheel zooms in about the pointer")
	# a drag pans, and is not a tap
	var c0: Vector2 = p.view.centre
	var down := InputEventMouseButton.new()
	down.button_index = MOUSE_BUTTON_LEFT
	down.pressed = true
	down.position = Vector2(300, 300)
	canvas._gui_input(down)
	var mv := InputEventMouseMotion.new()
	mv.position = Vector2(340, 300)
	mv.relative = Vector2(40, 0)
	canvas._gui_input(mv)
	down.pressed = false
	down.position = Vector2(340, 300)
	canvas._gui_input(down)
	ok(p.view.centre.x < c0.x, "dragging right moves the picture right (the view looks left)")
	ok(p.selected == "" and p.selected_spot == GameTravel.NONE and p.selected_pin == 0, "a drag selects nothing")
	# a pinch zooms
	p.view = GameMapView.new()
	var t0 := InputEventScreenTouch.new()
	t0.index = 0
	t0.pressed = true
	t0.position = Vector2(250, 300)
	canvas._gui_input(t0)
	var t1 := InputEventScreenTouch.new()
	t1.index = 1
	t1.pressed = true
	t1.position = Vector2(350, 300)
	canvas._gui_input(t1)
	var d1 := InputEventScreenDrag.new()
	d1.index = 1
	d1.position = Vector2(450, 300)
	canvas._gui_input(d1)
	ok(p.view.zoom > 1.5, "two fingers moving apart zoom in (%f)" % p.view.zoom)
	var z := float(p.view.zoom)
	var d2 := InputEventScreenDrag.new()
	d2.index = 1
	d2.position = Vector2(300, 300)
	canvas._gui_input(d2)
	ok(p.view.zoom < z, "and moving together zoom out")
	t0.pressed = false
	canvas._gui_input(t0)
	t1.pressed = false
	canvas._gui_input(t1)
	# magnify gesture (a trackpad)
	var z2 := float(p.view.zoom)
	var mg := InputEventMagnifyGesture.new()
	mg.factor = 1.5
	mg.position = Vector2(300, 300)
	canvas._gui_input(mg)
	ok(p.view.zoom > z2 or is_equal_approx(p.view.zoom, GameMapView.setting("zoom_max")), "a trackpad pinch zooms")
	# find the heir
	(p.find_child("FindHeir", true, false) as Button).pressed.emit()
	ok(Rect2(Vector2.ZERO, canvas.size).has_point(p.view.tile_px(sb.heir, canvas.size)), "Find brings the heir into the picture")
	# keys
	var key := InputEventKey.new()
	key.keycode = KEY_EQUAL
	key.pressed = true
	var zk := float(p.view.zoom)
	canvas._gui_input(key)
	ok(p.view.zoom >= zk, "the + key zooms")
	p.queue_free()
	await process_frame


func test_panel_cards() -> void:
	var d := _fresh(21)
	_mend(d, "hearthmere_arch")
	_mend(d, "ironford_arch")
	var sb := _at(d, "hearthmere_arch")
	var p := _panel(d, sb)
	await process_frame
	await process_frame
	var canvas: Control = p.canvas
	canvas.size = Vector2(600, 600)
	# a bare spot, a pin, a note
	var spot := Vector2i(320, 320)
	for cand in [Vector2i(320, 320), Vector2i(30, 600), Vector2i(600, 30), Vector2i(600, 600), Vector2i(30, 30), Vector2i(320, 30)]:   # bare ground: no gate, town or pin within a fingertip
		var px: Vector2 = p.view.tile_px(cand, canvas.size)
		if canvas.gate_at(px).is_empty() and canvas.town_at(px).is_empty() and canvas.pin_at(px).is_empty():
			spot = cand
			break
	_click(canvas, p.view.tile_px(spot, canvas.size) + Vector2(0, 0))
	ok(p.selected_spot != GameTravel.NONE and p.find_child("DropButton", true, false) != null and p.find_child("PinName", true, false) != null and p.find_child("PinNote", true, false) != null, "a tap on bare ground offers a pin with a name and a note")
	var tapped: Vector2i = p.selected_spot
	(p.find_child("PinName", true, false) as LineEdit).text = "Old well"
	(p.find_child("PinNote", true, false) as LineEdit).text = "Sweet water, a day from Ironford."
	(p.find_child("DropButton", true, false) as Button).pressed.emit()
	await process_frame
	ok(d.map_pins.size() == 1 and d.map_pins[0]["name"] == "Old well" and d.map_pins[0]["note"] == "Sweet water, a day from Ironford." and Vector2i(int(d.map_pins[0]["x"]), int(d.map_pins[0]["z"])) == tapped, "the pin is dropped where the tap was, with what was typed")
	ok(p.selected_pin == int(d.map_pins[0]["id"]) and p.find_child("SaveButton", true, false) != null and p.find_child("RemoveButton", true, false) != null and p.find_child("TrackButton", true, false) != null, "its own card comes up with Save, Track and Take down")
	ok((p.find_child("PinNoteText", true, false) as Label).text.contains("Sweet water"), "the card shows the note")
	ok(p.find_child("PinKey_%d" % int(d.map_pins[0]["id"]), true, false) != null, "the pin has a key in the row (for a gamepad)")
	# a tap on the pin picks the pin, not the spot under it
	p.selected_pin = 0
	p.selected_spot = GameTravel.NONE
	_click(canvas, p.view.tile_px(tapped, canvas.size) + Vector2(4, -3))
	ok(p.selected_pin == int(d.map_pins[0]["id"]), "a tap by the pin picks the pin")
	# edit it
	(p.find_child("PinNote", true, false) as LineEdit).text = "Dry in August."
	(p.find_child("SaveButton", true, false) as Button).pressed.emit()
	await process_frame
	ok(d.map_pins[0]["note"] == "Dry in August.", "a changed note is saved")
	(p.find_child("TrackButton", true, false) as Button).pressed.emit()
	await process_frame
	ok(GameMapPins.tracking(d, int(d.map_pins[0]["id"])) and (p.find_child("TrackButton", true, false) as Button).text.contains("Stop"), "Track points the minimap at it and the key turns to Stop")
	# a second pin next to it is refused with the reason as text
	p.select_spot(tapped + Vector2i(1, 1))
	await process_frame
	ok((p.find_child("DropButton", true, false) as Button).disabled and p.find_child("Reason", true, false) != null and (p.find_child("Reason", true, false) as Label).text.contains("Old well"), "a pin on top of another is shut, with its reason as text")
	# remove
	p.select_pin(int(d.map_pins[0]["id"]))
	await process_frame
	(p.find_child("RemoveButton", true, false) as Button).pressed.emit()
	await process_frame
	ok(d.map_pins.is_empty() and not GameTravel.has_pin(d) and p.selected_pin == 0, "Take pin down removes it, and the minimap's pin with it")
	ok(p.find_child("PinsNone", true, false) != null, "the row of pins says there are none")
	# a gate: its marker and its card
	var gm: Dictionary = GameGates.markers(d).filter(func(m): return m["id"] == "ironford_arch")[0]
	_click(canvas, p.view.tile_px(Vector2i(int(gm["x"]), int(gm["z"])), canvas.size))
	ok(p.selected_gate == "ironford_arch", "a tap on a gate's marker selects it")
	ok(p.find_child("GateWalkButton", true, false) != null and p.find_child("GateGoButton", true, false) != null, "its card has Walk to the gate and Step through")
	ok(not (p.find_child("GateGoButton", true, false) as Button).disabled, "from an arch of the same road, stepping through is open")
	(p.find_child("GateGoButton", true, false) as Button).pressed.emit()
	await process_frame
	ok(sb.heir == GameGates.front_of(d, "ironford_arch"), "Step through takes the heir to that gate")
	# away from any arch the step is shut and says why
	var far := _panel(d, sb)
	await process_frame
	sb.heir = Vector2i(5, 5)
	far.select_gate("hearthmere_arch")
	await process_frame
	ok((far.find_child("GateGoButton", true, false) as Button).disabled and (far.find_child("Reason", true, false) as Label).text.contains("Stand at a gate"), "away from an arch Step through is shut, with the reason as text")
	ok(not (far.find_child("GateWalkButton", true, false) as Button).disabled, "but the walk to the gate is open")
	ok(far.find_child("GateKey_hearthmere_arch", true, false) != null, "and a gate has a key in its row")
	far.queue_free()
	if is_instance_valid(p):
		p.queue_free()
	await process_frame
	# a panel with no sandbox (indoors) can pin but not walk or step
	var q := _panel(d, null)
	await process_frame
	q.select_gate("ironford_arch")
	await process_frame
	ok((q.find_child("GateGoButton", true, false) as Button).disabled and (q.find_child("GateWalkButton", true, false) as Button).disabled, "with no open world under it, both gate keys are shut")
	q.select_spot(Vector2i(200, 200))
	await process_frame
	ok(not (q.find_child("DropButton", true, false) as Button).disabled, "but a pin can still be dropped")
	q.queue_free()
	await process_frame
