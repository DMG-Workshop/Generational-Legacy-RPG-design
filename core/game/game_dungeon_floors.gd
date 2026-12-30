## Dungeons of several floors (data/world/dungeon_floors.json). A dungeon's first floor is the space it always had
## (`world/<place>`: GameSpaces, GameDungeonPlan, dungeons.json), untouched but for the stairs that stand on it; the floors below are
## spaces `world/<place>/floor<n>`, each laid out by GameDungeonPlan's generator from the world's seed, so nothing of them is saved
## and no die of the dynasty's is drawn. They are interiors of the same place: GameDungeons, GameDungeonLoot and GameDungeonArt work on
## them as on the first, the rooms' ids starting with `f<n>_`, so what is opened, sprung or killed there is a `dungeon_marks` entry as
## upstairs. This says how many floors there are, their plans, where the stairs and the way out stand, how much stronger, richer and
## darker a floor is, who guards the last one, and what Use does on the stairs. The legend of the lair waits on the last floor.
## Run: godot --headless --path . -s res://tests/test_game_dungeon_floors.gd
class_name GameDungeonFloors
extends RefCounted

const PATH := "res://data/world/dungeon_floors.json"
const SEP := "/floor"
const NOWHERE := Vector2i(-9999, -9999)
## The kinds of cell this adds to a dungeon's floor (GameInterior.WALKABLE has both).
const DOWN := "stairs_down"
const OUT := "way_out"
const LOOKS := ["stairs_down", "stairs_up", "way_out"]
const TEXTS := ["title", "hint_down", "hint_up", "hint_out", "down", "up", "bottom", "out", "guardian_falls"]

static var _cache: Dictionary = {}
static var _plans: Dictionary = {}    # "seed|place|n" -> plan
static var _stairs: Dictionary = {}   # "space|world" -> {down, out}


static func data() -> Dictionary:
	if _cache.is_empty():
		_cache = GameData.load_json(PATH)
	return _cache


static func setting(key: String) -> Variant:
	return data()["settings"][key]


static func text(key: String, vals: Dictionary = {}) -> String:
	return GameText.fill(str(data()["text"][key]), vals)


## Lets the plans go (a test that changes the data).
static func forget() -> void:
	_plans = {}
	_stairs = {}


# ---------------------------------------------------------------- which floor

## What the data says of a dungeon's floors, or for one of the far world what GameFarDungeons makes of its model's; {} for no dungeon.
static func row(place: String) -> Dictionary:
	var one: Variant = data()["dungeons"].get(place)
	if one != null:
		return one
	return GameFarDungeons.row_floors(place) if GameFarDungeons.is_far(place) else {}


## How many floors a dungeon has (1 for a place that is none).
static func count(place: String) -> int:
	if GameFarDungeons.is_far(place):
		return GameFarDungeons.floors(place)
	return maxi(1, int(data()["dungeons"].get(place, {}).get("floors", 1)))


## The space of a floor of a dungeon, 1 the first.
static func space_of(place: String, n: int) -> String:
	return "world/" + place if n <= 1 else "world/%s%s%d" % [place, SEP, n]


static func last(place: String) -> String:
	return space_of(place, count(place))


## Which floor a space is: 1 for any that is not a lower floor.
static func floor_of(space: String) -> int:
	var at := space.find(SEP)
	return 1 if at < 0 else maxi(1, int(space.substr(at + SEP.length())))


## The space without its floor: a dungeon's first floor (any other space is its own).
static func base(space: String) -> String:
	var at := space.find(SEP)
	return space if at < 0 else space.substr(0, at)


## The floor a room, container, trap or creature key belongs to (`f3_2#0` is on the third).
static func floor_of_key(key: String) -> int:
	if not key.begins_with("f"):
		return 1
	var head := key.substr(1).get_slice("_", 0)
	return int(head) if head.is_valid_int() and key.contains("_") else 1


