## The open world at a full gallop: how long each frame's script work takes while the heir rides a horse in one straight run over ground never
## seen before, in the view from above and in 2.5D (docs/PERF.md keeps what it measured). A run is a minute of 60 frames a second: the screen
## is stepped by a sixtieth of a second at a time and the rest of each sixtieth is slept, so the worker threads get the time they have in the
## game. It prints the median, the 95th and 99th percentile, the worst frame and the ten longest with what each did (a step, chunks filled
## or built, a creature come, the panes' quarter-second refresh). Times are the main thread's own (`_cpu`), so other work on the machine hardly shows. Headless: the drawing on the graphics card is NOT in it.
## The way is worked out first by a process of its own (`plan=`), so the measured run finds the land cold, and is the same for every run.
## Run: godot --headless --path . -s res://tools/gallop_bench.gd -- plan=/tmp/way.json
##      godot --headless --path . -s res://tools/gallop_bench.gd -- way=/tmp/way.json view=top|25d [seconds=60] [out=FILE.json] [seed=77]
extends SceneTree

const GameApp := preload("res://ui/play/game_app.gd")
const UiSettings := preload("res://ui/play/ui_settings.gd")
const GraphicsSettings := preload("res://ui/play/graphics_settings.gd")
const FRAME := 1.0 / 60.0
const AHEAD := 16   # tiles of the way given at a time
const HOME_LEGS := [Vector2i(200, 180), Vector2i(330, 176), Vector2i(480, 185), Vector2i(480, 300), Vector2i(460, 420), Vector2i(330, 420), Vector2i(180, 420), Vector2i(150, 330)]

var app: Node


func _init() -> void:
	_run.call_deferred()


