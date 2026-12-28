## Walking costs time by distance (GameTravelTime's `walk`, GameSandbox.move and feed_clock, GameWalkTrip) and the world clock runs at
## ten minutes a year (balance.json clock_seconds_per_year 600). A tile walked by hand on the open world pays 0.05 days and the real-time
## clock counts only the day while the step lasts, so nothing is paid twice; a mount pays the walk's rate times its pace; a walk ordered
## from the map skips ahead along the planned route, pays the route's days at once (the hour moves on by them) and can be stopped by a
## creature met on the road, rolled by distance from the spawn tables; years, seasons and the death roll come round through pass_time;
## the map card says the tiles and the time before the family sets out; old saves load as they were.
## Run: godot --headless --path . -s res://tests/test_game_walk_time.gd
extends SceneTree

const WorldMapPanel := preload("res://ui/play/world_map_panel.gd")

var fails := 0
var checks := 0


func ok(cond: bool, what: String) -> void:
	checks += 1
	if not cond:
		fails += 1
		print("FAIL: ", what)


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	GameData.load_all()
	GameDynasty.save_path = "user://test_walk_time.json"
	test_clock()
	test_data()
	test_steps_pay_once()
	test_mount_rate()
	test_skip_ahead()
	test_meeting_on_the_road()
	test_long_walk_runs_the_years()
	test_far_walk()
	test_old_saves()
	await test_card()
	print("walk time tests: %d checks, %d failures" % [checks, fails])
	quit(1 if fails > 0 else 0)


func _fresh(seed_value: int = 7) -> GameDynasty:
	var d := GameDynasty.new_game(seed_value, "Tess", "warrior", "faetouched", "human")
	d.pending_event = {}
	d.heir.gold = 1000
	var day := float(GameDay.setting("day_seconds"))
	d.world_seconds = fposmod(12.0 / 24.0 - float(GameDay.setting("start_phase")), 1.0) * day   # noon: the gates are open
	return d


func _sandbox(d: GameDynasty, town: String = "hearthmere") -> GameSandbox:
	d.world.location = town
	var s := GameSandbox.start(d)
	s.creatures.clear()
	return s


func _years(days: float) -> float:
	return days / GameTravelTime.days_per_year()


## Two neighbouring tiles of open ground outside the town the heir can walk between.
func _open_pair(s: GameSandbox) -> Array:
	var ground := GamePath.world_ground(s.d)
	var mover := {"water": false, "ignore_blocks": false}
	var start := s.heir
	for r in range(30, 200, 3):
		for dir in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var a: Vector2i = start + dir * r
			var b: Vector2i = a + Vector2i(1, 0)
			if GameSandbox.in_town(a.x, a.y) or GameSandbox.in_town(b.x, b.y):
				continue
			if GamePath.passable(ground, Vector3i(a.x, -1, a.y), mover) and GamePath.passable(ground, Vector3i(b.x, -1, b.y), mover):
				return [a, b]
	return []


func test_clock() -> void:
	ok(is_equal_approx(GameClock.seconds_per_year(), 600.0), "the world clock runs at ten minutes a year (%.0f s)" % GameClock.seconds_per_year())
	var d := _fresh()
	var age := d.heir.age
	GameClock.feed(d, 60.0)
	ok(d.heir.age == age and is_equal_approx(d.clock_carry, 0.1), "a minute of play is a tenth of a year (%.3f held)" % d.clock_carry)
	GameClock.feed(d, 540.0)
	ok(d.heir.age == age + 1 and d.clock_carry < 0.0001, "ten minutes is a year: the heir is a year older (%d to %d)" % [age, d.heir.age])
	ok(is_equal_approx(float(GameDay.setting("day_seconds")), 150.0), "the day and night keep their own real-time length (two and a half minutes), not tied to the year")
	var w := d.world_seconds
	GameClock.feed(d, 1.0, [], false)
	ok(d.world_seconds == w, "a feed without the day moves only the years")
	GameClock.feed_day(d, 5.0)
	ok(is_equal_approx(d.world_seconds, w + 5.0), "and feed_day only the hour")
	d.battle = null
	d.pending_event = {"id": "x"}
	GameClock.feed_day(d, 5.0)
	ok(is_equal_approx(d.world_seconds, w + 5.0), "a stopped clock moves no hour either")


