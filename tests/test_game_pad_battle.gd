## Choosing whom to fight with a gamepad or the keyboard (ui/play/battle_view.gd, ui/play/pad_focus.gd, data/ui/input.json `battle_*`,
## data/ui/pad_hints.json `battle*`), all by real input events: the shoulders (or comma and full stop) step the target through the living
## foes in screen order, round and round; the outline and the line over the commands follow; Attack, a skill, a spell and an aimed area
## strike the foe picked; a fallen target gives way to the nearest one standing; the party's focus and a heal's target go by pad too; the
## pad starts on the commands and never strays behind a list or a result; the menu over the fight keeps the buttons to itself; in the view
## from above, on the 2.5D stage and in a fight over the open world's map alike.
## Run: godot --headless --path . -s res://tests/test_game_pad_battle.gd
extends SceneTree

const GameApp := preload("res://ui/play/game_app.gd")
const UiSettings := preload("res://ui/play/ui_settings.gd")
const WorldInput := preload("res://ui/play/world_input.gd")
const TouchHint := preload("res://ui/play/touch_hint.gd")
const GraphicsSettings := preload("res://ui/play/graphics_settings.gd")
const BattleStage3D := preload("res://ui/play/battle_stage3d.gd")
const DIR := "user://test_pad_battle/"

var checks := 0
var fails := 0
var app: Node
var d: GameDynasty
var bv: Control


func ok(cond: bool, what: String) -> void:
	checks += 1
	if not cond:
		fails += 1
		print("FAIL: ", what)


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(DIR)
	_wipe()
	GameDynasty.save_path = DIR + "save.json"
	UiSettings.path = DIR + "settings.cfg"
	UiSettings.scale = 1.0
	UiSettings.force_mobile = 0
	UiSettings.force_touch = 0
	UiSettings.set_battle_skip(true)   # each round shows its result at once
	root.size = Vector2i(1280, 720)
	await _frames(2)
	app = GameApp.new()
	root.add_child(app)
	await _frames(3)
	test_data()
	for view in ["top", "25d"]:
		GraphicsSettings.set_world_view(view)
		await test_target(view)
		await test_strikes(view)
	GraphicsSettings.set_world_view("top")
	await test_spell_and_area()
	await test_falls()
	await test_keyboard()
	await test_party()
	await test_menu_over()
	await test_map_fight()
	app.queue_free()
	await _frames(2)
	_wipe()
	print("pad battle tests: %d checks, %d failures" % [checks, fails])
	quit(1 if fails > 0 else 0)


func _wipe() -> void:
	for f in DirAccess.get_files_at(DIR):
		DirAccess.remove_absolute(DIR + f)


func _frames(n: int = 3) -> void:
	for i in n:
		await process_frame


func _pad(button: int) -> void:
	for pressed in [true, false]:
		var ev := InputEventJoypadButton.new()
		ev.button_index = button
		ev.pressed = pressed
		ev.device = 0
		Input.parse_input_event(ev)
		await _frames(2)


func _key(code: Key) -> void:
	for pressed in [true, false]:
		var ev := InputEventKey.new()
		ev.keycode = code
		ev.physical_keycode = code
		ev.pressed = pressed
		Input.parse_input_event(ev)
		await _frames(2)


func _click(at: Vector2 = Vector2(4, 4)) -> void:
	for pressed in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = pressed
		ev.position = at
		ev.global_position = at
		Input.parse_input_event(ev)
		await _frames(2)


func _focus() -> Control:
	return root.gui_get_focus_owner()


func _focus_text() -> String:
	return (_focus() as Button).text if _focus() is Button else "(%s)" % str(_focus())


