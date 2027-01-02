## The square dressed for a festival (rendering only: GameFestival says what stands where): the stands with an awning in the land's colours and a sign of what is
## done there, the trestle tables, the lantern poles that are lit at dusk, and the bunting across the square. Each picture is painted once at 16 pixels a tile
## and is the same in the view from above and in 2.5D. Nothing here draws a die.
class_name FestivalArt
extends RefCounted

const PX := 16.0
const WOOD := Color(0.42, 0.29, 0.17)
const INK := Color(0.16, 0.12, 0.12)
## The signs, seven pixels square.
const SIGNS := {
	"fist": [".####..", "######.", "#.#.##.", "#######", "######.", ".####..", ".####.."],
	"stone": ["..###..", ".#####.", "#######", "#######", "#######", ".#####.", "..###.."],
	"target": [".#####.", "#.....#", "#.###.#", "#.###.#", "#.###.#", "#.....#", ".#####."],
	"boot": ["..###..", "..###..", "..###..", "..###..", ".#####.", "#######", "#######"],
	"note": ["..#####", "..#...#", "..#...#", "..#...#", ".##..##", "###.###", ".#...#."],
	"pot": [".#.#.#.", "..#.#..", "#######", ".#####.", ".#####.", ".#####.", "..###.."],
	"scroll": ["######.", "#....##", "#.##.#.", "#....#.", "#.##.#.", "#....##", "######."],
	"ribbon": ["..###..", ".#...#.", ".#...#.", "..###..", ".##.##.", ".#...#.", "#.....#"]}

static var _tex: Dictionary = {}


static func colors(d: GameDynasty, place: String) -> Dictionary:
	var l := GameFestival.land_of(d, place)
	return {"flags": (l["flags"] as Array).map(func(c): return Color.html(str(c))), "awning": (l["awning"] as Array).map(func(c): return Color.html(str(c)))}


static func _made(key: String, w: int, h: int, paint: Callable) -> Texture2D:
	if not _tex.has(key):
		if _tex.size() > 120:
			_tex.clear()
		var img := Image.create_empty(w, h, false, Image.FORMAT_RGBA8)
		paint.call(img)
		_tex[key] = ImageTexture.create_from_image(img)
	return _tex[key]


static func _box(img: Image, x: int, y: int, w: int, h: int, col: Color) -> void:
	img.fill_rect(Rect2i(x, y, w, h), col)


## A stand: a striped awning with a scalloped edge on two poles, a counter with a cloth and wares, and its sign on a board over the awning (so that
## nobody standing before it hides it).
static func stand(sign_id: String, awning: Array, flag: Color) -> Texture2D:
	return _made("stand|%s|%s|%s" % [sign_id, awning[0], flag], 28, 36, func(img: Image):
		_box(img, 2, 16, 2, 20, WOOD)
		_box(img, 24, 16, 2, 20, WOOD)
		_box(img, 4, 18, 20, 8, Color(0.12, 0.09, 0.1, 0.86))   # (the shade under it)
		for x in 28:
			var c: Color = awning[(x / 4) % 2]
			var top := 11 if x > 1 and x < 26 else 12
			for y in range(top, 17):
				img.set_pixel(x, y, c.lightened(0.12) if y == top else c)
			img.set_pixel(x, 17, c.darkened(0.25))
			if x % 4 in [1, 2]:
				img.set_pixel(x, 18, c.darkened(0.25))
		_box(img, 7, 0, 13, 12, INK)
		_box(img, 8, 1, 11, 10, Color(0.95, 0.9, 0.78))
		var rows: Array = SIGNS[sign_id]
		for y in rows.size():
			for x in str(rows[y]).length():
				if str(rows[y])[x] == "#":
					img.set_pixel(10 + x, 2 + y, INK)
		_box(img, 2, 7, 5, 3, flag)   # a pennant either side
		_box(img, 20, 7, 5, 3, flag)
		_box(img, 1, 25, 26, 2, WOOD.lightened(0.25))
		for x in [5, 11, 17, 22]:
			_box(img, x, 23, 2, 2, flag.lerp(awning[1], 0.35 if x % 2 == 0 else 0.0))
		_box(img, 2, 27, 24, 9, awning[0].darkened(0.12))
		for x in range(5, 25, 6):
			_box(img, x, 27, 2, 8, awning[1].darkened(0.12))
		_box(img, 2, 35, 24, 1, awning[0].darkened(0.4)))


