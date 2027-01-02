## The pictures of the underworld (data/art/underworld.json): one texture with the ground and rock of every land, water and fire, and all that
## stands down there, used by the view from above (under_flat.gd), the 2.5D view (world3d_under.gd) and the map (`map_image`). The lands' ground is
## made from their colours in data/world/underworld.json. Also the light: what glows lights the ground round it (`corners`, worked out once for
## each block of ground), and the heir's lamp lights the rest (`lamp_at`). Rendering only: no rule is here, and no die is drawn.
class_name UnderArt
extends RefCounted

const PATH := "res://data/art/underworld.json"
const Land := preload("res://core/game/game_under_land.gd")
const PX := 16
const WIDE := 256
const GROUNDS := 4       # pictures of each land's ground
const SIDES := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]

static var _cache: Dictionary = {}
static var _texture: ImageTexture = null
static var _rects: Dictionary = {}     # picture -> Rect2 in the texture (pixels)
static var _corners: Dictionary = {}   # Vector2i block -> the light at its tiles' corners
static var _corners_of := ""
static var _figures: Dictionary = {}
static var _maps: Dictionary = {}      # band -> {of, image, done: [the blocks drawn, in the order they were seen]}


static func data() -> Dictionary:
	if _cache.is_empty():
		_cache = GameData.load_json(PATH)
	return _cache


static func setting(key: String) -> Variant:
	return data()["settings"][key]


static func reset() -> void:
	_cache = {}
	_texture = null
	_rects = {}
	_figures = {}
	_corners = {}
	_maps = {}


static func rgb(v: Variant) -> Color:
	var a: Array = v
	return Color(float(a[0]), float(a[1]), float(a[2]))


# ---------------------------------------------------------------- the texture

static func texture() -> ImageTexture:
	if _texture == null:
		_make()
	return _texture


## Where a picture is in the texture, in pixels ("" and unknown ones: an empty rectangle).
static func rect(id: String) -> Rect2:
	texture()
	return _rects.get(id, Rect2())


## The same as a part of the texture (0 to 1), drawn in a hair so a neighbour never shows.
static func uv(id: String) -> Rect2:
	var r := rect(id)
	var s := Vector2(_texture.get_size())
	return Rect2((r.position + Vector2(0.02, 0.02)) / s, (r.size - Vector2(0.04, 0.04)) / s)


## A picture by itself, for one of the people who is drawn by it (`look`).
static func figure(id: String) -> Texture2D:
	if not _figures.has(id):
		var t := AtlasTexture.new()
		t.atlas = texture()
		t.region = rect(id)
		_figures[id] = t
	return _figures[id]


## The lands whose ground has cracks that burst: those with `vents`, and where a landmark with a `ring` stands.
static func _cracked() -> Array:
	var world := Land.data()
	var out: Array = world["lands"].keys().filter(func(l): return world["lands"][l].has("vents"))
	for m in world["landmarks"].values():
		if m.has("ring") and not out.has(str(world["caverns"][str(m["cavern"])]["land"])):
			out.append(str(world["caverns"][str(m["cavern"])]["land"]))
	return out