## A fight of `foes` sturdy wolves, with the companions `ids`.
func _fight(cls: String, ids: Array = [], foes: int = 4, level: int = 40) -> void:
	TouchHint.finger = false
	app.new_game("Tess", cls, "faetouched", 77, "human")
	d = app.dynasty
	d.pending_event = {}
	d.heir.level = level
	d.heir.potions = 3
	d.heir.learn_spells()
	d.world.visit("kingshold")
	for id in ids:
		d.party.members.append({"id": id, "name": GameParty.def(id)["name"], "hp": 1, "mp": 0, "level": level, "gen": 1,
			"due": 0.0, "battles": 0, "hired_gen": 1, "diseases": []})
		d.party.history[id] = {"name": GameParty.def(id)["name"], "status": "serving", "gen": 1, "first_gen": 1, "battles": 0,
			"fallen": [], "line": 0, "past": [], "born": d.world.year - 30.0, "rolled": d.world.year}
	d.party.rest(d)
	d.heir.full_heal()
	var list: Array = []
	for i in foes:
		list.append(d._make_enemy(GameCombat.creature_def("wolf"), 1.0, 1.0, level))
	d._begin_battle(list, "hunt")
	for i in d.battle.enemies.size():
		var e: Dictionary = d.battle.enemies[i]
		e["name"] = "Wolf %d" % i
		e["hp"] = 10000000
		e["max_hp"] = 10000000
		e["atk"] = 4.0
	d.auto_battle = false
	app.show_state()
	await _frames(5)
	bv = app.current


func _screen_x(i: int) -> float:
	return (bv.enemy_nodes[i]["body"] as Control).get_global_rect().get_center().x


func _marked() -> Array:
	return range(bv.enemy_nodes.size()).filter(func(i): return (bv.enemy_nodes[i]["sel"] as Control).is_visible_in_tree())


## The foes hurt since their health was `from`.
func _struck(from: Array) -> Array:
	return range(from.size()).filter(func(i): return float(bv.b.enemies[i]["hp"]) < float(from[i]))


func _hps() -> Array:
	return bv.b.enemies.map(func(e): return e["hp"])


func _button(n: Node, prefix: String) -> Button:
	if n is Button and (n as Button).is_visible_in_tree() and (n as Button).text.begins_with(prefix) and not (n as Button).disabled:
		return n
	for c in n.get_children():
		var found := _button(c, prefix)
		if found != null:
			return found
	return null


## Walks the d-pad to the button of the fight whose text starts with `prefix`, as a player would: toward it, a press at a time.
func _go_to(prefix: String) -> bool:
	var to := _button(bv.pad_layer() if bv.pad_layer() != bv else bv.command_box, prefix)
	if to == null:
		return false
	for i in 40:
		if _focus() == to:
			return true
		var by := to.get_global_rect().get_center() - _focus().get_global_rect().get_center()
		var ways := [JOY_BUTTON_DPAD_RIGHT if by.x > 0.0 else JOY_BUTTON_DPAD_LEFT, JOY_BUTTON_DPAD_DOWN if by.y > 0.0 else JOY_BUTTON_DPAD_UP]
		if absf(by.x) < 30.0 or (absf(by.y) > absf(by.x)):
			ways.reverse()
		for way in ways:
			var was := _focus()
			await _pad(way)
			if _focus() != was:
				break
	return _focus() == to


func test_data() -> void:
	ok(WorldInput.validate().is_empty(), "the input data is sound with the fight's actions: %s" % str(WorldInput.validate()))
	ok(GamePadHints.validate().is_empty(), "and the hints: %s" % str(GamePadHints.validate()))
	var saved: Dictionary = WorldInput.data().duplicate(true)
	WorldInput.data()["actions"]["battle_focus"]["pad_buttons"] = ["left_shoulder"]
	ok(str(WorldInput.validate()).contains("bound to both"), "two fight actions on one pad button are found")
	WorldInput._cache = saved.duplicate(true)
	WorldInput.data()["actions"]["battle_focus"]["keys"] = ["E"]
	ok(str(WorldInput.validate()).contains("bound to both"), "and a fight action on a key of the world")
	WorldInput._cache = saved.duplicate(true)
	WorldInput.data()["actions"].erase("battle_target_next")
	ok(str(WorldInput.validate()).contains("is needed"), "and a missing one")
	WorldInput._cache = {}
	var over := WorldInput.clean_overrides({"world_dig": ["Comma"]})
	ok(over == {"world_dig": ["Comma"]} and WorldInput._untouched(over)["battle_target_prev"] == ["PageUp"], "a player's own key saved before the fight had keys is kept, and the fight takes its spare one (%s)" % str(over))
	ok(GamePadHints.battle_text("target", {"name": "Wolf", "prev": "L1", "next": "R1"}).contains("L1 / R1"), "the fight's line names the pad's own buttons")


