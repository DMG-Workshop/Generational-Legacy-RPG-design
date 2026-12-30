## The life the open world's creatures live of their own (data/creatures/life.json, core/game/game_beast_life.gd, ui/play/beast_art.gd): the data and
## what its check refuses; a creature not born to it steps as it always did; natural enemies go for each other, the stronger mostly wins, one runs or
## falls, and the heir gets nothing for it but now and then a small find, so many a day; one in a brawl notices the heir late, and one hurt starts the
## real fight weaker and worth less; creatures of the day sleep by night and nocturnal ones by day, wake of what is loud and are surprised by a heir who
## sneaks; a pack keeps by its strongest, hunts with it, scatters without it, and its leader is named in the fight; a town's guards keep what is
## theirs; nothing is saved and none of the family's dice are drawn; and both views draw it.
## Run: godot --headless --path . -s res://tests/test_game_beast_life.gd
extends SceneTree

const GraphicsSettings := preload("res://ui/play/graphics_settings.gd")
const GameApp := preload("res://ui/play/game_app.gd")

var fails := 0
var checks := 0
var _flat := Vector2i.ZERO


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
	test_others_untouched()
	test_brawl()
	test_odds()
	test_prey()
	test_finds()
	test_heir_walks_in()
	test_hours()
	test_waking()
	test_surprise()
	test_pack()
	test_scatter()
	test_lead_name()
	test_spawned()
	test_guards()
	test_not_saved()
	for view in ["25d", "top"]:
		await test_screen(view)
	print("beast life tests: %d checks, %d failures" % [checks, fails])
	quit(1 if fails > 0 else 0)


func _fresh(hour: float = 12.0) -> GameDynasty:
	var d := GameDynasty.new_game(77, "Tess", "warrior", "faetouched", "human")
	d.pending_event = {}
	d.heir.level = 10
	d.world.weather_id = "clear"
	_hour(d, hour)
	return d


func _hour(d: GameDynasty, hour: float) -> void:
	var day := float(GameDay.data()["settings"]["day_seconds"])
	d.world_seconds = day * 3.0
	d.world_seconds += day * fposmod(hour - GameDay.hour(d), 24.0) / 24.0


## Open level ground, 12 tiles every way: nothing on it hides or stops anybody.
func _open(d: GameDynasty) -> Vector2i:
	if _flat != Vector2i.ZERO:
		return _flat
	for area in ["greenvale", "brinehaven", "frostreach", "mirefen"]:
		var a := GameWorldGen.anchor(area)
		for r in range(30, 240, 6):
			for ang in 24:
				var at := Vector2i(int(a["x"]) + int(cos(ang / 24.0 * TAU) * r), int(a["z"]) + int(sin(ang / 24.0 * TAU) * r))
				if _flat == Vector2i.ZERO and _bare(d, at):
					_flat = at
	ok(_flat != Vector2i.ZERO, "there is open ground to test on")
	return _flat


func _bare(d: GameDynasty, at: Vector2i) -> bool:
	var h := float(GameWorldGen.tile(d, at.x, at.y)["height"])
	for z in range(-12, 13):
		for x in range(-12, 13):
			var g := GameWorldGen.tile(d, at.x + x, at.y + z)
			if g["water"] or absf(float(g["height"]) - h) > 1.0 or str((g["node"] as Dictionary).get("kind", "")) in GameSneak.data()["sight"]["cover"] or GameReach.tile_stops(at.x + x, at.y + z, "sight", true) or GameSandbox.in_town(at.x + x, at.y + z):
				return false
	return true


func _start(d: GameDynasty) -> GameSandbox:
	var sb := GameSandbox.start(d)
	sb.companions = []
	sb.creatures = []
	sb.rest_until = INF
	sb.heir = _open(d)
	return sb


func _put(sb: GameSandbox, id: String, off: Vector2, level: int = 10, sleeper: bool = false) -> int:
	var a := GameBehaviour.new_agent(sb.next_uid, id, float(sb.heir.x) + 0.5 + off.x, float(sb.heir.y) + 0.5 + off.y)
	sb.next_uid += 1
	a["level"] = level
	GameBeastLife.born(sb, a)
	a["sleeper"] = sleeper
	sb.creatures.append(a)
	return int(a["uid"])


