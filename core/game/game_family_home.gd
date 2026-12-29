## The heir's family where they live (core, no UI; rules in data/world/family_home.json, words in the `family` catalog
## data/text/family_home.json). Who they are is read from what the game keeps and nothing else: the spouse, the children still at home
## (GameFamilyDrama.at_home, their years by age_of), brothers, sisters and kin who stand by the house (GameKin; not one wed away, wandering
## or governing a town: GameCrown), and an old heir who stepped down (GameLife's advisor). So a birth, a death, a wedding, a match or a
## succession is true in the open world at once, and a house with nobody shows nobody.
## THEIR DAY is a pure function of who they are and the hour: in bed by night, at table for meals, and between them out in the yard or the
## square, twice a day, by their stage of life (`days`). The family house is handed to GameVillagers as a house with `people` and `trips` of its
## own (`home`, as GameSettleFolk does), so they walk, are talked to and run indoors from danger like anyone (GameTownAlarm), and nobody can
## fight or hurt them.
## WHAT THEY SAY is true: `events` are read from the state, and what they offer to do are the life screen's and the Bloodline panel's own actions
## (GameLife.mentor, GameFamilyDrama.name_heir, hear, sit_down), with their own reasons for not being had.
## Nobody thinks but near the house: a way is looked for one at a time as the heir comes near, and kept. No dice of the dynasty's. The one thing
## saved is `GameDynasty.homecoming`, when the heir was last at home, for the words at the door.
class_name GameFamilyHome
extends RefCounted

const PATH := "res://data/world/family_home.json"
const LINES := "res://data/text/family_home.json"
const ID := "kin:"
const STAGES := ["babe", "small", "child", "youth", "grown", "spouse", "sibling", "elder"]
const YOUNG := ["babe", "small", "child", "youth", "grown"]   # the heir's own children, by their years
const EVENTS := ["death", "home", "wound", "hurt", "birth", "wedding", "sick", "match", "wed", "left", "named", "sore"]
const NOTE_TICKS := 15   # how often the heir's comings and goings are looked at
const VALS := ["heir", "parent", "name", "dead", "span", "wound", "child", "house", "year", "sick", "trait", "age", "other", "word", "text", "n"]

static var _cache: Dictionary = {}
static var _lines: Dictionary = {}
static var _counts: Dictionary = {}
static var _town: Array = [null]       # the list of buildings the house was found in (GameTown.all): another list, another layout
static var _house: Dictionary = {}
static var _trips: Dictionary = {}     # "seed|person|stage|half" -> the way out and back (GameVillagers.trip_of's shape), {} for none
static var _homes: Dictionary = {}     # half of the day -> the house with its people and trips
static var _people: Array = []
static var _sig := 0
static var _heir: GameHeir = null
static var _known := false             # every way of the household is worked out
static var _rooms: Dictionary = {}     # a use -> its cells in the house's own rooms
static var _begun: Dictionary = {}     # the way being looked for: {id, attempt, stops, kept}
static var searches := 0               # ways begun (tests)


static func data() -> Dictionary:
	if _cache.is_empty():
		_cache = GameData.load_json(PATH)
	return _cache


static func setting(key: String) -> float:
	return float(data()["settings"][key])


# ---------------------------------------------------------------- the words

static func lines() -> Dictionary:
	if _lines.is_empty():
		_lines = GameData.load_json(LINES).get("lines", {})
		_counts = {}
		for k in _lines:
			var i := (k as String).rfind(".")
			if i > 0 and (k as String).substr(i + 1).is_valid_int():
				_counts[(k as String).left(i)] = int(_counts.get((k as String).left(i), 0)) + 1
	return _lines


static func text(key: String, vals: Dictionary = {}) -> String:
	var src := str(lines().get(key, key))
	var line := GameLocale.text("family", key, src)
	return GameText.fill(line, vals) if line == src else line.format(vals)


static func variants(group: String) -> int:
	lines()
	return int(_counts.get(group, 0))


static func _say(group: String, h: int, vals: Dictionary) -> String:
	var n := variants(group)
	return "" if n == 0 else GameText.cap_first(text("%s.%d" % [group, h % n + 1], vals))


static func _h(parts: Array) -> int:
	return absi(hash(parts))


# ---------------------------------------------------------------- who they are

## Whether someone GameVillagers or GameTalk names is of the heir's family.
static func is_kin(who: Dictionary) -> bool:
	return str(who.get("id", "")).begins_with(ID)


static func _drama(d: GameDynasty, key: String) -> Array:
	return d.bloodline.get("drama", {}).get(key, [])


## The family at home, for looking only: [{id, name, word ("your daughter"), stage (STAGES), age (-1 when not known), index (among the heir's
## children, else -1), unit (GameHeir), look (who is drawn: `unit`, or a young
## child in play clothes), and what GameVillagers.residents gives of a person}]. Kept until something of it changes.
static func people(d: GameDynasty) -> Array:
	if d.heir == null or d.state != "life":
		return []
	var h := d.heir
	var parts: Array = [d.seed_value, d.gen, floori(d.world.year), floori(h.age), h.sex, 0 if h.spouse == null else h.spouse.get_instance_id(), _drama(d, "kids").size(), str(d.saga.get("advisor", {}).get("name", ""))]
	for c in h.children:
		parts.append(c.get_instance_id())
	for g in _drama(d, "gone"):
		parts.append(int(g["id"]))
	for k in d.bloodline.get("kin", []):
		parts.append_array([k["name"], k["role"], k["gen"]])
	if d.kingdom.has("crown"):
		for g in GameCrown.governors(d):
			parts.append_array([g["id"], g["name"]])
	var sig := hash(parts)
	if sig != _sig or not is_same(_heir, h):
		_sig = sig
		_heir = h
		_people = _who(d)
		_homes = {}
		_known = false
		_let_go(d)
	return _people


