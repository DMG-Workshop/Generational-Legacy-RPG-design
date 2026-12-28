## The pack pane (docs/PLAYER_INTERFACE.md, slice 4): what the heir carries as a grid of icons, and, for a bag (`bag` set), what that
## bag holds, in a pane of its own. Drag an item onto a bag square to put it in, drag one out of a bag onto the pane to take it out,
## drag worn gear onto the pack to take it off, double click gear to wear it or a bag to open it; Drop leaves the chosen item behind.
## Rendering only: GameItems, GameBags and GameCarry do everything.
extends Control

const Kit := preload("res://ui/play/ui_kit.gd")
const ItemSlot := preload("res://ui/play/item_slot.gd")

const COLUMNS := 6
const MIN_SLOTS := 24

var dynasty: GameDynasty
var bag := ""                   # "" is the pack itself; a bag's id shows what is in that bag
var on_change := Callable()     # func(): the pack changed; the other panes redraw
var on_open_bag := Callable()   # func(bag_id): open that bag's pane
var on_smoke := Callable()      # func() -> String: break a smoke pot where the heir stands, and say what came of it (the open world's screen)
var on_camp := Callable()       # func() -> String: pitch (or strike) a camp where the heir stands, and say what came of it (the open world's screen)
var on_fish := Callable()       # func() -> String: take the rod to the water (opens the fishing panel when the heir is at a bank), and say what came of it
var on_chart := Callable()      # func() -> String: read a surveyor's chart where the heir stands, and say what came of it (the open world's screen)
var _grid: GridContainer
var _head: Label
var _slow: Label   # why the walk is slow, "" and hidden while it is not
var _line: Label
var _picked := ""
var _actions: HBoxContainer
var _tools: HFlowContainer   # Sort and Sell junk
var _sig := ""
var _sort_at := 0   # the sort the pad's X applies next


func _ready() -> void:
	set_meta("pad_context", "pack")   # the button hints say X sorts and Y sells junk (_input)
	var v := Kit.overlay(self, "Pack" if bag == "" else GameItems.item_name(bag))
	v.add_theme_constant_override("separation", 6)
	_head = Kit.label("", 14)
	v.add_child(_head)
	_slow = Kit.label("", 14, Kit.bad())   # (a line of its own, so the pane's skin colours it once and it stays readable on parchment)
	_slow.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_slow.visible = false
	v.add_child(_slow)
	_grid = GridContainer.new()
	_grid.columns = COLUMNS
	_grid.add_theme_constant_override("h_separation", 4)
	_grid.add_theme_constant_override("v_separation", 4)
	v.add_child(_grid)
	_tools = HFlowContainer.new()
	_tools.add_theme_constant_override("h_separation", 6)
	_tools.add_theme_constant_override("v_separation", 4)
	v.add_child(_tools)
	_actions = HBoxContainer.new()
	_actions.add_theme_constant_override("separation", 8)
	v.add_child(_actions)
	_line = Kit.label("", 13, Kit.dim())
	_line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(_line)
	_build()


## The pad: X sorts (each press the next way), Y sells the junk, while the focus is in this pane (the world waits meanwhile, see
## SandboxScreen._pad_in_panel).
func _input(ev: InputEvent) -> void:
	if not (ev is InputEventJoypadButton and ev.is_pressed()) or is_queued_for_deletion():
		return
	var owner := get_viewport().gui_get_focus_owner()
	if owner == null or not is_ancestor_of(owner):
		return
	match (ev as InputEventJoypadButton).button_index:
		JOY_BUTTON_X:
			var modes := GameInventory.sorts()
			_say(GameInventory.sort(dynasty, str(modes[_sort_at % modes.size()]["id"]), bag))
			_sort_at += 1
			get_viewport().set_input_as_handled()
		JOY_BUTTON_Y:
			if bag == "":
				_say(GameInventory.sell_junk(dynasty))
				get_viewport().set_input_as_handled()


func _items() -> Array:
	GameBags.normalize(dynasty.heir)
	return dynasty.heir.inventory.duplicate() if bag == "" else GameBags.contents(dynasty.heir, bag)


