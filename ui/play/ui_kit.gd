## Small helpers for building the code-driven UI.
extends RefCounted

const UiSettings := preload("res://ui/play/ui_settings.gd")
const PaneKit := preload("res://ui/play/pane_kit.gd")
const UiSkin := preload("res://ui/play/ui_skin.gd")

const BG := Color("#14121c")
const PANEL := Color("#221f30")
const PANEL_LIGHT := Color("#2e2a42")
const ACCENT := Color("#e0b341")
const TEXT := Color("#e8e4f0")
const DIM := Color("#8d88a0")
const GOOD := Color("#6fcf6f")
const BAD := Color("#e0605a")
const MP_BLUE := Color("#5a8fe0")
# The accessible variants (see UiSettings.ACCESS_KEYS): blue and orange tell good from bad without red and
# green, and a brighter grey keeps quiet text readable in high contrast.
const GOOD_CB := Color("#56b4e9")
const BAD_CB := Color("#e69f00")
const DIM_HC := Color("#c4bfd6")
# A second palette for the colour-blind option, for blue-yellow trouble (tritan): teal and a warm red, which stay apart there.
const GOOD_TR := Color("#2fc4b2")
const BAD_TR := Color("#e0605a")


## The colours of good and bad news, and of quiet text, honouring the accessibility options.
static func good() -> Color:
	if not UiSettings.colour_blind():
		return GOOD
	return GOOD_TR if UiSettings.palette() == "teal_red" else GOOD_CB


static func bad() -> Color:
	if not UiSettings.colour_blind():
		return BAD
	return BAD_TR if UiSettings.palette() == "teal_red" else BAD_CB


static func dim() -> Color:
	return DIM_HC if UiSettings.high_contrast() else DIM


## Good and bad news in a state's colour where a label is drawn in it: the palette's own green-free or red-free
## colour in the accessible modes, the given colour otherwise (so the standard screens do not change).
static func good_muted() -> Color:
	return good().darkened(0.25) if UiSettings.colour_blind() else Color("#6a8f6a")


## A dark fill behind a good or bad state (an open skill, a queued member, a held one). Normal mode keeps `normal`.
static func good_fill(normal: Color) -> Color:
	return good().darkened(0.7) if UiSettings.colour_blind() else normal


static func bad_fill(normal: Color) -> Color:
	return bad().darkened(0.7) if UiSettings.colour_blind() else normal


## Quiet text as BBCode, in the current quiet colour (so high contrast reaches it too). `on_parchment`: the text sits on a pane's
## parchment face (`on_face`), where the quiet colour is a brown ink.
static func quiet_bb(text: String, on_parchment: bool = false) -> String:
	return "[color=#%s]%s[/color]" % [(ink(dim()) if on_parchment else dim()).to_html(false), text]


## The colour to use for `c` where text sits on a pane's parchment: the kit's light-on-dark colours become inks (docs/ART_DIRECTION.md).
## Panes dress their labels by themselves (UiSkin.watch); this is for colours put in BBCode or set after the label is made.
static func ink(c: Color) -> Color:
	return UiSkin.on_face(c, "parch")


## The same for text on a pane's wooden face.
static func on_wood(c: Color) -> Color:
	return UiSkin.on_face(c, "wood")


static func style(color: Color, radius: int = 6, border: Color = Color(0, 0, 0, 0)) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = color
	s.set_corner_radius_all(radius)
	s.content_margin_left = 10
	s.content_margin_right = 10
	s.content_margin_top = 8
	s.content_margin_bottom = 8
	if border.a > 0.0:
		s.set_border_width_all(2)
		s.border_color = border
	return s


static func panel(color: Color = PANEL) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", style(color))
	p.set_meta("kit_panel", true)   # a full-screen screen in the skin makes it parchment (SkinScreen)
	return p


## The game's tooltips: ink on a parchment scroll (UiSkin.scroll_box), so whatever lies under a tooltip (buttons, the map) never shows
## through its words (Godot's own tooltip is see-through). GameApp sets it as its theme; every control under it inherits it, and
## TouchHint puts each one on the scroll of the palette and pixel size in use when it opens.
static func tooltip_theme() -> Theme:
	var t := Theme.new()
	t.set_color("font_shadow_color", "TooltipLabel", Color(0, 0, 0, 0))
	t.set_font_size("font_size", "TooltipLabel", 16)
	t.set_stylebox("panel", "TooltipPanel", UiSkin.scroll_box())
	t.set_color("font_color", "TooltipLabel", UiSkin.pal("ink"))
	return t


