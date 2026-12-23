## The family's traffic in the open world (data/world/traffic.json): what the text game's rules already hold, seen on the ground.
##   the house's trade caravans (GameEstate, `saga.estate.caravans`): where each is now is worked out from the day it set out and the year the
##     rule brings it home, along the roads between its towns (`trips`); clicked it says what it carries and when it is home, and it is on
##     the world map. In a game of traffic_gen GEN on, one the rule will have robbed is found held by bandits on its way home, and driving
##     them off (`help`) keeps its gold (`safe`, read by GameEstate);
##   the roads the house built (GameFrontier, `saga.frontier.roads`): the old roads along the way are paved, their fords bridged (`paved`,
##     `deck_at`), and from GEN on walked quicker (`pace_at`);
##   the season's migrations (GameBeasts.migrations): each crosses its place on the hour of the clock (`herd`), can be watched, and hunted
##     by GameBeasts.hunt's own rule.
## All of it is a pure function of the seed, the saved rules' state and the clock; no die of the dynasty's is drawn (but by the fights it
## starts, as any fight of the map does). Nothing is kept per tile: only what is near the heir is worked out. What is saved is the day a
## caravan set out (`set`) and that it was rescued (`safe`), on the caravan's own record.
## Run: godot --headless --path . -s res://tests/test_game_traffic.gd
class_name GameTraffic
extends RefCounted

const PATH := "res://data/world/traffic.json"
const GEN := 1                       # GameDynasty.traffic_gen of a new game: paved roads are walked quicker, and a caravan can be found beset
const WAGON := "family_caravan"      # the kinds name_at gives a click
const HERD := "herd"
const TOLD_TICKS := 20               # how often (in steps of the open world) the news of a beset caravan is looked for

static var _cache: Dictionary = {}
static var _ways: Dictionary = {}    # "a|b" -> the place ids along the shortest way by road (the text game's links: no seed)
const LANES := {"a": Vector2.ZERO, "b": Vector2.ZERO, "box": Rect2()}   # stands in `paved_in`'s list for the lanes of a settlement near by: no road runs through its empty box
static var _paved: Array = []        # the lines of the built roads, for `_paved_key`
static var _paved_key: Array = []
static var _bands: Array = []        # this season's herds with their lines, for `_bands_key`
static var _bands_key: Array = []
static var _held: Dictionary = {}    # a caravan -> the share of its way home where bandits hold it (`_held_share`)
static var _glyphs: Dictionary = {}
static var _free: Dictionary = {}    # tile -> whether a walker can stand there (the tiles under the herds near the heir only)


static func data() -> Dictionary:
	if _cache.is_empty():
		_cache = GameData.load_json(PATH)
	return _cache


static func text(key: String, vals: Dictionary = {}) -> String:
	return str(data()["text"][key]).format(vals)


static func load_gen(v: Variant) -> int:
	return GameLoad.whole(v, 0, 0, GEN)


static func _place(id: String) -> String:
	return str(GameWorld.place(id).get("name", id))


static func _spot(id: String) -> Vector2:
	var a := GameWorldGen.anchor(id)
	return Vector2(float(a["x"]), float(a["z"]))


## The places on the shortest way by road (the years of the text game's links, those that need nothing opened) from `a` to `b`, both
## counted; [] when there is none.
static func way(a: String, b: String) -> Array:
	if _ways.has(a + "|" + b):
		return _ways[a + "|" + b]
	var dist := {a: 0.0}
	var prev := {}
	var open: Array = [a]
	while not open.is_empty():
		var cur := str(open[0])
		for o in open:
			if float(dist[o]) < float(dist[cur]):
				cur = str(o)
		open.erase(cur)
		if cur == b:
			break
		for l in GameWorld.place(cur).get("links", []):
			var to := str(l["to"])
			var far := float(dist[cur]) + float(l["years"])
			if str(l.get("requires_flag", "")) == "" and far < float(dist.get(to, INF)):
				dist[to] = far
				prev[to] = cur
				if to not in open:
					open.append(to)
	var out: Array = []
	if prev.has(b):
		out = [b]
		while str(out[0]) != a:
			out.push_front(str(prev[out[0]]))
	_ways[a + "|" + b] = out
	return out


# ---------------------------------------------------------------- the house's caravans

static func _caravans(d: GameDynasty) -> Array:
	if not d.saga.has("estate"):
		return []
	var v: Variant = GameEstate.estate(d).get("caravans", [])
	return v if typeof(v) == TYPE_ARRAY else []


## The moment of the world's calendar, in years: the year and what the clock has gathered toward the next span.
static func now(d: GameDynasty) -> float:
	var c := d.clock_carry if is_finite(d.clock_carry) else 0.0
	return d.world.year + clampf(c, 0.0, GameClock.span_years())


