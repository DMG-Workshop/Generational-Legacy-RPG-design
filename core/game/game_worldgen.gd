## World generation from the dynasty's seed (roadmap item 46). The sandbox world is a grid of tiles laid over the authored
## map in data/world/world.json: each of its places is an anchor, a fixed point the generator never moves or contradicts, so
## the text game's map and the sandbox agree. Between the anchors the land is the same for the same seed: the biome at a
## tile comes from its nearest anchors (the border wobbles with a noise warp that fades to nothing at an anchor), the height
## blends the nearest biomes' heights with fractal noise, and the sea takes what falls below the sea level and the edge of
## the world. Towns and dungeons are flat and clear of nodes around the anchor. Nodes (trees, plants, bones, ore outcrops)
## are placed tile by tile from the biome's table and a clumping noise; an outcrop shows only where the mining ground
## (GameMine) has ore close under the surface. Every value is a pure function of the seed and the tile: no dice of the
## dynasty's are drawn, nothing is saved, and the autopilot never asks. Data: data/world/worldgen.json.
class_name GameWorldGen
extends RefCounted

const PATH := "res://data/world/worldgen.json"
const MINE_SITE := "world"

static var _cache: Dictionary = {}
static var _anchors: Array = []
static var _roads: Array = []
static var _zones: Array = []
static var _zone_idx: GameSpatial = null     # the spatial indexes (GameSpatial), built when first asked and let go whenever the places change
static var _blend_idx: GameSpatial = null
static var _anchor_idx: GameSpatial = null
static var _road_idx: GameSpatialLines = null
static var _anchor_ids: Dictionary = {}      # place id -> anchor, and tile_key of its tile -> anchor id (the last one there)
static var _anchor_at: Dictionary = {}
static var _extra_places: Array = []         # runtime places (add_runtime_places): never saved, gone with the session
static var _extra_blend: Array = []          # (bool each) whether the place also ranks in the blend of the land
static var _extra_roads: Array = []
static var _extra_radius := 0                # the largest radius a runtime place had since the last clear (for `place_footprint`)
static var _batch := 0                       # nested `begin_places_change` calls open now
static var _batch_rects: Array = []          # what the open change does: the tiles whose surface it can change (Rect2i each)
static var _batch_all := false               # or the whole surface
static var _batch_views: Array = []          # the tiles where what is drawn can change (the land log, `land_changes_since`)
static var _places_rev := 0                  # how often the runtime places and roads changed (`places_rev`)
static var _land_rev := 0                    # bumped by every change of the places (`land_rev`)
static var _land_log: Array = []             # [rev, Rect2i] of the last LAND_LOG changes
const LAND_LOG := 64
static var _surf: Dictionary = {}   # chunk key (tile_key of the chunk's coordinates) -> SurfaceChunk, the least recently used let go (see _surface)
static var _surf_seed := -1
static var _surf_tick := 0
static var _surf_last_key := 0
static var _surf_last: SurfaceChunk = null
static var _names: Array = []           # biome and body names, interned: a stored tile holds their index
static var _name_of: Dictionary = {}
const SURF_SHIFT := 4                   # a surface chunk is 16 x 16 tiles (its own size, not the view's `chunk` setting)
const SURF_SIDE := 16
const SURF_FILLED := 1 << 62            # set in a stored tile: the slot holds one (an empty slot is 0)
const SURF_OFFSET := 32768              # height and depth are stored as 16-bit numbers plus this
static var _link_memo: Dictionary = {}  # the far land's crossings (GameFarLand.link) judged by the main thread's `_surface`, for the seed and generation below; never read by a worker
static var _link_memo_seed := -1
static var _link_memo_gen := -1
const LINK_MEMO_KEEP := 8192
## The world generation a new game gets (GameDynasty.world_gen): 0 is the authored home map (old saves), 1 the home map made from the seed
## (GameHomeLand: places, coast, rivers and lakes laid out per seed), 2 the same land as 1 with nothing standing on the roads
## (GameRoads.home_way), 3 the towns set well apart (GameHomeLand's `towns_apart`), with open land between them for their farms.
const WORLD_GEN := 3
static var _gen := 0                    # the world generation in force (use_world): what anchors(), roads() and the land answer for
static var _gen_seed := 0               # and the seed it is in force for (generation 1 lays the places out by it)


## One chunk of the surface store: the tiles asked for so far, each packed in one 64-bit number
## (filled flag | biome index | body index | height | depth), 2 KB however many are filled.
class SurfaceChunk extends RefCounted:
	var tiles := PackedInt64Array()
	var stamp := 0
	var left := GameWorldGen.SURF_SIDE * GameWorldGen.SURF_SIDE   # the slots still empty
	var cx := 0   # the chunk's own coordinates (tile >> SURF_SHIFT), for forgetting the far ones
	var cz := 0

	func _init() -> void:
		tiles.resize(GameWorldGen.SURF_SIDE * GameWorldGen.SURF_SIDE)


static func data() -> Dictionary:
	if _cache.is_empty():
		_cache = GameData.load_json(PATH)
		GameFarmland.data()   # (read with this: a worker laying the far towns' farms only reads it)
		GameFarLand.build_sets(_cache.get("settings", {}))   # (the far land's settings of each generation, with the data: a worker only reads them)
		_anchors = []
		_roads = []
		_zones = []
		_invalidate_index()
		GameHomeLand.forget_all()
	return _cache


## Puts a world in force: the seed and the world generation (0 the authored home map, as every save before generation 1 has; 1 the home map
## laid out from the seed, GameHomeLand). Everything that follows the places (anchors, roads, the kept land, the towns, walls, spaces, gates,
## landmarks and the rest of what is worked out from where the places are) is let go when it changes, to be worked out again for the new one.
## GameDynasty.new_game and from_dict call it; `sync` does for a dynasty.
static func use_world(seed_value: int, gen: int) -> void:
	gen = clampi(gen, 0, WORLD_GEN)
	if gen == _gen and (gen == 0 or seed_value == _gen_seed):
		_gen_seed = seed_value
		return
	GameChunkStream.drain()   # (no worker may read the places or the land while they change)
	if _gen >= 1:
		GameHomeLand.stash(_gen_seed)
	_gen = gen
	_gen_seed = seed_value
	_anchors = []
	_roads = []
	_zones = []
	_invalidate_index()
	clear_surface()
	_surf_seed = -1
	GameHomeLand.forget()
	if gen >= 1:
		GameHomeLand.restore(seed_value)
	_places_moved()
	_land_rev += 1   # (a view draws everything it holds again: the whole land can have changed)
	_land_log.append([_land_rev, _everywhere()])
	while _land_log.size() > LAND_LOG:
		_land_log.pop_front()


## Puts the world of a dynasty in force (its seed, its `world_gen` and its `far_gen`).
static func sync(d: GameDynasty) -> void:
	if d != null:
		use_world(d.seed_value, d.world_gen)
		var land := GameFarLand.gen_now()
		use_far(d.far_gen)
		GameFarLife.use(d.seed_value, land != GameFarLand.gen_now())


## Puts a far land generation in force (GameFarLand; GameDynasty.far_gen: 0 the far land of every save from before it, 1 broader continents
## and land bridges). The home map and its moat do not change; the far land kept, the far world's places (GameFarPlaces notices the change and
## starts again) and the map windows are let go. Nothing runs on a worker meanwhile: the stream and the far blocks are waited for first.
static func use_far(gen: int) -> void:
	gen = clampi(gen, 0, GameFarLand.CURRENT)
	if gen == GameFarLand.gen_now():
		return
	GameChunkStream.drain()
	GameFarPlaces.wait_prefetch()
	GameFarLand.use(gen)
	GameFarPlaces.reset()   # (the far places stood on the other land: they are taken out, and made again on the new one when asked)
	clear_surface()
	GameMapWindow.forget()
	GameFarTravel.forget_spots()
	_land_rev += 1   # (a view draws everything it holds again)
	_land_log.append([_land_rev, _everywhere()])
	while _land_log.size() > LAND_LOG:
		_land_log.pop_front()


## The world generation in force (see use_world).
static func world_gen() -> int:
	return _gen


## The seed of the world in force (see use_world; what it was last set to when the authored map is in force).
static func world_seed() -> int:
	return _gen_seed


## Calls f(seed) for each seed with the authored home map in force, then puts back the world that was in force: for the data checks that
## look at the land on a few seeds. The data is written for the authored map, where the places are the same on every seed; on a map laid out
## from the seed they move, and tests/test_game_home_land_seeds.gd runs the same checks over many seeds.
static func on_authored(seeds: Array, f: Callable) -> void:
	var was := [_gen_seed, _gen]
	for sd in seeds:
		use_world(int(sd), 0)
		f.call(int(sd))
	use_world(int(was[0]), int(was[1]))


## Where a tile the data names on the authored home map (a realm's gate, the underworld's shaft) lies in the world in force: the tile itself
## on the authored map; on a seeded one that spot turned as the places are and moved to good dry ground near it (GameHomeLand.home_point).
static func home_point(x: int, z: int) -> Vector2i:
	if _gen < 1:
		return Vector2i(x, z)
	return GameHomeLand.home_point(_gen_seed, x, z)


