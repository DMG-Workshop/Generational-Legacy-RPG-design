## The action ring's look and its picking (data/ui/radial.json `rings`; ui/play/quick_rings.gd opens it and does what is chosen): eight
## items in a square round a middle, clockwise from the top, so a stick, a d-pad, a mouse and a finger all reach each one. An item
## may be held (it is so now), or off, with the reason in the line under the ring when it is pointed at or tapped. Rendering and
## picking only: it is a RadialMenu with another shape, so the panel ring's way of pointing, tapping and staying up is the same code.
extends "res://ui/play/radial_menu.gd"

const PLACES := [Vector2(0, -1), Vector2(1, -1), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1), Vector2(-1, 1), Vector2(-1, 0), Vector2(-1, -1)]
const INFO_H := 48.0

var quick: Node             # QuickRings: fills the page, does what is chosen
var page := ""              # "actions", "orders" or "build"
var hub: Array = ["", ""]   # the middle's two lines
var info := ""              # the line under the ring with nothing pointed at ("" says how to choose)
var by_touch := false       # a finger: nothing is pointed at until it taps
var over := false           # chosen or closed: it goes at its own next frame, after the world has read this one's buttons


static func ring_setting(key: String) -> float:
	return float(data()["rings"]["settings"][key])


static func ring_text(key: String, vals: Dictionary = {}) -> String:
	return str(data()["rings"]["text"][key]).format(vals)


static func cell() -> Vector2:
	return Vector2(ring_setting("cell_w"), ring_setting("cell_h"))


## The ring's middle moved so all of it, and the line under it, stays inside `bounds`.
static func fit_square(at: Vector2, bounds: Vector2) -> Vector2:
	var half := cell() * 1.5 + Vector2.ONE * setting("margin")
	return Vector2(clampf(at.x, half.x, maxf(half.x, bounds.x - half.x)), clampf(at.y, half.y, maxf(half.y, bounds.y - half.y - INFO_H)))


## Item `i`'s box, or the middle's for -1.
func box(i: int) -> Rect2:
	var s := cell() - Vector2.ONE * ring_setting("gap")
	return Rect2((centre + (PLACES[i] * cell() if i >= 0 else Vector2.ZERO) - s * 0.5).round(), s)


func area() -> Rect2:
	return Rect2(centre - cell() * 1.5, cell() * 3.0)


## The item at a point: the box it is in, else (outside the middle) the one it lies toward. `boxes_only`: a tap has to be on a box.
func item_at(p: Vector2, boxes_only: bool = false) -> int:
	for i in items.size():
		if box(i).has_point(p):
			return i
	if boxes_only or box(-1).has_point(p):
		return -1
	return pick(Vector2.ZERO, (p - centre) / cell(), items.size(), 0.1)


func _process(_delta: float) -> void:
	if over:
		quick.ended(self)
		return
	if quick.interrupted():
		choose("")
		return
	var now := pad_pick(Input.get_vector("world_move_left", "world_move_right", "world_move_up", "world_move_down"), items.size())
	if now < 0 and not by_pad:
		now = hover if by_touch else item_at(get_local_mouse_position())
	if now != hover:
		hover = now
		queue_redraw()


## Ends the ring with an item, or with nothing.
func choose(id: String) -> void:
	if over:
		return
	over = true
	visible = false
	chosen.emit(id)


