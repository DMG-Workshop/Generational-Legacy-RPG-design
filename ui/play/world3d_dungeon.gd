## A dungeon drawn as a room in the 2.5D world view (ui/play/world3d_view.gd's `set_room` makes one for a dungeon in place of
## world3d_rooms.gd's plain room; the sandbox screen calls `update` each frame). Everything the view from above shows has a 3D
## equivalent here, from the same data and the same rules:
##
## - **The floor and walls** in the dungeon's theme (GameDungeonArt: its three floor looks, its wall seen from the room and from above,
##   its door and its way out), walls a tile thick and `wall_tiles` tall, those between the camera and the floor cut to `stub_tiles`
##   (world3d_rooms.gd's `cut`), a lintel over each doorway, and a shut door's leaf with its padlock while its lock is closed.
## - **The props** of the theme (GameDungeonArt.props, the features among them) as flat pictures, blocks, upright cards or pictures on
##   the wall's face (`props` in data/art/dungeon3d.json); the **containers** of GameDungeons.layout as small boxes or cards, shown open
##   once opened (GameDungeons.container_open); a **trap** only once it is found or sprung (GameDungeons.trap_sprung: a hidden one is
##   never drawn).
## - **The rooms' roles** as set pieces (`roles`: banners, a throne and bones in a lair, coffins in a crypt, an altar in a shrine, bars in
##   a prison, a pool in a cistern, a hearth in a forge...), on the far walls' faces (the north's and the west's, unless the player has turned the view) or flat on free floor, never solid.
## - **The dark**: every face takes GameDungeonArt.darkness of its cell for the heir's tile (the darkness of the view from above, cell
##   for cell), and `tint_at` gives the screen the same for the figures. The heir's lamp and the shining props are OmniLight3Ds up to the
##   graphics preset's light cap (the heir's first), every shining prop a halo; the lights flicker only with motion on.
## - **What has been seen**: a room is drawn once the heir has stood in it (kept for the session in `_seen`, never saved) or when it
##   opens by an unlocked door onto the heir's room; walls are drawn beside what is drawn. `shows(x, z)` says whether a cell is drawn,
##   for the screen's figures.
##
## Rendering only: it reads the dynasty and the cells and draws; it never changes anything and draws no die.
extends Node3D

const PATH := "res://data/art/dungeon3d.json"
const Rooms := preload("res://ui/play/world3d_rooms.gd")
const SIDES := [Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0)]
const AROUND := [Vector2i(-1, -1), Vector2i(0, -1), Vector2i(1, -1), Vector2i(-1, 0), Vector2i(1, 0), Vector2i(-1, 1), Vector2i(0, 1), Vector2i(1, 1)]
const MOUNTS := ["wall", "floor", "bars", "pool"]

static var _cache := {}
static var _seen := {}          # "seed|place" -> {room id: true}: the rooms the heir has stood in this session (never saved)

var view                        # the World3DView this belongs to
var d: GameDynasty
var space := ""
var cells := {}                 # the sandbox's cells (GameDungeons.walk_cells; a lock opened turns its cell to a door)
var solids := {}                # what a click's ray meets: {Vector2i: [Vector3(lo, hi, 0)]}, shared with the view
var faces := {"floor": 0, "wall": 0, "cut": 0, "door": 0, "thing": 0, "set": 0}
var drawn := {}                 # Vector2i -> true: the cells drawn now
var dark := {}                  # Vector2i -> darkness (0 to the theme's `dark`) of each cell drawn
var known := {}                 # room id -> true: the rooms drawn now
var containers_shown := {}      # container id -> the glyph it is drawn with ("chest" or "chest_open")
var traps_shown: Array = []     # the ids of the traps drawn (found or sprung)
var heir_tile := Vector2i(-99999, -99999)
var mesh: MeshInstance3D
var water: MeshInstance3D
var halo: MeshInstance3D
var lamps: Array = []           # the OmniLight3D pool
var _mat: StandardMaterial3D
var _mat_halo: StandardMaterial3D
var _atlas: ImageTexture
var _uv := {}                   # glyph name -> Rect2 in the atlas
var _room_of := {}              # Vector2i -> [room ids] (a door cell: the two rooms it joins)
var _rooms: Array = []          # GameSpaces.rooms
var _sources: Array = []        # the shining props drawn: [{x, z, r}]
var _key := ""
var _lit := 0


static func data() -> Dictionary:
	if _cache.is_empty():
		_cache = GameData.load_json(PATH)
	return _cache


static func setting(key: String) -> Variant:
	return data()[key]


static func _rgb(v: Variant, alpha := 1.0) -> Color:
	var a: Array = v
	return Color(float(a[0]), float(a[1]), float(a[2]), float(a[3]) if a.size() > 3 else alpha)


static func _k(x: int, z: int) -> String:
	return GameInterior.key(x, z)


## World3DView.set_room's builder for a dungeon: {node (this), solids, faces}.
static func build(v, id: String, grid: Dictionary) -> Dictionary:
	var n = new()
	n.name = "Room"
	n.setup(v, id, grid)
	return {"node": n, "solids": n.solids, "faces": n.faces}


