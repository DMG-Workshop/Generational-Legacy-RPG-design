## The family's traffic in the open world (GameTraffic, data/world/traffic.json): the data and ways to break it; a caravan of the house's is on
## the road its rule says, from the day it set out to the day it is home, moving without a jump and never saved as a place; an old save's too;
## clicked it says what it carries; one the rule will have robbed is found beset (the very roll of the year it is due), and driving the bandits
## off keeps its gold; the roads the house built are paved where the old ones ran, their fords bridged, quicker to walk only in a game with the
## rule, and drawn again when one is finished; the season's herds cross their place on the hour and the season's heading, near the heir only,
## are watched and hunted by GameBeasts' own rule. No die of the dynasty's is drawn by any of it.
## Run: godot --headless --path . -s res://tests/test_game_traffic.gd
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
	test_data()
	test_trip()
	test_old_save()
	test_talk_and_map()
	test_beset()
	test_roads()
	test_road_views()
	test_herds()
	test_hunt()
	test_saves()
	print("traffic tests: %d checks, %d failures" % [checks, fails])
	quit(1 if fails > 0 else 0)


func _fresh(seed_value: int = 7) -> GameDynasty:
	var d := GameDynasty.new_game(seed_value, "Tess", "warrior", "faetouched", "human")
	d.world_gen = 2   # (the roads and towns these caravans were looked for on)
	GameWorldGen.sync(d)
	d.pending_event = {}
	d.world.year = 3.25
	d.world.location = "hearthmere"
	d.heir.gold = 5000
	d.heir.level = 30
	d.heir.full_heal()
	return d


## A caravan put on the house's books as GameEstate.send_caravan does.
func _send(d: GameDynasty, to: String, due: int, gold: int = 100, guard: bool = false, at: float = -1.0) -> Dictionary:
	var e := GameEstate.estate(d).duplicate()
	var list: Array = e.get("caravans", [])
	var cv := {"from": "hearthmere", "to": to, "gold": gold, "due": due, "guard": guard, "set": GameTraffic.now(d) if at < 0.0 else at}
	list.append(cv)
	e["caravans"] = list
	d.saga["estate"] = e
	return cv


func test_data() -> void:
	ok(GameTraffic.validate().is_empty(), "the traffic data is valid: %s" % str(GameTraffic.validate()))
	var dat := GameTraffic.data()
	for br in [["roads", "pace", 0.95], ["roads", "pace", "fast"], ["herds", "seen", 0], ["caravans", "tiles_per_hour", 0], ["herds", "headings", {}], ["caravans", "beset", {}], ["roads", "deck", {}], ["text", "herd", ""]]:
		var keep: Variant = dat[br[0]][br[1]]
		dat[br[0]][br[1]] = br[2]
		ok(not GameTraffic.validate().is_empty(), "%s.%s = %s is caught" % br)
		dat[br[0]][br[1]] = keep
	ok(GameTraffic.validate().is_empty(), "and mending it clears it")
	ok(GameTraffic.glyph_ids().size() == 17 and GameTraffic.glyph_ids().all(func(g): return TileView.kinds().has(g)), "sixteen pavings and the deck are kinds of the tile view")
	for l in GameFrontier.data()["roads"]["links"]:
		ok(GameTraffic.way(str(l["a"]), str(l["b"])).size() >= 2, "there is a way by road from %s to %s" % [l["a"], l["b"]])
	ok(GameTraffic.way("hearthmere", "ironford") == ["hearthmere", "greenvale", "ironford"], "the shortest way by road, through Greenvale")


