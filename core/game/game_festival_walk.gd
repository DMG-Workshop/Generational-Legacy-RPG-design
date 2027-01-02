## The town goes to its festival (core, no UI; the `walk` block of data/world/festival.json, checked with it). On a festival day most of a town's people have a
## day of their own in place of their usual one (GameVillagers.trip_of asks here): out of the house, some by way of a morning's work, to the square, from one
## spot to the next about the feast fire and the stands every `slot_hours`, and home before midnight. It is a way of `GamePath`'s like any other, walked from door
## to door at a villager's pace: nobody is ever set down somewhere.
##   - The day is a loop, home door to home door, so whoever runs from danger (GameTownAlarm) runs to the nearer end of it, and is home.
##   - Who stays away: `duty_percent` of the town guards (their rounds as ever), the gates' guards, `stay_percent` of the rest, and every shopkeeper while the
##     shop is open: they come once they have shut. So nothing the heir needs is out of reach.
##   - Where they stand (`_ground`): spots off the fire, the stands and the tiles before them, the tables, the doors and the mast, with a way between. The
##     spots are changed by turns, everyone to the one `step` further round, so no two have the same one; who comes for the evening alone keeps to one.
## All of it is keyed hashes of the town, the day and the person: no die of the dynasty's, nothing saved, and the text game and the autopilot never ask.
## The ways are looked for a few cells a frame (GameVillagers.trip_ahead); until somebody's is known in a window they are taken to be at home.
## Run: godot --headless --path . -s res://tests/test_game_festival_walk.gd
class_name GameFestivalWalk
extends RefCounted

const WORK := "feast"   # what such a trip calls its `work`
const EARLY := 5.0      # nobody is up before this hour
const SETTINGS := ["stay_percent", "duty_percent", "work_percent", "leave_from", "leave_span", "off_from", "off_span", "home_from", "home_span", "back_by", "slot_hours", "stir", "fire_far", "stand_far", "spare", "keeper_wait", "keeper_span", "keeper_by", "least_hours", "max_nodes", "dance_percent", "cheer_percent"]

static var _days: Dictionary = {}   # place -> its day: {day, seed, on, stage (how much of it `prepare` has done), who {building|i: the number of their first spot}, spots, turns (how many of them are changed by turns), step, ground, trips, ahead}

static var resets := 0   # how often all of it was let go (a screen that keeps count of the days it has had worked out begins again)


static func reset() -> void:
	resets += 1
	_days = {}


static func forget(place: String) -> void:
	_days.erase(place)


static func _s(key: String) -> float:
	return float(GameFestival.data()["walk"][key])


static func _h(parts: Array) -> int:
	return absi(hash(parts))


## From 0 to 1 by a hash.
static func _u(parts: Array) -> float:
	return float(_h(parts) % 1000) / 1000.0


# ---------------------------------------------------------------- who goes, and where they stand

## The town's day, worked out once a day; `on` false on any day but its festival's.
static func _day(d: GameDynasty, place: String) -> Dictionary:
	var day := GameDay.day_number(d)
	var r: Dictionary = _days.get(place, {})
	if not r.is_empty() and int(r["day"]) == day and int(r["seed"]) == d.seed_value:
		return r
	r = {"day": day, "seed": d.seed_value, "on": false, "stage": 0, "who": {}, "spots": [], "turns": 0, "step": 0, "taken": {}, "trips": {}, "ahead": {}, "folk": {}, "now": [], "at": []}
	_days[place] = r
	if GameSettle.is_own(place):
		return r
	var f := GameTownLife.festival_def(place)
	r["on"] = not f.is_empty() and posmod(day - 1, int(GameTownLife.setting("festival_cycle"))) + 1 == int(f["day"])
	return r


