## Every window is a parchment scroll (Kit.scroll_sheet, UiSkin.window_box) that can be read: opens every panel and overlay of the game on a
## desktop and a phone window, in the standard and the high-contrast palette, walks every visible Label, RichTextLabel (its BBCode colours
## too), Button (each state), LineEdit and tab, works out the box really behind it, and asks for 4.5 to 1 (7 to 1 in high contrast; 3 to
## 1 for a shut button). Every script that builds a window must be among those opened. Also the scroll's picture, its room and its data.
## Run: godot --headless --path . -s res://tests/test_game_scroll_windows.gd
## (with a display, `-- shots=DIR` saves a picture of each window; `pass=NAME` does one pass; `only=TEXT` saves only names holding TEXT, or one of several with commas)
extends SceneTree

const GameApp := preload("res://ui/play/game_app.gd")
const Kit := preload("res://ui/play/ui_kit.gd")
const UiSettings := preload("res://ui/play/ui_settings.gd")
const UiSkin := preload("res://ui/play/ui_skin.gd")
const PanelSkin := preload("res://ui/play/panel_skin.gd")
const GraphicsSettings := preload("res://ui/play/graphics_settings.gd")
const LessonOffer := preload("res://ui/play/lesson_offer.gd")
const TutorialTip := preload("res://ui/play/tutorial_tip.gd")
const PadHintBar := preload("res://ui/play/pad_hint_bar.gd")
const Toast := preload("res://ui/play/toast.gd")
const DIR := "user://test_scroll_windows/"
const WIDE := Vector2i(1280, 720)
const PHONE := Vector2i(844, 390)
## name, window, touch, UI scale, high contrast, colour-blind palette ("" for none), whether the panels open as panes (and an eighth: Plain font)
const PASSES := [
	["desktop", WIDE, false, 1.0, false, "", false],
	["phone", PHONE, true, 1.25, false, "", false],
	["desktop_hc", WIDE, false, 1.0, true, "", false],
	["phone_hc", PHONE, true, 1.25, true, "", false],
	["panes", WIDE, false, 1.0, false, "", true],
	["compact_cb", WIDE, false, 1.5, false, "blue_orange", false],
	["teal_plain", WIDE, false, 1.25, false, "teal_red", false, true],
	["phone_large", PHONE, true, 2.0, false, "teal_red", false],
	["small_text", WIDE, false, 0.75, false, "", false],
]

var checks := 0
var fails := 0
var app: GameApp
var d: GameDynasty
var pass_name := ""
var hc := false
var as_panes := false
var shots := ""
var only := ""
var opened := {}      # script file -> true
var seen := {}        # what has been told once
var texts := 0
var _faces := {}      # stylebox -> its colour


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
	GraphicsSettings.set_world_view("top")
	var one := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("shots="):
			shots = a.trim_prefix("shots=")
			DirAccess.make_dir_recursive_absolute(shots)
		elif a.begins_with("pass="):
			one = a.trim_prefix("pass=")
		elif a.begins_with("only="):
			only = a.trim_prefix("only=")
	test_piece()
	for p in PASSES:
		if one == "" or p[0] == one:
			await _pass(p)
	if one == "":
		test_all_opened()
	print("texts read: %d" % texts)
	print("scroll window tests: %d checks, %d failures" % [checks, fails])
	quit(1 if fails > 0 else 0)


# ---------------------------------------------------------------- the scroll itself

func test_piece() -> void:
	for sc: float in UiSettings.scales():
		UiSettings.scale = sc
		for gap: Vector2 in [Vector2(30, 24), Vector2(26, 20), Vector2(10, 8), Vector2.ZERO]:
			var b := UiSkin.window_box(gap, Vector2(10, 8))
			ok(b.expand_margin_top <= gap.y and b.expand_margin_left <= gap.x, "at %s the rolls stay in the gap of %s" % [sc, gap])
			ok(b.content_margin_top + b.expand_margin_top >= b.texture_margin_top - UiSkin.pixel(), "at %s the words clear the upper roll" % sc)
			ok(b.texture.get_width() % UiSkin.pixel() == 0 and b.texture.get_width() <= 512, "the picture is small and whole")
			if gap != Vector2.ZERO:
				ok(b.content_margin_top <= 8.0 + 4.0 and b.content_margin_bottom <= 12.0, "at %s a list loses no more than a few pixels (%s)" % [sc, b.content_margin_top])
			ok(b == UiSkin.window_box(gap, Vector2(10, 8)), "one picture for windows of any size")
	UiSettings.scale = 1.0
	for bad in [["roll_min", 2], ["roll_max", 1], ["tile", 2], ["knob_max", 0], ["speck", "x"]]:
		var dat: Dictionary = UiSkin.data().duplicate(true)
		dat["pieces"]["window"][bad[0]] = bad[1]
		ok(not UiSkin.validate(dat).is_empty(), "the validator finds a bad %s" % bad[0])
	ok(UiSkin.validate().is_empty(), "and the data itself is sound")


