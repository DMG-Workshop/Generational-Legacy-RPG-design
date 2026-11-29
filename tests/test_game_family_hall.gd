## The family hall, the wedding and birth scenes, and heirs passed over (roadmap items 25-27). The hall reads the dynasty and
## changes nothing; a scene's choice works on traits already rolled, on its own keyed dice, so the dynasty's dice and the seeded
## flows are untouched; a rival exists only after the succession screen passes an heir over, so the autopilot never meets one;
## rivals are saved only when there are some and old or damaged saves load without them.
## Run: godot --headless --path . -s res://tests/test_game_family_hall.gd
extends SceneTree

const HallPanel := preload("res://ui/play/hall_panel.gd")
const ComparePanel := preload("res://ui/play/compare_panel.gd")
const FamilyScene := preload("res://ui/play/family_scene.gd")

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
	GameData.load_all()
	GameDynasty.save_path = "user://test_family_hall.json"
	ok(GameHall.validate().is_empty(), "the data validates: %s" % str(GameHall.validate()))
	test_wedding()
	test_child_scenes()
	test_traits_shown()
	test_hall_reads()
	test_compare()
	test_rivals()
	test_trouble()
	test_peace()
	test_save()
	test_autopilot_untouched()
	await test_panels()
	print("family hall tests: %d checks, %d failures" % [checks, fails])
	quit(1 if fails > 0 else 0)


## A house whose heir has married (mate 0) and has children.
func _family(seed_value: int = 11, gold: int = 1000) -> GameDynasty:
	var d := GameDynasty.new_game(seed_value, "Tess", "warrior", "faetouched", "human")
	d.pending_event = {}
	d.heir.age = maxf(d.heir.age, d.heir.family_min_age())
	d.heir.gold = gold
	d.found_family(0)
	return d


## A family where the first child holds both a hidden trait and a curse, so every choice has something to work on.
func _loaded(d: GameDynasty) -> GameHeir:
	var c: GameHeir = d.heir.children[0]
	c.traits = []
	c.dormant = []
	var blessing: String = GameData.traits_in(["blessing"])[0]
	var curse: String = GameData.traits_in(["curse"])[0]
	c.dormant.append(blessing)
	c.traits.append(curse)
	return c


func test_wedding() -> void:
	var d := _family()
	var opts := GameFamilyScenes.wedding_options(d)
	ok(opts.size() == 3, "the wedding offers its three ways")
	var feast_cost := GameFamilyScenes.wedding_cost(d, "feast")
	ok(feast_cost == maxi(int(GameHall.setting("feast_cost_min")), int(1000.0 * GameHall.setting("feast_cost_share"))), "the feast costs a share of the gold")
	ok(GameFamilyScenes.wedding_cost(d, "quiet") == 0, "the quiet vow is free")
	var rng_before := d.rng.state
	var gold := d.heir.gold
	var r := GameFamilyScenes.keep_wedding(d, "feast")
	ok(bool(r["ok"]) and d.heir.gold == gold - feast_cost, "keeping the feast takes its gold")
	ok(d.rng.state == rng_before, "the wedding rolls none of the dynasty's dice")
	ok(not bool(GameFamilyScenes.keep_wedding(d, "quiet")["ok"]), "a wedding is kept once")
	var poor := _family(12, 5)
	var cheap := GameFamilyScenes.wedding_options(poor)
	ok(str(cheap[0]["why_not"]) != "" and str(cheap[2]["why_not"]) == "", "a poor house cannot afford the feast but can have the quiet vow")
	ok(not bool(GameFamilyScenes.keep_wedding(poor, "feast")["ok"]) and poor.heir.gold == 5, "and the refused feast takes nothing")
	# the feast wakes a hidden trait for a child that has one, on keyed dice: the same house gets the same result
	var woke := 0
	for s in 40:
		var h := _family(100 + s, 1000)
		var c := _loaded(h)
		GameFamilyScenes.keep_wedding(h, "feast")
		if c.dormant.is_empty():
			woke += 1
			ok(c.traits.size() == 2, "a woken trait is now shown")
	ok(woke > 5 and woke < 35, "the feast wakes a trait for some children and not others (%d of 40)" % woke)
	var a := _family(7)
	var b := _family(7)
	_loaded(a)
	_loaded(b)
	GameFamilyScenes.keep_wedding(a, "feast")
	GameFamilyScenes.keep_wedding(b, "feast")
	ok(a.heir.children[0].traits == b.heir.children[0].traits, "the same house keeps the same wedding the same way")