## The moment (as `now` counts) the rule brings a caravan home: the first span of the clock at whose end its year has come.
static func home_at(d: GameDynasty, cv: Dictionary) -> float:
	var span := GameClock.span_years()
	return d.world.year + maxf(1.0, ceilf((float(cv["due"]) - d.world.year) / span - 0.000001)) * span


## The tiles a caravan walks in a year at its usual pace.
static func tiles_per_year() -> float:
	return float(data()["caravans"]["tiles_per_hour"]) * 24.0 * GameClock.seconds_per_year() / float(GameDay.setting("day_seconds"))


## Where the house's `i`-th caravan is now: {i, cv, from, to, x, z, dx, phase ("out", "trading", "back", "beset" or "saved"), open (out on
## the road, not inside a town), home (years until it is home)}; {} with no way by road, or when it is not in `within` (tiles; no area = anywhere).
static func trip(d: GameDynasty, i: int, within: Rect2 = Rect2()) -> Dictionary:
	var cv: Dictionary = _caravans(d)[i]
	var ids := way(str(cv["from"]), str(cv["to"]))
	if ids.size() < 2:
		return {}
	var s: Dictionary = data()["caravans"]
	var pts: Array = ids.map(func(id): return _spot(str(id)))
	var whole := 0.0
	for k in range(1, pts.size()):
		whole += (pts[k] as Vector2).distance_to(pts[k - 1])
	var t := now(d)
	var end := home_at(d, cv)
	var begin := minf(t, float(cv["set"]) if cv.has("set") else float(cv["due"]) - float(s["old_years"]))
	var span := maxf(0.0001, end - begin)
	var rate := tiles_per_year()
	var leg := whole / rate
	var reach := whole
	if leg * 2.0 > span * float(s["busy_share"]):   # too little time for the whole way at its usual pace: it hurries, and turns short if it must
		leg = span * float(s["busy_share"]) * 0.5
		reach = minf(whole, leg * rate * float(s["max_pace"]))
	var b: Dictionary = s["beset"]
	var fate := end - t < leg + float(b["hold_years"]) and d.traffic_gen >= GEN and GameEstate.caravan_doomed(d, i, true) and not GameCreative.peaceful(d)   # (asked only when it turns for home, by when it matters)
	var hold := minf(float(b["hold_years"]), (span - leg * 2.0) * float(b["slack_share"])) if fate else 0.0
	var at_share := _held_share(d, cv, pts, reach) if hold >= float(b["least_years"]) else -1.0
	if at_share < 0.0:
		hold = 0.0
	var gone := t - begin
	var left := end - t
	var walked := reach
	var phase := "trading"
	if gone < leg:
		phase = "out"
		walked = reach * gone / leg
	elif left < leg + hold:
		phase = "back"
		var u := leg + hold - left   # since it turned for home
		if hold > 0.0 and u >= at_share * leg:
			if u < at_share * leg + hold:
				phase = "saved" if bool(cv.get("safe", false)) else "beset"
				u = at_share * leg
			else:
				u -= hold
		walked = reach * clampf(1.0 - u / leg, 0.0, 1.0)
	var here := _along(pts, walked)
	if within.has_area() and not within.has_point(here + Vector2(0.5, 0.5)):
		return {}
	var ahead := _along(pts, walked + (0.5 if phase == "out" else -0.5))
	var dx := 0.0 if phase in ["trading", "beset", "saved"] else ahead.x - here.x
	return {"i": i, "cv": cv, "from": str(cv["from"]), "to": str(cv["to"]), "x": here.x + 0.5, "z": here.y + 0.5, "dx": 0 if absf(dx) < 0.01 else (1 if dx > 0.0 else -1),
		"phase": phase, "open": _in_the_open(here, ids), "home": maxf(0.0, left)}


static func _round(p: Vector2, reach: float) -> Rect2:
	return Rect2(p, Vector2.ZERO).grow(reach + 0.01)


static func _along(pts: Array, walked: float) -> Vector2:
	var left := maxf(0.0, walked)
	for k in range(1, pts.size()):
		var n := (pts[k] as Vector2).distance_to(pts[k - 1])
		if left <= n:
			return (pts[k - 1] as Vector2).lerp(pts[k], left / maxf(n, 0.0001))
		left -= n
	return pts.back()


## Whether a point is outside the ground of every town and dungeon along a way (GameRoads' own ground: a town's wall).
static func _in_the_open(p: Vector2, ids: Array) -> bool:
	for id in ids:
		if p.distance_to(_spot(str(id))) < GameRoads._ground(str(id)) + 1.0:
			return false
	return true


