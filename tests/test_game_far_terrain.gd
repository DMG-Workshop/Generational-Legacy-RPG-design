## The look of the far land's terrain (GameFarLand), measured: the coast is a beach along the shore, not a wide band of inland sand; rivers on
## high ground run on with a width of a tile or more or end, never as a dotted chain of one-tile ponds; and rivers meander instead of running
## dead straight along the axes. The home map is not looked at here (its land is locked by test_game_far_land's HOME and the other digests).
## Run: godot --headless --path . -s res://tests/test_game_far_terrain.gd
extends SceneTree

const SEEDS := [5, 1234]
## The most rows (or columns) one after another a river may keep the very same stretch from bank to bank: a river bends.
const STRAIGHT := 32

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
	for t in ["test_coast", "test_rivers"]:
		var t0 := Time.get_ticks_msec()
		call(t)
		print("  (%s: %.1f s)" % [t, float(Time.get_ticks_msec() - t0) / 1000.0])
	print("far terrain tests: %d checks, %d failures" % [checks, fails])
	quit(1 if fails > 0 else 0)


## A scatter of far tiles (a fixed walk of numbers: the same on every run), clear of the home map's sea.
func _scatter(n: int, seed_value: int) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var r := GameWorldGen.bounds()
	var out: Array = []
	while out.size() < n:
		var p := Vector2i(rng.randi_range(r.position.x + 600, r.end.x - 601), rng.randi_range(r.position.y + 600, r.end.y - 601))
		if absi(p.x - 320) > 2000 or absi(p.y - 320) > 2000:
			out.append(p)
	return out


func _is_sea(seed_value: int, x: int, z: int) -> bool:
	return int(round(GameFarLand.ground_at(seed_value, x, z))) < int(GameWorldGen.setting("sea_level"))


## How far a tile is from the sea, looking along 32 rays a tile at a time up to `reach` (an upper bound of the true distance; reach + 1 when
## no ray meets the sea).
func _sea_distance(seed_value: int, p: Vector2i, reach: int) -> int:
	for r in range(1, reach + 1):
		for k in 32:
			var a := TAU * float(k) / 32.0
			if _is_sea(seed_value, p.x + int(round(cos(a) * float(r))), p.y + int(round(sin(a) * float(r)))):
				return r
	return reach + 1


func _quantile(sorted: Array, q: float) -> int:
	if sorted.is_empty():
		return -1
	return int(sorted[clampi(int(float(sorted.size() - 1) * q), 0, sorted.size() - 1)])


## The coast is a narrow beach: a small share of the far land, and every coast tile a few tiles from the sea.
func test_coast() -> void:
	var reach := 60
	for sd in SEEDS:
		var land := 0
		var coast: Array = []
		for p in _scatter(6000, 31 + sd):
			if _is_sea(sd, p.x, p.y):
				continue
			land += 1
			if GameFarLand.biome_at(sd, p.x, p.y) == "coast":
				coast.append(p)
		var dist: Array = []
		for p in coast:
			dist.append(_sea_distance(sd, p, reach))
		dist.sort()
		var share := float(coast.size()) / float(maxi(land, 1))
		print("COAST seed %d: %d of %d land tiles coast (%.1f%%); distance to the sea: median %d, 90%% %d, 99%% %d, most %d (%d is 'over %d')" % [sd, coast.size(), land, share * 100.0,
				_quantile(dist, 0.5), _quantile(dist, 0.9), _quantile(dist, 0.99), _quantile(dist, 1.0), reach + 1, reach])
		ok(share > 0.003 and share < 0.05, "seed %d: the coast is a thin share of the far land (%.1f%%)" % [sd, share * 100.0])
		ok(_quantile(dist, 0.5) <= 10 and _quantile(dist, 0.9) <= 20 and _quantile(dist, 1.0) <= 40, "seed %d: the coast lies along the sea (median %d, 90%% %d, most %d tiles)" % [sd, _quantile(dist, 0.5), _quantile(dist, 0.9), _quantile(dist, 1.0)])
		# And a coast is still found along the shore: most land tiles beside the sea are coast.
		var shore := 0
		var beach := 0
		for p in _scatter(20000, 77 + sd):
			if _is_sea(sd, p.x, p.y) or not _is_sea(sd, p.x + 3, p.y):
				continue
			var b := GameFarLand.biome_at(sd, p.x, p.y)
			if b in ["hills", "mountains", "volcanic"]:
				continue
			shore += 1
			if b == "coast":
				beach += 1
		print("COAST seed %d: %d of %d low land tiles three tiles from the sea are coast" % [sd, beach, shore])
		ok(shore > 0 and beach * 10 >= shore * 7, "seed %d: the low shore is a beach (%d of %d)" % [sd, beach, shore])


