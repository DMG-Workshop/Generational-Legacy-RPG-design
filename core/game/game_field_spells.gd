## What the heir's fighting spells do outside a fight (data/world/field_spells.json): light in the dark, a camp fire, a tree or a rock out of the
## way, ice to cross a little water, a locked door broken, wild creatures kept off, hidden things sensed. A use belongs to a spell by its tags
## (element, school, group, type, status), never by its id. Healing, cleansing and blessings are GameCasting.self_cast's.
## `plan` and `apply` work on a dynasty and a spot ({space, x, z, dx, dz, depth}), so a replay's `cast` runs the same rules as the sandbox
## (GameSandbox.cast, which moves the heir over the ice and puts the fire up). What lasts is `GameDynasty.field_spells`:
## {light: {until, gen}, repel: {until, gen}, fire: {x, z, until, cooks, gen}} in whole world-clock seconds, saved only while something lasts.
## No dice are drawn and the autopilot never casts these.
## Run: godot --headless --path . -s res://tests/test_game_field_spells.gd
class_name GameFieldSpells
extends RefCounted

const PATH := "res://data/world/field_spells.json"
const USES := ["light", "kindle", "burn", "freeze", "break", "repel", "sense"]
const TAGS := ["element", "school", "group", "type", "status"]
const LASTING := ["light", "repel"]
const WAYS := [Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0)]

static var _cache: Dictionary = {}


static func data() -> Dictionary:
	if _cache.is_empty():
		_cache = GameData.load_json(PATH)
	return _cache


static func text(key: String, vals: Dictionary = {}) -> String:
	return str(data()["text"][key]).format(vals)


## The data of a use, {} for none.
static func use_def(id: String) -> Dictionary:
	for u in data()["uses"]:
		if str(u["id"]) == id:
			return u
	return {}


# ---------------------------------------------------------------- which spell does what

static func _fits(sp: Dictionary, row: Dictionary) -> bool:
	for k in row:
		if str(k) == "status":
			if not sp.get("statuses", []).any(func(s): return str(s["id"]) == str(row[k])):
				return false
		elif str(sp.get(k, "")) != str(row[k]):
			return false
	return true


## The uses a spell has outside a fight, in the data's order ([] for one that is only for a fight).
static func uses_of(sp: Dictionary) -> Array:
	var out: Array = []
	if sp.is_empty() or int(sp.get("mp", 0)) <= 0:
		return out   # (a spell that costs nothing in a fight would cost nothing here)
	for u in data()["uses"]:
		if (u["match"] as Array).any(func(row): return _fits(sp, row)):
			out.append(str(u["id"]))
	return out


## The mana a use of a spell costs this heir.
static func cost(h: GameHeir, sp: Dictionary, use: String) -> int:
	return maxi(1, ceili(float(GameCombat.ability_cost(sp, h.level)) * float(use_def(use).get("cost", 1.0))))


## Whether the heir knows a spell that does anything outside a fight.
static func any(d: GameDynasty) -> bool:
	if d.heir == null:
		return false
	return d.heir.spells.any(func(id): return GameCasting.kind_of(str(id)) != "" or not uses_of(GameCombat.spell(str(id))).is_empty())


## The heir's first spell with a use, "" for none.
static func spell_for(d: GameDynasty, use: String) -> String:
	for id in d.heir.spells:
		if use in uses_of(GameCombat.spell(str(id))):
			return str(id)
	return ""


# ---------------------------------------------------------------- what lasts

static func active(d: GameDynasty, use: String) -> bool:
	return left(d, use) > 0


## Whole seconds an effect has left (0 for none, or for one laid by an heir now dead).
static func left(d: GameDynasty, use: String) -> int:
	if d.field_spells.is_empty() or not d.field_spells.has(use):
		return 0
	var e: Dictionary = d.field_spells[use]
	return maxi(0, ceili(float(e["until"]) - d.world_seconds)) if int(e["gen"]) == d.gen else 0


## How much farther the heir's own light reaches in a dungeon or a mine, in tiles.
static func light_tiles(d: GameDynasty) -> float:
	return (float(use_def("light")["dungeon_tiles"]) if active(d, "light") else 0.0) + GameUnderTales.lamp_tiles(d)


## How much farther off a trap can be noticed.
static func notice_tiles(d: GameDynasty) -> int:
	return int(use_def("light")["notice_tiles"]) if active(d, "light") else 0


