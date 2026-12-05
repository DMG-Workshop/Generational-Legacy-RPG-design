## The open world in 2.5D, batch 1 (the foundation; the Graphics setting "World view", GraphicsSettings.world_view()): real 3D
## blocks with a pixel-art look, seen by an orthographic camera at an isometric angle. The technique is the rendering trial's
## "lowres" one (trial/iso_trial.gd, docs/RENDER_TRIAL.md): the world is drawn into a small SubViewport (the map area divided by the
## pixel scale) and that picture is scaled up with nearest filtering, so every rendered pixel is a crisp square; the camera is put on
## whole rendered pixels so edges do not shimmer, and the picture is shifted by what the snap took off so the view still glides.
##
## What it draws: the ground as chunked meshes from GameWorldGen's heights (rounded to `height_step`), each column's top in its ground
## kind's colour (GroundArt.base_color), its sides where a neighbour is lower (so cliffs show), water and fords as a flat translucent
## surface; the figures the sandbox screen hands it (`set_figures`) as Sprite3D billboards of the same SpriteArt pictures; and, as
## stand-ins until their art comes, town buildings, town walls and the family's built pieces as boxes, nodes as upright cards of their
## glyphs, and markers for things on the ground. The light and its tint follow GameDay.look. All numbers are data/art/world3d.json.
##
## A rendering node: it reads the dynasty and draws, never changes it, draws no die. `project` and `pick` are the maths the screen's
## clicks, taps and overlay use: `project(x, z, y)` is where a world point shows in the map area, `pick(p)` the tile a point of the map
## area shows (a ray from the camera through it, followed over the columns' heights). Both work headless: they need no rendering.
extends Control

const UiSettings := preload("res://ui/play/ui_settings.gd")
const GraphicsSettings := preload("res://ui/play/graphics_settings.gd")
const PATH := "res://data/art/world3d.json"
const SIDES := [Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0)]

static var _cache: Dictionary = {}
static var _glyph_tex: ImageTexture = null
static var _glyph_at: Dictionary = {}   # glyph id -> its column in the glyph atlas

var d: GameDynasty
var viewport: SubViewport
var shown: TextureRect          # the small picture, scaled up with nearest filtering
var world: Node3D
var camera: Camera3D
var sun: DirectionalLight3D
var env: Environment
var terrain: Node3D             # the chunks
var figures_root: Node3D        # the billboards
var markers: MeshInstance3D     # the small boxes for things on the ground, rebuilt when they change
var chunks := {}                # Vector2i chunk -> Node3D (children: ground, water, nodes, props)
var sprites := {}               # figure key -> Sprite3D
var ghosts := {}                # figure key -> its see-through copy, drawn over everything (`xray`: the heir and the party are never lost behind a roof)
var build_budget := -1          # most chunks one sync may build (0: no limit; -1: the data's, after the first view)
var builds := 0                 # chunks built so far (tests)
var waiting := 0                # chunks the last sync wanted but left for later
var focus := Vector3.ZERO       # the world point the camera looks at (eased after the target)
var area := Vector2(2, 2)       # the map area, in screen pixels
var px_per_unit := 16.0         # screen pixels a world unit covers
var pixel_scale := 3            # screen pixels a rendered pixel covers
var view_basis := Basis()       # the camera's turn: yaw about the vertical, then the pitch down
var vp_size := Vector2i(2, 2)   # the SubViewport's size in rendered pixels
var shift := Vector2.ZERO       # what the pixel snap took off, put back on the shown picture (screen pixels)
var visible_tiles := Rect2i()   # the tiles the camera sees (within view_depth of the focus), for the screen's lists of what is near
var _plane := Vector2.ZERO      # the focus in the camera's plane (not snapped)
var _started := false
var _jumped := false            # this sync put the camera somewhere new at once (the first, a gate, a door): that view is built whole
var _dirty := {}                # chunk -> true: built again at the next sync
var _mat_ground: StandardMaterial3D
var _mat_water: StandardMaterial3D
var _mat_nodes: StandardMaterial3D
var _marker_key := ""


# ---------------------------------------------------------------- the data

static func data() -> Dictionary:
	if _cache.is_empty():
		_cache = GameData.load_json(PATH)
	return _cache


static func setting(key: String) -> Variant:
	return data()[key]


static func _rgb(v: Variant, alpha: float = 1.0) -> Color:
	var a: Array = v
	return Color(float(a[0]), float(a[1]), float(a[2]), alpha)


## The pixel scale in force: the Graphics preset's (data/ui/graphics.json) when the data says so, else its own.
static func scale_in_force() -> int:
	if bool(setting("use_graphics_scale")):
		return maxi(1, int(GraphicsSettings.current()["pixel_scale"]))
	return maxi(1, int(setting("pixel_scale")))


## The camera's turn: yaw about the vertical, then pitched down (Godot's YXZ order).
static func basis_of(yaw_deg: float, pitch_deg: float) -> Basis:
	return Basis.from_euler(Vector3(deg_to_rad(-pitch_deg), deg_to_rad(yaw_deg), 0.0))


# ---------------------------------------------------------------- the ground's columns (pure: the seed and the tile)

## A height rounded down to the data's step.
static func quantise(h: int) -> int:
	var s := maxi(1, int(setting("height_step")))
	return floori(float(h) / float(s)) * s


## The world y of a height (in GameWorldGen's units), measured from the sea level.
static func y_of(h: float) -> float:
	return (h - float(GameWorldGen.setting("sea_level"))) * float(setting("height_unit"))


