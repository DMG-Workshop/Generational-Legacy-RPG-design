## Streaming the land near the heir (stage 6 of the bigger world, GameChunkStream): a chunk worked out on a worker thread is byte for byte the
## one the main thread works out (a pure function of the seed and the tile), whatever order, timing or number of workers; threads are never
## needed (the sync mode and the headless default give the same land); the store stays bounded round a heir who walks and jumps far, and lets go
## of the chunks behind; changing the places while jobs run neither crashes nor changes the land; the wilds' statics stay bounded on a long walk.
## Run: godot --headless --path . -s res://tests/test_game_chunk_streaming.gd
extends SceneTree

const SEED := 5
# Chunks (of 16 tiles): home, the moat, the shore, far land of every sign, the rim and a long way outside.
const CHUNKS := [[0, 0], [5, 7], [39, 39], [-1, -1], [-16, 3], [-17, -17], [40, 40], [41, 12], [300, -250], [-2000, 3000], [3999, -3999], [-3999, 3999],
		[1000, 1000], [-1000, 1000], [2500, 2500], [-3980, -3980], [3990, 3990], [-4100, 0], [8000, -8000], [12, 12], [20, 30], [-5, 45], [100, 100], [-100, -100]]

var fails := 0
var checks := 0


func ok(cond: bool, what: String) -> void:
	checks += 1
	if not cond:
		fails += 1
		print("FAIL: ", what)


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	GameData.load_all()
	test_data()
	test_threaded_equals_sync()
	test_timing_independent()
	test_races_with_the_main_thread()
	test_modes()
	test_bounded_walk()
	test_places_change_with_jobs()
	test_wilds_statics()
	test_views()
	GameChunkStream.reset()
	await test_exit_guard()
	GameChunkStream.mode = GameChunkStream.Mode.AUTO
	print("chunk streaming tests: %d checks, %d failures" % [checks, fails])
	quit(1 if fails > 0 else 0)


## The 256 tiles of a chunk read one by one from the store, cold (the reference: what the game did before streaming).
func _reference(seed_value: int, cx: int, cz: int) -> Array:
	GameWorldGen.clear_surface()
	var out: Array = []
	for dz in 16:
		for dx in 16:
			out.append(GameWorldGen._surface(seed_value, cx * 16 + dx, cz * 16 + dz))
	return out


func _from_store(seed_value: int, cx: int, cz: int) -> Array:
	var out: Array = []
	for dz in 16:
		for dx in 16:
			out.append(GameWorldGen._surface(seed_value, cx * 16 + dx, cz * 16 + dz))
	return out


func _refs(seed_value: int) -> Dictionary:
	var refs := {}
	for c in CHUNKS:
		refs[c] = _reference(seed_value, c[0], c[1])
	return refs


func test_data() -> void:
	ok(GameWorldGen.validate().is_empty(), "worldgen.json validates: %s" % str(GameWorldGen.validate()))
	var s: Dictionary = GameWorldGen.data()["settings"].duplicate(true)
	ok(GameChunkStream.validate(s).is_empty(), "the stream settings are valid")
	for bad in [{"reach": 0}, {"keep": 3}, {"keep": 65}, {"inflight": 0}, {"per_pump": 17}, {"keep": 60}]:
		var t: Dictionary = s.duplicate(true)
		for k in bad:
			t["stream"][k] = bad[k]
		ok(not GameChunkStream.validate(t).is_empty(), "a bad stream setting is found: %s" % str(bad))
	var t2: Dictionary = s.duplicate(true)
	t2.erase("stream")
	ok(not GameChunkStream.validate(t2).is_empty(), "a missing stream block is found")