## Gets a town's festival day ready ahead of need, a part a call (the screen, a frame each): true when there was something to do. In a window the
## first hours of the day are given to it, when everyone is in bed.
static func prepare(d: GameDynasty, place: String) -> bool:
	if not today(d, place):
		return false
	var r: Dictionary = _days[place]
	match int(r["stage"]):
		0:
			GameTownLife.layout(d, place)
		1:
			GameFestival._layout(d, place)
		2:
			_choose(d, place, r)
		_:
			return false
	r["stage"] += 1
	return true


## Whether the town keeps its festival today, whatever the hour.
static func today(d: GameDynasty, place: String) -> bool:
	return bool(_day(d, place)["on"]) and not GameWorks.closed_town(d, place)


## Whether resident `i` of a building goes to the festival today.
static func goes(d: GameDynasty, b: Dictionary, i: int) -> bool:
	var place := str(b["place"])
	return today(d, place) and _ready_now(d, place) and (_days[place]["who"] as Dictionary).has("%s|%d" % [b["id"], i])


## Those of the town who go to its festival today (building|i -> the number of their first spot); {} on any other day.
static func going(d: GameDynasty, place: String) -> Dictionary:
	return _days[place]["who"] if today(d, place) and _ready_now(d, place) else {}


## Whether the day is worked out, if need be now; in a window it is let wait while everyone is in bed.
static func _ready_now(d: GameDynasty, place: String) -> bool:
	if int(_days[place]["stage"]) < 3:
		if GameDay.hour(d) < EARLY and GameFarPlaces.threaded():
			return false
		while prepare(d, place):
			pass
	return true


## Whether a building's people are out of doors at all in the day: a house's, and on a festival day a shop's once it has shut.
static func out_of(d: GameDynasty, b: Dictionary) -> bool:
	return str(b["kind"]) == "house" or goes(d, b, 0)


## The people of the town who go (building|i -> their number) and as many spots as they need.
static func _choose(d: GameDynasty, place: String, r: Dictionary) -> void:
	if GameWorldGen.is_nowhere(GameTownLife.layout(d, place)["fire"]):
		return
	var going: Array = []   # [hash, key]
	var late: Array = []    # (and those of the shops, who come in the evening)
	for b in GameTown.buildings(place):
		var kind := str(b["kind"])
		if kind in ["family", "board"] or b.has("people"):
			continue
		if kind != "house" and not (GameShops.is_shop(kind) and float(GameShops.def(kind)["hours"][1]) <= _s("keeper_by")):
			continue   # (a service that never shuts keeps its keeper)
		var who := GameVillagers._household(b)
		for i in who.size():
			var h := _h([d.seed_value, "feast", r["day"], who[i]["id"]])
			if h % 100 < int(_s("duty_percent" if str(who[i]["job_id"]) == "guard" else "stay_percent")):
				continue
			(going if kind == "house" else late).append([h, "%s|%d" % [b["id"], i]])
			var w: Dictionary = who[i]
			r["folk"]["%s|%d" % [b["id"], i]] = {"id": w["id"], "class": w["class"], "race": w["race"], "color": w["color"], "creature": w["creature"], "scale": w["scale"], "x": 0.0, "z": 0.0, "dx": 1, "job": w["job"], "job_id": w["job_id"],
				"place": place, "gate": "", "home": b, "n": i, "feast": true, "act": ""}
	going.sort()
	late.sort()
	_ground(d, place, r, ceili(float(going.size()) * _s("spare")), late.size())
	var spots: Array = r["spots"]
	var n := mini(going.size(), int(r["turns"]))
	for k in n:
		r["who"][going[k][1]] = k * int(r["turns"]) / n   # (spread over all the spots)
	for k in mini(late.size(), spots.size() - int(r["turns"])):
		r["who"][late[k][1]] = int(r["turns"]) + k