## One column of the ground: {top (world y of its top), kind (GameRelief.kind), wet (water or a ford), water_y, surface (the higher of
## the top and the water), height (GameWorldGen's), body}. A pure function of the seed and the tile; outside the world it is sea.
static func column(seed_value: int, x: int, z: int) -> Dictionary:
	var sea := int(GameWorldGen.setting("sea_level"))
	var t: Dictionary
	if not GameWorldGen.in_bounds(x, z):
		t = {"biome": "ocean", "height": sea - 8, "water": true, "body": "sea", "depth": 8}
	else:
		var s: Array = GameWorldGen._surface(seed_value, x, z)   # [biome, height, body, lake depth], cached by GameWorldGen
		t = {"biome": str(s[0]), "height": int(s[1]), "water": GameWorldGen.is_water(str(s[2])), "body": str(s[2]), "depth": int(s[3])}
	var h := int(t["height"])
	var top := y_of(float(quantise(h)))
	var body := str(t["body"])
	var wet := bool(t["water"]) or body == "ford"
	var water_y := top
	if wet:
		var level := float(maxi(sea, h + int(t["depth"])))   # the sea's level, or a lake's banks, or a river's own bed
		water_y = maxf(y_of(level), top) + float(setting("water")["lift"])
	return {"top": top, "kind": GameRelief.kind(t), "wet": wet, "water_y": water_y, "surface": maxf(top, water_y), "height": h, "body": body}


## The world y something standing at (x, z) stands on: the top of its column, or the water over it.
func stand_y(x: float, z: float) -> float:
	return float(column(d.seed_value, floori(x), floori(z))["surface"])


## The chunk a tile is in (floored, so negative tiles work).
static func chunk_of(x: int, z: int) -> Vector2i:
	var n := int(setting("chunk"))
	return Vector2i(floori(float(x) / n), floori(float(z) / n))


# ---------------------------------------------------------------- set up

func setup(dyn: GameDynasty) -> void:
	d = dyn
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true
	viewport = SubViewport.new()
	viewport.own_world_3d = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	viewport.msaa_3d = Viewport.MSAA_DISABLED
	viewport.size = Vector2i(2, 2)
	add_child(viewport)
	shown = TextureRect.new()
	shown.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	shown.stretch_mode = TextureRect.STRETCH_SCALE
	shown.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	shown.mouse_filter = Control.MOUSE_FILTER_IGNORE
	shown.texture = viewport.get_texture()
	add_child(shown)
	world = Node3D.new()
	world.name = "World"
	viewport.add_child(world)
	env = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = _rgb(setting("light")["background"])
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	var we := WorldEnvironment.new()
	we.environment = env
	world.add_child(we)
	camera = Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.keep_aspect = Camera3D.KEEP_HEIGHT
	camera.near = 0.1
	camera.far = float(setting("far"))
	world.add_child(camera)
	camera.current = true
	sun = DirectionalLight3D.new()
	var l: Dictionary = setting("light")
	sun.rotation_degrees = Vector3(float(l["sun_pitch"]), float(l["sun_yaw"]), 0.0)
	sun.shadow_enabled = false   # the trial: the sun's shadow is the dearest thing on a phone
	world.add_child(sun)
	terrain = Node3D.new()
	terrain.name = "Terrain"
	world.add_child(terrain)
	figures_root = Node3D.new()
	figures_root.name = "Figures"
	world.add_child(figures_root)
	markers = MeshInstance3D.new()
	markers.name = "Markers"
	world.add_child(markers)
	_mat_ground = StandardMaterial3D.new()
	_mat_ground.vertex_color_use_as_albedo = true
	_mat_ground.roughness = 1.0
	_mat_ground.metallic_specular = 0.0
	_mat_water = StandardMaterial3D.new()
	_mat_water.vertex_color_use_as_albedo = true
	_mat_water.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mat_water.roughness = 1.0
	_mat_water.metallic_specular = 0.0
	_mat_water.cull_mode = BaseMaterial3D.CULL_DISABLED
	_mat_nodes = StandardMaterial3D.new()
	_mat_nodes.albedo_texture = glyph_texture()
	_mat_nodes.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	_mat_nodes.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	_mat_nodes.alpha_scissor_threshold = 0.5
	_mat_nodes.vertex_color_use_as_albedo = true
	_mat_nodes.roughness = 1.0
	_mat_nodes.metallic_specular = 0.0
	_mat_nodes.cull_mode = BaseMaterial3D.CULL_DISABLED
	markers.material_override = _mat_ground
	view_basis = basis_of(float(setting("yaw")), float(setting("pitch")))


## The 8 by 8 glyphs of the tile view (nodes, the wilds' trees), side by side in one texture, for the upright cards of the nodes.
static func glyph_texture() -> ImageTexture:
	if _glyph_tex != null:
		return _glyph_tex
	var glyphs: Dictionary = TileView.all_glyphs()
	var ids: Array = glyphs.keys()
	ids.sort()
	var img := Image.create(8 * maxi(1, ids.size()), 8, false, Image.FORMAT_RGBA8)
	for i in ids.size():
		TileView._paint_glyph(img, i * 8, 8, glyphs[ids[i]])
		_glyph_at[str(ids[i])] = i
	_glyph_tex = ImageTexture.create_from_image(img)
	return _glyph_tex


# ---------------------------------------------------------------- the camera, the maths of the screen

