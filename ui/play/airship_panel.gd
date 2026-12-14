## A town's mooring mast's panel (see GameAirship), opened by Use at the mast in the open world: the world waits while it is open. It says
## whether the family's airship rides here, lists the other towns with the time a flight takes and the upkeep, each with a Fly key, and when
## a flight cannot be made says why as text under the key (no ship, the ship moored elsewhere and where, not enough gold). Nothing here
## computes a result: GameAirship has the rules, GameSandbox.fly_airship makes the flight. Its words are in data/world/airships.json.
extends Control

const Kit := preload("res://ui/play/ui_kit.gd")
const PanelSkin := preload("res://ui/play/panel_skin.gd")
const WIDE := 640.0

var dynasty: GameDynasty
var sandbox: GameSandbox = null    # where the heir stands; the flight is the sandbox's
var town := ""                     # the town whose mast this is
var on_change: Callable
var _body: VBoxContainer
var _line := ""                    # what the last action told
var _column := WIDE


func _ready() -> void:
	var v := Kit.overlay(self, GameAirship.text("panel_title", {"town": GameTravel.name_of(town)}))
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
	_build()


func _wrapped(text: String, size: int, color: Color) -> Label:
	var l := PanelSkin.label(self, text, size, color)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return l


func _build() -> void:
	Kit.clear(_body)
	var here := GameAirship.moored(dynasty) == town
	var head := GameAirship.text("panel_ship", {"ship": GameAirship.ship_name(dynasty), "hull": GameAirship.hull_name(str(dynasty.airship.get("kind", "")))}) if here else GameAirship.mast_line(dynasty, town)
	var hl := _wrapped(head, 16, Kit.good() if here else Kit.dim())
	hl.name = "State"
	_body.add_child(hl)
	if _line != "":
		var said := _wrapped(_line, 15, Kit.ACCENT)
		said.name = "Said"
		_body.add_child(said)
	if sandbox != null:
		for r in GameAirship.routes(sandbox):
			_body.add_child(_route(r))
		_far_sections()
	var close := PanelSkin.button(self, GameAirship.text("btn_close"), func(): queue_free(), Vector2(_column, 48))
	close.name = "Close"
	_body.add_child(close)


## The words of a route's row, the same for every kind (a home town, a far place, a beacon): the tiles and the gold grouped in
## thousands, the time in days, weeks, months or years (GameTravelTime.words).
static func row_vals(r: Dictionary) -> Dictionary:
	return {"name": r["name"], "tiles": GameText.num(int(r["tiles"])), "dir": r["dir"], "time": GameTravelTime.words(float(r.get("days", 0.0))), "gold": GameText.num(int(r["gold"]))}


## One town to fly to: the time and the upkeep, a Fly key and, when shut, the reason under it.
func _route(r: Dictionary) -> Control:
	var box := VBoxContainer.new()
	box.name = "Route"
	box.add_theme_constant_override("separation", 4)
	var id := str(r["id"])
	var label := str(r["name"])
	if GameAirship.owned(dynasty):
		label = GameAirship.text("panel_row", row_vals(r))
	box.add_child(_wrapped(label, 15, Kit.TEXT))
	var b := PanelSkin.button(self, "%s: %s" % [GameAirship.text("btn_fly"), str(r["name"])], func(): _fly(id), Vector2(_column, 48))
	b.name = "Fly_" + GameFarTravel.node_id(id)
	b.disabled = str(r["why"]) != ""
	box.add_child(b)
	if str(r["why"]) != "":   # the reason is text, not a tooltip: a touch player sees it
		var why := _wrapped(str(r["why"]), 14, Kit.dim())
		why.name = "Reason"
		box.add_child(why)
	var slot := PanelSkin.row(self)
	slot.add_child(box)
	return slot