## The spots to stand at: `most` that are changed by turns, in their order round the fire, then `late` more for those who come for the evening and stay at one:
## [{tile, look (the point they face), kind "fire", "stand" or "chat", mate (the number of the spot beside it, or -1)}]; and what nobody walks through (`taken`).
static func _ground(d: GameDynasty, place: String, r: Dictionary, most: int, late: int) -> void:
	var lay := GameFestival._layout(d, place)
	var life := GameTownLife.layout(d, place)
	var fire: Vector2i = life["fire"]
	var taken: Dictionary = r["taken"]
	taken[fire] = true
	var full := {}   # what is kept free to stand and pass: round the fire, before the stands, by the tables
	_fill(full, fire, -1, -1, 1, 1)
	for t in lay["stands"]:
		taken[t] = true
		taken[t + Vector2i(1, 0)] = true
		_fill(full, t, 0, -1, 1, 1)   # (behind it nobody is seen, before it stands who has a turn, beside it who keeps it)
		full[t + Vector2i(2, 0)] = true
		full[t + Vector2i(2, 1)] = true
	for t in lay["tables"]:
		taken[t] = true
		taken[t + Vector2i(1, 0)] = true
		_fill(full, t, 0, 0, 1, 0)
	for t in lay["lanterns"]:
		taken[t] = true
		full[t] = true
	for t in life["stalls"]:
		_fill(full, t, 0, 0, 0, 1)
	for t in (lay["crowd"] as Array).slice(0, int(GameFestival._s("revellers")) + int(GameFestival._s("family_most"))):
		full[t] = true
	var free := {}
	var ground: Array = lay["ground"]
	for t in ground:
		if not full.has(t):
			free[t] = true
	var kinds := {"fire": [], "stand": [], "chat": []}
	var used := {}
	for t in ground:   # (in the order the town's hash has them)
		if not free.has(t) or used.has(t):
			continue
		var look := Vector2(fire) + Vector2(0.5, 0.5)
		var kind := "chat"
		if Vector2(t).distance_to(Vector2(fire)) <= _s("fire_far"):
			kind = "fire"
		else:
			for s in lay["stands"]:
				if t.y > s.y and Vector2(t).distance_to(Vector2(s) + Vector2(0.5, 0.0)) <= _s("stand_far"):
					kind = "stand"
					look = Vector2(s) + Vector2(1.0, 0.5)
		var mate: Vector2i = t + Vector2i(1, 0)
		if kind == "chat" and (not free.has(mate) or used.has(mate)):
			continue
		kinds[kind].append([{"tile": t, "look": look, "kind": kind, "mate": -1}])
		if kind != "chat":   # (shoulder to shoulder at a corner, never side by side: there is a way through)
			for by in [Vector2i.ZERO, Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]:
				used[t + by] = true
		else:
			_fill(used, t, -1, -1, 1, 1)
			kinds[kind][-1].append({"tile": mate, "look": look, "kind": kind, "mate": -1})
			_fill(used, mate, -1, -1, 1, 1)
	kinds["chat"].sort_custom(func(a, b): return Vector2(a[0]["tile"]).distance_squared_to(fire) < Vector2(b[0]["tile"]).distance_squared_to(fire))   # (no further off than need be)
	var out: Array = []
	while out.size() < most + late and kinds.values().any(func(l): return not l.is_empty()):   # (some of each, the most by the fire)
		for kind in ["fire", "stand", "fire", "chat"]:
			if not kinds[kind].is_empty() and out.size() < most + late:
				out.append_array(kinds[kind].pop_front())
	var turns := mini(out.size(), maxi(out.size() - late, ceili(float(out.size()) * 0.5)))
	var stay := out.slice(turns)
	out = out.slice(0, turns)
	out.sort_custom(func(a, b):
		var p := (Vector2(a["tile"]) - Vector2(fire)).angle()
		var q := (Vector2(b["tile"]) - Vector2(fire)).angle()
		return p < q or (p == q and Vector2(a["tile"]).distance_squared_to(fire) < Vector2(b["tile"]).distance_squared_to(fire)))
	var at := {}
	for n in out.size():
		at[out[n]["tile"]] = n
	for n in out.size():
		if out[n]["kind"] == "chat":
			var t: Vector2i = out[n]["tile"]
			for by in [t + Vector2i(1, 0), t + Vector2i(-1, 0)]:
				if at.has(by) and out[at[by]]["kind"] == "chat":
					out[n]["mate"] = at[by]
	r["turns"] = turns
	r["step"] = maxi(1, turns / 7)
	r["spots"] = out + stay


