## The life the creatures of the open world's ground live of their own (core, no UI; rules in data/creatures/life.json, drawn by
## ui/play/beast_art.gd). Three things, over GameBehaviour.step_all:
## BRAWLS: natural enemies who see each other go at it, trade blows by their levels, and one runs or falls. One in a brawl notices the heir
## late; one hurt by it begins the real fight with less health and is worth that much less (`meet`). The heir is given nothing for what falls
## but, now and then, one piece of what it was made of.
## SLEEP: creatures of the day by night, nocturnal ones by day, in place. A noise wakes them (`_noises`).
## PACKS: the strongest of a swarm leads (`led`, `leader`); the rest keep by it, hunt with it, and lose heart when it is beaten or runs.
## `step` is what GameSandbox.step calls: it moves those who sleep, brawl or have lost heart itself and hands the others to step_all. Only
## creatures `born` here live like this; any other (a test's, a quest's, the sea's) goes straight to step_all, as ever. A creature a town's guards are after
## is theirs. Runtime only: it is all keys of the agents and `GameSandbox.beasts`, never saved; throws are keyed hashes, never the dynasty's dice.
## Run: godot --headless --path . -s res://tests/test_game_beast_life.gd
class_name GameBeastLife
extends RefCounted

const PATH := "res://data/creatures/life.json"
const CALM := ["idle", "wander", "return", "herd"]   # the modes of one that is after nobody

static var _cache: Dictionary = {}
static var _feuds: Dictionary = {}    # id -> {id: "rivals", "hunts" (the first the second) or "hunted"}
static var _kinds: Dictionary = {}    # id -> {sleeps, fearless, pack}
static var looks := 0                 # looks from one creature to another so far (tests: the work of a step)


static func data() -> Dictionary:
	if _cache.is_empty():
		_cache = GameData.load_json(PATH)
		reset()
	return _cache


## Forgets what was made of the data (a test that has changed it).
static func reset() -> void:
	_feuds = {}
	_kinds = {}


static func _f(key: String) -> float:
	return float(data()["feuds"][key])


static func _b(key: String) -> float:
	return float(data()["brawl"][key])


static func _s(key: String) -> float:
	return float(data()["sleep"][key])


static func _p(key: String) -> float:
	return float(data()["pack"][key])


static func text(key: String, vals: Dictionary = {}) -> String:
	return str(data()["text"][key]).format(vals)


static func _u(sb: GameSandbox, parts: Array) -> float:
	return float(absi(hash([sb.d.seed_value, "beast"] + parts)) % 1000003) / 1000003.0


static func _at(a: Dictionary) -> Vector2:
	return Vector2(float(a["x"]), float(a["z"]))


static func _level(a: Dictionary) -> float:
	return maxf(1.0, float(GameSandbox.level_of(a)))


static func _name(a: Dictionary) -> String:
	return str(GameCombat.creature_def(str(a["id"])).get("name", a["id"])).to_lower()


# ---------------------------------------------------------------- what a kind is like

## {sleeps: "night", "day" or "" (never), fearless, pack} of a creature's kind.
static func kind(id: String) -> Dictionary:
	data()
	if not _kinds.has(id):
		var def := GameCombat.creature_def(id)
		var tags: Array = GameBehaviour.tags_of(id) + (def.get("tags", []) as Array)
		var never: bool = id in data()["sleep"]["never"] or tags.any(func(t): return t in data()["sleep"]["never"]) or "swimmer" in tags or bool(def.get("boss", false))
		_kinds[id] = {"sleeps": "" if never else ("day" if "nocturnal" in tags else "night"), "fearless": tags.any(func(t): return t in data()["brawl"]["fearless"]), "pack": "pack" in tags}
	return _kinds[id]


static func _members(who: String) -> Array:
	return (data()["feuds"]["groups"] as Dictionary).get(who, [who])


## What `a`'s kind is to `b`'s: "rivals", "hunts", "hunted", or "" for nothing.
static func feud(a: String, b: String) -> String:
	data()
	if _feuds.is_empty():
		for p in data()["feuds"]["pairs"]:
			for x in _members(str(p["a"])):
				for y in _members(str(p["b"])):
					_feuds[x] = _feuds.get(x, {})
					_feuds[y] = _feuds.get(y, {})
					_feuds[x][y] = str(p["how"])
					_feuds[y][x] = "rivals" if str(p["how"]) == "rivals" else "hunted"
	return str((_feuds.get(a, {}) as Dictionary).get(b, ""))


