## Menus by gamepad and keyboard. The game's buttons are ordinary controls, so the engine already moves a focus
## between them with the d-pad, the left stick or the arrow keys and presses the focused one with A or Enter; what
## it does not do is put the focus anywhere to begin with, keep it inside the panel that is open, or go back. This
## node does those: the first pad or arrow input turns "pad mode" on and focuses the first button of the top layer
## (the open panel, else the screen); while it is on, a focus that is lost (the screen was rebuilt) or that strays
## out of the open panel is brought back; B or Escape goes back as Android's back button does (`GameApp.go_back`);
## Start opens or closes the menu. A click or a touch turns pad mode off and drops the focus, so a mouse or a
## finger never sees a focus ring. Rendering only.
extends Node

signal changed   # pad mode, the pad in use or its style changed: the fight screen words its line again

const MenuPanel := preload("res://ui/play/menu_panel.gd")
const UiSettings := preload("res://ui/play/ui_settings.gd")
const Rumble := preload("res://ui/play/rumble.gd")
const HintBar := preload("res://ui/play/pad_hint_bar.gd")

const STICK_DEADZONE := 0.5
const MOVES := ["ui_up", "ui_down", "ui_left", "ui_right", "ui_focus_next", "ui_focus_prev"]

var app: Node
var on := false
var used := false        # a pad was the last thing touched (a click or a touch puts it away): the button hints are shown
var style := ""          # the glyph style of that pad (GamePadHints)
var bar: Control
var _roomed: Variant = null   # the panel made shorter for the strip (a Variant: it may be freed)
var _last: Variant = null   # the last thing that had the focus where it belongs
var _free_for := 0       # frames the world has had the pad while pad mode was still on


func _ready() -> void:
	_bind("ui_accept", JOY_BUTTON_A)   # the engine's own menu actions know the d-pad and stick, but not these two
	_bind("ui_cancel", JOY_BUTTON_B)
	process_mode = Node.PROCESS_MODE_ALWAYS
	style = GamePadHints.style_of("")
	bar = HintBar.new()
	app.add_child.call_deferred(bar)   # (the app is still setting up its children)
	get_viewport().gui_focus_changed.connect(_focus_changed)


## Adds a pad button to one of the engine's menu actions, once.
static func _bind(action: String, button: JoyButton) -> void:
	for e in InputMap.action_get_events(action):
		if e is InputEventJoypadButton and (e as InputEventJoypadButton).button_index == button:
			return
	var ev := InputEventJoypadButton.new()
	ev.button_index = button
	ev.device = -1
	InputMap.action_add_event(action, ev)


## The layer the focus belongs in: the open panel on top, else the screen.
func layer() -> Control:
	if app.current == null:
		return null
	var rep: Variant = app._report   # a Variant: a freed panel cannot be held in a typed variable
	if rep != null and is_instance_valid(rep) and not (rep as Control).is_queued_for_deletion():
		return rep as Control   # the report panel sits on the app itself, over every screen and panel
	var top: Control = app._top_closable(app.current)
	if top != null:
		return top
	var fight := _fight()
	return fight.pad_layer() if fight != null else app.current


## The battle screen that is up (the app's screen, or over the open world's map), or null.
func _fight() -> Control:
	var cur: Control = app.current
	if cur != null and cur.has_method("pad_fight"):
		cur = cur.pad_fight()
	return cur if cur != null and cur.has_method("pad_layer") else null


## The first thing in `n` the focus can rest on: a visible, enabled button or drop-down (a text box only when there
## is nothing else: a focused text box keeps the arrows and Escape to itself).
func first_in(n: Node) -> Control:
	var b := _first(n, false)
	return b if b != null else _first(n, true)


func _first(n: Node, text_boxes: bool) -> Control:
	if n is Control:
		var c: Control = n
		if not c.visible or c.is_queued_for_deletion():
			return null
		if text_boxes and c is LineEdit:
			return c
		if not text_boxes and c is BaseButton and not (c as BaseButton).disabled and c.focus_mode != Control.FOCUS_NONE:
			return c
	for child in n.get_children():
		var found := _first(child, text_boxes)
		if found != null:
			return found
	return null


