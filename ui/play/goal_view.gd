## The goal arrow's screen side (GameGoal says what the goal is; the screens only show it). One place holds what the open world's
## screen knows and the core cannot: the guided start's facts (the heir walked to the marker, clicked to walk, stood in the store),
## the goals as of the last `update`, and which of them the goal key has set aside. All of it is runtime only, never saved: an old
## save and a new one start the same way, and a goal is worked out again each time from the dynasty.
## Drawing: the arrow over the world, the arrow at the minimap's edge and the marker on the world map. The map pin, which is the
## player's own, wins over the goal wherever both would point (a pin set means no goal arrow over the world or on the minimap).
## It is a hint: nothing here moves the heir.
extends RefCounted

const Kit := preload("res://ui/play/ui_kit.gd")
const UiSettings := preload("res://ui/play/ui_settings.gd")
const UiSkin := preload("res://ui/play/ui_skin.gd")
const TutorialTip := preload("res://ui/play/tutorial_tip.gd")

static var _owner := 0              # the dynasty the facts below belong to
static var _start := GameWorldGen.NOWHERE
static var _marker := GameGoal.NONE   # the guided start's marker (worked out once per dynasty)
static var facts := {}              # the guided start's yes-or-no facts (GameTutorial.CONTEXT)
static var skipped := {}            # goal key -> true: set aside by the goal key until all are (then it starts over)
static var _list: Array = []        # every goal as of the last `update`
static var _shown := {}             # the goal shown now ({} for none)
static var _tip_id := ""
static var _from := GameGoal.NONE   # where the heir was at the last `update` (NONE before one): the tip passes over far home-town steps
static var _ctx := {}               # the goal ctx of the last `update`


## Forgets everything (a new dynasty, a test).
static func reset() -> void:
	_owner = 0
	_start = GameWorldGen.NOWHERE
	_marker = GameGoal.NONE
	facts = {}
	skipped = {}
	_list = []
	_shown = {}
	_tip_id = ""
	_from = GameGoal.NONE
	_ctx = {}


## The tile the heir is "at" for the world's purposes: where they stand on the open world, or the door they went in by.
static func from_tile(sb: GameSandbox) -> Vector2i:
	return sb.heir if sb.space == "world" else sb.outside


## Notes what the screen alone can see (see GameTutorial.CONTEXT). Cheap: every frame.
static func observe(d: GameDynasty, sb: GameSandbox) -> void:
	if sb == null:
		return
	if _owner != d.get_instance_id():
		reset()
		_owner = d.get_instance_id()
	if _start == GameWorldGen.NOWHERE:
		_start = from_tile(sb)
	if from_tile(sb) != _start:
		facts["moved"] = true
	if sb.space == "world":
		if _marker == GameGoal.NONE:
			_marker = GameGoal.marker_tile(d)
		var m := _marker
		if maxi(absi(sb.heir.x - m.x), absi(sb.heir.y - m.y)) <= int(GameGoal.setting("marker_reach")):
			facts["at_marker"] = true
		if sb.route.size() > 1:
			facts["routed"] = true
	elif sb.space.ends_with("/store"):
		facts["store_seen"] = true


static func context(d: GameDynasty, sb: GameSandbox) -> Dictionary:
	return {"tips": UiSettings.tutorial_on(), "facts": facts, "creatures": sb.creatures, "space": sb.space}


## The key a goal is set aside by: its id, and for a quest its words (one id stands for many quests).
static func key_of(g: Dictionary) -> String:
	return str(g["label"]) if str(g["kind"]) == "quest" else str(g["id"])


## Works the goals out again (a few times a second, and when asked): the list and the one to show.
static func update(d: GameDynasty, sb: GameSandbox) -> void:
	observe(d, sb)
	_from = from_tile(sb)
	_ctx = context(d, sb)
	_list = GameGoal.all(d, _from, _ctx) if UiSettings.goal_on() else []
	_shown = {}
	for g in _list:
		if not skipped.has(key_of(g)):
			_shown = g
			break


## The goal shown now ({} for none, or when the option is off).
static func current() -> Dictionary:
	return _shown if UiSettings.goal_on() else {}


## The goal key: sets the shown goal aside and shows the next; when none is left, starts over. Returns the new goal ({} for none).
static func cycle(d: GameDynasty, sb: GameSandbox) -> Dictionary:
	update(d, sb)
	if _shown.is_empty():
		skipped = {}
	else:
		skipped[key_of(_shown)] = true
	update(d, sb)
	if _shown.is_empty():
		skipped = {}
		update(d, sb)
	return _shown


