## The life of a realm's arrival ground (GameRealmLife; data/world/realm_life.json): every realm has wildlife that stands on the floor and acts there, a fight
## begun by a hunter that reaches the heir counts for the warden's errand, the warden gives one small quest (a kill or a relic) that is taken, counted, paid once and
## carried by the family, the state saves and loads clean (an old save, a corrupt value), no die of the dynasty's is drawn by the floor, and the autopilot never meets it.
## Run: godot --headless --path . -s res://tests/test_game_realm_life.gd
extends SceneTree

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
	test_data()
	test_floor()
	test_wildlife_acts()
	test_fight_counts()
	test_kill_quest()
	test_relic_quest()
	test_save()
	test_autopilot_never_meets_it()
	print("realm life tests: %d checks, %d failures" % [checks, fails])
	quit(1 if fails > 0 else 0)


func _fresh(seed_value: int = 21) -> GameDynasty:
	var d := GameDynasty.new_game(seed_value, "Tess", "warrior", "faetouched", "human", GameSex.MALE, "runescribe")
	d.pending_event = {}
	d.heir.gold = 5000
	return d


## A sandbox standing on a realm's floor (through the gate, which is mended).
func _in(d: GameDynasty, realm: String) -> GameSandbox:
	var gate := GameGates.gate_of_realm(realm)
	var f: Dictionary = d.gates.get("fixed", {})
	for i in GameGates.slot_count(gate):
		f["%s:%d" % [gate, i]] = 0
	d.gates["fixed"] = f
	var s := GameSandbox.start(d)
	s.creatures.clear()
	s.heir = GameGates.front_of(d, gate)
	var r := s.step_through(gate, "realm:" + realm)
	ok(bool(r["ok"]) and s.realm_here() == realm, "%s: through the gate onto the floor" % realm)
	return s


func _realms() -> Array:
	var out: Array = []
	for r in GameRealms.ids():
		if GameRealms.gateable(str(r)):
			out.append(str(r))
	return out


func test_data() -> void:
	ok(GameRealmLife.validate().is_empty(), "realm_life.json is sound: %s" % str(GameRealmLife.validate()))
	ok(GameRealmLife.realms() == _realms().duplicate() or GameRealmLife.realms().size() == _realms().size(), "every realm with a gate has a life (%d)" % GameRealmLife.realms().size())
	var kinds := {}
	for r in _realms():
		kinds[str(GameRealmLife.quest(r)["kind"])] = true
		ok(GameRealmLife.wildlife(r).size() >= 2, "%s: wildlife listed" % r)
	ok(kinds.has("kill") and kinds.has("relic"), "the small quests are of two kinds, a hunt and a thing to find")
	# a broken data file is caught
	var saved := GameRealmLife._cache
	GameRealmLife._cache = saved.duplicate(true)
	GameRealmLife._cache["realms"]["verdant"]["quest"]["targets"] = ["wolf"]
	ok(not GameRealmLife.validate().is_empty(), "a quest that hunts a creature not on the floor is refused")
	GameRealmLife._cache = saved.duplicate(true)
	GameRealmLife._cache["realms"]["hollow"]["wildlife"] = ["hollow_king", "ghoul"]
	ok(not GameRealmLife.validate().is_empty(), "a legend is not wildlife")
	GameRealmLife._cache = saved.duplicate(true)
	GameRealmLife._cache["realms"]["void"]["warden"]["at"] = [40, 40]
	ok(not GameRealmLife.validate().is_empty(), "a warden standing in the wall is refused")
	GameRealmLife._cache = saved


