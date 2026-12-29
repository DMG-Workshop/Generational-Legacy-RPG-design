## The 2.5D backdrops of the screens that frame the game: the title's slowly turning diorama of the family's home town on its hill
## (behind the main menu and its founding and slots pages), and the life screen's small diorama of the heir's place (a town, the
## wilds by biome, a dungeon's mouth) in a framed window beside the journal, lit by GameDay.look and the weather's fog. Drawn only
## when the Graphics setting World view is 2.5D (GraphicsSettings.world_view() == "25d"); with "top" no node is made. The technique is
## the 2.5D world view's and the battle stage's: the diorama is drawn into a small SubViewport, shown scaled up with nearest filtering
## (every rendered pixel a crisp square), seen by an orthographic Camera3D at the world view's yaw and pitch. Small helpers (the
## quads and boxes) are copied, not shared, so nothing here depends on the world view.
##
## Everything is built once when the screen shows (and again on the life screen only when the place changes); the life screen's
## diorama is drawn once (UPDATE_ONCE) and again only when its window moves or the light changes. The title turns a few frames a
## second (`title.fps`); with reduced motion, or under a Graphics preset in `still_presets`, it holds still and is drawn once. Under
## the battery saver (`skip_battery_saver`) nothing is made. All numbers are data/art/backdrop3d.json.
##
## A rendering node: it reads the dynasty and draws, never changes it, draws no die (every placement is a hash of the place), and
## takes no input (every Control in it ignores the mouse), so the screen's buttons are reached through it.
extends Control

const UiSettings := preload("res://ui/play/ui_settings.gd")
const GraphicsSettings := preload("res://ui/play/graphics_settings.gd")
const GroundArt := preload("res://ui/play/ground_art.gd")
const BuildingArt := preload("res://ui/play/building_art.gd")
const SpriteArt := preload("res://ui/play/sprite_art.gd")
const PATH := "res://data/art/backdrop3d.json"
const MODES := ["title", "life"]
const KINDS := ["town", "wilds", "dungeon"]
## Each prop shape and how many colours it uses.
const SHAPE_COLORS := {"broad": 3, "pine": 3, "dead": 1, "rock": 2, "bush": 2, "reeds": 2, "stone": 2, "mushroom": 2, "brazier": 2}
const SIDES := [Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0)]

static var _cache: Dictionary = {}
static var _ground_tex: Dictionary = {}

var mode := "life"                # "title" or "life"
var d: GameDynasty                # the life screen's house (null on the title)
var scene: Dictionary = {}        # scene_of: {kind, place, biome, home}
var key := ""                     # what was built: rebuilt only when it changes
var look: Dictionary = {}         # the light in use (GameDay.look, or the title's own cycle)
var frame: Control                # the life screen's window the diorama shows in (null: the whole backdrop)
var strips: Array = []            # controls over the diorama that get a dark strip under them (the title's subtitle)
var viewport: SubViewport
var clip: Control
var shown: TextureRect
var strip_layer: Control
var camera: Camera3D
var sun: DirectionalLight3D
var env: Environment
var root3d: Node3D
var heir_sprite: Sprite3D
var animating := false
var pixel_scale := 3.0           # layout pixels a rendered pixel covers (GraphicsSettings.sharpness)
var vp_size := Vector2i(2, 2)
var yaw := 45.0
var builds := 0                   # times the diorama was built (tests)
var draws := 0                    # times a picture was asked for (tests)
var _t := 0.0
var _acc := 0.0
var _top := 4.0                   # the highest thing in the diorama (world y), for the camera's fit
var _mat_glow: StandardMaterial3D


# ---------------------------------------------------------------- the data

static func data() -> Dictionary:
	if _cache.is_empty():
		_cache = GameData.load_json(PATH)
	return _cache


static func setting(k: String) -> Variant:
	return data()[k]


static func reset() -> void:
	_cache = {}
	_ground_tex = {}


static func _rgb(v: Variant, alpha: float = 1.0) -> Color:
	var a: Array = v
	return Color(float(a[0]), float(a[1]), float(a[2]), alpha)


static func _r(a: int, b: int, c: int, e: int) -> float:
	return float(GroundArt.mix(a, b, c, e) % 100000) / 100000.0


## Whether a backdrop is drawn at all: the World view is 2.5D and the battery saver (if the data says so) is off.
static func wanted() -> bool:
	if GraphicsSettings.world_view() != "25d":
		return false
	return not (bool(setting("skip_battery_saver")) and GraphicsSettings.battery_saver())


## Whether the title holds still: reduced motion, or a Graphics preset the data names.
static func still() -> bool:
	return UiSettings.reduced_motion() or (setting("still_presets") as Array).has(GraphicsSettings.preset())


## Puts a backdrop behind everything `host` holds (just over the skin's night sky), or nothing when it is not wanted. Returns it or null.
static func attach(host: Control, p_mode: String, dyn: GameDynasty = null) -> Control:
	if not wanted():
		return null
	var b: Control = load("res://ui/play/backdrop3d.gd").new()
	b.setup(p_mode, dyn)
	host.add_child(b)
	var sky := host.get_node_or_null("SkinBackdrop")
	host.move_child(b, sky.get_index() + 1 if sky != null else 0)
	return b


## The scene for a place: {kind (town, wilds, dungeon), place, biome, home (the family's own town)}. Pure.
static func scene_of(place_id: String) -> Dictionary:
	var p := GameWorld.place(place_id)
	var start := str(GameData.world.get("start", ""))
	var kind := str(p.get("type", "wilds"))
	if not KINDS.has(kind):
		kind = "wilds"
	var biomes: Dictionary = setting("biomes")
	var biome := str(setting("default_biome"))
	for b in p.get("biomes", []):
		if biomes.has(str(b)):
			biome = str(b)
			break
	return {"kind": kind, "place": place_id, "biome": biome, "home": place_id == start}


## The title's place: the data's, else the world's starting town (the family's home).
static func title_place() -> String:
	var p := str(setting("title")["place"])
	return p if p != "" else str(GameData.world.get("start", ""))


# ---------------------------------------------------------------- the layout (pure: the place and the data)

## The height of the ground at a tile (world y): a hill round the middle (or the dungeon's mound), stepped.
static func ground_y(sc: Dictionary, x: int, z: int) -> float:
	var isl: Dictionary = setting("island")
	var h := 0.0
	var cx := 0.0
	var cz := 0.0
	var rad := float(isl["hill_radius"])
	if str(sc["kind"]) == "dungeon":
		var m: Dictionary = setting("scenes")["dungeon"]["mound"]
		h = float(m["height"])
		cx = float(m["x"])
		cz = float(m["z"])
		rad = float(m["radius"])
	elif str(sc["kind"]) == "town":
		h = float(setting("scenes")["town"]["hill"])
	else:
		h = float(setting("biomes")[sc["biome"]]["hill"])
	var dist := Vector2(x + 0.5 - cx, z + 0.5 - cz).length()
	var v := h * maxf(0.0, 1.0 - (dist / rad) * (dist / rad))
	var step := float(isl["step"])
	return floorf(v / step) * step


## The water's level for a scene, or -INF where it has none.
static func water_y(sc: Dictionary) -> float:
	if str(sc["kind"]) != "wilds":
		return -INF
	return float(setting("biomes")[sc["biome"]].get("water", -INF))


