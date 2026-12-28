## The line the town walls are drawn along (ui/play/wall_line.gd) and what is drawn along it (ui/play/wall_paint.gd from above,
## ui/play/world3d_walls.gd in 2.5D): one line round every walled town but for its gates, near the tiles that block, smooth on a round or an
## oval town and straight from turret to turret on a square or an octagon one, run into its towers; the same on every call and worked out once;
## the 2.5D mesh the same whichever chunks it is built in, without a crack or two faces in one plane. The tiles that block, their gates and
## outlines are pinned by a digest taken before the walls were drawn along a line: the drawing moves nothing.
## Towns: an old save's round ones, the planned ones of a new game over SEEDS, far towns, and settlements' palisades and stone rings.
## Run: godot --headless --path . -s res://tests/test_game_wall_line.gd
extends SceneTree

const Walls := preload("res://ui/play/world3d_walls.gd")
const World3DView := preload("res://ui/play/world3d_view.gd")
const SEEDS := [77, 24, 14, 5, 7, 41, 42, 3]
const FAR_TOWNS := 12          # far towns at the least
const LINE_FROM_TILES := 0.75  # tiles: how far the line's middle may be from the nearest tile that blocks (its edge; 0 within it)
const TILES_FROM_LINE := 1.1   # how far the middle of a tile that blocks may be from the line
const STONE_IN_OPEN := 0.0     # no open tile's middle is in the wall's stone
const BEND := 16.0             # degrees: the sharpest joint on a curved wall
const FLAT := 0.5              # degrees: how far two joined stretches of a straight side may differ
## Every town's tiles and gates below, worked out by `_digest_of` on the code before the walls were drawn along a line.
const DIGESTS := {
	"old save": "c49241dd8aeb", "seed 77": "23da0e27f5f1", "seed 77 far 1": "78faaf89af5a",
	"seed 77 far 2": "970c193b0aee", "seed 24": "2e479d0f82db", "seed 24 far 1": "b15564a89f97",
	"seed 24 far 2": "5a9b4e572862", "seed 14": "444d733b3d59", "seed 14 far 1": "1de88c237f5b",
	"seed 14 far 2": "481918bd9cfc", "seed 5": "6c3c773c31a3", "seed 5 far 1": "fd95be37e802",
	"seed 5 far 2": "9fb3a3484066", "seed 7": "4253a5d08ed5", "seed 7 far 1": "155dc3650cde",
	"seed 7 far 2": "7955cfe5cda3", "seed 41": "9885e0a4e463", "seed 41 far 1": "bb898b07ff24",
	"seed 41 far 2": "5f4d51df0661", "seed 42": "e9d553f819e2", "seed 42 far 1": "429391db54f8",
	"seed 42 far 2": "95c43d8c46f1", "seed 3": "eaa698016d94", "seed 3 far 1": "9592f04a5eae",
	"seed 3 far 2": "ebf1a3bb5088", "settlement of seed 7, 2 homes, palisade": "60e8b8b613e0", "settlement of seed 7, 2 homes, wall": "115a08941f96",
	"settlement of seed 7, 6 homes, palisade": "60e8b8b613e0", "settlement of seed 7, 6 homes, wall": "115a08941f96", "settlement of seed 7, 10 homes, palisade": "60e8b8b613e0",
	"settlement of seed 7, 10 homes, wall": "115a08941f96", "settlement of seed 300, 2 homes, palisade": "77040ca331d4", "settlement of seed 300, 2 homes, wall": "36565cdb84f7",
	"settlement of seed 300, 6 homes, palisade": "77040ca331d4", "settlement of seed 300, 6 homes, wall": "36565cdb84f7", "settlement of seed 300, 10 homes, palisade": "77040ca331d4",
	"settlement of seed 300, 10 homes, wall": "36565cdb84f7", "settlement of seed 301, 2 homes, palisade": "d7ad70f9975b", "settlement of seed 301, 2 homes, wall": "294686c747fb",
	"settlement of seed 301, 6 homes, palisade": "d7ad70f9975b", "settlement of seed 301, 6 homes, wall": "294686c747fb", "settlement of seed 301, 10 homes, palisade": "d7ad70f9975b",
	"settlement of seed 301, 10 homes, wall": "294686c747fb", "settlement of seed 302, 2 homes, palisade": "f054bc67a9c8", "settlement of seed 302, 2 homes, wall": "8c467d0f7abf",
	"settlement of seed 302, 6 homes, palisade": "f054bc67a9c8", "settlement of seed 302, 6 homes, wall": "8c467d0f7abf", "settlement of seed 302, 10 homes, palisade": "f054bc67a9c8",
	"settlement of seed 302, 10 homes, wall": "8c467d0f7abf", "settlement of seed 303, 2 homes, palisade": "97da8a5a1979", "settlement of seed 303, 2 homes, wall": "2c3853f418db",
	"settlement of seed 303, 6 homes, palisade": "97da8a5a1979", "settlement of seed 303, 6 homes, wall": "2c3853f418db", "settlement of seed 303, 10 homes, palisade": "b905680715f7",
	"settlement of seed 303, 10 homes, wall": "1f7995ef980b", "settlement of seed 304, 2 homes, palisade": "434b0748a0ab", "settlement of seed 304, 2 homes, wall": "69d1ea0216d3",
	"settlement of seed 304, 6 homes, palisade": "434b0748a0ab", "settlement of seed 304, 6 homes, wall": "69d1ea0216d3", "settlement of seed 304, 10 homes, palisade": "be3017000afb",
	"settlement of seed 304, 10 homes, wall": "5898c36b0c74",
	# the home towns of world generation 3, taken when it came in
	"seed 77, world 3": "e8aa116ce2cc",
	"seed 24, world 3": "070074ff4233",
	"seed 14, world 3": "75c2c32b06eb",
	"seed 5, world 3": "80fe4975625f",
	"seed 7, world 3": "f8e1eeb5b00c",
	"seed 41, world 3": "168627e65f0d",
	"seed 42, world 3": "855ec6d2f001",
	"seed 3, world 3": "a99b96f3f3fa",
	# the towns of town_gen 4, taken when it came in
	"seed 77, town_gen 4": "c92c99dd49e1",
	"seed 77 far 1, town_gen 4": "78faaf89af5a",
	"seed 77 far 2, town_gen 4": "a90745f15cf3",
	"seed 24, town_gen 4": "2e479d0f82db",
	"seed 24 far 1, town_gen 4": "b15564a89f97",
	"seed 24 far 2, town_gen 4": "55fc18999b4b",
	"seed 14, town_gen 4": "bd45c9fa1818",
	"seed 14 far 1, town_gen 4": "1de88c237f5b",
	"seed 14 far 2, town_gen 4": "481918bd9cfc",
	"seed 5, town_gen 4": "37af4e9d86d9",
	"seed 5 far 1, town_gen 4": "fd95be37e802",
	"seed 5 far 2, town_gen 4": "1100c94aa9cc",
	"seed 7, town_gen 4": "0ad751a9a2b1",
	"seed 7 far 1, town_gen 4": "15b0418c580d",
	"seed 7 far 2, town_gen 4": "7955cfe5cda3",
	"seed 41, town_gen 4": "90e6167c4b1d",
	"seed 41 far 1, town_gen 4": "bb898b07ff24",
	"seed 41 far 2, town_gen 4": "5f4d51df0661",
	"seed 42, town_gen 4": "ddaacc2f2787",
	"seed 42 far 1, town_gen 4": "429391db54f8",
	"seed 42 far 2, town_gen 4": "95c43d8c46f1",
	"seed 3, town_gen 4": "f0d54579cce4",
	"seed 3 far 1, town_gen 4": "62d9a8c175ba",
	"seed 3 far 2, town_gen 4": "ebf1a3bb5088",
}