## Lets go of everything other systems worked out from where the places are or from the land (the world in force changed), never the data
## they read (a test may have changed it): the towns' buildings, the walls, the spaces and their doors, the dungeons' entrances, the roads'
## lines and posts, the landmarks, the wilds' rings, the trips of the towns (their stalls are keyed on the world), the trial sites, the glowcaps, the rumours, the cave mouths
## and the map windows. (The waygates key theirs on the seed and the world generation; the far land beyond the moat does not change with it.)
static func _places_moved() -> void:
	GameTown._all = []
	GameTown._index = {}
	GameWalls.reset()
	GameSpaces._spaces = {}
	GameSpaces._order = []
	GameSpaces._doors_built = false
	GameDungeonArt._solid = {}
	GameRoads._links = []
	GameRoads._lane_memo = {}
	GameRoads._posts = []
	GameRoads._post_at = {}
	GameRoads._posts_seed = -1
	GameWildsSites._seed = -1
	GameWildsSites.clear_cells()
	GameWilds._rings = {}
	GameWilds._areas = []
	GameVillagers._trips = {}
	GameVillagers._ahead = {}
	GameVillagers._households = {}
	GameFestivalWalk.reset()
	GameWorldMap._tiles = {}
	GameNightLife._glow_seed = -1
	GameNightLife._stalls = {}
	GameTalk._rumours = {}
	GameDelve.reset()
	GameMapWindow.forget()
	GameTownPlan.reset()   # (a town plan reads the roads that leave its town)


static func setting(key: String) -> Variant:
	return data()["settings"][key]


## "No tile": the one value every "none" tile of the game is (a goal with no tile, no pin, no gate, no spot found). Test with
## `is_nowhere`, never with `x < 0`: the world has negative coordinates (it reaches west and north of the home map), so
## the value is the corner of the 32-bit tile grid, off the world.
const NOWHERE := Vector2i(-2147483648, -2147483648)


static func is_nowhere(t: Vector2i) -> bool:
	return t == NOWHERE


## How many tiles wide and deep the authored home map is (map_size times scale: 640). It is the square the world map, the trials,
## the camera of the "world" bounds and the margins of the placed things are about; the world itself is `bounds()`.
static func home_size() -> int:
	return int(setting("map_size")) * int(setting("scale"))


## The rectangle of tiles the home map covers.
static func home_bounds() -> Rect2i:
	return Rect2i(0, 0, home_size(), home_size())


## The rectangle of tiles that exist at all: a square of `settings.world_size` tiles round the home map (which keeps its coordinates, so the
## world reaches into negative ones). Outside it is the ocean tile.
static func bounds() -> Rect2i:
	var n := int(setting("world_size"))
	var h := home_size()
	var lo := -((n - h) / 2)
	return Rect2i(lo, lo, n, n)


## Whether a tile exists (can be stood on, saved, looked at): the test for loaders, walks and spawns.
static func in_world(x: int, z: int) -> bool:
	var r := bounds()   # (compared as 64-bit ints: a Vector2i would wrap a huge corrupt coordinate into the world)
	return x >= r.position.x and z >= r.position.y and x < r.end.x and z < r.end.y


## Whether a tile is in the moat: inside the home map's surroundings (`settings.moat` tiles wide) but off the home map itself. Always the
## legacy ocean tile, so the home map is an island with exactly the edge it always had.
static func in_moat(x: int, z: int) -> bool:
	var n := home_size()
	var m := int(setting("moat"))
	return x >= -m and z >= -m and x < n + m and z < n + m and not (x >= 0 and z >= 0 and x < n and z < n)


## Whether a tile is open sea that no land is worked out for: the moat, or off the world.
static func is_open_sea(x: int, z: int) -> bool:
	var n := home_size()
	if x >= 0 and z >= 0 and x < n and z < n:
		return false   # (the home map: neither the moat nor off the world)
	return in_moat(x, z) or not in_world(x, z)


## Whether a tile is on the home map, `margin` tiles in from its edge.
static func in_home(x: int, z: int, margin: int = 0) -> bool:
	var n := home_size()
	return x >= margin and z >= margin and x < n - margin and z < n - margin


## One integer for a tile, the same for no other tile (a Dictionary key), for any coordinate that fits 32 bits, negative too.
static func tile_key(x: int, z: int) -> int:
	return ((x & 0xFFFFFFFF) << 32) | (z & 0xFFFFFFFF)


## The anchors: one for each authored place, at its map position (x and y times the scale, to the middle of its square).
static func anchors() -> Array:
	GameData.load_all()
	if _anchors.is_empty():
		_invalidate_index()
		var scale := int(setting("scale"))
		var laid := GameHomeLand.place_positions(_gen_seed) if _gen >= 1 else {}
		for l in GameData.world["locations"]:
			var surface := "plains"
			for b in l.get("biomes", []):
				var mapped := str(data()["surface_of"].get(str(b), ""))
				if mapped != "":
					surface = mapped
					break
			var at := Vector2(float(int(l["x"]) * scale + scale / 2), float(int(l["y"]) * scale + scale / 2))
			if laid.has(str(l["id"])):
				at = laid[str(l["id"])]
			_anchors.append({"id": str(l["id"]), "type": str(l["type"]), "name": str(l["name"]), "biome": surface,
				"x": at.x, "z": at.y,
				"radius": int(setting("anchor_radius").get(str(l["type"]), 0))})
	return _anchors


static func anchor(place_id: String) -> Dictionary:
	_ensure_ids()
	return _anchor_ids.get(place_id, {})


static func _ensure_ids() -> void:
	var list := anchors()   # (first: a rebuilt list lets the indexes go)
	if _anchor_ids.is_empty():
		_anchor_at = {}
		for i in range(list.size() - 1, -1, -1):   # (the first of an id wins)
			_anchor_ids[str(list[i]["id"])] = list[i]
		for a in list:   # (the last of a tile wins)
			_anchor_at[tile_key(int(a["x"]), int(a["z"]))] = str(a["id"])


## The plots: flat, dry, clear ground beside a place that is no place itself (`settings.plots`): the family's own to build on
## (GameBuild.base), since a town's ground is taken by its buildings. Each is {id, type "plot", name, place (the town it is
## beside), biome (that town's), x, z, radius}, treated as an anchor's ground by the land (flat, no water, no nodes).
static func plots() -> Array:
	anchors()
	if _zones.is_empty() or _zones.size() == _anchors.size():
		_zones = _anchors.duplicate()
		var laid := GameHomeLand.place_positions(_gen_seed) if _gen >= 1 else {}
		for p in setting("plots"):
			var near := anchor(str(p["near"]))
			if near.is_empty():
				continue
			var at := Vector2(float(near["x"]) + float(p["dx"]), float(near["z"]) + float(p["dz"]))
			if laid.has(str(p["id"])):
				at = laid[str(p["id"])]
			_zones.append({"id": str(p["id"]), "type": "plot", "name": "%s's homestead" % near["name"], "place": str(near["id"]), "biome": str(near["biome"]),
				"x": at.x, "z": at.y, "radius": int(p["radius"])})
		if _gen >= GameFarmland.GEN:   # the farms that feed the towns: ground of the same sort
			for id in laid:
				var q := GameFarmland.parse(str(id))
				if not q.is_empty():
					var town := anchor(str(q["town"]))
					_zones.append(GameFarmland.zone(str(id), str(town["name"]), str(town["biome"]), laid[id]))
	return _zones.slice(_anchors.size()).filter(func(z): return str(z["type"]) == "plot")


## The plot beside a place, or {}.
static func plot(place_id: String) -> Dictionary:
	for p in plots():
		if str(p["place"]) == place_id:
			return p
	return {}


## Every piece of ground the land treats as an anchor's: the places, the plots and the home towns' farms (GameFarmland).
static func zones() -> Array:
	plots()
	return _zones


## The roads of the text game as straight lines between their two anchors: [ax, az, bx, bz] each, once for each pair (a road
## listed from both ends is one). Water that a road crosses is shallow there (see `_water`), so no river or lake can cut one
## place off from the rest.
static func roads() -> Array:
	GameData.load_all()
	if _roads.is_empty():
		var seen := {}
		for l in GameData.world["locations"]:
			for link in l.get("links", []):
				var a := str(l["id"])
				var b := str(link["to"])
				var key := a + ">" + b if a < b else b + ">" + a
				if seen.has(key):
					continue
				seen[key] = true
				var pa := anchor(a)
				var pb := anchor(b)
				if not pa.is_empty() and not pb.is_empty():
					_roads.append([float(pa["x"]), float(pa["z"]), float(pb["x"]), float(pb["z"])])
	return _roads


## How far a point is from the nearest road (a very large number with no roads): the roads near the point only (GameSpatialLines).
static func road_distance(x: float, z: float) -> float:
	var b := _block(x, z)
	return b.road_distance(_road_index(), x, z) if b != null else _road_index().nearest_distance(x, z)


## Whether a road comes within `r` tiles of a point.
static func road_within(x: float, z: float, r: float) -> bool:
	var b := _block(x, z)
	if b == null:
		return _road_index().nearest_distance(x, z) <= r
	return b.road_least(_road_index()) <= r and b.road_distance(_road_index(), x, z) <= r


## The numbers (their place in `roads()`, then the runtime roads) of the roads that can lie within `r` tiles of a point: every one that
## does, and possibly a few more, ascending.
static func road_segments_near(x: float, z: float, r: float) -> PackedInt32Array:
	return _road_index().near(x, z, r)


# ---------------------------------------------------------------- the spatial indexes

## The grid of the indexes: how many tiles a bucket is on a side (settings.index_cell).
static func index_cell() -> float:
	return float(setting("index_cell"))


