## The people who live in the open world's town buildings (core, no UI; data/world/villagers.json). A plain house has residents by
## the size of its body; a service building has its one person. Who they are and where they stand are pure functions of the
## building and the hour (`GameDay.hour`): no dice, nothing saved, so a village is the same people every time. The sandbox screen
## draws them when a building's roof is off; nobody is drawn under a whole roof.
class_name GameVillagers
extends RefCounted

const SpriteArtRef := preload("res://ui/play/sprite_art.gd")   # (only asked whether a creature has art, by the validator)

const PATH := "res://data/world/villagers.json"

static var _cache: Dictionary = {}
static var _ahead: Dictionary = {}   # the same key -> the trip being worked out a little at a time (`trip_ahead`): {ground, legs: "from>to" -> its search}
static var _short := -1              # cells the searches of `trip_ahead` may still look at (-1: no limit: a trip asked for is worked out whole)
static var _put_off := false         # it ran out in the middle of a way
static var _households: Dictionary = {}   # building, its floor -> its people with their jobs (they are asked for every frame and never change)
static var _trips: Dictionary = {}   # "seed|building|i" -> the day's trip (the way is worked out once)


## Lets the worked-out trips go (the towns were laid out again: GameTownPlan).
static func reset_layout() -> void:
	_trips = {}
	_ahead = {}
	_households = {}
	GameFestivalWalk.reset()
	GameNpcQuests.reset_layout()


static func data() -> Dictionary:
	if _cache.is_empty():
		_cache = GameData.load_json(PATH)
	return _cache


static func _h(text: String) -> int:
	return absi(hash(text))


## The size of a person of `race` against a human's (1.0): a halfling is smaller, an orc or a dragonborn larger. Drawn so, and
## it sets the room they need.
static func scale_of(race: String) -> float:
	return float(data()["sizes"].get(race, 1.0))


## The floor a person of that scale needs to live in, in tiles: `area_per_person` for a human, more for the large, less for the
## small (by the square of the size, as a floor is).
static func need_of(scale: float) -> float:
	return float(data()["settings"]["area_per_person"]) * scale * scale


## How many humans a house of `area` tiles holds (at most `max_residents`).
static func count_for(area: int) -> int:
	return clampi(int(floor(float(area) / need_of(1.0))), 1, int(data()["settings"]["max_residents"]))


## The residents of a building (`GameTown` entry): [{id, class, race, color, service, scale, creature}]. A plain house holds as many
## people as its floor has room for (each needs `need_of` their size; the large races and the monsters of the town, which live
## beside the people, are put only in houses that can hold them), so a hall for an ogre is not a hut. A service building has its one
## person; the family house and the notice board have none (the family's own house is the family's). `creature` is a monster's
## kind, or "" for a person.
static func residents(b: Dictionary) -> Array:
	var out: Array = []
	var kind := str(b["kind"])
	if b.has("people"):   # (a settlement of the family's: GameSettleFolk)
		return b["people"]
	if kind == "family" or kind == "board":
		return out
	if kind == "house":
		var place := str(b["place"])
		var far := bool(b.get("far", false))   # (a town of the far world: GameFarFolk)
		var races: Array = GameFarFolk.races(place) if far else data()["races"].get(place, ["human"])
		var kin := GameFarFolk.kin_of(place) if far else place
		var classes: Array = data()["classes"]
		var colors: Array = data()["colors"]
		var monsters: Array = []
		for m in data()["monsters"]:
			if kin in m["places"]:
				monsters.append(m)
		var room := float(int(b["w"]) * int(b["h"]))
		var cap := int(data()["settings"]["max_residents"])
		for i in cap:
			var seed_text := "%s:%d" % [b["id"], i]
			var pool: Array = []   # [race, creature, scale]
			for r in races:
				pool.append([str(r), "", scale_of(str(r))])
			if _h(seed_text + "m") % 100 < int(data()["settings"]["monster_percent"]):
				for m in monsters:
					pool.append(["", str(m["creature"]), float(m["scale"])])
			var fits: Array = pool.filter(func(c): return need_of(float(c[2])) <= room)
			if fits.is_empty():
				break
			var c: Array = fits[_h(seed_text + "r") % fits.size()]
			room -= need_of(float(c[2]))
			out.append({"id": seed_text, "class": str(classes[_h(seed_text + "c") % classes.size()]), "race": str(c[0]), "creature": str(c[1]),
				"scale": float(c[2]), "color": str(colors[_h(seed_text + "s") % colors.size()]), "service": ""})
		if out.is_empty():
			var seed_text := "%s:0" % b["id"]
			out.append({"id": seed_text, "class": str(classes[_h(seed_text + "c") % classes.size()]), "race": "halfling", "creature": "", "scale": scale_of("halfling"),
				"color": str(colors[_h(seed_text + "s") % colors.size()]), "service": ""})
	else:
		var s: Dictionary = data()["service"].get(kind, {})
		if not s.is_empty():
			out.append({"id": "%s:person" % b["id"], "class": str(s["class"]), "race": str(s["race"]), "creature": str(s.get("creature", "")), "scale": float(s.get("scale", scale_of(str(s["race"])))),
				"color": str(s["color"]), "service": kind})
	return out


