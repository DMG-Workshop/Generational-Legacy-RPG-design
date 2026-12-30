## The open world in 2.5D (the Graphics setting "World view", GraphicsSettings.world_view()): real 3D
## blocks with a pixel-art look, seen by an orthographic camera at an isometric angle. The technique is the rendering trial's
## "lowres" one (trial/iso_trial.gd, docs/RENDER_TRIAL.md): the world is drawn into a small SubViewport (the map area divided by the
## pixel scale) and that picture is scaled up with nearest filtering, so every rendered pixel is a crisp square; the camera is put on
## whole rendered pixels so edges do not shimmer, and the picture is shifted by what the snap took off so the view still glides.
##
## What it draws: the ground as chunked meshes from GameWorldGen's heights (rounded to `height_step`), each column's top in its ground
## kind's colour (GroundArt.base_color), its sides where a neighbour is lower (so cliffs show), water and fords as a flat translucent
## surface; the figures the sandbox screen hands it (`set_figures`) as Sprite3D billboards of the same SpriteArt pictures; the town
## buildings as boxes their own size with BuildingArt's front and colours and a roof that thins and lifts as the heir comes near (doll
## houses, with the inside and its people under it); the town walls, towers and gates from WallArt's pictures, stippled away where they
## stand between the camera and the heir, the leaves across a shut gate; the family's built pieces as blocks of their glyphs on the
## ground and every storey, their storeys and roofs lifting as the town's do, and a storey shown with the ground dimmed (`set_level`);
## loot on the ground as small models by its shape (`set_markers`) that bob, blink, pulse (the beams) and glint (the gems) as from above (`animate_drops`); and, still as stand-ins, nodes as upright cards of their glyphs. The light and its tint follow
## GameDay.look, and windows glow at night. All numbers are data/art/world3d.json.
##
## A rendering node: it reads the dynasty and draws, never changes it, draws no die. `project` and `pick` are the maths the screen's
## clicks, taps and overlay use: `project(x, z, y)` is where a world point shows in the map area, `pick(p)` the tile a point of the map
## area shows (a ray from the camera through it, followed over the columns' heights). Both work headless: they need no rendering.
extends Control

const UiSettings := preload("res://ui/play/ui_settings.gd")
const RenderOrigin := preload("res://ui/play/render_origin.gd")
const GraphicsSettings := preload("res://ui/play/graphics_settings.gd")
const Shadows := preload("res://ui/play/world3d_shadows.gd")
const Art := preload("res://ui/play/world3d_art.gd")
const SkyNode := preload("res://ui/play/world3d_sky.gd")
const Rooms := preload("res://ui/play/world3d_rooms.gd")
const Dungeon := preload("res://ui/play/world3d_dungeon.gd")
const Under := preload("res://ui/play/world3d_under.gd")
const Mine := preload("res://ui/play/world3d_mine.gd")
const Walls := preload("res://ui/play/world3d_walls.gd")
const DropArt := preload("res://ui/play/drop_art.gd")
const PATH := "res://data/art/world3d.json"
const SIDES := [Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0)]
const WHITE := "__white"
const CARD_STEP := 0.002   # how far apart (world units, along the camera's sight) the upright pictures of two neighbouring rows stand (`_apart`)
const AHEAD := 48.0          # tiles on the way the view is going a chunk beyond the screen is looked for on it (`due_in`)
const ASIDE := 2.0           # a tile beyond the screen off that way counts as so many on it: the rider may turn
const FAR_OFF := 24.0        # while the view goes, nothing due within so many tiles: the ground beyond gets the least of its share
const SOON := 12.0           # a chunk due within so many tiles gets more of a frame, and within half of them waits for no worker
const EDGE := 4              # while the view goes, so few chunks at the screen's edge without their trees get them over some frames, not in one
const CARD_HALF := 32      # the steps start over every 2 * CARD_HALF rows of tiles

static var _cache: Dictionary = {}
static var _glyph_tex: ImageTexture = null
static var _glyph_at: Dictionary = {}   # glyph id -> its column in the glyph atlas
static var _looks: Dictionary = {}      # a town building's look (kind, style, size, door) -> its texture and rectangles (building_look)
static var _wall_atlas: Dictionary = {} # the town walls' pictures in one texture (wall_atlas)
static var _cut_shader: Shader = null
static var _turn_shader: Shader = null
static var _tiles: Dictionary = {}      # "seed|cx|cz" -> what the seed says of a chunk's tiles (_tiles_of), kept across views
static var _tiles_src: Dictionary = {}  # the data they were read with
static var _tiles_rev := 0              # GameWorldGen.land_rev() they were read at (a far block's places loaded since: the chunks it reaches read again)
static var _bmeshes: Dictionary = {}    # "seed|building id|look" -> its meshes (building_meshes), kept across views

## The walls' and the built pieces' shader: their picture cut to its outline, lit, dimmed by `shade` upstairs, and stippled away (a
## 4 by 4 ordered dither keeping `keep` of the pixels) where it stands between the camera and the heir (`heir`, the middle of their
## figure) within `radius` of them on the screen and higher than their feet (`feet`: a floor in front of them stays whole).
## `cuts_away` is the same test in GDScript.
const CUT_SHADER := """
shader_type spatial;
render_mode cull_back, specular_disabled;
uniform sampler2D tex : source_color, filter_nearest;
uniform vec3 heir = vec3(0.0, -10000.0, 0.0);
uniform float radius = 2.5;
uniform float keep = 0.35;
uniform float shade = 1.0;
uniform float feet = -10000.0;
const float BAYER[16] = float[16](0.0, 8.0, 2.0, 10.0, 12.0, 4.0, 14.0, 6.0, 3.0, 11.0, 1.0, 9.0, 15.0, 7.0, 13.0, 5.0);
void fragment() {
	vec4 c = texture(tex, UV);
	if (c.a < 0.5) {
		discard;
	}
	vec3 hv = (VIEW_MATRIX * vec4(heir, 1.0)).xyz;
	float wy = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).y;
	if (VERTEX.z > hv.z + 0.6 && length(VERTEX.xy - hv.xy) < radius && wy > feet + 0.3) {
		int i = (int(FRAGCOORD.x) % 4) + (int(FRAGCOORD.y) % 4) * 4;
		if ((BAYER[i] + 0.5) / 16.0 >= keep) {
			discard;
		}
	}
	ALBEDO = c.rgb * COLOR.rgb * shade;
	ROUGHNESS = 1.0;
}
"""

## The upright pictures (trees, herbs, signposts) of a view turned away from the data's yaw: the chunks' meshes are always built facing the
## data's camera, and each corner of a picture carries in UV2 how far it lies from its picture's middle across the view (x) and how
## far it was moved along the line of sight (y, `_apart`), so the pictures are turned to face the camera here, by `side` and `away` (the
## camera's two directions less the data's), and no chunk is built again for a turn. Else what the materials of the unturned view draw.
const TURN_SHADER := """
shader_type spatial;
render_mode cull_disabled, specular_disabled;
uniform sampler2D tex : source_color, filter_nearest;
uniform vec3 side = vec3(0.0);
uniform vec3 away = vec3(0.0);
uniform float shade = 1.0;
void vertex() {
	VERTEX += side * UV2.x + away * UV2.y;
}
void fragment() {
	vec4 c = texture(tex, UV);
	if (c.a * COLOR.a < 0.5) {
		discard;
	}
	ALBEDO = c.rgb * COLOR.rgb * shade;
	ROUGHNESS = 1.0;
}
"""
const TURN_MARGIN := 4.0   # how far (tiles) a turned picture may stand out of the box its mesh was built in

var d: GameDynasty
var viewport: SubViewport
var shown: TextureRect          # the small picture, scaled up with nearest filtering
var world: Node3D
var camera: Camera3D
var sun: DirectionalLight3D
var env: Environment
var terrain: Node3D             # the chunks
var figures_root: Node3D        # the billboards
var markers: MeshInstance3D     # what lies on the ground that is no drop model (placeholder boxes), rebuilt when it changes
var drop_nodes: Array[MeshInstance3D] = []   # the drops' models, one node each (children of `markers`), kept and reused; the first `drop_count` show
var drop_count := 0
var _drop_base := PackedFloat32Array()   # each shown drop's foot height (drawn numbers), its uid (the bob's step) and when it goes (world clock)
var _drop_uid := PackedInt32Array()
var _drop_until := PackedFloat64Array()
var motion := true                       # things move: no reduced motion (read at each sync; the camera's ease, the drops' bob and blink)
var _drop_meshes := {}                   # "shape|colour" -> a drop's model standing at (0, 0, 0), shared by every drop that looks so
var _drop_glint: Array = []              # each shown drop's glint node (a child of its model's node; null for all but a gem), shared mesh
var _glint_mesh: ArrayMesh               # a gem's glint: a cross standing across the camera's view, made once
var _mat_glint: StandardMaterial3D
var _mat_shade: ShaderMaterial          # the shadows (World3DShadows), laid along the sun
var figure_shadows: MeshInstance3D      # those of the figures, laid again each frame
var _mat_beam: StandardMaterial3D        # the beams' material, its brightness pulsing (DropArt.beam_pulse)
var _mat_blink: StandardMaterial3D       # a drop's model in the dim half of its blink (DropArt.BLINK_ALPHA of it shows)
var beams: MeshInstance3D       # the columns of light over the drops that beam (a child of `markers`)
var chunks := {}                # Vector2i chunk -> Node3D (children: ground, water, nodes, props)
var sprites := {}               # figure key -> Sprite3D
var ghosts := {}                # figure key -> its see-through copy, drawn over everything (`xray`: the heir and the party are never lost behind a roof)
var build_budget := -1          # most chunks one sync may build (0: no limit; -1: the data's, after the first view)
var builds := 0                 # chunks built so far (tests)
var waiting := 0                # chunks the last sync wanted but left for later
var opening_ms := 0.0   # over 0 while the world opens behind its loading screen: the screen's own chunks too are built bit by bit, this long a frame
var staged := false             # the screen's view: the chunks on the screen first and at once, the rest over the next frames (_stream_staged)
var first_built := 0            # chunks on the screen the last staged sync had to build at once
var org := Vector2i.ZERO        # the render origin (whole tiles, RenderOrigin): everything is drawn at world - org, so float32 stays fine far from (0, 0); (0, 0) over the home
var org_v := Vector3.ZERO       # the same as a Vector3 (x, 0, z)
var rebases := 0                # times the origin moved (tests)
var focus := Vector3.ZERO       # the point the camera looks at, RELATIVE to the render origin (eased after the target; `focus_world` is the world's)
var area := Vector2(2, 2)       # the map area, in screen pixels
var px_per_unit := 16.0         # screen pixels a world unit covers
var pixel_scale := 3.0          # layout pixels a rendered pixel covers: the preset's real pixels over GraphicsSettings.sharpness
var view_basis := Basis()       # the camera's turn: yaw about the vertical, then the pitch down
var home_basis := Basis()       # the same at the data's own yaw: what the chunks' upright pictures are built facing
var side_basis := Basis()       # the same at the quarter the walls, rooms and mounds are drawn for (`quarter`)
var quarter := 0                # the quarter turn (0 to 3) nearest to where the camera is: which walls are cut to stubs, which side a mound stands on
var turns := 0                  # the quarter turns asked for (any whole number: 4 is once round; the camera goes there the way it was asked)
var turned_deg := 0.0           # how far the camera is turned from the data's yaw now (degrees; eased toward turns * 90)
var _turn_from := 0.0           # where the turn under way began, and how much of it is done (0 to 1; 1: standing)
var _turn_done := 1.0
var _side_works := 0            # times the things drawn for one side were made for another (tests)
var vp_size := Vector2i(2, 2)   # the SubViewport's size in rendered pixels
var shift := Vector2.ZERO       # what the pixel snap took off, put back on the shown picture (screen pixels)
var visible_tiles := Rect2i()   # the tiles the camera sees (within view_depth of the focus), for the screen's lists of what is near
var _plane := Vector2.ZERO      # the focus in the camera's plane (not snapped)
var _started := false
var _rebased := false           # the origin moved this sync: the view is built whole
var _jumped := false            # this sync put the camera somewhere new at once (the first, a gate, a door): that view is built whole
var _going := Vector2.ZERO      # the way the view has been going over the ground, 1 long at a steady pace
var _focus_was := Vector2.INF
var _dirty := {}                # chunk -> true: built again at the next sync
var _paved_rev := 0            # GameTraffic.paved_rev the built chunks were built with (a road the house built since: built again)
var _land_rev := -1             # GameWorldGen.land_rev() the built chunks were built with (-1: not yet asked)
var _mat_ground: StandardMaterial3D
var _mat_plain: StandardMaterial3D   # faces coloured only by their vertices (the markers, the holes' insides)
var _mat_trees: StandardMaterial3D   # the trees' pictures (Art.tree_atlas)
var _mat_decal: StandardMaterial3D   # the wilds' tones and decoration, the trails and landmarks, laid flat on the ground (see-through)
var sky: Node3D                      # the night's lights and halos, the weather, the smoke, the footprints and the props (world3d_sky.gd)
var room: Node3D                     # an interior drawn as a room (world3d_rooms.gd), or null on the open world
var indoor := ""                     # the interior shown ("" the open world)
var room_cells := {}                 # its cells (GameInterior.cells' shape)
var _room_solids := {}               # what a click's ray meets in the room: {tile: [Vector3(lo, hi, 0)]}
var _perf := {}                      # the performance settings in force (perf())
var frame_ms := 0.0                  # the last frames' time, eased (the debug line)
var _mat_water: StandardMaterial3D
var _mat_nodes: StandardMaterial3D
var _mat_nodes_turned: ShaderMaterial   # the upright pictures' while the view is turned (TURN_SHADER)
var _mat_trees_turned: ShaderMaterial
var _mat_walls: ShaderMaterial    # the town walls (the stippling shader, the walls' pictures)
var _mat_pieces: ShaderMaterial   # the family's pieces (the stippling shader, the glyphs)
var _mat_lift: StandardMaterial3D # the family's storeys and roofs while they lift (see-through, the glyphs)
var _mat_glow: StandardMaterial3D # lit windows at night, added to the picture
var _bmats := {}                  # a building look's key -> its material in this view
var _marker_key := ""
var buildings := {}               # town building id -> {walls, roof, cut (MeshInstance3D), rect, base, top, alpha, chunk}: for the reveal
var family_whole: MeshInstance3D  # the family's storeys and roofs, whole
var family_lifting: MeshInstance3D   # and those lifting as the heir comes near
var roof_steps := {}              # GameReveal.roof_steps as last drawn ("x,z" -> step)
var level := 0                    # the storey shown (0 the ground)
var heir_at := Vector2.INF        # where the heir stands (tiles), set by the screen; INF: the camera's target
var _heir_mid := Vector3(0, -10000, 0)   # the middle of the heir's figure, for the walls' stippling
var _heir_feet := -10000.0
var _family_dirty := true
var _family_tile := Vector2i(-99999, -99999)
var _built_hash := 0
var _damage_hash := 0
var _built_seen := {}
var _damage_seen := {}
var _shade := 1.0
var _shut := false                # the town gates are shut (their leaves are drawn)
var _through := GameWorldGen.NOWHERE   # the middle of the gate the watch has open for the heir by night (GameWalls.let_through)
var spent_ms := 0.0               # what this frame has already taken before the view is synced: the margin gets the less (`left_of`)
var _shades := true
var _shaded := true               # whether the ground's shadows show (not indoors, nor with a preset that has none)
var _glow_on := false             # the windows glow (night)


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


static var _perf_cache := {}
static var _perf_rev := -1
static var _perf_path := ""


## The 2.5D view's performance settings in force: the graphics preset's row of `perf` (the chunks kept beyond the view, the real lights
## and their cap, the weather's particles, the share of the decoration drawn), the battery saver turning the lights and the weather off,
## the preset's weather effects (graphics.json `weather_particles`) and the data's `lights.enabled` switch over it. Read again when a
## setting is stored.
## How much smaller than in the view from above a person ("person_scale") or a creature ("creature_scale") stands in 2.5D, so
## they are in proportion to the houses and trees (`figures` in world3d.json; 1.0 if missing).
static func figure_scale(key: String) -> float:
	return float((setting("figures") as Dictionary).get(key, 1.0))


static func perf() -> Dictionary:
	if not _perf_cache.is_empty() and _perf_rev == UiSettings.revision and _perf_path == UiSettings.path:
		return _perf_cache
	var rows: Dictionary = setting("perf")
	var p: Dictionary = (rows.get(GraphicsSettings.preset(), rows.get(GraphicsSettings.default_id(), {})) as Dictionary).duplicate()
	if GraphicsSettings.battery_saver():
		p["lights"] = false
		p["weather"] = false
	if not GraphicsSettings.effect_on("weather_particles"):
		p["weather"] = false
	if not bool(setting("lights")["enabled"]):
		p["lights"] = false
	if not bool(p.get("lights", false)):
		p["light_cap"] = 0
	p["pixel_scale"] = scale_in_force()
	_perf_cache = p
	_perf_rev = UiSettings.revision
	_perf_path = UiSettings.path
	return p


## Forgets the performance settings read (a test that changes the data).
static func forget_perf() -> void:
	_perf_cache = {}


## A line for a debug readout: the chunks, lights and the frame time.
func debug_line() -> String:
	return "2.5D  %d chunks  %d lights  %d halos  %.1f ms" % [chunks.size(), sky.lights_on() if sky != null else 0, sky.halos() if sky != null else 0, frame_ms]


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
	if GameWorldGen.is_open_sea(x, z):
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
	return {"top": top, "kind": GameRelief.kind(GameRelief.drawn(seed_value, x, z, t)), "wet": wet, "water_y": water_y, "surface": maxf(top, water_y), "height": h, "body": body}


## The world y something standing at (x, z) stands on: the top of its column, or the water over it.
func stand_y(x: float, z: float) -> float:
	if indoor != "":
		return 0.0   # a room's floor
	return float(column(d.seed_value, floori(x), floori(z))["surface"])


## The chunk a tile is in (floored, so negative tiles work).
static func chunk_of(x: int, z: int) -> Vector2i:
	var n := int(setting("chunk"))
	return Vector2i(floori(float(x) / n), floori(float(z) / n))


# ---------------------------------------------------------------- the render origin

## A world tile point (x, z) as the view draws it: relative to the render origin (the subtraction is exact; the result is small).
func lv(x: float, z: float) -> Vector2:
	return RenderOrigin.local(org, x, z)


## A world point (x, y, z) as drawn.
func to_local(p: Vector3) -> Vector3:
	return Vector3(p.x - float(org.x), p.y, p.z - float(org.y))


## A drawn point as the world's.
func to_world(l: Vector3) -> Vector3:
	return Vector3(l.x + float(org.x), l.y, l.z + float(org.y))


## The camera's focus in world tile coordinates (x, z; y the height).
func focus_world() -> Vector3:
	return to_world(focus)


## The whole tile the focus is over.
func focus_tile() -> Vector2i:
	return RenderOrigin.tile_of(org, focus.x, focus.z)


## Moves the render origin to `to` (whole tiles): the focus keeps its place on the ground, every chunk is dropped and built again at the
## new origin (their meshes are relative to it), and what is built from lists (the family's pieces, the markers) is made again.
func rebase(to: Vector2i) -> void:
	if to == org:
		return
	var delta := to - org
	focus = Vector3(focus.x - float(delta.x), focus.y, focus.z - float(delta.y))
	org = to
	org_v = Vector3(float(to.x), 0.0, float(to.y))
	rebases += 1
	for c in chunks.keys():
		_free_chunk(c)
	_dirty = {}
	_family_dirty = true
	_marker_key = ""
	_rebased = true
	if sky != null:
		sky.invalidate()


## The origin the view wants for a target at world (x, z): none (0, 0) in a room (its cells are drawn at their own numbers), else the
## current one until the target is more than RenderOrigin.LIMIT from it.
func wanted_origin(x: float, z: float) -> Vector2i:
	if indoor != "":
		return Vector2i.ZERO
	return RenderOrigin.next(org, x, z)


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
	beams = MeshInstance3D.new()
	beams.name = "Beams"
	markers.add_child(beams)
	_perf = perf()
	SeasonLook.follow(str(dyn.world.season()["id"]))
	SeasonLook.finish()
	_mat_shade = Shadows.material()
	figure_shadows = MeshInstance3D.new()
	figure_shadows.name = "FigureShadows"
	figure_shadows.material_override = _mat_shade
	figure_shadows.extra_cull_margin = 8.0
	world.add_child(figure_shadows)
	_mat_ground = StandardMaterial3D.new()
	_mat_ground.vertex_color_use_as_albedo = true
	_mat_ground.roughness = 1.0
	_mat_ground.metallic_specular = 0.0
	_mat_ground.albedo_texture = Art.ground_atlas(int(setting("decor")["texture_px"]))["tex"]
	_mat_ground.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	_mat_plain = StandardMaterial3D.new()
	_mat_plain.vertex_color_use_as_albedo = true
	_mat_plain.roughness = 1.0
	_mat_plain.metallic_specular = 0.0
	_mat_trees = StandardMaterial3D.new()
	_mat_trees.albedo_texture = Art.tree_atlas(setting("trees"))["tex"]
	_mat_trees.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	_mat_trees.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	_mat_trees.alpha_scissor_threshold = 0.5
	_mat_trees.vertex_color_use_as_albedo = true
	_mat_trees.roughness = 1.0
	_mat_trees.metallic_specular = 0.0
	_mat_trees.cull_mode = BaseMaterial3D.CULL_DISABLED
	_mat_decal = StandardMaterial3D.new()
	_mat_decal.albedo_texture = glyph_texture()
	_mat_decal.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	_mat_decal.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mat_decal.vertex_color_use_as_albedo = true
	_mat_decal.roughness = 1.0
	_mat_decal.metallic_specular = 0.0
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
	if _turn_shader == null:
		_turn_shader = Shader.new()
		_turn_shader.code = TURN_SHADER
	_mat_nodes_turned = ShaderMaterial.new()
	_mat_nodes_turned.shader = _turn_shader
	_mat_nodes_turned.set_shader_parameter("tex", _mat_nodes.albedo_texture)
	_mat_trees_turned = ShaderMaterial.new()
	_mat_trees_turned.shader = _turn_shader
	_mat_trees_turned.set_shader_parameter("tex", _mat_trees.albedo_texture)
	for m in [_mat_nodes_turned, _mat_trees_turned]:
		(m as ShaderMaterial).set_shader_parameter("side", Vector3.ZERO)
		(m as ShaderMaterial).set_shader_parameter("away", Vector3.ZERO)
	markers.material_override = _mat_plain
	_mat_blink = _mat_plain.duplicate() as StandardMaterial3D
	_mat_blink.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mat_blink.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_ALWAYS
	_mat_blink.albedo_color = Color(1, 1, 1, DropArt.BLINK_ALPHA)
	var mat_beam := StandardMaterial3D.new()
	mat_beam.vertex_color_use_as_albedo = true
	mat_beam.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat_beam.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat_beam.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat_beam.cull_mode = BaseMaterial3D.CULL_DISABLED
	beams.material_override = mat_beam
	_mat_beam = mat_beam
	if _cut_shader == null:
		_cut_shader = Shader.new()
		_cut_shader.code = CUT_SHADER
	var wd: Dictionary = setting("walls")
	_mat_walls = ShaderMaterial.new()
	_mat_walls.shader = _cut_shader
	_mat_walls.set_shader_parameter("tex", wall_atlas()["tex"])
	_mat_pieces = ShaderMaterial.new()
	_mat_pieces.shader = _cut_shader
	_mat_pieces.set_shader_parameter("tex", glyph_texture())
	for m in [_mat_walls, _mat_pieces]:
		m.set_shader_parameter("radius", float(wd["cutout_radius"]))
		m.set_shader_parameter("keep", float(wd["cutout_keep"]))
	_mat_lift = StandardMaterial3D.new()
	_mat_lift.albedo_texture = glyph_texture()
	_mat_lift.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	_mat_lift.vertex_color_use_as_albedo = true
	_mat_lift.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mat_lift.roughness = 1.0
	_mat_lift.metallic_specular = 0.0
	_mat_glow = StandardMaterial3D.new()
	_mat_glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mat_glow.vertex_color_use_as_albedo = true
	_mat_glow.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_mat_glow.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var fam := Node3D.new()
	fam.name = "Family"
	world.add_child(fam)
	family_whole = MeshInstance3D.new()
	family_whole.name = "Whole"
	family_whole.material_override = _mat_pieces
	fam.add_child(family_whole)
	family_lifting = MeshInstance3D.new()
	family_lifting.name = "Lifting"
	family_lifting.material_override = _mat_lift
	fam.add_child(family_lifting)
	home_basis = basis_of(float(setting("yaw")), float(setting("pitch")))
	view_basis = home_basis
	side_basis = home_basis
	sky = SkyNode.new()
	sky.name = "Sky"
	world.add_child(sky)
	sky.setup(self)


