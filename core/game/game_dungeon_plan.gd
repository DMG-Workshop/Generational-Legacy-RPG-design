## A world's own dungeon floors (the `plans` block of data/world/dungeons.json, the `styles` of each theme in dungeon_themes.json).
## A save made before this (no `delve_gen`) keeps the authored floors of spaces.json; a new game lays every dungeon out from its seed:
## the same rooms (ids, names, roles) at new sizes and places, joined wall to wall, by corridors with turns or on a grid by the
## theme's styles, with loops; a few rooms that hold nothing the dungeon needs may be left out and a few of its `extra_rooms` added;
## a key may lie in another room no deeper behind the locks. Each lock still joins its two rooms and every room keeps its side of
## each lock, so `GameDungeons.solvable` holds (a plan is checked by it before it is kept, else the next attempt, else the authored
## floor). Pure: keyed hashes of (seed, place, attempt), never the dynasty's dice; nothing is saved but `GameDynasty.delve_gen`.
## The plan in use is the one of the world last made or loaded (`use_world`), as GameSpaces' rooms take a space id alone.
## Run: godot --headless --path . -s res://tests/test_game_dungeon_plan.gd
class_name GameDungeonPlan
extends RefCounted

## The layout version a new game writes (`GameDynasty.delve_gen`): 1 lays dungeons and caves out by the seed; 0 is the old way.
const CURRENT := 1
const DIRS := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
const AROUND := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(-1, -1)]
const FAR := 60   # no cell of a plan lies further than this from the way in

static var _seed := 0
static var _gen := 0
static var _deep := 0   # the seed of the world in use whatever its delve_gen: the lower floors (GameDungeonFloors) are laid out in every world
static var _plans: Dictionary = {}   # "seed|place" -> plan


static func cfg() -> Dictionary:
	return GameDungeons.data()["plans"]


## A saved `delve_gen`, checked: a whole number from 0 to CURRENT (a newer one reads as CURRENT); anything else is 0.
static func load_gen(v: Variant) -> int:
	if typeof(v) == TYPE_INT:
		return clampi(v, 0, CURRENT) if v >= 0 else 0
	if typeof(v) == TYPE_FLOAT and is_finite(v) and v == floorf(v) and v >= 0.0:
		return mini(int(v), CURRENT)
	return 0


## Makes a dynasty's world the one whose floors GameSpaces, GameInterior and GameDungeons give.
static func use_world(d: GameDynasty) -> void:
	if d != null:
		use(d.seed_value, d.delve_gen)


static func use(seed_value: int, gen: int) -> void:
	_gen = maxi(0, gen)
	_seed = seed_value if _gen > 0 else 0
	_deep = seed_value


static func active() -> bool:
	return _gen > 0


static func deep_seed() -> int:
	return _deep


static func seed_now() -> int:
	return _seed


static func gen_now() -> int:
	return _gen


## A tag for caches of what depends on the floors in use: "0|0" for the authored ones.
static func context() -> String:
	return "%d|%d" % [_gen, _seed]


## The same for one floor of a dungeon: its first as ever, a lower one, and every one of a far dungeon, by the world's seed too.
static func context_of(space: String) -> String:
	var tag := space.trim_prefix("world/") + "|" + context()
	var place := GameDungeonFloors.base(space).trim_prefix("world/")
	if GameFarDungeons.is_far(place):
		return "%s|%d|%s" % [tag, _deep, GameFarDungeons.tag(place)]
	return tag if GameDungeonFloors.floor_of(space) < 2 else "%s|%d" % [tag, _deep]


## The floor plan a dungeon has in the world in use ({rooms, doors, keys, style}), {} for the authored one.
static func current(place: String) -> Dictionary:
	if _gen <= 0 or not GameDungeons.data()["dungeons"].has(place):
		return {}
	return plan(place, _seed)


## The room a key lies in, in the world in use.
static func key_room(place: String, kspec: Dictionary) -> String:
	var p := current(place)
	return str(p.get("keys", {}).get(str(kspec["id"]), kspec["room"]))


static func forget() -> void:
	_plans = {}


# ---------------------------------------------------------------- making a plan

