## The creatures of the sea (data/world/sea_life.json, checked by tools/check_data.gd): the ones of creatures.json with `sea`, met only by an heir
## under sail. By hand they swim round the boat (`refresh`: which tile holds one is a hash of the seed, the tile and the time of the world, never the
## dynasty's dice) and one that reaches her fights as any creature of the open world does (GameSandbox contact, GameLevels level). On a voyage one may
## be met at the end of the way (`after_voyage`), so the fight ends on the shore sailed to. They never come ashore, no other table picks them
## (GameSpawn.wild, GameEvents) and nothing of them is saved.
## Run: godot --headless --path . -s res://tests/test_game_sea_life.gd
class_name GameSeaLife
extends RefCounted

const PATH := "res://data/world/sea_life.json"
const WATERS := ["sea", "lake", "river"]

static var _cache: Dictionary = {}
static var _sea: Dictionary = {}   # creature id -> whether it is one of the sea


static func data() -> Dictionary:
	if _cache.is_empty():
		_cache = GameData.load_json(PATH)
	return _cache


static func setting(key: String) -> float:
	return float(data()["settings"][key])


static func is_sea(id: String) -> bool:
	if _sea.is_empty():
		GameData.load_all()
		for c in GameData.creatures:
			_sea[str(c["id"])] = bool(c.get("sea", false))
	return bool(_sea.get(id, false))


## Whether a fight is with a creature of the sea (the battle screen draws it on the boat's deck).
static func fought(b: GameBattle) -> bool:
	return b != null and b.enemies.any(func(e: Dictionary) -> bool: return is_sea(str(e.get("id", ""))))


## A number from 0 to 1 for a key: a hash, no die.
static func _u(key: Array) -> float:
	var r := RandomNumberGenerator.new()
	r.seed = hash(key)
	return r.randf()


## The creatures that live in a water now (the era of the Age, the weather, the night): [{id, weight}] by id.
static func table(d: GameDynasty, water: String, night: bool) -> Array:
	var era := d.era_gen()
	var out: Array = []
	for c in GameData.creatures:
		var id := str(c["id"])
		var spec: Dictionary = data()["creatures"].get(id, {})
		if spec.is_empty() or era < int(c["min_gen"]) or era > int(c["max_gen"]) or not water in (spec["waters"] as Array):
			continue
		var w := float(spec["weight"]) * float((spec.get("weather", {}) as Dictionary).get(str(d.world.weather_id), 1.0))
		if night:
			w *= float(spec.get("night", 1.0))
		out.append({"id": id, "weight": w})
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return str(a["id"]) < str(b["id"]))
	return out


static func _pick(rows: Array, u: float) -> String:
	var total := 0.0
	for r in rows:
		total += float(r["weight"])
	var roll := u * total
	for r in rows:
		roll -= float(r["weight"])
		if roll < 0.0:
			return str(r["id"])
	return "" if rows.is_empty() else str(rows.back()["id"])


## Which stretch of the world's time it is: the same tile holds the same creature through one.
static func slot(d: GameDynasty) -> int:
	return floori(d.world_seconds / (setting("slot_days") * float(GameDay.setting("day_seconds"))))


## The creature a tile of water holds now, "" for none (nearly always).
static func at_tile(d: GameDynasty, x: int, z: int, night: bool) -> String:
	if _u([d.seed_value, "sea_life", x, z, slot(d)]) >= setting("per_tile"):
		return ""
	var water := GameSeaLanes.water_body(d.seed_value, x, z)
	return "" if water == "" else _pick(table(d, water, night), _u([d.seed_value, "sea_kind", x, z, slot(d)]))


## The sea creatures round the boat, with the sandbox's own (GameSandbox.refresh): new ones where the water in the square round the heir holds them,
## not within `safe` tiles, at most `max`; none in the breather after a fight. Ashore (`aboard` false) they are all let go.
static func refresh(sb: GameSandbox, aboard: bool, radius: int) -> void:
	var d := sb.d
	if not aboard:
		if sb.creatures.any(func(a: Dictionary) -> bool: return is_sea(str(a["id"]))):
			sb.creatures = sb.creatures.filter(func(a: Dictionary) -> bool: return not is_sea(str(a["id"])))
		return
	if d.world_seconds < sb.rest_until or GameCreative.peaceful(d):
		return
	var here := sb.creatures.filter(func(a: Dictionary) -> bool: return is_sea(str(a["id"])))
	var room := int(setting("max")) - here.size()
	if room <= 0:
		return
	var night := GameDay.is_night(d)
	var now := slot(d)
	for dz in range(-radius, radius + 1):
		for dx in range(-radius, radius + 1):
			if room <= 0:
				return
			if Vector2(dx, dz).length() < setting("safe"):
				continue
			var x := sb.heir.x + dx
			var z := sb.heir.y + dz
			var id := at_tile(d, x, z, night)
			var key := "%d,%d" % [x, z]
			if id == "" or int(sb.sea_met.get(key, now - 1)) == now:
				continue   # (each shows itself once in its time, beaten or fled from)
			sb.sea_met[key] = now
			sb.creatures.append(_agent(sb, id, x, z))
			room -= 1


