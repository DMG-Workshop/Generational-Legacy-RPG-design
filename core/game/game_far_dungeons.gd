## The dungeons of the far world (data/world/far_dungeons.json; checked by `validate`, tools/check_data.gd). GameFarPlaces puts three to nine
## in each block of the far land, as many for its size as the home map has; each is a real one, built from what the six authored dungeons are
## made of: it is `like` one of them (its look, rooms, contents, loot and guardian's kin; picked by its name and its land) and all of its
## floors, the first too, are laid out by GameDungeonFloors.plan from the world's seed. This says, from the seed and the place alone, how
## many floors it has, how dangerous it is and what that is in words, what of its own land lives in it, how good its chests are, who guards
## its last floor; and where its door stands on the open world while its block is loaded (`open`, `close`: GameFarPlaces). GameDungeons,
## GameDungeonFloors, GameDungeonLoot and GameDungeonArt ask here for any place that is not one of the six (`row_*`, `is_far`). The six keep
## their legends, keys, locks, captives and unique things; what a far one has of its own is GameFarFinds'. Nothing is worked out for a dungeon until the heir's block holds it (its spec) or
## the heir goes in (its floors); nothing is saved but the marks of what was opened or slain (GameDynasty.dungeon_marks), held to
## `marks_max` for all of them together (`tidy`). No die of the dynasty's is drawn.
## Run: godot --headless --path . -s res://tests/test_game_far_dungeons.gd
class_name GameFarDungeons
extends RefCounted

const PATH := "res://data/world/far_dungeons.json"
const MARK := "far_"   # what a far dungeon's id starts with in a mark's key (GameDungeons.mark_key: no colon may stand in it)
const TEXTS := ["one_floor", "floors", "hint_door", "hint_near", "found", "card", "captive_name", "captive_home", "captive_lost", "captive_marks", "captive_tells", "tells_vault", "tells_guardian", "locked",
	"key_here", "key_floor", "treasure"]

static var _cache: Dictionary = {}
static var _seed := -1
static var _specs: Dictionary = {}    # place id -> its spec, for the seed `_seed` ({}: no such place)
static var _near: Dictionary = {}     # place id -> {spec, door, rect}: the doors of the blocks loaded now
static var _solid: Dictionary = {}    # tile_key -> true: the body of their entrances (GameDungeonArt.blocks)
static var _rows: Dictionary = {}     # "contents|like" and "loot|like|rank" -> a row made from the six's
static var _beasts: Dictionary = {}   # "land|era" -> the creatures of that land in that Age


static func data() -> Dictionary:
	if _cache.is_empty():
		_cache = GameData.load_json(PATH)
	return _cache


static func setting(key: String) -> float:
	return float(data()["settings"][key])


static func text(key: String, vals: Dictionary = {}) -> String:
	return GameText.fill(str(data()["text"][key]), vals)


# ---------------------------------------------------------------- which place

## Whether a place's id is a far dungeon's ("far:bx:bz:dungeon:n").
static func is_far(place: String) -> bool:
	return place.begins_with("far:") and place.contains(":dungeon:")


## Its spec in the world in use: {id, name, biome, x, z, away (tiles from the home map), like (one of the six), floors, danger, bottom (what the
## level is multiplied by on its last floor), rank}; {} for anything that is no far dungeon of this world.
static func of(place: String) -> Dictionary:
	if not is_far(place):
		return {}
	var now := GameDungeonPlan.deep_seed()
	if now != _seed:
		_specs = {}
		_seed = now
	if _specs.has(place):
		return _specs[place]
	if _near.has(place) and GameFarPlaces.seed_now() == now:
		_specs[place] = _near[place]["spec"]
		return _specs[place]
	var out := {}
	var q := GameFarTravel.parse(place)
	var b := Vector2i(int(q.get("bx", 0)), int(q.get("bz", 0)))
	if not q.is_empty() and GameFarPlaces.exists(b):
		for p in GameFarPlaces.places_of(now, b):
			if str(p["id"]) == place:
				out = make(now, p)
	if _specs.size() >= 2000:
		_specs = {}
	_specs[place] = out
	return out


