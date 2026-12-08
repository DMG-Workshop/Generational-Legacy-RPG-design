## Performance benchmark of the open world's two views: the view from above ("top") and the 2.5D view ("25d", World3DView).
## For each window size, scene and view it founds the same seeded house, opens the sandbox screen, switches the view on
## (timing the first frame after the switch), then walks the heir along a fixed loop of waypoints for `seconds` and records the
## frame times (mean, p50, p95, p99, worst, frames a second), the renderer's own counts (draw calls, objects, primitives a frame)
## and its video memory. It prints a table and, with out=, writes the numbers as JSON. docs/VIEW_BENCH.md says how to read them.
##
## Needs a window, so under a virtual display (software rendering is enough), as the screenshots tool is run:
##   xvfb-run -a -s "-screen 0 1280x720x24" godot --path . --rendering-driver opengl3 --audio-driver Dummy \
##     -s res://tools/view_bench.gd -- [seconds=10] [warm=1] [scenes=wilds,town_day,town_night_rain,plot] [views=top,25d]
##     [size=1280x720,phone] [preset=] [out=FILE.json]
##   size   a list of WxH window sizes; `phone` is 1170x540 with the phone (touch) layout, as on a 19.5:9 phone in landscape.
##          The virtual display must be at least as big as the largest.
##   preset a Graphics preset (low, medium, high) to bench with; default the game's default. The frame cap is lifted either way,
##          so a frame's time is its cost, not the cap's wait.
##
## It changes no settings file and no save of the player's: the settings, saves and session mark live in a folder of their own under
## user:// for the run (deleted after), and the player's own settings.cfg is checked to be as it was. The house is founded peaceful
## (GameCreative's switch: no creature starts a fight), the world clock is held at the scene's hour (no year passes, so no year's
## dice), and the run checks that the dynasty's dice did not move while walking.
extends SceneTree

const GameApp := preload("res://ui/play/game_app.gd")
const UiSettings := preload("res://ui/play/ui_settings.gd")
const TouchHint := preload("res://ui/play/touch_hint.gd")
const GraphicsSettings := preload("res://ui/play/graphics_settings.gd")
const TMP := "user://view_bench_tmp/"
const PHONE := Vector2i(1170, 540)
const SCENES := ["wilds", "town_day", "town_night_rain", "plot"]
const VIEWS := ["top", "25d"]

## What each scene is: where the heir starts and the loop of waypoints walked (offsets from the start, in tiles).
const ABOUT := {
	"wilds": "Whisperwood's forest, open wilds with trees and decor",
	"town_day": "Hearthmere's streets at noon, villagers out",
	"town_night_rain": "Hearthmere at midnight in the rain: glows, lit windows, rain",
	"plot": "the family plot with a built two-storey house (walls, floor, furniture, roof)",
}

var app: Node
var d: GameDynasty


func _init() -> void:
	_run.call_deferred()


