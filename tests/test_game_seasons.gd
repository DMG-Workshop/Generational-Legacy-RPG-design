## Seasons (GameWorld.season_index, advance, seasons_turned): every season comes round however time passes, by the
## text game's whole-year rests and actions, by the open world's clock spans, by half-year travel and by the autopilot;
## short passings (a rest at camp) only add up in the year; the weather follows the season; and saves keep the season,
## an old save with no seasons_turned loads in the season it was in, and a damaged value loads clean.
## Run: godot --headless --path . -s res://tests/test_game_seasons.gd
extends SceneTree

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
	test_turning()
	test_rests()
	test_clock()
	test_autopilot()
	test_weather()
	test_saving()
	print("season tests: %d checks, %d failures" % [checks, fails])
	quit(1 if fails > 0 else 0)


func _dyn(seed_val: int = 38) -> GameDynasty:
	var d := GameDynasty.new_game(seed_val, "Tess", "warrior", "faetouched", "human")
	d.pending_event = {}
	return d


func _ids(seen: Dictionary) -> Array:
	var out: Array = seen.keys()
	out.sort()
	return out


func test_turning() -> void:
	var r := RandomNumberGenerator.new()
	r.seed = 1
	var w := GameWorld.new()
	ok(w.season()["id"] == "spring" and w.seasons_turned == 0, "a new world starts in spring")
	w.advance(1.0, r)
	ok(w.season()["id"] == "summer", "a whole year turns the season one on")
	w.advance(2.0, r)
	ok(w.season()["id"] == "autumn", "and so do two")
	w.advance(0.25, r)
	ok(w.season()["id"] == "winter" and w.seasons_turned == 2, "a quarter year moves on by the year itself")
	w.advance(0.5, r)
	ok(w.season()["id"] == "summer", "half a year moves two seasons")
	var before := w.season_index()
	for i in 10:
		w.advance(0.02, r)
	ok(w.season_index() == before, "short passings (a camp rest) do not turn the season")
	for i in 3:
		w.advance(0.02, r)
	ok(w.season_index() == (before + 1) % 4, "but add up in the year until a quarter goes by")
	ok(w.seasons_turned >= 0 and w.seasons_turned < 4, "the count stays within a year's seasons")


func test_rests() -> void:
	var d := _dyn()
	var seen := {}
	for i in 12:
		d.pending_event = {}
		d.rest()
		seen[str(d.world.season()["id"])] = true
	ok(_ids(seen) == ["autumn", "spring", "summer", "winter"], "twelve rests see every season (seed 38): %s" % str(_ids(seen)))
	ok(d.world.date_text().begins_with(str(d.world.season()["name"])), "the date names the season: %s" % d.world.date_text())


func test_clock() -> void:
	var d := _dyn()
	var seen := {}
	var quarter := GameClock.seconds_per_year() * 0.25
	for i in 12 * 4:
		d.pending_event = {}
		GameClock.feed(d, quarter)
		seen[str(d.world.season()["id"])] = true
	ok(_ids(seen) == ["autumn", "spring", "summer", "winter"], "quarter-year clock feeds see every season: %s" % str(_ids(seen)))
	d = _dyn()
	seen = {}
	for i in 12:
		d.pending_event = {}
		GameClock.feed(d, GameClock.seconds_per_year())
		seen[str(d.world.season()["id"])] = true
	ok(_ids(seen) == ["autumn", "spring", "summer", "winter"], "and so do whole-span feeds: %s" % str(_ids(seen)))


func test_autopilot() -> void:
	var d := GameDynasty.new_game(38, "", "warrior", "faetouched", "human")
	var seen := {}
	var steps := 0
	while steps < 600:
		if d.state == "succession":
			GameBot.choose_best(d)
		elif d.state != "life":
			break
		GameBot.step(d)
		steps += 1
		seen[str(d.world.season()["id"])] = true
	ok(_ids(seen) == ["autumn", "spring", "summer", "winter"], "the autopilot lives through every season (%d steps): %s" % [steps, str(_ids(seen))])


func test_weather() -> void:
	var r := RandomNumberGenerator.new()
	r.seed = 7
	var w := GameWorld.new()
	var by_season := {}
	for i in 400:
		w.advance(1.0, r)
		var s := str(w.season()["id"])
		if not by_season.has(s):
			by_season[s] = {}
		by_season[s][w.weather_id] = true
	ok(by_season.size() == 4, "every season gets weather")
	ok(by_season.get("winter", {}).has("snow") and not by_season.get("summer", {}).has("snow") and not by_season.get("spring", {}).has("snow"), "snow falls in winter, never in spring or summer: %s" % str(by_season))
	ok(by_season.get("summer", {}).has("heat") and not by_season.get("winter", {}).has("heat"), "heat waves come in summer only")


func test_saving() -> void:
	var d := _dyn()
	d.rest()
	d.pending_event = {}
	d.rest()
	var s := str(d.world.season()["id"])
	var saved := d.world.to_dict()
	ok(saved.has("seasons_turned"), "a world whose season has turned saves the count")
	var back := GameWorld.from_dict(JSON.parse_string(JSON.stringify(saved)))
	ok(str(back.season()["id"]) == s and back.seasons_turned == d.world.seasons_turned, "and loads in the same season, through text")
	var whole := GameDynasty.from_dict(JSON.parse_string(JSON.stringify(d.to_dict())))
	ok(str(whole.world.season()["id"]) == s, "a whole house loads in its season")
	ok(not GameWorld.new().to_dict().has("seasons_turned"), "a world that never turned saves no key")
	var old := saved.duplicate(true)
	old.erase("seasons_turned")
	old["year"] = 5842.0
	var o := GameWorld.from_dict(JSON.parse_string(JSON.stringify(old)))
	ok(o.seasons_turned == 0 and str(o.season()["id"]) == "spring", "an old save with no count loads in the season it was in")
	o.advance(1.0, RandomNumberGenerator.new())
	ok(str(o.season()["id"]) == "summer", "and its seasons turn from there")
	for bad in ["three", -1, 9, 2.5, null, [], {}]:
		var b := saved.duplicate(true)
		b["seasons_turned"] = bad
		var w := GameWorld.from_dict(JSON.parse_string(JSON.stringify(b)))
		ok(w.seasons_turned >= 0 and w.seasons_turned < 4 and not w.season().is_empty(), "a damaged count (%s) loads clean: %d" % [str(bad), w.seasons_turned])
	for path in ["res://tests/fixtures/old_save_pr3_life.json", "res://tests/fixtures/old_save_pr4_life.json"]:
		var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
		if typeof(raw) != TYPE_DICTIONARY:
			ok(false, "%s reads" % path)
			continue
		var h := GameDynasty.from_dict(raw)
		ok(h.world.seasons_turned == 0 and str(h.world.season()["id"]) == str(GameData.world["seasons"][h.world.quarter()]["id"]), "%s loads in its old season" % path.get_file())
