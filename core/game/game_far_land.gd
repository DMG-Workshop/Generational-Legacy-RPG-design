## The land beyond the home map (stage 4 of the bigger world). The authored home map keeps its coordinates (0 to home_size) and sits in the middle
## of a world `settings.world_size` tiles on a side (so the world runs from about -63,680 to 64,320 on each axis); round it lies a moat of the legacy
## ocean tile (`settings.moat`) and then the far land, made here. Like everything in GameWorldGen it is a pure function of the seed and the
## tile: no neighbour, no list of places, nothing kept but the chunks of the surface store, so a tile is the same whatever was asked before it and
## the world is never held whole in memory. The land comes from a few smooth fields (settings.far in data/world/worldgen.json): a continent field
## cut at a level for coast and sea (forced to sea round the home map, so home stays an island, and at the rim of the world), a relief field for
## hills and mountains, a hot-spot field for volcanic ground, and temperature and moisture for the biome of the plains. The same fields give the
## base height and the roughness, so the biomes meet with no cliff between them. Rivers, lakes and fords are GameWorldGen._water, as at home;
## the nodes on the land are its biome tables. No places are made here yet (the procedural towns and dungeons are a later stage).
class_name GameFarLand
extends RefCounted

# The tags of the noise fields (each fbm uses its tag and the next ones 7 apart, one for each octave): clear of the home map's own.
const T_CONTINENT := 201
const T_RELIEF := 221
const T_HOT := 241
const T_TEMPERATURE := 261
const T_MOISTURE := 281

## What `_water` is told about the nearest anchor: none, so no tile is calmed to dry ground.
const NO_ANCHOR := {"anchor": {"radius": 0}, "dist": 1.0e18}


## The surface of a tile as GameWorldGen._surface answers it: [biome, height, body, lake depth].
static func surface(seed_value: int, x: int, z: int) -> Array:
	var f: Dictionary = GameWorldGen.setting("far")
	var fx := float(x)
	var fz := float(z)
	var sea := float(GameWorldGen.setting("sea_level"))
	var e := elevation(seed_value, fx, fz, f)
	var gate := smoothstep(float(f["land_gate_from"]), float(f["land_gate_to"]), e)
	var rug := smoothstep(float(f["rugged_from"]), float(f["rugged_to"]), GameWorldGen._fbm(seed_value, T_RELIEF, fx, fz, float(f["relief_scale"]), int(f["relief_octaves"]))) * gate
	var hot := smoothstep(float(f["hot_from"]), float(f["hot_to"]), GameWorldGen._fbm(seed_value, T_HOT, fx, fz, float(f["hot_scale"]), int(f["hot_octaves"]))) * gate
	var base := sea + 3.0
	if e < 0.0:
		base += float(f["sea_floor"]) * e
	else:
		base += float(f["coast_lift"]) * smoothstep(0.0, float(f["coast_rise"]), e)
	base += float(f["rugged_lift"]) * rug + float(f["hot_lift"]) * hot
	var amp := lerpf(float(f["flat_amp"]), float(f["rugged_amp"]), maxf(rug, hot))
	var n := GameWorldGen._fbm(seed_value, 21, fx, fz, float(GameWorldGen.setting("height_scale")), int(GameWorldGen.setting("height_octaves")))
	var h := base + (n - 0.5) * 2.0 * amp
	var wet := GameWorldGen._water(seed_value, x, z, h, NO_ANCHOR)
	h = float(wet[0])
	var body := str(wet[1])
	var final := clampi(int(round(h)), 0, int(GameWorldGen.setting("max_height")))
	if body == "" and final < int(sea):
		body = "sea"
	return [biome_of(seed_value, fx, fz, e, rug, hot, f), final, body, int(round(float(wet[2])))]


## How high the continent field stands over the sea at a point (above 0 land, below 0 sea; about -0.35 in open sea): the continent field
## cut at a level, with the sea forced in round the home map and along the rim of the world.
static func elevation(seed_value: int, fx: float, fz: float, f: Dictionary) -> float:
	var cont := GameWorldGen._fbm(seed_value, T_CONTINENT, fx, fz, float(f["continent_scale"]), int(f["continent_octaves"]))
	var e := (cont - float(f["continent_cut"])) * float(f["continent_gain"])
	var open := float(f["open_sea"])
	var home := float(GameWorldGen.home_size() - 1)
	var dx := maxf(maxf(-fx, fx - home), 0.0)
	var dz := maxf(maxf(-fz, fz - home), 0.0)
	e = lerpf(open, e, smoothstep(float(f["home_sea_from"]), float(f["home_sea_to"]), sqrt(dx * dx + dz * dz)))
	var r := GameWorldGen.bounds()
	var rim := minf(minf(fx - float(r.position.x), float(r.end.x - 1) - fx), minf(fz - float(r.position.y), float(r.end.y - 1) - fz))
	return lerpf(open, e, smoothstep(0.0, float(f["rim_sea"]), rim))