func _inside(c: Variant, top: Control) -> bool:
	return c != null and top != null and is_instance_valid(c) and not c.is_queued_for_deletion() and c.is_visible_in_tree() and (c == top or top.is_ancestor_of(c))


## Puts the focus on the first button of the top layer (and lets its scroll areas follow the focus).
func refocus() -> void:
	var top := layer()
	if top == null:
		return
	var fight := _fight()
	var from: Control = fight.pad_start() if fight != null and top == fight.pad_layer() else top   # a fight starts on its commands or its list's rows, not the buttons over them
	if from == null:
		return   # a round is playing: the focus waits for the next commands
	var first: Control = top.focus_first() if from == top and top.has_method("focus_first") else null   # (a screen may say where to begin: the title's Continue)
	if first == null:
		first = first_in(from)
	if first == null and from != top:
		if top == fight:
			return
		first = first_in(top)
	_follow(top)
	if first != null:
		first.grab_focus()


func _follow(n: Node) -> void:
	if n is ScrollContainer:
		(n as ScrollContainer).follow_focus = true
	for c in n.get_children():
		_follow(c)


func set_on(value: bool) -> void:
	if on == value:
		return
	on = value
	if on:
		var owner := get_viewport().gui_get_focus_owner()
		if not _inside(owner, layer()):
			refocus()
	else:
		var owner := get_viewport().gui_get_focus_owner()
		if owner != null and not (owner is LineEdit):   # a text box being typed in keeps its caret
			owner.release_focus()
	changed.emit()


func _process(_delta: float) -> void:
	if on and _world_free():   # the panel that had the focus is gone and the world has the pad again: it moves the heir, not a ring
		_free_for += 1
		if _free_for >= 2:   # (a frame later, so the B that closed the panel is not also read by the world as "back")
			set_on(false)
	elif on:
		_free_for = 0
		if not _inside(get_viewport().gui_get_focus_owner(), layer()):
			refocus()
	if is_instance_valid(bar) and bar.is_inside_tree():
		bar.show_for(hints_of() if used else "", style, used)
		_make_room()


## How much of the screen's foot the strip of hints takes, 0 with none.
func strip_h() -> float:
	return bar.size.y - bar.offset_bottom if is_instance_valid(bar) and bar.is_inside_tree() and bar.visible else 0.0


## On a window too small for panes a panel fills the screen: it ends above the strip while that shows, so no key of its lies under a hint.
func _make_room() -> void:
	var top := layer() if app.current != null else null
	var room := strip_h() if UiSettings.compact(app) else 0.0
	if _roomed != null and is_instance_valid(_roomed) and (_roomed != top or room == 0.0):
		(_roomed as Control).offset_bottom = 0.0
		_roomed = null
	if room > 0.0 and top != null and top != app.current and top.has_meta("back_close") and not top.has_meta("pane_hud") \
			and top.anchor_top == 0.0 and top.anchor_bottom == 1.0 and (top.offset_bottom == 0.0 or top == _roomed):
		top.offset_bottom = -room
		_roomed = top


## Whether the open world has the pad: its screen says so when nothing is over the map (no panel, popup or fight), the panel ring
## aside, which reads the pad itself. Then the buttons and the stick are the world's, and the focus does not wake.
func _world_free() -> bool:
	return app.current != null and app.current.has_method("pad_free") and bool(app.current.pad_free())


## What the pad is doing now, for the hints: world, ring, panel or pack (data/ui/pad_hints.json).
func context() -> String:
	var cur: Control = app.current if app != null else null
	if cur == null:
		return "panel"
	if cur.has_method("pad_ring_up") and bool(cur.pad_ring_up()):
		return str(cur.get("_radial").get_meta("pad_context", "ring"))   # (the action ring's pages have hints of their own)
	var top := layer()
	if top != null and top.has_meta("pad_context"):
		return str(top.get_meta("pad_context"))
	var fight := _fight()
	if fight != null:
		return fight.pad_context()
	return "world" if _world_free() else "panel"