## The town's buildings: [{kind, style, x, z, w, h}], from the slots: the family's house first in the home town, then the services the
## town has (in the data's order), then plain houses.
static func buildings(sc: Dictionary) -> Array:
	if str(sc["kind"]) != "town":
		return []
	var t: Dictionary = setting("scenes")["town"]
	var services: Array = GameWorld.place(str(sc["place"])).get("services", [])
	var kinds: Array = []
	if bool(sc["home"]):
		kinds.append(str(t["home_kind"]))
	for k in t["kinds"]:
		if services.has(str(k)) or services.is_empty():
			kinds.append(str(k))
	var out: Array = []
	var ph := str(sc["place"]).hash()
	var slots: Array = t["slots"]
	for i in slots.size():
		var s: Dictionary = slots[i]
		var kind := str(kinds[i]) if i < kinds.size() else "house"
		out.append({"kind": kind, "style": (ph + i) & 0xff, "x": int(s["x"]), "z": int(s["z"]), "w": int(s["w"]), "h": int(s["h"]), "place": str(sc["place"])})
	return out


## The heir's spot (tiles): before the first building's door in a town, before the mouth of a dungeon, in the middle of the wilds.
static func heir_spot(sc: Dictionary) -> Vector2:
	match str(sc["kind"]):
		"town":
			var b: Dictionary = buildings(sc)[0]
			return Vector2(float(b["x"]) + float(b["w"]) * 0.5 + 1.5, float(b["z"]) + float(b["h"]) + 1.5)
		"dungeon":   # beside the mouth (to the camera's left of it), not in front of it
			var mo: Dictionary = setting("scenes")["dungeon"]["mouth"]
			return Vector2(-float(mo["width"]) * 0.5 - 1.0, float(mo["z"]) + 3.5)
	return Vector2(0.5, 1.5)


## The props: [{kind, shape, x, z, h, n}] placed by hashes of the place (never a die), off the buildings, the road, the wall's ring,
## the mouth and the clear ground round the heir's spot. The same place always gives the same props.
static func props(sc: Dictionary) -> Array:
	var list: Array
	var kind := str(sc["kind"])
	if kind == "wilds":
		list = setting("biomes")[sc["biome"]]["props"]
	else:
		list = setting("scenes")[kind]["props"]
	var half := int(setting("island")["half"])
	var kinds: Dictionary = setting("kinds")
	var clear := float(setting("scenes")[kind]["clear"])
	var spot := heir_spot(sc)
	var blocked: Array = []
	for b in buildings(sc):
		blocked.append(Rect2(float(b["x"]) - 1.0, float(b["z"]) - 1.0, float(b["w"]) + 2.0, float(b["h"]) + 3.0))
	if kind == "town":
		var rd: Dictionary = setting("scenes")["town"]["road"]
		blocked.append(Rect2(-float(rd["width"]) - 1.0, 0.0, float(rd["width"]) * 2.0 + 2.0, float(half) + 1.0))
	if kind == "dungeon":
		var mo: Dictionary = setting("scenes")["dungeon"]["mouth"]
		blocked.append(Rect2(-float(mo["width"]) - 1.5, float(mo["z"]) - float(mo["depth"]) - 1.0, float(mo["width"]) * 2.0 + 3.0, float(mo["depth"]) + 5.0))
	var ring := -1
	if kind == "town":
		ring = int(setting("scenes")["town"]["wall"]["radius"])
	var ph := str(sc["place"]).hash()
	var water := water_y(sc)
	var out: Array = []
	for e in list:
		var k: Dictionary = kinds[str(e["kind"])]
		var kh := str(e["kind"]).hash()
		for i in int(e["count"]):
			for attempt in 8:
				var x := -half + 1 + int(_r(ph, kh, i, attempt * 2) * float(half * 2 - 2))
				var z := -half + 1 + int(_r(ph, kh, i, attempt * 2 + 1) * float(half * 2 - 2))
				var p := Vector2(x + 0.5, z + 0.5)
				if p.distance_to(spot) < clear + 1.0:
					continue
				if blocked.any(func(r: Rect2): return r.has_point(p)):
					continue
				if ring > 0 and maxi(absi(x), absi(z)) >= ring - 1 and maxi(absi(x), absi(z)) <= ring:
					continue
				if str(k["shape"]) != "reeds" and ground_y(sc, x, z) <= water:
					continue
				var sz: Array = k["size"]
				out.append({"kind": str(e["kind"]), "shape": str(k["shape"]), "x": p.x, "z": p.y,
					"h": lerpf(float(sz[0]), float(sz[1]), _r(ph, kh, i, 99)), "n": i})
				break
	return out


# ---------------------------------------------------------------- set up

func setup(p_mode: String, dyn: GameDynasty) -> void:
	mode = p_mode
	d = dyn
	name = "Backdrop3D"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_meta("skin_done", true)
	set_meta("skin_screen_done", true)
	clip = Control.new()
	clip.name = "Clip"
	clip.clip_contents = true
	clip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(clip)
	viewport = SubViewport.new()
	viewport.name = "Viewport"
	viewport.own_world_3d = true
	viewport.msaa_3d = Viewport.MSAA_DISABLED
	viewport.transparent_bg = mode == "title"
	viewport.size = Vector2i(2, 2)
	viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(viewport)
	shown = TextureRect.new()
	shown.name = "Shown"
	shown.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	shown.stretch_mode = TextureRect.STRETCH_SCALE
	shown.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	shown.mouse_filter = Control.MOUSE_FILTER_IGNORE
	shown.texture = viewport.get_texture()
	clip.add_child(shown)
	strip_layer = Control.new()
	strip_layer.name = "Strips"
	strip_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	strip_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	strip_layer.draw.connect(_draw_strips)
	add_child(strip_layer)
	var world := Node3D.new()
	world.name = "World"
	viewport.add_child(world)
	env = Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR if mode == "title" else Environment.BG_COLOR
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
	sun.shadow_enabled = false
	world.add_child(sun)
	root3d = Node3D.new()
	root3d.name = "Diorama"
	world.add_child(root3d)
	_mat_glow = StandardMaterial3D.new()
	_mat_glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mat_glow.vertex_color_use_as_albedo = true
	_mat_glow.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	yaw = float(setting("yaw"))
	animating = mode == "title" and not still()
	set_process(animating)
	resized.connect(_fit)
	GraphicsSettings.on_sharpness(self, _fit)
	refresh()


func _ready() -> void:
	set_process(animating)   # a script with _process is set processing when it is ready: only the turning title is
	_fit()


## Builds the diorama again if the place (or the heir) changed, and sets the light. The life screen calls it after each action.
func refresh() -> void:
	var place := title_place() if mode == "title" or d == null else str(d.world.location)
	var k := place
	if mode == "life" and d != null:
		k += "|%s|%d|%s" % [d.heir.name, d.gen, str(d.heir.equipment.hash())]
	if k != key:
		key = k
		scene = scene_of(place)
		_build()
	look = _title_look(0.0) if mode == "title" else (GameDay.look(d) if d != null else {})
	_light()
	_redraw()


## The life screen's window: the diorama is drawn into it alone (its rect, followed as it moves).
func set_frame(c: Control) -> void:
	frame = c
	c.resized.connect(_fit)
	c.item_rect_changed.connect(_fit)
	_fit()


## A control over the diorama that gets a dark strip under it (`title.strip_alpha`), so its text stays readable.
func add_strip(c: Control) -> void:
	strips.append(c)
	c.item_rect_changed.connect(strip_layer.queue_redraw)
	c.visibility_changed.connect(strip_layer.queue_redraw)
	strip_layer.queue_redraw()