func test_floor() -> void:
	var d := _fresh()
	for r in _realms():
		var cells := GameGates.arrival_cells(r)
		var wc := GameRealmLife.warden_cell(r)
		ok(str(cells.get(GameInterior.key(wc.x, wc.y), "")) == "floor" and GameInterior.reachable(cells).has(GameInterior.key(wc.x, wc.y)), "%s: the warden stands on a floor tile that can be walked to" % r)
		ok(not GameRealmLife.warden_near(r, 0, 0), "%s: the way in is out of the warden's reach (using it still goes back)" % r)
		var rc := GameRealmLife.relic_cell(r)
		if str(GameRealmLife.quest(r)["kind"]) == "relic":
			ok(str(cells.get(GameInterior.key(rc.x, rc.y), "")) == "floor" and Vector2(rc).length() >= float(GameRealmLife.setting("relic_min_distance")), "%s: the relic lies on a far floor tile" % r)
			ok(GameRealmLife.relic_cell(r) == rc, "%s: and in the same place every time" % r)
		var s := _in(d, r)
		var want := GameGates.arrival_creatures(d, r)
		ok(s.denizens.size() == want.size() and not want.is_empty(), "%s: the floor has its wildlife (%d)" % [r, s.denizens.size()])
		for a in s.denizens:
			ok(str(a["id"]) in GameRealmLife.wildlife(r) and int(a["level"]) >= 1 and GameInterior.passable(s.interior, floori(float(a["x"])), floori(float(a["z"]))), "%s: %s stands on the floor with a level (%d)" % [r, a["id"], a["level"]])
		var s2 := _in(_fresh(), r)
		ok(s2.denizens.map(func(a): return [a["id"], a["x"], a["z"], a["level"]]) == s.denizens.map(func(a): return [a["id"], a["x"], a["z"], a["level"]]), "%s: the same seed puts the same creatures in the same places" % r)
		s.leave()
		ok(s.denizens.is_empty() and s.space == "world", "%s: going out takes the floor's wildlife away" % r)


func test_wildlife_acts() -> void:
	var d := _fresh()
	var s := _in(d, "verdant")
	s.heir = Vector2i(-8, -11)   # far from the way in; the party is empty
	var before := d.rng.state
	var moved := false
	var start := s.denizens.map(func(a): return Vector2(float(a["x"]), float(a["z"])))
	for i in 160:
		s.step(1)
		if d.battle != null:
			break
		for a in s.denizens:
			if not GameInterior.passable(s.interior, floori(float(a["x"])), floori(float(a["z"]))):
				ok(false, "a creature walked into a wall at tick %d" % i)
				return
	if d.battle == null:
		ok(d.rng.state == before, "the floor draws none of the dynasty's dice while the creatures go about")
	var now := s.denizens.map(func(a): return Vector2(float(a["x"]), float(a["z"])))
	moved = now != start or d.battle != null
	ok(moved, "the creatures move about the clearing (or one has come for the heir)")
	ok(s.denizens.all(func(a): return GameInterior.passable(s.interior, floori(float(a["x"])), floori(float(a["z"])))), "and every one is still on the floor")


func test_fight_counts() -> void:
	var d := _fresh()
	var s := _in(d, "verdant")
	GameRealmLife.talk(d, "verdant")   # takes the hunt up
	# one thornhound is put beside the heir, hunting them
	s.heir = Vector2i(0, -3)
	s.denizens = [_hound(s, 0.5, -2.5, "thornhound")]
	s.denizens[0]["mode"] = "chase"
	s._realm_contact()
	ok(d.battle != null and s.fight_foes.size() == 1 and s.denizens.is_empty(), "a hunter that reaches the heir starts a fight and leaves the floor")
	ok(not d.sandbox_escape.is_empty(), "(the way back out of a fled fight is noted)")
	d.battle = null
	d.last_result = "victory"
	s.after_fight()
	ok(int(GameRealmLife.state_of(d, "verdant")["progress"]) == 1, "a won fight on the floor counts for the errand (1 of 2)")
	ok(s.log.any(func(l): return str(l["text"]).contains("1 of 2")), "and the journal says so")
	# a fight fled from puts the creature back where it stood and the heir at the way in
	s.heir = Vector2i(0, -3)
	var h := _hound(s, 0.5, -2.5, "thornhound")
	h["mode"] = "chase"
	s.denizens = [h]
	s._realm_contact()
	d.battle = null
	d.last_result = "fled"
	s.after_fight()
	ok(s.denizens.size() == 1 and s.heir == GameInterior.entry() and int(GameRealmLife.state_of(d, "verdant")["progress"]) == 1, "a fight fled from counts for nothing: the creature is back and the heir at the way in")