func setup(v, id: String, grid: Dictionary) -> void:
	view = v
	d = v.d
	space = id
	cells = grid
	_rooms = GameSpaces.rooms(id)
	for r in _rooms:
		var rect: Array = r["rect"]
		for dz in int(rect[3]):
			for dx in int(rect[2]):
				var c := Vector2i(int(rect[0]) + dx, int(rect[1]) + dz)
				if not _room_of.has(c):
					_room_of[c] = []
				(_room_of[c] as Array).append(str(r["id"]))
	for dr in GameSpaces._layout(id).get("doors", []):
		_room_of[Vector2i(int(dr["at"][0]), int(dr["at"][1]))] = [str(dr["from"]), str(dr["to"])]
		for h in dr.get("halls", []):   # a corridor (a world's own plan, GameDungeonPlan) is seen with the two rooms it joins
			_room_of[Vector2i(int(h[0]), int(h[1]))] = [str(dr["from"]), str(dr["to"])]
	_make_atlas()
	_mat = StandardMaterial3D.new()
	_mat.albedo_texture = _atlas
	_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	_mat.alpha_scissor_threshold = 0.5
	_mat.vertex_color_use_as_albedo = true
	_mat.roughness = 1.0
	_mat.metallic_specular = 0.0
	_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mesh = MeshInstance3D.new()
	mesh.name = "Walls"   # (the same name as world3d_rooms.gd's mesh: the floor, walls and things)
	mesh.material_override = _mat
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mesh)
	water = MeshInstance3D.new()
	water.name = "Water"
	var wm := StandardMaterial3D.new()
	wm.vertex_color_use_as_albedo = true
	wm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	wm.roughness = 0.4
	wm.cull_mode = BaseMaterial3D.CULL_DISABLED
	water.material_override = wm
	add_child(water)
	halo = MeshInstance3D.new()
	halo.name = "Halos"
	_mat_halo = StandardMaterial3D.new()
	_mat_halo.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mat_halo.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_mat_halo.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mat_halo.vertex_color_use_as_albedo = true
	_mat_halo.albedo_texture = GroundArt.glow_texture()
	_mat_halo.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	halo.material_override = _mat_halo
	halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(halo)
	# the heir starts at the way in until the screen says otherwise
	update(GameInterior.entry(), Vector2(GameInterior.entry()) + Vector2(0.5, 0.5))


# ---------------------------------------------------------------- the atlas

## The glyph names drawn: the theme's tiles and props, the containers (shut and open), the found trap, the padlock, the set pieces.
func glyph_names() -> Array:
	var out: Array = GameDungeonArt.TILES.duplicate()
	for g in GameDungeonArt.theme(space).get("glyphs", {}):
		if g not in out:
			out.append(g)
	for g in GameDungeonArt.data()["shared"]["containers"]:
		out.append(g)
	for g in data()["glyphs"]:
		out.append("set_" + str(g))
	out.append("trap_sprung")
	out.append("lock")
	out.append_array(GameDungeonFloors.LOOKS)
	return out


func _glyph(name: String) -> Dictionary:
	if name == "trap_sprung":
		return DungeonView._trap_glyph()
	if name == "lock":
		return DungeonView._lock_glyph()
	if name in GameDungeonFloors.LOOKS:
		return GameDungeonFloors.glyph(name)
	if name.begins_with("set_"):
		var g: Dictionary = data()["glyphs"][name.trim_prefix("set_")]
		var pal := {}
		for ch in g["palette"]:
			pal[ch] = Color.html(str(g["palette"][ch]))
		return {"rows": g["rows"], "palette": pal}
	return GameDungeonArt.glyph(space, name)


func _make_atlas() -> void:
	var names := glyph_names()
	var n := names.size() + 1
	var img := Image.create(8 * n, 8, false, Image.FORMAT_RGBA8)
	for i in names.size():
		var g := _glyph(str(names[i]))
		var rows: Array = g["rows"]
		for y in rows.size():
			var row := str(rows[y])
			for x in row.length():
				var ch := row.substr(x, 1)
				if (g["palette"] as Dictionary).has(ch):
					img.set_pixel(i * 8 + x, y, g["palette"][ch])
	img.fill_rect(Rect2i(names.size() * 8, 0, 8, 8), Color.WHITE)
	_atlas = ImageTexture.create_from_image(img)
	var e := 0.02 / 8.0 / float(n)
	for i in names.size() + 1:
		var nm: String = str(names[i]) if i < names.size() else "white"
		_uv[nm] = Rect2(Vector2(float(i) / float(n) + e, 0.002), Vector2(1.0 / float(n) - 2.0 * e, 0.996))


func uv(name: String) -> Rect2:
	return _uv.get(name, _uv["white"])


## A rectangle of texture cut to the rows from `top` to `bottom` (0 to 1, top down).
static func _rows(r: Rect2, top: float, bottom: float) -> Rect2:
	return Rect2(Vector2(r.position.x, r.position.y + r.size.y * top), Vector2(r.size.x, r.size.y * (bottom - top)))


# ---------------------------------------------------------------- what is seen

## The rooms of a cell (a door's: the two it joins), [] for a wall.
func rooms_of(c: Vector2i) -> Array:
	return _room_of.get(c, [])


## The rooms the heir has stood in this session.
func seen_rooms() -> Dictionary:
	return seen_of(d.seed_value, space)


## The rooms of a dungeon stood in this session by the house of `seed_value` ({room id: true}; the dictionary itself, kept).
static func seen_of(seed_value: int, space_id: String) -> Dictionary:
	var key := "%d|%s" % [seed_value, space_id]
	if not _seen.has(key):
		_seen[key] = {}
	return _seen[key]


## Forgets the rooms seen (a test, a new house).
static func forget_seen() -> void:
	_seen.clear()


