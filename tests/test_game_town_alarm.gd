## A town that notices a hostile creature (GameTownAlarm): each state of a guard (notice, call, chase, fight, back, hold) and of the people who
## run indoors (flee, in, out), the leash, how many go and who stays at a gate, what is left alone (bosses, tame and kept creatures, the sea's, those behind a
## wall, a raid or a host), that nothing is given or saved and no die drawn, the heir's own fight, what they say then and afterwards, that they
## are found where they are drawn in both views at all four turns, what a tick costs in counts, and the data's checks.
## Run: godot --headless --path . -s res://tests/test_game_town_alarm.gd
extends SceneTree

const GameApp := preload("res://ui/play/game_app.gd")
const UiSettings := preload("res://ui/play/ui_settings.gd")
const GraphicsSettings := preload("res://ui/play/graphics_settings.gd")
const RaidArt := preload("res://ui/play/raid_art.gd")
const Tool := preload("res://tools/screenshots.gd")
const DIR := "user://test_town_alarm/"
const TOWN := "hearthmere"

var checks := 0
var fails := 0
var app: Node
var scr: Control


func ok(cond: bool, what: String) -> void:
	checks += 1
	if not cond:
		fails += 1
		print("FAIL: ", what)


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	GameData.load_all()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DIR))
	GameDynasty.save_path = DIR + "save.json"
	GameSaves.base = GameDynasty.save_path
	UiSettings.path = DIR + "settings.cfg"
	UiSettings.set_access("reduced_motion", true)   # (the view turns at once)
	UiSettings.force_touch = 0
	root.size = Vector2i(1280, 720)
	for t in ["test_data", "test_guard_states", "test_beaten", "test_rule", "test_leash", "test_limits", "test_left_alone", "test_walls", "test_fetched", "test_bell", "test_gives_way", "test_heir_fight", "test_folk", "test_folk_turn", "test_words", "test_watch", "test_far_town", "test_settlement", "test_costs", "test_along"]:
		call(t)
	for view in ["top", "25d"]:
		await test_screen(view)
	UiSettings.force_touch = -1
	print("town alarm tests: %d checks, %d failures" % [checks, fails])
	quit(1 if fails > 0 else 0)


func _fresh(hour: float = 11.0, seed_value: int = 77) -> GameDynasty:
	var d := GameDynasty.new_game(seed_value, "Tess", "warrior", "faetouched", "human")
	d.pending_event = {}
	d.heir.level = 10
	d.world.weather_id = "clear"
	d.world_seconds = float(GameDay.data()["settings"]["day_seconds"]) * 3.0
	d.world_seconds += float(GameDay.data()["settings"]["day_seconds"]) * fposmod(hour - GameDay.hour(d), 24.0) / 24.0
	return d


## The heir on the square, nothing about but what a test puts there.
func _start(d: GameDynasty) -> GameSandbox:
	var sb := GameSandbox.start(d)
	sb.companions = []
	sb.creatures = []
	sb.rest_until = INF
	GameVillagers.walkers_near(d, 356.0, 180.0, 60.0, 11.0)   # (the ways of the town's people known, as the screen has them)
	return sb


func _gate(i: int = 0) -> Dictionary:
	return GameWalls.gates(TOWN)[i]


func _put(sb: GameSandbox, id: String, at: Vector2, level: int = 1) -> Dictionary:
	var a := GameBehaviour.new_agent(9000 + sb.creatures.size(), id, at.x, at.y)
	a["level"] = level
	sb.creatures.append(a)
	return a


func _creature(sb: GameSandbox, uid: int) -> Dictionary:
	for a in sb.creatures:
		if int(a["uid"]) == uid:
			return a
	return {}


## A tick of the town alone, and of the clock: the creatures stand where they are put.
func _tick(sb: GameSandbox) -> void:
	sb.tick += 1
	GameTownAlarm.tick(sb)
	sb.d.world_seconds += float(GameSandbox.setting("tick_seconds"))


func _who(d: GameDynasty, role: String = "", state: String = "") -> Array:
	return d.town_alarm.get("who", {}).values().filter(func(w): return (role == "" or w["role"] == role) and (state == "" or w["state"] == state))


func _foe(d: GameDynasty, uid: int = 9000) -> String:
	return str(d.town_alarm.get("foes", {}).get(uid, {}).get("state", ""))


## Where everybody of the town is drawn: id -> point.
func _drawn(sb: GameSandbox) -> Dictionary:
	var out := {}
	var p := sb.heir_point()
	for w in GameVillagers.walkers_near(sb.d, p.x, p.y, 60.0, GameDay.hour(sb.d)):
		ok(not out.has(w["id"]), "%s is drawn once" % w["id"]) if out.has(w["id"]) else null
		out[w["id"]] = Vector2(float(w["x"]), float(w["z"]))
	return out


## The point `n` tiles out of a gate.
func _before(g: Dictionary, n: int) -> Vector2:
	return Vector2((g["centre"] as Vector2i) + (g["dir"] as Vector2i) * n) + Vector2(0.5, 0.5)


## Everything a guard's work must not touch.
func _purse(d: GameDynasty) -> String:
	var s := d.to_dict()
	s.erase("world_seconds")
	return JSON.stringify(s)


func test_data() -> void:
	ok(GameTownAlarm.validate().is_empty(), "the data are sound (%s)" % str(GameTownAlarm.validate()))
	var good: Dictionary = GameTownAlarm.data().duplicate(true)
	var wrong := [["guards", "sight", 0], ["guards", "send", 9], ["guards", "search_cells", 900], ["guards", "touch", 3.0], ["guards", "leash", 30.0], ["guards", "care", 22.0], ["guards", "walk", 0.5], ["guards", "run", 0.9], ["guards", "jobs", ["knight"]], ["guards", "jobs", []],
		["fight", "luck", 1.5], ["fight", "gone", 5.0], ["fight", "ticks", "long"], ["folk", "walk", 0.3], ["folk", "run", 1.0], ["folk", "near", 20.0], ["folk", "shy", 9.0], ["", "view_tiles", 90.0], ["", "speak_percent", 200], ["", "look_ticks", 0]]
	for w in wrong:
		var bad := good.duplicate(true)
		if w[0] == "":
			bad[w[1]] = w[2]
		else:
			bad[w[0]][w[1]] = w[2]
		GameTownAlarm._cache = bad
		ok(GameTownAlarm.validate().size() >= 1, "%s %s of %s is told of" % w)
	for block in ["guards", "fight", "folk"]:
		var bad := good.duplicate(true)
		bad.erase(block)
		GameTownAlarm._cache = bad
		ok(GameTownAlarm.validate().size() == 1, "%s missing is told of" % block)
	GameTownAlarm._cache = {}
	for g in GameTownAlarm.LINES:
		ok(GameTalk.variants(g) >= 2, "%s has words" % g)


