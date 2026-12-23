## The home's guards meet the raiders in the open world (GameHomeGuard, GameStandoff; roadmap item 61): who goes and who does not, the
## ground they keep to (never water, a wall or off the family's land), round a wall by its door, a house walled right round, the raid's
## outcome the same whether the heir is there or away for every choice, nothing gained by it, nobody killed, the guards back at their
## posts, nothing at all with the heir away or no guard to send, no die of the dynasty's drawn, nothing saved, the work a tick, and the
## event opened over the map by the screen.
## Run: godot --headless --path . -s res://tests/test_game_home_guard.gd
extends SceneTree

const S := GameBuild.SURFACE
const GameApp := preload("res://ui/play/game_app.gd")
const UiSettings := preload("res://ui/play/ui_settings.gd")
const RaidArt := preload("res://ui/play/raid_art.gd")
const DIR := "user://test_home_guard/"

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
	test_pure()
	test_who()
	test_meeting()
	test_away()
	test_same_outcome()
	test_fight()
	test_walls()
	test_building_midway()
	test_leaving()
	test_town_ground()
	await test_screen()
	print("%d checks, %d failures" % [checks, fails])
	quit(1 if fails > 0 else 0)


## A house with a full purse, `wolves` grown guard creatures and, when asked, Bren Cask on guard.
func dyn(seed_value: int = 5, wolves: int = 2, bren: bool = true) -> GameDynasty:
	var d := GameDynasty.new_game(seed_value, "Tess", "warrior", "faetouched", "human")
	d.pending_event = {}
	d.heir.gold = 1000
	for i in wolves:
		var e: Dictionary
		if i == 0:
			e = GameRoster.add(d, "wolf", "Fang 0")
		else:   # (past what the plain yard holds, for the cap's sake)
			e = d.roster[0].duplicate(true)
			e["id"] = int(d.roster[0]["id"]) + i
			e["name"] = "Fang %d" % i
			d.roster.append(e)
		e["stage"] = "adult"
		e["age"] = 3.0
		e["mood"] = 90
	if bren:
		_join(d, "bren_cask")["order"] = "guard"
	return d


func _join(d: GameDynasty, id: String) -> Dictionary:
	var m := {"id": id, "name": GameParty.def(id)["name"], "hp": 1, "mp": 0, "level": d.heir.level, "gen": d.gen, "due": 0.0, "battles": 0,
		"hired_gen": 1, "diseases": []}
	d.party.members.append(m)
	d.party.history[id] = {"name": m["name"], "status": "serving", "gen": 1, "first_gen": 1, "battles": 0, "fallen": [], "line": 0, "past": [],
		"born": d.world.year - 30.0, "rolled": d.world.year}
	d.party.rest(d)
	return m


func home() -> Vector2i:
	var b := GameBuild.base()
	return Vector2i(floori(float(b["x"])), floori(float(b["z"])))


## The open world with the heir at the home, no wildlife about to start a fight.
func at_home(d: GameDynasty) -> GameSandbox:
	var sb := GameSandbox.start(d)
	put(sb, home())
	return sb


func put(sb: GameSandbox, t: Vector2i) -> void:
	sb.heir = t
	sb.companions = GameCompanions.agents_for(sb.d, float(t.x) + 0.5, float(t.y) + 0.5)
	calm(sb)


func calm(sb: GameSandbox) -> void:
	sb.creatures = []
	sb.rest_until = INF


func raid(d: GameDynasty, kind: String = "thieves") -> void:
	d.flags[str(GameRaids.setting("counter_flag"))] = int(d.flags.get(str(GameRaids.setting("counter_flag")), 0)) + 1
	GameEvents.begin(d, str(GameRaids.data()["kinds"][kind]["event"]), "raid")


func step(sb: GameSandbox) -> void:
	calm(sb)
	sb.step(1)


## Ticks until `phase` (or `limit`), looking at everyone's footing on the way. True when it came.
func until(sb: GameSandbox, phase: String, limit: int = 400) -> bool:
	for _i in limit:
		if str(sb.standoff.get("phase", "")) == phase:
			return true
		step(sb)
		_footing(sb)
	return str(sb.standoff.get("phase", "")) == phase


var bad_steps := 0
var last_at := {}


