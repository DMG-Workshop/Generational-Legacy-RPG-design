## The battle's stage in 2.5D: the land a fight happens in as a small 3D diorama with a pixel-art look, drawn behind the battle
## screen's figures in place of the painted scenery (SceneryArt) when the Graphics setting World view is 2.5D
## (GraphicsSettings.world_view() == "25d"). The figures, their poses, the moves' effects and the numbers stay the battle screen's own
## 2D drawing over it. The technique is the 2.5D world view's (ui/play/world3d_view.gd): the stage is drawn into a small SubViewport
## and that picture is scaled up with nearest filtering, so every rendered pixel is a crisp square, seen by an orthographic camera at
## the world view's angle.
##
## What it draws: a slab of ground textured with GroundArt's look of the place's ground (its scene's `ground` kind), its back edge a
## straight line across the screen with the sky above it; props made of boxes from data (trees, rocks, reeds, crystals, a dungeon's
## back wall, pillars, tombs, braziers, a town's huts, a legend's lair arch and bones), placed by hashes of the place, never a die;
## the sun and the ambient light by GameDay.look (darker and tinted at night), the sky lit to match, and depth fog in a foggy weather.
## The stage is the place's scenery scene (SceneryArt.scene_id: a place's own scene, else its first biome with one), or a legend's lair
## (GameVariety.arena_place); in the far world the land the fight is in (`land_at`: the far biome, a far town, a cave). All numbers are data/art/battle3d.json.
##
## A rendering node: it reads the dynasty and the battle and draws, never changes either, draws no die. With reduced motion the camera
## holds still and the flames do not flicker, and the picture is drawn once (and again only when the screen's size changes); with
## motion on it sways a pixel or two. Nothing is made when the World view is "top" (the battle screen asks `wanted`).
extends Control

const UiSettings := preload("res://ui/play/ui_settings.gd")
const GraphicsSettings := preload("res://ui/play/graphics_settings.gd")
const GroundArt := preload("res://ui/play/ground_art.gd")
const SceneryArt := preload("res://ui/play/scenery_art.gd")
const PATH := "res://data/art/battle3d.json"
const BANDS := ["back", "floor"]
## Each shape and how many colours it uses (a kind lists them in this order).
const SHAPE_COLORS := {"broad": 3, "pine": 3, "dead": 1, "rock": 2, "bush": 2, "reeds": 2, "column": 2, "wall": 2, "spike": 2,
	"hut": 2, "brazier": 2, "bones": 1, "stone": 2, "arch": 2, "mushroom": 2}
## Shapes that stand facing the screen (built in the stage's own frame) rather than square to the world.
const FACING := ["wall", "arch"]

static var _cache: Dictionary = {}
static var _ground_tex: Dictionary = {}   # ground kind -> its repeating texture

var d: GameDynasty
var b: GameBattle
var place := ""                 # the place whose land this is
var stage := ""                 # the stage drawn (a scenery scene id)
var legend := false             # a legend's fight: its lair's arch, braziers and bones
var look: Dictionary = {}       # GameDay.look when the fight began (the world's clock holds still during a fight)
var viewport: SubViewport
var shown: TextureRect
var camera: Camera3D
var sun: DirectionalLight3D
var env: Environment
var ground: MeshInstance3D
var props: MeshInstance3D
var glow: MeshInstance3D
var animating := false          # sway and flicker on (not with reduced motion)
var pixel_scale := 3.0           # layout pixels a rendered pixel covers (GraphicsSettings.sharpness)
var vp_size := Vector2i(2, 2)
var sway := 0.0                 # the camera's sway now, in rendered pixels (whole ones)
var _t := 0.0
var _basis := Basis.IDENTITY    # the camera's turn
var _frame := Basis.IDENTITY    # the stage's own frame: x across the screen, z toward the camera, y up
var _mat_glow: StandardMaterial3D


# ---------------------------------------------------------------- the data

static func data() -> Dictionary:
	if _cache.is_empty():
		_cache = GameData.load_json(PATH)
	return _cache


static func setting(key: String) -> Variant:
	return data()[key]


static func reset() -> void:
	_cache = {}
	_ground_tex = {}


static func _rgb(v: Variant) -> Color:
	var a: Array = v
	return Color(float(a[0]), float(a[1]), float(a[2]))


## Whether the battle screen draws this stage: only with the World view set to 2.5D.
static func wanted() -> bool:
	return GraphicsSettings.world_view() == "25d"


## The pixel scale in force: the Graphics preset's when the data says so, else its own.
static func scale_in_force() -> int:
	if bool(setting("use_graphics_scale")):
		return maxi(1, int(GraphicsSettings.current()["pixel_scale"]))
	return maxi(1, int(setting("pixel_scale")))