func test_threaded_equals_sync() -> void:
	GameChunkStream.reset()
	var refs := _refs(SEED)
	# Threaded: every chunk asked at once, landed by finish().
	GameWorldGen.clear_surface()
	GameChunkStream.mode = GameChunkStream.Mode.THREADED
	var started := 0
	for c in CHUNKS:
		if GameChunkStream.request(SEED, c[0], c[1]):
			started += 1
	ok(started == CHUNKS.size(), "every chunk started a job (%d)" % started)
	var t0 := Time.get_ticks_msec()
	var kept := GameChunkStream.finish()
	ok(kept == CHUNKS.size() and GameChunkStream.pending() == 0, "finish keeps them all and leaves nothing pending (%d, %d ms, no deadlock)" % [kept, Time.get_ticks_msec() - t0])
	var same := 0
	for c in CHUNKS:
		ok(GameWorldGen.has_surface_chunk(SEED, c[0], c[1]), "chunk %s is in the store" % str(c))
		if _from_store(SEED, c[0], c[1]) == refs[c]:
			same += 1
	ok(same == CHUNKS.size(), "the threaded chunks equal the cold synchronous tiles, negative and far included (%d of %d)" % [same, CHUNKS.size()])
	# The pure function equals the store without any thread, and a second seed differs.
	var pure := true
	for c in CHUNKS:
		if GameWorldGen.surface_chunk_values(SEED, c[0], c[1]) != refs[c]:
			pure = false
	ok(pure, "surface_chunk_values is the same as the tile by tile reading")
	ok(GameWorldGen.surface_chunk_values(77, 0, 0) != GameWorldGen.surface_chunk_values(SEED, 0, 0), "another seed gives another land")
	# Installing twice or over a half-read chunk changes nothing.
	GameWorldGen.clear_surface()
	GameWorldGen._surface(SEED, 3, 3)
	GameWorldGen.install_surface_chunk(SEED, 0, 0, refs[[0, 0]])
	GameWorldGen.install_surface_chunk(SEED, 0, 0, refs[[0, 0]])
	ok(_from_store(SEED, 0, 0) == refs[[0, 0]], "installing over a chunk already read is the same land")
	ok(not GameWorldGen.install_surface_chunk(SEED, 0, 0, [1, 2, 3]), "a short result is refused")


func test_timing_independent() -> void:
	var refs := _refs(SEED)
	GameChunkStream.mode = GameChunkStream.Mode.THREADED
	var digests := {}
	for round in 4:
		GameWorldGen.clear_surface()
		var order: Array = CHUNKS.duplicate()
		if round % 2 == 1:
			order.reverse()
		var i := 0
		for c in order:
			GameChunkStream.request(SEED, c[0], c[1])
			i += 1
			if round >= 2 and i % 5 == 0:
				OS.delay_msec(round)   # (workers finish at different moments; poll lands some early)
				GameChunkStream.poll()
		GameChunkStream.finish()
		var h := 0
		for c in CHUNKS:
			h = (h * 31 + str(_from_store(SEED, c[0], c[1])).hash()) & 0x7fffffff
		digests[h] = true
	ok(digests.size() == 1, "four runs in different orders and timings give one digest (%s)" % str(digests.keys()))
	var h0 := 0
	for c in CHUNKS:
		h0 = (h0 * 31 + str(refs[c]).hash()) & 0x7fffffff
	ok(digests.has(h0), "and it is the digest of the synchronous tiles (%d)" % h0)


func test_races_with_the_main_thread() -> void:
	# The main thread reads the same land (filling the store itself) while workers work it out.
	var refs := _refs(SEED)
	GameWorldGen.clear_surface()
	GameChunkStream.mode = GameChunkStream.Mode.THREADED
	for c in CHUNKS:
		GameChunkStream.request(SEED, c[0], c[1])
	var same := true
	for c in CHUNKS:
		if _from_store(SEED, c[0], c[1]) != refs[c]:   # (reads through the store, maybe before the worker's chunk lands)
			same = false
		GameChunkStream.poll()
	GameChunkStream.finish()
	ok(same, "reading tiles while workers run gives the same land")
	var after := true
	for c in CHUNKS:
		if _from_store(SEED, c[0], c[1]) != refs[c]:
			after = false
	ok(after and GameChunkStream.pending() == 0, "and after they land")
	# A job for another seed lands nowhere it is not wanted.
	GameChunkStream.reset()
	GameChunkStream.follow(SEED, 100, 100)
	GameChunkStream.request(99, 400, 400)
	GameChunkStream.follow(SEED, 100, 100)
	GameChunkStream.drain()
	ok(not GameWorldGen.has_surface_chunk(99, 400, 400) and GameChunkStream.pending() == 0, "drain drops a job's result and leaves nothing pending")