func test_target(view: String) -> void:
	await _fight("mage")
	ok((bv.stage is BattleStage3D) == (view == "25d"), "%s: the fight is drawn in that view" % view)
	ok(bv.target == bv.b.first_target() and _marked() == [bv.target], "%s: the first foe is the target to begin with" % view)
	var order: Array = bv._foe_order()
	var xs := order.map(func(i): return _screen_x(i))
	ok(order.size() == 4 and range(1, 4).all(func(k): return xs[k] >= xs[k - 1] - 1.0), "%s: the foes are stepped through as they stand, left to right (%s)" % [view, str(xs)])
	var at := order.find(bv.target)
	var seen := []
	for k in 4:
		await _pad(JOY_BUTTON_RIGHT_SHOULDER)
		at = (at + 1) % 4
		seen.append(bv.target)
		ok(bv.target == order[at] and _marked() == [order[at]], "%s: RB takes the next foe and the outline goes with it (%d, %s)" % [view, bv.target, str(_marked())])
		ok(bv.hint.text.contains("Wolf %d" % bv.target) and bv.hint.text.contains("LB / RB"), "%s: and the line names the foe and the buttons (%s)" % [view, bv.hint.text])
	ok(seen.size() == 4 and bv.target == bv.b.first_target(), "%s: round to the first again" % view)
	await _pad(JOY_BUTTON_LEFT_SHOULDER)
	ok(bv.target == order[posmod(at - 1, 4)], "%s: LB goes back" % view)
	ok(app.pad.context() == "battle" and app.pad.bar.shown().begins_with("battle|"), "%s: the strip shows the fight's buttons (%s)" % [view, app.pad.bar.shown()])
	var strip_top: float = app.pad.bar.get_global_rect().position.y
	ok(strip_top >= (bv.cmd_panel as Control).get_global_rect().end.y - 1.0, "%s: the strip stands clear under the commands (%.0f, %.0f)" % [view, strip_top, (bv.cmd_panel as Control).get_global_rect().end.y])
	ok(_focus_text() == "Attack", "%s: the pad's focus is on the commands: %s" % [view, _focus_text()])


func test_strikes(view: String) -> void:
	await _fight("warrior")
	await _pad(JOY_BUTTON_LEFT_SHOULDER)   # the last foe of the order
	var want: int = bv._foe_order()[-1] if bv._foe_order()[0] == bv.b.first_target() else bv.target
	ok(bv.target == want and want != bv.b.first_target(), "%s: another foe than the first is picked" % view)
	var hit := false
	for k in 8:   # (a blow can miss)
		var was := _hps()
		ok(_focus_text() == "Attack", "%s: the focus waits on Attack for the next round: %s" % [view, _focus_text()])
		await _pad(JOY_BUTTON_A)
		await _frames(8)
		var got := _struck(was)
		ok(got.is_empty() or got == [want], "%s: Attack strikes the foe picked, no other (%s, wanted %d)" % [view, str(got), want])
		hit = hit or got == [want]
	ok(hit and bv.target == want, "%s: and it stays the target from round to round" % view)