## The plan of a dungeon for a seed: {rooms: [{id, name, role, rect, entrance?}], doors: [{from, to, at, halls}], keys: {key: room},
## style, attempt} (attempt -1 and style "authored" when no plan fitted). Cached.
static func plan(place: String, seed_value: int) -> Dictionary:
	var ck := "%d|%s" % [seed_value, place]
	if _plans.has(ck):
		return _plans[ck]
	if _plans.size() > 600:
		_plans = {}
	var authored: Dictionary = GameSpaces.data()["rooms"][place]
	var dg: Dictionary = GameDungeons.data()["dungeons"][place]
	var reg := _regions(authored, dg)
	for attempt in int(cfg()["attempts"]):
		var r := RandomNumberGenerator.new()
		r.seed = hash([seed_value, "dungeon_plan", place, attempt])
		var p := _try(place, authored, dg, reg, r)
		if p.is_empty():
			continue
		p["attempt"] = attempt
		_plans[ck] = p
		if _check(place, seed_value, dg):
			return p
		_plans.erase(ck)
	var out: Dictionary = authored.duplicate(true)
	out["keys"] = {}
	for k in dg.get("keys", []):
		out["keys"][str(k["id"])] = str(k["room"])
	out["style"] = "authored"
	out["attempt"] = -1
	_plans[ck] = out
	return out


## Whether the plan cached for (place, seed) lays out whole: every key and person placed, the boss placed, and solvable.
static func _check(place: String, seed_value: int, dg: Dictionary) -> bool:
	var keep_seed := _seed
	var keep_gen := _gen
	_seed = seed_value
	_gen = CURRENT
	var space := "world/" + place
	GameDungeons.forget_layout(place)
	var lay := GameDungeons.layout(space)
	var keys := 0
	for c in lay["containers"]:
		if c.has("key"):
			keys += 1
	var ok: bool = keys == (dg.get("keys", []) as Array).size() and (lay["people"] as Array).size() == (dg.get("people", []) as Array).size()
	var has_lair := false
	for rm in GameSpaces.rooms(space):
		has_lair = has_lair or str(rm.get("role", "")) == "boss_lair"
	ok = ok and (not has_lair or not (lay["boss"] as Dictionary).is_empty())
	ok = ok and GameDungeons.solvable(space)
	if not ok:
		GameDungeons.forget_layout(place)
	_seed = keep_seed
	_gen = keep_gen
	return ok


## Each authored room's side of the locks: {regions: {room: [lock ids it lies behind]}, inner: {lock: room}, outer: {lock: room}}.
static func _regions(authored: Dictionary, dg: Dictionary) -> Dictionary:
	var lock_of := {}
	for lk in dg.get("locks", []):
		var a := str(lk["door"][0])
		var b := str(lk["door"][1])
		lock_of[a + "|" + b] = str(lk["id"])
		lock_of[b + "|" + a] = str(lk["id"])
	var ent := ""
	for rm in authored["rooms"]:
		if rm.get("entrance", false) == true:
			ent = str(rm["id"])
	var regions := {ent: []}
	var inner := {}
	var outer := {}
	var queue: Array = [ent]
	while not queue.is_empty():
		var cur: String = queue.pop_front()
		for dr in authored["doors"]:
			var other := ""
			if str(dr["from"]) == cur:
				other = str(dr["to"])
			elif str(dr["to"]) == cur:
				other = str(dr["from"])
			if other == "" or regions.has(other):
				continue
			var locks: Array = (regions[cur] as Array).duplicate()
			var lid := str(lock_of.get(cur + "|" + other, ""))
			if lid != "":
				locks.append(lid)
				inner[lid] = other
				outer[lid] = cur
			regions[other] = locks
			queue.append(other)
	return {"regions": regions, "inner": inner, "outer": outer}


static func _rkey(locks: Array) -> String:
	return ",".join(locks)


static func _subset(a: Array, b: Array) -> bool:
	for x in a:
		if x not in b:
			return false
	return true


