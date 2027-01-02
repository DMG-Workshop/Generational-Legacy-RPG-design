## The underworld as a place the heir walks (GameUnderLand, GameUnderworld, GameUnderLife, GameUnderFolk; data/world/underworld.json): over many
## seeds every way, person, landmark, thing to gather and creature's post of both bands can be walked to from every way in; the ground is the same
## however it is loaded; both ways in and every way out work; the heir who is left there is found there, and one who dies, grows old or retires there
## is followed by an heir above; walking pays its days; the followers come along; creatures, gathering, landmarks, errands, the hold's trade and the
## boss; the saved state is small, bounded and cleaned; and nothing draws the dynasty's dice.
## Run: godot --headless --path . -s res://tests/test_game_underworld.gd
extends SceneTree

const L := preload("res://core/game/game_under_land.gd")
const U := preload("res://core/game/game_underworld.gd")
const SEEDS := 60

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
	ok(U.validate().is_empty(), "the data holds: %s" % str(U.validate()))
	test_every_place_reached()
	test_ground_is_the_same()
	test_stair_in_and_out()
	test_shaft_in_and_out()
	test_lift_and_deep()
	test_left_and_found_again()
	test_generations()
	test_walking_pays_days()
	test_followers()
	test_routes()
	test_window()
	test_gathering()
	test_landmarks()
	test_creatures()
	test_fights()
	test_boss_and_hoard()
	test_errands()
	test_hold_trade()
	test_save_is_clean()
	test_replay()
	test_only_below()
	print("underworld tests: %d checks, %d failures" % [checks, fails])
	quit(1 if fails > 0 else 0)


func _fresh(seed_value: int = 21) -> GameDynasty:
	var d := GameDynasty.new_game(seed_value, "Tess", "warrior", "faetouched", "human", GameSex.MALE, "runescribe")
	d.pending_event = {}
	d.heir.gold = 5000
	return d


## A sandbox whose heir has come into the upper band by the miners' stair.
func _below(d: GameDynasty) -> GameSandbox:
	var s := GameSandbox.start(d)
	s.creatures.clear()
	_to_stair(s)
	s.use()
	return s


func _to_stair(s: GameSandbox) -> void:
	var place := U.stair_dungeon()
	var door: Dictionary = GameSpaces.space("world/" + place)["door"]
	s.outside = Vector2i(int(door["x"]), int(door["z"]))
	var last := GameDungeonFloors.last(place)
	s.change_floor(last, GameDungeonFloors.deep_stair(last), "")


func _put(s: GameSandbox, kind: String, id: String) -> void:
	var spot := L.spot(s.d.seed_value, U.band(s), kind, id)
	var at: Vector2i = spot["at"]
	if kind != "way":
		for a in L.SIDES:
			if L.walkable(str(L.block_cells(s.d.seed_value, U.band(s), L.block_at(at.x + a.x, at.y + a.y)).get(GameInterior.key(at.x + a.x, at.y + a.y), ""))):
				at += a
				break
	s.heir = at
	s.denizens = []
	U.arrive(s)
	s.denizens = []


# ---------------------------------------------------------------- the ground

func _all_cells(sv: int, band: String) -> Dictionary:
	var out := {}
	var n := int(L.setting("block"))
	var sz := L.size(band)
	for z in ceili(float(sz.y) / n):
		for x in ceili(float(sz.x) / n):
			out.merge(L.block_cells(sv, band, Vector2i(x, z)))
	return out


func _flood(cells: Dictionary, from: Vector2i) -> Dictionary:
	var seen := {from: true}
	var queue: Array = [from]
	var at := 0
	while at < queue.size():
		var c: Vector2i = queue[at]
		at += 1
		for s in L.SIDES:
			var q: Vector2i = c + s
			if not seen.has(q) and L.walkable(str(cells.get(GameInterior.key(q.x, q.y), ""))):
				seen[q] = true
				queue.append(q)
	return seen


## The band somebody lives in: the people of the second hold in the Deep, those of the watch and the voice below it.
func _folk_band(who: String) -> String:
	return "deep" if who.begins_with("still") else "kindled" if who.begins_with("watch") else "first" if who.begins_with("first") else "underground"


