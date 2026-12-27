## Small screens in the open world (docs/ART_DIRECTION.md): on a phone on its side and upright, a tablet and a tiny window with a mouse, at 100% and
## 200% text, the toasts lie clear of the tutorial's tip, the thumb's buttons and the heir, all on the screen; the Report tab covers no
## window, button or slot, and goes away where a window reaches every corner (the menus still have Report a problem).
## Run: godot --headless --path . -s res://tests/test_game_phone_look.gd
extends SceneTree

const GameApp := preload("res://ui/play/game_app.gd")
const UiSettings := preload("res://ui/play/ui_settings.gd")
const GraphicsSettings := preload("res://ui/play/graphics_settings.gd")
const SETTINGS := "user://test_phone_look_%d.cfg"
const SAVE := "user://test_phone_look_%d.json"

var checks := 0
var fails := 0


func ok(cond: bool, what: String) -> void:
	checks += 1
	if not cond:
		fails += 1
		print("FAIL: ", what)


func _init() -> void:
	_run.call_deferred()


func _frames(n: int = 2) -> void:
	for i in n:
		await process_frame


func _run() -> void:
	GameData.load_all()
	UiSettings.path = SETTINGS % OS.get_process_id()
	GameDynasty.save_path = SAVE % OS.get_process_id()
	GraphicsSettings.set_world_view("top")
	UiSettings.set_access("reduced_motion", true)
	for c in [["phone", 844, 390, 1], ["upright phone", 390, 844, 1], ["tablet", 1180, 820, 1], ["tiny window", 640, 400, 0]]:
		for s in [1.0, 2.0]:
			await _screen("%s at %d%%" % [c[0], int(s * 100.0)], Vector2i(c[1], c[2]), int(c[3]), s)
	DirAccess.remove_absolute(UiSettings.path)
	DirAccess.remove_absolute(GameDynasty.save_path)
	print("phone look tests: %d checks, %d failures" % [checks, fails])
	quit(1 if fails > 0 else 0)


func _screen(what: String, px: Vector2i, touch: int, s: float) -> void:
	UiSettings.force_touch = touch
	UiSettings.force_mobile = touch
	UiSettings.scale = s
	var app: Node = GameApp.new()
	root.add_child(app)
	await _frames(3)
	root.size = px   # (the app gives a small window room as it starts)
	UiSettings.apply(root)
	app.closed_badly = false
	app.new_game("Tess", "warrior", "faetouched", 77)
	app.dynasty.pending_event = {}
	app.show_sandbox()
	await _frames(6)
	var scr: Control = app.current
	var area := Rect2(Vector2.ZERO, UiSettings.room(app))
	var tip := scr.get_node_or_null("TutorialTip") as Control
	ok(tip != null and tip.is_visible_in_tree(), "%s: the first tip is up" % what)
	for line in ["You pick up 3 Oak Logs and a Whetstone.", "The ferry leaves Saltmere at dusk; the ferryman takes gold.", "Tavern hand calls out: there is a fire inside."]:
		scr.toast.say(line)
	await _frames(3)
	ok(scr.toast.count() == 3, "%s: three toasts are up" % what)
	var clear: Dictionary = scr.toast_clear()
	if UiSettings.touch() or UiSettings.compact(scr):
		for t in scr.toast._shown:
			var r: Rect2 = (t["node"] as Control).get_global_rect()
			ok(area.grow(0.5).encloses(r), "%s: a toast is on the screen %s" % [what, str(r)])
			ok(tip == null or not r.intersects(tip.get_global_rect()), "%s: a toast is clear of the tip" % what)
			ok(not r.intersects(clear["heir"]), "%s: and of the heir" % what)
			for b in clear["buttons"]:
				ok(not r.intersects(b), "%s: and of the thumb's buttons" % what)
	_report(app, what)
	ok(app.report_button.visible, "%s: the Report tab is there in the world" % what)
	scr.quick.open("actions")
	await _frames(3)
	ok(not scr.toast_clear().is_empty(), "%s: the choice ring up, the toasts keep their place" % what)
	scr._radial.choose("")
	await _frames(3)
	scr._open_world_map()
	await _frames(3)
	_report(app, what + ", the map open")
	app.queue_free()
	await _frames(3)


## The Report tab, placed as its timer would, lies over no button, slot or window.
func _report(app: Node, what: String) -> void:
	app.place_report()
	if not app.report_button.visible:
		return
	var tab: Rect2 = app.report_button.get_global_rect()
	for c in app.find_children("*", "Control", true, false):
		if c != app.report_button and c.is_visible_in_tree() and (c is Button or c in app.current.slots.values() or (c is PanelContainer and c.has_meta("skin_screen_done"))):
			ok(not _shown(c).intersects(tab), "%s: the Report tab is clear of %s" % [what, c.name])


## What of a control shows: its rect cut by every ancestor that clips its contents.
func _shown(c: Control) -> Rect2:
	var r := c.get_global_rect()
	var n := c.get_parent()
	while n != null:
		if n is Control and (n as Control).clip_contents:
			r = r.intersection((n as Control).get_global_rect())
		n = n.get_parent()
	return r
