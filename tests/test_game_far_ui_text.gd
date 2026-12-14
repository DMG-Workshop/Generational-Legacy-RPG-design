## Words and layout a look at the far world found wrong: a landmark named mid-sentence in lower case with its article ("Tess comes
## upon a ring of standing stones", not "... upon Standing stones"); the airship panel's rows in one form for a home town, a far place
## and a beacon (thousands grouped, "about 3.4 years", "N gold of upkeep"); the guided start's marker not pointed at from the far world
## (thousands of tiles off); the status line's tiles grouped; the view drawn whole on the first frame after the heir is set down
## somewhere new (no black strip while the chunks come in); and a fight over the map laid out under the map's bar at every text scale.
## Run: godot --headless --path . -s res://tests/test_game_far_ui_text.gd
extends SceneTree

const GraphicsSettings := preload("res://ui/play/graphics_settings.gd")
const AirshipPanel := preload("res://ui/play/airship_panel.gd")

var fails := 0
var checks := 0


class FakeSound extends Node:
	func cue(_c: Variant) -> void:
		pass


class FakeApp extends Node:
	var dynasty: GameDynasty
	var sound := FakeSound.new()
	var hunt_stopped := false
	var current: Control = null

	func show_state() -> void:
		pass

	func autosave() -> void:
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
	GameDynasty.save_path = "user://test_far_ui_text.json"
	GraphicsSettings.set_world_view("top")   # the view from above (the 2.5D view has its own suites)
	test_landmark_called()
	test_airship_rows()
	test_guide_far()
	await test_landing_fill()
	await test_fight_layout()
	print("far ui text tests: %d checks, %d failures" % [checks, fails])
	quit(1 if fails > 0 else 0)


func _dyn() -> GameDynasty:
	var d := GameDynasty.new_game(7, "Tess", "warrior", "faetouched", "human")
	d.pending_event = {}
	return d


func _screen(d: GameDynasty, sz: Vector2 = Vector2(1280, 720)) -> Dictionary:
	var app := FakeApp.new()
	app.dynasty = d
	app.add_child(app.sound)
	root.add_child(app)
	var scr: Control = load("res://ui/play/sandbox_screen.gd").new()
	scr.app = app
	scr.position = Vector2.ZERO
	scr.size = sz
	root.add_child(scr)
	return {"app": app, "scr": scr}


func test_landmark_called() -> void:
	var lms: Dictionary = GameWilds.data()["landmarks"]
	for k in lms:
		var lm := {"kind": str(k), "id": "t", "x": 0, "z": 0}
		var c := GameWildsSites.called(lm)
		ok(c != "" and c.substr(0, 1) == c.substr(0, 1).to_lower(), "the landmark '%s' is named mid-sentence with a small letter: %s" % [k, c])
		ok(not "{" in c, "and with nothing left unfilled: %s" % c)
	ok(GameWildsSites.called({"kind": "standing_stones"}) == "a ring of standing stones", "standing stones: 'a ring of standing stones'")
	ok(GameWildsSites.called({"kind": "farm"}) == "an abandoned farm", "a farm takes 'an'")
	var line := GameWilds.text("found", {"heir": "Tess", "name": GameWildsSites.called({"kind": "standing_stones"})})
	ok(line == "Tess comes upon a ring of standing stones.", "the journal's line reads: %s" % line)
	ok(GameWildsSites.called({"kind": "ruin", "name": "Mira's Stall"}) == "Mira's Stall", "a landmark with a name of its own keeps it")
	# a landmark of a mod with no `called`: its name, the first letter made small, with an article
	lms["test_kind"] = {"name": "Old well"}
	ok(GameWildsSites.called({"kind": "test_kind"}) == "an old well", "with no `called`: the name made small, with its article")
	lms.erase("test_kind")
	# the check: a `called` with a capital is refused
	var keep: String = lms["ruin"]["called"]
	lms["ruin"]["called"] = "A ruin"
	ok(GameWilds.validate().any(func(p): return "called" in str(p)), "a `called` that starts with a capital is refused")
	lms["ruin"]["called"] = keep
	ok(not GameWilds.validate().any(func(p): return "called" in str(p)), "and putting it back clears it")
	# the line the open world writes when a landmark is found
	var d := _dyn()
	var sb := GameSandbox.start(d)
	var found := false
	for r in range(0, 400, 6):
		for lm in GameWildsSites.within(d, 160 + r, 296, 40.0):
			if found or GameWildsSites.is_found(d, str(lm["id"])):
				continue
			sb.heir = Vector2i(int(lm["x"]), int(lm["z"]))
			sb.log.clear()
			sb.refresh()
			for e in sb.log:
				if str(e.get("kind", "")) == "site" and "comes upon" in str(e["text"]):
					found = true
					ok(str(e["text"]).contains("comes upon " + GameWildsSites.called(lm)), "the journal names the found landmark mid-sentence: %s" % e["text"])
		if found:
			break
	ok(found, "a landmark was found walking out of town")