func _draw_strips() -> void:
	var t: Dictionary = setting("title")
	var col := _rgb(t["strip_color"], float(t["strip_alpha"]))
	for c in strips:
		if is_instance_valid(c) and (c as Control).is_visible_in_tree():
			var r := Rect2((c as Control).global_position - global_position, (c as Control).size).grow(float(t["strip_pad"]))
			strip_layer.draw_rect(r, col)


# ---------------------------------------------------------------- building the diorama

func _build() -> void:
	builds += 1
	for c in root3d.get_children():
		root3d.remove_child(c)
		c.queue_free()
	heir_sprite = null
	var isl: Dictionary = setting("island")
	var half := int(isl["half"])
	var base := float(isl["base"])
	var earth := _rgb(isl["earth"])
	var solid := SurfaceTool.new()
	solid.begin(Mesh.PRIMITIVE_TRIANGLES)
	var top := SurfaceTool.new()
	top.begin(Mesh.PRIMITIVE_TRIANGLES)
	var glow := SurfaceTool.new()
	glow.begin(Mesh.PRIMITIVE_TRIANGLES)
	var glows := 0
	var ground := _ground_kind()
	var n := float(maxi(1, int(isl["texture_tiles"])))
	var water := water_y(scene)
	var wet := SurfaceTool.new()
	wet.begin(Mesh.PRIMITIVE_TRIANGLES)
	var wets := 0
	_top = 1.0
	for z in range(-half, half):
		for x in range(-half, half):
			var y := ground_y(scene, x, z)
			var uv := [Vector2(x, z) / n, Vector2(x + 1, z) / n, Vector2(x + 1, z + 1) / n, Vector2(x, z + 1) / n]
			var shade := 1.0 - 0.06 * _r(x, z, 3, 0)
			_tquad(top, [Vector3(x, y, z), Vector3(x + 1, y, z), Vector3(x + 1, y, z + 1), Vector3(x, y, z + 1)], uv, Vector3.UP, Color(shade, shade, shade))
			for s in SIDES:
				var nx: int = x + s.x
				var nz: int = z + s.y
				var ny := base if absi(nx) > half or nx < -half or nx >= half or nz < -half or nz >= half else ground_y(scene, nx, nz)
				if ny < y:
					_side(solid, x, z, s, ny, y, earth.darkened(0.12 if s.x != 0 else 0.0))
			if y < water:
				wets += 1
				_quad(wet, Vector3(x, water, z), Vector3(x + 1, water, z), Vector3(x + 1, water, z + 1), Vector3(x, water, z + 1), Vector3.UP, Color(0.3, 0.5, 0.62, 0.75))
	if str(scene["kind"]) == "town":
		glows += _town(solid, glow)
	elif str(scene["kind"]) == "dungeon":
		glows += _mouth(solid, glow)
	for p in props(scene):
		var k: Dictionary = setting("kinds")[str(p["kind"])]
		var cols: Array = (k["colors"] as Array).map(func(c): return _rgb(c))
		var gy := maxf(ground_y(scene, floori(float(p["x"])), floori(float(p["z"]))), water if str(p["shape"]) == "reeds" and water > -INF else -INF)
		var made := _shape(solid, glow, Transform3D(Basis.IDENTITY, Vector3(float(p["x"]), gy, float(p["z"]))), str(p["shape"]), float(p["h"]), cols, int(p["n"]) + str(p["kind"]).hash())
		glows += made.y
		_top = maxf(_top, gy + float(p["h"]))
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 1.0
	mat.metallic_specular = 0.0
	_add_mesh("Solid", solid.commit(), mat)
	var gmat := StandardMaterial3D.new()
	gmat.albedo_texture = ground_texture(ground)
	gmat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	gmat.texture_repeat = true
	gmat.vertex_color_use_as_albedo = true
	gmat.roughness = 1.0
	gmat.metallic_specular = 0.0
	_add_mesh("Ground", top.commit(), gmat)
	if wets > 0:
		var wm := StandardMaterial3D.new()
		wm.vertex_color_use_as_albedo = true
		wm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		wm.roughness = 1.0
		wm.metallic_specular = 0.0
		_add_mesh("Water", wet.commit(), wm)
	if glows > 0:
		_add_mesh("Glow", glow.commit(), _mat_glow)
	if mode == "life" and d != null and bool(setting("life")["heir"]):
		_heir()


