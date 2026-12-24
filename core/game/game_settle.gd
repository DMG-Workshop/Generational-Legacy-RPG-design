## The kingdom, stage 2: rebuilding a ruin (data/world/settle.json; ui/play/settle_rows.gd, ui/play/settle_art.gd). A ruin of the wilds that
## was searched and cleared can be raised again: the ground is paced out once, on asking (`survey`), a hall goes up on its first lot, homes
## are paid for one by one, and people come by themselves, a few in a year (`on_year`, a part of GameKingdom.PARTS).
## THE STATE is a holding of `GameDynasty.kingdom` like any other, of the kind "settled", with one thing more: `site`, always in the order
## {lots, green, road, came, v}. `lots` is an Array of [x, z, w, h, kind, done, lane]: the kind "" (free), "hall", "house" or a shop's (GameWorks); the year it is
## done in (0 while free); and the lane from its doorstep to the green as a string of N, E, S and W. The ground is never judged again.
## `green` is [x, z], where the lanes meet; `road` 1 with a road near; `came` the last year settlers came. The id is "ruin:x:z", the ruin's
## tile. `homes` is how many homes are lived in: always the first ones built.
## WHAT STANDS THERE is never part of the land: no runtime place is added, so no landmark, tile or tree moves. The buildings, lanes and
## ground are the family's own registries in GameTown and GameSpaces, filled from the state by `sync` (one comparison when nothing
## changed, nothing at all without a kingdom) and let go when another dynasty is founded or loaded (`let_go`).
## The yearly dice are keyed hashes, never the dynasty's. Buildings give nothing back when the place is given up or left.
class_name GameSettle
extends RefCounted

const PATH := "res://data/world/settle.json"
const KIND := "settled"
const RUIN := "ruin"
const DIRS := {"N": Vector2i(0, -1), "E": Vector2i(1, 0), "S": Vector2i(0, 1), "W": Vector2i(-1, 0)}
const LANE_MAX := 120        # the longest lane kept
const SITE_KEYS := ["lots", "green", "road", "came", "v"]

static var surveys := 0      # how often the ground was judged (tests: only on asking)
static var builds := 0       # how often the registries were filled again (tests: only when something changed)
static var _cache: Dictionary = {}
static var _last: Dictionary = {}   # the last survey: {key, found}
static var _rev := 0
static var _sig: Array = []


static func data() -> Dictionary:
	if _cache.is_empty():
		_cache = GameData.load_json(PATH)
	return _cache


static func text(key: String, vals: Dictionary = {}) -> String:
	return GameText.fill(str(data()["text"][key]), vals)


static func _s(key: String) -> int:
	return int(data()["survey"][key])


# ---------------------------------------------------------------- ids

static func id_of(lm: Dictionary) -> String:
	return "ruin:%d:%d" % [int(lm["x"]), int(lm["z"])]


## The tile an id names, GameWorldGen.NOWHERE for one that is no settlement's.
static func tile_of(id: String) -> Vector2i:
	return GameWildsSites.parse_id("lm:" + id.trim_prefix("ruin:")) if is_own(id) else GameWorldGen.NOWHERE


static func is_own(id: String) -> bool:
	return id.begins_with("ruin:")


## Whether a landmark is a ruin the house has raised: nothing lives in it, and it is searched no more.
static func raised(d: GameDynasty, lm: Dictionary) -> bool:
	return not d.kingdom.is_empty() and str(lm.get("kind", "")) == RUIN and GameKingdom.holds(d, id_of(lm))


## The settlements among the house's holdings.
static func all(d: GameDynasty) -> Array:
	return [] if d.kingdom.is_empty() else GameKingdom.holdings(d).filter(func(h): return h.has("site"))


# ---------------------------------------------------------------- where a town can be raised

## Why no town can ever be raised at a landmark, however it stands with the house today ("" when one can). Reads no ground.
static func place_error(d: GameDynasty, lm: Dictionary) -> String:
	if str(lm.get("kind", "")) != RUIN:
		return text("not_ruin")
	var x := float(lm["x"])
	var z := float(lm["z"])
	var edge := float(_s("edge_gap"))
	for a in GameWorldGen.zones_near(x, z, float(_s("town_gap")) + edge):
		if str(a["type"]) == "town" and Vector2(x - float(a["x"]), z - float(a["z"])).length() < maxf(float(_s("town_gap")), float(a["radius"]) + edge):
			return text("near_town", {"town": a.get("name", GameWorld.place(str(a["id"])).get("name", ""))})
	for h in all(d):
		if Vector2(x - float(h["x"]), z - float(h["z"])).length() < float(_s("town_gap")):
			return text("near_town", {"town": h["name"]})
	var b := GameBuild.base()
	if not b.is_empty() and Vector2(x - float(b["x"]), z - float(b["z"])).length() <= GameBuild.claim_radius(d) + float(_s("reach")) + 1.0:
		return text("near_home")
	return ""


## Whether a landmark the heir uses offers the choice at all: a ruin that has been searched, on ground where a town could stand, with
## room among the house's holdings.
static func offers(d: GameDynasty, lm: Dictionary) -> bool:
	return str(lm.get("kind", "")) == RUIN and not GameWildsSites.used_info(d, str(lm["id"])).is_empty() and not raised(d, lm) \
			and GameKingdom.holdings(d).size() < int(GameKingdom.data()["limits"]["holdings"]) and place_error(d, lm) == ""


## What Use does at a ruin the house has raised or could raise: the kingdom's panel, opened for it. {} for any other landmark.
static func use(d: GameDynasty, lm: Dictionary) -> Dictionary:
	if str(lm.get("kind", "")) != RUIN:
		return {}
	if raised(d, lm):
		return {"ok": true, "text": text("raised_use", {"town": GameKingdom.holding(d, id_of(lm))["name"]}), "open": "kingdom", "landmark": lm}
	if not GameWildsSites.available(d, str(lm["id"])) and offers(d, lm):
		return {"ok": true, "text": text("offer", {"heir": d.heir.name}), "open": "kingdom", "landmark": lm}
	return {}


