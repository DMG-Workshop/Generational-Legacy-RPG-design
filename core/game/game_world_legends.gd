## The legends of the wide world (core, no UI; data/world/world_legends.json, checked by tools/check_data.gd): major, minor and lesser ones,
## asleep in lairs out of doors all over the open world.
## - MAJOR: creatures of data/creatures marked `boss` and `far` (their fights, heirlooms, titles and drops are any legend's). Once each in the
##   world in every Age; GameDynasty.stirring_legends leaves them out, so the hunt board, the autopilot, rivals and debts never meet one.
## - MINOR: a named champion made of an ordinary creature, once each, nearer home; every `minor_years` years each is somewhere else, and back if slain.
## - LESSER: one or two in every block of the world (GameFarPlaces; the home map is block 0,0), named and patterned by a hash, and another
##   in its place each `lesser.years` years.
## WHERE: a legend's block is found by a few keyed tries for land it likes (`_roster`, point samples only: cheap); the lair itself is at one of the
## block's wilds (`lair`), on open ground beside it (`_spot`, known only once the block is loaded round the heir). Everything is a pure function of
## the seed and the `period`; no dice of the dynasty's are drawn. Nothing changes the land: a lair is a ring of the wilds' glyphs.
## THE MEETING: a legend sleeps, never sets on anyone, and is woken by Use (asked twice) or Attack. Its fight has the open world's variety on
## (GameVariety: patterns, phases). HEARSAY: town guards and the people of a tavern speak of major and minor ones (`rumour`, `hear`), which marks the world map.
## Saved: GameDynasty.world_legends ({heard: {id: period}, slain: {id: period}, won: n}), only when not empty, cleaned on load.
class_name GameWorldLegends
extends RefCounted

const PATH := "res://data/world/world_legends.json"
const PREFIX := "lair:"
const HOME := Vector2i.ZERO
const PATTERNS := ["heavy", "brace", "sweep", "mend", "ward"]   # (never a call: a champion's servants come with its phases)

static var _cache: Dictionary = {}
static var _blocks: Dictionary = {}    # world key -> {legend id: Vector2i}
static var _lairs: Dictionary = {}     # "world key|lair id|period" -> the lair, its spot not known yet
static var _spots: Dictionary = {}     # the same key -> Vector2i


static func data() -> Dictionary:
	if _cache.is_empty():
		var v: Variant = GameData.load_json(PATH)
		_cache = v if typeof(v) == TYPE_DICTIONARY else {}
	return _cache


static func setting(key: String) -> Variant:
	return data()["settings"][key]


static func text(key: String, vals: Dictionary = {}) -> String:
	return GameText.fill(str(data()["text"][key]), vals)


static func power(rank: String) -> Dictionary:
	return data()["power"].get(rank, {})


static func reset() -> void:
	_blocks = {}
	_lairs = {}
	_spots = {}


static func _h(parts: Array) -> int:
	return absi(hash(["world_legends"] + parts))


# ---------------------------------------------------------------- who

## The ids of the unique ones, major first.
static func ids() -> Array:
	return (data()["major"] as Dictionary).keys() + (data()["minor"] as Dictionary).keys()


static func rank_of(id: String) -> String:
	return "major" if data()["major"].has(id) else ("minor" if data()["minor"].has(id) else "")


static func minor(id: String) -> Dictionary:
	return data()["minor"].get(id, {})


static func _def(id: String) -> Dictionary:
	return data()["major"].get(id, minor(id))


## The major legends not slain this Age, as creatures (GameDynasty.start_legend_at).
static func awake(d: GameDynasty) -> Array:
	return GameData.creatures.filter(func(c): return bool(c.get("far", false)) and bool(c.get("boss", false)) and not d.slain_bosses.has(c["id"]))


## The span of time a legend lairs where it does, and stays slain for: the Age (a major one), `minor_years` (a minor one) or `lesser.years` years.
static func period(d: GameDynasty, rank: String) -> int:
	if rank == "major":
		return d.age_number()
	return int(floor(d.world.year / float(data()["lesser"]["years"] if rank == "lesser" else setting("minor_years"))))


static func is_slain(d: GameDynasty, lair_row: Dictionary) -> bool:
	if str(lair_row["rank"]) == "major":
		return d.slain_bosses.has(str(lair_row["legend"]))
	return int((d.world_legends.get("slain", {}) as Dictionary).get(str(lair_row["key"]), -1)) == int(lair_row["period"])