## Someone no longer of the household is not left running in the street (GameTownAlarm keeps those it has stirred).
static func _let_go(d: GameDynasty) -> void:
	if d.town_alarm.is_empty():
		return
	for id in (d.town_alarm["who"] as Dictionary).keys():
		if str(id).begins_with(ID) and not _people.any(func(p): return p["id"] == id):
			d.town_alarm["who"].erase(id)


static func _who(d: GameDynasty) -> Array:
	var out: Array = []
	var h := d.heir
	var posted := {}   # who governs a town lives there
	if d.kingdom.has("crown"):
		for g in GameCrown.governors(d):
			posted[int(g["id"]) if int(g["id"]) != 0 else str(g["name"])] = true
	if h.spouse != null:
		out.append(_person(d, "%d" % h.spouse.id, h.spouse, "wife" if h.spouse.sex == GameSex.FEMALE else "husband", "spouse"))
	for c in GameFamilyDrama.at_home(d):
		if not posted.has(c.id):
			out.append(_person(d, "%d" % c.id, c, _child_word(c), stage_of(d, c), GameFamilyDrama.age_of(d, c), h.children.find(c)))
	var away := {}   # the heir's own who are gone from the house, by name
	for g in _drama(d, "gone"):
		var c := GameFamilyDrama.child(d, int(g["id"]))
		if c != null:
			away[c.full_name()] = c
	var near: Array = []
	for k in d.bloodline.get("kin", []):
		var role := str(k["role"])
		var full := str(k["name"])
		if role not in ["twin", "helper", "returned"] or posted.has(full) or int(k["gen"]) < d.gen - 1 or near.any(func(o): return o["name"] == full):
			continue
		if role == "helper" and (away.has(full) or int(k["gen"]) < d.gen):   # (wed into another house, or it cannot be told: they are not said to live here)
			continue
		near.append(k)
	for k in near.slice(maxi(0, near.size() - int(setting("kin_most")))):
		var full := str(k["name"])
		if away.has(full):   # a child of the heir's who came home from wandering
			var c: GameHeir = away[full]
			out.append(_person(d, "%d" % c.id, c, _child_word(c), "grown", GameFamilyDrama.age_of(d, c), h.children.find(c), "returned"))
			continue
		var own: bool = int(k["gen"]) >= d.gen
		var twin: bool = str(k["role"]) == "twin"
		out.append(_person(d, full, _figure(full, str(k["race_id"]), str(k["class_id"])), ("twin" if twin else "sibling") if own else "kin", "elder" if twin and not own else "sibling", -1, -1, str(k["role"])))
	var a: Dictionary = d.saga.get("advisor", {})
	if not a.is_empty():
		var given := str(a["name"]).get_slice(" ", 0)
		out.append(_person(d, "advisor:%s" % a["name"], _figure(str(a["name"]), str(a.get("race_id", h.race_id)), str(a.get("class_id", h.class_id))), "parent" if given in h.parent_names else "old_head", "elder", -1, -1, "advisor"))
	return out


static func _child_word(c: GameHeir) -> String:
	return ("foster_" if GameKin.is_fostered(c) else "") + ("daughter" if c.sex == GameSex.FEMALE else ("son" if c.sex == GameSex.MALE else "child"))


## A figure for one of whom only the name, the people and the calling are kept.
static func _figure(full: String, race: String, cls: String) -> GameHeir:
	var u := GameHeir.new()
	u.id = _h(["kin", full]) % 1000000
	u.name = full.get_slice(" ", 0)
	u.surname = full.trim_prefix(u.name).strip_edges()
	u.race_id = race if GameData.races.has(race) else "human"
	u.class_id = cls if GameData.classes.has(cls) else "warrior"
	return u


static func _person(d: GameDynasty, id: String, u: GameHeir, word: String, stage: String, age: int = -1, index: int = -1, role: String = "") -> Dictionary:
	var said := text("word.%s" % word)
	var label := text("format.name", {"name": u.name, "word": said})
	var grown := 1.0
	if stage in YOUNG:
		grown = lerpf(setting("babe_size"), 1.0, _share(d, u))
	elif stage == "elder":
		grown = setting("elder_size")
	return {"id": ID + id, "name": u.name, "word": said, "stage": stage, "age": age, "index": index, "role": role, "unit": u, "look": _dressed(u, stage), "class": u.class_id, "race": u.race_id, "creature": "",
		"color": str(data()["color"]), "service": "", "scale": GameVillagers.scale_of(u.race_id) * grown, "job": {"id": "kin", "name": label, "work": ""}}


## The figure somebody is drawn as (SpriteArt.figure): their own, but a child too young for a calling has none of its arms and armour yet: the
## same face, hair and shirt in plain clothes (`plain_class`).
static func _dressed(u: GameHeir, stage: String) -> GameHeir:
	if stage not in data()["plain_stages"]:
		return u
	var o := GameHeir.new()
	o.id = u.id
	o.name = u.name
	o.surname = u.surname
	o.race_id = u.race_id
	o.class_id = str(data()["plain_class"])
	return o


static func person(d: GameDynasty, id: String) -> Dictionary:
	for p in people(d):
		if p["id"] == id:
			return p
	return {}


## The age at which a child of the house is grown, as the game has it (GameFamilyDrama.is_grown).
static func grown_at(c: GameHeir) -> int:
	return maxi(GameFamilyDrama.ADULT, int(ceil(c.adult_age())))