## The rooms drawn for a heir on `at`: those stood in, the heir's own, and those an unlocked door joins to the heir's.
func known_rooms(at: Vector2i) -> Dictionary:
	var out: Dictionary = seen_rooms().duplicate()
	var here: Array = rooms_of(at)
	for r in here:
		out[r] = true
	for dr in GameSpaces._layout(space).get("doors", []):
		var c := Vector2i(int(dr["at"][0]), int(dr["at"][1]))
		if str(cells.get(_k(c.x, c.y), "")) == "locked":
			continue
		if str(dr["from"]) in here:
			out[str(dr["to"])] = true
		if str(dr["to"]) in here:
			out[str(dr["from"])] = true
	return out


## Whether a cell is drawn now (a figure on it is shown).
func shows(x: int, z: int) -> bool:
	return drawn.has(Vector2i(x, z))


## How a figure standing on a cell is tinted: the darkness of the view from above (its tint at the cell's darkness).
func tint_at(x: int, z: int) -> Color:
	var th := GameDungeonArt.theme(space)
	if th.is_empty():
		return Color.WHITE
	var k := GameDungeonArt.darkness(space, x, z, heir_tile.x, heir_tile.y, GameDungeonArt.lights(space), GameFieldSpells.light_tiles(d))
	return _shade(k)


func _shade(k: float) -> Color:
	var tint := _rgb(GameDungeonArt.theme(space)["light"]["tint"])
	var c := Color.WHITE.lerp(tint, clampf(k, 0.0, 1.0))
	c.a = 1.0
	return c


# ---------------------------------------------------------------- each frame

## One frame: `at` is the heir's tile (the dark and what is seen follow it, as from above), `drawn_at` where the heir is drawn (the
## lamp follows that). The room is built again when the heir's tile, the dungeon's marks or its cells change.
func update(at: Vector2i, drawn_at: Vector2) -> void:
	for r in rooms_of(at):
		if rooms_of(at).size() == 1:   # a doorway is not standing in either room
			seen_rooms()[r] = true
	var key := "%s|%d|%d|%d|%s" % [at, d.dungeon_marks.hash(), cells.hash(), seen_rooms().size(), GameFieldSpells.active(d, "light")]
	if key != _key:
		_key = key
		heir_tile = at
		rebuild()
	_lamps(drawn_at)


## Builds the floor, walls, things and set pieces of what is seen, in the dark of the heir's tile.
func rebuild() -> void:
	known = known_rooms(heir_tile)
	drawn.clear()
	dark.clear()
	containers_shown.clear()
	traps_shown.clear()
	solids.clear()
	for f in faces:
		faces[f] = 0
	var lights := GameDungeonArt.lights(space)
	var light_extra := GameFieldSpells.light_tiles(d)
	for k in cells:
		var c := GameInterior._parse(str(k))
		if str(cells[k]) == "wall":
			continue
		for r in rooms_of(c):
			if known.has(r):
				drawn[c] = true
				break
	var walls := {}
	for c in drawn:
		for a in AROUND:
			var w: Vector2i = c + a
			if str(cells.get(_k(w.x, w.y), "")) == "wall":
				walls[w] = true
	for w in walls:
		drawn[w] = true
	for c in drawn:
		dark[c] = GameDungeonArt.darkness(space, c.x, c.y, heir_tile.x, heir_tile.y, lights, light_extra)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var wst := SurfaceTool.new()
	wst.begin(Mesh.PRIMITIVE_TRIANGLES)
	for c in drawn:
		var kind := str(cells.get(_k(c.x, c.y), ""))
		if kind == "wall":
			_wall(st, c)
		else:
			_floor(st, c, kind)
	_things(st)
	_set_pieces(st, wst)
	mesh.mesh = st.commit()
	water.mesh = wst.commit() if faces["set"] > 0 else null
	_sources = []
	for s in lights:
		if drawn.has(Vector2i(int(s["x"]), int(s["z"]))):
			_sources.append(s)
	_halos()


## Whether a wall stands between the camera and the floor (world3d_rooms.gd's `cut`, for where the camera is).
func _cut(c: Vector2i) -> bool:
	return Rooms.cut(cells, c.x, c.y, view.camera_side())


func _wall_h(c: Vector2i) -> float:
	return float(setting("stub_tiles")) if _cut(c) else float(setting("wall_tiles"))


func _wall(st: SurfaceTool, c: Vector2i) -> void:
	var h := _wall_h(c)
	var col := _shade(float(dark[c]))
	var lo := Vector3(c.x, 0, c.y)
	var hi := Vector3(c.x + 1, h, c.y + 1)
	view._box_top(st, lo, hi, uv("wall_top"), col)
	var face := uv("wall_face")
	for s in SIDES:
		var n: Vector2i = c + s
		var floor_h := 0.0
		if str(cells.get(_k(n.x, n.y), "")) == "wall":
			if not drawn.has(n):
				continue
			floor_h = _wall_h(n)   # beside a lower wall (a stub), the part that stands above it
		var y0 := floor_h
		while y0 < h - 0.001:
			var y1 := minf(h, floorf(y0 + 1.0))
			if y1 <= y0 + 0.001:
				y1 = minf(h, y0 + 1.0)
			view._box_side(st, lo, hi, s, y0, y1, _rows(face, 1.0 - (y1 - floorf(y0)), 1.0 - (y0 - floorf(y0))), col * Color(0.85, 0.85, 0.85) if s.x != 0 else col)
			y0 = y1
	solids[c] = [Vector3(0.0, h, 0.0)]
	faces["cut" if _cut(c) else "wall"] += 1


