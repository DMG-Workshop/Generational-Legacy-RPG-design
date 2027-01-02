## The two bands under the Deep, the Kindled Deep and the First Dark (data/world/under_below.json; GameUnderCut, GameUnderHeat): over many seeds the
## gap in the wyrm's lair is a tile of rock that was made a way and nothing else of the Deep is touched; what each way down needs, and that every way
## up is always open, from every place; a house that killed the wyrm before there was a gap finds it open; each band harder than the one above; the
## cracks are told of before they hurt, never kill, and are walked round or waited for by a route; the Sleeper's fight goes through its three Ages;
## its hoard; heirs who fall down there; creatures to attack in any house; riding; and no die of the family's is drawn.
## (That every place is reached, every errand ends and the rock can be dug is in test_game_underworld, test_game_under_tales and test_game_under_dig.)
## Run: godot --headless --path . -s res://tests/test_game_under_below.gd
extends SceneTree

const L := preload("res://core/game/game_under_land.gd")
const U := preload("res://core/game/game_underworld.gd")
const H := preload("res://core/game/game_under_heat.gd")
const SEEDS := 150
const FIRES := ["glass_fire", "ash_fire", "deep_fire"]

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
	ok(U.validate().is_empty() and GameUnderCut.validate().is_empty() and H.validate().is_empty(), "the data holds: %s" % str(U.validate() + GameUnderCut.validate() + H.validate()))
	test_gap()
	test_ways()
	test_never_stranded()
	test_old_house()
	test_harder()
	test_cracks_lie_right()
	test_heat_is_fair()
	test_heat_hurts_little()
	test_routes()
	test_sleeper()
	test_hoard()
	test_heirs()
	test_attack()
	test_riding()
	test_save()
	test_validators()
	print("under below tests: %d checks, %d failures" % [checks, fails])
	quit(1 if fails > 0 else 0)


func _fresh(seed_value: int = 21, level: int = 45) -> GameDynasty:
	var d := GameDynasty.new_game(seed_value, "Tess", "warrior", "faetouched", "human", GameSex.MALE, "runescribe")
	d.pending_event = {}
	d.heir.gold = 5000
	d.heir.level = level
	d.heir.hp = d.heir.max_hp()
	return d


## The heir on a way, or beside anything else, of a band, with nothing hunting them.
func _at(d: GameDynasty, band: String, kind: String, id: String, s: GameSandbox = null) -> GameSandbox:
	if s == null:
		s = GameSandbox.start(d)
	s.creatures.clear()
	var at: Vector2i = L.spot(d.seed_value, band, kind, id)["at"]
	if kind != "way":
		at = _beside(d.seed_value, band, at)
	U.set_down(s, band, at)
	s.denizens = []
	return s


func _cell(sv: int, band: String, t: Vector2i) -> String:
	return str(L.block_cells(sv, band, L.block_at(t.x, t.y)).get(GameInterior.key(t.x, t.y), ""))


func _beside(sv: int, band: String, at: Vector2i) -> Vector2i:
	for a in L.SIDES:
		if L.walkable(_cell(sv, band, at + a)):
			return at + a
	return at


func _light_fires(d: GameDynasty) -> void:
	for f in FIRES:
		U.find(d, "m:" + f)


# ---------------------------------------------------------------- the ways

func test_gap() -> void:
	var bad: Array = []
	for sv in range(1, SEEDS + 1):
		var spot := L.spot(sv, "deep", "way", "gap")
		if spot.is_empty():
			bad.append([sv, "none"])
			continue
		var at: Vector2i = spot["at"]
		var c: Dictionary = L.layout(sv, "deep")["caverns"][int(spot["cavern"])]
		var open := L.SIDES.filter(func(s): return L.walkable(_cell(sv, "deep", at + s))).size()
		if not bool(c["lair"]) or open != 1 or not _cell(sv, "deep", at).begins_with("uw_way"):
			bad.append([sv, at, open, _cell(sv, "deep", at)])
		if Vector2(L.spot(sv, "deep", "boss", "blind_wyrm")["at"]).distance_to(Vector2(at)) < 4.0:
			bad.append([sv, "under the wyrm's nose"])
		if sv % 40 == 0:
			L.forget_blocks()
	ok(bad.is_empty(), "over %d seeds the gap is one tile of the lair's wall, entered from one side: %s" % [SEEDS, str(bad.slice(0, 5))])