static func _invalidate_index() -> void:
	if _batch == 0:
		GameChunkStream.drain()   # (no worker may read an index while it is let go; inside a change of the places they are already held)
	_zone_idx = null
	_blend_idx = null
	_anchor_idx = null
	_road_idx = null
	if OS.get_thread_caller_id() == OS.get_main_thread_id():
		GameRelief.forget_drawn()
		forget_blocks()
	_anchor_ids = {}
	_anchor_at = {}


## Every piece of ground the land treats as an anchor's, in the order of `zones()` and then the runtime places.
static func _zone_index() -> GameSpatial:
	if _zone_idx == null:
		var idx := GameSpatial.new(index_cell())
		for a in zones():
			idx.add(float(a["x"]), float(a["z"]), a, float(a["radius"]))
		for a in _extra_places:
			idx.add(float(a["x"]), float(a["z"]), a, float(a["radius"]))
		_zone_idx = idx
	return _zone_idx


## The places the heights blend over: the authored anchors, then the runtime places added as anchors.
static func _blend_index() -> GameSpatial:
	if _blend_idx == null:
		var idx := GameSpatial.new(index_cell())
		for a in anchors():
			idx.add(float(a["x"]), float(a["z"]), a)
		for i in _extra_places.size():
			if _extra_blend[i]:
				idx.add(float(_extra_places[i]["x"]), float(_extra_places[i]["z"]), _extra_places[i])
		_blend_idx = idx
	return _blend_idx


static func _anchor_index() -> GameSpatial:
	if _anchor_idx == null:
		var idx := GameSpatial.new(index_cell())
		for a in anchors():
			idx.add(float(a["x"]), float(a["z"]), a)
		_anchor_idx = idx
	return _anchor_idx


static func _road_index() -> GameSpatialLines:
	if _road_idx == null:
		var idx := GameSpatialLines.new(index_cell())
		for r in roads():
			idx.add(float(r[0]), float(r[1]), float(r[2]), float(r[3]))
		for r in _extra_roads:
			idx.add(float(r[0]), float(r[1]), float(r[2]), float(r[3]))
		_road_idx = idx
	return _road_idx


## The zones (places, plots and runtime places) whose ground comes within `reach` tiles of a point: every one with (the distance to its
## center - its radius) at most `reach`, in the order of `zones()`. What a loop over every zone wants when the zone's effect ends
## `reach` tiles beyond its radius.
static func zones_near(x: float, z: float, reach: float, block: GameLandBlock = null) -> Array:
	var idx := _zone_index()
	var b := block if block != null else _block(x, z)
	if b != null:
		return b.zones_near(idx, x, z, reach)
	var out: Array = []
	for i in idx.within(x, z, idx.max_radius + reach + GameSpatial.SLACK):
		var a: Dictionary = idx.items[i]
		if Vector2(x - float(a["x"]), z - float(a["z"])).length() - float(a["radius"]) <= reach:
			out.append(a)
	return out


## The authored anchors (places only, never plots or runtime places) within `r` tiles of a point, in the order of `anchors()`.
static func anchors_near(x: float, z: float, r: float) -> Array:
	var idx := _anchor_index()
	var out: Array = []
	for i in idx.within(x, z, r):
		out.append(idx.items[i])
	return out


## Adds places that are not in the authored list: {id, type, name, biome, x, z, radius} each (the missing fields: type "wilds", biome
## "plains", radius 0; a place with a coordinate that is not a number is left out; any other field is kept as it is, e.g. the `ground`
## height a far town's land is flattened to and its `group`), to be the ground the land treats as an anchor's
## (`nearest_anchor`, `zones_near`, `in_anchor_ground`) and, with `as_anchors`, to take part in the blend of biomes and heights; and
## `roads` ([ax, az, bx, bz] each) that rivers and decorations give way to. Never saved and gone with the session: whoever makes
## places (the procedural counties of the far world) must make them the same from the seed and the place, in the same order, every
## time. Returns how many places were added. The land is worked out afresh where it can change: the kept surface is let go inside the
## places' and roads' footprints only (`place_footprint`, `road_footprint`; all of it with `as_anchors`), and `region` (tiles; a Rect2i with
## an area) is where the caller knows anything drawn can change (GameFarPlaces keeps each place's influence inside its block): the land log
## (`land_changes_since`) records it, or everywhere without one. The workers are waited for before anything changes (`begin_places_change`).
static func add_runtime_places(places: Array, roads: Array = [], as_anchors: bool = false, region: Rect2i = Rect2i()) -> int:
	anchors()
	begin_places_change()   # (first: no worker may read an index while it grows)
	var added := 0
	for p in places:
		var a: Dictionary = p
		if not (is_finite(float(a.get("x", NAN))) and is_finite(float(a.get("z", NAN)))):
			continue
		var place := {"id": str(a.get("id", "rt:%d" % _extra_places.size())), "type": str(a.get("type", "wilds")), "name": str(a.get("name", "")),
			"biome": str(a.get("biome", "plains")), "x": float(a["x"]), "z": float(a["z"]), "radius": int(a.get("radius", 0))}
		for k in a:
			if not place.has(k):
				place[k] = a[k]
		_extra_places.append(place)
		_extra_blend.append(as_anchors)
		_extra_radius = maxi(_extra_radius, int(place["radius"]))
		if _zone_idx != null:
			_zone_idx.add(float(place["x"]), float(place["z"]), place, float(place["radius"]))
		if as_anchors and _blend_idx != null:
			_blend_idx.add(float(place["x"]), float(place["z"]), place)
		_note_place(place, as_anchors)
		added += 1
	for r in roads:
		if (r as Array).size() == 4 and is_finite(float(r[0])) and is_finite(float(r[1])) and is_finite(float(r[2])) and is_finite(float(r[3])):
			var road := [float(r[0]), float(r[1]), float(r[2]), float(r[3])]
			_extra_roads.append(road)
			if _road_idx != null:
				_road_idx.add(float(r[0]), float(r[1]), float(r[2]), float(r[3]))
			_batch_rects.append(road_footprint(road))
	_note_views(region)
	end_places_change()
	return added


## Takes the runtime places that `drop` says yes to (a Callable on the place, true to remove) away again; the rest keep their order.
## Returns how many places went. The kept surface is let go where they stood (their footprints); `region` as for `add_runtime_places`.
static func remove_runtime_places(drop: Callable, region: Rect2i = Rect2i()) -> int:
	var keep_p: Array = []
	var keep_b: Array = []
	var gone_p: Array = []
	var gone_b: Array = []
	var gone := 0
	for i in _extra_places.size():
		if bool(drop.call(_extra_places[i])):
			gone += 1
			gone_p.append(_extra_places[i])
			gone_b.append(_extra_blend[i])
		else:
			keep_p.append(_extra_places[i])
			keep_b.append(_extra_blend[i])
	if gone == 0:
		return 0
	begin_places_change()
	_extra_places = keep_p
	_extra_blend = keep_b
	_invalidate_index()
	for i in gone_p.size():
		_note_place(gone_p[i], bool(gone_b[i]))
	_note_views(region)
	end_places_change()
	return gone


## Takes the runtime roads that `drop` says yes to (a Callable on [ax, az, bx, bz]) away.
static func remove_runtime_roads(drop: Callable, region: Rect2i = Rect2i()) -> int:
	var keep_r: Array = []
	var gone_r: Array = []
	var gone := 0
	for r in _extra_roads:
		if bool(drop.call(r)):
			gone += 1
			gone_r.append(r)
		else:
			keep_r.append(r)
	if gone == 0:
		return 0
	begin_places_change()
	_extra_roads = keep_r
	_invalidate_index()
	for r in gone_r:
		_batch_rects.append(road_footprint(r))
	_note_views(region)
	end_places_change()
	return gone


## The runtime places now (never edit them).
static func runtime_places() -> Array:
	return _extra_places


## A number that grows whenever a far block's places and roads are loaded or let go (GameWorks: a ring runs round a road that came to be).
static func places_rev() -> int:
	return _places_rev


## The runtime roads now.
static func runtime_roads() -> Array:
	return _extra_roads


## Takes every runtime place and road away again.
static func clear_runtime_places() -> void:
	begin_places_change()   # (first: the workers are idle before anything they read changes)
	_extra_places = []
	_extra_blend = []
	_extra_roads = []
	_extra_radius = 0
	_invalidate_index()
	_batch_all = true
	_note_views(Rect2i())
	end_places_change()


static func runtime_place_count() -> int:
	return _extra_places.size()


## Opens a change of the places (nested calls make one change): every worker of GameChunkStream is waited for and none starts until the
## change ends, so the places, the roads and their indexes may be changed in place. Call it BEFORE touching anything a worker reads, and
## `end_places_change` after. GameFarPlaces wraps a whole step of loading and letting go of blocks in one change (one wait, not one a block).
static func begin_places_change() -> void:
	if _batch == 0:
		GameChunkStream.hold()
		_batch_rects = []
		_batch_all = false
		_batch_views = []
	_batch += 1


## Closes a change of the places: the kept surface is let go where the change can have changed it (the footprints of the places and roads
## added or taken away: `place_footprint`, `road_footprint`; all of it for a place that blends the land), the workers' finished chunks there
## are dropped and asked for again (those elsewhere are kept), the derived statics are let go, and the land log records where what is drawn
## can have changed (`land_changes_since`).
static func end_places_change() -> void:
	_batch -= 1
	if _batch > 0:
		return
	_batch = 0
	_places_rev += 1
	GameChunkStream.release(_batch_rects, _batch_all)
	if _batch_all:
		clear_surface()
	else:
		for r in _batch_rects:
			forget_surface_in(r)
	for r in _batch_views:
		_land_rev += 1
		_land_log.append([_land_rev, r])
	while _land_log.size() > LAND_LOG:
		_land_log.pop_front()
	GameWildsSites.clear_cells()
	GameRoads.forget_lanes()
	GameDelve.forget_mouths()
	_batch_rects = []
	_batch_views = []
	_batch_all = false


