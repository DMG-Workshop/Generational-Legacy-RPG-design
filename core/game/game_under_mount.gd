## Mounts in the underworld (data/creatures/mount.json: `below`, `waits`, `only_below`, `herds`; the rules of riding are GameMount's). The sure-footed
## ones come down by any way with the heir, and are ridden, trained, lent and loaded there as on the open ground; the rest wait above. A beast of
## the deep that cannot bear daylight (`only_below`) waits below instead, and is no help above (GameMount.mounted leaves it out).
## Beasts to tame below: those among the creatures of the posts (GameUnderLife) whose species has a `tame` row, and the `herds`, which graze in some
## caverns of a land, each at a place of its own (`places`, a hash of the seed; nothing of the plan changes for them) and hunt nobody.
class_name GameUnderMount
extends RefCounted

const Land := preload("res://core/game/game_under_land.gd")

static var _places: Dictionary = {}   # "seed|band" -> [{key, species, land, at}]


static func reset() -> void:
	_places = {}


static func _flag(species: String, key: String) -> bool:
	return GameMount.is_mount(species) and bool(GameMount.data()["mounts"][species].get(key, false))


## Whether a mount of this species goes down into the underworld.
static func comes(species: String) -> bool:
	return _flag(species, "below")


## Whether it can be ridden nowhere else.
static func only_below(species: String) -> bool:
	return _flag(species, "only_below")


## Whether the heir is below: known from the family's record, so that riding, carrying and a loaded save know it without the open world's screen.
static func heir_below(d: GameDynasty) -> bool:
	if d.under.is_empty() or d.heir == null:
		return false
	var at: Dictionary = d.under.get("at", {})
	return not at.is_empty() and int(at["gen"]) == d.gen and str(at["place"]) == str(d.world.location)


## "" when a mount of this kind can be ridden where the heir is, else the line that says why not.
static func ride_why(d: GameDynasty, e: Dictionary) -> String:
	var sp := str(e.get("species", ""))
	if heir_below(d):
		return "" if comes(sp) else GameMount.text("no_ride_below", {"name": str(e.get("name", ""))})
	return GameMount.text("no_ride_above", {"name": str(e.get("name", ""))}) if only_below(sp) else ""


## The saddled mount as the heir goes down: the line for one that comes, waits above, or was waiting below ("" for a heir on foot).
static func going_down(d: GameDynasty) -> String:
	var e := GameMount.saddled(d)
	if e.is_empty():
		return ""
	var sp := str(e["species"])
	var vals := {"name": str(e["name"]), "h": d.heir.name}
	if only_below(sp):
		return GameMount.text("met_below", vals)
	return GameMount.text("comes_below" if comes(sp) else str(GameMount.data()["mounts"][sp]["waits"]), vals)


## And as the heir goes up.
static func going_up(d: GameDynasty) -> String:
	var e := GameMount.saddled(d)
	if e.is_empty() or not comes(str(e["species"])):
		return ""
	return GameMount.text("stays_below" if only_below(str(e["species"])) else "comes_up", {"name": str(e["name"]), "h": d.heir.name})


# ---------------------------------------------------------------- the herds

## Where the herds of a band graze: partway along the cleared line from a cavern's middle to one of its spots, so it is open ground in every world.
static func places(sv: int, band: String) -> Array:
	var id := "%d|%s" % [sv, band]
	if _places.has(id):
		return _places[id]
	if _places.size() > 12:
		_places = {}
	var out: Array = []
	var lay := Land.layout(sv, band)
	for sp in GameMount.data()["herds"]:
		var h: Dictionary = GameMount.data()["herds"][sp]
		if str(h["band"]) != band:
			continue
		var rows: Array = (lay["caverns"] as Array).filter(func(c): return str(c["land"]) in h["lands"] and str(c["settled"]) == "" and not bool(c["lair"]))
		rows.sort_custom(func(a, b): return Land.u([sv, "under_herd", sp, a["i"]]) < Land.u([sv, "under_herd", sp, b["i"]]))
		for c in rows.slice(0, int(h["count"])):
			var own: Array = (lay["spots"] as Array).filter(func(s): return int(s["cavern"]) == int(c["i"]))
			if own.is_empty():
				continue
			var to: Dictionary = own[int(Land.u([sv, "under_herd_at", sp, c["i"]]) * own.size())]
			var at := Vector2i((c["c"] as Vector2).lerp(Vector2(to["at"]) + Vector2(0.5, 0.5), 0.45))
			if not lay["by_at"].has(at):
				out.append({"key": "h_%s_%d" % [str(sp).left(10), int(c["i"])], "species": str(sp), "land": str(c["land"]), "at": at})
	_places[id] = out
	return out


