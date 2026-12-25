## A town's watch as the open world shows it (GameWatch reckons, this only shows). Two things, both of towns the house holds:
## THE WATCH ITSELF: part of its people stand inside the gates, a pair walks the square, and fires burn by the gates while a host is
## gathering (`walkers`, `fires_in`), drawn by the screen like any villager and festival fire. A town that has fallen has boards over some of
## its doors and smoke over them until the year after (`scars_in`). A settlement of the house's that a host holds looks it: half its doors are
## boarded, the host's fires burn round it and its banners stand by them and by the old stones (`held_ground`).
## ITS GUESTS (GameLeague): the riders an ally has sent stand with it at the gates in their own town's colour, and an ally's envoy waits on the
## square of the town of the house's nearest to theirs, until they are answered.
## THE HOST BEFORE THE GATE: while one waits for its answer and the heir is by that town, it comes down the road to the gate nearest them and
## the watch goes to meet it (GameStandoff, as the home's guards meet a raid in GameHomeGuard). **What is seen is what is reckoned, once**:
## the blows fall by the town's own odds and settle nothing. The event opens over the map when they have met (`ready`), and what is chosen
## there is settled by GameWatch exactly as from the text screen; then they run, break in or leave as it came out (GameDynasty.raid_end).
## Runtime only (GameSandbox.standoff, marked `town`), with no dice of the dynasty's. Costs one look at a dictionary while no town is held.
class_name GameTownGuard
extends RefCounted

const GREEN := 8   # how far from the middle of a town without walls its watch stands

static var _spots: Dictionary = {}   # "town|gates" -> where its watch stands, and the way round its square
static var _held: Dictionary = {}    # a held settlement and what stands there -> `held_ground`


static func rules() -> Dictionary:
	return GameWatch.data()["field"]


# ---------------------------------------------------------------- the watch at its posts

static func _open(t: Vector2i) -> bool:
	return not GameWalls.blocks(t.x, t.y) and not GameTown.blocks(t.x, t.y)


static func _stand(world: Dictionary, t: Vector2i) -> bool:
	return _open(t) and GameHomeGuard._height(world, t) != null


## Where a town's watch stands ({posts: [{at, dir}], round: [tiles in order]}), worked out once.
static func spots(h: Dictionary, d: GameDynasty = null) -> Dictionary:
	var id := str(h["id"])
	var gates := GameWalls.gates(id)
	var own := h.has("site") and d != null
	var key := "%s|%d|%s,%s|%d|%s" % [id, gates.size(), h["x"], h["z"], GameTown.own_mark(id), own]   # (a settlement grows: its watch gives way to a new building)
	if _spots.has(key):
		return _spots[key]
	if _spots.size() > 40:
		_spots.clear()
	var mid := Vector2i(int(h["x"]), int(h["z"]))
	var posts: Array = []
	for deep in [1, 2]:   # behind the gate's own two guards
		for i in 2:
			for g in gates:
				if i < (g["posts"] as Array).size():
					posts.append({"at": (g["posts"][i] as Vector2i) - (g["dir"] as Vector2i) * int(deep), "dir": g["dir"]})
	var world := GamePath.world_ground(d) if own else {}
	if gates.is_empty():
		for i in 8:
			var v := Vector2.from_angle(TAU * float(i * 3 % 8) / 8.0)
			for far in ([GREEN, GREEN + 1, GREEN - 1, GREEN + 2, GREEN - 2, GREEN + 3] if own else [GREEN]):   # (between the lots of a settlement, on ground one can stand on)
				var t := mid + Vector2i((v * float(far)).round())
				if not own or _stand(world, t):
					posts.append({"at": t, "dir": Vector2i(v.round())})
					break
	var r := int(GameWatch.data()["drawn"]["square"]) if not own else 2   # (round the old stones: the green is kept clear of lots)
	var ring: Array = []
	for i in r * 2:
		ring.append(mid + Vector2i(-r + i, -r))
	for i in r * 2:
		ring.append(mid + Vector2i(r, -r + i))
	for i in r * 2:
		ring.append(mid + Vector2i(r - i, r))
	for i in r * 2:
		ring.append(mid + Vector2i(-r, r - i))
	var side: Array = []   # below the square, for one who waits there
	for i in r + 1:
		side.append_array([mid + Vector2i(i, r + 1), mid + Vector2i(-i, r + 1)])
	if own:   # (nor over the granary or the way-house, which are seen and stand on open ground)
		var yard := GameWorksYard.tiles(d, h)
		posts = posts.filter(func(p): return not yard.has(p["at"]))
	_spots[key] = {"wait": side.filter(func(t): return _open(t) and (not own or _stand(world, t))), "posts": posts.filter(func(p): return _open(p["at"]) and (not own or _stand(world, p["at"]))), "round": ring.filter(func(t): return _open(t) and (not own or _stand(world, t)))}
	return _spots[key]