func _footing(sb: GameSandbox) -> void:
	var s := sb.standoff
	if not s.has("n"):
		return
	var world := GamePath.world_ground(sb.d)
	var walker: Dictionary = GamePath.data()["movers"]["walker"]
	for g in s["guards"] + s["foes"].filter(func(f): return not f["gone"]):
		var t: Vector2i = g["at"]
		if not GamePath.passable(world, Vector3i(t.x, S, t.y), walker) or not GameBuild.in_claim(sb.d, t.x, t.y):
			bad_steps += 1
		var key := "%s%s" % [g.get("key", ""), s["foes"].find(g)]
		if last_at.has(key) and last_at[key][0] == s["n"] - 1:
			var was: Vector2i = last_at[key][1]
			if maxi(absi(was.x - t.x), absi(was.y - t.y)) > 1:
				bad_steps += 1
		last_at[key] = [s["n"], t]


func test_data() -> void:
	ok(GameRaids.validate().is_empty(), "the raids' data is sound: %s" % [GameRaids.validate()])
	var kept: Dictionary = GameRaids.data().duplicate(true)
	for edit in [func(x): x.erase("field"), func(x): x["field"]["reach"] = 90, func(x): x["field"]["clash_ticks"] = 0, func(x): x["field"]["hold_at"] = "near", func(x): x["text"].erase("field_met")]:
		edit.call(GameRaids.data())
		ok(not GameRaids.validate().is_empty(), "a broken field is found")
		GameRaids._cache = kept.duplicate(true)
	for kind in GameRaids.kinds():
		ok(not GameHomeGuard.band(kind).is_empty(), "%s come as someone: %s" % [kind, GameHomeGuard.band(kind)])
		var none: Array = GameHomeGuard.band(kind).filter(func(id): return GameCombat.creature_def(id).is_empty())
		ok(none.is_empty(), "who are creatures of the game")


func _plain(w: int, h: int, but: Callable = Callable()) -> Array:
	var ground := {}
	for x in w:
		for z in h:
			if not but.is_valid() or not but.call(x, z):
				ground[Vector2i(x, z)] = 0
	var links := {}
	for t in ground:
		links[t] = GameStandoff.links_of(ground, t, 2)
	return [ground, links]


func _pure(gl: Array, guards: Array, foes: int, at: Vector2i, doors: Dictionary = {}) -> Dictionary:
	return GameStandoff.make({"ground": gl[0], "links": gl[1], "doors": doors, "home": at, "guards": guards, "foes": range(foes), "roll": [1, "t"], "rules": GameHomeGuard.rules()})


func test_pure() -> void:
	var steep := {Vector2i(0, 0): 0, Vector2i(1, 0): 5, Vector2i(2, 0): GameStandoff.BUILT}
	ok(GameStandoff.links_of(steep, Vector2i(0, 0), 2).is_empty(), "a cliff is no step")
	ok(Vector2i(2, 0) in GameStandoff.links_of(steep, Vector2i(1, 0), 2), "a built floor is stepped onto from any height")
	var corner := _plain(2, 2, func(x, z): return x == 1 and z == 0)
	ok(not Vector2i(1, 1) in corner[1][Vector2i(0, 0)], "no corner is cut")
	# six guards and four attackers, on open ground and through a wall with one gap: all come home, none is stuck
	for gap in [-1, 10]:
		var gl := _plain(21, 21, func(x, z): return gap >= 0 and z == 13 and x != gap)
		var gs: Array = []
		for i in 6:
			gs.append({"key": str(i), "at": Vector2i(7 + i, 9), "post": Vector2i(7 + i, 9)})
		var s := _pure(gl, gs, 4, Vector2i(10, 10))
		var n := 0
		var said: Array = []
		while s["phase"] != "ask" and n < 300:
			said.append(GameStandoff.step(s, 0.5, Vector2i(-9, -9)))
			n += 1
		ok(s["phase"] == "ask" and "met" in said and said.count("met") == 1 and said.count("ask") == 1, "they meet, once (gap %d, %d ticks)" % [gap, n])
		var spots := {}
		for a in s["guards"] + s["foes"]:
			spots[a["at"]] = true
		ok(spots.size() == 10 , "each on a tile of their own")
		ok(GameStandoff.step(s, 0.5, Vector2i.ZERO) == "" and s["phase"] == "ask", "it waits for its answer")
		GameStandoff.finish(s, "taken" if gap >= 0 else "held")
		n = 0
		while s["phase"] != "posts" and n < 300:
			GameStandoff.step(s, 0.5, Vector2i(-9, -9))
			n += 1
		ok(s["phase"] == "posts" and s["guards"].size() == 6 and s["guards"].all(func(g): return g["at"] == g["post"]) and s["foes"].all(func(f): return f["gone"]), "then all are at their posts and the attackers gone (%d ticks)" % n)
	# the odds show in the blows
	var landed := {}
	for share in [0.0, 1.0]:
		var gl := _plain(15, 15)
		var s := _pure(gl, [{"key": "a", "at": Vector2i(7, 6), "post": null}], 1, Vector2i(7, 7))
		while s["phase"] != "ask":
			GameStandoff.step(s, share, Vector2i(-9, -9))
		landed[share] = [s["guards"][0]["hit"] >= 0, s["foes"][0]["hit"] >= 0]
	ok(landed[0.0] == [true, false] and landed[1.0] == [false, true], "blows fall by the odds: %s" % landed)
	ok(_pure(_plain(9, 9), [], 2, Vector2i(4, 4)).is_empty(), "no guards, nothing begins")


