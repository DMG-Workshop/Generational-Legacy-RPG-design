## What a far dungeon has of its own (GameFarFinds, GameRelics, and GameFarDungeons' guardians and dwellers): the data and ways to break it; over many
## seeds, that nobody is ever shut out of the way down, the guardian or the way out, that the key can always be had and that the floors are the ones
## they were but for the locked room; the lock, the key, the chest and the spell that breaks a door; a save whose chest was opened before there was a
## key in it; captives freed once, for good, and sent home; the treasures: one a dungeon, named by the seed, never better than the unique things that
## are found, taken once, worn, sold and left to the next heir; guardians hardest of all and harder with the rank, with the six's as they were; what
## lives in each land from the first Age on, and that no hunt or event draws the deep's own; and the marks kept for good, bounded.
## Run: godot --headless --path . -s res://tests/test_game_far_finds.gd
extends SceneTree

const FD := preload("res://core/game/game_far_dungeons.gd")
const FF := preload("res://core/game/game_far_finds.gd")
const SpriteArt := preload("res://ui/play/sprite_art.gd")
const ItemIcon := preload("res://ui/play/item_icon.gd")
const SEED := 5
const SEEDS := [5, 77, 1234, 900001]

var fails := 0
var checks := 0


func ok(cond: bool, what: String) -> void:
	checks += 1
	if not cond:
		fails += 1
		print("FAIL: ", what)


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	GameData.load_all()
	ok(FD.validate().is_empty() and GameRelics.validate().is_empty(), "the data is sound: %s" % str(FD.validate() + GameRelics.validate()))
	for t in ["test_breaks", "test_never_shut_out", "test_as_they_were", "test_lock", "test_broken_in", "test_older_save", "test_captive", "test_relics", "test_treasure", "test_guardians", "test_dwellers", "test_marks"]:
		var t0 := Time.get_ticks_msec()
		GameFarPlaces.reset()
		call(t)
		print("  (%s: %.1f s)" % [t, float(Time.get_ticks_msec() - t0) / 1000.0])
	GameFarPlaces.reset()
	print("far finds tests: %d checks, %d failures" % [checks, fails])
	quit(1 if fails > 0 else 0)


func _dyn(gen: int = 60, seed_value: int = SEED) -> GameDynasty:
	var d := GameDynasty.new_game(seed_value, "Tess", "warrior", "faetouched", "human")
	d.pending_event = {}
	d.gen = gen
	GameWorldGen.sync(d)
	GameDungeonPlan.use_world(d)
	return d


## The ids of up to `n` dungeons of a seed for which `cond` holds.
func _some(seed_value: int, n: int, cond: Callable = Callable(), row: int = 7) -> Array:
	var out: Array = []
	for i in 4000:
		var b := Vector2i(-20 + i % 40, row + i / 40)
		for p in GameFarPlaces.places_of(seed_value, b) if GameFarPlaces.exists(b) else []:
			if str(p["type"]) == "dungeon" and (not cond.is_valid() or cond.call(str(p["id"]))):
				out.append(str(p["id"]))
				if out.size() >= n:
					return out
	return out


## Up to `n` dungeons from all round the far world, near and far.
func _wide(n: int) -> Array:
	var out: Array = []
	for i in 600:
		var b := Vector2i(Vector2(4.0 + 76.0 * fmod(float(i) * 0.618, 1.0), 0.0).rotated(float(i) * 2.4))
		for p in GameFarPlaces.places_of(SEED, b) if GameFarPlaces.exists(b) else []:
			if str(p["type"]) == "dungeon" and str(p["id"]) not in out:
				out.append(str(p["id"]))
		if out.size() >= n:
			break
	return out.slice(0, n)


func _in(d: GameDynasty, id: String) -> GameSandbox:
	var s := FD.of(id)
	var sb := GameSandbox.start(d)
	sb.heir = Vector2i(int(s["x"]), int(s["z"]))
	sb.creatures = []
	sb.refresh()
	sb.use()
	return sb


func _to(sb: GameSandbox, n: int) -> void:
	while GameDungeonFloors.floor_of(sb.space) < n:
		sb.heir = GameDungeonFloors.stairs(sb.space)["down"]
		sb.use()


## Stands the heir on a floor cell beside a thing that they can use it from.
func _beside(sb: GameSandbox, t: Dictionary, type: String) -> bool:
	for a in GameInterior.AROUND:
		var c: Vector2i = Vector2i(int(t["x"]), int(t["z"])) + a
		if str(sb.interior.get(GameInterior.key(c.x, c.y), "")) != "floor":
			continue
		var near := GameDungeons.thing_near(sb.space, c.x, c.y, sb.d)
		if str(near.get("type", "")) == type and near["thing"]["x"] == t["x"] and near["thing"]["z"] == t["z"]:
			sb.heir = c
			return true
	return false


