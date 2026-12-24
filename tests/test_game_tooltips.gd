## Tooltips (Kit.tooltip_theme, UiSkin.scroll_box, TouchHint): a real one opened by the mouse over bare ground, a parchment pane, a wooden
## pane and a dark box is ink on a scroll and can be read, in both palettes and at another UI scale; so is the bubble of a held finger.
## Run: godot --headless --path . -s res://tests/test_game_tooltips.gd   (with `-- shots=DIR` and a display it also saves a picture of each)
extends SceneTree

const Kit := preload("res://ui/play/ui_kit.gd")
const UiSettings := preload("res://ui/play/ui_settings.gd")
const UiSkin := preload("res://ui/play/ui_skin.gd")
const TouchHint := preload("res://ui/play/touch_hint.gd")
const WORDS := "Wild Instincts [racial]\nHunter's reflexes: +8% dodge, +4% critical chance, +10% XP.\n\nInnate to the race; never lost."

var fails := 0
var checks := 0
var hints: Node
var shots := ""


func ok(cond: bool, what: String) -> void:
	checks += 1
	if not cond:
		fails += 1
		print("FAIL: ", what)


func _init() -> void:
	_run.call_deferred()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _run() -> void:
	GameData.load_all()
	UiSettings.path = "user://test_tooltips.cfg"
	DirAccess.remove_absolute(UiSettings.path)
	UiSettings.scale = 1.0
	for a in OS.get_cmdline_user_args():
		if a.begins_with("shots="):
			shots = a.trim_prefix("shots=")
	hints = TouchHint.new()
	root.add_child(hints)
	await _frames(2)
	test_scroll()
	for hc in [false, true]:
		UiSettings.set_access("high_contrast", hc)
		for where in ["ground", "parch", "wood", "box"]:
			await test_tooltip(where, hc)
		await test_bubble(hc)
	UiSettings.set_access("high_contrast", false)
	await test_switched()
	print("tooltip tests: %d checks, %d failures" % [checks, fails])
	DirAccess.remove_absolute(UiSettings.path)
	quit(1 if fails > 0 else 0)


## The scroll's picture: whole under the words, clear outside the sheet, and its content inside the sheet and between the rolls.
func test_scroll() -> void:
	var img := UiSkin.scroll_tex(200, 100).get_image()
	var p := UiSkin.piece("scroll")
	var s := UiSkin.pixel()
	var x0 := int(p["content"][0]) * s
	var y0 := int(p["content"][1]) * s
	var worst := 99.0
	for y in range(y0, img.get_height() - y0, s):
		for x in range(x0, img.get_width() - x0, s):
			var c := img.get_pixel(x, y)
			worst = minf(worst, UiSkin.contrast(UiSkin.pal("ink"), c) if c.a == 1.0 else 0.0)
	ok(worst >= 7.0, "ink reads on every pixel of the sheet the words can be on (%.1f)" % worst)
	ok(img.get_pixel(0, img.get_height() / 2).a == 0.0 and img.get_pixel(0, int(p["roll"]) / 2 * s).a == 1.0, "nothing is drawn beside the sheet, and a knob is at the end of each roll")
	for bad in [{"roll": 3}, {"knob": 1}, {"margin": 5}, {"content": [2, 8]}, {"content": [9, 3]}]:
		var d: Dictionary = UiSkin.data().duplicate(true)
		(d["pieces"]["scroll"] as Dictionary).merge(bad, true)
		ok(not UiSkin.validate(d).is_empty(), "the validator finds %s" % str(bad))
	ok(UiSkin.validate().is_empty(), "and the data itself is sound")