## The spec of a far dungeon place (GameFarPlaces') for a seed. Pure.
static func make(seed_value: int, p: Dictionary) -> Dictionary:
	var id := str(p["id"])
	var r := RandomNumberGenerator.new()
	r.seed = hash([seed_value, "far_dungeon", id])
	var x := int(p["x"])
	var z := int(p["z"])
	var away := away_of(x, z)
	var t := pow(clampf(away / setting("reach"), 0.0, 1.0), setting("curve"))
	var danger := clampf(lerpf(setting("near"), setting("far"), t) + r.randf_range(-setting("spread"), setting("spread")), setting("least"), setting("most"))
	var floors := int(_pick(r, data()["floors"]))
	var like := _pick(r, like_weights(str(p["name"]), str(p["biome"])))
	var bottom := _level_mult(danger, floors)
	var rank := 0
	var ranks: Array = data()["ranks"]
	while rank < ranks.size() - 1 and bottom > float(ranks[rank]["up_to"]):
		rank += 1
	return {"id": id, "name": str(p["name"]), "biome": str(p["biome"]), "x": x, "z": z, "away": away, "like": like, "floors": floors, "danger": danger, "bottom": bottom, "rank": rank}


## How far a tile is from the home map's edge.
static func away_of(x: int, z: int) -> float:
	var n := GameWorldGen.home_size()
	return Vector2(float(maxi(0, maxi(-x, x - n + 1))), float(maxi(0, maxi(-z, z - n + 1)))).length()


## What each of the six weighs as the model of a dungeon of this name on this land.
static func like_weights(name: String, biome: String) -> Dictionary:
	var words := name.split(" ")
	var out := {}
	var last: Dictionary = data()["likes"].get(words[words.size() - 1], {})
	for id in GameDungeonFloors.data()["dungeons"]:
		var w := float(last.get(id, 0.0 if not last.is_empty() else 1.0))
		w *= float(data()["lands"].get(biome, {}).get(id, 1.0)) * float(data()["firsts"].get(words[0], {}).get(id, 1.0))
		if w > 0.0:
			out[id] = w
	return out


static func _pick(r: RandomNumberGenerator, weights: Dictionary) -> String:
	var total := 0.0
	for k in weights:
		total += float(weights[k])
	var roll := r.randf() * total
	for k in weights:
		roll -= float(weights[k])
		if roll < 0.0:
			return str(k)
	return str(weights.keys().back())


static func like(place: String) -> String:
	return str(of(place).get("like", ""))


static func floors(place: String) -> int:
	return maxi(1, int(of(place).get("floors", 1)))


## A tag for what is worked out from a far dungeon's spec: two worlds of one seed whose far lands differ keep their own.
static func tag(place: String) -> String:
	var s := of(place)
	return "" if s.is_empty() else "%s|%d|%.3f" % [s["like"], s["floors"], s["danger"]]


# ---------------------------------------------------------------- how hard

static func _level_mult(danger: float, n: int) -> float:
	return maxf(danger, minf(setting("bottom_most"), danger * (1.0 + setting("level_per_floor") * float(n - 1))))


## What the level of a floor's creatures is multiplied by: its danger, more with each floor down.
static func level_mult(place: String, n: int) -> float:
	return _level_mult(float(of(place).get("danger", 1.0)), n)


static func rank(place: String) -> Dictionary:
	return data()["ranks"][int(of(place).get("rank", 0))]


## The tier of a chest on floor `n` whose room's contents say `tier`: better the harder the dungeon and the deeper the floor.
static func tier_on(place: String, tier: String, n: int) -> String:
	var order: Array = GameDungeonFloors.data()["tiers"]
	var got := GameDungeonFloors.tier_on(tier, n + int(rank(place)["lift"]))
	return str(order[mini(order.find(got), order.find(str(rank(place)["tier_most"])))]) if got in order else got


static func rarity(place: String) -> float:
	return float(rank(place)["rarity"]) if is_far(place) else 1.0


## "three floors, hard": {floors, word, name, h} for the texts.
static func words(d: GameDynasty, place: String) -> Dictionary:
	var s := of(place)
	var n := int(s.get("floors", 1))
	return {"name": str(s.get("name", "")), "h": d.heir.name if d.heir != null else "", "word": str(rank(place)["word"]),
		"floors": text("one_floor") if n == 1 else text("floors", {"n": n})}


