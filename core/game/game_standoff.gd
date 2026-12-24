## Guards who leave their posts to meet attackers on a piece of ground they keep, fight them there and go back (the family's home:
## GameHomeGuard; later a town's watch). It knows no dynasty, no data file and no screen: the caller hands in the ground, who guards it,
## who comes and the odds, and says how it ended (`finish`). **It decides nothing**: the blows it shows fall by the odds it is given, and
## the outcome is the caller's. Nothing here is saved, and its dice are keyed on `roll`, never a dynasty's.
##   ground: {tile: height} of the ground kept that can be stood on (BUILT for a built floor or door, which any height steps onto), so
##     nobody ever stands in water, in a wall or off the ground; links: {tile: [tiles a step away]} (`links_of`)
##   phases: march (they come on, the guards go to meet them), clash (blows), ask (the caller settles it), end (they run or break in,
##     the guards walk back), posts (the guards stand; a tick costs nothing)
## Everyone moves a whole tile at a time along a field of steps (`field`) worked out once for each goal, at most one goal a tick.
class_name GameStandoff
extends RefCounted

const BUILT := -9999
const STUCK := 3   # ticks held up by someone in the way before walking through them


## The tiles a step from `t`: no corner cut, nothing steeper than `climb` either way (so every way out is also a way back).
static func links_of(ground: Dictionary, t: Vector2i, climb: int) -> Array:
	var out: Array = []
	if not ground.has(t):
		return out
	var h: int = ground[t]
	for dir in GamePath.DIRS8:
		var n: Vector2i = t + dir
		if not ground.has(n):
			continue
		if dir.x != 0 and dir.y != 0 and not (ground.has(Vector2i(n.x, t.y)) and ground.has(Vector2i(t.x, n.y))):
			continue
		var to: int = ground[n]
		if h != BUILT and to != BUILT and absi(h - to) > climb:
			continue
		out.append(n)
	return out


## {tile: steps to `goal`} for every tile that can reach it.
static func field(links: Dictionary, goal: Vector2i) -> Dictionary:
	var out := {goal: 0}
	var queue: Array = [goal]
	var head := 0
	while head < queue.size():
		var t: Vector2i = queue[head]
		head += 1
		var next: int = int(out[t]) + 1
		for n in links.get(t, []):
			if not out.has(n):
				out[n] = next
				queue.append(n)
	return out


## Begins one. `spec`: ground, links, doors {tile: true} (attackers stop before one), home (the tile kept), guards [{key, at, post or
## null (no post here: they are let go at the end)}, more keys are kept], foes [any], roll (what the dice are keyed on), rules (the
## `field` settings of raids.json), side (optional: the angle they come from, else the dice name it). {} when no guard can walk from where they stand to the home.
static func make(spec: Dictionary) -> Dictionary:
	var s := spec.duplicate()
	s["home_field"] = field(s["links"], s["home"])
	s["guards"] = (s["guards"] as Array).filter(func(g): return (s["home_field"] as Dictionary).has(g["at"]))
	if (s["guards"] as Array).is_empty():
		return {}
	for g in s["guards"]:
		g.merge({"hit": -1000, "swing": -1000, "stuck": 0, "moved": 0}, true)
	s["n"] = 0        # ticks since it began
	s["t"] = 0        # ticks in this phase
	s["met"] = 0      # ticks since the first guard reached one of them
	s["still"] = 0    # ticks nobody has moved
	s["phase"] = "march"
	_muster(s)
	return s


