## The council of advisors (roadmap item 130): which counsel applies, from the dynasty alone; dismissing it (in settings.cfg only);
## each advisor's best advice and idle words; a stepped-down heir taking the seat their calling suits; the life screen's strip once the
## tutorial is done; the Advisors panel; and that nothing of it touches a save or the autopilot.
## Run: godot --headless --path . -s res://tests/test_game_council.gd
extends SceneTree

const GameApp := preload("res://ui/play/game_app.gd")
const UiSettings := preload("res://ui/play/ui_settings.gd")
const CouncilPanel := preload("res://ui/play/council_panel.gd")
const DIR := "user://test_council/"

var checks := 0
var fails := 0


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
	GameDynasty.save_path = DIR + "save.json"
	UiSettings.path = DIR + "settings.cfg"
	DirAccess.remove_absolute(UiSettings.path)
	ok(GameCouncil.validate().is_empty(), "the data validates: %s" % str(GameCouncil.validate()))
	test_counsel()
	test_dismiss()
	test_advice()
	test_seat()
	test_untouched()
	await test_screens()
	print("council tests: %d checks, %d failures" % [checks, fails])
	quit(1 if fails > 0 else 0)


func _house(seed_value: int = 41) -> GameDynasty:
	var d := GameDynasty.new_game(seed_value, "Tess", "warrior", "faetouched", "human")
	d.pending_event = {}
	return d


func test_counsel() -> void:
	var d := _house()
	d.heir.hp = 1
	var c := GameCouncil.current(d)
	ok(str(c.get("id", "")) == "heal_first" and str(c["advisor"]) == "marshal", "a wounded heir hears the Marshal first: %s" % str(c))
	ok(str(c["line"]).contains("Sir Edric") and str(c["line"]).contains("Tess"), "with the advisor's name and the heir's: %s" % c["line"])
	d.heir.full_heal()
	d.heir.age = d.heir.family_min_age()
	ok(str(GameCouncil.current(d).get("id", "")) == "take_a_mate", "an heir of age hears the Keeper about a match")
	d.found_family(0)
	d.heir.gold = 500
	ok(str(GameCouncil.current(d).get("id", "")) == "idle_gold", "gold idle with no house: the Steward")
	d.house = {"hall": 1}
	ok(str(GameCouncil.current(d).get("id", "")) != "idle_gold", "and no more once the house is built")
	GameDebts.borrow(d, 100)
	d.bloodline["debt"]["due"] = int(d.world.year) - 1
	ok(str(GameCouncil.current(d).get("id", "")) == "debt_overdue", "an overdue debt")
	d.bloodline.erase("debt")
	d.saga["nemesis"] = {"creature": "wolf", "name": "Wolf the Grim", "since": 1, "wins": 0}
	var n := GameCouncil.current(d)
	ok(str(n.get("id", "")) == "nemesis_waits" and str(n["text"]).contains("Wolf the Grim"), "the nemesis is named: %s" % str(n.get("text", "")))
	d.state = "succession"
	ok(GameCouncil.current(d).is_empty(), "the council is silent in mourning")


func test_dismiss() -> void:
	var d := _house()
	d.heir.hp = 1
	ok(UiSettings.council_on(), "the council speaks by default")
	UiSettings.council_dismiss("heal_first")
	ok("heal_first" in UiSettings.council_seen(), "a dismissed counsel is remembered in the settings")
	ok(str(GameCouncil.current(d, UiSettings.council_seen()).get("id", "")) != "heal_first", "and not repeated")
	UiSettings.council_reset()
	ok(UiSettings.council_seen().is_empty(), "until the player asks to hear it again")
	UiSettings.set_council(false)
	ok(not UiSettings.council_on(), "the council can be switched off")
	UiSettings.set_council(true)
	var cf := ConfigFile.new()
	cf.load(UiSettings.path)
	cf.set_value("ui", "council_seen", "garbage")
	cf.save(UiSettings.path)
	ok(UiSettings.council_seen().is_empty(), "a damaged list reads as nothing dismissed")


