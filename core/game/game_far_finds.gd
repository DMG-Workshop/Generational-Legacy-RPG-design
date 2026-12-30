## What a far dungeon may hold of its own besides chests and creatures (data/world/far_dungeons.json: `captives`, `locks`, the ranks' `treasure`):
## a captive to free, a locked room with its key somewhere else in the dungeon, and a one-of-a-kind treasure (GameRelics) behind that lock or
## with the guardian. Which of them it has, who and where is a pure function of the seed and the place (`spec`), so nothing is saved but three
## marks of GameDynasty.dungeon_marks: `c` the captive freed and `x` the treasure taken, kept for good (at most `kept_max` of each: past it no
## more are met), and the door's own `d` and `y`.
## THE LOCKED ROOM is always a dead end hung on a floor whose plan is already whole (`hang`, from GameDungeonFloors.plan): everything the floor had
## stands where it stood, the stairs and the way out are found before it is there, and the key lies in a chest outside it, so nobody is ever shut
## out of the way down, the guardian or the way out. Where none fits, the dungeon has no lock. No die of the dynasty's is drawn.
## Run: godot --headless --path . -s res://tests/test_game_far_finds.gd
class_name GameFarFinds
extends RefCounted

const LOCK := "vault"
const KEY := "vault_key"
const CAPTIVE := "captive"
const FREED := "c"
const TAKEN := "x"
const KEPT := [FREED, TAKEN]

static var _specs: Dictionary = {}   # GameFarDungeons.tag and place, by the seed -> its spec
static var _busy := 0                # floors are being laid out: `furnish` adds nothing to them yet


static func _cap() -> Dictionary:
	return GameFarDungeons.data()["captives"]


static func _loc() -> Dictionary:
	return GameFarDungeons.data()["locks"]


## What the seed says a far dungeon has: {captive: {} or {floor, name, race, class, color, trade, greet}, lock: {} or {floor, key_floor, room, door, key},
## treasure: "vault", "guardian" or ""}. (Whether the lock found room is `lock_of`'s to say.)
static func spec(place: String) -> Dictionary:
	var s := GameFarDungeons.of(place)
	if s.is_empty():
		return {"captive": {}, "lock": {}, "treasure": ""}
	var ck := "%d|%s|%s" % [GameDungeonPlan.deep_seed(), place, GameFarDungeons.tag(place)]
	if _specs.has(ck):
		return _specs[ck]
	if _specs.size() > 500:
		_specs = {}
	var r := RandomNumberGenerator.new()
	r.seed = hash([GameDungeonPlan.deep_seed(), "far_finds", place])
	var floors := int(s["floors"])
	var out := {"captive": {}, "lock": {}, "treasure": ""}
	var rolls: Array = []   # (all drawn, so one share of the data moves nothing else)
	for i in 14:
		rolls.append(r.randf())
	var at := func(i: int, list: Array) -> Variant: return list[mini(list.size() - 1, int(float(rolls[i]) * list.size()))]
	if rolls[0] < float(_cap()["share"]):
		var who: Dictionary = at.call(1, _cap()["who"][str(s["biome"])])
		var races: Array = []
		for k in _cap()["races"]:
			for i in int(_cap()["races"][k]):
				races.append(k)
		out["captive"] = {"floor": 1 + int(float(rolls[2]) * floors), "race": str(at.call(3, races)), "class": str(who["class"]), "color": str(at.call(4, _cap()["colors"])),
			"name": GameFarDungeons.text("captive_name", {"first": str(at.call(5, GameFarPlaces.data()["names"]["person_first"])), "trade": str(who["trade"])}), "greet": str(who["greet"])}
	if rolls[6] < float(_loc()["share"]):
		var like: Dictionary = _loc()["like"][str(s["like"])]
		var f := 1 + int(float(rolls[7]) * floors)
		var apart := int(_loc()["apart"])
		var lo := maxi(1, f - apart)
		out["lock"] = {"floor": f, "key_floor": lo + int(float(rolls[8]) * (mini(floors, f + apart) - lo + 1)), "room": str(at.call(9, like["rooms"])), "door": str(at.call(10, like["doors"])),
			"key": str(at.call(11, like["keys"]))}
	if not (out["lock"] as Dictionary).is_empty() and rolls[12] < float(_loc()["treasure"]):
		out["treasure"] = LOCK
	elif rolls[13] < float(GameFarDungeons.rank(place)["treasure"]):
		out["treasure"] = "guardian"
	_specs[ck] = out
	return out


