## The minimap pane (docs/PLAYER_INTERFACE.md, slice 3): the ground round the heir, a tile a pixel and scaled up, in the tile view's
## colours (GameMiniMap), with the heir, the creatures and the companions as dots. Indoors it says so. The sandbox screen calls
## `refresh` a few times a second. North is always at its top: with the 2.5D world view, which can be turned, an N says so and a fan from the
## heir shows the way the view looks (`view_way`; none from above, where the view has north at its top too). The ground is only made again when the heir has moved. Rendering only.
extends Control

const Kit := preload("res://ui/play/ui_kit.gd")
const UiSkin := preload("res://ui/play/ui_skin.gd")
const GoalView := preload("res://ui/play/goal_view.gd")
const Ground := preload("res://ui/play/minimap_ground.gd")

var dynasty: GameDynasty
var sb: GameSandbox
var radius := 20
var view_way := Vector2.ZERO   # the way the 2.5D view looks (World3DView.looking: east, south); zero from above
var _image: TextureRect
var _dots: Control
var _note: Label
var _pin_note: Label   # "Kingshold: 212 tiles NE" under the picture, while a pin is set
var _at := Vector2i(-99999, -99999)
var _ground: Ground = null   # the colours of the tiles round the heir, kept from step to step


class Dots extends Control:
	var pane: Control

	func _draw() -> void:
		var sb: GameSandbox = pane.sb
		if sb != null and GameUnderworld.here(sb):
			_below(sb)
			return
		if sb == null or sb.space != "world":
			return
		var n := float(pane.radius * 2 + 1)
		var cell := size / n
		var c: Dictionary = GameSandbox.data()["colors"]
		var centre := Vector2(sb.heir) + Vector2(0.5, 0.5)
		_walls(centre, cell)
		_view()
		for g in GameMiniMap.gates(pane.dynasty, sb.heir.x, sb.heir.y, pane.radius):   # a waygate the family knows: a diamond in its state's colour
			var go := (Vector2(float(g["x"]) + 0.5, float(g["z"]) + 0.5) - centre) * cell + size * 0.5
			var gq := 4.0
			var gc := GateArt.icon_color(str(g["mode"]))
			draw_colored_polygon(PackedVector2Array([go + Vector2(0, -gq - 1), go + Vector2(gq + 1, 0), go + Vector2(0, gq + 1), go + Vector2(-gq - 1, 0)]), Color(0.05, 0.04, 0.08))
			draw_colored_polygon(PackedVector2Array([go + Vector2(0, -gq), go + Vector2(gq, 0), go + Vector2(0, gq), go + Vector2(-gq, 0)]), gc)
		for f in GameMiniMap.far_marks(pane.dynasty, sb.heir.x, sb.heir.y, pane.radius):   # a far place close by: a town a house, a dungeon a dark dot, the wilds a gold one
			var fo := (Vector2(float(f["x"]) + 0.5, float(f["z"]) + 0.5) - centre) * cell + size * 0.5
			var fq := 4.0
			var fcol := Color(0.86, 0.72, 0.5) if str(f["type"]) == "town" else (Color(0.2, 0.18, 0.26) if str(f["type"]) == "dungeon" else Color(0.95, 0.8, 0.4))
			draw_rect(Rect2(fo - Vector2(fq + 1, fq + 1), Vector2(fq + 1, fq + 1) * 2.0), Color(0.05, 0.04, 0.08))
			draw_rect(Rect2(fo - Vector2(fq, fq), Vector2(fq, fq) * 2.0), fcol)
		for w in GameMiniMap.ways_down(pane.dynasty, sb.heir.x, sb.heir.y, pane.radius):   # the ways down: a dungeon's door a dark square, a cave mouth a dark wedge, a mine a timber one
			var wo := (Vector2(float(w["x"]) + 0.5, float(w["z"]) + 0.5) - centre) * cell + size * 0.5
			var ink := Color(0.05, 0.04, 0.08)
			if str(w["type"]) == "dungeon":
				draw_rect(Rect2(wo - Vector2(5, 5), Vector2(10, 10)), ink)
				draw_rect(Rect2(wo - Vector2(4, 4), Vector2(8, 8)), Color(0.2, 0.18, 0.26))
				continue
			var wc := Color(0.62, 0.42, 0.2) if str(w["type"]) == "mine" else Color(0.32, 0.3, 0.28)
			draw_colored_polygon(PackedVector2Array([wo + Vector2(0, -6), wo + Vector2(6, 4), wo + Vector2(-6, 4)]), ink)
			draw_colored_polygon(PackedVector2Array([wo + Vector2(0, -4), wo + Vector2(4, 3), wo + Vector2(-4, 3)]), wc)
		for a in hostiles(sb):
			_dot(Vector2(float(a["x"]), float(a["z"])), centre, cell, n, _rgb(c["creature"]), 2.0)
		for a in sb.companions:
			_dot(Vector2(float(a["x"]), float(a["z"])), centre, cell, n, _rgb(c["companion"]), 2.0)
		for a in sb.followers():
			_dot(Vector2(float(a["x"]), float(a["z"])), centre, cell, n, _rgb(c["companion"]), 2.0)
		var asking := GameNpcQuests.signs(pane.dynasty, centre.x, centre.y)   # who has a quest for the heir, or one done: a small scroll (ticked when done)
		for npc in asking:
			_scroll((Vector2(GameNpcQuests.spot(pane.dynasty, npc)) + Vector2(0.5, 0.5) - centre) * cell + size * 0.5, asking[npc] == GameNpcQuests.DONE)
		_dot(centre, centre, cell, n, _rgb(c["heir"]), 3.0)
		_pin(sb)
		GoalView.paint_minimap(self, size, pane.radius, GoalView.bearing(pane.dynasty, sb.heir, pane.radius))   # the goal (a map pin wins over it)

	## In the underworld: the ways, the people and the landmarks found, the creatures, those with the heir, and the heir.
	func _below(sb: GameSandbox) -> void:
		var n := float(pane.radius * 2 + 1)
		var cell := size / n
		var c: Dictionary = GameSandbox.data()["colors"]
		var centre := Vector2(sb.heir) + Vector2(0.5, 0.5)
		_view()
		for m in UnderArt.map_marks(pane.dynasty, GameUnderworld.band(sb)):
			_dot(Vector2(m["at"]) + Vector2(0.5, 0.5), centre, cell, n, UnderArt.MARK_COLORS[m["kind"]], 3.0)
		for m in GameUnderTales.marks(pane.dynasty, GameUnderworld.band(sb)):   # where an errand leads: a white ring, at the edge when it is farther
			var to := (Vector2(m["at"]) + Vector2(0.5, 0.5) - centre) * cell + size * 0.5
			to = to.clamp(Vector2(7, 7), size - Vector2(7, 7))
			draw_arc(to, 6.0, 0.0, TAU, 20, Color(0.05, 0.04, 0.08), 4.0)
			draw_arc(to, 6.0, 0.0, TAU, 20, UnderArt.MARK_COLORS["errand"], 2.0)
		for a in sb.denizens:
			_dot(Vector2(float(a["x"]), float(a["z"])), centre, cell, n, _rgb(c["creature"]), 2.0)
		for a in sb.companions + sb.followers():
			_dot(Vector2(float(a["x"]), float(a["z"])), centre, cell, n, _rgb(c["companion"]), 2.0)
		_dot(centre, centre, cell, n, _rgb(c["heir"]), 3.0)

	## The towns' walls along the line they are drawn by in the world (WallLine), their towers and, in the gates' colour, the ways through.
	func _walls(centre: Vector2, cell: Vector2) -> void:
		var r: int = pane.radius + 2
		var standing: Dictionary = GameSandbox.data()["minimap"]
		var stone := _rgb(standing["city_wall"])
		var frame := PackedVector2Array([Vector2.ZERO, Vector2(size.x, 0), size, Vector2(0, size.y)])
		for place in GameWalls.places_in(Rect2i(Vector2i(centre) - Vector2i(r, r), Vector2i(2 * r + 1, 2 * r + 1))):
			var line := WallLine.of(place)
			var off := Vector2(float(line["x"]), float(line["z"])) - centre
			var at := func(p: Vector2) -> Vector2: return (p + off) * cell + size * 0.5
			var way := PackedVector2Array()
			for s in line["segs"]:
				if way.is_empty():
					way.append(at.call(s["a"]))
				way.append(at.call(s["b"]))
				if bool(s["last"]):
					_line(way, frame, stone, maxf(2.0, cell.x * 0.8))
					way = PackedVector2Array()
			_line(way, frame, stone, maxf(2.0, cell.x * 0.8))
			for g in line["gates"]:
				_line(PackedVector2Array([at.call(g["a"]), at.call(g["b"])]), frame, _rgb(standing["gate"]), maxf(2.0, cell.x * 0.8))
			for t in line["towers"]:
				var half: Vector2 = (t["half"] as Vector2) * cell
				var box := Rect2((at.call(t["c"]) as Vector2) - half, half * 2.0).intersection(Rect2(Vector2.ZERO, size))
				if box.has_area():
					draw_rect(box, stone.lightened(0.18))

	## A line, as much of it as lies within the picture.
	func _line(way: PackedVector2Array, frame: PackedVector2Array, col: Color, wide: float) -> void:
		if way.size() < 2:
			return
		for part in Geometry2D.intersect_polyline_with_polygon(way, frame):
			if (part as PackedVector2Array).size() >= 2:
				draw_polyline(part, col, wide, true)

	## What shows as a hostile dot: the creatures about, and the raiders on the family's ground or before a town of the house's.
	static func hostiles(sb: GameSandbox) -> Array:
		return sb.creatures + GameHomeGuard.raiders(sb)

	## North, and the way the turned view looks: up the screen is where the fan opens.
	func _view() -> void:
		var way: Vector2 = pane.view_way
		if way == Vector2.ZERO:
			return
		var side := minf(size.x, size.y)
		var mid := size * 0.5
		var ink := Color(0.05, 0.04, 0.08)
		var fan := PackedVector2Array([mid])
		for i in 9:
			fan.append(mid + way.rotated(deg_to_rad(-32.0 + 8.0 * float(i))) * side * 0.3)
		draw_colored_polygon(fan, Color(1.0, 0.95, 0.75, 0.22))
		draw_polyline(PackedVector2Array([fan[1], mid, fan[9]]), Color(1.0, 0.95, 0.75, 0.55), 1.0)
		var tip := mid + way * side * 0.3
		var across := Vector2(-way.y, way.x)
		draw_colored_polygon(PackedVector2Array([tip + way * 6.0, tip - way * 5.0 + across * 7.0, tip - way * 5.0 - across * 7.0]), ink)
		draw_colored_polygon(PackedVector2Array([tip + way * 4.0, tip - way * 3.5 + across * 4.5, tip - way * 3.5 - across * 4.5]), Color(1.0, 0.95, 0.75))
		var top := mid - Vector2(side, side) * 0.5 + Vector2(13, 2)   # (in the corner: the goal and the pin have the middle of the edge when they lie to the north)
		draw_colored_polygon(PackedVector2Array([top + Vector2(0, 2), top + Vector2(6, 9), top + Vector2(-6, 9)]), ink)
		draw_colored_polygon(PackedVector2Array([top + Vector2(0, 4), top + Vector2(4, 8), top + Vector2(-4, 8)]), Color.WHITE)
		var font := get_theme_default_font()
		draw_string_outline(font, top + Vector2(-8, 22), "N", HORIZONTAL_ALIGNMENT_CENTER, 16, 13, 4, ink)
		draw_string(font, top + Vector2(-8, 22), "N", HORIZONTAL_ALIGNMENT_CENTER, 16, 13, Color.WHITE)

	## The map pin: a flag where it stands when it is in the picture, else an arrow at the picture's edge pointing the way to it
	## (GameMiniMap.pin_bearing says which, and the angle: the arrow turns with the bearing, nothing is random).
	func _pin(sb: GameSandbox) -> void:
		var b := GameMiniMap.pin_bearing(pane.dynasty, sb.heir, pane.radius)
		if b.is_empty():
			return
		var side := minf(size.x, size.y)
		var box := Rect2((size - Vector2(side, side)) * 0.5, Vector2(side, side))
		var ink := Color(0.05, 0.04, 0.08)
		var col: Color = Kit.ACCENT
		if bool(b["inside"]):
			var at := box.get_center() + Vector2(b["offset"]) * (side / float(pane.radius * 2 + 1))
			draw_line(at, at + Vector2(0, -9), ink, 3.0)
			draw_line(at, at + Vector2(0, -9), Color.WHITE, 1.0)
			draw_colored_polygon(PackedVector2Array([at + Vector2(-1, -10), at + Vector2(8, -6), at + Vector2(-1, -2)]), ink)
			draw_colored_polygon(PackedVector2Array([at + Vector2(0, -9), at + Vector2(6, -6), at + Vector2(0, -3)]), col)
			return
		var dir := Vector2(cos(float(b["angle"])), sin(float(b["angle"])))
		var half := box.size * 0.5 - Vector2(12, 12)
		var t := minf(half.x / maxf(absf(dir.x), 0.0001), half.y / maxf(absf(dir.y), 0.0001))
		var tip := box.get_center() + dir * t
		var side_v := Vector2(-dir.y, dir.x)
		var back := tip - dir * 14.0
		var pts := PackedVector2Array([tip + dir * 2.0, back + side_v * 8.0, back - dir * 4.0, back - side_v * 8.0])
		draw_colored_polygon(PackedVector2Array([tip + dir * 4.0, back + side_v * 10.0, back - dir * 5.0, back - side_v * 10.0]), ink)
		draw_colored_polygon(pts, col)

	func _scroll(o: Vector2, done: bool) -> void:
		if not Rect2(Vector2.ZERO, size).grow(-5.0).has_point(o):
			return
		draw_rect(Rect2(o - Vector2(6, 6), Vector2(12, 12)), Color(0.05, 0.04, 0.08))
		draw_rect(Rect2(o - Vector2(3, 5), Vector2(6, 10)), Color(0.96, 0.89, 0.71))
		for y in [-5.0, 3.0]:
			draw_rect(Rect2(o + Vector2(-5, y), Vector2(10, 2)), Color(0.95, 0.74, 0.24))
		if done:
			draw_polyline(PackedVector2Array([o + Vector2(-2, 0), o + Vector2(-0.5, 2), o + Vector2(2.5, -2)]), Color(0.10, 0.42, 0.20), 1.5)

	func _dot(p: Vector2, centre: Vector2, cell: Vector2, n: float, col: Color, r: float) -> void:
		var o := (p - centre) * cell + size * 0.5
		if o.x < 0.0 or o.y < 0.0 or o.x > size.x or o.y > size.y:
			return
		draw_circle(o, r + 1.0, Color(0.05, 0.04, 0.08))
		draw_circle(o, r, col)

	static func _rgb(a: Array) -> Color:
		return Color(float(a[0]), float(a[1]), float(a[2]))