static func _make() -> void:
	var list: Array = []   # [id, Image]
	var lands: Dictionary = Land.data()["lands"]
	var cracked := _cracked()
	for id in lands:
		var ground := rgb(lands[id]["ground"])
		var rock := rgb(lands[id]["rock"])
		for n in GROUNDS:
			list.append(["ground_%s_%d" % [id, n], _ground(ground, hash([id, n]))])
		if id in cracked:
			list.append(["vent_" + str(id), _vent(ground, hash([id, "vent"]))])
		list.append(["rock_%s" % id, _rock_top(rock, hash([id, "top"]))])
		list.append(["face_%s" % id, _rock_face(rock, hash([id, "face"]))])
	for k in data()["liquids"]:
		for n in 2:
			list.append(["%s_%d" % [k, n], _liquid(data()["liquids"][k]["colors"], n)])
	for id in data()["sprites"]:
		var s: Dictionary = data()["sprites"][id]
		if s.has("recolor"):
			for f in Land.data()["finds"]:
				if str(Land.data()["finds"][f]["look"]) == id:
					list.append(["%s_%s" % [id, f], _paint(s, rgb(Land.data()["finds"][f]["color"]))])
		else:
			list.append([str(id), _paint(s, Color.WHITE)])
	for ore in GameUnderDig.data()["ore_colors"]:
		list.append(["seam_" + str(ore), _seam(rgb(GameUnderDig.data()["ore_colors"][ore]), hash([ore, "seam"]))])
	list.sort_custom(func(a, b): return a[1].get_height() > b[1].get_height() if a[1].get_height() != b[1].get_height() else str(a[0]) < str(b[0]))
	var at := Vector2i.ZERO
	var row := 0
	var places: Array = []
	for e in list:
		var sz: Vector2i = e[1].get_size()
		if at.x + sz.x > WIDE:
			at = Vector2i(0, at.y + row + 1)
			row = 0
		places.append(at)
		row = maxi(row, sz.y)
		at.x += sz.x + 1
	var img := Image.create(WIDE, at.y + row + 1, false, Image.FORMAT_RGBA8)
	_rects = {}
	for i in list.size():
		img.blit_rect(list[i][1], Rect2i(Vector2i.ZERO, list[i][1].get_size()), places[i])
		_rects[str(list[i][0])] = Rect2(Vector2(places[i]), Vector2(list[i][1].get_size()))
	_texture = ImageTexture.create_from_image(img)


static func _paint(s: Dictionary, o: Color) -> Image:
	var img := Image.create(int(s["size"][0]), int(s["size"][1]), false, Image.FORMAT_RGBA8)
	var pal := {}
	for k in s["palette"]:
		pal[k] = Color.html(str(s["palette"][k]))
	if s.has("recolor"):
		pal["o"] = o
		pal["O"] = o.darkened(0.3)
		pal["w"] = o.lerp(Color.WHITE, 0.6)
	for y in (s["rows"] as Array).size():
		var row := str(s["rows"][y])
		for x in row.length():
			if row[x] != ".":
				img.set_pixel(x, y, pal[row[x]])
	return img


static func _n(seed_value: int, x: int, y: int) -> float:
	return Land._h(seed_value & 0xffffff, 3, x, y)


static func _ground(col: Color, sv: int) -> Image:
	var img := Image.create(PX, PX, false, Image.FORMAT_RGBA8)
	for y in PX:
		for x in PX:
			var v := _n(sv, x / 3, y / 2)
			var c := col.darkened(0.07) if v < 0.25 else (col.lightened(0.05) if v > 0.8 else col)
			if _n(sv + 7, x, y) > 0.975:
				c = col.lightened(0.16)
			elif _n(sv + 9, x, y) > 0.97:
				c = col.darkened(0.22)
			img.set_pixel(x, y, c)
	return img


## Ground with cracks in it. The cracks are a little see-through: by that the shaders of both views know what to let glow.
static func _vent(col: Color, sv: int) -> Image:
	var img := _ground(col.darkened(0.12), sv)
	for arm in [[Vector2(8, 8), Vector2(0, 3)], [Vector2(8, 8), Vector2(15, 5)], [Vector2(8, 8), Vector2(5, 15)], [Vector2(8, 8), Vector2(13, 15)], [Vector2(4, 5), Vector2(7, 0)], [Vector2(11, 7), Vector2(11, 0)]]:
		for n in 17:
			var p: Vector2 = (arm[0] as Vector2).lerp(arm[1], float(n) / 16.0) + Vector2(_n(sv, n, int(arm[1].x)) - 0.5, _n(sv + 1, n, int(arm[1].y)) - 0.5) * 1.6
			for off in ([Vector2i.ZERO, Vector2i(1, 0), Vector2i(0, 1)] if n < 9 else [Vector2i.ZERO]):
				var q: Vector2i = (Vector2i(p) + off).clamp(Vector2i.ZERO, Vector2i(PX - 1, PX - 1))
				img.set_pixel(q.x, q.y, Color(0.12, 0.05, 0.07, 0.75))
	return img