func test_data() -> void:
	ok(GameWalkTrip.validate().is_empty(), "the trip settings validate: %s" % str(GameWalkTrip.validate()))
	var good := GameTravelTime.data().duplicate(true)
	var cases := {
		"no trip": func(t): (t as Dictionary).erase("trip"),
		"few legs": func(t): t["trip"]["max_legs"] = 2,
		"a share above 1": func(t): t["trip"]["meet_share"] = 1.5,
		"a line gone": func(t): (t["trip"]["text"] as Dictionary).erase("confirm"),
		"a word, not a number": func(t): t["trip"]["meet_after"] = "soon",
	}
	for k in cases:
		var t: Dictionary = good.duplicate(true)
		cases[k].call(t)
		GameTravelTime._cache = t
		ok(not GameWalkTrip.validate().is_empty(), "caught: %s" % k)
	GameTravelTime._cache = good
	ok(GameWalkTrip.validate().is_empty(), "and the good file is sound again")


func test_steps_pay_once() -> void:
	var d := _fresh()
	var s := _sandbox(d)
	var pair := _open_pair(s)
	ok(not pair.is_empty(), "open ground to walk on")
	if pair.is_empty():
		return
	s.heir = pair[0]
	s.refresh()
	s.creatures.clear()
	d.clock_carry = 0.0
	var w0 := d.world_seconds
	var dice := d.rng.state
	var step := float(GameSandbox.setting("walk_seconds"))
	var n := 0
	for i in 100:
		var dx := 1 if i % 2 == 0 else -1
		if bool(s.move(dx, 0)["ok"]):
			n += 1
		s.creatures.clear()
		s.feed_clock(step)   # the frames while the step is walked
	var want := _years(float(n) * GameTravelTime.days_per_tile("walk"))
	ok(n == 100, "a hundred steps walked (%d)" % n)
	ok(absf(d.clock_carry - want) < 1e-9, "each tile paid 0.05 days, once: %.6f years held, %.6f wanted" % [d.clock_carry, want])
	ok(absf((d.world_seconds - w0) - float(n) * step) < 1e-6, "while the day went on in real time (%.2f s)" % (d.world_seconds - w0))
	ok(d.rng.state == dice, "no die of the dynasty's is drawn by walking")
	# standing still, the real-time clock runs as ever
	var c := d.clock_carry
	s.feed_clock(60.0)
	ok(absf((d.clock_carry - c) - 0.1) < 1e-9, "a minute standing still is a tenth of a year (%.4f)" % (d.clock_carry - c))
	# a step and then a long frame: only the step's own time is held from the clock
	c = d.clock_carry
	s.move(1 if s.heir == pair[0] else -1, 0)
	s.feed_clock(10.0)
	var paid := _years(GameTravelTime.days_per_tile("walk")) + (10.0 - step) / GameClock.seconds_per_year()
	ok(absf((d.clock_carry - c) - paid) < 1e-6, "a step then ten seconds standing: the tile and the rest of the ten seconds (%.6f, %.6f)" % [d.clock_carry - c, paid])
	# a year walked turns the heir's age through pass_time
	var age := d.heir.age
	d.clock_carry = 0.999
	for i in 20:
		s.move(1 if s.heir == pair[0] else -1, 0)
		s.creatures.clear()
	s.feed_clock(0.016)
	ok(d.heir.age == age + 1, "walking into a new year ages the heir (%d to %d)" % [age, d.heir.age])
	ok(s._foot_lines.is_empty(), "and what the year brought is handed to the screen with the frame's feed")
	# indoors, nothing is paid by the tile
	s.space = "nowhere_indoors"
	c = d.clock_carry
	s._pay_step()
	ok(d.clock_carry == c, "indoors a step pays no days: the real-time clock runs there")
	s.space = "world"