var fails := 0
var checks := 0
var worst := {"line": 0.0, "tiles": 0.0, "stone": INF, "bend": 0.0}
var seen := {}      # outline -> towns
var house: GameDynasty = null   # the game whose towns stand now


func ok(cond: bool, what: String) -> bool:
	checks += 1
	if not cond:
		fails += 1
		print("FAIL: ", what)
	return cond


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	GameData.load_all()
	test_old_save()
	test_home_and_far()
	test_settlements()
	test_every_outline()
	test_kept_once()
	test_no_ring()
	print("worst: line from tiles %.3f, tiles from line %.3f, open middle from line %.3f, bend %.2f; outlines %s" %
		[worst["line"], worst["tiles"], worst["stone"], worst["bend"], str(seen)])
	print("wall line tests: %d checks, %d failures" % [checks, fails])
	quit(1 if fails > 0 else 0)


func _dyn(seed_value: int, old: bool = false, town_gen: int = GameTownPlan.CURRENT, world_gen: int = 2) -> GameDynasty:
	var d := GameDynasty.new_game(seed_value, "Tess", "warrior", "faetouched", "human")
	d.pending_event = {}
	d.town_gen = town_gen
	d.world_gen = world_gen   # (2: the home map most of the digests were taken on)
	if old:
		d.world_gen = 0
		d.far_gen = 0
		d.town_gen = 0
	GameWorldGen.sync(d)
	GameTownPlan.use(seed_value, d.town_gen)
	house = d
	return d


