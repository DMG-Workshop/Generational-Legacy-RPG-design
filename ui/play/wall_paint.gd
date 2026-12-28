## The town walls from above, painted along WallLine's line (drawing only). The wall is a solid thing seen from the south and above: each stretch
## is a strip of ground raised `FACE` art pixels, so its top (a walk between two rows of battlements) lies that far up the picture and its south
## face shows below it, as tall as the wall wherever the line runs across the view and hidden behind the next stretch where it runs away from
## it. A column of art pixels at a time, whole pixels only: nothing is turned or smoothed. The stone is WallArt's (its colours and courses),
## a little lighter on the side the light comes from. A palisade is the same line stake by stake.
## Each stretch, tower, lintel and leaf is one small picture with its own depth, painted when first seen and kept with the town's line, so the
## screen sorts them among the people, trees and buildings as it did the tiles; together they join to the pixel.
class_name WallPaint
extends RefCounted

const P := 16                # art pixels a tile
const FACE := 30             # the wall's face (the wall is three tiles tall: its face, its walk and its battlements together cover what the old did)
const TOWER := 40            # a turret's face
const GATE_TOWER := 44       # a gate tower's
const LINTEL := 47           # the top of the lintel over a passage
const ARCH := [33, 11]       # the passage's height at its sides, and how much more in the middle
const MERLON := 5            # how tall the battlements stand
const HEAD := 8              # the room over a tower for its banner
const STAKES := 4            # art pixels of the line from a stake to the next
const STAKE := 38            # a stake's height
const SHADE := Vector2i(6, 4)   # how far the wall's shadow falls on the ground (art pixels)
const AHEAD := 20            # tiles past the view the stretches are painted ahead of time
const AHEAD_US := 1200       # and how long that may take of a frame (microseconds)
const BACK := 4.0            # tiles behind the wall in which the heir is hidden by it (WallArt.fade's, for a wall)

static var _kept: Dictionary = {}    # place -> {line, pieces}
static var _stock: Dictionary = {}   # the pictures the stretches are cut from (stone, stakes, battlements)
static var painted := 0              # pictures made (tests)


# ---------------------------------------------------------------- what is in view

## The pieces of every wall in a rectangle of tiles: [{kind ("seg", "tower", "lintel" or "leaf"), depth (the row its foot stands on, for the
## screen's order), x, z (the anchor), box (where its picture lies: art pixels from the anchor), foot, mid, tall (for the fade), ...}].
static func pieces_in(view: Rect2i) -> Array:
	var out: Array = []
	for place in GameWalls.places_in(view):
		var town := _town(place)
		var v := Rect2i((view.position - Vector2i(town["x"], town["z"])) * P, view.size * P)
		for p in town["pieces"]:
			if v.intersects(p["box"]):
				out.append(p)
	return out


static func _town(place: String) -> Dictionary:
	var line := WallLine.of(place)
	var k: Dictionary = _kept.get(place, {})
	if not k.is_empty() and is_same(k["line"], line):
		return k
	for p in _kept.keys():   # let go of the pictures of the towns that went
		if GameWalls.tiles(p).is_empty():
			_kept.erase(p)
	k = {"line": line, "x": int(line["x"]), "z": int(line["z"]), "pieces": _pieces(place, line)}
	k["segs"] = (k["pieces"] as Array).filter(func(p): return p["kind"] == "seg")
	k["left"] = (k["segs"] as Array).size()   # the stretches not painted yet
	_kept[place] = k
	return k


static func reset() -> void:
	_kept = {}
	_stock = {}