## One frame: the camera eases after `target` (tiles: where the heir is drawn, the middle of their tile), `cell` is the top-down view's
## cell in screen pixels (the zoom in it), `map_area` the size of the map, `look` GameDay.look. Builds the chunks the camera now sees
## (within the budget), frees those far away, and sets the light.
func sync(target: Vector2, cell: float, map_area: Vector2, dt: float, look: Dictionary) -> void:
	area = Vector2(maxf(2.0, map_area.x), maxf(2.0, map_area.y))
	size = area
	px_per_unit = maxf(1.0, cell * float(setting("cell_scale")))
	pixel_scale = scale_in_force()
	var goal := Vector3(target.x, stand_y(target.x, target.y), target.y)
	var follow := UiSettings.motion_time(float(setting("follow_seconds")))
	_jumped = not _started or Vector2(focus.x - goal.x, focus.z - goal.z).length() > float(setting("snap_tiles"))
	if _jumped or follow <= 0.0 or dt <= 0.0:
		focus = goal
		_started = true
	else:
		focus = focus.lerp(goal, 1.0 - exp(-dt / follow))
	_place_camera()
	_light(look)
	_stream()


## Puts the camera and the shown picture where the focus says: the camera on whole rendered pixels, the picture shifted by the rest.
func _place_camera() -> void:
	var local := view_basis.inverse() * focus
	_plane = Vector2(local.x, local.y)
	var r := px_per_unit / float(pixel_scale)   # rendered pixels a world unit
	var sx := roundf(local.x * r) / r
	var sy := roundf(local.y * r) / r
	var want := Vector2i(ceili(area.x / pixel_scale) + 2, ceili(area.y / pixel_scale) + 2)
	if want != vp_size:
		vp_size = want
		viewport.size = vp_size
	camera.size = float(vp_size.y) / r
	camera.transform = Transform3D(view_basis, view_basis * Vector3(sx, sy, local.z + float(setting("distance"))))
	shift = Vector2((sx - local.x) * px_per_unit, -(sy - local.y) * px_per_unit)
	shown.size = Vector2(vp_size) * float(pixel_scale)
	shown.position = area * 0.5 - shown.size * 0.5 + shift
	visible_tiles = _visible_box()


## Where a world point (x and z in tiles, y in world units) shows in the map area, in screen pixels.
func project(world_x: float, world_z: float, height: float) -> Vector2:
	var l := view_basis.inverse() * Vector3(world_x, height, world_z)
	return area * 0.5 + Vector2((l.x - _plane.x) * px_per_unit, -(l.y - _plane.y) * px_per_unit)


## The ray through a point of the map area: [origin, direction], the origin on the camera's plane through the world's origin.
func ray(p: Vector2) -> Array:
	var lx := _plane.x + (p.x - area.x * 0.5) / px_per_unit
	var ly := _plane.y - (p.y - area.y * 0.5) / px_per_unit
	return [view_basis * Vector3(lx, ly, 0.0), -view_basis.z]


## The first column a point of the map area shows: {tile, point (Vector3 where the ray meets it)}. The ray is followed cell by cell over
## the ground (the columns are flat-topped boxes, so a cell is hit when the ray is at or under its surface as it leaves it) from
## `pick.above` units over the focus to `pick.below` under it; nothing hit there falls back to the focus's level.
func pick_hit(p: Vector2) -> Dictionary:
	var r := ray(p)
	var o: Vector3 = r[0]
	var dir: Vector3 = r[1]
	var pk: Dictionary = setting("pick")
	var y_hi := focus.y + float(pk["above"])
	var y_lo := focus.y - float(pk["below"])
	if dir.y > -0.0001:
		return {"tile": Vector2i(floori(focus.x), floori(focus.z)), "point": focus}
	var start := o + dir * ((y_hi - o.y) / dir.y)
	var t_end := (y_lo - y_hi) / dir.y
	var ix := floori(start.x)
	var iz := floori(start.z)
	var step_x := 1 if dir.x > 0.0 else -1
	var step_z := 1 if dir.z > 0.0 else -1
	var tmax_x := INF
	var tmax_z := INF
	var tdx := INF
	var tdz := INF
	if absf(dir.x) > 0.000001:
		tdx = 1.0 / absf(dir.x)
		tmax_x = ((float(ix + 1) - start.x) if dir.x > 0.0 else (start.x - float(ix))) * tdx
	if absf(dir.z) > 0.000001:
		tdz = 1.0 / absf(dir.z)
		tmax_z = ((float(iz + 1) - start.z) if dir.z > 0.0 else (start.z - float(iz))) * tdz
	var t := 0.0
	for n in int(pk["max_cells"]):
		var t_next := minf(tmax_x, tmax_z)
		var top := float(column(d.seed_value, ix, iz)["surface"])
		var y_out := start.y + dir.y * t_next
		if y_out <= top:
			var th := t if start.y + dir.y * t <= top else (top - start.y) / dir.y
			return {"tile": Vector2i(ix, iz), "point": start + dir * th}
		if t_next > t_end:
			break
		t = t_next
		if tmax_x < tmax_z:
			ix += step_x
			tmax_x += tdx
		else:
			iz += step_z
			tmax_z += tdz
	var tf := (focus.y - o.y) / dir.y
	var flat := o + dir * tf
	return {"tile": Vector2i(floori(flat.x), floori(flat.z)), "point": flat}


## The tile a point of the map area shows (the ground only: see `pick_point` for figures).
func pick(p: Vector2) -> Vector2i:
	return pick_hit(p)["tile"]


