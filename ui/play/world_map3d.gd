## The world map in 2.5D (rendering only; data/art/worldmap3d.json): when the Graphics setting World view is 2.5D the world map panel
## shows the world as a small relief model in place of the flat picture. GameWorldMap's grid is one column a cell (its top the cell's
## GameWorldGen.height_at, the sea flat at the sea level), drawn into a SubViewport by an orthographic camera looking north and down.
## A pixel of it covers a whole number of the screen's own pixels and lies on them (`fit`), whatever the window's size: a picture sized by
## the 1280 by 720 layout is stretched with it, and showed a 2560 by 1440 screen the model in blocks of 4 by 4. The towns, cities and places, found landmarks, the pin's flag and
## the heir's dot stand on it as billboards, the family's place has a ring on the ground and the known roads are lines over the columns.
##
## The zoom and pan are the flat map's (GameMapView), so the keys, the wheel, the drag and the pinch work as before; `project` says where a
## point of the model shows on the panel, so the panel keeps its hit tests in 2D (a marker is hit where its billboard is drawn), and
## `tile_at` follows a point back along the camera's ray to the column it shows. Nothing here draws a die or changes the dynasty.
extends Node

const UiSettings := preload("res://ui/play/ui_settings.gd")
const GraphicsSettings := preload("res://ui/play/graphics_settings.gd")

static var _cache: Dictionary = {}

var d: GameDynasty
var heir_tile := GameWorldGen.NOWHERE
var heir_out := GameWorldGen.NOWHERE   # where the heir stands when out in the far world (no place of the home map is then ringed)
var n := 0                        # cells a side
var tops := PackedFloat32Array()  # each cell's top (world y), row by row
var max_top := 0.0
var pitch := 52.0
var viewport: SubViewport
var camera: Camera3D
var world: Node3D
var terrain: MeshInstance3D
var roads: MeshInstance3D
var marks: Node3D                 # the billboards
var ring: Sprite3D
var size := Vector2(2, 2)         # the panel's picture, in screen pixels
var ppu := 1.0                    # screen pixels a world unit
var focus := Vector3.ZERO         # the world point at the middle of the picture
var basis := Basis.IDENTITY
var vp_size := Vector2i(2, 2)
var pixel_scale := 1.0            # layout pixels a pixel of the model's picture covers (the screen's own: `real_px`)
var real_px := 1                  # the same in the screen's own pixels: always whole
var icon_px := 1                  # pixels of the model's picture an icon's pixel covers: whole, so the icons stay crisp and as large as they were
var stretch := 1.0                # the screen's own pixels a layout pixel covers
var _nudge := Vector2.ZERO        # what brings the picture's corner onto a whole pixel of the screen (layout pixels, under one of its own)
var _sig := ""                    # what the view was last set from
var _marks_sig := ""
var _stand: Array = []            # the scale and tilt the billboards were made for
var _textures: Dictionary = {}
var _pin := GameWorldGen.NOWHERE      # the pin's tile the billboards were last placed for


static func data() -> Dictionary:
	if _cache.is_empty():
		_cache = GameData.load_json("res://data/art/worldmap3d.json")
	return _cache


static func setting(key: String) -> Variant:
	return data()[key]


## Whether the map is drawn in 2.5D: the Graphics setting World view.
static func wanted() -> bool:
	return GraphicsSettings.world_view() == "25d"


static func _rgb(a: Variant) -> Color:
	return Color(float(a[0]), float(a[1]), float(a[2]))


## The camera's turn: looking north, pitched down (Godot's YXZ order, as the world view's basis_of).
static func basis_of(pitch_deg: float) -> Basis:
	return Basis.from_euler(Vector3(deg_to_rad(-pitch_deg), 0.0, 0.0))


## The world y of a GameWorldGen height, measured from the sea level.
static func y_of(h: float) -> float:
	return (h - float(GameWorldGen.setting("sea_level"))) * float(setting("height_unit"))


## The tiles one side of the model spans (the map's cells times their step).
static func span() -> float:
	return float(GameWorldMap.cells() * int(GameWorldMap.setting("step")))


## One cell of the model: {top (world y), kind (the grid's), color, height}. A pure function of the seed and the cell.
static func column(seed_value: int, cx: int, cz: int, kind: String) -> Dictionary:
	var t := GameWorldMap.tile_of(cx, cz)
	return look_of(GameWorldGen._surface(seed_value, t.x, t.y), kind, hash([seed_value, cx, cz, "map3d"]))