## The people of a house of the four towns with their work (`job`, `job_id`), kept: for looking only.
static func _household(b: Dictionary) -> Array:
	var key := "%s|%s|%d|%d" % [b["id"], b["place"], int(b["w"]), int(b["h"])]
	if not _households.has(key):
		var out: Array = []
		var who := residents(b)
		for i in who.size():
			var job := job_of(b, i)
			out.append((who[i] as Dictionary).merged({"job": str(job.get("name", "")), "job_id": str(job.get("id", ""))}))
		_households[key] = out
	return _households[key]


## The tallest of a building's people against a human: its door is made for them.
static func door_scale(b: Dictionary) -> float:
	var tallest := 1.0
	for r in residents(b):
		tallest = maxf(tallest, float(r["scale"]))
	return tallest


## Where resident `i` of `b` stands at the world's hour: {cell: Vector2i (x east, z south in the body), asleep}. A service person
## stands behind the counter in the middle of the room, near the back. By night a resident is in bed (the first in the top left, the others
## by the hearth); by day each is in a cell below the top row, which changes every `slot_hours` hours.
static func spot(b: Dictionary, i: int, hour: float, night: bool) -> Dictionary:
	if b.has("family"):   # (the heir's own family keep their own hours)
		return GameFamilyHome.spot(b, i, hour)
	var w := int(b["w"])
	var h := int(b["h"])
	var r: Array = residents(b)
	if i < 0 or i >= r.size():
		return {}
	if str(r[i]["service"]) != "":
		return {"cell": Vector2i(w / 2, mini(1, h - 1)), "asleep": false}
	if night:
		var cells := [Vector2i(mini(1, w - 1), mini(1, h - 1)), Vector2i(maxi(w - 2, 0), mini(1, h - 1)), Vector2i(maxi(w - 2, 0), mini(3, h - 1))]
		return {"cell": cells[mini(i, cells.size() - 1)], "asleep": true}
	var row0 := 1 if h > 1 else 0
	var slots := (h - row0) * w
	var block := int(floor(hour / float(data()["settings"]["slot_hours"])))
	var k := _h("%s:%d" % [r[i]["id"], block]) % slots
	return {"cell": Vector2i(k % w, row0 + k / w), "asleep": false}


## Whether resident `i` of `b` is indoors at `hour`: a house's residents go to work by day (`jobs` in villagers.json) and are in
## their houses the rest of the time; a service person is always in. Needs the dynasty for the way (the land's trees and water).
static func present(d: GameDynasty, b: Dictionary, i: int, hour: float) -> bool:
	if str(b["kind"]) != "house":
		return GameShops.open_at(str(b["kind"]), hour)   # (off to the festival only once it has shut) a shop's keeper is in by its opening hours, gone when it is shut
	if not d.town_alarm.is_empty():   # (run home from danger, or still out for it: GameTownAlarm)
		var now := GameTownAlarm.at_home(d, b, i)
		if now >= 0:
			return now == 1
	if not_yet(d, b, i):
		return true
	var trip := trip_of(d, b, i)
	if trip.is_empty():
		return true
	return hour < float(trip["leave"]) or hour >= float(trip["back"])


## What resident `i` of a house does for a living: {id, name, work} from the `jobs` the town has the places for (a service job needs
## that service in the town), picked by weight from the resident's id: no dice. A service building's person has their service's job
## (the keeper of the store); `{}` for the family house, whose people are the family's own.
static func job_of(b: Dictionary, i: int) -> Dictionary:
	var who := residents(b)
	if i < 0 or i >= who.size():
		return {}
	if (who[i] as Dictionary).has("job"):
		return who[i]["job"]
	var service := str(who[i]["service"])
	if service != "":
		return {"id": service, "name": str(data()["service_jobs"].get(service, service.capitalize())), "work": service}
	var here := {}
	for o in GameTown.buildings(str(b["place"])):
		here[str(o["kind"])] = true
	var open: Array = []
	var total := 0
	for j in data()["jobs"]:
		var w := str(j["work"])
		if bool(j.get("post", false)):
			continue   # a post (the gate guard's) is not a house job
		if w in ["", "field", "patrol"] or here.has(w):
			open.append(j)
			total += int(j["weight"])
	if open.is_empty():
		return {}
	var pick := _h(str(who[i]["id"]) + "j") % total
	for j in open:
		pick -= int(j["weight"])
		if pick < 0:
			return {"id": str(j["id"]), "name": str(j["name"]), "work": str(j["work"])}
	return {}


