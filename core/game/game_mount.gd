## Mounts (roadmap item 24; data/creatures/mount.json). A grown horse on the family's ranch can be ridden (its roster entry
## carries `mounted`, saved only when true). A mount raises the most the heir can carry and, once they have walked a good
## stretch of the open world without stopping, shortens the time a step takes. Nothing here draws a die or touches a battle:
## the carry bonus sits on `GameHeir.mount_carry` (runtime, worked out again by `sync`), the pace is read by
## `GameSandbox.step_pace`, and the autopilot has no horse, so its results and the golden digests do not move.
class_name GameMount
extends RefCounted

const PATH := "res://data/creatures/mount.json"

static var _cache: Dictionary = {}


static func data() -> Dictionary:
	if _cache.is_empty():
		_cache = GameData.load_json(PATH)
	return _cache


static func setting(key: String) -> Variant:
	return data()["settings"][key]


static func text(key: String, vals: Dictionary = {}) -> String:
	return str(data()["text"][key]).format(vals)


static func is_mount(species: String) -> bool:
	return data()["mounts"].has(species)


## "" when this creature can be ridden, else the reason it cannot.
static func why_not(e: Dictionary) -> String:
	var name := str(e.get("name", ""))
	if not is_mount(str(e.get("species", ""))):
		return text("not_a_mount", {"name": name})
	if str(e.get("stage")) not in setting("stages"):
		return text("too_young", {"name": name})
	if int(e.get("mood", 0)) < int(GameRanch.data()["work"]["min_mood"]):
		return text("unhappy", {"name": name})
	return ""


## The kept creature the heir rides, or {}.
static func mounted(d: GameDynasty) -> Dictionary:
	for e in d.roster:
		if bool(e.get("mounted", false)) and why_not(e) == "":
			return e
	return {}


## The share of a mount's gifts this creature gives (an elder less).
static func share(e: Dictionary) -> float:
	return float(setting("elder_share")) if str(e.get("stage")) == "elder" else 1.0


static func carry_bonus(d: GameDynasty) -> float:
	var e := mounted(d)
	if e.is_empty():
		return 0.0
	return float(data()["mounts"][str(e["species"])]["carry"]) * share(e)


## Works the heir's carry bonus out again. Called wherever the roster or the heir changes.
static func sync(d: GameDynasty) -> void:
	if d.heir != null:
		d.heir.mount_carry = carry_bonus(d)


## "" when the heir can ride this creature now, else why not.
static func ride_why(d: GameDynasty, id: int) -> String:
	var e := GameRanch.find(d, id)
	if e.is_empty() or d.state != "life":
		return text("not_in_life")
	var why := why_not(e)
	if why != "":
		return why
	if str(setting("tack")) not in d.heir.inventory:
		return text("no_saddle", {"h": d.heir.name})
	return ""


## Gets into the saddle. Returns the line told, or "" when it cannot be done (`ride_why` says why).
static func ride(d: GameDynasty, id: int) -> String:
	if ride_why(d, id) != "":
		return ""
	var e := GameRanch.find(d, id)
	for o in d.roster:
		o.erase("mounted")
	e["mounted"] = true
	sync(d)
	var line := text("ridden", {"h": d.heir.name, "name": str(e["name"]), "species": str(GameCombat.creature_def(str(e["species"])).get("name", e["species"])).to_lower()})
	d._say(line)
	return line


## Climbs down. Returns the line told, or "" when no one was riding.
static func dismount(d: GameDynasty) -> String:
	var e := mounted(d)
	for o in d.roster:
		o.erase("mounted")
	sync(d)
	if e.is_empty():
		return ""
	var line := text("dismounted", {"h": d.heir.name, "name": str(e["name"])})
	d._say(line)
	return line


## The times the usual step takes with the heir mounted: 1 on foot, indoors, upstairs, in a dungeon or before the walk has warmed up.
static func pace(sb: GameSandbox) -> float:
	if sb.space != "world" or sb.storey() > 0 or sb.stride < int(setting("warmup_steps")):
		return 1.0
	var e := mounted(sb.d)
	if e.is_empty():
		return 1.0
	return lerpf(1.0, float(data()["mounts"][str(e["species"])]["pace"]), share(e))


static func validate() -> Array:
	var bad: Array = []
	var dat := data()
	for k in ["settings", "mounts", "text"]:
		if not dat.has(k):
			return ["mount.json: %s is missing" % k]
	var s: Dictionary = dat["settings"]
	for k in ["tack", "stages", "elder_share", "warmup_steps", "gap_seconds"]:
		if not s.has(k):
			return ["mount.json: settings.%s is missing" % k]
	if GameItems.item_def(str(s["tack"])).is_empty():
		bad.append("mount.json: tack '%s' is not an item" % s["tack"])
	for st in s["stages"]:
		if st not in GameRanch.STAGES:
			bad.append("mount.json: stage '%s' is not a stage" % st)
	if float(s["elder_share"]) <= 0.0 or float(s["elder_share"]) > 1.0:
		bad.append("mount.json: elder_share must be above 0 and at most 1")
	if int(s["warmup_steps"]) < 1 or float(s["gap_seconds"]) <= 0.0:
		bad.append("mount.json: warmup_steps must be at least 1 and gap_seconds above 0")
	for sp in dat["mounts"]:
		var m: Dictionary = dat["mounts"][sp]
		if GameCombat.creature_def(str(sp)).is_empty():
			bad.append("mount.json: '%s' is not a creature" % sp)
		if float(m.get("carry", 0.0)) <= 0.0:
			bad.append("mount.json: %s needs a positive carry" % sp)
		if float(m.get("pace", 0.0)) <= 0.0 or float(m.get("pace", 2.0)) >= 1.0:
			bad.append("mount.json: %s needs a pace above 0 and under 1 (a step takes less time)" % sp)
	for k in ["ridden", "dismounted", "no_saddle", "not_a_mount", "too_young", "unhappy", "not_in_life", "ride", "dismount", "riding"]:
		if not dat["text"].has(k):
			bad.append("mount.json: text.%s is missing" % k)
	return bad
