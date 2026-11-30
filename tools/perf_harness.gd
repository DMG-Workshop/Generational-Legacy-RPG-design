## Timing harness for the open world's hot spots (roadmap item 36): chunk generation, filling a tile chunk, showing a view
## (walking and teleporting), a heir's step (creature spawn and updates), the sandbox screen opening and one frame of
## drawing. It prints milliseconds (mean and worst) per operation; docs/PERF.md keeps what it measured. Headless timings are
## the CPU cost only: a phone is several times slower, so read them as ratios and as budgets (tests/test_game_perf.gd).
## Run: godot --headless --path . -s res://tools/perf_harness.gd [-- steps=60]
extends SceneTree

const SandboxScreen := preload("res://ui/play/sandbox_screen.gd")


class FakeApp extends Node:
	var dynasty: GameDynasty

	func show_state() -> void:
		pass


var rows: Array = []


func _init() -> void:
	_run.call_deferred()


func _ms(t0: int) -> float:
	return float(Time.get_ticks_usec() - t0) / 1000.0


func _note(name: String, times: Array) -> void:
	var worst := 0.0
	var sum := 0.0
	for t in times:
		worst = maxf(worst, float(t))
		sum += float(t)
	var mean := sum / maxf(1.0, float(times.size()))
	print("%-34s n=%-4d mean %7.2f ms   worst %7.2f ms" % [name, times.size(), mean, worst])
	rows.append({"name": name, "mean": mean, "worst": worst})


func _run() -> void:
	GameData.load_all()
	var d := GameDynasty.new_game(7, "Perf", "warrior", "faetouched", "human")
	d.pending_event = {}
	var n := int(TileView.settings()["chunk"])
	# 1. worldgen: one tile, one chunk of tiles
	var t: Array = []
	for i in 40:
		var t0 := Time.get_ticks_usec()
		GameWorldGen.chunk(d, 40 + i, 40)
		t.append(_ms(t0))
	_note("GameWorldGen.chunk (%dx%d tiles)" % [n, n], t)
	# 2. a tile view: filling chunks
	var tv := TileView.new()
	tv.setup(d)
	root.add_child(tv)
	t = []
	for i in 30:
		var t0 := Time.get_ticks_usec()
		tv._fill(Vector2i(30 + i, 30))
		t.append(_ms(t0))
	_note("TileView._fill (one chunk)", t)
	for c in tv.layers.keys():
		(tv.layers[c] as TileMapLayer).queue_free()
	tv.queue_free()
	await process_frame
	# 3. the screen
	var app := FakeApp.new()
	app.dynasty = d
	root.add_child(app)
	var scr: Control = SandboxScreen.new()
	scr.app = app
	scr.position = Vector2.ZERO
	scr.size = Vector2(1280, 720)
	var t0 := Time.get_ticks_usec()
	root.add_child(scr)   # _ready runs here
	_note("SandboxScreen open (_ready)", [_ms(t0)])
	await process_frame
	await process_frame
	var steps := 60
	for a in OS.get_cmdline_user_args():
		if a.begins_with("steps="):
			steps = int(a.substr(6))
	# 4. walking: a step, the tile view's sync, a frame
	var sync: Array = []
	var stepms: Array = []
	var frame: Array = []
	var dirs := [Vector2i(1, 0), Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 0)]
	for i in steps:
		var dv: Vector2i = dirs[i % dirs.size()]
		t0 = Time.get_ticks_usec()
		scr.sb.move(dv.x, dv.y)
		stepms.append(_ms(t0))
		t0 = Time.get_ticks_usec()
		scr._sync_tiles()
		sync.append(_ms(t0))
		t0 = Time.get_ticks_usec()
		await process_frame
		frame.append(_ms(t0))
	_note("GameSandbox.move (step + spawns)", stepms)
	_note("sandbox _sync_tiles", sync)
	_note("whole frame while walking", frame)
	# 5. creature updates
	var tick: Array = []
	for i in 40:
		t0 = Time.get_ticks_usec()
		scr.sb.step(1)
		tick.append(_ms(t0))
	_note("GameSandbox.step(1) (%d creatures)" % scr.sb.creatures.size(), tick)
	# 6. a teleport: the heir lands far away, a whole view of new chunks
	var jump: Array = []
	for i in 6:
		scr.sb.heir = Vector2i(60 + i * 40, 90 + i * 25)
		t0 = Time.get_ticks_usec()
		scr._sync_tiles()
		jump.append(_ms(t0))
	_note("view after a far jump (_sync_tiles)", jump)
	print("chunks held: %d, fills: %d" % [scr.tile_view.layers.size(), scr.tile_view.fills])
	scr.queue_free()
	app.queue_free()
	quit(0)