## How far grown a child is, 0 to 1. One whose birth is not known is a child, and no more is said of it.
static func _share(d: GameDynasty, c: GameHeir) -> float:
	var age := GameFamilyDrama.age_of(d, c)
	return setting("unknown_share") if age < 0 else clampf(float(age) / float(grown_at(c)), 0.0, 1.0)


static func stage_of(d: GameDynasty, c: GameHeir) -> String:
	var share := _share(d, c)
	for s in data()["stages"]:
		if share < float(s["until"]):
			return str(s["id"])
	return "grown"


# ---------------------------------------------------------------- the house and the day

## The family house as GameTown has it, {} when no town has one.
static func house() -> Dictionary:
	var all := GameTown.all()
	if not is_same(all, _town):
		_town = all
		_house = {}
		_trips = {}
		_begun = {}
		_homes = {}
		_known = false
		for b in all:
			if str(b["kind"]) == "family":
				_house = b
				break
	return _house


## The house with its people and their ways out this half of the day, as GameVillagers reads a house with people of its own; {} when nobody lives
## in it. Someone whose way is not known yet is at home.
static func home(d: GameDynasty, hour: float) -> Dictionary:
	var b := house()
	var who := people(d)
	return {} if b.is_empty() or who.is_empty() else _home(d, b, who, hour)


static func _home(d: GameDynasty, b: Dictionary, who: Array, hour: float) -> Dictionary:
	var half := 0 if hour < setting("noon") else 1
	if not _homes.has(half):
		var o := b.duplicate()
		o["kind"] = "house"
		o["family"] = true
		o["people"] = who
		o["trips"] = who.map(func(p): return _trips.get(_key(d, p, half), {}))
		_homes[half] = o
	return _homes[half]


## A building as those who draw it inside want it: the family house with the family in it, any other as it is.
static func lived_in(d: GameDynasty, b: Dictionary) -> Dictionary:
	if str(b["kind"]) != "family":
		return b
	var o := home(d, GameDay.hour(d))
	return b if o.is_empty() or o["id"] != b["id"] else o


static func _key(d: GameDynasty, p: Dictionary, half: int) -> String:
	return "%d|%s|%s|%d" % [d.seed_value, p["id"], p["stage"], half]


## Works on the household's ways out, one after another, looking at no more than `cells` cells of the ground in a call. True once all are known.
static func warm(d: GameDynasty) -> bool:
	return _warm(d, people(d))


static func _warm(d: GameDynasty, who: Array) -> bool:
	if _known or who.is_empty():
		return true
	var b := house()
	for p in who:
		for half in 2:
			var key := _key(d, p, half)
			if not _trips.has(key):
				var trip: Variant = _trip(d, b, p, half, key)
				if trip != null:
					_trips[key] = trip
					_begun = {}
					_homes.erase(half)
				return false
	_known = true
	return true


## The way out and back of one of them for half the day, {} when they stay in, or null when it is not found out yet (`_begun` keeps how far
## the search has come: it goes on from there, and finds what it would have found at once).
static func _trip(d: GameDynasty, b: Dictionary, p: Dictionary, half: int, id: String) -> Variant:
	var plan: Array = data()["days"][p["stage"]][half]
	if plan.is_empty():
		return {}
	var when: Dictionary = data()["halves"][half]
	var leave := float(when["from"]) + float(_h([id, "leave"]) % 1000) / 1000.0 * float(when["spread"])
	var speed := float(GameVillagers.data()["walk"]["tiles_per_hour"])
	var about := str(plan[1]) == "about"
	if _begun.get("id", "") != id:
		_begun = {"id": id, "attempt": 0}
	while int(_begun["attempt"]) < int(setting("tries")):
		if not _begun.has("stops"):
			var stops: Array = [b["door"]]
			for k in (int(setting("round_stops")) if about else 1):
				var t := _spot_out(d, b, str(plan[0]), [id, _begun["attempt"], k])
				if t != GameWorldGen.NOWHERE and t != stops.back():
					stops.append(t)
			_begun["stops"] = stops
			_begun["kept"] = {"ground": GamePath.world_ground(d, {}, GameWorldGen.MINE_SITE, false), "legs": {}}
			searches += 1
		var pts: Array = []
		if (_begun["stops"] as Array).size() > 1:
			var got := GameVillagers.way_ahead(_begun["kept"], _begun["stops"], int(setting("max_nodes")), int(setting("cells")))
			if not bool(got["done"]):
				return null
			pts = got["points"]
		_begun["attempt"] = int(_begun["attempt"]) + 1
		_begun.erase("stops")
		var length := 0.0
		for k in range(1, pts.size()):
			length += (pts[k - 1] as Vector2).distance_to(pts[k])
		var walk := length / speed
		var hours := float(when["back"]) - leave - 2.0 * walk
		if length <= 0.0 or hours < setting("least_hours"):
			return null   # (another place is tried next time)
		var work := "patrol" if about else "field"   # (to and fro, or standing there: GameVillagers.along)
		return {"leave": leave, "back": leave + walk + hours + GameVillagers.round_end(work, length, hours) / speed, "path": pts, "length": length, "walk": walk, "hours": hours, "work": work}
	return {}