## See it, stop short, call, run, fight, drive it off, go back: and nothing of the house's is any different for it.
func test_guard_states() -> void:
	for gi in GameWalls.gates(TOWN).size():
		var d := _fresh()
		var sb := _start(d)
		var g := _gate(gi)
		sb.heir = (g["centre"] as Vector2i) - (g["dir"] as Vector2i) * 6
		var before := _purse(d)
		var dice: int = d.rng.state
		_put(sb, "wolf", _before(g, 5))
		var seen := {}   # id -> states in order
		var last := _drawn(sb)
		var stays := 99
		var moved := 0.0
		var mover := ""
		var was_out := {}
		var shouts: Array = []
		var signs := {}
		var ticks := 0
		for i in 400:
			_tick(sb)
			ticks += 1
			for w in _who(d, "guard"):
				var s: Array = seen.get_or_add(w["id"], [])
				if s.is_empty() or s.back() != w["state"]:
					s.append(w["state"])
			for m in GameTownAlarm.marks(sb):
				signs[m["sign"]] = true
			shouts.append_array(GameTownAlarm.take_shouts(d))
			var now := _drawn(sb)
			for id in now:
				if last.has(id) and (was_out.has(id) or GameTownAlarm.busy(d, id)):   # (one on the streets whose watch ends steps over to the end of the round, alarm or none)
					if (now[id] as Vector2).distance_to(last[id]) > moved:
						moved = (now[id] as Vector2).distance_to(last[id])
						mover = "%s at %.2f" % [id, GameDay.hour(d)]
			was_out = d.town_alarm.get("who", {}).duplicate()
			last = now
			var left := GameVillagers.guards(g).filter(func(w): return not GameTownAlarm._is_away(d, str(w["id"]))).size()
			stays = mini(stays, left)
			if i > 2 and not GameTownAlarm.stirred(d):
				break
		var tag := str(g["id"])
		var full := seen.values().filter(func(s): return s == ["notice", "call", "chase", "fight", "back"])
		ok(full.size() == 1, "%s: one guard sees it, stops, calls, runs, fights and goes back (%s)" % [tag, str(seen)])
		ok(seen.values().all(func(s): return s == ["hold"] or (s[0] == "notice" and s.back() == "back")), "%s: whoever goes, comes back" % tag)
		ok(stays >= 1, "%s: a guard stays at the gate" % tag)
		ok(shouts.size() >= 1 and str(shouts[0]["text"]).to_lower().contains("wolf"), "%s: the call is heard (%s)" % [tag, str(shouts)])
		ok(signs.has("alert") and signs.has("call") and signs.has("out") and signs.has("foe"), "%s: each beat has its mark (%s)" % [tag, str(signs.keys())])
		ok(ticks < 400 and _creature(sb, 9000).is_empty(), "%s: the creature is gone and all is quiet in %d ticks" % [tag, ticks])
		ok(moved <= 1.5, "%s: nobody leaps (%.2f tiles in a tick, %s)" % [tag, moved, mover])
		ok(d.rng.state == dice, "%s: no die of the dynasty's is drawn" % tag)
		ok(_purse(d) == before, "%s: the save is the same to the letter: no gold, XP, drops, deed or quest" % tag)
		ok(d.battle == null, "%s: and no fight of the heir's" % tag)
		ok(sb.log.filter(func(l): return str(l["kind"]) == "guard").size() == 2, "%s: the log tells of it twice, as it begins and ends" % tag)


## One too strong for them: they are beaten back, rest hurt a while, and leave it be. Nobody is lost.
func test_beaten() -> void:
	var d := _fresh()
	var sb := _start(d)
	var g := _gate()
	sb.heir = (g["centre"] as Vector2i) - (g["dir"] as Vector2i) * 6
	var people := GameVillagers.guards(g).size()
	var a := _put(sb, "wolf", _before(g, 5), 60)
	var fought := 0
	for i in 300:
		_tick(sb)
		fought += _who(d, "guard", "fight").size()
		if _foe(d) == "feared" and _who(d, "guard").is_empty():
			break
	ok(fought > 0 and _foe(d) == "feared" and sb.creatures.has(a), "they are beaten back and it is still there")
	ok(d.town_alarm["hurt"].size() >= 1 and d.town_alarm["hurt"].keys().all(func(id): return GameTownAlarm.hurt(d, id)), "those who fought it rest")
	ok(GameVillagers.guards(g).size() == people, "nobody of the town is lost")
	for i in 60:
		_tick(sb)
	ok(_who(d, "guard").is_empty(), "and nobody goes for it again")
	a["x"] += 200.0
	d.world_seconds += float(GameTownAlarm.data()["fight"]["hurt_seconds"])
	ok(d.town_alarm["hurt"].keys().all(func(id): return not GameTownAlarm.hurt(d, id)), "until they have rested")


func test_rule() -> void:
	var d := _fresh()
	ok(GameTownAlarm.power_of(d, 1) == 10.0 and GameTownAlarm.power_of(d, 3) > GameTownAlarm.power_of(d, 2), "a guard is worth the heir's level, more of them more")
	var won := 0
	for uid in 200:
		ok(GameTownAlarm.drives_off(d, 1, 8, uid), "a weaker one is always driven off") if not GameTownAlarm.drives_off(d, 1, 8, uid) else null
		ok(not GameTownAlarm.drives_off(d, 1, 13, uid), "a much stronger one never") if GameTownAlarm.drives_off(d, 1, 13, uid) else null
		won += 1 if GameTownAlarm.drives_off(d, 1, 10, uid) else 0
	ok(won > 60 and won < 140, "an equal about half the time (%d of 200)" % won)
	ok(GameTownAlarm.drives_off(d, 2, 10, 5) == GameTownAlarm.drives_off(d, 2, 10, 5), "the same each time it is asked")