static func _style(place: String, r: RandomNumberGenerator) -> String:
	var weights: Dictionary = GameDungeonArt.theme(place).get("styles", {})
	var total := 0.0
	for s in weights:
		total += float(weights[s])
	var roll := r.randf() * total
	for s in weights:
		roll -= float(weights[s])
		if roll < 0.0:
			return str(s)
	return str(cfg()["styles"].keys()[0]) if weights.is_empty() else str(weights.keys().back())


## One try at a floor of these rooms (spaces.json's shape, one with `entrance`) with no locks, keys or people, in the dungeon's style: a lower
## floor's (GameDungeonFloors). {} when it did not fit.
static func lay(place: String, rooms: Array, r: RandomNumberGenerator) -> Dictionary:
	var regions := {}
	for rm in rooms:
		regions[str(rm["id"])] = []
	return _try(place, {"rooms": rooms, "doors": []}, {}, {"regions": regions, "inner": {}, "outer": {}}, r)


static func _try(place: String, authored: Dictionary, dg: Dictionary, reg: Dictionary, r: RandomNumberGenerator) -> Dictionary:
	var c := cfg()
	var style := _style(place, r)
	var st: Dictionary = c["styles"][style]
	var regions: Dictionary = reg["regions"]
	var inner: Dictionary = reg["inner"]
	# the rooms: the authored ones (some left out), the extra ones added
	var rooms: Array = []
	var keep := {}
	for k in dg.get("keys", []):
		keep[str(k["room"])] = true
	for p in dg.get("people", []):
		keep[str(p["room"])] = true
	for lid in inner:
		keep[str(inner[lid])] = true
		keep[str(reg["outer"][lid])] = true
	var unique_roles := {}
	for u in GameDungeonLoot.data()["dungeons"].get(place, {}).get("uniques", []):
		unique_roles[str(u["role"])] = true
	var droppable: Array = []
	for rm in authored["rooms"]:
		var rid := str(rm["id"])
		var role := str(rm.get("role", ""))
		if not keep.has(rid) and rm.get("entrance", false) != true and role != "boss_lair" and not unique_roles.has(role) and regions.has(rid):
			droppable.append(rid)
	var drop := {}
	var n_drop := mini(r.randi_range(int(c["drop"][0]), int(c["drop"][1])), maxi(0, (authored["rooms"] as Array).size() - int(c["min_rooms"])))
	for i in mini(n_drop, droppable.size()):
		var pick: String = droppable[r.randi() % droppable.size()]
		droppable.erase(pick)
		drop[pick] = true
	for rm in authored["rooms"]:
		if drop.has(str(rm["id"])) or not regions.has(str(rm["id"])):
			continue
		var row := {"id": str(rm["id"]), "name": str(rm["name"]), "role": str(rm.get("role", "")), "w": int(rm["rect"][2]), "h": int(rm["rect"][3]), "region": regions[str(rm["id"])]}
		if rm.get("entrance", false) == true:
			row["entrance"] = true
		rooms.append(row)
	var region_keys: Array = []
	for rm in rooms:
		if _rkey(rm["region"]) not in region_keys:
			region_keys.append(_rkey(rm["region"]))
	var extras: Array = (dg.get("extra_rooms", []) as Array).duplicate()
	var n_extra := mini(r.randi_range(int(c["extra"][0]), int(c["extra"][1])), int(c["max_rooms"]) - rooms.size())
	for i in mini(n_extra, extras.size()):
		var e: Dictionary = extras[r.randi() % extras.size()]
		extras.erase(e)
		var home_region: Array = []
		var want: String = region_keys[r.randi() % region_keys.size()]
		for rm in rooms:
			if _rkey(rm["region"]) == want:
				home_region = rm["region"]
				break
		rooms.append({"id": str(e["id"]), "name": str(e["name"]), "role": str(e["role"]), "w": int(e["size"][0]), "h": int(e["size"][1]), "region": home_region, "extra": true})
	# the keys: each in a room no deeper behind the locks than its own, never the hall or the lair
	var keys := {}
	for k in dg.get("keys", []):
		var own: Array = regions.get(str(k["room"]), [])
		var cands: Array = []
		for rm in rooms:
			if rm["role"] in ["entrance_hall", "boss_lair"]:
				continue
			if _subset(rm["region"], own):
				cands.append(str(rm["id"]))
		keys[str(k["id"])] = str(cands[r.randi() % cands.size()]) if not cands.is_empty() else str(k["room"])
	# the order: the way in first, then each region (fewest locks first) from its locked door, its boss last
	var order: Array = []
	var by_region := {}
	for rm in rooms:
		var rk := _rkey(rm["region"])
		if not by_region.has(rk):
			by_region[rk] = []
		by_region[rk].append(rm)
	var rks: Array = by_region.keys()
	rks.sort_custom(func(a, b): return (0 if a == "" else str(a).split(",").size()) < (0 if b == "" else str(b).split(",").size()))
	for rk in rks:
		var list: Array = by_region[rk]
		var head: Array = []
		var rest: Array = []
		var last: Array = []
		for rm in list:
			if rm.has("entrance") or _is_head(rm, inner):
				head.append(rm)
			elif rm["role"] == "boss_lair":
				last.append(rm)
			else:
				rest.append(rm)
		_shuffle(rest, r)
		order.append_array(head + rest + last)
	# laying them out
	var occ := {}      # Vector2i -> owner (room id, or "~n" for a corridor)
	var rects := {}    # room id -> Rect2i
	var depth := {}
	var doors: Array = []
	var fixed_n := r.randi_range(int(st["corridor"][0]), int(st["corridor"][1]))
	var placed: Array = []
	for rm in order:
		var rid := str(rm["id"])
		if rm.has("entrance"):
			var sz := _size(rm, st, r, c)
			var ox := r.randi_range(1, maxi(1, sz.x - 2))
			var rect := Rect2i(-ox, -(sz.y - 1), sz.x, sz.y)
			_take_rect(occ, rect, rid)
			rects[rid] = rect
			depth[rid] = 0
			placed.append(rm)
			continue
		var parents: Array = []
		if _is_head(rm, inner):
			for lid in inner:
				if str(inner[lid]) == rid:
					parents.append(str(reg["outer"][lid]))
		else:
			for p in placed:
				if _rkey(p["region"]) == _rkey(rm["region"]):
					parents.append(str(p["id"]))
			if rm["role"] == "boss_lair":
				parents.sort_custom(func(a, b): return int(depth[a]) > int(depth[b]))
			else:
				_shuffle(parents, r)
				if not placed.is_empty() and r.randf() < float(st["chain"]) and str(placed.back()["id"]) in parents:
					parents.erase(str(placed.back()["id"]))
					parents.push_front(str(placed.back()["id"]))
		if parents.is_empty() or not rects.has(str(parents[0])):
			return {}
		var done := false
		for t in int(c["tries"]):
			var pid := str(parents[mini(t / 4, parents.size() - 1)] if rm["role"] == "boss_lair" else parents[t % parents.size()])
			if not rects.has(pid):
				continue
			var sz := _size(rm, st, r, c)
			var link := _link(rects[pid], pid, sz, st, fixed_n, r, occ)
			if link.is_empty():
				continue
			var rect: Rect2i = link["rect"]
			var path: Array = link["path"]
			var ci := doors.size()
			for i in path.size() - 1:
				occ[path[i]] = "~%d" % ci
			occ[path.back()] = "~%d" % ci
			_take_rect(occ, rect, rid)
			rects[rid] = rect
			depth[rid] = int(depth[pid]) + 1
			doors.append(_door(pid, rid, path))
			placed.append(rm)
			done = true
			break
		if not done:
			return {}
	# loops: more ways between rooms on the same side of every lock
	var n_loops := r.randi_range(int(st["loops"][0]), int(st["loops"][1]))
	var linked := {}
	for dr in doors:
		linked[str(dr["from"]) + "|" + str(dr["to"])] = true
		linked[str(dr["to"]) + "|" + str(dr["from"])] = true
	var region_of := {}
	for rm in rooms:
		region_of[str(rm["id"])] = _rkey(rm["region"])
	var made := 0
	for t in n_loops * 12:
		if made >= n_loops:
			break
		var a: Dictionary = placed[r.randi() % placed.size()]
		var aid := str(a["id"])
		var ray := _ray(rects[aid], aid, st, r, occ)
		if ray.is_empty():
			continue
		var bid := str(ray["to"])
		if linked.has(aid + "|" + bid) or region_of.get(bid, "?") != region_of[aid]:
			continue
		var path: Array = ray["path"]
		var ci := doors.size()
		for p in path:
			occ[p] = "~%d" % ci
		doors.append(_door(aid, bid, path))
		linked[aid + "|" + bid] = true
		linked[bid + "|" + aid] = true
		made += 1
	var out_rooms: Array = []
	for rm in order:
		var rect: Rect2i = rects[str(rm["id"])]
		var row := {"id": rm["id"], "name": rm["name"], "role": rm["role"], "rect": [rect.position.x, rect.position.y, rect.size.x, rect.size.y]}
		if rm.has("entrance"):
			row["entrance"] = true
		out_rooms.append(row)
	return {"rooms": out_rooms, "doors": doors, "keys": keys, "style": style}