## The line beside such a ruin ("" for any other landmark).
static func hint(d: GameDynasty, lm: Dictionary) -> String:
	if str(lm.get("kind", "")) != RUIN:
		return ""
	if raised(d, lm):
		return text("raised_hint", {"town": GameKingdom.holding(d, id_of(lm))["name"]})
	return text("offer_hint") if not GameWildsSites.available(d, str(lm["id"])) and offers(d, lm) else ""


## The ruin the heir stands at that offers the choice, by its landmark id ("" for none): for the key that opens the kingdom's panel.
static func offer_beside(sb: GameSandbox) -> String:
	if sb.space != "world" or sb.storey() > 0:
		return ""
	var lm := GameWildsSites.near(sb.d, sb.heir.x, sb.heir.y)
	return str(lm["id"]) if not lm.is_empty() and offers(sb.d, lm) else ""


## Why the ground of a ruin cannot be paced out now ("" when it can).
static func site_error(d: GameDynasty, lm: Dictionary) -> String:
	if GameKingdom._busy(d):
		return GameKingdom.text("busy")
	if GameKingdom.young_error(d) != "":
		return GameKingdom.young_error(d)
	if lm.is_empty() or str(lm["kind"]) != RUIN or raised(d, lm):
		return text("not_ruin")
	if GameKingdom.holdings(d).size() >= int(GameKingdom.data()["limits"]["holdings"]):
		return text("full", {"n": GameText.num(GameKingdom.holdings(d).size())})
	if place_error(d, lm) != "":
		return place_error(d, lm)
	if not GameWildsSites.is_found(d, str(lm["id"])) or GameWildsSites.used_info(d, str(lm["id"])).is_empty():
		return text("not_searched", {"heir": d.heir.name})
	return "" if GameWildsFights.cleared(d, str(lm["id"])) else text("foes")


## The fight that clears a ruin the heir goes into on purpose (GameSandbox.begin_landmark_fight): nobody is surprised. {} when it is clear
## already, or when what lives there was fought within the year.
static func fight_plan(d: GameDynasty, lm: Dictionary) -> Dictionary:
	if GameKingdom._busy(d) or GameWildsFights.cleared(d, str(lm["id"])) or raised(d, lm):
		return {}
	var f := GameWildsFights.fought_info(d, str(lm["id"]))
	if not f.is_empty() and d.world.year - float(f["year"]) < float(GameWildsFights.block(lm)["renew_years"]):
		return {}
	var out := GameWildsFights.plan_for(d, lm, "use")
	if out.is_empty():
		return {}
	out["ambush"] = false
	out["text"] = text("drive_text", {"heir": d.heir.name, "foes": GameMessages.text("life", "list_comma").join((out["foes"] as Array).map(func(c): return GameWildsFights._name(str(c))))})
	return out


# ---------------------------------------------------------------- the ground

## The ground round a ruin, judged: {lots: [[x, z, w, h, lane], ...] (the hall's first), green: [x, z], road}. Only natural ground is built
## on: dry, level enough, clear of trees, rock, roads, posts, waygates, cave mouths, trials' sites, other landmarks and anything built. Every
## doorstep has its lane to the green over ground a walker climbs, and no lot cuts off ground that could be reached before. A pure
## function of the world; the last answer is kept. It asks for some 1500 tiles, so it runs only when the player asks for it.
static func survey(d: GameDynasty, lm: Dictionary) -> Dictionary:
	var key := [d.seed_value, d.world_gen, d.far_gen, d.town_gen, str(lm["id"]), GameWorldGen.land_rev()]
	if _last.get("key") == key:
		return _last["found"]
	surveys += 1
	var found := _judge(d, int(lm["x"]), int(lm["z"]), str(lm["id"]))
	_last = {"key": key, "found": found}
	return found


## How many buildings the ground has room for, and whether that is enough: "" or why not.
static func room_error(found: Dictionary) -> String:
	var n: int = (found["lots"] as Array).size()
	return "" if n >= _s("lots_min") else text("no_room", {"n": GameText.num(n), "min": GameText.num(_s("lots_min"))})


## More lots for a settlement whose ground is paced out again (GameWorks: a palisade is staked out): up to `n` of them, up to `further` tiles
## past the first reach, beside what stands or is laid out already. They are free lots like the others. Returns how many were found.
static func more_lots(d: GameDynasty, h: Dictionary, n: int, further: int) -> int:
	surveys += 1
	var found: Array = _judge(d, int(h["x"]), int(h["z"]), "lm:%d:%d" % [h["x"], h["z"]], h["site"], n, further)["lots"]
	for l in found:
		_lots(h).append([l[0], l[1], l[2], l[3], "", 0, l[4]])
	changed()
	return found.size()