## The ring round the control a gamepad or the keyboard is on (never seen with a mouse or a finger: PadFocus).
static func focus_ring() -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.draw_center = false
	s.set_corner_radius_all(6)
	s.set_border_width_all(3)
	s.border_color = Color("#ffffff")
	s.set_expand_margin_all(2)
	return s


static func label(text: String, size: int = 16, color: Color = TEXT) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	return l


static func button(text: String, callback: Callable, min_size: Vector2 = Vector2(0, 38)) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(min_size.x, UiSettings.tap_h(min_size.y))
	b.set_meta("tap_base", min_size.y)   # the designed height, for retap()
	b.add_theme_font_size_override("font_size", 16)
	b.add_theme_stylebox_override("normal", style(PANEL_LIGHT, 6, Color("#4a4466")))
	b.add_theme_stylebox_override("hover", style(Color("#3d3860"), 6, ACCENT))
	b.add_theme_stylebox_override("pressed", style(Color("#4d4680"), 6, ACCENT))
	b.add_theme_stylebox_override("disabled", style(Color("#1b1927"), 6, Color("#2a2740")))
	b.add_theme_color_override("font_disabled_color", Color("#5a566a"))
	b.add_theme_stylebox_override("focus", focus_ring())
	b.pressed.connect(callback)
	return b


## Gives every kit button under `n` the height the touch layout now asks for, for screens that
## are laid out again in place rather than rebuilt.
static func retap(n: Node) -> void:
	if n is Button and n.has_meta("tap_base"):
		n.custom_minimum_size.y = UiSettings.tap_h(float(n.get_meta("tap_base")))
	for c in n.get_children():
		retap(c)


static func bar(color: Color, max_value: float, value: float, size: Vector2 = Vector2(200, 16)) -> ProgressBar:
	var pb := ProgressBar.new()
	pb.custom_minimum_size = size
	pb.show_percentage = false
	pb.max_value = max_value
	pb.value = value
	pb.add_theme_stylebox_override("background", style(Color("#0c0b12"), 4))
	pb.add_theme_stylebox_override("fill", style(color, 4))
	return pb


static func rich(bbcode: bool = true) -> RichTextLabel:
	var r := RichTextLabel.new()
	r.bbcode_enabled = bbcode
	r.scroll_following = true
	r.add_theme_font_size_override("normal_font_size", 15)
	r.add_theme_color_override("default_color", TEXT)
	return r


## The gap around an overlay panel: narrower on a narrow screen, where every pixel is wanted.
static func overlay_margin(host: Control) -> Vector2:
	return Vector2(10, 8) if UiSettings.compact(host) else Vector2(30, 24)


## The width an overlay's contents can use.
static func overlay_room(host: Control) -> float:
	if host.has_meta("pane_room"):   # a pane is as wide as it is, not as wide as the window
		return float(host.get_meta("pane_room")) + 2.0 * overlay_margin(host).x + 20.0
	return UiSettings.room(host).x - 2.0 * overlay_margin(host).x - 20.0