## The place a fight is drawn in: a legend's own lair, else the land of the far world it is fought in (`land`, from `land_at`), else
## where the family is.
static func place_of(dyn: GameDynasty, battle: GameBattle, land: String = "") -> String:
	var lair := GameVariety.arena_place(battle) if battle != null else ""
	if lair != "":
		return lair
	if land != "":
		return land
	return dyn.world.location if dyn != null and dyn.world != null else ""


## The land of the far world a fight at a tile is fought in, as SceneryArt.far_key ("" on the home map, where the family's place is
## the land, as it always was): in a cave or mine (`space` a GameDelve space) the cave; in a far dungeon the
## authored one it is like (GameFarDungeons); on a far town's ground the town's biome with
## its archetype's skyline; anywhere else the far biome of the tile (GameFarLand.biome_at). Pure: the seed, the tile and the far
## places loaded round it.
static func land_at(dyn: GameDynasty, x: int, z: int, space: String) -> String:
	if GameUnderworld.is_under(space):
		return SceneryArt.far_key("cave")
	if dyn == null or GameWorldGen.in_home(x, z):
		return ""
	if space.begins_with(GameDelve.SPACE):
		return SceneryArt.far_key("cave")
	if GameDungeons.is_dungeon(space):   # a far dungeon is drawn as the one of the home map it is like
		return str(GameFarDungeons.of(GameDungeonFloors.base(space).trim_prefix("world/")).get("like", ""))
	var p := GameFarPlaces.place_at(x, z)
	if str(p.get("type", "")) == "town":
		return SceneryArt.far_key(str(p.get("biome", "plains")), str(p.get("archetype", "")))
	return SceneryArt.far_key(GameFarLand.biome_at(dyn.seed_value, x, z, GameWorldGen.link_memo(dyn.seed_value)))


## The stage of a place: its scenery scene (SceneryArt.scene_id), else the first stage in the data.
static func stage_of(place_id: String) -> String:
	var stages: Dictionary = setting("stages")
	var sid := SceneryArt.scene_id(place_id)
	if stages.has(sid):
		return sid
	return "plains" if stages.has("plains") else str(stages.keys()[0])


## The stage frame's back edge (z, in tiles; the middle of the screen is 0) and the bottom of the screen.
static func back_z() -> float:
	var sp := sin(deg_to_rad(float(setting("pitch"))))
	return -float(setting("view_tiles")) * (0.5 - float(setting("horizon"))) / sp


static func front_z() -> float:
	return float(setting("view_tiles")) * 0.5 / sin(deg_to_rad(float(setting("pitch"))))


static func _r(a: int, b2: int, c: int, e: int) -> float:
	return float(GroundArt.mix(a, b2, c, e) % 100000) / 100000.0


# ---------------------------------------------------------------- the layout (pure: the place and the data)

## The props of a place's stage, in the stage's frame: [{kind, shape, x, z, h, n}] (x across, -spread to spread; z toward the
## camera, the back edge at back_z(); h tall in tiles; n its number). The same place always gives the same layout.
static func layout(place_id: String, is_legend: bool) -> Array:
	var stages: Dictionary = setting("stages")
	var sid := stage_of(place_id)
	var list: Array = (stages[sid]["props"] as Array).duplicate()
	var ex: Dictionary = setting("extras")
	if is_legend:
		list += ex.get("legend", [])
	elif str(GameWorld.place(place_id).get("type", "")) == "town" or SceneryArt.far_arch(place_id) != "":
		list += ex.get("town", [])
	var kinds: Dictionary = setting("kinds")
	var spread := float(setting("spread"))
	var depth := float(setting("back_depth"))
	var zb := back_z()
	var zf := front_z()
	var ph := place_id.hash()
	var out: Array = []
	for e in list:
		var kind := str(e["kind"])
		var k: Dictionary = kinds[kind]
		var shape := str(k["shape"])
		var sz: Array = k["size"]
		var kh := kind.hash()
		var spots: Array = []
		if shape == "wall":
			spots = [0.0]
		elif e.has("at"):
			spots = (e["at"] as Array).map(func(v): return float(v))
		else:
			for i in int(e["count"]):
				spots.append(_r(ph, kh, i, 1) * 2.0 - 1.0)
		for i in spots.size():
			var x := float(spots[i]) * spread
			var z: float
			if shape == "wall":
				z = zb
			elif str(e["band"]) == "back":
				z = zb + 0.3 + _r(ph, kh, i, 2) * depth if not e.has("at") else zb + 0.3 + depth * 0.35
			else:
				z = zb + depth + 0.6 + _r(ph, kh, i, 2) * maxf(0.0, zf - 1.0 - (zb + depth + 0.6))
			var h := lerpf(float(sz[0]), float(sz[1]), _r(ph, kh, i, 3))
			out.append({"kind": kind, "shape": shape, "x": x, "z": z, "h": h, "n": i})
	return out


# ---------------------------------------------------------------- set up

