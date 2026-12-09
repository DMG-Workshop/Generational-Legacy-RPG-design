## The family's airship moored at a town's mast, painted as pixel art in code (rendering only; the look is each hull's `look` in
## data/world/airships.json, where it stands is GameAirship's). A ship is `w` tiles wide and `h` tall (16 pixels a tile): an envelope (the
## balloon) with a band of its stripe and a fin, ropes down to a hull of planks with a rail, ports and a rudder, and under it the mooring
## mast on its foot at the bottom middle, which is the mast's tile. A mast with no ship of the family's is only the pole (`mast_texture`).
## Light comes from the top left, the outline is 1 pixel, nothing is random. Made once for each hull and kept.
class_name AirshipArt
extends RefCounted

const TILE := 16

static var _tex: Dictionary = {}


static func _c(look: Dictionary, key: String) -> Color:
	return Color.html(str(look[key]))


## The pixels of a moored ship of one hull's look.
static func image(look: Dictionary) -> Image:
	var w := int(look["w"]) * TILE
	var h := int(look["h"]) * TILE
	var img := Image.create_empty(w, h, false, Image.FORMAT_RGBA8)
	var cx := float(w) * 0.5
	# the envelope: an ellipse over the upper part, lit from the top left
	var ecy := float(h) * 0.3
	var erx := float(w) * 0.5 - 2.0
	var ery := float(h) * 0.26
	for y in h:
		for x in w:
			var u := (float(x) + 0.5 - cx) / erx
			var v := (float(y) + 0.5 - ecy) / ery
			var r := u * u + v * v
			if r > 1.0:
				continue
			var col := _c(look, "envelope")
			var lit := -u * 0.6 - v * 0.8
			if lit > 0.55:
				col = _c(look, "envelope_hi")
			elif lit < -0.45 or r > 0.82:
				col = _c(look, "envelope_dk")
			if absf(v) < 0.16:   # the band round its middle
				col = _c(look, "stripe") if lit > -0.45 else _c(look, "stripe").darkened(0.3)
			elif absi(x - int(cx)) <= 0 and v < 0.0:   # a seam along the top
				col = col.darkened(0.15)
			img.set_pixel(x, y, col)
	# a fin at the tail (the right end)
	var fin_x := int(cx + erx) - 3
	for y in range(int(ecy - ery * 0.55), int(ecy + 2)):
		for x in range(fin_x, mini(w - 1, fin_x + 3)):
			if img.get_pixel(x, y).a == 0.0:
				img.set_pixel(x, y, _c(look, "stripe").darkened(0.15))
	# the hull: a boat of planks under the envelope, narrowing to the keel
	var hy0 := int(float(h) * 0.62)
	var hy1 := int(float(h) * 0.78)
	var half_top := float(w) * 0.5 - 3.0
	for y in range(hy0, hy1):
		var t := float(y - hy0) / float(maxi(1, hy1 - hy0 - 1))
		var half := half_top * (1.0 - 0.45 * t * t)
		for x in w:
			var dx := float(x) + 0.5 - cx
			if absf(dx) > half:
				continue
			var col := _c(look, "hull")
			if y == hy0:
				col = _c(look, "hull_hi")   # the rail
			elif (y - hy0) % 3 == 0:
				col = _c(look, "hull_dk")   # a seam between planks
			elif dx > half - 2.0:
				col = _c(look, "hull_dk")
			elif dx < -half + 2.0:
				col = _c(look, "hull_hi")
			img.set_pixel(x, y, col)
	# ports along the side
	var ports := maxi(2, int(look["w"]))
	for i in ports:
		var px := int(cx - half_top * 0.6 + (half_top * 1.2) * float(i) / float(maxi(1, ports - 1)))
		img.set_pixel(px, hy0 + 2, _c(look, "outline"))
		img.set_pixel(px, hy0 + 3, _c(look, "envelope_hi").darkened(0.2))
	# the rudder at the stern
	for y in range(hy0 + 1, hy1 + 2):
		for x in range(int(cx + half_top) - 1, int(cx + half_top) + 2):
			if x < w and img.get_pixel(x, y).a == 0.0:
				img.set_pixel(x, y, _c(look, "hull_dk"))
	# the ropes from the envelope's lower edge down to the rail
	var ropes := 4
	for i in ropes:
		var f := float(i) / float(ropes - 1) * 2.0 - 1.0
		var top := Vector2(cx + f * erx * 0.75, ecy + ery * sqrt(maxf(0.0, 1.0 - 0.5625 * f * f)) - 1.0)
		var bottom := Vector2(cx + f * half_top * 0.85, float(hy0))
		_line(img, top, bottom, _c(look, "rope"))
	# the mooring mast under the hull, on its foot at the bottom middle, and the line that ties her to it
	var mx := int(cx) - 1
	for y in range(hy1 + 1, h - 2):
		img.set_pixel(mx, y, _c(look, "mast"))
		img.set_pixel(mx + 1, y, _c(look, "mast").darkened(0.25))
	for x in range(mx - 2, mx + 4):
		img.set_pixel(x, h - 2, _c(look, "mast").darkened(0.2))
		img.set_pixel(x, h - 1, _c(look, "mast").darkened(0.4))
	_line(img, Vector2(float(mx) + 0.5, float(hy1 + 2)), Vector2(cx - half_top * 0.3, float(hy1 - 1)), _c(look, "rope"))
	_outline(img, _c(look, "outline"))
	return img


