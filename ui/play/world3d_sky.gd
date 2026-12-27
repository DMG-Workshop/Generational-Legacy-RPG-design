## The 2.5D world view's life over the ground (batch 3; ui/play/world3d_view.gd makes one as its child "Sky"): the night's lights, the
## weather, the fog, the smoke pot's cloud, the footprints in snow and the props that stand on the ground. All numbers are
## data/art/world3d.json; the light sources are light.json's (WorldLook's, so both views shine from the same places).
##
## - **Lights.** At night (WorldLook.night_glow of the sun) every source in view, the glyphs that shine (each chunk's `glows`), the
##   family's hearths and anvils, the town buildings' fronts (light.json `glow.buildings`), a lit waygate (GateArt.glow_sources) and
##   what the screen hands over (`extra_glows`: the camp fire, a festival's fire), is a soft additive halo (`Halos`, one mesh), and the
##   nearest `light_cap` of them (the preset's, `World3DView.perf`) are real OmniLight3Ds too (`Light0`...), flickering a little (still
##   with reduced motion). By day there are none. The cap and the switch are data, so a phone can draw halos only.
## - **Weather.** Rain or snow (GameDay.look `precip`) is a CPUParticles3D sheet (`Rain` or `Snow`) falling round the camera's focus;
##   none with reduced motion, indoors, or with the preset's weather off (WorldLook.weather_shows is the same rule from above). Fog is
##   the environment's depth fog.
## - **Smoke, prints, props.** The smoke pot's cloud is soft billboards over its radius (WorldLook.smoke_puff, the same puffs as from
##   above); snow's footprints (GameSandbox.prints) are dark marks on the ground; the props (`set_props`) are Sprite3D pictures
##   standing on the ground (a caravan, the camp, a stall, a trial site's stones and master, a waygate, a dungeon's entrance).
##
## Rendering only: it reads the dynasty and draws, never changes it, draws no die.
extends Node3D

const UiSettings := preload("res://ui/play/ui_settings.gd")

var view   # the World3DView this belongs to
var halo: MeshInstance3D
var smoke: MeshInstance3D
var marks: MeshInstance3D       # the footprints
var precip_node: CPUParticles3D = null
var precip := ""                # the weather drawn ("" none)
var lights: Array = []          # the OmniLight3D pool
var props := {}                 # prop key -> Sprite3D
var props_root: Node3D
var extra_glows: Array = []     # [{pos: Vector2 (tiles), spec}] the screen hands over (the camp fire)
var cloud: Dictionary = {}      # the smoke pot's cloud: {pos: Vector2, radius, puffs, fade}, {} for none
var prints: Array = []          # GameSandbox.prints
var now := 0.0                  # the world clock's seconds, for the prints' age
var night := 0.0                # how strongly the lights shine now (0 by day)
var _halo_mat: StandardMaterial3D
var _halo_key := ""
var _halo_n := 0
var _sources: Array = []
var _src_key := ""
var _marks_key := ""
var _lit := 0


## The render origin moved: what was built relative to the old one is built again.
func invalidate() -> void:
	_src_key = ""
	_halo_key = ""
	_marks_key = ""


func _rgb(v: Variant, alpha := 1.0) -> Color:
	var a: Array = v
	return Color(float(a[0]), float(a[1]), float(a[2]), alpha)


func setup(v) -> void:
	view = v
	halo = MeshInstance3D.new()
	halo.name = "Halos"
	_halo_mat = StandardMaterial3D.new()
	_halo_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_halo_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_halo_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_halo_mat.vertex_color_use_as_albedo = true
	_halo_mat.albedo_texture = GroundArt.glow_texture()
	_halo_mat.no_depth_test = false
	_halo_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	halo.material_override = _halo_mat
	halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(halo)
	smoke = MeshInstance3D.new()
	smoke.name = "Smoke"
	var sm := StandardMaterial3D.new()
	sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sm.vertex_color_use_as_albedo = true
	sm.albedo_texture = GroundArt.glow_texture()
	sm.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	smoke.material_override = sm
	add_child(smoke)
	marks = MeshInstance3D.new()
	marks.name = "Prints"
	var mm := StandardMaterial3D.new()
	mm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mm.vertex_color_use_as_albedo = true
	marks.material_override = mm
	add_child(marks)
	props_root = Node3D.new()
	props_root.name = "Props"
	add_child(props_root)