## Builds the stage for this fight. Reads the dynasty, never changes it.
func setup(dyn: GameDynasty, battle: GameBattle, land: String = "") -> void:
	d = dyn
	b = battle
	name = "Stage3D"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true
	place = place_of(d, b, land)
	stage = stage_of(place)
	legend = b != null and GameVariety.boss_index(b) >= 0
	look = GameDay.look(d) if d != null else {}
	var yaw := float(setting("yaw"))
	_basis = Basis.from_euler(Vector3(deg_to_rad(-float(setting("pitch"))), deg_to_rad(yaw), 0.0))
	_frame = Basis(Vector3.UP, deg_to_rad(yaw))
	viewport = SubViewport.new()
	viewport.name = "Viewport"
	viewport.own_world_3d = true
	viewport.msaa_3d = Viewport.MSAA_DISABLED
	viewport.size = Vector2i(2, 2)
	add_child(viewport)
	shown = TextureRect.new()
	shown.name = "Shown"
	shown.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	shown.stretch_mode = TextureRect.STRETCH_SCALE
	shown.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	shown.mouse_filter = Control.MOUSE_FILTER_IGNORE
	shown.texture = viewport.get_texture()
	add_child(shown)
	var world := Node3D.new()
	world.name = "World"
	viewport.add_child(world)
	env = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	var we := WorldEnvironment.new()
	we.environment = env
	world.add_child(we)
	camera = Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.keep_aspect = Camera3D.KEEP_HEIGHT
	camera.near = 0.1
	camera.far = float(setting("far"))
	camera.size = float(setting("view_tiles"))
	world.add_child(camera)
	camera.current = true
	sun = DirectionalLight3D.new()
	var l: Dictionary = setting("light")
	sun.rotation_degrees = Vector3(float(l["sun_pitch"]), float(l["sun_yaw"]), 0.0)
	sun.shadow_enabled = false   # the dearest thing on a phone, as in the world view
	world.add_child(sun)
	ground = MeshInstance3D.new()
	ground.name = "Ground"
	world.add_child(ground)
	props = MeshInstance3D.new()
	props.name = "Props"
	world.add_child(props)
	glow = MeshInstance3D.new()
	glow.name = "Glow"
	world.add_child(glow)
	_build_ground()
	_build_props()
	_light()
	var m: Dictionary = setting("motion")
	animating = not UiSettings.reduced_motion() and (float(m["sway_pixels"]) > 0.0 or (glow.mesh != null and float(m["flicker"]) > 0.0))
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS if animating else SubViewport.UPDATE_ONCE
	set_process(animating)
	resized.connect(_fit)
	GraphicsSettings.on_sharpness(self, _fit)
	_fit()


func _ready() -> void:
	if viewport != null:
		_fit()


# ---------------------------------------------------------------- the ground

## The ground's repeating texture: `texture_tiles` tiles a side of GroundArt's look of the kind (its variants by the tile's hash),
## or, for a kind with no look (a floor, a road), flagstones of its colour. Made once per kind.
static func ground_texture(kind: String) -> ImageTexture:
	if _ground_tex.has(kind):
		return _ground_tex[kind]
	var n := maxi(1, int(setting("texture_tiles")))
	var px := GroundArt.px()
	var img := Image.create(n * px, n * px, false, Image.FORMAT_RGBA8)
	for z in n:
		for x in n:
			if GroundArt.has_kind(kind):
				GroundArt.paint_ground(img, x * px, z * px, px, kind, GroundArt.variant_at(kind, x, z), 0)
			else:
				var base := GroundArt.shifted(GroundArt.base_color(kind), (_r(x, z, kind.hash(), 7) - 0.5) * 0.12)
				img.fill_rect(Rect2i(x * px, z * px, px, px), base.darkened(0.25))
				img.fill_rect(Rect2i(x * px + 1, z * px + 1, px - 2, px - 2), base)
	var tex := ImageTexture.create_from_image(img)
	_ground_tex[kind] = tex
	return tex


func _build_ground() -> void:
	var st: Dictionary = setting("stages")[stage]
	var kind := str(st["ground"])
	var n := float(maxi(1, int(setting("texture_tiles"))))
	var w := float(setting("spread")) * 4.0   # wide enough for the widest arena (a phone held sideways)
	var zb := back_z()
	var zf := front_z() + 4.0
	var s := SurfaceTool.new()
	s.begin(Mesh.PRIMITIVE_TRIANGLES)
	var corners := [Vector3(-w, 0.0, zb), Vector3(w, 0.0, zb), Vector3(w, 0.0, zf), Vector3(-w, 0.0, zf)]
	var v: Array = corners.map(func(c): return _frame * c)
	var uv: Array = v.map(func(p): return Vector2(p.x, p.z) / n)
	_tquad(s, v, uv, Vector3.UP, Color.WHITE)
	ground.mesh = s.commit()
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = ground_texture(kind)
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	mat.texture_repeat = true
	var shade := 1.0 + clampf(float(st.get("ground_shade", 0.0)), -0.8, 0.0)
	mat.albedo_color = Color(shade, shade, shade)
	mat.roughness = 1.0
	mat.metallic_specular = 0.0
	ground.material_override = mat