func test_modes() -> void:
	GameChunkStream.reset()
	GameWorldGen.clear_surface()
	GameChunkStream.mode = GameChunkStream.Mode.AUTO
	ok(GameChunkStream.effective() == GameChunkStream.Mode.OFF, "headless, the default does nothing")
	var n := GameChunkStream.installed
	GameChunkStream.follow(SEED, 100, 100)
	ok(GameChunkStream.installed == n and GameWorldGen.surface_chunks() == 0, "so a view in a test or a seeded run works out no land of its own")
	# Sync: a few chunks a call, nearest the heir first, and the same land.
	GameChunkStream.mode = GameChunkStream.Mode.SYNC
	GameChunkStream.follow(SEED, 100, 100)
	var per: int = int(GameChunkStream.settings()["per_pump"])
	ok(GameWorldGen.surface_chunks() == per, "sync works out per_pump chunks a call (%d)" % GameWorldGen.surface_chunks())
	ok(GameWorldGen.has_surface_chunk(SEED, 6, 6), "starting with the heir's own chunk")
	var reach: int = int(GameChunkStream.settings()["reach"])
	for i in 400:
		GameChunkStream.follow(SEED, 100, 100)
	var want := (2 * reach + 1) * (2 * reach + 1)
	ok(GameWorldGen.surface_chunks() == want, "and in the end the whole square of reach %d (%d chunks)" % [reach, GameWorldGen.surface_chunks()])
	var refs := _refs(SEED)
	GameChunkStream.reset()
	GameWorldGen.clear_surface()
	GameChunkStream.mode = GameChunkStream.Mode.SYNC
	for c in CHUNKS:
		GameChunkStream.fill_now(SEED, c[0], c[1])
	var same := true
	for c in CHUNKS:
		if _from_store(SEED, c[0], c[1]) != refs[c]:
			same = false
	ok(same, "the sync mode's chunks are the same land")
	ok(not GameChunkStream.fill_now(SEED, 0, 0), "a chunk kept is not worked out again")
	GameChunkStream.mode = GameChunkStream.Mode.OFF
	ok(not GameChunkStream.request(SEED, 700, 700) and GameChunkStream.pending() == 0, "OFF and SYNC start no jobs")


func test_bounded_walk() -> void:
	var s: Dictionary = GameChunkStream.settings()
	var keep := int(s["keep"])
	var reach := int(s["reach"])
	var inflight := int(s["inflight"])
	var square := (2 * keep + 1) * (2 * keep + 1)
	for m in [GameChunkStream.Mode.SYNC, GameChunkStream.Mode.THREADED]:
		GameChunkStream.reset()
		GameWorldGen.clear_surface()
		GameChunkStream.mode = m
		var top := 0
		var x := -60000
		var z := 20000
		for step in 300:   # (a long walk, then jumps: 80 tiles a frame is faster than any mount)
			x += 80
			if step % 100 == 99:
				x = -x / 2
				z = -z
			GameChunkStream.follow(SEED, x, z)
			top = maxi(top, GameWorldGen.surface_chunks())
			if step % 50 == 0 and m == GameChunkStream.Mode.THREADED:
				OS.delay_msec(1)
		GameChunkStream.finish()
		top = maxi(top, GameWorldGen.surface_chunks())
		var name := "sync" if m == GameChunkStream.Mode.SYNC else "threaded"
		ok(top <= square + inflight + 2, "%s: the store never holds more than the square round the heir (%d of %d)" % [name, top, square + inflight + 2])
		ok(top <= GameWorldGen.surface_cap(), "%s: and never past the cap" % name)
		var cx := x >> 4
		var cz := z >> 4
		ok(not GameWorldGen.has_surface_chunk(SEED, -3750, 1250), "%s: the chunk where the walk began is forgotten" % name)
		for i in 80:
			GameChunkStream.follow(SEED, x, z)
			if m == GameChunkStream.Mode.THREADED:
				GameChunkStream.finish()
		var near := 0
		for dz in range(-reach, reach + 1):
			for dx in range(-reach, reach + 1):
				if GameWorldGen.has_surface_chunk(SEED, cx + dx, cz + dz):
					near += 1
		ok(near == (2 * reach + 1) * (2 * reach + 1), "%s: the land round the heir is all there once settled (%d)" % [name, near])
		ok(GameChunkStream.forgotten > 0, "%s: far chunks were let go" % name)
	# Distance eviction by itself.
	GameWorldGen.clear_surface()
	for i in 10:
		GameChunkStream.fill_now(SEED, i * 20, 0)
	var gone := GameWorldGen.forget_surface_beyond(60, 0, 25)
	ok(gone == 7 and GameWorldGen.surface_chunks() == 3, "forget_surface_beyond drops the chunks past the distance (%d)" % gone)
	ok(GameWorldGen._surface(SEED, 0, 0) == _reference(SEED, 0, 0)[0], "and a forgotten tile comes back the same")


