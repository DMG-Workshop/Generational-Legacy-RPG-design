## The town walks to its festival (GameFestivalWalk): who goes and who stays, their day from door to door without a jump, where they stand (nobody on a stand,
## a doorstep or another's spot), the shops kept while they are open, the same people on the same ways every time, the ways looked for a little a frame, the far
## towns, running from a creature and from a raid, nothing drawn from the dice or saved, how they move on their spots, and what a frame costs.
## Run: godot --headless --path . -s res://tests/test_game_festival_walk.gd
extends SceneTree

const FestivalArt := preload("res://ui/play/festival_art.gd")

var checks := 0
var fails := 0


func ok(cond: bool, what: String) -> void:
	checks += 1
	if not cond:
		fails += 1
		print("FAIL: ", what)


func _init() -> void:
	GameData.load_all()
	test_data()
	var d := _fresh(77)
	var dice := d.rng.state
	for place in GameTownLife.towns():
		test_who(d, place)
		test_way(d, place)
	test_square(d, "hearthmere")
	test_talk(d, "hearthmere")
	test_other_days(d, "hearthmere")
	test_ahead(d, "ironford")
	test_window(d, "ironford")
	test_far()
	test_creature()
	test_raid()
	ok(d.rng.state == dice, "none of it draws from the dynasty's dice")
	test_nothing_saved(d)
	test_mirth()
	test_cost()
	print("festival walk tests: %d checks, %d failures" % [checks, fails])
	quit(1 if fails > 0 else 0)


func _fresh(seed_value: int) -> GameDynasty:
	var d := GameDynasty.new_game(seed_value, "Tess", "warrior", "faetouched", "human")
	d.pending_event = {}
	d.heir.level = 10
	d.world.weather_id = "clear"
	GameWorldGen.sync(d)
	return d


## The clock at an hour of the town's next festival day (`after` days later).
func _at(d: GameDynasty, place: String, hour: float, after: int = 0) -> void:
	var day := float(GameDay.setting("day_seconds"))
	for i in 40:
		d.world_seconds = day * (float(i + after) + fposmod(hour / 24.0 - float(GameDay.setting("start_phase")), 1.0) + (1.0 if hour / 24.0 < float(GameDay.setting("start_phase")) else 0.0))
		var f := GameTownLife.festival_def(place)
		if posmod(GameDay.day_number(d) - after - 1, int(GameTownLife.setting("festival_cycle"))) + 1 == int(f["day"]):
			return


## [building, i] of everybody who lives in a town.
func _people(place: String) -> Array:
	var out: Array = []
	for b in GameTown.buildings(place):
		if str(b["kind"]) in ["family", "board"]:
			continue
		for i in GameVillagers.residents(b).size():
			out.append([b, i])
	return out


func test_data() -> void:
	ok(GameFestival.validate().is_empty(), "the shipped data passes: %s" % str(GameFestival.validate()))
	var w: Dictionary = GameFestival.data()["walk"]
	for bad in [["stay_percent", 120], ["duty_percent", 5], ["home_from", 23.9], ["back_by", 24.5], ["slot_hours", 0.2], ["spare", 0.5], ["dance_percent", 90], ["leave_from", 6.0], ["max_nodes", "many"]]:
		var was: Variant = w[bad[0]]
		w[bad[0]] = bad[1]
		ok(not GameFestival.validate().is_empty(), "%s %s is caught" % bad)
		w[bad[0]] = was
	ok(GameFestival.validate().is_empty(), "(as it was)")


func test_who(d: GameDynasty, place: String) -> void:
	_at(d, place, 12.0)
	ok(GameFestivalWalk.today(d, place), "%s keeps its festival" % place)
	var homes := 0
	var gone := 0
	var guards := 0
	var on_duty := 0
	for p in _people(place):
		var b: Dictionary = p[0]
		var goes := GameFestivalWalk.goes(d, b, p[1])
		if str(b["kind"]) == "house":
			homes += 1
			gone += int(goes)
			if str(GameVillagers._household(b)[p[1]]["job_id"]) == "guard":
				guards += 1
				on_duty += int(not goes)
		elif goes:
			ok(GameShops.is_shop(str(b["kind"])), "%s is a shop" % b["id"])
			var trip := GameVillagers.trip_of(d, b, p[1])
			ok(trip.is_empty() or float(trip["leave"]) >= float(GameShops.def(str(b["kind"]))["hours"][1]), "%s keeps the shop until it shuts" % b["id"])
		else:
			ok(GameVillagers.present(d, b, p[1], 20.0), "who keeps the %s is there all evening" % b["kind"])
	ok(gone >= homes * 7 / 10 and gone < homes, "%s: %d of %d go, and some stay" % [place, gone, homes])
	ok(guards == 0 or on_duty > 0 or guards < 3, "%d of %d guards keep to their rounds" % [on_duty, guards])


