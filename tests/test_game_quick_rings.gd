## The action ring of the open world (ui/play/quick_rings.gd, ui/play/choice_ring.gd, data/ui/radial.json `rings`, GameSlots), driven by real
## input events: a pad's left trigger, stick, d-pad and buttons, a finger and the ` key. A companion order is picked directly, for
## everyone or one companion; the bar's slots do and refuse exactly what the number keys do; what cannot be done is greyed with the line
## doing it would say; the buttons that work the ring do nothing else; it makes way for a panel, a fight and a lost pad; it opens
## only where the pad is the world's (walking, riding, afloat, flying, in a dungeon, building), never in a menu or a fight; the hints name
## the pad's own buttons; the key can be changed; and on a phone at every text size the ring and the bar stay on the screen.
## Run: godot --headless --path . -s res://tests/test_game_quick_rings.gd
extends SceneTree

const GameApp := preload("res://ui/play/game_app.gd")
const UiSettings := preload("res://ui/play/ui_settings.gd")
const WorldInput := preload("res://ui/play/world_input.gd")
const ChoiceRing := preload("res://ui/play/choice_ring.gd")
const RadialMenu := preload("res://ui/play/radial_menu.gd")
const PausePanel := preload("res://ui/play/pause_panel.gd")
const GraphicsSettings := preload("res://ui/play/graphics_settings.gd")
const DIR := "user://test_quick_rings/"
const TILT := [Vector2(0, -1), Vector2(1, -1), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1), Vector2(-1, 1), Vector2(-1, 0), Vector2(-1, -1)]

var checks := 0
var fails := 0
var app: Node
var map: Node
var d: GameDynasty


func ok(cond: bool, what: String) -> void:
	checks += 1
	if not cond:
		fails += 1
		print("FAIL: ", what)


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(DIR)
	GameData.load_all()
	GraphicsSettings.set_world_view("top")
	GameDynasty.save_path = DIR + "save.json"
	UiSettings.path = DIR + "settings.cfg"
	UiSettings.scale = 1.0
	UiSettings.force_mobile = 0
	UiSettings.force_touch = 0
	WorldInput.forget_overrides()
	root.size = Vector2i(1280, 720)
	test_data()
	await _open()
	await test_orders()
	await test_no_clash()
	await test_slots()
	await test_build()
	await test_way()
	await test_modes()
	await test_key()
	await test_names()
	await _close()
	await test_touch()
	for f in DirAccess.get_files_at(DIR):
		DirAccess.remove_absolute(DIR + f)
	print("quick ring tests: %d checks, %d failures" % [checks, fails])
	quit(1 if fails > 0 else 0)


func _frames(n: int = 2) -> void:
	for i in n:
		await process_frame


func _open(calling: String = "warrior") -> void:
	app = GameApp.new()
	root.add_child(app)
	await _frames(3)
	app.closed_badly = false
	app.new_game("Tess", calling, "faetouched", 7)
	await _frames()
	d = app.dynasty
	d.pending_event = {}
	for id in ["bren_cask", "maddy_thorn"]:
		d.party.members.append({"id": id, "name": GameParty.def(id)["name"], "hp": 1, "mp": 0, "level": 10, "gen": 1,
			"due": 0.0, "battles": 0, "hired_gen": 1, "diseases": []})
		d.party.history[id] = {"name": GameParty.def(id)["name"], "status": "serving", "gen": 1, "first_gen": 1, "battles": 0,
			"fallen": [], "line": 0, "past": [], "born": d.world.year - 30.0, "rolled": d.world.year}
	app.show_sandbox()
	await _frames(4)
	map = app.current
	while GameSmoke.count(d.heir) > 0:
		GameSmoke.take_one(d.heir)   # (the guided start's gift)
	map._refresh_status()


func _close() -> void:
	app.queue_free()
	await _frames(3)


# ---------------------------------------------------------------- the player's hands

func _axis(axis: int, v: float) -> void:
	var ev := InputEventJoypadMotion.new()
	ev.axis = axis
	ev.axis_value = v
	ev.device = 0
	Input.parse_input_event(ev)


func _trigger(down: bool) -> void:
	for v in ([0.2, 0.6, 1.0] if down else [0.7, 0.35, 0.0]):   # as a real one comes: in steps
		_axis(JOY_AXIS_TRIGGER_LEFT, v)
	await _frames()