static func _rock_top(col: Color, sv: int) -> Image:
	var img := Image.create(PX, PX, false, Image.FORMAT_RGBA8)
	for y in PX:
		for x in PX:
			var v := _n(sv, x / 4, y / 4)
			img.set_pixel(x, y, col.darkened(0.18) if v < 0.35 else (col.lightened(0.06) if v > 0.75 else col.darkened(0.06)))
	return img


static func _rock_face(col: Color, sv: int) -> Image:
	var img := Image.create(PX, PX, false, Image.FORMAT_RGBA8)
	for y in PX:
		for x in PX:
			var band := y / 4
			var step := int(_n(sv, band, 1) * 8.0)
			var c := col.lightened(0.16) if y % 4 == 0 else col.lightened(0.05)
			if (x + step) % 8 == 7:
				c = col.darkened(0.3)
			elif y % 4 == 3:
				c = col.darkened(0.18)
			img.set_pixel(x, y, c)
	return img


## Ore showing in rock: a few lumps with a light and a dark side, and nothing between them.
static func _seam(col: Color, sv: int) -> Image:
	var img := Image.create(PX, PX, false, Image.FORMAT_RGBA8)
	for n in 7:
		var at := Vector2(1.0 + _n(sv, n, 1) * 14.0, 1.0 + (float(n) + _n(sv, n, 2)) * 2.0)
		var r := Vector2(1.3 + _n(sv, n, 3) * 1.3, 1.1 + _n(sv, n, 4) * 0.8)
		for y in PX:
			for x in PX:
				var off := (Vector2(x + 0.5, y + 0.5) - at) / r
				if off.length() <= 1.0:
					img.set_pixel(x, y, col.lightened(0.35) if off.y < -0.35 and off.x < 0.4 else (col.darkened(0.35) if off.y > 0.35 else col))
	return img


static func _liquid(colors: Array, n: int) -> Image:
	var img := Image.create(PX, PX, false, Image.FORMAT_RGBA8)
	for y in PX:
		for x in PX:
			var w := sin(float(y) * 1.1 + float(n) * 2.4 + sin(float(x) * TAU / 16.0) * 1.6)
			img.set_pixel(x, y, rgb(colors[2 if w > 0.97 else (1 if w > 0.35 else 0)]))
	return img


# ---------------------------------------------------------------- what a cell looks like

static func ground_of(kind: String, x: int, z: int) -> String:
	var thing := Land.thing_of(kind)
	if data()["liquids"].has(thing):
		return "%s_%d" % [thing, int(Land._h(1, 9, x, z) * 2.0)]
	if GameUnderHeat.is_vent(kind):
		return "vent_" + Land.land_of(kind)
	return "ground_%s_%d" % [Land.land_of(kind), int(Land._h(1, 8, x, z) * GROUNDS)]


## The picture of what stands on a cell, "" for nothing (`spot`: what GameUnderLand's plan has there).
static func thing_on(kind: String, x: int, z: int, spot: Dictionary) -> String:
	var thing := Land.thing_of(kind)
	if thing == "":
		return ""
	var things: Dictionary = data()["things"]
	if things.has(thing):
		var all: Array = things[thing]
		return str(all[int(Land._h(1, 12, x, z) * all.size())])
	var id := str(spot.get("id", ""))
	match thing:
		"way":
			return "way_" + id
		"node":
			var look := str(Land.data()["finds"][id]["look"])
			return look + "_" + id if data()["sprites"][look].has("recolor") else look
		"mark":
			return str((Land.data()["landmarks"] if str(spot["kind"]) == "mark" else Land.data()["things"])[id]["look"])
	return ""