func test_trip() -> void:
	var d := _fresh()
	var rng := d.rng.state
	ok(GameTraffic.trips(d).is_empty() and GameTraffic.wagons_in(d, GameWorldGen.home_bounds()).is_empty(), "a house with no caravan has none on the road")
	d.clock_carry = 0.0
	ok(GameEstate.send_caravan(d, "ironford", false)["ok"], "one is sent")
	d.saga["estate"]["caravans"][0]["due"] = 5
	d.saga["estate"]["caravans"][0].merge({"safe": false}, true)
	d.traffic_gen = 0
	ok(is_equal_approx(float(d.saga["estate"]["caravans"][0]["set"]), 3.25), "the day it set out is kept")
	var phases := {}
	var last := Vector2.INF
	var far := 0.0
	var off := 0.0
	for k in 201:   # two spans of the clock, a hundredth of one at a time
		d.world.year = 3.25 + floorf(float(k) / 100.0)
		d.clock_carry = float(k % 100) / 100.0
		if k == 200:
			d.world.year = 4.25
			d.clock_carry = 1.0
		var t := GameTraffic.trip(d, 0)
		phases[str(t["phase"])] = true
		var p := Vector2(float(t["x"]) - 0.5, float(t["z"]) - 0.5)
		if last != Vector2.INF:
			far = maxf(far, p.distance_to(last))
		last = p
		var near := INF
		for l in GameRoads.links():
			near = minf(near, GameRoads._line_distance(l, p))
		off = maxf(off, near)
		if k == 0:
			ok(p.distance_to(GameTraffic._spot("hearthmere")) < 0.01 and not bool(t["open"]), "it sets out from its town, not yet on the open road")
	ok(phases.keys() == ["out", "trading", "back"], "out, trading, and back (%s)" % str(phases.keys()))
	ok(last.distance_to(GameTraffic._spot("hearthmere")) < 0.01, "home at the very moment the rule brings it home")
	ok(far <= GameTraffic.tiles_per_year() * 0.01 + 0.01, "it never jumps: %.2f tiles in a hundredth of a year at most" % far)
	ok(off < 0.01, "and never leaves the road (%.3f)" % off)
	ok(d.rng.state == rng, "no die of the dynasty's is drawn")
	var spans := 0   # the clock itself brings it home when the trip says
	d.world.year = 3.25
	d.clock_carry = 0.0
	var home := GameTraffic.home_at(d, d.saga["estate"]["caravans"][0])
	while not GameEstate.estate(d).get("caravans", []).is_empty() and spans < 5:
		d._pass_years(1.0, [])
		spans += 1
	ok(is_equal_approx(3.25 + float(spans), home), "the rule pays it out at that same moment (%d spans, %.2f)" % [spans, home])
	var e := _fresh()   # sent with hardly any time: it hurries, turns short of the town, and is still home in time
	e.clock_carry = 0.9
	_send(e, "brinehaven", 4)
	var most := 0.0
	for k in 11:
		e.clock_carry = 0.9 + 0.01 * float(k)
		var t := GameTraffic.trip(e, 0)
		most = maxf(most, Vector2(float(t["x"]), float(t["z"])).distance_to(GameTraffic._spot("hearthmere")))
	ok(most > 5.0 and most < GameTraffic.tiles_per_year() * 0.1 * 1.01, "a short trip turns where its buyers meet it (%.0f tiles out)" % most)


func test_old_save() -> void:
	var d := _fresh()
	_send(d, "kingshold", 5)
	d.saga["estate"]["caravans"][0].erase("set")
	d.traffic_gen = 0
	var seen := {}
	for k in 40:
		d.clock_carry = float(k) / 40.0
		var t := GameTraffic.trip(d, 0)
		seen[str(t["phase"])] = true
		ok(is_finite(float(t["x"])) and float(t["home"]) >= 0.0, "a caravan with no day set out has a place at %.2f" % d.clock_carry) if k % 10 == 0 else null
	ok(not seen.has("beset"), "and in a save from before the rule none is ever beset")


## The house's caravan out on open ground, with the heir beside it.
func _meet(d: GameDynasty) -> Dictionary:
	for k in 400:
		d.clock_carry = float(k) / 400.0
		var t := GameTraffic.trip(d, 0)
		if bool(t["open"]) and str(t["phase"]) in ["out", "back"] and GameWorldGen.body_at(d.seed_value, floori(t["x"]), floori(t["z"])) == "":
			return t
	return {}


func test_talk_and_map() -> void:
	var d := _fresh()
	_send(d, "ironford", 5, 240, true)
	d.traffic_gen = 0
	var t := _meet(d)
	ok(not t.is_empty(), "it is met out on the road")
	var sb := GameSandbox.start(d)
	sb.creatures.clear()
	sb.heir = Vector2i(floori(t["x"]) + 1, floori(t["z"]) + 1)
	var named := sb.name_at(float(t["x"]), float(t["z"]))
	ok(str(named.get("kind", "")) == GameTraffic.WAGON and str(named["name"]).contains(d.dynasty_name), "a click names it: %s" % str(named))
	ok(sb.thing_actions(named).map(func(a): return a["id"]) == ["use", "walk"], "and offers to go and speak")
	var said := sb.use()
	ok(said["ok"] and str(said["text"]).contains("240") and str(said["text"]).contains("Ironford") and str(said["text"]).contains("guard"), "Use beside it says what it carries: %s" % str(said["text"]))
	var view := Rect2i(sb.heir - Vector2i(10, 10), Vector2i(20, 20))
	ok(GameTraffic.all_wagons_in(d, view).filter(func(w): return w.has("family")).size() == 1, "it is drawn in the view")
	ok(GameTraffic.wagons_in(d, Rect2i(sb.heir + Vector2i(60, 60), Vector2i(5, 5))).is_empty(), "and not elsewhere")
	var marks := GameTraffic.markers(d)
	ok(marks.size() == 1 and Vector2(int(marks[0]["x"]), int(marks[0]["z"])).distance_to(Vector2(float(t["x"]), float(t["z"]))) < 1.5 and str(marks[0]["tip"]).contains("Ironford"), "the world map marks it where it is")
	ok(GameTraffic.where_line(d, 0) != "", "the Estate says where it is: %s" % GameTraffic.where_line(d, 0))