## The cells that can be walked to from the way in, over a floor as the heir walks it.
func _reach(cells: Dictionary) -> Dictionary:
	var seen := {GameInterior.entry(): true}
	var stack: Array = [GameInterior.entry()]
	while not stack.is_empty():
		var c: Vector2i = stack.pop_back()
		for dir in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var n: Vector2i = c + dir
			if not seen.has(n) and GameInterior.passable(cells, n.x, n.y):
				seen[n] = true
				stack.append(n)
	return seen


func _touch(seen: Dictionary, t: Dictionary) -> bool:
	return GameInterior.AROUND.any(func(a): return seen.has(Vector2i(int(t["x"]), int(t["z"])) + a))


# ---------------------------------------------------------------- the data

func test_breaks() -> void:
	var ways := {
		"a guardian with no fight": func(x): x["ranks"][2].erase("fight"),
		"a pattern nobody knows": func(x): x["ranks"][2]["fight"]["patterns"] = ["juggle"],
		"a phase at no health": func(x): x["ranks"][4]["fight"]["phases"][0]["at"] = 0,
		"a harder guardian that pays less": func(x): x["ranks"][4]["fight"]["pay"] = 1.0,
		"a captive who gives nothing": func(x): x["ranks"][0].erase("captive"),
		"captives in every room twice": func(x): x["captives"]["share"] = 2,
		"a captive kept in no kind of room": func(x): x["captives"]["rooms"] = ["attic"],
		"a captive of no race": func(x): x["captives"]["races"]["pebble"] = 1,
		"a land with no captives": func(x): x["captives"]["who"].erase("tundra"),
		"a captive who says nothing": func(x): x["captives"]["who"]["hills"][0]["greet"] = "",
		"a kind with no keys": func(x): x["locks"]["like"]["the_rift"]["keys"] = [],
		"a locked room too small": func(x): x["locks"]["size"] = [2, 2],
		"more kept than there is room for": func(x): x["settings"]["kept_max"] = 700,
		"a land the deep forgets": func(x): x["deep"]["lands"].erase("swamp"),
		"a legend in the deep": func(x): x["deep"]["lands"]["swamp"].append({"id": "vaerthax", "weight": 1}),
		"a thing of the sea in the deep": func(x): x["deep"]["likes"]["sunken_temple"].append({"id": "siren", "weight": 1}),
		"no words at the lock": func(x): x["text"].erase("locked"),
	}
	for w in ways:
		var x: Dictionary = FD.data().duplicate(true)
		ways[w].call(x)
		ok(not FD.problems(x).is_empty(), "%s is refused" % w)
	var relics := {
		"a sword better than the Sunblade": func(x): x["settings"]["budget"]["weapon"][3] = 0.9,
		"a bonus past any unique thing's": func(x): x["settings"]["most"]["luck"][3] = 0.3,
		"a tier with no price": func(x): x["settings"]["price"] = [1, 2, 3],
		"a rarity with room for a gem": func(x): x["settings"]["rarity"] = "mythic",
		"a trait that adds up to too much": func(x): x["traits"][0]["effects"]["max_hp"] = 0.9,
		"a trait with no story": func(x): x["traits"][0]["story"] = "",
		"a kind of dungeon with no trait": func(x): x["traits"] = x["traits"].filter(func(t): return "emberpeak" not in t["like"]),
		"a form nobody makes": func(x): x["forms"].append("trombone"),
		"a word that breaks an id": func(x): x["first"][0] = "A:b",
	}
	for w in relics:
		var x: Dictionary = GameRelics.data().duplicate(true)
		relics[w].call(x)
		ok(not GameRelics.problems(x).is_empty(), "%s is refused" % w)


# ---------------------------------------------------------------- never shut out

