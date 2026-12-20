## The land beyond the home map (stage 4 of the bigger world). The authored home map keeps its coordinates (0 to home_size) and sits in the middle
## of a world `settings.world_size` tiles on a side (so the world runs from about -63,680 to 64,320 on each axis); round it lies a moat of the legacy
## ocean tile (`settings.moat`) and then the far land, made here. Like everything in GameWorldGen it is a pure function of the seed and the
## tile: no neighbour, no list of places, nothing kept but the chunks of the surface store, so a tile is the same whatever was asked before it and
## the world is never held whole in memory. The land comes from a few smooth fields (settings.far in data/world/worldgen.json): a continent field
## cut at a level for coast and sea (forced to sea round the home map, so home stays an island, and at the rim of the world), a relief field for
## hills and mountains, a hot-spot field for volcanic ground, and temperature and moisture for the biome of the plains. The same fields give the
## base height and the roughness, so the biomes meet with no cliff between them. The coast is a beach along the shore: low ground a few tiles
## from the sea, judged by the height and its slope, not by the continent field (whose slope is so slight that a band of it is hundreds of tiles
## wide). Lakes and fords are made as at home (GameWorldGen._water); rivers here (`_water`) are measured in tiles from the middle line of a
## warped, turned river field, so they meander, keep a width of a tile or more and end where the ground gets too high or too dry instead of
## breaking into one-tile ponds (the home map keeps its own rivers, straight runs and all: its land is locked). The nodes on the land are its
## biome tables. The places of the far world (GameFarPlaces, stage 7) are runtime places of GameWorldGen: `surface` levels a town's ground to its own height.
class_name GameFarLand
extends RefCounted

# The tags of the noise fields (each fbm uses its tag and the next ones 7 apart, one for each octave): clear of the home map's own.
const T_CONTINENT := 201
const T_RELIEF := 221
const T_HOT := 241
const T_TEMPERATURE := 261
const T_MOISTURE := 281
const T_RIVER := 401
const T_RIVER_WARP_X := 421
const T_RIVER_WARP_Z := 441
## The eight ways a beach looks for the sea.
const BEACH_WAYS := [Vector2(1, 0), Vector2(0.7071, 0.7071), Vector2(0, 1), Vector2(-0.7071, 0.7071), Vector2(-1, 0), Vector2(-0.7071, -0.7071), Vector2(0, -1), Vector2(0.7071, -0.7071)]
## The turn of each octave of the river field (radians): never a quarter turn, so no octave's lattice lies along the axes.
const RIVER_TURNS := [0.43, 1.37, 2.29, 0.91, 1.83, 2.71]

## What `_water` is told about the nearest anchor: none, so no tile is calmed to dry ground.
const NO_ANCHOR := {"anchor": {"radius": 0}, "dist": 1.0e18}


## The surface of a tile as GameWorldGen._surface answers it: [biome, height, body, lake depth]. The far world's places (GameFarPlaces: a
## town's ground is flattened to its own height and kept dry, as at home) and roads (a ford where a road crosses a river) are part of it.
static func surface(seed_value: int, x: int, z: int) -> Array:
	return _work(seed_value, x, z, true)


## The same land with none of the far world's places and roads: the land the places are chosen on. A pure function of the seed and the tile
## that no list of places can change, so what is placed where never depends on what was placed before it.
static func natural(seed_value: int, x: int, z: int) -> Array:
	return _work(seed_value, x, z, false)


## The height of the land at a tile before any water, a place or the sea floor under it takes it (a float): what a place's ground is levelled to.
static func ground_at(seed_value: int, x: int, z: int) -> float:
	var f: Dictionary = GameWorldGen.setting("far")
	var fx := float(x)
	var fz := float(z)
	var e := elevation(seed_value, fx, fz, f)
	var fields := _fields(seed_value, fx, fz, f, e)
	return _height(seed_value, fx, fz, f, e, float(fields[0]), float(fields[1]))