static func glow_of(id: String) -> Array:
	return (data()["sprites"].get(id, {}) as Dictionary).get("glow", [])


## Which part of a building a cell of one is, seen from the south: "door" or "window" in its front, "wall" for the rest of it.
static func house_part(houses: Array, x: int) -> String:
	for h in houses:
		var r: Rect2i = h
		if x >= r.position.x and x < r.end.x:
			return "door" if x == r.position.x + r.size.x / 2 else "window"
	return "wall"


## A part of a building ("wall", "door", "window", "roof") as a land builds: the dwarves' stone, or what the land's `house` names.
static func house_pic(kind: String, part: String) -> String:
	return "%s_%s" % [str(Land.land(Land.land_of(kind)).get("house", "house")), part]


# ---------------------------------------------------------------- the light

## The light of what glows and of the land itself at the corners of a block's tiles: (block + 1) x (block + 1) colours, row by row.
static func corners(sv: int, band: String, b: Vector2i) -> PackedColorArray:
	var of := "%d|%s" % [sv, band]
	if _corners_of != of or _corners.size() > 400:
		_corners_of = of
		_corners = {}
	if not _corners.has(b):
		_corners[b] = _light(sv, band, b)
	return _corners[b]


static func _light(sv: int, band: String, b: Vector2i) -> PackedColorArray:
	var n := int(Land.setting("block"))
	var w := n + 1
	var x0 := b.x * n
	var z0 := b.y * n
	var out := PackedColorArray()
	out.resize(w * w)
	var lay := Land.layout(sv, band)
	var lands: Dictionary = Land.data()["lands"]
	var share := float(setting("ambient"))
	for z in w:
		for x in w:
			var best := INF
			var next := INF
			var la := ""
			var lb := ""
			var p := Vector2(x0 + x, z0 + z)
			for c in lay["caverns"]:   # the land's own glow, one running into the next where two caverns meet
				var dd := p.distance_to(c["c"]) / float(c["r"])
				if dd < best:
					next = best
					lb = la
					best = dd
					la = str(c["land"])
				elif dd < next:
					next = dd
					lb = str(c["land"])
			var ca := _own(lands[la], share)
			var cb := _own(lands[lb], share) if lb != "" else ca
			var col := cb.lerp(ca, clampf(0.5 + (next - best) * 1.4, 0.5, 1.0))
			out[z * w + x] = Color(col.r, col.g, col.b, 1.0)
	var far := float(setting("glow_reach"))
	var liquids: Dictionary = data()["liquids"]
	var pad := ceili(far)
	for bz in range(b.y - 1, b.y + 2):
		for bx in range(b.x - 1, b.x + 2):
			var cells := Land.block_cells(sv, band, Vector2i(bx, bz))
			for k in cells:
				var kind := str(cells[k])
				if not (kind.begins_with(Land.SOLID) or kind.begins_with("uw_way")) or kind.begins_with("ub_rock"):
					continue
				var t := GameInterior._parse(k)
				if t.x < x0 - pad or t.y < z0 - pad or t.x > x0 + n + pad or t.y > z0 + n + pad:
					continue
				var g: Array
				if kind.begins_with("ub_house"):
					g = glow_of(house_pic(kind, "door")) if house_part(lay["houses"].filter(func(h): return (h as Rect2i).has_point(t) and (h as Rect2i).end.y - 1 == t.y), t.x) == "door" else []
				elif liquids.has(Land.thing_of(kind)):
					g = liquids[Land.thing_of(kind)].get("glow", [])
				else:
					g = glow_of(thing_on(kind, t.x, t.y, lay["by_at"].get(t, {})))
				if g.is_empty():
					continue
				var strong := float(g[3])
				var reach := 1.5 + (far - 1.5) * minf(1.0, strong)
				var cx := float(t.x) + 0.5
				var cz := float(t.y) + 0.5
				for z in range(maxi(0, floori(cz - reach) - z0), mini(n, ceili(cz + reach) - z0) + 1):
					for x in range(maxi(0, floori(cx - reach) - x0), mini(n, ceili(cx + reach) - x0) + 1):
						var dx := float(x0 + x) - cx
						var dz := float(z0 + z) - cz
						var fall := 1.0 - sqrt(dx * dx + dz * dz) / reach
						if fall > 0.0:
							var i := z * w + x
							var c := out[i]
							var add := fall * strong * 0.8
							out[i] = Color(maxf(c.r, minf(1.0, c.r * 0.6 + float(g[0]) * add)), maxf(c.g, minf(1.0, c.g * 0.6 + float(g[1]) * add)), maxf(c.b, minf(1.0, c.b * 0.6 + float(g[2]) * add)), 1.0)
	return out


