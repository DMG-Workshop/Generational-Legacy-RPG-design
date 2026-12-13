## Where the world map is looking (roadmap item 33): a zoom (1 shows the whole map) and the point of the map at the middle of the picture,
## as a fraction of the map (0 to 1 each way). Pure arithmetic with no nodes, so it is tested headless; the map panel feeds it the wheel,
## the drag and the pinch and asks it where things go. The picture is square. Runtime only: never saved, no dice drawn.
## The limits and steps are in data/world/worldmap.json `view`.
class_name GameMapView
extends RefCounted

var zoom := 1.0
var centre := Vector2(0.5, 0.5)
## The scale (stage 8 of the bigger world): the home map (`level` "home": the map as it always was, fractions of the 640-tile square, kept
## inside it) or a window on the 128,000-tile world (GameMapWindow's levels): then `origin` is the tile at the fraction (0, 0) and `tiles` the
## tiles a fraction of 1 spans (the level's visible cells times its step); the fractions then run past 0 and 1, and the view is kept inside the
## world. A window's raster is the panel's business; the view only says where the picture looks.
var level := "home"
var origin := Vector2.ZERO
var tiles := 0.0


static func setting(key: String) -> float:
	return float(GameWorldMap.data()["view"][key])


## The tiles the picture spans (its cells times their step: the world's size, or a little over when the step does not divide it).
static func span() -> float:
	return float(GameWorldMap.cells() * int(GameWorldMap.setting("step")))


## The tiles a fraction of 1 spans: the home map's, or the level's.
func tile_span() -> float:
	return span() if level == "home" or tiles <= 0.0 else tiles


func is_home() -> bool:
	return level == "home"


## Zoom within its limits and the centre kept so the picture never shows beyond the map's edge (the home map's), or the middle of the picture
## kept in the world (a window).
func fit() -> void:
	zoom = clampf(zoom, setting("zoom_min"), setting("zoom_max"))
	if not is_home():
		var r := GameWorldGen.bounds()
		var t := origin + centre * tile_span()
		t = Vector2(clampf(t.x, float(r.position.x), float(r.end.x)), clampf(t.y, float(r.position.y), float(r.end.y)))
		centre = (t - origin) / tile_span()
		return
	var half := 0.5 / zoom
	centre = Vector2(clampf(centre.x, half, 1.0 - half), clampf(centre.y, half, 1.0 - half))


## Looks at a level (a name of GameMapWindow's levels) round a tile at zoom 1: the home map as it always was, or a window on the world.
func set_level(id: String, focus: Vector2i) -> void:
	zoom = 1.0
	if id == "home" or not GameMapWindow.has_level(id):
		level = "home"
		origin = Vector2.ZERO
		tiles = 0.0
		centre = Vector2(0.5, 0.5)
		if GameWorldGen.in_home(focus.x, focus.y):
			centre_on_tile(focus)
		return
	var w := GameMapWindow.around(id, focus)
	level = id
	tiles = float(w.visible_span())
	var f := Vector2(GameMapWindow.clamp_to_world(focus)) + Vector2(0.5, 0.5)
	origin = f - Vector2(tiles, tiles) * 0.5
	centre = Vector2(0.5, 0.5)
	fit()


## The tiles at the picture's top left and bottom right corners as seen now (floats).
func visible_rect() -> Rect2:
	var half := Vector2(0.5, 0.5) / zoom
	var tl := origin + (centre - half) * tile_span()
	return Rect2(tl, Vector2(tile_span(), tile_span()) / zoom)


## The tile at the middle of the picture.
func focus_tile() -> Vector2i:
	var t := origin + centre * tile_span()
	return GameMapWindow.clamp_to_world(Vector2i(floori(t.x), floori(t.y)))


## The map point (a fraction of the map) under a point of the picture (`p` pixels of a picture `side` big).
func to_map(p: Vector2, side: Vector2) -> Vector2:
	return centre + (p / side - Vector2(0.5, 0.5)) / zoom


## The pixel a map point (a fraction of the map) is drawn at.
func from_map(f: Vector2, side: Vector2) -> Vector2:
	return ((f - centre) * zoom + Vector2(0.5, 0.5)) * side


