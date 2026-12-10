## The Advisors panel (roadmap item 130): the four advisors of the council, each with a portrait (a figure of their race and calling), their
## title and name, their domain as a hint, and their best advice now (GameCouncil.advice). A stepped-down heir who sits on the council is
## named as such. Below: whether the council speaks up on the life screen, and hearing dismissed advice again (both in settings.cfg only).
## It draws and stores settings; it computes nothing.
extends Control

const Kit := preload("res://ui/play/ui_kit.gd")
const SpriteArt := preload("res://ui/play/sprite_art.gd")
const UiSettings := preload("res://ui/play/ui_settings.gd")

var dynasty: GameDynasty
var on_change: Callable
var _body: VBoxContainer


func _ready() -> void:
	var v := Kit.overlay(self, GameCouncil.text("panel_title", {"house": dynasty.dynasty_name}))
	set_meta("modal", true)
	var scroll := ScrollContainer.new()
	scroll.name = "CouncilScroll"
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(scroll)
	_body = VBoxContainer.new()
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body.add_theme_constant_override("separation", 10)
	scroll.add_child(_body)
	_build()


func _build() -> void:
	Kit.clear(_body)
	for a in GameCouncil.advisors():
		_body.add_child(_seat(GameCouncil.advice(dynasty, str(a["id"]))))
	var row := HFlowContainer.new()
	row.name = "CouncilSettings"
	row.add_theme_constant_override("h_separation", 8)
	row.add_theme_constant_override("v_separation", 8)
	_body.add_child(row)
	var on := UiSettings.council_on()
	var toggle := Kit.button(GameCouncil.text("on" if on else "off"), func():
		UiSettings.set_council(not UiSettings.council_on())
		_changed(), Vector2(0, 44))
	toggle.name = "CouncilToggle"
	row.add_child(toggle)
	var reset := Kit.button(GameCouncil.text("reset"), func():
		UiSettings.council_reset()
		_changed(), Vector2(0, 44))
	reset.name = "CouncilReset"
	reset.disabled = UiSettings.council_seen().is_empty()
	row.add_child(reset)
	var lessons := Kit.button(GameLessons.text("button"), func():
		var lp: Control = load("res://ui/play/lesson_panel.gd").new()
		add_child(lp), Vector2(0, 44))
	lessons.name = "Lessons"
	lessons.tooltip_text = GameLessons.text("button_tip")
	row.add_child(lessons)
	_body.add_child(Kit.button("Close", func(): queue_free(), Vector2(0, 48)))


func _seat(v: Dictionary) -> Control:
	var p := Kit.panel(Kit.PANEL)
	p.name = "Seat_" + str(v["advisor"])
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	p.add_child(row)
	var pic := TextureRect.new()
	pic.texture = SpriteArt.hero(str(v["race"]), str(v["class"]), Color.html(str(v["color"])))
	pic.custom_minimum_size = Vector2(64, 76)
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	pic.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	pic.tooltip_text = GameCouncil.text("domain", {"domain": v["domain"]})
	pic.mouse_filter = Control.MOUSE_FILTER_STOP
	row.add_child(pic)
	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(col)
	var head := Kit.label("%s, %s" % [v["name"], v["title"]], 17, Color.html(str(v["color"])).lightened(0.35))
	head.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	head.tooltip_text = str(v["domain"])
	head.mouse_filter = Control.MOUSE_FILTER_STOP
	col.add_child(head)
	if bool(v["seated"]):
		col.add_child(_wrapped(Kit.label(GameCouncil.text("seated", {"name": v["name"], "title": v["title"]}), 13, Kit.dim())))
	col.add_child(_wrapped(Kit.label("\"%s\"" % v["text"], 15, Kit.TEXT if str(v["id"]) != "" else Kit.dim())))
	return p


func _changed() -> void:
	if on_change.is_valid():
		on_change.call()
	if is_inside_tree() and not is_queued_for_deletion():
		_build()


func _wrapped(l: Label) -> Label:
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l
