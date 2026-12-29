## Notices made to order for the town boards (data/quests/notices.json), beside the written quests of quests.json, so that a board has
## work at every generation of every Age: a bounty, and errands (GameErrands: to deliver, escort, gather or rescue). Every `turn_years`
## years of the calendar a board puts up fresh ones, picked by dice keyed on the
## seed, the town, the generation and the turn (never the dynasty's own): the same seed shows the same notices, and nothing is saved for
## one until it is taken up.
## (The same kinds of quest asked by a townsperson in person are GameNpcQuests, with a ninth part in the id: who asks.)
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
static var _ids: Array = []          # the ids of the board asked last, and what it was asked for
static var _ids_key: Array = []
static var _prisons: Dictionary = {} # town -> the places its captives are held at
static var _pools: Dictionary = {}   # "town|era" -> the bounty rows that fit


static func data() -> Dictionary:
	if _cache.is_empty():
		_cache = GameData.load_json(PATH)
	return _cache


static func setting(key: String) -> Variant:
	return data()["settings"][key]


## Another world is in force (GameFarLife.use): what was made for the far towns of the last one is let go.
static func forget() -> void:
	_defs = {}
	_ids_key = []
	_pools = {}


## Whether a town's board and people make quests of their own: the four home towns', and the far world's (GameFarLife).
static func keeps(town: String) -> bool:
	return data()["towns"].has(town) or GameFarLife.is_town(town)


## The towns a parcel or a traveller of a town's may go to.
static func others(town: String) -> Array:
	return GameFarLife.towns(town) if GameFarTravel.is_far_town(town) else towns().filter(func(t): return str(t) != town)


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
	if GameData.quests.is_empty() or not keeps(town):   # (a game whose quests have been taken out has no made ones either)
		return []
	var key := [d.seed_value, d.gen, turn(d), town]
	if key != _ids_key:   # (asked again for every notice a board shows)
		_ids_key = key
		_ids = [_bounty(d, town, 0)] + _errands(d, town)
	return _ids


static func make_id(d: GameDynasty, town: String, slot: int, type: String, target: String, n: int) -> String:
	return "%s%s:%d:%d:%d:%s:%s:%d" % [PREFIX, GameFarLife.code(town), d.gen, turn(d), slot, type, GameFarLife.code(target), n]


## The errands of a turn, no two of one type: which types, then what each asks for, on dice of their own.
static func _errands(d: GameDynasty, town: String) -> Array:
	var r := _dice(d, town, "errands")
	var types: Array = GameErrands.KINDS.filter(func(t): return not GameFarTravel.is_far_town(town) or GameFarLife.can_ask(town, str(t)))
	var out: Array = []
	for slot in range(1, 1 + mini(int(setting("errands")), types.size())):
		var type: String = types.pop_at(r.randi() % types.size())
		match type:
			"deliver", "escort":
				var to := others(town)
				var n: int = (data()["parcels"] if type == "deliver" else data()["travellers"]).size()
				out.append(make_id(d, town, slot, type, str(to[r.randi() % to.size()]), 1 + r.randi() % n))
			"gather":
				var rows := materials(d.era_gen())
				var row: Dictionary = rows[r.randi() % rows.size()]
				out.append(make_id(d, town, slot, type, str(row["material"]), int(row["count"])))
			"rescue":
				var held := prisons(town)
				out.append(make_id(d, town, slot, type, str(held[r.randi() % held.size()]), 1 + r.randi() % (data()["travellers"] as Array).size()))
	return out


## The materials a board may ask for in a generation of an Age.
static func materials(era: int) -> Array:
	return data()["materials"].filter(func(m): return era >= int(m["from"]) and era <= int(m["to"]))


## The years of the shortest way by road between two places (the text game's links that need nothing opened), -1 for none.
static func way_years(a: String, b: String) -> float:
	if GameFarTravel.is_far_town(a):
		return GameFarLife.way_years(a, b)
	var ids := GameTraffic.way(a, b)
	if ids.size() < 2:
		return -1.0
	var years := 0.0
	for i in range(1, ids.size()):
		for l in GameWorld.place(str(ids[i - 1])).get("links", []):
			if str(l["to"]) == str(ids[i]):
				years += float(l["years"])
				break
	return years