## What the map's card says of it ("" for anything that is no far dungeon).
static func card(d: GameDynasty, place: String) -> String:
	GameDungeonPlan.use_world(d)
	return "" if of(place).is_empty() else text("card", words(d, place))


# ---------------------------------------------------------------- what the others ask of it

## GameSpaces' record of a far dungeon's first floor ({} for an id that is none in this world).
static func record(id: String) -> Dictionary:
	if not id.begins_with("world/far:") or id.contains(GameDungeonFloors.SEP):
		return {}
	var s := of(id.trim_prefix("world/"))
	return {} if s.is_empty() or id != "world/" + str(s["id"]) else _record(s)


static func _record(s: Dictionary) -> Dictionary:
	return {"id": "world/" + str(s["id"]), "kind": "interior", "name": str(s["name"]), "parent": "world", "place": str(s["id"]),
		"door": {"space": "world", "x": int(s["x"]), "z": int(s["z"])}, "radius": 0, "layout": str(s["id"])}


## GameDungeons' row of a far dungeon: its model's rooms by role, without the people, keys and locks, which are the model's own.
static func row_contents(place: String) -> Dictionary:
	var m := like(place)
	var ck := "contents|" + m
	if not _rows.has(ck):
		var roles: Dictionary = GameDungeons.data()["dungeons"].get(m, {}).get("roles", {}).duplicate(true)
		for role in roles:
			for f in roles[role].get("features", []):
				f["text"] = data()["features"].get(str(f["name"]), f["text"])
		_rows[ck] = {"roles": roles, "fallback": []}
	return _rows[ck]


## GameDungeonFloors' row: its model's landing, rooms and guardian's kin, under a lair's name of its own.
static func row_floors(place: String) -> Dictionary:
	var s := of(place)
	if s.is_empty():
		return {}
	var out: Dictionary = GameDungeonFloors.data()["dungeons"][s["like"]].duplicate()
	var h := absi(hash([_seed, "far_lair", place]))
	var lairs: Array = data()["lairs"][s["like"]]
	var titles: Array = data()["titles"][s["like"]]
	out["floors"] = s["floors"]
	out["lair"] = lairs[h % lairs.size()]
	out["guardian"] = {"title": titles[(h / 97) % titles.size()], "pool": out["guardian"]["pool"]}
	return out


## GameDungeonLoot's row: its model's, richer in gold the more dangerous it is, with none of the unique things.
static func row_loot(place: String) -> Dictionary:
	var s := of(place)
	if s.is_empty():
		return {}
	var ck := "loot|%s|%.3f" % [s["like"], s["danger"]]
	if not _rows.has(ck):
		if _rows.size() > 200:
			_rows = {}
		var out: Dictionary = GameDungeonLoot.data()["dungeons"][s["like"]].duplicate()
		out.erase("uniques")
		out["gold_mult"] = float(out.get("gold_mult", 1.0)) * float(s["danger"])
		_rows[ck] = out
	return _rows[ck]


## The creatures of a land in an Age (GameSpawn.hunt_pool; never none).
static func beasts(biome: String, era: int) -> Array:
	var ck := "%s|%d" % [biome, era]
	if not _beasts.has(ck):
		if _beasts.size() > 100:
			_beasts = {}
		_beasts[ck] = GameSpawn.hunt_pool(era, [biome])
	return _beasts[ck]


## What lives in the dungeons of this one's land and kind in an Age, with weights: the land's own creatures (`beasts`, when any there are its own) and
## what `deep` adds. Never none.
static func dwellers(place: String, era: int) -> Array:
	var s := of(place)
	var biome := str(s.get("biome", "plains"))
	var ck := "deep|%s|%s|%d" % [biome, s.get("like", ""), era]
	if _beasts.has(ck):
		return _beasts[ck]
	var got := {}
	for c in beasts(biome, era):
		if biome in c.get("biomes", []):
			got[str(c["id"])] = 2.0
	for row in (data()["deep"]["lands"].get(biome, []) as Array) + (data()["deep"]["likes"].get(str(s.get("like", "")), []) as Array):
		if era >= int(row.get("from", 1)) and era <= int(GameBehaviour._def(str(row["id"]))["max_gen"]):
			got[str(row["id"])] = float(got.get(str(row["id"]), 0.0)) + float(row["weight"])
	if got.is_empty():   # (nothing lives on that land in this Age: what lives anywhere comes)
		for c in beasts(biome, era):
			got[str(c["id"])] = 1.0
	var out: Array = []
	for id in got:
		out.append({"id": id, "weight": got[id]})
	_beasts[ck] = out
	return out