## Open ground for somebody to be on: in the yard (round the house's door) or the town's square, or NOWHERE.
static func _spot_out(d: GameDynasty, b: Dictionary, place: String, salt: Array) -> Vector2i:
	var ring: Array = data()["places"][place]
	var mid: Vector2i = b["door"]
	if place == "square":
		var a := GameWorldGen.anchor(str(b["place"]))
		mid = Vector2i(int(a["x"]), int(a["z"]))
	for k in 12:
		var ang := float(_h(salt + ["angle", k]) % 3600) / 3600.0 * TAU
		var r := lerpf(float(ring[0]), float(ring[1]), float(_h(salt + ["far", k]) % 1000) / 1000.0)
		var t := mid + Vector2i(roundi(cos(ang) * r), roundi(sin(ang) * r))
		if t != mid and GameBehaviour.ground_walkable(d, t.x, t.y, false, true) and GameWalls.inside(str(b["place"]), t) == GameWalls.inside(str(b["place"]), mid):
			return t
	return GameWorldGen.NOWHERE


## The family out of doors within `radius` tiles of (x, z), as GameVillagers.walkers_near gives a villager.
static func walkers_near(d: GameDynasty, x: float, z: float, radius: float, hour: float) -> Array:
	var out: Array = []
	var b := house()
	var here := Vector2(x, z)
	if b.is_empty() or here.distance_to(Vector2(b["door"])) > radius + setting("think_tiles"):
		return out
	var who := people(d)
	if who.is_empty():
		return out
	_warm(d, who)
	var o := _home(d, b, who, hour)
	for i in (o["people"] as Array).size():
		var at := GameVillagers.outside(d, o, i, hour)
		if at.is_empty() or here.distance_to(Vector2(float(at["x"]), float(at["z"]))) > radius + 2.0:
			continue
		var p: Dictionary = o["people"][i]
		out.append({"id": p["id"], "class": p["class"], "race": p["race"], "color": p["color"], "creature": "", "scale": p["scale"], "look": p["look"], "x": at["x"], "z": at["z"], "dx": at["dx"],
			"job": p["job"]["name"], "job_id": "kin", "place": str(b["place"]), "gate": "", "home": o, "n": i})
	return out


## Whether the heir is where some of the family may be seen: about the house, or in its rooms.
static func near(d: GameDynasty, at: Vector2i, space: String) -> bool:
	if space != "world":
		return space == GameGoal.house_space() and not people(d).is_empty()
	var b := house()
	return not b.is_empty() and Vector2(at).distance_to(Vector2(b["door"])) <= setting("think_tiles") * 3.0 and not people(d).is_empty()


static func asleep(p: Dictionary, hour: float) -> bool:
	var bed: Array = data()["bed"]["young" if p["stage"] in ["babe", "small"] else "grown"]
	return hour >= float(bed[0]) or hour < float(bed[1])


static func meal(hour: float) -> bool:
	return data()["meals"].any(func(m): return hour >= float(m[0]) and hour < float(m[1]))


## The cell of a list somebody (the `i`th) has this hour: nobody shares one while there is room, and they move about every `slot_hours`.
static func _cell(cells: Array, i: int, hour: float, stay: bool) -> Vector2i:
	var turn := 0 if stay else _h(["slot", floori(hour / setting("slot_hours"))]) % cells.size()
	var c: Variant = cells[(turn + i) % cells.size()]
	return c if c is Vector2i else Vector2i(int(c[0]), int(c[1]))


## Where the `i`th of the house is in it with its roof off, as GameVillagers.spot has it: {cell, asleep}.
static func spot(b: Dictionary, i: int, hour: float) -> Dictionary:
	var lies := asleep(b["people"][i], hour)
	var plan: Dictionary = data()["plan"]
	var c := _cell(plan["beds"] if lies else (plan["table"] if meal(hour) else plan["floor"]), i, hour, lies or meal(hour))
	return {"cell": Vector2i(clampi(c.x, 0, int(b["w"]) - 1), clampi(c.y, 0, int(b["h"]) - 1)), "asleep": lies}


## The cells of the house's own rooms (GameSpaces) used for something: "beds" (two tiles long), "table" or "floor"; clear of the doors and the
## way in.
static func room_cells(use: String) -> Array:
	if _rooms.has(use):
		return _rooms[use]
	var out: Array = []
	var space := GameGoal.house_space()
	var keep: Array = [GameInterior.entry()]
	for door in GameSpaces._layout(space).get("doors", []):
		keep.append(Vector2i(int(door["at"][0]), int(door["at"][1])))
	for id in data()["rooms"][use]:
		for r in GameSpaces.rooms(space):
			if str(r["id"]) != str(id):
				continue
			var c: Array = r["rect"]
			for dz in int(c[3]):
				for dx in range(0, int(c[2]) - (1 if use == "beds" else 0), 2 if use == "beds" else 1):
					var t := Vector2i(int(c[0]) + dx, int(c[1]) + dz)
					if not keep.any(func(k): return k == t or k == t + Vector2i.RIGHT if use == "beds" else absi(k.x - t.x) + absi(k.y - t.y) <= 1):
						out.append(t)
	if use == "floor":   # (spread over the rooms, not one row of them)
		out.sort_custom(func(a, b): return _h(["floor", a.x, a.y]) < _h(["floor", b.x, b.y]))
	_rooms[use] = out
	return out


## The family in the house's rooms now, for the heir who has gone in by its door: [person and x, z (tiles of the room's floor), cell, asleep].
static func indoors(d: GameDynasty) -> Array:
	var out: Array = []
	var hour := GameDay.hour(d)
	var o := home(d, hour)
	if o.is_empty():
		return out
	warm(d)
	o = home(d, hour)
	for i in (o["people"] as Array).size():
		if not GameVillagers.present(d, o, i, hour):
			continue
		var p: Dictionary = o["people"][i]
		var lies := asleep(p, hour)
		var c := _cell(room_cells("beds" if lies else ("table" if meal(hour) else "floor")), i, hour, lies or meal(hour))
		out.append(p.merged({"cell": c, "x": float(c.x) + (1.0 if lies else 0.5), "z": float(c.y) + 0.5, "asleep": lies}))
	return out


