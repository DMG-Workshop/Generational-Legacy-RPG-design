## The works of the house's towns that stand by themselves (GameWorks; rendering only): its wells, a ring of stone under a small
## roof by a settlement's green or off a chartered town's square, and its granaries and way-houses (GameWorksYard), with their scaffolding while they are built. The ring of a palisade
## or wall is drawn with the town walls (WallArt), the shops with the buildings, the market's stalls and bunting with any town's. With no
## settlement in view nothing is drawn, asked or made.
extends RefCounted

const BuildingArt := preload("res://ui/play/building_art.gd")

const W := 24
const H := 30

static var _well: Texture2D = null
static var _yard: Dictionary = {}   # "id:stage:w x h" -> the picture


## The wells in `view`, a tile each.
static func wells_in(d: GameDynasty, view: Rect2i) -> Array:
	if d.kingdom.is_empty():
		return []
	return GameKingdom.holdings(d).filter(func(h): return view.grow(12 if h.has("site") else 60).has_point(Vector2i(int(h["x"]), int(h["z"])))).map(func(h): return GameWorks.well(d, h)).filter(func(w): return view.has_point(w))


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
	return wells_in(d, view).map(func(w): return {"key": "well_%d_%d" % [w.x, w.y], "kind": "well", "tex": texture(), "x": float(w.x) + 0.5, "z": float(w.y) + 0.7, "h": float(H) / 16.0, "tint": tint}) \
			+ GameWorksYard.seen(d, view).map(func(y): return _yard_prop(y, tint))


# ---------------------------------------------------------------- the granary and the way-house

## A granary or a way-house, or the scaffolding of one, drawn to the tiles it takes.
static func yard_texture(id: String, stage: String, size: Vector2i) -> Texture2D:
	var key := "%s:%s:%s" % [id if stage == "done" else "", stage, size]
	if not _yard.has(key):
		_yard[key] = ImageTexture.create_from_image(yard_image(id, size) if stage == "done" else BuildingArt.image(stage, 0, size.x, size.y))
	return _yard[key]


static func yard_image(id: String, size: Vector2i) -> Image:
	var img := Image.create_empty(size.x * 16, size.y * 16, false, Image.FORMAT_RGBA8)
	if id == "granary":
		_granary(img)
	else:
		_wayhouse(img)
	return WallArt._outline(img)


## Boards on staddle stones, clear of the damp and the mice, under a steep thatch, with a hatch over the ladder and sacks by it.
static func _granary(img: Image) -> void:
	var w := img.get_width()
	var h := img.get_height()
	var straw := Color(0.85, 0.7, 0.36)
	var wood := Color(0.63, 0.44, 0.25)
	var dark := Color(0.34, 0.22, 0.13)
	var stone := Color(0.66, 0.65, 0.68)
	var eave := h / 2
	for x in [6, w / 2 - 3, w - 12]:   # the staddle stones
		img.fill_rect(Rect2i(x, h - 8, 6, 2), stone.lightened(0.15))
		img.fill_rect(Rect2i(x + 1, h - 6, 4, 5), stone.darkened(0.15))
	img.fill_rect(Rect2i(5, eave, w - 10, h - 8 - eave), wood)
	for y in range(eave + 3, h - 9, 3):
		img.fill_rect(Rect2i(5, y, w - 10, 1), wood.darkened(0.28))
	for x in [5, w - 7]:
		img.fill_rect(Rect2i(x, eave, 2, h - 8 - eave), dark)
	img.fill_rect(Rect2i(4, h - 10, w - 8, 2), dark)
	img.fill_rect(Rect2i(w / 2 - 5, eave + 3, 10, h - 13 - eave), dark)   # the hatch, open on the grain
	img.fill_rect(Rect2i(w / 2 - 4, eave + 8, 8, h - 18 - eave), straw)
	img.fill_rect(Rect2i(w / 2 - 4, eave + 8, 8, 1), straw.lightened(0.3))
	for y in range(2, eave + 2):   # the thatch
		var half := mini(w / 2 - 1, 7 + (y - 2) * (w / 2 - 8) / (eave - 6))
		var row := straw.darkened(0.16 if y % 5 == 4 else 0.0)
		img.fill_rect(Rect2i(w / 2 - half, y, half * 2, 1), row)
		for x in range(w / 2 - half + (y * 3) % 7, w / 2 + half, 7):
			img.set_pixel(x, y, straw.darkened(0.25))
	img.fill_rect(Rect2i(w / 2 - 8, 1, 16, 3), straw.darkened(0.35))   # the ridge
	img.fill_rect(Rect2i(1, eave + 1, w - 2, 1), straw.darkened(0.45))
	for y in range(h - 10, h - 1):   # the ladder
		img.fill_rect(Rect2i(w / 2 - 4, y, 1, 1), wood.lightened(0.3))
		img.fill_rect(Rect2i(w / 2 + 3, y, 1, 1), wood.lightened(0.3))
		if y % 3 == 0:
			img.fill_rect(Rect2i(w / 2 - 3, y, 6, 1), wood.lightened(0.3))
	for x in [w - 11, w - 17]:   # two sacks
		img.fill_rect(Rect2i(x, h - 8, 6, 7), Color(0.83, 0.74, 0.55))
		img.fill_rect(Rect2i(x + 1, h - 9, 4, 1), dark)
		img.fill_rect(Rect2i(x + 4, h - 7, 2, 6), Color(0.68, 0.58, 0.4))


