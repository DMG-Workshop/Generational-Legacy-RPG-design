## How the houses of each land are built (rendering only; data/art/land_houses.json): thatch over timber frames on the plains, logs under
## moss in the forest, slate over field stone in the hills, and so on for every biome, with a look of its own for a home town named in
## `homes`. BuildingArt paints a building with it and World3DView its walls and roof, so the view from above and 2.5D show one house.
## A `land` is a land's id, with "+" after it for a city's (its ground floor of dressed stone, a cornice); "" is a building of no land,
## painted as it always was (BuildingArt). The patterns are painted once as swatches and laid side by side; nothing is random.
class_name LandHouseArt
extends RefCounted

const PATH := "res://data/art/land_houses.json"
const SW := 48   # a swatch's side: every pattern repeats in it
const ROOFS := ["thatch", "moss", "slate", "slab", "reed", "turf", "plank", "clay"]
const WALLS := ["timber", "logs", "cobble", "ashlar", "wattle", "sod", "clapboard", "basalt"]

static var _data: Dictionary = {}
static var _sw: Dictionary = {}
static var _lands: Dictionary = {}   # "world seed|place" -> its land


static func data() -> Dictionary:
	if _data.is_empty():
		_data = GameData.load_json(PATH)
	return _data


## The land's entry, {} for none.
static func def(land: String) -> Dictionary:
	return data()["lands"].get(land.trim_suffix("+"), {}) if land != "" else {}


static func grand(land: String) -> bool:
	return land.ends_with("+")


## The land a building is of, by the town or settlement it stands in ("" for one that stands nowhere in the world).
static func of(b: Dictionary) -> String:
	if b.has("land"):
		return str(b["land"])
	var place := str(b.get("place", ""))
	return "" if place == "" else of_place(place)


static func of_place(place: String) -> String:
	var k := "%d|%d|%s" % [GameWorldGen.world_seed(), GameFarPlaces.seed_now(), place]
	if not _lands.has(k):
		if _lands.size() > 400:
			_lands.clear()
		_lands[k] = _find(place)
	return _lands[k]


static func _find(place: String) -> String:
	var homes: Dictionary = data()["homes"]
	if homes.has(place):
		return str(homes[place]) + "+"
	var land := ""
	var city := GameTravel.is_city(place)
	if GameFarTravel.is_far_town(place):
		var p := GameFarTravel.place_of(GameFarPlaces.seed_now(), place)
		land = str(p.get("biome", ""))
		city = bool(p.get("city", false))
	else:
		var at := GameTown.middle(place)
		if at == GameWorldGen.NOWHERE:
			var own := GameTown.buildings(place)   # (a settlement of the family's)
			if own.is_empty():
				return ""
			at = Vector2i(int(own[0]["x"]), int(own[0]["z"]))
		land = GameWorldGen.biome_at(GameWorldGen.world_seed(), at.x, at.y)
	if not data()["lands"].has(land):
		return ""
	return land + ("+" if city else "")


## The colours of a building: {roof [light, dark], wall [light, dark]}. A plain house has one of its land's four; a trade's own
## (`own`) go part of the way to them.
static func palette(land: String, style: int, own: Dictionary, styled: bool) -> Dictionary:
	var l := def(land)
	var out := {}
	for part in ["roof", "wall"]:
		var list: Array = l[part + "s"]
		var theirs := _cols(list[style % list.size()] if styled else list[0])
		if not styled:
			var mine := _cols(own.get(part, list[0]))
			var t := float(data()["shops"][part])
			theirs = [mine[0].lerp(theirs[0], t), mine[1].lerp(theirs[1], t)]
		out[part] = theirs
	return out


static func color(land: String, key: String) -> Color:
	return Color.html(str(def(land)[key]))


static func pitch(land: String) -> float:
	return float(def(land).get("pitch", 1.0))


static func tall(land: String) -> float:
	return float(data()["grand"]["tall"]) if grand(land) else 1.0