## The one of the family the heir would talk to indoors, standing at a cell of the house, as GameTalk.nearby names people; {} for none. In the
## bedroom the heir's own rest comes first.
static func beside(d: GameDynasty, space: String, tile: Vector2i) -> Dictionary:
	if space != GameGoal.house_space() or GameSpaces.room_at(space, tile.x, tile.y) == str(GameGoal.setting("home_room")):
		return {}
	var best := {}
	for p in indoors(d):
		var far := Vector2(float(p["x"]), float(p["z"])).distance_to(Vector2(tile) + Vector2(0.5, 0.5))
		if far <= setting("reach_inside") and (best.is_empty() or far < float(best["dist"])):
			best = {"id": p["id"], "job_id": "kin", "job": p["job"]["name"], "work": "", "race": p["race"], "class": p["class"], "scale": p["scale"], "creature": "", "place": str(house()["place"]),
				"gate": "", "x": p["x"], "z": p["z"], "asleep": p["asleep"], "dist": far, "where": "house"}
	return best


# ---------------------------------------------------------------- the heir comes home

## Notes the heir at home or away (GameSandbox.step, now and then): one who has been away for `away_days` of the world's days, or a year, comes
## home to words about it. Kept only while there is a family, and begun again with each heir.
static func note(sb: GameSandbox) -> void:
	var d := sb.d
	if people(d).is_empty():
		return
	var b := house()
	var here := not b.is_empty() and (sb.space == GameGoal.house_space() or (sb.space == "world" and sb.heir_point().distance_to(Vector2(b["door"])) <= setting("home_tiles")))
	var c := d.homecoming
	if c.is_empty() or int(c["heir"]) != d.heir.id:
		if here:
			d.homecoming = {"heir": d.heir.id, "day": GameDay.day_number(d), "year": floori(d.world.year), "out": false}
		return
	if not here:
		c["out"] = true
		return
	var day := GameDay.day_number(d)
	var year := floori(d.world.year)
	if bool(c["out"]) and (day - int(c["day"]) >= int(setting("away_days")) or year > int(c["year"])):
		c["days"] = maxi(0, day - int(c["day"]))
		c["years"] = maxi(0, year - int(c["year"]))
		c["back"] = day
		c["back_year"] = year
	c["day"] = day
	c["year"] = year
	c["out"] = false


## How long the heir had been away when they came home, in words, or "" when they were not gone long or it is some time ago.
static func away_words(d: GameDynasty) -> String:
	var c := d.homecoming
	if not c.has("back") or int(c["heir"]) != d.heir.id or GameDay.day_number(d) - int(c["back"]) > int(setting("back_days")) or floori(d.world.year) != int(c["back_year"]):
		return ""
	var years := int(c["years"])
	if years > 0:
		return text("span.year") if years == 1 else text("span.years", {"n": GameText.num(years)})
	return text("span.days", {"n": GameText.num(int(c["days"]))})


## The saved record made safe: anything of the wrong kind is no record.
static func load_homecoming(v: Variant) -> Dictionary:
	var out := {}
	if typeof(v) != TYPE_DICTIONARY:
		return out
	for k in ["heir", "day", "year"]:
		if not GameLoad.is_num(v.get(k)) or absf(float(v[k])) > 1.0e12:
			return {}
		out[k] = int(v[k])
	out["out"] = typeof(v.get("out")) == TYPE_BOOL and bool(v["out"])
	for k in ["days", "years", "back", "back_year"]:
		if not GameLoad.is_num(v.get(k)) or absf(float(v[k])) > 1.0e12:
			return {"heir": out["heir"], "day": out["day"], "year": out["year"], "out": out["out"]}
	for k in ["days", "years", "back", "back_year"]:
		out[k] = int(v[k])
	return out


# ---------------------------------------------------------------- what has happened

## What the family has to speak of, the weightiest first, each read from the state as it is: [{key (EVENTS), id (whose it is, "" for the heir's or
## the house's), vals}].
static func events(d: GameDynasty) -> Array:
	var out: Array = []
	var h := d.heir
	var add := func(key: String, vals: Dictionary = {}, id: String = "") -> void: out.append({"key": key, "id": id, "vals": vals})
	if int(h.life.get("grief", 0)) > 0 and str(d.last_death.get("name", "")) != "":
		add.call("death", {"dead": str(d.last_death["name"]).get_slice(" ", 0)})
	if away_words(d) != "":
		add.call("home", {"span": away_words(d)})
	var hurts: Array = h.life.get("injuries", [])
	if not hurts.is_empty():
		add.call("wound", {"wound": text("wound.%s" % hurts.back())})
	elif float(h.hp) < float(h.max_hp()) * setting("hurt_below"):
		add.call("hurt")
	var kids := GameFamilyDrama.at_home(d)
	var babes := kids.filter(func(c): return GameFamilyDrama.age_of(d, c) == 0)
	if not babes.is_empty():
		add.call("birth", {"child": babes.back().name}, ID + str(babes.back().id))
		if h.spouse != null and babes.size() == h.children.size():
			add.call("wedding", {"other": h.spouse.name}, ID + str(h.spouse.id))
	for u in ([h.spouse] if h.spouse != null else []) + kids:
		if not u.diseases.is_empty():
			add.call("sick", {"child": u.name, "sick": GameDisease.disease_name(str(u.diseases[0]["id"])).to_lower()}, ID + str(u.id))
	for m in GameFamilyDrama.matches(d):
		add.call("match", {"child": m["name"], "house": m["house_name"], "year": GameText.num(int(m["year"])), "heart": m["heart"]}, ID + str(m["id"]))
	var chosen := GameFamilyDrama.favoured(d)
	if chosen != null:
		add.call("named", {"child": chosen.name}, ID + str(chosen.id))
	var minds := GameHeirship.sorest(d)   # who minds that it is to be another (GameHeirship), before it breaks
	if not minds.is_empty():
		add.call("sore", {"child": minds[0]["c"].name, "other": GameHeirship.likely(d).name}, ID + str(minds[0]["c"].id))
	for g in _drama(d, "gone"):
		var c := GameFamilyDrama.child(d, int(g["id"]))
		if c != null:
			add.call("wed" if str(g["why"]) == "wed" else "left", {"child": c.name, "house": str(g.get("house", ""))}, ID + str(c.id))
	return out