static func vault_id(n: int) -> String:
	return "f%d_%s" % [n, LOCK]


# ---------------------------------------------------------------- the locked room

## The lock a far dungeon really has (its room found a place), {} for none.
static func lock_of(place: String) -> Dictionary:
	var lk: Dictionary = spec(place)["lock"]
	return lk if not lk.is_empty() and GameDungeonFloors.plan(place, int(lk["floor"])).has("vault") else {}


## GameDungeonFloors.plan lays a floor out: until `done`, the layouts made have nothing of this in them.
static func begin() -> void:
	_busy += 1


## The floor's plan is settled: the layout made for it gets what is its own.
static func done(space: String) -> void:
	var lay := GameDungeons.layout(space)
	GameDungeonArt.forget(space)
	_busy -= 1
	if _busy > 0:   # (made on the way to another's: it is furnished when it is asked for)
		forget(space)
		return
	var cells := GameInterior.cells(space)
	furnish(space, lay, cells, GameDungeons.near_doors(cells))


static func forget(space: String) -> void:
	GameDungeons.forget_layout(space)
	GameDungeonArt.forget(space)


## Hangs the locked room on floor `n`'s plan, which holds and is in use: the plan with one more room, or as it was when the dungeon has none here, no
## chest for its key or no place for it. Everything the floor had stays where it was.
static func hang(place: String, n: int, p: Dictionary, use: Callable) -> Dictionary:
	var lk: Dictionary = spec(place)["lock"]
	if lk.is_empty() or int(lk["floor"]) != n or int(p["attempt"]) < 0:
		return p
	var space := GameDungeonFloors.space_of(place, n)
	var keys := GameDungeonFloors.space_of(place, int(lk["key_floor"]))
	var boxes := key_boxes(GameDungeons.layout(keys))
	if keys != space:
		forget(keys)
		use.call(p)   # (still in use, whatever that let go)
	if boxes.is_empty():
		return p
	var before: Dictionary = GameDungeons.layout(space)
	var stairs := [p["stairs"]["down"], p["stairs"]["out"]]
	var occ := {}
	for i in (p["doors"] as Array).size():
		for h in (p["doors"][i]["halls"] as Array) + [p["doors"][i]["at"]]:
			occ[Vector2i(int(h[0]), int(h[1]))] = "~%d" % i
	var hosts: Array = []
	for rm in p["rooms"]:
		var q: Array = rm["rect"]
		GameDungeonPlan._take_rect(occ, Rect2i(int(q[0]), int(q[1]), int(q[2]), int(q[3])), str(rm["id"]))
		if str(rm["role"]) != "boss_lair":
			hosts.append(rm)
	occ[Vector2i(0, 1)] = "way in"   # (the ground before the way in stays clear)
	var r := RandomNumberGenerator.new()
	r.seed = hash([GameDungeonPlan.deep_seed(), "far_vault", place, n])
	var st: Dictionary = GameDungeonPlan.cfg()["styles"][str(p["style"])]
	var checks := 0
	for t in int(_loc()["tries"]):
		var host: Dictionary = hosts[r.randi() % hosts.size()]
		var q: Array = host["rect"]
		var link := GameDungeonPlan._link(Rect2i(int(q[0]), int(q[1]), int(q[2]), int(q[3])), str(host["id"]), Vector2i(int(_loc()["size"][0]), int(_loc()["size"][1])), st,
			int(st["corridor"][0]), r, occ)
		if link.is_empty() or _in_the_way(link["path"], before, stairs):
			continue
		checks += 1
		if checks > 4:
			break
		var got := p.duplicate()
		var rect: Rect2i = link["rect"]
		got["rooms"] = (p["rooms"] as Array) + [{"id": vault_id(n), "name": str(lk["room"]), "role": "treasure_vault", "rect": [rect.position.x, rect.position.y, rect.size.x, rect.size.y]}]
		var dr := GameDungeonPlan._door(str(host["id"]), vault_id(n), link["path"])
		got["doors"] = (p["doors"] as Array) + [dr]
		got["vault"] = {"from": str(host["id"]), "at": dr["at"]}
		use.call(got)
		forget(space)
		if _same(before, GameDungeons.layout(space), n) and GameDungeons.solvable(space):
			return got
	use.call(p)
	forget(space)
	return p


