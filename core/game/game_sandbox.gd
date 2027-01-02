## The open world as it runs (roadmap items 39, 45, 48, 49, 50, 52): the heir walks the generated ground, creatures are kept
## round them (spawned as the heir comes near, let go when they fall far behind), the companions follow or work by their
## orders, and the family digs and builds. Pure rules, no screen: the screen calls these and draws what they hold.
## Nothing here is saved and no die of the dynasty's is drawn; the heir starts where the text game has them. The autopilot
## never calls it, so a seeded life is unchanged.
## Run: godot --headless --path . -s res://tests/test_game_sandbox.gd
class_name GameSandbox
extends RefCounted

const PATH := "res://data/world/sandbox.json"
static var _cache: Dictionary = {}

var d: GameDynasty
var heir := Vector2i.ZERO          # the heir's tile on the open world
var creatures: Array = []          # GameBehaviour agents
var companions: Array = []         # GameCompanions agents
var kept_walkers: Array = []       # kept creatures that follow, walking behind the heir (GameCreatureAllies.step_walkers, indoors step_floor; runtime only, never saved)
var travellers: Array = []         # those the heir escorts for a notice board, walking behind (GameQuestRoad; runtime only, never saved)
var kept_waiting: Array = []       # those too big for the building the heir is in, waiting by its door on the open world (runtime only)
var _heir_from := Vector2i.ZERO    # the tile the heir last stepped from: a creature in the way steps aside to that side (runtime only)
var dead_walkers: Array = []       # the raised dead: walking behind the heir, or waiting outside a town that turned them away (GameDeadWalk; runtime only, never saved)
var dead_inside: Array = []        # those of the raised dead who came into the interior the heir is in (GameDeadWalk.step_floor); dead_walkers stand still outside meanwhile
var dead_along := false            # the heir has left the ground of the town that minds the dead (GameDeadWalk.note)
var sneaking := false              # the heir keeps low (GameSneak); runtime only, never saved
var sight_memo: Dictionary = {}    # a creature's uid -> its last look at the heir (GameSneak.sees); runtime only
var sight_land: Dictionary = {}    # a tile -> what of it can hide somebody (GameSneak._land); runtime only
var sight_looks := 0               # how many looks have been worked out (tests: the work of a step)
var beasts: Dictionary = {}        # what the creatures' own life keeps between ticks (GameBeastLife); runtime only
var hurry := false                 # the heir runs (the screen says so): it is heard; runtime only
var tick := 0
var next_uid := 1
var log: Array = []                # {kind, text} lines for the screen, oldest first
var route: Array = []              # tiles still to walk to (set by set_route), the next one first
var space := "world"               # where the heir is: the open world, or the id of an interior they have gone into (never saved)
var outside := Vector2i.ZERO       # the open-world tile to come back to when the heir goes out of an interior
var interior: Dictionary = {}      # the cells of the interior the heir is in (GameInterior.cells), {} on the open world
var denizens: Array = []           # the creatures of the dungeon the heir is in (GameBehaviour agents with a key, room and boss flag), never saved
var fight_foes: Array = []         # the dungeon creatures in the fight now on, for after_fight
var standoff: Dictionary = {}      # the home's guards meeting a raid while the heir is there (GameHomeGuard; runtime only, never saved)
var farm_seen: Dictionary = {}     # how the farms near the heir looked last (GameFarmland.follow); never saved
var told_lairs: Dictionary = {}    # the legends' lairs the player has been told of (GameWorldLegends.news); never saved
var lair_asked := ""               # the lair whose sleeper Use has asked about once: Use again wakes it; never saved
var told_farms: Dictionary = {}    # the farms whose raiders the player has been told of (GameFarmland.news); never saved
var fight_site: Dictionary = {}    # the landmark of the wilds whose guards are the fight now on ({} for none), for after_fight (GameWildsFights)
var told_beset := {}               # the house's caravans whose trouble the heir has heard of, and the herd they last watched (GameTraffic): runtime only
var watched_herd := -1
var fight_spots: Array = []        # where the creatures of the open-world fight now on stood (points), for the loot to fall where they did (GameDrops)
var drop_warned: Dictionary = {}   # drops already said to be too heavy (uid -> true); runtime only
var drop_news: Array = []          # what the ground's loot just told ({text, kind, bad}) for the screen to toast, oldest first; the screen empties it
var armed: Dictionary = {}       # landmarks whose approach has already set their guards on the heir this visit (id -> their range); runtime only
var heir_y := GameBuild.SURFACE    # the heir's layer: the surface, or a storey above it (-2 and up); never saved, a visit starts on the ground
var walk_goal := GameWorldGen.NOWHERE  # the tile a walk in legs is going to (GameTravel.walk), NOWHERE for none; never saved
var walk_place := ""               # the town that walk is for
var walk_replans := 0              # how many times it has been planned again after being stopped
var _occupied := {}                # "x,z" -> true, the tiles a creature stands on at spawn time
var camp: Dictionary = {}          # the camp pitched on the open world (GameCamp): {x, z, since, rests, cooks}, {} for none; runtime only, never saved
var camp_left: Dictionary = {}     # what a tent struck half spent has left (GameCamp.strike): {since (its first fire), rests, cooks}; runtime only
var delve_at := GameWorldGen.NOWHERE   # the entrance of the mine or cave the heir is down (GameDelve), NOWHERE for none; runtime only
var delve_y := 0                   # the depth the heir stands at down there (GameDelve); runtime only
var under_block := GameWorldGen.NOWHERE   # the block of the underworld the window in `interior` is round (GameUnderworld.window); runtime only
var heat_told := -1                # the tick the heir was told of the bursting cracks (GameUnderHeat), -1 for not yet; runtime only
var heat_hurt := -1000             # the tick one last burned them; runtime only


## A sandbox for a dynasty, with the heir where the text game has them and the world kept round them.
static func start(dyn: GameDynasty) -> GameSandbox:
	GameTownPlan.use(dyn.seed_value, dyn.town_gen)   # the towns of this dynasty's world (planned, or the authored ones of an old save)
	var s := GameSandbox.new()
	s.d = dyn
	dyn.walked = true
	GameWorldGen.sync(dyn)   # (the dynasty's own world: its seed and world generation)
	GameSettle.sync(dyn)   # (and what the family has raised in it)
	var t := s.stands_at()
	var got_away := false
	if not dyn.sandbox_escape.is_empty() and dyn.battle == null:
		# A fight the heir fled from: they come back to the open world clear of it, not beside the creature.
		t = Vector2i(int(dyn.sandbox_escape["x"]), int(dyn.sandbox_escape["z"]))
		dyn.sandbox_escape = {}
		got_away = true
	t = GameSettle.clear_of(t)   # (a home may have gone up where they stood)
	GameBoat.settle(dyn, t)   # (a heir aboard on load is on open water, or ashore)
	s.heir = t
	GameTownAlarm.settle(dyn)
	s.companions = GameCompanions.agents_for(dyn, float(t.x) + 0.5, float(t.y) + 0.5)
	GameDeadWalk.note(s, true)
	GameBoat.muster(s)   # (aboard: those who follow are aboard too)
	s.refresh()
	GameFieldSpells.light_fire(s)   # a fire the heir's spell lit still burns
	if got_away:
		s.log.append({"kind": "fight", "text": s._text("escaped", {"heir": dyn.heir.name})})
	GameUnderworld.resume(s, got_away)   # a heir left in the underworld is there still
	return s


## The tile the open world opens on: where the heir was left there, or the place they are at.
func stands_at() -> Vector2i:
	var back := _remembered()
	if back != GameWorldGen.NOWHERE:
		return back
	var w := GameSpaces.where(d)
	var t := Vector2i(int(w["x"]), int(w["z"]))
	if GameWorldGen.is_nowhere(t):
		var a := GameWorldGen.anchor(d.world.location)
		t = Vector2i(int(a.get("x", 0)), int(a.get("z", 0)))
	return t


## The saved position, checked: whole numbers inside the world, a generation and a place name; {} when anything is missing or
## of the wrong kind (a damaged save never crashes the load).
static func load_at(v: Variant) -> Dictionary:
	if typeof(v) != TYPE_DICTIONARY:
		return {}
	for k in ["x", "z", "gen"]:
		if not v.has(k) or typeof(v[k]) not in [TYPE_INT, TYPE_FLOAT] or is_nan(float(v[k])) or is_inf(float(v[k])):
			return {}
	if not v.has("place") or typeof(v["place"]) != TYPE_STRING:
		return {}
	var x := int(v["x"])
	var z := int(v["z"])
	if not GameWorldGen.in_world(x, z):
		return {}
	return {"x": x, "z": z, "gen": int(v["gen"]), "place": str(v["place"])}


## Where the heir stood last time, if that still holds: the same heir (generation) at the same place of the text game, on a
## tile they can stand on. (-1, -1) when there is none, and the heir starts at the place's door as before.
func _remembered() -> Vector2i:
	var at := d.sandbox_at
	if at.is_empty() or int(at["gen"]) != d.gen or str(at["place"]) != str(d.world.location):
		return GameWorldGen.NOWHERE
	var t := GameSettle.clear_of(Vector2i(int(at["x"]), int(at["z"])))
	GameFarPlaces.follow(d.seed_value, t.x, t.y)   # (the places of the far world there are in the ground before it is walked on)
	t = GameFarDungeons.clear_of(t)   # (a save from before a far dungeon had an entrance: before its door)
	if GameBoat.aboard(d) and GameBoat.sail_ok(d, t.x, t.y):   # (aboard the family's boat: on open water)
		return t
	if not GamePath.passable(GamePath.world_ground(d), Vector3i(t.x, -1, t.y), {"water": false, "ignore_blocks": false}):
		return GameWorldGen.NOWHERE
	return t


## Writes where the heir stands onto the dynasty, to be saved with it. Upstairs it keeps the last place on the ground, because
## the storey is not saved and a column of floors is not a place to start from.
func remember() -> void:
	GameFieldSpells.keep_fire(self)
	if heir_y != GameBuild.SURFACE or space != "world":
		return
	d.sandbox_at = {"x": heir.x, "z": heir.y, "gen": d.gen, "place": str(d.world.location)}


static func data() -> Dictionary:
	if _cache.is_empty():
		_cache = GameData.load_json(PATH)
	return _cache


static func setting(key: String) -> Variant:
	return data()["settings"][key]


func heir_point() -> Vector2:
	return Vector2(float(heir.x) + 0.5, float(heir.y) + 0.5)


## Which storey the heir is on: 0 is the ground, 1 and up are above it.
func storey() -> int:
	return GameBuild.SURFACE - heir_y


## "Upstairs, storey 1." while above the ground, else the room the heir is in (or "").
func place_line() -> String:
	if GameDelve.in_mine(self):
		return GameDelve.status_line(self) + (" " + GameUnderworld.text("hint_mine") if GameUnderworld.at_gateway(self) else "")
	if GameUnderworld.here(self):
		return GameUnderworld.status_line(self)
	if space != "world":
		if realm_here() != "":
			var rh := GameRealmLife.hint(d, realm_here(), heir.x, heir.y)
			if rh != "":
				return rh
		var name := GameDungeonFloors.title(space) if GameDungeons.is_dungeon(space) else str(GameSpaces.space(space).get("name", space))
		var who := GamePeople.near(space, heir.x, heir.y)
		if not who.is_empty() and heir != GameInterior.entry():
			return GamePeople.text("near", {"name": str(who["name"])})
		var kin := GameFamilyHome.beside(d, space, heir)
		if not kin.is_empty():
			return GamePeople.text("near", {"name": str(kin["job"])})
		var trap := GameDungeons.disarm_target(d, space, heir.x, heir.y) if GameDungeons.is_dungeon(space) else {}
		if not trap.is_empty():
			return GameDungeons.text("disarm_hint", {"trap": str(GameDungeons.data()["traps"][str(trap["kind"])]["name"]), "pct": roundi(GameDungeons.disarm_chance(d, str(trap["kind"])) * 100.0)})
		var stair := GameDungeonFloors.hint(space, heir) if GameDungeons.is_dungeon(space) else ""
		if stair != "":
			return "%s: %s" % [name, stair]
		var room := GameInterior.room_at(space, heir.x, heir.y)
		if room == "":
			return _text("inside_in", {"place": name})
		var room_name := room
		for r in GameSpaces.rooms(space):
			if str(r["id"]) == room:
				room_name = str(r["name"])
		return _text("inside_at", {"place": name, "room": room_name.to_lower()})
	var line := GameBuild.room_line(d, heir.x, heir.y, heir_y)
	if storey() > 0:
		line = _text("upstairs_at", {"n": storey()}) if line == "" else "%s %s" % [_text("upstairs_at", {"n": storey()}), line]
	if GameUnderworld.at_head(self):
		return GameUnderworld.text("hint_mine_head")
	var u := GameBuild.room_use(d, heir.x, heir.y, heir_y)
	if u.is_empty() and storey() == 0:
		var stall_hint := GameNightLife.stall_hint(d, heir.x, heir.y)
		if stall_hint == "":
			stall_hint = GameFestival.hint(d, heir.x, heir.y)   # a stand of a festival nearer than its fire
		if stall_hint == "":
			stall_hint = GameTownLife.hint(d, heir.x, heir.y)
		if stall_hint != "":
			return stall_hint if line == "" else "%s %s" % [line, stall_hint]
		var trial_site := GameTrials.site_hint(d, heir.x, heir.y)
		if trial_site != "":
			return trial_site if line == "" else "%s %s" % [line, trial_site]
		var held := GameQuestRoad.hint(self)   # a captive a notice asks to be freed
		if held != "":
			return held if line == "" else "%s %s" % [line, held]
		var deep := GameFarDungeons.hint(self)   # the door of a far dungeon: its name, floors and how hard it is
		if deep != "":
			return deep if line == "" else "%s %s" % [line, deep]
		var sleeper := GameWorldLegends.hint(self)   # a legend asleep in its lair
		if sleeper != "":
			return sleeper if line == "" else "%s %s" % [line, sleeper]
		var site := GameWildsSites.hint(d, heir.x, heir.y)
		if site != "":
			return site if line == "" else "%s %s" % [line, site]
		var farm := GameFarmland.hint(self)   # a farm that feeds a town
		if farm != "":
			return farm if line == "" else "%s %s" % [line, farm]
		var tree := GameWoods.hint(d, heir.x, heir.y)   # the tree beside the heir, its wood and what fells it
		if tree != "":
			return tree if line == "" else "%s %s" % [line, tree]
		var shore := GameBoat.hint(self)   # aboard, at the bank with the family's boat, or at a ferry landing
		if shore != "":
			return shore if line == "" else "%s %s" % [line, shore]
	return line if u.is_empty() else "%s %s" % [line, str(u["hint"])]


## The town the heir stands in, by its place id ("" outside one): within its wall, or on its ground. A home town or one of the far world's.
## `d.world.location` does not say it: that stays the last home place, wherever the heir walks.
func town_id() -> String:
	if space != "world":
		return ""
	for place in GameWalls.walled():
		if GameWalls.inside(str(place), heir):
			return str(place)
	for place in GameWalls.far_walled():
		if GameWalls.inside(str(place), heir):
			return str(place)
	var area := GameSpaces.space(GameSpaces.at_tile(heir.x, heir.y))
	var id := str(area.get("place", ""))
	if bool(area.get("far", false)) or str(GameWorld.place(id).get("type", "")) == "town":
		return id
	return ""


## The same town by name.
func town_here() -> String:
	var id := town_id()
	if id == "":
		return ""
	return str(GameSpaces.space(GameSpaces.of_place(id)).get("name", "")) if GameFarTravel.is_far_town(id) or GameSettle.is_own(id) else str(GameWorld.place(id).get("name", ""))


## What the nearby map says under its picture: the place line, else the town the heir is in, else that it is open ground.
func ground_line() -> String:
	var line := place_line()
	if line != "":
		return line
	var town := town_here()
	return _text("open_ground") if town == "" else _text("in_town", {"place": town})


## Whether the heir can step onto a tile: a neighbour in the open world, dry and not blocked (a tree, a rock outcrop, a wall).
func can_step(dx: int, dz: int) -> Dictionary:
	if absi(dx) > 1 or absi(dz) > 1 or (dx == 0 and dz == 0):
		return {"ok": false, "why": _text("not_a_step")}
	var to := heir + Vector2i(dx, dz)
	if space != "world":
		# Indoors the heir walks the floor, a tile at a time, never cutting a corner of a wall.
		var diagonal := dx != 0 and dz != 0
		if GameDelve.in_mine(self):
			if not GameDelve.passable(interior, to.x, to.y) or (diagonal and not (GameDelve.passable(interior, heir.x + dx, heir.y) and GameDelve.passable(interior, heir.x, heir.y + dz))):
				return {"ok": false, "why": _text("blocked")}
			return {"ok": true, "why": ""}
		if not GameInterior.passable(interior, to.x, to.y) or (diagonal and not (GameInterior.passable(interior, heir.x + dx, heir.y) and GameInterior.passable(interior, heir.x, heir.y + dz))):
			return {"ok": false, "why": _text("blocked")}
		return {"ok": true, "why": ""}
	if not GameWorldGen.in_world(to.x, to.y):
		return {"ok": false, "why": _text("edge")}
	var ground := GamePath.world_ground(d)
	if storey() > 0:
		# On a storey the heir walks the same rules as everything else (GamePath): built floors, no cutting a corner.
		var here := Vector3i(heir.x, heir_y, heir.y)
		for nb in GamePath.neighbours(ground, here, GamePath.data()["movers"]["walker"]):
			if nb[0] == Vector3i(to.x, heir_y, to.y):
				return {"ok": true, "why": ""}
		return {"ok": false, "why": _text("blocked")}
	if GameBoat.aboard(d):   # aboard the family's boat: open water only (the shore is stepped onto with the boat's panel)
		return {"ok": true, "why": ""} if GameBoat.sail_ok(d, to.x, to.y) else {"ok": false, "why": GameBoat.text("blocked", {"ship": GameBoat.ship_name(d)})}
	if GameMount.flying(self):   # on a flying mount: over water, trees and rocks, never a building, a wall or a shut gate
		return {"ok": true, "why": ""} if GameMount.fly_ok(d, to.x, to.y) else {"ok": false, "why": _text("blocked")}
	if not GamePath.passable(ground, Vector3i(to.x, -1, to.y), {"water": false, "ignore_blocks": false}):
		return {"ok": false, "why": _text("blocked")}
	return {"ok": true, "why": ""}