## The level it is met at: a major one's own; a champion's own or the heir's and `lead` more, whichever is higher.
static func level_of(d: GameDynasty, lair_row: Dictionary) -> int:
	var rank := str(lair_row["rank"])
	if rank == "major":
		return int(GameCombat.creature_def(str(lair_row["legend"])).get("min_level", 1))
	var lead := int(power(rank)["lead"])
	return maxi(int(minor(str(lair_row["legend"])).get("level", 1)), d.heir.level + lead) if rank == "minor" else maxi(2, d.heir.level + int(lair_row["roll"]) % (lead + 1))


# ---------------------------------------------------------------- where

static func _world(d: GameDynasty) -> String:
	return "%d|%d|%d|%d|%d" % [d.seed_value, d.age_number(), period(d, "minor"), GameWorldGen.world_gen(), d.far_gen]


## The block each unique legend lairs in now: {id: Vector2i}, no two in one but the home map (a `ring` of 0). One no land was found for is left out.
static func roster(d: GameDynasty) -> Dictionary:
	var key := _world(d)
	if _blocks.has(key):
		return _blocks[key]
	var out := {}
	var taken := {}
	for id in ids():
		var b := HOME if int(_def(str(id))["ring"][1]) == 0 else _block_for(d, str(id), taken)
		if b != GameWorldGen.NOWHERE:
			out[id] = b
			taken[b] = true
	if _blocks.size() > 4:
		reset()
	_blocks[key] = out
	return out


## A block on the legend's ring with land it likes: the best of `tries` that have dry land; with none, looking on (to `most_tries`), a ring further out every
## `tries` more (a home far out at sea has no land for many blocks round). NOWHERE for none.
static func _block_for(d: GameDynasty, id: String, taken: Dictionary) -> Vector2i:
	var def := _def(id)
	var best := GameWorldGen.NOWHERE
	var best_score := 0
	var n := int(setting("samples"))
	for t in int(setting("most_tries")):
		if t >= int(setting("tries")) and best != GameWorldGen.NOWHERE:
			break
		var h := _h([d.seed_value, id, period(d, rank_of(id)), t])
		var lo := int(def["ring"][0])
		@warning_ignore("integer_division")
		var r := lo + h % (int(def["ring"][1]) - lo + 1) + t / int(setting("tries"))
		var side := (h / 8) % 4
		var along := (h / 64) % (2 * r) - r
		var b: Vector2i = [Vector2i(along, -r), Vector2i(r, along), Vector2i(-along, r), Vector2i(-r, -along)][side]
		if taken.has(b) or not GameFarPlaces.exists(b):
			continue
		var rect := GameFarPlaces.block_rect(b)
		var dry := 0
		var liked := 0
		for i in n:
			var x := rect.position.x + rect.size.x / 4 + _h(["at", b.x, b.y, "x", i]) % (rect.size.x / 2)
			var z := rect.position.y + rect.size.y / 4 + _h(["at", b.x, b.y, "z", i]) % (rect.size.y / 2)
			if GameWorldGen.water_at(d.seed_value, x, z):
				continue
			dry += 1
			if GameWorldGen.biome_at(d.seed_value, x, z) in (def["biomes"] as Array):
				liked += 1
		if dry * 2 < n + 1 and (dry == 0 or t < int(setting("tries"))):
			continue
		var score := 1 + liked * 2 + dry
		if score > best_score and not _wilds(d, b).is_empty():   # (a block of islands may have no wilds)
			best_score = score
			best = b
			if liked >= n - 1:
				break
	return best


## The wilds of a block, where lairs are: the block's own, or the home map's.
static func _wilds(d: GameDynasty, b: Vector2i) -> Array:
	var all: Array = GameWorldGen.anchors() if b == HOME else GameFarPlaces.places_of(d.seed_value, b)
	return all.filter(func(p): return str(p.get("type", "")) == "wilds" and (b != HOME or not str(p["id"]).begins_with("far:")))


