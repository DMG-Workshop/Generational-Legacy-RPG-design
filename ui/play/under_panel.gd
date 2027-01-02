## Somebody of the underworld to speak with (GameUnderFolk), over the map: what they say, and what the heir can do with them (rest, trade with
## the hold, take an errand or hand it in), each with what it comes to and why not. The panel only draws; the rules are GameUnderFolk's. The
## world waits while it is open.
extends Control

const Kit := preload("res://ui/play/ui_kit.gd")
const SpriteArt := preload("res://ui/play/sprite_art.gd")

var dynasty: GameDynasty
var folk := ""                          # who it is (data/world/underworld.json `folk`)
var on_change: Callable = Callable()    # called when something was done
var on_ride: Callable = Callable()      # called with whom the haul road leads to, once it is paid
var _body: VBoxContainer
var _told: Array = []                   # what the last thing done came to


func _ready() -> void:
	var v := Kit.overlay(self, GameUnderworld.text("folk_title", {"name": str(GameUnderFolk.def(folk)["name"])}))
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
	var who := GameUnderFolk.def(folk)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 12)
	var face := TextureRect.new()
	face.texture = UnderArt.figure(str(who["look"])) if who.has("look") else SpriteArt.hero(str(who["race"]), str(who["class"]), Color.html(str(who["color"])))
	face.custom_minimum_size = Vector2(56, 72)
	face.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	face.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	face.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	top.add_child(face)
	_line("\"%s\"" % GameUnderFolk.line(dynasty, folk), 17, Kit.TEXT, "Lead", top)
	_body.add_child(top)
	var standing := GameUnderFolk.standing_line(dynasty, folk)
	if standing != "":
		_line(standing, 14, Kit.dim(), "Standing")
	for t in _told:
		_line(str(t), 15, Kit.good(), "Told")
	for id in GameUnderTales.taken(dynasty):   # the errands under way that have to do with them, each with the step it is at
		if id in who.get("errands", []) or GameUnderTales.who_now(dynasty, str(id)) == folk:
			_line(GameUnderTales.line(dynasty, str(id)), 14, Kit.TEXT, "Errand_" + str(id))
	for o in GameUnderFolk.options(dynasty, folk):
		var id := str(o["id"])
		var b := Kit.button(str(o["label"]), func(): _act(id), Vector2(0, 44))
		b.name = "Do_" + id.replace(":", "_")
		b.disabled = str(o["why"]) != ""
		_body.add_child(b)
		_line(str(o["note"]) if not b.disabled else "%s %s" % [o["note"], o["why"]], 13, Kit.dim())
	_body.add_child(Kit.button(GameUnderworld.text("leave"), func(): queue_free(), Vector2(0, 44)))


func _line(words: String, size: int, color: Color, nm: String = "", to: Control = null) -> void:
	var l := Kit.label(words, size, color)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if nm != "":
		l.name = nm
	(to if to != null else _body).add_child(l)


func _act(id: String) -> void:
	var r := GameUnderworld.command(dynasty, {"do": "folk", "who": folk, "id": id})
	_told = r["lines"]
	if dynasty.state != "life":   # (the days were the heir's last: the screen says what comes next)
		queue_free()
	else:
		_build()
	if bool(r["ok"]) and on_change.is_valid():
		on_change.call()
	if bool(r["ok"]) and r.has("go") and on_ride.is_valid():   # (away on the haul road)
		queue_free()
		on_ride.call(str(r["go"]))