## The list of hints for it: the context's own, but for the action ring's first page, where the shoulders turn the 2.5D view while it shows.
func hints_of() -> String:
	var c := context()
	return "ring_actions_turn" if c == "ring_actions" and app.current.has_method("in_3d") and app.current.in_3d() else c


## Whether the focus already rests on a button that waits for it (the title's Continue, a question's safe answer: the meta `focus_ready`),
## so the first press or move is not spent on waking it.
func _ready_focus() -> bool:
	var owner := get_viewport().gui_get_focus_owner()
	return owner != null and owner.has_meta("focus_ready") and _inside(owner, layer())


func _focus_changed(c: Control) -> void:
	if not on:
		return
	if _inside(c, layer()):
		_last = c
	elif _inside(_last, layer()):
		_last.grab_focus.call_deferred()   # a move that found nothing in the open panel stays where it was
	else:
		refocus.call_deferred()


func _is_move(ev: InputEvent) -> bool:
	if ev is InputEventJoypadMotion:
		return absf((ev as InputEventJoypadMotion).axis_value) >= STICK_DEADZONE
	for a in MOVES:
		if ev.is_action_pressed(a):
			return true
	return false


func _input(ev: InputEvent) -> void:
	if ev is InputEventMouseButton or ev is InputEventScreenTouch:
		if ev.is_pressed():
			var was_used := used
			used = false
			Rumble.use(-1)
			if on:
				set_on(false)
			elif was_used:
				changed.emit()
		return
	if ev is InputEventKey and ev.is_pressed():
		Rumble.use(-1)
	if (ev is InputEventJoypadButton and ev.is_pressed()) or (ev is InputEventJoypadMotion and absf((ev as InputEventJoypadMotion).axis_value) >= STICK_DEADZONE):
		var was_style := style if used else ""
		used = true
		Rumble.use(ev.device)
		style = GamePadHints.style_of(Input.get_joy_name(ev.device))
		if style != was_style:
			changed.emit()
	if on and get_viewport().gui_get_focus_owner() == null and _is_move(ev) and _fight() != null:   # mid-round: a move still reaches the speed buttons
		var first := first_in(layer())
		if first != null:
			first.grab_focus()
			get_viewport().set_input_as_handled()
		return
	if ev is InputEventJoypadButton and ev.is_pressed():
		if _world_free():
			if (ev as InputEventJoypadButton).button_index == JOY_BUTTON_START:
				_menu()
				get_viewport().set_input_as_handled()
			return   # the rest belong to the world (A uses, X digs, Select opens the ring)
		var was := on or _ready_focus()
		set_on(true)
		if (ev as InputEventJoypadButton).button_index == JOY_BUTTON_START:
			_menu()
			get_viewport().set_input_as_handled()
		elif not was and (ev.is_action_pressed("ui_accept") or _is_move(ev)):
			get_viewport().set_input_as_handled()   # the press that woke the focus shows it: it does not also move it or press a button
		return
	if (ev is InputEventJoypadMotion or ev is InputEventKey) and _is_move(ev) and not on:
		if get_viewport().gui_get_focus_owner() is LineEdit:
			return   # arrows in a text box move its caret
		if _world_free():
			return   # the stick and the arrows walk the heir
		if _ready_focus():
			set_on(true)
			return   # (the ring is there already: the first move moves it)
		set_on(true)
		get_viewport().set_input_as_handled()   # the first move shows where the focus is; the next one moves it


func _unhandled_input(ev: InputEvent) -> void:
	if ev.is_action_pressed("ui_cancel"):
		app.go_back()
		get_viewport().set_input_as_handled()


## Start: the menu, or away with it.
func _menu() -> void:
	for c in app.current.get_children():
		if c is MenuPanel and not c.is_queued_for_deletion():
			app.go_back()
			return
	app.open_menu()