## One that runs is not followed far.
func test_leash() -> void:
	var d := _fresh()
	var sb := _start(d)
	var g := _gate()
	var leash := float(GameTownAlarm.data()["guards"]["leash"])
	sb.heir = (g["centre"] as Vector2i) - (g["dir"] as Vector2i) * 4
	var a := _put(sb, "wolf", _before(g, 4))
	var far := 0.0
	var chased := 0
	var again := 0
	for i in 200:
		if not _who(d, "guard", "chase").is_empty():
			chased += 1
			var to := _before(g, 60)
			var p := Vector2(a["x"], a["z"]).move_toward(to, 1.5)
			a["x"] = p.x
			a["z"] = p.y
		_tick(sb)
		for w in _who(d, "guard"):
			far = maxf(far, GameTownAlarm._past(d.town_alarm["town"], Vector2(w["x"], w["z"])))
		if chased > 0 and _who(d, "guard").is_empty():
			again += 1
	ok(chased > 3 and _foe(d) in ["left", ""], "they run after it and give it up (%d ticks, %s)" % [chased, _foe(d)])
	ok(far <= leash + 1.5, "never more than the leash past the wall (%.1f of %.1f)" % [far, leash])
	ok(again > 60, "and are back at their posts")
	ok(str(d.town_alarm["news"][TOWN]["how"]) == "gone" if d.town_alarm["news"].has(TOWN) else _foe(d) == "left", "what it came to is known")


## Four at once: so many to each, so many in all, and one always at each gate.
func test_limits() -> void:
	var d := _fresh()
	var sb := _start(d)
	var rules: Dictionary = GameTownAlarm.data()["guards"]
	var g := _gate()
	sb.heir = (g["centre"] as Vector2i) - (g["dir"] as Vector2i) * 4
	for k in 4:
		var side := Vector2(-(g["dir"] as Vector2i).y, (g["dir"] as Vector2i).x)
		_put(sb, "wolf", _before(g, 5) + side * (k * 1.5 - 2.0))
	var most := 0
	var each := 0
	for i in 200:
		_tick(sb)
		most = maxi(most, GameTownAlarm._out(d).size())
		for k in 4:
			each = maxi(each, GameTownAlarm._out(d, 9000 + k).size())
		for gate in GameWalls.gates(TOWN):
			var there := GameVillagers.guards(gate)
			var on := there.filter(func(w): return not GameTownAlarm._is_away(d, str(w["id"])))
			if there.size() > 1 and on.is_empty():
				ok(false, "%s is left alone" % gate["id"])
	ok(most >= 2 and most <= int(rules["out"]), "%d are out at most, of %d" % [most, int(rules["out"])])
	ok(each >= 1 and each <= int(rules["send"]), "%d for one creature, of %d" % [each, int(rules["send"])])


func _quiet(sb: GameSandbox, why: String, ticks: int = 24) -> void:
	for i in ticks:
		_tick(sb)
	ok(not GameTownAlarm.stirred(sb.d), "nobody stirs for %s" % why)


func test_left_alone() -> void:
	var g := _gate()
	var boss := ""
	var calm := ""
	var sea := ""
	for c in GameData.creatures:
		var id := str(c["id"])
		if bool(c.get("boss", false)):
			boss = id if bool(GameBehaviour.params(id)["hostile"]) else boss
		elif GameSeaLife.is_sea(id):
			sea = id
		elif not bool(GameBehaviour.params(id)["hostile"]):
			calm = id
	for id in [boss, calm, sea]:
		var sb := _start(_fresh())
		sb.heir = (g["centre"] as Vector2i) - (g["dir"] as Vector2i) * 4
		_put(sb, id, _before(g, 4))
		ok(id != "", "there is such a creature")
		_quiet(sb, id)
	# kept creatures (as the raised dead and the companions) are in a list of their own: never looked at
	var d := _fresh()
	var sb := _start(d)
	sb.heir = (g["centre"] as Vector2i) - (g["dir"] as Vector2i) * 4
	var at := _before(g, 3)
	sb.kept_walkers = [{"uid": 5, "id": "wolf", "x": at.x, "z": at.y, "mode": "follow"}]
	_quiet(sb, "a kept creature")
	ok(d.town_alarm.is_empty(), "and nothing at all is noted")
	# monstrous townsfolk are townsfolk
	d = _fresh()
	sb = _start(d)
	sb.heir = (g["centre"] as Vector2i) - (g["dir"] as Vector2i) * 4
	_quiet(sb, "the town's own people, whatever they are")
	# far from any town
	sb.heir = Vector2i(-400, 60)
	_put(sb, "wolf", Vector2(-396, 60))
	ok(GameTownAlarm.town_near(sb).is_empty(), "no town there")
	_quiet(sb, "a creature in the wilds")


## The first guard to call has the bell rung: once for what comes, not again until `bell_seconds` have gone.
func test_bell() -> void:
	var g := _gate()
	var d := _fresh()
	var sb := _start(d)
	sb.heir = (g["centre"] as Vector2i) - (g["dir"] as Vector2i) * 3
	ok(GameTownAlarm.take_bell(d).is_empty(), "no bell with nothing about")
	_put(sb, "wolf", _before(g, 5))
	var rung: Array = []
	for i in 40:
		_tick(sb)
		var b := GameTownAlarm.take_bell(d)
		if not b.is_empty():
			rung.append(b)
			ok(not _who(d, "guard", "call").is_empty(), "it is rung as a guard calls")
	ok(rung.size() == 1, "one wolf, one bell (%d)" % rung.size())
	if rung.is_empty():
		return
	ok(Vector2(float(rung[0]["x"]), float(rung[0]["z"])).distance_to(_before(g, 0)) < 15.0, "by the gate it came to")
	var c := {"al": d.town_alarm, "at": float(d.town_alarm["rung_at"]) + 1.0}
	GameTownAlarm._ring(c, {"x": 1.0, "z": 1.0})
	ok(GameTownAlarm.take_bell(d).is_empty(), "another call a moment later rings none")
	c["at"] = float(d.town_alarm["rung_at"]) + float(GameTownAlarm.data()["guards"]["bell_seconds"])
	GameTownAlarm._ring(c, {"x": 1.0, "z": 1.0})
	ok(not GameTownAlarm.take_bell(d).is_empty() and GameTownAlarm.take_bell(d).is_empty(), "one after that does, and is heard once")