## The space a key of a dungeon is in.
static func space_of_key(place: String, key: String) -> String:
	return space_of(place, mini(floor_of_key(key), count(place)))


static func is_last(space: String, place: String) -> bool:
	return floor_of(space) == count(place)


## GameSpaces' record of a lower floor ({} for an id that is none): the dungeon's own, with an id and a layout of its own.
static func record(id: String) -> Dictionary:
	if not id.contains(SEP):
		return {}
	var top := base(id)
	var n := floor_of(id)
	var place := top.trim_prefix("world/")
	if n < 2 or n > count(place) or id != space_of(place, n):
		return {}
	var out: Dictionary = GameSpaces.space(top).duplicate()
	if out.is_empty():
		return {}
	out["id"] = id
	out["floor"] = n
	out["layout"] = id
	return out


## A dungeon's name with the floor: "Hollow Barrow, floor 2 of 3".
static func title(space: String) -> String:
	var place := GameDungeons.place_of(space)
	var name := str(GameSpaces.space(space).get("name", space))
	return name if count(place) < 2 else text("title", {"place": name, "n": floor_of(space), "of": count(place)})


# ---------------------------------------------------------------- the plan of a floor

## A lower floor's plan (and every floor's of a far dungeon, the first too), as GameSpaces._layout gives a floor's ({rooms, doors, style, attempt}). Pure: (seed, place, floor). Cached.
static func plan(place: String, n: int) -> Dictionary:
	var seed_value := GameDungeonPlan.deep_seed()
	var ck := "%d|%s|%d%s" % [seed_value, place, n, GameFarDungeons.tag(place)]
	if _plans.has(ck):
		return _plans[ck]
	if _plans.size() > 600:
		_plans = {}
	if not GameFarDungeons.is_far(place):
		return _lay_out(place, n, ck)
	# a far dungeon's: where its stairs stand is kept with the plan, found before anything of its own (GameFarFinds) is on the floor
	var space := space_of(place, n)
	GameFarFinds.begin()
	var p := _lay_out(place, n, ck)
	GameDungeonArt.forget(space)
	p["stairs"] = _find_stairs(space, place)
	p = GameFarFinds.hang(place, n, p, func(q: Dictionary) -> void: _plans[ck] = q)
	_plans[ck] = p
	GameFarFinds.done(space)
	return p


static func _lay_out(place: String, n: int, ck: String) -> Dictionary:
	var seed_value := GameDungeonPlan.deep_seed()
	var space := space_of(place, n)
	for attempt in int(setting("attempts")):
		var r := RandomNumberGenerator.new()
		r.seed = hash([seed_value, "dungeon_floor", place, n, attempt])
		var p := GameDungeonPlan.lay(place, _wanted(place, n, r), r)
		if p.is_empty():
			continue
		p["attempt"] = attempt
		_plans[ck] = p
		if _holds(space, place):
			return p
		_plans.erase(ck)
		GameDungeons.forget_layout(space)
	_plans[ck] = _plain(place, n)
	return _plans[ck]


## The rooms a floor is to have, in the shape of spaces.json's: the landing, some of the dungeon's own, the lair on the last floor.
static func _wanted(place: String, n: int, r: RandomNumberGenerator) -> Array:
	var dg := row(place)
	var ls: Array = setting("landing_size")
	var out: Array = [{"id": "f%d_landing" % n, "name": str(dg["landing"]), "role": "entrance_hall", "rect": [0, 0, int(ls[0]), int(ls[1])], "entrance": true}]
	var pool: Array = (dg["rooms"] as Array).duplicate()
	GameDungeonPlan._shuffle(pool, r)
	var k := mini(r.randi_range(int(setting("rooms")[0]), int(setting("rooms")[1])), pool.size())
	for i in k:
		out.append({"id": "f%d_%d" % [n, i], "name": str(pool[i]["name"]), "role": str(pool[i]["role"]), "rect": [0, 0, int(pool[i]["size"][0]), int(pool[i]["size"][1])]})
	if n == count(place):
		var bs: Array = setting("lair_size")
		out.append({"id": "f%d_lair" % n, "name": str(dg["lair"]), "role": "boss_lair", "rect": [0, 0, int(bs[0]), int(bs[1])]})
	return out


