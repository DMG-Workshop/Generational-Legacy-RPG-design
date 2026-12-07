## The pictures the 2.5D world view (ui/play/world3d_view.gd, batch 3) makes in code from data/art/world3d.json: the trees of every
## look GameWilds.node_look gives (painted at `trees.px_per_tile` pixels a tile, so a tree on the screen is as crisp as the figures),
## the ground's variants (GroundArt's atlas, halved to `decor.texture_px` a tile, with a white tile for the faces coloured only by their
## vertices) and a market stall. Each is made once and kept. Rendering only: nothing here reads or changes a dynasty, and every
## speckle is a hash of where it is, never a die.
extends RefCounted

static var _trees: Dictionary = {}
static var _ground: Dictionary = {}
static var _stall: Texture2D = null


static func _rgb(v: Variant) -> Color:
	var a: Array = v
	return Color(float(a[0]), float(a[1]), float(a[2]))


## The share of a hash of (a, b, c), 0 up to 1.
static func _u(a: int, b: int, c: int) -> float:
	return float(GroundArt.mix(a, b, c, 911) & 0xffff) / 65536.0


# ---------------------------------------------------------------- trees

## Every tree look painted side by side in one texture: {tex, uv {look: Rect2 (normalised)}, size {look: Vector2 (tiles: w, h)}}.
static func tree_atlas(spec: Dictionary) -> Dictionary:
	if not _trees.is_empty():
		return _trees
	var ppt := int(spec["px_per_tile"])
	var looks: Dictionary = spec["looks"]
	var ids: Array = looks.keys()
	ids.sort()
	var sizes := {}
	var total_w := 0
	var max_h := 1
	for id in ids:
		var l: Dictionary = looks[id]
		var px := Vector2i(maxi(4, int(round(float(l["w"]) * ppt))), maxi(4, int(round(float(l["h"]) * ppt))))
		sizes[id] = px
		total_w += px.x + 1
		max_h = maxi(max_h, px.y)
	var img := Image.create_empty(total_w, max_h, false, Image.FORMAT_RGBA8)
	var uv := {}
	var tiles := {}
	var x := 0
	for id in ids:
		var px: Vector2i = sizes[id]
		paint_tree(img, x, max_h - px.y, px.x, px.y, looks[id], str(id).hash())
		uv[id] = Rect2(Vector2(float(x) + 0.02, float(max_h - px.y) + 0.02) / Vector2(total_w, max_h), Vector2(float(px.x) - 0.04, float(px.y) - 0.04) / Vector2(total_w, max_h))
		tiles[id] = Vector2(float(looks[id]["w"]), float(looks[id]["h"]))
		x += px.x + 1
	_trees = {"tex": ImageTexture.create_from_image(img), "uv": uv, "size": tiles, "image": img}
	return _trees


static func _put(img: Image, x: int, y: int, c: Color) -> void:
	if x >= 0 and y >= 0 and x < img.get_width() and y < img.get_height():
		img.set_pixel(x, y, c)


## The leaf colour of a crown's pixel: lit toward the upper left (the sun), dark toward the lower right, in clumps (a hash of the pixel's
## place, so the same tree is always the same), its rim a pixel of the dark.
static func _leaf(l: Dictionary, nx: float, ny: float, px: int, py: int, seed_value: int) -> Color:
	var lit := -(nx + ny) * 0.6 + (_u(px / 2, py / 2, seed_value) - 0.5) * 0.9
	if lit > 0.35:
		return _rgb(l["light"])
	if lit < -0.4:
		return _rgb(l["dark"])
	return _rgb(l["leaf"])