## A creature the ground has just brought (GameSandbox.refresh): it lives a life of its own from here on.
static func born(sb: GameSandbox, a: Dictionary) -> void:
	a["life"] = true
	a["sleeper"] = _u(sb, ["sleeper", floori(float(a["home_x"])), floori(float(a["home_z"]))]) < _s("share")


static func lives(a: Dictionary) -> bool:
	return bool(a.get("life", false))


static func asleep(a: Dictionary) -> bool:
	return str(a["mode"]) == "sleep"


## Whether this is the hour a creature sleeps at.
static func bedtime(a: Dictionary, night: bool) -> bool:
	return bool(a.get("sleeper", false)) and str(kind(str(a["id"]))["sleeps"]) == ("night" if night else "day")


## From how near one asleep notices the heir: by touch alone while they sneak.
static func hears(sb: GameSandbox) -> float:
	return float(GameSneak.data()["sneak"]["touch_tiles"]) if sb.sneaking else _s("near")


## The share of its sight one has for the heir: less while it brawls.
static func eye(a: Dictionary) -> float:
	return _b("share") if str(a["mode"]) == "brawl" else 1.0


# ---------------------------------------------------------------- the tick

## One tick of every creature of the open world (`view`: GameBehaviour.step_all's): the list after it.
static func step(sb: GameSandbox, view: Dictionary) -> Array:
	var list := sb.creatures
	var tick := sb.tick
	if not list.any(lives):
		sb.beasts["from"] = sb.heir
		return GameBehaviour.step_all(list, view, sb.d.seed_value, tick)
	var by := {}
	for a in list:
		by[int(a["uid"])] = a
	var c := {"sb": sb, "view": view, "by": by, "fallen": {}, "guarded": sb.d.town_alarm.get("foes", {}), "night": bool(view.get("night", false)), "shut": GameWalls.shut_now(sb.d)}
	for a in list:
		if bool(a.get("leader", false)) and str(a["mode"]) == "flee":
			scatter(sb, [int(a["uid"])], _fled_from(a))
	if tick % int(_f("look_ticks")) == 0:
		_packs(c)
		_quarrels(c)
	c["noises"] = _noises(c)
	sb.beasts["from"] = sb.heir
	var rest: Array = []
	for a in list:
		if not lives(a) or not _own(c, a):
			rest.append(a)
	if rest.size() < list.size() or list.any(func(a): return a.has("led")):
		view["lead"] = _leads(c, rest)
	var moved := {}
	if not rest.is_empty():
		for a in GameBehaviour.step_all(rest, view, sb.d.seed_value, tick):
			moved[int(a["uid"])] = a
			if lives(a) and str(a["mode"]) not in CALM:
				a["up"] = tick + int(_s("awake_ticks"))
	var out: Array = []
	for a in list:
		var uid := int(a["uid"])
		if (c["fallen"] as Dictionary).has(uid):
			_fell(c, a, c["fallen"][uid])
			continue
		var now: Dictionary = moved.get(uid, a)
		if lives(now) and float(now["hp"]) < 1.0 and str(now["mode"]) != "brawl":
			now["hp"] = minf(1.0, float(now["hp"]) + _b("mend"))
		out.append(now)
	return out


## Moves a creature that sleeps, brawls or has lost heart: false when it is none of these and step_all has it.
static func _own(c: Dictionary, a: Dictionary) -> bool:
	var sb: GameSandbox = c["sb"]
	var mode := str(a["mode"])
	if _is_guarded(c, a):
		if mode == "brawl" or a.has("shaken"):
			_free(sb, a)
		elif mode == "sleep":
			_wake(sb, a)
		return false
	if a.has("shaken"):
		return _cower(c, a)
	if a.has("foe"):
		if mode != "brawl":   # (smoke or a ward has driven it off)
			_free(sb, a, mode)
			return false
		if _sees_heir(c, a):
			var foe: Dictionary = c["by"].get(int(a["foe"]), {})
			_free(sb, a)
			if not foe.is_empty() and int(foe.get("foe", -1)) == int(a["uid"]):
				_free(sb, foe)
			return false
		_brawl(c, a)
		return true
	if mode == "sleep":
		if not _stirs(c, a):
			return true
		_wake(sb, a)
		return false
	if mode in CALM and bedtime(a, bool(c["night"])) and sb.tick >= int(a.get("up", 0)) and not _stirs(c, a):
		a["mode"] = "sleep"
		a["target"] = {}
		return true
	return false