## Every script that makes a window was opened by this suite, so a new one cannot come without being read.
func test_all_opened() -> void:
	for f in DirAccess.get_files_at("res://ui/play"):
		if not f.ends_with(".gd") or f == "ui_kit.gd":
			continue
		var src := FileAccess.get_file_as_string("res://ui/play/" + f)
		if "Kit.overlay(" in src or "Kit.scroll_sheet(" in src:
			ok(opened.has(f), "%s makes a window and this suite opens it" % f)
		ok(not "Kit.style(Color(\"#1a1828\"), 8, Kit.ACCENT)" in src, "%s makes no black box with a gold border by hand" % f)


# ---------------------------------------------------------------- what is behind a text

## The colour most of a box's middle has.
func _face(sb: StyleBox) -> Color:
	if _faces.has(sb):
		return _faces[sb]
	var c := Color(0, 0, 0, 0)
	if sb is StyleBoxFlat:
		c = (sb as StyleBoxFlat).bg_color if (sb as StyleBoxFlat).draw_center else c
	elif sb is StyleBoxTexture and (sb as StyleBoxTexture).draw_center:
		var t := sb as StyleBoxTexture
		var img: Image = t.texture.get_image()
		var many := {}
		for y in range(int(t.texture_margin_top), img.get_height() - int(t.texture_margin_bottom)):
			for x in range(int(t.texture_margin_left), img.get_width() - int(t.texture_margin_right)):
				var px := img.get_pixel(x, y)
				many[px] = int(many.get(px, 0)) + 1
		var best := 0
		for k in many:
			if many[k] > best:
				best = many[k]
				c = k
		c *= t.modulate_color
	_faces[sb] = c
	return c


func _box_of(n: Control) -> Color:
	if n is ColorRect:
		return (n as ColorRect).color
	if n is Button:
		return _face(n.get_theme_stylebox(_state(n))) if not (n as Button).flat else Color(0, 0, 0, 0)
	if n is PanelContainer or n is Panel:
		return _face(n.get_theme_stylebox("panel"))
	if n is LineEdit:
		return _face(n.get_theme_stylebox("normal"))
	if n is TextureRect and n.size.x > 60.0:
		return Color.MAGENTA   # a picture: what lies on it is not judged here
	if n.has_meta("draws_on"):   # a control that paints its own ground says which colour
		return n.get_meta("draws_on")
	return Color(0, 0, 0, 0)


## The colour really behind `n` (its own box not counted): the nearest boxes under it, blended until one is solid.
func _behind(n: Control) -> Color:
	var stack: Array = []
	var node: Node = n
	var at := n.get_global_rect()
	while node != null and node != root:
		var p := node.get_parent()
		if p == null:
			break
		if p is CanvasItem or p is Window:
			var kids := p.get_children()
			for i in range(node.get_index() - 1, -1, -1):   # what was drawn before it in the same parent
				var k: Node = kids[i]
				if not (k is Control) or not (k as Control).visible or p is Container or (k as Control).z_index != 0:
					continue
				var r := (k as Control).get_global_rect()
				if not r.grow(1.0).encloses(Rect2(at.get_center(), Vector2.ONE)):
					continue
				var c := _box_of(k)
				if c.a > 0.0:
					stack.append(c)
		if p is Control:
			var c2 := _box_of(p)
			if c2.a > 0.0:
				stack.append(c2)
		if not stack.is_empty() and stack[-1].a >= 0.99:
			break
		node = p
	var out := Color(0.08, 0.08, 0.1)
	while not stack.is_empty():
		var c3: Color = stack.pop_back()
		out = out.lerp(Color(c3, 1.0), c3.a)
	return out


func _alpha(n: Control) -> float:
	var a := n.self_modulate.a
	var p: Node = n
	while p is CanvasItem:
		a *= (p as CanvasItem).modulate.a
		p = p.get_parent()
	return a


func _state(b: Button) -> String:
	if b.disabled:
		return "disabled"
	return "pressed" if b.button_pressed else "normal"


func _judge(n: Control, fg: Color, bg: Color, need: float, words: String, where: String, what: String) -> void:
	if bg == Color.MAGENTA or words.strip_edges() == "":
		return
	texts += 1
	var c := bg.lerp(Color(fg, 1.0), fg.a * _alpha(n))
	var got := UiSkin.contrast(c, bg)
	checks += 1
	if got + 0.005 >= need:
		return
	var key := "%s|%s|%s|%s|%s" % [pass_name, where, what, fg.to_html(), bg.to_html()]
	if seen.has(key):
		return
	seen[key] = true
	fails += 1
	print("FAIL: %s %s: %s #%s on #%s is %.1f to 1 (needs %.1f): \"%s\"" % [pass_name, where, what, fg.to_html(false), bg.to_html(false), got, need, words.left(50).replace("\n", " ")])


