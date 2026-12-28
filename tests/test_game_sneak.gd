## Sneaking and being noticed (data/world/sneak.json, core/game/game_sneak.gd, ui/play/sneak_art.gd): the data and what its check
## refuses; what stops a look (town walls, built walls, trees and rocks by number, high ground) and what one costs; a creature on open ground
## notices from the distance it always did, stands a moment, charges; one that loses its target searches where it last saw them and
## goes home; sneaking (slower, noticed from nearer: more so at night, in bad weather, among trees, from behind; ended by a run, a
## mount, a door, a fight); the surprise; a landmark's guards; nothing saved; and the screen's key, pad click, button and marks, in both views.
## Run: godot --headless --path . -s res://tests/test_game_sneak.gd
extends SceneTree

const GraphicsSettings := preload("res://ui/play/graphics_settings.gd")
const GameApp := preload("res://ui/play/game_app.gd")
const TOWN := "hearthmere"

var fails := 0
var checks := 0
var _flat := Vector2i.ZERO   # the middle of a piece of open, level ground (found once)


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
	test_look()
	test_walls()
	test_same_distance()
	test_alert()
	test_search()
	test_sneak_range()
	test_toggle()
	test_seen_while_sneaking()
	test_surprise()
	test_landmarks()
	test_not_saved()
	test_elsewhere()
	for view in ["25d", "top"]:
		await test_screen(view)
	print("sneak tests: %d checks, %d failures" % [checks, fails])
	quit(1 if fails > 0 else 0)


func _fresh(hour: float = 11.0) -> GameDynasty:
	var d := GameDynasty.new_game(77, "Tess", "warrior", "faetouched", "human")
	d.pending_event = {}
	d.heir.level = 10
	d.world.weather_id = "clear"
	var day := float(GameDay.data()["settings"]["day_seconds"])
	d.world_seconds = day * 3.0
	d.world_seconds += day * fposmod(hour - GameDay.hour(d), 24.0) / 24.0
	return d


## Open level ground, 12 tiles every way from its middle: nothing on it hides anybody.
func _open(d: GameDynasty) -> Vector2i:
	if _flat != Vector2i.ZERO:
		return _flat
	for area in ["greenvale", "brinehaven", "frostreach", "mirefen"]:
		var a := GameWorldGen.anchor(area)
		for r in range(30, 240, 6):
			for ang in 24:
				var at := Vector2i(int(a["x"]) + int(cos(ang / 24.0 * TAU) * r), int(a["z"]) + int(sin(ang / 24.0 * TAU) * r))
				if _bare(d, at):
					_flat = at
					return at
	return Vector2i.ZERO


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


func _put(sb: GameSandbox, id: String, off: Vector2, heading: float = PI, mode: String = "idle") -> Dictionary:
	var a := GameBehaviour.new_agent(9000 + sb.creatures.size(), id, float(sb.heir.x) + 0.5 + off.x, float(sb.heir.y) + 0.5 + off.y)
	a["level"] = 1
	a["mode"] = mode
	a["heading"] = heading
	sb.creatures.append(a)
	return a


## One step of the creatures alone, the heir standing: the agent as it is after it.
func _look(sb: GameSandbox) -> Dictionary:
	var v := GameWeatherFx.apply(sb.d, GameBehaviour.world_view(sb.d, [{"x": sb.heir_point().x, "z": sb.heir_point().y}], GameDay.is_night(sb.d)))
	v["notice"] = GameSneak.view(sb)
	return GameBehaviour.step_all(sb.creatures, v, sb.d.seed_value, 1)[0]


func _wall(d: GameDynasty, x: int, z: int) -> void:
	d.built["%d,%d,%d" % [x, GameBuild.SURFACE, z]] = str(GameWalls.BUILT_STOPS[0])


func test_data() -> void:
	ok(GameSneak.validate().is_empty(), "the data is valid: %s" % str(GameSneak.validate()))
	for bad in [["sight", "step", 2.0], ["sight", "cover", ["flower_nobody_knows"]], ["notice", "look_ticks", 0], ["sneak", "notice", 1.5], ["sneak", "pace", 0.5],
			["sneak", "touch_tiles", 9.0], ["surprise", "status", {"id": "nothing", "turns": 1, "potency": 1}], ["look", "alert", [1]], ["text", "seen_by", "Seen!"], ["text", "button_on", ""]]:
		var dat: Dictionary = GameSneak.data().duplicate(true)
		dat[bad[0]][bad[1]] = bad[2]
		ok(not GameSneak.errors(dat).is_empty(), "%s.%s = %s is refused" % bad)
	ok(not GameSneak.errors({}).is_empty(), "an empty file is refused")
	for m in ["alert", "search"]:
		ok(m in GameBehaviour.MODES, "%s is a mode a creature can be in" % m)


