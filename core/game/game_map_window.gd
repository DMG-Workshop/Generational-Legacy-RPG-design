## A window on the world for the world map (stage 8 of the bigger world; data/world/far_travel.json `levels`). The map's picture is a raster of
## `cells` cells a side, each `step` tiles wide, the kind of the ground in the cell (a biome, or "water"); the `home` level is
## the authored home map exactly as GameWorldMap has always drawn it (8-tile cells, 80 of them), the other levels cut a window round a tile of
## the 128,000-tile world: `region` (48-tile cells), `land` (400) and `world` (1,600: the whole world in 80 cells). The world is never
## sampled whole except at `world` level, where it is 6,400 cells (four points a cell, and a ring of two cells round it); a window of the other levels is 112 x 112 cells, cut round a tile so that
## its origin is a multiple of 8 cells (the same cells whatever window they are in) and kept in a small cache (`cache_max`), so the cost of the
## map is bounded whatever the heir does. A pure function of the seed, the level and the origin: no dice, nothing saved. The far ground is
## the continent field and the biome fields of GameFarLand, not the surface of every tile: a river or a lake is narrower than a cell and left
## out, as at home. A far cell is the land as seen from `step` tiles up (map_kind: every octave of the fields finer than the cell faded out,
## the most common kind of a few points at the `world` level, then single stray cells tidied into their neighbours), so the land and world
## levels show continents, seas and climates, not the noise of one sample a cell; at the region level a cell is its middle tile's kind.
class_name GameMapWindow
extends RefCounted

var level := "home"
var step := 8
var cells := 80
var visible := 80         # the cells that show at zoom 1 (a window has a margin to pan in)
var origin := Vector2i.ZERO   # the tile at the top left of the first cell

static var _cache: Dictionary = {}   # "seed|far generation|level|ox|oz" -> the rows of kinds
static var _order: Array = []
static var made := 0                 # windows worked out (tests)
static var sampled := 0              # points of the far land sampled for windows (tests)


static func levels() -> Array:
	return GameFarTravel.data()["levels"]


static func ids() -> Array:
	return levels().map(func(l): return str(l["id"]))


static func def(id: String) -> Dictionary:
	for l in levels():
		if str(l["id"]) == id:
			return l
	return {}


static func has_level(id: String) -> bool:
	return not def(id).is_empty()


static func level_name(id: String) -> String:
	return str(def(id).get("name", id))


static func _make(id: String, at: Vector2i) -> GameMapWindow:
	var l := def(id)
	var w := GameMapWindow.new()
	w.level = id
	w.step = int(l["step"])
	w.cells = int(l["cells"])
	w.visible = int(l["visible"])
	w.origin = at
	return w


## The authored home map's window: the map as it has always been.
static func home() -> GameMapWindow:
	return _make("home", Vector2i.ZERO)


## The window of a level round a tile: the home map's own for `home`, the whole world for `world`, else 112 cells cut so the tile is near the
## middle and the origin is a multiple of 8 cells.
static func around(id: String, tile: Vector2i) -> GameMapWindow:
	if id == "home" or not has_level(id):
		return home()
	var l := def(id)
	if id == "world":
		return _make(id, GameWorldGen.bounds().position)
	var unit := int(l["step"]) * 8
	var half := int(l["cells"]) / 2 * int(l["step"])
	var t := clamp_to_world(tile)
	return _make(id, Vector2i(floori(float(t.x) / float(unit)) * unit - half, floori(float(t.y) / float(unit)) * unit - half))


## A tile moved into the world (a corrupt or far coordinate lands on its edge).
static func clamp_to_world(t: Vector2i) -> Vector2i:
	var r := GameWorldGen.bounds()
	return Vector2i(clampi(t.x, r.position.x, r.end.x - 1), clampi(t.y, r.position.y, r.end.y - 1))


func span() -> int:
	return cells * step


func rect() -> Rect2i:
	return Rect2i(origin, Vector2i(span(), span()))


## The tiles the picture shows at zoom 1.
func visible_span() -> int:
	return visible * step


func is_home() -> bool:
	return level == "home"


func same_as(o: GameMapWindow) -> bool:
	return o != null and level == o.level and origin == o.origin