## The light as an item's sight (GameSight): 1 with none.
static func light_sight(d: GameDynasty) -> float:
	return float(use_def("light")["sight"]) if active(d, "light") else 1.0


## Whether a wild creature of `level` heeds the ward laid on the heir (the sea's do not).
static func wards(d: GameDynasty, a: Dictionary) -> bool:
	return active(d, "repel") and not GameSeaLife.is_sea(str(a["id"])) and int(a.get("level", 0)) <= d.heir.level + int(use_def("repel")["margin"])


## What lasts now, for the status pane and line: "Light 3:10   Creatures kept off 0:40", "" for nothing.
static func note(d: GameDynasty) -> String:
	var out: Array = []
	for use in LASTING:
		if active(d, use):
			out.append(text("note_" + str(use), {"time": GameSmoke.clock_text(left(d, use))}))
	return "   ".join(out)


## Drops what has ended and returns its lines (the sandbox's step; nothing at all with nothing cast).
static func tick(d: GameDynasty) -> Array:
	var out: Array = []
	if d.field_spells.is_empty():
		return out
	for use in d.field_spells.keys():
		if left(d, str(use)) <= 0:
			d.field_spells.erase(use)
			if str(use) in LASTING:
				out.append(text("ended_" + str(use)))
	return out


# ---------------------------------------------------------------- casting

## The spells the heir knows, for the panel: [{spell, use ("" for a heal, a cure or a blessing), kind, name, what, cost, can, why}], and the names
## of those for a fight only: {rows, fight_only}.
static func rows(sb: GameSandbox, dir: Vector2i) -> Dictionary:
	var d := sb.d
	var out: Array = []
	var only: Array = []
	for c in GameCasting.self_castable(d):
		var why := GameCasting.self_why(d, str(c["id"]))
		out.append({"spell": c["id"], "use": "", "kind": c["kind"], "name": c["name"], "what": str(data()["kind_names"][c["kind"]]), "cost": c["cost"], "can": why == "", "why": why})
	var at := spot(sb, dir)
	var refusals := {}   # (the same for every spell with the use)
	for id in d.heir.spells:
		var sp := GameSkillTree.spell(d.heir, str(id))
		var uses := uses_of(GameCombat.spell(str(id)))
		if uses.is_empty() and GameCasting.kind_of(str(id)) == "":
			only.append(str(sp.get("name", id)))
		for use in uses:
			if not refusals.has(use):
				refusals[use] = refusal(sb, at, use)
			var n := cost(d.heir, sp, use)
			var why := text("no_mana") if d.heir.mp < n else str(refusals[use])
			out.append({"spell": str(id), "use": use, "kind": "field", "name": str(sp.get("name", id)), "what": str(use_def(use)["name"]), "cost": n, "can": why == "", "why": why})
	return {"rows": out, "fight_only": only}


## The spot the heir casts from.
static func spot(sb: GameSandbox, dir: Vector2i) -> Dictionary:
	return {"space": sb.space, "x": sb.heir.x, "z": sb.heir.y, "dx": signi(dir.x), "dz": signi(dir.y), "depth": sb.delve_y}


## Why a use cannot be cast where the heir stands, "" when it can: what only the sandbox knows (a storey, a boat, a camp), then the rules' own.
static func refusal(sb: GameSandbox, at: Dictionary, use: String) -> String:
	var d := sb.d
	if d.battle != null or d.state != "life":
		return text("fight")
	if sb.space == "world" and sb.storey() > 0:
		return text("ground_only")
	if use in ["kindle", "burn", "freeze", "break", "repel"] and sb.aboard():
		return text("aboard")
	if use == "kindle" and sb.space == "world":
		if GameCamp.active(sb):
			return text("fire_camp")
		if GameSmoke.covers(d, sb.heir_point().x, sb.heir_point().y):
			return text("fire_smoke")
	return why_not(d, at, use)


static func _dungeon(at: Dictionary) -> bool:
	return GameDungeons.is_dungeon(str(at["space"]))


static func _mine(at: Dictionary) -> bool:
	return str(at["space"]).begins_with(GameDelve.SPACE)