## The people of a town's watch who are drawn, as GameVillagers.walkers_near gives a villager: the first two at a gate, two about the
## square, the rest at the gates.
static func posted(d: GameDynasty, h: Dictionary) -> Array:
	var n := mini(int(GameWatch.of(h)["n"]), int(GameWatch.data()["drawn"]["max"]))
	var out: Array = []
	var allies := GameLeague.riders(d, str(h["id"]))
	if n <= 0 and allies.is_empty():
		return out
	var s := spots(h, d)
	var ring: Array = s["round"]
	var races: Array = GameVillagers.data()["races"].get(GameWalls.banner_of(str(h["id"])), ["human"])
	var g := GameWatch.grade(int(GameWatch.of(h)["grade"]))
	var color := GameWatch.color(d)
	var stood := 0
	for i in n:
		var id := "watch:%s:%d" % [h["id"], i]
		var at := Vector2i.ZERO
		var dx := 1
		if i in [2, 3] and not ring.is_empty():
			var step := int(d.world_seconds / 2.0) - (i - 2) * 2   # a tile in two seconds, one behind the other
			at = ring[posmod(step, ring.size())]
			dx = 1 if (ring[posmod(step + 1, ring.size())] as Vector2i).x >= at.x else -1
		elif stood < (s["posts"] as Array).size():
			at = s["posts"][stood]["at"]
			dx = -1 if (s["posts"][stood]["dir"] as Vector2i).x < 0 else 1
			stood += 1
		else:
			continue
		var race := str(races[absi(hash(id)) % races.size()])
		out.append({"id": id, "class": str(g["class"]), "race": race, "color": color, "creature": "", "scale": GameVillagers.scale_of(race), "x": float(at.x) + 0.5, "z": float(at.y) + 0.5, "dx": dx,
			"job": str(g["name"]), "job_id": "", "place": str(h["id"]), "gate": ""})
	for p in allies:   # behind the watch's own posts, or at them where it has none
		for i in GameLeague._n("ally", "figures"):
			if stood < (s["posts"] as Array).size():
				out.append(_guest(d, h, p, "rider%d" % i, "warrior", GameLeague.text("rider_job"), s["posts"][stood]["at"], (s["posts"][stood]["dir"] as Vector2i).x))
				stood += 1
	return out


## Somebody of another town who stands in a town of the house's (GameLeague), in the colour of their own.
static func _guest(d: GameDynasty, h: Dictionary, p: Dictionary, what: String, cls: String, job: String, at: Vector2i, dir: int) -> Dictionary:
	var id := "%s:%s:%s" % [what, h["id"], p["id"]]
	var races: Array = GameVillagers.data()["races"].get(str(p["arch"]) if str(p["arch"]) != "" else str(p["id"]), ["human"])
	var race := str(races[absi(hash(id)) % races.size()])
	return {"id": id, "class": cls, "race": race, "color": GameLeague.color(d, str(p["id"])), "creature": "", "scale": GameVillagers.scale_of(race), "x": float(at.x) + 0.5, "z": float(at.y) + 0.5,
		"dx": -1 if dir < 0 else 1, "job": job, "job_id": "", "place": str(h["id"]), "gate": ""}


## The envoy who waits for an answer in a town of the house's: [] in any but the one nearest to theirs.
static func envoy(d: GameDynasty, h: Dictionary) -> Array:
	var p := GameLeague.pact(d, GameLeague.waiting(d))
	if p.is_empty() or str(GameLeague.helps(d, p).get("id", "")) != str(h["id"]):
		return []
	var wait: Array = spots(h, d)["wait"]
	return [] if wait.is_empty() else [_guest(d, h, p, "envoy", "monk", GameLeague.text("envoy_job"), wait[0], 1)]


