## The world map: the open world as one picture (GameWorldMap), opened from the sandbox's Map button over the map while the
## world waits. Each cell is drawn in the tile view's colour for its kind; the towns (a house) and the cities (a castle) are always
## named, other places are named once visited, the family's place is ringed and the heir is a dot. A town or a city is selected by a
## click or tap on its marker (or its key in the row under the picture), which opens its card: the name, how far and which way, what a
## coach costs, and Pin it, Walk there and Book travel (GameTravel). The pin is drawn as a flag. Rendering only: GameWorldMap and
## GameTravel say what is where and what the keys do.
##
## The picture pans and zooms (roadmap item 33; GameMapView holds the arithmetic): drag it, pinch it, roll the wheel, press + and - or the
## arrow keys, or use the keys under it. A tap on bare ground selects the spot, whose card drops a named pin with a note there (the family's
## own pins, GameMapPins, are teardrops on the map and a key each in the row of pins); a tap on a waygate opens its card (GameGateTrips: walk
## to the gate, or, from an arch, step through to it). What a key cannot do is said as text under it, never in a tooltip.
##
## With the Graphics setting World view at 2.5D the picture is a relief model (ui/play/world_map3d.gd): the same view, the markers as
## billboards on the ground, hit where they are drawn; a drag with the right button or Page Up and Page Down tilts it (not with reduced motion).
extends Control

const LessonOffer := preload("res://ui/play/lesson_offer.gd")
const Kit := preload("res://ui/play/ui_kit.gd")
const UiSettings := preload("res://ui/play/ui_settings.gd")
const PanelSkin := preload("res://ui/play/panel_skin.gd")
const UiSkin := preload("res://ui/play/ui_skin.gd")
const GoalView := preload("res://ui/play/goal_view.gd")
const GraphicsSettings := preload("res://ui/play/graphics_settings.gd")
const WorldMap3D := preload("res://ui/play/world_map3d.gd")
const KingdomArt := preload("res://ui/play/kingdom_art.gd")
const PLAN_MS := 12   # how long a frame spends finding a walk's route (GameWalkTrip.more)

var dynasty: GameDynasty
var sb: GameSandbox = null          # the open world as it runs, for Walk there and Book travel (none: the card only pins)
var on_line: Callable = Callable()  # called with the line to say when a walk starts or a coach is booked (the panel then closes)
var on_change: Callable = Callable()   # called after the family's pins change, so the screen can save
var heir_tile := GameWorldGen.NOWHERE   # where the heir stands on the open world, if shown
var selected := ""                  # the town whose card is up
var selected_gate := ""             # or the waygate
var selected_pin := 0               # or the family's own pin (its id)
var selected_spot := GameWorldGen.NOWHERE   # or a bare spot of the map
var selected_far := ""              # or a far place (GameFarTravel's id)
var trip: Dictionary = {}           # a walk planned from the card and waiting for Set out (GameWalkTrip.plan), {} for none
var view := GameMapView.new()       # the zoom and where the picture looks (never saved)
var win := GameMapWindow.home()     # the raster the picture is drawn from: the home map, or a window on the far world (stage 8)
var pin_row: HFlowContainer
var gate_row: HFlowContainer
var far_row: HFlowContainer
var level_row: HFlowContainer
var zoom_label: Label
var name_box: LineEdit
var note_box: LineEdit
var canvas: Control
var card: VBoxContainer
var image: Image
var texture: ImageTexture
var _skin: Control                  # a hidden stand-in for the window, so the skin's helpers dress the card as they dress the house's rows
var map3d: Node = null              # the relief model when the World view is 2.5D (WorldMap3D), else none: the flat picture


## The picture of the world: one pixel a cell, in the tile view's colours.
static func make_image(d: GameDynasty) -> Image:
	var n := GameWorldMap.cells()
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	var colors: Dictionary = GameSandbox.data()["tiles"]["colors"]
	var grid := GameWorldMap.grid(d)
	for z in n:
		for x in n:
			var c: Array = colors.get(str(grid[z][x]), [0.2, 0.2, 0.2])
			img.set_pixel(x, z, Color(float(c[0]), float(c[1]), float(c[2])))
	return img


## The picture of a window on the far world: one pixel a cell, in the tile view's colours.
static func make_window_image(d: GameDynasty, w: GameMapWindow) -> Image:
	if w.is_home():
		return make_image(d)
	var n := w.cells
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	var colors: Dictionary = GameSandbox.data()["tiles"]["colors"]
	var grid := w.grid(d)
	for z in n:
		for x in n:
			var c: Array = colors.get(str(grid[z][x]), [0.2, 0.2, 0.2])
			img.set_pixel(x, z, Color(float(c[0]), float(c[1]), float(c[2])))
	return img


