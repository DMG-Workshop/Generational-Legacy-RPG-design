## Pathfinding over dug and built ground (roadmap item 49). A* over the cells of the world: the surface (layer y = -1, one
## cell for each tile of the generated world, with its height) and the ground under it (y = 0 and down, the cells GameMine
## says are dug). A mover (data/world/pathing.json `movers`) steps between cells its kind can stand on: a walker climbs a
## few heights and drops a few more, keeps off open water and is stopped by trees and rock outcrops; a climber takes cliffs;
## a swimmer crosses water; a flier crosses anything on the surface. Terrain costs time, a slope costs more, a diagonal costs
## more and may not cut a corner, climbing a shaft costs more than descending it. Digging changes the ground (a dug cell can
## be walked, so a tunnel is a way round a wall) and so does building: a `built` overlay ({"x,y,z": kind}) puts a wall, a
## floor, a road or a door in a cell (a floor over water is a bridge), so item 50's buildings only have to fill it in.
## The search is bounded; if it cannot reach the goal it gives the way to the nearest cell it did reach. Pure: nothing is
## saved, nothing random, no dice of the dynasty's.
class_name GamePath
extends RefCounted

const PATH := "res://data/world/pathing.json"
const SURFACE := -1
const DIRS8 := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(-1, -1)]

static var _cache: Dictionary = {}


static func data() -> Dictionary:
	if _cache.is_empty():
		_cache = GameData.load_json(PATH)
	return _cache


static func setting(key: String) -> Variant:
	return data()["settings"][key]


# ---------------------------------------------------------------- the ground

## A ground is {surface: Callable(x, z) -> {h, water, biome, block} or {} outside the world, dug: Callable(x, y, z) -> bool,
## built: {"x,y,z": kind}, max_depth: int}. The tests make small ones; `world_ground` makes the real one.
static func key(c: Vector3i) -> String:
	return "%d,%d,%d" % [c.x, c.y, c.z]


## The ground of a dynasty's world: the generated surface (cached), the cells dug at the mining `site`, and a built overlay (the dynasty's own `built` unless one is given).
## The town gates are shut by night (but to a family the watch knows, GameWalls.let_by) and open by day; `gates_shut` (true or false) overrides that, which the villagers' daily trips use (they are home before the gates close).
static func world_ground(d: GameDynasty, built: Variant = null, site: String = GameWorldGen.MINE_SITE, gates_shut: Variant = null) -> Dictionary:
	var shut: bool = GameWalls.shut_now(d) if gates_shut == null else bool(gates_shut)
	var memo := {}
	var surface := func(x: int, z: int) -> Dictionary:
		var k := Vector2i(x, z)
		if memo.has(k):
			return memo[k]
		var info: Dictionary = {}
		if GameWorldGen.in_world(x, z):
			var biome := GameWorldGen.biome_at(d.seed_value, x, z)
			var h := GameWorldGen.height_at(d.seed_value, x, z)
			var body := GameWorldGen.body_at(d.seed_value, x, z)
			var water := GameWorldGen.is_water(body)   # sea, lake or river; a ford is shallow and walked
			var node := GameWorldGen.node_at(d, x, z, biome, water)
			info = {"h": h, "water": water, "ford": body == "ford", "biome": biome,"block": (not node.is_empty() and bool(data()["node_blocks"].get(str(node["kind"]), false)) and not GameWoods.is_down(d, x, z)) or GameTown.blocks(x, z) or GameWalls.blocks(x, z) or GameDungeonArt.blocks(x, z) or GameGates.blocks(d, x, z) or (shut and GameWalls.shuts(x, z) and (gates_shut != null or GameWalls.bars(d, x, z)))}
		memo[k] = info
		return info
	return {"surface": surface, "dug": func(x: int, y: int, z: int) -> bool: return GameMine.is_dug(d, site, x, y, z), "built": d.built if built == null else built, "max_depth": int(GameMine.setting("max_depth"))}