## Whether something of the floor stands where the way to the new room leaves its host.
static func _in_the_way(path: Array, lay: Dictionary, stairs: Array) -> bool:
	for c in [path[0], path.back()]:
		for a in GameInterior.AROUND:
			var q: Vector2i = c + a
			if lay["reserved"].has(GameInterior.key(q.x, q.y)) or q in stairs or q == GameInterior.entry():
				return true
	return false


## Whether a floor's layout with the room is the one it had, but for what is in the room (which has a chest).
static func _same(a: Dictionary, b: Dictionary, n: int) -> bool:
	var there := vault_id(n)
	var boxes := 0
	for k in ["containers", "traps", "foes", "features"]:
		var rest: Array = (b[k] as Array).filter(func(t): return str(t["room"]) != there)
		if rest != a[k]:
			return false
		if k == "containers":
			boxes = (b[k] as Array).size() - rest.size()
	return boxes > 0 and a["boss"] == b["boss"]


## The chests of a floor a key may lie in: any outside the locked room, and not with the guardian where there is another.
static func key_boxes(lay: Dictionary) -> Array:
	var out: Array = (lay["containers"] as Array).filter(func(c): return not str(c["room"]).ends_with("_" + LOCK))
	var open := out.filter(func(c): return str(c["role"]) != "boss_lair")
	return open if not open.is_empty() else out


## The keys that lie on another floor than this one ({key: true}): GameDungeons.solvable holds them from the start (it looks at one floor).
static func keys_elsewhere(space: String) -> Dictionary:
	var place := GameDungeons.place_of(space)
	if not GameFarDungeons.is_far(place):
		return {}
	var lk: Dictionary = spec(place)["lock"]
	return {KEY: true} if not lk.is_empty() and int(lk["key_floor"]) != GameDungeonFloors.floor_of(space) else {}


static func key_name(place: String) -> String:
	return str(spec(place)["lock"].get("key", KEY))


## What the shut door says to one without its key: what it wants, and which floor that lies on.
static func locked_text(space: String, door: String) -> String:
	var place := GameDungeons.place_of(space)
	var at := int(spec(place)["lock"].get("key_floor", 1))
	var where := GameFarDungeons.text("key_here") if at == GameDungeonFloors.floor_of(space) else GameFarDungeons.text("key_floor", {"n": at})
	return GameFarDungeons.text("locked", {"door": door, "key": key_name(place).to_lower(), "where": where})


# ---------------------------------------------------------------- putting them on a floor