## The heart of it: every floor of some hundreds of dungeons, walked with the door shut.
func test_never_shut_out() -> void:
	var locks := 0
	var wanted := 0
	var other_floor := 0
	var people := 0
	var held := 0
	var floors := 0
	var all := 0
	var count := int(OS.get_environment("FAR_FINDS_EACH")) if OS.has_environment("FAR_FINDS_EACH") else 65   # (many more by hand: FAR_FINDS_EACH=400)
	for sd in SEEDS:
		GameFarPlaces.reset()
		var d := _dyn(60, sd)
		for id in _some(sd, count):
			all += 1
			var sp := FF.spec(id)
			var lk := FF.lock_of(id)
			wanted += 0 if (sp["lock"] as Dictionary).is_empty() else 1
			locks += 0 if lk.is_empty() else 1
			people += 0 if (sp["captive"] as Dictionary).is_empty() else 1
			var keys := 0
			var doors := 0
			var relics := 0
			for f in range(1, GameDungeonFloors.count(id) + 1):
				floors += 1
				var space := GameDungeonFloors.space_of(id, f)
				var lay := GameDungeons.layout(space)
				var cells := GameDungeons.walk_cells(space, d)
				var seen := _reach(cells)
				var st := GameDungeonFloors.stairs(space)
				var on: Vector2i = st["down"] if f < GameDungeonFloors.count(id) else st["out"]
				if on == GameDungeonFloors.NOWHERE or not seen.has(on):
					ok(false, "seed %d, %s: the way on cannot be reached with the door shut" % [sd, space])
				if f == GameDungeonFloors.count(id) and not _touch(seen, lay["boss"]):
					ok(false, "seed %d, %s: the guardian cannot be reached with the door shut" % [sd, space])
				if not GameDungeons.solvable(space):
					ok(false, "seed %d, %s: not every room can be had" % [sd, space])
				var there := FF.vault_id(f)
				for c in lay["containers"]:
					relics += 1 if c.has("relic") else 0
					if c.has("key"):
						keys += 1
						other_floor += 1 if f != int(lk.get("floor", f)) else 0
						if str(c["room"]) == there or not _touch(seen, c):
							ok(false, "seed %d, %s: the key cannot be had" % [sd, space])
				for l in lay["locks"]:
					doors += 1
					var at := Vector2i(int(l["x"]), int(l["z"]))
					if str(cells[GameInterior.key(at.x, at.y)]) != "locked" or not _touch(seen, l) or GameSpaces.rooms(space).filter(func(r): return str(r["id"]) == there).size() != 1:
						ok(false, "seed %d, %s: no shut door that can be reached" % [sd, space])
					var before := seen.size()
					cells[GameInterior.key(at.x, at.y)] = "door"
					var opened := _reach(cells)
					if opened.size() <= before or not lay["containers"].any(func(c): return str(c["room"]) == there and _touch(opened, c)):
						ok(false, "seed %d, %s: nothing behind the door" % [sd, space])
					if lay["containers"].any(func(c): return c.has("relic") and not _touch(opened, c)):
						ok(false, "seed %d, %s: the treasure cannot be had" % [sd, space])
				for p in lay["people"]:
					held += 1
					if not _touch(seen, p) or str(p["room"]) == there or Vector2i(int(p["x"]), int(p["z"])) in [st["down"], st["out"], GameInterior.entry()]:
						ok(false, "seed %d, %s: a captive out of reach or in the way" % [sd, space])
			ok(doors == (0 if lk.is_empty() else 1) and keys == doors, "seed %d, %s: one key for one door (%d, %d)" % [sd, id, keys, doors])
			ok(relics == (1 if doors == 1 and str(sp["treasure"]) == FF.LOCK else 0), "seed %d, %s: its treasure in one chest" % [sd, id])
	ok(all >= 260 and floors > 600, "%d dungeons, %d floors" % [all, floors])
	ok(float(locks) / all > 0.25 and float(locks) / all < 0.45 and float(locks) / maxf(1.0, wanted) > 0.9, "a third have a locked room (%d of %d wanted)" % [locks, wanted])
	ok(other_floor > locks / 5 and other_floor < locks, "some of the keys lie on another floor (%d of %d)" % [other_floor, locks])
	ok(held > people * 0.95 and float(held) / all > 0.2 and float(held) / all < 0.4, "and in some a captive waits (%d of %d)" % [held, people])


## The floors an older save knows: with nothing of its own a dungeon is cell for cell the same but for the locked room, its chests' and creatures' ids too.
func test_as_they_were() -> void:
	var d := _dyn()
	var ids := _some(SEED, 40)
	var now := {}
	var got := func(sp: String) -> Array:
		var lay := GameDungeons.layout(sp)
		var there := FF.vault_id(GameDungeonFloors.floor_of(sp))
		var out: Array = [GameDungeonFloors.stairs(sp), lay["boss"]]
		for k in ["containers", "traps", "foes", "features"]:
			out.append((lay[k] as Array).filter(func(t): return str(t["room"]) != there).map(func(t):
				var q: Dictionary = t.duplicate()
				q.erase("key")
				return q))
		return out
	for id in ids:
		for f in range(1, GameDungeonFloors.count(id) + 1):
			now[GameDungeonFloors.space_of(id, f)] = got.call(GameDungeonFloors.space_of(id, f))
	var share: Array = [FD.data()["locks"]["share"], FD.data()["captives"]["share"]]
	FD.data()["locks"]["share"] = 0.0
	FD.data()["captives"]["share"] = 0.0
	_forget()
	GameDungeonPlan.use_world(d)
	for sp in now:
		if got.call(sp) != now[sp]:
			ok(false, "%s is not the floor it was" % sp)
	FD.data()["locks"]["share"] = share[0]
	FD.data()["captives"]["share"] = share[1]
	_forget()
	var again := true
	for sp in now:
		again = again and got.call(sp) == now[sp]
	ok(again and now.size() > 80, "%d floors as they were, and the same when worked out again" % now.size())