func _hound(s: GameSandbox, x: float, z: float, id: String) -> Dictionary:
	var a := GameBehaviour.new_agent(900, id, x, z)
	a["level"] = 3
	a["room"] = "floor"
	a["boss"] = false
	a["key"] = "verdant:900"
	return a


func test_kill_quest() -> void:
	var d := _fresh()
	var realm := "verdant"
	ok(GameRealmLife.status(d, realm) == "open" and d.gates.is_empty(), "nothing is asked or saved before the warden is spoken to")
	ok(GameRealmLife.on_kill(d, realm, "thornhound").is_empty() and d.gates.is_empty(), "kills before the errand is taken count for nothing")
	var s := _in(d, realm)
	s.heir = GameRealmLife.warden_cell(realm) + Vector2i(1, 0)
	ok(s.place_line().contains("Brannoch"), "the status line names the warden: %s" % s.place_line())
	var t := s.use()
	ok(bool(t["ok"]) and str(t["event"]) == "taken" and GameRealmLife.status(d, realm) == "taken", "using the warden takes the errand up: %s" % str(t["text"]))
	ok(d.gates.has("realm"), "and it is saved with the gates' record")
	ok(GameRealmLife.on_kill(d, realm, "glimmer_moth").is_empty() and int(GameRealmLife.state_of(d, realm)["progress"]) == 0, "a creature that is not a target does not count")
	ok(str(s.use()["event"]) == "progress", "asking again says how far it has gone")
	var l1 := GameRealmLife.on_kill(d, realm, "thornhound")
	ok(l1.size() == 1 and GameRealmLife.status(d, realm) == "taken", "one of two counted: %s" % str(l1))
	var l2 := GameRealmLife.on_kill(d, realm, "thornhound")
	ok(GameRealmLife.status(d, realm) == "ready" and l2.size() == 1, "two of two: ready to report")
	ok(GameRealmLife.on_kill(d, realm, "thornhound").is_empty() and int(GameRealmLife.state_of(d, realm)["progress"]) == 2, "no more than the goal is counted")
	var gold := d.heir.gold
	var xp := d.heir.xp
	var p := s.use()
	ok(str(p["event"]) == "paid" and d.heir.gold == gold + GameRealmLife.reward_gold(d, realm) and GameRealmLife.reward_gold(d, realm) > 0, "reporting pays the gold: %s" % str(p["text"]))
	ok(d.heir.xp != xp or d.heir.level > 1, "and the XP")
	ok(d.flags.has("realm_quest_verdant") and GameRealmLife.status(d, realm) == "done", "the flag is set and the errand is done")
	var gold2 := d.heir.gold
	ok(str(s.use()["event"]) == "done" and d.heir.gold == gold2, "the warden only thanks the heir after: nothing is paid twice")
	# a later heir inherits a taken errand: the state is the family's
	var e := _fresh()
	GameRealmLife.talk(e, "hollow")
	GameRealmLife.on_kill(e, "hollow", "skeleton")
	e.heir.hp = 0
	ok(int(GameRealmLife.state_of(e, "hollow")["progress"]) == 1, "the errand does not belong to one heir's life")