## The unique legend's lair now: {id, key, rank, legend, of, name, epithet, period, roll, place, block, x, z, lair, scale}; {} when it has none
## (its block has no wilds). `x`, `z` are the wilds' own middle until the ground is loaded (`_placed`).
static func lair(d: GameDynasty, id: String) -> Dictionary:
	var at: Variant = roster(d).get(id)
	if at == null:
		return {}
	var key := "%s|%s" % [_world(d), id]
	if _lairs.has(key):
		return _lairs[key]
	var def := _def(id)
	var out := {}
	var spots := _wilds(d, at)
	if not spots.is_empty():
		var liked := spots.filter(func(p): return str(p["biome"]) in (def["biomes"] as Array))
		var from: Array = liked if not liked.is_empty() else spots
		var roll := _h([d.seed_value, id, period(d, rank_of(id)), "place"])
		var p: Dictionary = from[roll % from.size()]
		var rank := rank_of(id)
		var c := GameCombat.creature_def(id if rank == "major" else str(def["of"]))
		out = {"id": PREFIX + id, "key": id, "rank": rank, "legend": id, "of": str(c["id"]), "name": str(c.get("short", c["name"])) if rank == "major" else str(def["name"]),
			"epithet": str(def.get("epithet", "")), "period": period(d, rank), "roll": roll, "place": str(p["name"]), "wilds": str(p["id"]), "block": at,
			"x": int(p["x"]), "z": int(p["z"]), "lair": str(def["lair"]), "scale": float(def.get("scale", power(rank).get("scale", 1.0)))}
	_lairs[key] = out
	return out


## Every lair of a block: its unique legend's, if one is there, and its lesser ones'.
static func lairs_in(d: GameDynasty, b: Vector2i) -> Array:
	var out: Array = []
	var held := {}
	var r := roster(d)
	for id in r:
		if r[id] == b:
			var one := lair(d, str(id))
			if not one.is_empty():
				out.append(one)
				held[str(one["wilds"])] = true
	var key := "%s|%d,%d|%d" % [_world(d), b.x, b.y, period(d, "lesser")]
	if not _lairs.has(key):
		_lairs[key] = _lessers(d, b, held)
	out.append_array(_lairs[key]["list"])
	return out


static func _lessers(d: GameDynasty, b: Vector2i, held: Dictionary) -> Dictionary:
	var les: Dictionary = data()["lesser"]
	var spots := _wilds(d, b).filter(func(p): return not held.has(str(p["id"])))
	spots.sort_custom(func(p, q): return _h([d.seed_value, "les", str(p["id"])]) < _h([d.seed_value, "les", str(q["id"])]))
	var lo := int(les["count"][0])
	var n := mini(spots.size(), lo + _h([d.seed_value, "count", b.x, b.y]) % (int(les["count"][1]) - lo + 1))
	var span := period(d, "lesser")
	var list: Array = []
	for i in n:
		var p: Dictionary = spots[i]
		var h := _h([d.seed_value, "lesser", str(p["id"]), span])
		var foes: Array = les["foes"].get(str(p["biome"]), les["foes"]["plains"])
		var of := str(foes[h % foes.size()])
		var name := "%s %s" % [les["first"][(h / 11) % (les["first"] as Array).size()], les["last"][(h / 401) % (les["last"] as Array).size()]]
		var key := "%d,%d:%d" % [b.x, b.y, i]
		list.append({"id": PREFIX + key, "key": key, "rank": "lesser", "legend": "", "of": of, "name": name, "epithet": text("lesser_epithet"), "period": span, "roll": h / 7919,
			"place": str(p["name"]), "wilds": str(p["id"]), "block": b, "x": int(p["x"]), "z": int(p["z"]), "lair": str(les["lairs"][(h / 31) % (les["lairs"] as Array).size()]),
			"scale": float(power("lesser")["scale"])})
	return {"list": list}


## The lair with the tile it really stands on, or {} while its block is not loaded round the heir (what stands there is not known yet).
static func _placed(d: GameDynasty, one: Dictionary) -> Dictionary:
	var b: Vector2i = one["block"]
	if b != HOME and not GameFarPlaces.loaded_blocks().has(b):
		return {}
	var key := "%s|%s|%s" % [_world(d), one["wilds"], one["rank"]]
	if not _spots.has(key):
		_spots[key] = _spot(d, one)
	var out := one.duplicate()
	out["x"] = (_spots[key] as Vector2i).x
	out["z"] = (_spots[key] as Vector2i).y
	return out


## Open ground some way from the wilds' middle (where the paths meet): dry, bare, off the roads and clear of landmarks, gates and places; the
## first bare one, else the one with the least standing on it of the first `spot_looks`.
static func _spot(d: GameDynasty, one: Dictionary) -> Vector2i:
	var mid := Vector2i(int(one["x"]), int(one["z"]))
	var turn := TAU * float(int(one["roll"]) % 97) / 97.0
	var best := mid
	var least := 1000
	var looked := 0
	for ring in range(3, int(setting("spot_rings")) + 1):
		for i in 8:
			var a := turn + TAU * float(i) / 8.0
			var t := mid + Vector2i(roundi(cos(a) * float(ring * int(setting("spot_step")))), roundi(sin(a) * float(ring * int(setting("spot_step")))))
			if not _dry(d, t) or GameSettle.waygate_at(d, t.x, t.y) or GameWorldGen.in_anchor_ground(t.x, t.y) or GameWorldGen.road_within(float(t.x), float(t.y), 10.0):
				continue
			if not GameWildsSites.within(d, float(t.x), float(t.y), 9.0).is_empty():
				continue
			var n := _nodes(d, t)
			looked += 1
			if n < least:
				least = n
				best = t
			if n == 0 or looked >= int(setting("spot_looks")):
				return best
	return best


