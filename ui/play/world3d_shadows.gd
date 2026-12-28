## The shadows of the 2.5D open world (looks only): dark shapes on the ground that one shader lays along SeasonLook.cast, so they turn and
## stretch with the sun and no mesh is built again for it. Real shadow maps are the dearest thing on a phone; these are two triangles for
## what stands upright (`post`: a tree, a signpost, a person) and four for a building (`box`, its rectangle swept along the light).
extends RefCounted

const LIFT := 0.05
const BOX_LIFT := 0.02   # under a building's own floor (world3d.json buildings.floor_lift)
const TALL := 32.0       # a box's height goes in a colour channel as a share of this

const CODE := """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;
uniform vec3 cast = vec3(0.4, 0.3, 0.0);
uniform vec3 tone : source_color = vec3(0.04, 0.03, 0.09);
varying vec3 at;
varying float flat_box;
void vertex() {
	flat_box = COLOR.r;
	if (COLOR.r > 0.5) {
		vec2 by = cast.xy * COLOR.g * 32.0;
		vec2 s = vec2(by.x >= 0.0 ? 1.0 : -1.0, by.y >= 0.0 ? 1.0 : -1.0);
		int k = int(UV.x + 0.5);
		vec2 c = k == 0 ? -s : (k == 1 || k == 2 ? vec2(s.x, -s.y) : (k == 3 ? s : vec2(-s.x, s.y)));
		vec2 p = c * UV2 + (k >= 2 && k <= 4 ? by : vec2(0.0));
		VERTEX.xz += p;
		at = vec3(0.0);
	} else {
		vec2 by = cast.xy * UV2.y;
		float len = max(length(by), 0.001);
		vec2 a = by / len;
		float along = UV.y > 0.5 ? len + UV2.x : -UV2.x;
		VERTEX.xz += a * along + vec2(-a.y, a.x) * UV.x * UV2.x;
		at = vec3(UV.x, along / UV2.x, len / UV2.x);
	}
}
void fragment() {
	float k = 1.0;
	if (flat_box < 0.5) {
		float t = clamp(at.y, 0.0, at.z);
		float d = length(vec2(at.x, at.y - t));
		k = smoothstep(1.0, 0.7, d) * (1.0 - 0.4 * t / max(at.z, 0.001));
	}
	ALBEDO = tone;
	ALPHA = cast.z * k;
}
"""

static var _shader: Shader = null


static func material() -> ShaderMaterial:
	if _shader == null:
		_shader = Shader.new()
		_shader.code = CODE
	var m := ShaderMaterial.new()
	m.shader = _shader
	m.render_priority = 1   # over what lies flat on the ground
	return m


static func set_cast(m: ShaderMaterial, look: Dictionary) -> void:
	var t: Dictionary = SeasonLook.setting("threed")
	var c := SeasonLook.cast(look)
	m.set_shader_parameter("cast", Vector3(c.x, c.y, c.z * float(t["alpha"])))
	m.set_shader_parameter("tone", Color(float(t["color"][0]), float(t["color"][1]), float(t["color"][2])))


## The shadow of something upright: its foot, half its width and its height (tiles).
static func post(st: SurfaceTool, foot: Vector3, half: float, tall: float) -> void:
	st.set_color(Color(0, 0, 0))
	st.set_uv2(Vector2(half, tall))
	for c in [Vector2(-1, 0), Vector2(1, 0), Vector2(1, 1), Vector2(-1, 0), Vector2(1, 1), Vector2(-1, 1)]:
		st.set_uv(c)
		st.add_vertex(foot + Vector3(0, LIFT, 0))


## The shadow of a building: its rectangle (drawn numbers), its foot's height and how tall it is.
static func box(st: SurfaceTool, r: Rect2, base: float, tall: float) -> void:
	var m := r.get_center()
	st.set_color(Color(1.0, clampf(tall / TALL, 0.0, 1.0), 0))
	st.set_uv2(r.size * 0.5)
	for k in [0, 1, 2, 0, 2, 3, 0, 3, 4, 0, 4, 5]:
		st.set_uv(Vector2(k, 0))
		st.add_vertex(Vector3(m.x, base + BOX_LIFT, m.y))