static func _is_head(rm: Dictionary, inner: Dictionary) -> bool:
	for lid in inner:
		if str(inner[lid]) == str(rm["id"]):
			return true
	return false


static func _shuffle(list: Array, r: RandomNumberGenerator) -> void:
	for i in range(list.size() - 1, 0, -1):
		var j := r.randi() % (i + 1)
		var tmp: Variant = list[i]
		list[i] = list[j]
		list[j] = tmp


static func _door(from: String, to: String, path: Array) -> Dictionary:
	var halls: Array = []
	for i in path.size() - 1:
		halls.append([path[i].x, path[i].y])
	var at: Vector2i = path.back()
	return {"from": from, "to": to, "at": [at.x, at.y], "halls": halls}


## A room's size this try: its own (maybe turned), each side grown or shrunk by the style, kept between min_size and max_size (odd
## for a grid); a lair is never smaller than its authored floor.
static func _size(rm: Dictionary, st: Dictionary, r: RandomNumberGenerator, c: Dictionary) -> Vector2i:
	var w := int(rm["w"])
	var h := int(rm["h"])
	if r.randf() < 0.5:
		var tmp := w
		w = h
		h = tmp
	var lo := int(c["min_size"])
	var hi := int(c["max_size"])
	var base := w * h
	w = clampi(w + r.randi_range(int(st["jitter"][0]), int(st["jitter"][1])), lo, hi)
	h = clampi(h + r.randi_range(int(st["jitter"][0]), int(st["jitter"][1])), lo, hi)
	if bool(st["odd"]):
		w = w + 1 if w % 2 == 0 and w < hi else (w - 1 if w % 2 == 0 else w)
		h = h + 1 if h % 2 == 0 and h < hi else (h - 1 if h % 2 == 0 else h)
	if str(rm["role"]) == "boss_lair" and w * h < base:
		w = maxi(w, int(rm["w"]))
		h = maxi(h, int(rm["h"]))
	if rm.has("entrance"):
		w = maxi(w, 3)
		h = maxi(h, 3)
	return Vector2i(w, h)