## Paints a wall over `r`: the land's pattern, its foot, and in a city the dressed stone of the ground floor.
static func paint_wall(img: Image, r: Rect2i, land: String, cols: Array) -> void:
	var l := def(land)
	_lay(img, r, _swatch(str(l["wall_kind"]), cols, color(land, "beam")))
	var foot := r.end.y
	if grand(land):
		var g: Dictionary = data()["grand"]
		var ch := roundi(float(r.size.y) * float(g["course"]))
		var stone := _cols(g["stone"])
		_lay(img, Rect2i(r.position.x, foot - ch, r.size.x, ch), _swatch("ashlar", stone, stone[1]))
		_r(img, r.position.x, foot - ch - 1, r.size.x, 2, color(land, "beam") if str(l["wall_kind"]) == "timber" else stone[0].lightened(0.25))
	if bool(l.get("stilts", false)):   # open under the floor, on posts
		_r(img, r.position.x, foot - 4, r.size.x, 4, Color("#231d18"))
		_r(img, r.position.x, foot - 5, r.size.x, 1, color(land, "beam"))
		for x in range(r.position.x + 1, r.end.x, 8):
			_r(img, x, foot - 4, 2, 4, color(land, "beam").lightened(0.12))
	elif not grand(land):
		_r(img, r.position.x, foot - 2, r.size.x, 2, (cols[1] as Color).darkened(0.12))
	if bool(l.get("trim", false)) or grand(land):
		_r(img, r.position.x, r.position.y + 1, r.size.x, 1, Color.html(str(data()["grand"]["cornice"])))
	if bool(l.get("trim", false)):
		_r(img, r.position.x, r.position.y, 2, r.size.y, color(land, "beam"))
		_r(img, r.end.x - 2, r.position.y, 2, r.size.y, color(land, "beam"))


## A piece of roof `w` by `h` pixels, its eave along the top row (the 2.5D roof's way up; BuildingArt turns it over).
static func roof_image(w: int, h: int, land: String, cols: Array) -> Image:
	var l := def(land)
	var img := Image.create_empty(w, h, false, Image.FORMAT_RGBA8)
	_lay(img, Rect2i(0, 0, w, h), _swatch(str(l["roof_kind"]), cols, color(land, "beam")))
	if l.has("snow"):   # snow lies on it down to a ragged edge over the eave
		var bare := int(l["snow"])
		var snow := _cols(data()["snow"])
		for x in range(0, w, 3):
			var y: int = bare + [0, 2, 1, 3, 0, 1, 2][(x / 3) % 7]
			if y < h:
				_r(img, x, y, 3, h - y, snow[0])
				_r(img, x, y, 3, 1, snow[1])
		for y in range(bare + 8, h, 9):
			for x in range((y * 5) % 17, w, 23):
				_r(img, x, y, 6, 1, snow[1])
	return img


# ---------------------------------------------------------------- the patterns

static func _lay(img: Image, r: Rect2i, sw: Image) -> void:
	for y in range(0, r.size.y, SW):
		for x in range(0, r.size.x, SW):
			img.blit_rect(sw, Rect2i(0, 0, mini(SW, r.size.x - x), mini(SW, r.size.y - y)), r.position + Vector2i(x, y))


static func _swatch(kind: String, cols: Array, beam: Color) -> Image:
	var k := "%s|%s|%s|%s" % [kind, (cols[0] as Color).to_html(), (cols[1] as Color).to_html(), beam.to_html()]
	if not _sw.has(k):
		_sw[k] = _paint(kind, cols[0], cols[1], beam)
	return _sw[k]


## A spot's own number from 0 to n - 1, the same every time.
static func _n(x: int, y: int, n: int) -> int:
	var h := (x * 73856093) ^ (y * 19349663) ^ 0x5bd1e995
	h = ((h ^ (h >> 13)) * 1274126177) & 0x7fffffff
	return ((h ^ (h >> 16)) & 0xffff) % n


