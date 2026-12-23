## What the house's kingdom looks like out in the world (GameKingdom; rendering only): the family's banner flying from the gate towers of
## every town it holds, over the town's own colours, and a small crown over its mark on the world map. The banner has the colour of the
## house's crest (GameBloodline), or the data's plain one until there is a crest. With no holding nothing is drawn, asked or made.
extends RefCounted

const W := 14
const H := 20

static var _banners: Dictionary = {}   # the field's colour -> the banner's texture


## The colour of the family's banner: its crest's field, or the data's `plain`.
static func field_color(d: GameDynasty) -> Color:
	var c := GameBloodline.crest_of(d)
	var plain := str(GameKingdom.data()["banner"]["plain"])
	return Color.html(plain if c.is_empty() else str(GameBloodline.field(str(c["field"])).get("color", plain)))


## The banner on its pole, made once for a colour: a swallow-tailed flag with a lozenge on it.
static func image(field: Color) -> Image:
	var img := Image.create_empty(W, H, false, Image.FORMAT_RGBA8)
	var ink := Color(0.12, 0.09, 0.14)
	var metal := Color.html(str(GameKingdom.data()["banner"]["metal"]))
	if field.get_luminance() > 0.55:   # (gold on a pale field would not show)
		metal = ink
	img.fill_rect(Rect2i(0, 0, 3, H), ink)
	img.fill_rect(Rect2i(1, 1, 1, H - 1), Color(0.62, 0.45, 0.26))
	for y in range(1, 12):
		var end := W - 1 - (maxi(0, 3 - absi(y - 6)) if absi(y - 6) < 3 else 0)   # the swallow tail
		for x in range(3, end + 1):
			var edge := y == 1 or y == 11 or x == end
			img.set_pixel(x, y, ink if edge else (field.lightened(0.18) if y < 4 else field))
	for y in range(-2, 3):   # the lozenge
		for x in range(-2, 3):
			if absi(x) + absi(y) <= 2:
				img.set_pixel(6 + x, 6 + y, metal)
	return img


static func banner(d: GameDynasty) -> Texture2D:
	var f := field_color(d)
	if not _banners.has(f):
		if _banners.size() > 12:
			_banners.clear()
		_banners[f] = ImageTexture.create_from_image(image(f))
	return _banners[f]


## Whether the house's banner flies from a piece of a wall: the tower by a gate of a town it holds.
static func flies(d: GameDynasty, p: Dictionary) -> bool:
	return not d.kingdom.is_empty() and str(p["k"]) == "jamb" and GameKingdom.holds(d, str(p.get("town", p["p"])))


## The banner over a gate tower whose picture fills `tower`, from above: its foot on the battlements.
static func paint(c: CanvasItem, d: GameDynasty, tower: Rect2, tint: Color) -> void:
	var tex := banner(d)
	var px := tower.size.x / 16.0
	c.draw_texture_rect(tex, Rect2(tower.position + Vector2(6.0, 6.0 - float(H)) * px, Vector2(W, H) * px), false, tint)


## The banners on the towers in `view` for the 2.5D picture, as its props (`y` lifts one to the tower's top).
static func props(d: GameDynasty, view: Rect2i, tint: Color) -> Array:
	var out: Array = []
	if d.kingdom.is_empty() or not GameKingdom.holdings(d).any(func(h): return view.grow(80).has_point(Vector2i(int(h["x"]), int(h["z"])))):
		return out
	var top := WallArt.tiles_tall("jamb")
	for p in GameWalls.pieces_in(view):
		if flies(d, p):
			out.append({"key": "house_%d_%d" % [int(p["x"]), int(p["z"])], "kind": "house_banner", "tex": banner(d), "x": float(int(p["x"])) + 0.5, "z": float(int(p["z"])) + 0.5,
				"y": top - 0.1, "h": float(H) / 16.0, "tint": tint})
	return out


## A small crown with its foot at `foot`: a town of the house's on the world map.
static func crown(c: CanvasItem, foot: Vector2, s: float) -> void:
	var w := maxf(5.0, s * 0.75)
	var h := w * 0.95
	var ink := Color(0.1, 0.08, 0.14)
	var gold := Color.html(str(GameKingdom.data()["banner"]["metal"]))
	c.draw_colored_polygon(_crown(foot + Vector2(0, 1.5), w + 2.0, h + 4.0), ink)
	c.draw_colored_polygon(_crown(foot, w, h), gold)


static func _crown(foot: Vector2, w: float, h: float) -> PackedVector2Array:
	return PackedVector2Array([foot + Vector2(-w, 0), foot + Vector2(-w, -h), foot + Vector2(-w * 0.45, -h * 0.5), foot + Vector2(0, -h * 1.1),
		foot + Vector2(w * 0.45, -h * 0.5), foot + Vector2(w, -h), foot + Vector2(w, 0)])
