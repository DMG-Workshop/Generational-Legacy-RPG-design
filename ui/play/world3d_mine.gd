## A mine or cave drawn as a room in the 2.5D world view (ui/play/world3d_view.gd's `set_room` makes one for a space whose id begins with
## GameDelve.SPACE; the sandbox screen calls `update` each frame). It takes the cells of GameDelve.level_cells (the one the heir walks
## and digs on) and draws, from the same data and rules as the view from above:
##
## - **Rock** (mine_rock, a vein's `vein_<material>`, a vault's wall) as blocks `wall_tiles` tall, only where open ground lies within a
##   tile (deeper rock is never seen), cut to `stub_tiles` where they stand between the camera and the floor (open ground north, west or
##   north-west of them for the camera in the south-east; World3DView.camera_side says where it is), a vein showing its own colour on its top and its sides.
## - **Floors** (mine, cave and vault floors, the way out, the ladders) as the mine's own glyphs flat on the ground; a stalagmite, a chest
##   (shut or open) and a pool on a cave floor, as a block or a flat picture (`things` in data/art/mine3d.json).
## - **The dark**: every cell takes the darkness of the view from above (the lamp's `light_radius`, the same ramp), toward black, for the
##   heir's tile; `tint_at` gives the screen the same for the figures. The heir's lamp is an OmniLight3D (when the preset's lights are on).
##
## Rendering only: it reads the cells and draws; it never changes anything and draws no die. The glyphs are the view's own atlas.
extends Node3D

const PATH := "res://data/art/mine3d.json"
const Rooms := preload("res://ui/play/world3d_rooms.gd")
const SIDES := [Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0)]
const AROUND := [Vector2i(-1, -1), Vector2i(0, -1), Vector2i(1, -1), Vector2i(-1, 0), Vector2i(1, 0), Vector2i(-1, 1), Vector2i(0, 1), Vector2i(1, 1)]

static var _cache := {}

var view                        # the World3DView this belongs to
var space := ""
var cells := {}                 # the sandbox's cells (kept: a dig changes them in place)
var solids := {}                # what a click's ray meets: {Vector2i: [Vector3(lo, hi, 0)]}, shared with the view
var faces := {"floor": 0, "wall": 0, "cut": 0, "thing": 0}
var drawn := {}                 # Vector2i -> true: the cells drawn now
var heir_tile := Vector2i(-99999, -99999)
var mesh: MeshInstance3D
var lamp: OmniLight3D
var light_extra := 0.0          # how much farther the lamp reaches (a spell's light, GameFieldSpells), in tiles
var _key := ""
var _lit := 0


static func data() -> Dictionary:
	if _cache.is_empty():
		_cache = GameData.load_json(PATH)
	return _cache


static func setting(key: String) -> Variant:
	return data()[key]


static func _rgb(v: Variant) -> Color:
	var a: Array = v
	return Color(float(a[0]), float(a[1]), float(a[2]))


## World3DView.set_room's builder for a mine or cave: {node (this), solids, faces}.
static func build(v, id: String, grid: Dictionary) -> Dictionary:
	var n = new()
	n.name = "Room"
	n.setup(v, id, grid)
	return {"node": n, "solids": n.solids, "faces": n.faces}


func setup(v, id: String, grid: Dictionary) -> void:
	view = v
	space = id
	cells = grid
	mesh = MeshInstance3D.new()
	mesh.name = "Walls"
	mesh.material_override = view._mat_nodes
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mesh)
	update(GameInterior.entry(), Vector2(GameInterior.entry()) + Vector2(0.5, 0.5))   # the heir's tile until the screen says


## Whether a cell is open ground (something to stand on).
func _open(x: int, z: int) -> bool:
	return GameDelve.passable(cells, x, z)


func _is_rock(kind: String) -> bool:
	return kind in (setting("rock_kinds") as Array) or kind.begins_with("vein_")


## The wall between the camera and the floor: open ground beyond it, straight or cornerwise (as world3d_rooms.gd's `cut`).
func _cut(x: int, z: int) -> bool:
	var to: Vector2i = view.camera_side()
	return _open(x, z - to.y) or _open(x - to.x, z) or _open(x - to.x, z - to.y)


func _height(c: Vector2i) -> float:
	return float(setting("stub_tiles")) if _cut(c.x, c.y) else float(setting("wall_tiles"))