static func _pieces(place: String, line: Dictionary) -> Array:
	var out: Array = []
	var at := {"x": int(line["x"]), "z": int(line["z"])}
	var towers: Array = []
	for t in line["towers"]:
		var c: Vector2 = t["c"]
		var h: Vector2 = t["half"]
		var a := Vector2i(roundi((c.x - h.x) * P), roundi((c.y - h.y) * P))
		var ground := Rect2i(a, Vector2i(roundi(h.x * 2.0 * P), roundi(h.y * 2.0 * P)))
		var tall := TOWER if t["gate"] == "" else GATE_TOWER
		towers.append(ground)
		out.append(at.merged({"kind": "tower", "tower": t, "ground": ground, "tall": tall, "place": place, "depth": c.y + h.y + at["z"], "foot": c.y + h.y, "mid": c.x, "wide": h.x + 0.5,
			"box": Rect2i(ground.position - Vector2i(1, tall + MERLON + HEAD + 1), ground.size + Vector2i(2 + SHADE.x, tall + MERLON + HEAD + 2 + SHADE.y))}))
	var segs: Array = line["segs"]
	var made: Array = []   # the stretches, in their order along the line
	for s in segs:
		var quad := PackedVector2Array([(s["a"] + s["na"]) * P, (s["b"] + s["nb"]) * P, (s["b"] - s["nb"]) * P, (s["a"] - s["na"]) * P])
		var lo := quad[0].min(quad[1]).min(quad[2]).min(quad[3])
		var hi := quad[0].max(quad[1]).max(quad[2]).max(quad[3])
		var near: Array = []   # the towers it runs into: the strip stops at them
		for g in towers:
			if (g as Rect2i).intersects(Rect2i(Vector2i(lo.floor()), Vector2i((hi - lo).ceil()) + Vector2i.ONE)):
				near.append(g)
		var mid: Vector2 = s["mid"]
		var p := at.merged({"kind": "seg", "seg": s, "quad": quad, "towers": near, "depth": mid.y + 0.35 + at["z"], "foot": mid.y + 0.5, "mid": mid.x, "wide": 1.0, "tall": FACE,
			"box": Rect2i(Vector2i(lo.floor()) - Vector2i(3, FACE + MERLON + 12), Vector2i((hi - lo).ceil()) + Vector2i(6 + SHADE.x, FACE + MERLON + 14 + SHADE.y)), "i": made.size(), "town": place})
		made.append(p)
		out.append(p)
	for g in line["gates"]:
		var a: Vector2 = g["a"]
		var b: Vector2 = g["b"]
		var axis := int(g["axis"])
		var lo := a.min(b)
		var hi := a.max(b)
		var tall := LINTEL
		for kind in ["lintel", "leaf"]:
			var half := WallLine.HALF if kind == "lintel" else (0.14 if axis == 0 else 0.62)
			var off := Vector2(0.0, half) if axis == 0 else Vector2(half, 0.0)
			var quad := PackedVector2Array([(a - off) * P, (b - off) * P, (b + off) * P, (a + off) * P])
			out.append(at.merged({"kind": kind, "gate": g, "quad": quad, "depth": hi.y + (0.9 if kind == "lintel" else 0.0) + at["z"], "foot": hi.y, "mid": (a.x + b.x) * 0.5, "wide": 2.0, "tall": tall,
				"box": Rect2i(Vector2i(((lo - off) * P).floor()) - Vector2i(3, tall + MERLON + 6), Vector2i(((hi - lo + off * 2.0) * P).ceil()) + Vector2i(6, tall + MERLON + 8))}))
	return out


# ---------------------------------------------------------------- on the screen

## Paints the stretches a little way past the view, within AHEAD_US a frame, so a town that comes into view at a gallop is painted already.
static func ahead(view: Rect2i) -> void:
	var until := 0
	var wide := view.grow(AHEAD)
	for place in GameWalls.places_in(wide):
		var town := _town(place)
		if int(town["left"]) <= 0:
			continue
		var v := Rect2i((wide.position - Vector2i(town["x"], town["z"])) * P, wide.size * P)
		for p in town["segs"]:
			if not p.has("tex") and v.intersects(p["box"]):
				if until == 0:
					until = Time.get_ticks_usec() + AHEAD_US
				elif Time.get_ticks_usec() >= until:
					return
				_picture(p, Color.WHITE)
				_shadow(p)


## The shadows of the pieces on the ground, before anything that stands there.
static func shadows(c: CanvasItem, pieces: Array, origin: Vector2, area: Vector2, centre: Vector2, cell: float, dark := 1.0) -> void:
	for p in pieces:
		if p["kind"] == "seg" or p["kind"] == "tower":
			if not p.has("shadow"):
				_shadow(p)
			if p["shadow"] != null:
				_put(c, p["shadow"], p["shadow_at"], p, origin, area, centre, cell, Color(1, 1, 1, maxf(dark, 0.35)))


## Whether a leaf or a lintel is that of a gate of GameWalls ({}: of none).
static func is_gate(p: Dictionary, g: Dictionary) -> bool:
	return not g.is_empty() and p.has("gate") and str(p["gate"]["id"]) == str(g["id"]) and Vector2i(int(p["x"]), int(p["z"])) + (p["gate"]["centre"] as Vector2i) == g["centre"]


## One piece: `heir` (tiles) behind it makes it thin, `shut` draws a gate's leaf, `banner` is the town's colour for its gate towers.
static func paint(c: CanvasItem, p: Dictionary, origin: Vector2, area: Vector2, centre: Vector2, cell: float, dim: Color, heir: Vector2, shut: bool, banner: Color) -> void:
	if p["kind"] == "leaf" and (not shut or bool(p["gate"]["own"])):
		return
	_picture(p, banner)
	_put(c, p["tex"], p["at"], p, origin, area, centre, cell, Color(dim.r, dim.g, dim.b, fade(p, heir)))


