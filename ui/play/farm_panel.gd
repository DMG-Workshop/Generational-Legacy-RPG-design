## A farm that feeds a town (GameFarmland), over the map: how its harvest stands and what that does to the town's food, and what the heir can
## do there (work the land, buy or sell the farm), each with what it comes to and why not. The panel only draws; the rules are
## GameFarmland's. The world waits while it is open.
extends Control

const Kit := preload("res://ui/play/ui_kit.gd")

var dynasty: GameDynasty
var farm := ""                          # the farm's id
var on_change: Callable = Callable()    # called when something was done
var _body: VBoxContainer
var _told: Array = []                   # what the last thing done came to


func _ready() -> void:
	var f := GameFarmland.get_farm(dynasty, farm)
	var v := Kit.overlay(self, str(f.get("name", "")))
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
	var f := GameFarmland.get_farm(dynasty, farm)
	if f.is_empty():
		_line(GameFarmland.text("gone"), 15, Kit.dim(), "Lead")
	else:
		_line(GameFarmland.lead(dynasty, f), 17, Kit.TEXT, "Lead")
		for t in _told:
			_line(str(t), 15, Kit.good(), "Told")
		for o in GameFarmland.options(dynasty, f):
			var id := str(o["id"])
			var b := Kit.button(str(o["label"]), func(): _act(id), Vector2(0, 44))
			b.name = "Do_" + id
			b.disabled = str(o["why"]) != ""
			_body.add_child(b)
			_line(str(o["note"]) if not b.disabled else "%s %s" % [o["note"], o["why"]], 13, Kit.dim())
	_body.add_child(Kit.button(GameFarmland.text("leave"), func(): queue_free(), Vector2(0, 44)))


func _line(words: String, size: int, color: Color, nm: String = "") -> void:
	var l := Kit.label(words, size, color)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if nm != "":
		l.name = nm
	_body.add_child(l)


func _act(id: String) -> void:
	var r := GameFarmland.act(dynasty, farm, id)
	_told = r["lines"]
	if dynasty.state != "life":   # (the years were the heir's last: the screen says what comes next)
		queue_free()
	else:
		_build()
	if bool(r["ok"]) and on_change.is_valid():
		on_change.call()