## Whether the plan just cached can be walked, with its stairs (and on the last floor its lair) standing.
static func _holds(space: String, place: String) -> bool:
	GameDungeons.forget_layout(space)
	if not GameDungeons.solvable(space):
		return false
	var st := _find_stairs(space, place)
	if floor_of(space) < count(place):
		return st["down"] != NOWHERE
	return st["out"] != NOWHERE and not (GameDungeons.layout(space)["boss"] as Dictionary).is_empty()


## The authored first floor under this floor's ids, its doors open, for a world where no plan fitted.
static func _plain(place: String, n: int) -> Dictionary:
	var lay: Dictionary = GameSpaces.data()["rooms"][GameFarDungeons.like(place) if GameFarDungeons.is_far(place) else place]
	var pre := "f%d_" % n
	var rooms: Array = (lay["rooms"] as Array).duplicate(true)
	var bottom := n == count(place)
	var has_lair := rooms.any(func(rm): return str(rm.get("role", "")) == "boss_lair")
	for i in rooms.size():
		rooms[i]["id"] = pre + str(rooms[i]["id"])
		if not bottom and str(rooms[i].get("role", "")) == "boss_lair":
			rooms[i]["role"] = "guard_room"
		if bottom and not has_lair and i == rooms.size() - 1:
			rooms[i]["role"] = "boss_lair"
	var doors: Array = (lay["doors"] as Array).duplicate(true)
	for dr in doors:
		dr["from"] = pre + str(dr["from"])
		dr["to"] = pre + str(dr["to"])
	return {"rooms": rooms, "doors": doors, "keys": {}, "style": "authored", "attempt": -1}


# ---------------------------------------------------------------- stairs

## Where the stairs down and the way straight out stand on a floor: {down, out: Vector2i}, NOWHERE for none. (The stairs up of a lower
## floor are the cell the heir comes in on, GameInterior.entry, as the way out is on the first.) A pure function of the floor.
static func stairs(space: String) -> Dictionary:
	var place := GameDungeons.place_of(space)
	if place == "" or (count(place) < 2 and not GameFarDungeons.is_far(place)):
		return {"down": NOWHERE, "out": NOWHERE}
	if GameFarDungeons.is_far(place):
		return plan(place, floor_of(space))["stairs"]
	var ck := GameDungeonPlan.context_of(space)
	if not _stairs.has(ck):
		if _stairs.size() > 200:
			_stairs = {}
		_stairs[ck] = _find_stairs(space, place)
	return _stairs[ck]


static func _find_stairs(space: String, place: String) -> Dictionary:
	var at := _free_cell(space, place)
	if not is_last(space, place):
		return {"down": at, "out": NOWHERE}
	return {"down": NOWHERE, "out": at, "under": _free_cell(space, place, at) if place == GameUnderworld.stair_dungeon() else NOWHERE}


## The cell of a dungeon's last floor from which a stair goes on to the underworld (GameUnderworld), NOWHERE in every other dungeon.
static func deep_stair(space: String) -> Vector2i:
	return stairs(space).get("under", NOWHERE)