## The watch of every town of the house's near a point, those out to meet a host where the fight has them.
static func walkers(sb: GameSandbox, x: float, z: float, radius: float) -> Array:
	var out: Array = []
	if sb.d.kingdom.is_empty() or sb.space != "world":
		return out
	for h in GameKingdom.holdings(sb.d):
		if not (h.has("watch") or sb.d.kingdom.has("pacts")) or Vector2(float(h["x"]), float(h["z"])).distance_to(Vector2(x, z)) > radius + float(GameWatch.data()["drawn"]["see"]):
			continue
		var who := posted(sb.d, h)
		if str(sb.standoff.get("town", "")) == str(h["id"]) and sb.standoff.has("n"):
			for g in sb.standoff["guards"]:
				for w in who:
					if w["id"] == g["id"]:
						w["x"] = float(g["at"].x) + 0.5
						w["z"] = float(g["at"].y) + 0.5
		out.append_array(who)
		if sb.d.kingdom.has("request"):
			out.append_array(envoy(sb.d, h))
	return out if sb.d.town_alarm.is_empty() else GameTownAlarm.overlay(sb.d, out, x, z, radius, "watch")   # (those out after a creature: GameTownAlarm)


## Where the host that holds a settlement has its fires and its banners ({fires, banners}, tiles): in the open round it, spread evenly, off its
## lots, doorsteps and lanes, and one banner by the old stones. More of both the larger the place. Worked out once for each change of it.
static func held_ground(d: GameDynasty, h: Dictionary) -> Dictionary:
	var id := str(h["id"])
	var key := "%d|%s|%d|%d" % [d.seed_value, id, GameTown.own_mark(id), GameWalls.gates(id).size()]
	if _held.has(key):
		return _held[key]
	if _held.size() > 16:
		_held.clear()
	var s: Dictionary = GameWatch.data()["held"]
	var no := GameWorks.kept_clear(d, h)
	var world := GamePath.world_ground(d)
	var mid := Vector2i(int(h["x"]), int(h["z"]))
	var free := func(t: Vector2i) -> bool: return not no.has(t) and _stand(world, t) and GameTownRing._dry(d, t)
	var homes := GameTown.buildings(id).filter(func(b): return str(b["kind"]) == "house").size()
	var n := clampi(ceili(float(homes) * float(s["fires"])), 2, 6)
	var out := {"fires": [], "banners": []}
	for r in 2:   # the tiles beside the old stones, those below them first
		for t in [Vector2i(2, 2 + r), Vector2i(-2, 2 + r), Vector2i(3 + r, 0), Vector2i(-3 - r, 0), Vector2i(2, -2 - r), Vector2i(-2, -2 - r)]:
			if (out["banners"] as Array).is_empty() and free.call(mid + t):
				out["banners"].append(mid + t)
	for i in n:
		var v := Vector2.from_angle(TAU * (float(i) + 0.25) / float(n))
		for far in range(GREEN - 1, GREEN + 7):
			var t := mid + Vector2i((v * float(far)).round())
			if not free.call(t):
				continue
			out["fires"].append(t)
			for side in [Vector2i(2, 0), Vector2i(-2, 0), Vector2i(1, -1), Vector2i(-1, -1)]:
				if free.call(t + side) and i % 2 == 0:
					out["banners"].append(t + side)
					break
			break
	_held[key] = out
	return out


## The settlements of the house's that a host holds, near `rect`.
static func _held_near(d: GameDynasty, rect: Rect2i) -> Array:
	return [] if d.kingdom.is_empty() else GameKingdom.holdings(d).filter(func(h): return h.has("site") and GameWatch.occupied(h) and rect.grow(24).has_point(Vector2i(int(h["x"]), int(h["z"]))))


## The banners of whoever holds a settlement of the house's: [{x, z, color}].
static func banners_in(d: GameDynasty, rect: Rect2i) -> Array:
	var out: Array = []
	for h in _held_near(d, rect):
		var color := str(GameWatch.data()["held"]["banners"].get(str(GameWatch.of(h)["foe"]), GameWatch.data()["held"]["banners"]["bandits"]))
		for t in held_ground(d, h)["banners"]:
			if rect.has_point(t):
				out.append({"x": t.x, "z": t.y, "color": color})
	return out