## Whether the family has built something solid (pathing.json `built`: a wall, furniture) on the ground-floor tile (x, z) of a
## `built` overlay ({"x,y,z": kind}). One dictionary lookup; nothing is made when nothing is built.
static func solid_built(built: Dictionary, x: int, z: int) -> bool:
	if built.is_empty():
		return false
	var k: Variant = built.get("%d,%d,%d" % [x, SURFACE, z])
	if k == null:
		return false
	return bool((data()["built"] as Dictionary).get(str(k), {}).get("solid", false))


static func _built_kind(ground: Dictionary, c: Vector3i) -> Dictionary:
	var k: Variant = ground.get("built", {}).get(key(c), null)
	return data()["built"].get(str(k), {}) if k != null else {}


## Whether a mover can stand in a cell.
static func passable(ground: Dictionary, c: Vector3i, mover: Dictionary) -> bool:
	var b := _built_kind(ground, c)
	if not b.is_empty():
		return not bool(b["solid"])   # a floor, a road, a door can be walked (over water, a bridge); a wall cannot
	if c.y == SURFACE:
		var info: Dictionary = ground["surface"].call(c.x, c.z)
		if info.is_empty():
			return false
		if bool(info["water"]) and not bool(mover["water"]):
			return false
		if bool(info["block"]) and not bool(mover["ignore_blocks"]):
			return false
		return true
	if c.y < SURFACE:
		return false   # above the ground only a built floor, stairs, road or door can be stood on
	if c.y < 0 or c.y > int(ground.get("max_depth", 0)):
		return false
	return bool(ground["dug"].call(c.x, c.y, c.z))


## What it costs to step into a cell: the built thing's cost, the terrain's, or 1 underground.
static func cell_cost(ground: Dictionary, c: Vector3i) -> float:
	var b := _built_kind(ground, c)
	if not b.is_empty():
		return float(b["cost"])
	if c.y == SURFACE:
		var info: Dictionary = ground["surface"].call(c.x, c.z)
		return float(data()["terrain"].get(str(info.get("biome", "plains")), 1.0))
	return 1.0


static func _height(ground: Dictionary, c: Vector3i) -> int:
	return int(ground["surface"].call(c.x, c.z).get("h", 0))


## The cells a mover can step to from a cell, with what each step costs.
static func neighbours(ground: Dictionary, c: Vector3i, mover: Dictionary) -> Array:
	var out: Array = []
	var diag := float(setting("diagonal_mult"))
	var slope := float(setting("slope_penalty"))
	if c.y == SURFACE:
		for dir in DIRS8:
			var n := Vector3i(c.x + dir.x, SURFACE, c.z + dir.y)
			if not passable(ground, n, mover):
				continue
			var diagonal: bool = dir.x != 0 and dir.y != 0
			if diagonal and not (passable(ground, Vector3i(c.x + dir.x, SURFACE, c.z), mover) and passable(ground, Vector3i(c.x, SURFACE, c.z + dir.y), mover)):
				continue   # no cutting a corner
			var dh := 0
			if _built_kind(ground, n).is_empty() and _built_kind(ground, c).is_empty():
				dh = _height(ground, n) - _height(ground, c)
				if dh > int(mover["max_climb"]) or -dh > int(mover["max_drop"]):
					continue
			var step := cell_cost(ground, n) * (1.0 + slope * float(absi(dh)))
			out.append([n, step * (diag if diagonal else 1.0)])
		var down := Vector3i(c.x, 0, c.z)
		if passable(ground, down, mover):
			out.append([down, cell_cost(ground, down)])
		_stairs_up(ground, c, mover, out)
		return out
	if c.y < SURFACE:
		# A storey: walk its built floor four ways, up where these are stairs, down where the cell below is.
		for dir4 in [Vector3i(1, 0, 0), Vector3i(-1, 0, 0), Vector3i(0, 0, 1), Vector3i(0, 0, -1)]:
			var n4: Vector3i = c + dir4
			if passable(ground, n4, mover):
				out.append([n4, cell_cost(ground, n4)])
		_stairs_up(ground, c, mover, out)
		var below := Vector3i(c.x, c.y + 1, c.z)
		if _is_stairs(ground, below) and (below.y == SURFACE or passable(ground, below, mover)):
			out.append([below, cell_cost(ground, below)])
		return out
	for dir3: Vector3i in [Vector3i(1, 0, 0), Vector3i(-1, 0, 0), Vector3i(0, 0, 1), Vector3i(0, 0, -1), Vector3i(0, 1, 0), Vector3i(0, -1, 0)]:
		var n3: Vector3i = c + dir3
		var up: bool = dir3.y < 0
		var target: Vector3i = n3
		if up and c.y == 0:
			target = Vector3i(c.x, SURFACE, c.z)   # the top of a shaft opens onto the surface
		elif n3.y < 0:
			continue
		if not passable(ground, target, mover):
			continue
		out.append([target, cell_cost(ground, target) * (float(setting("up_mult")) if up else 1.0)])
	return out