## A cell with nothing on it in the floor's lair, else in the room most doors from the way in: away from doors, and if there is one
## with nothing the heir could use from it.
static func _free_cell(space: String, place: String, skip: Vector2i = NOWHERE) -> Vector2i:
	var rooms := GameSpaces.rooms(space)
	var ent := GameSpaces.entrance_room(space)
	var rank := {}
	for rm in rooms:
		var id := str(rm["id"])
		rank[id] = -1 if id == ent else GameSpaces.route_rooms(space, ent, id).size() + (100 if str(rm.get("role", "")) == "boss_lair" else 0)
	rooms.sort_custom(func(a, b): return rank[str(a["id"])] > rank[str(b["id"])] if rank[str(a["id"])] != rank[str(b["id"])] else str(a["id"]) < str(b["id"]))
	var cells := GameInterior.cells(space)
	var lay := GameDungeons.layout(space)
	var props := GameDungeonArt.props(space)
	var used := {}
	for kind in ["containers", "features", "people", "locks", "traps"]:
		for t in lay[kind]:
			used[Vector2i(int(t["x"]), int(t["z"]))] = true
	for rm in rooms:
		var free: Array = []
		var clear: Array = []
		var rect: Array = rm["rect"]
		for dz in int(rect[3]):
			for dx in int(rect[2]):
				var c := Vector2i(int(rect[0]) + dx, int(rect[1]) + dz)
				var k := GameInterior.key(c.x, c.y)
				if str(cells.get(k, "")) != "floor" or lay["reserved"].has(k) or props.has(k):
					continue
				var by_door := false
				var by_thing := false
				for a in GameInterior.AROUND:
					var q: Vector2i = c + a
					by_door = by_door or str(cells.get(GameInterior.key(q.x, q.y), "")) in ["door", "exit"]
					by_thing = by_thing or used.has(q)
				if by_door or (skip != NOWHERE and maxi(absi(c.x - skip.x), absi(c.y - skip.y)) < 3):
					continue
				free.append(c)
				if not by_thing:
					clear.append(c)
		var pick := clear if not clear.is_empty() else free
		if pick.is_empty():
			continue
		pick.sort_custom(func(a, b): return _h([space, a.x, a.y]) < _h([space, b.x, b.y]))
		return pick[0]
	return NOWHERE


static func _h(tags: Array) -> int:
	return absi(hash([GameDungeonPlan.deep_seed(), "stairs"] + tags))


## Puts the stairs and the way out into a floor's cells (GameDungeons.walk_cells).
static func onto(space: String, cells: Dictionary) -> void:
	var st := stairs(space)
	for row in [[st["down"], DOWN], [st["out"], OUT], [st.get("under", NOWHERE), DOWN]]:
		var c: Vector2i = row[0]
		if c != NOWHERE:
			cells[GameInterior.key(c.x, c.y)] = row[1]


## What is drawn on a cell of this kind on this floor ("" for what the theme draws): one of LOOKS.
static func look_of(space: String, kind: String) -> String:
	if kind in [DOWN, OUT]:
		return kind
	return "stairs_up" if kind == "exit" and floor_of(space) > 1 else ""


## The 8 by 8 picture of one of LOOKS, as GameDungeonArt.glyph gives a theme's: {rows, palette}.
static func glyph(name: String) -> Dictionary:
	var g: Dictionary = data()["look"][name]
	var pal := {}
	for ch in g["palette"]:
		pal[ch] = Color.html(str(g["palette"][ch]))
	return {"rows": g["rows"], "palette": pal}


# ---------------------------------------------------------------- deeper: stronger, richer, darker

## What the level of a floor's creatures is multiplied by (1 on the first).
static func level_mult(space: String) -> float:
	var place := base(space).trim_prefix("world/")
	if GameFarDungeons.is_far(place):   # (a far dungeon's own danger is in it: it is no place of the text game)
		return GameFarDungeons.level_mult(place, floor_of(space))
	return 1.0 + float(setting("level_per_floor")) * float(floor_of(space) - 1)


static func rarity_mult(key: String) -> float:
	return 1.0 + float(setting("rarity_per_floor")) * float(floor_of_key(key) - 1)


static func gold_mult(key: String) -> float:
	return 1.0 + float(setting("gold_per_floor")) * float(floor_of_key(key) - 1)


## The tier of a container on floor `n` whose room's contents say `tier`.
static func tier_on(tier: String, n: int) -> String:
	var order: Array = data()["tiers"]
	var at := order.find(tier)
	var most := order.find(str(setting("tier_most")))
	if at < 0 or at >= most:
		return tier
	return str(order[mini(most, at + (n - 1) / int(setting("tier_every")))])