func test_beset() -> void:
	var tried := 0
	var met := 0
	for gold in range(100, 160):
		var d := _fresh()
		_send(d, "kingshold", 5, gold)
		_send(d, "ironford", 4, 50)
		tried += 1
		var doomed := GameEstate.caravan_doomed(d, 0)
		var e := GameDynasty.from_dict(JSON.parse_string(JSON.stringify(d.to_dict())))
		var told: Array = []
		GameEstate._caravans_year(e, 4, told)
		GameEstate._caravans_year(e, 5, told)
		if str(told.back()).contains("Bandits") != doomed:
			ok(false, "gold %d: the roll read ahead (%s) is the one made (%s)" % [gold, str(doomed), str(told.back())])
		if not doomed or met >= 2:
			continue
		var t := {}
		for k in 400:
			d.world.year = 3.25 + float(k / 200)
			d.clock_carry = float(k % 200) / 200.0
			var u := GameTraffic.trip(d, 0)
			if str(u["phase"]) == "beset":
				t = u
				break
		if t.is_empty():
			continue
		met += 1
		var sb := GameSandbox.start(d)
		sb.creatures.clear()
		sb.heir = Vector2i(floori(t["x"]) + 2, floori(t["z"]))
		ok(bool(t["open"]), "it is held on the open road")
		ok(GameTraffic.news(sb) != "" and GameTraffic.news(sb) == "", "word comes of it, once")
		ok(sb.landmark_dwellers().filter(func(a): return str(a["site"]) == GameTraffic.WAGON).size() == GameTraffic.bandits(d, t).size(), "the bandits are drawn round it")
		var before := Vector2(float(t["x"]), float(t["z"]))
		d.clock_carry += 0.02
		var later := GameTraffic.trip(d, 0)
		ok(str(later["phase"]) != "beset" or Vector2(float(later["x"]), float(later["z"])).distance_to(before) < 0.01, "it stands where it is held")
		d.clock_carry -= 0.02
		var u := sb.use()
		ok(u["ok"] and d.battle != null and d.map_fight, "Use beside it runs in to help: %s" % str(u["text"]))
		d.battle = null
		d.last_result = "fled" if met == 1 else "victory"
		sb.after_fight()
		ok(GameEstate.caravan_doomed(d, 0) == (met == 1), "fled, they still hold it; driven off, its gold is safe")
		if met == 2:
			ok(str(GameTraffic.trip(d, 0)["phase"]) == "saved", "and it mends its harness where it was held")
			var back := GameDynasty.from_dict(JSON.parse_string(JSON.stringify(d.to_dict())))
			ok(bool(back.saga["estate"]["caravans"][0].get("safe", false)), "the rescue is saved")
			told = []
			GameEstate._caravans_year(back, 5, told)
			ok(not str(told).contains("Bandits"), "and the caravan comes home unrobbed: %s" % str(told))
		var old := GameDynasty.from_dict(JSON.parse_string(JSON.stringify(d.to_dict())))
		old.traffic_gen = 0
		old.saga["estate"]["caravans"][0].erase("safe")
		ok(str(GameTraffic.trip(old, 0)["phase"]) != "beset", "a save from before the rule finds none beset")
	ok(met == 2, "two were met beset in %d tried" % tried)


func _paved_tiles(d: GameDynasty) -> Dictionary:
	var list := GameTraffic.paved(d)
	var out := {"paved": [], "deck": []}
	for l in list:
		var a: Vector2 = l["a"]
		var b: Vector2 = l["b"]
		for i in int(a.distance_to(b)):
			var p := (a.lerp(b, float(i) / a.distance_to(b))).round()
			var piece := GameTraffic.piece_at(d, list, int(p.x), int(p.y))
			if piece != "":
				out[piece].append(Vector2i(p))
	return out