static func _is_stairs(ground: Dictionary, c: Vector3i) -> bool:
	return bool(_built_kind(ground, c).get("stairs", false))


## Stairs in a cell lead up to the cell above it, when that holds something a mover can stand on.
static func _stairs_up(ground: Dictionary, c: Vector3i, mover: Dictionary, out: Array) -> void:
	if _is_stairs(ground, c):
		var up := Vector3i(c.x, c.y - 1, c.z)
		if passable(ground, up, mover):
			out.append([up, cell_cost(ground, up) * float(setting("up_mult"))])


# ---------------------------------------------------------------- the search

## The cheapest a step can cost on this ground (the terrain's cheapest, or a built road's if anything is built): the
## search's lower bound, so the search is exact and still heads for the goal.
static func _floor_cost(ground: Dictionary) -> float:
	var lo := INF
	for v in data()["terrain"].values():
		lo = minf(lo, float(v))
	if not ground.get("built", {}).is_empty():
		for k in data()["built"].values():
			lo = minf(lo, float(k["cost"]))
	return maxf(minf(lo, 1.0), float(setting("min_cost")))


static func _heuristic(a: Vector3i, b: Vector3i, floor_cost: float = -1.0) -> float:
	var dx := absf(float(a.x - b.x))
	var dz := absf(float(a.z - b.z))
	var dy := absf(float(a.y - b.y))
	var octile := (dx + dz) + (float(setting("diagonal_mult")) - 2.0) * minf(dx, dz)
	return (float(setting("min_cost")) if floor_cost < 0.0 else floor_cost) * (octile + dy)


static func _push(heap: Array, item: Array) -> void:
	heap.append(item)
	var i := heap.size() - 1
	while i > 0:
		var p := (i - 1) / 2
		if _less(heap[i], heap[p]):
			var tmp: Array = heap[i]
			heap[i] = heap[p]
			heap[p] = tmp
			i = p
		else:
			break


static func _pop(heap: Array) -> Array:
	var top: Array = heap[0]
	var last: Array = heap.pop_back()
	if not heap.is_empty():
		heap[0] = last
		var i := 0
		var n := heap.size()
		while true:
			var l := i * 2 + 1
			var r := l + 1
			var m := i
			if l < n and _less(heap[l], heap[m]):
				m = l
			if r < n and _less(heap[r], heap[m]):
				m = r
			if m == i:
				break
			var tmp: Array = heap[i]
			heap[i] = heap[m]
			heap[m] = tmp
			i = m
	return top


static func _less(a: Array, b: Array) -> bool:
	return float(a[0]) < float(b[0]) or (float(a[0]) == float(b[0]) and int(a[1]) < int(b[1]))


## The cheapest way from a cell to another for a mover kind: {found, path (cells, start first), cost, expanded, partial}.
## When the goal cannot be reached (or the search runs out of `max_nodes`), `found` is false and `path` is the way to the
## cell the search got nearest to it (`partial`). The start is always allowed, wherever it is.
static func find(ground: Dictionary, start: Vector3i, goal: Vector3i, mover_name: String = "walker", max_nodes: int = -1) -> Dictionary:
	return _search(ground, start, goal, data()["movers"][mover_name], max_nodes)


## `find` for a mover given as its rules ({max_climb, max_drop, water, ignore_blocks, fly}).
static func _search(ground: Dictionary, start: Vector3i, goal: Vector3i, mover: Dictionary, max_nodes: int = -1) -> Dictionary:
	var s := Search.new(ground, start, goal, mover, max_nodes)
	s.advance()
	return s.result()