func _add_mesh(n: String, m: Mesh, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = n
	mi.mesh = m
	mi.material_override = mat
	root3d.add_child(mi)
	return mi


func _ground_kind() -> String:
	if str(scene["kind"]) == "dungeon":
		return str(setting("scenes")["dungeon"]["ground"])
	return str(setting("biomes")[scene["biome"]]["ground"])


## The ground's repeating texture (GroundArt's look of the kind, its variants by the tile's hash), made once per kind.
static func ground_texture(kind: String) -> ImageTexture:
	if _ground_tex.has(kind):
		return _ground_tex[kind]
	var n := maxi(1, int(setting("island")["texture_tiles"]))
	var px := GroundArt.px()
	var img := Image.create(n * px, n * px, false, Image.FORMAT_RGBA8)
	for z in n:
		for x in n:
			if GroundArt.has_kind(kind):
				GroundArt.paint_ground(img, x * px, z * px, px, kind, GroundArt.variant_at(kind, x, z), 0)
			else:
				img.fill_rect(Rect2i(x * px, z * px, px, px), GroundArt.base_color(kind))
	var tex := ImageTexture.create_from_image(img)
	_ground_tex[kind] = tex
	return tex


## The town: its buildings (a box whose south face is the BuildingArt picture's wall, a pitched roof, lit windows), the road to the
## first one's door and a low wall round it all with a gap for the road. Returns the glowing quads made.
func _town(solid: SurfaceTool, glow: SurfaceTool) -> int:
	var t: Dictionary = setting("scenes")["town"]
	var g := 0
	for b in buildings(scene):
		g += _building(solid, glow, b)
	var rd: Dictionary = t["road"]
	var rc := _rgb(rd["color"])
	var rw := int(rd["width"])
	for z in range(int(rd["from"][1]), int(rd["to"][1])):
		for x in range(-rw, rw):
			var y := ground_y(scene, x, z) + 0.03
			_quad(solid, Vector3(x, y, z), Vector3(x + 1, y, z), Vector3(x + 1, y, z + 1), Vector3(x, y, z + 1), Vector3.UP, rc.darkened(0.08 * _r(x, z, 5, 0)))
	var w: Dictionary = t["wall"]
	var r := int(w["radius"])
	var wh := float(w["height"])
	var gap := int(w["gap"])
	var c0 := _rgb(w["colors"][0])
	var c1 := _rgb(w["colors"][1])
	for z in range(-r, r + 1):
		for x in range(-r, r + 1):
			if maxi(absi(x), absi(z)) != r or (z == r and absi(x) <= gap):
				continue
			var y := ground_y(scene, x, z)
			var hh := wh + (0.4 if (x + z) % 2 == 0 else 0.0)
			_box(solid, Transform3D.IDENTITY, Vector3(x, y - 0.5, z), Vector3(x + 1, y + hh, z + 1), c0, c1)
	return g


func _building(solid: SurfaceTool, glow: SurfaceTool, b: Dictionary) -> int:
	var kind := str(b["kind"])
	var w := int(b["w"])
	var h := int(b["h"])
	var T := BuildingArt.TILE
	var land := LandHouseArt.of(b)
	var img: Image = BuildingArt.image(kind, int(b["style"]), w, h, 1.0, land)
	var lay := BuildingArt.layout(kind, int(b["style"]), w, h, 1.0, land)
	var cw := w * T
	var ch := h * T
	var crop := Rect2i(3, int(lay["roof_end"]), cw - 6, ch - 2 - int(lay["roof_end"]))
	var x0 := float(b["x"])
	var z0 := float(b["z"])
	var x1 := x0 + w
	var z1 := z0 + h
	var lo := INF
	var base := -INF
	for z in range(int(z0), int(z1)):
		for x in range(int(x0), int(x1)):
			var gy := ground_y(scene, x, z)
			base = maxf(base, gy)
			lo = minf(lo, gy)
	var wall_h := float(crop.size.y) / float(T) * float(setting("building_wall_scale"))
	var topy := base + wall_h
	var wl: Color = lay["wall"][0]
	var wd: Color = lay["wall"][1]
	var rl: Color = lay["roof"][0]
	var rdk: Color = lay["roof"][1]
	# the body: sides and back in the wall's colour, from below the lowest ground
	_box(solid, Transform3D.IDENTITY, Vector3(x0, lo - 0.5, z0), Vector3(x1, topy, z1), wl, wd)
	# the front, the picture's wall (its door, windows and signs)
	var front := StandardMaterial3D.new()
	front.albedo_texture = ImageTexture.create_from_image(img.get_region(crop))
	front.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	front.roughness = 1.0
	front.metallic_specular = 0.0
	var fs := SurfaceTool.new()
	fs.begin(Mesh.PRIMITIVE_TRIANGLES)
	var fz := z1 + 0.01
	_tquad(fs, [Vector3(x0, topy, fz), Vector3(x1, topy, fz), Vector3(x1, base, fz), Vector3(x0, base, fz)],
		[Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)], Vector3.BACK, Color.WHITE)
	_add_mesh("Front_" + kind, fs.commit(), front)
	# the roof, pitched along the longer side, its gables in the wall's colour
	var over := 0.3
	var ridge := topy + minf(float(w), float(h)) * 0.42
	var mz := (z0 + z1) * 0.5
	var ax0 := x0 - over
	var ax1 := x1 + over
	_quad(solid, Vector3(ax0, topy - 0.15, z0 - over), Vector3(ax1, topy - 0.15, z0 - over), Vector3(ax1, ridge, mz), Vector3(ax0, ridge, mz), Vector3(0, 1, -1).normalized(), rdk)
	_quad(solid, Vector3(ax0, ridge, mz), Vector3(ax1, ridge, mz), Vector3(ax1, topy - 0.15, z1 + over), Vector3(ax0, topy - 0.15, z1 + over), Vector3(0, 1, 1).normalized(), rl)
	_tri(solid, Vector3(x0, topy, z0), Vector3(x0, topy, z1), Vector3(x0, ridge, mz), Vector3.LEFT, wd)
	_tri(solid, Vector3(x1, topy, z0), Vector3(x1, topy, z1), Vector3(x1, ridge, mz), Vector3.RIGHT, wl)
	_top = maxf(_top, ridge)
	# lit windows: quads over the picture's windows, added to the picture as the light fails
	var g := 0
	var gc := _rgb(setting("glow")["color"])
	for r in lay["windows"]:
		var rr: Rect2i = r
		var u0 := float(rr.position.x - crop.position.x) / float(crop.size.x)
		var u1 := float(rr.end.x - crop.position.x) / float(crop.size.x)
		var v0 := float(rr.position.y - crop.position.y) / float(crop.size.y)
		var v1 := float(rr.end.y - crop.position.y) / float(crop.size.y)
		if u1 <= 0.0 or u0 >= 1.0 or v1 <= 0.0 or v0 >= 1.0:
			continue
		var gz := z1 + 0.03
		_quad(glow, Vector3(lerpf(x0, x1, u0), lerpf(topy, base, v0), gz), Vector3(lerpf(x0, x1, u1), lerpf(topy, base, v0), gz),
			Vector3(lerpf(x0, x1, u1), lerpf(topy, base, v1), gz), Vector3(lerpf(x0, x1, u0), lerpf(topy, base, v1), gz), Vector3.BACK, gc)
		g += 1
	return g


## A dungeon's mouth: a dark hollow cut into the front of the mound, framed by stone posts and a lintel in the dungeon's palette,
## with a fire either side. Returns the glowing quads made.
func _mouth(solid: SurfaceTool, glow: SurfaceTool) -> int:
	var mo: Dictionary = setting("scenes")["dungeon"]["mouth"]
	var pal: Dictionary = GameDungeonArt.theme(str(scene["place"])).get("palette", {})
	var cols: Array = (mo["colors"] as Array).map(func(k): return Color.html(str(pal.get(str(k), "#555555"))))
	var zc := float(mo["z"])
	var hw := float(mo["width"]) * 0.5
	var mh := float(mo["height"])
	var y := ground_y(scene, 0, int(zc) + 1)
	var dep := float(mo["depth"])
	_box(solid, Transform3D.IDENTITY, Vector3(-hw, y - 0.3, zc - dep), Vector3(hw, y + mh, zc), cols[2], cols[2])
	_box(solid, Transform3D.IDENTITY, Vector3(-hw - 0.7, y - 0.3, zc - 0.6), Vector3(-hw, y + mh, zc + 0.2), cols[0], cols[1])
	_box(solid, Transform3D.IDENTITY, Vector3(hw, y - 0.3, zc - 0.6), Vector3(hw + 0.7, y + mh, zc + 0.2), cols[0], cols[1])
	_box(solid, Transform3D.IDENTITY, Vector3(-hw - 1.0, y + mh, zc - 0.7), Vector3(hw + 1.0, y + mh + 0.7, zc + 0.3), cols[0], cols[1])
	var g := 0
	for sx in [-hw - 1.8, hw + 1.8]:
		var made := _shape(solid, glow, Transform3D(Basis.IDENTITY, Vector3(sx, y, zc + 1.0)), "brazier", 1.0, [cols[1], cols[3]], 0)
		g += made.y
	_top = maxf(_top, y + mh + 1.0)
	return g


## The heir standing at their spot, a billboard of their figure in their gear.
func _heir() -> void:
	var tex: Texture2D = SpriteArt.figure(d.heir)
	if tex == null:
		return
	var spot := heir_spot(scene)
	var s := Sprite3D.new()
	s.name = "Heir"
	s.texture = tex
	s.pixel_size = 1.0 / float(setting("figure_px_per_tile"))
	s.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	s.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	s.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	s.shaded = false
	s.centered = false
	s.offset = Vector2(-tex.get_width() * 0.5, 0)
	s.position = Vector3(spot.x, ground_y(scene, floori(spot.x), floori(spot.y)), spot.y)
	root3d.add_child(s)
	heir_sprite = s


# ---------------------------------------------------------------- the light

## The title's light: a slow day turning to night and back with the diorama (`title.day_seconds`), or still at `still_light`.
func _title_look(t: float) -> Dictionary:
	var td: Dictionary = setting("title")
	var lit := float(td["still_light"])
	if animating:
		lit = lerpf(float(td["light_low"]), float(td["light_high"]), 0.5 + 0.5 * cos(TAU * t / maxf(1.0, float(td["day_seconds"]))))
	var tints: Dictionary = GameDay.data()["tints"]
	var tint: Array = []
	for i in 3:
		tint.append(lerpf(float(tints["night"][i]), float(tints["day"][i]), lit))
	return {"light": lit, "tint": tint, "fog": 0.0, "night": lit < 0.3}


