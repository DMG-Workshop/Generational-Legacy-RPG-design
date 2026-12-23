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
## GENERATIONS: the far land a dynasty sees is the one of its `GameDynasty.far_gen` (GameWorldGen.use_far puts it in force, `_gen` here): 0 is
## `settings.far` exactly, as every save from before it has it; generation n is that with the keys of `settings.far_gens[0..n-1]` laid over it in
## turn (`settings()`). Generation 1 (CURRENT, every new game) has broader continents (a larger, finer-octaved continent field cut higher: fewer
## landmasses, wider, more sea between them) and LAND BRIDGES (`bridges`). The world is cut into square cells (`cell` tiles a side); each cell
## tries a few keyed points in shallow sea and runs a line through each along the slope of the continent field, shore to shore (`_crossing`): a
## CROSSING when the sea it crosses is at most `max_gap` tiles, both ends run on to firm land (`land_top`), there is sea either side of it (a
## channel, not the head of a bay), its middle lies in the cell (so it is the cell's own) and it keeps clear of the home map's sea and of the
## rim's. A cell keeps its first crossing unless a cell before it already has the same one (`apart`). A crossing of shallow sea (no deeper than
## `shoal`, where the land's bumps may stand dry) is a bridge; a keyed roll (`share`) makes a deeper one a bridge (a band `half_min` to
## `half_max` tiles either side of the line, wandering up to `wiggle` tiles, raised to land `land` over its sea and blended to the sea over
## `edge` tiles: a beach) or leaves it a STRAIT (sea, for sure where it is deepest: a boat or, for now, the airship). Far-apart continents have
## no crossing: open sea. Bridges are low and flat (the rugged and hot fields are gated off below land_gate_from), lifted `lift` so no hole of
## sea is left in them and kept free of lakes and rivers. A tile asks only the few cells whose crossing could reach it and judges them from the
## continent field alone, so this too is a pure function of the seed and the tile, with nothing kept but an optional per-batch memo (`bridge_at`;
## `links_in` lists the crossings of a rectangle for the tests).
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
const T_BRIDGE := 461   # (the rolls, the widths and the wander, and the cells' points: 461 to 465, and 8 apart for each try)
## The far land a new game gets (GameDynasty.far_gen): 0 is `settings.far` (saves from before), 1 adds settings.far_gens[0] (broader
## continents and land bridges).
const CURRENT := 2
const SEA_KEEP := 20000   # (how many looks of `_sea_near` a memo keeps before it lets them go)
static var _gen := 0          # the generation in force (GameWorldGen.use_far; read by workers, changed only while none runs)
static var _sets: Array = []  # the settings of each generation, built with GameWorldGen's data (`build_sets`): [0] is settings.far itself
## How far out `_reach` looks (of its most), nearest first.
const REACH_LOOKS := [0.125, 0.25, 0.5, 0.75, 1.0]
## The eight ways a beach looks for the sea.
const BEACH_WAYS := [Vector2(1, 0), Vector2(0.7071, 0.7071), Vector2(0, 1), Vector2(-0.7071, 0.7071), Vector2(-1, 0), Vector2(-0.7071, -0.7071), Vector2(0, -1), Vector2(0.7071, -0.7071)]
## The turn of each octave of the river field (radians): never a quarter turn, so no octave's lattice lies along the axes.
const RIVER_TURNS := [0.43, 1.37, 2.29, 0.91, 1.83, 2.71]

## What `_water` is told about the nearest anchor: none, so no tile is calmed to dry ground.
const NO_ANCHOR := {"anchor": {"radius": 0}, "dist": 1.0e18}


## The far land generation in force (see the class note).
static func gen_now() -> int:
	return _gen


## A saved `far_gen`, checked: a whole number from 0 to CURRENT (a newer one reads as CURRENT); none or anything else (corrupt) is 0.
static func load_gen(v: Variant) -> int:
	return GameLoad.whole(v, 0, 0, CURRENT)


## Puts a generation in force. Only GameWorldGen.use_far calls it, once no worker runs.
static func use(gen: int) -> void:
	_gen = clampi(gen, 0, CURRENT)


## The settings of the far land in force: settings.far for generation 0, else that with settings.far_gens laid over it.
static func settings() -> Dictionary:
	return settings_of(_gen)


## The settings of far land generation `gen` (whichever is in force): settings.far for 0, else that with settings.far_gens laid over it.
static func settings_of(gen: int) -> Dictionary:
	if gen <= 0:
		return GameWorldGen.setting("far")
	GameWorldGen.data()   # (which builds _sets with the data)
	return _sets[clampi(gen, 0, _sets.size() - 1)]


## Works the settings of every generation out from the data's settings (GameWorldGen.data calls it as the data loads).
static func build_sets(s: Dictionary) -> void:
	var out: Array = [s.get("far", {})]
	var gens: Variant = s.get("far_gens", [])
	if typeof(gens) == TYPE_ARRAY:
		for g in gens:
			var m: Dictionary = (out[out.size() - 1] as Dictionary).duplicate(true)
			if typeof(g) == TYPE_DICTIONARY:
				for k in g:
					if str(k) != "note":
						m[k] = g[k]
			out.append(m)
	_sets = out


## The surface of a tile as GameWorldGen._surface answers it: [biome, height, body, lake depth]. The far world's places (GameFarPlaces: a
## town's ground is flattened to its own height and kept dry, as at home) and roads (a ford where a road crosses a river) are part of it.
## `memo` (optional, a Dictionary the caller keeps for a batch of nearby tiles, see `bridge_at`) only saves work: the answer is the same. So
## does `block` (here and below), the GameLandBlock of a whole chunk being worked out: ask it only at the block's own tiles.
static func surface(seed_value: int, x: int, z: int, memo: Variant = null, block: GameLandBlock = null) -> Array:
	return _work(seed_value, x, z, true, {}, memo, block)


static func _fbm(seed_value: int, tag: int, fx: float, fz: float, scale: float, octaves: int, block: GameLandBlock) -> float:
	return GameWorldGen._fbm(seed_value, tag, fx, fz, scale, octaves) if block == null else block.fbm(seed_value, tag, int(fx), int(fz), scale, octaves)


## The same land with none of the far world's places and roads: the land the places are chosen on. A pure function of the seed and the tile
## that no list of places can change, so what is placed where never depends on what was placed before it.
static func natural(seed_value: int, x: int, z: int, memo: Variant = null) -> Array:
	return _work(seed_value, x, z, false, {}, memo)