## The point of the open world (x, z in tiles, fractions kept) a point of the map area shows: the feet of a figure whose picture is
## under it (the one nearest the camera), else where the ray meets the ground.
func pick_point(p: Vector2) -> Vector2:
	var best := -INF
	var at := Vector2.INF
	for k in sprites:
		var s: Sprite3D = sprites[k]
		if not s.visible:
			continue
		var feet := project(s.position.x, s.position.z, s.position.y)
		var h := float(s.get_meta("h", 1.0)) * px_per_unit
		var w := float(s.get_meta("w", 1.0)) * px_per_unit
		if Rect2(feet - Vector2(w * 0.5, h), Vector2(w, h)).has_point(p) and feet.y > best:
			best = feet.y
			at = Vector2(s.position.x, s.position.z)
	if at != Vector2.INF:
		return at
	var hit: Dictionary = pick_hit(p)
	var pt: Vector3 = hit["point"]
	var tile: Vector2i = hit["tile"]
	return Vector2(clampf(pt.x, float(tile.x), float(tile.x) + 0.999), clampf(pt.z, float(tile.y), float(tile.y) + 0.999))


## A direction on the screen (x right, y down; the keys and the stick) as a direction over the ground (x east, y south), the same
## length: up the screen is away from the camera.
func screen_to_world(v: Vector2) -> Vector2:
	if v == Vector2.ZERO:
		return v
	var right := Vector2(view_basis.x.x, view_basis.x.z).normalized()
	var up := Vector2(view_basis.y.x, view_basis.y.z).normalized()
	return right * v.x - up * v.y


## The tiles the camera sees: the corners of the map area followed down to `view_depth` above and below the focus.
func _visible_box() -> Rect2i:
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	var depth := float(setting("view_depth"))
	for corner in [Vector2.ZERO, Vector2(area.x, 0.0), Vector2(0.0, area.y), area]:
		var r := ray(corner)
		var o: Vector3 = r[0]
		var dir: Vector3 = r[1]
		for y in [focus.y + depth, focus.y - depth]:
			var q := o + dir * ((float(y) - o.y) / dir.y)
			lo = Vector2(minf(lo.x, q.x), minf(lo.y, q.z))
			hi = Vector2(maxf(hi.x, q.x), maxf(hi.y, q.z))
	return Rect2i(floori(lo.x), floori(lo.y), ceili(hi.x) - floori(lo.x) + 1, ceili(hi.y) - floori(lo.y) + 1)


## How far from the focus (in tiles) the camera sees, for the screen's lists of who is near.
func view_radius() -> float:
	return Vector2(visible_tiles.size).length() * 0.5


# ---------------------------------------------------------------- the light

## The sun and the ambient light by GameDay.look: darker at night and taking the night's tint, as WorldLook grades the top-down view.
func _light(look: Dictionary) -> void:
	var l: Dictionary = setting("light")
	var lit := clampf(float(look.get("light", 1.0)), 0.0, 1.0)
	var tint := night_tint(look, float(l["tint_share"]))
	sun.light_energy = lerpf(float(l["night_energy"]), float(l["day_energy"]), lit)
	sun.light_color = _rgb(l["sun_color"]) * tint
	env.ambient_light_color = _rgb(l["ambient_color"]) * tint
	env.ambient_light_energy = lerpf(float(l["ambient_night"]), float(l["ambient_day"]), lit)


## The colour the light takes as it fails: white by day, GameDay's tint (by `share`) at night.
static func night_tint(look: Dictionary, share: float) -> Color:
	var lit := clampf(float(look.get("light", 1.0)), 0.0, 1.0)
	var tc: Array = look.get("tint", [1.0, 1.0, 1.0])
	return Color.WHITE.lerp(Color(float(tc[0]), float(tc[1]), float(tc[2])), (1.0 - lit) * share)


## How a figure is tinted: the top-down view's dimming (`dim`) and some of the night's tint.
static func figure_tint(dim: Color, look: Dictionary) -> Color:
	return dim * night_tint(look, float(setting("figures")["tint_share"]))


# ---------------------------------------------------------------- the chunks

## The chunks the camera sees, plus `keep` all round.
func wanted() -> Array:
	var keep := int(setting("keep"))
	var lo := chunk_of(visible_tiles.position.x, visible_tiles.position.y)
	var hi := chunk_of(visible_tiles.end.x, visible_tiles.end.y)
	var out: Array = []
	for cz in range(lo.y - keep, hi.y + keep + 1):
		for cx in range(lo.x - keep, hi.x + keep + 1):
			out.append(Vector2i(cx, cz))
	return out


func _stream() -> void:
	var want := wanted()
	var budget := build_budget
	if budget < 0:
		budget = 0 if builds == 0 or _jumped else int(setting("builds_per_frame"))   # the first view is whole (and the view after a jump), then a few a frame
	var missing: Array = []
	for c in want:
		if not chunks.has(c) or _dirty.has(c):
			missing.append(c)
	var mid := chunk_of(floori(focus.x), floori(focus.z))
	missing.sort_custom(func(a: Vector2i, b: Vector2i): return (a - mid).length_squared() < (b - mid).length_squared())   # nearest the middle first
	waiting = 0
	var made := 0
	for c in missing:
		if budget > 0 and made >= budget and not _dirty.has(c):
			waiting += 1
			continue
		_build(c)
		made += 1
	var keep_set := {}
	for c in want:
		keep_set[c] = true
	for c in chunks.keys():
		if not keep_set.has(c):
			(chunks[c] as Node3D).queue_free()
			chunks.erase(c)
			_dirty.erase(c)