func _arg(key: String, default: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with(key + "="):
			return a.substr(key.length() + 1)
	return default


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _run() -> void:
	if DisplayServer.get_name() == "headless":
		print("This needs a window: run it under a virtual display (see the top of tools/view_bench.gd).")
		quit(2)
		return
	GameData.load_all()
	var seconds := float(_arg("seconds", "10"))
	var warm := float(_arg("warm", "1"))
	var scenes: Array = Array(_arg("scenes", ",".join(SCENES)).split(",", false))
	var views: Array = Array(_arg("views", ",".join(VIEWS)).split(",", false))
	var sizes: Array = []
	for s in _arg("size", "1280x720,phone").split(",", false):
		if s == "phone":
			sizes.append({"name": "phone", "size": PHONE, "touch": true})
		elif s.contains("x"):
			sizes.append({"name": s, "size": Vector2i(int(s.get_slice("x", 0)), int(s.get_slice("x", 1))), "touch": false})
	for s in scenes:
		if not SCENES.has(s):
			print("Unknown scene %s (known: %s)." % [s, ", ".join(SCENES)])
			quit(2)
			return
	for v in views:
		if not VIEWS.has(v):
			print("Unknown view %s (known: %s)." % [v, ", ".join(VIEWS)])
			quit(2)
			return
	var screen := DisplayServer.screen_get_size()
	for z in sizes:
		if z["size"].x > screen.x or z["size"].y > screen.y:
			print("The display is %dx%d, too small for %dx%d: give xvfb-run a bigger -screen." % [screen.x, screen.y, z["size"].x, z["size"].y])
			quit(2)
			return

	# The player's own settings are never written: note them now and check them at the end.
	var own_settings := UiSettings.path
	var own_before := FileAccess.get_file_as_string(own_settings) if FileAccess.file_exists(own_settings) else ""
	var own_saves := GameDynasty.save_path
	DirAccess.make_dir_recursive_absolute(TMP)
	GameDynasty.save_path = TMP + "save.json"
	GameSaves.base = GameDynasty.save_path
	UiSettings.path = TMP + "settings.cfg"
	TouchHint.finger = false
	if _arg("preset", "") != "" and not GraphicsSettings.set_preset(_arg("preset", "")):
		print("Unknown preset %s." % _arg("preset", ""))
		quit(2)
		return
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)

	var results: Array = []
	var dice_moved := 0
	for z in sizes:
		for s in scenes:
			for v in views:
				var r: Dictionary = await _bench(z, s, v, seconds, warm)
				results.append(r)
				if r["dice_moved"]:
					dice_moved += 1
				print("  %-6s %-16s %-4s %5d frames  mean %6.2f ms  p95 %6.2f  p99 %6.2f  worst %7.2f  switch %7.1f ms  whole %7.1f ms (%d frames)  filled %7.1f ms" % [
					z["name"], s, v, r["frames"], r["frame_ms"]["mean"], r["frame_ms"]["p95"], r["frame_ms"]["p99"], r["frame_ms"]["worst"], r["switch_ms"], r["whole_ms"], r["whole_frames"], r["filled_ms"]])
	if app != null:
		app.queue_free()
		await _frames(2)

	_table(results)
	var report := {
		"tool": "tools/view_bench.gd",
		"godot": Engine.get_version_info()["string"],
		"renderer": RenderingServer.get_current_rendering_method(),
		"driver": RenderingServer.get_current_rendering_driver_name(),
		"adapter": RenderingServer.get_video_adapter_name(),
		"vendor": RenderingServer.get_video_adapter_vendor(),
		"cpu": OS.get_processor_name(),
		"cores": OS.get_processor_count(),
		"seconds": seconds,
		"preset": GraphicsSettings.preset(),
		"results": results,
	}
	var out := _arg("out", "")
	if out != "":
		var f := FileAccess.open(out, FileAccess.WRITE)
		if f == null:
			print("Could not write %s." % out)
		else:
			f.store_string(JSON.stringify(report, "  "))
			f.close()
			print("Wrote %s." % out)

	for f in DirAccess.get_files_at(TMP):
		DirAccess.remove_absolute(TMP + f)
	DirAccess.remove_absolute(TMP)
	UiSettings.path = own_settings
	GameDynasty.save_path = own_saves
	GameSaves.base = own_saves
	var own_after := FileAccess.get_file_as_string(own_settings) if FileAccess.file_exists(own_settings) else ""
	if own_after != own_before:
		print("ERROR: the player's settings file changed during the run.")
		quit(1)
		return
	if dice_moved > 0:
		print("ERROR: the dynasty's dice moved while walking in %d runs." % dice_moved)
		quit(1)
		return
	print("Settings untouched; the dynasty's dice did not move while walking.")
	quit(0)


