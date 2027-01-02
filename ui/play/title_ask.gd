## A question over the title about a saved game: what would be lost, the safe answer first and with the focus, the other beside it. Escape,
## B and Back are the safe answer. Given `choices` ([slot, text, detail] each) it asks which instead, a row and a button for each, and the
## safe answer stays first. Rendering only: what is done is its `on_yes`.
extends Control

const Kit := preload("res://ui/play/ui_kit.gd")
const UiSettings := preload("res://ui/play/ui_settings.gd")
const SkinScreen := preload("res://ui/play/skin_screen.gd")

var title := ""
var question := ""
var keep := ""             # the safe answer
var yes := ""              # the other one, or each choice's button
var choices: Array = []
var on_yes: Callable       # called after it is gone, with the slot when it had choices
var on_keep: Callable
var keep_button: Button
var yes_button: Button


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	set_meta("modal", true)
	set_meta("back_close", close)
	z_index = 22
	SkinScreen.apply(self, false)
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.7)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	var scroll := ScrollContainer.new()
	scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	add_child(scroll)
	var center := CenterContainer.new()
	center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.add_child(center)
	var p := PanelContainer.new()
	p.custom_minimum_size = Vector2(minf(600.0, UiSettings.room(self).x - 24.0), 0)
	center.add_child(p)
	Kit.scroll_sheet(self, p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	p.add_child(v)
	var t := Kit.label(title, 22, Kit.ACCENT)
	t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(SkinScreen.ribbon(t))
	v.add_child(_line(question, 16, Kit.TEXT))
	keep_button = Kit.button(keep, close, Vector2(0, 46))
	keep_button.name = "Keep"
	keep_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if choices.is_empty():
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 24)
		v.add_child(row)
		row.add_child(keep_button)
		yes_button = Kit.button(yes, _yes, Vector2(0, 46))
		yes_button.name = "Yes"
		yes_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(yes_button)
	else:
		v.add_child(keep_button)
		for c in choices:
			var row := HBoxContainer.new()
			row.add_theme_constant_override("separation", 10)
			v.add_child(row)
			var what := VBoxContainer.new()
			what.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			what.add_theme_constant_override("separation", 0)
			row.add_child(what)
			what.add_child(_line(str(c[1]), 15, Kit.TEXT))
			if str(c[2]) != "":
				what.add_child(_line(str(c[2]), 13, Kit.dim()))
			var b := Kit.button(yes, _chosen.bind(int(c[0])), Vector2(120, 40))
			b.name = "Choose_%d" % int(c[0])
			b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			row.add_child(b)
	keep_button.set_meta("focus_ready", true)   # (Enter or A answers it as it is: the safe way)
	keep_button.grab_focus(UiSettings.touch())


func _line(words: String, size: int, color: Color) -> Label:
	var l := Kit.label(words, size, color)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return l


func focus_first() -> Control:
	return keep_button


func close() -> void:
	_go(on_keep, [])


func _yes() -> void:
	_go(on_yes, [])


func _chosen(slot: int) -> void:
	_go(on_yes, [slot])


func _go(then: Callable, args: Array) -> void:
	if is_queued_for_deletion():
		return   # (a second press in the same frame)
	hide()
	queue_free()
	if then.is_valid():
		then.callv(args)