func test_look() -> void:
	var d := _fresh()
	var at := _open(d)
	ok(at != Vector2i.ZERO, "there is open ground to test on")
	var a := Vector2(at) + Vector2(0.5, 0.5)
	for off in [Vector2(9, 0), Vector2(-7, 5), Vector2(0, -8), Vector2(3, 9)]:
		ok(GameSneak.clear(d, a, a + off, false) and GameSneak.clear(d, a + off, a, false), "over open ground nothing hides them (%s)" % str(off))
	# built walls
	for z in range(-2, 3):
		_wall(d, at.x + 4, at.y + z)
	ok(not GameSneak.clear(d, a, a + Vector2(8, 0), false) and not GameSneak.clear(d, a + Vector2(8, 0), a, false), "the family's wall hides them, both ways")
	ok(GameSneak.clear(d, a, a + Vector2(-8, 0), false), "but only behind it")
	ok(GameSneak.clear(d, a, a + Vector2(3, 0), false), "and not from one on this side")
	d.built.clear()
	_wall(d, at.x + 1, at.y)
	_wall(d, at.x, at.y + 1)
	ok(not GameSneak.clear(d, a, a + Vector2(4, 4), false), "no look goes between two walls that meet at a corner")
	d.built.clear()
	# trees and rocks, high ground: every kind of answer comes up in the wilds, and the same both when it is asked again
	var kept := {}   # (what is remembered of the tiles changes no answer)
	var felled := false
	var stopped := 0
	var through := 0
	var one_ok := 0
	var g := GameWorldGen.anchor("whisperwood")
	for i in 400:
		var p := Vector2(float(g["x"]) + float(i % 20) * 5.0 - 50.0 + 0.5, float(g["z"]) + floorf(float(i) / 20.0) * 5.0 - 50.0 + 0.5)
		var q := p + Vector2(6, 0)
		var trees := 0
		var flat := true
		var h := float(GameWorldGen.height_at(d.seed_value, floori(p.x), floori(p.y)))
		for x in range(1, 7):
			var t := GameWorldGen.tile(d, floori(p.x) + x, floori(p.y))
			if absf(float(t["height"]) - h) > 1.0 or GameReach.tile_stops(floori(p.x) + x, floori(p.y), "sight", false):
				flat = false
			if x < 6 and str((t["node"] as Dictionary).get("kind", "")) in GameSneak.data()["sight"]["cover"] and not GameWoods.is_down(d, floori(p.x) + x, floori(p.y)):
				trees += 1
		if not flat:
			continue
		var c := GameSneak.clear(d, p, q, false)
		ok(GameSneak.clear(d, p, q, false, kept) == c and GameSneak.clear(d, p, q, false, kept) == c, "asked with the tiles remembered, the answer is the same")
		if trees == 2 and not felled:   # one of the two is felled: the look goes through, remembered or not
			felled = true
			for x in range(1, 6):
				if str((GameWorldGen.tile(d, floori(p.x) + x, floori(p.y))["node"] as Dictionary).get("kind", "")) in ["oak_tree", "yew_tree"]:
					d.felled[GameWoods.key(floori(p.x) + x, floori(p.y))] = float(d.world.year)
					break
			ok(GameSneak.clear(d, p, q, false, kept) and GameSneak.clear(d, p, q, false), "a felled tree hides nobody any more")
			d.felled.clear()
		if trees >= int(GameSneak.data()["sight"]["cover_tiles"]):
			stopped += 1
			ok(not c, "%d trees between them hide the heir" % trees)
		else:
			through += 1
			one_ok += 1 if trees == 1 else 0
			ok(c, "%d trees do not" % trees)
	ok(felled, "two trees stood in a row to fell one of")
	ok(stopped > 0 and through > 0 and one_ok > 0, "the wood has all of these (%d hidden, %d not, %d past one tree)" % [stopped, through, one_ok])
	var hill := false
	for i in 4000:
		var p := Vector2(float(g["x"]) + float(i % 80) * 4.0 - 160.5, float(g["z"]) + floorf(float(i) / 80.0) * 4.0 - 100.5)
		var top := maxf(float(GameWorldGen.height_at(d.seed_value, floori(p.x), floori(p.y))), float(GameWorldGen.height_at(d.seed_value, floori(p.x) + 8, floori(p.y))))
		if float(GameWorldGen.tile(d, floori(p.x) + 4, floori(p.y))["height"]) > top + 2.0:
			hill = true
			ok(not GameSneak.clear(d, p, p + Vector2(8, 0), false), "a rise between them hides the heir")
			break
	ok(hill, "there is a rise in the wilds to look over")


