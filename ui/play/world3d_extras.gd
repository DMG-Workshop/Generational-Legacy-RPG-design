## The 2.5D world view's remaining look (ui/play/world3d_view.gd makes one as its child "Extras" of the 3D world): what the open
## world's screen draws from above that batches 1 to 3 left out, each placed in 3D. All numbers are data/art/world3d_extras.json
## (`validate`, in tools/check_data.gd).
##
## - **Marks** (`Marks`, a mesh per chunk the view holds, built `builds_per_frame` a frame, nearest first): the ground's soft edges
##   (GroundArt.edge_for, the same overlay atlas as the tile view's `edges` layer, lit by the relief's step) and the shadows under what
##   stands (GroundArt.shadow_of a node's look or the decoration's glyph, trees' larger, thinned with the decoration by the preset) and
##   a town building's shadow cast to the south-east.
## - **Blob shadows** (`Blobs`): a soft dark ellipse under every figure and prop (the shadow the view from above draws under each).
## - **The move marker** (`MoveRing`: MoveMarker's ring and dot flat on the ground, breathing unless reduced motion, fading as it does),
##   the chosen companion's ring and their post (`Select`), and a trial site's ring of the colour of its state (`Sites`).
## - **The goal arrow** (`Goal`: GoalView's goal as a green arrow over its tile, drawn through what stands before it, bobbing unless
##   reduced motion; none while a map pin is set, as from above); its label and the arrow at the picture's edge are the overlay's.
## - **Loot on the ground** (`Drops`: a picture of each GameDrops drop, its shape in its rarity's colour, bobbing and blinking in its last
##   seconds unless reduced motion, and a beam over rare and better (`Beams`, the preset's `beams`)); the rarity's word is the overlay's.
## - **Glowcaps** (`Glowcaps` and their `CapHalos`, at night only, GameNightLife.glow_in), **bunting** over a festival's square
##   (`Bunting`), and **the dug ground below the first depth** (`Underground`: each dug cell under the pit a cut-away box drawn through
##   the ground, its floor and its far walls in the colour of its rock layer, with glints of the ore in the rock behind a wall (`Glints`,
##   twinkling unless reduced motion; the preset's `glints`)). The heir never goes underground in the sandbox (GameSandbox.dig digs
##   only at depth 0), so this shows cells dug deeper by any other means.
## - **The overlay** (`paint_overlay`, from the screen's `_paint_3d`): the signposts' name tags, the drops' rarity words and the goal's
##   label projected over their 3D places.
##
## Rendering only: it reads the dynasty and the screen and draws, never changes either, draws no die.
extends Node3D

const UiSettings := preload("res://ui/play/ui_settings.gd")
const Kit := preload("res://ui/play/ui_kit.gd")
const Art := preload("res://ui/play/world3d_art.gd")
const MoveMarker := preload("res://ui/play/move_marker.gd")
const GoalView := preload("res://ui/play/goal_view.gd")
const DropArt := preload("res://ui/play/drop_art.gd")
const GraphicsSettings := preload("res://ui/play/graphics_settings.gd")
const PATH := "res://data/art/world3d_extras.json"
const SIDES := [Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0)]
const RING := [Vector2i(0, -1), Vector2i(1, -1), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 1), Vector2i(-1, 1), Vector2i(-1, 0), Vector2i(-1, -1)]

static var _cache: Dictionary = {}

var view                          # the World3DView this belongs to
var marks_root: Node3D
var marks := {}                   # chunk -> MeshInstance3D (its meta `src` the chunk node it was built for)
var blobs: MeshInstance3D
var ring: MeshInstance3D
var select: MeshInstance3D
var sites: MeshInstance3D
var goal: MeshInstance3D
var drops_root: Node3D
var drop_sprites := {}            # drop key -> Sprite3D
var beams: MeshInstance3D
var caps: MeshInstance3D
var cap_halos: MeshInstance3D
var bunting: MeshInstance3D
var under: MeshInstance3D
var glints: MeshInstance3D
var marks_built := 0              # chunk marks built so far (tests)
var state := {}                   # what the screen handed over last (state_of)
var _mat_marks: StandardMaterial3D
var _mat_flat: StandardMaterial3D
var _mat_blob: StandardMaterial3D
var _mat_add: StandardMaterial3D
var _mat_halo: StandardMaterial3D
var _mat_caps: StandardMaterial3D
var _mat_goal: StandardMaterial3D
var _mat_under: StandardMaterial3D
var _mat_glint: StandardMaterial3D
var _sites_key := ""
var _bunting_key := ""
var _under_key := ""
var _caps_key := ""
var _shade := 1.0


static func data() -> Dictionary:
	if _cache.is_empty():
		_cache = GameData.load_json(PATH)
	return _cache


static func setting(key: String) -> Variant:
	return data()[key]


static func _rgb(v: Variant, alpha := 1.0) -> Color:
	var a: Array = v
	return Color(float(a[0]), float(a[1]), float(a[2]), alpha)


## The graphics preset's row of `perf`: which of the extras it draws (edges, shadows, blobs, beams, glints). The battery saver turns the
## beams and the glints off.
static func perf_row() -> Dictionary:
	var rows: Dictionary = setting("perf")
	var p: Dictionary = (rows.get(GraphicsSettings.preset(), rows.get(GraphicsSettings.default_id(), {})) as Dictionary).duplicate()
	if GraphicsSettings.battery_saver():
		p["beams"] = false
		p["glints"] = false
	return p


static func _material(unshaded: bool, alpha: bool) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.roughness = 1.0
	m.metallic_specular = 0.0
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	if unshaded:
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	if alpha:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	return m