## The same from the surface of its middle tile ([biome, height, body, lake depth]) and a hash of the cell. Reads the data alone, so a worker
## thread may ask it.
static func look_of(s: Array, kind: String, jit: int) -> Dictionary:
	var h := int(s[1])
	var sea := int(GameWorldGen.setting("sea_level"))
	var stepq := maxi(1, int(setting("height_step")))
	var colors: Dictionary = GameSandbox.data()["tiles"]["colors"]
	var look := kind
	var top := 0.0
	if kind == "water":
		var level := maxi(sea, h + int(s[3]))   # the sea's level, or a lake's banks
		top = maxf(0.0, y_of(float(floori(float(level) / stepq) * stepq)))
		if str(s[2]) == "sea" and h <= sea - int(setting("deep_depth")) and colors.has("deep"):
			look = "deep"
	else:
		top = maxf(float(setting("shore_lift")), y_of(float(floori(float(h) / stepq) * stepq)))
		if h >= int(setting("snow_height")) and colors.has("snow"):
			look = "snow"
	var c: Array = colors.get(look, [0.3, 0.3, 0.3])
	var col := Color(float(c[0]), float(c[1]), float(c[2]))
	if kind != "water":
		col = col.lightened(float(setting("alt_gain")) * clampf(float(h - sea) / float(setting("alt_span")), 0.0, 1.0))
		var j := (float(absi(jit) % 1000) / 1000.0 - 0.5) * 2.0 * float(setting("jitter"))
		col = Color(clampf(col.r + j, 0, 1), clampf(col.g + j, 0, 1), clampf(col.b + j, 0, 1))
	return {"top": top, "kind": kind, "look": look, "color": col, "height": h}