## An event in the words of one of the family: their own when it is theirs, a small child's when there are any. "" when they have none for it.
static func _tell(e: Dictionary, p: Dictionary, h: int, vals: Dictionary) -> String:
	var all := vals.merged(e["vals"], true)
	if e["id"] == p["id"]:
		return _say("own.match.%s" % e["vals"]["heart"] if e["key"] == "match" else "own.%s" % e["key"], h, all)
	if p["stage"] in ["small", "child"] and variants("small.%s" % e["key"]) > 0:
		return _say("small.%s" % e["key"], h, all)
	return "" if p["stage"] in ["babe", "small"] else _say("told.%s" % e["key"], h, all)


static func _news(d: GameDynasty, p: Dictionary, salt: Array) -> Array:
	var vals := _vals(d, p)
	return events(d).map(func(e): return _tell(e, p, _h(salt + [e["key"], e["id"]]), vals)).filter(func(l): return l != "")


static func _vals(d: GameDynasty, p: Dictionary) -> Dictionary:
	var parent := d.heir.name
	if d.heir.sex in [GameSex.FEMALE, GameSex.MALE] and not GameKin.is_fostered(p["unit"]):
		parent = text("parent.%s" % ("mother" if d.heir.sex == GameSex.FEMALE else "father"))
	return {"heir": d.heir.name, "parent": parent, "name": p["name"], "age": GameText.num(maxi(0, int(p["age"])))}


## What someone says of themselves: their years, how they stand with the heir and the others, what is in their blood. The first is what matters most.
static func _self(d: GameDynasty, p: Dictionary, salt: Array) -> Array:
	var out: Array = []
	var vals := _vals(d, p)
	var u: GameHeir = p["unit"]
	var stage := str(p["stage"])
	var say := func(group: String, more: Dictionary = {}) -> void:
		var l := _say(group, _h(salt + [group]), vals.merged(more, true))
		if l != "" and l not in out:
			out.append(l)
	if stage in YOUNG:
		var left := grown_at(u) - int(p["age"])
		if int(p["age"]) >= 0 and left > 0 and left <= int(setting("nearly_years")):
			say.call("age.nearly")
		elif stage == "grown" and left >= -1:
			say.call("age.grown")
		if int(u.life.get("mentored", 0)) > 0:
			say.call("bond.taught")
		for x in GameFamilyDrama.at_home(d) if GameFamilyDrama.on(d) and stage != "babe" else []:
			if x == u:
				continue
			var n := GameFamilyDrama.bond(d, u, x)
			if n >= int(GameFamilyDrama.setting("bond_close")):
				say.call("bond.close", {"other": x.name})
			elif n <= int(GameFamilyDrama.setting("bond_jealous")):
				say.call("bond.jealous", {"other": x.name})
	elif p["role"] != "":
		say.call("bond.%s" % ("kin_twin" if p["role"] == "twin" and stage == "elder" else p["role"]))
	else:
		say.call("bond.spouse_kids" if not d.heir.children.is_empty() else "bond.spouse")
	var marks: Array = u.traits.filter(func(t): return variants("trait.%s" % str(GameData.trait_def(t).get("category", ""))) > 0)
	if not marks.is_empty() and stage not in ["babe", "small"]:
		var t := str(marks[_h(salt + ["mark"]) % marks.size()])
		say.call("trait.%s" % str(GameData.trait_def(t)["category"]), {"trait": GameData.trait_name(t)})
	say.call("self.%s" % stage)
	return out


# ---------------------------------------------------------------- talking

## What one of the family says when the heir uses them, in GameTalk.talk's shape.
static func talk(d: GameDynasty, who: Dictionary, hour: float) -> Dictionary:
	var p := person(d, str(who["id"]))
	if p.is_empty():
		return {"ok": false, "text": "", "who": {}, "choices": []}
	var salt := [d.seed_value, "kin", p["id"], GameDay.day_number(d), floori(hour / setting("slot_hours"))]
	var said := ""
	var list: Array = []
	if bool(who.get("asleep", false)):
		said = _say("asleep.babe" if p["stage"] == "babe" else "asleep", _h(salt), _vals(d, p))
	else:
		said = GameTownAlarm.say_now(d, who, _h(salt + ["alarm"]), _vals(d, p))
		if said == "":
			var parts: Array = [_say("greet.%s" % p["stage"], _h(salt), _vals(d, p))]
			var news := _news(d, p, salt)
			if not news.is_empty():
				parts.append(news[0])
			elif p["stage"] != "babe":
				parts.append(_self(d, p, salt)[0])
			if p["stage"] not in ["babe", "small"]:
				parts.append(GameTownAlarm.say_after(d, who, _h(salt + ["alarm"]), _vals(d, p)))
			said = " ".join(parts.filter(func(l): return l != ""))
			list = choices(d, who)
	return {"ok": true, "text": text("format.say", {"name": p["job"]["name"], "text": said}), "bare": said, "who": who, "choices": list}