func test_ways() -> void:
	var d := _fresh(31)
	var s := _at(d, "deep", "way", "gap")
	ok(s.place_line().contains("Hot air"), "while the wyrm lives the gap says why it is shut: %s" % s.place_line())
	ok(not bool(s.use()["ok"]) and U.band(s) == "deep", "and there is no way through")
	U.find(d, "boss")
	ok(s.place_line().ends_with(U.hint(s)) and s.place_line().contains("Kindled Deep"), "with the wyrm dead it says where it leads: %s" % s.place_line())
	ok(bool(s.use()["ok"]) and U.band(s) == "kindled" and s.heir == L.spot(31, "kindled", "way", "gap_up")["at"], "Use climbs down to the foot of the climb")
	ok(bool(s.use()["ok"]) and U.band(s) == "deep" and s.heir == L.spot(31, "deep", "way", "gap")["at"], "and Use there climbs back to the same gap")
	_at(d, "kindled", "way", "banked", s)
	for i in FIRES.size():
		ok(s.place_line().contains("%d of 3" % i) and not bool(s.use()["ok"]), "%d fires: the door is shut and counts them: %s" % [i, s.place_line()])
		var at := s.heir
		_at(d, "kindled", "mark", FIRES[i], s)
		ok(bool(s.use()["ok"]) and U.found(d, "m:" + FIRES[i]), "Use at the bowl lights the %s" % FIRES[i])
		U.set_down(s, "kindled", at)
		s.denizens = []
	ok(bool(s.use()["ok"]) and U.band(s) == "first" and bool(s.use()["ok"]) and U.band(s) == "kindled", "with the three it opens, down and up")
	_at(d, "kindled", "way", "hoist", s)
	ok(s.place_line().contains("Ironford") and bool(s.use()["ok"]) and s.space == "world" and s.town_id() == "ironford", "the hoist comes up at Ironford")


## A heir who stands anywhere down there, having done nothing at all to open anything, can walk to a way up and take it, band by band to the sky.
func test_never_stranded() -> void:
	for sv in [3, 8, 21, 55, 89]:
		var d := _fresh(sv)
		var s := _at(d, "first", "thing", "sleeper_hoard")
		for band in ["first", "kindled"]:
			var up: String = {"first": "banked_up", "kindled": "hoist"}[band]
			var r := s.set_route(L.spot(sv, band, "way", up)["at"])
			var legs := 0
			while U.band(s) == band and s.heir != L.spot(sv, band, "way", up)["at"] and legs < 12:   # (a long way is walked in legs, by way of the caverns between)
				if not bool(r["ok"]):
					r = _leg(s, band, L.spot(sv, band, "way", up)["at"])
				while s.walk_one():
					s.denizens = []
				legs += 1
				r = s.set_route(L.spot(sv, band, "way", up)["at"])
			ok(s.heir == L.spot(sv, band, "way", up)["at"], "seed %d, %s: the way up is walked to" % [sv, band])
			U.set_down(s, band, L.spot(sv, band, "way", up)["at"])
			ok(bool(s.use()["ok"]), "seed %d, %s: and is open" % [sv, band])
		ok(s.space == "world", "seed %d: and the heir is under the sky" % sv)
	for w in L.data()["ways"]:
		var way: Dictionary = L.data()["ways"][w]
		if str(way["to"]) == "town" and str(w) != "lift":
			ok(not way.has("needs"), "%s needs nothing" % w)


## The next leg of a long way: the cells of the whole band are flooded from the end, and the heir walks the way the numbers fall.
func _leg(s: GameSandbox, band: String, to: Vector2i) -> Dictionary:
	var sv := s.d.seed_value
	var far := {to: 0}
	var queue: Array = [to]
	var i := 0
	while i < queue.size() and not far.has(s.heir):
		var c: Vector2i = queue[i]
		i += 1
		for a in L.SIDES:
			if not far.has(c + a) and L.walkable(_cell(sv, band, c + a)):
				far[c + a] = int(far[c]) + 1
				queue.append(c + a)
	var at := s.heir
	for n in 20:
		for a in L.SIDES:
			if far.has(at + a) and int(far[at + a]) < int(far.get(at, 1 << 30)):
				at += a
				break
	return s.set_route(at)


