## Sneaking, and what the creatures of the open world's ground notice (data/world/sneak.json; no UI: ui/play/sneak_art.gd draws it).
## A creature notices the heir when they are within its own sight, as ever, AND nothing hides them (`sees`: walls, buildings, a few trees
## or rocks, high ground). GameBehaviour does the rest from `view`: a short alert before the charge, a search where it last saw them. A heir
## who sneaks (`toggle`) is slower and is noticed from nearer, nearer still at night, in bad weather, among trees and from behind.
## One set on before it has noticed begins the fight off its guard (`surprise`). The guards of a landmark notice a heir who sneaks
## from nearer too (`scale`). Everything is runtime state of the GameSandbox (`sneaking`, `sight_memo`, `sight_land`, the agents' own keys): nothing is
## saved, no die is drawn, and the autopilot, dungeons, mines and realms never ask.
## Run: godot --headless --path . -s res://tests/test_game_sneak.gd
class_name GameSneak
extends RefCounted

const PATH := "res://data/world/sneak.json"
const MEMO_MOST := 64
const LAND_MOST := 1024     # tiles kept in `sight_land` before it starts afresh
const LAND_TICKS := 240     # and it starts afresh this often anyway (a town founded or grown changes its ground)

static var _cache: Dictionary = {}


static func data() -> Dictionary:
	if _cache.is_empty():
		_cache = GameData.load_json(PATH)
	return _cache


static func _s(key: String) -> float:
	return float(data()["sneak"][key])


static func text(key: String, vals: Dictionary = {}) -> String:
	return str(data()["text"][key]).format(vals)


# ---------------------------------------------------------------- what hides the heir

## Whether nothing on the ground hides `b` from `a` (points in tiles; `shut`: the gates are shut). At most a look's length of tiles is asked.
## `land` keeps what was found of each tile (`_land`) for the next look: the same tiles are asked again and again.
static func clear(d: GameDynasty, a: Vector2, b: Vector2, shut: bool, land: Dictionary = {}) -> bool:
	var set: Dictionary = data()["sight"]
	var from := Vector2i(floori(a.x), floori(a.y))
	var to := Vector2i(floori(b.x), floori(b.y))
	var n := maxi(1, ceili(a.distance_to(b) / float(set["step"])))
	var low := float(_land(d, from.x, from.y, land)[0])
	var high := float(_land(d, to.x, to.y, land)[0])
	var left := int(set["cover_tiles"])
	var last := from
	for i in range(1, n):
		var k := float(i) / float(n)
		var p := a.lerp(b, k)
		var t := Vector2i(floori(p.x), floori(p.y))
		if t == last or t == to:
			continue
		if t.x != last.x and t.y != last.y and _wall(d, t.x, last.y, shut) and _wall(d, last.x, t.y, shut):
			return false   # (no look between two walls that meet at a corner)
		last = t
		if _wall(d, t.x, t.y, shut):
			return false
		if float(_land(d, t.x, t.y, land)[0]) > lerpf(low, high, k) + float(set["rise"]):
			return false
		if _covers(d, t.x, t.y, land):
			left -= 1
			if left <= 0:
				return false
	return true


static func _wall(d: GameDynasty, x: int, z: int, shut: bool) -> bool:
	return GameReach.tile_stops(x, z, "sight", shut) or GameWalls.built_stops(d.built, x, z)


## What never changes of a tile: [its height, whether a tree or a rock grows there].
static func _land(d: GameDynasty, x: int, z: int, land: Dictionary) -> Array:
	var key := Vector2i(x, z)
	var had: Array = land.get(key, [])
	if had.is_empty():
		var g := GameWorldGen.tile(d, x, z)
		had = [int(g["height"]), str((g["node"] as Dictionary).get("kind", "")) in data()["sight"]["cover"]]
		land[key] = had
	return had


## Whether a tile has a standing tree or a rock on it (a felled tree hides nobody: asked each time).
static func _covers(d: GameDynasty, x: int, z: int, land: Dictionary) -> bool:
	return bool(_land(d, x, z, land)[1]) and not GameWoods.is_down(d, x, z)


## `clear` for a creature of the sandbox, worked out again only when it or the heir has come to another tile.
static func sees(sb: GameSandbox, a: Dictionary, to: Vector2, shut: bool) -> bool:
	var from := Vector2(float(a["x"]), float(a["z"]))
	var key := [Vector2i(floori(from.x), floori(from.y)), Vector2i(floori(to.x), floori(to.y)), shut]
	var had: Array = sb.sight_memo.get(a["uid"], [])
	if not had.is_empty() and had[0] == key:
		return had[1]
	if sb.sight_memo.size() >= MEMO_MOST:
		sb.sight_memo.clear()
	sb.sight_looks += 1
	var ok := clear(sb.d, from, to, shut, sb.sight_land)
	sb.sight_memo[a["uid"]] = [key, ok]
	return ok