## The 8 by 8 glyphs of the tile view (nodes, the wilds' trees), side by side in one texture, for the upright cards of the nodes.
static func glyph_texture() -> ImageTexture:
	if _glyph_tex != null:
		return _glyph_tex
	var glyphs: Dictionary = TileView.all_glyphs()
	var ids: Array = glyphs.keys()
	ids.sort()
	var img := Image.create(8 * (ids.size() + 1), 8, false, Image.FORMAT_RGBA8)
	for i in ids.size():
		TileView._paint_glyph(img, i * 8, 8, glyphs[ids[i]])
		_glyph_at[str(ids[i])] = i
	img.fill_rect(Rect2i(ids.size() * 8, 0, 8, 8), Color.WHITE)   # a white glyph, for faces coloured only by their vertices
	_glyph_at[WHITE] = ids.size()
	_glyph_tex = ImageTexture.create_from_image(img)
	return _glyph_tex


# ---------------------------------------------------------------- the camera, the maths of the screen

## One frame: the camera eases after `target` (tiles: where the heir is drawn, the middle of their tile), `cell` is the top-down view's
## cell in screen pixels (the zoom in it), `map_area` the size of the map, `look` GameDay.look. Builds the chunks the camera now sees
## (within the budget), frees those far away, and sets the light.
func sync(target: Vector2, cell: float, map_area: Vector2, dt: float, look: Dictionary) -> void:
	area = Vector2(maxf(2.0, map_area.x), maxf(2.0, map_area.y))
	size = area
	if dt > 0.0:
		frame_ms = lerpf(frame_ms, dt * 1000.0, 0.1) if frame_ms > 0.0 else dt * 1000.0
	var pf := perf()
	if pf != _perf:
		if float(pf.get("decor", 1.0)) != float(_perf.get("decor", 1.0)):
			for c in chunks:
				_dirty[c] = true   # the decoration is drawn again at its new density
		_perf = pf
	px_per_unit = maxf(1.0, cell * float(setting("cell_scale")))
	pixel_scale = float(scale_in_force()) / GraphicsSettings.sharpness(self)
	_rebased = false
	rebase(wanted_origin(target.x, target.y))
	var tl := lv(target.x, target.y)
	var goal := Vector3(tl.x, stand_y(target.x, target.y) + storey_lift(level), tl.y)
	motion = DropArt.motion_on()   # (the settings file is read once a frame, here)
	var follow := float(setting("follow_seconds")) if motion else 0.0
	_jumped = _rebased or not _started or Vector2(focus.x - goal.x, focus.z - goal.z).length() > float(setting("snap_tiles"))
	if _jumped or follow <= 0.0 or dt <= 0.0:
		focus = goal
		_started = true
	else:
		focus = focus.lerp(goal, 1.0 - exp(-dt / follow))
	_ease_turn(dt)
	_place_camera()
	_light(look)
	if look.has("season"):
		SeasonLook.follow(str(look["season"]))
	SeasonLook.tick()
	Shadows.set_cast(_mat_shade, look)
	_shades = indoor == "" and bool(_perf.get("shadows", true))
	if _shades != _shaded:
		_shaded = _shades
		for c in chunks:
			_show_shades(chunks[c])
	if indoor == "":
		_watch_built()
		_set_lights(look)
		_stream()
		_reveal()
		_family()
	sky.update(look, dt)
	var hp := _heir_point()
	_heir_feet = stand_y(hp.x, hp.y) + storey_lift(level)
	var hl := lv(hp.x, hp.y)
	_heir_mid = Vector3(hl.x, _heir_feet + float(GameSandbox.data()["view"]["figure_tiles"]) * 0.5, hl.y)
	for m in [_mat_walls, _mat_pieces]:
		(m as ShaderMaterial).set_shader_parameter("heir", _heir_mid)
		(m as ShaderMaterial).set_shader_parameter("feet", _heir_feet)


func _show_shades(node: Node3D) -> void:
	var s := node.get_node_or_null("Shades") as Node3D
	if s != null:
		s.visible = _shaded


## The things that change with the hour: the gates' leaves while they are shut, and the windows' glow as the light fails.
func _set_lights(look: Dictionary) -> void:
	var shut := GameWalls.shut_now(d)
	var gd: Dictionary = setting("glow")
	var lit := clampf(float(look.get("light", 1.0)), 0.0, 1.0)
	var from := maxf(0.01, float(gd["from_light"]))
	var k := clampf((from - lit) / from, 0.0, 1.0) * float(gd["strength"])
	var on := k > 0.01
	_mat_glow.albedo_color = Color(k, k, k, 1.0)
	var by := GameWalls.let_through(d, heir_at.x, heir_at.y) if shut else {}   # (the watch has one open while the heir goes through)
	var through: Vector2i = by["centre"] if not by.is_empty() else GameWorldGen.NOWHERE
	if shut == _shut and on == _glow_on and through == _through:
		return
	_shut = shut
	_through = through
	_glow_on = on
	for c in chunks:
		var lv := (chunks[c] as Node3D).get_node_or_null("Leaves")
		if lv != null:
			(lv as Node3D).visible = shut and not _by_gate(c)
	for id in buildings:
		_glow_one(buildings[id])


## Whether a chunk holds the leaf of the gate open for the heir (a leaf stands whole in the chunk of its gate's middle).
func _by_gate(c: Vector2i) -> bool:
	return not GameWorldGen.is_nowhere(_through) and Rect2i(c * int(setting("chunk")), Vector2i.ONE * int(setting("chunk"))).has_point(_through)


## Puts the camera and the shown picture where the focus says: the camera on whole rendered pixels, the picture shifted by the rest.
func _place_camera() -> void:
	var local := view_basis.inverse() * focus
	_plane = Vector2(local.x, local.y)
	var r := px_per_unit / pixel_scale   # rendered pixels a world unit
	var sx := roundf(local.x * r) / r
	var sy := roundf(local.y * r) / r
	var want := Vector2i(ceili(area.x / pixel_scale) + 2, ceili(area.y / pixel_scale) + 2)
	if want != vp_size:
		vp_size = want
		viewport.size = vp_size
	camera.size = float(vp_size.y) / r
	camera.transform = Transform3D(view_basis, view_basis * Vector3(sx, sy, local.z + float(setting("distance"))))
	shift = Vector2((sx - local.x) * px_per_unit, -(sy - local.y) * px_per_unit)
	shown.size = Vector2(vp_size) * pixel_scale
	shown.position = area * 0.5 - shown.size * 0.5 + shift
	visible_tiles = _visible_box()
	if turning():   # what the camera will see when it stands is kept meanwhile: a turn frees no chunk it needs again
		var now := view_basis
		view_basis = basis_at(turns)
		var pl := view_basis.inverse() * focus
		var was := _plane
		_plane = Vector2(pl.x, pl.y)
		visible_tiles = visible_tiles.merge(_visible_box())
		view_basis = now
		_plane = was


# ---------------------------------------------------------------- the turn (quarter turns about the vertical)

## The camera's basis `n` quarter turns from the data's yaw (the data's own exactly at 0, 4, -4...).
func basis_at(n: int) -> Basis:
	var q := posmod(n, 4)
	return home_basis if q == 0 else basis_of(float(setting("yaw")) + 90.0 * float(q), float(setting("pitch")))


## Asks for the view `n` quarter turns from the data's yaw (WorldCamera.turns: a whole number, 1 more is the camera one place round to the
## right). The next syncs swing it there over `turn_seconds`, or it stands there at once with `at_once`, before the first view and with
## reduced motion.
func turn_to(n: int, at_once: bool = false) -> void:
	if n == turns and not (at_once and turning()):
		return
	turns = n
	_turn_from = turned_deg
	_turn_done = 0.0
	if at_once or not _started:
		_stand()


## Whether the camera is on its way round.
func turning() -> bool:
	return _turn_done < 1.0


func _stand() -> void:
	_turn_done = 1.0
	turned_deg = 90.0 * float(turns)
	_set_yaw()


## One frame of the swing: eased at both ends; the walls and rooms change sides as the camera passes the halfway point.
func _ease_turn(dt: float) -> void:
	if not turning():
		return
	var secs := float(setting("turn_seconds")) if motion else 0.0
	_turn_done = 1.0 if secs <= 0.0 else minf(1.0, _turn_done + minf(dt, secs * 0.25) / secs)   # (a slow frame never jumps the swing whole)
	if _turn_done >= 1.0:
		_stand()
		return
	turned_deg = lerpf(_turn_from, 90.0 * float(turns), smoothstep(0.0, 1.0, _turn_done))
	_set_yaw()


## Everything that follows the camera's yaw, at `turned_deg`: the basis, the sun (it keeps its place beside the camera, so every side is lit as the
## first is), the upright pictures' facing and, when another quarter is the nearest, what is drawn for one side only (`_change_sides`).
func _set_yaw() -> void:
	view_basis = basis_of(float(setting("yaw")) + turned_deg, float(setting("pitch"))) if turning() else basis_at(turns)
	var l: Dictionary = setting("light")
	var home := view_basis == home_basis
	sun.rotation_degrees = Vector3(float(l["sun_pitch"]), float(l["sun_yaw"]) + (0.0 if home else turned_deg), 0.0)
	for m in [_mat_nodes_turned, _mat_trees_turned]:
		(m as ShaderMaterial).set_shader_parameter("side", _flat_right(view_basis) - _flat_right(home_basis))
		(m as ShaderMaterial).set_shader_parameter("away", view_basis.z - home_basis.z)
	for c in chunks:
		_face_cards(chunks[c])
	var q := posmod(roundi(turned_deg / 90.0), 4)
	if q != quarter:
		quarter = q
		side_basis = basis_at(q)
		_change_sides()


## The way the camera looks over the ground (up the screen), where the turn asked for will stand: (east, south), of length 1.
func looking() -> Vector2:
	var b := basis_at(turns)
	return -Vector2(b.z.x, b.z.z).normalized()


## The camera's right hand along the ground.
static func _flat_right(b: Basis) -> Vector3:
	return Vector3(b.x.x, 0.0, b.x.z).normalized()


## Gives a chunk's upright pictures the material that turns them to the camera while the view is turned, and their own at the data's yaw.
func _face_cards(chunk: Node3D) -> void:
	var home := view_basis == home_basis
	for part in ["Nodes", "Trees"]:
		var mi := chunk.get_node_or_null(part) as MeshInstance3D
		if mi != null:
			mi.material_override = (_mat_nodes if part == "Nodes" else _mat_trees) if home else (_mat_nodes_turned if part == "Nodes" else _mat_trees_turned)
			mi.extra_cull_margin = 0.0 if home else TURN_MARGIN


## What is drawn for one side of the view only is made for the new `quarter`: a room's walls (cut to stubs between the camera and the floor), the
## mounds behind the ways down, the drops' beams and glints, the family's storeys in view. Nothing else is built again for a turn.
func _change_sides() -> void:
	_side_works += 1
	for c in chunks:
		if bool((chunks[c] as Node3D).get_meta("sided", false)):
			_dirty[c] = true
	_marker_key = ""
	_glint_mesh = null
	_family_dirty = true
	if room != null:
		if room.has_method("rebuild"):
			room.rebuild()
		else:
			_make_room()


## A direction or a step over the ground as the data's camera would see it: at the data's yaw itself, a quarter turn on the one that shows
## the same way on the screen there as `v` does here. So "it faces left when its x is below 0" holds for every turn.
func unturned(v: Vector2) -> Vector2:
	match quarter:
		1:
			return Vector2(-v.y, v.x)
		2:
			return Vector2(-v.x, -v.y)
		3:
			return Vector2(v.y, -v.x)
	return v


## The other way: an offset over the ground given for the data's camera (a thing in front of another) as it lies for this turn.
func as_turned(v: Vector2) -> Vector2:
	match quarter:
		1:
			return Vector2(v.y, -v.x)
		2:
			return Vector2(-v.x, -v.y)
		3:
			return Vector2(-v.y, v.x)
	return v


## Whether a thing going along `v` over the ground goes left on the screen.
func goes_left(v: Vector2) -> bool:
	var h := unturned(v)
	return h.x < 0.0 if absf(h.x) > 0.001 else h.y > 0.001


## Where a world point (x and z in tiles, y in world units) shows in the map area, in screen pixels.
func project(world_x: float, world_z: float, height: float) -> Vector2:
	var l := view_basis.inverse() * Vector3(world_x - float(org.x), height, world_z - float(org.y))
	return area * 0.5 + Vector2((l.x - _plane.x) * px_per_unit, -(l.y - _plane.y) * px_per_unit)


## The ray through a point of the map area: [origin, direction], the origin on the camera's plane through the render origin (so the point is relative to it: `to_world` for the world's).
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
		return {"tile": focus_tile(), "point": focus_world()}
	var start := o + dir * ((y_hi - o.y) / dir.y)
	var t_end := (y_lo - y_hi) / dir.y
	var lx := floori(start.x)   # (the cells are followed in the drawn numbers, the tiles asked of the world in its own)
	var lz := floori(start.z)
	var ix := lx + org.x
	var iz := lz + org.y
	var step_x := 1 if dir.x > 0.0 else -1
	var step_z := 1 if dir.z > 0.0 else -1
	var tmax_x := INF
	var tmax_z := INF
	var tdx := INF
	var tdz := INF
	if absf(dir.x) > 0.000001:
		tdx = 1.0 / absf(dir.x)
		tmax_x = ((float(lx + 1) - start.x) if dir.x > 0.0 else (start.x - float(lx))) * tdx
	if absf(dir.z) > 0.000001:
		tdz = 1.0 / absf(dir.z)
		tmax_z = ((float(lz + 1) - start.z) if dir.z > 0.0 else (start.z - float(lz))) * tdz
	var t := 0.0
	var lift := storey_lift(level)
	for n in int(pk["max_cells"]):
		var t_next := minf(tmax_x, tmax_z)
		var top := _pick_surface(ix, iz) + lift
		var y_in := start.y + dir.y * t
		var y_out := start.y + dir.y * t_next
		if level == 0 or indoor != "":   # what stands on the ground first: a building's or wall's face or top, a built piece
			for sp in solids_at(ix, iz):
				var s: Vector3 = sp
				if s.z > 0.5 and roof_steps.has("%d,%d" % [ix, iz]):
					continue   # a lifting storey or roof lets the click through
				if y_out <= s.y and y_in >= s.x:
					var th2 := t if y_in <= s.y else (s.y - start.y) / dir.y
					return {"tile": Vector2i(ix, iz), "point": to_world(start + dir * th2), "solid": true}
		if y_out <= top:
			var th := t if y_in <= top else (top - start.y) / dir.y
			return {"tile": Vector2i(ix, iz), "point": to_world(start + dir * th), "solid": false}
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
	return {"tile": RenderOrigin.tile_of(org, flat.x, flat.z), "point": to_world(flat), "solid": false}


## The height a click's ray meets a tile's ground at: its column's surface outdoors, a room's floor (0) indoors, and far below where
## the room has no cell (the ray goes on).
func _pick_surface(x: int, z: int) -> float:
	if indoor != "":
		return 0.0 if room_cells.has(GameInterior.key(x, z)) else -1000.0
	return float(column(d.seed_value, x, z)["surface"])


## Shows an interior (GameInterior.cells' shape: an interior, or a realm's arrival ground) as a room in place of the open world, or the
## open world again (`id` ""). The camera jumps to the new place; picking finds the room's cells.
func set_room(id: String, cells: Dictionary) -> void:
	if id == indoor:
		return
	indoor = id
	if room != null:
		room.queue_free()
		room = null
	_room_solids = {}
	room_cells = (cells if id.begins_with(GameDelve.SPACE) or GameUnderworld.is_under(id) else cells.duplicate()) if id != "" else {}   # a mine's cells are kept as they are: a dig changes them in place
	terrain.visible = id == ""
	family_whole.get_parent().visible = id == ""
	markers.visible = id == ""
	_started = false   # a new place: the camera is put there at once
	if id != "":
		_make_room(cells)


## Builds the room shown for the quarter the camera is in (a plain room again when the view turns: a mine and a dungeon rebuild themselves).
func _make_room(cells: Dictionary = room_cells) -> void:
	if room != null:
		world.remove_child(room)
		room.queue_free()
	var r: Dictionary
	if indoor.begins_with(GameDelve.SPACE):
		r = Mine.build(self, indoor, cells)   # a mine or cave: rock blocks, floors, the lamp's dark (world3d_mine.gd)
	elif GameUnderworld.is_under(indoor):
		r = Under.build(self, indoor, cells)   # the underworld: its lands a block at a time, what glows, the lamp (world3d_under.gd)
	elif GameDungeons.is_dungeon(indoor):
		r = Dungeon.build(self, indoor, cells)   # a dungeon: its theme, things and dark (world3d_dungeon.gd)
	else:
		r = Rooms.build(self, indoor, cells)
	room = r["node"]
	room.set_meta("faces", r["faces"])
	world.add_child(room)
	_room_solids = r["solids"]


## A wall of a room as blocks of the wall's glyph a tile at a time up its height, with no side where another wall stands beside it.
func _stack_box_room(st: SurfaceTool, cells: Dictionary, x: int, z: int, lo: Vector3, hi: Vector3, uv: Rect2, tint: Color) -> int:
	var made := 1
	_box_top(st, lo, hi, uv, tint.darkened(0.2))
	for s in SIDES:
		if str(cells.get(GameInterior.key(x + s.x, z + s.y), "")) == "wall":
			continue
		var y0 := lo.y
		while y0 < hi.y - 0.001:
			var y1 := minf(hi.y, floorf(y0 - lo.y + 1.0) + lo.y)
			var r := Rect2(Vector2(uv.position.x, uv.position.y + uv.size.y * (1.0 - (y1 - y0))), Vector2(uv.size.x, uv.size.y * (y1 - y0)))
			_box_side(st, lo, hi, s, y0, y1, r, tint)
			made += 1
			y0 = y1
	return made


## What stands over a tile above the ground, for a click: [Vector3(lo, hi, upper)] from its chunk (a town building's body, a piece of
## the town wall, a built piece; `upper` 1 for the family's storeys and roofs), [] where its chunk is not built.
func solids_at(x: int, z: int) -> Array:
	if indoor != "":
		return _room_solids.get(Vector2i(x, z), [])
	var c := chunk_of(x, z)
	if not chunks.has(c):
		return []
	var s: Dictionary = (chunks[c] as Node3D).get_meta("solids", {})
	return s.get(Vector2i(x, z), [])


## The tile a point of the map area shows (the ground and what stands on it: see `pick_point` for figures).
func pick(p: Vector2) -> Vector2i:
	return pick_hit(p)["tile"]


## The point of the open world (x, z in tiles, fractions kept) a point of the map area shows: the feet of a figure whose picture is
## under it (the one nearest the camera), else where the ray meets the ground.
func pick_point(p: Vector2) -> Vector2:
	var key := pick_figure(p)
	if key != "":
		var f: Sprite3D = sprites[key]
		return Vector2(f.position.x + float(org.x), f.position.z + float(org.y))
	var hit: Dictionary = pick_hit(p)
	var pt: Vector3 = hit["point"]
	var tile: Vector2i = hit["tile"]   # (the point is the world's, float32 far out: kept inside its tile, which is exact)
	return Vector2(clampf(pt.x, float(tile.x), float(tile.x) + 0.999), clampf(pt.z, float(tile.y), float(tile.y) + 0.999))


## The key (`set_figures`) of the figure whose picture is under a point of the map area, the one nearest the camera; "" with none.
func pick_figure(p: Vector2) -> String:
	var best := -INF
	var found := ""
	for k in sprites:
		var s: Sprite3D = sprites[k]
		if not s.visible:
			continue
		var feet := project(s.position.x + float(org.x), s.position.z + float(org.y), s.position.y)
		var h := feet.y - project(s.position.x + float(org.x), s.position.z + float(org.y), s.position.y + float(s.get_meta("h", 1.0))).y   # (it stands upright, seen from above)
		var w := float(s.get_meta("w", 1.0)) * px_per_unit
		if Rect2(feet - Vector2(w * 0.5, h), Vector2(w, h)).has_point(p) and feet.y > best:
			best = feet.y
			found = str(k)
	return found


## A direction on the screen (x right, y down; the keys and the stick) as a direction over the ground (x east, y south), the same
## length: up the screen is away from the camera.
func screen_to_world(v: Vector2) -> Vector2:
	if v == Vector2.ZERO:
		return v
	var b := basis_at(turns)   # (where a turn under way will stand, so a held key walks one straight line through it)
	var right := Vector2(b.x.x, b.x.z).normalized()
	var up := Vector2(b.y.x, b.y.z).normalized()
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
	return Rect2i(floori(lo.x) + org.x, floori(lo.y) + org.y, ceili(hi.x) - floori(lo.x) + 1, ceili(hi.y) - floori(lo.y) + 1)


## How far from the focus (in tiles) the camera sees, for the screen's lists of who is near: the farthest corner of the map area
## followed to the ground within `first_depth` of the focus's height (not the whole `visible_tiles` box, which looks `view_depth` up
## and down for the chunks and reaches much further than a figure on the screen: the towns' walkers were worked out from far off).
func view_radius() -> float:
	var depth := float(setting("first_depth"))
	var most := 0.0
	for corner in [Vector2.ZERO, Vector2(area.x, 0.0), Vector2(0.0, area.y), area]:
		var r := ray(corner)
		var o: Vector3 = r[0]
		var dir: Vector3 = r[1]
		for y in [focus.y + depth, focus.y - depth]:
			var q := o + dir * ((float(y) - o.y) / dir.y)
			most = maxf(most, Vector2(q.x - focus.x, q.z - focus.z).length())
	return most + 1.0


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
	var keep := int(_perf.get("keep", setting("keep")))
	var lo := chunk_of(visible_tiles.position.x, visible_tiles.position.y)
	var hi := chunk_of(visible_tiles.end.x, visible_tiles.end.y)
	var out: Array = []
	for cz in range(lo.y - keep, hi.y + keep + 1):
		for cx in range(lo.x - keep, hi.x + keep + 1):
			out.append(Vector2i(cx, cz))
	return out


## The chunks whose ground (between `depth` units under and over the focus) shows on the screen: each chunk of the camera's box whose
## corners at those heights project onto the map area.
func screen_chunks(depth: float) -> Array:
	var lo := chunk_of(visible_tiles.position.x, visible_tiles.position.y)
	var hi := chunk_of(visible_tiles.end.x, visible_tiles.end.y)
	var screen := Rect2(Vector2.ZERO, area)
	var f := _chunk_frame(depth)
	var out: Array = []
	for cz in range(lo.y, hi.y + 1):
		for cx in range(lo.x, hi.x + 1):
			if _rect_of(Vector2i(cx, cz), f).intersects(screen):
				out.append(Vector2i(cx, cz))
	return out