## A creature a town's guards have in hand: it is not for this file to move.
static func _is_guarded(c: Dictionary, a: Dictionary) -> bool:
	return str((c["guarded"] as Dictionary).get(int(a["uid"]), {}).get("state", "")) in ["seen", "fight", "driven"]


## Whether a creature that is not hunting has the heir within what it notices now (GameSneak has the distances) and in sight.
static func _sees_heir(c: Dictionary, a: Dictionary) -> bool:
	var sb: GameSandbox = c["sb"]
	if ((c["view"] as Dictionary).get("targets", []) as Array).is_empty() or (str(a["mode"]) == "brawl" and not bool(GameBehaviour.params(str(a["id"]))["hostile"])):
		return false
	var way := sb.heir_point() - _at(a)
	if way.length() > (maxf(_s("near"), 0.0) if asleep(a) else GameBehaviour.sight_now(str(a["id"]), bool(c["night"]))):
		return false
	if not c.has("mult"):
		c["mult"] = GameSneak.mult(sb)
	return way.length() <= GameSneak.reach_of(sb, a, float(c["mult"]), way) and GameSneak.sees(sb, a, sb.heir_point(), bool(c["shut"]))


# ---------------------------------------------------------------- sleep

## What is loud just now: [[where, how many tiles off it wakes one], ...].
static func _noises(c: Dictionary) -> Array:
	var sb: GameSandbox = c["sb"]
	var out: Array = []
	if sb.beasts.get("from", sb.heir) != sb.heir and not GameBoat.aboard(sb.d):
		if not GameMount.mounted(sb.d).is_empty():
			out.append([sb.heir_point(), _s("ride")])
		elif sb.hurry:
			out.append([sb.heir_point(), _s("run")])
	var din: Dictionary = sb.beasts.get("din", {})
	if not din.is_empty():
		out.append([Vector2(float(din["x"]), float(din["z"])), _s("fight")])
		sb.beasts.erase("din")
	for a in sb.creatures:
		if str(a["mode"]) == "brawl" and sb.tick - int(a.get("hit", -100)) <= int(_b("blow_ticks")):
			out.append([_at(a), _b("heard")])
	return out


## Whether something wakes a sleeper, or keeps one up who would lie down.
static func _stirs(c: Dictionary, a: Dictionary) -> bool:
	var sb: GameSandbox = c["sb"]
	if asleep(a) and not bedtime(a, bool(c["night"])):
		return true
	var at := _at(a)
	for n in c["noises"]:
		if at.distance_to(n[0]) <= float(n[1]):
			return true
	if a.has("led") or bool(a.get("leader", false)):
		var lead := int(a.get("led", a["uid"]))
		for o in sb.creatures:
			if str(o["mode"]) in GameBehaviour.HUNTS and int(o.get("led", o["uid"])) == lead:
				return true
	return _sees_heir(c, a) if asleep(a) else false


static func _wake(sb: GameSandbox, a: Dictionary) -> void:
	a["mode"] = "idle"
	a["up"] = sb.tick + int(_s("awake_ticks"))


# ---------------------------------------------------------------- packs

## Who leads whom: of each swarming kind the highest level first, with all within `radius` of it; then the rest the same way.
static func _packs(c: Dictionary) -> void:
	var kinds := {}
	for a in (c["sb"] as GameSandbox).creatures:
		if not lives(a):
			continue
		a.erase("led")
		a.erase("leader")
		if bool(kind(str(a["id"]))["pack"]) and not a.has("shaken") and str(a["mode"]) != "dead" and not _is_guarded(c, a):
			kinds[a["id"]] = kinds.get(a["id"], [])
			kinds[a["id"]].append(a)
	for id in kinds:
		var left: Array = kinds[id]
		left.sort_custom(func(p, q): return _level(p) > _level(q) or (_level(p) == _level(q) and int(p["uid"]) < int(q["uid"])))
		while left.size() > 1:
			var first: Dictionary = left.pop_front()
			var alone: Array = []
			for m in left:
				if _at(m).distance_to(_at(first)) > _p("radius"):
					alone.append(m)
					continue
				first["leader"] = true
				m["led"] = int(first["uid"])
				m["home_x"] = first["home_x"]
				m["home_z"] = first["home_z"]
				m["sleeper"] = first["sleeper"]
			left = alone