## One tree in the image at (ox, oy), `w` by `h` pixels, by its look's shape and colours.
static func paint_tree(img: Image, ox: int, oy: int, w: int, h: int, l: Dictionary, seed_value: int) -> void:
	var shape := str(l["shape"])
	var trunk := _rgb(l["trunk"])
	var tdark := _rgb(l.get("dark", l["trunk"])).lerp(trunk, 0.4)
	var cx := float(w) * 0.5
	var tw := maxi(2, w / 7)
	match shape:
		"round", "birch":
			var th := int(h * 0.42)
			for y in range(h - th, h):
				for x in range(int(cx) - tw / 2, int(cx) - tw / 2 + tw):
					var c := trunk if x > int(cx) - tw / 2 else tdark
					if shape == "birch" and _u(x, y / 2, seed_value) < 0.28:
						c = _rgb(l["mark"])
					_put(img, ox + x, oy + y, c)
			var rx := float(w) * 0.5 - 0.5
			var ry := float(h) * 0.36
			var my := ry + 0.5
			for y in int(ry * 2.0 + 1.0):
				for x in w:
					var nx := (float(x) + 0.5 - cx) / rx
					var ny := (float(y) + 0.5 - my) / ry
					var rr := nx * nx + ny * ny
					var edge := 1.0 - 0.18 * _u(x, y, seed_value + 3)   # a ragged rim
					if rr > edge:
						continue
					var c := _leaf(l, nx, ny, x, y, seed_value)
					if rr > edge - 0.16:
						c = _rgb(l["dark"])
					_put(img, ox + x, oy + y, c)
		"cone":
			var th := maxi(2, int(h * 0.14))
			for y in range(h - th, h):
				for x in range(int(cx) - tw / 2, int(cx) - tw / 2 + tw):
					_put(img, ox + x, oy + y, trunk if x > int(cx) - tw / 2 else tdark)
			var crown := h - th
			var tiers := 4
			var tier_h := float(crown) / float(tiers)
			for y in crown:
				var tier := int(float(y) / tier_h)
				var within := (float(y) - float(tier) * tier_h) / tier_h
				var half := (float(tier) + 0.6 + within * 0.9) / float(tiers + 1) * cx
				for x in w:
					var dx := float(x) + 0.5 - cx
					if absf(dx) > half:
						continue
					var nx := dx / maxf(1.0, half)
					var c := _leaf(l, nx, within * 0.6 - 0.3, x, y, seed_value)
					if absf(dx) > half - 1.0:
						c = _rgb(l["dark"])
					if l.has("snow") and within < 0.3 and dx < half * 0.5:
						c = _rgb(l["snow"])
					_put(img, ox + x, oy + y, c)
		"droop":
			var th := int(h * 0.5)
			for y in range(h - th, h):
				for x in range(int(cx) - tw / 2, int(cx) - tw / 2 + tw):
					_put(img, ox + x, oy + y, trunk if x > int(cx) - tw / 2 else tdark)
			var rx := float(w) * 0.5 - 0.5
			var ry := float(h) * 0.26
			for y in int(ry * 2.0):
				for x in w:
					var nx := (float(x) + 0.5 - cx) / rx
					var ny := (float(y) + 0.5 - ry) / ry
					if nx * nx + ny * ny > 1.0:
						continue
					_put(img, ox + x, oy + y, _leaf(l, nx, ny, x, y, seed_value))
			for x in w:   # the hanging strands, down most of the way
				if (x + seed_value) % 2 == 1:
					continue
				var nx := (float(x) + 0.5 - cx) / rx
				if absf(nx) > 1.0:
					continue
				var from := int(ry * (1.0 + sqrt(maxf(0.0, 1.0 - nx * nx)) * 0.6))
				var to := int(float(h) * (0.72 + 0.2 * _u(x, 1, seed_value)))
				for y in range(from, to):
					_put(img, ox + x, oy + y, _rgb(l["leaf"]) if (y + x) % 3 != 0 else _rgb(l["dark"]))
		"bare":
			for y in range(int(h * 0.25), h):
				for x in range(int(cx) - tw / 2, int(cx) - tw / 2 + tw):
					_put(img, ox + x, oy + y, trunk if x > int(cx) - tw / 2 else tdark)
			for b in 4:   # branches reaching up and out
				var y0 := int(h * (0.3 + 0.12 * b))
				var dir := 1 if b % 2 == 0 else -1
				var reach := int(w * (0.42 - 0.06 * b))
				for i in reach:
					_put(img, ox + int(cx) + dir * i, oy + y0 - i * 2 / 3, trunk if i % 3 != 2 else tdark)
					_put(img, ox + int(cx) + dir * i, oy + y0 - i * 2 / 3 - 1, tdark)
		"cap":
			var sw := maxi(3, w / 4)
			var cap_h := int(h * 0.42)
			for y in range(cap_h - 2, h):
				for x in range(int(cx) - sw / 2, int(cx) - sw / 2 + sw):
					_put(img, ox + x, oy + y, trunk if x > int(cx) - sw / 2 else trunk.darkened(0.25))
			var rx := float(w) * 0.5 - 0.5
			for y in cap_h:
				for x in w:
					var nx := (float(x) + 0.5 - cx) / rx
					var ny := (float(cap_h - y) - 0.5) / float(cap_h)
					if nx * nx + ny * ny > 1.0:
						continue
					var c := _rgb(l["leaf"]) if nx < 0.3 else _rgb(l["dark"])
					if y >= cap_h - 1:
						c = _rgb(l["dark"])
					elif _u(x / 2, y / 2, seed_value) < 0.12:
						c = _rgb(l["light"])   # its pale spots
					_put(img, ox + x, oy + y, c)