## [rugged, hot]: the relief and the hot-spot fields at a point, both gated to the land.
static func _fields(seed_value: int, fx: float, fz: float, f: Dictionary, e: float) -> Array:
	var gate := smoothstep(float(f["land_gate_from"]), float(f["land_gate_to"]), e)
	var rug := smoothstep(float(f["rugged_from"]), float(f["rugged_to"]), GameWorldGen._fbm(seed_value, T_RELIEF, fx, fz, float(f["relief_scale"]), int(f["relief_octaves"]))) * gate
	var hot := smoothstep(float(f["hot_from"]), float(f["hot_to"]), GameWorldGen._fbm(seed_value, T_HOT, fx, fz, float(f["hot_scale"]), int(f["hot_octaves"]))) * gate
	return [rug, hot]


## Whether a tile (its continent field `e` and its height `h` before water or places) is beach: the sea bed, or low ground (under
## `beach_rise` over the sea) near the continent's edge with the sea within `beach_width` tiles, looked for along BEACH_WAYS. A low dip
## inland, with no sea near, is not.
static func _beach(seed_value: int, fx: float, fz: float, f: Dictionary, e: float, h: float) -> bool:
	if e >= float(f["coast_band"]):
		return false
	var shore := float(GameWorldGen.setting("sea_level")) - 0.5   # (a tile is sea when its height rounds below the sea level)
	if h < shore:
		return true
	if h >= shore + float(f["beach_rise"]):
		return false
	var width := float(f["beach_width"])
	for r in 3:   # a third, two thirds and all of the width out, eight ways
		for way in BEACH_WAYS:
			var at: Vector2 = way * width * float(r + 1) / 3.0
			if ground_at(seed_value, int(fx + roundf(at.x)), int(fz + roundf(at.y))) < shore:
				return true
	return false


## The lie of the land at a point: its height with none of the small bumps of the height noise (smooth over hundreds of tiles).
static func _lift(f: Dictionary, e: float, rug: float, hot: float) -> float:
	var base := float(GameWorldGen.setting("sea_level")) + 3.0
	if e < 0.0:
		base += float(f["sea_floor"]) * e
	else:
		base += float(f["coast_lift"]) * smoothstep(0.0, float(f["coast_rise"]), e)
	return base + float(f["rugged_lift"]) * rug + float(f["hot_lift"]) * hot


static func _height(seed_value: int, fx: float, fz: float, f: Dictionary, e: float, rug: float, hot: float) -> float:
	var base := _lift(f, e, rug, hot)
	var amp := lerpf(float(f["flat_amp"]), float(f["rugged_amp"]), maxf(rug, hot))
	var n := GameWorldGen._fbm(seed_value, 21, fx, fz, float(GameWorldGen.setting("height_scale")), int(GameWorldGen.setting("height_octaves")))
	return base + (n - 0.5) * 2.0 * amp


## The biome of a tile from the fields alone (what `surface` says, with no place's ground in it), for choosing where a place goes.
static func biome_at(seed_value: int, x: int, z: int) -> String:
	var f: Dictionary = GameWorldGen.setting("far")
	var fx := float(x)
	var fz := float(z)
	var e := elevation(seed_value, fx, fz, f)
	var fields := _fields(seed_value, fx, fz, f, e)
	var h := _height(seed_value, fx, fz, f, e, float(fields[0]), float(fields[1]))
	return biome_of(seed_value, fx, fz, e, float(fields[0]), float(fields[1]), f, h)


## The kind of the ground at a tile for the world map: "water" where the continent field is below the sea, else the biome of the fields.
## Cheap (the fields only, no rivers, lakes or places): a map cell is sampled once and a window is a few thousand of them.
static func kind_at(seed_value: int, x: int, z: int) -> String:
	var f: Dictionary = GameWorldGen.setting("far")
	var fx := float(x)
	var fz := float(z)
	var e := elevation(seed_value, fx, fz, f)
	if e < 0.0:
		return "water"
	var fields := _fields(seed_value, fx, fz, f, e)
	var h := _height(seed_value, fx, fz, f, e, float(fields[0]), float(fields[1]))
	return biome_of(seed_value, fx, fz, e, float(fields[0]), float(fields[1]), f, h)