func test_mount_rate() -> void:
	var d := _fresh()
	ok(is_equal_approx(GameWalkTrip.days_per_tile(d), 0.05), "on foot a tile is 0.05 days (%.3f)" % GameWalkTrip.days_per_tile(d))
	d.roster = [{"id": 1, "name": "Bess", "species": "horse", "stage": "adult", "mood": 80, "mounted": true}]
	var horse := GameWalkTrip.days_per_tile(d)
	ok(is_equal_approx(horse, 0.05 * 0.7), "a horse pays the walk's rate times its pace: %.3f days a tile (%.0f tiles a day)" % [horse, 1.0 / horse])
	d.roster[0]["trained"] = 1.0
	var trained := GameWalkTrip.days_per_tile(d)
	ok(is_equal_approx(trained, 0.05 * 0.6), "a trained horse quicker still (%.3f, %.0f tiles a day)" % [trained, 1.0 / trained])
	ok(trained > GameTravelTime.days_per_tile("airship"), "and still slower than an airship")
	d.roster[0]["stage"] = "elder"
	ok(GameWalkTrip.days_per_tile(d) > trained, "an elder gives less of its pace")
	d.roster = [{"id": 1, "name": "Ash", "species": "drake", "stage": "adult", "mood": 80, "mounted": true, "trained": 1.0}]
	ok(is_equal_approx(GameWalkTrip.days_per_tile(d), 0.05 * 0.48), "a trained drake is the quickest (%.0f tiles a day)" % (1.0 / GameWalkTrip.days_per_tile(d)))
	# a ridden step pays by the mount's pace once warmed up
	var s := _sandbox(d)
	var pair := _open_pair(s)
	if pair.is_empty():
		return
	s.heir = pair[0]
	s.refresh()
	for i in int(GameMount.setting("warmup_steps")) + 2:
		s.move(1 if s.heir == pair[0] else -1, 0)
		s.creatures.clear()
	var c := d.clock_carry
	s.move(1 if s.heir == pair[0] else -1, 0)
	ok(absf((d.clock_carry - c) - _years(0.05 * 0.48)) < 1e-9, "a warmed-up ridden step pays the mount's rate")


func test_skip_ahead() -> void:
	var d := _fresh()
	var s := _sandbox(d)
	GameTravel.set_pin(d, "kingshold")
	var from := s.heir
	var t0 := Time.get_ticks_msec()
	var p := GameWalkTrip.plan(s, GameTravel.anchor_tile("kingshold"), "Kingshold", "kingshold")
	var ms := Time.get_ticks_msec() - t0
	print("  plan Hearthmere to Kingshold: %d tiles in %d ms" % [int(p["tiles"]), ms])
	ok(bool(p["ok"]) and bool(p["reached"]), "a walk to Kingshold is planned: %s" % str(p.get("why", "")))
	var crow := GameTravel.tiles(from, GameTravel.anchor_tile("kingshold"))
	var over := (GameTravel.anchor_tile("kingshold") - from).abs()   # (a step aslant is one tile: no route has fewer than the longer side)
	ok(int(p["tiles"]) >= maxi(over.x, over.y) - 2 and int(p["tiles"]) < crow * 2, "along a route at least as long as the crow flies (%d tiles, %d as the crow flies)" % [int(p["tiles"]), crow])
	ok(s.heir == from and s.route.is_empty(), "planning moves no one")
	ok(str(p["line"]).begins_with("Walk there: ") and str(p["line"]).contains("tiles") and str(p["line"]).contains(str(p["time"])), "the card's line says the tiles and the time: %s" % p["line"])
	ok(is_equal_approx(float(p["days"]), float(p["tiles"]) * 0.05), "%d tiles are %.1f days (%s)" % [int(p["tiles"]), float(p["days"]), p["time"]])
	var trip := int(d.world_seconds)
	if not GameWalkTrip.meeting(d, p["path"], trip, GameDay.is_night(d)).is_empty():
		d.world_seconds += 1.0   # (a trip with no meeting on the road, for this part)
	var tries := 0
	while not GameWalkTrip.meeting(d, p["path"], int(d.world_seconds), GameDay.is_night(d)).is_empty() and tries < 200:
		d.world_seconds += 1.0
		tries += 1
	var w0 := d.world_seconds
	var c0 := d.clock_carry
	var landed := s.landed
	var dice := d.rng.state
	var r := GameWalkTrip.go(s, p)
	ok(bool(r["ok"]) and r["met"] == "", "the walk is taken: %s" % r["text"])
	ok(GameTravel.town_at(s.heir.x, s.heir.y) == "kingshold" and str(d.world.location) == "kingshold", "the heir is in Kingshold at once, and it is the family's place")
	ok(absf((d.clock_carry - c0) - _years(float(p["days"]))) < 1e-9, "the route's days went to the clock (%.4f years)" % (d.clock_carry - c0))
	ok(absf((d.world_seconds - w0) - float(p["days"]) * float(GameDay.setting("day_seconds"))) < 1e-6, "and the hour moved on by the days walked")
	ok(s.landed == landed + 1, "the screen draws the new place whole")
	ok(not GameTravel.has_pin(d), "the pin on Kingshold comes off")
	ok(d.rng.state == dice, "no die of the dynasty's is drawn")
	ok(str(s.log.back()["text"]).contains("Kingshold") and str(s.log.back()["text"]).contains(str(r["tiles"]).substr(0, 1)), "the log says so: %s" % s.log.back()["text"])
	# a plan from somewhere else is planned again before it is walked
	var back := GameWalkTrip.plan(s, GameTravel.anchor_tile("hearthmere"), "Hearthmere", "hearthmere")
	s.heir += Vector2i(0, 1)
	var r2 := GameWalkTrip.go(s, back)
	ok(bool(r2["ok"]) and (GameTravel.town_at(s.heir.x, s.heir.y) == "hearthmere" or r2["met"] != ""), "a plan made from another tile is planned again (%s)" % r2["text"])
	# refused in a fight and indoors
	var e := _fresh()
	var s2 := _sandbox(e)
	s2.space = "somewhere_inside"
	ok(not bool(GameWalkTrip.plan(s2, GameTravel.anchor_tile("ironford"), "Ironford", "ironford")["ok"]), "indoors there is no walk from the map")
	s2.space = "world"
	var far := GameWalkTrip.plan(s2, GameWorldGen.NOWHERE, "Nowhere", "")
	ok(not bool(far["ok"]) and str(far["why"]) != "", "nor to nowhere: %s" % far["why"])
	# the years of a long walk on a mount are fewer
	e.roster = [{"id": 1, "name": "Bess", "species": "horse", "stage": "adult", "mood": 80, "mounted": true}]
	var ridden := GameWalkTrip.plan(s2, GameTravel.anchor_tile("kingshold"), "Kingshold", "kingshold")
	ok(is_equal_approx(float(ridden["days"]), float(ridden["tiles"]) * 0.035), "riding, the same walk is the horse's days (%.1f)" % float(ridden["days"]))