# ---------------------------------------------------------------- the ground's texture

## GroundArt's ground atlas (each kind a column, each variant a row) halved to `px` a tile, with one white tile after the last column:
## {tex, cols (the kinds' list, TileView.kinds()), px, size (Vector2 pixels), white (Rect2, normalised)}.
static func ground_atlas(px: int) -> Dictionary:
	if not _ground.is_empty() and int(_ground["px"]) == px:
		return _ground
	var all := TileView.kinds()
	var src: Image = GroundArt.ground_image(all).duplicate()
	var size := GroundArt.px()
	var cols := src.get_width() / size
	var rows := src.get_height() / size
	src.resize(cols * px, rows * px, Image.INTERPOLATE_NEAREST)
	var img := Image.create_empty((cols + 1) * px, rows * px, false, Image.FORMAT_RGBA8)
	img.blit_rect(src, Rect2i(0, 0, cols * px, rows * px), Vector2i.ZERO)
	img.fill_rect(Rect2i(cols * px, 0, px, px), Color.WHITE)
	var sz := Vector2(img.get_size())
	_ground = {"tex": ImageTexture.create_from_image(img), "cols": all, "px": px, "size": sz,
		"white": Rect2((Vector2(cols * px, 0) + Vector2(1.5, 1.5)) / sz, Vector2(1, 1) / sz)}
	return _ground


## The rectangle of a ground kind's variant for a tile in the halved atlas, or the white tile for a kind with no look.
static func ground_uv(kind: String, x: int, z: int, px: int) -> Rect2:
	var g := ground_atlas(px)
	var col: int = (g["cols"] as Array).find(kind)
	if col < 0 or not GroundArt.has_kind(kind):
		return g["white"]
	var row := GroundArt.row_of(kind, GroundArt.variant_at(kind, x, z))
	var sz: Vector2 = g["size"]
	var e := 0.02
	return Rect2((Vector2(col * px, row * px) + Vector2(e, e)) / sz, (Vector2(px, px) - Vector2(e, e) * 2.0) / sz)


# ---------------------------------------------------------------- a market stall

## A market stall seen from the front: a striped awning on two poles over a counter of goods (the top-down view's own colours), made once.
static func stall_texture() -> Texture2D:
	if _stall != null:
		return _stall
	var img := Image.create_empty(16, 16, false, Image.FORMAT_RGBA8)
	var red := Color(0.82, 0.25, 0.22)
	var cream := Color(0.94, 0.9, 0.82)
	for x in 16:
		for y in range(1, 5):
			img.set_pixel(x, y, red if (x / 3) % 2 == 0 else cream)
		img.set_pixel(x, 5, red.darkened(0.3) if (x / 3) % 2 == 0 else cream.darkened(0.25))
	for y in range(6, 16):
		img.set_pixel(1, y, Color(0.4, 0.28, 0.16))
		img.set_pixel(14, y, Color(0.4, 0.28, 0.16))
	for y in range(10, 15):
		for x in range(1, 15):
			img.set_pixel(x, y, Color(0.55, 0.38, 0.2) if y > 10 else Color(0.42, 0.28, 0.15))
	for p in [[3, Color(0.85, 0.3, 0.25)], [6, Color(0.9, 0.75, 0.25)], [9, Color(0.4, 0.7, 0.3)], [12, Color(0.85, 0.55, 0.25)]]:
		img.set_pixel(int(p[0]), 9, p[1])
		img.set_pixel(int(p[0]) + 1, 9, p[1])
		img.set_pixel(int(p[0]), 8, (p[1] as Color).lightened(0.2))
	_stall = ImageTexture.create_from_image(img)
	return _stall