## Adds to a far dungeon's floor, laid out whole (GameDungeons.layout), what the seed says is on it: the key in its chest, the locked door, the
## treasure's chest and the captive, who stands clear of everything the heir could use.
static func furnish(space: String, out: Dictionary, cells: Dictionary, near_door: Dictionary) -> void:
	if _busy > 0:
		return
	var place := GameDungeons.place_of(space)
	var n := GameDungeonFloors.floor_of(space)
	var sp := spec(place)
	var p := GameDungeonFloors.plan(place, n)
	var st: Dictionary = p["stairs"]
	for c in [st["down"], st["out"]]:
		if c != GameDungeonFloors.NOWHERE:
			out["reserved"][GameInterior.key(c.x, c.y)] = true
	var lk := lock_of(place)
	if not lk.is_empty():
		if int(lk["key_floor"]) == n:
			var boxes := key_boxes(out)
			var box: Dictionary = boxes[_h([place, "key"]) % boxes.size()]
			box["key"] = KEY
			_clear_round(out, box)
		if int(lk["floor"]) == n:
			out["locks"].append({"id": LOCK, "x": int(p["vault"]["at"][0]), "z": int(p["vault"]["at"][1]), "key": KEY, "name": str(lk["door"]), "rooms": [str(p["vault"]["from"]), vault_id(n)]})
			if str(sp["treasure"]) == LOCK:
				for c in out["containers"]:
					if str(c["room"]) == vault_id(n):
						c["relic"] = true
						_clear_round(out, c)
						break
	var who: Dictionary = sp["captive"]
	if not who.is_empty() and int(who["floor"]) == n:
		_seat(space, out, cells, near_door, who)


## No prop is stood round a chest that must be had (GameDungeonArt.props keeps off what is reserved).
static func _clear_round(out: Dictionary, box: Dictionary) -> void:
	for a in GameInterior.AROUND:
		out["reserved"][GameInterior.key(int(box["x"]) + a.x, int(box["z"]) + a.y)] = true


static func _seat(space: String, out: Dictionary, cells: Dictionary, near_door: Dictionary, who: Dictionary) -> void:
	var n := GameDungeonFloors.floor_of(space)
	var order: Array = _cap()["rooms"]
	var rooms: Array = GameSpaces.rooms(space).filter(func(rm): return not rm.has("entrance") and str(rm["id"]) != vault_id(n) and str(rm["role"]) != "boss_lair")
	rooms.sort_custom(func(a, b):
		var i := order.find(str(a["role"])) if str(a["role"]) in order else 99
		var j := order.find(str(b["role"])) if str(b["role"]) in order else 99
		return i < j if i != j else str(a["id"]) < str(b["id"]))
	var used := {}
	for kind in ["containers", "features", "traps", "locks"]:
		for t in out[kind]:
			used[Vector2i(int(t["x"]), int(t["z"]))] = true
	var st: Dictionary = GameDungeonFloors.plan(GameDungeons.place_of(space), n)["stairs"]
	used[st["down"]] = true
	used[st["out"]] = true
	for rm in rooms:
		var spots: Array = []
		for dz in int(rm["rect"][3]):
			for dx in int(rm["rect"][2]):
				var c := Vector2i(int(rm["rect"][0]) + dx, int(rm["rect"][1]) + dz)
				var k := GameInterior.key(c.x, c.y)
				if str(cells.get(k, "")) == "floor" and not near_door.has(k) and not out["reserved"].has(k) and not GameInterior.AROUND.any(func(a): return used.has(c + a)):
					spots.append(c)
		spots.sort_custom(func(a, b): return _h([space, "captive", a.x, a.y]) < _h([space, "captive", b.x, b.y]))
		for c in spots:
			if GameDungeons._try_solid(cells, out, c):
				var row := who.duplicate()
				row.erase("floor")
				row.merge({"id": CAPTIVE, "kind": "captive", "room": str(rm["id"]), "x": c.x, "z": c.y})
				out["people"].append(row)
				return


static func _h(tags: Array) -> int:
	return absi(hash([GameDungeonPlan.deep_seed(), "far_finds"] + tags))


# ---------------------------------------------------------------- what the family did

## How many of a kept mark (`c`, `x`) there are.
static func kept(marks: Dictionary, kind: String) -> int:
	var n := 0
	for k in marks:
		if str(k).begins_with(kind + ":"):
			n += 1
	return n