func _forget() -> void:
	FF._specs = {}
	GameDungeonFloors.forget()
	GameDungeons._layouts = {}
	GameDungeonArt._props = {}
	GameFarPlaces.reset()


# ---------------------------------------------------------------- the lock

func _locked(treasure: String = "", apart: bool = false) -> String:
	return str(_some(SEED, 1, func(id): return not FF.lock_of(id).is_empty() and (treasure == "" or FF.spec(id)["treasure"] == treasure) and (not apart or FF.lock_of(id)["floor"] < FF.lock_of(id)["key_floor"]))[0])


func test_lock() -> void:
	var d := _dyn()
	var id := _locked(FF.LOCK, true)
	var lk := FF.lock_of(id)
	var sb := _in(d, id)
	_to(sb, int(lk["floor"]))
	var door: Dictionary = GameDungeons.layout(sb.space)["locks"][0]
	ok(_beside(sb, door, "lock"), "the heir stands before the door")
	var die := d.rng.state
	var r := sb.use()
	ok(not bool(r["ok"]) and str(r["text"]).contains(str(lk["door"])) and str(r["text"]).contains("floor %d" % int(lk["key_floor"])), "it is shut, and says where its key is: %s" % r["text"])
	_to(sb, int(lk["key_floor"]))
	var box: Dictionary = GameDungeons.layout(sb.space)["containers"].filter(func(c): return c.has("key"))[0]
	ok(_beside(sb, box, "container"), "the heir stands at the chest")
	r = sb.use()
	ok(bool(r["ok"]) and str(r["text"]).contains(str(lk["key"]).to_lower()) and GameDungeons.has_key(d, sb.space, FF.KEY), "the key is in it: %s" % r["text"])
	var back := GameDynasty.from_dict(JSON.parse_string(JSON.stringify(d.to_dict())))
	ok(GameDungeons.has_key(back, sb.space, FF.KEY), "and is held in a save")
	sb.leave()
	sb = _in(d, id)
	_to(sb, int(lk["floor"]))
	_beside(sb, door, "lock")
	r = sb.use()
	ok(bool(r["ok"]) and str(sb.interior[GameInterior.key(int(door["x"]), int(door["z"]))]) == "door" and not GameDungeons.has_key(d, sb.space, FF.KEY), "it turns in the lock: %s" % r["text"])
	ok(d.rng.state == die, "with no die of the dynasty's")
	ok(not GameDungeons.lock_closed(d, sb.space, int(door["x"]), int(door["z"])) and _reach(GameDungeons.walk_cells(sb.space, d)).has(Vector2i(int(door["x"]), int(door["z"]))), "and stands open the next time")
	var r2 := GameDungeons.use_thing(d, GameDungeonFloors.space_of(id, int(lk["key_floor"])), {"type": "container", "thing": box})
	ok(not bool(r2["ok"]) and not GameDungeons.has_key(d, sb.space, FF.KEY), "the key is not found twice")
	# the treasure behind it
	var had := d.heir.inventory.size()
	var chest: Dictionary = GameDungeons.layout(sb.space)["containers"].filter(func(c): return c.has("relic"))[0]
	r = GameDungeons.use_thing(d, sb.space, {"type": "container", "thing": chest})
	var mine: Array = d.heir.inventory.filter(func(i): return GameRelics.is_relic(str(i)))
	ok(mine.size() == 1 and d.heir.inventory.size() > had and str(r["text"]).contains(GameItems.item_name(str(mine[0]))), "in its chest a thing there is one of: %s" % r["text"])
	d.world.year += 200.0
	GameDungeons.use_thing(d, sb.space, {"type": "container", "thing": chest})
	ok(d.heir.inventory.filter(func(i): return GameRelics.is_relic(str(i))).size() == 1 and FF.treasure_at(d, id) == "", "and never another, though the chest fills again")


## The other way through a door: the spell that breaks one.
func test_broken_in() -> void:
	var d := _dyn()
	var id := _locked()
	var sb := _in(d, id)
	_to(sb, int(FF.lock_of(id)["floor"]))
	var door: Dictionary = GameDungeons.layout(sb.space)["locks"][0]
	_beside(sb, door, "lock")
	var spell := ""
	for s in GameCombat._spells:
		if spell == "" and "break" in GameFieldSpells.uses_of(GameCombat.spell(str(s))):
			spell = str(s)
	ok(spell != "", "(a spell that breaks a door)")
	d.heir.spells.append(spell)
	d.heir.mp = 9999
	var r := GameFieldSpells.apply(d, spell, "break", {"space": sb.space, "x": sb.heir.x, "z": sb.heir.y, "dx": 0, "dz": 1, "fuel": false})
	ok(bool(r["ok"]) and GameDungeons.lock_open(d, sb.space, FF.LOCK), "the door is broken in: %s" % r["text"])