func _read(n: Node, where: String) -> void:
	if n is CanvasItem and not (n as CanvasItem).visible:
		return
	var need := 7.0 if hc else 4.5
	if n is Label:
		_judge(n, n.get_theme_color("font_color"), _behind(n), need, (n as Label).text, where, "a label")
	elif n is RichTextLabel:
		_read_rich(n, where, need)
	elif n is Button:
		var b := n as Button
		var under := _behind(b)
		for st in (["disabled"] if b.disabled else ["normal", "hover", "pressed"]):
			var key: String = {"normal": "font_color", "hover": "font_hover_color", "pressed": "font_pressed_color", "disabled": "font_disabled_color"}[st]
			var f := _face(b.get_theme_stylebox(st)) if not (b.flat and st == "normal") else Color(0, 0, 0, 0)
			var ground := under.lerp(Color(f, 1.0), f.a)
			if b.get_theme_constant("outline_size") >= 4:   # letters ringed in a colour of their own stand on that
				ground = b.get_theme_color("font_outline_color")
			_judge(b, b.get_theme_color(key), ground, 3.0 if st == "disabled" else need, b.text, where, "a %s button" % st)
	elif n is LineEdit:
		var bg := _face(n.get_theme_stylebox("normal"))
		var under2 := _behind(n).lerp(Color(bg, 1.0), bg.a)
		_judge(n, n.get_theme_color("font_color"), under2, need, "typed", where, "a text box")
		_judge(n, n.get_theme_color("font_placeholder_color"), under2, need, (n as LineEdit).placeholder_text, where, "a text box's hint")
	elif n is TabContainer:
		for pair in [["font_selected_color", "tab_selected"], ["font_unselected_color", "tab_unselected"], ["font_hovered_color", "tab_hovered"]]:
			var tb := _face(n.get_theme_stylebox(pair[1]))
			_judge(n, n.get_theme_color(pair[0]), _behind(n).lerp(Color(tb, 1.0), tb.a), need, "tab", where, pair[1])
	for c in n.get_children():
		_read(c, where)


func _read_rich(n: RichTextLabel, where: String, need: float) -> void:
	var bg := _behind(n)
	var plain := n.get_theme_color("default_color")
	var re := RegEx.new()
	re.compile("\\[(/?)(color|bgcolor)=?([^\\]]*)\\]")
	var fg: Array = [plain]
	var grounds: Array = [bg]
	var at := 0
	var t := n.text if n.bbcode_enabled else ""
	if t == "":
		_judge(n, plain, bg, need, n.get_parsed_text(), where, "a text")
		return
	var found := re.search_all(t)
	for i in found.size() + 1:
		var end := found[i].get_start() if i < found.size() else t.length()
		_judge(n, fg[-1], grounds[-1], need, t.substr(at, end - at), where, "a text")
		if i == found.size():
			break
		at = found[i].get_end()
		var stack := fg if found[i].get_string(2) == "color" else grounds
		if found[i].get_string(1) == "/":
			if stack.size() > 1:
				stack.pop_back()
		else:
			stack.append(Color.from_string(found[i].get_string(3), Color.MAGENTA))


# ---------------------------------------------------------------- the round of the windows

func _picture(name: String) -> void:
	if shots == "" or (only != "" and not Array(only.split(",")).any(func(k): return k in name)):
		return
	await _frames(2)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/%s__%s.png" % [shots, pass_name, name.replace(" ", "_").replace(":", "_")])


## Reads a window, every tab of it, and says it was opened. `sheet`: it must be a scroll.
func _probe(host: Control, file: String, name: String = "", sheet: bool = true) -> void:
	opened[file] = true
	var where := name if name != "" else file.get_basename()
	await _frames(2)
	if sheet:
		var box := _sheet(host)
		if as_panes and host.has_meta("pane"):
			ok(UiSkin.active(host), "%s %s: the pane wears the skin" % [pass_name, where])
		else:
			ok(box != null and host.is_ancestor_of(box) or box == host, "%s %s: the window is a scroll" % [pass_name, where])
	var tabs: Array = host.find_children("*", "TabContainer", true, false)
	if tabs.is_empty():
		_read(host, where)
		await _picture(where)
		return
	for tc: TabContainer in tabs:
		if not is_instance_valid(tc) or not tc.is_visible_in_tree():
			continue
		if UiSettings.touch():
			ok(tc.get_tab_bar().size.y >= float(UiSettings.setting("touch_target_px")) - 0.5, "%s %s: its tabs are a fingertip tall (%.0f)" % [pass_name, where, tc.get_tab_bar().size.y])
		var was := tc.current_tab
		for i in tc.get_tab_count():
			if tc.is_tab_hidden(i):
				continue
			tc.current_tab = i
			await _frames(2)
			var w := "%s:%s" % [where, tc.get_tab_title(i)]
			_read(host, w)
			await _picture(w)
		tc.current_tab = was