func _mesh(name_: String, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = name_
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mi


func setup(v) -> void:
	view = v
	_mat_marks = _material(false, true)
	_mat_marks.albedo_texture = overlay_texture()
	_mat_flat = _material(true, true)
	_mat_flat.render_priority = 1
	_mat_blob = _material(true, true)
	_mat_blob.albedo_texture = blob_texture()
	_mat_blob.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR
	_mat_add = _material(true, true)
	_mat_add.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_mat_halo = _material(true, true)
	_mat_halo.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_mat_halo.albedo_texture = GroundArt.glow_texture()
	_mat_halo.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR
	_mat_caps = _material(true, false)
	_mat_caps.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	_mat_caps.alpha_scissor_threshold = 0.5
	_mat_caps.albedo_texture = Art.glowcap_texture(_glow_color())
	_mat_goal = _material(true, true)
	_mat_goal.no_depth_test = true
	_mat_goal.render_priority = 2
	_mat_under = _material(true, true)
	_mat_under.no_depth_test = true
	_mat_under.cull_mode = BaseMaterial3D.CULL_BACK
	_mat_glint = _material(true, true)
	_mat_glint.no_depth_test = true
	_mat_glint.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_mat_glint.render_priority = 1
	marks_root = Node3D.new()
	marks_root.name = "Marks"
	add_child(marks_root)
	blobs = _mesh("Blobs", _mat_blob)
	sites = _mesh("Sites", _mat_flat)
	ring = _mesh("MoveRing", _mat_flat)
	select = _mesh("Select", _mat_flat)
	goal = _mesh("Goal", _mat_goal)
	drops_root = Node3D.new()
	drops_root.name = "Drops"
	add_child(drops_root)
	beams = _mesh("Beams", _mat_add)
	caps = _mesh("Glowcaps", _mat_caps)
	cap_halos = _mesh("CapHalos", _mat_halo)
	bunting = _mesh("Bunting", _material(false, false))
	under = _mesh("Underground", _mat_under)
	glints = _mesh("Glints", _mat_glint)


static var _blob_tex: Texture2D = null


## A soft round shadow: solid in the middle, fading over its outer half (the view from above's shadow under a figure, softened).
static func blob_texture() -> Texture2D:
	if _blob_tex == null:
		var n := 32
		var img := Image.create_empty(n, n, false, Image.FORMAT_RGBA8)
		for y in n:
			for x in n:
				var r := Vector2(float(x) + 0.5 - float(n) * 0.5, float(y) + 0.5 - float(n) * 0.5).length() / (float(n) * 0.5)
				img.set_pixel(x, y, Color(1, 1, 1, clampf((1.0 - r) / 0.5, 0.0, 1.0)))
		_blob_tex = ImageTexture.create_from_image(img)
	return _blob_tex


## The overlay tile set's picture (GroundArt.overlay_set): the edges, the foam and the shadow shapes, laid flat on the ground here.
static func overlay_texture() -> Texture2D:
	return (GroundArt.overlay_set().get_source(0) as TileSetAtlasSource).texture


## A cell of the overlay atlas as a texture rectangle (inset by a fraction of a pixel so a neighbour never bleeds in).
static func overlay_uv(cell: Vector2i) -> Rect2:
	var tex := overlay_texture()
	var px := float(GroundArt.px())
	var sz := Vector2(tex.get_width(), tex.get_height())
	return Rect2((Vector2(cell) * px + Vector2(0.05, 0.05)) / sz, Vector2(px - 0.1, px - 0.1) / sz)


static func _glow_color() -> Color:
	var c: Array = GameNightLife.setting("glow_color")
	return Color(float(c[0]), float(c[1]), float(c[2]))


# ---------------------------------------------------------------- what the screen hands over

## What the sandbox screen knows that the view does not, for one frame: the move marker, the chosen companion and their post, the goal,
## the drops, the trial sites, a festival's bunting, the night's dimming of what stands.
static func state_of(screen) -> Dictionary:
	var sb: GameSandbox = screen.sb
	var d: GameDynasty = screen.app.dynasty
	var out := {"ground": sb.storey() == 0 and sb.space == "world", "dim": Color.WHITE}
	var look := GameDay.look(d)
	out["dim"] = screen.view3d.figure_tint(Color.WHITE.darkened(float(screen.setting("night_dim")) * (1.0 - float(look["light"]))), look)
	var mm = screen.move_marker
	out["marker"] = {"tile": mm.tile, "alpha": mm.alpha(), "pulse": mm.pulse()} if mm.active and sb.space == "world" else {}
	out["select"] = {}
	for a in sb.companions:
		if str(a["id"]) == screen.selected_companion:
			var post: Variant = Vector2(float(a["post_x"]), float(a["post_z"])) if str(a["order"]) in ["stay", "guard", "watch", "gather"] else null
			out["select"] = {"key": "p%s" % a["id"], "post": post}
	var g := GoalView.current()
	out["goal"] = null if g.is_empty() or g["tile"] == GameGoal.NONE or GameTravel.has_pin(d) or sb.space != "world" else g["tile"]
	out["drops"] = GameDrops.lying(d) if out["ground"] else []
	out["now"] = d.world_seconds
	out["sites"] = GameTrials.sites(d) if out["ground"] else []
	out["bunting"] = GameTownLife.squares_in_bunting(d) if out["ground"] else []
	return out


# ---------------------------------------------------------------- one frame

func update(s: Dictionary, look: Dictionary, _dt: float) -> void:
	state = s
	var outdoors: bool = view.indoor == ""
	visible = outdoors
	if not outdoors:
		return
	var pr := perf_row()
	var shade: float = view._shade
	if shade != _shade:
		_shade = shade
		_mat_marks.albedo_color = Color(shade, shade, shade)
	_marks(pr)
	_blobs(pr)
	_move_ring(s.get("marker", {}))
	_select(s.get("select", {}))
	_sites(s.get("sites", []))
	_goal(s.get("goal", null))
	_drops(s.get("drops", []), s.get("dim", Color.WHITE), float(s.get("now", 0.0)), pr)
	_caps(look, bool(s.get("ground", true)))
	_bunting(s.get("bunting", []), s.get("dim", Color.WHITE))
	_underground(pr)


# ---------------------------------------------------------------- the marks: soft edges and shadows, per chunk

func _marks(pr: Dictionary) -> void:
	var budget := int(setting("marks")["builds_per_frame"])
	var first: bool = marks.is_empty() or view._jumped   # the first view, and the view after a jump, whole (as the chunks are)
	var todo: Array = []
	for c in view.chunks:
		var node: Node3D = view.chunks[c]
		var m: MeshInstance3D = marks.get(c)
		if m == null or m.get_meta("src") != node.get_instance_id() or m.get_meta("perf") != pr.hash():
			todo.append(c)
	var mid: Vector2i = view.chunk_of(floori(view.focus.x), floori(view.focus.z))
	todo.sort_custom(func(a: Vector2i, b: Vector2i): return (a - mid).length_squared() < (b - mid).length_squared())
	var made := 0
	for c in todo:
		if not first and made >= budget:
			break
		_build_marks(c, pr)
		made += 1
	for c in marks.keys():
		if not view.chunks.has(c):
			(marks[c] as Node).queue_free()
			marks.erase(c)


func _build_marks(c: Vector2i, pr: Dictionary) -> void:
	var m: MeshInstance3D = marks.get(c)
	if m == null:
		m = MeshInstance3D.new()
		m.name = "Marks_%d_%d" % [c.x, c.y]
		m.material_override = _mat_marks
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		marks_root.add_child(m)
		marks[c] = m
	var r := chunk_marks(c, pr)
	m.mesh = r["mesh"]
	m.set_meta("src", (view.chunks[c] as Node).get_instance_id())
	m.set_meta("perf", pr.hash())
	m.set_meta("edges", r["edges"])
	m.set_meta("shadows", r["shadows"])
	m.set_meta("buildings", r["buildings"])
	marks_built += 1


## The marks of a chunk: {mesh (or null), edges, shadows, buildings (the counts)}. The soft edges where two ground kinds meet (and foam
## where water meets land), the shadow under each node and standing decoration of a shadow kind, and each town building's shadow (the
## buildings whose corner is in the chunk), as the tile view's `edges` and `shadows` layers and WorldLook.paint_building_shadow draw them.
func chunk_marks(c: Vector2i, pr := {}) -> Dictionary:
	if pr.is_empty():
		pr = perf_row()
	var d: GameDynasty = view.d
	var n := int(view.setting("chunk"))
	var w := n + 2
	var cols: Array = []
	cols.resize(w * w)
	for dz in w:
		for dx in w:
			cols[dz * w + dx] = view.column(d.seed_value, c.x * n + dx - 1, c.y * n + dz - 1)
	var md: Dictionary = setting("marks")
	var lift := float(md["lift"])
	var px := float(GroundArt.px())
	var off: Vector2 = Vector2(float(md["shadow_offset"][0]), float(md["shadow_offset"][1]))
	var shapes: Dictionary = GroundArt.light_data()["shadow"]["shapes"]
	var density := float(view._perf.get("decor", 1.0)) if not view._perf.is_empty() else 1.0
	var ta: Dictionary = Art.tree_atlas(view.setting("trees"))
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var ne := 0
	var ns := 0
	var nb := 0
	for dz in n:
		for dx in n:
			var x := c.x * n + dx
			var z := c.y * n + dz
			var col: Dictionary = cols[(dz + 1) * w + dx + 1]
			if GameBuild.kind_at(d, x, GameBuild.SURFACE, z) != "":
				continue   # anything built covers the ground's marks
			var wet := bool(col["wet"])
			if not wet and GameMine.is_dug(d, GameWorldGen.MINE_SITE, x, 0, z):
				continue   # a pit
			var y := float(col["surface"]) + lift
			if bool(pr.get("edges", true)):
				var kind := str(col["kind"])
				var near := {}
				var same := true
				var names := ["n", "ne", "e", "se", "s", "sw", "w", "nw"]
				for i in 8:
					var o: Vector2i = RING[i]
					var k := str(cols[(dz + 1 + o.y) * w + dx + 1 + o.x]["kind"])
					near[names[i]] = k
					if k != kind:
						same = false
				if not same:
					var e := GroundArt.edge_for(kind, near)
					if e.x >= 0:
						var lv := 1.0 if wet else GameRelief.light(GameRelief.step_at(d, x, z))
						view._tquad(st, [Vector3(x, y, z), Vector3(x + 1, y, z), Vector3(x + 1, y, z + 1), Vector3(x, y, z + 1)], view._corners(overlay_uv(e)), Vector3.UP, Color(lv, lv, lv))
						ne += 1
			if wet or not bool(pr.get("shadows", true)):
				continue
			var look: String = view._node_look(x, z)
			var shape := ""
			var size := 1.0
			if look != "":
				shape = GroundArt.shadow_of(look)
				if (ta["uv"] as Dictionary).has(look):
					size = maxf(1.0, (ta["size"][look] as Vector2).x * float(md["tree_shadow"]) * 0.5)
			else:
				shape = GroundArt.shadow_of(_ground_glyph(x, z, density))
			if shape == "" or not shapes.has(shape):
				continue
			var sh: Dictionary = shapes[shape]
			var mid := Vector2(float(x) + 0.5, float(z) + 0.5) + off * size
			var o := mid - Vector2(float(sh["cx"]), float(sh["cy"])) / px * size
			var sy := y + 0.004
			view._tquad(st, [Vector3(o.x, sy, o.y), Vector3(o.x + size, sy, o.y), Vector3(o.x + size, sy, o.y + size), Vector3(o.x, sy, o.y + size)],
				view._corners(overlay_uv(GroundArt.shadow_cell(shape))), Vector3.UP, Color.WHITE)
			ns += 1
	if bool(pr.get("shadows", true)):
		nb = _building_shadows(st, c)
	return {"mesh": st.commit() if ne + ns + nb > 0 else null, "edges": ne, "shadows": ns, "buildings": nb}


## What lies on a tile's ground (as the view's chunk draws it: a landmark's glyph, a signpost, else the wilds' decoration thinned by the
## preset), for its shadow.
func _ground_glyph(x: int, z: int, density: float) -> String:
	var d: GameDynasty = view.d
	var glyph := GameWildsSites.glyph_at(d, x, z)
	if glyph != "":
		return glyph
	if not GameRoads.post_at(d, x, z).is_empty():
		return "signpost"
	glyph = GameWilds.ground_glyph(d.seed_value, GameWorldGen.tile(d, x, z))
	if glyph != "" and density < 1.0 and float(GroundArt.mix(x, z, 4242) & 0xffff) / 65536.0 >= density:
		return ""
	return glyph


## The shadows of the town buildings whose corner is in the chunk: the body's footprint swept to the south-east by `reach` of its walls'
## height, in a few layers growing softer (light.json's shadow colour).
func _building_shadows(st: SurfaceTool, c: Vector2i) -> int:
	var bd: Dictionary = setting("marks")["building_shadow"]
	var sc: Array = GroundArt.light_data()["shadow"]["color"]
	var layers := int(bd["layers"])
	var white := overlay_uv(Vector2i(0, 0))   # (an edge cell's solid corner is never used: the shadow is drawn by its vertex colour)
	var made := 0
	for id in view.buildings:
		var rec: Dictionary = view.buildings[id]
		if rec.get("chunk", null) != c:
			continue
		var r: Rect2i = rec["rect"]
		var h := float(rec["top"]) - float(rec["base"])
		var o := Vector2(0.9, 0.45) * float(bd["reach"]) * h
		var y := float(rec["base"]) + float(setting("marks")["lift"]) * 0.5
		for i in layers:
			var g := float(bd["grow"]) * float(layers - i) / float(layers)
			var x0 := float(r.position.x) - g
			var z0 := float(r.position.y) - g
			var x1 := float(r.end.x) + g
			var z1 := float(r.end.y) + g
			var col := Color(float(sc[0]), float(sc[1]), float(sc[2]), float(bd["alpha"]) / float(layers))
			var pts := [Vector3(x0, y, z0), Vector3(x1, y, z0), Vector3(x1 + o.x, y, z0 + o.y), Vector3(x1 + o.x, y, z1 + o.y), Vector3(x0 + o.x, y, z1 + o.y), Vector3(x0, y, z1)]
			for k in range(1, 5):
				st.set_color(col)
				st.set_normal(Vector3.UP)
				for v in [pts[0], pts[k], pts[k + 1]]:
					st.set_uv(white.position + white.size * 0.5)
					st.add_vertex(v)
		made += 1
	return made


## Counts of what the marks of the chunks drawn now hold (tests): {chunks, edges, shadows, buildings}.
func marks_count() -> Dictionary:
	var out := {"chunks": 0, "edges": 0, "shadows": 0, "buildings": 0}
	for c in marks:
		var m: MeshInstance3D = marks[c]
		out["chunks"] += 1
		for k in ["edges", "shadows", "buildings"]:
			out[k] += int(m.get_meta(k, 0))
	return out


# ---------------------------------------------------------------- flat shapes on the ground

## A flat ring on the ground round `mid` (y its height) from `r0` to `r1`.
static func _annulus(st: SurfaceTool, mid: Vector3, r0: float, r1: float, segs: int, col: Color) -> void:
	for i in segs:
		var a0 := TAU * float(i) / float(segs)
		var a1 := TAU * float(i + 1) / float(segs)
		var p0 := mid + Vector3(cos(a0), 0, sin(a0)) * r0
		var p1 := mid + Vector3(cos(a0), 0, sin(a0)) * r1
		var p2 := mid + Vector3(cos(a1), 0, sin(a1)) * r1
		var p3 := mid + Vector3(cos(a1), 0, sin(a1)) * r0
		st.set_color(col)
		st.set_normal(Vector3.UP)
		for v in [p0, p1, p2, p0, p2, p3]:
			st.add_vertex(v)


static func _disc(st: SurfaceTool, mid: Vector3, r: float, segs: int, col: Color) -> void:
	for i in segs:
		var a0 := TAU * float(i) / float(segs)
		var a1 := TAU * float(i + 1) / float(segs)
		st.set_color(col)
		st.set_normal(Vector3.UP)
		for v in [mid, mid + Vector3(cos(a0), 0, sin(a0)) * r, mid + Vector3(cos(a1), 0, sin(a1)) * r]:
			st.add_vertex(v)


## A soft ellipse quad on the ground (the blob texture), `w` across and `h` deep.
static func _blob(st: SurfaceTool, mid: Vector3, w: float, h: float, col: Color) -> void:
	var v := [mid + Vector3(-w, 0, -h), mid + Vector3(w, 0, -h), mid + Vector3(w, 0, h), mid + Vector3(-w, 0, h)]
	var uv := [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]
	st.set_color(col)
	st.set_normal(Vector3.UP)
	for i in [0, 1, 2, 0, 2, 3]:
		st.set_uv(uv[i])
		st.add_vertex(v[i])


## Under every figure (not one lying in bed) and every prop: a soft shadow at its feet, as the view from above draws.
func _blobs(pr: Dictionary) -> void:
	if not bool(pr.get("blobs", true)):
		blobs.mesh = null
		blobs.set_meta("count", 0)
		return
	var bd: Dictionary = setting("blob")
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 0
	var col := Color(0, 0, 0, float(bd["alpha"]))
	var all: Array = []
	for k in view.sprites:
		all.append(view.sprites[k])
	if view.sky != null:
		for k in view.sky.props:
			all.append(view.sky.props[k])
	for s in all:
		var sp: Sprite3D = s
		if not sp.visible or sp.billboard == BaseMaterial3D.BILLBOARD_DISABLED or sp.texture == null:
			continue
		var p := sp.position
		var ground: float = view.stand_y(p.x, p.z)
		var y := p.y if p.y - ground > 0.3 else ground   # on a floor or a storey: there; a stride's bob: the ground
		var wpx := (sp.region_rect.size.x if sp.region_enabled else float(sp.texture.get_width())) * sp.pixel_size
		var r := maxf(0.2, wpx * float(bd["width"]) * 0.5)
		_blob(st, Vector3(p.x, y + float(bd["lift"]), p.z), r, r * float(bd["depth"]) * 2.0, col)
		n += 1
	blobs.mesh = st.commit() if n > 0 else null
	blobs.set_meta("count", n)


## MoveMarker's ring on the ground at its tile: a dark edge, the ring and a dot, as solid as it is (fading) and breathing as it does.
func _move_ring(m: Dictionary) -> void:
	if m.is_empty() or float(m["alpha"]) <= 0.0:
		ring.mesh = null
		ring.visible = false
		return
	ring.visible = true
	var rd: Dictionary = setting("ring")
	var t: Vector2i = m["tile"]
	var mid := Vector3(float(t.x) + 0.5, view.stand_y(float(t.x) + 0.5, float(t.y) + 0.5) + float(rd["lift"]), float(t.y) + 0.5)
	var r := MoveMarker.setting("radius_tiles") * float(m["pulse"])
	var a := float(m["alpha"])
	var c := _rgb(GameSandbox.data()["colors"]["route"])
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var w := float(rd["width"])
	var segs := int(rd["segments"])
	_annulus(st, mid, r - w * 0.5 - float(rd["edge"]), r + w * 0.5 + float(rd["edge"]), segs, Color(0, 0, 0, 0.55 * a))
	_annulus(st, mid + Vector3(0, 0.005, 0), r - w * 0.5, r + w * 0.5, segs, Color(c.r, c.g, c.b, a))
	_disc(st, mid + Vector3(0, 0.005, 0), maxf(0.04, r * 0.25), 12, Color(c.r, c.g, c.b, a))
	ring.mesh = st.commit()
	ring.set_meta("tile", t)


## The chosen companion's ring at their feet and a small square at their post, in the accent colour.
func _select(s: Dictionary) -> void:
	var sp: Sprite3D = view.sprites.get(str(s.get("key", "")))
	if s.is_empty() or sp == null:
		select.mesh = null
		select.visible = false
		return
	select.visible = true
	var sd: Dictionary = setting("select")
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var p := sp.position
	var y: float = view.stand_y(p.x, p.z) + float(setting("ring")["lift"])
	var r := float(sd["radius"])
	var w := float(sd["width"])
	_annulus(st, Vector3(p.x, y, p.z), r - w * 0.5, r + w * 0.5, int(setting("ring")["segments"]), Kit.ACCENT)
	var post: Variant = s.get("post", null)
	if post != null:
		var q: Vector2 = post
		var py: float = view.stand_y(q.x, q.y) + float(setting("ring")["lift"])
		var h := float(sd["post"]) * 0.5
		var pts := [Vector3(q.x - h, py, q.y - h), Vector3(q.x + h, py, q.y - h), Vector3(q.x + h, py, q.y + h), Vector3(q.x - h, py, q.y + h)]
		for i in 4:
			var a: Vector3 = pts[i]
			var b: Vector3 = pts[(i + 1) % 4]
			var nrm := Vector3(b.z - a.z, 0, a.x - b.x).normalized() * w * 0.5
			st.set_color(Kit.ACCENT)
			st.set_normal(Vector3.UP)
			for v in [a - nrm, b - nrm, b + nrm, a - nrm, b + nrm, a + nrm]:
				st.add_vertex(v)
	select.mesh = st.commit()
	select.set_meta("post", post)


## Each trial site's ring on the ground round its stones, green once passed, violet while open (as from above).
func _sites(list: Array) -> void:
	var key := str(list.hash()) + str(view.visible_tiles)
	if key == _sites_key:
		return
	_sites_key = key
	var sd: Dictionary = setting("site_ring")
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 0
	for t in list:
		if not view.visible_tiles.grow(4).has_point(Vector2i(int(t["x"]), int(t["z"]))):
			continue
		var mid := Vector3(float(int(t["x"])) + 0.5, 0, float(int(t["z"])) + 0.5)
		mid.y = view.stand_y(mid.x, mid.z) + float(setting("ring")["lift"])
		var col := _rgb(sd["passed"] if bool(t.get("passed", false)) else sd["open"], 0.9)
		var r := float(sd["radius"])
		_annulus(st, mid, r - float(sd["width"]) * 0.5, r + float(sd["width"]) * 0.5, int(setting("ring")["segments"]), col)
		n += 1
	sites.mesh = st.commit() if n > 0 else null
	sites.set_meta("count", n)


# ---------------------------------------------------------------- the goal

## The goal's arrow: a green point standing over its tile, seen through what stands in front of it, bobbing unless reduced motion.
func _goal(tile: Variant) -> void:
	if tile == null:
		goal.visible = false
		goal.mesh = null
		return
	goal.visible = true
	var t: Vector2i = tile
	var gd: Dictionary = setting("goal")
	var bob := 0.0 if UiSettings.reduced_motion() else sin(float(Time.get_ticks_msec()) / 1000.0 * float(gd["bob_hz"]) * TAU) * float(gd["bob"])
	var tip := Vector3(float(t.x) + 0.5, view.stand_y(float(t.x) + 0.5, float(t.y) + 0.5) + float(gd["lift"]) + bob, float(t.y) + 0.5)
	goal.mesh = arrow_mesh(tip, float(gd["size"]), Kit.good())
	goal.set_meta("tip", tip)


## A point downward at `tip`: a four-sided cone `s` wide and 1.6 `s` tall, its faces shaded, with a dark rim.
static func arrow_mesh(tip: Vector3, s: float, col: Color) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var top := tip + Vector3(0, s * 1.6, 0)
	var ring_pts := [top + Vector3(-s, 0, 0), top + Vector3(0, 0, -s), top + Vector3(s, 0, 0), top + Vector3(0, 0, s)]
	var ink := Color(0.05, 0.04, 0.08)
	for i in 4:   # the dark rim first (a little larger), then the arrow over it
		var a: Vector3 = ring_pts[i]
		var b: Vector3 = ring_pts[(i + 1) % 4]
		var ga := top + (a - top) * 1.18
		var gb := top + (b - top) * 1.18
		st.set_color(ink)
		st.set_normal(Vector3.UP)
		for v in [tip + Vector3(0, -s * 0.15, 0), ga, gb]:
			st.add_vertex(v)
	for i in 4:
		var a: Vector3 = ring_pts[i]
		var b: Vector3 = ring_pts[(i + 1) % 4]
		st.set_color(col.lightened(0.25) if i % 2 == 0 else col.darkened(0.15))
		st.set_normal(Vector3.UP)
		for v in [tip, a, b]:
			st.add_vertex(v)
	st.set_color(col.lightened(0.4))
	for v in [ring_pts[0], ring_pts[1], ring_pts[2], ring_pts[0], ring_pts[2], ring_pts[3]]:
		st.add_vertex(v)
	return st.commit()


# ---------------------------------------------------------------- loot

## Each drop lying in view as its picture standing on the ground (bobbing, blinking in its last seconds unless reduced motion), dimmed
## by the night; rare and better under a beam of their colour.
func _drops(list: Array, dim: Color, now: float, pr: Dictionary) -> void:
	var dd: Dictionary = setting("drops")
	var live := UiSettings.motion_time(1.0) > 0.0
	var secs := float(Time.get_ticks_msec()) / 1000.0
	var vt: Rect2i = view.visible_tiles
	var seen := {}
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var nb := 0
	var right: Vector3 = view.view_basis.x
	for p in list:
		var x := float(p["x"])
		var z := float(p["z"])
		if not vt.has_point(Vector2i(floori(x), floori(z))):
			continue
		var key := "drop%s" % p.get("uid", "%s,%s" % [x, z])
		seen[key] = true
		var s: Sprite3D = drop_sprites.get(key)
		if s == null:
			s = Sprite3D.new()
			s.name = key
			s.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
			s.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
			s.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
			s.shaded = false
			s.double_sided = true
			drops_root.add_child(s)
			drop_sprites[key] = s
		var col := DropArt.color_of(p)
		s.texture = Art.drop_texture(GameDrops.shape_of(p), col)
		s.pixel_size = float(dd["height"]) / 16.0
		s.offset = Vector2(0, 8)
		var bob := sin((secs * float(GameDrops.setting("bob_hz")) + float(int(p.get("uid", 0)) % 7) * 0.37) * TAU) * float(GameDrops.setting("bob_tiles")) if live else 0.0
		var ground: float = view.stand_y(x, z)
		s.position = Vector3(x, ground + float(dd["lift"]) + maxf(0.0, bob), z)
		var left := float(p.get("until", 1e9)) - now
		var blink := left < float(GameDrops.setting("fade_seconds")) and live and int(secs * 4.0) % 2 == 0
		s.modulate = Color(dim.r, dim.g, dim.b, 0.45 if blink else 1.0)
		s.alpha_cut = SpriteBase3D.ALPHA_CUT_DISABLED if blink else SpriteBase3D.ALPHA_CUT_DISCARD
		s.transparent = blink
		s.set_meta("drop", p)
		if bool(pr.get("beams", true)) and GameDrops.beams(p):
			var h := float(GameDrops.setting("beam_tiles"))
			var w := float(dd["beam_width"])
			var a := float(dd["beam_alpha"]) * (1.0 + (0.3 * sin(secs * 2.4) if live else 0.0))
			var base := Vector3(x, ground, z)
			var v := [base - right * w + Vector3.UP * h, base + right * w + Vector3.UP * h, base + right * w, base - right * w]
			var cs := [Color(0, 0, 0, 1), Color(0, 0, 0, 1), Color(col.r * a, col.g * a, col.b * a, 1.0), Color(col.r * a, col.g * a, col.b * a, 1.0)]   # added: black adds nothing, so it fades as it rises
			st.set_normal(Vector3.UP)
			for i in [0, 1, 2, 0, 2, 3]:
				st.set_color(cs[i])
				st.add_vertex(v[i])
			nb += 1
	for k in drop_sprites.keys():
		if not seen.has(k):
			(drop_sprites[k] as Node).queue_free()
			drop_sprites.erase(k)
	beams.mesh = st.commit() if nb > 0 else null
	beams.set_meta("count", nb)


# ---------------------------------------------------------------- the night's glowcaps

## At night each glowcap in view (GameNightLife.glow_in) as a small pale picture with a soft additive halo that breathes (still with
## reduced motion); none by day, upstairs or indoors.
func _caps(look: Dictionary, ground: bool) -> void:
	var list: Array = SkyLife.glow_tiles(view.d, view.visible_tiles) if ground and GameDay.is_night(view.d) else []
	var gd: Dictionary = setting("glowcaps")
	var key := "%s|%d" % [view.visible_tiles, list.hash()]
	if key != _caps_key:
		_caps_key = key
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var hs := SurfaceTool.new()
		hs.begin(Mesh.PRIMITIVE_TRIANGLES)
		var gcol := _glow_color()
		var right: Vector3 = view.view_basis.x
		var up: Vector3 = view.view_basis.y
		for g in list:
			var mid := Vector3(float(int(g["x"])) + 0.5, 0, float(int(g["z"])) + 0.6)
			mid.y = view.stand_y(mid.x, mid.z)
			view._card(st, mid, float(gd["height"]), Rect2(0, 0, 1, 1), Color.WHITE)
			var r := float(gd["halo"])
			var p := mid + Vector3.UP * float(gd["height"]) * 0.5
			var v := [p - right * r + up * r, p + right * r + up * r, p + right * r - up * r, p - right * r - up * r]
			var uv := [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]
			hs.set_color(gcol)
			hs.set_normal(-view.view_basis.z)
			for i in [0, 1, 2, 0, 2, 3]:
				hs.set_uv(uv[i])
				hs.add_vertex(v[i])
		caps.mesh = st.commit() if not list.is_empty() else null
		cap_halos.mesh = hs.commit() if not list.is_empty() else null
		caps.set_meta("count", list.size())
	var t := 0.0 if UiSettings.reduced_motion() else float(Time.get_ticks_msec()) / 1000.0
	var k := float(gd["halo_alpha"]) * float(GameNightLife.setting("glow_cap")) * (0.8 + 0.2 * sin(t * float(gd["pulse_hz"]) * TAU)) * maxf(0.3, WorldLook.night_glow(look))
	_mat_halo.albedo_color = Color(k, k, k, 1.0)


# ---------------------------------------------------------------- a festival's bunting

## The bunting across a festival's square (two rows, as from above): two poles, a sagging line and flags of the five colours hanging
## from it, dimmed by the night.
func _bunting(squares: Array, dim: Color) -> void:
	var key := "%d|%s|%s" % [squares.hash(), dim.to_html(), view.visible_tiles]
	if key == _bunting_key:
		return
	_bunting_key = key
	var bd: Dictionary = setting("bunting")
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 0
	var right := Vector3(view.view_basis.x.x, 0, view.view_basis.x.z).normalized()
	var toward: Vector3 = view.view_basis.z
	for sq in squares:
		for j in 2:
			var row := {"x": int(sq["x"]), "z": int(sq["z"]) + (-3 if j == 0 else 3), "half": 6, "shift": j}
			if not view.visible_tiles.grow(8).has_point(Vector2i(row["x"], row["z"])):
				continue
			n += _bunting_row(st, row, bd, dim, right, toward)
	bunting.mesh = st.commit() if n > 0 else null
	bunting.set_meta("rows", n)


func _bunting_row(st: SurfaceTool, row: Dictionary, bd: Dictionary, dim: Color, right: Vector3, toward: Vector3) -> int:
	var half := int(row["half"])
	var h := float(bd["height"])
	var zc := float(row["z"]) + 0.5
	var lx := float(row["x"] - half)
	var rx := float(row["x"] + half)
	var ly: float = view.stand_y(lx, zc)
	var ry: float = view.stand_y(rx, zc)
	var pole := float(bd["pole"])
	var wood := Color(0.4, 0.28, 0.16) * dim
	wood.a = 1.0
	for p in [Vector3(lx, ly, zc), Vector3(rx, ry, zc)]:
		view.box(st, p + Vector3(-pole, 0, -pole), p + Vector3(pole, h + 0.1, pole), wood, wood.darkened(0.2))
	var steps := half * 2
	var prev := Vector3(lx, ly + h, zc)
	var fw := float(bd["flag"][0])
	var fh := float(bd["flag"][1])
	var lw := float(bd["line"])
	for i in range(1, steps + 1):
		var u := float(i) / float(steps)
		var at := Vector3(lerpf(lx, rx, u), lerpf(ly, ry, u) + h - sin(u * PI) * float(bd["sag"]), zc)
		var line := Color(0.3, 0.22, 0.14) * dim
		line.a = 1.0
		var q := [prev + Vector3.UP * lw, at + Vector3.UP * lw, at - Vector3.UP * lw, prev - Vector3.UP * lw]
		st.set_color(line)
		st.set_normal(toward)
		for k in [0, 1, 2, 0, 2, 3]:
			st.add_vertex(q[k] + toward * 0.01)
		var col: Color = TownLifeArt.FLAG_COLORS[(i + int(row["shift"])) % TownLifeArt.FLAG_COLORS.size()] * dim
		col.a = 1.0
		st.set_color(col)
		for v in [at, at - Vector3(fw, 0, 0), at - Vector3(fw * 0.5, fh, 0)]:
			st.add_vertex(v + toward * 0.02)
		prev = at
	return 1


# ---------------------------------------------------------------- the dug ground below the first depth

## The cells dug below the first depth (GameMine's runs, y 1 and deeper) under the tiles in view: [Vector3i(x, y, z)], at most `max_cells`.
func deep_cells() -> Array:
	var d: GameDynasty = view.d
	var out: Array = []
	var dug: Dictionary = (d.mine.get(GameWorldGen.MINE_SITE, {}) as Dictionary).get("dug", {})
	var vt: Rect2i = view.visible_tiles.grow(2)
	var cap := int(setting("underground")["max_cells"])
	for k in dug:
		var parts := str(k).split(",")
		if parts.size() != 2:
			continue
		var x := int(parts[0])
		var z := int(parts[1])
		if not vt.has_point(Vector2i(x, z)):
			continue
		for run in dug[k]:
			for y in range(maxi(1, int(run[0])), int(run[1]) + 1):
				if out.size() >= cap:
					return out
				out.append(Vector3i(x, y, z))
	return out


## The world height of the top of a dug cell `y` (1 and deeper) under a tile: under the first depth's pit, a `cell` a depth.
func cell_top(x: int, y: int, z: int) -> float:
	var top := float(view.column(view.d.seed_value, x, z)["top"])
	return top - float(view.setting("holes")["depth"]) - float(y - 1) * float(setting("underground")["cell"])


func _underground(pr: Dictionary) -> void:
	var d: GameDynasty = view.d
	var on: bool = view.level == 0
	var cells := deep_cells() if on else []
	var key := "%d|%s|%s|%d" % [d.mine.hash(), view.visible_tiles, pr.hash(), cells.size()]
	var gk: Dictionary = setting("underground")
	var t := 0.0 if UiSettings.reduced_motion() else float(Time.get_ticks_msec()) / 1000.0
	var tw := 0.75 + 0.25 * sin(t * float(gk["twinkle_hz"]) * TAU)
	_mat_glint.albedo_color = Color(tw, tw, tw, 1.0)
	if key == _under_key:
		return
	_under_key = key
	var made := under_mesh(cells, bool(pr.get("glints", true)))
	under.mesh = made["mesh"]
	glints.mesh = made["glints_mesh"]
	under.set_meta("cells", cells.size())
	under.set_meta("faces", made["faces"])
	glints.set_meta("count", made["glints"])


## The dug cells as cut-away boxes: each cell's floor (where the cell under it is not dug) and its walls on the far side from the camera
## (where the cell beside it is not dug), in the colour of its rock layer (GameMine.layer_at), farthest first, drawn through the ground;
## and on a wall whose rock behind holds ore (GameMine.ore_at), small glints of the ore's colour. {mesh, glints_mesh, faces, glints}.
func under_mesh(cells: Array, with_glints := true) -> Dictionary:
	var d: GameDynasty = view.d
	var gk: Dictionary = setting("underground")
	var site := GameWorldGen.MINE_SITE
	var back: Vector3 = view.view_basis.z
	var sorted := cells.duplicate()
	sorted.sort_custom(func(a: Vector3i, b: Vector3i): return Vector3(a.x, -a.y, a.z).dot(back) < Vector3(b.x, -b.y, b.z).dot(back))
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var gs := SurfaceTool.new()
	gs.begin(Mesh.PRIMITIVE_TRIANGLES)
	var faces := 0
	var ng := 0
	var alpha := float(gk["alpha"])
	var cell_h := float(gk["cell"])
	var per := int(gk["glints_per_face"])
	var gsz := float(gk["glint"])
	for c in sorted:
		var cv: Vector3i = c
		var layer := str(GameMine.layer_at(cv.y)["id"])
		var base := _rgb(gk["layers"].get(layer, [0.4, 0.4, 0.4]), alpha)
		var hi := cell_top(cv.x, cv.y, cv.z)
		var lo := hi - cell_h
		if not GameMine.is_dug(d, site, cv.x, cv.y + 1, cv.z):
			view._quad(st, Vector3(cv.x, lo, cv.z), Vector3(cv.x + 1, lo, cv.z), Vector3(cv.x + 1, lo, cv.z + 1), Vector3(cv.x, lo, cv.z + 1), Vector3.UP, base.darkened(0.25))
			faces += 1
		for s in SIDES:
			var sv: Vector2i = s
			var inward := Vector3(-sv.x, 0, -sv.y)
			if inward.dot(back) <= 0.0:
				continue   # a wall between the camera and the cell: cut away
			if GameMine.is_dug(d, site, cv.x + sv.x, cv.y, cv.z + sv.y):
				continue
			var shade := 0.85 if sv.y != 0 else 1.0
			view._side(st, cv.x + sv.x, cv.z + sv.y, Vector2i(-sv.x, -sv.y), lo, hi, Color(base.r * shade, base.g * shade, base.b * shade, alpha))
			view._side(st, cv.x + sv.x, cv.z + sv.y, Vector2i(-sv.x, -sv.y), hi - float(gk["seam"]), hi, Color(base.r * 0.45, base.g * 0.45, base.b * 0.45, alpha))   # the seam at the cell's top: the depths read as steps
			faces += 1
			if not with_glints:
				continue
			var ore := GameMine.ore_at(d, site, cv.x + sv.x, cv.y, cv.z + sv.y)
			if ore == "":
				continue
			var oc := _rgb(gk["ores"].get(ore, [1.0, 1.0, 0.8]))
			var along := Vector3(absf(float(sv.y)), 0, absf(float(sv.x)))   # the wall's own direction
			var plane := Vector3(float(cv.x) + 0.5 + float(sv.x) * 0.49, 0, float(cv.z) + 0.5 + float(sv.y) * 0.49)
			for k in per:
				var hsh := GroundArt.mix(cv.x * 31 + sv.x, cv.y * 17 + k, cv.z * 13 + sv.y)
				var u := (float(hsh & 0xff) / 255.0 - 0.5) * 0.75
				var vv := float((hsh >> 8) & 0xff) / 255.0
				var p := plane + along * u + Vector3.UP * (lo + cell_h * (0.2 + vv * 0.6))
				var up := Vector3.UP * gsz * 0.5
				var side := along * gsz * 0.5
				gs.set_color(oc)
				gs.set_normal(inward)
				for v in [p - side, p + up, p + side, p - side, p + side, p - up]:
					gs.add_vertex(v)
				ng += 1
	return {"mesh": st.commit() if faces > 0 else null, "glints_mesh": gs.commit() if ng > 0 else null, "faces": faces, "glints": ng}


# ---------------------------------------------------------------- the overlay

## What is drawn over the 2.5D picture by the screen's overlay (`c`, its map at `origin`): the signposts' name tags over their posts,
## each drop's rarity word under it, and the goal's label over its arrow (or the arrow at the edge when it is out of the picture).
static func paint_overlay(screen, c: Control, origin: Vector2) -> void:
	var v = screen.view3d
	var sb: GameSandbox = screen.sb
	var d: GameDynasty = screen.app.dynasty
	var cell: float = v.px_per_unit
	var area: Vector2 = v.area
	if sb.space != "world":
		return
	if sb.storey() == 0:
		var post_h := float(v.setting("decor")["standing"].get("signpost", 1.0))
		RoadsideArt.paint_tags(c, d, sb.heir_point(), origin, area, Vector2.ZERO, cell, screen.zoom,
			func(p: Vector2) -> Vector2: return origin + v.project(p.x, p.y, v.stand_y(p.x, p.y) + post_h) - Vector2(0, 4))
		if cell >= float(GameDrops.setting("label_min_cell")) and v.extras != null:
			for k in v.extras.drop_sprites:
				var s: Sprite3D = v.extras.drop_sprites[k]
				var p: Dictionary = s.get_meta("drop")
				var at: Vector2 = origin + v.project(s.position.x, s.position.z, v.stand_y(s.position.x, s.position.z)) + Vector2(0, cell * 0.28 + 10.0)
				DropArt._label(c, DropArt.tag_of(p), at, DropArt.color_of(p), s.modulate.a)
	if v.extras != null and v.extras.goal.visible:
		var gd: Dictionary = setting("goal")
		GoalView.paint_world(c, d, origin, area, Vector2(sb.heir), cell,
			func(p: Vector2) -> Vector2: return origin + v.project(p.x, p.y, v.stand_y(p.x, p.y) + float(gd["lift"]) + float(gd["size"]) * 1.6))
	elif v.extras != null and not GoalView.current().is_empty() and not GameTravel.has_pin(d):
		GoalView.paint_world(c, d, origin, area, Vector2(sb.heir), cell, func(p: Vector2) -> Vector2: return origin + v.project(p.x, p.y, v.stand_y(p.x, p.y)))


# ---------------------------------------------------------------- the check

static func validate() -> Array:
	return problems(GameData.load_json(PATH))


## What is wrong with a block of the extras' data (the file's, or one a test makes).
static func problems(dat: Dictionary) -> Array:
	var bad: Array = []
	var f := "world3d_extras.json"
	var want := {"marks": ["lift", "builds_per_frame", "tree_shadow", "shadow_offset", "building_shadow"], "blob": ["alpha", "width", "depth", "lift"],
		"ring": ["lift", "segments", "width", "edge"], "select": ["radius", "width", "post"], "goal": ["lift", "size", "bob", "bob_hz"],
		"drops": ["height", "lift", "beam_width", "beam_alpha"], "glowcaps": ["height", "halo", "halo_alpha", "pulse_hz"],
		"bunting": ["height", "sag", "flag", "line", "pole"], "site_ring": ["radius", "width", "passed", "open"],
		"underground": ["cell", "seam", "alpha", "max_cells", "glint", "glints_per_face", "twinkle_hz", "layers", "ores"], "perf": []}
	for block in want:
		if not (dat.get(block) is Dictionary):
			bad.append("%s: %s is missing" % [f, block])
			continue
		for k in want[block]:
			if not (dat[block] as Dictionary).has(k):
				bad.append("%s: %s.%s is missing" % [f, block, k])
	if not bad.is_empty():
		return bad
	for block in ["marks", "blob", "ring", "select", "goal", "drops", "glowcaps", "bunting", "site_ring", "underground"]:
		for k in dat[block]:
			var val: Variant = dat[block][k]
			if (val is float or val is int) and float(val) < 0.0:
				bad.append("%s: %s.%s is below 0" % [f, block, k])
	if int(dat["marks"]["builds_per_frame"]) < 1:
		bad.append("%s: marks.builds_per_frame must be 1 or more" % f)
	if int(dat["ring"]["segments"]) < 8:
		bad.append("%s: ring.segments must be 8 or more" % f)
	for k in ["alpha", "width", "depth"]:
		if float(dat["blob"][k]) <= 0.0 or float(dat["blob"][k]) > 1.0:
			bad.append("%s: blob.%s must be above 0 and at most 1" % [f, k])
	var u: Dictionary = dat["underground"]
	if float(u["cell"]) <= 0.0 or float(u["alpha"]) <= 0.0 or float(u["alpha"]) > 1.0 or int(u["max_cells"]) < 1:
		bad.append("%s: underground.cell, alpha (0 to 1) and max_cells must be above 0" % f)
	for l in GameMine.data()["layers"]:
		if not _color_ok((u["layers"] as Dictionary).get(str(l["id"]))):
			bad.append("%s: underground.layers has no colour for the rock layer '%s'" % [f, l["id"]])
	for l in u["layers"]:
		if not GameMine.data()["layers"].any(func(m): return str(m["id"]) == str(l)):
			bad.append("%s: underground.layers names '%s', which is no rock layer" % [f, l])
	for o in GameMine.data()["ores"]:
		if not _color_ok((u["ores"] as Dictionary).get(str(o["material"]))):
			bad.append("%s: underground.ores has no colour for the ore '%s'" % [f, o["material"]])
	for k in ["passed", "open"]:
		if not _color_ok(dat["site_ring"][k]):
			bad.append("%s: site_ring.%s is not a colour" % [f, k])
	if not (dat["marks"]["shadow_offset"] is Array) or (dat["marks"]["shadow_offset"] as Array).size() != 2:
		bad.append("%s: marks.shadow_offset must be [x, z]" % f)
	if not (dat["bunting"]["flag"] is Array) or (dat["bunting"]["flag"] as Array).size() != 2:
		bad.append("%s: bunting.flag must be [width, height]" % f)
	for id in GraphicsSettings.ids():
		var row: Variant = (dat["perf"] as Dictionary).get(id)
		if not (row is Dictionary):
			bad.append("%s: perf has no row for the preset '%s'" % [f, id])
			continue
		for k in ["edges", "shadows", "blobs", "beams", "glints"]:
			if not ((row as Dictionary).get(k) is bool):
				bad.append("%s: perf.%s.%s must be true or false" % [f, id, k])
	return bad


static func _color_ok(v: Variant) -> bool:
	if not (v is Array) or (v as Array).size() < 3:
		return false
	for x in v:
		if not (x is float or x is int) or float(x) < 0.0 or float(x) > 1.0:
			return false
	return true
