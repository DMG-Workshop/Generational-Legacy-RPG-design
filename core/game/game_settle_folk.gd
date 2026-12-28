## The people of the family's settlements (GameSettle; data/world/settle.json `people`; those of a far town are GameVillagers' own, held or
## not). They are what GameVillagers makes of a home town's houses: a building with `people` and `trips` of its own is
## read by residents, job_of, trip_of and outside in place of the town's tables, so they are drawn, talked to and go in and out like anyone.
## In a settlement the ways are the lanes the site was laid out with, so nothing is searched for. Everything is a hash of who they are: no dice, nothing saved.
class_name GameSettleFolk
extends RefCounted

static func _p() -> Dictionary:
	return GameSettle.data()["people"]


static func _h(s: String) -> int:
	return absi(hash(s))


static func _person(id: String, races: Array) -> Dictionary:
	var colors: Array = GameVillagers.data()["colors"]
	var classes: Array = _p()["classes"]
	var trades: Array = _p()["trades"]
	var trade := str(trades[_h(id + "j") % trades.size()])
	var race := str(races[_h(id + "r") % races.size()])
	var job := {}
	for j in GameVillagers.data()["jobs"]:
		if str(j["id"]) == trade:
			job = {"id": trade, "name": str(j["name"]), "work": str(j["work"])}
	return {"id": id, "class": str(classes[_h(id + "c") % classes.size()]), "race": race, "creature": "", "scale": minf(1.0, GameVillagers.scale_of(race)),
		"color": str(colors[_h(id + "s") % colors.size()]), "service": "", "job": job}


## A day out along a way (points, from the home door): there, to and fro or standing about, and back, as GameVillagers.trip_of has it.
static func _trip(id: String, pts: Array) -> Dictionary:
	var length := 0.0
	for k in range(1, pts.size()):
		length += (pts[k - 1] as Vector2).distance_to(pts[k])
	if length <= 0.0:
		return {}
	var walk := length / float(GameVillagers.data()["walk"]["tiles_per_hour"])
	var leave := float(_p()["leave_from"]) + float(_h(id + "t") % 1000) / 1000.0 * float(_p()["leave_span"])
	var hours := float(_p()["hours_from"]) + float(_h(id + "h") % 1000) / 1000.0 * float(_p()["hours_span"])
	var work := "field" if _h(id + "w") % 3 == 0 else "patrol"
	var home := GameVillagers.round_end(work, length, hours) / float(GameVillagers.data()["walk"]["tiles_per_hour"])   # (from where the round leaves them)
	return {"leave": leave, "back": leave + walk + hours + home, "path": pts, "length": length, "walk": walk, "hours": hours, "work": work}


static func _mid(t: Vector2i) -> Vector2:
	return Vector2(float(t.x) + 0.5, float(t.y) + 0.5)


## Puts people into a settlement's home `b` (lot `l`, the `n`-th of `h`): their race and trade from who they are, their day along their own lane
## to the green and on towards another door.
static func move_in(d: GameDynasty, h: Dictionary, b: Dictionary, l: Array, n: int) -> void:
	var y := GameKingdom._year(d)
	var others: Array = []
	for o in h["site"]["lots"]:
		if o != l and str(o[4]) != "" and int(o[5]) <= y:
			others.append(o)
	for i in 1 + _h("%s:%d" % [b["id"], n]) % int(_p()["most"]):
		var id := "%s:%d" % [b["id"], i]
		b["people"].append(_person(id, _p()["races"]))
		var pts: Array = GameSettle.lane_of(l).map(_mid)
		if not others.is_empty():
			var on: Array = GameSettle.lane_of(others[_h(id + "o") % others.size()])
			on.reverse()
			if (on[0] as Vector2i) == Vector2i(floori((pts.back() as Vector2).x), floori((pts.back() as Vector2).y)):
				for k in range(1, maxi(2, on.size() - _h(id + "e") % 3)):   # (as far as the other door, or a step or two short of it)
					if k < on.size():
						pts.append(_mid(on[k]))
		b["trips"].append(_trip(id, pts))


## Those out of doors within `radius` tiles of (x, z) in the family's settlements, as GameVillagers.walkers_near.
static func walkers_near(d: GameDynasty, x: float, z: float, radius: float, hour: float) -> Array:
	var out: Array = []
	if d.kingdom.is_empty():
		return out
	var here := Vector2(x, z)
	for h in GameKingdom.holdings(d):
		if here.distance_to(Vector2(float(h["x"]), float(h["z"]))) > radius + float(GameTown.setting("max_reach")):
			continue
		var houses: Array = GameTown.buildings(str(h["id"])) if h.has("site") else []
		for b in houses:
			var who: Array = b.get("people", [])
			for i in who.size():
				var o := GameVillagers.outside(d, b, i, hour)
				if o.is_empty() or here.distance_to(Vector2(float(o["x"]), float(o["z"]))) > radius + 2.0:
					continue
				var r: Dictionary = who[i]
				out.append({"id": r["id"], "class": r["class"], "race": r["race"], "color": r["color"], "creature": "", "scale": r["scale"], "x": o["x"], "z": o["z"], "dx": o["dx"],
					"job": str(r["job"]["name"]), "job_id": str(r["job"]["id"]), "place": str(b["place"]), "gate": "", "home": b, "n": i})
	return out


static func validate() -> Array:
	var out: Array = []
	var p := _p()
	var sizes: Dictionary = GameVillagers.data()["sizes"]
	for k in ["races", "classes", "trades"]:
		if typeof(p.get(k)) != TYPE_ARRAY or (p[k] as Array).is_empty():
			out.append("settle.json: people.%s must name at least one" % k)
			return out
	for r in p["races"]:
		if not sizes.has(str(r)):
			out.append("settle.json: people.races: '%s' is no race of villagers.json" % r)
	for c in p["classes"]:
		if str(c) not in GameVillagers.data()["classes"]:
			out.append("settle.json: people.classes: '%s' is no class of villagers.json" % c)
	var jobs: Array = GameVillagers.data()["jobs"].map(func(j): return str(j["id"]))
	for t in p["trades"]:
		if str(t) not in jobs:
			out.append("settle.json: people.trades: '%s' is no job of villagers.json" % t)
	if int(p["most"]) < 1 or int(p["max_nodes"]) < 100 or float(p["leave_from"]) + float(p["leave_span"]) + float(p["hours_from"]) + float(p["hours_span"]) > 21.0:
		out.append("settle.json: people: at least one to a home, max_nodes of 100 or more, and home again before the night is out")
	return out