static func _take_rect(occ: Dictionary, rect: Rect2i, owner: String) -> void:
	for x in range(rect.position.x, rect.end.x):
		for z in range(rect.position.y, rect.end.y):
			occ[Vector2i(x, z)] = owner


## A cell on a room's side facing `dir`: the middle, or one at random.
static func _edge(rect: Rect2i, dir: Vector2i, centered: bool, r: RandomNumberGenerator) -> Vector2i:
	if dir.x != 0:
		var x := rect.end.x - 1 if dir.x > 0 else rect.position.x
		var z := rect.position.y + (rect.size.y / 2 if centered else r.randi_range(0, rect.size.y - 1))
		return Vector2i(x, z)
	var z2 := rect.end.y - 1 if dir.y > 0 else rect.position.y
	var x2 := rect.position.x + (rect.size.x / 2 if centered else r.randi_range(0, rect.size.x - 1))
	return Vector2i(x2, z2)


## Whether a cell of a way out of room `from` may stand: free, and nothing round it but its own way (and, for its first cell, the room
## it leaves; for the last of a loop, the room it reaches).
static func _cell_ok(c: Vector2i, i: int, n: int, from: String, to: String, occ: Dictionary) -> bool:
	if occ.has(c) or absi(c.x) > FAR or absi(c.y) > FAR:
		return false
	for a in AROUND:
		var q: Vector2i = c + a
		if not occ.has(q):
			continue
		var o := str(occ[q])
		if i == 0 and o == from:
			continue
		if i == n - 1 and to != "" and o == to:
			continue
		return false
	return true