## `site` {}: a ruin nobody has built at. Else that settlement's: its lots and lanes are kept clear, its green stays, and `most` more are looked for.
static func _judge(d: GameDynasty, rx: int, rz: int, lm_id: String, site: Dictionary = {}, most_lots: int = 0, further: int = 0) -> Dictionary:
	var reach := _s("reach") + further
	var half := reach + 3
	var n := half * 2 + 1
	var x0 := rx - half
	var z0 := rz - half
	var walk := PackedByteArray()   # a walker can stand there
	var good := PackedByteArray()   # it can be built on
	var high := PackedInt32Array()
	walk.resize(n * n)
	good.resize(n * n)
	high.resize(n * n)
	var no := _reserved(d, Rect2i(x0, z0, n, n), lm_id)
	var ground := GamePath.world_ground(d, null, GameWorldGen.MINE_SITE, false)
	var mover: Dictionary = GamePath.data()["movers"]["walker"]
	for j in n:
		for i in n:
			var x := x0 + i
			var z := z0 + j
			var k := j * n + i
			if not GamePath.passable(ground, Vector3i(x, GamePath.SURFACE, z), mover):
				continue
			walk[k] = 1
			var t := GameWorldGen.tile(d, x, z)
			high[k] = int(t["height"])
			if str(t["body"]) == "" and (t["node"] as Dictionary).is_empty() and maxi(absi(x - rx), absi(z - rz)) <= reach and not no.has(Vector2i(x, z)) \
					and not GameRoads.on_road(d, x, z) and not GameRoads.home_way(d, x, z) and not GameRoads.far_way(x, z) and not GameWorldGen.in_anchor_ground(x, z) \
					and not GameWalls.cleared(x, z) and not waygate_at(d, x, z) and GameBuild.kind_at(d, x, GameBuild.SURFACE, z) == "":
				good[k] = 1
	var out := {"lots": [], "green": [rx, rz + 2], "road": 1 if GameWorldGen.road_distance(float(rx), float(rz)) <= float(_s("road")) else 0}
	# the green: the open tile by the ruin that most of the ground round it can be reached from
	var g := -1
	var comp := PackedByteArray()
	var most := 0
	var old: Array = []   # what is laid out already
	for l in site.get("lots", []):
		var r := Rect2i(int(l[0]) - x0, int(l[1]) - z0, int(l[2]), int(l[3]))
		old.append({"rect": r})
		for y in range(r.position.y, r.end.y):
			for x in range(r.position.x, r.end.x):
				walk[y * n + x] = 0
				good[y * n + x] = 0
		for t in lane_of(l):
			good[(t.y - z0) * n + t.x - x0] = 0
	if not site.is_empty():
		g = (int(site["green"][1]) - z0) * n + int(site["green"][0]) - x0
		comp = _flood(walk, high, n, g)
	for off in [] if not site.is_empty() else [Vector2i(0, 2), Vector2i(2, 0), Vector2i(-2, 0), Vector2i(0, -2), Vector2i(1, 2), Vector2i(-1, 2)]:
		var k: int = (half + (off as Vector2i).y) * n + half + (off as Vector2i).x
		if walk[k] == 0 or no.has(Vector2i(rx, rz) + (off as Vector2i)):
			continue
		var c := _flood(walk, high, n, k)
		if c[n * n] == 1 and int(c.count(1)) > most:   # (it runs on past the ground looked at)
			most = c.count(1)
			comp = c
			g = k
	if g < 0:
		return out
	out["green"] = [x0 + g % n, z0 + g / n]
	var near := _s("green")
	for j in range(half - near + 1, half + near):   # the middle stays open
		for i in range(half - near + 1, half + near):
			good[j * n + i] = 0
	var halls: Array = data()["survey"]["hall_sizes"]
	var sizes: Array = data()["survey"]["home_sizes"]
	var spots := {}   # a size -> where it could stand
	var salt := hash([d.seed_value, lm_id])
	var picked: Array = old.duplicate()
	while picked.size() < (_s("lots_max") if site.is_empty() else old.size() + most_lots):
		var best := {}
		for size in (halls if picked.is_empty() else [sizes[absi(hash([salt, picked.size()])) % sizes.size()]] + sizes):
			if not spots.has(size):
				spots[size] = _spots(good, high, comp, n, g, size, salt)
			best = _best_lot(spots[size], size, picked, walk, high, comp, n, g)
			if not best.is_empty():
				break
		if best.is_empty():
			break
		picked.append(best)
		comp = best["comp"]
		for y in range(int(best["j"]), int(best["j"]) + int(best["h"])):
			for x in range(int(best["i"]), int(best["i"]) + int(best["w"])):
				walk[y * n + x] = 0
	var from := _ways(walk, high, n, g)
	for b in picked.slice(old.size()):
		var lane := ""
		var k: int = b["door"]
		while k != g and from[k] >= 0 and lane.length() < LANE_MAX:
			var to := from[k]
			lane += "E" if to == k + 1 else ("W" if to == k - 1 else ("S" if to == k + n else "N"))
			k = to
		if k == g:
			out["lots"].append([x0 + int(b["i"]), z0 + int(b["j"]), int(b["w"]), int(b["h"]), lane])
	return out


## The tiles of a rectangle that belong to something else: other landmarks and the ruin itself, signposts, cave mouths and mines, trials' sites.
static func _reserved(d: GameDynasty, rect: Rect2i, lm_id: String) -> Dictionary:
	var no := {}
	var mid := rect.get_center()
	for lm in GameWildsSites.within(d, float(mid.x), float(mid.y), float(rect.size.x)):
		var pad := 0 if str(lm["id"]) == lm_id else 2
		for f in GameWildsSites._footprint(str(lm["kind"]), int(lm["x"]), int(lm["z"])):
			_mark(no, Vector2i(int(f[0]), int(f[1])), pad)
	for p in GameRoads.posts_in(d, rect.grow(1)):
		_mark(no, Vector2i(int(p["x"]), int(p["z"])), 1)
	for m in GameDelve.mouths_near(d, mid.x, mid.y, float(rect.size.x)):
		_mark(no, Vector2i(int(m["x"]), int(m["z"])), 3)
	for m in GameDelve.mines(d):
		_mark(no, Vector2i(int(m["x"]), int(m["z"])), 2)
	for t in GameWorldMap.trial_markers(d):
		if rect.grow(4).has_point(Vector2i(int(t["x"]), int(t["z"]))):
			_mark(no, Vector2i(int(t["x"]), int(t["z"])), 4)
	return no


## Whether a waygate stands on a tile: no lot, and nothing of a ring (GameTownRing), goes there.
static func waygate_at(d: GameDynasty, x: int, z: int) -> bool:
	return GameGates.claims(d, x, z)


static func _mark(no: Dictionary, at: Vector2i, pad: int) -> void:
	for dz in range(-pad, pad + 1):
		for dx in range(-pad, pad + 1):
			no[at + Vector2i(dx, dz)] = true


## The tiles reached on foot from `start` (straight steps, no more up or down than a walker climbs): 1 for each, and one more at the end that is
## 1 when the edge of the square is reached.
static func _flood(walk: PackedByteArray, high: PackedInt32Array, n: int, start: int) -> PackedByteArray:
	var out := PackedByteArray()
	out.resize(n * n + 1)
	var climb := int(GamePath.data()["movers"]["walker"]["max_climb"])
	var todo := PackedInt32Array([start])
	out[start] = 1
	var at := 0
	while at < todo.size():
		var k := todo[at]
		at += 1
		var i := k % n
		var j := k / n
		if i == 0 or j == 0 or i == n - 1 or j == n - 1:
			out[n * n] = 1
		for q in [k - 1 if i > 0 else -1, k + 1 if i < n - 1 else -1, k - n if j > 0 else -1, k + n if j < n - 1 else -1]:
			if q >= 0 and walk[q] == 1 and out[q] == 0 and absi(high[q] - high[k]) <= climb:
				out[q] = 1
				todo.append(q)
	return out