## The heir takes one step. The creatures and companions catch up with the new place.
func move(dx: int, dz: int) -> Dictionary:
	var c := can_step(dx, dz)
	if not c["ok"]:
		return c
	if space == "world":
		_leave_print(heir)
	_heir_from = heir
	heir += Vector2i(dx, dz)
	if space == "world" and GameWalls.shut_now(d) and GameWalls.shuts(heir.x, heir.y) and not GameWalls.shuts(_heir_from.x, _heir_from.y):
		var line := _text("let_through", {"heir": d.heir.name})
		log.append({"kind": "gate", "text": line})
		drop_news.append({"kind": "gate", "text": line})
	_stride_on()
	_pay_step()
	_arrive()
	if GameBoat.aboard(d):
		GameBoat.muster(self)   # those aboard come along with every tile
	GameTravel.after_step(self)   # a pin the heir has come to comes off
	refresh()
	if GameDelve.in_mine(self):
		GameDelve.arrive(self)
	elif GameUnderworld.here(self):
		GameUnderworld.arrive(self)
	elif space != "world":
		_dungeon_arrive()
		_notice_traps()
	return {"ok": true, "why": ""}


## Walking into a place's ground (a town or the wilds round an anchor) is arriving there: the family's place becomes it, as a
## journey on the map would make it, but with no years spent (the open world has its own clock), no arrival event and no dice.
## The place is marked visited and its quests told. Leaving it for open ground changes nothing: the family is still at the last
## place walked into. Only on the ground of the open world.
func _arrive() -> void:
	if space != "world" or heir_y != GameBuild.SURFACE:
		return
	var area := GameSpaces.space(GameSpaces.at_tile(heir.x, heir.y))
	var place := str(area.get("place", ""))
	if bool(area.get("far", false)):   # a town of the far world: no place of the text game, so nothing of the family's changes, but its name is told once a visit
		if place != _far_told:
			_far_told = place
			log.append({"kind": "arrive", "text": GameFarPlaces.text("arrived", {"heir": d.heir.name, "place": str(area["name"])})})
		return
	_far_told = ""
	if place == "" or place == str(d.world.location) or GameWorld.place(place).is_empty():
		return
	var dest: Dictionary = GameWorld.place(place)
	var first: bool = place not in d.world.visited
	d.world.visit(place)
	var line := _text("arrived", {"heir": d.heir.name, "place": str(dest["name"])})
	log.append({"kind": "arrive", "text": line})
	if first:
		log.append({"kind": "arrive", "text": GameMessages.text("life", "no_one_walked", {"house": d.dynasty_name, "dest": dest["name"], "description": dest.get("description", "")})})
	var msgs: Array = []
	d.quests.on_arrive(d, place, msgs)
	dead_along = false
	GameUndeadWelcome.on_arrive(d, place, msgs)   # a town's guards turn the dead away or ask a toll (nothing for a house with none)
	GameRules.fire(d, "arrive", msgs)   # a mod's rules on arriving (nothing at all with none)
	for m in msgs:
		log.append({"kind": "arrive", "text": str(m)})
	arrived = place


## The place the heir has just walked into, until the screen has said so (runtime only).
var arrived := ""
var _far_told := ""   # the far town the heir was last told of (runtime only)
var landed := 0       # times the heir was set down somewhere at once (a flight, a coach, a waygate): the screen draws its view whole (runtime only)


## The crowd settings must make sense: a share above 0 and up to 1, a safe distance of 0 or more, at least one creature at a time and one
## appearing at a time.
static func validate() -> Array:
	var bad: Array = []
	var s: Dictionary = data()["settings"]
	for k in ["spawn_share", "spawn_safe", "max_creatures", "spawn_burst"]:
		if not s.has(k):
			bad.append("sandbox.json: settings.%s is missing" % k)
	if not bad.is_empty():
		return bad
	if float(s["spawn_share"]) <= 0.0 or float(s["spawn_share"]) > 1.0:
		bad.append("sandbox.json: spawn_share must be above 0 and at most 1")
	if float(s["spawn_safe"]) < 0.0 or float(s["spawn_safe"]) > float(s["radius"]):
		bad.append("sandbox.json: spawn_safe must be 0 up to the spawn radius")
	if int(s["max_creatures"]) < 1 or int(s["spawn_burst"]) < 1:
		bad.append("sandbox.json: max_creatures and spawn_burst must be at least 1")
	for k in ["spawn_rest_seconds", "spawn_town_margin"]:
		if not s.has(k) or typeof(s[k]) not in [TYPE_INT, TYPE_FLOAT] or float(s[k]) < 0.0:
			bad.append("sandbox.json: settings.%s must be a number of 0 or more" % k)
	bad.append_array(GameLevels.validate())
	bad.append_array(GameSmoke.validate())
	for k in ["minimap_radius", "minimap_reads", "minimap_ms", "trip_warm_tiles", "trip_cells", "trip_cells_far", "opening_ms", "arrive_tiles"]:
		var v: Variant = (data()["view"] as Dictionary).get(k)
		if typeof(v) not in [TYPE_INT, TYPE_FLOAT] or float(v) <= 0.0:
			bad.append("sandbox.json: view.%s must be a number above 0" % k)
	var mm: Variant = data().get("minimap")
	if typeof(mm) != TYPE_DICTIONARY:
		bad.append("sandbox.json: minimap (the colours of a town's buildings, wall and gates) is missing")
	else:
		for k in ["building", "city_wall", "gate"]:
			var col: Variant = (mm as Dictionary).get(k)
			if typeof(col) != TYPE_ARRAY or (col as Array).size() != 3:
				bad.append("sandbox.json: minimap.%s needs a colour [r, g, b]" % k)
	return bad


## The world-clock second before which `refresh` spawns nothing new: set when a fight ends (runtime only, never saved).
var rest_until := 0.0


## Whether a tile is inside a town: within the town's wall ring (plus `spawn_town_margin`), on its cleared ground or in any area's
## ground (GameSpaces.at_tile). Nothing spawns there.
static func in_town(x: int, z: int) -> bool:
	if GameWalls.cleared(x, z):
		return true
	for place in GameWalls.walled():
		var a := GameWorldGen.anchor(str(place))
		if Vector2(x - int(a["x"]), z - int(a["z"])).length() <= GameWalls.radius(str(place)) + float(setting("spawn_town_margin")):
			return true
	if GameWalls.in_far_ring(x, z, float(setting("spawn_town_margin"))):
		return true   # a walled far town's ring (GameFarPlaces with town plans)
	var id := GameSpaces.at_tile(x, z)
	return id != GameSpaces.root_id() and not GameSpaces.open_ground(id)


## The band id of a creature of `level` against the heir (trivial, easy, even, hard or deadly).
func con(level: int) -> String:
	return GameLevels.con(level, d.heir.level)


## The level of a creature agent, 0 for one made without a level (a dungeon's: its fights keep the old rules).
static func level_of(a: Dictionary) -> int:
	return int(a.get("level", 0))


var spawn_asks := 0   # tiles whose land was asked for a creature so far (tests: the work of a step)


## Spawns the creatures the world has in the square round the heir and lets go of those far behind.
func refresh() -> void:
	if space != "world":
		return   # nothing lives or spawns indoors
	GameFarPlaces.follow(d.seed_value, heir.x, heir.y)   # the far world's places round the heir (nothing at home: only the blocks the heir is in and beside)
	if not GameWorldGen.in_home(heir.x, heir.y):
		var come_to := GameFarTravel.note_visit(d, heir.x, heir.y)   # a far place walked into is the family's to find on the map
		for line in GameFarLife.arrive(d, come_to):   # (and what the house's quests have to do there)
			log.append({"kind": "arrive", "text": str(line)})
	GameSettle.sync_world(self)   # what has gone up or come down in the family's settlements (one comparison; nothing with no kingdom)
	GameKingdom.note_at(d, heir.x, heir.y)   # whose prices the heir pays out here (nothing with no kingdom)
	if storey() == 0:
		for lm in GameWildsSites.discover_near(d, heir.x, heir.y):
			log.append({"kind": "site", "text": GameWilds.text("found", {"heir": d.heir.name, "name": GameWildsSites.called(lm)})})
		for line in GameDelve.discover_near(d, heir.x, heir.y):   # cave mouths in the hills (GameDelve)
			log.append({"kind": "site", "text": str(line)})
		for line in GameFarDungeons.discover_near(d, heir.x, heir.y):   # the door of a far dungeon
			log.append({"kind": "site", "text": str(line)})
		for gid in GameGates.discover_near(d, heir.x, heir.y):
			log.append({"kind": "site", "text": GameGates.text("gate_found", {"heir": d.heir.name, "name": GameGates.name_of(str(gid))})})
		GameGates.tend(d)
	GameWalls.note_wicket(d, heir)
	var night := GameDay.is_night(d)
	var radius := int(setting("radius"))
	var kept: Array = []
	for a in creatures:
		if _distance(a, heir) <= radius + int(setting("keep")):
			kept.append(a)
	creatures = kept
	_occupied.clear()
	for a in creatures:
		_occupied[_key(int(floor(float(a["x"]))), int(floor(float(a["z"]))))] = true
	GameSeaLife.refresh(self, GameBoat.aboard(d), radius)   # the sea creatures round the boat, none ashore
	# What the ground would spawn is thinned out: only `spawn_share` of the tiles that roll a creature keep it (a roll keyed on the tile,
	# so the same ground always holds the same few), none starts within `spawn_safe` of the heir, no more than `max_creatures`
	# live at once, and no more than `spawn_burst` appear at a time (the rest come in as the heir walks on), the ones the tile rolls favour first. Nothing here draws the dynasty's dice.
	var share := float(setting("spawn_share"))
	var safe := float(setting("spawn_safe"))
	var room := int(setting("max_creatures")) - creatures.size()
	if room <= 0 or d.world_seconds < rest_until:
		return   # a full crowd, or the breather after a fight: nothing new comes
	var found: Array = []   # [roll, x, z, id]
	var shut_now := GameWalls.shut_now(d)
	var keep_roll := RandomNumberGenerator.new()
	for dz in range(-radius, radius + 1):
		for dx in range(-radius, radius + 1):
			var x := heir.x + dx
			var z := heir.y + dz
			var k := _key(x, z)
			if _occupied.has(k) or not GameWorldGen.in_world(x, z):
				continue
			if Vector2(dx, dz).length() < safe:
				continue
			keep_roll.seed = hash([d.seed_value, "spawn_share", x, z])   # (the thinning first: it is a hash of the tile, and asking the land what it holds costs a hundred times as much)
			var r := keep_roll.randf()
			if r >= share:
				continue
			spawn_asks += 1
			var id := GameSpawn.spawn_at(d, x, -1, z, 0, night)
			if id == "":
				continue
			if not bool(GameBehaviour.params(id)["flier"]) and not GameBehaviour.ground_walkable(d, x, z, shut_now, true):
				continue   # a ground creature does not start inside a tree, a wall or a building it could never walk out of
			if in_town(x, z) or GameSmoke.covers(d, float(x) + 0.5, float(z) + 0.5) or GameCamp.covers(self, float(x) + 0.5, float(z) + 0.5):
				continue   # none within a town's walls or cleared ground, none in a smoke pot's cloud and none in a camp fire's ring
			found.append([r, x, z, id])
	found.sort_custom(func(p, q): return p[0] < q[0])
	for i in mini(mini(room, int(setting("spawn_burst"))), found.size()):
		var f: Array = found[i]
		var agent := GameBehaviour.new_agent(next_uid, str(f[3]), float(f[1]) + 0.5, float(f[2]) + 0.5)
		agent["level"] = GameLevels.level_for(d, int(f[1]), int(f[2]))   # its own level, a pure function of the seed, the tile and the heir's level (GameLevels)
		GameBeastLife.born(self, agent)
		creatures.append(agent)
		next_uid += 1
		_occupied[_key(int(f[1]), int(f[2]))] = true


## How the weather scales the seconds between the heir's steps on foot: 1 in clear weather, above 1 in snow (data/world/weather_effects.json).
## A mount quickens it and a heavy load slows it (GameCarry.pace). The sandbox screen multiplies its walk and run pace by it; nothing else in the open world's rules does.
func step_pace() -> float:
	return _ground_pace() if GameBoat.aboard(d) else _ground_pace() * GameCarry.pace(d.heir) * GameSneak.pace(self)   # a heavy load slows the feet everywhere (a boat carries it), and so does sneaking


## The part of `step_pace` the ground and the saddle make: the weather's and the mount's.
func _ground_pace() -> float:
	return GameWeatherFx.walk_mult(d) * GameMount.pace(self) if space == "world" else GameMount.pace(self)   # (1 indoors; below, a mount that comes along)


## Real seconds of the clock still covered by the last step paid by distance (a tile walked by hand on the open world's ground costs
## travel_time.json's `walk` days, at the mount's pace): while it lasts, `feed_clock` lets the real-time clock move the day on but no
## years, so a step is never paid twice. Runtime only, never saved.
var foot_hold := 0.0
var sea_met: Dictionary = {}   # tiles of water whose sea creature has shown itself: {"x,z": the slot} (GameSeaLife.refresh); runtime only
var _foot_lines: Array = []   # what the years a step paid brought (a birthday, a season), for the next feed_clock to hand the screen


## A tile walked on the open world's ground pays its days (GameTravelTime's `walk`, times the mount's pace) on the world clock, and the
## real time the step takes (sandbox.json `walk_seconds`, the road's and the weather's pace) is held from the real-time clock's years.
## Indoors, in a mine and upstairs the real-time clock goes on as ever; the underworld is ground to walk over, and pays as the open world's
## does, on foot or in the saddle. Draws no dice (whole years pass through pass_time as ever).
func _pay_step() -> void:
	if GameUnderworld.here(self) and GameClock.running(d):
		var burden := GameCarry.pace(d.heir) * GameSneak.pace(self)
		var ride := GameMount.pace(self)
		GameClock.feed(d, GameTravelTime.seconds_of(GameTravelTime.ride_days_per_tile(ride) * burden), _foot_lines, false)
		foot_hold = float(setting("walk_seconds")) * ride * burden
		return
	if space != "world" or storey() > 0 or not GameClock.running(d):
		return
	if GameBoat.aboard(d):   # under sail: the boat's days a tile, at the hull's pace
		GameClock.feed(d, GameTravelTime.seconds_of(GameBoat.step_days(d)), _foot_lines, false)
		foot_hold = float(setting("walk_seconds")) * GameBoat.pace(GameBoat.kind_of(d)) * GameWeatherFx.walk_mult(d)
		return
	var pace := GameMount.pace(self)
	var load_pace := GameCarry.pace(d.heir) * GameSneak.pace(self)   # (worked out once: it weighs the whole pack)
	GameClock.feed(d, GameTravelTime.seconds_of(GameTravelTime.ride_days_per_tile(pace) * load_pace), _foot_lines, false)   # (the day keeps real time: feed_clock moves it)
	foot_hold = float(setting("walk_seconds")) * GameRoads.pace_for(self) * _ground_pace() * load_pace


## Feeds the world clock `real` seconds of play (the screen, every frame; a realm's flow scales it): the years of the part not covered by
## a step just paid by distance (`foot_hold`), and the day all of it. Returns the messages of whatever the world lived through, the
## steps' first.
func feed_clock(real: float) -> Array:
	var out: Array = _foot_lines
	_foot_lines = []
	if not is_finite(real) or real <= 0.0:
		return out
	var flow := time_flow()
	var walked := clampf(foot_hold, 0.0, real)
	foot_hold = maxf(0.0, foot_hold - real)
	GameClock.feed_day(d, walked * flow)
	return GameClock.feed(d, (real - walked) * flow, out)


## Steps taken in a row on the open world (a pause of GameMount's gap_seconds of world time, or going indoors, starts it again): a
## mount warms up to its pace over it. Runtime only, never saved.
var stride := 0
var _stride_at := -1000000.0


func _stride_on() -> void:
	if space != "world" and not GameUnderworld.here(self):
		stride = 0
		return
	if d.world_seconds - _stride_at > float(GameMount.setting("gap_seconds")):
		stride = 0
	stride += 1
	_stride_at = d.world_seconds
	if not GameMount.riding(self).is_empty():
		GameMount.train_step(d)   # each step ridden teaches the mount a little


