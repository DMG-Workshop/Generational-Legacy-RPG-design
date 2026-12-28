## A room the family built, in use (GameRooms: a training hall, a library, a kitchen, a shrine, an infirmary, a strongroom or a dining
## hall): what can be done in it, each with what it takes and why not. With no `room` it is the Rooms guide of the build bar: every kind
## of room, what it does and the furniture it needs, a tap on a piece having it ready to place. The panel only draws; the rules are GameRooms'.
## The world waits while it is open.
extends Control

const Kit := preload("res://ui/play/ui_kit.gd")

var dynasty: GameDynasty
var room := ""                          # the kind of room in use, "" for the guide
var on_change: Callable = Callable()    # called when something was done
var on_pick: Callable = Callable()      # called with the piece tapped in the guide
var _body: VBoxContainer
var _told: Array = []                   # what the last thing done came to


func _ready() -> void:
	var title := GameRooms.text("guide_title")
	if room != "":
		for t in GameBuild.data()["room_types"]:
			if str(t["id"]) == room:
				title = str(t["name"])
	var v := Kit.overlay(self, title)
	set_meta("modal", true)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	v.add_child(scroll)
	_body = VBoxContainer.new()
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body.add_theme_constant_override("separation", 8)
	scroll.add_child(_body)
	_build()


func _build() -> void:
	Kit.clear(_body)
	if room == "":
		_guide()
	else:
		_use()


func _line(host: Control, words: String, size: int, color: Color = Kit.TEXT, nm: String = "") -> Label:
	var l := Kit.label(words, size, color)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if nm != "":
		l.name = nm
	host.add_child(l)
	return l


func _use() -> void:
	_line(_body, GameRooms.lead(dynasty, room), 17, Kit.TEXT, "Lead")
	for t in _told:
		_line(_body, str(t), 15, Kit.good(), "Told")
	var rows := GameRooms.options(dynasty, room)
	if rows.is_empty():
		_line(_body, GameRooms.text("all_well"), 15, Kit.dim(), "Empty")
	for o in rows:
		var id := str(o["id"])
		var b := Kit.button(str(o["label"]), func(): _act(id), Vector2(0, 44))
		b.name = "Do_" + id.replace(":", "_")
		b.disabled = str(o["why"]) != ""
		_body.add_child(b)
		var note := str(o["note"])
		if b.disabled:
			note = str(o["why"]) if note == "" else "%s %s" % [note, o["why"]]
		if note != "":
			_line(_body, note, 13, Kit.dim())
	_body.add_child(Kit.button(GameRooms.text("leave"), func(): queue_free(), Vector2(0, 44)))


func _act(id: String) -> void:
	var r := GameRooms.act(dynasty, room, id)
	_told = r["lines"]
	if dynasty.state != "life":   # (the years were the heir's last: the screen says what comes next)
		queue_free()
	else:
		_build()
	if bool(r["ok"]) and on_change.is_valid():
		on_change.call()


func _guide() -> void:
	_line(_body, GameRooms.text("guide_lead"), 15, Kit.dim())
	for r in GameRooms.guide(dynasty):
		var p := Kit.panel(Kit.PANEL)
		p.name = "Room_" + str(r["id"])
		p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_body.add_child(p)
		var col := VBoxContainer.new()
		col.add_theme_constant_override("separation", 4)
		p.add_child(col)
		var head := "%s: %s." % [r["name"], r["size"]]
		if int(r["built"]) > 0:
			head += " " + GameRooms.text("guide_built", {"n": int(r["built"])})
		_line(col, head, 16, Kit.good() if int(r["built"]) > 0 else Kit.TEXT)
		_line(col, str(r["about"]), 14)
		var row := HFlowContainer.new()
		row.add_theme_constant_override("h_separation", 8)
		row.add_theme_constant_override("v_separation", 6)
		col.add_child(row)
		for n in r["needs"]:
			var piece := str(n["piece"])
			var b := Kit.button(str(n["label"]), func(): _pick(piece), Vector2(0, 40))
			b.name = "Pick_" + piece
			row.add_child(b)


func _pick(piece: String) -> void:
	queue_free()
	if on_pick.is_valid():
		on_pick.call(piece)