func test_walls() -> void:
	var d := _fresh()
	var g: Dictionary = GameWalls.gates(TOWN)[0]
	var c := Vector2(g["centre"] as Vector2i) + Vector2(0.5, 0.5)
	var dir := Vector2(g["dir"] as Vector2i)
	var side := Vector2(-dir.y, dir.x)
	var hidden := 0
	for k in range(4, 9):
		var wall := c + side * float(k)   # (the wall may slant away from its gate: the look is across where it stands in this column)
		for off in range(-12, 13):
			var at := c + side * float(k) + dir * float(off)
			if GameWalls.blocks(floori(at.x), floori(at.y)):
				wall = at
				break
		var a := wall + dir * 5.0
		hidden += 1 if not GameSneak.clear(d, a, a - dir * 9.0, false) else 0
	ok(hidden >= 3, "a town's wall hides the heir (%d of 5 looks beside the gate)" % hidden)


func test_same_distance() -> void:
	for id in ["wolf", "goblin", "ogre"]:
		for hour in [11.0, 0.0]:
			var d := _fresh(hour)
			var sb := _start(d)
			var reach := GameBehaviour.sight_now(id, GameDay.is_night(d)) * GameDay.sight_mult(d)
			for far in [reach - 0.2, reach + 0.2]:
				for heading in [0.0, PI]:
					sb.creatures.clear()
					_put(sb, id, Vector2(far, 0), heading)
					ok((str(_look(sb)["mode"]) in GameBehaviour.HUNTS) == (far < reach), "%s at %.1f of %.1f tiles, %s: as it always did" % [id, far, reach, "looking away" if heading == 0.0 else "facing"])


func test_alert() -> void:
	var d := _fresh()
	var sb := _start(d)
	var a := _put(sb, "ogre", Vector2(5.0, 0))
	var at := Vector2(float(a["x"]), float(a["z"]))
	var wait := int(GameSneak.data()["notice"]["alert_ticks"])
	for i in wait:
		sb.step(1)
		a = sb.creatures[0]
		ok(str(a["mode"]) == "alert" and Vector2(float(a["x"]), float(a["z"])) == at, "tick %d: it stands, alert" % (i + 1))
		ok(GameSneak.marks(sb).size() == 1 and str(GameSneak.marks(sb)[0]["sign"]) == "!" and GameSneak.state(sb) == "seen", "under a !, and the heir is seen")
	sb.step(1)
	a = sb.creatures[0]
	ok(str(a["mode"]) == "chase" and Vector2(float(a["x"]), float(a["z"])).distance_to(at) > 0.1, "then it charges")
	for i in 60:
		if d.battle != null:
			break
		sb.step(1)
	ok(d.battle != null, "and the fight comes as it always did")
	# close by, there is no pause
	var d2 := _fresh()
	var s2 := _start(d2)
	_put(s2, "ogre", Vector2(2.2, 0))
	ok(str(_look(s2)["mode"]) == "chase", "one close by does not wait")
	# behind a wall it does not notice
	var d3 := _fresh()
	var s3 := _start(d3)
	for z in range(-6, 7):
		_wall(d3, s3.heir.x + 2, s3.heir.y + z)
	_put(s3, "ogre", Vector2(5, 0))
	ok(str(_look(s3)["mode"]) not in GameBehaviour.HUNTS and GameSneak.state(s3) == "unseen", "behind a wall it notices nothing")