## The height of the land at a tile before any water, a place or the sea floor under it takes it (a float): what a place's ground is levelled to.
static func ground_at(seed_value: int, x: int, z: int, memo: Variant = null) -> float:
	var f: Dictionary = settings()
	var fx := float(x)
	var fz := float(z)
	var land := _land(seed_value, fx, fz, f, memo)
	var e: float = land[0]
	var fields := _fields(seed_value, fx, fz, f, e)
	return _height(seed_value, fx, fz, f, e, float(fields[0]), float(fields[1]), float(land[1]))


## [rugged, hot]: the relief and the hot-spot fields at a point, both gated to the land.
static func _fields(seed_value: int, fx: float, fz: float, f: Dictionary, e: float, block: GameLandBlock = null) -> Array:
	var gate := smoothstep(float(f["land_gate_from"]), float(f["land_gate_to"]), e)
	var rug := smoothstep(float(f["rugged_from"]), float(f["rugged_to"]), _fbm(seed_value, T_RELIEF, fx, fz, float(f["relief_scale"]), int(f["relief_octaves"]), block)) * gate
	var hot := smoothstep(float(f["hot_from"]), float(f["hot_to"]), _fbm(seed_value, T_HOT, fx, fz, float(f["hot_scale"]), int(f["hot_octaves"]), block)) * gate
	return [rug, hot]


## Whether a tile (its continent field `e` and its height `h` before water or places) is beach: the sea bed, or low ground (under
## `beach_rise` over the sea) near the continent's edge with the sea within `beach_width` tiles, looked for along BEACH_WAYS. A low dip
## inland, with no sea near, is not.
static func _beach(seed_value: int, fx: float, fz: float, f: Dictionary, e: float, h: float, memo: Variant = null) -> bool:
	if e >= float(f["coast_band"]):
		return false
	var shore := float(GameWorldGen.setting("sea_level")) - 0.5   # (a tile is sea when its height rounds below the sea level)
	if h < shore:
		return true
	if h >= shore + float(f["beach_rise"]):
		return false
	var width := float(f["beach_width"])
	if f.has("coast"):
		return _sea_near(seed_value, fx, fz, f, width, memo)
	for r in 3:   # a third, two thirds and all of the width out, eight ways
		for way in BEACH_WAYS:
			var at: Vector2 = way * width * float(r + 1) / 3.0
			if ground_at(seed_value, int(fx + roundf(at.x)), int(fz + roundf(at.y)), memo) < shore:
				return true
	return false


## Generation 2's beach: whether the sea (the smooth lie of the land under the shore, `_dry_base`) lies within `width` tiles of a point, looked for
## as `_beach` does. The tile's own neighbours ask the same points (the looks fall on a few lattices), so each is judged once per memo batch
## (`memo`'s "sea" Dictionary, which only ever saves time: let go of when it grows past SEA_KEEP).
static func _sea_near(seed_value: int, fx: float, fz: float, f: Dictionary, width: float, memo: Variant) -> bool:
	var seen: Dictionary = {}
	if memo != null:
		var m: Dictionary = memo
		if m.has("sea"):
			seen = m["sea"]
			if seen.size() > SEA_KEEP:
				seen.clear()
		else:
			m["sea"] = seen
	var shore := float(GameWorldGen.setting("sea_level")) - 0.5
	for r in 3:   # a third, two thirds and all of the width out, eight ways
		for way in BEACH_WAYS:
			var at: Vector2 = way * width * float(r + 1) / 3.0
			var px := int(fx + roundf(at.x))
			var pz := int(fz + roundf(at.y))
			var key := GameWorldGen.tile_key(px, pz)
			var sea: Variant = seen.get(key)
			if sea == null:
				sea = _dry_base(seed_value, float(px), float(pz), f, memo) < shore
				seen[key] = sea
			if sea:
				return true
	return false


## The height of the land at a point from its lie alone (no bumps of the height noise): the continent field's `_lift` and a bridge's lift.
## Only the sea is asked of it (under the shore), and where the continent field is 0 or more the land is over the shore whatever the bumps
## (and the rugged and hot fields, which rise from `land_gate_from`, only add to it), so those are left out.
static func _dry_base(seed_value: int, fx: float, fz: float, f: Dictionary, memo: Variant) -> float:
	var land := _land(seed_value, fx, fz, f, memo)
	var e: float = land[0]
	var base := _lift(f, e, 0.0, 0.0)
	if float(land[1]) > 0.0:
		base += float(f["bridges"]["lift"]) * float(land[1])
	return base


## The lie of the land at a point: its height with none of the small bumps of the height noise (smooth over hundreds of tiles).
static func _lift(f: Dictionary, e: float, rug: float, hot: float) -> float:
	var base := float(GameWorldGen.setting("sea_level")) + 3.0
	if e < 0.0:
		base += float(f["sea_floor"]) * e
	else:
		base += float(f["coast_lift"]) * smoothstep(0.0, float(f["coast_rise"]), e)
	return base + float(f["rugged_lift"]) * rug + float(f["hot_lift"]) * hot


## `bridge` is how much of a land bridge's lift the tile has (`_land`; 0 off the bridges and in generation 0).
static func _height(seed_value: int, fx: float, fz: float, f: Dictionary, e: float, rug: float, hot: float, bridge: float = 0.0, block: GameLandBlock = null) -> float:
	var base := _lift(f, e, rug, hot)
	if bridge > 0.0:
		base += float(f["bridges"]["lift"]) * bridge
	var amp := lerpf(float(f["flat_amp"]), float(f["rugged_amp"]), maxf(rug, hot))
	if f.has("coast"):   # (generation 2: the bumps die away towards the shoreline, so the shore is the smooth contour of the lie of the land,
		var c: Dictionary = f["coast"]   # not a scatter of ponds and islets over the shallow shelves where the bumps are as tall as the sea is deep)
		var shore := float(GameWorldGen.setting("sea_level")) - 0.5
		amp *= lerpf(float(c["calm"]), 1.0, smoothstep(0.0, float(c["band"]), absf(base - shore)))
	var n := _fbm(seed_value, 21, fx, fz, float(GameWorldGen.setting("height_scale")), int(GameWorldGen.setting("height_octaves")), block)
	return base + (n - 0.5) * 2.0 * amp


