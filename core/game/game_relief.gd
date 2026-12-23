## How the lie of the land shows (open-world terrain). The heights come from GameWorldGen; this turns them into what a view
## draws: a light step for a land tile (the sun in the north-west: slopes facing it are bright, slopes turned away dark, high
## ground lighter than low), deep or shallow water, and snow on the high peaks. Pure functions of the seed and the tile: no
## dice, nothing saved. Data: data/world/relief.json.
class_name GameRelief
extends RefCounted

const PATH := "res://data/world/relief.json"

static var _cache: Dictionary = {}
## What `drawn_biome` worked out ("" is the tile's own biome), by GameWorldGen.tile_key, for one seed: the minimap and the views ask for the
## same tiles again and again. Read and written on the main thread only (a worker works it out afresh); GameWorldGen lets it go with its
## indexes, when the places change (forget_drawn).
static var _drawn: Dictionary = {}
static var _drawn_seed := 0
const DRAWN_KEEP := 65536


static func data() -> Dictionary:
	if _cache.is_empty():
		_cache = GameData.load_json(PATH)
	return _cache


static func setting(key: String) -> Variant:
	return data()["settings"][key]


## The brightness step of a land tile, from -steps (darkest) to steps (brightest); 0 is the colour as it is. Water has none.
static func step_at(d: GameDynasty, x: int, z: int) -> int:
	var seed_value := d.seed_value
	var h := GameWorldGen.height_at(seed_value, x, z)
	var sea := int(GameWorldGen.setting("sea_level"))
	if h < sea:
		return 0
	return step_of(h, GameWorldGen.height_at(seed_value, x - 1, z), GameWorldGen.height_at(seed_value, x + 1, z),
		GameWorldGen.height_at(seed_value, x, z - 1), GameWorldGen.height_at(seed_value, x, z + 1))


## The step for a height and the heights of the tiles west, east, north and south of it.
static func step_of(h: int, west: int, east: int, north: int, south: int) -> int:
	var slope := float((east - west) + (south - north)) * float(setting("slope_k"))
	var span := maxf(1.0, float(setting("alt_span")))
	var up := clampf(float(h - int(GameWorldGen.setting("sea_level"))) / span, 0.0, 1.0)
	var alt := (up - float(setting("alt_mid"))) * float(setting("alt_gain"))
	var n := int(setting("steps"))
	return clampi(roundi(slope + alt), -n, n)


## How much brighter (above 1) or darker (below 1) a step makes a colour.
static func light(step: int) -> float:
	return 1.0 + float(step) * float(setting("step_gain"))


## How far under the sea level a tile's ground lies (0 on dry land).
static func depth(height: int) -> int:
	return maxi(0, int(GameWorldGen.setting("sea_level")) - height)


## What a tile looks like before anything built on it: "deep" or "water" for water, "ford" for the shallows of a river, "snow" for high mountain ground, else its
## biome. `tile` is a GameWorldGen.tile (a tile with no height is taken to be at the sea level).
static func kind(tile: Dictionary) -> String:
	var h := int(tile.get("height", int(GameWorldGen.setting("sea_level"))))
	if str(tile.get("body", "")) == "ford":
		return "ford"   # shallows across a river, walked
	if bool(tile.get("water", false)):
		if str(tile.get("body", "")) == "lake" and int(tile.get("depth", 0)) >= int(setting("lake_deep")):
			return "deep"   # the middle of a lake, whatever the sea level (a lake in the hills is not shallow for lying high)
		return "deep" if depth(h) >= int(setting("deep_depth")) else "water"
	var biome := str(tile.get("biome", "plains"))
	if h >= int(setting("snow_line")) and setting("snow_biomes").has(biome):
		return "snow"
	return biome


## The biome the ground of a tile is drawn as (look only: GameWorldGen's biome, and all that follows it, is untouched). On the home map
## the biomes meet where the nearest place changes, in long lines that are nearly straight; so near such a border a tile is drawn as the
## land a keyed, wandering step away (`ragged`: up to `reach` tiles at `scale`, with a speckle of `speckle` tiles), which breaks the line
## into tongues and outlying patches. Only the biomes of `ragged.biomes` trade places (never the sea or a beach), and a place's own ground
## is drawn as it is, the steps growing to full over `calm` tiles beyond it.
static func drawn_biome(seed_value: int, x: int, z: int, biome: String) -> String:
	if biome not in data()["ragged"]["biomes"] or not GameWorldGen.in_home(x, z):
		return biome
	if OS.get_thread_caller_id() != OS.get_main_thread_id():
		return _borrowed(seed_value, x, z, biome)
	if _drawn_seed != seed_value or _drawn.size() >= DRAWN_KEEP:
		_drawn.clear()
		_drawn_seed = seed_value
	var key := GameWorldGen.tile_key(x, z)
	var known: Variant = _drawn.get(key)
	if known == null:
		var look := _borrowed(seed_value, x, z, biome)
		known = "" if look == biome else look
		_drawn[key] = known
	return biome if known == "" else str(known)