## What step_all is told of those who follow a leader: {uid: {x, z, keep, hunt (what the leader is after, or {})}}.
static func _leads(c: Dictionary, who: Array) -> Dictionary:
	var out := {}
	for a in who:
		var first: Dictionary = c["by"].get(int(a.get("led", -1)), {})
		if not first.is_empty():
			out[int(a["uid"])] = {"x": float(first["x"]), "z": float(first["z"]), "keep": _p("keep"), "hunt": first["target"] if str(first["mode"]) in GameBehaviour.HUNTS else {}}
	return out


static func _fled_from(a: Dictionary) -> Vector2:
	var t: Dictionary = a.get("target", {})
	return _at(a) if t.is_empty() else Vector2(float(t["x"]), float(t["z"]))


## Those led by any of `leaders` (uids) lose heart and run from `from`.
static func scatter(sb: GameSandbox, leaders: Array, from: Vector2) -> void:
	var any := false
	for a in sb.creatures:
		if int(a.get("led", -1)) in leaders:
			lose_heart(sb, a, from, int(_p("lost_ticks")))
			any = true
	for a in sb.creatures:
		if int(a["uid"]) in leaders:
			a.erase("leader")
	if any:
		_tell(sb, "scattered", {})


static func lose_heart(sb: GameSandbox, a: Dictionary, from: Vector2, ticks: int) -> void:
	_free(sb, a, "flee")
	a.erase("led")
	a.erase("leader")
	a["shaken"] = sb.tick + ticks
	a["from"] = from


## One that has lost heart: it runs until it is well away, keeps out of the heir's way, and sets on nobody. False once it is itself again.
static func _cower(c: Dictionary, a: Dictionary) -> bool:
	var sb: GameSandbox = c["sb"]
	if sb.tick >= int(a["shaken"]):
		a.erase("shaken")
		a.erase("from")
		a["mode"] = "idle"
		return false
	var me := sb.heir_point()
	var from: Vector2 = me if _at(a).distance_to(me) < _p("run_tiles") * 0.5 else a["from"]
	if _at(a).distance_to(from) >= _p("run_tiles"):
		a["mode"] = "idle"
		return true
	var to := GameBehaviour.drive_from(a, from, c["view"], 1.1)
	a["mode"] = "flee"
	_put(a, _at(to))
	return true


static func _put(a: Dictionary, to: Vector2) -> void:
	if to.distance_to(_at(a)) > 0.001:
		a["heading"] = (to - _at(a)).angle()
	a["x"] = to.x
	a["z"] = to.y


# ---------------------------------------------------------------- brawls

## Looks for two that cannot abide each other, near enough to see it.
static func _quarrels(c: Dictionary) -> void:
	var sb: GameSandbox = c["sb"]
	var free: Array = []
	for a in sb.creatures:
		if lives(a) and str(a["mode"]) in CALM + ["sleep"] and not a.has("shaken") and sb.tick >= int(a.get("peace", 0)) and float(a["hp"]) >= _f("hp_least") and not _is_guarded(c, a):
			free.append(a)
	for i in free.size():
		for j in range(i + 1, free.size()):
			var a: Dictionary = free[i]
			var b: Dictionary = free[j]
			var how := feud(str(a["id"]), str(b["id"]))
			if how == "":
				continue
			if how == "hunted" or (how == "rivals" and asleep(a)):   # `a` is the one who starts it
				var was := a
				a = b
				b = was
			if asleep(a) or a.has("foe") or (b.has("foe") and how == "rivals"):
				continue
			var see := GameBehaviour.sight_now(str(a["id"]), bool(c["night"])) * float((c["view"] as Dictionary).get("sight_mult", 1.0)) * _f("see")
			if _at(a).distance_to(_at(b)) > see or _u(sb, ["feud", mini(int(a["uid"]), int(b["uid"])), maxi(int(a["uid"]), int(b["uid"]))]) >= _f("chance"):
				continue
			looks += 1
			if GameSneak.clear(sb.d, _at(a), _at(b), bool(c["shut"]), sb.sight_land):
				_set_on(c, a, b)
				_tell(sb, "met" if how == "rivals" else "hunted", {"a": _name(a), "b": _name(b)}, a)