## The biome of a tile from the fields alone (what `surface` says, with no place's ground in it), for choosing where a place goes.
static func biome_at(seed_value: int, x: int, z: int, memo: Variant = null) -> String:
	var f: Dictionary = settings()
	var fx := float(x)
	var fz := float(z)
	var land := _land(seed_value, fx, fz, f, memo)
	var e: float = land[0]
	var fields := _fields(seed_value, fx, fz, f, e)
	var h := _height(seed_value, fx, fz, f, e, float(fields[0]), float(fields[1]), float(land[1]))
	return biome_of(seed_value, fx, fz, e, float(fields[0]), float(fields[1]), f, h, memo)


## The kind of the ground at a tile for the world map: "water" where the continent field is below the sea, else the biome of the fields.
## Cheap (the fields only, no rivers, lakes or places): a map cell is sampled once and a window is a few thousand of them.
static func kind_at(seed_value: int, x: int, z: int, memo: Variant = null) -> String:
	var f: Dictionary = settings()
	var fx := float(x)
	var fz := float(z)
	var land := _land(seed_value, fx, fz, f, memo)
	var e: float = land[0]
	if e < 0.0:
		return "water"
	var fields := _fields(seed_value, fx, fz, f, e)
	var h := _height(seed_value, fx, fz, f, e, float(fields[0]), float(fields[1]), float(land[1]))
	return biome_of(seed_value, fx, fz, e, float(fields[0]), float(fields[1]), f, h, memo)


## The nearest far place whose ground reaches a point ({anchor, dist}), or the "no anchor" answer: a place of the far world (it has a `ground`
## height) with a radius, within twice its radius (the same reach the home map's towns have), or its own `calm` when it has one and that is
## further (GameFarPlaces gives it to a dungeon of a game with walkable far roads: the water round it comes back by degrees, where cut off at
## twice its radius its dry levelled ground ended in a bank too steep for a walker coming by its road; older games' places have none).
static func _near_place(fx: float, fz: float, block: GameLandBlock = null) -> Dictionary:
	var best := NO_ANCHOR
	for a in GameWorldGen.zones_near(fx, fz, 34.0, block):
		if not a.has("ground") or int(a["radius"]) <= 0:
			continue
		var dist := Vector2(fx - float(a["x"]), fz - float(a["z"])).length()
		if dist < maxf(float(a["radius"]) * 2.0, float(a.get("calm", 0.0))) and dist < float(best["dist"]):
			best = {"anchor": a, "dist": dist}
	return best


## Whether a tile near a far town is water (a sea, lake or river; a ford is not), the town's own levelled and calmed ground taken in but
## no other place and no road: what a worker laying the town out (GameFarPlaces, GameTownPlan) can ask before the town is one of
## GameWorldGen's places. A pure function of the seed, the tile and the town ({x, z, radius, ground}).
static func wet_by(seed_value: int, x: int, z: int, town: Dictionary, memo: Variant = null) -> bool:
	return GameWorldGen.is_water(str(_work(seed_value, x, z, false, town, memo)[2]))


static func _work(seed_value: int, x: int, z: int, places: bool, town: Dictionary = {}, memo: Variant = null, block: GameLandBlock = null) -> Array:
	var f: Dictionary = settings()
	var fx := float(x)
	var fz := float(z)
	var sea := float(GameWorldGen.setting("sea_level"))
	var land := _land(seed_value, fx, fz, f, memo, block)
	var e: float = land[0]
	var fields := _fields(seed_value, fx, fz, f, e, block)
	var rug: float = fields[0]
	var hot: float = fields[1]
	var h := _height(seed_value, fx, fz, f, e, rug, hot, float(land[1]), block)
	var biome := biome_of(seed_value, fx, fz, e, rug, hot, f, h, memo, block)
	var near := NO_ANCHOR
	if not town.is_empty():   # (one town alone, as _near_place would find it: its ground reaches twice its radius)
		var td := Vector2(fx - float(town["x"]), fz - float(town["z"])).length()
		if td < float(town["radius"]) * 2.0:
			near = {"anchor": town, "dist": td}
	if places or not town.is_empty():
		if places:
			near = _near_place(fx, fz, block)
		var a: Dictionary = near["anchor"]
		if a.has("ground"):
			var r := float(a["radius"])
			var k := clampf((float(near["dist"]) - r) / r, 0.0, 1.0)
			k = k * k * (3.0 - 2.0 * k)
			h = lerpf(float(a["ground"]), h, k)
	var wet := _water(seed_value, x, z, h, _lift(f, e, rug, hot), near, places, float(land[1]), block)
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
## A land bridge (`bridge`, how much of one the tile has) is calmed as a place's ground is: no lake or river is cut through it.
static func _water(seed_value: int, x: int, z: int, h: float, lift: float, near: Dictionary, use_roads: bool, bridge: float = 0.0, block: GameLandBlock = null) -> Array:
	var w: Dictionary = GameWorldGen.setting("water")
	var f: Dictionary = settings()
	var sea := float(GameWorldGen.setting("sea_level"))
	if h < sea:
		return [h, "", 0.0]
	var a: Dictionary = near["anchor"]
	var calm := smoothstep(float(w["clear_inner"]) + float(a["radius"]), float(w["clear_outer"]) + float(a["radius"]), float(near["dist"]))
	if bridge > 0.0:
		calm *= 1.0 - bridge
	if calm <= 0.0:
		return [h, "", 0.0]
	var fx := float(x)
	var fz := float(z)
	var out := h
	var body := ""
	var carved_lake := 0.0
	var lowland := 1.0 - smoothstep(float(w["lake_land_max"]) - 12.0, float(w["lake_land_max"]), h)
	if lowland > 0.0:
		var basin := _fbm(seed_value, 61, fx, fz, float(w["lake_scale"]), int(w["lake_octaves"]), block)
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
		var wet := smoothstep(float(w["wet_from"]), float(w["wet_to"]), _fbm(seed_value, 53, fx, fz, float(w["wet_scale"]), 2, block))
		var reach := wet * up * calm
		if reach > 0.0:
			var dist := _river_distance(seed_value, fx, fz, float(w["river_scale"]), int(w["river_octaves"]), f, block)
			var end := float(f["river_end"])
			var half := 0.0
			if reach >= end:
				half = lerpf(float(f["river_min_half"]), float(f["river_max_half"]), clampf((reach - end) / maxf(1.0 - end, 0.001), 0.0, 1.0))
			var valley := half + float(f["river_valley"]) * reach
			var depth := float(w["valley_depth"])
			if use_roads and dist < maxf(valley, half + float(w["road_ramp"])) and GameFarPlaces.clear_roads() and _road_distance(fx, fz, block) <= float(w["road_width"]):
				valley = maxf(valley, half + float(w["road_ramp"]))   # (a walkable road comes down into a valley gently: never off a narrow one's
				depth *= reach                                        # bank, nor off the edge of a place's calm, where a valley starts at once)
			if dist < valley:
				var t := 1.0 - dist / valley
				var carved := h - depth * t * t * (3.0 - 2.0 * t)
				out = minf(out, maxf(carved, minf(h, sea)))
				if body == "" and dist < half:
					body = "ford" if GameWorldGen._fbm(seed_value, 67, fx, fz, float(w["ford_scale"]), 1) >= float(w["ford_threshold"]) else "river"
	if use_roads and (body == "river" or body == "lake") and _road_distance(fx, fz, block) <= float(w["road_width"]):
		body = "ford"   # a road crosses here: shallows to wade, a causeway
	if body == "river" or body == "ford":
		out = maxf(out, sea)
	return [out, body, carved_lake if body == "lake" else 0.0]