func _of(sb: GameSandbox, uid: int) -> Dictionary:
	for a in sb.creatures:
		if int(a["uid"]) == uid:
			return a
	return {}


func _view(sb: GameSandbox, seen: bool) -> Dictionary:
	var v := GameWeatherFx.apply(sb.d, GameBehaviour.world_view(sb.d, [{"x": sb.heir_point().x, "z": sb.heir_point().y}] if seen else [], GameDay.is_night(sb.d)))
	v["notice"] = GameSneak.view(sb)
	return v


## Ticks of the creatures alone (`seen`: the heir is there to be seen).
func _ticks(sb: GameSandbox, n: int, seen: bool = false) -> void:
	for i in n:
		sb.tick += 1
		sb.creatures = GameBeastLife.step(sb, _view(sb, seen))


## Two who would go for each other (a pair in a few leaves the other be), the heir out of it.
func _pair(sb: GameSandbox, a: String, b: String, off: Vector2 = Vector2(4, 0), la: int = 10, lb: int = 10) -> Array:
	for i in 12:
		sb.creatures = []
		var x := _put(sb, a, off, la)
		var y := _put(sb, b, off + Vector2(3, 0), lb)
		_ticks(sb, int(GameBeastLife.data()["feuds"]["look_ticks"]))
		if str(_of(sb, x)["mode"]) == "brawl":
			return [x, y]
	ok(false, "a %s and a %s go for each other" % [a, b])
	return []


func test_data() -> void:
	ok(GameBeastLife.validate().is_empty(), "the data is valid: %s" % str(GameBeastLife.validate()))
	for bad in [["feuds", "chance", 2.0], ["feuds", "look_ticks", 0], ["feuds", "groups", {"wolf": ["goblin"]}], ["feuds", "groups", {"dogs": ["nobody"]}], ["feuds", "pairs", [{"a": "wolf", "b": "wolf", "how": "rivals", "about": "x"}]],
			["feuds", "pairs", [{"a": "wolf", "b": "sheep", "how": "hunts", "about": "x"}]], ["feuds", "pairs", [{"a": "stoneback", "b": "wolf", "how": "hunts", "about": "x"}]],
			["feuds", "pairs", [{"a": "wolf", "b": "goblin", "how": "rivals", "about": "x"}, {"a": "goblin", "b": "wolf", "how": "hunts", "about": "x"}]], ["feuds", "pairs", [{"a": "wolf", "b": "goblin", "how": "kisses", "about": "x"}]],
			["brawl", "finds_a_day", 50], ["brawl", "rest_seconds", 1], ["brawl", "hp_floor", 0], ["brawl", "odds_least", 0.5], ["brawl", "fearless", ["nothing"]], ["sleep", "near", 1.0], ["sleep", "never", ["nobody"]], ["pack", "keep", 40.0],
			["look", "sleep", [1]], ["look", "leader_scale", 0.5], ["text", "met", "They fight."], ["text", "asleep", ""]]:
		var dat: Dictionary = GameBeastLife.data().duplicate(true)
		dat[bad[0]][bad[1]] = bad[2]
		ok(not GameBeastLife.errors(dat).is_empty(), "%s.%s = %s is refused" % bad)
	ok(not GameBeastLife.errors({}).is_empty(), "an empty file is refused")
	for m in ["sleep", "brawl"]:
		ok(m in GameBehaviour.MODES, "%s is a mode a creature can be in" % m)
	ok(GameBeastLife.feud("wolf", "goblin") == "rivals" and GameBeastLife.feud("goblin", "wolf") == "rivals", "wolves and goblins are rivals")
	ok(GameBeastLife.feud("wolf", "moss_stag") == "hunts" and GameBeastLife.feud("moss_stag", "wolf") == "hunted", "a wolf hunts a stag, not the other way about")
	ok(GameBeastLife.feud("skeleton", "bandit") == "rivals" and GameBeastLife.feud("wolf", "wolf") == "" and GameBeastLife.feud("wolf", "slime") == "", "the dead go for the living; kin and strangers leave each other be")
	for k in [["goblin", "night"], ["wolf", "day"], ["skeleton", ""], ["ghoul", ""], ["stone_golem", ""], ["sea_serpent", ""], ["reef_crab", ""], ["grimfang", ""]]:
		ok(str(GameBeastLife.kind(k[0])["sleeps"]) == k[1], "%s sleeps by '%s'" % k)