## A long table with a cloth and a feast on it.
static func table(flag: Color) -> Texture2D:
	return _made("table|%s" % flag, 30, 15, func(img: Image):
		_box(img, 3, 9, 2, 6, WOOD.darkened(0.2))
		_box(img, 25, 9, 2, 6, WOOD.darkened(0.2))
		_box(img, 0, 5, 30, 3, Color(0.95, 0.92, 0.84))
		_box(img, 0, 8, 30, 3, Color(0.84, 0.8, 0.72))
		for x in range(0, 30, 5):
			_box(img, x + 1, 9, 2, 2, flag)
		for p in [[2, 3, Color(0.78, 0.52, 0.25)], [8, 3, Color(0.8, 0.25, 0.2)], [13, 2, Color(0.88, 0.72, 0.4)], [19, 3, Color(0.45, 0.62, 0.3)], [24, 3, Color(0.78, 0.52, 0.25)]]:
			_box(img, p[0], p[1], 4, 5 - p[1], p[2])
			_box(img, p[0] + 1, p[1] - 1, 2, 1, (p[2] as Color).lightened(0.2))
		_box(img, 6, 2, 1, 3, Color(0.6, 0.66, 0.72))
		_box(img, 18, 2, 1, 3, Color(0.6, 0.66, 0.72)))


## A pole with two paper lanterns on its arm and a ribbon round it; `lit` at dusk.
static func lantern(flags: Array, lit: bool) -> Texture2D:
	return _made("lantern|%s|%s" % [flags[0], lit], 18, 36, func(img: Image):
		_box(img, 8, 2, 2, 34, WOOD)
		for y in range(12, 34, 6):
			_box(img, 8, y, 2, 2, flags[0])
		_box(img, 1, 3, 16, 1, WOOD.lightened(0.15))
		_box(img, 8, 0, 2, 2, flags[1])
		for i in 2:
			var x := 0 if i == 0 else 12
			var c: Color = flags[i * 2 % 3]
			var glow := Color(1.0, 0.86, 0.5)
			_box(img, x + 2, 4, 1, 1, INK)
			_box(img, x, 6, 6, 5, c.lerp(glow, 0.55) if lit else c)
			_box(img, x + 1, 5, 4, 7, c.lerp(glow, 0.7) if lit else c.lightened(0.1))
			if lit:
				_box(img, x + 2, 7, 2, 3, Color(1.0, 0.97, 0.82))
			_box(img, x + 1, 5, 4, 1, INK))


## A string of pennants between two poles, `half` tiles either way: the picture the 2.5D view stands across the square (from above it is drawn: TownLifeArt).
static func bunting(flags: Array, half: int, shift: int) -> Texture2D:
	var w := half * 32 + 4
	return _made("bunting|%s|%d|%d" % [flags[0], half, shift], w, 38, func(img: Image):
		_box(img, 0, 2, 2, 36, WOOD)
		_box(img, w - 2, 2, 2, 36, WOOD)
		for x in range(1, w - 1):
			var y := 3 + int(round(sin(float(x) / float(w) * PI) * 7.0))
			img.set_pixel(x, y, WOOD.darkened(0.25))
			var k := x % 16
			if k >= 5 and k <= 11:
				var col: Color = flags[(x / 16 + shift) % flags.size()]
				for j in range(1, 7 - 2 * absi(k - 8) + 1):
					img.set_pixel(x, y + j, col if j > 1 else col.lightened(0.15)))


## What stands of a festival in `view`: [{tex, x, z (its foot), w (tiles), h (tiles), depth, key, night (it shines)}]. The bunting is TownLifeArt's from above.
static func items_in(d: GameDynasty, view: Rect2i) -> Array:
	var out: Array = []
	for s in GameFestival.stands_in(d, view.grow(2)):
		var c := colors(d, str(s["place"]))
		out.append(_item(stand(str(s["sign"]), c["awning"], c["flags"][1]), s, "stand", 1.0))
	for s in GameFestival.dressing_in(d, view.grow(2)):
		var c := colors(d, str(s["place"]))
		if str(s["what"]) == "table":
			out.append(_item(table(c["flags"][0]), s, "table", 0.75))
		else:
			out.append(_item(lantern(c["flags"], bool(s["lit"])), s, "lantern", 0.8))
			out[-1]["night"] = bool(s["lit"])
	return out


static func _item(tex: Texture2D, s: Dictionary, what: String, foot: float) -> Dictionary:
	var wide := 0.5 if what == "table" else 0.0   # (a table lies over two tiles)
	return {"tex": tex, "x": float(int(s["x"])) + 0.5 + wide, "z": float(int(s["z"])) + foot, "w": float(tex.get_width()) / PX, "h": float(tex.get_height()) / PX, "depth": float(int(s["z"])) + foot,
		"key": "fest_%s_%d_%d" % [what, int(s["x"]), int(s["z"])], "night": false}