## The scroll box under `n`.
func _sheet(n: Node) -> Control:
	if n is PanelContainer and n.get_theme_stylebox("panel") is StyleBoxTexture:
		var sb := n.get_theme_stylebox("panel") as StyleBoxTexture
		for r in range(int(UiSkin.piece("window")["roll_min"]), int(UiSkin.piece("window")["roll_max"]) + 1):
			if sb.texture == UiSkin.window_tex(r):
				return n
	for c in n.get_children():
		var s := _sheet(c)
		if s != null:
			return s
	return null


func _open(file: String, props: Dictionary = {}, name: String = "", then: Callable = Callable()) -> void:
	var p: Control = load("res://ui/play/" + file).new()
	for k in props:
		p.set(k, props[k])
	if "dynasty" in p:
		p.dynasty = d
	if "on_change" in p and not (p.on_change as Callable).is_valid():
		p.on_change = func(): pass
	if as_panes and file not in ["event_panel.gd", "loot_panel.gd"]:   # (these two are always full-screen: the life waits on them)
		p.set_meta("pane", file.get_basename())
	app.current.add_child(p)
	await _frames(3)
	if then.is_valid():
		await then.call(p)
		await _frames(2)
	if is_instance_valid(p) and not p.is_queued_for_deletion():
		await _probe(p, file, name)
		p.queue_free()
	else:
		ok(false, "%s %s stays open" % [pass_name, file])
	await _frames(1)


func _find(n: Node, start: String) -> Button:
	if n is Button and (n as Button).text.begins_with(start) and (n as Button).is_visible_in_tree():
		return n
	for c in n.get_children():
		var f := _find(c, start)
		if f != null:
			return f
	return null


## Presses the button that starts with `start`; a page that cannot be reached is a failure, never a page quietly not looked at.
func _press(n: Node, start: String) -> void:
	var b := _find(n, start)
	ok(b != null, "%s there is a '%s' button" % [pass_name, start])
	if b != null:
		b.pressed.emit()


## Every tab of every town's shops, each shop once, at an hour it is open.
func _shops() -> void:
	var seen: Array = []
	for l in GameData.world["locations"]:
		d.world.visit(str(l["id"]))
		var tabs: Array = GameItems.shops_here(d) + GameShops.here(d) + ["gear"]
		if tabs.all(func(t): return t in seen):
			continue
		var p: Control = load("res://ui/play/shop_panel.gd").new()
		p.dynasty = d
		p.on_change = func(): pass
		if as_panes:
			p.set_meta("pane", "shop_panel")
		app.current.add_child(p)
		await _frames(3)
		for t in tabs:
			if t in seen:
				continue
			seen.append(t)
			if GameShops.is_shop(t):
				var h: Array = GameShops.def(t)["hours"]
				d.world_seconds = fposmod((float(h[0]) + float(h[1])) / 48.0 - float(GameDay.setting("start_phase")), 1.0) * float(GameDay.setting("day_seconds"))
				ok(GameShops.is_open(d, t), "%s %s is open" % [pass_name, t])
			p._show(t)
			await _frames(2)
			ok(p.tab == t, "%s the %s tab opens" % [pass_name, t])
			await _probe(p, "shop_panel.gd", "shop " + str(t))
		p.queue_free()
		await _frames(1)
	var missed: Array = GameShops.ids().filter(func(id): return id not in seen)
	ok(missed.is_empty(), "%s every shop was looked at: missed %s" % [pass_name, str(missed)])
	d.world.visit("kingshold")


func _game(cls: String = "warrior", level: int = 32, seed_val: int = 77) -> void:
	app.new_game("Tess", cls, "faetouched", seed_val, "human")
	d = app.dynasty
	d.pending_event = {}
	d.heir.level = level
	d.heir.gold = 5000
	d.world.visit("kingshold")
	for id in ["bren_cask", "sister_oriel"]:
		d.party.members.append({"id": id, "name": GameParty.def(id)["name"], "hp": 1, "mp": 0, "level": level, "gen": 1,
			"due": 0.0, "battles": 0, "hired_gen": 1, "diseases": []})
		d.party.history[id] = {"name": GameParty.def(id)["name"], "status": "serving", "gen": 1, "first_gen": 1, "battles": 0,
			"fallen": [], "line": 0, "past": [], "born": d.world.year - 30.0, "rolled": d.world.year}
	d.party.rest(d)
	d.heir.full_heal()
	for id in GameFeats.ids():
		if GameFeats.requirement_block(d.heir, id) == "" and d.heir.equipped_feats.size() < GameFeats.slots(d.heir):
			d.heir.known_feats.append(id)
			d.heir.equipped_feats.append(id)
	d.heir.inventory.append_array(["nightshade_oil", "plague_vial"])
	GameDisease.infect(d.heir, "rat_plague", "corpse", 1)
	d.heir.age = maxf(d.heir.age, d.heir.family_min_age())
	d.found_family()
	d.heir.traits.append("cursed")
	app.show_state()