## Whether a far dungeon's captive or treasure is gone: the family freed or took it, or remembers as many as it can.
static func gone(d: GameDynasty, place: String, kind: String) -> bool:
	return GameDungeons.is_marked(d, kind, place, CAPTIVE if kind == FREED else "relic") or kept(d.dungeon_marks, kind) >= int(GameFarDungeons.setting("kept_max"))


static func _keep(d: GameDynasty, place: String, kind: String) -> void:
	GameDungeons.mark(d, kind, place, CAPTIVE if kind == FREED else "relic")


## Frees a captive (GameDungeons.talk): {ok, text, lines, did, cleared: the cell they leave}. They give what the rank says, tell of the treasure still
## there, and set out for the nearest far town, which goes on the family's map.
static func release(d: GameDynasty, space: String, p: Dictionary) -> Dictionary:
	var place := GameDungeons.place_of(space)
	var cell := Vector2i(int(p["x"]), int(p["z"]))
	if gone(d, place, FREED):
		return {"ok": false, "text": "", "dirty": [], "lines": [], "person": CAPTIVE, "did": false, "cell": cell}
	var vals := {"h": d.heir.name, "who": str(p["name"])}
	var lines: Array = [str(p["greet"]), GameDungeons.text("freed", vals)]
	_keep(d, place, FREED)
	var got := GameDungeonLoot.roll(d, place, "f%d_%s" % [GameDungeonFloors.floor_of(space), CAPTIVE], str(GameFarDungeons.rank(place)["captive"]), "chest", 1)
	lines.append_array(GameDungeonLoot.give(d, got))
	var hint := treasure_hint(d, place)
	if hint != "":
		lines.append(hint)
	var town := home_of(d, place)
	if town.is_empty():
		lines.append(GameFarDungeons.text("captive_lost", vals))
	else:
		vals["town"] = str(town["name"])
		lines.append(GameFarDungeons.text("captive_home", vals))
		if GameFarTravel.note(d, town, false):
			lines.append(GameFarDungeons.text("captive_marks", vals))
	return {"ok": true, "text": " ".join(lines), "dirty": [cell], "lines": lines, "person": CAPTIVE, "did": true, "cell": cell, "cleared": cell}


## The far town nearest a far dungeon, within `home_blocks` blocks of its own ({}: none).
static func home_of(d: GameDynasty, place: String) -> Dictionary:
	var s := GameFarDungeons.of(place)
	var q := GameFarTravel.parse(place)
	var best := {}
	var near := INF
	for ring in int(_cap()["home_blocks"]) + 1:
		for dz in range(-ring, ring + 1):
			for dx in range(-ring, ring + 1):
				var b := Vector2i(int(q["bx"]) + dx, int(q["bz"]) + dz)
				if maxi(absi(dx), absi(dz)) != ring or not GameFarPlaces.exists(b):
					continue
				for p in GameFarPlaces.places_of(d.seed_value, b):
					var far := Vector2(float(p["x"]) - float(s["x"]), float(p["z"]) - float(s["z"])).length()
					if str(p["type"]) == "town" and far < near:
						near = far
						best = p
		if not best.is_empty():
			return best
	return best


# ---------------------------------------------------------------- the treasure

## Where a far dungeon's treasure is to be had now: "vault", "guardian" or "" (none, or taken).
static func treasure_at(d: GameDynasty, place: String) -> String:
	if not GameFarDungeons.is_far(place):
		return ""
	var at := str(spec(place)["treasure"])
	if at == "" or gone(d, place, TAKEN) or (at == LOCK and lock_of(place).is_empty()):
		return ""
	return at


## Its id: the seed's and the place's, at the highest tier this Age has open.
static func treasure_id(d: GameDynasty, place: String) -> String:
	return GameRelics.make(d.seed_value, GameFarDungeons.of(place), GameLoot.tier_ceiling(d.gen))