func _floor(st: SurfaceTool, c: Vector2i, kind: String) -> void:
	var col := _shade(float(dark[c]))
	var name := GameDungeonArt.floor_kind(space, c.x, c.y)
	if kind == "exit":
		name = "exit"
	var stair := GameDungeonFloors.look_of(space, kind)   # a dungeon of several floors: its stairs, and the way out at the bottom
	if stair != "":
		name = stair
	var x := float(c.x)
	var z := float(c.y)
	view._tquad(st, [Vector3(x, 0, z), Vector3(x + 1, 0, z), Vector3(x + 1, 0, z + 1), Vector3(x, 0, z + 1)], view._corners(uv(name)), Vector3.UP, col)
	faces["floor"] += 1
	if stair != "":
		_kerb(st, c, uv("white"), col * Color.html(str(GameDungeonFloors.data()["look"][stair]["palette"]["s"])))
	if kind in ["door", "locked"]:
		var wall_h := float(setting("wall_tiles"))
		var along_x := str(cells.get(_k(c.x - 1, c.y), "")) == "wall" or str(cells.get(_k(c.x + 1, c.y), "")) == "wall"
		var lin := float(setting("lintel"))
		var lo := Vector3(x, lin, z + 0.25) if along_x else Vector3(x + 0.25, lin, z)
		var hi := Vector3(x + 1, wall_h, z + 0.75) if along_x else Vector3(x + 0.75, wall_h, z + 1)
		if not _cut(c):
			view._tbox(st, lo, hi, uv("wall_face"), col)
		faces["door"] += 1
		if kind == "locked":   # the shut door: its leaf across the doorway and the padlock on it
			var t := float(setting("leaf_depth")) * 0.5
			var top := lin if not _cut(c) else float(setting("stub_tiles")) + 0.6
			var llo := Vector3(x, 0, z + 0.5 - t) if along_x else Vector3(x + 0.5 - t, 0, z)
			var lhi := Vector3(x + 1, top, z + 0.5 + t) if along_x else Vector3(x + 0.5 + t, top, z + 1)
			view._tbox(st, llo, lhi, uv("door"), col)
			view._card(st, Vector3(x + 0.5, top * 0.35, z + 0.5 + (t + 0.03) * float(view.camera_side().y)), 0.5, uv("lock"), col)
			solids[c] = [Vector3(0.0, top, 0.0)]


## The low stone rim round three sides of a stair (open to the south, or the way the camera is), so that it reads as a hole in the floor.
func _kerb(st: SurfaceTool, c: Vector2i, r: Rect2, col: Color) -> void:
	var h := float(GameDungeonFloors.setting("kerb"))
	var t := 0.1
	var x := float(c.x)
	var z := float(c.y)
	var far := z if view.camera_side().y > 0 else z + 1.0 - t
	view._tbox(st, Vector3(x, 0, z), Vector3(x + t, h, z + 1), r, col)
	view._tbox(st, Vector3(x + 1 - t, 0, z), Vector3(x + 1, h, z + 1), r, col)
	view._tbox(st, Vector3(x + t, 0, far), Vector3(x + 1 - t, h, far + t), r, col)


## The props, containers, found traps and features on the cells drawn.
func _things(st: SurfaceTool) -> void:
	var pd: Dictionary = setting("props")
	var lift := float(setting("lift"))
	var defs: Dictionary = GameDungeonArt.theme(space).get("propdefs", {})
	var props := GameDungeonArt.props(space)
	for k in props:
		var c := GameInterior._parse(str(k))
		if not drawn.has(c):
			continue
		var name := str(props[k])
		var x := float(c.x)
		var z := float(c.y)
		var col := _shade(float(dark[c]))
		faces["thing"] += 1
		if (pd["wall"] as Dictionary).has(name) or bool(defs.get(name, {}).get("on_wall", false)):
			# on the face of the wall north of the room (only a wall standing whole: a stub has no face to hang it on; a light is shown on the stub's top)
			var w: Array = pd["wall"].get(name, [1.4, 0.8])
			if _cut(c):
				if view.camera_side().y < 0 and float(defs.get(name, {}).get("light", 0.0)) > 0.0:   # (the view is turned: this wall is the near one now)
					_flat(st, c, uv(name), _wall_h(c) + lift, col)
				continue
			var mid := float(w[0])
			var sz := float(w[1])
			var fc := _shade(float(dark.get(c + Vector2i(0, 1), dark[c])))
			view._vface(st, Vector2i(0, 1), x + 0.5 - sz * 0.5, z + 1.02, x + 0.5 + sz * 0.5, z + 1.02, mid - sz * 0.5, mid + sz * 0.5, uv(name), fc)
		elif name in pd["flat"]:
			_flat(st, c, uv(name), lift, col)
		elif (pd["blocks"] as Dictionary).has(name):
			var b: Array = pd["blocks"][name]
			var half := float(b[0]) * 0.5
			_block(st, Vector3(x + 0.5 - half, 0, z + 0.5 - half), Vector3(x + 0.5 + half, float(b[1]), z + 0.5 + half), uv(name), col)
			solids[c] = [Vector3(0.0, float(b[1]), 0.0)]
		else:
			var h := float(pd["cards"].get(name, 1.0))
			view._card(st, Vector3(x + 0.5, 0.0, z + 0.55), h, uv(name), col)
			if bool(defs.get(name, {}).get("solid", false)):
				solids[c] = [Vector3(0.0, h, 0.0)]
	var lay := GameDungeons.layout(space)
	var cd: Dictionary = setting("containers")
	for ct in lay.get("containers", []):
		var c := Vector2i(int(ct["x"]), int(ct["z"]))
		if not drawn.has(c):
			continue
		var kind := str(ct["kind"])
		var name := kind + ("_open" if GameDungeons.container_open(d, space, str(ct["id"])) else "")
		containers_shown[str(ct["id"])] = name
		var col := _shade(float(dark[c]))
		var spec: Dictionary = cd.get(kind, {"card": 0.8})
		var x := float(c.x) + 0.5
		var z := float(c.y) + 0.5
		if spec.has("box"):
			var b: Array = spec["box"]
			var hx := float(b[0]) * 0.5
			var hz := float(b[2]) * 0.5
			var h := float(b[1])
			_block(st, Vector3(x - hx, 0, z - hz), Vector3(x + hx, h, z + hz), uv(name), col)
			solids[c] = [Vector3(0.0, h, 0.0)]
		else:
			view._card(st, Vector3(x, 0.0, z + 0.05), float(spec["card"]), uv(name), col)
			solids[c] = [Vector3(0.0, float(spec["card"]), 0.0)]
		faces["thing"] += 1
	for t in lay.get("traps", []):
		var c := Vector2i(int(t["x"]), int(t["z"]))
		if not drawn.has(c) or not GameDungeons.trap_shown(d, space, str(t["id"])):
			continue   # hidden until found
		traps_shown.append(str(t["id"]))
		_flat(st, c, uv("trap_sprung"), float(setting("trap_lift")), _shade(float(dark[c])))
		faces["thing"] += 1


