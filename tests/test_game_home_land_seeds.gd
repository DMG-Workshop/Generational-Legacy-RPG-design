## The home map made from the seed (GameHomeLand), swept over many seeds: on every one, every place is on the map, apart from the others,
## dry and in its own biome; the start town and the heir's first tile are dry; every place can be walked to from the start town over the
## land (a flood along the roads by the walker's own climb and drop, four ways and never through a wall or a building but by the gates,
## trees and rocks aside); no road lies under a river or a lake; the realms' gates and the underworld's shaft stand on dry open ground;
## rivers never rise downstream and end in the sea, a lake or another river; the border is the moat's ocean (no seam); the gates and
## the shaft can be walked to as well; the walls and the airships' masts stand where walls.json and airships.json ask; lakes lie on low
## ground, never open into the sea, and with the rivers leave the inland mostly land; and the wilds' landmarks fixed by water have it.
## Run: godot --headless --path . -s res://tests/test_game_home_land_seeds.gd -- [seeds=1-50]
extends SceneTree

const STEPS: Array[Vector2i] = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]   # (the floods step four ways: never a corner)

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
		if not str(a["type"]) in ["plot", "farm"]:   # (ground of the land's own, no place)
			var t := GameWorldGen.tile(d, x, z)
			if str(t["biome"]) != str(a["biome"]) or str(t["place"]) != str(a["id"]):
				bad.append("%s is not in its own biome (%s)" % [a["id"], t["biome"]])
	ok(bad.is_empty(), "seed %d: every place on the map, apart, dry and in its own biome %s" % [sd, str(bad)])
	# the family's plot: dry, flat, clear of trees, rocks and the town's buildings and walls, and cleared ground to the land
	var plot := GameWorldGen.plot(str(GameData.world["start"]))
	var pr := int(plot["radius"])
	var plot_bad := 0
	var plot_h := {}
	for dz in range(-pr, pr + 1):
		for dx in range(-pr, pr + 1):
			if Vector2(dx, dz).length() > float(pr):
				continue
			var px := int(plot["x"]) + dx
			var pz := int(plot["z"]) + dz
			var pt := GameWorldGen.tile(d, px, pz)
			plot_h[int(pt["height"])] = true
			if pt["water"] or str(pt["body"]) != "" or not (pt["node"] as Dictionary).is_empty() or GameTown.blocks(px, pz) or GameWalls.kind_at(px, pz) != "":
				plot_bad += 1
	ok(plot_bad == 0 and plot_h.size() == 1 and GameWorldGen.in_anchor_ground(int(plot["x"]), int(plot["z"])), "seed %d: the plot is dry, flat and clear (%d tiles not, %d heights)" % [sd, plot_bad, plot_h.size()])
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
	# lakes lie on low ground and never open into the sea; inland the land is mostly land (the rules the authored map's water keeps)
	var high_lakes := 0
	for l in GameHomeLand.lakes(sd):
		if float(l["level"]) >= float(w["lake_land_max"]):
			high_lakes += 1
	var by_sea := 0
	for z in range(0, n, 2):
		for x in range(0, n, 2):
			if GameWorldGen.body_at(sd, x, z) != "lake":
				continue
			for off in [Vector2i(2, 0), Vector2i(-2, 0), Vector2i(0, 2), Vector2i(0, -2)]:
				if GameWorldGen.body_at(sd, x + off.x, z + off.y) == "sea":
					by_sea += 1
	ok(high_lakes == 0 and by_sea == 0, "seed %d: every lake lies under %d and no sea touches one (%d high, %d by the sea)" % [sd, int(w["lake_land_max"]), high_lakes, by_sea])
	var inland := 0
	for i in 3000:
		var x := 60 + (i * 53) % 520
		var z := 60 + (i * 131) % 520
		var b := GameWorldGen.body_at(sd, x, z)
		if b == "lake" or b == "river":
			inland += 1
	# every landmark the wilds fix by water (Mirefen's fishing) finds water in its area and is placed
	var want := 0
	for id in GameWilds.data()["areas"]:
		for f in GameWilds.data()["areas"][id].get("fixed", []):
			if str(GameWildsSites._def(str(f["kind"])).get("need", "")) == "water":
				want += 1
	GameWildsSites._ensure(d)
	var placed := 0
	for lm in GameWildsSites._fixed:
		if str(GameWildsSites._def(str(lm["kind"])).get("need", "")) == "water":
			placed += 1
	ok(want > 0 and placed == want, "seed %d: every landmark the wilds set by water is placed by water (%d of %d)" % [sd, placed, want])
	ok(float(inland) / 3000.0 < 0.12, "seed %d: inland is mostly land (%.1f%% lakes and rivers)" % [sd, 100.0 * float(inland) / 3000.0])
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


## The places a walker reaches from the start town, flooding the land within `band` tiles of a road (by the walker's climb and drop, four
## ways, never through a wall or a building but by the gates; trees and rocks aside). Reaching them inside the band proves they can be reached at all.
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
		for o in STEPS:
			var nx := c.x + o.x
			var nz := c.y + o.y
			var key := GameWorldGen.tile_key(nx, nz)
			if seen.has(key) or not GameWorldGen.in_home(nx, nz) or GameWorldGen.water_at(sd, nx, nz) or _shut(nx, nz):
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


## Whether a walker from tile p comes to land in `seen` (by the walker's climb and drop, four ways, by the gates): the open tiles nearest the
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
		for o in STEPS:
			var nx := c.x + o.x
			var nz := c.y + o.y
			var key := GameWorldGen.tile_key(nx, nz)
			if been.has(key) or not GameWorldGen.in_home(nx, nz) or GameWorldGen.water_at(sd, nx, nz) or _shut(nx, nz):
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


## Whether a walker cannot stand on a tile for a wall (a gate is open) or a town's building.
func _shut(x: int, z: int) -> bool:
	return GameWalls.blocks(x, z) or GameTown.blocks(x, z)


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
			dry[z * n + x] = 0 if GameWorldGen.water_at(sd, x, z) or _shut(x, z) else 1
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
		for o in STEPS:
			var nx := cx + o.x
			var nz := cz + o.y
			if nx < 0 or nz < 0 or nx >= n or nz >= n:
				continue
			var ni := nz * n + nx
			if seen[ni] == 1 or dry[ni] == 0:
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