## The places a town's people are held at: the wilds and dungeons within `rescue_years` of it by road.
static func prisons(town: String) -> Array:
	if GameFarTravel.is_far_town(town):
		return GameFarLife.wild_places(town)
	if not _prisons.has(town):
		_prisons[town] = GameData.world["locations"].filter(func(l): return str(l["type"]) != "town" and way_years(town, str(l["id"])) >= 0.0 and way_years(town, str(l["id"])) <= float(setting("rescue_years"))).map(func(l): return str(l["id"]))
	return _prisons[town]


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
	var biomes: Array = GameFarLife.biomes(town) if GameFarTravel.is_far_town(town) else []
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
	return ids(d, town).map(func(id): return def(id)).filter(func(q): return d.quests.is_posted(d, q))


## The errands written out in the data (`written`), beside the quests of quests.json.
static func written() -> Array:
	return [] if GameData.quests.is_empty() else data()["written"]


static func written_def(id: String) -> Dictionary:
	for q in data()["written"]:
		if str(q["id"]) == id:
			return q
	return {}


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
	for i in [1, 6]:
		if p.size() > i and p[i].begins_with("far~"):   # (a far town, and where its quest leads: GameFarLife.code)
			p[i] = GameFarLife.decode(p[i])
	if p.size() == 9:   # (asked by one of the townspeople, whose id is the last part)
		return GameNpcQuests.build(id, p)
	return _made(id, p)


static func _made(id: String, p: PackedStringArray) -> Dictionary:
	if p.size() != 8 or not keeps(p[1]) or not _whole(p[2], 1) or not _whole(p[3], 0) or not _whole(p[4], 0) or not _whole(p[7], 1):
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
		"deliver", "escort":
			var rows: Array = data()["parcels" if p[5] == "deliver" else "travellers"]
			if p[6] not in others(p[1]) or n > rows.size():
				return {}
			vals["to"] = GameQuests.place_name(p[6])
			q["objective"] = {"type": p[5], "target": p[6], "years": limit(p[1], p[6])}
			if p[5] == "deliver":
				q["objective"]["item"] = str(rows[n - 1]["item"])
				vals["item"] = GameItems.item_name(str(rows[n - 1]["item"])).to_lower()
			else:
				_person(q, rows[n - 1], vals)
			q["objective"]["label"] = text("label_" + p[5], vals)
			q["reward"] = _errand_pay(p[5], way_years(p[1], p[6]), GameAges.era_of(int(p[2])))
		"rescue":
			var rows: Array = data()["travellers"]
			if p[6] not in prisons(p[1]) or n > rows.size():
				return {}
			vals["place"] = GameQuests.place_name(p[6])
			_person(q, rows[n - 1], vals)
			q["objective"] = {"type": "rescue", "target": p[6], "years": limit(p[1], p[6]), "label": text("label_rescue", vals)}
			q["reward"] = _errand_pay("rescue", way_years(p[1], p[6]), GameAges.era_of(int(p[2])))
		"gather":
			var row := _row("materials", "material", p[6])
			if row.is_empty() or n != int(row["count"]):
				return {}
			vals.merge({"material": GameMaterials.name_of(p[6]).to_lower(), "count": n})
			q["objective"] = {"type": "gather", "material": p[6], "count": n, "years": int(setting("years_base")) + 2, "label": text("label_gather", vals)}
			q["reward"] = _pay(row)
		_:
			return {}
	_word(q, p[5], GameAges.era_of(int(p[2])), vals)
	return q


static func _pay(row: Dictionary, times: float = 1.0) -> Dictionary:
	return {"gold": int(round(float(row["gold"]) * times)), "xp": int(round(float(row["xp"]) * times)), "items": [], "flags": []}


## The whole years an errand to a place is given.
static func limit(from: String, to: String) -> int:
	return int(setting("years_base")) + int(ceil(float(setting("years_way")) * way_years(from, to)))


