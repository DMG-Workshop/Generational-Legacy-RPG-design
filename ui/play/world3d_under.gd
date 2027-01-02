## The underworld in the 2.5D world view (World3DView.set_room makes one for a space of GameUnderLand; the sandbox screen calls `update` each
## frame). The ground is a mesh for each block of it (GameUnderLand's blocks), made once as the heir comes near, the nearest first and a few a
## frame, and let go when they are far: rock as blocks `wall_tiles` tall (cut to `stub_tiles` where they stand between the camera and open
## ground), the lands' ground, water and fire, the dwarves' houses, and all that stands down there as upright pictures (UnderArt's, the same as
## from above). What glows is in the corners' colours; the heir's lamp is worked out in the shader, so a step makes nothing anew.
##
## Rendering only: it reads the sandbox's cells and draws; it never changes anything and draws no die.
extends Node3D

const Land := preload("res://core/game/game_under_land.gd")
const SIDES := [Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0)]
const SHADER := """
shader_type spatial;
render_mode unshaded, cull_disabled;
uniform sampler2D pictures : source_color, filter_nearest;
uniform vec2 lamp;
uniform float reach = 7.5;
uniform float lamp_from = 0.25;
uniform float low = 0.1;
uniform float bend = 1.5;
uniform vec3 lamp_color = vec3(1.0, 0.9, 0.7);
varying vec3 at;""" + UnderArt.CRACKS + """
void vertex() {
	at = VERTEX;
}
void fragment() {
	vec4 t = texture(pictures, UV);
	if (t.a < 0.5 || (is_flame(COLOR.a) && heat_of((COLOR.a - 0.4) / 0.38) < 1.5)) {
		discard;
	}
	float l = 1.0 - smoothstep(reach * lamp_from, reach, distance(at.xz, lamp));
	vec3 light = clamp(max(COLOR.rgb, vec3(low)) + lamp_color * l, vec3(0.0), vec3(1.0));
	ALBEDO = t.rgb * pow(light, vec3(bend)) * COLOR.a;
	if (is_crack(COLOR.a)) {
		ALBEDO = crack(t.rgb, t.rgb * pow(light, vec3(bend)), t.a < 0.9, heat_of(COLOR.a / 0.38));
	} else if (is_flame(COLOR.a)) {
		ALBEDO = t.rgb;
	}
}
"""

static var _shader: Shader

var view                        # the World3DView this belongs to
var space := ""
var band := ""
var seed_value := 0
var cells := {}                 # the sandbox's window of the ground
var solids := {}                # what a click's ray meets: {Vector2i: [Vector3(lo, hi, 0)]}, shared with the view
var faces := {"floor": 0, "wall": 0, "thing": 0}
var blocks := {}                # Vector2i -> {mesh: MeshInstance3D, solids: [Vector2i], sig}
var heir_at := Vector2.ZERO
var beat := 0.0                 # the sandbox's tick, which the cracks that burst go by
var light_extra := 0.0          # how much farther the lamp reaches (a spell's light, GameFieldSpells), in tiles
var _again := {}                # blocks whose look has changed: made anew at the next frame, all of them, so none is missing for a moment
var made_ms := 0.0              # the longest a block has taken to make (tests)
var _mat: ShaderMaterial
var _shown_once := false

const SEAM := 0.015   # tiles: how far ore is drawn before the rock it is in
const TIE := 0.002   # tiles (as World3DView.TIE)


## World3DView.set_room's builder: {node (this), solids, faces}.
static func build(v, id: String, grid: Dictionary) -> Dictionary:
	var n = new()
	n.name = "Room"
	n.setup(v, id, grid)
	return {"node": n, "solids": n.solids, "faces": n.faces}


func setup(v, id: String, grid: Dictionary) -> void:
	view = v
	space = id
	band = Land.band_of(id)
	seed_value = v.d.seed_value
	cells = grid
	if _shader == null:
		_shader = Shader.new()
		_shader.code = SHADER
	_mat = ShaderMaterial.new()
	_mat.shader = _shader
	_mat.set_shader_parameter("pictures", UnderArt.texture())
	_mat.set_shader_parameter("lamp_from", float(UnderArt.setting("lamp_from")))
	_mat.set_shader_parameter("low", 1.0 - float(Land.setting("dark")))
	_mat.set_shader_parameter("bend", float(UnderArt.setting("gamma")))
	var lc := UnderArt.rgb(UnderArt.setting("lamp_color"))
	_mat.set_shader_parameter("lamp_color", Vector3(lc.r, lc.g, lc.b))