## A picture laid flat on a cell's floor, `lift` up.
func _flat(st: SurfaceTool, c: Vector2i, r: Rect2, lift: float, col: Color) -> void:
	var x := float(c.x)
	var z := float(c.y)
	view._tquad(st, [Vector3(x, lift, z), Vector3(x + 1, lift, z), Vector3(x + 1, lift, z + 1), Vector3(x, lift, z + 1)], view._corners(r), Vector3.UP, col)


## A block of a glyph: its top the glyph, its sides the glyph a tile of height at a time (the bottom rows for a low one).
func _block(st: SurfaceTool, lo: Vector3, hi: Vector3, r: Rect2, col: Color) -> void:
	view._box_top(st, lo, hi, r, col)
	for s in SIDES:
		var y0 := lo.y
		while y0 < hi.y - 0.001:
			var y1 := minf(hi.y, y0 + 1.0)
			view._box_side(st, lo, hi, s, y0, y1, _rows(r, 1.0 - (y1 - y0), 1.0), col * Color(0.85, 0.85, 0.85) if s.x != 0 else col)
			y0 = y1


## The free cells along a room's two far walls (north and west for the camera in the south-east: a whole wall with nothing hung on it, both
## seen by the camera, its floor cell plain floor away from a door) and
## the plain floor cells of the room with nothing on them, each sorted by a hash of the dungeon, the room and the cell.
func _spots(room: Dictionary) -> Dictionary:
	var rect: Array = room["rect"]
	var props := GameDungeonArt.props(space)
	var lay := GameDungeons.layout(space)
	var place := GameDungeons.place_of(space)
	var near_door := {}
	for k in cells:
		if str(cells[k]) in ["door", "exit", "locked", "stairs_down", "way_out"]:
			var p := GameInterior._parse(str(k))
			for a in AROUND + [Vector2i.ZERO]:
				near_door[p + a] = true
	var to: Vector2i = view.camera_side()
	var far_z := 0 if to.y > 0 else int(rect[3]) - 1   # the room's row and column along its far walls
	var far_x := 0 if to.x > 0 else int(rect[2]) - 1
	var wall: Array = []
	var west: Array = []
	var flr: Array = []
	for dz in int(rect[3]):
		for dx in int(rect[2]):
			var c := Vector2i(int(rect[0]) + dx, int(rect[1]) + dz)
			if str(cells.get(_k(c.x, c.y), "")) != "floor" or near_door.has(c) or props.has(_k(c.x, c.y)) or lay["reserved"].has(_k(c.x, c.y)):
				continue
			flr.append(c)
			var w := c - Vector2i(0, to.y)
			if dz == far_z and str(cells.get(_k(w.x, w.y), "")) == "wall" and not props.has(_k(w.x, w.y)) and not _cut(w):
				wall.append(c)
			var ww := c - Vector2i(to.x, 0)
			if dx == far_x and str(cells.get(_k(ww.x, ww.y), "")) == "wall" and not props.has(_k(ww.x, ww.y)) and not _cut(ww):
				west.append(c)
	var by := func(a: Vector2i, b: Vector2i) -> bool: return GameDungeons._hash([place, room["id"], "set", a.x, a.y]) < GameDungeons._hash([place, room["id"], "set", b.x, b.y])
	wall.sort_custom(by)
	west.sort_custom(by)
	flr.sort_custom(by)
	var on_walls: Array = []   # [floor cell, the way its picture faces]: the north or south wall's face first, then the west or east wall's
	for c in wall:
		on_walls.append([c, Vector2i(0, to.y)])
	for c in west:
		on_walls.append([c, Vector2i(to.x, 0)])
	return {"wall": on_walls, "floor": flr}