## A wall is not seen through, and a gate is, open or shut (its guards have a spyhole and a wicket): by night too they go out to what prowls there.
func test_walls() -> void:
	var g := _gate()
	for hour in [11.0, 23.5]:
		var d := _fresh(hour)
		var sb := _start(d)
		sb.heir = (g["centre"] as Vector2i) - (g["dir"] as Vector2i) * 3
		_put(sb, "wolf", _before(g, 6))
		var shut := GameWalls.shut_now(d)
		ok(shut == (hour > 20.0), "the gates are %s at %.0f" % ["shut" if hour > 20.0 else "open", hour])
		for i in 12:
			_tick(sb)
		ok(not _who(d, "guard").is_empty(), "it is seen through the gate at %.0f" % hour)
		ok(_who(d, "folk").is_empty() or not shut, "but the people do not see through a shut one")
		var fought := false
		for i in 200:
			_tick(sb)
			fought = fought or not _who(d, "guard", "fight").is_empty()
			if sb.creatures.is_empty():
				break
		ok(fought and sb.creatures.is_empty(), "they go out to it and drive it off at %.0f" % hour)
		for i in 200:
			_tick(sb)
		ok(_who(d, "guard").is_empty(), "and are back at their posts within")
	# behind a wall it is not seen
	var d2 := _fresh(11.0)
	var sb2 := _start(d2)
	var at := (g["centre"] as Vector2i) + (g["dir"] as Vector2i) * 6
	sb2.heir = (g["centre"] as Vector2i) - (g["dir"] as Vector2i) * 3
	var c := {"d": d2, "shut": false}
	var side := Vector2i((g["dir"] as Vector2i).y, (g["dir"] as Vector2i).x)
	ok(not GameTownAlarm._guard_sees(c, Vector2(sb2.heir + side * 8), Vector2(at + side * 8)), "nothing is seen through the wall itself")


## One seen by the people alone brings the guards: they are fetched.
func test_fetched() -> void:
	var tried := 0
	var came := 0
	for k in 20:
		var hour := 8.0 + float(k) * 0.5
		var d := _fresh(hour)
		var sb := _start(d)
		var all := GameVillagers.walkers_near(d, float(sb.heir.x), float(sb.heir.y), 30.0, hour)
		var guards := GameVillagers.walkers_near(d, float(sb.heir.x), float(sb.heir.y), 60.0, hour).filter(func(w): return GameTownAlarm.is_guard(w))
		for w in all:
			var p := Vector2(float(w["x"]), float(w["z"]))
			var at := p + Vector2(1.0, 0.0)
			if GameTownAlarm.is_guard(w) or not w.has("home") or p.distance_to(sb.heir_point()) > 30.0 or guards.any(func(g): return Vector2(float(g["x"]), float(g["z"])).distance_to(at) <= 13.0) \
					or not guards.any(func(g): return Vector2(float(g["x"]), float(g["z"])).distance_to(p) <= 18.0):
				continue
			tried += 1
			_put(sb, "wolf", at)
			for i in 40:
				_tick(sb)
				if not _who(d, "guard", "chase").is_empty():
					came += 1
					break
			break
		if tried >= 3:
			break
	ok(tried > 0 and came == tried, "somebody frightened where no guard sees fetches one (%d of %d)" % [came, tried])


## A host or a raid comes first: nobody new is stirred, and those out go back.
func test_gives_way() -> void:
	var d := _fresh()
	var sb := _start(d)
	var g := _gate()
	sb.heir = (g["centre"] as Vector2i) - (g["dir"] as Vector2i) * 4
	var a := _put(sb, "wolf", _before(g, 5))
	sb.standoff = {"phase": "march"}
	_quiet(sb, "a creature while a host is about")
	sb.standoff = {}
	for i in 60:
		_tick(sb)
		if not _who(d, "guard", "chase").is_empty():
			break
	ok(not _who(d, "guard", "chase").is_empty(), "with none about they go")
	sb.standoff = {"phase": "clash"}
	_tick(sb)
	ok(_who(d, "guard").all(func(w): return w["state"] == "back"), "and turn back when one comes")
	for i in 60:
		_tick(sb)
	ok(_who(d).is_empty() and sb.creatures.has(a), "to their posts")


## The heir can take the creature on at any time, and it is the ordinary fight.
func test_heir_fight() -> void:
	var fights: Array = []
	for with_guards in [false, true]:
		var d := _fresh()
		var sb := _start(d)
		var g := _gate()
		sb.heir = (g["centre"] as Vector2i) - (g["dir"] as Vector2i) * 6
		var a := _put(sb, "wolf", _before(g, 4), 9)
		a["spawn"] = [3, 4]
		if with_guards:
			for i in 60:
				_tick(sb)
				if _foe(d) == "fight":
					break
			ok(_foe(d) == "fight", "the guards are at it")
		sb.heir = Vector2i(Vector2(a["x"], a["z"]).floor())
		a["mode"] = "chase"
		a["target"] = {"x": sb.heir_point().x, "z": sb.heir_point().y}
		var gold := int(d.heir.gold)
		ok(sb._contact(), "the creature reaches the heir")
		ok(d.battle != null and int(d.heir.gold) == gold and sb.creatures.is_empty(), "and the heir's own fight begins")
		if d.battle != null:
			fights.append(JSON.stringify(d.battle.enemies.map(func(e): return [e["id"], e["level"], e["hp"]])))
		if with_guards:
			_tick(sb)
			ok(_who(d, "guard").all(func(w): return w["state"] in ["back", "hold"]), "the guards leave it to the heir")
			ok(str(d.town_alarm["news"][TOWN]["how"]) == "heir", "and the town will say so")
	ok(fights.size() == 2 and fights[0] == fights[1], "the same foes with the guards by as without (%s)" % str(fights))