static func _paint(kind: String, a: Color, b: Color, beam: Color) -> Image:
	var img := Image.create_empty(SW, SW, false, Image.FORMAT_RGBA8)
	var mid := a.lerp(b, 0.45)
	var hi := a.lightened(0.14)
	img.fill(a)
	match kind:
		"thatch", "reed":   # straws running down the roof, in thick layers with a cut edge
			var deep := 12 if kind == "thatch" else 8
			for x in SW:
				for y in range(0, SW, 4):
					var t := _n(x, y, 7)
					if t < 3:
						_r(img, x, y + t, 1, 3, mid if t < 2 else hi)
			for y in range(deep - 1, SW, deep):
				for x in range(0, SW, 2):
					_r(img, x, y - _n(x, y, 3), 2, 2, b)
			if kind == "reed":   # tied down with withies
				for x in range(4, SW, 12):
					_r(img, x, 0, 1, SW, b.darkened(0.15))
		"moss":   # rough shingles with moss grown over them
			for y in range(0, SW, 4):
				_r(img, 0, y + 3, SW, 1, b)
				for x in range(((y / 4) % 2) * 3, SW, 6):
					_r(img, x, y, 1, 3, b)
					if _n(x, y, 3) == 0:
						_r(img, x + 1, y, 5, 3, mid)
			var green := Color("#6f9440")
			for i in 9:
				var x := _n(i, 3, SW - 8)
				var y := _n(i, 11, SW - 4)
				_r(img, x, y, 4 + _n(i, 5, 4), 2, green)
				_r(img, x + 1, y - 1 if y > 0 else 0, 3, 1, green.lightened(0.18))
				_r(img, x + 1, y + 2, 3, 1, green.darkened(0.2))
		"slate":   # small even slates, no two quite one shade
			for y in range(0, SW, 4):
				for x in range(-2 * ((y / 4) % 2), SW, 4):
					var t := _n(x + 9, y, 6)
					_r(img, x, y, 4, 4, mid if t == 0 else (hi if t == 1 else a))
					_r(img, x, y, 1, 4, b)
				_r(img, 0, y + 3, SW, 1, b)
		"slab":   # great slabs of stone
			for y in range(0, SW, 8):
				for x in range(-6 * ((y / 8) % 2), SW, 12):
					var t := _n(x + 13, y, 5)
					_r(img, x, y, 12, 8, mid if t == 0 else (hi if t == 1 else a))
					_r(img, x, y, 1, 8, b)
					_r(img, x + 1, y + 6, 11, 1, hi)
				_r(img, 0, y + 7, SW, 1, b)
		"turf", "sod":   # grass, or cut sods laid like bricks
			if kind == "sod":
				for y in range(0, SW, 6):
					for x in range(-6 * ((y / 6) % 2), SW, 12):
						if _n(x + 13, y, 3) == 0:
							_r(img, x, y, 12, 5, mid)
						_r(img, x, y, 1, 6, b)
					_r(img, 0, y + 5, SW, 1, b)
				for i in 14:
					_r(img, _n(i, 2, SW), _n(i, 9, SW - 2), 1, 2, Color("#7c8f4e"))
			else:
				for i in 110:
					var x := _n(i, 1, SW)
					var y := _n(i, 7, SW - 3)
					_r(img, x, y, 1, 3, b if i % 3 == 0 else (hi if i % 3 == 1 else mid))
		"plank":   # painted boards from ridge to eave
			for x in range(0, SW, 6):
				_r(img, x, 0, 1, SW, b)
				_r(img, x + 1, 0, 1, SW, hi)
				if _n(x, 4, 3) == 0:
					_r(img, x + 2, 0, 4, SW, a.lerp(b, 0.15))
				_r(img, x + 3, 4 + _n(x, 1, 8), 1, 1, b)
				_r(img, x + 3, 28 + _n(x, 2, 8), 1, 1, b)
		"clay":   # rows of round tiles
			for x in range(0, SW, 4):
				_r(img, x, 0, 1, SW, b)
				_r(img, x + 2, 0, 1, SW, hi)
			for y in range(5, SW, 6):
				for x in range(0, SW, 4):
					_r(img, x + 1, y, 3, 1, b.lerp(a, 0.25))
		"timber":   # plaster between dark posts and rails, a brace in every other bay
			for i in 20:
				_r(img, _n(i, 3, SW), _n(i, 8, SW), 2, 1, b.lerp(a, 0.5))
			_r(img, 0, 0, SW, 2, beam)
			_r(img, 0, 22, SW, 2, beam)
			_r(img, 0, 46, SW, 2, beam)
			for x in range(0, SW, 16):
				_r(img, x, 0, 2, SW, beam)
				_r(img, x + 2, 2, 1, SW - 2, b)
			for i in 14:
				_r(img, 2 + i, 45 - i * 3 / 2, 2, 2, beam)
		"logs":   # whole logs lying on one another
			for y in range(0, SW, 6):
				_r(img, 0, y, SW, 1, hi)
				_r(img, 0, y + 4, SW, 1, mid)
				_r(img, 0, y + 5, SW, 1, b.darkened(0.12))
				for i in 3:
					_r(img, _n(i, y, SW - 8), y + 2, 5, 1, mid)
		"cobble":   # field stones in mortar
			img.fill(b)
			for y in range(0, SW, 6):
				var x := -_n(y, 3, 4)
				while x < SW:
					var w := 5 + _n(x + 9, y, 4)
					var t := _n(x + 9, y + 1, 4)
					var c := mid if t == 0 else (hi if t == 1 else a)
					_r(img, x + 1, y, w - 2, 5, c)
					_r(img, x, y + 1, w, 3, c)
					_r(img, x + 1, y + 4, w - 2, 1, c.darkened(0.12))
					x += w + 1
		"ashlar", "basalt":   # squared blocks; basalt's are narrow and tall, with a glint
			var bw := 12 if kind == "ashlar" else 8
			var bh := 8 if kind == "ashlar" else 6
			for y in range(0, SW, bh):
				for x in range(-(bw / 2) * ((y / bh) % 2), SW, bw):
					var t := _n(x + 13, y, 5)
					_r(img, x, y, bw, bh, mid if t == 0 else (hi if t == 1 and kind == "ashlar" else a))
					_r(img, x, y, 1, bh, b)
					_r(img, x + 1, y, bw - 1, 1, hi)
				_r(img, 0, y + bh - 1, SW, 1, b)
		"wattle":   # woven rods between posts
			for y in range(0, SW, 3):
				for x in range(0, SW, 6):
					_r(img, x + (3 if (y / 3) % 2 == 0 else 0), y, 3, 2, mid)
				_r(img, 0, y + 2, SW, 1, b)
			for x in range(0, SW, 12):
				_r(img, x, 0, 2, SW, beam)
		"clapboard":   # painted boards lying over one another
			for y in range(0, SW, 4):
				_r(img, 0, y + 3, SW, 1, b)
				_r(img, 0, y, SW, 1, hi)
			for y in range(0, SW, 8):
				_r(img, 11 + _n(y, 2, 24), y, 1, 3, b)
	return img


