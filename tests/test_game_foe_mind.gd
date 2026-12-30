## How a foe thinks (data/combat/minds.json, GameFoeMind): every creature has a mind and every legend one of its own; each rule of a chart
## does what it says and only when it fits; a legend changes its chart as it is hurt; a taunt still draws it; it is saved with the fight;
## the autopilot's hunts have none.
## Run: godot --headless --path . -s res://tests/test_game_foe_mind.gd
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
	test_targets()
	test_seen()
	test_turns()
	test_patience()
	test_stages()
	test_whole_fights()
	test_save()
	test_autopilot()
	print("foe mind tests: %d checks, %d failures" % [checks, fails])
	quit(1 if fails > 0 else 0)


## A fight with foes that think and nothing else (no own move, no pattern), nobody of whom dies.
func _fight(ids: Array, party: int = 2) -> GameDynasty:
	var d := Scen.make(5, "warrior", party, "hunt") if party > 0 else GameDynasty.new_game(5, "Tess", "warrior", "faetouched", "human")
	d.pending_event = {}
	d.battle = null
	d.heir.level = 20
	var b := d.start_encounter(ids, "", 1.0, ids.map(func(_x): return 20), ids.map(func(_x): return [1, 2]))
	for e in b.enemies:
		e.erase("elite")
		e["fearful"] = false
		e["v"] = {}
		e["max_hp"] = 100000
		e["hp"] = 100000
		e["atk"] = 30.0
		GameFoeMind.give(e)
	d.heir.hp = 100000
	for a in b.allies:
		a.hp = 100000
	return d


## Gives the foe a chart of one rule.
func _only(b: GameBattle, i: int, kind: String, rule: Dictionary, more: Dictionary = {}) -> void:
	var mi := {"about": "a test's", kind: [rule]}
	mi.merge(more)
	GameFoeMind.data()["minds"]["test%d" % i] = mi
	b.enemies[i]["v"]["mind"]["id"] = "test%d" % i


func _clean() -> void:
	for i in 4:
		GameFoeMind.data()["minds"].erase("test%d" % i)


func _always(b: GameBattle, who: int, what: String) -> void:
	for n in 6:
		if GameFoeMind.target(b, 0) != who:
			ok(false, what)
			return
	ok(true, what)


func _said(b: GameBattle, key: String) -> bool:
	var line := str(GameFoeMind.data()["text"][key]).format({"name": b.enemies[0]["name"], "who": b.heir.name})
	return b.log.any(func(l): return str(l).contains(line))


func test_data() -> void:
	ok(GameFoeMind.validate().is_empty(), "the data is valid: %s" % str(GameFoeMind.validate()))
	var minds: Dictionary = GameFoeMind.data()["minds"]
	var was: Dictionary = minds["cunning"].duplicate(true)
	for wrong in [{"targets": [{"do": "moon", "chance": 0.5}]}, {"targets": [{"do": "heir", "chance": 1.0}]}, {"targets": [{"do": "finish", "chance": 0.5}]},
			{"turns": [{"do": "flee", "below": 0.2}]}, {"turns": [{"do": "flask", "below": 0.4, "heal": 0.9, "uses": 1}]}, {"turns": [{"do": "batter", "after": 2, "mult": 5.0}]},
			{"stages": [{"at": 1.5, "say": "{name}"}]}, {"about": ""}]:
		minds["cunning"] = was.duplicate(true)
		minds["cunning"].merge(wrong, true)
		ok(not GameFoeMind.validate().is_empty(), "refused: %s" % str(wrong))
	minds["cunning"] = was
	var of: Dictionary = GameFoeMind.data()["of"]
	of["grimfang"] = "beast"
	ok(not GameFoeMind.validate().is_empty(), "refused: a legend with a mind of the wild")
	of["grimfang"] = "grimfang"
	ok(GameFoeMind.validate().is_empty(), "and it is valid again")
	ok(GameFoeMind.of("sheep") == "", "the farm's animals have none")


