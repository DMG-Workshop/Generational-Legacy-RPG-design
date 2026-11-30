## Loading and stutter (roadmap item 36): the tile view fills new chunks a few a frame, nearest the view first, and ends with the
## same picture as filling them all at once; the worldgen and a chunk fill stay inside a loose time budget (headless, so only
## gross regressions trip it); a budget changes no seeded result. Run: godot --headless --path . -s res://tests/test_game_perf.gd
extends SceneTree

var checks := 0
var fails := 0


func ok(cond: bool, what: String) -> void:
	checks += 1
	if not cond:
		fails += 1
		print("FAIL: ", what)


func _init() -> void:
	_run.call_deferred()


func _snapshot(tv: TileView) -> Dictionary:
	var out := {}
	for c in tv.layers:
		var l: TileMapLayer = tv.layers[c]
		var cells := l.get_used_cells()
		cells.sort()
		var h := 0
		for v in cells:
			h = hash([h, v, l.get_cell_atlas_coords(v)])
		out[c] = h
	return out


func _run() -> void:
	GameData.load_all()
	ok(int(TileView.settings().get("fills_per_frame", 0)) >= 1, "the shipped data limits the chunks filled a frame")
	var d := GameDynasty.new_game(7, "Perf", "warrior", "faetouched", "human")
	var rolls := d.rng.state
	var all := TileView.new()
	all.setup(d)
	root.add_child(all)
	var slow := TileView.new()
	slow.setup(d)
	slow.fill_budget = 2
	root.add_child(slow)
	var centre := Vector2(400, 400)
	var half := Vector2(30, 18)
	all.show_view(centre, half)
	var want := TileView.wanted(centre, half, int(TileView.settings()["keep"])).size()
	ok(all.layers.size() == want and all.waiting == 0, "no budget fills the whole view at once")
	var t0 := Time.get_ticks_usec()
	slow.show_view(centre, half)
	var first := float(Time.get_ticks_usec() - t0) / 1000.0
	ok(slow.layers.size() == 2 and slow.waiting == want - 2, "a budget of 2 fills two chunks and leaves %d waiting" % (want - 2))
	var mid := TileView.chunk_of(400, 400)
	ok(slow.layers.has(mid), "the chunk under the view's middle comes first")
	var calls := 1
	while slow.waiting > 0 and calls < 200:
		slow.show_view(centre, half)
		calls += 1
	ok(slow.layers.size() == want and calls == (want + 1) / 2, "it catches up in %d calls" % calls)
	ok(_snapshot(slow) == _snapshot(all), "and the picture is the one filled at once")
	slow.show_view(centre + Vector2(200, 0), half)
	ok(slow.layers.size() <= want and not slow.layers.has(mid), "moving away frees the chunks left behind")
	ok(d.rng.state == rolls, "drawing the view draws none of the dynasty's dice")
	# gross budgets (headless; a phone is several times slower, so these are loose on purpose)
	t0 = Time.get_ticks_usec()
	for i in 20:
		GameWorldGen.chunk(d, 50 + i, 50)
	var gen := float(Time.get_ticks_usec() - t0) / 20000.0
	ok(gen < 40.0, "a chunk of worldgen takes %.2f ms (under 40)" % gen)
	ok(first < 400.0, "two chunk fills take %.1f ms (under 400)" % first)
	print("perf tests: %d checks, %d failures" % [checks, fails])
	quit(1 if fails > 0 else 0)
