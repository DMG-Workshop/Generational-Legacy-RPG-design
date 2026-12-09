## The mines and caves on the sandbox screen (ui/play/sandbox_screen.gd `_dig`, `_paint_mine`; TileView): Dig opens a mine on a
## hill and goes down it, the tile view draws the level (rock, the exit, veins) and redraws a cut, Down changes the level drawn,
## the open world draws the entrance and frames draw down there. (2.5D underground has its own suite, test_game_world3d_mine.gd.)
## Run: godot --headless --path . -s res://tests/test_game_mining_screen.gd
extends SceneTree

const SandboxScreen := preload("res://ui/play/sandbox_screen.gd")
const GraphicsSettings := preload("res://ui/play/graphics_settings.gd")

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
	GraphicsSettings.set_world_view("top")   # this suite checks the top-down screen; 2.5D is the default and has its own suites
	test_tile_kinds()
	await test_screen()
	print("mining screen tests: %d checks, %d failures" % [checks, fails])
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


func test_tile_kinds() -> void:
	var kinds := TileView.kinds()
	for k in GameDelve.glyph_ids():
		ok(kinds.has(k), "the tile view has the kind %s" % k)
	ok(TileView.validate().is_empty(), "and the tile view's data is sound: %s" % str(TileView.validate()))
	ok(kinds.find("signpost") < kinds.find("mine_rock"), "the mine's kinds come after every older kind (the atlas keeps its order)")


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
	ok(GameDelve.mines(d).size() == 1 and str(screen.last_line).find("adit") >= 0, "Dig on a hill opens a mine: %s" % screen.last_line)
	ok(screen.tile_view._thing_from(GameWorldGen.tile(d, hill.x, hill.y), "", hill.x, hill.y) == "mine_adit", "the open world draws its entrance")
	await process_frame
	screen._dig()
	ok(GameDelve.in_mine(screen.sb) and str(screen.last_line).find("climbs down") >= 0, "Dig again on it goes down")
	ok(not screen.wants_3d(), "with the top-down view set, underground is drawn from above")
	await process_frame
	await process_frame
	ok(screen.tile_view.interior_id == screen.sb.space, "the tile view shows the level")
	ok(screen.tile_view._kind_at(hill.x, hill.y) == "mine_exit" and screen.tile_view._kind_at(hill.x + 3, hill.y) in ["mine_rock"] + GameDelve.glyph_ids().filter(func(k): return str(k).begins_with("vein_")), "the exit and the rock round it")
	screen.facing_dir = Vector2i(1, 0)
	screen._dig()
	ok(screen.tile_view._kind_at(hill.x + 1, hill.y) == "mine_floor", "a cut shows as floor: %s" % screen.last_line)
	await process_frame
	ok(screen.sb.dirty.is_empty(), "and the screen redrew it")
	var before: String = screen.tile_view.interior_id
	screen._climb(1)
	screen._climb(1)
	await process_frame
	ok(screen.sb.delve_y == 1 and screen.tile_view.interior_id != before, "Down twice: a level lower, drawn afresh")
	ok(str(screen.sb.place_line()).begins_with("Depth 1,"), "the status line gives the depth")
	screen.queue_redraw()
	await process_frame
	ok(true, "a frame down a mine draws")
	screen._climb(-1)
	screen._climb(-1)
	await process_frame
	ok(screen.sb.space == "world" and screen.tile_view.interior_id == "", "Up and Up again: out in the open world")
	app.queue_free()
	await process_frame