func _stick(v: Vector2) -> void:
	var n := v.normalized() if v != Vector2.ZERO else v
	_axis(JOY_AXIS_LEFT_X, n.x)
	_axis(JOY_AXIS_LEFT_Y, n.y)
	await _frames()


func _pad(button: int) -> void:
	for pressed in [true, false]:
		var ev := InputEventJoypadButton.new()
		ev.button_index = button
		ev.pressed = pressed
		ev.device = 0
		Input.parse_input_event(ev)
		await _frames()


func _key(code: Key, pressed: bool) -> void:
	var ev := InputEventKey.new()
	ev.keycode = code
	ev.physical_keycode = code
	ev.pressed = pressed
	Input.parse_input_event(ev)
	await _frames()


## A quick tap of the trigger: the ring is up and stays up.
func _tap_trigger() -> void:
	await _trigger(true)
	if map.quick.ring != null:
		map.quick._down_ms = Time.get_ticks_msec()   # (a slow machine's frames are not a long hold)
	await _trigger(false)


func _hold_long() -> void:
	map.quick._down_ms -= 1000


func _finger(at: Vector2) -> void:
	for pressed in [true, false]:
		var ev := InputEventScreenTouch.new()
		ev.index = 0
		ev.pressed = pressed
		ev.position = root.get_screen_transform() * at
		Input.parse_input_event(ev)
		await _frames()


func _ring() -> Control:
	return map._radial


func _item(id: String) -> Dictionary:
	for it in map.quick.ring.items:
		if str(it["id"]) == id:
			return it
	return {}


func _place(id: String) -> int:
	return map.quick.ring.items.find(_item(id))


func _paused() -> bool:
	return map.get_children().any(func(c): return c is PausePanel and not c.is_queued_for_deletion())


# ---------------------------------------------------------------- the checks

func test_data() -> void:
	ok(RadialMenu.validate().is_empty(), "the rings' data is sound: %s" % str(RadialMenu.validate()))
	ok(WorldInput.validate().is_empty() and GamePadHints.validate().is_empty() and GameCompanions.validate().is_empty(), "and so are the keys, the hints and the orders' lines")
	var owners := WorldInput.actions().filter(func(a): return (WorldInput.data()["actions"][a].get("pad_axes", []) as Array).any(func(x): return str(x[0]) == "trigger_left"))
	ok(owners == ["world_actions"], "the left trigger does this and nothing else: %s" % str(owners))
	var keep: Dictionary = RadialMenu._cache.duplicate(true)
	RadialMenu._cache["rings"]["actions"].pop_back()
	ok(not RadialMenu.validate().is_empty(), "a page with a place missing is refused")
	RadialMenu._cache = keep