## The fires by the gates of the town a host is gathering against, and those of a host that holds a settlement, in the shape of a festival's
## feast fires.
static func fires_in(d: GameDynasty, rect: Rect2i) -> Array:
	var out: Array = []
	for held in _held_near(d, rect):
		for t in held_ground(d, held)["fires"]:
			if rect.has_point(t):
				out.append({"x": t.x, "z": t.y, "lit": true, "place": held["id"], "name": ""})
	if d.kingdom.is_empty() or GameWatch.threat(d).is_empty():
		return out
	var h := GameKingdom.holding(d, str(GameWatch.threat(d)["id"]))
	if h.is_empty():
		return out
	for g in GameWalls.gates(str(h["id"])):
		var post: Vector2i = g["posts"][0]
		var t: Vector2i = post - (g["dir"] as Vector2i) * 4
		if rect.has_point(t) and _open(t):
			out.append({"x": t.x, "z": t.y, "lit": true, "place": h["id"], "name": ""})
	return out


## The buildings with boards over their doors and smoke above them in a town that has fallen: about one in six of its houses, and half of those
## of a settlement while a host holds it.
static func scars_in(d: GameDynasty, rect: Rect2i) -> Array:
	var out: Array = []
	if d.kingdom.is_empty():
		return out
	for h in GameKingdom.holdings(d):
		if not GameWatch.scarred(d, h) and not (h.has("site") and GameWatch.occupied(h)):   # (a settlement has no banner to lose: its doors stay boarded while it is held)
			continue
		var homes: Array = GameTown.buildings(str(h["id"])).filter(func(b): return str(b["kind"]) == "house")
		homes.sort_custom(func(p, q): return hash("scar" + str(p["id"])) < hash("scar" + str(q["id"])))
		var n := homes.size() / 6
		if h.has("site") and GameWatch.occupied(h):
			n = ceili(float(homes.size()) * float(GameWatch.data()["held"]["boards"]))
		for b in homes.slice(0, maxi(2, n)):
			if rect.intersects(Rect2i(int(b["x"]), int(b["z"]), int(b["w"]), int(b["h"]))):
				out.append(b)
	return out


# ---------------------------------------------------------------- the host before the gate

## Whether the heir is by a town of the house's, out of doors.
static func here(sb: GameSandbox, id: String) -> bool:
	var h := GameKingdom.holding(sb.d, id)
	if h.is_empty() or sb.space != "world" or sb.d.state != "life":
		return false
	var r := (GameWalls.radius(id) if not GameWalls.gates(id).is_empty() else float(GREEN)) + float(rules()["reach"])
	return Vector2(float(h["x"]), float(h["z"])).distance_to(Vector2(sb.heir)) <= r


## One tick (GameSandbox.step). True when the ground is this one's: the home's guards have nothing to look to then.
## `afloat`: the heir is aboard the family's boat, so not on the ground.
static func tick(sb: GameSandbox, afloat: bool = false) -> bool:
	if sb.d.kingdom.is_empty() and not sb.standoff.has("town"):
		return false
	var id := GameWatch.waiting(sb.d)
	var s := sb.standoff
	if not s.has("town") and id == "":
		return false
	if not s.has("town"):
		GameHomeGuard.stand_down(sb)   # (whatever was still walking home there)
	var town := str(s.get("town", id))
	if not here(sb, town) or (id != "" and id != town) or afloat:
		sb.standoff = {}
		return true
	if not s.has("town") or (id != "" and s["phase"] == "posts"):
		_begin(sb, id)
		return true
	match str(s["phase"]):
		"none", "scan":
			if id == "":
				sb.standoff = {}
			elif s["phase"] == "scan":
				_scan(sb, s)
			return true
		"posts":
			sb.standoff = {}
			return true
	if id == "" and str(s["phase"]) in ["march", "clash", "ask"]:
		var end: Dictionary = sb.d.raid_end
		_end(sb, "parted" if end.is_empty() else ("held" if bool(end["held"]) else "taken"))
	var out := GameStandoff.step(s, GameWatch.threat_odds(sb.d) if id != "" else 0.5, sb.heir)
	if out == "met" or (out == "ask" and int(s["met"]) == 0):
		_tell(sb, "field_met" if out == "met" else "field_apart")
	return true