## A family that killed the wyrm before there was a gap: the same record, and the gap is open to it, and to an heir who comes after.
func test_old_house() -> void:
	var d := _fresh(44)
	d.under = {"seen": {"underground": [3, 4], "deep": [10, 11]}, "found": ["hold", "c:deep:0", "boss"], "marks": {"k:deep:blind_wyrm": d.world.year}, "errands": {"hold_older": {"state": "done", "progress": 1}}}
	var e := GameDynasty.from_dict(JSON.parse_string(JSON.stringify(d.to_save())))
	ok(e.under == d.under, "what it had saved is what it has")
	e.pending_event = {}
	var s := _at(e, "deep", "way", "gap")
	ok(bool(s.use()["ok"]) and U.band(s) == "kindled", "and it goes down by the gap")
	e.world.year += 200.0   # another wyrm has come, and the way stays known
	_at(e, "deep", "way", "gap", s)
	ok(not U.marked(e, "k", "deep", "blind_wyrm") and bool(s.use()["ok"]), "the gap stays open when in a later Age there is another wyrm")


func test_harder() -> void:
	var was := 0.0
	var line: Array = []
	for band in L.bands():
		var sum := 0.0
		var n := 0
		var d := _fresh(50, 30)
		for c in L.layout(50, band)["caverns"]:
			for s in L.layout(50, band)["spots"]:
				if str(s["kind"]) == "post" and int(s["cavern"]) == int(c["i"]):
					sum += GameUnderLife.level_of(L.land(str(c["land"])), d.heir.level, 0.5)
					n += 1
		ok(n >= 12 and sum / n > was, "%s: %d creatures, level %.1f on the average for a heir of 30" % [band, n, sum / n])
		was = sum / n
		line.append("%s %.1f" % [band, was])
	ok(GameUnderLife.boss_level(_fresh(50, 30), "first_sleeper") > GameUnderLife.boss_level(_fresh(50, 30)) + 5, "and the Sleeper is above the wyrm")
	print("  the creatures' levels for a heir of 30: %s; the wyrm %d, the Sleeper %d" % [", ".join(line), GameUnderLife.boss_level(_fresh(50, 30)), GameUnderLife.boss_level(_fresh(50, 30), "first_sleeper")])


# ---------------------------------------------------------------- the cracks

func test_cracks_lie_right() -> void:
	var blocked: Array = []
	var count := 0
	for sv in range(1, 41):
		var lay := L.layout(sv, "kindled")
		var ringed := lay["rings"] as Array
		ok(ringed.size() == 3, "seed %d: a ring round each of the three fires" % sv)
		var seen := {L.spot(sv, "kindled", "way", "gap_up")["at"]: true}   # every place but the fires can be walked to without a step on a crack
		var queue: Array = seen.keys()
		while not queue.is_empty():
			var t: Vector2i = queue.pop_back()
			for a in L.SIDES:
				var k := _cell(sv, "kindled", t + a)
				if H.is_vent(k):
					count += 1
				elif not seen.has(t + a) and L.walkable(k):
					seen[t + a] = true
					queue.append(t + a)
		for s in lay["spots"]:
			var near: bool = seen.has(s["at"]) or L.SIDES.any(func(a): return seen.has(s["at"] + a))
			var in_ring := ringed.any(func(r): return Vector2(r["at"] - s["at"]).length() <= 4.5)
			if not near and not in_ring:
				blocked.append([sv, s["kind"], s["id"]])
		for band in ["underground", "deep", "first"]:
			if sv <= 5 and H.in_band(band):
				ok(false, "%s has no cracks" % band)
		L.forget_blocks()
	ok(blocked.is_empty(), "the cracks block nothing but the way to the three fires: %s" % str(blocked.slice(0, 5)))
	ok(count > 2000, "and there are many (%d seen from beside them)" % count)


## Somebody who stands on a crack from the first moment to the last.
func test_heat_is_fair() -> void:
	for sv in [4, 21, 60]:
		var d := _fresh(sv)
		var s := _on_a_crack(d)
		var full := d.heir.hp
		var told := -1
		var first := -1
		var wounds := 0
		var was := full
		for i in int(H.cfg("beat")) * 5:
			s.log.clear()
			s.denizens = []
			s.step(1)
			if told < 0 and s.log.any(func(l): return str(l["text"]) == U.text("heat_warn")):
				told = s.tick
			if d.heir.hp < was:
				wounds += 1
				ok(H.state_at(s, s.heir.x, s.heir.y) == "burst", "seed %d: it hurts only as it bursts" % sv)
				ok(was - d.heir.hp <= ceili(d.heir.max_hp() * H.cfg("hurt")) and s.log.any(func(l): return str(l["text"]).contains("health lost")), "seed %d: by its share, and says so" % sv)
				if first < 0:
					first = s.tick
			was = d.heir.hp
		ok(told > 0 and first - told >= int(H.cfg("glow")) - 1, "seed %d: told at %d, first hurt at %d: a whole warning between them" % [sv, told, first])
		ok(wounds >= 3 and wounds <= 5, "seed %d: once in each turn (%d)" % [sv, wounds])