## The darkness of a cell (0 lit to the strength of `dark`) for a heir on `at`: the view from above's ramp round the lamp.
func darkness(x: int, z: int, at: Vector2i) -> float:
	var dk: Dictionary = setting("dark")
	var lamp_r := float(GameDelve.cfg("mines")["light_radius"]) + light_extra
	var dist := (Vector2(x, z) + Vector2(0.5, 0.5)).distance_to(Vector2(at) + Vector2(0.5, 0.5))
	if dist <= lamp_r - float(dk["from_edge"]):
		return 0.0
	return clampf((dist - (lamp_r - float(dk["from_edge"]))) / float(dk["ramp"]), 0.0, 1.0) * float(dk["strength"])


func _shade(k: float) -> Color:
	var v := 1.0 - clampf(k, 0.0, 1.0)
	return Color(v, v, v, 1.0)


## How a figure standing on a cell is tinted: the darkness of the view from above.
func tint_at(x: int, z: int) -> Color:
	return _shade(darkness(x, z, heir_tile))


## Whether a cell is drawn (a figure on it is shown): open ground, and every cell the lamp reaches is drawn.
func shows(x: int, z: int) -> bool:
	return drawn.has(Vector2i(x, z))


## One frame: `at` is the heir's tile (the dark follows it), `drawn_at` where the heir is drawn (the lamp follows that). The room is
## built again when the heir's tile or the cells change (a dig, a ladder).
func update(at: Vector2i, drawn_at: Vector2) -> void:
	var key := "%s|%d|%s" % [at, cells.hash(), light_extra]
	if key != _key:
		_key = key
		heir_tile = at
		rebuild()
	_lamp(drawn_at)


func rebuild() -> void:
	drawn.clear()
	solids.clear()
	for f in faces:
		faces[f] = 0
	var td: Dictionary = setting("things")
	var open := {}
	for k in cells:
		var c := GameInterior._parse(str(k))
		if _open(c.x, c.y) or td.has(str(cells[k])):
			open[c] = true
	for c in open:
		drawn[c] = true
		for a in AROUND:
			var w: Vector2i = c + a
			if _is_rock(str(cells.get(GameInterior.key(w.x, w.y), ""))):
				drawn[w] = true
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for c in drawn:
		var kind := str(cells.get(GameInterior.key(c.x, c.y), ""))
		if _is_rock(kind):
			_rock(st, c, kind)
		else:
			_ground(st, c, kind)
	mesh.mesh = st.commit() if drawn.size() > 0 else null


func _rock(st: SurfaceTool, c: Vector2i, kind: String) -> void:
	var h := _height(c)
	var col := _shade(darkness(c.x, c.y, heir_tile))
	var lo := Vector3(c.x, 0, c.y)
	var hi := Vector3(c.x + 1, h, c.y + 1)
	var uv: Rect2 = view._glyph_uv(kind)
	view._box_top(st, lo, hi, uv, col)
	for s in SIDES:
		var n: Vector2i = c + s
		var base := 0.0
		if _is_rock(str(cells.get(GameInterior.key(n.x, n.y), ""))):
			if not drawn.has(n):
				continue
			base = _height(n)   # beside a lower block, the part that stands above it
		var y0 := base
		while y0 < h - 0.001:
			var y1 := minf(h, floorf(y0) + 1.0)
			view._box_side(st, lo, hi, s, y0, y1, Rect2(Vector2(uv.position.x, uv.position.y + uv.size.y * (1.0 - (y1 - floorf(y0)))), Vector2(uv.size.x, uv.size.y * (y1 - y0))), col * Color(0.85, 0.85, 0.85) if s.x != 0 else col)
			y0 = y1
	solids[c] = [Vector3(0.0, h, 0.0)]
	faces["cut" if _cut(c.x, c.y) else "wall"] += 1


func _ground(st: SurfaceTool, c: Vector2i, kind: String) -> void:
	var td: Dictionary = setting("things")
	var col := _shade(darkness(c.x, c.y, heir_tile))
	var x := float(c.x)
	var z := float(c.y)
	var floor_name := kind
	if td.has(kind):
		floor_name = str((td[kind] as Dictionary)["floor"])
	view._tquad(st, [Vector3(x, 0, z), Vector3(x + 1, 0, z), Vector3(x + 1, 0, z + 1), Vector3(x, 0, z + 1)], view._corners(view._glyph_uv(floor_name)), Vector3.UP, col)
	faces["floor"] += 1
	if not td.has(kind):
		return
	var t: Dictionary = td[kind]
	if str(t["shape"]) == "flat":
		var y := float(t["lift"])
		view._tquad(st, [Vector3(x, y, z), Vector3(x + 1, y, z), Vector3(x + 1, y, z + 1), Vector3(x, y, z + 1)], view._corners(view._glyph_uv(kind)), Vector3.UP, col)
	else:
		var m := (1.0 - float(t["size"])) * 0.5
		view._tbox(st, Vector3(x + m, 0, z + m), Vector3(x + 1 - m, float(t["height"]), z + 1 - m), view._glyph_uv(kind), col)
		solids[c] = [Vector3(0.0, float(t["height"]), 0.0)]
	faces["thing"] += 1