func test_who() -> void:
	var d := dyn()
	var sb := at_home(d)
	ok(GameHomeGuard.guards(sb).size() == 3, "two guard creatures and the companion on guard go: %s" % [GameHomeGuard.guards(sb)])
	d.party.members[0]["order"] = "follow"
	ok(GameHomeGuard.guards(sb).size() == 2, "a companion who follows stays with the heir")
	d.party.members[0]["order"] = "watch"
	ok(GameHomeGuard.guards(sb).size() == 3, "one on watch goes")
	d.party.members[0]["hp"] = 1
	ok(GameHomeGuard.guards(sb).size() == 2, "one too hurt to count in the defence does not")
	d.roster[0]["stage"] = "young"
	d.roster[1]["mood"] = 1
	ok(GameHomeGuard.guards(sb).is_empty(), "nor the young or the unhappy")
	ok((GameRaids.guard_share(d) == 0.0) and GameRaids.defenders(d).is_empty(), "as the defence reckons them")
	for w in [0, 9]:
		var many := dyn(5, w, false)
		ok(GameHomeGuard.guards(at_home(many)).size() == mini(w, int(GameHomeGuard.rules()["guards_max"])), "%d guard creatures" % w)


func test_meeting() -> void:
	for seed_value in [5, 7, 42, 77]:
		var d := dyn(seed_value)
		var sb := at_home(d)
		var before := [d.rng.state, d.heir.gold, d.heir.xp, d.heir.hp, d.heir.inventory.duplicate(), d.party.members.duplicate(true), d.world.year, JSON.stringify(d.to_dict())]
		raid(d)
		var waiting := JSON.stringify(d.pending_event)
		bad_steps = 0
		last_at = {}
		ok(until(sb, "march"), "seed %d: the raiders are seen" % seed_value)
		ok(GameHomeGuard.figures(sb).size() == 4 and GameHomeGuard.marks(sb).size() == 5, "two raiders and two creatures drawn, five marked (%d, %d)" % [GameHomeGuard.figures(sb).size(), GameHomeGuard.marks(sb).size()])
		var far := INF
		for f in sb.standoff["foes"]:
			far = minf(far, Vector2(f["at"] - home()).length())
		ok(far >= 5.0, "they come in from the edge (%.1f tiles)" % far)
		ok(not GameHomeGuard.ready(sb), "nothing is asked yet")
		ok(until(sb, "clash"), "seed %d: the guards meet them" % seed_value)
		ok(GameHomeGuard.ready(sb) == false and until(sb, "ask") and GameHomeGuard.ready(sb), "then the raid asks for its answer")
		ok(GameStandoff.came_to_blows(sb.standoff), "with the two sides at each other")
		ok(sb.companions[0].get("held", false), "Bren is out with them")
		ok(d.rng.state == before[0] and d.heir.gold == before[1] and d.heir.xp == before[2] and d.heir.hp == before[3] and d.heir.inventory == before[4] and d.party.members == before[5] and d.world.year == before[6],
			"nothing gained, lost, hurt or rolled by it")
		ok(JSON.stringify(d.pending_event) == waiting, "and the raid waits just as it did")
		ok(not JSON.stringify(d.to_dict()).contains("standoff") and not d.to_dict().has("raid_end"), "nothing of it is saved")
		var held := GameRaids.beat_off_chance(d, "thieves")
		ok(held > 0.0, "the defence counts")
		d.resolve_event(0)
		var won: bool = d.raid_end["held"]
		GameEvents.dismiss(d)
		step(sb)
		ok(sb.standoff["how"] == ("held" if won else "taken"), "seed %d: what is seen is what came out (%s)" % [seed_value, sb.standoff["how"]])
		ok(until(sb, "posts"), "the guards go back")
		ok(sb.standoff["guards"].all(func(g): return g["at"] == g["post"]) and sb.standoff["guards"].size() == 2, "to their posts")
		ok(GameHomeGuard.figures(sb).size() == 2 and GameHomeGuard.marks(sb).is_empty(), "and the raiders are gone")
		for _i in 80:
			step(sb)
		var a: Dictionary = sb.companions[0]
		ok(not a.has("held") and Vector2(a["x"], a["z"]).distance_to(Vector2(a["post_x"], a["post_z"])) <= 1.0, "Bren too")
		ok(bad_steps == 0, "nobody ever stood in water, a wall or off the family's ground, or jumped (%d)" % bad_steps)


