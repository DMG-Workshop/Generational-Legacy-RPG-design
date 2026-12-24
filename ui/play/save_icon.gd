## The "Saved" icon: a small check and word in the top-left corner that appears when the game writes the save file and fades after a
## moment, or shows "Save failed" in the bad colour when a write did not work. It only watches `GameDynasty.saves_made` and
## `save_failures` (runtime counters), so it changes nothing in a save. Reduced motion shows and hides it at once. Times in data/ui/menus.json.
extends Control

const Kit := preload("res://ui/play/ui_kit.gd")
const MenuKit := preload("res://ui/play/menu_kit.gd")
const UiSettings := preload("res://ui/play/ui_settings.gd")
const UiSkin := preload("res://ui/play/ui_skin.gd")

var dynasty: GameDynasty
var label: Label
var _seen_saves := 0
var _seen_fails := 0
var _left := 0.0
var failed := false
var shown_count := 0   # how many times the icon has been shown (tests)


func _ready() -> void:
	name = "SaveIcon"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	z_index = 29
	position = Vector2(float(MenuKit.save_icon("margin")) + UiSettings.insets.position.x, float(MenuKit.save_icon("margin")) + UiSettings.insets.position.y)
	label = Kit.label("", 14, Kit.good())
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.position = Vector2(22, -2)
	add_child(label)
	visible = false
	set_process(true)


## Points the icon at a dynasty (a new game or a loaded one) without showing anything for its past saves.
func watch(d: GameDynasty) -> void:
	dynasty = d
	_seen_saves = d.saves_made if d != null else 0
	_seen_fails = d.save_failures if d != null else 0


func _process(delta: float) -> void:
	if dynasty != null:
		if dynasty.save_failures != _seen_fails:
			_seen_fails = dynasty.save_failures
			_show(true)
		elif dynasty.saves_made != _seen_saves:
			_seen_saves = dynasty.saves_made
			_show(false)
	if _left > 0.0:
		_left -= delta
		if _left <= 0.0:
			visible = false
		elif not UiSettings.reduced_motion():
			modulate.a = clampf(_left / 0.4, 0.0, 1.0)


func _show(bad: bool) -> void:
	failed = bad
	label.text = "Save failed" if bad else "Saved"
	label.add_theme_color_override("font_color", colour())
	visible = true
	modulate.a = 1.0
	_left = float(MenuKit.save_icon("failed_seconds" if bad else "seconds"))
	shown_count += 1
	queue_redraw()


## Ink on a small parchment plate, as the notices are (whatever is under it, a scroll or the night sky, it reads).
func colour() -> Color:
	var c := Kit.bad() if failed else Kit.good()
	return UiSkin.on_face(c) if UiSkin.screen_active(self) else c


func _draw() -> void:
	var c := colour()
	if UiSkin.screen_active(self):
		draw_style_box(UiSkin.plate_box(), Rect2(-6, -6, 34 + label.get_minimum_size().x, 28))
	if failed:   # a cross
		draw_line(Vector2(2, 2), Vector2(14, 14), c, 2.5)
		draw_line(Vector2(14, 2), Vector2(2, 14), c, 2.5)
	else:   # a check
		draw_polyline(PackedVector2Array([Vector2(1, 8), Vector2(6, 14), Vector2(15, 2)]), c, 2.5)