# ---------------------------------------------------------------- the towns

func test_old_save() -> void:
	_dyn(77, true)
	for place in GameWalls.walled():
		_line_checks("old save", str(place))
		ok(str(WallLine.of(str(place))["shape"]) == "round", "an old save's %s is round" % place)
	_digest_check("old save", GameWalls.walled())
	_mesh_checks("old save", "hearthmere")


## The towns of town_gen 2 and 3 (saves keep them), those of world generation 2, and those of a new game's home map.
func test_home_and_far() -> void:
	_home_and_far(3, "")
	_home_and_far(GameTownPlan.CURRENT, ", town_gen %d" % GameTownPlan.CURRENT)
	for sd in SEEDS:
		_dyn(sd, false, GameTownPlan.CURRENT, GameWorldGen.WORLD_GEN)
		for place in GameWalls.walled():
			_line_checks("seed %d, world %d" % [sd, GameWorldGen.WORLD_GEN], str(place))
		_digest_check("seed %d, world %d" % [sd, GameWorldGen.WORLD_GEN], GameWalls.walled())


func _home_and_far(town_gen: int, tail: String) -> void:
	var far := 0
	for sd in SEEDS:
		var d := _dyn(sd, false, town_gen)
		for place in GameWalls.walled():
			_line_checks("seed %d" % sd, str(place))
		_digest_check("seed %d" % sd + tail, GameWalls.walled())
		if sd == SEEDS[0]:
			for place in GameWalls.walled():
				_mesh_checks("seed %d" % sd, str(place))
		var here: Array = []
		for i in 1600:
			var b := Vector2i(-20 + i % 40, -20 + i / 40)
			if here.size() >= 2:
				break
			if not GameFarPlaces.exists(b):
				continue
			for p in GameFarPlaces.places_of(sd, b):
				if str(p["type"]) != "town" or not bool(p.get("planned", false)) or here.size() >= 2:
					continue
				GameFarPlaces.follow(sd, int(p["x"]), int(p["z"]))
				var id := str(p["id"])
				if GameWalls.tiles(id).is_empty():
					continue
				here.append(id)
				_line_checks("seed %d far" % sd, id)
				_digest_check("seed %d far %d" % [sd, here.size()] + tail, [id])
				if far == 0:
					_mesh_checks("seed %d far" % sd, id)
				far += 1
		GameFarPlaces.follow(sd, d.sandbox_at.get("x", 0), d.sandbox_at.get("z", 0))
	ok(far >= FAR_TOWNS, "%d far towns were walked round" % far)