static func _road_distance(fx: float, fz: float, block: GameLandBlock) -> float:
	return GameWorldGen.road_distance(fx, fz) if block == null else block.road_distance(GameWorldGen._road_index(), fx, fz)


## How many tiles a point lies from the middle line of the far river field: the field's distance from 0.5 over its slope (the slope taken a
## tile either way in the warped frame, so each tile is worked out alone).
static func _river_distance(seed_value: int, fx: float, fz: float, scale: float, octaves: int, f: Dictionary, block: GameLandBlock = null) -> float:
	var amp := float(f["river_warp"])
	var ws := float(f["river_warp_scale"])
	var wx := fx + (_fbm(seed_value, T_RIVER_WARP_X, fx, fz, ws, 2, block) - 0.5) * 2.0 * amp
	var wz := fz + (_fbm(seed_value, T_RIVER_WARP_Z, fx, fz, ws, 2, block) - 0.5) * 2.0 * amp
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


## How high the land stands over the sea at a point (above 0 land, below 0 sea; about -0.35 in open sea): the continent field cut at a
## level, with the sea forced in round the home map and along the rim of the world, and the land bridges of the generation raised over it.
## `f` is settings() (or a copy of it); in generation 0 this is `continent` alone.
static func elevation(seed_value: int, fx: float, fz: float, f: Dictionary, memo: Variant = null) -> float:
	return float(_land(seed_value, fx, fz, f, memo)[0])


## Whether the land at a point stands at `level` or more (elevation >= level). A bridge raises the sea to `land` and no higher, so over that
## level the continent field alone answers, and no bridge is looked for: what the far places (land_min, ring_min) ask on every spot they try.
static func land_over(seed_value: int, fx: float, fz: float, f: Dictionary, level: float) -> bool:
	if not f.has("bridges") or level > float(f["bridges"]["land"]):
		return continent(seed_value, fx, fz, f) >= level
	return elevation(seed_value, fx, fz, f) >= level


## [elevation, bridge]: the land at a point (as `elevation`) and how much of a land bridge's lift and calm it has (0 to 1: the bridge's
## strength, faded out as the land under it rises from `land` to `land_top`, so the ground it meets on a shore is the shore's own). Two
## floats in an Array, not a Vector2, whose 32-bit numbers would round the continent field: off the bridges, and in generation 0, the
## elevation is the continent field to the last bit.
static func _land(seed_value: int, fx: float, fz: float, f: Dictionary, memo: Variant = null, block: GameLandBlock = null) -> Array:
	var e := continent(seed_value, fx, fz, f, block)
	if not f.has("bridges"):
		return [e, 0.0]
	var b: Dictionary = f["bridges"]
	var top := float(b["land_top"])
	if e >= top:
		return [e, 0.0]
	var s := bridge_at(seed_value, fx, fz, f, 0.0, memo)
	if s <= 0.0:
		return [e, 0.0]
	var low := float(b["land"])
	var out := lerpf(e, low, s) if e < low else e
	return [out, s * (1.0 - smoothstep(low, top, e))]


## The continent field alone (no bridge): cut at a level, with the sea forced in round the home map and along the rim of the world.
static func continent(seed_value: int, fx: float, fz: float, f: Dictionary, block: GameLandBlock = null) -> float:
	var cont := _fbm(seed_value, T_CONTINENT, fx, fz, float(f["continent_scale"]), int(f["continent_octaves"]), block)
	var e := (cont - float(f["continent_cut"])) * float(f["continent_gain"])
	var open := float(f["open_sea"])
	var home := float(GameWorldGen.home_size() - 1)
	var dx := maxf(maxf(-fx, fx - home), 0.0)
	var dz := maxf(maxf(-fz, fz - home), 0.0)
	e = lerpf(open, e, smoothstep(float(f["home_sea_from"]), float(f["home_sea_to"]), sqrt(dx * dx + dz * dz)))
	var r := GameWorldGen.bounds()
	var rim := minf(minf(fx - float(r.position.x), float(r.end.x - 1) - fx), minf(fz - float(r.position.y), float(r.end.y - 1) - fz))
	return lerpf(open, e, smoothstep(0.0, float(f["rim_sea"]), rim))


# ---------------------------------------------------------------- land bridges and straits (generation 1 on)

## How much of a land bridge a point is on (0 to 1: 1 in the band either side of a bridge's line, falling to 0 over its `edge`); 0 with no
## bridges in the settings. Only the lattice cells whose crossing could reach the point are asked (`link`: a few dozen continent samples at
## most), and `memo` (a Dictionary kept by the caller for a batch of nearby tiles: a chunk on a worker, the main thread's own store, a map
## window) keeps what each cell's crossing is, so a chunk judges each cell once. The answer never depends on the memo. `widen` (tiles)
## widens every band: the world map draws a bridge in each cell its line passes through.
static func bridge_at(seed_value: int, fx: float, fz: float, f: Dictionary, widen: float = 0.0, memo: Variant = null) -> float:
	if not f.has("bridges"):
		return 0.0
	var b: Dictionary = f["bridges"]
	var g := float(b["cell"])
	var reach := float(b["half_max"]) + float(b["edge"]) + float(b["wiggle"]) + widen
	var room := _room(b, widen)
	var m: Dictionary = memo if memo != null else {}
	var a0 := floori((fx - room) / g)
	var a1 := floori((fx + room) / g)
	var c0 := floori((fz - room) / g)
	var c1 := floori((fz + room) / g)
	var span := Vector4i(a0, a1, c0, c1)   # (the cells to ask: the same for most of the tiles of a chunk, so their bridges are listed once)
	var near: Array
	if m.has(span):
		near = m[span]
	else:
		near = []
		for c in range(c0, c1 + 1):
			for a in range(a0, a1 + 1):
				var key := GameWorldGen.tile_key(a, c)
				var l: Dictionary
				if m.has(key):
					l = m[key]
				else:
					l = link(seed_value, f, a, c, m)
					m[key] = l
				if str(l.get("kind", "")) == "bridge":
					near.append(l)
		m[span] = near
	var s := 0.0
	for l in near:
		var p: Vector2 = l["a"]
		var q: Vector2 = l["b"]
		if fx < minf(p.x, q.x) - reach or fx > maxf(p.x, q.x) + reach or fz < minf(p.y, q.y) - reach or fz > maxf(p.y, q.y) + reach:
			continue
		var cell: Array = l["cell"]
		var off := _offset(seed_value, b, int(cell[0]), int(cell[1]), p, q, Vector2(fx, fz))
		var half := float(l["half"]) + widen
		if off < half + float(b["edge"]):
			s = maxf(s, 1.0 - smoothstep(half, half + float(b["edge"]), off))
	return s