## For each tile the next one on the shortest way to `goal` (-1 for none), spread from the goal so that ways join.
static func _ways(walk: PackedByteArray, high: PackedInt32Array, n: int, goal: int) -> PackedInt32Array:
	var out := PackedInt32Array()
	out.resize(n * n)
	out.fill(-1)
	var climb := int(GamePath.data()["movers"]["walker"]["max_climb"])
	var todo := PackedInt32Array([goal])
	out[goal] = goal
	var at := 0
	while at < todo.size():
		var k := todo[at]
		at += 1
		var i := k % n
		var j := k / n
		for q in [k - n if j > 0 else -1, k - 1 if i > 0 else -1, k + 1 if i < n - 1 else -1, k + n if j < n - 1 else -1]:
			if q >= 0 and walk[q] == 1 and out[q] < 0 and absi(high[q] - high[k]) <= climb:
				out[q] = k
				todo.append(q)
	return out


## Every place on the square where a building of `size` could stand, the best first: [[score, i, j, door], ...]. Near the green, level and with
## its doorstep no lower than any tile it stands on is best (a lower one costs steps at the door).
static func _spots(good: PackedByteArray, high: PackedInt32Array, comp: PackedByteArray, n: int, green: int, size: Array, salt: int) -> Array:
	var w := int(size[0])
	var h := int(size[1])
	var sum := PackedInt32Array()   # how many good tiles there are up and left of each corner
	sum.resize((n + 1) * (n + 1))
	for j in n:
		var row := 0
		for i in n:
			row += good[j * n + i]
			sum[(j + 1) * (n + 1) + i + 1] = sum[j * (n + 1) + i + 1] + row
	var gi := green % n
	var gj := green / n
	var tall := _s("height")
	var list: Array = []
	for j in range(1, n - h - 1):
		for i in range(1, n - w - 1):
			if sum[(j + h) * (n + 1) + i + w] - sum[j * (n + 1) + i + w] - sum[(j + h) * (n + 1) + i] + sum[j * (n + 1) + i] != w * h:
				continue
			var di := i + (w - 1) / 2
			var dj := j + h
			var door := dj * n + di
			if comp[door] == 0 or door == green:
				continue
			var lo := high[door]
			var hi := lo
			for y in range(j, j + h):
				var row := high.slice(y * n + i, y * n + i + w)
				row.sort()
				lo = mini(lo, row[0])
				hi = maxi(hi, row[w - 1])
				if hi - lo > tall:
					break
			if hi - lo > tall:
				continue
			list.append([Vector2(di - gi, dj - gj).length() + float(hash(Vector3i(i, j, salt & 0xffff)) & 255) / 255.0 + float(maxi(0, hi - lo - 1)) * 5.0 + float(hi - high[door]) * 3.0, i, j, door])
	list.sort()
	return list


## The first of `spots` still free for a building of `size`: {i, j, w, h, door, comp (the ground still reached)}, {} for none. Never where it
## shuts ground in, or stands within a tile of another.
static func _best_lot(spots: Array, size: Array, picked: Array, walk: PackedByteArray, high: PackedInt32Array, comp: PackedByteArray, n: int, green: int) -> Dictionary:
	for e in spots:
		var r := Rect2i(int(e[1]), int(e[2]), int(size[0]), int(size[1]))
		if comp[int(e[3])] == 0 or picked.any(func(b): return (b["rect"] as Rect2i).grow(1).intersects(r)):
			continue
		var c := _without(walk, high, comp, n, green, r)
		if not c.is_empty() and c[int(e[3])] == 1:
			return {"i": r.position.x, "j": r.position.y, "w": r.size.x, "h": r.size.y, "rect": r, "door": int(e[3]), "comp": c}
	return {}


## The ground still reached with a building on `r`, or nothing when it would shut some of it in. Walked round once: when what can be reached
## beside it is all of one piece, nothing is cut off; only otherwise is the whole square gone over.
static func _without(walk: PackedByteArray, high: PackedInt32Array, comp: PackedByteArray, n: int, green: int, r: Rect2i) -> PackedByteArray:
	var climb := int(GamePath.data()["movers"]["walker"]["max_climb"])
	var ring := PackedInt32Array()
	for x in range(r.position.x - 1, r.end.x + 1):
		ring.append((r.position.y - 1) * n + x)
	for y in range(r.position.y, r.end.y + 1):
		ring.append(y * n + r.end.x)
	for x in range(r.end.x - 1, r.position.x - 2, -1):
		ring.append(r.end.y * n + x)
	for y in range(r.end.y - 1, r.position.y - 1, -1):
		ring.append(y * n + r.position.x - 1)
	var pieces := 0
	for k in ring.size():
		var at := ring[k]
		var before := ring[k - 1]   # (the first's is the last)
		if comp[at] == 1 and (comp[before] == 0 or absi(high[at] - high[before]) > climb):
			pieces += 1
	var out := comp.duplicate()
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			out[y * n + x] = 0
	if pieces <= 1:
		return out
	var w := walk.duplicate()
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			w[y * n + x] = 0
	var c := _flood(w, high, n, green)
	return c if c.slice(0, n * n) == out.slice(0, n * n) else PackedByteArray()


# ---------------------------------------------------------------- raising it

static func hall_gold(d: GameDynasty) -> int:
	var c: Dictionary = data()["hall"]
	return GameKingdom._gold(d, float(c["gold"]) * pow(float(c["step"]), float(GameKingdom.holdings(d).size())))


static func home_gold(d: GameDynasty) -> int:
	return GameKingdom._gold(d, float(data()["home"]["gold"]))


## What the materials of a cost {timber, stone} would be paid with (GameWoods.pay): the stores' own timber, whatever its wood.
static func _pay(d: GameDynasty, c: Dictionary) -> Dictionary:
	return GameWoods.pay(d, {str(data()["timber"]): int(c["timber"]), str(data()["stone"]): int(c["stone"])})