func signature() -> String:
	var h := dynasty.heir
	return "%s|%s|%s|%s|%s|%d|%s|%d" % [str(h.gems), str(h.gear_wear), str(h.inventory), str(h.bags), _picked, int(GameCarry.carried(h) * 10.0), str(h.equipment), h.gold if bag == "" else 0]


func refresh() -> void:
	if bag != "" and GameBags.where(dynasty.heir, bag) == null:
		queue_free()   # the bag is gone (left behind, sold): so is its pane
		return
	if signature() != _sig:
		_build()


func _build() -> void:
	_sig = signature()
	var h := dynasty.heir
	Kit.clear(_grid)
	Kit.clear(_actions)
	Kit.clear(_tools)
	var items := _items()
	if _picked != "" and _picked not in items:
		_picked = ""
	var total := MIN_SLOTS if bag == "" else GameBags.slots(bag)
	_head.text = GameCarry.summary(h) if bag == "" else "%d of %d things    %s" % [items.size(), total, GameCarry.summary(h)]
	_slow.text = GameCarry.pace_note(h)   # a heavy pack says what it does to the walk, here where things are put down
	_slow.visible = _slow.text != ""
	_head.visible = bag != "" or not _slow.visible   # (it says the load too)
	var squares := maxi(total, items.size())
	if bag == "":
		squares = int(ceil(float(squares) / float(COLUMNS))) * COLUMNS
	for i in squares:
		var sq := ItemSlot.new()
		var id := str(items[i]) if i < items.size() else ""
		sq.tag = "bag" if (id != "" and GameBags.is_bag(id)) else "pack"
		sq.dynasty = dynasty   # its tooltip says how it stands against what is worn
		sq.container = bag
		sq.index = i if i < items.size() else -1
		sq.setup(id, 48.0)
		if id != "":
			sq.pressed.connect(func(): _pick(id))
			sq.on_double = func(): _open(id)
			if id == _picked:
				sq.modulate = Color(1.0, 0.95, 0.6)
		if id != "" and GameBags.is_bag(id):   # an item dropped on a bag goes into it
			sq.can_drop = func(data: Dictionary): return str(data["item"]) != id and str(data["from"]) in ["pack", "bag"]
			sq.on_drop = func(data: Dictionary): _say(GameBags.put(dynasty.heir, str(data["item"]), id)["text"])
		else:   # one dropped on any other square, from this same pane, takes that square's place (an empty one: the end)
			var at := i
			sq.can_drop = func(data: Dictionary): return _can_reorder(data, at)
			sq.on_drop = func(data: Dictionary): _say("" if GameInventory.move(dynasty, int(data["index"]), at, bag) else GameInventory.text("no_move"))
		_grid.add_child(sq)
	if items.size() > 1:
		_tools.add_child(Kit.label("Sort", 13, Kit.dim()))
		for srt in GameInventory.sorts():
			var mode := str(srt["id"])
			var sb := Kit.button(str(srt["label"]), func(): _say(GameInventory.sort(dynasty, mode, bag)), Vector2(64, 32))
			sb.tooltip_text = str(srt["note"])
			_tools.add_child(sb)
	if bag == "":
		var why := GameInventory.why_not_sell(dynasty)
		var hint := GameInventory.junk_hint(dynasty)
		var jb := Kit.button("Sell junk", func(): _say(GameInventory.sell_junk(dynasty)), Vector2(96, 32))
		jb.disabled = hint == "" or why != ""
		jb.tooltip_text = why if why != "" else (hint if hint != "" else GameInventory.text("junk_none"))
		_tools.add_child(jb)
		if hint != "" and why == "":
			_tools.add_child(Kit.label(hint, 13, Kit.dim()))
	if _picked != "":
		var cond := GameWear.short(dynasty, _picked)   # the chosen piece's condition, for a pad or a finger that has no tooltip
		_actions.add_child(Kit.label(GameItems.item_name(_picked) + ("" if cond == "" else " (%s)" % cond), 13, Kit.bad() if GameWear.is_bad(h, _picked) else Kit.ACCENT))
		if _picked == GameSmoke.item_id():
			_actions.add_child(Kit.button("Use", func(): _say(_light()), Vector2(70, 32)))
		if _picked == GameCamp.item_id():
			_actions.add_child(Kit.button("Use", func(): _say(_pitch()), Vector2(70, 32)))
		if _picked == str(GameFishing.setting("rod")):
			_actions.add_child(Kit.button("Use", func(): _say(_fish()), Vector2(70, 32)))
		if GameSight.is_chart(_picked):
			_actions.add_child(Kit.button("Use", func(): _say(_chart()), Vector2(70, 32)))
		if GameItems.slot_of(_picked) in GameItems.SLOTS:
			_actions.add_child(Kit.button("Wear", func(): _say(GameItems.equip(dynasty, _picked)), Vector2(70, 32)))
		if bag != "":
			_actions.add_child(Kit.button("Take out", func(): _say(GameBags.take(dynasty.heir, _picked)["text"]), Vector2(90, 32)))
		_actions.add_child(Kit.button("Drop", func(): _say(GameCarry.drop(dynasty, _picked)), Vector2(70, 32)))