func _pass(p: Array) -> void:
	pass_name = p[0]
	hc = p[4]
	UiSettings.set_access("plain_font", p.size() > 7)
	as_panes = p[6]
	UiSettings.force_mobile = 1 if p[2] else 0
	UiSettings.force_touch = 1 if p[2] else 0
	UiSettings.set_access("high_contrast", hc)
	UiSettings.set_access("colour_blind", str(p[5]) != "")
	if str(p[5]) != "":
		ok(UiSettings.set_palette(p[5]) and UiSettings.palette() == p[5], "%s wears the %s colours" % [pass_name, p[5]])
	UiSettings.set_access("reduced_motion", true)
	UiSettings.set_intro_seen(true)   # (the story is opened as a window of its own, not under the others)
	UiSettings.scale = p[3]
	root.size = p[1]
	UiSettings.apply(root)
	app = GameApp.new()
	root.add_child(app)
	await _frames(3)
	_game()
	await _frames(3)
	await _town_windows()
	await _family_windows()
	await _travel_windows()
	await _house_of_deeds()
	if not as_panes:
		await _kingdom_windows()
		await _menus()
		await _fight()
		await _ends()
		await _small()
	else:
		await _kingdom_windows()
	app.queue_free()
	await _frames(2)
	UiSettings.set_access("high_contrast", false)
	UiSettings.set_access("colour_blind", false)
	UiSettings.set_access("plain_font", false)
	UiSettings.force_touch = -1
	UiSettings.force_mobile = -1


## A place to fish from: the first bank of a lake across the home world.
func _bank(house: GameDynasty) -> Dictionary:
	var n := GameWorldGen.home_size()
	for z in range(2, n - 2, 2):
		for x in range(2, n - 2, 2):
			if GameWorldGen.body_at(house.seed_value, x, z) == "":
				var sp := GameFishing.spot(house, x, z)
				if not sp.is_empty() and str(sp["body"]) == "lake":
					return sp
	return {}


func _town_windows() -> void:
	await _shops()
	await _open("shop_panel.gd", {"gear_only": true}, "gear")
	await _open("tavern_panel.gd")
	await _open("tavern_panel.gd", {}, "companion tree", func(s: Control):
		_press(s, "Skill tree"))
	await _open("board_panel.gd")
	await _open("feats_panel.gd")
	await _open("skill_tree_panel.gd")
	d.heir.tree_points = 12
	await _open("skill_tree_panel.gd", {}, "skill tree with points", func(s: Control):
		var ids: Array = s.boxes.keys()
		if not ids.is_empty():
			(s.boxes[ids[0]] as Button).pressed.emit())
	d.heir.inventory.append_array(["iron_sword", "leather_armor", "satchel"])
	for id in ["iron", "oak", "stone", "leather", "steel"]:
		GameCraft.add_material(d, id, 50)
	await _open("craft_panel.gd")
	await _open("heirloom_panel.gd")
	await _open("trials_panel.gd")
	await _open("looks_panel.gd")
	await _open("house_panel.gd")
	await _open("goals_panel.gd")
	await _open("talk_panel.gd", {"who": {"id": "g1", "job_id": "gate_guard", "job": "Gate guard", "work": "gate", "race": "human", "scale": 1.0, "creature": "", "place": "hearthmere", "gate": "hearthmere/gate_n",
		"asleep": false}, "first": "Fine steel, if you have the gold."})


func _family_windows() -> void:
	d.rivals = [{"name": "Edda Vale", "race_id": "human", "class_id": "warrior", "gen": d.gen, "grudge": 0.3}]
	await _open("hall_panel.gd")
	await _open("bloodline_panel.gd")
	await _inheritance()
	if d.heir.spouse != null:
		await _open("family_scene.gd")
	d.house[GameHouse.RANCH] = maxi(1, int(d.house.get(GameHouse.RANCH, 0)))
	var steed := GameRoster.add(d, "horse", "Rook")
	steed["age"] = GameRanch.adult_at(steed)
	steed["stage"] = "adult"
	steed["mood"] = 80
	d.journal.append("Tess fought a wolf by the river.")
	await _open("chronicle_panel.gd")
	d.roster.erase(steed)
	var kept := [d.heir.spouse, d.heir.family_founded]
	d.heir.spouse = null
	d.heir.family_founded = false
	await _open("mate_panel.gd")
	d.heir.spouse = kept[0]
	d.heir.family_founded = kept[1]