## "Goal: Rest at the family house (24 tiles NE)" for a status line; "" for none.
static func line(from: Vector2i) -> String:
	var g := current()
	if g.is_empty():
		return ""
	var tile: Vector2i = g["tile"]
	if tile == GameGoal.NONE:
		return GameGoal.text("line_words", {"label": g["label"]})
	var n := GameTravel.tiles(from, tile)
	if n <= 0:
		return GameGoal.text("line_here", {"label": g["label"]})
	return GameGoal.text("line_one" if n == 1 else "line", {"label": g["label"], "tiles": GameText.num(n), "dir": GameTravel.compass(from, tile)})


## The bearing of the goal from a tile for the minimap (GameMiniMap.bearing_to), {} for none or a goal with no tile.
static func bearing(d: GameDynasty, from: Vector2i, radius: int) -> Dictionary:
	var g := current()
	if g.is_empty() or g["tile"] == GameGoal.NONE or GameTravel.has_pin(d):
		return {}   # the player's pin wins
	return GameMiniMap.bearing_to(from, g["tile"], str(g["label"]), radius)


# ---------------------------------------------------------------- room beside the panes

## The part of `map_rect` that the panes that stay up (status and minimap, in the sides) leave free, for arrows at the edge of the view
## to stand in, not under a pane. Only the panes on each side count; a screen with none (a phone) has all of it.
static func free_rect(host: Control, map_rect: Rect2) -> Rect2:
	var left := map_rect.position.x
	var right := map_rect.end.x
	if host != null:
		for c in host.get_children():
			if not (c is Control) or not c.has_meta("pane_hud") or c.is_queued_for_deletion() or not (c as Control).visible:
				continue
			var r := Rect2((c as Control).position, (c as Control).size)
			if map_rect.size.y <= 100.0:   # a thin lane (the tip strip's): the panes it would run into
				if not r.intersects(map_rect):
					continue
			elif r.get_center().y > map_rect.get_center().y:   # the whole view (the arrows'): the panes up in its top half
				continue
			if r.get_center().x < map_rect.get_center().x:
				left = maxf(left, r.end.x + 6.0)
			else:
				right = minf(right, r.position.x - 6.0)
	if right - left < 160.0:
		return map_rect
	return Rect2(Vector2(left, map_rect.position.y), Vector2(right - left, map_rect.size.y))


# ---------------------------------------------------------------- the tip strip

## Keeps the open world's tip strip (one row, the first-heir tutorial's "sandbox" steps) up to date on `host`: made when a tip applies,
## replaced when it changes, taken away when none does. A step pointing at a home-town place the heir is far from (the far world)
## is passed over until the heir is back near home (GameTutorial.current with the tile of the last `update`). Returns the strip or null.
static func sync_tip(host: Control, d: GameDynasty, top: float) -> Control:
	var strip := host.get_node_or_null("TutorialTip") as Control
	var tip := GameTutorial.current(d, "sandbox", facts, _from, _ctx) if UiSettings.tutorial_on() and d.gen <= 1 else {}
	var lane := free_rect(host, Rect2(8.0, top, host.size.x - 16.0, 40.0))   # between the status pane and the minimap
	_ring(host, tip)
	if tip.is_empty():
		if strip != null:
			strip.queue_free()
			host.remove_child(strip)
		_tip_id = ""
		return null
	if strip != null and _tip_id == str(tip["id"]):
		strip.position = lane.position
		return strip
	if strip != null:
		strip.queue_free()
		host.remove_child(strip)
	var width := maxf(160.0, minf(lane.size.x, 620.0))
	strip = TutorialTip.make(tip, width, func(): _skip(host))
	strip.position = lane.position
	strip.custom_minimum_size.x = width
	strip.size = Vector2(width, 0)
	host.add_child(strip)
	_tip_id = str(tip["id"])
	return strip


## Rings the screen's buttons the tip names (none for {}).
static func _ring(host: Control, tip: Dictionary) -> void:
	if host.has_method("tip_targets"):
		TutorialTip.ring(host.tip_targets(), tip)


static func _skip(host: Control) -> void:
	UiSettings.set_tutorial(false)
	_ring(host, {})
	var strip := host.get_node_or_null("TutorialTip")
	if strip != null:
		strip.queue_free()
		host.remove_child(strip)
	_tip_id = ""


# ---------------------------------------------------------------- the first fight