func test_every_place_reached() -> void:
	var lands := {"underground": {}, "deep": {}, "kindled": {}, "first": {}}
	var missed: Array = []
	var small := 1000000
	var worst := 0.0
	for sv in range(1, SEEDS + 1):
		for band in L.bands():
			var t := Time.get_ticks_usec()
			var lay := L.layout(sv, band)
			worst = maxf(worst, float(Time.get_ticks_usec() - t) / 1000.0)
			var cells := _all_cells(sv, band)
			var first: String = {"underground": "stair", "deep": "up", "kindled": "gap_up", "first": "banked_up"}[band]
			var got := _flood(cells, L.spot(sv, band, "way", first)["at"])
			small = mini(small, got.size())
			for s in lay["spots"]:
				var at: Vector2i = s["at"]
				var there := got.has(at)
				for a in L.SIDES:
					there = there or (str(s["kind"]) in ["folk", "node", "mark", "thing"] and got.has(at + a))
				if not there:
					missed.append([sv, band, s["kind"], s["id"], s["key"]])
			for c in lay["caverns"]:
				lands[band][str(c["land"])] = true
				if not got.has(Vector2i(c["c"])):
					missed.append([sv, band, "cavern", c["name"]])
			var need: Array = {
				"underground": [["way", "shaft"], ["way", "stair"], ["way", "lift"], ["way", "down"], ["thing", "camp_fire"]],
				"deep": [["way", "up"], ["way", "gap"], ["boss", "blind_wyrm"], ["thing", "wyrm_hoard"], ["thing", "listening_glass"]],
				"kindled": [["way", "gap_up"], ["way", "banked"], ["way", "hoist"], ["mark", "glass_fire"], ["mark", "ash_fire"], ["mark", "deep_fire"]],
				"first": [["way", "banked_up"], ["boss", "first_sleeper"], ["thing", "sleeper_hoard"]]}[band]
			for w in U.data()["folk"]:
				if band == _folk_band(str(w)):
					need.append(["folk", w])
			for m in U.data()["landmarks"]:
				var codes: Array = (lay["caverns"] as Array).map(func(c): return str(c["code"]))
				if str(U.data()["landmarks"][m]["cavern"]) in codes:
					need.append(["mark", m])
			for q in need:
				if L.spot(sv, band, q[0], q[1]).is_empty():
					missed.append([sv, band, "no such", q])
			var names: Array = (lay["caverns"] as Array).map(func(c): return str(c["name"]))
			var apart := {}
			for n in names:
				apart[n] = true
			if apart.size() != names.size():
				missed.append([sv, band, "two caverns of one name", names])
		L.forget_blocks()
	ok(missed.is_empty(), "over %d seeds every place of the four bands is there and can be walked to (%d missed: %s)" % [SEEDS, missed.size(), str(missed.slice(0, 6))])
	ok(lands.values().all(func(x): return x.size() >= 3), "each band has three lands or more: %s" % str(lands))
	ok(small > 4000, "and there is room to walk: %d tiles at the least" % small)
	print("  smallest walkable band %d tiles, slowest plan %.1f ms" % [small, worst])


func test_ground_is_the_same() -> void:
	var a := _all_cells(5, "deep")
	L.reset()
	var b := {}
	for z in range(ceili(float(L.size("deep").y) / 16.0) - 1, -1, -1):   # (the other way round, from nothing)
		for x in range(12, -1, -1):
			b.merge(L.block_cells(5, "deep", Vector2i(x, z)))
	ok(a.size() == b.size() and a.keys().all(func(k): return a[k] == b.get(k)), "the ground does not depend on the order it is loaded in")
	ok(str(L.layout(5, "deep")["caverns"]) != str(L.layout(6, "deep")["caverns"]), "and another seed has other ground")


# ---------------------------------------------------------------- in and out