## The day's trip of resident `i` of a house: {leave, back (hours), path (points, from the home door), length (tiles), walk (hours
## each way), hours (the shift), work (the job's place: a service's name, "field" or "patrol")}, or {} when they stay in (no work to
## go to, a service person, or no way there). A service shift is spent inside the building, a field's standing in the field, and a
## patrol on foot along the streets.
## The way is looked for on foot, up to some hundreds of milliseconds of it: `trip_ahead` works it out a little a frame before it is needed.
## On the day of the town's festival those who go have that day's (GameFestivalWalk), a shop's keeper too.
static func trip_of(d: GameDynasty, b: Dictionary, i: int) -> Dictionary:
	if b.has("trips"):
		return b["trips"][i]
	if GameFestivalWalk.goes(d, b, i):
		var feast := GameFestivalWalk.trip(d, b, i)
		if not feast.is_empty() or _put_off:
			return feast
	return _usual(d, b, i) if str(b["kind"]) == "house" else {}


## The same on a day like any other.
static func _usual(d: GameDynasty, b: Dictionary, i: int) -> Dictionary:
	var key := "%d|%s|%d" % [d.seed_value, b["id"], i]
	if _trips.has(key):
		return _trips[key]
	var trip := {}
	var job := job_of(b, i)
	var w: Dictionary = data()["walk"]
	if not job.is_empty() and str(job["work"]) != "":
		var id := str(residents(b)[i]["id"])
		var from: Vector2i = b["door"]
		var anchor := GameTown.middle(str(b["place"]))
		if not _ahead.has(key):
			_ahead[key] = {"ground": GamePath.world_ground(d, {}, GameWorldGen.MINE_SITE, false), "legs": {}}
		var kept: Dictionary = _ahead[key]
		var legs: Array = []   # the places the way runs through, after the home door
		var work := str(job["work"])
		if work == "field":
			for attempt in 8:   # a spot at the edge of the town's ground, in a direction the id picks, that can be reached
				var ang := float(_h(id + "a") % 360) / 360.0 * TAU + float(attempt) * TAU / 8.0   # each try turns an eighth round (hashes of nearby strings agree, so a river in the way beat all eight)
				var r := float(w["field_from"]) + float(_h(id + "r%d" % attempt) % 100) / 100.0 * float(w["field_span"])
				var spot := Vector2i(int(round(float(anchor.x) + cos(ang) * r)), int(round(float(anchor.y) + sin(ang) * r)))
				if GameWorldGen.in_world(spot.x, spot.y):
					legs = [spot]
					if _route(kept, [from, spot], int(w["max_nodes"])).is_empty():
						if _put_off:
							return {}   # (not known yet)
						legs = []
					else:
						break
		elif work == "patrol":
			var sv: Array = []
			for o in GameTown.buildings(str(b["place"])):
				if str(o["kind"]) != "house" and str(o["kind"]) != "board":
					sv.append(o)
			if not sv.is_empty():
				legs = [anchor, (sv[_h(id + "p") % sv.size()] as Dictionary)["door"]]
		else:
			for o in GameTown.buildings(str(b["place"])):
				if str(o["kind"]) == work:
					legs = [o["door"]]
					break
		if not legs.is_empty():
			var stops: Array = [from]
			stops.append_array(legs)
			var pts := _route(kept, stops, int(w["max_nodes"]))
			if _put_off:
				return {}
			if not pts.is_empty():
				var length := 0.0
				for k in range(1, pts.size()):
					length += (pts[k - 1] as Vector2).distance_to(pts[k])
				var walk_h := length / float(w["tiles_per_hour"])
				var leave := float(w["depart_from"]) + float(_h(id + "t") % 1000) / 1000.0 * float(w["depart_span"])
				var hours := float(job.get("hours", w["shift_hours"]))
				for j in data()["jobs"]:
					if str(j["id"]) == str(job["id"]):
						hours = float(j["hours"])
				if work == "field":   # (a field a long way round is left early enough to be home the same night)
					hours = maxf(0.5, minf(hours, 23.5 - leave - 2.0 * walk_h))
				trip = {"leave": leave, "back": leave + walk_h + hours + round_end(work, length, hours) / float(w["tiles_per_hour"]), "path": pts, "length": length, "walk": walk_h, "hours": hours, "work": work}
	_trips[key] = trip
	_ahead.erase(key)
	return trip