## Brings the herds near the heir (GameUnderLife.refresh; `there`: the keys of the creatures already about).
static func refresh(sb: GameSandbox, there: Dictionary, first: bool) -> void:
	var d := sb.d
	var band := GameUnderworld.band(sb)
	for p in places(d.seed_value, band):
		if there.has(str(p["key"])):
			continue
		var at := Vector2(p["at"]) + Vector2(0.5, 0.5)
		var dist := at.distance_to(sb.heir_point())
		if dist > float(Land.setting("spawn_in")) or (dist < 9.0 and not first) or GameUnderworld.marked(d, "k", band, str(p["key"])) or not GameInterior.passable(sb.interior, p["at"].x, p["at"].y):
			continue
		var a := GameBehaviour.new_agent(sb.next_uid, str(p["species"]), at.x, at.y)
		sb.next_uid += 1
		a["key"] = str(p["key"])
		a["room"] = "floor"
		a["boss"] = false
		a["wild"] = true   # (nobody's prey: the party's guards leave it be)
		a["level"] = GameUnderLife.level_of(Land.land(str(p["land"])), d.heir.level, Land.u([d.seed_value, "under_level", band, p["key"]]))
		sb.denizens.append(a)


# ---------------------------------------------------------------- taming

## The dice of a try at a creature of the underworld: the seed, its place, the years it has it and the try, so coming back changes nothing.
static func tame_dice(sb: GameSandbox, a: Dictionary, tries: int) -> int:
	return hash([sb.d.seed_value, "tame", "under", GameUnderworld.band(sb), str(a["key"]), floori(sb.d.world.year / float(Land.setting("foe_years"))), tries])


## One tamed has left its place.
static func taken(sb: GameSandbox, a: Dictionary) -> void:
	GameUnderworld.mark(sb.d, "k", GameUnderworld.band(sb), str(a["key"]))
	sb.denizens.erase(a)


## The nearest creature within reach that can be tamed, or {}.
static func near(sb: GameSandbox) -> Dictionary:
	var best := {}
	var reach := float(GameMount.setting("tame_reach"))
	for a in sb.denizens:
		if GameMount.tameable(str(a["id"])):
			var dist := Vector2(float(a["x"]), float(a["z"])).distance_to(sb.heir_point())
			if dist <= reach:
				reach = dist
				best = a
	return best


## What Use would do with it, in words ("" with none).
static func hint(sb: GameSandbox) -> String:
	var a := near(sb)
	return "" if a.is_empty() else GameMount.text("hint_tame", {"species": GameMount._species_name(str(a["id"])), "bait": GameMaterials.name_of(str(GameMount.setting("bait"))).to_lower()})


## A beast that can be tamed, or the heir in the saddle, at a point below (GameSandbox.name_at: what a click there names), or {}.
static func name_at(sb: GameSandbox, fx: float, fz: float) -> Dictionary:
	var here := Vector2(fx, fz)
	for a in sb.denizens:
		if GameMount.tameable(str(a["id"])) and Vector2(float(a["x"]), float(a["z"])).distance_to(here) <= float(GameSandbox.setting("name_reach")):
			return {"kind": "beast", "name": str(GameCombat.creature_def(str(a["id"])).get("name", a["id"])), "id": str(a["id"]), "level": int(a["level"]), "con": sb.con(int(a["level"]))}
	if not GameMount.riding(sb).is_empty() and sb.heir_point().distance_to(here) <= 0.6:
		return {"kind": "heir", "name": sb.d.heir.name, "id": "", "below": true}
	return {}


static func validate() -> Array:
	var bad: Array = []
	var dat := GameMount.data()
	for sp in dat["mounts"]:
		var m: Dictionary = dat["mounts"][sp]
		if bool(m.get("below", false)) and bool(m.get("fly", false)):
			bad.append("mount.json: %s flies, and nothing flies below" % sp)
		if not bool(m.get("below", false)) and not dat["text"].has(str(m.get("waits", ""))):
			bad.append("mount.json: %s does not come below and `waits` names no text that says why" % sp)
		if bool(m.get("only_below", false)) and not bool(m.get("below", false)):
			bad.append("mount.json: %s is only for below and must have `below`" % sp)
	if typeof(dat.get("herds")) != TYPE_DICTIONARY:
		return bad + ["mount.json: herds is missing"]
	for sp in dat["herds"]:
		var h: Dictionary = dat["herds"][sp]
		if not GameMount.tameable(str(sp)) or not comes(str(sp)):
			bad.append("mount.json: the herd of %s must be a mount that can be tamed and ridden below" % sp)
		elif bool(GameBehaviour.params(str(sp))["hostile"]):
			bad.append("mount.json: the herd of %s must hunt nobody" % sp)
		if str(h.get("band", "")) not in Land.bands() or int(h.get("count", 0)) < 1 or (h.get("lands", []) as Array).any(func(l): return Land.land(str(l)).is_empty()):
			bad.append("mount.json: the herd of %s needs a band, lands and a count" % sp)
	for k in ["comes_below", "met_below", "stays_below", "comes_up", "no_ride_below", "no_ride_above", "hint_tame"]:
		if not dat["text"].has(k):
			bad.append("mount.json: text.%s is missing" % k)
	return bad