func test_child_scenes() -> void:
	var d := _family()
	var c := _loaded(d)
	var ids: Array = GameFamilyScenes.child_options(c).map(func(o): return o["id"])
	ok("teach" in ids and "shelter" in ids and "grow" in ids, "a child with a hidden trait and a curse has all three choices")
	var plain: GameHeir = d.heir.children[d.heir.children.size() - 1]
	if plain != c:
		plain.traits = []
		plain.dormant = []
		var pids: Array = GameFamilyScenes.child_options(plain).map(func(o): return o["id"])
		ok(pids == ["grow"], "a child with nothing hidden and no curse can only be let grow")
	var rng_before := d.rng.state
	var woke := 0
	var calmed := 0
	for s in 60:
		var h := _family(200 + s)
		var k := _loaded(h)
		var before: Array = k.traits.duplicate()
		var r := GameFamilyScenes.choose_for_child(h, k, "teach")
		ok(bool(r["ok"]), "teach is allowed")
		if k.traits.size() > before.size():
			woke += 1
		var again := GameFamilyScenes.choose_for_child(h, k, "shelter")
		ok(not bool(again["ok"]), "a child has one moment")
		var h2 := _family(200 + s)
		var k2 := _loaded(h2)
		GameFamilyScenes.choose_for_child(h2, k2, "shelter")
		if k2.traits.is_empty():
			calmed += 1
			ok(GameData.traits_in(["curse"])[0] in k2.dormant, "a quieted curse is carried hidden")
	ok(woke > 15 and woke < 45, "teaching wakes a trait about half the time (%d of 60)" % woke)
	ok(calmed > 15 and calmed < 50, "sheltering quiets a curse more often than not (%d of 60)" % calmed)
	var grow := GameFamilyScenes.choose_for_child(d, d.heir.children[0], "grow")
	ok(bool(grow["ok"]) and d.rng.state == rng_before, "choosing rolls none of the dynasty's dice")
	ok(not bool(GameFamilyScenes.choose_for_child(d, GameHeir.new(), "grow")["ok"]), "a stranger's child is not the heir's to shape")


func test_traits_shown() -> void:
	var d := _family()
	var c := _loaded(d)
	var parent_trait: String = GameData.traits_in(["bloodline"])[0]
	d.heir.traits = [parent_trait]
	c.traits = [parent_trait]
	c.dormant = [GameData.traits_in(["blessing"])[0]]
	var rows := GameFamilyScenes.child_traits(d.heir, c)
	ok(rows.size() == 2, "a child's shown and hidden traits are all listed")
	ok(str(rows[0]["line"]).contains(d.heir.name), "a shown trait names the parent who carries it")
	ok(bool(rows[1]["hidden"]) and str(rows[1]["line"]).contains("new in the blood"), "a trait neither parent carries is new in the blood")


