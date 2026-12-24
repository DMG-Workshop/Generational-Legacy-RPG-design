## The world map in 2.5D (rendering only; data/art/worldmap3d.json): when the Graphics setting World view is 2.5D the world map panel
## shows the world as a small relief model in place of the flat picture. GameWorldMap's grid is one column a cell (its top the cell's
## GameWorldGen.height_at, the sea flat at the sea level), drawn once per open into a small SubViewport by an orthographic camera looking
## north and down, and scaled up with nearest filtering for crisp pixels. The towns, cities and places, found landmarks, the pin's flag and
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
var pixel_scale := 2
var _sig := ""                    # what the view was last set from
var _marks_sig := ""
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
	var h := GameWorldGen.height_at(seed_value, t.x, t.y)
	var sea := int(GameWorldGen.setting("sea_level"))
	var stepq := maxi(1, int(setting("height_step")))
	var colors: Dictionary = GameSandbox.data()["tiles"]["colors"]
	var look := kind
	var top := 0.0
	if kind == "water":
		var s: Array = GameWorldGen._surface(seed_value, t.x, t.y)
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
		var j := (float(abs(hash([seed_value, cx, cz, "map3d"])) % 1000) / 1000.0 - 0.5) * 2.0 * float(setting("jitter"))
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
	pixel_scale = maxi(1, int(setting("pixel_scale")))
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
	_build_terrain()
	_build_roads()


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
	var step := float(GameWorldMap.setting("step"))
	var base := float(setting("base_y"))
	var shade := float(setting("side_shade"))
	var v := PackedVector3Array()
	var nm := PackedVector3Array()
	var cl := PackedColorArray()
	for cz in n:
		for cx in n:
			var y := tops[cz * n + cx]
			var col: Color = cols[cz * n + cx]
			var x0 := cx * step
			var x1 := x0 + step
			var z0 := cz * step
			var z1 := z0 + step
			_quad(v, nm, cl, Vector3(x0, y, z0), Vector3(x1, y, z0), Vector3(x1, y, z1), Vector3(x0, y, z1), Vector3.UP, col)
			var side := col.darkened(1.0 - shade)
			for s in [[Vector2i(0, 1), Vector3(x0, 0, z1), Vector3(x1, 0, z1), Vector3.BACK], [Vector2i(0, -1), Vector3(x0, 0, z0), Vector3(x1, 0, z0), Vector3.FORWARD],
					[Vector2i(1, 0), Vector3(x1, 0, z0), Vector3(x1, 0, z1), Vector3.RIGHT], [Vector2i(-1, 0), Vector3(x0, 0, z0), Vector3(x0, 0, z1), Vector3.LEFT]]:
				var o: Vector2i = s[0]
				var nx := cx + o.x
				var nz := cz + o.y
				var low := base if nx < 0 or nz < 0 or nx >= n or nz >= n else tops[nz * n + nx]
				if low >= y:
					continue
				var a: Vector3 = s[1]
				var b: Vector3 = s[2]
				_quad(v, nm, cl, Vector3(a.x, y, a.z), Vector3(b.x, y, b.z), Vector3(b.x, low, b.z), Vector3(a.x, low, a.z), s[3], side)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = v
	arrays[Mesh.ARRAY_NORMAL] = nm
	arrays[Mesh.ARRAY_COLOR] = cl
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 1.0
	mat.metallic_specular = 0.0
	mesh.surface_set_material(0, mat)
	terrain.mesh = mesh


## A quad facing `normal`, wound the way Godot takes a front face (the world view's `_quad`, for packed arrays).
static func _quad(v: PackedVector3Array, nm: PackedVector3Array, cl: PackedColorArray, a: Vector3, b: Vector3, c: Vector3, e: Vector3, normal: Vector3, color: Color) -> void:
	var order := [a, b, c, a, c, e] if (b - a).cross(c - a).dot(normal) < 0.0 else [a, c, b, a, e, c]
	for p in order:
		v.append(p)
		nm.append(normal)
		cl.append(color)


## The known roads as lines draped over the columns.
func _build_roads() -> void:
	var links := GameTraffic.map_links(d)
	if links.is_empty():
		return
	var im := ImmediateMesh.new()
	var col := _rgb(setting("road_color"))
	var lift := float(setting("road_lift"))
	var step := float(GameWorldMap.setting("step"))
	im.surface_begin(Mesh.PRIMITIVE_LINES)
	for lk in links:
		var a := Vector2(float(lk["ax"]) + 0.5, float(lk["az"]) + 0.5)
		var b := Vector2(float(lk["bx"]) + 0.5, float(lk["bz"]) + 0.5)
		var parts := maxi(1, int(ceil(a.distance_to(b) / (step * 0.5))))
		var mine := bool(lk.get("paved", false))   # built by the house: pale, and three lines broad
		var tint := _rgb(GameTraffic.data()["roads"]["map_color"]) if mine else col
		var aside := (b - a).normalized().orthogonal() * step * 0.5
		for off in ([-1.0, 0.0, 1.0] if mine else [0.0]):
			var prev := Vector3.ZERO
			for i in parts + 1:
				var p := a.lerp(b, float(i) / float(parts)) + aside * float(off)
				var here := Vector3(p.x, surface_at(p.x, p.y) + lift, p.y)
				if i > 0:
					im.surface_set_color(tint)
					im.surface_add_vertex(prev)
					im.surface_set_color(tint)
					im.surface_add_vertex(here)
				prev = here
	im.surface_end()
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	im.surface_set_material(0, mat)
	roads.mesh = im


