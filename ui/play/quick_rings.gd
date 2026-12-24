## The action ring of the open world: the action bar's slots, each companion order and the build bar's tools, for a player with a
## gamepad (hold or tap the left trigger), a finger (the bar's More and Orders) or the keyboard (the ` key). A node beside the sandbox
## screen: it opens a ChoiceRing as that screen's ring (`_radial`, so Back, the hints and the pad's focus treat it as the panel ring),
## fills its pages, and does what is chosen **through the screen's own functions**, the ones the keys call, so rules, costs and refusals
## are theirs. GameSlots and GameCompanions.why_not say beforehand what would be refused. The world waits while a ring is up.
extends Node

const ChoiceRing := preload("res://ui/play/choice_ring.gd")
const UiSettings := preload("res://ui/play/ui_settings.gd")
const WorldInput := preload("res://ui/play/world_input.gd")
const Kit := preload("res://ui/play/ui_kit.gd")

var screen: Control             # SandboxScreen
var ring: Control = null
var _down := false              # the trigger (or key) is held
var _stale := false             # the pad or the window went while it was held: a trigger still on its way up is not a new pull
var _down_ms := 0
var _flipped := false           # the page was changed while it was held: letting go with nothing pointed at leaves the ring up
var _turned := false            # the view was turned while it was held: letting go with nothing pointed at just closes the ring
var _picked := ""
var _panels: Array = []         # what was over the map when the ring opened
var _wait_stick := false        # the stick chose an item: it walks the heir again once it has been let go


static func attach(to: Control) -> Node:
	var q: Node = load("res://ui/play/quick_rings.gd").new()
	q.screen = to
	q.name = "QuickRings"
	to.add_child(q)
	Input.joy_connection_changed.connect(q._pad_gone)
	return q


# ---------------------------------------------------------------- opening and closing

func _unhandled_input(event: InputEvent) -> void:
	if event.is_echo() or not event.is_action("world_actions"):
		return
	var held := event.is_pressed()
	if event is InputEventJoypadMotion:   # a trigger comes in many small steps
		var v := absf((event as InputEventJoypadMotion).axis_value)
		if _stale and v >= ChoiceRing.ring_setting("trigger_off"):
			return
		_stale = false
		held = v >= ChoiceRing.ring_setting("trigger_off" if _down else "trigger_on")
	if held == _down:
		return
	_down = held
	get_viewport().set_input_as_handled()
	if not held:
		_let_go()
	elif ring != null:
		ring.choose("")   # left up by a tap: the same button puts it away
	else:
		_down_ms = Time.get_ticks_msec()
		open("actions", not event is InputEventKey, false)


## Puts a ring up on a page. `stay`: it is up until something is chosen (a tap, a button on the screen), not only while a button is held.
func open(page: String, by_pad: bool = false, stay: bool = true) -> void:
	if screen._fight != null or screen._radial != null or screen._modal_open() or screen.app.dynasty.battle != null or (by_pad and not screen.pad_free()):
		return
	_picked = ""
	_flipped = false
	_turned = false
	_panels = _over()
	ring = ChoiceRing.new()
	ring.quick = self
	ring.by_pad = by_pad
	ring.by_touch = not by_pad and UiSettings.touch()
	ring.sticky = stay
	ring.centre = ChoiceRing.fit_square(screen.size * 0.5 if by_pad or stay else screen.get_local_mouse_position(), screen.size)
	ring.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ring.mouse_filter = Control.MOUSE_FILTER_STOP
	ring.z_index = 30
	ring.set_meta("modal", true)
	ring.chosen.connect(func(id: String): _picked = id)
	var r := ring
	r.tree_exited.connect(func(): ring = null if ring == r else ring)   # (Back or the panel ring's button may put it away)
	screen._radial = r
	screen.fingers = screen.fingers.get_script().new()   # (a thumb on the stick lifts over the ring, unheard)
	screen.add_child(r)
	_show("build" if page == "actions" and screen.mode == "build" else page)


## The button was let go: what is pointed at is chosen, or a quick tap leaves the ring up.
func _let_go() -> void:
	if ring == null or ring.sticky or ring.over:
		return
	var i: int = ring.hover
	if i >= 0:
		press(i)
		if not ring.sticky:   # (Orders leaves its page up; a stepping or a shut item, let go over, closes the ring)
			ring.choose("")
	elif _turned:   # it was held to turn the view
		ring.choose("")
	elif _flipped or float(Time.get_ticks_msec() - _down_ms) / 1000.0 < ChoiceRing.setting("tap_seconds"):
		ring.sticky = true
		ring.queue_redraw()
	else:
		ring.choose("")