func test_hall_reads() -> void:
	var d := _family()
	d.heirlooms = [{"name": "Test Blade", "boss": "A Test", "gen": 1}]
	var before := JSON.stringify(d.to_dict())
	var p := GameHall.portraits(d)
	ok(p["heirs"].size() == 1 and bool(p["heirs"][0]["living"]), "the hall pictures the living heir")
	var w := GameHall.wall(d)
	ok(w.size() == 1 and str(w[0]["name"]) == "Test Blade", "the wall shows each heirloom")
	var t := GameHall.timeline(d)
	var kinds: Array = t.map(func(x): return x["kind"])
	ok("heir" in kinds and "married" in kinds and "children" in kinds and "living" in kinds, "the timeline tells the heir, the marriage, the children and a life under way")
	d._die("old age")
	d.choose_heir(0)
	var t2 := GameHall.timeline(d)
	ok(t2.map(func(x): return x["kind"]).has("died"), "a death is in the timeline")
	ok(int(t2[0]["gen"]) <= int(t2[t2.size() - 1]["gen"]), "the timeline runs oldest to newest")
	ok(GameHall.portraits(d)["heirs"].size() == 2, "the dead and the living both hang in the hall")
	var d2 := _family()
	d2.heirlooms = [{"name": "Test Blade", "boss": "A Test", "gen": 1}]
	GameHall.portraits(d2)
	GameHall.wall(d2)
	GameHall.timeline(d2)
	ok(JSON.stringify(d2.to_dict()) == before, "reading the hall changes nothing")
	var cap := GameHall.timeline(d)
	ok(cap.size() <= int(GameHall.setting("timeline_max")), "the timeline is capped")


func test_compare() -> void:
	var d := _family()
	d._die("old age")
	var cmp := GameHall.compare(d.candidates)
	ok(cmp["names"].size() == d.candidates.size(), "a column for each heir")
	var row_keys: Array = cmp["rows"].map(func(r): return r["key"])
	ok("str" in row_keys and "life" in row_keys and "fate" in row_keys and "traits" in row_keys, "the rows are the stats, lifespan, fate and traits")
	for r in cmp["rows"]:
		ok(r["values"].size() == cmp["names"].size() and r["best"].size() == cmp["names"].size(), "row %s has a cell for each heir" % r["key"])
	if d.candidates.size() >= 2:
		var a: GameHeir = d.candidates[0]
		var b: GameHeir = d.candidates[1]
		a.fate_value = 0.05
		b.fate_value = 0.30
		var fate: Dictionary = GameHall.compare([a, b])["rows"].filter(func(r): return r["key"] == "fate")[0]
		ok(fate["best"][0] == true and fate["best"][1] == false, "the lower fate value leads")
		var same: Dictionary = GameHall.compare([a, a])["rows"].filter(func(r): return r["key"] == "str")[0]
		ok(same["best"] == [false, false], "a tie marks no leader")
	ok(cmp["risk"].size() == d.candidates.size() and cmp["risk"].all(func(t): return t != ""), "each child shows how likely a grudge is")


func _succession(seed_value: int = 11) -> GameDynasty:
	var d := _family(seed_value)
	while d.heir.children.size() < 2:   # a larger family for the comparison
		d = _family(seed_value + 1000 + d.heir.children.size())
		seed_value += 1
	d._die("old age")
	return d


func test_rivals() -> void:
	var d := _succession()
	ok(d.state == "succession" and d.rivals.is_empty(), "a fresh succession has no rivals")
	var n := d.candidates.size()
	var lines := GameGrudges.note_passed_over(d, 0)
	ok(d.rivals.size() == mini(n - 1, int(GameHall.setting("rival_max"))), "every child not chosen is kept as a rival (at most the cap)")
	ok(lines.size() == d.rivals.size(), "each is told in the journal")
	var rng_before := d.rng.state
	GameGrudges.note_passed_over(d, 0)
	ok(d.rng.state == rng_before, "passing over rolls none of the dynasty's dice")
	d.rivals = []
	d.state = "succession"
	# a cousin or an adopted companion cannot resent it
	d.candidates[1].parent_names = ["(distant cousin of X)"]
	GameGrudges.note_passed_over(d, 0)
	ok(d.rivals.all(func(r): return r["name"] != d.candidates[1].full_name()), "a distant cousin is not a rival")
	ok(GameGrudges.note_passed_over(d, 99).is_empty(), "a bad index passes over no one")
	# a stronger sibling resents more than a weaker one
	var strong := _succession(31)
	var weak := _succession(31)
	for k in ["str", "mag", "agi", "vit"]:
		strong.candidates[0].training[k] = 0.0
	var gap_hi := GameGrudges.grudge_for(strong.candidates[0], GameHall.score(strong.candidates[0]) - 20.0)
	var gap_lo := GameGrudges.grudge_for(weak.candidates[0], GameHall.score(weak.candidates[0]) + 20.0)
	ok(gap_hi > gap_lo, "the more they outshone the heir chosen, the longer the grudge")
	ok(gap_lo == GameHall.setting("grudge_base") and gap_hi <= GameHall.setting("grudge_max"), "a grudge is at least the base and never above the cap")