func test_settlements() -> void:
	var rings := 0
	var sizes := {}
	for sd in [7, 300, 301, 302, 303, 304]:
		for n in [2, 6, 10]:
			var d := _dyn(sd)
			d.heir.gold = 100000
			d.heir.age = 30.0
			GameCraft.add_material(d, "oak", 3000)
			GameCraft.add_material(d, "stone", 3000)
			var h := _grown(d, n)
			if h.is_empty():
				continue
			for works in [["palisade"], ["palisade", "wall"]]:
				GameWorks._write(h, {"list": works})
				GameSettle.sync(d)
				var id := str(h["id"])
				if GameWalls.tiles(id).is_empty():
					continue
				rings += 1
				sizes[n] = true
				var label := "settlement of seed %d, %d homes, %s" % [sd, n, works.back()]
				_line_checks(label, id)
				var pale: bool = works.size() == 1
				ok((WallLine.of(id)["segs"] as Array).all(func(s): return (str(s["mat"]) == "pale") == pale), "%s: drawn in its own stuff" % label)
				_digest_check(label, [id])
				if sd == 7 and n == 6:
					_mesh_checks(label, id)
	ok(rings >= 12 and sizes.size() >= 2, "%d settlements' rings were walked round, of %d sizes" % [rings, sizes.size()])


func _grown(d: GameDynasty, n: int) -> Dictionary:
	var mid := Vector2(GameWorldGen.home_bounds().get_center())
	for lm in GameWildsSites.within(d, mid.x, mid.y, 520.0):
		if str(lm["kind"]) != "ruin" or GameSettle.place_error(d, lm) != "" or (GameSettle.survey(d, lm)["lots"] as Array).size() < n + 1:
			continue
		var id := str(lm["id"])
		d.wilds["found"] = [id]
		d.wilds["used"] = {id: {"gen": d.gen, "n": 1}}
		d.wilds["cleared"] = {id: d.gen}
		if not bool(GameSettle.raise_hall(d, lm, "Stonewick")["ok"]):
			continue
		var h := GameKingdom.holding(d, GameSettle.id_of(lm))
		h["site"]["lots"][0][5] = GameKingdom._year(d)
		for i in n:
			h["site"]["lots"][i + 1][4] = "house"
			h["site"]["lots"][i + 1][5] = GameKingdom._year(d)
		h["homes"] = n
		GameSettle.changed()
		return h
	return {}


func test_every_outline() -> void:
	for shape in ["round", "square", "octagon", "oval", "ring"]:
		ok(int(seen.get(shape, 0)) >= 2, "%s walls were looked at (%d)" % [shape, int(seen.get(shape, 0))])


# ---------------------------------------------------------------- one town's line

