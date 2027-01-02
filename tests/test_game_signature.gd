## The move that is a creature's own (data/combat/signatures.json, GameSignature): everyone wild and every legend has one and no two are alike;
## it is announced a round ahead where it says so; each kind of answer works (stop it with damage, stand still, hold the foe); it is saved
## with the fight; hunts a player starts have them and the autopilot's do not.
## Run: godot --headless --path . -s res://tests/test_game_signature.gd
extends SceneTree

const Scen := preload("res://tests/round_scenarios.gd")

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
	test_data()
	test_every_move()
	test_break()
	test_still()
	test_held()
	test_effects()
	test_wyrm()
	test_hunts()
	test_save()
	print("signature tests: %d checks, %d failures" % [checks, fails])
	quit(1 if fails > 0 else 0)


## A fight with one foe that will not die, a heir that will not, and only its own move in it. `party`: with two companions.
func _duel(id: String, party: int = 0, seed_value: int = 5) -> GameDynasty:
	var d := Scen.make(seed_value, "warrior", party, "hunt") if party > 0 else GameDynasty.new_game(seed_value, "Tess", "warrior", "faetouched", "human")
	d.pending_event = {}
	d.battle = null
	d.heir.level = 20
	var b := d.start_encounter([id], "", 1.0, [20], [[1, 2]])
	var e: Dictionary = b.enemies[0]
	e.erase("elite")
	e["fearful"] = false
	e["v"] = {}
	GameSignature.teach(d, e, "t")
	e["max_hp"] = 1000000
	e["hp"] = 1000000
	e["atk"] = 30.0
	d.heir.hp = 100000
	for a in b.allies:
		a.hp = 100000
	return d


func _steps(events: Array, step: String) -> Array:
	return events.filter(func(ev): return str(ev["type"]) == "signature" and str(ev["step"]) == step)


## Plays rounds until its move takes `step`; the round's events, or [] after `most` rounds.
func _until(b: GameBattle, step: String, most: int = 14, defend: bool = false) -> Array:
	for r in most:
		if defend:
			b.defend()
		else:
			b.pass_turn()
		if not _steps(b.events, step).is_empty():
			return b.events.duplicate(true)
	return []


func test_data() -> void:
	ok(GameSignature.validate().is_empty(), "the data is valid: %s" % str(GameSignature.validate()))
	var wild := 0
	for c in GameData.creatures:
		if not bool(c.get("farm", false)):
			wild += 1
			ok(not GameSignature.of(str(c["id"])).is_empty(), "%s has a move of its own" % c["id"])
	ok(wild >= 57, "all the wild and the legends are there (%d)" % wild)
	var moves: Dictionary = GameSignature.data()["moves"]
	var was: Dictionary = moves["web"].duplicate(true)
	for wrong in [{"nonsense": 1}, {"every": 1}, {"status": [{"id": "stun"}]}, {"status": [{"id": "haste"}]}, {"mult": 9.0}, {"aim": "moon"}, {"breaks": 0.2}, {"summon": "nobody"}]:
		moves["web"] = was.duplicate(true)
		moves["web"].merge(wrong, true)
		ok(not GameSignature.validate().is_empty(), "refused: %s" % str(wrong))
	moves["web"] = moves["antler_charge"].duplicate(true)
	moves["web"]["name"] = "Another"
	ok(GameSignature.validate().any(func(t): return str(t).contains("does just what")), "two moves that do the same are refused")
	moves["web"] = was
	ok(GameSignature.validate().is_empty(), "and the data is whole again")


