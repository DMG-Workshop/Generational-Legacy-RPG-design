## The Realms screen (ui/play/realms_panel.gd, opened from the Chronicle's Creatures tab) and what it reads from GameRealms: the open
## realms with their time (`open_realms`, `shut_count`, `flow_line`), every kept creature with where it lives and at what pace
## (`where_line`), and a Send button for each other open realm that calls `move` and is shut, with `why_not` as text, when the
## creature cannot go. The screen's words are data (`SCREEN_TEXT`, checked with their blanks). A creature sent across by the screen
## lives at its realm's pace in the pens (GameRanch.on_years) and keeps its realm through a save. No dice of the dynasty's are drawn.
## Run: godot --headless --path . -s res://tests/test_game_realms_screen.gd
extends SceneTree

const RealmsPanel := preload("res://ui/play/realms_panel.gd")
const ChroniclePanel := preload("res://ui/play/chronicle_panel.gd")

var fails := 0
var checks := 0
var changes := 0


func ok(cond: bool, what: String) -> void:
	checks += 1
	if not cond:
		fails += 1
		print("FAIL: ", what)


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	GameData.load_all()
	test_data()
	test_reads()
	await test_panel_shut()
	await test_panel_send()
	await test_chronicle()
	print("realms screen tests: %d checks, %d failures" % [checks, fails])
	quit(1 if fails > 0 else 0)


func _dyn() -> GameDynasty:
	var d := GameDynasty.new_game(5, "Tess", "warrior", "faetouched", "human")
	d.pending_event = {}
	d.heir.gold = 100000
	d.house[GameHouse.RANCH] = 3
	return d


func _grown(d: GameDynasty, species: String, name: String) -> Dictionary:
	var e := GameRoster.add(d, species, name)
	e["stage"] = "adult"
	e["age"] = GameRanch.adult_at(e) + 1.0
	e["mood"] = int(GameRanch.setting("mood_max"))
	return e


func _texts(n: Node) -> String:
	var out: Array = []
	for c in n.find_children("*", "Label", true, false):
		out.append((c as Label).text)
	for c in n.find_children("*", "Button", true, false):
		out.append((c as Button).text)
	return "\n".join(out)


func _open(d: GameDynasty, host: Node = null) -> Control:
	var p: Control = RealmsPanel.new()
	p.dynasty = d
	p.on_change = func(): changes += 1
	(host if host != null else root).add_child(p)
	return p


func test_data() -> void:
	ok(GameRealms.validate().is_empty(), "the realm data, with the screen's words, is sound: %s" % str(GameRealms.validate()))
	var t: Dictionary = GameRealms.data()["text"]
	for k in GameRealms.SCREEN_TEXT:
		ok(str(t.get(k, "")) != "", "the screen's text '%s' is in the data" % k)
	var keep := str(t["send"])
	t.erase("send")
	ok(GameRealms.validate().any(func(p): return str(p).contains("'send'")), "a screen text that is missing is caught")
	t["send"] = "Send it away"
	ok(GameRealms.validate().any(func(p): return str(p).contains("{realm}")), "a screen text that leaves out its blank is caught")
	t["send"] = keep
	ok(GameRealms.validate().is_empty(), "and mending it clears it")


func test_reads() -> void:
	var d := _dyn()
	ok(GameRealms.open_realms(d) == [GameRealms.home()], "a new house can keep its creatures only at home")
	ok(GameRealms.shut_count(d) == GameRealms.ids().size() - 1, "every other realm's gate is shut (%d)" % GameRealms.shut_count(d))
	ok(not GameRealms.in_play(d), "and the worlds are nothing to it yet")
	d.set_flag(GameRealms.gate_flag("verdant"))
	ok(GameRealms.open_realms(d) == [GameRealms.home(), "verdant"], "an open gate adds its realm, after home")
	ok(GameRealms.shut_count(d) == GameRealms.ids().size() - 2 and GameRealms.in_play(d), "one gate fewer is shut, and the worlds are in play")
	ok(GameRealms.flow_line("material") == GameRealms.text("flow_same"), "home's time runs as home's")
	ok(GameRealms.flow_line("verdant").contains("0.5") and GameRealms.flow_line("verdant") == GameRealms.text("flow_slow", {"years": "0.5"}), "the Verdant Court's runs slow, half a year for one: %s" % GameRealms.flow_line("verdant"))
	ok(GameRealms.flow_line("elemental") == GameRealms.text("flow_fast", {"years": "1.5"}), "the Elemental Planes' runs fast")
	ok(GameRealms.years_text(0.25) == "0.25" and GameRealms.years_text(2.0) == "2", "years are written plainly")
	ok(GameRealms.span(1.0) == "1 year" and GameRealms.span(0.5) == "0.5 years" and GameRealms.span(2.0) == "2 years", "a span of one year is one year, any other is years")
	var e := {"species": "wolf", "in_realm": "void"}
	ok(GameRealms.where_line(e) == GameRealms.text("lives_pace", {"realm": GameRealms.name_of("void"), "years": "0.25"}), "a creature in the Void lives at its pace: %s" % GameRealms.where_line(e))
	ok(GameRealms.where_line({"species": "wolf"}) == GameRealms.text("lives_in", {"realm": GameRealms.name_of("material")}), "one at home just lives there")
	var away := _dyn()
	away.roster.append({"id": 99, "name": "Gone", "species": "wolf", "in_realm": "hollow"})
	ok(GameRealms.in_play(away), "a creature living away puts the worlds in play even with every gate shut")