## The tiles the heir has crossed in snow, newest last, as {x, z, at (world seconds)}: only the look (the screen draws them), never saved.
var prints: Array = []


## Notes a footprint on the tile the heir leaves, when the weather leaves them.
func _leave_print(from: Vector2i) -> void:
	if not GameWeatherFx.prints_now(d):
		if not prints.is_empty():
			prints.clear()
		return
	prints.append({"x": from.x, "z": from.y, "at": d.world_seconds})
	var keep := int(GameWeatherFx.setting("max_prints"))
	if prints.size() > keep:
		prints = prints.slice(prints.size() - keep)


## The interior whose door is on the tile the heir stands on ("" when there is none): a dungeon's door on the open world, a
## town service's or the family house's in its town. Only from the open world's ground floor.
func door_here() -> String:
	if space != "world" or storey() > 0:
		return ""
	return GameSpaces.interior_at(heir.x, heir.y)


## Goes in by the door the heir stands at: the heir is on the interior's floor at its entrance, the open world waits. {ok, text}.
func enter() -> Dictionary:
	var id := door_here()
	if id == "":
		return {"ok": false, "text": _text("no_door")}
	var cells := GameInterior.cells(id)
	if cells.is_empty():
		return {"ok": false, "text": _text("no_door")}
	outside = heir
	walk_goal = GameTravel.NONE
	space = id
	interior = GameDungeons.walk_cells(id, d) if GameDungeons.is_dungeon(id) else cells
	heir = GameInterior.entry()
	route = []
	denizens = _spawn_denizens(id) if GameDungeons.is_dungeon(id) else []
	if GameDungeons.is_dungeon(id):
		companions = _seat_companions()
		d.noticed_traps = {}
	fight_foes = []
	walkers_in()
	var line := _text("entered", {"heir": d.heir.name, "place": str(GameSpaces.space(id).get("name", id)).to_lower()})
	if GameFarDungeons.is_far(str(GameSpaces.space(id).get("place", ""))):
		line = _text("entered", {"heir": d.heir.name, "place": GameDungeonFloors.title(id)})
		var haul := GameDelve.haul_cart(d)   # (ore an older save left in the cart of the cave that was here goes home)
		if haul != "":
			log.append({"kind": "door", "text": haul})
	log.append({"kind": "door", "text": line})
	return {"ok": true, "text": line}


## Goes out by the entrance, back to the door on the open world. {ok, text}.
func leave() -> Dictionary:
	if GameDelve.in_mine(self):
		return GameDelve.leave(self)
	if space == "world":
		return {"ok": false, "text": _text("no_door")}
	if GameUnderworld.here(self):
		var by := GameUnderworld.usable(self)
		return GameUnderworld.leave(self, str(by["id"])) if str(by.get("kind", "")) == "way" else {"ok": false, "text": _text("no_exit")}
	if heir != GameInterior.entry():
		return {"ok": false, "text": _text("no_exit")}
	if GameDungeonFloors.floor_of(space) > 1:   # the way in of a lower floor is the stairs up
		return GameDungeonFloors.use(self)
	return go_out(_text("left", {"heir": d.heir.name}))


## Out of the interior the heir is in, from wherever on it they stand, back to the door on the open world; `line` is told. {ok, text}.
func go_out(line: String) -> Dictionary:
	var from_dungeon := GameDungeons.is_dungeon(space) or GameUnderworld.here(self)
	space = "world"
	interior = {}
	denizens = []
	fight_foes = []
	if from_dungeon:   # the party comes out with the heir, to stand beside the door
		companions = GameCompanions.agents_for(d, float(outside.x) + 0.5, float(outside.y) + 0.5)
	heir = outside
	route = []
	refresh()
	walkers_out()
	log.append({"kind": "door", "text": line})
	return {"ok": true, "text": line}


## Up or down a dungeon's stairs (GameDungeonFloors.use): onto the floor `id` at `at`, the party and the followers beside the heir. What was
## opened or killed on either floor stays so (`dungeon_marks`), and the traps noticed on this visit are remembered.
func change_floor(id: String, at: Vector2i, line: String) -> Dictionary:
	space = id
	interior = GameDungeons.walk_cells(id, d)
	heir = at
	route = []
	fight_foes = []
	denizens = _spawn_denizens(id)
	companions = _seat_companions()
	walkers_in()
	log.append({"kind": "door", "text": line})
	return {"ok": true, "text": line}


## The refusal for using a gate from where the heir is, or "": a fight, indoors, upstairs.
func gate_block() -> String:
	if d.battle != null or not d.pending_event.is_empty():
		return GameGates.text("refuse_fight")
	if space != "world":
		return GameGates.text("refuse_inside")
	if storey() > 0 or heir_y != GameBuild.SURFACE:
		return GameGates.text("refuse_up")
	return ""


## Stands at a gate and steps through it to another gate of its road (`dest` a gate id) or into the realm it is the door of (`dest` "realm:<id>"):
## the charge of a flickering arch is paid, the trip takes world-clock seconds by distance (GameClock.feed, so the years run as they always do),
## and the heir comes out on the open tile in front of the far gate with the companions who follow beside them, the creatures of the old place
## left behind and the new place arrived at (`_arrive`). No dice of the dynasty's are drawn. {ok, text, lines?}.
func step_through(gate: String, dest: String) -> Dictionary:
	if not GameGates.has(gate):
		return {"ok": false, "text": GameGates.text("no_gate")}
	var block := gate_block()
	if block != "":
		return {"ok": false, "text": block}
	if GameGates.near(d, heir.x, heir.y) != gate:
		return {"ok": false, "text": GameGates.text("far", {"heir": d.heir.name})}
	var plan := GameGates.travel_plan(d, gate, dest)
	if not bool(plan["ok"]):
		return {"ok": false, "text": str(plan["why"])}
	var paid := GameGates.pay_charge(d, plan["charge"])
	var lines: Array = GameClock.feed(d, float(plan["seconds"]))
	if d.state != "life":   # the years of the trip ended the heir's life: the screen shows the succession
		return {"ok": true, "text": paid, "lines": lines, "ended": true}
	var line := ""
	if dest.begins_with("realm:"):
		line = _enter_realm(gate, dest.substr(6))
	else:
		var f := GameGates.front_of(d, dest)
		creatures = []
		_occupied.clear()
		route = []
		heir = f
		heir_y = GameBuild.SURFACE
		landed += 1
		_seat_followers()
		refresh()
		_arrive()
		line = GameGates.text("stepped", {"heir": d.heir.name, "name": GameGates.name_of(gate), "dest": GameGates.name_of(dest), "place": GameGates.place_name(d, dest)})
	if paid != "":
		line += " " + paid
	log.append({"kind": "site", "text": line})
	d._say(line)
	return {"ok": true, "text": line, "lines": lines}


## The companions who follow come with the heir and stand beside them; one who holds a post (stay, guard, gather) keeps it.
func _seat_followers() -> void:
	var fresh := GameCompanions.agents_for(d, float(heir.x) + 0.5, float(heir.y) + 0.5)
	var out: Array = []
	for a in fresh:
		var id := str(a["id"])
		var kept: Dictionary = {}
		for old in companions:
			if str(old["id"]) == id and GameCompanions.order_of(d, id) != GameCompanions.FOLLOW:
				kept = old
		out.append(kept if not kept.is_empty() else a)
	companions = out


## Through a realm's gate into its arrival ground (GameGates.arrival_cells): a small walled clearing of the realm with the return gate on the
## tile the heir comes in on. The way back is the interior's usual way out, `leave()`, and it always works.
func _enter_realm(gate: String, realm: String) -> String:
	outside = GameGates.front_of(d, gate)
	space = GameGates.realm_space(realm)
	interior = GameGates.arrival_cells(realm)
	heir = GameInterior.entry()
	route = []
	denizens = _realm_wildlife(realm)
	fight_foes = []
	walkers_in()
	return GameGates.text("realm_in", {"heir": d.heir.name, "name": GameGates.name_of(gate), "realm": GameRealms.name_of(realm)})


## The realm the heir is in ("" on the open world or in an ordinary interior).
func realm_here() -> String:
	return GameGates.realm_of_space(space)


## How fast the clock the heir lives by runs: the realm's flow while they are in a realm's arrival ground, else 1 (the screen scales what it feeds
## GameClock by this, so the time goes through pass_time as ever).
func time_flow() -> float:
	var r := realm_here()
	return 1.0 if r == "" else float(GameRealms.flow({"in_realm": r}))


## The creatures that stand on a realm's floor as agents (GameGates.arrival_creatures), each with a level of its own (a hash of the seed and its cell, the
## heir's level and a danger of 1) and the keys the party's code reads of a dungeon's creatures (`room` never a room the heir stands in, `boss` false).
func _realm_wildlife(realm: String) -> Array:
	var out: Array = []
	for h in GameGates.arrival_creatures(d, realm):
		var a := GameBehaviour.new_agent(next_uid, str(h["id"]), float(h["x"]) + 0.5, float(h["z"]) + 0.5)
		a["level"] = GameLevels.level_at(d.seed_value, 9000 + int(h["x"]), 9000 + int(h["z"]), d.heir.level, 1.0)
		a["room"] = "floor"
		a["boss"] = false
		a["key"] = "%s:%d" % [realm, next_uid]
		next_uid += 1
		out.append(a)
	return out


## A tick on a realm's floor: its wildlife act (GameBehaviour, kept on the floor's cells, seeing the heir anywhere in the clearing), the party follows, and a
## hunter that reaches the heir starts a fight. Dice are the behaviour's own (a hash), never the dynasty's.
func _realm_tick() -> void:
	if d.battle != null or d.state != "life":
		return
	if not denizens.is_empty():
		var view := {"targets": [{"x": heir_point().x, "z": heir_point().y}], "night": false, "walkable": func(x: float, z: float) -> bool: return GameInterior.passable(interior, floori(x), floori(z))}
		var moved := GameBehaviour.step_all(denizens, view, d.seed_value, tick)
		for i in moved.size():
			if not GameInterior.passable(interior, floori(float(moved[i]["x"])), floori(float(moved[i]["z"]))):
				moved[i]["x"] = denizens[i]["x"]   # a flier does not go through a wall
				moved[i]["z"] = denizens[i]["z"]
		denizens = moved
	_dungeon_companions()
	_realm_contact()


## A creature of the floor in `chase` that reaches the heir fights them, with the others hunting within `contact_join` (up to `contact_max`): the open world's
## kind of fight (GameDynasty.start_encounter with each creature's own level). They are taken off the floor until it is over.
func _realm_contact() -> bool:
	if GameCreative.peaceful(d):
		return false   # a creative house founded peaceful is never set on
	var me := heir_point()
	var first := -1
	for i in denizens.size():
		var a: Dictionary = denizens[i]
		if str(a["mode"]) == "chase" and Vector2(float(a["x"]), float(a["z"])).distance_to(me) <= float(GameRealmLife.setting("contact_range")):
			first = i
			break
	return first >= 0 and begin_realm_fight(first)


## Begins the fight with one of the realm floor's creatures, whatever it was doing.
func begin_realm_fight(first: int) -> bool:
	if first < 0 or first >= denizens.size():
		return false
	var realm := realm_here()
	var me := heir_point()
	var ids: Array = []
	var gone: Array = []
	var levels: Array = []
	var keys: Array = []
	for i in denizens.size():
		var a: Dictionary = denizens[i]
		if ids.size() >= int(setting("contact_max")):
			break
		if i == first or (str(a["mode"]) == "chase" and Vector2(float(a["x"]), float(a["z"])).distance_to(me) <= float(setting("contact_join"))):
			ids.append(str(a["id"]))
			levels.append(level_of(a))
			keys.append(["realm", realm, str(a["key"])])
			gone.append(a)
	var fight := d.start_encounter(ids, "", 1.0, levels, keys)
	if fight == null:
		return false
	d.mark_map_fight()   # a fight on the map: its own years (GameDynasty.map_fight)
	d.sandbox_escape = {"x": outside.x, "z": outside.y, "space": space}
	for a in gone:
		denizens.erase(a)
	fight_foes = gone
	var names: Array = fight.enemies.map(func(e): return str(e["name"]))
	log.append({"kind": "fight", "text": _text("contact", {"foes": GameMessages.text("life", "list_comma").join(names), "heir": d.heir.name})})
	return true


## After a fight on a realm's floor: a win counts for the warden's errand and the creatures stay dead until the heir comes again; a flight or a defeat puts
## them back where they stood and the heir at the way in.
func _after_realm_fight(foes: Array) -> void:
	var realm := realm_here()
	if d.last_result == "victory":
		for a in foes:
			for line in GameRealmLife.on_kill(d, realm, str(a["id"])):
				log.append({"kind": "quest", "text": str(line)})
	else:
		for a in foes:
			a["x"] = float(a["home_x"])
			a["z"] = float(a["home_z"])
			a["mode"] = "idle"
			a["target"] = {}
			denizens.append(a)
		heir = GameInterior.entry()
		companions = _seat_companions()
		walkers_in()
		log.append({"kind": "fight", "text": _text("escaped", {"heir": d.heir.name})})


## Use on a realm's floor away from the way in: the warden's errand, or the relic the errand sent the heir for. {} when neither is near.
func _realm_use() -> Dictionary:
	var realm := realm_here()
	var r := {}
	if GameRealmLife.warden_near(realm, heir.x, heir.y):
		r = GameRealmLife.talk(d, realm)
	elif GameRealmLife.relic_near(d, realm, heir.x, heir.y).x > -1000:
		r = GameRealmLife.take_relic(d, realm, heir.x, heir.y)
	if not r.is_empty():
		log.append({"kind": "talk", "text": str(r["text"])})
	return r


## Casts one of the heir's spells wherever they walk, out of a fight: {ok, text, kind}. With no `use` it is a heal, a cure or a blessing
## (GameCasting.self_cast); else one of the uses of a fighting spell (GameFieldSpells), aimed at `dir` (the way the heir faces).
func cast(id: String, use: String = "", dir: Vector2i = Vector2i.ZERO) -> Dictionary:
	if d.battle != null or d.state != "life":
		return {"ok": false, "text": GameFieldSpells.text("fight"), "kind": ""}
	var r := {}
	if use == "":
		r = GameCasting.self_cast(d, id)
	else:
		var at := GameFieldSpells.spot(self, dir)
		var why := GameFieldSpells.refusal(self, at, use)
		r = GameFieldSpells.apply(d, id, use, at) if why == "" else {"ok": false, "text": why, "kind": "field"}
	log.append({"kind": "dungeon" if GameDungeons.is_dungeon(space) else "spell", "text": str(r["text"])})
	if not bool(r["ok"]) or use == "":
		return r
	dirty.append_array(r["dirty"])
	if r.has("opened"):
		var oc: Vector2i = r["opened"]
		interior[GameInterior.key(oc.x, oc.y)] = "door"
	if use == "kindle":
		GameFieldSpells.light_fire(self)
	elif r.has("to"):
		_cross_ice(r["to"], int(r["tiles"]))
	if space == "world":
		GamePath.sync(path_cache, d)   # what is cleared no longer blocks the companions' routes
	return r


## Whether the heir is out on the boat (GameFieldSpells: no fire, ice or ward from her deck).
func aboard() -> bool:
	return GameBoat.aboard(d)


## The heir and those with them walk over the ice, each tile paid as a step on foot.
func _cross_ice(to: Vector2i, tiles: int) -> void:
	cancel_walk()
	for _i in tiles:
		_pay_step()
	if d.state != "life":
		return
	heir = to
	companions = GameCompanions.agents_for(d, heir_point().x, heir_point().y)
	kept_walkers = []   # (put beside the heir again on the next tick)
	dead_walkers = dead_walkers.filter(func(a: Dictionary) -> bool: return str(a["state"]) == "wait")   # (so are the raised dead who came along)
	_arrive()
	refresh()


## Coming in to a notice board is reading it: the clerk is spoken to at once, and the screen opens the board.
func _read_board(r: Dictionary) -> Dictionary:
	if not bool(r["ok"]) or space == "world":
		return r
	for p in GamePeople.in_space(space):
		if str(p["open"]) == "board":
			var t := GamePeople.talk(d, space, p)
			log.append({"kind": "talk", "text": str(t["text"])})
			return t
	return r