func test_orders() -> void:
	ok(d.party.members.size() == 2 and map.pad_free(), "two companions, and the pad is the world's")
	# hold, X for the orders, tilt, let go
	await _trigger(true)
	ok(_ring() != null and _ring().page == "actions" and _ring().by_pad and map._modal_open(), "the left trigger raises the action ring and the world waits")
	await _pad(JOY_BUTTON_X)
	ok(_ring().page == "orders" and _ring().items.size() == GameCompanions.ORDERS.size(), "X turns it to the orders, all eight")
	ok(_ring().items.map(func(i): return i["label"]) == GameCompanions.ORDERS.map(func(o): return GameCompanions.order_name(o)), "each by its name")
	ok(bool(_item("follow")["held"]) and _ring().items.filter(func(i): return i["held"]).size() == 1 and str(_item("follow")["sub"]) == "now", "the one that holds is marked, in a word")
	ok(_ring().items.all(func(i): return i["off"] == "" and i["tip"] != ""), "every one can be given, and says what it means")
	await _stick(TILT[GameCompanions.ORDERS.find("guard")])
	ok(_ring().picked() == "guard", "the stick points at Guard (%s)" % _ring().picked())
	_hold_long()
	await _trigger(false)
	await _frames()
	ok(_ring() == null and d.party.members.all(func(m): return GameCompanions.order_of(d, str(m["id"])) == "guard"), "letting go gives it to everyone, at once")
	ok(map.last_line.contains("Bren"), "and says so: %s" % map.last_line)
	# the stick that chose does not walk the heir until it has been let go
	var stood: Vector2i = map.sb.heir
	await _frames(20)
	ok(map.sb.heir == stood, "the stick still tilted walks nobody")
	await _stick(Vector2.ZERO)
	ok(map.quick.still(Vector2.RIGHT) == Vector2.RIGHT, "and once let go it is the walk's again")
	# a tap, the stick or the d-pad, and A: every order, for one companion
	await _tap_trigger()
	ok(_ring() != null and _ring().sticky, "a quick tap leaves the ring up")
	await _pad(JOY_BUTTON_X)
	await _pad(JOY_BUTTON_RIGHT_SHOULDER)
	ok(map.selected_companion == "bren_cask" and str(_ring().hub[0]).contains("Bren"), "RB makes the orders one companion's (%s)" % str(_ring().hub))
	await _pad(JOY_BUTTON_RIGHT_SHOULDER)
	ok(map.selected_companion == "maddy_thorn", "and then the next's")
	await _pad(JOY_BUTTON_LEFT_SHOULDER)
	ok(map.selected_companion == "bren_cask", "LB goes back")
	await _pad(JOY_BUTTON_B)
	for i in GameCompanions.ORDERS.size():
		await _tap_trigger()
		await _pad(JOY_BUTTON_X)
		await _stick(TILT[i])
		await _pad(JOY_BUTTON_A)
		await _stick(Vector2.ZERO)
		ok(_ring() == null and GameCompanions.order_of(d, "bren_cask") == GameCompanions.ORDERS[i], "tilt and A: %s" % GameCompanions.ORDERS[i])
	ok(GameCompanions.order_of(d, "maddy_thorn") == "guard", "and the other kept hers")
	# some of them hold it: told in numbers
	map.selected_companion = ""
	await _tap_trigger()
	await _pad(JOY_BUTTON_X)
	ok(str(_item("guard")["sub"]) == "1 of 2" and not bool(_item("guard")["held"]), "for everyone, an order one of them holds says 1 of 2 (%s)" % _item("guard")["sub"])
	ok(_ring().info.contains("Bren: Tend animals") and _ring().info.contains("Maddy: Guard"), "and the line says who holds what (%s)" % _ring().info)
	await _pad(JOY_BUTTON_B)
	# nobody hired: all greyed, with the reason, and nothing is given
	var was: Array = d.party.members
	d.party.members = []
	await _tap_trigger()
	await _pad(JOY_BUTTON_X)
	var why := str(GameSandbox.data()["text"]["no_companions"])
	ok(_ring().items.all(func(i): return str(i["off"]) == why), "with nobody hired every order is greyed and says why")
	await _stick(TILT[2])
	ok(_ring().info_line() == why, "pointed at, the line gives the reason")
	await _pad(JOY_BUTTON_A)
	ok(_ring() != null and map.last_line == why, "A on it says so and leaves the ring up")
	await _pad(JOY_BUTTON_B)
	await _stick(Vector2.ZERO)
	d.party.members = was
	# one companion: no one to choose between
	d.party.members = [was[1]]
	await _tap_trigger()
	await _pad(JOY_BUTTON_X)
	await _pad(JOY_BUTTON_RIGHT_SHOULDER)
	ok(map.selected_companion == "" and str(_ring().hub[0]).contains("Maddy") and str(_ring().hub[1]) == "", "with one companion the middle names them and RB has nothing to change")
	await _pad(JOY_BUTTON_B)
	d.party.members = was
	ok(GameCompanions.why_not(d, "nobody", "stay") == str(GameCompanions.set_order(d, "nobody", "stay")["text"]) and GameCompanions.why_not(d, "bren_cask", "dance") != "", "what an order would be refused for is known beforehand, in the same words")