# ---------------------------------------------------------------- the props

func _build_props() -> void:
	var kinds: Dictionary = setting("kinds")
	var s := SurfaceTool.new()
	s.begin(Mesh.PRIMITIVE_TRIANGLES)
	var g := SurfaceTool.new()
	g.begin(Mesh.PRIMITIVE_TRIANGLES)
	var faces := 0
	var flames := 0
	for p in layout(place, legend):
		var k: Dictionary = kinds[str(p["kind"])]
		var cols: Array = (k["colors"] as Array).map(func(c): return _rgb(c))
		var at := _frame * Vector3(float(p["x"]), 0.0, float(p["z"]))
		var face := Transform3D(_frame, at) if FACING.has(str(p["shape"])) else Transform3D(Basis.IDENTITY, at)
		var made := _shape(s, g, face, str(p["shape"]), float(p["h"]), cols, int(p["n"]) + str(p["kind"]).hash())
		faces += made.x
		flames += made.y
	props.mesh = s.commit() if faces > 0 else null
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 1.0
	mat.metallic_specular = 0.0
	props.material_override = mat
	glow.mesh = g.commit() if flames > 0 else null
	_mat_glow = StandardMaterial3D.new()
	_mat_glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mat_glow.vertex_color_use_as_albedo = true
	glow.material_override = _mat_glow


## One prop at `xf` (its foot on the ground): boxes into `s`, flames into `g`. Returns (faces, flames).
static func _shape(s: SurfaceTool, g: SurfaceTool, xf: Transform3D, shape: String, h: float, c: Array, key: int) -> Vector2i:
	var f := 0
	var fl := 0
	match shape:
		"broad":
			f += _box(s, xf, Vector3(-0.12, 0, -0.12), Vector3(0.12, h * 0.42, 0.12), c[0], c[0].darkened(0.2))
			f += _box(s, xf, Vector3(-0.28 * h, h * 0.35, -0.28 * h), Vector3(0.28 * h, h * 0.75, 0.28 * h), c[1], c[2])
			f += _box(s, xf, Vector3(-0.17 * h, h * 0.72, -0.17 * h), Vector3(0.17 * h, h, 0.17 * h), c[1].lightened(0.08), c[2])
		"pine":
			f += _box(s, xf, Vector3(-0.1, 0, -0.1), Vector3(0.1, h * 0.3, 0.1), c[0], c[0].darkened(0.2))
			var tiers := [[0.2, 0.5, 0.26], [0.45, 0.75, 0.18], [0.7, 1.0, 0.1]]
			for i in tiers.size():
				var t: Array = tiers[i]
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
				var ox := (_r(key, i, 1, 0) - 0.5) * 0.6
				var oz := (_r(key, i, 2, 0) - 0.5) * 0.6
				var top := h * (0.7 + 0.3 * _r(key, i, 3, 0))
				f += _box(s, xf, Vector3(ox - 0.04, 0, oz - 0.04), Vector3(ox + 0.04, top, oz + 0.04), c[0], c[0].darkened(0.2))
				f += _box(s, xf, Vector3(ox - 0.07, top, oz - 0.07), Vector3(ox + 0.07, top + 0.15 * h, oz + 0.07), c[1], c[1].darkened(0.2))
		"column":
			f += _box(s, xf, Vector3(-0.4, 0, -0.4), Vector3(0.4, 0.25, 0.4), c[1], c[1].darkened(0.2))
			f += _box(s, xf, Vector3(-0.28, 0.25, -0.28), Vector3(0.28, h - 0.25, 0.28), c[0], c[0].darkened(0.18))
			f += _box(s, xf, Vector3(-0.4, h - 0.25, -0.4), Vector3(0.4, h, 0.4), c[1], c[1].darkened(0.2))
		"wall":
			var reach := float(setting("spread")) * 4.0
			var x := -reach
			var i := 0
			while x < reach:
				var bh := h * (0.85 + 0.15 * _r(key, i, 4, 0))
				var col: Color = c[0] if i % 2 == 0 else c[0].darkened(0.06)
				f += _box(s, xf, Vector3(x, 0, -0.8), Vector3(x + 1.0, bh, 0.0), c[1], col)
				x += 1.0
				i += 1
		"spike":
			f += _box(s, xf, Vector3(-0.13 * h, 0, -0.13 * h), Vector3(0.13 * h, h, 0.13 * h), c[0], c[0].darkened(0.25))
			f += _box(s, xf, Vector3(-0.06 * h, h, -0.06 * h), Vector3(0.06 * h, h * 1.15, 0.06 * h), c[1], c[1].darkened(0.2))
		"hut":
			f += _box(s, xf, Vector3(-0.6 * h, 0, -0.45 * h), Vector3(0.6 * h, h * 0.6, 0.45 * h), c[0], c[0].darkened(0.15))
			f += _box(s, xf, Vector3(-0.7 * h, h * 0.6, -0.55 * h), Vector3(0.7 * h, h * 0.8, 0.55 * h), c[1], c[1].darkened(0.2))
			f += _box(s, xf, Vector3(-0.5 * h, h * 0.8, -0.3 * h), Vector3(0.5 * h, h, 0.3 * h), c[1], c[1].darkened(0.2))
		"brazier":
			f += _box(s, xf, Vector3(-0.1, 0, -0.1), Vector3(0.1, h * 0.6, 0.1), c[0], c[0].darkened(0.2))
			f += _box(s, xf, Vector3(-0.3, h * 0.6, -0.3), Vector3(0.3, h * 0.8, 0.3), c[0], c[0].darkened(0.2))
			_box(g, xf, Vector3(-0.2, h * 0.8, -0.2), Vector3(0.2, h * 1.2, 0.2), c[1].lightened(0.25), c[1])
			fl += 1
		"bones":
			for i in 3:
				var ox := (_r(key, i, 5, 0) - 0.5) * h
				var oz := (_r(key, i, 6, 0) - 0.5) * h
				if i % 2 == 0:
					f += _box(s, xf, Vector3(ox - 0.3 * h, 0, oz - 0.05), Vector3(ox + 0.3 * h, 0.08, oz + 0.05), c[0], c[0].darkened(0.2))
				else:
					f += _box(s, xf, Vector3(ox - 0.05, 0, oz - 0.3 * h), Vector3(ox + 0.05, 0.08, oz + 0.3 * h), c[0], c[0].darkened(0.2))
		"stone":
			f += _box(s, xf, Vector3(-0.3 * h, 0, -0.16 * h), Vector3(0.3 * h, h, 0.16 * h), c[1], c[0])
		"arch":
			var half := 0.45 * h
			f += _box(s, xf, Vector3(-half - 0.3, 0, -0.4), Vector3(-half + 0.3, h, 0.2), c[0], c[1])
			f += _box(s, xf, Vector3(half - 0.3, 0, -0.4), Vector3(half + 0.3, h, 0.2), c[0], c[1])
			f += _box(s, xf, Vector3(-half - 0.5, h * 0.85, -0.45), Vector3(half + 0.5, h * 1.05, 0.25), c[0], c[1])
		"mushroom":
			f += _box(s, xf, Vector3(-0.08 * h, 0, -0.08 * h), Vector3(0.08 * h, h * 0.6, 0.08 * h), c[0], c[0].darkened(0.15))
			f += _box(s, xf, Vector3(-0.35 * h, h * 0.55, -0.35 * h), Vector3(0.35 * h, h * 0.8, 0.35 * h), c[1], c[1].darkened(0.25))
			f += _box(s, xf, Vector3(-0.2 * h, h * 0.8, -0.2 * h), Vector3(0.2 * h, h * 0.9, 0.2 * h), c[1].lightened(0.1), c[1].darkened(0.25))
	return Vector2i(f, fl)