func test_targets() -> void:
	var d := _fight(["bandit", "bandit"])
	var b := d.battle
	var sure := func(do: String, more: Dictionary = {}) -> Dictionary:
		var r := {"do": do, "chance": 1.0}
		r.merge(more)
		return r
	for w in [-1, 0, 1]:
		b.statuses.clear()
		d.heir.hp = d.heir.max_hp()
		for a in b.allies:
			a.hp = a.max_hp()
		_only(b, 0, "targets", sure.call("finish", {"below": 0.25}))
		_always(b, GameFoeMind.NOBODY, "finish leaves the healthy to chance")
		b.unit(w).hp = maxi(1, int(b.unit(w).max_hp() * 0.1))
		_always(b, w, "finish goes for the nearly fallen (%d)" % w)
		_only(b, 0, "targets", sure.call("weakest"))
		_always(b, w, "weakest goes for the most hurt (%d)" % w)
		var m: Dictionary = b.enemies[0]["v"]["mind"]
		m["last"] = GameFoeMind.NOBODY
		m["hurt"] = {}
		m["heals"] = {}
		for rule in ["grudge", "nemesis", "healer"]:
			_only(b, 0, "targets", sure.call(rule))
			_always(b, GameFoeMind.NOBODY, "%s knows nobody at first" % rule)
		GameFoeMind.hurt(b, 0, w, 50)
		GameFoeMind.healed(b, w)
		for rule in ["grudge", "nemesis", "healer"]:
			_only(b, 0, "targets", sure.call(rule))
			_always(b, w, "%s goes for who did it (%d)" % [rule, w])
		_only(b, 0, "targets", sure.call("open"))
		_always(b, GameFoeMind.NOBODY, "open finds nobody")
		b.apply_status(b.ref_of(w), "vulnerable", 0.3, 3)
		_always(b, w, "open goes for the vulnerable (%d)" % w)
		_only(b, 0, "targets", sure.call("pack"))
		b.enemies[1]["v"]["mind"]["went"] = w
		_always(b, w, "the pack goes for one (%d)" % w)
	b.statuses.clear()
	_only(b, 0, "targets", sure.call("heir"))
	_always(b, -1, "heir goes for the heir")
	_only(b, 0, "targets", sure.call("unguarded"))
	_always(b, GameFoeMind.NOBODY, "with nobody on guard, unguarded picks nobody")
	b.defending = true
	ok(GameFoeMind.target(b, 0) >= 0 or not GameSignature._guarding(b, 0), "the heir on guard is passed over")
	b.defending = false
	for a in b.allies.size():
		_only(b, 0, "targets", sure.call("heir"))
		b.statuses.clear()
		b.apply_status(b.ref_of(a), "taunt", 0.0, 3)
		if b._taunting() == a:
			ok(b._enemy_target(0) == a, "a taunt still draws one that thinks")
	b.statuses.clear()
	b.allies[0].hp = 0
	_only(b, 0, "targets", sure.call("grudge"))
	b.enemies[0]["v"]["mind"]["last"] = 0
	_always(b, GameFoeMind.NOBODY, "nobody goes for the fallen")
	_clean()


## What it remembers comes from the fight itself.
func test_seen() -> void:
	var d := _fight(["bandit"])
	var b := d.battle
	b.attack(0)
	var m: Dictionary = b.enemies[0]["v"]["mind"]
	ok(m["hurt"].has("-1"), "it knows the heir struck it")
	ok(int(m["last"]) != GameFoeMind.NOBODY, "and who was last")
	d.heir.hp = 1
	b._heal_player(5, "Test", 0)
	ok(int(m["heals"].get("0", 0)) == 1, "it saw who mended the heir")
	var g := int(m["guard"])
	b.defend()
	b.defend()
	ok(int(m["guard"]) == g + 2, "it counts the rounds on guard (%d)" % int(m["guard"]))
	b.pass_turn()
	ok(int(m["guard"]) == g + 1, "and forgets them again")


func _turn(b: GameBattle) -> bool:
	b.turn += 1
	GameFoeMind.note(b, 0)
	return GameFoeMind.turn(b, 0)