func test_meeting_on_the_road() -> void:
	var d := _fresh()
	var s := _sandbox(d)
	var p := GameWalkTrip.plan(s, GameTravel.anchor_tile("brinehaven"), "Brinehaven", "brinehaven")
	ok(bool(p["ok"]), "a walk to Brinehaven is planned (%d tiles)" % int(p["tiles"]))
	if not bool(p["ok"]):
		return
	var path: Array = p["path"]
	var hits := 0
	var first := -1
	for k in 400:
		var m := GameWalkTrip.meeting(d, path, k)
		if not m.is_empty():
			hits += 1
			if first < 0:
				first = k
			ok(int(m["at"]) >= int(GameWalkTrip.setting("meet_after")) and bool(GameBehaviour.params(str(m["id"]))["hostile"]), "a meeting is a hostile creature past the first tiles")
	print("  meetings on %d tiles: %d of 400 trips" % [path.size(), hits])
	ok(hits > 0 and hits < 400, "some walks of %d tiles meet something on the road and some do not (%d of 400)" % [path.size(), hits])
	ok(GameWalkTrip.meeting(d, path, first) == GameWalkTrip.meeting(d, path, first), "the same trip meets the same creature at the same tile")
	var calm := _fresh()
	calm.creative = {GameCreative.PEACEFUL: true}
	ok(GameCreative.peaceful(calm) and GameWalkTrip.meeting(calm, path, first).is_empty(), "a house founded peaceful meets nothing")
	# the walk is stopped where the creature bars it, and the fight starts as on foot
	d.world_seconds = float(first)
	var m := GameWalkTrip.meeting(d, path, first)
	var c0 := d.clock_carry
	var r := GameWalkTrip.go(s, p)
	var at := int(m["at"])
	ok(str(r["met"]) == str(m["id"]) and int(r["tiles"]) == at, "the walk stops at the meeting, %d tiles on: %s" % [at, r["text"]])
	ok(s.heir == path[at - 1], "the heir stands on the tile before the creature")
	ok(absf((d.clock_carry - c0) - _years(float(at) * 0.05)) < 1e-9, "and only the tiles walked are paid")
	ok(d.battle != null and d.map_fight, "the fight starts as one met by hand (a fight on the map)")
	ok(not d.sandbox_escape.is_empty(), "with the tile to flee to marked")