## The tile that stands for a cell: its middle (in the world).
func tile_of(cx: int, cz: int) -> Vector2i:
	if is_home():
		return GameWorldMap.tile_of(cx, cz)
	return clamp_to_world(origin + Vector2i(cx * step + step / 2, cz * step + step / 2))


## The cell a tile falls in (a tile outside the window is put on its nearest cell).
func cell_of(x: int, z: int) -> Vector2i:
	if is_home():
		return GameWorldMap.cell_of(x, z)
	return Vector2i(clampi(floori(float(x - origin.x) / float(step)), 0, cells - 1), clampi(floori(float(z - origin.y) / float(step)), 0, cells - 1))


## Whether a rectangle of tiles (a view's, as floats) lies inside the window.
func holds(view: Rect2) -> bool:
	if is_home() or level == "world":
		return true
	return Rect2(Vector2(origin), Vector2(span(), span())).encloses(view)


## The kind of the ground at a tile: "water" or a biome.
static func kind_of_tile(seed_value: int, x: int, z: int) -> String:
	if GameWorldGen.in_home(x, z):
		var body := GameWorldGen.body_at(seed_value, x, z)
		if body == "sea" or body == "lake":
			return "water"
		return GameWorldGen.biome_at(seed_value, x, z)
	if GameWorldGen.is_open_sea(x, z):
		return "water"
	return GameFarLand.kind_at(seed_value, x, z, GameWorldGen.link_memo(seed_value))   # (main thread: its crossings judged once, kept)


## The kind a cell of this window is drawn in: the home map's own on the home level; on a far window the land as seen from `step` tiles up
## (map_kind), so a cell shows the continent, the sea and the climate it lies in, not whatever one tile at its middle happens to be.
func kind_at(d: GameDynasty, cx: int, cz: int) -> String:
	if is_home():
		return GameWorldMap.kind_at(d, cx, cz)
	return _cell(d.seed_value, origin.x + cx * step, origin.y + cz * step, Lowpass.new(step, def(level)))


## What the sums of map_kind need, read from the data once for a window (a few thousand cells ask): the fields' settings, the world's edges
## and the octave cut for the step.
class Lowpass:
	var lo := 0.0
	var hi := 0.0
	var world := Rect2i()
	var home := 0
	var moat := 0
	var f: Dictionary
	var cont_scale := 0.0
	var cont_oct := 0
	var cont_cut := 0.0
	var cont_gain := 0.0
	var open_sea := 0.0
	var home_from := 0.0
	var home_to := 0.0
	var rim_sea := 0.0
	var gate_from := 0.0
	var gate_to := 0.0
	var coast := true
	var bridges := false   # whether the far land's bridges are drawn (they are thinner than a cell: a cell their line crosses is land)
	var bridge_land := 0.0
	var step := 1
	var samples := 1

	func _init(step_tiles: int, lv: Dictionary = {}) -> void:
		step = maxi(1, step_tiles)
		samples = clampi(int(lv.get("samples", 1)), 1, 4)
		var lp: Array = lv.get("lowpass", GameFarTravel.setting("map_lowpass"))
		lo = float(lp[0]) * float(step)
		hi = float(lp[1]) * float(step)
		coast = step <= int(GameFarTravel.setting("map_coast_step"))
		world = GameWorldGen.bounds()
		home = GameWorldGen.home_size()
		moat = int(GameWorldGen.setting("moat"))
		f = GameFarLand.settings()
		bridges = f.has("bridges") and step <= int(GameFarTravel.setting("map_bridge_step"))
		bridge_land = float(f["bridges"]["land"]) if bridges else 0.0
		cont_scale = float(f["continent_scale"])
		cont_oct = int(f["continent_octaves"])
		cont_cut = float(f["continent_cut"])
		cont_gain = float(f["continent_gain"])
		open_sea = float(f["open_sea"])
		home_from = float(f["home_sea_from"])
		home_to = float(f["home_sea_to"])
		rim_sea = float(f["rim_sea"])
		gate_from = float(f["land_gate_from"])
		gate_to = float(f["land_gate_to"])