## The nearest far place whose ground reaches a point ({anchor, dist}), or the "no anchor" answer: a place of the far world (it has a `ground`
## height) with a radius, within twice its radius (the same reach the home map's towns have), or its own `calm` when it has one and that is
## further (GameFarPlaces gives it to a dungeon of a game with walkable far roads: the water round it comes back by degrees, where cut off at
## twice its radius its dry levelled ground ended in a bank too steep for a walker coming by its road; older games' places have none).
static func _near_place(fx: float, fz: float) -> Dictionary:
	var best := NO_ANCHOR
	for a in GameWorldGen.zones_near(fx, fz, 34.0):
		if not a.has("ground") or int(a["radius"]) <= 0:
			continue
		var dist := Vector2(fx - float(a["x"]), fz - float(a["z"])).length()
		if dist < maxf(float(a["radius"]) * 2.0, float(a.get("calm", 0.0))) and dist < float(best["dist"]):
			best = {"anchor": a, "dist": dist}
	return best


## Whether a tile near a far town is water (a sea, lake or river; a ford is not), the town's own levelled and calmed ground taken in but
## no other place and no road: what a worker laying the town out (GameFarPlaces, GameTownPlan) can ask before the town is one of
## GameWorldGen's places. A pure function of the seed, the tile and the town ({x, z, radius, ground}).
static func wet_by(seed_value: int, x: int, z: int, town: Dictionary) -> bool:
	return GameWorldGen.is_water(str(_work(seed_value, x, z, false, town)[2]))


static func _work(seed_value: int, x: int, z: int, places: bool, town: Dictionary = {}) -> Array:
	var f: Dictionary = GameWorldGen.setting("far")
	var fx := float(x)
	var fz := float(z)
	var sea := float(GameWorldGen.setting("sea_level"))
	var e := elevation(seed_value, fx, fz, f)
	var fields := _fields(seed_value, fx, fz, f, e)
	var rug: float = fields[0]
	var hot: float = fields[1]
	var h := _height(seed_value, fx, fz, f, e, rug, hot)
	var biome := biome_of(seed_value, fx, fz, e, rug, hot, f, h)
	var near := NO_ANCHOR
	if not town.is_empty():   # (one town alone, as _near_place would find it: its ground reaches twice its radius)
		var td := Vector2(fx - float(town["x"]), fz - float(town["z"])).length()
		if td < float(town["radius"]) * 2.0:
			near = {"anchor": town, "dist": td}
	if places or not town.is_empty():
		if places:
			near = _near_place(fx, fz)
		var a: Dictionary = near["anchor"]
		if a.has("ground"):
			var r := float(a["radius"])
			var k := clampf((float(near["dist"]) - r) / r, 0.0, 1.0)
			k = k * k * (3.0 - 2.0 * k)
			h = lerpf(float(a["ground"]), h, k)
	var wet := _water(seed_value, x, z, h, _lift(f, e, rug, hot), near, places)
	h = float(wet[0])
	var body := str(wet[1])
	var final := clampi(int(round(h)), 0, int(GameWorldGen.setting("max_height")))
	if body == "" and final < int(sea):
		body = "sea"
	return [biome, final, body, int(round(float(wet[2])))]


