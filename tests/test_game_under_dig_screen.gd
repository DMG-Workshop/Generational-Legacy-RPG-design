## Digging and riding in the underworld on the sandbox screen, in 2.5D and from above, at a desktop's and a phone's size: Dig cuts the wall the heir
## faces, the block is drawn anew at the next frame with none missing meanwhile, the map and the small map show the tunnel, a click walks into
## it, the heir waits out the cut; ore is drawn in the rock; the mount and a companion's are under them and the menus speak of them.
## Run: godot --headless --path . -s res://tests/test_game_under_dig_screen.gd
extends SceneTree

const SandboxScreen := preload("res://ui/play/sandbox_screen.gd")
const GraphicsSettings := preload("res://ui/play/graphics_settings.gd")
const UiSettings := preload("res://ui/play/ui_settings.gd")
const L := preload("res://core/game/game_under_land.gd")
const U := preload("res://core/game/game_underworld.gd")
const G := preload("res://core/game/game_under_dig.gd")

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
	test_ore_pictures()
	for view in ["25d", "top"]:
		await test_dig(view)
		await test_riding(view)
	root.size = Vector2i(844, 390)
	UiSettings.set_touch_layout("on")
	for view in ["25d", "top"]:
		await test_dig(view)
	await test_phone_status()
	UiSettings.set_touch_layout("auto")
	print("under dig screen tests: %d checks, %d failures" % [checks, fails])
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


## Sets the heir before rock that can be dug `far` deep, near a cavern's middle. The way to the rock.
func _face(band: String, far: int) -> Vector2i:
	for c in L.layout(d.seed_value, band)["caverns"]:
		if str(c["settled"]) != "" or bool(c["lair"]):
			continue
		var mid := Vector2i(c["c"])
		for r in range(1, 20):
			for z in range(-r, r + 1):
				for x in range(-r, r + 1):
					var t := mid + Vector2i(x, z)
					if maxi(absi(x), absi(z)) != r or not L.walkable(G.kind_at(d, band, t.x, t.y)):
						continue
					for s in L.SIDES:
						if range(1, far + 1).all(func(n): return G._ground_why(d.seed_value, band, t + s * n) == "" and not L.walkable(G.kind_at(d, band, (t + s * n).x, (t + s * n).y))):
							U.set_down(screen.sb, band, t)
							_alone()
							return s
	return Vector2i.ZERO


func _alone() -> void:
	screen.sb.denizens = []


func test_ore_pictures() -> void:
	ok(UnderArt.validate().is_empty(), "the pictures' data is sound: %s" % str(UnderArt.validate()))
	for ore in G.data()["ore_colors"]:
		ok(UnderArt.uv("seam_" + str(ore)).size.x > 0.0, "%s has a picture in the rock" % ore)


func test_dig(view: String) -> void:
	await _open(view)
	screen.sb.companions = []
	var to := _face("underground", 3)
	await _frames(4)
	var art := _art()
	var count: int = art.blocks.size()
	UnderArt.map_image(d, "underground")
	for n in 3:
		var at: Vector2i = screen.sb.heir + to
		ok(not L.walkable(art._kind(at.x, at.y)), "%s: rock ahead" % view)
		var mesh: Node = art.blocks[L.block_at(at.x, at.y)]["mesh"]
		screen.facing_dir = to
		d.heir.hp = d.heir.max_hp()
		screen._dig()
		ok(screen.last_line != "" and L.walkable(G.kind_at(d, "underground", at.x, at.y)), "%s: Dig cuts it (%s)" % [view, screen.last_line])
		ok(screen._walk_wait > 0.0, "%s: which takes its time" % view)
		_alone()
		await process_frame
		await process_frame
		_alone()
		ok(L.walkable(art._kind(at.x, at.y)) and not is_instance_valid(mesh) and art.blocks.size() == count, "%s: the ground is drawn anew, and all of it is there (%d blocks of %d)" % [view, art.blocks.size(), count])
		var shown := UnderArt.map_image(d, "underground").get_pixel(at.x, at.y)
		var want := UnderArt.map_color(G.kind_at(d, "underground", at.x, at.y))
		ok(absf(shown.r - want.r) + absf(shown.g - want.g) + absf(shown.b - want.b) < 0.02 and shown.a > 0.9, "%s: and the map has it (%s, %s)" % [view, shown, want])
		screen._walk_wait = 0.0
		ok(bool(screen.sb.move(to.x, to.y)["ok"]), "%s: the heir walks in" % view)
		_alone()
	await _frames(3)
	_alone()
	var back: Vector2i = screen.sb.heir - to * 3
	ok(bool(screen.sb.set_route(back)["ok"]), "%s: and a click walks out" % view)
	if view == "25d":
		var fig: Array = screen._last_figures.filter(func(f): return str(f["key"]) == "heir")
		ok(fig.size() == 1, "25d: the heir is drawn in the tunnel")
	await _close()