func _ready() -> void:
	radius = int(GameSandbox.data()["view"].get("minimap_radius", 20))
	var v := Kit.overlay(self, "Nearby")
	_image = TextureRect.new()
	_image.custom_minimum_size = Vector2(200, 200)
	_image.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_image.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	v.add_child(_image)
	if UiSkin.in_skin(self):   # the picture is set in an ink and gold edge, inside the wooden frame
		_image.draw.connect(_edge)
	_dots = Dots.new()
	_dots.pane = self
	_dots.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_image.add_child(_dots)
	_image.resized.connect(_fit)
	_fit()
	_note = Kit.label("", 13, Kit.dim())
	_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART   # a long place name wraps; it must not widen the pane past its corner
	v.add_child(_note)
	_pin_note = Kit.label("", 13, Kit.ACCENT)
	_pin_note.name = "PinNote"
	_pin_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_pin_note.visible = false
	v.add_child(_pin_note)
	refresh()


## What is drawn over the picture has the picture's own square, not the wider space it is centred in: a tile there is a tile here.
func _fit() -> void:
	var side := minf(_image.size.x, _image.size.y)
	_dots.position = (_image.size - Vector2(side, side)) * 0.5
	_dots.size = Vector2(side, side)


## The edge round the picture the ground is drawn in (the square the image is centred as).
func _edge() -> void:
	var side := minf(_image.size.x, _image.size.y)
	var r := Rect2((_image.size - Vector2(side, side)) * 0.5, Vector2(side, side))
	var w := float(UiSkin.pixel())
	_image.draw_rect(r.grow(w * 0.5), UiSkin.pal("gold_dk"), false, w)
	_image.draw_rect(r.grow(w * 1.5), UiSkin.pal("ink"), false, w)