## Puts the attackers at the edge of the ground, side by side on the side the dice name, each with their way in (`trail`, spawn to home)
## and where on it they stop (`hold`). On a ground walled right round they stand outside the wall.
static func _muster(s: Dictionary) -> void:
	var rules: Dictionary = s["rules"]
	var home: Vector2i = s["home"]
	var near_home: Dictionary = s["home_field"]
	var inside: Array = near_home.keys()
	var far := func(tiles: Array) -> float: return tiles.reduce(func(m, t): return maxf(m, Vector2(t - home).length()), 0.0)
	var pool: Array = inside
	if far.call(inside) < float(rules["spawn_min"]):
		var outside: Array = (s["ground"] as Dictionary).keys().filter(func(t): return not near_home.has(t))
		if far.call(outside) > far.call(inside):
			pool = outside
	var turn := _dice(s["roll"], ["side"]).randf()
	var side := Vector2.from_angle(float(s["side"]) + turn - 0.5 if s.has("side") else turn * TAU)
	var spawn := home
	var best := -INF
	for t in pool:
		var score := Vector2(t - home).dot(side)
		if score > best:
			best = score
			spawn = t
	var free := field(s["links"], spawn).keys()   # nearest first
	var starts: Array = range((s["foes"] as Array).size()).map(func(i): return free[mini(i, free.size() - 1)])
	starts.sort_custom(func(p, q): return int(near_home.get(p, 0)) < int(near_home.get(q, 0)))   # the foremost stops foremost, so none bars another's way
	var held := {}
	var out: Array = []
	for i in starts.size():
		var at: Vector2i = starts[i]
		var trail: Array = [at]
		if near_home.has(at):
			while trail.back() != home:
				trail.append(_down(s["links"], near_home, trail.back()))
		var hold := 0
		while hold < trail.size() - 1 and not (s["doors"] as Dictionary).has(trail[hold + 1]) and int(near_home[trail[hold]]) > int(rules["hold_at"]):
			hold += 1
		while hold > 0 and held.has(trail[hold]):
			hold -= 1
		held[trail[hold]] = true
		out.append({"id": s["foes"][i], "at": at, "trail": trail, "step": 0, "hold": hold, "hit": -1000, "swing": -1000, "wait": 0, "gone": false})
	s["foes"] = out


static func _down(links: Dictionary, f: Dictionary, t: Vector2i) -> Vector2i:
	for n in links[t]:
		if int(f.get(n, 1 << 30)) < int(f[t]):
			return n
	return t


static func _dice(roll: Array, more: Array) -> RandomNumberGenerator:
	var r := RandomNumberGenerator.new()
	r.seed = hash(roll + more)
	return r


## One tick. `share` is the odds that a blow is the guards', `avoid` a tile to leave free (the heir's). Returns what happened: "met"
## (the first of them came to blows), "ask" (the fight waits to be settled; `came_to_blows` says whether they reached each other) or "".
static func step(s: Dictionary, share: float, avoid: Vector2i) -> String:
	if s["phase"] == "posts" or s["phase"] == "ask":
		return ""
	s["n"] += 1
	s["t"] += 1
	var rules: Dictionary = s["rules"]
	match str(s["phase"]):
		"march":
			var moved := false
			if int(s["t"]) % int(rules["march_every"]) == 0:
				for f in s["foes"]:
					if int(f["step"]) < int(f["hold"]) and foes_guard(s, f).is_empty() and _open_to(s, f):
						f["step"] += 1
						f["at"] = f["trail"][f["step"]]
						moved = true
			moved = not _fields(s) or moved
			var busy := _busy_tiles(s, avoid)
			for g in s["guards"]:
				moved = _go_meet(s, g, busy) or moved
			var arrived := int(rules["march_every"])
			s["still"] = 0 if moved else int(s["still"]) + 1
			var first := int(s["met"]) == 0
			if came_to_blows(s):
				s["met"] += 1
				if int(s["met"]) >= int(rules["gather_ticks"]):
					_phase(s, "clash")
				return "met" if first else ""
			if int(s["still"]) > arrived * 2 or int(s["t"]) >= int(rules["march_max"]):
				_phase(s, "ask")   # no way to them (a wall between): the guards stand to it
				return "ask"
		"clash":
			if int(s["t"]) % 2 == 0:
				_blows(s, share)
			if int(s["t"]) >= int(rules["clash_ticks"]):
				_phase(s, "ask")
				return "ask"
		"end":
			_ending(s, avoid)
	return ""