## The biome (one of the surfaces of worldgen.json's biomes) of a tile from its fields.
static func biome_of(seed_value: int, fx: float, fz: float, e: float, rug: float, hot: float, f: Dictionary) -> String:
	if hot >= float(f["volcanic_at"]):
		return "volcanic"
	if rug >= float(f["mountains_at"]):
		return "mountains"
	if rug >= float(f["hills_at"]):
		return "hills"
	if e < float(f["coast_band"]):
		return "coast"
	var t := GameWorldGen._fbm(seed_value, T_TEMPERATURE, fx, fz, float(f["climate_scale"]), int(f["climate_octaves"]))
	if t < float(f["tundra_below"]):
		return "tundra"
	var m := GameWorldGen._fbm(seed_value, T_MOISTURE, fx, fz, float(f["climate_scale"]), int(f["climate_octaves"]))
	if m >= float(f["swamp_above"]) and t >= float(f["swamp_warmer"]):
		return "swamp"
	if m >= float(f["forest_above"]):
		return "forest"
	return "plains"


static func validate(s: Dictionary) -> Array:
	var bad: Array = []
	if not s.has("far") or typeof(s["far"]) != TYPE_DICTIONARY:
		return ["worldgen.json: settings.far is missing"]
	var f: Dictionary = s["far"]
	for k in ["continent_scale", "continent_octaves", "continent_cut", "continent_gain", "open_sea", "home_sea_from", "home_sea_to", "rim_sea", "coast_rise", "coast_lift", "sea_floor",
			"climate_scale", "climate_octaves", "relief_scale", "relief_octaves", "hot_scale", "hot_octaves", "rugged_from", "rugged_to", "rugged_lift", "rugged_amp", "flat_amp",
			"hot_from", "hot_to", "hot_lift", "land_gate_from", "land_gate_to", "volcanic_at", "mountains_at", "hills_at", "coast_band", "tundra_below", "swamp_above", "swamp_warmer", "forest_above"]:
		if not f.has(k) or not (typeof(f[k]) in [TYPE_INT, TYPE_FLOAT]):
			bad.append("worldgen.json: settings.far.%s is missing or not a number" % k)
	if not bad.is_empty():
		return bad
	for k in ["continent_scale", "climate_scale", "relief_scale", "hot_scale", "coast_rise", "rim_sea"]:
		if float(f[k]) <= 0.0:
			bad.append("worldgen.json: settings.far.%s must be above 0" % k)
	for k in ["continent_octaves", "climate_octaves", "relief_octaves", "hot_octaves"]:
		if int(f[k]) < 1 or int(f[k]) > 6:
			bad.append("worldgen.json: settings.far.%s must be 1 to 6" % k)
	if float(f["continent_gain"]) <= 0.0 or float(f["open_sea"]) >= 0.0 or float(f["sea_floor"]) < 0.0 or float(f["coast_lift"]) < 0.0:
		bad.append("worldgen.json: settings.far continent_gain must be above 0, open_sea below 0, sea_floor and coast_lift 0 or more")
	if float(f["home_sea_to"]) <= float(f["home_sea_from"]) or float(f["home_sea_from"]) < 0.0:
		bad.append("worldgen.json: settings.far home_sea_to must be above home_sea_from, which is 0 or more (the home map is an island)")
	if float(f["rugged_to"]) <= float(f["rugged_from"]) or float(f["hot_to"]) <= float(f["hot_from"]) or float(f["land_gate_to"]) <= float(f["land_gate_from"]):
		bad.append("worldgen.json: settings.far rugged_to, hot_to and land_gate_to must be above their from")
	var top := float(s["sea_level"]) + 3.0 + float(f["coast_lift"]) + float(f["rugged_lift"]) + float(f["hot_lift"]) + float(f["rugged_amp"])
	var low := float(s["sea_level"]) + 3.0 - float(f["sea_floor"]) * absf(float(f["open_sea"])) - float(f["flat_amp"])
	if top > float(s["max_height"]) + 20.0 or low < -20.0:
		bad.append("worldgen.json: settings.far can make land far above max_height or far below 0")
	return bad
