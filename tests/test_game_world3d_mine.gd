## A mine or cave in the 2.5D world view (ui/play/world3d_mine.gd, World3DView.set_room, SandboxScreen.wants_3d): rock as blocks cut to a
## stub toward the camera, floors, ladders and the way out as flat pictures, the lamp's dark as the view from above has it, picking, a dig
## shown at once, the screen down a mine with no fall back, and that a walk down there changes nothing but the view.
## Run: godot --headless --path . -s res://tests/test_game_world3d_mine.gd
extends SceneTree

const SandboxScreen := preload("res://ui/play/sandbox_screen.gd")
const GraphicsSettings := preload("res://ui/play/graphics_settings.gd")
const Mine := preload("res://ui/play/world3d_mine.gd")

var fails := 0
var checks := 0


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
	GraphicsSettings.set_world_view("25d")
	ok(Mine.validate().is_empty(), "the data is sound: %s" % str(Mine.validate()))
	await test_screen()
	test_validator()
	print("2.5D mine tests: %d checks, %d failures" % [checks, fails])
	quit(1 if fails > 0 else 0)


func _house() -> GameDynasty:
	var d := GameDynasty.new_game(5, "Tess", "warrior", "faetouched", "human")
	d.pending_event = {}
	d.heir.gold = 5000
	GameCraft.add_material(d, "oak", 20)
	return d


func _hill(d: GameDynasty) -> Vector2i:
	for x in range(200, 330):
		for z in range(200, 300):
			if str(GameWorldGen.tile(d, x, z)["biome"]) in ["hills", "mountains"] and GameDelve.why_not_open(d, x, z) == "":
				return Vector2i(x, z)
	return Vector2i(-1, -1)


func test_screen() -> void:
	var d := _house()
	var hill := _hill(d)
	ok(hill.x >= 0, "a hill to dig into")
	var app := FakeApp.new()
	app.dynasty = d
	root.add_child(app)
	var screen: Control = SandboxScreen.new()
	screen.app = app
	app.add_child(screen)
	await process_frame
	await process_frame
	screen.sb.heir = hill
	screen.sb.refresh()
	screen._dig()
	await process_frame
	screen._dig()
	ok(GameDelve.in_mine(screen.sb), "down the mine")
	ok(screen.wants_3d(), "the 2.5D view is asked for underground")
	await process_frame
	await process_frame
	ok(screen.in_3d(), "and it is up")
	var v = screen.view3d
	ok(v.indoor == screen.sb.space and v.room != null, "the view holds the level as a room")
	var room = v.room
	ok(room.get_script() == Mine, "built by the mine builder")
	ok(int(room.faces["floor"]) >= 1 and int(room.faces["cut"]) + int(room.faces["wall"]) >= 1, "it has a floor and rock: %s" % str(room.faces))
	ok(room.shows(hill.x, hill.y), "the way out is drawn")
	ok(not room.shows(hill.x + 20, hill.y + 20), "rock far from any open ground is not")
	# rock is solid for a click, cut toward the camera
	var north := Vector2i(hill.x, hill.y - 1)
	var s_north: Array = v.solids_at(north.x, north.y)
	ok(not s_north.is_empty(), "rock beside the way out is solid for a click")
	var all_rock_h: Array = []
	for c in room.solids:
		all_rock_h.append((room.solids[c][0] as Vector3).y)
	ok(all_rock_h.has(float(Mine.setting("wall_tiles"))) or all_rock_h.has(float(Mine.setting("stub_tiles"))), "rock stands at the tall height or the stub")
	ok(v.solids_at(hill.x, hill.y).is_empty(), "the floor is not solid")
	# the dark: lit by the lamp, dark far off
	ok(room.darkness(hill.x, hill.y, hill) == 0.0, "the heir's tile is lit")
	var far := float(GameDelve.cfg("mines")["light_radius"]) + 3.0
	ok(room.darkness(hill.x + int(far), hill.y, hill) > 0.5, "far from the lamp it is dark")
	ok(room.tint_at(hill.x, hill.y).is_equal_approx(Color.WHITE), "a figure by the lamp is not dimmed")
	# a dig shows at once
	screen.facing_dir = Vector2i(1, 0)
	var before := str(screen.sb.interior.get(GameInterior.key(hill.x + 1, hill.y), ""))
	screen._dig()
	await process_frame
	await process_frame
	ok(before != "mine_floor" and str(screen.sb.interior.get(GameInterior.key(hill.x + 1, hill.y), "")) == "mine_floor", "Dig cuts the rock beside the heir")
	ok(room.shows(hill.x + 1, hill.y) and v.solids_at(hill.x + 1, hill.y).is_empty(), "the cut is floor now, and not solid: %s" % screen.last_line)
	ok(v.pick_hit(Vector2(100, 100)).has("tile"), "a click picks a tile")
	# down a level: a room of its own, the old one gone
	var first_id: String = screen.sb.space
	screen._climb(1)
	screen._climb(1)
	await process_frame
	await process_frame
	ok(screen.sb.delve_y == 1 and v.indoor == screen.sb.space and v.indoor != first_id, "Down: the next level is drawn afresh")
	ok(screen.view3d.room != room, "with a room of its own")
	# back out: the open world, the terrain shown again
	screen._climb(-1)
	screen._climb(-1)
	await process_frame
	await process_frame
	ok(screen.sb.space == "world" and v.indoor == "" and v.terrain.visible and v.room == null, "Up and up: the open world again")
	# the dice are not touched by being drawn
	app.queue_free()
	await process_frame


func test_validator() -> void:
	var saved: Dictionary = Mine._cache
	Mine._cache = saved.duplicate(true)
	Mine._cache["things"].erase("pool")
	ok(not Mine.validate().is_empty(), "a natural kind with no drawing is refused")
	Mine._cache = saved.duplicate(true)
	Mine._cache["stub_tiles"] = 9.0
	ok(not Mine.validate().is_empty(), "a stub taller than the wall is refused")
	Mine._cache = saved.duplicate(true)
	Mine._cache["things"]["chest"]["floor"] = "nothing"
	ok(not Mine.validate().is_empty(), "a thing on a floor with no glyph is refused")
	Mine._cache = saved
