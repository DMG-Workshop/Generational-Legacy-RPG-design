## The skin for the big management panels (house, chronicle, shops and the like; docs/ART_DIRECTION.md): rows as inset slots, costs
## with a gold coin, wooden tabs with a gold-lit open one, raised parchment buttons, and the family tree's node cards. Every helper
## takes the panel (`host`); it is skinned (`UiSkin.active`) in a pane and in a window over the whole screen, on every device, and the plain
## dark look is what is left without the skin's data. Rendering only.
extends RefCounted

const Kit := preload("res://ui/play/ui_kit.gd")
const UiSettings := preload("res://ui/play/ui_settings.gd")
const UiSkin := preload("res://ui/play/ui_skin.gd")


static func on(host: Control) -> bool:
	return UiSkin.active(host)


## A colour for text that sits in a slot row: the kit's light-on-dark colours stay light, the quiet grey and the red are made to read on
## the slot's brown. Unskinned: the colour as it is.
static func ink(host: Control, c: Color) -> Color:
	return UiSkin.on_face(c, "slot") if on(host) else c


## One row of a list: an inset slot (a dark box with a lit edge below) round `inner`'s place, or the kit's dark panel when not skinned.
## Fill it with `add_child`; its labels are dressed by `label` below, so they are left alone by the pane's dressing.
static func row(host: Control, color: Color = Kit.PANEL) -> PanelContainer:
	if not on(host):
		return Kit.panel(color)
	var p := PanelContainer.new()
	var sb: StyleBoxTexture = UiSkin.inset_box(false).duplicate()
	var c: Array = UiSkin.piece("row")["content"]
	var s := UiSkin.pixel()
	sb.content_margin_left = float(c[0] * s) + 4.0
	sb.content_margin_right = float(c[0] * s) + 4.0
	sb.content_margin_top = float(c[1] * s) + 2.0
	sb.content_margin_bottom = float(c[1] * s) + 2.0
	p.add_theme_stylebox_override("panel", sb)
	p.set_meta("skin_row", true)
	p.set_meta("skin_slot", true)
	p.ready.connect(func(): retint(host, p))   # whatever was put in it, once it is all there
	return p


## A label in a slot row (colour as `ink`).
static func label(host: Control, text: String, size: int = 16, color: Color = Kit.TEXT) -> Label:
	return Kit.label(text, size, ink(host, color))


## A button: the kit's, and when skinned a raised parchment key (ink text; a disabled one is flat, with its text in the quiet ink).
static func button(host: Control, text: String, callback: Callable, min_size: Vector2 = Vector2(0, 38)) -> Button:
	var b := Kit.button(text, callback, min_size)
	if on(host):
		dress_button(b)
	return b


static func dress_button(b: Button) -> void:
	UiSkin.dress_button(b, "parch")


## A price: a gold coin and the number (the words "gold" are left to the label round it). Unskinned: just the number in gold.
static func cost(host: Control, amount: int, affordable: bool = true, size: int = 15) -> Control:
	return coin_text(host, GameText.num(amount), Kit.ACCENT if affordable else Kit.bad(), size)


## A gold coin and some text (a price as the shops write it: "120g", "sells 8g"). Unskinned: just the text.
static func coin_text(host: Control, text: String, color: Color, size: int = 15) -> Control:
	if not on(host):
		return Kit.label(text, size, color)
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 4)
	hb.set_meta("skin_cost", true)
	var coin := TextureRect.new()
	coin.texture = UiSkin.icon_tex("coin")
	coin.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	coin.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	coin.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	coin.custom_minimum_size = Vector2(8 * UiSkin.pixel(), 8 * UiSkin.pixel())
	coin.modulate = UiSkin.pal("gold")
	coin.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	coin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_child(coin)
	var l := Kit.label(text, size, ink(host, color))
	hb.add_child(l)
	return hb