## A house with no gate open: every creature is at home, nothing can be sent, and the screen says why.
func test_panel_shut() -> void:
	var d := _dyn()
	var wolf := _grown(d, "wolf", "Ash")
	var drake := _grown(d, "drake", "Ember")
	var state := d.rng.state
	var p := _open(d)
	await process_frame
	ok(p.has_meta("back_close") and p.has_meta("modal"), "the screen closes by Back and is modal")
	var all := _texts(p)
	ok(all.contains(GameRealms.text("no_way")), "with no gate open it says every creature stays at home")
	ok(p.find_child("Realm_material", true, false) != null and p.find_child("Realm_verdant", true, false) == null, "only home is listed among the realms")
	ok(all.contains(GameRealms.text("lives_in", {"realm": GameRealms.name_of("material")})), "each creature is shown living at home")
	ok(all.contains(GameRealms.text("of_line", {"of": GameRealms.describe(drake)})), "a drake is shown to be of the Dragon Isles")
	ok(p.find_children("Send_*", "Button", true, false).is_empty(), "and there is nowhere to send one")
	ok(p.find_children("*", "Button", true, false).all(func(b): return (b as Button).tooltip_text == ""), "no button hides a reason in a tooltip")
	ok(d.rng.state == state and not wolf.has("in_realm"), "drawing the screen drew no dice and moved nothing")
	p.queue_free()
	await process_frame


## A gate is open: the creature is sent by its button, the dynasty records it, the screen redraws with the realm's pace and the years
## left to settle, an egg's button is shut with the reason as text, and the pens then live at the realm's time.
func test_panel_send() -> void:
	var d := _dyn()
	var wolf := _grown(d, "wolf", "Ash")
	var egg := GameRoster.add(d, "drake", "Shell")
	ok(str(egg["stage"]) == "egg", "(the drake comes as an egg)")
	d.set_flag(GameRealms.gate_flag("verdant"))
	var state := d.rng.state
	changes = 0
	var p := _open(d)
	await process_frame
	var realm_box := p.find_child("Realm_verdant", true, false)
	ok(realm_box != null, "the open realm is listed")
	if realm_box != null:
		var flow := realm_box.find_child("Flow", true, false) as Label
		ok(flow != null and flow.text == GameRealms.flow_line("verdant"), "with how its time runs against home's")
		ok(_texts(realm_box).contains(GameRealms.text("realm_settle", {"span": "2 years"})), "and the years a stranger needs to settle there")
	ok(_texts(p).contains(GameRealms.text("shut_many", {"n": GameText.num(GameRealms.ids().size() - 2)})), "the gates still shut are counted")
	var wid := int(wolf["id"])
	var send := p.find_child("Send_%d_verdant" % wid, true, false) as Button
	ok(send != null and not send.disabled, "the wolf has an open Send to the Verdant Court")
	ok(p.find_child("Send_%d_material" % wid, true, false) == null, "and none to where it already lives")
	var egg_send := p.find_child("Send_%d_verdant" % int(egg["id"]), true, false) as Button
	ok(egg_send != null and egg_send.disabled, "the egg's Send is shut")
	var egg_box := p.find_child("Creature%d" % int(egg["id"]), true, false)
	ok(egg_box != null and (egg_box.find_child("Why", true, false) as Label).text == GameRealms.why_not(d, int(egg["id"]), "verdant"), "with why_not's reason as text under it")
	send.pressed.emit()
	await process_frame
	ok(str(wolf.get("in_realm", "")) == "verdant", "pressing Send takes the wolf to the Verdant Court")
	ok(not GameRealms.settled(wolf) and GameRealms.adapt_left(wolf) == 2.0, "where it is not yet settled")
	ok(changes == 1, "and tells the screen behind")
	ok(d.journal.back() == GameRealms.text("moved_unsettled", {"name": "Ash", "realm": GameRealms.name_of("verdant"), "years": "2"}), "the journal tells the move: %s" % str(d.journal.back()))
	var said := p.find_child("RealmsSaid", true, false) as Label
	ok(said != null and said.text == d.journal.back(), "the screen says what the move told")
	var box := p.find_child("Creature%d" % wid, true, false)
	ok(box != null and (box.find_child("Where", true, false) as Label).text.begins_with(GameRealms.where_line(wolf)), "the wolf now shows where it lives, at the realm's pace")
	ok(box != null and box.find_child("Unsettled", true, false) != null, "and the years before it settles")
	var back := p.find_child("Send_%d_material" % wid, true, false) as Button
	ok(back != null and not back.disabled, "it can be sent home again")
	ok(p.find_child("Send_%d_verdant" % wid, true, false) == null, "but not to where it is")
	ok(d.rng.state == state, "no die of the dynasty's was drawn")
	# the pens now live at the realm's time
	var age := float(wolf["age"])
	GameRanch.on_years(d, 2.0, [])
	ok(is_equal_approx(float(wolf["age"]) - age, 2.0 * GameRealms.flow(wolf)), "two years at home age it by the Verdant Court's one (%.2f)" % (float(wolf["age"]) - age))
	ok(GameRealms.adapt_left(wolf) == 1.0, "and it has spent one of its years settling")
	p._build()
	await process_frame
	ok(_texts(p).contains(GameRealms.text("loses", {"span": "1 year"})), "the screen warns that sending it on loses the year it has settled")
	# a save keeps it there
	var again := GameDynasty.from_dict(JSON.parse_string(JSON.stringify(d.to_dict())))
	ok(str(GameRanch.find(again, wid).get("in_realm", "")) == "verdant", "a save keeps the wolf in the Verdant Court")
	# home again
	(p.find_child("Send_%d_material" % wid, true, false) as Button).pressed.emit()
	await process_frame
	ok(not wolf.has("in_realm") and changes == 2, "Send home brings it back to the Material Realm")
	p.queue_free()
	await process_frame
	# a screen outside a life only closes
	var dead := _dyn()
	dead.state = "succession"
	var q := _open(dead)
	await process_frame
	ok(q.find_children("Send_*", "Button", true, false).is_empty(), "outside a life the screen sends nothing")
	q.queue_free()
	await process_frame