static func _fill(into: Dictionary, t: Vector2i, x0: int, z0: int, x1: int, z1: int) -> void:
	for dz in range(z0, z1 + 1):
		for dx in range(x0, x1 + 1):
			into[t + Vector2i(dx, dz)] = true


# ---------------------------------------------------------------- the day of one of them

## Whether the day of somebody who goes is worked out.
static func known(d: GameDynasty, b: Dictionary, i: int) -> bool:
	var trips: Dictionary = _day(d, str(b["place"]))["trips"]
	var key := "%s|%d" % [b["id"], i]
	return trips.has(key) and (not (trips[key] as Dictionary).is_empty() or str(b["kind"]) != "house" or GameVillagers._trips.has("%d|%s" % [d.seed_value, key]))


## The festival day of somebody who `goes`, in the shape of GameVillagers.trip_of with `work` "feast" and besides `cum` (how far along each point of the path is),
## `beats` ([hours, how far along at each], straight between them), `inside` ([from, to]: the hours at a place of work with a roof), `spots` ([the number of the
## spot, how far along it is]). {} when there is no way there (theirs is then the usual day), or, with GameVillagers._put_off, not yet.
static func trip(d: GameDynasty, b: Dictionary, i: int) -> Dictionary:
	var r := _day(d, str(b["place"]))
	var key := "%s|%d" % [b["id"], i]
	if (r["trips"] as Dictionary).has(key):
		return r["trips"][key]
	var out := _work_out(d, b, i, r, key)
	if GameVillagers._put_off:
		return {}
	r["trips"][key] = out
	(r["ahead"] as Dictionary).erase(key)
	return out


static func _work_out(d: GameDynasty, b: Dictionary, i: int, r: Dictionary, key: String) -> Dictionary:
	var id := str(GameVillagers._household(b)[i]["id"])
	var salt := [d.seed_value, r["day"], id]
	var house := str(b["kind"]) == "house"
	var usual := {}
	if house and _u(salt + ["work"]) * 100.0 < _s("work_percent"):   # (a morning's work first)
		usual = GameVillagers._usual(d, b, i)
		if GameVillagers._put_off:
			return {}
		if not usual.is_empty() and str(usual["work"]) == "patrol":
			usual = {}
	var spots: Array = r["spots"]
	var at: Array = []
	for k in 3:
		at.append((int(r["who"][key]) + k * int(r["step"])) % int(r["turns"]) if house else int(r["who"][key]))
	if not (r["ahead"] as Dictionary).has(key):
		if not r.has("ground"):
			r["ground"] = _walkable(d, r["taken"])
		r["ahead"][key] = {"ground": r["ground"], "legs": {}}
	var kept: Dictionary = r["ahead"][key]
	var from: Vector2i = b["door"] if usual.is_empty() else Vector2i((usual["path"][-1] as Vector2).floor())
	var stops: Array = [from] + at.map(func(n): return spots[n]["tile"]) + [b["door"]]
	var pts: Array = [] if usual.is_empty() else (usual["path"] as Array).duplicate()
	if pts.any(func(p): return (r["taken"] as Dictionary).has(Vector2i((p as Vector2).floor()))):   # (their usual way to work, but round the stands)
		pts = GameVillagers._route(kept, [b["door"], from], int(_s("max_nodes")))
		if pts.is_empty():
			return {}
		usual = usual.duplicate()
		usual["length"] = 0.0
		for k in range(1, pts.size()):
			usual["length"] += (pts[k - 1] as Vector2).distance_to(pts[k])
	var marks: Array = []
	for k in range(1, stops.size()):
		if stops[k] != stops[k - 1]:
			var leg := GameVillagers._route(kept, [stops[k - 1], stops[k]], int(_s("max_nodes")))
			if leg.is_empty():
				return {}
			pts.append_array(leg.slice(1) if not pts.is_empty() and pts[-1] == leg[0] else leg)
		marks.append(pts.size() - 1)
	var cum := PackedFloat32Array([0.0])
	for k in range(1, pts.size()):
		cum.append(cum[k - 1] + (pts[k - 1] as Vector2).distance_to(pts[k]))
	var where: Array = [cum[marks[0]], cum[marks[1]], cum[marks[2]]]
	return _hours(b, usual, salt, at, pts, cum, where)