## Whether the event asks for its answer over the map: the watch and the host have met, or nobody of the watch is there to meet them.
static func ready(sb: GameSandbox) -> bool:
	return sb.standoff.has("town") and str(sb.standoff["phase"]) in ["ask", "none"] and GameWatch.waiting(sb.d) != ""


## A fight is over (GameSandbox.after_fight). True when it was before a town: the field is empty if the heir won it, else the town was left to
## its watch and it is seen how that went.
static func after_fight(sb: GameSandbox) -> bool:
	if not sb.standoff.has("town"):
		return false
	if str(sb.standoff["phase"]) in ["march", "clash", "ask"] and GameWatch.waiting(sb.d) == "":
		var end: Dictionary = sb.d.raid_end
		_end(sb, "fought" if end.is_empty() or bool(end.get("led", false)) else ("held" if bool(end["held"]) else "taken"))
	return true


static func _end(sb: GameSandbox, how: String) -> void:
	GameStandoff.finish(sb.standoff, how)
	_tell(sb, "field_" + how)


static func _tell(sb: GameSandbox, key: String) -> void:
	var line := GameWatch.text(key, {"who": GameKingdom.sentence(str(sb.standoff["who"])), "town": sb.standoff["name"], "heir": sb.d.heir.name})
	sb.log.append({"kind": "guard", "text": line})
	sb.drop_news.append({"kind": "raid", "text": line})


## Picks the gate nearest the heir and the ground before it: the half of a circle outside the wall, and a few tiles of the street within. A
## town without walls is met at its edge, on the side the heir is on.
static func _begin(sb: GameSandbox, id: String) -> void:
	sb.d.raid_end = {}
	var h := GameKingdom.holding(sb.d, id)
	var mid := Vector2i(int(h["x"]), int(h["z"]))
	var way := Vector2(sb.heir - mid)
	var g := {"centre": mid + Vector2i(((Vector2.RIGHT if way == Vector2.ZERO else way.normalized()) * GREEN).round()), "dir": Vector2i(signi(int(way.x)), 0) if absf(way.x) >= absf(way.y) else Vector2i(0, signi(int(way.y)))}
	if g["dir"] == Vector2i.ZERO:
		g["dir"] = Vector2i(1, 0)
	var best := INF
	for gate in GameWalls.gates(id):
		var far := Vector2((gate["centre"] as Vector2i) - sb.heir).length()
		if far < best:
			best = far
			g = gate
	var base := {"town": id, "name": h["name"], "who": GameWatch.host(sb.d)}
	if int(GameWatch.of(h)["n"]) <= 0 and GameLeague.riders(sb.d, id).is_empty():
		sb.standoff = base.merged({"phase": "none"})
		return
	var centre: Vector2i = g["centre"]
	var dir: Vector2i = g["dir"]
	var r := int(rules()["reach"])
	var tiles: Array = []
	for x in range(-r, r + 1):
		for z in range(-r, r + 1):
			if x * x + z * z <= r * r and x * dir.x + z * dir.y >= -int(rules()["inside"]):
				tiles.append(centre + Vector2i(x, z))
	sb.standoff = base.merged({"phase": "scan", "tiles": tiles, "i": 0, "ground": {}, "links": {}, "home": centre, "dir": dir})


## The next few tiles of that ground: what can be stood on, then the steps between.
static func _scan(sb: GameSandbox, s: Dictionary) -> void:
	var tiles: Array = s["tiles"]
	var n := tiles.size()
	var world := GamePath.world_ground(sb.d)
	for _k in int(rules()["tiles_per_tick"]):
		var i := int(s["i"])
		if i >= n * 2:
			_muster(sb, s)
			return
		if i < n:
			var height: Variant = GameHomeGuard._height(world, tiles[i])
			if height != null:
				s["ground"][tiles[i]] = height
		elif s["ground"].has(tiles[i - n]):
			s["links"][tiles[i - n]] = GameStandoff.links_of(s["ground"], tiles[i - n], GameHomeGuard._climb())
		s["i"] = i + 1


