## Streams the land near the heir into the surface store (stage 6 of the bigger world): the chunks of surface (GameWorldGen's 16 x 16 store)
## round the heir are worked out ahead of the view, on worker threads, and the chunks far behind are let go, so walking or jumping 60,000
## tiles never hitches on cold generation and memory stays bounded to the land near the heir ("not loaded unless the Heir is there").
##
## Nothing here can change what the land is. A chunk of surface is a pure function of the seed and the tile (`GameWorldGen.surface_chunk_values`
## reads data and the spatial indexes and writes no static), so a worker's result is the very bytes the main thread would have worked out, in
## whatever order or at whatever time it lands, and threads are never needed for correctness: with no thread (headless, a test, the sync mode)
## the same chunks are worked out inline, a few a call. Only the main thread touches the store (`install_surface_chunk`) and everything
## a worker reads is built first on the main thread (`GameWorldGen.prepare_threads`); the places and the data may not change under a worker,
## so `drain` (called by GameWorldGen when they do) waits for the workers first. No die of the dynasty's is drawn here.
## Settings: worldgen.json settings.stream {reach (chunks round the heir worked ahead), keep (chunks beyond which the store lets go),
## inflight (most jobs on workers at once), per_pump (chunks worked inline a call without threads)}.
class_name GameChunkStream
extends RefCounted

enum Mode {AUTO, THREADED, SYNC, OFF}

## AUTO: worker threads in a window, nothing at all headless (so tests and seeded runs see no new work); THREADED / SYNC / OFF force it.
static var mode: int = Mode.AUTO

static var _seed := -1
static var _have_target := false
static var _tcx := 0
static var _tcz := 0
static var _queue: Array = []        # Vector2i chunks still to work out, nearest the heir first
static var _qi := 0
static var _jobs: Dictionary = {}    # tile_key of the chunk -> Job on a worker
static var installed := 0            # chunks taken into the store (tests)
static var forgotten := 0            # chunks let go for distance (tests)


## One chunk on a worker: written by the worker only, read by the main thread once the task is complete.
class Job extends RefCounted:
	var seed_value := 0
	var cx := 0
	var cz := 0
	var task := -1
	var values: Array = []


## Sits in the tree while jobs may run and waits for every one of them as the tree goes (a job still running or finished and never waited for
## when the process exits makes the engine abort).
class Guard extends Node:
	func _notification(what: int) -> void:
		if what == NOTIFICATION_EXIT_TREE or what == NOTIFICATION_PREDELETE or what == NOTIFICATION_WM_CLOSE_REQUEST:
			GameChunkStream.drain()


static var _guard: Guard = null


static func _ensure_guard() -> void:
	if _guard != null and is_instance_valid(_guard):
		return
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null or tree.root == null:
		return
	_guard = Guard.new()
	_guard.name = "ChunkStreamGuard"
	tree.root.add_child.call_deferred(_guard)


static func settings() -> Dictionary:
	return GameWorldGen.setting("stream")


## What the mode means now: THREADED, SYNC or OFF.
static func effective() -> int:
	if mode != Mode.AUTO:
		return mode
	return Mode.OFF if DisplayServer.get_name() == "headless" else Mode.THREADED


## Works out a chunk of surface on the calling thread, keeps it in the store and returns whether it was not there before.
static func fill_now(seed_value: int, cx: int, cz: int) -> bool:
	if GameWorldGen.has_surface_chunk(seed_value, cx, cz):
		return false
	GameWorldGen.install_surface_chunk(seed_value, cx, cz, GameWorldGen.surface_chunk_values(seed_value, cx, cz))
	installed += 1
	return true


## Asks for a chunk on a worker thread (nothing if it is kept or already asked for, or the mode has no threads). True when a job started.
static func request(seed_value: int, cx: int, cz: int) -> bool:
	if effective() != Mode.THREADED:
		return false
	var key := GameWorldGen.tile_key(cx, cz)
	if _jobs.has(key) or GameWorldGen.has_surface_chunk(seed_value, cx, cz):
		return false
	GameWorldGen.prepare_threads()
	_ensure_guard()
	var job := Job.new()
	job.seed_value = seed_value
	job.cx = cx
	job.cz = cz
	job.task = WorkerThreadPool.add_task(_work.bind(job), false, "land chunk")
	_jobs[key] = job
	return true


static func _work(job: Job) -> void:
	job.values = GameWorldGen.surface_chunk_values(job.seed_value, job.cx, job.cz)


## Takes the finished jobs into the store (a result for another seed is dropped). Returns how many were kept. Never blocks.
static func poll() -> int:
	var kept := 0
	for key in _jobs.keys():
		var job: Job = _jobs[key]
		if not WorkerThreadPool.is_task_completed(job.task):
			continue
		WorkerThreadPool.wait_for_task_completion(job.task)
		_jobs.erase(key)
		if job.seed_value == _seed or not _have_target:
			if GameWorldGen.install_surface_chunk(job.seed_value, job.cx, job.cz, job.values):
				installed += 1
				kept += 1
	return kept