## Who inherits (GameHeirship): a dispute and a branch at feud at the top of the Bloodline panel, then a child dealt with.
func _inheritance() -> void:
	var kept := [d.bloodline.duplicate(true), d.heir.children.duplicate()]
	d.heir.children = []
	for i in 2:
		var c := GameHeir.new()
		c.id = 900 + i
		c.name = ["Mira", "Corin"][i]
		c.surname = d.dynasty_name
		c.race_id = d.heir.race_id
		c.class_id = "warrior"
		d.heir.children.append(c)
	var who := {"name": "Edda Vale", "race_id": "human", "class_id": "warrior"}
	d.bloodline["drama"] = {"open": true, "since": 0, "kids": [{"id": 900, "born": -40}, {"id": 901, "born": -38}],
		"dispute": who.merged({"kid": false, "speaker": "", "sore": 70, "gap": 0, "voices": [{"name": "Wynn", "for": true}], "until": 90, "refused": false}),
		"branches": [who.merged({"gen": d.gen, "since": 1, "mood": "feud", "wins": 0, "raids": 1, "raid": 90, "seat": "Low Mill"})]}
	await _open("bloodline_panel.gd", {}, "a disputed inheritance")
	d.bloodline["drama"].erase("dispute")
	await _open("bloodline_panel.gd", {"_deal": 900}, "a child dealt with")
	d.bloodline = kept[0]
	d.heir.children = kept[1]


func _travel_windows() -> void:
	await _open("map_panel.gd", {"on_travel": func(_to): pass})
	await _open("world_map_panel.gd")
	await _open("world_map_panel.gd", {}, "world map card", func(w: Control): w.select("kingshold"))
	GameEvents.begin(d, "elven_wardens")
	await _open("event_panel.gd")
	GameEvents.dismiss(d)
	d.pending_event = {}
	d.loot = {"foes": [{"name": "Wolf", "id": "wolf", "carries": [{"disease": "camp_cough", "chance": 0.2}]}], "gold": 12, "item_chance": 0.2, "rate": 1.0}
	await _open("loot_panel.gd")
	d.loot = {}
	var sb := GameSandbox.start(d)
	await _open("gate_panel.gd", {"sandbox": sb, "gate": GameGates.ids()[0]})
	await _open("airship_panel.gd", {"sandbox": sb, "town": "kingshold"})
	await _open("boat_panel.gd", {"sandbox": sb})
	await _open("farm_panel.gd", {"farm": GameFarmland.make_id("hearthmere", "crops")}, "a farm")
	for who in ["hold_warden", "hold_trader", "camp_keeper", "still_speaker", "still_trader"]:
		await _open("under_panel.gd", {"folk": who}, "somebody of the underworld: " + who)
	var below := GameSandbox.start(d)
	GameUnderworld.set_down(below, "underground", GameUnderLand.spot(d.seed_value, "underground", "way", "stair")["at"])
	await _open("under_map_panel.gd", {"sb": below}, "the map of the underworld")
	d.under = {}
	for i in 16:   # (Harvest Home comes round)
		if GameTownLife.festival_on(d, "hearthmere").is_empty():
			d.world_seconds = float(GameDay.setting("day_seconds")) * (float(i) + fposmod(0.7 - float(GameDay.setting("start_phase")), 1.0))
	for act in ["", "stone", "cook", "tale", "stall"]:
		await _open("festival_panel.gd", {"place": "hearthmere", "act": act}, "a festival: " + act)
	d.world_seconds = 0.0
	await _open("room_panel.gd", {}, "the rooms guide")
	for id in GameRooms.data()["rooms"]:
		await _open("room_panel.gd", {"room": id}, "a room: " + id)
	var bank := _bank(d)
	ok(not bank.is_empty(), "a bank to fish from was found")
	await _open("fishing_panel.gd", {"spot": bank})
	await _open("spell_panel.gd", {"sandbox": sb})
	var trader := {}
	for area in ["elderglade", "greenvale", "whisperwood", "mirefen"]:
		var a := GameWorldGen.anchor(area)
		for r in range(0, 90, 6):
			for ang in 16:
				if trader.is_empty():
					for lm in GameWildsSites.within(d, int(a["x"]) + int(round(cos(float(ang) / 16.0 * TAU) * r)), int(a["z"]) + int(round(sin(float(ang) / 16.0 * TAU) * r)), 14.0):
						if GameWildsTrade.is_trader(lm):
							trader = lm
	if not trader.is_empty():
		await _open("merchant_panel.gd", {"landmark": trader})
		d.heir.gold = 0
		await _open("merchant_panel.gd", {"landmark": trader}, "merchant, no gold")
		d.heir.gold = 5000
	for f in ["pack_pane.gd", "figure_pane.gd", "status_pane.gd", "journal_pane.gd", "minimap_pane.gd"]:
		if as_panes or f in ["pack_pane.gd", "figure_pane.gd", "journal_pane.gd", "status_pane.gd"]:
			var more := {"sandbox": sb} if f == "minimap_pane.gd" else {}
			await _open(f, more)