## Creatures not born to it (a test's, a quest's, the first foe) are stepped as they were, tick for tick.
func test_others_untouched() -> void:
	var d := _fresh(0.5)
	var sb := _start(d)
	for k in [["wolf", Vector2(7, 0)], ["goblin", Vector2(9, 1)], ["wolf", Vector2(-6, 5)], ["ogre", Vector2(0, 11)]]:
		var a := GameBehaviour.new_agent(sb.next_uid, k[0], sb.heir_point().x + k[1].x, sb.heir_point().y + k[1].y)
		a["level"] = 9
		sb.next_uid += 1
		sb.creatures.append(a)
	var plain: Array = sb.creatures.duplicate(true)
	var same := true
	for i in 40:
		sb.tick += 1
		plain = GameBehaviour.step_all(plain, _view(sb, true), d.seed_value, sb.tick)
		sb.creatures = GameBeastLife.step(sb, _view(sb, true))
		same = same and str(plain) == str(sb.creatures)
	ok(same, "a creature that was not born to it steps as step_all has it")
	ok(GameBeastLife.marks(sb).is_empty(), "and has no mark")


func test_brawl() -> void:
	var d := _fresh()
	var sb := _start(d)
	var xp := d.heir.xp
	var gold := d.heir.gold
	var dice := d.rng.state
	var ended := {"ran": 0, "fell": 0, "apart": 0}
	for i in 10:
		var two := _pair(sb, "ogre", "harpy")
		if two.is_empty():
			return
		var near := false
		var hits := false
		var ticks := 0
		sb.log.clear()
		while ticks < 300 and sb.creatures.any(func(a): return str(a["mode"]) == "brawl"):
			_ticks(sb, 1)
			ticks += 1
			if sb.creatures.size() == 2:
				near = near or Vector2(sb.creatures[0]["x"], sb.creatures[0]["z"]).distance_to(Vector2(sb.creatures[1]["x"], sb.creatures[1]["z"])) <= 1.5
			hits = hits or GameBeastLife.marks(sb).any(func(m): return int(m["struck"]) == 0)
		ok(near and hits, "they come to blows")
		ok(ticks >= 8 and ticks <= 240, "over some time, not at once (%d ticks)" % ticks)
		var how := "fell" if sb.creatures.size() < 2 else ("ran" if sb.creatures.any(func(a): return a.has("shaken")) else "apart")
		ended[how] += 1
		if how == "ran":
			var r: Dictionary = sb.creatures.filter(func(a): return a.has("shaken"))[0]
			ok(float(r["hp"]) < 0.36 and str(r["mode"]) == "flee", "the one that runs is badly hurt")
		ok(sb.creatures.any(func(a): return not a.has("shaken") and sb.tick < int(a.get("peace", 0))), "and the other leaves everyone be for a while")
	ok(ended["ran"] > 0 and ended["fell"] > 0 and ended["apart"] == 0, "sometimes one runs, sometimes it falls: %s" % str(ended))
	ok(d.heir.xp == xp and d.heir.gold == gold and d.heir.kills.is_empty(), "the heir gets no xp, no gold and no kill for it")
	ok(d.rng.state == dice, "and none of the family's dice are drawn")
	# what is hurt mends in time
	sb.creatures = []
	var u := _put(sb, "ogre", Vector2(5, 0))
	_of(sb, u)["hp"] = 0.4
	_ticks(sb, 200)
	ok(float(_of(sb, u)["hp"]) > 0.6, "one left in peace mends")


func test_odds() -> void:
	var d := _fresh()
	var sb := _start(d)
	var won := {"even": 0, "strong": 0}
	for k in [["even", 10], ["strong", 20]]:
		for i in 24:
			var two := _pair(sb, "bandit", "goblin", Vector2(4, 0), k[1], 10)
			if two.is_empty():
				return
			for t in 300:
				_ticks(sb, 1)
				if not sb.creatures.any(func(a): return str(a["mode"]) == "brawl"):
					break
			var a := _of(sb, two[0])
			if not a.is_empty() and not a.has("shaken"):
				won[k[0]] += 1
	ok(won["even"] >= 5 and won["even"] <= 19, "between equals either may win (%d of 24)" % won["even"])
	ok(won["strong"] >= 21, "twice the level wins nearly always (%d of 24)" % won["strong"])