static func _dry(d: GameDynasty, t: Vector2i) -> bool:
	for off in [Vector2i.ZERO, Vector2i(4, 0), Vector2i(-4, 0), Vector2i(0, 4), Vector2i(0, -4), Vector2i(3, 3), Vector2i(-3, -3), Vector2i(3, -3), Vector2i(-3, 3)]:
		if GameWorldGen.water_at(d.seed_value, t.x + off.x, t.y + off.y):
			return false
	return true


## How many trees, rocks and the like stand where the lair's ring would.
static func _nodes(d: GameDynasty, t: Vector2i) -> int:
	var n := 0
	for dz in range(-3, 4):
		for dx in range(-3, 4):
			if not (GameWorldGen.tile(d, t.x + dx, t.y + dz)["node"] as Dictionary).is_empty():
				n += 1
	return n


## The lairs within `r` tiles of a point whose ground is loaded, nearest first.
static func near(d: GameDynasty, x: float, z: float, r: float) -> Array:
	var reach := r + float(int(setting("spot_step")) * int(setting("spot_rings")))
	var lo := GameFarPlaces.block_of(floori(x - reach), floori(z - reach))
	var hi := GameFarPlaces.block_of(floori(x + reach), floori(z + reach))
	var out: Array = []
	for bz in range(lo.y, hi.y + 1):
		for bx in range(lo.x, hi.x + 1):
			var b := Vector2i(bx, bz)
			if b != HOME and (not GameFarPlaces.exists(b) or not GameFarPlaces.loaded_blocks().has(b)):
				continue
			for one in lairs_in(d, b):
				if _far(one, x, z) > reach:
					continue
				var at := _placed(d, one)
				if not at.is_empty() and _far(at, x, z) <= r and not _settled(d, at):
					out.append(at)
	out.sort_custom(func(p, q): return _far(p, x, z) < _far(q, x, z))
	return out


## Whether the family has built a settlement where a lair would be: nothing sleeps there then.
static func _settled(d: GameDynasty, at: Dictionary) -> bool:
	for h in GameSettle.all(d):
		var t := GameSettle.tile_of(str(h["id"]))
		if _far(at, float(t.x), float(t.y)) <= float(setting("settled")):
			return true
	return false


static func _far(one: Dictionary, x: float, z: float) -> float:
	return Vector2(float(one["x"]) + 0.5 - x, float(one["z"]) + 0.5 - z).length()


## The lair an id names ("lair:<legend>", "lair:<bx>,<bz>:<n>"), placed; {} for none or one not loaded.
static func get_lair(d: GameDynasty, id: String) -> Dictionary:
	if not id.begins_with(PREFIX):
		return {}
	var key := id.substr(PREFIX.length())
	if rank_of(key) != "":
		var one := lair(d, key)
		return {} if one.is_empty() else _placed(d, one)
	var b := _block_in(key)
	if b == GameWorldGen.NOWHERE:
		return {}
	for one in lairs_in(d, b):
		if str(one["key"]) == key:
			return _placed(d, one)
	return {}


## The block a lesser lair's key names, or NOWHERE for no such key.
static func _block_in(key: String) -> Vector2i:
	var halves := key.split(":")
	var at := halves[0].split(",")
	if halves.size() != 2 or at.size() != 2 or not halves[1].is_valid_int() or not at[0].is_valid_int() or not at[1].is_valid_int() or key.length() > 24:
		return GameWorldGen.NOWHERE
	var b := Vector2i(int(at[0]), int(at[1]))
	return b if b == HOME or GameFarPlaces.exists(b) else GameWorldGen.NOWHERE


## The glyphs of the lairs in a square of tiles, by tile key (GameWildsSites draws them over the ground).
static func glyphs_in(d: GameDynasty, rect: Rect2i) -> Dictionary:
	var out := {}
	var mid := Vector2(rect.get_center())
	for one in near(d, mid.x, mid.y, float(rect.size.x) + 6.0):
		var rows: Array = data()["lairs"]["layouts"][str(one["lair"])]
		for j in rows.size():
			for i in str(rows[j]).length():
				var ch := str(rows[j])[i]
				var t := Vector2i(int(one["x"]) + i - 3, int(one["z"]) + j - 3)
				if ch != "." and rect.has_point(t) and not GameWorldGen.water_at(d.seed_value, t.x, t.y):
					out[GameWorldGen.tile_key(t.x, t.y)] = str(data()["lairs"]["legend"][ch])
	return out