# ---------------------------------------------------------------- how near they notice

## The share of its sight a creature looking the heir's way notices them from: 1 unless they sneak.
static func mult(sb: GameSandbox) -> float:
	if not sb.sneaking:
		return 1.0
	var d := sb.d
	var m := _s("notice")
	if GameDay.is_night(d):
		m *= _s("night")
	if GameDay.sight_mult(d) < 1.0:
		m *= _s("weather")
	var trees := 0
	for dz in range(-1, 2):
		for dx in range(-1, 2):
			if (dx != 0 or dz != 0) and _covers(d, sb.heir.x + dx, sb.heir.y + dz, sb.sight_land):
				trees += 1
	if trees >= int(_s("trees_needed")):
		m *= _s("trees")
	m *= 1.0 - clampf(d.heir.trait_total("stealth"), 0.0, _s("stealth_most"))
	return clampf(m, _s("least"), 1.0)


## A range (a landmark's guards') as a heir who sneaks makes it.
static func scale(sb: GameSandbox, tiles: float) -> float:
	return tiles * mult(sb)


## The way a creature that has not noticed looks: where it is going.
static func facing(a: Dictionary) -> Vector2:
	if str(a["mode"]) == "return":
		var home := Vector2(float(a["home_x"]) - float(a["x"]), float(a["home_z"]) - float(a["z"]))
		if home.length() > 0.01:
			return home.normalized()
	return Vector2.from_angle(float(a["heading"]))


## `reach` (tiles a creature sees now) for a heir who sneaks at `m` (`mult`), looked at along `way` (from the creature to them).
static func near(a: Dictionary, reach: float, m: float, way: Vector2) -> float:
	if m >= 1.0:
		return reach
	if str(a["mode"]) == "search":
		m = minf(1.0, m * _s("wary"))
	if absf(facing(a).angle_to(way)) > deg_to_rad(_s("front_degrees")) * 0.5:
		m *= _s("behind")
	return minf(reach, maxf(_s("touch_tiles"), reach * m))


static func _way(sb: GameSandbox, a: Dictionary) -> Vector2:
	return sb.heir_point() - Vector2(float(a["x"]), float(a["z"]))


## How far a creature that has not noticed the heir would, looking along `way`, all told.
static func reach_of(sb: GameSandbox, a: Dictionary, m: float, way: Vector2) -> float:
	var id := str(a["id"])
	var reach := GameBehaviour.sight_now(id, GameDay.is_night(sb.d)) * GameDay.sight_mult(sb.d)
	if GameBeastLife.asleep(a):
		return GameBeastLife.hears(sb)   # (it sees nothing: what it hears close by wakes it)
	reach *= GameBeastLife.eye(a)   # (one in a brawl has little eye for them)
	var lies := float(GameBehaviour.params(id)["ambush_range"])
	return near(a, minf(reach, lies) if lies > 0.0 else reach, m, way)


## What GameBehaviour.step_all needs to have the creatures notice by sight (its view's `notice`).
static func view(sb: GameSandbox) -> Dictionary:
	var out: Dictionary = (data()["notice"] as Dictionary).duplicate()
	var shut := GameWalls.shut_now(sb.d)
	var m := mult(sb)
	out["sees"] = func(a: Dictionary, to: Vector2) -> bool: return sees(sb, a, to, shut)
	out["reach"] = func(a: Dictionary, reach: float) -> float: return near(a, reach, m, _way(sb, a))
	return out


## Whether a hostile creature has no idea the heir is there.
static func unaware(sb: GameSandbox, a: Dictionary) -> bool:
	if a.has("shaken") or str(a["mode"]) not in ["idle", "wander", "return", "herd", "sleep", "brawl"] or not bool(GameBehaviour.params(str(a["id"]))["hostile"]):
		return false
	var me := sb.heir_point()
	if GameSmoke.covers(sb.d, me.x, me.y):
		return true
	return _way(sb, a).length() > reach_of(sb, a, mult(sb), _way(sb, a)) or not sees(sb, a, me, GameWalls.shut_now(sb.d))


# ---------------------------------------------------------------- sneaking

## Why the heir cannot sneak now, or "".
static func why_not(sb: GameSandbox) -> String:
	var d := sb.d
	var h := {"heir": d.heir.name}
	if d.battle != null:
		return text("fight")
	if d.state != "life":
		return text("not_now", h)
	if sb.space != "world":
		return text("indoors", h)
	if sb.storey() > 0:
		return text("upstairs", h)
	if sb.aboard():
		return text("aboard", h)
	return text("riding", h) if not GameMount.mounted(d).is_empty() else ""