## How far from a point a cell's crossing can reach it (tiles): it runs no further than this from its middle, which lies in its own cell.
static func _room(b: Dictionary, widen: float = 0.0) -> float:
	return float(b["max_gap"]) * 0.5 + float(b["land_run"]) + float(b["half_max"]) + float(b["edge"]) + float(b["wiggle"]) + widen


## A memo for `bridge_at` over the tiles of `rect` (and the beach's look round them) holding the crossing (`link`) of every cell they can
## ask, each taken from `from` (a memo kept longer: the main thread's) or worked out into it. GameChunkStream hands one to each chunk it puts
## on a worker, so the worker judges no cell itself; the crossings in it are never changed, only read. Main thread only (it writes `from`).
static func memo_for(seed_value: int, f: Dictionary, rect: Rect2i, from: Dictionary) -> Dictionary:
	var out := {}
	if not f.has("bridges"):
		return out
	var b: Dictionary = f["bridges"]
	var g := float(b["cell"])
	var room := _room(b) + float(f["beach_width"]) + 2.0
	for c in range(floori((float(rect.position.y) - room) / g), floori((float(rect.end.y - 1) + room) / g) + 1):
		for a in range(floori((float(rect.position.x) - room) / g), floori((float(rect.end.x - 1) + room) / g) + 1):
			var key := GameWorldGen.tile_key(a, c)
			var l: Dictionary
			if from.has(key):
				l = from[key]
			else:
				l = link(seed_value, f, a, c, from)
				from[key] = l
			out[key] = l
	return out


## A cell's `k`th point: somewhere in the middle of the cell (`spread` of a cell in from each side), by keyed numbers.
static func _point(seed_value: int, b: Dictionary, a: int, c: int, k: int) -> Vector2:
	var g := float(b["cell"])
	var lo := float(b["spread"])
	return Vector2((float(a) + lerpf(lo, 1.0 - lo, GameWorldGen._lat(seed_value, T_BRIDGE + 8 * k, a, c))) * g, (float(c) + lerpf(lo, 1.0 - lo, GameWorldGen._lat(seed_value, T_BRIDGE + 1 + 8 * k, a, c))) * g)


## How far a point lies from a crossing's wandering middle line (tiles), measured square to the line; past either end, very far.
static func _offset(seed_value: int, b: Dictionary, a: int, c: int, p: Vector2, q: Vector2, at: Vector2) -> float:
	var dir := q - p
	var length := dir.length()
	if length <= 0.0:
		return 1.0e18
	var t := (at - p).dot(dir) / (length * length)
	if t <= 0.0 or t >= 1.0:
		return 1.0e18
	var side := (dir.x * (at.y - p.y) - dir.y * (at.x - p.x)) / length
	var wave := (GameWorldGen._noise(seed_value, T_BRIDGE + 4, t * length / float(b["wiggle_scale"]) + float(a) * 97.0, float(c)) - 0.5) * 2.0
	return absf(side - wave * float(b["wiggle"]) * sin(PI * t))


## The crossing of a lattice cell (`cell` tiles a side), if it has one: {} or {kind ("bridge" or "strait"), a, b (its ends, on land of
## `land_top` or more), gap (tiles of sea crossed), at (where it was found, in the sea), mid, half (a bridge's half width), cell ([a, c])}.
## A cell's crossing (`_find`) is dropped when one of the four cells before it (the row above and the one to its left) found a crossing
## whose middle lies within `apart` tiles of its own: the same strait found twice, kept once (so a strait is never also a bridge, and no
## two bridges run side by side). A crossing of sea no deeper than `shoal` is a bridge; a deeper one a bridge by a keyed roll (`share`),
## else a strait (sea for sure where it is deepest: `deepest`, `depth`). A pure function of the seed and the cell,
## judged from the continent field alone (no bridge raises another's ends).
## `memo` (optional, as bridge_at's) keeps each cell's `_find`, which its neighbours ask again: it changes nothing but the time.
static func link(seed_value: int, f: Dictionary, a: int, c: int, memo: Variant = null) -> Dictionary:
	if not f.has("bridges"):
		return {}
	var b: Dictionary = f["bridges"]
	var l := _found(seed_value, f, b, a, c, memo)
	if l.is_empty():
		return {}
	l = l.duplicate()   # (the memo's copy stays as `_find` gave it)
	var mid: Vector2 = l["mid"]
	for o in [Vector2i(-1, -1), Vector2i(0, -1), Vector2i(1, -1), Vector2i(-1, 0)]:
		var other := _found(seed_value, f, b, a + o.x, c + o.y, memo)
		if not other.is_empty() and mid.distance_to(other["mid"]) < float(b["apart"]):
			return {}
	# How deep the sea between the shores goes (sampled every `step`): sea no deeper than `shoal` is shallow enough for the far land's bumps
	# to stand dry in it here and there (a shoal, not open water), so it is always a bridge; a deeper crossing is a bridge or a strait by
	# the keyed roll, and a strait is sea for sure where it is deepest.
	var sa: Vector2 = l["shore_a"]
	var sb: Vector2 = l["shore_b"]
	var n := maxi(2, ceili(sa.distance_to(sb) / float(b["step"])))
	var low := 0.0
	var deepest: Vector2 = l["at"]
	for i in range(1, n):
		var at := sa.lerp(sb, float(i) / float(n))
		var e := continent(seed_value, at.x, at.y, f)
		if e < low:
			low = e
			deepest = at
	l["deepest"] = deepest
	l["depth"] = -low
	l["kind"] = "bridge" if -low < float(b["shoal"]) or GameWorldGen._lat(seed_value, T_BRIDGE + 2, a, c) < float(b["share"]) else "strait"
	l["half"] = lerpf(float(b["half_min"]), float(b["half_max"]), GameWorldGen._lat(seed_value, T_BRIDGE + 3, a, c))
	l["cell"] = [a, c]
	return l