static func materials_error(d: GameDynasty, part: String) -> String:
	return stores_error(d, data()[part])


## Why the family's stores cannot pay {timber, stone} ("" when they can).
static func stores_error(d: GameDynasty, c: Dictionary) -> String:
	var p := _pay(d, c)
	if not bool(p["ok"]):
		var most := 0
		for m in GameWoods.sources(str(data()["timber"])) + [str(data()["timber"])]:
			most = maxi(most, GameCraft.have(d, str(m)))
		return text("timber_short", {"n": GameText.num(int(c["timber"])), "have": GameText.num(most)})
	if GameCraft.have(d, str(data()["stone"])) < int(c["stone"]):
		return text("stone_short", {"n": GameText.num(int(c["stone"])), "have": GameText.num(GameCraft.have(d, str(data()["stone"])))})
	return ""


static func _spend(d: GameDynasty, part: String) -> void:
	spend_stores(d, data()[part])


static func spend_stores(d: GameDynasty, c: Dictionary) -> void:
	var cost: Dictionary = _pay(d, c)["cost"]
	for m in cost:
		GameCraft.add_material(d, str(m), -int(cost[m]))


## A name cleaned as it is kept: one line, no spaces round it, no longer than a holding's name may be.
static func clean_name(s: String) -> String:
	return s.replace("\n", " ").replace("\t", " ").strip_edges().substr(0, int(GameKingdom.data()["limits"]["name"])).strip_edges()


## The `i`-th name suggested for a place at a ruin, from the far towns' table, none that a town of the house or of the home map has.
static func suggest(d: GameDynasty, lm: Dictionary, i: int) -> String:
	var taken := {}
	for h in GameKingdom.holdings(d):
		taken[str(h["name"])] = true
	return GameFarPlaces.name_for(d.seed_value, GameFarPlaces.block_of(int(lm["x"]), int(lm["z"])), "town", 100 + i, "", taken)


static func name_error(d: GameDynasty, name: String) -> String:
	var s := clean_name(name)
	if s == "":
		return text("name_short")
	for t in GameTown.towns():
		if str(GameWorld.place(str(t)).get("name", "")).to_lower() == s.to_lower():
			return text("name_taken", {"town": s})
	for h in GameKingdom.holdings(d):
		if str(h["name"]).to_lower() == s.to_lower():
			return text("name_taken", {"town": s})
	return ""


## Why the hall cannot be raised at a ruin now ("" when it can). `survey` must have been asked for: the ground is not judged here.
static func raise_error(d: GameDynasty, lm: Dictionary, name: String, found: Dictionary) -> String:
	for why in [site_error(d, lm), room_error(found), name_error(d, name), materials_error(d, "hall")]:
		if str(why) != "":
			return str(why)
	return "" if d.heir.gold >= hall_gold(d) else GameKingdom.text("gold_short", {"gold": GameText.num(hall_gold(d))})


## The year a building begun now is done in: about a year away, at the turn of a year.
static func done_year(d: GameDynasty) -> int:
	return int(round(d.world.year)) + 1


## Raises the hall at the ruin the heir stands by, and names the place: it is the house's holding from now on.
static func raise_hall(d: GameDynasty, lm: Dictionary, name: String) -> Dictionary:
	var why := site_error(d, lm)
	if why != "":
		return GameKingdom._no(why)
	var found := survey(d, lm)
	why = raise_error(d, lm, name, found)
	if why != "":
		return GameKingdom._no(why)
	var gold := hall_gold(d)
	_spend(d, "hall")
	d.heir.gold -= gold
	var lots: Array = []
	for l in found["lots"]:
		lots.append([l[0], l[1], l[2], l[3], "hall" if lots.is_empty() else "", done_year(d) if lots.is_empty() else 0, l[4]])
	GameKingdom._put(d, "holdings", GameKingdom.holdings(d) + [{"id": id_of(lm), "kind": KIND, "name": clean_name(name), "x": int(lm["x"]), "z": int(lm["z"]), "arch": "", "since": GameKingdom._year(d), "paid": gold,
		"homes": 0, "order": int(GameKingdom.data()["order"]["start"]), "low": 0, "tax": "fair", "share": 0, "chest": 0, "feast": -1,
		"site": {"lots": lots, "green": (found["green"] as Array).duplicate(), "road": int(found["road"]), "came": -1, "v": 1}}])
	if d.kingdom_gen <= 0:
		d.kingdom_gen = GameKingdom.CURRENT
	changed()
	return GameKingdom._ok(d, text("raised", {"heir": d.heir.name, "town": clean_name(name)}))


# ---------------------------------------------------------------- its homes

static func _lots(h: Dictionary) -> Array:
	return h["site"]["lots"]


static func hall_done(h: Dictionary, year: int) -> bool:
	return int(_lots(h)[0][5]) <= year


## How many homes a settlement has: {built, building, free}.
static func homes(h: Dictionary, year: int) -> Dictionary:
	var out := {"built": 0, "building": 0, "free": 0}
	for l in _lots(h):
		if str(l[4]) == "":
			out["free"] += 1
		elif str(l[4]) == "house":
			out["built" if int(l[5]) <= year else "building"] += 1
	return out


static func tier(n: int) -> Dictionary:
	var out: Dictionary = data()["tiers"][0]
	for t in data()["tiers"]:
		if n >= int(t["homes"]):
			out = t
	return out


## The next size up from `n` homes, {} for the largest.
static func next_tier(n: int) -> Dictionary:
	for t in data()["tiers"]:
		if int(t["homes"]) > n:
			return t
	return {}


## Whether a holding is too small to keep a reeve: a settlement that is not yet a hamlet.
static func no_reeve(h: Dictionary) -> bool:
	return h.has("site") and int(h["homes"]) < int(data()["tiers"][1]["homes"])