func test_no_clash() -> void:
	var zoom: float = map.zoom
	var stood: Vector2i = map.sb.heir
	await _tap_trigger()
	map.last_line = "quiet"
	for b in [JOY_BUTTON_LEFT_SHOULDER, JOY_BUTTON_RIGHT_SHOULDER, JOY_BUTTON_Y, JOY_BUTTON_LEFT_STICK, JOY_BUTTON_RIGHT_STICK, JOY_BUTTON_A]:
		await _pad(b)
	ok(_ring() != null and is_equal_approx(map.zoom, zoom) and map.camera.zoom_goal < 0.0 and map.last_line == "quiet", "with the ring up the shoulders do not zoom, and A over nothing, Y and the sticks' clicks do nothing (%s)" % map.last_line)
	await _pad(JOY_BUTTON_DPAD_RIGHT)
	ok(map.sb.heir == stood, "the d-pad points and does not walk")
	await _pad(JOY_BUTTON_B)
	await _frames(3)
	ok(_ring() == null and not _paused(), "B puts the ring away and opens nothing else")
	# the A that chooses does not also use what the heir stands by; the X that turns a page does not dig
	await _tap_trigger()
	await _pad(JOY_BUTTON_X)
	await _pad(JOY_BUTTON_X)
	ok(_ring() != null and _ring().page == "actions" and map.last_line == "quiet", "X turns the pages and back and digs nothing")
	await _stick(TILT[_place("smoke")])
	await _pad(JOY_BUTTON_A)
	ok(map.last_line == GameSmoke.text("none", {"heir": d.heir.name}), "A does the item and not Use as well (%s)" % map.last_line)
	await _trigger(true)
	ok(_ring() == null, "the trigger again puts away a ring left up")
	await _trigger(false)
	await _stick(Vector2.ZERO)
	# Select: the panel ring is another ring, one at a time; B on it opens no pause screen either
	await _pad(JOY_BUTTON_BACK)
	map._radial_down_ms = Time.get_ticks_msec()
	var panels: Control = _ring()
	ok(panels != null and not panels is ChoiceRing, "Select still raises the panel ring")
	await _trigger(true)
	await _trigger(false)
	ok(_ring() == panels, "the trigger does not raise a second ring over it")
	await _pad(JOY_BUTTON_B)
	await _frames(3)
	ok(_ring() == null and not _paused(), "B puts the panel ring away, and does not open the pause screen")
	await _tap_trigger()
	await _pad(JOY_BUTTON_BACK)
	ok(_ring() == null, "Select puts the action ring away")
	await _pad(JOY_BUTTON_START)
	await _frames(3)
	await _trigger(true)
	ok(_ring() == null, "in the menu the trigger raises nothing")
	await _trigger(false)
	await _pad(JOY_BUTTON_START)
	for i in 3:
		if not map.pad_free():
			await _pad(JOY_BUTTON_B)
	await _frames(4)
	ok(map.pad_free() and not app.pad.on, "(the menu is away, the pad is the world's)")


## Does a slot by its key and by the ring from the same state, and compares what is said; the grey is what the key says.
func _same(id: String, action: String, what: String) -> void:
	if map._modal_open():
		for c in map.get_children():
			if c.has_meta("modal"):
				c.queue_free()
		await _frames(3)
	var why := GameSlots.why_not(map.sb, id)
	map.last_line = ""
	await _key(OS.find_keycode_from_string(str(WorldInput.keys_of(action)[0])), true)
	await _key(OS.find_keycode_from_string(str(WorldInput.keys_of(action)[0])), false)
	var by_key: String = map.last_line
	if why != "":
		ok(by_key == why, "%s, %s: greyed for the very reason the key gives (%s / %s)" % [what, id, why, by_key])
	map.last_line = ""
	await _tap_trigger()
	if _ring() == null:
		ok(false, "%s, %s: the ring did not open" % [what, id])
		return
	ok((str(_item(id)["off"]) == "") == (why == ""), "%s, %s: greyed only when the key would refuse" % [what, id])
	await _stick(TILT[_place(id)])
	await _pad(JOY_BUTTON_A)
	await _stick(Vector2.ZERO)
	if why != "":
		ok(map.last_line == by_key and _ring() != null, "%s, %s: the ring says the same and stays (%s)" % [what, id, map.last_line])
		await _pad(JOY_BUTTON_B)