## The share of its way home at which bandits hold a caravan: keyed, the first of a few such that is out on open, dry road; -1 for none.
static func _held_share(d: GameDynasty, cv: Dictionary, pts: Array, reach: float) -> float:
	var key := [d.seed_value, d.town_gen, str(cv["from"]), str(cv["to"]), int(cv["due"]), int(cv["gold"]), reach]
	if _held.has(key):
		return _held[key]
	if _held.size() > 200:
		_held = {}
	_held[key] = -1.0
	var b: Dictionary = data()["caravans"]["beset"]
	var r := RandomNumberGenerator.new()
	r.seed = hash([d.seed_value, "traffic", "beset", str(cv["from"]), str(cv["to"]), int(cv["due"]), int(cv["gold"])])
	var ids := way(str(cv["from"]), str(cv["to"]))
	for _n in int(b["tries"]):
		var share := r.randf_range(float(b["between"][0]), float(b["between"][1]))
		var p := _along(pts, reach * (1.0 - share))
		if _in_the_open(p, ids) and GameWorldGen.body_at(d.seed_value, roundi(p.x), roundi(p.y)) == "":
			_held[key] = share
			break
	return _held[key]


## Every caravan of the house's that has a way by road (and is in `within`, with an area): [trip].
static func trips(d: GameDynasty, within: Rect2 = Rect2()) -> Array:
	var out: Array = []
	for i in _caravans(d).size():
		var t := trip(d, i, within)
		if not t.is_empty():
			out.append(t)
	return out


## The house's wagons out on the road in a rectangle of tiles, as the screen draws a caravan (GameCaravans.in_rect's shape, `family` true).
static func wagons_in(d: GameDynasty, rect: Rect2i) -> Array:
	var out: Array = []
	for t in trips(d, Rect2(rect)):
		if bool(t["open"]):
			t["index"] = 1000 + int(t["i"])
			t["family"] = true
			t["still"] = str(t["phase"]) not in ["out", "back"]
			out.append(t)
	return out


## The merchants' caravans and the house's in a rectangle: what the screen draws.
static func all_wagons_in(d: GameDynasty, rect: Rect2i) -> Array:
	var out := GameCaravans.in_rect(d, rect)
	if d.saga.has("estate"):
		out.append_array(wagons_in(d, rect))
	return out


static func wagon_name(d: GameDynasty, t: Dictionary) -> String:
	return text("wagon_beset" if str(t["phase"]) == "beset" else "wagon", {"house": d.dynasty_name})


static func _vals(d: GameDynasty, t: Dictionary) -> Dictionary:
	var days := float(t["home"]) * GameTravelTime.days_per_year()
	return {"heir": d.heir.name if d.heir != null else "", "gold": GameText.num(int(t["cv"]["gold"])), "from": _place(str(t["from"])), "to": _place(str(t["to"])),
		"time": GameTravelTime.words(days), "guard": text("guarded") if bool(t["cv"]["guard"]) else "", "name": wagon_name(d, t)}


## What its drivers say: what it carries, where it goes and when it is home.
static func line_of(d: GameDynasty, t: Dictionary) -> String:
	return text(str(t["phase"]), _vals(d, t))


## Where a caravan is, for the Estate's list.
static func where_line(d: GameDynasty, i: int) -> String:
	var t := trip(d, i)
	if t.is_empty():
		return ""
	var phase := str(t["phase"])
	return text("where_" + ("back" if phase == "saved" else phase), _vals(d, t))


## The marks of the world map: [{x, z, name, tip, beset}].
static func markers(d: GameDynasty) -> Array:
	var out: Array = []
	for t in trips(d):
		var v := _vals(d, t)
		var beset := str(t["phase"]) == "beset"
		v["line"] = text("tip_beset" if beset else ("tip_out" if str(t["phase"]) in ["out", "trading"] else "tip_back"), v)
		out.append({"x": floori(float(t["x"])), "z": floori(float(t["z"])), "name": str(v["name"]), "tip": text("tip", v), "beset": beset})
	return out


static func _nearest_wagon(d: GameDynasty, p: Vector2, reach: float) -> Dictionary:
	var best := {}
	var best_d := reach + 0.001
	for t in trips(d, _round(p, reach)):
		var far := Vector2(float(t["x"]), float(t["z"])).distance_to(p)
		if bool(t["open"]) and far < best_d:
			best_d = far
			best = t
	return best


## The bandits round a beset caravan, the creatures `help` fights.
static func bandits(d: GameDynasty, t: Dictionary) -> Array:
	var b: Dictionary = data()["caravans"]["beset"]
	var cv: Dictionary = t["cv"]
	var n: int = int(b["foes"][0]) + absi(hash([d.seed_value, "traffic", "foes", int(cv["due"]), int(cv["gold"])])) % (int(b["foes"][1]) - int(b["foes"][0]) + 1)
	if bool(cv["guard"]):
		n = maxi(1, n - 1)
	var out: Array = []
	var foe := GameSaga.era_foe(d)
	for k in n:
		var a := TAU * (float(k) + 0.35) / float(n)
		out.append({"id": foe, "creature": foe, "x": float(t["x"]) + cos(a) * float(b["apart"]), "z": float(t["z"]) + sin(a) * float(b["apart"]), "mode": "idle",
			"uid": "beset%d#%d" % [int(t["i"]), k], "site": WAGON})
	return out