func _setting(key: String) -> Variant:
	return view.setting(key)


## One frame: the lights by the hour, the weather and fog by the sky, the smoke and the footprints.
func update(look: Dictionary, _dt: float) -> void:
	var outdoors: bool = view.indoor == ""
	night = WorldLook.night_glow(look) if outdoors and look.has("sun") else 0.0
	_glow()
	_weather(look, outdoors)
	_fog(look, outdoors)
	_smoke(look, outdoors)
	_marks(outdoors)
	props_root.visible = true


# ---------------------------------------------------------------- lights

## Every light source in (and a little round) what the camera sees: [{pos: Vector3, spec}].
func sources() -> Array:
	if view.indoor != "":
		return []
	var vt: Rect2i = view.visible_tiles.grow(4)
	var key := "%s|%d|%d|%d|%d|%s" % [vt, view.chunks.size(), view.builds, view.d.built.hash(), extra_glows.hash(), view.org]
	if key == _src_key:
		return _sources
	_src_key = key
	var out: Array = []
	var gl: Dictionary = GroundArt.light_data()["glow"]
	for c in view.chunks:
		for g in (view.chunks[c] as Node3D).get_meta("glows", []):
			var p: Vector2 = g["pos"]   # (the chunk's glows are the world's tiles; every `pos` here is drawn relative to the render origin)
			if vt.has_point(Vector2i(floori(p.x), floori(p.y))):
				out.append({"pos": view.to_local(Vector3(p.x, float(g["y"]) + 0.3, p.y)), "spec": g["spec"]})
	for k in view.d.built:   # the family's hearths and anvils
		var cell: Variant = GameBuild.parse(str(k))
		if cell == null or (cell as Vector3i).y != GameBuild.SURFACE:
			continue
		var spec: Variant = gl["tiles"].get(str(view.d.built[k]), null)
		var cv: Vector3i = cell
		if spec != null and vt.has_point(Vector2i(cv.x, cv.z)):
			out.append({"pos": view.to_local(Vector3(float(cv.x) + 0.5, view.stand_y(float(cv.x) + 0.5, float(cv.z) + 0.5) + 0.6, float(cv.z) + 0.5)), "spec": spec})
	for g in GateArt.glow_sources(view.d, vt):   # a lit waygate
		var gp: Vector2 = g["pos"]
		out.append({"pos": view.to_local(Vector3(gp.x, view.stand_y(gp.x, gp.y) + 1.5, gp.y)), "spec": g["spec"]})
	for id in view.buildings:   # the town's lit windows and doors, before each building's front
		var rec: Dictionary = view.buildings[id]
		var r: Rect2i = rec["rect"]
		if not r.intersects(vt) or str(rec.get("kind", "")) == "board":
			continue
		var spec: Dictionary = gl["buildings"].get(str(rec.get("kind", "")), gl["buildings"]["default"])
		out.append({"pos": view.to_local(Vector3(float(r.position.x) + float(spec["at"][0]) * float(r.size.x), float(rec["base"]) + 1.0, float(r.end.y) + 0.4)), "spec": spec})
	for g in extra_glows:   # the camp fire and the like
		var ep: Vector2 = g["pos"]
		out.append({"pos": view.to_local(Vector3(ep.x, view.stand_y(ep.x, ep.y) + 0.4, ep.y)), "spec": g["spec"]})
	_sources = out
	return out


## How many real lights shine now (tests, the debug line).
func lights_on() -> int:
	return _lit


## How many halos are drawn now.
func halos() -> int:
	return _halo_n if halo.visible else 0