func _input(event: InputEvent) -> void:
	if over or not event.is_pressed() or event.is_echo() or event is InputEventMouse or event is InputEventScreenTouch:
		return
	if event is InputEventKey and (event as InputEventKey).alt_pressed:
		return   # Alt+Enter is the window's (WindowMode), not a choice
	var button := (event as InputEventJoypadButton).button_index if event is InputEventJoypadButton else JOY_BUTTON_INVALID
	if event.is_action_pressed("world_cancel"):
		choose("")
	elif event.is_action_pressed("ui_accept"):
		quick.press(hover)
	elif button == JOY_BUTTON_X:
		quick.flip()
	elif button == JOY_BUTTON_LEFT_SHOULDER or button == JOY_BUTTON_RIGHT_SHOULDER:
		var way := 1 if button == JOY_BUTTON_RIGHT_SHOULDER else -1
		if not quick.turn_view(way):   # (on the actions' page they turn the 2.5D view)
			quick.next_who(way)
	elif button == JOY_BUTTON_Y and quick.turn_view(0):
		pass
	elif event.is_action_pressed("world_turn_left") or event.is_action_pressed("world_turn_right") or event.is_action_pressed("world_turn_reset"):
		quick.turn_view(-1 if event.is_action_pressed("world_turn_left") else (1 if event.is_action_pressed("world_turn_right") else 0))
	else:
		return
	get_viewport().set_input_as_handled()


func _gui_input(event: InputEvent) -> void:
	if over or not (event is InputEventMouseButton and event.pressed):
		return
	accept_event()
	var e := event as InputEventMouseButton
	if e.button_index != MOUSE_BUTTON_LEFT or not area().has_point(e.position):
		choose("")
	elif box(-1).has_point(e.position):
		quick.press_middle()
	else:
		var i := item_at(e.position, true)
		if i >= 0:
			hover = i
			quick.press(i)
			queue_redraw()


## What the line under the ring says: why the item pointed at is off, or what it does; else the page's own word and how to choose.
func info_line() -> String:
	if hover >= 0 and hover < items.size():
		var it: Dictionary = items[hover]
		return str(it["off"]) if str(it["off"]) != "" else str(it["tip"])
	return hint_line() if info == "" else "%s\n%s" % [info, hint_line()]


func hint_line() -> String:
	if by_touch:
		return ring_text("touch_orders_hint" if page == "orders" and quick.many() else "touch_hint")
	if not by_pad and sticky:
		return text("sticky_hint").format({"key": key_name("world_actions")})
	return super()


## Text in a box's row, made smaller until it fits.
func _words(font: Font, at: Rect2, y: float, words: String, size_px: int, color: Color) -> void:
	var fs := size_px
	while fs > 9 and font.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > at.size.x - 10.0:
		fs -= 1
	draw_string(font, Vector2(at.position.x + 5.0, at.position.y + y), words, HORIZONTAL_ALIGNMENT_CENTER, at.size.x - 10.0, fs, color)