static func _put(c: CanvasItem, tex: Texture2D, at: Vector2i, p: Dictionary, origin: Vector2, area: Vector2, centre: Vector2, cell: float, tint: Color) -> void:
	if tex != null:
		c.draw_texture_rect(tex, Rect2(origin + (Vector2(at) / float(P) + Vector2(p["x"], p["z"]) - centre) * cell + area * 0.5, tex.get_size() * cell / float(P)), false, tint)


## How much of a piece shows with the heir at `heir`: all of it, or WallArt's `fade_alpha` while it hides them.
static func fade(p: Dictionary, heir: Vector2) -> float:
	if p["kind"] == "lintel" or p["kind"] == "leaf":
		return 1.0
	var foot := float(p["foot"]) + float(p["z"])
	var back := BACK if p["kind"] == "seg" else BACK + 1.0
	if heir.y < foot and heir.y > foot - back and absf(heir.x - float(p["mid"]) - float(p["x"])) <= float(p["wide"]) + 0.5:
		return float(WallArt.data()["fade_alpha"])
	return 1.0


## Where a banner stands on a gate tower: the rectangle of the tower's half by the passage, on the screen (KingdomArt.paint).
static func tower_head(p: Dictionary, origin: Vector2, area: Vector2, centre: Vector2, cell: float) -> Rect2:
	var g: Rect2i = p["ground"]
	var j: Vector2i = p["tower"]["jamb"]
	var x := g.position.x + (g.size.x / 2 if j.x > 0 else 0) if j.x != 0 else g.position.x + (g.size.x - P) / 2
	var y := (g.position.y + g.size.y / 2 if j.x != 0 else (g.position.y + 5 if j.y < 0 else g.end.y - 6)) - int(p["tall"]) - 6
	var at := origin + (Vector2(x, y) / float(P) + Vector2(p["x"], p["z"]) - centre) * cell + area * 0.5
	return Rect2(at, Vector2(cell, float(p["tall"]) / float(P) * cell))


# ---------------------------------------------------------------- the pictures

static func _picture(p: Dictionary, banner: Color) -> void:
	if p.has("tex"):
		return
	painted += 1
	match str(p["kind"]):
		"seg":
			_kept[p["town"]]["left"] = int(_kept[p["town"]]["left"]) - 1
			var img := _outlined(_body(p), (p["box"] as Rect2i).position, _beside(p))
			p["tex"] = ImageTexture.create_from_image(img)
			p["at"] = (p["box"] as Rect2i).position
		"tower":
			var img := tower_image(p["ground"].size, int(p["tall"]), str(p["tower"]["mat"]), p["tower"]["jamb"] if not bool(p["tower"]["own"]) else Vector2i.ZERO, banner, p["tower"]["gate"] != "")
			p["tex"] = ImageTexture.create_from_image(img)
			p["at"] = Vector2i(p["ground"].position) - Vector2i(1, int(p["tall"]) + MERLON + HEAD + 1)
		_:
			p["tex"] = ImageTexture.create_from_image(_outlined(_passage(p), Vector2i.ZERO, []))
			p["at"] = (p["box"] as Rect2i).position


static func _shadow(p: Dictionary) -> void:
	p["shadow"] = null
	if p["kind"] == "tower":
		var g: Rect2i = p["ground"]
		var dark := Image.create_empty(g.size.x, g.size.y, false, Image.FORMAT_RGBA8)
		dark.fill(_shade_color())
		p["shadow"] = ImageTexture.create_from_image(dark)
		p["shadow_at"] = g.position + SHADE
		return
	var sh := _shadow_of(p["quad"])
	if not sh.is_empty():
		p["shadow"] = ImageTexture.create_from_image(sh["img"])
		p["shadow_at"] = sh["at"]


## A stretch's neighbours along its wall (the northern ones first), as many as may lie by its picture: no outline is drawn over them.
static func _beside(p: Dictionary) -> Array:
	var segs: Array = _kept[p["town"]]["segs"]
	var i := int(p["i"])
	var reach := 1 + ceili(absf((p["seg"]["n"] as Vector2).x) * 3.0)   # (the more it runs away from the view, the more of them stand over its face)
	var out := segs.slice(maxi(0, i - reach), i + reach + 1).filter(func(o): return int(o["i"]) != i and int(o["seg"]["run"]) == int(p["seg"]["run"]))
	if not out.is_empty() and float(out[0]["foot"]) > float(out.back()["foot"]):
		out.reverse()
	return out


static func _shade_color() -> Color:
	return Color(0.05, 0.05, 0.12, 0.3)