## Who may stand in a room of this pool in this Age, with their weights: those of its model's pool, and a share of them from the land round it and
## the deep (all of them where no creature of the pool lives in this Age).
static func _here(place: String, pool: Array, era: int) -> Array:
	var rows := GameDungeons._era_rows(pool, era)
	var more := dwellers(place, era)
	var sum := 0.0
	for row in rows:
		sum += float(row["weight"])
	var share := setting("beasts")
	var all := 0.0
	for row in more:
		all += float(row["weight"])
	for row in more:
		rows.append({"id": row["id"], "weight": float(row["weight"]) / all * (sum * share / (1.0 - share) if sum > 0.0 else 1.0)})
	return rows


## Who stands at `key`: of the room's pool in this Age (its model's), a share of them from the land round it and
## the deep, or all of them where no creature of the pool lives in this Age (`_here`). The guardian is of its own pool, else the strongest of the land. Keyed as GameDungeons' own.
static func creature(d: GameDynasty, place: String, key: String, pool: Array, era: int, guardian: bool = false) -> String:
	var rows := GameDungeons._era_rows(pool, era)
	if guardian and rows.is_empty():
		var land := beasts(str(of(place).get("biome", "plains")), era)
		var best: Dictionary = land[0]
		for c in land:
			if float(c["hp"]) > float(best["hp"]):
				best = c
		return str(best["id"])
	if not guardian:
		rows = _here(place, pool, era)
	var r := RandomNumberGenerator.new()
	r.seed = GameDungeons._hash([d.seed_value, "dungeon_foe", place, key, era])
	return str(GameLoot.pick_weighted(r, rows)["id"])


# ---------------------------------------------------------------- the guardian's fight

## What a rank says of its guardian's fight (`fight`), by the rank's id or the champion's mark ("far_deadly"); {} for none.
static func fight_of(id: String) -> Dictionary:
	for r in data()["ranks"]:
		if str(r["id"]) == id.trim_prefix(MARK):
			return r["fight"]
	return {}


## Who stands with the guardian: as many as the rank says, of what lives in its lair. Keyed as the guardian is.
static func guards(d: GameDynasty, place: String, key: String, h: int) -> Array:
	var out: Array = []
	var pool: Array = GameDungeonFloors.contents(place, "boss_lair").get("foes", {}).get("pool", [])
	for i in int(rank(place)["fight"]["guards"]):
		out.append(creature(d, place, "%s#guard%d|%d" % [key, i, h], pool, d.era_gen()))
	return out


## What an ordinary creature of a far dungeon's lair is in an Age, on the whole: {hp, atk, defense}, as a hunt would make them.
static func kin(place: String, era: int) -> Dictionary:
	var rows := _here(place, GameDungeonFloors.contents(place, "boss_lair").get("foes", {}).get("pool", []), era)
	var out := {"hp": 0.0, "atk": 0.0, "defense": 0.0}
	var sum := 0.0
	for row in rows:
		sum += float(row["weight"])
	var scale := float(GameData.bal("hunt_rewards")["hunt"]["scale"])
	for row in rows:
		var c := GameBehaviour._def(str(row["id"]))
		for k in out:
			out[k] += float(c[k]) * scale * float(row["weight"]) / sum
	return out