## What an errand of a type pays for a way of so many years, in a generation of an Age, before the generation's scale (to the nearest 5 gold).
static func _errand_pay(type: String, years: float, era: int) -> Dictionary:
	var p: Dictionary = GameNpcQuests.data()["pay"] if type == "visit" else data()["pay"][type]
	var grown := clampf(float(era) / float(data()["pay"]["full_at"]), 0.0, 1.0)
	var gold := (float(p["gold"]) + float(p["gold_year"]) * years) * (1.0 + float(data()["pay"]["gold_era"]) * grown)
	var xp := (float(p["xp"]) + float(p["xp_year"]) * years) * (1.0 + float(data()["pay"]["xp_era"]) * grown)
	return {"gold": int(round(gold / 5.0)) * 5, "xp": int(round(xp)), "items": [], "flags": []}


## Who is escorted or held: a trade of the data's list with a name of its own, by the id.
static func _person(q: Dictionary, row: Dictionary, vals: Dictionary) -> void:
	var names: Array = GameData.load_json("res://data/game/names.json")["given"]
	q["who"] = {"name": str(names[absi(hash([q["id"], "name"])) % names.size()]), "role": str(row["role"]), "class": str(row["class"]), "race": str(row["race"]), "color": str(row["color"])}
	vals["who"] = str(q["who"]["name"])
	vals["role"] = str(row["role"])


static func _row(list: String, key: String, id: String) -> Dictionary:
	for b in data()[list]:
		if str(b[key]) == id:
			return b
	return {}


## Who posted it and in what words: picked by the id, from those that fit the part of the Age.
static func _word(q: Dictionary, type: String, era: int, vals: Dictionary) -> void:
	var h := absi(hash([q["id"], "words"]))
	var far := GameFarTravel.is_far_town(str(q["giver"]))
	var posters: Array = GameFarLife.posters(str(q["giver"])) if far else data()["towns"][q["giver"]]["posters"]
	q["poster"] = GameText.fill(str(posters[h % posters.size()]), vals)
	var fit := GameFarLife.words(type) + wordings(type, era) if far else wordings(type, era)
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
	for k in ["settings", "pay", "towns", "bounties", "parcels", "travellers", "materials", "words", "written", "text", "log"]:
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
	bad.append_array(_validate_errands())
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
	for m in dat["materials"]:
		edges[int(m["from"])] = true
		edges[int(m["to"]) + 1] = true
	for type in dat["words"]:
		for w in dat["words"][type]:
			edges[int(w.get("from", 1))] = true
			edges[int(w.get("to", 0)) + 1] = true
	for era in edges:
		if int(era) > GameAges.age_length():
			continue
		for t in dat["towns"]:
			if materials(int(era)).is_empty():
				bad.append("notices.json: no material is asked for in generation %d of an Age" % era)
			if quarry(str(t), int(era)).is_empty():
				bad.append("notices.json: %s has no bounty in generation %d of an Age" % [t, era])
		for type in dat["words"]:
			if wordings(str(type), int(era)).is_empty():
				bad.append("notices.json: no wording of %s fits generation %d of an Age" % [type, era])
	return bad