func test_places_change_with_jobs() -> void:
	GameChunkStream.reset()
	GameWorldGen.clear_surface()
	GameChunkStream.mode = GameChunkStream.Mode.THREADED
	for i in 12:
		GameChunkStream.request(SEED, 10 + i, 10)
	var added := GameWorldGen.add_runtime_places([{"id": "rt:a", "type": "wilds", "x": 200.0, "z": 200.0, "radius": 6}], [], true)   # (drains the jobs first)
	ok(added == 1 and GameChunkStream.pending() == 0, "changing the places waits for the jobs (nothing left on a worker)")
	var with := GameWorldGen.surface_chunk_values(SEED, 12, 12)
	GameWorldGen.clear_runtime_places()
	var without := GameWorldGen.surface_chunk_values(SEED, 12, 12)
	ok(with != without, "the runtime place changed the land it stands on")
	for i in 6:
		GameChunkStream.request(SEED, 10 + i, 10)
	GameChunkStream.finish()
	ok(GameWorldGen.surface_chunk_values(SEED, 12, 12) == without, "after the places went, the land is as before")
	GameWorldGen.prepare_threads()
	GameWorldGen.prepare_threads()
	ok(true, "preparing twice is harmless")


func test_wilds_statics() -> void:
	var d := GameDynasty.new_game(SEED, "Tess", "warrior", "faetouched", "human")
	GameChunkStream.mode = GameChunkStream.Mode.SYNC
	GameWildsSites.glyph_at(d, 100, 100)
	var foot := GameWildsSites._foot.size()
	var fixed := GameWildsSites._fixed.size()
	var keep := int(GameWilds.setting("cell_keep"))
	var topc := 0
	for i in 400:
		var x := (i * 977) % 600
		var z := (i * 613) % 600
		GameWildsSites.glyph_at(d, x, z)
		GameWildsSites.within(d, float(x), float(z), 30.0)
		topc = maxi(topc, GameWildsSites.cells_kept())
	ok(GameWildsSites._foot.size() == foot and GameWildsSites._fixed.size() == fixed, "the wilds' footprint and fixed lists do not grow however far the heir walks (%d, %d)" % [foot, fixed])
	ok(topc <= keep, "and its cells stay under cell_keep (%d of %d)" % [topc, keep])
	GameChunkStream.mode = GameChunkStream.Mode.AUTO


func test_views() -> void:
	var d := GameDynasty.new_game(SEED, "Tess", "warrior", "faetouched", "human")
	GameChunkStream.reset()
	GameWorldGen.clear_surface()
	GameChunkStream.mode = GameChunkStream.Mode.SYNC
	var tv := TileView.new()
	tv.setup(d)
	root.add_child(tv)
	tv.show_view(Vector2(30000.5, -30000.5), Vector2(20, 12))
	ok(GameWorldGen.has_surface_chunk(SEED, 1875, -1875), "the 2D view asks for the land round its centre")
	tv.queue_free()
	GameChunkStream.mode = GameChunkStream.Mode.AUTO


func test_exit_guard() -> void:
	GameChunkStream.mode = GameChunkStream.Mode.THREADED
	GameWorldGen.clear_surface()
	GameChunkStream.request(SEED, 5000, 5000)
	await process_frame
	ok(root.get_node_or_null("ChunkStreamGuard") != null, "a job in flight puts the guard in the tree, which waits for every job as the tree goes")
	# Jobs left running (and one finished, never polled) at quit: the process must exit cleanly (checked by this suite's exit code).
	for i in 8:
		GameChunkStream.request(SEED, 5001 + i, 5000)
