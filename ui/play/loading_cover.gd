## A loading screen: a scroll with a bar, over whatever is on the screen, that takes every press while something is made. `hold` puts one up for a
## piece of work that would freeze the window (the scroll is seen first, then the work is done) or until something is ready; the open world's own
## (WorldOpening) adds the steps of making a world. Words in data/ui/menus.json `opening`.
extends Control

const Kit := preload("res://ui/play/ui_kit.gd")
const UiSettings := preload("res://ui/play/ui_settings.gd")
const UiSkin := preload("res://ui/play/ui_skin.gd")
const SkinScreen := preload("res://ui/play/skin_screen.gd")
const MenuKit := preload("res://ui/play/menu_kit.gd")
const SEEN := 2   # frames the scroll stands before the work under it begins, so that it is on the screen by then

var bar: ProgressBar
var line: Label
var _until: Callable = Callable()   # `hold`'s: whether the work may begin
var _then: Callable = Callable()
var _frames := 0


static func words() -> Dictionary:
	return MenuKit.data()["opening"]


## Puts a loading screen over `parent` that says `text`, waits until `until` (optional) says yes, then calls `then` and goes.
static func hold(parent: Control, text: String, then: Callable, until: Callable = Callable()) -> Control:
	var c: Control = load("res://ui/play/loading_cover.gd").new()
	c._then = then
	c._until = until
	c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	parent.add_child(c)
	c.line.text = text
	return c


func _ready() -> void:
	_build()


func _process(delta: float) -> void:
	_frames += 1
	bar.value = lerpf(bar.value, 0.95, minf(1.0, delta))   # (how long it takes is not known: it only shows that something is being done)
	if _frames <= SEEN or (_until.is_valid() and not _until.call()):
		return
	set_process(false)
	if _then.is_valid():
		_then.call()
	queue_free()


func _build() -> void:
	set_meta("modal", true)
	mouse_filter = Control.MOUSE_FILTER_STOP   # nothing under it is pressed
	z_index = 25
	SkinScreen.apply(self, false)
	var back := ColorRect.new()
	back.color = Kit.BG
	back.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(back)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	var p := PanelContainer.new()
	p.custom_minimum_size = Vector2(minf(440.0, UiSettings.room(self).x - 24.0), 0)
	center.add_child(p)
	Kit.scroll_sheet(self, p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	p.add_child(v)
	v.add_child(SkinScreen.ribbon(Kit.label(str(words()["title"]), 22, Kit.ACCENT)))
	line = Kit.label("", 16, Kit.TEXT)
	line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(line)
	bar = ProgressBar.new()
	bar.max_value = 1.0
	bar.step = 0.0
	bar.show_percentage = false
	bar.custom_minimum_size.y = 18
	v.add_child(bar)
	if UiSkin.screen_active(self):
		UiSkin.dress_bar(bar, "xp")


## No key reaches the screens under it (Android's back button asks the app, which finds nothing to close).
func _input(event: InputEvent) -> void:
	if event is InputEventKey or event is InputEventJoypadButton or event is InputEventScreenTouch:
		get_viewport().set_input_as_handled()