static func home_error(d: GameDynasty, id: String) -> String:
	var h := GameKingdom.holding(d, id)
	if GameKingdom._busy(d) or not h.has("site"):
		return GameKingdom.text("busy")
	if GameKingdom.shut_error(d, h) != "":   # (nobody of age, or held by a host: GameWatch)
		return GameKingdom.shut_error(d, h)
	var y := GameKingdom._year(d)
	if not hall_done(h, y):
		return text("home_hall")
	var n := homes(h, y)
	if int(n["free"]) == 0:
		return text("home_full", {"town": h["name"]})
	if int(n["building"]) >= int(data()["home"]["under_way"]):
		return text("home_busy", {"n": GameText.num(int(n["building"]))})
	if materials_error(d, "home") != "":
		return materials_error(d, "home")
	return "" if chest_pays(d, h) or d.heir.gold >= home_gold(d) else GameKingdom.text("gold_short", {"gold": GameText.num(home_gold(d))})


static func chest_pays(d: GameDynasty, h: Dictionary) -> bool:
	return int(h["chest"]) >= home_gold(d)


## Begins a home on the next lot. The place's own chest pays the gold when it can, else the purse; the timber and stone are the family's.
static func build_home(d: GameDynasty, id: String) -> Dictionary:
	var why := home_error(d, id)
	if why != "":
		return GameKingdom._no(why)
	var h := GameKingdom.holding(d, id)
	_spend(d, "home")
	if chest_pays(d, h):
		h["chest"] = int(h["chest"]) - home_gold(d)
	else:
		d.heir.gold -= home_gold(d)
	for l in _lots(h):
		if str(l[4]) == "":
			l[4] = "house"
			l[5] = done_year(d)
			break
	changed()
	return GameKingdom._ok(d, text("home_told", {"town": h["name"]}))


# ---------------------------------------------------------------- the people

## The chance in 100 that settlers come in a year, as what it is made of: [[what, points], ...] (`text` why_<what>).
static func chance_parts(h: Dictionary, by_law: int = 0) -> Array:
	var c: Dictionary = data()["settlers"]
	var out: Array = [["base", int(c["base"])]]
	var tax := int((c["tax"] as Dictionary).get(str(h["tax"]), 0))
	if tax != 0:
		out.append(["low" if tax > 0 else "high", tax])
	if int(h["order"]) > int(c["order_high"]):
		out.append(["order_high", int(c["order_high_add"])])
	elif int(h["order"]) < int(c["order_low"]):
		out.append(["order_low", int(c["order_low_add"])])
	if int(h["site"]["road"]) == 1:
		out.append(["road", int(c["road_add"])])
	if GameWorks.total(h, "settlers") > 0 and int(h["order"]) >= int(c["order_low"]):   # (nobody stays the night in a restless place)
		out.append(["way", GameWorks.total(h, "settlers")])
	if by_law != 0:   # (the law of the realm: GameCrown.settlers)
		out.append(["law", by_law])
	return out


static func chance(h: Dictionary, by_law: int = 0) -> int:
	var n := 0
	for p in chance_parts(h, by_law):
		n += int(p[1])
	return clampi(n, 0, 100)


## One year in a settlement (GameKingdom.on_years, for each whole year): what was being built is finished, people come to an empty home or a
## family leaves an unhappy place. Keyed on the seed, the place and the year.
static func on_year(d: GameDynasty, h: Dictionary, y: int, told: Array) -> void:
	if not h.has("site"):
		return
	var name := str(h["name"])
	var fresh := 0
	for l in _lots(h):
		if int(l[5]) == y and str(l[4]) == "hall":
			told.append(text("hall_done", {"town": name}))
		elif int(l[5]) == y and str(l[4]) == "house":
			fresh += 1
	if fresh > 0:
		told.append(text("home_done" if fresh == 1 else "homes_done", {"town": name, "n": GameText.num(fresh)}))
	changed()
	var was := int(h["homes"])
	var empty := int(homes(h, y)["built"]) - was
	if int(h["order"]) < int(data()["leave_below"]):
		if was > 0 and GameWorks.total(h, "stores") == 0 and d.heir.age - (d.world.year - float(y)) >= float(GameKingdom.ADULT):   # (not in the elders' years: GameKingdom.young_error)
			h["homes"] = was - 1
			told.append(text("left", {"town": name}))
		return
	if empty <= 0 or not hall_done(h, y) or _roll(d, h, y, "settlers") >= chance(h, GameCrown.settlers(d)):
		return
	var n := mini(empty, 1 + _roll(d, h, y, "carts") % int(data()["settlers"]["most"]))
	h["homes"] = was + n
	h["site"]["came"] = y
	told.append(text("came_one" if n == 1 else "came_many", {"town": name, "n": GameText.num(n)}))
	if str(tier(was + n)["name"]) != str(tier(was)["name"]):
		told.append(text("grown", {"town": name, "tier": tier(was + n)["name"]}))


## A number from 0 to 99 for a settlement, a year and a purpose.
static func _roll(d: GameDynasty, h: Dictionary, y: int, what: String) -> int:
	var r := RandomNumberGenerator.new()
	r.seed = hash([d.seed_value, "settle", what, str(h["id"]), y])
	return r.randi_range(0, 99)


# ---------------------------------------------------------------- what stands there

## Something of a settlement changed: `sync` looks again.
static func changed() -> void:
	_rev += 1


## A holding left the house (GameKingdom._leave): a settlement's buildings go with it.
static func on_leave(_d: GameDynasty, _id: String) -> void:
	changed()


## Fills the registries from the state of the dynasty being played: the buildings, lanes and ground of its settlements. One comparison when
## nothing changed since; nothing at all for a house with no kingdom. Returns whether what stands in the world changed.
static func sync(d: GameDynasty) -> bool:
	if d.kingdom.is_empty() and GameTown.own_count() == 0:
		return false
	var sig := [d.get_instance_id(), _rev, floori(d.world.year * 2.0), GameWorks.land_mark()]
	if sig == _sig:
		return false
	_sig = sig
	builds += 1
	var y := GameKingdom._year(d)
	var want := {}
	for h in all(d):
		want[str(h["id"])] = h
	var moved := false
	for id in GameTown.own_places():
		if not want.has(id):
			_take_down(str(id))
			moved = true
	for id in want:
		var h: Dictionary = want[id]
		var list := buildings_of(d, h)
		var mark := hash([list.map(func(b): return [b["id"], b["kind"], b["x"], b["z"], b["dark"], (b["people"] as Array).size()]), h["name"], h["site"]["green"], GameWorks.mark(h, y)])
		if GameTown.own_mark(str(id)) == mark:
			continue
		GameTown.add_own(str(id), list, lane_tiles(h, y), mark)
		GameSpaces.add_own(str(id), str(h["name"]), int(h["x"]), int(h["z"]), int(data()["ground"]), int(h["homes"]) >= int(data()["tiers"][1]["homes"]), GameWorks.doors(h, y))
		GameWorks.raise(d, h)
		GameWorldGen.note_drawn(_region(Vector2i(int(h["x"]), int(h["z"]))))
		moved = true
	_sig[3] = GameWorks.land_mark()   # (a first ring stands now: from here on it is asked for when a road comes near)
	return moved