## The far lands (stage 8): the far places the family knows, to fly to in the ship, and the beacons, to pass through with no ship.
func _far_sections() -> void:
	var rows: Array = []
	if GameAirship.owned(dynasty) and GameAirship.mast(GameAirship.moored(dynasty)) != GameWorldGen.NOWHERE:
		rows = GameFarTravel.far_routes(sandbox)
	if not rows.is_empty():   # (the panel is the home towns' alone until the family knows a far place)
		var title := _wrapped(GameFarTravel.text("fly_far_title"), 16, Kit.ACCENT)
		title.name = "FarTitle"
		_body.add_child(title)
		for r in rows:
			_body.add_child(_far_route(r))
	var beacons := GameFarTravel.beacon_routes(sandbox)
	if not beacons.is_empty():
		var bt := _wrapped(GameFarTravel.text("beacon_title"), 16, Kit.ACCENT)
		bt.name = "BeaconTitle"
		_body.add_child(bt)
		for r in beacons:
			_body.add_child(_beacon_route(r))


## One far place to fly to.
func _far_route(r: Dictionary) -> Control:
	var box := VBoxContainer.new()
	box.name = "FarRoute"
	box.add_theme_constant_override("separation", 4)
	var id := str(r["id"])
	box.add_child(_wrapped(GameFarTravel.text("fly_far_row", row_vals(r)), 15, Kit.TEXT))
	var tile := Vector2i(int(r["x"]), int(r["z"]))
	var why := GameAirship.fly_refusal(sandbox, id) if GameFarTravel.is_berth(id) else GameFarTravel.spot_refusal(sandbox, tile)
	var b := PanelSkin.button(self, "%s: %s" % [GameAirship.text("btn_fly"), str(r["name"])], func(): _fly_far(id, tile), Vector2(_column, 48))
	b.name = "FlyFar_" + GameFarTravel.node_id(id)
	b.disabled = why != ""
	box.add_child(b)
	if why != "":
		var w := _wrapped(why, 14, Kit.dim())
		w.name = "Reason"
		box.add_child(w)
	var slot := PanelSkin.row(self)
	slot.add_child(box)
	return slot


## One beacon to pass to.
func _beacon_route(r: Dictionary) -> Control:
	var box := VBoxContainer.new()
	box.name = "BeaconRoute"
	box.add_theme_constant_override("separation", 4)
	var id := str(r["id"])
	box.add_child(_wrapped(GameFarTravel.text("beacon_row", row_vals(r)), 15, Kit.TEXT))
	var b := PanelSkin.button(self, "%s: %s" % [GameFarTravel.text("btn_beacon"), str(r["name"])], func(): _beacon(id), Vector2(_column, 48))
	b.name = "Beacon_" + GameFarTravel.node_id(id)
	b.disabled = str(r["why"]) != ""
	box.add_child(b)
	if str(r["why"]) != "":
		var w := _wrapped(str(r["why"]), 14, Kit.dim())
		w.name = "Reason"
		box.add_child(w)
	var slot := PanelSkin.row(self)
	slot.add_child(box)
	return slot


func _fly_far(id: String, tile: Vector2i) -> void:
	if sandbox == null:
		return
	_done(sandbox.fly_airship(id) if GameFarTravel.is_berth(id) else sandbox.fly_to_spot(tile))


func _beacon(id: String) -> void:
	if sandbox == null:
		return
	_done(sandbox.beacon_to(id))


func _done(r: Dictionary) -> void:
	_line = str(r["text"])
	dynasty._say(_line)
	if bool(r["ok"]):
		if on_change.is_valid():
			on_change.call()
		queue_free()
		return
	_build()


## Flies: the flight is the sandbox's; the panel closes once the heir is there.
func _fly(id: String) -> void:
	if sandbox == null:
		return
	var r := sandbox.fly_airship(id)
	_line = str(r["text"])
	dynasty._say(_line)
	if bool(r["ok"]):
		if on_change.is_valid():
			on_change.call()
		queue_free()
		return
	_build()