## The pixel in the middle of a tree's picture is filled (tests): the look was painted.
static func tree_painted(look: String) -> bool:
	if _trees.is_empty() or not (_trees["uv"] as Dictionary).has(look):
		return false
	var img: Image = _trees["image"]
	var r: Rect2 = _trees["uv"][look]
	var p := Vector2i((r.position + r.size * Vector2(0.5, 0.5)) * Vector2(img.get_size()))
	return img.get_pixelv(p).a > 0.5


# ---------------------------------------------------------------- loot and glowcaps (the extras: world3d_extras.gd)

static var _drops: Dictionary = {}
static var _glowcap: Texture2D = null


## Loot lying on the ground as a 16 by 16 picture, as DropArt draws it from above: a coin pile, a gem in the rarity's colour, an egg
## ringed in it, or a wooden bundle with a clasp in it. Kept per shape and colour.
static func drop_texture(shape: String, col: Color) -> Texture2D:
	var key := "%s|%s" % [shape, col.to_html()]
	if _drops.has(key):
		return _drops[key]
	var img := Image.create_empty(16, 16, false, Image.FORMAT_RGBA8)
	var ink := Color(0.1, 0.07, 0.05)
	match shape:
		"coins":
			var gold := Color("#e8c14a")
			var edge := Color("#7a5a14")
			for c: Vector2 in [Vector2(5.0, 12.0), Vector2(10.5, 12.5), Vector2(7.5, 9.5)]:
				for y in 16:
					for x in 16:
						var dx := (float(x) + 0.5 - c.x) / 3.2
						var dy := (float(y) + 0.5 - c.y) / 1.9
						var r2 := dx * dx + dy * dy
						if r2 <= 1.0:
							img.set_pixel(x, y, edge if r2 > 0.55 or dy > 0.3 else gold)
		"gem":
			for y in range(3, 15):
				var half := 5 - absi(y - 8) if y <= 8 else int(round(5.0 * float(14 - y) / 6.0))
				for x in range(8 - half, 8 + half):
					var c := col.lightened(0.35) if y < 8 and x < 8 else (col if y < 9 else col.darkened(0.3))
					img.set_pixel(x, y, c if (x != 8 - half and x != 8 + half - 1) else ink)
			img.set_pixel(6, 5, Color.WHITE)
		"egg":
			for y in 16:
				for x in 16:
					var dx := (float(x) + 0.5 - 8.0) / 4.2
					var dy := (float(y) + 0.5 - 9.5) / 5.6
					var r2 := dx * dx + dy * dy
					if r2 <= 1.0:
						img.set_pixel(x, y, col if r2 > 0.72 else Color("#efe6cf"))
			img.set_pixel(7, 7, col)
			img.set_pixel(9, 10, col)
		_:
			for y in range(8, 15):
				for x in range(3, 13):
					var c := Color("#9a6b3f") if y < 10 else Color("#7b5330")
					img.set_pixel(x, y, ink if x == 3 or x == 12 or y == 8 or y == 14 or y == 10 else c)
			for y in range(9, 13):
				img.set_pixel(7, y, col)
				img.set_pixel(8, y, col)
	var tex := ImageTexture.create_from_image(img)
	_drops[key] = tex
	return tex


## A glowcap as an 8 by 8 picture: a pale stem and two caps in the glow's colour (SkyLife.paint_glowcap from above).
static func glowcap_texture(col: Color) -> Texture2D:
	if _glowcap != null:
		return _glowcap
	var img := Image.create_empty(8, 8, false, Image.FORMAT_RGBA8)
	var stem := Color(0.75, 0.9, 0.85)
	for y in range(3, 8):
		img.set_pixel(4, y, stem)
	for p in [Vector2i(4, 2), Vector2i(3, 2), Vector2i(5, 2), Vector2i(4, 1), Vector2i(3, 1), Vector2i(5, 1), Vector2i(2, 2), Vector2i(6, 2)]:
		img.set_pixel(p.x, p.y, col)
	for p in [Vector2i(1, 5), Vector2i(2, 5), Vector2i(1, 4), Vector2i(6, 6), Vector2i(7, 6), Vector2i(6, 5)]:
		img.set_pixel(p.x, p.y, col.darkened(0.1))
	img.set_pixel(1, 6, stem)
	img.set_pixel(6, 7, stem)
	_glowcap = ImageTexture.create_from_image(img)
	return _glowcap