## Where chunks lie on the screen, from which `_rect_of` tells any one's place (the view is parallel, so every chunk's is the same, moved):
## [the focus's chunk, the rectangle round its corners `depth` under and over the focus, what a chunk east and a chunk south move it by].
func _chunk_frame(depth: float) -> Array:
	var n := int(setting("chunk"))
	var ft := focus_tile()
	var c := chunk_of(ft.x, ft.y)
	var a := Vector2(INF, INF)
	var b := Vector2(-INF, -INF)
	for y in [focus.y - depth, focus.y + depth]:
		for corner in [Vector2i(c.x * n, c.y * n), Vector2i((c.x + 1) * n, c.y * n), Vector2i(c.x * n, (c.y + 1) * n), Vector2i((c.x + 1) * n, (c.y + 1) * n)]:
			var p := project(corner.x, corner.y, float(y))
			a = Vector2(minf(a.x, p.x), minf(a.y, p.y))
			b = Vector2(maxf(b.x, p.x), maxf(b.y, p.y))
	return [c, Rect2(a, b - a), _on_screen_way(Vector2(n, 0)), _on_screen_way(Vector2(0, n))]


static func _rect_of(c: Vector2i, f: Array) -> Rect2:
	var o: Vector2i = c - (f[0] as Vector2i)
	var r: Rect2 = f[1]
	return Rect2(r.position + (f[2] as Vector2) * float(o.x) + (f[3] as Vector2) * float(o.y), r.size)


## A way over level ground (tiles) as it goes on the screen (pixels).
func _on_screen_way(v: Vector2) -> Vector2:
	var l := view_basis.inverse() * Vector3(v.x, 0.0, v.y)
	return Vector2(l.x, -l.y) * px_per_unit


## How many tiles the view has to go before a chunk (`r`, its rectangle on the screen) comes on it: on the way it is going (`way`, a tile of it
## on the screen, zero when it stands), or off that way as the crow flies, `ASIDE` for each. 0 on the screen.
func due_in(r: Rect2, way: Vector2) -> float:
	var gap := Vector2(maxf(maxf(r.position.x - area.x, -r.end.x), 0.0), maxf(maxf(r.position.y - area.y, -r.end.y), 0.0)) / px_per_unit
	gap.y /= maxf(absf(view_basis.z.y), 0.1)   # (the ground is seen aslant: its depth is drawn shorter than it is)
	var aside := gap.length() * ASIDE
	var enter := 0.0   # as the view goes on, the rectangle slides back over the screen: when it is on it across and down at once
	var leave := AHEAD
	for axis in 2:
		if absf(way[axis]) < 0.0001:
			if gap[axis] > 0.0:
				return aside
			continue
		var t0 := (r.position[axis] - area[axis]) / way[axis]
		var t1 := r.end[axis] / way[axis]
		enter = maxf(enter, minf(t0, t1))
		leave = minf(leave, maxf(t0, t1))
	return minf(aside, enter) if enter <= leave else aside


func _stream() -> void:
	var at := focus_tile()
	GameChunkStream.follow(d.seed_value, at.x, at.y)   # the land round the focus is worked out ahead on worker threads (nothing in a test)
	_land_check()
	var want := wanted()
	var keep_set := {}
	for c in want:
		keep_set[c] = true
	for c in chunks.keys():
		if not keep_set.has(c):
			_free_chunk(c)
	var ft := focus_tile()
	var mid := chunk_of(ft.x, ft.y)
	var now := Vector2(focus.x, focus.z) + Vector2(org)
	var gone := now - _focus_was if _focus_was.is_finite() and not _jumped else Vector2.ZERO
	_going = _going.lerp(gone.normalized(), 0.2) if not _jumped else Vector2.ZERO
	if _going.length() < 0.05:
		_going = Vector2.ZERO
	_focus_was = now
	if staged and build_budget != 0:
		_stream_staged(want, mid)
		return
	var budget := build_budget
	if budget < 0:
		budget = 0 if builds == 0 or _jumped else int(setting("builds_per_frame"))   # the first view is whole (and the view after a jump), then a few a frame
	var missing: Array = []
	for c in want:
		if not chunks.has(c) or _dirty.has(c) or bool((chunks[c] as Node3D).get_meta("lite", false)):
			missing.append(c)
	missing.sort_custom(func(a: Vector2i, b: Vector2i): return (a - mid).length_squared() < (b - mid).length_squared())   # nearest the middle first
	waiting = 0
	var made := 0
	for c in missing:
		if budget > 0 and made >= budget and not _dirty.has(c):
			waiting += 1
			continue
		chunk_tiles(c, -1)
		_build(c)
		made += 1


## The streaming of the screen's view (`staged`): no chunk the screen shows is ever a hole, and no frame does much more than
## `build_ms` of work beyond that (`screen_ms` while a chunk on the screen still lacks its detail). First every chunk on the screen
## (`screen_chunks` within `first_depth` of the focus) that is not built, or must be built again, is built now: whole when its tiles have been read before (`chunk_tiles`, kept across views), else
## its ground, water, pieces, walls and buildings only (`lite`). Then the screen's chunks and after them the rest, the first to come on the
## screen as the view goes first (`due_in`: by nearness alone, half of what is kept, which the diamond of the screen never shows, went before
## what a gallop was about to reach), the
## tiles of what is left are read row by row until `build_ms` of the frame is spent, and each chunk whose tiles are all read is built
## whole (at most `builds_per_frame` a frame, or `build_budget`). On the move, with nothing due for `FAR_OFF` tiles, a frame gives the
## rest only the least of that.
func _stream_staged(want: Array, mid: Vector2i) -> void:
	var t0 := Time.get_ticks_usec()
	var on_screen := {}
	for c in screen_chunks(float(setting("first_depth"))):
		on_screen[c] = true
	var rest: Array = []
	first_built = 0
	for c in want:
		var built := chunks.has(c)
		if not built or _dirty.has(c):
			if on_screen.has(c):
				if opening_ms > 0.0 and first_built > 0 and Time.get_ticks_usec() - t0 >= int(opening_ms * 1000.0):
					waiting = want.size() - chunks.size()   # (behind the loading screen: the next frame goes on)
					return
				if opening_ms > 0.0:
					chunk_tiles(c, -1)   # (whole at once: nobody sees it bare, so it is not built twice)
				_build(c)
				first_built += 1
				if not bool((chunks[c] as Node3D).get_meta("lite", false)):
					continue
			rest.append(c)
		elif bool((chunks[c] as Node3D).get_meta("lite", false)):
			rest.append(c)
	if rest.is_empty():
		waiting = 0
		return
	var due := {}
	var f := _chunk_frame(float(setting("first_depth")))
	var way := _on_screen_way(_going.normalized())
	for c in rest:
		due[c] = -1.0 if on_screen.has(c) else due_in(_rect_of(c, f), way)
	rest.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		if due[a] != due[b]:
			return due[a] < due[b]
		return (a - mid).length_squared() < (b - mid).length_squared())
	var ms := TileView.left_of(float(setting("build_ms")), spent_ms)
	if _going != Vector2.ZERO and float(due[rest[0]]) > FAR_OFF:
		ms = float(setting("build_ms")) * TileView.LEAST
	elif _going != Vector2.ZERO:
		ms *= clampf(3.0 - 2.0 * float(due[rest[0]]) / SOON, 1.0, 3.0)   # (it is seen within the second or two: more of these frames now, the more the nearer, rather than a whole chunk in one then)
	var bare := rest.filter(func(c: Vector2i) -> bool: return on_screen.has(c)).size()
	if bare > 0 and (_going == Vector2.ZERO or bare > EDGE):
		ms = float(setting("screen_ms"))   # the screen still lacks its trees and decoration: a larger share of these few frames
	var deadline := t0 + int(ms * 1000.0)
	var cap := build_budget if build_budget > 0 else int(setting("builds_per_frame"))
	if cap <= 0:
		cap = 1 << 30   # (0 in the data: no cap but the time)
	var made := 0
	var worked := false
	waiting = 0
	for c in rest:
		if made >= cap or (worked and Time.get_ticks_usec() >= deadline) or (float(due[c]) > SOON * 0.5 and TileView.land_coming(d.seed_value, c)):
			waiting += 1   # (no time left, or a worker is about to bring its land)
			continue
		var had := int(_tiles_begun(c)["rows"]) >= int(setting("chunk"))   # (read to the end before)
		if chunk_tiles(c, deadline) and ((had and not worked) or Time.get_ticks_usec() < deadline):
			_build(c)
			made += 1
		else:
			waiting += 1   # read part of the way, or read and no time left to build it: the rest next frame
		worked = true


func _free_chunk(c: Vector2i) -> void:
	(chunks[c] as Node3D).queue_free()
	chunks.erase(c)
	_dirty.erase(c)
	for id in buildings.keys():
		if buildings[id]["chunk"] == c:
			buildings.erase(id)


## A tile looks different (something built or taken down, damaged or mended, a node gathered): its chunk is built again at the next
## sync, and the chunks of the tiles beside it (a wall's faces depend on its neighbours), and the family's storeys and roofs.
func refresh_cell(x: int, z: int) -> void:
	var own := chunk_of(x, z)
	if chunks.has(own):
		_dirty[own] = true
	for o in SIDES:
		var c := chunk_of(x + o.x, z + o.y)
		if c != own and chunks.has(c) and GameBuild.kind_at(d, x + o.x, GameBuild.SURFACE, z + o.y) != "":
			_dirty[c] = true   # a piece over the chunk's edge: its faces toward this tile may change
	_family_dirty = true


## The places changed since the chunks were built (a far block's places loaded after its ground was drawn): the built chunks they reach
## are built again at this sync.
func _land_check() -> void:
	var paved := GameTraffic.paved_rev(d)
	if paved != _paved_rev:
		_paved_rev = paved
		for c in chunks:
			_dirty[c] = true
	var rev := GameWorldGen.land_rev()
	if _land_rev < 0:
		_land_rev = rev
	if rev == _land_rev:
		return
	var n := int(setting("chunk"))
	var changed := GameWorldGen.land_changes_since(_land_rev)
	for c in chunks:
		for r in changed:
			if Rect2i(c.x * n, c.y * n, n, n).grow(1).intersects(r):   # (a chunk reads the ring of columns round it)
				_dirty[c] = true
				break
	_land_rev = rev


## Lets go of the kept tiles of the chunks the places changed since they were read (see `_tiles_of`).
static func _tiles_land_check() -> void:
	var rev := GameWorldGen.land_rev()
	if rev == _tiles_rev:
		return
	var n := int(setting("chunk"))
	var changed := GameWorldGen.land_changes_since(_tiles_rev)
	for key in _tiles.keys():
		var c: Vector2i = (_tiles[key] as Dictionary)["c"]
		for r in changed:
			if Rect2i(c.x * n, c.y * n, n, n).grow(1).intersects(r):
				_tiles.erase(key)
				break
	_tiles_rev = rev


## Builds every wanted chunk whole at once (a tool or test that wants the view finished; the screen streams it over frames).
func finish() -> void:
	_land_check()
	for c in wanted():
		if not chunks.has(c) or _dirty.has(c) or bool((chunks[c] as Node3D).get_meta("lite", false)):
			chunk_tiles(c, -1)
			_build(c)
	waiting = 0


## Whether every chunk the screen shows is built whole (none missing or `lite`).
func screen_whole() -> bool:
	return screen_share() >= 1.0


## How much of what the screen shows is built, 0 to 1: a chunk without its detail counts for half.
func screen_share() -> float:
	var seen := screen_chunks(float(setting("first_depth")))
	var have := 0.0
	for c in seen:
		if chunks.has(c):
			have += 0.5 if bool((chunks[c] as Node3D).get_meta("lite", false)) else 1.0
	return have / maxf(1.0, float(seen.size()))


## Whether every wanted chunk is built whole (none missing, none `lite`, none waiting to be built again).
func complete() -> bool:
	for c in wanted():
		if not chunks.has(c) or _dirty.has(c) or bool((chunks[c] as Node3D).get_meta("lite", false)):
			return false
	return true


## Builds (or builds again) one chunk: its ground, its water, its nodes, the family's pieces on the ground, the town wall's pieces and
## the town buildings whose corner is in it. A chunk whose tiles are not all read yet (`chunk_tiles`) is built `lite`: without its
## nodes, trees and decoration, which come when it is built again.
func _build(c: Vector2i) -> void:
	if chunks.has(c):
		_free_chunk(c)
	_dirty.erase(c)
	var n := int(setting("chunk"))
	var node := Node3D.new()
	node.name = "Chunk_%d_%d" % [c.x, c.y]
	terrain.add_child(node)
	chunks[c] = node
	builds += 1
	var meshes := chunk_meshes(c, false)
	var mats := {"ground": _mat_ground, "water": _mat_water, "nodes": _mat_nodes, "pieces": _mat_pieces, "walls": _mat_walls, "leaves": _mat_walls,
		"trees": _mat_trees, "decor": _mat_decal, "holes": _mat_plain, "shades": _mat_shade}
	for part in ["ground", "holes", "decor", "shades", "water", "nodes", "trees", "pieces", "walls", "leaves"]:
		var m: ArrayMesh = meshes[part]
		if m == null:
			continue
		var mi := MeshInstance3D.new()
		mi.name = part.capitalize()
		mi.mesh = m
		mi.material_override = mats[part]
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.add_child(mi)
		if part == "leaves":
			mi.visible = _shut and not _by_gate(c)
		if part == "shades":
			mi.extra_cull_margin = 8.0   # (the shader lays them past the corners the mesh is built with)
			mi.visible = _shaded
	for bm in meshes["buildings"]:
		var rec := _place_building(node, bm)
		rec["chunk"] = c
		buildings[str(bm["id"])] = rec
	node.set_meta("tiles", n * n)
	node.set_meta("solids", meshes["solids"])
	node.set_meta("glows", meshes["glows"])
	node.set_meta("lite", bool(meshes["lite"]))
	node.set_meta("sided", int(meshes["faces"]["mouth"]) > 0)   # (built for the quarter the camera is in: `_change_sides`)
	if view_basis != home_basis:
		_face_cards(node)


## A town building's meshes put in the chunk: its walls, its roof (with the chimney, cross, banner and the rest) and what shows when
## the roof is off (the floor with its furniture and stub walls), each a MeshInstance3D of the building's one material, so a
## building is at most three draw calls (and its lit windows a fourth at night). Returns its record for the reveal: {walls, roof, cut,
## glow, rect, base, top, alpha}.
func _place_building(parent: Node3D, bm: Dictionary) -> Dictionary:
	var mat := _building_mat(bm["look"])
	var holder := Node3D.new()
	holder.name = "B_" + str(bm["id"]).replace("/", "_")
	parent.add_child(holder)
	var rec := {"rect": bm["rect"], "base": bm["base"], "top": bm["top"], "alpha": -1.0, "id": bm["id"], "holder": holder, "kind": bm["kind"]}
	for part in ["walls", "roof", "cut", "glow"]:
		var m: ArrayMesh = bm[part]
		if m == null:
			rec[part] = null
			continue
		var mi := MeshInstance3D.new()
		mi.name = part.capitalize()
		mi.mesh = m
		mi.material_override = _mat_glow if part == "glow" else mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		holder.add_child(mi)
		rec[part] = mi
	_reveal_one(rec, _heir_point())
	return rec


# ---------------------------------------------------------------- what the seed says of a chunk's tiles (kept across views)

## Forgets the tiles read and the buildings' meshes made (a test that changes the data).
static func forget_tiles() -> void:
	_tiles = {}
	_bmeshes = {}


## What the seed alone says of a chunk's tiles, read once and kept (`cache_chunks` chunks, the oldest let go first) for every view
## and every switch to 2.5D: the columns of the chunk and the ring round it (`top`, `height`), each tile's kind, water (`wet`: 0 dry,
## 1 water, 2 a ford), water level, surface, ground texture rectangle and the relief's light; and, read `rows` rows at a time
## (`chunk_tiles`), what stands or lies on it: its node's look (`look`; "" none) and, where there is none, its glyph (`glyph`, a
## landmark's, a trail's or the wilds' own: `wild` 1 for the wilds' own, thinned by the preset) and whether a signpost stands there
## (`post`). Nothing of the dynasty's but the seed goes in: what is built, dug or gathered is asked each build.
func _tiles_of(c: Vector2i) -> Dictionary:
	var t := _tiles_begun(c)
	_read_ground(t, -1)
	return t


## `_tiles_of` with only so much read as has been: nothing at first (`ground` rows of the columns, then `rows` of what stands on them).
func _tiles_begun(c: Vector2i) -> Dictionary:
	if not is_same(_tiles_src, data()):
		forget_tiles()
		_tiles_src = data()
	if _tiles_rev != GameWorldGen.land_rev():
		_tiles_land_check()
	var key := "%d|%d|%d" % [d.seed_value, c.x, c.y]
	if _tiles.has(key):
		return _tiles[key]
	var n := int(setting("chunk"))
	var w := n + 2
	if n == GameWorldGen.SURF_SIDE:
		GameChunkStream.fill_now(d.seed_value, c.x, c.y)   # (the land of all its tiles together, unless it is kept: far cheaper than one by one)
	var top := PackedFloat32Array()
	top.resize(w * w)
	var hgt := PackedInt32Array()
	hgt.resize(w * w)
	var kind := PackedStringArray()
	kind.resize(n * n)
	var wet := PackedByteArray()
	wet.resize(n * n)
	var wy := PackedFloat32Array()
	wy.resize(n * n)
	var surf := PackedFloat32Array()
	surf.resize(n * n)
	var lv := PackedFloat32Array()
	lv.resize(n * n)
	var tex := PackedByteArray()
	tex.resize(n * n)
	var uv: Array = []
	uv.resize(n * n)
	var look := PackedStringArray()
	look.resize(n * n)
	var glyph := PackedStringArray()
	glyph.resize(n * n)
	var wild := PackedByteArray()
	wild.resize(n * n)
	var post := PackedByteArray()
	post.resize(n * n)
	var t := {"n": n, "top": top, "height": hgt, "kind": kind, "wet": wet, "wy": wy, "surf": surf, "lv": lv, "tex": tex, "uv": uv, "ground": 0, "rows": 0,
		"look": look, "glyph": glyph, "wild": wild, "post": post, "c": c}
	_tiles[key] = t
	var most := maxi(16, int(setting("cache_chunks")))
	while _tiles.size() > most:
		_tiles.erase(_tiles.keys()[0])
	return t


## Reads the rest of a chunk's columns (the ring round it too), as `column` gives them, a row at a time until the clock passes `deadline`
## (-1: none), at least a row a call: its height, and inside the ring its kind, water, texture and, last, its light. True once all is read.
func _read_ground(t: Dictionary, deadline: int) -> bool:
	var n := int(t["n"])
	var w := n + 2
	var r := int(t["ground"])
	if r >= w:
		return true
	var c: Vector2i = t["c"]
	var tpx := int(setting("decor")["texture_px"])
	var white_g: Rect2 = Art.ground_atlas(tpx)["white"]
	var sea := int(GameWorldGen.setting("sea_level"))
	var unit := float(setting("height_unit"))
	var lift := float(setting("water")["lift"])
	var top: PackedFloat32Array = t["top"]
	var hgt: PackedInt32Array = t["height"]
	var kind: PackedStringArray = t["kind"]
	var wet: PackedByteArray = t["wet"]
	var wy: PackedFloat32Array = t["wy"]
	var surf: PackedFloat32Array = t["surf"]
	var lv: PackedFloat32Array = t["lv"]
	var tex: PackedByteArray = t["tex"]
	var uv: Array = t["uv"]
	var sd := d.seed_value
	while r < w:
		var z := c.y * n + r - 1
		for dx in w:
			var x := c.x * n + dx - 1
			var i := r * w + dx
			var open := GameWorldGen.is_open_sea(x, z)
			var s: Array = ["ocean", sea - 8, "sea", 8] if open else GameWorldGen._surface(sd, x, z)   # [biome, height, body, lake depth]
			var h: int = s[1]
			var y := (float(quantise(h)) - float(sea)) * unit
			top[i] = y
			hgt[i] = GameWorldGen.height_at(sd, x, z) if open else h
			if dx == 0 or r == 0 or dx == w - 1 or r == w - 1:
				continue
			var j := (r - 1) * n + dx - 1
			var body: String = s[2]
			var water := GameWorldGen.is_water(body)
			var ford := body == "ford"
			var level := y
			if water or ford:
				level = maxf((float(maxi(sea, h + int(s[3]))) - float(sea)) * unit, y) + lift   # the sea's level, or a lake's banks, or a river's own bed
			var k := GameRelief.kind(GameRelief.drawn(sd, x, z, {"biome": s[0], "height": h, "water": water, "body": body, "depth": s[3]}))
			kind[j] = k
			wet[j] = 2 if ford else (1 if water else 0)
			wy[j] = level
			surf[j] = maxf(y, level)
			var has := GroundArt.has_kind(k)
			tex[j] = 1 if has else 0
			uv[j] = Art.ground_uv(k, x, z, tpx) if has else white_g
		r += 1
		if r == w:
			for dz in n:
				for dx in n:
					var i := (dz + 1) * w + dx + 1
					var h := hgt[i]
					var step := 0 if h < sea else GameRelief.step_of(h, hgt[i - 1], hgt[i + 1], hgt[i - w], hgt[i + w])   # GameRelief.step_at, from the heights read
					lv[dz * n + dx] = GameRelief.light(step)
		if deadline >= 0 and Time.get_ticks_usec() >= deadline:
			break
	t["ground"] = r
	t["top"] = top
	t["height"] = hgt
	t["kind"] = kind
	t["wet"] = wet
	t["wy"] = wy
	t["surf"] = surf
	t["lv"] = lv
	t["tex"] = tex
	return r >= w


## Reads the rest of a chunk's tiles (its columns first, `_read_ground`, then `_tiles_of`'s `look`, `glyph`, `wild`, `post`), a row at a time until the clock passes
## `deadline` (Time.get_ticks_usec; -1 none), at least one row a call. True once every row is read.
func chunk_tiles(c: Vector2i, deadline: int) -> bool:
	var t := _tiles_begun(c)
	var n := int(t["n"])
	var had := int(t["ground"]) >= n + 2
	if not _read_ground(t, deadline):
		return false
	var r := int(t["rows"])
	if deadline >= 0 and not had and r < n and Time.get_ticks_usec() >= deadline:
		return false   # (the last of the columns took this frame's time)
	if r >= n:
		return true
	var look: PackedStringArray = t["look"]
	var glyph: PackedStringArray = t["glyph"]
	var wild: PackedByteArray = t["wild"]
	var post: PackedByteArray = t["post"]
	var wet: PackedByteArray = t["wet"]
	while r < n:
		for dx in n:
			var x := c.x * n + dx
			var z := c.y * n + r
			var j := r * n + dx
			var tile := GameWorldGen.tile(d, x, z)   # once for the node and the wilds' glyph
			var lk := ""
			if wet[j] == 0:
				var node: Dictionary = tile.get("node", {})
				if not node.is_empty() and not bool(tile.get("water", false)):
					lk = GameWilds.node_look(d.seed_value, tile)
			look[j] = lk
			if lk == "":
				var g := _glyph_here(x, z, wet[j] != 0, tile)
				glyph[j] = str(g[0])
				wild[j] = 1 if bool(g[1]) else 0
				post[j] = 1 if bool(g[2]) else 0
		r += 1
		t["rows"] = r
		if deadline >= 0 and Time.get_ticks_usec() >= deadline:
			break
	t["look"] = look
	t["glyph"] = glyph
	t["wild"] = wild
	t["post"] = post
	return r >= n


## What lies on a tile with no node: [glyph ("" none), whether it is the wilds' own (thinned by the preset), whether a signpost
## stands there]: a landmark's glyph, else a trail's (and the post), else the wilds' tones and decoration.
func _glyph_here(x: int, z: int, wet: bool, tile: Dictionary) -> Array:
	var g := GameWildsSites.glyph_at(d, x, z)
	var p := false
	if g == "" and not wet:
		g = GameRoads.trail_at(d, x, z)
		p = not GameRoads.post_at(d, x, z).is_empty()
	if g == "":
		g = GameWilds.ground_glyph(d.seed_value, GameRelief.drawn(d.seed_value, x, z, tile))
		return [g, g != "", p]
	return [g, false, p]