## Far windows of land with a river in them, found by a coarse walk from a fixed start, every other one on ground at least `high` (where the
## rivers thin out): [Vector2i corner].
func _river_windows(seed_value: int, n: int, side: int, high: float) -> Array:
	var out: Array = []
	var rng := RandomNumberGenerator.new()
	rng.seed = 900 + seed_value
	var r := GameWorldGen.bounds()
	var tries := 0
	while out.size() < n and tries < 40000:
		tries += 1
		var p := Vector2i(rng.randi_range(r.position.x + 2000, r.end.x - 2000), rng.randi_range(r.position.y + 2000, r.end.y - 2000))
		if absi(p.x - 320) < 3000 and absi(p.y - 320) < 3000:
			continue
		if str(GameFarLand.natural(seed_value, p.x, p.y)[2]) in ["river", "ford"] and (out.size() % 2 == 0 or GameFarLand.ground_at(seed_value, p.x, p.y) >= high):
			out.append(p - Vector2i(side / 2, side / 2))
	return out


func _wet(body: String) -> bool:
	return body == "river" or body == "ford" or body == "lake"


## Rivers on any ground: no river tile stands alone (a pond with its own shore), no little bits of river (a dotted chain), and no river runs
## dead straight along an axis for long.
func test_rivers() -> void:
	var side := 96
	var lonely_all := 0
	var bits_all := 0
	var straight_all := 0
	var high_tiles := 0
	var axis_on := 0
	var axis_all := 0
	var jobs: Array = [[77, Vector2i(-3734, -3734)]]   # (seed 77: where a river ran straight down x = -3686 for 66 tiles, before the river field was warped and turned)
	for sd in SEEDS:
		var wins := _river_windows(sd, 12, side, float(GameWorldGen.setting("water")["river_fade_from"]) + 6.0)
		ok(wins.size() >= 8, "seed %d: rivers are found in the far land (%d windows)" % [sd, wins.size()])
		for c in wins:
			jobs.append([sd, c])
	for job in jobs:
		var sd: int = job[0]
		var c: Vector2i = job[1]
		var body := {}
		var hi := {}
		for z in range(-1, side + 1):
			for x in range(-1, side + 1):
				var s := GameFarLand.natural(sd, c.x + x, c.y + z)
				body[Vector2i(x, z)] = str(s[2])
				hi[Vector2i(x, z)] = float(GameFarLand.ground_at(sd, c.x + x, c.y + z))
		# Lonely river tiles: no water among the eight neighbours.
		var lonely := 0
		for z in side:
			for x in side:
				var b: String = body[Vector2i(x, z)]
				if b != "river" and b != "ford":
					continue
				if float(hi[Vector2i(x, z)]) >= float(GameWorldGen.setting("water")["river_fade_from"]):
					high_tiles += 1
				var alone := true
				for o in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 1), Vector2i(-1, -1), Vector2i(1, -1), Vector2i(-1, 1)]:
					if _wet(str(body[Vector2i(x, z) + o])):
						alone = false
				if alone:
					lonely += 1
		# Little bits: a body of river (joined side by side or corner to corner) of 3 tiles or fewer, not touching the window's edge.
		var bits := 0
		var seen := {}
		for z in side:
			for x in side:
				var q0 := Vector2i(x, z)
				if seen.has(q0) or not _wet(str(body[q0])):
					continue
				var stack: Array = [q0]
				seen[q0] = true
				var size := 0
				var edge := false
				while not stack.is_empty():
					var q: Vector2i = stack.pop_back()
					size += 1
					if q.x <= 0 or q.y <= 0 or q.x >= side - 1 or q.y >= side - 1:
						edge = true
					for o in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 1), Vector2i(-1, -1), Vector2i(1, -1), Vector2i(-1, 1)]:
						var nq: Vector2i = q + o
						if nq.x < 0 or nq.y < 0 or nq.x >= side or nq.y >= side or seen.has(nq) or not _wet(str(body[nq])):
							continue
						seen[nq] = true
						stack.append(nq)
				if size <= 3 and not edge:
					bits += 1
		# Straight runs: a river whose middle stays within a tile of one row (column) for many columns (rows).
		var straight := maxi(_straight(body, side, false), _straight(body, side, true))
		var axis := _along_axes(body, side)
		axis_on += int(axis[0])
		axis_all += int(axis[1])
		lonely_all += lonely
		bits_all += bits
		straight_all = maxi(straight_all, straight)
		if lonely > 0 or bits > 0 or straight > STRAIGHT:
			print("  window at %s (seed %d): %d lonely river tiles, %d little bits, straight for %d" % [str(c), sd, lonely, bits, straight])
	print("AXIS: %d of %d river tiles lie along an axis (%.1f%%)" % [axis_on, axis_all, 100.0 * float(axis_on) / float(maxi(axis_all, 1))])
	print("RIVERS: %d lonely river tiles, %d little bits of river, longest straight run %d tiles, %d river tiles on ground at or over the fade" % [lonely_all, bits_all, straight_all, high_tiles])
	ok(lonely_all == 0, "no river tile stands alone as a pond (%d)" % lonely_all)
	ok(bits_all == 0, "no river breaks into little bits (%d)" % bits_all)
	ok(axis_all > 300 and float(axis_on) < 0.1 * float(axis_all), "rivers run every way, not along the axes (%d of %d river tiles on a stretch within 4 degrees of an axis)" % [axis_on, axis_all])
	ok(straight_all <= STRAIGHT, "no river runs dead straight along an axis for long (%d tiles)" % straight_all)


