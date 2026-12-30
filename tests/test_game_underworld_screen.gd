## The underworld on the sandbox screen, in 2.5D (ui/play/world3d_under.gd) and from above (under_flat.gd): the pictures' data; the ground round the
## heir drawn in blocks that come and go as they walk and are the same light in both views; what is gathered goes from the picture; clicks find
## ground and walk; the figures below and their light; the Map button's map, the people's panel and the small map, also at a phone's size and
## with keys only; and that looking changes nothing. Prints how long the blocks take.
## Run: godot --headless --path . -s res://tests/test_game_underworld_screen.gd
extends SceneTree

const SandboxScreen := preload("res://ui/play/sandbox_screen.gd")
const GraphicsSettings := preload("res://ui/play/graphics_settings.gd")
const UiSettings := preload("res://ui/play/ui_settings.gd")
const Under := preload("res://ui/play/world3d_under.gd")
const BattleStage3D := preload("res://ui/play/battle_stage3d.gd")
const SoundScape := preload("res://ui/play/sound_scape.gd")
const L := preload("res://core/game/game_under_land.gd")
const U := preload("res://core/game/game_underworld.gd")

var fails := 0
var checks := 0
var app: Node
var screen: Control
var d: GameDynasty


class FakeApp extends Node:
	var dynasty: GameDynasty

	func show_state() -> void:
		pass


func ok(cond: bool, what: String) -> void:
	checks += 1
	if not cond:
		fails += 1
		print("FAIL: ", what)


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	GameData.load_all()
	root.size = Vector2i(1280, 720)
	ok(UnderArt.validate().is_empty(), "the pictures' data is sound: %s" % str(UnderArt.validate()))
	test_pictures()
	test_light()
	for view in ["25d", "top"]:
		GraphicsSettings.set_world_view(view)
		await test_walk(view)
		await test_gather(view)
	GraphicsSettings.set_world_view("25d")
	await test_clicks()
	await test_folk_panel()
	await test_map_panel()
	await test_small_map()
	await test_phone()
	test_validator()
	print("underworld screen tests: %d checks, %d failures" % [checks, fails])
	quit(1 if fails > 0 else 0)


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _open(view: String = "") -> void:
	if view != "":
		GraphicsSettings.set_world_view(view)
	d = GameDynasty.new_game(21, "Tess", "warrior", "faetouched", "human")
	d.pending_event = {}
	d.heir.gold = 5000
	app = FakeApp.new()
	app.dynasty = d
	root.add_child(app)
	screen = SandboxScreen.new()
	screen.app = app
	app.add_child(screen)
	screen.size = Vector2(root.size)
	await _frames(2)
	screen.sb.creatures.clear()


func _close() -> void:
	app.queue_free()
	await _frames(2)


## Puts the heir beside a spot of the underworld with nothing hunting them.
func _put(band: String, kind: String, id: String) -> void:
	var at: Vector2i = L.spot(d.seed_value, band, kind, id)["at"]
	if kind != "way":
		for a in L.SIDES:
			if L.walkable(str(L.block_cells(d.seed_value, band, L.block_at(at.x + a.x, at.y + a.y)).get(GameInterior.key(at.x + a.x, at.y + a.y), ""))):
				at += a
				break
	U.set_down(screen.sb, band, at)
	screen.sb.denizens = []
	screen.sb.companions = []


func _art() -> Node:
	return screen.view3d.room if screen.in_3d() else screen.under_flat


# ---------------------------------------------------------------- the pictures

func test_pictures() -> void:
	var size := UnderArt.texture().get_size()
	ok(size.x <= 1024 and size.y <= 2048, "one texture, small enough for a phone: %s" % str(size))
	for land in L.data()["lands"]:
		for n in UnderArt.GROUNDS:
			ok(UnderArt.rect("ground_%s_%d" % [land, n]).size == Vector2(16, 16), "%s has its ground %d" % [land, n])
	for sv in [3, 21]:
		for band in L.bands():
			var lay := L.layout(sv, band)
			var bare := {}
			for s in lay["spots"]:
				if str(s["kind"]) in ["way", "node", "mark", "thing"]:
					var at: Vector2i = s["at"]
					var kind := str(L.block_cells(sv, band, L.block_at(at.x, at.y)).get(GameInterior.key(at.x, at.y), ""))
					var pic := UnderArt.thing_on(kind, at.x, at.y, lay["by_at"].get(at, {}))
					if pic == "" or UnderArt.rect(pic).size.x < 8.0:
						bare["%s %s" % [s["kind"], s["id"]]] = kind
			ok(bare.is_empty(), "everything to use in %s has a picture: %s" % [band, str(bare)])