## Notes a place added or taken away in the open change: the surface it can change.
static func _note_place(place: Dictionary, as_anchor: bool) -> void:
	if as_anchor:
		_batch_all = true   # (it blends the biomes and heights of the land round it, as far as it is among the nearest)
		return
	_batch_rects.append_array(place_footprint(place))


## Notes that what is drawn in `region` (tiles) changed with no change of the land (a far town raised there: its buildings, wall and the
## trees its ground keeps clear; GameFarPlaces): the views draw it again (`land_changes_since`), and what is worked out from the towns is let go.
static func note_drawn(region: Rect2i) -> void:
	if _batch > 0:
		_batch_views.append(region)
		return
	_land_rev += 1
	_land_log.append([_land_rev, region])
	while _land_log.size() > LAND_LOG:
		_land_log.pop_front()
	GameWildsSites.clear_cells()
	GameRoads.forget_lanes()
	GameDelve.forget_mouths()


## Notes where what is drawn can change in the open change: `region` (tiles) and every footprint, or everywhere without a region.
static func _note_views(region: Rect2i) -> void:
	if not region.has_area() or _batch_all:
		_batch_views.append(_everywhere())
		return
	var r := region
	for f in _batch_rects:
		r = r.merge(f)
	_batch_views.append(r)


static func _everywhere() -> Rect2i:
	return bounds().grow(1 << 16)


## The tiles whose surface a runtime place (one that does not blend the land) can change, as Rect2i: [] for none. Past the moat
## (GameFarLand.surface) a place with a `ground` and a radius levels and dries the land within twice its radius (or its own `calm`, when
## further: GameFarLand._near_place); on the home map and its moat
## (`_compute_surface`) the nearest zone of all levels and calms the land within the larger of twice its radius and the water's `clear_outer`
## plus its radius, so a place that becomes the nearest can change what an anchor of any radius did: the reach there is that of the widest zone.
static func place_footprint(place: Dictionary) -> Array:
	var out: Array = []
	var x := int(floor(float(place["x"])))
	var z := int(floor(float(place["z"])))
	var r := int(place.get("radius", 0))
	var outer := int(ceil(float(setting("water")["clear_outer"])))
	if r > 0 and place.has("ground"):
		var h := maxi(2 * r, int(ceil(float(place.get("calm", 0.0))))) + 2
		out.append(Rect2i(x - h, z - h, 2 * h + 1, 2 * h + 1))
	var wide := maxi(maxi(r, _extra_radius), _zone_radius())
	var hh := maxi(2 * wide, outer + wide) + 2
	var home := Rect2i(x - hh, z - hh, 2 * hh + 1, 2 * hh + 1)
	var m := int(setting("moat"))
	var inner := Rect2i(-m, -m, home_size() + 2 * m, home_size() + 2 * m)   # (where `_compute_surface` blends rather than asking GameFarLand)
	if home.intersects(inner):
		out.append(home.intersection(inner))
	return out


## The largest radius of the authored zones (places and plots).
static func _zone_radius() -> int:
	var r := 0
	for a in zones():
		r = maxi(r, int(a["radius"]))
	return r


## The tiles whose surface a runtime road can change: the water within `road_width` of it is a ford.
static func road_footprint(r: Array) -> Rect2i:
	var w := int(ceil(float(setting("water")["road_width"]))) + 2
	var lo := Vector2i(int(floor(minf(float(r[0]), float(r[2])))), int(floor(minf(float(r[1]), float(r[3])))))
	var hi := Vector2i(int(ceil(maxf(float(r[0]), float(r[2])))), int(ceil(maxf(float(r[1]), float(r[3])))))
	return Rect2i(lo - Vector2i(w, w), hi - lo + Vector2i(2 * w + 1, 2 * w + 1))


## A number that grows with every change of the places (the land log): a view keeps the one it drew with and asks `land_changes_since`.
static func land_rev() -> int:
	return _land_rev


## The rectangles of tiles (Rect2i) where the land or what stands on it can have changed since `rev` (from `land_rev`): [] for none, and one
## rectangle over everything when the log no longer reaches back that far. A view draws the chunks it holds there again.
static func land_changes_since(rev: int) -> Array:
	if rev >= _land_rev:
		return []
	if _land_log.is_empty() or rev < int(_land_log[0][0]) - 1:
		return [_everywhere()]
	var out: Array = []
	for e in _land_log:
		if int(e[0]) > rev:
			out.append(e[1])
	return out


# ---------------------------------------------------------------- the blocks the main thread asks of

static var _blocks: Dictionary = {}          # tile_key of a 16 x 16 block -> its GameLandBlock, the last BLOCK_KEEP: main thread only
static var _blk: GameLandBlock = null        # the one asked last
static var _blk_key := 0
static var _blk_plain := 0                   # the block asked last that is not kept: a second ask running makes it
static var _blk_asked := false
const BLOCK_KEEP := 512


## The block a point lies in, for the main thread's asks of one tile after another beside it; null on a worker (it has its own) and at the
## first ask of a block (one far tile alone is scanned for as ever: a map sampled thinly makes no blocks). See GameLandBlock.
static func _block(x: float, z: float) -> GameLandBlock:
	if OS.get_thread_caller_id() != OS.get_main_thread_id():
		return null
	var cx := floori(x) >> SURF_SHIFT
	var cz := floori(z) >> SURF_SHIFT
	var key := tile_key(cx, cz)
	if _blk != null and key == _blk_key:
		return _blk
	var b: GameLandBlock = _blocks.get(key)
	if b == null:
		if not _blk_asked or key != _blk_plain:
			_blk_asked = true
			_blk_plain = key
			return null
		if _blocks.size() >= BLOCK_KEEP:
			_blocks.clear()   # (they are made again, the same, in no time)
		b = GameLandBlock.new(cx, cz)
		_blocks[key] = b
	_blk = b
	_blk_key = key
	return b


## Lets every kept block go (another world is in force).
static func forget_blocks() -> void:
	_blocks.clear()
	_blk = null
	_blk_asked = false


# ---------------------------------------------------------------- noise

## A number from 0 up to (not including) 1 for a seed, a tag and a lattice point. The Godot `hash` of nearby integers is
## correlated (two tags a few apart give near-equal numbers), so the bits are mixed here: independent for each tag.
static func _lat(seed_value: int, tag: int, ix: int, iz: int) -> float:
	var h := (seed_value & 0xFFFFFFFF) * 374761393 + tag * 668265263 + ix * 2246822519 + iz * 3266489917
	h &= 0xFFFFFFFF
	h = ((h ^ (h >> 15)) * 2246822519) & 0xFFFFFFFF
	h = ((h ^ (h >> 13)) * 3266489917) & 0xFFFFFFFF
	h = (h ^ (h >> 16)) & 0xFFFFFFFF
	return float(h) / 4294967296.0


static func _noise(seed_value: int, tag: int, x: float, z: float) -> float:
	var ix := int(floor(x))
	var iz := int(floor(z))
	var fx := x - float(ix)
	var fz := z - float(iz)
	var sx := fx * fx * (3.0 - 2.0 * fx)
	# (`_lat` of the four corners, written out: this is asked more than anything else the land is made of)
	var at := (seed_value & 0xFFFFFFFF) * 374761393 + tag * 668265263 + ix * 2246822519 + iz * 3266489917
	var p := at & 0xFFFFFFFF
	var q := (at + 2246822519) & 0xFFFFFFFF
	var r := (at + 3266489917) & 0xFFFFFFFF
	var s := (at + 2246822519 + 3266489917) & 0xFFFFFFFF
	p = ((p ^ (p >> 15)) * 2246822519) & 0xFFFFFFFF
	q = ((q ^ (q >> 15)) * 2246822519) & 0xFFFFFFFF
	r = ((r ^ (r >> 15)) * 2246822519) & 0xFFFFFFFF
	s = ((s ^ (s >> 15)) * 2246822519) & 0xFFFFFFFF
	p = ((p ^ (p >> 13)) * 3266489917) & 0xFFFFFFFF
	q = ((q ^ (q >> 13)) * 3266489917) & 0xFFFFFFFF
	r = ((r ^ (r >> 13)) * 3266489917) & 0xFFFFFFFF
	s = ((s ^ (s >> 13)) * 3266489917) & 0xFFFFFFFF
	return lerpf(lerpf(float(p ^ (p >> 16)) / 4294967296.0, float(q ^ (q >> 16)) / 4294967296.0, sx),
		lerpf(float(r ^ (r >> 16)) / 4294967296.0, float(s ^ (s >> 16)) / 4294967296.0, sx), fz * fz * (3.0 - 2.0 * fz))


## Fractal noise from 0 to 1: `octaves` layers, each half the size and half the weight of the one before.
static func _fbm(seed_value: int, tag: int, x: float, z: float, scale: float, octaves: int) -> float:
	var total := 0.0
	var norm := 0.0
	var amp := 1.0
	var freq := 1.0 / scale
	for i in octaves:
		total += amp * _noise(seed_value, tag + i * 7, x * freq, z * freq)
		norm += amp
		amp *= 0.5
		freq *= 2.0
	return total / norm


