## The home map made from the seed (GameHomeLand), swept over many seeds: on every one, every place is on the map, apart from the others,
## dry and in its own biome; the start town and the heir's first tile are dry; every place can be walked to from the start town over the
## land (a flood along the roads by the walker's own climb and drop, no corner cutting, trees and rocks aside); no road lies under a river
## or a lake; the realms' gates and the underworld's shaft stand on dry open ground; rivers never rise downstream and end in the sea, a lake
## or another river; the border is the moat's ocean (no seam); the gates and the shaft can be walked to as well; and the walls and the
## airships' masts stand where walls.json and airships.json ask.
## Run: godot --headless --path . -s res://tests/test_game_home_land_seeds.gd -- [seeds=1-50]
extends SceneTree

var fails := 0
var checks := 0


func ok(cond: bool, what: String) -> void:
	checks += 1
	if not cond:
		fails += 1
		print("FAIL: ", what)


func _init() -> void:
	_run.call_deferred()


## The seeds this file sweeps (the files test_game_home_land_seeds_2 to _5 sweep the next tens, so CI runs them side by side).
func _range() -> String:
	return "1-10"


func _seeds() -> Array:
	var spec := _range()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("seeds="):
			spec = a.substr(6)
	var p := spec.split("-")
	var out: Array = []
	for s in range(int(p[0]), int(p[p.size() - 1]) + 1):
		out.append(s)
	return out


func _run() -> void:
	GameData.load_all()
	var t0 := Time.get_ticks_msec()
	var seeds := _seeds()
	for sd in seeds:
		sweep(int(sd))
	print("swept %d seeds in %d ms" % [seeds.size(), Time.get_ticks_msec() - t0])
	print("home land seed tests: %d checks, %d failures" % [checks, fails])
	quit(1 if fails > 0 else 0)