## Whatever lies over the map that waits for the player, the ring aside.
func _over() -> Array:
	return screen.get_children().filter(func(c): return c != ring and not c.is_queued_for_deletion() and (c.has_meta("modal") or (c.has_meta("back_close") and not c.has_meta("pane_hud"))))


## A fight, a death or a panel has come: the ring makes way.
func interrupted() -> bool:
	var d: GameDynasty = screen.app.dynasty
	return d.battle != null or d.state != "life" or screen._fight != null or _over().any(func(c): return c not in _panels)


## The ring's last frame (after the world has read this frame's buttons, so the A that chose does not also use a door): it goes, and what
## was chosen is done.
func ended(r: Control) -> void:
	var by_pad: bool = r.by_pad
	var page: String = r.page
	var cut := interrupted()
	ring = null
	if screen._radial == r:
		screen._radial = null
	r.queue_free()
	_wait_stick = by_pad
	if _picked == "" or cut:
		return
	_do(page, _picked)
	var pad: Variant = screen.app.get("pad")
	if by_pad and pad != null and not screen.pad_free():
		pad.set_on(true)   # a panel came up: the pad is its


## The stick's push for the walk: nothing until the stick that chose an item has been let go.
func still(move: Vector2) -> Vector2:
	if _wait_stick and move.length() < 0.2:
		_wait_stick = false
	return Vector2.ZERO if _wait_stick else move


func _pad_gone(_device: int, there: bool) -> void:
	if not there:
		_stale = _down
		_down = false
		if ring != null and ring.by_pad:
			ring.choose("")


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:   # the release will never be heard
		_stale = _stale or _down
		_down = false
		if ring != null and not ring.sticky:
			ring.choose("")


func _exit_tree() -> void:
	if ring != null and is_instance_valid(ring) and screen._radial == ring:
		screen._radial = null


# ---------------------------------------------------------------- the pages

func _show(page: String) -> void:
	ring.page = page
	ring.set_meta("pad_context", "ring_" + page)
	refresh()


## Fills the page from what holds now.
func refresh() -> void:
	ring.items = []
	ring.info = ""
	var keys: bool = not ring.by_pad and not ring.by_touch
	if ring.page == "orders":
		_fill_orders(keys)
	else:
		for it in ChoiceRing.data()["rings"][ring.page]:
			var id := str(it["id"])
			ring.items.append({"id": id, "label": str(it["label"]), "tip": str(it["tip"]), "held": false, "keep": bool(it.get("keep", false)),
				"off": GameSlots.why_not(screen.sb, id) if ring.page == "actions" else "",
				"sub": _now(id) if ring.page == "build" else (ChoiceRing.key_name(str(it.get("action", ""))) if keys else "")})
		ring.hub = [ChoiceRing.ring_text(ring.page), ChoiceRing.ring_text("stop" if ring.page == "build" else "close")] if not ring.by_pad else [ChoiceRing.ring_text(ring.page), ""]
	ring.queue_redraw()


## What a building tool is set to.
func _now(id: String) -> String:
	match id:
		"piece":
			return str(GameBuild.pieces()[screen.build_kind]["name"])
		"level":
			return screen.sb.level_name()
		"timber":
			return screen.sb.timber_line().trim_prefix("Wood: ")
		"house":
			return screen.house_button.text.trim_prefix("House: ")
	return ""


## The companion the orders are for ("" for everyone): the one chosen in the world, as with the order keys.
func who() -> String:
	return screen.selected_companion if screen.sb.d.party.has_member(screen.selected_companion) else ""


func many() -> bool:
	return screen.sb.d.party.members.size() > 1


func _fill_orders(keys: bool) -> void:
	var d: GameDynasty = screen.sb.d
	var all: Array = d.party.members
	var id := who()
	var to: Array = all.filter(func(m): return id == "" or str(m["id"]) == id)
	for o in GameCompanions.ORDERS:
		var n := to.filter(func(m): return GameCompanions.order_of(d, str(m["id"])) == str(o)).size()
		var off := GameSlots.why_not(screen.sb, "orders")
		if off == "":
			var whys: Array = to.map(func(m): return GameCompanions.why_not(d, str(m["id"]), str(o)))
			off = str(whys[0]) if whys.all(func(w): return w != "") else ""
		var held := n > 0 and n == to.size()
		var sub: String = ChoiceRing.ring_text("now") if held else (ChoiceRing.ring_text("some", {"n": n, "of": to.size()}) if n > 0 else (ChoiceRing.key_name("world_order_" + str(o)) if keys else ""))
		ring.items.append({"id": str(o), "label": GameCompanions.order_name(str(o)), "sub": sub, "held": held, "off": off, "keep": false,
			"tip": GameCompanions.order_tip(d, str(to[0]["id"]) if to.size() == 1 else "", str(o))})
	if all.is_empty():
		ring.hub = [ChoiceRing.ring_text("nobody"), ""]
		ring.info = GameSlots.why_not(screen.sb, "orders")
		return
	var change := ""
	if many():
		change = "%s / %s" % [ring.glyph("left_shoulder"), ring.glyph("right_shoulder")] if ring.by_pad else ChoiceRing.ring_text("change")
	ring.hub = [str(to[0]["name"]) if to.size() == 1 else ChoiceRing.ring_text("everyone"), change]
	ring.info = ", ".join(to.map(func(m): return ChoiceRing.ring_text("holds", {"name": str(m["name"]).get_slice(" ", 0), "order": GameCompanions.order_name(GameCompanions.order_of(d, str(m["id"])))})))