# ---------------------------------------------------------------- the land

## The nearest anchor to a point and its distance (unwarped): the first of the nearest of the zones (a tie goes to the earlier one).
static func nearest_anchor(x: float, z: float, block: GameLandBlock = null) -> Dictionary:
	var idx := _zone_index()
	var b := block if block != null else _block(x, z)
	if b != null:
		var one := b.nearest(idx, x, z)
		return {"anchor": {}, "dist": 1e18} if one.is_empty() else {"anchor": idx.items[int(one["i"])], "dist": one["dist"]}
	var best := idx.nearest(x, z, 1)
	if best.is_empty():
		return {"anchor": {}, "dist": 1e18}
	return {"anchor": idx.items[int(best[0]["i"])], "dist": best[0]["dist"]}


## What the land at a point is made of: {biome, base, amp}. The biome is that of the nearest anchor once the point is warped
## (the warp fades to nothing at an anchor, so an anchor's own ground is its own biome); the base and amp blend the
## nearest few anchors' biomes, so the heights run into each other without cliffs.
static func blend(seed_value: int, x: float, z: float, near: Dictionary = {}, block: GameLandBlock = null) -> Dictionary:
	if near.is_empty():
		near = nearest_anchor(x, z)
	var idx := _blend_index()
	if block != null:
		var quick := block.blend(idx, seed_value, x, z, float(near["dist"]), data()["settings"], data()["biomes"])
		if not quick.is_empty():
			return quick
	var fade := clampf(float(near["dist"]) / float(setting("anchor_lock")), 0.0, 1.0)
	var amp_w := float(setting("warp_amp")) * fade
	var wx := x + (_fbm(seed_value, 11, x, z, float(setting("warp_scale")), 2) - 0.5) * 2.0 * amp_w
	var wz := z + (_fbm(seed_value, 13, x, z, float(setting("warp_scale")), 2) - 0.5) * 2.0 * amp_w
	var k := int(setting("blend_nearest"))
	var ranked := idx.nearest(wx, wz, k + 1)   # the nearest few, nearest first (the others weigh nothing); one more, to see a tie at the edge
	if GameSpatial.has_tie(ranked):
		ranked = idx.nearest_sorted(wx, wz, k)   # (equally near places: the order the sort over all of them gave, as it always did)
	elif ranked.size() > k:
		ranked.resize(k)
	var biomes: Dictionary = data()["biomes"]
	var wsum := 0.0
	var base := 0.0
	var amp := 0.0
	for r in ranked:
		var w := 1.0 / pow(float(r["dist"]) + 1.0, float(setting("blend_power")))
		var b: Dictionary = biomes[str((idx.items[int(r["i"])] as Dictionary)["biome"])]
		wsum += w
		base += w * float(b["base"])
		amp += w * float(b["amp"])
	return {"biome": str((idx.items[int(ranked[0]["i"])] as Dictionary)["biome"]), "base": base / wsum, "amp": amp / wsum}


## The biome, surface height, body of water and (for a lake) how far its bed lies under its banks, of a tile, worked out once:
## [biome, height, body, depth] (body: "" dry land, "sea",
## "lake", "river", or "ford", a shallow crossing of a river that can be walked). A view asks for a tile and its neighbours
## (relief is the difference between them), so each tile is kept for the next ask. Kept for one seed at a time and let go when
## it grows past SURFACE_KEEP; it holds nothing the seed and the tile do not give, so a cleared cache changes nothing.
static func _surface(seed_value: int, x: int, z: int) -> Array:
	if seed_value != _surf_seed:
		if _gen >= 1 and seed_value != _gen_seed:
			use_world(seed_value, _gen)   # (generation 1's places follow the seed: asking another seed's land is asking for its world)
		clear_surface()
		_surf_seed = seed_value
	var cx := x >> SURF_SHIFT
	var cz := z >> SURF_SHIFT
	var ckey := tile_key(cx, cz)
	var chunk: SurfaceChunk = _surf_last
	if chunk == null or ckey != _surf_last_key:
		chunk = _surf.get(ckey)
		if chunk == null:
			chunk = SurfaceChunk.new()
			chunk.cx = cx
			chunk.cz = cz
			_surf[ckey] = chunk
		_surf_tick += 1
		chunk.stamp = _surf_tick
		_surf_last = chunk
		_surf_last_key = ckey
		if _surf.size() > surface_cap():
			_trim_surface()
	var slot := ((z & (SURF_SIDE - 1)) << SURF_SHIFT) | (x & (SURF_SIDE - 1))
	var packed: int = chunk.tiles[slot]
	if packed != 0:
		return [_names[(packed >> 32) & 0xFF], ((packed >> 16) & 0xFFFF) - SURF_OFFSET, _names[(packed >> 40) & 0xFF], (packed & 0xFFFF) - SURF_OFFSET]
	var out := _compute_surface(seed_value, x, z, link_memo(seed_value))
	_remember(chunk, slot, out)
	return out


## The main thread's memo of the far land's crossings (`_link_memo`) for a seed and the far generation in force: let go when either changes
## or it grows past LINK_MEMO_KEEP (it holds nothing the seed does not give). Main thread only: `_surface`, `chunk_memo` and the world map's
## windows (GameMapWindow) share it.
static func link_memo(seed_value: int) -> Dictionary:
	if _link_memo.size() > LINK_MEMO_KEEP or _link_memo_seed != seed_value or _link_memo_gen != GameFarLand.gen_now():
		_link_memo = {}
		_link_memo_seed = seed_value
		_link_memo_gen = GameFarLand.gen_now()
	return _link_memo


## What a worker working out a chunk (`surface_chunk_values`) is handed for the far land's crossings: every one its tiles can ask, judged
## here on the main thread once for all the chunks near them (GameFarLand.memo_for), so no worker judges a cell. Main thread only.
static func chunk_memo(seed_value: int, cx: int, cz: int) -> Dictionary:
	var m := int(setting("moat"))
	var near := Rect2i(-m, -m, home_size() + 2 * m, home_size() + 2 * m)
	if near.encloses(Rect2i(cx << SURF_SHIFT, cz << SURF_SHIFT, SURF_SIDE, SURF_SIDE)):
		return {}   # (the home map and its moat ask no crossing)
	return GameFarLand.memo_for(seed_value, GameFarLand.settings(), Rect2i(cx << SURF_SHIFT, cz << SURF_SHIFT, SURF_SIDE, SURF_SIDE), link_memo(seed_value))


## One tile's surface worked out from the seed alone, kept nowhere: [biome, height, body, lake depth]. Pure (it reads the data and the spatial
## indexes, writes no static), so a worker thread may call it once `prepare_threads` has built what it reads (see GameChunkStream).
## `memo` (optional) is what GameFarLand.bridge_at keeps for a batch of tiles: a worker's own for its chunk, `_link_memo` on the main thread.
## `block` (optional: surface_chunk_values' own, holding the tile) only saves time too.
static func _compute_surface(seed_value: int, x: int, z: int, memo: Variant = null, block: GameLandBlock = null) -> Array:
	var home := home_size()
	var moat := int(setting("moat"))
	if x < -moat or z < -moat or x >= home + moat or z >= home + moat:
		return GameFarLand.surface(seed_value, x, z, memo, block)   # past the moat: the far land (a pure function of the seed and the tile, as the home map's)
	if _gen >= 1:
		return GameHomeLand.surface(seed_value, x, z, block)   # the home map laid out from the seed (its own coast, rivers and lakes)
	var fx := float(x)
	var fz := float(z)
	var near := nearest_anchor(fx, fz, block)
	var land := blend(seed_value, fx, fz, near, block)
	var n := _fbm(seed_value, 21, fx, fz, float(setting("height_scale")), int(setting("height_octaves"))) if block == null else block.fbm(seed_value, 21, x, z, float(setting("height_scale")), int(setting("height_octaves")))
	var h: float = float(land["base"]) + (n - 0.5) * 2.0 * float(land["amp"])
	var a: Dictionary = near["anchor"]
	var r := float(a["radius"])
	if r > 0.0 and float(near["dist"]) < r * 2.0:
		var f := clampf((float(near["dist"]) - r) / r, 0.0, 1.0)
		f = f * f * (3.0 - 2.0 * f)
		h = lerpf(float(data()["biomes"][str(a["biome"])]["base"]), h, f)
	var edge := mini(mini(x, z), mini(home - 1 - x, home - 1 - z))
	var shore := int(setting("shore"))
	if edge < shore:
		h = lerpf(float(setting("sea_level")) - 6.0, h, float(edge) / float(shore))
	var wet := _water(seed_value, x, z, h, near)
	h = float(wet[0])
	var body := str(wet[1])
	var final := clampi(int(round(h)), 0, int(setting("max_height")))
	if body == "" and final < int(setting("sea_level")):
		body = "sea"
	var out: Array = [str(land["biome"]), final, body, int(round(float(wet[2])))]
	return out


## Keeps a worked-out tile in its chunk (a value that does not fit the packing is simply not kept: asking again works it out again).
static func _remember(chunk: SurfaceChunk, slot: int, out: Array) -> void:
	var h := int(out[1]) + SURF_OFFSET
	var dep := int(out[3]) + SURF_OFFSET
	var b := _intern(str(out[0]))
	var w := _intern(str(out[2]))
	if h < 0 or h > 0xFFFF or dep < 0 or dep > 0xFFFF or b < 0 or w < 0:
		return
	if chunk.tiles[slot] == 0:
		chunk.left -= 1
	chunk.tiles[slot] = SURF_FILLED | (w << 40) | (b << 32) | (h << 16) | dep