func test_relic_quest() -> void:
	var d := _fresh()
	var realm := "clockwork"
	ok(not GameRealmLife.relic_on_floor(d, realm), "no relic lies on the floor before the errand is taken")
	var s := _in(d, realm)
	var rc := GameRealmLife.relic_cell(realm)
	s.heir = rc
	ok(not bool(GameRealmLife.take_relic(d, realm, rc.x, rc.y)["ok"]) and GameRealmLife.status(d, realm) == "open", "and there is nothing to take at the spot")
	s.heir = GameRealmLife.warden_cell(realm) + Vector2i(-1, 0)
	s.use()
	ok(GameRealmLife.status(d, realm) == "taken" and GameRealmLife.relic_on_floor(d, realm), "once the errand is taken the relic lies on the floor")
	ok(GameRealmLife.on_kill(d, realm, "stone_golem").is_empty(), "a kill does not count for a relic errand")
	s.heir = rc
	ok(s.place_line().contains("gear-heart"), "the status line names the relic: %s" % s.place_line())
	var t := s.use()
	ok(bool(t["ok"]) and GameRealmLife.status(d, realm) == "ready" and not GameRealmLife.relic_on_floor(d, realm), "using it takes it: %s" % str(t["text"]))
	s.heir = GameRealmLife.warden_cell(realm) + Vector2i(-1, 0)
	var gold := d.heir.gold
	var p := s.use()
	ok(str(p["event"]) == "paid" and d.heir.gold > gold and GameRealmLife.status(d, realm) == "done", "reporting pays it")


func test_save() -> void:
	var d := _fresh()
	ok(not d.to_dict().has("gates"), "a family that never talked to a warden saves no gates record")
	GameRealmLife.talk(d, "verdant")
	GameRealmLife.on_kill(d, "verdant", "thornhound")
	GameRealmLife.talk(d, "clockwork")
	GameRealmLife.take_relic(d, "clockwork", GameRealmLife.relic_cell("clockwork").x, GameRealmLife.relic_cell("clockwork").y)
	var back := GameDynasty.from_dict(JSON.parse_string(JSON.stringify(d.to_dict())))
	ok(back.gates == d.gates, "the errands load whole after a round trip through JSON: %s" % str(back.gates))
	ok(GameRealmLife.status(back, "verdant") == "taken" and GameRealmLife.status(back, "clockwork") == "ready", "and stand where they were")
	var old := d.to_dict()
	old.erase("gates")
	ok(GameRealmLife.status(GameDynasty.from_dict(old), "verdant") == "open", "an old save has none")
	var bad := d.to_dict()
	bad["gates"] = {"realm": {"verdant": {"state": "taken", "progress": 99}, "hollow": {"state": "nonsense", "progress": 1}, "nowhere": {"state": "done", "progress": 1}, "void": "bad",
		"dream": {"state": "done", "progress": "x"}, "elemental": {"state": "taken", "progress": -4}}}
	var l := GameDynasty.from_dict(bad)
	ok(int(l.gates["realm"]["verdant"]["progress"]) == 2, "an over-large progress is held to the goal")
	ok(not l.gates["realm"].has("hollow") and not l.gates["realm"].has("nowhere") and not l.gates["realm"].has("void"), "an unknown state, an unknown realm and a junk entry are dropped")
	ok(str(l.gates["realm"]["dream"]["state"]) == "done" and int(l.gates["realm"]["elemental"]["progress"]) == 0, "a done errand is whole, a negative progress is 0")
	for junk in [5, "x", [1], null, {"realm": 5}, {"realm": [1, 2]}]:
		var j := d.to_dict()
		j["gates"] = junk
		var lj := GameDynasty.from_dict(j)
		ok(lj != null and not lj.gates.has("realm"), "a realm record that is %s loads as nothing and does not crash" % str(junk))


func test_autopilot_never_meets_it() -> void:
	var offenders: Array = []
	for f in DirAccess.get_files_at("res://core/game/"):
		if f.get_extension() != "gd" or f in ["game_realm_life.gd", "game_sandbox.gd", "game_gates.gd"]:
			continue
		if FileAccess.get_file_as_string("res://core/game/" + f).contains("GameRealmLife"):
			offenders.append(f)
	ok(offenders.is_empty(), "no rule of a life asks for the realms' floors: %s" % str(offenders))
	var d := GameDynasty.new_game(33, "Bot", "warrior", "faetouched", "human")
	GameBot.live_life(d)
	ok(d.gates.is_empty() and not d.flags.keys().any(func(k): return str(k).begins_with("realm_quest_")), "a life played by the autopilot touches no realm's errand")