func _on_a_crack(d: GameDynasty) -> GameSandbox:
	var s := _at(d, "kindled", "mark", "deep_fire")
	var fire: Vector2i = L.spot(d.seed_value, "kindled", "mark", "deep_fire")["at"]
	for z in range(-3, 4):
		for x in range(-3, 4):
			if H.is_vent(_cell(d.seed_value, "kindled", fire + Vector2i(x, z))):
				U.set_down(s, "kindled", fire + Vector2i(x, z))
				s.denizens = []
				return s
	ok(false, "no crack round the fire")
	return s


func test_heat_hurts_little() -> void:
	var d := _fresh(21)
	var s := _on_a_crack(d)
	d.heir.hp = ceili(d.heir.max_hp() * 0.12)
	for i in int(H.cfg("beat")) * 6:
		s.denizens = []
		s.step(1)
	ok(d.state == "life" and d.heir.hp >= floori(d.heir.max_hp() * H.cfg("leave")), "never the last of their health (%d of %d)" % [d.heir.hp, d.heir.max_hp()])
	d.heir.hp = d.heir.max_hp()
	d.heir.unkillable = true
	ok(bool(U.command(d, {"do": "heat"})["ok"]) and d.heir.hp == d.heir.max_hp(), "and nothing to one who cannot be hurt")
	var a := _fresh(21)
	var b := _fresh(21)
	for e in [a, b]:
		ok(bool(GameReplay.apply(e, {"op": "under", "do": "heat"})["ok"]), "a replay plays a burst")
	ok(GameReplay.fingerprint(a) == GameReplay.fingerprint(b) and a.heir.hp < a.heir.max_hp(), "the same way twice")


## By a click: round the cracks where there is a way round, and where there is none (the rings) waiting at the edge till they are dark.
func test_routes() -> void:
	var s := _at(_fresh(21), "kindled", "way", "gap_up")
	var lay := L.layout(21, "kindled")
	var steps := 0
	var burnt := 0
	for c in lay["caverns"]:
		U.set_down(s, "kindled", Vector2i(c["c"]))
		s.denizens = []
		for q in lay["spots"]:
			if int(q["cavern"]) != int(c["i"]) or str(q["id"]) in FIRES or not bool(s.set_route(q["at"])["ok"]) or (not s.route.is_empty() and H.is_vent(_cell(21, "kindled", s.route.back()))):   # (but to what has cracks on every side)
				continue
			while s.walk_one():
				steps += 1
				s.denizens = []
				burnt += 1 if H.is_vent(_cell(21, "kindled", s.heir)) else 0
	ok(steps > 300 and burnt == 0, "%d steps by routes, %d of them on a crack" % [steps, burnt])
	for id in FIRES:
		var d := _fresh(21)
		s = _at(d, "kindled", "way", "gap_up")
		var c: Dictionary = lay["caverns"][int(L.spot(21, "kindled", "mark", id)["cavern"])]
		U.set_down(s, "kindled", Vector2i(c["c"]))
		s.denizens = []
		var goal := _beside(21, "kindled", L.spot(21, "kindled", "mark", id)["at"])
		for n in 2:
			ok(bool(s.set_route(goal)["ok"]), "%s: a click finds the way over the ring" % id)
			var waited := 0
			for i in 400:
				if s.route.is_empty():
					break
				s.denizens = []
				if H.holds(s):
					waited += 1
				else:
					s.walk_one()
				if i % 2 == 0:
					s.step(1)   # (a walker makes about eight steps a second, two in a tick)
			ok(s.heir == goal or n == 1, "%s: and the heir comes to the bowl (waited %d)" % [id, waited])
			goal = Vector2i(c["c"])
		ok(d.heir.hp == d.heir.max_hp(), "%s: there and back without a burn" % id)


# ---------------------------------------------------------------- the Sleeper