func test_away() -> void:
	var d := dyn()
	var sb := at_home(d)
	raid(d)
	put(sb, home() + Vector2i(200, 0))
	for _i in 60:
		step(sb)
	ok(sb.standoff.is_empty() and GameHomeGuard.figures(sb).is_empty(), "with the heir away nothing is seen")
	ok(GameRaids.waiting(d) == "thieves", "and the raid waits")
	var alone := dyn(5, 0, false)
	var sb2 := at_home(alone)
	raid(alone)
	for _i in 60:
		step(sb2)
	ok(GameHomeGuard.figures(sb2).is_empty() and not GameHomeGuard.ready(sb2) and GameRaids.waiting(alone) == "thieves", "a house with no guards sees nothing new")
	var other := dyn()
	var sb3 := at_home(other)
	GameEvents.begin(other, "elven_wardens")
	step(sb3)
	ok(sb3.standoff.get("phase", "none") == "none" and GameHomeGuard.figures(sb3).is_empty(), "another event is no raid")
	var quiet := at_home(dyn())
	step(quiet)
	ok(quiet.standoff.is_empty(), "nor is a quiet day")


## Every choice of every kind of raid comes to the same with the heir on the ground, the guards out, as from the text screen.
func test_same_outcome() -> void:
	var seen := {}
	for kind in GameRaids.kinds():
		var ev := GameEvents.event_def(str(GameRaids.data()["kinds"][kind]["event"]))
		for choice in ev["choices"].size():
			for seed_value in ([5, 8, 11] if choice == 0 else [5]):
				var out: Array = []
				for there in [true, false]:
					var d := dyn(seed_value)
					d.heir.inventory = ["healing_potion", "iron_sword"]
					d.built[GameBuild.key(home().x + 4, S, home().y + 4)] = "floor"
					var sb := at_home(d) if there else null
					raid(d, kind)
					if kind == "rivals":
						d.pending_event["rival"] = GameRivals.ids()[0]
					if there:
						ok(until(sb, "ask"), "%s: they meet" % kind)
						sb.remember()
					d.sandbox_at = {}
					d.resolve_event(choice)
					var saved := d.to_dict()
					out.append([JSON.stringify(saved), d.rng.state, d.raid_end])
					if d.raid_end.has("held"):
						seen[d.raid_end["held"]] = true
				ok(out[0] == out[1], "%s, choice %d, seed %d: the same there as away" % [kind, choice, seed_value])
	ok(seen.size() == 2, "both held and lost were among them")


func test_fight() -> void:
	var d := dyn()
	var sb := at_home(d)
	raid(d)
	until(sb, "ask")
	d.resolve_event(1)
	ok(d.battle != null and d.battle.enemies.size() == 2, "riding out is the raid's own fight, no foe fewer or more")
	GameEvents.dismiss(d)
	while d.battle != null and d.battle.result == "":
		GameTactics.auto_turn(d.battle)
	d.finish_battle()
	if d.state == "life":
		sb.after_fight()
		ok(sb.standoff["how"] == "fought" and GameHomeGuard.marks(sb).all(func(m): return not m["foe"]), "after it the raiders are gone")
		ok(until(sb, "posts"), "and the guards go back")


## A yard walled round with one door: they meet outside it, through the door. Shut right round: the guards stand to the wall.
func test_walls() -> void:
	for door in [true, false]:
		var d := dyn(5, 3, false)
		var h := home()
		for i in range(-5, 6):
			for p in [Vector2i(i, -5), Vector2i(i, 5), Vector2i(-5, i), Vector2i(5, i)]:
				d.built[GameBuild.key(h.x + p.x, S, h.y + p.y)] = "wall"
		if door:
			for p in [Vector2i(0, 5), Vector2i(0, -5), Vector2i(5, 0), Vector2i(-5, 0)]:   # one a side: trees may stand before any of them
				d.built[GameBuild.key(h.x + p.x, S, h.y + p.y)] = "door"
		var sb := at_home(d)
		raid(d)
		bad_steps = 0
		last_at = {}
		ok(until(sb, "ask"), "walled, door %s: it comes to the asking" % door)
		var out := true
		for f in sb.standoff["foes"]:
			out = out and maxi(absi(f["at"].x - h.x), absi(f["at"].y - h.y)) > 5
		ok(out, "the raiders are outside the wall")
		ok(GameStandoff.came_to_blows(sb.standoff) == door, "blows only through a door")
		d.resolve_event(0)
		GameEvents.dismiss(d)
		ok(until(sb, "posts") and sb.standoff["guards"].all(func(g): return g["at"] == g["post"]), "the guards come home by it")
		ok(bad_steps == 0, "and none went through the wall (%d)" % bad_steps)