func sweep(sd: int) -> void:
	var d := GameDynasty.new_game(sd, "Tess", "warrior", "faetouched", "human")
	d.pending_event = {}
	var n := GameWorldGen.home_size()
	var w: Dictionary = GameWorldGen.setting("water")
	var zones := GameWorldGen.zones()
	# the places: on the map, apart, dry round their ground, in their own biome
	var bad: Array = []
	for a in zones:
		var x := int(a["x"])
		var z := int(a["z"])
		var r := int(a["radius"])
		if not GameWorldGen.in_home(x, z, r + 20):
			bad.append("%s off the map" % a["id"])
		for b in zones:
			if str(b["id"]) < str(a["id"]) and Vector2(float(x), float(z)).distance_to(Vector2(float(b["x"]), float(b["z"]))) < float(r + int(b["radius"])) + 12.0:
				bad.append("%s crowds %s" % [a["id"], b["id"]])
		var reach := r + int(w["clear_inner"])
		for k in 24:
			var at := Vector2(float(x), float(z)) + Vector2.from_angle(TAU * float(k) / 24.0) * float(reach) * float(k % 3) / 2.0
			if GameWorldGen.body_at(sd, int(at.x), int(at.y)) != "":
				bad.append("%s has water on its ground" % a["id"])
				break
		if str(a["type"]) != "plot":
			var t := GameWorldGen.tile(d, x, z)
			if str(t["biome"]) != str(a["biome"]) or str(t["place"]) != str(a["id"]):
				bad.append("%s is not in its own biome (%s)" % [a["id"], t["biome"]])
	ok(bad.is_empty(), "seed %d: every place on the map, apart, dry and in its own biome %s" % [sd, str(bad)])
	var s := GameSandbox.start(d)
	ok(GameWorldGen.body_at(sd, s.heir.x, s.heir.y) == "" and GameWorldGen.in_home(s.heir.x, s.heir.y), "seed %d: the heir starts on dry land (%s)" % [sd, str(s.heir)])
	# what the data fixes on the authored map (the realms' gates, the underworld's shaft) is moved to dry ground off every place's
	var fixed: Array = GameSpaces.data()["realm_gates"].values()
	fixed.append(GameSpaces.data()["underworld"]["shaft"])
	var astray: Array = []
	for t in fixed:
		var p := GameWorldGen.home_point(int(t[0]), int(t[1]))
		if GameWorldGen.body_at(sd, p.x, p.y) != "" or GameWorldGen.in_anchor_ground(p.x, p.y) or not GameWorldGen.in_home(p.x, p.y, 8):
			astray.append(p)
	ok(astray.is_empty(), "seed %d: the realms' gates and the underworld's shaft stand on dry open ground %s" % [sd, str(astray)])
	# the towns' walls stand on dry, flat ground and the airships' masts on dry walkable ground off the posts and stalls (the checks
	# walls.json and airships.json make of the authored map)
	var wet_walls := GameWalls.wet_walls(GameWalls.data(), sd)
	ok(wet_walls.is_empty(), "seed %d: the walls stand on dry flat ground %s" % [sd, str(wet_walls)])
	var masts := GameAirship.masts_on(GameAirship.data(), sd)
	ok(masts.is_empty(), "seed %d: the masts stand on dry walkable ground %s" % [sd, str(masts)])
	# roads never under a river or a lake
	var wet := 0
	for r in GameWorldGen.roads():
		var a := Vector2(float(r[0]), float(r[1]))
		var b := Vector2(float(r[2]), float(r[3]))
		var steps := int(a.distance_to(b))
		for i in steps + 1:
			var p := a.lerp(b, float(i) / float(maxi(1, steps)))
			var body := GameWorldGen.body_at(sd, roundi(p.x), roundi(p.y))
			if body == "river" or body == "lake" or body == "sea":
				wet += 1
	ok(wet == 0, "seed %d: no road runs under water (%d)" % [sd, wet])
	# rivers
	var up := 0
	var lost := 0
	var rivers := GameHomeLand.rivers(sd)
	for r in rivers:
		var lv: PackedFloat32Array = r["levels"]
		for i in range(1, lv.size()):
			if lv[i] > lv[i - 1] + 0.001:
				up += 1
		if str(r["end"]) == "river":
			continue
		var p: PackedVector2Array = r["points"]
		var last := p[p.size() - 1]
		var hit := false
		for dz in range(-5, 6):
			for dx in range(-5, 6):
				if GameWorldGen.body_at(sd, int(last.x) + dx, int(last.y) + dz) == ("sea" if str(r["end"]) == "sea" else "lake"):
					hit = true
		if not hit:
			lost += 1
	ok(not rivers.is_empty() and up == 0 and lost == 0, "seed %d: %d rivers, none rising downstream (%d) and each ending at the sea, a lake or a river (%d not)" % [sd, rivers.size(), up, lost])
	# the seam: the border is the moat's ocean
	var floor_h := int(GameWorldGen.setting("sea_level")) - int(GameHomeLand.cfg("coast")["sea_floor"])
	var seam := 0
	for i in range(0, n, 2):
		for t in [Vector2i(i, 0), Vector2i(i, n - 1), Vector2i(0, i), Vector2i(n - 1, i)]:
			if GameWorldGen.body_at(sd, t.x, t.y) != "sea" or GameWorldGen.height_at(sd, t.x, t.y) != floor_h:
				seam += 1
	ok(seam == 0, "seed %d: no seam at the border (%d)" % [sd, seam])
	# every place reached over the land from the start town
	var seen := {}
	var got := _reach(sd, seen)
	var missing: Array = []
	for a in GameWorldGen.anchors():
		if not got.has(str(a["id"])):
			missing.append(str(a["id"]))
	if not missing.is_empty():   # (a mountain's way up can wind far from the road: flood the whole map)
		got = _flood(sd)
		missing = []
		for a in GameWorldGen.anchors():
			if not got.has(str(a["id"])):
				missing.append(str(a["id"]))
	ok(missing.is_empty(), "seed %d: every place can be walked to from %s (not: %s)" % [sd, str(GameData.world["start"]), str(missing)])
	# and so can what the data fixed on the authored map: a walk from each joins the land reached above
	var cut: Array = []
	for t in fixed:
		var p := GameWorldGen.home_point(int(t[0]), int(t[1]))
		if not _joins(sd, p, seen):
			cut.append(p)
	ok(cut.is_empty(), "seed %d: the realms' gates and the underworld's shaft can be walked to %s" % [sd, str(cut)])


## The places a walker reaches from the start town, flooding the land within `band` tiles of a road (by the walker's climb and drop, no
## corner cutting; trees and rocks aside). Reaching them inside the band proves they can be reached at all.
func _reach(sd: int, seen: Dictionary) -> Dictionary:
	var band := 12.0
	var mv: Dictionary = GamePath.data()["movers"]["walker"]
	var up := int(mv["max_climb"])
	var down := int(mv["max_drop"])
	var start_id := str(GameData.world["start"])
	var st := GameWorldGen.anchor(start_id)
	var q: Array = [Vector2i(int(st["x"]), int(st["z"]))]
	seen[GameWorldGen.tile_key(q[0].x, q[0].y)] = true
	var head := 0
	var in_band := func(x: int, z: int) -> bool:
		if GameWorldGen.road_distance(float(x), float(z)) <= band:
			return true
		for a in GameWorldGen.zones_near(float(x), float(z), 2.0):
			return true
		return false
	while head < q.size():
		var c: Vector2i = q[head]
		head += 1
		var hc := GameWorldGen.height_at(sd, c.x, c.y)
		for dz in range(-1, 2):
			for dx in range(-1, 2):
				if dx == 0 and dz == 0:
					continue
				var nx := c.x + dx
				var nz := c.y + dz
				var key := GameWorldGen.tile_key(nx, nz)
				if seen.has(key) or not GameWorldGen.in_home(nx, nz) or GameWorldGen.water_at(sd, nx, nz):
					continue
				if dx != 0 and dz != 0 and (GameWorldGen.water_at(sd, nx, c.y) or GameWorldGen.water_at(sd, c.x, nz)):
					continue
				var dh := GameWorldGen.height_at(sd, nx, nz) - hc
				if dh > up or -dh > down:
					continue
				if not in_band.call(nx, nz):
					continue
				seen[key] = true
				q.append(Vector2i(nx, nz))
	var out := {}
	for a in GameWorldGen.anchors():
		if seen.has(GameWorldGen.tile_key(int(a["x"]), int(a["z"]))):
			out[str(a["id"])] = true
	return out