## A search that can be put down and taken up again (`find` does it in one go): `advance(n)` looks at up to `n` more cells and says whether it
## is over, `result` is what `find` returns. However it is cut up the answer is the same, on ground that does not change meanwhile.
class Search extends RefCounted:
	var ground: Dictionary
	var goal: Vector3i
	var mover: Dictionary
	var limit := 0
	var best: Dictionary
	var came := {}
	var closed := {}
	var heap: Array = []
	var counter := 0
	var fc := 0.0
	var nearest: Vector3i
	var nearest_h := 0.0
	var expanded := 0
	var found := false

	func _init(on: Dictionary, start: Vector3i, to: Vector3i, kind: Dictionary, max_nodes: int = -1) -> void:
		ground = on
		goal = to
		mover = kind
		limit = int(GamePath.setting("max_nodes")) if max_nodes < 0 else max_nodes
		best = {start: 0.0}
		fc = GamePath._floor_cost(ground)
		nearest = start
		nearest_h = GamePath._heuristic(start, goal, fc)
		GamePath._push(heap, [nearest_h, counter, start])

	func over() -> bool:
		return found or heap.is_empty() or expanded >= limit

	## Looks at up to `cells` more cells (-1: to the end). True when the search is over.
	func advance(cells: int = -1) -> bool:
		if over():
			return true
		_look(limit if cells < 0 else mini(limit, expanded + cells))
		return over()

	func result() -> Dictionary:
		var path: Array = [nearest]
		while came.has(path[0]):
			path.push_front(came[path[0]])
		return {"found": found, "path": path, "cost": float(best.get(nearest, 0.0)), "expanded": expanded, "partial": not found}

	func _look(upto: int) -> void:
		while not heap.is_empty() and expanded < upto:
			var top: Array = GamePath._pop(heap)
			var c: Vector3i = top[2]
			if closed.has(c):
				continue
			closed[c] = true
			expanded += 1
			if c == goal:
				found = true
				nearest = c
				break
			var h := GamePath._heuristic(c, goal, fc)
			if h < nearest_h:
				nearest_h = h
				nearest = c
			for nb in GamePath.neighbours(ground, c, mover):
				var n: Vector3i = nb[0]
				if closed.has(n):
					continue
				var g: float = float(best[c]) + float(nb[1])
				if not best.has(n) or g < float(best[n]):
					best[n] = g
					came[n] = c
					counter += 1
					GamePath._push(heap, [g + GamePath._heuristic(n, goal, fc), counter, n])


## Whether there is water a walker keeps off (the surface's `water`) within `r` tiles of a surface cell, the cell itself included.
static func near_water(ground: Dictionary, c: Vector3i, r: int) -> bool:
	for dz in range(-r, r + 1):
		for dx in range(-r, r + 1):
			if bool((ground["surface"].call(c.x + dx, c.z + dz) as Dictionary).get("water", false)):
				return true
	return false


## Whether the first cell a mover cannot stand on along the straight line from one surface cell to another is water it keeps off (the
## surface's `water`, nothing built there): what parts them is a river or a lake, not a wall, a shut gate, a tree or a cliff. False when
## nothing on the line stops it.
static func water_between(ground: Dictionary, from: Vector3i, to: Vector3i, mover: Dictionary) -> bool:
	var a := Vector2(from.x + 0.5, from.z + 0.5)
	var b := Vector2(to.x + 0.5, to.z + 0.5)
	var n := maxi(1, ceili(a.distance_to(b) / 0.5))
	for i in range(1, n + 1):
		var p := a.lerp(b, float(i) / float(n))
		var c := Vector3i(floori(p.x), SURFACE, floori(p.y))
		if not passable(ground, c, mover):
			return _built_kind(ground, c).is_empty() and bool((ground["surface"].call(c.x, c.z) as Dictionary).get("water", false))
	return false