func test_sleeper() -> void:
	var d := _fresh(24, 64)
	var s := _at(d, "first", "boss", "first_sleeper")
	GameUnderLife.refresh(s, true)
	var a: Dictionary = s.denizens.filter(func(x): return bool(x["boss"]))[0]
	ok(GameUnderLife.begin(s, a) and d.battle.enemies.size() == 1 and str(d.battle.enemies[0]["name"]) == str(L.boss("first_sleeper")["name"]), "the Sleeper fights alone, by its name")
	var b := d.battle
	var ages := {1.0: ["The Age of Ice"], 0.6: ["The Age of Fire"], 0.3: ["Before Anybody", "The Crowd Remembers"]}
	var foe: Dictionary = b.enemies[0]
	foe["max_hp"] = 1000000
	for share in ages:
		var did := {}
		for r in 26:
			foe["hp"] = int(1000000 * share)
			b.statuses.erase("enemy:0")
			b.immune["enemy:0"] = 9
			for i in range(1, b.enemies.size()):
				b.enemies[i]["hp"] = 0
			d.heir.hp = 10000000
			b.heir_skip = false
			b.pass_turn()
			if r >= 3:   # (what was begun in the Age before may end in this one)
				for ev in b.events:
					if str(ev["type"]) == "signature" and str(ev["step"]) in ["wind", "strike"]:
						did[str(ev["name"])] = true
		ok(did.keys().all(func(n): return n in ages[share]) and did.size() == (ages[share] as Array).size(), "at %d%% of its health it does what belongs to that Age: %s" % [share * 100, did.keys()])
	ok(b.log.any(func(l): return str(l).contains("remembers fire")) and b.log.any(func(l): return str(l).contains("before anybody")), "and says when an Age ends")


func test_hoard() -> void:
	var d := _fresh(24, 64)
	var s := _at(d, "first", "thing", "sleeper_hoard")
	ok(not bool(s.use()["ok"]) and s.place_line().contains("sleeper"), "what the Ages left is guarded: %s" % s.place_line())
	U.set_down(s, "first", _beside(24, "first", L.spot(24, "first", "boss", "first_sleeper")["at"]))
	var a: Dictionary = s.denizens.filter(func(x): return bool(x["boss"]))[0]
	GameUnderLife.begin(s, a)
	d.battle.result = "victory"
	d.finish_battle()
	d.pending_event = {}
	s.after_fight()
	ok(U.found(d, "sleeper") and not U.found(d, "boss"), "the Sleeper's end is remembered, and is not the wyrm's")
	_at(d, "first", "thing", "sleeper_hoard", s)
	var g := d.heir.gold
	var r := s.use()
	ok(bool(r["ok"]) and d.heir.gold > g and "first_ember" in d.heir.inventory and GameCraft.have(d, "first_iron") >= 6, "then it is the house's: %s" % r["text"])
	ok(not bool(s.use()["ok"]), "once")


# ---------------------------------------------------------------- the rest of the game down there

func test_heirs() -> void:
	for band in ["kindled", "first"]:
		var d := _fresh(12)
		d.found_family()
		d.pending_event = {}
		var s := _at(d, band, "folk", "watch_keeper" if band == "kindled" else "first_voice")
		var e := GameDynasty.from_dict(JSON.parse_string(JSON.stringify(d.to_save())))
		var t := GameSandbox.start(e)
		ok(U.band(t) == band and t.heir == s.heir, "%s: a heir left there is found there again" % band)
		d._die("battle")
		s.step(2)
		ok(d.state == "succession" and not d.candidates.is_empty(), "%s: one who dies there is followed" % band)
		d.choose_heir(0)
		d.pending_event = {}
		ok(GameSandbox.start(d).space == "world" and not d.under.has("at"), "%s: by an heir above ground" % band)


