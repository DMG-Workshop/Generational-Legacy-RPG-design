## The heir setting on monsters, and monsters and guards that do not stand and look on (core/game/game_attack.gd, GameSandbox.begin_fight,
## GameTownAlarm): an attack begins the fight whatever a creature is doing, goes after one out of reach and gives up in time; Use beside one;
## those who live at a ruin fight when walked up to; a raider reached opens the raid's event; a shut gate says so; and guards who were
## beaten back, or whose raid waits unanswered, still go out.
## Run: godot --headless --path . -s res://tests/test_game_attack.gd
extends SceneTree

const GameApp := preload("res://ui/play/game_app.gd")
const GraphicsSettings := preload("res://ui/play/graphics_settings.gd")
const TOWN := "hearthmere"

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
	GameDynasty.save_path = "user://test_attack_save.json"
	test_beside()
	test_after()
	test_gives_up()
	test_use()
	test_peaceful()
	test_below()
	test_board()
	test_wyrm()
	test_gate()
	test_dwellers()
	test_raider()
	test_guards()
	for view in ["top", "25d"]:
		await test_screen(view)
	print("attack tests: %d checks, %d failures" % [checks, fails])
	quit(1 if fails > 0 else 0)


func _fresh(hour: float = 11.0) -> GameDynasty:
	var d := GameDynasty.new_game(77, "Tess", "warrior", "faetouched", "human")
	d.pending_event = {}
	d.heir.level = 10
	d.world.weather_id = "clear"
	d.world_seconds = float(GameDay.data()["settings"]["day_seconds"]) * 3.0
	d.world_seconds += float(GameDay.data()["settings"]["day_seconds"]) * fposmod(hour - GameDay.hour(d), 24.0) / 24.0
	return d


func _gate() -> Dictionary:
	return GameWalls.gates(TOWN)[0]


## The heir on the road well outside a gate, nothing about.
func _start(d: GameDynasty, past: int = 40) -> GameSandbox:
	var sb := GameSandbox.start(d)
	sb.companions = []
	sb.creatures = []
	sb.rest_until = INF
	sb.heir = (_gate()["centre"] as Vector2i) + (_gate()["dir"] as Vector2i) * past
	return sb


func _put(sb: GameSandbox, id: String, off: Vector2i, mode: String = "idle") -> Dictionary:
	var a := GameBehaviour.new_agent(9000 + sb.creatures.size(), id, float(sb.heir.x + off.x) + 0.5, float(sb.heir.y + off.y) + 0.5)
	a["level"] = 1
	a["mode"] = mode
	sb.creatures.append(a)
	return a


func _named(sb: GameSandbox, a: Dictionary) -> Dictionary:
	return sb.name_at(float(a["x"]), float(a["z"]))


func test_beside() -> void:
	for mode in ["idle", "wander", "flee", "return", "chase"]:
		var d := _fresh()
		var sb := _start(d)
		var a := _put(sb, "wolf", Vector2i(1, 0), mode)
		var n := _named(sb, a)
		n = n if GameAttack.can(n) else {"kind": "creature", "name": "Dire Wolf", "id": "wolf", "uid": a["uid"]}
		var r := sb.attack(n)
		ok(bool(r["ok"]) and bool(r["fight"]) and d.battle != null and sb.creatures.is_empty(), "one that is in '%s' is fought at once (%s)" % [mode, r["text"]])
		ok(str(sb.log.back()["text"]).contains("sets on"), "and the log says who began it")
	var d2 := _fresh()
	var s2 := _start(d2)
	var sheep := _put(s2, "sheep", Vector2i(1, 0))
	ok(bool(s2.attack({"kind": "creature", "name": "Sheep", "id": "sheep", "uid": sheep["uid"]})["fight"]), "and so is one that would never fight on its own")
	ok(not bool(s2.attack({"kind": "person", "name": "Smith"})["ok"]), "a person is not")


func test_after() -> void:
	for id in ["wolf", "goblin", "bog_troll", "slime"]:
		var d := _fresh()
		var sb := _start(d)
		var a := _put(sb, id, Vector2i(9, 0))
		var n := _named(sb, a)
		ok(GameAttack.can(n) and str(n["uid"]) == str(a["uid"]), "a creature is named with which one it is")
		var r := sb.attack(n)
		ok(bool(r["ok"]) and not bool(r["fight"]) and not sb.route.is_empty(), "out of reach the heir goes after it (%s)" % r["text"])
		for i in 200:
			if d.battle != null:
				break
			sb.walk_one()
			sb.step(1)
		ok(d.battle != null, "and the %s is caught and fought" % id)