## Falls on the bandits round a beset caravan: a fight of the map with them. A win keeps the caravan's gold (`after_fight`).
static func help(sb: GameSandbox, t: Dictionary) -> Dictionary:
	var d := sb.d
	var foes := bandits(d, t)
	var at := Vector2(float(t["x"]), float(t["z"]))
	if d.start_encounter(foes.map(func(f): return str(f["id"]))) == null:
		return {"ok": false, "text": text("fled", _vals(d, t))}
	_on_map(sb, at, foes.map(func(f): return Vector2(float(f["x"]), float(f["z"]))))
	sb.fight_site = {"id": WAGON, "caravan": t["cv"]}
	return {"ok": true, "text": text("beset", _vals(d, t))}


## A fight begun here is one of the map's: its own years, a way out, and the spots its spoils fall on.
static func _on_map(sb: GameSandbox, at: Vector2, spots: Array) -> void:
	sb.d.mark_map_fight()
	var away := sb._escape_tile(at)
	sb.d.sandbox_escape = {"x": away.x, "z": away.y}
	sb.fight_spots = spots
	sb.route = []


## After the fight for a caravan (GameSandbox.after_fight): won, its gold is safe.
static func after_fight(sb: GameSandbox, site: Dictionary) -> void:
	var cv: Dictionary = site["caravan"]
	var won := sb.d.last_result == "victory"
	if won:
		cv["safe"] = true
	sb.log.append({"kind": "site", "text": text("won" if won else "fled", {"to": _place(str(cv["to"]))})})


## The news that a caravan is held, once each (`told` is the sandbox's own list, never saved): "" for none.
static func news(sb: GameSandbox) -> String:
	var d := sb.d
	if d.traffic_gen < GEN or _caravans(d).is_empty():
		return ""
	for t in trips(d):
		var id := hash([str(t["from"]), str(t["to"]), int(t["cv"]["due"]), int(t["cv"]["gold"])])
		if str(t["phase"]) != "beset" or sb.told_beset.has(id):
			continue
		sb.told_beset[id] = true
		var v := _vals(d, t)
		var off := Vector2(float(t["x"]), float(t["z"])) - sb.heir_point()
		v["n"] = GameText.num(int(round(off.length())))
		v["way"] = GameRoads._way(off)
		return text("news", v)
	return ""


# ---------------------------------------------------------------- the roads the house built

## The lines of the roads the house has built: [{a, b (points), box (their rectangle grown)}], each old road along the way between the two
## towns once. [] for a house with none, at the cost of a look.
static func paved(d: GameDynasty) -> Array:
	if not d.saga.has(GameFrontier.KEY):
		return []
	var roads := GameFrontier._part(d, "roads")
	if roads.is_empty():
		return []
	var key := [d.seed_value, d.world_gen, d.world.year, roads.hash()]
	if key == _paved_key:
		return _paved
	_paved_key = key
	_paved = []
	var seen := {}
	for l in GameFrontier.data()["roads"]["links"]:
		if not GameFrontier.road_built(d, str(l["a"]), str(l["b"])):
			continue
		var ids := way(str(l["a"]), str(l["b"]))
		for k in range(1, ids.size()):
			var pair := GameFrontier.road_key(str(ids[k - 1]), str(ids[k]))
			if seen.has(pair):
				continue
			seen[pair] = true
			var a := _spot(str(ids[k - 1]))
			var b := _spot(str(ids[k]))
			_paved.append({"a": a, "b": b, "box": Rect2(a, Vector2.ZERO).expand(b).grow(3.0)})
	return _paved


## A number that changes when what is paved does (0 with nothing built): the views build their chunks again when it moves.
static func paved_rev(d: GameDynasty) -> int:
	var list := paved(d)
	return 0 if list.is_empty() else hash(list)


## Those of the built roads that cross a rectangle of tiles, and LANES where a settlement of the family's lies near (a chunk asks once: with none, nothing more is asked of its tiles).
static func paved_in(d: GameDynasty, rect: Rect2i) -> Array:
	var list := paved(d)
	if list.is_empty():
		return [LANES] if GameTown.own_near(rect) else list
	var mid := Vector2(rect.position) + Vector2(rect.size) * 0.5
	var near := Vector2(rect.size).length() * 0.5 + 3.0
	return list.filter(func(l): return Geometry2D.get_closest_point_to_segment(mid, l["a"], l["b"]).distance_to(mid) <= near) + ([LANES] if GameTown.own_near(rect) else [])


static func _near(list: Array, x: int, z: int, reach: float) -> bool:
	var p := Vector2(float(x), float(z))
	for l in list:
		if (l["box"] as Rect2).has_point(p) and Geometry2D.get_closest_point_to_segment(p, l["a"], l["b"]).distance_to(p) <= reach:
			return true
	return false