## The meshes of a chunk: {ground, water, nodes, pieces, walls, leaves} (an ArrayMesh each, or null where there is nothing),
## `buildings` (the meshes of each town building whose corner is in it), `solids` ({Vector2i tile: [Vector3(lo, hi, upper)]}, what a
## click's ray stops at above the ground), `glows`, `lite` (true when its tiles were not all read, so it has no nodes, trees or
## decoration: only with `detail` false) and `faces`, the count of each kind of face (tests): {top, side, water, node, piece, wall,
## leaf, glow, building}.
func chunk_meshes(c: Vector2i, detail := true) -> Dictionary:
	var n := int(setting("chunk"))
	var w := n + 2
	if detail:
		chunk_tiles(c, -1)
	var tl := _tiles_of(c)
	var lite := int(tl["rows"]) < n
	var top_a: PackedFloat32Array = tl["top"]
	var kind_a: PackedStringArray = tl["kind"]
	var wet_a: PackedByteArray = tl["wet"]
	var wy_a: PackedFloat32Array = tl["wy"]
	var surf_a: PackedFloat32Array = tl["surf"]
	var lv_a: PackedFloat32Array = tl["lv"]
	var tex_a: PackedByteArray = tl["tex"]
	var uv_a: Array = tl["uv"]
	var look_a: PackedStringArray = tl["look"]
	var glyph_a: PackedStringArray = tl["glyph"]
	var wild_a: PackedByteArray = tl["wild"]
	var post_a: PackedByteArray = tl["post"]
	var g: Dictionary = setting("ground")
	var side_base := _rgb(g["side_color"])
	var side_mix := float(g["side_mix"])
	var side_shade := float(g["side_shade"])
	var top_jitter := float(g["top_jitter"])
	var wd: Dictionary = setting("water")
	var water_c := _rgb(wd["color"], float(wd["alpha"]))
	var ford_c := _rgb(wd["ford_color"], float(wd["ford_alpha"]))
	var faces := {"top": 0, "side": 0, "water": 0, "node": 0, "piece": 0, "wall": 0, "leaf": 0, "glow": 0, "building": 0}
	var gv := PackedVector3Array()   # the ground's faces, two triangles each, laid straight into the mesh's arrays: by far the most of a chunk
	var gn := PackedVector3Array()
	var gu := PackedVector2Array()
	var gc := PackedColorArray()
	var most := n * n * 30   # (a top and four sides a tile at most)
	gv.resize(most)
	gn.resize(most)
	gu.resize(most)
	gc.resize(most)
	var gi := 0
	gn.fill(Vector3.UP)
	var water := SurfaceTool.new()
	water.begin(Mesh.PRIMITIVE_TRIANGLES)
	var cards := SurfaceTool.new()   # what stands upright: herbs, bones, outcrops, standing decor, signposts
	cards.begin(Mesh.PRIMITIVE_TRIANGLES)
	cards.set_uv2(Vector2.ZERO)   # (each upright picture's corners set their own: `_stand_card`)
	var trees := SurfaceTool.new()
	trees.begin(Mesh.PRIMITIVE_TRIANGLES)
	trees.set_uv2(Vector2.ZERO)
	var flat := SurfaceTool.new()    # what lies on the ground: tones, decoration, trails, landmarks
	flat.begin(Mesh.PRIMITIVE_TRIANGLES)
	var holes := SurfaceTool.new()
	holes.begin(Mesh.PRIMITIVE_TRIANGLES)
	var shades := SurfaceTool.new()
	shades.begin(Mesh.PRIMITIVE_TRIANGLES)
	faces["shade"] = 0
	faces["tree"] = 0
	faces["decor"] = 0
	faces["stand"] = 0
	faces["hole"] = 0
	faces["house"] = 0
	var house: Dictionary = (setting("decor") as Dictionary)["house"]
	var house_glyphs := {}   # the glyphs that are parts of the house's picture: none lies flat, the door's tile raises the whole
	for row in house["rows"]:
		for part in row:
			house_glyphs[str(part)] = true
	var glows: Array = []   # [{pos, y, spec}]: the glyphs that shine at night
	var dd: Dictionary = setting("decor")
	var standing: Dictionary = dd["standing"]
	var lift := float(dd["lift"])
	var tpx := int(dd["texture_px"])
	var textured := bool(dd["ground_texture"])
	var white_g: Rect2 = Art.ground_atlas(tpx)["white"]
	var white_mid := white_g.get_center()
	var hd: Dictionary = setting("holes")
	var density := float(_perf.get("decor", 1.0)) if not _perf.is_empty() else float(perf().get("decor", 1.0))
	var glow_glyphs: Dictionary = GroundArt.light_data()["glow"]["glyphs"]
	var base_of := {}   # kind -> its colour (GroundArt.base_color), read once a chunk
	var dug_any := d.mine.has(GameWorldGen.MINE_SITE)
	glyph_texture()
	var road_lines := GameTraffic.paved_in(d, Rect2i(c.x * n, c.y * n, n, n))   # the roads the house built through here (none for nearly every chunk)
	for dz in n:
		for dx in n:
			var x := c.x * n + dx
			var z := c.y * n + dz
			var lx := x - org.x   # the drawn numbers: world less the render origin (whole tiles, so the corners stay exact)
			var lz := z - org.y
			var j := dz * n + dx
			var i := (dz + 1) * w + dx + 1
			var top := top_a[i]
			var jitter := (float(GroundArt.mix(x, z, 77) % 1000) / 1000.0 - 0.5) * 2.0 * top_jitter
			var kind := kind_a[j]
			if not base_of.has(kind):
				base_of[kind] = GroundArt.base_color(kind)
			var tc: Color = base_of[kind]
			tc = Color(clampf(tc.r * (1.0 + jitter), 0.0, 1.0), clampf(tc.g * (1.0 + jitter), 0.0, 1.0), clampf(tc.b * (1.0 + jitter), 0.0, 1.0))
			var wet := wet_a[j] != 0
			var built := GameBuild.kind_at(d, x, GameBuild.SURFACE, z)
			var dug := dug_any and not wet and built == "" and GameMine.is_dug(d, GameWorldGen.MINE_SITE, x, 0, z)
			var top_uv := white_g
			var top_c := tc
			if textured and tex_a[j] == 1:   # the ground's own variant, shaded by the relief's light step like the tiles from above
				top_uv = uv_a[j]
				var lv := (1.0 + jitter * 0.5) * (1.0 if wet else lv_a[j])
				top_c = Color(clampf(lv, 0.0, 1.0), clampf(lv, 0.0, 1.0), clampf(lv, 0.0, 1.0))
			if dug:   # a shaft dug at the first depth: a pit with earthen sides
				var floor_y := top - float(hd["depth"])
				_quad(holes, Vector3(lx, floor_y, lz), Vector3(lx + 1, floor_y, lz), Vector3(lx + 1, floor_y, lz + 1), Vector3(lx, floor_y, lz + 1), Vector3.UP, _rgb(hd["color"]))
				var hw := _rgb(hd["wall"])
				for s in SIDES:   # the pit's own walls, facing in
					var inward := Vector2i(-s.x, -s.y)
					_side(holes, lx + s.x, lz + s.y, inward, floor_y, top, hw.darkened(0.15 if s.y != 0 else 0.0))
					faces["hole"] += 1
			else:
				# (as `_tquad` winds a face up: corners 0 1 2, 0 2 3 from the north-west one round)
				var u0 := top_uv.position
				var u1 := top_uv.end
				var far_v := Vector3(lx + 1, top, lz + 1)
				var near_v := Vector3(lx, top, lz)
				gv[gi] = near_v
				gv[gi + 1] = Vector3(lx + 1, top, lz)
				gv[gi + 2] = far_v
				gv[gi + 3] = near_v
				gv[gi + 4] = far_v
				gv[gi + 5] = Vector3(lx, top, lz + 1)
				gu[gi] = u0
				gu[gi + 1] = Vector2(u1.x, u0.y)
				gu[gi + 2] = u1
				gu[gi + 3] = u0
				gu[gi + 4] = u1
				gu[gi + 5] = Vector2(u0.x, u1.y)
				for v in 6:
					gc[gi] = top_c
					gi += 1
			faces["top"] += 1
			var sc := tc.lerp(side_base, side_mix) * side_shade
			sc.a = 1.0
			for s in SIDES:
				var low := top_a[i + s.y * w + s.x]
				if low >= top:
					continue
				# (as `_side` lays the side toward `s`: its corners from the top left one, a to b along the top, wound a c b, a e c)
				var ax := lx + (1 if s.x + s.y > 0 else 0)
				var az := lz + (1 if s.y - s.x > 0 else 0)
				var a := Vector3(ax, top, az)
				var e := Vector3(ax - s.y, low, az + s.x)
				gv[gi] = a
				gv[gi + 1] = e
				gv[gi + 2] = Vector3(ax - s.y, top, az + s.x)
				gv[gi + 3] = a
				gv[gi + 4] = Vector3(ax, low, az)
				gv[gi + 5] = e
				var normal := Vector3(s.x, 0, s.y)
				for v in 6:
					gn[gi] = normal
					gu[gi] = white_mid
					gc[gi] = sc
					gi += 1
				faces["side"] += 1
			var surf := surf_a[j]
			if wet:
				var wy := wy_a[j]
				_quad(water, Vector3(lx, wy, lz), Vector3(lx + 1, wy, lz), Vector3(lx + 1, wy, lz + 1), Vector3(lx, wy, lz + 1), Vector3.UP, ford_c if wet_a[j] == 2 else water_c)
				faces["water"] += 1
			if built != "" or dug or lite:
				continue
			var mid := Vector3(float(lx) + 0.5, surf, float(lz) + 0.5)
			var look := look_a[j]
			var glyph := glyph_a[j]
			var thin := wild_a[j] == 1
			var has_post := post_a[j] == 1
			if look != "" and not d.felled.is_empty():   # a felled tree: its stump, then its sapling (dynasty state, so asked here and not cached)
				var st := GameWoods.stage(d, x, z)
				if st != "":
					look = st
			if look != "" and GameCompanions.depleted(d, x, z):   # gathered and not grown back: what lies under it
				var gh := _glyph_here(x, z, wet, GameWorldGen.tile(d, x, z))
				look = ""
				glyph = str(gh[0])
				thin = bool(gh[1])
				has_post = bool(gh[2])
			if look != "":
				faces[_stand_node(cards, trees, look, mid, x, z)] += 1
				var tall := _tall_of(look)
				Shadows.post(shades, mid, tall.x, tall.y)
				faces["shade"] += 1
				continue
			# what lies on the ground (a landmark's glyph, a road's trail, a signpost, the wilds' own tones and decoration)
			if has_post:
				_stand_card(cards, mid, z, float(standing["signpost"]), _glyph_uv("signpost"), Color.WHITE)
				Shadows.post(shades, mid, 0.2, float(standing["signpost"]))
				faces["shade"] += 1
				faces["stand"] += 1
			if not road_lines.is_empty() and (glyph == "" or thin or glyph.begins_with("trail_")):   # (dynasty state, so asked here and not cached)
				var paving := GameTraffic.glyph_at(d, road_lines, x, z)
				if paving != "":
					glyph = paving
					thin = false
			if thin and density < 1.0 and float(GroundArt.mix(x, z, 4242) & 0xffff) / 65536.0 >= density:
				glyph = ""   # a lighter preset draws less of the wilds' decoration
			if glyph == "" or not _glyph_at.has(glyph):
				continue
			if glow_glyphs.has(glyph):
				glows.append({"pos": Vector2(float(x) + 0.5, float(z) + 0.5), "y": surf, "spec": glow_glyphs[glyph]})   # (the world's tiles)
			if house_glyphs.has(glyph):   # a part of a cottage's picture (GameWildsSites draws it over several tiles): the door's tile stands it up whole
				if glyph == str(house["door"]):
					faces["house"] += _house(cards, house, x, z)
					Shadows.post(shades, mid + Vector3(0, 0, -0.5), 1.4, 2.0)
					faces["shade"] += 1
			elif standing.has(glyph):
				_stand_card(cards, mid, z, float(standing[glyph]), _glyph_uv(glyph), Color.WHITE)
				Shadows.post(shades, mid, float(standing[glyph]) * 0.35, float(standing[glyph]))
				faces["shade"] += 1
				faces["stand"] += 1
			else:
				var ly := surf + lift
				_tquad(flat, [Vector3(lx, ly, lz), Vector3(lx + 1, ly, lz), Vector3(lx + 1, ly, lz + 1), Vector3(lx, ly, lz + 1)], _corners(_glyph_uv(glyph)), Vector3.UP, Color.WHITE)
				faces["decor"] += 1
	var rect := Rect2i(c.x * n, c.y * n, n, n)
	var solids := {}
	var pieces := SurfaceTool.new()
	pieces.begin(Mesh.PRIMITIVE_TRIANGLES)
	faces["piece"] = _ground_pieces(pieces, rect, solids)
	var walls := SurfaceTool.new()
	walls.begin(Mesh.PRIMITIVE_TRIANGLES)
	var leaves := SurfaceTool.new()
	leaves.begin(Mesh.PRIMITIVE_TRIANGLES)
	var wf := _town_walls(walls, leaves, rect, solids)
	faces["wall"] = wf.x
	faces["leaf"] = wf.y
	faces["mouth"] = 0 if lite else _mouths(cards, rect, org, surf_a, solids)
	var blds: Array = []
	for b in GameTown.in_rect(rect):
		var bm := building_meshes(b)
		if rect.has_point(Vector2i(int(b["x"]), int(b["z"]))):   # each building drawn once, in the chunk of its corner
			faces["glow"] += int(bm["glows"])
			faces["building"] += 1
			blds.append(bm)
			var br: Rect2i = bm["rect"]
			Shadows.box(shades, Rect2(Vector2(br.position - org), Vector2(br.size)), float(bm["base"]), (float(bm["top"]) - float(bm["base"])) * float(SeasonLook.setting("threed")["building_share"]))
			faces["shade"] += 1
		var r: Rect2i = (bm["rect"] as Rect2i).intersection(rect)   # and solid in every chunk it stands in (a click asks the chunk of the tile)
		for bz in range(r.position.y, r.end.y):
			for bx in range(r.position.x, r.end.x):
				_add_solid(solids, bx, bz, float(bm["base"]) - 0.01, float(bm["top"]), false)
	var ground: ArrayMesh = null
	if faces["top"] > 0:
		ground = ArrayMesh.new()
		if gi > 0:
			gv.resize(gi)
			gn.resize(gi)
			gu.resize(gi)
			gc.resize(gi)
			var arrays: Array = []
			arrays.resize(Mesh.ARRAY_MAX)
			arrays[Mesh.ARRAY_VERTEX] = gv
			arrays[Mesh.ARRAY_NORMAL] = gn
			arrays[Mesh.ARRAY_TEX_UV] = gu
			arrays[Mesh.ARRAY_COLOR] = gc
			ground.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return {"ground": ground, "water": water.commit() if faces["water"] > 0 else null,
		"nodes": cards.commit() if faces["node"] + faces["stand"] + faces["house"] + faces["mouth"] > 0 else null, "trees": trees.commit() if faces["tree"] > 0 else null,
		"decor": flat.commit() if faces["decor"] > 0 else null, "holes": holes.commit() if faces["hole"] > 0 else null, "glows": glows,
		"shades": shades.commit() if faces["shade"] > 0 else null,
		"pieces": pieces.commit() if faces["piece"] > 0 else null,
		"walls": walls.commit() if faces["wall"] > 0 else null, "leaves": leaves.commit() if faces["leaf"] > 0 else null,
		"buildings": blds, "solids": solids, "faces": faces, "lite": lite}


## Every way down in a chunk, drawn from above as glyphs (TileView's things layer) and here as what stands on the ground: a cave mouth
## of GameDelve's (`mouths_near`: the home map's hill caves and the far world's) and each mine the family opened (`GameDelve.mines`: a shaft's head frame, an adit driven into the hillside). Each stands
## on the very tile the game goes down from (`GameDelve.entrance_at`), so it follows the places wherever the seed puts them. Looks from
## `nodes` (`mouth_look`): a mound of rock `block` [width, height] in `color` (a hill cave's mixed `ground_mix` toward its ground's own
## colour) behind the tile, on the side away from the open ground it faces (`mouth_front`), its foot down to the lowest ground under it
## so it never floats, and the way's glyph standing upright on the tile (`tiles` tall); solid to a click, so a click walks to it. The
## home map's dungeons are their entrance pictures (`entrance_props`). Returns the faces made.
func _mouths(st: SurfaceTool, rect: Rect2i, origin: Vector2i, surf_a: PackedFloat32Array, solids: Dictionary) -> int:
	var made := 0
	var toward := camera_side()
	for m in mouths_in(d, rect):
		var nd := mouth_look(str(m["kind"]))
		if nd.is_empty():
			continue
		var t := Vector2i(int(m["x"]), int(m["z"]))
		var surf := surf_a[(t.y - rect.position.y) * rect.size.x + (t.x - rect.position.x)]
		var mid := Vector3(float(t.x - origin.x) + 0.5, surf, float(t.y - origin.y) + 0.5)
		var top := surf + float(nd["tiles"])
		if nd.has("block"):
			var b: Array = nd["block"]
			var half := float(b[0]) * 0.5
			var front := mouth_front(d.seed_value, t.x, t.y, toward)
			var u := Vector2(-front.x, -front.y).normalized()   # away from the open ground, along the ground
			var reach := half * (absf(u.x) + absf(u.y)) * 0.5 + 0.65   # the mound's near edge just behind the mouth's picture
			var c := mid + Vector3(u.x, 0.0, u.y) * reach
			var foot := surf
			for fz in range(floori(c.z - half), floori(c.z + half) + 1):   # the lowest ground under the mound: its foot reaches down to it
				for fx in range(floori(c.x - half), floori(c.x + half) + 1):
					foot = minf(foot, float(column(d.seed_value, fx + origin.x, fz + origin.y)["top"]))
			var rock: Color = _rgb(nd["color"])
			if float(nd.get("ground_mix", 0.0)) > 0.0:
				rock = rock.lerp(GroundArt.base_color(str(column(d.seed_value, t.x, t.y)["kind"])), float(nd["ground_mix"]))
			var hi := surf + float(b[1])
			made += _tbox(st, Vector3(c.x - half, foot - 0.05, c.z - half), Vector3(c.x + half, hi, c.z + half), _glyph_uv(WHITE), rock)
			made += _tbox(st, Vector3(c.x - half * 0.55, hi - 0.05, c.z - half * 0.55), Vector3(c.x + half * 0.5, surf + float(b[1]) * 1.4, c.z + half * 0.45), _glyph_uv(WHITE), rock.lightened(0.12))
			top = maxf(top, surf + float(b[1]) * 1.4)
		_stand_card(st, mid, t.y, float(nd["tiles"]), _glyph_uv(str(nd["glyph"])), Color.WHITE)
		made += 1
		_add_solid(solids, t.x, t.y, surf - 0.01, top, false)
	return made


## The dungeons in 2.5D (the home map's and those of the far world by the heir), as the props the screen stands up (World3DSky.set_props): each entrance's picture
## (DungeonEntranceArt) whose tiles reach into `view`, its foot on the row of its door tile and its middle over the door, the tile Use
## goes in from (`GameDungeonArt.entrance_rect` from the dungeon's own door in GameSpaces, so it follows the dungeon wherever it is).
static func entrance_props(view: Rect2i, tint: Color) -> Array:
	var out: Array = []
	for e in GameDungeonArt.entrances_in(view):
		var er: Rect2i = e["rect"]
		var et: Texture2D = DungeonEntranceArt.texture(str(e["place"]))
		if et != null:
			out.append({"key": "entrance_%s" % e["place"], "kind": "entrance", "tex": et, "x": float(er.position.x) + float(er.size.x) * 0.5, "z": float(er.end.y) - 0.3,
				"h": float(er.size.x) * float(et.get_height()) / maxf(1.0, float(et.get_width())), "deep": float(setting("props")["entrance_deep"]), "blind": true, "tint": tint, "place": str(e["place"])})
	return out


## The ways down whose tile is in a rectangle of the open world: [{x, z, kind (cave: a cave mouth; shaft or adit: a mine
## of the family's)}], read from GameDelve each time (a mine opened is there at the next build).
static func mouths_in(dyn: GameDynasty, rect: Rect2i) -> Array:
	var out: Array = []
	var seen := {}
	for mn in GameDelve.mines(dyn):
		var mt := Vector2i(int(mn["x"]), int(mn["z"]))
		if rect.has_point(mt):
			out.append({"x": mt.x, "z": mt.y, "kind": str(mn["kind"])})
			seen[mt] = true
	var mid := Vector2(rect.position) + Vector2(rect.size) * 0.5
	for m in GameDelve.mouths_near(dyn, int(mid.x), int(mid.y), Vector2(rect.size).length() * 0.5 + 1.0):
		var t := Vector2i(int(m["x"]), int(m["z"]))
		if rect.has_point(t) and not seen.has(t):
			out.append({"x": t.x, "z": t.y, "kind": "cave"})
			seen[t] = true
	return out


## How a way down of `kind` (mouths_in) is drawn: its `nodes` entry with the glyph it stands as, or {}.
static func mouth_look(kind: String) -> Dictionary:
	var key: String = {"cave": "cave_mouth", "adit": "mine_adit", "shaft": "mine_head"}.get(kind, "")
	var nd: Dictionary = (setting("nodes") as Dictionary).get(key, {})
	if nd.is_empty():
		return {}
	var out := nd.duplicate()
	out["glyph"] = key
	return out


## The tile-step toward the camera along the ground, for the quarter drawn (the way a picture standing upright faces): (1, 1) for the isometric diagonal.
func camera_side() -> Vector2i:
	return Vector2i(signi(roundi(side_basis.z.x * 2.0)), signi(roundi(side_basis.z.z * 2.0)))


## The side a way down at (x, z) opens toward: of the steps toward the camera (`toward`, then each of its two halves), the first whose
## tile is dry, outside a dungeon's entrance and no higher than the mouth's own; else the first that is dry; else `toward`. Its mound
## stands on the other side. Pure (the seed and the tile).
static func mouth_front(seed_value: int, x: int, z: int, toward: Vector2i) -> Vector2i:
	var steps: Array = [toward]
	if toward.x != 0 and toward.y != 0:
		steps.append_array([Vector2i(0, toward.y), Vector2i(toward.x, 0)])
	var own := float(column(seed_value, x, z)["top"])
	var dry: Array = []
	for s in steps:
		var col := column(seed_value, x + s.x, z + s.y)
		if bool(col["wet"]) or GameDungeonArt.blocks(x + s.x, z + s.y):
			continue
		if float(col["top"]) <= own + 0.001:
			return s
		dry.append(s)
	return dry[0] if not dry.is_empty() else toward


static func _add_solid(solids: Dictionary, x: int, z: int, lo: float, hi: float, upper: bool) -> void:
	var t := Vector2i(x, z)
	if not solids.has(t):
		solids[t] = []
	(solids[t] as Array).append(Vector3(lo, hi, 1.0 if upper else 0.0))


## A picture standing upright on `mid` across the camera's view (as a billboard turned to the camera, but in the chunk's one mesh):
## `h` tall and as wide as the picture's own shape (`aspect`, width over height), with the texture rectangle `uv`.
## Across the view of the quarter drawn (`side_basis`): for a room, which is built again for each. A chunk's are `_stand_card`.
func _card(st: SurfaceTool, mid: Vector3, h: float, uv: Rect2, color: Color, aspect := 1.0) -> void:
	var right := Vector3(side_basis.x.x, 0.0, side_basis.x.z).normalized()
	var half := right * h * aspect * 0.5
	var v := [mid - half + Vector3.UP * h, mid + half + Vector3.UP * h, mid + half, mid - half]
	var uvs := _corners(uv)
	st.set_color(color)
	st.set_normal(Vector3.UP)   # lit as the ground it stands on is, whichever way the sun falls
	for i in [0, 1, 2, 0, 2, 3]:
		st.set_uv(uvs[i])
		st.add_vertex(v[i])