func test_slots() -> void:
	ok(ChoiceRing.data()["rings"]["actions"].size() == 8, "eight on the page")
	for id in ["forage", "chop", "fish", "camp", "smoke"]:
		await _same(id, {"forage": "world_slot_3", "chop": "world_chop", "fish": "world_fish", "camp": "world_camp", "smoke": "world_slot_9"}[id], "in the town")
	# a smoke pot: one press, one pot, the same cloud as key 9
	d.heir.inventory.append("smoke_pot")
	await _tap_trigger()
	ok(str(_item("smoke")["off"]) == "", "with a pot Smoke is not greyed")
	await _stick(TILT[_place("smoke")])
	await _pad(JOY_BUTTON_A)
	await _stick(Vector2.ZERO)
	ok(GameSmoke.count(d.heir) == 0 and GameSmoke.active(d), "and breaks one, once")
	d.heir.inventory.append("smoke_pot")
	await _same("smoke", "world_slot_9", "in the smoke")
	ok(GameSmoke.count(d.heir) == 1, "a refusal costs nothing")
	# out on open ground: a camp pitched and struck
	d.heir.inventory.append("tent")
	var home: Vector2i = map.sb.heir
	for i in range(1, 400):
		var at := home + Vector2i(i * 3, i)
		map.sb.heir = at
		if GameCamp.why_not(map.sb) == "" and map.sb.build_check("wall", 1, 0) != "":
			break
	for turn in [true, false]:
		await _tap_trigger()
		ok(str(_item("camp")["off"]) == "", "Camp can be chosen (%s)" % str(_item("camp")["off"]))
		await _stick(TILT[_place("camp")])
		await _pad(JOY_BUTTON_A)
		await _stick(Vector2.ZERO)
		ok(GameCamp.active(map.sb) == turn, "a camp is %s" % ("pitched" if turn else "struck"))
	map.sb.heir = home
	# Orders leads to the orders ring; a panel opened by the ring has the pad
	await _tap_trigger()
	await _stick(TILT[_place("orders")])
	await _pad(JOY_BUTTON_A)
	ok(_ring() != null and _ring().page == "orders" and _ring().sticky, "Orders turns to the orders, and stays up")
	await _pad(JOY_BUTTON_B)
	await _stick(Vector2.ZERO)
	# the goal arrow's key has no other button on a pad
	await _tap_trigger()
	map.last_line = ""
	await _stick(TILT[_place("goal")])
	await _pad(JOY_BUTTON_A)
	await _stick(Vector2.ZERO)
	ok(map.last_line != "", "Next goal turns the goal arrow (%s)" % map.last_line)
	# upstairs and indoors
	for state in ["upstairs", "indoors"]:
		var y: int = map.sb.heir_y
		if state == "upstairs":
			map.sb.heir_y = GameBuild.SURFACE - 1
		for id in ["forage", "chop", "fish", "camp", "smoke"]:
			if state == "indoors":
				map.sb.space = "tavern_test"
			var why := GameSlots.why_not(map.sb, id)
			var said := ""
			match id:
				"forage":
					said = str(map.sb.forage()["text"])
				"chop":
					said = str(map.sb.chop()["text"])
				"fish":
					said = str(map.sb.fish()["text"])
				"camp":
					said = str(GameCamp.toggle(map.sb)["text"])
				"smoke":
					said = str(map.sb.use_smoke()["text"])
			map.sb.space = "world"
			ok(why != "" and why == said, "%s, %s: %s" % [state, id, why])
		map.sb.heir_y = y


func test_build() -> void:
	await _tap_trigger()
	await _stick(TILT[_place("build")])
	await _pad(JOY_BUTTON_A)
	await _stick(Vector2.ZERO)
	ok(map.mode == "build", "Build starts building, as key 4 does")
	await _tap_trigger()
	ok(_ring().page == "build" and app.pad.context() == "ring_build", "the ring now holds the building tools")
	var kind: String = map.build_kind
	await _stick(TILT[_place("piece")])
	await _pad(JOY_BUTTON_A)
	ok(map.build_kind != kind and _ring() != null and str(_item("piece")["sub"]) == str(GameBuild.pieces()[map.build_kind]["name"]), "Piece steps the piece, says which, and stays up")
	await _stick(TILT[_place("level")])
	await _pad(JOY_BUTTON_A)
	ok(map.sb.build_level == 1 and str(_item("level")["sub"]) == map.sb.level_name(), "Level steps the storey")
	while map.sb.build_level != 0:
		map._next_level()
	await _stick(TILT[_place("place")])
	map.last_line = ""
	await _pad(JOY_BUTTON_A)
	await _stick(Vector2.ZERO)
	var why: String = map.sb.build_check(map.build_kind, map.facing_dir.x, map.facing_dir.y)
	ok(_ring() == null and map.last_line != "" and (why == "" or map.last_line == why), "Place builds or says why not (%s)" % map.last_line)
	await _tap_trigger()
	await _pad(JOY_BUTTON_X)
	await _frames()
	ok(map.mode == "walk" and _ring() == null, "X ends the building")


