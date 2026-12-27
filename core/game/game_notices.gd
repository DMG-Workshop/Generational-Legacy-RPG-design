## Notices made to order for the town boards (data/quests/notices.json), beside the written quests of quests.json, so that a board has
## work at every generation of every Age. Every `turn_years` years of the calendar a board puts up fresh ones, picked by dice keyed on the
## seed, the town, the generation and the turn (never the dynasty's own): the same seed shows the same notices, and nothing is saved for
## one until it is taken up.
## A made notice is known by an id that says all of it, "made:<town>:<gen>:<turn>:<slot>:<type>:<target>:<n>", so GameQuests.def can build
## it again from the id alone (an old save, the board and the goal arrow need no more). An id that does not hold together is no quest.
## The log keeps the made notices a house has finished by type ("made.kill"), not one by one, so it stays small however long the house
## lasts. The autopilot never takes one: a seeded life is unchanged.
## Run: godot --headless --path . -s res://tests/test_game_notices.gd
class_name GameNotices
extends RefCounted

const PATH := "res://data/quests/notices.json"
const PREFIX := "made:"
const LOG_PREFIX := "made."
const KEEP := 128                    # how many built notices and era pools are kept in memory

static var _cache: Dictionary = {}
static var _defs: Dictionary = {}    # id -> the built notice ({} for an id that does not hold together)
static var _pools: Dictionary = {}   # "town|era" -> the bounty rows that fit


static func data() -> Dictionary:
	if _cache.is_empty():
		_cache = GameData.load_json(PATH)
	return _cache


static func setting(key: String) -> Variant:
	return data()["settings"][key]


static func is_made(id: String) -> bool:
	return id.begins_with(PREFIX)


## The towns whose boards carry made notices.
static func towns() -> Array:
	return data()["towns"].keys()


# ---------------------------------------------------------------- what is posted

## Which turn of the board it is: the calendar's years by `turn_years`.
static func turn(d: GameDynasty) -> int:
	return maxi(0, int(floor(d.world.year / float(setting("turn_years")))))


static func _dice(d: GameDynasty, town: String, slot: String) -> RandomNumberGenerator:
	var r := RandomNumberGenerator.new()
	r.seed = hash([d.seed_value, "notice", town, d.gen, turn(d), slot])
	return r


## The ids a town's board carries this turn, whether or not they have been taken up.
static func ids(d: GameDynasty, town: String) -> Array:
	if GameData.quests.is_empty() or not data()["towns"].has(town):   # (a game whose quests have been taken out has no made ones either)
		return []
	return [_bounty(d, town, 0)]


static func make_id(d: GameDynasty, town: String, slot: int, type: String, target: String, n: int) -> String:
	return "%s%s:%d:%d:%d:%s:%s:%d" % [PREFIX, town, d.gen, turn(d), slot, type, target, n]


static func _bounty(d: GameDynasty, town: String, slot: int) -> String:
	var r := _dice(d, town, "kill")
	var rows := quarry(town, d.era_gen())
	var row: Dictionary = rows[r.randi() % rows.size()]
	return make_id(d, town, slot, "kill", str(row["creature"]), int(row["count"]) + r.randi_range(0, int(setting("more"))))


## The bounty rows that fit a town in a generation of an Age: creatures of that era met at the town or at a place one open road from it
## (GameSpawn.hunt_pool: those of the land round about, or with none of them left anything of the era), leaving out those a written notice of the town already asks for then.
static func quarry(town: String, era: int) -> Array:
	var key := "%s|%d" % [town, era]
	if _pools.has(key):
		return _pools[key]
	GameData.load_all()
	var biomes: Array = []
	for place in [town] + (GameWorld.place(town).get("links", []) as Array).filter(func(l): return str(l.get("requires_flag", "")) == "").map(func(l): return str(l["to"])):
		biomes.append_array(GameWorld.place(str(place)).get("biomes", []))
	var near: Array = GameSpawn.hunt_pool(era, biomes).map(func(c): return str(c["id"]))
	var rows: Array = data()["bounties"].filter(func(b): return str(b["creature"]) in near)
	var written := {}
	for q in GameData.quests:
		var req: Dictionary = q.get("requires", {})
		if str(q["giver"]) == town and bool(q.get("repeatable", false)) and era >= int(req.get("min_gen", 1)) and era <= int(req.get("max_gen", era)):
			for t in GameQuests.targets(q):
				written[str(t)] = true
	var fresh := rows.filter(func(b): return not written.has(str(b["creature"])))
	if _pools.size() >= KEEP:
		_pools = {}
	_pools[key] = fresh if not fresh.is_empty() else rows
	return _pools[key]