## The set pieces of each room drawn, by its role.
func _set_pieces(st: SurfaceTool, wst: SurfaceTool) -> void:
	var roles: Dictionary = setting("roles")
	for room in _rooms:
		if not known.has(str(room["id"])):
			continue
		var spots := _spots(room)
		var rect: Array = room["rect"]
		for p in roles.get(str(room.get("role", "")), []):
			var mount := str(p["mount"])
			if mount == "wall":
				for i in mini(int(p["count"]), (spots["wall"] as Array).size()):
					var c: Vector2i = spots["wall"][i][0]
					var side: Vector2i = spots["wall"][i][1]
					var sz := float(p["tiles"])
					var wd := minf(sz, 1.4) * 0.5
					var col := _shade(float(dark.get(c, 0.0)))
					if side.x == 0:   # on the north wall's face (the south wall's, seen from the north)
						var x := float(c.x) + 0.5
						var fz := float(c.y) + (0.03 if side.y > 0 else 0.97)
						view._vface(st, side, x - wd, fz, x + wd, fz, 0.0, sz, uv("set_" + str(p["glyph"])), col)
					else:   # on the west wall's face (or the east wall's)
						var z := float(c.y) + 0.5
						var fx := float(c.x) + (0.03 if side.x > 0 else 0.97)
						view._vface(st, side, fx, z - wd, fx, z + wd, 0.0, sz, uv("set_" + str(p["glyph"])), col * Color(0.85, 0.85, 0.85))
					faces["set"] += 1
			elif mount == "floor":
				var free: Array = spots["floor"]
				for i in mini(int(p["count"]), free.size()):
					var c: Vector2i = free.pop_front()   # each piece on a cell of its own (the room's pieces share the list)
					_flat(st, c, uv("set_" + str(p["glyph"])), float(setting("lift")) * 0.66, _shade(float(dark.get(c, 0.0))))
					faces["set"] += 1
			elif mount == "bars":   # an iron grill before the far wall (the north one, or the south one seen from the north), across the whole room
				var gap := float(p["gap"])
				var h := float(p["tiles"])
				var from_n: bool = view.camera_side().y > 0
				var bar_row := int(rect[1]) if from_n else int(rect[1]) + int(rect[3]) - 1
				var z := float(rect[1]) + 0.12 if from_n else float(int(rect[1]) + int(rect[3])) - 0.12
				var x := float(rect[0]) + gap * 0.5
				var ic := _rgb(p["color"])
				while x < float(rect[0]) + float(rect[2]):
					var c := Vector2i(floori(x), bar_row)
					var col := ic * _shade(float(dark.get(c, 0.0)))
					view._tbox(st, Vector3(x - 0.03, 0, z - 0.03), Vector3(x + 0.03, h, z + 0.03), uv("white"), col)
					x += gap
				var mc := ic * _shade(float(dark.get(Vector2i(int(rect[0]), bar_row), 0.0)))
				for y in [h * 0.5, h - 0.08]:
					view._tbox(st, Vector3(float(rect[0]), y - 0.04, z - 0.04), Vector3(float(rect[0]) + float(rect[2]), y + 0.04, z + 0.04), uv("white"), mc)
				faces["set"] += 1
			elif mount == "pool":   # shallow water over the room's middle
				var ins := int(p["inset"])
				var lift := float(p["lift"])
				var wc := _rgb(p["color"])
				for dz in range(ins, int(rect[3]) - ins):
					for dx in range(ins, int(rect[2]) - ins):
						var c := Vector2i(int(rect[0]) + dx, int(rect[1]) + dz)
						var x := float(c.x)
						var z := float(c.y)
						var s := _shade(float(dark.get(c, 0.0)))
						view._quad(wst, Vector3(x, lift, z), Vector3(x + 1, lift, z), Vector3(x + 1, lift, z + 1), Vector3(x, lift, z + 1), Vector3.UP, Color(wc.r * s.r, wc.g * s.g, wc.b * s.b, wc.a))
				faces["set"] += 1


# ---------------------------------------------------------------- light

## The halos of the shining props drawn and of the way out (built with the room).
func _halos() -> void:
	var ld: Dictionary = setting("lights")
	var col := _rgb(ld["colors"].get(GameDungeonArt.theme_id(space), ld["heir_color"]))
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 0
	var right: Vector3 = view.side_basis.x
	var up: Vector3 = view.side_basis.y
	var list: Array = []
	for s in _sources:
		list.append([Vector3(float(s["x"]) + 0.5, float(ld["height"]) * 0.6, float(s["z"]) + 0.5), float(s["r"]) * float(ld["halo_tiles"]) / 4.0, col * float(ld["halo_alpha"])])
	var e := GameInterior.entry()
	if GameDungeonFloors.floor_of(space) > 1:   # (the daylight of a lower floor is the way out at the bottom; its way in is a stair)
		e = GameDungeonFloors.stairs(space)["out"]
	if drawn.has(e):
		var ex: Dictionary = setting("exit")
		list.append([Vector3(float(e.x) + 0.5, 0.6, float(e.y) + 0.5), float(ex["halo_tiles"]) * 0.5, _rgb(ex["color"]) * float(ex["alpha"])])
	for h in list:
		var p: Vector3 = h[0]
		var r := float(h[1])
		var c: Color = h[2]
		c.a = 1.0
		var v := [p - right * r + up * r, p + right * r + up * r, p + right * r - up * r, p - right * r - up * r]
		var uvs := [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]
		st.set_color(c)
		st.set_normal(-view.side_basis.z)
		for i in [0, 1, 2, 0, 2, 3]:
			st.set_uv(uvs[i])
			st.add_vertex(v[i])
		n += 1
	halo.mesh = st.commit() if n > 0 else null
	halo.set_meta("halos", n)