## A chest opened before there was a key in it still gives the key up.
func test_older_save() -> void:
	var d := _dyn()
	var id := _locked()
	var lk := FF.lock_of(id)
	var sp := GameDungeonFloors.space_of(id, int(lk["key_floor"]))
	var box: Dictionary = GameDungeons.layout(sp)["containers"].filter(func(c): return c.has("key"))[0]
	GameDungeons.mark(d, "o", id, str(box["id"]))
	d = GameDynasty.from_dict(JSON.parse_string(JSON.stringify(d.to_dict())))
	GameDungeonPlan.use_world(d)
	var gold := d.heir.gold
	var r := GameDungeons.use_thing(d, sp, {"type": "container", "thing": box})
	ok(bool(r["ok"]) and GameDungeons.has_key(d, sp, FF.KEY) and d.heir.gold == gold, "an opened chest gives the key and nothing more: %s" % r["text"])
	ok(not bool(GameDungeons.use_thing(d, sp, {"type": "container", "thing": box})["ok"]), "once")


# ---------------------------------------------------------------- captives

func test_captive() -> void:
	var trades := {}
	var towns := 0
	var asked := 0
	for id in _some(SEED, 60, func(i): return not (FF.spec(i)["captive"] as Dictionary).is_empty()):
		var c: Dictionary = FF.spec(id)["captive"]
		trades[str(c["name"])] = true
		ok(SpriteArt.hero(str(c["race"]), str(c["class"]), Color.html(str(c["color"]))) != null and str(c["greet"]) != "", "%s has a figure and something to say" % c["name"])
	ok(trades.size() > 40, "they are not the same few (%d)" % trades.size())
	var d := _dyn()
	for id in _some(SEED, 12, func(i): return not (FF.spec(i)["captive"] as Dictionary).is_empty()):
		asked += 1
		towns += 0 if FF.home_of(d, id).is_empty() else 1
	ok(towns > asked / 2, "most have a town to go home to (%d of %d)" % [towns, asked])
	var id := str(_some(SEED, 1, func(i): return not (FF.spec(i)["captive"] as Dictionary).is_empty() and FF.treasure_at(d, i) == "guardian", 60)[0])
	var sb := _in(d, id)
	_to(sb, int(FF.spec(id)["captive"]["floor"]))
	var p: Dictionary = GameDungeons.people(d, sb.space)[0]
	ok(str(sb.interior[GameInterior.key(int(p["x"]), int(p["z"]))]) == "person" and _beside(sb, p, "person"), "%s stands there" % p["name"])
	var gold := d.heir.gold
	var die := d.rng.state
	var r := sb.use()
	var town := FF.home_of(d, id)
	ok(bool(r["ok"]) and str(r["text"]).contains(str(p["greet"])) and d.heir.gold > gold, "freed, with thanks: %s" % r["text"])
	ok(str(r["text"]).contains(GameItems.item_name(FF.treasure_id(d, id))), "and tells of what the guardian holds")
	ok(town.is_empty() or (str(r["text"]).contains(str(town["name"])) and not GameFarTravel.record(d, str(town["id"])).is_empty()), "home to the nearest town, which is on the map now")
	ok(d.rng.state == die, "with no die of the dynasty's")
	ok(GameDungeons.people(d, sb.space).is_empty() and str(sb.interior[GameInterior.key(int(p["x"]), int(p["z"]))]) == "floor" and _reach(sb.interior).has(Vector2i(int(p["x"]), int(p["z"]))), "they are gone, and the floor is free")
	ok(GameDungeons.layout(sb.space)["people"].size() == 1 and GameDungeons.people(null, sb.space).size() == 1, "(the floor's own layout is as it was)")
	var back := GameDynasty.from_dict(JSON.parse_string(JSON.stringify(d.to_dict())))
	back.world.year += 500.0
	ok(GameDungeons.people(back, sb.space).is_empty(), "for good, in a save and five hundred years on")
	gold = d.heir.gold
	FF.release(d, sb.space, p)
	ok(d.heir.gold == gold, "nobody is freed twice")
	# what they give goes by the rank
	var order: Array = GameDungeonFloors.data()["tiers"]
	var tiers: Array = FD.data()["ranks"].map(func(k): return order.find(str(k["captive"])))
	ok(tiers == range(tiers.size()).map(func(i): return tiers.slice(0, i + 1).max()) and tiers[-1] > tiers[0], "more from a harder place")


# ---------------------------------------------------------------- the treasures