func test_light() -> void:
	var lay := L.layout(21, "underground")
	var by := {}
	for c in lay["caverns"]:
		by[str(c["land"])] = UnderArt.glow_at(21, "underground", int(c["c"].x), int(c["c"].y))
	ok(by["hold"].get_luminance() > by["fungus"].get_luminance() and by["fungus"].get_luminance() > by["halls"].get_luminance(), "the hold is brighter than the fungus woods, and they than the bare halls")
	var b := L.block_at(int(lay["caverns"][0]["c"].x), int(lay["caverns"][0]["c"].y))
	var n := int(L.setting("block"))
	var here := UnderArt.corners(21, "underground", b)
	var east := UnderArt.corners(21, "underground", b + Vector2i(1, 0))
	var same := true
	for z in n + 1:
		same = same and here[z * (n + 1) + n].is_equal_approx(east[z * (n + 1)])
	ok(same, "no seam between two blocks: their shared edge has one light")
	ok(UnderArt.lamp_at(0.0) == 1.0 and UnderArt.lamp_at(UnderArt.lamp_reach(0.0) + 0.1) == 0.0 and UnderArt.lamp_at(8.5, 4.0) > UnderArt.lamp_at(8.5), "the lamp reaches as far as it does, and farther with a light spell")
	var dark := UnderArt.lit(Color(0, 0, 0), 99.0, 0.0)
	ok(dark.r > 0.05 and dark.r < 0.5, "it is dark beyond it, and not black")


# ---------------------------------------------------------------- both views

func test_walk(view: String) -> void:
	await _open(view)
	_put("underground", "way", "stair")
	await _frames(3)
	ok(screen.in_3d() == (view == "25d"), "%s: the view that is set is the one shown" % view)
	var art := _art()
	if view == "25d":
		ok(art.get_script() == Under, "25d: the ground is the underworld's own")
	else:
		ok(screen.under_flat.visible and not screen.tile_view.visible, "top: the ground is the underworld's own")
	var side := int(L.setting("radius_blocks")) * 2 + 1
	ok(art.blocks.size() == side * side, "%s: %d blocks round the heir at once" % [view, art.blocks.size()])
	var most := 0
	var lay := L.layout(d.seed_value, "underground")
	var before := JSON.stringify([d.under, d.rng.state, d.heir.gold, d.world.year])
	await _frames(6)
	ok(JSON.stringify([d.under, d.rng.state, d.heir.gold, d.world.year]) == before, "%s: looking changes nothing" % view)
	art.made_ms = 0.0
	for c in (lay["caverns"] as Array).slice(0, 5):
		screen.sb.heir = Vector2i(c["c"])
		U.arrive(screen.sb)
		screen.sb.denizens = []
		screen.sb.companions = []
		for i in 14:
			await process_frame
			most = maxi(most, art.blocks.size())
		ok(art.blocks.has(L.block_at(screen.sb.heir.x, screen.sb.heir.y)), "%s: the ground of %s is there" % [view, c["name"]])
	ok(most <= side * side, "%s: far blocks are let go (%d at most)" % [view, most])
	print("  %s: the longest block took %.1f ms" % [view, art.made_ms])
	ok(art.made_ms < 250.0, "%s: a block is made in no time to speak of" % view)
	# back up: the view of the open world is as it was
	_put("underground", "way", "stair")
	await _frames(2)
	screen._use()
	await _frames(3)
	ok(not U.here(screen.sb) and not screen.under_flat.visible, "%s: up the stair the dungeon is drawn again" % view)
	ok(screen.under_flat.blocks.is_empty() or view == "25d", "%s: and nothing of the ground below is kept" % view)
	await _close()