## When they are where.
static func _hours(b: Dictionary, usual: Dictionary, salt: Array, at: Array, pts: Array, cum: PackedFloat32Array, where: Array) -> Dictionary:
	var pace := float(GameVillagers.data()["walk"]["tiles_per_hour"])
	var length: float = cum[-1]
	var home := (length - float(where[2])) / pace
	var s := 0.0
	var t := _s("leave_from") + _u(salt + ["leave"]) * _s("leave_span")
	if str(b["kind"]) != "house":
		t = maxf(t, float(GameShops.def(str(b["kind"]))["hours"][1]) + _s("keeper_wait") + _u(salt + ["leave"]) * _s("keeper_span"))
	var leave := t
	var hours := PackedFloat32Array([t])
	var far := PackedFloat32Array([s])
	var inside: Array = []
	if not usual.is_empty():
		leave = float(usual["leave"])
		s = float(usual["length"])
		hours[0] = leave
		t = leave + s / pace
		var off := maxf(t + 0.5, _s("off_from") + _u(salt + ["off"]) * _s("off_span"))
		hours.append_array([t, off])
		far.append_array([s, s])
		if str(usual["work"]) != "field":
			inside = [t, off]
		t = off
	var quit := minf(_s("home_from") + _u(salt + ["home"]) * _s("home_span"), _s("back_by") - (length - float(where.min())) / pace)
	if quit - t - (float(where[0]) - s) / pace < _s("least_hours"):
		return {}   # (hardly there before it is over)
	var slot := _s("slot_hours")
	var stir := _u(salt + ["stir"]) * _s("stir")
	while t < quit:
		var turn := maxi(0, floori((t - stir + 0.0001) / slot))
		var goal := float(where[[0, 1, 2, 1][turn % 4]])
		if absf(goal - s) > 0.001 and t + absf(goal - s) / pace > quit:   # (too late for another: they stay for the end)
			t = quit
		elif absf(goal - s) > 0.001:   # on to the spot of this turn (the one they come to may be the next by then: they go on)
			t += absf(goal - s) / pace
			s = goal
		else:
			t = minf(quit, maxf(t + 0.001, float(turn + 1) * slot + stir))
		hours.append(t)
		far.append(s)
	var back := t + (length - s) / pace
	hours.append(back)
	far.append(length)
	return {"leave": leave, "back": back, "path": pts, "length": length, "walk": home, "hours": back - leave, "work": WORK, "cum": cum, "beats": [hours, far], "inside": inside,
		"spots": [[at[0], where[0]], [at[1], where[1]], [at[2], where[2]]]}


## The land on foot with what stands in the square in the way.
static func _walkable(d: GameDynasty, taken: Dictionary) -> Dictionary:
	var g := GamePath.world_ground(d, {}, GameWorldGen.MINE_SITE, false)
	var land: Callable = g["surface"]
	var stood := {}
	g["surface"] = func(x: int, z: int) -> Dictionary:
		var t := Vector2i(x, z)
		if not taken.has(t):
			return land.call(x, z)
		if not stood.has(t):
			var info: Dictionary = (land.call(x, z) as Dictionary).duplicate()
			info["block"] = true
			stood[t] = info
		return stood[t]
	return g


# ---------------------------------------------------------------- where they are

