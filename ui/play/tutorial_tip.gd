## The first-heir tutorial's tip strip: one short tip about what to do next with a way to switch the
## tips off, and the marking of the buttons the tip points at. Which tip to show is
## core/game/game_tutorial.gd's question; the text is in data/ui/tutorial.json. The strip is a single
## row so it takes as little height as it can: a phone at large text has none to spare.
extends RefCounted

const Kit := preload("res://ui/play/ui_kit.gd")
const UiSkin := preload("res://ui/play/ui_skin.gd")
const UiSettings := preload("res://ui/play/ui_settings.gd")

const HIGHLIGHT := Color("#3d3860")
const SKIP_W := 96.0


## The strip for `tip` (from GameTutorial.current), its text wrapped to fit `width` UI units. Pressing
## Skip tips calls `on_skip`.
static func make(tip: Dictionary, width: float, on_skip: Callable, skip_text: String = "Skip tips", node_name: String = "TutorialTip") -> Control:
	var p := PanelContainer.new()
	p.name = node_name
	p.add_theme_stylebox_override("panel", Kit.style(Color("#241f3a"), 8, Kit.ACCENT))   # (what is left without the skin's data)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	p.add_child(row)
	var big := UiSettings.get_scale() >= float(UiSettings.setting("big_text_from"))   # a phone at 175% or 200% has no height to spare
	var body := Kit.label(str(tip["text"]), 13 if big else 14)
	body.name = "TipText"
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	body.custom_minimum_size.x = maxf(120.0, width - 20.0 - 8.0 - SKIP_W - 12.0)
	row.add_child(body)
	var skip := Kit.button(skip_text, on_skip, Vector2(SKIP_W, 28))
	skip.name = "SkipTips"
	skip.add_theme_font_size_override("font_size", 13)
	skip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(skip)
	p.tree_entered.connect(func(): _dress(p, body, skip))   # a parchment plate, on every device
	return p


## The strip as a parchment plate with ink text and a parchment key.
static func _dress(p: PanelContainer, body: Label, skip: Button) -> void:
	if not UiSkin.screen_active(p):
		return
	var box := UiSkin.plate_box(false).duplicate() as StyleBoxTexture   # the margins it was designed with, whatever the size of a pixel: it has no height to spare
	box.content_margin_left = 10.0
	box.content_margin_right = 10.0
	box.content_margin_top = 8.0
	box.content_margin_bottom = 8.0
	p.add_theme_stylebox_override("panel", box)
	p.set_meta("skin_face", true)
	body.add_theme_color_override("font_color", UiSkin.pal("ink"))
	body.set_meta("skin_done", true)
	UiSkin.dress_button(skip, "parch")


## Marks the buttons a tip points at: those whose text starts with one of its `highlight` words.
static func mark(buttons: Array, tip: Dictionary) -> void:
	for b in buttons:
		if not (b is Button):
			continue
		for word in tip.get("highlight", []):
			if (b as Button).text.begins_with(str(word)):
				if UiSkin.screen_active(b):
					UiSkin.mark_on(b, true)   # the crimson plank, as for a chosen button
				else:
					b.add_theme_stylebox_override("normal", Kit.style(HIGHLIGHT, 6, Kit.ACCENT))
					b.add_theme_color_override("font_color", Kit.ACCENT)
				b.set_meta("tutorial_mark", true)
				break


## The same marking for controls that stay on screen while the tips change (the open world's action bar and thumb buttons):
## a gold ring and wash laid over each one a `highlight` word starts (a button by its text, an action slot by its label),
## and taken off the rest. `tip` {} takes every ring off. The control's own look is never touched.
static func ring(controls: Array, tip: Dictionary) -> void:
	for c in controls:
		var words := str((c as Button).text if c is Button else c.get("label"))
		var wanted: bool = (tip.get("highlight", []) as Array).any(func(w): return words.begins_with(str(w)))
		var mark_node: Node = c.get_node_or_null("TutorialMark")
		if wanted and mark_node == null:
			var p := Panel.new()
			p.name = "TutorialMark"
			p.mouse_filter = Control.MOUSE_FILTER_IGNORE
			var box := Kit.style(Color(Kit.ACCENT, 0.22), 6, Kit.ACCENT)
			box.set_border_width_all(3)
			box.set_expand_margin_all(2.0)
			p.add_theme_stylebox_override("panel", box)
			c.add_child(p)
			p.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			c.set_meta("tutorial_mark", true)
		elif not wanted and mark_node != null:
			c.remove_child(mark_node)
			mark_node.queue_free()
			c.remove_meta("tutorial_mark")
