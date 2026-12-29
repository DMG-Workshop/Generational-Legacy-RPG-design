## What the towns of the far world have of their own, as the four home towns have theirs (data/world/far_life.json; core, no UI): a festival by the
## land they lie in and its day of the towns' calendar (GameTownLife asks for both, and holds their market days), and what their notice boards and
## people ask the heir for (GameNotices, GameNpcQuests, which make the quests; here is what they ask about). A home town's quests lead along the
## roads of the text game; a far town's lead to the towns, dungeons and wilds its own roads reach in its block (GameFarPlaces), told by name, charted
## when the quest is taken, and come to on foot (`arrive`, from GameSandbox.refresh).
## A quest's id is built of parts between colons, and a far place's id has colons of its own: in a quest's id they are written "~" (`code`).
## Everything is a pure function of the seed and the town: no dice, nothing saved but what a quest or a feast of a home town saves.
## Run: godot --headless --path . -s res://tests/test_game_far_life.gd
class_name GameFarLife
extends RefCounted

const PATH := "res://data/world/far_life.json"
const TYPES := ["kill", "deliver", "escort", "gather", "rescue"]
const KEEP := 128

static var _cache: Dictionary = {}
static var _seed := 0                 # the seed of the world in force (`use`)
static var _places: Dictionary = {}   # id -> the place as its block has it ({} for no such place)
static var _around: Dictionary = {}   # a town's id -> [the places its roads reach], nearest first


static func data() -> Dictionary:
	if _cache.is_empty():
		_cache = GameData.load_json(PATH)
	return _cache


static func setting(key: String) -> float:
	return float(data()["settings"][key])


static func text(key: String, vals: Dictionary = {}) -> String:
	return GameText.cap_first(GameText.fill(str(data()["text"][key]), vals))


## Another world is in force (GameWorldGen.sync): the quests and people of its far towns are others.
static func use(seed_value: int, moved: bool = false) -> void:
	if seed_value == _seed and not moved:
		return
	_seed = seed_value
	_around = {}
	_places = {}
	GameNotices.forget()
	GameNpcQuests.reset_layout()


static func _h(parts: Array) -> int:
	return absi(hash(parts))


# ---------------------------------------------------------------- the places

static func is_town(id: String) -> bool:
	return GameFarTravel.is_far_town(id) and not place(id).is_empty()


## A far place's id as a part of a quest's id, and back; a home place's is as it is.
static func code(id: String) -> String:
	return id.replace(":", "~")


static func decode(part: String) -> String:
	return part.replace("~", ":")


## A far place as its block has it ({} for no such place).
static func place(id: String) -> Dictionary:
	if not _places.has(id):
		if _places.size() >= KEEP:
			_places = {}
		_places[id] = GameFarFolk.place_of(_seed, id)
	return _places[id]


static func name_of(id: String) -> String:
	return str(place(id).get("name", ""))


## The tile of a far place, near or not (GameTravel.NONE for no such place).
static func tile_of(id: String) -> Vector2i:
	var p := place(id)
	return GameTravel.NONE if p.is_empty() else Vector2i(int(p["x"]), int(p["z"]))


## The places the roads of a town's block lead to from it, the nearest first.
static func around(town: String) -> Array:
	if _around.has(town):
		return _around[town]
	var here := place(town)
	var out: Array = []
	if not here.is_empty():
		var b := GameFarPlaces.block_data(_seed, GameFarFolk.block_of(town))
		var at := func(p: Dictionary) -> Vector2: return Vector2(float(p["x"]), float(p["z"]))
		var reached := [here]
		var i := 0
		while i < reached.size():
			var from: Vector2 = at.call(reached[i])
			i += 1
			for r in b["roads"]:
				var ends := [Vector2(float(r[0]), float(r[1])), Vector2(float(r[2]), float(r[3]))]
				for k in 2:
					if ends[k].distance_to(from) < 1.0:
						for p in b["places"]:
							if p not in reached and ends[1 - k].distance_to(at.call(p)) < 1.0:
								reached.append(p)
		out = reached.slice(1)
		out.sort_custom(func(p, q):
			var a: float = at.call(p).distance_to(at.call(here))
			var c: float = at.call(q).distance_to(at.call(here))
			return a < c or (a == c and str(p["id"]) < str(q["id"])))
	if _around.size() >= KEEP:
		_around = {}
	_around[town] = out
	return out


