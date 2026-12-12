## Where the world map is looking (roadmap item 33): a zoom (1 shows the whole map) and the point of the map at the middle of the picture,
## as a fraction of the map (0 to 1 each way). Pure arithmetic with no nodes, so it is tested headless; the map panel feeds it the wheel,
## the drag and the pinch and asks it where things go. The picture is square. Runtime only: never saved, no dice drawn.
## The limits and steps are in data/world/worldmap.json `view`.
class_name GameMapView
extends RefCounted

var zoom := 1.0
var centre := Vector2(0.5, 0.5)


static func setting(key: String) -> float:
	return float(GameWorldMap.data()["view"][key])


## The tiles the picture spans (its cells times their step: the world's size, or a little over when the step does not divide it).
static func span() -> float:
	return float(GameWorldMap.cells() * int(GameWorldMap.setting("step")))


## Zoom within its limits and the centre kept so the picture never shows beyond the map's edge.
func fit() -> void:
	zoom = clampf(zoom, setting("zoom_min"), setting("zoom_max"))
	var half := 0.5 / zoom
	centre = Vector2(clampf(centre.x, half, 1.0 - half), clampf(centre.y, half, 1.0 - half))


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
	centre = (Vector2(t) + Vector2(0.5, 0.5)) / span()
	fit()


## The tile of the world under a point of the picture.
func tile_at(p: Vector2, side: Vector2) -> Vector2i:
	var n := GameWorldGen.home_size()
	var f := to_map(p, side) * span()
	return Vector2i(clampi(int(floor(f.x)), 0, n - 1), clampi(int(floor(f.y)), 0, n - 1))


## The pixels of a world tile's middle.
func tile_px(t: Vector2i, side: Vector2) -> Vector2:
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