## The box of a window as a parchment scroll: the sheet between an upper and a lower roll, with a shadow, and everything put under `host`
## from now on made to read on it (UiSkin.watch). `p` is the box, already in the tree; `gap` the free room round it that the rolls may
## be drawn in (nothing for a box in a scrolling list, which would cut them off: its margins then grow to hold them). Every window with a
## dimmed backdrop asks this, on every device; without the skin's data it is the plain dark box.
static func scroll_sheet(host: Control, p: PanelContainer, gap: Vector2 = Vector2.ZERO) -> void:
	if not UiSkin.screen_active(host):
		p.add_theme_stylebox_override("panel", style(Color("#1a1828"), 8, ACCENT))
		return
	var small := UiSettings.compact(host)
	var reach := gap if small or gap == Vector2.ZERO else gap - Vector2(4, 4)   # a wide window keeps a sliver of the dimmed screen round it
	var inner := Vector2(10, 8) if small or gap != Vector2.ZERO else Vector2(18, 12)
	p.add_theme_stylebox_override("panel", UiSkin.window_box(reach, inner))
	p.set_meta("skin_face", true)
	p.set_meta("skin_done", true)
	p.set_meta("skin_screen_done", true)
	p.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	if not UiSkin.whole_pixels():   # the paper stays sharp; words drawn at a part of a pixel would not
		p.child_entered_tree.connect(func(n: Node):
			if n is Control and n.texture_filter == CanvasItem.TEXTURE_FILTER_PARENT_NODE:
				n.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR)
	if not small:   # (a small window reaches the edges of the screen: there is nothing for a shadow to fall on)
		var ghost := Node2D.new()   # (not a Control, which the container would lay out)
		ghost.show_behind_parent = true
		var off: Array = UiSkin.data()["shadow"]["offset"]
		ghost.draw.connect(func(): ghost.draw_style_box(UiSkin.window_box(reach, inner, true), Rect2(Vector2(float(off[0]), float(off[1])), p.size)))
		p.resized.connect(ghost.queue_redraw)
		p.add_child(ghost, false, Node.INTERNAL_MODE_BACK)
	if not host.has_meta(UiSkin.SCROLL_META):
		host.set_meta(UiSkin.SCROLL_META, true)
		host.add_to_group(UiSkin.SCROLL_META)   # (the Report button is told by it that it lies on paper)
		if not host.has_meta("skin_screen"):   # (SkinScreen dresses the menus by itself)
			UiSkin.watch(host, "parch")


## The title of a scroll window: gold on a crimson ribbon that takes the row, cut with dots where the row is too narrow for it.
static func scroll_title(host: Control, text: String, size: int = 20) -> Control:
	var t := label(text, 22, ACCENT)
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	t.clip_text = true
	t.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	if not UiSkin.active(host):
		return t
	var rib := PanelContainer.new()
	rib.add_theme_stylebox_override("panel", UiSkin.ribbon_box())
	rib.set_meta("skin_face", true)
	rib.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UiSkin.dress_title(t)
	UiSkin.dress_font(t, "title", size)
	rib.add_child(t)
	return rib


## A modal overlay on `host`: dimmed backdrop, a parchment scroll, title row with Close.
## Returns the content box; the overlay itself is `box.get_meta("overlay")`.
static func overlay(host: Control, title: String) -> VBoxContainer:
	if PaneKit.available(host):   # opened over the open world on a desktop-sized window: a window of its own
		return PaneKit.build(host, title)
	host.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.6)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	host.add_child(dim)
	var p := PanelContainer.new()
	p.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var m := overlay_margin(host)
	p.offset_left = m.x
	p.offset_right = -m.x
	p.offset_top = m.y
	p.offset_bottom = -m.y
	host.add_child(p)
	scroll_sheet(host, p, m)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	p.add_child(v)
	var top := HBoxContainer.new()
	v.add_child(top)
	top.add_child(scroll_title(host, title))
	top.add_child(button("Close", func(): host.queue_free(), Vector2(100, 34)))
	host.set_meta("back_close", func(): host.queue_free())
	v.set_meta("overlay", host)
	return v


## "tap" on a touch screen, "click" with a mouse; "hold" or "hover" for what shows a tooltip.
static func click() -> String:
	return "tap" if UiSettings.touch() else "click"


static func hover() -> String:
	return "hold" if UiSettings.touch() else "hover"


static func clear(node: Node) -> void:
	for c in node.get_children():
		node.remove_child(c)
		c.queue_free()


static func trait_color(id: String) -> Color:
	match GameData.trait_def(id).get("category", ""):
		"curse": return bad()
		"blessing": return good()
		"mutation": return Color("#c58fe8")
		"acquired": return Color("#e8a05a")
		"divine": return Color("#ffd75e")
		"racial": return Color("#5ad1c8")
	return Color("#7fb7ff")


static func trait_bbcode(id: String) -> String:
	var def := GameData.trait_def(id)
	return "[color=#%s]%s[/color]" % [trait_color(id).to_html(false), def.get("name", id)]


static func trait_tooltip(id: String) -> String:
	var def := GameData.trait_def(id)
	var s: String = "%s [%s]\n%s" % [def.get("name", id), def.get("category", ""), def.get("description", "")]
	if def.has("story_hook"):
		s += "\n\n" + str(def["story_hook"])
	if def.get("category", "") == "racial":
		s += "\n\nInnate to the race; never lost."
	else:
		s += "\n\nInherit chance: %d%%" % int(round(float(def.get("inherit_chance", 0.0)) * 100.0))
	return s