static func _intern(name: String) -> int:
	var i: int = _name_of.get(name, -1)
	if i < 0 and _names.size() < 256:
		i = _names.size()
		_names.append(name)
		_name_of[name] = i
	return i


## The most chunks of surface kept (settings.surface_chunks).
static func surface_cap() -> int:
	return int(setting("surface_chunks"))


## How many chunks of surface are kept now.
static func surface_chunks() -> int:
	return _surf.size()


## Lets the oldest quarter of the kept chunks go once there are more than the cap; the one in use is the newest so it stays.
static func _trim_surface() -> void:
	var order: Array = []
	for k in _surf:
		order.append([(_surf[k] as SurfaceChunk).stamp, k])
	order.sort()
	var drop := maxi(1, order.size() - surface_cap() * 3 / 4)
	for i in drop:
		_surf.erase(order[i][1])
	_surf_last = _surf.get(_surf_last_key)
	if _surf_last == null:
		_surf_last_key = 0


## Builds on the calling thread everything a worker thread reads through `surface_chunk_values` (the data, the places and roads and their
## spatial indexes), so no worker ever builds a lazy static. Call it on the main thread before the first worker starts; cheap once built.
static func prepare_threads() -> void:
	prepare_places()
	if _gen >= 1:
		GameHomeLand.prepare(_gen_seed)


## The part of `prepare_threads` that is where things are, not the land: quick, and always made on the main thread, which may ask it any time.
static func prepare_places() -> void:
	data()
	anchors()
	zones()
	_ensure_ids()
	_zone_index()
	_blend_index()
	_anchor_index()
	_road_index()


## The surface of every tile of one 16 x 16 chunk (row by row, `SURF_SIDE` squared entries, each [biome, height, body, depth]), worked out from
## the seed alone and touching no static it writes: the same as asking `_surface` tile by tile, whoever calls it and whenever. Safe on a
## worker thread after `prepare_threads`. `going` (optional, asked before each row) says whether to go on: [] when it said no. `memo`
## (optional: `chunk_memo`, made on the main thread for this chunk alone) holds the far land's crossings near it; it only saves time.
static func surface_chunk_values(seed_value: int, cx: int, cz: int, going: Callable = Callable(), memo: Variant = null) -> Array:
	var out: Array = []
	out.resize(SURF_SIDE * SURF_SIDE)
	var x0 := cx << SURF_SHIFT
	var z0 := cz << SURF_SHIFT
	if memo == null:
		memo = {}   # (the far land's crossings near the chunk, judged once for its tiles: this call's own, never a static)
	var block := GameLandBlock.new(cx, cz)   # (and the places, roads and noise under the chunk: this call's own too)
	for dz in SURF_SIDE:
		if going.is_valid() and not bool(going.call()):
			return []
		for dx in SURF_SIDE:
			out[(dz << SURF_SHIFT) | dx] = _compute_surface(seed_value, x0 + dx, z0 + dz, memo, block)
	return out


## Whether a chunk of the surface is kept now.
static func has_surface_chunk(seed_value: int, cx: int, cz: int) -> bool:
	return seed_value == _surf_seed and _surf.has(tile_key(cx, cz))


## Whether every tile of a chunk is kept now (a chunk is there from the first tile asked of it: a neighbour's ring, a landmark's look).
static func has_whole_chunk(seed_value: int, cx: int, cz: int) -> bool:
	if seed_value != _surf_seed:
		return false
	var chunk: SurfaceChunk = _surf.get(tile_key(cx, cz))
	return chunk != null and chunk.left <= 0


## Keeps the tiles `surface_chunk_values` worked out (main thread only: it interns names and may trim the store). A value already kept is
## the same value, so nothing changes for a chunk that was asked for meanwhile. Returns false when the values are not a whole chunk.
static func install_surface_chunk(seed_value: int, cx: int, cz: int, values: Array) -> bool:
	if values.size() != SURF_SIDE * SURF_SIDE:
		return false
	if seed_value != _surf_seed:
		clear_surface()
		_surf_seed = seed_value
	var ckey := tile_key(cx, cz)
	var chunk: SurfaceChunk = _surf.get(ckey)
	if chunk == null:
		chunk = SurfaceChunk.new()
		chunk.cx = cx
		chunk.cz = cz
		_surf[ckey] = chunk
	for slot in values.size():
		if chunk.tiles[slot] == 0:
			_remember(chunk, slot, values[slot])
	_surf_tick += 1
	chunk.stamp = _surf_tick
	if _surf.size() > surface_cap():
		_trim_surface()
	return true


## Lets go of every kept chunk more than `keep` chunks (square distance) from the chunk (cx, cz): the heir walked away from them. They come
## back, the same, when asked for. Returns how many went.
static func forget_surface_beyond(cx: int, cz: int, keep: int) -> int:
	var gone: Array = []
	for k in _surf:
		var c: SurfaceChunk = _surf[k]
		if absi(c.cx - cx) > keep or absi(c.cz - cz) > keep:
			gone.append(k)
	for k in gone:
		_surf.erase(k)
	if not gone.is_empty():
		_surf_last = _surf.get(_surf_last_key)
		if _surf_last == null:
			_surf_last_key = 0
	return gone.size()


## Lets go of every kept chunk that has a tile inside `region` (tiles): the land there changed (they come back, the same, when asked for).
static func forget_surface_in(region: Rect2i) -> int:
	var gone: Array = []
	var lo_x := region.position.x >> SURF_SHIFT
	var lo_z := region.position.y >> SURF_SHIFT
	var hi_x := (region.end.x - 1) >> SURF_SHIFT
	var hi_z := (region.end.y - 1) >> SURF_SHIFT
	for k in _surf:
		var c: SurfaceChunk = _surf[k]
		if c.cx >= lo_x and c.cx <= hi_x and c.cz >= lo_z and c.cz <= hi_z:
			gone.append(k)
	for k in gone:
		_surf.erase(k)
	if not gone.is_empty():
		_surf_last = _surf.get(_surf_last_key)
		if _surf_last == null:
			_surf_last_key = 0
	return gone.size()


## Forgets every kept tile of the surface (they come back, the same, when asked for).
static func clear_surface() -> void:
	_surf.clear()
	_surf_last = null
	_surf_last_key = 0


## Lakes, rivers and fords on land of height `h` (before any water): [height, body]. Rivers follow the zero-crossings of a
## large noise field (a ridge where it crosses 0.5), only where a second noise says the land is wet and thinning to nothing up
## the heights (they start in the hills), with a valley carved along them; lakes fill the basins of a third noise on low
## ground; a ford is a stretch of river a fourth noise leaves shallow, and wherever one of the text game's roads crosses a river
## or a lake the water is shallow too (a causeway `road_width` either side), so no water cuts a road, and with the roads
## joining every place the land stays joined. Nothing within a
## town's or dungeon's reach of an anchor: its ground is dry and flat, and the anchors can all be reached. A valley is never
## carved under the sea; only a river's channel and a lake go under.
static func _water(seed_value: int, x: int, z: int, h: float, near: Dictionary, use_roads: bool = true) -> Array:   # [height, body, lake depth]
	var w: Dictionary = setting("water")
	var sea := float(setting("sea_level"))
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
		var basin := _fbm(seed_value, 61, fx, fz, float(w["lake_scale"]), int(w["lake_octaves"]))
		var depth := smoothstep(float(w["lake_threshold"]), float(w["lake_threshold"]) + float(w["lake_band"]), basin) * lowland * calm
		if depth > 0.0:
			out -= float(w["lake_depth"]) * depth
			carved_lake = float(w["lake_depth"]) * depth
			if depth >= float(w["lake_water_at"]):
				body = "lake"
	if body != "lake":
		out = maxf(out, sea)   # the rim of a lake slopes down to it but is never a pit under the sea (that would ring a low-lying place with sea)
	var up := 1.0 - smoothstep(float(w["river_fade_from"]), float(w["river_fade_to"]), h)
	if up > 0.0:
		var wet := smoothstep(float(w["wet_from"]), float(w["wet_to"]), _fbm(seed_value, 53, fx, fz, float(w["wet_scale"]), 2))
		var reach := wet * up * calm
		if reach > 0.0:
			var u := _fbm(seed_value, 51, fx, fz, float(w["river_scale"]), int(w["river_octaves"]))
			var off := absf(u - 0.5) * 2.0
			var valley := float(w["valley_width"]) * reach
			if off < valley:
				var t := 1.0 - off / valley
				var carved := h - float(w["valley_depth"]) * t * t * (3.0 - 2.0 * t)
				out = minf(out, maxf(carved, minf(h, sea)))
				if body == "" and off < float(w["river_width"]) * reach:
					body = "ford" if _fbm(seed_value, 67, fx, fz, float(w["ford_scale"]), 1) >= float(w["ford_threshold"]) else "river"
	if use_roads and (body == "river" or body == "lake") and road_distance(fx, fz) <= float(w["road_width"]):
		body = "ford"   # a road crosses here: shallows to wade, a causeway
	if body == "river" or body == "ford":
		out = maxf(out, sea)   # a river's bed is never under the sea (a lake's can be); a ford is never a pit
	return [out, body, carved_lake if body == "lake" else 0.0]


## The surface height of a tile: the blended base plus fractal noise, flattened near a town or dungeon and pulled under the
## sea at the edge of the world.
static func height_at(seed_value: int, x: int, z: int) -> int:
	return int(_surface(seed_value, x, z)[1])


