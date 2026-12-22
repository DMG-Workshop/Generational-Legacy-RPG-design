## The family's boat as the screens draw it under the heir (rendering only; the look is each hull's `look` in data/world/boats.json, where the
## heir is and whether they are aboard is GameBoat's). A boat is `w` tiles wide and `h` tall (16 pixels a tile), seen from the side with her
## bow to the left (the way the mounts' art faces): a hull of planks that rises to the bow and the stern, a rail, a dark inside, and for a hull
## with a `sail` a mast with a furled sail along its boom. The bottom middle of the picture is the keel under the heir's tile. Light comes from
## the top left, the outline is 1 pixel, nothing is random. Made once for each hull and kept.
class_name BoatArt
extends RefCounted

const TILE := 16

static var _tex: Dictionary = {}
static var _front: Dictionary = {}


static func _c(look: Dictionary, key: String) -> Color:
	return Color.html(str(look[key]))


## The pixels of a boat of one hull's look; `front_only`, only her near planks and rail, which the screens draw over those aboard, so they sit in her.
static func image(look: Dictionary, front_only: bool = false) -> Image:
	var w := int(round(float(look["w"]) * TILE))
	var h := int(round(float(look["h"]) * TILE))
	var img := Image.create_empty(w, h, false, Image.FORMAT_RGBA8)
	var cx := float(w) * 0.5
	var hull_h := maxi(7, int(float(TILE) * 0.55))   # the planks' height at the middle
	var keel := h - 2
	var top := keel - hull_h
	var half := float(w) * 0.5 - 1.5
	for y in range(top - 3, keel):
		for x in w:
			var u := (float(x) + 0.5 - cx) / half   # -1 at the bow (left) to 1 at the stern
			if absf(u) > 1.0:
				continue
			# the sheer line sweeps up at both ends; the bottom curves up to the keel
			var rise := 3.0 * u * u
			var sheer := float(top) - rise
			var bottom := float(keel) - 4.0 * u * u * u * u - (1.0 if absf(u) > 0.8 else 0.0)
			var fy := float(y) + 0.5
			if fy < sheer or fy > bottom:
				continue
			var col := _c(look, "hull")
			var depth := (fy - sheer) / maxf(1.0, bottom - sheer)
			if fy < sheer + 1.5:
				if front_only and absf(u) < 0.86:
					continue   # (the far rail)
				col = _c(look, "hull_hi")   # the rail
			elif depth < 0.34 and absf(u) < 0.86:
				if front_only:
					continue
				col = _c(look, "inner")   # the dark inside, over the near plank
			elif int(fy - sheer) % 3 == 0:
				col = _c(look, "hull_dk")   # a seam between planks
			elif u > 0.55:
				col = _c(look, "hull_dk")
			elif u < -0.45 and depth < 0.6:
				col = _c(look, "hull_hi")
			img.set_pixel(x, y, col)
	if front_only:
		return img
	if bool(look.get("sail", false)):
		var mx := int(cx) - 1
		var mast_top := 2
		for y in range(mast_top, top - 1):
			img.set_pixel(mx, y, _c(look, "mast"))
			img.set_pixel(mx + 1, y, _c(look, "mast").darkened(0.25))
		# the furled sail along the boom, a bundle of cloth lashed at its foot
		var boom_y := top - 5
		for x in range(mx - int(half * 0.55), mx + int(half * 0.5)):
			for y in range(boom_y - 1, boom_y + 2):
				if x >= 0 and x < w and img.get_pixel(x, y).a == 0.0:
					img.set_pixel(x, y, _c(look, "sailcloth") if y == boom_y - 1 else _c(look, "sailcloth").darkened(0.18))
		for x in range(mx - int(half * 0.55), mx + int(half * 0.5), 5):
			img.set_pixel(x, boom_y, _c(look, "mast"))
		# a stay from the masthead to the bow
		_line(img, Vector2(float(mx), float(mast_top)), Vector2(3.0, float(top) - 3.0), _c(look, "sailcloth").darkened(0.35))
	else:
		# a pair of oars shipped over the near side
		for x in range(int(cx) - 5, int(cx) + 6):
			var y := top + 2 + (x - int(cx)) / 3
			if x >= 0 and x < w and y >= 0 and y < h:
				img.set_pixel(x, y, _c(look, "mast"))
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