## The kind of the land round a tile as a map of `step` tiles a cell draws it. The fields of GameFarLand with every octave finer than the
## cell faded to its mean (an octave whose wavelength is `map_lowpass[1]` cells or more is kept whole, one of `map_lowpass[0]` cells or less
## is gone), so a field that wobbles inside a cell no longer flips the cell from one kind to the next: a picture of continents, seas and
## climates, not the noise of single samples. The thin band of coast is drawn only at a step of `map_coast_step` tiles or less, and the far
## land's bridges (GameFarLand.bridge_at, a few dozen tiles wide) only at `map_bridge_step` or less, each a line of land a cell wide. At a step of a
## few dozen tiles every octave is kept and the answer is the tile's own (kind_of_tile). On the home map, in its moat and off the world it is
## kind_of_tile. A pure function of the seed, the tile and the step.
static func map_kind(seed_value: int, x: int, z: int, step: int) -> String:
	return _kind(seed_value, x, z, Lowpass.new(step))


## The kind of a cell whose first tile is (x0, z0): map_kind at its middle, or, for a level of `samples` n, the kind most of n x n points spread
## over the cell have (a tie goes to the kind that reached the count first).
static func _cell(seed_value: int, x0: int, z0: int, c: Lowpass) -> String:
	var n := c.samples
	if n <= 1:
		return _kind(seed_value, x0 + c.step / 2, z0 + c.step / 2, c)
	var votes := {}
	var best := ""
	var best_n := 0
	for j in n:
		for i in n:
			var k := _kind(seed_value, x0 + (c.step * (2 * i + 1)) / (2 * n), z0 + (c.step * (2 * j + 1)) / (2 * n), c)
			var v := int(votes.get(k, 0)) + 1
			votes[k] = v
			if v > best_n:
				best_n = v
				best = k
	return best


static func _kind(seed_value: int, x: int, z: int, c: Lowpass) -> String:
	sampled += 1
	var w := c.world
	if x < w.position.x or z < w.position.y or x >= w.end.x or z >= w.end.y:
		return "water"   # (off the world: the open sea)
	if x >= -c.moat and z >= -c.moat and x < c.home + c.moat and z < c.home + c.moat:
		return kind_of_tile(seed_value, x, z)   # the home map and its moat, as they are
	var f := c.f
	var fx := float(x)
	var fz := float(z)
	var cont := _fbm_lp(seed_value, GameFarLand.T_CONTINENT, fx, fz, c.cont_scale, c.cont_oct, c.lo, c.hi)
	var e := (cont - c.cont_cut) * c.cont_gain
	var hm := float(c.home - 1)
	var dx := maxf(maxf(-fx, fx - hm), 0.0)
	var dz := maxf(maxf(-fz, fz - hm), 0.0)
	e = lerpf(c.open_sea, e, smoothstep(c.home_from, c.home_to, sqrt(dx * dx + dz * dz)))
	var rim := minf(minf(fx - float(w.position.x), float(w.end.x - 1) - fx), minf(fz - float(w.position.y), float(w.end.y - 1) - fz))
	e = lerpf(c.open_sea, e, smoothstep(0.0, c.rim_sea, rim))   # (GameFarLand.elevation, from the faded continent field)
	var memo := GameWorldGen.link_memo(seed_value)   # (main thread: the far land's crossings, judged once and kept)
	if c.bridges and e < c.bridge_land and GameFarLand.bridge_at(seed_value, fx, fz, f, float(c.step) * 0.5, memo) > 0.0:
		e = c.bridge_land   # a land bridge crosses the cell: drawn as land, as wide as a cell
	if e < 0.0:
		return "water"
	var gate := smoothstep(c.gate_from, c.gate_to, e)
	var hot := smoothstep(float(f["hot_from"]), float(f["hot_to"]), _fbm_lp(seed_value, GameFarLand.T_HOT, fx, fz, float(f["hot_scale"]), int(f["hot_octaves"]), c.lo, c.hi)) * gate
	if hot >= float(f["volcanic_at"]):
		return "volcanic"
	var rug := smoothstep(float(f["rugged_from"]), float(f["rugged_to"]), _fbm_lp(seed_value, GameFarLand.T_RELIEF, fx, fz, float(f["relief_scale"]), int(f["relief_octaves"]), c.lo, c.hi)) * gate
	if rug >= float(f["mountains_at"]):
		return "mountains"
	if rug >= float(f["hills_at"]):
		return "hills"
	if c.coast and e < float(f["coast_band"]) and GameFarLand._beach(seed_value, fx, fz, f, e, GameFarLand._height(seed_value, fx, fz, f, e, rug, hot), memo):
		return "coast"   # (the beach by the sea, as GameFarLand.biome_of says)
	var t := _fbm_lp(seed_value, GameFarLand.T_TEMPERATURE, fx, fz, float(f["climate_scale"]), int(f["climate_octaves"]), c.lo, c.hi)
	if t < float(f["tundra_below"]):
		return "tundra"
	var m := _fbm_lp(seed_value, GameFarLand.T_MOISTURE, fx, fz, float(f["climate_scale"]), int(f["climate_octaves"]), c.lo, c.hi)
	if m >= float(f["swamp_above"]) and t >= float(f["swamp_warmer"]):
		return "swamp"
	if m >= float(f["forest_above"]):
		return "forest"
	return "plains"