## Why a use cannot be cast at a spot, "" when it can. Pure.
static func why_not(d: GameDynasty, at: Dictionary, use: String) -> String:
	var x := int(at["x"])
	var z := int(at["z"])
	var out := str(at["space"]) == "world"
	if left(d, use) > 0 and use in LASTING:
		return text("still_on", {"time": GameSmoke.clock_text(left(d, use))})
	if use in ["kindle", "burn", "freeze", "repel"]:
		if not out:
			return text("outside_only")
	match use:
		"light":
			if (out and not GameDay.is_night(d) and GameDay.sight_mult(d) >= 1.0) or not (out or _dungeon(at) or _mine(at)):
				return text("light_enough")
		"repel":
			if GameSandbox.in_town(x, z):
				return text("in_town")
		"kindle":
			if GameCamp.near_place(Vector2(x, z) + Vector2(0.5, 0.5)):
				return text("fire_town")
		"burn":
			if _node_near(d, x, z, use, true) == GameWorldGen.NOWHERE:
				return text("no_tree")
		"break":
			if out:
				return text("no_rock") if _node_near(d, x, z, use, false) == GameWorldGen.NOWHERE else ""
			if _lock_near(d, at).is_empty():
				return text("no_lock")
		"freeze":
			var c := crossing(d, at)
			if not bool(c["ok"]):
				return text("wide_water", {"n": int(use_def(use)["tiles"])}) if bool(c["water"]) else text("no_water")
		"sense":
			if not (out or _dungeon(at) or _mine(at)):
				return text("no_sense")
	return ""


## The nearest standing tree, or else outcrop, within a use's reach of a tile that is in the way (nothing built on it).
static func _node_near(d: GameDynasty, x: int, z: int, use: String, tree: bool) -> Vector2i:
	var reach := float(use_def(use)["reach"])
	var best := GameWorldGen.NOWHERE
	var best_d := INF
	for dx in range(-ceili(reach), ceili(reach) + 1):
		for dz in range(-ceili(reach), ceili(reach) + 1):
			var dist := Vector2(dx, dz).length()
			if dist > reach or dist >= best_d or not GameWorldGen.in_world(x + dx, z + dz):
				continue
			if GameWoods.is_down(d, x + dx, z + dz) or GameBuild.kind_at(d, x + dx, GameBuild.SURFACE, z + dz) != "":
				continue
			var t := GameWorldGen.tile(d, x + dx, z + dz)
			var kind := str((t.get("node", {}) as Dictionary).get("kind", ""))
			if bool(t.get("water", false)) or not bool(GamePath.data()["node_blocks"].get(kind, false)) or GameWoods.is_tree_node(kind) != tree:
				continue
			best_d = dist
			best = Vector2i(x + dx, z + dz)
	return best


## The shut door of a dungeon within reach, {} for none.
static func _lock_near(d: GameDynasty, at: Dictionary) -> Dictionary:
	if not _dungeon(at):
		return {}
	var space := str(at["space"])
	var best := {}
	var best_d := float(use_def("break")["reach"]) + 0.001
	for lk in GameDungeons.layout(space)["locks"]:
		var dist := Vector2(int(lk["x"]) - int(at["x"]), int(lk["z"]) - int(at["z"])).length()
		if dist < best_d and not GameDungeons.lock_open(d, space, str(lk["id"])):
			best_d = dist
			best = lk
	return best


## The way over the water: straight ahead when that has a far bank near enough, else the shortest of the four ways. {ok, water (whether there
## is water beside the heir at all), to: Vector2i, tiles}.
static func crossing(d: GameDynasty, at: Dictionary) -> Dictionary:
	var ground := GamePath.world_ground(d)
	var here := Vector2i(int(at["x"]), int(at["z"]))
	var ahead := Vector2i(int(at["dx"]), int(at["dz"]))
	var wet := false
	var best := {}
	for way in ([ahead] if ahead != Vector2i.ZERO else []) + WAYS:
		var c := _cross(ground, here, way)
		wet = wet or bool(c["water"])
		if bool(c["ok"]) and (best.is_empty() or int(c["tiles"]) < int(best["tiles"])):
			best = c
			if way == ahead:
				break
	return best if not best.is_empty() else {"ok": false, "water": wet, "to": here, "tiles": 0}