## Makes a guardian's foe (GameDynasty.start_champion) what its rank says: stronger, with more patterns and phases of its own, and worth more.
## The guards it brings, made here (lesser ones of their kind: GameVariety.kin); [] and no change for any other champion.
static func arm(d: GameDynasty, foe: Dictionary, lair: Dictionary) -> Array:
	var f := fight_of(str(lair.get("far", "")))
	if f.is_empty():
		return []
	var kin: Dictionary = lair["kin"]   # (measured by what lives on its own floor, so it is the hardest of them in every Age)
	var own: Dictionary = GameWorldLegends.power(str(lair["rank"]))
	foe["max_hp"] = maxi(1, roundi(float(foe["max_hp"]) * float(f["hp"]) * float(kin["hp"]) / float(own["hp"])))
	foe["hp"] = foe["max_hp"]
	foe["atk"] = float(foe["atk"]) * float(f["atk"]) * float(kin["atk"]) / float(own["atk"])
	foe["def"] = float(foe["def"]) * float(f["def"]) * float(kin["defense"]) / float(own["defense"])
	for k in ["xp", "gold"]:
		foe[k] = roundi(float(foe[k]) * float(f["pay"]))
	foe["champion"] = MARK + str(lair["far"])
	for i in (f["patterns"] as Array).size():
		var p := str(f["patterns"][i])
		if not (GameVariety._v(foe).get("pt", {}) as Dictionary).has(p):
			GameVariety.add_pattern(d, foe, p, GameVariety.keyed(d.seed_value, "guardian", [str(lair["key"]), i]))
	GameVariety.dress_boss(d, foe)
	var out: Array = []
	for id in lair.get("guards", []):
		var g := GameVariety.kin(d, str(id), maxi(1, roundi(float(foe["level"]) * float(f["guard_level"]))))
		if not g.is_empty():
			out.append(g)
	return out


static func phases(champion: String) -> Array:
	return fight_of(champion).get("phases", [])


static func epithet(champion: String) -> String:
	return str(fight_of(champion).get("epithet", ""))


# ---------------------------------------------------------------- its door on the open world

## A block came in (GameFarPlaces._load): its dungeon's door opens. In one change of the places, as the towns' walls are.
static func open(seed_value: int, p: Dictionary) -> void:
	var s := make(seed_value, p)
	var id := str(p["id"])
	close(id)
	var e: Dictionary = GameDungeonArt.data()["themes"][str(GameDungeonArt.data()["dungeons"][s["like"]])]["entrance"]
	var door := Vector2i(int(s["x"]), int(s["z"]))
	var rect := Rect2i(door.x - (int(e["w"]) - 1) / 2, door.y - (int(e["h"]) - 1), int(e["w"]), int(e["h"]))
	_near[id] = {"spec": s, "door": door, "rect": rect}
	for x in range(rect.position.x, rect.end.x):
		for z in range(rect.position.y, rect.end.y):
			if Vector2i(x, z) != door:
				_solid[GameWorldGen.tile_key(x, z)] = true
	GameSpaces.add_far_dungeon(_record(s))


static func close(id: String) -> void:
	if not _near.has(id):
		return
	var rect: Rect2i = _near[id]["rect"]
	for x in range(rect.position.x, rect.end.x):
		for z in range(rect.position.y, rect.end.y):
			_solid.erase(GameWorldGen.tile_key(x, z))
	_near.erase(id)
	GameSpaces.remove_far_dungeon("world/" + id)


## The far land began again (GameFarPlaces._reset): every door and spec goes.
static func clear() -> void:
	for id in _near.keys():
		close(id)
	_solid = {}
	_specs = {}


## Whether a tile is the body of a far dungeon's entrance (not its door).
static func blocks(x: int, z: int) -> bool:
	return not _solid.is_empty() and _solid.has(GameWorldGen.tile_key(x, z))


## The doors open now whose entrance overlaps a rectangle of tiles: [{place, rect}].
static func entrances_in(view: Rect2i) -> Array:
	var out: Array = []
	for id in _near:
		if (_near[id]["rect"] as Rect2i).intersects(view):
			out.append({"place": id, "rect": _near[id]["rect"]})
	return out


## The far dungeon whose door is within `reach` tiles of one ("" for none).
static func door_near(t: Vector2i, reach: int) -> String:
	for id in _near:
		var o: Vector2i = (_near[id]["door"] as Vector2i) - t
		if maxi(absi(o.x), absi(o.y)) <= reach:
			return id
	return ""


## What the place line says at a far dungeon's door and just before it: its name, its floors and how hard it is.
static func hint(sb: GameSandbox) -> String:
	var id := door_near(sb.heir, int(setting("hint"))) if not _near.is_empty() else ""
	if id == "":
		return ""
	GameDungeonPlan.use_world(sb.d)
	return text("hint_door" if sb.heir == _near[id]["door"] else "hint_near", words(sb.d, id))


