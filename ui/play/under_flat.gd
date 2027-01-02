## The underworld from above (the sandbox screen, when the World view is not 2.5D): a mesh for each block of its ground, made as the heir comes
## near and let go when they are far, with the light of what glows in its corners' colours and the heir's lamp worked out in the shader; and the
## list of what stands on it, which the screen draws among its figures, back to front (`standing`, `paint_thing`). UnderArt has the pictures and
## the light. Rendering only.
extends Node2D

const Land := preload("res://core/game/game_under_land.gd")
const SHADER := """
shader_type canvas_item;
render_mode unshaded;
uniform vec2 lamp;
uniform float reach = 7.5;
uniform float lamp_from = 0.25;
uniform float low = 0.1;
uniform float bend = 0.68;
uniform vec3 lamp_color = vec3(1.0, 0.9, 0.7);
varying vec2 at;
varying vec4 own;""" + UnderArt.CRACKS + """
void vertex() {
	at = VERTEX;
	own = COLOR;
}
void fragment() {
	vec4 t = texture(TEXTURE, UV);
	float l = 1.0 - smoothstep(reach * lamp_from, reach, distance(at, lamp));
	vec3 light = clamp(max(own.rgb, vec3(low)) + lamp_color * l, vec3(0.0), vec3(1.0));
	if (is_crack(own.a)) {
		COLOR = vec4(crack(t.rgb, t.rgb * pow(light, vec3(bend)), t.a < 0.9, heat_of(own.a / 0.38)), 1.0);
	} else {
		COLOR = vec4(t.rgb * pow(light, vec3(bend)) * own.a, t.a);
	}
}
"""

static var _shader: Shader

var sb: GameSandbox
var space := ""
var blocks := {}          # Vector2i -> {mesh: MeshInstance2D, things: [[row, picture, tile, own light]]}
var _again := {}          # blocks whose look has changed: made anew at the next frame, all of them, so none is missing for a moment
var made_ms := 0.0        # the longest a block has taken to make (tests)
var _mat: ShaderMaterial
var _sv := -1
var _shown_once := false


func _init() -> void:
	if _shader == null:
		_shader = Shader.new()
		_shader.code = SHADER
	_mat = ShaderMaterial.new()
	_mat.shader = _shader
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST


## One frame: the ground round the heir, put where the view is (`centre` in tiles at the middle of `area`), the lamp where the heir is drawn.
func show_view(s: GameSandbox, area: Vector2, centre: Vector2, cell: float, me: Vector2, extra: float) -> void:
	sb = s
	if space != sb.space or _sv != sb.d.seed_value:
		clear()
		space = sb.space
		_sv = sb.d.seed_value
		var lc := UnderArt.rgb(UnderArt.setting("lamp_color"))
		_mat.set_shader_parameter("lamp_color", Vector3(lc.r, lc.g, lc.b))
		_mat.set_shader_parameter("lamp_from", float(UnderArt.setting("lamp_from")))
		_mat.set_shader_parameter("low", 1.0 - float(Land.setting("dark")))
		_mat.set_shader_parameter("bend", float(UnderArt.setting("gamma")) / 2.2)
	_mat.set_shader_parameter("lamp", me)
	_mat.set_shader_parameter("reach", UnderArt.lamp_reach(extra))
	UnderArt.set_cracks(_mat, float(sb.tick))
	scale = Vector2(cell, cell)
	position = area * 0.5 - centre * cell
	var mid := Land.block_at(sb.heir.x, sb.heir.y)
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
			if not blocks.has(Vector2i(x, z)):
				due.append(Vector2i(x, z))
	due.sort_custom(func(p, q): return Vector2(p).distance_squared_to(Vector2(mid)) < Vector2(q).distance_squared_to(Vector2(mid)))
	for i in mini(int(UnderArt.setting("blocks_a_frame")) if _shown_once else due.size(), due.size()):   # (a new place is shown whole)
		_make(due[i])
	_shown_once = true


func clear() -> void:
	for b in blocks.keys():
		_drop(b)
	_again = {}
	_shown_once = false
	space = ""


## A tile's look has changed (something was gathered or dug): its block is made again at the next frame.
func redraw(t: Vector2i) -> void:
	_again[Land.block_at(t.x, t.y)] = true


func _drop(b: Vector2i) -> void:
	if blocks.has(b):
		blocks[b]["mesh"].queue_free()
		blocks.erase(b)


func _kind(x: int, z: int) -> String:
	var k := GameInterior.key(x, z)
	if sb.interior.has(k):
		return str(sb.interior[k])
	return GameUnderDig.kind_at(sb.d, Land.band_of(space), x, z)