func test_prey() -> void:
	var d := _fresh(0.5)
	var sb := _start(d)
	var two := _pair(sb, "wolf", "moss_stag", Vector2(-3, 0))
	if two.is_empty():
		return
	var hurt := false
	var from := _of(sb, two[1]).duplicate()
	for t in 200:
		_ticks(sb, 1)
		if not _of(sb, two[0]).is_empty():
			hurt = hurt or float(_of(sb, two[0])["hp"]) < 1.0
		if not sb.creatures.any(func(a): return str(a["mode"]) == "brawl"):
			break
	ok(not hurt, "prey that runs strikes nobody")
	var stag := _of(sb, two[1])
	ok(stag.is_empty() or Vector2(stag["x"], stag["z"]).distance_to(Vector2(from["x"], from["z"])) > 3.0, "it has run")
	ok(not sb.creatures.any(func(a): return str(a["mode"]) == "brawl"), "and the hunt has an end")


## A heir who stands by and lets them kill each other all day has two small things for it, and nothing new comes at once.
func test_finds() -> void:
	var d := _fresh()
	var sb := _start(d)
	var fell := 0
	for i in 60:
		sb.creatures = []
		sb.rest_until = 0.0
		var a := _put(sb, "ogre", Vector2(4, 0), 30)
		var b := _put(sb, "goblin", Vector2(4.8, 0), 1)
		_of(sb, b)["hp"] = 0.05
		_of(sb, b)["nerve"] = true
		for x in [[a, b], [b, a]]:
			_of(sb, x[0]).merge({"mode": "brawl", "foe": x[1], "out": 0, "on": 0}, true)
		_ticks(sb, 24)
		if _of(sb, b).is_empty():
			fell += 1
			ok(sb.rest_until >= d.world_seconds + 30.0, "nothing new comes for a while")
	ok(fell > 20, "many fell (%d)" % fell)
	ok(d.drops.size() == int(GameBeastLife.data()["brawl"]["finds_a_day"]), "and left %d things in a day" % d.drops.size())
	for p in d.drops:
		ok(str(p["kind"]) == "material" and (p["mats"] as Dictionary).values() == [1], "one piece of a common thing: %s" % str(p))
	ok(GameDrops.load_list(JSON.parse_string(JSON.stringify(d.drops))).size() == d.drops.size(), "it lies there like any other loot, saved with it")
	ok(sb.creatures.all(func(a): return not a.is_empty()), "the dead are gone")


func test_heir_walks_in() -> void:
	var d := _fresh()
	var sb := _start(d)
	# notices late: at 6 tiles an ogre at peace sees the heir, one in a brawl does not
	var u := _put(sb, "ogre", Vector2(6, 0))
	_ticks(sb, 2, true)
	ok(str(_of(sb, u)["mode"]) in GameBehaviour.HUNTS, "an ogre at peace notices the heir from six tiles")
	var two := _pair(sb, "ogre", "harpy", Vector2(6, 0))
	if two.is_empty():
		return
	_ticks(sb, 3, true)
	ok(str(_of(sb, two[0])["mode"]) == "brawl" and GameSneak.unaware(sb, _of(sb, two[0])), "one in a brawl does not")
	sb.creatures = sb.creatures.filter(func(a): return int(a["uid"]) == two[0]) + sb.creatures.filter(func(a): return int(a["uid"]) == two[1])
	_of(sb, two[0])["x"] = sb.heir_point().x + 2.0
	_ticks(sb, 1, true)
	ok(str(_of(sb, two[0])["mode"]) in GameBehaviour.HUNTS and str(_of(sb, two[1])["mode"]) != "brawl", "until they are near: then the brawl is over and it is after them")
	# the real fight, whole and hurt
	var full := {}
	for hp in [1.0, 0.7, 0.1]:
		var d2 := _fresh()
		var s2 := _start(d2)
		var x := _put(s2, "ogre", Vector2(1.2, 0))
		_of(s2, x)["hp"] = hp
		ok(s2.begin_fight(0), "the fight begins")
		var foe: Dictionary = d2.battle.enemies[0]
		if hp == 1.0:
			full = foe.duplicate(true)
			ok(int(foe["hp"]) == int(foe["max_hp"]), "one unhurt starts whole")
			continue
		var share := maxf(hp, float(GameBeastLife.data()["brawl"]["hp_floor"]))
		ok(int(foe["max_hp"]) == int(full["max_hp"]) and absf(float(foe["hp"]) / float(foe["max_hp"]) - share) < 0.02, "one hurt to %.1f starts with %.2f of its health" % [hp, share])
		ok(int(foe["xp"]) <= ceili(float(full["xp"]) * share) and int(foe["gold"]) <= ceili(float(full["gold"]) * share), "and is worth that much less (%d of %d xp)" % [foe["xp"], full["xp"]])
		ok(float(foe["atk"]) == float(full["atk"]) and float(foe["def"]) == float(full["def"]), "but strikes as hard")