func test_relics() -> void:
	var most := {}
	var best := {}
	for k in GameData.items:
		var it: Dictionary = GameData.items[k]
		if not it.get("unique", false) or str(it.get("slot", "")) == "" or it.has("subclass"):
			continue
		var sum := 0.0
		for e in it["effects"]:
			sum += float(e["value"])
			for t in range(int(it["tier"]), 5):
				most["%s|%d" % [e["stat"], t]] = maxf(float(most.get("%s|%d" % [e["stat"], t], 0.0)), float(e["value"]))
		var bk := "%s|%d" % [it["slot"], it["tier"]]
		best[bk] = maxf(float(best.get(bk, 0.0)), sum)
	var names := {}
	var slots := {}
	var n := 0
	var worth := {}
	for sd in [5, 77]:
		GameDungeonPlan.use(sd, GameDungeonPlan.CURRENT)
		for id in _some(sd, 150):
			var s := FD.of(id)
			for tier in [1, 2, 3, 4]:
				n += 1
				var rid := GameRelics.make(sd, s, tier)
				var it := GameItems.item_def(rid)
				if it.is_empty() or str(it["name"]).contains("{") or not str(it["description"]).contains(str(s["name"])) or int(it["tier"]) != tier or not it["unique"] or rid != GameRelics.make(sd, s, tier):
					ok(false, "%s is no treasure" % rid)
					continue
				var sum := 0.0
				for e in it["effects"]:
					sum += float(e["value"])
					if float(e["value"]) > float(most.get("%s|%d" % [e["stat"], tier], INF)) + 0.0001:
						ok(false, "%s gives more %s than any unique thing of tier %d" % [it["name"], e["stat"], tier])
				if sum > float(best.get("%s|%d" % [it["slot"], tier], INF)) + 0.0201:   # (rounded to the hundredth, each)
					ok(false, "%s is better than the best unique %s of tier %d (%.2f)" % [it["name"], it["slot"], tier, sum])
				worth["%s|%d" % [it["slot"], tier]] = maxf(float(worth.get("%s|%d" % [it["slot"], tier], 0.0)), sum)
				slots[it["slot"]] = int(slots.get(it["slot"], 0)) + 1
				if tier == 1:
					names[str(it["name"])] = int(names.get(str(it["name"]), 0)) + 1
				if (str(it["slot"]) == "weapon") != GameFeats.has_weapon_kind(GameFeats.weapon_kind(rid)):
					ok(false, "%s: a weapon has its kind (%s)" % [rid, GameFeats.weapon_kind(rid)])
				if ItemIcon.texture(rid) == null or (str(it["slot"]) != "trinket" and GameRelics.look(rid).is_empty()):
					ok(false, "%s has no look" % rid)
	ok(n == 1200 and slots.size() == 3, "%d made, of every slot %s" % [n, str(slots)])
	ok(names.size() > 290, "hardly two of a name in three hundred (%d)" % names.size())
	for slot in ["weapon", "armor", "trinket"]:
		ok(range(2, 5).all(func(t): return worth["%s|%d" % [slot, t]] > worth["%s|%d" % [slot, t - 1]]), "a later Age's %s is better" % slot)
	var good := GameRelics.make(77, FD.of(str(_some(77, 1)[0])), 4)
	var p := good.split(":")
	for i in range(1, 7):
		var q := p.duplicate()
		q[i] = "nonsense"
		ok(GameItems.item_def(":".join(q)).is_empty(), "an id with a bad part %d is nothing" % i)
	for bad in ["relic:", "relic:sword", good + ":x", good.trim_suffix("4") + "9", good.trim_suffix("4") + "-1", good.trim_suffix("4") + "04"]:
		ok(GameItems.item_def(bad).is_empty(), "'%s' is nothing" % bad)