## Zooms to `z` keeping the map point under `focus_px` where it is (the pointer, the middle of a pinch).
func zoom_at(z: float, focus_px: Vector2, side: Vector2) -> void:
	var anchor := to_map(focus_px, side)
	zoom = clampf(z, setting("zoom_min"), setting("zoom_max"))
	centre = anchor - (focus_px / side - Vector2(0.5, 0.5)) / zoom
	fit()


## One step in (`dir` 1) or out (-1) by `zoom_step`, or by `wheel_step` when `wheel`.
func step(dir: int, focus_px: Vector2, side: Vector2, wheel := false) -> void:
	var k := setting("wheel_step" if wheel else "zoom_step")
	zoom_at(zoom * (k if dir > 0 else 1.0 / k), focus_px, side)


## A drag of `delta` pixels: the map follows the finger.
func pan_px(delta: Vector2, side: Vector2) -> void:
	centre -= delta / (side * zoom)
	fit()


## Moves the view by a key's step (`dir` a direction, in units of `pan_key_px` thousandths of the map, less the more it is zoomed).
func nudge(dir: Vector2) -> void:
	centre += dir * setting("pan_key_px") / 1000.0 / zoom
	fit()


## Looks at a tile of the world, at the zoom it is at.
func centre_on_tile(t: Vector2i) -> void:
	centre = (Vector2(t) + Vector2(0.5, 0.5) - origin) / tile_span()
	fit()


## The tile of the world under a point of the picture.
func tile_at(p: Vector2, side: Vector2) -> Vector2i:
	if not is_home():
		var g := origin + to_map(p, side) * tile_span()
		return GameMapWindow.clamp_to_world(Vector2i(floori(g.x), floori(g.y)))
	var n := GameWorldGen.home_size()
	var f := to_map(p, side) * span()
	return Vector2i(clampi(int(floor(f.x)), 0, n - 1), clampi(int(floor(f.y)), 0, n - 1))


## The pixels of a world tile's middle.
func tile_px(t: Vector2i, side: Vector2) -> Vector2:
	if not is_home():
		return from_map((Vector2(t) + Vector2(0.5, 0.5) - origin) / tile_span(), side)
	return from_map((Vector2(t) + Vector2(0.5, 0.5)) / span(), side)


## The pixels of a map cell's middle (GameWorldMap's cells).
func cell_px(c: Vector2i, side: Vector2) -> Vector2:
	return from_map((Vector2(c) + Vector2(0.5, 0.5)) / float(GameWorldMap.cells()), side)


## The entry of `list` (dicts with a tile x and z) nearest a point of the picture, within `reach_px` pixels: {} for none. What a tap picks.
func nearest(list: Array, p: Vector2, side: Vector2, reach_px: float) -> Dictionary:
	var best := {}
	var best_d := reach_px
	for m in list:
		var dist := tile_px(Vector2i(int(m["x"]), int(m["z"])), side).distance_to(p)
		if dist <= best_d:
			best_d = dist
			best = m
	return best


static func validate() -> Array:
	var bad: Array = []
	var v = GameWorldMap.data().get("view")
	if typeof(v) != TYPE_DICTIONARY:
		return ["worldmap.json: view is missing"]
	for k in ["zoom_min", "zoom_max", "zoom_step", "wheel_step", "tap_slop_px", "pan_key_px", "gate_reach_px"]:
		if typeof(v.get(k)) not in [TYPE_INT, TYPE_FLOAT] or float(v[k]) <= 0.0:
			bad.append("worldmap.json: view.%s must be above 0" % k)
	if not bad.is_empty():
		return bad
	if float(v["zoom_min"]) < 1.0 or float(v["zoom_max"]) <= float(v["zoom_min"]):
		bad.append("worldmap.json: view zoom must start at 1 or more and have room to grow")
	if float(v["zoom_step"]) <= 1.0 or float(v["wheel_step"]) <= 1.0:
		bad.append("worldmap.json: view zoom steps must be above 1")
	return bad