## Where resident `i` of `b` is out of doors now, when that is already known: {} indoors, or for a trip nobody has worked out yet (this never does).
static func seen_outside(d: GameDynasty, b: Dictionary, i: int) -> Dictionary:
	return outside(d, b, i, GameDay.hour(d)) if known(d, b, i) else {}


## Whether today's trip of somebody is worked out.
static func known(d: GameDynasty, b: Dictionary, i: int) -> bool:
	return GameFestivalWalk.known(d, b, i) if GameFestivalWalk.goes(d, b, i) else _trips.has("%d|%s|%d" % [d.seed_value, b["id"], i])


## Whether the day of resident `i` of a far town's house is still to be worked out by `trip_ahead`, and they are taken to be indoors until it
## is: a flight sets the heir down in a town nobody could get ready, and all of its ways at once are seconds. Only where the far world itself is
## made ahead of need (a window: GameFarPlaces.threaded); headless every day is known when it is asked for.
static func not_yet(d: GameDynasty, b: Dictionary, i: int) -> bool:
	if not GameFarPlaces.threaded():
		return false
	if GameFestivalWalk.goes(d, b, i):   # (a festival day's ways are longer: at home too nobody waits for them)
		return not GameFestivalWalk.known(d, b, i)
	return bool(b.get("far", false)) and str(b["kind"]) == "house" and not _trips.has("%d|%s|%d" % [d.seed_value, b["id"], i])


static var forgets := 0   # how often a far town was let go (a screen that keeps count of the days it has had worked out begins again)


## Lets go of what is kept of a far town's people (GameTown.remove_far): who walks the far world for years passes many towns.
static func forget(place: String) -> void:
	forgets += 1
	GameFestivalWalk.forget(place)
	for k in _households.keys():
		if (k as String).begins_with(place + "/"):
			_households.erase(k)
	for kept in [_trips, _ahead]:
		for k in kept.keys():
			if (k as String).get_slice("|", 1).begins_with(place + "/"):
				kept.erase(k)


## Works on the trip of resident `i` ahead of need, looking at no more than `cells` cells of the ways it runs: true once it is known (`trip_of`
## then costs a lookup). The trip is the one `trip_of` finds, which takes it up from here if it is asked for first.
static func trip_ahead(d: GameDynasty, b: Dictionary, i: int, cells: int) -> bool:
	_short = maxi(1, cells)
	_put_off = false
	trip_of(d, b, i)
	var done := not _put_off
	_short = -1
	_put_off = false
	return done


## The points of the way on foot through the `stops` (tiles) over a GamePath ground, looked for whole and at once; [] if there is none.
static func way_through(ground: Dictionary, stops: Array, max_nodes: int) -> Array:
	return _route({"ground": ground, "legs": {}}, stops, max_nodes)


## The same, looking at no more than `cells` cells a call: {done, points}. `kept` ({ground, legs: {}}) holds what was found so far.
static func way_ahead(kept: Dictionary, stops: Array, max_nodes: int, cells: int) -> Dictionary:
	_short = maxi(1, cells)
	_put_off = false
	var pts := _route(kept, stops, max_nodes)
	var done := not _put_off
	_short = -1
	_put_off = false
	return {"done": done, "points": pts}


## The points of the way through the `stops` (tiles; a way found by `GamePath` between each pair), or [] if one cannot be found, or
## (`_put_off`) not yet. `kept` holds the ground and the searches between the stops, begun or done.
static func _route(kept: Dictionary, stops: Array, max_nodes: int) -> Array:
	var pts: Array = []
	for k in range(1, stops.size()):
		var a: Vector2i = stops[k - 1]
		var z: Vector2i = stops[k]
		var leg := "%d,%d>%d,%d" % [a.x, a.y, z.x, z.y]
		if not (kept["legs"] as Dictionary).has(leg):
			kept["legs"][leg] = GamePath.Search.new(kept["ground"], Vector3i(a.x, GamePath.SURFACE, a.y), Vector3i(z.x, GamePath.SURFACE, z.y), GamePath.data()["movers"]["walker"], max_nodes)
		var search: GamePath.Search = kept["legs"][leg]
		var was := search.expanded
		var over := search.advance(_short)
		if _short >= 0:
			_short = maxi(0, _short - (search.expanded - was))
		if not over:
			_put_off = true
			return []
		var found := search.result()
		if not bool(found.get("found", false)):
			return []
		for c in found["path"]:
			var v := Vector2(float(c.x) + 0.5, float(c.z) + 0.5)
			if pts.is_empty() or (pts[pts.size() - 1] as Vector2) != v:
				pts.append(v)
	return pts