## Puts the colours of every label under `n` (a slot row, or a dark box of the pane) on the slot's brown: the quiet grey and the red are
## made to read, BBCode colours too. Run once a row is built; later text is the row's to colour.
static func retint(host: Control, n: Node) -> void:
	if not on(host):
		return
	if n is Label:
		var l := n as Label
		l.add_theme_color_override("font_color", ink(host, l.get_theme_color("font_color")))
		l.set_meta("skin_done", true)
	elif n is RichTextLabel:
		var r := n as RichTextLabel
		r.add_theme_color_override("default_color", ink(host, r.get_theme_color("default_color")))
		UiSkin._retint_bb(r, "slot")
		r.set_meta("skin_done", true)
	for c in n.get_children():
		if not (c is BaseButton):
			retint(host, c)


## A TabContainer with wooden tabs, the open one lit in gold, over the pane's own face.
static func tabs(host: Control, tc: TabContainer) -> void:
	if not on(host):
		return
	tc.add_theme_stylebox_override("tab_unselected", UiSkin.tab_box("normal"))
	tc.add_theme_stylebox_override("tab_hovered", UiSkin.tab_box("hover"))
	tc.add_theme_stylebox_override("tab_selected", UiSkin.tab_box("on"))
	tc.add_theme_stylebox_override("tab_disabled", UiSkin.tab_box("normal"))
	tc.add_theme_stylebox_override("tab_focus", StyleBoxEmpty.new())
	tc.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	tc.add_theme_color_override("font_unselected_color", UiSkin.tab_text("normal"))
	tc.add_theme_color_override("font_hovered_color", UiSkin.tab_text("hover"))
	tc.add_theme_color_override("font_selected_color", UiSkin.tab_text("on"))
	tc.add_theme_color_override("font_disabled_color", UiSkin.tab_text("disabled"))
	tc.add_theme_color_override("font_outline_color", UiSkin.pal("ink"))
	tc.add_theme_constant_override("outline_size", 2)
	tc.add_theme_constant_override("side_margin", 0)
	UiSkin.dress_font(tc, "tab")
	if UiSettings.touch():   # a fingertip tall, as the buttons are
		var line := tc.get_theme_font("font").get_height(tc.get_theme_font_size("font_size"))
		var pad := (UiSettings.tap_h(0.0) - line) * 0.5
		for st in ["tab_unselected", "tab_hovered", "tab_selected", "tab_disabled"]:
			var sb: StyleBox = tc.get_theme_stylebox(st).duplicate()   # (the skin's own box is shared)
			sb.content_margin_top = maxf(sb.content_margin_top, pad)
			sb.content_margin_bottom = maxf(sb.content_margin_bottom, pad)
			tc.add_theme_stylebox_override(st, sb)


## A toggle button that is a tab (the shops' row of shops): wood, and the open one lit.
static func tab_button(host: Control, b: Button) -> void:
	if not on(host):
		return
	b.add_theme_stylebox_override("normal", UiSkin.tab_box("normal"))
	b.add_theme_stylebox_override("hover", UiSkin.tab_box("hover"))
	b.add_theme_stylebox_override("pressed", UiSkin.tab_box("on"))
	b.add_theme_stylebox_override("hover_pressed", UiSkin.tab_box("on"))
	b.add_theme_stylebox_override("disabled", UiSkin.tab_box("normal"))
	b.add_theme_color_override("font_color", UiSkin.tab_text("normal"))
	b.add_theme_color_override("font_hover_color", UiSkin.tab_text("hover"))
	b.add_theme_color_override("font_pressed_color", UiSkin.tab_text("on"))
	b.add_theme_color_override("font_hover_pressed_color", UiSkin.tab_text("on"))
	b.add_theme_color_override("font_disabled_color", UiSkin.tab_text("disabled"))
	b.add_theme_color_override("font_outline_color", UiSkin.pal("ink"))
	b.add_theme_constant_override("outline_size", 2)
	UiSkin.dress_font(b, "tab")
	b.set_meta("skin_done", true)


## A segmented progress bar of the skin (the house's levels): `kind` is "hp", "mp" or "load" (gold).
static func progress(host: Control, value: float, max_value: float, kind: String = "load") -> Control:
	var pb := Kit.bar(Kit.ACCENT, max_value, value, Vector2(160, 14))
	if on(host):
		UiSkin.dress_bar(pb, kind)
	return pb


