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
const DeathPanel := preload("res://ui/play/death_panel.gd")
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
	await test_waits_and_clears()
	await test_battle()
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
			ok(not GameText.fill_keys(str(p)).contains("{") and not str(p).contains("1 tiles"), "a page of %s has no hole or bad plural (its {key_<action>} filled)" % l2["id"])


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
	ok((_find(p, "PageText") as Label).text == GameText.fill_keys(str(pages[0])), "the lesson opens on its first page")
	ok((_find(p, "Back") as Button).disabled, "with Back shut on the first page")
	for i in pages.size() - 1:
		(_find(p, "Next") as Button).pressed.emit()
		await process_frame
	ok((_find(p, "PageText") as Label).text == GameText.fill_keys(str(pages[pages.size() - 1])), "Next walks to the last page")
	ok(_find(p, "Done") != null and _find(p, "Next") == null, "where Next is Done")
	(_find(p, "Back") as Button).pressed.emit()
	await process_frame
	ok((_find(p, "PageText") as Label).text == GameText.fill_keys(str(pages[pages.size() - 2])), "Back goes back a page")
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


## What of a control shows: its rect cut by every ancestor that clips its contents.
func _shown(c: Control) -> Rect2:
	var r := c.get_global_rect()
	var n := c.get_parent()
	while n != null:
		if n is Control and (n as Control).clip_contents:
			r = r.intersection((n as Control).get_global_rect())
		n = n.get_parent()
	return r


## The visible, enabled buttons (not the card's own) that the card overlaps.
func _covered(app: Node, card: Control) -> Array:
	var out: Array = []
	for b in app.find_children("*", "Button", true, false):
		var btn := b as Button
		if card.is_ancestor_of(btn) or btn.disabled or not btn.is_visible_in_tree():
			continue
		var r := _shown(btn)
		if r.has_area() and r.intersects(card.get_global_rect()):
			out.append(btn.text if btn.text != "" else str(btn.name))
	return out


## An offer waits while the intro, the pause screen or another panel that waits for an answer is up, never covers a button (at 1280x720,
## at UI scale 1.25 and on a phone), and an open-world offer is dropped, unanswered, when the player leaves the open world.
func test_waits_and_clears() -> void:
	for cfg in [[Vector2i(1280, 720), 1.0, false], [Vector2i(1280, 720), 1.25, false], [Vector2i(844, 390), 1.0, true]]:
		DirAccess.remove_absolute(UiSettings.path)
		UiSettings.lessons_later = []
		UiSettings.force_mobile = 1 if cfg[2] else 0
		UiSettings.force_touch = 1 if cfg[2] else 0
		root.size = cfg[0]
		var app: GameApp = GameApp.new()
		root.add_child(app)
		await process_frame
		app.set_ui_scale(cfg[1])
		await process_frame
		var tag := "%s %d%%" % [str(cfg[0]), int(round(cfg[1] * 100.0))]
		app.new_game("Tess", "warrior", "faetouched", 44, "human")
		app.dynasty.pending_event = {}
		app.show_state()
		await process_frame
		await process_frame
		ok(_find(app.current, "LessonTitle") != null, "%s: the intro is up" % tag)
		var card: Control = LessonOffer.offer(app.current, "board")
		await process_frame
		card._place()
		ok(card != null and not card.showing, "%s: no offer shows while the intro is up" % tag)
		_find(app.current, "Skip").pressed.emit()
		await process_frame
		card._place()
		ok(card.showing and _covered(app, card).is_empty(), "%s: with the intro gone it shows, over no button %s" % [tag, str(_covered(app, card))])
		card.not_now()
		await process_frame
		app.show_sandbox()
		await process_frame
		await process_frame
		card = _find(app, LessonOffer.NODE)
		ok(card != null and card.lesson["trigger"] == "open_world", "%s: the open world offers getting about" % tag)
		if card == null:
			app.queue_free()
			await process_frame
			continue
		card._place()
		ok(card.showing and _covered(app, card).is_empty(), "%s: the open world's offer covers no button %s" % [tag, str(_covered(app, card))])
		var pause: Control = app.current.open_pause()
		await process_frame
		card._place()
		ok(not card.showing, "%s: the pause screen hides the offer" % tag)
		pause.queue_free()
		await process_frame
		await process_frame
		card._place()
		ok(card.showing and _covered(app, card).is_empty(), "%s: and it comes back when the pause screen closes" % tag)
		app.show_state()   # back to the life screen
		await process_frame
		await process_frame
		if is_instance_valid(card):
			card._place()
		await process_frame
		ok(not is_instance_valid(card) or card.is_queued_for_deletion(), "%s: leaving the open world drops its offer" % tag)
		ok("getting_about" not in UiSettings.lessons_seen() and "getting_about" not in UiSettings.lessons_later, "%s: unanswered, so it is asked again" % tag)
		var other := _find(app, LessonOffer.NODE)
		ok(other == null or other.lesson["trigger"] != "open_world", "%s: no open-world question on the life screen" % tag)
		app.queue_free()
		await process_frame
	UiSettings.force_mobile = 0
	UiSettings.force_touch = 0
	root.size = Vector2i(1280, 720)


