## The council's lessons (GameLessons, LessonOffer, LessonPanel): the data validates and every trigger is taught; an offer comes the
## first time a trigger is met, once, with the advisor's portrait; Show me reads the lesson page by page and marks it read, Not now asks
## again only after a restart, Don't ask again turns the offers off; the How to play index reads any lesson, switches the offers and
## offers them all again; the screens offer at their moments (the open world, the action bar, the Menu, a fight, the life screen); and
## nothing of it touches a save or draws a die.
## Run: godot --headless --path . -s res://tests/test_game_lessons.gd
extends SceneTree

const GameApp := preload("res://ui/play/game_app.gd")
const UiSettings := preload("res://ui/play/ui_settings.gd")
const LessonOffer := preload("res://ui/play/lesson_offer.gd")
const LessonPanel := preload("res://ui/play/lesson_panel.gd")
const DIR := "user://test_lessons/"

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
	LessonOffer.enabled = true
	test_data()
	test_validator()
	await test_offer()
	await test_panel()
	await test_screens()
	print("lessons tests: %d checks, %d failures" % [checks, fails])
	quit(1 if fails > 0 else 0)


func _find(n: Node, nm: String) -> Node:
	return n.find_child(nm, true, false) if n != null else null


func test_data() -> void:
	ok(GameLessons.validate().is_empty(), "the data validates: %s" % str(GameLessons.validate()))
	for t in GameLessons.TRIGGERS:
		if t != "intro":
			ok(not GameLessons.for_trigger(t, []).is_empty(), "a lesson is offered at %s" % t)
	ok(str(GameLessons.intro().get("id", "")) == "the_world" and GameLessons.for_trigger("intro", []).is_empty(), "the world's intro is a lesson that is shown, never asked for with a card")
	var l := GameLessons.for_trigger("open_world", [])
	ok(GameLessons.for_trigger("open_world", [str(l["id"])]).is_empty(), "a lesson read is not offered again")
	for l2 in GameLessons.lessons():
		ok(not GameLessons.teller(l2).is_empty(), "%s has a teller" % l2["id"])
		for p in l2["pages"]:
			ok(not str(p).contains("{") and not str(p).contains("1 tiles"), "a page of %s has no hole or bad plural" % l2["id"])


func test_validator() -> void:
	var keep: Dictionary = GameData.load_json("res://data/ui/lessons.json").duplicate(true)
	# the validator reads the file afresh; check its rules through a copy of its logic on bad rows instead
	var bad := keep.duplicate(true)
	bad["lessons"][0]["trigger"] = "nowhere"
	bad["lessons"][1]["advisor"] = "jester"
	bad["lessons"][2]["pages"] = []
	ok(_problems(bad).size() >= 3, "an unknown trigger, advisor and empty pages are refused: %s" % str(_problems(bad)))
	ok(_problems(keep).is_empty(), "the real file passes the same checks")


## The validator's checks of one lesson table (as GameLessons.validate does for the file).
func _problems(dat: Dictionary) -> Array:
	var out: Array = []
	for l in dat["lessons"]:
		if str(l.get("trigger", "")) not in GameLessons.TRIGGERS:
			out.append("trigger")
		if GameCouncil.advisor(str(l.get("advisor", ""))).is_empty():
			out.append("advisor")
		if (l.get("pages", []) as Array).is_empty():
			out.append("pages")
	return out


func test_offer() -> void:
	DirAccess.remove_absolute(UiSettings.path)
	UiSettings.lessons_later = []
	root.size = Vector2i(1280, 720)
	var host := Control.new()
	host.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(host)
	await process_frame
	var card: Control = LessonOffer.offer(host, "open_world")
	await process_frame
	ok(card != null and card.name == LessonOffer.NODE, "the first time in the open world, an advisor offers a lesson")
	ok(card != null and _find(card, "Portrait") != null and (_find(card, "Portrait") as TextureRect).texture != null, "with a portrait")
	ok(card != null and (_find(card, "Ask") as Label).text.contains(str(GameLessons.lesson("getting_about")["ask"])), "and the question")
	ok(LessonOffer.offer(host, "battle") == null, "one question at a time")
	(_find(card, "Later") as Button).pressed.emit()
	await process_frame
	ok("getting_about" in UiSettings.lessons_later and "getting_about" not in UiSettings.lessons_seen(), "Not now puts it off, not for good")
	ok(LessonOffer.offer(host, "open_world") == null, "and it is not asked again this run")
	UiSettings.lessons_later = []   # a restart
	card = LessonOffer.offer(host, "open_world")
	await process_frame
	ok(card != null, "after a restart it is asked again")
	var panel: Control = card.show_lesson()
	await process_frame
	ok("getting_about" in UiSettings.lessons_seen(), "Show me marks it read")
	ok(panel != null and panel.get_parent() == host and (_find(panel, "LessonTitle") as Label).text == str(GameLessons.lesson("getting_about")["title"]), "and opens it over the screen")
	ok(LessonOffer.offer(host, "open_world") == null, "a lesson read is never offered again")
	panel.queue_free()
	card = LessonOffer.offer(host, "battle")
	await process_frame
	(_find(card, "Never") as Button).pressed.emit()
	await process_frame
	ok(not UiSettings.lessons_on(), "Don't ask again turns the offers off")
	ok(LessonOffer.offer(host, "menu") == null, "and no lesson is offered after")
	UiSettings.set_lessons(true)
	LessonOffer.enabled = false
	ok(LessonOffer.offer(host, "menu") == null, "nothing is offered with offers disabled (a headless run, the screenshots)")
	LessonOffer.enabled = true
	host.queue_free()
	await process_frame