func _line_checks(label: String, place: String) -> void:
	var what := "%s, %s" % [label, place]
	var tiles := GameWalls.tiles(place)
	var line := WallLine.of(place)
	var at := Vector2i(int(line["x"]), int(line["z"]))
	var segs: Array = line["segs"]
	var shape := str(line["shape"])
	seen[shape] = int(seen.get(shape, 0)) + 1
	if not ok(segs.size() > 20, "%s: its wall has a line" % what):
		return
	ok(bool(line["curved"]) == (shape in ["round", "oval"]), "%s: a %s wall is %s" % [what, shape, "a curve" if shape in ["round", "oval"] else "straight stretches"])
	# the same again, worked out anew
	var again := WallLine.build(tiles, GameWalls.gates(place), GameWalls.outline(place))
	ok(var_to_str(again) == var_to_str(line), "%s: the same line on every call" % what)
	# from the line to the tiles, and from the tiles to the line
	var solid := {}
	for key in tiles:
		var c: PackedStringArray = (key as String).split(",")
		if str(tiles[key]["k"]) != "gate":
			solid[Vector2i(int(c[0]), int(c[1])) - at] = true
	var far := 0.0
	for s in segs:
		for p in [s["a"], s["mid"], s["b"]]:
			far = maxf(far, _to_tiles(solid, p))
	worst["line"] = maxf(worst["line"], far)
	ok(far <= LINE_FROM_TILES, "%s: the line is never over %.2f tiles from a tile that blocks (%.3f)" % [what, LINE_FROM_TILES, far])
	var lone := 0.0
	var open := INF
	var sides := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
	var chain := {}
	for t in WallLine.ring(GameWalls.outline(place)):
		chain[t] = true
	for t in solid:
		var p := Vector2(t) + Vector2(0.5, 0.5)
		lone = maxf(lone, _to_line(line, p))
		for o in sides:
			var q: Vector2i = t + o
			if not solid.has(q) and not tiles.has("%d,%d" % [q.x + at.x, q.y + at.y]) and not chain.has(q):
				open = minf(open, _to_segs(segs, Vector2(q) + Vector2(0.5, 0.5)))
				for tw in line["towers"]:
					var off := (Vector2(q) + Vector2(0.5, 0.5) - (tw["c"] as Vector2)).abs()
					if tw["gate"] == "" and off.x < tw["half"].x and off.y < tw["half"].y:
						open = 0.0
	worst["tiles"] = maxf(worst["tiles"], lone)
	worst["stone"] = minf(worst["stone"], open)
	ok(lone <= TILES_FROM_LINE, "%s: no tile that blocks is over %.2f tiles from what is drawn (%.3f)" % [what, TILES_FROM_LINE, lone])
	ok(open >= WallLine.HALF + STONE_IN_OPEN, "%s: nobody on an open tile stands in the stone (%.3f)" % [what, open])
	_joined(what, line)
	_gates(what, place, line, at)


## The stretches of each run follow on without a gap or a step, bend gently (or not at all but at a turret), and end in towers.
func _joined(what: String, line: Dictionary) -> void:
	var segs: Array = line["segs"]
	var towers: Array = line["towers"]
	var bad: Array = []
	var bend := 0.0
	var ends: Array = []
	for i in segs.size():
		var s: Dictionary = segs[i]
		if bool(s["first"]):
			ends.append(s["a"])
		if bool(s["last"]):
			ends.append(s["b"])
			continue
		var t: Dictionary = segs[(i + 1) % segs.size()]
		if t["run"] != s["run"]:   # a wall without a gate or a gap closes on itself
			ends.append(s["b"])
			continue
		if not (s["b"] as Vector2).is_equal_approx(t["a"]) or not (s["nb"] as Vector2).is_equal_approx(t["na"]):
			bad.append("a gap at %s" % s["b"])
		var turn := absf(rad_to_deg(((s["b"] as Vector2) - s["a"]).angle_to((t["b"] as Vector2) - t["a"])))
		if bool(line["curved"]):
			bend = maxf(bend, turn)
			if turn > BEND:
				bad.append("a bend of %.1f at %s" % [turn, s["b"]])
		elif turn > WallLine.CORNER and str(line["shape"]) != "ring" and not towers.any(func(w): return (w["c"] as Vector2).distance_to(s["b"]) < WallLine.APART + 1.0):
			bad.append("a corner without a turret at %s" % s["b"])
	worst["bend"] = maxf(worst["bend"], bend)
	ok(bad.is_empty(), "%s: one wall, stretch on stretch: %s" % [what, str(bad.slice(0, 4))])
	if not bool(line["curved"]):   # long dead straight sides: far fewer directions than stretches
		var turns := 0
		for i in segs.size():
			var t: Dictionary = segs[(i + 1) % segs.size()]
			if not bool(segs[i]["last"]) and absf(rad_to_deg((segs[i]["n"] as Vector2).angle_to(t["n"]))) > FLAT:
				turns += 1
		ok(turns <= 28 and turns * 4 <= segs.size(), "%s: straight sides, %d corners in %d stretches" % [what, turns, segs.size()])
	var loose := 0
	for p in ends:
		var near := INF
		for w in towers:
			var off := ((p as Vector2) - (w["c"] as Vector2)).abs() - (w["half"] as Vector2)
			near = minf(near, maxf(off.x, off.y))
		if near > 0.0:
			loose += 1
	ok(loose == 0 or str(line["shape"]) == "ring", "%s: the wall runs into its towers at every gate (%d loose ends)" % [what, loose])