static func night_tint(lk: Dictionary, share: float) -> Color:
	var lit := clampf(float(lk.get("light", 1.0)), 0.0, 1.0)
	var tc: Array = lk.get("tint", [1.0, 1.0, 1.0])
	return Color.WHITE.lerp(Color(float(tc[0]), float(tc[1]), float(tc[2])), (1.0 - lit) * share)


## The sky behind the life screen's diorama: from night to day with the light, tinted, turned toward the fog's colour in a fog.
static func sky_color(lk: Dictionary) -> Color:
	var l: Dictionary = setting("light")
	var lit := clampf(float(lk.get("light", 1.0)), 0.0, 1.0)
	var sky := _rgb(l["night_sky"]).lerp(_rgb(l["day_sky"]), lit) * night_tint(lk, float(l["tint_share"]))
	var fog := clampf(float(lk.get("fog", 0.0)), 0.0, 1.0)
	return Color(sky.lerp(_rgb(setting("fog")["color"]) * Color(lit * 0.7 + 0.3, lit * 0.7 + 0.3, lit * 0.7 + 0.3), fog * float(setting("fog")["sky_share"])), 1.0)


func _light() -> void:
	var l: Dictionary = setting("light")
	var lit := clampf(float(look.get("light", 1.0)), 0.0, 1.0)
	var tint := night_tint(look, float(l["tint_share"]))
	sun.light_energy = lerpf(float(l["night_energy"]), float(l["day_energy"]), lit)
	sun.light_color = _rgb(l["sun_color"]) * tint
	env.ambient_light_color = _rgb(l["ambient_color"]) * tint
	env.ambient_light_energy = lerpf(float(l["ambient_night"]), float(l["ambient_day"]), lit)
	env.background_color = sky_color(look)
	var gd: Dictionary = setting("glow")
	var from := maxf(0.01, float(gd["from_light"]))
	var k := clampf((from - lit) / from, 0.0, 1.0) * float(gd["strength"])
	_mat_glow.albedo_color = Color(k, k, k)
	if heir_sprite != null:
		heir_sprite.modulate = tint.darkened((1.0 - lit) * 0.35)
	var fog := clampf(float(look.get("fog", 0.0)), 0.0, 1.0)
	env.fog_enabled = fog > 0.01
	if env.fog_enabled:
		var fd: Dictionary = setting("fog")
		var dist := float(setting("distance"))
		env.fog_mode = Environment.FOG_MODE_DEPTH
		env.fog_light_color = env.background_color
		env.fog_density = clampf(fog * float(fd["density"]), 0.0, 1.0)
		env.fog_depth_begin = dist - float(fd["begin"])
		env.fog_depth_end = dist + float(fd["end"])


# ---------------------------------------------------------------- the camera and the picture

## The rect the diorama is drawn in, in this node's coordinates: the window (life) or the whole backdrop (title).
func frame_rect() -> Rect2:
	if frame != null and is_instance_valid(frame) and frame.is_inside_tree():
		return Rect2(frame.global_position - global_position, frame.size)
	return Rect2(Vector2.ZERO, size)


## Sizes the picture to its frame: the viewport is the frame over the pixel scale, never more than the data's most (a phone's is
## smaller), shown scaled up in the clipped frame, and the camera fitted so the whole diorama shows.
func _fit() -> void:
	if viewport == null:
		return
	var fr := frame_rect()
	var area := Vector2(maxf(2.0, fr.size.x), maxf(2.0, fr.size.y))
	clip.position = fr.position
	clip.size = area
	var mx: Array = setting("max_size_mobile") if UiSettings.is_mobile() else setting("max_size")
	var least := int(setting("life")["pixel_scale"]) if mode == "life" else int(setting("pixel_scale"))
	pixel_scale = float(maxi(least, maxi(ceili(area.x / float(mx[0])), ceili(area.y / float(mx[1]))))) / GraphicsSettings.sharpness(self)   # (the data's most is for a 720-line window: a sharper screen has more)
	var want := Vector2i(maxi(2, ceili(area.x / pixel_scale)), maxi(2, ceili(area.y / pixel_scale)))
	if want != vp_size:
		vp_size = want
		viewport.size = vp_size
	shown.size = Vector2(vp_size) * pixel_scale
	shown.position = ((area - shown.size) * 0.5).floor()
	_place_camera()
	strip_layer.queue_redraw()
	_redraw()


## Screen pixels a world unit covers, so that the island (its width at any turn, its depth and height at the pitch) fills `fill`.
func px_per_unit() -> float:
	var fr := frame_rect()
	var half := float(setting("island")["half"])
	var p := deg_to_rad(float(setting("pitch")))
	var r := half * sqrt(2.0)
	var tall := 2.0 * r * sin(p) + (_top - float(setting("island")["base"])) * cos(p)
	var fill := float(setting("title")["fill"]) if mode == "title" else float(setting("life")["fill"])
	return maxf(0.5, fill * minf(fr.size.x / (2.0 * r), fr.size.y / tall))


func _place_camera() -> void:
	var b := Basis.from_euler(Vector3(deg_to_rad(-float(setting("pitch"))), deg_to_rad(yaw), 0.0))
	var ppu := px_per_unit()
	var fr := frame_rect()
	camera.size = float(vp_size.y) * pixel_scale / ppu
	var mid := Vector3(0.0, (_top + float(setting("island")["base"])) * 0.5, 0.0)
	var up := 0.0
	if mode == "life" and not scene.is_empty():   # the life screen looks closer, toward the heir's spot
		var spot := heir_spot(scene) * float(setting("life")["focus_heir"])
		mid = Vector3(spot.x, mid.y, spot.y)
	if mode == "title":
		up = (float(setting("title")["focus_y"]) - 0.5) * fr.size.y / ppu
	camera.transform = Transform3D(b, mid + b * Vector3(0.0, up, float(setting("distance"))))


func _redraw() -> void:
	draws += 1
	if viewport != null and not animating:
		viewport.render_target_update_mode = SubViewport.UPDATE_ONCE


func _process(dt: float) -> void:
	if not animating or viewport == null:
		return
	_t += dt
	_acc += dt
	var td: Dictionary = setting("title")
	if _acc < 1.0 / maxf(1.0, float(td["fps"])):
		return
	_acc = 0.0
	yaw = float(setting("yaw")) + 360.0 * _t / maxf(1.0, float(td["turn_seconds"]))
	look = _title_look(_t)
	_light()
	_place_camera()
	draws += 1
	viewport.render_target_update_mode = SubViewport.UPDATE_ONCE


# ---------------------------------------------------------------- shapes (as the battle stage's, copied)