static func _cross(ground: Dictionary, from: Vector2i, way: Vector2i) -> Dictionary:
	var most := int(use_def("freeze")["tiles"])
	for i in range(1, most + 2):
		var t := Vector3i(from.x + way.x * i, GameBuild.SURFACE, from.y + way.y * i)
		if GamePath.passable(ground, t, {"water": false, "ignore_blocks": false}):
			return {"ok": i > 1, "water": i > 1, "to": Vector2i(t.x, t.z), "tiles": i}
		if not bool((ground["surface"].call(t.x, t.z) as Dictionary).get("water", false)) or not GamePath._built_kind(ground, t).is_empty():
			return {"ok": false, "water": i > 1, "to": from, "tiles": 0}   # a tree, a wall or a rock on the bank
	return {"ok": false, "water": true, "to": from, "tiles": 0}


## The heir casts a spell for a use at a spot: {ok, text, kind: "field", use, dirty: [Vector2i], opened?, to?, tiles?}. A refusal costs nothing.
## Everything the dynasty keeps changes here; the sandbox does the rest (it moves the heir, puts up the fire).
static func apply(d: GameDynasty, id: String, use: String, at: Dictionary) -> Dictionary:
	var no := func(why: String) -> Dictionary: return {"ok": false, "text": why, "kind": "field", "use": use, "dirty": []}
	if d.heir == null or d.state != "life" or id not in d.heir.spells or use not in uses_of(GameCombat.spell(id)):
		return no.call(text("unknown"))
	if d.battle != null:
		return no.call(text("fight"))
	var h := d.heir
	var sp := GameSkillTree.spell(h, id)
	var n := cost(h, sp, use)
	if h.mp < n:
		return no.call(text("no_mana"))
	var why := why_not(d, at, use)
	if why != "":
		return no.call(why)
	var def := use_def(use)
	var v := {"h": h.name, "spell": str(sp.get("name", id))}
	var x := int(at["x"])
	var z := int(at["z"])
	var out := {"ok": true, "text": "", "kind": "field", "use": use, "dirty": []}
	h.mp -= n
	match use:
		"light", "repel":
			d.field_spells[use] = {"until": floori(d.world_seconds) + int(def["seconds"]), "gen": d.gen}
			out["text"] = text("did_" + use, v)
		"kindle":
			d.field_spells["fire"] = {"x": x, "z": z, "until": floori(d.world_seconds) + int(def["seconds"]), "cooks": int(def["cooks"]), "gen": d.gen}
			out["text"] = text("did_kindle", v)
		"burn":
			var t := _node_near(d, x, z, use, true)
			v["tree"] = GameWoods.name_of(GameWoods.species_at(d, t.x, t.y)).to_lower()
			_clear(d, t)
			out["dirty"] = [t]
			out["text"] = text("did_burn", v)
		"break":
			if str(at["space"]) == "world":
				var t := _node_near(d, x, z, use, false)
				_clear(d, t)
				out["dirty"] = [t]
				out["text"] = text("did_rock", v)
			else:
				var lk := _lock_near(d, at)
				var cell := Vector2i(int(lk["x"]), int(lk["z"]))
				GameDungeons.mark(d, "d", GameDungeons.place_of(str(at["space"])), str(lk["id"]))
				v["door"] = str(lk["name"])
				out["dirty"] = [cell]
				out["opened"] = cell
				out["text"] = text("did_lock", v)
		"freeze":
			var c := crossing(d, at)
			out["to"] = c["to"]
			out["tiles"] = c["tiles"]
			out["text"] = text("did_freeze", v)
		"sense":
			out["text"] = _sense(d, at, def, v, out["dirty"])
	d._say(str(out["text"]))
	return out


## A tree or a rock is gone from its tile, as a felled tree is (GameWoods), and comes back as slowly.
static func _clear(d: GameDynasty, t: Vector2i) -> void:
	d.felled[GameWoods.key(t.x, t.y)] = float(d.world.year)
	d.gathered.erase(GameCompanions.node_key(t.x, t.y))