## Whether a surface cell is a way over water for a mover that keeps off it: a ford it can stand on (the surface's `ford`, shallows; a road
## crossing a river is one) or a built floor, road or door over water (a bridge).
static func crossing_cell(ground: Dictionary, c: Vector3i, mover: Dictionary) -> bool:
	if c.y != SURFACE or not passable(ground, c, mover):
		return false
	var info: Dictionary = ground["surface"].call(c.x, c.z)
	if bool(info.get("ford", false)):
		return true
	var b := _built_kind(ground, c)
	return not b.is_empty() and bool(info.get("water", false))


## A way over water to a goal `find` could not reach from a bank (a river between them, its crossing beyond the search's budget): from
## `start` (a cell within `bank` tiles of water: where `find` got nearest) along the bank (cells within `bank` tiles of water, at most
## `reach` tiles from the start, at most `max_nodes` of them, nearest first: a breadth-first walk by the mover's own steps) to the nearest
## crossing (`crossing_cell`), then on from it to the goal: that way is looked for from the goal back to the crossing (at most `goal_nodes`
## cells, by the mover's rules turned round: its climb is the drop and its drop the climb, so the way walked forward keeps to them), so
## the search spreads over the goal's own side of the water and not back over the bank it came along. When that way comes back over
## another crossing first (the one tried was shallows along this bank that do not cross), the way to that one is looked for from the start
## (`goal_nodes` cells) so the shallows are not walked to; failing that the longer way is kept. A crossing whose far side does not
## lead to the goal is passed over for the next one at least `apart` tiles from those tried, `tries` in all. Returns {found, path (cells,
## start first, ending at the goal; [] when none is found), crossing (the crossing cell taken), expanded (cells looked at, both searches)}.
## With `keep` at 0 or more, the way never goes further than `keep` tiles from the goal (the bank beyond is not walked, and a way over
## that strays further is not taken). Pure: no dice, nothing saved.
static func find_across(ground: Dictionary, start: Vector3i, goal: Vector3i, mover_name: String, max_nodes: int, reach: int, bank: int, goal_nodes: int, tries: int, apart: int, keep: float = -1.0) -> Dictionary:
	var mover: Dictionary = data()["movers"][mover_name]
	var back := mover.duplicate()
	back["max_climb"] = mover["max_drop"]
	back["max_drop"] = mover["max_climb"]
	var came := {start: start}
	var band := {}
	var queue: Array = [start]
	var head := 0
	var tried: Array = []
	var expanded := 0
	while head < queue.size() and head < max_nodes and tried.size() < tries:
		var c: Vector3i = queue[head]
		head += 1
		expanded += 1
		if c != start and crossing_cell(ground, c, mover):
			var near := false
			for t: Vector3i in tried:
				near = near or maxi(absi(t.x - c.x), absi(t.z - c.z)) < apart
			if not near:
				tried.append(c)
				var r := _search(ground, goal, c, back, goal_nodes)
				expanded += int(r["expanded"])
				if bool(r["found"]):
					var back_way: Array = r["path"]   # goal first, this crossing last
					var way: Array = [c]
					while came[way[0]] != way[0]:
						way.push_front(came[way[0]])
					var on: Array = back_way.duplicate()
					on.reverse()
					var all: Array = way + on.slice(1)
					var over: Vector3i = c
					var j := 0
					while j < back_way.size() - 1 and not crossing_cell(ground, back_way[j], mover):
						j += 1   # the crossing the way from the goal goes over first: shallows along this bank that do not cross come back to it
					var far_one: Vector3i = back_way[j]
					if j < back_way.size() - 1 and maxi(absi(far_one.x - c.x), absi(far_one.z - c.z)) >= apart:   # (not the far edge of this same ford)
						var to_it := _search(ground, start, back_way[j], mover, goal_nodes)
						expanded += int(to_it["expanded"])
						if bool(to_it["found"]):
							var rest: Array = back_way.slice(0, j + 1)
							rest.reverse()
							all = (to_it["path"] as Array) + rest.slice(1)
							over = back_way[j]
					var strays := false
					if keep >= 0.0:
						for p: Vector3i in all:
							strays = strays or Vector2(p.x - goal.x, p.z - goal.z).length() > keep
					if not strays:
						return {"found": true, "path": all, "crossing": over, "expanded": expanded}
			continue   # (not on from a crossing: its far side was the search's to look at)
		for nb in neighbours(ground, c, mover):
			var n: Vector3i = nb[0]
			if n.y != SURFACE or came.has(n) or maxi(absi(n.x - start.x), absi(n.z - start.z)) > reach:
				continue
			if keep >= 0.0 and Vector2(n.x - goal.x, n.z - goal.z).length() > keep:
				continue
			if not band.has(n):
				band[n] = crossing_cell(ground, n, mover) or near_water(ground, n, bank)
			if not bool(band[n]):
				continue
			came[n] = c
			queue.append(n)
	return {"found": false, "path": [], "crossing": null, "expanded": expanded}