## What the heir may ask or do with one of the family: [{id, label}]. What they do is done by the panels' own rules, and offered only while those
## allow it.
static func choices(d: GameDynasty, who: Dictionary) -> Array:
	var out: Array = []
	var p := person(d, str(who.get("id", ""))) if is_kin(who) else {}
	if p.is_empty() or bool(who.get("asleep", false)) or p["stage"] == "babe":
		return out
	out.append({"id": "kin_home", "label": text("choice.home")})
	out.append({"id": "kin_self", "label": text("choice.self")})
	if p["index"] >= 0:
		var c: GameHeir = p["unit"]
		if GameLife.mentor_error(d, p["index"]) == "":
			out.append({"id": "kin_teach", "label": GameLife.text("mentor_child", {"name": c.name})})
		if GameFamilyDrama.name_error(d, c) == "":
			out.append({"id": "kin_name", "label": GameFamilyDrama.text("name_heir", {"name": c.name})})
		if GameHeirship.talk_error(d, c) == "":
			out.append({"id": "kin_want", "label": GameHeirship.text("talk", {"name": c.name})})
		if GameFamilyDrama.hear_error(d, c) == "":
			out.append({"id": "kin_hear", "label": GameFamilyDrama.text("hear", {"name": c.name, "gold": GameText.num(GameFamilyDrama.hear_cost(d))})})
	elif p["stage"] == "spouse" and GameFamilyDrama.sit_error(d) == "":
		out.append({"id": "kin_sit", "label": GameFamilyDrama.text("sit", {"gold": GameText.num(GameFamilyDrama.sit_cost(d))})})
	return out


## The answer to a choice: {ok, text, bare, changed}. `changed`: something was done, to be saved.
static func reply(d: GameDynasty, who: Dictionary, choice: String, hour: float) -> Dictionary:
	if not choices(d, who).any(func(c): return c["id"] == choice):
		return {"ok": false, "text": "", "bare": "", "changed": false}
	var p := person(d, str(who["id"]))
	var c: GameHeir = p["unit"]
	var salt := [d.seed_value, "kin", p["id"], GameDay.day_number(d), floori(hour / setting("slot_hours"))]
	var said := ""
	var did := {}
	match choice:
		"kin_home":
			var news := _news(d, p, salt)
			said = " ".join(news.slice(0, int(setting("news_most")))) if not news.is_empty() else _say("quiet.%s" % ("small" if p["stage"] in ["small", "child"] else "all"), _h(salt + ["quiet"]), _vals(d, p))
		"kin_self":
			said = " ".join(_self(d, p, salt).slice(0, int(setting("self_most"))))
		"kin_teach":
			did = GameLife.mentor(d, p["index"])
		"kin_name":
			did = GameFamilyDrama.name_heir(d, c)
		"kin_want":
			did = GameHeirship.command(d, "talk", c.id)
		"kin_hear":
			did = GameFamilyDrama.hear(d, c)
		"kin_sit":
			did = GameFamilyDrama.sit_down(d)
	if not did.is_empty():
		return {"ok": bool(did["ok"]), "text": str(did["message"]), "bare": str(did["message"]), "changed": bool(did["ok"])}
	return {"ok": said != "", "text": text("format.say", {"name": p["job"]["name"], "text": said}), "bare": said, "changed": false}


## What one of the family calls out to the heir who comes by (GameTalk.greeting).
static func call_line(d: GameDynasty, who: Dictionary, h: int) -> String:
	var p := person(d, str(who["id"]))
	if p.is_empty():
		return ""
	var away := away_words(d)
	return _say("call.home" if away != "" and p["stage"] != "babe" else "call.%s" % p["stage"], h, _vals(d, p).merged({"span": away}))


# ---------------------------------------------------------------- the data

