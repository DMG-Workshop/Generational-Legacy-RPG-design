## What is particular to the people of the far world's towns (data/world/far_folk.json; core, no UI). They live as the people of the home
## towns do: GameVillagers gives their houses residents, work and a day's way, GameTalk has them speak, GameTownAlarm sends them indoors. Here
## is who else lives there by the land round the town, what they say of a place so far from home, which of the family's deeds are heard of
## there, and the choice `roads`: what lies near, which charts it (GameFarTravel.note: the one thing asking keeps). Pure functions of the seed
## and the town: no dice, nothing else saved.
class_name GameFarFolk
extends RefCounted

const PATH := "res://data/world/far_folk.json"
const CHOICE := "roads"
const GROUPS := ["far.home", "road.town", "road.dungeon", "road.wilds", "road.none"]

static var _cache: Dictionary = {}
static var _races: Dictionary = {}   # "<seed>|<town>" -> its races (asked for every frame)


static func data() -> Dictionary:
	if _cache.is_empty():
		_cache = GameData.load_json(PATH)
	return _cache


static func is_theirs(place: String) -> bool:
	return GameFarTravel.is_far_town(place)


## The place of the far world with an id, as GameFarPlaces drew it from the seed, or {}.
static func place_of(seed_value: int, id: String) -> Dictionary:
	if GameFarTravel.parse(id).is_empty():
		return {}
	for p in GameFarPlaces.places_of(seed_value, block_of(id)):
		if str(p["id"]) == id:
			return p
	return {}


static func block_of(id: String) -> Vector2i:
	var q := id.split(":")
	return Vector2i(int(q[1]), int(q[2]))


## The authored town a town is a copy of (itself for a home town).
static func kin_of(place: String) -> String:
	return str(GameSpaces.space(GameSpaces.of_place(place)).get("stand_in", place)) if is_theirs(place) else place


## The races of a far town's people: those of the town it is a copy of, and those of its land.
static func races(place: String) -> Array:
	var seed_value := GameFarPlaces.seed_now()
	var key := "%d|%s" % [seed_value, place]
	if not _races.has(key):
		if _races.size() > 64:
			_races.clear()
		var p := place_of(seed_value, place)
		_races[key] = GameVillagers.data()["races"].get(str(p.get("archetype", "")), ["human"]) + data()["races"].get(str(p.get("biome", "")), [])
	return _races[key]


## The choices the people of a far town offer in place of a home town's: nobody there knows of the trials, and some can be asked the way.
static func choices(job_id: String, usual: Array) -> Array:
	var out := usual.filter(func(c): return str(c) != "trials")
	if job_id in data()["asks"]:
		out.append(CHOICE)
	return out


## The group of lines somebody speaks of their town from, a hash choosing: how far it is from anywhere, its make, or its land.
static func line_group(d: GameDynasty, place: String, h: int) -> String:
	var p := place_of(d.seed_value, place)
	return ["far.home", "far.kin.%s" % p.get("archetype", ""), "far.land.%s" % p.get("biome", "")][(h / 101) % 3] if not p.is_empty() else "far.home"


## The nearest place of the town's block that is not on the family's map (its ways are what people there know), or {}.
static func unknown_near(d: GameDynasty, place: String) -> Dictionary:
	var here := place_of(d.seed_value, place)
	if here.is_empty():
		return {}
	var at := Vector2(float(here["x"]), float(here["z"]))
	var best := {}
	var best_d := INF
	for p in GameFarPlaces.places_of(d.seed_value, block_of(place)):
		var dist := at.distance_to(Vector2(float(p["x"]), float(p["z"])))
		if str(p["id"]) != place and dist < best_d and GameFarTravel.record(d, str(p["id"])).is_empty():
			best_d = dist
			best = p
	return best


## The answer to `roads`: {group, vals, marked}. The place named is charted, unless the family's map holds no more.
static func way(d: GameDynasty, place: String) -> Dictionary:
	var p := unknown_near(d, place)
	if p.is_empty():
		return {"group": "road.none", "vals": {}, "marked": false}
	var here := place_of(d.seed_value, place)
	var off := Vector2(float(p["x"]) - float(here["x"]), float(p["z"]) - float(here["z"]))
	var dir := str(GameTalk.data()["directions"][posmod(int(round(rad_to_deg(off.angle()) / 45.0)), 8)])
	return {"group": "road.%s" % p["type"], "vals": {"place": str(p["name"]), "dir": GameTalk.text("dir.%s" % dir), "paces": GameText.num(int(round(off.length() / 10.0) * 10))}, "marked": GameFarTravel.note(d, p, false)}


## The deeds of the family's that are heard of in a far town.
static func heard_of(list: Array) -> Array:
	return [] if list.size() < int(data()["deeds_from"]) else list.filter(func(id): return str(id) in data()["deeds"])


static func validate() -> Array:
	var bad: Array = []
	var dat := data()
	for k in ["races", "asks", "deeds_from", "deeds"]:
		if not dat.has(k):
			return ["far_folk.json: %s is missing" % k]
	for b in GameFarPlaces.data()["names"]["wilds_last"]:
		if not dat["races"].has(b):
			bad.append("far_folk.json: the land '%s' has no races" % b)
	for b in dat["races"]:
		for r in dat["races"][b]:
			if not GameVillagers.data()["sizes"].has(str(r)):
				bad.append("far_folk.json: '%s' of the %s is no race of villagers.json" % [r, b])
	var jobs: Array = GameVillagers.data()["jobs"].map(func(j): return str(j["id"])) + GameVillagers.data()["service_jobs"].keys()
	for j in dat["asks"]:
		if str(j) not in jobs:
			bad.append("far_folk.json: asks names the unknown job '%s'" % j)
	if int(dat["deeds_from"]) < 1:
		bad.append("far_folk.json: deeds_from is at least 1")
	return bad


## The groups of lines of the talk catalog that are asked for here.
static func groups() -> Array:
	var out := GROUPS.duplicate()
	for k in GameFarPlaces.data()["archetypes"]["town"]:
		out.append("far.kin.%s" % k)
	for b in data()["races"]:
		out.append("far.land.%s" % b)
	return out