## Starts or ends sneaking: {ok, text}.
static func toggle(sb: GameSandbox) -> Dictionary:
	if sb.sneaking:
		sb.sneaking = false
		return {"ok": true, "text": text("off", {"heir": sb.d.heir.name})}
	var why := why_not(sb)
	if why != "":
		return {"ok": false, "text": why}
	sb.sneaking = true
	return {"ok": true, "text": text("on", {"heir": sb.d.heir.name})}


## The heir runs: they are heard. The line to say, "" when they were not sneaking.
static func ran(sb: GameSandbox) -> String:
	if not sb.sneaking:
		return ""
	sb.sneaking = false
	return text("run", {"heir": sb.d.heir.name})


## How much longer a step takes.
static func pace(sb: GameSandbox) -> float:
	return _s("pace") if sb.sneaking else 1.0


## Each tick, before anything moves: getting on a mount, a boat, a stair or through a door ends it.
static func mind(sb: GameSandbox) -> void:
	if sb.sight_land.size() > LAND_MOST or sb.tick % LAND_TICKS == 0:
		sb.sight_land.clear()
	if sb.sneaking and why_not(sb) != "":
		sb.sneaking = false


## Each tick, after the creatures have moved: a heir who sneaks is told of the first that has noticed them.
static func tell(sb: GameSandbox) -> void:
	if not sb.sneaking:
		return
	for a in sb.creatures:
		if int(a.get("saw", -1)) == sb.tick:
			var line := text("seen_by", {"foe": _name(a), "heir": sb.d.heir.name})
			sb.log.append({"kind": "sneak", "text": line})
			sb.drop_news.append({"text": line, "kind": "sneak", "bad": true})
			return


static func _name(a: Dictionary) -> String:
	return str(GameCombat.creature_def(str(a["id"])).get("name", a["id"]))


## A fight the heir began on foes that had not noticed them: those (`who`, indices in the fight) start it off their guard.
static func surprise(sb: GameSandbox, fight: GameBattle, who: Array) -> void:
	var st: Dictionary = data()["surprise"]["status"]
	for i in who:
		if int(i) < 0 or int(i) >= fight.enemies.size():
			continue
		var line := text("surprised", {"foe": str(fight.enemies[i]["name"]), "heir": sb.d.heir.name})
		fight._say(line)
		sb.log.append({"kind": "fight", "text": line})
		fight.apply_status(GameBattle.enemy_ref(int(i)), str(st["id"]), float(st["potency"]), int(st["turns"]), "heir")


# ---------------------------------------------------------------- what the screen shows

## "seen" (a creature has noticed them), "sought" (one looks for them) or "unseen".
static func state(sb: GameSandbox) -> String:
	var out := "unseen"
	if sb.space != "world":
		return out
	for a in sb.creatures:
		if str(a["mode"]) in GameBehaviour.HUNTS:
			return "seen"
		if str(a["mode"]) == "search":
			out = "sought"
	return out


## The word on the heir's state to show, "" for none (nothing is about and they are not sneaking).
static func shown(sb: GameSandbox) -> String:
	if sb.space != "world" or sb.storey() > 0:
		return ""
	var s := state(sb)
	return text("state_" + s) if sb.sneaking or s != "unseen" else ""


## The status strip's line, "" when the heir does not sneak.
static func note(sb: GameSandbox) -> String:
	return text("note", {"state": text("state_" + state(sb)).to_lower()}) if sb.sneaking else ""


## The marks over the creatures: {uid, id, x, z, sign} with sign "!" (it has just noticed the heir) or "?" (it looks for them).
static func marks(sb: GameSandbox) -> Array:
	var out: Array = []
	if sb.space != "world" or sb.storey() > 0:
		return out
	for a in sb.creatures:
		var m := str(a["mode"])
		var sign := "?" if m == "search" else ("!" if m == "alert" or (m == "chase" and sb.tick - int(a.get("saw", -1000)) < int(data()["notice"]["mark_ticks"])) else "")
		if sign != "":
			out.append({"uid": a["uid"], "id": str(a["id"]), "x": float(a["x"]), "z": float(a["z"]), "sign": sign})
	return out