## The gates are where the game has them: a tower either side of the passage, square to the map, level with each other's lintel.
func _gates(what: String, place: String, line: Dictionary, at: Vector2i) -> void:
	var drawn := {}
	for g in line["gates"]:
		drawn[g["id"]] = g
	var half := float(int(GameWalls.setting("gate_width")) / 2) + 0.5
	for g in GameWalls.gates(place):
		if not ok(drawn.has(str(g["id"])) or str(line["shape"]) == "ring", "%s: gate %s is drawn" % [what, g["id"]]) or not drawn.has(str(g["id"])):
			continue
		var o: Dictionary = drawn[str(g["id"])]
		var axis := int(o["axis"])
		var mid := Vector2((g["centre"] as Vector2i) - at) + Vector2(0.5, 0.5)
		ok(o["centre"] == (g["centre"] as Vector2i) - at and absf(absf(o["a"][axis] - mid[axis]) - half) < 0.001 and absf(absf(o["b"][axis] - mid[axis]) - half) < 0.001,
			"%s: gate %s is as wide as its passage and in its middle" % [what, g["id"]])
		var pair: Array = (line["towers"] as Array).filter(func(t): return t["gate"] == str(g["id"]))
		ok(pair.size() == 2 and pair[0]["jamb"] == -pair[1]["jamb"], "%s: gate %s has a tower either side, facing each other" % [what, g["id"]])
	ok(drawn.size() == GameWalls.gates(place).size() or str(line["shape"]) == "ring", "%s: every gate is drawn" % what)


## How far a point is from the nearest tile that blocks (0 within one).
func _to_tiles(solid: Dictionary, p: Vector2) -> float:
	var best := INF
	var c := Vector2i(p.floor())
	for z in range(c.y - 3, c.y + 4):
		for x in range(c.x - 3, c.x + 4):
			if solid.has(Vector2i(x, z)):
				best = minf(best, Vector2(maxf(0.0, maxf(float(x) - p.x, p.x - float(x + 1))), maxf(0.0, maxf(float(z) - p.y, p.y - float(z + 1)))).length())
	return best


func _to_segs(segs: Array, p: Vector2) -> float:
	var best := INF
	for s in segs:
		if (s["mid"] as Vector2).distance_squared_to(p) < 16.0:
			best = minf(best, p.distance_to(Geometry2D.get_closest_point_to_segment(p, s["a"], s["b"])))
	return best


## How far a point is from the wall as drawn: its middle line, or a tower's box (0 within).
func _to_line(line: Dictionary, p: Vector2) -> float:
	var best := _to_segs(line["segs"], p)
	for t in line["towers"]:
		var off := ((p - (t["c"] as Vector2)).abs() - (t["half"] as Vector2)).max(Vector2.ZERO)
		best = minf(best, off.length())
	return best


# ---------------------------------------------------------------- the tiles are as they were

static func _digest_of(places: Array) -> String:
	var parts: Array = []
	places = places.duplicate()
	places.sort()
	for place in places:
		var tiles := GameWalls.tiles(str(place))
		var keys: Array = tiles.keys()
		keys.sort()
		for k in keys:
			var r: Dictionary = tiles[k]
			parts.append("%s|%s|%s|%s" % [k, r["k"], r.get("s", ""), r.get("m", "")])
		for g in GameWalls.gates(str(place)):
			parts.append("%s|%s|%s|%s" % [g["id"], g["centre"], g["inner"], g["outer"]])
	return "\n".join(parts).md5_text().left(12)