func test_gives_up() -> void:
	var d := _fresh()
	var sb := _start(d)
	var a := _put(sb, "goblin", Vector2i(9, 0))
	sb.attack(_named(sb, a))
	ok(not sb.prey.is_empty(), "it is hunted")
	sb.creatures.clear()
	sb.step(1)
	ok(sb.prey.is_empty() and sb.route.is_empty() and str(sb.log.back()["text"]).contains("gone"), "one that is gone is given up")
	a = _put(sb, "goblin", Vector2i(9, 0))
	sb.attack(_named(sb, a))
	sb.prey["until"] = sb.tick
	sb.step(1)
	ok(sb.prey.is_empty(), "and so is one hunted too long")
	a = _put(sb, "goblin", Vector2i(9, 0))
	sb.attack(_named(sb, a))
	sb.cancel_walk()
	ok(sb.prey.is_empty(), "a key ends it")
	sb.attack(_named(sb, a))
	sb.set_route(sb.heir + Vector2i(0, 1))
	ok(sb.prey.is_empty(), "and another walk")


func test_use() -> void:
	var d := _fresh()
	var sb := _start(d)
	_put(sb, "goblin", Vector2i(1, 0))
	sb.use()
	ok(d.battle != null, "Use beside a hostile creature attacks it")
	var d2 := _fresh()
	var s2 := _start(d2)
	_put(s2, "sheep", Vector2i(1, 0))
	s2.use()
	ok(d2.battle == null, "and never a peaceful beast")


func test_peaceful() -> void:
	var d := _fresh()
	d.creative = {"peaceful": true}
	var sb := _start(d)
	var a := _put(sb, "goblin", Vector2i(1, 0))
	for i in 5:
		sb.creatures[0]["x"] = float(sb.heir.x) + 1.5
		sb.creatures[0]["z"] = float(sb.heir.y) + 0.5
		sb.step(1)
	ok(d.battle == null, "in a peaceful house nothing sets on the heir")
	sb.attack({"kind": "creature", "name": "Goblin", "id": "goblin", "uid": a["uid"]})
	ok(d.battle != null, "but the heir may choose to attack")
	var d2 := _fresh()
	d2.creative = {"peaceful": true, "god_tools": true}
	var s2 := _start(d2)
	_put(s2, "goblin", Vector2i(1, 0))
	s2.use()
	ok(d2.battle != null, "and Use beside one attacks it too")
	ok(bool(GameCreative.run_command(d2, "peaceful off")["ok"]) and not GameCreative.peaceful(d2), "the god tools end the peace")
	ok(bool(GameCreative.run_command(d2, "peaceful on")["ok"]) and GameCreative.peaceful(d2), "and make it again")


## The heir somewhere below with one creature beside them: "dungeon", "cave", "realm" or "under".
func _place(where: String, calm: bool) -> GameSandbox:
	var d := _fresh()
	if calm:
		d.creative = {"peaceful": true}
	var sb := GameSandbox.start(d)
	sb.creatures = []
	match where:
		"dungeon":
			var door: Dictionary = GameSpaces.space("world/" + str(GameSpaces.space(GameUnderworld.stair_dungeon()).get("place", GameUnderworld.stair_dungeon())))["door"]
			sb.heir = Vector2i(int(door["x"]), int(door["z"]))
			sb.use()
		"realm":
			var realm := str(GameRealmLife.data()["realms"].keys()[0])
			var gate := GameGates.gate_of_realm(realm)
			var f: Dictionary = d.gates.get("fixed", {})
			for i in GameGates.slot_count(gate):
				f["%s:%d" % [gate, i]] = 0
			d.gates["fixed"] = f
			sb.heir = GameGates.front_of(d, gate)
			sb.step_through(gate, "realm:" + realm)
		"under":
			sb.space = GameUnderLand.space_of("underground")
			for s in GameUnderLand.layout(d.seed_value, "underground")["spots"]:   # (where one that hunts and cannot be tamed lives)
				if str(s["kind"]) == "post":
					GameUnderworld.set_down(sb, "underground", (s["at"] as Vector2i) + Vector2i(1, 0))
					GameUnderLife.refresh(sb, true)
					if sb.denizens.any(func(a): return bool(GameBehaviour.params(str(a["id"]))["hostile"]) and not GameMount.tameable(str(a["id"]))):
						break
	ok(sb.space != "world", "%s: the heir is there" % where)
	return sb