func test_long_walk_runs_the_years() -> void:
	var d := _fresh()
	var s := _sandbox(d)
	var pair := _open_pair(s)
	if pair.is_empty():
		return
	var path: Array = []
	for i in 20000:
		path.append(pair[i % 2])
	var age := d.heir.age
	var year := d.world.year
	var seasons := d.world.seasons_turned
	var good := GameTravelTime.data().duplicate(true)
	GameTravelTime._cache["trip"]["meet_share"] = 0.0
	var r := GameWalkTrip.go(s, {"ok": true, "path": path, "from": s.heir, "goal": pair[1], "name": "the far hills", "place": "", "reached": true})
	GameTravelTime._cache = good
	var years := _years(20000.0 * 0.05)
	ok(bool(r["ok"]) and d.heir.age == age + int(years), "twenty thousand tiles on foot are %.1f years: the heir ages %d (%d to %d)" % [years, int(years), age, d.heir.age])
	ok(d.world.year == year + int(years) and d.world.seasons_turned > seasons, "the world's years and seasons turn with them")
	# an old heir does not live to see the end of a walk across the world
	var old := _fresh(11)
	var so := _sandbox(old)
	old.heir.age = 95
	var path2: Array = []
	for i in 128000:
		path2.append(pair[i % 2])
	GameTravelTime._cache["trip"]["meet_share"] = 0.0
	var start := so.heir
	var r2 := GameWalkTrip.go(so, {"ok": true, "path": path2, "from": so.heir, "goal": pair[1], "name": "the edge of the world", "place": "", "reached": true})
	GameTravelTime._cache = good
	ok(old.state != "life" or old.heir.age >= 95 + 17, "seventeen years on the road: the death roll comes round (%s)" % r2["text"])
	if old.state != "life":
		ok(so.heir == start and str(r2["text"]).contains("did not live"), "a heir who dies on the way is not moved: %s" % r2["text"])


func test_far_walk() -> void:
	# The home map is ringed by open sea: the far world is reached by air, and walked once there.
	for g in [0, GameFarLand.CURRENT]:
		_far_walk(g)


## The far walk on far land generation `far_gen`: from dry land 3,000 tiles east of the home map on an old save's land (generation 0, as
## ever); on a new game's, whose broader continents leave a wider sea round home, from the first spot east of that (every 1,000 tiles)
## that the world map shows as land.
func _far_walk(far_gen: int) -> void:
	var d := _fresh()
	d.far_gen = far_gen
	GameWorldGen.sync(d)
	var s := _sandbox(d, "brinehaven")
	var edge := GameWorldGen.home_size()
	var from := Vector2i(edge + 3000, edge / 2)
	if far_gen > 0:
		for k in 40:
			var c := Vector2i(edge + 3000 + k * 1000, edge / 2)
			if GameMapWindow.kind_of_tile(d.seed_value, c.x, c.y) != "water":
				from = c
				break
	var start := GameFarTravel.find_land(d, from)
	ok(start != GameTravel.NONE, "far land generation %d: dry land in the far world" % far_gen)
	if start == GameTravel.NONE:
		return
	s.heir = start
	s.refresh()
	s.creatures.clear()
	var aim := GameFarTravel.find_land(d, start + Vector2i(300, 120))
	var t0 := Time.get_ticks_msec()
	var p := GameWalkTrip.plan(s, aim, "the far east", "", 10)
	var frames := 1
	while not bool(p["done"]) and frames < 5000:
		p = GameWalkTrip.more(s, p, 10)
		frames += 1
	print("  plan in the far world: %d tiles in %d ms over %d frames, reached %s" % [int(p["tiles"]), Time.get_ticks_msec() - t0, frames, str(p.get("reached", false))])
	ok(bool(p["ok"]) and frames > 1, "a walk in the far world is planned a little a frame: %s" % str(p.get("why", "")))
	ok(s.heir == start, "planning leaves the heir where they stand")
	if not bool(p["ok"]):
		return
	GameTravelTime._cache["trip"]["meet_share"] = 0.0
	var c0 := d.clock_carry
	var r := GameWalkTrip.go(s, p)
	GameTravelTime._cache["trip"]["meet_share"] = 0.02
	ok(bool(r["ok"]) and not GameWorldGen.in_home(s.heir.x, s.heir.y) and s.heir == (p["path"] as Array).back(), "the heir is set down at the end of the route, out there: %s" % r["text"])
	ok(absf((d.clock_carry - c0) - _years(float(p["tiles"]) * 0.05)) < 1e-9, "its days paid")
	ok(not GameChunkStream.held(), "the stream is let go again after the skip")
	ok(GamePath.passable(GamePath.world_ground(d), Vector3i(s.heir.x, -1, s.heir.y), {"water": false, "ignore_blocks": false}), "and the heir stands on ground they can stand on")