## The towns a far town's parcels and travellers go to.
static func towns(town: String) -> Array:
	return around(town).filter(func(p): return str(p["type"]) == "town").map(func(p): return str(p["id"]))


## The dungeons and wilds where its people lose things and are held.
static func wild_places(town: String) -> Array:
	return around(town).filter(func(p): return str(p["type"]) != "town").slice(0, int(setting("wild_places"))).map(func(p): return str(p["id"]))


## The way between two far places as the home roads count one, in years: what a quest pays by.
static func way_years(a: String, b: String) -> float:
	var p := tile_of(a)
	var q := tile_of(b)
	return -1.0 if p == GameTravel.NONE or q == GameTravel.NONE else Vector2(p).distance_to(Vector2(q)) / setting("tiles_per_year")


## The lands a far place lies among: its own and, for a town, those of the nearest wilds.
static func biomes(id: String) -> Array:
	var out := [str(place(id).get("biome", "plains"))]
	if GameFarTravel.is_far_town(id):
		for p in around(id).filter(func(p): return str(p["type"]) == "wilds").slice(0, 2):
			if str(p["biome"]) not in out:
				out.append(str(p["biome"]))
	return out


## The kinds of errand a far town can ask for: with no road to another town nobody is sent to one, and with none to the wilds nobody is lost there.
static func can_ask(town: String, type: String) -> bool:
	match type:
		"deliver", "escort":
			return not towns(town).is_empty()
		"rescue", "visit":
			return not wild_places(town).is_empty()
	return true


static func posters(town: String) -> Array:
	return data()["posters"][str(place(town).get("biome", "plains"))]


## The wordings only a far town's board uses.
static func words(type: String) -> Array:
	return data()["words"].get(type, [])


## The far town whose service a room is ("" for any other room): whose board is read there (GameWorld.stand_in).
static func town_of_space(space_id: String) -> String:
	var at := str(GameSpaces.space(space_id).get("place", ""))
	return at if GameFarTravel.is_far_town(at) else ""


## A quest has been taken up: where it leads is on the family's map.
static func chart(d: GameDynasty, q: Dictionary) -> void:
	var t: Variant = (q.get("objective", {}) as Dictionary).get("target", "")
	if t is String and (t as String).begins_with("far:"):
		GameFarTravel.note(d, place(t), false)


## The heir has come to a far place (its id, "" for none): what the house's quests have to do there. The lines to tell.
static func arrive(d: GameDynasty, id: String) -> Array:
	var out: Array = []
	if id != "" and not d.quests.active.is_empty():
		d.quests.on_arrive(d, id, out)
		for m in out:
			d._say(str(m))
	return out


# ---------------------------------------------------------------- the calendar

## The festival a far town keeps: {id, name, day, gift}; {} for no far town. The towns of a block keep theirs on different days.
static func festival(town: String) -> Dictionary:
	var q := GameFarTravel.parse(town)
	if q.is_empty() or str(q["kind"]) != "town":
		return {}
	var fit := festivals_of(str(place(town).get("biome", "")))
	if fit.is_empty():
		return {}
	var h := _h([_seed, "far festival", q["bx"], q["bz"]])
	var f: Dictionary = fit[(h / 97 + int(q["n"])) % fit.size()]
	return {"id": f["id"], "name": f["name"], "gift": f["gift"], "day": 1 + (h + int(q["n"]) * 5) % int(GameTownLife.setting("festival_cycle"))}


static func festivals_of(biome: String) -> Array:
	return data()["festivals"].filter(func(f): return str(f["land"]) == biome)


static func festival_lines(id: String) -> Dictionary:
	for f in data()["festivals"]:
		if str(f["id"]) == id:
			return f
	return {}


## The days until a far town's next market (0: today) and its next festival.
static func days_to(d: GameDynasty, town: String) -> Dictionary:
	var day := GameDay.day_number(d)
	var cycle := int(GameTownLife.setting("festival_cycle"))
	return {"market": GameTownLife.next_market_day(d, town) - day, "festival": posmod(int(festival(town)["day"]) - 1 - (day - 1), cycle)}


static func days_text(n: int) -> String:
	return text("today") if n <= 0 else (text("tomorrow") if n == 1 else text("in_days", {"n": n}))