static func _own(ld: Dictionary, share: float) -> Color:
	return rgb(ld["glow_color"]) * (float(ld["glow"]) * share) if float(ld["glow"]) > 0.0 else Color(0, 0, 0)


## The light of the ground on a tile without the lamp: the middle of its four corners.
static func glow_at(sv: int, band: String, x: int, z: int) -> Color:
	var n := int(Land.setting("block"))
	var b := Land.block_at(x, z)
	var c := corners(sv, band, b)
	var i := (z - b.y * n) * (n + 1) + x - b.x * n
	return (c[i] + c[i + 1] + c[i + n + 1] + c[i + n + 2]) * 0.25


## What a vertex of a crack's ground, or of the flame over it, has for its alpha: where in its turn the crack begins (GameUnderHeat.phase), told
## from the shade everything else has there, which is never under 0.79. The shaders (CRACKS) take it apart again.
static func crack_alpha(phase: float, flame: bool) -> float:
	return 0.4 + phase * 0.38 if flame else phase * 0.38


## The uniforms of CRACKS, for a shader of the underworld: `beat` is the sandbox's tick.
static func set_cracks(mat: ShaderMaterial, beat: float) -> void:
	var whole := GameUnderHeat.cfg("beat")
	mat.set_shader_parameter("turn", fposmod(beat / whole, 1.0))
	mat.set_shader_parameter("glow_from", 1.0 - (GameUnderHeat.cfg("glow") + GameUnderHeat.cfg("burst")) / whole)
	mat.set_shader_parameter("burst_from", 1.0 - GameUnderHeat.cfg("burst") / whole)


## The cracks of the Kindled Deep for both views' shaders. They are drawn once with the rest of the ground; how hot one is, is worked out here
## from the one number that changes (`turn`), so a burst makes nothing anew. `heat_of`: 0 dark, up to 1 as it glows, 2 as it bursts.
const CRACKS := """
uniform float turn = 0.0;
uniform float glow_from = 0.5;
uniform float burst_from = 0.8;
float heat_of(float phase) {
	float t = fract(turn + floor(phase * 8.0 + 0.5) / 8.0 + 0.0001);
	return t >= burst_from ? 2.0 : (t >= glow_from ? 0.3 + 0.7 * (t - glow_from) / (burst_from - glow_from) : 0.0);
}
bool is_crack(float a) { return a < 0.39; }
bool is_flame(float a) { return a >= 0.39 && a < 0.785; }
vec3 crack(vec3 ground, vec3 lit, bool seam, float heat) {
	if (heat > 1.5) {
		return seam ? vec3(1.0, 0.95, 0.65) : mix(lit, vec3(1.0, 0.45, 0.12), 0.55);
	}
	return seam ? mix(lit, vec3(1.0, 0.25 + 0.5 * heat, 0.08 + 0.2 * heat), max(0.12, heat)) : mix(lit, vec3(0.9, 0.3, 0.08), heat * 0.22);
}
"""


static func lamp_reach(extra: float) -> float:
	return float(Land.setting("lamp")) + extra


## How much of the lamp's light falls on a point `dist` tiles from the heir, 0 to 1.
static func lamp_at(dist: float, extra: float = 0.0) -> float:
	var r := lamp_reach(extra)
	return 1.0 - smoothstep(r * float(setting("lamp_from")), r, dist)