## The body of water on a tile: "" (dry land), "sea", "lake", "river" or "ford".
static func body_at(seed_value: int, x: int, z: int) -> String:
	return str(_surface(seed_value, x, z)[2])


## Whether a tile is under water a walker cannot cross: sea, lake or river. A ford is shallow and can be walked.
static func water_at(seed_value: int, x: int, z: int) -> bool:
	return is_water(body_at(seed_value, x, z))


static func is_water(body: String) -> bool:
	return body == "sea" or body == "lake" or body == "river"


## The biome of a tile.
static func biome_at(seed_value: int, x: int, z: int) -> String:
	return str(_surface(seed_value, x, z)[0])


## Whether a tile is inside an anchor's cleared ground (a town's flat, a dungeon's mouth).
static func in_anchor_ground(x: int, z: int) -> bool:
	var near := nearest_anchor(float(x), float(z))
	return float(near["anchor"]["radius"]) > 0.0 and float(near["dist"]) <= float(near["anchor"]["radius"])


## in_anchor_ground on the authored home map, whatever world is in force: the data's fixed tiles (a realm's gate, the underworld's shaft) are
## written on that map (on a seeded one they are moved off every place's ground, home_point), so it is there that they are checked.
static func in_authored_ground(x: int, z: int) -> bool:
	GameData.load_all()
	var scale := int(setting("scale"))
	var radii: Dictionary = setting("anchor_radius")
	var at := {}
	var zs: Array = []
	for l in GameData.world["locations"]:
		var p := Vector2(float(int(l["x"]) * scale + scale / 2), float(int(l["y"]) * scale + scale / 2))
		if not at.has(str(l["id"])):
			at[str(l["id"])] = p
		zs.append([p, float(int(radii.get(str(l["type"]), 0)))])
	for p in setting("plots"):
		if at.has(str(p["near"])):
			zs.append([(at[str(p["near"])] as Vector2) + Vector2(float(p["dx"]), float(p["dz"])), float(int(p["radius"]))])
	var best := INF
	var r := 0.0
	for zn in zs:
		var dd := (zn[0] as Vector2).distance_to(Vector2(float(x), float(z)))
		if dd < best:
			best = dd
			r = float(zn[1])
	return r > 0.0 and best <= r


## The node on a tile: {kind, name, material, amount} or {}. Placed from the biome's table and a clumping noise; never on
## water, never on a town's or dungeon's cleared ground, never on the way of a far road (GameRoads.far_way) and, from world generation 2,
## never on a road of the home map (GameRoads.home_way). An outcrop is
## shown only where the mining ground has ore within a few cells of the surface, and its material is that ore.
static func node_at(d: GameDynasty, x: int, z: int, biome: String, water: bool) -> Dictionary:
	var grown := grown_at(d, x, z, biome, water)
	if grown.is_empty() or GameRoads.home_way(d, x, z):   # (the road is asked for only where something would grow: most tiles are bare)
		return {}   # (nothing on the home map's trails and town streets, in a game of world generation 2)
	return grown


## `node_at` as if no road had been cleared (world generation 1's answer on a road tile; GameWildsSites asks it, to place as it did).
static func grown_at(d: GameDynasty, x: int, z: int, biome: String, water: bool) -> Dictionary:
	if water or biome == "ocean":
		return {}
	var seed_value := d.seed_value
	var table: Dictionary = data()["biomes"][biome]["nodes"]
	var total := 0.0
	var kinds: Array = table.keys()
	kinds.sort()
	for k in kinds:
		total += float(table[k])
	var least := float(setting("clump_min"))
	var most := float(setting("clump_max"))
	var u := _lat(seed_value, 41, x, z)
	if u >= total * maxf(least, most) * 1.000001:
		return {}   # (bare however thick the clump: most tiles, and nothing more need be asked of them)
	if in_anchor_ground(x, z) or GameWalls.cleared(x, z) or GameRoads.far_way(x, z):
		return {}   # (a town's wall and the way through each of its gates are free of trees too, and so is a far road: GameRoads.far_way)
	var clump := lerpf(least, most, _noise(seed_value, 31, float(x) / float(setting("clump_scale")), float(z) / float(setting("clump_scale"))))
	if u >= total * clump:
		return {}
	var roll := _lat(seed_value, 43, x, z) * total
	var pick: String = str(kinds.back())
	for k in kinds:
		roll -= float(table[k])
		if roll < 0.0:
			pick = str(k)
			break
	var def: Dictionary = data()["nodes"][pick]
	var material := str(def["material"])
	if pick == "outcrop":
		material = ""
		for y in setting("outcrop_depths"):
			var ore := GameMine.ore_at(d, MINE_SITE, x, int(y), z)
			if ore != "":
				material = ore
				break
		if material == "":
			return {}
	var span := int(def["max"]) - int(def["min"]) + 1
	return {"kind": pick, "name": str(def["name"]), "material": material, "amount": int(def["min"]) + int(_lat(seed_value, 47, x, z) * float(span))}


## One tile of the world: {x, z, biome, height, water, node, place}. Outside the world is ocean.
static func tile(d: GameDynasty, x: int, z: int) -> Dictionary:
	var out := ground(d, x, z)
	if is_open_sea(x, z):
		out["node"] = {}
		out["place"] = ""
		return out
	_ensure_ids()
	out["node"] = node_at(d, x, z, out["biome"], out["water"])
	out["place"] = str(_anchor_at.get(tile_key(x, z), ""))
	return out


## The land of a tile alone, {x, z, biome, height, water, body, depth}: `tile` without what grows or stands on it, which costs far more to
## say (an outcrop asks the ore under it). For whoever only draws the ground (GameRelief, the minimap).
static func ground(d: GameDynasty, x: int, z: int) -> Dictionary:
	if d.world_gen != _gen or (_gen >= 1 and d.seed_value != _gen_seed) or d.far_gen != GameFarLand.gen_now():
		sync(d)
	if is_open_sea(x, z):
		return {"x": x, "z": z, "biome": "ocean", "height": int(setting("sea_level")) - 8, "water": true, "body": "sea", "depth": 8}
	var here := _surface(d.seed_value, x, z)
	var body := str(here[2])
	return {"x": x, "z": z, "biome": str(here[0]), "height": int(here[1]), "water": is_water(body), "body": body, "depth": int(here[3])}


## A square of tiles: {cx, cz, size, tiles (rows of z, each a row of x), summary {biomes, nodes, water}}.
static func chunk(d: GameDynasty, cx: int, cz: int) -> Dictionary:
	var n := int(setting("chunk"))
	var rows: Array = []
	var biomes := {}
	var nodes := {}
	var water := 0
	for dz in n:
		var row: Array = []
		for dx in n:
			var t := tile(d, cx * n + dx, cz * n + dz)
			row.append(t)
			biomes[t["biome"]] = int(biomes.get(t["biome"], 0)) + 1
			if not t["node"].is_empty():
				nodes[t["node"]["kind"]] = int(nodes.get(t["node"]["kind"], 0)) + 1
			if t["water"]:
				water += 1
		rows.append(row)
	return {"cx": cx, "cz": cz, "size": n, "tiles": rows, "summary": {"biomes": biomes, "nodes": nodes, "water": water}}


# ---------------------------------------------------------------- the data

## Problems in settings.plots.
static func _plot_problems(s: Dictionary) -> Array:
	var bad: Array = []
	if not s.has("plots") or typeof(s["plots"]) != TYPE_ARRAY:
		return ["worldgen.json: settings.plots is missing"]
	var ids := {}
	for p in s["plots"]:
		for k in ["id", "near", "dx", "dz", "radius"]:
			if typeof(p) != TYPE_DICTIONARY or not p.has(k):
				bad.append("worldgen.json: a plot needs id, near, dx, dz and radius")
				return bad
		if ids.has(str(p["id"])) or anchor(str(p["id"])) != {}:
			bad.append("worldgen.json: the plot '%s' shares its id" % p["id"])
		ids[str(p["id"])] = true
		var near := anchor(str(p["near"]))
		if near.is_empty():
			bad.append("worldgen.json: the plot '%s' is beside '%s', which is not a place" % [p["id"], p["near"]])
			continue
		if int(p["radius"]) < 1:
			bad.append("worldgen.json: the plot '%s' needs a radius of at least 1" % p["id"])
		var at := Vector2(float(near["x"]) + float(p["dx"]), float(near["z"]) + float(p["dz"]))
		if at.distance_to(Vector2(float(near["x"]), float(near["z"]))) < float(near["radius"]) + float(p["radius"]) + 1.0:
			bad.append("worldgen.json: the plot '%s' overlaps the ground of %s" % [p["id"], p["near"]])
		for a in anchors():
			if str(a["id"]) != str(near["id"]) and at.distance_to(Vector2(float(a["x"]), float(a["z"]))) < float(a["radius"]) + float(p["radius"]) + 2.0:
				bad.append("worldgen.json: the plot '%s' is too near %s" % [p["id"], a["id"]])
	return bad