## A picture made from an icon's rows: one pixel a character, '.' clear.
static func icon_image(id: String) -> Image:
	var rows: Array = setting("icons")[id]
	var pal: Dictionary = setting("palette")
	var w := str(rows[0]).length()
	var img := Image.create(w, rows.size(), false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	for y in rows.size():
		var r := str(rows[y])
		for x in r.length():
			var ch := r[x]
			if ch != ".":
				img.set_pixel(x, y, _rgb(pal[ch]))
	return img


# ---------------------------------------------------------------- set up

func setup(dyn: GameDynasty, heir: Vector2i) -> void:
	d = dyn
	heir_tile = heir if GameWorldGen.in_home(heir.x, heir.y) else GameWorldGen.NOWHERE
	heir_out = heir if GameWorldMap.heir_away(heir) else GameWorldGen.NOWHERE
	name = "Map3D"
	pitch = float(setting("pitch"))
	n = GameWorldMap.cells()
	viewport = SubViewport.new()
	viewport.name = "Viewport"
	viewport.own_world_3d = true
	viewport.transparent_bg = false
	viewport.msaa_3d = Viewport.MSAA_DISABLED
	viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	viewport.size = vp_size
	add_child(viewport)
	world = Node3D.new()
	world.name = "World"
	viewport.add_child(world)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = _rgb(setting("background"))
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	var l: Dictionary = setting("light")
	env.ambient_light_color = _rgb(l["ambient_color"])
	env.ambient_light_energy = float(l["ambient"])
	var we := WorldEnvironment.new()
	we.environment = env
	world.add_child(we)
	camera = Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.keep_aspect = Camera3D.KEEP_HEIGHT
	camera.near = 1.0
	camera.far = float(setting("far"))
	world.add_child(camera)
	camera.current = true
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(float(l["sun_pitch"]), float(l["sun_yaw"]), 0.0)
	sun.light_energy = float(l["energy"])
	sun.light_color = _rgb(l["sun_color"])
	sun.shadow_enabled = false
	world.add_child(sun)
	terrain = MeshInstance3D.new()
	terrain.name = "Terrain"
	world.add_child(terrain)
	roads = MeshInstance3D.new()
	roads.name = "Roads"
	world.add_child(roads)
	marks = Node3D.new()
	marks.name = "Marks"
	world.add_child(marks)
	fine_model = Node3D.new()
	fine_model.name = "Fine"
	fine_model.visible = false
	world.add_child(fine_model)
	if _fine_kept():   # (made when the map was open before: at once)
		_show_fine()
	else:
		_build_terrain()
		_build_roads()


func _ready() -> void:
	set_process(not fine and not _fine_off and GameChunkStream.effective() == GameChunkStream.Mode.THREADED)   # (only while there is a finer model to make)


## The columns as one mesh: a top for every cell and a side wherever the neighbour is lower (the edge of the model goes down to `base_y`).
func _build_terrain() -> void:
	var grid := GameWorldMap.grid(d)
	tops.resize(n * n)
	var cols: Array = []
	max_top = 0.0
	for cz in n:
		for cx in n:
			var c := column(d.seed_value, cx, cz, str(grid[cz][cx]))
			tops[cz * n + cx] = float(c["top"])
			cols.append(c["color"])
			max_top = maxf(max_top, float(c["top"]))
	var arrays := _columns_mesh(Rect2i(0, 0, n, n), n, float(GameWorldMap.setting("step")), tops, cols, Rect2i(0, 0, n, n))
	terrain.mesh = _mesh_of(arrays)


## The mesh arrays of the columns of `cells` (of a model `side` cells a side, `step` tiles each), whose tops and colours are given for the
## cells of `given`, row by row: `cells` and those round them, for the sides. Reads the data alone (a worker thread may ask it).
static func _columns_mesh(cells: Rect2i, side: int, step: float, tops_in: PackedFloat32Array, cols: Array, given: Rect2i) -> Array:
	var base := float(setting("base_y"))
	var shade := float(setting("side_shade"))
	var v := PackedVector3Array()
	var nm := PackedVector3Array()
	var cl := PackedColorArray()
	var w := given.size.x
	for cz in range(cells.position.y, cells.end.y):
		for cx in range(cells.position.x, cells.end.x):
			var here := (cz - given.position.y) * w + cx - given.position.x
			var y := tops_in[here]
			var col: Color = cols[here]
			var x0 := cx * step
			var x1 := x0 + step
			var z0 := cz * step
			var z1 := z0 + step
			_quad(v, nm, cl, Vector3(x0, y, z0), Vector3(x1, y, z0), Vector3(x1, y, z1), Vector3(x0, y, z1), Vector3.UP, col)
			var dark := col.darkened(1.0 - shade)
			for s in [[Vector2i(0, 1), Vector3(x0, 0, z1), Vector3(x1, 0, z1), Vector3.BACK], [Vector2i(0, -1), Vector3(x0, 0, z0), Vector3(x1, 0, z0), Vector3.FORWARD],
					[Vector2i(1, 0), Vector3(x1, 0, z0), Vector3(x1, 0, z1), Vector3.RIGHT], [Vector2i(-1, 0), Vector3(x0, 0, z0), Vector3(x0, 0, z1), Vector3.LEFT]]:
				var o: Vector2i = s[0]
				var nx := cx + o.x
				var nz := cz + o.y
				var low := base if nx < 0 or nz < 0 or nx >= side or nz >= side else tops_in[(nz - given.position.y) * w + nx - given.position.x]
				if low >= y:
					continue
				var a: Vector3 = s[1]
				var b: Vector3 = s[2]
				_quad(v, nm, cl, Vector3(a.x, y, a.z), Vector3(b.x, y, b.z), Vector3(b.x, low, b.z), Vector3(a.x, low, a.z), s[3], dark)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = v
	arrays[Mesh.ARRAY_NORMAL] = nm
	arrays[Mesh.ARRAY_COLOR] = cl
	return arrays


static func _mesh_of(arrays: Array) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 1.0
	mat.metallic_specular = 0.0
	mesh.surface_set_material(0, mat)
	return mesh


# ---------------------------------------------------------------- the finer model
# The grid's cell is 8 tiles, 13 pixels a side on a 2560 by 1440 screen: with it alone the coasts are great steps however finely the model is
# drawn. So a computer makes the model again with `fine_split` columns to a cell's side, on worker threads (GameChunkStream.side) while the map is
# already up, and shows it in place of the first when the whole of it is there. It is kept, so the map opens with it from then on.

const FINE_PATCH := 16            # columns a side of the piece of the model a worker makes at a time
const FINE_JOBS := 3              # pieces on workers at once
const FINE_TAKES := 2             # pieces taken in a frame

static var _fine: Dictionary = {} # {key (what it was made for), rev, tops, made: piece -> ArrayMesh, high}

var fine := false                 # the finer model is shown
var fine_model: Node3D
var _fine_jobs: Dictionary = {}   # piece (Vector2i) -> its job
var _fine_off := false            # nothing (more) to make


static func fine_step() -> float:
	return float(GameWorldMap.setting("step")) / float(setting("fine_split"))


static func fine_cells() -> int:
	return GameWorldMap.cells() * int(setting("fine_split"))


static func fine_pieces() -> int:
	return ceili(float(fine_cells()) / FINE_PATCH)


## One piece of the finer model: [its columns' tops, its mesh's arrays], [] when `job` was told to stop. A pure function of the seed and the
## piece that writes no static, for a worker thread once `prepare_threads` was called.
static func fine_piece(job: GameChunkStream.Job, seed_value: int, piece: Vector2i) -> Array:
	var side := fine_cells()
	var split := int(setting("fine_split"))
	var all := Rect2i(0, 0, side, side)
	var cells := Rect2i(piece * FINE_PATCH, Vector2i(FINE_PATCH, FINE_PATCH)).intersection(all)
	var given := cells.grow(1).intersection(all)
	var tops_out := PackedFloat32Array()
	var cols: Array = []
	var step := int(GameWorldMap.setting("step")) / split
	for cz in range(given.position.y, given.end.y):
		if job != null and not job.going():
			return []
		for cx in range(given.position.x, given.end.x):
			var s: Array = GameWorldGen._compute_surface(seed_value, cx * step + step / 2, cz * step + step / 2)
			var c := look_of(s, "water" if str(s[2]) in ["sea", "lake"] else str(s[0]), hash([seed_value, cx, cz, "map3d"]))
			tops_out.append(float(c["top"]))
			cols.append(c["color"])
	var mine := PackedFloat32Array()
	for cz in range(cells.position.y, cells.end.y):
		var from := (cz - given.position.y) * given.size.x + cells.position.x - given.position.x
		mine.append_array(tops_out.slice(from, from + cells.size.x))
	return [mine, _columns_mesh(cells, side, float(step), tops_out, cols, given)]


## Whether the finer model is kept, whole, for this world as it is now. What is kept of another world, or of land that has changed since, is
## let go.
func _fine_kept() -> bool:
	_fine_off = int(setting("fine_split")) < 2 or UiSettings.is_mobile()
	if _fine_off:
		return false
	var key := [d.seed_value, d.world_gen]
	var home := Rect2i(0, 0, GameWorldGen.home_size(), GameWorldGen.home_size())
	var same: bool = not _fine.is_empty() and _fine["key"] == key
	if same:
		for r in GameWorldGen.land_changes_since(int(_fine["rev"])):
			if (r as Rect2i).intersects(home):
				same = false
	if not same:
		var t := PackedFloat32Array()
		t.resize(fine_cells() * fine_cells())
		_fine = {"key": key, "tops": t, "made": {}, "high": 0.0}
	_fine["rev"] = GameWorldGen.land_rev()
	return (_fine["made"] as Dictionary).size() == fine_pieces() * fine_pieces()


func _take_piece(piece: Vector2i, got: Array) -> void:
	var t: PackedFloat32Array = _fine["tops"]
	var mine: PackedFloat32Array = got[0]
	var side := fine_cells()
	var w := mini(FINE_PATCH, side - piece.x * FINE_PATCH)
	for i in mine.size():
		t[(piece.y * FINE_PATCH + i / w) * side + piece.x * FINE_PATCH + i % w] = mine[i]
		_fine["high"] = maxf(float(_fine["high"]), mine[i])
	_fine["tops"] = t
	_fine["made"][piece] = _mesh_of(got[1])


## A frame's share of making the finer model: at most FINE_TAKES pieces taken from the workers and a few asked for.
func _process(_delta: float) -> void:
	if fine or _fine_off:
		return
	if _fine_kept():
		_show_fine()   # (all of it is there: another map open at once made it)
		return
	var took := 0
	for piece in _fine_jobs.keys():
		if took >= FINE_TAKES:
			break
		var job: GameChunkStream.Job = _fine_jobs[piece]
		if not GameChunkStream.side_done(job):
			continue
		_fine_jobs.erase(piece)
		if not job.values.is_empty():   # (stopped for a change of the places: asked for again)
			_take_piece(piece, job.values)
			took += 1
	var made: Dictionary = _fine["made"]
	var many := fine_pieces()
	for i in many * many:
		if _fine_jobs.size() >= FINE_JOBS:
			break
		var piece := Vector2i(i % many, i / many)
		if made.has(piece) or _fine_jobs.has(piece):
			continue
		var seed_value := d.seed_value
		var job := GameChunkStream.side(func(j: GameChunkStream.Job) -> Array: return fine_piece(j, seed_value, piece))
		if job == null:
			break   # (no threads: a test, or the places are changing)
		_fine_jobs[piece] = job


## Makes what is missing of the finer model here and now and shows it (pictures and tests).
func finish_fine() -> void:
	if fine or _fine_off:
		return
	_drop_jobs()
	if not _fine_kept():
		GameWorldGen.prepare_threads()
		for z in fine_pieces():
			for x in fine_pieces():
				if not (_fine["made"] as Dictionary).has(Vector2i(x, z)):
					_take_piece(Vector2i(x, z), fine_piece(null, d.seed_value, Vector2i(x, z)))
	_show_fine()


func _show_fine() -> void:
	fine = true
	set_process(false)
	if tops.is_empty():
		max_top = float(_fine.get("top", _fine["high"]))
	else:
		_fine["top"] = max_top   # (the camera looks at a share of the first model's height: the picture does not move for the finer one, nor from one opening to the next)
	for piece in _fine["made"]:
		var mi := MeshInstance3D.new()
		mi.mesh = _fine["made"][piece]
		fine_model.add_child(mi)
	fine_model.visible = true
	terrain.visible = false
	_build_roads()
	_marks_sig = ""
	sync_marks(_pin)
	redraw()
	var panel := get_parent() as CanvasItem
	if panel != null:
		panel.queue_redraw()   # (the names stand by the billboards)


func _drop_jobs() -> void:
	for piece in _fine_jobs:
		(_fine_jobs[piece] as GameChunkStream.Job).stop()
	for piece in _fine_jobs:
		(_fine_jobs[piece] as GameChunkStream.Job).wait()
		GameChunkStream.side_done(_fine_jobs[piece])
	_fine_jobs.clear()


func _exit_tree() -> void:
	_drop_jobs()


## A quad facing `normal`, wound the way Godot takes a front face (the world view's `_quad`, for packed arrays).
static func _quad(v: PackedVector3Array, nm: PackedVector3Array, cl: PackedColorArray, a: Vector3, b: Vector3, c: Vector3, e: Vector3, normal: Vector3, color: Color) -> void:
	var order := [a, b, c, a, c, e] if (b - a).cross(c - a).dot(normal) < 0.0 else [a, c, b, a, e, c]
	for p in order:
		v.append(p)
		nm.append(normal)
		cl.append(color)


## The known roads as strips `road_width` tiles broad draped over the columns (a line would be one pixel of the picture whatever that covers).
func _build_roads() -> void:
	var links := GameTraffic.map_links(d)
	if links.is_empty():
		return
	var im := ImmediateMesh.new()
	var col := _rgb(setting("road_color"))
	var lift := float(setting("road_lift"))
	var step := float(GameWorldMap.setting("step"))
	im.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for lk in links:
		var a := Vector2(float(lk["ax"]) + 0.5, float(lk["az"]) + 0.5)
		var b := Vector2(float(lk["bx"]) + 0.5, float(lk["bz"]) + 0.5)
		var parts := maxi(1, int(ceil(a.distance_to(b) / (step * 0.5))))
		var mine := bool(lk.get("paved", false))   # built by the house: pale, and three lines broad
		var tint := _rgb(GameTraffic.data()["roads"]["map_color"]) if mine else col
		var out := (b - a).normalized().orthogonal()
		var aside := out * step * 0.5
		var half := Vector3(out.x, 0.0, out.y) * float(setting("road_width")) * 0.5
		for off in ([-1.0, 0.0, 1.0] if mine else [0.0]):
			var prev := Vector3.ZERO
			for i in parts + 1:
				var p := a.lerp(b, float(i) / float(parts)) + aside * float(off)
				var here := Vector3(p.x, surface_at(p.x, p.y) + lift, p.y)
				if i > 0:
					for corner in [prev - half, prev + half, here + half, prev - half, here + half, here - half]:
						im.surface_set_color(tint)
						im.surface_add_vertex(corner)
				prev = here
	im.surface_end()
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	im.surface_set_material(0, mat)
	roads.mesh = im


# ---------------------------------------------------------------- reading the model

## The top of the column a point of the world (in tiles) stands in.
func surface_at(x: float, z: float) -> float:
	if fine:
		var side := fine_cells()
		var fs := fine_step()
		return (_fine["tops"] as PackedFloat32Array)[clampi(floori(z / fs), 0, side - 1) * side + clampi(floori(x / fs), 0, side - 1)]
	var c := GameWorldMap.cell_of(floori(x), floori(z))
	return tops[c.y * n + c.x] if not tops.is_empty() else 0.0


func top_of_cell(c: Vector2i) -> float:
	if fine:
		var t := GameWorldMap.tile_of(clampi(c.x, 0, n - 1), clampi(c.y, 0, n - 1))
		return surface_at(float(t.x), float(t.y))
	return tops[clampi(c.y, 0, n - 1) * n + clampi(c.x, 0, n - 1)]


## Where a world point (x and z in tiles, y in world units) shows on the panel's picture, in its pixels.
func project(x: float, z: float, y: float) -> Vector2:
	var l := basis.inverse() * (Vector3(x, y, z) - focus)
	return size * 0.5 + _nudge + Vector2(l.x, -l.y) * ppu


## The ground under a cell's middle (where the flat map draws a town), on the panel.
func cell_px(c: Vector2i) -> Vector2:
	var t := (Vector2(c) + Vector2(0.5, 0.5)) * float(GameWorldMap.setting("step"))
	return project(t.x, t.y, top_of_cell(c))


## The ground under a tile's middle, on the panel.
func tile_px(t: Vector2i) -> Vector2:
	return project(float(t.x) + 0.5, float(t.y) + 0.5, surface_at(float(t.x), float(t.y)))


## How far above its foot an icon's middle shows, in panel pixels (an icon pixel is `icon_px` rendered ones).
func lift_px(icon: String) -> float:
	return float((setting("icons")[icon] as Array).size()) * 0.5 * pixel_scale * icon_px


## Half an icon's width on the panel (where a name beside it starts).
func half_w_px(icon: String) -> float:
	return float(str((setting("icons")[icon] as Array)[0]).length()) * 0.5 * pixel_scale * icon_px


## The middle of a place's billboard on the panel: what a click or a tap on it hits.
func marker_px(m: Dictionary) -> Vector2:
	return cell_px(m["cell"]) - Vector2(0.0, lift_px(icon_of(m)))


static func icon_of(m: Dictionary) -> String:
	var kind := str(m["kind"])
	if kind == "town" or kind == "city":
		return kind
	if kind == GameSettle.KIND:   # (raised by the house)
		return "town"
	return "place" if bool(m["visited"]) else "place_unknown"


## The tile a point of the panel shows: the camera's ray through it followed down to the first column it is at or under (the sea's level
## if it meets none), held to the world.
func tile_at(p: Vector2) -> Vector2i:
	var q0 := p - size * 0.5 - _nudge
	var l := Vector3(q0.x / ppu, -q0.y / ppu, 0.0)
	var o := focus + basis * l
	var dir := -basis.z
	var size_w := GameWorldGen.home_size()
	var hit := Vector3.ZERO
	var found := false
	if dir.y < -0.0001:
		var t := (maxf(max_top, float(_fine["high"]) if fine else 0.0) + 1.0 - o.y) / dir.y
		var t_end := (float(setting("base_y")) - o.y) / dir.y
		var dt := 0.5 / maxf(0.05, Vector2(dir.x, dir.z).length())
		while t <= t_end:
			var q := o + dir * t
			if q.x >= 0.0 and q.z >= 0.0 and q.x < span() and q.z < span() and q.y <= surface_at(q.x, q.z):
				hit = q
				found = true
				break
			t += dt
		if not found:
			hit = o + dir * ((0.0 - o.y) / dir.y)
	return Vector2i(clampi(floori(hit.x), 0, size_w - 1), clampi(floori(hit.z), 0, size_w - 1))


# ---------------------------------------------------------------- the view

## How a picture is drawn where a layout pixel covers `scale` of the screen's own: {real (the screen's pixels a pixel of the picture covers,
## whole), pixel (the same in layout pixels), icon (pixels of the picture an icon's pixel covers, whole)}. A computer draws the model at the
## data's `real_pixels`; a phone (small, dense and slower) in layout pixels, to the nearest whole one of its own.
static func fit(scale: float, phone: bool) -> Dictionary:
	var s := maxf(0.05, scale)
	var icon := float(setting("icon_pixels"))
	var real := maxi(1, roundi(float(setting("phone_pixels")) * s) if phone else int(setting("real_pixels")))
	return {"real": real, "pixel": float(real) / s, "icon": maxi(1, roundi(icon * s / float(real)))}


## Sets the camera from the flat map's view and the picture's size, on a screen with `scale` of its own pixels to a layout pixel where the
## panel's corner is at `corner` (in the screen's own pixels); draws again only when something changed.
func set_view(view: GameMapView, side: Vector2, scale: float = 1.0, corner: Vector2 = Vector2.ZERO) -> void:
	var sig := "%s|%s|%s|%s|%s|%s" % [view.zoom, view.centre, side, pitch, scale, corner - corner.floor()]
	if sig == _sig:
		return
	_sig = sig
	size = Vector2(maxf(2.0, side.x), maxf(2.0, side.y))
	ppu = size.x * view.zoom / span()
	focus = Vector3(view.centre.x * span(), max_top * float(setting("focus_lift")), view.centre.y * span())   # (lifted a share of the highest top, so the model sits in the middle)
	basis = basis_of(pitch)
	var how := fit(scale, UiSettings.is_mobile())
	stretch = maxf(0.05, scale)
	real_px = how["real"]
	pixel_scale = how["pixel"]
	icon_px = how["icon"]
	vp_size = Vector2i((size / pixel_scale - Vector2(0.001, 0.001)).ceil()) + Vector2i.ONE   # (one over, for the nudge)
	if viewport.size != vp_size:
		viewport.size = vp_size
	var at := corner + (size * stretch - Vector2(vp_size * real_px)) * 0.5   # the picture's corner on the screen, its middle on the panel's
	_nudge = (at.round() - at) / stretch
	camera.size = float(vp_size.y) * pixel_scale / ppu
	camera.transform = Transform3D(basis, focus + basis * Vector3(0.0, 0.0, float(setting("distance"))))
	var stand := [ppu, pitch, pixel_scale, icon_px]
	if stand != _stand:   # (the billboards keep their size on the screen and stand up toward the camera's up: a drag changes neither)
		_stand = stand
		_marks_sig = ""
	sync_marks(_pin)
	redraw()


## Draws the model once more (the panel's picture shows the viewport's texture).
func redraw() -> void:
	if viewport != null:
		viewport.render_target_update_mode = SubViewport.UPDATE_ONCE


## Where the viewport's picture is drawn on the panel: its middle on the panel's middle (to the screen's nearest whole pixel), `pixel_scale`
## times its size.
func picture_rect() -> Rect2:
	var s := Vector2(vp_size) * pixel_scale
	return Rect2(size * 0.5 - s * 0.5 + _nudge, s)


func texture() -> Texture2D:
	return viewport.get_texture()


## Tilts the camera by `deg` within the data's limits. Not with reduced motion (the model stays as the data sets it); false when nothing moved.
func tilt(deg: float) -> bool:
	if UiSettings.reduced_motion():
		return false
	var p := clampf(pitch + deg, float(setting("pitch_min")), float(setting("pitch_max")))
	if is_equal_approx(p, pitch):
		return false
	pitch = p
	return true


# ---------------------------------------------------------------- markers

func _tex(id: String) -> ImageTexture:
	if not _textures.has(id):
		_textures[id] = ImageTexture.create_from_image(icon_image(id))
	return _textures[id]


func _sprite(id: String, at: Vector3, lift: bool, nm: String) -> Sprite3D:
	var s := Sprite3D.new()
	s.name = nm
	s.texture = _tex(id)
	s.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	s.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	s.shaded = false
	s.no_depth_test = true
	s.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	s.render_priority = 10
	s.pixel_size = pixel_scale * icon_px / ppu
	var h := float(s.texture.get_height()) * s.pixel_size
	s.position = at + (basis.y * h * 0.5 if lift else Vector3.ZERO)   # stood on its foot, toward the camera's up
	marks.add_child(s)
	return s


## The ring on the ground round the family's place: an ellipse as the ground's tilt shows a circle.
func _ring_image() -> Image:
	var r := int(setting("ring_px"))
	var ry := maxf(2.0, float(r) * sin(deg_to_rad(pitch)))
	var w := r * 2 + 3
	var h := int(ceil(ry)) * 2 + 3
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var col := _rgb(setting("ring_color"))
	for i in 96:
		var a := TAU * float(i) / 96.0
		img.set_pixel(clampi(int(round(float(w) * 0.5 - 0.5 + cos(a) * r)), 0, w - 1), clampi(int(round(float(h) * 0.5 - 0.5 + sin(a) * ry)), 0, h - 1), col)
	return img


## Places the billboards for what the map shows now (the places, the landmarks found, the pin's flag and the heir); again only when it changed.
func sync_marks(pin_tile: Vector2i) -> void:
	_pin = pin_tile
	var sig := "%s|%s|%s|%s" % [JSON.stringify(GameWorldMap.markers(d, heir_out).map(func(m): return [m["id"], m["visited"], m["here"]])), GameWorldMap.landmark_markers(d).size(), pin_tile, heir_tile]
	if sig == _marks_sig:
		return
	_marks_sig = sig
	for c in marks.get_children():
		marks.remove_child(c)
		c.queue_free()
	ring = null
	var step := float(GameWorldMap.setting("step"))
	for m in GameWorldMap.markers(d, heir_out):
		var c: Vector2i = m["cell"]
		var foot := Vector3((float(c.x) + 0.5) * step, top_of_cell(c), (float(c.y) + 0.5) * step)
		if bool(m["here"]):
			var rs := Sprite3D.new()
			rs.name = "Ring"
			rs.texture = ImageTexture.create_from_image(_ring_image())
			rs.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			rs.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
			rs.shaded = false
			rs.no_depth_test = true
			rs.render_priority = 5
			rs.pixel_size = pixel_scale * icon_px / ppu
			rs.position = foot
			marks.add_child(rs)
			ring = rs
		_sprite(icon_of(m), foot, true, "Place_" + str(m["id"]))
	for lm in GameWorldMap.landmark_markers(d):
		var c2: Vector2i = lm["cell"]
		_sprite("landmark", Vector3((float(c2.x) + 0.5) * step, top_of_cell(c2), (float(c2.y) + 0.5) * step), true, "Landmark")
	if pin_tile != GameTravel.NONE:
		_sprite("flag", Vector3(float(pin_tile.x) + 0.5, surface_at(pin_tile.x, pin_tile.y), float(pin_tile.y) + 0.5), true, "Flag")
	if heir_tile.x >= 0:
		_sprite("heir", Vector3(float(heir_tile.x) + 0.5, surface_at(heir_tile.x, heir_tile.y), float(heir_tile.y) + 0.5), false, "Heir")
	redraw()


static func validate() -> Array:
	var bad: Array = []
	var dat := data()
	for k in ["real_pixels", "phone_pixels", "icon_pixels", "fine_split", "focus_lift", "pitch", "pitch_min", "pitch_max", "tilt_step", "tilt_px", "distance", "far", "height_step", "height_unit", "shore_lift", "base_y",
			"snow_height", "deep_depth", "alt_gain", "alt_span", "jitter", "side_shade", "road_lift", "road_width", "road_color", "ring_px", "ring_color", "light", "background", "palette", "icons"]:
		if not dat.has(k):
			bad.append("worldmap3d.json: %s is missing" % k)
	if not bad.is_empty():
		return bad
	for k in ["real_pixels", "phone_pixels", "icon_pixels"]:
		if int(dat[k]) < 1 or int(dat[k]) > 6 or float(dat[k]) != floorf(float(dat[k])):
			bad.append("worldmap3d.json: %s must be a whole number from 1 to 6" % k)
	var cell := int(GameWorldMap.setting("step"))
	if int(dat["fine_split"]) < 1 or cell % int(dat["fine_split"]) != 0:
		bad.append("worldmap3d.json: fine_split must divide the map's cell of %d tiles" % cell)
	if not (float(dat["pitch_min"]) >= 20.0 and float(dat["pitch_min"]) <= float(dat["pitch"]) and float(dat["pitch"]) <= float(dat["pitch_max"]) and float(dat["pitch_max"]) <= 89.0):
		bad.append("worldmap3d.json: pitch must lie in pitch_min..pitch_max, within 20 to 89 degrees")
	for k in ["tilt_step", "tilt_px", "height_step", "height_unit", "alt_span", "ring_px", "road_width"]:
		if float(dat[k]) <= 0.0:
			bad.append("worldmap3d.json: %s must be above 0" % k)
	if float(dat["base_y"]) >= 0.0:
		bad.append("worldmap3d.json: base_y must be under the sea level (0)")
	if float(dat["distance"]) <= span() * 0.5 or float(dat["far"]) <= float(dat["distance"]) + span():
		bad.append("worldmap3d.json: distance and far must reach past the whole model (%d tiles)" % int(span()))
	for k in ["road_color", "ring_color", "background"]:
		if typeof(dat[k]) != TYPE_ARRAY or (dat[k] as Array).size() != 3:
			bad.append("worldmap3d.json: %s must be [r, g, b]" % k)
	for k in ["sun_yaw", "sun_pitch", "energy", "sun_color", "ambient", "ambient_color"]:
		if not (dat["light"] as Dictionary).has(k):
			bad.append("worldmap3d.json: light.%s is missing" % k)
	var pal: Dictionary = dat["palette"]
	for ch in pal:
		if str(ch).length() != 1 or str(ch) == "." or typeof(pal[ch]) != TYPE_ARRAY or (pal[ch] as Array).size() != 3:
			bad.append("worldmap3d.json: palette '%s' must be one character (not '.') to [r, g, b]" % ch)
	for id in ["town", "city", "place", "place_unknown", "landmark", "flag", "heir"]:
		var rows: Variant = (dat["icons"] as Dictionary).get(id)
		if typeof(rows) != TYPE_ARRAY or (rows as Array).is_empty():
			bad.append("worldmap3d.json: icons.%s is missing" % id)
			continue
		var w := str(rows[0]).length()
		for r in rows:
			if str(r).length() != w:
				bad.append("worldmap3d.json: icons.%s rows differ in width" % id)
				break
			for ch in str(r):
				if ch != "." and not pal.has(ch):
					bad.append("worldmap3d.json: icons.%s uses '%s', not in the palette" % [id, ch])
					break
	var colors: Dictionary = GameSandbox.data()["tiles"]["colors"]
	for k in ["snow", "deep", "water"]:
		if not colors.has(k):
			bad.append("worldmap3d.json: the tile view has no colour for %s" % k)
	return bad