# ---------------------------------------------------------------- the meeting

static func _vals(d: GameDynasty, one: Dictionary) -> Dictionary:
	return {"name": str(one["name"]), "level": GameText.num(level_of(d, one)), "heir": d.heir.name, "own": GameText.num(d.heir.level), "place": str(one["place"])}


## The sleepers in sight, as the agents the screen draws (GameSandbox.landmark_dwellers): each with its `site`, name and level.
static func agents(sb: GameSandbox) -> Array:
	var out: Array = []
	var p := sb.heir_point()
	for one in near(sb.d, p.x, p.y, float(GameWilds.setting("see_range")) + float(setting("see"))):
		if not is_slain(sb.d, one):
			out.append({"id": str(one["of"]), "creature": str(one["of"]), "x": float(one["x"]) + 0.5, "z": float(one["z"]) + 0.5, "mode": "idle", "uid": str(one["id"]), "site": str(one["id"]),
				"scale": float(one["scale"]), "name": str(one["name"]), "level": level_of(sb.d, one), "rank": str(one["rank"])})
	return out


static func _here(sb: GameSandbox) -> Dictionary:
	var p := sb.heir_point()
	var list := near(sb.d, p.x, p.y, float(setting("reach")))
	return list[0] if not list.is_empty() else {}


static func hint(sb: GameSandbox) -> String:
	var one := _here(sb)
	return "" if one.is_empty() else text("hint_slain" if is_slain(sb.d, one) else "hint", _vals(sb.d, one))


## Use beside a lair: the first time it asks, the next it wakes the sleeper. {} away from any lair or at an empty one.
static func use(sb: GameSandbox) -> Dictionary:
	var one := _here(sb)
	if one.is_empty() or is_slain(sb.d, one):
		return {}
	if sb.lair_asked == str(one["id"]):
		return wake(sb, str(one["id"]))
	sb.lair_asked = str(one["id"])
	var line := text("sure", _vals(sb.d, one))
	sb.log.append({"kind": "site", "text": line})
	return {"ok": true, "text": line}


## The heir wakes the legend of a lair: its fight, on the map. {ok, text}.
static func wake(sb: GameSandbox, id: String) -> Dictionary:
	var d := sb.d
	var one := get_lair(d, id)
	if one.is_empty() or is_slain(d, one) or d.battle != null or d.state != "life":
		return {"ok": false, "text": text("gone")}
	sb.lair_asked = ""
	var line := text("wakes", _vals(d, one))
	var fight: GameBattle = d.start_legend_at(str(one["legend"]), true) if str(one["rank"]) == "major" else d.start_champion(str(one["of"]), level_of(d, one), one)
	if fight == null:
		return {"ok": false, "text": text("gone")}
	var at := Vector2(float(one["x"]) + 0.5, float(one["z"]) + 0.5)
	GameTraffic._on_map(sb, at, [at])
	sb.sneaking = false
	sb.fight_site = {"id": id, "lair": one}
	hear(d, one)
	sb.log.append({"kind": "fight", "text": line})
	return {"ok": true, "text": line}


## A creature with the strength of a rank of champions in place of its own.
static func champion_def(c: Dictionary, rank: String) -> Dictionary:
	var out := c.duplicate()
	for k in ["hp", "atk", "defense", "xp", "gold"]:
		out[k] = power(rank)[k]
	return out


## What makes that foe a champion: its name, its patterns, and (a minor one) its phases.
static func dress(d: GameDynasty, foe: Dictionary, one: Dictionary) -> void:
	var rank := str(one["rank"])
	foe["name"] = str(one["name"])
	foe["champion"] = str(one["legend"]) if rank == "minor" else rank
	var all: Array = data()["lesser"]["patterns"]
	var pats: Array = minor(str(one["legend"]))["patterns"] if rank == "minor" else [all[int(one["roll"]) % all.size()]]
	if GameVariety.own_row(foe):
		pats = []
	for i in pats.size():
		GameVariety.add_pattern(d, foe, str(pats[i]), GameVariety.keyed(d.seed_value, "champion", [str(one["key"]), i]))
	GameVariety.dress_boss(d, foe)