## Problems in settings.water (lakes, rivers and fords).
static func _water_problems(s: Dictionary) -> Array:
	var bad: Array = []
	if not s.has("water") or typeof(s["water"]) != TYPE_DICTIONARY:
		return ["worldgen.json: settings.water is missing"]
	var w: Dictionary = s["water"]
	for k in ["clear_inner", "clear_outer", "wet_scale", "wet_from", "wet_to", "river_scale", "river_octaves", "river_width", "river_fade_from", "river_fade_to", "valley_width", "valley_depth", "lake_scale", "lake_octaves", "lake_threshold", "lake_band", "lake_depth", "lake_land_max", "lake_water_at", "ford_scale", "ford_threshold", "road_width", "road_ramp"]:
		if not w.has(k):
			bad.append("worldgen.json: settings.water.%s is missing" % k)
	if not bad.is_empty():
		return bad
	if float(w["clear_inner"]) < 1.0 or float(w["clear_outer"]) <= float(w["clear_inner"]):
		bad.append("worldgen.json: water clear_inner must be at least 1 and clear_outer above it (an anchor's tile must stay dry)")
	for k in ["wet_scale", "river_scale", "lake_scale", "ford_scale"]:
		if float(w[k]) <= 0.0:
			bad.append("worldgen.json: water %s must be above 0" % k)
	for k in ["river_octaves", "lake_octaves"]:
		if int(w[k]) < 1:
			bad.append("worldgen.json: water %s must be at least 1" % k)
	if float(w["wet_from"]) < 0.0 or float(w["wet_to"]) <= float(w["wet_from"]) or float(w["wet_to"]) > 1.0:
		bad.append("worldgen.json: water wet_from and wet_to must run up within 0 to 1")
	if float(w["river_width"]) <= 0.0 or float(w["river_width"]) >= 0.5:
		bad.append("worldgen.json: water river_width must be above 0 and under 0.5")
	if float(w["valley_width"]) < float(w["river_width"]) or float(w["valley_width"]) >= 1.0:
		bad.append("worldgen.json: water valley_width must be at least river_width and under 1")
	if float(w["valley_depth"]) < 0.0 or float(w["valley_depth"]) >= float(s["sea_level"]):
		bad.append("worldgen.json: water valley_depth must be 0 or more and less than the sea level")
	if float(w["river_fade_from"]) <= float(s["sea_level"]) or float(w["river_fade_to"]) <= float(w["river_fade_from"]):
		bad.append("worldgen.json: water river_fade_from must be above the sea and river_fade_to above it")
	if float(w["lake_threshold"]) <= 0.0 or float(w["lake_band"]) <= 0.0 or float(w["lake_threshold"]) + float(w["lake_band"]) > 1.0:
		bad.append("worldgen.json: water lake_threshold and lake_band must be above 0 and together at most 1")
	if float(w["lake_depth"]) <= 0.0 or float(w["lake_water_at"]) <= 0.0 or float(w["lake_water_at"]) > 1.0:
		bad.append("worldgen.json: water lake_depth must be above 0 and lake_water_at within 0 to 1")
	if float(w["lake_land_max"]) <= float(s["sea_level"]):
		bad.append("worldgen.json: water lake_land_max must be above the sea level")
	if float(w["road_width"]) < 1.0 or float(w["road_width"]) > 6.0:
		bad.append("worldgen.json: water road_width must be 1 to 6 (a road's causeway must be wide enough to walk, with room for a diagonal)")
	if float(w["road_ramp"]) < 1.5 * float(w["valley_depth"]) or float(w["road_ramp"]) > 24.0:
		bad.append("worldgen.json: water road_ramp must be 1.5 times valley_depth (a height a tile at the steepest, down a far road into a valley) to 24")
	if float(w["ford_threshold"]) <= 0.0 or float(w["ford_threshold"]) >= 1.0:
		bad.append("worldgen.json: water ford_threshold must be within 0 and 1 (a river with no fords cuts the land in two)")
	return bad


static func validate() -> Array:
	var bad: Array = []
	var dat: Dictionary = data()
	for k in ["settings", "surface_of", "biomes", "nodes"]:
		if not dat.has(k):
			bad.append("worldgen.json: %s is missing" % k)
	if not bad.is_empty():
		return bad
	var s: Dictionary = dat["settings"]
	for k in ["scale", "map_size", "chunk", "sea_level", "max_height", "height_octaves", "height_scale", "warp_scale", "warp_amp", "anchor_lock", "blend_nearest", "blend_power", "shore", "clump_scale", "clump_min", "clump_max", "outcrop_depths", "anchor_radius"]:
		if not s.has(k):
			bad.append("worldgen.json: settings.%s is missing" % k)
	if not bad.is_empty():
		return bad
	if int(s["scale"]) < 16 or int(s["map_size"]) < 1 or int(s["chunk"]) < 4 or int(s["blend_nearest"]) < 1 or int(s["height_octaves"]) < 1:
		bad.append("worldgen.json: scale must be at least 16, map_size 1, chunk 4, blend_nearest 1 and height_octaves 1")
	if float(s.get("index_cell", 0)) < 8.0 or float(s.get("index_cell", 0)) > 1024.0:
		bad.append("worldgen.json: settings.index_cell (how many tiles a bucket of the spatial index is on a side) must be between 8 and 1024")
	if int(s.get("surface_chunks", 0)) < 64 or int(s.get("surface_chunks", 0)) > 100000:
		bad.append("worldgen.json: settings.surface_chunks (the chunks of land kept in memory) must be between 64 and 100000")
	bad.append_array(GameChunkStream.validate(s))
	if float(s["height_scale"]) <= 0.0 or float(s["warp_scale"]) <= 0.0 or float(s["clump_scale"]) <= 0.0 or float(s["anchor_lock"]) <= 0.0:
		bad.append("worldgen.json: the noise scales and anchor_lock must be above 0")
	if float(s["clump_min"]) < 0.0 or float(s["clump_max"]) < float(s["clump_min"]):
		bad.append("worldgen.json: clump_min must be 0 or more and clump_max at least clump_min")
	if int(s["sea_level"]) < 1 or int(s["sea_level"]) >= int(s["max_height"]):
		bad.append("worldgen.json: sea_level must be above 0 and below max_height")
	var world := int(s.get("world_size", 0))
	var home_n := int(s["scale"]) * int(s["map_size"])
	if world < home_n + 2 * int(s.get("moat", 0)) or world > 1000000 or (world - home_n) % 2 != 0 or int(s.get("moat", -1)) < int(s["shore"]) or int(s.get("moat", 0)) > 1024:
		bad.append("worldgen.json: settings.world_size must be at most 1000000, hold the home map and its moat, and leave the same margin each side; settings.moat must be from shore to 1024")
	bad.append_array(GameFarLand.validate(s))
	bad.append_array(GameHomeLand.validate(s))
	if int(s["shore"]) < 1 or int(s["shore"]) * 2 >= int(s["scale"]) * int(s["map_size"]):
		bad.append("worldgen.json: shore must be at least 1 and less than half the world")
	for ty in ["town", "dungeon", "wilds"]:
		if not s["anchor_radius"].has(ty) or int(s["anchor_radius"][ty]) < 0:
			bad.append("worldgen.json: anchor_radius.%s is missing or negative" % ty)
	if int(s["anchor_radius"].get("town", 0)) < 1:
		bad.append("worldgen.json: a town needs a cleared radius")
	bad.append_array(_water_problems(s))
	bad.append_array(_plot_problems(s))
	for y in s["outcrop_depths"]:
		if int(y) < 0 or int(y) > int(GameMine.setting("max_depth")):
			bad.append("worldgen.json: an outcrop depth is outside the mining ground")
	GameData.load_all()
	var surface := {}
	for b in dat["surface_of"].values():
		surface[str(b)] = true
	for b in surface:
		if not dat["biomes"].has(b):
			bad.append("worldgen.json: surface_of names the biome '%s', which has no entry in biomes" % b)
	for b in dat["biomes"]:
		var def: Dictionary = dat["biomes"][b]
		if not surface.has(b):
			bad.append("worldgen.json: the biome '%s' is the surface of nothing" % b)
		var lo := float(def.get("base", -1.0)) - float(def.get("amp", 0.0))
		var hi := float(def.get("base", -1.0)) + float(def.get("amp", 0.0))
		if lo < 0.0 or hi > float(s["max_height"]) or float(def.get("amp", -1.0)) < 0.0:
			bad.append("worldgen.json: biome '%s' can be higher or lower than the world allows" % b)
		var total := 0.0
		for k in def.get("nodes", {}):
			if not dat["nodes"].has(k):
				bad.append("worldgen.json: biome '%s' has the unknown node '%s'" % [b, k])
			total += float(def["nodes"][k])
		if total > 0.5:
			bad.append("worldgen.json: biome '%s' fills more than half its tiles with nodes" % b)
	for k in dat["nodes"]:
		var n: Dictionary = dat["nodes"][k]
		if str(n.get("material", "x")) != "" and not GameMaterials.has(str(n.get("material", ""))):
			bad.append("worldgen.json: node '%s' is of the unknown material '%s'" % [k, n.get("material", "")])
		if int(n.get("min", 0)) < 1 or int(n.get("max", 0)) < int(n.get("min", 1)):
			bad.append("worldgen.json: node '%s' needs an amount of at least 1" % k)
	# every authored biome has a surface
	for l in GameData.world["locations"]:
		var any := false
		for b in l.get("biomes", []):
			if dat["surface_of"].has(str(b)):
				any = true
		if not any:
			bad.append("worldgen.json: the place '%s' has no biome with a surface" % l["id"])
		if int(l["x"]) < 0 or int(l["y"]) < 0 or int(l["x"]) >= int(s["map_size"]) or int(l["y"]) >= int(s["map_size"]):
			bad.append("worldgen.json: the place '%s' is off the map (map_size %s)" % [l["id"], s["map_size"]])
	return bad