## A chunk's upright picture on `mid`, on row `z` (the world's): as `_card` at the data's yaw, moved by `_apart`, each corner with what
## TURN_SHADER needs to turn it (UV2; nothing at the data's yaw reads it).
func _stand_card(st: SurfaceTool, mid: Vector3, z: int, h: float, uv: Rect2, color: Color, aspect := 1.0) -> void:
	mid += _apart(z)
	var right := Vector3(home_basis.x.x, 0.0, home_basis.x.z).normalized()
	var reach := h * aspect * 0.5
	var half := right * h * aspect * 0.5
	var along := _apart_by(z)
	var v := [mid - half + Vector3.UP * h, mid + half + Vector3.UP * h, mid + half, mid - half]
	var uvs := _corners(uv)
	st.set_color(color)
	st.set_normal(Vector3.UP)   # lit as the ground it stands on is, whichever way the sun falls
	for i in [0, 1, 2, 0, 2, 3]:
		st.set_uv(uvs[i])
		st.set_uv2(Vector2(reach if i == 1 or i == 2 else -reach, along))
		st.add_vertex(v[i])
	st.set_uv2(Vector2.ZERO)   # (what else goes in the mesh stands as it is)


## How far an upright picture on row `z` (the world's) is moved toward the camera, along its line of sight, so it shows at the same pixels: every
## tile of a diagonal across the view (x + z alike) stands in one plane, and two pictures in one plane that overlap (trees are over three tiles
## wide) are drawn in whatever order their chunks were built, so a chunk built again swapped a tree at its edge with its neighbour's. A step a row
## puts the southern one in front, as in one chunk's mesh; the steps start over every 2 * CARD_HALF rows and stay far under the space between two diagonals.
func _apart(z: int) -> Vector3:
	return home_basis.z * CARD_STEP * float(posmod(z, 2 * CARD_HALF) - CARD_HALF)


static func _apart_by(z: int) -> float:
	return CARD_STEP * float(posmod(z, 2 * CARD_HALF) - CARD_HALF)


## A cottage of the wilds (a farm's, a hermit's), standing on its door tile (x, z): its picture (`decor.house.rows`, the glyphs the view
## from above lays over the tiles north of the door) upright on the door's side, the lowest `walls` rows its walls and those above its
## gable, with the side walls and the roof's two slopes behind it `depth` tiles deep. Returns the faces made. Looks only: the tiles
## are walked on as before.
func _house(st: SurfaceTool, spec: Dictionary, x: int, z: int) -> int:
	var rows: Array = spec["rows"]
	var h := float(spec["row_tiles"])
	var walls := int(spec["walls"])
	var door_at: int = (rows.back() as Array).find(spec["door"])
	var wide: int = (rows.back() as Array).size()
	var x0 := float(x - door_at - org.x)
	var x1 := x0 + float(wide)
	var front := float(z - org.y) + float(spec["front"])
	var back := front - float(spec["depth"])
	var base := stand_y(float(x) + 0.5, float(z) + 0.5)
	for i in wide:   # never floating where the ground falls away under an end of the front
		base = minf(base, stand_y(float(x - door_at + i) + 0.5, float(z) + 0.5))
	var made := 0
	for j in rows.size():
		var lo := base + h * float(rows.size() - 1 - j)
		for i in wide:
			var at := x0 + float(i)
			_tquad(st, [Vector3(at, lo + h, front), Vector3(at + 1.0, lo + h, front), Vector3(at + 1.0, lo, front), Vector3(at, lo, front)], _corners(_glyph_uv(str(rows[j][i]))), Vector3(0, 0, 1), Color.WHITE)
			made += 1
	var eave := base + h * float(walls)
	var ridge := base + h * float(rows.size())
	var side := _corners(_glyph_uv(str(spec["side"])))
	var roof := _corners(_glyph_uv(str(spec["roof"])))
	var shade := Color(0.82, 0.82, 0.82)
	for e in [[x0, -1.0, x0 + 1.0], [x1, 1.0, x1 - 1.0]]:   # [the wall's line, the way it faces, where its slope meets the flat of the ridge]
		var wx: float = e[0]
		_tquad(st, [Vector3(wx, eave, back), Vector3(wx, eave, front), Vector3(wx, base, front), Vector3(wx, base, back)], side, Vector3(float(e[1]), 0, 0), shade)
		_tquad(st, [Vector3(float(e[2]), ridge, back), Vector3(float(e[2]), ridge, front), Vector3(wx, eave, front), Vector3(wx, eave, back)], roof, Vector3(float(e[1]), 1, 0).normalized(), shade)
		made += 2
	_tquad(st, [Vector3(x0 + 1.0, ridge, back), Vector3(x1 - 1.0, ridge, back), Vector3(x1 - 1.0, ridge, front), Vector3(x0 + 1.0, ridge, front)], roof, Vector3.UP, Color.WHITE)
	# the back, seen when the view is turned: boards under the gable (a hair inside the roof's edge, so it never shows past it from the front)
	var bz := back + 0.03
	var tall := ridge - 0.03
	for i in wide:
		var at := x0 + float(i)
		for j in walls:
			_tquad(st, [Vector3(at + 1.0, base + h * float(j + 1), bz), Vector3(at, base + h * float(j + 1), bz), Vector3(at, base + h * float(j), bz), Vector3(at + 1.0, base + h * float(j), bz)], side, Vector3(0, 0, -1), Color.WHITE)
	_tquad(st, [Vector3(x1 - 1.0, tall, bz), Vector3(x0 + 1.0, tall, bz), Vector3(x0 + 0.03, eave, bz), Vector3(x1 - 0.03, eave, bz)], side, Vector3(0, 0, -1), Color(0.92, 0.92, 0.92))
	return made + 1


## A node on its tile: a tree of its look (Art.tree_atlas, a little larger or smaller by a hash of the tile), an outcrop a low block of
## its glyph, a herb patch or bone pile a small upright glyph, any other look its glyph as an upright card. Returns the face kind made.
func _stand_node(cards: SurfaceTool, trees: SurfaceTool, look: String, mid: Vector3, x: int, z: int) -> String:
	var td: Dictionary = setting("trees")
	var ta := Art.tree_atlas(td)
	if (ta["uv"] as Dictionary).has(look):
		var sz: Vector2 = ta["size"][look]
		var k := 1.0 + (float(GroundArt.mix(x, z, 31) & 0xffff) / 65536.0 - 0.5) * 2.0 * float(td["jitter"])
		var shade := 0.9 + 0.1 * float(GroundArt.mix(x, z, 37) & 0xff) / 255.0
		_stand_card(trees, mid + Vector3(0, -0.05, 0), z, sz.y * k, ta["uv"][look], Color(shade, shade, shade), sz.x / sz.y)
		return "tree"
	var nd: Dictionary = setting("nodes").get(look, {})
	if nd.has("block"):   # an outcrop: a low lump of its rock
		var b: Array = nd["block"]
		var half := float(b[0]) * 0.5
		_tbox(cards, mid + Vector3(-half, 0, -half), mid + Vector3(half, float(b[1]), half), _glyph_uv(look), Color.WHITE)
		_tbox(cards, mid + Vector3(-half * 0.4, float(b[1]) - 0.05, -half * 0.6), mid + Vector3(half * 0.6, float(b[1]) * 1.45, half * 0.3), _glyph_uv(look), Color(0.9, 0.9, 0.9))
		return "node"
	var h := float(nd.get("tiles", setting("placeholders")["node_tiles"]))
	_stand_card(cards, mid, z, h, _glyph_uv(look), Color.WHITE)
	return "node"


## Half the width and the height (tiles) a node's shadow is drawn for.
func _tall_of(look: String) -> Vector2:
	var looks: Dictionary = setting("trees")["looks"]
	if looks.has(look):
		return Vector2(float(looks[look]["w"]) * (0.2 if str(looks[look]["shape"]) == "bare" else 0.36), float(looks[look]["h"]) * 0.7)
	var nd: Dictionary = setting("nodes").get(look, {})
	if nd.has("block"):
		return Vector2(float(nd["block"][0]) * 0.55, float(nd["block"][1]))
	var h := float(nd.get("tiles", setting("placeholders")["node_tiles"]))
	return Vector2(h * 0.35, h * 0.8)


## The glyph a node is drawn with on a tile, "" for none: as the tile view's things layer (a node not gathered and nothing built).
func _node_look(x: int, z: int) -> String:
	if GameBuild.kind_at(d, x, GameBuild.SURFACE, z) != "":
		return ""
	var tile := GameWorldGen.tile(d, x, z)
	var node: Dictionary = tile.get("node", {})
	if node.is_empty() or bool(tile.get("water", false)) or GameCompanions.depleted(d, x, z):
		return ""
	return GameWilds.node_look(d.seed_value, tile)


# ---------------------------------------------------------------- faces

## A quad a, b, c, e facing `normal`: wound the way Godot takes for a front face (clockwise seen from in front), whichever way the corners
## were given, so the light falls on the side that faces it.
static func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, e: Vector3, normal: Vector3, color: Color) -> void:
	st.set_color(color)
	st.set_normal(normal)
	var order := [a, b, c, a, c, e] if (b - a).cross(c - a).dot(normal) < 0.0 else [a, c, b, a, e, c]
	for v in order:
		st.add_vertex(v)


## A textured quad: corners `v` (four, round the edge) with their texture points `uv`, facing `normal`, wound as `_quad` winds.
static func _tquad(st: SurfaceTool, v: Array, uv: Array, normal: Vector3, color: Color) -> void:
	st.set_color(color)
	st.set_normal(normal)
	var order := [0, 1, 2, 0, 2, 3] if (v[1] - v[0]).cross(v[2] - v[0]).dot(normal) < 0.0 else [0, 2, 1, 0, 3, 2]
	for i in order:
		st.set_uv(uv[i])
		st.add_vertex(v[i])


## A textured triangle facing `normal`.
static func _ttri(st: SurfaceTool, v: Array, uv: Array, normal: Vector3, color: Color) -> void:
	st.set_color(color)
	st.set_normal(normal)
	var order := [0, 1, 2] if (v[1] - v[0]).cross(v[2] - v[0]).dot(normal) < 0.0 else [0, 2, 1]
	for i in order:
		st.set_uv(uv[i])
		st.add_vertex(v[i])


## The corners of a rectangle of texture (normalised): top left, top right, bottom right, bottom left.
static func _corners(r: Rect2) -> Array:
	return [r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]


## A wall face standing on the line from (x0, z0) to (x1, z1), facing `s` (a side: N, E, S or W), from `lo` up to `hi`, with the texture
## rectangle `r` laid on it as seen from outside (its left edge on the left as one looks at the face).
static func _vface(st: SurfaceTool, s: Vector2i, x0: float, z0: float, x1: float, z1: float, lo: float, hi: float, r: Rect2, color: Color) -> void:
	var rgt := Vector2(s.y, -s.x)   # the right hand of one facing the wall from outside
	var p := Vector2(x0, z0)
	var q := Vector2(x1, z1)
	if p.dot(rgt) > q.dot(rgt):
		var t := p
		p = q
		q = t
	_tquad(st, [Vector3(p.x, hi, p.y), Vector3(q.x, hi, q.y), Vector3(q.x, lo, q.y), Vector3(p.x, lo, p.y)], _corners(r), Vector3(s.x, 0, s.y), color)


## The side of a box from `lo` to `hi` (corners) that faces `s`, from `y0` up to `y1`, with the texture rectangle `r`.
static func _box_side(st: SurfaceTool, lo: Vector3, hi: Vector3, s: Vector2i, y0: float, y1: float, r: Rect2, color: Color) -> void:
	match s:
		Vector2i(0, -1):
			_vface(st, s, lo.x, lo.z, hi.x, lo.z, y0, y1, r, color)
		Vector2i(1, 0):
			_vface(st, s, hi.x, lo.z, hi.x, hi.z, y0, y1, r, color)
		Vector2i(0, 1):
			_vface(st, s, lo.x, hi.z, hi.x, hi.z, y0, y1, r, color)
		_:
			_vface(st, s, lo.x, lo.z, lo.x, hi.z, y0, y1, r, color)


## The top of a box with the texture rectangle `r` (its top edge to the north).
static func _box_top(st: SurfaceTool, lo: Vector3, hi: Vector3, r: Rect2, color: Color) -> void:
	_tquad(st, [Vector3(lo.x, hi.y, lo.z), Vector3(hi.x, hi.y, lo.z), Vector3(hi.x, hi.y, hi.z), Vector3(lo.x, hi.y, hi.z)], _corners(r), Vector3.UP, color)


## A box from `lo` to `hi` with one texture rectangle on its top and every side (no bottom). Returns the faces made.
static func _tbox(st: SurfaceTool, lo: Vector3, hi: Vector3, r: Rect2, color: Color) -> int:
	_box_top(st, lo, hi, r, color)
	for s in SIDES:
		_box_side(st, lo, hi, s, lo.y, hi.y, r, color)
	return 5


## The side of column (x, z) toward `s` from `low` up to `top` (with `uv`, every corner on that texture point: a textured mesh's
## flat colour).
static func _side(st: SurfaceTool, x: int, z: int, s: Vector2i, low: float, top: float, color: Color, uv := Rect2()) -> void:
	var x0 := float(x)
	var z0 := float(z)
	var normal := Vector3(s.x, 0, s.y)
	if uv.size != Vector2.ZERO:
		st.set_uv(uv.get_center())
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


# ---------------------------------------------------------------- town buildings

## The look of a town building, made once for its kind, style, size and door and kept: one texture holding the front wall cut from
## BuildingArt's picture (the rows of its wall, so its door, windows, sign, awning and lantern), a plain wall of boards in its colours,
## its roof (shingles, or as its land builds, LandHouseArt), its inside (BuildingArt.inside) and a white square for the parts coloured by their vertices. Returns
## {tex, key, front, plain, roof, inside, white (normalised rectangles; inside null for the board), px (pixel rectangles), lay
## (BuildingArt.layout), w, h, board}.
static func building_look(b: Dictionary) -> Dictionary:
	var kind := str(b["kind"])
	var w := int(b["w"])
	var h := int(b["h"])
	var ds := GameVillagers.door_scale(b)
	var land := LandHouseArt.of(b)
	var key := "%s:%d:%dx%d:%.2f:%s" % [kind, int(b["style"]) if bool(BuildingArt.data()["kinds"].get(kind, {}).get("styled", false)) else 0, w, h, ds, land]
	if _looks.has(key):
		return _looks[key]
	var T := BuildingArt.TILE
	var cw := w * T
	var ch := h * T
	var art: Image = BuildingArt.image(kind, int(b["style"]), w, h, ds, land)
	var lay := BuildingArt.layout(kind, int(b["style"]), w, h, ds, land)
	var board := str(BuildingArt.data()["kinds"].get(kind, {}).get("shape", "")) != ""   # (or a building still going up)
	var front := Rect2i(0, 0, cw, ch) if board else Rect2i(3, int(lay["roof_end"]), cw - 6, ch - 2 - int(lay["roof_end"]))
	var big := maxi(w, h)
	var plain := Image.create_empty(big * T, maxi(front.size.y, 8), false, Image.FORMAT_RGBA8)
	var wl: Color = lay["wall"][0]
	var wdk: Color = lay["wall"][1]
	var rl: Color = lay["roof"][0]
	var rdk: Color = lay["roof"][1]
	var of_land := not board and not LandHouseArt.def(land).is_empty()
	if of_land:
		LandHouseArt.paint_wall(plain, Rect2i(0, 2, plain.get_width(), plain.get_height() - 2), land, lay["wall"])   # (from the rows the front's picture has it)
	else:
		plain.fill(wl)
		for x in range(0, plain.get_width(), 6):
			plain.fill_rect(Rect2i(x, 0, 1, plain.get_height()), wdk)   # boards
		plain.fill_rect(Rect2i(0, plain.get_height() - 2, plain.get_width(), 2), wdk)
	plain.fill_rect(Rect2i(0, 0, plain.get_width(), 3), rdk)   # the eave's shadow
	var roof := Image.create_empty((big + 2) * T, ceili((float(big) * 0.5 + 1.0) * 1.6 * maxf(LandHouseArt.pitch(land), 1.0) * T), false, Image.FORMAT_RGBA8)
	if of_land:
		roof = LandHouseArt.roof_image(roof.get_width(), roof.get_height(), land, lay["roof"])
	else:
		roof.fill(rl)
		for y in range(2, roof.get_height(), 3):
			roof.fill_rect(Rect2i(0, y, roof.get_width(), 1), rdk)   # rows of shingles
			for x in range(((y / 3) % 2) * 2, roof.get_width(), 4):
				roof.fill_rect(Rect2i(x, y - 2, 1, 2), rdk)
	var inside: Image = null
	if not board:
		inside = BuildingArt.inside_image(kind, w, h)
	var aw := maxi(maxi(front.size.x, plain.get_width()), maxi(roof.get_width(), cw))
	var ah := front.size.y + plain.get_height() + roof.get_height() + (ch if inside != null else 0) + 4
	var atlas := Image.create_empty(aw, ah, false, Image.FORMAT_RGBA8)
	var y0 := 0
	atlas.blit_rect(art, front, Vector2i(0, y0))
	var pf := Rect2i(0, y0, front.size.x, front.size.y)
	y0 += front.size.y
	atlas.blit_rect(plain, Rect2i(Vector2i.ZERO, plain.get_size()), Vector2i(0, y0))
	var pp := Rect2i(0, y0, plain.get_width(), plain.get_height())
	y0 += plain.get_height()
	atlas.blit_rect(roof, Rect2i(Vector2i.ZERO, roof.get_size()), Vector2i(0, y0))
	var pr := Rect2i(0, y0, roof.get_width(), roof.get_height())
	y0 += roof.get_height()
	var pi := Rect2i()
	if inside != null:
		atlas.blit_rect(inside, Rect2i(Vector2i.ZERO, inside.get_size()), Vector2i(0, y0))
		pi = Rect2i(0, y0, cw, ch)
		y0 += ch
	atlas.fill_rect(Rect2i(0, y0, 4, 4), Color.WHITE)
	var size := Vector2(aw, ah)
	var norm := func(r: Rect2i) -> Rect2: return Rect2(Vector2(r.position) / size, Vector2(r.size) / size)
	var out := {"tex": ImageTexture.create_from_image(atlas), "key": key, "front": norm.call(pf), "plain": norm.call(pp), "roof": norm.call(pr),
		"inside": norm.call(pi) if inside != null else null, "white": Rect2((Vector2(1, y0 + 1) + Vector2(0.5, 0.5)) / size, Vector2(1, 1) / size),
		"px": {"front": pf, "plain": pp, "roof": pr, "crop": front, "atlas": size}, "lay": lay, "w": w, "h": h, "board": board, "art_h": ch, "land": land if of_land else ""}
	_looks[key] = out
	return out


## The material of a look, one for each look in this view (the light's dimming upstairs is set on it).
func _building_mat(look: Dictionary) -> StandardMaterial3D:
	var key := str(look["key"])
	if not _bmats.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_texture = look["tex"]
		m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
		m.vertex_color_use_as_albedo = true
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		m.alpha_scissor_threshold = 0.5
		m.roughness = 1.0
		m.metallic_specular = 0.0
		m.albedo_color = Color(_shade, _shade, _shade)
		if bool(look["board"]):
			m.cull_mode = BaseMaterial3D.CULL_DISABLED
		_bmats[key] = m
	return _bmats[key]


## How tall a building's walls stand (tiles): the rows of its picture's wall at 16 pixels a tile, times `wall_scale`, or its kind's
## `wall_tiles`.
static func wall_height(look: Dictionary, kind: String) -> float:
	var bd: Dictionary = setting("buildings")
	var over: Dictionary = bd.get("wall_tiles", {})
	if over.has(kind):
		return float(over[kind])
	var crop: Rect2i = look["px"]["crop"]
	return float(crop.size.y) / float(BuildingArt.TILE) * float(bd["wall_scale"]) * LandHouseArt.tall(str(look["land"]))


## The meshes of one town building (world coordinates): {id, rect, base, top (the walls' top), ridge, look, walls, roof, cut, glow
## (ArrayMesh or null), glows (how many lit windows and doors it has)}. The front (the south side, where the door is) is the picture's
## wall; the other sides plain boards; the roof pitched along the building or hipped; the cut is the inside's floor and stub walls.
func building_meshes(b: Dictionary) -> Dictionary:
	var look := building_look(b)
	var key := "%d|%s|%s|%d|%d|%d|%d|%s" % [d.seed_value, str(b["id"]), str(look["key"]), int(b["x"]), int(b["z"]), org.x, org.y, "d" if bool(b.get("dark", false)) else ""]   # (drawn where it stands, at the origin it was made for)
	if not _bmeshes.has(key):
		_bmeshes[key] = _building_meshes(b, look)   # (a pure function of the seed and the building: made once, shared by every view)
	return _bmeshes[key]