static func paint(c: Control, it: Dictionary, origin: Vector2, area: Vector2, centre: Vector2, cell: float, dim: Color) -> void:
	var foot := origin + (Vector2(float(it["x"]), float(it["z"])) - centre) * cell + area * 0.5
	var size := Vector2(float(it["w"]), float(it["h"])) * cell
	c.draw_texture_rect(it["tex"], Rect2(foot - Vector2(size.x * 0.5, size.y), size), false, Color.WHITE if bool(it["night"]) else dim)


## The same in 2.5D, as the view's props, with the bunting stood across the square.
static func props(d: GameDynasty, view: Rect2i, tint: Color) -> Array:
	var out: Array = []
	for it in items_in(d, view):
		out.append({"key": it["key"], "kind": "stall", "tex": it["tex"], "x": it["x"], "z": it["z"], "h": it["h"], "tint": Color.WHITE if bool(it["night"]) else tint})
	for sq in GameTownLife.squares_in_bunting(d):
		var half := int(sq.get("half", 6))
		var off := int(sq.get("off", 3))
		if not view.grow(half).has_point(Vector2i(int(sq["x"]), int(sq["z"]))):
			continue
		for j in 2:
			var tex := bunting(flags_of(d, sq), half, j)
			out.append({"key": "bunting_%d_%d_%d" % [int(sq["x"]), int(sq["z"]), j], "kind": "stall", "tex": tex, "x": float(int(sq["x"])), "z": float(int(sq["z"]) + (-off if j == 0 else off)) + 0.5, "h": float(tex.get_height()) / PX, "tint": tint})
	return out


## How somebody at the festival (`act` of GameFestivalWalk) moves on their spot at a time of the world's clock: {lift (tiles), turn (they face the other way)}.
## A dancer hops from foot to foot and turns about, one who cheers jumps twice and waits, those who chat nod. Everybody keeps their own time; `live` false
## (reduced motion) is everyone still.
static func mirth(act: String, id: String, seconds: float, live: bool = true) -> Dictionary:
	if act in ["", "watch"] or not live:
		return {"lift": 0.0, "turn": false}
	var t := seconds + float(absi(hash(id)) % 1000) * 0.01
	match act:
		"dance":
			return {"lift": absf(sin(t * TAU / 1.1)) * 0.16, "turn": fposmod(t, 3.3) >= 1.65}
		"cheer":
			var at := fposmod(t, 3.6)
			return {"lift": absf(sin(at * TAU / 1.0)) * 0.24 if at < 1.0 else 0.0, "turn": false}
	return {"lift": maxf(0.0, sin(t * TAU / 1.9)) * 0.05, "turn": false}


## The colours of a square's bunting: its land's for a town, the old five for a settlement of the family's on market day.
static func flags_of(d: GameDynasty, sq: Dictionary) -> Array:
	var place := str(sq["place"])
	return TownLifeArt.FLAG_COLORS if GameSettle.is_own(place) else colors(d, place)["flags"]


## The night's light of the lantern poles, as WorldLook.glow_sources has it.
static func glows(d: GameDynasty, view: Rect2i) -> Array:
	var spec: Dictionary = GroundArt.light_data()["glow"]["glyphs"]["campfire"].duplicate()
	spec["radius"] = float(spec["radius"]) * 0.7
	return GameFestival.dressing_in(d, view).filter(func(s): return bool(s["lit"])).map(func(s): return {"pos": Vector2(float(int(s["x"])) + 0.5, float(int(s["z"])) + 0.2), "spec": spec})


## The mark of a town that keeps its festival now, over it on the world map: a pole with a two-coloured pennant.
static func map_mark(c: CanvasItem, d: GameDynasty, id: String, foot: Vector2, s: float) -> void:
	if not GameFestival.marked(d, id):
		return
	var flags: Array = colors(d, id)["flags"]
	var top := foot + Vector2(0, -s * 2.2)
	c.draw_line(foot, top, INK, maxf(3.0, s * 0.34))
	c.draw_line(foot, top, Color(0.9, 0.82, 0.62), maxf(1.0, s * 0.14))
	for i in 2:
		var y := s * 0.85 * float(i)
		var tri := PackedVector2Array([top + Vector2(0, y), top + Vector2(s * 1.5, y + s * 0.42), top + Vector2(0, y + s * 0.84)])
		c.draw_colored_polygon(tri, flags[i])
		c.draw_polyline(tri + PackedVector2Array([tri[0]]), INK, 1.0)


static func validate() -> Array:
	var bad: Array = []
	for id in GameFestival.data()["acts"]:
		if not SIGNS.has(str(GameFestival.act_def(id).get("sign", ""))):
			bad.append("festival.json: the act '%s' has a sign nobody can paint" % id)
	for k in SIGNS:
		if (SIGNS[k] as Array).size() != 7 or not (SIGNS[k] as Array).all(func(r): return str(r).length() == 7):
			bad.append("FestivalArt: the sign '%s' is seven by seven" % k)
	return bad