func test_airship_rows() -> void:
	var r := {"name": "Ashford", "tiles": 3611, "dir": "NE", "days": 1234.46, "gold": 84000}
	var v := AirshipPanel.row_vals(r)
	ok(v["tiles"] == "3,611" and v["gold"] == "84,000" and v["time"] == "3.4 years", "a row's numbers are grouped in thousands and its time in years: %s" % str(v))
	var home := GameAirship.text("panel_row", v)
	var far := GameFarTravel.text("fly_far_row", v)
	ok(home == far, "a home town's row and a far place's read the same: '%s' / '%s'" % [home, far])
	ok(far == "Ashford: 3,611 tiles NE, about 3.4 years, 84,000 gold of upkeep", "in the one form: %s" % far)
	var beacon := GameFarTravel.text("beacon_row", v)
	ok(beacon.begins_with("Ashford: 3,611 tiles NE, about 3.4 years, 84,000 gold"), "a beacon's row in the same form: %s" % beacon)
	ok(not far.ends_with(".") and not home.ends_with(".") and not beacon.ends_with("."), "none of them ends in a stop where the others do not")


func test_guide_far() -> void:
	var d := _dyn()
	GameGoal.begin(d)
	var ctx := {"tips": true, "facts": {}}
	var marker := GameGoal.marker_tile(d)
	var step := GameTutorial.current(d, "sandbox", {})
	ok(str(step.get("goal", "")) == "guide_marker", "a fresh first heir's first tip points at the marker: %s" % str(step.get("goal", "")))
	var near := GameGoal.current(d, marker + Vector2i(-20, 0), ctx)
	ok(str(near.get("id", "")) == "guide_marker", "near the home town the goal is the marker: %s" % str(near.get("id", "")))
	var far := GameGoal.current(d, Vector2i(26000, -9000), ctx)
	ok(str(far.get("id", "")) != "guide_marker", "set down in the far world the marker thousands of tiles off is not the goal: %s" % str(far))
	ok(not GameGoal.all(d, Vector2i(26000, -9000), ctx).any(func(g): return str(g["kind"]) == "guide"), "nor any goal of the guided start")
	d.heir.gold = 100000   # a purse heavy enough for the store
	ok(GameGoal.all(d, marker, ctx).any(func(g): return str(g["id"]) == "gold_spend"), "at home a heavy purse points at the store")
	ok(not GameGoal.all(d, Vector2i(26000, -9000), ctx).any(func(g): return str(g["kind"]) in ["store", "board", "rest"]), "in the far world the home town's store, board and house are not pointed at: %s" % str(GameGoal.all(d, Vector2i(26000, -9000), ctx)))
	var line := GameGoal.text("line", {"label": "X", "tiles": GameText.num(26943), "dir": "E"})
	ok(line == "Goal: X (26,943 tiles E)", "the status line groups the tiles: %s" % line)
	ok(GameGoal.validate().is_empty(), "the goals' data checks pass: %s" % str(GameGoal.validate()))
	var keep: Variant = GameGoal.data()["settings"]["guide_far"]
	GameGoal.data()["settings"]["guide_far"] = 10
	ok(GameGoal.validate().any(func(p): return "guide_far" in str(p)), "a guide_far nearer than the gate's ground is refused")
	GameGoal.data()["settings"]["guide_far"] = keep


## The chunks that cover what the screen shows of the ground (no margin).
func _on_screen(scr: Control) -> Array:
	var area := Vector2(scr.size.x, scr.size.y - scr.BAR)
	var cell: float = scr._cell()
	var centre: Vector2 = Vector2(scr.sb.heir) + scr.cam
	return TileView.wanted(centre, area * 0.5 / cell + Vector2(1, 1), 0)