## `_find` for a cell, kept in `memo` (a Dictionary, or null for none) under the cell as a Vector2i (bridge_at keeps `link`s under an int).
static func _found(seed_value: int, f: Dictionary, b: Dictionary, a: int, c: int, memo: Variant) -> Dictionary:
	if memo == null:
		return _find(seed_value, f, b, a, c)
	var m: Dictionary = memo
	var key := Vector2i(a, c)
	if m.has(key):
		return m[key]
	var l := _find(seed_value, f, b, a, c)
	m[key] = l
	return l


## A cell's crossing before the check against its neighbours: it tries `tries` keyed points in turn (`_crossing`) and keeps the first that
## crosses a strait whose middle (halfway between its shores) lies in the cell itself, so a crossing is a cell's own and a tile only asks
## the cells within half a crossing of it.
static func _find(seed_value: int, f: Dictionary, b: Dictionary, a: int, c: int) -> Dictionary:
	var g := float(b["cell"])
	for k in int(b["tries"]):
		var l := _crossing(seed_value, f, b, _point(seed_value, b, a, c, k), Rect2(float(a) * g, float(c) * g, g, g))
		if not l.is_empty():
			return l
	return {}


## The crossing through a point, or {}: {a, b, gap, at, mid (halfway between the shores)}. The point must lie in shallow sea (under 0 and
## not under `deep`). The crossing runs both ways along the slope of the continent field there (square across a strait, from shore to
## shore): to the shore up the slope, then to the shore down it (looked for at a few distances out to `max_gap` of sea in all: an open coast
## is turned away by those few looks, `_reach`), and the middle of the two shores must lie in `own` (the cell's square; empty: anywhere);
## then on until the land reaches `land_top` (within `land_run` each way, so a sandbar is not a shore). The sea `side` of the gap either
## side of the point, square to the crossing, must be sea too: a channel between two shores, not the head of a bay. The whole crossing
## keeps well off the home map's sea (`home_sea_to`) and the rim's (`rim_sea`).
static func _crossing(seed_value: int, f: Dictionary, b: Dictionary, p: Vector2, own: Rect2 = Rect2()) -> Dictionary:
	if _to_rim(p) < float(f["rim_sea"]) or _to_home(p, p) < float(f["home_sea_from"]):
		return {}   # (the sea forced in along the rim and round the home map: never a strait)
	var e0 := continent(seed_value, p.x, p.y, f)
	if e0 >= 0.0 or e0 < float(b["deep"]):
		return {}
	var probe := float(b["step"]) * 0.5
	var dir := Vector2(continent(seed_value, p.x + probe, p.y, f) - e0, continent(seed_value, p.x, p.y + probe, f) - e0)
	if dir.length() <= 1.0e-9:
		return {}
	dir = dir.normalized()
	var max_gap := float(b["max_gap"])
	var down := _reach(seed_value, f, p, -dir, 0.0, max_gap)
	if down < 0.0:
		return {}   # (open sea down the slope: a coast, not a strait)
	var up := _reach(seed_value, f, p, dir, 0.0, max_gap - down)
	if up < 0.0:
		return {}
	var mid := p + dir * ((up - down) * 0.5)
	if own.has_area() and not own.has_point(mid):
		return {}   # (another cell's crossing)
	var land_run := float(b["land_run"])
	var top := float(b["land_top"])
	var up_in := _reach(seed_value, f, p + dir * up, dir, top, land_run)
	if up_in < 0.0:
		return {}
	var down_in := _reach(seed_value, f, p - dir * down, -dir, top, land_run)
	if down_in < 0.0:
		return {}
	var end_a := p + dir * (up + up_in)
	var end_b := p - dir * (down + down_in)
	var reach := float(b["half_max"]) + float(b["edge"]) + float(b["wiggle"])
	if minf(_to_rim(end_a), _to_rim(end_b)) < float(f["rim_sea"]) + reach or _to_home(end_a, end_b) < float(f["home_sea_to"]) + reach:
		return {}   # (it would come into the sea along the rim or round the home map, which stays an island)
	var across := Vector2(-dir.y, dir.x) * maxf(float(b["side"]) * (up + down), float(b["step"]))
	if continent(seed_value, p.x + across.x, p.y + across.y, f) >= 0.0 or continent(seed_value, p.x - across.x, p.y - across.y, f) >= 0.0:
		return {}   # land beside the crossing: a bay or an inlet, not a channel between two shores
	return {"a": end_a, "b": end_b, "gap": up + down, "at": p, "mid": mid, "shore_a": p + dir * up, "shore_b": p - dir * down}


## How far a point lies from the rim of the world (tiles).
static func _to_rim(p: Vector2) -> float:
	var r := GameWorldGen.bounds()
	return minf(minf(p.x - float(r.position.x), float(r.end.x - 1) - p.x), minf(p.y - float(r.position.y), float(r.end.y - 1) - p.y))


## How near a line from p to q comes to the home map's square (0 when it touches it). The distance from a square is convex along a line, so
## its least is found by halving: a few dozen sums.
static func _to_home(p: Vector2, q: Vector2) -> float:
	var home := float(GameWorldGen.home_size() - 1)
	var dist := func(t: float) -> float:
		var at := p.lerp(q, t)
		return Vector2(maxf(maxf(-at.x, at.x - home), 0.0), maxf(maxf(-at.y, at.y - home), 0.0)).length()
	var lo := 0.0
	var hi := 1.0
	for i in 40:   # (a ternary search: the least of a convex function)
		var m1 := lerpf(lo, hi, 1.0 / 3.0)
		var m2 := lerpf(lo, hi, 2.0 / 3.0)
		if float(dist.call(m1)) <= float(dist.call(m2)):
			hi = m2
		else:
			lo = m1
	return minf(float(dist.call((lo + hi) * 0.5)), minf(float(dist.call(0.0)), float(dist.call(1.0))))