static func _region(at: Vector2i) -> Rect2i:
	var r := _s("reach") + 9   # (as far as a ring may run)
	return Rect2i(at.x - r, at.y - r, 2 * r + 1, 2 * r + 1)


static func _take_down(id: String) -> void:
	GameTown.remove_own(id)
	GameSpaces.remove_own(id)
	GameWalls.remove_own(id)
	GameWorldGen.note_drawn(_region(tile_of(id)))


## Another dynasty is founded or loaded: nothing of the last one's stands any more.
static func let_go() -> void:
	_sig = []
	_last = {}
	for id in GameTown.own_places():
		_take_down(str(id))


## `sync` for the open world being walked: whoever stood where a building has gone up is set down on its doorstep, and the ways worked out
## before are let go. Called at each tick and on arriving.
static func sync_world(sb: GameSandbox) -> void:
	if not sync(sb.d):
		return
	sb.path_cache["steps"].clear()
	if sb.space == "world" and sb.heir_y == GameBuild.SURFACE:
		var t := clear_of(sb.heir)
		if t != sb.heir:
			sb.heir = t
			sb.route = []
			sb.landed += 1
	for list in [sb.creatures, sb.companions, sb.kept_walkers, sb.dead_walkers]:
		for a in list:
			var at := Vector2i(floori(float(a["x"])), floori(float(a["z"])))
			var to := clear_of(at)
			if to != at:
				a["x"] = float(to.x) + 0.5
				a["z"] = float(to.y) + 0.5
	if not sb.camp.is_empty() and clear_of(Vector2i(int(sb.camp["x"]), int(sb.camp["z"]))) != Vector2i(int(sb.camp["x"]), int(sb.camp["z"])):
		sb.camp = {}


## The tile itself, or, inside a building of a settlement, the doorstep of that building; under its wall, the nearest open tile within.
static func clear_of(t: Vector2i) -> Vector2i:
	return GameTown.at(t.x, t.y)["door"] if GameTown.own_at(t.x, t.y) else GameWalls.step_in(t)


## The buildings of a settlement as GameTown's: a lot being built shows as `scaffold` until half a year before it is done, then as
## `half_built`; `dark` for one nobody lives in (no lit window, no smoke); `people` and `trips` for those who do (GameSettleFolk).
static func buildings_of(d: GameDynasty, h: Dictionary) -> Array:
	var out: Array = []
	var id := str(h["id"])
	var y := GameKingdom._year(d)
	var lived := int(h["homes"]) if not GameWatch.occupied(h) else 0   # (held by a host: dark, and nobody out of doors)
	var i := 0
	for l in _lots(h):
		if str(l[4]) != "":
			var w := int(l[2])
			var b := {"id": "%s/%s%d" % [id, l[4], i], "kind": str(l[4]), "place": id, "x": int(l[0]), "z": int(l[1]), "w": w, "h": int(l[3]), "door": door_of(l),
				"style": absi(hash("%s:%d" % [id, i])) % int(GameTown.setting("styles")), "own": true, "dark": true, "people": [], "trips": []}
			if int(l[5]) > y:
				b["kind"] = "scaffold" if float(l[5]) - d.world.year > 0.5 else "half_built"
			elif str(l[4]) == "hall":
				b["kind"] = "settle_hall"
				b["dark"] = lived == 0
			elif GameWorks.is_shop(str(l[4])):   # (its door leads into the shop: GameWorks.doors)
				b["dark"] = int(h["homes"]) == 0 or GameWatch.occupied(h)
			elif lived > 0:
				lived -= 1
				b["dark"] = false
				GameSettleFolk.move_in(d, h, b, l, i)
			out.append(b)
		i += 1
	return out


static func door_of(l: Array) -> Vector2i:
	return Vector2i(int(l[0]) + (int(l[2]) - 1) / 2, int(l[1]) + int(l[3]))


## The tiles of a lane from a lot's doorstep to the green, both ends in it.
static func lane_of(l: Array) -> Array:
	var at := door_of(l)
	var out: Array = [at]
	for c in str(l[6]):
		at += DIRS[c]
		out.append(at)
	return out


## The tiles the lanes of a settlement's finished buildings run over: worn ground, drawn as a trail (GameTraffic.glyph_at asks as it is drawn).
static func lane_tiles(h: Dictionary, year: int) -> Dictionary:
	var out := {}
	for l in _lots(h):
		if str(l[4]) != "" and int(l[5]) <= year:
			for t in lane_of(l):
				out[t] = true
	return out


# ---------------------------------------------------------------- loading