## Every creature's move is seen in a fight, announced a round ahead if it says so, with well-formed events and no line left unfilled.
func test_every_move() -> void:
	for id in GameSignature.data()["of"]:
		for party in [0, 2]:
			var d := _duel(str(id), party)
			var b := d.battle
			var seen := {}
			var wound := {}
			var bad := ""
			var parts: bool = GameSignature.of(str(id)).any(func(mv): return GameSignature.move(str(mv)).has("from"))   # (a foe that fights by parts is seen half way down too)
			for r in (64 if parts else 44):
				b.enemies[0]["hp"] = 1000000 if r < 20 else (500000 if parts and r < 40 else 300000)   # low enough, later, for a move that comes late
				if b.enemies[0]["v"].has("sig") and r == 20:
					b.enemies[0]["v"]["sig"]["hp"] = 300000
				b.immune["enemy:0"] = 9
				b.statuses.erase("enemy:0")   # (companions may hold it; that is test_held's)
				d.heir.hp = 100000
				b.heir_skip = false
				b.pass_turn()
				for ev in b.events:
					if not GameEventSpec.problems(ev).is_empty():
						bad = str(GameEventSpec.problems(ev))
					if str(ev["type"]) == "signature" and str(ev["step"]) == "wind":
						wound[ev["name"]] = b.turn
					elif str(ev["type"]) == "signature" and str(ev["step"]) == "strike":
						seen[ev["name"]] = int(b.turn) - int(wound.get(ev["name"], b.turn))
				if b.result != "":
					break
			for mv in GameSignature.of(str(id)):
				var m := GameSignature.move(str(mv))
				ok(seen.has(m["name"]), "%s does %s (party %d)" % [id, m["name"], party])
				if seen.has(m["name"]) and not m.has("spend"):   # (that one ends the fight)
					ok(int(seen[m["name"]]) == (1 if m.has("wind") else 0), "%s: %s" % [m["name"], "announced a round ahead" if m.has("wind") else "at once"])
			ok(bad == "", "%s: events well formed %s" % [id, bad])
			ok(not b.log.any(func(l): return str(l).contains("{") or str(l).contains("}")), "%s: every line is filled in" % id)
			ok(d.heir.hp > 0, "%s: the heir stands" % id)


func test_break() -> void:
	var d := _duel("wraith")
	var b := d.battle
	ok(not _until(b, "wind").is_empty(), "the wraith reaches out")
	b.enemies[0]["hp"] = int(b.enemies[0]["hp"]) - 400000   # 40% of its health
	b.pass_turn()
	ok(_steps(b.events, "broken").size() == 1 and _steps(b.events, "strike").is_empty(), "hurt enough, it is stopped")
	ok(b.has_status("enemy:0", "vulnerable"), "and stands open")
	ok(b.events.filter(func(ev): return str(ev["type"]) == "damage" and str(ev["side"]) == "player").is_empty(), "its turn is gone")
	ok(not _until(b, "strike").is_empty(), "left alone, it comes the next time")


func test_still() -> void:
	var d := _duel("blind_wyrm")
	var b := d.battle
	ok(not _until(b, "wind", 14, true).is_empty() and str(_steps(b.events, "wind")[0]["name"]) == "It Listens", "the wyrm listens first")
	b.defend()
	ok(_steps(b.events, "strike").size() == 1 and b.events.filter(func(ev): return str(ev["type"]) in ["damage", "miss"]).is_empty(), "who defends is not found")
	ok(b.has_status("enemy:0", "vulnerable"), "and it is left open")
	var e := _duel("blind_wyrm")
	_until(e.battle, "wind")
	e.battle.attack(0)
	ok(not e.battle.events.filter(func(ev): return str(ev["type"]) in ["damage", "miss"] and str(ev["side"]) == "player").is_empty(), "who strikes is heard")


func test_held() -> void:
	var d := _duel("moss_stag")
	var b := d.battle
	_until(b, "wind")
	b.apply_status("enemy:0", "stun", 1.0, 1)
	b.pass_turn()
	ok(_steps(b.events, "strike").is_empty(), "a stunned foe does not charge")
	b.pass_turn()
	ok(_steps(b.events, "lost").size() == 1, "and has lost the thread of it")


