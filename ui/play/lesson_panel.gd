## How to play: the council's lessons (GameLessons). With `lesson_id` set it reads that lesson a page at a time, told by its advisor
## (portrait, name, the page, Back and Next, Done); with none, or after "All lessons", it is the index of every lesson with a Read key,
## whether the advisors offer lessons as the player meets new things, and offering them all again. It draws and keeps settings
## (UiSettings.lessons_*); it computes nothing.
extends Control

const Kit := preload("res://ui/play/ui_kit.gd")
const SpriteArt := preload("res://ui/play/sprite_art.gd")
const UiSettings := preload("res://ui/play/ui_settings.gd")

var lesson_id := ""
var page := 0
var dynasty: GameDynasty   # unused: the panel is the same in every house (kept so the screens' openers can set it)
var on_change: Callable
var _body: VBoxContainer


func _ready() -> void:
	var intro := GameLessons.lesson(lesson_id)
	var v := Kit.overlay(self, GameLessons.text("intro_title" if bool(intro.get("intro", false)) else "index_title"))
	var scroll := ScrollContainer.new()
	scroll.name = "LessonScroll"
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
	if lesson_id != "" and not GameLessons.lesson(lesson_id).is_empty():
		_build_lesson(GameLessons.lesson(lesson_id))
	else:
		_build_index()


func _build_lesson(l: Dictionary) -> void:
	var pages: Array = l["pages"]
	page = clampi(page, 0, pages.size() - 1)
	var a := GameLessons.teller(l)
	var colour := Color.html(str(a.get("color", "#e0b341")))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	_body.add_child(row)
	row.add_child(_portrait(a, 1.4))
	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", 8)
	row.add_child(col)
	var title := _wrap(Kit.label(str(l["title"]), 20, Kit.ACCENT))
	title.name = "LessonTitle"
	col.add_child(title)
	col.add_child(_wrap(Kit.label(GameLessons.text("offer_head", {"name": a.get("name", ""), "title": a.get("title", "")}), 14, colour.lightened(0.4))))
	var text := _wrap(Kit.label(GameText.fill_keys(str(pages[page])), 17, Kit.TEXT))   # {key_<action>}: the key it is on now
	text.name = "PageText"
	text.custom_minimum_size.y = 96
	col.add_child(text)
	var count := Kit.label(GameLessons.text("page", {"n": page + 1, "of": pages.size()}), 14, Kit.dim())
	count.name = "PageCount"
	col.add_child(count)
	var keys := HFlowContainer.new()
	keys.add_theme_constant_override("h_separation", 8)
	keys.add_theme_constant_override("v_separation", 8)
	_body.add_child(keys)
	var back := Kit.button(GameLessons.text("back"), func(): page -= 1; _build(), Vector2(110, 44))
	back.name = "Back"
	back.disabled = page == 0
	keys.add_child(back)
	var last := page == pages.size() - 1
	var next := Kit.button(GameLessons.text("done" if last else "next"), func():
		if last:
			queue_free()
		else:
			page += 1
			_build(), Vector2(110, 44))
	next.name = "Done" if last else "Next"
	keys.add_child(next)
	if not last and bool(l.get("intro", false)):
		var skip := Kit.button(GameLessons.text("skip"), func(): UiSettings.lesson_seen(lesson_id); queue_free(), Vector2(110, 44))
		skip.name = "Skip"
		keys.add_child(skip)
	var all := Kit.button(GameLessons.text("index_title"), func(): lesson_id = ""; page = 0; _build(), Vector2(0, 44))
	all.name = "AllLessons"
	keys.add_child(all)
	next.grab_focus.call_deferred()


func _build_index() -> void:
	_body.add_child(_wrap(Kit.label(GameLessons.text("index_note"), 15, Kit.dim())))
	for l in GameLessons.lessons():
		var p := Kit.panel(Kit.PANEL)
		p.name = "Lesson_" + str(l["id"])
		_body.add_child(p)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		p.add_child(row)
		row.add_child(_portrait(GameLessons.teller(l), 0.6))
		var col := VBoxContainer.new()
		col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(col)
		col.add_child(_wrap(Kit.label(str(l["title"]), 16, Kit.TEXT)))
		col.add_child(_wrap(Kit.label(str(l["ask"]), 13, Kit.dim())))
		var id := str(l["id"])
		var read := Kit.button(GameLessons.text("read"), func(): lesson_id = id; page = 0; UiSettings.lesson_seen(id); _build(), Vector2(90, 40))
		read.name = "Read"
		read.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(read)
	var keys := HFlowContainer.new()
	keys.add_theme_constant_override("h_separation", 8)
	keys.add_theme_constant_override("v_separation", 8)
	_body.add_child(keys)
	var toggle := Kit.button(GameLessons.text("on" if UiSettings.lessons_on() else "off"), func():
		UiSettings.set_lessons(not UiSettings.lessons_on())
		_build(), Vector2(0, 44))
	toggle.name = "LessonsToggle"
	keys.add_child(toggle)
	var reset := Kit.button(GameLessons.text("reset"), func():
		UiSettings.lessons_reset()
		UiSettings.set_lessons(true)
		_build(), Vector2(0, 44))
	reset.name = "LessonsReset"
	keys.add_child(reset)


func _portrait(a: Dictionary, scale_by: float) -> TextureRect:
	var dat: Dictionary = GameLessons.data()["settings"]
	var pic := TextureRect.new()
	pic.name = "Portrait"
	pic.texture = SpriteArt.hero(str(a.get("race", "human")), str(a.get("class", "warrior")), Color.html(str(a.get("color", "#e0b341"))))
	pic.custom_minimum_size = Vector2(float(dat["portrait"][0]), float(dat["portrait"][1])) * scale_by
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	pic.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	pic.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	return pic


func _wrap(l: Label) -> Label:
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l