func test_advice() -> void:
	var d := _house()
	for a in GameCouncil.advisors():
		var v := GameCouncil.advice(d, str(a["id"]))
		ok(str(v["text"]) != "" and str(v["advisor"]) == str(a["id"]), "%s always has something to say" % a["id"])
	d.heir.hp = 1
	UiSettings.council_dismiss("heal_first")
	ok(str(GameCouncil.advice(d, "marshal")["id"]) == "heal_first", "asked, an advisor gives dismissed advice too")
	d.heir.gold = 0
	ok(str(GameCouncil.advice(d, "steward")["id"]) == "", "with nothing to say, the idle words")
	UiSettings.council_reset()


func test_seat() -> void:
	var d := _house(42)
	d.heir.age = d.heir.midlife_age()
	ok(GameCouncil.voice(d, "marshal")["name"] == "Sir Edric" and not GameCouncil.voice(d, "marshal")["seated"], "the Marshal is Sir Edric")
	GameLife.step_down(d)
	d.choose_heir(0)
	var v := GameCouncil.voice(d, "marshal")
	ok(bool(v["seated"]) and v["name"] == "Tess" and v["class"] == "warrior", "a warrior who stepped down sits as Marshal: %s" % str(v))
	ok(not GameCouncil.voice(d, "keeper")["seated"], "and no other seat")
	var back := GameDynasty.from_dict(JSON.parse_string(JSON.stringify(d.to_dict())))
	ok(bool(GameCouncil.voice(back, "marshal")["seated"]), "the seat holds after a save")
	d.saga.erase("advisor")
	ok(not GameCouncil.voice(d, "marshal")["seated"], "and is given back when the advisor dies")
	ok(GameCouncil.seat_of("mage") == "loremaster" and GameCouncil.seat_of("no_such") == "steward", "callings map to seats")


func test_untouched() -> void:
	var d := _house(43)
	d.heir.hp = 1
	var before := JSON.stringify(d.to_dict()) + str(d.rng.state)
	for a in GameCouncil.advisors():
		GameCouncil.advice(d, str(a["id"]))
	GameCouncil.current(d)
	ok(JSON.stringify(d.to_dict()) + str(d.rng.state) == before, "asking the council changes nothing and draws no die")


func _find(n: Node, name: String) -> Node:
	return n.find_child(name, true, false)


func test_screens() -> void:
	root.size = Vector2i(1280, 720)
	var app: GameApp = GameApp.new()
	root.add_child(app)
	await process_frame
	app.new_game("Tess", "warrior", "faetouched", 44, "human")
	var d: GameDynasty = app.dynasty
	d.pending_event = {}
	d.gen = 2   # past the first heir's tutorial
	d.heir.hp = 1
	app.show_state()
	await process_frame
	await process_frame
	var strip := _find(app.current, "CouncilTip")
	ok(strip != null and _find(app.current, "TutorialTip") == null, "once the tutorial is done, the council speaks on the life screen")
	ok(strip != null and (_find(strip, "TipText") as Label).text.contains("Sir Edric"), "the Marshal, by name")
	var got: Button = _find(strip, "SkipTips") if strip != null else null
	ok(got != null and got.text == GameCouncil.text("got_it"), "with a Got it button")
	if got != null:
		got.pressed.emit()
		await process_frame
	ok("heal_first" in UiSettings.council_seen(), "Got it dismisses it")
	var b: Button = null
	for c in app.current.find_children("*", "Button", true, false):
		if (c as Button).text == GameCouncil.text("button"):
			b = c
	ok(b != null, "the life screen has an Advisors button")
	if b != null:
		b.pressed.emit()
		await process_frame
	var p: Node = app.current.get_children().back()
	ok(p != null and p.get_script() == CouncilPanel, "it opens the Advisors panel")
	if p != null and p.get_script() == CouncilPanel:
		for a in GameCouncil.advisors():
			ok(_find(p, "Seat_" + str(a["id"])) != null, "%s has a seat on the panel" % a["id"])
		(_find(p, "CouncilToggle") as Button).pressed.emit()
		await process_frame
		ok(not UiSettings.council_on(), "the panel switches the council off")
		(_find(p, "CouncilReset") as Button).pressed.emit()
		await process_frame
		ok(UiSettings.council_seen().is_empty(), "and brings dismissed advice back")
		p.queue_free()
	await process_frame
	app.show_state()
	await process_frame
	ok(_find(app.current, "CouncilTip") == null, "switched off, the council keeps quiet")
	UiSettings.set_council(true)
	app.queue_free()
	await process_frame