func test_hours() -> void:
	for t in [["goblin", 0.5, true], ["goblin", 12.0, false], ["wolf", 12.0, true], ["wolf", 0.5, false], ["skeleton", 12.0, false], ["skeleton", 0.5, false], ["stone_golem", 0.5, false]]:
		var sb := _start(_fresh(t[1]))
		var u := _put(sb, t[0], Vector2(8, 0), 10, true)
		var was := _of(sb, u).duplicate()
		_ticks(sb, 5)
		var a := _of(sb, u)
		ok((str(a["mode"]) == "sleep") == t[2], "a %s at %.1f: %s" % [t[0], t[1], a["mode"]])
		if t[2]:
			ok(a["x"] == was["x"] and a["z"] == was["z"], "it lies where it stood")
			ok(GameBeastLife.marks(sb).size() == 1 and GameBeastLife.marks(sb)[0]["sign"] == "sleep" and GameBeastLife.low(a) < 1.0, "with a mark over it, and low")
			ok(str(sb.name_at(float(a["x"]), float(a["z"])).get("doing", "")) == "asleep", "and its name says so")
			_hour(sb.d, 12.0 if t[1] < 6.0 else 0.5)
			_ticks(sb, 2)
			ok(str(_of(sb, u)["mode"]) != "sleep", "at its hour it wakes")
	var sb2 := _start(_fresh(0.5))
	var some := 0
	for i in 200:
		var a := {"home_x": float(i * 3), "home_z": 7.0}
		GameBeastLife.born(sb2, a)
		some += 1 if a["sleeper"] else 0
	ok(absf(some / 200.0 - float(GameBeastLife.data()["sleep"]["share"])) < 0.12, "a part of them keep awake (%d of 200 sleep)" % some)


func test_waking() -> void:
	# [what, how far off, the heir moves, runs, wakes]
	for t in [["stands", 3.5, 0, false, false], ["comes close", 2.0, 0, false, true], ["walks by", 5.0, 1, false, false], ["runs by", 5.0, 1, true, true], ["runs far off", 12.0, 1, true, false]]:
		var sb := _start(_fresh(0.5))
		var u := _put(sb, "goblin", Vector2(20, 0), 10, true)
		_ticks(sb, 3, true)
		_of(sb, u)["x"] = sb.heir_point().x
		_of(sb, u)["z"] = sb.heir_point().y + float(t[1])
		sb.heir += Vector2i(0, int(t[2])) * 0 + Vector2i(int(t[2]), 0)
		sb.hurry = t[3]
		_ticks(sb, 1, true)
		ok((str(_of(sb, u)["mode"]) != "sleep") == t[4], "a heir who %s at %.1f tiles: %s" % [t[0], t[1], _of(sb, u)["mode"]])
	var s2 := _start(_fresh(0.5))
	s2.sneaking = true
	var v := _put(s2, "goblin", Vector2(1.3, 0), 10, true)
	_ticks(s2, 20, true)
	ok(str(_of(s2, v)["mode"]) == "sleep", "one who sneaks can stand beside it")
	# a fight, a brawl, and riding
	var s3 := _start(_fresh(0.5))
	var w := _put(s3, "goblin", Vector2(8, 0), 10, true)
	_ticks(s3, 2)
	GameBeastLife.after_fight(s3)
	_ticks(s3, 1)
	ok(str(_of(s3, w)["mode"]) != "sleep", "a fight near by wakes it")
	_ticks(s3, 40)
	ok(str(_of(s3, w)["mode"]) != "sleep", "and it stays up a while")
	_ticks(s3, int(GameBeastLife.data()["sleep"]["awake_ticks"]))
	ok(str(_of(s3, w)["mode"]) == "sleep", "then lies down again")
	var s4 := _start(_fresh(0.5))
	var x := _put(s4, "bandit", Vector2(5, 3), 10, true)
	_ticks(s4, 2)
	var asleep := str(_of(s4, x)["mode"]) == "sleep"
	var a := _put(s4, "skeleton", Vector2(4, -1))
	_of(s4, a).merge({"mode": "brawl", "hit": s4.tick, "peace": 1 << 30}, true)
	var c := {"sb": s4, "night": true, "view": _view(s4, false), "shut": false, "by": {}, "fallen": {}, "guarded": {}}
	c["noises"] = GameBeastLife._noises(c)
	ok(asleep and GameBeastLife._stirs(c, _of(s4, x)), "so does a brawl")