## What a built road is on a tile: "paved" on dry land outside every place's ground, "deck" over a ford, "" elsewhere. `list` is `paved(d)`
## or the part of it near the tile.
static func piece_at(d: GameDynasty, list: Array, x: int, z: int) -> String:
	var s: Dictionary = data()["roads"]
	if not _near(list, x, z, maxf(float(s["half_width"]), float(s["deck_half_width"]))) or not GameWorldGen.in_world(x, z):
		return ""
	var body := GameWorldGen.body_at(d.seed_value, x, z)
	if body == "ford":
		return "deck" if _near(list, x, z, float(s["deck_half_width"])) else ""
	if body != "" or not _near(list, x, z, float(s["half_width"])) or GameWorldGen.in_anchor_ground(x, z) or GameTown.street_at(x, z):
		return ""
	return "paved"


## The glyph a tile of a built road is drawn with: "road_deck", "paved_<mask>" by which neighbours are road, or "".
static func glyph_at(d: GameDynasty, list: Array, x: int, z: int) -> String:
	var worn := GameTown.own_lane(x, z)   # a lane of a settlement of the family's
	if worn >= 0:
		return "trail_%d" % worn
	var piece := piece_at(d, list, x, z)
	if piece != "paved":
		return "road_deck" if piece == "deck" else ""
	var m := 0
	var bit := 1
	for o in [Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0)]:
		if piece_at(d, list, x + o.x, z + o.y) != "" or GameTown.street_at(x + o.x, z + o.y):
			m |= bit
		bit *= 2
	return "paved_%d" % m


## Whether a tile is the house's own road or the deck of its bridge.
static func on_paved(d: GameDynasty, x: int, z: int) -> bool:
	var list := paved(d)
	return not list.is_empty() and piece_at(d, list, x, z) != ""


## The times the usual step takes on the house's own road: 1.0 where it has none (and in a game from before traffic_gen GEN).
static func pace_at(d: GameDynasty, x: int, z: int) -> float:
	return float(data()["roads"]["pace"]) if d.traffic_gen >= GEN and on_paved(d, x, z) else 1.0


## Whether an old road of the map (a link of GameRoads) is one of the house's.
static func link_paved(d: GameDynasty, l: Dictionary) -> bool:
	var a := Vector2(float(l["ax"]), float(l["az"]))
	var b := Vector2(float(l["bx"]), float(l["bz"]))
	return paved(d).any(func(p): return (p["a"] == a and p["b"] == b) or (p["a"] == b and p["b"] == a))


## The roads the world map draws: those known (GameRoads.known_links) and the house's own, each with `paved`.
static func map_links(d: GameDynasty) -> Array:
	var known := GameRoads.known_links(d)
	if paved(d).is_empty():
		return known
	var out: Array = []
	for l in GameRoads.links():
		var mine := link_paved(d, l)
		if mine or known.has(l):
			var c: Dictionary = (l as Dictionary).duplicate()
			c["paved"] = mine
			out.append(c)
	return out


## The sixteen glyphs of paving, by which neighbours are road, and the deck: made here as GameRoads makes its trails.
static func glyphs() -> Dictionary:
	if not _glyphs.is_empty():
		return _glyphs
	var out := {"road_deck": data()["roads"]["deck"]}
	var p: Dictionary = data()["roads"]["paving"]
	for m in GameRoads.MASKS:
		var rows: Array = []
		for y in 8:
			var row := ""
			for x in 8:
				var edge := (y == 0 and (m & 1) == 0) or (x == 7 and (m & 2) == 0) or (y == 7 and (m & 4) == 0) or (x == 0 and (m & 8) == 0)
				var course := y / 2
				var joint := y % 2 == 1 and int(GameWorldGen._lat(m, 131, x, y) * 100.0) < 70 or (x + course * 2) % 4 == 3
				row += "k" if edge else ("j" if joint else ("l" if int(GameWorldGen._lat(7, 133, (x + course * 2) / 4, course) * 100.0) < int(p["light_share"]) else "b"))
			rows.append(row)
		out["paved_%d" % m] = {"rows": rows, "palette": {"b": p["body"], "l": p["light"], "j": p["joint"], "k": p["kerb"]}}
	_glyphs = out
	return out


static func glyph_ids() -> Array:
	var out: Array = glyphs().keys()
	out.sort()
	return out


# ---------------------------------------------------------------- the season's herds