func _building_meshes(b: Dictionary, look: Dictionary) -> Dictionary:
	var bd: Dictionary = setting("buildings")
	var kind := str(b["kind"])
	var x0 := float(int(b["x"]) - org.x)   # drawn relative to the render origin
	var z0 := float(int(b["z"]) - org.y)
	var w := int(b["w"])
	var h := int(b["h"])
	var x1 := x0 + float(w)
	var z1 := z0 + float(h)
	var base := float(column(d.seed_value, int(b["x"]) + w / 2, int(b["z"]) + h - 1)["top"])
	var foot := base
	var sill := base   # the ground before the door
	if bool(b.get("own", false)):   # (in a settlement of the family's the ground is left as it lies: level with its highest tile, on a footing down to the lowest)
		sill = float(column(d.seed_value, (b["door"] as Vector2i).x, (b["door"] as Vector2i).y)["top"])
		base = maxf(base, sill)
		for bz in h:
			for bx in w:
				var ct := float(column(d.seed_value, int(b["x"]) + bx, int(b["z"]) + bz)["top"])
				base = maxf(base, ct)
				foot = minf(foot, ct)
	var wall_h := wall_height(look, kind)
	var top := base + wall_h
	var out := {"id": str(b["id"]), "kind": kind, "rect": Rect2i(int(b["x"]), int(b["z"]), w, h), "base": base, "top": top, "ridge": top, "look": look,
		"walls": null, "roof": null, "cut": null, "glow": null, "glows": 0}
	var white: Rect2 = look["white"]
	if bool(look["board"]):   # the notice board: its picture standing upright across the middle of its tiles
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var zc := z0 + float(h) * 0.5
		if str(BuildingArt.data()["kinds"][kind]["shape"]) != "board":   # one still going up: its frame seen from every side, the ground between
			_footing(st, white, x0, z0, x1, z1, minf(foot, sill), base)
			for f in [[Vector2i(0, 1), x0, z1, x1, z1, 1.0], [Vector2i(0, -1), x0, z0, x1, z0, 0.75], [Vector2i(1, 0), x1, z0, x1, z1, 0.88], [Vector2i(-1, 0), x0, z0, x0, z1, 0.88]]:
				_vface(st, f[0], f[1], f[2], f[3], f[4], base, top, look["front"], Color(f[5], f[5], f[5]))
			out["walls"] = st.commit()
			return out
		_vface(st, Vector2i(0, 1), x0, zc, x1, zc, base, base + wall_h, look["front"], Color.WHITE)
		_vface(st, Vector2i(0, -1), x0, zc - 0.02, x1, zc - 0.02, base, base + wall_h, look["front"], Color(0.8, 0.8, 0.8))
		out["walls"] = st.commit()
		return out
	# the walls: the picture's front to the south, plain boards round the rest
	var walls := SurfaceTool.new()
	walls.begin(Mesh.PRIMITIVE_TRIANGLES)
	var plain: Rect2 = look["plain"]
	var pw := plain.size.x / float(maxi(w, h))   # one tile of the plain wall
	_footing(walls, white, x0, z0, x1, z1, minf(foot, sill), base)
	_steps(walls, white, x0 + float((w - 1) / 2), z1, sill, base)
	_vface(walls, Vector2i(0, 1), x0, z1, x1, z1, base, top, look["front"], Color.WHITE)
	_vface(walls, Vector2i(0, -1), x0, z0, x1, z0, base, top, Rect2(plain.position, Vector2(pw * w, plain.size.y)), Color.WHITE)
	_vface(walls, Vector2i(1, 0), x1, z0, x1, z1, base, top, Rect2(plain.position, Vector2(pw * h, plain.size.y)), Color.WHITE)
	_vface(walls, Vector2i(-1, 0), x0, z0, x0, z1, base, top, Rect2(plain.position, Vector2(pw * h, plain.size.y)), Color.WHITE)
	_side_windows(walls, look, x0, z0, x1, z1, base, wall_h)
	# the roof
	var roof := SurfaceTool.new()
	roof.begin(Mesh.PRIMITIVE_TRIANGLES)
	var ridge := _roof(roof, look, kind, x0, z0, x1, z1, top)
	out["ridge"] = ridge
	_features(roof, walls, look, kind, x0, z0, x1, z1, base, top, ridge)
	out["walls"] = walls.commit()
	out["roof"] = roof.commit()
	# what shows with the roof off: the inside on the floor and stub walls round it
	var cut := SurfaceTool.new()
	cut.begin(Mesh.PRIMITIVE_TRIANGLES)
	var fy := base + float(bd["floor_lift"])
	_footing(cut, white, x0, z0, x1, z1, minf(foot, sill), base)
	_steps(cut, white, x0 + float((w - 1) / 2), z1, sill, base)
	_tquad(cut, [Vector3(x0, fy, z0), Vector3(x1, fy, z0), Vector3(x1, fy, z1), Vector3(x0, fy, z1)], _corners(look["inside"]), Vector3.UP, Color.WHITE)
	var stub := minf(float(bd["cut_tiles"]), wall_h)
	var e := 0.03
	var sr := Rect2(Vector2(plain.position.x, plain.end.y - plain.size.y * stub / wall_h), Vector2(0.0, plain.size.y * stub / wall_h))
	_vface(cut, Vector2i(0, 1), x0 + e, z1 - e, x1 - e, z1 - e, base, base + stub, Rect2(sr.position, Vector2(pw * w, sr.size.y)), Color.WHITE)
	_vface(cut, Vector2i(0, -1), x0 + e, z0 + e, x1 - e, z0 + e, base, base + stub, Rect2(sr.position, Vector2(pw * w, sr.size.y)), Color.WHITE)
	_vface(cut, Vector2i(1, 0), x1 - e, z0 + e, x1 - e, z1 - e, base, base + stub, Rect2(sr.position, Vector2(pw * h, sr.size.y)), Color.WHITE)
	_vface(cut, Vector2i(-1, 0), x0 + e, z0 + e, x0 + e, z1 - e, base, base + stub, Rect2(sr.position, Vector2(pw * h, sr.size.y)), Color.WHITE)
	out["cut"] = cut.commit()
	# lit windows (and a forge's glowing door) at night, on the front
	var glow := SurfaceTool.new()
	glow.begin(Mesh.PRIMITIVE_TRIANGLES)
	var gd: Dictionary = setting("glow")
	var lay: Dictionary = look["lay"]
	var rects: Array = []
	for wr in lay["windows"] if not bool(b.get("dark", false)) else []:   # (dark: nobody lives in it yet)
		rects.append([wr, _rgb(gd["window"])])
	if (BuildingArt.data()["kinds"].get(kind, {}).get("features", []) as Array).has("glow"):
		rects.append([Rect2i(int(lay["dcx"]) - int(lay["dw"]) / 2, int(lay["dy"]), int(lay["dw"]), int(lay["dh"])), _rgb(gd["door"])])
	for pair in rects:
		var r: Rect2i = pair[0]
		var xa := _front_x(look, x0, r.position.x)
		var xb := _front_x(look, x0, r.end.x)
		var ya := _front_y(look, base, wall_h, r.end.y)
		var yb := _front_y(look, base, wall_h, r.position.y)
		_quad(glow, Vector3(xa, yb, z1 + 0.02), Vector3(xb, yb, z1 + 0.02), Vector3(xb, ya, z1 + 0.02), Vector3(xa, ya, z1 + 0.02), Vector3.BACK, pair[1])
		out["glows"] += 1
	if int(out["glows"]) > 0:
		if not bool(b.get("dark", false)):
			_side_windows(glow, look, x0, z0, x1, z1, base, wall_h, _rgb(gd["window"]))
		out["glow"] = glow.commit()
	return out


## The windows of the three walls without the door: the front's own
## windows, their pictures laid a hair out from the boards, on the east and the west as many as fit their length. With `light` they are the lit ones,
## flat in that colour, a hair further out.
static func _side_windows(st: SurfaceTool, look: Dictionary, x0: float, z0: float, x1: float, z1: float, base: float, wall_h: float, light := Color.TRANSPARENT) -> void:
	var px: Dictionary = look["px"]
	var crop: Rect2i = px["crop"]
	var asz: Vector2 = px["atlas"]
	var fr: Rect2i = px["front"]
	var lit := light.a > 0.0
	var out := 0.03 if lit else 0.004   # (the walls keep the size of the building: test_game_world3d_build)
	var windows: Array = look["lay"]["windows"]
	if windows.is_empty():
		return
	# the picture of one window for all: the lowest of the column farthest from the door, where no sign or awning hangs before it
	var clean: Rect2i = windows[0]
	var dcx := int(look["lay"]["dcx"])
	for wr in windows:
		var far := absi((wr as Rect2i).get_center().x - dcx) - absi(clean.get_center().x - dcx)
		if far > 1 or ((wr as Rect2i).position.x == clean.position.x and (wr as Rect2i).position.y > clean.position.y):
			clean = wr
	var pic := clean.grow(1).intersection(crop)   # (its frame with it)
	var uv := Rect2(Vector2(fr.position + pic.position - crop.position) / asz, Vector2(pic.size) / asz)
	# the west wall is as long as the building is deep: the columns that fit, in its middle
	var depth := z1 - z0
	var last := 0.0
	var first := INF
	for wr in windows:
		var b := _front_x(look, x0, (wr as Rect2i).end.x) - x0
		if b < depth - 0.2:
			last = maxf(last, b)
			first = minf(first, _front_x(look, x0, (wr as Rect2i).position.x) - x0)
	var shift := (depth - last - first) * 0.5 if last > 0.0 else 0.0
	for wr in windows:
		var r: Rect2i = (wr as Rect2i) if lit else Rect2i((wr as Rect2i).position + pic.position - clean.position, pic.size)
		var ya := _front_y(look, base, wall_h, r.end.y)
		var yb := _front_y(look, base, wall_h, r.position.y)
		var xa := _front_x(look, x0, r.position.x)
		var xb := _front_x(look, x0, r.end.x)
		var inward := ((x0 + x1) * 0.5 - (xa + xb) * 0.5) * 0.1   # (a little nearer the middle than on the front, whose outer columns touch the corners)
		xa += inward
		xb += inward
		var faces: Array = [[Vector2i(0, -1), x0 + x1 - xb, z0 - out, x0 + x1 - xa, z0 - out]]   # (as one sees them walking round: the other way about)
		if _front_x(look, x0, (wr as Rect2i).end.x) - x0 <= last:
			faces.append([Vector2i(-1, 0), x0 - out, z0 + xa - inward - x0 + shift, x0 - out, z0 + xb - inward - x0 + shift])
			faces.append([Vector2i(1, 0), x1 + out, z1 - (xa - inward - x0 + shift), x1 + out, z1 - (xb - inward - x0 + shift)])
		for f in faces:
			if lit:
				var p := Vector3(f[1], 0, f[2])
				var q := Vector3(f[3], 0, f[4])
				_quad(st, p + Vector3.UP * yb, q + Vector3.UP * yb, q + Vector3.UP * ya, p + Vector3.UP * ya, Vector3(f[0].x, 0, f[0].y), light)
			else:
				_vface(st, f[0], f[1], f[2], f[3], f[4], ya, yb, uv, Color.WHITE)


const FOOTING_OUT := 0.02   # tiles the footing stands out from the walls: the bank beside a building lies in the walls' own plane, and would show through it

## The stones under a building from its lowest ground up to its floor (nothing where the ground is level).
static func _footing(st: SurfaceTool, white: Rect2, x0: float, z0: float, x1: float, z1: float, lo: float, hi: float) -> void:
	if hi - lo < 0.01:
		return
	var c := _rgb(setting("buildings")["footing"])
	x0 -= FOOTING_OUT
	z0 -= FOOTING_OUT
	x1 += FOOTING_OUT
	z1 += FOOTING_OUT
	_vface(st, Vector2i(0, 1), x0, z1, x1, z1, lo, hi, white, c)
	_vface(st, Vector2i(0, -1), x0, z0, x1, z0, lo, hi, white, c)
	_vface(st, Vector2i(1, 0), x1, z0, x1, z1, lo, hi, white, c)
	_vface(st, Vector2i(-1, 0), x0, z0, x0, z1, lo, hi, white, c)


## The steps up to a door that lies higher than the ground before it (none where it is level), on the doorstep's own tile.
static func _steps(st: SurfaceTool, white: Rect2, x: float, z: float, lo: float, hi: float) -> void:
	if hi - lo < 0.01:
		return
	var c := _rgb(setting("buildings")["footing"]).lightened(0.12)
	for i in 3:
		_tbox(st, Vector3(x + 0.05, lo, z), Vector3(x + 0.95, hi - (hi - lo) * 0.25 * float(i + 1), z + 0.28 * float(i + 1)), white, c.darkened(0.06 * float(i)))


## The world x of a column of pixels of a building's picture on its front (the front is the picture's wall, stretched to the width).
static func _front_x(look: Dictionary, x0: float, px: int) -> float:
	var crop: Rect2i = look["px"]["crop"]
	return x0 + float(px - crop.position.x) / float(crop.size.x) * float(int(look["w"]))


## The world y of a row of pixels of a building's picture on its front.
static func _front_y(look: Dictionary, base: float, wall_h: float, py: int) -> float:
	var crop: Rect2i = look["px"]["crop"]
	return base + wall_h * float(crop.end.y - py) / float(crop.size.y)


## A building's roof from the walls' top: pitched along its length with gable ends of plain boards, or hipped (the kinds in `hip`),
## `roof_overhang` past the walls. Returns the ridge's height.
func _roof(st: SurfaceTool, look: Dictionary, kind: String, x0: float, z0: float, x1: float, z1: float, top: float) -> float:
	var bd: Dictionary = setting("buildings")
	var p := float(bd["roof_pitch"]) * LandHouseArt.pitch(str(look["land"]))
	var o := float(bd["roof_overhang"])
	var w := x1 - x0
	var h := z1 - z0
	var hip := (bd["hip"] as Array).has(kind)
	var along_x := w >= h or not hip
	var half := (h if along_x else w) * 0.5
	var ridge := top + p * half
	var eave := top - p * o
	var xm := (x0 + x1) * 0.5
	var zm := (z0 + z1) * 0.5
	var sw := Vector3(x0 - o, eave, z1 + o)
	var se := Vector3(x1 + o, eave, z1 + o)
	var ne := Vector3(x1 + o, eave, z0 - o)
	var nw := Vector3(x0 - o, eave, z0 - o)
	var pa: Vector3
	var pb: Vector3   # the ridge's ends: west and east, or north and south
	if along_x:
		var inset := half if hip else -o
		pa = Vector3(x0 + inset, ridge, zm)
		pb = Vector3(x1 - inset, ridge, zm)
	else:
		pa = Vector3(xm, ridge, z0 + half)
		pb = Vector3(xm, ridge, z1 - half)
	var faces: Array = []
	if along_x:
		faces.append([sw, se, pb, pa])
		faces.append([ne, nw, pa, pb])
		if hip:
			faces.append([se, ne, pb])
			faces.append([nw, sw, pa])
	else:
		faces.append([se, ne, pa, pb])
		faces.append([nw, sw, pb, pa])
		faces.append([sw, se, pb])
		faces.append([ne, nw, pa])
	var rr: Rect2 = look["roof"]
	var px: Dictionary = look["px"]
	var asz: Vector2 = px["atlas"]
	var slope := sqrt(1.0 + p * p)
	for f in faces:
		var n := ((f[1] as Vector3) - (f[0] as Vector3)).cross((f[2] as Vector3) - (f[0] as Vector3)).normalized()
		if n.y < 0.0:
			n = -n
		var flat_x := absf(n.x) < absf(n.z)   # a face toward the south or north: its texture runs along x
		var eave_c := (f[0] as Vector3).z if flat_x else (f[0] as Vector3).x
		var uvs: Array = []
		for v in f:
			var vv: Vector3 = v
			var u_px := ((vv.x - (x0 - o)) if flat_x else (vv.z - (z0 - o))) * float(BuildingArt.TILE)
			var v_px := absf((vv.z if flat_x else vv.x) - eave_c) * slope * float(BuildingArt.TILE)
			uvs.append(rr.position + Vector2(u_px, v_px) / asz)
		if f.size() == 4:
			_tquad(st, f, uvs, n, Color.WHITE)
		else:
			_ttri(st, f, uvs, n, Color.WHITE)
	if not hip:   # the gable ends, boards up to the ridge
		var plain: Rect2 = look["plain"]
		var span := plain.size.x * h / float(maxi(int(look["w"]), int(look["h"])))   # the gable's width in the plain boards
		var rise := plain.size.y
		for end in [[x0, Vector3.LEFT], [x1, Vector3.RIGHT]]:
			var ex: float = end[0]
			var tri := [Vector3(ex, top, z0), Vector3(ex, top, z1), Vector3(ex, ridge, zm)]
			var uv := [plain.position + Vector2(0.0, rise), plain.position + Vector2(span, rise), plain.position + Vector2(span * 0.5, 0.0)]
			_ttri(st, tri, uv, end[1], Color(0.92, 0.92, 0.92))
	return ridge


## The parts of a kind that stand out of its picture: a chimney, a temple's cross, a banner, a mill's sails (on the roof, so they lift
## with it) and an awning over the door (on the walls), each kind's own as BuildingArt draws it.
func _features(roof: SurfaceTool, walls: SurfaceTool, look: Dictionary, kind: String, x0: float, z0: float, x1: float, z1: float, base: float, top: float, ridge: float) -> void:
	var feats: Array = BuildingArt.data()["kinds"].get(kind, {}).get("features", [])
	var bd: Dictionary = setting("buildings")
	var lay: Dictionary = look["lay"]
	var white: Rect2 = look["white"]
	var T := float(BuildingArt.TILE)
	var w := int(look["w"])
	var cw := w * BuildingArt.TILE
	var zm := (z0 + z1) * 0.5
	var dx := x0 + float(int(lay["dcx"])) / T
	for f in feats:
		match str(f):
			"chimney":
				var cx := x0 + float(cw - 12) / T
				_tbox(roof, Vector3(cx, top, zm - 0.75), Vector3(cx + 5.0 / T * 2.0, maxf(ridge + 0.35, top + float(bd["chimney_tiles"])), zm - 0.3), white, BuildingArt._col("stone"))
			"cross":
				var ct := float(bd["cross_tiles"])
				_tbox(roof, Vector3(dx - 0.09, ridge - 0.1, zm - 0.09), Vector3(dx + 0.09, ridge + ct, zm + 0.09), white, BuildingArt._col("white"))
				_tbox(roof, Vector3(dx - 0.4, ridge + ct * 0.6, zm - 0.09), Vector3(dx + 0.4, ridge + ct * 0.6 + 0.18, zm + 0.09), white, BuildingArt._col("gold"))
			"banner":
				var bt := float(bd["banner_tiles"])
				_tbox(roof, Vector3(dx - 0.05, ridge - 0.1, zm - 0.05), Vector3(dx + 0.05, ridge + bt, zm + 0.05), white, BuildingArt._col("iron"))
				_tbox(roof, Vector3(dx + 0.05, ridge + bt - 0.5, zm - 0.03), Vector3(dx + 0.75, ridge + bt - 0.05, zm + 0.03), white, BuildingArt._col("flag"))
			"sails":
				var sl := float(bd["sail_tiles"])
				var hub := Vector3((x0 + x1) * 0.5, top + 0.1, z1 + 0.25)
				_tbox(roof, hub - Vector3(0.18, sl * 0.5, 0.05), hub + Vector3(0.18, sl * 0.5, 0.05), white, BuildingArt._col("paper"))
				_tbox(roof, hub - Vector3(sl * 0.5, 0.18, 0.08), hub + Vector3(sl * 0.5, 0.18, 0.02), white, BuildingArt._col("paper2"))
				_tbox(roof, hub - Vector3(0.14, 0.14, 0.12), hub + Vector3(0.14, 0.14, 0.06), white, BuildingArt._col("wood_dark"))
			"awning":   # the striped awning of the picture, standing out over the door
				var n := 7 if cw <= 64 else 15
				var ax0 := int(lay["dcx"]) - n * 3 / 2
				var wt := int(lay["wall_top"])
				var px: Dictionary = look["px"]
				var asz: Vector2 = px["atlas"]
				var fr: Rect2i = px["front"]
				var crop: Rect2i = px["crop"]
				var r := Rect2((Vector2(fr.position) + Vector2(ax0 - crop.position.x, wt - crop.position.y)) / asz, Vector2(n * 3, 5) / asz)
				var wall_h := top - base
				var ya := _front_y(look, base, wall_h, wt)
				var xa := _front_x(look, x0, ax0)
				var xb := _front_x(look, x0, ax0 + n * 3)
				var out := float(bd["awning_out"])
				var drop := float(bd["awning_drop"])
				var quad := [Vector3(xa, ya, z1), Vector3(xb, ya, z1), Vector3(xb, ya - drop, z1 + out), Vector3(xa, ya - drop, z1 + out)]
				_tquad(walls, quad, _corners(r), Vector3(0, out, drop).normalized(), Color.WHITE)


# ---------------------------------------------------------------- the reveal (doll houses)

## Where the heir is for the doll houses and the walls' fade: as set, else the camera's target.
func _heir_point() -> Vector2:
	return heir_at if heir_at != Vector2.INF else Vector2(focus.x + float(org.x), focus.z + float(org.y))


## Tells the view where the heir stands (tiles, fractions kept): the roofs near them lift, the walls in front of them thin.
func set_heir(x: float, z: float) -> void:
	heir_at = Vector2(x, z)


## How much of a town building's roof is left (GameReveal.alpha of the heir's distance to its body): 1 whole, 0 gone.
func building_alpha(b: Dictionary, at: Vector2) -> float:
	return GameReveal.alpha(GameReveal.distance_to(Rect2i(int(b["x"]), int(b["z"]), int(b["w"]), int(b["h"])), at.x, at.y))


## Thins and lifts the roof of each building near the heir (and brings back those left behind), as the top-down view thins it.
func _reveal() -> void:
	var at := _heir_point()
	for id in buildings:
		_reveal_one(buildings[id], at)


func _reveal_one(rec: Dictionary, at: Vector2) -> void:
	var r: Rect2i = rec["rect"]
	var a := GameReveal.alpha(GameReveal.distance_to(r, at.x, at.y))
	if is_equal_approx(a, float(rec["alpha"])):
		return
	rec["alpha"] = a
	var lift := float(setting("buildings")["lift_tiles"]) * (1.0 - a)
	var roof: MeshInstance3D = rec["roof"]
	var walls: MeshInstance3D = rec["walls"]
	var cut: MeshInstance3D = rec["cut"]
	if roof != null:
		roof.visible = a > 0.001
		roof.transparency = 1.0 - a
		roof.position.y = lift
	if walls != null and cut != null:   # (the board has no inside: it is always drawn)
		walls.visible = a > 0.001
		walls.transparency = 1.0 - a
	if cut != null:
		cut.visible = a < 0.999
	_glow_one(rec)


## A building's windows glow at night while its walls stand.
func _glow_one(rec: Dictionary) -> void:
	var g: MeshInstance3D = rec.get("glow")
	if g != null:
		g.visible = _glow_on and float(rec["alpha"]) > 0.5


# ---------------------------------------------------------------- the town walls

## The pictures of the town walls (WallArt) side by side in one texture, a column of 16 pixels each: the wall and tower in both brick
## patterns, the three slices of an arch, the beam, the shut gate's leaf, and each walled town's banner tower. {tex, cols {key: column},
## size}.
static func wall_atlas() -> Dictionary:
	if not _wall_atlas.is_empty():
		return _wall_atlas
	var pieces: Array = [["wall:0", "wall", 0, Color.WHITE], ["wall:1", "wall", 1, Color.WHITE], ["tower:0", "tower", 0, Color.WHITE], ["tower:1", "tower", 1, Color.WHITE],
		["arch:-1", "arch", -1, Color.WHITE], ["arch:0", "arch", 0, Color.WHITE], ["arch:1", "arch", 1, Color.WHITE], ["beam:0", "beam", 0, Color.WHITE],
		["beam:1", "beam", 1, Color.WHITE], ["leaf:0", "leaf", 0, Color.WHITE], ["leaf:1", "leaf", 1, Color.WHITE]]
	for place in GameWalls.walled():
		var banner := Color.html(str(GameVillagers.data()["guards"]["colors"].get(place, "#b8403a")))
		for v in 2:
			pieces.append(["jamb:%d:%s" % [v, place], "jamb", v, banner])
	for k in ["pale", "pale_tower", "pale_beam"]:   # a settlement's palisade (GameTownRing)
		for v in 2:
			pieces.append(["%s:%d" % [k, v], k, v, Color.WHITE])
	var T := WallArt.TILE
	var tall := int(round(float(WallArt.data()["tower_tiles"]) * T))
	var img := Image.create_empty(T * pieces.size(), tall, false, Image.FORMAT_RGBA8)
	var cols := {}
	var heights := {}
	for i in pieces.size():
		var p: Array = pieces[i]
		var src: Image = WallArt.image(str(p[1]), int(p[2]), p[3])
		img.blit_rect(src, Rect2i(Vector2i.ZERO, src.get_size()), Vector2i(i * T, 0))
		cols[p[0]] = i
		heights[p[0]] = src.get_height()
	_wall_atlas = {"tex": ImageTexture.create_from_image(img), "cols": cols, "heights": heights, "size": Vector2(img.get_size())}
	return _wall_atlas


## A rectangle of a wall picture in the atlas: columns c0 to c1 and rows r0 to r1 of the picture `key` (pixels).
static func _wall_uv(key: String, c0: float, c1: float, r0: float, r1: float) -> Rect2:
	var a := wall_atlas()
	var col := int(a["cols"].get(key, 0))
	var sz: Vector2 = a["size"]
	var T := float(WallArt.TILE)
	return Rect2(Vector2(float(col) * T + c0, r0) / sz, Vector2(c1 - c0, r1 - r0) / sz)


## The span of a piece of town wall over its tile, for a click: a wall or tower from the ground up to the top of its battlements, a gate's lintel
## from `lintel_height` up.
func _wall_span(p: Dictionary, x: int, z: int) -> Vector2:
	var base := float(column(d.seed_value, x, z)["top"])
	if str(p["k"]) == "gate":
		var lo := base + float(WallArt.data()["lintel_height"])
		return Vector2(lo, lo + WallArt.tiles_tall("arch"))
	return Vector2(base, base + WallArt.tiles_tall(str(p["k"])))