static func _agent(sb: GameSandbox, id: String, x: int, z: int) -> Dictionary:
	var a := GameBehaviour.new_agent(sb.next_uid, id, float(x) + 0.5, float(z) + 0.5)
	a["level"] = GameLevels.level_for(sb.d, x, z)
	sb.next_uid += 1
	return a


## The creature a voyage of `tiles` from one tile to another meets, "" for none: `per_1000` for each thousand tiles, at most `most`.
static func met_on(d: GameDynasty, from: Vector2i, to: Vector2i, tiles: int, set_out: int) -> String:
	if GameCreative.peaceful(d):
		return ""
	var key := [d.seed_value, "sea_meet", from.x, from.y, to.x, to.y, set_out]
	if _u(key) >= minf(setting("most"), setting("per_1000") * float(tiles) / 1000.0):
		return ""
	return _pick(table(d, "sea", GameDay.is_night(d)), _u(key + ["kind"]))


## The end of a voyage under the family's own sail, the heir ashore at the landing: a creature met on the way is fought now, and an heir who flees
## it stays on the landing. The line told, "" when nothing was met.
static func after_voyage(sb: GameSandbox, from: Vector2i, tiles: int, set_out: int, ship: String) -> String:
	var d := sb.d
	if d.state != "life" or d.battle != null:
		return ""
	var id := met_on(d, from, sb.heir, tiles, set_out)
	if id == "":
		return ""
	if d.start_encounter([id], "", 1.0, [GameLevels.level_for(d, sb.heir.x, sb.heir.y)], [[sb.heir.x, sb.heir.y]]) == null:
		return ""
	d.mark_map_fight()
	d.sandbox_escape = {"x": sb.heir.x, "z": sb.heir.y}
	sb.fight_spots = [sb.heir_point()]
	var line := GameText.fill(str(data()["text"]["met"]), {"foe": str(GameCombat.creature_def(id)["name"]), "ship": ship, "heir": d.heir.name})
	sb.log.append({"kind": "fight", "text": line})
	return line


# ---------------------------------------------------------------- the data

static func validate() -> Array:
	return problems(data())


static func problems(dat: Dictionary) -> Array:
	var bad: Array = []
	for k in ["settings", "creatures", "text"]:
		if typeof(dat.get(k)) != TYPE_DICTIONARY:
			return ["sea_life.json: %s is missing" % k]
	var ranges := {"per_tile": [0.000001, 0.01], "slot_days": [1, 400], "safe": [2, 9], "max": [1, 6], "per_1000": [0, 1], "most": [0, 0.9]}
	for k in ranges:
		var v: Variant = dat["settings"].get(k)
		if typeof(v) not in [TYPE_INT, TYPE_FLOAT] or float(v) < float(ranges[k][0]) or float(v) > float(ranges[k][1]):
			bad.append("sea_life.json: settings.%s must be %s to %s" % [k, ranges[k][0], ranges[k][1]])
	if not str(dat["text"].get("met", "")).contains("{foe}"):
		bad.append("sea_life.json: text.met must fill {foe}")
	GameData.load_all()
	var spans: Array = []
	var known := {}
	for c in GameData.creatures:
		var id := str(c["id"])
		if not bool(c.get("sea", false)):
			continue
		known[id] = true
		if not dat["creatures"].has(id):
			bad.append("sea_life.json: the sea creature '%s' lives in no water" % id)
		if str(c.get("born", "")) != "none" or bool(c.get("boss", false)) or bool(c.get("farm", false)):
			bad.append("sea_life.json: '%s' must be born none and no legend or farm animal (a ranch keeps nothing that swims)" % id)
		if not bool(GameBehaviour.params(id)["swimmer"]):
			bad.append("sea_life.json: '%s' does not swim (behaviour.json)" % id)
		if "sea" in (dat["creatures"].get(id, {}).get("waters", []) as Array):
			spans.append([int(c["min_gen"]), int(c["max_gen"])])
	for id in dat["creatures"]:
		var spec: Dictionary = dat["creatures"][id]
		if not known.has(id):
			bad.append("sea_life.json: '%s' is no sea creature of creatures.json" % id)
		var waters: Variant = spec.get("waters")
		if typeof(waters) != TYPE_ARRAY or (waters as Array).is_empty() or (waters as Array).any(func(w): return w not in WATERS):
			bad.append("sea_life.json: '%s' needs waters of %s" % [id, ", ".join(WATERS)])
		if float(spec.get("weight", 0.0)) <= 0.0:
			bad.append("sea_life.json: '%s' needs a weight above 0" % id)
	for era in [1, 25, 100, 200, 400, 700, 1000, 1100]:
		if not spans.any(func(s: Array) -> bool: return s[0] <= era and era <= s[1]):
			bad.append("sea_life.json: nothing lives in the sea in generation %d of an Age" % era)
	return bad
