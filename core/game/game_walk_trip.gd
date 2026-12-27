## A walk ordered from the map skips ahead (data/world/travel_time.json `walk` and `trip`, checked by tools/check_data.gd). The route
## is planned in legs exactly as the hand walk plans them (GameTravel.next_leg, at most `max_legs` legs), the card says how many tiles
## and how long before the family sets out (`plan`), and `go` moves the heir along it at once: the route's days (the `walk` rate a
## tile, times the mount's pace) go to the world clock through GameClock.feed, so ageing, the seasons, wages, disease and the death roll
## come round through GameDynasty.pass_time as for any other time, and the hour moves on by the same days (GameDay). Road meetings are
## rolled by distance from the open world's own spawn tables (GameSpawn.spawn_at on each tile of the route, keyed on the seed, the tile
## and the trip): a hostile creature met stops the walk on the tile before it and the fight starts as one met by hand would
## (GameSandbox._contact). The heir is set down as by a coach (GameTravel.set_down), and in the far world the stream is held while they
## are moved and asked for the land round where they stand (GameChunkStream). No die of the dynasty's is drawn; nothing is saved.
class_name GameWalkTrip
extends RefCounted


static func setting(key: String) -> Variant:
	return GameTravelTime.data()["trip"][key]


static func text(key: String, vals: Dictionary = {}) -> String:
	return str(GameTravelTime.data()["trip"]["text"].get(key, "")).format(vals)


## Days a tile of a walk costs the heir now: the `walk` rate at the pace of the mount they ride, warmed up (1 on foot), and slower under a heavy load.
static func days_per_tile(d: GameDynasty) -> float:
	return GameTravelTime.ride_days_per_tile(GameMount.ride_pace(d)) * GameCarry.pace(d.heir)


## The words of how long a walk of `tiles` tiles takes the heir now ("3 weeks").
static func time_words(d: GameDynasty, tiles: int) -> String:
	return GameTravelTime.words(float(maxi(0, tiles)) * days_per_tile(d))


## What the card says of walking somewhere `tiles` tiles off as the crow flies, before the route is planned.
static func foot_line(d: GameDynasty, tiles: int) -> String:
	return text("card_foot", {"time": time_words(d, tiles)})


## Why the heir cannot set out on a walk from the map now ("" when they can).
static func refusal(sb: GameSandbox) -> String:
	if sb == null:
		return ""
	var d := sb.d
	var v := {"heir": d.heir.name, "name": ""}
	if d.battle != null:
		return GameTravel.text("book_fight", v)
	if sb.space != "world":
		return GameTravel.text("book_indoors", v)
	if sb.heir_y != GameBuild.SURFACE or sb.storey() > 0:
		return GameTravel.text("book_upstairs", v)
	if not GameClock.running(d):
		return GameTravel.text("book_busy", v)
	return ""


## Plans a walk from where the heir stands to `goal`: {ok, done, why, line, path (the tiles, the heir's own not among them), tiles, days,
## time, reached (false when the plan stopped short: `max_legs` legs, or no way on), goal, name, place, from}. `place` is what the walk is
## for (a town's id, "gate:<id>", "pin:<id>"): a pin on it comes off on arriving. With a `budget_ms` the plan stops after that long with
## `done` false and the panel carries it on with `more` on the next frames (a long walk's route is many searches); with none it is planned
## whole. The far world's places along the way are made as the plan passes them (GameFarPlaces.follow), and those round the heir again after.
static func plan(sb: GameSandbox, goal: Vector2i, name: String, place: String, budget_ms: int = -1) -> Dictionary:
	var d := sb.d
	var out := {"ok": false, "done": true, "why": "", "line": "", "path": [], "tiles": 0, "days": 0.0, "time": "", "reached": false, "goal": goal, "name": name,
		"place": place, "from": sb.heir, "at": sb.heir, "legs": 0}
	var why := refusal(sb)
	if why == "" and (GameWorldGen.is_nowhere(goal) or not GameWorldGen.in_world(goal.x, goal.y)):
		why = text("no_way", {"heir": d.heir.name, "name": name})
	if why != "":
		out["why"] = why
		return out
	var snapped := GameTravel._snap(GamePath.world_ground(d, null, GameWorldGen.MINE_SITE, false), goal)   # a pin on water or a wall: the nearest dry tile
	if snapped != GameTravel.NONE:
		out["goal"] = snapped
	out["done"] = false
	return more(sb, out, budget_ms)