# ---------------------------------------------------------------- boxes (the world view's helpers, copied)

## A quad a, b, c, e facing `normal`, wound the way Godot takes a front face.
static func _quad(st: SurfaceTool, a: Vector3, b2: Vector3, c: Vector3, e: Vector3, normal: Vector3, color: Color) -> void:
	st.set_color(color)
	st.set_normal(normal)
	var order := [a, b2, c, a, c, e] if (b2 - a).cross(c - a).dot(normal) < 0.0 else [a, c, b2, a, e, c]
	for v in order:
		st.add_vertex(v)


## A textured quad: corners `v` (four, round the edge) with their texture points `uv`, facing `normal`.
static func _tquad(st: SurfaceTool, v: Array, uv: Array, normal: Vector3, color: Color) -> void:
	st.set_color(color)
	st.set_normal(normal)
	var order := [0, 1, 2, 0, 2, 3] if (v[1] - v[0]).cross(v[2] - v[0]).dot(normal) < 0.0 else [0, 2, 1, 0, 3, 2]
	for i in order:
		st.set_uv(uv[i])
		st.add_vertex(v[i])


## A box from `lo` to `hi` in `xf`'s frame: its top in `top`, its sides in `side`, no bottom. Returns the faces made (5).
static func _box(st: SurfaceTool, xf: Transform3D, lo: Vector3, hi: Vector3, top: Color, side: Color) -> int:
	var p := func(x: float, y: float, z: float) -> Vector3: return xf * Vector3(x, y, z)
	var nb := xf.basis
	_quad(st, p.call(lo.x, hi.y, lo.z), p.call(hi.x, hi.y, lo.z), p.call(hi.x, hi.y, hi.z), p.call(lo.x, hi.y, hi.z), (nb * Vector3.UP).normalized(), top)
	_quad(st, p.call(lo.x, hi.y, lo.z), p.call(hi.x, hi.y, lo.z), p.call(hi.x, lo.y, lo.z), p.call(lo.x, lo.y, lo.z), (nb * Vector3.FORWARD).normalized(), side)
	_quad(st, p.call(hi.x, hi.y, lo.z), p.call(hi.x, hi.y, hi.z), p.call(hi.x, lo.y, hi.z), p.call(hi.x, lo.y, lo.z), (nb * Vector3.RIGHT).normalized(), side)
	_quad(st, p.call(hi.x, hi.y, hi.z), p.call(lo.x, hi.y, hi.z), p.call(lo.x, lo.y, hi.z), p.call(hi.x, lo.y, hi.z), (nb * Vector3.BACK).normalized(), side)
	_quad(st, p.call(lo.x, hi.y, hi.z), p.call(lo.x, hi.y, lo.z), p.call(lo.x, lo.y, lo.z), p.call(lo.x, lo.y, hi.z), (nb * Vector3.LEFT).normalized(), side)
	return 5