func test_search() -> void:
	var d := _fresh()
	var sb := _start(d)
	_put(sb, "ogre", Vector2(5.0, 0), PI, "chase")
	sb.creatures[0]["last"] = {"x": sb.heir_point().x, "z": sb.heir_point().y}
	var old := sb.heir_point()
	for z in range(-6, 7):   # a wall between them, all at once
		_wall(d, sb.heir.x - 2, sb.heir.y + z)
	sb.heir += Vector2i(-4, 0)
	var modes: Array = []
	var seen_q := false
	var nearest := INF
	for i in 160:
		sb.step(1)
		if d.battle != null or sb.creatures.is_empty():
			break
		var a: Dictionary = sb.creatures[0]
		if modes.is_empty() or modes[-1] != str(a["mode"]):
			modes.append(str(a["mode"]))
		if str(a["mode"]) == "search":
			seen_q = seen_q or (GameSneak.marks(sb).size() == 1 and str(GameSneak.marks(sb)[0]["sign"]) == "?" and GameSneak.state(sb) == "sought")
			nearest = minf(nearest, old.distance_to(Vector2(float(a["x"]), float(a["z"]))))
	ok(d.battle == null and modes.size() >= 3 and modes[0] == "chase" and modes[1] == "search", "it comes on a moment, then searches (%s)" % str(modes))
	ok(seen_q, "under a ?, and the heir is looked for")
	ok(nearest <= 1.6, "it goes to where it last saw them (within %.1f tiles)" % nearest)
	ok(modes.size() >= 3 and modes[2] not in ["chase", "alert", "search"] and GameSneak.state(sb) == "unseen", "then goes back to its ways")
	# out in the open again it knows them at once
	var d2 := _fresh()
	var s2 := _start(d2)
	var b := _put(s2, "ogre", Vector2(5, 0), PI, "search")
	b["last"] = {"x": s2.heir_point().x, "z": s2.heir_point().y}
	b["go"] = 5
	b["look"] = 5
	ok(str(_look(s2)["mode"]) == "chase", "one that is looking for them charges as soon as it sees them")


func test_sneak_range() -> void:
	var d := _fresh()
	var sb := _start(d)
	ok(GameSneak.mult(sb) == 1.0 and GameSneak.scale(sb, 6.0) == 6.0, "without sneaking every distance is as it was")
	sb.sneaking = true
	var day := GameSneak.mult(sb)
	ok(day < 0.7, "sneaking, they are noticed from much nearer (%.2f)" % day)
	d.world.weather_id = "fog"
	var fog := GameSneak.mult(sb)
	ok(GameDay.sight_mult(d) < 1.0 and fog < day, "nearer still in fog (%.2f)" % fog)
	var n := _fresh(0.0)
	var sn := _start(n)
	sn.sneaking = true
	ok(GameSneak.mult(sn) < day, "and at night (%.2f)" % GameSneak.mult(sn))
	d.world.weather_id = "clear"
	var g := GameWorldGen.anchor("whisperwood")
	var least := 1.0
	for i in 200:
		sb.heir = Vector2i(int(g["x"]) + i % 20 - 10, int(g["z"]) + int(i / 20.0) - 5)
		least = minf(least, GameSneak.mult(sb))
	ok(least < day and least >= float(GameSneak.data()["sneak"]["least"]), "and among trees (%.2f), never under the least" % least)
	sb.heir = _open(d)
	var reach := GameBehaviour.sight_now("ogre", false)
	for t in [[reach * day - 0.3, PI, true], [reach * day + 0.3, PI, false], [reach * day - 0.3, 0.0, false]]:
		sb.creatures.clear()
		_put(sb, "ogre", Vector2(float(t[0]), 0), float(t[1]))
		ok((str(_look(sb)["mode"]) in GameBehaviour.HUNTS) == t[2], "at %.1f tiles, %s: %s" % [t[0], "facing" if t[1] == PI else "from behind", "noticed" if t[2] else "not noticed"])
		ok(GameSneak.unaware(sb, sb.creatures[0]) != t[2], "and `unaware` says the same")
	sb.creatures.clear()
	_put(sb, "ogre", Vector2(0.7, 0), 0.0)
	ok(str(_look(sb)["mode"]) in GameBehaviour.HUNTS, "one they bump into notices, whichever way it looks")
	var rings := GameSneak.rings(sb)
	ok(rings.size() == 1 and float(rings[0]["front"]) > float(rings[0]["back"]), "the ring is longer the way it looks")
	sb.sneaking = false
	ok(GameSneak.rings(sb).is_empty(), "and drawn only while they sneak")
	# a hunter is not shaken off by crouching in front of it
	sb.sneaking = true
	sb.creatures.clear()
	_put(sb, "ogre", Vector2(6.0, 0), PI, "chase")
	ok(str(_look(sb)["mode"]) == "chase", "one that hunts them already does not forget them for it")
	# the cost: a look is worked out again only when somebody has come to another tile
	var s3 := _start(_fresh())
	_put(s3, "ogre", Vector2(5, 0))
	for i in 20:
		_look(s3)
	ok(s3.sight_looks == 1, "a look is worked out once while neither moves (%d)" % s3.sight_looks)
	s3.creatures.clear()
	_put(s3, "ogre", Vector2(30, 0))
	_look(s3)
	ok(s3.sight_looks == 1, "and never for one too far to see")