## A strip of ground cut into columns: for each column of art pixels from `x0` on, [top row, foot row, whether its foot is the strip's own side
## (else the next stretch goes on there), how far along the strip its foot is (0 to 1)], or [] where the strip has none of it.
static func _columns(q: PackedVector2Array, x0: int, wide: int) -> Array:
	var out: Array = []
	out.resize(wide)
	for i in wide:
		var x := float(x0 + i) + 0.5
		var top := INF
		var foot := -INF
		var side := false
		var u := 0.0
		for e in 4:   # sides are the edges 0 (from the start to the end) and 2 (back again); 1 and 3 are its ends
			var a := q[e]
			var b := q[(e + 1) % 4]
			if (a.x <= x) == (b.x <= x):
				continue
			var t := (x - a.x) / (b.x - a.x)
			var y := a.y + (b.y - a.y) * t
			top = minf(top, y)
			if y > foot:
				foot = y
				side = e % 2 == 0
				u = t if e == 0 else 1.0 - t
		out[i] = [roundi(top), roundi(foot), side, u] if top < foot else []
	return out


## A stretch of wall without its outline: the picture fills the piece's box.
static func _body(p: Dictionary) -> Image:
	if p.has("body"):
		return p["body"]
	var box: Rect2i = p["box"]
	var img := Image.create_empty(box.size.x, box.size.y, false, Image.FORMAT_RGBA8)
	var s: Dictionary = p["seg"]
	if str(s["mat"]) == "pale":
		_stakes(img, p)
	else:
		_stone(img, p)
	p["body"] = img
	return img


static func _stone(img: Image, p: Dictionary) -> void:
	var box: Rect2i = p["box"]
	var s: Dictionary = p["seg"]
	var q: PackedVector2Array = p["quad"]
	var dir := ((s["b"] as Vector2) - (s["a"] as Vector2)).normalized()
	var out_n: Vector2 = s["n"]
	var face: Image = _face(shade_of(out_n if out_n.y > 0.0 else -out_n))
	var cap := WallArt._c("cap", 0)
	var walk := WallArt._c("cap", 1)
	var x0 := box.position.x
	var y0 := box.position.y
	# the raised strip: its rim, the face under its south side, then the walk within the rim
	var cols := _columns(q, x0, box.size.x)
	for i in cols.size():
		var c: Array = cols[i]
		if c.is_empty():
			continue
		for part in _clip(int(c[0]), int(c[1]), x0 + i, p["towers"]):
			var top: int = part[0]
			var foot: int = part[1]
			img.fill_rect(Rect2i(i, top - FACE - y0, 1, foot - top), cap)
			if bool(c[2]) and foot == int(c[1]):
				img.blit_rect(face, Rect2i(_brick(cols, i, float(c[3])), 0, 1, FACE), Vector2i(i, foot - FACE - y0))
	var inner := PackedVector2Array()
	for k in 4:
		var mid := (q[k] + q[3 - k]) * 0.5
		inner.append(mid + (q[k] - mid) * 0.66)
	var incols := _columns(inner, x0, box.size.x)
	for i in incols.size():
		var c: Array = incols[i]
		if c.is_empty():
			continue
		for part in _clip(int(c[0]), int(c[1]), x0 + i, p["towers"]):
			img.fill_rect(Rect2i(i, int(part[0]) - FACE - y0, 1, int(part[1]) - int(part[0])), walk)
	# moss at the foot of a stretch here and there
	var n := int(s["s"])
	if (n * 7 + int(s["run"]) * 3) % 5 == 0:
		var mx := clampi(img.get_width() / 2 + (n * 5) % 7 - 3, 0, cols.size() - 1)
		for i in range(mx, mini(mx + 3, cols.size())):
			if not (cols[i] as Array).is_empty() and bool(cols[i][2]):
				img.fill_rect(Rect2i(i, int(cols[i][1]) - 5 - y0, 1, 2), WallArt._c("moss"))
	# the battlements, two on each side of a stretch, the north ones first
	var shape := 0 if absf(dir.x) > 0.8 else (2 if absf(dir.x) < 0.42 else 1)
	var m: Image = _merlon(shape)
	var spots: Array = []
	for side in [0, 1]:
		var a := q[0] if side == 0 else q[3]
		var b := q[1] if side == 0 else q[2]
		var ca := q[3] if side == 0 else q[0]
		var cb := q[2] if side == 0 else q[1]
		for f in ([0.25, 0.75] if shape < 2 else [0.5]):   # (seen end on, each hides the next: half as many)
			var at := a.lerp(b, f)
			spots.append(at + (ca.lerp(cb, f) - at).normalized() * 1.6)
	spots.sort_custom(func(u, v): return u.y < v.y)
	for at in spots:
		var hidden := false
		for g in p["towers"]:
			hidden = hidden or (g as Rect2i).grow(1).has_point(Vector2i((at as Vector2).floor()))
		if not hidden:
			var deep := m.get_height() - MERLON
			img.blit_rect_mask(m, m, Rect2i(Vector2i.ZERO, m.get_size()), Vector2i(roundi(at.x - m.get_width() * 0.5) - x0, roundi(at.y - deep * 0.5) - FACE - MERLON - y0))