class MapCanvas extends Control:
	var panel: Control
	var _press := Vector2.ZERO        # where the left button (or the one finger) went down, while it is down
	var _pressing := false
	var _dragged := false             # the press has moved past the tap's slop: it is a pan, not a tap
	var _touches := {}                # finger index -> position, for the pinch
	var _span := 0.0                  # the distance between two fingers at the last pinch step
	var _tilting := false             # 2.5D: the right button is down, tilting the model

	func _init() -> void:
		clip_contents = true
		focus_mode = Control.FOCUS_ALL
		set_notify_transform(true)

	## The model lies on whole pixels of the screen (WorldMap3D.fit): scrolled with the panel, it is laid on them again.
	func _notification(what: int) -> void:
		if what == NOTIFICATION_TRANSFORM_CHANGED and panel != null and panel.map3d != null:
			queue_redraw()

	func _view() -> GameMapView:
		return panel.view

	## The pixel a map cell's middle is drawn at, with the view's zoom and pan (in 2.5D: the ground of its column).
	func _at(c: Vector2i) -> Vector2:
		return panel.map3d.cell_px(c) if panel.map3d != null else _view().cell_px(c, size)

	## The pixel a world tile's middle is drawn at.
	func _tile(t: Vector2i) -> Vector2:
		return panel.map3d.tile_px(t) if panel.map3d != null else _view().tile_px(t, size)

	func _cell_px() -> Vector2:
		return size / float(GameWorldMap.cells()) * _view().zoom

	## Where a marker with a tile (x, z) and a home cell is drawn: at its cell on the home map (as ever), at its tile in a window on the far world.
	func _mark(m: Dictionary) -> Vector2:
		if _view().is_home():
			return _at(m["cell"])
		return _view().tile_px(Vector2i(int(m["x"]), int(m["z"])), size)

	func _near_screen(p: Vector2) -> bool:
		return Rect2(Vector2.ZERO, size).grow(80.0).has_point(p)

	## The marker of `list` (dicts with x and z, a tile) under a point of the picture (within a fingertip or a few pixels), or {}.
	func _hit(list: Array, p: Vector2, reach_px: float) -> Dictionary:
		if panel.map3d == null:
			return _view().nearest(list, p, size, reach_px)
		var best := {}
		var best_d := reach_px
		for m in list:
			var dist := _tile(Vector2i(int(m["x"]), int(m["z"]))).distance_to(p)
			if dist <= best_d:
				best_d = dist
				best = m
		return best

	func _reach(setting_key: String, group: String) -> float:
		var px := float(GameWorldMap.data()[group][setting_key])
		return maxf(px, float(UiSettings.setting("touch_target_px")) * 0.5) if UiSettings.touch() else px

	## The town marker under a point of the canvas (within a fingertip or a few pixels), or {}.
	func town_at(p: Vector2) -> Dictionary:
		if panel.map3d == null and not _view().is_home():   # a window on the far world: the markers' tiles are hit where they are drawn
			return _view().nearest(GameWorldMap.town_markers(panel.dynasty), p, size, float(UiSettings.setting("touch_target_px")) * 0.5 if UiSettings.touch() else 14.0)
		var cell := _cell_px()
		var reach_px := float(UiSettings.setting("touch_target_px")) * 0.5 if UiSettings.touch() else 14.0
		if panel.map3d != null:   # in 2.5D a town is hit where its billboard stands
			var best := {}
			var best_d := reach_px
			for m in GameWorldMap.town_markers(panel.dynasty):
				var dist: float = panel.map3d.marker_px(m).distance_to(p)
				if dist <= best_d:
					best_d = dist
					best = m
			return best
		var at :=_view().to_map(p, size) * float(GameWorldMap.cells())
		return GameWorldMap.town_near_cell(panel.dynasty, at, reach_px / maxf(cell.x, 1.0))

	func pin_at(p: Vector2) -> Dictionary:
		return _hit(GameMapPins.markers(panel.dynasty), p, _reach("reach_px", "pins"))

	func gate_at(p: Vector2) -> Dictionary:
		return _hit(GameGates.markers(panel.dynasty), p, _reach("gate_reach_px", "view"))

	## The far place under a point of the picture (a window on the far world, or the home map's edge), or {}.
	func far_at(p: Vector2) -> Dictionary:
		if panel.map3d != null:
			return {}
		return _hit(panel.far_marks(), p, _reach("gate_reach_px", "view"))

	## A tap: a pin of the family's, else a waygate, else a town, else the bare spot under the finger.
	func tap(p: Vector2) -> void:
		var pin := pin_at(p)
		if not pin.is_empty():
			panel.select_pin(int(pin["id"]))
			return
		var g := gate_at(p)
		if not g.is_empty():
			panel.select_gate(str(g["id"]))
			return
		var fm := far_at(p)
		if not fm.is_empty():
			panel.select_far(str(fm["id"]))
			return
		var m := town_at(p)
		if not m.is_empty():
			panel.select(str(m["id"]))
			return
		panel.select_spot(panel.map3d.tile_at(p) if panel.map3d != null else _view().tile_at(p, size))

	func _gui_input(event: InputEvent) -> void:
		var v := _view()
		if event is InputEventMouseButton:
			var mb := event as InputEventMouseButton
			if mb.button_index == MOUSE_BUTTON_WHEEL_UP or mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
				if mb.pressed:
					panel.zoom_step(1 if mb.button_index == MOUSE_BUTTON_WHEEL_UP else -1, mb.position, size, true)
				accept_event()
			elif mb.button_index == MOUSE_BUTTON_RIGHT and panel.map3d != null:   # 2.5D: a drag with the right button tilts the model
				_tilting = mb.pressed
				accept_event()
			elif mb.button_index == MOUSE_BUTTON_LEFT:
				if mb.pressed:
					grab_focus()
					_press = mb.position
					_pressing = true
					_dragged = _touches.size() >= 2
				else:
					if _pressing and not _dragged and _touches.size() < 2:
						tap(mb.position)
					_pressing = false
				accept_event()
		elif event is InputEventMouseMotion:
			var mm := event as InputEventMouseMotion
			if _tilting and panel.map3d != null:
				if absf(mm.relative.y) > 0.0 and panel.map3d.tilt(-mm.relative.y / float(WorldMap3D.setting("tilt_px"))):
					panel.view_changed()
				accept_event()
			elif _pressing and _touches.size() < 2:
				if not _dragged and mm.position.distance_to(_press) > float(GameWorldMap.data()["view"]["tap_slop_px"]):
					_dragged = true
				if _dragged:
					v.pan_px(mm.relative, size)
					panel.view_changed()
				accept_event()
		elif event is InputEventScreenTouch:
			var st := event as InputEventScreenTouch
			if st.pressed:
				_touches[st.index] = st.position
				_span = _pinch_span()
				if _touches.size() >= 2:
					_dragged = true   # a second finger: the first is not a tap
			else:
				_touches.erase(st.index)
				_span = _pinch_span()
			accept_event()
		elif event is InputEventScreenDrag:
			var sd := event as InputEventScreenDrag
			if _touches.has(sd.index):
				var before := _pinch_mid()
				_touches[sd.index] = sd.position
				if _touches.size() == 2:
					var span := _pinch_span()
					if _span > 1.0 and span > 1.0:
						v.zoom_at(v.zoom * span / _span, _pinch_mid(), size)
						v.pan_px(_pinch_mid() - before, size)
						panel.view_changed()
					_span = span
			accept_event()
		elif event is InputEventMagnifyGesture:
			var mg := event as InputEventMagnifyGesture
			v.zoom_at(v.zoom * mg.factor, mg.position, size)
			panel.view_changed()
			accept_event()
		elif event is InputEventPanGesture:
			v.pan_px(-(event as InputEventPanGesture).delta * 8.0, size)
			panel.view_changed()
			accept_event()
		elif event is InputEventKey and (event as InputEventKey).pressed:
			var k := event as InputEventKey
			var dir := Vector2.ZERO
			match k.keycode:
				KEY_LEFT: dir = Vector2.LEFT
				KEY_RIGHT: dir = Vector2.RIGHT
				KEY_UP: dir = Vector2.UP
				KEY_DOWN: dir = Vector2.DOWN
				KEY_EQUAL, KEY_PLUS, KEY_KP_ADD:
					panel.zoom_step(1, size * 0.5, size)
					accept_event()
					return
				KEY_MINUS, KEY_KP_SUBTRACT:
					panel.zoom_step(-1, size * 0.5, size)
					accept_event()
					return
				KEY_PAGEUP, KEY_PAGEDOWN:   # 2.5D: tilt the model
					if panel.map3d == null:
						return
					panel.map3d.tilt(float(WorldMap3D.setting("tilt_step")) * (1.0 if k.keycode == KEY_PAGEUP else -1.0))
				_: return
			if dir != Vector2.ZERO:
				v.nudge(dir)
			panel.view_changed()
			accept_event()

	func _pinch_span() -> float:
		if _touches.size() != 2:
			return 0.0
		var k := _touches.keys()
		return (_touches[k[0]] as Vector2).distance_to(_touches[k[1]])

	func _pinch_mid() -> Vector2:
		if _touches.is_empty():
			return size * 0.5
		var sum := Vector2.ZERO
		for k in _touches:
			sum += _touches[k]
		return sum / float(_touches.size())

	func _get_tooltip(at_position: Vector2) -> String:
		var pin := pin_at(at_position)
		if not pin.is_empty():
			return "%s\n%s" % [pin["name"], pin["note"] if str(pin["note"]) != "" else GameWorldMap.text("mypin_none")]
		var wagon := wagon_at(at_position)
		if not wagon.is_empty():
			return str(wagon["tip"])
		var fm := far_at(at_position)
		if not fm.is_empty():
			return panel.far_tip(str(fm["id"]))
		var m := town_at(at_position)
		if m.is_empty():
			return ""
		return panel.tip_for(str(m["id"]))

	func _draw() -> void:
		if panel.map3d != null:
			_draw_3d()
			return
		var d: GameDynasty = panel.dynasty
		var v := _view()
		if v.is_home():
			draw_texture_rect(panel.texture, Rect2(v.from_map(Vector2.ZERO, size), size * v.zoom), false)
		else:   # a window on the far world: its raster, where its cells fall in the picture
			var w: GameMapWindow = panel.win
			var ts := v.tile_span()
			draw_texture_rect(panel.texture, Rect2(v.from_map((Vector2(w.origin) - v.origin) / ts, size), Vector2(w.span(), w.span()) / ts * size * v.zoom), false)
		var cell := _cell_px()
		var mpx := float(GameWorldMap.setting("marker_px"))
		var font := ThemeDB.fallback_font
		var ink := Color(0.1, 0.08, 0.14)
		KingdomArt.realm(self, d, _tile)
		if v.is_home():
			for l in GameTraffic.map_links(d):   # the roads out of the places the family has been to, under the markers, and the house's own
				var ra := _at(GameWorldMap.cell_of(int(l["ax"]), int(l["az"])))
				var rb := _at(GameWorldMap.cell_of(int(l["bx"]), int(l["bz"])))
				if bool(l.get("paved", false)):   # built by the house: broad and pale
					draw_line(ra, rb, ink, 5.0)
					draw_line(ra, rb, WorldMap3D._rgb(GameTraffic.data()["roads"]["map_color"]), 3.0)
					continue
				draw_line(ra, rb, Color(0.46, 0.34, 0.2, 0.85), 1.5)
		var labels: Array = []   # (on a window of the far world the names are placed once every mark is down, so none lies on another)
		for m in GameWorldMap.markers(d, panel.heir_tile):
			var at := _mark(m)
			if not _near_screen(at):
				continue
			if not v.is_home() and v.zoom < 2.0 and v.tile_span() >= 20000.0 and str(m["kind"]) not in ["town", "city", GameSettle.KIND]:
				continue   # (a window of the whole land: the home map is a dot, only its towns)
			var kind := str(m["kind"])
			if kind == "town" or kind == GameSettle.KIND:
				_house(at, mpx, ink)
			elif kind == "city":
				_castle(at, mpx, ink)
			else:
				var col: Color = Kit.ACCENT if bool(m["visited"]) else Kit.dim()
				draw_rect(Rect2(at - Vector2(mpx, mpx) * 0.5, Vector2(mpx, mpx)), ink)
				draw_rect(Rect2(at - Vector2(mpx, mpx) * 0.5 + Vector2.ONE, Vector2(mpx, mpx) - Vector2(2, 2)), col)
			KingdomArt.town_mark(self, d, str(m["id"]), at + Vector2(0, -mpx * 1.15), mpx)
			FestivalArt.map_mark(self, d, str(m["id"]), at + Vector2(mpx * 0.9, -mpx * 0.2), mpx)
			if bool(m["here"]):
				draw_arc(at, mpx * 1.4, 0.0, TAU, 20, Color.WHITE, 2.0)
			if str(m["id"]) == panel.selected:
				draw_arc(at, mpx * 1.9, 0.0, TAU, 28, Kit.ACCENT, 3.0)
			if bool(m["known"]):
				labels.append({"at": at, "name": str(m["name"]), "rank": label_rank(m, str(m["id"]) == panel.selected)})
		_draw_far(d, v, mpx, font, ink, labels)
		_draw_names(place_labels(labels, font, 12, mpx, size, HOME_EDGE if v.is_home() else 40.0), font, ink)
		for m in GameWorldMap.landmark_markers(d):
			var lp := _mark(m)
			var q := maxf(2.0, mpx * 0.4)
			draw_colored_polygon(PackedVector2Array([lp + Vector2(0, -q), lp + Vector2(q, 0), lp + Vector2(0, q), lp + Vector2(-q, 0)]), Color(0.95, 0.8, 0.4))
		for m in GameWorldMap.trial_markers(d):
			var tp := _mark(m)
			var tq := maxf(3.0, mpx * 0.55)
			var tcol: Color = Kit.good() if bool(m["passed"]) else Color(0.8, 0.55, 0.95)
			var tri := PackedVector2Array([tp + Vector2(0, -tq), tp + Vector2(tq, tq * 0.8), tp + Vector2(-tq, tq * 0.8)])
			draw_colored_polygon(PackedVector2Array([tri[0] + Vector2(0, -1), tri[1] + Vector2(1.5, 1), tri[2] + Vector2(-1.5, 1)]), ink)
			if bool(m.get("rumour", false)):   # only heard of: a hollow triangle
				draw_polyline(PackedVector2Array([tri[0], tri[1], tri[2], tri[0]]), tcol, 2.0)
			else:
				draw_colored_polygon(tri, tcol)
		for m in GameGates.markers(d):   # the waygates the family has found or that are awake: an arch, in the colour of its state
			var gp := v.tile_px(Vector2i(int(m["x"]), int(m["z"])), size)
			var gq := maxf(3.0, mpx * 0.5)
			var arch := PackedVector2Array([gp + Vector2(-gq, gq), gp + Vector2(-gq, -gq * 0.2), gp + Vector2(-gq * 0.5, -gq), gp + Vector2(gq * 0.5, -gq), gp + Vector2(gq, -gq * 0.2), gp + Vector2(gq, gq), gp + Vector2(gq * 0.4, gq), gp + Vector2(gq * 0.4, -gq * 0.2), gp + Vector2(-gq * 0.4, -gq * 0.2), gp + Vector2(-gq * 0.4, gq)])
			var halo := PackedVector2Array()
			for av in arch:
				halo.append(gp + (av - gp) * 1.35)
			draw_colored_polygon(halo, Color(0.1, 0.08, 0.14))
			draw_colored_polygon(arch, GateArt.icon_color(str(m["mode"])))
			if str(m["id"]) == panel.selected_gate:
				draw_arc(gp, gq * 2.0, 0.0, TAU, 28, Kit.ACCENT, 3.0)
			if v.zoom >= 2.0:
				draw_string_outline(font, gp + Vector2(gq * 1.4, -gq), str(m["name"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, 3, ink)
				draw_string(font, gp + Vector2(gq * 1.4, -gq), str(m["name"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, GateArt.icon_color(str(m["mode"])))
		for m in GameWorldLegends.markers(d):   # the legends the family has heard of
			_beast(m, v.tile_px(Vector2i(int(m["x"]), int(m["z"])), size), mpx, font, ink, v.zoom >= 2.0 or not v.is_home())
		for m in GameTraffic.markers(d):   # the house's caravans, where they are today
			_wagon(m, v.tile_px(Vector2i(int(m["x"]), int(m["z"])), size), mpx, ink)
		if GameTravel.has_pin(d):
			_flag(v.tile_px(GameTravel.pin_tile(d), size), mpx, ink)
		for m in GameMapPins.markers(d):   # the family's own pins: a teardrop with its name beside it, the one the minimap points at in gold
			var pp := v.tile_px(Vector2i(int(m["x"]), int(m["z"])), size)
			if not _near_screen(pp):
				continue
			_drop(pp, mpx, ink, bool(m["tracked"]), int(m["id"]) == panel.selected_pin)
			draw_string_outline(font, pp + Vector2(mpx * 0.9, -mpx * 1.6), str(m["name"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, 3, ink)
			draw_string(font, pp + Vector2(mpx * 0.9, -mpx * 1.6), str(m["name"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(1.0, 0.92, 0.6))
		if panel.selected_spot != GameTravel.NONE:   # the bare spot the card is about: a cross
			var sp := v.tile_px(panel.selected_spot, size)
			draw_line(sp + Vector2(-8, 0), sp + Vector2(8, 0), ink, 4.0)
			draw_line(sp + Vector2(0, -8), sp + Vector2(0, 8), ink, 4.0)
			draw_line(sp + Vector2(-8, 0), sp + Vector2(8, 0), Kit.ACCENT, 2.0)
			draw_line(sp + Vector2(0, -8), sp + Vector2(0, 8), Kit.ACCENT, 2.0)
		if v.is_home():
			GoalView.paint_map(self, d, cell, mpx, v.from_map(Vector2.ZERO, size))   # the goal arrow's marker
		if not GameWorldGen.is_nowhere(panel.heir_tile):
			var hp := v.tile_px(panel.heir_tile, size)
			var r := float(GameWorldMap.setting("heir_px"))
			if v.is_home() and not GameWorldMap.heir_away(panel.heir_tile):   # (the home map with the heir on it: the dot as it always was)
				draw_circle(hp, r * 0.5 + 1.0, ink)
				draw_circle(hp, r * 0.5, Color(0.95, 0.3, 0.3))
			elif Rect2(Vector2.ZERO, size).has_point(hp):
				_heir_mark(hp, r, ink)
			else:   # the heir is off the picture (out in the far world, seen from the home map): an arrow at the edge points the way
				_edge_arrow(hp, r, ink, font)

	## The heir on a window of the far world: a red dot ringed in white and dark, over every mark (a town's house included), big enough to see.
	func _heir_mark(hp: Vector2, r: float, ink: Color) -> void:
		var big := maxf(r, 5.0)
		draw_circle(hp, big + 3.0, ink)
		draw_circle(hp, big + 1.5, Color.WHITE)
		draw_circle(hp, big, Color(0.95, 0.3, 0.3))
		draw_circle(hp, big * 0.35, ink)

	## An arrow on the edge of the picture pointing at the heir (at `hp`, off the picture), with the heir's name beside it.
	func _edge_arrow(hp: Vector2, r: float, ink: Color, font: Font) -> void:
		var tip: Vector2 = panel.edge_point(hp, size, maxf(r, 5.0) * 2.5 + 4.0)
		var dir := (hp - size * 0.5).normalized()
		if dir == Vector2.ZERO:
			return
		var side := Vector2(-dir.y, dir.x)
		var s := maxf(r, 5.0) * 2.2
		var tri := PackedVector2Array([tip, tip - dir * s * 1.6 + side * s, tip - dir * s * 1.6 - side * s])
		var halo := PackedVector2Array([tip + dir * 2.5, tip - dir * (s * 1.6 + 2.0) + side * (s + 2.5), tip - dir * (s * 1.6 + 2.0) - side * (s + 2.5)])
		draw_colored_polygon(halo, ink)
		draw_colored_polygon(tri, Color(0.95, 0.3, 0.3))
		var nm := str(panel.dynasty.heir.name)
		var tw := font.get_string_size(nm, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x
		var lp: Vector2 = tip - dir * (s * 1.6 + 10.0) + Vector2(-tw * 0.5, 4.0)
		lp = Vector2(clampf(lp.x, 2.0, size.x - tw - 2.0), clampf(lp.y, 14.0, size.y - 4.0))
		draw_string_outline(font, lp, nm, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, 3, ink)
		draw_string(font, lp, nm, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color.WHITE)

	## The far world's places on a window of it (and the home map's edge): a town a house, a dungeon a dark square, the wilds a diamond, the
	## names of those the family knows, the one selected ringed.
	func _draw_far(_d: GameDynasty, v: GameMapView, mpx: float, _font: Font, ink: Color, labels: Array) -> void:
		var here_id := str(GameWorldMap.far_here(panel.heir_tile).get("id", ""))
		for m in panel.far_marks():
			var at := v.tile_px(Vector2i(int(m["x"]), int(m["z"])), size)
			if not _near_screen(at):
				continue
			var kind := str(m["kind"])
			var visited := bool(m["visited"])
			if kind == "town" or kind == GameSettle.KIND:
				_house(at, mpx, ink)
				KingdomArt.town_mark(self, panel.dynasty, str(m["id"]), at + Vector2(0, -mpx * 1.15), mpx)
				FestivalArt.map_mark(self, panel.dynasty, str(m["id"]), at + Vector2(mpx * 0.9, -mpx * 0.2), mpx)
			elif kind == "dungeon":
				draw_rect(Rect2(at - Vector2(mpx, mpx) * 0.5, Vector2(mpx, mpx)), ink)
				draw_rect(Rect2(at - Vector2(mpx, mpx) * 0.5 + Vector2.ONE, Vector2(mpx, mpx) - Vector2(2, 2)), Kit.ACCENT if visited else Kit.dim())
			else:
				var q := maxf(3.0, mpx * 0.5)
				var dia := PackedVector2Array([at + Vector2(0, -q), at + Vector2(q, 0), at + Vector2(0, q), at + Vector2(-q, 0)])
				draw_colored_polygon(PackedVector2Array([dia[0] + Vector2(0, -1), dia[1] + Vector2(1, 0), dia[2] + Vector2(0, 1), dia[3] + Vector2(-1, 0)]), ink)
				draw_colored_polygon(dia, Color(0.95, 0.8, 0.4) if visited else Kit.dim())
			if str(m["id"]) == here_id:   # the far place the heir stands in
				draw_arc(at, mpx * 1.4, 0.0, TAU, 20, Color.WHITE, 2.0)
			if str(m["id"]) == panel.selected_far:
				draw_arc(at, mpx * 1.9, 0.0, TAU, 28, Kit.ACCENT, 3.0)
			if bool(m["known"]) and (v.tile_span() < 20000.0 or v.zoom >= 2.0):
				labels.append({"at": at, "name": str(m["name"]), "rank": label_rank(m, str(m["id"]) == panel.selected_far or str(m["id"]) == here_id)})

	const HOME_EDGE := 2.0   # the home map's names stay on its picture

	func _draw_names(placed: Array, font: Font, ink: Color) -> void:
		for l in placed:
			draw_string_outline(font, l["pos"], str(l["name"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, 3, ink)
			draw_string(font, l["pos"], str(l["name"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color.WHITE)

	## How much a place's name matters on a crowded window (lower goes first): the place the heir is in or the one selected, then the towns
	## and cities, then the places the family has been to, then the rest it knows.
	static func label_rank(m: Dictionary, first: bool) -> int:
		if first or bool(m.get("here", false)):
			return 0
		if str(m.get("kind", "")) in ["town", "city"]:
			return 1
		return 2 if bool(m.get("visited", false)) else 3

	## Where the names go (each {at, name, rank}: `at` the mark's pixel): in order of rank (then from the top left), each at the first of
	## right, left, above and below its mark where it lies on no name already placed and stays on the picture, else left out. Returns
	## [{name, pos (the baseline's start), rect}]. A pure function of the list, the font and the picture's size.
	## A label with a `first` is tried there before the four; a name may stand `edge` pixels over the picture's edge.
	static func place_labels(labels: Array, font: Font, font_size: int, mpx: float, area: Vector2, edge: float = 40.0) -> Array:
		var order := labels.duplicate()
		order.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			if int(a["rank"]) != int(b["rank"]):
				return int(a["rank"]) < int(b["rank"])
			var pa: Vector2 = a["at"]
			var pb: Vector2 = b["at"]
			if pa.y != pb.y:
				return pa.y < pb.y
			if pa.x != pb.x:
				return pa.x < pb.x
			return str(a["name"]) < str(b["name"]))
		var asc := font.get_ascent(font_size)
		var h := font.get_height(font_size)
		var room := Rect2(Vector2.ZERO, area).grow(edge)
		var placed: Array = []
		for l in order:
			var at: Vector2 = l["at"]
			var w := font.get_string_size(str(l["name"]), HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
			for pos in ([l["first"]] if l.has("first") else []) + [at + Vector2(mpx * 1.1, -mpx * 0.7), at + Vector2(-mpx * 1.1 - w, -mpx * 0.7), at + Vector2(-w * 0.5, -mpx * 1.4 - h + asc),
					at + Vector2(-w * 0.5, mpx * 1.2 + asc)]:
				var r := Rect2(pos - Vector2(0, asc), Vector2(w, h)).grow(1.0)
				if not room.encloses(r) or placed.any(func(p): return (p["rect"] as Rect2).intersects(r)):
					continue
				placed.append({"name": str(l["name"]), "pos": pos, "rect": r})
				break
		return placed

	## The 2.5D map: the relief model's picture with its billboards, and over it the names, the selection and the marks that have no
	## billboard (trials, waygates, the family's pins, the selected spot, the goal), each at the ground it stands on.
	## A legend the family has heard of (GameWorldLegends): three claw marks on a dark disc, gold for a major one, grey once slain, and its name.
	func _beast(m: Dictionary, at: Vector2, mpx: float, font: Font, ink: Color, named: bool) -> void:
		if not _near_screen(at):
			return
		var major := str(m["rank"]) == "major"
		var r := maxf(7.0, mpx * (1.0 if major else 0.8))
		var col := Color(0.6, 0.6, 0.62) if bool(m["slain"]) else (Color(1.0, 0.78, 0.3) if major else Color(0.95, 0.45, 0.35))
		draw_circle(at, r + 1.5, col)
		draw_circle(at, r, ink)
		for i in 3:
			var x := (float(i) - 1.0) * r * 0.5
			draw_line(at + Vector2(x + r * 0.22, -r * 0.6), at + Vector2(x - r * 0.22, r * 0.6), col, maxf(1.5, r * 0.18))
		if named:
			draw_string_outline(font, at + Vector2(r + 4.0, 4.0), str(m["name"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, 3, ink)
			draw_string(font, at + Vector2(r + 4.0, 4.0), str(m["name"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, col)

	## One of the house's caravans: its wagon on a dark ring, a red one while bandits hold it.
	func _wagon(m: Dictionary, at: Vector2, mpx: float, ink: Color) -> void:
		if not _near_screen(at):
			return
		var r := maxf(8.0, mpx * 1.1)
		draw_circle(at, r + 2.0, Color(0.95, 0.3, 0.3) if bool(m["beset"]) else Color(0.9, 0.86, 0.74))
		draw_circle(at, r, ink)
		var tex := RoadsideArt.glyph_texture("wagon")
		if tex != null:
			draw_texture_rect(tex, Rect2(at - Vector2(r, r) * 0.85, Vector2(r, r) * 1.7), false)

	## The house's caravan under a point of the panel, {} for none.
	func wagon_at(p: Vector2) -> Dictionary:
		for m in GameTraffic.markers(panel.dynasty):
			var t := Vector2i(int(m["x"]), int(m["z"]))
			if (_tile(t) if panel.map3d != null else _view().tile_px(t, size)).distance_to(p) <= 12.0:
				return m
		return {}

	func _draw_3d() -> void:
		var d: GameDynasty = panel.dynasty
		var m3 = panel.map3d
		var on_screen := get_window().get_final_transform() * get_global_transform_with_canvas()   # (the layout is stretched to the window: the model is drawn for the window's own pixels)
		m3.set_view(_view(), size, on_screen.get_scale().x, on_screen.origin)
		m3.sync_marks(GameTravel.pin_tile(d) if GameTravel.has_pin(d) else GameTravel.NONE)
		draw_rect(Rect2(Vector2.ZERO, size), WorldMap3D._rgb(WorldMap3D.setting("background")))
		draw_texture_rect(m3.texture(), m3.picture_rect(), false)
		KingdomArt.realm(self, d, _tile)
		var mpx := float(GameWorldMap.setting("marker_px"))
		var font := ThemeDB.fallback_font
		var ink := Color(0.1, 0.08, 0.14)
		var labels: Array = []
		for m in GameWorldMap.markers(d):
			var at: Vector2 = m3.marker_px(m)
			if not _near_screen(at):
				continue
			if str(m["id"]) == panel.selected:
				draw_arc(at, mpx * 2.2, 0.0, TAU, 28, Kit.ACCENT, 3.0)
			if bool(m["known"]):
				KingdomArt.town_mark(self, d, str(m["id"]), at + Vector2(0, -m3.half_w_px(WorldMap3D.icon_of(m)) - 2.0), mpx)
				FestivalArt.map_mark(self, d, str(m["id"]), at + Vector2(mpx * 0.9, -m3.half_w_px(WorldMap3D.icon_of(m)) * 0.6), mpx)
				var lp := at + Vector2(m3.half_w_px(WorldMap3D.icon_of(m)) + 3.0, 4.0)
				labels.append({"at": at, "name": str(m["name"]), "rank": label_rank(m, str(m["id"]) == panel.selected), "first": lp})
		_draw_names(place_labels(labels, font, 12, m3.half_w_px("town"), size, HOME_EDGE), font, ink)
		for m in GameWorldMap.trial_markers(d):
			var tp := _tile(Vector2i(int(m["x"]), int(m["z"])))
			var tq := maxf(3.0, mpx * 0.55)
			var tcol: Color = Kit.good() if bool(m["passed"]) else Color(0.8, 0.55, 0.95)
			var tri := PackedVector2Array([tp + Vector2(0, -tq), tp + Vector2(tq, tq * 0.8), tp + Vector2(-tq, tq * 0.8)])
			draw_colored_polygon(PackedVector2Array([tri[0] + Vector2(0, -1), tri[1] + Vector2(1.5, 1), tri[2] + Vector2(-1.5, 1)]), ink)
			if bool(m.get("rumour", false)):   # only heard of: a hollow triangle
				draw_polyline(PackedVector2Array([tri[0], tri[1], tri[2], tri[0]]), tcol, 2.0)
			else:
				draw_colored_polygon(tri, tcol)
		for m in GameGates.markers(d):   # a waygate: a square in the colour of its state
			var gp := _tile(Vector2i(int(m["x"]), int(m["z"])))
			var gq := maxf(3.0, mpx * 0.5)
			draw_rect(Rect2(gp - Vector2(gq, gq), Vector2(gq, gq) * 2.0), ink)
			draw_rect(Rect2(gp - Vector2(gq - 1.0, gq - 1.0), Vector2(gq - 1.0, gq - 1.0) * 2.0), GateArt.icon_color(str(m["mode"])))
			if str(m["id"]) == panel.selected_gate:
				draw_arc(gp, gq * 2.0, 0.0, TAU, 28, Kit.ACCENT, 3.0)
		for m in GameWorldLegends.markers(d):   # the legends the family has heard of
			_beast(m, _tile(Vector2i(int(m["x"]), int(m["z"]))), mpx, font, ink, false)
		for m in GameTraffic.markers(d):   # the house's caravans, where they are today
			_wagon(m, _tile(Vector2i(int(m["x"]), int(m["z"]))), mpx, ink)
		for m in GameMapPins.markers(d):
			var pp := _tile(Vector2i(int(m["x"]), int(m["z"])))
			if not _near_screen(pp):
				continue
			_drop(pp, mpx, ink, bool(m["tracked"]), int(m["id"]) == panel.selected_pin)
			draw_string_outline(font, pp + Vector2(mpx * 0.9, -mpx * 1.6), str(m["name"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, 3, ink)
			draw_string(font, pp + Vector2(mpx * 0.9, -mpx * 1.6), str(m["name"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(1.0, 0.92, 0.6))
		if panel.selected_spot != GameTravel.NONE:
			var sp := _tile(panel.selected_spot)
			draw_line(sp + Vector2(-8, 0), sp + Vector2(8, 0), ink, 4.0)
			draw_line(sp + Vector2(0, -8), sp + Vector2(0, 8), ink, 4.0)
			draw_line(sp + Vector2(-8, 0), sp + Vector2(8, 0), Kit.ACCENT, 2.0)
			draw_line(sp + Vector2(0, -8), sp + Vector2(0, 8), Kit.ACCENT, 2.0)
		var g := GoalView.current()
		if not g.is_empty() and g["tile"] != GameGoal.NONE:
			var gt: Vector2i = g["tile"]
			GoalView.paint_map(self, d, Vector2.ZERO, mpx, _at(GameWorldMap.cell_of(gt.x, gt.y)))   # (a cell of no size: the marker goes at the origin given)
		if GameWorldMap.heir_away(panel.heir_tile):   # the heir is out in the far world: an arrow at the edge, the way from the home map to them
			var mid := Vector2i(GameWorldGen.home_size() / 2, GameWorldGen.home_size() / 2)
			var way := Vector2(panel.heir_tile - mid).normalized()
			var p0 := _tile(mid)
			var p1 := _tile(mid + Vector2i(way * float(GameWorldGen.home_size() / 4)))
			if p1 != p0:
				_edge_arrow(size * 0.5 + (p1 - p0).normalized() * 100000.0, float(GameWorldMap.setting("heir_px")), ink, font)

	## One of the family's pins: a teardrop with its point on the place.
	func _drop(at: Vector2, s: float, ink: Color, tracked: bool, chosen: bool) -> void:
		var head := at + Vector2(0, -s * 1.5)
		var col := Kit.ACCENT if tracked else Color(0.55, 0.8, 1.0)
		draw_colored_polygon(PackedVector2Array([at + Vector2(0, 1), head + Vector2(-s * 0.9, 0), head + Vector2(s * 0.9, 0)]), ink)
		draw_circle(head, s * 0.9 + 1.0, ink)
		draw_colored_polygon(PackedVector2Array([at, head + Vector2(-s * 0.75, 0), head + Vector2(s * 0.75, 0)]), col)
		draw_circle(head, s * 0.75, col)
		draw_circle(head, s * 0.28, ink)
		if chosen:
			draw_arc(head, s * 1.6, 0.0, TAU, 24, Color.WHITE, 2.0)

	## A town: a small house, a gable roof over a plank wall.
	func _house(at: Vector2, s: float, ink: Color) -> void:
		var w := s * 0.8
		draw_rect(Rect2(at + Vector2(-w, -s * 0.15), Vector2(w * 2.0, s * 1.0)), ink)
		draw_rect(Rect2(at + Vector2(-w + 1, -s * 0.15 + 1), Vector2(w * 2.0 - 2, s * 1.0 - 2)), Color(0.86, 0.72, 0.5))
		draw_colored_polygon(PackedVector2Array([at + Vector2(-w - 2, -s * 0.1), at + Vector2(0, -s * 1.0), at + Vector2(w + 2, -s * 0.1)]), ink)
		draw_colored_polygon(PackedVector2Array([at + Vector2(-w, -s * 0.2), at + Vector2(0, -s * 0.86), at + Vector2(w, -s * 0.2)]), Color(0.75, 0.28, 0.22))

	## A city: a castle, a curtain wall between two towers with a gate, and a pennant.
	func _castle(at: Vector2, s: float, ink: Color) -> void:
		var w := s * 1.15
		draw_rect(Rect2(at + Vector2(-w - 1, -s * 0.5 - 1), Vector2(w * 2.0 + 2, s * 1.4 + 2)), ink)
		var stone := Color(0.78, 0.76, 0.82)
		draw_rect(Rect2(at + Vector2(-w, -s * 0.5), Vector2(w * 2.0, s * 1.4)), stone)
		for i in 3:   # the battlements along the top
			draw_rect(Rect2(at + Vector2(-w + float(i) * w * 0.9, -s * 0.8), Vector2(w * 0.5, s * 0.35)), stone)
		draw_rect(Rect2(at + Vector2(-s * 0.28, s * 0.25), Vector2(s * 0.56, s * 0.65)), ink)   # the gate
		draw_line(at + Vector2(0, -s * 0.8), at + Vector2(0, -s * 1.5), ink, 1.5)
		draw_colored_polygon(PackedVector2Array([at + Vector2(0, -s * 1.5), at + Vector2(s * 0.7, -s * 1.25), at + Vector2(0, -s * 1.0)]), Color(0.85, 0.2, 0.25))

	## The pin: a flag on a pole standing on its place.
	func _flag(at: Vector2, s: float, ink: Color) -> void:
		draw_line(at, at + Vector2(0, -s * 2.2), ink, 3.0)
		draw_line(at, at + Vector2(0, -s * 2.2), Color.WHITE, 1.0)
		var top := at + Vector2(0, -s * 2.2)
		draw_colored_polygon(PackedVector2Array([top + Vector2(-1, -1), top + Vector2(s * 1.5, s * 0.45), top + Vector2(-1, s * 0.95)]), ink)
		draw_colored_polygon(PackedVector2Array([top, top + Vector2(s * 1.25, s * 0.4), top + Vector2(0, s * 0.8)]), Kit.ACCENT)


func _ready() -> void:
	LessonOffer.offer.call_deferred(get_parent(), "world_map")   # finding dungeons and places
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	set_meta("modal", true)
	set_meta("back_close", func(): queue_free())
	z_index = 20
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.75)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	_skin = Control.new()
	_skin.set_meta(UiSkin.SCROLL_META, true)
	_skin.visible = false
	add_child(_skin)
	if not GameWorldGen.is_nowhere(heir_tile) and not GameWorldGen.in_home(heir_tile.x, heir_tile.y):   # the heir is in the far world: the map looks round them
		_look_at("region", heir_tile)
	if not (WorldMap3D.wanted() and view.is_home()):   # (the flat picture; in 2.5D the relief model is drawn instead, on the home map)
		_rebuild_texture()
	var frame := PanelContainer.new()
	frame.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var m := Kit.overlay_margin(self)
	frame.offset_left = m.x
	frame.offset_right = -m.x
	frame.offset_top = m.y
	frame.offset_bottom = -m.y
	add_child(frame)
	Kit.scroll_sheet(self, frame, m)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	frame.add_child(v)
	var top := HBoxContainer.new()
	v.add_child(top)
	top.add_child(Kit.scroll_title(self, GameWorldMap.text("title")))
	var close := Kit.button("Close", func(): queue_free(), Vector2(100, 34))
	close.name = "Close"
	top.add_child(close)
	var room := UiSettings.room(self)
	var wide := not UiSettings.compact(self) and room.x >= room.y * 1.4
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.name = "Scroll"
	v.add_child(scroll)
	var body: BoxContainer = HBoxContainer.new() if wide else VBoxContainer.new()
	body.add_theme_constant_override("separation", 12)
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(body)
	var inner := room.x - 2.0 * m.x - 40.0   # the width the body has
	var side: float
	var text_w: float
	if wide:
		side = clampf(minf(room.y - 2.0 * m.y - 150.0, inner * 0.55), 160.0, 900.0)
		text_w = maxf(240.0, inner - side - 24.0)
	else:
		side = clampf(minf(inner, room.y * 0.42), 160.0, 900.0)
		text_w = maxf(160.0, inner)
	var left := VBoxContainer.new()
	left.add_theme_constant_override("separation", 6)
	body.add_child(left)
	if WorldMap3D.wanted() and view.is_home():   # the World view is 2.5D: the relief model in place of the flat picture
		map3d = WorldMap3D.new()
		map3d.setup(dynasty, heir_tile)
	canvas = MapCanvas.new()
	(canvas as MapCanvas).panel = self
	canvas.name = "Canvas"
	canvas.custom_minimum_size = Vector2(side, side)
	canvas.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	canvas.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN   # a square, whatever the room beside it
	left.add_child(canvas)
	GraphicsSettings.on_sharpness(canvas, canvas.queue_redraw)   # (a window made larger in the same shape moves nothing here, but has more pixels to draw the model in)
	if map3d != null:
		canvas.add_child(map3d)
	left.add_child(_zoom_row(side))
	left.add_child(_level_row(side))
	level_row.visible = _levels_wanted()
	var here := Kit.label(GameWorldMap.here_line(dynasty, heir_tile), 14, Kit.TEXT)
	here.name = "HereLine"
	here.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	here.custom_minimum_size = Vector2(minf(side, text_w), 0)
	left.add_child(here)
	if not GameWorldGen.is_nowhere(heir_tile):
		var h := Kit.label(GameWorldMap.text("heir", {"heir": dynasty.heir.name, "x": heir_tile.x, "z": heir_tile.y}), 14, Kit.TEXT)
		h.name = "HeirLine"
		h.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		h.custom_minimum_size = Vector2(minf(side, text_w), 0)
		left.add_child(h)
	var right := VBoxContainer.new()
	right.add_theme_constant_override("separation", 6)
	right.custom_minimum_size = Vector2(text_w, 0)
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(right)
	var row := HFlowContainer.new()   # the towns, as keys: for the keyboard, a gamepad and a finger
	row.name = "Towns"
	row.add_theme_constant_override("h_separation", 6)
	row.add_theme_constant_override("v_separation", 6)
	right.add_child(row)
	for mk in GameWorldMap.town_markers(dynasty):
		var id := str(mk["id"])
		var c := GameTravel.card(dynasty, _from(), id)
		var b := Kit.button(GameWorldMap.text("town_key", {"name": c["name"], "distance": GameTravel.distance(int(c["tiles"]), str(c["dir"]))}), func(): select(id), Vector2(0, 38))
		b.name = "Town_" + id
		b.tooltip_text = tip_for(id)
		row.add_child(b)
	pin_row = HFlowContainer.new()   # the family's pins, as keys
	pin_row.name = "Pins"
	pin_row.add_theme_constant_override("h_separation", 6)
	pin_row.add_theme_constant_override("v_separation", 6)
	right.add_child(pin_row)
	far_row = HFlowContainer.new()   # the far places the family knows, as keys
	far_row.name = "FarPlaces"
	far_row.add_theme_constant_override("h_separation", 6)
	far_row.add_theme_constant_override("v_separation", 6)
	right.add_child(far_row)
	gate_row = HFlowContainer.new()   # the waygates the family knows, as keys
	gate_row.name = "Gates"
	gate_row.add_theme_constant_override("h_separation", 6)
	gate_row.add_theme_constant_override("v_separation", 6)
	right.add_child(gate_row)
	_build_keys()
	card = VBoxContainer.new()
	card.name = "Card"
	card.add_theme_constant_override("separation", 6)
	card.custom_minimum_size = Vector2(text_w, 0)
	right.add_child(card)
	for line in [
		[GameWilds.text("map_title") + ": " + ", ".join(GameWorldMap.landmark_lines(dynasty, 6)), "Landmarks"],
		[GameWorldMap.text("trial_title") + ": " + ", ".join(GameWorldMap.trial_lines(dynasty, 4)), "Trials"],
		[GameWorldLegends.text("map_title") + ": " + ", ".join(GameWorldLegends.map_lines(dynasty)), "Legends"],
		[GameWorldMap.text("legend"), "Legend"],
	]:
		var l := Kit.label(str(line[0]), 13, Kit.dim() if line[1] == "Legend" else Kit.TEXT)
		l.name = str(line[1])
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size = Vector2(text_w, 0)
		right.add_child(l)
	_build_card()


## Where the heir is for the map's sums: the tile they stand on, else the family's place's anchor (indoors, or with no sandbox).
func _from() -> Vector2i:
	if not GameWorldGen.is_nowhere(heir_tile):
		return heir_tile
	var a := GameWorldGen.anchor(str(dynasty.world.location))
	return Vector2i(int(a.get("x", 0)), int(a.get("z", 0))) if not a.is_empty() else Vector2i.ZERO


## What the mouse's tooltip (and a long press) says of a town.
func tip_for(id: String) -> String:
	return _with_festival(id, _card_tip(id))


## A town's tip with a word on its festival, today or in the next days.
func _with_festival(id: String, tip: String) -> String:
	var fest := GameFestival.map_line(dynasty, id) if tip != "" else ""
	return tip if fest == "" else "%s\n%s" % [tip, fest]


func _card_tip(id: String) -> String:
	var c := GameTravel.card(dynasty, _from(), id)
	if c.is_empty():
		return ""
	return "%s\n%s" % [GameWorldMap.text("card_title", {"name": c["name"], "kind": c["kind"]}), (GameWorldMap.text("card_here", {"heir": dynasty.heir.name, "name": c["name"]}) if int(c["tiles"]) <= 0 else GameWorldMap.text("card_distance", {"distance": GameTravel.distance(int(c["tiles"]), str(c["dir"])), "heir": dynasty.heir.name}))]


## The keys under the picture: zoom out, zoom in, and back to the heir (fingertip tall on a touch screen).
func _zoom_row(side: float) -> Control:
	var row := HFlowContainer.new()
	row.name = "ZoomRow"
	row.add_theme_constant_override("h_separation", 6)
	row.add_theme_constant_override("v_separation", 6)
	row.custom_minimum_size = Vector2(minf(side, 600.0), 0)
	var out := Kit.button(GameWorldMap.text("btn_zoom_out"), func(): _zoom_by(-1), Vector2(56, 38))
	out.name = "ZoomOut"
	row.add_child(out)
	var inn := Kit.button(GameWorldMap.text("btn_zoom_in"), func(): _zoom_by(1), Vector2(56, 38))
	inn.name = "ZoomIn"
	row.add_child(inn)
	var find := Kit.button(GameWorldMap.text("btn_centre", {"heir": dynasty.heir.name}), func(): _find_heir(), Vector2(0, 38))
	find.name = "FindHeir"
	row.add_child(find)
	zoom_label = Kit.label("", 14, Kit.dim())
	zoom_label.name = "ZoomLine"
	zoom_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(zoom_label)
	_sync_zoom_label()
	return row


func _zoom_by(dir: int) -> void:
	zoom_step(dir, canvas.size * 0.5, canvas.size)


## One step of zoom (a key, the wheel). On a window of the far world, zooming out from the widest picture goes to the next wider level and
## zooming in from the closest to the next closer one (never into the home map: that is its own key); the home map zooms as it always did.
func zoom_step(dir: int, focus_px: Vector2, side: Vector2, wheel := false) -> void:
	if not view.is_home() and map3d == null:
		var ids := GameMapWindow.ids()
		var at := ids.find(view.level)
		var near_min := view.zoom <= GameMapView.setting("zoom_min") + 0.001
		var near_max := view.zoom >= GameMapView.setting("zoom_max") - 0.001
		if dir < 0 and near_min and at < ids.size() - 1:
			_look_at(str(ids[at + 1]), view.tile_at(focus_px, side))
			view_changed()
			return
		if dir > 0 and near_max and at > 1:
			_look_at(str(ids[at - 1]), view.tile_at(focus_px, side))
			view_changed()
			return
	view.step(dir, focus_px, side, wheel)
	view_changed()


## Looks at a level round a tile: the view, the window's raster and (on the home map in 2.5D) the relief model are set for it.
func _look_at(id: String, focus: Vector2i) -> void:
	view.set_level(id, focus)
	win = GameMapWindow.home() if view.is_home() else GameMapWindow.around(view.level, focus)
	if is_inside_tree() or canvas != null:
		_use_3d(WorldMap3D.wanted() and view.is_home())
	if map3d == null:
		_rebuild_texture()
	if level_row != null:
		level_row.visible = true


func _rebuild_texture() -> void:
	image = make_window_image(dynasty, win)
	texture = ImageTexture.create_from_image(image)


## The relief model on (the World view is 2.5D and the map shows the home map) or off (a window on the far world is the flat picture).
func _use_3d(on: bool) -> void:
	if on and map3d == null and canvas != null:
		map3d = WorldMap3D.new()
		map3d.setup(dynasty, heir_tile)
		canvas.add_child(map3d)
	elif not on and map3d != null:
		map3d.queue_free()
		map3d = null


## Where on the edge of a picture of `area` pixels (`inset` in from it) the line from its middle to `at` leaves it: `at` itself when it is
## that far inside. Where the arrow to a heir off the picture is drawn.
static func edge_point(at: Vector2, area: Vector2, inset: float) -> Vector2:
	var c := area * 0.5
	var dv := at - c
	var half := (c - Vector2(inset, inset)).max(Vector2.ZERO)
	var t := 1.0
	if absf(dv.x) > half.x:
		t = minf(t, half.x / absf(dv.x))
	if absf(dv.y) > half.y:
		t = minf(t, half.y / absf(dv.y))
	return c + dv * t


## The marks of the far world in the picture (and a little beyond): GameFarTravel's, for the picture, the keys and the taps.
func far_marks() -> Array:
	var r := view.visible_rect()
	return GameFarTravel.marks(dynasty, Rect2i(r.grow(r.size.x * 0.1)))


## Looks at the heir in the level the map is at (the home map when the heir is on it, else a window round them).
func _find_heir() -> void:
	var at := _from()
	if view.is_home() and not GameWorldGen.in_home(at.x, at.y):
		_look_at("region", at)
	elif not view.is_home():
		_look_at(view.level, at)
	else:
		view.centre_on_tile(at)
	view_changed()


## A level key: the home map, or a window on the far world round the heir (else round what the picture looks at).
func go_level(id: String) -> void:
	var focus := view.focus_tile()
	if id == "home":
		focus = _from() if GameWorldGen.in_home(_from().x, _from().y) else Vector2i(GameWorldGen.home_size() / 2, GameWorldGen.home_size() / 2)
	elif not GameWorldGen.is_nowhere(heir_tile) and view.is_home():
		focus = heir_tile if not GameWorldGen.in_home(heir_tile.x, heir_tile.y) else focus
	_look_at(id, focus)
	view_changed()


## Whether the level keys show: once the family could use the far world (it owns an airship, has a far place on record or the heir is out
## there) or the map is already a window on it. Before that the map is the home map as it always was, with nothing added to it.
func _levels_wanted() -> bool:
	return not view.is_home() or GameAirship.owned(dynasty) or not dynasty.far_known.is_empty() or (not GameWorldGen.is_nowhere(heir_tile) and not GameWorldGen.in_home(heir_tile.x, heir_tile.y))


## The keys that choose the level of the picture (GameMapWindow's levels).
func _level_row(side: float) -> Control:
	level_row = HFlowContainer.new()
	level_row.name = "LevelRow"
	level_row.add_theme_constant_override("h_separation", 6)
	level_row.add_theme_constant_override("v_separation", 6)
	level_row.custom_minimum_size = Vector2(minf(side, 600.0), 0)
	for id in GameMapWindow.ids():
		var lid := str(id)
		var b := Kit.button(GameFarTravel.text("btn_level", {"level": GameMapWindow.level_name(lid)}), func(): go_level(lid), Vector2(0, 38))
		b.name = "Level_" + lid
		level_row.add_child(b)
	return level_row


## The view moved or zoomed: the picture is drawn again (a window on the far world is cut afresh when the picture nears its edge).
func view_changed() -> void:
	if not view.is_home() and map3d == null and not win.holds(view.visible_rect()):
		win = GameMapWindow.around(view.level, view.focus_tile())
		_rebuild_texture()
	_sync_zoom_label()
	if canvas != null:
		canvas.queue_redraw()


func _sync_zoom_label() -> void:
	if zoom_label != null:
		zoom_label.text = GameWorldMap.text("view_line", {"zoom": snappedf(view.zoom, 0.1)})
		if not view.is_home():
			zoom_label.text += " " + GameFarTravel.text("level_line", {"level": GameMapWindow.level_name(view.level), "step": GameText.num(int(GameMapWindow.def(view.level)["step"]))})


## The rows of keys for the family's pins and the waygates it knows (drawn again when they change).
func _build_keys() -> void:
	for row in [pin_row, gate_row, far_row]:
		for c in row.get_children():
			row.remove_child(c)
			c.queue_free()
	var title := Kit.label(GameWorldMap.text("mypin_title_list") + ":", 14, Kit.dim())
	title.name = "PinsTitle"
	pin_row.add_child(title)
	var pins := GameMapPins.markers(dynasty)
	if pins.is_empty():
		var none := Kit.label(GameWorldMap.text("mypin_list_none"), 14, Kit.dim())
		none.name = "PinsNone"
		none.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		none.custom_minimum_size = Vector2(240, 0)
		pin_row.add_child(none)
	for m in pins:
		var id := int(m["id"])
		var b := Kit.button(str(m["name"]), func(): select_pin(id), Vector2(0, 38))
		b.name = "PinKey_%d" % id
		pin_row.add_child(b)
	var from := _from()
	var shown := 0
	var rows: Array = dynasty.far_known.duplicate()
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return GameTravel.tiles(from, Vector2i(int(a["x"]), int(a["z"]))) < GameTravel.tiles(from, Vector2i(int(b["x"]), int(b["z"]))))
	for r in rows:
		if shown >= 12:
			break
		shown += 1
		var fid := str(r["id"])
		var at := Vector2i(int(r["x"]), int(r["z"]))
		var fb := Kit.button("%s (%s)" % [r["name"], GameTravel.distance(GameTravel.tiles(from, at), GameTravel.compass(from, at))], func(): select_far(fid), Vector2(0, 38))
		fb.name = "FarKey_" + GameFarTravel.node_id(fid)
		far_row.add_child(fb)
	far_row.visible = shown > 0   # (nothing, not even its gap, until the family has a far place on record)
	for g in GameGates.markers(dynasty):
		var gid := str(g["id"])
		var c := GameGateTrips.card(dynasty, _from(), gid)
		var gb := Kit.button("%s (%d %s)" % [c["name"], c["tiles"], c["dir"]], func(): select_gate(gid), Vector2(0, 38))
		gb.name = "GateKey_" + gid
		gate_row.add_child(gb)


func _clear_selection() -> void:
	trip = {}
	selected_far = ""
	selected = ""
	selected_gate = ""
	selected_pin = 0
	selected_spot = GameTravel.NONE


func _show_selection() -> void:
	_build_card()
	if canvas != null:
		canvas.queue_redraw()


## A click, tap or key on a town: its card comes up.
func select(id: String) -> void:
	if not GameTravel.is_town(id):
		return
	_clear_selection()
	selected = id
	_show_selection()


## A tap or key on a far place (a mark of GameFarTravel): its card comes up.
func select_far(id: String) -> void:
	if GameFarTravel.mark(dynasty, id).is_empty():
		return
	_clear_selection()
	selected_far = id
	_show_selection()


## What the mouse's tooltip says of a far place.
func far_tip(id: String) -> String:
	var m := GameFarTravel.mark(dynasty, id)
	if m.is_empty():
		return ""
	var from := _from()
	var at := Vector2i(int(m["x"]), int(m["z"]))
	return _with_festival(id, "%s\n%s" % [GameFarTravel.text("far_title", {"name": m["name"], "kind": GameFarTravel.kind_name(str(m["kind"]))}),
		GameFarTravel.text("far_distance", {"distance": GameTravel.distance(GameTravel.tiles(from, at), GameTravel.compass(from, at)), "heir": dynasty.heir.name})])


## A tap or key on a waygate the family knows.
func select_gate(id: String) -> void:
	if not GameGates.has(id):
		return
	_clear_selection()
	selected_gate = id
	_show_selection()


## A tap or key on one of the family's pins.
func select_pin(id: int) -> void:
	if GameMapPins.find(dynasty, id).is_empty():
		return
	_clear_selection()
	selected_pin = id
	_show_selection()


## A tap on bare ground: its card offers a pin there.
func select_spot(tile: Vector2i) -> void:
	if not GameWorldGen.in_world(tile.x, tile.y):
		return
	_clear_selection()
	selected_spot = tile
	_show_selection()


## Draws the card of what is selected afresh (the pin and the gold change what it shows).
func _build_card() -> void:
	for c in card.get_children():
		card.remove_child(c)
		c.queue_free()
	name_box = null
	note_box = null
	if selected_pin > 0:
		_card_pin()
	elif selected_far != "":
		_card_far()
	elif selected_gate != "":
		_card_gate()
	elif selected_spot != GameTravel.NONE:
		_card_spot()
	else:
		_card_town()


func _card_town() -> void:
	if selected == "":
		var none := Kit.label(GameWorldMap.text("card_none"), 14, Kit.dim())
		none.name = "CardNone"
		none.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		none.custom_minimum_size = Vector2(card.custom_minimum_size.x, 0)
		card.add_child(none)
		return
	var info := GameTravel.card(dynasty, _from(), selected)
	var width := card.custom_minimum_size.x
	var slot := PanelSkin.row(_skin, Color("#232036"))
	slot.name = "CardBox"
	card.add_child(slot)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 6)
	slot.add_child(col)
	var title := PanelSkin.label(_skin, GameWorldMap.text("card_title", {"name": info["name"], "kind": info["kind"]}), 18, Kit.ACCENT)
	title.name = "CardTitle"
	col.add_child(title)
	_held_line(col, selected)
	var dist_text := GameWorldMap.text("card_here", {"heir": dynasty.heir.name, "name": info["name"]}) if bool(info["here"]) and not GameWorldGen.is_nowhere(heir_tile) \
		else GameWorldMap.text("card_distance", {"distance": GameTravel.distance(int(info["tiles"]), str(info["dir"])), "heir": dynasty.heir.name})
	var dist := PanelSkin.label(_skin, dist_text, 15, Kit.TEXT)
	dist.name = "CardDistance"
	dist.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(dist)
	var fare := PanelSkin.label(_skin, GameWorldMap.text("card_fare", {"gold": GameText.num(int(info["fare"])), "time": str(info.get("time", ""))}), 15, Kit.dim())
	fare.name = "CardFare"
	fare.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(fare)
	if not bool(info["here"]):
		var foot := PanelSkin.label(_skin, GameWalkTrip.foot_line(dynasty, int(info["tiles"])), 15, Kit.dim())   # how long on foot, as the crow flies
		foot.name = "CardFoot"
		foot.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		col.add_child(foot)
	var keys := HFlowContainer.new()
	keys.add_theme_constant_override("h_separation", 6)
	keys.add_theme_constant_override("v_separation", 6)
	col.add_child(keys)
	var pinned := GameTravel.pin_place(dynasty) == selected
	var pin := PanelSkin.button(_skin, GameWorldMap.text("btn_unpin" if pinned else "btn_pin"), func(): _pin(), Vector2(0, 40))
	pin.name = "PinButton"
	keys.add_child(pin)
	var walk := PanelSkin.button(_skin, GameWorldMap.text("btn_walk"), func(): _ask_walk(GameTravel.anchor_tile(selected), GameTravel.name_of(selected), selected), Vector2(0, 40))
	walk.name = "WalkButton"
	var walk_why := ""
	if bool(info["here"]) and not GameWorldGen.is_nowhere(heir_tile):
		walk_why = GameWorldMap.text("book_same", {"heir": dynasty.heir.name, "name": info["name"]})
	elif sb == null:
		walk_why = GameWorldMap.text("book_indoors", {"heir": dynasty.heir.name})
	else:
		walk_why = GameWalkTrip.refusal(sb)
	walk.disabled = walk_why != ""
	keys.add_child(walk)
	var book := PanelSkin.button(_skin, GameWorldMap.text("btn_book"), func(): _book(), Vector2(0, 40))
	book.name = "BookButton"
	var why := GameTravel.refusal(sb, selected) if sb != null else GameWorldMap.text("book_indoors", {"heir": dynasty.heir.name})
	book.disabled = why != ""
	keys.add_child(book)
	var fly_why := ""
	if sb != null and GameAirship.owned(dynasty) and GameAirship.moored(dynasty) == GameFarTravel.berth_here(sb) and not bool(info["here"]):
		# the family's airship rides at this town's mast: fly from it (GameAirship)
		var fly := PanelSkin.button(_skin, GameAirship.text("map_fly"), func(): _fly(), Vector2(0, 40))
		fly.name = "FlyButton"
		fly_why = GameAirship.fly_refusal(sb, selected)
		fly.disabled = fly_why != ""
		keys.add_child(fly)
	if _trip_box(col, selected):
		return
	# What shuts a key is said as text under the keys, never in a tooltip (a finger has none).
	var reason_text := why if why != "" else (walk_why if walk_why != "" else fly_why)
	if reason_text != "":
		var reason := PanelSkin.reason(_skin, reason_text, true, 14)
		reason.name = "Reason"
		reason.custom_minimum_size = Vector2(maxf(120.0, width - 40.0), 0)
		col.add_child(reason)


## The card's box and its column, as the town's card dresses them.
func _card_box() -> VBoxContainer:
	var slot := PanelSkin.row(_skin, Color("#232036"))
	slot.name = "CardBox"
	card.add_child(slot)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 6)
	slot.add_child(col)
	return col


func _line(col: Control, text: String, nm: String, size: int = 15, color: Color = Kit.TEXT) -> Label:
	var l := PanelSkin.label(_skin, text, size, color)
	l.name = nm
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(maxf(120.0, card.custom_minimum_size.x - 40.0), 0)
	col.add_child(l)
	return l


func _keys(col: Control) -> HFlowContainer:
	var keys := HFlowContainer.new()
	keys.add_theme_constant_override("h_separation", 6)
	keys.add_theme_constant_override("v_separation", 6)
	col.add_child(keys)
	return keys


func _reason(col: Control, text: String) -> void:
	if text == "":
		return
	var reason := PanelSkin.reason(_skin, text, true, 14)
	reason.name = "Reason"
	reason.custom_minimum_size = Vector2(maxf(120.0, card.custom_minimum_size.x - 40.0), 0)
	col.add_child(reason)


## Plans a walk from the card to `goal` (GameWalkTrip.plan) and shows how far and how long it is, with Set out and Not now; the card
## is drawn again with it. `place` is what the walk is for ("gate:<id>", "pin:<id>" or a town's id).
func _ask_walk(goal: Vector2i, nm: String, place: String) -> void:
	if sb == null:
		return
	trip = GameWalkTrip.plan(sb, goal, nm, place, PLAN_MS)
	_build_card()


## A long walk's route is found a little each frame (GameWalkTrip.more), the card saying how far it has got, so the map never stalls.
func _process(_delta: float) -> void:
	if trip.is_empty() or bool(trip.get("done", true)) or sb == null:
		return
	trip = GameWalkTrip.more(sb, trip, PLAN_MS)
	if bool(trip["done"]):
		_build_card()
	else:
		var l := find_child("WalkConfirm", true, false) as Label
		if l != null:
			l.text = GameWalkTrip.text("planning", {"tiles": GameText.num(int(trip["tiles"]))})


## The planned walk under a card whose walk is for `place`: its line and the keys to set out or not, or why there is no walk. True when shown.
func _trip_box(col: Control, place: String) -> bool:
	if trip.is_empty() or str(trip.get("place", "")) != place:
		return false
	if not bool(trip.get("done", true)):
		_line(col, GameWalkTrip.text("planning", {"tiles": GameText.num(int(trip["tiles"]))}), "WalkConfirm", 16, Kit.dim())
		var stop := PanelSkin.button(_skin, GameWalkTrip.text("btn_cancel"), func():
			trip = {}
			_build_card(), Vector2(0, 40))
		stop.name = "WalkCancelButton"
		_keys(col).add_child(stop)
		return true
	if not bool(trip["ok"]):
		_reason(col, str(trip["why"]))
		return true
	_line(col, str(trip["line"]), "WalkConfirm", 16, Kit.ACCENT)
	var keys := _keys(col)
	var go := PanelSkin.button(_skin, GameWalkTrip.text("btn_go"), func(): _set_out(), Vector2(0, 40))
	go.name = "WalkGoButton"
	keys.add_child(go)
	var no := PanelSkin.button(_skin, GameWalkTrip.text("btn_cancel"), func():
		trip = {}
		_build_card(), Vector2(0, 40))
	no.name = "WalkCancelButton"
	keys.add_child(no)
	return true


## Sets out on the planned walk: the heir is moved along it at once and the days go by (GameWalkTrip.go); the map closes.
func _set_out() -> void:
	if sb == null or trip.is_empty():
		return
	var r := GameWalkTrip.go(sb, trip)
	trip = {}
	_say(str(r["text"]), bool(r["ok"]))
	if not bool(r["ok"]):
		_build_card()


## A line to type in (the pin's name or its note), as wide as the card.
func _edit(col: Control, hint: String, value: String, max_len: int, nm: String) -> LineEdit:
	var e := LineEdit.new()
	e.name = nm
	e.placeholder_text = hint
	e.text = value
	e.max_length = max_len
	e.custom_minimum_size = Vector2(maxf(120.0, card.custom_minimum_size.x - 40.0), UiSettings.tap_h(36.0))
	col.add_child(e)
	return e


## The card of a bare spot: where it is, and a pin to drop there with a name and a note.
func _card_spot() -> void:
	var col := _card_box()
	var from := _from()
	_line(col, GameWorldMap.text("spot_title"), "CardTitle", 18, Kit.ACCENT)
	_line(col, GameWorldMap.text("spot_line", {"tiles": GameTravel.tiles(from, selected_spot), "dir": GameTravel.compass(from, selected_spot), "heir": dynasty.heir.name,
		"x": selected_spot.x, "z": selected_spot.y}), "CardDistance")
	name_box = _edit(col, GameWorldMap.text("pin_name_hint"), "", int(GameMapPins.setting("name_max")), "PinName")
	note_box = _edit(col, GameWorldMap.text("pin_note_hint"), "", int(GameMapPins.setting("note_max")), "PinNote")
	var drop := PanelSkin.button(_skin, GameWorldMap.text("btn_drop"), func(): _drop_pin(), Vector2(0, 40))
	drop.name = "DropButton"
	var spot_keys := _keys(col)
	spot_keys.add_child(drop)
	var near := _spot_refusal()
	drop.disabled = near != ""
	var why := near
	if not GameWorldGen.in_home(selected_spot.x, selected_spot.y):   # the far world: fly there, or chart its block
		why = _far_keys(col, spot_keys, selected_spot, "", near)
	_reason(col, why)


## The keys of a far spot or place: fly there (the airship), pass through its beacon, chart its block. Returns the reason that shuts the first
## closed key (or `first`), said under the keys as text.
func _far_keys(col: Control, keys: HFlowContainer, tile: Vector2i, id: String, first: String) -> String:
	var reason := first
	var fly_why := GameFarTravel.text("fly_no_ship") if not GameAirship.owned(dynasty) else (GameTravel.text("book_indoors", {"heir": dynasty.heir.name}) if sb == null else "")
	if fly_why == "" and sb != null:
		fly_why = GameAirship.fly_refusal(sb, id) if GameFarTravel.is_berth(id) else GameFarTravel.spot_refusal(sb, tile)
	var fly := PanelSkin.button(_skin, GameFarTravel.text("btn_fly_far"), func(): _fly_far(tile, id), Vector2(0, 40))
	fly.name = "FlyFarButton"
	fly.disabled = fly_why != ""
	keys.add_child(fly)
	if reason == "":
		reason = fly_why
	if id != "" and GameFarTravel.is_beacon(dynasty, id):
		var bw := GameTravel.text("book_indoors", {"heir": dynasty.heir.name}) if sb == null else GameFarTravel.beacon_refusal(sb, id)
		var bb := PanelSkin.button(_skin, GameFarTravel.text("btn_beacon"), func(): _beacon_far(id), Vector2(0, 40))
		bb.name = "BeaconButton"
		bb.disabled = bw != ""
		keys.add_child(bb)
		if reason == "":
			reason = bw
	var blk := GameFarPlaces.block_of(tile.x, tile.y)
	var cw := GameFarTravel.chart_why(dynasty, blk, _from())
	var chart := PanelSkin.button(_skin, GameFarTravel.text("btn_chart", {"gold": GameText.num(GameFarTravel.chart_cost(dynasty))}), func(): _chart_far(blk), Vector2(0, 40))
	chart.name = "ChartButton"
	chart.disabled = cw != ""
	keys.add_child(chart)
	if reason == "":
		reason = cw
	return reason


func _fly_far(tile: Vector2i, id: String) -> void:
	if sb == null:
		return
	var r := sb.fly_airship(id) if GameFarTravel.is_berth(id) else sb.fly_to_spot(tile)
	if bool(r["ok"]):
		_say(str(r["text"]), true)
	else:
		_build_card()


func _beacon_far(id: String) -> void:
	if sb == null:
		return
	var r := sb.beacon_to(id)
	if bool(r["ok"]):
		_say(str(r["text"]), true)
	else:
		_build_card()


func _chart_far(b: Vector2i) -> void:
	var r := GameFarTravel.chart(dynasty, b, _from())
	if bool(r["ok"]):
		_say(str(r["text"]), false)
		_changed()
	_show_selection()


## A town of the house's own says so on its card (nothing for any other).
func _held_line(col: Control, id: String) -> void:
	var h := GameKingdom.holding(dynasty, id)
	if not h.is_empty():
		_line(col, GameKingdom.worded(h, "map_note", {"order": GameText.num(int(h["order"])), "word": GameKingdom.order_word(int(h["order"])), "homes": GameText.num(int(h["homes"])), "tier": GameSettle.tier(int(h["homes"]))["name"]}), "CardHeld", 15, Kit.TEXT)
		var more := GameWatch.map_note(dynasty, h)   # a host gathering against it, or holding it
		if more != "":
			_line(col, more, "CardThreat", 15, Kit.bad())
	var realm := GameCrown.map_note(dynasty, id)   # what it is in the realm: its capital, sworn to it, or held back from the heir
	if realm != "":
		_line(col, realm, "CardRealm", 15, Kit.bad() if GameCrown.is_back(dynasty, id) else Kit.ACCENT)
	var pact := GameLeague.map_note(dynasty, id)   # a town the house deals with
	if pact != "":
		_line(col, pact, "CardPact", 15, Kit.TEXT)
	var n := 0
	for m in GameTownMemory.town_lines(dynasty, id):   # what its people remember of the family's deeds
		_line(col, str(m["text"]), "CardMemory%d" % n, 14, [Kit.bad(), Kit.TEXT, Kit.good()][int(m["tone"]) + 1])
		n += 1


## The card of a far place: its name and kind, whether the family has been there, how far, and what can be done from here.
func _card_far() -> void:
	var m := GameFarTravel.mark(dynasty, selected_far)
	var col := _card_box()
	if m.is_empty():
		_line(col, GameWorldMap.text("card_none"), "CardNone", 14, Kit.dim())
		return
	var from := _from()
	var at := Vector2i(int(m["x"]), int(m["z"]))
	_line(col, GameFarTravel.text("far_title", {"name": m["name"], "kind": GameFarTravel.kind_name(str(m["kind"]))}), "CardTitle", 18, Kit.ACCENT)
	_held_line(col, selected_far)
	_line(col, GameFarTravel.text("far_distance", {"distance": GameTravel.distance(GameTravel.tiles(from, at), GameTravel.compass(from, at)), "heir": dynasty.heir.name}), "CardDistance")
	_line(col, GameFarTravel.text("far_known" if bool(m["visited"]) else ("far_charted" if bool(m["charted"]) else "far_unknown")), "CardState", 15, Kit.dim())
	if bool(m["known"]) and str(m["kind"]) == "dungeon":
		_line(col, GameFarDungeons.card(dynasty, selected_far), "CardDungeon")
	var keys := _keys(col)
	var pinned := GameTravel.has_pin(dynasty) and GameTravel.pin_tile(dynasty) == at
	var pin := PanelSkin.button(_skin, GameFarTravel.text("btn_unpin_far" if pinned else "btn_pin_far"), func(): _pin_far(at, str(m["name"])), Vector2(0, 40))
	pin.name = "PinButton"
	keys.add_child(pin)
	_reason(col, _far_keys(col, keys, at, selected_far if str(m["kind"]) == "town" else "", ""))


func _pin_far(at: Vector2i, nm: String) -> void:
	if GameTravel.has_pin(dynasty) and GameTravel.pin_tile(dynasty) == at:
		GameTravel.clear_pin(dynasty)
	else:
		GameTravel.set_pin_point(dynasty, at.x, at.y, nm)
	_changed()
	_show_selection()


## Why a pin cannot go down on the selected spot, or "".
func _spot_refusal() -> String:
	if dynasty.map_pins.size() >= int(GameMapPins.setting("max")):
		return GameWorldMap.text("mypin_full", {"max": GameMapPins.setting("max")})
	for p in dynasty.map_pins:
		if Vector2(Vector2i(int(p["x"]), int(p["z"])) - selected_spot).length() <= float(GameMapPins.setting("clear_tiles")):
			return GameWorldMap.text("mypin_near", {"tiles": GameMapPins.setting("clear_tiles"), "name": p["name"]})
	return ""


func _drop_pin() -> void:
	var r := GameMapPins.add(dynasty, selected_spot.x, selected_spot.y, name_box.text if name_box != null else "", note_box.text if note_box != null else "")
	if not bool(r["ok"]):
		_build_card()
		return
	var p := GameMapPins.find(dynasty, int(r["id"]))
	_say(GameWorldMap.text("mypin_dropped", {"x": p["x"], "z": p["z"], "name": p["name"]}), false)
	_changed()
	select_pin(int(r["id"]))


## The card of one of the family's pins: its note, to change; point the minimap at it; take it down.
func _card_pin() -> void:
	var p := GameMapPins.find(dynasty, selected_pin)
	var col := _card_box()
	var from := _from()
	_line(col, GameWorldMap.text("mypin_title", {"name": p["name"]}), "CardTitle", 18, Kit.ACCENT)
	_line(col, GameMapPins.line(p, from), "CardDistance")
	_line(col, str(p["note"]) if str(p["note"]) != "" else GameWorldMap.text("mypin_none"), "PinNoteText", 15, Kit.TEXT if str(p["note"]) != "" else Kit.dim())
	name_box = _edit(col, GameWorldMap.text("pin_name_hint"), str(p["name"]), int(GameMapPins.setting("name_max")), "PinName")
	note_box = _edit(col, GameWorldMap.text("pin_note_hint"), str(p["note"]), int(GameMapPins.setting("note_max")), "PinNote")
	var keys := _keys(col)
	var save := PanelSkin.button(_skin, GameWorldMap.text("btn_save_pin"), func(): _save_pin(), Vector2(0, 40))
	save.name = "SaveButton"
	keys.add_child(save)
	var tracked := GameMapPins.tracking(dynasty, selected_pin)
	var track := PanelSkin.button(_skin, GameWorldMap.text("btn_untrack_pin" if tracked else "btn_track_pin"), func(): _track_pin(), Vector2(0, 40))
	track.name = "TrackButton"
	keys.add_child(track)
	var down := PanelSkin.button(_skin, GameWorldMap.text("btn_remove_pin"), func(): _remove_pin(), Vector2(0, 40))
	down.name = "RemoveButton"
	keys.add_child(down)
	var pin_at := Vector2i(int(p["x"]), int(p["z"]))
	var walk := PanelSkin.button(_skin, GameWalkTrip.text("btn_walk"), func(): _ask_walk(pin_at, str(p["name"]), "pin:%d" % selected_pin), Vector2(0, 40))
	walk.name = "PinWalkButton"
	var walk_why := GameWorldMap.text("book_indoors", {"heir": dynasty.heir.name}) if sb == null else GameWalkTrip.refusal(sb)
	walk.disabled = walk_why != "" or GameTravel.tiles(from, pin_at) <= 1
	keys.add_child(walk)
	if not _trip_box(col, "pin:%d" % selected_pin):
		_reason(col, walk_why)


func _save_pin() -> void:
	if GameMapPins.update(dynasty, selected_pin, name_box.text if name_box != null else "", note_box.text if note_box != null else ""):
		_say(GameWorldMap.text("mypin_saved", {"name": GameMapPins.find(dynasty, selected_pin)["name"]}), false)
		_changed()
		_show_selection()


func _track_pin() -> void:
	GameMapPins.track(dynasty, selected_pin)
	_changed()
	_show_selection()


func _remove_pin() -> void:
	var p := GameMapPins.find(dynasty, selected_pin)
	if p.is_empty():
		return
	GameMapPins.remove(dynasty, selected_pin)
	_say(GameWorldMap.text("mypin_removed", {"name": p["name"]}), false)
	_clear_selection()
	_changed()
	_show_selection()


## The family's pins changed: the keys are drawn again and the screen is told so it saves.
func _changed() -> void:
	_build_keys()
	if on_change.is_valid():
		on_change.call()


## The card of a waygate: its state and place, and the two ways to use it from the map.
func _card_gate() -> void:
	var c := GameGateTrips.card(dynasty, _from(), selected_gate)
	var col := _card_box()
	_line(col, GameWorldMap.text("gate_title", {"name": c["name"], "mode": c["mode_name"]}), "CardTitle", 18, Kit.ACCENT)
	_line(col, GameWorldMap.text("gate_where", {"place": c["place"], "tiles": c["tiles"], "dir": c["dir"], "heir": dynasty.heir.name}), "CardDistance")
	var keys := _keys(col)
	var walk := PanelSkin.button(_skin, GameWorldMap.text("gate_btn_walk"), func(): _ask_walk(GameGates.front_of(dynasty, selected_gate), str(c["name"]), "gate:" + selected_gate), Vector2(0, 40))
	walk.name = "GateWalkButton"
	var walk_why := ""
	if sb == null:
		walk_why = GameWorldMap.text("book_indoors", {"heir": dynasty.heir.name})
	else:
		walk_why = GameWalkTrip.refusal(sb)
	walk.disabled = walk_why != ""
	keys.add_child(walk)
	var go := PanelSkin.button(_skin, GameWorldMap.text("gate_btn_go"), func(): _step_gate(), Vector2(0, 40))
	go.name = "GateGoButton"
	var why := GameGateTrips.refusal(sb, selected_gate) if sb != null else GameWorldMap.text("book_indoors", {"heir": dynasty.heir.name})
	go.disabled = why != ""
	keys.add_child(go)
	if _trip_box(col, "gate:" + selected_gate):
		return
	_reason(col, why if why != "" else walk_why)   # what shuts a key is said as text under the keys, never in a tooltip


func _step_gate() -> void:
	if sb == null:
		return
	var r := GameGateTrips.go(sb, selected_gate)
	if bool(r["ok"]):
		_say(str(r["text"]), true)
	else:
		_build_card()
		canvas.queue_redraw()


func _pin() -> void:
	if GameTravel.pin_place(dynasty) == selected:
		GameTravel.clear_pin(dynasty)
		_say(GameWorldMap.text("pin_removed", {"name": GameTravel.name_of(selected)}), false)
	else:
		GameTravel.set_pin(dynasty, selected)
		var c := GameTravel.card(dynasty, _from(), selected)
		_say(GameWorldMap.text("pin_set", {"name": c["name"], "distance": GameTravel.distance(int(c["tiles"]), str(c["dir"]))}), false)
	_build_card()
	canvas.queue_redraw()


func _book() -> void:
	if sb == null:
		return
	var r := sb.book_travel(selected)
	if bool(r["ok"]):
		_say(str(r["text"]), true)
	else:
		_build_card()
		canvas.queue_redraw()


func _fly() -> void:
	if sb == null:
		return
	var r := sb.fly_airship(selected)
	if bool(r["ok"]):
		_say(str(r["text"]), true)
	else:
		_build_card()
		canvas.queue_redraw()


## Tells the screen what happened; an action that sets the heir going closes the map.
func _say(line: String, close: bool) -> void:
	if on_line.is_valid():
		on_line.call(line)
	if close:
		queue_free()