func test_old_saves() -> void:
	for path in ["res://tests/fixtures/old_save_pr3_life.json", "res://tests/fixtures/old_save_pr4_life.json"]:
		var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
		if typeof(raw) != TYPE_DICTIONARY:
			ok(false, "%s reads" % path)
			continue
		var carry := float((raw as Dictionary).get("clock_carry", 0.0))
		var secs := float((raw as Dictionary).get("world_seconds", 0.0))
		GameSaveVersion.upgrade(raw)
		var h := GameDynasty.from_dict(raw)
		ok(h != null and h.state == "life", "%s loads" % path.get_file())
		ok(is_equal_approx(h.clock_carry, carry) and is_equal_approx(h.world_seconds, secs), "with its held years and its hour as saved (carry %.3f, %.0f s): both are years and seconds, not tied to the clock's rate" % [h.clock_carry, h.world_seconds])
		var age := h.heir.age
		h.clock_carry = 0.0
		GameClock.feed(h, 600.0)
		ok(h.heir.age == age + 1, "and ten minutes on it is a year")
	# a save written now carries nothing new
	var d := _fresh()
	var s := _sandbox(d)
	s.foot_hold = 0.15
	var saved := d.to_dict()
	ok(not saved.has("foot_hold") and not saved.has("trip"), "nothing of a walk is saved")


func test_card() -> void:
	var d := _fresh()
	var s := _sandbox(d)
	var panel: Control = WorldMapPanel.new()
	panel.dynasty = d
	panel.sb = s
	panel.heir_tile = s.heir
	var said: Array = []
	panel.on_line = func(l: String) -> void: said.append(l)
	panel.size = Vector2(1280, 720)
	root.add_child(panel)
	await process_frame
	panel.select("kingshold")
	await process_frame
	var foot := panel.find_child("CardFoot", true, false) as Label
	ok(foot != null and foot.text.begins_with("On foot it is about"), "the card says how long on foot: %s" % (foot.text if foot != null else ""))
	(panel.find_child("WalkButton", true, false) as Button).pressed.emit()
	await process_frame
	var finding := panel.find_child("WalkConfirm", true, false) as Label
	ok(finding != null and (finding.text.begins_with("Finding the way") or finding.text.begins_with("Walk there")), "the way is found a little a frame: %s" % (finding.text if finding != null else ""))
	for i in 600:
		if bool(panel.trip.get("done", true)):
			break
		await process_frame
	await process_frame
	var line := panel.find_child("WalkConfirm", true, false) as Label
	ok(line != null and line.text.begins_with("Walk there: ") and line.text.contains("tiles, about"), "Walk there asks first, with the tiles and the time: %s" % (line.text if line != null else ""))
	ok(panel.find_child("WalkGoButton", true, false) != null and panel.find_child("WalkCancelButton", true, false) != null, "with Set out and Not now")
	var from := s.heir
	(panel.find_child("WalkCancelButton", true, false) as Button).pressed.emit()
	await process_frame
	ok(panel.find_child("WalkConfirm", true, false) == null and s.heir == from, "Not now leaves the heir where they are")
	(panel.find_child("WalkButton", true, false) as Button).pressed.emit()
	for i in 600:
		if bool(panel.trip.get("done", true)):
			break
		await process_frame
	await process_frame
	GameTravelTime._cache["trip"]["meet_share"] = 0.0
	(panel.find_child("WalkGoButton", true, false) as Button).pressed.emit()
	GameTravelTime._cache["trip"]["meet_share"] = 0.02
	await process_frame
	ok(GameTravel.town_at(s.heir.x, s.heir.y) == "kingshold", "Set out puts the heir in Kingshold")
	ok(not said.is_empty() and str(said.back()).contains("Kingshold"), "and the screen is told: %s" % (str(said.back()) if not said.is_empty() else ""))
	if is_instance_valid(panel):
		panel.queue_free()
	await process_frame