static func treasure_hint(d: GameDynasty, place: String) -> String:
	var at := treasure_at(d, place)
	if at == "":
		return ""
	var where := GameFarDungeons.text("tells_guardian") if at == "guardian" else GameFarDungeons.text("tells_vault", {"door": str(spec(place)["lock"]["door"])})
	return GameFarDungeons.text("captive_tells", {"name": GameItems.item_name(treasure_id(d, place)), "where": where})


## The heir comes to where the treasure is (its chest opened, the guardian fallen): it is theirs, and gone from there for good. The lines said. It is
## always carried: a thing there is only one of is never sold on the spot for its weight.
static func take(d: GameDynasty, place: String, from: String) -> Array:
	if d.heir == null or treasure_at(d, place) != from:
		return []
	var id := treasure_id(d, place)
	_keep(d, place, TAKEN)
	d.heir.inventory.append(id)
	return [GameFarDungeons.text("treasure", {"h": d.heir.name, "name": GameItems.item_name(id)})]


# ---------------------------------------------------------------- the data

static func problems(dat: Dictionary) -> Array:
	var bad: Array = []
	var w := "far_dungeons.json: "
	var c: Dictionary = dat["captives"]
	var l: Dictionary = dat["locks"]
	for row in [[c, "captives", "share", 0.0, 1.0], [c, "captives", "home_blocks", 0.0, 4.0], [l, "locks", "share", 0.0, 1.0], [l, "locks", "apart", 0.0, 8.0], [l, "locks", "treasure", 0.0, 1.0], [l, "locks", "tries", 1.0, 500.0]]:
		if not GameDungeonFloors._num(row[0].get(row[2]), row[3], row[4]):
			bad.append("%s%s.%s must be from %s to %s" % [w, row[1], row[2], row[3], row[4]])
	var size: Array = l.get("size", [])
	if size.size() != 2 or not GameDungeonFloors._num(size[0], 3, 8) or not GameDungeonFloors._num(size[1], 3, 8):
		bad.append(w + "locks.size must be two sides from 3 to 8")
	var roles: Dictionary = GameDungeons.data()["roles"]
	for role in c.get("rooms", [""]):
		if not roles.has(str(role)):
			bad.append("%scaptives.rooms names '%s', which is no kind of room" % [w, role])
	if (c.get("races", {}) as Dictionary).is_empty():
		bad.append(w + "captives.races is empty")
	for k in c.get("races", {}):
		if not GameData.races.has(k) or not GameDungeonFloors._num(c["races"][k], 1, 100):
			bad.append("%scaptives.races has a bad row '%s'" % [w, k])
	if (c.get("colors", []) as Array).is_empty() or (c.get("colors", []) as Array).any(func(x): return not Color.html_is_valid(str(x))):
		bad.append(w + "captives.colors needs colours")
	for biome in dat["lands"]:
		var rows: Array = c.get("who", {}).get(biome, [])
		if rows.size() < 3:
			bad.append("%scaptives.who needs three or more for '%s'" % [w, biome])
		for row in rows:
			if str(row.get("trade", "")) == "" or str(row.get("greet", "")) == "" or not GameData.classes.has(str(row.get("class", ""))):
				bad.append("%scaptives.who.%s: each needs a trade, a class and a greet" % [w, biome])
	for id in GameDungeonFloors.data()["dungeons"]:
		var like: Dictionary = l.get("like", {}).get(id, {})
		for k in ["rooms", "doors", "keys"]:
			if (like.get(k, []) as Array).is_empty() or (like.get(k, []) as Array).any(func(x): return str(x) == ""):
				bad.append("%slocks.like.%s needs %s" % [w, id, k])
		if (GameDungeons.data()["dungeons"][id]["roles"].get("treasure_vault", {}).get("containers", []) as Array).is_empty():
			bad.append("%sthe locked room of the kin of %s would be empty" % [w, id])
	return bad