## The made notices on a town's board now, ready to be taken: those of this turn neither under way nor already ended.
static func posted(d: GameDynasty, town: String) -> Array:
	return ids(d, town).filter(func(id): return not d.quests.is_active(id) and id not in d.quests.taken).map(func(id): return def(id))


# ---------------------------------------------------------------- the notice an id names

## The notice an id names, in the shape of a quest of quests.json; {} for one that does not hold together.
static func def(id: String) -> Dictionary:
	if not is_made(id):
		return {}
	if not _defs.has(id):
		if _defs.size() >= KEEP:
			_defs = {}
		_defs[id] = _build(id)
	return _defs[id]


static func _whole(s: String, least: int) -> bool:
	return s.length() <= 9 and s.is_valid_int() and str(int(s)) == s and int(s) >= least


static func _build(id: String) -> Dictionary:
	var p := id.split(":")
	if p.size() != 8 or not data()["towns"].has(p[1]) or not _whole(p[2], 1) or not _whole(p[3], 0) or not _whole(p[4], 0) or not _whole(p[7], 1):
		return {}
	var q := {"id": id, "giver": p[1], "made": p[5], "repeatable": true, "requires": {"min_level": 1, "min_gen": 1, "flags": [], "not_flags": []}}
	var vals := {"town": GameQuests.place_name(p[1])}
	var n := int(p[7])
	match p[5]:
		"kill":
			var row := _row("bounties", "creature", p[6])
			if row.is_empty() or n < int(row["count"]) or n > int(row["count"]) + int(setting("more")):
				return {}
			vals.merge({"many": str(row["many"]), "count": n})
			q["objective"] = {"type": "kill", "target": p[6], "count": n, "label": text("label_kill", vals)}
			q["reward"] = _pay(row, float(n) / float(row["count"]))
		_:
			return {}
	_word(q, p[5], GameAges.era_of(int(p[2])), vals)
	return q


static func _pay(row: Dictionary, times: float = 1.0) -> Dictionary:
	return {"gold": int(round(float(row["gold"]) * times)), "xp": int(round(float(row["xp"]) * times)), "items": [], "flags": []}


static func _row(list: String, key: String, id: String) -> Dictionary:
	for b in data()[list]:
		if str(b[key]) == id:
			return b
	return {}


## Who posted it and in what words: picked by the id, from those that fit the part of the Age.
static func _word(q: Dictionary, type: String, era: int, vals: Dictionary) -> void:
	var h := absi(hash([q["id"], "words"]))
	var posters: Array = data()["towns"][q["giver"]]["posters"]
	q["poster"] = str(posters[h % posters.size()])
	var fit := wordings(type, era)
	var w: Dictionary = fit[(h / 7) % fit.size()]
	for k in vals.keys():
		vals[GameText.cap_first(str(k))] = GameText.cap_first(str(vals[k]))
	for k in ["name", "text", "outcome"]:
		q[k] = GameText.cap_first(GameText.fill(str(w[k]), vals))


static func wordings(type: String, era: int) -> Array:
	return data()["words"][type].filter(func(w): return era >= int(w.get("from", 1)) and era <= int(w.get("to", era)))


static func text(key: String, vals: Dictionary = {}) -> String:
	return GameText.fill(str(data()["text"][key]), vals)


# ---------------------------------------------------------------- the house's log

## The key a quest is counted under in GameQuests.record and `done`: its own id, or the type's for a made one.
static func log_key(id: String) -> String:
	return LOG_PREFIX + id.get_slice(":", 5) if is_made(id) else id