func _glow() -> void:
	var src := sources() if night > 0.0 else []
	var ld: Dictionary = _setting("lights")
	# the halos: one mesh of quads turned to the camera, built again only when the sources change
	halo.visible = night > 0.0 and not src.is_empty()
	if halo.visible:
		var key := "%s|%s" % [_src_key, view.turned_deg]
		if key != _halo_key:
			_halo_key = key
			var st := SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			var right: Vector3 = view.view_basis.x
			var up: Vector3 = view.view_basis.y
			for s in src:
				var spec: Dictionary = s["spec"]
				var r := float(spec["radius"]) * float(ld["halo_tiles"]) / 4.0
				var c := _rgb(spec["color"]) * float(spec["strength"])
				c.a = 1.0
				var p: Vector3 = s["pos"]
				var v := [p - right * r + up * r, p + right * r + up * r, p + right * r - up * r, p - right * r - up * r]
				var uv := [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]
				st.set_color(c)
				st.set_normal(-view.view_basis.z)
				for i in [0, 1, 2, 0, 2, 3]:
					st.set_uv(uv[i])
					st.add_vertex(v[i])
			_halo_n = src.size()
			halo.mesh = st.commit() if not src.is_empty() else null
		var k := night * float(ld["halo_alpha"])
		_halo_mat.albedo_color = Color(k, k, k, 1.0)
	# the real lights: the nearest `light_cap`
	var cap := int(view._perf.get("light_cap", 0)) if bool(view._perf.get("lights", false)) else 0
	var near: Array = []
	if cap > 0 and night > 0.0:
		var f: Vector3 = view.focus
		near = src.duplicate()
		near.sort_custom(func(a, b): return (a["pos"] as Vector3).distance_squared_to(f) < (b["pos"] as Vector3).distance_squared_to(f))
		near = near.slice(0, cap)
	while lights.size() < near.size():
		var o := OmniLight3D.new()
		o.name = "Light%d" % lights.size()
		o.shadow_enabled = false
		add_child(o)
		lights.append(o)
	var t := WorldLook.clock()
	_lit = 0
	for i in lights.size():
		var o: OmniLight3D = lights[i]
		if i >= near.size():
			o.visible = false
			continue
		var spec: Dictionary = near[i]["spec"]
		var p: Vector3 = near[i]["pos"]
		var phase := float(GroundArt.mix(int(p.x * 2.0), int(p.z * 2.0)) % 628) / 100.0
		o.visible = true
		o.position = p + Vector3.UP * (float(ld["height"]) - 0.3)
		o.light_color = _rgb(spec["color"])
		o.light_energy = float(spec["strength"]) * float(ld["energy"]) * night * (1.0 + float(ld["flicker"]) * sin(t * 9.0 + phase))
		o.omni_range = float(spec["radius"]) * float(ld["range_mult"])
		_lit += 1


# ---------------------------------------------------------------- weather and fog

## The weather drawn now: "rain", "snow" or "" (none with reduced motion, indoors, or the preset's weather off).
func weather_wanted(look: Dictionary, outdoors: bool) -> String:
	if not outdoors or not look.has("precip") or not bool(view._perf.get("weather", false)) or not WorldLook.weather_shows(look):
		return ""
	var p := str(look["precip"])
	return p if (_setting("weather") as Dictionary).has(p) else ""


func _weather(look: Dictionary, outdoors: bool) -> void:
	var want := weather_wanted(look, outdoors)
	if want != precip:
		if precip_node != null:
			precip_node.queue_free()
			precip_node = null
		precip = want
		if want != "":
			precip_node = _make_precip(want, str(look.get("weather", want)))
			add_child(precip_node)
	if precip_node != null:
		var f: Vector3 = view.focus
		precip_node.position = Vector3(f.x, f.y + float(_setting("weather")["height"]), f.z)


func _make_precip(kind: String, weather: String) -> CPUParticles3D:
	var wd: Dictionary = _setting("weather")
	var w: Dictionary = wd[kind]
	var p := CPUParticles3D.new()
	p.name = kind.capitalize()
	var intensity := float(WorldLook.data()["weather"]["intensity"].get(weather, 1.0))
	p.amount = maxi(1, int(round(float(w["amount"]) * intensity)))
	var speed := float(w["speed"])
	var life := float(wd["height"]) / speed * 1.15
	p.lifetime = life
	p.preprocess = life
	p.local_coords = false
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	var r := float(wd["radius"])
	p.emission_box_extents = Vector3(r, 0.5, r)
	p.direction = Vector3(float(w["slant"]), -1.0, float(w["slant"]) * 0.5).normalized()
	p.spread = 3.0 if kind == "rain" else 18.0
	p.gravity = Vector3.ZERO
	p.initial_velocity_min = speed * 0.85
	p.initial_velocity_max = speed * 1.15
	var q := QuadMesh.new()
	q.size = Vector2(float(w["size"][0]), float(w["size"][1]))
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = _rgb(w["color"], float(w["color"][3]))
	m.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y if kind == "rain" else BaseMaterial3D.BILLBOARD_ENABLED
	q.material = m
	p.mesh = q
	return p