## `a` goes for `b`, and the pack of either with it.
static func _set_on(c: Dictionary, a: Dictionary, b: Dictionary) -> void:
	for side in [[a, b], [b, a]]:
		for o in (c["sb"] as GameSandbox).creatures:
			var mate: bool = int(o["uid"]) == int(side[0]["uid"]) or (o.has("led") or bool(o.get("leader", false))) and int(o.get("led", o["uid"])) == int((side[0] as Dictionary).get("led", side[0]["uid"]))
			if mate and not o.has("foe") and not o.has("shaken") and (str(o["mode"]) in CALM or (int(o["uid"]) == int(b["uid"]) and asleep(o))) and not _is_guarded(c, o):
				o["foe"] = int(side[1]["uid"])
				o["mode"] = "brawl"
				o["target"] = {}
				o["out"] = 0
				o["on"] = 0


## A creature is out of its brawl (or no longer afraid), and leaves everyone in peace for a while.
static func _free(sb: GameSandbox, a: Dictionary, mode: String = "idle") -> void:
	for k in ["foe", "out", "on", "shaken", "from", "nerve"]:
		a.erase(k)
	a["mode"] = mode
	a["peace"] = sb.tick + int(_f("calm_ticks"))
	a["up"] = sb.tick + int(_s("awake_ticks"))


## Whom a creature in a brawl is at: its foe, or, that one gone, another who is at it. {} for nobody.
static func _foe_of(c: Dictionary, a: Dictionary) -> Dictionary:
	var gone: Dictionary = c["fallen"]
	var b: Dictionary = c["by"].get(int(a["foe"]), {})
	if not b.is_empty() and not gone.has(int(b["uid"])) and not b.has("shaken"):
		return b
	for o in (c["sb"] as GameSandbox).creatures:
		if int(o.get("foe", -1)) == int(a["uid"]) and not gone.has(int(o["uid"])):
			a["foe"] = int(o["uid"])
			return o
	return {}


static func _brawl(c: Dictionary, a: Dictionary) -> void:
	var sb: GameSandbox = c["sb"]
	if (c["fallen"] as Dictionary).has(int(a["uid"])):
		return
	var b := _foe_of(c, a)
	a["on"] = int(a["on"]) + 1
	if b.is_empty() or int(a["on"]) > int(_b("most_ticks")) or int(a["out"]) > int(_b("chase_ticks")):
		_free(sb, a)
		return
	var p := GameBehaviour.params(str(a["id"]))
	var way := _at(b) - _at(a)
	var prey: bool = bool(p["skittish"])
	if prey:
		_put(a, _at(GameBehaviour.drive_from(a, _at(b), c["view"], 1.1)))
		a["mode"] = "brawl"
	elif way.length() > _b("touch"):
		_put(a, GameBehaviour._move(_at(a), way.normalized(), minf(float(p["speed"]), way.length() - _b("touch") * 0.8), bool(p["flier"]), GameBehaviour._ground_of(p, c["view"]), true))
	if way.length() > _b("touch"):
		a["out"] = int(a["out"]) + 1
		return
	a["out"] = 0
	if prey:
		return
	if way.length() > 0.01:
		a["heading"] = way.angle()
	if (sb.tick + int(a["uid"]) * 2) % int(_b("blow_ticks")) != 0:
		return
	a["hit"] = sb.tick   # it strikes, whether or not it lands
	var ratio := _level(a) / _level(b)
	if _u(sb, ["land", a["uid"], sb.tick]) >= clampf(_level(a) / (_level(a) + _level(b)), _b("odds_least"), 1.0 - _b("odds_least")):
		return
	b["hp"] = float(b["hp"]) - _b("blow") * clampf(sqrt(ratio), 1.0 / _b("apart"), _b("apart")) * (1.0 + (_u(sb, ["weight", a["uid"], sb.tick]) * 2.0 - 1.0) * _b("luck"))
	b["struck"] = sb.tick
	if float(b["hp"]) <= 0.0:
		c["fallen"][int(b["uid"])] = a
		_cry(sb, b, true)
		return
	_cry(sb, b, false)
	if float(b["hp"]) < _b("run_hp") and not b.has("nerve") and not bool(kind(str(b["id"]))["fearless"]):
		b["nerve"] = true   # (one throw, once)
		if _u(sb, ["runs", b["uid"], sb.tick]) < _b("runs"):
			var led := bool(b.get("leader", false))
			lose_heart(sb, b, _at(a), int(_b("run_ticks")))
			_tell(sb, "ran", {"a": _name(a), "b": _name(b)}, b)
			if led:
				scatter(sb, [int(b["uid"])], _at(a))