## One of those who live there set at `off` from the heir, standing still.
func _bring(sb: GameSandbox, off: Vector2) -> Dictionary:
	var hostile := sb.denizens.filter(func(a): return bool(GameBehaviour.params(str(a["id"]))["hostile"]) and not bool(a.get("boss", false)) and not (GameUnderworld.here(sb) and GameMount.tameable(str(a["id"]))))
	if hostile.is_empty():
		return {}
	for n in [Vector2i(0, -1), Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1)]:   # (off the way in, where Use goes out)
		if not GameUnderworld.here(sb) and GameInterior.passable(sb.interior, sb.heir.x + n.x, sb.heir.y + n.y):
			sb.heir += n
			break
	var a: Dictionary = hostile[0]
	a["x"] = sb.heir_point().x + off.x
	a["z"] = sb.heir_point().y + off.y
	a["mode"] = "idle"
	sb.denizens = [a]
	return a


## In a dungeon, a realm and the underworld a creature can be attacked by a click or by Use, in any house.
func test_below() -> void:
	for where in ["dungeon", "realm", "under"]:
		for calm in [false, true]:
			var tag := "%s%s" % [where, " in a peaceful house" if calm else ""]
			var sb := _place(where, calm)
			ok(not sb.denizens.is_empty(), "%s: something lives there" % tag)
			var a := _bring(sb, Vector2(1.0, 0.0))
			if a.is_empty():
				ok(false, "%s: nothing hostile there" % tag)
				continue
			var named := _named(sb, a)
			ok(GameAttack.can(named) and str(named["id"]) == str(a["id"]), "%s: a click names it and it can be attacked (%s)" % [tag, str(named)])
			ok(sb.thing_actions(named).any(func(o): return str(o["id"]) == "attack"), "%s: the menu offers it" % tag)
			sb.use()
			ok(sb.d.battle != null and sb.fight_foes.has(a), "%s: Use beside it begins the fight" % tag)
			sb = _place(where, calm)
			a = _bring(sb, Vector2(1.0, 0.0))
			sb.attack(_named(sb, a))
			ok(sb.d.battle != null, "%s: so does attacking it" % tag)
			sb = _place(where, calm)
			a = _bring(sb, Vector2(3.0, 0.0))
			var r := sb.attack(_named(sb, a))
			ok(sb.d.battle == null and (bool(r["ok"]) if where == "under" else str(r["text"]).contains("step up")), "%s: one out of reach is gone after, or the heir is told to step up (%s)" % [tag, r["text"]])


## Use at a notice board's door opens the board; the next Use, at the door, goes out again.
func test_board() -> void:
	var d := _fresh()
	var sb := GameSandbox.start(d)
	sb.creatures = []
	sb.heir = GameGoal.service_tile(TOWN, "board")
	var r := sb.use()
	ok(bool(r["ok"]) and str(r.get("open", "")) == "board" and sb.space != "world", "Use at the notice board opens it (%s)" % str(r))
	sb.use()
	ok(sb.space == "world", "and Use again goes out")


## The Blind Wyrm is in its lair and can be fought, in a peaceful house too, and there it does not begin.
func test_wyrm() -> void:
	for calm in [false, true]:
		var tag := "the wyrm%s" % (" in a peaceful house" if calm else "")
		var sb := _place("under", calm)
		var lair := {}
		for s in GameUnderLand.layout(sb.d.seed_value, "deep")["spots"]:
			if str(s["kind"]) == "boss":
				lair = s
		GameUnderworld.set_down(sb, "deep", (lair["at"] as Vector2i) + Vector2i(1, 0))
		GameUnderLife.refresh(sb, true)
		var boss := sb.denizens.filter(func(a): return bool(a.get("boss", false)))
		ok(boss.size() == 1, "%s is there" % tag)
		if boss.is_empty():
			continue
		boss[0]["x"] = sb.heir_point().x + 1.0
		boss[0]["z"] = sb.heir_point().y
		if calm:
			for i in 20:
				sb.step(1)
			ok(sb.d.battle == null, "%s waits to be woken" % tag)
			boss = sb.denizens.filter(func(a): return bool(a.get("boss", false)))
			boss[0]["x"] = sb.heir_point().x + 1.0
			boss[0]["z"] = sb.heir_point().y
		sb.denizens = boss
		ok(str(_named(sb, boss[0])["name"]) == str(GameUnderLand.data()["boss"]["name"]), "%s is named" % tag)
		sb.use()
		ok(sb.d.battle != null and str(sb.d.battle.enemies[0]["id"]) == "blind_wyrm", "%s: Use begins the fight" % tag)