func test_trouble() -> void:
	var d := _family(5, 5000)
	var none_before := d.rng.state
	var msgs: Array = []
	GameGrudges.on_years(d, 3.0, msgs)
	ok(msgs.is_empty() and d.rng.state == none_before, "a house with no rival meets no trouble and draws no dice")
	d.rivals = [{"name": "Edda Vale", "race_id": "human", "class_id": "warrior", "gen": d.gen, "grudge": 0.5}]
	d.heir.potions = 3
	var hits := 0
	var rng_before := d.rng.state
	var gold_before := d.heir.gold
	for y in range(100, 160):
		var m: Array = []
		GameGrudges.on_years(d, 1.0, m, float(y) + 0.5)
		hits += m.size()
	ok(hits > 10 and hits < 50, "a rival with a grudge of one half makes trouble in about half the years (%d of 60)" % hits)
	ok(d.rng.state == rng_before, "the trouble rolls none of the dynasty's dice")
	ok(d.heir.gold < gold_before or d.heir.potions < 3 or d.heir.hp < d.heir.max_hp(), "and it costs the heir something")
	ok(d.heir.hp >= 1, "trouble never kills")
	var a := _family(5, 5000)
	var b := _family(5, 5000)
	a.rivals = [{"name": "Edda Vale", "race_id": "human", "class_id": "warrior", "gen": a.gen, "grudge": 0.5}]
	b.rivals = a.rivals.duplicate(true)
	var ma: Array = []
	var mb: Array = []
	for y in range(100, 130):
		GameGrudges.on_years(a, 1.0, ma, float(y) + 0.5)
		GameGrudges.on_years(b, 1.0, mb, float(y) + 0.5)
	ok(ma == mb and not ma.is_empty(), "the same house meets the same trouble")
	# a grudge is let go after rival_gens generations
	a.gen += int(GameHall.setting("rival_gens"))
	var late: Array = []
	GameGrudges.on_years(a, 50.0, late, 400.0)
	ok(late.is_empty() and GameGrudges.active(a).is_empty(), "an old grudge is forgotten")
	# a poor heir with nothing to take is left alone
	var broke := _family(5, 0)
	broke.heir.potions = 0
	broke.heir.hp = 1
	broke.rivals = [{"name": "Edda Vale", "race_id": "human", "class_id": "warrior", "gen": broke.gen, "grudge": 0.5}]
	var mm: Array = []
	GameGrudges.on_years(broke, 40.0, mm, 300.0)
	ok(mm.is_empty(), "with nothing to take there is no trouble")


func test_peace() -> void:
	var d := _family(5, 1000)
	d.rivals = [{"name": "Edda Vale", "race_id": "human", "class_id": "warrior", "gen": d.gen, "grudge": 0.3}]
	var cost := GameGrudges.peace_cost(d)
	ok(cost >= int(GameHall.setting("peace_cost_min")), "peace costs at least the minimum")
	var r := GameGrudges.make_peace(d, 0)
	ok(bool(r["ok"]) and d.rivals.is_empty() and d.heir.gold == 1000 - cost, "paying makes peace and ends the grudge")
	d.rivals = [{"name": "Edda Vale", "race_id": "human", "class_id": "warrior", "gen": d.gen, "grudge": 0.3}]
	d.heir.gold = 1
	ok(not bool(GameGrudges.make_peace(d, 0)["ok"]) and d.rivals.size() == 1 and d.heir.gold == 1, "without the gold there is no peace")
	ok(GameGrudges.peace_error(d, 5) != "", "no such grudge")