# ---------------------------------------------------------------- reading the model

## The top of the column a point of the world (in tiles) stands in.
func surface_at(x: float, z: float) -> float:
	var c := GameWorldMap.cell_of(floori(x), floori(z))
	return tops[c.y * n + c.x] if not tops.is_empty() else 0.0


func top_of_cell(c: Vector2i) -> float:
	return tops[clampi(c.y, 0, n - 1) * n + clampi(c.x, 0, n - 1)]


## Where a world point (x and z in tiles, y in world units) shows on the panel's picture, in its pixels.
func project(x: float, z: float, y: float) -> Vector2:
	var l := basis.inverse() * (Vector3(x, y, z) - focus)
	return size * 0.5 + Vector2(l.x, -l.y) * ppu


## The ground under a cell's middle (where the flat map draws a town), on the panel.
func cell_px(c: Vector2i) -> Vector2:
	var t := (Vector2(c) + Vector2(0.5, 0.5)) * float(GameWorldMap.setting("step"))
	return project(t.x, t.y, top_of_cell(c))


## The ground under a tile's middle, on the panel.
func tile_px(t: Vector2i) -> Vector2:
	return project(float(t.x) + 0.5, float(t.y) + 0.5, surface_at(float(t.x), float(t.y)))


## How far above its foot an icon's middle shows, in panel pixels (one icon pixel is one rendered pixel).
func lift_px(icon: String) -> float:
	return float((setting("icons")[icon] as Array).size()) * 0.5 * float(pixel_scale)


## Half an icon's width on the panel (where a name beside it starts).
func half_w_px(icon: String) -> float:
	return float(str((setting("icons")[icon] as Array)[0]).length()) * 0.5 * float(pixel_scale)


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
	var l := Vector3((p.x - size.x * 0.5) / ppu, -(p.y - size.y * 0.5) / ppu, 0.0)
	var o := focus + basis * l
	var dir := -basis.z
	var size_w := GameWorldGen.home_size()
	var hit := Vector3.ZERO
	var found := false
	if dir.y < -0.0001:
		var t := (max_top + 1.0 - o.y) / dir.y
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

## Sets the camera from the flat map's view and the picture's size; draws again only when something changed.
func set_view(view: GameMapView, side: Vector2) -> void:
	var sig := "%s|%s|%s|%s" % [view.zoom, view.centre, side, pitch]
	if sig == _sig:
		return
	_sig = sig
	size = Vector2(maxf(2.0, side.x), maxf(2.0, side.y))
	ppu = size.x * view.zoom / span()
	focus = Vector3(view.centre.x * span(), max_top * float(setting("focus_lift")), view.centre.y * span())   # (lifted a share of the highest top, so the model sits in the middle)
	basis = basis_of(pitch)
	vp_size = Vector2i(ceili(size.x / pixel_scale), ceili(size.y / pixel_scale))
	viewport.size = vp_size
	camera.size = float(vp_size.y * pixel_scale) / ppu
	camera.transform = Transform3D(basis, focus + basis * Vector3(0.0, 0.0, float(setting("distance"))))
	_marks_sig = ""
	sync_marks(_pin)   # (the billboards keep their size on the screen and stand up toward the camera's new up)
	redraw()


## Draws the model once more (the panel's picture shows the viewport's texture).
func redraw() -> void:
	if viewport != null:
		viewport.render_target_update_mode = SubViewport.UPDATE_ONCE


## Where the viewport's picture is drawn on the panel: its middle on the panel's middle, `pixel_scale` times its size.
func picture_rect() -> Rect2:
	var s := Vector2(vp_size) * float(pixel_scale)
	return Rect2(size * 0.5 - s * 0.5, s)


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
	s.pixel_size = float(pixel_scale) / ppu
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
			rs.pixel_size = float(pixel_scale) / ppu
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
	for k in ["pixel_scale", "focus_lift", "pitch", "pitch_min", "pitch_max", "tilt_step", "tilt_px", "distance", "far", "height_step", "height_unit", "shore_lift", "base_y",
			"snow_height", "deep_depth", "alt_gain", "alt_span", "jitter", "side_shade", "road_lift", "road_color", "ring_px", "ring_color", "light", "background", "palette", "icons"]:
		if not dat.has(k):
			bad.append("worldmap3d.json: %s is missing" % k)
	if not bad.is_empty():
		return bad
	if int(dat["pixel_scale"]) < 1 or int(dat["pixel_scale"]) > 6:
		bad.append("worldmap3d.json: pixel_scale must be 1 to 6")
	if not (float(dat["pitch_min"]) >= 20.0 and float(dat["pitch_min"]) <= float(dat["pitch"]) and float(dat["pitch"]) <= float(dat["pitch_max"]) and float(dat["pitch_max"]) <= 89.0):
		bad.append("worldmap3d.json: pitch must lie in pitch_min..pitch_max, within 20 to 89 degrees")
	for k in ["tilt_step", "tilt_px", "height_step", "height_unit", "alt_span", "ring_px"]:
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