## Plans more of a walk `plan` began (with `done` false), for at most `budget_ms` (all of it with -1), and returns it.
static func more(sb: GameSandbox, p: Dictionary, budget_ms: int = -1) -> Dictionary:
	if bool(p.get("done", true)):
		return p
	var d := sb.d
	var goal: Vector2i = p["goal"]
	var at: Vector2i = p["at"]
	var path: Array = p["path"]
	var far := false
	var t0 := Time.get_ticks_msec()
	var stuck := false
	while int(p["legs"]) < int(setting("max_legs")):
		if at == goal or Vector2(at - goal).length() <= 1.5:
			break
		if budget_ms >= 0 and Time.get_ticks_msec() - t0 >= budget_ms:
			p["at"] = at
			if far:
				GameFarPlaces.follow(d.seed_value, sb.heir.x, sb.heir.y)
			p["tiles"] = path.size()
			return p   # (more on the next frame)
		if not GameWorldGen.in_home(at.x, at.y):
			far = true
			GameFarPlaces.follow(d.seed_value, at.x, at.y)   # the far places this stretch passes (their walls and gates block as they stand)
		var ground := GamePath.world_ground(d, null, GameWorldGen.MINE_SITE, false)   # (a walk of days passes a gate by day)
		var leg := straight(ground, at, goal, int(setting("line_tiles")))   # open ground: the straight way, as short as any route
		if leg.is_empty():
			leg = GameTravel.next_leg(ground, at, goal)
		if leg.is_empty():
			stuck = true
			break
		path.append_array(leg)
		at = leg.back()
		p["legs"] = int(p["legs"]) + 1
	if far:
		GameFarPlaces.follow(d.seed_value, sb.heir.x, sb.heir.y)
	p["at"] = at
	p["done"] = true
	p["reached"] = not stuck and (at == goal or Vector2(at - goal).length() <= 1.5)
	var name := str(p["name"])
	if path.is_empty():
		p["why"] = text("no_way", {"heir": d.heir.name, "name": name}) if not bool(p["reached"]) else GameTravel.text("book_same", {"heir": d.heir.name, "name": name})
		return p
	p["ok"] = true
	p["tiles"] = path.size()
	p["days"] = float(path.size()) * days_per_tile(d)
	p["time"] = GameTravelTime.words(float(p["days"]))
	var v := {"tiles": GameText.num(path.size()), "time": p["time"], "name": name, "heir": d.heir.name}
	p["line"] = text("confirm" if bool(p["reached"]) else "confirm_part", v)
	return p


## The straight way from `at` toward `goal`, at most `most` tiles of it, when every step of it is one a walker may take (GamePath.neighbours:
## dry, unblocked, no corner cut, no climb too steep); [] when any step is not. On open ground it is as few steps as any route, and it spares
## a long walk most of its route searches.
static func straight(ground: Dictionary, at: Vector2i, goal: Vector2i, most: int) -> Array:
	var v := Vector2(goal - at)
	var n := maxi(absi(goal.x - at.x), absi(goal.y - at.y))
	if n == 0:
		return []
	var to := goal
	if n > most:
		to = at + Vector2i((v * float(most) / float(n)).round())
		n = maxi(absi(to.x - at.x), absi(to.y - at.y))
	var mover: Dictionary = GamePath.data()["movers"]["walker"]
	var out: Array = []
	var prev := at
	for k in range(1, n + 1):
		var p := at + Vector2i((Vector2(to - at) * float(k) / float(n)).round())
		if p == prev:
			continue
		var ok := false
		for nb in GamePath.neighbours(ground, Vector3i(prev.x, GameBuild.SURFACE, prev.y), mover):
			if nb[0] == Vector3i(p.x, GameBuild.SURFACE, p.y):
				ok = true
				break
		if not ok:
			return []
		out.append(p)
		prev = p
	return out


## The index on a planned route where a creature bars the way, or -1: past the first `meet_after` tiles, on a tile outside a town's
## ground, the open world's spawn table rolls a hostile creature there (GameSpawn.spawn_at, in a slot of the trip's own) and `meet_share`
## of those are met. Keyed on the seed, the tile and `trip` (the world's seconds when the family set out), never the dynasty's dice. A
## house founded peaceful meets nothing.
static func meeting(d: GameDynasty, path: Array, trip: int, night: bool = false) -> Dictionary:
	if GameCreative.peaceful(d):
		return {}
	var share := float(setting("meet_share"))
	var slot := absi(hash(["walk_trip", trip])) % 1000003
	for i in range(int(setting("meet_after")), path.size()):
		var t: Vector2i = path[i]
		if GameSandbox.in_town(t.x, t.y):
			continue
		var r := RandomNumberGenerator.new()
		r.seed = hash([d.seed_value, "walk_meet", t.x, t.y, trip])
		if r.randf() >= share:
			continue
		var id := GameSpawn.spawn_at(d, t.x, -1, t.y, slot, night)
		if id != "" and bool(GameBehaviour.params(id)["hostile"]):
			return {"at": i, "id": id}
	return {}