func test_effects() -> void:
	# a wraith drinks, an ash wyrm grows, a slime splits, an imp burns itself out, a sailor takes mana, a drake is out of reach
	var d := _duel("wraith")
	d.battle.enemies[0]["hp"] = 500000
	var hp := -1
	for r in 20:
		hp = int(d.battle.enemies[0]["hp"])
		if not _until(d.battle, "strike", 1).is_empty() and int(d.battle.enemies[0]["hp"]) > hp:
			break
	ok(int(d.battle.enemies[0]["hp"]) > hp, "the wraith heals by what it took")
	d = _duel("ash_wyrm")
	var atk := float(d.battle.enemies[0]["atk"])
	_until(d.battle, "strike")
	ok(is_equal_approx(float(d.battle.enemies[0]["atk"]), atk * (1.0 + float(GameSignature.move("stoke_the_furnace")["grow"]))), "the ash wyrm hits harder from now on")
	d = _duel("slime")
	ok(_until(d.battle, "strike", 8).is_empty(), "a healthy slime does not split")
	d.battle.enemies[0]["hp"] = 400000
	_until(d.battle, "strike", 1)
	ok(d.battle.enemies.size() == 2 and str(d.battle.enemies[1]["id"]) == "slime" and not d.battle.enemies[1].get("v", {}).has("sig"), "hurt, it splits, and what splits off does not split again")
	ok(_until(d.battle, "strike", 12).is_empty(), "it splits once")
	d = _duel("fire_imp")
	d.battle.enemies[0]["hp"] = 100000
	_until(d.battle, "strike", 3)
	ok(d.battle.result == "victory", "the imp's last spark is its end")
	d = _duel("drake")
	_until(d.battle, "wind")
	ok(is_equal_approx(GameVariety.taken_mult(d.battle, 0), 0.4), "a drake in the air is hard to reach")
	_until(d.battle, "strike", 1)
	ok(is_equal_approx(GameVariety.taken_mult(d.battle, 0), 1.0), "and down again after it")
	d = _duel("siren", 2)
	var turned := false
	for r in 20:
		d.battle.pass_turn()
		turned = turned or d.battle.log.any(func(l): return str(l).contains("eyes empty"))
	ok(turned, "the siren turns a companion on the heir")
	# without the flag, nothing
	d = _duel("wraith")
	d.battle.variety = false
	ok(_until(d.battle, "wind", 10).is_empty() and _steps(d.battle.events, "strike").is_empty(), "without variety, no move")


func test_wyrm() -> void:
	var d := GameDynasty.new_game(3, "Tess", "warrior", "faetouched", "human")
	d.pending_event = {}
	d.heir.level = 40
	var b := d.start_champion("blind_wyrm", 44, {"rank": "lesser", "legend": "", "name": "The Blind Wyrm", "key": "under:blind_wyrm", "roll": 1})
	ok(str(GameVariety.intro(b)["epithet"]) == "Under the Roots of the World", "the wyrm has an epithet of its own")
	ok((b.enemies[0]["v"]["sig"]["moves"] as Array).size() == 3 and not b.enemies[0]["v"].has("pt"), "and three moves, none borrowed")
	d.heir.hp = 1000000
	b.enemies[0]["max_hp"] = 1000000
	b.enemies[0]["hp"] = 500000
	b.pass_turn()
	ok(b.events.any(func(ev): return str(ev["type"]) == "phase"), "it changes as it is hurt")
	var names := {}
	for r in 16:
		d.heir.hp = 1000000
		b.pass_turn()
		for ev in _steps(b.events, "wind"):
			names[ev["name"]] = true
	ok(names.size() == 3, "it takes its moves in turn: %s" % str(names.keys()))


func test_hunts() -> void:
	for kind in ["hunt", "hunt_hard"]:
		var a := GameDynasty.new_game(9, "Tess", "warrior", "faetouched", "human")
		var c := GameDynasty.new_game(9, "Tess", "warrior", "faetouched", "human")
		var fa := a.start_hunt(kind)
		var fc := c.start_hunt(kind, true)
		ok(not fa.variety and not fa.enemies.any(func(e): return e.has("v")), "%s: an autopilot's hunt is as it was" % kind)
		ok(fc.variety and fc.enemies.all(func(e): return e["v"].has("sig") or GameSignature.of(str(e["id"])).is_empty()), "%s: a player's has their own moves" % kind)
		ok(a.rng.state == c.rng.state and fa.enemies.size() == fc.enemies.size() and fa.enemies[0]["max_hp"] == fc.enemies[0]["max_hp"], "%s: the same foes, and no die drawn for it" % kind)
	var d := GameDynasty.new_game(9, "Tess", "warrior", "faetouched", "human")
	d.heir.level = 40
	for c in GameData.creatures:
		if str(c["id"]) == "grimfang":
			d.world.visit(str(c["lair"]))
	var b := d.start_legend(true)
	ok(b != null and b.enemies[0]["v"].has("sig") and not b.enemies[0]["v"].has("phase"), "a hunt-board legend has its own move")


func test_save() -> void:
	var d := _duel("sea_serpent")
	d.heir.hp = d.heir.max_hp()
	d.battle.enemies[0]["atk"] = 6.0
	_until(d.battle, "wind")
	var back := GameDynasty.from_dict(JSON.parse_string(JSON.stringify(d.to_save())))
	ok(back.battle != null, "a fight with a move under way reloads")
	for r in 6:
		d.battle.pass_turn()
		back.battle.pass_turn()
		ok(JSON.stringify(d.battle.events) == JSON.stringify(back.battle.events), "and plays on the same (round %d)" % r)