## The column of the stone's picture for a column of the wall: the stone's joints lie along the wall, so where it runs away from the view several
## stones pass in one pixel and a joint among them is what shows.
static func _brick(cols: Array, i: int, u: float) -> int:
	var here := u * P
	var before := here
	if i > 0 and not (cols[i - 1] as Array).is_empty() and bool(cols[i - 1][2]):
		before = float(cols[i - 1][3]) * P
	var lo := minf(here, before)
	var hi := maxf(here, before)
	if hi - lo > 1.0 and lo < 8.0 and hi >= 8.0:
		return 8
	return clampi(int(here), 0, P - 1)


## What is left of the rows [top, foot) of a column at `x` outside the towers' ground.
static func _clip(top: int, foot: int, x: int, towers: Array) -> Array:
	var parts: Array = [[top, foot]]
	for g in towers:
		var r: Rect2i = g
		if x < r.position.x or x >= r.end.x:
			continue
		var left: Array = []
		for p in parts:
			if int(p[0]) < r.position.y:
				left.append([p[0], mini(p[1], r.position.y)])
			if int(p[1]) > r.end.y:
				left.append([maxi(p[0], r.end.y), p[1]])
		parts = left
	return parts


## Stakes along the line, each a post of its own standing on it, the ones behind first.
static func _stakes(img: Image, p: Dictionary) -> void:
	var box: Rect2i = p["box"]
	var s: Dictionary = p["seg"]
	var a: Vector2 = s["a"] * P
	var b: Vector2 = s["b"] * P
	var k := maxi(1, roundi(a.distance_to(b) / STAKES))
	var spots: Array = []
	for i in k:
		spots.append([a.lerp(b, (float(i) + 0.5) / float(k)), int(s["s"]) * 4 + i])
	if b.y < a.y:
		spots.reverse()
	for sp in spots:
		var at: Vector2 = sp[0]
		var hidden := false
		for g in p["towers"]:
			hidden = hidden or (g as Rect2i).has_point(Vector2i(at.floor()))
		if hidden:
			continue
		var img_s: Image = _stake(int(sp[1]) % 4)
		img.blit_rect_mask(img_s, img_s, Rect2i(Vector2i.ZERO, img_s.get_size()), Vector2i(roundi(at.x - 2.5), roundi(at.y + 2.0) - img_s.get_height()) - box.position)


## The picture (its corner at `at`) with a line of ink round it; where a neighbour along the wall stands, that
## line is the neighbour's own pixels instead, so no crack opens between two pictures when the view stands between two pixels.
static func _outlined(body: Image, at: Vector2i, beside: Array) -> Image:
	var size := body.get_size()
	var all := Rect2i(Vector2i.ZERO, size)
	var ink := Image.create_empty(size.x, size.y, false, Image.FORMAT_RGBA8)
	ink.fill(WallArt._c("outline"))
	var out := Image.create_empty(size.x, size.y, false, Image.FORMAT_RGBA8)
	for o in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		out.blit_rect_mask(ink, body, all, o)
	if not beside.is_empty():
		var whole := Image.create_empty(size.x, size.y, false, Image.FORMAT_RGBA8)
		for n in beside:
			var nb := _body(n)
			whole.blit_rect_mask(nb, nb, Rect2i(Vector2i.ZERO, nb.get_size()), (n["box"] as Rect2i).position - at)
		var under := Image.create_empty(size.x, size.y, false, Image.FORMAT_RGBA8)   # the neighbours where the ink would lie
		under.blit_rect_mask(whole, out, all, Vector2i.ZERO)
		out.blit_rect_mask(under, under, all, Vector2i.ZERO)
	out.blit_rect_mask(body, body, all, Vector2i.ZERO)
	return out