## The Use action: out by the entrance of an interior; on the open world, in by a door, else what the room the heir stands in
## lets them do (a bedroom the family built: rest). {ok, text}.
func use() -> Dictionary:
	var by := GameAttack.beside(self) if space != "world" else {}
	if not by.is_empty():   # a hostile creature at arm's length, in a dungeon, a cave, a realm or the underworld
		return attack(by)
	if GameUnderworld.here(self):
		return GameUnderworld.use(self)
	if GameUnderworld.at_gateway(self):   # the cell where the mine broke through
		return GameUnderworld.enter(self, "shaft")
	if GameDelve.in_mine(self):
		return GameDelve.use(self)
	if space != "world":
		var stairs := GameDungeonFloors.use(self)   # a dungeon's stairs, or the way out at its bottom
		if not stairs.is_empty():
			return stairs
		if heir != GameInterior.entry():
			var realm_use := _realm_use() if realm_here() != "" else {}
			if not realm_use.is_empty():
				return realm_use
			var p := GamePeople.near(space, heir.x, heir.y)
			if not p.is_empty():
				var t := GamePeople.talk(d, space, p)
				t.merge(_counter_quest(), true)   # (a keeper with a quest for the heir says so before the shop opens)
				log.append({"kind": "talk", "text": str(t["text"])})
				return t
			var rested := GameGoal.home_rest(self)   # the family house's bedroom: use it to rest (the guided start teaches it)
			if not rested.is_empty():
				return rested
			var kin := GameFamilyHome.beside(d, space, heir)   # one of the heir's own family, at home
			if not kin.is_empty():
				var kt := GameFamilyHome.talk(d, kin, GameDay.hour(d))
				log.append({"kind": "talk", "text": str(kt["text"])})
				return kt
			var trap := GameDungeons.disarm_target(d, space, heir.x, heir.y)   # a noticed trap beside the heir comes first
			if not trap.is_empty():
				return disarm(str(trap["id"]))
			var thing := GameDungeons.thing_near(space, heir.x, heir.y, d)
			if not thing.is_empty():
				var u := GameDungeons.use_thing(d, space, thing)
				log.append({"kind": "dungeon", "text": str(u["text"])})
				if u.has("opened"):   # a door unlocked: it can be walked through now
					var oc: Vector2i = u["opened"]
					interior[GameInterior.key(oc.x, oc.y)] = "door"
				if u.has("cleared"):   # a captive freed, who leaves
					var cc: Vector2i = u["cleared"]
					interior[GameInterior.key(cc.x, cc.y)] = "floor"
				for c in u["dirty"]:
					dirty.append(c)
				if str(thing["type"]) == "lock" and not bool(u["ok"]) and GameFieldSpells.spell_for(d, "break") != "":
					u["text"] = "%s %s" % [u["text"], GameFieldSpells.text("hint_break", {"spell": GameCasting.spell(GameFieldSpells.spell_for(d, "break"))["name"]})]
				return u
		return leave()
	var foe := GameAttack.beside(self) if storey() == 0 else {}
	if not foe.is_empty():   # a hostile creature at arm's length comes before any door
		return attack(foe)
	if door_here() != "":
		return _read_board(enter())
	if GameUnderworld.at_head(self):
		return GameUnderworld.enter(self, "shaft")   # a mine that has broken through: all the way down (Dig goes into the mine)
	if storey() == 0 and not GameDelve.entrance_at(d, heir.x, heir.y).is_empty():
		return GameDelve.enter(self)   # down the family's mine, or into a cave mouth
	var held := GameQuestRoad.use(self)   # a captive a notice asks to be freed: the fight with those who hold them
	if not held.is_empty():
		return held
	if storey() == 0:
		var mast := GameAirship.mast_near(heir.x, heir.y, d)
		if mast != "":   # a town's mooring mast: the screen opens the airship panel (AirshipPanel); the world waits
			var ml := GameAirship.mast_line(d, mast)
			log.append({"kind": "site", "text": ml})
			return {"ok": true, "text": ml, "open": "airship", "town": mast}
		var who := GameTalk.beside(d, heir, GameDay.hour(d))
		if not who.is_empty():
			var t := GameNpcQuests.talk(d, who)   # (one with a quest for the heir speaks of that, and of nothing else first)
			var asks := not t.is_empty()
			if not asks:
				t = GameTalk.talk(d, who, GameDay.hour(d))
			var gift := "" if asks else GameTownMemory.thank(d, who)   # one who owes the heir thanks gives them something, once
			if gift != "":
				t["text"] = str(t["text"]) + " " + gift
				t["bare"] = str(t["bare"]) + " " + gift
			log.append({"kind": "talk", "text": str(t["text"])})
			return t
		var stall := GameNightLife.stall_near(d, heir.x, heir.y)   # the day's market stall: its trader's panel
		if not stall.is_empty() and not _sign_nearer(stall):
			var st := GameNightLife.stall_use(d, stall)
			log.append({"kind": "site", "text": str(st["text"])})
			return st
		var mstall := GameTownLife.stall_near(d, heir.x, heir.y)   # a town's market day: its stalls in the square
		if not mstall.is_empty() and not _sign_nearer(mstall):
			var mt := GameTownLife.stall_use(mstall)
			log.append({"kind": "site", "text": str(mt["text"])})
			return mt
		var ft := GameFestival.use(d, heir.x, heir.y)   # a town's festival: a stand in the square, or the feast fire
		if not ft.is_empty():
			log.append({"kind": "site", "text": str(ft["text"])})
			return ft
	var u := GameBuild.room_use(d, heir.x, heir.y, heir_y)
	if u.is_empty() and storey() == 0:
		var roadside := GameRoadside.use(self)   # the camp fire, a caravan's wares, a signpost to read
		if not roadside.is_empty():
			return roadside
	if u.is_empty():
		var trial_site := GameTrials.site_near(d, heir.x, heir.y) if storey() == 0 else {}
		if not trial_site.is_empty():   # a trial's master, at its site: the screen opens the Trials panel
			var spoke := GameTrials.site_use(d, str(trial_site["id"]))
			log.append({"kind": "site", "text": str(spoke["text"])})
			return spoke
		var gate := GameGates.near(d, heir.x, heir.y) if storey() == 0 else ""
		if gate != "":   # a waygate: the screen opens its panel (GatePanel); the world waits
			GameGates.tend(d)
			var gt := GameGates.hint(d, heir.x, heir.y)
			log.append({"kind": "site", "text": gt})
			return {"ok": true, "text": gt, "open": "gate", "gate": gate}
		var sleeper := GameWorldLegends.use(self) if storey() == 0 else {}   # a legend asleep in its lair: asked once, then woken
		if not sleeper.is_empty():
			return sleeper
		var site := GameWildsSites.near(d, heir.x, heir.y) if storey() == 0 else {}
		if not site.is_empty():
			var r := GameWildsSites.use(d, site)
			log.append({"kind": "site", "text": str(r["text"])})
			if r.has("fight"):   # searching sprang the guards
				begin_landmark_fight(site, r["fight"])
			elif r.has("door"):   # an explored cave leads on: the heir comes out on the dungeon's door tile
				heir = Vector2i(int(r["door"]["x"]), int(r["door"]["z"]))
				route = []
				refresh()
			return r
		var farm := GameFarmland.use(self) if storey() == 0 else {}   # a farm that feeds a town: the farmer (FarmPanel), or the raiders on it
		if not farm.is_empty():
			return farm
		if GameBoat.owned(d) and storey() == 0 and (GameBoat.aboard(d) or GameBoat.launch_tile(self) != GameBoat.NONE):   # the water's edge, or the water itself: the screen opens the boat's panel
			var bl := GameBoat.text("panel_aboard" if GameBoat.aboard(d) else "panel_ashore", {"heir": d.heir.name, "ship": GameBoat.ship_name(d), "hull": GameBoat.hull_name(GameBoat.kind_of(d))})
			log.append({"kind": "site", "text": bl})
			return {"ok": true, "text": bl, "open": "boat"}
		if storey() == 0 and GameBoat.ferry_here(self):   # a ferry landing, for a heir with no boat: the same panel lists the passages
			var fl := GameBoat.text("ferry_line")
			log.append({"kind": "site", "text": fl})
			return {"ok": true, "text": fl, "open": "boat"}
		if not GameFishing.spot(d, heir.x, heir.y).is_empty():   # the bank of a sea, lake or river: the screen opens the fishing panel
			return fish()
		return {"ok": false, "text": GameBuild.text("nothing_to_use")}
	match str(u["kind"]):
		"keep":
			return {"ok": true, "text": GameBuild.text("kennel_holds", {"places": GameBuild.kennel_places(d), "kept": d.roster.size(), "cap": GameRoster.cap(d)})}
		"craft":
			# The screen opens the workshop for it (GameCraft with forge "home"); nothing changes here.
			return {"ok": true, "text": GameBuild.text("forge_lit"), "open": "workshop", "forge": "home"}
		"room":
			# What a room is for (GameRooms): the screen opens its panel; nothing changes here.
			return {"ok": true, "text": GameRooms.lead(d, str(u["type"])), "open": "room", "room": str(u["type"])}
		"rest":
			var msgs := d.rest_for(float(u["years"]))
			for m in msgs:
				log.append({"kind": "rest", "text": str(m)})
			return {"ok": true, "text": str(msgs[0]) if not msgs.is_empty() else ""}
	return {"ok": false, "text": GameBuild.text("nothing_to_use")}


## Whether a signpost to read stands nearer the heir than a town's stall does: Use reads it then.
func _sign_nearer(stall: Dictionary) -> bool:
	var off := Vector2(float(int(stall["x"]) - heir.x), float(int(stall["z"]) - heir.y)).length()
	return not GameRoads.post_near(d, heir_point().x, heir_point().y, minf(GameRoads.setting("read_reach"), off - 0.01)).is_empty()


## What stands at a point of the open world, for the screen to name when it is clicked: {kind, name}, or {} for bare ground. The
## nearest of the heir, a creature, a companion, someone out of doors, a landmark of the wilds and a building of a town, within
## `name_reach` tiles (sandbox.json). Pure: nothing changes and no die is drawn.
func name_at(fx: float, fz: float) -> Dictionary:
	if GameUnderworld.here(self):
		var mount := GameUnderMount.name_at(self, fx, fz)
		return mount if str(mount.get("kind", "")) == "heir" else GameAttack.name_below(self, fx, fz)
	if space != "world":
		return GameAttack.name_below(self, fx, fz)
	var reach := float(setting("name_reach"))
	var here := Vector2(fx, fz)
	var found := {"best": {}, "dist": reach + 1.0}   # (a lambda changes what it is handed, not the variables around it)
	var consider := func(kind: String, nm: String, x: float, z: float, slack: float = 0.0, id: String = "", level: int = 0, more: Dictionary = {}):
		var dist := maxf(0.0, Vector2(x, z).distance_to(here) - slack)
		if dist <= reach and dist < float(found["dist"]) and nm != "":
			found["dist"] = dist
			found["best"] = {"kind": kind, "name": nm, "id": id}
			if level > 0:
				found["best"]["level"] = level   # a creature's own level and how it stands against the heir's
				found["best"]["con"] = con(level)
			(found["best"] as Dictionary).merge(more)   # which one it is (`uid`, and the `site` it lives at), for GameAttack
	consider.call("heir", d.heir.name, float(heir.x) + 0.5, float(heir.y) + 0.5)
	if storey() == 0:
		for s in GameNightLife.stalls_in(d, Rect2i(floori(fx) - 2, floori(fz) - 2, 5, 5)):
			consider.call("person", GameNightLife.text("trader"), float(s["x"]) + 0.5, float(s["z"]) + 0.5)
		for ms in GameTownLife.stalls_in(d, Rect2i(floori(fx) - 2, floori(fz) - 2, 5, 5)):
			consider.call("person", GameTownLife.text("trader"), float(ms["x"]) + 0.5, float(ms["z"]) + 0.5)
	for a in creatures:
		var def := {}
		for c in GameData.creatures:
			if str(c["id"]) == str(a["id"]):
				def = c
		consider.call("creature", str(def.get("name", a["id"])), float(a["x"]), float(a["z"]), 0.0, str(a["id"]), level_of(a), {"uid": a["uid"]} if GameBeastLife.word(a) == "" else {"uid": a["uid"], "doing": GameBeastLife.word(a)})
	if storey() == 0:
		for lm in GameWildsSites.within(d, fx, fz, reach + 6.0):   # those who live at a ruin or a camp
			for a in GameWildsFights.dwellers(d, lm, GameDay.hour(d)):
				consider.call("creature", str(GameCombat.creature_def(str(a["id"])).get("name", a["id"])), float(a["x"]), float(a["z"]), 0.0, str(a["id"]), 0, {"uid": a["uid"], "site": str(lm["id"])})
		for a in GameWorldLegends.agents(self):   # the legends asleep in their lairs
			consider.call("creature", str(a["name"]), float(a["x"]), float(a["z"]), 0.8, str(a["id"]), int(a["level"]), {"uid": a["uid"], "site": a["site"]})
		for a in GameFarmland.agents(self):   # a farm's animals, or the raiders on it
			consider.call("creature" if str(a["farm"]) == "raider" else "animal", str(GameCombat.creature_def(str(a["id"])).get("name", a["id"])), float(a["x"]), float(a["z"]), 0.0, str(a["id"]), 0, {"uid": a["uid"], "site": a["site"]})
	for a in GameHomeGuard.raiders(self):   # those come to raid the home, or a town of the house's
		consider.call("raider", str(GameHomeGuard.named(self, a)["name"]), float(a["x"]), float(a["z"]), 0.0, str(a["id"]), level_of(a), {"uid": str(a["uid"])})
	for a in companions:
		var nm := ""
		for m in d.party.members:
			if str(m["id"]) == str(a["id"]):
				nm = str(m.get("name", a["id"]))
		consider.call("companion", nm, float(a["x"]), float(a["z"]), 0.0, str(a["id"]))
	if storey() == 0:
		for w in GameVillagers.walkers_near(d, fx, fz, reach + 1.0, GameDay.hour(d)) + GameTownAlarm.watch_out(d, fx, fz, reach + 1.0):
			consider.call("person", str(w["job"]), float(w["x"]), float(w["z"]))
		if found["best"].is_empty():   # the ground itself, named only when no one stands on it
			for lm in GameWildsSites.within(d, fx, fz, reach + 2.0):
				consider.call("landmark", GameWildsSites.name_of(lm), float(lm["x"]) + 0.5, float(lm["z"]) + 0.5, 0.5)
		for w in GameQuestRoad.people(self, fx, fz, reach + 1.0):   # those the heir escorts, or is asked to free
			consider.call(str(w["job_id"]), str(w["job"]), float(w["x"]), float(w["z"]))
		GameRoadside.consider(self, fx, fz, reach, consider)   # a signpost, a caravan, the camp
		if found["best"].is_empty():   # a standing tree, named by its species so the thing menu can offer to fell it
			var tx := floori(fx)
			var tz := floori(fz)
			if GameWorldGen.in_world(tx, tz) and not GameWoods.is_down(d, tx, tz) and GameBuild.kind_at(d, tx, GameBuild.SURFACE, tz) == "":
				var sp := GameWoods.species_at(d, tx, tz)
				if sp != "":
					consider.call("tree", GameWoods.name_of(sp), float(tx) + 0.5, float(tz) + 0.5, 0.5, sp)
		if found["best"].is_empty():
			var b := GameTown.at(int(floor(fx)), int(floor(fz)))
			if not b.is_empty():
				consider.call("building", _building_name(b), fx, fz)
		if found["best"].is_empty():   # open water, named so the thing menu can offer to fish it
			var body := GameWorldGen.body_at(d.seed_value, int(floor(fx)), int(floor(fz))) if GameWorldGen.in_world(int(floor(fx)), int(floor(fz))) else ""
			if GameWorldGen.is_water(body):
				found["best"] = {"kind": "water", "name": GameFishing.water_name(body).left(1).to_upper() + GameFishing.water_name(body).substr(1), "id": body}
	return found["best"]


## What the heir can do with a thing `name_at` found, for the popup the mouse opens over it: [{id, label}], in the order the data
## lists them (`thing_menu` in sandbox.json, labels in `text`). A companion also offers each order but the one it has. Pure: nothing
## here is done, the screen does what an id says. Empty for what is not a thing.
func thing_actions(named: Dictionary) -> Array:
	var out: Array = []
	if named.is_empty():
		return out
	var kind := str(named.get("kind", ""))
	for id in data()["thing_menu"].get(kind, []):
		out.append({"id": str(id), "label": _text("act_" + str(id))})
	if kind in ["creature", "beast"] and not named.has("site") and GameMount.tameable(str(named.get("id", ""))):
		out.push_front({"id": "tame", "label": GameMount.text("tame")})
	if kind == "beast" and GameAttack.can(named):   # (one of the underworld's that hunts can be fought as well)
		out.push_front({"id": "attack", "label": _text("act_attack")})
	if kind == "heir" and GameFieldSpells.any(d):
		out.append({"id": "cast", "label": GameFieldSpells.text("act_cast")})
	if bool(named.get("below", false)):
		out = out.filter(func(o): return str(o["id"]) != "camp")   # (no camp is made below)
	if kind == "heir" and not GameMount.mounted(d).is_empty():
		out.append({"id": "dismount", "label": GameMount.text("dismount")})
	if kind == "companion" and d.party.has_member(str(named.get("id", ""))):
		var now := str(d.party.member(str(named["id"])).get("order", GameCompanions.FOLLOW))
		for o in GameCompanions.ORDERS:
			if o != now:
				out.append({"id": "order:" + str(o), "label": _text("act_order", {"order": GameCompanions.order_name(str(o))})})
	return out


## Does what a companion's order action says (`order:<order>` for the thing's id): {ok, text}.
func give_order(named: Dictionary, action: String) -> Dictionary:
	if str(named.get("kind", "")) == GameTraffic.HERD:
		return GameTraffic.act(self, named, action)
	if not action.begins_with("order:") or str(named.get("kind", "")) != "companion":
		return {"ok": false, "text": ""}
	return GameCompanions.set_order(d, str(named.get("id", "")), action.trim_prefix("order:"))


func _building_name(b: Dictionary) -> String:
	var kind := str(b["kind"]).replace("_", " ").capitalize()
	return kind


## The people who have spoken first today (their id -> the day) and when anyone last did (the world clock's seconds): runtime only,
## so a new visit may be greeted again. The decision itself is GameTalk's, a pure function of the seed, the person, the day and the tile.
var talk_seen := {}
var talk_last := GameTalk.NEVER