## The Chronicle's Creatures tab: no Realms button while the worlds mean nothing to the house (the tab is as it was), one that opens
## the screen over the Chronicle once a gate is open; a creature sent across from there shows where it lives in the tab.
func test_chronicle() -> void:
	var d := _dyn()
	var wolf := _grown(d, "wolf", "Ash")
	var host := Control.new()
	root.add_child(host)
	var c: Control = ChroniclePanel.new()
	c.dynasty = d
	var told := [0]
	c.on_change = func(): told[0] += 1
	host.add_child(c)
	await process_frame
	ok(c.find_child("Realms", true, false) == null, "with every gate shut the Creatures tab has no Realms button")
	ok(c._creatures_box.find_child("LivesIn", true, false) == null, "nor a realm line for a creature at home")
	d.set_flag(GameRealms.gate_flag("verdant"))
	c._fill_creatures()
	await process_frame
	var b := c.find_child("Realms", true, false) as Button
	ok(b != null and b.text == GameRealms.text("panel_button"), "an open gate gives the tab its Realms button")
	b.pressed.emit()
	await process_frame
	var panels := host.get_children().filter(func(n): return n.get_script() == RealmsPanel)
	ok(panels.size() == 1, "and it opens the Realms screen over the Chronicle")
	if panels.size() == 1:
		var p: Control = panels[0]
		(p.find_child("Send_%d_verdant" % int(wolf["id"]), true, false) as Button).pressed.emit()
		await process_frame
		ok(str(wolf.get("in_realm", "")) == "verdant", "sending from there moves the creature")
		ok(told[0] == 1, "and tells the screen behind the Chronicle")
		var line := c._creatures_box.find_child("LivesIn", true, false) as Label
		ok(line != null and line.text == GameRealms.where_line(wolf), "the Creatures tab now says where it lives and at what pace")
		p.queue_free()
	# a house with a creature away but no gate (an old save) still sees where it is
	var e := _dyn()
	var w2 := _grown(e, "wolf", "Fen")
	w2["in_realm"] = "hollow"
	var c2: Control = ChroniclePanel.new()
	c2.dynasty = e
	host.add_child(c2)
	await process_frame
	ok(c2.find_child("Realms", true, false) != null, "a creature living away gives the tab its Realms button even with no gate open")
	var p2: Control = RealmsPanel.new()
	p2.dynasty = e
	host.add_child(p2)
	await process_frame
	var home_send := p2.find_child("Send_%d_material" % int(w2["id"]), true, false) as Button
	ok(home_send != null and home_send.disabled and _texts(p2).contains(GameRealms.text("gate_shut", {"realm": GameRealms.name_of("hollow")})), "but it cannot come home through a shut gate, and the screen says so")
	host.queue_free()
	await process_frame