## Where resident `i` of `b` is out of doors at `hour`: {x, z, dx} (tiles; `dx` the way they face, -1 or 1), or {} when they are
## indoors (or in the service where they work).
static func outside(d: GameDynasty, b: Dictionary, i: int, hour: float) -> Dictionary:
	var trip := trip_of(d, b, i)
	if trip.is_empty():
		return {}
	if str(trip["work"]) == GameFestivalWalk.WORK:
		return GameFestivalWalk.outside(d, b, i, trip, hour)
	var on := along(trip, hour)
	if not bool(on["out"]):
		return {}
	var e := _at(trip["path"], float(on["s"]), bool(on["forward"]))
	if bool(on["still"]):
		e["dx"] = 1 if _h(str(b["id"]) + str(i)) % 2 == 0 else -1
	return e


## How far along the way of a `trip` its walker is at `hour`: {s (tiles from the home door), out (out of doors; else in at the end they
## are at: home at 0, the place they work at the way's end), forward (walking from home), still (standing in a field)}.
static func along(trip: Dictionary, hour: float) -> Dictionary:
	if str(trip["work"]) == GameFestivalWalk.WORK:
		return GameFestivalWalk.along(trip, hour)
	if hour < float(trip["leave"]) or hour >= float(trip["back"]):
		return {"s": 0.0, "out": false, "forward": true, "still": false}
	var walk_h := float(trip["walk"])
	var hours := float(trip["hours"])
	var t := hour - float(trip["leave"])
	var length := float(trip["length"])
	if t < walk_h:
		return {"s": t / walk_h * length, "out": true, "forward": true, "still": false}
	if t < walk_h + hours:
		match str(trip["work"]):
			"field":
				return {"s": length, "out": true, "forward": true, "still": true}
			"patrol":   # to and fro along the streets at walking pace
				var far := _paced(length, t - walk_h)
				var back := far >= length
				return {"s": (2.0 * length - far) if back else far, "out": true, "forward": not back, "still": false}
		return {"s": length, "out": false, "forward": true, "still": false}   # inside the service
	return {"s": maxf(0.0, round_end(str(trip["work"]), length, hours) - (t - walk_h - hours) / walk_h * length), "out": true, "forward": false, "still": false}


## How far a patrol of `length` tiles has paced after `hours` of its shift, within one round (out and back): it begins at the far end, where the
## walk from home ends, and turns back.
static func _paced(length: float, hours: float) -> float:
	return fmod(length + hours * float(data()["walk"]["tiles_per_hour"]), 2.0 * length)


## How far from home (tiles along the way) somebody is as their shift of `hours` ends, where the walk home begins: the far end, or for a
## patrol wherever on the round they are.
static func round_end(work: String, length: float, hours: float) -> float:
	if work != "patrol" or length <= 0.0:
		return length
	var far := _paced(length, hours)
	return 2.0 * length - far if far >= length else far


## The point `target` tiles along `pts`, facing the way of travel (reversed when not `forward`).
static func _at(pts: Array, target: float, forward: bool) -> Dictionary:
	var run := 0.0
	for k in range(1, pts.size()):
		var a: Vector2 = pts[k - 1]
		var c: Vector2 = pts[k]
		var seg := a.distance_to(c)
		if run + seg >= target or k == pts.size() - 1:
			var f := 0.0 if seg <= 0.0 else clampf((target - run) / seg, 0.0, 1.0)
			var p := a.lerp(c, f)
			var dirx := signf(c.x - a.x) * (1.0 if forward else -1.0)
			return {"x": p.x, "z": p.y, "dx": int(dirx) if dirx != 0.0 else 1}
		run += seg
	return {}