## Somebody out of doors in a town of the four, whose day has a way between two doors or from home to a field.
func _walker(d: GameDynasty, sb: GameSandbox) -> Dictionary:
	for hour in [8.0, 9.0, 10.0, 12.0, 14.0, 16.0, 17.0, 18.0]:
		d.world_seconds += float(GameDay.data()["settings"]["day_seconds"]) * fposmod(float(hour) - GameDay.hour(d), 24.0) / 24.0
		for w in GameVillagers.walkers_near(d, 356.0, 180.0, 40.0, GameDay.hour(d)):
			if not w.has("home") or GameTownAlarm.is_guard(w):
				continue
			var trip := GameVillagers.trip_of(d, w["home"], int(w["n"]))
			var on := GameVillagers.along(trip, GameDay.hour(d))
			if float(on["s"]) > 6.0 and float(on["s"]) < float(trip["length"]) - 6.0 and float(trip["length"]) < 60.0:
				sb.heir = Vector2i(int(w["x"]), int(w["z"]))
				return w
	return {}


## Open ground three and a half tiles from somebody, in plain view of them (not in a building, wherever this seed's town has them).
func _in_view(d: GameDynasty, from: Vector2) -> Vector2:
	var ground := GamePath.world_ground(d)
	for i in 16:
		var at := from + Vector2(3.5, 0.5).rotated(TAU * float(i) / 16.0)
		if GamePath.passable(ground, Vector3i(floori(at.x), GamePath.SURFACE, floori(at.y)), GamePath.data()["movers"]["walker"]) and GameWalls.line_clear(from, at, false, 0.25, Callable(), d.built):
			return at
	ok(false, "there is open ground beside them")
	return from + Vector2(3.5, 0.5)


## Start, run, in at a door, wait, out again and on to where the hour has them.
func test_folk() -> void:
	var d := _fresh()
	var sb := _start(d)
	var w := _walker(d, sb)
	ok(not w.is_empty(), "somebody is out of doors")
	if w.is_empty():
		return
	var id := str(w["id"])
	var before := _purse(d)
	var dice: int = d.rng.state
	var a := _put(sb, "wolf", _in_view(d, Vector2(float(w["x"]), float(w["z"]))), 60)
	d.town_alarm = {}
	GameTownAlarm._of(d)["foes"][9000] = {"uid": 9000, "id": "wolf", "level": 60, "x": a["x"], "z": a["z"], "state": "feared", "t": 0, "hit": -1000, "called": true, "trail": []}   # (one the guards have given up on)
	d.town_alarm["town"] = GameTownAlarm.town_near(sb)
	var states: Array = []
	var last := Vector2(float(w["x"]), float(w["z"]))
	var leap := 0.0
	var ran := 0.0
	var fright := false
	var inside_ok := true
	var steps := 0
	for i in 600:
		_tick(sb)
		if i == 60:
			sb.creatures.erase(a)   # it has gone
		var r: Dictionary = d.town_alarm["who"].get(id, {})
		var now := _drawn(sb)
		if r.is_empty():
			if states.size() > 0:
				if now.has(id):
					leap = maxf(leap, (now[id] as Vector2).distance_to(last))
				break
			continue
		if states.is_empty() or states.back() != r["state"]:
			states.append(r["state"])
		fright = fright or GameTownAlarm.marks(sb).any(func(m): return m["key"] == "v%s" % id and m["sign"] == "fright")
		if r["state"] == "in":
			inside_ok = inside_ok and not now.has(id) and (float(r["s"]) > 0.0 or GameVillagers.present(d, w["home"], int(w["n"]), GameDay.hour(d)))
			last = Vector2(r["x"], r["z"])
		else:
			ok(now.has(id), "%s is drawn while %s" % [id, r["state"]]) if not now.has(id) else null
			if now.has(id):
				leap = maxf(leap, (now[id] as Vector2).distance_to(last))
				if r["state"] == "flee":
					ran = maxf(ran, (now[id] as Vector2).distance_to(last))
				last = now[id]
		steps += 1
	ok(states == ["flee", "in", "out"], "they run, go in, and come out again (%s)" % str(states))
	ok(fright, "with a mark of fright")
	ok(inside_ok, "indoors they are not drawn, and are found at home")
	ok(ran > 1.0, "a run is quicker than a walk (%.2f tiles a tick)" % ran)
	ok(leap <= 2.0, "and nobody is ever set down elsewhere (%.2f tiles at most, %d ticks)" % [leap, steps])
	ok(d.rng.state == dice and _purse(d) == before, "no die, nothing saved")


## With the creature on the way home they turn for the door at the other end, when there is one.
func test_folk_turn() -> void:
	var d := _fresh()
	var trip := {"path": [Vector2(0, 0), Vector2(40, 0)], "length": 40.0, "leave": 8.0, "back": 18.0, "walk": 2.0, "hours": 6.0, "work": "smith"}
	var r := {"trip": trip, "s": 15.0}
	var c := {"d": d, "wild": {}}
	ok(GameTownAlarm._way_in(c, r) == -1, "the nearer door is home")
	c["wild"] = {1: {"x": 11.0, "z": 0.5}}
	ok(GameTownAlarm._way_in(c, r) == 1, "but not past the creature")
	trip["work"] = "field"
	r["s"] = 35.0
	c["wild"] = {}
	ok(GameTownAlarm._way_in(c, r) == -1, "a field has no door")


func _say(d: GameDynasty, sb: GameSandbox, id: String) -> Dictionary:
	for w in GameTalk.nearby(d, sb.heir_point().x, sb.heir_point().y, GameDay.hour(d), 90.0, 0.0):
		if str(w["id"]) == id:
			return GameTalk.talk(d, w, GameDay.hour(d))
	return {}