## The mover kind a creature uses: fliers fly, everything else walks (item 48's `flier` tag).
static func mover_for(creature_id: String) -> String:
	return "flier" if bool(GameBehaviour.params(creature_id)["flier"]) else "walker"


## The next cell on the way from one to another (the start itself when there is nowhere to go).
static func next_step(ground: Dictionary, start: Vector3i, goal: Vector3i, mover_name: String = "walker", max_nodes: int = -1) -> Vector3i:
	var r := find(ground, start, goal, mover_name, max_nodes)
	return r["path"][1] if r["path"].size() > 1 else start


## A router for GameBehaviour (`view.router`): given where a creature is and where it wants to be on the surface, the
## middle of the next tile on the way (the goal itself once it is in the same or the next tile).
static func router(ground: Dictionary, mover_name: String = "walker", max_nodes: int = 4000) -> Callable:
	return func(from: Vector2, to: Vector2) -> Vector2:
		var a := Vector3i(int(floor(from.x)), SURFACE, int(floor(from.y)))
		var b := Vector3i(int(floor(to.x)), SURFACE, int(floor(to.y)))
		if a == b:
			return to
		var step := next_step(ground, a, b, mover_name, max_nodes)
		if step == a:
			return to   # nowhere better to go: head for the goal and let the ground stop it
		if step == b:
			return to
		return Vector2(float(step.x) + 0.5, float(step.z) + 0.5)


## A step cache for many movers: `{steps: {}, hits: 0, misses: 0, stamp: 0}`. A router built with it (`cached_router`) remembers the
## next tile for each (mover, from, to), so a crowd heading for the same goal pays for one search per tile and not one each. It is
## only right while the ground is as it was: `sync` clears it when the ground's stamp changes (the built pieces and the dug ground
## hashed), and it is held to `cache_max` entries (cleared when full) so it cannot grow without bound.
static func new_cache() -> Dictionary:
	return {"steps": {}, "hits": 0, "misses": 0, "stamp": 0, "clears": 0, "follow_found": 0, "follow_reused": 0}


## What the ground is now, as one number: changes when anything is built, taken down, damaged or dug.
static func ground_stamp(d: GameDynasty) -> int:
	if d.felled.is_empty():
		return hash([d.built.hash(), d.mine.hash(), _gates_stamp(d)])
	return hash([d.built.hash(), d.mine.hash(), _gates_stamp(d), GameWoods.stamp(d)])   # a felled tree no longer blocks


## The gates as the stamp has them: open, shut, or the town whose watch lets the family by.
static func _gates_stamp(d: GameDynasty) -> Variant:
	var by := GameWalls.let_by(d)
	return by if by != "" else GameWalls.shut_now(d)


## Clears the cache if the ground has changed since it was filled.
static func sync(cache: Dictionary, d: GameDynasty) -> void:
	var stamp := ground_stamp(d)
	if int(cache["stamp"]) != stamp:
		cache["steps"].clear()
		cache["stamp"] = stamp
		cache["clears"] = int(cache["clears"]) + 1


## `router`, with a cache: the same answers, found once for each (from, to) while the ground holds.
static func cached_router(ground: Dictionary, cache: Dictionary, mover_name: String = "walker", max_nodes: int = 4000) -> Callable:
	var plain := router(ground, mover_name, max_nodes)
	return func(from: Vector2, to: Vector2) -> Vector2:
		var k := "%s|%d,%d|%d,%d" % [mover_name, int(floor(from.x)), int(floor(from.y)), int(floor(to.x)), int(floor(to.y))]
		var steps: Dictionary = cache["steps"]
		if steps.has(k):
			cache["hits"] = int(cache["hits"]) + 1
			return steps[k]
		cache["misses"] = int(cache["misses"]) + 1
		var out: Vector2 = plain.call(from, to)
		if steps.size() >= int(setting("cache_max")):
			steps.clear()
		steps[k] = out
		return out