## One frame: the window of ground as it is now, the heir's tile and where they are drawn (the lamp follows that).
func update(grid: Dictionary, tile: Vector2i, drawn_at: Vector2) -> void:
	cells = grid
	view.room_cells = grid   # (what a click finds)
	heir_at = drawn_at
	_mat.set_shader_parameter("lamp", drawn_at)
	_mat.set_shader_parameter("reach", UnderArt.lamp_reach(light_extra))
	UnderArt.set_cracks(_mat, beat)
	var mid := Land.block_at(tile.x, tile.y)
	var r := int(Land.setting("radius_blocks"))
	for b in blocks.keys():
		if maxi(absi(b.x - mid.x), absi(b.y - mid.y)) > r:
			_drop(b)
	for b in _again:
		if maxi(absi(b.x - mid.x), absi(b.y - mid.y)) <= r:
			_drop(b)
			_make(b)
	_again = {}
	var due: Array = []
	for z in range(mid.y - r, mid.y + r + 1):
		for x in range(mid.x - r, mid.x + r + 1):
			var b := Vector2i(x, z)
			if not blocks.has(b):
				due.append(b)
	due.sort_custom(func(p, q): return Vector2(p).distance_squared_to(Vector2(mid)) < Vector2(q).distance_squared_to(Vector2(mid)))
	var most := int(UnderArt.setting("blocks_a_frame")) if _shown_once else due.size()   # (a new place is shown whole)
	for i in mini(most, due.size()):
		_make(due[i])
	_shown_once = true


## The view has turned, or everything is to be made anew.
func rebuild() -> void:
	for b in blocks.keys():
		_drop(b)
	_shown_once = false


## A tile's look has changed (something was gathered or dug): its block is made again at the next frame.
func redraw(t: Vector2i) -> void:
	_again[Land.block_at(t.x, t.y)] = true


func _drop(b: Vector2i) -> void:
	if not blocks.has(b):
		return
	for t in blocks[b]["solids"]:
		solids.erase(t)
	blocks[b]["mesh"].queue_free()
	blocks.erase(b)


func _kind(x: int, z: int) -> String:
	var k := GameInterior.key(x, z)
	if cells.has(k):
		return str(cells[k])
	return GameUnderDig.kind_at(view.d, band, x, z)


## Rock, or nothing (deeper in the rock, never seen).
func _is_rock(x: int, z: int) -> bool:
	var k := _kind(x, z)
	return k == "" or k.begins_with("ub_rock")


func _cut(x: int, z: int, to: Vector2i) -> bool:
	return not _is_rock(x, z - to.y) or not _is_rock(x - to.x, z) or not _is_rock(x - to.x, z - to.y)


