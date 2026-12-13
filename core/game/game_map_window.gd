## A window on the world for the world map (stage 8 of the bigger world; data/world/far_travel.json `levels`). The map's picture is a raster of
## `cells` cells a side, each `step` tiles wide, the kind of the ground at the middle of the cell (a biome, or "water"); the `home` level is
## the authored home map exactly as GameWorldMap has always drawn it (8-tile cells, 80 of them), the other levels cut a window round a tile of
## the 128,000-tile world: `region` (48-tile cells), `land` (400) and `world` (1,600: the whole world in 80 cells). The world is never
## sampled whole except at `world` level, where it is 6,400 cells; a window of the other levels is 112 x 112 cells, cut round a tile so that
## its origin is a multiple of 8 cells (the same cells whatever window they are in) and kept in a small cache (`cache_max`), so the cost of the
## map is bounded whatever the heir does. A pure function of the seed, the level and the origin: no dice, nothing saved. The far ground is
## the continent field and the biome fields of GameFarLand (GameFarLand.kind_at), not the surface of every tile: a river or a lake is narrower
## than a cell and left out, as at home.
class_name GameMapWindow
extends RefCounted

var level := "home"
var step := 8
var cells := 80
var visible := 80         # the cells that show at zoom 1 (a window has a margin to pan in)
var origin := Vector2i.ZERO   # the tile at the top left of the first cell

static var _cache: Dictionary = {}   # "seed|level|ox|oz" -> the rows of kinds
static var _order: Array = []
static var made := 0                 # windows worked out (tests)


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
	return GameFarLand.kind_at(seed_value, x, z)


func kind_at(d: GameDynasty, cx: int, cz: int) -> String:
	if is_home():
		return GameWorldMap.kind_at(d, cx, cz)
	var t := tile_of(cx, cz)
	return kind_of_tile(d.seed_value, t.x, t.y)


## The rows of kinds (z north first, each a row of x), from the cache when the window was made before.
func grid(d: GameDynasty) -> Array:
	if is_home():
		return GameWorldMap.grid(d)
	var key := "%d|%s|%d|%d" % [d.seed_value, level, origin.x, origin.y]
	if _cache.has(key):
		return _cache[key]
	var rows: Array = []
	for cz in cells:
		var row := PackedStringArray()
		row.resize(cells)
		for cx in cells:
			row[cx] = kind_at(d, cx, cz)
		rows.append(row)
	made += 1
	_cache[key] = rows
	_order.append(key)
	while _order.size() > int(GameFarTravel.setting("cache_max")):
		_cache.erase(_order.pop_front())
	return rows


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
	return bad