func test_gate() -> void:
	# from within, the watch lets the heir out to it (GameWalls.let_by); one outside as the gates shut cannot go in after it
	var d0 := _fresh(23.5)
	var s0 := _start(d0, -3)
	s0.refresh()
	s0.creatures = []
	var out := _put(s0, "goblin", (_gate()["dir"] as Vector2i) * 7)
	ok(GameWalls.shut_now(d0), "the gates are shut")
	var went := s0.attack({"kind": "creature", "name": "Goblin", "id": "goblin", "uid": out["uid"]})
	ok(bool(went["ok"]) and s0.route.any(func(t): return GameWalls.shuts(t.x, t.y)), "from within, the heir goes out by the gate after it (%s)" % went["text"])
	var d := _fresh(23.5)
	var sb := GameSandbox.start(d)
	d.wicket = {}
	sb.companions = []
	sb.rest_until = INF
	sb.creatures = []
	sb.heir = (_gate()["centre"] as Vector2i) + (_gate()["dir"] as Vector2i) * 3
	var a := _put(sb, "goblin", (_gate()["dir"] as Vector2i) * -6)
	ok(GameWalls.shut_now(d) and GameWalls.let_by(d) == "", "the gates are shut, and the heir outside")
	var r := sb.attack({"kind": "creature", "name": "Goblin", "id": "goblin", "uid": a["uid"]})
	ok(not bool(r["ok"]) and str(r["text"]).contains("gates are shut"), "what is beyond them cannot be reached, and it says so (%s)" % r["text"])


func _lair(d: GameDynasty, kind: String) -> Dictionary:
	for area in ["greenvale", "whisperwood", "mirefen", "elderglade", "frostreach", "highcrag"]:
		var a := GameWorldGen.anchor(area)
		for r in range(0, 160, 10):
			for ang in 16:
				for lm in GameWildsSites.within(d, float(a["x"]) + cos(ang / 16.0 * TAU) * r, float(a["z"]) + sin(ang / 16.0 * TAU) * r, 12.0):
					if str(lm["kind"]) == kind and not GameWildsFights.dwellers(d, lm, GameDay.hour(d)).is_empty():
						return lm
	return {}


func test_dwellers() -> void:
	for kind in ["ruin", "bandit_camp", "battlefield", "cave"]:
		var d := _fresh()
		var lm := _lair(d, kind)
		if lm.is_empty():
			ok(kind != "ruin", "there is a ruin with somebody in it")
			continue
		var sb := _start(d)
		var a: Dictionary = GameWildsFights.dwellers(d, lm, GameDay.hour(d))[0]
		var n := sb.name_at(float(a["x"]), float(a["z"]))
		ok(str(n.get("site", "")) == str(lm["id"]), "%s: one who lives there is named (%s)" % [kind, str(n)])
		ok(sb.thing_actions(n).map(func(x): return x["id"]) == ["attack", "walk"], "%s: and can be attacked, not tamed" % kind)
		sb.heir = Vector2i(floori(float(a["x"])), floori(float(a["z"])))
		sb.step(1)
		ok(d.battle != null and not d.battle.heir_skip, "%s: walked right up to, they fight" % kind)
		ok(GameWildsFights.dwellers(d, lm, GameDay.hour(d)).is_empty(), "%s: and are not left standing there" % kind)
		var d2 := _fresh()
		var s2 := _start(d2)
		s2.heir = Vector2i(floori(float(a["x"])), floori(float(a["z"])))
		var r := s2.attack(n)
		ok(bool(r["fight"]) and d2.battle != null and str(s2.fight_site["id"]) == str(lm["id"]), "%s: an attack starts the same fight" % kind)
	# the approach trigger is not robbed of its own words when nobody is at arm's length
	var d3 := _fresh()
	ok(GameAttack.dweller_met(_start(d3), {}).is_empty(), "nobody is met where there is no landmark")