func test_landing_fill() -> void:
	var d := _dyn()
	var h := _screen(d)
	var scr: Control = h["scr"]
	await process_frame
	await process_frame
	scr.set_process(false)   # the screen is stepped by hand
	ok(int(scr.tile_view.fill_budget) > 0, "after the first view new chunks come a few a frame: %d" % int(scr.tile_view.fill_budget))
	# a jump that is not a set-down (a walk's step never jumps; this is the budget at work): the screen fills a few chunks a frame
	scr.sb.heir = Vector2i(2400, -2400)
	scr._sync_tiles()
	var missing := _on_screen(scr).filter(func(c): return not scr.tile_view.layers.has(c))
	ok(not missing.is_empty(), "a jump not told as a set-down still fills by the budget (%d chunks left)" % missing.size())
	# a set-down (a flight, a coach): the whole screen is drawn on its first frame there
	var before: int = scr.sb.landed
	GameTravel.set_down(scr.sb, Vector2i(3360, -3360), "")
	ok(scr.sb.landed == before + 1, "a set-down is counted")
	scr.sb.creatures.clear()
	scr._sync_tiles()
	missing = _on_screen(scr).filter(func(c): return not scr.tile_view.layers.has(c))
	ok(missing.is_empty(), "after a set-down every chunk on screen is filled at once (%d missing)" % missing.size())
	var on := _on_screen(scr).size()
	ok(on > int(scr.tile_view.fill_budget), "(more chunks than the budget: %d)" % on)
	# the next frame is back on the budget: walking on fills a few a frame
	scr.sb.heir += Vector2i(200, 0)
	scr._sync_tiles()
	missing = _on_screen(scr).filter(func(c): return not scr.tile_view.layers.has(c))
	ok(not missing.is_empty(), "the frames after it keep to the budget")
	scr.queue_free()
	h["app"].queue_free()
	await process_frame


func test_fight_layout() -> void:
	for s in [0.75, 1.0, 1.25]:
		root.content_scale_factor = s
		var d := _dyn()
		var h := _screen(d, Vector2(1280, 720) / s)
		var scr: Control = h["scr"]
		await process_frame
		await process_frame
		var tip0 := scr.get_node_or_null("TutorialTip") as Control
		ok(tip0 != null and tip0.visible, "at %d%%: a first heir has the guided start's tip up" % int(s * 100))
		scr.sb.creatures.clear()
		var p: Vector2 = scr.sb.heir_point()
		var a := GameBehaviour.new_agent(901, "goblin", p.x + 0.5, p.y)
		a["mode"] = "chase"
		scr.sb.creatures.append(a)
		scr.sb._contact()
		for i in 4:
			await process_frame
		ok(scr._fight != null, "at %d%%: a fight over the map" % int(s * 100))
		if scr._fight == null:
			continue
		var title: Label = scr._fight.title_label
		var tr := title.get_global_rect()
		ok(tr.position.y >= scr.global_position.y + scr.BAR - 0.5, "at %d%%: the fight's title is under the map's bar (%.1f)" % [int(s * 100), tr.position.y])
		var bar: HBoxContainer = null
		for c in scr.get_children():
			if c is HBoxContainer and bar == null:
				bar = c
		var hit := ""
		for c in bar.get_children():
			if c is Control and (c as Control).visible and (c as Control).get_global_rect().intersects(tr):
				hit = str(c.name)
		ok(hit == "", "at %d%%: the title overlaps none of the bar's icons (%s)" % [int(s * 100), hit])
		var tip := scr.get_node_or_null("TutorialTip") as Control
		ok(tip == null or not tip.visible or not tip.get_global_rect().intersects(tr), "at %d%%: the guided start's tip does not cover the title" % int(s * 100))
		var shows := ""
		for c in scr.get_children():
			if c is Control and c.has_meta("pane") and (c as Control).visible and (c as Control).get_global_rect().intersects(tr):
				shows = str(c.name)
		ok(shows == "", "at %d%%: no pane shows through the title (%s)" % [int(s * 100), shows])
		ok(tr.size.x > 40.0, "at %d%%: and has room to be read (%.0f px)" % [int(s * 100), tr.size.x])
		for e in d.battle.enemies:
			e["hp"] = 0
		d.battle.result = "victory"
		d.finish_battle()
		scr._fight.app.show_state()
		await process_frame
		var back := scr.get_node_or_null("TutorialTip") as Control
		ok(scr._fight == null and (back == null or back.visible), "at %d%%: after the fight the tip is back" % int(s * 100))
		ok(scr.get_children().filter(func(c): return c.has_meta("pane_hud") and not (c as Control).visible).is_empty(), "and so are the panes")
		scr.queue_free()
		h["app"].queue_free()
		await process_frame
	root.content_scale_factor = 1.0