func test_roads() -> void:
	var d := _fresh()
	var rng := d.rng.state
	ok(GameTraffic.paved(d).is_empty() and GameTraffic.paved_rev(d) == 0, "a house that built no road has none paved")
	d.saga["frontier"] = {"roads": {"hearthmere|ironford": 5.0}}
	ok(GameTraffic.paved(d).is_empty(), "nor while it is being built")
	d.world.year = 5.25
	ok(GameTraffic.paved(d).size() == 2 and GameTraffic.paved_rev(d) != 0, "built, both old roads along the way are the house's")
	var t := _paved_tiles(d)
	ok(t["paved"].size() > 100 and t["deck"].size() > 0, "paved along its length (%d tiles), its fords bridged (%d)" % [t["paved"].size(), t["deck"].size()])
	var list := GameTraffic.paved(d)
	ok(t["paved"].all(func(p): return GameTraffic.glyph_at(d, list, p.x, p.y).begins_with("paved_")) and t["deck"].all(func(p): return GameTraffic.glyph_at(d, list, p.x, p.y) == "road_deck"), "with their glyphs")
	var p: Vector2i = t["paved"][40]
	ok(GameRoads.pace_at(d, p.x, p.y) < GameRoads.setting("pace"), "it is quicker than a worn trail (%.2f)" % GameRoads.pace_at(d, p.x, p.y))
	d.traffic_gen = 0
	ok(is_equal_approx(GameRoads.pace_at(d, p.x, p.y), GameRoads.setting("pace")) and GameTraffic.on_paved(d, p.x, p.y), "an old save sees it, and walks it as before")
	d.traffic_gen = GameTraffic.GEN
	ok(GameTraffic.paved_in(d, Rect2i(p.x, p.y, 16, 16)).size() >= 1 and GameTraffic.paved_in(d, Rect2i(8, 8, 16, 16)).is_empty(), "a chunk away from it is asked nothing")
	var links := GameTraffic.map_links(d)
	ok(links.filter(func(l): return bool(l.get("paved", false))).size() == 2, "the map draws them as the house's own")
	ok(d.rng.state == rng, "no die of the dynasty's is drawn")


func test_road_views() -> void:
	var d := _fresh()
	d.saga["frontier"] = {"roads": {"hearthmere|ironford": 5.0}}
	d.world.year = 5.25
	var t := _paved_tiles(d)
	d.world.year = 4.25
	var p: Vector2i = t["paved"][40]
	var v := TileView.new()
	root.add_child(v)
	v.setup(d)
	var look := func(at: Vector2i) -> String:
		var c := TileView.chunk_of(at.x, at.y)
		var n := int(TileView.settings()["chunk"])
		return TileView.cell_kind(v.decor[c], at - c * n)
	v.show_view(Vector2(p), Vector2(12, 8))
	ok(not str(look.call(p)).begins_with("paved_"), "before it is finished the old trail is drawn")
	d.world.year = 5.25
	v.show_view(Vector2(p), Vector2(12, 8))
	ok(str(look.call(p)).begins_with("paved_"), "when it is, the view draws the paving (%s)" % look.call(p))
	var fills := v.fills
	v.show_view(Vector2(p), Vector2(12, 8))
	ok(v.fills == fills, "once")
	v.free()


func test_herds() -> void:
	var d := _fresh()
	var rng := d.rng.state
	var list := GameTraffic.bands(d)
	ok(list.size() == GameBeasts.migrations(d).size() and list.size() > 0, "a band for each migration of the season")
	for b in list:
		var at: Vector2 = b["at"]
		var seen := 0
		var lines: Array = []
		for h in 96:   # four days of the clock
			d.world_seconds = float(h) / 24.0 * float(GameDay.setting("day_seconds"))
			var l := GameTraffic.lead(d, b)
			if l.is_empty():
				continue
			lines.append(Vector2(float(l["x"]), float(l["z"])))
			seen = maxi(seen, GameTraffic.herds_near(d, lines.back()).filter(func(a): return int(a["band"]) == int(b["i"])).size())
		var head: Array = GameTraffic.data()["herds"]["headings"][str(d.world.season()["id"])]
		ok((b["dir"] as Vector2).dot(Vector2(float(head[0]), float(head[1]))) > 0.8, "%s go the season's way" % b["creature"])
		ok(lines.any(func(p): return p.distance_to(at) < 14.0), "%s pass through %s" % [b["creature"], b["place"]])
		ok(seen >= 1 and (seen > 1) != bool(b["rare"]), "%s: a band, or one of a rare kind (%d)" % [b["creature"], seen])
	ok(GameTraffic.herds_near(d, (list[0]["at"] as Vector2) + Vector2(5000, 0)).is_empty(), "far from them nothing is worked out")
	ok(d.rng.state == rng, "no die of the dynasty's is drawn")