func test_words() -> void:
	var d := _fresh()
	var sb := _start(d)
	var g := _gate()
	sb.heir = (g["centre"] as Vector2i) - (g["dir"] as Vector2i) * 6
	_put(sb, "wolf", _before(g, 5))
	var said := {}
	for i in 200:
		_tick(sb)
		for w in _who(d, "guard"):
			if not said.has(w["state"]):
				var r := _say(d, sb, w["id"])
				said[w["state"]] = r
				ok(not r.is_empty() and str(r.get("bare", "")) != "" and (r["choices"] as Array).is_empty(), "a guard at '%s' says a word and no more (%s)" % [w["state"], str(r.get("bare", ""))])
				ok(not str(r.get("bare", "")).contains("{"), "with every word filled in")
		if i > 2 and not GameTownAlarm.stirred(d):
			break
	ok(said.has("chase") and said.has("fight") and said.has("back"), "in each state (%s)" % str(said.keys()))
	var told: Array = d.town_alarm["told"].keys()
	ok(told.size() >= 1 and d.town_alarm["told"].values().any(func(t): return t["how"] == "won"), "those who went have it to tell")
	var id: String = told.filter(func(x): return str(x).contains("gate"))[0] if told.any(func(x): return str(x).contains("gate")) else ""
	ok(id != "", "one of the gate's among them")
	var after := _say(d, sb, id)
	ok(str(after.get("bare", "")).to_lower().contains("wolf"), "a guard tells of it that day (%s)" % str(after.get("bare", "")))
	# others of the town: some do, some do not
	var n := 0
	for k in 200:
		n += 1 if GameTownAlarm.say_after(d, {"id": "x%d" % k, "place": TOWN, "job_id": "farmer"}, absi(hash(k)), {"heir": "Tess"}) != "" else 0
	ok(n > 40 and n < 120, "some of the town speak of it (%d of 200)" % n)
	ok(GameTownAlarm.say_after(d, {"id": "x", "place": "elsewhere", "job_id": ""}, 0, {"heir": "Tess"}) == "", "none in another town")
	d.world_seconds += float(GameDay.data()["settings"]["day_seconds"])
	ok(GameTownAlarm.say_after(d, {"id": id, "place": TOWN, "job_id": "gate_guard"}, 0, {"heir": "Tess"}) == "", "and nobody the day after")
	# a new visit: all are where the hour has them
	d.world_seconds -= float(GameDay.data()["settings"]["day_seconds"])
	_put(sb, "wolf", _before(g, 5))
	for i in 12:
		_tick(sb)
	ok(GameTownAlarm.stirred(d), "another comes")
	GameSandbox.start(d)
	ok(not GameTownAlarm.stirred(d) and not d.town_alarm["told"].is_empty(), "a new visit begins quiet, and what they have to tell is kept")
	ok(not d.to_dict().has("town_alarm"), "none of it is saved")
	ok(GameDynasty.from_dict(JSON.parse_string(JSON.stringify(d.to_dict()))).town_alarm.is_empty(), "and a loaded house knows nothing of it")


## The watch of a town of the house's goes too, is found and named where it is, and is back at its post after.
func test_watch() -> void:
	var d := _fresh()
	d.kingdom = {"name": "Test", "founded": 0, "holdings": []} if d.kingdom.is_empty() else d.kingdom
	var rec := {}
	for h in GameKingdom.holdings(d):
		if str(h["id"]) == TOWN:
			rec = h
	if rec.is_empty():
		var a := GameWorldGen.anchor(TOWN)
		rec = {"id": TOWN, "name": "Hearthmere", "x": int(a["x"]), "z": int(a["z"]), "homes": 9, "how": "won"}
		d.kingdom["holdings"].append(rec)
	rec = GameKingdom.holding(d, TOWN)
	GameWatch._write(rec, {"n": 4, "grade": 1, "captain": -1})
	var sb := _start(d)
	sb.heir = Vector2i(int(rec["x"]), int(rec["z"]))
	var posts := GameTownGuard.posted(d, rec)
	ok(posts.size() == 4, "a watch of four (%d)" % posts.size())
	if posts.is_empty():
		return
	var w: Dictionary = posts[0]
	var spot := Vector2(w["x"], w["z"])
	for k in [Vector2(5, 0), Vector2(-5, 0), Vector2(0, 5), Vector2(0, -5), Vector2(4, 4), Vector2(-4, -4)]:
		if GameWalls.line_clear(spot, spot + k, false) and GameBehaviour.ground_walkable(d, floori(spot.x + k.x), floori(spot.y + k.y), false, true):
			_put(sb, "wolf", spot + k)
			break
	ok(sb.creatures.size() == 1, "a wolf on the square")
	var away := false
	var named := false
	for i in 300:
		_tick(sb)
		for r in _who(d, "guard", "chase") + _who(d, "guard", "fight"):
			if str(r["id"]).begins_with("watch:"):
				away = true
				var at := GameTownGuard.walkers(sb, float(r["x"]), float(r["z"]), 40.0).filter(func(o): return o["id"] == r["id"])
				ok(at.size() == 1 and is_equal_approx(float(at[0]["x"]), float(r["x"])), "the watch is drawn once, where it is") if at.size() != 1 else null
				named = named or str(sb.name_at(float(r["x"]), float(r["z"])).get("kind", "")) == "person"
		if away and not GameTownAlarm.stirred(d):
			break
	ok(away, "one of the watch goes")
	ok(named, "and is named there")
	ok(not GameTownAlarm.stirred(d), "and all are back")
	ok(GameTownGuard.posted(d, rec)[0]["x"] == w["x"], "at their posts")