## Waits for every job and drops their results: before the data or the places change under the workers.
static func drain() -> void:
	for key in _jobs.keys():
		WorkerThreadPool.wait_for_task_completion((_jobs[key] as Job).task)
	_jobs.clear()


## Waits for every job and keeps their results (tests and loading screens). Cannot deadlock: workers take no lock.
static func finish() -> int:
	var kept := 0
	for key in _jobs.keys():
		var job: Job = _jobs[key]
		WorkerThreadPool.wait_for_task_completion(job.task)
		_jobs.erase(key)
		if GameWorldGen.install_surface_chunk(job.seed_value, job.cx, job.cz, job.values):
			installed += 1
			kept += 1
	return kept


static func pending() -> int:
	return _jobs.size()


## Drops the target and the jobs (a new game, a test).
static func reset() -> void:
	drain()
	_have_target = false
	_queue = []
	_qi = 0
	_seed = -1


## Keeps the land round a tile worked out: call it each frame the heir (or the camera) stands on a tile. When the chunk the tile is in
## changes it plans the chunks within `reach` (nearest first), lets go of those beyond `keep`, and every call it takes finished work into the
## store and starts more (threads) or works a few inline (sync). Cheap when nothing is left to do.
static func follow(seed_value: int, tx: int, tz: int) -> void:
	var m := effective()
	if m == Mode.OFF:
		return
	var cx := tx >> GameWorldGen.SURF_SHIFT
	var cz := tz >> GameWorldGen.SURF_SHIFT
	if seed_value != _seed:
		drain()
		_seed = seed_value
		_have_target = false
	if not _have_target or cx != _tcx or cz != _tcz:
		_have_target = true
		_tcx = cx
		_tcz = cz
		_plan()
	pump(m)


static func _plan() -> void:
	var s := settings()
	var reach := int(s["reach"])
	forgotten += GameWorldGen.forget_surface_beyond(_tcx, _tcz, int(s["keep"]))
	_queue = []
	_qi = 0
	for dz in range(-reach, reach + 1):
		for dx in range(-reach, reach + 1):
			_queue.append(Vector2i(_tcx + dx, _tcz + dz))
	_queue.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		var da := (a.x - _tcx) * (a.x - _tcx) + (a.y - _tcz) * (a.y - _tcz)
		var db := (b.x - _tcx) * (b.x - _tcx) + (b.y - _tcz) * (b.y - _tcz)
		return da < db if da != db else (a.y < b.y if a.y != b.y else a.x < b.x))


## One step: take finished jobs, then start more or work a few inline.
static func pump(m: int = -1) -> void:
	if m < 0:
		m = effective()
	if m == Mode.OFF or not _have_target:
		return
	var s := settings()
	if m == Mode.THREADED:
		poll()
		var room := int(s["inflight"]) - _jobs.size()
		while room > 0 and _qi < _queue.size():
			var c: Vector2i = _queue[_qi]
			_qi += 1
			if request(_seed, c.x, c.y):
				room -= 1
	else:
		var left := int(s["per_pump"])
		while left > 0 and _qi < _queue.size():
			var c: Vector2i = _queue[_qi]
			_qi += 1
			if fill_now(_seed, c.x, c.y):
				left -= 1


static func validate(s: Dictionary) -> Array:
	if not s.has("stream") or typeof(s["stream"]) != TYPE_DICTIONARY:
		return ["worldgen.json: settings.stream is missing"]
	var t: Dictionary = s["stream"]
	for k in ["reach", "keep", "inflight", "per_pump"]:
		if not t.has(k) or typeof(t[k]) not in [TYPE_INT, TYPE_FLOAT]:
			return ["worldgen.json: settings.stream.%s is missing or not a number" % k]
	var bad: Array = []
	if int(t["reach"]) < 1 or int(t["reach"]) > 32 or int(t["keep"]) <= int(t["reach"]) or int(t["keep"]) > 64:
		bad.append("worldgen.json: settings.stream.reach must be 1 to 32 and keep above reach, at most 64 (chunks)")
	if int(t["inflight"]) < 1 or int(t["inflight"]) > 64 or int(t["per_pump"]) < 1 or int(t["per_pump"]) > 16:
		bad.append("worldgen.json: settings.stream.inflight must be 1 to 64 and per_pump 1 to 16")
	var wide := 2 * int(t["keep"]) + 1
	if wide * wide > int(s.get("surface_chunks", 0)):
		bad.append("worldgen.json: settings.stream.keep must leave the kept square (2 * keep + 1 chunks a side) inside settings.surface_chunks")
	return bad