func test_attack() -> void:
	for band in ["kindled", "first"]:
		for calm in [false, true]:
			var d := _fresh(77)
			if calm:
				d.creative = {"peaceful": true}
			var s := GameSandbox.start(d)
			var tag := "%s%s" % [band, " in a peaceful house" if calm else ""]
			var boss := false
			for sp in L.layout(77, band)["spots"]:
				if str(sp["kind"]) not in ["post", "boss"] or (str(sp["kind"]) == "post" and boss) or d.battle != null:
					continue
				U.set_down(s, band, _beside(77, band, sp["at"]))
				var near := s.denizens.filter(func(a): return str(a["key"]) == str(sp["key"]))
				ok(near.size() == 1, "%s: %s is there" % [tag, sp["key"]])
				if near.is_empty():
					continue
				var a: Dictionary = near[0]
				a["x"] = s.heir_point().x + 1.0
				a["z"] = s.heir_point().y
				s.denizens = [a]
				if calm:
					s.step(12)
					ok(d.battle == null, "%s: nothing there begins a fight" % tag)
					a = s.denizens[0]
					a["x"] = s.heir_point().x + 1.0
					a["z"] = s.heir_point().y
				var named := GameAttack.name_below(s, float(a["x"]), float(a["z"]))
				if GameMount.tameable(str(a["id"])) and not bool(a["boss"]):
					continue
				ok(GameAttack.can(named), "%s: %s can be attacked" % [tag, a["id"]])
				s.attack(named)
				ok(d.battle != null, "%s: and attacking it begins the fight" % tag)
				d.battle = null
				s.fight_foes = []
				if int(a["uid"]) % 7 == 6:
					break


func test_riding() -> void:
	var d := _fresh(33)
	d.house[GameHouse.RANCH] = 4
	d.heir.inventory.append(str(GameMount.setting("tack")))
	var e := GameRoster.add(d, "stoneback", "Rook")
	e["age"] = GameRanch.adult_at(e) - 0.1
	e["stage"] = "adult"
	e["mood"] = 80
	e["mounted"] = true
	GameMount.sync(d)
	var s := GameSandbox.start(d)
	s.creatures.clear()
	for band in ["kindled", "first"]:
		_at(d, band, "way", "hoist" if band == "kindled" else "banked_up", s)
		ok(GameMount.riding(s) == e, "%s: the heir rides there" % band)
		for i in int(GameMount.setting("warmup_steps")) + 2:
			s.denizens = []
			for a in L.SIDES:
				if L.walkable(_cell(33, band, s.heir + a)) and bool(s.move(a.x, a.y)["ok"]):
					break
		ok(GameMount.pace(s) < 1.0, "%s: and quicker than on foot (%.2f)" % [band, GameMount.pace(s)])
		ok(bool(s.dismount()["ok"]) and GameMount.ride(d, int(e["id"])) != "", "%s: gets down and up again" % band)
	# what a rider does too: a side step of the herds (GameUnderMount.places) is as before
	for band in ["kindled", "first"]:
		ok(GameUnderMount.places(33, band).is_empty(), "%s: no herds graze there" % band)


func test_save() -> void:
	var d := _fresh(5)
	var dice := d.rng.state
	var s := _at(d, "first", "way", "banked_up")
	for c in L.layout(5, "first")["caverns"]:
		U.set_down(s, "first", Vector2i(c["c"]))
		s.denizens = []
		s.step(3)
	ok(d.rng.state == dice, "no die of the family's is drawn by walking there")
	ok(d.battle != null or GameDynasty.from_dict(JSON.parse_string(JSON.stringify(d.to_save()))).under == d.under, "what was seen is saved as it was")


func test_validators() -> void:
	var dat := L.data()
	for how in [[dat["ways"]["gap_up"], "needs", ["boss"]], [dat["ways"]["gap"], "needs", ["nothing_there"]], [dat["ways"]["banked"], "way", "gap_up"], [dat["things"]["sleeper_hoard"], "gift", "no_such"], [dat["things"]["sleeper_hoard"], "of", "nobody"]]:
		var had: bool = how[0].has(how[1])
		var was: Variant = how[0].get(how[1])
		how[0][how[1]] = how[2]
		ok(not U.validate().is_empty(), "the check finds a wrong %s (%s)" % [how[1], how[2]])
		if had:
			how[0][how[1]] = was
		else:
			how[0].erase(how[1])
	for how in [["glow", 2], ["beat", 15], ["hurt", 0.6]]:
		var was: Variant = dat["heat"][how[0]]
		dat["heat"][how[0]] = how[1]
		ok(not H.validate().is_empty(), "the check finds cracks that are not fair (%s %s)" % how)
		dat["heat"][how[0]] = was
	var code: Variant = dat["cuts"]["deep"]["code"]
	dat["cuts"]["deep"]["code"] = "?"
	ok(not GameUnderCut.validate().is_empty(), "the check finds a gap in no cavern")
	dat["cuts"]["deep"]["code"] = code
	ok((U.validate() + H.validate() + GameUnderCut.validate()).is_empty(), "and nothing once it is whole")