static func _shape(s: SurfaceTool, g: SurfaceTool, xf: Transform3D, shape: String, h: float, c: Array, k: int) -> Vector2i:
	var f := 0
	var fl := 0
	match shape:
		"broad":
			f += _box(s, xf, Vector3(-0.12, 0, -0.12), Vector3(0.12, h * 0.42, 0.12), c[0], c[0].darkened(0.2))
			f += _box(s, xf, Vector3(-0.28 * h, h * 0.35, -0.28 * h), Vector3(0.28 * h, h * 0.75, 0.28 * h), c[1], c[2])
			f += _box(s, xf, Vector3(-0.17 * h, h * 0.72, -0.17 * h), Vector3(0.17 * h, h, 0.17 * h), c[1].lightened(0.08), c[2])
		"pine":
			f += _box(s, xf, Vector3(-0.1, 0, -0.1), Vector3(0.1, h * 0.3, 0.1), c[0], c[0].darkened(0.2))
			for t in [[0.2, 0.5, 0.26], [0.45, 0.75, 0.18], [0.7, 1.0, 0.1]]:
				var r := float(t[2]) * h
				f += _box(s, xf, Vector3(-r, float(t[0]) * h, -r), Vector3(r, float(t[1]) * h, r), c[1], c[2])
		"dead":
			f += _box(s, xf, Vector3(-0.09, 0, -0.09), Vector3(0.09, h, 0.09), c[0], c[0].darkened(0.25))
			f += _box(s, xf, Vector3(0.0, h * 0.58, -0.05), Vector3(0.32 * h, h * 0.66, 0.05), c[0], c[0].darkened(0.25))
			f += _box(s, xf, Vector3(-0.05, h * 0.74, -0.28 * h), Vector3(0.05, h * 0.8, 0.0), c[0], c[0].darkened(0.25))
		"rock":
			f += _box(s, xf, Vector3(-0.6 * h, 0, -0.45 * h), Vector3(0.5 * h, h * 0.62, 0.5 * h), c[0], c[1])
			f += _box(s, xf, Vector3(-0.32 * h, h * 0.55, -0.25 * h), Vector3(0.26 * h, h, 0.3 * h), c[0].lightened(0.06), c[1])
		"bush":
			f += _box(s, xf, Vector3(-0.5 * h, 0, -0.5 * h), Vector3(0.5 * h, h * 0.7, 0.5 * h), c[0], c[1])
			f += _box(s, xf, Vector3(-0.3 * h, h * 0.6, -0.3 * h), Vector3(0.3 * h, h, 0.3 * h), c[0].lightened(0.08), c[1])
		"reeds":
			for i in 3:
				var ox := (_r(k, i, 1, 0) - 0.5) * 0.6
				var oz := (_r(k, i, 2, 0) - 0.5) * 0.6
				var top := h * (0.7 + 0.3 * _r(k, i, 3, 0))
				f += _box(s, xf, Vector3(ox - 0.04, 0, oz - 0.04), Vector3(ox + 0.04, top, oz + 0.04), c[0], c[0].darkened(0.2))
				f += _box(s, xf, Vector3(ox - 0.07, top, oz - 0.07), Vector3(ox + 0.07, top + 0.15 * h, oz + 0.07), c[1], c[1].darkened(0.2))
		"stone":
			f += _box(s, xf, Vector3(-0.3 * h, 0, -0.16 * h), Vector3(0.3 * h, h, 0.16 * h), c[1], c[0])
		"mushroom":
			f += _box(s, xf, Vector3(-0.08 * h, 0, -0.08 * h), Vector3(0.08 * h, h * 0.6, 0.08 * h), c[0], c[0].darkened(0.15))
			f += _box(s, xf, Vector3(-0.35 * h, h * 0.55, -0.35 * h), Vector3(0.35 * h, h * 0.8, 0.35 * h), c[1], c[1].darkened(0.25))
		"brazier":
			f += _box(s, xf, Vector3(-0.1, 0, -0.1), Vector3(0.1, h * 0.6, 0.1), c[0], c[0].darkened(0.2))
			f += _box(s, xf, Vector3(-0.3, h * 0.6, -0.3), Vector3(0.3, h * 0.8, 0.3), c[0], c[0].darkened(0.2))
			_box(g, xf, Vector3(-0.2, h * 0.8, -0.2), Vector3(0.2, h * 1.2, 0.2), c[1].lightened(0.25), c[1])
			fl += 1
	return Vector2i(f, fl)


static func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, e: Vector3, normal: Vector3, color: Color) -> void:
	st.set_color(color)
	st.set_normal(normal)
	var order := [a, b, c, a, c, e] if (b - a).cross(c - a).dot(normal) < 0.0 else [a, c, b, a, e, c]
	for v in order:
		st.add_vertex(v)


static func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, normal: Vector3, color: Color) -> void:
	st.set_color(color)
	st.set_normal(normal)
	for v in ([a, b, c] if (b - a).cross(c - a).dot(normal) < 0.0 else [a, c, b]):
		st.add_vertex(v)


static func _tquad(st: SurfaceTool, v: Array, uv: Array, normal: Vector3, color: Color) -> void:
	st.set_color(color)
	st.set_normal(normal)
	var order := [0, 1, 2, 0, 2, 3] if (v[1] - v[0]).cross(v[2] - v[0]).dot(normal) < 0.0 else [0, 2, 1, 0, 3, 2]
	for i in order:
		st.set_uv(uv[i])
		st.add_vertex(v[i])


static func _box(st: SurfaceTool, xf: Transform3D, lo: Vector3, hi: Vector3, top: Color, side: Color) -> int:
	var p := func(x: float, y: float, z: float) -> Vector3: return xf * Vector3(x, y, z)
	var nb := xf.basis
	_quad(st, p.call(lo.x, hi.y, lo.z), p.call(hi.x, hi.y, lo.z), p.call(hi.x, hi.y, hi.z), p.call(lo.x, hi.y, hi.z), (nb * Vector3.UP).normalized(), top)
	_quad(st, p.call(lo.x, hi.y, lo.z), p.call(hi.x, hi.y, lo.z), p.call(hi.x, lo.y, lo.z), p.call(lo.x, lo.y, lo.z), (nb * Vector3.FORWARD).normalized(), side)
	_quad(st, p.call(hi.x, hi.y, lo.z), p.call(hi.x, hi.y, hi.z), p.call(hi.x, lo.y, hi.z), p.call(hi.x, lo.y, lo.z), (nb * Vector3.RIGHT).normalized(), side.darkened(0.1))
	_quad(st, p.call(hi.x, hi.y, hi.z), p.call(lo.x, hi.y, hi.z), p.call(lo.x, lo.y, hi.z), p.call(hi.x, lo.y, hi.z), (nb * Vector3.BACK).normalized(), side)
	_quad(st, p.call(lo.x, hi.y, hi.z), p.call(lo.x, hi.y, lo.z), p.call(lo.x, lo.y, lo.z), p.call(lo.x, lo.y, hi.z), (nb * Vector3.LEFT).normalized(), side.darkened(0.1))
	return 5


## One side of a ground column, from `low` up to `top`, facing the neighbour `s`.
static func _side(st: SurfaceTool, x: int, z: int, s: Vector2i, low: float, top: float, color: Color) -> void:
	var a: Vector3
	var b: Vector3
	match s:
		Vector2i(0, -1):
			a = Vector3(x, 0, z)
			b = Vector3(x + 1, 0, z)
		Vector2i(1, 0):
			a = Vector3(x + 1, 0, z)
			b = Vector3(x + 1, 0, z + 1)
		Vector2i(0, 1):
			a = Vector3(x + 1, 0, z + 1)
			b = Vector3(x, 0, z + 1)
		_:
			a = Vector3(x, 0, z + 1)
			b = Vector3(x, 0, z)
	_quad(st, Vector3(a.x, top, a.z), Vector3(b.x, top, b.z), Vector3(b.x, low, b.z), Vector3(a.x, low, a.z), Vector3(s.x, 0, s.y), color)


# ---------------------------------------------------------------- the check