func test_stair_in_and_out() -> void:
	for sv in [21, 3, 8, 13, 34]:
		var d := _fresh(sv)
		var s := GameSandbox.start(d)
		s.creatures.clear()
		_to_stair(s)
		ok(s.place_line().contains("warm wind"), "seed %d: the last floor tells of the stair that goes on" % sv)
		var last := s.space
		var out: Vector2i = GameDungeonFloors.stairs(last)["out"]
		ok(s.heir != out and str(s.interior[GameInterior.key(s.heir.x, s.heir.y)]) == GameDungeonFloors.DOWN, "seed %d: it is a stair of its own, not the way out" % sv)
		var from := GameInterior.entry()
		ok(not GamePath.find(s.floor_ground(), Vector3i(from.x, -1, from.y), Vector3i(s.heir.x, -1, s.heir.y))["path"].is_empty(), "seed %d: and can be walked to from the floor's way in" % sv)
		ok(bool(s.use()["ok"]) and U.band(s) == "underground", "seed %d: Use goes down into the underworld" % sv)
		ok(U.cavern(s)["code"] == "T" and s.place_line().contains("miners' stair"), "seed %d: at the foot of the stair, and told how to go back" % sv)
		ok(bool(s.use()["ok"]) and s.space == last and s.heir == GameDungeonFloors.deep_stair(last), "seed %d: Use there goes back up to the same stair" % sv)
		s.heir = out
		s.use()
		ok(s.space == "world" and d.under.get("at", {}).is_empty(), "seed %d: and from that floor out to the open sky" % sv)


func test_shaft_in_and_out() -> void:
	var d := _fresh(7)
	var s := GameSandbox.start(d)
	s.creatures.clear()
	var home := s.heir
	d.mine = {GameDelve.site(): {"mines": [{"x": home.x, "z": home.y, "kind": "shaft", "gen": 1}]}}
	ok(not U.at_head(s) and U.shaft_head(d) == U.NOWHERE, "a mine that has not broken through is only a mine")
	d.mine[GameDelve.site()]["gateways"] = [{"region": GameMine.region_key(home.x, home.y), "at": [home.x + 1, 330, home.y]}]
	ok(U.at_head(s) and s.place_line() == U.text("hint_mine_head"), "the mine that broke through says at its head that it goes on down")
	ok(bool(s.use()["ok"]) and U.cavern(s)["code"] == "A", "Use goes straight down it to the shaft's foot")
	ok(bool(s.use()["ok"]) and s.space == "world" and s.heir == home, "and up again to the mine's head")
	ok(bool(s.mine_action(0, 1)["ok"]) and GameDelve.in_mine(s), "Dig still goes into the mine")
	s.delve_y = 330
	s.heir = home + Vector2i(1, 0)
	ok(U.at_gateway(s) and bool(s.use()["ok"]) and U.cavern(s)["code"] == "A", "and in the mine, the cell that broke through leads down")
	s.leave()
	ok(s.space == "world" and s.heir == home and s.delve_y == 0, "out by the shaft from there too")
	# somebody who came by the stair finds the shaft shut until the family has dug it
	var e := _below(_fresh(9))
	_put(e, "way", "shaft")
	ok(not bool(e.use()["ok"]) and U.here(e), "with no mine of the family's there is no way up the shaft yet")
	# a mine far from the gateway is not its head
	var f := _fresh(7)
	f.mine = {GameDelve.site(): {"mines": [{"x": home.x + 400, "z": home.y, "kind": "shaft", "gen": 1}], "gateways": [{"region": "0,0", "at": [home.x, 330, home.y]}]}}
	ok(U.shaft_head(f) == home, "a gateway under no mine of theirs comes up at its own column")


func test_lift_and_deep() -> void:
	var s := _below(_fresh(4))
	ok(not U.found(s.d, "hold"), "the hold is not known at first")
	_put(s, "way", "lift")
	ok(U.found(s.d, "hold") and GameFrontier.hold_open(s.d), "walking into the hall opens the hold to the house")
	ok(bool(s.use()["ok"]) and s.space == "world" and s.town_id() == "ironford", "and its lift comes up at Ironford (%s)" % s.town_id())
	var t := _below(_fresh(4))
	_put(t, "way", "down")
	ok(t.place_line().contains("level"), "the long drop warns how strong the Deep is: %s" % t.place_line())
	t.use()
	ok(U.band(t) == "deep" and U.cavern(t)["code"] == "L", "and leads down")
	t.use()
	ok(U.band(t) == "underground" and U.cavern(t)["code"] == "D", "and up again")