## A drag from a square of this same pane (the pack, or this bag) onto another square of it.
func _can_reorder(data: Dictionary, at: int) -> bool:
	return data.has("index") and int(data["index"]) >= 0 and str(data.get("container", "?")) == bag and int(data["index"]) != at


func _pick(id: String) -> void:
	_picked = "" if _picked == id else id
	_build()


## A double click: gear is worn, a bag is opened.
func _open(id: String) -> void:
	if GameBags.is_bag(id):
		if on_open_bag.is_valid():
			on_open_bag.call(id)
	elif id == GameSmoke.item_id():
		_say(_light())
	elif id == GameCamp.item_id():
		_say(_pitch())
	elif id == str(GameFishing.setting("rod")):
		_say(_fish())
	elif GameSight.is_chart(id):
		_say(_chart())
	elif GameItems.slot_of(id) in GameItems.SLOTS:
		_say(GameItems.equip(dynasty, id))


## A smoke pot is broken in the open world (the screen's `on_smoke` says what came of it); nowhere else has smoke.
func _light() -> String:
	return str(on_smoke.call()) if on_smoke.is_valid() else GameSmoke.text("indoors")


## A tent is pitched in the open world (the screen's `on_camp` says what came of it); nowhere else has a camp.
func _pitch() -> String:
	return str(on_camp.call()) if on_camp.is_valid() else GameCamp.text("indoors")
## A fishing rod is used at the water's edge in the open world (the screen's `on_fish` opens the panel there); nowhere else has water to fish.
func _fish() -> String:
	return str(on_fish.call()) if on_fish.is_valid() else GameFishing.text("indoors")


## A surveyor's chart is read in the open world (the screen's `on_chart` says what came of it); nowhere else.
func _chart() -> String:
	return str(on_chart.call()) if on_chart.is_valid() else GameSight.text("indoors")


func _say(text: String) -> void:
	_line.text = text
	if on_change.is_valid():
		on_change.call()
	_build()


# the pane itself takes what is dropped on it: worn gear is taken off, and a thing from a bag comes out into the pack
func _can_drop_data(_at: Vector2, data: Variant) -> bool:
	if typeof(data) != TYPE_DICTIONARY or not data.has("item"):
		return false
	var item := str(data["item"])
	if bag != "":   # a bag's pane takes anything the heir carries (not worn: take it off first), by putting it in the bag
		return str(data["from"]) not in GameItems.SLOTS and GameBags.where(dynasty.heir, item) != null and GameBags.where(dynasty.heir, item) != bag
	if str(data["from"]) in GameItems.SLOTS:
		return true
	var at: Variant = GameBags.where(dynasty.heir, item)
	return at != null and str(at) != ""


func _drop_data(_at: Vector2, data: Variant) -> void:
	var from := str(data["from"])
	if bag != "":
		_say(GameBags.put(dynasty.heir, str(data["item"]), bag)["text"])
	elif from in GameItems.SLOTS:
		_say(GameItems.unequip(dynasty, from))
	else:
		_say(GameBags.take(dynasty.heir, str(data["item"]))["text"])