func _make(b: Vector2i) -> void:
	var t0 := Time.get_ticks_usec()
	var n := int(Land.setting("block"))
	var own := GameUnderDig.cells(view.d, band, b)
	var mesh := MeshInstance3D.new()
	mesh.material_override = _mat
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mesh)
	var held: Array = []
	if not own.is_empty():
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var lay := Land.layout(seed_value, band)
		var light := UnderArt.corners(seed_value, band, b)
		var to: Vector2i = view.camera_side()
		var wall := float(UnderArt.setting("wall_tiles"))
		var stub := float(UnderArt.setting("stub_tiles"))
		for k in own:
			var t := GameInterior._parse(k)
			var kind := _kind(t.x, t.y)
			var i := (t.y - b.y * n) * (n + 1) + t.x - b.x * n
			var lit := [light[i], light[i + 1], light[i + n + 2], light[i + n + 1]]   # north-west, north-east, south-east, south-west
			var thing := Land.thing_of(kind)
			if thing == "rock":
				_box(st, t, stub if _cut(t.x, t.y, to) else wall, "rock_" + Land.land_of(kind), "face_" + Land.land_of(kind), lit, func(x: int, z: int) -> float:
					if not _is_rock(x, z):
						return 0.0
					return stub if _cut(x, z, to) else wall, GameUnderDig.seam_at(seed_value, band, t.x, t.y))
				solids[t] = [Vector3(0.0, stub if _cut(t.x, t.y, to) else wall, 0.0)]
				held.append(t)
				faces["wall"] += 1
			elif thing == "house":
				_house(st, t, lay, lit, kind)
				held.append(t)
			else:
				var flat := UnderArt.uv(UnderArt.ground_of(kind, t.x, t.y))
				var crack := GameUnderHeat.phase(seed_value, band, t.x, t.y) if GameUnderHeat.is_vent(kind) else -1.0
				var y := -0.08 if thing in ["water", "lava"] else 0.0
				_quad(st, [Vector3(t.x, y, t.y), Vector3(t.x + 1, y, t.y), Vector3(t.x + 1, y, t.y + 1), Vector3(t.x, y, t.y + 1)], flat, lit if thing != "lava" else [Color.WHITE, Color.WHITE, Color.WHITE, Color.WHITE], UnderArt.crack_alpha(crack, false) if crack >= 0.0 else 1.0)
				if crack >= 0.0:
					_card(st, t, "vent_flame", Color.WHITE, to, 0.0, UnderArt.crack_alpha(crack, true))
				faces["floor"] += 1
				var spot: Dictionary = lay["by_at"].get(t, {})
				var pic := UnderArt.thing_on(kind, t.x, t.y, spot)
				if pic != "":
					_card(st, t, pic, (lit[0] + lit[1] + lit[2] + lit[3]) * 0.25, to, 0.0 if thing != "way" else (0.47 if spot.has("cut") else 0.62))
					if thing != "way":
						solids[t] = [Vector3(0.0, 0.8, 0.0)]
						held.append(t)
					faces["thing"] += 1
		mesh.mesh = st.commit()
	blocks[b] = {"mesh": mesh, "solids": held}
	made_ms = maxf(made_ms, float(Time.get_ticks_usec() - t0) / 1000.0)


## A quad (its corners round, the first at the picture's top left) with a colour of light for each corner.
func _quad(st: SurfaceTool, v: Array, r: Rect2, lit: Array, shade: float) -> void:
	var uv := [r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]
	for i in [0, 1, 2, 0, 2, 3]:
		var c: Color = lit[i]
		st.set_color(Color(c.r, c.g, c.b, shade))
		st.set_uv(uv[i])
		st.add_vertex(v[i])


## A block of rock `h` tall: its top, and its sides where the next cell is lower (`tall` says how tall a cell is). `ore` shows on them all.
func _box(st: SurfaceTool, t: Vector2i, h: float, top: String, side: String, lit: Array, tall: Callable, ore: String) -> void:
	var x := float(t.x)
	var z := float(t.y)
	_quad(st, [Vector3(x, h, z), Vector3(x + 1, h, z), Vector3(x + 1, h, z + 1), Vector3(x, h, z + 1)], UnderArt.uv(top), lit, float(UnderArt.setting("rock_light")))
	var o := UnderArt.uv("seam_" + ore) if ore != "" else Rect2()
	if ore != "":
		_quad(st, [Vector3(x, h + SEAM, z), Vector3(x + 1, h + SEAM, z), Vector3(x + 1, h + SEAM, z + 1), Vector3(x, h + SEAM, z + 1)], o, lit, float(UnderArt.setting("rock_light")))
	var r := UnderArt.uv(side)
	for s in SIDES:
		var low: float = tall.call(t.x + s.x, t.y + s.y)
		if low >= h - 0.001:
			continue
		_sides(st, t, s, low, h, r, lit)
		if ore != "":
			_sides(st, t, s, low, h, o, lit, SEAM)


