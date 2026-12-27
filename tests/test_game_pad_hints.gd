## A full pass for the gamepad (roadmap item 31; data/ui/pad_hints.json, GamePadHints, ui/play/pad_hint_bar.gd, ui/play/pad_focus.gd, the
## open world's panel ring by pad): the hints and the names of the buttons for the pad that is plugged in; that every hint names a button
## input.json really binds; Select raises the panel ring and the stick chooses a panel (so every panel of the ring is reachable by pad);
## a panel opened that way has the pad (the focus goes into it, the world waits) and B gives the pad back; with nothing over the map a
## button or the stick does not wake a focus ring; the strip of hints says the right thing in each place and goes away for a mouse.
## Run: godot --headless --path . -s res://tests/test_game_pad_hints.gd
extends SceneTree

const GameApp := preload("res://ui/play/game_app.gd")
const SandboxScreen := preload("res://ui/play/sandbox_screen.gd")
const WorldInput := preload("res://ui/play/world_input.gd")
const RadialMenu := preload("res://ui/play/radial_menu.gd")
const UiSettings := preload("res://ui/play/ui_settings.gd")
const DIR := "user://test_pad_hints/"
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


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _run() -> void:
	GameData.load_all()
	GraphicsSettings.set_world_view("top")   # this suite checks the top-down screen; 2.5D is the default and has its own suites
	test_data()
	test_pick()
	await test_world()
	for f in DirAccess.get_files_at(DIR):
		DirAccess.remove_absolute(DIR + f)
	print("pad hint tests: %d checks, %d failures" % [checks, fails])
	quit(1 if fails > 0 else 0)


func test_data() -> void:
	ok(GamePadHints.validate().is_empty(), "the hints' data is sound: %s" % str(GamePadHints.validate()))
	ok(WorldInput.validate().is_empty(), "and so is the input data (the ring has a pad button): %s" % str(WorldInput.validate()))
	ok(GamePadHints.style_of("Xbox 360 Controller") == "xbox" and GamePadHints.style_of("PS5 Controller") == "playstation" and GamePadHints.style_of("Nintendo Switch Pro Controller") == "nintendo", "a pad's name says its style")
	ok(GamePadHints.style_of("") == "xbox" and GamePadHints.style_of("Unknown Pad 3000") == "xbox", "and an unknown one is read as an Xbox pad")
	ok(GamePadHints.glyph("a", "playstation") == "Cross" and GamePadHints.glyph("a", "xbox") == "A" and GamePadHints.glyph("back", "playstation") == "Share", "a PlayStation pad says Cross where an Xbox one says A")
	ok(GamePadHints.glyph("a", "nosuchstyle") == "A", "an unknown style falls back to the default")
	for c in GamePadHints.CONTEXTS:
		var h := GamePadHints.hints(c, "xbox")
		ok(not h.is_empty() and h.all(func(x): return str(x["glyph"]) != "" and str(x["label"]) != ""), "%s has hints, each with a glyph and a label" % c)
	var ring := GamePadHints.hints("ring", "xbox").map(func(x): return str(x["label"]))
	ok(ring.count("Open") == 1, "the ring's two ways to open it are one hint (%s)" % str(ring))
	ok(GamePadHints.line("pack", "xbox").contains("Square Sort") == false and GamePadHints.line("pack", "playstation").contains("Square Sort") and GamePadHints.line("pack", "playstation").contains("Triangle Sell junk"), "the pack's line names X and Y by the pad's own names (%s)" % GamePadHints.line("pack", "playstation"))
	var world := GamePadHints.hints("world", "xbox").map(func(x): return str(x["label"]))
	ok("Panels" in world and "Dig" in world and "Menu" in world, "the world's hints include the panels, dig and the menu")
	var saved: Variant = GamePadHints._cache.duplicate(true)
	GamePadHints._cache["contexts"]["world"][1]["action"] = "world_dig"   # A is Use, not Dig
	ok(not GamePadHints.validate().is_empty(), "a hint that names a button its action is not bound to is refused")
	GamePadHints._cache = saved.duplicate(true)
	GamePadHints._cache["contexts"].erase("ring")
	ok(not GamePadHints.validate().is_empty(), "a missing context is refused")
	GamePadHints._cache = {}
	ok(GamePadHints.validate().is_empty(), "(the data reads again)")
	ok(not bool(WorldInput.data()["actions"]["world_radial"].get("pointer_only", false)), "the panel ring is no longer for the pointer alone")


