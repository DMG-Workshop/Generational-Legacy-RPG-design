## The sun's shadows and the seasons' colours of the open world (data/art/seasons.json, checked by tools/check_data.gd). Looks only: nothing
## here touches the game's state or draws a die. `cast(look)` is where a shadow falls and how dark it is, from GameDay.look: both views, the
## tiles, the buildings and the figures ask it, so all shadows agree. `follow(season)` sets the season; the painters of the shared
## pictures (GroundArt, World3DArt) read `season` as they paint, and each gives in `season_jobs` the jobs (a kind, a tree) that paint its
## pictures over (asked for, never kept: a callable of theirs held to the end of the program brought it down as it closed). `tick` does a little of them a frame, so a season comes in over some frames and none is long; `finish` does all at once.
class_name SeasonLook
extends RefCounted

const PATH := "res://data/art/seasons.json"
const TICK_US := 2500

static var _cache: Dictionary = {}
static var season := ""       # "" as spring: the pictures as their data says
static var rev := 0           # goes up with each change of season
static var _jobs: Array = []


static func data() -> Dictionary:
	if _cache.is_empty():
		_cache = GameData.load_json(PATH)
	return _cache


static func setting(key: String) -> Variant:
	return data()["cast"][key]


# ---------------------------------------------------------------- the season's pictures

static func follow(id: String) -> void:
	var now := id if data()["ground"].has(id) else ""
	if now == season:
		return
	season = now
	rev += 1
	_jobs.clear()
	_jobs.append_array(GroundArt.season_jobs())
	_jobs.append_array(load("res://ui/play/world3d_art.gd").season_jobs())


static func settled() -> bool:
	return _jobs.is_empty()


static func tick() -> void:
	var until := Time.get_ticks_usec() + TICK_US
	while not _jobs.is_empty():
		(_jobs.pop_front() as Callable).call()
		if Time.get_ticks_usec() >= until:
			return


static func finish() -> void:
	while not _jobs.is_empty():
		(_jobs.pop_front() as Callable).call()


static func _rgb(v: Array) -> Color:
	return Color(float(v[0]), float(v[1]), float(v[2]))


## A colour drawn toward another, keeping how light it was beside `base`.
static func _toward(c: Color, to: Color, base: Color, amount: float) -> Color:
	var k := clampf(c.get_luminance() / maxf(0.05, base.get_luminance()), 0.5, 1.5)
	var out := c.lerp(Color(minf(1.0, to.r * k), minf(1.0, to.g * k), minf(1.0, to.b * k)), amount)
	out.a = c.a
	return out


## A ground kind's colour in the season.
static func ground_color(kind: String, base: Color) -> Color:
	var g: Dictionary = data()["ground"].get(season, {}).get(kind, {})
	return base if g.is_empty() else _toward(base, _rgb(g["to"]), base, float(g["amount"]))


## Paints the season over a ground tile already painted at (ox, oy).
static func over_ground(img: Image, ox: int, oy: int, size: int, kind: String, base: Color, seed_value: int) -> void:
	var g: Dictionary = data()["ground"].get(season, {}).get(kind, {})
	if g.is_empty():
		return
	var to := _rgb(g["to"])
	var amount := float(g["amount"])
	var share := 0
	var fleck := Color.WHITE
	if g.has("fleck"):
		share = int(float(g["fleck"][0]) * 1000.0)
		fleck = _rgb(g["fleck"][1])
	for y in size:
		for x in size:
			if share > 0 and (hash(Vector3i(x, y, seed_value)) & 0xffff) % 1000 < share:
				img.set_pixel(ox + x, oy + y, fleck)
			else:
				img.set_pixel(ox + x, oy + y, _toward(img.get_pixel(ox + x, oy + y), to, base, amount))


## Whether a tree sheds its leaves.
static func sheds(id: String) -> bool:
	return data()["leaves"]["autumn"].has(id)


