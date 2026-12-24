## An interior drawn as a room in the 2.5D world view (batch 3; ui/play/world3d_view.gd's `set_room`): the cells of GameInterior.cells
## (floor, door, exit, wall, person) as a floor of planks, walls of stone a tile thick and `rooms.wall_tiles` tall, a doorway's lintel
## over each door, and the way out marked in the exit's colour. A realm's arrival ground (GameGates.arrival_cells) takes its realm's own
## colours (GameGates.look). The walls between the camera and the floor (those south or east of a floor cell while the camera looks from
## the south-east, as it does unless the player has turned the view: World3DView.camera_side) are cut down to `rooms.stub_tiles`, so the whole room is seen, as the doll houses outside are. The people and
## creatures are the screen's figures, standing on the floor (y 0).
##
## Rendering only: it reads the cells and draws, never changes anything, draws no die.
extends RefCounted


static func _rgb(v: Variant) -> Color:
	var a: Array = v
	return Color(float(a[0]), float(a[1]), float(a[2]))


## Whether a cell is something to stand on or see across (anything but a wall).
static func _open(cells: Dictionary, x: int, z: int) -> bool:
	var k := str(cells.get(GameInterior.key(x, z), ""))
	return k != "" and k != "wall"


## Whether a wall stands between the camera and the room: a floor (or door, exit, person) lies beyond it, straight or cornerwise, `toward` being
## the way to the camera (World3DView.camera_side: (1, 1) the south-east, so north, west or north-west of the wall).
static func cut(cells: Dictionary, x: int, z: int, toward := Vector2i(1, 1)) -> bool:
	return _open(cells, x, z - toward.y) or _open(cells, x - toward.x, z) or _open(cells, x - toward.x, z - toward.y)


## The room's meshes and what a click meets: {node (Node3D with Floor, Walls), solids {Vector2i: [Vector3(lo, hi, 0)]}, faces {floor,
## wall, cut, door}}. `view` lends its glyph texture and materials.
static func build(view, space: String, cells: Dictionary) -> Dictionary:
	var rd: Dictionary = view.setting("rooms")
	var wall_h := float(rd["wall_tiles"])
	var stub := float(rd["stub_tiles"])
	var realm := GameGates.realm_of_space(space)
	var lk: Dictionary = GameGates.look(realm) if realm != "" else {}
	var floor_uv: Rect2 = view._glyph_uv("floor")
	var wall_uv: Rect2 = view._glyph_uv("wall")
	var door_uv: Rect2 = view._glyph_uv("door")
	var white: Rect2 = view._glyph_uv(view.WHITE)
	var toward: Vector2i = view.camera_side()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var solids := {}
	var faces := {"floor": 0, "wall": 0, "cut": 0, "door": 0}
	for k in cells:
		var t := GameInterior._parse(str(k))
		var kind := str(cells[k])
		var x := float(t.x)
		var z := float(t.y)
		if kind == "wall":
			var front := cut(cells, t.x, t.y, toward)
			var h := stub if front else wall_h
			var wc: Color = lk.get("wall", Color.WHITE) if realm != "" else Color.WHITE
			if realm != "":
				view._tbox(st, Vector3(x, 0, z), Vector3(x + 1, h, z + 1), white, wc)
			else:
				view._stack_box_room(st, cells, t.x, t.y, Vector3(x, 0, z), Vector3(x + 1, h, z + 1), wall_uv, wc)
			solids[t] = [Vector3(0.0, h, 0.0)]
			faces["cut" if front else "wall"] += 1
			continue
		var fc := Color.WHITE
		var fuv := floor_uv
		if realm != "":   # the realm's own ground, in its two tones
			fuv = white
			fc = lk.get("floor2" if (t.x * 7 + t.y * 13) % 5 == 0 else "floor", Color(0.4, 0.4, 0.4))
		if kind == "exit":
			fc = fc * _rgb(rd["exit"]) if realm == "" else fc.lightened(0.25)
		view._tquad(st, [Vector3(x, 0, z), Vector3(x + 1, 0, z), Vector3(x + 1, 0, z + 1), Vector3(x, 0, z + 1)], view._corners(fuv), Vector3.UP, fc)
		faces["floor"] += 1
		if kind == "door":   # a doorway: the lintel over it, between the walls either side
			var along_x := str(cells.get(GameInterior.key(t.x - 1, t.y), "")) == "wall" or str(cells.get(GameInterior.key(t.x + 1, t.y), "")) == "wall"
			var lo := Vector3(x, wall_h - 0.5, z + 0.3) if along_x else Vector3(x + 0.3, wall_h - 0.5, z)
			var hi := Vector3(x + 1, wall_h, z + 0.7) if along_x else Vector3(x + 0.7, wall_h, z + 1)
			if not cut(cells, t.x, t.y, toward):
				view._tbox(st, lo, hi, door_uv, Color.WHITE)
			faces["door"] += 1
	var node := Node3D.new()
	node.name = "Room"
	var mi := MeshInstance3D.new()
	mi.name = "Walls"
	mi.mesh = st.commit() if faces["floor"] + faces["wall"] + faces["cut"] > 0 else null
	mi.material_override = view._mat_nodes
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.add_child(mi)
	return {"node": node, "solids": solids, "faces": faces}