## A new room hung on room `pid`: a way out of it (a door, or a corridor with the door at its far end) and the room's rect beyond.
## {rect, path: [Vector2i]} or {} when it does not fit.
static func _link(prect: Rect2i, pid: String, sz: Vector2i, st: Dictionary, fixed_n: int, r: RandomNumberGenerator, occ: Dictionary) -> Dictionary:
	var dir: Vector2i = DIRS[r.randi() % 4]
	var centered := bool(st["centered"])
	var e := _edge(prect, dir, centered, r)
	var n := 1
	if centered:
		n = fixed_n
	elif r.randf() >= float(st["door_only"]):
		n = r.randi_range(int(st["corridor"][0]), int(st["corridor"][1]))
	var bends := r.randi_range(int(st["bends"][0]), int(st["bends"][1])) if n >= 5 else 0
	var parts: Array = []
	if bends == 0:
		parts = [n]
	else:
		var left := n
		for i in bends:
			var take := r.randi_range(2, maxi(2, left - 2 * (bends - i)))
			parts.append(take)
			left -= take
		parts.append(maxi(2, left))
	var path: Array = []
	var cur := e
	var perp := Vector2i(dir.y, dir.x)
	for i in parts.size():
		for k in int(parts[i]):
			cur += dir
			path.append(cur)
		if i < parts.size() - 1:
			var side := perp if r.randf() < 0.5 else -perp
			for k in r.randi_range(1, 3):
				cur += side
				path.append(cur)
	for i in path.size():
		if not _cell_ok(path[i], i, path.size(), pid, "", occ):
			return {}
	var door: Vector2i = path.back()
	var f: Vector2i = door + dir
	var w := sz.x
	var h := sz.y
	var rect: Rect2i
	if dir.x != 0:
		var off := h / 2 if centered else r.randi_range(0, h - 1)
		rect = Rect2i(f.x if dir.x > 0 else f.x - w + 1, f.y - off, w, h)
	else:
		var off2 := w / 2 if centered else r.randi_range(0, w - 1)
		rect = Rect2i(f.x - off2, f.y if dir.y > 0 else f.y - h + 1, w, h)
	var on_path := {}
	for p in path:
		on_path[p] = true
	for x in range(rect.position.x - 1, rect.end.x + 1):
		for z in range(rect.position.y - 1, rect.end.y + 1):
			var q := Vector2i(x, z)
			if absi(x) > FAR or absi(z) > FAR:
				return {}
			if occ.has(q):
				return {}
			if on_path.has(q) and q != door:
				return {}
	return {"rect": rect, "path": path}


## A straight way from a room to another it faces: {to, path} or {}.
static func _ray(rect: Rect2i, aid: String, st: Dictionary, r: RandomNumberGenerator, occ: Dictionary) -> Dictionary:
	var dir: Vector2i = DIRS[r.randi() % 4]
	var e := _edge(rect, dir, false, r)
	var path: Array = []
	var cur := e
	for k in 8:
		cur += dir
		if occ.has(cur):
			return {}
		path.append(cur)
		var nxt: Vector2i = cur + dir
		if occ.has(nxt) and not str(occ[nxt]).begins_with("~") and str(occ[nxt]) != aid:
			var to := str(occ[nxt])
			for i in path.size():
				if not _cell_ok(path[i], i, path.size(), aid, to, occ):
					return {}
			return {"to": to, "path": path}
	return {}


# ---------------------------------------------------------------- the data