## Lakes, rivers and fords on far land of height `h` (before any water): [height, body, lake depth]. GameWorldGen._water with its rivers
## made over: the lakes, the fords, the causeways where a road crosses and the calm round a place are the same, with the same settings.water.
## On a road of a game whose far roads are walkable (GameFarPlaces.clear_roads) a valley is `road_ramp` tiles wider than its river at
## least (settings.water) and only as deep as its reach (no deeper where the river is thin, none where a place's calm ends it), so the
## road goes down to the ford, or through a dry valley's narrow ditch, on a slope a walker can climb.
## Rivers thin out up the heights by `lift`, the lie of the land (`_lift`), not by the bumpy height, so a river ends where the land rises
## and not on and off over every bump of a hillside.
## A river follows the middle line (0.5) of a river field whose point is pushed about by two slow fields and each octave of which is turned
## (RIVER_TURNS), so it bends and never lies along an axis; how near a tile is to that line is counted in tiles (the field's distance from
## 0.5 over its slope), so the river is `river_min_half` to `river_max_half` tiles either side of it as its reach (wet ground, low enough,
## away from a place) grows, and where the reach falls under `river_end` there is no river at all, only its valley running out.
static func _water(seed_value: int, x: int, z: int, h: float, lift: float, near: Dictionary, use_roads: bool) -> Array:
	var w: Dictionary = GameWorldGen.setting("water")
	var f: Dictionary = GameWorldGen.setting("far")
	var sea := float(GameWorldGen.setting("sea_level"))
	if h < sea:
		return [h, "", 0.0]
	var a: Dictionary = near["anchor"]
	var calm := smoothstep(float(w["clear_inner"]) + float(a["radius"]), float(w["clear_outer"]) + float(a["radius"]), float(near["dist"]))
	if calm <= 0.0:
		return [h, "", 0.0]
	var fx := float(x)
	var fz := float(z)
	var out := h
	var body := ""
	var carved_lake := 0.0
	var lowland := 1.0 - smoothstep(float(w["lake_land_max"]) - 12.0, float(w["lake_land_max"]), h)
	if lowland > 0.0:
		var basin := GameWorldGen._fbm(seed_value, 61, fx, fz, float(w["lake_scale"]), int(w["lake_octaves"]))
		var depth := smoothstep(float(w["lake_threshold"]), float(w["lake_threshold"]) + float(w["lake_band"]), basin) * lowland * calm
		if depth > 0.0:
			out -= float(w["lake_depth"]) * depth
			carved_lake = float(w["lake_depth"]) * depth
			if depth >= float(w["lake_water_at"]):
				body = "lake"
	if body != "lake":
		out = maxf(out, sea)
	var up := 1.0 - smoothstep(float(w["river_fade_from"]), float(w["river_fade_to"]), lift)
	if up > 0.0:
		var wet := smoothstep(float(w["wet_from"]), float(w["wet_to"]), GameWorldGen._fbm(seed_value, 53, fx, fz, float(w["wet_scale"]), 2))
		var reach := wet * up * calm
		if reach > 0.0:
			var dist := _river_distance(seed_value, fx, fz, float(w["river_scale"]), int(w["river_octaves"]), f)
			var end := float(f["river_end"])
			var half := 0.0
			if reach >= end:
				half = lerpf(float(f["river_min_half"]), float(f["river_max_half"]), clampf((reach - end) / maxf(1.0 - end, 0.001), 0.0, 1.0))
			var valley := half + float(f["river_valley"]) * reach
			var depth := float(w["valley_depth"])
			if use_roads and dist < maxf(valley, half + float(w["road_ramp"])) and GameFarPlaces.clear_roads() and GameWorldGen.road_distance(fx, fz) <= float(w["road_width"]):
				valley = maxf(valley, half + float(w["road_ramp"]))   # (a walkable road comes down into a valley gently: never off a narrow one's
				depth *= reach                                        # bank, nor off the edge of a place's calm, where a valley starts at once)
			if dist < valley:
				var t := 1.0 - dist / valley
				var carved := h - depth * t * t * (3.0 - 2.0 * t)
				out = minf(out, maxf(carved, minf(h, sea)))
				if body == "" and dist < half:
					body = "ford" if GameWorldGen._fbm(seed_value, 67, fx, fz, float(w["ford_scale"]), 1) >= float(w["ford_threshold"]) else "river"
	if use_roads and (body == "river" or body == "lake") and GameWorldGen.road_distance(fx, fz) <= float(w["road_width"]):
		body = "ford"   # a road crosses here: shallows to wade, a causeway
	if body == "river" or body == "ford":
		out = maxf(out, sea)
	return [out, body, carved_lake if body == "lake" else 0.0]


## How many tiles a point lies from the middle line of the far river field: the field's distance from 0.5 over its slope (the slope taken a
## tile either way in the warped frame, so each tile is worked out alone).
static func _river_distance(seed_value: int, fx: float, fz: float, scale: float, octaves: int, f: Dictionary) -> float:
	var amp := float(f["river_warp"])
	var ws := float(f["river_warp_scale"])
	var wx := fx + (GameWorldGen._fbm(seed_value, T_RIVER_WARP_X, fx, fz, ws, 2) - 0.5) * 2.0 * amp
	var wz := fz + (GameWorldGen._fbm(seed_value, T_RIVER_WARP_Z, fx, fz, ws, 2) - 0.5) * 2.0 * amp
	var u := _river_field(seed_value, wx, wz, scale, octaves)
	var gx := _river_field(seed_value, wx + 1.0, wz, scale, octaves) - _river_field(seed_value, wx - 1.0, wz, scale, octaves)
	var gz := _river_field(seed_value, wx, wz + 1.0, scale, octaves) - _river_field(seed_value, wx, wz - 1.0, scale, octaves)
	var slope := maxf(Vector2(gx, gz).length() * 0.5, 1.0e-7)
	return absf(u - 0.5) / slope