## The phases of a champion, by what its foe carries ([] for a lesser one).
static func phases(champion: String) -> Array:
	if champion.begins_with(GameFarDungeons.MARK):   # (the guardian of a far dungeon, by its rank)
		return GameFarDungeons.phases(champion)
	return minor(champion).get("phases", [])


static func epithet(champion: String) -> String:
	if champion.begins_with(GameFarDungeons.MARK):
		return GameFarDungeons.epithet(champion)
	return str(minor(champion).get("epithet", text("lesser_epithet")))


## After a fight begun by `wake` (GameSandbox._after_landmark_fight).
static func after_fight(sb: GameSandbox, site: Dictionary) -> void:
	var d := sb.d
	var one: Dictionary = site["lair"]
	var v := _vals(d, one)
	if d.last_result != "victory":
		sb.log.append({"kind": "site", "text": text("fled", v)})
		return
	var rank := str(one["rank"])
	var lines: Array = [text("won", v)]
	if rank != "major":
		var st := d.world_legends
		var slain: Dictionary = st.get("slain", {})
		for k in slain.keys():   # (what is long over is forgotten)
			if int(slain[k]) != period(d, "minor" if rank_of(str(k)) == "minor" else "lesser"):
				slain.erase(k)
		slain[str(one["key"])] = int(one["period"])
		st["slain"] = slain
		st["won"] = int(st.get("won", 0)) + 1
		if d.state == "life":
			var r := RandomNumberGenerator.new()
			r.seed = _h([d.seed_value, "prize", str(one["key"]), int(one["period"])])
			lines.append(GameLoot._give(d, GameLoot.roll_item(r, d.gen, float(power(rank)["boost"]))))
			if rank == "minor":
				lines.append(GameGems.after_legend(d, str(one["legend"])))
	d._say(str(lines[0]))
	for l in lines:
		if str(l) != "":
			sb.log.append({"kind": "site", "text": str(l)})
			sb.drop_news.append({"text": str(l), "kind": "news", "bad": false})


## The news that a legend lairs near the heir, once each (`told_lairs` is the sandbox's own, never saved): "" for none. A unique one goes on the map.
static func news(sb: GameSandbox) -> String:
	if sb.lair_asked != "" and str(_here(sb).get("id", "")) != sb.lair_asked:   # walked away: the next Use asks again
		sb.lair_asked = ""
	var p := sb.heir_point()
	for one in near(sb.d, p.x, p.y, float(setting("warn"))):
		if sb.told_lairs.has(str(one["id"])) or is_slain(sb.d, one):
			continue
		sb.told_lairs[str(one["id"])] = true
		hear(sb.d, one)
		var v := _vals(sb.d, one)
		v["way"] = GameRoads._way(Vector2(float(one["x"]) + 0.5, float(one["z"]) + 0.5) - p)
		return text("news", v)
	return ""


# ---------------------------------------------------------------- hearsay

static func heard(d: GameDynasty, id: String) -> bool:
	return int((d.world_legends.get("heard", {}) as Dictionary).get(id, -1)) == period(d, rank_of(id))


static func hear(d: GameDynasty, one: Dictionary) -> void:
	if one.is_empty() or str(one["rank"]) == "lesser":
		return
	if not d.world_legends.has("heard"):
		d.world_legends["heard"] = {}
	d.world_legends["heard"][str(one["key"])] = int(one["period"])


## The legend townsfolk of `place` speak of on `day`: one not slain, of the `rumour_from` nearest the town the family has not heard of (all heard
## of: any), with its `clue`; {} when every one is slain. Pure.
static func rumour(d: GameDynasty, place: String, day: int) -> Dictionary:
	var a := GameWorldGen.anchor(place)
	var at := Vector2(float(a.get("x", 0)), float(a.get("z", 0)))
	var r := roster(d)
	var open: Array = r.keys().filter(func(id): return not (d.slain_bosses.has(id) if rank_of(id) == "major" else int((d.world_legends.get("slain", {}) as Dictionary).get(id, -1)) == period(d, "minor")))
	var fresh: Array = open.filter(func(id): return not heard(d, id))
	var from: Array = fresh if not fresh.is_empty() else open
	if from.is_empty():
		return {}
	var off := func(id): return Vector2(GameFarPlaces.block_rect(r[id]).get_center()).distance_to(at)
	from.sort_custom(func(p, q): return float(off.call(p)) < float(off.call(q)))
	from = from.slice(0, int(setting("rumour_from")))
	for i in from.size():
		var one := lair(d, str(from[(_h([d.seed_value, "rumour", place, day]) + i) % from.size()]))
		if not one.is_empty():
			var out := one.duplicate()
			out["clue"] = str(_def(str(one["legend"]))["clue"])
			return out
	return {}