## Walks a plan (`plan`'s result): {ok, text, tiles, days, met}. The route is walked up to where a creature bars it (`meeting`), the days
## of the tiles walked go to the clock (the hour on with them), the heir is set down on the last tile and a creature met is put on the next
## one, chasing, so the fight starts as one met by hand. A heir whose years run out on the way is not moved (the screen shows the
## succession). A plan made from another tile is planned again first.
static func go(sb: GameSandbox, p: Dictionary) -> Dictionary:
	var d := sb.d
	var why := refusal(sb)
	if why != "":
		return {"ok": false, "text": why}
	if p.is_empty() or not bool(p.get("ok", false)) or not bool(p.get("done", true)) or (p.get("from", GameWorldGen.NOWHERE) as Vector2i) != sb.heir:
		if p.is_empty() or not p.has("goal"):
			return {"ok": false, "text": text("no_way", {"heir": d.heir.name, "name": ""})}
		p = plan(sb, p["goal"], str(p.get("name", "")), str(p.get("place", "")))
		if not bool(p["ok"]):
			return {"ok": false, "text": str(p["why"])}
	var path: Array = p["path"]
	var trip := int(d.world_seconds)
	var meet := meeting(d, path, trip, GameDay.is_night(d))
	var ambush := GameQuestRoad.on_path(d, path)   # one the heir escorts is waited for on the way (-1 for none)
	if ambush >= 0 and (meet.is_empty() or ambush < int(meet["at"])):
		meet = {}
	else:
		ambush = -1
	var n: int = ambush + 1 if ambush >= 0 else (path.size() if meet.is_empty() else int(meet["at"]))
	var days := float(n) * days_per_tile(d)
	var v := {"heir": d.heir.name, "name": str(p["name"]), "tiles": GameText.num(n), "time": GameTravelTime.words(days)}
	var msgs: Array = []
	GameClock.feed(d, GameTravelTime.seconds_of(days), msgs, false)
	GameClock.feed_day(d, days * float(GameDay.setting("day_seconds")))   # the hour moves on by the days walked
	for m in msgs:
		sb.log.append({"kind": "travel", "text": str(m.get("text", m)) if m is Dictionary else str(m)})
	if d.state != "life":
		var dead := text("died", v)
		sb.log.append({"kind": "travel", "text": dead})
		return {"ok": true, "text": dead, "tiles": n, "days": days, "met": ""}
	var to: Vector2i = path[n - 1] if n > 0 else sb.heir
	GameChunkStream.hold()   # nothing is worked out for the land being left while the heir is moved across it
	GameTravel.set_down(sb, to, str(p["place"]))   # (the far places round the new tile are made: GameSandbox.refresh)
	GameChunkStream.release([])
	GameChunkStream.follow(d.seed_value, to.x, to.y)   # the land round where they stand is asked for at once (nothing headless)
	GameTravel.after_step(sb)   # a pin come to comes off
	var line := ""
	var met := ""
	if not meet.is_empty():
		var at: Vector2i = path[n]
		var foe := GameBehaviour.new_agent(sb.next_uid, str(meet["id"]), float(at.x) + 0.5, float(at.y) + 0.5)
		foe["level"] = GameLevels.level_for(d, at.x, at.y)
		foe["mode"] = "chase"
		sb.next_uid += 1
		sb.creatures.append(foe)
		met = str(meet["id"])
		line = text("met", v)
		sb.log.append({"kind": "travel", "text": line})
		sb._contact()   # the fight, as one met by hand (a heir in a smoke cloud or by a camp fire is not reached: the creature waits)
	elif ambush >= 0 and GameQuestRoad.spring_here(sb):
		met = "ambush"
		line = str(sb.log.back()["text"])
	else:
		line = text("arrived" if bool(p["reached"]) else "part", v)
		sb.log.append({"kind": "travel", "text": line})
	return {"ok": true, "text": line, "tiles": n, "days": days, "met": met}


static func validate() -> Array:
	var bad: Array = []
	var t: Variant = GameTravelTime.data().get("trip")
	if typeof(t) != TYPE_DICTIONARY:
		return ["travel_time.json: trip is missing"]
	var trip: Dictionary = t
	for k in ["max_legs", "line_tiles", "meet_after", "meet_share"]:
		if typeof(trip.get(k)) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(float(trip[k])):
			bad.append("travel_time.json: trip.%s must be a number" % k)
	if not bad.is_empty():
		return bad
	if int(trip["max_legs"]) < 10 or int(trip["max_legs"]) > 5000:
		bad.append("travel_time.json: trip.max_legs must be 10 to 5000 (a walk across the home map takes some 25)")
	if int(trip["line_tiles"]) < 4 or int(trip["line_tiles"]) > 512:
		bad.append("travel_time.json: trip.line_tiles must be 4 to 512")
	if int(trip["meet_after"]) < 0:
		bad.append("travel_time.json: trip.meet_after must be 0 or more")
	if float(trip["meet_share"]) < 0.0 or float(trip["meet_share"]) > 1.0:
		bad.append("travel_time.json: trip.meet_share must be 0 to 1")
	if typeof(trip.get("text")) != TYPE_DICTIONARY:
		return bad + ["travel_time.json: trip.text must be a table"]
	for k in ["card_foot", "btn_walk", "confirm", "confirm_part", "planning", "btn_go", "btn_cancel", "no_way", "arrived", "part", "met", "died"]:
		if str((trip["text"] as Dictionary).get(k, "")).strip_edges() == "":
			bad.append("travel_time.json: trip.text.%s is missing" % k)
	return bad