## The parts of the data only the errands use.
static func _validate_errands() -> Array:
	var bad: Array = []
	var dat := data()
	for k in ["errands", "years_base", "years_way", "grace_years", "rescue_years", "quiet_share", "ambush_from", "ambush_to", "ambush_again", "foe_level", "pair_level", "site_kinds", "site_reach", "captive_reach"]:
		if not dat["settings"].has(k):
			bad.append("notices.json: settings.%s is missing" % k)
	for type in ["deliver", "escort", "rescue"]:
		for k in ["gold", "gold_year", "xp", "xp_year"]:
			if float((dat["pay"].get(type, {}) as Dictionary).get(k, 0.0)) <= 0.0:
				bad.append("notices.json: pay.%s.%s must be above 0" % [type, k])
	for k in ["full_at", "gold_era", "xp_era"]:
		if float(dat["pay"].get(k, 0.0)) <= 0.0:
			bad.append("notices.json: pay.%s must be above 0" % k)
	if not bad.is_empty():
		return bad
	if float(setting("years_base")) < 1.0 or float(setting("grace_years")) < 0.0 or float(setting("quiet_share")) < 0.0 or float(setting("quiet_share")) >= 1.0:
		bad.append("notices.json: years_base must be 1 or more, grace_years 0 or more and quiet_share 0 or more and under 1")
	if float(setting("ambush_from")) <= 0.0 or float(setting("ambush_to")) < float(setting("ambush_from")) or float(setting("ambush_to")) + float(setting("ambush_again")) >= 0.95:
		bad.append("notices.json: the ambushes must lie on the way, ambush_from above 0 and ambush_to with ambush_again under 0.95")
	for k in setting("site_kinds"):
		if not GameWilds.data()["landmarks"].has(str(k)):
			bad.append("notices.json: site_kinds names '%s', which is no landmark" % k)
	for type in GameErrands.KINDS + ["kill"]:
		if (dat["words"].get(type, []) as Array).is_empty() or not dat["text"].has("label_" + str(type)):
			bad.append("notices.json: %s needs its words and its label" % type)
	for p in dat["parcels"]:
		if str(GameItems.item_def(str(p.get("item", ""))).get("kind", "")) != "parcel":
			bad.append("notices.json: the parcel '%s' is no item of the kind parcel" % p.get("item", ""))
	if (dat["parcels"] as Array).is_empty() or (dat["travellers"] as Array).is_empty():
		bad.append("notices.json: at least one parcel and one traveller are needed")
	var people: Array = dat["travellers"].duplicate()
	for t in dat["towns"]:
		if prisons(str(t)).is_empty():
			bad.append("notices.json: no place near %s to hold a captive" % t)
		for to in dat["towns"]:
			if str(to) != str(t) and way_years(str(t), str(to)) <= 0.0:
				bad.append("notices.json: no road from %s to %s" % [t, to])
	for m in dat["materials"]:
		if not GameMaterials.has(str(m.get("material", ""))) or int(m.get("count", 0)) < 1 or int(m.get("gold", 0)) < 1 or int(m.get("xp", 0)) < 1 or int(m.get("from", 0)) < 1 or int(m.get("to", 0)) < int(m.get("from", 0)):
			bad.append("notices.json: the material '%s' needs to be one, with a count, gold, xp and a part of the Age" % m.get("material", ""))
	var ids_seen := {}
	for q in dat["written"]:
		var id := str(q.get("id", ""))
		var o: Dictionary = q.get("objective", {})
		if id == "" or is_made(id) or ids_seen.has(id) or GameData.quests.any(func(w): return str(w["id"]) == id):
			bad.append("notices.json: written errand '%s' needs an id of its own" % id)
		ids_seen[id] = true
		for k in ["name", "giver", "poster", "text", "outcome", "requires", "reward"]:
			if not q.has(k):
				bad.append("notices.json: %s has no %s" % [id, k])
		if not dat["towns"].has(str(q.get("giver", ""))) or str(o.get("type", "")) not in GameErrands.KINDS or float(o.get("years", 0.0)) < 1.0 or str(o.get("label", "")) == "":
			bad.append("notices.json: %s needs a town that gives it, an errand's type, a label and years" % id)
			continue
		match str(o["type"]):
			"deliver", "escort":
				if not dat["towns"].has(str(o.get("target", ""))) or str(o["target"]) == str(q["giver"]):
					bad.append("notices.json: %s must lead to another town" % id)
				if str(o["type"]) == "deliver" and str(GameItems.item_def(str(o.get("item", ""))).get("kind", "")) != "parcel":
					bad.append("notices.json: %s carries no parcel" % id)
			"rescue":
				if GameWorld.place(str(o.get("target", ""))).is_empty() or way_years(str(q["giver"]), str(o["target"])) < 0.0:
					bad.append("notices.json: %s names no place that can be reached" % id)
			"gather":
				if not GameMaterials.has(str(o.get("material", ""))) or int(o.get("count", 0)) < 1:
					bad.append("notices.json: %s asks for no material" % id)
		if str(o["type"]) in ["escort", "rescue"]:
			people.append(q.get("who", {}))
			if str((q.get("who", {}) as Dictionary).get("name", "")) == "":
				bad.append("notices.json: %s needs the name of who it is about" % id)
	for w in people:
		if str(w.get("role", "")) == "" or not GameData.classes.has(str(w.get("class", ""))) or not GameData.races.has(str(w.get("race", ""))) or not Color.html_is_valid(str(w.get("color", ""))):
			bad.append("notices.json: the traveller '%s' needs a role, a class, a race and a colour" % w.get("role", ""))
	return bad