## The boat of a hull, kept.
static func texture(kind: String) -> Texture2D:
	if not _tex.has(kind):
		var look: Dictionary = GameBoat.hull(kind).get("look", {})
		_tex[kind] = null if look.is_empty() else ImageTexture.create_from_image(image(look))
	return _tex[kind]


## Her near side alone, kept.
static func front(kind: String) -> Texture2D:
	if not _front.has(kind):
		var look: Dictionary = GameBoat.hull(kind).get("look", {})
		_front[kind] = null if look.is_empty() else ImageTexture.create_from_image(image(look, true))
	return _front[kind]


## How the screens draw the boat the heir is aboard, in the shape `SandboxScreen._riding` gives a mount: {species, tex, w, h (tiles), seat, fly}, or
## {} when the heir is not aboard.
static func under_heir(d: GameDynasty) -> Dictionary:
	if not GameBoat.aboard(d):
		return {}
	var kind := GameBoat.kind_of(d)
	var look: Dictionary = GameBoat.hull(kind).get("look", {})
	var tex := texture(kind)
	if look.is_empty() or tex == null:
		return {}
	return {"species": "boat", "tex": tex, "w": float(look["w"]), "h": float(look["h"]), "seat": float(look["seat"]), "fly": 0.0, "front": front(kind)}


# ---------------------------------------------------------------- the ferry's landing stage

const DOCK_W := 3.0   # tiles
const DOCK_H := 2.5
static var _dock: Texture2D = null


## The landing stage at a coastal town's harbour: a deck of planks on piles, a post with the ferryman's bell under a little roof, a lantern post
## and a coil of rope. Its bottom middle stands on the first water tile off the shore. Made once and kept.
static func dock_texture() -> Texture2D:
	if _dock == null:
		_dock = ImageTexture.create_from_image(dock_image())
	return _dock


static func dock_image() -> Image:
	var w := int(DOCK_W * TILE)
	var h := int(DOCK_H * TILE)
	var img := Image.create_empty(w, h, false, Image.FORMAT_RGBA8)
	var wood := Color.html("#8a6a42")
	var light := Color.html("#b8925e")
	var dark := Color.html("#543a22")
	var bell := Color.html("#d8b048")
	var deck := h - 12
	for x in [4, 5, 22, 23, 24, 41, 42]:   # the piles under the deck
		for y in range(deck + 5, h - 1):
			img.set_pixel(x, y, dark)
	for y in range(deck - 3, deck + 6):   # the deck: planks laid across, a lit front edge over a dark face
		for x in range(1, w - 1):
			var col := wood if x % 6 != 0 else dark
			if y == deck + 2:
				col = light
			elif y > deck + 2:
				col = dark if x % 6 != 0 else dark.darkened(0.3)
			elif y == deck - 3:
				col = light if x % 6 != 0 else wood
			img.set_pixel(x, y, col)
	for y in range(5, deck - 1):   # the bell's post and its arm
		img.set_pixel(9, y, light)
		img.set_pixel(10, y, wood)
		img.set_pixel(11, y, dark)
	for x in range(9, 21):
		img.set_pixel(x, 7, light)
		img.set_pixel(x, 8, dark)
	for x in range(6, 23):   # its roof
		img.set_pixel(x, 5, Color.html("#7a3f2c"))
		if x > 7 and x < 21:
			img.set_pixel(x, 4, Color.html("#a65a3c"))
		if x > 10 and x < 18:
			img.set_pixel(x, 3, Color.html("#a65a3c"))
	for row in [[9, 17, 18], [10, 16, 19], [11, 16, 19], [12, 16, 19], [13, 15, 20]]:   # the bell
		for x in range(int(row[1]), int(row[2]) + 1):
			img.set_pixel(x, int(row[0]), bell if x > int(row[1]) else bell.lightened(0.35))
	img.set_pixel(18, 14, dark)
	for y in range(13, deck - 1):   # the lantern's post
		img.set_pixel(39, y, wood)
		img.set_pixel(40, y, dark)
	for y in range(9, 14):
		for x in range(37, 42):
			img.set_pixel(x, y, Color.html("#ffd878") if x > 37 and x < 41 and y > 9 and y < 13 else dark)
	for y in range(deck - 6, deck - 2):   # a coil of rope
		for x in range(25, 33):
			img.set_pixel(x, y, Color.html("#cdb98a") if (y - deck) % 2 == 0 else Color.html("#9c8656"))
	_outline(img, Color.html("#1a120a"))
	return img