## A probe with a tooltip: on bare ground, in a pane of either face, or in a dark box in a pane.
func _place(where: String) -> Array:
	var host := Control.new()
	host.theme = Kit.tooltip_theme()
	host.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(host)
	var pane := PanelContainer.new()
	pane.position = Vector2(60, 60)
	pane.custom_minimum_size = Vector2(420, 160)
	host.add_child(pane)
	if where in ["parch", "wood"]:
		pane.add_theme_stylebox_override("panel", UiSkin.face_box(where))
	elif where == "box":
		pane.add_theme_stylebox_override("panel", Kit.style(Kit.PANEL))
	if where != "ground":
		UiSkin.watch(host, "wood" if where == "wood" else "parch")
	var l := Kit.label("Wild Instincts", 18)
	l.tooltip_text = WORDS
	l.mouse_filter = Control.MOUSE_FILTER_STOP
	l.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	pane.add_child(l)
	await _frames(3)
	return [host, l]


func _move(at: Vector2) -> void:
	var mm := InputEventMouseMotion.new()
	mm.position = root.get_final_transform() * at
	Input.parse_input_event(mm)
	await _frames(1)


func _popup(n: Node) -> PopupPanel:
	for c in n.get_children(true):
		if c is PopupPanel and (c as Window).visible:
			return c
		var deeper := _popup(c)
		if deeper != null:
			return deeper
	return null


func _open(l: Label) -> Array:
	var at := l.get_global_rect().position + Vector2(40, 10)
	await _move(Vector2(900, 600))
	await _move(at)
	await create_timer(float(ProjectSettings.get_setting("gui/timers/tooltip_delay_sec")) + 0.3).timeout
	var pop := _popup(root)
	if pop == null:
		return []
	for c in pop.get_children(true):
		if c is Label:
			return [pop, c]
	return []


func _reads(l: Label, box: StyleBox, what: String) -> void:
	var ink := l.get_theme_color("font_color")
	ok(box == UiSkin.scroll_box(), "%s is a scroll of the palette in use" % what)
	ok(UiSkin.contrast(ink, UiSkin.pal("parch")) >= 7.0, "%s can be read on it (%.1f)" % [what, UiSkin.contrast(ink, UiSkin.pal("parch"))])
	ok(l.get_theme_constant("outline_size") == 0, "%s has no outline" % what)


func test_tooltip(where: String, hc: bool) -> void:
	var what := "the tooltip over %s%s" % [where, " in high contrast" if hc else ""]
	var made: Array = await _place(where)
	var got: Array = await _open(made[1])
	ok(got.size() == 2 and got[1].text == WORDS, "%s opens" % what)
	if got.size() == 2:
		_reads(got[1], (got[0] as Window).get_theme_stylebox("panel"), what)
		await _shot("tip_%s%s" % [where, "_hc" if hc else ""])
	made[0].queue_free()
	await _frames(2)


func test_bubble(hc: bool) -> void:
	var made: Array = await _place("ground")
	hints.shown_text = WORDS
	hints.shown_on = made[1]
	hints._linger = 60.0
	hints._shown = true
	hints._show_bubble(WORDS, Vector2(400, 300))
	await _frames(3)
	ok(hints.bubble.visible, "the bubble is up")
	_reads(hints.text, hints.bubble.get_theme_stylebox("panel"), "the bubble of a held finger%s" % (" in high contrast" if hc else ""))
	await _shot("bubble%s" % ("_hc" if hc else ""))
	hints.hide_hint()
	made[0].queue_free()
	await _frames(2)


## The palette and the scale change while the game runs: the next tooltip is of the new ones, the theme being the old.
func test_switched() -> void:
	var made: Array = await _place("parch")
	UiSettings.set_access("high_contrast", true)
	UiSettings.scale = 1.25
	var got: Array = await _open(made[1])
	ok(got.size() == 2, "it opens after a switch")
	if got.size() == 2:
		_reads(got[1], (got[0] as Window).get_theme_stylebox("panel"), "a tooltip after the palette and the scale were changed")
	UiSettings.set_access("high_contrast", false)
	UiSettings.scale = 1.0
	made[0].queue_free()
	await _frames(2)


func _shot(name: String) -> void:
	if shots == "":
		return
	await _frames(3)
	root.get_texture().get_image().get_region(Rect2i(0, 0, 640, 360)).save_png(shots.path_join(name + ".png"))
