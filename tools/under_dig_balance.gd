## What digging in the underworld earns, beside mining from above at a like depth and gathering below: the gold a heir's goods would sell for by the
## second of play. The digger is a greedy one: from open ground they go, tunnelling where that is shorter, to the ore they can see (in a wall beside
## open ground) that pays best for the time, until `CUTS` cuts are made. Walking takes the sandbox's step, a cut its effort. (docs/BALANCE.md.)
## Run: godot --headless --path . -s res://tools/under_dig_balance.gd
extends SceneTree

const L := preload("res://core/game/game_under_land.gd")
const G := preload("res://core/game/game_under_dig.gd")
const SEEDS := 4
const CUTS := 60
const LOOK := 260   # tiles looked over for the next ore

var step := 0.2
var per_effort := 0.12
var prices := {}


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	GameData.load_all()
	step = float(GameSandbox.setting("walk_seconds"))
	per_effort = float(GameDelve.cfg("mines")["dig_seconds_per_effort"])
	for lv in [[12, "underground", [30, 80]], [30, "deep", [170, 300]]]:
		var below := {}
		var above := {}
		var nodes := []
		for sv in range(1, SEEDS + 1):
			var d := GameDynasty.new_game(sv * 31, "Tess", "warrior", "faetouched", "human", GameSex.MALE, "runescribe")
			d.pending_event = {}
			d.heir.level = int(lv[0])
			prices = {}
			for c in L.layout(d.seed_value, lv[1])["caverns"]:
				if G.data()["lands"].has(str(c["land"])) and str(c["settled"]) == "" and not bool(c["lair"]):
					_add(below, str(c["land"]), _dig_below(d, lv[1], c))
			for y in lv[2]:
				_add(above, "a mine at depth %d" % y, _dig_above(d, y))
			nodes.append(_gather(d, lv[1]))
		print("%s, a level %d heir (Strength %d), gold by the second:" % [lv[1], lv[0], roundi(_heir(lv[0]).stat("str"))])
		_print(below)
		_print(above)
		var total := [0.0, 0.0]
		for n in nodes:
			total[0] += n[0]
			total[1] += n[1]
		print("  gathering, from thing to thing: %.2f (%.0f gold in %.0f s, and grown again only in years)" % [total[0] / total[1], total[0] / SEEDS, total[1] / SEEDS])
	quit()


func _heir(level: int) -> GameHeir:
	var d := GameDynasty.new_game(31, "Tess", "warrior", "faetouched", "human", GameSex.MALE, "runescribe")
	d.heir.level = level
	return d.heir


func _add(to: Dictionary, key: String, r: Dictionary) -> void:
	if not to.has(key):
		to[key] = {"gold": 0.0, "stone": 0.0, "finds": 0.0, "secs": 0.0, "cuts": 0, "ore": 0}
	for k in r:
		to[key][k] += r[k]


func _print(rows: Dictionary) -> void:
	for k in rows:
		var r: Dictionary = rows[k]
		print("  %-22s %.2f (ore %.2f, stone %.2f, finds %.2f), %.1f s a cut, ore in %.0f%% of cuts" % [k, (r["gold"] + r["stone"] + r["finds"]) / r["secs"], r["gold"] / r["secs"], r["stone"] / r["secs"], r["finds"] / r["secs"], r["secs"] / maxf(1.0, r["cuts"]), 100.0 * r["ore"] / maxf(1.0, r["cuts"])])


func _price(d: GameDynasty, m: String) -> float:
	if not prices.has(m):
		prices[m] = float(GameShops.best_material_price(d, m))
	return prices[m]


## The greedy digger on a flat level: `open`, `can` (a tile that may be cut), `ore` (its worth) and `secs` (a cut's time) by tile; `cut` is told of
## each cut and returns {stone, finds}.
func _greedy(from: Vector2i, open_at: Callable, can_at: Callable, ore_at: Callable, secs_at: Callable, cut: Callable) -> Dictionary:
	var kept := [{}, {}, {}, {}]   # (each asked once a tile; what is open again after every cut)
	var once := func(n: int, of: Callable, t: Vector2i) -> Variant:
		if not kept[n].has(t):
			kept[n][t] = of.call(t)
		return kept[n][t]
	var open := func(t): return once.call(0, open_at, t)
	var can := func(t): return once.call(1, can_at, t)
	var ore := func(t): return once.call(2, ore_at, t)
	var secs := func(t): return once.call(3, secs_at, t)
	var out := {"gold": 0.0, "stone": 0.0, "finds": 0.0, "secs": 0.0, "cuts": 0, "ore": 0}
	var at := from
	while int(out["cuts"]) < CUTS:
		var cost := {at: 0.0}
		var prev := {}
		var queue: Array = [[0.0, at]]
		var best := [-1.0, at]
		var done := {}
		while not queue.is_empty() and done.size() < LOOK:
			var i := 0
			for n in queue.size():
				if queue[n][0] < queue[i][0]:
					i = n
			var c: Vector2i = queue[i][1]
			queue[i] = queue.back()
			queue.pop_back()
			if done.has(c):
				continue
			done[c] = true
			if not open.call(c):
				var worth := float(ore.call(c))
				var seen := worth > 0.0 and L.SIDES.any(func(s): return open.call(c + s))
				if seen and worth / (float(cost[c]) + 0.5) > float(best[0]):
					best = [worth / (float(cost[c]) + 0.5), c]
			for s in L.SIDES:
				var q: Vector2i = c + s
				var way := step if open.call(q) else (step + float(secs.call(q)) if can.call(q) else -1.0)
				if way >= 0.0 and float(cost[c]) + way < float(cost.get(q, 1e9)):
					cost[q] = float(cost[c]) + way
					prev[q] = c
					queue.append([cost[q], q])
		if float(best[0]) < 0.0:   # nothing in sight: straight on into the rock
			for q in cost:
				if not open.call(q) and can.call(q):
					best = [0.0, q]
					break
			if float(best[0]) < 0.0:
				break
		var path: Array = [best[1]]
		while prev.has(path.back()) and prev[path.back()] != at:
			path.append(prev[path.back()])
		path.reverse()
		for c in path:
			if not open.call(c):
				var worth := float(ore.call(c))
				out["secs"] += float(secs.call(c))
				out["gold"] += worth
				out["ore"] += 1 if worth > 0.0 else 0
				out["cuts"] += 1
				var more: Dictionary = cut.call(c)
				for x in 3:
					for z in 3:
						kept[0].erase(c + Vector2i(x - 1, z - 1))
				kept[0] = {} if float(more.get("finds", 0.0)) > 0.0 else kept[0]
				out["stone"] += float(more.get("stone", 0.0))
				out["finds"] += float(more.get("finds", 0.0))
			out["secs"] += step
		at = best[1]
	return out