# ---------------------------------------------------------------- the light

## The colour the light takes as it fails: white by day, GameDay's tint (by `share`) at night (as the world view's night_tint).
static func night_tint(lk: Dictionary, share: float) -> Color:
	var lit := clampf(float(lk.get("light", 1.0)), 0.0, 1.0)
	var tc: Array = lk.get("tint", [1.0, 1.0, 1.0])
	return Color.WHITE.lerp(Color(float(tc[0]), float(tc[1]), float(tc[2])), (1.0 - lit) * share)


## The sky behind the stage: the stage's sky, darkened by night and tinted, turned toward the fog's colour in a fog.
static func sky_color(stage_id: String, lk: Dictionary) -> Color:
	var l: Dictionary = setting("light")
	var fd: Dictionary = setting("fog")
	var lit := clampf(float(lk.get("light", 1.0)), 0.0, 1.0)
	var sky := _rgb(setting("stages")[stage_id]["sky"]) * night_tint(lk, float(l["tint_share"]))
	sky = sky.darkened((1.0 - lit) * (1.0 - float(l["sky_night"])))
	var fog := clampf(float(lk.get("fog", 0.0)), 0.0, 1.0)
	return Color(sky.lerp(_rgb(fd["color"]) * night_tint(lk, 1.0).darkened((1.0 - lit) * 0.6), fog * float(fd["sky_share"])), 1.0)


func _light() -> void:
	var l: Dictionary = setting("light")
	var lit := clampf(float(look.get("light", 1.0)), 0.0, 1.0)
	var tint := night_tint(look, float(l["tint_share"]))
	sun.light_energy = lerpf(float(l["night_energy"]), float(l["day_energy"]), lit)
	sun.light_color = _rgb(l["sun_color"]) * tint
	env.ambient_light_color = _rgb(l["ambient_color"]) * tint
	env.ambient_light_energy = lerpf(float(l["ambient_night"]), float(l["ambient_day"]), lit)
	env.background_color = sky_color(stage, look)
	var fog := clampf(float(look.get("fog", 0.0)), 0.0, 1.0)
	var fd: Dictionary = setting("fog")
	env.fog_enabled = fog > 0.01
	if env.fog_enabled:
		var dist := float(setting("distance"))
		env.fog_mode = Environment.FOG_MODE_DEPTH
		env.fog_light_color = env.background_color
		env.fog_density = clampf(fog * float(fd["density"]), 0.0, 1.0)
		env.fog_depth_begin = dist - float(fd["begin"])
		env.fog_depth_end = dist + float(fd["end"])


# ---------------------------------------------------------------- the camera and the picture

## Sizes the picture to the screen: the viewport is the area over the pixel scale, never more than the data's most (a phone's is
## smaller: the scale grows instead), shown scaled up and centred.
func _fit() -> void:
	if viewport == null:
		return
	var area := Vector2(maxf(2.0, size.x), maxf(2.0, size.y))
	var mx: Array = setting("max_size_mobile") if UiSettings.is_mobile() else setting("max_size")
	pixel_scale = float(maxi(scale_in_force(), maxi(ceili(area.x / float(mx[0])), ceili(area.y / float(mx[1]))))) / GraphicsSettings.sharpness(self)   # (the data's most is for a 720-line window: a sharper screen has more)
	var want := Vector2i(maxi(2, ceili(area.x / pixel_scale)), maxi(2, ceili(area.y / pixel_scale)))
	if want != vp_size:
		vp_size = want
		viewport.size = vp_size
	shown.size = Vector2(vp_size) * pixel_scale
	shown.position = ((area - shown.size) * 0.5).floor()
	_place_camera()
	if not animating:
		viewport.render_target_update_mode = SubViewport.UPDATE_ONCE


## The camera on the stage's middle, moved across by the sway (whole rendered pixels, so nothing shimmers).
func _place_camera() -> void:
	var r := float(vp_size.y) / float(setting("view_tiles"))   # rendered pixels a world unit
	camera.transform = Transform3D(_basis, _basis * Vector3(sway / maxf(0.001, r), 0.0, float(setting("distance"))))