func _arg(key: String, default: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with(key + "="):
			return a.substr(key.length() + 1)
	return default


## The nearest tile to `t` a rider can stand on.
func _open(ground: Dictionary, t: Vector2i) -> Vector2i:
	for r in 40:
		for dz in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if maxi(absi(dx), absi(dz)) == r and GamePath.passable(ground, Vector3i(t.x + dx, GamePath.SURFACE, t.y + dz), GamePath.data()["movers"]["walker"]):
					return t + Vector2i(dx, dz)
	return t


func _found() -> GameDynasty:
	app.new_game("Tess", "warrior", "faetouched", int(_arg("seed", "77")), "human", GameSex.MALE, "", {}, false, {}, {"peaceful": true})
	var d: GameDynasty = app.dynasty
	d.pending_event = {}
	d.heir.level = 18
	d.heir.age = maxf(d.heir.age, d.heir.family_min_age())
	d.world.weather_id = "clear"
	return d


func _plan(file: String) -> void:
	var d := _found()
	GameWorldGen.sync(d)
	var ground := GamePath.world_ground(d)
	var way: Array = []
	var at := _open(ground, HOME_LEGS[0])
	way.append([at.x, at.y])
	for i in range(1, HOME_LEGS.size()):
		var goal: Vector2i = HOME_LEGS[i]
		var to := _open(ground, goal)
		var found := GamePath.find(ground, Vector3i(at.x, -1, at.y), Vector3i(to.x, -1, to.y), "walker", 400000)
		if not found["found"]:
			print("no way from ", at, " to ", to)
			continue
		for p in (found["path"] as Array).slice(1):
			way.append([p.x, p.z])
		at = to
	var f := FileAccess.open(file, FileAccess.WRITE)
	f.store_string(JSON.stringify(way))
	print("%d tiles" % way.size())


func _run() -> void:
	GameData.load_all()
	var tmp := "user://gallop/"
	DirAccess.make_dir_recursive_absolute(tmp)
	GameDynasty.save_path = tmp + "save.json"
	GameSaves.base = GameDynasty.save_path
	UiSettings.path = tmp + "settings.cfg"
	UiSettings.force_mobile = 0
	UiSettings.force_touch = 0
	root.size = Vector2i(1280, 720)
	app = GameApp.new()
	root.add_child(app)
	await process_frame
	if _arg("plan", "") != "":
		_plan(_arg("plan", ""))
		quit(0)
		return
	var view := _arg("view", "top")
	GraphicsSettings.set_world_view(view)
	var d := _found()
	var way: Array = JSON.parse_string(FileAccess.get_file_as_string(_arg("way", "")))
	d.heir.inventory.append(str(GameMount.setting("tack")))
	var horse := GameRoster.add(d, "horse", "Swift")
	horse["stage"] = "adult"
	horse["age"] = 4.0
	horse["mood"] = 95
	horse["mounted"] = true
	app.show_sandbox()
	var scr: Control = app.current
	scr.sb.heir = Vector2i(int(way[0][0]), int(way[0][1]))
	scr.sb.companions = []
	scr.sb.landed += 1
	scr.sb.refresh()
	print("riding: %s, pace %.2f" % [str(GameMount.mounted(d).get("name", "nothing")), GameMount.pace(scr.sb)])
	GameChunkStream.mode = GameChunkStream.Mode.THREADED   # (headless turns the workers off by itself; the game has them)
	app.sound.force_threads = true   # (and so are the sounds made)
	scr.set_process(false)
	Engine.max_fps = 0
	Input.action_press("world_run")
	for i in 60:   # a second to settle where the ride begins
		scr._process(FRAME)
		await process_frame
		OS.delay_usec(12000)
	var fed := 1
	var frames: Array = []   # [ms, ms of _process, what it did]
	var want := int(float(_arg("seconds", "60")) * 60.0)
	for i in want:
		while scr.sb.route.size() < AHEAD and fed < way.size():   # (a rider's click reaches the edge of the screen, not across the map)
			scr.sb.route.append(Vector2i(int(way[fed][0]), int(way[fed][1])))
			fed += 1
		var before := _state(scr, view)
		var c0 := _cpu()
		var t0 := Time.get_ticks_usec()
		scr._process(FRAME)
		var t1 := Time.get_ticks_usec()
		await process_frame
		var t2 := Time.get_ticks_usec()
		var c1 := _cpu()
		var after := _state(scr, view)
		var did: Array = []
		for k in after:
			if after[k] != before[k]:
				did.append("%s %s" % [k, str(after[k]) if after[k] is Vector2i else "%+d" % (int(after[k]) - int(before[k]))])
		frames.append([float(c1 - c0) / 1000000.0 if c0 >= 0 else float(t2 - t0) / 1000.0, float(t1 - t0) / 1000.0, ", ".join(did), i, float(t2 - t0) / 1000.0])
		if d.battle != null or app.current != scr or scr.sb.route.is_empty():
			print("the ride ended at frame %d (%s)" % [i, str(scr.sb.heir)])
			break
		if t2 - t0 < 16667:
			OS.delay_usec(16667 - (t2 - t0))
	Input.action_release("world_run")
	var ms: Array = frames.map(func(f): return f[0])
	ms.sort()
	var at := func(p: float) -> float: return float(ms[clampi(int(ceil(p * ms.size())) - 1, 0, ms.size() - 1)])
	print("%s  frames %d  tiles %d  median %.2f  p95 %.2f  p99 %.2f  worst %.2f ms  over 16.7 ms: %d" % [view, ms.size(), fed - 1 - scr.sb.route.size(), at.call(0.5), at.call(0.95), at.call(0.99), ms.back(),
		ms.filter(func(m): return m > 16.67).size()])
	frames.sort_custom(func(a, b): return a[0] > b[0])
	for f in frames.slice(0, 10):
		print("  frame %4d  %6.2f ms (wall %6.2f, _process wall %6.2f)  %s" % [f[3], f[0], f[4], f[1], f[2]])
	if _arg("out", "") != "":
		FileAccess.open(_arg("out", ""), FileAccess.WRITE).store_string(JSON.stringify({"view": view, "ms": ms}))
	app.queue_free()
	await process_frame
	quit(0)


## The time the main thread has run on a processor so far, in nanoseconds (Linux; -1 where it is not told: the wall clock is used then), so
## the numbers hold on a machine with other work. The short sleep makes the kernel count up to now.
static func _cpu() -> int:
	OS.delay_usec(20)
	var line := ""
	var f := FileAccess.open("/proc/%d/task/%d/schedstat" % [OS.get_process_id(), OS.get_process_id()], FileAccess.READ)
	if f != null:
		line = f.get_line()
	return int(line.get_slice(" ", 0)) if line != "" else -1


## What a frame is told apart by: the difference of these before and after it.
func _state(scr: Control, view: String) -> Dictionary:
	var out := {"at": scr.sb.heir, "creature": scr.sb.next_uid, "tick": scr.sb.tick, "panes": 1 if scr._hud_wait > 0.2 else 0}
	if view == "25d" and scr.view3d != null:
		out["built"] = scr.view3d.builds
	else:
		out["filled"] = scr.tile_view.fills
	return out