## "12 steps kept, 340 reused, 12 found, cleared 3 times" for the pathing line.
static func cache_line(cache: Dictionary) -> String:
	return str(data()["text"]["cache_line"]).format({"kept": cache["steps"].size(), "hits": int(cache["hits"]), "misses": int(cache["misses"]), "clears": int(cache["clears"])})


# ---------------------------------------------------------------- the data

static func validate() -> Array:
	var bad: Array = []
	var dat: Dictionary = data()
	for k in ["settings", "movers", "terrain", "node_blocks", "built"]:
		if not dat.has(k):
			bad.append("pathing.json: %s is missing" % k)
	if not bad.is_empty():
		return bad
	var s: Dictionary = dat["settings"]
	for k in ["max_nodes", "diagonal_mult", "slope_penalty", "up_mult", "min_cost", "cache_max"]:
		if not s.has(k):
			bad.append("pathing.json: settings.%s is missing" % k)
	if not bad.is_empty():
		return bad
	if int(s["max_nodes"]) < 10 or float(s["diagonal_mult"]) < 1.0 or float(s["up_mult"]) < 1.0 or float(s["slope_penalty"]) < 0.0 or float(s["min_cost"]) <= 0.0:
		bad.append("pathing.json: max_nodes must be at least 10, diagonal_mult and up_mult at least 1, slope_penalty 0 or more and min_cost above 0")
	if int(s["cache_max"]) < 1 or not dat.has("text") or not dat["text"].has("cache_line"):
		bad.append("pathing.json: cache_max must be at least 1 and text.cache_line must exist")
	if float(s["diagonal_mult"]) > 2.0:
		bad.append("pathing.json: a diagonal that costs more than two steps would never be taken")
	for m in dat["movers"]:
		var mv: Dictionary = dat["movers"][m]
		for k in ["max_climb", "max_drop", "water", "ignore_blocks", "fly"]:
			if not mv.has(k):
				bad.append("pathing.json: mover '%s' has no %s" % [m, k])
		if int(mv.get("max_climb", -1)) < 0 or int(mv.get("max_drop", -1)) < 0:
			bad.append("pathing.json: mover '%s' needs a climb and a drop of 0 or more" % m)
	for need in ["walker", "flier"]:
		if not dat["movers"].has(need):
			bad.append("pathing.json: the mover '%s' is needed (item 48's tags)" % need)
	var cheapest := 1.0
	for b in GameWorldGen.data()["biomes"]:
		if not dat["terrain"].has(b):
			bad.append("pathing.json: terrain has no cost for the biome '%s'" % b)
	if not dat["terrain"].has("ocean"):
		bad.append("pathing.json: terrain has no cost for the ocean")
	for b in dat["terrain"]:
		if float(dat["terrain"][b]) <= 0.0:
			bad.append("pathing.json: the terrain cost of '%s' must be above 0" % b)
		cheapest = minf(cheapest, float(dat["terrain"][b]))
	for k in GameWorldGen.data()["nodes"]:
		if not dat["node_blocks"].has(k):
			bad.append("pathing.json: node_blocks has no answer for the node '%s'" % k)
	for k in dat["built"]:
		var bk: Dictionary = dat["built"][k]
		if typeof(bk.get("solid")) != TYPE_BOOL or float(bk.get("cost", 0.0)) <= 0.0:
			bad.append("pathing.json: the built kind '%s' needs solid and a cost above 0" % k)
		elif not bool(bk["solid"]):
			cheapest = minf(cheapest, float(bk["cost"]))
	if float(s["min_cost"]) > cheapest:
		bad.append("pathing.json: min_cost %s is more than the cheapest step %s, so the search would not be exact" % [s["min_cost"], cheapest])
	return bad