static func _sense(d: GameDynasty, at: Dictionary, def: Dictionary, v: Dictionary, dirty: Array) -> String:
	var x := int(at["x"])
	var z := int(at["z"])
	if _dungeon(at):
		var space := str(at["space"])
		v["n"] = int(def["dungeon_tiles"])
		var n := 0
		for t in GameDungeons.layout(space)["traps"]:
			if maxi(absi(int(t["x"]) - x), absi(int(t["z"]) - z)) <= int(def["dungeon_tiles"]) and not GameDungeons.trap_shown(d, space, str(t["id"])):
				GameDungeons.mark(d, "s", GameDungeons.place_of(space), str(t["id"]))
				dirty.append(Vector2i(int(t["x"]), int(t["z"])))
				n += 1
		if n == 0:
			return text("sensed_no_traps", v)
		v["n"] = n
		return text("sensed_traps", v)
	var parts: Array = []
	if _mine(at):
		var r := int(def["mine_tiles"])
		v["n"] = r
		var near := {}   # material -> [distance, cell]
		for dx in range(-r, r + 1):
			for dz in range(-r, r + 1):
				var c := Vector2i(x + dx, z + dz)
				var dist := Vector2(dx, dz).length()
				if dist > float(r) or GameDelve.is_open(d, c.x, int(at["depth"]), c.y):
					continue
				var m := GameDelve.vein_of(d, c.x, int(at["depth"]), c.y)
				if m != "" and (not near.has(m) or dist < float(near[m][0])):
					near[m] = [dist, c]
		var ids: Array = near.keys()
		ids.sort_custom(func(a, b): return float(near[a][0]) < float(near[b][0]) or (float(near[a][0]) == float(near[b][0]) and str(a) < str(b)))
		for m in ids:
			parts.append(text("vein", {"what": GameMaterials.name_of(str(m)).to_lower(), "n": ceili(float(near[m][0])), "dir": GameTravel.compass(Vector2i(x, z), near[m][1])}))
		v["list"] = ", ".join(parts)
		return text("sensed_no_veins" if parts.is_empty() else "sensed_veins", v)
	var far := float(def["tiles"])
	v["n"] = int(far)
	var seen := GameSight.uncover(d, x, z, far)
	for found in [["landmarks", seen["landmarks"]], ["gates", seen["gates"]], ["mouths", GameDelve.discover_near(d, x, z, far)]]:
		if not (found[1] as Array).is_empty():
			parts.append(text(str(found[0]), {"n": (found[1] as Array).size()}))
	v["list"] = ", ".join(parts)
	return text("sensed_no_land" if parts.is_empty() else "sensed_land", v)


# ---------------------------------------------------------------- the camp fire

## Puts the lit fire up as the sandbox's camp (after a cast, and at the start of a visit): a camp with no tent and no rest in it.
static func light_fire(sb: GameSandbox) -> void:
	if left(sb.d, "fire") <= 0 or GameCamp.active(sb):
		return
	var f: Dictionary = sb.d.field_spells["fire"]
	sb.camp = {"x": int(f["x"]), "z": int(f["z"]), "since": float(f["until"]) - GameCamp.setting("seconds"), "rests": 0, "cooks": int(f["cooks"]), "spell": true}


## Writes the fire back to be saved: what it has left to cook, or nothing once it is out or left behind.
static func keep_fire(sb: GameSandbox) -> void:
	if not sb.d.field_spells.has("fire"):
		return
	if GameCamp.active(sb) and sb.camp.has("spell"):
		sb.d.field_spells["fire"]["cooks"] = int(sb.camp["cooks"])
	else:
		sb.d.field_spells.erase("fire")


# ---------------------------------------------------------------- saving

## What still lasts, to be saved ({} for nothing).
static func to_state(d: GameDynasty) -> Dictionary:
	var out := {}
	for k in ["light", "repel", "fire"]:
		if left(d, k) > 0:
			out[k] = d.field_spells[k]
	return out


## The saved effects, checked, in a fixed order: anything damaged, over, or another heir's is dropped; a time longer than one casting gives is cut.
static func load_state(v: Variant, now: float, gen: int) -> Dictionary:
	var out := {}
	if typeof(v) != TYPE_DICTIONARY:
		return out
	for k in ["light", "repel", "fire"]:
		var e: Variant = (v as Dictionary).get(k)
		if typeof(e) != TYPE_DICTIONARY:
			continue
		var need: Array = ["until", "gen"] + (["x", "z", "cooks"] if k == "fire" else [])
		if need.any(func(f): return typeof(e.get(f)) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(float(e[f])) or absf(float(e[f])) > 1.0e15):
			continue
		if float(e["until"]) <= now or int(e["gen"]) != gen:
			continue
		var def := use_def("kindle" if k == "fire" else k)
		var one := {"until": mini(ceili(float(e["until"])), ceili(now) + int(def["seconds"])), "gen": gen}
		if k == "fire":
			if not GameWorldGen.in_world(int(e["x"]), int(e["z"])):
				continue
			one["x"] = int(e["x"])
			one["z"] = int(e["z"])
			one["cooks"] = clampi(int(e["cooks"]), 0, int(def["cooks"]))
		out[k] = one
	return out