## The ground's shadow of a stretch: its own strip, a little down and to the right of it (so the stretches' shadows join as they do).
static func _shadow_of(q: PackedVector2Array) -> Dictionary:
	var x0 := floori(minf(minf(q[0].x, q[1].x), minf(q[2].x, q[3].x)))
	var x1 := ceili(maxf(maxf(q[0].x, q[1].x), maxf(q[2].x, q[3].x)))
	var cols := _columns(q, x0, x1 - x0)
	var top := 1 << 30
	var foot := -(1 << 30)
	for c in cols:
		if not (c as Array).is_empty():
			top = mini(top, int(c[0]))
			foot = maxi(foot, int(c[1]))
	if foot <= top:
		return {}
	var img := Image.create_empty(cols.size(), foot - top, false, Image.FORMAT_RGBA8)
	for i in cols.size():
		if not (cols[i] as Array).is_empty():
			img.fill_rect(Rect2i(i, int(cols[i][0]) - top, 1, int(cols[i][1]) - int(cols[i][0])), _shade_color())
	return {"img": img, "at": Vector2i(x0, top) + SHADE}


## The light on a face that looks along `n` (its part toward the view): 0 the lightest (it faces the light, up and to the left) to 3.
static func shade_of(n: Vector2) -> int:
	if n.x < -0.6:
		return 0
	return 1 if n.x < 0.25 else (2 if n.x < 0.72 else 3)


static func _tone(c: Color, shade: int) -> Color:
	return [c.lightened(0.1), c, c.darkened(0.1), c.darkened(0.2)][shade]


## A tile of the wall's face, `FACE` tall: courses of stone eight pixels high under a dark string course, a dark foot.
static func _face(shade: int) -> Image:
	var key := "face:%d" % shade
	if not _stock.has(key):
		var img := Image.create_empty(P, FACE, false, Image.FORMAT_RGBA8)
		WallArt._courses(img, 1, FACE, 0, [_tone(WallArt._c("stone", 0), shade), _tone(WallArt._c("stone", 1), shade)])
		img.fill_rect(Rect2i(0, 0, P, 1), WallArt._c("mortar"))
		img.fill_rect(Rect2i(0, FACE - 3, P, 3), _tone(WallArt._c("stone", 1).darkened(0.25), shade))
		_stock[key] = img
	return _stock[key]


## A battlement: a block standing on the wall's edge, wide along a wall that runs across the view (0), slanting (1) or away from it (2).
static func _merlon(shape: int, tower := false) -> Image:
	var key := "merlon:%d:%s" % [shape, tower]
	if not _stock.has(key):
		var w: int = [5, 4, 3][shape]
		var deep: int = [3, 3, 4][shape]
		var img := Image.create_empty(w, deep + MERLON, false, Image.FORMAT_RGBA8)
		var name := "tower" if tower else "stone"
		img.fill_rect(Rect2i(0, 0, w, deep), WallArt._c("cap", 0).lightened(0.12))
		img.fill_rect(Rect2i(0, deep, w, MERLON), WallArt._c(name, 0))
		img.fill_rect(Rect2i(w - 1, deep, 1, MERLON), WallArt._c(name, 1))
		img.fill_rect(Rect2i(0, deep + MERLON - 1, w, 1), WallArt._c("mortar"))
		_stock[key] = img
	return _stock[key]


## A stake of a palisade, five pixels wide: sharpened, round (lit on the left), bound by two rails; four of them, not quite alike.
static func _stake(i: int) -> Image:
	var key := "stake:%d" % i
	if not _stock.has(key):
		var tall: int = STAKE + [0, 2, -1, 1][i]
		var img := Image.create_empty(5, tall, false, Image.FORMAT_RGBA8)
		var wood := WallArt._c("wood", 0).darkened([0.0, 0.08, 0.03, 0.12][i])
		var dark := WallArt._c("wood", 1)
		img.fill_rect(Rect2i(0, 4, 5, tall - 4), wood)
		img.fill_rect(Rect2i(1, 2, 3, 2), wood.lightened(0.2))
		img.fill_rect(Rect2i(2, 0, 1, 2), wood.lightened(0.28))
		img.fill_rect(Rect2i(1, 4, 1, tall - 4), wood.lightened(0.14))
		img.fill_rect(Rect2i(4, 4, 1, tall - 4), dark)
		for up in [10, 27]:
			img.fill_rect(Rect2i(0, tall - up, 5, 2), dark.lightened(0.08))
			img.fill_rect(Rect2i(0, tall - up - 1, 5, 1), wood.lightened(0.1))
		img.fill_rect(Rect2i(0, tall - 3, 5, 3), dark.darkened(0.35))
		_stock[key] = img
	return _stock[key]