static func validate() -> Array:
	var bad: Array = []
	var dat := GameDungeons.data()
	if not dat.has("plans"):
		return ["dungeons.json: plans is missing"]
	var c: Dictionary = dat["plans"]
	for k in ["attempts", "tries", "min_size", "max_size", "min_rooms", "max_rooms"]:
		if int(c.get(k, 0)) < 1:
			bad.append("dungeons.json: plans.%s must be 1 or more" % k)
	if not bad.is_empty():
		return bad
	if int(c["max_size"]) < int(c["min_size"]) or int(c["min_size"]) < 3 or int(c["max_rooms"]) > 10:
		bad.append("dungeons.json: plans need 3 <= min_size <= max_size and at most 10 rooms")
	for k in ["drop", "extra"]:
		var v: Variant = c.get(k)
		if typeof(v) != TYPE_ARRAY or (v as Array).size() != 2 or int(v[0]) < 0 or int(v[1]) < int(v[0]):
			bad.append("dungeons.json: plans.%s must be [low, high] from 0" % k)
	var styles: Dictionary = c.get("styles", {})
	if styles.is_empty():
		bad.append("dungeons.json: plans.styles is empty")
	for s in styles:
		var st: Dictionary = styles[s]
		var good := str(st.get("name", "")) != "" and typeof(st.get("odd")) == TYPE_BOOL and typeof(st.get("centered")) == TYPE_BOOL
		for k in ["jitter", "corridor", "bends", "loops"]:
			var v: Variant = st.get(k)
			good = good and typeof(v) == TYPE_ARRAY and (v as Array).size() == 2 and int(v[1]) >= int(v[0])
		for k in ["door_only", "chain"]:
			good = good and float(st.get(k, -1)) >= 0.0 and float(st.get(k, 2)) <= 1.0
		good = good and int(st.get("corridor", [0, 0])[0]) >= 2 and int(st.get("bends", [-1, 0])[0]) >= 0 and int(st.get("loops", [-1, 0])[0]) >= 0
		if not good:
			bad.append("dungeons.json: plans.styles.%s needs a name, odd, centered, jitter, corridor (from 2), bends, loops and door_only and chain shares" % s)
	for t in GameDungeonArt.data()["themes"]:
		var ws: Dictionary = GameDungeonArt.data()["themes"][t].get("styles", {})
		if ws.is_empty():
			bad.append("dungeon_themes.json: theme '%s' has no styles" % t)
		for s in ws:
			if not styles.has(s) or float(ws[s]) <= 0.0:
				bad.append("dungeon_themes.json: theme '%s' weighs the unknown style '%s' (or not above 0)" % [t, s])
	for place in dat["dungeons"]:
		var dg: Dictionary = dat["dungeons"][place]
		var ids := {}
		for rm in GameSpaces.data()["rooms"].get(place, {}).get("rooms", []):
			ids[str(rm["id"])] = true
		var uroles := {}
		for u in GameDungeonLoot.data()["dungeons"].get(place, {}).get("uniques", []):
			uroles[str(u["role"])] = true
		for e in dg.get("extra_rooms", []):
			var role := str(e.get("role", ""))
			var sz: Variant = e.get("size")
			if str(e.get("id", "")) == "" or ids.has(str(e["id"])) or str(e.get("name", "")) == "" or not dg["roles"].has(role) or role in ["entrance_hall", "boss_lair"] or uroles.has(role) \
					or typeof(sz) != TYPE_ARRAY or (sz as Array).size() != 2 or int(sz[0]) < int(c["min_size"]) or int(sz[1]) < int(c["min_size"]):
				bad.append("dungeons.json: %s has a bad extra room '%s' (a new id, a name, a role of its contents that is not the hall, the lair or a unique's, a size)" % [place, e.get("id", "")])
			ids[str(e.get("id", ""))] = true
	if bad.is_empty():   # a few worlds: every dungeon is laid out by a plan and can be walked through
		var keep_seed := _seed
		var keep_gen := _gen
		for s in [1, 2, 3, 4]:
			for place in dat["dungeons"]:
				var p := plan(str(place), s)
				if int(p["attempt"]) < 0:
					bad.append("dungeons.json: no plan fits %s for seed %d (it falls back on the authored floor)" % [place, s])
		_seed = keep_seed
		_gen = keep_gen
	return bad