## One run: a fresh house in `scene`, shown first in the other view, switched to `view`, walked for `seconds`.
func _bench(z: Dictionary, scene: String, view: String, seconds: float, warm: float) -> Dictionary:
	UiSettings.force_mobile = 1 if z["touch"] else 0
	UiSettings.force_touch = 1 if z["touch"] else 0
	root.size = z["size"]
	if app != null:
		app.queue_free()
		await _frames(2)
	var other := "25d" if view == "top" else "top"
	GraphicsSettings.set_world_view(other)
	app = GameApp.new()
	root.add_child(app)
	await _frames(3)
	app.closed_badly = false
	app.new_game("Tess", "warrior", "faetouched", 77, "human", GameSex.MALE, "", {}, false, {}, {"peaceful": true})
	d = app.dynasty
	d.pending_event = {}
	d.heir.level = 18
	d.heir.age = maxf(d.heir.age, d.heir.family_min_age())
	d.journal.clear()
	var plan := _scene(scene)   # {start, loop, seconds (the hour held), weather}
	d.world.weather_id = str(plan["weather"])
	d.world.visit("hearthmere")
	app.show_sandbox()
	await _frames(3)
	var scr: Control = app.current
	scr.sb.heir = plan["start"]
	scr.sb.creatures.clear()
	scr.sb.companions = GameCompanions.agents_for(d, float(plan["start"].x) + 0.5, float(plan["start"].y) + 0.5)
	scr.sb.refresh()
	scr._warm_figures()
	Engine.max_fps = 0   # the preset's cap lifted: a frame's time is what it costs
	var hold: float = plan["seconds"]
	var cycle := _cycle(plan["start"], plan["loop"])   # the loop's tiles, found once here so no route is searched while timing
	if cycle.is_empty():
		print("WARNING: %s: no waypoint of the loop can be reached; the heir stands still." % scene)
	await _hold(hold, 20)   # settled in the other view

	# The first frame after the switch: from the setting stored to that frame drawn.
	var t0 := Time.get_ticks_usec()
	GraphicsSettings.set_world_view(view)
	_pin_clock(hold)
	await RenderingServer.frame_post_draw
	var switch_ms := float(Time.get_ticks_usec() - t0) / 1000.0
	var shown_3d: bool = scr.view3d != null and scr.view3d.visible
	if shown_3d != (view == "25d"):
		print("WARNING: %s %s: the 2.5D view is %s." % [scene, view, "shown" if shown_3d else "not shown"])

	var rng_before: int = d.rng.state
	var start: Vector2i = plan["start"]
	var replans := 0
	var times: Array = []
	var draws: Array = []
	var objects: Array = []
	var prims: Array = []
	var vmem_peak := 0.0
	var tiles := 0
	var last_tile: Vector2i = scr.sb.heir
	var whole_ms := -1.0   # the 2.5D view: until every chunk on the screen has its trees and decoration
	var whole_frames := 0
	var filled_ms := -1.0  # and until every chunk round it is built too
	var start_us := Time.get_ticks_usec()
	var measure_from := start_us + int(warm * 1000000.0)
	var end_us := measure_from + int(seconds * 1000000.0)
	var prev := Time.get_ticks_usec()
	while true:
		if scr.sb.route.is_empty():
			if scr.sb.heir == start:
				scr.sb.route = cycle.duplicate()   # once more round the loop
			else:
				scr.sb.set_route(start)   # pushed off the loop (rare): back to its start
				replans += 1
		_pin_clock(hold)
		await process_frame
		var now := Time.get_ticks_usec()
		if shown_3d and whole_ms < 0.0:
			whole_frames += 1
			if scr.view3d.screen_whole():
				whole_ms = float(now - t0) / 1000.0
		if shown_3d and filled_ms < 0.0 and scr.view3d.complete():
			filled_ms = float(now - t0) / 1000.0
		if scr.sb.heir != last_tile:
			last_tile = scr.sb.heir
			if now >= measure_from:
				tiles += 1
		if now >= measure_from and prev >= measure_from:
			times.append(float(now - prev) / 1000.0)
			draws.append(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
			objects.append(Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME))
			prims.append(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
			vmem_peak = maxf(vmem_peak, Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED))
		prev = now
		if now >= end_us:
			break
		if d.battle != null or app.current != scr:
			print("WARNING: %s %s: the walk was interrupted." % [scene, view])
			break
	var moved: bool = d.rng.state != rng_before
	return {
		"size": z["name"], "width": z["size"].x, "height": z["size"].y, "touch": z["touch"],
		"scene": scene, "about": ABOUT[scene], "view": view, "shown_3d": shown_3d,
		"frames": times.size(), "tiles_walked": tiles, "loop_tiles": cycle.size(), "replans": replans,
		"frame_ms": _stats(times),
		"fps": 1000.0 / maxf(_stats(times)["mean"], 0.001),
		"draw_calls": _mean_max(draws), "objects": _mean_max(objects), "primitives": _mean_max(prims),
		"video_mem_mb": vmem_peak / 1048576.0,
		"texture_mem_mb": Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED) / 1048576.0,
		"switch_ms": switch_ms,
		"whole_ms": whole_ms,
		"whole_frames": whole_frames,
		"filled_ms": filled_ms,
		"dice_moved": moved,
	}