## A walled town of the far world does as the four do.
func test_far_town() -> void:
	var d := _fresh()
	var far: Dictionary = Tool.aim_far(d, "town")
	var p: Dictionary = far["place"]
	var id := str(p["id"])
	var sb := _start(d)
	GameFarPlaces.follow(d.seed_value, int(p["x"]), int(p["z"]))
	var g: Dictionary = GameWalls.gates(id)[0]
	sb.heir = (g["centre"] as Vector2i) - (g["dir"] as Vector2i) * 6
	ok(str(GameTownAlarm.town_near(sb).get("id", "")) == id, "the far town is the one by the heir")
	_put(sb, "wolf", _before(g, 5))
	var states := {}
	for i in 200:
		_tick(sb)
		for w in _who(d, "guard"):
			states[w["state"]] = true
	ok(["notice", "call", "chase", "fight", "back"].all(func(k): return states.has(k)) and sb.creatures.is_empty(), "its guards drive the creature off (%s)" % str(states.keys()))
	ok(sb.log.any(func(l): return str(l["text"]).contains(str(p["name"]))), "and it is told by its name")


## A settlement the house raised, with no wall: its watch goes, and its people run indoors and come out again.
func test_settlement() -> void:
	var d := GameDynasty.new_game(7, "Tess", "warrior", "faetouched", "human")
	d.pending_event = {}
	d.heir.level = 10
	d.heir.gold = 100000
	d.heir.age = 30.0
	d.world.year = 20.0
	GameCraft.add_material(d, "oak", 2000)
	GameCraft.add_material(d, "stone", 2000)
	var mid := GameWorldGen.home_bounds().get_center()
	var id := ""
	for lm in GameWildsSites.within(d, float(mid.x), float(mid.y), 400.0):
		if str(lm["kind"]) != "ruin" or GameSettle.place_error(d, lm) != "" or (GameSettle.survey(d, lm)["lots"] as Array).size() < 10:
			continue
		var lid := str(lm["id"])
		d.wilds["found"] = [lid]
		d.wilds["used"] = {lid: {"gen": d.gen, "n": 1}}
		d.wilds["cleared"] = {lid: d.gen}
		if bool(GameSettle.raise_hall(d, lm, "Stonewick")["ok"]):
			id = GameSettle.id_of(lm)
		break
	ok(id != "", "a hall is raised")
	if id == "":
		return
	var h := GameKingdom.holding(d, id)
	for i in range(1, 10):
		h["site"]["lots"][i][4] = "house"
		h["site"]["lots"][i][5] = 15
	h["homes"] = 7
	GameWatch._write(h, {"n": 4, "grade": 1, "captain": -1})
	GameSettle.changed()
	GameSettle.sync(d)
	d.world_seconds += float(GameDay.data()["settings"]["day_seconds"]) * fposmod(10.0 - GameDay.hour(d), 24.0) / 24.0
	var sb := _start(d)
	sb.heir = Vector2i(int(h["x"]), int(h["z"]))
	ok(str(GameTownAlarm.town_near(sb).get("id", "")) == id, "it is the town by the heir")
	var folk := GameVillagers.walkers_near(d, float(h["x"]), float(h["z"]), 30.0, GameDay.hour(d)).filter(func(w): return not GameTownAlarm.is_guard(w))
	ok(not folk.is_empty(), "somebody is about (%d)" % folk.size())
	if folk.is_empty():
		return
	_put(sb, "wolf", Vector2(float(folk[0]["x"]) + 3.0, float(folk[0]["z"]) + 1.0))
	var states := {}
	for i in 400:
		_tick(sb)
		for w in _who(d):
			states["%s %s" % [w["role"], w["state"]]] = true
		if i > 6 and not GameTownAlarm.stirred(d):
			break
	ok(states.has("folk flee") and states.has("folk out"), "its people run, and come out again (%s)" % str(states.keys()))
	ok(states.has("guard chase") and states.has("guard fight"), "its watch goes for it")
	ok(not GameTownAlarm.stirred(d), "and all is as before")


## What a tick costs, in counts: nothing with no hostile creature by, few cells of a way at most.
func test_costs() -> void:
	var d := _fresh()
	var sb := _start(d)
	var g := _gate()
	sb.heir = (g["centre"] as Vector2i) - (g["dir"] as Vector2i) * 6
	var looks := GameTownAlarm.looks
	_put(sb, "deer", _before(g, 5)) if not GameCombat.creature_def("deer").is_empty() else null
	for i in 40:
		_tick(sb)
	ok(GameTownAlarm.looks == looks and d.town_alarm.is_empty(), "with no hostile creature nobody is even asked for")
	sb.creatures = []
	_put(sb, "wolf", _before(g, 40))
	for i in 40:
		_tick(sb)
	ok(GameTownAlarm.looks == looks, "nor with one well off from the town")
	# a town whose people's ways are not known yet: they are worked on a little at a time, never all in one tick
	GameVillagers.reset_layout()
	var fresh := GameSandbox.start(d)
	fresh.companions = []
	fresh.creatures = []
	fresh.rest_until = INF
	fresh.heir = sb.heir
	_put(fresh, "wolf", _before(g, 5), 60)
	var known: Array = [0]
	for i in 30:
		_tick(fresh)
		known.append(GameVillagers._trips.size())
	ok(range(1, known.size()).all(func(i): return known[i] - known[i - 1] <= 1), "the way of one person at most is finished in a tick (%s)" % str(known))
	ok(not _who(d, "guard").is_empty(), "and the gate's guards see it all the same")
	d.town_alarm = {}
	# inside the wall, behind houses: ways have to be looked for
	sb.creatures = []
	var mid := GameWorldGen.anchor(TOWN)
	var most := 0
	var asked := 0
	var ticks := 0
	for k in 6:
		var gate: Dictionary = GameWalls.gates(TOWN)[k % GameWalls.gates(TOWN).size()]
		sb = _start(d)
		d.town_alarm = {}
		sb.heir = (gate["centre"] as Vector2i) - (gate["dir"] as Vector2i) * 10
		var a := _put(sb, "wolf", _before(gate, 3))
		for i in 80:
			var c0 := GameTownAlarm.cells
			var l0 := GameTownAlarm.looks
			if not _who(d, "guard", "chase").is_empty() and _foe(d) == "seen":   # it slips in among the houses
				var to := Vector2(float(mid["x"]), float(mid["z"]) + 6.0 * (k - 2))
				var p := Vector2(a["x"], a["z"]).move_toward(to, 1.6)
				a["x"] = p.x
				a["z"] = p.y
			_tick(sb)
			ticks += 1
			most = maxi(most, GameTownAlarm.cells - c0)
			asked = maxi(asked, GameTownAlarm.looks - l0)
	ok(most > 0 and most <= int(GameTownAlarm.data()["guards"]["search_cells"]), "a tick looks at %d cells at most for all their ways, of %d" % [most, int(GameTownAlarm.data()["guards"]["search_cells"])])
	ok(asked <= 1, "and asks for the town's people once at most")