## The far river field at a (warped) point: fractal noise from 0 to 1 like GameWorldGen._fbm, each octave turned by its RIVER_TURNS.
static func _river_field(seed_value: int, x: float, z: float, scale: float, octaves: int) -> float:
	var total := 0.0
	var norm := 0.0
	var amp := 1.0
	var freq := 1.0 / scale
	for i in octaves:
		var r := float(RIVER_TURNS[i % RIVER_TURNS.size()])
		var c := cos(r)
		var s := sin(r)
		total += amp * GameWorldGen._noise(seed_value, T_RIVER + i * 7, (x * c - z * s) * freq, (x * s + z * c) * freq)
		norm += amp
		amp *= 0.5
		freq *= 2.0
	return total / norm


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
## `h` is the tile's height before water or places (ground_at): the coast is a beach by the sea (`_beach`).
static func biome_of(seed_value: int, fx: float, fz: float, e: float, rug: float, hot: float, f: Dictionary, h: float) -> String:
	if hot >= float(f["volcanic_at"]):
		return "volcanic"
	if rug >= float(f["mountains_at"]):
		return "mountains"
	if rug >= float(f["hills_at"]):
		return "hills"
	if _beach(seed_value, fx, fz, f, e, h):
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
			"hot_from", "hot_to", "hot_lift", "land_gate_from", "land_gate_to", "volcanic_at", "mountains_at", "hills_at", "coast_band", "tundra_below", "swamp_above", "swamp_warmer", "forest_above",
			"beach_rise", "beach_width", "river_warp", "river_warp_scale", "river_min_half", "river_max_half", "river_end", "river_valley"]:
		if not f.has(k) or not (typeof(f[k]) in [TYPE_INT, TYPE_FLOAT]):
			bad.append("worldgen.json: settings.far.%s is missing or not a number" % k)
	if not bad.is_empty():
		return bad
	for k in ["continent_scale", "climate_scale", "relief_scale", "hot_scale", "coast_rise", "rim_sea", "beach_rise", "beach_width", "river_warp_scale", "river_min_half"]:
		if float(f[k]) <= 0.0:
			bad.append("worldgen.json: settings.far.%s must be above 0" % k)
	for k in ["continent_octaves", "climate_octaves", "relief_octaves", "hot_octaves"]:
		if int(f[k]) < 1 or int(f[k]) > 6:
			bad.append("worldgen.json: settings.far.%s must be 1 to 6" % k)
	if float(f["continent_gain"]) <= 0.0 or float(f["open_sea"]) >= 0.0 or float(f["sea_floor"]) < 0.0 or float(f["coast_lift"]) < 0.0:
		bad.append("worldgen.json: settings.far continent_gain must be above 0, open_sea below 0, sea_floor and coast_lift 0 or more")
	if float(f["river_max_half"]) < float(f["river_min_half"]) or float(f["river_warp"]) < 0.0 or float(f["river_valley"]) < 0.0 or float(f["river_end"]) <= 0.0 or float(f["river_end"]) >= 1.0:
		bad.append("worldgen.json: settings.far river_max_half must be river_min_half or more, river_warp and river_valley 0 or more, river_end above 0 and below 1")
	if float(f["home_sea_to"]) <= float(f["home_sea_from"]) or float(f["home_sea_from"]) < 0.0:
		bad.append("worldgen.json: settings.far home_sea_to must be above home_sea_from, which is 0 or more (the home map is an island)")
	if float(f["rugged_to"]) <= float(f["rugged_from"]) or float(f["hot_to"]) <= float(f["hot_from"]) or float(f["land_gate_to"]) <= float(f["land_gate_from"]):
		bad.append("worldgen.json: settings.far rugged_to, hot_to and land_gate_to must be above their from")
	var top := float(s["sea_level"]) + 3.0 + float(f["coast_lift"]) + float(f["rugged_lift"]) + float(f["hot_lift"]) + float(f["rugged_amp"])
	var low := float(s["sea_level"]) + 3.0 - float(f["sea_floor"]) * absf(float(f["open_sea"])) - float(f["flat_amp"])
	if top > float(s["max_height"]) + 20.0 or low < -20.0:
		bad.append("worldgen.json: settings.far can make land far above max_height or far below 0")
	return bad