func test_left_and_found_again() -> void:
	var d := _fresh(11)
	var s := _below(d)
	_put(s, "thing", "camp_fire")
	var at := s.heir
	var e := GameDynasty.from_dict(JSON.parse_string(JSON.stringify(d.to_save())))
	ok(e.under == d.under, "what is known of the underworld saves and loads as it was")
	var t := GameSandbox.start(e)
	ok(U.here(t) and t.heir == at and not t.interior.is_empty(), "a heir left below is found there again")
	e.world.visit("ironford" if str(e.world.location) != "ironford" else "oakhollow")
	ok(GameSandbox.start(e).space == "world", "one who has gone somewhere else by the map is above ground")
	d.under["at"]["x"] = 2
	d.under["at"]["z"] = 2
	var r := GameSandbox.start(d)
	ok(U.here(r) and GameInterior.passable(r.interior, r.heir.x, r.heir.y), "a place inside the rock is put right")


func test_generations() -> void:
	for how in ["retires", "dies", "grows old"]:
		var d := _fresh(12)
		d.found_family()
		d.pending_event = {}
		var s := _below(d)
		if how == "retires":
			d.heir.age = d.heir.midlife_age() + 1
			d.retire()
		elif how == "dies":
			d._die("battle")
		else:
			d.heir.age = 400
			d.rest_for(1.0)
		ok(d.state != "life", "the heir %s below" % how)
		s.step(2)
		ok(d.state == "succession" and not d.candidates.is_empty(), "somebody follows them (%s)" % how)
		if not d.candidates.is_empty():
			d.choose_heir(0)
			d.pending_event = {}
			var t := GameSandbox.start(d)
			ok(d.state == "life" and t.space == "world" and not d.under.has("at"), "and the next heir begins above ground (%s)" % how)


func test_walking_pays_days() -> void:
	var s := _below(_fresh(14))
	s.d.world_seconds += 1.0
	GameClock.feed(s.d, 0.5)
	var before := s.d.world.year + s.d.clock_carry
	var steps := 0
	for i in 40:
		for dir in L.SIDES:
			if bool(s.move(dir.x, dir.y)["ok"]):
				steps += 1
				break
	var days := (s.d.world.year + s.d.clock_carry - before) * GameTravelTime.days_per_year()
	var want := float(steps) * GameTravelTime.ride_days_per_tile(1.0) * GameCarry.pace(s.d.heir)
	ok(steps == 40 and absf(days - want) < want * 0.05, "%d tiles cost %.2f days, as on the open ground (%.2f)" % [steps, days, want])


func test_followers() -> void:
	var d := _fresh(15)
	d.house[GameHouse.RANCH] = 3
	for id in ["bren_cask", "sera_lind"]:
		if not GameParty.def(id).is_empty():
			d.party.members.append({"id": id, "name": GameParty.def(id)["name"], "hp": 9999, "mp": 0, "level": 40, "gen": 1, "due": 0.0, "battles": 0, "hired_gen": 1, "diseases": []})
	var beast := GameRoster.add(d, "ogre", "Brakk")
	beast["age"] = GameRanch.egg_years(beast) + float(GameRanch.size_of("ogre")["young"]) + 0.5
	beast["stage"] = GameRanch.stage_at(beast, float(beast["age"]))
	GameCreatureAllies.set_follow(d, int(beast["id"]), true)
	d.undead.append({"id": d._take_id(), "species": "skeleton", "name": "Risen", "until": d.world.year + 40.0})
	var s := _below(d)
	ok(not s.companions.is_empty() and s.companions.size() == d.party.members.size(), "the party is below with the heir")
	ok(s.kept_walkers.size() == 1 and s.dead_inside.size() == 1, "and so are the kept creature and the raised dead")
	s.denizens = []
	s.set_route(Vector2i(U.cavern(s)["c"]))
	while s.walk_one():
		s.denizens = []
		s.step(3)
	s.denizens = []
	for i in 40:
		s.denizens = []
		s.step()
	for a in s.companions + s.followers():
		ok(s.floor_ok(float(a["x"]), float(a["z"])) and Vector2(float(a["x"]), float(a["z"])).distance_to(s.heir_point()) < 8.0, "%s keeps up, on ground it can stand on" % a["id"])
	U.leave(s, "stair")
	ok(s.companions.size() == d.party.members.size() and GameDungeons.is_dungeon(s.space), "all go back up together")
	ok(not s.in_building(), "a big creature fits here")
	ok(not bool(s.dig(3)["ok"]) and not bool(s.chop()["ok"]) and not bool(s.fish()["ok"]) and not bool(s.climb(1)["ok"]), "what is done on the open ground is not done here")