## A single-target spell from the list and an area aimed with the shoulders.
func test_spell_and_area() -> void:
	await _fight("mage")
	await _pad(JOY_BUTTON_RIGHT_SHOULDER)
	await _pad(JOY_BUTTON_RIGHT_SHOULDER)
	var want: int = bv.target
	ok(want != bv.b.first_target(), "a foe is picked for the spell")
	ok(await _go_to("Spells"), "the d-pad reaches Spells (%s)" % _focus_text())
	await _pad(JOY_BUTTON_A)
	await _frames(3)
	ok(bv.spell_list != null and bv.spell_list.is_ancestor_of(_focus()), "the open list has the focus, not the buttons behind it")
	ok(app.pad.context() == "panel", "and the strip a list's hints")
	await _pad(JOY_BUTTON_RIGHT_SHOULDER)
	ok(bv.target == want, "the target holds still while the list covers the foes")
	var rows: Array = bv.cmd_round.menu(-1).filter(func(r): return r["enabled"] and not (r["ab"] as Dictionary).is_empty())
	var singles := rows.filter(func(r): return str(r["aim"]) == "foe" and not GameCombat.is_aoe(r["ab"]) and float(r["ab"].get("mult", 0.0)) > 0.0)
	var areas := rows.filter(func(r): return GameCombat.is_aoe(r["ab"]) and not GameCombat.around_self(r["ab"]) and GameCombat.aims_at_foe(r["ab"]))
	ok(not singles.is_empty() and not areas.is_empty(), "the mage has a strike and an area to try (%d, %d)" % [singles.size(), areas.size()])
	await _pad(JOY_BUTTON_B)
	await _frames(2)
	ok(bv.spell_list == null and bv.target == want, "B closes the list and nothing else")
	# a single strike by its button, from the list or the commands
	var one: Dictionary = singles[0]
	var full := _hps()
	ok(await _open_and_press(one), "the d-pad finds %s and A uses it" % one["ab"]["name"])
	ok(_struck(full) == [want] and bv.target == want, "it is cast at once at the foe picked, who stays the target (%s, wanted %d)" % [str(_struck(full)), want])
	# an area waits to be aimed
	d.heir.full_heal()
	bv._build_commands()
	await _frames(2)
	var was := _hps()
	ok(await _open_and_press(areas[0]), "the d-pad finds %s and A asks where" % areas[0]["ab"]["name"])
	ok(not bv.aiming.is_empty() and bv.command_box.is_ancestor_of(_focus()) and not _focus_text().begins_with("Cancel"), "the area is being aimed, the focus on the button that casts it (%s)" % _focus_text())
	ok(bv.hint.text.contains("LB / RB") and bv.hint.text.contains(" A to "), "the line says how: %s" % bv.hint.text)
	var before: int = bv.aim_at
	await _pad(JOY_BUTTON_LEFT_SHOULDER)
	ok(bv.aim_at != before and int(bv.shown["at"]) == bv.aim_at and _marked() == [bv.aim_at], "LB moves where it lands, and the drawn area with it")
	var catches: Array = bv.b.aoe_targets(areas[0]["ab"], -1, bv.aim_at)
	await _pad(JOY_BUTTON_A)
	await _frames(8)
	var got := _struck(was)
	ok(bv.aiming.is_empty() and not got.is_empty() and got.all(func(i): return i in catches), "A casts it there: %s of %s struck" % [str(got), str(catches)])
	# and B lets an aim go
	d.heir.full_heal()
	bv._build_commands()
	await _frames(2)
	await _open_and_press(areas[0])
	await _pad(JOY_BUTTON_B)
	ok(bv.aiming.is_empty() and app.current == bv and _focus_text() == "Attack", "B drops the aim and the focus is back on the commands (%s)" % _focus_text())


## Uses a menu row by pad: a button of its own, or one in the Spells or Skills list.
func _open_and_press(row: Dictionary) -> bool:
	var name := str(row["ab"]["name"])
	for opener in ["", "Spells", "Skills"]:
		if opener != "":
			if not await _go_to(opener):
				continue
			await _pad(JOY_BUTTON_A)
			await _frames(3)
		if await _go_to(name):
			await _pad(JOY_BUTTON_A)
			await _frames(8)
			return true
		if opener != "":
			await _pad(JOY_BUTTON_B)
			await _frames(3)
	return false