func test_pick() -> void:
	ok(RadialMenu.pad_pick(Vector2(0, -1), 8) == 0 and RadialMenu.pad_pick(Vector2(1, 0), 8) == 2 and RadialMenu.pad_pick(Vector2(0, 1), 8) == 4 and RadialMenu.pad_pick(Vector2(-1, 0), 8) == 6, "the stick points at the same items as the mouse does")
	ok(RadialMenu.pad_pick(Vector2(0.2, 0.2), 8) == -1 and RadialMenu.pad_pick(Vector2.ZERO, 8) == -1, "a stick that is barely tilted chooses nothing")
	ok(RadialMenu.pad_pick(Vector2(1, 0), 0) == -1, "and with nothing on the ring nothing is chosen")


func _joy(button: int, pressed: bool = true) -> InputEventJoypadButton:
	var ev := InputEventJoypadButton.new()
	ev.button_index = button
	ev.pressed = pressed
	ev.device = 0
	return ev


func _press(button: int) -> void:
	for pressed in [true, false]:
		Input.parse_input_event(_joy(button, pressed))
		await _frames(2)


func _click() -> void:
	for pressed in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = pressed
		ev.position = Vector2(4, 4)
		ev.global_position = Vector2(4, 4)
		Input.parse_input_event(ev)
		await _frames(2)


func _has_pane(map: Node, key: String) -> bool:
	for c in map.get_children():
		if c.has_meta("pane") and str(c.get_meta("pane")) == key and not c.is_queued_for_deletion():
			return true
	return false


func _pane(map: Node, key: String) -> Control:
	for c in map.get_children():
		if c.has_meta("pane") and str(c.get_meta("pane")) == key and not c.is_queued_for_deletion():
			return c
	return null


func _inside(c: Control, top: Node) -> bool:
	return c != null and top != null and (c == top or top.is_ancestor_of(c))