func test_gather(view: String) -> void:
	await _open(view)
	var lay := L.layout(d.seed_value, "underground")
	var node: Dictionary = (lay["spots"] as Array).filter(func(s): return str(s["kind"]) == "node")[0]
	var at: Vector2i = node["at"]
	for a in L.SIDES:
		if L.walkable(str(L.block_cells(d.seed_value, "underground", L.block_at(at.x + a.x, at.y + a.y)).get(GameInterior.key(at.x + a.x, at.y + a.y), ""))):
			U.set_down(screen.sb, "underground", at + a)
			break
	screen.sb.denizens = []
	await _frames(3)
	var art := _art()
	var b := L.block_at(at.x, at.y)
	var shown: Node = art.blocks[b]["mesh"]
	if view == "top":
		ok(screen.under_flat.standing(Rect2(Vector2(at) - Vector2(1, 1), Vector2(3, 3))).any(func(t): return t[2][2] == at), "top: it stands there")
	else:
		ok(not screen.view3d.solids_at(at.x, at.y).is_empty(), "25d: it stands there")
	screen._use()
	screen.sb.denizens = []
	await _frames(3)
	ok(U.marked(d, "g", "underground", str(node["key"])), "%s: it is gathered: %s" % [view, screen.last_line])
	ok(not is_instance_valid(shown) and art.blocks.has(b), "%s: and its block is drawn anew" % view)
	if view == "top":
		ok(not screen.under_flat.standing(Rect2(Vector2(at) - Vector2(1, 1), Vector2(3, 3))).any(func(t): return t[2][2] == at), "top: without it")
	else:
		ok(screen.view3d.solids_at(at.x, at.y).is_empty(), "25d: without it")
	await _close()


func test_clicks() -> void:
	await _open("25d")
	_put("underground", "folk", "camp_keeper")
	await _frames(3)
	var v = screen.view3d
	var hit: Vector2i = v.pick(v.project(float(screen.sb.heir.x) + 0.5, float(screen.sb.heir.y) + 0.5, 0.0))
	ok(hit == screen.sb.heir, "a click under the heir finds their tile: %s at %s" % [hit, screen.sb.heir])
	ok(screen._last_figures.any(func(f): return str(f["key"]) == "dcamp_keeper"), "the camp's keeper is drawn")
	ok(not screen._last_figures.any(func(f): return str(f["key"]) == "dhold_warden"), "and nobody of the hold, far off")
	ok(screen._ground_at(screen.sb.heir) == "dungeon", "steps sound of stone")
	ok(bool(SoundScape.context(d, screen.sb)["dungeon"]), "and the deep has its sound")
	ok(BattleStage3D.land_at(d, screen.sb.heir.x, screen.sb.heir.y, screen.sb.space) != "", "a fight there has a cave behind it")
	var bounds: Rect2 = screen.camera.bounds_for(screen.sb.space, screen.sb.interior)
	ok(bounds.size == Vector2(L.size("underground")), "the view may look over the whole band")
	screen.camera.turns = 1
	for i in 300:
		await process_frame
		if v.quarter == 1 and not v.turning():
			break
	await _frames(2)
	var open: Vector2i = screen.sb.heir   # (a tile with nothing between it and the camera: what stands there takes the click)
	for r in 8:
		for t in [open + Vector2i(r, 0), open + Vector2i(0, r), open - Vector2i(r, 0), open - Vector2i(0, r)]:
			if range(1, 4).all(func(i): return v.solids_at(t.x + v.camera_side().x * i, t.y + v.camera_side().y * i).is_empty() and v.solids_at(t.x + v.camera_side().x * i, t.y).is_empty() and v.solids_at(t.x, t.y + v.camera_side().y * i).is_empty()):
				open = t
	ok(v.quarter == 1 and v.room.blocks.size() > 0 and v.pick(v.project(float(open.x) + 0.5, float(open.y) + 0.5, 0.0)) == open, "turned, it is drawn anew and clicks still fit")
	await _close()


# ---------------------------------------------------------------- the panels

func _panel(file: String) -> Control:
	for c in screen.get_children():
		if c.get_script() != null and str(c.get_script().resource_path).ends_with(file) and not c.is_queued_for_deletion():
			return c
	return null


func test_folk_panel() -> void:
	await _open("25d")
	_put("underground", "folk", "hold_trader")
	await _frames(2)
	screen._use()
	await _frames(3)
	var p := _panel("under_panel.gd")
	ok(p != null and screen._modal_open(), "Use beside somebody opens their panel, and the world waits")
	var buy: Button = p.find_child("Do_buy_0", true, false)
	var g := d.heir.gold
	ok(buy != null and not buy.disabled, "the trader sells")
	buy.pressed.emit()
	await _frames(3)
	ok(d.heir.gold < g and p.find_child("Told", true, false) != null, "and says what was bought")
	ok(p.find_children("*", "Button", true, false).filter(func(b): return (b as Button).is_visible_in_tree() and str(b.name).begins_with("Do_")).all(func(b): return b.size.y >= 44.0 and b.focus_mode == Control.FOCUS_ALL), "its keys fit a finger and take a controller's focus")
	p.queue_free()
	await _close()