func test_way(d: GameDynasty, place: String) -> void:
	_at(d, place, 12.0)
	var gates := GameWalls.gates(place).size()
	var pace := float(GameVillagers.data()["walk"]["tiles_per_hour"])
	var step := 0.02
	var jumps := 0
	var blocked := 0
	var ways := 0
	var goers := 0
	for p in _people(place):
		var b: Dictionary = p[0]
		if not GameFestivalWalk.goes(d, b, p[1]):
			continue
		goers += 1
		var trip := GameVillagers.trip_of(d, b, p[1])
		if str(trip.get("work", "")) != "feast":
			continue
		ways += 1
		var door := Vector2(b["door"]) + Vector2(0.5, 0.5)
		var path: Array = trip["path"]
		ok((path[0] as Vector2).distance_to(door) < 1.0 and (path[-1] as Vector2).distance_to(door) < 1.0, "%s's day begins and ends at their own door" % b["id"])
		ok(float(trip["leave"]) >= 5.0 and float(trip["back"]) < 24.0, "%s is home before midnight (%.1f)" % [b["id"], trip["back"]])
		for q in path:
			var t := Vector2i((q as Vector2).floor())
			blocked += int(GameTown.blocks(t.x, t.y) or GameWalls.blocks(t.x, t.y) or (GameFestivalWalk._days[place]["taken"] as Dictionary).has(t))
		var was := door
		var h := float(trip["leave"]) - step
		while h < float(trip["back"]) + step * 2.0:
			var on := GameVillagers.along(trip, h)
			var o := GameVillagers.outside(d, b, p[1], h)
			if o.is_empty():
				if not bool(on["out"]) and (h <= float(trip["leave"]) or h >= float(trip["back"])):
					jumps += int(was.distance_to(door) > pace * step * 1.5)
			else:
				var now := Vector2(float(o["x"]), float(o["z"]))
				jumps += int(now.distance_to(was) > pace * step * 1.5 and was != Vector2.INF)
				was = now
			h += step
	ok(gates > 0 and ways >= goers * 9 / 10, "%s: %d of %d have a way there" % [place, ways, goers])
	ok(jumps == 0, "nobody of %s is ever set down somewhere (%d jumps)" % [place, jumps])
	ok(blocked == 0, "no way of theirs goes through a house, a wall, the fire or a stand (%d)" % blocked)


## Where they stand, hour by hour.
func test_square(d: GameDynasty, place: String) -> void:
	_at(d, place, 18.0)
	var r: Dictionary = GameFestivalWalk._day(d, place)
	var lay := GameFestival._layout(d, place)
	var tiles := {}
	for s in r["spots"]:
		var t: Vector2i = s["tile"]
		ok(not tiles.has(t), "no two spots are one")
		tiles[t] = true
		ok(not (r["taken"] as Dictionary).has(t) and not GameTown.blocks(t.x, t.y), "a spot is free ground")
		ok(not GameTown.buildings(place).any(func(b): return b["door"] == t), "and nobody's doorstep")
	for s in lay["stands"]:
		for dx in 2:
			ok(not tiles.has(s + Vector2i(dx, 1)), "nobody stands where a stand is used")
	var most := 0
	var acts := {}
	for h in [9.0, 11.0, 13.5, 16.0, 18.5, 20.0, 21.0]:
		var at := {}
		var n := 0
		for w in GameVillagers.walkers_near(d, float(GameTown.middle(place).x), float(GameTown.middle(place).y), 60.0, h):
			if str(w.get("act", "")) == "":
				continue
			n += 1
			var t := Vector2i(floori(float(w["x"])), floori(float(w["z"])))
			ok(not at.has(t), "at %.1f nobody shares a spot (%s)" % [h, str(t)])
			at[t] = true
			acts[w["act"]] = true
		most = maxi(most, n)
	ok(most >= 20, "the square is full: %d at the most" % most)
	ok(acts.has_all(["dance", "cheer", "chat", "watch"]), "they dance, cheer, talk and look on (%s)" % str(acts.keys()))
	var moved := 0
	for p in _people(place):
		if GameFestivalWalk.goes(d, p[0], p[1]):
			var trip := GameVillagers.trip_of(d, p[0], p[1])
			if trip.has("beats"):
				var seen := {}
				for k in 60:
					var on := GameFestivalWalk.along(trip, 10.0 + 0.2 * k)
					if int(on["spot"]) >= 0:
						seen[on["spot"]] = true
				moved += int(seen.size() >= 2)
	ok(moved >= 15, "%d of them go from one spot to another" % moved)