## One held by a guardian: taken once, and then a thing like any other of the family's.
func test_treasure() -> void:
	var share := 0
	var behind := 0
	var ranks := {}
	var all := _wide(600)
	for id in all:
		if str(FF.spec(id)["treasure"]) == "guardian":
			share += 1
			ranks[int(FD.of(id)["rank"])] = true
		behind += 1 if str(FF.spec(id)["treasure"]) == FF.LOCK else 0
	ok(share > 10 and share + behind < all.size() / 5 and ranks.keys().min() >= 2 and behind > 3, "few hold one: %d guardians, none under hard (ranks %s), and %d locked rooms, of %d" % [share, str(ranks.keys()), behind, all.size()])
	print("  treasures: %d with guardians, %d behind locks, of %d" % [share, behind, all.size()])
	var d := _dyn()
	var id := str(_some(SEED, 1, func(i): return FF.treasure_at(d, i) == "guardian", 60)[0])
	var sb := _in(d, id)
	_to(sb, GameDungeonFloors.count(id))
	var want := FF.treasure_id(d, id)
	for turn in 2:
		var chief: Array = GameDungeons.inhabitants(d, sb.space).filter(func(a): return a.get("guardian", false))
		ok(chief.size() == 1, "the guardian is there")
		var g := GameDungeonFloors.guardian(d, id, str(chief[0]["key"]))
		var a := GameBehaviour.new_agent(9000 + turn, str(chief[0]["creature"]), sb.heir_point().x + 0.5, sb.heir_point().y)
		a.merge({"key": chief[0]["key"], "room": chief[0]["room"], "boss": true, "guardian": true, "mode": "chase"}, true)
		sb.denizens = [a]
		ok(sb._dungeon_contact() and d.battle.enemies.size() == 1 + int(FD.rank(id)["fight"]["guards"]) and str(d.battle.enemies[0]["name"]) == str(g["name"]), "%s fights with %d beside it" % [g["name"], d.battle.enemies.size() - 1])
		for q in d.battle.enemies:
			q["hp"] = 0
		d.battle.result = "victory"
		d.finish_battle()
		sb.after_fight()
		ok(d.heir.inventory.count(want) == 1, "the treasure is the heir's, once (%d)" % turn)
		d.world.year += 50.0
	ok(sb.log.any(func(l): return str(l["text"]).contains(GameItems.item_name(want))), "and is told of")
	# worn, kept, sold
	var h := d.heir
	var slot := GameItems.slot_of(want)
	GameItems.equip(d, want)
	ok(GameItems.equipped(h, slot) == want, "it is worn")
	var stat: Dictionary = GameItems.item_def(want)["effects"][0]
	ok(h.trait_total(str(stat["stat"])) >= float(stat["value"]) - 0.0001, "and does what it says")
	ok(GameWear.is_heirloom(want), "it does not wear out like common gear")
	ok(SpriteArt.gear_of(h).has(slot) or slot == "trinket", "and shows on the figure")
	ok(SpriteArt.figure(h) != null, "(a figure)")
	var back := GameDynasty.from_dict(JSON.parse_string(JSON.stringify(d.to_dict())))
	ok(GameItems.equipped(back.heir, slot) == want and FF.treasure_at(back, id) == "", "in a save too, and gone from its dungeon")
	ok(GameItems.sell_price(d, want) > 0 and not GameItems.shops_here(d).is_empty(), "a shop has a price for it")
	h.equipment.erase(slot)
	h.inventory.append(want)
	var gold := h.gold
	GameItems.sell(d, want)
	ok(not GameItems.owns(h, want) and h.gold > gold, "and buys it")
	ok(FF.treasure_at(d, id) == "", "which does not put it back")


# ---------------------------------------------------------------- the guardians

func test_guardians() -> void:
	var d := _dyn(30)
	d.heir.level = 20
	var worth: Array = []
	var ranks: Array = FD.data()["ranks"]
	for k in ranks.size():
		var id := str(_some(SEED, 1, func(i): return int(FD.of(i)["rank"]) == k)[0])
		var g := GameDungeonFloors.guardian(d, id, "x")
		var b := d.start_champion(str(g["creature"]), int(g["level"]), g["lair"])
		var f: Dictionary = ranks[k]["fight"]
		var foe: Dictionary = b.enemies[0]
		ok(b.enemies.size() == 1 + int(f["guards"]) and str(foe["champion"]) == "far_" + str(ranks[k]["id"]), "%s: a guardian and %d more" % [ranks[k]["id"], int(f["guards"])])
		var pair: Array = []
		for c in GameDungeons.inhabitants(d, GameDungeonFloors.last(id)).filter(func(h): return not h.has("guardian")):
			pair.append(float(d.foe_for(str(c["creature"]), int(g["level"]))["max_hp"]))
		var strong: float = b.enemies.reduce(func(s, e): return s + float(e["max_hp"]), 0.0)
		ok(pair.is_empty() or strong > pair.reduce(func(s, x): return s + x, 0.0) / pair.size() * 2.2, "%s: more to it than an ordinary pair of its floor" % ranks[k]["id"])
		ok(not GameVariety.phases_of(foe).is_empty() and GameVariety.intro(b)["epithet"] == f["epithet"] and GameVariety.is_great(foe), "it changes as it weakens, and the title card names it")
		worth.append(float(foe["xp"]) / float(foe["level"]))
		var text := JSON.stringify(d.to_dict())
		var back := GameDynasty.from_dict(JSON.parse_string(text))
		ok(back.battle == null or (str(back.battle.enemies[0].get("champion", "")) == str(foe["champion"]) and not GameVariety.phases_of(back.battle.enemies[0]).is_empty()), "a fight saved half way goes on")
		var tries := 0
		while not b.is_over() and tries < 200:
			tries += 1
			d.heir.hp = 100000   # (a level 20 heir in nothing may fall to one round of the hardest: this asks only whether running works)
			b.flee()
		ok(b.result == "fled", "and one can always run (%s after %d)" % [b.result, tries])
		d.battle = null
		d.state = "life"
	ok(worth[-1] > worth[0], "a harder one is worth more")
	# the six's are what they were: one of the lesser champions, alone
	for id in GameDungeonFloors.data()["dungeons"]:
		var g := GameDungeonFloors.guardian(d, str(id), "x")
		if g.is_empty():
			continue
		ok((g["lair"] as Dictionary).keys() == ["rank", "legend", "name", "key", "roll"], "%s: nothing of the far ones' in it" % id)
		var b := d.start_champion(str(g["creature"]), int(g["level"]), g["lair"])
		ok(b.enemies.size() == 1 and str(b.enemies[0]["champion"]) == "lesser" and GameWorldLegends.phases("lesser").is_empty(), "%s: its guardian stands alone, as it did" % id)
		d.battle = null
		d.state = "life"