## The guards of a gate (GameWalls.gates): everyone who holds it over the day, `per_shift` for each shift, as [{id, class, race,
## color, creature "", scale, service "", job (the post job's name), job_id, shift, from, to, gate, place, post (the tile they stand
## on), dx}]. A guard's race comes from their town's races by the id; the colour is the town's (a far town's, the authored town whose
## banner it flies: GameWalls.banner_of). No dice.
static func guards(g: Dictionary) -> Array:
	if g.has("own"):   # (a settlement of the house's: only its watch keeps it, GameTownGuard)
		return []
	var gd: Dictionary = data()["guards"]
	var place := str(g["place"])
	var kin := GameWalls.banner_of(place)
	var races: Array = data()["races"].get(kin, ["human"])
	var job := _post_job(str(gd["job"]))
	var out: Array = []
	var posts: Array = g["posts"]
	for sh in gd["shifts"]:
		for i in int(gd["per_shift"]):
			var id := "%s:%s%d" % [g["id"], sh["id"], i]
			var race := str(races[_h(id + "r") % races.size()])
			var post: Vector2i = posts[i % posts.size()] if not posts.is_empty() else g["centre"]
			out.append({"id": id, "class": str(gd["class"]), "race": race, "color": str(gd["colors"].get(kin, "#b8403a")), "creature": "", "scale": scale_of(race),
				"service": "", "job": str(job.get("name", "Gate guard")), "job_id": str(gd["job"]), "shift": str(sh["id"]), "from": float(sh["from"]), "to": float(sh["to"]),
				"gate": str(g["id"]), "place": place, "post": post, "dx": 1 if i % 2 == 0 else -1})
	return out


static func _post_job(id: String) -> Dictionary:
	for j in data()["jobs"]:
		if str(j["id"]) == id:
			return j
	return {}


## Whether a shift holds the post at `hour` (a night shift runs past midnight).
static func on_shift(from_h: float, to_h: float, hour: float) -> bool:
	var h := fposmod(hour, 24.0)
	return (h >= from_h and h < to_h) if from_h < to_h else (h >= from_h or h < to_h)


## The guards standing at a gate at `hour`: [{... as `guards`, x, z (the middle of their post tile)}].
static func guards_on(g: Dictionary, hour: float) -> Array:
	var out: Array = []
	for r in guards(g):
		if on_shift(float(r["from"]), float(r["to"]), hour):
			var p: Vector2i = r["post"]
			var o: Dictionary = (r as Dictionary).duplicate()
			o["x"] = float(p.x) + 0.5
			o["z"] = float(p.y) + 0.5
			out.append(o)
	return out


## Everyone out of doors within `radius` tiles of (x, z) at `hour`: [{id, class, race, color, x, z, dx, job}], the gate guards
## on duty included. A walker from a house has its building (`home`) and which of its people they are (`n`).
## With `cells` (0 or more) nobody waits for ways not yet known: those people are left out, and one way is worked on by that many cells.
static func walkers_near(d: GameDynasty, x: float, z: float, radius: float, hour: float, cells: int = -1) -> Array:
	var out: Array = []
	for g in GameWalls.all_gates():
		var gc: Vector2i = g["centre"]
		if Vector2(float(gc.x), float(gc.y)).distance_to(Vector2(x, z)) > radius + 8.0:
			continue
		for r in guards_on(g, hour):
			out.append({"id": r["id"], "class": r["class"], "race": r["race"], "color": r["color"], "creature": "", "scale": r["scale"], "x": r["x"], "z": r["z"], "dx": r["dx"],
				"job": r["job"], "job_id": r["job_id"], "place": r["place"], "gate": r["gate"]})
	out.append_array(GameSettleFolk.walkers_near(d, x, z, radius, hour))   # (nobody without a kingdom)
	var about := maxf(float(GameTown.setting("max_reach")), float(data()["walk"]["field_from"]) + float(data()["walk"]["field_span"]))   # (as far out as the fields its farmers stand in)
	var list := GameTown.all()
	for place in GameTown.far_ids():   # (the towns of the far world that stand near)
		if Vector2(GameTown.middle(place)).distance_to(Vector2(x, z)) <= radius + about:
			list = list + GameTown.far_buildings(place)
	var feasts := {}   # the towns that keep their festival: those who go are asked for together
	for b in list:
		if str(b["kind"]) != "house":
			continue
		if Vector2(GameTown.middle(str(b["place"]))).distance_to(Vector2(x, z)) > radius + about:
			continue
		if not feasts.has(b["place"]):
			feasts[b["place"]] = GameFestivalWalk.going(d, str(b["place"]))
			if not (feasts[b["place"]] as Dictionary).is_empty():
				cells = GameFestivalWalk.walkers(d, str(b["place"]), hour, cells, out)
		var gone: Dictionary = feasts[b["place"]]
		var who := _household(b)
		for i in who.size():
			if not gone.is_empty() and gone.has("%s|%d" % [b["id"], i]):
				continue
			if cells >= 0 and not _trips.has("%d|%s|%d" % [d.seed_value, b["id"], i]):
				var known := cells > 0 and trip_ahead(d, b, i, cells)
				cells = 0   # (one of them at a time)
				if not known:
					continue
			elif not_yet(d, b, i):
				continue
			var o := outside(d, b, i, hour)
			if not o.is_empty():
				var r: Dictionary = who[i]
				out.append({"id": r["id"], "class": r["class"], "race": r["race"], "color": r["color"], "creature": r["creature"], "scale": r["scale"], "x": o["x"], "z": o["z"], "dx": o["dx"], "job": r["job"], "job_id": r["job_id"], "place": str(b["place"]), "gate": "", "home": b, "n": i})
	out.append_array(GameFamilyHome.walkers_near(d, x, z, radius, hour))   # (the heir's own family about their house)
	return out if d.town_alarm.is_empty() else GameTownAlarm.overlay(d, out, x, z, radius, "street")   # (those a danger has sent running are where they ran to)