func _house_of_deeds() -> void:
	for f in ["life_panel.gd", "saga_panel.gd", "war_panel.gd", "legacy_panel.gd", "photo_panel.gd", "ng_plus_panel.gd", "age_end_panel.gd", "frontier_panel.gd", "beasts_panel.gd",
			"estate_panel.gd", "council_panel.gd", "realms_panel.gd", "lesson_panel.gd"]:
		await _open(f)
	await _open("lesson_panel.gd", {"lesson_id": str(GameLessons.data()["lessons"][0]["id"])}, "a lesson")
	d.creative = GameCreative.preset()
	await _open("creative_panel.gd")
	d.creative = {}
	await _open("hard_mode_panel.gd")
	await _open("creative_mode_panel.gd")
	await _open("challenge_panel.gd")
	await _open("mods_panel.gd", {"app": app})


func _kingdom_windows() -> void:
	var keep := {"kingdom": d.kingdom.duplicate(true), "gen": d.kingdom_gen, "gold": d.heir.gold, "age": d.heir.age, "year": d.world.year}
	await _open("kingdom_panel.gd", {}, "kingdom, none")
	d.heir.gold = 100000
	d.heir.age = 30.0
	d.world.year = 40.0
	d.kingdom_gen = GameKingdom.CURRENT
	d.kingdom = {}
	for id in ["ironford", "hearthmere"]:
		var t := GameKingdom.town(d, id)
		GameKingdom._put(d, "holdings", GameKingdom.holdings(d) + [{"id": id, "kind": "town", "name": t["name"], "x": t["x"], "z": t["z"], "arch": t["arch"], "since": 12, "paid": 300, "homes": 10,
			"order": 60 if id == "hearthmere" else 14, "low": 0 if id == "hearthmere" else 1, "tax": "fair", "share": 0, "chest": 100, "feast": -1}])
	d.world.visited.append_array(["brinehaven", "kingshold"].filter(func(i): return i not in d.world.visited))
	GameWatch._write(GameKingdom.holding(d, "hearthmere"), {"n": 7, "grade": 1, "paid": 2, "captain": 28, "lost": -1})
	GameWatch._put_threat(d, "ironford", "bandits", "", 110, 40, -1, -1)
	GameLeague._open(d, "brinehaven").merge({"kind": "ally", "bond": 80}, true)
	GameLeague._open(d, "kingshold").merge({"kind": "ally", "bond": 90}, true)
	d.house_goals["done"] = {"rule_ironford": {"gen": 1, "year": 1, "heir": "Tess", "mult": 1.0}}
	for deal in ["", "brinehaven", "?"]:
		await _open("kingdom_panel.gd", {"_deal": deal, "place": "ironford"}, "kingdom " + deal.replace("?", "others"))
	for id in ["ironford", "hearthmere"]:
		await _open("kingdom_panel.gd", {"_open": id, "place": id}, "kingdom card " + id)
	await _open("kingdom_panel.gd", {"place": "hearthmere", "_deal": "crown", "crown": {"name": GameCrown.default_name(d), "capital": "ironford", "law": "roads"}}, "kingdom crown plan")
	var third := GameKingdom.town(d, "brinehaven")
	GameKingdom._put(d, "holdings", GameKingdom.holdings(d) + [{"id": "brinehaven", "kind": "town", "name": third["name"], "x": third["x"], "z": third["z"], "arch": third["arch"], "since": 0, "paid": 300, "homes": 10,
		"order": 60, "low": 0, "tax": "fair", "share": 0, "chest": 100, "feast": -1}])
	GameKingdom.holding(d, "ironford")["order"] = 60
	var crowned := GameCrown.raise(d, "Northmark", "ironford", "roads")
	ok(GameCrown.crowned(d), "%s the crown is raised: %s" % [pass_name, str(crowned)])
	if GameCrown.crowned(d):
		d.kingdom["crown"]["law_gen"] = 0
		for deal in ["law", "post:hearthmere"]:
			await _open("kingdom_panel.gd", {"place": "hearthmere", "_deal": deal}, "kingdom " + deal)
		await _open("coronation_scene.gd")
	d.kingdom = keep["kingdom"]
	d.kingdom_gen = keep["gen"]
	d.heir.gold = keep["gold"]
	d.heir.age = keep["age"]
	d.world.year = keep["year"]


func _menus() -> void:
	var om: Control = app.open_menu()
	await _frames(3)
	for id in om.pages.keys():
		om._select(id)
		await _probe(om, "menu_panel.gd", "menu " + str(id))
	om.queue_free()
	await _open_plain("controls_panel.gd", {})
	await _open_plain("about_panel.gd", {})
	await _open("licences_panel.gd", {}, "the licences")
	await _open("world_opening.gd", {"app": app}, "the loading screen")   # (held still with the screen it stands on, so it takes no step)
	await _open("loading_cover.gd", {"_until": func(): return false}, "the loading screen over a far jump")   # (waiting, so it stays)
	await _open_plain("report_panel.gd", {"app": app})
	await _open_plain("slots_panel.gd", {"app": app, "screen": app.current})
	await _open_plain("title_ask.gd", {"title": "Delete a saved game", "question": "Delete House Ashford, generation 7?", "keep": "Keep it", "yes": "Delete it"})
	await _open_plain("title_ask.gd", {"title": "Which game makes room?", "question": "Every slot holds a game.", "keep": "Back", "yes": "Replace", "choices": [[1, "Slot 1: House Ashford, gen 7.", "Last played yesterday."], [2, "Slot 2: damaged, cannot be read", ""]]})
	await _open_plain("pause_panel.gd", {"app": app, "screen": app.current})