func _process(dt: float) -> void:
	if not animating or viewport == null:
		return
	_t += dt
	var m: Dictionary = setting("motion")
	var s := roundf(sin(_t * TAU / maxf(0.1, float(m["sway_seconds"]))) * float(m["sway_pixels"]) * GraphicsSettings.sharpness(self))
	if s != sway:
		sway = s
		_place_camera()
	if glow.mesh != null:
		var k := 1.0 - float(m["flicker"]) * (0.5 + 0.5 * sin(_t * TAU / maxf(0.05, float(m["flicker_seconds"]))))
		_mat_glow.albedo_color = Color(k, k, k)


# ---------------------------------------------------------------- the check

static func validate() -> Array:
	var bad: Array = []
	var dat := data()
	for k in ["pixel_scale", "use_graphics_scale", "max_size", "max_size_mobile", "yaw", "pitch", "distance", "far", "view_tiles", "horizon",
			"spread", "back_depth", "floor_max", "texture_tiles", "veil", "veil_high_contrast", "light", "fog", "motion", "kinds", "stages", "extras"]:
		if not dat.has(k):
			bad.append("battle3d.json: %s is missing" % k)
	if not bad.is_empty():
		return bad
	if int(dat["pixel_scale"]) < 1 or int(dat["pixel_scale"]) > 8:
		bad.append("battle3d.json: pixel_scale must be 1 to 8")
	for k in ["max_size", "max_size_mobile"]:
		var v: Variant = dat[k]
		if typeof(v) != TYPE_ARRAY or (v as Array).size() != 2 or float(v[0]) < 16.0 or float(v[1]) < 16.0:
			bad.append("battle3d.json: %s needs [width, height], each at least 16" % k)
	if float(dat["pitch"]) < 10.0 or float(dat["pitch"]) > 89.0:
		bad.append("battle3d.json: pitch must be between 10 and 89 degrees")
	if float(dat["horizon"]) < 0.05 or float(dat["horizon"]) > 0.6:
		bad.append("battle3d.json: horizon must be between 0.05 and 0.6")
	if float(dat["view_tiles"]) <= 0.0 or float(dat["spread"]) <= 0.0 or float(dat["back_depth"]) <= 0.0 or float(dat["floor_max"]) <= 0.0:
		bad.append("battle3d.json: view_tiles, spread, back_depth and floor_max must be above 0")
	if float(dat["distance"]) <= 0.0 or float(dat["far"]) <= float(dat["distance"]):
		bad.append("battle3d.json: the camera's far plane must lie beyond its distance")
	if int(dat["texture_tiles"]) < 1 or int(dat["texture_tiles"]) > 32:
		bad.append("battle3d.json: texture_tiles must be 1 to 32")
	for k in ["veil", "veil_high_contrast"]:
		if float(dat[k]) < 0.0 or float(dat[k]) > 1.0:
			bad.append("battle3d.json: %s must be 0 to 1" % k)
	var need := {"light": ["sun_yaw", "sun_pitch", "day_energy", "night_energy", "sun_color", "ambient_day", "ambient_night", "ambient_color", "tint_share", "sky_night"],
		"fog": ["color", "density", "begin", "end", "sky_share"], "motion": ["sway_pixels", "sway_seconds", "flicker", "flicker_seconds"]}
	for sec in need:
		if typeof(dat[sec]) != TYPE_DICTIONARY:
			bad.append("battle3d.json: %s must be a table" % sec)
			continue
		for k in need[sec]:
			if not (dat[sec] as Dictionary).has(k):
				bad.append("battle3d.json: %s.%s is missing" % [sec, k])
	if not bad.is_empty():
		return bad
	for path in [["light", "sun_color"], ["light", "ambient_color"], ["fog", "color"]]:
		if not _is_rgb(dat[path[0]][path[1]]):
			bad.append("battle3d.json: %s.%s needs [r, g, b]" % path)
	for k in need["motion"]:
		if float(dat["motion"][k]) < 0.0:
			bad.append("battle3d.json: motion.%s must be 0 or more" % k)
	if float(dat["motion"]["sway_seconds"]) <= 0.0 or float(dat["motion"]["flicker_seconds"]) <= 0.0:
		bad.append("battle3d.json: motion.sway_seconds and flicker_seconds must be above 0")
	var kinds: Variant = dat["kinds"]
	if typeof(kinds) != TYPE_DICTIONARY:
		return bad + ["battle3d.json: kinds must be a table"]
	for kind in kinds:
		var k: Variant = kinds[kind]
		if typeof(k) != TYPE_DICTIONARY or not SHAPE_COLORS.has(str(k.get("shape", ""))):
			bad.append("battle3d.json: kind '%s' needs a shape, one of %s" % [kind, ", ".join(SHAPE_COLORS.keys())])
			continue
		var cols: Variant = k.get("colors")
		if typeof(cols) != TYPE_ARRAY or (cols as Array).size() < int(SHAPE_COLORS[str(k["shape"])]) or not (cols as Array).all(func(c): return _is_rgb(c)):
			bad.append("battle3d.json: kind '%s' needs %d [r, g, b] colours for its shape" % [kind, int(SHAPE_COLORS[str(k["shape"])])])
		var sz: Variant = k.get("size")
		if typeof(sz) != TYPE_ARRAY or (sz as Array).size() != 2 or float(sz[0]) <= 0.0 or float(sz[0]) > float(sz[1]) or float(sz[1]) > 8.0:
			bad.append("battle3d.json: kind '%s' needs a size [min, max] above 0 and at most 8 tiles" % kind)
	if not bad.is_empty():
		return bad
	var used := {}
	var stages: Variant = dat["stages"]
	if typeof(stages) != TYPE_DICTIONARY or (stages as Dictionary).is_empty():
		return bad + ["battle3d.json: stages must be a table with at least one stage"]
	SceneryArt._load()
	for sid in SceneryArt._data.get("scenes", {}):
		if not (stages as Dictionary).has(sid):
			bad.append("battle3d.json: the scenery scene '%s' has no stage" % sid)
	var colors: Dictionary = GameSandbox.data()["tiles"]["colors"]
	for sid in stages:
		var st: Variant = stages[sid]
		if typeof(st) != TYPE_DICTIONARY:
			bad.append("battle3d.json: stage '%s' must be a table" % sid)
			continue
		if not colors.has(str(st.get("ground", ""))):
			bad.append("battle3d.json: stage '%s' has a ground '%s' with no colour in sandbox.json tiles.colors" % [sid, st.get("ground", "")])
		if not _is_rgb(st.get("sky")):
			bad.append("battle3d.json: stage '%s' needs a sky [r, g, b]" % sid)
		if st.has("ground_shade") and (float(st["ground_shade"]) < -0.8 or float(st["ground_shade"]) > 0.0):
			bad.append("battle3d.json: stage '%s' ground_shade must be -0.8 to 0" % sid)
		bad += _props_problems("stage '%s'" % sid, st.get("props"), kinds, float(dat["floor_max"]), used)
	var ex: Variant = dat["extras"]
	if typeof(ex) != TYPE_DICTIONARY or not ex.has("town") or not ex.has("legend"):
		bad.append("battle3d.json: extras needs town and legend")
	else:
		for k in ["town", "legend"]:
			bad += _props_problems("extras.%s" % k, ex[k], kinds, float(dat["floor_max"]), used)
	for kind in kinds:
		if not used.has(kind):
			bad.append("battle3d.json: kind '%s' is on no stage" % kind)
	return bad