## Someone out in the town calls out to the heir (GameTalk.greeting): {who, text (their words), line (with their job), offers} and the
## greeting is noted, or {} when nobody does. Never indoors, upstairs, in a fight or with the heir fallen; the screen also holds it off
## while a panel is open.
func greeting() -> Dictionary:
	if storey() > 0 or d.battle != null or d.state != "life":
		return {}
	var g := _quest_call()   # (somebody with a quest for the heir comes before any other word)
	if not g.is_empty():
		quest_seen[str(g["who"]["id"])] = GameNpcQuests.note_of(d, str(g["stage"]))
		quest_last = GameDay.seconds(d)
	elif space == "world":
		g = GameTalk.greeting(d, heir, GameDay.hour(d), talk_seen, talk_last)
	if g.is_empty():
		return {}
	talk_seen[str(g["who"]["id"])] = GameDay.day_number(d)
	talk_last = GameDay.seconds(d)
	log.append({"kind": "talk", "text": str(g["line"])})
	return g


## Who has called out about a quest (their id -> the day and the stage: GameNpcQuests.note_of), when anyone last did, and the keepers whose
## quest the heir has put off (their id -> the day): runtime only.
var quest_seen := {}
var quest_last := GameTalk.NEVER
var put_off := {}


func _quest_call() -> Dictionary:
	if space == "world":
		return GameNpcQuests.greeting(d, heir, quest_seen, quest_last)
	if GameDay.seconds(d) - quest_last < GameNpcQuests.setting("call_gap"):
		return {}
	var who := GameNpcQuests.keeper(d, space)
	var stage := "" if who.is_empty() else GameNpcQuests.sign_of(d, str(who["id"]))
	if stage == "" or quest_seen.get(str(who["id"]), "") == GameNpcQuests.note_of(d, stage) or Vector2(float(who["x"]), float(who["z"])).distance_to(Vector2(heir) + Vector2(0.5, 0.5)) > GameNpcQuests.setting("call_counter"):
		return {}
	return GameNpcQuests.calls(d, who)


## Word of a festival near the heir, once a day (GameFestival.news): the line, "" for none. Out in the open world only, never in a fight.
func festival_news() -> String:
	if space != "world" or storey() > 0 or d.battle != null or d.state != "life":
		return ""
	var line := GameFestival.news(d, heir)
	if line != "":
		log.append({"kind": "talk", "text": line})
	return line


## What the keeper of the shop the heir is in says of a quest of theirs (GameNpcQuests.talk), {} for none, or one the heir has put off today: then the
## shop opens as ever.
func _counter_quest() -> Dictionary:
	var who := GameNpcQuests.keeper(d, space)
	if who.is_empty() or GameNpcQuests.sign_of(d, str(who["id"])) == "" or int(put_off.get(str(who["id"]), -1)) == GameDay.day_number(d):
		return {}
	return GameNpcQuests.talk(d, who)


## A rival house met in the town the heir is in (GameRivals.meet): its line, kept in the log and the house's record, once per rival and
## span of days; {} when nobody is met. Never indoors, upstairs, in a fight or with the heir fallen. A keyed hash, no dice.
func rival_meeting() -> Dictionary:
	if space != "world" or storey() > 0 or d.battle != null or d.state != "life":
		return {}
	var m := GameRivals.meet(d, d.world.location, GameDay.day_number(d))
	if not m.is_empty():
		log.append({"kind": "talk", "text": str(m["line"])})
	return m


## Climbs from where the heir stands: `dir` -1 up (the cell must be stairs and the one above something to stand on), +1 down
## (the cell below must be stairs). The build level follows the heir. {ok, why}.
func climb(dir: int) -> Dictionary:
	if GameDelve.in_mine(self):
		return GameDelve.climb(self, dir)
	if space != "world":
		return {"ok": false, "why": _text("indoors")}
	var ground := GamePath.world_ground(d)
	var mover: Dictionary = GamePath.data()["movers"]["walker"]
	var here := Vector3i(heir.x, heir_y, heir.y)
	if dir < 0:
		if not GamePath._is_stairs(ground, here):
			return {"ok": false, "why": _text("no_stairs")}
		var up := Vector3i(heir.x, heir_y - 1, heir.y)
		if heir_y - 1 < GameBuild.top_y() or not GamePath.passable(ground, up, mover):
			return {"ok": false, "why": _text("stairs_blocked")}
		heir_y -= 1
	else:
		var below := Vector3i(heir.x, heir_y + 1, heir.y)
		if heir_y >= GameBuild.SURFACE or not GamePath._is_stairs(ground, below):
			return {"ok": false, "why": _text("stairs_bottom")}
		heir_y += 1
	route = []
	build_level = storey()
	var line := _text("climbed_up", {"heir": d.heir.name, "n": storey()}) if dir < 0 else (_text("climbed_down", {"heir": d.heir.name}) if storey() == 0 else _text("climbed_part", {"heir": d.heir.name, "n": storey()}))
	log.append({"kind": "climb", "text": line})
	return {"ok": true, "why": "", "text": line}


## If the floor the heir stands on has gone, they drop to the ground (to the nearest tile they can stand on, if a wall is there).
func check_footing() -> void:
	if heir_y == GameBuild.SURFACE:
		return
	var ground := GamePath.world_ground(d)
	var mover: Dictionary = GamePath.data()["movers"]["walker"]
	var cell := Vector3i(heir.x, heir_y, heir.y)
	if GamePath.passable(ground, cell, mover) and not GamePath._built_kind(ground, cell).is_empty():
		return
	heir_y = GameBuild.SURFACE
	build_level = 0
	route = []
	if not GamePath.passable(ground, Vector3i(heir.x, GameBuild.SURFACE, heir.y), mover):
		for r in range(1, 5):
			for dz in range(-r, r + 1):
				for dx in range(-r, r + 1):
					if maxi(absi(dx), absi(dz)) == r and GamePath.passable(ground, Vector3i(heir.x + dx, GameBuild.SURFACE, heir.y + dz), mover):
						heir += Vector2i(dx, dz)
						log.append({"kind": "climb", "text": _text("fell", {"heir": d.heir.name})})
						refresh()
						return
	log.append({"kind": "climb", "text": _text("fell", {"heir": d.heir.name})})


## A heir left over water or on a tree (a flying mount ridden there and then given up, or gone) is set down on the nearest
## ground a walker can stand on.
func check_landing() -> void:
	if space != "world" or storey() > 0 or GameMount.flying(self) or GameBoat.aboard(d):
		return
	var ground := GamePath.world_ground(d)
	var walk := {"water": false, "ignore_blocks": false}
	if GamePath.passable(ground, Vector3i(heir.x, GameBuild.SURFACE, heir.y), walk):
		return
	for r in range(1, int(GameMount.setting("land_radius")) + 1):
		for dz in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if maxi(absi(dx), absi(dz)) == r and GamePath.passable(ground, Vector3i(heir.x + dx, GameBuild.SURFACE, heir.y + dz), walk):
					heir += Vector2i(dx, dz)
					route = []
					log.append({"kind": "mount", "text": GameMount.text("landed", {"h": d.heir.name})})
					refresh()
					return


## Tries to tame the nearest wild creature of `species` (GameMount.tame): {ok, tamed, text}; the words go to the log.
func tame(species: String) -> Dictionary:
	var r := GameMount.tame(self, species)
	if str(r["text"]) != "":
		log.append({"kind": "mount", "text": str(r["text"])})
	return r


## Gets down from the mount, unless the heir is in the air over somewhere they cannot stand: {ok, text}.
func dismount() -> Dictionary:
	if GameMount.mounted(d).is_empty():
		return {"ok": false, "text": ""}
	if GameMount.flying(self) and not GamePath.passable(GamePath.world_ground(d), Vector3i(heir.x, GameBuild.SURFACE, heir.y), {"water": false, "ignore_blocks": false}):
		return {"ok": false, "text": GameMount.text("no_land")}
	return {"ok": true, "text": GameMount.dismount(d)}


## One tick of the open world: the creatures act, then the companions (told of the creatures near them), and their events
## go to the log.
func step(ticks: int = 1) -> void:
	for _i in ticks:
		tick += 1
		GameSneak.mind(self)
		for line in GameFieldSpells.tick(d):
			log.append({"kind": "spell", "text": str(line)})
		if tick % GameFamilyHome.NOTE_TICKS == 0:
			GameFamilyHome.note(self)   # (home, or away from it: the family speaks of a long absence)
		if space != "world":
			if realm_here() != "":
				_realm_tick()
			elif GameDelve.in_mine(self):
				GameDelve.tick(self)
			elif GameUnderworld.here(self):
				GameUnderLife.tick(self)
			else:
				_dungeon_tick()
			GameAttack.tick(self)   # (what the heir is going after, below)
			_walk_floor()
			continue   # the open world is outside: its creatures and companions wait
		check_footing()
		check_landing()
		GameWalls.note_wicket(d, heir)   # (night may have fallen while they stood in the street)
		GameSettle.sync_world(self)   # (as in refresh: a year may have turned, or a hall been ordered)
		GameDeadWalk.note(self, false, GameBoat.aboard(d))
		if tick % GameTraffic.TOLD_TICKS == 0:
			var word := GameTraffic.news(self)
			if word != "":
				log.append({"kind": "talk", "text": word})
				drop_news.append({"text": word, "kind": "news", "bad": true})   # (the screen toasts it)
		if tick % int(GameFarmland.setting("note_ticks")) == 0 and d.world_gen >= GameFarmland.GEN:
			GameFarmland.follow(self)   # the fields follow the season, and show it when raiders come
			var raid := GameFarmland.news(self)
			if raid != "":
				log.append({"kind": "talk", "text": raid})
				drop_news.append({"text": raid, "kind": "news", "bad": true})
		if tick % int(GameWorldLegends.setting("note_ticks")) == 0:
			var lair := GameWorldLegends.news(self)
			if lair != "":
				log.append({"kind": "talk", "text": lair})
				drop_news.append({"text": lair, "kind": "news", "bad": true})
		_take_drops()
		_woods_grow()
		GameCamp.tick(self)   # a camp burns out, or is struck when the heir has walked far from it
		var night := GameDay.is_night(d)
		var threats := _threats()
		if GameSmoke.clear_if_out(d):
			log.append({"kind": "smoke", "text": GameSmoke.text("thinned")})
		var hidden := GameSmoke.covers(d, heir_point().x, heir_point().y)   # a heir inside the cloud is not seen from outside it
		var cview := GameWeatherFx.apply(d, GameBehaviour.world_view(d, [] if hidden else [{"x": heir_point().x, "z": heir_point().y}], night))   # with the weather's sight, speeds and shelter
		if not creatures.is_empty():
			cview["notice"] = GameSneak.view(self)   # they must see the heir, and stand a moment under a ! before they charge
			creatures = GameBeastLife.step(self, cview)   # (GameBehaviour.step_all, and those who sleep, brawl or have lost their leader)
			GameSneak.tell(self)
		creatures = _smoke_drives(creatures, cview)
		if GameFieldSpells.active(d, "repel"):
			creatures = _spell_drives(creatures, cview)
		GameTownAlarm.tick(self)   # a town's guards see one of them, and go for it; its people hurry indoors (a glance at a dictionary with none by a town)
		if _contact() or GameAttack.tick(self):
			return
		if _landmark_approach() or GameFarmland.meet(self):
			return
		if not GameTownGuard.tick(self, GameBoat.aboard(d)):   # a host before a town of the house's while the heir is by: its watch goes out to meet it
			GameHomeGuard.tick(self, GameBoat.aboard(d))   # a raid on the home while the heir is there: the guards go out to meet it
		companions = GameCompanions.reconcile(d, companions, heir_point().x, heir_point().y)
		GamePath.sync(path_cache, d)
		var ground := GamePath.world_ground(d)
		var router := GamePath.cached_router(ground, path_cache)
		var follow_view := GameCompanions.view(d, heir_point().x, heir_point().y, threats, router, ground, path_cache)
		var out := GameCompanions.step_all(d, companions, follow_view, tick)
		companions = out["agents"]
		kept_walkers = GameCreatureAllies.reconcile_walkers(d, kept_walkers, heir_point().x, heir_point().y)   # the kept creatures sent along walk behind too
		GameBoat.muster(self)   # those who sail with the heir are in the boat (or step ashore with them)
		if not GameBoat.aboard(d):
			kept_walkers = GameCreatureAllies.step_walkers(d, kept_walkers, follow_view)
		if GameQuestRoad.step(self, follow_view):   # and those the heir escorts, whom an ambush may wait for
			return
		_walk_dead(follow_view)   # and so do the raised dead, or wait outside the walls
		for e in out["events"]:
			if str(e["type"]) == "engage":
				_guard_fights(e)
				continue
			log.append({"kind": "companion", "text": GameCompanions.event_text(e)})
			if str(e.get("type", "")) == "gathered":
				dirty.append(Vector2i(int(e["x"]), int(e["z"])))
		var keep_lines := int(setting("log_lines"))
		if log.size() > keep_lines:
			log = log.slice(log.size() - keep_lines)


## Tiles whose look has changed since the screen last drew them (a node gathered, a shaft dug), for it to redraw (runtime only).
var dirty: Array = []


## The whole world year the felled trees near the heir were last looked at (runtime only): when it turns, their tiles are redrawn, so a
## stump that has become a sapling, or a sapling a tree, shows it.
var _woods_year := -1


func _woods_grow() -> void:
	if d.felled.is_empty() or int(d.world.year) == _woods_year:
		return
	var first := _woods_year < 0
	_woods_year = int(d.world.year)
	if first:
		return
	for c in GameWoods.tiles_near(d, heir.x, heir.y, int(GameWoods.setting("redraw_radius"))):
		dirty.append(c)


## The companions' step cache (runtime only): their routes are found once for each (from, to) while the ground holds.
var path_cache := GamePath.new_cache()


## The cache's line for a pathing readout.
func path_line() -> String:
	return GamePath.cache_line(path_cache)


## A guard is at the creature it went out to meet (`engage`): they fight (GameCompanions.duel). A win drives the creature out of
## the world (the next `refresh` may bring another of its place back) and the family gets a share of its gold; a loss leaves the
## guard hurt and resting at their post (`rest_until`) and the creature where it is; a guard too hurt to fight says so and rests.
func _guard_fights(e: Dictionary) -> void:
	var at := Vector2(float(e["x"]), float(e["z"]))
	var hit := -1
	var best := INF
	for i in creatures.size():
		var a: Dictionary = creatures[i]
		var dist := Vector2(float(a["x"]), float(a["z"])).distance_to(at)
		if dist < best and dist <= 1.0:
			best = dist
			hit = i
	if hit < 0:
		return
	var id := str(e["id"])
	var r := GameCompanions.duel(d, id, str(creatures[hit]["id"]), tick)
	if r.is_empty():
		return
	var name := str(d.party.member(id).get("name", id))
	var foe := str(r["foe"]).to_lower()
	for c in companions:
		if str(c["id"]) == id and (not bool(r["won"])):
			c["rest_until"] = tick + int(GameCompanions.setting("guard_rest_ticks"))
	if bool(r["refused"]):
		log.append({"kind": "guard", "text": GameCompanions.text("guard_too_hurt", {"name": name, "foe": foe})})
	elif bool(r["won"]):
		var led: Array = [creatures[hit]["uid"]]
		creatures.remove_at(hit)
		GameBeastLife.scatter(self, led, at)   # (a pack whose leader it was loses heart)
		var key := "guard_won_gold" if int(r["gold"]) > 0 else "guard_won"
		log.append({"kind": "guard", "text": GameCompanions.text(key, {"name": name, "foe": foe, "gold": int(r["gold"])})})
	else:
		log.append({"kind": "guard", "text": GameCompanions.text("guard_hurt", {"name": name, "foe": foe})})


## Plans a walk from the heir to a tile of the open world over the ground as it is now (GamePath, a walker). Sets the
## route when found and returns {ok, why, steps}; the heir then walks it one tile at a time with `walk_one`.
func set_route(target: Vector2i) -> Dictionary:
	route = []
	prey = {}   # (nor is anything hunted: GameAttack sets it again when the way is to its quarry)
	walk_goal = GameTravel.NONE   # a route of its own ends a walk in legs
	if GameUnderworld.here(self):
		return GameUnderworld.set_route(self, target)
	if space != "world":
		return {"ok": false, "why": _text("indoors"), "steps": 0}
	if storey() > 0:
		return {"ok": false, "why": _text("upstairs_route"), "steps": 0}
	if target == heir:
		return {"ok": true, "why": "", "steps": 0}
	if not GameWorldGen.in_world(target.x, target.y):
		return {"ok": false, "why": _text("edge"), "steps": 0}
	var found := GamePath.find(GamePath.world_ground(d), Vector3i(heir.x, -1, heir.y), Vector3i(target.x, -1, target.y),
		"walker", int(setting("route_nodes")))
	if not found["found"]:
		return {"ok": false, "why": _text("no_route"), "steps": 0}
	var path: Array = found["path"]
	for i in range(1, path.size()):
		route.append(Vector2i(path[i].x, path[i].z))
	return {"ok": true, "why": "", "steps": route.size()}