func test_toggle() -> void:
	var d := _fresh()
	var sb := _start(d)
	var pace := sb.step_pace()
	var r := GameSneak.toggle(sb)
	ok(bool(r["ok"]) and sb.sneaking and str(r["text"]).contains("Tess"), "they sneak (%s)" % r["text"])
	ok(is_equal_approx(sb.step_pace(), pace * float(GameSneak.data()["sneak"]["pace"])), "a step takes longer")
	ok(GameSneak.shown(sb) == "Unseen" and GameSneak.note(sb) != "", "and the screen says they are unseen")
	ok(bool(GameSneak.toggle(sb)["ok"]) and not sb.sneaking and is_equal_approx(sb.step_pace(), pace), "and stand up again")
	ok(GameSneak.shown(sb) == "" and GameSneak.note(sb) == "" and GameSneak.ran(sb) == "", "then nothing is said of it")
	sb.sneaking = true
	ok(GameSneak.ran(sb) != "" and not sb.sneaking, "a run ends it, and says so")
	sb.space = "tavern"
	ok(not bool(GameSneak.toggle(sb)["ok"]) and not sb.sneaking, "not indoors")
	sb.space = "world"
	d.boat = {"kind": "cutter", "name": "Petrel", "aboard": true}
	ok(sb.aboard() and not bool(GameSneak.toggle(sb)["ok"]) and not sb.sneaking, "not aboard a boat")
	d.boat = {}
	sb.sneaking = true
	d.roster.append({"id": 991, "species": "horse", "name": "Dun", "stage": "adult", "mood": 90, "mounted": true})
	if not GameMount.mounted(d).is_empty():
		ok(GameSneak.why_not(sb) != "", "not in the saddle")
		sb.step(1)
		ok(not sb.sneaking, "and getting on a mount ends it")
	else:
		ok(false, "a horse to ride: %s" % GameMount.why_not(d.roster[-1]))


func test_seen_while_sneaking() -> void:
	var sb := _start(_fresh())
	sb.sneaking = true
	_put(sb, "ogre", Vector2(2.8, 0))
	sb.drop_news.clear()
	sb.step(1)
	ok(sb.sneaking and sb.drop_news.any(func(n): return str(n["text"]).contains("has seen Tess")), "a heir who sneaks is told in words that they are seen: %s" % str(sb.drop_news))
	sb.step(1)
	ok(sb.drop_news.size() == 1, "once")


func _off_guard(b: GameBattle, i: int) -> bool:
	return b.has_status(GameBattle.enemy_ref(i), "vulnerable")


func test_surprise() -> void:
	for sneaks in [true, false]:
		var d := _fresh()
		var sb := _start(d)
		sb.sneaking = sneaks
		var a := _put(sb, "ogre", Vector2(1.2, 0), 0.0)
		_put(sb, "ogre", Vector2(-2.0, 0), 0.0, "chase")
		var r := sb.attack({"kind": "creature", "name": "Ogre", "id": "ogre", "uid": a["uid"]})
		ok(bool(r["fight"]) and d.battle != null and not sb.sneaking, "an attack begins the fight and ends the sneaking")
		ok(d.battle.enemies.size() == 2, "the one that hunted them joins it")
		var i := 0 if int(a["uid"]) == 9000 else 1
		ok(_off_guard(d.battle, i) == sneaks and not _off_guard(d.battle, 1 - i), "%s: only one that never saw them is off its guard" % ("sneaking" if sneaks else "walking up"))
	# caught by a creature: no surprise
	var d2 := _fresh()
	var s2 := _start(d2)
	s2.sneaking = true
	_put(s2, "ogre", Vector2(1.0, 0), PI, "chase")
	s2.step(1)
	ok(d2.battle != null and not _off_guard(d2.battle, 0) and not s2.sneaking, "a heir who is caught surprises nobody")