## The light a figure on a tile is drawn in, with the heir's lamp at `me`.
static func tint(sv: int, band: String, x: int, z: int, me: Vector2, extra: float = 0.0) -> Color:
	return lit(glow_at(sv, band, x, z), Vector2(float(x) + 0.5, float(z) + 0.5).distance_to(me), extra)


## The light `own` with the lamp's on it, as a colour to draw with (the shaders of both views work it out the same way).
static func lit(own: Color, dist: float, extra: float) -> Color:
	var l := lamp_at(dist, extra)
	var lamp := rgb(setting("lamp_color"))
	var low := 1.0 - float(Land.setting("dark"))
	var bend := float(setting("gamma")) / 2.2
	return Color(pow(clampf(maxf(own.r, low) + lamp.r * l, 0.0, 1.0), bend), pow(clampf(maxf(own.g, low) + lamp.g * l, 0.0, 1.0), bend), pow(clampf(maxf(own.b, low) + lamp.b * l, 0.0, 1.0), bend))


## What glows is seen by its own light.
static func bright(col: Color, pic: String) -> Color:
	var g := glow_of(pic)
	return col if g.is_empty() else col.lerp(Color.WHITE, 0.35 + 0.45 * minf(1.0, float(g[3])))


# ---------------------------------------------------------------- the map

## A band as the house knows it: a pixel a tile, only the blocks it has walked near. Made as they are found, and kept.
## `seen` only grows at its end, so the picture goes on where it stopped as long as what it shows is the beginning of `seen`; for anything else
## (another save of the same family) it starts anew.
static func map_image(d: GameDynasty, band: String) -> Image:
	var of := "%d|%s" % [d.seed_value, d.dynasty_name]
	var dug := GameUnderDig.list(d, band)
	var sz := Land.size(band)
	var seen: Array = d.under.get("seen", {}).get(band, [])
	var m: Dictionary = _maps.get(band, {})
	if m.is_empty() or str(m["of"]) != of or seen.slice(0, (m["done"] as Array).size()) != m["done"] or int(m["dug"]) > dug.size() or (int(m["dug"]) > 0 and int(dug[int(m["dug"]) - 1]) != int(m["dug_last"])):
		m = {"of": of, "image": Image.create(sz.x, sz.y, false, Image.FORMAT_RGBA8), "done": [], "dug": dug.size(), "dug_last": -1 if dug.is_empty() else int(dug.back())}
		_maps[band] = m
	var across := GameUnderworld._across(band)
	for n in seen.slice((m["done"] as Array).size()):
		m["done"].append(n)
		var cells := GameUnderDig.cells(d, band, Vector2i(int(n) % across, int(n) / across))
		for k in cells:
			var t := GameInterior._parse(k)
			if t.x >= 0 and t.y >= 0 and t.x < sz.x and t.y < sz.y:
				m["image"].set_pixel(t.x, t.y, map_color(str(cells[k])))
	for i in range(int(m["dug"]), dug.size()):   # what has been dug since: the tile, and the rock it laid bare
		var t := GameUnderDig._tile(band, int(dug[i]))
		for z in range(t.y - 1, t.y + 2):
			for x in range(t.x - 1, t.x + 2):
				var kind := GameUnderDig.kind_at(d, band, x, z)
				if kind != "":
					m["image"].set_pixel(x, z, map_color(kind))
		m["dug"] = i + 1
		m["dug_last"] = int(dug[i])
	return m["image"]


static func map_color(kind: String) -> Color:
	var thing := Land.thing_of(kind)
	var ld := Land.land(Land.land_of(kind))
	var liquids: Dictionary = data()["liquids"]
	if liquids.has(thing):
		return rgb(liquids[thing]["colors"][1])
	if thing == "rock":
		return rgb(ld["rock"]).lightened(0.12)
	var c := rgb(ld["ground"]).lightened(0.22)
	if float(ld["glow"]) > 0.0:
		c = c.lerp(rgb(ld["glow_color"]), 0.3)
	if GameUnderHeat.is_vent(kind):
		return c.lerp(Color(1.0, 0.5, 0.2), 0.45)
	return c if thing in ["", "way", "folk", "node", "mark"] else c.darkened(0.25)