## A tile looks different (something built or taken down, a node gathered): its chunk is built again at the next sync.
func refresh_cell(x: int, z: int) -> void:
	var c := chunk_of(x, z)
	if chunks.has(c):
		_dirty[c] = true


## Builds (or builds again) one chunk: its ground, its water, its nodes and its stand-ins.
func _build(c: Vector2i) -> void:
	if chunks.has(c):
		(chunks[c] as Node3D).queue_free()
		chunks.erase(c)
	_dirty.erase(c)
	var n := int(setting("chunk"))
	var node := Node3D.new()
	node.name = "Chunk_%d_%d" % [c.x, c.y]
	terrain.add_child(node)
	chunks[c] = node
	builds += 1
	var meshes := chunk_meshes(c)
	for part in ["ground", "water", "nodes", "props"]:
		var m: ArrayMesh = meshes[part]
		if m == null:
			continue
		var mi := MeshInstance3D.new()
		mi.name = part.capitalize()
		mi.mesh = m
		mi.material_override = _mat_water if part == "water" else (_mat_nodes if part == "nodes" else _mat_ground)
		node.add_child(mi)
	node.set_meta("tiles", n * n)


## The meshes of a chunk: {ground, water, nodes, props} (an ArrayMesh each, or null where there is nothing), and `faces`, the count of
## each kind of face (tests): {top, side, water, node, prop}.
func chunk_meshes(c: Vector2i) -> Dictionary:
	var n := int(setting("chunk"))
	var w := n + 2
	var cols: Array = []   # the chunk's columns and the ring round it
	cols.resize(w * w)
	for dz in w:
		for dx in w:
			cols[dz * w + dx] = column(d.seed_value, c.x * n + dx - 1, c.y * n + dz - 1)
	var g: Dictionary = setting("ground")
	var side_base := _rgb(g["side_color"])
	var wd: Dictionary = setting("water")
	var faces := {"top": 0, "side": 0, "water": 0, "node": 0, "prop": 0}
	var ground := SurfaceTool.new()
	ground.begin(Mesh.PRIMITIVE_TRIANGLES)
	var water := SurfaceTool.new()
	water.begin(Mesh.PRIMITIVE_TRIANGLES)
	var cards := SurfaceTool.new()
	cards.begin(Mesh.PRIMITIVE_TRIANGLES)
	var right := Vector3(view_basis.x.x, 0.0, view_basis.x.z).normalized()
	var card := float(setting("placeholders")["node_tiles"])
	glyph_texture()
	var atlas_n := float(maxi(1, _glyph_at.size()))
	for dz in n:
		for dx in n:
			var x := c.x * n + dx
			var z := c.y * n + dz
			var col: Dictionary = cols[(dz + 1) * w + dx + 1]
			var top := float(col["top"])
			var jitter := (float(GroundArt.mix(x, z, 77) % 1000) / 1000.0 - 0.5) * 2.0 * float(g["top_jitter"])
			var tc := GroundArt.base_color(str(col["kind"]))
			tc = Color(clampf(tc.r * (1.0 + jitter), 0.0, 1.0), clampf(tc.g * (1.0 + jitter), 0.0, 1.0), clampf(tc.b * (1.0 + jitter), 0.0, 1.0))
			_quad(ground, Vector3(x, top, z), Vector3(x + 1, top, z), Vector3(x + 1, top, z + 1), Vector3(x, top, z + 1), Vector3.UP, tc)
			faces["top"] += 1
			var sc := tc.lerp(side_base, float(g["side_mix"])) * float(g["side_shade"])
			sc.a = 1.0
			for s in SIDES:
				var nb: Dictionary = cols[(dz + 1 + s.y) * w + dx + 1 + s.x]
				var low := float(nb["top"])
				if low >= top:
					continue
				_side(ground, x, z, s, low, top, sc)
				faces["side"] += 1
			if bool(col["wet"]):
				var wy := float(col["water_y"])
				var ford := str(col["body"]) == "ford"
				var wc := _rgb(wd["ford_color"] if ford else wd["color"], float(wd["ford_alpha"] if ford else wd["alpha"]))
				_quad(water, Vector3(x, wy, z), Vector3(x + 1, wy, z), Vector3(x + 1, wy, z + 1), Vector3(x, wy, z + 1), Vector3.UP, wc)
				faces["water"] += 1
				continue
			var look := _node_look(x, z)
			if look != "" and _glyph_at.has(look):
				var i := float(_glyph_at[look])
				var mid := Vector3(float(x) + 0.5, top, float(z) + 0.5)
				var a := mid - right * card * 0.5
				var b := mid + right * card * 0.5
				var normal := -view_basis.z
				cards.set_color(Color.WHITE)
				cards.set_normal(Vector3(normal.x, 0.0, normal.z).normalized())
				var u0 := i / atlas_n
				var u1 := (i + 1.0) / atlas_n
				for v in [[a + Vector3.UP * card, Vector2(u0, 0)], [b + Vector3.UP * card, Vector2(u1, 0)], [b, Vector2(u1, 1)], [a + Vector3.UP * card, Vector2(u0, 0)], [b, Vector2(u1, 1)], [a, Vector2(u0, 1)]]:
					cards.set_uv(v[1])
					cards.add_vertex(v[0])
				faces["node"] += 1
	var props := SurfaceTool.new()
	props.begin(Mesh.PRIMITIVE_TRIANGLES)
	faces["prop"] = _props(props, c)
	return {"ground": ground.commit() if faces["top"] > 0 else null, "water": water.commit() if faces["water"] > 0 else null,
		"nodes": cards.commit() if faces["node"] > 0 else null, "props": props.commit() if faces["prop"] > 0 else null, "faces": faces}