func _make(b: Vector2i) -> void:
	var t0 := Time.get_ticks_usec()
	var band := Land.band_of(space)
	var n := int(Land.setting("block"))
	var lay := Land.layout(_sv, band)
	var own := GameUnderDig.cells(sb.d, band, b)
	var node := MeshInstance2D.new()
	node.material = _mat
	node.texture = UnderArt.texture()
	add_child(node)
	var things: Array = []
	if not own.is_empty():
		var light := UnderArt.corners(_sv, band, b)
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for k in own:
			var t := GameInterior._parse(k)
			var kind := _kind(t.x, t.y)
			var i := (t.y - b.y * n) * (n + 1) + t.x - b.x * n
			var lit := [light[i], light[i + 1], light[i + n + 2], light[i + n + 1]]
			var thing := Land.thing_of(kind)
			var pic := ""
			var shade := 1.0
			if thing == "rock":
				var south := _kind(t.x, t.y + 1)
				var face := south != "" and not south.begins_with("ub_rock")
				pic = ("face_" if face else "rock_") + Land.land_of(kind)
				shade = 1.0 if face else float(UnderArt.setting("rock_light"))
			elif thing == "house":
				pic = UnderArt.house_pic(kind, "roof")
				if not _kind(t.x, t.y + 1).begins_with("ub_house"):
					var part := UnderArt.house_part((lay["houses"] as Array).filter(func(h): return (h as Rect2i).has_point(t)), t.x)
					pic = UnderArt.house_pic(kind, part)
					if part != "wall":
						lit = [Color.WHITE, Color.WHITE, Color.WHITE, Color.WHITE]
			else:
				pic = UnderArt.ground_of(kind, t.x, t.y)
				if thing == "lava":
					lit = [Color.WHITE, Color.WHITE, Color.WHITE, Color.WHITE]
				if GameUnderHeat.is_vent(kind):
					var phase := GameUnderHeat.phase(_sv, band, t.x, t.y)
					shade = UnderArt.crack_alpha(phase, false)
					things.append([float(t.y) + 0.6, "vent_flame", t, Color.WHITE, phase])
				var on := UnderArt.thing_on(kind, t.x, t.y, lay["by_at"].get(t, {}))
				if on != "":
					things.append([float(t.y) + (0.05 if thing == "way" else 0.6), on, t, UnderArt.bright((lit[0] + lit[1] + lit[2] + lit[3]) * 0.25, on)])
			_tile(st, t, pic, lit, shade)
			var ore := GameUnderDig.seam_at(_sv, band, t.x, t.y) if thing == "rock" else ""
			if ore != "":   # ore shows in the rock
				_tile(st, t, "seam_" + ore, lit, shade)
		node.mesh = st.commit()
	blocks[b] = {"mesh": node, "things": things}
	made_ms = maxf(made_ms, float(Time.get_ticks_usec() - t0) / 1000.0)


func _tile(st: SurfaceTool, t: Vector2i, pic: String, lit: Array, shade: float) -> void:
	var r := UnderArt.uv(pic)
	var at := [Vector2(t), Vector2(t.x + 1, t.y), Vector2(t.x + 1, t.y + 1), Vector2(t.x, t.y + 1)]
	var uv := [r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]
	for q in [0, 1, 2, 0, 2, 3]:
		var c: Color = lit[q]
		st.set_color(Color(c.r, c.g, c.b, shade))
		st.set_uv(uv[q])
		st.add_vertex(Vector3(at[q].x, at[q].y, 0.0))


## What stands on the ground in `box` (tiles): [[row, "thing", [row, picture, tile, own light]]] for the screen's list of figures.
func standing(box: Rect2) -> Array:
	var out: Array = []
	for b in blocks:
		for it in blocks[b]["things"]:
			if box.has_point(Vector2(it[2])) and (it.size() < 5 or GameUnderHeat.state(GameUnderHeat.turn(float(sb.tick), float(it[4]))) == "burst"):   # (a flame is there while its crack bursts)
				out.append([it[0], "thing", it])
	return out


## Draws one standing thing: its foot on the lower part of its tile (a flat one lies in the middle of it).
static func paint_thing(c: CanvasItem, item: Array, origin: Vector2, area: Vector2, centre: Vector2, cell: float, me: Vector2, extra: float) -> void:
	var pic := str(item[1])
	var r := UnderArt.rect(pic)
	var sz := r.size * cell / float(UnderArt.PX)
	var mid := Vector2(item[2]) + Vector2(0.5, 0.5)
	var low := 0.72 if bool(UnderArt.data()["sprites"].get(pic, {}).get("flat", false)) else (0.55 if pic.begins_with("way_") else 0.88)
	var foot := origin + (Vector2(item[2]) + Vector2(0.5, low) - centre) * cell + area * 0.5
	c.draw_texture_rect_region(UnderArt.texture(), Rect2((foot - Vector2(sz.x * 0.5, sz.y)).round(), sz), r, UnderArt.lit(item[3], mid.distance_to(me), extra))