## The `site` of a saved settlement, checked: {} when it has no hall on ground of its own near its ruin. Every lot is a small rectangle near
## the ruin, clear of it and of the lots before it; anything else is left out.
static func load_site(e: Dictionary) -> Dictionary:
	var at := tile_of(GameLoad.text(e.get("id")))
	var s := GameLoad.dict(e.get("site"))
	if GameWorldGen.is_nowhere(at) or s.is_empty():
		return {}
	var reach := _s("reach") + 4
	var most := int(GameTown.setting("max_size"))
	var lots: Array = []
	var taken: Array = [Rect2i(at.x - 1, at.y - 1, 3, 3)]
	for v in GameLoad.arr(s.get("lots")):
		if typeof(v) != TYPE_ARRAY or v.size() != 7 or lots.size() >= _s("lots_max") + int(GameWorks.data()["ground"]["lots"]) or not v.slice(0, 4).all(GameLoad.is_num):
			continue
		var r := Rect2i(GameLoad.whole(v[0]), GameLoad.whole(v[1]), GameLoad.whole(v[2], 0, 0, most), GameLoad.whole(v[3], 0, 0, most))
		var kind := GameLoad.text(v[4])
		if r.size.x < 3 or r.size.y < 2 or not Rect2i(at.x - reach, at.y - reach, 2 * reach + 1, 2 * reach + 1).encloses(r) or taken.any(func(t): return (t as Rect2i).intersects(r)):
			continue
		if (kind not in ["", "hall", "house"] and (not GameWorks.is_shop(kind) or lots.any(func(l): return l[4] == kind))) or (kind == "hall") != lots.is_empty():
			continue
		taken.append(r)
		lots.append([r.position.x, r.position.y, r.size.x, r.size.y, kind, 0 if kind == "" else GameLoad.whole(v[5], 0, 0), _load_lane(v[6])])
	if lots.is_empty():
		return {}
	var green := [at.x, at.y + 2]
	var g := GameLoad.arr(s.get("green"))
	if g.size() == 2 and g.all(GameLoad.is_num) and absi(GameLoad.whole(g[0]) - at.x) <= 4 and absi(GameLoad.whole(g[1]) - at.y) <= 4:
		green = [GameLoad.whole(g[0]), GameLoad.whole(g[1])]
	for l in lots:   # (a lane that leads nowhere is let go: the doorstep alone is worn)
		if (lane_of(l).back() as Vector2i) != Vector2i(int(green[0]), int(green[1])):
			l[6] = ""
	return {"lots": lots, "green": green, "road": GameLoad.whole(s.get("road"), 0, 0, 1), "came": GameLoad.whole(s.get("came"), -1, -1), "v": 1}


static func _load_lane(v: Variant) -> String:
	var s := GameLoad.text(v)
	if s.length() > LANE_MAX:
		return ""
	for c in s:
		if not DIRS.has(c):
			return ""
	return s


## The most homes a saved settlement can say are lived in.
static func homes_max(site: Dictionary) -> int:
	return (site["lots"] as Array).filter(func(l): return str(l[4]) == "house").size()


static func validate() -> Array:
	var out: Array = []
	var d := data()
	for k in ["survey", "hall", "home", "timber", "stone", "settlers", "tiers", "leave_below", "ground", "smoke_hours", "cart_hours", "people", "far_strollers", "text"]:
		if not d.has(k):
			out.append("settle.json has no %s" % k)
	if not out.is_empty():
		return out
	var s: Dictionary = d["survey"]
	if int(s["lots_min"]) < 2 or int(s["lots_max"]) < int(s["lots_min"]) or int(s["lots_max"]) > 16:
		out.append("settle.json: survey needs lots_min of 2 or more and lots_max from there to 16")
	if int(s["height"]) < 0 or int(s["height"]) > int(GamePath.data()["movers"]["walker"]["max_climb"]):
		out.append("settle.json: survey.height must be what a walker climbs, or less")
	if int(s["reach"]) < 8 or int(s["reach"]) + 4 > int(d["ground"]) + 4:
		out.append("settle.json: survey.reach is at least 8 and no further than the place's ground")
	if int(s["town_gap"]) < 2 * int(d["ground"]) or int(s["green"]) < 2:
		out.append("settle.json: town_gap must keep two grounds apart, and green must keep the ruin's stones clear")
	for z in (s["hall_sizes"] as Array) + (s["home_sizes"] as Array):
		if typeof(z) != TYPE_ARRAY or z.size() != 2 or int(z[0]) < 3 or int(z[1]) < 2 or int(z[0]) > int(GameTown.setting("max_size")) or int(z[1]) > int(GameTown.setting("max_size")):
			out.append("settle.json: a size is [w, h], at least 3 by 2 and at most towns.json's max_size")
	for part in ["hall", "home"]:
		for k in ["gold", "timber", "stone"]:
			if int((d[part] as Dictionary).get(k, 0)) < 1:
				out.append("settle.json: %s.%s must be above 0" % [part, k])
	if float(d["hall"]["step"]) < 1.0 or int(d["home"]["under_way"]) < 1:
		out.append("settle.json: hall.step and home.under_way must be at least 1")
	if not GameWoods.is_timber(str(d["timber"])) or not GameMaterials.has(str(d["stone"])):
		out.append("settle.json: timber must be a wood and stone a material")
	var c: Dictionary = d["settlers"]
	var way := int(GameWorks.def("wayhouse").get("settlers", 0))
	var top := int(c["base"]) + int(c["order_high_add"]) + int(c["road_add"]) + way
	for t in GameKingdom.data()["tax"]:
		if not (c["tax"] as Dictionary).has(str(t["id"])):
			out.append("settle.json: settlers.tax has no '%s'" % t["id"])
		else:
			top = maxi(top, int(c["base"]) + int(c["tax"][str(t["id"])]) + int(c["order_high_add"]) + int(c["road_add"]) + way)
	if int(c["base"]) < 1 or top > 100 or int(c["most"]) < 1 or int(c["most"]) > 4:
		out.append("settle.json: the settlers' chance must start above 0 and never pass 100, and most be 1 to 4")
	if int(c["base"]) + int((c["tax"] as Dictionary).get("high", 0)) + int(c["order_low_add"]) > 0:
		out.append("settle.json: nobody may come to a restless place with a high tax")
	if int(d["leave_below"]) >= int(c["order_low"]) or int(d["leave_below"]) < int(GameKingdom.data()["order"]["low"]):
		out.append("settle.json: leave_below lies from the kingdom's order.low to settlers.order_low, so people are seen to go before the place is lost")
	var tiers: Array = d["tiers"]
	if tiers.size() < 2 or int(tiers[0]["homes"]) != 0 or int(tiers.back()["homes"]) >= int(s["lots_max"]):
		out.append("settle.json: tiers start at 0 homes and the largest must fit the lots")
	for i in range(1, tiers.size()):
		if int(tiers[i]["homes"]) <= int(tiers[i - 1]["homes"]):
			out.append("settle.json: each tier needs more homes than the one before")
	return out