## GameWorldGen._fbm with each octave faded towards its mean (0.5) by how much finer than `hi` tiles its wavelength is (gone at `lo`, and then
## not worked out at all). With every octave at `hi` or more it is _fbm exactly.
static func _fbm_lp(seed_value: int, tag: int, x: float, z: float, scale: float, octaves: int, lo: float, hi: float) -> float:
	var total := 0.0
	var norm := 0.0
	var amp := 1.0
	var freq := 1.0 / scale
	var wave := scale
	for i in octaves:
		if wave >= hi:
			total += amp * GameWorldGen._noise(seed_value, tag + i * 7, x * freq, z * freq)
		elif wave <= lo:
			total += amp * 0.5
		else:
			total += amp * (0.5 + smoothstep(lo, hi, wave) * (GameWorldGen._noise(seed_value, tag + i * 7, x * freq, z * freq) - 0.5))
		norm += amp
		amp *= 0.5
		freq *= 2.0
		wave *= 0.5
	return total / norm


## The rows of kinds (z north first, each a row of x), from the cache when the window was made before.
func grid(d: GameDynasty) -> Array:
	if is_home():
		return GameWorldMap.grid(d)
	var key := "%d|%d|%s|%d|%d" % [d.seed_value, GameFarLand.gen_now(), level, origin.x, origin.y]
	if _cache.has(key):
		return _cache[key]
	var l := def(level)
	var sm: Array = l.get("smooth", GameFarTravel.setting("map_smooth"))
	var passes := clampi(int(sm[0]), 0, 4)
	var rows := _smooth(_raw(d, passes), passes, int(sm[1]), int(sm[2]))
	made += 1
	_cache[key] = rows
	_order.append(key)
	while _order.size() > int(GameFarTravel.setting("cache_max")):
		_cache.erase(_order.pop_front())
	return rows


## The kinds of the window's cells with a ring of `margin` cells round them (what the smoothing looks at past the edge).
func _raw(d: GameDynasty, margin: int) -> Array:
	var rows: Array = []
	var n := cells + margin * 2
	var c := Lowpass.new(step, def(level))
	for cz in n:
		var row := PackedStringArray()
		row.resize(n)
		var tz := origin.y + (cz - margin) * step
		for cx in n:
			row[cx] = _cell(d.seed_value, origin.x + (cx - margin) * step, tz, c)
		rows.append(row)
	return rows


## The rows after `passes` rounds of tidying: a cell that at most one of its eight neighbours shares takes the kind `alone` or more of them
## share, and any cell takes a kind `most` or more of them share; each round reads the round before, and the ring round the window is spent
## one cell a round, so `raw` has a margin of `passes` cells. A cell looks only at the cells round it, so the cells two windows share agree.
static func _smooth(raw: Array, passes: int, alone: int, most: int) -> Array:
	var cur := raw
	for p in passes:
		var n := (cur as Array).size() - 2
		var next: Array = []
		for cz in n:
			var row := PackedStringArray()
			row.resize(n)
			var up: PackedStringArray = cur[cz]
			var mid: PackedStringArray = cur[cz + 1]
			var dn: PackedStringArray = cur[cz + 2]
			for cx in n:
				var k := mid[cx + 1]
				var votes := {}
				for nk in [up[cx], up[cx + 1], up[cx + 2], mid[cx], mid[cx + 2], dn[cx], dn[cx + 1], dn[cx + 2]]:
					votes[nk] = int(votes.get(nk, 0)) + 1
				var own := int(votes.get(k, 0))
				var best := k
				var best_n := 0
				for nk in votes:
					if nk != k and int(votes[nk]) > best_n:
						best_n = int(votes[nk])
						best = nk
				row[cx] = best if (best_n >= most or (own <= 1 and best_n >= alone)) else k
			next.append(row)
		cur = next
	return cur


