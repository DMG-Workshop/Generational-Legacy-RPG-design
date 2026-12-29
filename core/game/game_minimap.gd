## The minimap (docs/PLAYER_INTERFACE.md, slice 3): the ground round a point of the open world, a tile a cell, as the kind of each
## tile (the same kinds the tile view and the world map colour: a biome, water, deep water, snow, ford, or the piece built there), and
## over the ground a town's buildings (`building`), the walls and towers round it (`city_wall`) and the passage of a gate (`gate`).
## A pure function of the seed, the built pieces and the point: no dice, nothing saved. Rendering is ui/play/minimap_pane.gd.
class_name GameMiniMap
extends RefCounted


## The waygates the family knows within `radius` tiles of (cx, cz): [{id, x, z, mode}], for the pane to mark.
static func gates(d: GameDynasty, cx: int, cz: int, radius: int) -> Array:
	var out: Array = []
	for m in GameGates.markers(d):
		if absi(int(m["x"]) - cx) <= radius and absi(int(m["z"]) - cz) <= radius:
			out.append({"id": m["id"], "x": m["x"], "z": m["z"], "mode": m["mode"]})
	return out


## The far places loaded round a tile within `radius` tiles of (cx, cz): [{id, type, x, z}] for the pane to mark (none on the home map, where
## nothing of the far world is made).
static func far_marks(d: GameDynasty, cx: int, cz: int, radius: int) -> Array:
	var out: Array = []
	if GameWorldGen.in_home(cx, cz) or GameFarPlaces.seed_now() != d.seed_value:
		return out
	for p in GameFarPlaces.loaded_places():
		if absi(int(p["x"]) - cx) <= radius and absi(int(p["z"]) - cz) <= radius:
			out.append({"id": str(p["id"]), "type": str(p["type"]), "x": int(p["x"]), "z": int(p["z"])})
	return out


## The ways down within `radius` tiles of (cx, cz), for the pane to mark: [{type, x, z, id}], each at the tile the game goes down from: a
## dungeon of the home map at its entrance's door (a far one is left to `far_marks`) (`type` dungeon, `id` the place; GameSpaces' door, as GameDungeonArt draws it), a cave
## mouth (`cave`) and a mine of the family's (`mine`). Read each time from GameDelve and
## the dungeons' doors, so they follow the places wherever the seed puts them.
static func ways_down(d: GameDynasty, cx: int, cz: int, radius: int) -> Array:
	var out: Array = []
	var box := Rect2i(cx - radius, cz - radius, radius * 2 + 1, radius * 2 + 1)
	for e in GameDungeonArt.entrances_in(box).filter(func(q): return not GameFarDungeons.is_far(str(q["place"]))):
		var door: Dictionary = GameSpaces.space("world/" + str(e["place"])).get("door", {})
		if not door.is_empty() and box.has_point(Vector2i(int(door["x"]), int(door["z"]))):
			out.append({"type": "dungeon", "id": str(e["place"]), "x": int(door["x"]), "z": int(door["z"])})
	for m in GameDelve.mines(d):
		if box.has_point(Vector2i(int(m["x"]), int(m["z"]))):
			out.append({"type": "mine", "id": "", "x": int(m["x"]), "z": int(m["z"])})
	for m in GameDelve.mouths_near(d, cx, cz, float(radius) * 1.5):
		if box.has_point(Vector2i(int(m["x"]), int(m["z"]))) and GameDelve.mine_at(d, int(m["x"]), int(m["z"])).is_empty():
			out.append({"type": "cave", "id": "", "x": int(m["x"]), "z": int(m["z"])})
	return out


## Rows (z, north first) of columns (x) of kinds, `radius` tiles each way from (cx, cz): (2 * radius + 1) squared in all.
static func kinds(d: GameDynasty, cx: int, cz: int, radius: int) -> Array:
	var rows: Array = []
	for z in range(cz - radius, cz + radius + 1):
		var row: Array = []
		for x in range(cx - radius, cx + radius + 1):
			row.append(kind_of(d, x, z))
		rows.append(row)
	return rows


## The kind of one tile of the minimap.
static func kind_of(d: GameDynasty, x: int, z: int) -> String:
	var built := GameBuild.kind_at(d, x, GameBuild.SURFACE, z)
	return built if built != "" else _standing(x, z, GameRelief.kind(GameRelief.drawn(d.seed_value, x, z, GameWorldGen.ground(d, x, z))))


## The kind the minimap's picture shows on a tile: a town's wall and gates are drawn over it as lines (the pane's), the ground under them here.
static func picture_kind(d: GameDynasty, x: int, z: int) -> String:
	var k := kind_of(d, x, z)
	return k if k not in ["city_wall", "gate"] else GameRelief.kind(GameRelief.drawn(d.seed_value, x, z, GameWorldGen.ground(d, x, z)))


## Where the map pin is from a tile, for the minimap (`radius` tiles each way is its picture; the sandbox's `minimap_radius` when -1): {} for no pin,
## else {inside (the pin is within the picture), angle (radians, 0 east, turning toward south as the screen does: the way an arrow points),
## distance (whole tiles), dir (the compass point), place (its name), offset (the pin's tile less `from_tile`)}. No dice, nothing saved.
static func pin_bearing(d: GameDynasty, from_tile: Vector2i, radius: int = -1) -> Dictionary:
	if d.map_pin.is_empty():
		return {}
	return bearing_to(from_tile, GameTravel.pin_tile(d), GameTravel.pin_name(d), radius)


## The same bearing for any tile (the goal arrow's, GameGoal): {inside, angle, distance, dir, place (`name`), offset}.
static func bearing_to(from_tile: Vector2i, at: Vector2i, name: String, radius: int = -1) -> Dictionary:
	var r := int(GameSandbox.data()["view"].get("minimap_radius", 20)) if radius < 0 else radius
	var off := at - from_tile
	return {"inside": maxi(absi(off.x), absi(off.y)) <= r, "angle": atan2(float(off.y), float(off.x)), "distance": GameTravel.tiles(from_tile, at),
		"dir": GameTravel.compass(from_tile, at), "place": name, "offset": off}


## What stands on a tile of the open world that is not the family's: a town's building, a wall or tower of its wall, or a gate's
## passage; the ground's own kind where there is none.
static func _standing(x: int, z: int, ground: String) -> String:
	if GameTown.blocks(x, z):
		return "building"
	var w := GameWalls.kind_at(x, z)
	if w == "gate":
		return "gate"
	if w != "":
		return "city_wall"
	return ground
