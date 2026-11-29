## The moment after a wedding: first how the wedding is kept, then one short choice for each child born, each showing the traits
## the child inherits and from whom. It draws GameFamilyScenes and calls its two actions; the family was already made by
## GameDynasty.found_family and the player may skip any step, so nothing here is required.
extends Control

const Kit := preload("res://ui/play/ui_kit.gd")
const WIDE := 760.0

var dynasty: GameDynasty
var on_change: Callable
var _step := -1   # -1 the wedding, then the index of the child
var _lines: Array = []   # what the last choice said
var _body: VBoxContainer
var _title: Label


func _ready() -> void:
	var v := Kit.overlay(self, GameHall.text("wedding_title", {"heir": dynasty.heir.name, "spouse": dynasty.heir.spouse.name}))
	set_meta("modal", true)
	var center := CenterContainer.new()
	center.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(center)
	_body = VBoxContainer.new()
	_body.custom_minimum_size = Vector2(minf(WIDE, Kit.overlay_room(self) - 16.0), 0)
	_body.add_theme_constant_override("separation", 10)
	center.add_child(_body)
	_build()


func _build() -> void:
	Kit.clear(_body)
	if dynasty.heir.spouse == null:
		queue_free()
		return
	for l in _lines:
		_body.add_child(_wrapped(Kit.label(str(l), 15, Kit.good())))
	if _step < 0:
		_wedding()
	elif _step < dynasty.heir.children.size():
		_child(dynasty.heir.children[_step])
	else:
		queue_free()


func _wedding() -> void:
	var n := dynasty.heir.children.size()
	var kids := GameHall.text("kids_none") if n == 0 else (GameHall.text("kids_one") if n == 1 else GameHall.text("kids_n", {"n": n}))
	_body.add_child(_wrapped(Kit.label(GameHall.text("wedding_intro", {"heir": dynasty.heir.name, "spouse": dynasty.heir.spouse.name, "kids": kids}), 16)))
	for o in GameFamilyScenes.wedding_options(dynasty):
		var id := str(o["id"])
		var label := str(o["label"]) + ("  (%s gold)" % GameText.num(int(o["cost"])) if int(o["cost"]) > 0 else "")
		var b := Kit.button("%s\n%s" % [label, o["blurb"]], func(): _keep_wedding(id), Vector2(0, 64))
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		b.disabled = str(o["why_not"]) != ""
		if b.disabled:
			b.tooltip_text = str(o["why_not"])
		_body.add_child(b)


func _keep_wedding(id: String) -> void:
	_lines = GameFamilyScenes.keep_wedding(dynasty, id)["lines"]
	_next()


func _child(c: GameHeir) -> void:
	_body.add_child(Kit.label(GameHall.text("child_title", {"name": c.full_name()}), 20, Kit.ACCENT))
	_body.add_child(_wrapped(Kit.label(GameHall.text("child_intro", {"name": c.name, "race": c.race()["name"], "cls": c.cls()["name"]}), 15, Kit.dim())))
	var rows := GameFamilyScenes.child_traits(dynasty.heir, c)
	if rows.is_empty():
		_body.add_child(Kit.label(GameHall.text("trait_none"), 14, Kit.dim()))
	for r in rows:
		var l := _wrapped(Kit.label(str(r["line"]), 15, Kit.dim() if bool(r["hidden"]) else Kit.trait_color(str(r["id"]))))
		l.tooltip_text = Kit.trait_tooltip(str(r["id"]))
		l.mouse_filter = Control.MOUSE_FILTER_STOP
		_body.add_child(l)
	for o in GameFamilyScenes.child_options(c):
		var id := str(o["id"])
		var b := Kit.button("%s\n%s" % [o["label"], o["blurb"]], func(): _choose(c, id), Vector2(0, 58))
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_body.add_child(b)


func _choose(c: GameHeir, id: String) -> void:
	_lines = GameFamilyScenes.choose_for_child(dynasty, c, id)["lines"]
	_next()


func _next() -> void:
	_step += 1
	if on_change.is_valid():
		on_change.call()   # saves what the choice changed
	_build()


func _wrapped(l: Label) -> Label:
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l