## This season's herds that are still about (one hunted is gone until the next): [{i (its place in GameBeasts.migrations), creature, place,
## rare, from, dir, offset}], their lines over the ground worked out when first asked for near the place.
static func bands(d: GameDynasty) -> Array:
	var key := [d.seed_value, d.world_gen, int(floor(d.world.year)), d.world.season_index(), d.era_gen()]
	if key != _bands_key:
		_bands_key = key
		_bands = []
		_free = {}
		var list := GameBeasts.migrations(d)
		for i in list.size():
			var m: Dictionary = list[i]
			var r := RandomNumberGenerator.new()
			r.seed = hash([d.seed_value, "traffic", "herd", str(m["creature"]), str(m["place"]), int(floor(d.world.year)), str(d.world.season()["id"])])
			_bands.append({"i": i, "creature": str(m["creature"]), "place": str(m["place"]), "rare": bool(m["rare"]), "offset": r.randf() * 24.0, "key": r.randi(), "at": _spot(str(m["place"]))})
	return _bands


static func _length() -> float:
	var h: Dictionary = data()["herds"]
	return float(h["tiles_per_hour"]) * float(h["cross_hours"])


## Lays a herd's line over the ground the first time it is wanted: the season's heading turned a little, past the place's middle, the
## driest of a few keyed ones.
static func _lay(d: GameDynasty, b: Dictionary) -> void:
	var h: Dictionary = data()["herds"]
	var head: Array = h["headings"][str(d.world.season()["id"])]
	var r := RandomNumberGenerator.new()
	r.seed = int(b["key"])
	var best := INF
	var flier := bool(GameBehaviour.params(str(b["creature"]))["flier"])
	for _n in int(h["tries"]):
		var dir := Vector2(float(head[0]), float(head[1])).normalized().rotated(deg_to_rad(r.randf_range(-1.0, 1.0) * float(h["slant"])))
		var mid: Vector2 = (b["at"] as Vector2) + dir.orthogonal() * r.randf_range(-1.0, 1.0) * float(h["aside"])
		var from := mid - dir * _length() * 0.5
		var wet := 0.0
		for k in range(0, 0 if flier else int(_length()), 6):
			var p := from + dir * float(k)
			var body := "sea" if not GameWorldGen.in_world(floori(p.x), floori(p.y)) else GameWorldGen.body_at(d.seed_value, floori(p.x), floori(p.y))
			wet += 0.0 if body == "" else (0.2 if body == "ford" else 1.0)
		if wet < best:
			best = wet
			b["from"] = from
			b["dir"] = dir
		if wet == 0.0:
			break
	b["flier"] = flier


## Where a herd's leader is now: {x, z}, or {} while the land is empty between two bands.
static func lead(d: GameDynasty, b: Dictionary) -> Dictionary:
	var h: Dictionary = data()["herds"]
	var t := fposmod(GameCaravans.hours(d) + float(b["offset"]), float(h["cross_hours"]) + float(h["gap_hours"]))
	if t > float(h["cross_hours"]):
		return {}
	if not b.has("from"):
		_lay(d, b)
	var p: Vector2 = (b["from"] as Vector2) + (b["dir"] as Vector2) * t * float(h["tiles_per_hour"])
	return {"x": p.x, "z": p.y}


## The herds' creatures within sight of a point, as the agents the screen draws (GameSandbox.landmark_dwellers): `band` is the herd's
## place in GameBeasts.migrations. A walker keeps to ground it can stand on, a step aside at most; one with none is not seen.
static func herds_near(d: GameDynasty, at: Vector2) -> Array:
	var out: Array = []
	var h: Dictionary = data()["herds"]
	var see := float(h["see_range"])
	var gone: Variant = null
	var ground := {}
	for b in bands(d):
		if (b["at"] as Vector2).distance_to(at) > _length() * 0.5 + float(h["aside"]) + see:
			continue
		var l := lead(d, b)
		if l.is_empty() or Vector2(float(l["x"]), float(l["z"])).distance_to(at) > see + 12.0:
			continue
		if gone == null:
			gone = GameBeasts._hunted(d)
		if str(b["creature"]) in gone:
			continue
		var dir: Vector2 = b["dir"]
		for k in (1 if bool(b["rare"]) else int(h["seen"])):
			var side := 0.0 if k == 0 else (float(absi(hash([int(b["key"]), k])) % 1000) / 500.0 - 1.0) * float(h["spread"])
			var p := Vector2(float(l["x"]), float(l["z"])) - dir * float(k) * float(h["rank"]) * 0.7 + dir.orthogonal() * side
			if p.distance_to(at) > see:
				continue
			if not bool(b["flier"]):
				var ok := false
				for o in [0.0, 1.0, -1.0, 2.0, -2.0]:
					var q: Vector2 = p + dir.orthogonal() * float(o)
					if _stands(d, ground, Vector2i(floori(q.x), floori(q.y))):
						p = q
						ok = true
						break
				if not ok:
					continue
			out.append({"id": str(b["creature"]), "creature": str(b["creature"]), "x": p.x, "z": p.y, "mode": "wander", "uid": "herd%d#%d" % [int(b["i"]), k], "site": HERD, "band": int(b["i"])})
	return out


