## Elemental surfaces (roadmap item 98; data/combat/surfaces.json). A surface is a GameBattle field with a `surface` id. It is laid by
## an ability that carries `surface` (a Legacy Art, GameArts) or, when an open-world fight starts (GameBattle.variety), under the foes
## on ground that has one (`terrain`). A foe standing in it takes its statuses each turn as on any field (GameBattle._tread), and an
## element striking a foe in it reacts: `react_mult` (pure, also read by the damage preview) and `after_hits` (the words, and a surface
## that turns into another). A fight with no surface draws no die here and multiplies by exactly 1.
class_name GameSurfaces
extends RefCounted

const PATH := "res://data/combat/surfaces.json"

static var _cache: Dictionary = {}


static func data() -> Dictionary:
	if _cache.is_empty():
		_cache = GameData.load_json(PATH)
	return _cache


static func text(key: String, vals: Dictionary = {}) -> String:
	return str(data()["text"][key]).format(vals)


static func surface(id: String) -> Dictionary:
	return data()["surfaces"].get(id, {})


## The surface foe `i` stands in (the newest that covers it), or {}.
static func under(b: GameBattle, i: int) -> Dictionary:
	if b.fields.is_empty():
		return {}
	var p := b.enemy_point(i)
	var found := {}
	for f in b.fields:
		if f.has("surface") and b.turn >= int(f["from"]) - 1 and p.distance_to(Vector2(float(f["x"]), float(f["y"]))) <= float(f["radius"]) + 0.0001:
			found = f
	return found


static func _reaction(surface_id: String, element: String) -> Dictionary:
	if element == "":
		return {}
	return data()["reactions"].get(surface_id, {}).get(element, {})


## How much harder (or softer) an ability lands on foe `i` for the surface under it. Exactly 1.0 with none. Pure.
static func react_mult(b: GameBattle, ab: Dictionary, i: int) -> float:
	var f := under(b, i)
	if f.is_empty():
		return 1.0
	return float(_reaction(str(f["surface"]), str(ab.get("element", ""))).get("mult", 1.0))


## After an ability's blows: tell each reaction once, and turn a surface into another where the reaction says so.
static func after_hits(b: GameBattle, ab: Dictionary, hits: Array) -> void:
	var told := {}
	for h in hits:
		var f := under(b, int(h[0]))
		if f.is_empty() or told.has(f):
			continue
		var r := _reaction(str(f["surface"]), str(ab.get("element", "")))
		if r.is_empty():
			continue
		told[f] = true
		b._say(str(r.get("say", "")))
		if r.has("becomes"):
			_set_surface(f, str(r["becomes"]))


static func _set_surface(f: Dictionary, id: String) -> void:
	var s := surface(id)
	if s.is_empty():
		return
	f["surface"] = id
	f["name"] = str(s["name"]).capitalize()
	f["color"] = str(s["color"])
	f["statuses"] = (s.get("statuses", []) as Array).duplicate(true)


static func _field(b: GameBattle, id: String, at: Vector2, radius: float, source: String, power: float) -> Dictionary:
	var s := surface(id)
	var f := {"name": str(s["name"]).capitalize(), "x": at.x, "y": at.y, "radius": radius, "from": b.turn + 1, "until": b.turn + int(s.get("turns", 2)),
		"statuses": (s.get("statuses", []) as Array).duplicate(true), "source": source, "power": power, "color": str(s["color"]), "end": "", "surface": id}
	b.fields.append(f)
	b.events.append({"type": "field", "name": f["name"], "x": at.x, "y": at.y, "radius": radius})
	return f


## An ability with `surface` has landed: the ground round its target is left that way.
static func lay(b: GameBattle, by: int, ab: Dictionary, target: int, power: float) -> void:
	var id := str(ab.get("surface", ""))
	if surface(id).is_empty():
		return
	var at := b.enemy_point(target) if target >= 0 else b.cast_point(by)
	_field(b, id, at, float(data()["lay_radius"]), GameBattle.ref_of(by), power)
	b._say(text("lays", {"name": str(ab.get("name", "?")), "surface": str(surface(id)["name"])}))


## An open-world fight begins on ground that has a surface: lay it under the foes. Nothing for any other fight.
static func on_start(b: GameBattle) -> void:
	if not b.variety or b.enemies.is_empty():
		return
	var id := ""
	for biome in b.biomes:
		if data()["terrain"].has(str(biome)):
			id = str(data()["terrain"][str(biome)])
			break
	if id == "":
		return
	var c := Vector2.ZERO
	for i in b.enemies.size():
		c += b.enemy_point(i)
	c /= float(b.enemies.size())
	var f := _field(b, id, c, float(data()["terrain_radius"]), "", 1.0)
	f["from"] = b.turn
	f["until"] = b.turn + int(surface(id).get("turns", 2)) + 1
	b._say(text("terrain", {"surface": str(surface(id)["name"])}))


static func validate() -> Array:
	var out: Array = []
	var d := data()
	for k in ["surfaces", "reactions", "terrain", "arts", "text", "lay_radius", "terrain_radius"]:
		if not d.has(k):
			out.append("surfaces.json has no %s" % k)
	if not out.is_empty():
		return out
	var elements: Array = (GameData.combat["elements"]["elements"] as Dictionary).keys()
	for id in d["surfaces"]:
		var s: Dictionary = d["surfaces"][id]
		if int(s.get("turns", 0)) <= 0 or not str(s.get("color", "")).begins_with("#"):
			out.append("surface %s needs turns and a colour" % id)
		for st in s.get("statuses", []):
			if GameCombat.status_def(str(st.get("id", ""))).is_empty():
				out.append("surface %s: unknown status %s" % [id, str(st.get("id"))])
	for id in d["reactions"]:
		if not d["surfaces"].has(id):
			out.append("reaction on unknown surface %s" % id)
			continue
		for el in d["reactions"][id]:
			if el not in elements:
				out.append("reaction %s: unknown element %s" % [id, el])
			var r: Dictionary = d["reactions"][id][el]
			if float(r.get("mult", 0)) <= 0.0 or (r.has("becomes") and not d["surfaces"].has(r["becomes"])) or str(r.get("say", "")) == "":
				out.append("reaction %s/%s needs a mult above 0, words, and a known surface to become" % [id, el])
	for biome in d["terrain"]:
		if not d["surfaces"].has(d["terrain"][biome]):
			out.append("terrain %s: unknown surface" % biome)
	for s in d["arts"]["surfaces"]:
		if str(s) != "" and not d["surfaces"].has(s):
			out.append("arts surface %s is unknown" % str(s))
	return out