## The tiles of a scene's loop, start to start, as the heir's routes find them (GamePath, as GameSandbox.set_route does); a waypoint that
## cannot be reached is left out.
func _cycle(start: Vector2i, loop: Array) -> Array:
	var out: Array = []
	var at := start
	var legs: Array = loop.duplicate()
	legs.append(Vector2i.ZERO)
	for off in legs:
		var wp: Vector2i = start + off
		if wp == at:
			continue
		var found := GamePath.find(GamePath.world_ground(d), Vector3i(at.x, -1, at.y), Vector3i(wp.x, -1, wp.y), "walker", int(GameSandbox.setting("route_nodes")))
		if not found["found"]:
			continue
		var path: Array = found["path"]
		for i in range(1, path.size()):
			out.append(Vector2i(path[i].x, path[i].z))
		at = wp
	return out if at == start else []


## Where a scene is: the start tile, the loop of waypoints (offsets from the start), the world clock's seconds and the weather.
func _scene(scene: String) -> Dictionary:
	var noon := float(GameDay.setting("day_seconds")) * fposmod(0.5 - float(GameDay.setting("start_phase")), 1.0)
	var midnight := float(GameDay.setting("day_seconds")) * fposmod(0.0 - float(GameDay.setting("start_phase")), 1.0)
	match scene:
		"wilds":
			var wa := GameWorldGen.anchor("whisperwood")
			return {"start": Vector2i(int(wa["x"]) + 14, int(wa["z"]) - 8), "loop": [Vector2i(12, 0), Vector2i(12, 10), Vector2i(0, 10), Vector2i(0, 0)],
				"seconds": noon, "weather": "clear"}
		"town_day", "town_night_rain":
			var ta := GameWorldGen.anchor("hearthmere")   # the middle of the town, round its streets past the houses and shops
			return {"start": Vector2i(int(ta["x"]), int(ta["z"])), "loop": [Vector2i(0, -10), Vector2i(8, -8), Vector2i(12, 0), Vector2i(10, 10), Vector2i(0, 10), Vector2i(-10, 10)],
				"seconds": noon if scene == "town_day" else midnight, "weather": "clear" if scene == "town_day" else "rain"}
		_:
			_build_house()
			var b := GameBuild.base()
			var bx := int(b["x"])
			var bz := int(b["z"])
			# from the road at the door: in, out, round the house; offsets from the start
			return {"start": Vector2i(bx - 3, bz + 6), "loop": [Vector2i(0, -8), Vector2i(0, 0), Vector2i(9, 0), Vector2i(9, -13), Vector2i(-5, -13), Vector2i(-5, 0)],
				"seconds": noon, "weather": "clear"}


## The world clock held at the scene's hour: no year passes (so none of a year's dice), and every frame shows the same light.
func _pin_clock(seconds: float) -> void:
	d.world_seconds = seconds
	d.clock_carry = 0.0


func _hold(seconds: float, frames: int) -> void:
	for i in frames:
		_pin_clock(seconds)
		await process_frame


static func _stats(times: Array) -> Dictionary:
	if times.is_empty():
		return {"mean": 0.0, "p50": 0.0, "p95": 0.0, "p99": 0.0, "worst": 0.0}
	var s := times.duplicate()
	s.sort()
	var sum := 0.0
	for t in s:
		sum += float(t)
	var at := func(p: float) -> float: return float(s[clampi(int(ceil(p * s.size())) - 1, 0, s.size() - 1)])
	return {"mean": sum / s.size(), "p50": at.call(0.5), "p95": at.call(0.95), "p99": at.call(0.99), "worst": float(s.back())}