## Whether a walker from tile p comes to land in `seen` (by the walker's climb and drop, no corner cutting): the open tiles nearest the
## start town first, so a way that is there is found in a few thousand steps; given up after 80000.
func _joins(sd: int, p: Vector2i, seen: Dictionary) -> bool:
	var mv: Dictionary = GamePath.data()["movers"]["walker"]
	var up := int(mv["max_climb"])
	var down := int(mv["max_drop"])
	var st := GameWorldGen.anchor(str(GameData.world["start"]))
	var goal := Vector2(float(st["x"]), float(st["z"]))
	var buckets := {}
	var low := int(Vector2(p).distance_to(goal))
	buckets[low] = [p]
	var been := {GameWorldGen.tile_key(p.x, p.y): true}
	var steps := 0
	while steps < 80000:
		while low < 2000 and (not buckets.has(low) or (buckets[low] as Array).is_empty()):
			low += 1
		if low >= 2000:
			return false
		var c: Vector2i = (buckets[low] as Array).pop_back()
		steps += 1
		if seen.has(GameWorldGen.tile_key(c.x, c.y)):
			return true
		var hc := GameWorldGen.height_at(sd, c.x, c.y)
		for dz in range(-1, 2):
			for dx in range(-1, 2):
				var nx := c.x + dx
				var nz := c.y + dz
				var key := GameWorldGen.tile_key(nx, nz)
				if (dx == 0 and dz == 0) or been.has(key) or not GameWorldGen.in_home(nx, nz) or GameWorldGen.water_at(sd, nx, nz):
					continue
				if dx != 0 and dz != 0 and (GameWorldGen.water_at(sd, nx, c.y) or GameWorldGen.water_at(sd, c.x, nz)):
					continue
				var dh := GameWorldGen.height_at(sd, nx, nz) - hc
				if dh > up or -dh > down:
					continue
				been[key] = true
				var k := int(Vector2(float(nx), float(nz)).distance_to(goal))
				if not buckets.has(k):
					buckets[k] = []
				(buckets[k] as Array).append(Vector2i(nx, nz))
				low = mini(low, k)
	return false


## The places a walker reaches from the start town over the whole home map (as _reach, with no band).
func _flood(sd: int) -> Dictionary:
	var n := GameWorldGen.home_size()
	var mv: Dictionary = GamePath.data()["movers"]["walker"]
	var up := int(mv["max_climb"])
	var down := int(mv["max_drop"])
	var hs := PackedInt32Array()
	hs.resize(n * n)
	var dry := PackedByteArray()
	dry.resize(n * n)
	for z in n:
		for x in n:
			hs[z * n + x] = GameWorldGen.height_at(sd, x, z)
			dry[z * n + x] = 0 if GameWorldGen.water_at(sd, x, z) else 1
	var st := GameWorldGen.anchor(str(GameData.world["start"]))
	var seen := PackedByteArray()
	seen.resize(n * n)
	var q := PackedInt32Array([int(st["z"]) * n + int(st["x"])])
	seen[q[0]] = 1
	var head := 0
	while head < q.size():
		var c: int = q[head]
		head += 1
		var cx := c % n
		var cz := c / n
		for dz in range(-1, 2):
			for dx in range(-1, 2):
				var nx := cx + dx
				var nz := cz + dz
				if (dx == 0 and dz == 0) or nx < 0 or nz < 0 or nx >= n or nz >= n:
					continue
				var ni := nz * n + nx
				if seen[ni] == 1 or dry[ni] == 0:
					continue
				if dx != 0 and dz != 0 and (dry[cz * n + nx] == 0 or dry[nz * n + cx] == 0):
					continue
				var dh := hs[ni] - hs[c]
				if dh > up or -dh > down:
					continue
				seen[ni] = 1
				q.append(ni)
	var out := {}
	for a in GameWorldGen.anchors():
		if seen[int(a["z"]) * n + int(a["x"])] == 1:
			out[str(a["id"])] = true
	return out