static func _is_rgb(v: Variant) -> bool:
	return typeof(v) == TYPE_ARRAY and (v as Array).size() == 3 and (v as Array).all(func(x): return typeof(x) in [TYPE_INT, TYPE_FLOAT] and float(x) >= 0.0 and float(x) <= 1.0)


static func _props_problems(where: String, list: Variant, kinds: Dictionary, floor_max: float, used: Dictionary) -> Array:
	var bad: Array = []
	if typeof(list) != TYPE_ARRAY:
		return ["battle3d.json: %s needs a list of props" % where]
	for e in list:
		if typeof(e) != TYPE_DICTIONARY or not kinds.has(str(e.get("kind", ""))):
			bad.append("battle3d.json: %s names a prop kind that is not in kinds: %s" % [where, str(e)])
			continue
		var kind := str(e["kind"])
		used[kind] = true
		var shape := str(kinds[kind]["shape"])
		if not BANDS.has(str(e.get("band", ""))):
			bad.append("battle3d.json: %s: %s needs a band, one of %s" % [where, kind, ", ".join(BANDS)])
			continue
		if shape == "wall":
			if str(e["band"]) != "back":
				bad.append("battle3d.json: %s: a wall (%s) only runs along the back" % [where, kind])
			continue
		if e.has("at"):
			if typeof(e["at"]) != TYPE_ARRAY or (e["at"] as Array).is_empty() or not (e["at"] as Array).all(func(x): return typeof(x) in [TYPE_INT, TYPE_FLOAT] and absf(float(x)) <= 1.0):
				bad.append("battle3d.json: %s: %s at needs places from -1 to 1" % [where, kind])
		elif typeof(e.get("count")) not in [TYPE_INT, TYPE_FLOAT] or int(e["count"]) < 1 or int(e["count"]) > 16:
			bad.append("battle3d.json: %s: %s needs a count of 1 to 16 (or at)" % [where, kind])
		if str(e["band"]) == "floor" and float(kinds[kind]["size"][1]) > floor_max:
			bad.append("battle3d.json: %s: %s is too tall for the floor (at most %s tiles), where the fighters stand" % [where, kind, floor_max])
	return bad