func _draw() -> void:
	var skin := UiSkin.hud_active(self)
	var font := ThemeDB.fallback_font
	var room := area().grow(8.0)
	if skin:
		draw_rect(room, Color(0, 0, 0, 0.35))
	else:
		draw_style_box(Kit.style(Color(0.06, 0.05, 0.1, 0.82), 10), room)
	for i in range(-1, items.size()):
		var b := box(i)
		var it: Dictionary = items[i] if i >= 0 else {"label": hub[0], "sub": hub[1], "held": false, "off": ""}
		var off := str(it["off"]) != ""
		var lit := i >= 0 and i == hover
		var held := bool(it["held"])
		var ink := UiSkin.pal("ink") if skin else Kit.TEXT
		var quiet := UiSkin.pal("ink_dim") if skin else Kit.dim()
		if i < 0:
			draw_style_box(UiSkin.badge_box(false) if skin else Kit.style(Color("#17152a"), 8, Color("#4a4666")), b)
			ink = UiSkin.pal("parch_hi") if skin else Kit.ACCENT
			quiet = ink
		elif skin:
			draw_style_box(UiSkin.plate_box(lit), b)
			if lit and not off:
				ink = UiSkin.pal("crimson_dk")
		else:
			draw_style_box(Kit.style(Color("#4a3f78") if lit and not off else Color("#2a2740"), 8, Kit.ACCENT if lit else Color("#4a4666")), b)
		if off:
			draw_rect(b.grow(-3.0), Color(0, 0, 0, 0.4 if skin else 0.55))   # (greyed: under its own faint words)
			ink = Color(ink, 0.55)
			quiet = Color(quiet, 0.55)
		var sub := str(it["sub"])
		_words(font, b, b.size.y * 0.5 + (0.0 if sub != "" else 5.0), str(it["label"]), 15, ink)
		if held:   # what holds now: a filled strip with the word on it, so it is told without colour
			var strip := Rect2(b.position + Vector2(10.0, b.size.y - 20.0), Vector2(b.size.x - 20.0, 16.0))
			draw_style_box(Kit.style(UiSkin.pal("ink") if skin else Kit.ACCENT, 4), strip)
			_words(font, strip, 12.5, sub, 12, UiSkin.pal("parch_hi") if skin else Color("#17152a"))
		elif sub != "":
			_words(font, b, b.size.y - 8.0, sub, 12, quiet)
	var words := info_line()
	var fs := 14
	var wide := minf(ring_setting("info_w"), size.x - 24.0)
	var sz := font.get_multiline_string_size(words, HORIZONTAL_ALIGNMENT_CENTER, wide, fs)
	while sz.y > INFO_H - 6.0 and fs > 10:
		fs -= 1
		sz = font.get_multiline_string_size(words, HORIZONTAL_ALIGNMENT_CENTER, wide, fs)
	var ib := Rect2(Vector2(clampf(centre.x - sz.x * 0.5, 12.0, maxf(12.0, size.x - 12.0 - sz.x)), room.end.y + 4.0), sz)
	draw_style_box(UiSkin.badge_box(false) if skin else Kit.style(Color("#17152a"), 6, Color("#4a4666")), ib.grow_individual(8, 2, 8, 2))
	draw_multiline_string(font, ib.position + Vector2(0, font.get_ascent(fs)), words, HORIZONTAL_ALIGNMENT_CENTER, sz.x + 1.0, fs, -1, UiSkin.pal("parch_hi") if skin else Kit.TEXT)


## The rings' data (RadialMenu.validate asks for it too).
static func check() -> Array:
	var bad: Array = []
	var r: Dictionary = data().get("rings", {})
	for k in ["settings", "actions", "build", "bar_drop", "text"]:
		if not r.has(k):
			return ["radial.json: rings.%s is missing" % k]
	for k in ["cell_w", "cell_h", "gap", "info_w", "trigger_on", "trigger_off"]:
		if float(r["settings"].get(k, 0.0)) <= 0.0:
			return ["radial.json: rings.settings.%s must be above 0" % k]
	if ring_setting("trigger_off") >= ring_setting("trigger_on") or ring_setting("trigger_on") >= 1.0:
		bad.append("radial.json: trigger_off < trigger_on < 1 is needed")
	if cell().y - ring_setting("gap") < 48.0:
		bad.append("radial.json: an item of the action ring must be a fingertip high (48)")
	if GameCompanions.ORDERS.size() != PLACES.size():
		bad.append("radial.json: the orders ring has %d places for %d orders" % [PLACES.size(), GameCompanions.ORDERS.size()])
	for page_id in ["actions", "build"]:
		if (r[page_id] as Array).size() != PLACES.size():
			bad.append("radial.json: rings.%s must hold %d items" % [page_id, PLACES.size()])
		var seen := {}
		for it in r[page_id]:
			var id := str(it.get("id", ""))
			if id == "" or seen.has(id) or str(it.get("label", "")) == "" or str(it.get("tip", "")) == "":
				bad.append("radial.json: rings.%s has an item with no id, label or tip, or twice the same ('%s')" % [page_id, id])
			seen[id] = true
			if it.has("action") and not WorldInput.data()["actions"].has(str(it["action"])):
				bad.append("radial.json: rings.%s '%s' names an unknown action" % [page_id, id])
	for k in ["actions", "build", "close", "stop", "everyone", "change", "nobody", "now", "some", "holds", "more", "touch_hint", "touch_orders_hint"]:
		if str(r["text"].get(k, "")) == "":
			bad.append("radial.json: rings.text.%s is missing" % k)
	return bad