func test_turns() -> void:
	var d := _fight(["bandit", "bandit"])
	var b := d.battle
	var e: Dictionary = b.enemies[0]
	_only(b, 0, "turns", {"do": "flask", "below": 0.4, "heal": 0.2, "uses": 1})
	ok(not _turn(b), "no flask while it is well")
	e["hp"] = 30000
	ok(_turn(b) and int(e["hp"]) == 50000 and _said(b, "flask"), "a flask heals a fifth (%d)" % int(e["hp"]))
	e["hp"] = 30000
	ok(not _turn(b), "and there is only one")
	_only(b, 0, "turns", {"do": "guard", "lost": 0.2, "wait": 4})
	e["hp"] = 100000
	_turn(b)
	e["hp"] = 70000
	ok(_turn(b) and b.has_status("enemy:0", "guarded"), "it covers up after a hard round")
	e["hp"] = 40000
	ok(not _turn(b), "but not again at once")
	b.statuses.clear()
	_only(b, 0, "turns", {"do": "shelter", "kin_below": 0.5, "wait": 3})
	ok(not _turn(b), "nobody to shelter")
	b.enemies[1]["hp"] = 20000
	ok(_turn(b) and b.has_status("enemy:1", "guarded"), "it shelters its hurt kin")
	_only(b, 0, "turns", {"do": "shake", "ills": 1, "wait": 3})
	ok(not _turn(b), "nothing to shake off")
	b.apply_status("enemy:0", "poison", 5.0, 5)
	ok(_turn(b) and not b.has_status("enemy:0", "poison"), "it shakes off a poison")
	_only(b, 0, "turns", {"do": "batter", "after": 2, "mult": 1.6, "wait": 3})
	b.defending = true
	ok(not _turn(b) and float(e["v"].get("now", 1.0)) == 1.0, "one guard is no habit")
	_turn(b)
	ok(is_equal_approx(float(e["v"]["now"]), 1.6) and GameFoeMind.target(b, 0) == -1 and _said(b, "batter"), "two are: a blow under the guard, at the heir")
	b.defending = false
	_only(b, 0, "turns", {"do": "avenge", "uses": 1})
	_turn(b)
	ok(not b.has_status("enemy:0", "empowered"), "nobody fell yet")
	b.enemies[1]["hp"] = 0
	_turn(b)
	ok(b.has_status("enemy:0", "empowered"), "it rages when one of its own falls")
	# a way out, seen a round ahead
	d = _fight(["bandit"])
	b = d.battle
	_only(b, 0, "turns", {"do": "flee", "below": 0.2, "chance": 1.0})
	b.pass_turn()
	ok(not b.is_over(), "well, it stays")
	b.enemies[0]["hp"] = 10000
	b.pass_turn()
	ok(not b.is_over() and _said(b, "flee"), "it looks for a way out first")
	var gold := d.heir.gold
	for r in 6:   # (a companion may hold it back a round: that is what stops it)
		b.pass_turn()
	ok(b.is_over() and bool(b.enemies[0].get("fled", false)), "and is gone the next round it is free")
	ok(d.heir.gold == gold and b.enemies[0]["hp"] == 0, "with nothing won for it")
	d = _fight(["bandit"])
	b = d.battle
	b.enemies[0]["great"] = true
	b.enemies[0]["hp"] = 10000
	_only(b, 0, "turns", {"do": "flee", "below": 0.2, "chance": 1.0})
	ok(not GameVariety.is_great(b.enemies[0]) or not _turn(b), "a great one never runs")
	_clean()


## An announced move is kept back once while the party stands ready for it, and comes the round after.
func test_patience() -> void:
	var d := _fight(["bandit"], 0)
	var b := d.battle
	var e: Dictionary = b.enemies[0]
	GameSignature.teach(d, e, "t")
	_only(b, 0, "targets", {"do": "heir", "chance": 0.5}, {"patience": 1})
	var wound := false
	for r in 12:
		b.pass_turn()
		if b.events.any(func(ev): return str(ev["type"]) == "signature" and str(ev["step"]) == "wind"):
			wound = true
			break
	if not wound:   # (its move is a sudden one: another's will do)
		e["v"]["sig"] = {"moves": ["antler_charge"], "n": 0, "wind_t": b.turn, "next": 0, "hp": int(e["hp"]), "used": 0, "last": -1}
	b.defend()
	ok(int(e["v"]["mind"]["held"]) == 1 and _said(b, "holds"), "it waits when the heir is ready")
	ok(not b.events.any(func(ev): return str(ev["type"]) == "signature" and str(ev["step"]) == "strike"), "and does not strike")
	b.defend()
	ok(b.events.any(func(ev): return str(ev["type"]) == "signature" and str(ev["step"]) in ["strike", "lost", "broken"]), "it waits only once")
	_clean()