func test_surprise() -> void:
	for sneaks in [true, false]:
		var d := _fresh(0.5)
		var sb := _start(d)
		var u := _put(sb, "goblin", Vector2(1.2, 0), 10, true)
		sb.sneaking = true
		_ticks(sb, 2, true)
		sb.sneaking = sneaks
		ok(GameSneak.unaware(sb, _of(sb, u)) == sneaks, "asleep, it has no idea of a heir who sneaks")
		if not sneaks:
			_ticks(sb, 1, true)
		var r := sb.attack({"kind": "creature", "name": "Goblin", "id": "goblin", "uid": u})
		ok(bool(r["fight"]) and d.battle.has_status(GameBattle.enemy_ref(0), "vulnerable") == sneaks, "set on asleep it is off its guard: %s" % sneaks)
	var s2 := _start(_fresh(0.5))
	s2.sneaking = true
	_put(s2, "goblin", Vector2(5, 0), 10, true)
	_ticks(s2, 2, true)
	ok(GameSneak.rings(s2).size() == 1 and float(GameSneak.rings(s2)[0]["front"]) < 1.5, "its ring is a small one")


func test_pack() -> void:
	var d := _fresh(0.5)
	var sb := _start(d)
	var us := [_put(sb, "wolf", Vector2(8, 0), 9), _put(sb, "wolf", Vector2(10, 6), 14), _put(sb, "wolf", Vector2(3, 8), 11), _put(sb, "goblin", Vector2(-10, -8), 40)]
	_of(sb, us[3])["peace"] = 1 << 30
	for u in us:
		_of(sb, u)["peace"] = 1 << 30
	_ticks(sb, 4)
	ok(bool(_of(sb, us[1]).get("leader", false)), "the strongest leads")
	ok(int(_of(sb, us[0]).get("led", -1)) == us[1] and int(_of(sb, us[2]).get("led", -1)) == us[1] and not _of(sb, us[3]).has("led"), "the others of its kind follow it, and no goblin does")
	ok(GameBeastLife.size_of(_of(sb, us[1])) > 1.0 and GameBeastLife.marks(sb).filter(func(m): return m["sign"] == "leader").size() == 1, "it is drawn larger, under a crest")
	var far := 0.0
	var moved := 0.0
	var was := _of(sb, us[1]).duplicate()
	for t in 240:
		_ticks(sb, 1)
		var l := _of(sb, us[1])
		moved = maxf(moved, Vector2(l["x"], l["z"]).distance_to(Vector2(was["x"], was["z"])))
		if t > 40:
			for u in [us[0], us[2]]:
				far = maxf(far, Vector2(_of(sb, u)["x"], _of(sb, u)["z"]).distance_to(Vector2(l["x"], l["z"])))
	ok(moved > 3.0 and far < 8.0, "the pack goes where it goes (it went %.1f, they were at most %.1f off)" % [moved, far])
	# it attacks when the leader does: one too far off to have been told
	var lead := {"x": 0.0, "z": 0.0, "keep": 4.0, "hunt": {"x": 0.0, "z": 0.0}}
	var v := {"targets": [], "night": false}
	var one := GameBehaviour.new_agent(5, "wolf", 11.5, 0.0)
	ok(str(GameBehaviour.step_all([one], v, 1, 1)[0]["mode"]) != "chase", "a wolf that sees nobody chases nobody")
	v["lead"] = {5: lead}
	ok(str(GameBehaviour.step_all([one], v, 1, 1)[0]["mode"]) == "chase", "but hunts what its leader hunts")
	# asleep, the pack wakes when its leader hunts
	var s2 := _start(_fresh(12.0))
	var p := [_put(s2, "wolf", Vector2(5, 0), 12), _put(s2, "wolf", Vector2(11, 0), 8)]
	_of(s2, p[0])["sleeper"] = true
	_ticks(s2, 4)
	ok(s2.creatures.all(func(a): return str(a["mode"]) == "sleep"), "a pack sleeps when its leader does")
	_of(s2, p[0]).merge({"mode": "chase", "target": {"x": s2.heir_point().x, "z": s2.heir_point().y}}, true)
	_ticks(s2, 1, true)
	ok(s2.creatures.all(func(a): return str(a["mode"]) != "sleep"), "and is up when it hunts")