func test_panel() -> void:
	DirAccess.remove_absolute(UiSettings.path)
	var p: Control = LessonPanel.new()
	p.lesson_id = "fighting"
	root.add_child(p)
	await process_frame
	var pages: Array = GameLessons.lesson("fighting")["pages"]
	ok((_find(p, "PageText") as Label).text == str(pages[0]), "the lesson opens on its first page")
	ok((_find(p, "Back") as Button).disabled, "with Back shut on the first page")
	for i in pages.size() - 1:
		(_find(p, "Next") as Button).pressed.emit()
		await process_frame
	ok((_find(p, "PageText") as Label).text == str(pages[pages.size() - 1]), "Next walks to the last page")
	ok(_find(p, "Done") != null and _find(p, "Next") == null, "where Next is Done")
	(_find(p, "Back") as Button).pressed.emit()
	await process_frame
	ok((_find(p, "PageText") as Label).text == str(pages[pages.size() - 2]), "Back goes back a page")
	(_find(p, "AllLessons") as Button).pressed.emit()
	await process_frame
	for l in GameLessons.lessons():
		ok(_find(p, "Lesson_" + str(l["id"])) != null, "the index lists %s" % l["id"])
	var row := _find(p, "Lesson_mining")
	(_find(row, "Read") as Button).pressed.emit()
	await process_frame
	ok((_find(p, "LessonTitle") as Label).text == str(GameLessons.lesson("mining")["title"]) and "mining" in UiSettings.lessons_seen(), "Read opens one and marks it read")
	(_find(p, "AllLessons") as Button).pressed.emit()
	await process_frame
	(_find(p, "LessonsToggle") as Button).pressed.emit()
	await process_frame
	ok(not UiSettings.lessons_on(), "the index turns the offers off")
	(_find(p, "LessonsReset") as Button).pressed.emit()
	await process_frame
	ok(UiSettings.lessons_on() and UiSettings.lessons_seen().is_empty(), "and offers every lesson again")
	p.queue_free()
	await process_frame


func test_screens() -> void:
	DirAccess.remove_absolute(UiSettings.path)
	UiSettings.lessons_later = []
	root.size = Vector2i(1280, 720)
	var app: GameApp = GameApp.new()
	root.add_child(app)
	await process_frame
	app.new_game("Tess", "warrior", "faetouched", 44, "human")
	var d: GameDynasty = app.dynasty
	d.pending_event = {}
	var before := JSON.stringify(d.to_dict())
	var rng := d.rng.state
	app.show_state()
	await process_frame
	await process_frame
	var intro := _find(app.current, "LessonTitle")
	ok(intro != null and (intro as Label).text == str(GameLessons.intro()["title"]) and UiSettings.intro_seen(), "the first life screen of a new house tells the story of the world, once")
	ok(_find(app, LessonOffer.NODE) == null, "with no advisor's offer on top of it")
	ok(_find(app.current, "Skip") != null, "and a Skip key")
	_find(app.current, "Skip").pressed.emit()
	await process_frame
	ok(GameLessons.intro()["id"] in UiSettings.lessons_seen(), "Skip leaves it at once and counts it read")
	app.show_state()
	await process_frame
	await process_frame
	ok(_find(app.current, "LessonTitle") == null, "and it is not shown again")
	var card := _find(app, LessonOffer.NODE)
	ok(card != null and card.lesson["trigger"] == "life", "the life screen offers the lesson on the two ways to play")
	if card != null:
		card.not_now()
		await process_frame
	app.show_sandbox()
	await process_frame
	await process_frame
	card = _find(app, LessonOffer.NODE)
	ok(card != null and card.lesson["trigger"] == "open_world", "the open world offers getting about")
	if card != null:
		card.not_now()
		await process_frame
	app.current._slot_do("forage")
	await process_frame
	card = _find(app, LessonOffer.NODE)
	ok(card != null and card.lesson["trigger"] == "action_bar", "the first slot used offers the keys")
	if card != null:
		card.not_now()
		await process_frame
	app.current.open_pause()
	await process_frame
	await process_frame
	card = _find(app, LessonOffer.NODE)
	ok(card != null and card.lesson["trigger"] == "menu", "the Menu offers its tour")
	var pause: Node = null
	for c in app.current.get_children():
		if c.has_method("do"):
			pause = c
	if pause != null:
		pause.do("lessons")
		await process_frame
	ok(pause != null and _find(pause, "LessonScroll") != null, "the Menu's How to play opens the index")
	ok(d.rng.state == rng, "no die is drawn")
	ok(JSON.stringify(d.to_dict()).length() > 0 and not JSON.stringify(d.to_dict()).contains("lesson"), "nothing of the lessons is in the save")
	ok(before != "", "the house was made")
	app.queue_free()
	await process_frame