static func _stands(d: GameDynasty, ground: Dictionary, t: Vector2i) -> bool:
	var hit: Variant = _free.get(t)
	if hit != null:
		return bool(hit)
	if _free.size() > 4000:
		_free = {}
	if ground.is_empty():
		ground.merge(GamePath.world_ground(d))
	var ok: bool = GameWorldGen.in_world(t.x, t.y) and GamePath.passable(ground, Vector3i(t.x, GameBuild.SURFACE, t.y), GamePath.data()["movers"]["walker"])
	_free[t] = ok
	return ok


static func _band(d: GameDynasty, i: int) -> Dictionary:
	for b in bands(d):
		if int(b["i"]) == i:
			return b
	return {}


static func herd_name(d: GameDynasty, b: Dictionary) -> String:
	return text("herd_rare" if bool(b["rare"]) else "herd", {"creature": d._creature_name(str(b["creature"]))})


static func watch(d: GameDynasty, b: Dictionary) -> String:
	if not b.has("dir"):
		_lay(d, b)
	return text("watch_rare" if bool(b["rare"]) else "watch_herd", {"heir": d.heir.name, "creature": d._creature_name(str(b["creature"])).to_lower(), "way": GameRoads._way(b["dir"]),
		"place": _place(str(b["place"])), "season": str(d.world.season()["name"]).to_lower()})


## Hunts a herd the heir stands beside: GameBeasts.hunt, the same fight and the same prize as from the Beasts panel, begun on the map.
static func hunt(sb: GameSandbox, i: int) -> Dictionary:
	var d := sb.d
	var b := _band(d, i)
	if b.is_empty():
		return {"ok": false, "text": text("gone")}
	var here := sb.heir_point()
	var mine := herds_near(d, here).filter(func(a): return int(a["band"]) == i)
	var name := {"heir": d.heir.name, "creature": d._creature_name(str(b["creature"])).to_lower()}
	if mine.is_empty():
		return {"ok": false, "text": text("gone")}
	if not mine.any(func(a): return Vector2(float(a["x"]), float(a["z"])).distance_to(here) <= float(data()["herds"]["reach"])):
		return {"ok": false, "text": text("far", name)}
	var r := GameBeasts.hunt(d, i, true)
	if not bool(r["ok"]):
		return {"ok": false, "text": str(r["message"])}
	_on_map(sb, Vector2(float(mine[0]["x"]), float(mine[0]["z"])), mine.slice(0, 2).map(func(a): return Vector2(float(a["x"]), float(a["z"]))))
	return {"ok": true, "text": text("hunt", name)}


# ---------------------------------------------------------------- as the sandbox meets it

## What the screen draws beside the open world's own creatures: the herds near the heir and the bandits round a beset caravan.
static func agents(sb: GameSandbox) -> Array:
	var d := sb.d
	var out := herds_near(d, sb.heir_point())
	if d.traffic_gen >= GEN and not _caravans(d).is_empty():
		for t in trips(d, _round(sb.heir_point(), float(data()["herds"]["see_range"]))):
			if str(t["phase"]) == "beset":
				out.append_array(bandits(d, t))
	return out


## Offers the house's caravans and the herds near a point to GameSandbox.name_at.
static func consider(sb: GameSandbox, fx: float, fz: float, reach: float, offer: Callable) -> void:
	var d := sb.d
	var p := Vector2(fx, fz)
	for t in trips(d, _round(p, reach + 3.0)):
		if bool(t["open"]) and p.distance_to(Vector2(float(t["x"]), float(t["z"]))) <= reach + 3.0:
			offer.call(WAGON, wagon_name(d, t), float(t["x"]), float(t["z"]), 0.8, str(int(t["i"])))
			if str(t["phase"]) == "beset":
				for f in bandits(d, t):
					offer.call(WAGON, wagon_name(d, t), float(f["x"]), float(f["z"]), 0.3, str(int(t["i"])))
	for a in herds_near(d, p):
		if p.distance_to(Vector2(float(a["x"]), float(a["z"]))) <= reach + 0.5:
			offer.call(HERD, herd_name(d, _band(d, int(a["band"]))), float(a["x"]), float(a["z"]), 0.3, str(int(a["band"])))


## Use beside one of them: the drivers speak (or the heir runs in to help), a herd is watched, and hunted at the second Use. {} for none.
static func use(sb: GameSandbox) -> Dictionary:
	var d := sb.d
	var here := sb.heir_point()
	var t := _nearest_wagon(d, here, float(data()["caravans"]["reach"]))
	if not t.is_empty():
		var said := help(sb, t) if str(t["phase"]) == "beset" else {"ok": true, "text": line_of(d, t)}
		sb.log.append({"kind": "talk", "text": str(said["text"])})
		return said
	var best := -1
	var best_d := float(data()["herds"]["reach"]) + 0.001
	for a in herds_near(d, here):
		var far := Vector2(float(a["x"]), float(a["z"])).distance_to(here)
		if far < best_d:
			best_d = far
			best = int(a["band"])
	if best < 0:
		return {}
	return act(sb, {"kind": HERD, "id": str(best)}, "hunt" if sb.watched_herd == best else "watch")