## While the heir sneaks: how near each hostile creature that has not noticed them would, as {uid, x, z, way (radians it faces), front,
## back (tiles), half (radians each side of `way` that are its front)}.
static func rings(sb: GameSandbox) -> Array:
	var out: Array = []
	if not sb.sneaking or sb.space != "world" or sb.storey() > 0:
		return out
	var m := mult(sb)
	for a in sb.creatures:
		if a.has("shaken") or str(a["mode"]) in ["dead", "flee"] + GameBehaviour.HUNTS or not bool(GameBehaviour.params(str(a["id"]))["hostile"]):
			continue
		var way := facing(a)
		out.append({"uid": a["uid"], "x": float(a["x"]), "z": float(a["z"]), "way": way.angle(), "front": reach_of(sb, a, m, way), "back": reach_of(sb, a, m, -way), "half": deg_to_rad(_s("front_degrees")) * 0.5})
	return out


# ---------------------------------------------------------------- the data

static func _num(v: Variant) -> bool:
	return typeof(v) in [TYPE_INT, TYPE_FLOAT] and is_finite(float(v))


static func validate() -> Array:
	return errors(data())


static func errors(dat: Dictionary) -> Array:
	var bad: Array = []
	for part in ["sight", "notice", "sneak", "surprise", "look", "text"]:
		if typeof(dat.get(part)) != TYPE_DICTIONARY:
			return ["sneak.json: %s is missing" % part]
	for want in [["sight", ["step", "cover_tiles", "rise"]], ["notice", ["alert_ticks", "close_tiles", "keep_ticks", "go_ticks", "look_ticks", "mark_ticks"]],
			["sneak", ["pace", "notice", "night", "weather", "trees", "trees_needed", "stealth_most", "least", "front_degrees", "behind", "wary", "touch_tiles"]], ["look", ["crouch"]]]:
		for k in want[1]:
			if not _num(dat[want[0]].get(k)) or float(dat[want[0]][k]) <= 0.0:
				bad.append("sneak.json: %s.%s must be a number above 0" % [want[0], k])
	if not bad.is_empty():
		return bad
	if float(dat["sight"]["step"]) > 0.5:
		bad.append("sneak.json: sight.step must be at most 0.5, or a look would step over a wall")
	var blocks: Dictionary = GamePath.data()["node_blocks"]
	if typeof(dat["sight"].get("cover")) != TYPE_ARRAY:
		bad.append("sneak.json: sight.cover must be a list")
	else:
		for k in dat["sight"]["cover"]:
			if not bool(blocks.get(str(k), false)):
				bad.append("sneak.json: sight.cover '%s' is not something that stands in the way (pathing.json node_blocks)" % k)
	for k in ["notice", "night", "weather", "trees", "least", "behind"]:
		if float(dat["sneak"][k]) > 1.0:
			bad.append("sneak.json: sneak.%s must be at most 1" % k)
	if float(dat["sneak"]["stealth_most"]) >= 1.0 or float(dat["sneak"]["pace"]) < 1.0 or float(dat["sneak"]["wary"]) < 1.0 or float(dat["sneak"]["front_degrees"]) > 360.0:
		bad.append("sneak.json: sneak needs stealth_most below 1, pace and wary at least 1, and front_degrees at most 360")
	if float(dat["sneak"]["touch_tiles"]) >= float(GameSandbox.setting("contact_range")):
		bad.append("sneak.json: sneak.touch_tiles must be under sandbox.json's contact_range, or nothing could be surprised")
	var st: Variant = dat["surprise"].get("status")
	if typeof(st) != TYPE_DICTIONARY or GameCombat.status_def(str((st as Dictionary).get("id", ""))).is_empty() or not _num(st.get("turns")) or float(st["turns"]) < 1.0 or not _num(st.get("potency")) or float(st["potency"]) <= 0.0:
		bad.append("sneak.json: surprise.status needs a known status id, turns and a potency")
	if float(dat["look"]["crouch"]) > 1.0:
		bad.append("sneak.json: look.crouch must be at most 1")
	for k in ["alert", "search", "ring", "unseen"]:
		if typeof(dat["look"].get(k)) != TYPE_ARRAY or (dat["look"][k] as Array).size() != 3 or not (dat["look"][k] as Array).all(_num):
			bad.append("sneak.json: look.%s needs a colour [r, g, b]" % k)
	var holes := {"on": ["heir"], "off": ["heir"], "run": ["heir"], "indoors": ["heir"], "upstairs": ["heir"], "riding": ["heir"], "aboard": ["heir"], "fight": [], "not_now": ["heir"],
		"seen_by": ["foe", "heir"], "surprised": ["foe", "heir"], "button_on": [], "button_off": [], "state_unseen": [], "state_sought": [], "state_seen": [], "note": ["state"]}
	for k in holes:
		var line := str(dat["text"].get(k, ""))
		if line == "" or (holes[k] as Array).any(func(h): return not ("{%s}" % h) in line):
			bad.append("sneak.json: text.%s is missing or lacks one of %s" % [k, str(holes[k])])
	return bad