## A section's heading: a small crimson ribbon with the words in gold when skinned, else the kit's gold label.
static func heading(host: Control, text: String, size: int = 18) -> Control:
	if not on(host):
		return Kit.label(text, size, Kit.ACCENT)
	var p := PanelContainer.new()
	var rsb: StyleBoxTexture = UiSkin.ribbon_box().duplicate()   # (room for the stitching over and under the words)
	if UiSkin.fine():
		rsb.content_margin_top = 5.0
		rsb.content_margin_bottom = 5.0
	p.add_theme_stylebox_override("panel", rsb)
	p.set_meta("skin_heading", true)
	var l := Kit.label(text, size)
	UiSkin.dress_title(l)
	l.add_theme_font_size_override("font_size", size)
	p.add_child(l)
	return p


## The line that says why a key is shut, as text (never a tooltip), wrapped; `slot` when it sits in a slot row.
static func reason(host: Control, text: String, slot: bool = true, size: int = 14) -> Label:
	var l := label(host, text, size, Kit.dim()) if slot else Kit.label(text, size, Kit.dim())
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return l


## A dropdown dressed as a raised key with a parchment list; unskinned, as it is.
static func option(host: Control, ob: OptionButton) -> void:
	if on(host):
		dress_button(ob)
		UiSkin.dress_popup(ob.get_popup())


## A small framed square for a picture (a portrait) in a slot row: an inset frame, or the kit's dark box when not skinned.
static func frame(host: Control, old: StyleBox) -> StyleBox:
	return UiSkin.inset_box(false) if on(host) else old


## A parchment card with a small crimson ribbon for its heading (a section of a page: the chronicle's Statistics and Ages). Added to `parent`;
## returns the box to fill. Unskinned: a plain gold heading in `parent` itself, which is the box returned.
static func section(host: Control, parent: Control, title: String, size: int = 15) -> VBoxContainer:
	if not on(host):
		parent.add_child(Kit.label(title, size + 2, Kit.ACCENT))
		return parent as VBoxContainer
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", UiSkin.card_box())
	card.set_meta("skin_face", true)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 4)
	card.add_child(v)
	if title != "":
		var rib := PanelContainer.new()
		var rsb: StyleBoxTexture = UiSkin.ribbon_box().duplicate()   # a little more room, so the stitching stays clear of the words
		rsb.content_margin_left = 14.0
		rsb.content_margin_right = 14.0
		rsb.content_margin_top = 6.0
		rsb.content_margin_bottom = 6.0
		rib.add_theme_stylebox_override("panel", rsb)
		rib.set_meta("skin_face", true)
		rib.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		var l := Label.new()
		l.text = title
		UiSkin.dress_title(l)
		l.add_theme_font_size_override("font_size", size)
		l.add_theme_constant_override("outline_size", 2)
		rib.add_child(l)
		v.add_child(rib)
	parent.add_child(card)
	return v


## One figure of a page as an inset row: the name at the left, an optional segmented bar (`frac` 0 to 1; below 0 for none) and the value
## right-aligned in a column of its own so the numbers line up. Skinned only (callers keep their plain text otherwise).
static func figure(host: Control, name: String, value: String, frac: float = -1.0, value_color: Color = Kit.TEXT, bar_w: float = 150.0) -> Control:
	var r := row(host)
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 10)
	r.add_child(hb)
	var n := Kit.label(name, 15, Kit.TEXT)
	n.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	n.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hb.add_child(n)
	if frac >= 0.0:
		var pb := progress(host, clampf(frac, 0.0, 1.0) * 1000.0, 1000.0, "load")
		pb.custom_minimum_size.x = bar_w
		pb.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		hb.add_child(pb)
	if value != "":
		var v := Kit.label(value, 15, value_color)
		v.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		v.custom_minimum_size.x = 96.0
		hb.add_child(v)
	return r


## A line of plain words in a card (ink on parchment, wrapped).
static func note(text: String, quiet: bool = false, size: int = 14) -> Label:
	var l := Kit.label(text, size, Kit.dim() if quiet else Kit.TEXT)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return l