## A tower standing on `ground` (art pixels), its face `tall`, with a pixel round it for its outline: its floor within a ring of battlements, its
## south face with an arrow slit, and on a gate tower the town's banner on the half by the passage (`jamb`, the way along the map the passage lies).
static func tower_image(ground: Vector2i, tall: int, mat: String, jamb: Vector2i, banner: Color, gate: bool) -> Image:
	var w := ground.x
	var deep := ground.y
	var img := Image.create_empty(w + 2, deep + tall + MERLON + HEAD + 2, false, Image.FORMAT_RGBA8)
	var pale := mat == "pale"
	var body := Image.create_empty(w, tall, false, Image.FORMAT_RGBA8)
	var up := 1 + HEAD   # the top row of its battlements
	var y := up + MERLON + deep   # the top of the face
	if pale:
		for x in range(0, w, STAKES):
			var st := _stake((x / STAKES) % 4)
			body.blit_rect(st, Rect2i(0, 5, STAKES, STAKE - 6), Vector2i(x, 0))
			body.blit_rect(st, Rect2i(0, 5, STAKES, STAKE - 6), Vector2i(x, tall - STAKE + 6))
		body.fill_rect(Rect2i(0, tall - 3, w, 3), WallArt._c("wood", 1).darkened(0.35))
		body.fill_rect(Rect2i(0, 0, w, 3), WallArt._c("wood", 0).lightened(0.1))
		body.fill_rect(Rect2i(0, 2, w, 1), WallArt._c("wood", 1))
		img.fill_rect(Rect2i(1, up + MERLON, w, deep), WallArt._c("wood", 0).lightened(0.12))   # a floor of planks
		for yy in range(up + MERLON, y, 4):
			img.fill_rect(Rect2i(1, yy, w, 1), WallArt._c("wood", 1))
	else:
		WallArt._courses(body, 1, tall, 1, [WallArt._c("tower", 0), WallArt._c("tower", 1)])
		body.fill_rect(Rect2i(0, 0, w, 1), WallArt._c("mortar"))
		body.fill_rect(Rect2i(0, 0, 1, tall), WallArt._c("tower", 0).lightened(0.12))
		body.fill_rect(Rect2i(w - 2, 0, 2, tall), WallArt._c("tower", 1))
		body.fill_rect(Rect2i(0, tall - 4, w, 4), WallArt._c("tower", 1).darkened(0.25))
		img.fill_rect(Rect2i(1, up + MERLON, w, deep), WallArt._c("cap", 0))
		img.fill_rect(Rect2i(4, up + 3 + MERLON, w - 6, deep - 6), WallArt._c("cap", 1))
		img.fill_rect(Rect2i(4, up + 3 + MERLON, w - 6, 2), WallArt._c("cap", 1).darkened(0.18))   # the parapet's shadow on the floor
	var half := w / 2
	var bx := (0 if jamb.x < 0 else half) if jamb.x != 0 else (w - P) / 2   # the banner's half
	var sx := (half if jamb.x < 0 else 0) + (half - 2) / 2 if jamb.x != 0 else (w - 2) / 2
	if jamb == Vector2i.ZERO or jamb.x != 0:
		body.fill_rect(Rect2i(sx, 13, 2, 9), WallArt._c("slit"))
	if jamb.x != 0:
		body.fill_rect(Rect2i(bx + 7, 4, 2, 27), WallArt._c("pole"))
		body.fill_rect(Rect2i(bx + 3, 6, 10, 14), banner)
		body.fill_rect(Rect2i(bx + 3, 6, 10, 2), banner.lightened(0.3))
		body.fill_rect(Rect2i(bx + 3, 18, 10, 2), banner.darkened(0.25))
	img.blit_rect(body, Rect2i(0, 0, w, tall), Vector2i(1, y))
	if not pale:
		var m := _merlon(0, true)
		var side := _merlon(2, true)
		var k := maxi(2, roundi((w + 3) / 8.0))
		for row in [0, 1]:
			for i in k:
				var x := 1 + roundi(float(w - 5) * float(i) / float(k - 1))
				img.blit_rect(m, Rect2i(Vector2i.ZERO, m.get_size()), Vector2i(x, up if row == 0 else y - 3 - MERLON))
			if row == 0:
				var j := maxi(1, roundi((deep - 6) / 8.0))
				for i in range(1, j + 1):
					var yy := up + roundi(float(deep - 4) * float(i) / float(j + 1))
					img.blit_rect(side, Rect2i(Vector2i.ZERO, side.get_size()), Vector2i(1, yy))
					img.blit_rect(side, Rect2i(Vector2i.ZERO, side.get_size()), Vector2i(1 + w - 3, yy))
	if jamb.y != 0:   # beside a passage that runs east and west the face looks at a wall: the banner flies from the floor instead
		var px := w / 2 - 4
		var py := up + MERLON + deep / 2 - 20
		img.fill_rect(Rect2i(px, py, 2, 20), WallArt._c("pole"))
		img.fill_rect(Rect2i(px + 2, py + 1, 8, 8), banner)
		img.fill_rect(Rect2i(px + 2, py + 1, 8, 2), banner.lightened(0.3))
		img.fill_rect(Rect2i(px + 2, py + 7, 8, 2), banner.darkened(0.25))
	return _outlined(img, Vector2i.ZERO, [])