## The glyph a node is drawn with on a tile, "" for none: as the tile view's things layer (a node not gathered and nothing built).
func _node_look(x: int, z: int) -> String:
	if GameBuild.kind_at(d, x, GameBuild.SURFACE, z) != "":
		return ""
	var tile := GameWorldGen.tile(d, x, z)
	var node: Dictionary = tile.get("node", {})
	if node.is_empty() or bool(tile.get("water", false)) or GameCompanions.depleted(d, x, z):
		return ""
	return GameWilds.node_look(d.seed_value, tile)


## A quad a, b, c, e facing `normal`: wound the way Godot takes for a front face (clockwise seen from in front), whichever way the corners
## were given, so the light falls on the side that faces it.
static func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, e: Vector3, normal: Vector3, color: Color) -> void:
	st.set_color(color)
	st.set_normal(normal)
	var order := [a, b, c, a, c, e] if (b - a).cross(c - a).dot(normal) < 0.0 else [a, c, b, a, e, c]
	for v in order:
		st.add_vertex(v)


## The side of column (x, z) toward `s` from `low` up to `top`.
static func _side(st: SurfaceTool, x: int, z: int, s: Vector2i, low: float, top: float, color: Color) -> void:
	var x0 := float(x)
	var z0 := float(z)
	var normal := Vector3(s.x, 0, s.y)
	match s:
		Vector2i(0, -1):
			_quad(st, Vector3(x0, top, z0), Vector3(x0 + 1, top, z0), Vector3(x0 + 1, low, z0), Vector3(x0, low, z0), normal, color)
		Vector2i(1, 0):
			_quad(st, Vector3(x0 + 1, top, z0), Vector3(x0 + 1, top, z0 + 1), Vector3(x0 + 1, low, z0 + 1), Vector3(x0 + 1, low, z0), normal, color)
		Vector2i(0, 1):
			_quad(st, Vector3(x0 + 1, top, z0 + 1), Vector3(x0, top, z0 + 1), Vector3(x0, low, z0 + 1), Vector3(x0 + 1, low, z0 + 1), normal, color)
		_:
			_quad(st, Vector3(x0, top, z0 + 1), Vector3(x0, top, z0), Vector3(x0, low, z0), Vector3(x0, low, z0 + 1), normal, color)


## A box from `lo` to `hi`: its top in `top_color`, its sides in `side_color` (no bottom: it stands on the ground).
static func box(st: SurfaceTool, lo: Vector3, hi: Vector3, top_color: Color, side_color: Color) -> int:
	_quad(st, Vector3(lo.x, hi.y, lo.z), Vector3(hi.x, hi.y, lo.z), Vector3(hi.x, hi.y, hi.z), Vector3(lo.x, hi.y, hi.z), Vector3.UP, top_color)
	_quad(st, Vector3(lo.x, hi.y, lo.z), Vector3(hi.x, hi.y, lo.z), Vector3(hi.x, lo.y, lo.z), Vector3(lo.x, lo.y, lo.z), Vector3.FORWARD, side_color)
	_quad(st, Vector3(hi.x, hi.y, lo.z), Vector3(hi.x, hi.y, hi.z), Vector3(hi.x, lo.y, hi.z), Vector3(hi.x, lo.y, lo.z), Vector3.RIGHT, side_color)
	_quad(st, Vector3(hi.x, hi.y, hi.z), Vector3(lo.x, hi.y, hi.z), Vector3(lo.x, lo.y, hi.z), Vector3(hi.x, lo.y, hi.z), Vector3.BACK, side_color)
	_quad(st, Vector3(lo.x, hi.y, hi.z), Vector3(lo.x, hi.y, lo.z), Vector3(lo.x, lo.y, lo.z), Vector3(lo.x, lo.y, hi.z), Vector3.LEFT, side_color)
	return 5