static func _nearest(ground: Dictionary, t: Vector2i, used: Dictionary) -> Vector2i:
	var best := GameWorldGen.NOWHERE
	for g in ground:
		if not used.has(g) and (GameWorldGen.is_nowhere(best) or (g - t).length_squared() < (best - t).length_squared()):
			best = g
	return best


## The ground is known: the watch stands to the inner side of the gate (those posted there go back to their posts after, the others about
## their own rounds), and the host is on the road outside.
static func _muster(sb: GameSandbox, s: Dictionary) -> void:
	var h := GameKingdom.holding(sb.d, str(s["town"]))
	var ground: Dictionary = s["ground"]
	var dir: Vector2i = s["dir"]
	var inner := _nearest(ground, (s["home"] as Vector2i) - dir * 2, {})
	var made := {}
	if not GameWorldGen.is_nowhere(inner):
		var ways := GameStandoff.field(s["links"], inner)   # only where one can walk to from there
		var who: Array = []
		var used := {sb.heir: true}
		var all := posted(sb.d, h)
		for w in all.filter(func(q): return not str(q["id"]).begins_with("watch:")) + all.filter(func(q): return str(q["id"]).begins_with("watch:")):   # (an ally's riders to the front)
			var at := Vector2i(floori(float(w["x"])), floori(float(w["z"])))
			var own := ways.has(at) and not used.has(at)
			if not own:
				at = _nearest(ways, inner, used)
			if GameWorldGen.is_nowhere(at) or who.size() >= int(rules()["guards_max"]):
				continue
			used[at] = true
			who.append({"key": "v%s" % w["id"], "kind": "watch", "id": w["id"], "at": at, "post": at if own else null})
		var t := GameWatch.threat(sb.d)
		var foes := GameWatch.band(sb.d, str(t["foe"]), int(rules()["raiders_max"]))
		if not who.is_empty():
			made = GameStandoff.make({"ground": ground, "links": s["links"], "doors": {}, "home": inner, "guards": who, "foes": foes, "rules": rules(), "side": Vector2(dir).angle(), "roll": [sb.d.seed_value, "town_field", s["town"], int(t["year"])]})
	var base := {"town": s["town"], "name": s["name"], "who": s["who"]}
	if made.is_empty():
		sb.standoff = base.merged({"phase": "none"})
		return
	sb.standoff = made.merged(base)
	_tell(sb, "field_seen")


## Problems with the `field` and `drawn` settings, one line each (GameWatch.validate).
static func errors(dat: Dictionary) -> Array:
	var bad: Array = []
	var f: Dictionary = dat["field"]
	for k in GameHomeGuard.SETTINGS + ["inside"]:
		if not GameLoad.is_num(f.get(k)) or float(f[k]) < 1.0 or float(f[k]) != floorf(float(f[k])):
			bad.append("watch.json: field.%s must be a whole number of 1 or more" % k)
	if bad.is_empty() and (int(f["reach"]) > 24 or int(f["tiles_per_tick"]) > 200 or int(f["guards_max"]) > 12 or int(f["raiders_max"]) > 8):
		bad.append("watch.json: field asks for too much a tick (reach to 24, tiles_per_tick to 200, guards_max to 12, raiders_max to 8)")
	for k in ["max", "see", "square"]:
		if not GameLoad.is_num(dat["drawn"].get(k)) or float(dat["drawn"][k]) < 1.0:
			bad.append("watch.json: drawn.%s must be 1 or more" % k)
	var held: Dictionary = GameLoad.dict(dat.get("held"))
	for k in ["boards", "fires"]:
		if not GameLoad.is_num(held.get(k)) or float(held[k]) <= 0.0 or float(held[k]) > 1.0:
			bad.append("watch.json: held.%s is a share of a settlement's homes, above 0 and to 1" % k)
	for f_id in dat["foes"]:
		var c: Variant = GameLoad.dict(held.get("banners")).get(f_id)
		if typeof(c) != TYPE_STRING or not Color.html_is_valid(str(c)):
			bad.append("watch.json: held.banners needs a colour for '%s'" % f_id)
	for k in ["field_seen", "field_met", "field_apart", "field_held", "field_taken", "field_parted", "field_fought", "raider_about", "raider_over"]:
		if not (dat["text"] as Dictionary).has(k):
			bad.append("watch.json: text.%s is missing" % k)
	return bad
