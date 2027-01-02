## Layouts at the text sizes either side of 100% (75% and 125%) on a computer window and on a phone: the key panels
## and screens fit the viewport (nothing off the screen or cut off by a clipping parent, what is longer scrolls, no
## button shows half its words, a status line too long for its bar ends in an ellipsis), the panes that stay up sit inside the window, and the question asked before a full save
## slot is overwritten, erased or restored is on screen where the buttons that raised it are, not under the fold.
## Run: godot --headless --path . -s res://tests/test_game_layout_scales.gd
extends SceneTree

const GameApp := preload("res://ui/play/game_app.gd")
const UiSettings := preload("res://ui/play/ui_settings.gd")
const ShopPanel := preload("res://ui/play/shop_panel.gd")
const TavernPanel := preload("res://ui/play/tavern_panel.gd")
const BoardPanel := preload("res://ui/play/board_panel.gd")
const FeatsPanel := preload("res://ui/play/feats_panel.gd")
const SkillTreePanel := preload("res://ui/play/skill_tree_panel.gd")
const MapPanel := preload("res://ui/play/map_panel.gd")
const ChroniclePanel := preload("res://ui/play/chronicle_panel.gd")
const HousePanel := preload("res://ui/play/house_panel.gd")
const TrialsPanel := preload("res://ui/play/trials_panel.gd")
const LooksPanel := preload("res://ui/play/looks_panel.gd")
const CraftPanel := preload("res://ui/play/craft_panel.gd")
const HeirloomPanel := preload("res://ui/play/heirloom_panel.gd")
const MenuPanel := preload("res://ui/play/menu_panel.gd")
const DIR := "user://test_layout_scales/"

## Window size, and whether it is a phone (touch layout).
const WINDOWS := [[Vector2i(1280, 720), false], [Vector2i(844, 390), true]]
const SCALES := [0.75, 1.25]

var checks := 0
var fails := 0
var app: GameApp
var d: GameDynasty
var bad := 0


func ok(cond: bool, what: String) -> void:
	checks += 1
	if not cond:
		fails += 1
		print("FAIL: ", what)


func _init() -> void:
	_run.call_deferred()


func _frames(n: int = 3) -> void:
	for i in n:
		await process_frame


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(DIR)
	GameData.load_all()
	GameDynasty.save_path = DIR + "save.json"
	UiSettings.path = DIR + "settings.cfg"
	DirAccess.remove_absolute(UiSettings.path)
	UiSettings.scale = 1.0
	UiSettings.force_mobile = 0
	UiSettings.force_touch = 0
	root.size = Vector2i(1280, 720)
	await _frames(2)
	app = GameApp.new()
	root.add_child(app)
	await _frames(2)
	for w in WINDOWS:
		var wsize: Vector2i = w[0]
		var phone: bool = w[1]
		UiSettings.force_mobile = 1 if phone else 0
		UiSettings.force_touch = 1 if phone else 0
		root.size = wsize
		for s in SCALES:
			await _pass(wsize, phone, s)
	for f in DirAccess.get_files_at(DIR):
		DirAccess.remove_absolute(DIR + f)
	print("layout scale tests: %d checks, %d failures" % [checks, fails])
	quit(1 if fails > 0 else 0)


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
	d.heir.full_heal()
	d.heir.age = maxf(d.heir.age, d.heir.family_min_age())
	d.found_family()
	app.show_state()


## The question open over the title.
func _ask_open() -> Control:
	for c in app.current.get_children():
		if c.get_script() == load("res://ui/play/title_ask.gd") and not c.is_queued_for_deletion():
			return c
	return null


func _pass(wsize: Vector2i, phone: bool, s: float) -> void:
	app.safe_override = Rect2i()
	app.set_ui_scale(s)
	await _frames(3)
	var tag := "%dx%d %d%%%s" % [wsize.x, wsize.y, int(round(s * 100.0)), " phone" if phone else ""]
	var room := Rect2(UiSettings.insets.position, UiSettings.room(app))
	# The title: the menu, the founding form, the slots.
	app.show_title()
	await _frames(3)
	_fits(app.frame, room, "title " + tag)
	app.current._show_page("new")
	await _frames(3)
	_fits(app.frame, room, "founding form " + tag)
	app.current._show_page("slots")
	await _frames(3)
	_fits(app.frame, room, "save slots " + tag)
	app.show_title()
	await _frames(2)
	app.open_menu()
	await _frames(2)
	var mp: Control = app.current.get_children().back()
	for id in mp.pages.keys():
		mp._select(id)
		await _frames(2)
		_fits(app.frame, room, "options %s %s" % [id, tag])
	mp.queue_free()
	await _frames(1)
	# The life screen and its panels.
	_game()
	await _frames(3)
	_fits(app.frame, room, "life screen " + tag)
	for panel in [ShopPanel, TavernPanel, BoardPanel, FeatsPanel, SkillTreePanel, MapPanel, ChroniclePanel, HousePanel, TrialsPanel, LooksPanel, CraftPanel, HeirloomPanel]:
		var p: Control = panel.new()
		p.dynasty = d
		if "on_change" in p:
			p.on_change = func(): pass
		if "on_travel" in p:
			p.on_travel = func(_to): pass
		app.current.add_child(p)
		await _frames(3)
		var pname: String = panel.resource_path.get_file()
		_fits(app.frame, room, "%s %s" % [pname, tag])
		p.queue_free()
		await _frames(1)
	# A full slot asks before it is overwritten, from the founding form's Begin and from the slots' Delete.
	app.show_title()
	await _frames(3)
	for case in ["new", "slots"]:
		app.current._show_page(case)
		await _frames(3)
		if case == "new":
			for n in range(1, GameSaves.slots() + 1):   # (with room to spare a new house just goes into an empty slot)
				if not GameSaves.peek(n)["exists"]:
					GameSaves.write_atomic(GameSaves.path_for(n), JSON.stringify(app.dynasty.to_save()))
			app.current._start()
			await _frames(3)
			_fits(app.frame, room, "which game makes room " + tag)
			_ask_open()._chosen(2)
		else:
			app.current._ask_delete(app.slot)
		await _frames(4)
		var ask := _ask_open()
		ok(ask != null and ask.yes_button != null, "%s %s: a full slot asks" % [case, tag])
		_fits(app.frame, room, "%s question %s" % [case, tag])
		var view: Rect2 = room
		ok(view.grow(1.0).encloses(ask.keep_button.get_global_rect()) and view.grow(1.0).encloses(ask.yes_button.get_global_rect()), "%s %s: both answers are on screen" % [case, tag])
		ask.close()
		await _frames(2)
	app.show_title()
	await _frames(2)
	# The open world's bar and panes.
	app.show_sandbox()
	await _frames(4)
	_fits(app.frame, room, "open world " + tag)
	app.show_state()
	await _frames(2)