## The line over a far town's notices: when its market and its festival are.
static func calendar_line(d: GameDynasty, town: String) -> String:
	if not is_town(town):
		return ""
	var n := days_to(d, town)
	return text("calendar", {"market": days_text(n["market"]).to_lower(), "name": GameText.cap_first(str(festival(town)["name"])), "festival": days_text(n["festival"]).to_lower()})


## What somebody of a far town says of the days to come (a hash choosing), "" for nothing.
static func soon(d: GameDynasty, town: String, h: int, vals: Dictionary) -> String:
	if h % 100 >= int(setting("soon_percent")) or not is_town(town):
		return ""
	var n := days_to(d, town)
	var feast: bool = n["festival"] > 0 and n["festival"] <= int(setting("soon_days"))
	if not feast and n["market"] <= 0:
		return ""
	var list: Array = data()["soon"]["festival" if feast else "market"]
	return GameText.fill(str(list[h / 100 % list.size()]), vals.merged({"festival": festival(town)["name"], "when": days_text(n["festival" if feast else "market"]).to_lower()}, true))


# ---------------------------------------------------------------- the data

static func validate() -> Array:
	var bad: Array = []
	var dat := data()
	for k in ["settings", "festivals", "posters", "words", "soon", "text"]:
		if not dat.has(k):
			bad.append("far_life.json: %s is missing" % k)
	if not bad.is_empty():
		return bad
	for k in ["stalls", "tiles_per_year", "wild_places", "soon_percent", "soon_days"]:
		if not GameLoad.is_num(dat["settings"].get(k)) or float(dat["settings"][k]) <= 0.0:
			bad.append("far_life.json: settings.%s must be a number above 0" % k)
	if int(dat["settings"].get("stalls", 1)) > int(GameTownLife.setting("stalls")):
		bad.append("far_life.json: a far town has no more stalls than town_life.json gives a home town")
	var lands: Array = GameFarPlaces.data()["names"]["wilds_last"].keys()
	for b in lands:
		if festivals_of(str(b)).is_empty():
			bad.append("far_life.json: the land '%s' has no festival" % b)
		if (dat["posters"].get(b, []) as Array).size() < 2:
			bad.append("far_life.json: the land '%s' needs at least 2 posters" % b)
	var seen := {}
	for t in GameTownLife.data()["towns"].values():
		seen[str(t["festival"]["id"])] = true
	for f in dat["festivals"]:
		var id := str(f.get("id", ""))
		if id == "" or seen.has(id):
			bad.append("far_life.json: a festival has no id or repeats '%s'" % id)
		seen[id] = true
		if str(f.get("name", "")) == "" or str(f.get("land", "")) not in lands:
			bad.append("far_life.json: the festival '%s' needs a name and a land of the far world" % id)
		if GameItems.item_def(str(f.get("gift", ""))).is_empty():
			bad.append("far_life.json: the gift of '%s' is no item" % id)
		GameTownLife._check_lines(bad, "far festival %s say" % id, f.get("say"), 2)
		GameTownLife._check_lines(bad, "far festival %s call" % id, f.get("call"), 1)
	var known := {"kill": ["many", "count"], "deliver": ["item", "to"], "escort": ["who", "role", "to"], "gather": ["material", "count"], "rescue": ["who", "role", "place"]}
	for type in TYPES:
		if (dat["words"].get(type, []) as Array).size() < 2:
			bad.append("far_life.json: words.%s needs at least 2 wordings" % type)
		for w in dat["words"].get(type, []):
			for k in ["name", "text", "outcome"]:
				if str(w.get(k, "")) == "":
					bad.append("far_life.json: a wording of %s has no %s" % [type, k])
				for p in GameLocale.placeholders(str(w.get(k, ""))):
					if str(p).to_lower() not in known[type] + ["town"]:
						bad.append("far_life.json: a wording of %s uses {%s}, which it has not" % [type, p])
	for k in ["market", "festival"]:
		if (dat["soon"].get(k, []) as Array).size() < 2:
			bad.append("far_life.json: soon.%s needs at least 2 lines" % k)
		for l in dat["soon"].get(k, []):
			for p in GameLocale.placeholders(str(l)):
				if str(p) not in ["heir", "town", "when"] + (["festival"] if k == "festival" else []):
					bad.append("far_life.json: soon.%s uses the unknown word {%s}" % [k, p])
	for k in ["today", "tomorrow", "in_days", "calendar"]:
		if str(dat["text"].get(k, "")) == "":
			bad.append("far_life.json: text.%s is missing" % k)
	return bad
