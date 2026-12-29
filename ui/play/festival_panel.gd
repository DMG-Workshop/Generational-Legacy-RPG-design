## A festival over the map (GameFestival): what there is to do at it, and a turn at each: the tell of a round and its moves, the dish for the judges, the tale
## for the bench, the stall's wares, a walk round with the family. The panel only draws; the rules are GameFestival's. The world waits while it is open.
extends Control

const Kit := preload("res://ui/play/ui_kit.gd")

var dynasty: GameDynasty
var place := ""                         # the town that keeps it
var act := ""                           # which of its acts, "" for the whole festival
var on_change: Callable = Callable()    # called when something was done
var told: Array = []                    # what the last thing done came to (the feast, when the fire was used)
var _body: VBoxContainer


func _ready() -> void:
	var v := Kit.overlay(self, str(GameFestival.page(dynasty, place)["title"]))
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
	var p := GameFestival.page(dynasty, place, act)
	if act != "":
		_line(str(p["title"]), 19, Kit.ACCENT, "Title")
	for t in told:
		_line(str(t), 15, Kit.good(), "Told")
	for l in p["lead"]:
		_line(str(l), 16, Kit.TEXT, "Lead")
	for o in p["options"]:
		var id := str(o["id"])
		var b := Kit.button(str(o["label"]), func(): _choose(id), Vector2(0, 44))
		b.name = "Do_" + id.replace(":", "_")
		b.disabled = str(o["why"]) != ""
		_body.add_child(b)
		var note := " ".join([str(o["note"]), str(o["why"])].filter(func(s): return s != ""))
		if note != "":
			_line(note, 13, Kit.dim())
	if act != "":
		var back := Kit.button(GameFestival.text("back"), func(): _go(""), Vector2(0, 44))
		back.name = "Back"
		_body.add_child(back)
	var leave := Kit.button(GameFestival.text("leave"), func(): queue_free(), Vector2(0, 44))
	leave.name = "Leave"
	_body.add_child(leave)


func _line(words: String, size: int, color: Color, nm: String = "") -> void:
	var l := Kit.label(words, size, color)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if nm != "":
		l.name = nm
	_body.add_child(l)


## Another page of the same festival.
func _go(to: String) -> void:
	act = to
	told = []
	_build()


func _choose(id: String) -> void:
	if act == "" and id.begins_with("go:"):
		_go(id.trim_prefix("go:"))
		return
	var r := GameFestival.act(dynasty, place, GameFestival.FAMILY if act == "" else act, "" if act == "" else id)
	told = r["lines"]
	_build()
	if bool(r["ok"]) and on_change.is_valid():
		on_change.call()