func test_falls() -> void:
	await _fight("warrior")
	await _pad(JOY_BUTTON_LEFT_SHOULDER)
	var gone: int = bv.target
	var from: Vector2 = bv.b.enemy_point(gone)
	bv.b.enemies[gone]["hp"] = 1
	for k in 12:
		if bv.b.enemies[gone]["hp"] <= 0:
			break
		await _pad(JOY_BUTTON_A)
		await _frames(8)
	ok(bv.b.enemies[gone]["hp"] <= 0, "(the foe picked has fallen)")
	var now: int = bv.target
	ok(now != gone and bv.b.enemies[now]["hp"] > 0 and _marked() == [now], "a living foe is the target now")
	ok(bv.b.living_enemies().all(func(i): return bv.b.enemy_point(i).distance_to(from) >= bv.b.enemy_point(now).distance_to(from) - 0.01), "the one that stood nearest to it")
	var seen := {}
	for k in 6:
		await _pad(JOY_BUTTON_RIGHT_SHOULDER)
		seen[bv.target] = true
	ok(seen.size() == 3 and not seen.has(gone), "and the fallen one is stepped over (%s)" % str(seen.keys()))
	for e in bv.b.enemies:
		e["hp"] = mini(int(e["hp"]), 1)
	for k in 40:
		if bv.result_shown:
			break
		await _pad(JOY_BUTTON_A)
		await _frames(8)
	ok(bv.result_shown, "the last foe falls by pad alone")
	await _frames(4)
	ok(_focus() != null and bv.pad_layer().is_ancestor_of(_focus()) and bv.pad_layer() != bv, "and the focus is on the result, not behind it (%s)" % _focus_text())
	var stay: int = bv.target
	await _pad(JOY_BUTTON_RIGHT_SHOULDER)
	ok(bv.target == stay, "where the shoulders pick nothing")


func test_keyboard() -> void:
	await _fight("warrior")
	await _click()
	ok(bv.hint.text.contains("click an enemy"), "with a mouse the line speaks of clicking: %s" % bv.hint.text)
	var order: Array = bv._foe_order()
	var at := order.find(bv.target)
	await _key(KEY_PERIOD)
	ok(bv.target == order[posmod(at + 1, 4)], "the full stop takes the next foe")
	await _key(KEY_COMMA)
	await _key(KEY_COMMA)
	ok(bv.target == order[posmod(at - 1, 4)], "and the comma the one before")
	await _key(KEY_DOWN)
	ok(bv.hint.text.contains("Comma / Period"), "with the arrow keys in use the line names the keys: %s" % bv.hint.text)
	WorldInput.remap("battle_target_next", 0, "F7")
	at = order.find(bv.target)
	await _key(KEY_F7)
	ok(bv.target == order[posmod(at + 1, 4)], "a key of the player's own works")
	WorldInput.reset_all()
	var body: Control = bv.enemy_nodes[order[2]]["body"]
	await _click(body.get_global_rect().get_center())
	ok(bv.target == order[2] and bv.hint.text.contains("click an enemy"), "a click still picks, and the line is the mouse's again")