static func validate() -> Array:
	var bad: Array = []
	var dat := data()
	for k in ["yaw", "pitch", "distance", "far", "pixel_scale", "max_size", "max_size_mobile", "skip_battery_saver", "still_presets",
			"building_wall_scale", "figure_px_per_tile", "island", "title", "life", "light", "fog", "glow", "kinds", "biomes", "default_biome", "scenes"]:
		if not dat.has(k):
			bad.append("backdrop3d.json: %s is missing" % k)
	if not bad.is_empty():
		return bad
	if float(dat["pitch"]) < 10.0 or float(dat["pitch"]) > 89.0:
		bad.append("backdrop3d.json: pitch must be between 10 and 89 degrees")
	if float(dat["distance"]) <= 0.0 or float(dat["far"]) <= float(dat["distance"]) * 1.5:
		bad.append("backdrop3d.json: the camera's far plane must lie well beyond its distance")
	if int(dat["pixel_scale"]) < 1 or int(dat["pixel_scale"]) > 8:
		bad.append("backdrop3d.json: pixel_scale must be 1 to 8")
	for k in ["max_size", "max_size_mobile"]:
		var v: Variant = dat[k]
		if typeof(v) != TYPE_ARRAY or (v as Array).size() != 2 or float(v[0]) < 32.0 or float(v[1]) < 32.0 or float(v[0]) > 1024.0 or float(v[1]) > 1024.0:
			bad.append("backdrop3d.json: %s needs [width, height], each 32 to 1024 (a tiny viewport is the point)" % k)
	if typeof(dat["skip_battery_saver"]) != TYPE_BOOL:
		bad.append("backdrop3d.json: skip_battery_saver must be true or false")
	for p in dat["still_presets"]:
		if not GraphicsSettings.data()["presets"].has(str(p)):
			bad.append("backdrop3d.json: still_presets names '%s', which is not a Graphics preset" % p)
	if float(dat["building_wall_scale"]) <= 0.2 or float(dat["building_wall_scale"]) > 2.0:
		bad.append("backdrop3d.json: building_wall_scale must be above 0.2 and at most 2")
	if int(dat["figure_px_per_tile"]) < 4:
		bad.append("backdrop3d.json: figure_px_per_tile must be at least 4")
	var need := {"island": ["half", "base", "step", "hill_radius", "earth", "texture_tiles"],
		"title": ["place", "turn_seconds", "fps", "day_seconds", "light_low", "light_high", "still_light", "fill", "focus_y", "strip_alpha", "strip_pad", "strip_color"],
		"life": ["window_share", "window_min", "window_max", "min_mid", "fill", "focus_heir", "pixel_scale", "heir", "frame_color"],
		"light": ["sun_yaw", "sun_pitch", "day_energy", "night_energy", "sun_color", "ambient_day", "ambient_night", "ambient_color", "tint_share", "day_sky", "night_sky"],
		"fog": ["color", "density", "begin", "end", "sky_share"], "glow": ["from_light", "strength", "color"]}
	for sec in need:
		if typeof(dat[sec]) != TYPE_DICTIONARY:
			bad.append("backdrop3d.json: %s must be a table" % sec)
			continue
		for k in need[sec]:
			if not (dat[sec] as Dictionary).has(k):
				bad.append("backdrop3d.json: %s.%s is missing" % [sec, k])
	if not bad.is_empty():
		return bad
	for path in [["island", "earth"], ["title", "strip_color"], ["life", "frame_color"], ["light", "sun_color"], ["light", "ambient_color"],
			["light", "day_sky"], ["light", "night_sky"], ["fog", "color"], ["glow", "color"]]:
		if not _is_rgb(dat[path[0]][path[1]]):
			bad.append("backdrop3d.json: %s.%s needs [r, g, b], each 0 to 1" % path)
	var isl: Dictionary = dat["island"]
	if int(isl["half"]) < 4 or int(isl["half"]) > 32:
		bad.append("backdrop3d.json: island.half must be 4 to 32 tiles")
	if float(isl["base"]) >= 0.0 or float(isl["step"]) <= 0.0 or float(isl["hill_radius"]) <= 0.0 or int(isl["texture_tiles"]) < 1:
		bad.append("backdrop3d.json: island.base must be below 0, and step, hill_radius and texture_tiles above 0")
	var td: Dictionary = dat["title"]
	var tp := str(td["place"])
	if tp != "" and GameWorld.place(tp).is_empty():
		bad.append("backdrop3d.json: title.place '%s' is not a place" % tp)
	if float(td["turn_seconds"]) < 10.0 or float(td["day_seconds"]) < 5.0:
		bad.append("backdrop3d.json: title.turn_seconds must be at least 10 and day_seconds at least 5 (a slow turn)")
	if int(td["fps"]) < 1 or int(td["fps"]) > 30:
		bad.append("backdrop3d.json: title.fps must be 1 to 30 (it is drawn only that often)")
	for k in ["light_low", "light_high", "still_light", "focus_y", "strip_alpha"]:
		if float(td[k]) < 0.0 or float(td[k]) > 1.0:
			bad.append("backdrop3d.json: title.%s must be 0 to 1" % k)
	if float(td["strip_alpha"]) < 0.5:
		bad.append("backdrop3d.json: title.strip_alpha under 0.5 would leave the subtitle hard to read over the diorama")
	var lf: Dictionary = dat["life"]
	if int(lf["pixel_scale"]) < 1 or int(lf["pixel_scale"]) > 8 or float(lf["focus_heir"]) < 0.0 or float(lf["focus_heir"]) > 1.0:
		bad.append("backdrop3d.json: life.pixel_scale must be 1 to 8 and life.focus_heir 0 to 1")
	if float(lf["window_share"]) <= 0.0 or float(lf["window_share"]) > 0.5:
		bad.append("backdrop3d.json: life.window_share must be above 0 and at most 0.5 (the journal keeps the rest)")
	if float(lf["window_min"]) < 60.0 or float(lf["window_max"]) < float(lf["window_min"]) or float(lf["min_mid"]) < float(lf["window_min"]) * 2.0:
		bad.append("backdrop3d.json: life.window_min must be at least 60, window_max at least window_min, and min_mid twice window_min")
	for sec in [td, lf]:
		if float(sec["fill"]) <= 0.2 or float(sec["fill"]) > 2.0:
			bad.append("backdrop3d.json: fill must be above 0.2 and at most 2")
	var kinds: Variant = dat["kinds"]
	if typeof(kinds) != TYPE_DICTIONARY:
		return bad + ["backdrop3d.json: kinds must be a table"]
	for kind in kinds:
		var k: Variant = kinds[kind]
		if typeof(k) != TYPE_DICTIONARY or not SHAPE_COLORS.has(str(k.get("shape", ""))):
			bad.append("backdrop3d.json: kind '%s' needs a shape, one of %s" % [kind, ", ".join(SHAPE_COLORS.keys())])
			continue
		var cols: Variant = k.get("colors")
		if typeof(cols) != TYPE_ARRAY or (cols as Array).size() < int(SHAPE_COLORS[str(k["shape"])]) or not (cols as Array).all(func(c): return _is_rgb(c)):
			bad.append("backdrop3d.json: kind '%s' needs %d [r, g, b] colours for its shape" % [kind, int(SHAPE_COLORS[str(k["shape"])])])
		var sz: Variant = k.get("size")
		if typeof(sz) != TYPE_ARRAY or (sz as Array).size() != 2 or float(sz[0]) <= 0.0 or float(sz[0]) > float(sz[1]) or float(sz[1]) > 8.0:
			bad.append("backdrop3d.json: kind '%s' needs a size [min, max] above 0 and at most 8 tiles" % kind)
	if not bad.is_empty():
		return bad
	var used := {}
	var biomes: Variant = dat["biomes"]
	if typeof(biomes) != TYPE_DICTIONARY or not biomes.has(str(dat["default_biome"])):
		return bad + ["backdrop3d.json: biomes must be a table holding default_biome '%s'" % dat["default_biome"]]
	for b in biomes:
		var e: Variant = biomes[b]
		if typeof(e) != TYPE_DICTIONARY or str(e.get("ground", "")) == "" or not GroundArt.has_kind(str(e.get("ground", ""))):
			bad.append("backdrop3d.json: biome '%s' needs a ground with a look in data/art/ground.json" % b)
			continue
		if typeof(e.get("hill")) not in [TYPE_INT, TYPE_FLOAT] or float(e["hill"]) < 0.0 or float(e["hill"]) > 8.0:
			bad.append("backdrop3d.json: biome '%s' needs a hill of 0 to 8" % b)
		bad += _props_problems("biome '%s'" % b, e.get("props"), kinds, used)
	# every wilds place of the world must find a biome here (else it falls back to the default, which is allowed but not wanted)
	for p in GameData.world["locations"]:
		if str(p["type"]) == "wilds" and not (p.get("biomes", []) as Array).any(func(x): return (biomes as Dictionary).has(str(x))):
			bad.append("backdrop3d.json: the wilds '%s' has none of its biomes %s in biomes" % [p["id"], str(p.get("biomes", []))])
	var scenes: Variant = dat["scenes"]
	if typeof(scenes) != TYPE_DICTIONARY:
		return bad + ["backdrop3d.json: scenes must be a table"]
	for k in KINDS:
		if not scenes.has(k) or typeof(scenes[k]) != TYPE_DICTIONARY:
			bad.append("backdrop3d.json: scenes has no %s (every kind of place needs one)" % k)
		elif typeof(scenes[k].get("clear")) not in [TYPE_INT, TYPE_FLOAT] or float(scenes[k]["clear"]) < 0.0:
			bad.append("backdrop3d.json: scenes.%s needs a clear radius of 0 or more" % k)
	if not bad.is_empty():
		return bad
	var half := int(isl["half"])
	var town: Dictionary = scenes["town"]
	for k in ["slots", "kinds", "home_kind", "road", "wall", "props", "hill"]:
		if not town.has(k):
			bad.append("backdrop3d.json: scenes.town.%s is missing" % k)
	if not bad.is_empty():
		return bad
	var art_kinds: Dictionary = BuildingArt.data()["kinds"]
	for k in (town["kinds"] as Array) + [town["home_kind"], "house"]:
		if not art_kinds.has(str(k)):
			bad.append("backdrop3d.json: town kind '%s' has no look in data/art/buildings.json" % k)
		elif str(art_kinds[str(k)].get("shape", "")) == "board":
			bad.append("backdrop3d.json: town kind '%s' is a board, which has no walls to stand as a building" % k)
	var slots: Array = town["slots"]
	if slots.is_empty():
		bad.append("backdrop3d.json: scenes.town.slots needs at least one slot (the family's house)")
	var rects: Array = []
	for s in slots:
		if typeof(s) != TYPE_DICTIONARY or not (s.has("x") and s.has("z") and s.has("w") and s.has("h")):
			bad.append("backdrop3d.json: a town slot needs x, z, w and h")
			continue
		var r := Rect2i(int(s["x"]), int(s["z"]), int(s["w"]), int(s["h"]))
		if int(s["w"]) < 3 or int(s["h"]) < 2:
			bad.append("backdrop3d.json: town slot %s is smaller than 3 by 2" % str(s))
		if r.position.x < -half or r.position.y < -half or r.end.x > half or r.end.y > half:
			bad.append("backdrop3d.json: town slot %s is off the island (half %d)" % [str(s), half])
		for o in rects:
			if (o as Rect2i).intersects(r):
				bad.append("backdrop3d.json: town slot %s overlaps another" % str(s))
		rects.append(r)
	var wr := int(town["wall"].get("radius", 0))
	if wr <= 0 or wr >= half:
		bad.append("backdrop3d.json: the town wall's radius must be above 0 and inside the island")
	for r in rects:
		if maxi(maxi(absi((r as Rect2i).position.x), absi((r as Rect2i).end.x - 1)), maxi(absi((r as Rect2i).position.y), absi((r as Rect2i).end.y - 1))) >= wr:
			bad.append("backdrop3d.json: town slot %s reaches the wall's ring" % str(r))
	if not _is_rgb(town["road"].get("color")) or typeof(town["wall"].get("colors")) != TYPE_ARRAY or not (town["wall"]["colors"] as Array).all(func(c): return _is_rgb(c)):
		bad.append("backdrop3d.json: the town's road and wall need [r, g, b] colours")
	bad += _props_problems("scenes.town", town["props"], kinds, used)
	var dun: Dictionary = scenes["dungeon"]
	for k in ["mound", "mouth", "props", "ground"]:
		if not dun.has(k):
			bad.append("backdrop3d.json: scenes.dungeon.%s is missing" % k)
	if not bad.is_empty():
		return bad
	if not GroundArt.has_kind(str(dun["ground"])):
		bad.append("backdrop3d.json: scenes.dungeon.ground '%s' has no look in data/art/ground.json" % dun["ground"])
	var mo: Dictionary = dun["mouth"]
	for k in ["z", "width", "height", "depth", "colors"]:
		if not mo.has(k):
			bad.append("backdrop3d.json: scenes.dungeon.mouth.%s is missing" % k)
		elif k in ["width", "height", "depth"] and (typeof(mo[k]) not in [TYPE_INT, TYPE_FLOAT] or float(mo[k]) <= 0.0 or float(mo[k]) > 8.0):
			bad.append("backdrop3d.json: scenes.dungeon.mouth.%s must be above 0 and at most 8" % k)
	var mound: Variant = dun["mound"]
	if typeof(mound) != TYPE_DICTIONARY or not ["x", "z", "radius", "height"].all(func(q): return typeof((mound as Dictionary).get(q)) in [TYPE_INT, TYPE_FLOAT]) or float(mound["radius"]) <= 0.0 or float(mound["height"]) <= 0.0:
		bad.append("backdrop3d.json: scenes.dungeon.mound needs x, z and a radius and height above 0")
	if mo.has("colors") and (typeof(mo["colors"]) != TYPE_ARRAY or (mo["colors"] as Array).size() != 4):
		bad.append("backdrop3d.json: scenes.dungeon.mouth.colors needs four palette letters (stone, shade, hollow, fire)")
	bad += _props_problems("scenes.dungeon", dun["props"], kinds, used)
	for kind in kinds:
		if not used.has(kind):
			bad.append("backdrop3d.json: kind '%s' is in no scene" % kind)
	return bad


static func _is_rgb(v: Variant) -> bool:
	return typeof(v) == TYPE_ARRAY and (v as Array).size() == 3 and (v as Array).all(func(x): return typeof(x) in [TYPE_INT, TYPE_FLOAT] and float(x) >= 0.0 and float(x) <= 1.0)


static func _props_problems(where: String, list: Variant, kinds: Dictionary, used: Dictionary) -> Array:
	if typeof(list) != TYPE_ARRAY:
		return ["backdrop3d.json: %s needs a list of props" % where]
	var bad: Array = []
	for e in list:
		if typeof(e) != TYPE_DICTIONARY or not kinds.has(str(e.get("kind", ""))):
			bad.append("backdrop3d.json: %s names a prop kind that is not in kinds: %s" % [where, str(e)])
			continue
		used[str(e["kind"])] = true
		if typeof(e.get("count")) not in [TYPE_INT, TYPE_FLOAT] or int(e["count"]) < 1 or int(e["count"]) > 24:
			bad.append("backdrop3d.json: %s: %s needs a count of 1 to 24" % [where, e["kind"]])
	return bad