static func cache_size() -> int:
	return _cache.size()


static func forget() -> void:
	_cache = {}
	_order = []


static func validate() -> Array:
	var bad: Array = []
	var seen := {}
	var w := GameWorldGen.bounds().size.x
	if levels().is_empty() or str(levels()[0].get("id", "")) != "home":
		bad.append("far_travel.json: the first level must be home")
		return bad
	for l in levels():
		var id := str(l.get("id", ""))
		for k in ["id", "name", "step", "cells", "visible"]:
			if not l.has(k):
				bad.append("far_travel.json: the level '%s' has no %s" % [id, k])
		if not bad.is_empty():
			return bad
		if seen.has(id) or id == "":
			bad.append("far_travel.json: the level '%s' is listed twice or has no id" % id)
		seen[id] = true
		if int(l["step"]) < 1 or int(l["cells"]) < 8 or int(l["visible"]) < 8 or int(l["visible"]) > int(l["cells"]) or int(l["cells"]) > 160:
			bad.append("far_travel.json: the level '%s' needs a step of 1 or more and 8 to 160 cells, of which 8 or more show" % id)
	if bad.is_empty():
		var home_l := def("home")
		if int(home_l["step"]) != int(GameWorldMap.setting("step")) or int(home_l["cells"]) != GameWorldMap.cells() or int(home_l["visible"]) != GameWorldMap.cells():
			bad.append("far_travel.json: the home level must be the world map's own step and cells")
		var wl := def("world")
		if wl.is_empty() or int(wl["step"]) * int(wl["cells"]) < w or int(wl["cells"]) != int(wl["visible"]):
			bad.append("far_travel.json: the world level must show the whole world (%d tiles) in its cells" % w)
		for l in levels():
			if str(l["id"]) not in ["home", "world"] and int(l["cells"]) / 2 * int(l["step"]) <= 0:
				bad.append("far_travel.json: the level '%s' has no half window" % l["id"])
			bad.append_array(_sampling_problems("the level '%s'" % l["id"], l))
		bad.append_array(_sampling_problems("settings", {"lowpass": GameFarTravel.data()["settings"].get("map_lowpass"), "smooth": GameFarTravel.data()["settings"].get("map_smooth")}))
		if typeof(GameFarTravel.data()["settings"].get("map_coast_step")) not in [TYPE_INT, TYPE_FLOAT]:
			bad.append("far_travel.json: settings.map_coast_step must be a number of tiles")
		if typeof(GameFarTravel.data()["settings"].get("map_bridge_step")) not in [TYPE_INT, TYPE_FLOAT] or float(GameFarTravel.data()["settings"]["map_bridge_step"]) < 0.0:
			bad.append("far_travel.json: settings.map_bridge_step must be a number of tiles, 0 or more")
	return bad


## What is wrong with how a level (or the settings' defaults) samples its cells: `lowpass` two cell counts, the first below the second;
## `smooth` [passes 0 to 4, alone 1 to 8, most 1 to 8]; `samples` 1 to 4.
static func _sampling_problems(what: String, l: Dictionary) -> Array:
	var bad: Array = []
	if l.has("lowpass"):
		var lp: Variant = l["lowpass"]
		if typeof(lp) != TYPE_ARRAY or (lp as Array).size() != 2 or float(lp[0]) < 0.0 or float(lp[0]) >= float(lp[1]):
			bad.append("far_travel.json: %s: lowpass must be two cell counts, the first below the second" % what)
	if l.has("smooth"):
		var sm: Variant = l["smooth"]
		if typeof(sm) != TYPE_ARRAY or (sm as Array).size() != 3 or int(sm[0]) < 0 or int(sm[0]) > 4 or int(sm[1]) < 1 or int(sm[1]) > 8 or int(sm[2]) < 1 or int(sm[2]) > 8:
			bad.append("far_travel.json: %s: smooth must be [passes 0 to 4, alone 1 to 8, most 1 to 8]" % what)
	if l.has("samples") and (int(l["samples"]) < 1 or int(l["samples"]) > 4):
		bad.append("far_travel.json: %s: samples must be 1 to 4" % what)
	return bad