func test_map_panel() -> void:
	await _open("25d")
	for c in L.layout(d.seed_value, "deep")["caverns"].slice(0, 3):
		U.set_down(screen.sb, "deep", Vector2i(c["c"]))
	_put("underground", "folk", "hold_trader")
	await _frames(2)
	screen._open_world_map()
	await _frames(5)
	var p := _panel("under_map_panel.gd")
	ok(p != null and _panel("world_map_panel.gd") == null, "Map below opens the map of the underworld")
	var img := UnderArt.map_image(d, "underground")
	var me: Vector2i = screen.sb.heir
	ok(img.get_size() == L.size("underground") and img.get_pixel(me.x, me.y).a > 0.9, "the ground the heir stands on is on it")
	var hidden := 0
	for c in L.layout(d.seed_value, "underground")["caverns"]:
		if not U.found(d, "c:underground:%d" % int(c["i"])) and img.get_pixel(int(c["c"].x), int(c["c"].y)).a < 0.1:
			hidden += 1
	ok(hidden >= 8, "and what nobody has walked near is not (%d caverns)" % hidden)
	ok(UnderArt.map_marks(d, "underground").any(func(m): return str(m["id"]) == "hold_trader") and not UnderArt.map_marks(d, "underground").any(func(m): return str(m["id"]) == "camp_keeper"), "people are marked where they were found")
	var deep: Button = p.find_child("Band_deep", true, false)
	ok(deep != null and not deep.disabled, "a band the house has seen can be looked at")
	deep.pressed.emit()
	await _frames(4)
	ok(p.band == "deep" and p.find_child("Picture", true, false) != null, "and is")
	p.queue_free()
	await _frames(2)
	await _close()


func test_small_map() -> void:
	await _open("25d")
	_put("underground", "way", "stair")
	screen._refresh_panes()
	await _frames(2)
	var pane: Control = null
	for c in screen.find_children("*", "Control", true, false):
		if c.get_script() != null and str(c.get_script().resource_path).ends_with("minimap_pane.gd"):
			pane = c
	if pane == null:
		pane = load("res://ui/play/minimap_pane.gd").new()
		pane.dynasty = d
		pane.sb = screen.sb
		screen.add_child(pane)
		await _frames(2)
	pane.refresh()
	ok(pane._image.texture != null and str(pane._note.text) == str(U.cavern(screen.sb)["name"]), "the small map shows the ground below and its name: %s" % pane._note.text)
	await _close()


func test_phone() -> void:
	root.size = Vector2i(844, 390)
	UiSettings.set_touch_layout("on")
	for view in ["25d", "top"]:
		await _open(view)
		_put("underground", "folk", "camp_keeper")
		await _frames(3)
		screen.queue_redraw()
		await _frames(2)
		screen._use()
		await _frames(4)
		var p := _panel("under_panel.gd")
		ok(p != null, "%s: the panel opens on a phone" % view)
		for b in p.find_children("*", "Button", true, false):
			ok((b as Button).get_global_rect().end.x <= p.get_global_rect().end.x + 0.5 and (b as Button).get_global_rect().position.x >= -0.5, "%s: %s is on the phone's screen" % [view, b.text])
		p.queue_free()
		await _frames(2)
		screen._open_world_map()
		await _frames(5)
		p = _panel("under_map_panel.gd")
		ok(p != null and p.get_global_rect().end.x <= screen.get_global_rect().end.x + 0.5, "%s: and so does the map" % view)
		p.queue_free()
		await _frames(1)
		await _close()
	UiSettings.set_touch_layout("auto")


func test_validator() -> void:
	var dat := UnderArt.data()
	var kept: Dictionary = dat.duplicate(true)
	dat["sprites"].erase("way_shaft")
	dat["things"].erase("tall_cap")
	dat["sprites"]["fire"]["rows"][3] = "#"
	ok(UnderArt.validate().size() >= 1, "a picture of the wrong size is found")
	dat["sprites"]["fire"] = kept["sprites"]["fire"]
	ok(UnderArt.validate().size() >= 2, "and so is a missing one: %s" % str(UnderArt.validate()))
	UnderArt.reset()
	ok(UnderArt.validate().is_empty(), "and the data is put back")