## Lets go of what `drawn_biome` remembers (the places of the world changed).
static func forget_drawn() -> void:
	_drawn.clear()


## `drawn_biome` of an inland tile of the home map, worked out.
static func _borrowed(seed_value: int, x: int, z: int, biome: String) -> String:
	var r: Dictionary = data()["ragged"]
	var list: Array = r["biomes"]
	var near: Dictionary = GameWorldGen.nearest_anchor(float(x), float(z))
	var fade := clampf((float(near["dist"]) - float(near["anchor"]["radius"])) / float(r["calm"]), 0.0, 1.0)
	if fade <= 0.0:
		return biome
	var scale := float(r["scale"])
	var reach := float(r["reach"])
	var speckle := float(r["speckle"])
	var block := GameWorldGen._block(float(x), float(z))
	var dx := ((GameWorldGen._fbm(seed_value, 131, x, z, scale, 3) if block == null else block.fbm(seed_value, 131, x, z, scale, 3)) - 0.5) * 2.0 * reach + (GameWorldGen._lat(seed_value, 181, x, z) - 0.5) * 2.0 * speckle
	var dz := ((GameWorldGen._fbm(seed_value, 157, x, z, scale, 3) if block == null else block.fbm(seed_value, 157, x, z, scale, 3)) - 0.5) * 2.0 * reach + (GameWorldGen._lat(seed_value, 183, x, z) - 0.5) * 2.0 * speckle
	var ox := x + int(round(dx * fade))
	var oz := z + int(round(dz * fade))
	if (ox == x and oz == z) or not GameWorldGen.in_home(ox, oz):
		return biome
	var other := GameWorldGen.biome_at(seed_value, ox, oz)
	return other if other in list else biome


## `tile` (GameWorldGen.tile's, or {biome, height, water, body, depth}) as it is drawn at (x, z): the same, with `drawn_biome`'s biome on
## dry ground. `kind` of it is the ground's look.
static func drawn(seed_value: int, x: int, z: int, tile: Dictionary) -> Dictionary:
	if bool(tile.get("water", false)):
		return tile
	var biome := str(tile.get("biome", "plains"))
	var look := drawn_biome(seed_value, x, z, biome)
	if look == biome:
		return tile
	var out := tile.duplicate()
	out["biome"] = look
	return out


static func validate() -> Array:
	var bad: Array = []
	var dat: Dictionary = data()
	if not dat.has("settings"):
		return ["relief.json: settings is missing"]
	var s: Dictionary = dat["settings"]
	for k in ["steps", "step_gain", "slope_k", "alt_gain", "alt_span", "alt_mid", "deep_depth", "lake_deep", "snow_line", "snow_biomes"]:
		if not s.has(k):
			bad.append("relief.json: settings.%s is missing" % k)
	var r: Dictionary = dat.get("ragged", {})
	for k in ["biomes", "reach", "scale", "speckle", "calm"]:
		if not r.has(k):
			bad.append("relief.json: ragged.%s is missing" % k)
	if not bad.is_empty():
		return bad
	if float(r["reach"]) < 0.0 or float(r["reach"]) > 64.0 or float(r["speckle"]) < 0.0 or float(r["speckle"]) > 8.0 or float(r["scale"]) < 1.0 or float(r["calm"]) < 1.0:
		bad.append("relief.json: ragged needs a reach of 0 to 64, a speckle of 0 to 8 and a scale and calm of at least 1")
	for b in r["biomes"]:
		if not GameWorldGen.data()["biomes"].has(str(b)) or str(b) in ["ocean", "coast"]:
			bad.append("relief.json: ragged.biomes names '%s', which is no inland biome" % b)
	if int(s["steps"]) < 1 or int(s["steps"]) > 8:
		bad.append("relief.json: steps must be 1 to 8")
	if float(s["step_gain"]) <= 0.0 or float(s["step_gain"]) * float(s["steps"]) >= 1.0:
		bad.append("relief.json: step_gain must be above 0, and steps of it under 1 (or the darkest step is black)")
	if float(s["alt_span"]) <= 0.0 or float(s["alt_mid"]) < 0.0 or float(s["alt_mid"]) > 1.0:
		bad.append("relief.json: alt_span must be above 0 and alt_mid between 0 and 1")
	if int(s["deep_depth"]) < 1 or int(s["lake_deep"]) < 1:
		bad.append("relief.json: deep_depth and lake_deep must be at least 1")
	if int(s["snow_line"]) <= int(GameWorldGen.setting("sea_level")) or int(s["snow_line"]) > int(GameWorldGen.setting("max_height")):
		bad.append("relief.json: snow_line must be above the sea and no higher than the world")
	for b in s["snow_biomes"]:
		if not GameWorldGen.data()["biomes"].has(str(b)):
			bad.append("relief.json: snow_biomes names '%s', which is not a biome" % b)
	return bad