## A tree's look of world3d.json as it stands in the season: other leaves in autumn, bare in winter, an evergreen under snow.
static func tree(id: String, look: Dictionary) -> Dictionary:
	var l: Dictionary = data()["leaves"]
	if season == "winter" and sheds(id):
		var bare := look.duplicate()
		bare["shape"] = "winter"
		bare["snow"] = l["snow"]
		bare["dark"] = [float(look["trunk"][0]) * 0.65, float(look["trunk"][1]) * 0.65, float(look["trunk"][2]) * 0.65]
		return bare
	if season == "winter" and id in l["snowy"]:
		var white := look.duplicate()
		white["snow"] = l["snow"]
		white["light"] = l["snow"]
		return white
	if season == "autumn" and sheds(id):
		var out := look.duplicate()
		var base := _rgb(look["leaf"])
		for k in ["leaf", "dark", "light"]:
			var c := _toward(_rgb(look[k]), _rgb(l["autumn"][id]), base, 0.9)
			out[k] = [c.r, c.g, c.b]
		return out
	return look


## A tree's glyph of the view from above in the season: the leaves of its palette turned.
static func glyph(id: String, g: Dictionary) -> Dictionary:
	var l: Dictionary = data()["leaves"]
	var to: Array = []
	if season == "autumn" and sheds(id):
		to = l["autumn"][id]
	elif season == "winter" and sheds(id):
		to = l["winter"]
	elif season == "winter" and id in l["snowy"]:
		to = l["snow"]
	if to.is_empty():
		return g
	var pal := {}
	for ch in g["palette"]:
		var v: Array = g["palette"][ch]
		var c := _rgb(v)
		if (c.g > c.r * 1.02 and c.g > c.b * 1.02) or (id == "maple_tree" and c.r > 0.45):
			c = _toward(c, _rgb(to), Color(0.25, 0.45, 0.22), 0.55 if id in l["snowy"] else 0.9)
		pal[ch] = [c.r, c.g, c.b] + ([v[3]] if v.size() > 3 else [])
	return {"rows": g["rows"], "palette": pal}


## The glyphs that change with a season.
static func glyphs() -> Array:
	return (data()["leaves"]["autumn"] as Dictionary).keys() + data()["leaves"]["snowy"]


# ---------------------------------------------------------------- the sun

## Where shadows fall now: Vector3(x, z, how dark 0 to 1), x and z in tiles on the ground for each tile of height (east and south above 0).
static func cast(look: Dictionary) -> Vector3:
	var c: Dictionary = data()["cast"]
	var moon: Dictionary = c["moon"]
	var hour := float(look.get("hour", 12.0))
	var sun := clampf(float(look.get("sun", 1.0)), 0.0, 1.0)
	var from := float(c["from"])
	var day := (hour - from) / (float(c["to"]) - from)
	if day > 0.0 and day < 1.0:
		var dark := smoothstep(0.35, 0.8, sun) * lerpf(0.45, 1.0, clampf(float(look.get("light", 1.0)) / maxf(0.01, sun), 0.0, 1.0))
		return Vector3((day * 2.0 - 1.0) * float(c["longest"]), float(c["fall"]), dark)
	return Vector3(float(moon["dir"][0]), float(moon["dir"][1]), float(moon["alpha"]) * smoothstep(0.35, 0.0, sun))


## The same held for a while (`steps` a day), for the shadow tiles, which are painted.
static func cast_step(look: Dictionary) -> Vector3:
	var steps := float(setting("steps"))
	var at := look.duplicate()
	at["hour"] = (floorf(float(look.get("hour", 12.0)) / 24.0 * steps) + 0.5) / steps * 24.0
	var v := cast(at)
	return Vector3(snappedf(v.x, 0.01), snappedf(v.y, 0.01), snappedf(v.z, 0.05))