func test_building_midway() -> void:
	var d := dyn(5, 3, false)
	var sb := at_home(d)
	raid(d)
	until(sb, "clash")
	var h := home()
	for i in range(-6, 7):   # walls thrown up while they are out
		for p in [Vector2i(i, -6), Vector2i(i, 6), Vector2i(-6, i), Vector2i(6, i)]:
			d.built[GameBuild.key(h.x + p.x, S, h.y + p.y)] = "wall"
	step(sb)
	bad_steps = 0
	until(sb, "ask")
	d.resolve_event(0)
	GameEvents.dismiss(d)
	ok(until(sb, "posts", 600), "walled out while fighting, the guards still get back")
	ok(sb.standoff["guards"].all(func(g): return g["at"] == g["post"]), "to their posts")


func test_leaving() -> void:
	var d := dyn()
	var sb := at_home(d)
	raid(d)
	until(sb, "clash")
	sb.heir = home() + Vector2i(200, 0)
	step(sb)
	ok(sb.standoff.is_empty() and not sb.companions[0].has("held"), "the heir leaves: the guards are let go")
	ok(GameRaids.waiting(d) == "thieves", "and the raid waits")
	put(sb, home())
	ok(until(sb, "ask"), "back again, they meet again")
	d.roster.remove_at(0)
	d.resolve_event(0)
	GameEvents.dismiss(d)
	until(sb, "posts")
	ok(sb.standoff["guards"].size() == 1, "a creature lost to the raid stands at no post")


## A ground that is no family's: what a town's watch would hand in.
func test_town_ground() -> void:
	var gl := _plain(25, 25, func(x, z): return absi(x - 12) + absi(z - 12) > 12)
	var s := _pure(gl, [{"key": "w1", "at": Vector2i(12, 10), "post": Vector2i(12, 10)}, {"key": "w2", "at": Vector2i(12, 14), "post": Vector2i(12, 14)}], 3, Vector2i(12, 12))
	var n := 0
	while s["phase"] != "ask" and n < 200:
		GameStandoff.step(s, 0.6, Vector2i(-1, -1))
		n += 1
	ok(GameStandoff.came_to_blows(s), "a town's watch could meet attackers with the same code")


func test_screen() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DIR))
	UiSettings.path = DIR + "settings.cfg"
	for choice in [0, 1]:
		UiSettings.scale = 1.0
		root.size = Vector2i(1280, 720)
		var app: Node = GameApp.new()
		root.add_child(app)
		for _i in 4:
			await process_frame
		app.new_game("Tess", "warrior", "faetouched", 77, "human")
		var d: GameDynasty = app.dynasty
		d.pending_event = {}
		d.heir.gold = 1000
		_join(d, "bren_cask")["order"] = "guard"
		app.show_sandbox()
		var scr: Control = app.current
		put(scr.sb, home())
		raid(d)
		for _i in 600:
			calm(scr.sb)
			scr._process(0.25)
			if RaidArt.asking(scr):
				break
		ok(RaidArt.asking(scr), "the raid's event opens over the map")
		await process_frame
		ok(scr._modal_open(), "and the world waits")
		var n: int = scr.sb.tick
		scr._process(0.25)
		ok(scr.sb.tick == n and RaidArt.ask(scr, scr.sb, Callable()) == false, "one panel, no ticks")
		var p: Control = scr.get_node("RaidEvent")
		p._choose(choice)
		scr._process(0.1)
		ok(scr._fight == null, "a fight waits for the panel's To battle")
		p._continue()
		await process_frame
		for _i in (4 if choice == 0 else 1):
			scr._process(0.1)
		if choice == 0:
			ok(scr.sb.standoff.get("phase", "") == "end" and not d.has_pending_event() and scr._fight == null, "answered, the map goes on")
		else:
			ok(scr._fight != null, "the fight is played over the map")
		app.queue_free()
		await process_frame