## The lintel over a passage (an arch under a walk with battlements, or a palisade's planks on two logs) or its shut leaf: a strip from the one
## tower to the other as the wall's stretches are, open below.
static func _passage(p: Dictionary) -> Image:
	var box: Rect2i = p["box"]
	var img := Image.create_empty(box.size.x, box.size.y, false, Image.FORMAT_RGBA8)
	var q: PackedVector2Array = p["quad"]
	var g: Dictionary = p["gate"]
	var pale := str(g["mat"]) == "pale"
	var leaf: bool = p["kind"] == "leaf"
	var cols := _columns(q, box.position.x, box.size.x)
	var y0 := box.position.y
	var wood := WallArt._c("wood", 0)
	var dark := WallArt._c("wood", 1)
	var face := Image.create_empty(P, LINTEL, false, Image.FORMAT_RGBA8)
	if leaf:
		face.fill(WallArt._c("pole"))
		for x in range(0, P, 4):
			face.fill_rect(Rect2i(x, 0, 1, LINTEL), WallArt._c("pole").darkened(0.3))
		for yy in [LINTEL - 12, LINTEL - 28]:
			face.fill_rect(Rect2i(0, yy, P, 2), WallArt._c("iron"))
	elif pale:
		face.fill(wood.darkened(0.12))
		face.fill_rect(Rect2i(0, 0, P, 1), wood.lightened(0.2))
		face.fill_rect(Rect2i(0, 6, P, 1), dark)
	else:
		WallArt._courses(face, 1, LINTEL, 1, [WallArt._c("stone", 0), WallArt._c("stone", 1)])
		face.fill_rect(Rect2i(0, 0, P, 1), WallArt._c("mortar"))
	var top_c := (WallArt._c("pole").lightened(0.15) if leaf else (wood.lightened(0.12) if pale else WallArt._c("cap", 1)))
	var rim := (WallArt._c("iron") if leaf else (dark if pale else WallArt._c("cap", 0)))
	var tall := LINTEL if not leaf else LINTEL - 2
	for i in cols.size():
		var c: Array = cols[i]
		if c.is_empty():
			continue
		var top := int(c[0]) - tall - y0
		var foot := int(c[1]) - tall - y0
		img.fill_rect(Rect2i(i, top, 1, foot - top), top_c)
		img.fill_rect(Rect2i(i, top, 1, 1), rim)
		img.fill_rect(Rect2i(i, foot - 1, 1, 1), rim)
		if not bool(c[2]):
			continue
		var f := float(c[3])
		var open := float(ARCH[0]) + float(ARCH[1]) * sqrt(maxf(0.0, 1.0 - (2.0 * f - 1.0) * (2.0 * f - 1.0))) if not pale else float(ARCH[0] + ARCH[1] - 5)
		var from := 0 if not leaf else 0
		var rows := tall if leaf else tall - roundi(open)
		img.blit_rect(face, Rect2i(int(f * 3.0 * P) % P, from, 1, rows), Vector2i(i, foot))
		if not leaf and not pale:
			img.fill_rect(Rect2i(i, foot + rows - 2, 1, 2), WallArt._c("cap", 1))   # the arch's own stones
			if open > 40.0 and i % 4 == 0:
				img.fill_rect(Rect2i(i, foot + rows, 1, 3), WallArt._c("iron"))   # the teeth of the raised portcullis
	if not leaf and not pale:
		var across := absf(q[1].x - q[0].x) > absf(q[1].y - q[0].y)
		var m := _merlon(0 if across else 2)
		var spots: Array = []
		for side in [0, 1]:
			var a := q[0] if side == 0 else q[3]
			var b := q[1] if side == 0 else q[2]
			var in_n := ((q[3] if side == 0 else q[0]) - a).normalized() * 1.6
			var k := 6 if across else 3
			for i in k:
				spots.append(a.lerp(b, (float(i) + 0.5) / float(k)) + in_n)
		spots.sort_custom(func(u, v): return u.y < v.y)
		for at in spots:
			img.blit_rect(m, Rect2i(Vector2i.ZERO, m.get_size()), Vector2i(roundi(at.x - m.get_width() * 0.5) - box.position.x, roundi(at.y - (m.get_height() - MERLON) * 0.5) - tall - MERLON - y0))
	return img