## The stand-ins of a chunk (batch 1): the town buildings whose corner is in it, the town wall's pieces on it and the family's built
## pieces on it, as boxes. Returns the faces made.
func _props(st: SurfaceTool, c: Vector2i) -> int:
	var n := int(setting("chunk"))
	var rect := Rect2i(c.x * n, c.y * n, n, n)
	var ph: Dictionary = setting("placeholders")
	var made := 0
	var bd: Dictionary = ph["buildings"]
	for b in GameTown.in_rect(rect):
		if not rect.has_point(Vector2i(int(b["x"]), int(b["z"]))):
			continue   # each building once, in the chunk of its corner
		var base := float(column(d.seed_value, int(b["x"]) + int(b["w"]) / 2, int(b["z"]) + int(b["h"]) - 1)["top"])
		var hgt := float(bd["heights"].get(str(b["kind"]), bd["height"]))
		made += box(st, Vector3(float(b["x"]), base, float(b["z"])), Vector3(float(b["x"] + b["w"]), base + hgt, float(b["z"] + b["h"])), _rgb(bd["roof"]), _rgb(bd["wall"]))
	var wd: Dictionary = ph["walls"]
	for p in GameWalls.pieces_in(rect):
		var x := float(int(p["x"]))
		var z := float(int(p["z"]))
		var k := str(p["k"])
		var base := float(column(d.seed_value, int(p["x"]), int(p["z"]))["top"])
		var lo := base
		var hi := base + float(wd.get(k, wd["wall"]))
		if k == "gate":   # the lintel over the passage: a walker goes under it
			lo = base + float(wd["lintel"])
			hi = lo + float(wd["lintel_tiles"])
		made += box(st, Vector3(x, lo, z), Vector3(x + 1.0, hi, z + 1.0), _rgb(wd["top"]), _rgb(wd["color"]))
	var pieces: Dictionary = ph["pieces"]
	var storey := float(ph["storey_tiles"])
	for key in d.built:
		var parts := str(key).split(",")
		if parts.size() != 3:
			continue
		var x := int(parts[0])
		var y := int(parts[1])
		var z := int(parts[2])
		if not rect.has_point(Vector2i(x, z)) or y > GameBuild.SURFACE:
			continue   # (underground pieces are not drawn in batch 1)
		var kind := str(d.built[key])
		var base := float(column(d.seed_value, x, z)["top"]) + float(GameBuild.SURFACE - y) * storey
		var hgt := float(pieces.get(kind, 1.0))
		var col := GroundArt.base_color(kind) if GameSandbox.data()["tiles"]["colors"].has(kind) else Color(0.6, 0.5, 0.4)
		var inset := 0.0 if kind in ["wall", "door", "floor", "road", "roof"] else 0.2
		made += box(st, Vector3(float(x) + inset, base, float(z) + inset), Vector3(float(x) + 1.0 - inset, base + hgt, float(z) + 1.0 - inset), col, col.darkened(0.25))
	return made


# ---------------------------------------------------------------- the figures and the markers

## The figures to draw this frame: [{key, tex, x, z, h (world units tall), w (wide), flip, tint, lift}]; each is a Sprite3D billboard
## (nearest filter, alpha cut to discard) standing on the ground at (x, z). Those not listed are taken away.
func set_figures(list: Array) -> void:
	var seen := {}
	for f in list:
		var key := str(f["key"])
		seen[key] = true
		var s: Sprite3D = sprites.get(key)
		if s == null:
			s = Sprite3D.new()
			s.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
			s.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
			s.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
			s.shaded = false
			s.double_sided = true
			figures_root.add_child(s)
			sprites[key] = s
		var tex: Texture2D = f["tex"]
		var region := Rect2(Vector2.ZERO, Vector2(tex.get_width(), tex.get_height()))
		if tex is AtlasTexture:   # a sprite packed into SpriteArt's atlas: the page and the region
			region = (tex as AtlasTexture).region
			s.texture = (tex as AtlasTexture).atlas
			s.region_enabled = true
			s.region_rect = region
		else:
			s.texture = tex
			s.region_enabled = false
		var h := float(f["h"])
		s.pixel_size = h / maxf(1.0, region.size.y)
		s.offset = Vector2(0.0, region.size.y * 0.5)   # standing on its position
		s.flip_h = bool(f.get("flip", false))
		s.modulate = f.get("tint", Color.WHITE)
		var x := float(f["x"])
		var z := float(f["z"])
		s.position = Vector3(x, stand_y(x, z) + float(f.get("lift", 0.0)), z)
		s.set_meta("h", h)
		s.set_meta("w", h * region.size.x / maxf(1.0, region.size.y))
		s.visible = true
		s.set_meta("xray", bool(f.get("xray", false)))
		if bool(f.get("xray", false)):
			_ghost(key, s)
	for k in sprites.keys():
		if not seen.has(k):
			(sprites[k] as Sprite3D).queue_free()
			sprites.erase(k)
	for k in ghosts.keys():
		if not seen.has(k) or not bool(sprites[k].get_meta("xray", false)):
			(ghosts[k] as Sprite3D).queue_free()
			ghosts.erase(k)


## The see-through copy of a figure, drawn over whatever stands in front of it (no depth test), so the heir and the party show
## through a building or a hill between them and the camera.
func _ghost(key: String, s: Sprite3D) -> void:
	var g: Sprite3D = ghosts.get(key)
	if g == null:
		g = Sprite3D.new()
		g.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
		g.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
		g.alpha_cut = SpriteBase3D.ALPHA_CUT_DISABLED
		g.transparent = true
		g.no_depth_test = true
		g.shaded = false
		g.double_sided = true
		g.render_priority = 1
		figures_root.add_child(g)
		ghosts[key] = g
	g.texture = s.texture
	g.region_enabled = s.region_enabled
	g.region_rect = s.region_rect
	g.pixel_size = s.pixel_size
	g.offset = s.offset
	g.flip_h = s.flip_h
	g.position = s.position
	var c: Color = s.modulate
	g.modulate = Color(c.r, c.g, c.b, float(setting("figures")["xray_alpha"]))


## The small boxes for things on the ground that have no 3D art yet: [{kind (a `markers` entry), x, z, w?, h? (tiles; else the kind's
## size)}]. Built again only when the list changes.
func set_markers(list: Array) -> void:
	var key := str(list.hash())
	if key == _marker_key:
		return
	_marker_key = key
	var md: Dictionary = setting("placeholders")["markers"]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var made := 0
	for m in list:
		var spec: Dictionary = md.get(str(m["kind"]), {})
		if spec.is_empty():
			continue
		var sz := float(spec["size"])
		var w := float(m.get("w", sz))
		var dd := float(m.get("h", sz))
		var x := float(m["x"])
		var z := float(m["z"])
		var base := stand_y(x, z)
		var c := _rgb(spec["color"])
		made += box(st, Vector3(x - w * 0.5, base, z - dd * 0.5), Vector3(x + w * 0.5, base + float(spec["height"]), z + dd * 0.5), c, c.darkened(0.25))
	markers.mesh = st.commit() if made > 0 else null