func test_talk(d: GameDynasty, place: String) -> void:
	_at(d, place, 18.0)
	var n := 0
	for w in GameVillagers.walkers_near(d, float(GameTown.middle(place).x), float(GameTown.middle(place).y), 60.0, 18.0):
		if w.has("feast"):
			n += 1
			ok(GameTalk.nearby(d, float(w["x"]), float(w["z"]), 18.0, 2.0, 3.0).any(func(o): return str(o["id"]) == str(w["id"])), "%s can be spoken to there" % w["job"])
	ok(n >= 15, "%d of them can" % n)


## The days round it are what they always were, and nobody is anywhere else as the day turns.
func test_other_days(d: GameDynasty, place: String) -> void:
	for turn in [0, 1]:
		_at(d, place, 23.99, turn - 1)
		var before := _seen(d, place, 23.99)
		_at(d, place, 0.01, turn)
		var after := _seen(d, place, 0.01)
		for id in before:
			ok(after.has(id) and (before[id] as Vector2).distance_to(after[id]) < 3.0, "%s is where they were as the day turns" % id)
	_at(d, place, 12.0, 1)
	ok(not GameFestivalWalk.today(d, place) and _people(place).all(func(p): return not GameFestivalWalk.goes(d, p[0], p[1])), "the day after nobody goes")
	var usual := {}
	for p in _people(place):
		if str(p[0]["kind"]) == "house":
			usual["%s|%d" % [p[0]["id"], p[1]]] = JSON.stringify(GameVillagers.trip_of(d, p[0], p[1]))
	GameVillagers.reset_layout()
	ok(_people(place).all(func(p): return str(p[0]["kind"]) != "house" or usual["%s|%d" % [p[0]["id"], p[1]]] == JSON.stringify(GameVillagers._usual(d, p[0], p[1]))), "their usual day is what it was")


func _seen(d: GameDynasty, place: String, hour: float) -> Dictionary:
	var out := {}
	for w in GameVillagers.walkers_near(d, float(GameTown.middle(place).x), float(GameTown.middle(place).y), 60.0, hour):
		out[w["id"]] = Vector2(float(w["x"]), float(w["z"]))
	return out


## Looked for a few cells a call, the ways are the ones found in one go.
func test_ahead(d: GameDynasty, place: String) -> void:
	_at(d, place, 12.0)
	GameFestivalWalk.reset()
	var whole := {}
	for p in _people(place):
		if GameFestivalWalk.goes(d, p[0], p[1]):
			whole["%s|%d" % [p[0]["id"], p[1]]] = str(GameVillagers.trip_of(d, p[0], p[1]))
	GameFestivalWalk.reset()
	var stages := 0
	while GameFestivalWalk.prepare(d, place):
		stages += 1
	ok(stages == 3, "the day is got ready in parts (%d)" % stages)
	var calls := 0
	for p in _people(place).slice(0, 14):
		if not GameFestivalWalk.goes(d, p[0], p[1]):
			continue
		var n := 0
		while not GameVillagers.trip_ahead(d, p[0], p[1], 12) and n < 5000:
			n += 1
		calls += n
		ok(str(GameVillagers.trip_of(d, p[0], p[1])) == whole["%s|%d" % [p[0]["id"], p[1]]], "%s's way is the same" % p[0]["id"])
	ok(calls > 20, "over %d calls" % calls)