func test_save() -> void:
	var d := _family()
	ok(not d.to_dict().has("rivals"), "a house with no rival saves no rivals key (old and new saves alike)")
	d.rivals = [{"name": "Edda Vale", "race_id": "human", "class_id": "warrior", "gen": 1, "grudge": 0.25}]
	var back := GameDynasty.from_dict(JSON.parse_string(JSON.stringify(d.to_dict())))
	ok(back.rivals.size() == 1 and back.rivals[0]["name"] == "Edda Vale" and is_equal_approx(float(back.rivals[0]["grudge"]), 0.25), "rivals survive a save and load")
	var old: Dictionary = JSON.parse_string(JSON.stringify(_family().to_dict()))
	ok(GameDynasty.from_dict(old).rivals.is_empty(), "an old save loads with no rivals")
	for bad in ["junk", 7, [1, 2], [{"name": 3}], [{"name": "A", "grudge": "x"}], [{"name": "A", "grudge": 99.0, "gen": -4}], {"a": 1}]:
		var dd: Dictionary = JSON.parse_string(JSON.stringify(_family().to_dict()))
		dd["rivals"] = bad
		var g := GameDynasty.from_dict(dd)
		ok(g.rivals.size() <= 1 and g.rivals.all(func(r): return float(r["grudge"]) <= GameHall.setting("grudge_max") and int(r["gen"]) >= 1), "a damaged rivals value (%s) loads safely" % str(bad))


func test_autopilot_untouched() -> void:
	# the autopilot never passes an heir over, so it never has a rival and plays as before
	var d := GameDynasty.new_game(3, "Bot", "warrior", "faetouched", "human")
	d.pending_event = {}
	var bot := GameBot.new()
	var guard := 0
	while d.gen < 4 and guard < 4000:
		guard += 1
		bot.step(d)
	ok(d.rivals.is_empty(), "the autopilot meets no rival in %d steps, %d generations" % [guard, d.gen])


func test_panels() -> void:
	var host := Control.new()
	root.add_child(host)
	var d := _family()
	d.heirlooms = [{"name": "Test Blade", "boss": "A Test", "gen": 1}]
	d.rivals = [{"name": "Edda Vale", "race_id": "human", "class_id": "warrior", "gen": d.gen, "grudge": 0.3}]
	var hall: Control = HallPanel.new()
	hall.dynasty = d
	host.add_child(hall)
	await process_frame
	ok(hall.find_child("Portraits", true, false) != null and hall.find_child("Wall", true, false) != null, "the hall draws portraits and a wall")
	ok(hall.find_child("HallScroll", true, false) is ScrollContainer, "the timeline scrolls")
	hall.queue_free()
	var scene: Control = FamilyScene.new()
	scene.dynasty = d
	var saved := [0]
	scene.on_change = func(): saved[0] += 1
	host.add_child(scene)
	await process_frame
	ok(scene.find_children("*", "Button", true, false).size() >= 3, "the wedding scene offers its choices")
	scene._keep_wedding("quiet")
	await process_frame
	ok(saved[0] == 1, "a choice is saved at once")
	for i in d.heir.children.size():
		scene._choose(d.heir.children[i], "grow")
		await process_frame
	ok(not is_instance_valid(scene) or scene.is_queued_for_deletion(), "the scene ends after the last child")
	var s := _succession()
	var cmp: Control = ComparePanel.new()
	cmp.dynasty = s
	host.add_child(cmp)
	await process_frame
	var grid := cmp.find_child("CompareGrid", true, false) as GridContainer
	ok(grid != null and grid.columns == s.candidates.size() + 1, "the comparison has a column for each heir")
	host.queue_free()