func _lamp(drawn_at: Vector2) -> void:
	var ld: Dictionary = setting("lamp")
	var pf: Dictionary = view._perf
	var on := int(pf.get("light_cap", 0)) > 0 and bool(pf.get("lights", false)) and bool(view.setting("lights")["enabled"])
	if lamp == null:
		lamp = OmniLight3D.new()
		lamp.name = "Lamp"
		lamp.shadow_enabled = false
		add_child(lamp)
	_lit = 1 if on else 0
	lamp.visible = on
	if not on:
		return
	lamp.position = Vector3(drawn_at.x, float(ld["height"]), drawn_at.y)
	lamp.light_color = _rgb(ld["color"])
	lamp.light_energy = float(ld["energy"]) * (1.0 + float(ld["flicker"]) * sin(WorldLook.clock() * 9.0))
	lamp.omni_range = float(ld["range"])


## How many real lights shine (tests).
func lights_on() -> int:
	return _lit


static func validate() -> Array:
	var bad: Array = []
	var dat := data()
	for k in ["wall_tiles", "stub_tiles"]:
		if float(dat.get(k, 0.0)) <= 0.0:
			bad.append("mine3d.json: %s must be above 0" % k)
	if float(dat.get("wall_tiles", 0.0)) < 2.0:
		bad.append("mine3d.json: wall_tiles is at least two tiles (a person is two)")
	if float(dat.get("stub_tiles", 0.0)) >= float(dat.get("wall_tiles", 0.0)):
		bad.append("mine3d.json: stub_tiles must be lower than wall_tiles")
	for k in ["rock_kinds", "floor_kinds"]:
		if typeof(dat.get(k)) != TYPE_ARRAY:
			bad.append("mine3d.json: %s is missing" % k)
	for k in ["things", "dark", "lamp"]:
		if typeof(dat.get(k)) != TYPE_DICTIONARY:
			bad.append("mine3d.json: %s is missing" % k)
	if not bad.is_empty():
		return bad
	var glyphs := GameDelve.glyphs()
	for k in (dat["rock_kinds"] as Array) + (dat["floor_kinds"] as Array):
		if not glyphs.has(str(k)):
			bad.append("mine3d.json: %s has no glyph" % k)
	for m in GameDelve.data()["look"]["veins"]:
		if not glyphs.has("vein_" + str(m)):
			bad.append("mine3d.json: vein_%s has no glyph" % m)
	for k in dat["things"]:
		var t: Dictionary = dat["things"][k]
		if not glyphs.has(str(k)):
			bad.append("mine3d.json: thing %s has no glyph" % k)
		if not glyphs.has(str(t.get("floor", ""))):
			bad.append("mine3d.json: thing %s has no floor glyph" % k)
		match str(t.get("shape", "")):
			"block":
				if float(t.get("size", 0.0)) <= 0.0 or float(t.get("size", 0.0)) > 1.0 or float(t.get("height", 0.0)) <= 0.0:
					bad.append("mine3d.json: thing %s needs a size from 0 to 1 and a height" % k)
			"flat":
				if float(t.get("lift", -1.0)) < 0.0:
					bad.append("mine3d.json: thing %s needs a lift" % k)
			_:
				bad.append("mine3d.json: thing %s is a block or flat" % k)
	for k in GameDelve.SOLID_NATURAL:
		if not (dat["things"] as Dictionary).has(k):
			bad.append("mine3d.json: natural %s is not drawn" % k)
	for k in ["from_edge", "ramp", "strength"]:
		if float((dat["dark"] as Dictionary).get(k, 0.0)) <= 0.0:
			bad.append("mine3d.json: dark.%s must be above 0" % k)
	for k in ["color", "energy", "range", "height", "flicker"]:
		if not (dat["lamp"] as Dictionary).has(k):
			bad.append("mine3d.json: lamp.%s is missing" % k)
	return bad