static func validate() -> Array:
	var bad: Array = []
	var dat := data()
	for k in ["settings", "color", "plain_class", "plain_stages", "stages", "days", "places", "halves", "bed", "meals", "plan", "rooms"]:
		if not dat.has(k):
			bad.append("family_home.json: %s is missing" % k)
	if not bad.is_empty():
		return bad
	for k in ["kin_most", "babe_size", "elder_size", "unknown_share", "noon", "tries", "round_stops", "max_nodes", "cells", "least_hours", "think_tiles", "slot_hours", "reach_inside", "home_tiles", "away_days", "back_days", "hurt_below",
			"nearly_years", "news_most", "self_most", "label_tiles"]:
		if not GameLoad.is_num(dat["settings"].get(k)) or float(dat["settings"][k]) <= 0.0:
			bad.append("family_home.json: settings.%s is a number above 0" % k)
	if not bad.is_empty():
		return bad
	if setting("babe_size") < 0.3 or setting("babe_size") >= 1.0 or setting("elder_size") > 1.1 or setting("unknown_share") >= 1.0 or setting("hurt_below") >= 1.0:
		bad.append("family_home.json: a babe is 0.3 to 1 of a grown one's size, an elder at most 1.1, and the shares are below 1")
	if not Color.html_is_valid(str(dat["color"])):
		bad.append("family_home.json: color is no colour")
	if not GameData.classes.has(str(dat["plain_class"])) or dat["plain_stages"].any(func(s): return s not in YOUNG):
		bad.append("family_home.json: plain_class is a class, and plain_stages are children's stages")
	var before := 0.0
	for s in dat["stages"]:
		if str(s.get("id", "")) not in YOUNG or float(s.get("until", 0)) <= before:
			bad.append("family_home.json: the stages are children's, each ending later than the one before")
		before = float(s.get("until", 0))
	if before != 1.0 or dat["stages"].size() != YOUNG.size() - 1:
		bad.append("family_home.json: every stage before grown is there, the last until 1")
	for p in ["yard", "square"]:
		var ring: Variant = dat["places"].get(p)
		if typeof(ring) != TYPE_ARRAY or ring.size() != 2 or float(ring[0]) < 1.0 or float(ring[1]) < float(ring[0]) or float(ring[1]) > 12.0:
			bad.append("family_home.json: places.%s is a ring of 1 to 12 tiles" % p)
	for s in STAGES:
		var days: Variant = dat["days"].get(s)
		if typeof(days) != TYPE_ARRAY or days.size() != 2:
			bad.append("family_home.json: days.%s is the morning and the afternoon" % s)
			continue
		for plan in days:
			if not plan.is_empty() and (plan.size() != 2 or not dat["places"].has(plan[0]) or plan[1] not in ["stand", "about"]):
				bad.append("family_home.json: days.%s: a place, and stand or about" % s)
	if dat["halves"].size() != 2 or dat["bed"].size() != 2 or dat["meals"].is_empty():
		bad.append("family_home.json: two halves of the day, a bedtime for the young and the grown, and at least one meal")
		return bad
	for i in 2:
		var hv: Dictionary = dat["halves"][i]
		var first := 0.0 if i == 0 else setting("noon")
		if float(hv["from"]) < first or float(hv["from"]) + float(hv["spread"]) + setting("least_hours") >= float(hv["back"]) or float(hv["back"]) > (setting("noon") if i == 0 else 24.0):
			bad.append("family_home.json: halves %d is out and home again within its half of the day" % i)
		for m in dat["meals"]:
			if float(m[0]) < float(hv["back"]) and float(m[1]) > float(hv["from"]):
				bad.append("family_home.json: the meal at %s falls while they are out" % str(m[0]))
	for k in ["young", "grown"]:
		var bed: Variant = dat["bed"].get(k)
		if typeof(bed) != TYPE_ARRAY or bed.size() != 2 or float(bed[0]) <= float(dat["halves"][1]["back"]) or float(bed[1]) >= float(dat["halves"][0]["from"]):
			bad.append("family_home.json: bed.%s is after they are home and before they go out" % k)
	var size := GameTown.size_of("family")
	for k in ["beds", "table", "floor"]:
		var seen := {}
		for c in dat["plan"].get(k, []):
			if int(c[0]) < 0 or int(c[1]) < 0 or int(c[0]) + (1 if k == "beds" else 0) >= size.x or int(c[1]) >= size.y or seen.has(str(c)):
				bad.append("family_home.json: plan.%s: %s is no cell of the house, or is there twice" % [k, str(c)])
			seen[str(c)] = true
		if seen.size() < 6:
			bad.append("family_home.json: plan.%s has at least 6 cells" % k)
		if typeof(dat["rooms"].get(k)) != TYPE_ARRAY or room_cells(k).size() < 6:
			bad.append("family_home.json: rooms.%s names rooms of the house with at least 6 cells" % k)
	if house().is_empty():
		bad.append("family_home.json: no town has a family house")
	return bad + _line_problems()


## Every group the code asks for has its lines, every line belongs to one, and no line asks for what nobody fills.
static func _line_problems() -> Array:
	var bad: Array = []
	var groups := ["asleep", "asleep.babe", "age.nearly", "age.grown", "bond.taught", "bond.close", "bond.jealous", "bond.spouse", "bond.spouse_kids", "bond.twin", "bond.kin_twin", "bond.helper", "bond.returned", "bond.advisor", "quiet.small", "quiet.all", "call.home"]
	for s in STAGES:
		groups.append_array(["greet.%s" % s, "self.%s" % s, "call.%s" % s])
	for e in EVENTS:
		groups.append("told.%s" % e)
	for e in ["wedding", "sick", "named", "sore", "match.glad", "match.content", "match.resent"]:
		groups.append("own.%s" % e)
	for e in ["death", "home", "wound", "hurt", "birth"]:
		groups.append("small.%s" % e)
	for t in GameData.traits_in(["bloodline", "blessing", "curse", "mutation", "divine", "acquired"]):
		var g := "trait.%s" % str(GameData.trait_def(t)["category"])
		if g not in groups:
			groups.append(g)
	var singles := ["format.say", "format.call", "format.name", "choice.home", "choice.self", "span.year", "span.years", "span.days", "parent.mother", "parent.father"]
	for w in ["wife", "husband", "daughter", "son", "child", "foster_daughter", "foster_son", "foster_child", "twin", "sibling", "kin", "parent", "old_head"]:
		singles.append("word.%s" % w)
	for i in GameLife.data()["injuries"]:
		singles.append("wound.%s" % i["id"])
	for g in groups:
		if variants(g) < 1:
			bad.append("text/family_home.json: no line for %s" % g)
		for i in variants(g):
			if not lines().has("%s.%d" % [g, i + 1]):
				bad.append("text/family_home.json: %s is not numbered from 1" % g)
	for s in singles:
		if not lines().has(s):
			bad.append("text/family_home.json: no line %s" % s)
	for k in lines():
		var i := (k as String).rfind(".")
		if k not in singles and (k as String).left(i) not in groups:
			bad.append("text/family_home.json: nobody says '%s'" % k)
		for v in GameLocale.placeholders(str(lines()[k])):
			if v not in VALS:
				bad.append("text/family_home.json: '%s' asks for {%s}, which is not known" % [k, v])
	return bad