func test_way() -> void:
	# a panel comes up over the ring
	await _tap_trigger()
	map._toggle_panel("house")
	await _frames(3)
	ok(_ring() == null and map._modal_open(), "a panel that opens puts the ring away")
	map._toggle_panel("house")
	await _frames(4)
	# the menu button
	await _tap_trigger()
	await _pad(JOY_BUTTON_START)
	await _frames(3)
	ok(_ring() == null and not map.pad_free(), "so does the menu")
	for i in 3:
		if not map.pad_free():
			await _pad(JOY_BUTTON_B)
	await _frames(4)
	# the pad is pulled out while the trigger is held
	await _trigger(true)
	Input.joy_connection_changed.emit(0, false)
	await _frames(3)
	ok(_ring() == null, "a pad that is unplugged takes its ring with it")
	await _trigger(false)
	# the window loses the focus while it is held: nothing pointed at is done
	await _trigger(true)
	await _stick(TILT[_place("build")])
	map.quick.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	await _frames(3)
	ok(_ring() == null and map.mode == "walk", "nor is it left up, or anything chosen, when the window loses the focus")
	await _trigger(false)
	await _stick(Vector2.ZERO)
	# a fight begins
	await _tap_trigger()
	await _stick(TILT[_place("build")])
	d.start_hunt("hunt")
	await _frames(3)
	ok(map._fight != null and _ring() == null and map.mode == "walk", "a fight puts it away and does nothing it pointed at")
	await _stick(Vector2.ZERO)
	await _trigger(true)
	ok(_ring() == null, "and in the fight the trigger raises nothing")
	await _trigger(false)
	d.battle = null
	map._fight_over()
	await _frames(4)
	if d.state != "life":
		d.state = "life"
	ok(app.current == map and map.pad_free(), "(the fight is over)")


## Riding, flying, afloat and in a dungeon differ in how the heir moves, not in who has the pad: an order is given in each, and nothing
## the ring's buttons mean out there (the shoulders, X, A, the stick) happens beside it.
func test_modes() -> void:
	await _order_in("on foot")
	d.heir.inventory.append("saddle")
	for species in ["horse", "drake"]:
		var e := GameRoster.add(d, species, "Dobbin")
		e["stage"] = "adult"
		e["age"] = GameRanch.adult_at(e) - 0.1
		e["mood"] = 80
		ok(GameMount.ride(d, int(e["id"])) != "" and not GameMount.mounted(d).is_empty(), "(the heir rides a %s)" % species)
		await _order_in("riding a %s" % species)
	ok(GameMount.flying(map.sb), "(the drake was in the air)")
	GameMount.dismount(d)
	var home: Vector2i = map.sb.heir
	d.boat = {"kind": "rowboat", "name": "Petrel", "aboard": false}
	var water := false
	var ground := GamePath.world_ground(d)
	for dir in WorldInput.FACINGS:
		for r in range(20, 500):
			var at: Vector2i = home + dir * r
			if not water and GameBoat.sail_ok_in(d, ground, at.x, at.y) and GameBoat.shore_ok_in(ground, at.x - dir.x, at.y - dir.y):
				map.sb.heir = at - dir
				water = GameBoat.board_refusal(map.sb) == ""
	# at the water with a rod: Fish opens its panel, and the pad is handed to it
	d.heir.inventory.append("fishing_rod")
	await _frames(3)
	await _tap_trigger()
	ok(str(_item("fish")["off"]) == "", "by the water with a rod, Fish can be chosen (%s)" % str(_item("fish")["off"]))
	await _stick(TILT[_place("fish")])
	await _pad(JOY_BUTTON_A)
	await _stick(Vector2.ZERO)
	await _frames(3)
	ok(map._modal_open() and app.pad.on and not map.pad_free(), "it opens the fishing, and the pad is handed to it")
	for i in 3:
		if not map.pad_free():
			await _pad(JOY_BUTTON_B)
			await _frames(3)
	ok(map.pad_free() and not app.pad.on, "B closes it and the pad is the world's again")
	ok(water and bool(GameBoat.board(map.sb)["ok"]), "(the heir is afloat: %s)" % GameBoat.board_refusal(map.sb))
	await _order_in("afloat")
	d.boat = {}
	var door: Dictionary = GameSpaces.space("world/hollow_barrow")["door"]
	map.sb.heir = Vector2i(int(door["x"]), int(door["z"]))
	map.sb.use()
	ok(GameDungeons.is_dungeon(map.sb.space), "(the heir is in a dungeon)")
	map.sb.denizens = []
	await _order_in("in a dungeon")
	map.sb.use()
	map.sb.space = "world"
	map.sb.heir = home
	map.sb.creatures = []
	await _frames(3)