## The scripted first fight: once a brand new heir has walked to the marker and has not fought yet, the first foe waits outside the
## town's gate (a creature agent put among the world's own: no dice, nothing saved). Put there again when the heir comes
## back near it and it is gone. Returns whether one was added.
static func place_first_foe(d: GameDynasty, sb: GameSandbox) -> bool:
	if sb.space != "world" or not GameGoal.guided(d) or not bool(facts.get("at_marker", false)) or not GameGoal.fresh_start(d):
		return false
	for a in sb.creatures:
		if bool(a.get("guided", false)):
			return false
	var foe := GameGoal.first_foe(d)
	var at := Vector2(float(foe["x"]), float(foe["z"]))
	if at.distance_to(sb.heir_point()) > float(GameSandbox.setting("radius")) + 2.0:
		return false
	foe["uid"] = sb.next_uid
	sb.next_uid += 1
	sb.creatures.append(foe)
	return true


# ---------------------------------------------------------------- drawing

static func _pulse() -> float:
	return 0.0 if UiSettings.reduced_motion() else sin(float(Time.get_ticks_msec()) / 220.0)


## The arrow over the open world: a bobbing marker above the goal's tile when it is in view, else an arrow at the edge of the view
## pointing the way, with the goal's words. `area` is the map area at `origin`, `centre` the tile at its middle, `cell` a tile's pixels.
static func paint_world(c: Control, d: GameDynasty, origin: Vector2, area: Vector2, centre: Vector2, cell: float, keep: Vector2) -> void:
	var tile := world_tile(d)
	if tile == GameGoal.NONE:
		return
	paint_world_at(c, origin + (Vector2(tile) + Vector2(0.5, 0.5) - centre) * cell + area * 0.5, Vector2i(centre), origin, keep, cell)


## The tile the arrow over the world points at: the shown goal's, or GameGoal.NONE for none, a goal with no tile or a map pin set (the
## pin wins).
static func world_tile(d: GameDynasty) -> Vector2i:
	var g := current()
	if g.is_empty() or g["tile"] == GameGoal.NONE or GameTravel.has_pin(d):
		return GameGoal.NONE
	return g["tile"]


## Where the arrow over the world goes for a goal whose tile's middle shows at `p` (a screen point: from above, or projected by the
## 2.5D view), in `rect` (the room the panes leave, less a margin): {inside: true, at: p} for the marker over the tile, else
## {inside: false, at (on the edge of `rect`), dir (the way to the goal)} for the arrow at the edge.
static func mark_at(p: Vector2, rect: Rect2) -> Dictionary:
	if rect.has_point(p):
		return {"inside": true, "at": p, "dir": Vector2.ZERO}
	var mid := rect.get_center()
	var dir := (p - mid).normalized()
	var half := rect.size * 0.5
	var t := minf(half.x / maxf(absf(dir.x), 0.0001), half.y / maxf(absf(dir.y), 0.0001))
	return {"inside": false, "at": mid + dir * t, "dir": dir}


## The room the arrow over the world keeps to: the map area less the panes that stay up, less a margin.
static func world_rect(c: Control, origin: Vector2, area: Vector2) -> Rect2:
	return free_rect(c.get_parent() as Control, Rect2(origin, area)).grow(-18.0)


## The arrow over the world, given where the goal's tile shows (`p`, a screen point) and the tile the distance is counted from
## (`from`): the bobbing marker over the tile with the goal's words when it is in view, else the arrow at the edge with its words and
## how far (see `paint_world`).
static func paint_world_at(c: Control, p: Vector2, from: Vector2i, origin: Vector2, area: Vector2, cell: float) -> void:
	var g := current()
	var tile: Vector2i = g["tile"]
	var col := Kit.good()
	var ink := Color(0.05, 0.04, 0.08)
	var rect := world_rect(c, origin, area)
	var font := ThemeDB.fallback_font
	var mark := mark_at(p, rect)
	if bool(mark["inside"]):
		var bob := _pulse() * 3.0
		var tip := p + Vector2(0.0, -cell * 0.9 + bob)
		var w := maxf(7.0, cell * 0.28)
		draw_down(c, tip, w, col, ink)
		var text := str(g["label"])
		var sz := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 14)
		var box := Rect2(tip + Vector2(-sz.x * 0.5 - 6.0, -w * 2.2 - sz.y - 6.0), sz + Vector2(12.0, 6.0))
		box.position.x = clampf(box.position.x, rect.position.x, rect.end.x - box.size.x)
		_words(c, box, col, font, box.position + Vector2(6.0, sz.y), text, 14)
		return
	var dir: Vector2 = mark["dir"]
	var at: Vector2 = mark["at"]
	draw_pointer(c, at, dir, 11.0, col, ink)
	var n := GameTravel.tiles(from, tile)
	var text := "%s  %d" % [str(g["label"]), n]
	var sz := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 13)
	var box := Rect2(at - dir * 30.0 - sz * 0.5 - Vector2(5, 3), sz + Vector2(10, 6))
	box.position = Vector2(clampf(box.position.x, rect.position.x, rect.end.x - box.size.x), clampf(box.position.y, rect.position.y, rect.end.y - box.size.y))
	_words(c, box, col, font, box.position + Vector2(5, sz.y), text, 13)