func _open_plain(file: String, props: Dictionary) -> void:
	var p: Control = load("res://ui/play/" + file).new()
	for k in props:
		p.set(k, props[k])
	app.current.add_child(p)
	await _frames(3)
	await _probe(p, file)
	p.queue_free()
	await _frames(1)


func _fight() -> void:
	_game("mage", 40, 12)
	await _open("spell_panel.gd", {"sandbox": GameSandbox.start(d)}, "spells of a mage")
	for i in 200:
		d.start_hunt("hunt_hard")
		if d.battle.enemies.size() >= 3:
			break
		d.battle = null
	d.auto_battle = false
	app.show_state()
	await _frames(4)
	var bv: Control = app.current
	bv.set_auto(false)
	await _frames(2)
	for row in [["_open_feats", "feat_list", "_close_feats"], ["_open_spells", "spell_list", "_close_spells"], ["_open_skills", "skill_list", "_close_skills"], ["_open_poisons", "poison_list", "_close_poisons"]]:
		bv.call(row[0])
		await _frames(4)
		if row[1] in bv and bv.get(row[1]) != null:
			await _probe(bv.get(row[1]), "battle_view.gd", "battle " + row[1])
			bv.call(row[2])
			await _frames(1)
		else:
			ok(row[0] in ["_open_skills", "_open_poisons"], "%s opens a list" % row[0])
	bv.b.result = "victory"   # the end of the fight, with bodies to search and a sickness on one of them
	bv._show_result()
	await _frames(6)
	ok(bv.result_overlay != null, "%s the fight has a result" % pass_name)
	if bv.result_overlay != null:
		await _probe(bv.result_overlay, "battle_view.gd", "battle result")
	d.battle = null
	d.loot = {}
	app.show_state()
	await _frames(2)


func _ends() -> void:
	_game()
	d.retire()
	app.show_state()
	await _frames(4)
	app.current._carry()
	await _frames(4)
	if d.candidates.size() > 1:
		await _open("compare_panel.gd")
	else:
		d.candidates = [d.heir, d.heir]
		await _open("compare_panel.gd")
		d.candidates = []
	# the twins' question of the succession screen, whose host has no script of its own
	var ask := Control.new()
	app.current.add_child(ask)
	var v := Kit.overlay(ask, GameBloodline.text("twin_title"))
	v.add_child(Kit.label("Two were born that night.", 16))
	v.add_child(Kit.button("Mira", func(): pass, Vector2(0, 44)))
	await _probe(ask, "succession_screen.gd", "twins")
	ok(_find(ask, "Mira").get_meta("skin_button_face", "") == "parch", "%s a window over a dressed screen dresses itself" % pass_name)
	ask.queue_free()
	await _frames(1)


## The small things drawn over a screen: each a plate or a small scroll with words that read.
func _small() -> void:
	_game()
	await _frames(2)
	var tip := TutorialTip.make({"text": "Go to the gate and look about.", "id": "x"}, 400.0, func(): pass)
	app.current.add_child(tip)
	await _probe(tip, "tutorial_tip.gd", "tutorial tip", false)
	ok(_face(tip.get_theme_stylebox("panel")) == UiSkin.pal("parch"), "%s the tip strip is parchment" % pass_name)
	tip.queue_free()
	var bar: Control = PadHintBar.new()
	app.current.add_child(bar)
	bar._build("sandbox", "xbox")
	bar.visible = true
	await _frames(2)
	for b in bar.find_children("*", "PanelContainer", true, false):
		ok(_face(b.get_theme_stylebox("panel")) == UiSkin.pal("parch"), "%s a pad hint's badge is a parchment plate" % pass_name)
		_read(b, "pad hints")
	await _picture("pad hints")
	bar.queue_free()
	var t := Toast.attach(app.current)
	for kind in ["news", "good", "bad"]:
		t.say("The town is pleased (%s)." % kind, kind)
	await _probe(t, "toast.gd", "toast", false)
	t.queue_free()
	var card: Control = LessonOffer.new()
	card.lesson = GameLessons.data()["lessons"][0]
	card.screen = app.current
	app.add_child(card)
	await _frames(2)
	if is_instance_valid(card):
		card._show(true)
		card.position = Vector2(12, 12)
		card.set_process(false)
		await _probe(card, "lesson_offer.gd", "lesson offer")
		card.queue_free()
	await _frames(1)