## What the map marks in a band: [{kind: way | folk | mark, id, name, at}], only what the house has found (a way is found with its cavern).
static func map_marks(d: GameDynasty, band: String) -> Array:
	var out: Array = []
	var dat := Land.data()
	for s in Land.layout(d.seed_value, band)["spots"]:
		var kind := str(s["kind"])
		var id := str(s["id"])
		var known := GameUnderworld.found(d, "c:%s:%d" % [band, int(s["cavern"])])
		if kind == "way" and known:
			out.append({"kind": kind, "id": id, "name": str(dat["ways"][id]["name"]), "at": s["at"]})
		elif kind == "folk" and known:
			out.append({"kind": kind, "id": id, "name": str(dat["folk"][id]["name"]), "at": s["at"]})
		elif kind == "mark" and GameUnderworld.found(d, "m:" + id):
			out.append({"kind": kind, "id": id, "name": str(dat["landmarks"][id]["name"]), "at": s["at"]})
	return out


const MARK_COLORS := {"errand": Color(1.0, 1.0, 1.0), "way": Color(0.82, 0.56, 1.0), "folk": Color(1.0, 0.82, 0.36), "mark": Color(0.45, 0.8, 1.0)}


static func validate() -> Array:
	var bad: Array = []
	var dat := data()
	for k in ["settings", "liquids", "things", "sprites"]:
		if typeof(dat.get(k)) != TYPE_DICTIONARY:
			return ["art/underworld.json: %s is missing" % k]
	for id in dat["sprites"]:
		var s: Dictionary = dat["sprites"][id]
		if (s["rows"] as Array).size() != int(s["size"][1]) or (s["rows"] as Array).any(func(r): return str(r).length() != int(s["size"][0])):
			bad.append("art/underworld.json: %s is not of its size" % id)
			continue
		for r in s["rows"]:
			for ch in str(r):
				if ch != "." and not s["palette"].has(ch):
					bad.append("art/underworld.json: %s uses the colour %s it does not have" % [id, ch])
		if s.has("glow") and (s["glow"] as Array).size() != 4:
			bad.append("art/underworld.json: the glow of %s is three colours and a strength" % id)
	if not bad.is_empty():
		return bad
	var need: Array = ["vent_flame", "house_wall", "house_door", "house_window", "house_roof"]
	var world := Land.data()
	for l in world["lands"]:
		if world["lands"][l].has("house"):
			need.append_array(["wall", "door", "window", "roof"].map(func(p): return "%s_%s" % [world["lands"][l]["house"], p]))
	for w in world["ways"]:
		need.append("way_" + str(w))
	for who in world["folk"].values():
		if who.has("look"):
			need.append(str(who["look"]))
	for group in ["finds", "landmarks", "things"]:
		for id in world[group]:
			need.append(str(world[group][id]["look"]))
	for t in dat["things"]:
		need.append_array(dat["things"][t])
	for id in need:
		if not dat["sprites"].has(str(id)):
			bad.append("art/underworld.json: there is no picture %s" % id)
	for l in world["lands"]:
		var ld: Dictionary = world["lands"][l]
		var stand: Array = (ld["scatter"] as Array).map(func(s): return str(s["thing"]))
		for t in stand:
			if not dat["things"].has(t):
				bad.append("art/underworld.json: %s of the land %s is not drawn" % [t, l])
		for t in [ld.get("water", ""), (ld.get("pools", {}) as Dictionary).get("kind", "")]:
			if str(t) != "" and not dat["liquids"].has(str(t)):
				bad.append("art/underworld.json: %s of the land %s is not drawn" % [t, l])
	return bad