## Whether an attacker can come on a tile: ground still, and none of theirs on it (past one who only stands in the way, after a wait).
static func _open_to(s: Dictionary, f: Dictionary) -> bool:
	var t: Vector2i = f["trail"][int(f["step"]) + 1]
	if not (s["ground"] as Dictionary).has(t):
		return false
	if (s["foes"] as Array).any(func(o): return o["at"] == t):
		f["wait"] += 1
		if int(f["wait"]) < STUCK or int(f["step"]) + 1 >= int(f["hold"]) or (s["foes"] as Array).any(func(o): return o["at"] == t and not foes_guard(s, o).is_empty()):
			return false
	f["wait"] = 0
	return true


static func _phase(s: Dictionary, name: String) -> void:
	s["phase"] = name
	s["t"] = 0


## Works out one field still missing (the way to where each attacker stops). True once all are known.
static func _fields(s: Dictionary) -> bool:
	for f in s["foes"]:
		if not f.has("field"):
			f["field"] = field(s["links"], _reach_of(s, f["trail"][f["hold"]]))
			return false
	return true


## The tile the guards make for to get at someone standing on `t`: `t`, or the nearest they can walk to.
static func _reach_of(s: Dictionary, t: Vector2i) -> Vector2i:
	if (s["home_field"] as Dictionary).has(t):
		return t
	var best: Vector2i = s["home"]
	for n in s["home_field"]:
		if (n - t).length_squared() < (best - t).length_squared():
			best = n
	return best


static func _busy_tiles(s: Dictionary, avoid: Vector2i) -> Dictionary:
	var out := {avoid: true}
	for a in s["guards"] + s["foes"]:
		if not bool(a.get("gone", false)):
			out[a["at"]] = true
	return out


## Whether a guard and an attacker are a step apart (a step anyone could take: never through a wall or round its corner).
static func touching(s: Dictionary, g: Dictionary, f: Dictionary) -> bool:
	return not bool(f["gone"]) and (g["at"] == f["at"] or f["at"] in (s["links"] as Dictionary).get(g["at"], []))


## The guards at an attacker.
static func foes_guard(s: Dictionary, f: Dictionary) -> Array:
	return (s["guards"] as Array).filter(func(g): return touching(s, g, f))


static func came_to_blows(s: Dictionary) -> bool:
	return (s["foes"] as Array).any(func(f): return not foes_guard(s, f).is_empty())


## A guard goes a step toward the nearest attacker. True when they moved.
static func _go_meet(s: Dictionary, g: Dictionary, busy: Dictionary) -> bool:
	_back_on(s, g)
	var goal: Dictionary = {}
	for f in s["foes"]:
		if touching(s, g, f):
			return false
		if f.has("field") and (f["field"] as Dictionary).has(g["at"]) and (goal.is_empty() or int(f["field"][g["at"]]) < int(goal["field"][g["at"]])):
			goal = f
	return not goal.is_empty() and int(goal["field"][g["at"]]) > 1 and _walk(s, g, goal["field"], busy, false)


## A step down field `f`, round whoever is in the way. On the way home (`swap`) one held up for STUCK ticks changes places with the guard
## in the way, so nobody waits for ever behind another; on the way out they queue.
static func _walk(s: Dictionary, g: Dictionary, f: Dictionary, busy: Dictionary, swap: bool) -> bool:
	if int(g["moved"]) == int(s["n"]):
		return true   # (they have just changed places with someone)
	var here: int = f[g["at"]]
	var blocked := g["at"] as Vector2i
	for n in s["links"].get(g["at"], []):
		if int(f.get(n, 1 << 30)) >= here:
			continue
		if not busy.has(n):
			_put(g, n, busy)
			g["moved"] = s["n"]
			return true
		blocked = n
	if blocked != g["at"]:
		g["stuck"] += 1
		if int(g["stuck"]) >= STUCK:
			for b in s["guards"]:
				if b["at"] == blocked:
					if not swap or int(b["moved"]) == int(s["n"]):
						return false
					b["at"] = g["at"]
					b["moved"] = s["n"]
					_put(g, blocked, busy)
					busy[b["at"]] = true
					return true
			if not (s["foes"] as Array).any(func(e): return e["at"] == blocked):   # only the heir stands there
				_put(g, blocked, busy)
				return true
	return false