static func validate() -> Array:
	var bad: Array = []
	var d := data()
	for k in ["settings", "classes", "races", "colors", "service", "walk", "jobs", "service_jobs", "sizes", "monsters"]:
		if not d.has(k):
			bad.append("villagers.json: %s is missing" % k)
	if not bad.is_empty():
		return bad
	if float(d["settings"].get("slot_hours", 0)) <= 0.0 or float(d["settings"]["slot_hours"]) > 24.0:
		bad.append("villagers.json: settings.slot_hours is above 0 and at most 24")
	var wk: Dictionary = d["walk"]
	for k in ["tiles_per_hour", "shift_hours", "depart_from", "depart_span", "max_nodes", "field_from", "field_span"]:
		if not wk.has(k) or typeof(wk[k]) not in [TYPE_FLOAT, TYPE_INT]:
			bad.append("villagers.json: walk.%s is missing or not a number" % k)
	if bad.is_empty() and (float(wk["tiles_per_hour"]) <= 0.0 or float(wk["shift_hours"]) < 0.0 or float(wk["depart_from"]) < 0.0 or float(wk["depart_span"]) < 0.0 or float(wk["field_from"]) < float(GameWorldGen.data()["settings"]["anchor_radius"]["town"]) or float(wk["field_span"]) < 0.0):
		bad.append("villagers.json: walk needs a positive speed, times from 0, and fields beyond the town's own ground")
	var kinds_seen := {}
	for o in GameTown.all():
		kinds_seen[str(o["kind"])] = true
	var weight_total := 0
	for j in d["jobs"]:
		var post := bool(j.get("post", false))
		if str(j.get("id", "")) == "" or str(j.get("name", "")) == "" or int(j.get("weight", 0)) < (0 if post else 1) or (post and int(j.get("weight", 0)) != 0) or float(j.get("hours", 0)) <= 0.0:
			bad.append("villagers.json: a job needs an id, a name, a weight of at least 1 (a post's is 0) and hours above 0")
			continue
		weight_total += int(j["weight"])
		if post:
			continue
		var w := str(j.get("work", ""))
		if w != "" and w not in ["field", "patrol"] and not kinds_seen.has(w):
			bad.append("villagers.json: the job '%s' works at '%s', which no town has" % [j["id"], w])
		if bad.is_empty() and float(wk["depart_from"]) + float(wk["depart_span"]) + 2.0 * 3.0 + float(j["hours"]) > 24.0:
			bad.append("villagers.json: a '%s' shift can run past the end of the day" % j["id"])
	if weight_total < 1:
		bad.append("villagers.json: there are no jobs")
	var st: Dictionary = d["settings"]
	for k in ["slot_hours", "area_per_person", "max_residents", "monster_percent"]:
		if not st.has(k):
			bad.append("villagers.json: settings.%s is missing" % k)
	if bad.is_empty() and (float(st["area_per_person"]) < 1.0 or int(st["max_residents"]) < 1 or int(st["monster_percent"]) < 0 or int(st["monster_percent"]) > 100):
		bad.append("villagers.json: area_per_person is at least 1, max_residents at least 1 and monster_percent 0 to 100")
	for r in d["sizes"]:
		if float(d["sizes"][r]) < 0.4 or float(d["sizes"][r]) > 3.0:
			bad.append("villagers.json: the size of %s is between 0.4 and 3 times a human's" % r)
	var known_classes: Array = GameData.load_json("res://data/art/classes.json").get("sprites", {}).keys()
	var known_races: Array = GameData.load_json("res://data/art/races.json").get("races", {}).keys()
	for r in known_races:
		if not d["sizes"].has(r):
			bad.append("villagers.json: the race %s has no size" % r)
	var largest := 0
	for tb in GameTown.all():
		if str(tb["kind"]) == "house":
			largest = maxi(largest, int(tb["w"]) * int(tb["h"]))
	for m in d["monsters"]:
		if not SpriteArtRef.has_creature(str(m.get("creature", ""))):
			bad.append("villagers.json: the monster '%s' has no art" % m.get("creature", ""))
		elif float(m.get("scale", 0)) < 0.4 or float(m["scale"]) > 3.0:
			bad.append("villagers.json: the monster '%s' is between 0.4 and 3 times a human's" % m["creature"])
		elif need_of(float(m["scale"])) > float(largest):
			bad.append("villagers.json: no house is big enough for the monster '%s' (it needs %.0f tiles, the largest house has %d)" % [m["creature"], need_of(float(m["scale"])), largest])
		for pl in m.get("places", []):
			if not GameTown.towns().has(pl):
				bad.append("villagers.json: the monster '%s' lives in %s, which is no town" % [m["creature"], pl])
	for c in d["classes"]:
		if not known_classes.has(c):
			bad.append("villagers.json: '%s' has no figure art" % c)
	for place in d["races"]:
		for r in d["races"][place]:
			if not known_races.has(r):
				bad.append("villagers.json: the race '%s' of %s has no art" % [r, place])
	for t in GameTown.towns():
		if not d["races"].has(t):
			bad.append("villagers.json: the town %s has no races" % t)
	for c in d["colors"]:
		if not Color.html_is_valid(str(c)):
			bad.append("villagers.json: '%s' is not a colour" % c)
	for k in d["service"]:
		var s: Dictionary = d["service"][k]
		if not known_classes.has(str(s.get("class", ""))) or not known_races.has(str(s.get("race", ""))) or not Color.html_is_valid(str(s.get("color", ""))):
			bad.append("villagers.json: the service person of %s needs a class and race with art and a colour" % k)
	bad.append_array(_guard_problems(d))
	# every service building of the towns has its person, and no one lives in a building too small to stand in
	for b in GameTown.all():
		var kind := str(b["kind"])
		if kind != "family" and kind != "board" and kind != "house" and not d["service"].has(kind):
			bad.append("villagers.json: the %s has no person" % kind)
		if kind == "house" and residents(b).is_empty():
			bad.append("villagers.json: a house with no residents")
	return bad