func _digest_check(label: String, places: Array) -> void:
	var got := _digest_of(places)
	if "digests" in OS.get_cmdline_user_args():
		print("DIGEST\t\"%s\": \"%s\"," % [label, got])
	ok(str(DIGESTS.get(label, "")) == got, "%s: the tiles that block and the gates are the very ones they were (%s)" % [label, got])


# ---------------------------------------------------------------- kept

func test_kept_once() -> void:
	_dyn(77)
	var place := str(GameWalls.walled()[0])
	var a := WallLine.of(place)
	var n: int = WallLine.made
	for i in 5:
		ok(is_same(WallLine.of(place), a), "a town's line is kept")
	ok(WallLine.made == n, "and not worked out again")
	var view := Rect2i(int(a["x"]) - 45, int(a["z"]) - 45, 90, 90)
	WallPaint.reset()
	WallPaint.pieces_in(view)
	ok(WallLine.made == n, "nor by the view from above")
	while true:   # painted ahead, a little a frame, until nothing is left to paint
		var before: int = WallPaint.painted
		WallPaint.ahead(view)
		if WallPaint.painted == before:
			break
	var painted: int = WallPaint.painted
	ok(painted > 50, "the stretches near the view are painted ahead (%d)" % painted)
	WallPaint.ahead(view)
	ok(WallPaint.painted == painted, "and only once each")
	_dyn(24)
	ok(not is_same(WallLine.of(place), a), "other plans, another line")


func test_no_ring() -> void:
	var none := WallLine.of("nowhere")
	ok((none["segs"] as Array).is_empty() and (none["towers"] as Array).is_empty(), "no wall, no line")
	ok((WallLine.build({}, [], {})["segs"] as Array).is_empty(), "and nothing goes wrong over an empty one")


# ---------------------------------------------------------------- the 2.5D mesh

func _tris(v, rect: Rect2i) -> Array:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var leaves := SurfaceTool.new()
	leaves.begin(Mesh.PRIMITIVE_TRIANGLES)
	Walls.build(v, st, leaves, rect)
	var out: Array = []
	for s in [st, leaves]:
		var arrays: Array = s.commit_to_arrays()
		if arrays[Mesh.ARRAY_VERTEX] == null:
			continue
		var p: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		for i in range(0, p.size(), 3):
			out.append([p[i], p[i + 1], p[i + 2]])
	return out