func test_riding(view: String) -> void:
	await _open(view)
	d.party.members.append({"id": "bren_cask", "name": GameParty.def("bren_cask")["name"], "hp": 9999, "mp": 0, "level": 40, "gen": 1, "due": 0.0, "battles": 0, "hired_gen": 1, "diseases": []})
	for row in [["stoneback", "mounted", true], ["wolf", "rider", "bren_cask"]]:
		var e := GameRoster.add(d, row[0], "Rook")
		e["age"] = GameRanch.adult_at(e) - 0.1
		e["stage"] = "adult"
		e["mood"] = 80
		e[row[1]] = row[2]
	_face("underground", 3)
	await _frames(4)
	_alone()
	ok(str(screen._riding().get("species", "")) == "stoneback", "%s: the heir's mount is drawn below" % view)
	ok(str(screen._riding_of("bren_cask").get("species", "")) == "wolf", "%s: and the companion's" % view)
	if view == "25d":
		await _frames(2)
		var keys: Array = screen._last_figures.map(func(f): return str(f["key"]))
		ok("mount" in keys and "mpbren_cask" in keys, "25d: under them both (%s)" % str(keys))
	var me: Vector2 = screen.sb.heir_point()
	ok(screen.sb.thing_actions(screen.sb.name_at(me.x, me.y)).any(func(o): return str(o["id"]) == "dismount"), "%s: a click on the rider offers to get down" % view)
	d.roster[0]["species"] = "horse"
	ok(screen._riding().is_empty(), "%s: a horse is above and not drawn" % view)
	screen.queue_redraw()
	await _frames(2)
	# a beast that can be tamed has its place in the menu
	d.roster[0]["species"] = "stoneback"
	var a := GameBehaviour.new_agent(901, "stoneback", me.x + 1.0, me.y)
	a.merge({"key": "h_stoneback_1", "room": "floor", "boss": false, "level": 10, "wild": true})
	screen.sb.denizens = [a]
	var named: Dictionary = screen.sb.name_at(me.x + 1.0, me.y)
	ok(str(named.get("kind", "")) == "beast" and screen.sb.thing_actions(named).any(func(o): return str(o["id"]) == "tame"), "%s: a click on a stoneback offers to tame it" % view)
	screen._thing_act(named, "tame", Vector2i(floori(me.x + 1.0), floori(me.y)))
	ok(screen.last_line != "", "%s: and says what is wanted (%s)" % [view, screen.last_line])
	_alone()
	await _close()


func test_phone_status() -> void:
	await _open("25d")
	_face("underground", 3)
	var sv := d.seed_value
	var said := false
	var sz := L.size("underground")
	for z in range(4, sz.y - 4):
		for x in range(4, sz.x - 4):
			if said or not L.walkable(G.kind_at(d, "underground", x, z)):
				continue
			for s in L.SIDES:
				if not said and G.seam_at(sv, "underground", x + s.x, z + s.y) != "" and G.why_not(d, "underground", Vector2i(x, z) + s) == "":
					U.set_down(screen.sb, "underground", Vector2i(x, z))
					_alone()
					said = U.hint(screen.sb).contains("shows in the rock")
	ok(said, "ore beside the heir is told in the status line")
	screen._refresh_status()
	await _frames(2)
	await _close()