## A creature has fallen to another: its pack loses heart, and it may leave a small thing.
static func _fell(c: Dictionary, b: Dictionary, a: Dictionary) -> void:
	var sb: GameSandbox = c["sb"]
	_tell(sb, "fell", {"a": _name(a), "b": _name(b)}, b)
	if bool(b.get("leader", false)):
		scatter(sb, [int(b["uid"])], _at(a))
	sb.rest_until = maxf(sb.rest_until, sb.d.world_seconds + _b("rest_seconds"))
	var gone: Array = sb.beasts.get("fallen", [])
	gone.append({"id": str(b["id"]), "x": float(b["x"]), "z": float(b["z"]), "at": sb.tick})
	sb.beasts["fallen"] = gone
	_leave(sb, b)


## One piece of the first material a fallen creature's kind is made of, now and then and so many times a day.
static func _leave(sb: GameSandbox, b: Dictionary) -> void:
	var d := sb.d
	var day := GameDay.day_number(d)
	if int(d.beast_finds.get("day", -1)) != day:
		d.beast_finds = {"day": day, "n": 0}
	var made: Array = (GameCraft.data()["drops"] as Dictionary).get(str(b["id"]), {}).get("materials", [])
	if made.is_empty() or int(d.beast_finds["n"]) >= int(_b("finds_a_day")) or _u(sb, ["find", b["uid"], day]) >= _b("find_chance"):
		return
	if GameDrops.leave(d, {"kind": "material", "mats": {str(made[0]["material"]): 1}}, _at(b), sb._drop_ok):
		d.beast_finds["n"] = int(d.beast_finds["n"]) + 1
		_tell(sb, "find", {"b": _name(b)}, b)


static func _tell(sb: GameSandbox, key: String, vals: Dictionary, a: Dictionary = {}) -> void:
	if a.is_empty() or GameWeatherFx.seen_by_heir(sb.d, sb.heir_point(), float(a["x"]), float(a["z"])):
		sb.log.append({"kind": "beast", "text": text(key, vals)})


static func _cry(sb: GameSandbox, a: Dictionary, dying: bool) -> void:
	if dying or sb.tick - int(sb.beasts.get("cried", -1000)) >= int(_b("cry_ticks")):
		sb.beasts["cried"] = sb.tick
		sb.beasts["cry"] = {"id": str(a["id"]), "x": float(a["x"]), "z": float(a["z"]), "dying": dying}


## The last cry of a creature struck in a brawl, once: {id, x, z, dying}, or {}.
static func take_cry(sb: GameSandbox) -> Dictionary:
	var out: Dictionary = sb.beasts.get("cry", {})
	sb.beasts.erase("cry")
	return out


# ---------------------------------------------------------------- the heir's own fights

## The heir's fight with some of them has begun (`gone`, in the order of its foes): one hurt has the health it has left and is worth that
## much less, and the leader of a pack that is here is called so. Its strength is its own.
static func meet(sb: GameSandbox, fight: GameBattle, gone: Array) -> void:
	var led: Array = []
	for i in mini(gone.size(), fight.enemies.size()):
		var a: Dictionary = gone[i]
		var foe: Dictionary = fight.enemies[i]
		if not lives(a) or str(foe["id"]) != str(a["id"]):
			continue
		var share := clampf(float(a["hp"]), _b("hp_floor"), 1.0)
		if share < 1.0:
			foe["hp"] = maxi(1, int(round(float(foe["max_hp"]) * share)))
			for k in ["xp", "gold"]:
				if int(foe[k]) > 0:
					foe[k] = maxi(1, int(floor(float(foe[k]) * share)))
		if bool(a.get("leader", false)):
			led.append(int(a["uid"]))
			if not fight.enemies.any(func(e): return str(e.get("elite", "")) == "pack_leader"):   # (GameVariety has named one already)
				foe["name"] = text("lead_name", {"foe": str(foe["name"])})
	sb.beasts["led"] = led


## The heir's fight is over: it was loud, and a pack whose leader fell in it loses heart.
static func after_fight(sb: GameSandbox) -> void:
	var led: Array = sb.beasts.get("led", [])
	sb.beasts.erase("led")
	if sb.space != "world":
		return
	sb.beasts["din"] = {"x": sb.heir_point().x, "z": sb.heir_point().y}
	if not led.is_empty() and sb.d.last_result == "victory":
		scatter(sb, led, sb.heir_point())


# ---------------------------------------------------------------- what the screen shows

## Where a creature stands for the eye: one that has just struck in a brawl leans into it.
static func stance(sb: GameSandbox, a: Dictionary) -> Vector2:
	if str(a.get("mode", "")) != "brawl" or sb.tick != int(a.get("hit", -1)):
		return _at(a)
	return _at(a) + Vector2.from_angle(float(a["heading"])) * float(data()["look"]["lunge"])


