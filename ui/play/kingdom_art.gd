## What the house's kingdom looks like out in the world (GameKingdom; rendering only): the family's banner flying from the gate towers of
## every town it holds, over the town's own colours, and a small crown over its mark on the world map. The banner has the colour of the
## house's crest (GameBloodline), or the data's plain one until there is a crest. With no holding nothing is drawn, asked or made.
extends RefCounted

const W := 14
const H := 20

static var _banners: Dictionary = {}   # the field's colour -> the banner's texture


## The colour of the family's banner: its crest's field, or the data's `plain`.
static func field_color(d: GameDynasty) -> Color:
	return Color.html(GameWatch.color(d))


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
	return not d.kingdom.is_empty() and str(p["k"]) == "jamb" and GameKingdom.rules(d, str(p.get("town", p["p"])))   # (not while another holds it: GameWatch)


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


## What stands over a town on the world map: the house's own (`mark`), or one it has a pact with (`clasp`); nothing over any other.
static func town_mark(c: CanvasItem, d: GameDynasty, id: String, foot: Vector2, s: float) -> void:
	if d.kingdom.is_empty():
		return
	if GameKingdom.holds(d, id):
		mark(c, d, id, foot, s)
	else:
		clasp(c, str(GameLeague.pact(d, id).get("kind", "")), foot, s)


## Two hands clasped over a town of the league (GameLeague): on a blue disc for trade, on a green shield with a gold rim for an ally, and
## apart on a grey disc for a broken word. Nothing for a town that has promised nothing.
static func clasp(c: CanvasItem, kind: String, foot: Vector2, s: float) -> void:
	if kind not in ["trade", "ally", "broken"]:
		return
	var r := maxf(7.0, s * 0.95)
	var at := foot - Vector2(0, r)
	var ink := Color(0.1, 0.08, 0.14)
	var gold := Color.html(str(GameKingdom.data()["banner"]["metal"]))
	if kind == "ally":
		c.draw_colored_polygon(_shield(at, r + 2.0), ink)
		c.draw_colored_polygon(_shield(at, r + 0.5), gold)
		c.draw_colored_polygon(_shield(at, r - 1.5), Color(0.16, 0.45, 0.27))
	else:
		c.draw_circle(at, r + 1.5, ink)
		c.draw_circle(at, r, Color(0.86, 0.88, 0.92) if kind == "trade" else Color(0.55, 0.53, 0.55))
		c.draw_circle(at, r - 1.5, Color(0.2, 0.36, 0.6) if kind == "trade" else Color(0.34, 0.32, 0.35))
	var gap := r * 0.3 if kind == "broken" else 0.0
	var w := maxf(2.5, r * 0.34)
	for side in [-1.0, 1.0]:   # an arm from each side, its cuff, and the hand in the middle
		var hand := at + Vector2(side * gap, -r * 0.08 + gap * 0.6)
		var cuff := at + Vector2(side * r * 0.62, r * 0.2)
		c.draw_line(cuff, hand, Color(0.97, 0.84, 0.68) if side < 0.0 else Color(0.78, 0.56, 0.4), w)
		c.draw_line(cuff - Vector2(0, w * 0.75), cuff + Vector2(0, w * 0.75), Color.WHITE if side < 0.0 else gold, maxf(1.5, w * 0.5))
	if gap == 0.0:   # the fingers of the one over the other
		c.draw_circle(at + Vector2(0, -r * 0.1), w * 0.72, Color(0.97, 0.84, 0.68))
		c.draw_line(at + Vector2(w * 0.1, -r * 0.1 - w * 0.6), at + Vector2(w * 0.1, -r * 0.1 + w * 0.6), Color(0.5, 0.34, 0.25), 1.0)


static func _shield(at: Vector2, r: float) -> PackedVector2Array:
	return PackedVector2Array([at + Vector2(-r, -r), at + Vector2(r, -r), at + Vector2(r, r * 0.25), at + Vector2(0, r * 1.15), at + Vector2(-r, r * 0.25)])


## What stands over a town of the house's on the world map: the crown (grey while another holds the town), and a red flag beside it while a
## host is gathering against it (GameWatch).
static func mark(c: CanvasItem, d: GameDynasty, id: String, foot: Vector2, s: float) -> void:
	crown(c, foot, s, not GameKingdom.rules(d, id))
	if GameWatch.threatened(d, id):
		var r := maxf(5.0, s * 0.8)
		var at := foot - Vector2(maxf(5.0, s * 0.75) + r * 0.6, 0)   # (the name is on the other side)
		var ink := Color(0.1, 0.08, 0.14)
		c.draw_rect(Rect2(at + Vector2(-2.0, -r * 2.0 - 1.0), Vector2(4.0, r * 2.0 + 2.0)), ink)
		var flag := PackedVector2Array([at + Vector2(0, -r * 2.0), at + Vector2(-r * 1.5, -r * 1.45), at + Vector2(0, -r * 0.9)])
		c.draw_colored_polygon(flag, Color(0.93, 0.2, 0.16))
		flag.append(flag[0])
		c.draw_polyline(flag, ink, 1.5)
		c.draw_line(at + Vector2(0, -r * 2.0), at, Color(0.8, 0.7, 0.55), 1.5)


## A small crown with its foot at `foot`: a town of the house's on the world map.
static func crown(c: CanvasItem, foot: Vector2, s: float, lost: bool = false) -> void:
	var w := maxf(5.0, s * 0.75)
	var h := w * 0.95
	var ink := Color(0.1, 0.08, 0.14)
	var gold := Color(0.62, 0.62, 0.66) if lost else Color.html(str(GameKingdom.data()["banner"]["metal"]))
	c.draw_colored_polygon(_crown(foot + Vector2(0, 1.5), w + 2.0, h + 4.0), ink)
	c.draw_colored_polygon(_crown(foot, w, h), gold)


static func _crown(foot: Vector2, w: float, h: float) -> PackedVector2Array:
	return PackedVector2Array([foot + Vector2(-w, 0), foot + Vector2(-w, -h), foot + Vector2(-w * 0.45, -h * 0.5), foot + Vector2(0, -h * 1.1),
		foot + Vector2(w * 0.45, -h * 0.5), foot + Vector2(w, -h), foot + Vector2(w, 0)])