func test_raider() -> void:
	var d := _fresh()
	var sb := _start(d)
	var b := GameBuild.base()
	sb.heir = Vector2i(floori(float(b["x"])), floori(float(b["z"])))
	var id := "bren_cask"
	d.party.members.append({"id": id, "name": GameParty.def(id)["name"], "hp": 1, "mp": 0, "level": d.heir.level, "gen": d.gen, "due": 0.0, "battles": 0, "hired_gen": 1, "diseases": [], "order": "guard"})
	d.party.rest(d)
	sb.companions = GameCompanions.agents_for(d, float(sb.heir.x) + 0.5, float(sb.heir.y) + 0.5)
	GameEvents.begin(d, str(GameRaids.data()["kinds"]["thieves"]["event"]), "raid")
	for i in 60:
		sb.step(1)
		if str(sb.standoff.get("phase", "")) == "march":
			break
	ok(str(sb.standoff.get("phase", "")) == "march" and not GameHomeGuard.ready(sb), "thieves come, and the guards go to meet them")
	if str(sb.standoff.get("phase", "")) != "march":
		return
	var a: Dictionary = GameHomeGuard.raiders(sb)[0]
	var r := sb.attack(sb.name_at(float(a["x"]), float(a["z"])))
	ok(bool(r["ok"]) and str(sb.prey["named"]["kind"]) == "raider", "the heir goes after one")
	sb.heir = Vector2i(floori(float(a["x"])), floori(float(a["z"])))
	sb.step(1)
	ok(GameHomeGuard.ready(sb), "and reaching it opens the raid's own choice at once")
	ok(d.battle == null, "which is the heir's to answer")


func test_guards() -> void:
	var town: Dictionary = GameTownAlarm.data()
	# a creature that beat them back is tried again when they have healed
	var d := _fresh()
	var sb := _start(d, -3)
	var g := _gate()
	var a := _put(sb, "ogre", (g["dir"] as Vector2i) * 9)
	a["level"] = 60
	var feared := -1
	var again := false
	for i in 700:
		sb.tick += 1
		GameTownAlarm.tick(sb)
		d.world_seconds += float(GameSandbox.setting("tick_seconds"))
		var state := str(d.town_alarm.get("foes", {}).get(int(a["uid"]), {}).get("state", ""))
		if state == "feared" and feared < 0:
			feared = i
		if feared >= 0 and state == "fight":
			again = true
			ok(float(i - feared) * float(GameSandbox.setting("tick_seconds")) >= float(town["fight"]["hurt_seconds"]) - 1.0, "not before they have healed")
			break
	ok(feared >= 0, "a far stronger creature beats them back")
	ok(again, "and healed, they go for it again")
	# a raid at home nobody can meet, left unanswered, does not hold a town's guards back
	var d2 := _fresh()
	var s2 := _start(d2, -3)
	s2.standoff = {"phase": "none"}
	ok(not GameTownAlarm.gives_way(s2), "a raid that waits unanswered keeps no town's guards idle")
	s2.standoff = {"phase": "march"}
	ok(GameTownAlarm.gives_way(s2), "one being met does")


func test_screen(view: String) -> void:
	GraphicsSettings.set_world_view(view)
	root.size = Vector2i(1280, 720)
	var app: Node = GameApp.new()
	root.add_child(app)
	for _i in 4:
		await process_frame
	app.new_game("Tess", "warrior", "faetouched", 77, "human")
	var d: GameDynasty = app.dynasty
	d.pending_event = {}
	app.show_sandbox()
	var scr: Node = app.current
	scr.set_process(false)
	var sb: GameSandbox = scr.sb
	sb.companions = []
	sb.creatures = []
	sb.rest_until = INF
	sb.heir = (_gate()["centre"] as Vector2i) + (_gate()["dir"] as Vector2i) * 40
	d.world.weather_id = "clear"
	var a := _put(sb, "goblin", Vector2i(3, 0))
	scr._tick_wait = 100.0
	scr._process(0.0)
	await process_frame
	var area := Vector2(scr.size.x, scr.size.y - scr.BAR)
	var p: Vector2 = scr.view3d.project(float(a["x"]), float(a["z"]), scr.view3d.stand_y(float(a["x"]), float(a["z"]))) - Vector2(0, 8) if view == "25d" \
		else area * 0.5 + (Vector2(float(a["x"]), float(a["z"])) - Vector2(sb.heir) - scr.cam) * scr._cell()
	scr._tap(p, area)
	ok(str(scr._name_tag.get("text", "")).contains("double click to attack"), "%s: a click names it and tells how to attack (%s)" % [view, str(scr._name_tag.get("text", ""))])
	scr._double_click(p, area)
	ok(int(sb.prey.get("named", {}).get("uid", -1)) == int(a["uid"]), "%s: a double click goes after it (%s)" % [view, scr.last_line])
	scr._tick_wait = 0.0
	for i in 400:
		if d.battle != null:
			break
		scr._process(0.1)
	ok(d.battle != null, "%s: and the fight begins" % view)
	app.queue_free()
	for _i in 2:
		await process_frame