static func _put(g: Dictionary, n: Vector2i, busy: Dictionary) -> void:
	busy.erase(g["at"])
	busy[n] = true
	g["at"] = n
	g["stuck"] = 0


## A guard whose tile was built over steps to the nearest ground.
static func _back_on(s: Dictionary, g: Dictionary) -> void:
	if (s["ground"] as Dictionary).has(g["at"]):
		return
	var best: Vector2i = s["home"]
	for r in [1, 2]:
		for x in range(-r, r + 1):
			for z in range(-r, r + 1):
				var t: Vector2i = g["at"] + Vector2i(x, z)
				if best == s["home"] and (s["home_field"] as Dictionary).has(t) and s["ground"].has(t):
					best = t
	g["at"] = best


static func _blows(s: Dictionary, share: float) -> void:
	for i in (s["foes"] as Array).size():
		var f: Dictionary = s["foes"][i]
		var at := foes_guard(s, f)
		if at.is_empty():
			continue
		var r := _dice(s["roll"], ["blow", s["n"], i])
		var g: Dictionary = at[r.randi() % at.size()]
		var ours := r.randf() < share
		(g if ours else f)["swing"] = s["n"]
		(f if ours else g)["hit"] = s["n"]


## The caller says how it came out: "held" (they are driven off the way they came), "taken" (they break in to the home and away),
## "parted" (they go: paid, talked round) or "fought" (someone else met them: they are gone). The guards then walk back.
static func finish(s: Dictionary, how: String) -> void:
	s["how"] = how
	_phase(s, "end")
	for f in s["foes"]:
		f["way"] = (f["trail"] as Array).slice(0, int(f["step"]))
		if how == "taken":
			f["way"] = (f["trail"] as Array).slice(0, -1) + reversed((f["trail"] as Array).slice(int(f["step"]) + 1))   # (taken from the back)
		f["gone"] = how == "fought"


static func reversed(a: Array) -> Array:
	var out := a.duplicate()
	out.reverse()
	return out


static func _ending(s: Dictionary, avoid: Vector2i) -> void:
	var rules: Dictionary = s["rules"]
	var left := false
	for f in s["foes"]:
		if bool(f["gone"]):
			continue
		if (f["way"] as Array).is_empty():
			f["gone"] = true
		else:
			f["at"] = f["way"].pop_back()
			f["gone"] = not s["ground"].has(f["at"])   # (their way was built shut: out of sight)
			left = true
	if int(s["t"]) <= int(rules["linger_ticks"]) and s["how"] != "fought":
		return   # they watch them go
	s["guards"] = (s["guards"] as Array).filter(func(g): return g["post"] != null)   # (one with no post here goes about their own order)
	var busy := _busy_tiles(s, avoid)
	var worked := false
	for g in s["guards"]:
		_back_on(s, g)
		if g["at"] == g["post"]:
			continue
		if not g.has("way_back"):
			if not worked:   # one a tick
				g["way_back"] = field(s["links"], g["post"])
				worked = true
			left = true
		elif (g["way_back"] as Dictionary).has(g["at"]) and int(s["t"]) < int(rules["march_max"]) * 2:
			_walk(s, g, g["way_back"], busy, true)
			left = true
		else:
			g["at"] = g["post"]   # (their way was built shut while they were out)
	if not left:
		_phase(s, "posts")


## What was built or taken down while it is on: `t` is now ground of height `h`, or none (`null`).
static func change(s: Dictionary, t: Vector2i, h: Variant, climb: int) -> void:
	if h == null:
		s["ground"].erase(t)
		s["links"].erase(t)
	else:
		s["ground"][t] = h
		s["links"][t] = links_of(s["ground"], t, climb)
	for dir in GamePath.DIRS8:
		if s["ground"].has(t + dir):
			s["links"][t + dir] = links_of(s["ground"], t + dir, climb)
