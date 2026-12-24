## The strip of button hints along the bottom of the screen while a gamepad is the thing being played with (data/ui/pad_hints.json, read through
## GamePadHints): a badge for each button and what it does in the context the pad is in. PadFocus says which context and whether to show
## it; this only draws, and never takes a click. Rendering only.
extends HFlowContainer

const Kit := preload("res://ui/play/ui_kit.gd")
const UiSkin := preload("res://ui/play/ui_skin.gd")

var _sig := ""


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	grow_vertical = Control.GROW_DIRECTION_BEGIN
	offset_left = 12.0
	offset_right = -12.0
	offset_bottom = -8.0
	alignment = FlowContainer.ALIGNMENT_CENTER
	z_index = 40
	add_theme_constant_override("h_separation", int(GamePadHints.setting("gap")))
	add_theme_constant_override("v_separation", 4)
	visible = false


## Shows the hints of `context` in `style`, or puts the strip away when `on` is false. Redraws only when what is shown changes.
func show_for(context: String, style: String, on: bool) -> void:
	if not on:
		visible = false
		return
	var sig := context + "|" + style
	if sig != _sig:
		_sig = sig
		_build(context, style)
	visible = true


func shown() -> String:
	return _sig if visible else ""


func _build(context: String, style: String) -> void:
	Kit.clear(self)
	var size := int(GamePadHints.setting("font_size"))
	for h in GamePadHints.hints(context, style):
		var skinned := UiSkin.screen_active(self)
		var row := HBoxContainer.new()
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_theme_constant_override("separation", 4)
		var badge := PanelContainer.new()
		badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var box := Kit.style(Color("#2a2740"), 10, Kit.ACCENT)
		box.content_margin_top = 1
		box.content_margin_bottom = 1
		box.content_margin_left = 7
		box.content_margin_right = 7
		if skinned:   # a small parchment plate with the button's name in ink
			var plate := UiSkin.plate_box(false).duplicate() as StyleBoxTexture
			for side in ["left", "right", "top", "bottom"]:
				plate.set("content_margin_" + side, maxf(float(box.get("content_margin_" + side)), 4.0 if side in ["top", "bottom"] else 7.0))
			badge.add_theme_stylebox_override("panel", plate)
			badge.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		else:
			badge.add_theme_stylebox_override("panel", box)
		var g := Kit.label(str(h["glyph"]), size, UiSkin.pal("ink") if skinned else Kit.ACCENT)
		g.mouse_filter = Control.MOUSE_FILTER_IGNORE
		badge.add_child(g)
		row.add_child(badge)
		var l := Kit.label(str(h["label"]), size, Kit.TEXT)
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.9))
		l.add_theme_constant_override("shadow_offset_x", 1)
		l.add_theme_constant_override("shadow_offset_y", 1)
		row.add_child(l)
		add_child(row)