static func _mean_max(v: Array) -> Dictionary:
	if v.is_empty():
		return {"mean": 0.0, "max": 0.0}
	var sum := 0.0
	var top := 0.0
	for x in v:
		sum += float(x)
		top = maxf(top, float(x))
	return {"mean": sum / v.size(), "max": top}


## The results as a table: one row per size and scene, the two views side by side where both were run.
func _table(results: Array) -> void:
	print("")
	print("%-10s %-16s %-4s %6s %7s %7s %7s %8s %7s %6s %8s %9s %7s %8s %8s" % ["size", "scene", "view", "frames", "mean ms", "p95", "p99", "worst", "fps", "draws", "objects", "prims", "vmem MB", "switch", "whole"])
	for r in results:
		print("%-10s %-16s %-4s %6d %7.2f %7.2f %7.2f %8.2f %7.1f %6.0f %8.0f %9.0f %7.1f %8.1f %8.1f" % [r["size"], r["scene"], r["view"], r["frames"],
			r["frame_ms"]["mean"], r["frame_ms"]["p95"], r["frame_ms"]["p99"], r["frame_ms"]["worst"], r["fps"],
			r["draw_calls"]["mean"], r["objects"]["mean"], r["primitives"]["mean"], r["video_mem_mb"], r["switch_ms"], r["whole_ms"]])
	var by := {}
	for r in results:
		by["%s|%s|%s" % [r["size"], r["scene"], r["view"]]] = r
	var lines: Array = []
	for r in results:
		if r["view"] != "25d" or not by.has("%s|%s|top" % [r["size"], r["scene"]]):
			continue
		var t: Dictionary = by["%s|%s|top" % [r["size"], r["scene"]]]
		lines.append("%-10s %-16s 2.5D / top: mean %.2fx, p95 %.2fx, draw calls %.0f vs %.0f" % [r["size"], r["scene"],
			r["frame_ms"]["mean"] / maxf(t["frame_ms"]["mean"], 0.001), r["frame_ms"]["p95"] / maxf(t["frame_ms"]["p95"], 0.001), r["draw_calls"]["mean"], t["draw_calls"]["mean"]])
	if not lines.is_empty():
		print("")
		for l in lines:
			print(l)


## The family's house on the plot (as tools/screenshots.gd builds it): walls round a floor, two doors, a bed, an anvil and hearth, stairs,
## a trough, a road to the door, an upper floor and a roof.
func _build_house() -> void:
	var base := GameBuild.base()
	var ox := int(base["x"]) - 5
	var oz := int(base["z"]) - 4
	var s := GameBuild.SURFACE
	for x in 9:
		for z in 6:
			var edge := x == 0 or x == 8 or z == 0 or z == 5 or x == 4
			d.built[GameBuild.key(ox + x, s, oz + z)] = "wall" if edge else "floor"
			d.built[GameBuild.key(ox + x, s - 1, oz + z)] = "wall" if (x == 0 or x == 8 or z == 0 or z == 5) else "floor"
			d.built[GameBuild.key(ox + x, s - 2, oz + z)] = "roof"
	d.built[GameBuild.key(ox + 2, s, oz + 5)] = "door"
	d.built[GameBuild.key(ox + 4, s, oz + 2)] = "door"
	d.built[GameBuild.key(ox + 1, s, oz + 1)] = "bed"
	d.built[GameBuild.key(ox + 6, s, oz + 1)] = "anvil"
	d.built[GameBuild.key(ox + 7, s, oz + 1)] = "hearth"
	d.built[GameBuild.key(ox + 2, s, oz + 3)] = "stairs"
	d.built[GameBuild.key(ox + 6, s, oz + 3)] = "trough"
	for z in range(6, 10):
		d.built[GameBuild.key(ox + 2, s, oz + z)] = "road"