func test_landmarks() -> void:
	var d := _fresh()
	var found: Dictionary = {}
	for area in ["greenvale", "whisperwood", "mirefen"]:
		var a := GameWorldGen.anchor(area)
		for r in range(0, 160, 10):
			for ang in 16:
				for lm in GameWildsSites.within(d, float(a["x"]) + cos(ang / 16.0 * TAU) * r, float(a["z"]) + sin(ang / 16.0 * TAU) * r, 12.0):
					if found.is_empty() and str(lm["kind"]) == "ruin" and not GameWildsFights.dwellers(d, lm, GameDay.hour(d)).is_empty():
						found = lm
	ok(not found.is_empty(), "there is a ruin with somebody in it")
	if found.is_empty():
		return
	var one: Dictionary = GameWildsFights.dwellers(d, found, GameDay.hour(d))[0]
	var sb := _start(d)
	var near := float(GameSandbox.setting("contact_range"))
	var spot := Vector2i.ZERO
	for off in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		sb.heir = Vector2i(floori(float(one["x"])), floori(float(one["z"]))) + off
		if spot == Vector2i.ZERO and not GameAttack.dweller_met(sb, found).is_empty():
			sb.sneaking = true
			if GameAttack.dweller_met(sb, found).is_empty():
				spot = sb.heir
			sb.sneaking = false
	ok(spot != Vector2i.ZERO, "one who lives there meets a heir at arm's length (%.1f), but not one who sneaks" % near)
	if spot == Vector2i.ZERO:
		return
	sb.heir = spot
	sb.sneaking = true
	var r := sb.attack(sb.name_at(float(one["x"]), float(one["z"])))
	ok(bool(r["fight"]) and range(d.battle.enemies.size()).all(func(i): return _off_guard(d.battle, i)), "and a heir who sneaked up on them has them all off their guard")


func test_not_saved() -> void:
	var d := _fresh()
	var sb := _start(d)
	var before := JSON.stringify(d.to_dict())
	var dice := d.rng.state
	sb.sneaking = true
	_put(sb, "ogre", Vector2(5, 0))
	_look(sb)
	ok(JSON.stringify(d.to_dict()) == before, "nothing of it is saved")
	ok(d.rng.state == dice, "and none of the family's dice are drawn")
	ok(not GameSandbox.start(d).sneaking, "a game that is loaded starts standing")


## Without `notice` in the view (dungeons, mines, realms) a creature is as it was: it charges at once, walls or no.
func test_elsewhere() -> void:
	var a := GameBehaviour.new_agent(1, "ogre", 5.0, 0.0)
	var v := {"targets": [{"x": 0.0, "z": 0.0}], "walkable": func(_x: float, _z: float) -> bool: return true, "night": false}
	var b: Dictionary = GameBehaviour.step_all([a], v, 7, 1)[0]
	ok(str(b["mode"]) == "chase" and not b.has("lost") and not b.has("last"), "elsewhere a creature charges as it did, with no new keys")


func _key(code: Key, down: bool = true) -> InputEventKey:
	var e := InputEventKey.new()
	e.keycode = code
	e.physical_keycode = code
	e.pressed = down
	return e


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
	sb.heir = _open(d)
	ok(InputMap.has_action("world_sneak"), "%s: there is a key for it" % view)
	scr._unhandled_input(_key(KEY_CTRL))
	ok(sb.sneaking, "%s: the key makes them sneak" % view)
	ok(scr._crouch() < 1.0, "%s: and they are drawn lower" % view)
	for mode in [["ogre", Vector2(-3, 1), "idle"], ["ogre", Vector2(3, 1), "alert"], ["ogre", Vector2(0, 4), "search"]]:
		_put(sb, mode[0], mode[1], 0.0, mode[2])
	scr._tick_wait = 100.0
	scr._process(0.0)
	scr.overlay.queue_redraw()
	for _i in 3:
		await process_frame
	ok(GameSneak.marks(sb).size() == 2 and GameSneak.rings(sb).size() == 2, "%s: the marks and rings are there to draw" % view)
	sb.creatures = []
	scr._unhandled_input(_key(KEY_CTRL))
	ok(not sb.sneaking, "%s: the key again stands them up" % view)
	var click := InputEventJoypadButton.new()
	click.button_index = JOY_BUTTON_LEFT_STICK
	click.pressed = true
	click.pressure = 1.0
	scr._unhandled_input(click)
	ok(sb.sneaking, "%s: so does a click of the pad's left stick" % view)
	var y := sb.heir_y
	scr._process(0.0)
	ok(sb.heir_y == y, "%s: which climbs down nothing there" % view)
	Input.action_press("world_run")
	Input.action_press("world_move_right")
	scr._process(0.05)
	Input.action_release("world_run")
	Input.action_release("world_move_right")
	ok(not sb.sneaking, "%s: a run ends it (%s)" % [view, scr.last_line])
	app.queue_free()
	for _i in 2:
		await process_frame
