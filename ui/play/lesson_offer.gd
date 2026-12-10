## The advisor in the corner (GameLessons): the first time the player meets something a lesson teaches, its advisor's portrait asks
## whether they would like to learn it, with Show me (the lesson, in LessonPanel), Not now (asked again after a restart) and Don't ask
## again (no more offers; the How to play index still has every lesson). `LessonOffer.offer(host, trigger)` is what a screen calls;
## it does nothing when the offers are off, the lesson was read, one is already up, or nothing teaches that trigger. Settings only:
## no rule, die or save is touched.
extends PanelContainer

const Kit := preload("res://ui/play/ui_kit.gd")
const SpriteArt := preload("res://ui/play/sprite_art.gd")
const UiSettings := preload("res://ui/play/ui_settings.gd")
const LessonPanel := preload("res://ui/play/lesson_panel.gd")

const NODE := "LessonOffer"

## Whether offers are made at all: on in the game, off in a headless run (the test suites and tools build screens by the hundred and
## look for what they open; tests/test_game_lessons.gd turns it on) and off for tools/screenshots.gd, so stored images never carry one.
static var enabled := DisplayServer.get_name() != "headless"

var lesson: Dictionary = {}
var screen: Control   # where Show me opens the lesson (the screen under the card)


## Offers the lesson of `trigger` over `host`'s app, if one is due. Returns the card, or null.
static func offer(host, trigger: String) -> Control:
	if not enabled or not is_instance_valid(host) or not (host is Control) or not host.is_inside_tree() or not UiSettings.lessons_on():
		return null
	var l := GameLessons.for_trigger(trigger, UiSettings.lessons_seen() + UiSettings.lessons_later)
	if l.is_empty():
		return null
	var top := _top(host)
	if top.find_child(NODE, false, false) != null:   # one question at a time
		return null
	var card: Control = load("res://ui/play/lesson_offer.gd").new()
	card.lesson = l
	card.screen = host
	top.add_child(card)
	return card


## The app the host is in (so the card outlives a screen that swaps), else the host itself (a test's bare screen).
static func _top(host: Control) -> Control:
	var n: Node = host
	while n != null:
		if n is Control and (n as Control).get_script() != null and (n as Control).get_script().resource_path.ends_with("ui/play/game_app.gd"):
			return n
		n = n.get_parent()
	return host


func _ready() -> void:
	name = NODE
	z_index = 40   # over the screens and their panes, under the Report button
	var dat: Dictionary = GameLessons.data()["settings"]
	var a := GameLessons.teller(lesson)
	add_theme_stylebox_override("panel", Kit.style(Kit.BG, 8, Color.html(str(a.get("color", "#e0b341"))).lightened(0.25)))
	var width := minf(float(dat["card_width"]), UiSettings.room(self).x - 24.0)
	custom_minimum_size = Vector2(width, 0)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	add_child(row)
	var pic := TextureRect.new()
	pic.name = "Portrait"
	pic.texture = SpriteArt.hero(str(a.get("race", "human")), str(a.get("class", "warrior")), Color.html(str(a.get("color", "#e0b341"))))
	pic.custom_minimum_size = Vector2(float(dat["portrait"][0]), float(dat["portrait"][1]))
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	pic.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	pic.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	row.add_child(pic)
	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", 6)
	row.add_child(col)
	col.add_child(_wrap(Kit.label(GameLessons.text("offer_head", {"name": a.get("name", ""), "title": a.get("title", "")}), 15,
			Color.html(str(a.get("color", "#e0b341"))).lightened(0.4))))
	var ask := _wrap(Kit.label("\"%s\"" % str(lesson["ask"]), 15, Kit.TEXT))
	ask.name = "Ask"
	col.add_child(ask)
	var keys := HFlowContainer.new()
	keys.add_theme_constant_override("h_separation", 6)
	keys.add_theme_constant_override("v_separation", 6)
	col.add_child(keys)
	var show_b := Kit.button(GameLessons.text("show"), show_lesson, Vector2(0, 34))
	show_b.name = "Show"
	keys.add_child(show_b)
	var later := Kit.button(GameLessons.text("later"), not_now, Vector2(0, 34))
	later.name = "Later"
	keys.add_child(later)
	var never := Kit.button(GameLessons.text("never"), never_ask, Vector2(0, 34))
	never.name = "Never"
	keys.add_child(never)
	_place.call_deferred()
	resized.connect(_place)


## Bottom right, clear of the edges.
func _place() -> void:
	if not is_inside_tree():
		return
	var room := UiSettings.room(self)
	size = Vector2(custom_minimum_size.x, 0)
	position = Vector2(room.x - size.x - 16.0, room.y - get_combined_minimum_size().y - 36.0)


## Show me: the lesson opens over the screen and is marked read.
func show_lesson() -> Control:
	UiSettings.lesson_seen(str(lesson["id"]))
	var host: Control = screen if screen != null and is_instance_valid(screen) and screen.is_inside_tree() else get_parent()
	var p: Control = LessonPanel.new()
	p.lesson_id = str(lesson["id"])
	p.set_meta("modal", true)
	p.set_meta("pane", "lesson_panel")
	p.z_index = 30   # over the world map, which sits at 20
	host.add_child(p)
	queue_free()
	return p


## Not now: asked again after the game restarts.
func not_now() -> void:
	if str(lesson["id"]) not in UiSettings.lessons_later:
		UiSettings.lessons_later.append(str(lesson["id"]))
	queue_free()


## Don't ask again: no more offers (the How to play index still reads every lesson, and can turn them back on).
func never_ask() -> void:
	UiSettings.set_lessons(false)
	queue_free()


func _wrap(l: Label) -> Label:
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l
