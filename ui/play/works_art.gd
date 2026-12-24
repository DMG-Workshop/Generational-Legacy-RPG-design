## The wells of the family's settlements (GameWorks; rendering only): a ring of stone under a small roof, by the green. The ring of a palisade
## or wall is drawn with the town walls (WallArt), the shops with the buildings, the market's stalls and bunting with any town's. With no
## settlement in view nothing is drawn, asked or made.
extends RefCounted

const W := 24
const H := 30

static var _well: Texture2D = null


## The wells in `view`, a tile each.
static func wells_in(d: GameDynasty, view: Rect2i) -> Array:
	if d.kingdom.is_empty():
		return []
	return GameSettle.all(d).filter(func(h): return view.grow(12).has_point(Vector2i(int(h["x"]), int(h["z"])))).map(func(h): return GameWorks.well(d, h)).filter(func(w): return view.has_point(w))


static func image() -> Image:
	var img := Image.create_empty(W, H, false, Image.FORMAT_RGBA8)
	var ink := Color(0.12, 0.09, 0.14)
	var wood := Color(0.48, 0.34, 0.17)
	var stone := Color(0.62, 0.61, 0.65)
	img.fill_rect(Rect2i(3, 9, 2, 14), wood)   # the posts, the roller and its rope
	img.fill_rect(Rect2i(19, 9, 2, 14), wood)
	img.fill_rect(Rect2i(5, 11, 14, 2), wood.darkened(0.25))
	img.fill_rect(Rect2i(11, 13, 1, 7), Color(0.8, 0.72, 0.52))
	for y in 9:   # the roof
		var half := 3 + y
		img.fill_rect(Rect2i(W / 2 - half, y, half * 2, 1), Color(0.6, 0.31, 0.22).darkened(0.12 * float(y % 3)))
	img.fill_rect(Rect2i(2, 18, 20, 3), ink)   # the dark of the shaft, and the ring round it
	img.fill_rect(Rect2i(1, 20, 22, 9), stone)
	img.fill_rect(Rect2i(1, 20, 22, 2), stone.lightened(0.2))
	img.fill_rect(Rect2i(1, 25, 22, 1), stone.darkened(0.3))
	for x in [6, 12, 18]:
		img.fill_rect(Rect2i(x, 22, 1, 3), stone.darkened(0.3))
	for x in [3, 9, 15, 21]:
		img.fill_rect(Rect2i(x, 26, 1, 3), stone.darkened(0.3))
	return WallArt._outline(img)


static func texture() -> Texture2D:
	if _well == null:
		_well = ImageTexture.create_from_image(image())
	return _well


static func paint(c: CanvasItem, w: Vector2i, origin: Vector2, area: Vector2, centre: Vector2, cell: float, dim: Color) -> void:
	var foot := origin + (Vector2(float(w.x) + 0.5, float(w.y) + 1.0) - centre) * cell + area * 0.5
	var size := Vector2(W, H) / 16.0 * cell
	c.draw_texture_rect(texture(), Rect2(foot - Vector2(size.x * 0.5, size.y), size), false, dim)


## The same in 2.5D, as the view's props.
static func props(d: GameDynasty, view: Rect2i, tint: Color) -> Array:
	return wells_in(d, view).map(func(w): return {"key": "well_%d_%d" % [w.x, w.y], "kind": "well", "tex": texture(), "x": float(w.x) + 0.5, "z": float(w.y) + 0.7, "h": float(H) / 16.0, "tint": tint})