## What the log calls what was counted under a key.
static func log_name(key: String) -> String:
	if key.begins_with(LOG_PREFIX) and data()["log"].has(key.trim_prefix(LOG_PREFIX)):
		return str(data()["log"][key.trim_prefix(LOG_PREFIX)])
	return str(GameQuests.def(key).get("name", key))


## The made notices of this turn that are ended, with `id` among them: older ones can never go up again, so they are let go.
static func note_taken(d: GameDynasty, id: String) -> void:
	var now := turn(d)
	d.quests.taken = d.quests.taken.filter(func(t): return int(str(t).get_slice(":", 3)) >= now)
	if is_made(id) and int(id.get_slice(":", 3)) >= now and id not in d.quests.taken:
		d.quests.taken.append(id)


## The list as it loads: only ids that hold together, each once.
static func load_taken(v: Variant) -> Array:
	var out: Array = []
	for t in GameLoad.arr(v):
		if typeof(t) == TYPE_STRING and is_made(t) and t not in out and out.size() < KEEP and not def(t).is_empty():
			out.append(t)
	return out


# ---------------------------------------------------------------- the data

static func validate() -> Array:
	var bad: Array = []
	GameData.load_all()
	var dat := data()
	for k in ["settings", "towns", "bounties", "words", "text", "log"]:
		if not dat.has(k):
			bad.append("notices.json: %s is missing" % k)
	if not bad.is_empty():
		return bad
	if float(setting("turn_years")) < 1.0 or int(setting("more")) < 0:
		bad.append("notices.json: turn_years must be 1 or more and `more` 0 or more")
	for place in GameData.world["locations"]:
		if "board" in place.get("services", []) and not dat["towns"].has(str(place["id"])):
			bad.append("notices.json: the board of %s has no row in towns" % place["id"])
	for t in dat["towns"]:
		if GameWorld.place(str(t)).is_empty() or (dat["towns"][t].get("posters", []) as Array).is_empty():
			bad.append("notices.json: %s must be a town with someone to post its notices" % t)
	var seen := {}
	for b in dat["bounties"]:
		var id := str(b.get("creature", ""))
		if not GameSpawn.wild().any(func(c): return str(c["id"]) == id):
			bad.append("notices.json: the bounty on '%s' names no wild creature" % id)
		if seen.has(id):
			bad.append("notices.json: two bounties on %s" % id)
		seen[id] = true
		if int(b.get("count", 0)) < 1 or int(b.get("gold", 0)) < 1 or int(b.get("xp", 0)) < 1 or str(b.get("many", "")) == "":
			bad.append("notices.json: the bounty on %s needs a count, gold, xp and `many`" % id)
	for type in dat["words"]:
		if not dat["log"].has(type):
			bad.append("notices.json: log has no name for %s" % type)
		for w in dat["words"][type]:
			for k in ["name", "text", "outcome"]:
				if str(w.get(k, "")) == "":
					bad.append("notices.json: a wording of %s has no %s" % [type, k])
	if not bad.is_empty():
		return bad
	# Every town has a bounty in every part of the Age, and words for it: looked at wherever a creature, a wording or a written notice begins or ends.
	var edges := {1: true, GameAges.age_length(): true}
	for c in GameSpawn.wild():
		edges[int(c["min_gen"])] = true
		edges[int(c["max_gen"]) + 1] = true
	for type in dat["words"]:
		for w in dat["words"][type]:
			edges[int(w.get("from", 1))] = true
			edges[int(w.get("to", 0)) + 1] = true
	for era in edges:
		if int(era) > GameAges.age_length():
			continue
		for t in dat["towns"]:
			if quarry(str(t), int(era)).is_empty():
				bad.append("notices.json: %s has no bounty in generation %d of an Age" % [t, era])
		for type in dat["words"]:
			if wordings(str(type), int(era)).is_empty():
				bad.append("notices.json: no wording of %s fits generation %d of an Age" % [type, era])
	return bad