## How much larger than its kind it is drawn, and how low (1 upright).
static func size_of(a: Dictionary) -> float:
	return float(data()["look"]["leader_scale"]) if bool(a.get("leader", false)) else 1.0


static func low(a: Dictionary) -> float:
	return float(data()["look"]["sleep_low"]) if str(a.get("mode", "")) == "sleep" else 1.0


## A word on what a creature is about ("" for nothing special), for its name tag.
static func word(a: Dictionary) -> String:
	if not lives(a):
		return ""
	for w in [["asleep", asleep(a)], ["brawling", str(a["mode"]) == "brawl"], ["shaken", a.has("shaken")], ["leading", bool(a.get("leader", false))]]:
		if w[1]:
			return text(str(w[0]))
	return ""


## The marks over them: {uid, id, x, z, sign, struck, scale, low, leader}, `sign` "sleep", "brawl", "shaken" or "leader" (one may have two), `struck`
## ticks since a blow; and "fallen" where one fell a moment ago (`struck` since then).
static func marks(sb: GameSandbox) -> Array:
	var out: Array = []
	if sb.space != "world" or sb.storey() > 0:
		return out
	for a in sb.creatures:
		if not lives(a):
			continue
		var at := stance(sb, a)
		var m := {"uid": a["uid"], "id": str(a["id"]), "x": at.x, "z": at.y, "struck": sb.tick - int(a.get("struck", -1000)), "scale": size_of(a), "low": low(a), "leader": bool(a.get("leader", false))}
		if bool(a.get("leader", false)):
			out.append(m.merged({"sign": "leader"}))
		for s in [["sleep", asleep(a)], ["brawl", str(a["mode"]) == "brawl"], ["shaken", a.has("shaken")]]:
			if s[1]:
				out.append(m.merged({"sign": s[0]}))
	var gone: Array = sb.beasts.get("fallen", [])
	if not gone.is_empty():
		gone = gone.filter(func(g): return sb.tick - int(g["at"]) < int(data()["look"]["fallen_ticks"]))
		sb.beasts["fallen"] = gone
		for g in gone:
			out.append({"uid": -1, "id": g["id"], "x": g["x"], "z": g["z"], "sign": "fallen", "struck": sb.tick - int(g["at"]), "scale": 1.0, "low": 1.0})
	return out


# ---------------------------------------------------------------- the data

static func validate() -> Array:
	return errors(data())