## The ground as a picture, one pixel a tile, in the tile view's colours.
static func make_image(d: GameDynasty, cx: int, cz: int, r: int) -> Image:
	var colors: Dictionary = GameSandbox.data()["tiles"]["colors"]
	var standing: Dictionary = GameSandbox.data()["minimap"]   # what a town adds over the ground: its buildings (its wall and gates are lines: Dots)
	var n := r * 2 + 1
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	for z in n:
		for x in n:
			var k := GameMiniMap.picture_kind(d, cx - r + x, cz - r + z)
			var c: Array = standing[k] if standing.has(k) else colors.get(k, colors.get("built", [0.5, 0.42, 0.3]))
			img.set_pixel(x, z, Color(float(c[0]), float(c[1]), float(c[2])))
	return img


## The ground ahead of the heir is read a few tiles a frame (sandbox.json `view.minimap_reads`, within `minimap_ms`), so that a ride never waits for it.
func _process(_delta: float) -> void:
	if _ground != null and sb != null and sb.space == "world" and is_visible_in_tree():
		var v: Dictionary = GameSandbox.data()["view"]
		_ground.pump(int(v["minimap_reads"]), float(v["minimap_ms"]))


func refresh() -> void:
	if sb == null:
		return
	if GameUnderworld.here(sb):   # the ground of the underworld the house has walked near
		_at = GameWorldGen.NOWHERE
		_note.text = str(GameUnderworld.cavern(sb)["name"])
		_pin_note.visible = false
		var part := Image.create(radius * 2 + 1, radius * 2 + 1, false, Image.FORMAT_RGBA8)
		part.fill(Color(0.04, 0.035, 0.06))
		part.blend_rect(UnderArt.map_image(dynasty, GameUnderworld.band(sb)), Rect2i(sb.heir - Vector2i(radius, radius), part.get_size()), Vector2i.ZERO)
		_image.texture = ImageTexture.create_from_image(part)
		_dots.queue_redraw()
		return
	if sb.space != "world":
		_image.texture = null
		_at = GameWorldGen.NOWHERE   # out again, maybe onto the very tile the heir went in from: the ground is drawn anew
		_note.text = GameDungeonFloors.title(sb.space) if GameDungeons.is_dungeon(sb.space) else "Indoors."
		_pin_note.visible = false
		_dots.queue_redraw()
		return
	if sb.heir != _at:
		_at = sb.heir
		_note.text = sb.ground_line()
	if _ground == null or _ground.d != dynasty:
		_ground = Ground.new()
		_ground.setup(dynasty, radius)
	var img := _ground.picture(sb.heir)
	if img != null:
		_image.texture = ImageTexture.create_from_image(img)
	elif _image.texture == null:   # (out again from indoors, onto the very tile the heir went in from)
		_image.texture = ImageTexture.create_from_image(make_image(dynasty, sb.heir.x, sb.heir.y, radius))
	var b := GameMiniMap.pin_bearing(dynasty, sb.heir, radius)
	_pin_note.visible = not b.is_empty()
	if not b.is_empty():
		_pin_note.text = GameWorldMap.text("pin_under", {"name": b["place"], "distance": GameTravel.distance(int(b["distance"]), str(b["dir"]))})
	_dots.queue_redraw()