func test_scatter() -> void:
	for how in ["victory", "fled", "runs"]:
		var d := _fresh(0.5)
		var sb := _start(d)
		var a := _put(sb, "wolf", Vector2(1.2, 0), 14)
		var b := _put(sb, "wolf", Vector2(6, 0), 8)
		_ticks(sb, 4)
		ok(int(_of(sb, b).get("led", -1)) == a, "a pack of two")
		if how == "runs":
			_of(sb, a)["mode"] = "flee"
			_of(sb, a)["target"] = {"x": sb.heir_point().x, "z": sb.heir_point().y}
		else:
			_of(sb, b)["mode"] = "idle"
			ok(sb.begin_fight(sb.creatures.find(_of(sb, a))) and d.battle.enemies.size() == 1, "the leader alone is met")
			d.battle = null
			d.last_result = how
			d.sandbox_escape = {}
			sb.after_fight()
		_of(sb, b)["x"] = sb.heir_point().x + 6.0
		_ticks(sb, 1, true)
		var left := _of(sb, b)
		if how == "fled":
			ok(not left.has("shaken"), "a heir who fled has beaten nobody: the pack stands")
			continue
		ok(left.has("shaken") and str(left["mode"]) == "flee", "%s: the rest lose heart" % how)
		var hunted := false
		for t in 60:
			_ticks(sb, 1, true)
			hunted = hunted or str(_of(sb, b)["mode"]) in GameBehaviour.HUNTS
		var off := Vector2(_of(sb, b)["x"], _of(sb, b)["z"]).distance_to(sb.heir_point())
		ok(not hunted and off >= 8.0, "%s: they run and set on nobody (%.1f tiles off)" % [how, off])
		_ticks(sb, int(GameBeastLife.data()["pack"]["lost_ticks"]))
		ok(not _of(sb, b).has("shaken"), "%s: for a while" % how)


func test_lead_name() -> void:
	var plain := {}
	var names: Array = []
	for led in [false, true]:
		var d := _fresh(0.5)
		var sb := _start(d)
		for k in [[Vector2(1.2, 0), 14], [Vector2(2.4, 0.5), 9]]:
			_put(sb, "wolf", k[0], k[1])
		if led:
			_ticks(sb, 4)
		for a in sb.creatures:
			a["mode"] = "chase"
			a["x"] = sb.heir_point().x + (1.2 if int(a["level"]) == 14 else 2.4)
			a["z"] = sb.heir_point().y
			if not led:
				a.erase("leader")
		ok(sb.begin_fight(0) and d.battle.enemies.size() == 2, "a fight with a pack")
		names = d.battle.enemies.map(func(e): return str(e["name"]))
		var nums: Array = d.battle.enemies.map(func(e): return [e["hp"], e["max_hp"], e["atk"], e["def"], e["agi"], e["xp"], e["gold"], e["level"]])
		if not led:
			plain = {"names": names, "nums": nums}
		else:
			ok(names[0] == "Lead " + str(plain["names"][0]) and names[1] == plain["names"][1], "its leader is called so: %s" % str(names))
			ok(nums == plain["nums"], "and nothing else of the fight is changed")


## What the ground brings lives like this; the walk over it makes packs, sleepers and brawls of itself.
func test_spawned() -> void:
	var d := _fresh(0.5)
	var sb := GameSandbox.start(d)
	sb.companions = []
	var g := GameWorldGen.anchor("whisperwood")
	sb.heir = Vector2i(int(g["x"]) + 40, int(g["z"]) + 30)
	sb.creatures = []
	var seen := {}
	for i in 60:
		sb.rest_until = 0.0
		sb.heir += Vector2i(1, 0)
		sb.refresh()
		for a in sb.creatures:
			seen[a["uid"]] = GameBeastLife.lives(a)
	ok(seen.size() > 5 and seen.values().all(func(l): return l), "all the ground brings are born to it (%d)" % seen.size())