## Plans a walk to a tile beside `target` (a tree, which blocks its own tile): the open neighbours nearest the heir first. As `set_route`.
func route_beside(target: Vector2i) -> Dictionary:
	var spots: Array = []
	for dx in [-1, 0, 1]:
		for dz in [-1, 0, 1]:
			if dx != 0 or dz != 0:
				spots.append(target + Vector2i(dx, dz))
	spots.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		var da := Vector2(a - heir).length()
		var db := Vector2(b - heir).length()
		return da < db or (da == db and (a.x < b.x or (a.x == b.x and a.y < b.y))))
	var last := {"ok": false, "why": _text("no_route"), "steps": 0}
	for s in spots:
		if Vector2(s - target).length() > float(GameWoods.setting("reach")):
			continue
		last = set_route(s)
		if bool(last["ok"]):
			return last
	return last


## The heir takes the next tile of the route. False when there is no route or the way is now blocked (the route is dropped).
func walk_one() -> bool:
	if route.is_empty():
		return false
	var next: Vector2i = route[0]
	var r := move(next.x - heir.x, next.y - heir.y)
	if not r["ok"]:
		route = []
		GameTravel.stalled(self)   # a walk in legs is planned again (a gate has shut), or given up
		return false
	route.pop_front()
	if route.is_empty() and walk_goal != GameTravel.NONE:
		GameTravel.plan_next(self)   # the next leg of a walk in legs
	return true


## Ends any walk the heir is on: the route and the goal of a walk in legs.
func cancel_walk() -> void:
	route = []
	prey = {}
	walk_goal = GameTravel.NONE
	walk_place = ""
	walk_replans = 0


## Pins a town and walks there (GameTravel.walk): {ok, text}.
func walk_there(place_id: String) -> Dictionary:
	return GameTravel.walk(self, place_id)


## Books a coach to a town for gold (GameTravel.book): {ok, text}. Draws no dice.
func book_travel(place_id: String) -> Dictionary:
	return GameTravel.book(self, place_id)


## Boards the family's boat from the water's edge (GameBoat.board): {ok, text}.
func board_boat() -> Dictionary:
	return GameBoat.board(self)


## Steps ashore from the family's boat (GameBoat.disembark): {ok, text}.
func disembark_boat() -> Dictionary:
	return GameBoat.disembark(self)


## Sails a voyage across a strait (GameBoat.sail; `which` is a row of GameBoat.voyages or its id): {ok, text}.
func sail_boat(which: Variant) -> Dictionary:
	return GameBoat.sail(self, which)


## Sails a longer voyage (GameBoat.sail_far; a row of GameBoat.far_voyages or its id): {ok, text}.
func sail_far(which: Variant) -> Dictionary:
	return GameBoat.sail_far(self, which)


## Takes a ferry (GameBoat.take_ferry; a row of GameBoat.ferries or its id): {ok, text}.
func take_ferry(which: Variant) -> Dictionary:
	return GameBoat.take_ferry(self, which)


## Flies the family's airship from this town's mast to another town's (GameAirship.fly): {ok, text}.
func fly_airship(place_id: String) -> Dictionary:
	return GameAirship.fly(self, place_id)


## Flies the ship to dry ground near a tile of the world (GameFarTravel.fly_spot): {ok, text}.
func fly_to_spot(at: Vector2i) -> Dictionary:
	return GameFarTravel.fly_spot(self, at)


## Passes through the beacon at the town's mast to another the family has lit (GameFarTravel.beacon): {ok, text}.
func beacon_to(place_id: String) -> Dictionary:
	return GameFarTravel.beacon(self, place_id)


## Gives a companion an order (`GameCompanions.set_order`): {ok, text}.
func order(id: String, which: String) -> Dictionary:
	return GameCompanions.set_order(d, id, which)


## Gives a companion the next order in turn (GameCompanions.ORDERS, then follow again): {ok, text}.
func cycle_order(id: String) -> Dictionary:
	if not d.party.has_member(id):
		return GameCompanions.set_order(d, id, GameCompanions.FOLLOW)   # not in the party: the same refusal
	var orders: Array = GameCompanions.ORDERS
	var next: String = orders[(orders.find(GameCompanions.order_of(d, id)) + 1) % orders.size()]
	return GameCompanions.set_order(d, id, next)


## Sends a companion to a place with an order (`stay` holds it, `guard` guards it, `follow` brings them back to the heir): {ok, text}.
## The order is the party member's, as `GameCompanions.set_order` has it; where they go is the runtime agent's post.
func send_order(id: String, order: String, x: float, z: float) -> Dictionary:
	var r := GameCompanions.set_order(d, id, order)
	if r["ok"] and order != GameCompanions.FOLLOW:
		companions = GameCompanions.place(companions, id, order, x, z)
	return r


## Gives an order to everyone in the party, or to the one companion `only` (""): the lines they say.
func order_party(order: String, only: String = "") -> Array:
	var lines: Array = []
	for m in d.party.members:
		if only == "" or str(m["id"]) == only:
			var r := GameCompanions.set_order(d, str(m["id"]), order)
			lines.append(str(r["text"]))
	return lines


## The storey the build controls work on: 0 is the ground floor, 1 and up are above it (not saved; a visit starts on the ground).
var build_level := 0
var build_timber := ""   # the wood or planks the build bar pays a piece's wood in ("" draws on the stores, GameWoods.pay); runtime only


## Steps the build bar's wood on through what the stores hold (GameWoods.held), then back to "" (the stores' own order).
func cycle_timber() -> String:
	var ids: Array = [""]
	for h in GameWoods.held(d):
		ids.append(str(h["id"]))
	var i := ids.find(build_timber)
	build_timber = str(ids[(i + 1) % ids.size()])
	return build_timber


## The build bar's wood, as the button says it.
func timber_line() -> String:
	if build_timber == "" or GameCraft.have(d, build_timber) <= 0:
		return GameWoods.text("timber_auto")
	return GameWoods.text("timber_pick", {"wood": GameMaterials.name_of(build_timber), "n": GameCraft.have(d, build_timber)})


## The layer of the build level (GameBuild's y).
func build_y() -> int:
	return GameBuild.SURFACE - build_level


## The build level as the Level button says it: "ground", the storey's number, or "roof" for the layer over the top storey.
func level_name() -> String:
	if build_level == 0:
		return "ground"
	return "roof" if build_level > int(GameBuild.setting("max_storeys")) else str(build_level)


## Steps the build level up a storey, and back to the ground after the top one.
func cycle_level() -> int:
	build_level = (build_level + 1) % (int(GameBuild.setting("max_storeys")) + 2)   # the last step is the roof layer
	return build_level


## The pieces the family may build, in the data's order (wall, floor, road, door).
func build_kinds() -> Array:
	return GameBuild.pieces().keys()


## Why a piece cannot go on the tile `dx, dz` from the heir (GameBuild.check), or "" when it can.
func build_check(kind: String, dx: int, dz: int) -> String:
	if space != "world":
		return _text("indoors")
	var t := heir + Vector2i(dx, dz)
	var who := standing_problem(kind, t.x, build_y(), t.y)
	if who != "":
		return who
	return GameBuild.check(d, kind, t.x, build_y(), t.y, build_timber)


## Why a solid piece (pathing.json: a wall, furniture, a roof) cannot go in a cell because the heir or a companion stands in it, or "".
## A floor, road, door or stairs can be laid under someone's feet.
func standing_problem(kind: String, x: int, y: int, z: int) -> String:
	if not bool((GamePath.data()["built"] as Dictionary).get(kind, {}).get("solid", false)):
		return ""
	if heir.x == x and heir.y == z and heir_y == y:
		return GameBuild.text("someone_there", {"who": d.heir.name})
	if y != GameBuild.SURFACE:
		return ""
	for a in companions:
		if floori(float(a["x"])) == x and floori(float(a["z"])) == z:
			var name := str(a["id"])
			for m in d.party.members:
				if str(m["id"]) == name:
					name = str(m["name"])
			return GameBuild.text("someone_there", {"who": name})
	return ""


## Takes the piece on the tile `dx, dz` from the heir down, with its refund (GameBuild.remove): {ok, text}.
func remove_at(dx: int, dz: int) -> Dictionary:
	if space != "world":
		return {"ok": false, "text": _text("indoors")}
	var t := heir + Vector2i(dx, dz)
	var out := GameBuild.remove(d, t.x, build_y(), t.y)
	if out["ok"]:
		log.append({"kind": "build", "text": str(out["text"])})
	return out


## Mends the piece on the tile `dx, dz` from the heir (GameRepair.repair): {ok, text}.
func repair_at(dx: int, dz: int) -> Dictionary:
	if space != "world":
		return {"ok": false, "text": _text("indoors")}
	var t := heir + Vector2i(dx, dz)
	var out := GameRepair.repair(d, t.x, build_y(), t.y)
	if out["ok"]:
		log.append({"kind": "build", "text": str(out["text"])})
	return out


## Forages the nodes beside the heir (GameForage): {ok, text}. Not indoors or upstairs.
func forage() -> Dictionary:
	if space != "world":
		return {"ok": false, "text": GameForage.text("indoors")}
	if storey() > 0:
		return {"ok": false, "text": GameForage.text("upstairs")}
	var out := GameForage.forage(d, heir.x, heir.y)
	if out["ok"]:
		var worms := GameFishing.bait_find(d, int(out["x"]), int(out["z"]))   # bait for the rod, on dice keyed on the node (a line for the screen only)
		if worms > 0:
			out["text"] = "%s %s" % [out["text"], (GameFishing.text("worms_one", {"heir": d.heir.name}) if worms == 1 else GameFishing.text("worms", {"heir": d.heir.name, "n": worms}))]
		log.append({"kind": "forage", "text": str(out["text"])})
		dirty.append(Vector2i(int(out["x"]), int(out["z"])))
	return out


## Fells a tree (GameWoods.chop): the one at `target` when it stands within reach of the heir, else the nearest one in reach. Not
## indoors, upstairs or in a fight. {ok, text, x, z, lines, ended?}: the tile goes to `dirty` (a stump now), the line to the log; the
## seconds it took ran on the world clock, and `ended` says those years ended the heir's life. Never called by the autopilot.
func chop(target: Vector2i = GameWorldGen.NOWHERE) -> Dictionary:
	if space != "world":
		return {"ok": false, "text": GameWoods.text("indoors")}
	if storey() > 0:
		return {"ok": false, "text": GameWoods.text("upstairs")}
	if d.battle != null:
		return {"ok": false, "text": GameWoods.text("fight")}
	var at := target
	if GameWorldGen.is_nowhere(at) or Vector2(at - heir).length() > float(GameWoods.setting("reach")) or GameWoods.species_at(d, at.x, at.y) == "":
		var t := GameWoods.nearest(d, heir.x, heir.y)
		if t.is_empty():
			return {"ok": false, "text": GameWoods.text("no_tree")}
		at = Vector2i(int(t["x"]), int(t["z"]))
	var out := GameWoods.chop(d, at.x, at.y)
	if out["ok"]:
		log.append({"kind": "chop", "text": str(out["text"])})
		dirty.append(at)
		GamePath.sync(path_cache, d)   # the felled tile no longer blocks the companions' routes
		if d.state != "life":
			out["ended"] = true
	return out


## Fishing from the bank (GameFishing): {ok, text, open: "fishing", spot} when the heir has a rod and water within reach, else why not.
## Nothing is drawn or changed here; the screen opens the panel, which casts.
func fish() -> Dictionary:
	if space != "world":
		return {"ok": false, "text": GameFishing.text("indoors")}
	if storey() > 0:
		return {"ok": false, "text": GameFishing.text("upstairs")}
	if d.battle != null:
		return {"ok": false, "text": GameFishing.text("fight")}
	var why := GameFishing.why_not(d, heir.x, heir.y)
	if why != "":
		return {"ok": false, "text": why}
	var sp := GameFishing.spot(d, heir.x, heir.y)
	return {"ok": true, "text": GameFishing.text("bank", {"heir": d.heir.name, "water": GameFishing.water_name(str(sp["body"]))}), "open": "fishing", "spot": sp}


## Digs the cell `depth` below the surface straight under the heir (`GameMine.dig`): {ok, why, ...}.
func dig(depth: int) -> Dictionary:
	if space != "world":
		return {"ok": false, "why": _text("indoors"), "text": _text("indoors")}
	if storey() > 0:
		return {"ok": false, "why": _text("upstairs_dig"), "text": _text("upstairs_dig")}
	var out := GameMine.dig(d, GameWorldGen.MINE_SITE, heir.x, depth, heir.y)
	if out["ok"]:
		log.append({"kind": "dig", "text": _text("dug", {"depth": depth})})
		dirty.append(heir)
		var h := GameMine.hazard(d, GameWorldGen.MINE_SITE, heir.x, depth, heir.y)
		out["hazard"] = h
		if bool(h["hit"]):
			log.append({"kind": "hazard", "text": str(h["text"])})
	return out


## The Dig action of the screen. In a mine or cave: cuts the cell the heir faces (`dx`, `dz`; none is straight down).
## In the underworld: cuts the rock wall the heir faces (GameUnderDig). On the open world's ground floor: goes down the family's mine or a cave mouth on the heir's tile, else opens a mine there (GameDelve's rule).
## {ok, text, wait}.
func mine_action(dx: int, dz: int) -> Dictionary:
	if GameDelve.in_mine(self):
		return GameDelve.dig(self, dx, 0, dz)
	if GameUnderworld.here(self):
		return GameUnderDig.dig(self, dx, dz)
	if space != "world":
		return {"ok": false, "text": _text("indoors")}
	if storey() > 0:
		return {"ok": false, "text": _text("upstairs_dig")}
	if not GameDelve.entrance_at(d, heir.x, heir.y).is_empty():
		return GameDelve.enter(self)
	var o := GameDelve.open_mine(d, heir.x, heir.y)
	if o["ok"]:
		log.append({"kind": "mine", "text": str(o["text"])})
		dirty.append(heir)
	return o


## Places a piece on the tile `dx, dz` from the heir at the surface (`GameBuild.place`): {ok, text}.
func build(kind: String, dx: int, dz: int) -> Dictionary:
	if space != "world":
		return {"ok": false, "text": _text("indoors")}
	var to := heir + Vector2i(dx, dz)
	var who := standing_problem(kind, to.x, build_y(), to.y)
	if who != "":
		return {"ok": false, "text": who}
	var out := GameBuild.place(d, kind, to.x, build_y(), to.y, build_timber)
	if out["ok"]:
		log.append({"kind": "build", "text": str(out["text"])})
	return out


## The sizes of house the screen offers, [w, h] in tiles (any size from 3 by 3 can be raised by `build_house`).
func house_sizes() -> Array:
	return GameBuild.setting("house_sizes")


## The tiles a house of `w` by `h` takes with its door `dx, dz` from the heir (the tile in front of its south wall).
func house_rect(w: int, h: int, dx: int, dz: int) -> Rect2i:
	var door := heir + Vector2i(dx, dz)
	return Rect2i(door.x - (w - 1) / 2, door.y - (h - 1), w, h)


## Raises a whole house (`GameBuild.build_house`) with its door on the tile `dx, dz` from the heir: {ok, text, rect}. Ground floor
## only, outdoors.
func build_house(w: int, h: int, dx: int, dz: int) -> Dictionary:
	if space != "world":
		return {"ok": false, "text": _text("indoors"), "rect": Rect2i()}
	if build_level != 0:
		return {"ok": false, "text": _text("house_ground"), "rect": Rect2i()}
	var door := heir + Vector2i(dx, dz)
	for step in GameBuild.house_plan(w, h, door.x, door.y):
		var at: Vector3i = step["at"]
		var who := standing_problem(str(step["kind"]), at.x, at.y, at.z)
		if who != "":
			return {"ok": false, "text": GameBuild.text("house_failed", {"w": w, "h": h, "why": who}), "rect": house_rect(w, h, dx, dz)}
	var out := GameBuild.build_house(d, w, h, door.x, door.y, true, build_timber)
	out["rect"] = house_rect(w, h, dx, dz)
	if out["ok"]:
		log.append({"kind": "build", "text": str(out["text"])})
	return out


## A creature that is hunting the heir and has reached them starts a fight (GameDynasty.start_encounter), with any others that
## are hunting them within `contact_join` tiles, up to `contact_max` in all. The creatures in the fight are taken out of the
## open world. Only while no fight is on and the heir is living; returns whether one began.
## Whether a creature at (x, z) can strike the heir: within `rng` tiles and with nothing that stops a reach on the line between them
## (a wall, a tower, a building, a shut gate: `GameWalls.line_clear`), so a creature pressed against the outside of a wall cannot
## fight the heir on the other side of it. Ranged and area reach follow the same line (see docs/REACH.md).
func reaches_heir(a: Dictionary, rng: float) -> bool:
	var at := Vector2(float(a["x"]), float(a["z"]))
	if at.distance_to(heir_point()) > rng:
		return false
	return GameWalls.line_clear(at, heir_point(), GameWalls.shut_now(d), float(setting("reach_step")), Callable(), d.built)


## The creatures inside a smoke cloud give up whatever they were doing and go out of it (GameBehaviour.drive_from): no dice, and the
## mode is overridden here, after the behaviour step, so a hunter inside the cloud is a runner by the time contact is looked at.
func _smoke_drives(list: Array, view: Dictionary) -> Array:
	var c: Variant = GameSmoke.centre(d)
	if c == null:
		return list
	var out: Array = []
	for a in list:
		if str(a["mode"]) != "dead" and Vector2(float(a["x"]), float(a["z"])).distance_to(c) <= GameSmoke.radius():
			out.append(GameBehaviour.drive_from(a, c, view, float(GameSmoke.data()["drive"])))
		else:
			out.append(a)
	return out


