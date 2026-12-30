## The festivals' music (data/ui/sound.json, `scape.festival` of soundscape.json): the tunes rendered and measured (length, the seam of the loop, the peak and the
## loudness against the town's own theme, no silence, every note of the scale, no two alike), which one plays where, how loud by how near the feast fire is, and that
## it gives way to a fight, to indoors, to a raid and to the music's own setting. How long a tune takes to make is printed; in a window that is a worker thread's work.
## Run: godot --headless --path . -s res://tests/test_game_festival_music.gd
extends SceneTree

const Sound := preload("res://ui/play/sound.gd")
const SoundScape := preload("res://ui/play/sound_scape.gd")
const UiSettings := preload("res://ui/play/ui_settings.gd")

var checks := 0
var fails := 0


func ok(cond: bool, what: String) -> void:
	checks += 1
	if not cond:
		fails += 1
		print("FAIL: ", what)


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	GameData.load_all()
	UiSettings.path = "user://test_festival_music.cfg"
	DirAccess.remove_absolute(UiSettings.path)
	test_data()
	test_tunes()
	test_place()
	await test_player()
	DirAccess.remove_absolute(UiSettings.path)
	print("festival music tests: %d checks, %d failures" % [checks, fails])
	quit(1 if fails > 0 else 0)


func _tunes() -> Array:
	var f: Dictionary = SoundScape.data()["scape"]["festival"]
	return (f["own"] as Dictionary).values() + (f["lands"] as Dictionary).values()


func test_data() -> void:
	ok(Sound.validate().is_empty(), "the shipped data passes: %s" % str(Sound.validate()))
	var f: Dictionary = SoundScape.data()["scape"]["festival"]
	for bad in [["near", -1.0], ["beyond", 90.0], ["faint", 0.0], ["own", {}], ["own", (f["own"] as Dictionary).merged({"harvest_home": "no_such"}, true)], ["lands", {}], ["lands", (f["lands"] as Dictionary).merged({"moon": "feast_plains"})]]:
		var was: Variant = f[bad[0]]
		f[bad[0]] = bad[1]
		ok(not Sound.validate().is_empty(), "%s %s is caught" % [bad[0], str(bad[1]).left(40)])
		f[bad[0]] = was
	var t: Dictionary = Sound.data()["tracks"]["feast_crown"]
	var notes: Array = t["notes"]
	t["notes"] = [66] + notes
	ok(Sound.validate().any(func(l): return str(l).contains("not of its scale")), "a note off the scale is caught")
	t["notes"] = notes
	ok(Sound.validate().is_empty(), "(as it was)")


## [peak, loudness (root mean square), the longest quiet in seconds, the biggest step between two samples]
func _measure(s: PackedFloat32Array, rate: int) -> Array:
	var peak := 0.0
	var sum := 0.0
	var quiet := 0
	var longest := 0
	for i in s.size():
		var v := absf(s[i])
		peak = maxf(peak, v)
		sum += v * v
		quiet = quiet + 1 if v < 0.002 else 0
		longest = maxi(longest, quiet)
	return [peak, sqrt(sum / s.size()), float(longest) / rate]


func test_tunes() -> void:
	var rate := Sound.rate_of("town")
	var town := _measure(Sound.samples(Sound.def_of("town"), rate), rate)
	var battle := _measure(Sound.samples(Sound.def_of("battle"), rate), rate)
	print("  %-16s peak %.2f loudness %.3f" % ["town", town[0], town[1]])
	print("  %-16s peak %.2f loudness %.3f" % ["battle", battle[0], battle[1]])
	var tunes := _tunes()
	var heard := {}
	for name in tunes:
		var def := Sound.def_of(name)
		var t := Time.get_ticks_usec()
		var s := Sound.samples(def, rate)
		var took := Time.get_ticks_usec() - t
		var m := _measure(s, rate)
		var secs := float(s.size()) / rate
		var seam := absf(s[0] - s[s.size() - 1])
		print("  %-16s peak %.2f loudness %.3f, %.1f s, seam %.4f, longest quiet %.2f s, made in %d ms" % [name, m[0], m[1], secs, seam, m[2], took / 1000])
		ok(secs >= 12.0 and secs <= 16.0, "%s lasts %.1f seconds" % [name, secs])
		ok(seam < 0.01 and absf(s[0]) < 0.01, "%s joins its own beginning without a click (%.4f)" % [name, seam])
		ok(m[0] > 0.2 and m[0] <= maxf(float(town[0]), 0.56) + 0.0001, "%s peaks at %.2f, like the rest of the music" % [name, m[0]])
		ok(m[1] > float(town[1]) * 0.5 and m[1] < float(town[1]) * 1.6, "%s is about as loud as the town's theme (%.3f of %.3f)" % [name, m[1], town[1]])
		ok(float(m[2]) < 0.45, "%s is never silent (%.2f s at the most)" % [name, m[2]])
		ok(def.has("scale") and (def["scale"] as Array).size() <= 8, "%s has a scale" % name)
		for n in def["notes"]:
			for v in (n if typeof(n) == TYPE_ARRAY else [n]):
				ok((def["scale"] as Array).has(float(int(v) % 12)), "%s: %d is of the scale" % [name, int(v)]) if int(v) != 0 else null
		var line := str(def["notes"])
		ok(not heard.has(line), "%s is a tune of its own" % name)
		heard[line] = true
	ok(tunes.size() == 12 and heard.size() == 12, "a tune for each home festival and each land")