# ---------------------------------------------------------------- choosing

## Item `i` was chosen while the ring is up (A, a tap, or let go over it).
func press(i: int) -> void:
	if ring == null or ring.over or i < 0 or i >= ring.items.size():
		return
	var it: Dictionary = ring.items[i]
	if str(it["off"]) != "":
		screen.last_line = str(it["off"])   # the line the key would have said; nothing is done
	elif str(it["id"]) == "orders":
		ring.sticky = true
		ring.hover = -1
		_show("orders")
	elif bool(it["keep"]):
		_do(ring.page, str(it["id"]))
		refresh()
	else:
		ring.choose(str(it["id"]))


## X: from the actions to the orders and back; while building, building ends.
func flip() -> void:
	if ring.page == "build":
		ring.choose("stop")
		return
	_flipped = true
	ring.hover = -1
	_show("actions" if ring.page == "orders" and screen.mode != "build" else ("build" if ring.page == "orders" else "orders"))


## The middle of the ring, clicked or tapped: whom the orders are for, or away with it.
func press_middle() -> void:
	if ring.page == "orders":
		if many():
			next_who(1)
	else:
		ring.choose("stop" if ring.page == "build" else "")


## A shoulder (or Y: back as it was, `steps` 0) while the actions are up, in the 2.5D view: turns the view under the ring, which stays up for
## as long as the button that opened it is held. False when there is nothing to turn.
func turn_view(steps: int) -> bool:
	if ring == null or ring.over or ring.page != "actions" or not screen.in_3d():
		return false
	screen.turn_view(steps)
	_turned = true
	return true


## The next one the orders are for: everyone, then each companion. It is the companion chosen in the world, drawn with their ring.
func next_who(step: int) -> void:
	if ring.page != "orders" or not many():
		return
	var ids: Array = [""] + screen.sb.d.party.members.map(func(m): return str(m["id"]))
	screen.selected_companion = str(ids[posmod(ids.find(who()) + step, ids.size())])
	refresh()


func _do(page: String, id: String) -> void:
	if page == "orders":
		screen._order_key(id)
		return
	match id:
		"fish":
			screen._fish()
		"camp":
			screen._camp()
		"goal":
			screen._cycle_goal()
		"place":
			screen._build()
		"piece":
			screen._next_piece()
		"level":
			screen._next_level()
		"timber":
			screen._next_timber()
		"remove":
			screen._remove()
		"repair":
			screen._repair()
		"house":
			screen._next_house_size()
		"raise":
			screen._raise_house()
		"stop":
			screen._set_mode("walk")
		_:
			screen._slot_do(id)


# ---------------------------------------------------------------- a touch screen's bar

## The More button, second on a touch screen's bar, and the bar kept on the screen: what does not fit and is on the ring or under the
## thumb leaves it (`bar_drop`, first to last), so the rest is never pushed off the edge at a large text size.
func touch_bar(bar: HBoxContainer) -> void:
	var more := Kit.button(ChoiceRing.ring_text("more"), func(): open("actions"), Vector2(72, screen.BAR - 12))
	more.name = "MoreButton"
	bar.add_child(more)
	bar.move_child(more, 1)
	for word in ChoiceRing.data()["rings"]["bar_drop"]:
		var need := 0.0
		var found: Button = null
		for b in bar.get_children():
			if b is Button and not b.has_meta("on_ring"):
				need += maxf(b.get_combined_minimum_size().x, b.custom_minimum_size.x) + bar.get_theme_constant("separation")
				if b.text == str(word):
					found = b
		if need <= screen.size.x - 16.0:
			return
		if found != null:
			found.set_meta("on_ring", true)
			found.visible = false