func test_stages() -> void:
	for c in GameData.creatures:
		if not bool(c.get("boss", false)):
			continue
		var d := _fight([str(c["id"])])
		var b := d.battle
		var e: Dictionary = b.enemies[0]
		var id := str(e["v"]["mind"]["id"])
		ok(id == str(c["id"]), "%s has its own mind" % id)
		var first := GameFoeMind.chart(e)
		e["hp"] = 1000
		b.turn += 1
		GameFoeMind.note(b, 0)
		ok(int(e["v"]["mind"]["stage"]) == GameFoeMind.mind(id)["stages"].size() and GameFoeMind.chart(e) != first, "%s thinks otherwise when it is hurt" % id)
		ok(b.log.any(func(l): return str(l).contains(str(e["name"]))), "and says so")


## Every mind in whole fights: they end, and nothing goes wrong on the way.
func test_whole_fights() -> void:
	for c in GameData.creatures:
		if GameFoeMind.of(str(c["id"])) == "":
			continue
		var d := Scen.make(7, "warrior", 2, "hunt")
		d.pending_event = {}
		d.battle = null
		d.heir.level = 20
		var id := str(c["id"])
		var b: GameBattle
		if bool(c.get("boss", false)):   # (a legend is dressed as one)
			var foe := d._make_enemy(GameCombat.creature_def(id), 1.0, 1.0, 14)
			GameVariety.dress_boss(d, foe)
			b = d._begin_battle([foe], "legend")
			b.variety = true
		else:
			b = d.start_encounter([id, id], "", 1.0, [20, 20], [[3, id], [4, id]])
		ok(b.enemies.all(func(e): return e.get("v", {}).has("mind") or bool(e.get("fearful", false))), "%s thinks in a fight" % id)
		var n := 0
		while not b.is_over() and n < 80:
			n += 1
			if n % 3 == 0:
				b.defend()
			else:
				GameTactics.auto_turn(b)
		ok(b.is_over(), "the fight with %s ends (%d rounds)" % [id, n])


func test_save() -> void:
	var d := _fight(["bandit", "wolf"])
	var b := d.battle
	d.heir.hp = d.heir.max_hp()
	for u in b.allies:
		u.hp = u.max_hp()
	for e in b.enemies:
		e["atk"] = 4.0
	for r in 3:
		b.attack(0)
	var back := GameDynasty.from_dict(JSON.parse_string(JSON.stringify(d.to_save())))
	ok(back.battle != null, "the fight is saved")
	if back.battle == null:
		return
	for r in 6:
		b.attack(0)
		back.battle.attack(0)
		ok(JSON.stringify(b.events) == JSON.stringify(back.battle.events), "the same events after a load (round %d)" % r)
	ok(b.enemies[0]["v"]["mind"]["hurt"].size() > 0 and JSON.stringify(b.enemies[0]["v"]["mind"]["hurt"]) == JSON.stringify(back.battle.enemies[0]["v"]["mind"]["hurt"]), "and goes on the same after a load")
	for e in back.battle.enemies:
		e["v"].erase("mind")
	back.battle.attack(0)
	ok(true, "a fight saved before there were minds plays on")


func test_autopilot() -> void:
	var d := Scen.make(5, "warrior", 2, "hunt")
	d.battle = null
	d.pending_event = {}
	var b: GameBattle = d.start_hunt("hunt")
	ok(b == null or b.enemies.all(func(e): return not e.get("v", {}).has("mind")), "the autopilot's hunt has no minds")