# ---------------------------------------------------------------- what lives there

func test_dwellers() -> void:
	var d := _dyn(1)
	var by := {}
	var lives := {}
	for id in _wide(400):
		var s := FD.of(id)
		var k := "%s|%s" % [s["biome"], s["like"]]
		if by.has(k):
			continue
		var kinds := {}
		for role in GameDungeons.row(id)["roles"]:
			for row in FD._here(id, GameDungeons.row(id)["roles"][role].get("foes", {}).get("pool", []), 1):
				kinds[str(row["id"])] = true
				lives[str(row["id"])] = true
		by[k] = kinds.size()
		ok(kinds.size() >= 6, "%s in the first Age: %d kinds" % [k, kinds.size()])
	ok(by.size() > 15, "%d sorts of dungeon looked at" % by.size())
	var met := {}
	for id in _wide(60):
		for f in range(1, GameDungeonFloors.count(id) + 1):
			for h in GameDungeons.inhabitants(d, GameDungeonFloors.space_of(id, f)):
				met[str(h["creature"])] = int(met.get(str(h["creature"]), 0)) + 1
	ok(met.size() >= 12, "and as many are met: %s" % str(met))
	var deep := GameData.creatures.filter(func(c): return c.get("deep", false)).map(func(c): return str(c["id"]))
	ok(deep.size() == 5 and deep.all(func(c): return lives.has(c)) and deep.any(func(c): return met.has(c)), "the deep's own among them")
	ok(not GameSpawn.wild().any(func(c): return str(c["id"]) in deep), "which no hunt, event or spawn table draws")
	for gen in [1, 200]:
		var e := _dyn(gen)
		ok(not GameData.creatures.any(func(c): return str(c["id"]) in deep and GameEvents._in_era(e, c)), "nor an event of generation %d" % gen)
	for id in GameDungeonFloors.data()["dungeons"]:
		ok(not JSON.stringify(GameDungeons.row(str(id))).contains("cave_bat"), "%s has none of them" % id)


# ---------------------------------------------------------------- the marks kept for good

func test_marks() -> void:
	var d := _dyn()
	var most := int(FD.setting("marks_max"))
	var keep := int(FD.setting("kept_max"))
	for i in keep + 40:
		d.world.year += 0.01
		var place := "far:%d:9:dungeon:0" % i
		if not FF.gone(d, place, FF.FREED):
			FF._keep(d, place, FF.FREED)
			FF._keep(d, place, FF.TAKEN)
		for j in 20:
			GameDungeons.mark(d, "o", place, "f1_1#%d" % j)
	ok(FF.kept(d.dungeon_marks, FF.FREED) == keep and FF.kept(d.dungeon_marks, FF.TAKEN) == keep and d.dungeon_marks.size() <= most + 1, "%d of each are remembered, in %d marks" % [keep, d.dungeon_marks.size()])
	ok(GameDungeons.is_marked(d, FF.TAKEN, "far:0:9:dungeon:0", "relic") and GameDungeons.is_marked(d, "o", "far:%d:9:dungeon:0" % (keep + 39), "f1_1#19"), "the oldest treasure and the newest chest both")
	var id := str(_some(SEED, 1, func(i): return FF.treasure_at(_fresh(), i) != "")[0])
	ok(FF.gone(d, id, FF.FREED) and FF.treasure_at(d, id) == "", "past that no more are met, so none can come twice")
	var back := GameDungeons.load_marks(JSON.parse_string(JSON.stringify(d.dungeon_marks)))
	ok(back.size() == d.dungeon_marks.size() and FF.kept(back, FF.TAKEN) == keep, "a save holds them all")
	var big := {}
	for i in 3000:
		big["x:far_%d_0_dungeon_0:relic" % i] = float(i)
		big["c:far_%d_0_dungeon_0:captive" % i] = float(i)
	big["x:far_1_0_dungeon_0"] = 4.0
	big["z:far_1_0_dungeon_0:relic"] = 4.0
	var read := GameDungeons.load_marks(big)
	ok(read.size() == 2 * keep and read.has("x:far_2999_0_dungeon_0:relic"), "a file with more is held to it (%d)" % read.size())
	ok(not _dyn().to_dict().has("dungeon_marks"), "and nothing is saved until something is done")


func _fresh() -> GameDynasty:
	if _clean == null:
		_clean = _dyn()
	return _clean


var _clean: GameDynasty = null