## The battle lesson is offered when the first fight is over, not over the commands, and clear of every button; the lesson it opens over
## a fight is a dimmed overlay (never a pane), and an auto-battle waits behind it.
func test_battle() -> void:
	DirAccess.remove_absolute(UiSettings.path)
	UiSettings.lessons_later = []
	UiSettings.set_intro_seen(true)
	root.size = Vector2i(1280, 720)
	var app: GameApp = GameApp.new()
	root.add_child(app)
	await process_frame
	app.set_ui_scale(1.0)
	app.new_game("Tess", "warrior", "faetouched", 44, "human")
	var d: GameDynasty = app.dynasty
	d.pending_event = {}
	d.heir.level = 30
	for c in app.get_children():
		if c.name == LessonOffer.NODE:
			c.free()
	d.auto_battle = false
	d.start_hunt("hunt")
	app.show_state()
	await process_frame
	await process_frame
	var bv: Control = app.current
	var card := _find(app, LessonOffer.NODE)
	ok(card == null, "no lesson is offered while the commands are up")
	# auto-battle waits behind a lesson opened over the fight
	bv.set_auto(true)
	var c2: Control = LessonOffer.offer(bv, "battle")
	await process_frame
	var p: Control = c2.show_lesson()
	await process_frame
	ok(not p.has_meta("pane") and p.get_child(0) is ColorRect, "the lesson over a fight is a dimmed overlay")
	ok(bv._held(), "the fight knows a lesson is open over it")
	var at: int = d.battle.log.size()
	await create_timer(1.6).timeout
	ok(d.battle != null and d.battle.log.size() == at, "auto-battle waits while the lesson is open")
	p.queue_free()
	await create_timer(1.6).timeout
	ok(d.battle == null or d.battle.log.size() > at or bv.result_shown, "and goes on when it closes")
	# after the fight
	UiSettings.set_lessons(true)
	DirAccess.remove_absolute(UiSettings.path)
	UiSettings.set_intro_seen(true)
	UiSettings.lessons_later = []
	if not bv.result_shown:
		bv.set_auto(false)
		for e in d.battle.enemies:
			e["hp"] = 0
		d.battle.result = "victory"
		bv._show_result()
	await process_frame
	await process_frame
	card = _find(app, LessonOffer.NODE)
	ok(card != null and card.lesson["trigger"] == "battle", "the first fight over, the council offers how a battle goes")
	if card != null:
		card._place()
		ok(card.showing and _covered(app, card).is_empty(), "clear of every button %s" % str(_covered(app, card)))
	app.queue_free()
	await process_frame