func test_routes() -> void:
	var s := _below(_fresh(16))
	s.denizens = []
	var c: Vector2 = U.cavern(s)["c"]
	var r := s.set_route(Vector2i(c))
	ok(bool(r["ok"]) and int(r["steps"]) > 3, "a click walks there")
	while s.walk_one():
		s.denizens = []
	ok(s.heir == Vector2i(c), "to the very tile")
	ok(not bool(s.set_route(Vector2i(-50, -50))["ok"]), "but not into the rock")


func test_window() -> void:
	var d := _fresh(17)
	var s := _below(d)
	var most := 0
	var worst := 0.0
	var lay := L.layout(17, "underground")
	for c in lay["caverns"]:   # through every cavern, a block at a time
		s.heir = Vector2i(c["c"])
		var t := Time.get_ticks_usec()
		U.arrive(s)
		worst = maxf(worst, float(Time.get_ticks_usec() - t) / 1000.0)
		most = maxi(most, s.interior.size())
		ok(s.interior.has(GameInterior.key(s.heir.x, s.heir.y)), "there is ground under the heir")
	ok(most <= 25 * 256, "never more than the blocks round the heir are held (%d cells)" % most)
	ok(s.denizens.size() < 40, "nor more creatures than live near (%d)" % s.denizens.size())
	ok(d.under["seen"]["underground"].size() <= 130 and d.under["found"].size() <= 40, "what is remembered is bounded")
	print("  window: %d cells at the most, a whole new window %.1f ms" % [most, worst])


# ---------------------------------------------------------------- things and creatures

func test_gathering() -> void:
	var d := _fresh(18)
	var s := _below(d)
	var done := {}
	for sp in L.layout(18, "underground")["spots"]:
		if str(sp["kind"]) != "node" or done.has(str(sp["id"])):
			continue
		done[str(sp["id"])] = true
		s.heir = Vector2i.ZERO
		for a in L.SIDES:
			var q: Vector2i = sp["at"] + a
			if L.walkable(str(L.block_cells(18, "underground", L.block_at(q.x, q.y)).get(GameInterior.key(q.x, q.y), ""))):
				s.heir = q
		U.arrive(s)
		if U.usable(s).get("key", "") != sp["key"]:
			continue
		ok(s.place_line().contains(str(U.data()["finds"][sp["id"]]["name"])), "%s is named" % sp["id"])
		var had := JSON.stringify(d.stores) + str(d.heir.gold)
		ok(bool(s.use()["ok"]) and JSON.stringify(d.stores) + str(d.heir.gold) != had, "%s gives something" % sp["id"])
		ok(GameInterior.passable(s.interior, sp["at"].x, sp["at"].y) and U.usable(s).get("key", "") != sp["key"], "and is gone for now")
		ok(not bool(U.command(d, {"do": "take", "band": "underground", "key": sp["key"]})["ok"]), "it is not given twice")
	ok(done.size() >= 4, "there are many kinds of thing (%s)" % str(done.keys()))
	var key: String = d.under["marks"].keys()[0]
	d.world.year += float(L.setting("gather_years")) + 0.1
	ok(not U.marked(d, "g", "underground", key.get_slice(":", 2)), "a year on it has grown back")


func test_landmarks() -> void:
	var d := _fresh(19)
	var s := _below(d)
	_put(s, "mark", "stranded_boat")
	var g := d.heir.gold
	var r := s.use()
	ok(bool(r["ok"]) and U.found(d, "m:stranded_boat") and d.heir.gold > g, "a landmark is found, and pays once: %s" % r["text"])
	g = d.heir.gold
	ok(bool(s.use()["ok"]) and d.heir.gold == g, "after that it is only looked at")