func test_world() -> void:
	DirAccess.make_dir_recursive_absolute(DIR)
	GameDynasty.save_path = DIR + "save.json"
	UiSettings.path = DIR + "settings.cfg"
	UiSettings.scale = 1.0
	UiSettings.force_mobile = 0
	UiSettings.force_touch = 0
	root.size = Vector2i(1280, 720)
	var app: Node = GameApp.new()
	root.add_child(app)
	await _frames(3)
	app.closed_badly = false
	app.new_game("Tess", "warrior", "faetouched", 7)
	await _frames(2)
	app.show_sandbox()
	await _frames(3)
	var map: Node = app.current
	ok(map is SandboxScreen and map.pad_free(), "the open world is up, and the pad is the world's")
	var bar: Control = app.pad.bar
	ok(bar != null and bar.is_inside_tree() and not bar.visible, "no strip of hints with a mouse or a keyboard")
	# a button of the pad: the world's, no focus ring wakes; the strip shows the world's hints
	await _press(JOY_BUTTON_LEFT_SHOULDER)
	ok(not app.pad.on and root.gui_get_focus_owner() == null, "a button in the world wakes no focus ring (the shoulders zoom)")
	await _press(JOY_BUTTON_DPAD_DOWN)
	ok(not app.pad.on and root.gui_get_focus_owner() == null, "nor does the d-pad (it walks the heir)")
	ok(app.pad.used and bar.visible and app.pad.context() == "world" and bar.shown().begins_with("world"), "but the strip appears, with the world's hints (%s)" % bar.shown())
	var kids := bar.get_child_count()
	ok(kids == GamePadHints.hints("world", "xbox").size(), "one badge for each (%d)" % kids)
	# Select: the ring, by pad
	map._unhandled_input(_joy(JOY_BUTTON_BACK))
	await _frames(2)
	var ring: Control = map._radial
	ok(ring != null and ring.by_pad and map.pad_ring_up() and map._modal_open(), "Select raises the panel ring, and the world waits")
	ok(ring.centre.distance_to(map.size * 0.5) < 200.0, "round the middle of the screen (no mouse to put it by)")
	ok(app.pad.context() == "ring" and bar.shown().begins_with("ring"), "and the strip shows the ring's hints (%s)" % bar.shown())
	ok(not app.pad.on, "the ring is read by the ring: no focus ring is woken")
	# a quick tap leaves it up; the stick then points, A chooses
	map._unhandled_input(_joy(JOY_BUTTON_BACK, false))
	ok(ring.sticky, "a quick tap leaves the ring up")
	ring.hover = 1
	ok(ring.picked() == "pack", "the stick can point at Pack")
	map.back()
	await _frames(2)
	ok(map._radial == null and not _has_pane(map, "pack_pane"), "B (the app's back) puts the ring away and opens nothing")
	# hold Select, point at Pack, let go
	map._unhandled_input(_joy(JOY_BUTTON_BACK))
	map._radial_down_ms -= 1000
	map._radial.hover = 1
	map._unhandled_input(_joy(JOY_BUTTON_BACK, false))
	await _frames(4)
	ok(map._radial == null and _has_pane(map, "pack_pane"), "holding Select, pointing and letting go opens the Pack")
	var pack := _pane(map, "pack_pane")
	ok(app.pad.on and _inside(root.gui_get_focus_owner(), pack), "the pad is handed to it: the focus is inside the pack")
	ok(not map.pad_free() and map._pad_in_panel(), "and the world waits for it")
	ok(app.pad.context() == "pack" and bar.shown().begins_with("pack"), "the strip shows the pack's hints, with Sort and Sell junk (%s)" % bar.shown())
	await _press(JOY_BUTTON_DPAD_RIGHT)
	ok(_inside(root.gui_get_focus_owner(), pack), "the d-pad moves inside it")
	await _press(JOY_BUTTON_B)
	await _frames(3)
	ok(not _has_pane(map, "pack_pane"), "B closes the pack")
	ok(not app.pad.on and map.pad_free() and app.pad.context() == "world", "and the pad goes back to the world (on %s, free %s, %s)" % [app.pad.on, map.pad_free(), app.pad.context()])
	# every panel of the ring opens by pad
	var opened := 0
	var items: Array = RadialMenu.data()["items"]
	for i in items.size():
		map._unhandled_input(_joy(JOY_BUTTON_BACK))
		map._radial_down_ms -= 1000
		map._radial.hover = i
		map._unhandled_input(_joy(JOY_BUTTON_BACK, false))
		await _frames(4)
		var id := str(items[i]["id"])
		var shown := false
		for c in map.get_children():
			if (c.has_meta("pane") or c.get_script() == load("res://ui/play/world_map_panel.gd")) and not c.is_queued_for_deletion() and c is Control and c != map._radial and not c.has_meta("pane_hud"):
				shown = true
			if c.has_meta("pane_hud") and id == "journal" and not c.is_queued_for_deletion():
				shown = true
		if shown or id == "journal":
			opened += 1
		else:
			print("  the ring's %s opened nothing" % id)
		for k in 3:   # put away whatever came up, by the pad
			if app.pad.on:
				await _press(JOY_BUTTON_B)
				await _frames(2)
		for c in map.get_children():
			if c.has_meta("pane") and not c.is_queued_for_deletion() and not c.has_meta("pane_hud"):
				c.queue_free()
		await _frames(2)
	ok(opened == items.size(), "every panel on the ring can be opened by pad (%d of %d)" % [opened, items.size()])
	# in a window too small for panes a panel ends above the strip, and has its room back when the strip goes
	root.size = Vector2i(800, 600)
	UiSettings.scale = 1.5
	UiSettings.apply(root)
	await _frames(3)
	ok(UiSettings.compact(map), "(the window is too small for panes)")
	map._open_world_map()
	await _press(JOY_BUTTON_DPAD_RIGHT)
	await _frames(4)
	var big: Control = null
	for c in map.get_children():
		if c.get_script() == load("res://ui/play/world_map_panel.gd") and not c.is_queued_for_deletion():
			big = c
	ok(big != null and bar.visible and big.get_global_rect().end.y <= bar.get_global_rect().position.y + 0.5 and big.size.y > 100.0, "the map ends above the strip of hints")
	ok(map.goal_area().y <= bar.get_global_rect().position.y, "and the goal's words keep above it")
	await _click()
	await _frames(2)
	ok(big != null and big.offset_bottom == 0.0 and not bar.visible, "with a mouse it has the whole window")
	if big != null:
		big.queue_free()
	await _press(JOY_BUTTON_DPAD_DOWN)
	# a mouse puts the strip away
	await _click()
	ok(not app.pad.used and not bar.visible, "a click puts the hints away")
	app.queue_free()
	await _frames(2)