# ---------------------------------------------------------------- the check

static func validate() -> Array:
	var bad: Array = []
	var dat := data()
	for k in ["pixel_scale", "use_graphics_scale", "yaw", "pitch", "distance", "far", "cell_scale", "height_step", "height_unit", "chunk", "keep",
			"builds_per_frame", "view_depth", "follow_seconds", "snap_tiles", "screen_relative_moves", "pick", "ground", "water", "light", "figures", "placeholders"]:
		if not dat.has(k):
			bad.append("world3d.json: %s is missing" % k)
	if not bad.is_empty():
		return bad
	if int(dat["pixel_scale"]) < 1 or int(dat["pixel_scale"]) > 8:
		bad.append("world3d.json: pixel_scale must be 1 to 8")
	if float(dat["pitch"]) < 10.0 or float(dat["pitch"]) > 89.0:
		bad.append("world3d.json: pitch must be between 10 and 89 degrees (the camera looks down on the world)")
	if float(dat["cell_scale"]) <= 0.0 or float(dat["height_unit"]) <= 0.0:
		bad.append("world3d.json: cell_scale and height_unit must be above 0")
	if int(dat["height_step"]) < 1:
		bad.append("world3d.json: height_step must be at least 1")
	if int(dat["chunk"]) < 4 or int(dat["keep"]) < 0 or int(dat["builds_per_frame"]) < 0:
		bad.append("world3d.json: chunk must be at least 4, keep and builds_per_frame 0 or more")
	if float(dat["distance"]) <= 0.0 or float(dat["far"]) <= float(dat["distance"]):
		bad.append("world3d.json: the camera's far plane must lie beyond its distance")
	if float(dat["follow_seconds"]) < 0.0 or float(dat["view_depth"]) <= 0.0 or float(dat["snap_tiles"]) <= 0.0:
		bad.append("world3d.json: follow_seconds must be 0 or more, view_depth and snap_tiles above 0")
	for k in ["above", "below", "max_cells"]:
		if not (dat["pick"] as Dictionary).has(k) or float(dat["pick"][k]) <= 0.0:
			bad.append("world3d.json: pick.%s must be above 0" % k)
	var colors := [["ground", "side_color"], ["water", "color"], ["water", "ford_color"], ["light", "sun_color"], ["light", "ambient_color"], ["light", "background"],
		["placeholders", "buildings", "wall"], ["placeholders", "buildings", "roof"], ["placeholders", "walls", "color"], ["placeholders", "walls", "top"]]
	for path in colors:
		var v: Variant = dat
		for part in path:
			v = (v as Dictionary).get(part) if typeof(v) == TYPE_DICTIONARY else null
		if typeof(v) != TYPE_ARRAY or (v as Array).size() != 3:
			bad.append("world3d.json: %s needs [r, g, b]" % ".".join(path))
	for k in ["top_jitter", "side_shade", "side_mix"]:
		if not (dat["ground"] as Dictionary).has(k):
			bad.append("world3d.json: ground.%s is missing" % k)
	for k in ["alpha", "lift", "ford_alpha"]:
		if not (dat["water"] as Dictionary).has(k):
			bad.append("world3d.json: water.%s is missing" % k)
	for k in ["sun_yaw", "sun_pitch", "day_energy", "night_energy", "ambient_day", "ambient_night", "tint_share"]:
		if not (dat["light"] as Dictionary).has(k):
			bad.append("world3d.json: light.%s is missing" % k)
	for k in ["tint_share", "xray_alpha"]:
		if not (dat["figures"] as Dictionary).has(k):
			bad.append("world3d.json: figures.%s is missing" % k)
	var ph: Dictionary = dat["placeholders"]
	for k in ["storey_tiles", "buildings", "walls", "pieces", "node_tiles", "markers"]:
		if not ph.has(k):
			bad.append("world3d.json: placeholders.%s is missing" % k)
	if not bad.is_empty():
		return bad
	for kind in GameBuild.pieces():
		if not (ph["pieces"] as Dictionary).has(kind):
			bad.append("world3d.json: placeholders.pieces has no height for the built piece '%s'" % kind)
	for kind in ph["pieces"]:
		if not GameBuild.pieces().has(kind):
			bad.append("world3d.json: placeholders.pieces names '%s', which is not a piece" % kind)
	for kind in ph["buildings"].get("heights", {}):
		if not (GameTown.data().get("sizes", {}) as Dictionary).has(kind) and kind != "house" and kind != "board":
			bad.append("world3d.json: placeholders.buildings.heights names '%s', which is no building's kind" % kind)
	for k in ["wall", "tower", "jamb", "lintel", "lintel_tiles"]:
		if not (ph["walls"] as Dictionary).has(k):
			bad.append("world3d.json: placeholders.walls.%s is missing" % k)
	for k in ph["markers"]:
		var m: Dictionary = ph["markers"][k]
		if not m.has("size") or not m.has("height") or typeof(m.get("color")) != TYPE_ARRAY or (m["color"] as Array).size() != 3:
			bad.append("world3d.json: marker '%s' needs size, height and an [r, g, b] colour" % k)
	return bad