## The town walls in a rectangle (World3DWalls builds them along their line), the shut gates' leaves in `leaves`; the tiles the wall stands on, as
## the game has them, go in `solids` for a click. Returns (faces of the wall, faces of the leaves).
func _town_walls(st: SurfaceTool, leaves: SurfaceTool, rect: Rect2i, solids: Dictionary) -> Vector2i:
	for p in GameWalls.pieces_in(rect):
		var span := _wall_span(p, int(p["x"]), int(p["z"]))
		_add_solid(solids, int(p["x"]), int(p["z"]), span.x, span.y, false)
	return Walls.build(self, st, leaves, rect)


## Whether a point of the world is stippled away because it stands between the camera and the heir (within `cutout_radius` of them
## on the screen and nearer the camera): the same test the walls' shader makes for each pixel.
func cuts_away(p: Vector3) -> bool:
	var l := view_basis.inverse() * (p - _heir_mid)
	return l.z > 0.6 and Vector2(l.x, l.y).length() < float(setting("walls")["cutout_radius"]) and p.y > _heir_feet + 0.3


# ---------------------------------------------------------------- the family's built pieces

## The world y a built piece's layer stands at over (x, z): the ground's top, and `storey_tiles` more for each storey.
func layer_y(x: int, y: int, z: int) -> float:
	return float(column(d.seed_value, x, z)["top"]) + float(GameBuild.SURFACE - y) * float(setting("pieces")["storey_tiles"])


## How far above the ground someone stands on storey `n`: the storeys under them and the floor's planks.
static func storey_lift(n: int) -> float:
	if n <= 0:
		return 0.0
	var pd: Dictionary = setting("pieces")
	return float(n) * float(pd["storey_tiles"]) + float(pd["heights"].get("floor", 0.1))


## A glyph's rectangle in the glyph texture (a hair inside, so the next glyph never bleeds in).
static func _glyph_uv(kind: String) -> Rect2:
	glyph_texture()
	var n := float(maxi(1, _glyph_at.size()))
	var i := float(_glyph_at.get(kind, 0))
	var e := 0.02 / 8.0 / n
	return Rect2(Vector2(i / n + e, 0.002), Vector2(1.0 / n - 2.0 * e, 0.996))


## The colour a piece is drawn in: white, or toward `damage_color` for each level of damage it has taken.
func piece_tint(x: int, y: int, z: int) -> Color:
	var lv := GameRepair.level(d, x, y, z)
	if lv <= 0:
		return Color.WHITE
	var pd: Dictionary = setting("pieces")
	var most := maxf(1.0, float(GameRepair.setting("max_damage")))
	return Color.WHITE.lerp(_rgb(pd["damage_color"]), clampf(float(lv) / most, 0.0, 1.0) * float(pd["damage_share"]))


## The family's pieces on the ground (layer y = -1) in a rectangle, as blocks of their glyphs; every piece's span (any layer) goes in
## `solids`, the storeys' marked upper. Returns the faces made.
func _ground_pieces(st: SurfaceTool, rect: Rect2i, solids: Dictionary) -> int:
	var made := 0
	var hd: Dictionary = setting("pieces")["heights"]
	for key in d.built:
		var parts := str(key).split(",")
		if parts.size() != 3:
			continue
		var x := int(parts[0])
		var y := int(parts[1])
		var z := int(parts[2])
		if not rect.has_point(Vector2i(x, z)) or y > GameBuild.SURFACE:
			continue   # (underground pieces are not drawn)
		var kind := str(d.built[key])
		var base := layer_y(x, y, z)
		if not (kind in ["floor", "road"] and y == GameBuild.SURFACE):
			_add_solid(solids, x, z, base, base + float(hd.get(kind, 1.0)), y < GameBuild.SURFACE)
		if y == GameBuild.SURFACE:
			made += piece_faces(st, x, y, z, kind, base, piece_tint(x, y, z))
	return made


## One built piece at (x, y, z) standing on `base`, as blocks of its glyph: a wall a block `heights.wall` tall (no face where a wall or
## door stands beside it), a door a lintel over a leaf across the wall's line, a floor, road or roof a slab, stairs four steps up the
## storey, furniture a smaller block on a plank floor. Returns the faces made.
func piece_faces(st: SurfaceTool, x: int, y: int, z: int, kind: String, base: float, tint: Color) -> int:
	var pd: Dictionary = setting("pieces")
	var hd: Dictionary = pd["heights"]
	var hgt := float(hd.get(kind, 1.0))
	var uv := _glyph_uv(kind)
	var lx := x - org.x   # (drawn relative to the render origin)
	var lz := z - org.y
	var lo := Vector3(lx, base, lz)
	var hi := Vector3(lx + 1, base + hgt, lz + 1)
	var made := 0
	var p: Dictionary = GameBuild.pieces().get(kind, {})
	match kind:
		"wall":
			made += _stack_box(st, x, y, z, lo, hi, uv, tint, true)
		"door":
			var lintel := base + float(pd["lintel"])
			made += _stack_box(st, x, y, z, Vector3(lx, lintel, lz), hi, _glyph_uv("wall"), tint, true)
			var along_x := _walled(x - 1, y, z) or _walled(x + 1, y, z)
			var a := Vector3(lx, base, lz + 0.42) if along_x else Vector3(lx + 0.42, base, lz)
			var b := Vector3(lx + 1, lintel, lz + 0.58) if along_x else Vector3(lx + 0.58, lintel, lz + 1)
			made += _stack_box(st, x, y, z, a, b, uv, tint, false)
		"stairs":
			var dir := Vector2i(0, -1)
			for s in SIDES:
				if not _walled(x + s.x, y, z + s.y):
					dir = s
					break
			for i in 4:
				var f0 := float(i) / 4.0
				var a := lo
				var b := Vector3(hi.x, base + hgt * float(i + 1) / 4.0, hi.z)
				match dir:
					Vector2i(0, -1):
						b.z = float(lz + 1) - f0
					Vector2i(0, 1):
						a.z = float(lz) + f0
					Vector2i(1, 0):
						a.x = float(lx) + f0
					_:
						b.x = float(lx + 1) - f0
				made += _tbox(st, a, b, uv, tint)
		_:
			if bool(p.get("inside", false)):   # furniture: on its planks, a little in from the tile's edge
				var e := float(pd["inset"])
				made += _tbox(st, lo, Vector3(hi.x, base + float(hd.get("floor", 0.1)), hi.z), _glyph_uv("floor"), tint)
				made += _tbox(st, Vector3(lx + e, base, lz + e), Vector3(lx + 1 - e, base + hgt, lz + 1 - e), uv, tint)
			else:
				made += _tbox(st, lo, hi, uv, tint)
	return made


func _walled(x: int, y: int, z: int) -> bool:
	var k := GameBuild.kind_at(d, x, y, z)
	return k == "wall" or k == "door"


## A block whose sides are the glyph a tile at a time up its height (a tall wall is three glyphs up, not one stretched), with no side
## where a wall or door of the same layer stands beside it when `joined`.
func _stack_box(st: SurfaceTool, x: int, y: int, z: int, lo: Vector3, hi: Vector3, uv: Rect2, tint: Color, joined: bool) -> int:
	var made := 1
	_box_top(st, lo, hi, uv, tint)
	for s in SIDES:
		if joined and _walled(x + s.x, y, z + s.y):
			continue
		var y0 := lo.y
		while y0 < hi.y - 0.001:
			var y1 := minf(hi.y, floorf(y0 - lo.y + 1.0) + lo.y)
			var r := Rect2(Vector2(uv.position.x, uv.position.y + uv.size.y * (1.0 - (y1 - y0))), Vector2(uv.size.x, uv.size.y * (y1 - y0)))
			_box_side(st, lo, hi, s, y0, y1, r, tint)
			made += 1
			y0 = y1
	return made


## The family's storeys and roofs, built again when the heir's tile, the shown storey or what is built changes. On the ground floor a
## house the heir comes near lifts its storeys and roof as one (GameReveal.roof_steps: thinner and higher by each step); with a storey
## shown (`level`) that storey is drawn in full light, those under it dimmed and those over it not at all, as the tile view shows it.
func _family() -> void:
	var at := _heir_point()
	var tile := Vector2i(floori(at.x), floori(at.y))
	if not _family_dirty and tile == _family_tile:
		return
	_family_dirty = false
	_family_tile = tile
	roof_steps = GameReveal.roof_steps(d, at.x, at.y) if level == 0 else {}
	var whole := SurfaceTool.new()
	whole.begin(Mesh.PRIMITIVE_TRIANGLES)
	var lifting := SurfaceTool.new()
	lifting.begin(Mesh.PRIMITIVE_TRIANGLES)
	var nw := 0
	var nl := 0
	var steps := int(GameReveal.setting("steps"))
	var lift := float(setting("pieces")["lift_tiles"])
	var shade := float(TileView.settings()["below_shade"])
	var near := visible_tiles.grow(int(setting("chunk")))
	for key in d.built:
		var parts := str(key).split(",")
		if parts.size() != 3:
			continue
		var x := int(parts[0])
		var y := int(parts[1])
		var z := int(parts[2])
		if y >= GameBuild.SURFACE or not near.has_point(Vector2i(x, z)):
			continue
		var storey := GameBuild.SURFACE - y
		if level > 0 and storey > level:
			continue   # over the storey shown: not drawn
		var kind := str(d.built[key])
		var tint := piece_tint(x, y, z)
		if level > 0 and storey < level:
			tint = Color(tint.r * shade, tint.g * shade, tint.b * shade)
		var step := int(roof_steps.get("%d,%d" % [x, z], 0))
		if step <= 0:
			nw += piece_faces(whole, x, y, z, kind, layer_y(x, y, z), tint)
		elif step < steps:
			var k := float(step) / float(steps)
			nl += piece_faces(lifting, x, y, z, kind, layer_y(x, y, z) + lift * k, Color(tint.r, tint.g, tint.b, 1.0 - k))
	family_whole.mesh = whole.commit() if nw > 0 else null
	family_lifting.mesh = lifting.commit() if nl > 0 else null


## Shows a storey (0 the ground; the screen passes GameSandbox.build_level): the ground and everything under it dimmed by the tile
## view's `below_shade`, that storey's pieces in full light, nothing over it; picking finds the cells of that storey.
func set_level(n: int) -> void:
	n = maxi(0, n)
	if n == level:
		return
	level = n
	_family_dirty = true
	_set_shade(float(TileView.settings()["below_shade"]) if n > 0 else 1.0)


func _set_shade(s: float) -> void:
	_shade = s
	var c := Color(s, s, s)
	for m in [_mat_ground, _mat_nodes, _mat_trees, _mat_plain, _mat_decal]:
		(m as StandardMaterial3D).albedo_color = c
	for m in [_mat_nodes_turned, _mat_trees_turned]:
		(m as ShaderMaterial).set_shader_parameter("shade", s)
	_mat_water.albedo_color = Color(s, s, s, 1.0)
	for k in _bmats:
		(_bmats[k] as StandardMaterial3D).albedo_color = c
	for m in [_mat_walls, _mat_pieces]:
		(m as ShaderMaterial).set_shader_parameter("shade", s)


## What is built or damaged changed without the screen saying (a raid, a collapse, a test): the cells that changed are built again.
func _watch_built() -> void:
	var bh := d.built.hash()
	var dh := d.damage.hash()
	if bh == _built_hash and dh == _damage_hash:
		return
	_built_hash = bh
	_damage_hash = dh
	var changed := {}
	for k in d.built:
		if str(_built_seen.get(k, "")) != str(d.built[k]):
			changed[k] = true
	for k in _built_seen:
		if not d.built.has(k):
			changed[k] = true
	for k in d.damage:
		if int(_damage_seen.get(k, 0)) != int(d.damage[k]):
			changed[k] = true
	for k in _damage_seen:
		if not d.damage.has(k):
			changed[k] = true
	_built_seen = d.built.duplicate()
	_damage_seen = d.damage.duplicate()
	for k in changed:
		var parts := str(k).split(",")
		if parts.size() == 3:
			refresh_cell(int(parts[0]), int(parts[2]))
	_family_dirty = true


# ---------------------------------------------------------------- the figures and the markers

const TIE := 0.002   # tiles: figures less than this apart, front to back, stand in one plane and would show through each other at random

## Sets figures that stand in one plane a hair apart along the way the camera looks (so they do not move on the screen): the heir in
## front and left where they stand, the others behind by their names, so that the same one is over the other every frame and every run.
func _part_ties() -> void:
	var look := -camera.basis.z
	var flat := Vector2(look.x, look.z).normalized()
	var row: Array = []   # [how far from the camera over the ground, the heir last, key]
	for key in sprites:
		var s: Sprite3D = sprites[key]
		if s.billboard != BaseMaterial3D.BILLBOARD_DISABLED:
			row.append([flat.dot(Vector2(s.position.x, s.position.z)), key == "heir", key])
	row.sort()
	var from := 0
	for i in range(1, row.size() + 1):
		if i < row.size() and float(row[i][0]) - float(row[i - 1][0]) < TIE:
			continue
		if i - from > 1:
			var level := row.slice(from, i).map(func(r): return [r[1], r[2]])
			level.sort()
			for k in level.size() - 1:
				var key: String = level[k][1]
				(sprites[key] as Sprite3D).position += look * (TIE * (level.size() - 1 - k))
				if ghosts.has(key):
					(ghosts[key] as Sprite3D).position = (sprites[key] as Sprite3D).position
		from = i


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
		var lie := bool(f.get("lie", false))
		if lie:   # asleep: lying flat on the floor, head to the west, as the view from above lays them along the bed
			s.billboard = BaseMaterial3D.BILLBOARD_DISABLED
			s.offset = Vector2.ZERO
			s.basis = Basis(Vector3.UP, PI / 2.0) * Basis(Vector3.RIGHT, -PI / 2.0)
		else:
			s.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
			s.offset = Vector2(0.0, region.size.y * 0.5)   # standing on its position
			s.basis = Basis.from_scale(Vector3(1.0, float(f.get("low", 1.0)), 1.0))   # (a creature asleep lies low)
		s.flip_h = bool(f.get("flip", false))
		s.modulate = f.get("tint", Color.WHITE)
		var x := float(f["x"])
		var z := float(f["z"])
		var fl := lv(x, z)
		s.position = Vector3(fl.x, stand_y(x, z) + float(f.get("lift", 0.0)), fl.y)
		s.set_meta("h", h * float(f.get("low", 1.0)))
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
	_part_ties()
	_lay_figure_shadows(list)


## A shadow on the ground under each figure that stands (not one asleep, nor any indoors).
func _lay_figure_shadows(list: Array) -> void:
	figure_shadows.mesh = null
	if not _shades:
		return
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var laid := 0
	for f in list:
		var s: Sprite3D = sprites[str(f["key"])]
		if bool(f.get("lie", false)) or not s.visible:
			continue
		var h: float = s.get_meta("h")
		Shadows.post(st, s.position - Vector3(0, float(f.get("lift", 0.0)), 0), float(s.get_meta("w")) * 0.3, h * 0.8)
		laid += 1
	if laid > 0:
		figure_shadows.mesh = st.commit()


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


## What lies on the ground: [{kind (a `markers` entry), x, z, w?, h? (tiles; else the kind's size), shape?, color?, beam?, uid?, until?}].
## One with a `shape` of the data's `drops.shapes` (GameDrops.shape_of: bundle, coins, gem or egg) is a small model in `drops`' colours
## with its rarity's `color` on it (`drop_faces`), a node of its own in `drop_nodes` so it can bob and blink (`animate_drops`, by its
## `uid` and the world clock's `until`, when it goes), and one that beams has a column of light over it in `beams` (which stays still,
## as from above); anything else is its kind's placeholder box in `markers`' mesh. Built again only when the list changes. The
## markers' meta `shapes` counts the models by shape, `spots` holds each one's foot (drawn numbers) and `beams` how many beam.
func set_markers(list: Array) -> void:
	var key := str(list.hash())
	if key == _marker_key:
		return
	_marker_key = key
	var md: Dictionary = setting("placeholders")["markers"]
	var dd: Dictionary = setting("drops")
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var bst := SurfaceTool.new()
	bst.begin(Mesh.PRIMITIVE_TRIANGLES)
	var made := 0
	var lit := 0
	var shapes := {}
	var spots: Array = []
	drop_count = 0
	_drop_base.resize(0)
	_drop_uid.resize(0)
	_drop_until.resize(0)
	_drop_glint.clear()
	for m in list:
		var x := float(m["x"])
		var z := float(m["z"])
		var base := stand_y(x, z)
		var ml := lv(x, z)
		var shape := str(m.get("shape", ""))
		if (dd["shapes"] as Dictionary).has(shape):
			var foot := Vector3(ml.x, base, ml.y)
			var col: Color = m.get("color", Color.WHITE)
			_drop_node(foot, shape, col, int(m.get("uid", 0)), float(m.get("until", INF)))
			shapes[shape] = int(shapes.get(shape, 0)) + 1
			spots.append(foot)
			if bool(m.get("beam", false)):
				lit += 1
				_beam_faces(bst, foot, col)
			continue
		var spec: Dictionary = md.get(str(m["kind"]), {})
		if spec.is_empty():
			continue
		var sz := float(spec["size"])
		var w := float(m.get("w", sz))
		var dd2 := float(m.get("h", sz))
		var c := _rgb(spec["color"])
		made += box(st, Vector3(ml.x - w * 0.5, base, ml.y - dd2 * 0.5), Vector3(ml.x + w * 0.5, base + float(spec["height"]), ml.y + dd2 * 0.5), c, c.darkened(0.25))
	for i in range(drop_count, drop_nodes.size()):   # those no longer wanted wait, hidden, for the next drops
		drop_nodes[i].visible = false
		drop_nodes[i].mesh = null
	markers.mesh = st.commit() if made > 0 else null
	beams.mesh = bst.commit() if lit > 0 else null
	markers.set_meta("shapes", shapes)
	markers.set_meta("spots", spots)
	markers.set_meta("beams", lit)


## Shows the next drop's model (`drop_count`) standing at `foot`: a kept node if there is one, its model shared with every drop of
## the same shape and colour.
func _drop_node(foot: Vector3, shape: String, col: Color, uid: int, until: float) -> void:
	var mk := "%s|%s" % [shape, col.to_html()]
	var mesh: ArrayMesh = _drop_meshes.get(mk)
	if mesh == null:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var _faces := drop_faces(st, Vector3.ZERO, shape, col)
		mesh = st.commit()
		_drop_meshes[mk] = mesh
	if drop_count == drop_nodes.size():
		var n := MeshInstance3D.new()
		n.name = "Drop%d" % drop_count
		n.material_override = _mat_plain
		markers.add_child(n)
		drop_nodes.append(n)
	var node: MeshInstance3D = drop_nodes[drop_count]
	node.mesh = mesh
	node.position = foot
	node.material_override = _mat_plain
	node.visible = true
	_drop_base.append(foot.y)
	_drop_uid.append(uid)
	_drop_until.append(until)
	var glint: MeshInstance3D = _glint_of(node, shape == "gem")
	_drop_glint.append(glint)
	drop_count += 1


## A gem node's glint (made when it first needs one, then kept with the node) set where the gem's middle is; `want` false hides any it has.
func _glint_of(node: MeshInstance3D, want: bool) -> MeshInstance3D:
	var g := node.get_node_or_null("Glint") as MeshInstance3D
	if not want:
		if g != null:
			g.visible = false
		return null
	if _glint_mesh == null:
		_glint_mesh = _glint_made()
		_mat_glint = StandardMaterial3D.new()
		_mat_glint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_mat_glint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_mat_glint.cull_mode = BaseMaterial3D.CULL_DISABLED
		_mat_glint.albedo_color = Color(1, 1, 1, float(setting("drops")["glint"]["alpha"]))
	if g == null:
		g = MeshInstance3D.new()
		g.name = "Glint"
		g.material_override = _mat_glint
		g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.add_child(g)
	g.mesh = _glint_mesh
	var dd: Dictionary = setting("drops")
	var gd: Dictionary = dd["glint"]
	var gem: Dictionary = dd["shapes"]["gem"]
	var k := float(dd["scale"])
	g.position = Vector3(0.0, (float(gem["hover"]) + float(gem["h"]) * float(gd["at"])) * k, 0.0) + side_basis.z * float(gd["toward"]) * k
	g.visible = true
	return g


## The glint's mesh: two bars crossed in the camera's view plane, each as long as 2 (a half of 1 from the middle) and as thick as the
## glint's `width` over its `size`, so the node's scale (`size` times `drops.scale` times how open it is) sizes it.
func _glint_made() -> ArrayMesh:
	var gd: Dictionary = setting("drops")["glint"]
	var right := side_basis.x
	var up := side_basis.y
	var t := float(gd["width"]) / float(gd["size"]) * 0.5
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_normal(side_basis.z)
	for sign_ in [1.0, -1.0]:
		var along: Vector3 = (right + up * sign_).normalized()
		var across: Vector3 = (up - right * sign_).normalized()
		var v := [-along - across * t, along - across * t, along + across * t, -along + across * t]
		for i in [0, 1, 2, 0, 2, 3]:
			st.add_vertex(v[i])
	return st.commit()


## Moves the drops as the view from above does (DropArt.lift and DropArt.blink_alpha, on the same clock, DropArt.clock): each model
## lifted by its soft bob, raised by drops.json's `bob_tiles` so the bob's low just touches the ground (as from above, where a drop
## hovers over its shadow; tiles times `drops.scale`, as the models are) and, in its last `fade_seconds` before `until` (the world
## clock's `now`), blinking to DropArt.BLINK_ALPHA; with reduced motion (`motion`, as the last sync read it) neither. Called every
## frame, after the sync; it makes nothing. The beams pulse in brightness and the gems' glints open and close too (DropArt.beam_pulse, DropArt.glint).
func animate_drops(seconds: float, now: float) -> void:
	if drop_count == 0:
		return
	var live := motion
	var k := float(setting("drops")["scale"])
	var rest := float(GameDrops.setting("bob_tiles")) if live else 0.0
	for i in drop_count:
		var n := drop_nodes[i]
		n.position.y = _drop_base[i] + (DropArt.lift(_drop_uid[i], seconds, live) + rest) * k
		var mat := _mat_plain if DropArt.blink_alpha(_drop_until[i] - now, seconds, live) >= 1.0 else _mat_blink
		if n.material_override != mat:
			n.material_override = mat
	var open := DropArt.glint(seconds, live)   # the gems' glints open and close together, as from above; the beams pulse
	var size := float(setting("drops")["glint"]["size"]) * k * open
	for g in _drop_glint:
		if g != null:
			(g as MeshInstance3D).scale = Vector3(size, size, size)
	if beams.mesh != null:
		var pulse := DropArt.beam_pulse(seconds, live)
		if _mat_beam.albedo_color.a != pulse:
			_mat_beam.albedo_color = Color(1, 1, 1, pulse)