func _mesh_checks(label: String, place: String) -> void:
	var what := "%s, %s in 2.5D" % [label, place]
	var v: Node = World3DView.new()
	root.add_child(v)
	v.setup(house)
	var line := WallLine.of(place)
	var r: Rect2 = line["rect"]
	var whole := Rect2i(Vector2i(int(line["x"]), int(line["z"])) + Vector2i(r.position.floor()) - Vector2i(2, 2), Vector2i(r.size.ceil()) + Vector2i(5, 5))
	var all := _tris(v, whole)
	ok(all.size() > 500, "%s: %d triangles" % [what, all.size()])
	# chunk by chunk, the last first: the very same triangles, each once
	var n := int(World3DView.setting("chunk"))
	var lo := World3DView.chunk_of(whole.position.x, whole.position.y)
	var hi := World3DView.chunk_of(whole.end.x, whole.end.y)
	var parts: Array = []
	for cz in range(hi.y, lo.y - 1, -1):
		for cx in range(hi.x, lo.x - 1, -1):
			parts.append_array(_tris(v, Rect2i(cx * n, cz * n, n, n)))
	var a := all.map(func(t): return str(t))
	var b := parts.map(func(t): return str(t))
	a.sort()
	b.sort()
	ok(a == b, "%s: the same wall whichever chunk is built first (%d and %d triangles)" % [what, a.size(), b.size()])
	# where two stretches join, each of the two, built by itself, has its top's corners on the very same two points
	var cracks := 0
	var segs: Array = line["segs"]
	var at := Vector2i(int(line["x"]), int(line["z"]))
	var org: Vector2i = at - v.org
	var pale := str(segs[0]["mat"]) == "pale"
	var tall := WallArt.tiles_tall("wall") - (Walls.TIP if pale else float(World3DView.setting("walls")["merlon_tiles"]))
	var thin: float = Walls.POST / WallLine.HALF if pale else 1.0
	var corners: Array = range(segs.size()).map(func(i): return _corners_of(v, segs, i, at, org))
	for i in segs.size():
		if bool(segs[i]["last"]):
			continue
		var j := (i + 1) % segs.size()
		var h: float = Walls._joint(v, segs, j, at) + tall
		for sgn in [1.0, -1.0]:
			var q: Vector2 = (segs[i]["b"] as Vector2) + (segs[i]["nb"] as Vector2) * sgn * thin
			var p := Vector3(q.x + float(org.x), h, q.y + float(org.y))
			for one in [corners[i], corners[j]]:
				if not (one as PackedVector3Array).has(p) and not Array(one).any(func(o): return (o as Vector3).distance_to(p) < 0.002):
					cracks += 1
	ok(cracks == 0, "%s: no crack where two stretches meet (%d)" % [what, cracks])
	var fights := _overlaps(all)
	ok(fights.is_empty(), "%s: no two faces in one plane over each other: %d, %s" % [what, fights.size(), str(fights.slice(0, 3))])
	v.queue_free()


## The points of one stretch, built by itself.
func _corners_of(v, segs: Array, i: int, at: Vector2i, org: Vector2i) -> PackedVector3Array:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	Walls._stretch(v, st, segs, i, at, org)
	return st.commit_to_arrays()[Mesh.ARRAY_VERTEX]


## Pairs of triangles that lie in one plane and over each other (they would flicker), as points.
func _overlaps(all: Array) -> Array:
	var planes := {}
	for i in all.size():
		var t: Array = all[i]
		var n: Vector3 = ((t[1] as Vector3) - t[0]).cross((t[2] as Vector3) - t[0])
		if n.length() < 0.0001:
			continue
		n = n.normalized()
		if n.x < -0.001 or (absf(n.x) <= 0.001 and (n.y < -0.001 or (absf(n.y) <= 0.001 and n.z < 0.0))):
			n = -n
		var mid: Vector3 = ((t[0] as Vector3) + t[1] + t[2]) / 3.0
		var key := "%s|%d" % [n.snapped(Vector3.ONE * 0.002), roundi(n.dot(t[0]) * 250.0)]
		if not planes.has(key):
			planes[key] = []
		planes[key].append([i, mid, n])
	var out: Array = []
	for key in planes:
		var list: Array = planes[key]
		for i in list.size():
			for j in range(i + 1, list.size()):
				if (list[i][1] as Vector3).distance_squared_to(list[j][1]) > 25.0:
					continue
				var n: Vector3 = list[i][2]
				var u := n.cross(Vector3.UP if absf(n.y) < 0.9 else Vector3.RIGHT).normalized()
				var w := n.cross(u)
				var o: Vector3 = list[i][1]
				var flat := func(t: Array) -> PackedVector2Array:
					var q := PackedVector2Array()
					for p in t:
						q.append(Vector2(((p as Vector3) - o).dot(u), ((p as Vector3) - o).dot(w)))
					return q
				for poly in Geometry2D.intersect_polygons(flat.call(all[list[i][0]]), flat.call(all[list[j][0]])):
					var area := 0.0
					for k in poly.size():
						area += (poly[k] as Vector2).cross(poly[(k + 1) % poly.size()]) * 0.5
					if absf(area) > 0.002:
						out.append([o.snapped(Vector3.ONE * 0.1), n.snapped(Vector3.ONE * 0.01), snappedf(absf(area), 0.001)])
	return out