func _order_in(what: String) -> void:
	map.sb.creatures = []
	map.selected_companion = ""
	GameCompanions.set_order(d, "maddy_thorn", "follow")
	await _frames()
	var stood: Vector2i = map.sb.heir
	var zoom: float = map.camera.zoom_goal
	await _tap_trigger()
	await _pad(JOY_BUTTON_X)
	await _pad(JOY_BUTTON_LEFT_SHOULDER)
	await _pad(JOY_BUTTON_RIGHT_SHOULDER)
	await _stick(TILT[1])
	await _pad(JOY_BUTTON_A)
	await _frames(12)
	ok(GameCompanions.order_of(d, "maddy_thorn") == "stay" and _ring() == null, "%s: an order is given by pad" % what)
	ok(map.sb.heir == stood and map.camera.zoom_goal == zoom and map.pad_free(), "%s: and nothing else happens" % what)
	await _stick(Vector2.ZERO)


func test_key() -> void:
	var said: String = map.last_line
	Input.warp_mouse(Vector2(640, 360))
	await _key(KEY_QUOTELEFT, true)
	ok(_ring() != null and not _ring().by_pad and app.pad.context() != "", "the ` key raises it too")
	ok(str(_item("forage")["sub"]) == "3" and str(_item("fish")["sub"]) == str(WorldInput.keys_of("world_fish")[0]), "with the key of each on it")
	map.quick._down_ms = Time.get_ticks_msec()
	_ring().hover = -1
	map.quick._let_go()
	map.quick._down = false
	ok(_ring() != null and _ring().sticky, "a tap leaves it up")
	await _key(KEY_ESCAPE, true)
	await _key(KEY_ESCAPE, false)
	await _frames(3)
	ok(_ring() == null and not _paused(), "Escape puts it away and opens no pause screen")
	await _key(KEY_QUOTELEFT, false)
	# the order keys are as they were
	await _key(KEY_Y, true)
	await _key(KEY_Y, false)
	ok(GameCompanions.order_of(d, "bren_cask") == "stay", "the order keys still order")
	# another key, chosen in Controls
	var r := WorldInput.remap("world_actions", 0, "End")
	ok(r["ok"], "the key can be changed (%s)" % r["text"])
	await _key(KEY_QUOTELEFT, true)
	await _key(KEY_QUOTELEFT, false)
	ok(_ring() == null, "the old key does nothing now")
	await _key(KEY_END, true)
	ok(_ring() != null, "the new one raises it")
	await _key(KEY_END, false)
	if _ring() != null:
		await _key(KEY_ESCAPE, true)
		await _key(KEY_ESCAPE, false)
	await _tap_trigger()
	ok(_ring() != null, "and the trigger is not lost by it")
	await _pad(JOY_BUTTON_B)
	WorldInput.reset("world_actions")
	ok(WorldInput.keys_of("world_actions") == ["QuoteLeft"], "and it can be put back")
	ok(WorldInput.clean_overrides({"world_run": ["QuoteLeft"]}) == {"world_run": ["QuoteLeft"]}, "a player whose own file holds the ` key keeps it")
	map.last_line = said


func test_names() -> void:
	await _tap_trigger()
	ok(app.pad.context() == "ring_actions" and app.pad.bar.shown().begins_with("ring_actions"), "the strip of hints knows the ring (%s)" % app.pad.bar.shown())
	ok(GamePadHints.line("world", "xbox").contains("LT Actions") and GamePadHints.line("world", "playstation").contains("L2 Actions") and GamePadHints.line("world", "nintendo").contains("ZL Actions"), "the world's strip names the trigger as the pad does")
	app.pad.style = "playstation"
	ok(_ring().hint_line().contains("Cross") and _ring().hint_line().contains("Circle"), "and so does the line on the ring: %s" % _ring().hint_line())
	map.quick.flip()
	ok(str(_ring().hub[1]) == "L1 / R1" and app.pad.context() == "ring_orders", "and its middle: %s" % str(_ring().hub))
	app.pad.style = "xbox"
	await _pad(JOY_BUTTON_B)