static func dark_on(space: String, dark: float) -> float:
	var n := floor_of(space)
	return dark if n < 2 else maxf(dark, minf(float(setting("dark_most")), dark + float(setting("dark_per_floor")) * float(n - 1)))


## What a room of this role holds on this floor: dungeons.json's row, or for the lair of a dungeon that has none there `lair_contents`.
static func contents(place: String, role: String) -> Dictionary:
	var tables: Dictionary = GameDungeons.row(place)["roles"]
	return tables.get(role, data()["lair_contents"] if role == "boss_lair" else {})


# ---------------------------------------------------------------- the guardian

## Who holds the last floor when its legend does not stir: {creature, name, level, lair (GameDynasty.start_champion's)}, or {} when no
## creature of the pool is of this Age. Keyed on the seed and the span of years a slain one stays away, never the dynasty's dice.
static func guardian(d: GameDynasty, place: String, key: String) -> Dictionary:
	var g: Dictionary = row(place).get("guardian", {})
	var far := GameFarDungeons.is_far(place)
	if g.is_empty() or (count(place) < 2 and not far):
		return {}
	var id := GameFarDungeons.creature(d, place, key, g["pool"], d.era_gen(), true) if far else GameDungeons._creature_for(d, place, key, g["pool"], d.era_gen())
	if id == "":
		return {}
	var span := int(floorf(d.world.year / maxf(1.0, float(GameDungeons.setting("foe_years")))))
	var h := absi(hash([d.seed_value, "floor_guardian", place, span]))
	var names: Array = data()["names"]
	var name := str(g["title"]).format({"name": str(names[h % names.size()]), "place": str(GameSpaces.space("world/" + place).get("name", ""))})
	var level := maxi(1, int(round(float(d.heir.level) * float(GameWorld.place(place).get("danger", 1.0)) * level_mult(last(place)))))
	var lair := {"rank": "lesser", "legend": "", "name": name, "key": "dungeon:%s:%d" % [place, span], "roll": h / 97}
	if far:   # (how hard its fight is, by the dungeon's rank, and who stands with it: GameFarDungeons.arm)
		lair["far"] = str(GameFarDungeons.rank(place)["id"])
		lair["guards"] = GameFarDungeons.guards(d, place, key, h)
		lair["kin"] = GameFarDungeons.kin(place, d.era_gen())
	return {"creature": id, "name": name, "level": level, "lair": lair}


# ---------------------------------------------------------------- Use, and what the heir is told

## The hint for the cell the heir stands on ("" off the stairs).
static func hint(space: String, at: Vector2i) -> String:
	var st := stairs(space)
	if at == st["down"]:
		return text("hint_down", {"n": floor_of(space) + 1})
	if at == st["out"]:
		return text("hint_out")
	if at == st.get("under", NOWHERE):
		return GameUnderworld.text("stair_hint")
	if at == GameInterior.entry() and floor_of(space) > 1:
		return text("hint_up", {"n": floor_of(space) - 1})
	return ""


## Use on the stairs or the way out: {ok, text}, or {} when the heir stands on neither.
static func use(sb: GameSandbox) -> Dictionary:
	if not GameDungeons.is_dungeon(sb.space):
		return {}
	var n := floor_of(sb.space)
	var place := GameDungeons.place_of(sb.space)
	var st := stairs(sb.space)
	if sb.heir == st["down"]:
		var line := text("down", {"h": sb.d.heir.name, "n": n + 1, "of": count(place)})
		if n + 1 == count(place):
			line += " " + text("bottom")
		return sb.change_floor(space_of(place, n + 1), GameInterior.entry(), line)
	if sb.heir == st.get("under", NOWHERE):
		return GameUnderworld.enter(sb, "stair")
	if sb.heir == st["out"]:
		return sb.go_out(text("out", {"h": sb.d.heir.name}))
	if n > 1 and sb.heir == GameInterior.entry():
		var up := space_of(place, n - 1)
		return sb.change_floor(up, stairs(up)["down"], text("up", {"h": sb.d.heir.name, "n": n - 1, "of": count(place)}))
	return {}