## How many halos are drawn (tests).
func halos() -> int:
	return int(halo.get_meta("halos", 0))


## How many real lights shine (tests).
func lights_on() -> int:
	return _lit


## The real lights: the heir's lamp first, then the shining props nearest the heir, up to the preset's light cap; a flicker only with
## motion on (WorldLook.clock is still with reduced motion).
func _lamps(drawn_at: Vector2) -> void:
	var ld: Dictionary = setting("lights")
	var pf: Dictionary = view._perf
	var cap := int(pf.get("light_cap", 0)) if bool(pf.get("lights", false)) and bool(view.setting("lights")["enabled"]) else 0
	var th := GameDungeonArt.theme(space)
	var want: Array = []
	if cap > 0 and not th.is_empty():
		want.append({"pos": Vector3(drawn_at.x, float(ld["height"]), drawn_at.y), "r": float(th["light"]["radius"]) + GameFieldSpells.light_tiles(d), "color": _rgb(ld["heir_color"]), "energy": float(ld["heir_energy"])})
		var near := _sources.duplicate()
		near.sort_custom(func(a, b): return Vector2(float(a["x"]) + 0.5, float(a["z"]) + 0.5).distance_squared_to(drawn_at) < Vector2(float(b["x"]) + 0.5, float(b["z"]) + 0.5).distance_squared_to(drawn_at))
		var col := _rgb(ld["colors"].get(GameDungeonArt.theme_id(space), ld["heir_color"]))
		for s in near.slice(0, cap - 1):
			want.append({"pos": Vector3(float(s["x"]) + 0.5, float(ld["height"]) * 0.8, float(s["z"]) + 0.5), "r": float(s["r"]), "color": col, "energy": 1.0})
	while lamps.size() < want.size():
		var o := OmniLight3D.new()
		o.name = "Lamp%d" % lamps.size()
		o.shadow_enabled = false
		add_child(o)
		lamps.append(o)
	var t := WorldLook.clock()
	_lit = 0
	for i in lamps.size():
		var o: OmniLight3D = lamps[i]
		if i >= want.size():
			o.visible = false
			continue
		var w: Dictionary = want[i]
		var p: Vector3 = w["pos"]
		o.visible = true
		o.position = p
		o.light_color = w["color"]
		o.light_energy = float(ld["energy"]) * float(w["energy"]) * (1.0 + float(ld["flicker"]) * sin(t * 9.0 + float(i) * 1.7))
		o.omni_range = float(w["r"]) * float(ld["range_mult"])
		_lit += 1


# ---------------------------------------------------------------- the check