## The clock at an hour of a town's next festival day.
func _at(d: GameDynasty, place: String, hour: float) -> void:
	var day := float(GameDay.setting("day_seconds"))
	for i in 40:
		d.world_seconds = day * (float(i) + fposmod(hour / 24.0 - float(GameDay.setting("start_phase")), 1.0))
		if GameFestival.days_to(d, place) == 0:
			return


func test_place() -> void:
	var d := GameDynasty.new_game(77, "Tess", "warrior", "faetouched", "human")
	d.pending_event = {}
	var sb := GameSandbox.start(d)
	var own: Dictionary = SoundScape.data()["scape"]["festival"]["own"]
	for place in GameTownLife.towns():
		_at(d, place, 12.0)
		var f: Dictionary = GameTownLife.fires(d)[0]
		var fire := Vector2i(int(f["x"]), int(f["z"]))
		var wall := GameWalls.radius(place)
		var was := 2.0
		for far in [0.0, 5.0, wall * 0.4, wall * 0.7, wall - 1.0, wall + 5.0]:
			sb.heir = fire + Vector2i(int(far), 0)
			var ctx := SoundScape.context(d, sb)
			var lv := SoundScape.track_level(ctx)
			ok(SoundScape.track(ctx) == str(own[f["festival"]]), "%s plays the %s's own tune %d tiles off" % [place, f["festival"], far])
			ok(lv <= was + 0.0001 and lv > 0.0 and (lv == 1.0) == (far <= 5.0), "%d tiles from the fire it is at %.2f" % [far, lv])
			was = lv
		ok(was <= float(SoundScape.data()["scape"]["festival"]["faint"]) + 0.02, "faint at the town's edge (%.2f)" % was)
		sb.heir = fire + Vector2i(int(wall) + 20, 0)
		ok(not str(SoundScape.track(SoundScape.context(d, sb))).begins_with("feast_"), "and lost out in the fields")
		sb.heir = fire
		sb.standoff = {"town": place, "phase": "march"}
		ok(SoundScape.track(SoundScape.context(d, sb)) == "town", "nobody plays with a host at the gate")
		sb.standoff = {}
		var ctx := SoundScape.context(d, sb)
		ctx["fight"] = true
		ok(SoundScape.track(ctx) == "battle" and SoundScape.track_level(ctx) == 1.0, "a fight has its own music, at full")
		_at(d, place, 5.0)
		ok(SoundScape.track(SoundScape.context(d, sb)) == "town", "nor is there any before the festival has begun")
	for land in GameFestival.data()["lands"]:
		ok(SoundScape.feast_track("far_kite_day", str(land)) == "feast_" + str(land), "a far town in the %s plays its land's" % land)
	_at(d, "hearthmere", 12.0)
	var t := Time.get_ticks_usec()
	for i in 100:
		SoundScape.feast(d, sb)
	print("  where the music comes from: %d us, ten times a second" % ((Time.get_ticks_usec() - t) / 100))


func test_player() -> void:
	var s: Node = Sound.new()
	s.clock = 100.0
	root.add_child(s)
	await process_frame
	s.instant_fades = false
	s.music("town")
	s.step_fades(5.0)
	s.music("feast_harvest", 0.2)
	ok(s._mgain[s._mi] == 0.0, "the tune begins at nothing")
	s.step_fades(0.16)
	ok(s._mgain[s._mi] > 0.05 and s._mgain[1 - s._mi] < 1.0, "and swells as the town's theme goes")
	s.step_fades(5.0)
	ok(absf(s._mgain[s._mi] - 0.2) < 0.001 and s._mname[1 - s._mi] == "", "as far as it is heard from there")
	ok(absf(s._music.volume_db - (Sound.db("music") + linear_to_db(0.2))) < 0.01, "under the player's own volume")
	var quiet: float = s._music.volume_db
	s.music("feast_harvest", 1.0)
	ok(s._mgain[s._mi] < 0.21, "a step nearer it does not leap")
	s.step_fades(5.0)
	ok(s._mgain[s._mi] == 1.0 and s._music.volume_db > quiet and s.music_log == ["town", "feast_harvest"], "it grows, and is the same tune playing on")
	s.music("battle")
	s.step_fades(5.0)
	ok(s.playing == "battle" and s._mgain[s._mi] == 1.0 and s._mname[1 - s._mi] == "", "a fight takes its place, at full")
	s.music("feast_harvest", 0.5)
	var ids: Array = Sound.level_ids()
	var was := Sound.db("music")
	Sound.set_level("music", str(ids[0]))
	s.refresh()
	s.step_fades(5.0)
	ok(absf(s._music.volume_db - (Sound.db("music") + linear_to_db(0.5))) < 0.01 and Sound.db("music") != was, "it follows the music's volume option")
	Sound.set_on("music", false)
	s.refresh()
	s.step_fades(5.0)
	ok(s.playing == "" and s._mname == ["", ""], "and is off when music is off")
	Sound.set_on("music", true)
	s.refresh()
	s.step_fades(5.0)
	ok(s.playing == "feast_harvest" and absf(s._mgain[s._mi] - 0.5) < 0.001, "and back as loud as it was")
	Sound.forget()
	s.force_threads = true
	var t := Time.get_ticks_usec()
	s.music("feast_tide", 1.0)
	var took := Time.get_ticks_usec() - t
	ok(s._mname[s._mi] == "feast_harvest" and took < 20000, "in a window a tune is made on a worker thread: asking takes %d us and what plays goes on" % took)
	for i in 600:
		if s._mname[s._mi] == "feast_tide":
			break
		await create_timer(0.01).timeout
		s._poll()
	ok(s._mname[s._mi] == "feast_tide", "until it is ready")
	s.free()