func _sides(st: SurfaceTool, t: Vector2i, s: Vector2i, low: float, h: float, r: Rect2, lit: Array, out: float = 0.0) -> void:
	var a := Vector2(t)
	var ends: Array   # the side's two lower corners, left and right as one looks at it, and which corners' light they have
	match s:
		Vector2i(0, 1):
			ends = [a + Vector2(0, 1), a + Vector2(1, 1), 3, 2]
		Vector2i(0, -1):
			ends = [a + Vector2(1, 0), a, 1, 0]
		Vector2i(1, 0):
			ends = [a + Vector2(1, 1), a + Vector2(1, 0), 2, 1]
		_:
			ends = [a, a + Vector2(0, 1), 0, 3]
	if out > 0.0:   # (a hair before the rock itself)
		ends[0] += Vector2(s) * out
		ends[1] += Vector2(s) * out
	var y0 := low
	while y0 < h - 0.001:
		var y1 := minf(h, floorf(y0) + 1.0)
		var part := Rect2(Vector2(r.position.x, r.position.y + r.size.y * (1.0 - (y1 - floorf(y0)))), Vector2(r.size.x, r.size.y * (y1 - y0)))
		_quad(st, [Vector3(ends[0].x, y1, ends[0].y), Vector3(ends[1].x, y1, ends[1].y), Vector3(ends[1].x, y0, ends[1].y), Vector3(ends[0].x, y0, ends[0].y)], part,
			[lit[ends[2]], lit[ends[3]], lit[ends[3]], lit[ends[2]]], 1.0 if s.x == 0 else 0.86)
		y0 = y1


## A tile of a house, as its land builds (UnderArt.house_pic): walls with windows, a door in the middle of the south side, a flat roof.
func _house(st: SurfaceTool, t: Vector2i, lay: Dictionary, lit: Array, kind: String) -> void:
	var h := float(UnderArt.setting("house_tiles"))
	var of: Array = (lay["houses"] as Array).filter(func(r): return (r as Rect2i).has_point(t))
	var x := float(t.x)
	var z := float(t.y)
	_quad(st, [Vector3(x, h, z), Vector3(x + 1, h, z), Vector3(x + 1, h, z + 1), Vector3(x, h, z + 1)], UnderArt.uv(UnderArt.house_pic(kind, "roof")), lit, 0.9)
	for s in SIDES:
		if of.is_empty() or (of[0] as Rect2i).has_point(t + s):
			continue
		var part := UnderArt.house_part(of, t.x) if s.y != 0 else "window"
		if s.y < 0 and part == "door":
			part = "wall"
		_sides(st, t, s, 0.0, 1.0, UnderArt.uv(UnderArt.house_pic(kind, part)), [Color.WHITE, Color.WHITE, Color.WHITE, Color.WHITE] if part != "wall" else lit)
		_sides(st, t, s, 1.0, h, UnderArt.uv(UnderArt.house_pic(kind, "wall")), lit)
	solids[t] = [Vector3(0.0, h, 0.0)]
	faces["wall"] += 1


## A standing thing: its picture upright across the camera's sight (a flat one lies on the ground); a way stands `back` tiles behind whoever is on it
## (one cut in the rock no further than the rock).
func _card(st: SurfaceTool, t: Vector2i, pic: String, own: Color, to: Vector2i, back: float, shade: float = 1.0) -> void:
	var spec: Dictionary = UnderArt.data()["sprites"].get(pic, {})
	var size := UnderArt.rect(pic).size / float(UnderArt.PX)
	var lit := UnderArt.bright(own, pic)
	var all := [lit, lit, lit, lit]
	var mid := Vector3(float(t.x) + 0.5, 0.0, float(t.y) + 0.5)
	if bool(spec.get("flat", false)):
		var w := size.x * 0.5
		var d := size.x * 0.32
		_quad(st, [mid + Vector3(-w, 0.03, -d), mid + Vector3(w, 0.03, -d), mid + Vector3(w, 0.03, d), mid + Vector3(-w, 0.03, d)], UnderArt.uv(pic), all, 1.0)
		return
	size *= float(UnderArt.setting("card_scale"))
	var toward := Vector3(float(to.x), 0.0, float(to.y)).normalized()
	var right := Vector3(toward.z, 0.0, -toward.x) * size.x * 0.5
	mid -= toward * back
	# Things side by side across the view stand in one plane: a hair apart along the camera's sight (so none moves on the screen), and the same one is over the
	# other every time, whatever was made first.
	mid += (view.camera as Camera3D).basis.z * TIE * float(posmod(t.x, 8))
	var up := Vector3(0.0, size.y, 0.0)
	_quad(st, [mid - right + up, mid + right + up, mid + right, mid - right], UnderArt.uv(pic), all, shade)


## How a figure standing on a cell is tinted: the ground's own light and the lamp's.
func tint_at(x: int, z: int) -> Color:
	return UnderArt.tint(seed_value, band, x, z, heir_at, light_extra)


## Whether a cell is drawn (a figure on it is shown).
func shows(x: int, z: int) -> bool:
	return blocks.has(Land.block_at(x, z))