func test_creatures() -> void:
	var d := _fresh(22)
	d.heir.level = 25
	var s := _below(d)
	var kinds := {}
	for band in L.bands():
		for c in L.layout(22, band)["caverns"]:
			U.set_down(s, band, Vector2i(c["c"]))
			for a in s.denizens:
				ok(GameInterior.passable(s.interior, floori(float(a["x"])), floori(float(a["z"]))), "%s stands on open ground" % a["id"])
				kinds[str(a["id"])] = true
				if not bool(a["boss"]):
					ok(int(a["level"]) >= (10 if band == "underground" else 20), "a %s of the %s is level %d" % [a["id"], band, a["level"]])
	for k in ["cave_lurker", "spore_shambler", "blind_crab", "deep_hound", "ember_salamander", "blind_wyrm"]:
		ok(kinds.has(k), "a %s lives there" % k)
	ok(GameSpawn.wild().all(func(c): return not bool(c.get("under", false))), "and nowhere above ground")
	# they act, keep to the ground and hunt
	U.set_down(s, "underground", L.spot(22, "underground", "way", "stair")["at"])
	for i in 200:
		s.step()
		for a in s.denizens:
			if not GameInterior.passable(s.interior, floori(float(a["x"])), floori(float(a["z"]))):
				ok(false, "%s walked into a wall" % a["id"])
				return
		if d.battle != null:
			break


func _start_fight(s: GameSandbox, boss: bool = false) -> Dictionary:
	for c in L.layout(s.d.seed_value, U.band(s))["caverns"]:
		U.set_down(s, U.band(s), Vector2i(c["c"]))
		for a in s.denizens:
			if bool(a["boss"]) == boss:
				s.heir = Vector2i(floori(float(a["x"])), floori(float(a["z"])))
				a["mode"] = "chase"
				if GameUnderLife.contact(s):
					return s.fight_foes[0]
	return {}


func test_fights() -> void:
	var d := _fresh(23)
	d.heir.level = 20
	var s := _below(d)
	var a := _start_fight(s)
	ok(not a.is_empty() and d.battle != null and d.battle.enemies.size() == s.fight_foes.size(), "a hunter that reaches the heir fights them")
	ok(int(d.battle.enemies[0]["level"]) == int(a["level"]), "at its own level")
	d.battle.result = "victory"
	d.finish_battle()
	s.after_fight()
	ok(U.here(s) and U.marked(d, "k", "underground", str(a["key"])), "beaten, it stays away")
	U.set_down(s, U.band(s), s.heir)
	ok(not s.denizens.any(func(x): return x["key"] == a["key"]), "for years")
	d.world.year += float(L.setting("foe_years")) + 0.1
	U.set_down(s, U.band(s), s.heir)
	ok(s.denizens.any(func(x): return x["key"] == a["key"]), "and then one is there again")
	d.pending_event = {}
	a = _start_fight(s)
	d.battle.result = "fled"
	d.finish_battle()
	s.after_fight()
	ok(U.here(s) and GameInterior.passable(s.interior, s.heir.x, s.heir.y), "one who flees is still below, on open ground")
	ok(s.denizens.all(func(x): return Vector2(float(x["x"]), float(x["z"])).distance_to(s.heir_point()) > 6.0) and d.sandbox_escape.is_empty(), "with nothing near")


func test_boss_and_hoard() -> void:
	var d := _fresh(24)
	d.heir.level = 45
	var s := _below(d)
	U.set_down(s, "deep", L.spot(24, "deep", "way", "up")["at"])
	_put(s, "thing", "wyrm_hoard")
	ok(not bool(s.use()["ok"]), "the hoard is guarded while the wyrm lives")
	var a := _start_fight(s, true)
	ok(not a.is_empty() and d.battle.enemies.size() == 1 and str(d.battle.enemies[0]["name"]) == str(U.data()["boss"]["name"]), "the wyrm fights alone, by its name")
	d.battle.result = "victory"
	d.finish_battle()
	d.pending_event = {}
	s.after_fight()
	_put(s, "thing", "wyrm_hoard")
	var g := d.heir.gold
	ok(bool(s.use()["ok"]) and d.heir.gold > g and GameCraft.have(d, "starmetal") >= 3, "the hoard is the house's when it is dead")
	ok(not bool(s.use()["ok"]), "once")
	d.world.year += 10.0
	ok(U.marked(d, "k", "deep", "blind_wyrm"), "and it does not come back soon")
	d.world.year += 60.0
	ok(not U.marked(d, "k", "deep", "blind_wyrm"), "but in a later Age there is another")