## The goal's words by its marker: ink on a small parchment plate.
static func _words(c: Control, box: Rect2, col: Color, font: Font, at: Vector2, text: String, size: int) -> void:
	var skinned := UiSkin.screen_active(c)
	c.draw_style_box(UiSkin.plate_box(false) if skinned else Kit.style(Color(0.1, 0.09, 0.14, 0.88), 5, col), box.grow(3.0) if skinned else box)
	c.draw_string(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, UiSkin.pal("ink") if skinned else Color(0.92, 0.9, 0.96))


## A down-pointing marker with its point at `tip`.
static func draw_down(c: CanvasItem, tip: Vector2, w: float, col: Color, ink: Color) -> void:
	c.draw_colored_polygon(PackedVector2Array([tip + Vector2(0, 2), tip + Vector2(-w - 2, -w * 1.6 - 2), tip + Vector2(w + 2, -w * 1.6 - 2)]), ink)
	c.draw_colored_polygon(PackedVector2Array([tip, tip + Vector2(-w, -w * 1.6), tip + Vector2(w, -w * 1.6)]), col)


## An arrow whose point is at `at` and which looks along `dir`.
static func draw_pointer(c: CanvasItem, at: Vector2, dir: Vector2, s: float, col: Color, ink: Color) -> void:
	var side := Vector2(-dir.y, dir.x)
	var back := at - dir * s * 1.3
	c.draw_colored_polygon(PackedVector2Array([at + dir * 3.0, back + side * (s + 2.0), back - dir * 3.0, back - side * (s + 2.0)]), ink)
	c.draw_colored_polygon(PackedVector2Array([at, back + side * s, back - dir * 2.0, back - side * s]), col)


## The goal on the minimap: a ring where it stands when it is in the picture, else an arrow at the picture's edge. `size` is the
## control's size and `radius` the picture's (tiles each way). The pin, when set, is drawn by the pane and wins (see `bearing`).
static func paint_minimap(c: CanvasItem, size: Vector2, radius: int, b: Dictionary) -> void:
	if b.is_empty():
		return
	var side := minf(size.x, size.y)
	var box := Rect2((size - Vector2(side, side)) * 0.5, Vector2(side, side))
	var ink := Color(0.05, 0.04, 0.08)
	var col := Kit.good()
	if bool(b["inside"]):
		var cellpx := side / float(radius * 2 + 1)
		var at := box.get_center() + Vector2(b["offset"]) * cellpx + Vector2(cellpx, cellpx) * 0.5
		var r := 5.0 + _pulse() * 1.2
		c.draw_arc(at, r + 1.5, 0.0, TAU, 20, ink, 3.0)
		c.draw_arc(at, r, 0.0, TAU, 20, col, 1.8)
		draw_down(c, at + Vector2(0, -r - 2.0), 4.0, col, ink)
		return
	var dir := Vector2(cos(float(b["angle"])), sin(float(b["angle"])))
	var half := box.size * 0.5 - Vector2(12, 12)
	var t := minf(half.x / maxf(absf(dir.x), 0.0001), half.y / maxf(absf(dir.y), 0.0001))
	draw_pointer(c, box.get_center() + dir * t, dir, 7.0, col, ink)


## The goal's marker on the world map (GameWorldMap's cells): a ring and a down arrow over its cell. `cell` is a cell's pixels.
static func paint_map(c: CanvasItem, d: GameDynasty, cell: Vector2, mpx: float, origin: Vector2 = Vector2.ZERO) -> void:
	var g := current()
	if g.is_empty() or g["tile"] == GameGoal.NONE:
		return
	var tile: Vector2i = g["tile"]
	var gc := GameWorldMap.cell_of(tile.x, tile.y)
	var at := origin + (Vector2(gc) + Vector2(0.5, 0.5)) * cell   # `origin`: where the zoomed and panned map puts its top left corner
	var ink := Color(0.05, 0.04, 0.08)
	var col := Kit.good()
	var r := maxf(4.0, mpx * 0.7)
	c.draw_arc(at, r + 1.5, 0.0, TAU, 20, ink, 3.0)
	c.draw_arc(at, r, 0.0, TAU, 20, col, 1.8)
	draw_down(c, at + Vector2(0, -r - 1.0), maxf(3.0, mpx * 0.5), col, ink)