## GameVillagers.along for such a trip, and `spot`: which of its spots they stand at (-1: none).
static func along(trip_in: Dictionary, hour: float) -> Dictionary:
	if hour < float(trip_in["leave"]) or hour >= float(trip_in["back"]):
		return {"s": 0.0, "out": false, "forward": true, "still": false, "spot": -1}
	var hours: PackedFloat32Array = trip_in["beats"][0]
	var far: PackedFloat32Array = trip_in["beats"][1]
	var k := clampi(hours.bsearch(hour, false), 1, hours.size() - 1)
	var a := far[k - 1]
	var z := far[k]
	var s := lerpf(a, z, clampf((hour - hours[k - 1]) / maxf(0.00001, hours[k] - hours[k - 1]), 0.0, 1.0))
	var still := absf(a - z) < 0.001
	var spot := -1
	if still:
		for p in trip_in["spots"]:
			if absf(float(p[1]) - s) < 0.01:
				spot = int(p[0])
	var inside: Array = trip_in["inside"]
	return {"s": s, "out": inside.is_empty() or hour < inside[0] or hour >= inside[1], "forward": z >= a, "still": still, "spot": spot}


## Where resident `i` who goes is out of doors at `hour`: GameVillagers.outside's {x, z, dx}, `feast` true, and `act`: at a spot "dance", "cheer", "chat" or
## "watch", else "". {} indoors.
static func outside(d: GameDynasty, b: Dictionary, i: int, trip_in: Dictionary, hour: float) -> Dictionary:
	var on := along(trip_in, hour)
	if not bool(on["out"]):
		return {}
	var e := _at(trip_in, float(on["s"]), bool(on["forward"]))
	e["feast"] = true
	e["act"] = ""
	if int(on["spot"]) < 0:
		if bool(on["still"]):
			e["dx"] = 1 if _h([b["id"], i]) % 2 == 0 else -1
		return e
	var r := _day(d, str(b["place"]))
	var spot: Dictionary = r["spots"][int(on["spot"])]
	var look: Vector2 = spot["look"]
	var luck := _h([d.seed_value, r["day"], b["id"], i, on["spot"]]) % 100
	var act := "watch"
	if int(spot["mate"]) >= 0 and _filled(r, trip_in, int(on["spot"]), int(spot["mate"])):
		look = Vector2(r["spots"][int(spot["mate"])]["tile"]) + Vector2(0.5, 0.5)
		act = "chat"
	elif str(spot["kind"]) == "fire" and luck < int(_s("dance_percent")):
		act = "dance"
	elif luck < int(_s("dance_percent")) + int(_s("cheer_percent")):
		act = "cheer"
	if absf(look.x - float(e["x"])) > 0.3:
		e["dx"] = 1 if look.x > float(e["x"]) else -1
	else:
		e["dx"] = 1 if luck % 2 == 0 else -1
	e["act"] = act
	return e


## Whether the spot beside theirs is somebody's in the same turn.
static func _filled(r: Dictionary, trip_in: Dictionary, spot: int, mate: int) -> bool:
	if not r.has("numbers"):
		r["numbers"] = {}
		for k in r["who"]:
			r["numbers"][r["who"][k]] = true
	var n := int(r["turns"])
	for k in 3:
		if int(trip_in["spots"][k][0]) == spot:
			return (r["numbers"] as Dictionary).has(posmod(mate - k * int(r["step"]), n))
	return false