# ---------------------------------------------------------------- people

func test_errands() -> void:
	var d := _fresh(25)
	var s := _below(d)
	for who in U.data()["folk"]:
		var lives := _folk_band(str(who))
		if U.band(s) != lives:
			U.arrive_by(s, lives, {"deep": "up", "kindled": "gap_up", "first": "banked_up"}[lives])
		_put(s, "folk", who)
		var r := s.use()
		ok(bool(r["ok"]) and str(r.get("folk", "")) == who and str(r["text"]).length() > 12, "%s speaks: %s" % [who, r["text"]])
	for id in U.data()["errands"]:
		var e: Dictionary = GameUnderFolk.errand(id)
		if e.has("steps"):   # (tests/test_game_under_tales.gd)
			continue
		var who := ""
		for f in U.data()["folk"]:
			if id in GameUnderFolk.def(f).get("errands", []):
				who = f
		for before in GameUnderFolk.def(who)["errands"]:
			if before == id:
				break
			GameUnderFolk._put(d, before, "done", 1)
		ok(not bool(U.command(d, {"do": "folk", "who": who, "id": "pay:" + id})["ok"]), "%s is not paid before it is taken" % id)
		ok(bool(U.command(d, {"do": "folk", "who": who, "id": "take:" + id})["ok"]) and GameUnderFolk.state(d, id) == "taken", "%s is taken" % id)
		ok(not bool(U.command(d, {"do": "folk", "who": who, "id": "pay:" + id})["ok"]), "%s is not paid before it is done" % id)
		match str(e["kind"]):
			"kill":
				for i in int(e["count"]):
					GameUnderFolk.on_kill(d, str(e["targets"][0]))
			"bring":
				GameCraft.add_material(d, str(e["material"]), int(e["count"]))
			"find":
				U._look(d, str(e["mark"]))
		var g := d.heir.gold
		var r := U.command(d, {"do": "folk", "who": who, "id": "pay:" + id})
		ok(bool(r["ok"]) and d.heir.gold > g and GameUnderFolk.state(d, id) == "done", "%s is done and paid" % id)
		ok(not bool(U.command(d, {"do": "folk", "who": who, "id": "pay:" + id})["ok"]), "%s is paid once" % id)
	ok(GameFrontier.standing(d) > 0, "and the hold thinks better of the house")
	d.heir.hp = 1
	ok(bool(U.command(d, {"do": "folk", "who": "camp_keeper", "id": "rest"})["ok"]) and d.heir.hp == d.heir.max_hp(), "a bed at the camp heals")


func test_hold_trade() -> void:
	var d := _fresh(26)
	var s := _below(d)
	ok(GameFrontier.trade_error(d) != "", "no trade before the hall is found")
	_put(s, "folk", "hold_trader")
	ok(GameUnderFolk.at_hold(d) and GameFrontier.trade_error(d) == "", "in the hall the whole trade of the Frontier panel is open")
	var opts := GameUnderFolk.options(d, "hold_trader")
	ok(opts.size() >= (GameFrontier.data()["hold"]["wares"] as Array).size(), "and its trader offers every ware")
	var g := d.heir.gold
	var mat := str(GameFrontier.data()["hold"]["wares"][0]["material"])
	var had := GameCraft.have(d, mat)
	var price := GameFrontier.ware_price(d, 0)
	ok(bool(U.command(d, {"do": "folk", "who": "hold_trader", "id": "buy:0"})["ok"]) and d.heir.gold == g - price and GameCraft.have(d, mat) > had, "at the same price")
	var buys: String = GameFrontier.data()["hold"]["buys"].keys()[0]
	GameCraft.add_material(d, buys, 5)
	g = d.heir.gold
	ok(bool(U.command(d, {"do": "folk", "who": "hold_trader", "id": "sell:" + buys})["ok"]) and d.heir.gold > g, "and buys what the house brings")