## The heir beside a herd on the move: [sandbox, its index], or [] when none was found on ground to stand on.
func _beside(d: GameDynasty) -> Array:
	for b in GameTraffic.bands(d):
		for h in 48:
			d.world_seconds = float(h) * 0.5 / 24.0 * float(GameDay.setting("day_seconds"))
			var l := GameTraffic.lead(d, b)
			if l.is_empty():
				continue
			var near := GameTraffic.herds_near(d, Vector2(float(l["x"]), float(l["z"]))).filter(func(a): return int(a["band"]) == int(b["i"]))
			if near.is_empty() or bool(b["rare"]):
				continue
			var sb := GameSandbox.start(d)
			sb.creatures.clear()
			sb.heir = Vector2i(floori(near[0]["x"]) + 1, floori(near[0]["z"]))
			return [sb, int(b["i"]), near[0]]
	return []


func test_hunt() -> void:
	var d := _fresh()
	var got := _beside(d)
	ok(not got.is_empty(), "the heir comes on a herd")
	if got.is_empty():
		return
	var sb: GameSandbox = got[0]
	var a: Dictionary = got[2]
	var named := sb.name_at(float(a["x"]), float(a["z"]))
	ok(str(named.get("kind", "")) == GameTraffic.HERD and sb.thing_actions(named).map(func(x): return x["id"]) == ["watch", "hunt", "walk"], "a click names it and offers to watch or hunt: %s" % str(named))
	ok(sb.landmark_dwellers().any(func(x): return str(x["site"]) == GameTraffic.HERD), "it is drawn")
	var first := GameTraffic.use(sb)
	ok(first["ok"] and d.battle == null, "Use watches them first: %s" % str(first["text"]))
	var second := GameTraffic.use(sb)
	ok(second["ok"] and d.battle != null and d.map_fight and str(GameBeasts.state(d)["fight"]["kind"]) == "migration", "and Use again hunts them, by the Beasts' own rule: %s" % str(second["text"]))
	d.battle = null
	d.last_result = "victory"
	ok(GameTraffic.herds_near(d, sb.heir_point()).filter(func(x): return int(x["band"]) == int(got[1])).is_empty(), "hunted, they are gone for the season")
	ok(not sb.give_order(named, "hunt")["ok"], "and cannot be hunted twice")
	ok(GameBeasts.hunt_error(d, {"creature": "none", "place": "mirefen"}) != "", "from the panel the family must still be there")


func test_saves() -> void:
	var d := _fresh()
	ok(d.traffic_gen == GameTraffic.GEN and int(d.to_dict()["traffic_gen"]) == GameTraffic.GEN, "a new game has the rules")
	var raw := d.to_dict()
	raw.erase("traffic_gen")
	var old := GameDynasty.from_dict(JSON.parse_string(JSON.stringify(raw)))
	ok(old.traffic_gen == 0 and not old.to_dict().has("traffic_gen"), "a save from before has not, and says nothing of them")
	for bad in ["x", null, [], -4, 1e300]:
		raw["traffic_gen"] = bad
		ok(GameDynasty.from_dict(raw).traffic_gen in [0, GameTraffic.GEN], "a damaged mark (%s) loads" % str(bad))
	_send(d, "ironford", 5)
	for bad in ["x", null, [], -4.0, 1e300, NAN, 99.0]:
		var s := d.to_dict().duplicate(true)
		s["saga"]["estate"]["caravans"][0]["set"] = bad
		s["saga"]["estate"]["caravans"][0]["safe"] = bad
		var e := GameDynasty.from_dict(s)
		var cv: Dictionary = e.saga["estate"]["caravans"][0]
		ok(not cv.has("set") and not cv.has("safe") and not GameTraffic.trip(e, 0).is_empty(), "a damaged day set out (%s) is let go and the caravan still has a place" % str(bad))
	var once := JSON.stringify(d.to_dict())
	ok(JSON.stringify(GameDynasty.from_dict(JSON.parse_string(once)).to_dict()) == once, "a house with a caravan out round-trips")