## The heir comes within sight of a door the family did not know: it goes on the family's map (GameFarTravel, seen but not yet visited) and
## the journal tells it, once. The lines said. (One whose cave an older save found there is known already.)
static func discover_near(d: GameDynasty, x: int, z: int) -> Array:
	var id := door_near(Vector2i(x, z), int(setting("sight"))) if not _near.is_empty() else ""
	if id == "" or not GameFarTravel.note(d, GameFarTravel.place_of(d.seed_value, id), false):
		return []
	var s: Dictionary = _near[id]["spec"]
	if GameDelve.mouth_found(d, int(s["x"]), int(s["z"])):
		return []
	GameDungeonPlan.use_world(d)
	var line := text("found", words(d, id))
	d._say(line)
	return [line]


## Where a heir saved on the ground an entrance now stands on is: before its door (else where they were).
static func clear_of(t: Vector2i) -> Vector2i:
	if not blocks(t.x, t.y):
		return t
	for id in _near:
		if (_near[id]["rect"] as Rect2i).has_point(t):
			return (_near[id]["door"] as Vector2i) + Vector2i(0, 1)
	return t


# ---------------------------------------------------------------- what is saved of them

## Whether a mark (GameDungeons.mark_key) is of a far dungeon.
static func _far_mark(k: String) -> bool:
	return k.get_slice(":", 1).begins_with(MARK)


## Holds the marks of the far dungeons to `marks_max`: what has come back since goes first, then the dungeons left alone the longest, whole. The
## captives freed and treasures taken stay (GameFarFinds, `kept_max` of each).
static func tidy(marks: Dictionary, year: float) -> void:
	var most := int(setting("marks_max"))
	if marks.size() <= most:
		return
	for kind in GameFarFinds.KEPT:   # (what is kept for good has a bound of its own: only a changed file passes it)
		var over := GameFarFinds.kept(marks, kind) - int(setting("kept_max"))
		if over > 0:
			var all: Array = marks.keys().filter(func(k): return str(k).begins_with(kind + ":"))
			all.sort_custom(func(a, b): return marks[a] < marks[b] if marks[a] != marks[b] else str(a) < str(b))
			for i in over:
				marks.erase(all[i])
	var last := {}    # dungeon -> the year of its newest mark
	var mine := {}    # dungeon -> its marks
	var n := 0
	for k in marks.keys():
		if not _far_mark(str(k)):
			continue
		if str(k).get_slice(":", 0) in GameFarFinds.KEPT:
			most -= 1
			continue
		if year - float(marks[k]) >= GameDungeons._span(str(k).get_slice(":", 0)):
			marks.erase(k)
			continue
		var place := str(k).get_slice(":", 1)
		last[place] = maxf(float(last.get(place, -INF)), float(marks[k]))
		if not mine.has(place):
			mine[place] = []
		mine[place].append(k)
		n += 1
	var order: Array = last.keys()
	order.sort_custom(func(a, b): return last[a] < last[b] if last[a] != last[b] else str(a) < str(b))
	while n > most and order.size() > 1:   # (the newest dungeon's always stay)
		var place: String = order.pop_front()
		for k in mine[place]:
			marks.erase(k)
			n -= 1


# ---------------------------------------------------------------- the data

static func validate() -> Array:
	return problems(data())