func test_party() -> void:
	var ids: Array = ["bren_cask", "sister_oriel"]
	await _fight("cleric", ids)
	ok(app.dynasty.battle.allies.size() == 2, "(two companions)")
	await _pad(JOY_BUTTON_RIGHT_SHOULDER)
	await _pad(JOY_BUTTON_RIGHT_SHOULDER)
	var want: int = bv.target
	ok(app.pad.context() == "battle_party", "with companions the strip has the party's focus too")
	await _pad(JOY_BUTTON_Y)
	ok(bv.cmd_round.pin_ref() == "enemy:%d" % want and (bv.enemy_nodes[want]["focus"]["box"] as Control).visible, "Y sets the party on the foe picked, with its flag")
	await _pad(JOY_BUTTON_RIGHT_SHOULDER)
	ok(bv.cmd_round.pin_ref() == "enemy:%d" % want and bv.target != want, "which stays when the target moves on")
	await _pad(JOY_BUTTON_LEFT_SHOULDER)
	await _pad(JOY_BUTTON_Y)
	ok(bv.cmd_round.pin_ref() == "", "Y again lets it go")
	# each member's own target
	await _pad(JOY_BUTTON_A)
	await _frames(3)
	ok(bv.active_by == 0 and _focus_text() == "Attack", "the heir's Attack is in and the next member is asked, the focus on their Attack (%d, %s)" % [bv.active_by, _focus_text()])
	await _pad(JOY_BUTTON_RIGHT_SHOULDER)
	var other: int = bv.target
	await _pad(JOY_BUTTON_A)
	await _frames(3)
	ok(other != want and str(bv.cmd_round.entries[-1]["cmd"]["target"]) == "enemy:%d" % want and str(bv.cmd_round.entries[0]["cmd"]["target"]) == "enemy:%d" % other, "each member strikes the foe picked for them")
	await _pad(JOY_BUTTON_B)
	await _frames(3)
	await _pad(JOY_BUTTON_B)
	await _frames(3)
	ok(bv.active_by == -1, "B takes the choices back")
	# a heal asks whom
	var heals: Array = bv.cmd_round.menu(-1).filter(func(r): return str(r["aim"]) == "ally" and r["enabled"])
	ok(not heals.is_empty(), "the cleric has a heal to give")
	if heals.is_empty():
		return
	ok(await _open_and_press(heals[0]) and str(bv.aiming.get("aim", "")) == "ally", "it asks whom")
	ok(app.pad.context() == "battle_ally" and bv.hint.text.contains("LB / RB"), "the strip and the line say how (%s)" % bv.hint.text)
	await _pad(JOY_BUTTON_RIGHT_SHOULDER)
	ok(_focus() == bv.strip.chips[-1]["btn"], "RB goes to the first name")
	await _pad(JOY_BUTTON_RIGHT_SHOULDER)
	ok(_focus() == bv.strip.chips[0]["btn"], "and to the next")
	await _pad(JOY_BUTTON_A)
	await _frames(4)
	ok(str(bv.cmd_round.entries[-1]["cmd"]["target"]) == GameBattle.ref_of(0), "A heals them")
	ok(bv.command_box.is_ancestor_of(_focus()), "and the focus is back on the commands (%s)" % _focus_text())


func test_menu_over() -> void:
	await _fight("warrior")
	await _pad(JOY_BUTTON_DPAD_DOWN)
	await _pad(JOY_BUTTON_START)
	await _frames(3)
	var was: int = bv.target
	await _pad(JOY_BUTTON_RIGHT_SHOULDER)
	ok(bv.target == was and app.pad.context() == "panel", "with the menu open the shoulders pick no foe")
	await _pad(JOY_BUTTON_B)
	await _frames(3)
	await _pad(JOY_BUTTON_RIGHT_SHOULDER)
	ok(bv.target != was and app.pad.context() == "battle", "and once B has closed it they do")


## A fight over the open world's map: the pad is the fight's, not the map's bar behind it.
func test_map_fight() -> void:
	app.new_game("Tess", "warrior", "faetouched", 7)
	d = app.dynasty
	d.pending_event = {}
	d.auto_battle = false
	await _frames(2)
	app.show_sandbox()
	await _frames(3)
	var map: Control = app.current
	var list: Array = []
	for i in 3:
		list.append(d._make_enemy(GameCombat.creature_def("wolf"), 1.0, 1.0, 5))
	d._begin_battle(list, "hunt")
	map._open_fight()
	await _frames(5)
	bv = map._fight
	if bv.auto:
		bv.set_auto(false)
	var zoom: float = map.zoom
	var was: int = bv.target
	await _pad(JOY_BUTTON_RIGHT_SHOULDER)
	ok(bv.target != was and _marked() == [bv.target], "over the map the shoulders pick a foe too")
	ok(is_equal_approx(map.zoom, zoom), "and do not zoom the map")
	ok(app.pad.context() == "battle" and bv.command_box.is_ancestor_of(_focus()), "the focus is in the fight, on its commands (%s)" % _focus_text())
	ok(await _go_to("Spells") or await _go_to("Skills") or await _go_to("Feats"), "(a list to open)")
	await _pad(JOY_BUTTON_A)
	await _frames(3)
	if bv.pad_layer() != bv:
		await _pad(JOY_BUTTON_B)
		await _frames(3)
		ok(bv.pad_layer() == bv and app.pad.context() == "battle", "B closes the fight's list, not opens the map's menu")