## The longest run of rows (columns when `cols`) one after another across which a river keeps its middle within a tile of where the run
## began: a river that bends drifts off its line, one laid along an axis does not.
func _straight(body: Dictionary, side: int, cols: bool) -> int:
	var best := 0
	var prev: Array = []   # the stretches of river of the row before: [from, to, run, middle the run began at]
	for a in side:
		var now: Array = []
		var start := -1
		for b in side + 1:
			var q := Vector2i(a, b) if cols else Vector2i(b, a)
			var wet := b < side and (str(body[q]) == "river" or str(body[q]) == "ford")
			if wet and start < 0:
				start = b
			elif not wet and start >= 0:
				var mid := float(start + b - 1) * 0.5
				var run := 1
				var began := mid
				for p in prev:
					if int(p[0]) < b and int(p[1]) > start and absf(mid - float(p[3])) <= 1.0:   # (it overlaps a stretch of the row before, near its line)
						run = int(p[2]) + 1
						began = float(p[3])
						break
				now.append([start, b, run, began])
				best = maxi(best, run)
				start = -1
		prev = now
	return best


## [along, all]: of the river tiles away from the window's edge (every third row and column), how many lie on a stretch of river running
## within 4 degrees of an axis: the long axis of the river tiles within 7 tiles of it (no lakes near). Rivers of every bearing alike would
## put about 9% (16 of 180 degrees) along an axis.
func _along_axes(body: Dictionary, side: int) -> Array:
	var along := 0
	var all := 0
	for z in range(8, side - 8, 3):
		for x in range(8, side - 8, 3):
			if not str(body[Vector2i(x, z)]) in ["river", "ford"]:
				continue
			var n := 0
			var sx := 0.0
			var sz := 0.0
			var sxx := 0.0
			var szz := 0.0
			var sxz := 0.0
			var lake := false
			for dz in range(-7, 8):
				for dx in range(-7, 8):
					if dx * dx + dz * dz > 49:
						continue
					var b := str(body[Vector2i(x + dx, z + dz)])
					if b == "lake":
						lake = true
					if b == "river" or b == "ford":
						n += 1
						sx += float(dx)
						sz += float(dz)
						sxx += float(dx * dx)
						szz += float(dz * dz)
						sxz += float(dx * dz)
			if lake or n < 8:
				continue
			var mx := sx / float(n)
			var mz := sz / float(n)
			var cxx := sxx / float(n) - mx * mx
			var czz := szz / float(n) - mz * mz
			var cxz := sxz / float(n) - mx * mz
			if absf(cxx - czz) + absf(cxz) < 1.0:   # (no clear long axis: a bend or a meeting of rivers)
				continue
			var off := fposmod(rad_to_deg(0.5 * atan2(2.0 * cxz, cxx - czz)), 90.0)
			all += 1
			if off <= 4.0 or off >= 86.0:
				along += 1
	return [along, all]