## What a screen must satisfy: nothing outside the room or cut off by a clipping parent, what is longer scrolls, and no
## button shows only part of its words.
func _fits(n: Node, room: Rect2, where: String) -> void:
	bad = 0
	_walk(n, room.grow(1.0), where)
	_clipped(n, room, where)
	ok(bad == 0, "%s: fits the screen" % where)


func _clip_of(n: Node) -> Control:
	var p := n.get_parent()
	while p != null:
		if p is ScrollContainer or (p is Control and (p as Control).clip_contents):
			return p
		p = p.get_parent()
	return null


func _walk(n: Node, room: Rect2, where: String) -> void:
	if n.name == "Backdrop3D" or n.name == "Stage3D":
		return
	if n is TextureRect:
		return   # the open world's ground picture is drawn a few pixels past its clip on purpose
	if n is Control and (n as Control).is_visible_in_tree():
		var c := n as Control
		var r := c.get_global_rect()
		var clip := _clip_of(c)
		if r.size.x > 0 and r.size.y > 0 and not room.encloses(r) and clip == null:
			bad += 1
			if bad <= 3:
				print("  outside on %s: %s '%s' %s in %s" % [where, n.get_class(), str(n.get("text")).left(30) if n.get("text") != null else n.name, str(r), str(n.get_parent().get_meta("pane", n.get_parent().name))])
		if clip != null and not (clip is ScrollContainer) and r.size.x > 0 and r.size.y > 0 and not clip.get_global_rect().grow(1.0).encloses(r):
			bad += 1
			if bad <= 3:
				print("  cut off on %s: %s '%s' %s in %s %s" % [where, n.get_class(), str(n.get("text")).left(30) if n.get("text") != null else n.name, str(r), clip.get_class(), str(clip.get_global_rect())])
		if c is ScrollContainer:
			var sc := c as ScrollContainer
			for ch in sc.get_children():
				if not (ch is Control) or not (ch as Control).visible or ch is ScrollBar:
					continue
				var want := (ch as Control).get_combined_minimum_size()
				if want.x > sc.size.x + 1.0 and sc.horizontal_scroll_mode == ScrollContainer.SCROLL_MODE_DISABLED:
					bad += 1
					print("  no sideways scroll on %s: %s wide in %s" % [where, str(want.x), str(sc.size.x)])
	for ch in n.get_children():
		_walk(ch, room, where)


## Buttons whose longest line is wider than the room inside them (the text shows cut: "Skills (3 re").
func _clipped(n: Node, room: Rect2, where: String) -> void:
	if n is Button and (n as Button).is_visible_in_tree() and not (n as Button).clip_text and (n as Button).text != "" and (n as Button).autowrap_mode == TextServer.AUTOWRAP_OFF:
		var btn := n as Button
		var font := btn.get_theme_font("font")
		var size_px := btn.get_theme_font_size("font_size")
		var inner := btn.size.x - btn.get_theme_stylebox("normal").get_minimum_size().x
		var longest := 0.0
		for line in btn.text.split("\n"):
			longest = maxf(longest, font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px).x)
		if longest > inner + 0.5:
			bad += 1
			if bad <= 6:
				print("  clipped on %s: '%s' needs %.0f of %.0f" % [where, btn.text.replace("\n", " / "), longest, inner])
	if n is Label and (n as Label).is_visible_in_tree() and (n as Label).clip_text and (n as Label).autowrap_mode == TextServer.AUTOWRAP_OFF and (n as Label).text_overrun_behavior == TextServer.OVERRUN_NO_TRIMMING and (n as Label).size.x > 0.0:
		var l := n as Label
		var w := l.get_theme_font("font").get_string_size(l.text, HORIZONTAL_ALIGNMENT_LEFT, -1, l.get_theme_font_size("font_size")).x
		if w > l.size.x + 0.5:
			bad += 1
			if bad <= 6:
				print("  label cut mid-word on %s: '%s' needs %.0f of %.0f" % [where, l.text.left(40), w, l.size.x])
	for c in n.get_children():
		_clipped(c, room, where)