## `along` is the old `outside` taken apart: out just when somebody is drawn, at the place its distance gives.
func test_along() -> void:
	var d := _fresh()
	var n := 0
	for w in GameVillagers.walkers_near(d, 356.0, 180.0, 60.0, 11.0):
		if not w.has("home"):
			continue
		var trip := GameVillagers.trip_of(d, w["home"], int(w["n"]))
		var on := GameVillagers.along(trip, 11.0)
		var e := GameVillagers._at(trip["path"], float(on["s"]), bool(on["forward"]))
		ok(bool(on["out"]) and is_equal_approx(e["x"], w["x"]) and is_equal_approx(e["z"], w["z"]), "%s is where their distance along the way says" % w["id"])
		n += 1
	ok(n > 0, "%d people out of doors" % n)


# ---------------------------------------------------------------- the screen

## A frame of the screen with the world's clock held (no tick passes, so nobody moves).
func frame() -> void:
	scr._tick_wait = 100.0
	scr._process(0.0)
	await process_frame


func area() -> Vector2:
	return Vector2(scr.size.x, scr.size.y - scr.BAR)


## The middle of somebody's picture on the map area, from the camera itself in 2.5D (its own unproject, not the view's `project`).
func middle(w: Dictionary, view: String) -> Vector2:
	if view == "25d":
		var s: Sprite3D = scr.view3d.sprites["v%s" % w["id"]]
		var v: SubViewport = scr.view3d.viewport
		var at: Vector2 = scr.view3d.camera.unproject_position(s.position + Vector3(0, float(s.get_meta("h")) * 0.5, 0))
		return at + (area() - Vector2(v.size) * float(scr.view3d.pixel_scale)) * 0.5 if float(scr.view3d.pixel_scale) == 1.0 else at * float(scr.view3d.pixel_scale) + (area() - Vector2(v.size) * float(scr.view3d.pixel_scale)) * 0.5
	var cell: float = scr._cell()
	var box: Vector2 = scr._figure_size(scr._villager_tex(w), cell) * float(w["scale"])
	return (scr._runner_point(w) - Vector2(scr.sb.heir) - scr.cam) * cell + area() * 0.5 + Vector2(0, cell * 0.3 - box.y * 0.5)


func test_screen(view: String) -> void:
	GraphicsSettings.set_world_view(view)
	app = GameApp.new()
	root.add_child(app)
	for _i in 4:
		await process_frame
	app.new_game("Tess", "warrior", "faetouched", 77, "human")
	var d: GameDynasty = app.dynasty
	d.pending_event = {}
	d.heir.level = 10
	d.world.weather_id = "clear"
	d.world_seconds += float(GameDay.data()["settings"]["day_seconds"]) * fposmod(11.0 - GameDay.hour(d), 24.0) / 24.0
	app.show_sandbox()
	scr = app.current
	scr.set_process(false)
	var sb: GameSandbox = scr.sb
	var g := _gate()
	sb.companions = []
	sb.creatures = []
	sb.rest_until = INF
	sb.heir = (g["centre"] as Vector2i) - (g["dir"] as Vector2i) * 5
	await frame()
	_put(sb, "wolf", _before(g, 5))
	var shouted := false
	for i in 60:
		sb.tick += 1
		GameTownAlarm.tick(sb)
		await frame()
		shouted = shouted or not (scr._bubbles as Dictionary).is_empty() if scr._bubbles is Dictionary else shouted or not (scr._bubbles as Array).is_empty()
		if not _who(d, "guard", "chase").is_empty():
			break
	ok(shouted, "%s: the call shows over the guard's head" % view)
	ok(app.sound.fx_log.count("alarm_bell") == 1, "%s: and the alarm bell is heard, once" % view)
	for i in 3:
		sb.tick += 1
		GameTownAlarm.tick(sb)
	for turn in (4 if view == "25d" else 1):
		if view == "25d":
			scr.camera.turns = turn
			scr.view3d.turn_to(turn, true)
		await frame()
		await frame()
		var tag := "%s turn %d" % [view, turn]
		var picked := 0
		for w in GameTownAlarm.runners(d):
			var p := middle(w, view)
			if not Rect2(Vector2.ZERO, area()).grow(-20.0).has_point(p):
				continue
			var got: Dictionary = scr._runner_at(p, area())
			if got.is_empty() or got["id"] != w["id"]:   # (another may stand before them)
				continue
			picked += 1
			scr._name_tag = {}
			scr._tap(p, area())
			ok(str(scr._name_tag.get("text", "")).contains(str(w["job"])), "%s: a click names them where they are drawn (%s)" % [tag, str(scr._name_tag)])
			ok(sb.route.is_empty(), "%s: and walks nowhere" % tag)
			scr._double_click(p, area())
			var to: Vector2i = sb.route.back() if not sb.route.is_empty() else sb.heir
			ok(Vector2(to).distance_to(Vector2(w["x"], w["z"])) <= 2.5, "%s: a double click goes to them" % tag)
			sb.cancel_walk()
		ok(picked >= 1, "%s: somebody out after it was picked (%d)" % [tag, picked])
		ok(scr._runner_at(Vector2(4, 4), area()).is_empty(), "%s: nobody in an empty corner" % tag)
	sb.creatures = []
	d.town_alarm = {}
	ok(scr._runner_at(area() * 0.5, area()).is_empty(), "%s: nobody with nothing about" % view)
	app.queue_free()
	await process_frame