## Adds everyone of a town who goes and is out of doors at `hour` to `out`, as GameVillagers.walkers_near has them. They are asked for several times a frame, so the
## last answer is kept while the clock stands. `cells` as there: what is left of it for others.
static func walkers(d: GameDynasty, place: String, hour: float, cells: int, out: Array) -> int:
	var r: Dictionary = _days[place]
	var at := [hour, d.world_seconds, (r["trips"] as Dictionary).size()]
	if r["at"] != at or (cells < 0 and int(at[2]) < (r["who"] as Dictionary).size()):
		var now: Array = []
		var waits := GameFarPlaces.threaded()
		for key in r["who"]:
			var w: Dictionary = r["folk"][key]
			if not (r["trips"] as Dictionary).has(key):
				if cells > 0:
					GameVillagers.trip_ahead(d, w["home"], int(w["n"]), cells)
					cells = 0   # (one of them at a time)
				if cells == 0 or waits:
					continue
				trip(d, w["home"], int(w["n"]))
			var way: Dictionary = r["trips"][key]
			if way.is_empty() and (cells >= 0 or waits) and not known(d, w["home"], int(w["n"])):
				continue
			var o := outside(d, w["home"], int(w["n"]), way, hour) if not way.is_empty() else GameVillagers.outside(d, w["home"], int(w["n"]), hour)
			if not o.is_empty():
				var e := w.duplicate()
				e.merge(o, true)
				if way.is_empty():   # (no way there: it is a day like any other)
					e.erase("feast")
				now.append(e)
		r["now"] = now
		r["at"] = [hour, d.world_seconds, (r["trips"] as Dictionary).size()]
	for e in r["now"]:
		out.append((e as Dictionary).duplicate())
	return cells


## GameVillagers._at by the lengths kept.
static func _at(trip_in: Dictionary, s: float, forward: bool) -> Dictionary:
	var cum: PackedFloat32Array = trip_in["cum"]
	var pts: Array = trip_in["path"]
	var k := clampi(cum.bsearch(s), 1, cum.size() - 1)
	var a: Vector2 = pts[k - 1]
	var z: Vector2 = pts[k]
	var p := a.lerp(z, clampf((s - cum[k - 1]) / maxf(0.00001, cum[k] - cum[k - 1]), 0.0, 1.0))
	var way := signf(z.x - a.x) * (1.0 if forward else -1.0)
	return {"x": p.x, "z": p.y, "dx": int(way) if way != 0.0 else 1}


# ---------------------------------------------------------------- the data's own check

static func validate(dat: Dictionary) -> Array:
	var bad: Array = []
	var w: Variant = dat.get("walk")
	if typeof(w) != TYPE_DICTIONARY:
		return ["festival.json: walk is missing"]
	for k in SETTINGS:
		if not GameLoad.is_num(w.get(k)) or float(w[k]) < 0.0:
			bad.append("festival.json: walk.%s must be a number, 0 or more" % k)
	if not bad.is_empty():
		return bad
	for k in ["stay_percent", "duty_percent", "work_percent"]:
		if float(w[k]) > 100.0:
			bad.append("festival.json: walk.%s is at most 100" % k)
	if float(w["duty_percent"]) < 20.0:
		bad.append("festival.json: walk.duty_percent leaves too few guards on their rounds")
	if float(w["dance_percent"]) + float(w["cheer_percent"]) > 100.0:
		bad.append("festival.json: walk.dance_percent and cheer_percent are at most 100 together")
	if float(w["leave_from"]) < float(GameTownLife.setting("from")) or float(w["back_by"]) >= 24.0 or float(w["home_from"]) + float(w["home_span"]) > float(w["back_by"]):
		bad.append("festival.json: people leave for the square once the festival has begun, and are home before midnight ends it")
	if float(w["leave_from"]) + float(w["leave_span"]) >= float(w["off_from"]) + float(w["off_span"]) or float(w["off_from"]) + float(w["off_span"]) >= float(w["home_from"]):
		bad.append("festival.json: walk: from home first, then from work, then home")
	if float(w["slot_hours"]) < 1.0 or float(w["slot_hours"]) > 8.0 or float(w["stir"]) > 0.5:
		bad.append("festival.json: walk.slot_hours is 1 to 8 hours, and stir at most 0.5")
	if float(w["spare"]) < 1.0 or float(w["fire_far"]) < 2.0 or int(w["max_nodes"]) < 500:
		bad.append("festival.json: walk needs spots for everyone (spare 1 or more, fire_far 2 or more) and max_nodes of 500 or more")
	return bad