## The unique legends the family has heard of, for the world map: [{id, name, rank, level, x, z, slain}], as `ids` lists them.
static func markers(d: GameDynasty) -> Array:
	var out: Array = []
	for id in (d.world_legends.get("heard", {}) as Dictionary) if not d.world_legends.is_empty() else {}:
		if not heard(d, str(id)):
			continue
		var one := lair(d, str(id))
		if one.is_empty():
			continue
		var at := _placed(d, one)
		if at.is_empty():
			at = one
		out.append({"id": str(id), "name": str(one["name"]), "rank": str(one["rank"]), "level": level_of(d, one), "x": int(at["x"]), "z": int(at["z"]), "slain": is_slain(d, one)})
	return out


## The lines that list them on the world map, `line_most` at most, then how many more.
static func map_lines(d: GameDynasty) -> Array:
	var marks := markers(d)
	if marks.is_empty():
		return [text("map_none")]
	var out: Array = []
	var most := int(setting("line_most"))
	for m in marks.slice(0, most):
		out.append(text("map_slain" if bool(m["slain"]) else "map_line", {"name": m["name"], "level": GameText.num(int(m["level"])), "x": m["x"], "z": m["z"]}))
	if marks.size() > most:
		out.append(text("map_more", {"n": GameText.num(marks.size() - most)}))
	return out


# ---------------------------------------------------------------- saving

static func load_state(v: Variant) -> Dictionary:
	var out := {}
	if typeof(v) != TYPE_DICTIONARY:
		return out
	for part in ["heard", "slain"]:
		if typeof(v.get(part)) != TYPE_DICTIONARY:
			continue
		var kept := {}
		for id in v[part]:
			var n: Variant = v[part][id]
			var known := rank_of(str(id)) != "" if part == "heard" else (rank_of(str(id)) == "minor" or _block_in(str(id)) != GameWorldGen.NOWHERE)
			if known and _num(n, 0.0, 1.0e9) and kept.size() < 512:
				kept[str(id)] = int(n)
		if not kept.is_empty():
			out[part] = kept
	if _num(v.get("won"), 1.0, 1.0e9):
		out["won"] = int(v["won"])
	return out


static func _num(v: Variant, lo: float, hi: float) -> bool:
	return typeof(v) in [TYPE_INT, TYPE_FLOAT] and is_finite(float(v)) and float(v) >= lo and float(v) <= hi


# ---------------------------------------------------------------- the data

static func validate() -> Array:
	return problems(data())