## A drop's model standing at `foot` (drawn numbers, on the ground): a chest-like bundle (wood, a lighter lid, a dark band at the lid
## line and a clasp of `rarity` on its front, the south face, which the camera sees), piles of coins (turned rings, the top coin of
## each pile edged in `rarity`), a gem (a turned diamond of `rarity` hovering) or an egg (a turned shell with a band of `rarity`).
## Returns the faces made. Sizes are `drops.shapes` in tiles times `drops.scale`.
static func drop_faces(st: SurfaceTool, foot: Vector3, shape: String, rarity: Color) -> int:
	var dd: Dictionary = setting("drops")
	var k := float(dd["scale"])
	var sp: Dictionary = dd["shapes"][shape]
	var n := int(dd["sides"])
	var made := 0
	match shape:
		"bundle":
			var hw := float(sp["w"]) * k * 0.5
			var hd := float(sp["d"]) * k * 0.5
			var h := float(sp["h"]) * k
			var lid := float(sp["lid"]) * k
			var wood := _rgb(dd["wood"])
			var band := _rgb(dd["band"])
			made += box(st, foot + Vector3(-hw, 0.0, -hd), foot + Vector3(hw, h, hd), wood, wood.darkened(0.15))
			made += box(st, foot + Vector3(-hw - 0.01, h, -hd - 0.01), foot + Vector3(hw + 0.01, h + 0.025 * k, hd + 0.01), band, band)
			made += box(st, foot + Vector3(-hw, h + 0.025 * k, -hd), foot + Vector3(hw, h + lid, hd), _rgb(dd["lid"]), _rgb(dd["lid"]).darkened(0.12))
			var cl := float(sp["clasp"]) * k * 0.5
			made += box(st, foot + Vector3(-cl, h - cl * 1.6, hd - 0.005), foot + Vector3(cl, h + cl * 0.8, hd + 0.03 * k), rarity, rarity.darkened(0.2))
		"coins":
			var r := float(sp["r"]) * k
			var coin := float(sp["coin"]) * k
			var gold := _rgb(dd["gold"])
			var edge := _rgb(dd["gold_edge"])
			for pile in sp["piles"]:
				var at := foot + Vector3(float(pile[0]) * k, 0.0, float(pile[1]) * k)
				var tall := int(pile[2])
				made += _lathe(st, at, [[r, 0.0], [r, coin * float(tall)]], n, [edge], gold.lerp(rarity, 0.35))
				for i in range(1, tall):   # the coins' edges as thin dark rings
					made += _lathe(st, at, [[r * 1.02, coin * float(i) - 0.004], [r * 1.02, coin * float(i) + 0.004]], n, [edge.darkened(0.3)], Color(0, 0, 0, 0))
		"gem":
			var r := float(sp["r"]) * k
			var h := float(sp["h"]) * k
			var up := float(sp["hover"]) * k
			made += _lathe(st, foot + Vector3(0.0, up, 0.0), [[0.0, 0.0], [r, h * 0.55], [r * 0.6, h * 0.85], [0.0, h * 0.85]], 6,
				[rarity.darkened(0.25), rarity.lightened(0.2), rarity.lightened(0.45)], Color(0, 0, 0, 0))
		"egg":
			var r := float(sp["r"]) * k
			var h := float(sp["h"]) * k
			var shell := _rgb(dd["shell"])
			made += _lathe(st, foot, [[r * 0.55, 0.0], [r * 0.92, h * 0.16], [r, h * 0.36], [r * 0.98, h * 0.46], [r * 0.85, h * 0.66], [r * 0.5, h * 0.88], [0.0, h]], n,
				[shell, shell, rarity, shell, shell, shell], Color(0, 0, 0, 0))
	return made


## A turned shape about the vertical through `at`: `rings` ([radius, height], bottom up), `n` sides, each band between two rings in
## its colour of `colors` (the last again past the end); a ring of radius 0 closes it to a point, and a top cap is made in `cap` when the
## last ring is open and `cap` is not clear. Returns the faces made.
static func _lathe(st: SurfaceTool, at: Vector3, rings: Array, n: int, colors: Array, cap: Color) -> int:
	var made := 0
	for j in rings.size() - 1:
		var r0 := float(rings[j][0])
		var y0 := float(rings[j][1])
		var r1 := float(rings[j + 1][0])
		var y1 := float(rings[j + 1][1])
		var col: Color = colors[mini(j, colors.size() - 1)]
		for i in n:
			var a0 := TAU * float(i) / float(n)
			var a1 := TAU * float(i + 1) / float(n)
			var am := (a0 + a1) * 0.5
			var slope := (r0 - r1) / maxf(0.0001, absf(y1 - y0))
			var normal := Vector3(cos(am), slope, sin(am)).normalized()
			var p00 := at + Vector3(cos(a0) * r0, y0, sin(a0) * r0)
			var p01 := at + Vector3(cos(a1) * r0, y0, sin(a1) * r0)
			var p10 := at + Vector3(cos(a0) * r1, y1, sin(a0) * r1)
			var p11 := at + Vector3(cos(a1) * r1, y1, sin(a1) * r1)
			if r1 <= 0.0:
				_tri(st, p00, p01, p10, normal, col)
			elif r0 <= 0.0:
				_tri(st, p00, p11, p10, normal, col)
			else:
				_quad(st, p00, p01, p11, p10, normal, col)
			made += 1
	var last: Array = rings[rings.size() - 1]
	if float(last[0]) > 0.0 and cap.a > 0.0:
		var mid := at + Vector3(0.0, float(last[1]), 0.0)
		for i in n:
			var a0 := TAU * float(i) / float(n)
			var a1 := TAU * float(i + 1) / float(n)
			_tri(st, mid, mid + Vector3(cos(a0), 0.0, sin(a0)) * float(last[0]), mid + Vector3(cos(a1), 0.0, sin(a1)) * float(last[0]), Vector3.UP, cap)
			made += 1
	return made


## A triangle facing `normal`, wound as `_quad` winds.
static func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, normal: Vector3, color: Color) -> void:
	st.set_color(color)
	st.set_normal(normal)
	for v in ([a, b, c] if (b - a).cross(c - a).dot(normal) < 0.0 else [a, c, b]):
		st.add_vertex(v)


## The column of light over a drop that beams: a quad standing across the camera's view `beam.back` tiles behind `foot` (so the drop
## stands in front of it, as from above), `beam.width` wide there and narrower at its top (drops.json's `beam_tiles` up), `rarity` at
## `beam.alpha` fading to nothing.
func _beam_faces(st: SurfaceTool, foot: Vector3, rarity: Color) -> void:
	var bd: Dictionary = setting("drops")["beam"]
	var right := Vector3(side_basis.x.x, 0.0, side_basis.x.z).normalized()
	foot -= Vector3(side_basis.z.x, 0.0, side_basis.z.z).normalized() * float(bd["back"])
	var w := float(bd["width"]) * float(setting("drops")["scale"])
	var up := Vector3.UP * float(GameDrops.setting("beam_tiles"))
	var low := Color(rarity, float(bd["alpha"]))
	var high := Color(rarity, 0.0)
	var v := [foot - right * w, foot + right * w, foot + right * w * 0.4 + up, foot - right * w * 0.4 + up]
	var cols := [low, low, high, high]
	st.set_normal(Vector3.UP)
	for i in [0, 1, 2, 0, 2, 3]:
		st.set_color(cols[i])
		st.add_vertex(v[i])


# ---------------------------------------------------------------- the check

static func validate() -> Array:
	var bad: Array = []
	var dat := data()
	for k in ["pixel_scale", "use_graphics_scale", "yaw", "pitch", "distance", "far", "cell_scale", "height_step", "height_unit", "chunk", "keep",
			"builds_per_frame", "build_ms", "screen_ms", "first_depth", "cache_chunks", "view_depth", "follow_seconds", "turn_seconds", "snap_tiles", "screen_relative_moves", "pick", "ground", "water", "light", "figures", "placeholders"]:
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
	if float(dat["build_ms"]) <= 0.0 or float(dat["screen_ms"]) < float(dat["build_ms"]) or float(dat["first_depth"]) < 0.0 or int(dat["cache_chunks"]) < 16:
		bad.append("world3d.json: build_ms must be above 0, screen_ms at least build_ms, first_depth 0 or more and cache_chunks at least 16")
	if float(dat["distance"]) <= 0.0 or float(dat["far"]) <= float(dat["distance"]):
		bad.append("world3d.json: the camera's far plane must lie beyond its distance")
	if float(dat["follow_seconds"]) < 0.0 or float(dat["view_depth"]) <= 0.0 or float(dat["snap_tiles"]) <= 0.0:
		bad.append("world3d.json: follow_seconds must be 0 or more, view_depth and snap_tiles above 0")
	if float(dat["turn_seconds"]) < 0.0 or float(dat["turn_seconds"]) > 2.0 or not is_equal_approx(fposmod(float(dat["yaw"]), 90.0), 45.0):
		bad.append("world3d.json: turn_seconds must be from 0 to 2 and yaw on a diagonal (45, 135...: the quarter turns show two sides of every wall)")
	for k in ["above", "below", "max_cells"]:
		if not (dat["pick"] as Dictionary).has(k) or float(dat["pick"][k]) <= 0.0:
			bad.append("world3d.json: pick.%s must be above 0" % k)
	var colors := [["ground", "side_color"], ["water", "color"], ["water", "ford_color"], ["light", "sun_color"], ["light", "ambient_color"], ["light", "background"],
		["pieces", "damage_color"], ["glow", "window"], ["glow", "door"]]
	for k in ["buildings", "walls", "pieces", "glow", "residents"]:
		if not dat.has(k):
			bad.append("world3d.json: %s is missing" % k)
	if not bad.is_empty():
		return bad
	for path in colors:
		var v: Variant = dat
		for part in path:
			v = (v as Dictionary).get(part) if typeof(v) == TYPE_DICTIONARY else null
		if typeof(v) != TYPE_ARRAY or (v as Array).size() != 3:
			bad.append("world3d.json: %s needs [r, g, b]" % ".".join(path))
	var need := {"ground": ["top_jitter", "side_shade", "side_mix"], "water": ["alpha", "lift", "ford_alpha"],
		"light": ["sun_yaw", "sun_pitch", "day_energy", "night_energy", "ambient_day", "ambient_night", "tint_share"], "figures": ["tint_share", "xray_alpha", "person_scale", "creature_scale"],
		"buildings": ["wall_scale", "wall_tiles", "roof_pitch", "roof_overhang", "hip", "lift_tiles", "cut_tiles", "floor_lift", "awning_out", "awning_drop",
			"chimney_tiles", "cross_tiles", "banner_tiles", "sail_tiles"],
		"walls": ["merlon_tiles", "merlon_depth", "cutout_radius", "cutout_keep", "leaf_depth"],
		"pieces": ["storey_tiles", "heights", "inset", "lintel", "lift_tiles", "damage_share"], "glow": ["strength", "from_light"], "residents": ["lie_lift"],
		"placeholders": ["node_tiles", "markers"]}
	for sec in need:
		for k in need[sec]:
			if not (dat[sec] as Dictionary).has(k):
				bad.append("world3d.json: %s.%s is missing" % [sec, k])
	if not bad.is_empty():
		return bad
	var bd: Dictionary = dat["buildings"]
	if float(bd["wall_scale"]) <= 0.0 or float(bd["roof_pitch"]) <= 0.0 or float(bd["roof_overhang"]) < 0.0 or float(bd["lift_tiles"]) < 0.0:
		bad.append("world3d.json: buildings.wall_scale and roof_pitch must be above 0, roof_overhang and lift_tiles 0 or more")
	var kinds: Dictionary = BuildingArt.data()["kinds"]
	for kind in (bd["wall_tiles"] as Dictionary):
		if not kinds.has(kind) or float(bd["wall_tiles"][kind]) < 2.0:
			bad.append("world3d.json: buildings.wall_tiles names '%s', which is no building's kind, or is under two tiles (a person is two)" % kind)
	for kind in bd["hip"]:
		if not kinds.has(str(kind)):
			bad.append("world3d.json: buildings.hip names '%s', which is no building's kind" % kind)
	var pd: Dictionary = dat["pieces"]
	for kind in GameBuild.pieces():
		if not (pd["heights"] as Dictionary).has(kind):
			bad.append("world3d.json: pieces.heights has no height for the built piece '%s'" % kind)
	for kind in pd["heights"]:
		if not GameBuild.pieces().has(kind):
			bad.append("world3d.json: pieces.heights names '%s', which is not a piece" % kind)
	if float(pd["storey_tiles"]) < 2.0 or float(pd["heights"].get("wall", 0.0)) > float(pd["storey_tiles"]) + 0.001:
		bad.append("world3d.json: a storey is at least two tiles (a person is two) and a wall no taller than a storey")
	if float(pd["lintel"]) < 2.0 or float(pd["lintel"]) >= float(pd["heights"].get("door", 0.0)):
		bad.append("world3d.json: a door's lintel stands at least two tiles up and under the door's top")
	var wd: Dictionary = dat["walls"]
	if float(wd["cutout_keep"]) <= 0.0 or float(wd["cutout_keep"]) >= 1.0 or float(wd["cutout_radius"]) <= 0.0:
		bad.append("world3d.json: walls.cutout_keep is between 0 and 1 and cutout_radius above 0")
	var ph: Dictionary = dat["placeholders"]
	for k in ph["markers"]:
		var m: Dictionary = ph["markers"][k]
		if not m.has("size") or not m.has("height") or typeof(m.get("color")) != TYPE_ARRAY or (m["color"] as Array).size() != 3:
			bad.append("world3d.json: marker '%s' needs size, height and an [r, g, b] colour" % k)
	bad.append_array(_validate_drops(dat))
	bad.append_array(_validate_life(dat))
	return bad


## Checks `drops`: the colours, a model for every shape GameDrops draws, sizes above 0 and the beam.
static func _validate_drops(dat: Dictionary) -> Array:
	var bad: Array = []
	var dd: Variant = dat.get("drops")
	if typeof(dd) != TYPE_DICTIONARY:
		return ["world3d.json: drops is missing"]
	if float(dd.get("scale", 0.0)) <= 0.0 or int(dd.get("sides", 0)) < 3:
		bad.append("world3d.json: drops.scale must be above 0 and drops.sides at least 3")
	for c in ["wood", "lid", "band", "gold", "gold_edge", "shell"]:
		if typeof(dd.get(c)) != TYPE_ARRAY or (dd[c] as Array).size() != 3:
			bad.append("world3d.json: drops.%s needs [r, g, b]" % c)
	var need := {"bundle": ["w", "d", "h", "lid", "clasp"], "coins": ["r", "coin"], "gem": ["r", "h", "hover"], "egg": ["r", "h"]}
	var shapes: Variant = dd.get("shapes")
	if typeof(shapes) != TYPE_DICTIONARY:
		return bad + ["world3d.json: drops.shapes is missing"]
	var drawn := {}
	for kind in GameDrops.data()["kinds"]:
		drawn[str(GameDrops.data()["kinds"][kind]["shape"])] = true
	drawn["gem"] = true   # (an item of gem_from or better)
	for shape in drawn:
		if not (shapes as Dictionary).has(shape):
			bad.append("world3d.json: drops.shapes has no model for the drop shape '%s'" % shape)
	for shape in shapes:
		if not need.has(shape):
			bad.append("world3d.json: drops.shapes.%s is no shape a drop is drawn as (%s)" % [shape, ", ".join(need.keys())])
			continue
		for k in need[shape]:
			if float(shapes[shape].get(k, 0.0)) <= 0.0:
				bad.append("world3d.json: drops.shapes.%s.%s must be above 0" % [shape, k])
	if shapes.has("coins"):
		var piles: Variant = shapes["coins"].get("piles")
		if typeof(piles) != TYPE_ARRAY or (piles as Array).is_empty():
			bad.append("world3d.json: drops.shapes.coins.piles needs [x, z, coins] for each pile")
		else:
			for pile in piles:
				if typeof(pile) != TYPE_ARRAY or (pile as Array).size() != 3 or int(pile[2]) < 1:
					bad.append("world3d.json: drops.shapes.coins.piles needs [x, z, coins] for each pile, at least one coin")
	var bd: Variant = dd.get("beam")
	if typeof(bd) != TYPE_DICTIONARY or float(bd.get("width", 0.0)) <= 0.0 or float(bd.get("alpha", 0.0)) <= 0.0 or float(bd.get("alpha", 0.0)) > 1.0 or float(bd.get("back", -1.0)) < 0.0:
		bad.append("world3d.json: drops.beam needs width above 0, alpha above 0 and at most 1 and back 0 or more")
	var gl: Variant = dd.get("glint")
	if typeof(gl) != TYPE_DICTIONARY:
		bad.append("world3d.json: drops.glint is missing")
	else:
		for k in ["size", "width", "toward"]:
			if float(gl.get(k, 0.0)) <= 0.0:
				bad.append("world3d.json: drops.glint.%s must be above 0" % k)
		if float(gl.get("width", 0.0)) > float(gl.get("size", 0.0)) or float(gl.get("alpha", 0.0)) <= 0.0 or float(gl.get("alpha", 0.0)) > 1.0 or float(gl.get("at", -1.0)) < 0.0 or float(gl.get("at", 2.0)) > 1.0:
			bad.append("world3d.json: drops.glint needs width at most size, alpha above 0 and at most 1 and at from 0 to 1")
	return bad


## Checks batch 3's blocks: the trees' looks, the nodes, the decoration, the holes, the lights, the weather, the fog, the footprints, the
## smoke, the props, the rooms and the performance rows (one for each graphics preset).
static func _validate_life(dat: Dictionary) -> Array:
	var bad: Array = []
	for k in ["trees", "nodes", "decor", "holes", "lights", "weather", "fog", "prints", "smoke", "props", "rooms", "perf"]:
		if typeof(dat.get(k)) != TYPE_DICTIONARY:
			bad.append("world3d.json: %s is missing" % k)
	if not bad.is_empty():
		return bad
	var td: Dictionary = dat["trees"]
	if int(td.get("px_per_tile", 0)) < 4 or typeof(td.get("looks")) != TYPE_DICTIONARY:
		bad.append("world3d.json: trees needs px_per_tile (4 or more) and looks")
		return bad
	var shapes := ["round", "birch", "cone", "droop", "bare", "cap"]
	var looks := {"oak_tree": true, "yew_tree": true}   # the nodes' own kinds, where a biome gives no look
	var wd: Dictionary = GameWilds.data()
	var tables: Array = []
	for b in wd.get("ground", {}):
		tables.append(wd["ground"][b])
	for a in wd.get("areas", {}):
		tables.append(wd["areas"][a])
	for t in tables:
		if typeof(t) == TYPE_DICTIONARY and typeof(t.get("trees")) == TYPE_DICTIONARY:
			for kind in t["trees"]:
				for r in t["trees"][kind]:
					looks[str(r["glyph"])] = true
	for look in looks:
		if not (td["looks"] as Dictionary).has(look):
			bad.append("world3d.json: trees.looks has no look for the tree '%s'" % look)
	for look in td["looks"]:
		var l: Dictionary = td["looks"][look]
		if not shapes.has(str(l.get("shape", ""))) or float(l.get("w", 0.0)) <= 1.0 or float(l.get("h", 0.0)) <= 1.0:
			bad.append("world3d.json: trees.looks.%s needs a shape (%s) and w and h above a tile (a tree stands taller than a tile)" % [look, ", ".join(shapes)])
		for c in ["trunk", "leaf", "dark", "light", "mark", "snow"]:   # (a bare tree has no leaves: only the trunk is wanted)
			if (c == "trunk" or l.has(c)) and (typeof(l.get(c)) != TYPE_ARRAY or (l[c] as Array).size() != 3):
				bad.append("world3d.json: trees.looks.%s.%s needs [r, g, b]" % [look, c])
	for k in ["herb_patch", "bone_pile", "outcrop", "cave_mouth", "mine_adit", "mine_head"]:
		if not (dat["nodes"] as Dictionary).has(k):
			bad.append("world3d.json: nodes.%s is missing" % k)
	for k in ["cave_mouth", "mine_adit", "mine_head"]:   # the ways down (_mouths): a glyph `tiles` tall, and a mound where there is a block
		var dm: Dictionary = (dat["nodes"] as Dictionary).get(k, {})
		var mound_ok := not dm.has("block") or (typeof(dm.get("block")) == TYPE_ARRAY and (dm["block"] as Array).size() == 2 and float(dm["block"][0]) > 0.0 and float(dm["block"][1]) > 0.0 \
				and typeof(dm.get("color")) == TYPE_ARRAY and (dm["color"] as Array).size() == 3 and float(dm.get("ground_mix", 0.0)) >= 0.0 and float(dm.get("ground_mix", 0.0)) <= 1.0)
		if float(dm.get("tiles", 0.0)) <= 0.0 or not mound_ok or (k == "cave_mouth" and not dm.has("block")):
			bad.append("world3d.json: nodes.%s needs tiles above 0 and, for a mound, block [width, height] above 0, a [r, g, b] colour and ground_mix from 0 to 1" % k)
	var dd: Dictionary = dat["decor"]
	if int(dd.get("texture_px", 0)) < 2 or typeof(dd.get("standing")) != TYPE_DICTIONARY:
		bad.append("world3d.json: decor needs texture_px (2 or more) and standing")
	else:
		for g in dd["standing"]:
			if float(dd["standing"][g]) <= 0.0:
				bad.append("world3d.json: decor.standing.%s must be above 0 tiles" % g)
	var hs: Variant = dd.get("house")
	var rows: Variant = (hs as Dictionary).get("rows") if typeof(hs) == TYPE_DICTIONARY else null
	if typeof(rows) != TYPE_ARRAY or (rows as Array).is_empty() or not (rows as Array).all(func(r): return typeof(r) == TYPE_ARRAY and (r as Array).size() == (rows[0] as Array).size()) \
			or not ((rows as Array).back() as Array).has(hs.get("door")) or int(hs.get("walls", 0)) < 1 or int(hs.get("walls", 0)) >= (rows as Array).size() or (rows[0] as Array).size() < 3 \
			or float(hs.get("row_tiles", 0.0)) <= 0.0 or float(hs.get("depth", 0.0)) <= 0.0 or float(hs.get("front", -1.0)) < 0.0 or float(hs.get("front", -1.0)) > 1.0:
		bad.append("world3d.json: decor.house needs rows of one width (3 or more), a door in the bottom row, walls from 1 to under the rows, row_tiles and depth above 0 and front from 0 to 1")
	else:
		var drawn: Dictionary = TileView.all_glyphs()
		var parts: Array = [hs.get("side"), hs.get("roof")]
		for row in rows:
			parts.append_array(row)
		for g in parts:
			if not drawn.has(str(g)):
				bad.append("world3d.json: decor.house: no glyph called %s" % str(g))
	var ld: Dictionary = dat["lights"]
	for k in ["enabled", "energy", "range_mult", "height", "halo_tiles", "halo_alpha", "flicker"]:
		if not ld.has(k):
			bad.append("world3d.json: lights.%s is missing" % k)
	for kind in ["rain", "snow"]:
		var w: Variant = (dat["weather"] as Dictionary).get(kind)
		if typeof(w) != TYPE_DICTIONARY or int(w.get("amount", 0)) < 1 or float(w.get("speed", 0.0)) <= 0.0 or (w.get("color", []) as Array).size() != 4:
			bad.append("world3d.json: weather.%s needs amount and speed above 0 and an [r, g, b, a] colour" % kind)
	if float(dat["weather"].get("radius", 0.0)) <= 0.0 or float(dat["weather"].get("height", 0.0)) <= 0.0:
		bad.append("world3d.json: weather.radius and height must be above 0")
	if float(dat["fog"].get("depth_end", 0.0)) <= float(dat["fog"].get("depth_begin", 0.0)):
		bad.append("world3d.json: fog.depth_end must lie beyond depth_begin")
	if not (float(dat["fog"].get("density", 0.0)) > 0.0 and float(dat["fog"].get("density", 0.0)) <= 1.0):
		bad.append("world3d.json: fog.density must be above 0 and at most 1")
	for k in ["wall_tiles", "stub_tiles"]:
		if float(dat["rooms"].get(k, 0.0)) <= 0.0:
			bad.append("world3d.json: rooms.%s must be above 0" % k)
	if float(dat["rooms"].get("wall_tiles", 0.0)) < 2.0:
		bad.append("world3d.json: rooms.wall_tiles is at least two tiles (a person is two)")
	for preset in GraphicsSettings.ids():
		var row: Variant = (dat["perf"] as Dictionary).get(preset)
		if typeof(row) != TYPE_DICTIONARY:
			bad.append("world3d.json: perf has no row for the graphics preset '%s'" % preset)
			continue
		if int(row.get("keep", -1)) < 0 or int(row.get("light_cap", -1)) < 0 or float(row.get("decor", -1.0)) < 0.0 or float(row.get("decor", 2.0)) > 1.0 \
				or typeof(row.get("lights")) != TYPE_BOOL or typeof(row.get("weather")) != TYPE_BOOL or typeof(row.get("shadows", true)) != TYPE_BOOL:
			bad.append("world3d.json: perf.%s needs keep and light_cap 0 or more, decor 0 to 1, lights and weather true or false" % preset)
	return bad