## Every gate of every town has its guards: the `guards` job is a post job, each shift has `per_shift` of them (at least 2) with art,
## and at every half hour of the day at least `per_shift` stand at each gate.
static func _guard_problems(d: Dictionary) -> Array:
	var bad: Array = []
	var gd: Variant = d.get("guards")
	if typeof(gd) != TYPE_DICTIONARY or not (gd as Dictionary).has_all(["job", "per_shift", "class", "shifts", "colors"]):
		return ["villagers.json: guards needs job, per_shift, class, shifts and colors"]
	var job := _post_job(str(gd["job"]))
	if job.is_empty() or not bool(job.get("post", false)) or str(job["name"]) != "Gate guard":
		bad.append("villagers.json: guards.job must be a post job named Gate guard")
	if int(gd["per_shift"]) < 2:
		bad.append("villagers.json: guards.per_shift is at least 2")
	var known_classes: Array = GameData.load_json("res://data/art/classes.json").get("sprites", {}).keys()
	if not known_classes.has(str(gd["class"])):
		bad.append("villagers.json: the guards' class has no figure art")
	for sh in gd["shifts"]:
		if float(sh.get("from", -1)) < 0.0 or float(sh.get("from", 99)) >= 24.0 or float(sh.get("to", -1)) < 0.0 or float(sh.get("to", 99)) >= 24.0 or float(sh["from"]) == float(sh["to"]):
			bad.append("villagers.json: a guard shift runs from an hour of the day to another")
	for place in GameWalls.walled():
		if not Color.html_is_valid(str(gd["colors"].get(place, ""))):
			bad.append("villagers.json: the guards of %s have no colour" % place)
	if not bad.is_empty():
		return bad
	var gates := GameWalls.all_gates()
	if gates.is_empty():
		bad.append("villagers.json: no town has a gate to guard")
	for g in gates:
		for k in 48:
			var hour := float(k) / 2.0
			var on := guards_on(g, hour)
			if on.size() < int(gd["per_shift"]):
				bad.append("villagers.json: only %d gate guards stand at %s at %.1f o'clock" % [on.size(), g["id"], hour])
				break
		for r in guards(g):
			if str(r["job"]) != "Gate guard":
				bad.append("villagers.json: a guard of %s is not a Gate guard" % g["id"])
	return bad
