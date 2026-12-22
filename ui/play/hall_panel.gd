## The family hall: a portrait of every heir the house keeps, the heirlooms on the wall, the grudges of heirs passed over (with a
## button to make peace) and a timeline that scrolls. It draws what GameHall reads and calls GameGrudges.make_peace; it computes nothing.
extends Control

const Kit := preload("res://ui/play/ui_kit.gd")
const SpriteArt := preload("res://ui/play/sprite_art.gd")
const PhotoPanel := preload("res://ui/play/photo_panel.gd")

var dynasty: GameDynasty
var on_change: Callable
var _body: VBoxContainer


func _ready() -> void:
	var v := Kit.overlay(self, GameHall.text("hall_title", {"house": dynasty.dynasty_name}))
	set_meta("modal", true)
	var scroll := ScrollContainer.new()
	scroll.name = "HallScroll"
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
	_heading(GameHall.text("hall_portraits"))
	var shown := GameHall.portraits(dynasty)
	if int(shown["folded"]) > 0:
		_body.add_child(_wrapped(Kit.label(GameHall.text("hall_folded", {"n": GameText.num(int(shown["folded"]))}), 14, Kit.dim())))
	var strip := ScrollContainer.new()
	strip.name = "Portraits"
	strip.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	strip.custom_minimum_size.y = 240
	_body.add_child(strip)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	strip.add_child(row)
	for p in shown["heirs"]:
		row.add_child(_portrait(p))
	_heading(GameHall.text("hall_wall"))
	var wall := GameHall.wall(dynasty)
	if wall.is_empty():
		_body.add_child(_wrapped(Kit.label(GameHall.text("hall_wall_empty"), 14, Kit.dim())))
	var flow := HFlowContainer.new()
	flow.name = "Wall"
	flow.add_theme_constant_override("h_separation", 10)
	flow.add_theme_constant_override("v_separation", 10)
	_body.add_child(flow)
	for h in wall:
		flow.add_child(_frame(h))
	_heading(GameHall.text("hall_rivals"))
	var rivals := GameGrudges.active(dynasty)
	if rivals.is_empty():
		_body.add_child(_wrapped(Kit.label(GameHall.text("hall_rivals_empty"), 14, Kit.dim())))
	for r in rivals:
		_body.add_child(_rival(r))
	_heading(GameHall.text("hall_timeline"))
	var gen := -1
	for line in GameHall.timeline(dynasty):
		if int(line["gen"]) != gen:
			gen = int(line["gen"])
			_body.add_child(Kit.label("Generation %s" % GameText.num(gen), 15, Kit.ACCENT))
		_body.add_child(_wrapped(Kit.label("   -  " + str(line["text"]), 14, Kit.dim() if str(line["kind"]) in ["married", "children"] else Kit.TEXT)))
	if dynasty.state == "life":   # photo mode (GameLegacyPlay, roadmap 128)
		var photo := Kit.button(GameLegacyPlay.text("photo_button"), func():
			var pp: Control = PhotoPanel.new()
			pp.dynasty = dynasty
			add_child(pp), Vector2(0, 44))
		photo.name = "Photo"
		_body.add_child(photo)
	_body.add_child(Kit.button("Close", func(): queue_free(), Vector2(0, 48)))


func _heading(t: String) -> void:
	_body.add_child(Kit.label(t, 18, Kit.ACCENT))


func _portrait(p: Dictionary) -> Control:
	var panel := Kit.panel(Kit.PANEL)
	panel.custom_minimum_size = Vector2(120, 0)
	var box := panel.get_theme_stylebox("panel")
	if box is StyleBoxFlat:   # the frame tells how the heir ended (GameBloodline.portrait_extras)
		var framed := (box as StyleBoxFlat).duplicate() as StyleBoxFlat
		framed.border_color = Color.html(str(p.get("frame_color", "#6b5b4a")))
		framed.set_border_width_all(3)
		panel.add_theme_stylebox_override("panel", framed)
	panel.name = "Portrait_%d" % int(p["gen"])
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 2)
	panel.add_child(v)
	var tex: Texture2D = SpriteArt.hero(str(p["race_id"]), str(p["class_id"]), Color.html(str(p["color"])))
	var pic := TextureRect.new()
	pic.texture = tex
	pic.custom_minimum_size = Vector2(80, 96)
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	pic.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	pic.modulate = Color(1, 1, 1, 1.0) if bool(p["living"]) else Color(0.7, 0.7, 0.75, 1.0)
	v.add_child(pic)
	var name := _wrapped(Kit.label(str(p["name"]).split(" ")[0], 15, Kit.ACCENT if bool(p["living"]) else Kit.TEXT))
	name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(name)
	var sub := _wrapped(Kit.label("Gen %s, level %s" % [GameText.num(int(p["gen"])), GameText.num(int(p["level"]))], 12, Kit.dim()))
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(sub)
	for k in ["epitaph", "trophy"]:
		if str(p.get(k, "")) != "":
			var l := _wrapped(Kit.label(str(p[k]), 12, Kit.dim()))
			l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			v.add_child(l)
	for line in p.get("carried", []):   # what the dead heir had on them (GameHall.carried_lines)
		var c := _wrapped(Kit.label(str(line), 11, Kit.dim()))
		c.name = "Carried"
		c.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(c)
	return panel


func _frame(h: Dictionary) -> Control:
	var panel := Kit.panel(Kit.PANEL)
	panel.custom_minimum_size = Vector2(220, 0)
	var v := VBoxContainer.new()
	panel.add_child(v)
	v.add_child(_wrapped(Kit.label(str(h["line"]), 14, Kit.ACCENT)))
	if str(h["effect"]) != "":
		v.add_child(_wrapped(Kit.label(str(h["effect"]), 13, Kit.good())))
	if str(h["worked"]) != "":
		v.add_child(_wrapped(Kit.label(str(h["worked"]), 13, Kit.dim())))
	return panel


func _rival(r: Dictionary) -> Control:
	var i := dynasty.rivals.find(r)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	var t := _wrapped(Kit.label("%s  (grudge %d%% a year)" % [r["name"], int(round(float(r["grudge"]) * 100.0))], 15))
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(t)
	var cost := GameGrudges.peace_cost(dynasty)
	var b := Kit.button("Make peace (%s gold)" % GameText.num(cost), func(): _peace(i), Vector2(220, 40))
	b.disabled = GameGrudges.peace_error(dynasty, i) != ""
	if b.disabled:
		b.tooltip_text = GameGrudges.peace_error(dynasty, i)
	row.add_child(b)
	return row


func _peace(i: int) -> void:
	if not GameGrudges.make_peace(dynasty, i)["ok"]:
		return
	if on_change.is_valid():
		on_change.call()
	_build()


func _wrapped(l: Label) -> Label:
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l