## A bare mooring mast (no ship of the family's at it): one tile wide, two tall, with a ring at its top.
static func mast_image(look: Dictionary) -> Image:
	var w := TILE
	var h := TILE * 2
	var img := Image.create_empty(w, h, false, Image.FORMAT_RGBA8)
	var mx := w / 2 - 1
	for y in range(3, h - 2):
		img.set_pixel(mx, y, _c(look, "mast"))
		img.set_pixel(mx + 1, y, _c(look, "mast").darkened(0.25))
	for x in range(mx - 2, mx + 4):
		img.set_pixel(x, 3, _c(look, "rope"))
		img.set_pixel(x, h - 2, _c(look, "mast").darkened(0.2))
		img.set_pixel(x, h - 1, _c(look, "mast").darkened(0.4))
	_outline(img, _c(look, "outline"))
	return img


static func _line(img: Image, a: Vector2, b: Vector2, col: Color) -> void:
	var n := int(ceil(maxf(absf(b.x - a.x), absf(b.y - a.y))))
	for i in n + 1:
		var p := a.lerp(b, float(i) / float(maxi(1, n)))
		var x := int(p.x)
		var y := int(p.y)
		if x >= 0 and y >= 0 and x < img.get_width() and y < img.get_height() and img.get_pixel(x, y).a == 0.0:
			img.set_pixel(x, y, col)


## A 1-pixel outline round everything drawn.
static func _outline(img: Image, col: Color) -> void:
	var w := img.get_width()
	var h := img.get_height()
	var marks: Array = []
	for y in h:
		for x in w:
			if img.get_pixel(x, y).a > 0.0:
				continue
			for o in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var q: Vector2i = Vector2i(x, y) + o
				if q.x >= 0 and q.y >= 0 and q.x < w and q.y < h and img.get_pixel(q.x, q.y).a > 0.0 and img.get_pixel(q.x, q.y) != col:
					marks.append(Vector2i(x, y))
					break
	for m in marks:
		img.set_pixel(m.x, m.y, col)


## The moored ship of a hull, kept.
static func texture(kind: String) -> Texture2D:
	var key := "ship:" + kind
	if not _tex.has(key):
		var look: Dictionary = GameAirship.hull(kind).get("look", {})
		_tex[key] = null if look.is_empty() else ImageTexture.create_from_image(image(look))
	return _tex[key]


## The bare mast, in the first hull's colours, kept.
static func mast_texture() -> Texture2D:
	if not _tex.has("mast"):
		_tex["mast"] = ImageTexture.create_from_image(mast_image(GameAirship.hulls()[0]["look"]))
	return _tex["mast"]


## What stands at a town's mast: {tex, w, h} in tiles (the picture's bottom middle is the mast's tile), the ship when the family's is
## moored there.
static func at_mast(d: GameDynasty, town: String) -> Dictionary:
	if GameAirship.moored(d) == town:
		var kind := str(d.airship["kind"])
		var look: Dictionary = GameAirship.hull(kind)["look"]
		return {"tex": texture(kind), "w": float(look["w"]), "h": float(look["h"]), "prop_h": float(look["prop_h"]), "ship": true}
	return {"tex": mast_texture(), "w": 1.0, "h": 2.0, "prop_h": 2.0, "ship": false}