# ---------------------------------------------------------------- the save, the replay, the rest of the game

func test_save_is_clean() -> void:
	var d := _fresh(27)
	ok(not d.to_save().has("under"), "a house that never went below saves nothing of it")
	ok(GameDynasty.from_dict(d.to_save()).under.is_empty(), "and an old save loads")
	for bad in [null, 5, "x", [], {"at": 3, "seen": [], "found": {}, "marks": 1, "errands": "a"}, {"at": {"band": "nowhere", "x": 1, "z": 1, "gen": 1, "place": "a", "ox": 0, "oz": 0}},
			{"at": {"band": "deep", "x": NAN, "z": 1, "gen": 1, "place": "a", "ox": 0, "oz": 0}}, {"seen": {"deep": [-1, 99999, "a", INF]}}, {"found": ["c:deep:99", "m:nobody", 4]},
			{"marks": {"k:deep": 1.0, "x:deep:a": 1.0, "k:deep:a": NAN}}, {"errands": {"nobody": {}, "hold_wyrm": {"state": "gone"}}}]:
		ok(U.load_state(bad).is_empty(), "a damaged record is dropped: %s" % str(bad))
	var full := {"seen": {}, "found": [], "marks": {}, "errands": {}}
	for band in L.bands():
		full["seen"][band] = range(ceili(L.size(band).x / 16.0) * ceili(L.size(band).y / 16.0))
		for i in L.layout(27, band)["caverns"].size():
			full["found"].append("c:%s:%d" % [band, i])
		for s in L.layout(27, band)["spots"]:
			if str(s["kind"]) in ["node", "post"]:
				full["marks"][U.mark_key("k", band, str(s["key"]))] = 12.5
	for id in U.data()["errands"]:
		full["errands"][id] = {"state": "done", "progress": 1}
		if GameUnderFolk.errand(id).has("steps"):
			full["errands"][id]["pick"] = GameUnderFolk.errand(id)["endings"].keys()[-1]
	ok(U.load_state(full)["marks"].size() == full["marks"].size(), "every mark there can be is kept")
	ok(U.load_state(full)["found"].size() == full["found"].size() and U.load_state(full)["seen"]["deep"].size() == full["seen"]["deep"].size(), "and every cavern and block, those of the added ground too")
	var size := JSON.stringify(full).length()
	ok(size < 12000, "with everything seen, found, killed and done the record is %d letters" % size)
	print("  the largest record: %d letters of a save" % size)


func test_replay() -> void:
	var key := ""
	for s in L.layout(28, "underground")["spots"]:
		if str(s["kind"]) == "node":
			key = str(s["key"])
	var a := _fresh(28)
	var b := _fresh(28)
	for d in [a, b]:
		for cmd in [{"op": "under", "do": "take", "band": "underground", "key": key}, {"op": "under", "do": "folk", "who": "camp_keeper", "id": "take:camp_herb"}, {"op": "under", "do": "folk", "who": "camp_keeper", "id": "rest"}]:
			var r: Dictionary = GameReplay.apply(d, cmd)
			ok(bool(r["ok"]), "the replay plays %s (%s)" % [cmd, r["error"]])
	ok(GameReplay.fingerprint(a) == GameReplay.fingerprint(b), "and ends the same way twice")
	ok(not bool(GameReplay.apply(a, {"op": "under", "do": 4})["ok"]) and not bool(GameReplay.apply(a, {"op": "under", "do": "take", "band": "x", "key": "y"})["ok"]), "nonsense is turned away")


func test_only_below() -> void:
	var d := _fresh(29)
	var before := d.rng.state
	var s := _below(d)
	_put(s, "mark", "miners_wall")
	for i in 30:
		s.step()
		if d.battle != null:
			break
	if d.battle == null:
		ok(d.rng.state == before, "nothing below draws the dynasty's dice")
	for era in [1, 50, 300, 700]:
		d.gen = era
		ok(GameData.creatures.all(func(c): return not (bool(c.get("under", false)) and GameEvents._in_era(d, c))), "no event of the year %d calls one of its creatures" % era)