static func _r(img: Image, x: int, y: int, w: int, h: int, c: Color) -> void:
	img.fill_rect(Rect2i(x, y, w, h).intersection(Rect2i(Vector2i.ZERO, img.get_size())), c)


static func _cols(pair: Array) -> Array:
	return [Color.html(str(pair[0])), Color.html(str(pair[1]))]


static func _pair(v: Variant) -> bool:
	return typeof(v) == TYPE_ARRAY and v.size() == 2 and Color.html_is_valid(str(v[0])) and Color.html_is_valid(str(v[1]))


static func validate() -> Array:
	var bad: Array = []
	var dat := data()
	for k in ["homes", "shops", "grand", "snow", "lands"]:
		if not dat.has(k):
			bad.append("land_houses.json: %s is missing" % k)
	if not bad.is_empty():
		return bad
	for part in ["roof", "wall"]:
		if float(dat["shops"].get(part, -1.0)) < 0.0 or float(dat["shops"].get(part, -1.0)) > 1.0:
			bad.append("land_houses.json: shops.%s is from 0 to 1" % part)
	var g: Dictionary = dat["grand"]
	if not _pair(g.get("stone")) or not Color.html_is_valid(str(g.get("cornice", ""))) or float(g.get("course", 0.0)) <= 0.0 or float(g.get("course", 0.0)) > 0.8 or float(g.get("tall", 0.0)) < 1.0 or float(g.get("tall", 0.0)) > 1.5:
		bad.append("land_houses.json: grand needs two colours of stone, a cornice, a course from 0 to 0.8 and tall from 1 to 1.5")
	if not _pair(dat["snow"]):
		bad.append("land_houses.json: snow is two colours")
	for b in GameWorldGen.data()["biomes"]:
		if not dat["lands"].has(b):
			bad.append("land_houses.json: the land '%s' has no houses" % b)
	for h in dat["homes"]:
		if not dat["lands"].has(str(dat["homes"][h])):
			bad.append("land_houses.json: homes.%s is of the unknown land '%s'" % [h, dat["homes"][h]])
		if str(GameWorld.place(str(h)).get("type", "")) != "town":
			bad.append("land_houses.json: homes.%s is no home town" % h)
	for id in dat["lands"]:
		var l: Dictionary = dat["lands"][id]
		if str(l.get("roof_kind", "")) not in ROOFS or str(l.get("wall_kind", "")) not in WALLS:
			bad.append("land_houses.json: %s has an unknown roof_kind or wall_kind" % id)
		for part in ["roofs", "walls"]:
			var list: Array = l.get(part, [])
			if list.size() != int(GameTown.setting("styles")) or not list.all(func(p): return _pair(p)):
				bad.append("land_houses.json: %s.%s is one pair of colours for each style" % [id, part])
		for k in ["beam", "shutter", "door"]:
			if not Color.html_is_valid(str(l.get(k, ""))):
				bad.append("land_houses.json: %s.%s is not a colour" % [id, k])
		if float(l.get("pitch", 0.0)) < 0.6 or float(l.get("pitch", 0.0)) > 1.6:
			bad.append("land_houses.json: %s.pitch is from 0.6 to 1.6" % id)
		if l.has("snow") and (int(l["snow"]) < 1 or int(l["snow"]) > 12):
			bad.append("land_houses.json: %s.snow is from 1 to 12 rows" % id)
	return bad