static func problems(dat: Dictionary) -> Array:
	var bad: Array = []
	var w := "far_dungeons.json: "
	for k in ["settings", "floors", "ranks", "likes", "lands", "firsts", "titles", "lairs", "features", "captives", "locks", "deep", "text"]:
		if not dat.has(k):
			bad.append(w + k + " is missing")
	if not bad.is_empty():
		return bad
	GameData.load_all()
	var s: Dictionary = dat["settings"]
	var spans := {"reach": [100.0, 200000.0], "curve": [0.1, 4.0], "near": [0.5, 2.0], "far": [0.5, 2.0], "spread": [0.0, 0.5], "least": [0.5, 1.0], "most": [1.0, 2.0],
		"level_per_floor": [0.001, 0.5], "bottom_most": [1.0, 2.5], "beasts": [0.0, 0.9], "sight": [1.0, 40.0], "hint": [1.0, 10.0], "marks_max": [100.0, 5000.0],
		"kept_max": [10.0, 2000.0]}
	for k in spans:
		if not GameDungeonFloors._num(s.get(k), spans[k][0], spans[k][1]):
			bad.append("%ssettings.%s must be from %s to %s" % [w, k, spans[k][0], spans[k][1]])
	if bad.is_empty() and (float(s["far"]) <= float(s["near"]) or float(s["least"]) >= float(s["near"]) or float(s["most"]) <= float(s["far"]) or float(s["bottom_most"]) < float(s["most"])):
		bad.append(w + "the danger must rise with the distance (near below far, least below near, most above far, bottom_most no less than most)")
	var fl: Variant = dat["floors"]
	if typeof(fl) != TYPE_DICTIONARY or (fl as Dictionary).size() < 3:
		bad.append(w + "floors needs three or more counts with weights")
	else:
		for k in fl:
			if not str(k).is_valid_int() or int(str(k)) < 1 or int(str(k)) > 8 or not GameDungeonFloors._num(fl[k], 0.01, 1000.0):
				bad.append("%sfloors has a bad count '%s' (1 to 8, with a weight above 0)" % [w, k])
	var tiers: Array = GameDungeonFloors.data()["tiers"]
	var ranks: Array = dat["ranks"] if typeof(dat["ranks"]) == TYPE_ARRAY else []
	if ranks.size() < 3:
		bad.append(w + "ranks needs three or more")
	for i in ranks.size():
		var r: Dictionary = ranks[i]
		if str(r.get("id", "")) == "" or str(r.get("word", "")) == "" or str(r.get("tier_most", "")) not in tiers or str(r.get("guardian", "")) not in tiers \
				or not GameDungeonFloors._num(r.get("up_to"), 0.1, 99.0) or not GameDungeonFloors._num(r.get("lift"), 0.0, 8.0) or not GameDungeonFloors._num(r.get("rarity"), 0.1, 5.0):
			bad.append("%srank %d needs an id, a word, up_to, lift, rarity and the tiers tier_most and guardian" % [w, i])
		elif i > 0 and (float(r["up_to"]) <= float(ranks[i - 1].get("up_to", 0)) or float(r["rarity"]) < float(ranks[i - 1].get("rarity", 0)) or tiers.find(str(r["guardian"])) < tiers.find(str(ranks[i - 1].get("guardian", "")))):
			bad.append("%srank '%s' must be harder and no poorer than the one before it" % [w, r["id"]])
		var f: Dictionary = r.get("fight", {})
		if not GameDungeonFloors._num(f.get("hp"), 1.0, 10.0) or not GameDungeonFloors._num(f.get("atk"), 0.5, 5.0) or not GameDungeonFloors._num(f.get("def"), 0.5, 5.0) or not GameDungeonFloors._num(f.get("guards"), 0, int(GameVariety.setting("max_foes")) - 1) \
				or not GameDungeonFloors._num(f.get("guard_level"), 0.2, 1.5) or not GameDungeonFloors._num(f.get("pay"), 1.0, 10.0) or str(f.get("epithet", "")) == "" or (f.get("patterns", []) as Array).is_empty() or (f.get("phases", []) as Array).is_empty():
			bad.append("%srank %d needs a fight: hp, atk, def, guards, guard_level, pay, patterns, phases and an epithet" % [w, i])
			continue
		var phase_pats: Array = (f["phases"] as Array).filter(func(p): return p.has("pattern")).map(func(p): return str(p["pattern"]))
		if ((f["patterns"] as Array) + phase_pats).any(func(p): return not GameVariety.data()["patterns"].has(str(p))) or (f["phases"] as Array).any(func(p): return not GameDungeonFloors._num(p.get("at"), 0.05, 0.95)):
			bad.append("%sthe fight of rank '%s' has an unknown pattern or a phase out of range" % [w, r["id"]])
		if i > 0 and (float(f["pay"]) < float((ranks[i - 1].get("fight", {}) as Dictionary).get("pay", 0)) or int(f["guards"]) < int((ranks[i - 1].get("fight", {}) as Dictionary).get("guards", 0))):
			bad.append("%sthe guardian of rank '%s' must bring no less than the one before it" % [w, r["id"]])
		if str(r.get("captive", "")) not in tiers or not GameDungeonFloors._num(r.get("treasure"), 0.0, 1.0):
			bad.append("%srank '%s' needs the tier a captive gives and how likely a treasure is" % [w, r["id"]])
	if ranks.size() > 0 and float(ranks.back().get("up_to", 0)) < float(s.get("bottom_most", 0)):
		bad.append(w + "the last rank must reach bottom_most")
	var six: Array = GameDungeonFloors.data()["dungeons"].keys()
	var names: Dictionary = GameFarPlaces.data()["names"]
	for word in names["dungeon_last"]:
		if (dat["likes"].get(str(word), {}) as Dictionary).is_empty():
			bad.append("%sno model for a dungeon called '... %s'" % [w, word])
	for word in dat["likes"]:
		if word not in names["dungeon_last"]:
			bad.append("%slikes names '%s', which no dungeon's name ends in" % [w, word])
	for word in dat["firsts"]:
		if word not in names["dungeon_first"]:
			bad.append("%sfirsts names '%s', which no dungeon's name starts with" % [w, word])
	for biome in dat["lands"]:
		if biome not in names["wilds_last"]:
			bad.append("%slands names '%s', which is no land" % [w, biome])
	for biome in names["wilds_last"]:
		if not dat["lands"].has(biome):
			bad.append("%slands says nothing of '%s'" % [w, biome])
	for part in ["likes", "lands", "firsts"]:
		for word in dat[part]:
			for id in dat[part][word]:
				if id not in six or not GameDungeonFloors._num(dat[part][word][id], 0.01, 100.0):
					bad.append("%s%s.%s has a bad weight for '%s'" % [w, part, word, id])
	for id in six:
		if (dat["titles"].get(id, []) as Array).is_empty() or (dat["titles"].get(id, []) as Array).any(func(t): return not str(t).contains("{name}")):
			bad.append("%stitles needs one or more with {name} for %s" % [w, id])
		if (dat["lairs"].get(id, []) as Array).is_empty() or (dat["lairs"].get(id, []) as Array).any(func(t): return str(t) == ""):
			bad.append("%slairs needs one or more for %s" % [w, id])
	var known := {}
	for id in GameDungeons.data()["dungeons"]:
		for role in GameDungeons.data()["dungeons"][id]["roles"]:
			for f in GameDungeons.data()["dungeons"][id]["roles"][role].get("features", []):
				known[str(f["name"])] = true
	for f in dat["features"]:
		if not known.has(f) or str(dat["features"][f]) == "":
			bad.append("%sfeatures names '%s', which no dungeon has" % [w, f])
	if 2.0 * float(s.get("kept_max", 0)) > 0.6 * float(s.get("marks_max", 0)):
		bad.append(w + "kept_max of each of the two kept marks must leave marks_max room for the rest")
	bad.append_array(GameFarFinds.problems(dat))
	for part in [["lands", dat["lands"].keys()], ["likes", six]]:
		for k in part[1]:
			var rows: Array = dat["deep"].get(part[0], {}).get(k, [])
			if rows.is_empty():
				bad.append("%sdeep.%s says nothing of '%s'" % [w, part[0], k])
			var seen := {}
			for row in rows:
				var c := GameBehaviour._def(str(row.get("id", "")))
				if c.is_empty() or seen.has(str(row["id"])) or bool(c.get("boss", false)) or bool(c.get("farm", false)) or bool(c.get("sea", false)) or not GameDungeonFloors._num(row.get("weight"), 0.01, 100.0) \
						or int(row.get("from", 1)) < 1 or int(row.get("from", 1)) > int(c["max_gen"]):
					bad.append("%sdeep.%s.%s has a bad row %s" % [w, part[0], k, row])
				seen[str(row.get("id", ""))] = true
	var used := {}
	for part in ["lands", "likes"]:
		for k in dat["deep"].get(part, {}):
			for row in dat["deep"][part][k]:
				used[str(row.get("id", ""))] = true
	for c in GameData.creatures:
		if bool(c.get("deep", false)) and not used.has(str(c["id"])):
			bad.append("%snothing says where the deep creature '%s' lives" % [w, c["id"]])
	for k in TEXTS:
		if str(dat["text"].get(k, "")) == "":
			bad.append("%sthe text '%s' is missing" % [w, k])
	return bad