# ---------------------------------------------------------------- the data

static func validate() -> Array:
	var bad := problems(data())
	if not bad.is_empty():
		return bad
	var keep := GameDungeonPlan.deep_seed()   # a few worlds: every floor is laid out by a plan of its own
	var gen := GameDungeonPlan.gen_now()
	for s in [1, 2]:
		GameDungeonPlan.use(s, GameDungeonPlan.CURRENT)
		for id in data()["dungeons"]:
			for n in range(2, count(str(id)) + 1):
				if int(plan(str(id), n)["attempt"]) < 0:
					bad.append("dungeon_floors.json: no plan fits floor %d of %s for seed %d" % [n, id, s])
	GameDungeonPlan.use(keep, gen)
	return bad


static func problems(dat: Dictionary) -> Array:
	var bad: Array = []
	for k in ["settings", "tiers", "lair_contents", "names", "dungeons", "look", "text"]:
		if not dat.has(k):
			bad.append("dungeon_floors.json: %s is missing" % k)
	if not bad.is_empty():
		return bad
	GameData.load_all()
	var s: Dictionary = dat["settings"]
	for k in ["attempts", "tier_every", "most_floors"]:
		if not _whole(s.get(k), 1):
			bad.append("dungeon_floors.json: settings.%s must be a whole number of 1 or more" % k)
	for k in ["level_per_floor", "rarity_per_floor", "gold_per_floor"]:
		if not _num(s.get(k), 0.0, 1.0) or float(s[k]) <= 0.0:
			bad.append("dungeon_floors.json: settings.%s must be above 0 and at most 1 (a deeper floor is stronger and richer)" % k)
	for k in ["dark_per_floor", "dark_most", "kerb"]:
		if not _num(s.get(k), 0.0, 0.9):
			bad.append("dungeon_floors.json: settings.%s must be from 0 to 0.9" % k)
	for k in ["landing_size", "lair_size", "rooms"]:
		if not _pair(s.get(k), 3):
			bad.append("dungeon_floors.json: settings.%s needs two whole numbers of 3 or more" % k)
	if _pair(s.get("rooms"), 3) and (int(s["rooms"][1]) < int(s["rooms"][0]) or int(s["rooms"][1]) > 8):
		bad.append("dungeon_floors.json: settings.rooms must be [low, high], at most 8 beside the landing and the lair")
	var tiers: Variant = dat["tiers"]
	if typeof(tiers) != TYPE_ARRAY or (tiers as Array).any(func(t): return not GameDungeonLoot.data()["tiers"].has(str(t))) or str(s.get("tier_most", "")) not in tiers:
		bad.append("dungeon_floors.json: tiers must be loot tiers, worst first, and settings.tier_most one of them")
	for c in dat["lair_contents"].get("containers", []):
		if not GameDungeons.data()["kinds"].has(str(c.get("kind", ""))) or not GameDungeonLoot.data()["tiers"].has(str(c.get("tier", ""))) or not _pair(c.get("count"), 0):
			bad.append("dungeon_floors.json: lair_contents has a container of an unknown kind or tier")
	if typeof(dat["names"]) != TYPE_ARRAY or (dat["names"] as Array).size() < 8:
		bad.append("dungeon_floors.json: names needs eight or more")
	for k in TEXTS:
		if str(dat["text"].get(k, "")) == "":
			bad.append("dungeon_floors.json: the text '%s' is missing" % k)
	for l in LOOKS:
		var g: Variant = dat["look"].get(l)
		var good := typeof(g) == TYPE_DICTIONARY and typeof(g.get("rows")) == TYPE_ARRAY and typeof(g.get("palette")) == TYPE_DICTIONARY and (g["rows"] as Array).size() == 8
		if good:
			for row in g["rows"]:
				good = good and str(row).length() == 8
				for i in str(row).length():
					good = good and (g["palette"] as Dictionary).has(str(row).substr(i, 1))
			for ch in g["palette"]:
				good = good and Color.html_is_valid(str(g["palette"][ch]))
		if not good:
			bad.append("dungeon_floors.json: look.%s needs 8 rows of 8 in the colours (#rrggbb) of its palette" % l)
	for id in GameDungeons.dungeon_ids():
		if not dat["dungeons"].has(id):
			bad.append("dungeon_floors.json: the dungeon '%s' has no floors" % id)
	for id in dat["dungeons"]:
		bad.append_array(_dungeon_problems(dat, str(id)))
	if not bad.is_empty():
		return bad
	# the harder a dungeon is, the deeper it goes
	for a in dat["dungeons"]:
		for b in dat["dungeons"]:
			if float(GameWorld.place(str(a)).get("danger", 1.0)) > float(GameWorld.place(str(b)).get("danger", 1.0)) and int(dat["dungeons"][a]["floors"]) < int(dat["dungeons"][b]["floors"]):
				bad.append("dungeon_floors.json: %s is harder than %s and has fewer floors" % [a, b])
	return bad