## How far from `from` (under `level`) along `dir` the continent field reaches `level`, to within `step` tiles, or -1 when it does not
## within `most` tiles. It looks an eighth, a quarter, half, three quarters and all the way out, then halves the gap between the last look
## under the level and the first at it: a few samples, not one every step (where the line crosses the level more than once it finds one
## of the crossings in that gap).
static func _reach(seed_value: int, f: Dictionary, from: Vector2, dir: Vector2, level: float, most: float) -> float:
	var step := float(f["bridges"]["step"])
	if most < step:
		return -1.0
	var lo := 0.0
	var hi := -1.0
	for frac in REACH_LOOKS:
		var d := most * float(frac)
		var at := from + dir * d
		if continent(seed_value, at.x, at.y, f) >= level:
			hi = d
			break
		lo = d
	if hi < 0.0:
		return -1.0
	while hi - lo > step:
		var m := (lo + hi) * 0.5
		var at := from + dir * m
		if continent(seed_value, at.x, at.y, f) >= level:
			hi = m
		else:
			lo = m
	return hi


## The crossings (bridges and straits, as `link` gives them) of the lattice cells a rectangle of tiles touches, row by row.
## For the tests and anything that wants to know where the crossings are: a cell is a few dozen continent samples at most.
## `memo` (optional, as `bridge_at`'s) only saves time.
static func links_in(seed_value: int, f: Dictionary, rect: Rect2i, memo: Dictionary = {}) -> Array:
	var out: Array = []
	if not f.has("bridges"):
		return out
	var g := float(f["bridges"]["cell"])
	for c in range(floori(float(rect.position.y) / g), floori(float(rect.end.y - 1) / g) + 1):
		for a in range(floori(float(rect.position.x) / g), floori(float(rect.end.x - 1) / g) + 1):
			var l := link(seed_value, f, a, c, memo)
			if not l.is_empty():
				out.append(l)
	return out


## The biome (one of the surfaces of worldgen.json's biomes) of a tile from its fields.
## `h` is the tile's height before water or places (ground_at): the coast is a beach by the sea (`_beach`).
static func biome_of(seed_value: int, fx: float, fz: float, e: float, rug: float, hot: float, f: Dictionary, h: float, memo: Variant = null, block: GameLandBlock = null) -> String:
	if hot >= float(f["volcanic_at"]):
		return "volcanic"
	if rug >= float(f["mountains_at"]):
		return "mountains"
	if rug >= float(f["hills_at"]):
		return "hills"
	if _beach(seed_value, fx, fz, f, e, h, memo):
		return "coast"
	var t := _fbm(seed_value, T_TEMPERATURE, fx, fz, float(f["climate_scale"]), int(f["climate_octaves"]), block)
	if t < float(f["tundra_below"]):
		return "tundra"
	var m := _fbm(seed_value, T_MOISTURE, fx, fz, float(f["climate_scale"]), int(f["climate_octaves"]), block)
	if m >= float(f["swamp_above"]) and t >= float(f["swamp_warmer"]):
		return "swamp"
	if m >= float(f["forest_above"]):
		return "forest"
	return "plains"


## The keys of settings.far (each a number), and of a generation's `bridges`.
const KEYS := ["continent_scale", "continent_octaves", "continent_cut", "continent_gain", "open_sea", "home_sea_from", "home_sea_to", "rim_sea", "coast_rise", "coast_lift", "sea_floor",
		"climate_scale", "climate_octaves", "relief_scale", "relief_octaves", "hot_scale", "hot_octaves", "rugged_from", "rugged_to", "rugged_lift", "rugged_amp", "flat_amp",
		"hot_from", "hot_to", "hot_lift", "land_gate_from", "land_gate_to", "volcanic_at", "mountains_at", "hills_at", "coast_band", "tundra_below", "swamp_above", "swamp_warmer", "forest_above",
		"beach_rise", "beach_width", "river_warp", "river_warp_scale", "river_min_half", "river_max_half", "river_end", "river_valley"]
const BRIDGE_KEYS := ["cell", "spread", "tries", "apart", "deep", "step", "max_gap", "land_run", "side", "share", "half_min", "half_max", "edge", "wiggle", "wiggle_scale", "land", "land_top", "lift", "shoal"]


static func validate(s: Dictionary) -> Array:
	if not s.has("far") or typeof(s["far"]) != TYPE_DICTIONARY:
		return ["worldgen.json: settings.far is missing"]
	var bad := _check(s, s["far"], "settings.far")
	if not bad.is_empty():
		return bad
	var gens: Variant = s.get("far_gens")
	if typeof(gens) != TYPE_ARRAY or (gens as Array).size() < CURRENT:
		return ["worldgen.json: settings.far_gens must be a list with a generation for each far land generation up to %d" % CURRENT]
	var m: Dictionary = (s["far"] as Dictionary).duplicate(true)
	for gi in (gens as Array).size():
		var g: Variant = gens[gi]
		var what := "settings.far_gens[%d]" % gi
		if typeof(g) != TYPE_DICTIONARY:
			bad.append("worldgen.json: %s is not an object" % what)
			continue
		for k in g:
			if not (str(k) in KEYS) and str(k) != "bridges" and str(k) != "coast" and str(k) != "note":
				bad.append("worldgen.json: %s.%s is not a far land setting" % [what, str(k)])
			elif str(k) != "note":
				m[k] = g[k]
		bad.append_array(_check(s, m, "%s (laid over the ones before)" % what))
	return bad


