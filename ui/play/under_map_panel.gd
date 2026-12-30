## The map of the underworld, opened with the Map button (or its key) while the heir is below: the ground the house has walked near, a band at a
## time, with the heir, the ways up and down, the people and the landmarks found, and the names of the caverns. The picture and what is marked
## on it are UnderArt's. The world waits while it is open. Rendering only.
extends Control

const Kit := preload("res://ui/play/ui_kit.gd")

var dynasty: GameDynasty
var sb: GameSandbox
var band := ""
var _body: VBoxContainer
var _scroll: ScrollContainer


class Picture extends Control:
	var panel: Control
	var tex: ImageTexture
	var px := 2.0

	func _draw() -> void:
		var d: GameDynasty = panel.dynasty
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.04, 0.035, 0.06))
		draw_texture_rect(tex, Rect2(Vector2.ZERO, size), false)
		var font := get_theme_default_font()
		for m in UnderArt.map_marks(d, panel.band):
			_dot((Vector2(m["at"]) + Vector2(0.5, 0.5)) * px, UnderArt.MARK_COLORS[m["kind"]], 4.0)
		for m in GameUnderTales.marks(d, panel.band):   # where the errands under way lead
			draw_arc((Vector2(m["at"]) + Vector2(0.5, 0.5)) * px, 9.0, 0.0, TAU, 24, Color(0.03, 0.025, 0.05), 5.0)
			draw_arc((Vector2(m["at"]) + Vector2(0.5, 0.5)) * px, 9.0, 0.0, TAU, 24, UnderArt.MARK_COLORS["errand"], 2.5)
		var taken: Array = []
		for c in GameUnderLand.layout(d.seed_value, panel.band)["caverns"]:
			if not GameUnderworld.found(d, "c:%s:%d" % [panel.band, int(c["i"])]):
				continue
			var words := str(c["name"])
			var w := font.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
			var at := Vector2(clampf(float(c["c"].x) * px - w * 0.5, 2.0, maxf(2.0, size.x - w - 2.0)), clampf((float(c["c"].y) + float(c["r"]) * 0.75) * px, 16.0, size.y - 4.0))
			while taken.any(func(r): return (r as Rect2).intersects(Rect2(at - Vector2(0, 13), Vector2(w, 17)))) and at.y < size.y - 20.0:
				at.y += 17.0
			taken.append(Rect2(at - Vector2(0, 13), Vector2(w, 17)))
			draw_string_outline(font, at, words, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, 5, Color(0.03, 0.025, 0.05))
			draw_string(font, at, words, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(0.96, 0.93, 0.85))
		if GameUnderworld.band(panel.sb) == panel.band:
			_dot((Vector2(panel.sb.heir) + Vector2(0.5, 0.5)) * px, Color.WHITE, 5.0)

	func _dot(p: Vector2, c: Color, r: float) -> void:
		draw_circle(p, r + 2.0, Color(0.03, 0.025, 0.05))
		draw_circle(p, r, c)


func _ready() -> void:
	if band == "":
		band = GameUnderworld.band(sb)
	var v := Kit.overlay(self, GameUnderworld.text("map_title"))
	set_meta("modal", true)
	_body = VBoxContainer.new()
	_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body.add_theme_constant_override("separation", 6)
	v.add_child(_body)
	_build()


func _build() -> void:
	Kit.clear(_body)
	var row := HFlowContainer.new()
	for b in GameUnderLand.bands():
		var id := str(b)
		if (dynasty.under.get("seen", {}) as Dictionary).has(id):
			var k := Kit.button(GameUnderworld.text("map_band", {"band": GameUnderworld.band_name(id)}), func(): _show(id), Vector2(0, 44))
			k.name = "Band_" + id
			k.disabled = id == band
			row.add_child(k)
	_body.add_child(row)
	var lay := GameUnderLand.layout(dynasty.seed_value, band)
	var known := (lay["caverns"] as Array).filter(func(c): return GameUnderworld.found(dynasty, "c:%s:%d" % [band, int(c["i"])])).size()
	var words := GameUnderworld.text("map_known", {"n": known, "of": (lay["caverns"] as Array).size()})
	if GameUnderworld.band(sb) == band:
		words = GameUnderworld.text("map_you", {"place": str(GameUnderworld.cavern(sb)["name"])}) + " " + words
	_line(words, 15, Kit.TEXT)
	_scroll = ScrollContainer.new()
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.custom_minimum_size = Vector2(0, 120)
	_body.add_child(_scroll)
	var pic := Picture.new()
	pic.name = "Picture"
	pic.panel = self
	pic.tex = ImageTexture.create_from_image(UnderArt.map_image(dynasty, band))
	pic.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	pic.px = float(GameUnderLand.setting("map_px"))
	pic.custom_minimum_size = Vector2(GameUnderLand.size(band)) * pic.px
	pic.size_flags_horizontal = Control.SIZE_EXPAND | Control.SIZE_SHRINK_CENTER
	pic.mouse_filter = Control.MOUSE_FILTER_PASS
	pic.focus_mode = Control.FOCUS_NONE
	_scroll.add_child(pic)
	var asked := GameUnderTales.taken(dynasty)
	_line(GameUnderworld.text("map_key") + ("" if asked.is_empty() else " " + GameUnderworld.text("map_key_errand")), 13, Kit.dim())
	if not asked.is_empty():
		_line("\n".join(asked.slice(0, 3).map(func(id): return GameUnderTales.line(dynasty, str(id)))), 14, Kit.TEXT)
	_look.call_deferred()


## The part of the picture round the heir comes into sight (or the middle of a band they are not in).
func _look() -> void:
	if not is_inside_tree() or _scroll == null:
		return
	await get_tree().process_frame
	if not is_instance_valid(_scroll) or not is_inside_tree():
		return
	var pic: Control = _scroll.get_node("Picture")   # as wide as the window has room for, up to twice its least size: a tall band is scrolled
	var least := float(GameUnderLand.setting("map_px"))
	var tiles := Vector2(GameUnderLand.size(band))
	pic.px = clampf(floorf((_scroll.size.x - 12.0) / tiles.x * 2.0) / 2.0, least, least * 2.0)
	pic.custom_minimum_size = tiles * pic.px
	pic.queue_redraw()
	await get_tree().process_frame
	if not is_instance_valid(_scroll) or not is_inside_tree() or not is_instance_valid(pic):
		return
	var at := Vector2(sb.heir) if GameUnderworld.band(sb) == band else Vector2(GameUnderLand.size(band)) * 0.5
	var px := float(pic.px)
	_scroll.scroll_horizontal = int(at.x * px - _scroll.size.x * 0.5)
	_scroll.scroll_vertical = int(at.y * px - _scroll.size.y * 0.5)


func _show(id: String) -> void:
	band = id
	_build()


func _line(words: String, size: int, color: Color) -> void:
	var l := Kit.label(words, size, color)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body.add_child(l)