func test_touch() -> void:
	UiSettings.force_touch = 1
	for wsize in [Vector2i(1280, 720), Vector2i(2400, 1080), Vector2i(960, 540)]:
		for s in UiSettings.scales():
			root.size = wsize
			UiSettings.set_scale(s)
			UiSettings.apply(root)
			await _frames()
			await _open("mage")   # (a mage's bar has Cast too: the widest)
			var tag := "%dx%d %d%%" % [wsize.x, wsize.y, int(round(s * 100.0))]
			var room := Rect2(Vector2.ZERO, map.size)
			var more: Button = map.find_child("MoreButton", true, false)
			var shown: Array = map._bar.get_children().filter(func(b): return b is Button and b.visible)
			ok(more != null and shown.all(func(b): return room.grow(1.0).encloses(b.get_global_rect())), "%s: every button on the bar is on the screen" % tag)
			ok(shown.any(func(b): return b.text == "Orders") and shown.any(func(b): return b.text == "Down") and (map._can_cast() == shown.any(func(b): return b.text == "Cast")), "%s: and what is on no ring is still there" % tag)
			await _finger(more.get_global_rect().get_center())
			var r := _ring()
			ok(r != null and r.by_touch and r.sticky, "%s: a tap on More raises the ring" % tag)
			if r == null:
				await _close()
				continue
			var all_in := true
			for i in range(-1, 8):
				all_in = all_in and room.encloses(r.box(i)) and r.box(i).size.y >= 48.0
			ok(all_in and room.encloses(r.area()), "%s: all of it is on the screen, each a fingertip high" % tag)
			ok(r.area().end.y + ChoiceRing.INFO_H <= map.size.y + 1.0, "%s: with room for the line under it" % tag)
			await _finger(r.box(_place("orders")).get_center())
			ok(_ring() == r and r.page == "orders", "%s: a tap on Orders turns the page" % tag)
			await _finger(r.box(-1).get_center())
			ok(map.selected_companion == "bren_cask", "%s: a tap on the middle chooses whom" % tag)
			await _finger(r.box(_place("gather")).get_center())
			await _frames()
			ok(_ring() == null and GameCompanions.order_of(d, "bren_cask") == "gather" and GameCompanions.order_of(d, "maddy_thorn") == "follow", "%s: a tap on Gather gives it" % tag)
			if s == 1.5:
				await _touch_more(more)
			await _close()
	UiSettings.set_scale(1.0)
	UiSettings.apply(root)
	UiSettings.force_touch = 0
	root.size = Vector2i(1280, 720)


func _touch_more(more: Button) -> void:
	for b in map._bar.get_children():
		if b is Button and b.text == "Orders":
			await _finger(b.get_global_rect().get_center())
	ok(_ring() != null and _ring().page == "orders", "the bar's Orders goes straight to the orders")
	await _finger(Vector2(map.size.x * 0.5, map.size.y - 4.0))
	await _frames()
	ok(_ring() == null, "a tap outside closes it")
	await _finger(more.get_global_rect().get_center())
	var why := GameSlots.why_not(map.sb, "smoke")
	await _finger(_ring().box(_place("smoke")).get_center())
	ok(_ring() != null and _ring().info_line() == why and map.last_line == why, "a tap on a greyed one says why and leaves the ring up (%s)" % why)
	await _finger(_ring().box(-1).get_center())
	await _frames()
	ok(_ring() == null, "the middle closes it")
	await _finger(more.get_global_rect().get_center())
	await _finger(_ring().box(_place("build")).get_center())
	await _frames()
	ok(map.mode == "build", "Build starts building")
	await _finger(more.get_global_rect().get_center())
	ok(_ring() != null and _ring().page == "build", "More then holds the building tools")
	await _finger(_ring().box(-1).get_center())
	await _frames()
	ok(map.mode == "walk", "and its middle stops building")
	map.fingers.stick = 3
	await _finger(more.get_global_rect().get_center())
	ok(not map.fingers.steering(), "a thumb on the stick is not left steering under the ring")
	map.back()
	await _frames()
	ok(_ring() == null and map.quick.ring == null, "Android's Back puts it away")