## What is wrong with one generation's far settings `f` (named `what`).
static func _check(s: Dictionary, f: Dictionary, what: String) -> Array:
	var bad: Array = []
	for k in KEYS:
		if not f.has(k) or not (typeof(f[k]) in [TYPE_INT, TYPE_FLOAT]):
			bad.append("worldgen.json: %s.%s is missing or not a number" % [what, k])
	if not bad.is_empty():
		return bad
	for k in ["continent_scale", "climate_scale", "relief_scale", "hot_scale", "coast_rise", "rim_sea", "beach_rise", "beach_width", "river_warp_scale", "river_min_half"]:
		if float(f[k]) <= 0.0:
			bad.append("worldgen.json: %s.%s must be above 0" % [what, k])
	for k in ["continent_octaves", "climate_octaves", "relief_octaves", "hot_octaves"]:
		if int(f[k]) < 1 or int(f[k]) > 6:
			bad.append("worldgen.json: %s.%s must be 1 to 6" % [what, k])
	if float(f["continent_gain"]) <= 0.0 or float(f["open_sea"]) >= 0.0 or float(f["sea_floor"]) < 0.0 or float(f["coast_lift"]) < 0.0:
		bad.append("worldgen.json: %s continent_gain must be above 0, open_sea below 0, sea_floor and coast_lift 0 or more" % what)
	if float(f["river_max_half"]) < float(f["river_min_half"]) or float(f["river_warp"]) < 0.0 or float(f["river_valley"]) < 0.0 or float(f["river_end"]) <= 0.0 or float(f["river_end"]) >= 1.0:
		bad.append("worldgen.json: %s river_max_half must be river_min_half or more, river_warp and river_valley 0 or more, river_end above 0 and below 1" % what)
	if float(f["home_sea_to"]) <= float(f["home_sea_from"]) or float(f["home_sea_from"]) < 0.0:
		bad.append("worldgen.json: %s home_sea_to must be above home_sea_from, which is 0 or more (the home map is an island)" % what)
	if float(f["rugged_to"]) <= float(f["rugged_from"]) or float(f["hot_to"]) <= float(f["hot_from"]) or float(f["land_gate_to"]) <= float(f["land_gate_from"]):
		bad.append("worldgen.json: %s rugged_to, hot_to and land_gate_to must be above their from" % what)
	var top := float(s["sea_level"]) + 3.0 + float(f["coast_lift"]) + float(f["rugged_lift"]) + float(f["hot_lift"]) + float(f["rugged_amp"])
	var low := float(s["sea_level"]) + 3.0 - float(f["sea_floor"]) * absf(float(f["open_sea"])) - float(f["flat_amp"])
	if top > float(s["max_height"]) + 20.0 or low < -20.0:
		bad.append("worldgen.json: %s can make land far above max_height or far below 0" % what)
	if f.has("bridges"):
		bad.append_array(_check_bridges(f, what + ".bridges"))
	if f.has("coast"):
		bad.append_array(_check_coast(f, what + ".coast"))
	return bad


## What is wrong with a generation's `coast`: `calm` (the share of the height bumps left at the shoreline) 0 to 1, `band` (the height over which
## they return) above 0.
static func _check_coast(f: Dictionary, what: String) -> Array:
	var c: Variant = f["coast"]
	if typeof(c) != TYPE_DICTIONARY:
		return ["worldgen.json: %s is not an object" % what]
	for k in ["calm", "band"]:
		if not (c as Dictionary).has(k) or not (typeof(c[k]) in [TYPE_INT, TYPE_FLOAT]):
			return ["worldgen.json: %s.%s is missing or not a number" % [what, k]]
	if float(c["calm"]) < 0.0 or float(c["calm"]) > 1.0 or float(c["band"]) <= 0.0:
		return ["worldgen.json: %s.calm must be 0 to 1 and band above 0" % what]
	return []


## What is wrong with a generation's `bridges`: every key a number; the cell's point in its middle; the sea of a crossing at most a cell and
## sampled in steps; a bridge's land low (no rugged or hot ground on it) and under the top of its fade; a half width and an edge, so a bridge
## is a few dozen tiles wide; and a lift that keeps the flat_amp bumps of a bridge out of the sea.
static func _check_bridges(f: Dictionary, what: String) -> Array:
	var bad: Array = []
	var b: Variant = f["bridges"]
	if typeof(b) != TYPE_DICTIONARY:
		return ["worldgen.json: %s is not an object" % what]
	for k in BRIDGE_KEYS:
		if not (b as Dictionary).has(k) or not (typeof(b[k]) in [TYPE_INT, TYPE_FLOAT]):
			bad.append("worldgen.json: %s.%s is missing or not a number" % [what, k])
	if not bad.is_empty():
		return bad
	if float(b["cell"]) < 500.0 or float(b["spread"]) < 0.0 or float(b["spread"]) > 0.45 or int(b["tries"]) < 1 or int(b["tries"]) > 16:
		bad.append("worldgen.json: %s.cell must be 500 tiles or more, spread 0 to 0.45 (of a cell) and tries 1 to 16" % what)
	if float(b["deep"]) >= 0.0 or float(b["step"]) < 8.0 or float(b["step"]) > float(b["max_gap"]) or float(b["max_gap"]) > 2.0 * float(b["cell"]) or float(b["land_run"]) < float(b["step"]):
		bad.append("worldgen.json: %s deep must be below 0, step from 8 tiles to max_gap, max_gap no more than two cells, land_run a step or more" % what)
	if float(b["apart"]) < 0.0 or float(b["apart"]) > float(b["cell"]):
		bad.append("worldgen.json: %s.apart must be 0 to a cell (two crossings that near are one: the cells next to each other are asked)" % what)
	if float(b["side"]) <= 0.0 or float(b["side"]) > 2.0 or float(b["share"]) < 0.0 or float(b["share"]) > 1.0:
		bad.append("worldgen.json: %s side must be above 0 and at most 2 (of the gap), share 0 to 1" % what)
	if float(b["half_min"]) < 2.0 or float(b["half_max"]) < float(b["half_min"]) or float(b["half_max"]) > 60.0 or float(b["edge"]) < 1.0 or float(b["wiggle"]) < 0.0 or float(b["wiggle_scale"]) <= 0.0:
		bad.append("worldgen.json: %s half_min must be 2 or more, half_max from half_min to 60, edge 1 or more, wiggle 0 or more, wiggle_scale above 0" % what)
	if float(b["land"]) <= 0.0 or float(b["land"]) > float(f["land_gate_from"]) or float(b["land_top"]) <= float(b["land"]):
		bad.append("worldgen.json: %s.land must be above 0 and no more than land_gate_from (a bridge is low and flat), land_top above land" % what)
	if float(b["lift"]) < 0.0 or float(b["lift"]) + float(f["coast_lift"]) * smoothstep(0.0, float(f["coast_rise"]), float(b["land"])) + 2.5 < float(f["flat_amp"]):
		bad.append("worldgen.json: %s.lift must be 0 or more and keep a bridge's bumps (flat_amp) over the sea" % what)
	if float(b["shoal"]) <= 0.0 or float(b["shoal"]) * float(f["sea_floor"]) < 3.0 + float(f["flat_amp"]) or -float(b["shoal"]) <= float(b["deep"]):
		bad.append("worldgen.json: %s.shoal must be deep enough that no bump of the far land (flat_amp) stands dry over it (shoal x sea_floor at least 3 + flat_amp), and above deep" % what)
	return bad
