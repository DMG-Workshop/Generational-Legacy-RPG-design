## The family's boat panel (see GameBoat), opened by Use at the water's edge or aboard: the world waits while it is open. It says whether the heir
## is aboard, offers Board the boat (from a bank) or Step ashore (from the water), Fish from here, and lists the straits the heir could sail across
## from where they stand, each with the way, the tiles and the time and a Sail key; what cannot be done says why as text. Nothing here computes a
## result: GameBoat has the rules, GameSandbox.board_boat / disembark_boat / sail_boat make them. Its words are in data/world/boats.json.
extends Control

const Kit := preload("res://ui/play/ui_kit.gd")
const PanelSkin := preload("res://ui/play/panel_skin.gd")
const WIDE := 640.0

var dynasty: GameDynasty
var sandbox: GameSandbox = null    # where the heir stands; the boat's moves are the sandbox's
var on_change: Callable            # called after the heir has moved (boarded, stepped ashore, landed), for the screen to look again
var on_fish: Callable              # called to open the fishing panel (the screen's), when the heir can fish from here
var _body: VBoxContainer
var _line := ""                    # what the last action told
var _column := WIDE
var _voyages: Array = []


func _ready() -> void:
	var v := Kit.overlay(self, GameBoat.text("panel_title", {"ship": GameBoat.ship_name(dynasty)}))
	set_meta("modal", true)
	_column = minf(WIDE, Kit.overlay_room(self) - 16.0)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(scroll)
	_body = VBoxContainer.new()
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body.custom_minimum_size = Vector2(_column, 0)
	_body.add_theme_constant_override("separation", 10)
	scroll.add_child(_body)
	_voyages = GameBoat.voyages(sandbox) if sandbox != null else []   # (looked for once, as the panel opens: the world waits)
	_build()


func _wrapped(text: String, size: int, color: Color) -> Label:
	var l := PanelSkin.label(self, text, size, color)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return l


func _build() -> void:
	Kit.clear(_body)
	var aboard := GameBoat.aboard(dynasty)
	var vals := {"heir": dynasty.heir.name, "ship": GameBoat.ship_name(dynasty), "hull": GameBoat.hull_name(GameBoat.kind_of(dynasty))}
	var head := _wrapped(GameBoat.text("panel_aboard" if aboard else "panel_ashore", vals), 16, Kit.good() if aboard else Kit.TEXT)
	head.name = "State"
	_body.add_child(head)
	if _line != "":
		var said := _wrapped(_line, 15, Kit.ACCENT)
		said.name = "Said"
		_body.add_child(said)
	if sandbox != null:
		if aboard:
			var why := GameBoat.disembark_refusal(sandbox)
			var b := PanelSkin.button(self, GameBoat.text("btn_disembark"), func(): _move(sandbox.disembark_boat()), Vector2(_column, 48))
			b.name = "Disembark"
			b.disabled = why != ""
			_body.add_child(b)
			if why != "":
				_reason(why)
		else:
			var why2 := GameBoat.board_refusal(sandbox)
			var b2 := PanelSkin.button(self, GameBoat.text("btn_board"), func(): _move(sandbox.board_boat()), Vector2(_column, 48))
			b2.name = "Board"
			b2.disabled = why2 != ""
			_body.add_child(b2)
			if why2 != "":
				_reason(why2)
		if on_fish.is_valid() and bool(sandbox.fish().get("ok", false)):
			var fb := PanelSkin.button(self, GameBoat.text("btn_fish"), func(): _fish(), Vector2(_column, 48))
			fb.name = "Fish"
			_body.add_child(fb)
		_body.add_child(_wrapped(GameBoat.text("panel_voyages"), 16, Kit.ACCENT))
		if _voyages.is_empty():
			var none := _wrapped(GameBoat.text("panel_none", {"reach": int(GameBoat.setting("reach"))}), 14, Kit.dim())
			none.name = "NoStrait"
			_body.add_child(none)
		for r in _voyages:
			_body.add_child(_voyage(r))
	var close := PanelSkin.button(self, GameBoat.text("btn_close"), func(): queue_free(), Vector2(_column, 48))
	close.name = "Close"
	_body.add_child(close)


func _reason(why: String) -> void:
	var w := _wrapped(why, 14, Kit.dim())   # (the reason is text, not a tooltip: a touch player sees it)
	w.name = "Reason"
	_body.add_child(w)


## One strait to sail across: the way, the tiles and the time, a Sail key and, when shut, the reason under it.
func _voyage(r: Dictionary) -> Control:
	var box := VBoxContainer.new()
	box.name = "Voyage"
	box.add_theme_constant_override("separation", 4)
	var id := str(r["id"])
	box.add_child(_wrapped(GameBoat.text("panel_row", {"dir": r["dir"], "tiles": GameText.num(int(r["tiles"])), "time": GameTravelTime.words(float(r["days"]))}), 15, Kit.TEXT))
	var why := GameBoat.sail_refusal(sandbox, r)
	var b := PanelSkin.button(self, GameBoat.text("btn_sail"), func(): _sail(r), Vector2(_column, 48))
	b.name = "Sail_" + id
	b.disabled = why != ""
	box.add_child(b)
	if why != "":
		var w := _wrapped(why, 14, Kit.dim())
		w.name = "Reason"
		box.add_child(w)
	var slot := PanelSkin.row(self)
	slot.add_child(box)
	return slot


func _move(r: Dictionary) -> void:
	_line = str(r["text"])
	dynasty._say(_line)
	if bool(r["ok"]):
		if on_change.is_valid():
			on_change.call()
		queue_free()
		return
	_build()


func _sail(r: Dictionary) -> void:
	_move(sandbox.sail_boat(r))


func _fish() -> void:
	queue_free()
	if on_fish.is_valid():
		on_fish.call()