## The wild creatures that heed the heir's ward (GameFieldSpells) turn away when they come within its radius, as from smoke: no dice.
func _spell_drives(list: Array, view: Dictionary) -> Array:
	var def := GameFieldSpells.use_def("repel")
	return list.map(func(a):
		if str(a["mode"]) != "dead" and _distance(a, heir) <= float(def["radius"]) and GameFieldSpells.wards(d, a):
			return GameBehaviour.drive_from(a, heir_point(), view, float(def["drive"]))
		return a)


## Breaks a smoke pot where the heir stands: a cloud for `smoke.seconds` of the world clock. {ok, text}. Refused indoors, upstairs, in a
## fight, with none, and while the cloud already burns here. Draws no dice.
func use_smoke() -> Dictionary:
	var h := d.heir
	var why := GameSlots.smoke(self)
	if why != "":
		return {"ok": false, "text": why}
	GameSmoke.take_one(h)
	GameSmoke.light(d, heir_point().x, heir_point().y)
	var line := GameSmoke.text("lit", {"heir": h.name})
	log.append({"kind": "smoke", "text": line})
	return {"ok": true, "text": line}


## Reads a surveyor's chart where the heir stands (GameSight.chart_at): {ok, text}; refused indoors, upstairs, in a fight, with none.
## The chart is used up; what it marks is the landmarks and waygates found and the places charted (saved as those already are).
func use_chart() -> Dictionary:
	var h := d.heir
	if space != "world":
		return {"ok": false, "text": GameSight.text("indoors")}
	if storey() > 0:
		return {"ok": false, "text": GameSight.text("upstairs")}
	if d.battle != null:
		return {"ok": false, "text": GameSight.text("fight")}
	if GameSight.take_chart(h) == "":
		return {"ok": false, "text": GameSight.text("none", {"heir": h.name})}
	var got := GameSight.chart_at(d, heir.x, heir.y)
	var n := int(got["landmarks"]) + int(got["gates"]) + int(got["places"])
	var line := GameSight.text("charted" if n > 0 else "charted_nothing", {"heir": h.name, "landmarks": got["landmarks"], "gates": got["gates"], "places": got["places"]})
	log.append({"kind": "site", "text": line})
	return {"ok": true, "text": line, "found": got}


func _contact() -> bool:
	if d.battle != null or d.state != "life" or storey() > 0 or space != "world":
		return false   # nothing reaches the heir upstairs or indoors
	if GameSmoke.covers(d, heir_point().x, heir_point().y):
		return false   # nor a heir inside a smoke cloud
	if GameCreative.peaceful(d):
		return false   # nor anyone of a creative house founded peaceful
	var me := heir_point()
	var first := -1
	for i in creatures.size():
		var a: Dictionary = creatures[i]
		if GameSeaLife.is_sea(str(a["id"])) and not GameBoat.aboard(d):
			continue   # (nothing of the sea reaches a heir ashore)
		if str(a["mode"]) == "chase" and reaches_heir(a, float(setting("contact_range"))) and not GameCamp.shields(self, a) and not GameFieldSpells.wards(d, a):
			first = i
			break
	return first >= 0 and begin_fight(first)


## What the heir is going after (GameAttack: {named, to, until}), or {}. Runtime only, never saved; any other walk forgets it.
var prey: Dictionary = {}


## The heir attacks what `name_at` named, or goes after it (GameAttack.attack): {ok, text, fight}.
func attack(named: Dictionary) -> Dictionary:
	return GameAttack.attack(self, named)


## Begins the fight with creature `first` of `creatures`, whatever it was doing, and those hunting the heir close by. `line`: what the log
## says of it, or "" for the words of a heir who was caught. False when there is no such fight.
func begin_fight(first: int, line: String = "") -> bool:
	if first < 0 or first >= creatures.size():
		return false
	var caught: Dictionary = creatures[first] if line != "" and GameSneak.unaware(self, creatures[first]) else {}   # the heir sets on one that never saw them
	sneaking = false
	var ids: Array = []
	var gone: Array = []
	var levels: Array = []   # each creature's own level (GameLevels), in the order of the ids
	var tiles: Array = []    # the tile each stood on: what its elite and its pattern are rolled on (GameVariety)
	for i in creatures.size():
		var a: Dictionary = creatures[i]
		if ids.size() >= int(setting("contact_max")):
			break
		if i == first or (str(a["mode"]) in GameBehaviour.HUNTS and reaches_heir(a, float(setting("contact_join"))) and not GameCamp.shields(self, a) and not GameFieldSpells.wards(d, a)):
			ids.append(str(a["id"]))
			levels.append(level_of(a))
			tiles.append([floori(float(a["x"])), floori(float(a["z"]))])
			gone.append(a)
	var fight := d.start_encounter(ids, "", 1.0, levels, tiles)
	if fight == null:
		return false
	d.mark_map_fight()   # a fight on the map: its own years (GameDynasty.map_fight)
	var away := _escape_tile(Vector2(float(creatures[first]["x"]), float(creatures[first]["z"])))
	var by_fire := GameCamp.escape_tile(self)   # a fight fled from ends beside the camp, when there is one
	if GameBoat.aboard(d):
		away = heir   # (the boat stays where she is: open water)
	elif not GameWorldGen.is_nowhere(by_fire):
		away = by_fire
	d.sandbox_escape = {"x": away.x, "z": away.y}
	fight_spots = gone.map(func(a): return Vector2(float(a["x"]), float(a["z"])))
	GameTownAlarm.taken(self, gone)   # (a town's guards were after it: the heir has it now)
	GameBeastLife.meet(self, fight, gone)   # (what another creature has done to one, and the leader of a pack)
	for a in gone:
		creatures.erase(a)
	var names: Array = fight.enemies.map(func(e): return str(e["name"]))
	log.append({"kind": "fight", "text": line if line != "" else _text("contact", {"foes": GameMessages.text("life", "list_comma").join(names), "heir": d.heir.name})})
	if not caught.is_empty():
		GameSneak.surprise(self, fight, [gone.find(caught)])
	return true


## The tile `escape_tiles` away from the heir on the side opposite `from` (a creature's point), stopping at the last tile on the
## way that can be stood on; the heir's own tile when there is none.
func _escape_tile(from: Vector2) -> Vector2i:
	var dir := heir_point() - from
	dir = dir.normalized() if dir.length() > 0.001 else Vector2(0, 1)
	var ground := GamePath.world_ground(d)
	var mover: Dictionary = GamePath.data()["movers"]["walker"]
	var best := heir
	for i in range(1, int(setting("escape_tiles")) + 1):
		var t := Vector2i(floori(heir_point().x + dir.x * float(i)), floori(heir_point().y + dir.y * float(i)))
		if not GameWorldGen.in_world(t.x, t.y) or not GamePath.passable(ground, Vector3i(t.x, GameBuild.SURFACE, t.y), mover):
			break
		best = t
	return best


## After a fight on the map is over: if it was fled from, the heir gets clear of it now (the record `_contact` made), else
## nothing changes. The creatures that fought are put back by the next `refresh`.
func after_fight() -> void:
	if d.battle != null:
		return
	rest_until = d.world_seconds + float(setting("spawn_rest_seconds"))   # a breather: nothing new spawns for a while after any fight
	GameBeastLife.after_fight(self)
	if fight_foes.is_empty():
		_leave_loot()   # the open ground's dead leave their spoils where they fell (a dungeon's keep the search choice)
	if d.last_xp_line != "":
		log.append({"kind": "fight", "text": d.last_xp_line})   # "+N XP" in the journal
		d.last_xp_line = ""
	if not fight_foes.is_empty() and GameDelve.in_mine(self):
		GameDelve.after_fight(self)
		return
	if not fight_foes.is_empty():
		_after_dungeon_fight()
		return
	if not fight_site.is_empty():
		_after_landmark_fight()
	if not GameTownGuard.after_fight(self):
		GameHomeGuard.after_fight(self)
	if d.sandbox_escape.is_empty():
		return
	heir = Vector2i(int(d.sandbox_escape["x"]), int(d.sandbox_escape["z"]))
	d.sandbox_escape = {}
	route = []
	refresh()
	log.append({"kind": "fight", "text": _text("escaped", {"heir": d.heir.name})})


## A won fight on the open world's ground leaves what the dead carried where they fell (GameDrops) instead of the search choice.
func _leave_loot() -> void:
	var spots := fight_spots
	fight_spots = []
	if d.last_result != "victory" or d.loot.is_empty() or space != "world" or storey() > 0:
		return
	if spots.is_empty():
		spots = [heir_point()]
	var names: Array = (d.loot.get("foes", []) as Array).map(func(f): return str(f.get("name", "")))
	if not GameDrops.scatter(d, spots, _drop_ok).is_empty():
		log.append({"kind": "drop", "text": GameDrops.text("scattered", {"foes": GameMessages.text("life", "list_comma").join(names)})})


## A tile a drop may land on: in the world and one a walker can stand on, or open water for an heir aboard.
func _drop_ok(t: Vector2i) -> bool:
	if not GameWorldGen.in_world(t.x, t.y):
		return false
	if GameBoat.aboard(d):
		return GameBoat.sail_ok(d, t.x, t.y)   # (it floats round the boat)
	return GamePath.passable(GamePath.world_ground(d), Vector3i(t.x, GameBuild.SURFACE, t.y), GamePath.data()["movers"]["walker"])


## Each tick on the open world's ground: loot within the heir's reach is taken, loot past its time is gone (never upstairs or indoors).
func _take_drops() -> void:
	if d.drops.is_empty() or space != "world" or storey() > 0 or d.state != "life":
		return
	for n in GameDrops.collect(d, heir_point(), drop_warned):
		log.append({"kind": "drop", "text": str(n["text"])})
		drop_news.append(n)


## The creatures within THREAT_NEAR tiles of the heir, as {x, z} points (the companions' threats).
func _threats() -> Array:
	var out: Array = []
	for a in creatures:
		if Vector2(float(a["x"]), float(a["z"])).distance_to(heir_point()) <= float(setting("threat_near")):
			out.append({"x": float(a["x"]), "z": float(a["z"])})
	return out


func _distance(a: Dictionary, t: Vector2i) -> float:
	return maxf(absf(float(a["x"]) - (float(t.x) + 0.5)), absf(float(a["z"]) - (float(t.y) + 0.5)))


func _key(x: int, z: int) -> String:
	return "%d,%d" % [x, z]


func _text(key: String, vals: Dictionary = {}) -> String:
	return str(data()["text"][key]).format(vals)


# ---------------------------------------------------------------- landmark fights

## The creatures that live at the landmarks round the heir, idling there now (GameWildsFights.dwellers), as agent-like dictionaries the screen draws: not in
## `creatures`, so they never chase or start a fight (the landmark's own trigger does). Only on the open world's ground, in sight (`see_range`).
func landmark_dwellers() -> Array:
	var out: Array = []
	if space != "world" or storey() > 0:
		return out
	var me := heir_point()
	for lm in GameWildsSites.within(d, me.x, me.y, float(GameWilds.setting("see_range"))):
		out.append_array(GameWildsFights.dwellers(d, lm, GameDay.hour(d)))
	out.append_array(GameWorldLegends.agents(self))   # the legends asleep in their lairs
	out.append_array(GameFarmland.agents(self))   # a farm's animals, or the raiders on it
	out.append_array(GameTraffic.agents(self))   # the season's herds going by, bandits round the house's caravan
	return out


## Each tick: the landmarks the heir has come within `range` of whose guards have not yet been set on them this visit (GameWildsFights.can_trigger), the
## first of which starts its fight. A landmark is let off `armed` once the heir is `leave_mult` times its range away, so leaving and coming back is a new
## visit (still held by the landmark's own cooldown). Nothing happens upstairs, indoors, in a fight or with the heir fallen.
func _landmark_approach() -> bool:
	if d.battle != null or d.state != "life" or storey() > 0 or space != "world" or GameCreative.peaceful(d):
		return false
	var me := heir_point()
	for id in armed.keys():
		var p := GameWildsSites.parse_id(str(id))
		if Vector2(float(p.x) + 0.5, float(p.y) + 0.5).distance_to(me) > float(GameWilds.setting("leave_mult")) * float(armed[id]):
			armed.erase(id)
	for lm in GameWildsSites.within(d, me.x, me.y, 8.0):
		var b := GameWildsFights.block(lm)
		if b.is_empty():
			continue
		var met := GameAttack.dweller_met(self, lm) if not GameSmoke.covers(d, me.x, me.y) else {}
		if not met.is_empty() and GameAttack.strike_dwellers(self, lm, _text("contact", {"foes": str(GameCombat.creature_def(str(met["id"])).get("name", met["id"])), "heir": d.heir.name})):
			return true   # walked right up to one of those who live there: seen standing there, they fight, whatever else sets them off
		if armed.has(str(lm["id"])) or not "approach" in b["triggers"]:
			continue
		if Vector2(float(lm["x"]) + 0.5, float(lm["z"]) + 0.5).distance_to(me) > GameSneak.scale(self, float(b["range"])):   # (its guards notice a heir who sneaks from nearer)
			continue
		var plan := GameWildsFights.plan(d, lm, "approach")
		if plan.is_empty():
			continue
		armed[str(lm["id"])] = float(b["range"])
		log.append({"kind": "site", "text": str(plan["text"])})
		return begin_landmark_fight(lm, plan)
	return false


## Starts the fight a landmark sends (`plan` is GameWildsFights.plan): its foes by the hunt's own rules, the heir's way clear behind them, the first blow
## theirs on an ambush unless the heir is already hurt below `surprise_min_hp`. Marks the landmark fought (its cooldown starts). Returns whether a fight began.
func begin_landmark_fight(lm: Dictionary, plan: Dictionary) -> bool:
	var keys: Array = []
	for n in (plan["foes"] as Array).size():
		keys.append([str(lm["id"]), n])
	var fight := d.start_encounter(plan["foes"], str(lm["area"]), float(plan["level_mult"]), [], keys)
	if fight == null:
		return false
	d.mark_map_fight()   # a fight on the map: its own years (GameDynasty.map_fight)
	sneaking = false
	GameWildsFights.mark_fought(d, lm)
	fight_spots = [Vector2(float(lm["x"]) + 0.5, float(lm["z"]) + 0.5)]
	fight_site = {"id": str(lm["id"]), "lm": lm, "foes": plan["foes"]}
	var away := _escape_tile(Vector2(float(lm["x"]) + 0.5, float(lm["z"]) + 0.5))
	d.sandbox_escape = {"x": away.x, "z": away.y}
	if bool(plan["ambush"]) and float(d.heir.hp) >= float(GameWilds.setting("surprise_min_hp")) * float(d.heir.max_hp()):
		fight.heir_skip = true
		log.append({"kind": "fight", "text": GameWilds.text("surprised", {"heir": d.heir.name})})
	return true


## After a landmark's fight: a win clears it and pays its bonus find; a flight or defeat leaves it as it was (its cooldown running).
func _after_landmark_fight() -> void:
	var site := fight_site
	fight_site = {}
	route = []
	if site.has("caravan"):
		GameTraffic.after_fight(self, site)
		return
	if site.has("lair"):
		GameWorldLegends.after_fight(self, site)
		return
	if site.has("farm"):
		GameFarmland.after_fight(self, site)
		return
	if site.has("quest"):
		GameQuestRoad.after_fight(self, site)
		return
	var lm: Dictionary = site["lm"]
	if d.last_result == "victory":
		for line in GameWildsFights.won(d, lm):
			log.append({"kind": "site", "text": str(line)})
		GameQuestRoad.site_won(self, lm)   # whoever was held there is free
	else:
		log.append({"kind": "site", "text": GameWildsFights.fled(d, lm)})


# ---------------------------------------------------------------- dungeons

## The creatures of a dungeon as agents (GameDungeons.inhabitants), each with its slot's key, room and boss flag.
func _spawn_denizens(id: String) -> Array:
	var out: Array = []
	for h in GameDungeons.inhabitants(d, id):
		var a := GameBehaviour.new_agent(next_uid, str(h["creature"]), float(h["x"]) + 0.5, float(h["z"]) + 0.5)
		a["key"] = str(h["key"])
		a["room"] = str(h["room"])
		a["boss"] = bool(h["boss"]) or bool(h.get("guardian", false))   # (a guardian is left to the heir, as a legend is; those who fight beside it are its lair's: GameFarDungeons.arm)
		if h.has("guardian"):
			a["guardian"] = true
		next_uid += 1
		out.append(a)
	return out


## The rooms the heir can be seen from: the one they stand in, or on a door both it joins.
func _heir_rooms() -> Array:
	var r := GameInterior.room_at(space, heir.x, heir.y)
	if r != "":
		return [r]
	var out: Array = []
	for dir in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		var n := GameInterior.room_at(space, heir.x + dir.x, heir.y + dir.y)
		if n != "" and n not in out:
			out.append(n)
	return out


func _room_walk(room: String, x: int, z: int) -> bool:
	return GameInterior.passable(interior, x, z) and GameInterior.room_at(space, x, z) == room