static func problems(dat: Dictionary) -> Array:
	var bad: Array = []
	for k in ["settings", "power", "major", "minor", "lesser", "lairs", "text"]:
		if typeof(dat.get(k)) != TYPE_DICTIONARY:
			return ["world_legends.json has no '%s'" % k]
	for k in ["tries", "most_tries", "samples", "minor_years", "settled", "see", "reach", "warn", "note_ticks", "spot_step", "spot_rings", "spot_looks", "rumour_from", "line_most"]:
		if not _num(dat["settings"].get(k), 1.0, 1000.0):
			bad.append("world_legends.json: settings.%s must be from 1 to 1000" % k)
	for rank in ["minor", "lesser"]:
		for k in ["hp", "atk", "defense", "xp", "gold", "scale", "boost", "lead"]:
			if not _num((dat["power"].get(rank, {}) as Dictionary).get(k), 0.1, 10000.0):
				bad.append("world_legends.json: power.%s.%s must be above 0" % [rank, k])
	var biomes: Array = (GameWilds.data()["ground"] as Dictionary).keys()
	var layouts: Dictionary = dat["lairs"].get("layouts", {})
	var letters: Dictionary = dat["lairs"].get("legend", {})
	for ch in letters:
		if not (GameWilds.data()["glyphs"] as Dictionary).has(str(letters[ch])):
			bad.append("world_legends.json: lairs.legend '%s' must name a glyph of wilds.json" % ch)
	for id in layouts:
		var rows: Array = layouts[id]
		if rows.size() != 7 or rows.any(func(w): return str(w).length() != 7) or str(rows[3])[3] != ".":
			bad.append("world_legends.json: the lair '%s' must be 7 by 7 with its middle bare" % id)
			continue
		for w in rows:
			for ch in str(w):
				if ch != "." and not letters.has(ch):
					bad.append("world_legends.json: the lair '%s' uses '%s', which the legend does not have" % [id, ch])
	var far: Array = GameData.creatures.filter(func(c): return bool(c.get("far", false))).map(func(c): return str(c["id"]))
	for id in far:
		if not dat["major"].has(id):
			bad.append("world_legends.json: '%s' is a far legend with no row in major" % id)
	for rank in ["major", "minor"]:
		for id in dat[rank]:
			var m: Dictionary = dat[rank][id]
			var w := "world_legends.json: %s.%s" % [rank, id]
			var ring: Variant = m.get("ring")
			if typeof(ring) != TYPE_ARRAY or ring.size() != 2 or not _num(ring[0], 0 if rank == "minor" else 1, 40) or not _num(ring[1], float(ring[0]), 40):
				bad.append("%s: ring must be [least, most] blocks from home, from 1 (a minor one 0, the home map)" % w)
			if typeof(m.get("biomes")) != TYPE_ARRAY or (m["biomes"] as Array).is_empty() or (m["biomes"] as Array).any(func(b): return b not in biomes):
				bad.append("%s: biomes must name biomes of the open world" % w)
			if not layouts.has(str(m.get("lair", ""))):
				bad.append("%s: no such lair '%s'" % [w, m.get("lair", "")])
			if str(m.get("clue", "")).strip_edges() == "":
				bad.append("%s has no clue" % w)
			if rank == "major":
				var c := GameCombat.creature_def(id)
				if id not in far or not bool(c.get("boss", false)) or (GameVariety.boss(id).get("phases", []) as Array).is_empty():
					bad.append("%s must be a creature marked boss and far, with phases in elites.json" % w)
				continue
			if dat["major"].has(id) or not GameCombat.creature_def(id).is_empty():
				bad.append("%s: the id is taken" % w)
			if str(m.get("name", "")) == "" or str(m.get("epithet", "")) == "" or not _num(m.get("level"), 1, 200):
				bad.append("%s needs a name, an epithet and a level" % w)
			if not _ordinary(str(m.get("of", ""))):
				bad.append("%s: '%s' is not an ordinary creature of the land" % [w, m.get("of", "")])
			bad.append_array(_pattern_problems(w, m.get("patterns")))
			bad.append_array(GameVariety.phase_problems(w, m.get("phases", [])))
	var les: Dictionary = dat["lesser"]
	var cnt: Variant = les.get("count")
	if typeof(cnt) != TYPE_ARRAY or cnt.size() != 2 or not _num(cnt[0], 0, 4) or not _num(cnt[1], float(cnt[0]), 4):
		bad.append("world_legends.json: lesser.count must be [least, most], at most 4")
	if not _num(les.get("years"), 1, 1000):
		bad.append("world_legends.json: lesser.years must be from 1 to 1000")
	for b in biomes:
		var foes: Array = (les.get("foes", {}) as Dictionary).get(b, [])
		if foes.is_empty() and b in ["plains", "forest", "hills", "mountains", "swamp", "tundra", "volcanic", "coast"]:
			bad.append("world_legends.json: lesser.foes has none for %s" % b)
		for f in foes:
			if not _ordinary(str(f)):
				bad.append("world_legends.json: lesser.foes.%s: '%s' is not an ordinary creature of the land" % [b, f])
	bad.append_array(_pattern_problems("world_legends.json: lesser", les.get("patterns")))
	for k in ["first", "last"]:
		if typeof(les.get(k)) != TYPE_ARRAY or (les[k] as Array).size() < 8:
			bad.append("world_legends.json: lesser.%s needs at least 8 names" % k)
	for l in les.get("lairs", [""]):
		if not layouts.has(str(l)):
			bad.append("world_legends.json: lesser.lairs: no such lair '%s'" % l)
	for k in ["news", "hint", "hint_slain", "sure", "wakes", "fled", "won", "gone", "lesser_epithet", "map_title", "map_none", "map_line", "map_slain", "map_more"]:
		if str(dat["text"].get(k, "")).strip_edges() == "":
			bad.append("world_legends.json has no text '%s'" % k)
	return bad


static func _ordinary(id: String) -> bool:
	var c := GameCombat.creature_def(id)
	return not c.is_empty() and not bool(c.get("boss", false)) and not bool(c.get("farm", false)) and not bool(c.get("sea", false)) and not bool(c.get("deep", false)) and not bool(c.get("under", false))


static func _pattern_problems(w: String, v: Variant) -> Array:
	if typeof(v) != TYPE_ARRAY or (v as Array).is_empty() or (v as Array).any(func(p): return p not in PATTERNS):
		return ["%s: patterns must be some of %s" % [w, ", ".join(PATTERNS)]]
	return []