func _fog(look: Dictionary, outdoors: bool) -> void:
	var env: Environment = view.env
	var f := float(look.get("fog", 0.0)) if outdoors else 0.0
	env.fog_enabled = f > 0.0
	if f <= 0.0:
		return
	var fd: Dictionary = _setting("fog")
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_light_color = WorldLook.fog_color(look)   # lit as the world is: a dark mist at night, never a pale wall
	env.fog_light_energy = 1.0
	env.fog_density = clampf(f * float(fd["density"]), 0.0, 1.0)
	env.fog_depth_begin = float(_setting("distance")) + float(fd["depth_begin"])
	env.fog_depth_end = float(_setting("distance")) + float(fd["depth_end"])
	env.fog_sky_affect = 0.0


# ---------------------------------------------------------------- smoke and footprints

func _smoke(look: Dictionary, outdoors: bool) -> void:
	if cloud.is_empty() or not outdoors:
		smoke.mesh = null
		smoke.visible = false
		return
	smoke.visible = true
	var sd: Dictionary = _setting("smoke")
	var t := WorldLook.clock()
	var mid: Vector2 = cloud["pos"]
	var radius := float(cloud["radius"])
	var n := int(cloud["puffs"])
	var strength := clampf(float(cloud.get("fade", 1.0)) * 5.0, 0.0, 1.0)
	var lit := 0.45 + 0.55 * clampf(float(look.get("light", 1.0)), 0.0, 1.0)
	var col := _rgb(sd["color"]) * lit
	var right: Vector3 = view.view_basis.x
	var up: Vector3 = view.view_basis.y
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in n:
		var pf := WorldLook.smoke_puff(i, n, radius, t)
		var at: Vector2 = mid + Vector2(pf["pos"])
		var r := float(pf["r"]) * float(sd["size"]) * 0.5
		var al: Vector2 = view.lv(at.x, at.y)
		var p := Vector3(al.x, view.stand_y(at.x, at.y) + float(sd["lift"]) + r * 0.4, al.y)
		var c := Color(col.r, col.g, col.b, float(pf["alpha"]) * strength)
		st.set_color(c)
		st.set_normal(-view.view_basis.z)
		var v := [p - right * r + up * r, p + right * r + up * r, p + right * r - up * r, p - right * r - up * r]
		var uv := [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]
		for k in [0, 1, 2, 0, 2, 3]:
			st.set_uv(uv[k])
			st.add_vertex(v[k])
	smoke.mesh = st.commit() if n > 0 else null


## How many puffs the smoke shows now (tests).
func puffs() -> int:
	return int(cloud.get("puffs", 0)) if smoke.visible and smoke.mesh != null else 0


func _marks(outdoors: bool) -> void:
	var life := GameWeatherFx.setting("print_seconds")
	var key := "%d|%d|%d|%s" % [prints.size(), int(now), 1 if outdoors else 0, view.org]
	if key == _marks_key:
		return
	_marks_key = key
	var pd: Dictionary = _setting("prints")
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var made := 0
	var s := float(pd["size"])
	for pr in (prints if outdoors else []):
		var age := now - float(pr["at"])
		if age < 0.0 or age >= life:
			continue
		var a := float(pd["alpha"]) * (1.0 - age / life)
		var c := _rgb(pd["color"], a)
		for foot: Vector2 in [Vector2(-0.12, 0.0), Vector2(0.12, 0.06)]:
			var x: float = float(pr["x"]) + 0.5 + foot.x
			var z: float = float(pr["z"]) + 0.62 + foot.y
			var y: float = view.stand_y(x, z) + 0.03
			var fl: Vector2 = view.lv(x, z)
			view._quad(st, Vector3(fl.x - s * 0.5, y, fl.y - s * 0.7), Vector3(fl.x + s * 0.5, y, fl.y - s * 0.7), Vector3(fl.x + s * 0.5, y, fl.y + s * 0.7), Vector3(fl.x - s * 0.5, y, fl.y + s * 0.7), Vector3.UP, c)
			made += 1
	marks.mesh = st.commit() if made > 0 else null
	marks.set_meta("marks", made)


