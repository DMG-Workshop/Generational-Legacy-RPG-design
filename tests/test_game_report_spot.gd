## The Report button's place (GameApp.place_report): on the main screens (the title, the founding form, the slots, the options, the life
## screen and its panels, the menu, the open world and its pause screen, a fight by hand and on auto-battle, the death summary and the
## succession) at 1280x720, at UI scale 1.25 and on a phone (844x390), it overlaps no other visible, enabled button, and it is there on
## the title, the life screen, the open world and in a fight. Also: a skinned bar's words set on a bar that has no skin raise no error.
## Run: godot --headless --path . -s res://tests/test_game_report_spot.gd
extends SceneTree

const GameApp := preload("res://ui/play/game_app.gd")
const UiSettings := preload("res://ui/play/ui_settings.gd")
const UiSkin := preload("res://ui/play/ui_skin.gd")
const DeathPanel := preload("res://ui/play/death_panel.gd")
const ShopPanel := preload("res://ui/play/shop_panel.gd")
const TrialsPanel := preload("res://ui/play/trials_panel.gd")
const GraphicsSettings := preload("res://ui/play/graphics_settings.gd")
const DIR := "user://test_report_spot/"

var checks := 0
var fails := 0
var app: Node
var d: GameDynasty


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
	DirAccess.make_dir_recursive_absolute(DIR)
	GameData.load_all()
	GameDynasty.save_path = DIR + "save.json"
	UiSettings.path = DIR + "settings.cfg"
	DirAccess.remove_absolute(UiSettings.path)
	GraphicsSettings.set_world_view("top")
	test_bar_text()
	for cfg in [[Vector2i(1280, 720), 1.0, false], [Vector2i(1280, 720), 1.25, false], [Vector2i(844, 390), 1.0, true]]:
		await _layout(cfg[0], cfg[1], cfg[2])
	print("report spot tests: %d checks, %d failures" % [checks, fails])
	quit(1 if fails > 0 else 0)


## UiSkin.bar_text on a bar that was never skinned (the status pane's bars at a scale or on a phone where the skin is off) does nothing
## and logs nothing (get_meta with a null default still errors in Godot 4).
func test_bar_text() -> void:
	GameErrorLog.install(20)
	GameErrorLog.clear()
	var pb := ProgressBar.new()
	UiSkin.bar_text(pb, "12 of 30")
	ok(GameErrorLog.recent().is_empty(), "words on a bar with no skin raise no error: %s" % str(GameErrorLog.recent()))
	pb.free()
	GameErrorLog.remove()


func _game() -> void:
	app.new_game("Tess", "warrior", "faetouched", 77, "human")
	d = app.dynasty
	d.pending_event = {}
	d.heir.level = 32
	d.heir.gold = 5000
	d.world.visit("kingshold")
	for id in ["bren_cask", "sister_oriel"]:
		d.party.members.append({"id": id, "name": GameParty.def(id)["name"], "hp": 1, "mp": 0, "level": 32, "gen": 1,
			"due": 0.0, "battles": 0, "hired_gen": 1, "diseases": []})
		d.party.history[id] = {"name": GameParty.def(id)["name"], "status": "serving", "gen": 1, "first_gen": 1, "battles": 0,
			"fallen": [], "line": 0, "past": [], "born": d.world.year - 30.0, "rolled": d.world.year}
	d.party.rest(d)


func _layout(wsize: Vector2i, s: float, phone: bool) -> void:
	UiSettings.force_mobile = 1 if phone else 0
	UiSettings.force_touch = 1 if phone else 0
	root.size = wsize
	if app != null:
		app.queue_free()
		await _frames(2)
	app = GameApp.new()
	root.add_child(app)
	await _frames(3)
	app.closed_badly = false
	app.set_ui_scale(s)
	await _frames(3)
	for c in app.current.get_children():
		if c.get_script() != null and c.get_script().resource_path.ends_with("menu_panel.gd"):
			c.queue_free()   # (the menu the scale change reopens)
	var tag := "%dx%d %d%%" % [wsize.x, wsize.y, int(round(s * 100.0))]
	app.show_title()
	await _frames(3)
	_check(tag + " title", true)
	app.current._show_page("new")
	await _frames(3)
	_check(tag + " founding")
	app.current._show_page("slots")
	await _frames(3)
	_check(tag + " slots")
	app.show_title()
	await _frames(2)
	var m: Control = app.open_menu()
	await _frames(2)
	_check(tag + " options")
	for t in ["access", "sound", "controls"]:
		m._select(t)
		await _frames(2)
		_check(tag + " options " + t)
	m.queue_free()
	_game()
	app.show_state()
	await _frames(3)
	_check(tag + " life", true)
	var p: Control = ShopPanel.new()
	p.dynasty = d
	p.on_change = func(): pass
	app.current.add_child(p)
	await _frames(3)
	_check(tag + " shop")
	p.queue_free()
	var tp: Control = TrialsPanel.new()
	tp.dynasty = d
	app.current.add_child(tp)
	await _frames(3)
	_check(tag + " trials")
	tp.queue_free()
	app.open_menu()
	await _frames(2)
	_check(tag + " game menu")
	app.show_sandbox()
	await _frames(5)
	_check(tag + " open world", true)
	app.current.open_pause()
	await _frames(3)
	_check(tag + " pause")
	app.show_state()
	await _frames(2)
	for i in 200:
		d.start_hunt("hunt_hard")
		if d.battle.enemies.size() >= 3:
			break
		d.battle = null
	d.auto_battle = false
	app.show_state()
	await _frames(4)
	app.current.set_auto(false)
	await _frames(3)
	_check(tag + " battle", true)
	app.current.set_auto(true)
	await _frames(3)
	_check(tag + " battle on auto")
	app.current.set_auto(false)
	d.battle = null
	d.heir.age = maxf(d.heir.age, d.heir.family_min_age())
	if not d.heir.family_founded:
		d.found_family()
	d.retire()
	app.show_state()
	await _frames(4)
	if app.current is DeathPanel:
		_check(tag + " death summary")
		app.current._carry()
		await _frames(4)
	_check(tag + " succession")


## The Report button (placed afresh, as its timer would) overlaps no visible, enabled button; `must_show`: and it is there.
func _check(what: String, must_show: bool = false) -> void:
	app.place_report()
	var rb: Button = app.report_button
	if must_show:
		ok(rb.is_visible_in_tree(), "%s: the Report button is there" % what)
	if not rb.is_visible_in_tree():
		return
	var area := Rect2(UiSettings.insets.position, UiSettings.room(app))
	ok(area.grow(0.5).encloses(rb.get_global_rect()), "%s: the Report button is on the screen (%s)" % [what, str(rb.get_global_rect())])
	var under: Array = []
	for b in app.find_children("*", "Button", true, false):
		var btn := b as Button
		if btn == rb or btn.disabled or not btn.is_visible_in_tree():
			continue
		var r := _shown(btn)
		if r.has_area() and r.intersects(rb.get_global_rect()):
			under.append(btn.text if btn.text != "" else str(btn.name))
	ok(under.is_empty(), "%s: the Report button covers no button %s" % [what, str(under)])


## What of a control shows: its rect cut by every ancestor that clips its contents (a scrolled-away row shows nothing).
func _shown(c: Control) -> Rect2:
	var r := c.get_global_rect()
	var n := c.get_parent()
	while n != null:
		if n is Control and (n as Control).clip_contents:
			r = r.intersection((n as Control).get_global_rect())
		n = n.get_parent()
	return r