## The outline on the ground of a box's shadow: `box` (any unit) swept along `by` (the same unit).
static func swept(box: Rect2, by: Vector2) -> PackedVector2Array:
	var sx := 1.0 if by.x >= 0.0 else -1.0
	var sz := 1.0 if by.y >= 0.0 else -1.0
	var m := box.get_center()
	var h := box.size * 0.5
	var side1 := m + Vector2(sx * h.x, -sz * h.y)
	var side2 := m + Vector2(-sx * h.x, sz * h.y)
	return PackedVector2Array([m + Vector2(-sx * h.x, -sz * h.y), side1, side1 + by, m + Vector2(sx * h.x, sz * h.y) + by, side2 + by, side2])


static func validate() -> Array:
	var bad: Array = []
	var d := data()
	for k in ["cast", "ground", "leaves"]:
		if not d.has(k):
			return ["seasons.json: %s is missing" % k]
	var c: Dictionary = d["cast"]
	for k in ["from", "to", "longest", "fall", "steps", "building_tall", "figure_tall"]:
		if not GameLoad.is_num(c.get(k)) or float(c[k]) <= 0.0:
			bad.append("seasons.json: cast.%s must be above 0" % k)
	for k in ["moon", "tall", "threed"]:
		if typeof(c.get(k)) != TYPE_DICTIONARY:
			bad.append("seasons.json: cast.%s is missing" % k)
	if not bad.is_empty():
		return bad
	if float(c["from"]) >= float(c["to"]) or float(c["to"]) > 24.0:
		bad.append("seasons.json: the sun must be up from an hour to a later one")
	if (c["moon"].get("dir", []) as Array).size() != 2 or float(c["moon"].get("alpha", -1)) < 0.0 or float(c["moon"]["alpha"]) > 1.0:
		bad.append("seasons.json: cast.moon needs dir [x, z] and an alpha of 0 to 1")
	for s in GroundArt.light_data()["shadow"]["shapes"]:
		if float(c["tall"].get(s, 0)) <= 0.0:
			bad.append("seasons.json: cast.tall needs the shadow shape '%s'" % s)
	for k in ["alpha", "building_share"]:
		if float(c["threed"].get(k, 0)) <= 0.0 or float(c["threed"][k]) > 1.0:
			bad.append("seasons.json: cast.threed.%s must be above 0 up to 1" % k)
	if not _is_color(c["threed"].get("color")):
		bad.append("seasons.json: cast.threed.color is no color")
	var ids: Array = GameData.world["seasons"].map(func(s): return str(s["id"]))
	for s in d["ground"]:
		if s not in ids:
			bad.append("seasons.json: '%s' is no season" % s)
		for kind in d["ground"][s]:
			var g: Dictionary = d["ground"][s][kind]
			if not GroundArt.has_kind(kind) or GroundArt.is_water(kind):
				bad.append("seasons.json: %s: '%s' is no land of ground.json" % [s, kind])
			if not _is_color(g.get("to")) or float(g.get("amount", 0)) <= 0.0 or float(g["amount"]) > 1.0:
				bad.append("seasons.json: %s.%s needs a color `to` and an amount above 0 up to 1" % [s, kind])
			if g.has("fleck") and (typeof(g["fleck"]) != TYPE_ARRAY or g["fleck"].size() != 2 or float(g["fleck"][0]) <= 0.0 or float(g["fleck"][0]) > 0.5 or not _is_color(g["fleck"][1])):
				bad.append("seasons.json: %s.%s: fleck is [a share up to 0.5, a color]" % [s, kind])
	var l: Dictionary = d["leaves"]
	var all := TileView.all_glyphs()
	for id in l.get("autumn", {}).keys() + l.get("snowy", []):
		if not all.has(str(id)):
			bad.append("seasons.json: leaves: '%s' is no glyph" % id)
	for v in l.get("autumn", {}).values() + [l.get("winter"), l.get("snow")]:
		if not _is_color(v):
			bad.append("seasons.json: leaves: %s is no color" % str(v))
	return bad


static func _is_color(v: Variant) -> bool:
	return typeof(v) == TYPE_ARRAY and v.size() == 3 and v.all(func(x): return GameLoad.is_num(x) and float(x) >= 0.0 and float(x) <= 1.0)
