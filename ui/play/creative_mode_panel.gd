## The founder's creative-mode switches (see GameCreative), opened from the title screen's founding form, like the hard-mode
## panel: each switch is turned on or off, the "Creative" preset turns them all on and All off clears them. With hard-mode
## options chosen nothing can be switched on (a creative house is never a hard-mode one) and the reason is shown instead.
## Every name and line comes from data/game/creative.json. The panel only keeps the choices and hands them back through
## `on_change`; the dynasty is founded with them by the title's Begin button. Nothing here computes a result.
extends Control

const Kit := preload("res://ui/play/ui_kit.gd")
const UiSettings := preload("res://ui/play/ui_settings.gd")

var opts: Dictionary = {}
var hard: Dictionary = {}   # the founder's hard-mode choices: with any, creative mode is shut
var on_change: Callable
var _body: VBoxContainer


func _ready() -> void:
	opts = opts.duplicate()
	var v := Kit.overlay(self, GameCreative.text("panel_title"))
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(scroll)
	_body = VBoxContainer.new()
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body.add_theme_constant_override("separation", 8)
	scroll.add_child(_body)
	_build()


func _build() -> void:
	Kit.clear(_body)
	var note := _wrapped(GameCreative.text("panel_note"), Kit.dim())
	note.tooltip_text = GameCreative.text("panel_tip")
	note.mouse_filter = Control.MOUSE_FILTER_STOP
	_body.add_child(note)
	var shut := not hard.is_empty()
	if shut:
		_body.add_child(_wrapped(GameCreative.text("not_with_hard"), Kit.bad()))
	var top := _flow()
	var all := Kit.button(GameCreative.text("preset"), _preset, Vector2(130, 0))
	all.name = "Preset"
	all.custom_minimum_size.y = UiSettings.tap_h(0)
	all.disabled = shut
	top.add_child(all)
	var none := Kit.button(GameCreative.text("clear"), _clear, Vector2(130, 0))
	none.custom_minimum_size.y = UiSettings.tap_h(0)
	top.add_child(none)
	for key in GameCreative.SWITCHES:
		var on: bool = opts.get(key, false) == true
		_body.add_child(Kit.label(GameCreative.switch_name(key), 17, Kit.ACCENT))
		_body.add_child(_wrapped(GameCreative.switch_about(key), Kit.TEXT))
		var row := _flow()
		_pick(row, GameCreative.text("is_off"), not on, _choose.bind(key, false), false)
		_pick(row, GameCreative.text("on"), on, _choose.bind(key, true), shut)
	var done := Kit.button(GameCreative.text("close"), func(): queue_free(), Vector2(0, 0))
	done.custom_minimum_size.y = UiSettings.tap_h(0)
	_body.add_child(done)


func _flow() -> HFlowContainer:
	var row := HFlowContainer.new()
	row.add_theme_constant_override("h_separation", 8)
	row.add_theme_constant_override("v_separation", 8)
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body.add_child(row)
	return row


## One of a row of choices, the one in use marked.
func _pick(row: Control, text: String, on: bool, cb: Callable, shut: bool) -> void:
	var b := Kit.button(("> " if on else "") + text, cb, Vector2(130, 0))
	b.custom_minimum_size.y = UiSettings.tap_h(0)
	b.set_meta("chosen", on)
	b.disabled = shut
	row.add_child(b)


func _wrapped(text: String, color: Color) -> Label:
	var l := Kit.label(text, 14, color)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l


func _preset() -> void:
	opts = GameCreative.preset()
	_changed()


func _clear() -> void:
	opts = {}
	_changed()


func _choose(key: String, value: bool) -> void:
	opts[key] = value
	_changed()


func _changed() -> void:
	opts = (GameCreative.choices(opts)["creative"] as Dictionary).duplicate()   # only what is on is kept
	if on_change.is_valid():
		on_change.call(opts.duplicate())
	_build()