## In a window whoever's way is not known yet is at home, not half way.
func test_window(d: GameDynasty, place: String) -> void:
	_at(d, place, 18.0)
	GameFestivalWalk.reset()
	var m := GameTown.middle(place)
	var some: Array = GameVillagers.walkers_near(d, float(m.x), float(m.y), 60.0, 18.0, 1)
	var all: Array = GameVillagers.walkers_near(d, float(m.x), float(m.y), 60.0, 18.0)
	ok(some.filter(func(w): return w.has("feast")).size() < all.filter(func(w): return w.has("feast")).size(), "a frame with few cells to spend leaves people out (%d of %d)" % [some.size(), all.size()])
	var again := GameVillagers.walkers_near(d, float(m.x), float(m.y), 60.0, 18.0)
	ok(str(again) == str(all), "and the same are there however often one asks")
	again[-1]["x"] = 0.0
	ok(str(GameVillagers.walkers_near(d, float(m.x), float(m.y), 60.0, 18.0)) == str(all), "whatever is done with the answer")


func test_far() -> void:
	var d := _fresh(5)
	var t := _far_town(d)
	var place := str(t["id"])
	_at(d, place, 18.0)
	ok(GameFestivalWalk.today(d, place), "%s keeps a festival of its own" % place)
	var there := GameVillagers.walkers_near(d, float(t["x"]), float(t["z"]), 60.0, 18.0).filter(func(w): return str(w.get("act", "")) != "")
	ok(there.size() >= 8, "%d of %s are at it" % [there.size(), place])
	GameVillagers.forget(place)
	ok(not GameFestivalWalk._days.has(place), "a far town let go is forgotten")


func _far_town(d: GameDynasty) -> Dictionary:
	for ring in range(1, 30):
		for dir in [Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT, Vector2i.UP]:
			var at: Vector2i = Vector2i(400, 300) + dir * ring * 300
			GameFarPlaces.follow(d.seed_value, at.x, at.y)
			for id in GameTown.far_ids():
				if not GameTownLife.festival_def(str(id)).is_empty():
					var m := GameTown.middle(str(id))
					GameFarPlaces.follow(d.seed_value, m.x, m.y)
					return {"id": str(id), "x": m.x, "z": m.y}
	return {}


func _start(place: String, hour: float) -> GameSandbox:
	var d := _fresh(77)
	_at(d, place, hour)
	var sb := GameSandbox.start(d)
	var f: Dictionary = GameTownLife.fires(d)[0]
	sb.heir = Vector2i(int(f["x"]), int(f["z"]) + 1)
	sb.companions = []
	sb.creatures = []
	sb.rest_until = INF
	GameVillagers.walkers_near(d, float(f["x"]), float(f["z"]), 60.0, hour)
	return sb


## The town's part of a tick, `n` times; how often somebody moved further than anyone runs.
func _ticks(sb: GameSandbox, n: int) -> int:
	var jumps := 0
	var was := {}
	for i in n:
		sb.tick += 1
		GameTownAlarm.tick(sb)
		sb.d.world_seconds += float(GameSandbox.setting("tick_seconds"))
		var now := {}
		for w in GameVillagers.walkers_near(sb.d, float(sb.heir.x), float(sb.heir.y), 60.0, GameDay.hour(sb.d)):
			now[w["id"]] = Vector2(float(w["x"]), float(w["z"]))
			if was.has(w["id"]):
				jumps += int((now[w["id"]] as Vector2).distance_to(was[w["id"]]) > 2.5)
		was = now
	return jumps


func _afraid(sb: GameSandbox) -> int:
	return sb.d.town_alarm.get("who", {}).values().filter(func(w): return str(w["role"]) != "guard").size()


func test_creature() -> void:
	var sb := _start("hearthmere", 14.0)
	var a := GameBehaviour.new_agent(9000, "ogre", float(sb.heir.x) + 2.5, float(sb.heir.y) + 0.5)
	a["level"] = 30
	sb.creatures.append(a)
	var jumps := _ticks(sb, 30)
	var most := _afraid(sb)
	ok(most >= 5, "%d of the feast run from an ogre in the square" % most)
	ok(GameVillagers.walkers_near(sb.d, float(sb.heir.x), float(sb.heir.y), 20.0, GameDay.hour(sb.d)).filter(func(w): return w.has("alarm")).all(func(w): return str(w.get("act", "")) == ""), "nobody dances as they run")
	sb.creatures = []
	jumps += _ticks(sb, 150)
	ok(jumps == 0, "nobody is set down somewhere, running or coming back (%d)" % jumps)
	ok(_afraid(sb) == 0, "and all are back at the feast or at home once it is gone (%d are not)" % _afraid(sb))