static func validate() -> Array:
	var bad: Array = []
	var dat := data()
	for k in ["wall_tiles", "stub_tiles", "lintel", "leaf_depth", "lift", "trap_lift", "look_light", "max_lights"]:
		if float(dat.get(k, 0.0)) <= 0.0:
			bad.append("dungeon3d.json: %s must be above 0" % k)
	if float(dat.get("wall_tiles", 0.0)) < 2.0:
		bad.append("dungeon3d.json: wall_tiles is at least two tiles (a person is two)")
	if float(dat.get("stub_tiles", 0.0)) >= float(dat.get("wall_tiles", 0.0)):
		bad.append("dungeon3d.json: stub_tiles must be lower than wall_tiles")
	if float(dat.get("lintel", 0.0)) >= float(dat.get("wall_tiles", 0.0)):
		bad.append("dungeon3d.json: lintel must be lower than wall_tiles")
	for k in ["props", "containers", "roles", "glyphs", "lights", "exit"]:
		if typeof(dat.get(k)) != TYPE_DICTIONARY:
			bad.append("dungeon3d.json: %s is missing" % k)
	if not bad.is_empty():
		return bad
	var pd: Dictionary = dat["props"]
	for k in ["blocks", "cards", "wall"]:
		if typeof(pd.get(k)) != TYPE_DICTIONARY:
			bad.append("dungeon3d.json: props.%s is missing" % k)
	if typeof(pd.get("flat")) != TYPE_ARRAY:
		bad.append("dungeon3d.json: props.flat is missing")
	if not bad.is_empty():
		return bad
	# every prop of every theme is drawn one way, and only one
	for tid in GameDungeonArt.data()["themes"]:
		for prop in GameDungeonArt.data()["themes"][tid].get("propdefs", {}):
			var ways := 0
			for w in ["blocks", "cards", "wall"]:
				if (pd[w] as Dictionary).has(prop):
					ways += 1
			if prop in pd["flat"]:
				ways += 1
			if ways != 1:
				bad.append("dungeon3d.json: the prop '%s' of the theme '%s' must be in exactly one of props.flat, blocks, cards and wall (it is in %d)" % [prop, tid, ways])
			if bool(GameDungeonArt.data()["themes"][tid]["propdefs"][prop].get("on_wall", false)) and not (pd["wall"] as Dictionary).has(prop):
				bad.append("dungeon3d.json: the prop '%s' hangs on a wall, so it belongs in props.wall" % prop)
	for b in pd["blocks"]:
		var v: Variant = pd["blocks"][b]
		if typeof(v) != TYPE_ARRAY or (v as Array).size() != 2 or float(v[0]) <= 0.0 or float(v[0]) > 1.0 or float(v[1]) <= 0.0:
			bad.append("dungeon3d.json: props.blocks.%s needs [width up to a tile, height above 0]" % b)
	for c in pd["cards"]:
		if float(pd["cards"][c]) <= 0.0:
			bad.append("dungeon3d.json: props.cards.%s must be above 0 tiles" % c)
	for w in pd["wall"]:
		var v: Variant = pd["wall"][w]
		if typeof(v) != TYPE_ARRAY or (v as Array).size() != 2 or float(v[1]) <= 0.0 or float(v[0]) - float(v[1]) * 0.5 < 0.0 or float(v[0]) + float(v[1]) * 0.5 > float(dat["wall_tiles"]):
			bad.append("dungeon3d.json: props.wall.%s needs [middle, size] that fits on the wall" % w)
	# every container kind has a shape
	for g in GameDungeonArt.data()["shared"]["containers"]:
		if str(g).ends_with("_open"):
			continue
		var spec: Variant = dat["containers"].get(g)
		if typeof(spec) != TYPE_DICTIONARY:
			bad.append("dungeon3d.json: containers has no shape for '%s'" % g)
		elif spec.has("box"):
			var b: Array = spec["box"]
			if b.size() != 3 or float(b[0]) <= 0.0 or float(b[0]) > 1.0 or float(b[1]) <= 0.0 or float(b[2]) <= 0.0 or float(b[2]) > 1.0:
				bad.append("dungeon3d.json: containers.%s.box needs [width, height, depth], each above 0 and within a tile" % g)
		elif float(spec.get("card", 0.0)) <= 0.0:
			bad.append("dungeon3d.json: containers.%s needs a box or a card above 0 tiles" % g)
	# the set pieces' pictures
	for g in dat["glyphs"]:
		var gl: Variant = dat["glyphs"][g]
		if typeof(gl) != TYPE_DICTIONARY or typeof(gl.get("rows")) != TYPE_ARRAY or typeof(gl.get("palette")) != TYPE_DICTIONARY:
			bad.append("dungeon3d.json: glyphs.%s needs rows and a palette" % g)
			continue
		var rows: Array = gl["rows"]
		if rows.size() != 8:
			bad.append("dungeon3d.json: glyphs.%s needs 8 rows" % g)
		for r in rows:
			if str(r).length() != 8:
				bad.append("dungeon3d.json: glyphs.%s needs rows of 8" % g)
				break
			for i in str(r).length():
				var ch := str(r).substr(i, 1)
				if ch != "." and not (gl["palette"] as Dictionary).has(ch):
					bad.append("dungeon3d.json: glyphs.%s uses '%s', which its palette lacks" % [g, ch])
		for ch in gl["palette"]:
			if not Color.html_is_valid(str(gl["palette"][ch])):
				bad.append("dungeon3d.json: glyphs.%s's colour '%s' is not #rrggbb" % [g, ch])
	# every role a dungeon's room has, and only known mounts
	var used := {}
	for id in GameDungeons.dungeon_ids():
		for r in GameSpaces.rooms("world/" + str(id)):
			used[str(r.get("role", ""))] = true
	for role in used:
		if not (dat["roles"] as Dictionary).has(role):
			bad.append("dungeon3d.json: roles has no set pieces for the room role '%s'" % role)
	for role in dat["roles"]:
		for p in dat["roles"][role]:
			var m := str(p.get("mount", ""))
			if m not in MOUNTS:
				bad.append("dungeon3d.json: roles.%s has a piece with mount '%s' (%s)" % [role, m, ", ".join(MOUNTS)])
				continue
			if m in ["wall", "floor"]:
				if not (dat["glyphs"] as Dictionary).has(str(p.get("glyph", ""))):
					bad.append("dungeon3d.json: roles.%s names the glyph '%s', which glyphs lacks" % [role, p.get("glyph", "")])
				if int(p.get("count", 0)) < 1:
					bad.append("dungeon3d.json: roles.%s's %s piece needs a count of 1 or more" % [role, m])
			if m in ["wall", "bars"] and (float(p.get("tiles", 0.0)) <= 0.0 or float(p.get("tiles", 0.0)) > float(dat["wall_tiles"])):
				bad.append("dungeon3d.json: roles.%s's %s piece needs tiles above 0, no taller than the wall" % [role, m])
			if m == "bars" and (float(p.get("gap", 0.0)) < 0.1 or (p.get("color", []) as Array).size() != 3):
				bad.append("dungeon3d.json: roles.%s's bars need a gap of 0.1 or more and an [r, g, b] colour" % role)
			if m == "pool" and (int(p.get("inset", -1)) < 0 or (p.get("color", []) as Array).size() != 4 or float(p.get("lift", 0.0)) <= 0.0):
				bad.append("dungeon3d.json: roles.%s's pool needs an inset of 0 or more, a lift above 0 and an [r, g, b, a] colour" % role)
	var ld: Dictionary = dat["lights"]
	for k in ["energy", "range_mult", "height", "flicker", "heir_color", "heir_energy", "halo_tiles", "halo_alpha", "colors"]:
		if not ld.has(k):
			bad.append("dungeon3d.json: lights.%s is missing" % k)
	if ld.has("colors"):
		for tid in GameDungeonArt.data()["themes"]:
			if not (ld["colors"] as Dictionary).has(tid):
				bad.append("dungeon3d.json: lights.colors has no colour for the theme '%s'" % tid)
	for id in GameDungeons.dungeon_ids():
		var n := GameDungeonArt.lights("world/" + str(id)).size()
		if n > int(dat["max_lights"]):
			bad.append("dungeon3d.json: the dungeon '%s' has %d shining props, more than max_lights (%d)" % [id, n, int(dat["max_lights"])])
	return bad