# ---------------------------------------------------------------- props

const INSET := 3     # pixels
const SOLIDS := 48   # the solid pictures' meshes kept, the oldest let go first

static var _solids := {}   # [picture, tiles deep] -> ArrayMesh (`solid_mesh`)


## A picture as a thing of its own thickness: its front and, `deep` pixels behind it, its back, with its edges drawn out between them in
## the colours just inside the picture's outline. With `blind` its back is that of a mound, with nothing of the front's on it. Its foot's
## middle is at the origin and its front looks south, a pixel to a unit. Kept by the picture.
static func solid_mesh(tex: Texture2D, deep: float, blind: bool = false) -> ArrayMesh:
	var key := [tex, deep, blind]
	if _solids.has(key):
		return _solids[key]
	var img := tex.get_image()
	var w := img.get_width()
	var h := img.get_height()
	var full := func(x: int, y: int) -> bool: return x >= 0 and y >= 0 and x < w and y < h and img.get_pixel(x, y).a >= 0.5
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var quad := func(a: Vector3, b: Vector3, c: Vector3, e: Vector3, uv: Rect2, shade: float) -> void:
		var at := [a, b, c, e]
		var uvs := [uv.position, Vector2(uv.end.x, uv.position.y), uv.end, Vector2(uv.position.x, uv.end.y)]
		st.set_color(Color(shade, shade, shade))
		for i in [0, 1, 2, 0, 2, 3]:
			st.set_uv(uvs[i])
			st.add_vertex(at[i] - Vector3(w * 0.5, 0, 0))
	quad.call(Vector3(0, h, 0), Vector3(w, h, 0), Vector3(w, 0, 0), Vector3(0, 0, 0), Rect2(0, 0, 1, 1), 1.0)
	var one := Vector2(1.0 / w, 1.0 / h)
	var inner := func(x: int, y: int, dx: int, dy: int) -> Vector2:   # the texture point `INSET` pixels in from the edge, past the dark outline
		for n in range(INSET, 0, -1):
			if full.call(x + dx * n, y + dy * n):
				return Vector2(x + dx * n + 0.5, y + dy * n + 0.5) * one
		return Vector2(x + 0.5, y + 0.5) * one
	if blind:
		for x in w:
			var hi := 0
			while hi < h and not full.call(x, hi):
				hi += 1
			if hi < h:
				quad.call(Vector3(x, h - hi, -deep), Vector3(x + 1, h - hi, -deep), Vector3(x + 1, 0, -deep), Vector3(x, 0, -deep), Rect2(inner.call(x, hi, 0, 1), Vector2.ZERO), 0.8)
	else:
		quad.call(Vector3(0, h, -deep), Vector3(w, h, -deep), Vector3(w, 0, -deep), Vector3(0, 0, -deep), Rect2(0, 0, 1, 1), 0.8)
	for y in h:   # the edges seen from above and below, a run of pixels of one colour row to a quad
		for up in [true, false]:
			var from := -1
			for x in w + 1:
				var edge: bool = full.call(x, y) and not full.call(x, y - 1 if up else y + 1)
				if edge and from < 0:
					from = x
				elif not edge and from >= 0:
					var top := float(h - y) - (0.0 if up else 1.0)
					quad.call(Vector3(from, top, -deep), Vector3(x, top, -deep), Vector3(x, top, 0), Vector3(from, top, 0), Rect2(from * one.x, inner.call((from + x) / 2, y, 0, 1 if up else -1).y, (x - from) * one.x, 0.0), 1.0 if up else 0.6)
					from = -1
	for x in w:   # and those to the west and the east
		for west in [true, false]:
			var from := -1
			for y in h + 1:
				var edge: bool = full.call(x, y) and not full.call(x - 1 if west else x + 1, y)
				if edge and from < 0:
					from = y
				elif not edge and from >= 0:
					var at := float(x) + (0.0 if west else 1.0)
					quad.call(Vector3(at, h - from, -deep), Vector3(at, h - from, 0), Vector3(at, h - y, 0), Vector3(at, h - y, -deep), Rect2(inner.call(x, (from + y) / 2, 1 if west else -1, 0).x, from * one.y, 0.0, (y - from) * one.y), 0.88)
					from = -1
	var mesh := st.commit()
	if _solids.size() >= SOLIDS:
		_solids.erase(_solids.keys()[0])
	_solids[key] = mesh
	return mesh