## A tick in a dungeon: each room's creatures act (GameBehaviour, held inside their room, seeing the heir only when the heir is in
## or at the door of that room), and a chaser that reaches the heir starts a fight.
func _dungeon_tick() -> void:
	if d.battle != null or d.state != "life":
		return
	if not GameDungeons.is_dungeon(space):
		return   # a town building or the family's house: nothing lives there and the companions wait outside
	if denizens.is_empty():
		_dungeon_companions()
		return
	var by_room := {}
	for a in denizens:
		var k := str(a["room"])
		if not by_room.has(k):
			by_room[k] = []
		by_room[k].append(a)
	var seen_in := _heir_rooms()
	var next: Array = []
	for room in by_room:
		var group: Array = by_room[room]
		var targets: Array = [{"x": heir_point().x, "z": heir_point().y}] if room in seen_in else []
		var r: String = room
		var view := {"targets": targets, "night": false, "walkable": func(x: float, z: float) -> bool: return _room_walk(r, floori(x), floori(z))}
		var moved := GameBehaviour.step_all(group, view, d.seed_value, tick)
		for i in moved.size():
			if not _room_walk(r, floori(float(moved[i]["x"])), floori(float(moved[i]["z"]))):
				moved[i]["x"] = group[i]["x"]   # a flier does not go through a wall
				moved[i]["z"] = group[i]["z"]
		next.append_array(moved)
	denizens = next
	_dungeon_companions()
	_dungeon_contact()


## A creature of the dungeon in `chase` that reaches the heir fights them: it and others of its room hunting within
## `contact_join`, up to `contact_max`, by GameDynasty.start_encounter at the dungeon's danger; a lair's boss alone, as the
## legend (GameDynasty.start_legend_at). The creatures are taken out of the room until the fight is over.
func _dungeon_contact() -> bool:
	var me := heir_point()
	var first := -1
	for i in denizens.size():
		var a: Dictionary = denizens[i]
		if str(a["mode"]) == "chase" and Vector2(float(a["x"]), float(a["z"])).distance_to(me) <= float(setting("contact_range")):
			first = i
			break
	return first >= 0 and begin_dungeon_fight(first)


## Begins the fight with one of the dungeon's creatures, whatever it was doing.
func begin_dungeon_fight(first: int) -> bool:
	if first < 0 or first >= denizens.size():
		return false
	var me := heir_point()
	var place := GameDungeons.place_of(space)
	var lead: Dictionary = denizens[first]
	var gone: Array = []
	var fight: GameBattle = null
	if bool(lead.get("guardian", false)):   # the last floor's guardian, a champion (GameDungeonFloors.guardian)
		var g := GameDungeonFloors.guardian(d, place, str(lead["key"]))
		if not g.is_empty():
			fight = d.start_champion(str(lead["id"]), int(g["level"]), g["lair"])
			lead["guardian_name"] = str(g["name"])   # (the fight's years may bring in the next one's)
		gone = [lead]
	elif bool(lead["boss"]):
		fight = d.start_legend_at(str(lead["id"]), true)
		gone = [lead]
	else:
		var ids: Array = []
		for a in denizens:
			if ids.size() >= int(setting("contact_max")):
				break
			if bool(a["boss"]) or str(a["room"]) != str(lead["room"]):
				continue
			if a == lead or (str(a["mode"]) == "chase" and Vector2(float(a["x"]), float(a["z"])).distance_to(me) <= float(setting("contact_join"))):
				ids.append(str(a["id"]))
				gone.append(a)
		fight = d.start_encounter(ids, place, GameDungeonFloors.level_mult(space), [], gone.map(func(a): return [place, str(a["room"]), str(a["key"])]))
	if fight == null:
		return false
	d.mark_map_fight()   # a fight on the map: its own years (GameDynasty.map_fight)
	d.sandbox_escape = {"x": outside.x, "z": outside.y, "space": space}
	for a in gone:
		denizens.erase(a)
	fight_foes = gone
	var names: Array = fight.enemies.map(func(e): return str(e["name"]))
	log.append({"kind": "fight", "text": _text("contact", {"foes": GameMessages.text("life", "list_comma").join(names), "heir": d.heir.name})})
	return true


## After a dungeon fight: a win kills the creatures for `foe_years` and leaves their drops (GameDungeonLoot.roll_drop); a flight
## or a defeat puts them back where they live and the heir at the way out.
func _after_dungeon_fight() -> void:
	var foes := fight_foes
	fight_foes = []
	d.sandbox_escape = {}
	route = []
	if realm_here() != "":
		_after_realm_fight(foes)
		return
	if GameUnderworld.here(self):
		GameUnderLife.after_fight(self, foes)
		return
	if space == "world" or not GameDungeons.is_dungeon(space):
		return
	var place := GameDungeons.place_of(space)
	if d.last_result == "victory":
		for a in foes:
			GameDungeons.mark(d, "k", place, str(a["key"]))
			var guards := bool(a.get("guardian", false))
			if guards:
				log.append({"kind": "dungeon", "text": GameDungeonFloors.text("guardian_falls", {"foe": str(a["guardian_name"]), "place": GameSpaces.space(space)["name"]})})
			var got := GameDungeonLoot.roll_guardian(d, place, str(a["key"])) if guards else GameDungeonLoot.roll_drop(d, place, str(a["key"]), str(a["id"]), bool(a["boss"]))
			for line in GameDungeonLoot.give(d, got) + (GameFarFinds.take(d, place, "guardian") if guards else []):
				log.append({"kind": "dungeon", "text": str(line)})
	else:
		for a in foes:
			a["x"] = float(a["home_x"])
			a["z"] = float(a["home_z"])
			a["mode"] = "idle"
			a["target"] = {}
			denizens.append(a)
		heir = GameInterior.entry()
		companions = _seat_companions()
		walkers_in()
		log.append({"kind": "fight", "text": _text("escaped", {"heir": d.heir.name})})


## The party's agents standing on the floor nearest the way in (a breadth-first walk from it), one cell each.
func _seat_companions() -> Array:
	var out := GameCompanions.agents_for(d, 0.5, 0.5, func(_x: float, _z: float) -> bool: return true)   # seated on the floor below
	var e := heir   # (the way in, or the stairs they came by)
	var seen := {e: true}
	var queue: Array = [e]
	var cells: Array = []
	while not queue.is_empty() and cells.size() < out.size():
		var c: Vector2i = queue.pop_front()
		for dir in [Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(0, -1)]:
			var n: Vector2i = c + dir
			if not seen.has(n) and GameInterior.passable(interior, n.x, n.y):
				seen[n] = true
				queue.append(n)
				cells.append(n)
	for i in out.size():
		var at: Vector2i = cells[i] if i < cells.size() else e
		out[i]["x"] = float(at.x) + 0.5
		out[i]["z"] = float(at.y) + 0.5
		out[i]["post_x"] = out[i]["x"]
		out[i]["post_z"] = out[i]["z"]
	return out


## The party in a dungeon: GameCompanions' own state machine on the dungeon's floor (their steps held to walkable cells), their
## threats the creatures of the room the heir is in (never the lair's boss). A guard that reaches one fights it (`engage`).
func _dungeon_companions() -> void:
	if companions.is_empty() and d.party.members.is_empty():
		return
	companions = GameCompanions.reconcile(d, companions, heir_point().x, heir_point().y, floor_ok)
	var rooms := _heir_rooms()
	var threats: Array = []
	for a in denizens:
		if not bool(a["boss"]) and not a.has("wild") and (str(a["room"]) in rooms or (GameUnderworld.here(self) and Vector2(float(a["x"]), float(a["z"])).distance_to(heir_point()) <= float(setting("threat_near")))):
			threats.append({"x": float(a["x"]), "z": float(a["z"])})
	var view := _floor_view(threats)
	var out := GameCompanions.step_all(d, companions, view, tick)
	companions = out["agents"]
	for a in companions:   # a regroup or a seat may land in a wall: they stand with the heir instead
		if not GameInterior.passable(interior, floori(float(a["x"])), floori(float(a["z"]))):
			a["x"] = heir_point().x
			a["z"] = heir_point().y
	for e in out["events"]:
		if str(e["type"]) == "engage":
			_dungeon_guard_fights(e)
		elif str(e["type"]) != "gathered":
			log.append({"kind": "companion", "text": GameCompanions.event_text(e)})


## Whether a point of the interior the heir is in can be stood on (a mine's floor by GameDelve's kinds, any other by GameInterior's).
func floor_ok(x: float, z: float) -> bool:
	if GameDelve.in_mine(self):
		return GameDelve.passable(interior, floori(x), floori(z))
	return GameInterior.passable(interior, floori(x), floori(z))


## The interior's floor as a ground GamePath can search (level, no water), so the followers find their way round its walls and through its
## doors as they do outdoors.
func floor_ground() -> Dictionary:
	return {"surface": func(x: int, z: int) -> Dictionary: return {"h": 0, "water": false, "biome": "plains", "block": not floor_ok(float(x), float(z))},
		"dug": func(_x: int, _y: int, _z: int) -> bool: return false, "built": {}, "max_depth": 0}


## GameCompanions' view of the floor the heir is on, for the party and the kept creatures.
func _floor_view(threats: Array = []) -> Dictionary:
	var view := GameCompanions.view(d, heir_point().x, heir_point().y, threats, null, floor_ground())
	view["indoors"] = true
	view["below"] = GameUnderworld.here(self)   # (a companion's sure-footed mount comes along there)
	view["walkable"] = floor_ok
	return view


## Whether the heir is in a town building or the family's house (not a dungeon, a mine or a realm): where a big creature does not fit.
func in_building() -> bool:
	return space != "world" and not GameDungeons.is_dungeon(space) and not GameDelve.in_mine(self) and realm_here() == "" and not GameUnderworld.here(self)


## The kinds of cell no creature comes to rest on, and those it does not rest beside (the heir uses them from there).
const KEEP_CLEAR := ["door", "exit", "stairs_down", "way_out", "mine_exit", "ladder", "ladder_up", "ladder_down"]
const KEEP_CLEAR_BESIDE := ["person", "prop", "chest", "locked"]


func _keep_clear(t: Vector2i) -> bool:
	if GameUnderworld.here(self):
		return GameUnderworld.keep_clear(self, t)
	if str(interior.get(GameInterior.key(t.x, t.y), "")) in KEEP_CLEAR:
		return true
	for dir in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		if str(interior.get(GameInterior.key(t.x + dir.x, t.y + dir.y), "")) in KEEP_CLEAR_BESIDE:
			return true
	return false


## A tick of the kept creatures on an interior's floor (GameCreatureAllies.step_floor). With none following it costs nothing.
func _walk_floor() -> void:
	if d.battle != null or d.state != "life":
		return
	if GameCreatureAllies.walkers(d).is_empty() and d.undead.is_empty():
		kept_walkers = []
		dead_inside = []
		return
	var others: Array = []
	if GameDungeons.is_dungeon(space) or realm_here() != "" or GameUnderworld.here(self):   # (the companions are on this floor only there)
		others = _tiles_of(companions)
	var view := _floor_view()
	var room := {"heir": heir, "from": _heir_from, "others": others + _tiles_of(dead_inside), "keep_clear": _keep_clear, "building": in_building()}
	kept_walkers = GameCreatureAllies.step_floor(d, kept_walkers, view, room)
	room["others"] = others + _tiles_of(kept_walkers)
	room["first"] = d.party.members.size() + kept_walkers.size()
	dead_inside = GameDeadWalk.step_floor(d, dead_inside, dead_walkers, view, room)


static func _tiles_of(agents: Array) -> Array:
	return agents.map(func(a: Dictionary) -> Vector2i: return Vector2i(floori(float(a["x"])), floori(float(a["z"]))))


## A tick of the raised dead on the open world (GameDeadWalk.step), after the companions and the kept creatures.
func _walk_dead(view: Dictionary) -> void:
	dead_walkers = GameDeadWalk.step(d, dead_walkers, view, d.party.members.size() + kept_walkers.size(), _tiles_of(companions) + _tiles_of(kept_walkers), _heir_from, GameBoat.aboard(d)) if not d.undead.is_empty() else []
	if GameBoat.aboard(d):
		GameBoat.muster(self)   # those with the heir are in the boat


## Everyone besides the party who is with the heir where the heir is now, for the screens to draw: the kept creatures and the raised dead
## (on the open world those waiting outside a town too).
func followers() -> Array:
	return kept_walkers + (dead_walkers if space == "world" else dead_inside)


## The kept creatures come onto the floor the heir has just come to (an interior, another depth of a mine, the way in after a lost
## fight), beside them; those too big for a building wait by its door.
func walkers_in() -> void:
	kept_waiting = []
	if in_building():
		kept_waiting = GameCreatureAllies.wait_outside(d, float(outside.x) + 0.5, float(outside.y) + 0.5)
		for a in kept_waiting:
			log.append({"kind": "door", "text": GameCreatureAllies.text("waits_outside", {"name": str(GameRanch.find(d, int(a["cid"])).get("name", ""))})})
		for e in d.undead:
			if not bool(e.get("waiting", false)) and GameCreatureAllies.too_big(str(e["species"])):
				log.append({"kind": "door", "text": GameCreatureAllies.text("waits_outside", {"name": str(e["name"])})})
	kept_walkers = []
	dead_inside = []
	_heir_from = heir
	_walk_floor()


## Out on the open world again: those that waited by the door are there still, and the rest stand beside the heir.
func walkers_out() -> void:
	kept_walkers = GameCreatureAllies.reconcile_walkers(d, kept_waiting, heir_point().x, heir_point().y)
	kept_waiting = []
	dead_walkers = GameDeadWalk.out_again(dead_walkers, dead_inside)
	dead_inside = []
	if not d.undead.is_empty():
		_walk_dead(GameCompanions.view(d, heir_point().x, heir_point().y))


## A guard at a creature of the dungeon: GameCompanions.duel, as on the open world. A win kills it for `foe_years` (and leaves its
## drops); a loss leaves the guard hurt and resting.
func _dungeon_guard_fights(e: Dictionary) -> void:
	var at := Vector2(float(e["x"]), float(e["z"]))
	var hit := -1
	var best := INF
	for i in denizens.size():
		var a: Dictionary = denizens[i]
		var dist := Vector2(float(a["x"]), float(a["z"])).distance_to(at)
		if not bool(a["boss"]) and dist < best and dist <= 1.0:
			best = dist
			hit = i
	if hit < 0:
		return
	var id := str(e["id"])
	var foe_a: Dictionary = denizens[hit]
	var below := GameUnderworld.here(self)
	var r := GameCompanions.duel(d, id, str(foe_a["id"]), tick, GameDungeonFloors.level_mult(space) if not below else GameUnderLife.duel_mult(d, id, foe_a))
	if r.is_empty():
		return
	var name := str(d.party.member(id).get("name", id))
	var foe := str(r["foe"]).to_lower()
	for c in companions:
		if str(c["id"]) == id and (not bool(r["won"])):
			c["rest_until"] = tick + int(GameCompanions.setting("guard_rest_ticks"))
	if bool(r["refused"]):
		log.append({"kind": "guard", "text": GameCompanions.text("guard_too_hurt", {"name": name, "foe": foe})})
	elif bool(r["won"]):
		denizens.remove_at(hit)
		var place := GameDungeons.place_of(space)
		if below:
			GameUnderworld.mark(d, "k", GameUnderworld.band(self), str(foe_a["key"]))
		else:
			GameDungeons.mark(d, "k", place, str(foe_a["key"]))
		var key := "guard_won_gold" if int(r["gold"]) > 0 else "guard_won"
		log.append({"kind": "guard", "text": GameCompanions.text(key, {"name": name, "foe": foe, "gold": int(r["gold"])})})
		for line in GameUnderFolk.on_kill(d, str(foe_a["id"])) if below else GameDungeonLoot.give(d, GameDungeonLoot.roll_drop(d, place, str(foe_a["key"]), str(foe_a["id"]), false)):
			log.append({"kind": "dungeon", "text": str(line)})
	else:
		log.append({"kind": "guard", "text": GameCompanions.text("guard_hurt", {"name": name, "foe": foe})})


## The heir tries the noticed trap beside them (GameDungeons.disarm): {ok, done, text}.
func disarm(id: String) -> Dictionary:
	var trap := GameDungeons.disarm_target(d, space, heir.x, heir.y) if d.battle == null else {}
	if str(trap.get("id", "")) != id:
		return {"ok": false, "done": false, "text": GameDungeons.text("no_trap")}
	var res := GameDungeons.disarm(d, space, id, GameCasting.ward_up(d))
	if bool(res.get("warded", false)):
		GameCasting.spend_ward(d)
	log.append({"kind": "dungeon", "text": str(res["text"])})
	if res.has("cell"):
		dirty.append(res["cell"])
	return res


## The heir looks about after a step: a trap newly seen is told and drawn, and a walk that would cross it stops.
func _notice_traps() -> void:
	for t in GameDungeons.notice(d, space, heir.x, heir.y):
		var cell := Vector2i(int(t["x"]), int(t["z"]))
		log.append({"kind": "dungeon", "text": GameDungeons.text("notices", {"h": d.heir.name, "trap": str(GameDungeons.data()["traps"][str(t["kind"])]["name"])})})
		dirty.append(cell)
		if cell in route:
			route = []


## The heir has stepped on a cell of a dungeon: a hidden trap goes off, and the cell is redrawn (it shows once sprung).
func _dungeon_arrive() -> void:
	var t := GameDungeons.step_on(d, space, heir.x, heir.y, GameCasting.ward_up(d))
	if bool(t.get("warded", false)):
		GameCasting.spend_ward(d)
	var text := str(t.get("text", ""))
	if text != "":
		log.append({"kind": "dungeon", "text": text})
		dirty.append(heir)