func test_raid() -> void:
	var sb := _start("hearthmere", 14.0)
	ok(GameTownAlarm.raided_feast(sb) == "", "no host, no fear")
	sb.standoff = {"town": "hearthmere", "phase": "scan"}
	ok(GameTownAlarm.raided_feast(sb) == "hearthmere", "a host at the gate ends the feast")
	var jumps := _ticks(sb, 70)
	var left := GameVillagers.walkers_near(sb.d, float(sb.heir.x), float(sb.heir.y), 60.0, GameDay.hour(sb.d)).filter(func(w): return w.has("feast"))
	ok(left.size() <= 2, "the square empties, everyone home on foot (%d are out)" % left.size())
	sb.standoff = {}
	jumps += _ticks(sb, 80)
	ok(jumps == 0, "without a jump (%d)" % jumps)
	var back := GameVillagers.walkers_near(sb.d, float(sb.heir.x), float(sb.heir.y), 60.0, GameDay.hour(sb.d)).filter(func(w): return w.has("feast"))
	ok(back.size() >= 10, "and the feast goes on when the host has gone (%d are out)" % back.size())


func test_nothing_saved(d: GameDynasty) -> void:
	_at(d, "hearthmere", 18.0)
	var before := JSON.stringify(d.to_save())
	GameFestivalWalk.reset()
	GameVillagers.walkers_near(d, 356.0, 180.0, 60.0, 18.0)
	ok(JSON.stringify(d.to_save()) == before, "nothing of it is saved")


func test_mirth() -> void:
	for act in ["dance", "cheer", "chat", "watch", ""]:
		var top := 0.0
		var turned := 0
		for k in 200:
			var m := FestivalArt.mirth(act, "a", float(k) * 0.05)
			top = maxf(top, float(m["lift"]))
			turned += int(m["turn"])
			ok(float(m["lift"]) >= 0.0, "nobody sinks into the ground") if float(m["lift"]) < 0.0 else null
			var still := FestivalArt.mirth(act, "a", float(k) * 0.05, false)
			ok(float(still["lift"]) == 0.0 and not bool(still["turn"]), "with reduced motion they stand") if float(still["lift"]) != 0.0 or bool(still["turn"]) else null
		ok((top > 0.02) == (act in ["dance", "cheer", "chat"]) and top < 0.3, "%s: up to %.2f tiles off the ground" % [act, top])
		ok((turned > 0) == (act == "dance"), "%s: only a dancer turns about" % act)
	ok(FestivalArt.mirth("dance", "a", 5.0) == FestivalArt.mirth("dance", "a", 5.0) and FestivalArt.mirth("dance", "a", 5.0) != FestivalArt.mirth("dance", "b", 5.0), "each keeps their own time, the same every time")


## The biggest crowd costs no more to ask for than a day's worth of walkers does twice over, and asked again in the same frame next to nothing.
func test_cost() -> void:
	var d := _fresh(5)
	var place := "kingshold"
	_at(d, place, 20.0)
	var m := GameTown.middle(place)
	GameVillagers.walkers_near(d, float(m.x), float(m.y), 30.0, 20.0)
	var fresh := 0
	var again := 0
	for i in 20:
		d.world_seconds += 0.1
		var t := Time.get_ticks_usec()
		GameVillagers.walkers_near(d, float(m.x), float(m.y), 30.0, GameDay.hour(d))
		fresh += Time.get_ticks_usec() - t
		t = Time.get_ticks_usec()
		GameVillagers.walkers_near(d, float(m.x), float(m.y), 30.0, GameDay.hour(d))
		again += Time.get_ticks_usec() - t
	print("  a frame's crowd: %d us, asked again %d us" % [fresh / 20, again / 20])
	ok(fresh / 20 < 12000 and again < fresh, "the crowd is cheap to ask for (%d us, then %d us)" % [fresh / 20, again / 20])