static func _dungeon_problems(dat: Dictionary, id: String) -> Array:
	var bad: Array = []
	var w := "dungeon_floors.json: %s" % id
	var dg: Dictionary = dat["dungeons"][id]
	if id not in GameDungeons.dungeon_ids():
		return [w + " is no dungeon"]
	if not _whole(dg.get("floors"), 2) or int(dg["floors"]) > int(dat["settings"].get("most_floors", 5)):
		bad.append(w + " needs from 2 floors to settings.most_floors")
	for k in ["landing", "lair"]:
		if str(dg.get(k, "")) == "":
			bad.append("%s has no name for its %s" % [w, k])
	var roles: Dictionary = GameDungeons.data()["dungeons"][id]["roles"]
	var rooms: Array = dg.get("rooms", [])
	if _pair(dat["settings"].get("rooms"), 3) and rooms.size() < int(dat["settings"]["rooms"][1]):
		bad.append(w + " has fewer rooms than a floor may want")
	var names := {}
	for rm in rooms:
		if str(rm.get("name", "")) == "" or names.has(str(rm["name"])) or not roles.has(str(rm.get("role", ""))) or str(rm["role"]) in ["entrance_hall", "boss_lair"] or not _pair(rm.get("size"), 3):
			bad.append("%s has a bad room '%s' (a name of its own, a role the dungeon has contents for that is not the hall or the lair, a size of 3 or more)" % [w, rm.get("name", "")])
		names[str(rm.get("name", ""))] = true
	var g: Dictionary = dg.get("guardian", {})
	if not str(g.get("title", "")).contains("{name}") or (g.get("pool", []) as Array).is_empty():
		bad.append(w + " needs a guardian with a title that has {name} and a pool")
	for p in g.get("pool", []):
		var c := GameBehaviour._def(str(p.get("id", "")))
		if c.is_empty() or bool(c.get("boss", false)) or bool(c.get("farm", false)) or float(p.get("weight", 0)) <= 0.0:
			bad.append("%s has a bad guardian '%s' (a wild creature with a weight)" % [w, p.get("id", "")])
	return bad


static func _num(v: Variant, lo: float, hi: float) -> bool:
	return typeof(v) in [TYPE_INT, TYPE_FLOAT] and is_finite(float(v)) and float(v) >= lo and float(v) <= hi


static func _whole(v: Variant, lo: int) -> bool:
	return _num(v, float(lo), 1e6) and float(v) == floorf(float(v))


static func _pair(v: Variant, lo: int) -> bool:
	return typeof(v) == TYPE_ARRAY and (v as Array).size() == 2 and _whole(v[0], lo) and _whole(v[1], lo)