## Does a choice of the thing menu on one of them: `watch` or `hunt` a herd. {ok, text}.
static func act(sb: GameSandbox, named: Dictionary, action: String) -> Dictionary:
	var i := int(str(named.get("id", "-1")))
	var b := _band(sb.d, i)
	var r := {"ok": false, "text": text("gone")}
	if action == "hunt":
		r = hunt(sb, i)
	elif action == "watch" and not b.is_empty():
		sb.watched_herd = i
		r = {"ok": true, "text": watch(sb.d, b)}
	sb.log.append({"kind": "site", "text": str(r["text"])})
	return r


# ---------------------------------------------------------------- the data

static func validate() -> Array:
	var bad: Array = []
	var dat := data()
	for k in ["caravans", "roads", "herds", "text"]:
		if typeof(dat.get(k)) != TYPE_DICTIONARY:
			return ["traffic.json: %s is missing" % k]
	var want := {"caravans": {"tiles_per_hour": [1, 40], "max_pace": [1, 4], "busy_share": [0.1, 1], "old_years": [1, 5], "reach": [1, 8]},
		"roads": {"half_width": [0.5, 2], "deck_half_width": [0.5, 2], "pace": [0.3, 1]},
		"herds": {"tiles_per_hour": [1, 20], "cross_hours": [1, 48], "gap_hours": [0, 48], "seen": [1, 12], "rank": [0.5, 4], "spread": [0, 4], "see_range": [8, 60], "reach": [1, 10], "aside": [0, 30], "slant": [0, 80], "tries": [1, 12]}}
	for part in want:
		for k in want[part]:
			var v: Variant = dat[part].get(k)
			if typeof(v) not in [TYPE_INT, TYPE_FLOAT] or float(v) < float(want[part][k][0]) or float(v) > float(want[part][k][1]):
				bad.append("traffic.json: %s.%s must be a number from %s to %s" % [part, k, str(want[part][k][0]), str(want[part][k][1])])
	if bad.is_empty() and float(dat["roads"]["pace"]) > GameRoads.setting("pace"):
		bad.append("traffic.json: the house's road must be no slower than a worn trail (roads.json pace)")
	var b: Variant = dat["caravans"].get("beset")
	if typeof(b) != TYPE_DICTIONARY or not ["hold_years", "slack_share", "least_years", "between", "tries", "foes", "apart"].all(func(k): return b.has(k)):
		bad.append("traffic.json: caravans.beset needs hold_years, slack_share, least_years, between, tries, foes and apart")
	elif float(b["between"][0]) <= 0.0 or float(b["between"][1]) >= 1.0 or float(b["between"][0]) > float(b["between"][1]) or int(b["foes"][0]) < 1 or int(b["foes"][1]) < int(b["foes"][0]) \
			or float(b["slack_share"]) > 1.0 or float(b["least_years"]) <= 0.0:
		bad.append("traffic.json: caravans.beset is out of bounds")
	for s in GameData.world["seasons"]:
		var hd: Variant = dat["herds"].get("headings", {}).get(str(s["id"]))
		if typeof(hd) != TYPE_ARRAY or (hd as Array).size() != 2 or (float(hd[0]) == 0.0 and float(hd[1]) == 0.0):
			bad.append("traffic.json: herds.headings.%s needs [x, z]" % s["id"])
	var p: Dictionary = dat["roads"].get("paving", {})
	for k in ["body", "light", "joint", "kerb"]:
		if typeof(p.get(k)) != TYPE_ARRAY or (p[k] as Array).size() != 4:
			bad.append("traffic.json: roads.paving.%s needs [r, g, b, a]" % k)
	var deck: Dictionary = dat["roads"].get("deck", {})
	if (deck.get("rows", []) as Array).size() != 8 or not (deck.get("rows", []) as Array).all(func(row): return str(row).length() == 8):
		bad.append("traffic.json: roads.deck needs 8 rows of 8")
	for k in ["wagon", "wagon_beset", "out", "trading", "back", "saved", "guarded", "beset", "news", "won", "fled", "tip", "tip_out", "tip_back", "tip_beset", "where_out", "where_trading", "where_back",
			"where_beset", "herd", "herd_rare", "watch_herd", "watch_rare", "hunt", "far", "gone"]:
		if str(dat["text"].get(k, "")) == "":
			bad.append("traffic.json: text.%s is missing" % k)
	for l in GameFrontier.data()["roads"]["links"]:
		if way(str(l["a"]), str(l["b"])).size() < 2:
			bad.append("traffic.json: no way by road between %s and %s for the house's road" % [l["a"], l["b"]])
	return bad