func test_guards() -> void:
	var d := _fresh(0.5)
	var sb := _start(d)
	var u := _put(sb, "goblin", Vector2(6, 0), 10, true)
	_ticks(sb, 2)
	ok(str(_of(sb, u)["mode"]) == "sleep", "a goblin asleep")
	d.town_alarm = {"who": {}, "foes": {u: {"state": "seen"}}, "hurt": {}, "told": {}, "news": {}, "shouts": [], "bell": {}, "rung_at": -INF, "town": {}, "seen_at": -INF, "danger_at": -INF}
	_ticks(sb, 1)
	ok(str(_of(sb, u)["mode"]) != "sleep", "wakes when a town's guards come for it")
	_put(sb, "bandit", Vector2(8, 0))
	_ticks(sb, 12)
	ok(sb.creatures.all(func(a): return str(a["mode"]) != "brawl"), "and nobody else takes it from them")


func test_not_saved() -> void:
	var d := _fresh()
	var sb := _start(d)
	var before := JSON.stringify(d.to_dict())
	var dice := d.rng.state
	_pair(sb, "ogre", "harpy")
	_put(sb, "wolf", Vector2(8, 5), 10, true)
	_put(sb, "wolf", Vector2(8, 7), 12, true)
	_ticks(sb, 12)
	ok(sb.creatures.any(func(a): return str(a["mode"]) == "sleep") and sb.creatures.any(func(a): return a.has("led")), "all of it is going on")
	ok(JSON.stringify(d.to_dict()) == before, "nothing of it is saved")
	ok(d.rng.state == dice, "none of the family's dice are drawn")
	var looks := GameBeastLife.looks
	sb.creatures = []
	for i in 7:
		_put(sb, "wolf" if i % 2 == 0 else "goblin", Vector2(6 + i, -6 + 2 * i))
	for a in sb.creatures:
		a["peace"] = 1 << 30
	_ticks(sb, 40)
	ok(GameBeastLife.looks == looks, "a crowd at peace costs no looks")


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
	_hour(d, 0.5)
	app.show_sandbox()
	var scr: Node = app.current
	scr.set_process(false)
	var sb: GameSandbox = scr.sb
	sb.companions = []
	sb.rest_until = INF
	sb.heir = _open(d)
	sb.creatures = []
	_put(sb, "goblin", Vector2(3, 3), 10, true)
	_put(sb, "goblin", Vector2(4, 4), 12, true)
	_ticks(sb, 4)
	var x := _put(sb, "ogre", Vector2(-4, 0))
	var y := _put(sb, "harpy", Vector2(-5.2, 0))
	for k in [[x, y], [y, x]]:
		_of(sb, k[0]).merge({"mode": "brawl", "foe": k[1], "on": 0, "out": 0, "heading": 0.0 if k[0] == y else PI, "hit": sb.tick, "struck": sb.tick}, true)
	_put(sb, "wolf", Vector2(0, -4))
	GameBeastLife.lose_heart(sb, sb.creatures.back(), sb.heir_point(), 100)
	sb.beasts["fallen"] = [{"id": "slime", "x": sb.heir_point().x + 2.0, "z": sb.heir_point().y, "at": sb.tick}]
	scr._tick_wait = 100.0
	scr._warm_figures()
	scr._process(0.0)
	scr.overlay.queue_redraw()
	for _i in 3:
		await process_frame
	var signs := GameBeastLife.marks(sb).map(func(m): return m["sign"])
	for s in ["sleep", "leader", "brawl", "shaken", "fallen"]:
		ok(s in signs, "%s: a mark for %s" % [view, s])
	ok(GameBeastLife.stance(sb, _of(sb, x)).x < float(_of(sb, x)["x"]), "%s: one that strikes leans into it" % view)
	ok(not bool(scr._east.get("c%d" % x, true)) or view == "25d", "%s: and faces its foe" % view)
	Input.action_press("world_run")
	scr._process(0.01)
	Input.action_release("world_run")
	ok(sb.hurry, "%s: a heir who runs is heard" % view)
	app.queue_free()
	await process_frame