## A prop with a thickness (`deep` tiles): it stands as it was built, its front to the south, and shows its side or its back as the view turns.
func _set_solid(key: String, f: Dictionary) -> void:
	var tex: Texture2D = f["tex"]
	var m: MeshInstance3D = props.get(key) as MeshInstance3D
	if m == null:
		m = MeshInstance3D.new()
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		mat.vertex_color_use_as_albedo = true
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		m.material_override = mat
		props_root.add_child(m)
		props[key] = m
	var px := float(f["h"]) / maxf(1.0, float(tex.get_height()))   # a pixel's size in tiles
	m.mesh = solid_mesh(tex, float(f["deep"]) / px, bool(f.get("blind", false)))
	m.scale = Vector3.ONE * px
	var mat: StandardMaterial3D = m.material_override
	mat.albedo_texture = tex
	mat.albedo_color = f.get("tint", Color.WHITE)
	var x := float(f["x"])
	var z := float(f["z"])
	var pl: Vector2 = view.lv(x, z)
	m.position = Vector3(pl.x, view.stand_y(x, z) + float(f.get("y", 0.0)), pl.y)
	m.set_meta("kind", str(f.get("kind", "")))


## The props to draw: [{key, tex, x, z, h (world units tall), y? (over the ground), flip?, tint?, deep?, blind?}], each a Sprite3D standing at its
## place, turned to the camera, or one with a thickness (`deep`, tiles) that keeps its own facing (`_set_solid`: x, z is its front's foot).
## Those not listed are taken away.
func set_props(list: Array) -> void:
	var seen := {}
	for f in list:
		var key := str(f["key"])
		var tex: Texture2D = f["tex"]
		if tex == null:
			continue
		seen[key] = true
		if f.has("deep"):
			_set_solid(key, f)
			continue
		var s: Sprite3D = props.get(key)
		if s == null:
			s = Sprite3D.new()
			s.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
			s.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
			s.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
			s.shaded = false
			s.double_sided = true
			props_root.add_child(s)
			props[key] = s
		var region := Rect2(Vector2.ZERO, Vector2(tex.get_width(), tex.get_height()))
		if tex is AtlasTexture:
			region = (tex as AtlasTexture).region
			s.texture = (tex as AtlasTexture).atlas
			s.region_enabled = true
			s.region_rect = region
		else:
			s.texture = tex
			s.region_enabled = false
		s.pixel_size = float(f["h"]) / maxf(1.0, region.size.y)
		s.offset = Vector2(0.0, region.size.y * 0.5)
		s.flip_h = bool(f.get("flip", false))
		s.modulate = f.get("tint", Color.WHITE)
		var x := float(f["x"])
		var z := float(f["z"])
		var pl: Vector2 = view.lv(x, z)
		s.position = Vector3(pl.x, view.stand_y(x, z) + float(f.get("y", 0.0)), pl.y)
		s.set_meta("kind", str(f.get("kind", "")))
	for k in props.keys():
		if not seen.has(k):
			(props[k] as Node3D).queue_free()
			props.erase(k)


## The props of a kind drawn now (tests).
func props_of(kind: String) -> int:
	var n := 0
	for k in props:
		if str((props[k] as Node3D).get_meta("kind", "")) == kind:
			n += 1
	return n