# ---------------------------------------------------------------- the data

static func validate() -> Array:
	var bad: Array = []
	var dat := data()
	for k in ["uses", "kind_names", "text"]:
		if not dat.has(k):
			return ["field_spells.json: %s is missing" % k]
	GameData.load_all()
	var numbers := {"light": ["seconds", "dungeon_tiles", "notice_tiles", "sight"], "kindle": ["seconds", "cooks"], "burn": ["reach"], "freeze": ["tiles"], "break": ["reach"],
		"repel": ["seconds", "radius", "margin", "drive"], "sense": ["tiles", "dungeon_tiles", "mine_tiles"]}
	var seen: Array = []
	for u in dat["uses"]:
		var id := str(u.get("id", ""))
		if id not in USES or id in seen:
			bad.append("field_spells.json: '%s' is not a use, or is there twice" % id)
			continue
		seen.append(id)
		if str(u.get("name", "")) == "" or float(u.get("cost", 0.0)) < 1.0:
			bad.append("field_spells.json: %s needs a name and a cost of at least 1 (the spell's own mana)" % id)
		for k in numbers[id]:
			if typeof(u.get(k)) not in [TYPE_INT, TYPE_FLOAT] or float(u[k]) <= 0.0:
				bad.append("field_spells.json: %s.%s must be a number above 0" % [id, k])
		var rules: Array = u.get("match", [])
		for row in rules:
			if (row as Dictionary).is_empty() or (row as Dictionary).keys().any(func(k): return str(k) not in TAGS):
				bad.append("field_spells.json: a match row of %s names nothing, or something that is not one of %s" % [id, ", ".join(TAGS)])
			elif not GameCombat.spell_ids().any(func(sid): return _fits(GameCombat.spell(str(sid)), row)):
				bad.append("field_spells.json: a match row of %s fits no spell: %s" % [id, row])
		if rules.is_empty():
			bad.append("field_spells.json: %s belongs to no spell" % id)
	if seen.size() != USES.size():
		bad.append("field_spells.json: a use is missing (%s)" % ", ".join(USES))
	if not bad.is_empty():
		return bad
	if float(use_def("light")["sight"]) <= 1.0 or float(use_def("light")["sight"]) > GameSight.setting("max_mult"):
		bad.append("field_spells.json: light.sight is above 1 and at most sight.json's max_mult")
	if float(use_def("kindle")["seconds"]) > GameCamp.setting("seconds") or int(use_def("kindle")["cooks"]) > int(GameCamp.setting("cooks")):
		bad.append("field_spells.json: a lit fire burns no longer and cooks no more than a camp with a tent")
	if float(use_def("sense")["tiles"]) >= GameSight.setting("chart_tiles"):
		bad.append("field_spells.json: sense.tiles is less than a surveyor's chart shows")
	for k in ["healing", "cleansing", "blessing"]:
		if str(dat["kind_names"].get(k, "")) == "":
			bad.append("field_spells.json: kind_names.%s is missing" % k)
	for k in ["title", "mana", "row", "fight_only", "none", "close", "act_cast", "hint_break", "unknown", "no_mana", "fight", "outside_only", "ground_only", "aboard", "light_enough", "still_on",
			"in_town", "fire_town", "fire_smoke", "fire_camp", "no_tree", "no_rock", "no_lock", "no_water", "wide_water", "no_sense", "did_light", "did_kindle", "did_burn", "did_lock", "did_rock",
			"did_freeze", "did_repel", "sensed_traps", "sensed_no_traps", "sensed_land", "sensed_no_land", "sensed_veins", "sensed_no_veins", "vein", "landmarks", "gates", "mouths",
			"ended_light", "ended_repel", "note_light", "note_repel", "sight"]:
		if str(dat["text"].get(k, "")) == "":
			bad.append("field_spells.json: text.%s is missing" % k)
	return bad