## A low house of stone and plaster with an open porch, a lit door, a lantern on its sign post and a bench and rail for whoever comes in from the road.
static func _wayhouse(img: Image) -> void:
	var w := img.get_width()
	var h := img.get_height()
	var tile := Color(0.27, 0.42, 0.5)
	var plaster := Color(0.88, 0.81, 0.66)
	var beam := Color(0.36, 0.24, 0.15)
	var stone := Color(0.6, 0.58, 0.6)
	var glow := Color(1.0, 0.8, 0.4)
	var eave := h / 2 - 2
	img.fill_rect(Rect2i(w - 14, 0, 6, 10), stone.darkened(0.1))   # the chimney
	img.fill_rect(Rect2i(w - 15, 0, 8, 2), stone.darkened(0.35))
	img.fill_rect(Rect2i(3, eave, w - 6, h - 2 - eave), plaster)
	img.fill_rect(Rect2i(3, h - 9, w - 6, 7), stone)
	for x in range(5, w - 6, 6):
		img.fill_rect(Rect2i(x, h - 9 + (x / 6 % 2) * 3, 1, 3), stone.darkened(0.3))
	img.fill_rect(Rect2i(3, h - 6, w - 6, 1), stone.darkened(0.25))
	for x in [3, 15, w - 17, w - 5]:
		img.fill_rect(Rect2i(x, eave, 2, h - 11 - eave), beam)
	for y in range(5, eave + 2):   # the roof
		var half := mini(w / 2 - 1, w / 2 - 8 + (y - 5))
		img.fill_rect(Rect2i(w / 2 - half, y, half * 2, 1), tile.darkened(0.3) if y % 4 == 0 else tile)
	img.fill_rect(Rect2i(9, 4, w - 18, 2), tile.lightened(0.25))
	img.fill_rect(Rect2i(1, eave + 1, w - 2, 2), tile.darkened(0.45))
	img.fill_rect(Rect2i(w / 2 - 6, h - 19, 12, 17), beam)   # the door, open and lit
	img.fill_rect(Rect2i(w / 2 - 4, h - 17, 8, 15), glow.darkened(0.12))
	img.fill_rect(Rect2i(w / 2 - 4, h - 17, 8, 5), glow)
	for x in [7, w - 14]:   # a window each side
		img.fill_rect(Rect2i(x, eave + 6, 7, 7), beam)
		img.fill_rect(Rect2i(x + 1, eave + 7, 5, 5), glow.darkened(0.05))
		img.fill_rect(Rect2i(x + 3, eave + 7, 1, 5), beam)
	img.fill_rect(Rect2i(1, h - 23, 1, 22), beam)   # the sign post and its lantern
	img.fill_rect(Rect2i(1, h - 23, 6, 1), beam)
	img.fill_rect(Rect2i(4, h - 22, 4, 5), beam)
	img.fill_rect(Rect2i(5, h - 21, 2, 3), glow.lightened(0.3))
	img.fill_rect(Rect2i(w - 15, h - 5, 12, 2), beam.lightened(0.25))   # the bench
	img.fill_rect(Rect2i(w - 14, h - 3, 1, 2), beam)
	img.fill_rect(Rect2i(w - 5, h - 3, 1, 2), beam)


static func paint_yard(c: CanvasItem, y: Dictionary, origin: Vector2, area: Vector2, centre: Vector2, cell: float, dim: Color) -> void:
	var r: Rect2i = y["rect"]
	c.draw_texture_rect(yard_texture(str(y["id"]), str(y["stage"]), r.size), Rect2(origin + (Vector2(r.position) - centre) * cell + area * 0.5, Vector2(r.size) * cell), false, dim)


static func _yard_prop(y: Dictionary, tint: Color) -> Dictionary:
	var r: Rect2i = y["rect"]
	return {"key": "yard_%s_%s" % [y["place"], y["id"]], "kind": "well", "tex": yard_texture(str(y["id"]), str(y["stage"]), r.size), "x": float(r.position.x) + float(r.size.x) * 0.5, "z": float(r.end.y) - 0.5, "h": float(r.size.y), "tint": tint}