func _dig_below(d: GameDynasty, band: String, c: Dictionary) -> Dictionary:
	d.under.erase("dug")
	var from := Vector2i(c["c"])   # (then to the nearest wall)
	var way := {from: true}
	var queue: Array = [from]
	var i := 0
	while i < queue.size():
		from = queue[i]
		i += 1
		if L.SIDES.any(func(s): return G.why_not(d, band, from + s) == ""):
			break
		for s in L.SIDES:
			if not way.has(from + s) and L.walkable(G.kind_at(d, band, (from + s).x, (from + s).y)):
				way[from + s] = true
				queue.append(from + s)
	return _greedy(from,
		func(t): return L.walkable(G.kind_at(d, band, t.x, t.y)),
		func(t): return G._ground_why(d.seed_value, band, t) == "",
		func(t):
			var m := G.seam_at(d.seed_value, band, t.x, t.y)
			return 0.0 if m == "" else 1.5 * _price(d, m),
		func(t): return G.effort(d, G.land_at(d.seed_value, band, t)) * per_effort,
		func(t):
			d.heir.hp = d.heir.max_hp()
			var gold := d.heir.gold
			var before: Dictionary = (d.stores.get("materials", {}) as Dictionary).duplicate()
			var hollow := not G.pocket_at(d.seed_value, band, t).is_empty()
			G.cut(d, band, t)
			var got := float(d.heir.gold - gold)
			if hollow:
				for m in d.stores.get("materials", {}):
					if m != "stone":
						got += float(int(d.stores["materials"][m]) - int(before.get(m, 0))) * _price(d, m)
			return {"stone": float(GameCraft.have(d, "stone") - int(before.get("stone", 0))) * _price(d, "stone"), "finds": got})


func _dig_above(d: GameDynasty, y: int) -> Dictionary:
	d.mine = {}
	var site := GameDelve.site()
	GameMine.mark_open(d, site, 400, y, 400)
	var mc := GameDelve.cfg("mines")
	return _greedy(Vector2i(400, 400),
		func(t): return GameMine.is_dug(d, site, t.x, y, t.y),
		func(_t): return true,
		func(t):
			var m := GameMine.ore_here(d, site, t.x, y, t.y)
			if m != "":
				return (1.5 + mini(int(mc["rich_max"]), y / int(mc["rich_every"]))) * _price(d, m)
			m = GameDelve.mineral_at(d, t.x, y, t.y)
			return 0.0 if m == "" else (float(GameDelve.mineral_row(m)["qty"][0]) + float(GameDelve.mineral_row(m)["qty"][1])) * 0.5 * _price(d, m),
		func(t): return GameMine.effort(d, site, t.x, y, t.y, d.heir.stat("str")) * per_effort,
		func(t):
			GameMine.dig(d, site, t.x, y, t.y)
			return {})


## [gold, seconds] of taking everything that grows in a band, always going to the nearest left, along the ground.
func _gather(d: GameDynasty, band: String) -> Array:
	var left := {}
	for s in L.layout(d.seed_value, band)["spots"]:
		if str(s["kind"]) == "node":
			left[s["at"]] = str(s["key"])
	d.under.erase("dug")
	var at := Vector2i(L.layout(d.seed_value, band)["caverns"][0]["c"])
	var secs := 0.0
	var gold := 0.0
	while not left.is_empty():
		var dist := {at: 0}
		var queue: Array = [at]
		var i := 0
		var to := Vector2i(-1, -1)
		while i < queue.size() and to.x < 0:
			var c: Vector2i = queue[i]
			i += 1
			for s in L.SIDES:
				var q: Vector2i = c + s
				if left.has(q):
					to = q
					at = c
					secs += (dist[c] + 1) * step
					break
				if not dist.has(q) and L.walkable(str(L.block_cells(d.seed_value, band, L.block_at(q.x, q.y)).get(GameInterior.key(q.x, q.y), ""))):
					dist[q] = dist[c] + 1
					queue.append(q)
		if to.x < 0:
			break
		var had := d.heir.gold
		var before: Dictionary = (d.stores.get("materials", {}) as Dictionary).duplicate()
		GameUnderworld.command(d, {"do": "take", "band": band, "key": left[to]})
		gold += d.heir.gold - had
		for m in d.stores.get("materials", {}):
			gold += float(int(d.stores["materials"][m]) - int(before.get(m, 0))) * _price(d, m)
		left.erase(to)
	return [gold, secs]