static func errors(dat: Dictionary) -> Array:
	var bad: Array = []
	for part in ["feuds", "brawl", "sleep", "pack", "look", "text"]:
		if typeof(dat.get(part)) != TYPE_DICTIONARY:
			return ["life.json: %s is missing" % part]
	var need := {"feuds": ["chance", "see", "hp_least", "look_ticks", "calm_ticks"],
		"brawl": ["touch", "blow_ticks", "blow", "odds_least", "apart", "luck", "run_hp", "runs", "run_ticks", "chase_ticks", "most_ticks", "share", "hp_floor", "mend", "find_chance", "finds_a_day", "rest_seconds", "heard", "cry_ticks"],
		"sleep": ["share", "near", "run", "ride", "fight", "awake_ticks"], "pack": ["radius", "keep", "lost_ticks", "run_tiles"],
		"look": ["leader_scale", "sleep_low", "lunge", "flash_ticks", "fallen_ticks"]}
	for part in need:
		for k in need[part]:
			if not GameLoad.is_num(dat[part].get(k)) or float(dat[part][k]) <= 0.0:
				bad.append("life.json: %s.%s must be a number above 0" % [part, k])
	if not bad.is_empty():
		return bad
	for k in [["feuds", "chance"], ["feuds", "see"], ["feuds", "hp_least"], ["brawl", "blow"], ["brawl", "run_hp"], ["brawl", "runs"], ["brawl", "share"], ["brawl", "hp_floor"], ["brawl", "find_chance"], ["brawl", "luck"], ["sleep", "share"], ["look", "sleep_low"]]:
		if float(dat[k[0]][k[1]]) > 1.0:
			bad.append("life.json: %s.%s is at most 1" % k)
	for k in [["feuds", "look_ticks"], ["brawl", "blow_ticks"], ["brawl", "apart"], ["look", "leader_scale"]]:
		if float(dat[k[0]][k[1]]) < 1.0:
			bad.append("life.json: %s.%s is at least 1" % k)
	if float(dat["brawl"]["odds_least"]) >= 0.5:
		bad.append("life.json: brawl.odds_least is below a half")
	if float(dat["brawl"]["finds_a_day"]) > 5.0:
		bad.append("life.json: brawl.finds_a_day is at most 5, or it is a living to be made")
	if float(dat["brawl"]["rest_seconds"]) < 30.0:
		bad.append("life.json: brawl.rest_seconds is at least 30, or one that fell is back at once")
	if float(dat["pack"]["keep"]) >= float(dat["pack"]["radius"]):
		bad.append("life.json: pack.keep is below pack.radius")
	if float(dat["sleep"]["near"]) <= float(GameSandbox.setting("contact_range")):
		bad.append("life.json: sleep.near is beyond the reach of a creature (sandbox.json contact_range), or nobody would ever need to sneak")
	if typeof(dat["feuds"].get("groups")) != TYPE_DICTIONARY or typeof(dat["feuds"].get("pairs")) != TYPE_ARRAY or typeof(dat["sleep"].get("never")) != TYPE_ARRAY or typeof(dat["brawl"].get("fearless")) != TYPE_ARRAY:
		return bad + ["life.json: feuds needs groups and pairs, sleep.never and brawl.fearless are lists"]
	var ids := {}
	var tags := {}
	GameData.load_all()
	for c in GameData.creatures:
		ids[str(c["id"])] = c
		for t in GameBehaviour.tags_of(str(c["id"])) + (c.get("tags", []) as Array):
			tags[t] = true
	var groups: Dictionary = dat["feuds"]["groups"]
	for g in groups:
		if ids.has(g) or typeof(groups[g]) != TYPE_ARRAY or (groups[g] as Array).is_empty() or (groups[g] as Array).any(func(i): return not ids.has(i)):
			bad.append("life.json: the group '%s' needs a name no creature has and a list of creatures" % g)
	if not bad.is_empty():
		return bad
	var seen := {}
	for p in dat["feuds"]["pairs"]:
		if typeof(p) != TYPE_DICTIONARY or str(p.get("how", "")) not in ["rivals", "hunts"] or str(p.get("about", "")) == "":
			bad.append("life.json: a pair needs a, b, how (rivals or hunts) and an about: %s" % str(p))
			continue
		for x in groups.get(str(p.get("a", "")), [str(p.get("a", ""))]):
			for y in groups.get(str(p.get("b", "")), [str(p.get("b", ""))]):
				var key := "%s+%s" % ([x, y] if x < y else [y, x])
				if not ids.has(x) or not ids.has(y) or x == y:
					bad.append("life.json: a pair names '%s' and '%s': two different creatures or groups" % [x, y])
				elif seen.has(key):
					bad.append("life.json: '%s' and '%s' are paired twice" % [x, y])
				elif bool(ids[x].get("boss", false)) or bool(ids[y].get("boss", false)) or bool(ids[x].get("farm", false)) or bool(ids[y].get("farm", false)):
					bad.append("life.json: '%s' and '%s': legends and farm animals are in no pair" % [x, y])
				elif str(p["how"]) == "hunts" and not bool(GameBehaviour.params(x)["hostile"]):
					bad.append("life.json: '%s' hunts nobody: it is not hostile" % x)
				seen[key] = true
	for t in dat["sleep"]["never"] + dat["brawl"]["fearless"]:
		if not ids.has(t) and not tags.has(t):
			bad.append("life.json: '%s' is neither a creature nor a tag" % t)
	for k in ["leader", "sleep", "brawl", "shaken"]:
		if typeof(dat["look"].get(k)) != TYPE_ARRAY or (dat["look"][k] as Array).size() != 3 or not (dat["look"][k] as Array).all(GameLoad.is_num):
			bad.append("life.json: look.%s needs a colour [r, g, b]" % k)
	var holes := {"lead_name": ["foe"], "asleep": [], "brawling": [], "leading": [], "shaken": [], "met": ["a", "b"], "hunted": ["a", "b"], "fell": ["a", "b"], "ran": ["a", "b"], "scattered": [], "find": ["b"]}
	for k in holes:
		var line := str(dat["text"].get(k, ""))
		if line == "" or (holes[k] as Array).any(func(h): return not ("{%s}" % h) in line):
			bad.append("life.json: text.%s is missing or lacks one of %s" % [k, str(holes[k])])
	return bad
